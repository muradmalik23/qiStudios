extends SceneTree
## Rest Stops economy: PerkService timed effects (meal/to-go, crash, overshield, variety, immunity, HoT, aura, party).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/reststops/test_perk_service.gd
## Clock is advanced manually with host_tick (processing disabled) so timings are exact.

const PERK_PATH := "res://gameplay/reststops/PerkService.gd"

const PLAYER_SRC := """
extends Node3D
var peer_id: int = 0
var hp: float = 100.0
var max_hp: float = 100.0
var shield: float = 100.0
var max_shield: float = 100.0
var life_state: int = 0
var stat_mods: Dictionary = {}
func is_alive() -> bool:
	return life_state == 0
func heal(a: float, overheal: bool = false) -> void:
	hp = minf(max_hp, hp + a)
func set_stat_modifier(source: StringName, stat: StringName, value: float, duration: float = 0.0) -> void:
	stat_mods[String(stat)] = value
"""

# Player without set_stat_modifier -> PerkService applies max_hp_add directly.
const BARE_PLAYER_SRC := """
extends Node3D
var peer_id: int = 0
var hp: float = 100.0
var max_hp: float = 100.0
var life_state: int = 0
"""

# Owner-side player exposing the Combat hooks (#8/#9).
const OWNER_PLAYER_SRC := """
extends Node3D
var peer_id: int = 0
var life_state: int = 0
var stat_mods: Dictionary = {}
var overshield_calls: Array = []
func set_stat_modifier(source: StringName, stat: StringName, value: float, duration: float = 0.0) -> void:
	stat_mods[String(stat)] = value
func add_overshield(amount: float, hold: float, decay: float) -> void:
	overshield_calls.append([amount, hold, decay])
"""

var _fails := 0
var _passes := 0
var perks: Node
var players: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _mk(src: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = src
	s.reload()
	return s


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: " + label)
	else:
		_fails += 1
		print("FAIL: " + label)


func eq_int(a, b, label: String) -> void:
	check(a == b, "%s (got %s, want %s)" % [label, str(a), str(b)])


func near(a: float, b: float, label: String, eps: float = 0.01) -> void:
	check(absf(a - b) <= eps, "%s (got %.3f, want %.3f)" % [label, a, b])


func advance(sec: float, step: float = 0.25) -> void:
	var t := 0.0
	while t < sec - 0.00001:
		var d := minf(step, sec - t)
		perks.host_tick(d)
		t += d


func mult(peer: int, stat: String) -> float:
	return float(perks.get_stat_mult(peer, stat))


func to_go_idx(peer: int, perk_id: String) -> int:
	var tg: Array = perks.get_to_go(peer)
	for i in tg.size():
		if String(tg[i]["perk_id"]) == perk_id:
			return i
	return -1


func _run() -> void:
	var world := Node3D.new()
	world.name = "PerkWorld"
	root.add_child(world)
	var ps := _mk(PLAYER_SRC)
	for pid in [1, 2, 4]:
		var p := Node3D.new()
		p.set_script(ps)
		p.name = str(pid)
		p.set("peer_id", pid)
		world.add_child(p)
		p.add_to_group("player")
		players[pid] = p
	var bare := Node3D.new()
	bare.set_script(_mk(BARE_PLAYER_SRC))
	bare.name = "3"
	bare.set("peer_id", 3)
	world.add_child(bare)
	bare.add_to_group("player")
	players[3] = bare
	players[2].position = Vector3(5, 0, 0)
	players[4].position = Vector3(500, 0, 0)
	perks = load(PERK_PATH).new()
	perks.name = "PerkService"
	world.add_child(perks)
	perks.set_process(false)
	perks.set_physics_process(false)
	perks.player_resolver = func(pid): return players.get(int(pid), null)
	await process_frame
	var p1: Node3D = players[1]

	# ---------------------------------------------------------------- meal: values + expiry
	var r: Dictionary = perks.host_apply_perk(1, "perk_ford")
	check(bool(r.get("ok")), "Ford Fast-Lane applied")
	near(mult(1, "revive_time"), 0.6, "Ford revive_time x0.6")
	near(mult(1, "sprint"), 1.1, "Ford sprint x1.1")
	near(float((p1.get("stat_mods") as Dictionary).get("sprint", 0.0)), 1.1, "pushed via set_stat_modifier(perk, sprint)")
	near(float((p1.get_meta("perk_mods", {}) as Dictionary).get("sprint", 0.0)), 1.1, "meta perk_mods mirrors mults")
	advance(299.0, 1.0)
	near(mult(1, "sprint"), 1.1, "still active at 299 s")
	advance(1.5)
	check(perks.get_active_meal(1).is_empty(), "meal expired after 300 s")
	near(mult(1, "sprint"), 1.0, "sprint back to neutral")
	near(float((p1.get("stat_mods") as Dictionary).get("sprint", 0.0)), 1.0, "set_stat_modifier reset to 1.0 on expiry")

	# ---------------------------------------------------------------- meal replace
	perks.host_apply_perk(1, "perk_ford")
	perks.host_apply_perk(1, "perk_hillenbrand")
	check(String(perks.get_active_meal(1).get("perk_id", "")) == "perk_hillenbrand", "eating again replaces the meal")
	near(mult(1, "armor"), 1.2, "Long Walk Home armor x1.2")
	near(mult(1, "knockback"), 0.75, "Long Walk Home knockback x0.75")
	near(mult(1, "sprint"), 1.0, "old meal effects removed")
	near(float(perks.get_active_meal(1).get("time_left", 0.0)), 360.0, "refreshed duration 6 min")

	# ---------------------------------------------------------------- to-go cap
	check(bool(perks.host_apply_perk(1, "perk_starbucks_pmu").get("ok")), "to-go #1 (Venti)")
	check(bool(perks.host_apply_perk(1, "perk_onebowl").get("ok")), "to-go #2 (Balanced Bowl)")
	r = perks.host_apply_perk(1, "perk_chickfila_frieda_parker")
	check(not bool(r.get("ok")) and String(r.get("reason")) == "slot_full", "to-go #3 rejected slot_full")
	check(perks.can_apply_perk(1, "perk_chickfila_frieda_parker") == "slot_full", "can_apply_perk reports slot_full")
	check(perks.can_apply_perk(1, "perk_windsor") == "", "meals are never capped")
	check(perks.can_apply_perk(1, "perk_nope") == "not_stocked", "unknown perk")
	var summ: Dictionary = perks.get_summary(1)
	check(summ.has("meal") and summ.has("to_go") and summ.has("mods") and int(summ.get("max_to_go", 0)) == 2
		and (summ["to_go"] as Array).size() == 2, "summary has meal/to_go/mods/max_to_go")

	# ---------------------------------------------------------------- Venti Overclock + crash
	check(perks.host_use_to_go(1, to_go_idx(1, "perk_starbucks_pmu")), "use Venti")
	near(mult(1, "fire_rate"), 1.25, "Venti fire_rate x1.25")
	near(mult(1, "move_speed"), 1.15, "Venti move_speed x1.15")
	advance(90.25)
	near(mult(1, "fire_rate"), 1.0, "crash: fire_rate back to 1.0")
	near(mult(1, "move_speed"), 0.9, "crash: move_speed x0.9")
	check(String((perks.get_active_effects(1)[0] as Dictionary).get("phase", "")) == "crash", "phase = crash")
	advance(10.25)
	near(mult(1, "move_speed"), 1.0, "crash over after 10 s")
	check(perks.get_active_effects(1).is_empty(), "Venti fully gone")

	# ---------------------------------------------------------------- Balanced Bowl immunity + cleanse
	p1.set_meta("pve_slow_until", 99999.0)
	check(perks.host_use_to_go(1, to_go_idx(1, "perk_onebowl")), "use Balanced Bowl")
	check(perks.is_immune(1, "slow") and perks.is_immune(1, "burn") and perks.is_immune(1, "stun"), "immune slow/burn/stun")
	check(not p1.has_meta("pve_slow_until"), "cleansed on use")
	check((p1.get_meta("perk_immunity", []) as Array).has(&"burn"), "meta perk_immunity set")
	advance(45.25)
	check(not perks.is_immune(1, "burn"), "immunity ends after 45 s")

	# ---------------------------------------------------------------- Chicken Armor overshield
	p1.set("shield", 100.0)
	p1.set("max_shield", 100.0)
	perks.host_apply_perk(1, "perk_chickfila_frieda_parker")
	check(perks.host_use_to_go(1, to_go_idx(1, "perk_chickfila_frieda_parker")), "use Chicken Armor")
	near(float(p1.get("shield")), 175.0, "overshield +75 -> 175")
	near(float(p1.get("max_shield")), 175.0, "max_shield raised to 175")
	advance(30.0)
	near(float(p1.get("shield")), 175.0, "held for 30 s")
	advance(25.0)
	near(float(p1.get("shield")), 150.0, "decays 1/s after hold", 0.3)
	advance(52.0)
	near(float(p1.get("max_shield")), 100.0, "overshield fully decayed, max back to 100", 0.01)
	check(float(p1.get("shield")) <= 100.0, "shield clamped to max")
	check(perks.get_active_effects(1).is_empty(), "Chicken Armor removed")

	# ---------------------------------------------------------------- Wiley Variety
	for i in 5:
		perks.host_apply_perk(2, "perk_wiley")
		var m: Dictionary = perks.get_active_meal(2)
		var changed := 0
		for stat in ["dmg", "reload", "gadget_recharge"]:
			if absf(mult(2, stat) - 1.0) > 0.001:
				changed += 1
		if absf(mult(2, "max_hp_add")) > 0.001:
			changed += 1
		check((m.get("labels", []) as Array).size() == 1 and changed == 1, "Wiley Variety rolls exactly one buff (%s)" % str(m.get("labels")))
	perks.host_clear(2)

	# ---------------------------------------------------------------- Snack Stack HoT (2 charges)
	p1.set("hp", 20.0)
	perks.host_apply_perk(1, "perk_lawson_on_the_go")
	var idx := to_go_idx(1, "perk_lawson_on_the_go")
	check(int(perks.get_to_go(1)[idx]["charges"]) == 2, "Snack Stack has 2 charges")
	check(perks.host_use_to_go(1, idx), "use Snack Stack charge 1")
	check(to_go_idx(1, "perk_lawson_on_the_go") >= 0, "Snack Stack stays with 1 charge")
	advance(2.5)
	near(float(p1.get("hp")), 80.0, "heals 60 over 2 s")
	check(perks.host_use_to_go(1, to_go_idx(1, "perk_lawson_on_the_go")), "use Snack Stack charge 2")
	check(to_go_idx(1, "perk_lawson_on_the_go") == -1, "Snack Stack consumed")
	advance(2.5)
	near(float(p1.get("hp")), 100.0, "heal capped at max")

	# ---------------------------------------------------------------- dead players can't use to-go
	perks.host_apply_perk(1, "perk_sushi_boss_south")
	p1.set("life_state", 2)
	check(not perks.host_use_to_go(1, to_go_idx(1, "perk_sushi_boss_south")), "dead player cannot use to-go")
	p1.set("life_state", 0)
	check(perks.host_use_to_go(1, to_go_idx(1, "perk_sushi_boss_south")), "alive player can")
	near(mult(1, "dmg"), 1.12, "Wasabi Rush dmg x1.12")
	advance(61.0)

	# ---------------------------------------------------------------- Za Party
	p1.set("hp", 50.0)
	players[2].set("hp", 50.0)
	players[4].set("hp", 50.0)
	perks.host_apply_perk(1, "perk_petes_za")
	check(perks.host_use_to_go(1, to_go_idx(1, "perk_petes_za")), "use Za Party")
	advance(4.0)
	near(float(p1.get("hp")), 100.0, "party heals self (4x35 capped)")
	near(float(players[2].get("hp")), 100.0, "party heals ally within 8 m")
	near(float(players[4].get("hp")), 50.0, "party ignores far player")

	# ---------------------------------------------------------------- Windsor aura
	perks.host_clear(1)
	perks.host_apply_perk(1, "perk_windsor")
	advance(0.3)
	near(mult(1, "dmg"), 1.1, "Windsor holder +10% dmg")
	near(mult(2, "dmg"), 1.1, "ally at 5 m gets +10% dmg")
	near(mult(4, "dmg"), 1.0, "player at 500 m gets nothing")
	players[2].position = Vector3(20, 0, 0)
	advance(0.3)
	near(mult(2, "dmg"), 1.0, "ally leaving 12 m loses aura")
	near(float((players[2].get_meta("perk_mods", {}) as Dictionary).get("dmg", 1.0)), 1.0, "aura removal pushed to ally")
	perks.host_clear(1)

	# ---------------------------------------------------------------- max_hp_add fallback (no set_stat_modifier)
	perks.host_apply_perk(3, "perk_famous_franks")
	near(float(bare.get("max_hp")), 125.0, "Knight Spot Dog +25 max HP (direct fallback)")
	near(float(bare.get("hp")), 125.0, "hp raised with max")
	advance(301.0, 1.0)
	near(float(bare.get("max_hp")), 100.0, "max HP reverted on expiry")
	check(float(bare.get("hp")) <= 100.0, "hp clamped on expiry")

	# ---------------------------------------------------------------- new stop perks
	for pid in ["perk_jersey_mikes_frieda_parker", "perk_starbucks_winifred_parker", "perk_saxbys_armstrong"]:
		check(perks.can_apply_perk(4, pid) == "", "%s applicable" % pid)
	perks.host_apply_perk(4, "perk_saxbys_armstrong")
	perks.host_use_to_go(4, 0)
	near(mult(4, "gadget_recharge"), 1.4, "Student-Run Startup gadget recharge x1.4")

	# ---------------------------------------------------------------- #8/#9 owner-side application of the synced summary
	var hostp := Node3D.new()
	hostp.set_script(_mk(BARE_PLAYER_SRC))
	hostp.name = "6"
	hostp.set("peer_id", 6)
	world.add_child(hostp)
	players[6] = hostp
	var owner := Node3D.new()
	owner.set_script(_mk(OWNER_PLAYER_SRC))
	owner.name = "5"
	owner.set("peer_id", 5)
	world.add_child(owner)
	players[5] = owner
	perks.host_apply_perk(6, "perk_ford")
	perks.host_apply_perk(6, "perk_chickfila_frieda_parker")
	perks.host_use_to_go(6, to_go_idx(6, "perk_chickfila_frieda_parker"))
	var s6: Dictionary = perks.get_summary(6)
	check((s6.get("overshields", []) as Array).size() == 1 and float(s6["overshields"][0]["amount"]) == 75.0,
		"summary carries the overshield grant (%s)" % str(s6.get("overshields")))
	perks._apply_owner_summary(5, s6)
	near(float((owner.get_meta("perk_mods", {}) as Dictionary).get("sprint", 0.0)), 1.1, "owner: meta perk_mods set from summary")
	near(float((owner.get("stat_mods") as Dictionary).get("sprint", 0.0)), 1.1, "owner: set_stat_modifier(perk, sprint) called")
	eq_int((owner.get("overshield_calls") as Array).size(), 1, "owner: add_overshield forwarded once")
	check((owner.get("overshield_calls") as Array)[0] == [75.0, 30.0, 1.0], "owner: add_overshield(75, 30, 1) (%s)" % str(owner.get("overshield_calls")))
	perks._apply_owner_summary(5, s6)
	eq_int((owner.get("overshield_calls") as Array).size(), 1, "owner: same grant not re-applied on resync")
	perks._apply_owner_summary(5, {"mods": {}, "immunity": [], "overshields": []})
	near(float((owner.get("stat_mods") as Dictionary).get("sprint", 0.0)), 1.0, "owner: stat reset to neutral when perk ends")
	check((owner.get_meta("perk_mods", {"x": 1}) as Dictionary).is_empty(), "owner: perk_mods cleared")

	# ---------------------------------------------------------------- #30 5 Hz accumulator + cached lookups
	var t0: float = perks.now()
	for i in 3:
		perks._physics_process(0.05)
	near(perks.now(), t0, "no host tick before 0.2 s accumulated")
	perks._physics_process(0.05)
	near(perks.now(), t0 + 0.2, "host ticks once at 0.2 s (5 Hz)")
	perks.player_resolver = Callable()
	check(perks._player(1) == players[1], "player lookup without resolver (group fallback)")
	check((perks.get("_player_cache") as Dictionary).get(1) == players[1], "player lookup cached")
	perks.player_resolver = func(pid): return players.get(int(pid), null)

	# ---------------------------------------------------------------- #26 disconnect cleanup
	perks.host_apply_perk(2, "perk_ford")
	check(not perks.get_active_meal(2).is_empty(), "peer 2 has a meal")
	perks._on_peer_disconnected(2)
	check(not (perks.get("_state") as Dictionary).has(2), "#26 peer_disconnected erases perk state")
	check(perks.get_active_meal(2).is_empty(), "#26 meal gone after disconnect")
	check(root.multiplayer.peer_disconnected.is_connected(perks._on_peer_disconnected), "#26 PerkService connected to peer_disconnected")

	print("SUMMARY: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
