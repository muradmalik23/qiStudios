extends RefCounted
## CampusLandmarkRegistry — OSM id -> hand-built landmark builder script (MAP team contract, PLAN §5).
## Static only, no class_name:  const CampusLandmarkRegistry := preload("res://procgen/CampusLandmarkRegistry.gd")
##
## Builder contract (landmark workers): `static func build(bldg: Dictionary) -> Node3D`
##   * bldg is the campus_osm.json building dict (outer_ring/footprint_xz in WORLD XZ, base_y, ground_min_y, ...)
##     or, for EXTRAS, {"id", "pos": Vector3 world, "kind": "extra"}.
##   * the returned node sits at the origin with WORLD-space children, includes its own collision,
##     and stays <= ~60k triangles.
## OsmBuildingExtruder skips extrusion for every registered id and calls try_build(); if the script is missing,
## has no static build(), errors or returns a non-Node3D, try_build() returns null and the extruder falls back to
## its generic style-driven extrusion so nothing ever disappears.

const LANDMARKS := {
	"way/301837711": "res://procgen/BellTowerBuilder.gd",        # Purdue Bell Tower
	"way/75498146": "res://procgen/HovdeHallBuilder.gd",         # Hovde Hall of Administration
	"way/117146490": "res://procgen/PmuBuilder.gd",              # Purdue Memorial Union
	"way/117146483": "res://procgen/PmuBuilder.gd",              # Union Club Hotel (PmuBuilder picks by id)
	"way/74151922": "res://procgen/ElliottHallBuilder.gd",       # Elliott Hall of Music
	"way/117146481": "res://procgen/ArmstrongHallBuilder.gd",    # Neil Armstrong Hall of Engineering
	"way/508846031": "res://procgen/WalcBuilder.gd",             # Wilmeth Active Learning Center
	"way/74144839": "res://procgen/MackeyArenaBuilder.gd",       # Mackey Arena (main)
	"way/195521218": "res://procgen/MackeyArenaBuilder.gd",      # Mackey addition (builder returns marker)
	"relation/8706157": "res://procgen/RossAdeBuilder.gd",       # Ross-Ade Stadium bowl (incl. field)
	"way/74144840": "res://procgen/RossAdeBuilder.gd",           # Ross-Ade field (suppressed; marker)
	"way/1193765873": "res://procgen/RossAdeBuilder.gd",         # Ross-Ade part (suppressed; marker)
	"way/1122575972": "res://procgen/RossAdeBuilder.gd",         # Ross-Ade part (suppressed; marker)
	"way/117396623": "res://procgen/KrannertBuilder.gd",         # Krannert Building (landmarks-c)
	"way/283275010": "res://procgen/SlayterBuilder.gd",          # Slayter Center of Performing Arts (tripod-canopy stage)
	"way/301915050": "res://procgen/AirportTerminalBuilder.gd",  # KLAF main terminal + control tower
}

## Free-standing landmarks that are not OSM buildings; placed by the chunk whose 160 m cell contains pos.
const EXTRAS := [
	{"id": "extra/engineering_fountain", "builder": "res://procgen/EngineeringFountainBuilder.gd", "pos": Vector3(23.40, 0.0, -151.36)},
	{"id": "extra/loeb_fountain", "builder": "res://procgen/LoebFountainBuilder.gd", "pos": Vector3(-150.16, 0.0, 252.41)},
	{"id": "extra/unfinished_p", "builder": "res://procgen/UnfinishedPBuilder.gd", "pos": Vector3(80.0, 0.0, 177.0)},
	{"id": "extra/john_purdue_statue", "builder": "res://procgen/JohnPurdueStatueBuilder.gd", "pos": Vector3(-49.0, 0.0, 239.0)},
	{"id": "extra/john_purdue_memorial_fountain", "builder": "res://procgen/JohnPurdueStatueBuilder.gd", "pos": Vector3(-53.6, 0.0, 222.67)},
	{"id": "extra/gateway_arch", "builder": "res://procgen/GatewayArchBuilder.gd", "pos": Vector3(-211.0, 0.0, -437.0)},  # Gateway to the Future arch
]

## OSM ways that must never be extruded as generic buildings (fountain basins etc. drawn by EXTRAS builders).
const SUPPRESSED := ["way/283274213", "way/283274229", "way/942935560",
	"way/1033674920",   # spurious 7x7 m "house" at Elliott's entrance (landmarks-b)
	"way/1193671969"]   # unnamed building=roof inside Slayter (SlayterBuilder models the canopy; landmarks-c)


## Ground keep-out discs (world xz + radius, m) for free-standing landmarks: trees / scatter must not spawn inside
## fountain basins or on statue plinths. Read-only, pure data, thread-safe. Used by GreenspaceBuilder (trees.bin).
const TREE_KEEPOUT_R := {
	"extra/engineering_fountain": 10.2,   # BASIN_R 9.2 + 1 m
	"extra/loeb_fountain": 8.3,           # seat wall R 7.5 + 0.8 m
	"extra/unfinished_p": 2.2,
	"extra/john_purdue_statue": 3.0,
	"extra/john_purdue_memorial_fountain": 6.0,
	"extra/gateway_arch": 4.0,
}


static func get_tree_keepout_circles() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for e: Dictionary in EXTRAS:
		var r: float = float(TREE_KEEPOUT_R.get(str(e.get("id", "")), 0.0))
		if r > 0.0:
			var p: Vector3 = e.get("pos", Vector3.ZERO)
			out.append(Vector3(p.x, p.z, r))
	return out


static func is_suppressed(osm_id: String) -> bool:
	return SUPPRESSED.has(osm_id)

# PENDING (landmark workers confirm via the lead): Union Club Hotel way/117146483 is part of the PMU complex —
# only register it if landmarks-b's PmuBuilder covers it; otherwise it stays generic collegiate_gothic.

const CHUNK_SIZE_M := 160.0

## Runtime additions (tests / late registration). Keys: osm id -> builder path.
static var _extra_landmarks: Dictionary = {}
static var _script_cache: Dictionary = {}
static var _failed: Dictionary = {}


static func register(osm_id: String, builder_path: String) -> void:
	_extra_landmarks[osm_id] = builder_path
	_failed.erase(osm_id)


static func unregister(osm_id: String) -> void:
	_extra_landmarks.erase(osm_id)


static func get_builder_path(osm_id: String) -> String:
	if _extra_landmarks.has(osm_id):
		return str(_extra_landmarks[osm_id])
	return str(LANDMARKS.get(osm_id, ""))


static func is_registered(osm_id: String) -> bool:
	return not get_builder_path(osm_id).is_empty()


## True when the id is registered AND its builder script exists with a static build() method.
static func has_builder(osm_id: String) -> bool:
	var path := get_builder_path(osm_id)
	return not path.is_empty() and _load_builder(path) != null


static func get_all_ids() -> Array:
	var out: Array = LANDMARKS.keys()
	for k in _extra_landmarks.keys():
		if not out.has(k):
			out.append(k)
	return out


static func _load_builder(path: String) -> Script:
	if _script_cache.has(path):
		return _script_cache[path] as Script
	var scr: Script = null
	if ResourceLoader.exists(path):
		var res: Resource = load(path)
		if res is Script and (res as Script).can_instantiate():
			var has_build := false
			for m in (res as Script).get_script_method_list():
				if str(m.get("name", "")) == "build" and (int(m.get("flags", 0)) & METHOD_FLAG_STATIC) != 0:
					has_build = true
					break
			if has_build:
				scr = res as Script
	_script_cache[path] = scr
	return scr


## Builds the landmark for bldg (world-space). Returns null when the extruder must fall back to generic extrusion.
static func try_build(bldg: Dictionary) -> Node3D:
	var osm_id := str(bldg.get("id", ""))
	var path := get_builder_path(osm_id)
	if path.is_empty() or _failed.has(osm_id):
		return null
	var scr := _load_builder(path)
	if scr == null:
		return null
	var cached: Node3D = _gen_take(osm_id, path, bldg)
	if cached != null:
		return cached
	var res: Variant = scr.call("build", bldg)
	if res is Node3D:
		var n := res as Node3D
		if n.name.is_empty() or str(n.name).begins_with("@"):
			n.name = "Landmark_" + osm_id.replace("/", "_")
		return n
	if res is Node:
		(res as Node).free()
	_failed[osm_id] = true
	push_warning("CampusLandmarkRegistry: %s build() did not return a Node3D — falling back to extrusion" % path)
	return null


## EXTRAS whose pos lies in this 160 m chunk.
static func get_extras_in_chunk(chunk: Vector2i) -> Array:
	var out: Array = []
	for e in EXTRAS:
		var p: Vector3 = e["pos"]
		if Vector2i(floori(p.x / CHUNK_SIZE_M), floori(p.z / CHUNK_SIZE_M)) == chunk:
			out.append(e)
	return out


## Builds one EXTRA (null if its builder is missing / fails). The bldg dict passed to build() carries the
## terrain-snapped position as "pos" and "base_y".
static func try_build_extra(extra: Dictionary, ground_y: float = 0.0) -> Node3D:
	var path := str(extra.get("builder", ""))
	var scr := _load_builder(path)
	if scr == null:
		return null
	var d := _extra_dict(extra, ground_y)
	var cached: Node3D = _gen_take(str(d["id"]), path, d)
	if cached != null:
		return cached
	var res: Variant = scr.call("build", d)
	if res is Node3D:
		return res as Node3D
	if res is Node:
		(res as Node).free()
	return null


static func _extra_dict(extra: Dictionary, ground_y: float) -> Dictionary:
	var p: Vector3 = extra.get("pos", Vector3.ZERO)
	var d := {"id": str(extra.get("id", "")), "kind": "extra", "pos": Vector3(p.x, ground_y, p.z), "base_y": ground_y}
	if extra.has("yaw_deg"):
		d["yaw_deg"] = float(extra["yaw_deg"])
	return d


static func _has_static(scr: Script, method: String) -> bool:
	if scr == null:
		return false
	for m in scr.get_script_method_list():
		if str(m.get("name", "")) == method and (int(m.get("flags", 0)) & METHOD_FLAG_STATIC) != 0:
			return true
	return false


# ------------------------------------------------------------------------------------------------
# Prewarm.
#  * Builders that declare static prewarm_async()/is_prewarm_done() manage their own background cache.
#  * Every other builder (BellTower, fountains, statue, Unfinished P, ...) is prebuilt by the registry:
#    ONE WorkerThreadPool task runs their build() sequentially off the main thread and parks the finished
#    (not-in-tree) Node3D in _gen_ready. try_build()/try_build_extra() hand that node over (≈0 ms) and
#    queue a background rebuild so a later chunk reload is also instant.
#  * is_landmark_ready()/is_extra_ready() let the streamer requeue an item instead of blocking.
# ------------------------------------------------------------------------------------------------
const EXTRUDER_PATH := "res://procgen/OsmBuildingExtruder.gd"
const LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"
const SELF_PATH := "res://procgen/CampusLandmarkRegistry.gd"
const _PackGuard := preload("res://procgen/CampusPackGuard.gd")

static var _prewarmed: Dictionary = {}
static var _gen_mx: Mutex = Mutex.new()
static var _gen_ready: Dictionary = {}     # key -> Node3D (or null when build failed)
static var _gen_pending: Dictionary = {}   # key -> true while queued / building
static var _gen_queue: Array = []          # [key, Script, Dictionary]
static var _gen_running: bool = false
static var _gen_task: int = -1


## Loads every registered builder script (LANDMARKS + runtime + EXTRAS) once; calls its static prewarm_async()
## when declared, otherwise queues the registry's own background prebuild. Main thread, non-blocking,
## idempotent. Returns the number of background prewarms started.
static func prewarm_all() -> int:
	# Pre-fill ClassDB default-value cache on the main thread before any worker packs (crash fix).
	_PackGuard.warm_classes()
	var started := 0
	var self_managed: Dictionary = {}
	var paths: Array = []
	for k in get_all_ids():
		var p := get_builder_path(str(k))
		if not p.is_empty() and not paths.has(p):
			paths.append(p)
	for e in EXTRAS:
		var p2 := str(e.get("builder", ""))
		if not p2.is_empty() and not paths.has(p2):
			paths.append(p2)
	for p in paths:
		var scr := _load_builder(str(p))
		if scr == null:
			continue
		if _has_static(scr, "prewarm_async"):
			self_managed[p] = true
			if not _prewarmed.has(p):
				_prewarmed[p] = true
				scr.call("prewarm_async")
				started += 1
		else:
			_prewarmed[p] = true
	# Registry-managed builders: landmarks (need the OSM building dict + ground fields) and extras.
	_warm_shared_caches()
	var ext: Script = load(EXTRUDER_PATH) as Script
	var loader: Script = load(LOADER_PATH) as Script
	for k in get_all_ids():
		var id := str(k)
		var p3 := get_builder_path(id)
		if p3.is_empty() or self_managed.has(p3) or _load_builder(p3) == null:
			continue
		if loader == null or ext == null:
			break
		var raw: Variant = loader.call("get_building_by_id", id)
		if not (raw is Dictionary) or (raw as Dictionary).is_empty():
			continue
		var d: Dictionary = ext.call("landmark_build_dict", raw)
		if _gen_enqueue(id, _load_builder(p3), d):
			started += 1
	for e in EXTRAS:
		var p4 := str(e.get("builder", ""))
		if self_managed.has(p4) or _load_builder(p4) == null:
			continue
		var pos: Vector3 = e.get("pos", Vector3.ZERO)
		var gy: float = 0.0
		if ext != null:
			gy = float(ext.call("terrain_height_at", pos.x, pos.z))
		if _gen_enqueue(str(e.get("id", "")), _load_builder(p4), _extra_dict(e, gy)):
			started += 1
	_gen_kick()
	# Legacy walkable flagships: detached templates prebuilt one per frame on the main thread.
	if ext != null and _has_static(ext, "prewarm_legacy_templates"):
		ext.call("prewarm_legacy_templates")
	return started


## True when every self-managed prewarm reports done and the registry's own prebuild queue is drained.
## Never loads scripts or starts work (safe to poll during teardown).
static func is_prewarm_done() -> bool:
	for p in _prewarmed.keys():
		var scr: Script = _script_cache.get(p, null) as Script
		if _has_static(scr, "is_prewarm_done") and not bool(scr.call("is_prewarm_done")):
			return false
	_gen_mx.lock()
	var busy := _gen_running or (_gen_task != -1 and not WorkerThreadPool.is_task_completed(_gen_task))
	_gen_mx.unlock()
	return not busy


## MAIN THREAD. False while the landmark's builder is still prewarming / prebuilding in the background
## (the caller should requeue the item and retry on a later frame). Starts the prewarm on demand.
## `bldg` must carry the ground fields (see OsmBuildingExtruder.landmark_build_dict).
static func is_landmark_ready(bldg: Dictionary) -> bool:
	var osm_id := str(bldg.get("id", ""))
	var path := get_builder_path(osm_id)
	if path.is_empty() or _failed.has(osm_id):
		return true
	return _is_ready(osm_id, path, bldg)


static func is_extra_ready(extra: Dictionary, ground_y: float = 0.0) -> bool:
	var path := str(extra.get("builder", ""))
	return _is_ready(str(extra.get("id", "")), path, _extra_dict(extra, ground_y))


static func _is_ready(key: String, path: String, d: Dictionary) -> bool:
	var scr := _load_builder(path)
	if scr == null:
		return true
	if _has_static(scr, "prewarm_async"):
		if not _prewarmed.has(path):
			_prewarmed[path] = true
			scr.call("prewarm_async")
		return not _has_static(scr, "is_prewarm_done") or bool(scr.call("is_prewarm_done"))
	_gen_mx.lock()
	var ready := _gen_ready.has(key)
	var pending := _gen_pending.has(key)
	_gen_mx.unlock()
	if ready:
		return true
	if not pending:
		_gen_enqueue(key, scr, d)
	_gen_kick()
	return false


static func _warm_shared_caches() -> void:
	# Fill main-thread static material caches the prebuilt builders touch, so the worker never races them.
	var ml: Script = load("res://materials/MaterialLibrary.gd") as Script
	if ml != null and _has_static(ml, "get_volumetric_beam"):
		ml.call("get_volumetric_beam", false)


static func _gen_enqueue(key: String, scr: Script, d: Dictionary) -> bool:
	if key.is_empty() or scr == null:
		return false
	_gen_mx.lock()
	if _gen_pending.has(key) or _gen_ready.has(key):
		_gen_mx.unlock()
		return false
	_gen_pending[key] = true
	_gen_queue.append([key, scr, d.duplicate(false)])
	_gen_mx.unlock()
	return true


static func _gen_kick() -> void:
	_gen_mx.lock()
	if _gen_running or _gen_queue.is_empty():
		_gen_mx.unlock()
		return
	_gen_running = true
	_gen_mx.unlock()
	if _gen_task != -1:
		WorkerThreadPool.wait_for_task_completion(_gen_task)   # previous task already returned / returning
	var me: Script = load(SELF_PATH) as Script
	_gen_task = WorkerThreadPool.add_task(Callable(me, "_gen_job"), false, "CampusLandmarkRegistry prebuild")


## WORKER THREAD. Builds queued registry-managed landmarks one after another.
static func _gen_job() -> void:
	while true:
		_gen_mx.lock()
		if _gen_queue.is_empty():
			_gen_running = false
			_gen_mx.unlock()
			return
		var job: Array = _gen_queue.pop_front()
		_gen_mx.unlock()
		var key: String = job[0]
		var scr: Script = job[1]
		var node: Node3D = null
		var res: Variant = scr.call("build", job[2])
		if res is Node3D:
			node = res as Node3D
			if node.name.is_empty() or str(node.name).begins_with("@"):
				node.name = "Landmark_" + key.replace("/", "_")
		elif res is Node:
			(res as Node).free()
		_gen_mx.lock()
		_gen_pending.erase(key)
		_gen_ready[key] = node
		_gen_mx.unlock()


## MAIN THREAD. Returns the prebuilt node for key (and queues a background rebuild for the next reload),
## or null when none is ready (caller builds synchronously).
static func _gen_take(key: String, path: String, d: Dictionary) -> Node3D:
	var scr := _load_builder(path)
	if scr == null or _has_static(scr, "prewarm_async"):
		return null
	_gen_mx.lock()
	var has := _gen_ready.has(key)
	var node: Node3D = _gen_ready.get(key, null) as Node3D if has else null
	if has:
		_gen_ready.erase(key)
	_gen_mx.unlock()
	if not has or node == null or not is_instance_valid(node):
		return null
	_gen_enqueue(key, scr, d)
	_gen_kick()
	return node


## MAIN THREAD. Waits for EVERY in-flight background build (registry prebuild task + each builder's own
## prewarm task) before freeing anything. Never loads scripts (only already-loaded ones are touched).
static func clear_cache() -> void:
	# Chunk payload tasks (ChunkStreamer3D) may still be running generate_chunk_payload against our caches.
	const STREAMER := "res://world/streaming/ChunkStreamer3D.gd"
	if ResourceLoader.has_cached(STREAMER):
		var cs: Script = load(STREAMER) as Script
		if _has_static(cs, "wait_all_payload_tasks"):
			cs.call("wait_all_payload_tasks")
	_gen_mx.lock()
	_gen_queue.clear()
	_gen_mx.unlock()
	if _gen_task != -1:
		WorkerThreadPool.wait_for_task_completion(_gen_task)
		_gen_task = -1
	for scr_v in _script_cache.values():
		var scr: Script = scr_v as Script
		if scr == null:
			continue
		if _has_static(scr, "_wait_prewarm"):
			scr.call("_wait_prewarm")
		elif _has_static(scr, "is_prewarm_done"):
			var deadline := Time.get_ticks_msec() + 10000
			while not bool(scr.call("is_prewarm_done")) and Time.get_ticks_msec() < deadline:
				OS.delay_msec(2)
	# Hall-kit templates (HovdeHallBuilder.Kit._bcache: Hovde/PMU/Union Club/Armstrong/Elliott) are Node trees kept
	# outside the scene tree, so they never die on their own; free them now that every payload/prewarm task above
	# has been joined, or their RIDs leak into engine finalize (capture teardown 0xC0000005). Only this one builder:
	# other builders' caches are RefCounted resources and are left to die naturally (no generic clear_build_cache).
	for kit_path: String in ["res://procgen/HovdeHallBuilder.gd"]:
		if ResourceLoader.has_cached(kit_path):
			var hk: Script = load(kit_path) as Script
			if _has_static(hk, "clear_build_cache"):
				hk.call("clear_build_cache")
	_gen_mx.lock()
	for n in _gen_ready.values():
		if n is Node and is_instance_valid(n):
			(n as Node).free()
	_gen_ready.clear()
	_gen_pending.clear()
	_gen_running = false
	_gen_mx.unlock()
	_script_cache.clear()
	_failed.clear()
	_prewarmed.clear()
