extends "res://tests/pve/combat/combat_test_base.gd"
## Bleed-out timing (35 / 25 / third down DEAD) and reset_sector_downs().


func _down(p: Node) -> void:
	dmg(p, 1000.0)
	await physics_frames(2)


func _revive_and_clear_invuln(p: Node, by: int) -> void:
	p.call("revive", by)
	await physics_frames(2)
	await advance([p], 2.2)


func _run() -> void:
	var a: Node = await spawn_player("1", Vector3(0, 0.5, 0))
	var b: Node = await spawn_player("2", Vector3(6, 0.5, 0))
	if a == null or b == null:
		return
	if not require_api(a, ["apply_damage", "revive", "respawn_at", "reset_sector_downs"]):
		return
	var pid := int(gv(a, "peer_id", 1))

	clear_sigs()
	await _down(a)
	check(life(a) == DOWNED, "down #1 -> DOWNED (%s)" % state_str(a))
	check(int(gv(a, "downs_this_sector", -1)) == 1, "downs_this_sector == 1 (%s)" % gv(a, "downs_this_sector"))
	check(approx(float(gv(a, "bleed_left", 0)), 35.0, 0.5), "bleed_left ~35 on first down (%s)" % gv(a, "bleed_left"))

	await advance([a, b], 20.0)
	var bl := float(gv(a, "bleed_left", 0))
	check(life(a) == DOWNED and bl > 13.0 and bl < 16.5, "after 20 s still DOWNED, bleed ~15 (%s)" % state_str(a))
	await advance([a, b], 16.0)
	check(life(a) == DEAD, "after 36 s total -> DEAD (%s)" % state_str(a))
	check(not a.is_in_group("player_alive"), "DEAD not in 'player_alive'")
	check(a.is_in_group("player"), "DEAD still in 'player'")
	check_sig("player_died", 1, "player_died emitted once for A", pid)
	check(life(b) == ALIVE, "B still ALIVE")
	check_sig("squad_wiped", 0, "no squad_wiped while B alive")

	# reset + respawn, then the down ladder 35 -> 25 -> DEAD
	a.call("reset_sector_downs")
	check(int(gv(a, "downs_this_sector", -1)) == 0, "reset_sector_downs -> 0 (%s)" % gv(a, "downs_this_sector"))
	a.call("respawn_at", Transform3D(Basis(), Vector3(0, 1, 0)))
	await physics_frames(3)
	await advance([a], 2.2)  # clear any spawn invuln
	check(life(a) == ALIVE, "respawned ALIVE")

	await _down(a)
	check(approx(float(gv(a, "bleed_left", 0)), 35.0, 0.5), "after reset: first down bleed ~35 (%s)" % gv(a, "bleed_left"))
	await _revive_and_clear_invuln(a, 2)
	check(life(a) == ALIVE, "revived between downs")

	await _down(a)
	check(life(a) == DOWNED, "down #2 -> DOWNED")
	check(int(gv(a, "downs_this_sector", -1)) == 2, "downs_this_sector == 2")
	check(approx(float(gv(a, "bleed_left", 0)), 25.0, 0.5), "second down bleed ~25 (%s)" % gv(a, "bleed_left"))
	await _revive_and_clear_invuln(a, 2)

	clear_sigs()
	await _down(a)
	check(life(a) == DEAD, "third down in sector -> DEAD immediately (%s)" % state_str(a))
	check_sig("player_died", 1, "player_died on third down", pid)

	# reset_sector_downs makes next down 35 again
	a.call("reset_sector_downs")
	a.call("respawn_at", Transform3D(Basis(), Vector3(0, 1, 0)))
	await physics_frames(3)
	await advance([a], 2.2)
	await _down(a)
	check(life(a) == DOWNED and approx(float(gv(a, "bleed_left", 0)), 35.0, 0.5), "after reset_sector_downs, next down is DOWNED w/ 35 s (%s)" % state_str(a))
