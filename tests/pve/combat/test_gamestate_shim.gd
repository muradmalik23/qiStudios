extends "res://tests/pve/combat/combat_test_base.gd"
## GameState.apply_player_damage shim forwards to the local player (or at least never recurses / corrupts state).


func _run() -> void:
	var gs := root.get_node_or_null("GameState")
	if gs == null or not gs.has_method("apply_player_damage"):
		check(false, "GameState.apply_player_damage exists")
		return
	var a: Node = await spawn_player("1", Vector3(0, 0.5, 0))
	if a == null:
		return
	var sh0 := float(gv(a, "shield", 0))
	var hp0 := float(gv(a, "hp", 0))
	clear_sigs()
	gs.call("apply_player_damage", 30.0, Vector3.ZERO, false)
	await physics_frames(2)
	check(true, "apply_player_damage returned (no infinite recursion)")
	var sh1 := float(gv(a, "shield", 0))
	var hp1 := float(gv(a, "hp", 0))
	var forwarded := approx(sh1, sh0 - 30.0, 0.01) and approx(hp1, hp0, 0.01)
	if forwarded:
		check(true, "shim forwarded: player shield %.1f -> %.1f" % [sh0, sh1])
		check(approx(float(gs.get("armor")), sh1, 0.01), "GameState.armor mirrors player shield (%s)" % gs.get("armor"))
		var nhurt := sig_count("player_hurt")
		if nhurt >= 0:
			check(nhurt == 1, "player_hurt fired exactly once (not double-applied) (%d)" % nhurt)
	elif approx(sh1, sh0) and approx(hp1, hp0):
		info("shim not yet forwarding (player unchanged; GameState hp=%s armor=%s)" % [gs.get("hp"), gs.get("armor")])
	else:
		check(false, "shim applied unexpected damage to player: shield %.1f->%.1f hp %.1f->%.1f" % [sh0, sh1, hp0, hp1])

	gs.call("apply_player_damage", 1000.0, Vector3(1, 0, 0), true)
	await physics_frames(3)
	check(true, "large emp damage via shim returned")
	var hp2 := float(gv(a, "hp", 0))
	check(not (hp2 <= 0.0 and life(a) == ALIVE), "never hp 0 while ALIVE (%s)" % state_str(a))
	if forwarded:
		check(life(a) == DOWNED, "1000 dmg via shim downs the solo player (%s)" % state_str(a))

	if gs.has_method("heal_player") and has_m(a, "respawn_at"):
		a.call("respawn_at", Transform3D(Basis(), Vector3(0, 1, 0)))
		await physics_frames(2)
		await advance([a], 2.2)
		dmg(a, 80.0)
		var hpa := float(gv(a, "hp", 0))
		gs.call("heal_player", 10.0, 5.0)
		await physics_frames(1)
		if approx(float(gv(a, "hp", 0)), hpa + 10.0, 0.01):
			check(approx(float(gv(a, "shield", 0)), 5.0, 0.01), "heal_player forwards hp+armor (%s)" % state_str(a))
		else:
			info("heal_player not yet forwarding (player hp %s, expected %s)" % [gv(a, "hp"), hpa + 10.0])
