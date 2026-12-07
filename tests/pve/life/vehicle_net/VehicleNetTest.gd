extends Node3D
## 2-process vehicle net-sync test (CONTRACT §4). Launched by tests/pve/life/test_vehicle_net_sync.ps1:
##   Godot --headless --path . res://tests/pve/life/vehicle_net/VehicleNetTest.tscn -- --role=host|client --port=24610
## Host: ENet server, spawns a gator through VehicleSpawnerSetup once the client connects.
## Client: sees the replicated vehicle, request_enter(0), drives 3 s, brakes, compares its
## interpolated copy with the host's authoritative position (RPC round trip), exits, reports.

const VehicleSpawnerSetup = preload("res://entities/vehicles/net/VehicleSpawnerSetup.gd")
const StandIn = preload("res://tests/pve/life/vehicle_net/StandInPlayer.gd")

const TIMEOUT_SEC: float = 45.0
const SPAWN_POS: Vector3 = Vector3(0.0, 1.0, 0.0)

var role: String = "host"
var port: int = 24610
var world: Node3D
var _fails: int = 0
var _done: bool = false
var _start_ms: int = 0
var _host_pos_reply: Variant = null
var _client_result: Variant = null


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--role="):
			role = a.substr(7)
		elif a.begins_with("--port="):
			port = a.substr(7).to_int()
	_start_ms = Time.get_ticks_msec()
	_build_world()
	# Prefer the Net autoload (it installs an auth handshake on the SceneMultiplayer, so a raw
	# ENet peer would never finish authenticating). Net reads --port=<n> from the user args.
	var net: Node = get_node_or_null("/root/Net")
	var err: int = OK
	var via: String = "raw ENet"
	if net != null and net.has_method(&"host") and net.has_method(&"join"):
		via = "Net autoload"
		if role == "host":
			err = int(net.call(&"host", "VehHost"))
		else:
			err = int(net.call(&"join", "127.0.0.1:%d" % port, "VehClient"))
	else:
		var peer := ENetMultiplayerPeer.new()
		if role == "host":
			err = peer.create_server(port, 4)
		else:
			err = peer.create_client("127.0.0.1", port)
		if err == OK:
			multiplayer.multiplayer_peer = peer
	if err != OK:
		_log("FAIL  ENet create (%s via %s) err=%d" % [role, via, err])
		_fails += 1
		_finish()
		return
	_log("[%s] ENet up on 127.0.0.1:%d via %s unique_id=%d" % [role, port, via, multiplayer.get_unique_id()])
	if role == "host":
		multiplayer.peer_connected.connect(_on_host_peer_connected)
		multiplayer.peer_disconnected.connect(func(id: int) -> void: _log("[host] peer %d disconnected" % id))
		_add_player(1, Vector3(-4.0, 0.05, 6.0))
	else:
		multiplayer.connected_to_server.connect(_on_client_connected)
		multiplayer.connection_failed.connect(func() -> void:
			_check(false, "client connection")
			_finish())
	_timeout_watch()


func _log(s: String) -> void:
	print(s)


func _check(cond: bool, label: String) -> void:
	_log(("PASS  " if cond else "FAIL  ") + "[%s] %s" % [role, label])
	if not cond:
		_fails += 1


func _build_world() -> void:
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	world.set_meta(&"vehicle_spawner_force_local", true)
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1
	var gcs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(300.0, 1.0, 300.0)
	gcs.shape = box
	gcs.position = Vector3(0.0, -0.5, 0.0)
	ground.add_child(gcs)
	world.add_child(ground)
	VehicleSpawnerSetup.ensure_spawner(world)


func _add_player(peer_id: int, pos: Vector3) -> CharacterBody3D:
	var existing: Node = world.get_node_or_null(str(peer_id))
	if existing != null:
		return existing as CharacterBody3D
	var p: CharacterBody3D = StandIn.new()
	p.name = str(peer_id)
	p.position = pos  # before add_child (world at origin); see test_vehicle_enter_drive_exit.gd
	world.add_child(p)
	return p


func _vehicle() -> Node3D:
	var c: Node = world.get_node_or_null("Vehicles")
	if c == null:
		return null
	for n: Node in c.get_children():
		if n.has_method(&"request_enter"):
			return n as Node3D
	return null


func _timeout_watch() -> void:
	await get_tree().create_timer(TIMEOUT_SEC).timeout
	if not _done:
		_check(false, "finished before %.0f s timeout" % TIMEOUT_SEC)
		_finish()


# ---------------- host ----------------

func _on_host_peer_connected(id: int) -> void:
	_log("[host] peer %d connected" % id)
	# Stand-in for the client's player (real game: player spawner). Right next to the driver door.
	_add_player(id, Vector3(2.2, 0.05, 0.0))
	await get_tree().create_timer(0.5).timeout
	var v: Node = VehicleSpawnerSetup.host_spawn(world, &"veh_turbo_gator", Transform3D(Basis(), SPAWN_POS), {"sp": 1})
	_check(v != null, "host_spawn vehicle")
	if v != null:
		_log("[host] spawned %s" % str(v.get_path()))
		v.connect(&"seat_changed", func(seat: int, pid: int) -> void: _log("[host] seat_changed seat=%d peer=%d" % [seat, pid]))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_query_host_pos() -> void:
	var v: Node3D = _vehicle()
	var pos: Vector3 = v.global_position if v != null else Vector3.INF
	var seats: PackedInt32Array = v.get(&"seat_peers") if v != null else PackedInt32Array()
	_rpc_host_pos_reply.rpc_id(multiplayer.get_remote_sender_id(), pos, seats)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_apply_test_status() -> void:
	var v: Node3D = _vehicle()
	if v != null and v.has_method(&"apply_cryo"):
		v.call(&"apply_cryo", 2.5, null)
		_log("[host] applied cryo 2.5 for the status-sync check")


func _rel_basis(v: Node3D, m: Node3D) -> Basis:
	if v == null or m == null or not m.is_inside_tree():
		return Basis()
	return (v.global_transform.basis.orthonormalized().inverse() * m.global_transform.basis).orthonormalized()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_client_report(ok: bool, summary: String) -> void:
	_log("[host] client report ok=%s: %s" % [str(ok), summary])
	_client_result = ok
	var v: Node3D = _vehicle()
	var seats: PackedInt32Array = v.get(&"seat_peers") if v != null else PackedInt32Array()
	_check(ok, "client reported success")
	_check(v != null and seats.count(multiplayer.get_remote_sender_id()) == 0, "host: client seat freed after exit (%s)" % str(seats))
	_check(v != null and v.global_position.distance_to(SPAWN_POS) > 10.0, "host: authoritative vehicle moved > 10 m")
	await get_tree().create_timer(0.5).timeout
	_finish()


# ---------------- client ----------------

@rpc("authority", "call_remote", "reliable")
func _rpc_host_pos_reply(pos: Vector3, seats: PackedInt32Array) -> void:
	_host_pos_reply = [pos, seats]


func _on_client_connected() -> void:
	var me: int = multiplayer.get_unique_id()
	_log("[client] connected as %d" % me)
	_add_player(1, Vector3(-4.0, 0.05, 6.0))
	var my_player: CharacterBody3D = _add_player(me, Vector3(2.2, 0.05, 0.0))
	# 1) wait for the replicated vehicle
	var v: Node3D = null
	while v == null and not _done:
		await get_tree().physics_frame
		v = _vehicle()
	if _done:
		return
	_check(true, "vehicle replicated to client: %s" % str(v.get_path()))
	await get_tree().create_timer(0.6).timeout
	_check(v.global_position.distance_to(SPAWN_POS) < 2.0, "client copy at spawn position (%s)" % str(v.global_position))
	# 2) request entry as driver
	v.call(&"request_enter", 0)
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000:
		await get_tree().physics_frame
		var s: PackedInt32Array = v.get(&"seat_peers")
		if s.size() > 0 and s[0] == me:
			break
	var seats: PackedInt32Array = v.get(&"seat_peers")
	_check(seats.size() > 0 and seats[0] == me, "host granted driver seat (seat_peers=%s)" % str(seats))
	_check(int(v.call(&"get_local_seat")) == 0, "client get_local_seat() == 0")
	_check(not my_player.visible, "client: own stand-in hidden while seated (fallback)")
	# 3) drive
	var p0: Vector3 = v.global_position
	v.call(&"set_drive_input", 1.0, 0.0, 0.0)
	# Wheel visuals must spin on the client copy (frozen kinematic body: no wheel physics).
	var fl_mesh: Node3D = v.get_node_or_null("WheelFL/WheelMesh") as Node3D
	var mesh_b0: Basis = _rel_basis(v, fl_mesh)
	var mesh_changed: bool = false
	var spin_total: float = 0.0
	var last_spin: float = float(v.call(&"get_visual_wheel_spin"))
	var td: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - td < 3000 and not _done:
		await get_tree().physics_frame
		var s_now: float = float(v.call(&"get_visual_wheel_spin"))
		spin_total += absf(wrapf(s_now - last_spin, -PI, PI))
		last_spin = s_now
		if fl_mesh != null and not _rel_basis(v, fl_mesh).is_equal_approx(mesh_b0):
			mesh_changed = true
	_check(spin_total > 3.0, "client wheel visual spun while moving (%.1f rad total)" % spin_total)
	_check(mesh_changed, "client WheelFL/WheelMesh rotation changed while moving")
	v.call(&"set_drive_input", 0.0, 0.0, 1.0)
	await get_tree().create_timer(2.0).timeout
	v.call(&"clear_drive_input")
	await get_tree().create_timer(0.5).timeout
	var p1: Vector3 = v.global_position
	var moved: float = Vector2(p1.x - p0.x, p1.z - p0.z).length()
	_check(moved > 10.0, "client copy moved %.2f m (> 10 m)" % moved)
	# 4) compare with host's authoritative position
	_host_pos_reply = null
	_rpc_query_host_pos.rpc_id(1)
	while _host_pos_reply == null and not _done:
		await get_tree().process_frame
	var hp: Vector3 = (_host_pos_reply as Array)[0]
	var cp: Vector3 = v.global_position
	var err_m: float = hp.distance_to(cp)
	_log("[client] host pos %s client pos %s error %.3f m" % [str(hp), str(cp), err_m])
	_check(err_m < 1.5, "client copy within 1.5 m of host (%.3f m)" % err_m)
	# Also sample during motion: drive again 1 s and compare mid-motion (≤ ~interp delay lag).
	v.call(&"set_drive_input", 1.0, 0.3, 0.0)
	await get_tree().create_timer(1.0).timeout
	await get_tree().physics_frame
	var rb: Basis = _rel_basis(v, fl_mesh)
	var vis_yaw: float = atan2(-rb.x.z, rb.x.x)
	var aux_steer: float = (v.get(&"net_aux") as Vector4).x
	_log("[client] steer: net_aux.x=%.3f WheelFL visual yaw=%.3f" % [aux_steer, vis_yaw])
	_check(absf(vis_yaw) > 0.01 and absf(vis_yaw - aux_steer) < 0.1, "client front wheel visual steers from net_aux (yaw %.3f vs %.3f)" % [vis_yaw, aux_steer])
	_host_pos_reply = null
	var cp_moving: Vector3 = v.global_position
	_rpc_query_host_pos.rpc_id(1)
	while _host_pos_reply == null and not _done:
		await get_tree().process_frame
	var hp_moving: Vector3 = (_host_pos_reply as Array)[0]
	_log("[client] moving: host %s client %s gap %.3f m (interp delay included)" % [str(hp_moving), str(cp_moving), hp_moving.distance_to(cp_moving)])
	v.call(&"set_drive_input", 0.0, 0.0, 1.0)
	await get_tree().create_timer(2.0).timeout
	v.call(&"clear_drive_input")
	# 5) exit
	v.call(&"request_exit")
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000:
		await get_tree().physics_frame
		if (v.get(&"seat_peers") as PackedInt32Array).count(me) == 0:
			break
	await get_tree().create_timer(0.3).timeout
	_check((v.get(&"seat_peers") as PackedInt32Array).count(me) == 0, "client sees seat freed after request_exit")
	_check(my_player.visible, "client: own stand-in visible again after exit")
	# 6) synced status bitmask: host applies cryo, client must see the flag + FX light.
	_rpc_apply_test_status.rpc_id(1)
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 4000 and not _done:
		await get_tree().physics_frame
		if (int(v.call(&"get_status_bits")) & 2) != 0:
			break
	var bits: int = int(v.call(&"get_status_bits"))
	_check((bits & 2) != 0, "client sees synced CRYO status flag (net_status=%d)" % bits)
	await get_tree().process_frame
	await get_tree().process_frame
	var sl: OmniLight3D = v.get_node_or_null("StatusFxLight") as OmniLight3D
	_check(sl != null and sl.visible, "client renders status FX light for cryo")
	_rpc_client_report.rpc_id(1, _fails == 0, "moved=%.2f err=%.3f" % [moved, err_m])
	await get_tree().create_timer(0.5).timeout
	_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	_log("RESULT[%s]: %s (%d failures)" % [role, "PASS" if _fails == 0 else "FAIL", _fails])
	get_tree().quit(0 if _fails == 0 else 1)
