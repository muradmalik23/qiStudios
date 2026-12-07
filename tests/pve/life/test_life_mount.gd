extends SceneTree
## Headless life-team test: gameplay/mounts/life_mount.gd integration (offline peer = server).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/life/test_life_mount.gd
## Builds a bare Node3D world with a flat ground collider, mounts life, runs frames and checks that
## crowd + traffic + spawn director exist, the director spawned drivable vehicles, and respawn works.

const LIFE_MOUNT := "res://gameplay/mounts/life_mount.gd"

var _fails: int = 0
var _passes: int = 0


func _initialize() -> void:
	call_deferred(&"_run")


func _check(ok: bool, label: String) -> void:
	if ok:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _frames(n: int) -> void:
	for i: int in range(n):
		await process_frame


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	for c: String in ["Players", "Enemies", "Pickups", "Vehicles", "NPCs", "Systems"]:
		var n := Node3D.new()
		n.name = c
		world.add_child(n)
	# Flat ground big enough for the whole campus (raycast fallback for ground height).
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6000.0, 2.0, 6000.0)
	cs.shape = box
	ground.add_child(cs)
	ground.position = Vector3(0.0, -1.0, 0.0)
	world.add_child(ground)
	await _frames(2)

	var lm: Script = load(LIFE_MOUNT)
	_check(lm != null, "life_mount loads")
	if lm == null:
		_finish()
		return
	var t0: int = Time.get_ticks_msec()
	lm.call(&"mount", world)
	print("INFO: mount_ms=", Time.get_ticks_msec() - t0)
	_check(world.get_node_or_null("NPCs/PedestrianCrowdManager") != null, "NPCs/PedestrianCrowdManager mounted")
	_check(world.get_node_or_null("NPCs/TrafficManager") != null, "NPCs/TrafficManager mounted")
	var director: Node = world.get_node_or_null("Systems/VehicleSpawnDirector")
	_check(director != null, "Systems/VehicleSpawnDirector mounted")
	# Idempotent: second mount must not duplicate.
	lm.call(&"mount", world)
	var crowd_count: int = 0
	for ch: Node in world.get_node("NPCs").get_children():
		if ch.name.begins_with("PedestrianCrowdManager"):
			crowd_count += 1
	_check(crowd_count == 1, "mount is idempotent (crowd managers=%d)" % crowd_count)

	# Run ~4 s of frames; director spawns are host-only and may be deferred.
	var vehicles: Array = []
	for i: int in range(240):
		await process_frame
		vehicles = get_nodes_in_group(&"vehicles")
		if vehicles.size() >= 12 and i > 30:
			break
	# Director fill is throttled (1 spawn/frame); wait for it to finish before counting.
	if director != null and director.has_method(&"is_initial_fill_done"):
		var wf: int = 0
		while wf < 600 and not bool(director.call(&"is_initial_fill_done")):
			await process_frame
			wf += 1
		vehicles = get_nodes_in_group(&"vehicles")
	print("INFO: vehicles spawned=", vehicles.size())
	_check(vehicles.size() >= 8, "director spawned drivable vehicles (%d >= 8)" % vehicles.size())
	var under_world: int = 0
	var bad_parent: int = 0
	for v: Node in vehicles:
		if v is Node3D and (v as Node3D).global_position.y < -5.0:
			under_world += 1
		if not world.is_ancestor_of(v):
			bad_parent += 1
	_check(under_world == 0, "no vehicles below ground (%d)" % under_world)
	_check(bad_parent == 0, "all vehicles inside world tree (%d outside)" % bad_parent)

	# Crowd / traffic produced something (introspection is best effort, API owned by workers).
	var crowd: Node = world.get_node_or_null("NPCs/PedestrianCrowdManager")
	if crowd != null and crowd.has_method(&"get_debug_stats"):
		print("INFO: crowd stats ", crowd.call(&"get_debug_stats"))
	var traffic: Node = world.get_node_or_null("NPCs/TrafficManager")
	if traffic != null and traffic.has_method(&"get_debug_stats"):
		print("INFO: traffic stats ", traffic.call(&"get_debug_stats"))

	# Respawn: destroy one vehicle, fast-forward the director's timer if it exposes one.
	if director != null and vehicles.size() > 0 and director.has_method(&"debug_force_respawn_check"):
		var owned: Array = director.call(&"get_spawned_vehicles")
		var victim: Node = owned[0] if owned.size() > 0 else vehicles[0]
		var before: int = int(director.call(&"count_alive"))
		if "wreck_despawn_sec" in victim:
			victim.set(&"wreck_despawn_sec", 0.5)
		if victim.has_method(&"apply_damage"):
			victim.call(&"apply_damage", 1.0e9, &"explosive", null, (victim as Node3D).global_position)
		else:
			victim.queue_free()
		await _frames(5)
		var mid: int = int(director.call(&"count_alive"))
		_check(mid == before - 1, "destroyed vehicle counted dead (%d -> %d)" % [before, mid])
		director.call(&"debug_force_respawn_check", 0.0)
		# Wreck must still block its own spot until it despawns.
		var wait_t0: int = Time.get_ticks_msec()
		while is_instance_valid(victim) and Time.get_ticks_msec() - wait_t0 < 5000:
			await process_frame
		_check(not is_instance_valid(victim), "wreck despawned after wreck_despawn_sec")
		director.call(&"debug_force_respawn_check", 1000.0)
		await _frames(30)
		var after: int = int(director.call(&"count_alive"))
		print("INFO: respawn before=%d after=%d" % [before, after])
		_check(after >= before, "destroyed vehicle respawned (%d >= %d)" % [after, before])
	else:
		print("INFO: respawn check skipped (no debug_force_respawn_check)")
	_finish()


func _finish() -> void:
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
