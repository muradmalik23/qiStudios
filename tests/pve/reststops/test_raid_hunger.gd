extends SceneTree
## Hunger raids: fill time scaling, fill only while open, raid at full hunger, max 2 concurrent,
## defended (player within 20 m at timer end) / lost (-> occupied + 3 s recapture), Match.raids_allowed gate,
## external host_end_raid, payouts only when no Match economy.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/reststops/test_raid_hunger.gd

const Mount := preload("res://gameplay/mounts/reststop_mount.gd")

const FAKE_PLAYER_SRC := """extends Node3D
var peer_id: int = 1
var display_name: String = "P"
var hp: float = 100.0
var max_hp: float = 100.0
var shield: float = 0.0
var max_shield: float = 100.0
var boiler_bucks: int = 0
var life_state: int = 0
func heal(a: float, overheal: float = 0.0) -> void:
	hp = minf(max_hp + overheal, hp + a)
func add_boiler_bucks(d: int) -> void:
	boiler_bucks += d
func is_alive() -> bool:
	return life_state == 0
func is_dead() -> bool:
	return life_state == 2
func is_local() -> bool:
	return peer_id == 1
"""

const FAKE_MATCH_SRC := """extends Node
var allow: bool = false
func raids_allowed() -> bool:
	return allow
"""

var fails: int = 0
var _match_node: Node = null
var _started: Array = []
var _ended: Array = []
var _payouts: Array = []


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
	var p1: Node3D = make_player(players, 1, Vector3(5000, 0, 5000))
	var sys: Node = Mount.mount(world)
	check(sys != null, "mount returned the system")
	if sys == null:
		_finish()
		return
	sys.process_mode = Node.PROCESS_MODE_DISABLED
	var hd: Node = sys.get_node_or_null("HungerDirector")
	check(hd != null, "HungerDirector exists")
	if hd == null:
		_finish()
		return
	sys.connect(&"raid_started", func(sid: StringName, pos: Vector3, budget: int) -> void:
		_started.append({"sid": str(sid), "pos": pos, "budget": budget}))
	sys.connect(&"raid_ended", func(sid: StringName, defended: bool) -> void:
		_ended.append([str(sid), defended]))
	sys.connect(&"team_payout", func(reason: StringName, amount: int) -> void:
		_payouts.append([str(reason), amount]))

	check(is_equal_approx(float(hd.call(&"fill_seconds", 1)), 240.0), "fill 240 s solo")
	check(is_equal_approx(float(hd.call(&"fill_seconds", 2)), 240.0), "fill 240 s duo")
	check(is_equal_approx(float(hd.call(&"fill_seconds", 3)), 210.0), "fill 210 s trio")
	check(is_equal_approx(float(hd.call(&"fill_seconds", 4)), 180.0), "fill 180 s squad")
	check(bool(hd.call(&"raids_allowed")), "raids allowed with no Match")

	var ford: Node = sys.call(&"get_stop", "ford")
	var wiley: Node = sys.call(&"get_stop", "wiley")
	var earhart: Node = sys.call(&"get_stop", "earhart")
	var hill: Node = sys.call(&"get_stop", "hillenbrand")
	for s: Node in [ford, wiley, earhart]:
		s.call(&"host_set_state", &"open")
	check(ford.get("state") == &"open" and wiley.get("state") == &"open", "3 stops opened")

	hd.call(&"host_tick", 120.0)
	check(absf(float(ford.get("hunger")) - 0.5) < 0.01, "hunger 0.5 after 120 s solo (got %.3f)" % float(ford.get("hunger")))
	check(float(hill.get("hunger")) == 0.0, "occupied stop does not get hungry")
	check(int(hd.call(&"active_raid_count")) == 0, "no raid at half hunger")

	hd.call(&"host_tick", 120.5)
	check(int(hd.call(&"active_raid_count")) == 2, "exactly 2 concurrent raids (got %d)" % int(hd.call(&"active_raid_count")))
	check(ford.get("state") == &"raided" and wiley.get("state") == &"raided", "ford + wiley raided")
	check(earhart.get("state") == &"open" and float(earhart.get("hunger")) >= 1.0, "3rd stop waits at full hunger")
	check(_started.size() == 2 and int(_started[0]["budget"]) == 8, "raid_started x2 with solo budget 8")
	check(not bool(sys.call(&"is_point_safe", (ford as Node3D).global_position)), "safe zone off while raided")
	check(bool(ford.call(&"is_shop_available")), "shop still usable while raided")

	# defend ford (player within 20 m), abandon wiley
	p1.global_position = ford.call(&"get_safe_center") + Vector3(3, 0, 0)
	hd.call(&"host_tick", 44.0)
	check(ford.get("state") == &"raided", "raid still running at 44 s")
	check(float(ford.get("raid_time_left")) > 0.5 and float(ford.get("raid_time_left")) < 1.5, "raid_time_left mirrored (~1 s)")
	var bb_before: int = int(p1.get("boiler_bucks"))
	hd.call(&"host_tick", 1.5)
	check(ford.get("state") == &"open" and float(ford.get("hunger")) < 0.05, "ford defended -> open, hunger reset")
	check(wiley.get("state") == &"occupied" and bool(wiley.get("recapture")), "wiley lost -> occupied, recapture flagged")
	check(_ended.has(["ford", true]) and _ended.has(["wiley", false]), "raid_ended(ford,true) + raid_ended(wiley,false)")
	check(_payouts.size() >= 1 and int(_payouts[0][1]) == 200, "team_payout 200 for defended raid")
	check(int(p1.get("boiler_bucks")) - bb_before == 200, "standalone (no Match): player paid 200 BB (got %d)" % (int(p1.get("boiler_bucks")) - bb_before))
	check(earhart.get("state") == &"raided", "queued 3rd stop raids once a slot frees")

	# external end (Match/WaveDirector)
	hd.call(&"host_end_raid", "earhart", true)
	check(earhart.get("state") == &"open" and int(hd.call(&"active_raid_count")) == 0, "host_end_raid(earhart,true) -> open, 0 raids")
	hd.call(&"host_end_raid", "earhart", false)
	check(earhart.get("state") == &"open", "host_end_raid on non-raiding stop is ignored")

	# Match gate
	var scr := GDScript.new()
	scr.source_code = FAKE_MATCH_SRC
	scr.reload()
	var fm := Node.new()
	fm.set_script(scr)
	fm.name = "Match"
	root.add_child(fm)
	check(not bool(hd.call(&"raids_allowed")), "raids_allowed() follows Match (false)")
	check(not bool(hd.call(&"host_start_raid", "ford")), "host_start_raid refused while Match forbids")
	hd.call(&"host_tick", 1000.0)
	check(ford.get("state") == &"open" and float(ford.get("hunger")) < 1.0, "hunger held below full while forbidden (%.3f)" % float(ford.get("hunger")))
	var left_sec: float = (1.0 - float(ford.get("hunger"))) * 240.0
	check(left_sec > 30.0, "hunger held above the 30 s warning (%.1f s left)" % left_sec)
	fm.set("allow", true)
	hd.call(&"host_tick", 40.0)
	check(ford.get("state") == &"raided", "raid starts once Match allows")
	root.remove_child(fm)
	fm.free()
	_finish()


func _finish() -> void:
	if OS.get_environment("RESTSTOPS_BISECT").split(",").has("waitframes"):
		for i: int in 10:
			await process_frame
	if _match_node != null:
		root.add_child(_match_node)   # re-attach the real autoload; engine frees it at exit
	var w: Node = root.get_node_or_null("World")
	if w != null and not OS.get_environment("RESTSTOPS_BISECT").split(",").has("nofree"):
		w.free()
	print("RESULT: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)
