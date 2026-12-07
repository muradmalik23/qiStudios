extends SceneTree
## Headless: enter -> drive -> exit -> destroy for a spawner-spawned vehicle (CONTRACT §4).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/life/test_vehicle_enter_drive_exit.gd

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
	box.size = Vector3(200.0, 1.0, 200.0)
	gcs.shape = box
	gcs.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(gcs)
	world.add_child(ground)

	var sp: MultiplayerSpawner = VehicleSpawnerSetup.ensure_spawner(world)
	_check(sp != null and sp.is_inside_tree(), "ensure_spawner created World/Vehicles/VehicleSpawner")

	var player: CharacterBody3D = StandIn.new()
	player.name = "1"
	# Position BEFORE entering the tree: teleporting a kinematic body after it was added at the
	# origin gives it an implied velocity for one step, which would launch an overlapping vehicle.
	player.position = Vector3(3.0, 0.05, 0.0)
	world.add_child(player)

	var v: Node = VehicleSpawnerSetup.host_spawn(world, &"veh_turbo_gator", Transform3D(Basis(), Vector3(0.0, 1.0, 0.0)), {"sp": 7})
	_check(v != null and v.is_inside_tree(), "host_spawn returned a vehicle in the tree")
	if v == null:
		_finish()
		return
	var destroyed_hits: Array = []
	v.connect(&"destroyed", func(n: Node) -> void: destroyed_hits.append(n))
	_log("spawned %s path=%s seats=%d spawn_point_id=%d" % [v.name, str(v.get_path()), int(v.call(&"get_seat_count")), int(v.get(&"spawn_point_id"))])
	_check(int(v.get(&"spawn_point_id")) == 7, "spawn data key sp -> spawn_point_id")
	_check(v.is_in_group(&"robot_target") and v.is_in_group(&"vehicles"), "groups robot_target + vehicles")
	_check(int(v.call(&"get_seat_count")) == 4, "gator has 4 seats")
	await _wait_physics(1.0)

	# --- Enter (driver) ---
	v.call(&"request_enter", 0)
	await physics_frame
	var seats: PackedInt32Array = v.get(&"seat_peers")
	_check(seats.size() > 0 and seats[0] == 1, "request_enter(0) -> seat_peers[0] == 1 (got %s)" % str(seats))
	_check(not player.visible, "fallback hides seated stand-in player")
	_check(not player.is_physics_processing(), "fallback disables player physics")
	_check((player.get_node("CollisionShape3D") as CollisionShape3D).disabled, "fallback disables player collision")
	# Double-enter / other seat must be refused.
	v.call(&"request_enter", 1)
	await physics_frame
	seats = v.get(&"seat_peers")
	_check(seats.count(1) == 1, "second request_enter refused while seated")

	# --- Drive 3 s ---
	var p0: Vector3 = (v as Node3D).global_position
	v.call(&"set_drive_input", 1.0, 0.0, 0.0)
	await _wait_physics(3.0)
	var p1: Vector3 = (v as Node3D).global_position
	var moved: float = Vector2(p1.x - p0.x, p1.z - p0.z).length()
	_log("drive: moved %.2f m in 3 s (from %s to %s)" % [moved, str(p0), str(p1)])
	_check(moved > 10.0, "throttle 3 s moves > 10 m")
	var seat_xf: Transform3D = v.call(&"get_seat_transform", 0)
	_check(player.global_position.distance_to(seat_xf.origin) < 1.0, "host moves seated occupant with the seat (d=%.2f)" % player.global_position.distance_to(seat_xf.origin))
	v.call(&"set_drive_input", 0.0, 0.0, 1.0)
	await _wait_physics(2.5)
	v.call(&"clear_drive_input")

	# --- Exit ---
	v.call(&"request_exit")
	await physics_frame
	await physics_frame
	seats = v.get(&"seat_peers")
	_check(seats.count(1) == 0, "request_exit frees the seat (got %s)" % str(seats))
	_check(player.visible and player.is_physics_processing(), "fallback restored on exit")
	_check(not (player.get_node("CollisionShape3D") as CollisionShape3D).disabled, "player collision re-enabled on exit")
	var hull_d: float = float(v.call(&"_distance_to_hull", player.global_position))
	_log("exit position %s hull distance %.2f" % [str(player.global_position), hull_d])
	_check(hull_d > 0.05 and hull_d < 5.0, "exit position is outside the hull and nearby")

	# --- Out of range enter refused ---
	var saved_pos: Vector3 = player.global_position
	player.global_position = (v as Node3D).global_position + Vector3(30.0, 0.0, 0.0)
	v.call(&"request_enter", -1)
	await physics_frame
	_check((v.get(&"seat_peers") as PackedInt32Array).count(1) == 0, "enter refused beyond 5 m")
	player.global_position = saved_pos

	# --- Destroy while seated: explode + eject ---
	v.call(&"request_enter", 2)
	await physics_frame
	seats = v.get(&"seat_peers")
	_check(seats.size() > 2 and seats[2] == 1, "passenger seat 2 granted (got %s)" % str(seats))
	# Two more occupants (peers 2 and 3) so the explosion has to fan out exit spots.
	var extra_players: Array = []
	var vpos: Vector3 = (v as Node3D).global_position
	for pid: int in [2, 3]:
		var sp_extra: CharacterBody3D = StandIn.new()
		sp_extra.name = str(pid)
		sp_extra.position = vpos + Vector3(-3.0, 0.05, float(pid) - 2.5)
		world.add_child(sp_extra)
		extra_players.append(sp_extra)
	await physics_frame
	var ok2: bool = bool(v.call(&"_host_handle_enter_request", 2, 0))
	var ok3: bool = bool(v.call(&"_host_handle_enter_request", 3, 1))
	await physics_frame
	seats = v.get(&"seat_peers")
	_check(ok2 and ok3 and seats.count(0) == 1, "three occupants seated before explosion (got %s)" % str(seats))
	v.set(&"wreck_despawn_sec", 1.5)
	var wreck_gone: Array = []
	v.connect(&"wreck_despawned", func(n: Node) -> void: wreck_gone.append(n))
	var dmg_before: float = player.damage_taken
	v.call(&"apply_damage", 99999.0, &"kinetic")
	await physics_frame
	await physics_frame
	_check(destroyed_hits.size() == 1, "destroyed signal emitted once")
	_check(bool(v.get(&"net_destroyed")) and bool(v.call(&"is_destroyed")), "net_destroyed replicated flag set")
	seats = v.get(&"seat_peers")
	_check(seats.count(0) == seats.size(), "explosion ejects all occupants (got %s)" % str(seats))
	_check(player.visible and player.is_physics_processing(), "ejected player restored")
	_check(player.damage_taken > dmg_before, "ejected player took explosion damage (%.0f)" % (player.damage_taken - dmg_before))
	var ejected_pos: Array = [player.global_position]
	for ep: Node3D in extra_players:
		ejected_pos.append(ep.global_position)
	var min_sep: float = 999.0
	for i: int in range(ejected_pos.size()):
		for j: int in range(i + 1, ejected_pos.size()):
			var a: Vector3 = ejected_pos[i]
			var b: Vector3 = ejected_pos[j]
			min_sep = minf(min_sep, Vector2(a.x - b.x, a.z - b.z).length())
	_log("ejected positions %s min separation %.2f m" % [str(ejected_pos), min_sep])
	_check(min_sep >= 0.8, "ejected occupants get distinct exit spots (min sep %.2f m)" % min_sep)
	for ep: Node in extra_players:
		ep.queue_free()
	_check(not v.is_in_group(&"robot_target"), "wreck leaves robot_target")
	v.call(&"request_enter", -1)
	await physics_frame
	_check((v.get(&"seat_peers") as PackedInt32Array).count(1) == 0, "cannot enter a wreck")
	await _wait_physics(2.5)
	_check(wreck_gone.size() == 1 and not is_instance_valid(v), "wreck despawned after wreck_despawn_sec")

	# --- Streaming safety: no ground under -> stays frozen, doesn't fall ---
	var v2: Node = VehicleSpawnerSetup.host_spawn(world, &"veh_spin_scooter", Transform3D(Basis(), Vector3(150.0, 5.0, 0.0)))
	_check(v2 != null, "spawned scooter over the void")
	if v2 != null:
		await _wait_physics(2.0)
		var y2: float = (v2 as Node3D).global_position.y
		var gh2: float = float(v2.call(&"_dem_ground_height", 150.0, 0.0))
		var wheel_bottom2: float = y2 + float(v2.call(&"_get_min_wheel_bottom_local_y"))
		_log("void scooter y=%.2f frozen=%s dem=%.2f wheel_bottom=%.2f" % [y2, str(v2.call(&"is_stream_frozen")), gh2, wheel_bottom2])
		if is_finite(gh2):
			_check(bool(v2.call(&"is_stream_frozen")) and absf(wheel_bottom2 - gh2) < 0.2, "vehicle with no collider parks frozen at DEM ride height")
		else:
			_check(bool(v2.call(&"is_stream_frozen")) and y2 > 4.0, "vehicle with no ground stays frozen in place")
		_check(int(v2.call(&"get_seat_count")) == 1, "scooter has 1 seat")
	# Far vehicle on ground freezes; player approach unfreezes it on the ground.
	var v3: Node = VehicleSpawnerSetup.host_spawn(world, &"veh_pupd_interceptor", Transform3D(Basis(), Vector3(-60.0, 3.0, 60.0)))
	if v3 != null:
		player.global_position = Vector3(90.0, 0.05, -90.0)  # ~212 m away
		await _wait_physics(1.5)
		var far_frozen: bool = bool(v3.call(&"is_stream_frozen"))
		player.global_position = Vector3(-55.0, 0.05, 60.0)
		await _wait_physics(1.5)
		var y3: float = (v3 as Node3D).global_position.y
		_log("interceptor far_frozen=%s near_frozen=%s y=%.2f" % [str(far_frozen), str(v3.call(&"is_stream_frozen")), y3])
		_check(far_frozen, "idle vehicle > 120 m from players freezes")
		_check(not bool(v3.call(&"is_stream_frozen")) and y3 > -0.5 and y3 < 2.5, "player approach unfreezes + ground snap")
	_finish()


func _finish() -> void:
	_log("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/logs/life"))
	var f := FileAccess.open("res://build/logs/life/test_vehicle_enter_drive_exit.log", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_lines) + "\n")
		f.close()
	quit(0 if _fails == 0 else 1)
