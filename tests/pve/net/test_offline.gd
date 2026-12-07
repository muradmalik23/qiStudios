extends SceneTree
## Net harness test: offline single-player path.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/net/test_offline.gd
## Asserts Net.start_offline → host/id 1/1 player, then Net.start_match loads NetTestWorld (cli
## match_scene override) and net_mount spawns <scene>/Players/1 and emits EventBus.local_player_ready.

const NET_SCRIPT := "res://autoload/Net.gd"
const TEST_WORLD := "res://net/NetTestWorld.tscn"
const SPAWN_TIMEOUT_S := 20.0

var _fails: int = 0
var _local_ready_node: Object = null
var _local_ready_fired: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, what: String) -> void:
	if cond:
		print("PASS: ", what)
	else:
		_fails += 1
		print("FAIL: ", what)


func _finish() -> void:
	if _fails == 0:
		print("PASS: test_offline (all checks)")
	else:
		print("FAIL: test_offline (%d failed)" % _fails)
	quit(0 if _fails == 0 else 1)


func _on_local_player_ready(node: Variant = null) -> void:
	_local_ready_fired = true
	_local_ready_node = node


func _run() -> void:
	# Let autoloads finish _ready.
	await process_frame
	await process_frame
	var net: Node = root.get_node_or_null("Net")
	if net == null:
		if not ResourceLoader.exists(NET_SCRIPT):
			_check(false, "Net.gd exists")
			_finish()
			return
		var scr: Script = load(NET_SCRIPT) as Script
		net = scr.new() as Node
		net.name = "Net"
		root.add_child(net)
		await process_frame
		print("INFO: Net was not an autoload; instantiated it")
	for m: String in ["start_offline", "start_match", "is_host", "local_peer_id"]:
		if not net.has_method(m):
			_check(false, "Net has method %s (Net.gd still a stub?)" % m)
	if _fails > 0:
		_finish()
		return

	net.call("start_offline", "Solo")
	await process_frame
	_check(bool(net.call("is_host")), "is_host() offline")
	_check(int(net.call("local_peer_id")) == 1, "local_peer_id() == 1 (got %s)" % str(net.call("local_peer_id")))
	var players: Variant = net.get("players")
	var pcount: int = (players as Dictionary).size() if players is Dictionary else -1
	_check(pcount == 1, "players.size() == 1 (got %d)" % pcount)

	# Lobby API (frontend_to_net_lobby_options_ping.md) + loadout sanitize (weapons_to_net_loadout_sanitize.md).
	if net.has_method("set_match_option"):
		net.call("set_match_option", &"difficulty", &"hard")
		net.call("set_match_option", &"difficulty", &"godmode")
		net.call("set_match_option", &"mode", &"bogus")
		var mo: Dictionary = net.call("get_match_options")
		_check(str(mo.get("difficulty")) == "hard", "set_match_option difficulty=hard, invalid ignored (got %s)" % str(mo))
		_check(str(mo.get("mode")) == "short", "invalid mode ignored (got %s)" % str(mo.get("mode")))
	else:
		_check(false, "Net.set_match_option exists")
	_check(net.has_method("can_start_reason") and str(net.call("can_start_reason")) == "", "can_start_reason() == '' solo")
	_check(net.has_method("get_ping") and int(net.call("get_ping", 1)) == 0, "get_ping(self) == 0")
	net.call("set_loadout", {"primary": {"id": "grad_railgun", "tier": 9, "mods": [], "ammo": 99999}, "bogus_slot": {"id": "x"}})
	var lo: Variant = (net.get("players") as Dictionary)[1].get("loadout", {})
	var lo_s: String = str(lo)
	_check(not lo_s.contains("grad_railgun") and not lo_s.contains("bogus_slot") and not lo_s.contains("99999"), "loadout sanitized (got %s)" % lo_s)

	var bus: Node = root.get_node_or_null("EventBus")
	var bus_has_signal: bool = bus != null and bus.has_signal("local_player_ready")
	if bus_has_signal:
		bus.connect("local_player_ready", _on_local_player_ready)
	else:
		print("WARN: /root/EventBus.local_player_ready signal missing; that check is skipped")

	var cli: Variant = net.get("cli")
	if cli is Dictionary:
		(cli as Dictionary)["match_scene"] = TEST_WORLD
	else:
		_check(false, "Net.cli is a Dictionary")
		_finish()
		return
	var err: Variant = net.callv("start_match", ["short", true])
	_check(err == null or int(err) == OK, "start_match returned OK (got %s)" % str(err))

	var t0: int = Time.get_ticks_msec()
	var player: Node = null
	while float(Time.get_ticks_msec() - t0) / 1000.0 < SPAWN_TIMEOUT_S:
		await process_frame
		var cs: Node = current_scene
		if cs != null and player == null:
			player = cs.get_node_or_null("Players/1")
		if player != null and (_local_ready_fired or not bus_has_signal):
			break
	var cs_name: String = str(current_scene.name) if current_scene != null else "<null>"
	_check(current_scene != null and cs_name == "NetTestWorld", "current scene is NetTestWorld (got %s)" % cs_name)
	_check(player != null, "<current_scene>/Players/1 spawned within %ds" % int(SPAWN_TIMEOUT_S))
	if player != null:
		_check(player.is_in_group("player"), "Players/1 is in group 'player'")
	if bus_has_signal:
		_check(_local_ready_fired, "EventBus.local_player_ready emitted")
		_check(_local_ready_fired and _local_ready_node == player, "local_player_ready node == Players/1")
	_check(bool(net.get("in_match")), "Net.in_match true")
	var mc: Variant = net.get("match_config")
	_check(mc is Dictionary and str((mc as Dictionary).get("difficulty", "")) == "hard", "match_config.difficulty == hard (got %s)" % str(mc))
	print("INFO: elapsed %.2fs" % (float(Time.get_ticks_msec() - t0) / 1000.0))
	_finish()
