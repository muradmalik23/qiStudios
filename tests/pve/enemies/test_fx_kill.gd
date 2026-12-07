extends SceneTree
## Headless: kill a delivery_bot through EnemyService wiring and check death FX + scrap appear (VFX artist).

const EnemyRegistry = preload("res://entities/enemies/EnemyRegistry.gd")
const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var enemies := Node3D.new()
	enemies.name = "Enemies"
	world.add_child(enemies)
	MOUNT.mount(world)
	await process_frame
	var e: Node = EnemyRegistry.instantiate(&"delivery_bot")
	if e.has_method(&"apply_spawn_data"):
		e.call(&"apply_spawn_data", {"t": "delivery_bot", "p": Vector3.ZERO, "id": 1, "y": 0.0,
			"x": {"arena_center": Vector3.ZERO, "arena_radius": 35.0, "capture": true}})
	enemies.add_child(e)
	for i in 3:
		await physics_frame
	var dealt: Variant = e.call(&"apply_damage", 1.0e7, Vector3(0, 1, 0), null, &"kinetic", false)
	print("KILL dealt=", dealt, " is_dead=", e.get(&"is_dead"), " hp=", e.get(&"hp"))
	for i in 4:
		await process_frame
	var names: Array = []
	for c: Node in world.get_children():
		names.append(String(c.name))
	print("KILL world children: ", names)
	var fxn: Node = e.call(&"get_projectile_fx_node")
	print("KILL fx node: ", fxn.get_path() if fxn != null else "null", " scrap=", fxn.call(&"active_scrap_count") if fxn != null else -1)
	quit(0)
