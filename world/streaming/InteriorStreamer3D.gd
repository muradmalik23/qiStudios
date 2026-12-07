class_name InteriorStreamer3D
extends Node3D
## 3-Tier Hysteresis Campus Interior Streamer, Indoor Weather/Fog Suppressor,
## Exterior Shell Swapper & Basement Apron Collision Exception Manager (Milestone M4B).
##
## Runs at `process_priority = 100` and `process_physics_priority = 100` so indoor
## fog/rain clamping executes deterministically AFTER `WeatherTimeController` (priority 0)
## without mutating any `GraphicsPresetManager`-owned boolean toggles.

const PurdueInteriorBuilderScript = preload("res://procgen/PurdueInteriorBuilder.gd")

const TIER_UNLOADED: int = -1
const TIER_0_SHELL: int = 0
const TIER_1_LOBBY: int = 1
const TIER_2_DEEP: int = 2

const TIER1_ENTER_DIST_M: float = 65.0
const TIER1_EXIT_DIST_M: float = 82.0
const TIER2_ENTER_DIST_M: float = 18.0
const TIER2_EXIT_DIST_M: float = 28.0

const INDOOR_VOLUMETRIC_FOG_MAX: float = 0.0012
const INDOOR_ANALYTICAL_FOG_MAX: float = 0.0004
const INDOOR_WALL_INSET_M: float = 0.35

signal building_tier_changed(building_id: StringName, old_tier: int, new_tier: int)
signal indoor_state_changed(is_indoors: bool, building_id: StringName)

@export var streaming_mode: StringName = &"open_world"
@export var auto_stream_follow_target: bool = true
@export var auto_mount_tier0_on_ready: bool = false

var _building_tiers: Dictionary = {}
var _mounted_nodes: Dictionary = {}

var _is_indoors: bool = false
var _active_indoor_building: StringName = &""
var _active_basement_building: StringName = &""

var _follow_target_ref: WeakRef = null
var _has_explicit_follow_target: bool = false

var _world_env_ref: WeakRef = null
var _bound_env: Environment = null
var _weather_ctrl_ref: WeakRef = null
var _rain_particle_refs: Array[WeakRef] = []

var _has_fog_snapshot: bool = false
var _saved_volumetric_fog_density: float = 0.0164
var _saved_analytical_fog_density: float = 0.0042
var _saved_rain_states: Dictionary = {}

var _exterior_shells: Dictionary = {}
var _active_collision_exceptions: Array[Dictionary] = []
var _cached_apron_body_refs: Array[WeakRef] = []
var _cached_plaza_body_refs: Array[WeakRef] = []


# ==============================================================================
# 1. Lifecycle & Post-Weather Priority Scheduling
# ==============================================================================

func _init() -> void:
	process_priority = 100
	process_physics_priority = 100


func _ready() -> void:
	process_priority = 100
	process_physics_priority = 100
	set_process(true)
	set_physics_process(true)
	_auto_discover_scene_dependencies()
	if auto_mount_tier0_on_ready:
		mount_all_tier0()


func _physics_process(_delta: float) -> void:
	if auto_stream_follow_target:
		var actor: Node3D = _resolve_follow_target()
		if is_instance_valid(actor) and actor is Node3D and actor.is_inside_tree():
			update_streaming_for_position(actor.global_position)

	if _is_indoors:
		_maintain_indoor_weather_clamp()
	if _active_basement_building != &"" or not _active_collision_exceptions.is_empty():
		_sync_basement_collision_exceptions()


func _process(_delta: float) -> void:
	if _is_indoors:
		_maintain_indoor_weather_clamp()


func _exit_tree() -> void:
	_clear_all_basement_collision_exceptions()
	_restore_all_exterior_shells()
	_restore_weather_if_suppressed()
	_is_indoors = false
	_active_indoor_building = &""
	_active_basement_building = &""


# ==============================================================================
# 2. Tier Mounting, Immediate Zero-Orphan Teardown & Queries
# ==============================================================================

func mount_all_tier0() -> void:
	for bid: StringName in PurdueInteriorBuilderScript.get_all_building_ids():
		if get_building_tier(bid) == TIER_UNLOADED:
			set_building_tier(bid, TIER_0_SHELL)


func get_building_tier(building_id: StringName) -> int:
	var norm_id: StringName = PurdueInteriorBuilderScript.normalize_building_id(building_id)
	if norm_id == &"" or not _building_tiers.has(norm_id):
		return TIER_UNLOADED
	return int(_building_tiers[norm_id])


func get_mounted_interior(building_id: StringName) -> Node3D:
	var norm_id: StringName = PurdueInteriorBuilderScript.normalize_building_id(building_id)
	if norm_id == &"" or not _mounted_nodes.has(norm_id):
		return null
	var node_var: Variant = _mounted_nodes[norm_id]
	if is_instance_valid(node_var) and node_var is Node3D:
		return node_var as Node3D
	_mounted_nodes.erase(norm_id)
	return null


func set_building_tier(building_id: StringName, tier: int) -> Node3D:
	var norm_id: StringName = PurdueInteriorBuilderScript.normalize_building_id(building_id)
	if norm_id == &"":
		return null

	var target_tier: int = TIER_UNLOADED if tier < 0 else clampi(tier, TIER_0_SHELL, TIER_2_DEEP)
	var old_tier: int = get_building_tier(norm_id)

	if target_tier == TIER_UNLOADED:
		_free_mounted_node_immediate(norm_id)
		_building_tiers.erase(norm_id)
		_sync_exterior_shell_for_building(norm_id, TIER_UNLOADED)
		if _active_basement_building == norm_id:
			_active_basement_building = &""
			_sync_basement_collision_exceptions()
		if _is_indoors and _active_indoor_building == norm_id:
			_is_indoors = false
			_active_indoor_building = &""
			_restore_weather_if_suppressed()
			indoor_state_changed.emit(false, &"")
		if old_tier != TIER_UNLOADED:
			building_tier_changed.emit(norm_id, old_tier, TIER_UNLOADED)
		return null

	if target_tier == old_tier:
		var existing: Node3D = get_mounted_interior(norm_id)
		if existing != null:
			return existing

	# Immediate zero-orphan synchronous teardown of previous tier node BEFORE mounting new tier
	_free_mounted_node_immediate(norm_id)

	var safe_mode: StringName = streaming_mode if streaming_mode != &"" else &"open_world"
	var new_node: Node3D = PurdueInteriorBuilderScript.build_interior(norm_id, target_tier, safe_mode)
	if new_node == null or not is_instance_valid(new_node):
		_building_tiers.erase(norm_id)
		_sync_exterior_shell_for_building(norm_id, TIER_UNLOADED)
		return null

	new_node.name = "StreamedInterior_%s_T%d" % [String(norm_id), target_tier]
	add_child(new_node)

	if safe_mode == &"open_world" and is_inside_tree():
		# Builder emits world-placed nodes at canonical Y=0; lift onto the terrain base_y and
		# compensate any non-identity streamer parent transform.
		var meta: Dictionary = PurdueInteriorBuilderScript.get_building_metadata(norm_id)
		new_node.global_transform = _get_open_world_transform(meta, norm_id)

	if target_tier == TIER_2_DEEP:
		PurdueInteriorBuilderScript.mount_interactables(norm_id, new_node)

	_mounted_nodes[norm_id] = new_node
	_building_tiers[norm_id] = target_tier

	_sync_exterior_shell_for_building(norm_id, target_tier)

	if target_tier < TIER_2_DEEP:
		if _active_basement_building == norm_id:
			_active_basement_building = &""
			_sync_basement_collision_exceptions()
		if _is_indoors and _active_indoor_building == norm_id:
			_is_indoors = false
			_active_indoor_building = &""
			_restore_weather_if_suppressed()
			indoor_state_changed.emit(false, &"")

	if old_tier != target_tier:
		building_tier_changed.emit(norm_id, old_tier, target_tier)

	return new_node


func unload_building(building_id: StringName) -> void:
	set_building_tier(building_id, TIER_UNLOADED)


func unload_all() -> void:
	var all_ids: Array[StringName] = PurdueInteriorBuilderScript.get_all_building_ids()
	for bid: StringName in all_ids:
		var prev_tier: int = get_building_tier(bid)
		_free_mounted_node_immediate(bid)
		_building_tiers.erase(bid)
		_sync_exterior_shell_for_building(bid, TIER_UNLOADED)
		if prev_tier != TIER_UNLOADED:
			building_tier_changed.emit(bid, prev_tier, TIER_UNLOADED)

	# Sweep any stray mounted interior child nodes synchronously
	var stray_children: Array[Node] = []
	for ch: Node in get_children():
		if is_instance_valid(ch) and ch.has_meta(&"building_id"):
			stray_children.append(ch)
	for stray: Node in stray_children:
		if is_instance_valid(stray):
			remove_child(stray)
			stray.free()

	_mounted_nodes.clear()
	_building_tiers.clear()
	_active_basement_building = &""
	_clear_all_basement_collision_exceptions()
	_restore_all_exterior_shells()

	var was_indoors: bool = _is_indoors
	_is_indoors = false
	_active_indoor_building = &""
	_restore_weather_if_suppressed()
	if was_indoors:
		indoor_state_changed.emit(false, &"")


func _free_mounted_node_immediate(norm_id: StringName) -> void:
	if not _mounted_nodes.has(norm_id):
		return
	var old_var: Variant = _mounted_nodes[norm_id]
	_mounted_nodes.erase(norm_id)
	if is_instance_valid(old_var) and old_var is Node:
		var old_node: Node = old_var as Node
		var parent_node: Node = old_node.get_parent()
		if parent_node != null:
			parent_node.remove_child(old_node)
		old_node.free()


# ==============================================================================
# 3. 3-Tier Hysteresis Distance & Indoor State Evaluation
# ==============================================================================

func update_streaming_for_position(observer_world_pos: Vector3) -> void:
	if not observer_world_pos.is_finite():
		return

	var next_indoor_bid: StringName = &""
	var next_basement_bid: StringName = &""

	for bid: StringName in PurdueInteriorBuilderScript.get_all_building_ids():
		var meta: Dictionary = PurdueInteriorBuilderScript.get_building_metadata(bid)
		if meta.is_empty():
			continue

		var containment: Vector2i = _check_building_containment(meta, observer_world_pos, bid)
		var inside_bounds: bool = (containment.x != 0)
		var inside_indoors: bool = (containment.y != 0)

		var d: float = 0.0 if inside_bounds else _compute_distance_internal(bid, meta, observer_world_pos)
		var old_tier: int = get_building_tier(bid)
		var new_tier: int = _evaluate_next_tier(old_tier, d, inside_bounds)

		if new_tier != old_tier:
			set_building_tier(bid, new_tier)

		var active_tier: int = get_building_tier(bid)
		if active_tier == TIER_2_DEEP:
			if inside_indoors and next_indoor_bid == &"":
				next_indoor_bid = bid
			if inside_bounds and bool(meta.get("has_basement", false)) and next_basement_bid == &"":
				next_basement_bid = bid

	_apply_indoor_transition(next_indoor_bid)
	_active_basement_building = next_basement_bid
	_sync_basement_collision_exceptions()


func compute_building_distance(building_id: StringName, observer_world_pos: Vector3) -> float:
	var norm_id: StringName = PurdueInteriorBuilderScript.normalize_building_id(building_id)
	if norm_id == &"" or not observer_world_pos.is_finite():
		return INF
	var meta: Dictionary = PurdueInteriorBuilderScript.get_building_metadata(norm_id)
	if meta.is_empty():
		return INF
	var containment: Vector2i = _check_building_containment(meta, observer_world_pos, norm_id)
	if containment.x != 0:
		return 0.0
	return _compute_distance_internal(norm_id, meta, observer_world_pos)


func is_player_indoors() -> bool:
	return _is_indoors


func get_active_indoor_building_id() -> StringName:
	return _active_indoor_building


func get_weather_suppression_factor() -> float:
	return 1.0 if _is_indoors else 0.0


static func _evaluate_next_tier(old_tier: int, d: float, inside_bounds: bool) -> int:
	if old_tier <= TIER_0_SHELL:
		if d < TIER2_ENTER_DIST_M:
			return TIER_2_DEEP
		if d < TIER1_ENTER_DIST_M:
			return TIER_1_LOBBY
		return TIER_0_SHELL

	if old_tier == TIER_1_LOBBY:
		if d < TIER2_ENTER_DIST_M:
			return TIER_2_DEEP
		if d > TIER1_EXIT_DIST_M:
			return TIER_0_SHELL
		return TIER_1_LOBBY

	# old_tier == TIER_2_DEEP
	if inside_bounds:
		return TIER_2_DEEP
	if d > TIER1_EXIT_DIST_M:
		return TIER_0_SHELL
	if d > TIER2_EXIT_DIST_M:
		return TIER_1_LOBBY
	return TIER_2_DEEP


## Interior id -> OSM short_code (matches PurdueOneToOneWorld._PORTAL_ALIGNMENT_DEFS).
## Used to lift interiors onto the terrain: the building's `base_y` from campus_osm.json.
const _INTERIOR_OSM_CODES: Dictionary = {
	&"bhee": "BHEE",
	&"msee_knoy": "KNOY",
	&"walc": "WALC",
	&"lawson": "LWSN",
	&"hovde": "HOVD",
	&"elliott": "ELLT",
	&"pmu": "PMU",
	&"bell_tower_anvil": "BELL",
}
const _OSM_LOADER_PATH: String = "res://world/osm/OsmCampusLoader.gd"

var _base_y_cache: Dictionary = {}


## Terrain base height (world Y) of the exterior building that hosts this interior.
## Uses OsmCampusLoader.get_building_base_y(code); falls back to the ground height at the
## canonical XZ, then 0.0 (flat legacy world).
func _resolve_base_y(norm_id: StringName, meta: Dictionary) -> float:
	if _base_y_cache.has(norm_id):
		return float(_base_y_cache[norm_id])
	var y: float = 0.0
	var loader: Script = load(_OSM_LOADER_PATH) as Script
	if loader != null:
		var code: String = String(_INTERIOR_OSM_CODES.get(norm_id, ""))
		var got: bool = false
		if code != "" and loader.has_method(&"get_building_base_y"):
			var by_var: Variant = loader.call(&"get_building_base_y", code)
			if (by_var is float or by_var is int) and is_finite(float(by_var)):
				y = float(by_var)
				got = true
		if not got and loader.has_method(&"get_ground_height"):
			var wpos: Vector3 = meta.get("canonical_world_pos", Vector3.ZERO) as Vector3
			var gy_var: Variant = loader.call(&"get_ground_height", Vector2(wpos.x, wpos.z))
			if (gy_var is float or gy_var is int) and is_finite(float(gy_var)):
				y = float(gy_var)
	_base_y_cache[norm_id] = y
	return y


func _meta_norm_id(meta: Dictionary) -> StringName:
	for key: String in ["building_id", "id"]:
		if meta.has(key):
			return PurdueInteriorBuilderScript.normalize_building_id(StringName(String(meta[key])))
	return &""


func _get_building_world_transform(meta: Dictionary, norm_id: StringName = &"") -> Transform3D:
	if norm_id == &"":
		norm_id = _meta_norm_id(meta)
	# A mounted interior (open-world placed or portal-aligned by the host world) is the
	# ground truth for where the building's local frame actually sits.
	if norm_id != &"":
		var mounted: Node3D = get_mounted_interior(norm_id)
		if mounted != null and mounted.is_inside_tree():
			return mounted.global_transform
	var safe_mode: StringName = streaming_mode if streaming_mode != &"" else &"open_world"
	if safe_mode == &"open_world":
		return _get_open_world_transform(meta, norm_id)
	return Transform3D.IDENTITY


func _get_open_world_transform(meta: Dictionary, norm_id: StringName) -> Transform3D:
	var wpos: Vector3 = meta.get("canonical_world_pos", Vector3.ZERO) as Vector3
	if norm_id != &"":
		wpos.y += _resolve_base_y(norm_id, meta)
	var yaw_deg: float = float(meta.get("canonical_yaw_deg", 0.0))
	return Transform3D(Basis.from_euler(Vector3(0.0, deg_to_rad(yaw_deg), 0.0)), wpos)


func _get_indoor_volumes_local(meta: Dictionary) -> Array[AABB]:
	var result: Array[AABB] = []
	if meta.has("indoor_volumes_local") and meta["indoor_volumes_local"] is Array:
		for v_var: Variant in (meta["indoor_volumes_local"] as Array):
			if v_var is AABB:
				result.append((v_var as AABB).abs())
	if result.is_empty() and meta.has("interior_bounds_local") and meta["interior_bounds_local"] is AABB:
		result.append((meta["interior_bounds_local"] as AABB).abs())
	return result


func _check_building_containment(meta: Dictionary, observer_world_pos: Vector3, norm_id: StringName = &"") -> Vector2i:
	var xform: Transform3D = _get_building_world_transform(meta, norm_id)
	var local_pt: Vector3 = xform.affine_inverse() * observer_world_pos
	var volumes: Array[AABB] = _get_indoor_volumes_local(meta)

	var in_bounds: int = 0
	var in_indoors: int = 0

	for vol: AABB in volumes:
		if _aabb_contains_point(vol, local_pt):
			in_bounds = 1
			var inset_x: float = minf(INDOOR_WALL_INSET_M, vol.size.x * 0.25)
			var inset_z: float = minf(INDOOR_WALL_INSET_M, vol.size.z * 0.25)
			var inset_box := AABB(
				Vector3(vol.position.x + inset_x, vol.position.y, vol.position.z + inset_z),
				Vector3(maxf(vol.size.x - 2.0 * inset_x, 0.05), vol.size.y, maxf(vol.size.z - 2.0 * inset_z, 0.05))
			)
			if _aabb_contains_point(inset_box, local_pt):
				in_indoors = 1
				break

	return Vector2i(in_bounds, in_indoors)


func _compute_distance_internal(
	norm_id: StringName,
	meta: Dictionary,
	observer_world_pos: Vector3
) -> float:
	var safe_mode: StringName = streaming_mode if streaming_mode != &"" else &"open_world"
	var use_world: bool = (safe_mode == &"open_world")
	var min_dist: float = INF

	# (a) Minimum 3D Euclidean distance to every portal position.
	# Portal specs are taken in the building's local frame and transformed by the actual
	# building transform (mounted node, else canonical XZ + terrain base_y in open_world).
	var xform: Transform3D = _get_building_world_transform(meta, norm_id)
	var portals: Array[Dictionary] = PurdueInteriorBuilderScript.get_portal_specs(norm_id, false)
	var portals_are_world: bool = false
	if portals.is_empty() and use_world:
		portals = PurdueInteriorBuilderScript.get_portal_specs(norm_id, true)
		portals_are_world = true
	for p_spec: Dictionary in portals:
		var p_pos_var: Variant = p_spec.get("position", null)
		if p_pos_var is Vector3:
			var p_pos: Vector3 = p_pos_var as Vector3
			if portals_are_world:
				p_pos.y += _resolve_base_y(norm_id, meta)
			else:
				p_pos = xform * p_pos
			min_dist = minf(min_dist, observer_world_pos.distance_to(p_pos))

	if min_dist < INF:
		return min_dist

	# (b) Fallback when no portals are defined: clamped nearest point on surface/indoor bounds
	var local_pt: Vector3 = xform.affine_inverse() * observer_world_pos
	var on_surface: bool = (local_pt.y >= -2.0)

	if on_surface and meta.has("surface_bounds_local") and meta["surface_bounds_local"] is AABB:
		var s_box: AABB = (meta["surface_bounds_local"] as AABB).abs()
		var nearest_s: Vector3 = _closest_point_on_aabb(s_box, local_pt)
		min_dist = minf(min_dist, local_pt.distance_to(nearest_s))
	else:
		var volumes: Array[AABB] = _get_indoor_volumes_local(meta)
		var evaluated_any: bool = false
		for vol: AABB in volumes:
			if on_surface and vol.end.y <= -3.0:
				continue
			var nearest_v: Vector3 = _closest_point_on_aabb(vol, local_pt)
			min_dist = minf(min_dist, local_pt.distance_to(nearest_v))
			evaluated_any = true

		if not evaluated_any and meta.has("interior_bounds_local") and meta["interior_bounds_local"] is AABB:
			var fallback_box: AABB = (meta["interior_bounds_local"] as AABB).abs()
			var nearest_fb: Vector3 = _closest_point_on_aabb(fallback_box, local_pt)
			min_dist = minf(min_dist, local_pt.distance_to(nearest_fb))

	return min_dist


static func _aabb_contains_point(box: AABB, pt: Vector3) -> bool:
	return (
		pt.x >= box.position.x and pt.x <= box.end.x
		and pt.y >= box.position.y and pt.y <= box.end.y
		and pt.z >= box.position.z and pt.z <= box.end.z
	)


static func _closest_point_on_aabb(box: AABB, pt: Vector3) -> Vector3:
	return Vector3(
		clampf(pt.x, box.position.x, box.end.x),
		clampf(pt.y, box.position.y, box.end.y),
		clampf(pt.z, box.position.z, box.end.z)
	)


# ==============================================================================
# 4. Indoor Weather Fog & Rain Particle Suppression + Exact Restoration
# ==============================================================================

func bind_world_environment(we: WorldEnvironment) -> void:
	if is_instance_valid(we) and we is WorldEnvironment:
		_world_env_ref = weakref(we)
		_bound_env = we.environment
		if _is_indoors:
			_maintain_indoor_weather_clamp()
	else:
		_world_env_ref = null
		_bound_env = null


func bind_environment(env_or_we: Variant) -> void:
	if is_instance_valid(env_or_we) and env_or_we is WorldEnvironment:
		bind_world_environment(env_or_we as WorldEnvironment)
	elif is_instance_valid(env_or_we) and env_or_we is Environment:
		_bound_env = env_or_we as Environment
		if _is_indoors:
			_maintain_indoor_weather_clamp()
	else:
		_world_env_ref = null
		_bound_env = null


func bind_weather_controller(wtc: Node) -> void:
	if is_instance_valid(wtc) and wtc is Node:
		_weather_ctrl_ref = weakref(wtc)
		_discover_rain_particles_under(wtc)
		if _is_indoors:
			_maintain_indoor_weather_clamp()
	else:
		_weather_ctrl_ref = null


func register_rain_particles(particles: GPUParticles3D) -> void:
	if not (is_instance_valid(particles) and particles is GPUParticles3D):
		return
	var target_id: int = particles.get_instance_id()
	for ref: WeakRef in _rain_particle_refs:
		var existing_var: Variant = ref.get_ref()
		if is_instance_valid(existing_var) and (existing_var as Object).get_instance_id() == target_id:
			if _is_indoors:
				_suppress_single_rain_particle(particles)
			return

	_rain_particle_refs.append(weakref(particles))
	if _is_indoors:
		_suppress_single_rain_particle(particles)


func _apply_indoor_transition(next_indoor_bid: StringName) -> void:
	if next_indoor_bid != &"":
		if not _is_indoors:
			_is_indoors = true
			_active_indoor_building = next_indoor_bid
			if is_inside_tree():
				_auto_discover_scene_dependencies()
			_enter_indoor_suppression()
			indoor_state_changed.emit(true, _active_indoor_building)
		else:
			if _active_indoor_building != next_indoor_bid:
				_active_indoor_building = next_indoor_bid
				indoor_state_changed.emit(true, _active_indoor_building)
			_maintain_indoor_weather_clamp()
	elif _is_indoors:
		_is_indoors = false
		_active_indoor_building = &""
		_restore_weather_if_suppressed()
		indoor_state_changed.emit(false, &"")


func _enter_indoor_suppression() -> void:
	var env: Environment = _resolve_environment()
	if env != null:
		_saved_volumetric_fog_density = env.volumetric_fog_density
		_saved_analytical_fog_density = env.fog_density
		_has_fog_snapshot = true
		env.volumetric_fog_density = minf(_saved_volumetric_fog_density, INDOOR_VOLUMETRIC_FOG_MAX)
		env.fog_density = minf(_saved_analytical_fog_density, INDOOR_ANALYTICAL_FOG_MAX)

	_prune_and_refresh_rain_particles()
	for ref: WeakRef in _rain_particle_refs:
		var p_var: Variant = ref.get_ref()
		if is_instance_valid(p_var) and p_var is GPUParticles3D:
			_suppress_single_rain_particle(p_var as GPUParticles3D)


func _maintain_indoor_weather_clamp() -> void:
	var env: Environment = _resolve_environment()
	if env != null:
		if not _has_fog_snapshot:
			_saved_volumetric_fog_density = env.volumetric_fog_density
			_saved_analytical_fog_density = env.fog_density
			_has_fog_snapshot = true
		else:
			if env.volumetric_fog_density > INDOOR_VOLUMETRIC_FOG_MAX + 0.0001:
				_saved_volumetric_fog_density = env.volumetric_fog_density
			if env.fog_density > INDOOR_ANALYTICAL_FOG_MAX + 0.00005:
				_saved_analytical_fog_density = env.fog_density

		var clamped_vol: float = minf(_saved_volumetric_fog_density, INDOOR_VOLUMETRIC_FOG_MAX)
		if env.volumetric_fog_density > clamped_vol:
			env.volumetric_fog_density = clamped_vol

		var clamped_anal: float = minf(_saved_analytical_fog_density, INDOOR_ANALYTICAL_FOG_MAX)
		if env.fog_density > clamped_anal:
			env.fog_density = clamped_anal

	_prune_and_refresh_rain_particles()
	for ref: WeakRef in _rain_particle_refs:
		var p_var: Variant = ref.get_ref()
		if is_instance_valid(p_var) and p_var is GPUParticles3D:
			_suppress_single_rain_particle(p_var as GPUParticles3D)


func _suppress_single_rain_particle(p: GPUParticles3D) -> void:
	var iid: int = p.get_instance_id()
	if not _saved_rain_states.has(iid):
		_saved_rain_states[iid] = {
			"ref": weakref(p),
			"emitting": p.emitting,
			"visible": p.visible,
		}
	else:
		var entry: Dictionary = _saved_rain_states[iid] as Dictionary
		if p.emitting:
			entry["emitting"] = true
		if p.visible:
			entry["visible"] = true

	if p.emitting:
		p.emitting = false
	if p.visible:
		p.visible = false


func _restore_weather_if_suppressed() -> void:
	if _has_fog_snapshot:
		var env: Environment = _resolve_environment()
		if env != null:
			env.volumetric_fog_density = _saved_volumetric_fog_density
			env.fog_density = _saved_analytical_fog_density
		_has_fog_snapshot = false

	for key_var: Variant in _saved_rain_states.keys():
		var entry: Dictionary = _saved_rain_states[key_var] as Dictionary
		var ref: WeakRef = entry.get("ref", null) as WeakRef
		var p_var: Variant = ref.get_ref() if ref != null else null
		if is_instance_valid(p_var) and p_var is GPUParticles3D:
			var p: GPUParticles3D = p_var as GPUParticles3D
			p.visible = bool(entry.get("visible", true))
			p.emitting = bool(entry.get("emitting", false))
	_saved_rain_states.clear()


func _resolve_environment() -> Environment:
	if _world_env_ref != null:
		var we_var: Variant = _world_env_ref.get_ref()
		if is_instance_valid(we_var) and we_var is WorldEnvironment:
			var we: WorldEnvironment = we_var as WorldEnvironment
			if we.environment != null:
				return we.environment

	if is_instance_valid(_bound_env) and _bound_env is Environment:
		return _bound_env

	if _weather_ctrl_ref != null:
		var wtc_var: Variant = _weather_ctrl_ref.get_ref()
		if is_instance_valid(wtc_var) and wtc_var is Node:
			var env_prop: Variant = (wtc_var as Node).get("environment")
			if is_instance_valid(env_prop) and env_prop is Environment:
				return env_prop as Environment

	if is_inside_tree():
		_auto_discover_scene_dependencies()
		if _world_env_ref != null:
			var we_retry: Variant = _world_env_ref.get_ref()
			if is_instance_valid(we_retry) and we_retry is WorldEnvironment:
				return (we_retry as WorldEnvironment).environment

	return null


func _prune_and_refresh_rain_particles() -> void:
	var alive_refs: Array[WeakRef] = []
	for ref: WeakRef in _rain_particle_refs:
		var p_var: Variant = ref.get_ref()
		if is_instance_valid(p_var) and p_var is GPUParticles3D:
			alive_refs.append(ref)
	_rain_particle_refs = alive_refs

	if _weather_ctrl_ref != null:
		var wtc_var: Variant = _weather_ctrl_ref.get_ref()
		if is_instance_valid(wtc_var) and wtc_var is Node:
			_discover_rain_particles_under(wtc_var as Node)


func _resolve_search_root() -> Node:
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null:
			if tree.current_scene != null:
				return tree.current_scene
			if tree.root != null:
				return tree.root
	var top: Node = self
	while top.get_parent() != null:
		top = top.get_parent()
	return top if top != self else null


func _auto_discover_scene_dependencies() -> void:
	var search_root: Node = _resolve_search_root()
	if search_root == null:
		return

	var stack: Array[Node] = [search_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur) or cur == self:
			continue

		if _world_env_ref == null and _bound_env == null and cur is WorldEnvironment:
			var we: WorldEnvironment = cur as WorldEnvironment
			if we.environment != null:
				_world_env_ref = weakref(we)

		var cname_lower: String = String(cur.name).to_lower()
		if _weather_ctrl_ref == null and (cur is WeatherTimeController or cname_lower == "weathertimecontroller"):
			_weather_ctrl_ref = weakref(cur)

		if cur is GPUParticles3D and _is_rain_particle_node(cur as GPUParticles3D):
			register_rain_particles(cur as GPUParticles3D)

		for ch: Node in cur.get_children():
			stack.append(ch)


func _discover_rain_particles_under(root_node: Node) -> void:
	if not (is_instance_valid(root_node) and root_node is Node):
		return
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is GPUParticles3D and _is_rain_particle_node(cur as GPUParticles3D):
			register_rain_particles(cur as GPUParticles3D)
		for ch: Node in cur.get_children():
			stack.append(ch)


static func _is_rain_particle_node(p: GPUParticles3D) -> bool:
	var n_str: String = String(p.name)
	if n_str in [
		"RainStreaksParticles",
		"RainSplashParticles",
		"SlantingRainStreaks",
		"PuddleSplashRipples",
	]:
		return true
	var lower: String = n_str.to_lower()
	if lower.contains("rain") or lower.contains("splash"):
		var parent_node: Node = p.get_parent()
		if is_instance_valid(parent_node):
			var plower: String = String(parent_node.name).to_lower()
			if is_instance_valid(parent_node) and parent_node is WeatherTimeController or plower.contains("weather") or plower.contains("rain") or plower.contains("atmo"):
				return true
		return true
	return false


# ==============================================================================
# 5. Exterior Shell Hiding & Plaza-Preserving Collider Swap
# ==============================================================================

func register_exterior_shell(building_id: StringName, shell_node: Node3D) -> void:
	var norm_id: StringName = PurdueInteriorBuilderScript.normalize_building_id(building_id)
	if norm_id == &"" or not (is_instance_valid(shell_node) and shell_node is Node3D):
		return

	if _exterior_shells.has(norm_id):
		_restore_exterior_shell_entry(_exterior_shells[norm_id] as Dictionary)

	var snapshot: Dictionary = _capture_shell_snapshot(shell_node)
	_exterior_shells[norm_id] = snapshot
	_sync_exterior_shell_for_building(norm_id, get_building_tier(norm_id))


func _capture_shell_snapshot(shell_node: Node3D) -> Dictionary:
	var has_boss_plaza: bool = (
		shell_node.get_node_or_null("BossPlazaFloorCol") != null
		or shell_node.get_node_or_null("BossPlazaSurface") != null
	)
	var body_states: Array[Dictionary] = []
	var shape_states: Array[Dictionary] = []

	var stack: Array[Node] = [shell_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if _is_preserved_plaza_or_ground_node(cur):
			continue

		if cur is CollisionObject3D:
			var co: CollisionObject3D = cur as CollisionObject3D
			body_states.append({
				"ref": weakref(co),
				"layer": co.collision_layer,
				"mask": co.collision_mask,
			})
		elif cur is CollisionShape3D:
			var cs: CollisionShape3D = cur as CollisionShape3D
			shape_states.append({
				"ref": weakref(cs),
				"disabled": cs.disabled,
			})

		for ch: Node in cur.get_children():
			stack.append(ch)

	return {
		"shell_ref": weakref(shell_node),
		"suppressed": false,
		"has_boss_plaza": has_boss_plaza,
		"orig_visible": shell_node.visible,
		"body_states": body_states,
		"shape_states": shape_states,
	}


func _sync_exterior_shell_for_building(norm_id: StringName, tier: int) -> void:
	if not _exterior_shells.has(norm_id):
		return
	var entry: Dictionary = _exterior_shells[norm_id] as Dictionary
	var should_suppress: bool = (tier == TIER_2_DEEP)
	var is_suppressed: bool = bool(entry.get("suppressed", false))

	if should_suppress and not is_suppressed:
		var shell_ref: WeakRef = entry.get("shell_ref", null) as WeakRef
		var shell_var: Variant = shell_ref.get_ref() if shell_ref != null else null
		if is_instance_valid(shell_var) and shell_var is Node3D:
			# Refresh snapshot immediately prior to suppression so runtime state is exact
			entry = _capture_shell_snapshot(shell_var as Node3D)
			_suppress_exterior_shell_entry(entry)
			_exterior_shells[norm_id] = entry
	elif (not should_suppress) and is_suppressed:
		_restore_exterior_shell_entry(entry)


func _suppress_exterior_shell_entry(entry: Dictionary) -> void:
	var shell_ref: WeakRef = entry.get("shell_ref", null) as WeakRef
	var shell_var: Variant = shell_ref.get_ref() if shell_ref != null else null
	if not (is_instance_valid(shell_var) and shell_var is Node3D):
		return

	var shell_node: Node3D = shell_var as Node3D
	var has_boss_plaza: bool = bool(entry.get("has_boss_plaza", false))
	if not has_boss_plaza:
		shell_node.visible = false

	var bodies: Array = entry.get("body_states", []) as Array
	for b_var: Variant in bodies:
		if b_var is Dictionary:
			var bd: Dictionary = b_var as Dictionary
			var bref: WeakRef = bd.get("ref", null) as WeakRef
			var co_var: Variant = bref.get_ref() if bref != null else null
			if is_instance_valid(co_var) and co_var is CollisionObject3D:
				var co: CollisionObject3D = co_var as CollisionObject3D
				co.collision_layer = 0
				co.collision_mask = 0

	var shapes: Array = entry.get("shape_states", []) as Array
	for s_var: Variant in shapes:
		if s_var is Dictionary:
			var sd: Dictionary = s_var as Dictionary
			var sref: WeakRef = sd.get("ref", null) as WeakRef
			var cs_var: Variant = sref.get_ref() if sref != null else null
			if is_instance_valid(cs_var) and cs_var is CollisionShape3D:
				(cs_var as CollisionShape3D).disabled = true

	entry["suppressed"] = true


func _restore_exterior_shell_entry(entry: Dictionary) -> void:
	if not bool(entry.get("suppressed", false)):
		return

	var shell_ref: WeakRef = entry.get("shell_ref", null) as WeakRef
	var shell_var: Variant = shell_ref.get_ref() if shell_ref != null else null
	if is_instance_valid(shell_var) and shell_var is Node3D:
		(shell_var as Node3D).visible = bool(entry.get("orig_visible", true))

	var bodies: Array = entry.get("body_states", []) as Array
	for b_var: Variant in bodies:
		if b_var is Dictionary:
			var bd: Dictionary = b_var as Dictionary
			var bref: WeakRef = bd.get("ref", null) as WeakRef
			var co_var: Variant = bref.get_ref() if bref != null else null
			if is_instance_valid(co_var) and co_var is CollisionObject3D:
				var co: CollisionObject3D = co_var as CollisionObject3D
				co.collision_layer = int(bd.get("layer", 1))
				co.collision_mask = int(bd.get("mask", 0))

	var shapes: Array = entry.get("shape_states", []) as Array
	for s_var: Variant in shapes:
		if s_var is Dictionary:
			var sd: Dictionary = s_var as Dictionary
			var sref: WeakRef = sd.get("ref", null) as WeakRef
			var cs_var: Variant = sref.get_ref() if sref != null else null
			if is_instance_valid(cs_var) and cs_var is CollisionShape3D:
				(cs_var as CollisionShape3D).disabled = bool(sd.get("disabled", false))

	entry["suppressed"] = false


func _restore_all_exterior_shells() -> void:
	for key_var: Variant in _exterior_shells.keys():
		var entry_var: Variant = _exterior_shells[key_var]
		if entry_var is Dictionary:
			_restore_exterior_shell_entry(entry_var as Dictionary)


static func _is_preserved_plaza_or_ground_node(n: Node) -> bool:
	var lname: String = String(n.name).to_lower()
	return (
		lname.contains("plaza")
		or lname.contains("groundapron")
		or lname.contains("ground_apron")
		or lname.begins_with("socket_")
	)


# ==============================================================================
# 6. Follow Target & Basement Traversal (`GroundApron` / `BossPlazaFloorCol`)
# ==============================================================================

func set_follow_target(actor: Node3D) -> void:
	_clear_all_basement_collision_exceptions()
	if is_instance_valid(actor) and actor is Node3D:
		_follow_target_ref = weakref(actor)
		_has_explicit_follow_target = true
		_sync_basement_collision_exceptions()
	else:
		_follow_target_ref = null
		_has_explicit_follow_target = false


func _resolve_follow_target() -> Node3D:
	if _follow_target_ref != null:
		var actor_var: Variant = _follow_target_ref.get_ref()
		if is_instance_valid(actor_var) and actor_var is Node3D:
			return actor_var as Node3D
		if _has_explicit_follow_target:
			_follow_target_ref = null
			return null

	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	if tree == null:
		return null

	var players: Array[Node] = tree.get_nodes_in_group(&"player")
	for p: Node in players:
		if is_instance_valid(p) and p is Node3D:
			_follow_target_ref = weakref(p)
			return p as Node3D
	return null


func _sync_basement_collision_exceptions() -> void:
	if _active_basement_building == &"":
		if not _active_collision_exceptions.is_empty():
			_clear_all_basement_collision_exceptions()
		return

	var actor_node: Node3D = _resolve_follow_target()
	if not (is_instance_valid(actor_node) and actor_node is PhysicsBody3D):
		if not _active_collision_exceptions.is_empty():
			_clear_all_basement_collision_exceptions()
		return

	var actor_body: PhysicsBody3D = actor_node as PhysicsBody3D
	var include_boss_plaza: bool = (_active_basement_building == &"bell_tower_anvil")
	var desired_bodies: Array[PhysicsBody3D] = _gather_ground_slab_colliders(include_boss_plaza)

	# Remove exceptions no longer needed
	var remaining: Array[Dictionary] = []
	for ex: Dictionary in _active_collision_exceptions:
		var a_ref: WeakRef = ex.get("actor_ref", null) as WeakRef
		var b_ref: WeakRef = ex.get("body_ref", null) as WeakRef
		var a_var: Variant = a_ref.get_ref() if a_ref != null else null
		var b_var: Variant = b_ref.get_ref() if b_ref != null else null
		var keep: bool = false
		if is_instance_valid(a_var) and a_var == actor_body and is_instance_valid(b_var) and b_var is PhysicsBody3D:
			if desired_bodies.has(b_var as PhysicsBody3D):
				keep = true
		if keep:
			remaining.append(ex)
		else:
			_remove_single_collision_exception(ex)
	_active_collision_exceptions = remaining

	# Add missing exceptions
	for target_body: PhysicsBody3D in desired_bodies:
		if not is_instance_valid(target_body) or target_body == actor_body:
			continue
		var already_added: bool = false
		for ex: Dictionary in _active_collision_exceptions:
			var b_ref: WeakRef = ex.get("body_ref", null) as WeakRef
			if b_ref != null and b_ref.get_ref() == target_body:
				already_added = true
				break
		if not already_added:
			actor_body.add_collision_exception_with(target_body)
			_active_collision_exceptions.append({
				"actor_ref": weakref(actor_body),
				"body_ref": weakref(target_body),
				"actor_rid": actor_body.get_rid(),
				"body_rid": target_body.get_rid(),
			})


func _gather_ground_slab_colliders(include_boss_plaza: bool) -> Array[PhysicsBody3D]:
	var bodies: Array[PhysicsBody3D] = []
	var need_scan: bool = _cached_apron_body_refs.is_empty() or (include_boss_plaza and _cached_plaza_body_refs.is_empty())

	if not need_scan:
		var any_valid_apron: bool = false
		for ref: WeakRef in _cached_apron_body_refs:
			var b_var: Variant = ref.get_ref()
			if is_instance_valid(b_var) and b_var is PhysicsBody3D:
				any_valid_apron = true
				bodies.append(b_var as PhysicsBody3D)
		if not any_valid_apron:
			need_scan = true
		elif include_boss_plaza:
			var any_valid_plaza: bool = false
			for pref: WeakRef in _cached_plaza_body_refs:
				var pb_var: Variant = pref.get_ref()
				if is_instance_valid(pb_var) and pb_var is PhysicsBody3D:
					any_valid_plaza = true
					bodies.append(pb_var as PhysicsBody3D)
			if not any_valid_plaza:
				need_scan = true

	var top_root: Node = null
	if is_inside_tree() and get_tree() != null and get_tree().root != null:
		top_root = get_tree().root
	else:
		var anc: Node = self
		while anc.get_parent() != null:
			anc = anc.get_parent()
		if anc != self:
			top_root = anc

	if need_scan and top_root != null:
		bodies.clear()
		_cached_apron_body_refs.clear()
		_cached_plaza_body_refs.clear()

		var stack: Array[Node] = [top_root]
		while not stack.is_empty():
			var cur: Node = stack.pop_back()
			if not is_instance_valid(cur):
				continue
			if cur is PhysicsBody3D:
				var cname: String = String(cur.name)
				if (
					cname == "GroundApron_Collider"
					or cname.contains("GroundApron_Collider")
					or cname == "CampusApronStaticBody"
					or cname.contains("CampusApronStaticBody")
					or cname == "SectorApronStaticBody"
					or cname.contains("SectorApronStaticBody")
				):
					_cached_apron_body_refs.append(weakref(cur))
					bodies.append(cur as PhysicsBody3D)
				elif cname == "BossPlazaFloorCol" or cname.contains("BossPlazaFloorCol"):
					_cached_plaza_body_refs.append(weakref(cur))
					if include_boss_plaza:
						bodies.append(cur as PhysicsBody3D)
			for ch: Node in cur.get_children():
				stack.append(ch)

	return bodies


func _remove_single_collision_exception(ex: Dictionary) -> void:
	var a_ref: WeakRef = ex.get("actor_ref", null) as WeakRef
	var b_ref: WeakRef = ex.get("body_ref", null) as WeakRef
	var a_var: Variant = a_ref.get_ref() if a_ref != null else null
	var b_var: Variant = b_ref.get_ref() if b_ref != null else null

	var a_ok: bool = is_instance_valid(a_var) and a_var is PhysicsBody3D
	var b_ok: bool = is_instance_valid(b_var) and b_var is Node
	if a_ok and b_ok:
		(a_var as PhysicsBody3D).remove_collision_exception_with(b_var as Node)
		return

	var a_rid: RID = ex.get("actor_rid", RID()) as RID
	var b_rid: RID = ex.get("body_rid", RID()) as RID
	if a_rid.is_valid() and b_rid.is_valid():
		PhysicsServer3D.body_remove_collision_exception(a_rid, b_rid)


func _clear_all_basement_collision_exceptions() -> void:
	for ex: Dictionary in _active_collision_exceptions:
		_remove_single_collision_exception(ex)
	_active_collision_exceptions.clear()
