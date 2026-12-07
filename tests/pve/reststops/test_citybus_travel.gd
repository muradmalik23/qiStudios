extends SceneTree
## CityBus fast travel (100 BB, open stops only, near origin, alive) + paid teammate respawn (750 BB) at
## captured stops + RestStopSystem.get_respawn_transform.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/reststops/test_citybus_travel.gd

const Mount := preload("res://gameplay/mounts/reststop_mount.gd")

const FAKE_PLAYER_SRC := """extends Node3D
var peer_id: int = 1
var display_name: String = "P"
var hp: float = 100.0
var max_hp: float = 100.0
var boiler_bucks: int = 0
var life_state: int = 0
var respawned: int = 0
func add_boiler_bucks(d: int) -> void:
	boiler_bucks += d
func is_alive() -> bool:
	return life_state == 0
func is_dead() -> bool:
	return life_state == 2
func is_local() -> bool:
	return peer_id == 1
func respawn_at(xf: Transform3D) -> void:
	global_transform = xf
	life_state = 0
	hp = max_hp
	respawned += 1
"""

var fails: int = 0
var _match_node: Node = null


func _initialize() -> void:
	_run.call_deferred()


func check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS: " + msg)
	else:
		fails += 1
		print("FAIL: " + msg)


func make_player(players_root: Node, peer: int, pos: Vector3) -> Node3D:
	var scr := GDScript.new()
	scr.source_code = FAKE_PLAYER_SRC
	scr.reload()
	var p := Node3D.new()
	p.set_script(scr)
	p.name = str(peer)
	p.set("peer_id", peer)
	p.add_to_group(&"player")
	players_root.add_child(p)
	p.global_position = pos
	return p


func _run() -> void:
	_match_node = root.get_node_or_null("Match")
	if _match_node != null:
		root.remove_child(_match_node)
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var players := Node3D.new()
	players.name = "Players"
	world.add_child(players)
	var p1: Node3D = make_player(players, 1, Vector3.ZERO)
	var p2: Node3D = make_player(players, 2, Vector3(9000, 0, 9000))
	var sys: Node = Mount.mount(world)
	if sys == null:
		check(false, "mount")
		_finish()
		return
	sys.process_mode = Node.PROCESS_MODE_DISABLED
	var bus: Node = sys.get_node_or_null("CityBus")
	check(bus != null and bus.has_method(&"host_travel"), "CityBus service present")
	check(int(bus.get("FARE")) == 100 if bus != null else false, "fare 100 BB")
	var ford: Node3D = sys.call(&"get_stop", "ford")
	var wiley: Node3D = sys.call(&"get_stop", "wiley")
	var hill: Node3D = sys.call(&"get_stop", "hillenbrand")
	p1.global_position = ford.global_position + Vector3(2, 0, 2)
	p1.set("boiler_bucks", 250)

	var r: Dictionary = bus.call(&"host_travel", 1, "ford", "wiley")
	check(not bool(r["ok"]) and str(r["reason"]) == "closed", "travel refused between occupied stops (%s)" % str(r["reason"]))
	ford.call(&"host_set_state", &"open")
	wiley.call(&"host_set_state", &"open")
	r = bus.call(&"host_travel", 1, "ford", "hillenbrand")
	check(str(r["reason"]) == "closed", "travel refused to an occupied destination")
	r = bus.call(&"host_travel", 1, "ford", "ford")
	check(str(r["reason"]) == "invalid", "same-stop route invalid")

	var arrived: Array = []
	bus.connect(&"travelled", func(peer: int, a: StringName, b: StringName) -> void: arrived.append([peer, str(a), str(b)]))
	r = bus.call(&"host_travel", 1, "ford", "wiley")
	check(bool(r["ok"]), "travel ford -> wiley ok (%s)" % str(r["text"]))
	check(int(p1.get("boiler_bucks")) == 150, "charged 100 BB (now %d)" % int(p1.get("boiler_bucks")))
	var dest: Transform3D = wiley.call(&"get_bus_transform")
	check(p1.global_position.distance_to(dest.origin) < 0.01, "teleported to wiley bus stop")
	check(p1.global_position.distance_to(wiley.global_position) < 40.0, "arrival within 40 m of wiley entrance")
	check(arrived.size() == 1 and arrived[0] == [1, "ford", "wiley"], "travelled(1, ford, wiley) signal")

	r = bus.call(&"host_travel", 1, "ford", "wiley")
	check(str(r["reason"]) == "too_far", "must stand near origin stop (%s)" % str(r["reason"]))
	p1.set("boiler_bucks", 50)
	r = bus.call(&"host_travel", 1, "wiley", "ford")
	check(str(r["reason"]) == "insufficient_funds" and int(p1.get("boiler_bucks")) == 50, "insufficient funds refused, nothing charged")
	p1.set("boiler_bucks", 500)
	p1.set("life_state", 2)
	r = bus.call(&"host_travel", 1, "wiley", "ford")
	check(str(r["reason"]) == "dead", "dead players can't ride")
	p1.set("life_state", 0)
	wiley.call(&"host_set_state", &"raided")
	r = bus.call(&"host_travel", 1, "wiley", "ford")
	check(bool(r["ok"]), "raided stops are still served (is_open)")
	wiley.call(&"host_set_state", &"open")

	# --- respawn ---
	check(sys.call(&"nearest_open_stop", ford.global_position) == ford, "nearest_open_stop")
	var rx: Transform3D = sys.call(&"get_respawn_transform", wiley.global_position + Vector3(5, 0, 0))
	check(rx.origin.distance_to(wiley.global_position) < 30.0, "get_respawn_transform picks nearest captured stop")
	var rx_fwd: Vector3 = -rx.basis.z
	check(rx_fwd.dot(wiley.global_transform.basis.z) > 0.9, "respawned players face outward from the entrance")
	p1.global_position = ford.global_position + Vector3(1, 0, 1)
	p1.set("boiler_bucks", 1000)
	r = sys.call(&"host_respawn_teammate", 1, 2, "ford")
	check(not bool(r["ok"]), "can't respawn a living teammate")
	p2.set("life_state", 2)
	r = sys.call(&"host_respawn_teammate", 1, 2, "hillenbrand")
	check(not bool(r["ok"]) and str(r["reason"]) == "closed", "respawn needs a captured stop")
	r = sys.call(&"host_respawn_teammate", 1, 2, "ford")
	check(bool(r["ok"]), "respawn dead teammate at ford (%s)" % str(r.get("text", "")))
	check(int(p1.get("boiler_bucks")) == 250, "payer charged 750 BB (now %d)" % int(p1.get("boiler_bucks")))
	check(int(p2.get("respawned")) == 1 and p2.global_position.distance_to(ford.global_position) < 30.0, "teammate respawned at ford")
	p2.set("life_state", 2)
	r = sys.call(&"host_respawn_teammate", 1, 2, "ford")
	check(str(r.get("reason", "")) == "insufficient_funds" and int(p1.get("boiler_bucks")) == 250, "respawn refused without 750 BB")
	_finish()


func _finish() -> void:
	var bis: PackedStringArray = OS.get_environment("RESTSTOPS_BISECT").split(",")
	if bis.has("waitframes"):
		for i: int in 10:
			await process_frame
	if _match_node != null:
		root.add_child(_match_node)   # re-attach the real autoload; engine frees it at exit
	var w: Node = root.get_node_or_null("World")
	if w != null and not bis.has("nofree"):
		w.free()
	print("RESULT: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)
