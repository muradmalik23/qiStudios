extends "res://tests/pve/combat/combat_test_base.gd"
## Damage, shield absorption, DOWNED transition, bleed shortening, legacy call order, GameState mirror.


func _run() -> void:
	var a: Node = await spawn_player("1", Vector3(0, 0.5, 0))
	var b: Node = await spawn_player("2", Vector3(4, 0.5, 0))
	if a == null or b == null:
		return
	if not require_api(a, ["apply_damage", "is_local"]):
		return
	check(a.is_in_group("player") and b.is_in_group("player"), "both players in group 'player'")
	check(a.is_in_group("player_alive"), "player starts in group 'player_alive'")
	check(life(a) == ALIVE, "starts ALIVE (%s)" % state_str(a))
	check(bool(a.call("is_local")), "node '1' is_local() offline")
	check(not bool(b.call("is_local")), "node '2' is NOT local offline")
	check(int(gv(a, "peer_id", -1)) == 1 and int(gv(b, "peer_id", -1)) == 2, "peer_id from node name (a=%s b=%s)" % [gv(a, "peer_id"), gv(b, "peer_id")])
	check(approx(float(gv(a, "max_hp", 0)), 100.0) and approx(float(gv(a, "hp", 0)), 100.0), "hp 100/100 (%s/%s)" % [gv(a, "hp"), gv(a, "max_hp")])
	check(approx(float(gv(a, "shield", 0)), 50.0), "shield starts 50 (%s)" % gv(a, "shield"))

	clear_sigs()
	var dealt := dmg(a, 30.0)
	check(approx(float(gv(a, "shield", -1)), 20.0) and approx(float(gv(a, "hp", -1)), 100.0), "30 dmg -> shield 20, hp 100 (%s)" % state_str(a))
	check(dealt >= 29.9 and dealt <= 30.1, "apply_damage returns dealt=30 (got %s)" % dealt)
	check_sig_at_least("player_hurt", 1, "player_hurt emitted for local player", 1)

	var gs := root.get_node_or_null("GameState")
	if gs:
		check(approx(float(gs.get("hp")), float(gv(a, "hp"))), "GameState.hp mirrors local hp (%s vs %s)" % [gs.get("hp"), gv(a, "hp")])
		check(approx(float(gs.get("armor")), float(gv(a, "shield"))), "GameState.armor mirrors local shield (%s vs %s)" % [gs.get("armor"), gv(a, "shield")])

	dmg(a, 50.0)
	check(approx(float(gv(a, "shield", -1)), 0.0) and approx(float(gv(a, "hp", -1)), 70.0), "50 dmg -> shield 0, hp 70 (%s)" % state_str(a))
	if gs:
		check(approx(float(gs.get("hp")), 70.0), "GameState.hp mirrors 70 (%s)" % gs.get("hp"))

	clear_sigs()
	dmg(a, 500.0)
	await physics_frames(3)
	check(life(a) == DOWNED, "overkill -> DOWNED (%s)" % state_str(a))
	check(float(gv(a, "hp", -1)) >= 0.0 and approx(float(gv(a, "hp", -1)), 0.0), "hp clamps to 0, not negative (%s)" % gv(a, "hp"))
	check(not a.is_in_group("player_alive"), "DOWNED removed from 'player_alive'")
	check(a.is_in_group("player"), "DOWNED still in 'player'")
	check(not bool(gv(a, "self_reviving", false)), "two-player match: no self-revive")
	check(approx(float(gv(a, "bleed_left", 0)), 35.0, 0.5), "bleed_left ~35 (%s)" % gv(a, "bleed_left"))
	check_sig("player_downed", 1, "player_downed emitted once", 1)
	if has_m(a, "is_downed"):
		check(bool(a.call("is_downed")), "is_downed() true")
	if has_m(a, "get_outgoing_damage_mult"):
		check(approx(float(a.call("get_outgoing_damage_mult")), 0.5), "outgoing dmg mult 0.5 while DOWNED")
	if has_m(a, "can_use_primary"):
		check(not bool(a.call("can_use_primary")), "can_use_primary() false while DOWNED")

	var bleed0 := float(gv(a, "bleed_left", 0))
	dmg(a, 20.0)
	var bleed1 := float(gv(a, "bleed_left", 0))
	check(bleed1 < bleed0 - 1.5 and bleed1 > bleed0 - 2.6, "20 dmg while DOWNED shortens bleed ~2 s (%.2f -> %.2f)" % [bleed0, bleed1])
	check(approx(float(gv(a, "hp", -1)), 0.0), "hp stays 0 while DOWNED (%s)" % gv(a, "hp"))
	check(life(a) == DOWNED, "still DOWNED after downed damage")

	# Legacy order on the alive player B: apply_damage(amount, hit_pos: Vector3, source, dmg_type, is_weakpoint)
	var argc := method_arg_count(b, "apply_damage")
	if argc < 5:
		check(false, "apply_damage accepts 5 args for legacy order (has %d)" % argc)
	else:
		var sh0 := float(gv(b, "shield", 0))
		b.call("apply_damage", 10.0, Vector3(4, 1, 1), null, &"kinetic", false)
		check(approx(float(gv(b, "shield", -1)), sh0 - 10.0) and approx(float(gv(b, "hp", -1)), 100.0), "legacy call order works (%s)" % state_str(b))
	check(life(b) == ALIVE, "B unaffected / ALIVE")
	# Non-local damage must not clobber GameState mirror
	if gs:
		check(approx(float(gs.get("hp")), 0.0), "GameState.hp still mirrors LOCAL (downed) player, not B (%s)" % gs.get("hp"))
