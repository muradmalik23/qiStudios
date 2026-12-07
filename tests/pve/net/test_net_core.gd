extends SceneTree
## Net core smoke test (owner: net-core). Run:
##   .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/net/test_net_core.gd
## Scenarios: offline session, host()/leave(), in-process host+client handshake (client Net lives under
## /root/Client with its own SceneMultiplayer), spawn registry + net_mount on a bare Node3D world.

const NetScript: GDScript = preload("res://autoload/Net.gd")
const NetMount: GDScript = preload("res://gameplay/mounts/net_mount.gd")

var _fails: int = 0
var _passes: int = 0
var _local_ready_node: Node = null


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait_until(cond: Callable, timeout_ms: int) -> bool:
	var end: int = Time.get_ticks_msec() + timeout_ms
	while Time.get_ticks_msec() < end:
		if bool(cond.call()):
			return true
		await process_frame
	return bool(cond.call())


func _run() -> void:
	await _frames(2)
	var net: Node = root.get_node_or_null("Net")
	if net == null:
		net = NetScript.new()
		net.name = "Net"
		root.add_child(net)
		await _frames(2)
		print("INFO: Net instantiated by test (not an autoload)")
	else:
		print("INFO: using existing /root/Net (script=%s)" % net.get_script().resource_path)
	_check(net.has_method("register_spawnable") and net.has_method("start_offline"), "Net exposes spec API")

	# ---- 1. offline ----
	net.start_offline("  Tester  ")
	_check(net.players.size() == 1 and net.players.has(1), "offline: players == {1}")
	_check(String(net.players[1].name) == "Tester", "offline: name stripped")
	_check(net.is_host(), "offline: is_host")
	_check(net.local_peer_id() == 1, "offline: local_peer_id == 1")
	_check(not net.is_online(), "offline: not online")
	_check(root.multiplayer.multiplayer_peer is OfflineMultiplayerPeer, "offline: OfflineMultiplayerPeer")
	net.set_player_name("   ")
	_check(String(net.players[1].name) == "Player", "empty name -> Player")
	net.set_player_name("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
	_check(String(net.players[1].name).length() == 16, "name clamped to 16")
	net.set_loadout({"primary": {"id": "zucrow_carbine", "tier": 2}, 5.5: "bad key"})
	_check(net.players[1].loadout.has("primary") and net.players[1].loadout.size() == 1, "loadout sanitized")
	_check(int(net.players[1].loadout.primary.get("tier", -1)) == 0, "loadout tier forced to 0 (Loadout.sanitize_lobby_dict)")
	net.set_loadout({"primary": {"id": "rifle"}})
	_check(not net.players[1].loadout.has("primary"), "non-starter weapon id dropped")
	# Option change clears non-host READY (coordinator decision); host flag untouched.
	net.players[2] = {"name": "Fake", "ready": true, "color": 1, "loadout": {}}
	net.players[1]["ready"] = true
	net.set_match_option(&"difficulty", &"hard")
	_check(not bool(net.players[2].ready), "option change clears non-host ready")
	_check(bool(net.players[1].ready), "option change keeps host ready")
	net.players[2]["ready"] = true
	net.set_match_option(&"difficulty", &"hard")
	_check(bool(net.players[2].ready), "no-op option set keeps ready")
	net.players.erase(2)
	net.set_match_option(&"difficulty", &"normal")
	_check(net.get_join_address() == "", "get_join_address() empty when not a client")
	net.set_ready(true)
	_check(bool(net.players[1].ready) and net.can_start(), "ready + can_start")
	net.leave("test")
	_check(net.players.is_empty() and not net.in_match, "leave resets players")

	# ---- 2. host ----
	# Port override (--port is a Net test hook) so we don't collide with a concurrently running LAN harness on 24565.
	net.cli["port"] = "24575"
	var err: int = net.host("HostA")
	_check(err == OK, "host() returns OK (err=%d)" % err)
	_check(net.players.has(1) and String(net.players[1].name) == "HostA", "host: players[1] exists")
	_check(net.is_host() and net.is_online(), "host: is_host and is_online")
	_check(root.multiplayer.multiplayer_peer is ENetMultiplayerPeer, "host: ENet peer")

	# ---- 3. in-process client handshake ----
	var client_root := Node.new()
	client_root.name = "Client"
	root.add_child(client_root)
	set_multiplayer(SceneMultiplayer.new(), NodePath("/root/Client"))
	var cnet: Node = NetScript.new()
	cnet.name = "Net"
	client_root.add_child(cnet)
	cnet.cli["port"] = "24575"
	await _frames(2)
	var got_success: Array = [false]
	cnet.connection_succeeded.connect(func() -> void: got_success[0] = true)
	var jerr: int = cnet.join("127.0.0.1", "HostA")
	_check(jerr == OK, "join() returns OK")
	var ok: bool = await _wait_until(func() -> bool: return net.players.size() == 2 and cnet.players.size() == 2, 6000)
	_check(ok, "handshake: both sides see 2 players (host=%d client=%d)" % [net.players.size(), cnet.players.size()])
	_check(got_success[0], "client: connection_succeeded emitted")
	var cid: int = cnet.local_peer_id()
	_check(cid > 1 and net.players.has(cid), "host registered client id %d" % cid)
	if net.players.has(cid):
		_check(String(net.players[cid].name) == "HostA (2)", "duplicate name deduped -> '%s'" % net.players[cid].name)
		_check(int(net.players[cid].color) == 1, "client got color 1")
	_check(not net.can_start(), "can_start false until client ready")
	cnet.set_ready(true)
	ok = await _wait_until(func() -> bool: return net.players.has(cid) and bool(net.players[cid].ready), 3000)
	_check(ok and net.can_start(), "client ready reaches host; can_start true")
	ok = await _wait_until(func() -> bool: return cnet.players.has(cid) and bool(cnet.players[cid].ready), 3000)
	_check(ok, "ready synced back to client")
	cnet.leave("client quit")
	ok = await _wait_until(func() -> bool: return net.players.size() == 1, 4000)
	_check(ok, "host drops client after client leave()")
	net.leave("done")
	_check(net.players.is_empty() and root.multiplayer.multiplayer_peer is OfflineMultiplayerPeer, "host leave resets to offline")
	cnet.queue_free()
	await _frames(2)

	# ---- 4. spawn registry + net_mount (offline) ----
	net.start_offline("Solo")
	var eb: Node = root.get_node_or_null("EventBus")
	if eb != null and eb.has_signal("local_player_ready"):
		eb.connect("local_player_ready", func(n: Node) -> void: _local_ready_node = n)
	net.register_spawnable(&"enemy", &"dummy", func(_d: Dictionary) -> Node: return Node3D.new())
	var world := Node3D.new()
	world.name = "TestWorld"
	root.add_child(world)
	NetMount.mount(world)
	for n in ["Players", "Enemies", "Pickups", "Vehicles"]:
		_check(world.get_node_or_null(n) is Node3D, "mount: container %s" % n)
	for n in ["PlayerSpawner", "EnemySpawner", "PickupSpawner", "VehicleSpawner"]:
		var sp: MultiplayerSpawner = world.get_node_or_null(n) as MultiplayerSpawner
		_check(sp != null and sp.spawn_function.is_valid() and sp.get_node_or_null(sp.spawn_path) != null, "mount: %s wired" % n)
	ok = await _wait_until(func() -> bool: return world.get_node_or_null("Players/1") != null, 3000)
	_check(ok, "offline mount spawned Players/1")
	var p1: Node = world.get_node_or_null("Players/1")
	if p1 != null:
		_check(p1.is_in_group(&"player"), "player in group 'player'")
		_check(p1 is Node3D and Vector2((p1 as Node3D).position.x, (p1 as Node3D).position.z).distance_to(Vector2(0, 42)) < 0.05, "player at fallback spawn XZ (pos=%s)" % str((p1 as Node3D).position))
	await _frames(3)
	if eb != null and eb.has_signal("local_player_ready"):
		_check(_local_ready_node == p1 and p1 != null, "EventBus.local_player_ready emitted with Players/1")
	var e: Node = net.spawn_entity(&"enemy", {"t": &"dummy", "p": Vector3(1, 2, 3)})
	_check(e != null and e.get_parent() == world.get_node("Enemies"), "spawn_entity -> Enemies child")
	if e != null:
		_check(String(e.name) == "dummy_1" and (e as Node3D).position == Vector3(1, 2, 3), "entity name/pos (%s)" % e.name)
		_check(e.get_meta("net_spawn_data", {}).get("id", -1) == 1, "entity net_spawn_data id")
		net.despawn_entity(e)
		await _frames(2)
		_check(not is_instance_valid(e), "despawn_entity frees node")
	var unk: Node = net.spawn_entity(&"enemy", {"t": "nope", "p": Vector3.ZERO})
	_check(unk != null, "unknown type -> placeholder (warning expected)")
	world.queue_free()
	net.cli.erase("port")
	net.leave("end")
	await _frames(2)

	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
