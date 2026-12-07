extends SceneTree
## Unit tests for gameplay/match/Economy.gd. PASS:/FAIL: lines, quit(0) on pass, quit(1) on fail.

const Economy := preload("res://gameplay/match/Economy.gd")
const Scaling := preload("res://gameplay/match/Scaling.gd")

var _fails := 0
var _passes := 0
var _signals: Array = []


func _check(cond: bool, name: String, detail := "") -> void:
	if cond:
		_passes += 1
		print("PASS: ", name)
	else:
		_fails += 1
		print("FAIL: ", name, ("  (" + str(detail) + ")") if str(detail) != "" else "")


func _eq(a, b, name: String) -> void:
	_check(a == b, name, "got %s expected %s" % [str(a), str(b)])


func _on_bal(peer: int, balance: int, delta: int, reason: StringName) -> void:
	_signals.append([peer, balance, delta, reason])


func _mk(peers: Array):
	var e = Economy.new()
	e.balance_changed.connect(_on_bal)
	e.set_clock(100.0)
	e.reset(peers)
	return e


func _kr(base: int, wp: bool, players: int) -> int:
	return maxi(1, roundi(float(base) * (1.25 if wp else 1.0) * Scaling.get_value(&"bb_per_kill", players) * Economy.KILL_BB_MULT))


func _ar(base: int, players: int) -> int:
	return maxi(1, roundi(float(base) * 0.4 * Scaling.get_value(&"bb_per_kill", players) * Economy.KILL_BB_MULT))


func _init() -> void:
	var S := Economy.STARTING_BB
	# ---- reset / starting wallet / signal
	_signals.clear()
	var e = _mk([1, 2])
	_eq(e.get_bb(1), S, "starting balance peer 1")
	_eq(e.get_bb(2), S, "starting balance peer 2")
	_eq(_signals.size(), 2 if S > 0 else 2, "balance_changed emitted on reset")
	_eq(_signals[0][3], &"start", "reset reason is start")
	_eq(int(e.get_stats(1)[&"earned_total"]), 0, "starting wallet is not earnings")
	_check(Economy.starting_bb == S, "starting_bb const alias")

	# ---- kill bounties (table, given, weakpoint, aliases, scaling)
	e = _mk([1, 2])
	var b0 := e.get_bb(1)
	e.on_enemy_killed(&"delivery_bot", 1, Vector3(0, 0, 0), 0, false)
	_eq(e.get_bb(1) - b0, _kr(10, false, 2), "delivery_bot table bounty, 2 players")
	b0 = e.get_bb(1)
	e.on_enemy_killed(&"detour_dozer", 1, Vector3(50, 0, 0), 0, true)
	_eq(e.get_bb(1) - b0, _kr(90, true, 2), "dozer weakpoint +25%")
	b0 = e.get_bb(1)
	e.on_enemy_killed(&"enemy_star_stalker", 1, Vector3(100, 0, 0), 0, false)
	_eq(e.get_bb(1) - b0, _kr(10, false, 2), "alias enemy_star_stalker -> delivery_bot")
	b0 = e.get_bb(1)
	e.on_enemy_killed(&"enemy_hotbox_mortar", 1, Vector3(150, 0, 0), 0, false)
	_eq(e.get_bb(1) - b0, _kr(75, false, 2), "alias enemy_hotbox_mortar")
	b0 = e.get_bb(1)
	e.on_enemy_killed(&"enemy_valkyrie_drone", 1, Vector3(200, 0, 0), 0, false)
	_eq(e.get_bb(1) - b0, _kr(15, false, 2), "alias enemy_valkyrie_drone")
	b0 = e.get_bb(1)
	e.on_enemy_killed(&"enemy_boiler_hound", 1, Vector3(250, 0, 0), 0, false)
	_eq(e.get_bb(1) - b0, _kr(35, false, 2), "alias enemy_boiler_hound")
	b0 = e.get_bb(1)
	e.on_enemy_killed(&"whatever", 1, Vector3(300, 0, 0), 60, false)
	_eq(e.get_bb(1) - b0, _kr(60, false, 2), "explicit bounty arg overrides table")
	b0 = e.get_bb(1)
	e.on_enemy_killed(&"mystery_thing", 1, Vector3(350, 0, 0), 0, false)
	_eq(e.get_bb(1) - b0, 0, "unknown type with bounty 0 pays nothing")
	_eq(int(e.get_stats(1)[&"kills"]), 8, "kills counted")
	_eq(int(e.get_stats(1)[&"weakpoint_kills"]), 1, "weakpoint kills counted")
	_eq(e.get_bb(2), S, "non-killer untouched without damage")
	# ---- bosses: never pay kill bounty or assists (only team_payout), even with bounty_credits given
	for bt in [&"hydra_pump", &"apollo_mech", &"gridiron_juggernaut", &"phantom_elliott", &"union_mainframe",
			&"carillon_overlord", &"boss_pete_omega", &"boss_anything_new", &"enemy_hydra_pump", &"Apollo_Mech"]:
		_check(Economy.is_boss_type(bt), "is_boss_type(%s)" % bt)
		_eq(Economy.base_bounty(bt, 500), 0, "base_bounty(%s, 500) is 0" % bt)
	_check(not Economy.is_boss_type(&"detour_dozer"), "dozer is not a boss")
	_check(not Economy.is_boss_type(&"enemy_star_stalker"), "star_stalker is not a boss")
	var eb = _mk([1, 2])
	var boss_node := Node3D.new()
	eb.on_damage_dealt(2, boss_node, 5000.0, false, Vector3.ZERO)
	eb.on_damage_dealt(1, boss_node, 5000.0, false, Vector3.ZERO)
	eb.on_enemy_killed(&"boss_pete_omega", 1, Vector3.ZERO, 500, true, boss_node)
	_eq(eb.get_bb(1), S, "boss kill pays killer nothing (bounty 500 ignored)")
	_eq(eb.get_bb(2), S, "boss kill pays no assist")
	_eq(int(eb.get_stats(2)[&"assists"]), 0, "boss kill counts no assist")
	_eq(int(eb.get_stats(1)[&"kills"]), 1, "boss kill still counted as a kill")
	_eq(eb.tracked_target_count(), 0, "boss damage track dropped")
	eb.on_enemy_killed(&"hydra_pump", 1, Vector3.ZERO, 25, false)
	_eq(eb.get_bb(1), S, "BossBase-style bounty 25 ignored")
	var flagged := Node3D.new()
	flagged.set_meta(&"is_boss", true)
	eb.on_damage_dealt(2, flagged, 100.0, false, Vector3.ZERO)
	eb.on_enemy_killed(&"mystery_big_guy", 1, Vector3.ZERO, 300, false, flagged)
	_eq(eb.get_bb(1), S, "is_boss meta: no kill bounty")
	_eq(eb.get_bb(2), S, "is_boss meta: no assist")
	eb.team_payout(&"boss")
	_eq(eb.get_bb(1), S + int(Economy.PAYOUTS[&"boss"]), "boss pays via team_payout")
	boss_node.free()
	flagged.free()
	# Table sanity
	var expected := {&"scooter": 4, &"delivery_bot": 10, &"spotlight_drone": 15, &"boiler_hound": 35, &"hotbox_mortar": 75,
		&"ta_bot": 45, &"detour_dozer": 90, &"groundskeeper": 30, &"sentry": 50, &"sniper": 40}
	var ok := true
	for k in expected.keys():
		if Economy.base_bounty(k) != expected[k]:
			ok = false
	_check(ok, "GDD §3 bounty table")

	# Player-count scaling: 1 player ×1.25, 5 players ×0.9
	var e1 = _mk([1])
	e1.on_enemy_killed(&"sentry", 1, Vector3.ZERO, 0, false)
	_eq(e1.get_bb(1) - S, _kr(50, false, 1), "solo bb_per_kill 1.25")
	var e5 = _mk([1, 2, 3, 4, 5])
	e5.on_enemy_killed(&"sentry", 1, Vector3.ZERO, 0, false)
	_eq(e5.get_bb(1) - S, _kr(50, false, 5), "5p bb_per_kill 0.9")
	_check(_kr(50, false, 1) > _kr(50, false, 5), "solo kill pays more than 5p kill")
	e5.player_count_override = 1
	var bb := e5.get_bb(2)
	e5.on_enemy_killed(&"sentry", 2, Vector3.ZERO, 0, false)
	_eq(e5.get_bb(2) - bb, _kr(50, false, 1), "player_count_override respected")

	# ---- assists
	e = _mk([1, 2, 3, 4])
	var target_a := 1001
	e.on_damage_dealt(1, target_a, 100.0, false, Vector3(10, 0, 10))
	e.on_damage_dealt(2, target_a, 30.0, false, Vector3(10, 0, 10))   # ≥25 dmg -> assist
	e.on_damage_dealt(3, target_a, 12.0, false, Vector3(10, 0, 10))   # 12/150=8% and <25 -> no assist
	e.on_damage_dealt(4, target_a, 8.0, false, Vector3(10, 0, 10))    # no
	var before := [e.get_bb(1), e.get_bb(2), e.get_bb(3), e.get_bb(4)]
	e.set_clock(103.0)
	e.on_enemy_killed(&"ta_bot", 1, Vector3(11, 0, 11), 0, false)    # within 4 m by position
	_eq(e.get_bb(1) - before[0], _kr(45, false, 4), "killer gets bounty (assist test)")
	_eq(e.get_bb(2) - before[1], _ar(45, 4), "assist 40% to peer with ≥25 dmg")
	_eq(e.get_bb(3) - before[2], 0, "no assist below 10%/25 dmg")
	_eq(e.get_bb(4) - before[3], 0, "no assist below threshold (2)")
	_eq(int(e.get_stats(2)[&"assists"]), 1, "assist stat")
	_eq(e.tracked_target_count(), 0, "track removed after kill")
	# ≥10% share with small absolute damage
	var t_b := 1002
	e.on_damage_dealt(1, t_b, 60.0, false, Vector3(40, 0, 0))
	e.on_damage_dealt(3, t_b, 10.0, false, Vector3(40, 0, 0))   # 10/70 = 14% -> assist
	bb = e.get_bb(3)
	e.on_enemy_killed(&"scooter", 1, Vector3(40, 0, 1), 0, false)
	_eq(e.get_bb(3) - bb, _ar(4, 4), "assist by ≥10% share")
	# Too far / too old -> no match
	e.on_damage_dealt(2, 1003, 100.0, false, Vector3(80, 0, 0))
	bb = e.get_bb(2)
	e.on_enemy_killed(&"sniper", 1, Vector3(90, 0, 0), 0, false)
	_eq(e.get_bb(2) - bb, 0, "no assist when kill pos > 4 m from damage")
	e.set_clock(120.0)
	e.on_enemy_killed(&"sniper", 1, Vector3(80, 0, 0), 0, false)
	_eq(e.get_bb(2) - bb, 0, "no assist when damage older than 10 s")
	# Object target matched by instance even if far away
	var node := Node3D.new()
	e.on_damage_dealt(3, node, 40.0, true, Vector3(0, 0, 500))
	bb = e.get_bb(3)
	e.on_enemy_killed(&"boiler_hound", 1, Vector3(0, 0, 0), 0, false, node)
	_eq(e.get_bb(3) - bb, _ar(35, 4), "assist matched by target instance")
	node.free()
	# Killer's own damage never makes them an assister; killer 0 still pays assists
	e.on_damage_dealt(2, 1004, 50.0, false, Vector3(5, 0, 5))
	bb = e.get_bb(2)
	e.on_enemy_killed(&"spotlight_drone", 0, Vector3(5, 0, 5), 0, false)
	_eq(e.get_bb(2) - bb, _ar(15, 4), "environment kill still pays assists")
	# Prefer track the killer damaged when two are in range
	e.on_damage_dealt(2, 2001, 50.0, false, Vector3(200, 0, 0))
	e.on_damage_dealt(1, 2002, 50.0, false, Vector3(202, 0, 0))
	e.on_damage_dealt(3, 2002, 40.0, false, Vector3(202, 0, 0))
	var b2 := e.get_bb(2)
	var b3 := e.get_bb(3)
	e.on_enemy_killed(&"sentry", 1, Vector3(200.5, 0, 0), 0, false)
	_check(e.get_bb(2) == b2 and e.get_bb(3) - b3 == _ar(50, 4), "kill matches the target the killer damaged")
	# TTL cleanup
	for i in 50:
		e.on_damage_dealt(1, 5000 + i, 5.0, false, Vector3(i * 10, 0, 0))
	_check(e.tracked_target_count() >= 50, "tracks added")
	e.set_clock(200.0)
	e.on_damage_dealt(1, 9999, 5.0, false, Vector3.ZERO)
	_eq(e.tracked_target_count(), 1, "stale tracks pruned after TTL")
	_check(float(e.get_stats(1)[&"damage_dealt"]) > 0.0, "damage_dealt stat")

	# ---- team payouts
	e = _mk([1, 2, 3])
	var amt: int = e.team_payout(&"objective")
	_eq(amt, int(Economy.PAYOUTS[&"objective"]), "team_payout returns per-player amount")
	_check(e.get_bb(1) == S + amt and e.get_bb(2) == S + amt and e.get_bb(3) == S + amt, "every player gets the full amount")
	_eq(int(e.get_stats(2)[&"objectives"]), 1, "objective stat")
	for k in [&"sector", &"rest_stop", &"raid", &"boss", &"no_down"]:
		var bb1 := e.get_bb(1)
		var got: int = e.team_payout(k)
		_check(got == int(Economy.PAYOUTS[k]) and e.get_bb(1) - bb1 == got, "payout key %s" % k)
	_eq(e.team_payout(&"bogus"), 0, "unknown payout key pays 0")
	_eq(e.team_payout(&"objective", 0.5), roundi(Economy.PAYOUTS[&"objective"] * 0.5), "payout multiplier")
	_check(int(e.get_stats(1)[&"by_reason"].get(&"sector", 0)) == int(Economy.PAYOUTS[&"sector"]), "by_reason tracks payout")
	var sq: int = e.on_squirrel_core(2, 2)
	_eq(sq, 2 * int(Economy.PAYOUTS[&"squirrel_core"]), "squirrel cores personal")
	_eq(int(e.get_stats(2)[&"squirrels"]), 2, "squirrel stat")
	_check(Economy.PAYOUTS.has(&"final_boss"), "final_boss key exists")

	# ---- spend
	e = _mk([1, 2])
	_check(not e.try_spend(1, S + 1, &"weapon"), "spend fails over balance")
	_eq(e.get_bb(1), S, "failed spend leaves balance")
	_check(e.try_spend(1, 100, &"perk"), "spend succeeds")
	_eq(e.get_bb(1), S - 100, "spend deducts")
	_eq(int(e.get_stats(1)[&"spent_total"]), 100, "spent_total")
	_check(not e.try_spend(1, -5, &"x"), "negative spend rejected")
	_check(not e.try_spend(77, 1, &"x"), "unknown peer cannot spend")
	_check(e.try_spend(1, 0, &"x"), "zero spend is a no-op success")

	# ---- transfer (Venmo)
	e = _mk([1, 2])
	e.add_bb(1, 500, &"test")
	_check(e.transfer(1, 2, 500), "transfer 500")
	_check(e.get_bb(1) == S and e.get_bb(2) == S + 500, "transfer moves BB")
	_check(not e.transfer(1, 2, S + 1), "transfer over balance fails")
	_check(not e.transfer(1, 1, 10), "self transfer fails")
	_check(not e.transfer(1, 2, 0), "zero transfer fails")
	_check(not e.transfer(1, 99, 10), "transfer to unknown peer fails")
	_check(e.transfer(1, 2, 37), "arbitrary positive amount accepted")
	_eq(int(e.get_stats(1)[&"transfers_out"]), 537, "transfers_out")
	_eq(int(e.get_stats(2)[&"transfers_in"]), 537, "transfers_in")
	_eq(int(e.get_stats(2)[&"earned_total"]), 0, "transfers are not earnings")
	var logged := false
	for l in e.get_log():
		if l.get(&"kind") == &"transfer" and int(l.get(&"amount")) == 500:
			logged = true
	_check(logged, "transfer logged")

	# ---- wipe penalty
	e = _mk([1, 2, 3])
	e.add_bb(1, 1000 - S, &"t")   # 1000
	e.try_spend(2, S, &"t")       # 0
	e.add_bb(3, 7 - S, &"t")      # 7
	e.apply_wipe_penalty(0.2)
	_eq(e.get_bb(1), 800, "wipe takes 20%")
	_eq(e.get_bb(2), 0, "wipe never negative")
	_eq(e.get_bb(3), 6, "wipe floors the penalty (7 -> take 1)")
	_eq(int(e.get_stats(1)[&"wipes_penalty"]), 200, "wipes_penalty stat")

	# ---- late join
	e = _mk([1, 2])
	e.add_bb(1, 1000 - S, &"t")
	e.add_bb(2, 2000 - S, &"t")
	var g: int = e.late_join_grant(3)
	_eq(g, 1200, "late join = 80% of team average (1500)")
	_eq(e.get_bb(3), 1200, "late joiner balance")
	_eq(int(e.get_stats(3)[&"earned_total"]), 0, "late join grant is not earnings")
	_eq(int(e.get_stats(3)[&"late_join"]), 1200, "late_join stat")

	# ---- stats / ledger
	e = _mk([1, 2])
	e.on_enemy_killed(&"scooter", 1, Vector3.ZERO, 0, true)
	e.team_payout(&"sector")
	var st: Dictionary = e.get_stats(1)
	for k in [&"earned_total", &"spent_total", &"by_reason", &"kills", &"weakpoint_kills", &"assists", &"objectives",
			&"damage_dealt", &"squirrels", &"transfers_in", &"transfers_out", &"wipes_penalty", &"balance"]:
		_check(st.has(k), "stats has %s" % k)
	_eq(int(st[&"earned_total"]), _kr(4, true, 2) + int(Economy.PAYOUTS[&"sector"]), "earned_total sums kills + payouts")
	_eq(e.get_ledger(), {1: e.get_bb(1), 2: e.get_bb(2)}, "ledger")
	_eq(e.get_all_stats().size(), 2, "all stats")
	_eq(e.add_bb(1, -100000, &"admin"), 0, "negative add clamps at 0")

	# ---- signals per change
	_signals.clear()
	e = _mk([1])
	e.add_bb(1, 50, &"x")
	e.try_spend(1, 20, &"y")
	_eq(_signals.size(), 3, "one balance_changed per change")
	_check(_signals[1][2] == 50 and _signals[2][2] == -20 and _signals[2][1] == S + 30, "signal carries delta and balance")

	# ---- mirroring helper
	var fake := Node.new()
	fake.set_script(_fake_player_script())
	fake.set(&"peer_id", 1)
	e.mirror_all([fake])
	_eq(int(fake.get(&"boiler_bucks")), e.get_bb(1), "mirror_all writes balance via add_boiler_bucks")
	fake.free()

	print("economy unit tests: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)


func _fake_player_script() -> GDScript:
	var s := GDScript.new()
	s.source_code = "extends Node\nvar peer_id := 0\nvar boiler_bucks := 0\nfunc add_boiler_bucks(d:int) -> void:\n\tboiler_bucks += d\n"
	s.reload()
	return s
