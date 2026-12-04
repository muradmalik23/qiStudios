class_name ChunkStreamer3D
extends Node3D
## Dynamic 160m x 160m Campus Chunk Streamer (Squad 1E).
## Streams Purdue campus chunks across four concentric XZ distance bands around the active focus:
##   - Active Ring:     dist <= active_radius_m (260.0m) -> highest priority; synchronous on prime
##   - Preload Ring:    active_radius_m < dist <= preload_radius_m (360.0m) -> frame-budgeted queue
##   - Hysteresis Band: preload_radius_m < dist <= evict_radius_m (410.0m) -> mounted chunks retained
##   - Evict Ring:      dist > evict_radius_m (> 410.0m) -> immediately evicted
## Preserves damaged/engaged ambient bots across chunk evictions while cleanly freeing undamaged
## ambient patrols with `evicted_by_streamer = true` and zero orphan/RID leaks on teardown.

const OsmCampusLoaderScript = preload("res://world/osm/OsmCampusLoader.gd")

const BUILDING_EXTRUDER_PATH: String = "res://procgen/OsmBuildingExtruder.gd"
const STREET_LIFE_POPULATOR_PATH: String = "res://procgen/OsmStreetLifePopulator.gd"
const CHUNK_SIZE_M: float = OsmCampusLoaderScript.CHUNK_SIZE_M

const _DAMAGE_PRESERVE_EPSILON: float = 0.01

signal chunk_loaded(chunk: Vector2i, chunk_root: Node3D)
signal chunk_evicted(chunk: Vector2i)

@export var active_radius_m: float = 260.0
@export var preload_radius_m: float = 360.0
@export var evict_radius_m: float = 410.0
@export var max_mounts_per_frame: int = 1
@export var spawn_safe_origin: Vector3 = Vector3(0.0, 0.3, 42.0)
@export var spawn_safe_radius_m: float = 75.0
@export var enable_patrol_spawning: bool = true

## Public injectable Callables for headless unit tests and decoupled composition.
var building_builder_cb: Callable = Callable()
var street_life_builder_cb: Callable = Callable()
var patrol_spawner_cb: Callable = Callable()

var _focus_target: Node3D = null
var _enemies_root: Node3D = null
var _owned_enemies_root: Node3D = null

var _building_options: Dictionary = {}
var _street_life_options: Dictionary = {}
var _liberation_tracker: Variant = null
var _owns_liberation_tracker: bool = false
var _owns_liberation_tracker_object: bool = false

static var _live_tree_instances: int = 0

var _building_extruder_script: Script = null
var _street_life_script: Script = null
var _building_extruder_helper: Object = null
var _street_life_helper: Object = null
var _building_script_probed: bool = false
var _street_life_script_probed: bool = false

var _campus_chunks_initialized: bool = false
var _non_empty_chunks: Array[Vector2i] = []
var _valid_chunks_set: Dictionary = {}

# Map: Vector2i -> Node3D (mounted chunk_root)
var _loaded_chunks: Dictionary = {}
# Map: Vector2i -> Array[Node3D] (tracked ambient patrol bots spawned for that chunk)
var _chunk_bots: Dictionary = {}
# Priority-ordered queue: Active Ring (nearest-first), then Preload Ring (nearest-first)
var _pending_queue: Array[Vector2i] = []
var _active_ring_pending_count: int = 0
var _preload_ring_pending_count: int = 0

var _last_focus_pos: Vector3 = Vector3.ZERO
var _has_focus_pos: bool = false
var _total_mounted_count: int = 0
var _total_evicted_count: int = 0
var _is_exiting_tree: bool = false


# ==============================================================================
# 1. Lifecycle & Teardown Hygiene
# ==============================================================================

static func clear_cache() -> void:
	_live_tree_instances = 0


func _enter_tree() -> void:
	_is_exiting_tree = false
	_live_tree_instances += 1


func _ready() -> void:
	_is_exiting_tree = false


func _process(_delta: float) -> void:
	if _is_exiting_tree:
		return

	var focus_v: Variant = _resolve_focus_position()
	if typeof(focus_v) != TYPE_VECTOR3:
		return

	_ensure_campus_chunks()
	_ensure_dynamic_builders()

	var safe_pos: Vector3 = _sanitize_world_pos(focus_v as Vector3)
	_last_focus_pos = safe_pos
	_has_focus_pos = true

	var focus_xz := Vector2(safe_pos.x, safe_pos.z)
	var radii: Vector3 = _get_effective_radii()

	_evict_out_of_range_chunks(focus_xz, radii.z, true)
	_rebuild_pending_queue(focus_xz, radii.x, radii.y)

	var frame_budget: int = maxi(0, max_mounts_per_frame)
	if frame_budget > 0 and not _pending_queue.is_empty():
		_mount_from_pending_queue(frame_budget)

	_refresh_ring_pending_counts(focus_xz, radii.x)


func _exit_tree() -> void:
	_is_exiting_tree = true
	_live_tree_instances = maxi(0, _live_tree_instances - 1)
	unload_all_chunks(true)
	_free_owned_enemies_root()
	if _live_tree_instances == 0:
		_clear_procgen_static_caches()
	_release_dynamic_helpers()
	_focus_target = null
	_enemies_root = null
	building_builder_cb = Callable()
	street_life_builder_cb = Callable()
	patrol_spawner_cb = Callable()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if not is_inside_tree():
			_is_exiting_tree = true
			unload_all_chunks(true)
			_free_owned_enemies_root()
			if _live_tree_instances == 0:
				_clear_procgen_static_caches()
			_release_dynamic_helpers()


# ==============================================================================
# 2. Public Configuration & Streaming API
# ==============================================================================

func setup(focus_target: Node3D, enemies_root: Node3D = null, options: Dictionary = {}) -> void:
	_focus_target = focus_target
	_enemies_root = enemies_root

	if options.has("building_builder_cb"):
		var b_cb_v: Variant = options.get("building_builder_cb")
		if typeof(b_cb_v) == TYPE_CALLABLE:
			building_builder_cb = b_cb_v as Callable

	if options.has("street_life_builder_cb"):
		var sl_cb_v: Variant = options.get("street_life_builder_cb")
		if typeof(sl_cb_v) == TYPE_CALLABLE:
			street_life_builder_cb = sl_cb_v as Callable

	if options.has("patrol_spawner_cb"):
		var p_cb_v: Variant = options.get("patrol_spawner_cb")
		if typeof(p_cb_v) == TYPE_CALLABLE:
			patrol_spawner_cb = p_cb_v as Callable

	if options.has("building_options"):
		var b_opts_v: Variant = options.get("building_options")
		if typeof(b_opts_v) == TYPE_DICTIONARY:
			_building_options = (b_opts_v as Dictionary).duplicate()

	if options.has("street_life_options"):
		var sl_opts_v: Variant = options.get("street_life_options")
		if typeof(sl_opts_v) == TYPE_DICTIONARY:
			_street_life_options = (sl_opts_v as Dictionary).duplicate()

	var explicit_tracker_provided: bool = false
	if options.has("liberation_tracker"):
		var tracker_v: Variant = options.get("liberation_tracker")
		if typeof(tracker_v) != TYPE_NIL and (typeof(tracker_v) != TYPE_OBJECT or is_instance_valid(tracker_v)):
			_dispose_owned_liberation_tracker()
			_liberation_tracker = tracker_v
			_owns_liberation_tracker = false
			_owns_liberation_tracker_object = false
			explicit_tracker_provided = true

	if options.has("building_extruder_script"):
		var b_scr_v: Variant = options.get("building_extruder_script")
		if is_instance_valid(b_scr_v) and b_scr_v is Script:
			_free_helper_object(_building_extruder_helper)
			_building_extruder_helper = null
			_building_extruder_script = b_scr_v as Script
			_building_script_probed = true

	if options.has("street_life_populator_script"):
		var sl_scr_v: Variant = options.get("street_life_populator_script")
		if is_instance_valid(sl_scr_v) and sl_scr_v is Script:
			if not explicit_tracker_provided and _owns_liberation_tracker:
				_dispose_owned_liberation_tracker()
			_free_helper_object(_street_life_helper)
			_street_life_helper = null
			_street_life_script = sl_scr_v as Script
			_street_life_script_probed = true

	if options.has("active_radius_m"):
		var ar_v: Variant = options.get("active_radius_m")
		if typeof(ar_v) == TYPE_FLOAT or typeof(ar_v) == TYPE_INT:
			active_radius_m = float(ar_v)

	if options.has("preload_radius_m"):
		var pr_v: Variant = options.get("preload_radius_m")
		if typeof(pr_v) == TYPE_FLOAT or typeof(pr_v) == TYPE_INT:
			preload_radius_m = float(pr_v)

	if options.has("evict_radius_m"):
		var er_v: Variant = options.get("evict_radius_m")
		if typeof(er_v) == TYPE_FLOAT or typeof(er_v) == TYPE_INT:
			evict_radius_m = float(er_v)

	if options.has("max_mounts_per_frame"):
		var mm_v: Variant = options.get("max_mounts_per_frame")
		if typeof(mm_v) == TYPE_INT or typeof(mm_v) == TYPE_FLOAT:
			max_mounts_per_frame = int(mm_v)

	if options.has("spawn_safe_origin"):
		var sso_v: Variant = options.get("spawn_safe_origin")
		if typeof(sso_v) == TYPE_VECTOR3:
			spawn_safe_origin = sso_v as Vector3

	if options.has("spawn_safe_radius_m"):
		var ssr_v: Variant = options.get("spawn_safe_radius_m")
		if typeof(ssr_v) == TYPE_FLOAT or typeof(ssr_v) == TYPE_INT:
			spawn_safe_radius_m = float(ssr_v)

	if options.has("enable_patrol_spawning"):
		var eps_v: Variant = options.get("enable_patrol_spawning")
		if typeof(eps_v) == TYPE_BOOL:
			enable_patrol_spawning = eps_v as bool

	_ensure_campus_chunks()
	_ensure_dynamic_builders()


func set_focus_target(target: Node3D) -> void:
	_focus_target = target


func get_focus_target() -> Node3D:
	if is_instance_valid(_focus_target):
		return _focus_target
	return null


func set_enemies_root(enemies_root: Node3D) -> void:
	_enemies_root = enemies_root


func get_enemies_root() -> Node3D:
	if is_instance_valid(_enemies_root):
		return _enemies_root
	if is_instance_valid(_owned_enemies_root):
		return _owned_enemies_root
	return null


func prime_at_position(world_pos: Vector3, synchronous_active_ring: bool = true) -> int:
	_ensure_campus_chunks()
	_ensure_dynamic_builders()

	var safe_pos: Vector3 = _sanitize_world_pos(world_pos)
	_last_focus_pos = safe_pos
	_has_focus_pos = true

	var focus_xz := Vector2(safe_pos.x, safe_pos.z)
	var radii: Vector3 = _get_effective_radii()
	var eff_active: float = radii.x
	var eff_preload: float = radii.y
	var eff_evict: float = radii.z

	_evict_out_of_range_chunks(focus_xz, eff_evict, true)
	_rebuild_pending_queue(focus_xz, eff_active, eff_preload)

	var mounted_now: int = 0
	if synchronous_active_ring:
		while not _pending_queue.is_empty():
			var next_chunk: Vector2i = _pending_queue[0]
			if get_chunk_distance_m(next_chunk, focus_xz) <= eff_active:
				_pending_queue.remove_at(0)
				if _mount_chunk(next_chunk):
					mounted_now += 1
			else:
				break

	_refresh_ring_pending_counts(focus_xz, eff_active)
	return mounted_now


func force_update_streaming(world_pos: Vector3, flush_all_queued: bool = false) -> Dictionary:
	_ensure_campus_chunks()
	_ensure_dynamic_builders()

	var safe_pos: Vector3 = _sanitize_world_pos(world_pos)
	_last_focus_pos = safe_pos
	_has_focus_pos = true

	var focus_xz := Vector2(safe_pos.x, safe_pos.z)
	var radii: Vector3 = _get_effective_radii()
	var eff_active: float = radii.x
	var eff_preload: float = radii.y
	var eff_evict: float = radii.z

	var evicted_now: int = _evict_out_of_range_chunks(focus_xz, eff_evict, true)
	_rebuild_pending_queue(focus_xz, eff_active, eff_preload)

	var mount_budget: int = (
		_pending_queue.size()
		if flush_all_queued
		else maxi(0, max_mounts_per_frame)
	)
	var mounted_now: int = _mount_from_pending_queue(mount_budget)
	_refresh_ring_pending_counts(focus_xz, eff_active)

	return {
		"focus_position": safe_pos,
		"focus_chunk": OsmCampusLoaderScript.world3_to_chunk(safe_pos),
		"mounted_this_call": mounted_now,
		"evicted_this_call": evicted_now,
		"loaded_count": _loaded_chunks.size(),
		"pending_count": _pending_queue.size(),
		"active_ring_pending_count": _active_ring_pending_count,
		"preload_ring_pending_count": _preload_ring_pending_count,
	}


func unload_all_chunks(immediate_free: bool = true) -> void:
	_pending_queue.clear()
	_active_ring_pending_count = 0
	_preload_ring_pending_count = 0

	var loaded_snapshot: Array[Vector2i] = get_loaded_chunks()
	for chunk: Vector2i in loaded_snapshot:
		_evict_chunk(chunk, immediate_free)

	# Sweep any residual dictionary keys in case a chunk node had already been externally freed.
	var residual_keys: Array = _loaded_chunks.keys()
	for key_v: Variant in residual_keys:
		if typeof(key_v) == TYPE_VECTOR2I:
			_evict_chunk(key_v as Vector2i, immediate_free)

	_loaded_chunks.clear()
	_chunk_bots.clear()


func is_chunk_loaded(chunk: Vector2i) -> bool:
	if not _loaded_chunks.has(chunk):
		return false
	var node_v: Variant = _loaded_chunks.get(chunk, null)
	return is_instance_valid(node_v) and (node_v is Node3D)


func get_loaded_chunks() -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var stale_keys: Array[Vector2i] = []
	for key_v: Variant in _loaded_chunks.keys():
		if typeof(key_v) != TYPE_VECTOR2I:
			continue
		var chunk_key: Vector2i = key_v as Vector2i
		var node_v: Variant = _loaded_chunks.get(chunk_key, null)
		if is_instance_valid(node_v) and node_v is Node3D:
			result.append(chunk_key)
		else:
			stale_keys.append(chunk_key)
	for stale_chunk: Vector2i in stale_keys:
		_loaded_chunks.erase(stale_chunk)
	_sort_chunks_yx(result)
	return result


func get_loaded_chunk_count() -> int:
	return get_loaded_chunks().size()


func get_pending_queue_count() -> int:
	return _pending_queue.size()


func get_pending_queue() -> Array[Vector2i]:
	return _pending_queue.duplicate()


func get_chunk_node(chunk: Vector2i) -> Node3D:
	if not _loaded_chunks.has(chunk):
		return null
	var node_v: Variant = _loaded_chunks.get(chunk, null)
	if is_instance_valid(node_v) and node_v is Node3D:
		return node_v as Node3D
	_loaded_chunks.erase(chunk)
	return null


func get_liberation_tracker() -> Variant:
	return _liberation_tracker


func get_streaming_stats() -> Dictionary:
	var radii: Vector3 = _get_effective_radii()
	var focus_chunk: Vector2i = (
		OsmCampusLoaderScript.world3_to_chunk(_last_focus_pos)
		if _has_focus_pos
		else Vector2i.ZERO
	)
	var tracked_bot_count: int = 0
	for key_v: Variant in _chunk_bots.keys():
		var bots_v: Variant = _chunk_bots.get(key_v, [])
		if typeof(bots_v) == TYPE_ARRAY:
			var bots_arr: Array = bots_v as Array
			for bot_v: Variant in bots_arr:
				if is_instance_valid(bot_v) and bot_v is Node3D:
					tracked_bot_count += 1

	return {
		"loaded_count": get_loaded_chunk_count(),
		"pending_count": _pending_queue.size(),
		"active_ring_pending_count": _active_ring_pending_count,
		"preload_ring_pending_count": _preload_ring_pending_count,
		"non_empty_campus_chunks": _non_empty_chunks.size(),
		"tracked_bot_count": tracked_bot_count,
		"total_mounted_count": _total_mounted_count,
		"total_evicted_count": _total_evicted_count,
		"has_focus_pos": _has_focus_pos,
		"focus_position": _last_focus_pos,
		"focus_chunk": focus_chunk,
		"active_radius_m": radii.x,
		"preload_radius_m": radii.y,
		"evict_radius_m": radii.z,
		"max_mounts_per_frame": maxi(0, max_mounts_per_frame),
		"chunk_size_m": CHUNK_SIZE_M,
	}


func get_chunk_distance_m(chunk: Vector2i, focus_xz: Vector2) -> float:
	if not focus_xz.is_finite():
		return INF
	var center_xz := Vector2(
		(float(chunk.x) + 0.5) * CHUNK_SIZE_M,
		(float(chunk.y) + 0.5) * CHUNK_SIZE_M
	)
	return focus_xz.distance_to(center_xz)


# ==============================================================================
# 3. Focus Resolution, Ring Queueing & Hysteresis
# ==============================================================================

func _resolve_focus_position() -> Variant:
	if is_instance_valid(_focus_target) and _focus_target.is_inside_tree():
		if _focus_target.has_method(&"is_in_vehicle") and bool(_focus_target.call(&"is_in_vehicle")):
			if _focus_target.has_method(&"get_active_vehicle"):
				var veh_v: Variant = _focus_target.call(&"get_active_vehicle")
				if is_instance_valid(veh_v) and veh_v is Node3D:
					var veh_node: Node3D = veh_v as Node3D
					if veh_node.is_inside_tree():
						return veh_node.global_position
		elif (&"_in_vehicle_seat" in _focus_target) and bool(_focus_target.get(&"_in_vehicle_seat")):
			if &"_active_vehicle" in _focus_target:
				var veh_v2: Variant = _focus_target.get(&"_active_vehicle")
				if is_instance_valid(veh_v2) and veh_v2 is Node3D:
					var veh_node2: Node3D = veh_v2 as Node3D
					if veh_node2.is_inside_tree():
						return veh_node2.global_position
		# Secondary fallback if `is_in_vehicle()` returned true while `get_active_vehicle()` was absent/null
		if (&"_in_vehicle_seat" in _focus_target) and bool(_focus_target.get(&"_in_vehicle_seat")):
			if &"_active_vehicle" in _focus_target:
				var veh_v3: Variant = _focus_target.get(&"_active_vehicle")
				if is_instance_valid(veh_v3) and veh_v3 is Node3D:
					var veh_node3: Node3D = veh_v3 as Node3D
					if veh_node3.is_inside_tree():
						return veh_node3.global_position
		return _focus_target.global_position

	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if is_instance_valid(vp):
			var cam: Camera3D = vp.get_camera_3d()
			if is_instance_valid(cam) and cam.is_inside_tree():
				return cam.global_position

	if _has_focus_pos:
		return _last_focus_pos

	if is_instance_valid(_focus_target):
		return _focus_target.position

	return null


func _get_effective_radii() -> Vector3:
	var safe_active: float = active_radius_m if is_finite(active_radius_m) else 260.0
	var safe_preload: float = preload_radius_m if is_finite(preload_radius_m) else 360.0
	var safe_evict: float = evict_radius_m if is_finite(evict_radius_m) else 410.0

	var eff_active: float = maxf(0.0, safe_active)
	var eff_preload: float = maxf(eff_active, safe_preload)
	var eff_evict: float = maxf(eff_preload, safe_evict)
	return Vector3(eff_active, eff_preload, eff_evict)


func _sanitize_world_pos(raw_pos: Vector3) -> Vector3:
	if raw_pos.is_finite():
		return raw_pos
	var fallback: Vector3 = _last_focus_pos if _has_focus_pos else Vector3.ZERO
	return Vector3(
		raw_pos.x if is_finite(raw_pos.x) else fallback.x,
		raw_pos.y if is_finite(raw_pos.y) else fallback.y,
		raw_pos.z if is_finite(raw_pos.z) else fallback.z
	)


func _ensure_campus_chunks() -> void:
	if _campus_chunks_initialized and not _non_empty_chunks.is_empty():
		return
	var osm_chunks: Array[Vector2i] = OsmCampusLoaderScript.get_all_non_empty_chunks()
	_non_empty_chunks = osm_chunks.duplicate()
	_valid_chunks_set.clear()
	for chunk: Vector2i in _non_empty_chunks:
		_valid_chunks_set[chunk] = true
	_campus_chunks_initialized = true


func _evict_out_of_range_chunks(
	focus_xz: Vector2,
	eff_evict: float,
	immediate_free: bool
) -> int:
	var loaded_snapshot: Array[Vector2i] = get_loaded_chunks()
	var evicted_count: int = 0
	for chunk: Vector2i in loaded_snapshot:
		var dist: float = get_chunk_distance_m(chunk, focus_xz)
		if dist > eff_evict:
			if _evict_chunk(chunk, immediate_free):
				evicted_count += 1
	return evicted_count


func _rebuild_pending_queue(
	focus_xz: Vector2,
	eff_active: float,
	eff_preload: float
) -> void:
	var active_ring: Array[Vector2i] = []
	var active_dists := PackedFloat64Array()
	var preload_ring: Array[Vector2i] = []
	var preload_dists := PackedFloat64Array()

	for chunk: Vector2i in _non_empty_chunks:
		if is_chunk_loaded(chunk):
			continue
		var dist: float = get_chunk_distance_m(chunk, focus_xz)
		if dist <= eff_active:
			active_ring.append(chunk)
			active_dists.append(dist)
		elif dist <= eff_preload:
			preload_ring.append(chunk)
			preload_dists.append(dist)

	_sort_chunks_by_distance(active_ring, active_dists)
	_sort_chunks_by_distance(preload_ring, preload_dists)

	_pending_queue.clear()
	for a_chunk: Vector2i in active_ring:
		_pending_queue.append(a_chunk)
	for p_chunk: Vector2i in preload_ring:
		_pending_queue.append(p_chunk)

	_active_ring_pending_count = active_ring.size()
	_preload_ring_pending_count = preload_ring.size()


func _refresh_ring_pending_counts(focus_xz: Vector2, eff_active: float) -> void:
	var active_cnt: int = 0
	var preload_cnt: int = 0
	for chunk: Vector2i in _pending_queue:
		if get_chunk_distance_m(chunk, focus_xz) <= eff_active:
			active_cnt += 1
		else:
			preload_cnt += 1
	_active_ring_pending_count = active_cnt
	_preload_ring_pending_count = preload_cnt


func _mount_from_pending_queue(budget: int) -> int:
	if budget <= 0 or _pending_queue.is_empty():
		return 0
	var mounted_count: int = 0
	while mounted_count < budget and not _pending_queue.is_empty():
		var next_chunk: Vector2i = _pending_queue[0]
		_pending_queue.remove_at(0)
		if is_chunk_loaded(next_chunk):
			continue
		if _mount_chunk(next_chunk):
			mounted_count += 1
	return mounted_count


func _sort_chunks_by_distance(chunks: Array[Vector2i], dists: PackedFloat64Array) -> void:
	var count: int = chunks.size()
	for i: int in range(1, count):
		var key_chunk: Vector2i = chunks[i]
		var key_dist: float = dists[i]
		var j: int = i - 1
		while j >= 0 and _chunk_comes_before(key_chunk, key_dist, chunks[j], dists[j]):
			chunks[j + 1] = chunks[j]
			dists[j + 1] = dists[j]
			j -= 1
		chunks[j + 1] = key_chunk
		dists[j + 1] = key_dist


func _chunk_comes_before(
	chunk_a: Vector2i,
	dist_a: float,
	chunk_b: Vector2i,
	dist_b: float
) -> bool:
	if dist_a != dist_b:
		return dist_a < dist_b
	if chunk_a.y != chunk_b.y:
		return chunk_a.y < chunk_b.y
	return chunk_a.x < chunk_b.x


func _sort_chunks_yx(chunks: Array[Vector2i]) -> void:
	var count: int = chunks.size()
	for i: int in range(1, count):
		var key_chunk: Vector2i = chunks[i]
		var j: int = i - 1
		while j >= 0 and (
			key_chunk.y < chunks[j].y
			or (key_chunk.y == chunks[j].y and key_chunk.x < chunks[j].x)
		):
			chunks[j + 1] = chunks[j]
			j -= 1
		chunks[j + 1] = key_chunk


# ==============================================================================
# 4. Dynamic Procgen Discovery, Chunk Mounting & Patrol Capture
# ==============================================================================

func _ensure_dynamic_builders() -> void:
	var needs_building_script: bool = not building_builder_cb.is_valid()
	if needs_building_script and not is_instance_valid(_building_extruder_script) and not _building_script_probed:
		_building_script_probed = true
		if ResourceLoader.exists(BUILDING_EXTRUDER_PATH):
			var b_res: Resource = ResourceLoader.load(BUILDING_EXTRUDER_PATH)
			if is_instance_valid(b_res) and b_res is Script:
				_building_extruder_script = b_res as Script

	var needs_street_life_script: bool = (
		(not street_life_builder_cb.is_valid())
		or (enable_patrol_spawning and not patrol_spawner_cb.is_valid())
	)
	if needs_street_life_script:
		if not is_instance_valid(_street_life_script) and not _street_life_script_probed:
			_street_life_script_probed = true
			if ResourceLoader.exists(STREET_LIFE_POPULATOR_PATH):
				var sl_res: Resource = ResourceLoader.load(STREET_LIFE_POPULATOR_PATH)
				if is_instance_valid(sl_res) and sl_res is Script:
					_street_life_script = sl_res as Script

		var has_valid_tracker: bool = (
			typeof(_liberation_tracker) != TYPE_NIL
			and (typeof(_liberation_tracker) != TYPE_OBJECT or is_instance_valid(_liberation_tracker))
		)
		if not has_valid_tracker and is_instance_valid(_street_life_script):
			_try_init_liberation_tracker()


func _try_init_liberation_tracker() -> void:
	if not is_instance_valid(_street_life_script):
		return
	var m_info: Dictionary = _find_script_method_info(
		_street_life_script,
		&"create_liberation_tracker"
	)
	if m_info.is_empty():
		return
	var call_target: Object = _get_script_call_target(_street_life_script, m_info, true)
	if not is_instance_valid(call_target):
		return
	var arg_count: int = _get_method_arg_count(m_info)
	var tracker_v: Variant = null
	if arg_count >= 1:
		tracker_v = call_target.call(&"create_liberation_tracker", self)
	else:
		tracker_v = call_target.call(&"create_liberation_tracker")
	if typeof(tracker_v) != TYPE_NIL and (typeof(tracker_v) != TYPE_OBJECT or is_instance_valid(tracker_v)):
		if is_instance_valid(tracker_v) and tracker_v is Node:
			var tracker_node: Node = tracker_v as Node
			if not is_instance_valid(tracker_node.get_parent()):
				add_child(tracker_node)
		_liberation_tracker = tracker_v
		_owns_liberation_tracker = true
		_owns_liberation_tracker_object = is_instance_valid(tracker_v) and not (tracker_v is RefCounted)


func _mount_chunk(chunk: Vector2i) -> bool:
	if _is_exiting_tree:
		return false
	if is_chunk_loaded(chunk):
		return false
	if not _valid_chunks_set.is_empty() and not _valid_chunks_set.has(chunk):
		return false

	var chunk_root := Node3D.new()
	chunk_root.name = "Chunk_%d_%d" % [chunk.x, chunk.y]
	chunk_root.position = Vector3.ZERO
	chunk_root.set_meta(&"chunk_coord", chunk)

	# 1. Build campus buildings for chunk
	var buildings_result: Variant = _build_chunk_buildings_content(chunk, chunk_root)
	_attach_builder_output(chunk_root, buildings_result)

	# 2. Build street life / walkways / roads / props for chunk
	var street_life_result: Variant = _build_chunk_street_life_content(chunk, chunk_root)
	_attach_builder_output(chunk_root, street_life_result)

	# 3. Mount chunk_root under self and register before patrol spawning
	add_child(chunk_root)
	_loaded_chunks[chunk] = chunk_root

	# 4. Spawn and capture ambient patrols for chunk
	var spawned_bots: Array[Node3D] = []
	if enable_patrol_spawning and (patrol_spawner_cb.is_valid() or is_instance_valid(_street_life_script)):
		spawned_bots = _spawn_and_capture_chunk_patrols(chunk)
	_chunk_bots[chunk] = spawned_bots

	_total_mounted_count += 1
	if not _is_exiting_tree:
		chunk_loaded.emit(chunk, chunk_root)
	return true


func _build_chunk_buildings_content(chunk: Vector2i, chunk_root: Node3D) -> Variant:
	if building_builder_cb.is_valid():
		return _invoke_chunk_builder_callable(building_builder_cb, chunk, _building_options)

	if not is_instance_valid(_building_extruder_script):
		return null

	var m_info: Dictionary = _find_script_method_info(
		_building_extruder_script,
		&"build_chunk_buildings"
	)
	if m_info.is_empty():
		return null

	var call_target: Object = _get_script_call_target(_building_extruder_script, m_info, false)
	if not is_instance_valid(call_target):
		return null

	var argc: int = _get_method_arg_count(m_info)
	if argc <= 0:
		return call_target.call(&"build_chunk_buildings")
	if argc == 1:
		return call_target.call(&"build_chunk_buildings", chunk)
	if _get_method_arg_type(m_info, 1) == TYPE_OBJECT:
		if argc >= 3:
			return call_target.call(&"build_chunk_buildings", chunk, chunk_root, _building_options)
		return call_target.call(&"build_chunk_buildings", chunk, chunk_root)
	return call_target.call(&"build_chunk_buildings", chunk, _building_options)


func _build_chunk_street_life_content(chunk: Vector2i, chunk_root: Node3D) -> Variant:
	if street_life_builder_cb.is_valid():
		return _invoke_chunk_builder_callable(street_life_builder_cb, chunk, _street_life_options)

	if not is_instance_valid(_street_life_script):
		return null

	var m_info: Dictionary = _find_script_method_info(
		_street_life_script,
		&"build_chunk_street_life"
	)
	if m_info.is_empty():
		return null

	var call_target: Object = _get_script_call_target(_street_life_script, m_info, true)
	if not is_instance_valid(call_target):
		return null

	var eff_opts: Dictionary = _build_effective_street_life_options()
	var argc: int = _get_method_arg_count(m_info)
	if argc <= 0:
		return call_target.call(&"build_chunk_street_life")
	if argc == 1:
		return call_target.call(&"build_chunk_street_life", chunk)
	if _get_method_arg_type(m_info, 1) == TYPE_OBJECT:
		if argc >= 3:
			return call_target.call(&"build_chunk_street_life", chunk, chunk_root, eff_opts)
		return call_target.call(&"build_chunk_street_life", chunk, chunk_root)
	return call_target.call(&"build_chunk_street_life", chunk, eff_opts)


func _build_effective_street_life_options() -> Dictionary:
	var eff: Dictionary = _street_life_options.duplicate()
	var has_valid_tracker: bool = (
		typeof(_liberation_tracker) != TYPE_NIL
		and (typeof(_liberation_tracker) != TYPE_OBJECT or is_instance_valid(_liberation_tracker))
	)
	if has_valid_tracker and not eff.has("liberation_tracker"):
		eff["liberation_tracker"] = _liberation_tracker
	if not eff.has("spawn_safe_origin"):
		eff["spawn_safe_origin"] = spawn_safe_origin
	if not eff.has("spawn_safe_radius_m"):
		eff["spawn_safe_radius_m"] = spawn_safe_radius_m
	return eff


func _attach_builder_output(chunk_root: Node3D, builder_result: Variant) -> void:
	if typeof(builder_result) == TYPE_NIL:
		return
	if is_instance_valid(builder_result) and builder_result is Node:
		var res_node: Node = builder_result as Node
		if res_node != chunk_root and not is_instance_valid(res_node.get_parent()):
			chunk_root.add_child(res_node)
		return
	if typeof(builder_result) == TYPE_ARRAY:
		var arr: Array = builder_result as Array
		for item_v: Variant in arr:
			if is_instance_valid(item_v) and item_v is Node:
				var item_node: Node = item_v as Node
				if item_node != chunk_root and not is_instance_valid(item_node.get_parent()):
					chunk_root.add_child(item_node)
		return
	if typeof(builder_result) == TYPE_DICTIONARY:
		var res_dict: Dictionary = builder_result as Dictionary
		if res_dict.has("root"):
			_attach_builder_output(chunk_root, res_dict.get("root"))
		elif res_dict.has("node"):
			_attach_builder_output(chunk_root, res_dict.get("node"))
		if res_dict.has("nodes"):
			_attach_builder_output(chunk_root, res_dict.get("nodes"))


func _spawn_and_capture_chunk_patrols(chunk: Vector2i) -> Array[Node3D]:
	var target_enemies_root: Node3D = _get_or_create_effective_enemies_root()
	if not is_instance_valid(target_enemies_root):
		return []

	# Snapshot existing child instance IDs on effective_enemies_root before spawning.
	var pre_child_ids: Dictionary = {}
	for existing_child: Node in target_enemies_root.get_children():
		if is_instance_valid(existing_child):
			pre_child_ids[existing_child.get_instance_id()] = true

	var spawn_result: Variant = null
	if patrol_spawner_cb.is_valid():
		spawn_result = _invoke_patrol_spawner_callable(
			patrol_spawner_cb,
			chunk,
			target_enemies_root
		)
	elif is_instance_valid(_street_life_script):
		spawn_result = _invoke_script_patrol_spawner(chunk, target_enemies_root)

	var captured: Array[Node3D] = []
	var seen_bot_ids: Dictionary = {}

	# 1. Capture any Node3D(s) directly returned by the patrol spawner.
	_collect_returned_patrol_nodes(
		spawn_result,
		target_enemies_root,
		captured,
		seen_bot_ids
	)

	# 2. Capture any newly-added Node3D children under effective_enemies_root.
	for post_child: Node in target_enemies_root.get_children():
		if is_instance_valid(post_child) and post_child is Node3D:
			var post_id: int = post_child.get_instance_id()
			if pre_child_ids.has(post_id) or seen_bot_ids.has(post_id):
				continue
			var candidate_bot: Node3D = post_child as Node3D
			if _should_exclude_from_ambient_tracking(candidate_bot):
				continue
			seen_bot_ids[post_id] = true
			captured.append(candidate_bot)

	for bot: Node3D in captured:
		if is_instance_valid(bot):
			bot.set_meta(&"stream_chunk", chunk)

	return captured


func _collect_returned_patrol_nodes(
	spawn_result: Variant,
	target_enemies_root: Node3D,
	captured: Array[Node3D],
	seen_bot_ids: Dictionary
) -> void:
	if typeof(spawn_result) == TYPE_NIL:
		return
	if is_instance_valid(spawn_result) and spawn_result is Node3D:
		var bot_node: Node3D = spawn_result as Node3D
		if not is_instance_valid(bot_node.get_parent()) and is_instance_valid(target_enemies_root):
			target_enemies_root.add_child(bot_node)
		if not _should_exclude_from_ambient_tracking(bot_node):
			var bid: int = bot_node.get_instance_id()
			if not seen_bot_ids.has(bid):
				seen_bot_ids[bid] = true
				captured.append(bot_node)
		return
	if is_instance_valid(spawn_result) and spawn_result is Node:
		var stray_node: Node = spawn_result as Node
		if not is_instance_valid(stray_node.get_parent()) and is_instance_valid(target_enemies_root):
			target_enemies_root.add_child(stray_node)
		return
	if typeof(spawn_result) == TYPE_ARRAY:
		var raw_arr: Array = spawn_result as Array
		for elem_v: Variant in raw_arr:
			_collect_returned_patrol_nodes(elem_v, target_enemies_root, captured, seen_bot_ids)
		return
	if typeof(spawn_result) == TYPE_DICTIONARY:
		var res_dict: Dictionary = spawn_result as Dictionary
		if res_dict.has("bots"):
			_collect_returned_patrol_nodes(
				res_dict.get("bots"),
				target_enemies_root,
				captured,
				seen_bot_ids
			)
		elif res_dict.has("enemies"):
			_collect_returned_patrol_nodes(
				res_dict.get("enemies"),
				target_enemies_root,
				captured,
				seen_bot_ids
			)
		elif res_dict.has("nodes"):
			_collect_returned_patrol_nodes(
				res_dict.get("nodes"),
				target_enemies_root,
				captured,
				seen_bot_ids
			)


func _invoke_script_patrol_spawner(chunk: Vector2i, target_enemies_root: Node3D) -> Variant:
	var m_info: Dictionary = _find_script_method_info(
		_street_life_script,
		&"spawn_chunk_patrols"
	)
	if m_info.is_empty():
		return null
	var call_target: Object = _get_script_call_target(_street_life_script, m_info, true)
	if not is_instance_valid(call_target):
		return null

	var safe_tracker_arg: Variant = _resolve_tracker_arg_for_method(m_info, 2)
	var argc: int = _get_method_arg_count(m_info)
	if argc <= 0:
		return call_target.call(&"spawn_chunk_patrols")
	if argc == 1:
		return call_target.call(&"spawn_chunk_patrols", chunk)
	if argc == 2:
		return call_target.call(&"spawn_chunk_patrols", chunk, target_enemies_root)
	if argc == 3:
		return call_target.call(
			&"spawn_chunk_patrols",
			chunk,
			target_enemies_root,
			safe_tracker_arg
		)
	if argc == 4:
		if _get_method_arg_type(m_info, 2) == TYPE_VECTOR3:
			return call_target.call(
				&"spawn_chunk_patrols",
				chunk,
				target_enemies_root,
				spawn_safe_origin,
				spawn_safe_radius_m
			)
		return call_target.call(
			&"spawn_chunk_patrols",
			chunk,
			target_enemies_root,
			safe_tracker_arg,
			spawn_safe_origin
		)
	if argc == 5:
		return call_target.call(
			&"spawn_chunk_patrols",
			chunk,
			target_enemies_root,
			safe_tracker_arg,
			spawn_safe_origin,
			spawn_safe_radius_m
		)
	return call_target.call(
		&"spawn_chunk_patrols",
		chunk,
		target_enemies_root,
		safe_tracker_arg,
		spawn_safe_origin,
		spawn_safe_radius_m,
		_build_effective_street_life_options()
	)


func _invoke_chunk_builder_callable(
	cb: Callable,
	chunk: Vector2i,
	options: Dictionary
) -> Variant:
	if not cb.is_valid():
		return null
	var argc: int = cb.get_argument_count()
	if argc == 0:
		return cb.call()
	if argc == 1:
		return cb.call(chunk)
	return cb.call(chunk, options)


func _invoke_patrol_spawner_callable(
	cb: Callable,
	chunk: Vector2i,
	target_enemies_root: Node3D
) -> Variant:
	if not cb.is_valid():
		return null
	var argc: int = cb.get_argument_count()
	if argc == 0:
		return cb.call()
	if argc == 1:
		return cb.call(chunk)
	if argc == 2:
		return cb.call(chunk, target_enemies_root)
	if argc == 3:
		return cb.call(chunk, target_enemies_root, _liberation_tracker)
	if argc == 4:
		return cb.call(chunk, target_enemies_root, _liberation_tracker, spawn_safe_origin)
	return cb.call(
		chunk,
		target_enemies_root,
		_liberation_tracker,
		spawn_safe_origin,
		spawn_safe_radius_m
	)


# ==============================================================================
# 5. Chunk Eviction, Damaged Bot Preservation & Zero-Orphan Cleanup
# ==============================================================================

func _evict_chunk(chunk: Vector2i, immediate_free: bool) -> bool:
	var had_loaded_entry: bool = _loaded_chunks.has(chunk)
	var chunk_root_v: Variant = _loaded_chunks.get(chunk, null)
	_loaded_chunks.erase(chunk)

	var tracked_bots_v: Variant = _chunk_bots.get(chunk, [])
	_chunk_bots.erase(chunk)

	var chunk_root: Node3D = null
	if is_instance_valid(chunk_root_v) and chunk_root_v is Node3D:
		chunk_root = chunk_root_v as Node3D

	if not had_loaded_entry and not is_instance_valid(chunk_root):
		return false

	# Collect all unique bots tracked for this chunk + any enemy descendants under chunk_root.
	var candidate_bots: Array[Node3D] = []
	var seen_ids: Dictionary = {}

	if typeof(tracked_bots_v) == TYPE_ARRAY:
		var tracked_arr: Array = tracked_bots_v as Array
		for b_v: Variant in tracked_arr:
			if is_instance_valid(b_v) and b_v is Node3D:
				var b_node: Node3D = b_v as Node3D
				var bid: int = b_node.get_instance_id()
				if not seen_ids.has(bid):
					seen_ids[bid] = true
					candidate_bots.append(b_node)

	if is_instance_valid(chunk_root):
		_collect_enemy_descendants(chunk_root, candidate_bots, seen_ids)

	for bot: Node3D in candidate_bots:
		if not is_instance_valid(bot):
			continue

		if _is_boss_node(bot) or bool(bot.get_meta(&"is_pursuit_unit", false)):
			if not _is_exiting_tree and is_instance_valid(chunk_root) and chunk_root.is_ancestor_of(bot):
				_reparent_preserving_world_transform(bot, _get_or_create_effective_enemies_root())
			continue

		var is_dead_flag: bool = bool(bot.get(&"is_dead")) if (&"is_dead" in bot) else false
		var cur_hp: float = _read_float_prop(bot, &"hp", 100.0)
		var cur_max_hp: float = _read_float_prop(bot, &"max_hp", 100.0)

		if not is_dead_flag and cur_hp < cur_max_hp - _DAMAGE_PRESERVE_EPSILON:
			# Damaged/engaged ambient bot: preserve across chunk eviction!
			# Do NOT mark evicted_by_streamer and do NOT free it.
			if not _is_exiting_tree and is_instance_valid(chunk_root) and chunk_root.is_ancestor_of(bot):
				_reparent_preserving_world_transform(bot, _get_or_create_effective_enemies_root())
		elif not is_dead_flag:
			# Undamaged ambient patrol bot: tag FIRST so tree_exiting / _exit_tree listeners
			# observe `evicted_by_streamer == true`, then remove and free cleanly.
			bot.set_meta(&"evicted_by_streamer", true)
			if immediate_free:
				var bot_parent: Node = bot.get_parent()
				if is_instance_valid(bot_parent):
					bot_parent.remove_child(bot)
				bot.free()
			else:
				bot.queue_free()
		else:
			# Dying corpse (`is_dead == true`): do NOT set `evicted_by_streamer`.
			# Leave under enemies_root to complete its death timer.
			if not _is_exiting_tree and is_instance_valid(chunk_root) and chunk_root.is_ancestor_of(bot):
				_reparent_preserving_world_transform(bot, _get_or_create_effective_enemies_root())

	# Never accidentally destroy `_focus_target` if a test parented it inside `chunk_root`.
	if not _is_exiting_tree and is_instance_valid(chunk_root):
		if is_instance_valid(_focus_target) and chunk_root.is_ancestor_of(_focus_target):
			var fallback_parent: Node = get_parent() if is_instance_valid(get_parent()) else self
			if fallback_parent is Node3D:
				_reparent_preserving_world_transform(_focus_target, fallback_parent as Node3D)

	if is_instance_valid(chunk_root):
		if immediate_free:
			var root_parent: Node = chunk_root.get_parent()
			if is_instance_valid(root_parent):
				root_parent.remove_child(chunk_root)
			chunk_root.free()
		else:
			chunk_root.queue_free()

	_total_evicted_count += 1
	if not _is_exiting_tree:
		chunk_evicted.emit(chunk)
	return true


func _collect_enemy_descendants(
	scan_node: Node,
	out_bots: Array[Node3D],
	seen_ids: Dictionary
) -> void:
	for child: Node in scan_node.get_children():
		if not is_instance_valid(child):
			continue
		if child is Node3D and _looks_like_enemy_node(child):
			var cid: int = child.get_instance_id()
			if not seen_ids.has(cid):
				seen_ids[cid] = true
				out_bots.append(child as Node3D)
			continue
		if child.get_child_count() > 0:
			_collect_enemy_descendants(child, out_bots, seen_ids)


func _looks_like_enemy_node(node: Node) -> bool:
	if not is_instance_valid(node):
		return false
	if node.is_in_group(&"enemies") or node.is_in_group(&"boss"):
		return true
	if (&"is_boss" in node) and bool(node.get(&"is_boss")):
		return true
	if (&"hp" in node) and (&"max_hp" in node):
		return true
	return node.has_meta(&"stream_chunk")


func _is_boss_node(node: Node) -> bool:
	if not is_instance_valid(node):
		return false
	if node.is_in_group(&"boss"):
		return true
	if (&"is_boss" in node) and bool(node.get(&"is_boss")):
		return true
	return false


func _should_exclude_from_ambient_tracking(node: Node3D) -> bool:
	if not is_instance_valid(node):
		return true
	if bool(node.get_meta(&"is_pursuit_unit", false)):
		return true
	if _is_boss_node(node):
		return true
	return false


func _read_float_prop(obj: Object, prop: StringName, fallback: float) -> float:
	if not is_instance_valid(obj):
		return fallback
	if not (prop in obj):
		return fallback
	var raw_v: Variant = obj.get(prop)
	if typeof(raw_v) == TYPE_FLOAT or typeof(raw_v) == TYPE_INT:
		var val: float = float(raw_v)
		return val if is_finite(val) else fallback
	return fallback


func _get_or_create_effective_enemies_root() -> Node3D:
	if is_instance_valid(_enemies_root):
		return _enemies_root
	if is_instance_valid(_owned_enemies_root):
		return _owned_enemies_root
	if _is_exiting_tree:
		return null
	var created_root := Node3D.new()
	created_root.name = "StreamedEnemiesRoot"
	add_child(created_root)
	_owned_enemies_root = created_root
	return _owned_enemies_root


func _reparent_preserving_world_transform(node: Node3D, new_parent: Node3D) -> void:
	if not is_instance_valid(node) or not is_instance_valid(new_parent):
		return
	var old_parent: Node = node.get_parent()
	if is_instance_valid(old_parent) and old_parent == new_parent:
		return
	var both_in_tree: bool = node.is_inside_tree() and new_parent.is_inside_tree()
	var saved_global: Transform3D = node.global_transform if both_in_tree else node.transform
	if is_instance_valid(old_parent):
		old_parent.remove_child(node)
	new_parent.add_child(node)
	if both_in_tree and node.is_inside_tree() and saved_global.is_finite():
		node.global_transform = saved_global
	elif saved_global.is_finite():
		node.transform = saved_global


func _free_owned_enemies_root() -> void:
	if not is_instance_valid(_owned_enemies_root):
		_owned_enemies_root = null
		return
	for child: Node in _owned_enemies_root.get_children():
		if is_instance_valid(child):
			var child_dead: bool = bool(child.get(&"is_dead")) if (&"is_dead" in child) else false
			if not child_dead:
				child.set_meta(&"evicted_by_streamer", true)
	var parent_node: Node = _owned_enemies_root.get_parent()
	if is_instance_valid(parent_node):
		parent_node.remove_child(_owned_enemies_root)
	_owned_enemies_root.free()
	_owned_enemies_root = null


# ==============================================================================
# 6. Script Reflection & Helper Resource Hygiene
# ==============================================================================

func _find_script_method_info(script_res: Script, method_name: StringName) -> Dictionary:
	if not is_instance_valid(script_res):
		return {}
	var target_str: String = String(method_name)
	var cur_script: Script = script_res
	while is_instance_valid(cur_script):
		var method_list: Array[Dictionary] = cur_script.get_script_method_list()
		for m_info: Dictionary in method_list:
			if str(m_info.get("name", "")) == target_str:
				return m_info
		cur_script = cur_script.get_base_script()
	return {}


func _get_method_arg_count(m_info: Dictionary) -> int:
	var args_v: Variant = m_info.get("args", [])
	if typeof(args_v) == TYPE_ARRAY:
		return (args_v as Array).size()
	return 0


func _get_method_arg_type(m_info: Dictionary, arg_index: int) -> int:
	var args_v: Variant = m_info.get("args", [])
	if typeof(args_v) != TYPE_ARRAY:
		return TYPE_NIL
	var args_arr: Array = args_v as Array
	if arg_index < 0 or arg_index >= args_arr.size():
		return TYPE_NIL
	var entry_v: Variant = args_arr[arg_index]
	if typeof(entry_v) != TYPE_DICTIONARY:
		return TYPE_NIL
	var entry_dict: Dictionary = entry_v as Dictionary
	var type_v: Variant = entry_dict.get("type", TYPE_NIL)
	if typeof(type_v) == TYPE_INT:
		return type_v as int
	return TYPE_NIL


func _get_script_call_target(
	script_res: Script,
	m_info: Dictionary,
	is_street_life: bool
) -> Object:
	if not is_instance_valid(script_res):
		return null
	var flags_v: Variant = m_info.get("flags", 0)
	var flags: int = int(flags_v) if typeof(flags_v) == TYPE_INT else 0
	if (flags & METHOD_FLAG_STATIC) != 0:
		return script_res

	if is_street_life:
		if is_instance_valid(_street_life_helper):
			return _street_life_helper
		if script_res.can_instantiate():
			var inst_v: Variant = script_res.call(&"new")
			if is_instance_valid(inst_v) and inst_v is Object:
				_street_life_helper = inst_v as Object
				return _street_life_helper
		return null

	if is_instance_valid(_building_extruder_helper):
		return _building_extruder_helper
	if script_res.can_instantiate():
		var b_inst_v: Variant = script_res.call(&"new")
		if is_instance_valid(b_inst_v) and b_inst_v is Object:
			_building_extruder_helper = b_inst_v as Object
			return _building_extruder_helper
	return null


func _get_method_arg_class_name(m_info: Dictionary, arg_index: int) -> String:
	var args_v: Variant = m_info.get("args", [])
	if typeof(args_v) != TYPE_ARRAY:
		return ""
	var args_arr: Array = args_v as Array
	if arg_index < 0 or arg_index >= args_arr.size():
		return ""
	var entry_v: Variant = args_arr[arg_index]
	if typeof(entry_v) != TYPE_DICTIONARY:
		return ""
	var entry_dict: Dictionary = entry_v as Dictionary
	return str(entry_dict.get("class_name", ""))


func _resolve_tracker_arg_for_method(m_info: Dictionary, arg_index: int) -> Variant:
	var expected_type: int = _get_method_arg_type(m_info, arg_index)
	if expected_type == TYPE_NIL:
		return _liberation_tracker
	if expected_type == TYPE_OBJECT:
		if not is_instance_valid(_liberation_tracker):
			return null
		var req_class: String = _get_method_arg_class_name(m_info, arg_index)
		if req_class == "Node" and not (_liberation_tracker is Node):
			return null
		if req_class == "Node3D" and not (_liberation_tracker is Node3D):
			return null
		if req_class == "RefCounted" and not (_liberation_tracker is RefCounted):
			return null
		return _liberation_tracker
	if typeof(_liberation_tracker) == expected_type:
		return _liberation_tracker
	return null


func _dispose_owned_liberation_tracker() -> void:
	if _owns_liberation_tracker_object and is_instance_valid(_liberation_tracker):
		if _liberation_tracker is Object and not (_liberation_tracker is RefCounted):
			_free_helper_object(_liberation_tracker as Object)
	_liberation_tracker = null
	_owns_liberation_tracker = false
	_owns_liberation_tracker_object = false


func _clear_procgen_static_caches() -> void:
	_invoke_zero_arg_clear_cache(_street_life_script)
	_invoke_zero_arg_clear_cache(_building_extruder_script)


func _invoke_zero_arg_clear_cache(script_res: Script) -> void:
	if not is_instance_valid(script_res):
		return
	var m_info: Dictionary = _find_script_method_info(script_res, &"clear_cache")
	if m_info.is_empty():
		return
	var flags_v: Variant = m_info.get("flags", 0)
	var flags: int = int(flags_v) if typeof(flags_v) == TYPE_INT else 0
	if (flags & METHOD_FLAG_STATIC) != 0 and _get_method_arg_count(m_info) == 0:
		script_res.call(&"clear_cache")


func _free_helper_object(helper_obj: Object) -> void:
	if not is_instance_valid(helper_obj):
		return
	if helper_obj is RefCounted:
		return
	if helper_obj is Node:
		var helper_node: Node = helper_obj as Node
		var p_node: Node = helper_node.get_parent()
		if is_instance_valid(p_node):
			p_node.remove_child(helper_node)
		helper_node.free()
	else:
		helper_obj.free()


func _release_dynamic_helpers() -> void:
	_free_helper_object(_building_extruder_helper)
	_building_extruder_helper = null
	_free_helper_object(_street_life_helper)
	_street_life_helper = null
	_dispose_owned_liberation_tracker()
	_building_extruder_script = null
	_street_life_script = null
	_building_script_probed = false
	_street_life_script_probed = false
	_building_options.clear()
	_street_life_options.clear()
	_valid_chunks_set.clear()
	_non_empty_chunks.clear()
	_campus_chunks_initialized = false
