extends SceneTree
## Rest stop capture state machine: occupied -> hack 6 s -> capturing (defend 60 s solo / 75 s group,
## capture_wave_requested) -> open; channel cancel on walk-away; hold path; abandon; recapture 3 s; Sunday close.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/reststops/test_capture_state.gd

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
var ammo_refills: int = 0
var respawned: int = 0
func heal(a: float, overheal: float = 0.0) -> void:
	hp = minf(max_hp + overheal, hp + a)
func add_shield(a: float) -> void:
	shield = minf(max_shield, shield + a)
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
func refill_ammo(_f: float = 1.0) -> void:
	ammo_refills += 1
"""

var fails: int = 0
var _match_node: Node = null
var _waves: Array = []
var _states: Array = []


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
	# Standalone: detach the Match autoload so raids/economy/day follow our own fallbacks.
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
	sys.process_mode = Node.PROCESS_MODE_DISABLED   # drive ticks manually
	sys.connect(&"capture_wave_requested", func(sid: StringName, pos: Vector3, dur: float, budget: int) -> void:
		_waves.append({"sid": sid, "pos": pos, "dur": dur, "budget": budget}))
	sys.connect(&"stop_state_changed", func(sid: StringName, st: StringName) -> void:
		_states.append([str(sid), str(st)]))

	var ford: Node = sys.call(&"get_stop", "ford")
	check(ford != null, "ford exists")
	if ford == null:
		_finish()
		return
	check(ford.get("state") == &"occupied", "stops start occupied")
	check(not bool(ford.call(&"is_shop_available")), "occupied stop has no shop")
	var occ: Node3D = ford.get("occupation")
	check(occ != null, "occupation node built")

	# --- hack 6 s (single interact starts an auto channel) ---
	p1.global_position = occ.global_position + Vector3(1.0, 0, 0)
	occ.call(&"interact", p1)
	check(bool(occ.call(&"is_channeling")), "interact() on host starts a channel")
	for i: int in 11:
		occ.call(&"host_tick", 0.5)
	check(ford.get("state") == &"occupied", "still occupied after 5.5 s of hacking")
	occ.call(&"host_tick", 0.5)
	check(ford.get("state") == &"capturing", "capturing after 6 s hack")
	check(_waves.size() == 1 and str(_waves[0]["sid"]) == "ford", "capture_wave_requested emitted for ford")
	if _waves.size() > 0:
		check(is_equal_approx(float(_waves[0]["dur"]), 60.0), "solo defend duration 60 s (got %s)" % str(_waves[0]["dur"]))
		check(int(_waves[0]["budget"]) == 8, "solo wave budget 8")

	# --- defend ---
	for i: int in 59:
		ford.call(&"host_tick", 1.0)
	check(ford.get("state") == &"capturing", "still capturing at 59 s")
	ford.call(&"host_tick", 1.0)
	check(ford.get("state") == &"open", "open after 60 s defend")
	check(_states.has(["ford", "capturing"]) and _states.has(["ford", "open"]), "stop_state_changed emitted capturing+open")
	check(bool(ford.call(&"is_shop_available")), "open stop has shop")
	check(bool(sys.call(&"has_respawn_point")), "system has a respawn point after capture")
	var rxf: Transform3D = sys.call(&"get_respawn_transform", Vector3.ZERO)
	check(rxf.origin.distance_to((ford as Node3D).global_position) < 30.0, "respawn transform at ford")
	var mm: Dictionary = ford.get_meta(&"map_marker", {})
	check(str(mm.get("state", "")) == "open" and str(mm.get("kind", "")) == "rest_stop", "map_marker meta updated")
	check(bool(sys.call(&"is_point_safe", (ford as Node3D).global_position)), "safe zone active at open stop")

	# --- 2-player defend 75 s, then abandon ---
	var wiley: Node = sys.call(&"get_stop", "wiley")
	var wocc: Node3D = wiley.get("occupation")
	var p2: Node3D = make_player(players, 2, wocc.global_position + Vector3(0, 0, 1.0))
	p1.global_position = wocc.global_position + Vector3(1.0, 0, 0)
	check(bool(wocc.call(&"host_start_channel", 1)), "host_start_channel in range")
	wocc.call(&"host_tick", 6.0)
	check(wiley.get("state") == &"capturing", "wiley capturing")
	if _waves.size() > 1:
		check(is_equal_approx(float(_waves[1]["dur"]), 75.0), "2-player defend duration 75 s")
		check(int(_waves[1]["budget"]) == 14, "2-player wave budget 14")
	else:
		check(false, "second capture wave emitted")
	p1.global_position = Vector3(9000, 0, 9000)
	p2.global_position = Vector3(9000, 0, 9010)
	for i: int in 13:
		wiley.call(&"host_tick", 1.0)
	check(wiley.get("state") == &"occupied", "capture abandoned -> occupied after 12 s with nobody within 40 m")

	# --- channel cancel when walking away ---
	p1.global_position = wocc.global_position + Vector3(1.0, 0, 0)
	wocc.call(&"host_start_channel", 1)
	wocc.call(&"host_tick", 2.0)
	check(bool(wocc.call(&"is_channeling")), "channeling after 2 s")
	p1.global_position = wocc.global_position + Vector3(5.0, 0, 0)
	wocc.call(&"host_tick", 0.1)
	check(not bool(wocc.call(&"is_channeling")), "channel cancelled when actor walks > 3 m away")
	check(not bool(wocc.call(&"host_start_channel", 1)), "cannot start channel out of range")

	# --- hold-to-interact path ---
	var earhart: Node = sys.call(&"get_stop", "earhart")
	var eocc: Node3D = earhart.get("occupation")
	p1.global_position = eocc.global_position + Vector3(0.5, 0, 0.5)
	eocc.call(&"interact_hold", p1, 3.0)
	check(earhart.get("state") == &"occupied", "hold 3 s -> still occupied")
	eocc.call(&"interact_hold", p1, 3.0)
	check(earhart.get("state") == &"capturing", "hold 6 s total via interact_hold -> capturing")

	# --- recapture after a lost raid: 3 s, no wave ---
	var waves_before: int = _waves.size()
	ford.call(&"host_lose")
	check(ford.get("state") == &"occupied", "host_lose -> occupied")
	check(is_equal_approx(float(ford.call(&"hack_time")), 3.0), "recapture hack time 3 s")
	p1.global_position = occ.global_position + Vector3(1.0, 0, 0)
	occ.call(&"host_start_channel", 1)
	occ.call(&"host_tick", 2.5)
	check(ford.get("state") == &"occupied", "recapture not done at 2.5 s")
	occ.call(&"host_tick", 0.6)
	check(ford.get("state") == &"open", "recaptured -> open directly after 3 s")
	check(_waves.size() == waves_before, "recapture emits no defend wave")
	check(is_equal_approx(float(ford.call(&"hack_time")), 6.0), "hack time back to 6 s after recapture")

	# --- Chick-fil-A Sunday ---
	var cfa: Node = sys.call(&"get_stop", "chickfila_frieda_parker")
	check(cfa != null, "chick-fil-a exists")
	if cfa != null:
		cfa.call(&"host_set_state", &"open")
		sys.set("force_day", 6)
		check(bool(sys.call(&"is_sunday")), "day 6 is Sunday")
		cfa.call(&"host_tick", 1.1)
		check(cfa.get("state") == &"closed", "Chick-fil-A closed on Sunday")
		check(not bool(cfa.call(&"is_shop_available")), "closed -> shop unavailable")
		check(is_equal_approx(float(cfa.call(&"get_queue_sec")), 1.5), "Chick-fil-A queue 1.5 s")
		sys.set("force_day", 7)
		cfa.call(&"host_tick", 1.1)
		check(cfa.get("state") == &"open", "Chick-fil-A reopens Monday")
		ford.call(&"host_tick", 1.1)
		sys.set("force_day", 6)
		ford.call(&"host_tick", 1.1)
		check(ford.get("state") == &"open", "non-Chick-fil-A stops stay open Sunday")
	_finish()


func _finish() -> void:
	if _match_node != null:
		root.add_child(_match_node)   # re-attach the real autoload; engine frees it at exit
	var w: Node = root.get_node_or_null("World")
	if w != null:
		w.free()
	print("RESULT: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)
