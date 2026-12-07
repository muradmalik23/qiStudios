extends Node
## Weapons-team LAN probe: REAL 2-process replication check for client-driven gadgets.
## Spawned at /root/WeaponsLanProbe on EVERY process by WeaponRig._maybe_spawn_lan_probe() when the user arg
## --weapons_lan_probe is present (inert otherwise). Same node path on host and client, so the RPCs below work.
## Usage: powershell -File tools\run_lan_test.ps1 -Port 0 -Timeout 170 -ExtraArgs "--weapons_lan_probe"
## The CLIENT drives: (1) Pete-Bot drone deploy, (2) detour (orange barrel) wall deploy, (3) boomerang throw +
## catch, (4) CyberDeck short-circuit hack on an enemy. The host validates/authors; both sides print
## "WLAN PASS: ..." / "WLAN FAIL: ..." lines and a "WLAN SUMMARY role=... passed=N failed=M" line.

const DRONE_SCRIPT := "res://entities/weapons/world/PeteBotDrone.gd"
const WALL_SCRIPT := "res://entities/weapons/world/DetourWall.gd"
const BOOM_SCRIPT := "res://entities/weapons/world/BoomerangProjectile.gd"
const HACK_ID := &"hack_short_circuit"
const ENEMY_TYPE := &"sentry"

var _passed: int = 0
var _failed: int = 0
var _is_host: bool = false
var _cid: int = 0                      # the client peer id (as seen by both sides)
var _client_reports: Dictionary = {}   # host: key -> Variant reported by the client
var _host_cmds: Array = []             # client: queued commands from host
var _hack_events: Array = []           # [target_path, hack_id] seen on this peer's EventBus
var _enemy_path: String = ""
var _done: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	print("WLAN probe ready peer=", multiplayer.get_unique_id())
	_run.call_deferred()


func _log(msg: String) -> void:
	print("WLAN [%s] %s" % ["host" if _is_host else "client", msg])


func _ok(cond: bool, msg: String) -> bool:
	if cond:
		_passed += 1
		print("WLAN PASS: [%s] %s" % ["host" if _is_host else "client", msg])
	else:
		_failed += 1
		print("WLAN FAIL: [%s] %s" % ["host" if _is_host else "client", msg])
	return cond


# ------------------------------------------------------------------ helpers
func _now_ms() -> int:
	return Time.get_ticks_msec()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _wait_until(cond: Callable, sec: float) -> bool:
	var t0 := _now_ms()
	while _now_ms() - t0 < int(sec * 1000.0):
		if bool(cond.call()):
			return true
		await get_tree().physics_frame
	return bool(cond.call())


func _players() -> Array:
	var out: Array = []
	for p: Node in get_tree().get_nodes_in_group(&"player"):
		if p is Node3D and p.is_inside_tree():
			out.append(p)
	return out


func _peer_of(p: Node) -> int:
	if "peer_id" in p:
		return int(p.get("peer_id"))
	return int(String(p.name)) if String(p.name).is_valid_int() else 0


func _player_by_peer(peer: int) -> Node3D:
	for p: Node in _players():
		if _peer_of(p) == peer:
			return p as Node3D
	return null


func _rig_of(p: Node) -> Node:
	if p == null:
		return null
	if p.has_method(&"get_weapon_rig"):
		var r: Variant = p.call(&"get_weapon_rig")
		if r is Node:
			return r
	return p.find_child("WeaponRig", true, false)


func _deck_of(p: Node) -> Node:
	if p == null:
		return null
	if p.has_method(&"get_cyberdeck"):
		var d: Variant = p.call(&"get_cyberdeck")
		if d is Node:
			return d
	return p.find_child("CyberDeckAbility", true, false)


func _nodes_with_script(path: String) -> Array:
	var out: Array = []
	var cs := get_tree().current_scene
	if cs == null:
		return out
	for n: Node in cs.find_children("*", "", true, false):
		var s: Script = n.get_script()
		if s != null and s.resource_path == path and not n.is_queued_for_deletion():
			out.append(n)
	return out


func _owned(path: String, peer: int, replica: bool) -> Array:
	var out: Array = []
	for n: Node in _nodes_with_script(path):
		var rep: bool = bool(n.get("is_replica")) if "is_replica" in n else bool(n.get("replica")) if "replica" in n else false
		var op: int = int(n.get("owner_peer")) if "owner_peer" in n else int(n.get("peer_id")) if "peer_id" in n else -1
		if rep == replica and (peer < 0 or op == peer):
			out.append(n)
	return out


func _enemy() -> Node3D:
	if _enemy_path == "":
		return null
	return get_tree().root.get_node_or_null(NodePath(_enemy_path)) as Node3D


func _hp(n: Node) -> float:
	if n == null or not is_instance_valid(n):
		return -1.0
	# hp + shield: sentries carry a shield, and damage soaks it before hp moves.
	var h := float(n.get("hp")) if "hp" in n else -1.0
	if "shield" in n:
		h += float(n.get("shield"))
	return h


func _bus() -> Node:
	return get_tree().root.get_node_or_null(^"EventBus")


func _on_hack_executed(target: Variant, hack_id: Variant) -> void:
	var tp := ""
	if target is Node and is_instance_valid(target) and (target as Node).is_inside_tree():
		tp = str((target as Node).get_path())
	_hack_events.append([tp, str(hack_id)])


func _unlock_hacks() -> void:
	var gs: Node = get_tree().root.get_node_or_null(^"GameState")
	if gs != null and gs.has_method(&"unlock_quickhack"):
		gs.call(&"unlock_quickhack", HACK_ID)


# ------------------------------------------------------------------ RPCs
@rpc("any_peer", "call_remote", "reliable")
func _rpc_cmd(cmd: String, data: Dictionary) -> void:
	if multiplayer.get_remote_sender_id() != 1:
		return
	_host_cmds.append([cmd, data])


@rpc("any_peer", "call_remote", "reliable")
func _rpc_report(key: String, value: Variant) -> void:
	if not multiplayer.is_server():
		return
	_client_reports[key] = value


func _send(cmd: String, data: Dictionary = {}) -> void:
	_rpc_cmd.rpc_id(_cid, cmd, data)


func _report(key: String, value: Variant) -> void:
	_rpc_report.rpc_id(1, key, value)


func _await_report(key: String, sec: float) -> Variant:
	await _wait_until(func(): return _client_reports.has(key), sec)
	return _client_reports.get(key, null)


func _await_cmd(sec: float) -> Array:
	await _wait_until(func(): return not _host_cmds.is_empty(), sec)
	if _host_cmds.is_empty():
		return []
	return _host_cmds.pop_front()


# ------------------------------------------------------------------ main
func _run() -> void:
	# Wait for the match: 2 players spawned with rigs on this peer.
	var ok := await _wait_until(func():
		var ps := _players()
		if ps.size() < 2:
			return false
		for p in ps:
			if _rig_of(p) == null:
				return false
		return multiplayer.has_multiplayer_peer() and multiplayer.get_peers().size() > 0, 120.0)
	_is_host = multiplayer.is_server()
	if not ok:
		_ok(false, "match with 2 players + rigs never came up (players=%d)" % _players().size())
		_finish()
		return
	for p in _players():
		if _peer_of(p) != 1:
			_cid = _peer_of(p)
	if not _is_host:
		_cid = multiplayer.get_unique_id()
	var bus := _bus()
	if bus != null and bus.has_signal(&"hack_executed"):
		bus.connect(&"hack_executed", _on_hack_executed)
	_unlock_hacks()
	_log("match up: players=%d client_peer=%d" % [_players().size(), _cid])
	if _is_host:
		await _host_flow()
	else:
		await _client_flow()
	_finish()


func _finish() -> void:
	if _done:
		return
	_done = true
	print("WLAN SUMMARY role=%s passed=%d failed=%d" % ["host" if _is_host else "client", _passed, _failed])


func _process(_dt: float) -> void:
	# Host keeps every player alive so waves can't wipe the squad mid-probe (host-authoritative hp).
	if _is_host and not _done:
		for p in _players():
			if "invuln_left" in p:
				p.set("invuln_left", 5.0)
			if "hp" in p and float(p.get("hp")) < 50.0:
				p.set("hp", 100.0)


# ------------------------------------------------------------------ HOST
func _host_flow() -> void:
	await _wait(3.0)
	var cp: Node3D = _player_by_peer(_cid)
	var hrig: Node = _rig_of(cp)
	if not _ok(cp != null and hrig != null, "host has the client's player + rig copy (peer %d)" % _cid):
		return
	# Loadout for the client (host-authoritative give_weapon syncs to the owner).
	var g1: bool = bool(hrig.call(&"give_weapon", &"gadget1", &"detour_wall", 0))
	var g2: bool = bool(hrig.call(&"give_weapon", &"gadget2", &"pete_bot_drone", 0))
	var g3: bool = bool(hrig.call(&"give_weapon", &"melee", &"unfinished_p_boomerang", 0))
	_ok(g1 and g2 and g3, "host give_weapon detour_wall/pete_bot_drone/boomerang to client (%s %s %s)" % [g1, g2, g3])
	# Target enemy in a clear line from the client.
	var enemy := await _host_spawn_target(cp)
	if not _ok(enemy != null, "host spawned target %s near the client (%s)" % [ENEMY_TYPE, _enemy_path]):
		_send("abort")
		return
	_send("setup", {"enemy": _enemy_path})
	var rdy: Variant = await _await_report("ready", 15.0)
	_ok(rdy is Dictionary and bool((rdy as Dictionary).get("ok", false)), "client ready (sees enemy replica, loadout synced): %s" % str(rdy))

	await _host_item_drone(cp, enemy)
	await _host_item_wall(cp)
	await _host_item_boomerang(cp, hrig, enemy)
	await _host_item_hack(cp, enemy)
	_send("done")
	var cs: Variant = await _await_report("summary", 10.0)
	_log("client summary: %s" % str(cs))


func _host_spawn_target(cp: Node3D) -> Node3D:
	var svc: Node = get_tree().get_first_node_in_group(&"enemy_service")
	if svc == null or not svc.has_method(&"spawn_enemy"):
		_log("no EnemyService")
		return null
	var space := cp.get_world_3d().direct_space_state
	var from := cp.global_position + Vector3.UP * 1.5
	var fwd := -cp.global_basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var pick := Vector3.INF
	for i in 12:
		var d := fwd.rotated(Vector3.UP, TAU * float(i) / 12.0)
		var to := from + d * 11.0
		var q := PhysicsRayQueryParameters3D.create(from, to, 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			pick = cp.global_position + d * 9.0
			break
	if pick == Vector3.INF:
		pick = cp.global_position + fwd * 6.0
	var n: Variant = svc.call(&"spawn_enemy", ENEMY_TYPE, pick, {"force": true, "hp_mult": 60.0})
	if not (n is Node3D):
		return null
	var e := n as Node3D
	await _wait(0.5)
	if not is_instance_valid(e):
		return null
	_enemy_path = str(e.get_path())
	_log("target %s at %s hp=%.0f" % [_enemy_path, str(e.global_position), _hp(e)])
	return e


func _host_item_drone(cp: Node3D, enemy: Node3D) -> void:
	var before := _owned(DRONE_SCRIPT, _cid, false).size()
	var ehp0 := _hp(enemy)
	_send("fire", {"slot": "gadget2", "tag": "drone"})
	var fired: Variant = await _await_report("fired_drone", 8.0)
	_ok(bool(fired), "(1) client fired Pete-Bot gadget locally (_local_fire=%s)" % str(fired))
	var spawned := await _wait_until(func(): return _owned(DRONE_SCRIPT, _cid, false).size() > before, 6.0)
	var drones := _owned(DRONE_SCRIPT, _cid, false)
	_ok(spawned, "(1) host spawned an authoritative Pete-Bot owned by peer %d (%d)" % [_cid, drones.size()])
	var seen: Variant = await _await_report("seen_drone", 8.0)
	_ok(bool(seen), "(1) client sees the drone replica (is_replica) via world replication")
	if drones.is_empty():
		return
	var d: Node = drones[drones.size() - 1]
	# Does the drone engage the target? (turret; soft — depends on range/LOS)
	var engaged := await _wait_until(func(): return is_instance_valid(enemy) and _hp(enemy) < ehp0 - 0.5, 8.0)
	_log("(1) drone engaged target: %s (hp %.0f -> %.0f)" % [engaged, ehp0, _hp(enemy)])
	# Damage it on the host and verify the client replica tracks hp, then kill it.
	d.call(&"apply_damage", float(d.get("hp")) * 0.5, Vector3.ZERO, null, &"kinetic")
	_send("watch_hp", {"kind": "drone"})
	var rhp: Variant = await _await_report("hp_drone", 6.0)
	_ok(rhp is float and float(rhp) < 0.95, "(1) host damaged drone -> client replica hp ratio %s" % str(rhp))
	d.call(&"apply_damage", 99999.0, Vector3.ZERO, null, &"kinetic")
	var gone := await _wait_until(func(): return not is_instance_valid(d) or d.is_queued_for_deletion() or not bool(d.call(&"is_alive")), 4.0)
	_ok(gone, "(1) host drone destroyed by damage")
	var rgone: Variant = await _await_report("gone_drone", 8.0)
	_ok(bool(rgone), "(1) client replica drone removed after host destroy")


func _host_item_wall(cp: Node3D) -> void:
	var before := _owned(WALL_SCRIPT, _cid, false).size()
	_send("fire", {"slot": "gadget1", "tag": "wall"})
	var fired: Variant = await _await_report("fired_wall", 8.0)
	_ok(bool(fired), "(2) client fired detour wall gadget locally (_local_fire=%s)" % str(fired))
	var spawned := await _wait_until(func(): return _owned(WALL_SCRIPT, _cid, false).size() > before, 6.0)
	var walls := _owned(WALL_SCRIPT, _cid, false)
	_ok(spawned, "(2) host spawned an authoritative DetourWall owned by peer %d (%d)" % [_cid, walls.size()])
	var seen: Variant = await _await_report("seen_wall", 8.0)
	_ok(bool(seen), "(2) client sees the wall replica")
	if walls.is_empty():
		return
	var w: Node = walls[walls.size() - 1]
	w.call(&"apply_damage", float(w.get("hp")) * 0.5, Vector3.ZERO, null, &"kinetic")
	_send("watch_hp", {"kind": "wall"})
	var rhp: Variant = await _await_report("hp_wall", 6.0)
	_ok(rhp is float and float(rhp) < 0.95, "(2) host damaged wall -> client replica hp ratio %s" % str(rhp))
	w.call(&"apply_damage", 99999.0, Vector3.ZERO, null, &"kinetic")
	var gone := await _wait_until(func(): return not is_instance_valid(w) or w.is_queued_for_deletion() or not bool(w.call(&"is_alive")), 4.0)
	_ok(gone, "(2) host wall collapsed by damage")
	var rgone: Variant = await _await_report("gone_wall", 8.0)
	_ok(bool(rgone), "(2) client replica wall removed after host collapse")


func _host_item_boomerang(cp: Node3D, hrig: Node, enemy: Node3D) -> void:
	var ehp0 := _hp(enemy)
	var before := _owned(BOOM_SCRIPT, _cid, false).size()
	_send("fire", {"slot": "melee", "tag": "boom", "aim": true})
	var fired: Variant = await _await_report("fired_boom", 8.0)
	_ok(bool(fired), "(3) client threw the boomerang locally (_local_fire=%s)" % str(fired))
	var spawned := await _wait_until(func(): return _owned(BOOM_SCRIPT, _cid, false).size() > before, 5.0)
	_ok(spawned, "(3) host validated + spawned the authoritative boomerang (peer %d)" % _cid)
	var seen: Variant = await _await_report("seen_boom", 6.0)
	_ok(bool(seen), "(3) client sees the boomerang replica")
	var booms := _owned(BOOM_SCRIPT, _cid, false)
	if booms.is_empty():
		return
	var b: Node = booms[0]
	for x in booms:
		if bool(x.get("primary")) if "primary" in x else false:
			b = x
	# Cue the client inside the window. Window = eta <= 0.125 + 0.06 (remote allowance), or <= that after the
	# auto-catch. Cue at eta <= 0.15 so one-way RPC + client frame latency (~1-3 frames) still lands inside it.
	var sent := false
	var t0 := _now_ms()
	var mind := INF
	var host_ev: Array = []
	var on_rej := func(slot, reason): host_ev.append("reject %s %s @%dms" % [str(slot), str(reason), _now_ms() - t0])
	var on_fired := func(slot, _wid, fx): host_ev.append("fired %s perfect=%s @%dms" % [str(slot), str((fx as Dictionary).get("perfect", null)) if fx is Dictionary else "?", _now_ms() - t0])
	if hrig.has_signal(&"fire_rejected"):
		hrig.connect(&"fire_rejected", on_rej)
	if hrig.has_signal(&"host_fired"):
		hrig.connect(&"host_fired", on_fired)
	var cue_ms := -1
	while _now_ms() - t0 < 6000 and is_instance_valid(b) and not b.is_queued_for_deletion():
		var ph := int(b.get("phase"))
		var eta := float(b.call(&"eta"))
		if is_instance_valid(enemy):
			mind = minf(mind, (b as Node3D).global_position.distance_to(enemy.global_position + Vector3.UP * 0.9))
		if ph == 1 and eta <= 0.15:
			var hl: Variant = b.get("hit_log")
			_log("(3) boomerang closest approach to target %.2f m, host hit_log=%d, cue at host eta=%.3f" % [mind, (hl as Array).size() if hl is Array else -1, eta])
			cue_ms = _now_ms() - t0
			_send("catch", {})
			sent = true
			break
		await get_tree().physics_frame
	_ok(sent, "(3) host saw the boomerang return leg and cued the client catch")
	var hit := await _wait_until(func(): return is_instance_valid(enemy) and _hp(enemy) < ehp0 - 0.5, 3.0)
	_ok(hit, "(3) host applied boomerang damage to the target (hp %.0f -> %.0f)" % [ehp0, _hp(enemy)])
	await _wait(0.8)
	if hrig.is_connected(&"fire_rejected", on_rej):
		hrig.disconnect(&"fire_rejected", on_rej)
	if hrig.is_connected(&"host_fired", on_fired):
		hrig.disconnect(&"host_fired", on_fired)
	_log("(3) host fire events after throw (cue @%dms): %s" % [cue_ms, str(host_ev)])
	var e: Dictionary = hrig.call(&"get_slot_entry", &"melee")
	var st: Dictionary = e.get("state", {}) if e.get("state", {}) is Dictionary else {}
	var cr: Variant = _client_reports.get("catch_sent", null)
	_ok(int(st.get("perfect_streak", 0)) >= 1 or bool(st.get("last_perfect", false)), "(3) host validated the client's catch as PERFECT (streak=%s last_perfect=%s client_sent=%s)" % [str(st.get("perfect_streak", 0)), str(st.get("last_perfect", false)), str(cr)])
	_ok(not bool(st.get("in_flight", true)) or _owned(BOOM_SCRIPT, _cid, false).size() > 0, "(3) host boomerang state consistent after catch (in_flight=%s)" % str(st.get("in_flight", null)))
	# Clean any re-throw so the hack's LOS isn't affected.
	await _wait(2.5)


func _host_item_hack(cp: Node3D, enemy: Node3D) -> void:
	if not is_instance_valid(enemy):
		_ok(false, "(4) target alive for the hack")
		return
	var ehp0 := _hp(enemy)
	_hack_events.clear()
	var hdeck: Node = _deck_of(cp)
	_log("(4) host copy of client deck: hacking_enabled=%s" % str(hdeck.get("hacking_enabled") if hdeck != null else null))
	_send("hack", {})
	var sent: Variant = await _await_report("hack_sent", 8.0)
	_ok(bool(sent), "(4) client execute_quickhack(%s, enemy) returned true (request sent)" % HACK_ID)
	var landed := await _wait_until(func():
		for ev in _hack_events:
			if str(ev[0]) == _enemy_path:
				return true
		return false, 5.0)
	_ok(landed, "(4) host EventBus.hack_executed on the host's enemy (%d events: %s)" % [_hack_events.size(), str(_hack_events)])
	var dmg := await _wait_until(func(): return is_instance_valid(enemy) and _hp(enemy) < ehp0 - 0.5, 3.0)
	_ok(dmg, "(4) short-circuit EMP damage landed on the host enemy (hp %.0f -> %.0f)" % [ehp0, _hp(enemy)])
	var cfx: Variant = await _await_report("hack_fx", 6.0)
	_ok(bool(cfx), "(4) client received the host's quickhack fx (hack_executed on client)")


# ------------------------------------------------------------------ CLIENT
func _client_flow() -> void:
	var me: Node3D = _player_by_peer(multiplayer.get_unique_id())
	var rig: Node = _rig_of(me)
	var deck: Node = _deck_of(me)
	if not _ok(me != null and rig != null, "client has its local player + rig"):
		return
	while true:
		var c: Array = await _await_cmd(60.0)
		if c.is_empty():
			_ok(false, "client timed out waiting for host commands")
			break
		var cmd: String = c[0]
		var data: Dictionary = c[1]
		match cmd:
			"abort", "done":
				break
			"setup":
				_enemy_path = str(data.get("enemy", ""))
				var has_e := await _wait_until(func(): return _enemy() != null, 8.0)
				var has_lo := await _wait_until(func():
					var a: Dictionary = rig.call(&"get_slot_entry", &"gadget1")
					var b: Dictionary = rig.call(&"get_slot_entry", &"gadget2")
					var m: Dictionary = rig.call(&"get_slot_entry", &"melee")
					return str(a.get("id", "")) == "detour_wall" and str(b.get("id", "")) == "pete_bot_drone" and str(m.get("id", "")) == "unfinished_p_boomerang", 8.0)
				_ok(has_e, "client sees the host's target enemy replica at %s" % _enemy_path)
				_ok(has_lo, "client loadout synced from host give_weapon (gadget1/gadget2/melee)")
				_report("ready", {"ok": has_e and has_lo, "enemy": has_e, "loadout": has_lo})
			"fire":
				var slot := StringName(str(data.get("slot", "")))
				var tag := str(data.get("tag", ""))
				var path := DRONE_SCRIPT if tag == "drone" else WALL_SCRIPT if tag == "wall" else BOOM_SCRIPT
				var before := _owned(path, multiplayer.get_unique_id(), true).size() + _owned(path, 1, true).size()
				if bool(data.get("aim", false)) and _enemy() != null:
					var o: Vector3 = me.call(&"get_aim_origin") if me.has_method(&"get_aim_origin") else me.global_position + Vector3.UP * 1.6
					var tp: Vector3 = _enemy().global_position + Vector3.UP * 0.9
					rig.set("aim_dir_override", (tp - o).normalized())
				var f: bool = bool(rig.call(&"_local_fire", slot, {}, false))
				_report("fired_" + tag, f)
				var seen := await _wait_until(func(): return _owned(path, -1, true).size() > 0 and _owned(path, -1, true).size() + 0 >= 1 and (_owned(path, multiplayer.get_unique_id(), true).size() + _owned(path, 1, true).size()) > before or _owned(path, -1, true).size() > before, 6.0)
				_ok(seen, "(%s) client sees replica of %s (%d replicas, %d local non-replica)" % [tag, path.get_file(), _owned(path, -1, true).size(), _owned(path, -1, false).size()])
				_report("seen_" + tag, seen)
				if tag != "boom":
					_watch_gone.call_deferred(tag, path)
			"watch_hp":
				var kind := str(data.get("kind", ""))
				var p2 := DRONE_SCRIPT if kind == "drone" else WALL_SCRIPT
				var got := await _wait_until(func():
					var r := _owned(p2, -1, true)
					return not r.is_empty() and float(r[r.size() - 1].call(&"get_hp_ratio")) < 0.95, 5.0)
				var rr := _owned(p2, -1, true)
				var ratio: float = float(rr[rr.size() - 1].call(&"get_hp_ratio")) if not rr.is_empty() else -1.0
				_ok(got, "(%s) client replica hp ratio tracked host damage (%.2f)" % [kind, ratio])
				_report("hp_" + kind, ratio)
			"catch":
				var ce: Dictionary = rig.call(&"get_slot_entry", &"melee")
				_log("(3) client entry before catch: cooldown=%s state=%s" % [str(ce.get("cooldown", null)), str(ce.get("state", {}))])
				var cf: bool = bool(rig.call(&"_local_fire", &"melee", {"catch": true}, false))
				_report("catch_sent", cf)
				_ok(cf, "(3) client catch request sent on host cue (_local_fire catch=%s)" % str(cf))
				rig.set("aim_dir_override", Vector3.ZERO)
			"hack":
				_hack_events.clear()
				var hs := false
				if deck != null and _enemy() != null:
					_log("(4) client deck hacking_enabled=%s ram=%s" % [str(deck.get("hacking_enabled")), str(deck.call(&"get_ram_state") if deck.has_method(&"get_ram_state") else null)])
					hs = bool(deck.call(&"execute_quickhack", HACK_ID, _enemy()))
				_ok(hs, "(4) client execute_quickhack -> request sent")
				_report("hack_sent", hs)
				var fx := await _wait_until(func(): return not _hack_events.is_empty(), 5.0)
				_ok(fx, "(4) client saw hack_executed from the host fx RPC (%s)" % str(_hack_events))
				_report("hack_fx", fx)
	_report("summary", {"passed": _passed, "failed": _failed})


func _watch_gone(tag: String, path: String) -> void:
	# Wait for the host to destroy it (cue arrives via watch_hp first), then for the replica to vanish.
	await _wait(1.0)
	var t0 := _now_ms()
	var had := not _owned(path, -1, true).is_empty()
	var gone := false
	while _now_ms() - t0 < 30000:
		var r := _owned(path, -1, true)
		var alive := 0
		for n in r:
			if not n.has_method(&"is_alive") or bool(n.call(&"is_alive")):
				alive += 1
		if had and alive == 0:
			gone = true
			break
		await get_tree().physics_frame
	_ok(gone, "(%s) client replica removed/dead after host destroyed it" % tag)
	_report("gone_" + tag, gone)
