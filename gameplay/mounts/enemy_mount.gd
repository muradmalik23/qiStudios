extends RefCounted
## enemy_mount: ENEMIES & BOSSES team mount (ARCHITECTURE §8). Runs on the host AND every client after
## net_mount. Adds:
##   World/EnemyProjectiles   networked enemy projectiles / telegraphs / explosions (every peer)
##   World/EnemyService       spawn API (groups "enemy_service", "enemy_spawn_api"; spawning host-only)
## and registers every existing enemy + boss type with Net.register_spawnable(&"enemy", id, ...).
## Then (deferred, every rendering peer) EnemyService.prewarm() compiles enemy GPU pipelines up front.

const EnemyRegistry = preload("res://entities/enemies/EnemyRegistry.gd")
const PROJECTILES_PATH := "res://entities/enemies/EnemyProjectiles.gd"
const SERVICE_PATH := "res://entities/enemies/EnemyService.gd"


static func mount(world: Node) -> void:
	if world == null or not is_instance_valid(world):
		return
	if world.get_node_or_null("EnemyProjectiles") == null:
		var proj: Node = (load(PROJECTILES_PATH) as GDScript).new()
		proj.name = "EnemyProjectiles"
		world.add_child(proj)
	if world.get_node_or_null("EnemyService") == null:
		var svc: Node = (load(SERVICE_PATH) as GDScript).new()
		svc.name = "EnemyService"
		world.add_child(svc)
	register_spawnables(world)
	# P0 spawn hitch: compile every enemy/boss/FX pipeline at load on THIS peer (per-GPU), deferred; waits for a camera.
	var svc_node: Node = world.get_node_or_null("EnemyService")
	if svc_node != null and svc_node.has_method(&"prewarm") and want_prewarm():
		svc_node.call_deferred(&"prewarm")


## Auto prewarm on mount: on for rendering peers; headless only with --enemy_prewarm; --no_enemy_prewarm disables.
static func want_prewarm() -> bool:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var svc_script: Script = load(SERVICE_PATH) as Script
	if svc_script != null and String(svc_script.call(&"prewarm_kill_switch")) != "":
		return false
	if args.has("--no_enemy_prewarm"):
		return false
	if DisplayServer.get_name() == "headless":
		return args.has("--enemy_prewarm")
	return true


## Registers every type whose scene/script exists. Safe to call again (Net overwrites by id).
static func register_spawnables(any_node: Node) -> int:
	var net: Node = any_node.get_node_or_null("/root/Net") if any_node != null and any_node.is_inside_tree() else null
	if net == null:
		var ml: MainLoop = Engine.get_main_loop()
		if ml is SceneTree:
			net = (ml as SceneTree).root.get_node_or_null("Net")
	if net == null or not net.has_method(&"register_spawnable"):
		return 0
	var n: int = 0
	var ids: Array[StringName] = EnemyRegistry.regular_types()
	ids.append_array(EnemyRegistry.boss_ids())
	for id: StringName in ids:
		var path: String = EnemyRegistry.scene_path_of(id)
		if path.is_empty() or not ResourceLoader.exists(path):
			continue
		if path.ends_with(".tscn") or path.ends_with(".scn"):
			net.call(&"register_spawnable", &"enemy", id, path)
		else:
			var tid: StringName = id
			net.call(&"register_spawnable", &"enemy", id, func(_d: Variant) -> Node: return EnemyRegistry.instantiate(tid))
		n += 1
	return n
