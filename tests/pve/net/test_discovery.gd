extends SceneTree
## LanDiscovery test (Net team). Run:
## .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/net/test_discovery.gd
## Exit 0 = pass, 1 = fail. Prints PASS:/FAIL: lines.

const DISC_PATH := "res://autoload/LanDiscovery.gd"
const HARD_TIMEOUT_SEC := 40.0

var _fails: int = 0
var _passes: int = 0
var _a: Node = null
var _b: Node = null
var _c: Node = null
var _a_changes: int = 0
var _a_spurious: int = 0
var _a_last_sig: String = ""
var _squad: String = "TestSquad%d" % OS.get_process_id()
var _oldname: String = "OldVersion%d" % OS.get_process_id()
var _bport: int = 30000 + OS.get_process_id() % 20000
var _c_failed_reason: String = ""


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _wait(sec: float) -> void:
	var end := Time.get_ticks_msec() + int(sec * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame


func _find(node: Node, name_: String) -> Array:
	var out: Array = []
	for s in node.call("get_servers"):
		if str(s.get("name", "")) == name_:
			out.append(s)
	return out


func _wait_until(cond: Callable, timeout_sec: float) -> bool:
	var end := Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await process_frame
	return bool(cond.call())


func _run() -> void:
	var watchdog := create_timer(HARD_TIMEOUT_SEC, true)
	watchdog.timeout.connect(func() -> void:
		print("FAIL: hard timeout")
		quit(1))

	var scr: GDScript = load(DISC_PATH)
	_check(scr != null, "LanDiscovery.gd loads")
	if scr == null:
		quit(1)
		return
	if root.get_node_or_null("/root/LanDiscovery") != null:
		var existing: Node = root.get_node("/root/LanDiscovery")
		if existing.has_method("stop_listening"):
			existing.call("stop_listening")
		if existing.has_method("stop_beacon"):
			existing.call("stop_beacon")
		print("NOTE: /root/LanDiscovery autoload present; stopped it for the test")

	_a = scr.new()
	_a.name = "DiscA"
	root.add_child(_a)
	_b = scr.new()
	_b.name = "DiscB"
	root.add_child(_b)
	_c = scr.new()
	_c.name = "DiscC"
	root.add_child(_c)
	_a.connect("servers_changed", _on_a_changed)
	_c.connect("listen_failed", func(r: String) -> void: _c_failed_reason = r)

	# --- listener bind + second-instance failure
	var ok_a: bool = _a.call("start_listening")
	_check(ok_a, "A.start_listening() binds UDP %d" % 24566)
	_check(bool(_a.call("is_listening")), "A.is_listening()")
	if not ok_a:
		print("NOTE: A listen_error=", _a.get("listen_error"))
		_finish()
		return
	var ok_c: bool = _c.call("start_listening")
	_check(not ok_c, "C.start_listening() returns false while port is taken")
	_check(not bool(_c.call("is_listening")), "C.is_listening() false after failure")
	_check(str(_c.get("listen_error")) != "", "C.listen_error set: " + str(_c.get("listen_error")))
	_check(_c_failed_reason != "", "C emitted listen_failed")

	# --- beacon B discovered by A via 127.0.0.1
	_b.set("beacon_port_override", _bport)
	_b.call("start_beacon", _squad)
	_check(bool(_b.call("is_beaconing")), "B.is_beaconing()")
	var t0 := Time.get_ticks_msec()
	var found: bool = await _wait_until(func() -> bool: return _find(_a, _squad).size() > 0, 3.0)
	_check(found, "A lists B's server within 3 s (took %d ms)" % (Time.get_ticks_msec() - t0))
	if found:
		await _wait(1.2)  # let broadcast-route copies arrive too, to test dedupe
		var list := _find(_a, _squad)
		_check(list.size() == 1, "B listed exactly once despite multiple routes (n=%d)" % list.size())
		var s: Dictionary = list[0]
		print("NOTE: entry=", s)
		_check(s.get("ip") == "127.0.0.1", "join ip is 127.0.0.1 (same PC)")
		_check(int(s.get("port", 0)) == _bport, "port == advertised override %d" % _bport)
		_check(int(s.get("version", 0)) == 1 and bool(s.get("compatible", false)), "version 1 & compatible")
		_check(s.get("state") == "lobby", "state == lobby")
		_check(int(s.get("players", 0)) >= 1 and int(s.get("max", 0)) >= int(s.get("players", 0)), "players/max sane")
		_check(str(s.get("host", "")) != "", "host name non-empty")
		_check(s.has("mode") and s.has("last_seen_ms"), "mode + last_seen_ms present")
		_check((_a.get("servers") as Dictionary).has("127.0.0.1:%d" % _bport), "servers keyed by ip:port")

		# --- no spurious servers_changed while nothing changes
		var before := _a_changes
		var spur0 := _a_spurious
		await _wait(1.6)
		_check(_a_spurious == spur0, "no servers_changed without a visible change (%d spurious, %d total)" % [_a_spurious - spur0, _a_changes - before])

		# --- state change propagates
		_b.call("set_beacon_state", "in_game")
		var st: bool = await _wait_until(func() -> bool:
			var l := _find(_a, _squad)
			return l.size() == 1 and l[0].get("state") == "in_game", 2.0)
		_check(st, "state in_game propagates")
		_check(_a_changes > before, "servers_changed emitted on state change")

	# --- garbage packets ignored; incompatible version kept with compatible=false
	var raw := PacketPeerUDP.new()
	raw.bind(0)
	raw.set_dest_address("127.0.0.1", 24566)
	raw.put_packet("hello robots".to_utf8_buffer())
	raw.put_packet(PackedByteArray([0, 255, 1, 2, 3, 250]))
	raw.put_packet("[1,2,3]".to_utf8_buffer())
	raw.put_packet(JSON.stringify({"g": "OTHERGAME", "v": 1, "name": "Garbage1", "port": 24001}).to_utf8_buffer())
	raw.put_packet(JSON.stringify({"g": "BOILERDOWN", "name": "Garbage2", "port": 24002}).to_utf8_buffer())
	raw.put_packet(JSON.stringify({"g": "BOILERDOWN", "v": 1, "name": "Garbage3", "port": 99999}).to_utf8_buffer())
	var big := {"g": "BOILERDOWN", "v": 1, "name": "Garbage4", "port": 24004, "pad": "x".repeat(1500)}
	raw.put_packet(JSON.stringify(big).to_utf8_buffer())
	raw.put_packet(JSON.stringify({"g": "BOILERDOWN", "v": 99, "id": "oldver%d" % OS.get_process_id(), "name": _oldname, "host": "Zed", "n": 2, "max": 5, "port": 24999, "state": "lobby", "mode": "full"}).to_utf8_buffer())
	await _wait(0.5)
	var garbage := 0
	for i in range(1, 5):
		garbage += _find(_a, "Garbage%d" % i).size()
	_check(garbage == 0, "garbage / foreign / oversize / bad-port packets ignored")
	var old := _find(_a, _oldname)
	_check(old.size() == 1 and not bool(old[0].get("compatible", true)) and int(old[0].get("version", 0)) == 99,
		"incompatible version listed with compatible=false")
	_check(bool(_a.call("is_listening")), "A still listening after garbage")
	raw.close()

	# --- beacon advertises Net's actual game port (--port override via Net.cli)
	var net := root.get_node_or_null("/root/Net")
	if net != null and net.get("cli") is Dictionary:
		var cli: Dictionary = net.get("cli")
		var had := cli.has("port")
		var prev: Variant = cli.get("port")
		cli["port"] = "24611"  # CLI values are Strings (Net._game_port parses them)
		var adv := int((_c.call("get_beacon_info") as Dictionary).get("port", 0))
		_check(adv == 24611, "beacon advertises Net cli port override (got %d)" % adv)
		if had:
			cli["port"] = prev
		else:
			cli.erase("port")
	else:
		print("NOTE: /root/Net absent or has no cli; port-override check skipped")
	_check(int((_c.call("get_beacon_info") as Dictionary).get("port", 0)) == 24565, "beacon advertises 24565 by default")

	# --- pruning after stop_beacon
	_b.call("stop_beacon")
	_check(not bool(_b.call("is_beaconing")), "B.is_beaconing() false after stop")
	var stale: float = float(scr.get_script_constant_map().get("STALE_SEC", 3.5))
	await _wait(stale * 0.5)
	_check(_find(_a, _squad).size() == 1, "entry still present at STALE_SEC/2")
	var gone: bool = await _wait_until(func() -> bool: return _find(_a, _squad).size() == 0, stale + 1.0)
	_check(gone, "entry pruned after STALE_SEC once beacon stops")
	_check(_find(_a, _oldname).size() == 0, "incompatible entry pruned too")

	# --- release / rebind; clear_servers
	_a.call("stop_listening")
	_check(not bool(_a.call("is_listening")), "A.stop_listening()")
	var ok_c2: bool = _c.call("start_listening")
	_check(ok_c2, "C can bind after A releases the port")
	_c.call("stop_listening")
	_a.call("clear_servers")
	_check((_a.call("get_servers") as Array).is_empty(), "clear_servers empties list")
	_finish()


func _on_a_changed() -> void:
	_a_changes += 1
	var parts: Array = []
	for s in _a.call("get_servers"):
		var d: Dictionary = (s as Dictionary).duplicate()
		d.erase("last_seen_ms")
		parts.append(str(d))
	var sig := "|".join(parts)
	if sig == _a_last_sig:
		_a_spurious += 1
	_a_last_sig = sig


func _finish() -> void:
	for n in [_a, _b, _c]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
