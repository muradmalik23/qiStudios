extends SceneTree
## Dev probe: where does a vehicle spawn / explode spend its time? (headless, bare scene)
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/life/vehicle_net/perf_probe.gd

const VehicleSpawnerSetup = preload("res://entities/vehicles/net/VehicleSpawnerSetup.gd")
const SchemasPath := "res://core/Schemas.gd"


func _initialize() -> void:
	_run.call_deferred()


func _t(label: String, obj: Object, m: StringName, args: Array = []) -> void:
	var t0: int = Time.get_ticks_usec()
	obj.callv(m, args)
	print("PROBE %-34s %.3f ms" % [label, float(Time.get_ticks_usec() - t0) / 1000.0])


func _run() -> void:
	root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	world.set_meta(&"vehicle_spawner_force_local", true)
	var ground := StaticBody3D.new()
	var gcs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400.0, 1.0, 400.0)
	gcs.shape = box
	gcs.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(gcs)
	world.add_child(ground)
	VehicleSpawnerSetup.ensure_spawner(world)
	var schemas: Script = load(SchemasPath) as Script
	for t: StringName in [&"veh_turbo_gator", &"veh_turbo_gator", &"veh_boilermaker_special", &"veh_spin_scooter"]:
		await process_frame
		var t0: int = Time.get_ticks_usec()
		var v: Node = VehicleSpawnerSetup.host_spawn(world, t, Transform3D(Basis(), Vector3(randf() * 100.0, 1.0, randf() * 100.0)))
		print("PROBE host_spawn %s total %.3f ms" % [t, float(Time.get_ticks_usec() - t0) / 1000.0])
	# Instantiate-only cost per scene path.
	var paths: Dictionary = {}
	if schemas != null:
		for k: String in ["VEHICLE_SCENES", "VEHICLE_SCENE_PATHS"]:
			if k in schemas:
				paths = schemas.get(k)
	var vlist: Array = []
	for v: Node in world.get_node("Vehicles").get_children():
		if v is VehicleBody3D:
			vlist.append(v)
	var v0: Node = vlist[0]
	var sp: String = v0.scene_file_path
	var ps: PackedScene = load(sp) as PackedScene
	var ti: int = Time.get_ticks_usec()
	var inst: Node = ps.instantiate()
	print("PROBE instantiate %s %.3f ms" % [sp, float(Time.get_ticks_usec() - ti) / 1000.0])
	inst.free()
	await process_frame
	# Re-run each _ready step on the live gator.
	for m: StringName in [&"_load_vehicle_spec", &"_ensure_seat_arrays", &"_cache_scene_nodes", &"_configure_entry_zone", &"_configure_wheels", &"_build_visual_rig", &"_configure_cameras_and_lights", &"_configure_cowcatcher", &"_try_attach_engine_audio", &"_refresh_visual_feedback"]:
		if v0.has_method(m):
			_t("ready-step " + str(m), v0, m)
	await process_frame
	# Explosion pieces on another vehicle.
	var v1: Node = vlist[1]
	var pos: Vector3 = (v1 as Node3D).global_position
	_t("sfx disabled", v1, &"_play_world_sfx", [&"sfx_vehicle_disabled", pos])
	_t("sfx explode", v1, &"_play_world_sfx", [&"sfx_vehicle_explode", pos])
	_t("_apply_destroyed_local", v1, &"_apply_destroyed_local")
	_t("_refresh_visual_feedback (wreck)", v1, &"_refresh_visual_feedback")
	await process_frame
	var v2: Node = vlist[2]
	_t("apply_damage lethal (full)", v2, &"apply_damage", [99999.0, &"kinetic"])
	await process_frame
	var t3: int = Time.get_ticks_usec()
	await process_frame
	print("PROBE next frame after explode %.3f ms" % (float(Time.get_ticks_usec() - t3) / 1000.0))
	print("PROBE done")
	quit(0)
