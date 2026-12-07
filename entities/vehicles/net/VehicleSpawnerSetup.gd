extends RefCounted
## VehicleSpawnerSetup: networked vehicle spawning (docs/pve/life/CONTRACT.md §4).
## Static helpers only, no class_name. Usage:
##   const VehicleSpawnerSetup = preload("res://entities/vehicles/net/VehicleSpawnerSetup.gd")
##   VehicleSpawnerSetup.ensure_spawner(world)            # EVERY peer, before any spawn
##   VehicleSpawnerSetup.host_spawn(world, &"veh_turbo_gator", xform, {sp = 3})   # host only
##
## Path selection:
##   1. Net API (/root/Net has register_spawnable + spawn_entity, and net_mount bound a
##      world/VehicleSpawner): ensure_spawner registers every spec id as
##      Net.register_spawnable(&"vehicle", spec_id, Callable(spawn_function)); host_spawn calls
##      Net.spawn_entity(&"vehicle", {t, p, yaw, ...}). Net assigns `id`, names the node <t>_<id>.
##   2. Fallback: our own MultiplayerSpawner at world/Vehicles/VehicleSpawner (spawn_path "..")
##      with spawn_function. Used when Net lacks the API / no spawner is bound, or when
##      world.set_meta("vehicle_spawner_force_local", true).
## Spawn data keys: t (spec id String), p (Vector3), yaw (float), id (int), sp (spawn point, optional).
## VehicleController.apply_spawn_data(data) consumes them on every peer before _ready.

const SchemasScript = preload("res://core/Schemas.gd")

const SPAWN_KIND: StringName = &"vehicle"
const CONTAINER_NAME: String = "Vehicles"
const LOCAL_SPAWNER_NAME: String = "VehicleSpawner"
const NET_SPAWNER_NAME: String = "VehicleSpawner"  # net_mount: world/VehicleSpawner -> ../Vehicles
const META_FORCE_LOCAL: StringName = &"vehicle_spawner_force_local"
const META_NET_REGISTERED: StringName = &"vehicle_spawner_net_registered"
const META_ID_COUNTER: StringName = &"vehicle_spawner_id_counter"
const SELF_PATH: String = "res://entities/vehicles/net/VehicleSpawnerSetup.gd"

const DEFAULT_SCENE_PATHS: Dictionary = {
	&"veh_spin_scooter": "res://entities/vehicles/HoverMicro.tscn",
	&"veh_turbo_gator": "res://entities/vehicles/StarshipCarrier.tscn",
	&"veh_pupd_interceptor": "res://entities/vehicles/InterceptorEV.tscn",
	&"veh_boilermaker_special": "res://entities/vehicles/BoilermakerSpecial.tscn",
}


static func spec_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for k: Variant in DEFAULT_SCENE_PATHS.keys():
		out.append(StringName(str(k)))
	return out


## Spike budget: Schemas' constant map copy + ResourceLoader.exists + reloading an unreferenced .tscn
## cost ~3 ms per spawn, so paths and PackedScenes are cached for the session.
static var _path_cache: Dictionary = {}    # spec_id -> String
static var _scene_cache: Dictionary = {}   # path -> PackedScene


static func scene_path_for(spec_id: StringName) -> String:
	var cached: Variant = _path_cache.get(spec_id)
	if cached is String:
		return cached
	var resolved: String = _scene_path_uncached(spec_id)
	_path_cache[spec_id] = resolved
	return resolved


## Loads (once) and keeps the vehicle PackedScene referenced.
static func packed_scene_for(spec_id: StringName) -> PackedScene:
	var path: String = scene_path_for(spec_id)
	var ps: PackedScene = _scene_cache.get(path) as PackedScene
	if ps == null:
		ps = load(path) as PackedScene
		if ps != null:
			_scene_cache[path] = ps
	return ps


static func _scene_path_uncached(spec_id: StringName) -> String:
	var d: Dictionary = {}
	var sp: Variant = _schemas_scene_paths()
	if sp is Dictionary:
		d = sp
	for key: Variant in [spec_id, String(spec_id)]:
		if d.has(key) and ResourceLoader.exists(str(d[key])):
			return str(d[key])
	return str(DEFAULT_SCENE_PATHS.get(spec_id, "res://entities/vehicles/BaseVehicle.tscn"))


static func _schemas_scene_paths() -> Variant:
	var consts: Dictionary = (SchemasScript as Script).get_script_constant_map()
	return consts.get("VEHICLE_SCENE_PATHS", null)


static func _net(world: Node) -> Node:
	if world == null or not is_instance_valid(world):
		return null
	if world.is_inside_tree():
		return world.get_node_or_null("/root/Net")
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		return (ml as SceneTree).root.get_node_or_null("Net")
	return null


static func _net_has_api(net: Node) -> bool:
	return net != null and net.has_method(&"register_spawnable") and net.has_method(&"spawn_entity")


static func _use_net(world: Node) -> bool:
	if world == null or bool(world.get_meta(META_FORCE_LOCAL, false)):
		return false
	var net: Node = _net(world)
	if not _net_has_api(net):
		return false
	# net_mount binds world/VehicleSpawner -> ../Vehicles; without it Net cannot spawn.
	if not (world.get_node_or_null(NET_SPAWNER_NAME) is MultiplayerSpawner):
		return false
	# Offline worlds may have the node but Net never bound it (Net.spawn_entity would warn + fail per vehicle).
	if net.has_method(&"_get_spawner"):
		var bound: Variant = net.call(&"_get_spawner", SPAWN_KIND)
		if not (bound is MultiplayerSpawner) and not net_spawn_barrier_pending(world):
			return false
	return true


static func _container(world: Node) -> Node3D:
	var c: Node = world.get_node_or_null(CONTAINER_NAME)
	if c == null:
		var c3 := Node3D.new()
		c3.name = CONTAINER_NAME
		world.add_child(c3)
		c = c3
	return c as Node3D


## Every peer, before any spawn. Returns the local fallback MultiplayerSpawner
## (always created so either path works; it only replicates what it spawned itself).
static func ensure_spawner(world: Node) -> MultiplayerSpawner:
	if world == null or not is_instance_valid(world):
		push_warning("VehicleSpawnerSetup.ensure_spawner: no world")
		return null
	var net: Node = _net(world)
	if _net_has_api(net) and not bool(world.get_meta(META_NET_REGISTERED, false)):
		var factory := Callable(load(SELF_PATH), &"spawn_function")
		for spec_id: StringName in spec_ids():
			net.call(&"register_spawnable", SPAWN_KIND, spec_id, factory)
		world.set_meta(META_NET_REGISTERED, true)
	var container: Node3D = _container(world)
	var sp: MultiplayerSpawner = container.get_node_or_null(LOCAL_SPAWNER_NAME) as MultiplayerSpawner
	if sp == null:
		sp = MultiplayerSpawner.new()
		sp.name = LOCAL_SPAWNER_NAME
		sp.spawn_path = NodePath("..")
		container.add_child(sp)
	if not sp.spawn_function.is_valid():
		sp.spawn_function = Callable(load(SELF_PATH), &"spawn_function")
	return sp


## Spawn function (both paths, every peer). data: {t, p, yaw, id, sp?}.
static func spawn_function(data: Variant) -> Node:
	var d: Dictionary = data if data is Dictionary else {}
	var t: String = str(d.get("t", "veh_turbo_gator"))
	var path: String = scene_path_for(StringName(t))
	var ps: PackedScene = packed_scene_for(StringName(t))
	var node: Node = null
	if ps != null:
		node = ps.instantiate()
	if node == null:
		push_warning("VehicleSpawnerSetup: cannot instantiate %s (%s)" % [t, path])
		return Node3D.new()
	if node.has_method(&"apply_spawn_data"):
		node.call(&"apply_spawn_data", d)
	else:
		var p: Variant = d.get("p", Vector3.ZERO)
		if node is Node3D and p is Vector3:
			(node as Node3D).position = p
	node.name = ("%s_%d" % [t, int(d.get("id", 0))]).validate_node_name()
	return node


## True while Net is online, in a match, and still waiting for all_peers_level_ready. Net.spawn_entity
## queues (returns null) during this window, so callers should simply wait.
static func net_spawn_barrier_pending(world: Node) -> bool:
	var net: Node = _net(world)
	if net == null:
		return false
	if not net.has_method(&"is_online") or not bool(net.call(&"is_online")):
		return false
	if not bool(net.get(&"in_match")):
		return false
	var emitted: Variant = net.get(&"_all_ready_emitted")
	return emitted != null and not bool(emitted)


## Host only. Spawns a networked vehicle and returns it (null on failure / non-host).
## `extra` is merged into the spawn data (e.g. {sp = spawn_point_id}).
static func host_spawn(world: Node, spec_id: StringName, xform: Transform3D, extra: Dictionary = {}) -> Node:
	if world == null or not is_instance_valid(world) or not world.is_inside_tree():
		push_warning("VehicleSpawnerSetup.host_spawn: world not in tree")
		return null
	if not world.multiplayer.is_server():
		push_warning("VehicleSpawnerSetup.host_spawn: host only")
		return null
	var yaw: float = xform.basis.get_euler().y
	var data: Dictionary = {"t": String(spec_id), "p": xform.origin, "yaw": yaw}
	for k: Variant in extra.keys():
		data[str(k)] = extra[k]
	if _use_net(world):
		var net: Node = _net(world)
		var queued: bool = net_spawn_barrier_pending(world)
		var n: Variant = net.call(&"spawn_entity", SPAWN_KIND, data)
		if n is Node:
			return n
		if queued:
			# Net queued it until all_peers_level_ready. NEVER fall back to the local spawner here: that would
			# spawn the same "<t>_<id>" twice once Net flushes its queue (and replicate before clients have the world).
			return null
		push_warning("VehicleSpawnerSetup.host_spawn: Net.spawn_entity failed, using local spawner")
	var sp: MultiplayerSpawner = ensure_spawner(world)
	if sp == null:
		return null
	if not data.has("id"):
		var counter: int = int(world.get_meta(META_ID_COUNTER, 0)) + 1
		world.set_meta(META_ID_COUNTER, counter)
		data["id"] = 100000 + counter  # disjoint from Net's entity ids
	var node: Node = sp.spawn(data)
	if node != null:
		node.set_meta(&"vehicle_local_spawner", true)
	return node
