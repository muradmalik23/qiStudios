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

# Radii are measured from the focus to chunk CENTRES (160 m chunks). Tuned for the full 1:1 campus
# (25x29 chunk grid): everything outside the active/preload rings is covered by the always-loaded
# CampusFarLodBuilder silhouette layer, so these only bound full-detail meshes + collision.
@export var active_radius_m: float = 280.0
@export var preload_radius_m: float = 380.0
@export var evict_radius_m: float = 450.0
## Hard cap on chunk mounts per frame. At least one mount always happens when work is pending;
## further mounts in the same frame only while `mount_time_budget_ms` is not exhausted.
@export var max_mounts_per_frame: int = 2
@export var mount_time_budget_ms: float = 6.0
## Host/offline: stream around the union of the primary focus and every Node3D in group "player"
## (so collision exists around all connected players). Clients (non-server peers) only stream
## around their own focus/camera. Capture tooling turns this off.
@export var include_player_group_foci: bool = true
## The pending queue is only rebuilt when some focus moved more than this (or the loaded set changed).
@export var queue_rebuild_move_m: float = 4.0
@export var spawn_safe_origin: Vector3 = Vector3(0.0, 0.3, 42.0)
@export var spawn_safe_radius_m: float = 75.0
@export var enable_patrol_spawning: bool = false  # Map must never add children into World/Enemies (Net P0); opt-in via setup options
## Build building payloads on WorkerThreadPool (OsmBuildingExtruder threaded API) so the main thread
## only instantiates meshes. Only used when no `building_builder_cb` is injected and the API exists.
## force_update_streaming(flush=true) / prime_at_position stay fully synchronous.
@export var threaded_building_builds: bool = true
@export var max_inflight_builds: int = 2
## Deferred heavy items (landmark builders) are pumped one per frame only while the frame's
## streaming work so far is below this budget.
@export var deferred_build_budget_ms: float = 2.0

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

# Multi-focus + queue throttling + far-LOD linkage.
var _extra_foci_xz: PackedVector2Array = PackedVector2Array()
var _queue_foci_snapshot: PackedVector2Array = PackedVector2Array()
var _queue_dirty: bool = true
var _far_lod: Node = null
var _last_mount_ms: float = 0.0
var _max_mount_ms: float = 0.0
var _last_frame_mount_ms: float = 0.0
var _max_frame_mount_ms: float = 0.0
# Per-phase mount timing (perf attribution): phase -> max ms / sum ms; _mount_phase_n mounts.
var _mount_phase_max: Dictionary = {}
var _mount_phase_sum: Dictionary = {}
var _mount_phase_n: int = 0

# Threaded building payloads.
var _threaded_probed: bool = false
var _threaded_ok: bool = false
var _inflight: Dictionary = {}       # Vector2i -> WorkerThreadPool task id
var _inflight_out: Dictionary = {}   # Vector2i -> holder Dictionary {"payload": Dictionary}
var _ready_payloads: Dictionary = {} # Vector2i -> payload Dictionary
var _ready_sl_plans: Dictionary = {} # Vector2i -> street-life placement plan (computed on the worker thread)
# Street-life placement runs on the payload worker too (OsmStreetLifePopulator.compute_chunk_street_life_plan);
# only emit_chunk_street_life_plan (~1 ms) stays on the main thread. Probed once.
var _sl_thread_probed: bool = false
var _sl_thread_ok: bool = false
var _deferred_work: Array = []       # [payload, root]
var _max_deferred_ms: float = 0.0


# ==============================================================================
# 1. Lifecycle & Teardown Hygiene
# ==============================================================================

static func clear_cache() -> void:
	wait_all_payload_tasks()
	_live_tree_instances = 0


## Process-wide registry of in-flight generate_chunk_payload tasks (task id -> true). Teardown code
## (e.g. OsmBuildingExtruder.clear_cache) may call wait_all_payload_tasks() before freeing caches.
static var _all_payload_tasks: Dictionary = {}


static func wait_all_payload_tasks() -> void:
	for tid_v: Variant in _all_payload_tasks.keys():
		WorkerThreadPool.wait_for_task_completion(int(tid_v))
	_all_payload_tasks.clear()


func _enter_tree() -> void:
	_is_exiting_tree = false
	_live_tree_instances += 1
	add_to_group(&"campus_chunk_streamer")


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
	_refresh_extra_foci()

	if _evict_out_of_range_chunks(focus_xz, radii.z, true) > 0:
		_queue_dirty = true
	if _queue_needs_rebuild(focus_xz):
		_rebuild_pending_queue(focus_xz, radii.x, radii.y)

	var frame_budget: int = maxi(0, max_mounts_per_frame)
	_last_frame_mount_ms = 0.0
	if _use_threaded_builds():
		_threaded_step(focus_xz, radii.z, frame_budget, maxf(0.0, mount_time_budget_ms))
		_max_frame_mount_ms = maxf(_max_frame_mount_ms, _last_frame_mount_ms)
	elif frame_budget > 0 and not _pending_queue.is_empty():
		_mount_from_pending_queue(frame_budget, maxf(0.0, mount_time_budget_ms))
		_max_frame_mount_ms = maxf(_max_frame_mount_ms, _last_frame_mount_ms)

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
			_sl_thread_probed = false
			_sl_thread_ok = false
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
	_refresh_extra_foci()

	_evict_out_of_range_chunks(focus_xz, eff_evict, true)
	_rebuild_pending_queue(focus_xz, eff_active, eff_preload)

	var mounted_now: int = 0
	if synchronous_active_ring:
		while not _pending_queue.is_empty():
			var next_chunk: Vector2i = _pending_queue[0]
			if _foci_distance_m(next_chunk, focus_xz) <= eff_active:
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
	_refresh_extra_foci()

	var evicted_now: int = _evict_out_of_range_chunks(focus_xz, eff_evict, true)
	_rebuild_pending_queue(focus_xz, eff_active, eff_preload)

	var mounted_now: int = 0
	if flush_all_queued:
		mounted_now += _flush_threaded_work(focus_xz, eff_evict)
		_rebuild_pending_queue(focus_xz, eff_active, eff_preload)
	var mount_budget: int = (
		_pending_queue.size()
		if flush_all_queued
		else maxi(0, max_mounts_per_frame)
	)
	mounted_now += _mount_from_pending_queue(
		mount_budget, -1.0 if flush_all_queued else maxf(0.0, mount_time_budget_ms)
	)
	if flush_all_queued:
		_drain_deferred_all()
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
	_cancel_threaded_work()
	_pending_queue.clear()
	_queue_dirty = true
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
		"mount_time_budget_ms": mount_time_budget_ms,
		"chunk_size_m": CHUNK_SIZE_M,
		"extra_foci_count": _extra_foci_xz.size(),
		"include_player_group_foci": include_player_group_foci,
		"last_mount_ms": _last_mount_ms,
		"max_mount_ms": _max_mount_ms,
		"last_frame_mount_ms": _last_frame_mount_ms,
		"max_frame_mount_ms": _max_frame_mount_ms,
		"far_lod_linked": is_instance_valid(_far_lod),
		"threaded_builds": _threaded_ok and threaded_building_builds,
		"inflight_builds": _inflight.size(),
		"ready_payloads": _ready_payloads.size(),
		"deferred_items": _deferred_work.size(),
		"max_deferred_ms": _max_deferred_ms,
		"mount_phase_max_ms": _mount_phase_max.duplicate(),
		"mount_phase_avg_ms": _mount_phase_avg(),
		"mount_phase_count": _mount_phase_n,
	}


func _mount_phase_avg() -> Dictionary:
	var out: Dictionary = {}
	for k_v: Variant in _mount_phase_sum.keys():
		out[k_v] = float(_mount_phase_sum[k_v]) / float(maxi(1, _mount_phase_n))
	return out


## Resets the max mount timing counters (perf tooling).
func reset_mount_timing_stats() -> void:
	_max_mount_ms = 0.0
	_max_frame_mount_ms = 0.0
	_max_deferred_ms = 0.0
	_mount_phase_max.clear()
	_mount_phase_sum.clear()
	_mount_phase_n = 0


## Positions (XZ) of every focus used for streaming this frame (primary first).
func get_streaming_foci_xz() -> PackedVector2Array:
	var out := PackedVector2Array()
	if _has_focus_pos:
		out.append(Vector2(_last_focus_pos.x, _last_focus_pos.z))
	out.append_array(_extra_foci_xz)
	return out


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
		var dist: float = _foci_distance_m(chunk, focus_xz)
		if dist > eff_evict:
			if _evict_chunk(chunk, immediate_free):
				evicted_count += 1
	return evicted_count


## Distance from chunk centre to the nearest streaming focus (primary + extra player foci).
func _foci_distance_m(chunk: Vector2i, focus_xz: Vector2) -> float:
	var d: float = get_chunk_distance_m(chunk, focus_xz)
	if _extra_foci_xz.is_empty() and _stream_foci_eff.is_empty():
		return d
	var center_xz := Vector2((float(chunk.x) + 0.5) * CHUNK_SIZE_M, (float(chunk.y) + 0.5) * CHUNK_SIZE_M)
	for p: Vector2 in _extra_foci_xz:
		d = minf(d, p.distance_to(center_xz))
	# temporary stream foci: distance scaled so `radius` (+ half a chunk) maps onto the active ring
	for f: Vector3 in _stream_foci_eff:
		d = minf(d, Vector2(f.x, f.y).distance_to(center_xz) * f.z)
	return d


func _is_streaming_authority() -> bool:
	if not is_inside_tree():
		return true
	var mp: MultiplayerAPI = multiplayer
	if mp == null or not mp.has_multiplayer_peer():
		return true
	return mp.is_server()


func _refresh_extra_foci() -> void:
	_prune_stream_foci()
	_extra_foci_xz.clear()
	if not include_player_group_foci or not is_inside_tree() or not _is_streaming_authority():
		return
	for n: Node in get_tree().get_nodes_in_group(&"player"):
		if n == _focus_target or not (n is Node3D) or not (n as Node3D).is_inside_tree():
			continue
		var p: Vector3 = (n as Node3D).global_position
		if p.is_finite():
			_extra_foci_xz.append(Vector2(p.x, p.z))


# ==============================================================================
# Temporary stream foci (Match CityBus pre-stream, docs/pve/requests/match_to_map_stream_preload.md)
# ==============================================================================

const STREAM_FOCUS_SNAP_M: float = 8.0
const STREAM_FOCUS_MIN_RADIUS_M: float = 16.0
const STREAM_FOCUS_MAX_RADIUS_M: float = 800.0
const STREAM_FOCUS_MAX_DURATION_S: float = 600.0

## key Vector2i (pos snapped to STREAM_FOCUS_SNAP_M) -> [Vector2 xz, float radius_m, int expire_msec]
var _stream_foci: Dictionary = {}
## Live foci as (x, z, distance scale) for _foci_distance_m; rebuilt whenever _stream_foci changes.
var _stream_foci_eff: PackedVector3Array = PackedVector3Array()


## Adds (or extends) a temporary extra streaming focus at `pos` (XZ). Chunks within `radius` mount with
## normal priority and nothing within `radius` (nor around the real players) is evicted until `duration`
## seconds have passed. Calling it again for the same pos extends the expiry (and keeps the larger radius).
## TerrainStreamer collision tiles and RoadStreamer read the live foci via get_stream_focus_points().
## Works on host/offline and on clients (each peer streams for itself).
func request_stream_focus(pos: Vector3, radius: float, duration: float) -> void:
	if not pos.is_finite() or not is_finite(radius) or not is_finite(duration) or duration <= 0.0:
		return
	var r: float = clampf(radius, STREAM_FOCUS_MIN_RADIUS_M, STREAM_FOCUS_MAX_RADIUS_M)
	var exp_ms: int = Time.get_ticks_msec() + int(minf(duration, STREAM_FOCUS_MAX_DURATION_S) * 1000.0)
	var key := Vector2i(roundi(pos.x / STREAM_FOCUS_SNAP_M), roundi(pos.z / STREAM_FOCUS_SNAP_M))
	if _stream_foci.has(key):
		var e: Array = _stream_foci[key]
		e[1] = maxf(float(e[1]), r)
		e[2] = maxi(int(e[2]), exp_ms)
	else:
		_stream_foci[key] = [Vector2(pos.x, pos.z), r, exp_ms]
	_rebuild_stream_foci_eff()


func clear_stream_foci() -> void:
	_stream_foci.clear()
	_rebuild_stream_foci_eff()


## Live (non-expired) temporary foci as Vector3(x, z, radius_m).
func get_stream_focus_points() -> PackedVector3Array:
	_prune_stream_foci()
	var out := PackedVector3Array()
	for e_v: Variant in _stream_foci.values():
		var e: Array = e_v
		var p: Vector2 = e[0]
		out.append(Vector3(p.x, p.y, float(e[1])))
	return out


func get_stream_focus_count() -> int:
	_prune_stream_foci()
	return _stream_foci.size()


func _prune_stream_foci() -> void:
	if _stream_foci.is_empty():
		return
	var now: int = Time.get_ticks_msec()
	var gone: Array = []
	for k: Variant in _stream_foci.keys():
		if int((_stream_foci[k] as Array)[2]) <= now:
			gone.append(k)
	if gone.is_empty():
		return
	for k: Variant in gone:
		_stream_foci.erase(k)
	_rebuild_stream_foci_eff()


func _rebuild_stream_foci_eff() -> void:
	_stream_foci_eff.clear()
	var act: float = maxf(1.0, _get_effective_radii().x)
	for e_v: Variant in _stream_foci.values():
		var e: Array = e_v
		var p: Vector2 = e[0]
		_stream_foci_eff.append(Vector3(p.x, p.y, act / (float(e[1]) + CHUNK_SIZE_M * 0.5)))
	_queue_dirty = true


func _queue_needs_rebuild(focus_xz: Vector2) -> bool:
	var cur := PackedVector2Array([focus_xz])
	cur.append_array(_extra_foci_xz)
	var dirty: bool = _queue_dirty or cur.size() != _queue_foci_snapshot.size()
	if not dirty:
		var lim: float = maxf(0.0, queue_rebuild_move_m)
		for i: int in cur.size():
			if cur[i].distance_to(_queue_foci_snapshot[i]) > lim:
				dirty = true
				break
	return dirty


func _get_far_lod() -> Node:
	if is_instance_valid(_far_lod) and _far_lod.is_inside_tree():
		return _far_lod
	_far_lod = null
	if is_inside_tree():
		var n: Node = get_tree().get_first_node_in_group(&"campus_far_lod")
		if n != null and n.has_method(&"set_chunk_near"):
			_far_lod = n
	return _far_lod


func _notify_far_lod(chunk: Vector2i, near: bool) -> void:
	var fl: Node = _get_far_lod()
	if fl != null:
		fl.call(&"set_chunk_near", chunk, near)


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
		var dist: float = _foci_distance_m(chunk, focus_xz)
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
	_queue_foci_snapshot = PackedVector2Array([focus_xz])
	_queue_foci_snapshot.append_array(_extra_foci_xz)
	_queue_dirty = false


func _refresh_ring_pending_counts(focus_xz: Vector2, eff_active: float) -> void:
	var active_cnt: int = 0
	var preload_cnt: int = 0
	for chunk: Vector2i in _pending_queue:
		if _foci_distance_m(chunk, focus_xz) <= eff_active:
			active_cnt += 1
		else:
			preload_cnt += 1
	_active_ring_pending_count = active_cnt
	_preload_ring_pending_count = preload_cnt


## budget = max mounts; time_budget_ms < 0 => no time limit. The first mount always happens.
func _mount_from_pending_queue(budget: int, time_budget_ms: float = -1.0) -> int:
	if budget <= 0 or _pending_queue.is_empty():
		return 0
	var t0: int = Time.get_ticks_usec()
	var mounted_count: int = 0
	while mounted_count < budget and not _pending_queue.is_empty():
		if mounted_count > 0 and time_budget_ms >= 0.0:
			if float(Time.get_ticks_usec() - t0) / 1000.0 + _last_mount_ms > time_budget_ms:
				break
		var next_chunk: Vector2i = _pending_queue[0]
		_pending_queue.remove_at(0)
		if is_chunk_loaded(next_chunk):
			continue
		var tm: int = Time.get_ticks_usec()
		if _mount_chunk(next_chunk):
			mounted_count += 1
			_last_mount_ms = float(Time.get_ticks_usec() - tm) / 1000.0
			_max_mount_ms = maxf(_max_mount_ms, _last_mount_ms)
	_last_frame_mount_ms = float(Time.get_ticks_usec() - t0) / 1000.0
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


func _mount_chunk(chunk: Vector2i, payload: Dictionary = {}, sl_plan: Dictionary = {}) -> bool:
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
	var pt: int = Time.get_ticks_usec()

	# 1. Build campus buildings for chunk (threaded payload -> instantiate, else synchronous build)
	# Hysteresis: while deferred heavy items (landmarks) are still pending, the chunk's far cell stays
	# visible (the far shells sit inset inside the real buildings) and fades out only once the last
	# deferred item is instantiated.
	var far_handoff_deferred: bool = false
	if not payload.is_empty() and is_instance_valid(_building_extruder_script):
		var b_node_v: Variant = _building_extruder_script.call(&"instantiate_chunk_payload", payload)
		if is_instance_valid(b_node_v) and b_node_v is Node3D:
			chunk_root.add_child(b_node_v as Node3D)
			if int(_building_extruder_script.call(&"deferred_remaining", payload)) > 0:
				_deferred_work.append([payload, b_node_v, chunk])
				far_handoff_deferred = true
	else:
		var buildings_result: Variant = _build_chunk_buildings_content(chunk, chunk_root)
		_attach_builder_output(chunk_root, buildings_result)

	pt = _mount_phase_mark(&"buildings", pt)
	# 2. Build street life / walkways / roads / props for chunk
	var street_life_result: Variant = null
	if not sl_plan.is_empty() and _sl_thread_ok and is_instance_valid(_street_life_script):
		street_life_result = _street_life_script.call(&"emit_chunk_street_life_plan", sl_plan)
	else:
		street_life_result = _build_chunk_street_life_content(chunk, chunk_root)
	_attach_builder_output(chunk_root, street_life_result)

	pt = _mount_phase_mark(&"street_life", pt)
	# 3. Mount chunk_root under self and register before patrol spawning
	add_child(chunk_root)
	_loaded_chunks[chunk] = chunk_root

	pt = _mount_phase_mark(&"add_child", pt)
	# 4. Spawn and capture ambient patrols for chunk
	var spawned_bots: Array[Node3D] = []
	if enable_patrol_spawning and (patrol_spawner_cb.is_valid() or is_instance_valid(_street_life_script)):
		spawned_bots = _spawn_and_capture_chunk_patrols(chunk)
	_chunk_bots[chunk] = spawned_bots
	pt = _mount_phase_mark(&"patrols", pt)

	_total_mounted_count += 1
	if not far_handoff_deferred:
		_notify_far_lod(chunk, true)
	if not _is_exiting_tree:
		chunk_loaded.emit(chunk, chunk_root)
	_mount_phase_mark(&"signal", pt)
	_mount_phase_n += 1
	return true


func _mount_phase_mark(phase: StringName, since_usec: int) -> int:
	var now: int = Time.get_ticks_usec()
	var ms: float = float(now - since_usec) / 1000.0
	_mount_phase_max[phase] = maxf(float(_mount_phase_max.get(phase, 0.0)), ms)
	_mount_phase_sum[phase] = float(_mount_phase_sum.get(phase, 0.0)) + ms
	return now


# ---- Threaded building payloads (OsmBuildingExtruder threaded API) ----

func _use_threaded_builds() -> bool:
	if not threaded_building_builds or building_builder_cb.is_valid():
		return false
	if not _threaded_probed and is_instance_valid(_building_extruder_script):
		_threaded_probed = true
		_threaded_ok = true
		for m: StringName in [&"prepare_threaded_build", &"generate_chunk_payload",
				&"instantiate_chunk_payload", &"build_next_deferred", &"deferred_remaining"]:
			if _find_script_method_info(_building_extruder_script, m).is_empty():
				_threaded_ok = false
				break
		if _threaded_ok:
			_building_extruder_script.call(&"prepare_threaded_build")
	return _threaded_ok


static func _thread_generate_payload(script: Script, chunk: Vector2i, opts: Dictionary, holder: Dictionary,
		sl_script: Script = null, sl_opts: Dictionary = {}) -> void:
	var p: Variant = script.call(&"generate_chunk_payload", chunk, opts)
	holder["payload"] = p if typeof(p) == TYPE_DICTIONARY else {}
	if sl_script != null:
		var sp: Variant = sl_script.call(&"compute_chunk_street_life_plan", chunk, sl_opts)
		holder["sl_plan"] = sp if typeof(sp) == TYPE_DICTIONARY else {}


## Street-life script usable for threaded placement (prewarmed on first use), else null.
func _sl_thread_script() -> Script:
	if not _sl_thread_probed:
		if street_life_builder_cb.is_valid() or not is_instance_valid(_street_life_script):
			return null
		_sl_thread_probed = true
		_sl_thread_ok = true
		for m: StringName in [&"prewarm_threaded_plan", &"compute_chunk_street_life_plan", &"emit_chunk_street_life_plan"]:
			if _find_script_method_info(_street_life_script, m).is_empty():
				_sl_thread_ok = false
				break
		if _sl_thread_ok:
			_street_life_script.call(&"prewarm_threaded_plan")
	return _street_life_script if _sl_thread_ok else null


## Plain-data copy of the street-life options for worker threads (no Node references).
func _sl_thread_options() -> Dictionary:
	var eff: Dictionary = _build_effective_street_life_options()
	for k_v: Variant in eff.keys():
		if typeof(eff[k_v]) == TYPE_OBJECT:
			eff.erase(k_v)
	return eff


func _threaded_step(focus_xz: Vector2, eff_evict: float, budget: int, time_budget_ms: float) -> void:
	var t0: int = Time.get_ticks_usec()
	_collect_finished_builds(focus_xz, eff_evict, false)

	# Mount ready payloads nearest-first (first one always; more while within budget).
	if budget > 0 and not _ready_payloads.is_empty():
		var order: Array[Vector2i] = []
		var dists := PackedFloat64Array()
		for k_v: Variant in _ready_payloads.keys():
			order.append(k_v as Vector2i)
			dists.append(_foci_distance_m(k_v as Vector2i, focus_xz))
		_sort_chunks_by_distance(order, dists)
		var mounted: int = 0
		for c: Vector2i in order:
			if mounted >= budget:
				break
			if mounted > 0 and float(Time.get_ticks_usec() - t0) / 1000.0 + _last_mount_ms > time_budget_ms:
				break
			var p: Dictionary = _ready_payloads[c]
			var slp: Dictionary = _ready_sl_plans.get(c, {})
			_ready_payloads.erase(c)
			_ready_sl_plans.erase(c)
			_pending_queue.erase(c)
			var tm: int = Time.get_ticks_usec()
			if _mount_chunk(c, p, slp):
				mounted += 1
				_last_mount_ms = float(Time.get_ticks_usec() - tm) / 1000.0
				_max_mount_ms = maxf(_max_mount_ms, _last_mount_ms)

	# Launch new background builds in queue (priority) order.
	var max_inflight: int = maxi(1, max_inflight_builds)
	if _inflight.size() < max_inflight and not _pending_queue.is_empty():
		var opts: Dictionary = _building_options.duplicate(true)
		var sl_scr: Script = _sl_thread_script()
		var sl_opts: Dictionary = _sl_thread_options() if sl_scr != null else {}
		for c: Vector2i in _pending_queue:
			if _inflight.size() >= max_inflight:
				break
			if _inflight.has(c) or _ready_payloads.has(c) or is_chunk_loaded(c):
				continue
			var holder: Dictionary = {}
			var tid: int = WorkerThreadPool.add_task(
				_thread_generate_payload.bind(_building_extruder_script, c, opts, holder, sl_scr, sl_opts),
				false, "chunk_building_payload"
			)
			_inflight[c] = tid
			_all_payload_tasks[tid] = true
			_inflight_out[c] = holder

	# One deferred heavy item per frame, only if the frame is still cheap.
	if float(Time.get_ticks_usec() - t0) / 1000.0 < maxf(0.0, deferred_build_budget_ms):
		_pump_one_deferred()
	_last_frame_mount_ms = float(Time.get_ticks_usec() - t0) / 1000.0


func _collect_finished_builds(focus_xz: Vector2, eff_evict: float, wait_all: bool) -> void:
	for c_v: Variant in _inflight.keys():
		var c: Vector2i = c_v as Vector2i
		var tid: int = int(_inflight[c])
		if not wait_all and not WorkerThreadPool.is_task_completed(tid):
			continue
		WorkerThreadPool.wait_for_task_completion(tid)
		_all_payload_tasks.erase(tid)
		var holder: Dictionary = _inflight_out.get(c, {})
		_inflight.erase(c)
		_inflight_out.erase(c)
		if is_chunk_loaded(c) or _foci_distance_m(c, focus_xz) > eff_evict:
			continue
		var p_v: Variant = holder.get("payload", {})
		# Empty payload => _mount_chunk falls back to the synchronous builder.
		_ready_payloads[c] = p_v if typeof(p_v) == TYPE_DICTIONARY else {}
		var sp_v: Variant = holder.get("sl_plan", {})
		if typeof(sp_v) == TYPE_DICTIONARY and not (sp_v as Dictionary).is_empty():
			_ready_sl_plans[c] = sp_v
	for r_v: Variant in _ready_payloads.keys():
		var r: Vector2i = r_v as Vector2i
		if is_chunk_loaded(r) or _foci_distance_m(r, focus_xz) > eff_evict:
			_ready_payloads.erase(r)
			_ready_sl_plans.erase(r)


## Synchronously completes every in-flight build and mounts all ready payloads in range.
func _flush_threaded_work(focus_xz: Vector2, eff_evict: float) -> int:
	if _inflight.is_empty() and _ready_payloads.is_empty():
		return 0
	_collect_finished_builds(focus_xz, eff_evict, true)
	var mounted: int = 0
	for c_v: Variant in _ready_payloads.keys():
		var c: Vector2i = c_v as Vector2i
		var p: Dictionary = _ready_payloads[c]
		_pending_queue.erase(c)
		if _mount_chunk(c, p, _ready_sl_plans.get(c, {})):
			mounted += 1
	_ready_payloads.clear()
	_ready_sl_plans.clear()
	return mounted


func _pump_one_deferred() -> bool:
	while not _deferred_work.is_empty():
		var item: Array = _deferred_work[0]
		var root_v: Variant = item[1]
		if not is_instance_valid(root_v) or (root_v as Node).is_queued_for_deletion():
			_deferred_work.remove_at(0)
			continue
		var tm: int = Time.get_ticks_usec()
		var more: bool = bool(_building_extruder_script.call(&"build_next_deferred", item[0], root_v))
		_max_deferred_ms = maxf(_max_deferred_ms, float(Time.get_ticks_usec() - tm) / 1000.0)
		if not more:
			_deferred_work.remove_at(0)
			_finish_deferred_handoff(item)
		return true
	return false


## Far->near handoff for a chunk whose last deferred item just finished (no other pending items).
func _finish_deferred_handoff(item: Array) -> void:
	if item.size() < 3:
		return
	var ch: Vector2i = item[2]
	for other: Array in _deferred_work:
		if other.size() >= 3 and other[2] == ch:
			return
	if is_chunk_loaded(ch):
		_notify_far_lod(ch, true)


func _drain_deferred_all() -> void:
	var guard: int = 100000
	while not _deferred_work.is_empty() and guard > 0:
		guard -= 1
		if not _pump_one_deferred():
			break


func _cancel_threaded_work() -> void:
	for c_v: Variant in _inflight.keys():
		var tid: int = int(_inflight[c_v])
		if _all_payload_tasks.has(tid):
			_all_payload_tasks.erase(tid)
			WorkerThreadPool.wait_for_task_completion(tid)
	_inflight.clear()
	_inflight_out.clear()
	_ready_payloads.clear()
	_ready_sl_plans.clear()
	_deferred_work.clear()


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
	_queue_dirty = true
	if not _is_exiting_tree:
		_notify_far_lod(chunk, false)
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
	# Join EVERY in-flight payload task (they run building + street-life builders) before any cache is touched;
	# street life is cleared first, so it must not rely on the extruder/registry clear doing the wait.
	wait_all_payload_tasks()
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
	_sl_thread_probed = false
	_sl_thread_ok = false
	_building_options.clear()
	_street_life_options.clear()
	_valid_chunks_set.clear()
	_non_empty_chunks.clear()
	_campus_chunks_initialized = false
