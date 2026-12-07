extends SceneTree
## Headless: CPU-budget dormancy for parked vehicles (host).
##  - an idle, unoccupied, grounded vehicle goes dormant (frozen, _process off)
##  - it stays a robot target: rays hit it and apply_damage wakes it + drops hp
##  - enter / drive / exit works after dormancy
##  - a moving vehicle wakes a dormant neighbour it approaches
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/life/test_vehicle_dormancy.gd

const VehicleSpawnerSetup = preload("res://entities/vehicles/net/VehicleSpawnerSetup.gd")
const StandIn = preload("res://tests/pve/life/vehicle_net/StandInPlayer.gd")

var _fails: int = 0
var _lines: PackedStringArray = []


func _initialize() -> void:
	_run.call_deferred()


func _log(s: String) -> void:
	print(s)
	_lines.append(s)


func _check(cond: bool, label: String) -> void:
	if cond:
		_log("PASS  " + label)
	else:
		_fails += 1
		_log("FAIL  " + label)


func _wait_physics(sec: float) -> void:
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await physics_frame


func _wait_dormant(v: Node, max_sec: float) -> bool:
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(max_sec * 1000.0):
		await physics_frame
		if bool(v.call(&"is_dormant")):
			return true
	return false


func _run() -> void:
	root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	world.set_meta(&"vehicle_spawner_force_local", true)

	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1
	ground.collision_mask = 0
	var gcs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300.0, 1.0, 300.0)
	gcs.shape = box
	gcs.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(gcs)
	world.add_child(ground)
	VehicleSpawnerSetup.ensure_spawner(world)

	var player: CharacterBody3D = StandIn.new()
	player.name = "1"
	player.position = Vector3(3.0, 0.05, 0.0)
	world.add_child(player)

	var v: Node = VehicleSpawnerSetup.host_spawn(world, &"veh_turbo_gator", Transform3D(Basis(), Vector3(0.0, 1.0, 0.0)))
	_check(v != null and v.has_method(&"is_dormant"), "spawned gator with is_dormant()")
	if v == null or not v.has_method(&"is_dormant"):
		_finish()
		return
	var vb: RigidBody3D = v as RigidBody3D

	# --- Parked -> dormant ---
	var went: bool = await _wait_dormant(v, 5.0)
	# Visual _process sleeps after two idle LOD checks (0.5 s apart) -> within ~1 s.
	var tp: int = Time.get_ticks_msec()
	while v.is_processing() and Time.get_ticks_msec() - tp < 1500:
		await physics_frame
	_log("parked: dormant=%s freeze=%s processing=%s phys=%s y=%.2f" % [str(v.call(&"is_dormant")), str(vb.freeze), str(v.is_processing()), str(v.is_physics_processing()), vb.global_position.y])
	_check(went and vb.freeze, "parked idle vehicle goes dormant (frozen)")
	_check(not v.is_processing(), "dormant vehicle stops _process")
	_check(v.is_in_group(&"robot_target") and v.is_in_group(&"vehicles"), "dormant vehicle stays in robot_target/vehicles groups")

	# --- Robots can still hit it: ray from above collides with the frozen chassis ---
	var space: PhysicsDirectSpaceState3D = vb.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(vb.global_position + Vector3(0.0, 10.0, 0.0), vb.global_position + Vector3(0.0, -3.0, 0.0))
	q.collision_mask = 0xFFFFFFFF
	q.exclude = [player.get_rid()]
	var hit: Dictionary = space.intersect_ray(q)
	_check(not hit.is_empty() and hit.get("collider") == v, "ray (weapon trace) hits the dormant vehicle (hit=%s)" % str(hit.get("collider")))
	var hp0: float = float(v.get(&"current_hp"))
	v.call(&"apply_damage", 40.0, &"kinetic")
	await physics_frame
	var hp1: float = float(v.get(&"current_hp"))
	_log("damage: hp %.1f -> %.1f dormant=%s processing=%s" % [hp0, hp1, str(v.call(&"is_dormant")), str(v.is_processing())])
	_check(hp1 < hp0, "apply_damage on a dormant vehicle lowers hp")
	_check(not bool(v.call(&"is_dormant")) and v.is_processing(), "apply_damage wakes the vehicle")

	went = await _wait_dormant(v, 5.0)
	_check(went, "vehicle goes dormant again after the hit")

	# --- Enter / drive / exit after dormancy ---
	v.call(&"request_enter", 0)
	await physics_frame
	await physics_frame
	var seats: PackedInt32Array = v.get(&"seat_peers")
	_check(seats.size() > 0 and seats[0] == 1, "enter after dormancy -> driver seat (got %s)" % str(seats))
	_check(not bool(v.call(&"is_dormant")) and not vb.freeze, "entering wakes + unfreezes")
	var p0: Vector3 = vb.global_position
	v.call(&"set_drive_input", 1.0, 0.0, 0.0)
	await _wait_physics(3.0)
	var p1: Vector3 = vb.global_position
	var moved: float = Vector2(p1.x - p0.x, p1.z - p0.z).length()
	_log("drive after dormancy: moved %.2f m" % moved)
	_check(moved > 10.0, "drive after dormancy moves > 10 m")
	v.call(&"set_drive_input", 0.0, 0.0, 1.0)
	await _wait_physics(2.5)
	v.call(&"clear_drive_input")
	v.call(&"request_exit")
	await physics_frame
	await physics_frame
	seats = v.get(&"seat_peers")
	_check(seats.count(1) == 0, "exit after dormancy frees the seat")
	went = await _wait_dormant(v, 6.0)
	_check(went, "vehicle goes dormant after the driver leaves")

	# --- A moving vehicle wakes a dormant neighbour ahead of it ---
	var fwd: Vector3 = vb.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var ahead: Vector3 = vb.global_position + fwd * 14.0
	var v2: Node = VehicleSpawnerSetup.host_spawn(world, &"veh_spin_scooter", Transform3D(Basis(), Vector3(ahead.x, 1.0, ahead.z)))
	_check(v2 != null, "spawned scooter ahead")
	if v2 != null:
		var d2: bool = await _wait_dormant(v2, 5.0)
		_check(d2, "scooter goes dormant")
		player.global_position = vb.global_position - vb.global_basis.x * 2.0
		await physics_frame
		v.call(&"request_enter", 0)
		await physics_frame
		v.call(&"set_drive_input", 1.0, 0.0, 0.0)
		var woke: bool = false
		var t0: int = Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 4000:
			await physics_frame
			if not bool(v2.call(&"is_dormant")):
				woke = true
				break
		var gap: float = (v2 as Node3D).global_position.distance_to(vb.global_position)
		_log("neighbour wake: woke=%s gap=%.2f m" % [str(woke), gap])
		_check(woke, "approaching moving vehicle wakes the dormant scooter")
		v.call(&"clear_drive_input")
		v.call(&"request_exit")
		await physics_frame
	_finish()


func _finish() -> void:
	_log("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/logs/life"))
	var f := FileAccess.open("res://build/logs/life/test_vehicle_dormancy.log", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	quit(0 if _fails == 0 else 1)
