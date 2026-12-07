extends SceneTree
## Heal stations: per-player heal cooldowns, 90 s free ammo, state gating (raided/occupied), dead players,
## stops.json param normalisation (seconds/hps/cooldown_sec/"full") and each style's basic effect.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/reststops/test_heal_cooldowns.gd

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
var cleansed: int = 0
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
func refill_ammo(_f: float = 1.0) -> void:
	ammo_refills += 1
func cleanse_status() -> void:
	cleansed += 1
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


func advance(hs: Node, sec: float) -> void:
	var t: float = 0.0
	while t < sec - 0.0001:
		var d: float = minf(0.25, sec - t)
		hs.call(&"debug_advance", d)
		t += d


func station(sys: Node, sid: String) -> Node:
	var s: Node = sys.call(&"get_stop", sid)
	if s == null:
		return null
	s.call(&"host_set_state", &"open")
	return s.get("heal_station")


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
	var p2: Node3D = make_player(players, 2, Vector3.ZERO)
	var sys: Node = Mount.mount(world)
	if sys == null:
		check(false, "mount")
		_finish()
		return
	sys.process_mode = Node.PROCESS_MODE_DISABLED

	# --- Ford: fast, 3 s, full ---
	var hs: Node3D = station(sys, "ford")
	check(hs != null, "ford heal station")
	var prm: Dictionary = hs.get("params")
	check(str(hs.get("style")) == "fast" and is_equal_approx(float(prm.get("sec", 0)), 3.0), "ford style fast, seconds->sec 3.0")
	check(float(prm.get("amount", 0)) >= 9999.0, "amount 'full' normalised to a number")
	p1.global_position = hs.global_position + Vector3(1, 0, 0)
	p2.global_position = hs.global_position + Vector3(-1, 0, 0)
	p1.set("hp", 10.0)
	p2.set("hp", 10.0)
	var r: Dictionary = hs.call(&"host_use", 1)
	check(bool(r["ok"]) and bool(r["healed"]) and bool(r["ammo"]), "first use heals + refills ammo (%s)" % str(r["text"]))
	check(int(p1.get("ammo_refills")) == 1, "WeaponRig/refill_ammo called once")
	advance(hs, 3.25)
	check(float(p1.get("hp")) >= 99.9, "fast heal reaches full HP within 3 s (hp %.1f)" % float(p1.get("hp")))
	r = hs.call(&"host_use", 1)
	check(not bool(r["healed"]) and not bool(r["ammo"]) and str(r["text"]).contains("Heal ready"), "second use on cooldown (%s)" % str(r["text"]))
	check(float(hs.call(&"heal_cooldown_left", 1)) > 15.0, "heal cooldown ~20 s left for peer 1")
	r = hs.call(&"host_use", 2)
	check(bool(r["healed"]), "cooldown is per player: peer 2 can heal")
	advance(hs, 17.0)
	r = hs.call(&"host_use", 1)
	check(bool(r["healed"]) and not bool(r["ammo"]), "peer 1 heal ready again after 20 s, ammo still on 90 s cooldown")
	advance(hs, 70.0)
	r = hs.call(&"host_use", 1)
	check(bool(r["ammo"]), "free ammo again after 90 s")

	# --- state gating ---
	var ford: Node = sys.call(&"get_stop", "ford")
	advance(hs, 100.0)
	ford.call(&"host_set_state", &"raided")
	r = hs.call(&"host_use", 2)
	check(not bool(r["healed"]) and bool(r["ammo"]), "raided: heal offline, free ammo still works (%s)" % str(r["text"]))
	ford.call(&"host_set_state", &"occupied")
	advance(hs, 100.0)
	r = hs.call(&"host_use", 1)
	check(not bool(r["ok"]), "occupied: no heal, no ammo")
	ford.call(&"host_set_state", &"open")
	p2.set("life_state", 2)
	r = hs.call(&"host_use", 2)
	check(not bool(r["ok"]), "dead player can't use the station")
	p2.set("life_state", 0)

	# --- Wiley: hot 25 hp/s + 25 overheal ---
	hs = station(sys, "wiley")
	prm = hs.get("params")
	check(is_equal_approx(float(prm.get("rate", 0)), 25.0) and is_equal_approx(float(prm.get("overheal", 0)), 25.0), "wiley hps->rate 25, overheal 25")
	p1.global_position = hs.global_position
	p1.set("hp", 50.0)
	hs.call(&"host_use", 1)
	advance(hs, 5.5)
	check(float(p1.get("hp")) > 100.0 and float(p1.get("hp")) <= 125.01, "hot heal overheals up to +25 (hp %.1f)" % float(p1.get("hp")))

	# --- Chick-fil-A: instant 50 ---
	hs = station(sys, "chickfila_frieda_parker")
	p1.global_position = hs.global_position
	p1.set("hp", 10.0)
	hs.call(&"host_use", 1)
	check(is_equal_approx(float(p1.get("hp")), 60.0), "instant heal +50 (hp %.1f)" % float(p1.get("hp")))

	# --- Windsor: group heal + station cooldown 120 ---
	hs = station(sys, "windsor")
	prm = hs.get("params")
	check(is_equal_approx(float(prm.get("cooldown", 0)), 120.0), "windsor cooldown_sec->cooldown 120")
	p1.global_position = hs.global_position + Vector3(2, 0, 0)
	p2.global_position = hs.global_position + Vector3(0, 0, 8)
	p1.set("hp", 20.0)
	p2.set("hp", 20.0)
	hs.call(&"host_use", 1)
	advance(hs, 5.5)
	check(float(p1.get("hp")) > 90.0 and float(p2.get("hp")) > 90.0, "group heal reaches both players within 15 m")
	advance(hs, 30.0)
	r = hs.call(&"host_use", 2)
	check(not bool(r["healed"]), "group heal station-wide cooldown applies to other players")

	# --- Pete's Za: slices ---
	hs = station(sys, "petes_za")
	p1.global_position = hs.global_position + Vector3(30, 0, 0)
	p2.global_position = hs.global_position + Vector3(30, 0, 0)
	r = hs.call(&"host_use", 1)
	check(bool(r["healed"]) and int(hs.call(&"get_slice_count")) == 4, "slices style drops 4 slices (got %d)" % int(hs.call(&"get_slice_count")))

	# --- OneBowl: cleanse ---
	hs = station(sys, "onebowl")
	p1.global_position = hs.global_position
	p1.set("hp", 10.0)
	hs.call(&"host_use", 1)
	check(is_equal_approx(float(p1.get("hp")), 70.0), "cleanse heals 60 (hp %.1f)" % float(p1.get("hp")))
	check(int(p1.get("cleansed")) >= 1, "cleanse calls cleanse_status()")

	# --- #3: interaction gate (request_interact is any_peer → host_handle_interact) ---
	var ear: Node3D = sys.call(&"get_stop", "earhart")
	check(ear != null, "earhart stop exists")
	if ear != null:
		ear.call(&"host_set_state", &"open")
		var ehs: Node3D = station(sys, "earhart")
		p2.set("hp", 10.0)
		p2.global_position = ehs.global_position + Vector3(50, 0, 0)
		r = ear.call(&"host_handle_interact", &"heal", 2)
		check(not bool(r.get("ok", true)) and str(r.get("reason", "")) == "too_far", "remote heal 50 m away refused (too_far) (%s)" % str(r))
		check(is_equal_approx(float(p2.get("hp")), 10.0), "remote heal applied nothing")
		r = ear.call(&"host_handle_interact", &"respawn", 2)
		check(str(r.get("reason", "")) == "too_far", "remote respawn kiosk use refused (%s)" % str(r))
		r = ear.call(&"host_mobile_order", 2)
		check(str(r.get("reason", "")) == "too_far", "remote mobile order refused (%s)" % str(r))
		r = ear.call(&"host_handle_interact", &"bogus", 2)
		check(not bool(r.get("ok", true)), "unknown kind refused")
		p2.global_position = ehs.global_position + Vector3(1, 0, 0)
		p2.set("life_state", 2)
		r = ear.call(&"host_handle_interact", &"heal", 2)
		check(str(r.get("reason", "")) == "dead", "dead player's heal refused (%s)" % str(r))
		p2.set("life_state", 0)
		r = ear.call(&"host_handle_interact", &"heal", 2)
		check(r.has("healed") and bool(r.get("ok", false)), "heal within 6 m and alive goes through (%s)" % str(r.get("text", r)))
		r = sys.call(&"host_respawn_teammate", 99, 1, "earhart", true)
		check(not bool(r.get("ok", true)) and str(r.get("reason", "")) == "invalid", "respawn_teammate with unknown payer refused")

	# --- #18: snapshot carries active pizza slices + station cooldown ---
	var phs: Node = station(sys, "petes_za")
	var snap: Dictionary = phs.call(&"get_snapshot")
	check((snap.get("slices", []) as Array).size() == int(phs.call(&"get_slice_count")) and float(snap.get("station_left", 0.0)) > 0.0,
			"heal station snapshot has slices (%d) + station cooldown (%.0f s)" % [(snap.get("slices", []) as Array).size(), float(snap.get("station_left", 0.0))])
	var full: Array = sys.call(&"build_snapshot")
	check(full.size() > 0 and (full[0] as Array).size() >= 5, "system snapshot entries include heal-station data")
	_finish()


func _finish() -> void:
	if _match_node != null:
		root.add_child(_match_node)   # re-attach the real autoload; engine frees it at exit
	var w: Node = root.get_node_or_null("World")
	if w != null:
		w.free()
	print("RESULT: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)
