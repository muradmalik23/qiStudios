extends Node
## 2-instance (host + client) Combat & Life network test driver.
## NOT a SceneTree test (no "test_" prefix): it is a child of NetCombatTestWorld.tscn, which is loaded
## on BOTH peers through Net's `--match_scene=` override. Launch with tests/pve/combat/run_net.ps1.
##
## Timeline (host drives, client observes; no custom RPCs, only the real player sync paths):
##   A  both: wait for 2 player nodes (host "1" + client id)              -> client PASS a
##   B  client: own $Input.debug_set(move fwd) ~2.5 s                       -> host PASS b (pos moved on host)
##   C  host: apply_damage on client player until DOWNED                    -> client PASS c (life_state==1 via sync)
##   D  host: teleports own player next to it, holds Interact (debug_set_buttons) -> real revive scan
##                                                                          -> client PASS d (ALIVE, hp ~35% max)
##   E  host: downs client again + downs itself                             -> client PASS e (EventBus.squad_wiped)
## Each peer prints PASS:/FAIL:/INFO: lines and "RESULT: role=<r> passed=<n> failed=<n>", then quits 0/1.

const ALIVE := 0
const DOWNED := 1
const DEAD := 2
const BTN_INTERACT := 8
const HARD_TIMEOUT_SEC := 100.0

var _role: String = "?"
var _passes: int = 0
var _fails: int = 0
var _done: bool = false
var _start_ms: int = 0
var _wiped_count: int = 0
var _wiped_state_agreed: bool = false
var _wiped_state_snapshot: String = ""
var _downed_sig: Array = []
var _revived_sig: Array = []


func _ready() -> void:
	_start_ms = Time.get_ticks_msec()
	_role = "host" if multiplayer.is_server() else "client"
	print("INFO: net_combat_driver ready role=%s id=%d peer=%s" % [_role, multiplayer.get_unique_id(), multiplayer.multiplayer_peer.get_class()])
	var bus: Node = get_node_or_null(^"/root/EventBus")
	if bus != null:
		if bus.has_signal(&"squad_wiped"):
			bus.connect(&"squad_wiped", func() -> void:
				_wiped_count += 1
				if _wiped_count == 1:
					_wiped_state_agreed = true
					var parts: Array = []
					for p: Node in _players():
						parts.append(_desc(p))
						if int(p.get(&"life_state")) == ALIVE:
							_wiped_state_agreed = false
					_wiped_state_snapshot = " | ".join(parts)
				print("INFO: [%s] EventBus.squad_wiped received (#%d) t=%.2f" % [_role, _wiped_count, _t()]))
		if bus.has_signal(&"player_downed"):
			bus.connect(&"player_downed", func(pid: int) -> void: _downed_sig.append(pid))
		if bus.has_signal(&"player_revived"):
			bus.connect(&"player_revived", func(pid: int, by: int) -> void: _revived_sig.append([pid, by]))
	else:
		print("INFO: [%s] no /root/EventBus" % _role)
	if multiplayer.multiplayer_peer is OfflineMultiplayerPeer:
		_check(false, "multiplayer peer is Offline: this driver needs a real host+client session (use run_net.ps1)")
		_finish()
		return
	if _role == "host":
		_run_host.call_deferred()
	else:
		_run_client.call_deferred()


func _process(_d: float) -> void:
	if not _done and _t() > HARD_TIMEOUT_SEC:
		_check(false, "hard timeout %.0f s (scenario hung)" % HARD_TIMEOUT_SEC)
		_finish()


# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------

func _t() -> float:
	return float(Time.get_ticks_msec() - _start_ms) / 1000.0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: [%s] %s" % [_role, label])
	else:
		_fails += 1
		print("FAIL: [%s] %s" % [_role, label])


func _finish() -> void:
	if _done:
		return
	_done = true
	print("RESULT: role=%s passed=%d failed=%d" % [_role, _passes, _fails])
	get_tree().quit(0 if _fails == 0 else 1)


func _players() -> Array:
	var out: Array = []
	for n: Node in get_tree().get_nodes_in_group(&"player"):
		if is_instance_valid(n) and not n.is_queued_for_deletion() and "life_state" in n:
			out.append(n)
	return out


func _player(pid: int) -> Node3D:
	for p: Node in _players():
		if int(p.get(&"peer_id")) == pid or String(p.name) == str(pid):
			return p as Node3D
	return null


func _other_id() -> int:
	for p: Node in _players():
		var pid: int = int(p.get(&"peer_id"))
		if pid != 1:
			return pid
	return 0


## Await until cond.call() is true or timeout. Returns true on success.
func _wait_until(cond: Callable, timeout_sec: float) -> bool:
	var end_t: float = _t() + timeout_sec
	while _t() < end_t:
		if _done:
			return false
		if bool(cond.call()):
			return true
		await get_tree().process_frame
	return bool(cond.call())


func _sleep(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _desc(p: Node) -> String:
	if p == null or not is_instance_valid(p):
		return "<null>"
	return "id=%s life=%s hp=%.1f sh=%.1f pos=%s rp=%.2f reviving=%s" % [
		str(p.get(&"peer_id")), str(p.get(&"life_state")), float(p.get(&"hp")), float(p.get(&"shield")),
		str((p as Node3D).global_position), float(p.get(&"revive_progress")), str(p.get(&"reviving_peer"))]


## Host: damage `p` in chunks until DOWNED (or give up). Returns true when DOWNED.
func _host_damage_until_downed(p: Node, label: String) -> bool:
	for i in 40:
		if not is_instance_valid(p):
			return false
		if int(p.get(&"life_state")) == DOWNED:
			return true
		if int(p.get(&"life_state")) == DEAD:
			print("INFO: [host] %s went DEAD instead of DOWNED: %s" % [label, _desc(p)])
			return false
		var dealt: float = float(p.call(&"apply_damage", 40.0, &"kinetic", null, Vector3.ZERO))
		if dealt <= 0.0:
			# Invulnerable window (revive/respawn): wait it out.
			await _sleep(0.25)
		else:
			await get_tree().physics_frame
	return is_instance_valid(p) and int(p.get(&"life_state")) == DOWNED


# ---------------------------------------------------------------------------
# HOST
# ---------------------------------------------------------------------------

func _run_host() -> void:
	var ok: bool = await _wait_until(func() -> bool: return _players().size() >= 2 and _player(1) != null and _other_id() != 0, 30.0)
	_check(ok, "host sees 2 players (got %d)" % _players().size())
	if not ok:
		_finish()
		return
	var cid: int = _other_id()
	var me: Node3D = _player(1)
	var cp: Node3D = _player(cid)
	print("INFO: [host] client id=%d  me: %s  client: %s" % [cid, _desc(me), _desc(cp)])
	_check(cp.get_node_or_null(^"Input") != null and cp.get_node(^"Input").get_multiplayer_authority() == cid,
		"host: client player's Input authority == client peer (%s)" % [str(cp.get_node(^"Input").get_multiplayer_authority()) if cp.get_node_or_null(^"Input") else "no Input"])
	_check(cp.get_multiplayer_authority() == 1, "host: client player root authority == 1")

	# ---- B: client-driven movement is simulated on the host ----
	await _sleep(0.5)
	var p0: Vector3 = cp.global_position
	var moved: bool = await _wait_until(func() -> bool:
		var d := cp.global_position - p0
		d.y = 0.0
		return d.length() > 1.0, 12.0)
	var d_xz := cp.global_position - p0
	d_xz.y = 0.0
	_check(moved, "b: client input moved the client's player ON THE HOST (%.2f m, from %s to %s, input seq=%s move=%s)" % [
		d_xz.length(), str(p0), str(cp.global_position), str(cp.get_node(^"Input").get(&"seq")), str(cp.get_node(^"Input").get(&"move"))])
	# Let the client release its input and settle.
	await _wait_until(func() -> bool: return (cp.get_node(^"Input").get(&"move") as Vector2).length() < 0.01, 8.0)
	await _sleep(0.6)

	# ---- F: host knockback on the client player ----
	await _sleep(0.8)  # client records its rest position meanwhile
	var kb0: Vector3 = cp.global_position
	if cp.has_method(&"apply_knockback"):
		cp.call(&"apply_knockback", Vector3(0.0, 0.0, 8.0))
		print("INFO: [host] f: apply_knockback(0,0,8) on client player at t=%.2f pos=%s" % [_t(), str(kb0)])
	else:
		print("INFO: [host] f: client player has no apply_knockback()")
	var kb_max: Array = [0.0]
	await _wait_until(func() -> bool:
		kb_max[0] = maxf(float(kb_max[0]), cp.global_position.z - kb0.z)
		return false, 2.0)
	var kb_final: float = cp.global_position.z - kb0.z
	_check(kb_final > 0.3, "f(host): knockback displaced client player on host (+z final %.2f m, peak %.2f m)" % [kb_final, float(kb_max[0])])
	await _sleep(1.0)  # client finishes its 2 s observation window

	# ---- C: host damage downs the client player ----
	var downed: bool = await _host_damage_until_downed(cp, "client")
	_check(downed, "c(host): client player DOWNED on host: %s" % _desc(cp))
	await _sleep(1.5)  # give the client time to observe DOWNED before we revive

	# ---- D: host player revives client player by holding Interact next to it ----
	var near := Transform3D(Basis.IDENTITY, cp.global_position + Vector3(1.2, 0.2, 0.0))
	me.call(&"respawn_at", near)
	await get_tree().physics_frame
	await get_tree().physics_frame
	print("INFO: [host] moved host player next to client: dist=%.2f me: %s" % [me.global_position.distance_to(cp.global_position), _desc(me)])
	var my_input: Node = me.get_node_or_null(^"Input")
	var revive_t0: float = _t()
	var revived: bool = false
	if my_input != null and my_input.has_method(&"debug_set_buttons"):
		my_input.call(&"debug_set_buttons", true)
		var saw_reviving: bool = await _wait_until(func() -> bool: return int(me.get(&"reviving_peer")) == cid, 3.0)
		_check(saw_reviving, "d(host): host player.reviving_peer == client id while holding Interact (got %s)" % str(me.get(&"reviving_peer")))
		revived = await _wait_until(func() -> bool: return int(cp.get(&"life_state")) == ALIVE, 9.0)
		my_input.call(&"debug_set_buttons", false)
	var took: float = _t() - revive_t0
	if not revived:
		print("INFO: [host] hold-to-revive did not complete in time (%s); falling back to revive(1)" % _desc(cp))
		cp.call(&"revive", 1)
		await get_tree().physics_frame
	_check(revived, "d(host): hold-Interact revive completed in %.2f s (expected ~4.0): %s" % [took, _desc(cp)])
	_check(revived and took > 3.0 and took < 6.0, "d(host): revive duration plausible (%.2f s)" % took)
	await _sleep(2.6)  # revive invulnerability is 2 s

	# ---- E: both downed -> squad_wiped ----
	var c_down2: bool = await _host_damage_until_downed(cp, "client(2nd)")
	_check(c_down2, "e(host): client downed again: %s" % _desc(cp))
	await _sleep(0.3)
	_check(_wiped_count == 0, "e(host): no squad_wiped while host still ALIVE (count=%d)" % _wiped_count)
	var h_down: bool = await _host_damage_until_downed(me, "host")
	_check(h_down, "e(host): host player downed: %s" % _desc(me))
	var wiped: bool = await _wait_until(func() -> bool: return _wiped_count >= 1, 3.0)
	_check(wiped, "e(host): EventBus.squad_wiped emitted on host (count=%d)" % _wiped_count)
	await _sleep(1.0)
	_check(_wiped_count == 1, "e(host): squad_wiped emitted exactly once (count=%d)" % _wiped_count)
	print("INFO: [host] EventBus player_downed=%s player_revived=%s" % [str(_downed_sig), str(_revived_sig)])
	# Keep the session alive long enough for the client to observe & finish.
	await _sleep(4.0)
	_finish()


# ---------------------------------------------------------------------------
# CLIENT
# ---------------------------------------------------------------------------

func _run_client() -> void:
	var my_id: int = multiplayer.get_unique_id()
	var ok: bool = await _wait_until(func() -> bool: return _player(1) != null and _player(my_id) != null, 30.0)
	_check(_player(1) != null, "a: client sees the host player (Players/1)")
	_check(_player(my_id) != null, "a: client sees its own player (id=%d)" % my_id)
	if not ok:
		_finish()
		return
	var me: Node3D = _player(my_id)
	var host_p: Node3D = _player(1)
	_check(bool(me.call(&"is_local")), "a: own player is_local() on client")
	_check(not bool(host_p.call(&"is_local")), "a: host player is NOT local on client")
	var input: Node = me.get_node_or_null(^"Input")
	_check(input != null and input.is_multiplayer_authority(), "a: client is authority of its own Input")
	print("INFO: [client] me: %s  host: %s" % [_desc(me), _desc(host_p)])

	# ---- B: drive own input forward ----
	await _sleep(0.3)
	var p0: Vector3 = me.global_position
	if input != null and input.has_method(&"debug_set"):
		input.call(&"debug_set", Vector2(0.0, -1.0), 0, 0.0)
	await _sleep(2.5)
	if input != null:
		if input.has_method(&"debug_clear"):
			input.call(&"debug_clear")
		else:
			input.call(&"debug_set", Vector2.ZERO, 0, 0.0)
	await _sleep(0.5)
	var dxz := me.global_position - p0
	dxz.y = 0.0
	print("INFO: [client] own player moved %.2f m locally (pred+reconcile): %s -> %s" % [dxz.length(), str(p0), str(me.global_position)])
	_check(dxz.length() > 1.0, "b(client): own player moved on client after host-ack (%.2f m)" % dxz.length())

	# ---- F: observe host knockback on own (predicted) player: displacement, no snap-back > 1 m ----
	var rest: Vector3 = me.global_position
	var started: bool = await _wait_until(func() -> bool: return me.global_position.z - rest.z > 0.15, 10.0)
	var kb_peak: float = 0.0
	var kb_max_jump: float = 0.0
	var kb_back_jump: float = 0.0
	var prev: Vector3 = me.global_position
	if started:
		var end_t: float = _t() + 2.0
		while _t() < end_t:
			await get_tree().physics_frame
			var cur: Vector3 = me.global_position
			kb_peak = maxf(kb_peak, cur.z - rest.z)
			kb_max_jump = maxf(kb_max_jump, cur.distance_to(prev))
			kb_back_jump = maxf(kb_back_jump, prev.z - cur.z)
			prev = cur
	var kb_final: float = me.global_position.z - rest.z
	var snap_back: float = kb_peak - kb_final
	print("INFO: [client] f: knockback rest=%s final=%s peak=+%.2f final=+%.2f snap_back=%.2f max_frame_jump=%.2f max_back_step=%.2f net_pos=%s" % [
		str(rest), str(me.global_position), kb_peak, kb_final, snap_back, kb_max_jump, kb_back_jump, str(me.get(&"net_pos"))])
	_check(started and kb_final > 0.3, "f: client sees own player displaced by host knockback (+z %.2f m, peak %.2f m)" % [kb_final, kb_peak])
	_check(started and snap_back <= 1.0 and kb_back_jump <= 1.0, "f: no snap-back > 1 m on client (peak-final %.2f m, worst backward step %.2f m)" % [snap_back, kb_back_jump])
	var npos: Variant = me.get(&"net_pos")
	if npos is Vector3:
		_check(me.global_position.distance_to(npos as Vector3) < 0.5, "f: client predicted pos agrees with host net_pos after knockback (err %.2f m)" % me.global_position.distance_to(npos as Vector3))

	# ---- C: observe DOWNED via sync ----
	var downed: bool = await _wait_until(func() -> bool: return int(me.get(&"life_state")) == DOWNED, 20.0)
	_check(downed, "c: client observes own life_state == DOWNED via sync (%s)" % _desc(me))
	_check(downed and float(me.get(&"hp")) <= 0.01, "c: client observes hp == 0 when downed (hp=%.2f)" % float(me.get(&"hp")))
	_check(downed and float(me.get(&"bleed_left")) > 20.0, "c: client sees bleed-out timer synced (bleed_left=%.1f)" % float(me.get(&"bleed_left")))

	# ---- D: observe revive ----
	var saw_progress: Array = [0.0]
	var saw_host_reviving: Array = [false]
	var revived: bool = await _wait_until(func() -> bool:
		saw_progress[0] = maxf(float(saw_progress[0]), float(me.get(&"revive_progress")))
		if int(host_p.get(&"reviving_peer")) == my_id:
			saw_host_reviving[0] = true
		return int(me.get(&"life_state")) == ALIVE, 20.0)
	await _sleep(0.2)  # hp and life_state may arrive in consecutive sync packets
	var hp: float = float(me.get(&"hp"))
	var max_hp: float = float(me.get(&"max_hp"))
	_check(revived, "d: client observes own life_state == ALIVE after revive (%s)" % _desc(me))
	_check(revived and absf(hp - max_hp * 0.35) <= 1.0, "d: client observes hp ~35%% of max after revive (hp=%.2f max=%.1f)" % [hp, max_hp])
	_check(float(saw_progress[0]) > 0.2, "d: client observed revive_progress rising via sync (max seen %.2f)" % float(saw_progress[0]))
	_check(bool(saw_host_reviving[0]), "d: client observed host player's reviving_peer == own id")
	_check(int(me.get(&"last_reviver_peer")) == 1, "d: last_reviver_peer == 1 (got %s)" % str(me.get(&"last_reviver_peer")))

	# ---- E: squad_wiped ----
	var wiped: bool = await _wait_until(func() -> bool: return _wiped_count >= 1, 25.0)
	_check(wiped, "e: client receives EventBus.squad_wiped when both are downed (host: %s, me: %s)" % [_desc(host_p), _desc(me)])
	# The squad_wiped RPC is reliable and can overtake the 30 Hz StateSync, so at signal time the client
	# may still see the host ALIVE. Report that as WARN (see request to lead), and require agreement within 1 s.
	if not _wiped_state_agreed:
		print("WARN: [client] at squad_wiped signal time synced state still showed a living player: %s" % _wiped_state_snapshot)
	_check(_wiped_state_agreed, "e: synced state already shows nobody ALIVE when squad_wiped fires on client (%s)" % _wiped_state_snapshot)
	var agree: bool = await _wait_until(func() -> bool: return int(host_p.get(&"life_state")) != ALIVE and int(me.get(&"life_state")) != ALIVE, 1.0)
	_check(agree, "e: client sees both players not ALIVE within 1 s of squad_wiped (agreed at signal time: %s)" % str(_wiped_state_agreed))
	await _sleep(0.8)
	_check(_wiped_count == 1, "e: client got squad_wiped exactly once (count=%d)" % _wiped_count)
	print("INFO: [client] EventBus player_downed=%s player_revived=%s" % [str(_downed_sig), str(_revived_sig)])
	_finish()
