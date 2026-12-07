extends SceneTree
## Debug helper: verify debug_showcase state per phase headless.
const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")
const EnemyRegistry = preload("res://entities/enemies/EnemyRegistry.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for ph in [0, 2, 3, 4]:
		var world := Node3D.new()
		root.add_child(world)
		var en := Node3D.new()
		en.name = "Enemies"
		world.add_child(en)
		MOUNT.mount(world)
		await process_frame
		var e: Node = EnemyRegistry.instantiate(&"carillon_overlord")
		print("script=", e.get_script().resource_path)
		e.call(&"apply_spawn_data", {"t": "carillon_overlord", "p": Vector3.ZERO, "id": 1, "y": 0.0, "x": {"arena_center": Vector3.ZERO, "arena_radius": 35.0, "capture": true}})
		en.add_child(e)
		for i in 3:
			await physics_frame
		if ph > 0:
			e.debug_set_phase(ph)
		e.debug_showcase()
		e.set_physics_process(false)
		for i in 5:
			await process_frame
		print("phase=", e.net_phase, " vis_open=", e._vis_open, " rings=", e._fx_rings.size(), " shutter0_y=", (e._v_shutters[0] as Node3D).position.y if e._v_shutters.size() > 0 else -1.0, " aux=", e.net_aux, " ext=", e._vis_ext, " core=", e._vis_core)
		world.queue_free()
		await process_frame
	quit(0)
