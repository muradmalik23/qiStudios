class_name OsmGroundAndRoadsBuilder
extends RefCounted
## BOILER DOWN campus ground composer (MAP team).
##
## Builds the continuous Purdue ground as a set of independent parts, each provided by a script with
## `static func build(parent: Node3D) -> Node3D` (see docs/pve/map/PLAN.md §3):
##   CampusApronStaticBody  StaticBody3D that receives terrain collision shapes (name is load-bearing:
##                          PurdueOneToOneWorld uses it for interior collision exceptions)
##   Terrain                procgen/terrain/TerrainStreamer.gd   (real 2 m LiDAR terrain, chunked LODs, far ring)
##   RoadNetwork            procgen/roads/RoadNetworkBuilder.gd  (road graph: ribbons, junctions, curbs, markings)
##   PedestrianSurfaces     procgen/roads/PedestrianSurfaceBuilder.gd (unioned walkways/plazas, parking, pitches)
##   Greenspace             procgen/terrain/GreenspaceBuilder.gd (OSM trees, woods, water)
##   FarLod                 procgen/CampusFarLodBuilder.gd       (always-loaded whole-campus building silhouette)
## If the terrain part is missing the old flat builder (procgen/OsmGroundAndRoadsLegacy.gd) is used so the
## game keeps working during the rebuild.
##
## World frame: origin = Bell Tower, +X east, +Z south, Y = NAVD88 - 189.8946 m (data/purdue/datum.json).

const OsmCampusLoaderScript = preload("res://world/osm/OsmCampusLoader.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")

const LEGACY_PATH: String = "res://procgen/OsmGroundAndRoadsLegacy.gd"
const TERRAIN_DATA_PATH: String = "res://procgen/terrain/TerrainData.gd"
const ROAD_NETWORK_PATH: String = "res://procgen/roads/RoadNetworkBuilder.gd"
const LANDMARK_REGISTRY_PATH: String = "res://procgen/CampusLandmarkRegistry.gd"

## [node name, script path, required-for-new-mode]
const PARTS: Array = [
	["Terrain", "res://procgen/terrain/TerrainStreamer.gd", true],
	["RoadNetwork", "res://procgen/roads/RoadNetworkBuilder.gd", false],
	["PedestrianSurfaces", "res://procgen/roads/PedestrianSurfaceBuilder.gd", false],
	["Greenspace", "res://procgen/terrain/GreenspaceBuilder.gd", false],
	["FarLod", "res://procgen/CampusFarLodBuilder.gd", false],
]

# Hero 1:1 Purdue water & cryo landmark positions (Y is approximate; use TerrainData.height_at for ground).
const ENGINEERING_FOUNTAIN_POS: Vector3 = Vector3(23.40, 0.0, -151.36)
const LOEB_FOUNTAIN_POS: Vector3 = Vector3(-150.16, 0.0, 252.41)
const JOHN_PURDUE_FOUNTAIN_POS: Vector3 = Vector3(-53.60, 0.0, 222.67)
const DE_BEDOUT_FOUNTAIN_POS: Vector3 = Vector3(264.34, 0.0, 85.76)
const SINNINGER_POND_POS: Vector3 = Vector3(-7.79, 0.0, 23.08)

const CRYO_FOG_RADIUS_M: float = 55.0
const CRYO_FOG_MIN_Y: float = -2.0
const CRYO_FOG_MAX_Y: float = 12.0

static var _last_build_report: Dictionary = {}


class OsmGroundAndRoadsRootNode extends Node3D:
	var cryo_fog_radius: float = 55.0
	var local_origin_offset: Vector3 = Vector3.ZERO

	func is_in_cryo_fog(world_pos: Vector3) -> bool:
		return OsmGroundAndRoadsBuilder.is_in_cryo_fog(world_pos)

	func is_position_in_cryo_fog(world_pos: Vector3) -> bool:
		return is_in_cryo_fog(world_pos)

	func get_cryo_fog_radius() -> float:
		return cryo_fog_radius


# ==============================================================================
# Public static API (kept stable for PurdueOneToOneWorld and other teams)
# ==============================================================================

static func clear_cache() -> void:
	# Called from world teardown (_exit_tree). Never load scripts here (loading during
	# tree teardown + quit crashed with 0xC0000005); only clear what is already cached,
	# and let in-flight landmark prewarm tasks finish before freeing their caches.
	_last_build_report = {}
	_wait_landmark_prewarm(5000)
	for part: Array in PARTS:
		_call_static_if_cached(String(part[1]), &"clear_cache")
	_call_static_if_cached(LEGACY_PATH, &"clear_cache")


static func _wait_landmark_prewarm(timeout_ms: int) -> void:
	if not ResourceLoader.has_cached(LANDMARK_REGISTRY_PATH):
		return
	var reg: Script = load(LANDMARK_REGISTRY_PATH) as Script
	if reg == null or not _script_has_static(reg, &"is_prewarm_done"):
		return
	var t0: int = Time.get_ticks_msec()
	while not bool(reg.call(&"is_prewarm_done")) and Time.get_ticks_msec() - t0 < timeout_ms:
		OS.delay_msec(2)


static func _call_static_if_cached(path: String, method: StringName) -> void:
	if path.is_empty() or not ResourceLoader.has_cached(path):
		return
	_call_static_if(path, method)


static func is_in_cryo_fog(world_pos: Vector3) -> bool:
	if not world_pos.is_finite():
		return false
	var ground_y: float = ground_height(Vector2(ENGINEERING_FOUNTAIN_POS.x, ENGINEERING_FOUNTAIN_POS.z))
	if world_pos.y < ground_y + CRYO_FOG_MIN_Y or world_pos.y > ground_y + CRYO_FOG_MAX_Y:
		return false
	var dx: float = world_pos.x - ENGINEERING_FOUNTAIN_POS.x
	var dz: float = world_pos.z - ENGINEERING_FOUNTAIN_POS.z
	return (dx * dx + dz * dz) <= (CRYO_FOG_RADIUS_M * CRYO_FOG_RADIUS_M)


## Ground height (world Y) at an XZ position; 0.0 if the terrain data is unavailable.
static func ground_height(xz: Vector2) -> float:
	var td: Script = _load_script(TERRAIN_DATA_PATH)
	if td == null:
		return 0.0
	var ok: Variant = td.call(&"ensure_loaded")
	if not (ok is bool and ok):
		return 0.0
	var h: Variant = td.call(&"height_at", xz.x, xz.y)
	return float(h) if (h is float or h is int) else 0.0


static func build_campus_ground_and_roads(options: Dictionary = {}) -> Node3D:
	OsmCampusLoaderScript.ensure_loaded()
	var force_legacy: bool = bool(options.get("force_legacy", false))
	var terrain_script: Script = _load_script(String(PARTS[0][1]))
	if force_legacy or terrain_script == null or not _script_has_static(terrain_script, &"build"):
		push_warning("[OsmGroundAndRoadsBuilder] terrain part missing -> legacy flat ground")
		var legacy: Script = _load_script(LEGACY_PATH)
		if legacy != null:
			var lr: Variant = legacy.call(&"build_campus_ground_and_roads", options)
			if lr is Node3D:
				_last_build_report = {"mode": "legacy"}
				return lr as Node3D
		return null

	var t_all: int = Time.get_ticks_usec()
	# Kick off landmark mesh prewarm on WorkerThreadPool so it overlaps the terrain/road build
	# and the first chunk mount of Ross-Ade/PMU/Hovde doesn't hitch the main thread.
	if not bool(options.get("skip_landmark_prewarm", false)):
		_call_static_if(LANDMARK_REGISTRY_PATH, &"prewarm_all")
	var root: OsmGroundAndRoadsRootNode = OsmGroundAndRoadsRootNode.new()
	root.name = "OsmGroundAndRoadsRoot"

	var apron_body: StaticBody3D = StaticBody3D.new()
	apron_body.name = "CampusApronStaticBody"
	PhysicsLayersScript.configure_static(apron_body)
	root.add_child(apron_body)

	var report: Dictionary = {"mode": "terrain", "parts": {}}
	var skip: Array = options.get("skip_parts", []) as Array if options.get("skip_parts", []) is Array else []
	for part: Array in PARTS:
		var part_name: String = String(part[0])
		if skip.has(part_name):
			report["parts"][part_name] = "skipped"
			continue
		var t0: int = Time.get_ticks_usec()
		var status: String = _build_part(root, part_name, String(part[1]))
		var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		report["parts"][part_name] = "%s %.1f ms" % [status, ms]
	report["total_ms"] = float(Time.get_ticks_usec() - t_all) / 1000.0
	_last_build_report = report
	print("[OsmGroundAndRoadsBuilder] ", JSON.stringify(report))
	return root


static func get_last_build_report() -> Dictionary:
	return _last_build_report.duplicate(true)


static func build_sector_ground(rect_xz: Rect2, local_origin_xz: Vector2 = Vector2.ZERO, options: Dictionary = {}) -> Node3D:
	var legacy: Script = _load_script(LEGACY_PATH)
	if legacy == null:
		return null
	var r: Variant = legacy.call(&"build_sector_ground", rect_xz, local_origin_xz, options)
	return r as Node3D if r is Node3D else null


static func get_drivable_road_splines(min_length_m: float = 35.0) -> Array[PackedVector3Array]:
	var rn: Script = _load_script(ROAD_NETWORK_PATH)
	if rn != null and _script_has_static(rn, &"get_drivable_road_splines"):
		var r: Variant = rn.call(&"get_drivable_road_splines", min_length_m)
		if r is Array:
			var out: Array[PackedVector3Array] = []
			for s: Variant in (r as Array):
				if s is PackedVector3Array:
					out.append(s as PackedVector3Array)
			if not out.is_empty():
				return out
	var legacy: Script = _load_script(LEGACY_PATH)
	if legacy != null:
		var lr: Variant = legacy.call(&"get_drivable_road_splines", min_length_m)
		if lr is Array:
			var lout: Array[PackedVector3Array] = []
			for s2: Variant in (lr as Array):
				if s2 is PackedVector3Array:
					lout.append(_drape_polyline(s2 as PackedVector3Array, 0.05))
			return lout
	return []


static func get_road_splines() -> Dictionary:
	var rn: Script = _load_script(ROAD_NETWORK_PATH)
	if rn != null and _script_has_static(rn, &"get_road_splines"):
		var r: Variant = rn.call(&"get_road_splines")
		if r is Dictionary and not (r as Dictionary).is_empty():
			return r as Dictionary
	var legacy: Script = _load_script(LEGACY_PATH)
	if legacy != null:
		var lr: Variant = legacy.call(&"get_road_splines")
		if lr is Dictionary:
			return lr as Dictionary
	return {}


# ==============================================================================
# Internals
# ==============================================================================

static func _build_part(root: Node3D, part_name: String, path: String) -> String:
	var script: Script = _load_script(path)
	if script == null:
		return "missing"
	if not _script_has_static(script, &"build"):
		return "no build()"
	var result: Variant = script.call(&"build", root)
	if not (result is Node3D):
		return "build() returned null"
	var node: Node3D = result as Node3D
	if node.get_parent() == null:
		root.add_child(node)
	if node.name.is_empty() or String(node.name).begins_with("@"):
		node.name = part_name
	return "ok"


static func _drape_polyline(pts: PackedVector3Array, lift: float) -> PackedVector3Array:
	var out: PackedVector3Array = pts.duplicate()
	for i: int in range(out.size()):
		var p: Vector3 = out[i]
		out[i] = Vector3(p.x, ground_height(Vector2(p.x, p.z)) + lift, p.z)
	return out


static func _load_script(path: String) -> Script:
	if path.is_empty() or not ResourceLoader.exists(path):
		return null
	var res: Resource = load(path)
	return res as Script if res is Script else null


static func _script_has_static(script: Script, method: StringName) -> bool:
	if script == null:
		return false
	for m: Dictionary in script.get_script_method_list():
		if StringName(m.get("name", "")) == method:
			return true
	return false


static func _call_static_if(path: String, method: StringName) -> void:
	var s: Script = _load_script(path)
	if s != null and _script_has_static(s, method):
		s.call(method)
