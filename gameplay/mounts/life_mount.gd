extends RefCounted
## life_mount: NPC & Vehicles team mount (ARCHITECTURE §8). Called on the host AND on every client after the base
## world is built (after net_mount / match_mount).
##   World/NPCs/PedestrianCrowdManager   client-local cosmetic student crowds (deterministic per match seed)
##   World/NPCs/TrafficManager           client-local cosmetic ambient traffic (CityBus, cars, delivery bots)
##   World/Systems/VehicleSpawnDirector  host-only drivable vehicle spawns + respawns (Net spawner)
## Every piece is optional and guarded, so a missing script never breaks the match.

const CROWD_PATH := "res://world/PedestrianCrowdManager.gd"
const TRAFFIC_PATH := "res://world/TrafficManager.gd"
const SPAWNER_SETUP_PATH := "res://entities/vehicles/net/VehicleSpawnerSetup.gd"
const SPAWN_DIRECTOR_PATH := "res://entities/vehicles/VehicleSpawnDirector.gd"

const DEFAULT_SEED := 1869  # Purdue founding year; overridden by Net.match_config.seed


static func mount(world: Node3D) -> void:
	if world == null or not is_instance_valid(world):
		return
	var seed_v: int = _match_seed(world)
	var npcs: Node3D = _ensure_child(world, "NPCs")
	var systems: Node3D = _ensure_child(world, "Systems")
	var headless: bool = DisplayServer.get_name() == "headless"
	var skip_cosmetic: bool = _cli_flag(world, "no_life_cosmetic")

	# 1. Vehicle spawner registration (every peer, before any host spawn replicates).
	if ResourceLoader.exists(SPAWNER_SETUP_PATH):
		var ss: Script = load(SPAWNER_SETUP_PATH) as Script
		if ss != null and ss.has_method(&"ensure_spawner"):
			ss.call(&"ensure_spawner", world)

	# 2. Cosmetic crowds + traffic (every peer; client-local simulation).
	if not skip_cosmetic:
		var traffic: Node = _instance_script_node(TRAFFIC_PATH, "TrafficManager", npcs)
		if traffic != null and traffic.has_method(&"setup"):
			traffic.call(&"setup", world, {"seed": seed_v ^ 0x7A11, "headless": headless})
		var crowd: Node = _instance_script_node(CROWD_PATH, "PedestrianCrowdManager", npcs)
		if crowd != null and crowd.has_method(&"setup"):
			crowd.call(&"setup", world, {"seed": seed_v, "headless": headless})

	# 3. Drivable vehicle spawn director (exists on every peer for introspection; acts only on the host).
	if ResourceLoader.exists(SPAWN_DIRECTOR_PATH) and systems.get_node_or_null("VehicleSpawnDirector") == null:
		var dir_script: Script = load(SPAWN_DIRECTOR_PATH) as Script
		if dir_script != null:
			var director: Node = Node.new()
			director.set_script(dir_script)
			director.name = "VehicleSpawnDirector"
			systems.add_child(director)
			if director.has_method(&"setup"):
				director.call(&"setup", world)
	print("LIFE_MOUNTED server=%s seed=%d" % [str(world.multiplayer.is_server()), seed_v])


static func _ensure_child(world: Node3D, child_name: String) -> Node3D:
	var n: Node = world.get_node_or_null(child_name)
	if n is Node3D:
		return n as Node3D
	var created := Node3D.new()
	created.name = child_name
	world.add_child(created)
	return created


static func _instance_script_node(path: String, node_name: String, parent: Node) -> Node:
	var existing: Node = parent.get_node_or_null(node_name)
	if existing != null:
		return existing
	if not ResourceLoader.exists(path):
		push_warning("life_mount: missing %s" % path)
		return null
	var scr: Script = load(path) as Script
	if scr == null or not scr.can_instantiate():
		push_warning("life_mount: cannot instantiate %s" % path)
		return null
	var inst: Variant = scr.new()
	if not (inst is Node):
		return null
	var node := inst as Node
	node.name = node_name
	parent.add_child(node)
	return node


static func _match_seed(world: Node) -> int:
	var net: Node = world.get_node_or_null("/root/Net")
	if net != null:
		var cfg: Variant = net.get(&"match_config")
		if cfg is Dictionary and (cfg as Dictionary).has("seed"):
			return int((cfg as Dictionary)["seed"])
	return DEFAULT_SEED


static func _cli_flag(world: Node, key: String) -> bool:
	var net: Node = world.get_node_or_null("/root/Net")
	if net != null and net.has_method(&"get_cli"):
		return bool(net.call(&"get_cli", key, false))
	return OS.get_cmdline_user_args().has("--" + key)
