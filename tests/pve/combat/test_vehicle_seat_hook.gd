extends "res://tests/pve/combat/combat_test_base.gd"
## Real Player.tscn + spawner vehicle (offline): request_enter -> on_vehicle_seat_changed hook ->
## seated driver (FP cam not current) / passenger (keeps weapons) -> request_exit -> on foot.
## Also smoke-tests apply_pin / teleport_to / set_stat_modifier / apply_status hooks.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/combat/test_vehicle_seat_hook.gd

const VehicleSpawnerSetup = preload("res://entities/vehicles/net/VehicleSpawnerSetup.gd")


func _run() -> void:
	hard_timeout_sec = 60.0
	root.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_world.set_meta(&"vehicle_spawner_force_local", true)
	var sp: MultiplayerSpawner = VehicleSpawnerSetup.ensure_spawner(_world)
	check(sp != null, "vehicle spawner created")

	var p: Node = await spawn_player("1", Vector3(3.0, 0.05, 0.0))
	if not check(p != null and p.has_method(&"on_vehicle_seat_changed"), "player has on_vehicle_seat_changed"):
		return
	var v: Node = VehicleSpawnerSetup.host_spawn(_world, &"veh_turbo_gator", Transform3D(Basis(), Vector3(0.0, 1.0, 0.0)), {"sp": 7})
	if not check(v != null and v.is_inside_tree(), "vehicle spawned"):
		return
	await physics_frames(60)

	var col: CollisionShape3D = p.get_node_or_null(^"CollisionShape3D") as CollisionShape3D
	var cam: Camera3D = p.call(&"get_fp_camera") as Camera3D

	# --- driver ---
	v.call(&"request_enter", 0)
	await physics_frames(4)
	check(bool(p.call(&"is_in_vehicle")), "driver: is_in_vehicle()")
	check(int(p.call(&"get_vehicle_seat")) == 0, "driver: get_vehicle_seat()==0 (got %d)" % int(p.call(&"get_vehicle_seat")))
	check(col != null and col.disabled, "driver: collision disabled")
	check(cam != null and not cam.current, "driver: FP camera not current")
	check(not bool(p.call(&"can_use_weapons")), "driver: weapons disabled")
	var seat_xf: Transform3D = v.call(&"get_seat_transform", 0)
	var d: float = (p as Node3D).global_position.distance_to(seat_xf.origin)
	check(d < 1.5, "driver follows seat (dist %.2f)" % d)

	v.call(&"request_exit")
	await physics_frames(4)
	check(int(p.call(&"get_vehicle_seat")) == -1, "exit: seat -1")
	check(not bool(p.call(&"is_in_vehicle")), "exit: not in vehicle")
	check(col != null and not col.disabled, "exit: collision re-enabled")
	check(cam != null and cam.current, "exit: FP camera current again")
	await physics_frames(40)

	# --- passenger ---
	v.call(&"request_enter", 1)
	await physics_frames(4)
	check(int(p.call(&"get_vehicle_seat")) == 1, "passenger: seat 1 (got %d)" % int(p.call(&"get_vehicle_seat")))
	check(cam != null and cam.current, "passenger: FP camera current")
	check(bool(p.call(&"can_use_weapons")), "passenger: keeps weapons")
	var seat1: Transform3D = v.call(&"get_seat_transform", 1)
	var d1: float = (p as Node3D).global_position.distance_to(seat1.origin)
	check(d1 < 1.5, "passenger follows seat (dist %.2f)" % d1)
	v.call(&"request_exit")
	await physics_frames(4)
	check(int(p.call(&"get_vehicle_seat")) == -1 and col != null and not col.disabled, "passenger exit: on foot")

	# --- going down while seated frees the seat ---
	v.call(&"request_enter", 0)
	await physics_frames(4)
	if p.has_method(&"apply_damage"):
		p.call(&"apply_damage", 100000.0)
		await physics_frames(6)
		var seats: PackedInt32Array = v.get(&"seat_peers")
		check(int(p.call(&"get_vehicle_seat")) == -1 and not seats.has(1), "downed while seated -> seat freed (seats %s)" % str(seats))
	if p.has_method(&"revive"):
		p.call(&"revive")
	await physics_frames(6)

	# --- teleport_to ---
	var tgt := Transform3D(Basis(), Vector3(20.0, 0.1, 20.0))
	p.call(&"teleport_to", tgt)
	await physics_frames(2)
	check((p as Node3D).global_position.distance_to(tgt.origin) < 0.6, "teleport_to moved player")

	# --- pin ---
	p.call(&"apply_pin", 1.0, null)
	check(bool(p.call(&"is_pinned")), "apply_pin -> is_pinned")
	p.call(&"clear_pin")
	check(not bool(p.call(&"is_pinned")), "clear_pin")

	# --- stat modifier max_hp_add ---
	var mhp0: float = float(p.get(&"max_hp"))
	p.call(&"set_stat_modifier", &"test", &"max_hp_add", 25.0, 0.0)
	await physics_frames(1)
	check(approx(float(p.get(&"max_hp")), mhp0 + 25.0, 0.5), "max_hp_add +25 (%.1f -> %.1f)" % [mhp0, float(p.get(&"max_hp"))])
	p.call(&"set_stat_modifier", &"test", &"max_hp_add", 0.0, 0.0)

	# --- graded status ---
	info("life_state=%d" % int(p.get(&"life_state")))
	p.set(&"invuln_left", 0.0)
	var hp0: float = float(p.get(&"hp"))
	p.call(&"apply_damage", 10.0)
	await physics_frames(1)
	var base_loss: float = hp0 - float(p.get(&"hp"))
	p.call(&"heal", 1000.0)
	await physics_frames(1)
	p.set(&"invuln_left", 0.0)
	p.call(&"apply_status", &"graded", {"mult": 1.5, "sec": 3.0})
	var hp1: float = float(p.get(&"hp"))
	p.call(&"apply_damage", 10.0)
	await physics_frames(1)
	var graded_loss: float = hp1 - float(p.get(&"hp"))
	info("damage base=%.2f graded=%.2f" % [base_loss, graded_loss])
	check(base_loss > 0.0 and graded_loss > base_loss * 1.2, "graded status amplifies damage")
	p.call(&"cleanse_status")
	check(not bool(p.call(&"has_status", &"graded")), "cleanse_status clears graded")
