extends RefCounted
## Shared static helpers for the Match & Sectors team (no class_name; preload this file).

const ORIGIN_LAT: float = 40.4272802
const ORIGIN_LON: float = -86.9140682
const M_PER_DEG_LON: float = 84740.0827
const M_PER_DEG_LAT: float = 111132.0
const GROUND_RAY_TOP: float = 400.0
const GROUND_RAY_BOTTOM: float = -200.0
const LAYER_WORLD_STATIC_MASK: int = 1


static func latlon_to_xz(lat: float, lon: float) -> Vector2:
	return Vector2((lon - ORIGIN_LON) * M_PER_DEG_LON, -(lat - ORIGIN_LAT) * M_PER_DEG_LAT)


## Emits an EventBus signal only if it exists (Foundation may not have added PvE signals yet).
static func emit_bus(sig: StringName, args: Array = []) -> bool:
	var loop := Engine.get_main_loop()
	if not (loop is SceneTree):
		return false
	var bus: Node = (loop as SceneTree).root.get_node_or_null("EventBus")
	if bus == null or not bus.has_signal(sig):
		return false
	match args.size():
		0: bus.emit_signal(sig)
		1: bus.emit_signal(sig, args[0])
		2: bus.emit_signal(sig, args[0], args[1])
		3: bus.emit_signal(sig, args[0], args[1], args[2])
		4: bus.emit_signal(sig, args[0], args[1], args[2], args[3])
		5: bus.emit_signal(sig, args[0], args[1], args[2], args[3], args[4])
		_: bus.callv(&"emit_signal", [sig] + args)
	return true


## Connects to an EventBus signal if it exists. Returns true on success.
static func connect_bus(sig: StringName, callable: Callable) -> bool:
	var loop := Engine.get_main_loop()
	if not (loop is SceneTree):
		return false
	var bus: Node = (loop as SceneTree).root.get_node_or_null("EventBus")
	if bus == null or not bus.has_signal(sig):
		return false
	if not bus.is_connected(sig, callable):
		bus.connect(sig, callable)
	return true


static func get_autoload(name: String) -> Node:
	var loop := Engine.get_main_loop()
	if not (loop is SceneTree):
		return null
	return (loop as SceneTree).root.get_node_or_null(name)


## Ground height at world XZ. Tries terrain APIs, then a physics ray, then 0.
static func ground_y(world: Node, xz: Vector2, fallback: float = 0.0) -> float:
	if world != null and is_instance_valid(world):
		if world.has_method(&"get_terrain_height"):
			var h: Variant = world.call(&"get_terrain_height", xz)
			if h is float or h is int:
				return float(h)
		var terr: Node = get_autoload("Terrain")
		if terr != null:
			for m: StringName in [&"get_height", &"height_at", &"get_terrain_height"]:
				if terr.has_method(m):
					var h2: Variant = terr.call(m, xz)
					if h2 is float or h2 is int:
						return float(h2)
		if world is Node3D and (world as Node3D).is_inside_tree():
			var w3d: World3D = (world as Node3D).get_world_3d()
			if w3d != null:
				var space := w3d.direct_space_state
				if space != null:
					var q := PhysicsRayQueryParameters3D.create(
						Vector3(xz.x, GROUND_RAY_TOP, xz.y), Vector3(xz.x, GROUND_RAY_BOTTOM, xz.y), LAYER_WORLD_STATIC_MASK)
					var hit: Dictionary = space.intersect_ray(q)
					if not hit.is_empty():
						return (hit["position"] as Vector3).y
	return fallback


static func snap_to_ground(world: Node, p: Vector3, lift: float = 0.0) -> Vector3:
	return Vector3(p.x, ground_y(world, Vector2(p.x, p.z), p.y) + lift, p.z)


static func point_in_polygon(xz: Vector2, poly: PackedVector2Array) -> bool:
	if poly.size() < 3:
		return false
	return Geometry2D.is_point_in_polygon(xz, poly)


## All player nodes (group "player"), sorted by peer id for determinism.
static func get_players(tree: SceneTree) -> Array:
	if tree == null:
		return []
	var out: Array = tree.get_nodes_in_group(&"player").duplicate()
	out.sort_custom(func(a: Node, b: Node) -> bool: return peer_of(a) < peer_of(b))
	return out


static func peer_of(p: Node) -> int:
	if p == null:
		return 0
	var v: Variant = p.get("peer_id")
	if v is int and int(v) > 0:
		return int(v)
	var n: int = String(p.name).to_int()
	return n if n > 0 else 1


static func life_of(p: Node) -> int:
	var v: Variant = p.get("life_state")
	return int(v) if (v is int) else 0


static func is_alive(p: Node) -> bool:
	return p != null and is_instance_valid(p) and life_of(p) == 0


static func pos_of(n: Node) -> Vector3:
	if n == null or not is_instance_valid(n):
		return Vector3.ZERO
	if n is Node3D and (n as Node3D).is_inside_tree():
		return (n as Node3D).global_position
	var v: Variant = n.get("net_pos")
	if v is Vector3:
		return v
	if n is Node3D:
		return (n as Node3D).position
	return Vector3.ZERO


static func is_server_now() -> bool:
	var loop := Engine.get_main_loop()
	if not (loop is SceneTree):
		return true
	var mp: MultiplayerAPI = (loop as SceneTree).root.multiplayer
	return mp == null or mp.multiplayer_peer == null or mp.is_server()
