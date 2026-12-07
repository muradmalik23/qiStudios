extends SceneTree
## Real two-peer ENet test in ONE process (worker B). Two SubViewport branches (own World3D each) with their own
## SceneMultiplayer (set_multiplayer(api, root_path)); identical relative node paths so rig RPCs line up.
## Flow: client fires (local input path) -> host validates + damages host dummy -> client gets fire ack (_sync_entry),
## damage_dealt relay; host-owned rig fires -> client mirror receives fire_fx; client weapon switch replicates.

const H := preload("res://tests/pve/weapons/_harness.gd")
const PORT := 28911

var _bus_hits: Array = []


func _initialize() -> void:
	_run.call_deferred()


func _branch(name_s: String) -> SubViewport:
	var vp := SubViewport.new()
	vp.name = name_s
	vp.own_world_3d = true
	vp.size = Vector2i(64, 64)
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(vp)
	var world := Node3D.new()
	world.name = "World"
	vp.add_child(world)
	world.add_child(H._box_body("Floor", Vector3(200, 1, 200), Vector3(0, -0.5, 0)))
	return vp


func _player(world: Node, pid: int, local: bool, pos: Vector3) -> Node:
	var player = H.FakePlayer.new()
	player.name = str(pid)
	player.peer_id = pid
	player.local = local
	H.PhysicsLayersScript.configure_player(player)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	player.add_child(cs)
	player.add_to_group(&"player")
	var head := Node3D.new()
	head.name = "HeadPivot"
	head.position = Vector3(0, 1.6, 0)
	player.add_child(head)
	var cam := Camera3D.new()
	cam.name = "FirstPersonCamera3D"
	head.add_child(cam)
	player.camera = cam
	var anchor := Node3D.new()
	anchor.name = "ViewmodelAnchor"
	cam.add_child(anchor)
	var rig: Node = (load(H.RIG_PATH) as Script).new()
	rig.name = "WeaponRig"
	rig.set("solo_drone_enabled", false)
	anchor.add_child(rig)
	player.rig = rig
	player.position = pos
	world.add_child(player)
	rig.call("setup", player, cam, null)
	return player


func _dummy(world: Node, pos: Vector3) -> Node:
	var d: CharacterBody3D = H.DummyScript.new()
	d.setup_dummy(1.0e6, 0.0, {})
	d.name = "Target"
	world.add_child(d)
	d.global_position = pos
	return d


func _on_bus_damage(peer, t, dealt, crit, pos) -> void:
	_bus_hits.append({"peer": peer, "t": t, "dealt": dealt})


func _host_gadget() -> Node3D:
	var host_vp := root.get_node_or_null("HostBranch")
	if host_vp == null:
		return null
	for c in host_vp.find_children("*", "Node3D", true, false):
		var s: Script = c.get_script()
		if s != null and str(s.resource_path).ends_with("ThrownGadget.gd") and not c.is_queued_for_deletion():
			return c as Node3D
	return null


func _count_gadgets(host_side: bool) -> int:
	var n := 0
	var host_vp := root.get_node_or_null("HostBranch")
	for c in root.find_children("*", "Node3D", true, false):
		var s: Script = c.get_script()
		if s == null or not str(s.resource_path).ends_with("ThrownGadget.gd"):
			continue
		var in_host := host_vp != null and host_vp.is_ancestor_of(c)
		if in_host == host_side:
			n += 1
	return n


func _wait_until(cond: Callable, sec: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())


func _run() -> void:
	var host_vp := _branch("HostBranch")
	var cli_vp := _branch("ClientBranch")
	var host_mp := SceneMultiplayer.new()
	var cli_mp := SceneMultiplayer.new()
	set_multiplayer(host_mp, host_vp.get_path())
	set_multiplayer(cli_mp, cli_vp.get_path())
	var hp := ENetMultiplayerPeer.new()
	H.ok(hp.create_server(PORT, 4) == OK, "ENet server created on %d" % PORT)
	host_mp.multiplayer_peer = hp
	var cp := ENetMultiplayerPeer.new()
	H.ok(cp.create_client("127.0.0.1", PORT) == OK, "ENet client created")
	cli_mp.multiplayer_peer = cp
	var connected := await _wait_until(func(): return cp.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED and host_mp.get_peers().size() == 1, 5.0)
	H.ok(connected, "client connected to host")
	if not connected:
		H.done(self)
		return
	var cid := cli_mp.get_unique_id()
	H.ok(cid > 1 and host_mp.get_peers().has(cid), "host sees client peer %d" % cid)

	var bus: Node = root.get_node_or_null("/root/EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.connect(&"damage_dealt", _on_bus_damage)

	# Mirror worlds: host player "1" and client player "<cid>" in both branches, same relative paths.
	var hw: Node = host_vp.get_node("World")
	var cw: Node = cli_vp.get_node("World")
	var h_dummy := _dummy(hw, Vector3(0, 0, -10))
	var c_dummy := _dummy(cw, Vector3(0, 0, -10))
	var h_p1 := _player(hw, 1, true, Vector3(-3, 0, 0))
	var h_pc := _player(hw, cid, false, Vector3(0, 0, 0))
	var c_p1 := _player(cw, 1, false, Vector3(-3, 0, 0))
	var c_pc := _player(cw, cid, true, Vector3(0, 0, 0))
	var h_rig: Node = h_pc.rig
	var c_rig: Node = c_pc.rig
	H.eq(str(h_rig.get_path()).replace(str(host_vp.get_path()), ""), str(c_rig.get_path()).replace(str(cli_vp.get_path()), ""), "rig relative paths match")
	H.ok(c_rig._is_local_owner() and not h_rig._is_local_owner(), "ownership: client rig local, host copy remote")
	H.ok(h_rig._is_server() and not c_rig._is_server(), "host rig is server, client rig is not")
	await physics_frame
	await physics_frame
	# aim both copies at the dummy
	for p in [h_pc, c_pc]:
		var cam: Camera3D = p.camera
		cam.look_at(Vector3(0, 0.9, -10))
	await _wait_until(func(): return bool(c_rig.get("_synced")) if "_synced" in c_rig else true, 3.0)
	await create_timer(0.5).timeout

	# ---------------------------------------------------------------- client fires through the real input path
	var host_fired: Array = []
	h_rig.connect(&"host_fired", func(s, w, fx): host_fired.append(fx))
	var host_rej: Array = []
	h_rig.connect(&"fire_rejected", func(s, r): host_rej.append(r))
	var hp0: float = h_dummy.hp
	var mag0 := float(h_rig.get_slot_entry(&"primary").mag)
	c_rig.set_trigger(true)
	await create_timer(0.35).timeout
	c_rig.set_trigger(false)
	var got := await _wait_until(func(): return host_fired.size() >= 2, 3.0)
	H.ok(got, "host received + executed client shots (%d fired, rejects %s)" % [host_fired.size(), str(host_rej)])
	H.ok(not host_rej.has("rate"), "no 'rate' rejects for legit client auto fire over ENet")
	H.ok(h_dummy.hp < hp0, "host dummy damaged by client shots (%s -> %s)" % [hp0, h_dummy.hp])
	H.eq(float(c_dummy.hp), 1.0e6, "client mirror dummy NOT damaged by prediction (host authoritative)")
	var acked := await _wait_until(func(): return (c_rig.get("_pending") as Array).is_empty(), 3.0)
	H.ok(acked, "client pending predictions acked by _sync_entry")
	await create_timer(0.3).timeout
	var hm := float(h_rig.get_slot_entry(&"primary").mag)
	var cm := float(c_rig.get_slot_entry(&"primary").mag)
	H.near(cm, hm, 0.01, "client mag reconciled to host mag")
	H.near(mag0 - hm, float(host_fired.size()), 0.01, "host spent 1 round per executed shot")
	var relayed := false
	for h in _bus_hits:
		if h.t == c_dummy:
			relayed = true
	H.ok(relayed, "damage_dealt relayed to client (resolved to client-branch dummy) [%d bus events]" % _bus_hits.size())

	# ---------------------------------------------------------------- host-owned rig fires -> client mirror gets fire_fx
	var mirror: Node = c_p1.rig
	var s0: int = int(mirror.get("_shot_count"))
	var hcam: Camera3D = h_p1.camera
	var r: Dictionary = h_p1.rig.server_fire_direct(&"primary", hcam.global_position, (Vector3(0, 0.9, -10) - hcam.global_position).normalized(), {}, true)
	H.ok(bool(r.get("ok", false)), "host-owner server_fire_direct ok")
	var fxd := await _wait_until(func(): return int(mirror.get("_shot_count")) > s0, 3.0)
	H.ok(fxd, "client mirror of host rig received fire_fx (shot pulse)")

	# ---------------------------------------------------------------- client weapon switch replicates to host
	H.ok(c_rig.switch_slot(&"secondary"), "client switch_slot(secondary)")
	var sw := await _wait_until(func(): return h_rig.get_active_slot() == &"secondary", 3.0)
	H.ok(sw, "host copy sees client's active slot = secondary")
	H.eq(StringName(str(h_pc.weapon_id)), StringName(str(h_rig.get_active_weapon_id())), "host wrote owner.weapon_id for client player")

	# ---------------------------------------------------------------- client throws a textbook (gadget1 world entity)
	var hd_calls0: int = int(h_dummy.call(&"count", &"apply_damage"))
	var hp_before: float = h_dummy.hp
	var bus0 := _bus_hits.size()
	var gad_host: Array = []
	h_rig.connect(&"host_fired", func(s, w, fx): gad_host.append(StringName(str(s))))
	var charges0 := float(h_rig.get_slot_entry(&"gadget1").mag)
	H.ok(c_rig.throw_grenade(), "client throw_grenade() accepted locally")
	var thrown := await _wait_until(func(): return gad_host.has(&"gadget1"), 3.0)
	H.ok(thrown, "host spawned the client's textbook (host_fired gadget1)")
	H.near(float(h_rig.get_slot_entry(&"gadget1").mag), charges0 - 1.0, 0.01, "host spent 1 textbook charge")
	var replica_seen := await _wait_until(func(): return _count_gadgets(false) >= 1, 2.0)
	H.ok(replica_seen, "client branch/peer sees a replica ThrownGadget via _world_fx (%d replicas, %d host)" % [_count_gadgets(false), _count_gadgets(true)])
	# The lobbed book can carry past the dummy, so keep the HOST dummy 1.5 m beside the host's real gadget until it
	# detonates. That tests host-only damage + exactly-once events, not throw ballistics.
	var seen_g := false
	var t_end := Time.get_ticks_msec() + 5000
	var last_g := Vector3.ZERO
	while Time.get_ticks_msec() < t_end:
		var g := _host_gadget()
		if g != null:
			seen_g = true
			last_g = g.global_position
			(h_dummy as Node3D).global_position = Vector3(last_g.x + 1.5, maxf(0.0, last_g.y - 0.9), last_g.z)
		elif seen_g:
			break
		await physics_frame
	await create_timer(0.4).timeout
	print("textbook: host gadget last seen at %s (seen=%s)" % [last_g, seen_g])
	(h_dummy as Node3D).global_position = Vector3(0, 0, -10)
	var hd_calls := int(h_dummy.call(&"count", &"apply_damage")) - hd_calls0
	var host_ev := 0
	var cli_ev := 0
	for i in range(bus0, _bus_hits.size()):
		if _bus_hits[i].t == h_dummy:
			host_ev += 1
		elif _bus_hits[i].t == c_dummy:
			cli_ev += 1
	print("textbook: host dummy apply_damage calls=%d hp %s -> %s, host bus events=%d, client relays=%d" % [hd_calls, hp_before, h_dummy.hp, host_ev, cli_ev])
	H.ok(hd_calls >= 1 and h_dummy.hp < hp_before, "textbook blast damaged the HOST dummy (%d hits)" % hd_calls)
	H.eq(float(c_dummy.hp), 1.0e6, "client mirror dummy untouched by the textbook (only host applies damage)")
	H.eq(host_ev, hd_calls, "exactly one host damage_dealt per textbook hit")
	H.eq(cli_ev, hd_calls, "exactly one client damage_dealt relay per textbook hit")

	# ---------------------------------------------------------------- spoof: client claims to fire host's rig
	var rej0 := host_rej.size()
	var h1_rej: Array = []
	h_p1.rig.connect(&"fire_rejected", func(s, rr): h1_rej.append(rr))
	c_p1.rig.request_fire.rpc_id(1, "primary", Vector3(-3, 1.6, 0), Vector3.FORWARD, 99, {})
	var spoof := await _wait_until(func(): return h1_rej.has("bad_sender"), 2.0)
	H.ok(spoof, "host rejects client firing someone else's rig (bad_sender)")

	cp.close()
	hp.close()
	H.done(self)
