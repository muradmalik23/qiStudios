extends "res://tests/pve/combat/combat_test_base.gd"
## Solo: 2 Dining Dollars auto self-revive in 5 s at 35% hp; third down with none left -> DEAD.


func _run() -> void:
	var a: Node = await spawn_player("1", Vector3(0, 0.5, 0))
	if a == null:
		return
	if not require_api(a, ["apply_damage"]):
		return
	check(int(gv(a, "self_revives_left", -1)) == 2, "solo starts with 2 self revives (%s)" % gv(a, "self_revives_left"))

	for i in 2:
		var n := i + 1
		clear_sigs()
		if has_m(a, "reset_sector_downs"):
			a.call("reset_sector_downs")  # isolate Dining Dollars from the 3-downs rule
		dmg(a, 1000.0)
		await physics_frames(2)
		check(life(a) == DOWNED, "solo down #%d -> DOWNED (%s)" % [n, state_str(a)])
		check(bool(gv(a, "self_reviving", false)), "solo down #%d -> self_reviving true" % n)
		await advance([a], 3.0)
		check(life(a) == DOWNED, "solo down #%d: still DOWNED at 3 s (%s)" % [n, state_str(a)])
		await advance([a], 2.1)
		check(life(a) == ALIVE, "solo down #%d: ALIVE after 5.1 s (%s)" % [n, state_str(a)])
		check(approx(float(gv(a, "hp", 0)), 35.0, 0.01), "solo self-revive -> 35 hp (%s)" % gv(a, "hp"))
		check(int(gv(a, "self_revives_left", -1)) == 2 - n, "self_revives_left == %d (%s)" % [2 - n, gv(a, "self_revives_left")])
		check(not bool(gv(a, "self_reviving", true)), "self_reviving cleared")
		check_sig("player_revived", 1, "player_revived on self-revive #%d" % n, 1)
		check_sig("squad_wiped", 0, "no squad_wiped while self-reviving")
		await advance([a], 2.2)  # clear invuln

	clear_sigs()
	if has_m(a, "reset_sector_downs"):
		a.call("reset_sector_downs")
	dmg(a, 1000.0)
	await physics_frames(3)
	check(life(a) == DEAD, "solo down with 0 Dining Dollars -> DEAD (%s)" % state_str(a))
	check_sig("player_died", 1, "player_died emitted", 1)
	check(int(gv(a, "self_revives_left", -1)) == 0, "self_revives_left stays 0")

	# also: 3rd down in a sector rule shouldn't refund dollars; respawn keeps match charges
	if has_m(a, "respawn_at"):
		a.call("respawn_at", Transform3D(Basis(), Vector3(0, 1, 0)))
		await physics_frames(3)
		check(int(gv(a, "self_revives_left", -1)) == 0, "respawn does not refill per-match Dining Dollars (%s)" % gv(a, "self_revives_left"))
