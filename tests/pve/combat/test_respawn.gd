extends "res://tests/pve/combat/combat_test_base.gd"
## respawn_at from DEAD; heal()/add_shield() clamping; heal is a no-op while DOWNED/DEAD.


func _run() -> void:
	var a: Node = await spawn_player("1", Vector3(0, 0.5, 0))
	var b: Node = await spawn_player("2", Vector3(5, 0.5, 0))
	if a == null or b == null:
		return
	if not require_api(a, ["apply_damage", "kill", "respawn_at", "heal", "add_shield"]):
		return

	a.call("kill")
	await physics_frames(3)
	check(life(a) == DEAD, "kill() -> DEAD (%s)" % state_str(a))
	# heal while DEAD
	var hp_dead := float(gv(a, "hp", 0))
	a.call("heal", 50.0)
	check(life(a) == DEAD and approx(float(gv(a, "hp", 0)), hp_dead), "heal no-op while DEAD (%s)" % state_str(a))

	clear_sigs()
	a.call("respawn_at", Transform3D(Basis(), Vector3(10, 1, 10)))
	await physics_frames(2)
	check(life(a) == ALIVE, "respawn_at -> ALIVE (%s)" % state_str(a))
	check(approx(float(gv(a, "hp", 0)), float(gv(a, "max_hp", -1)), 0.01), "hp == max_hp (%s/%s)" % [gv(a, "hp"), gv(a, "max_hp")])
	check(approx(float(gv(a, "shield", 0)), 50.0, 0.01), "shield 50 after respawn (%s)" % gv(a, "shield"))
	var gp: Vector3 = (a as Node3D).global_position
	check(gp.distance_to(Vector3(10, 1, 10)) < 0.35, "teleported to ~(10,1,10) (%s)" % gp)
	check(a.is_in_group("player_alive"), "back in 'player_alive'")
	var cs := a.get_node_or_null("CollisionShape3D") as CollisionShape3D
	check(cs != null and not cs.disabled, "CollisionShape3D enabled")
	check((a as CollisionObject3D).collision_layer != 0, "collision_layer non-zero (%d)" % (a as CollisionObject3D).collision_layer)
	check(float(gv(a, "bleed_left", 0)) <= 0.001 and float(gv(a, "revive_progress", 0)) <= 0.001, "bleed/revive state cleared")
	check_sig("player_respawned", 1, "player_respawned emitted", 1)
	if bool(a.call("is_local")) and has_m(a, "get_fp_camera"):
		var cam := a.call("get_fp_camera") as Camera3D
		check(cam != null and cam.current, "local FP camera is current after respawn")
	await physics_frames(20)
	gp = (a as Node3D).global_position
	check(gp.y > -0.5 and gp.y < 1.5 and Vector2(gp.x, gp.z).distance_to(Vector2(10, 10)) < 0.5, "stands on floor near spawn after 20 frames (%s)" % gp)

	# ---- heal / shield clamps
	await advance([a, b], 2.2)  # clear any spawn invuln
	dmg(a, 80.0)  # shield 50 -> 0, hp 100 -> 70
	check(approx(float(gv(a, "hp", 0)), 70.0, 0.01), "80 dmg -> hp 70 (%s)" % state_str(a))
	a.call("heal", 10.0)
	check(approx(float(gv(a, "hp", 0)), 80.0, 0.01), "heal 10 -> 80 (%s)" % gv(a, "hp"))
	a.call("heal", 500.0)
	check(approx(float(gv(a, "hp", 0)), float(gv(a, "max_hp", 100)), 0.01), "heal clamps to max_hp (%s)" % gv(a, "hp"))
	a.call("add_shield", 20.0)
	check(approx(float(gv(a, "shield", 0)), 20.0, 0.01), "add_shield 20 -> 20 (%s)" % gv(a, "shield"))
	a.call("add_shield", 5000.0)
	check(approx(float(gv(a, "shield", 0)), float(gv(a, "max_shield", -1)), 0.01), "add_shield clamps to max_shield (%s/%s)" % [gv(a, "shield"), gv(a, "max_shield")])
	a.call("heal", -50.0)
	check(approx(float(gv(a, "hp", 0)), float(gv(a, "max_hp", 100)), 0.01), "negative heal ignored (%s)" % gv(a, "hp"))

	# heal while DOWNED
	dmg(a, 5000.0)
	await physics_frames(2)
	check(life(a) == DOWNED, "DOWNED for heal test")
	a.call("heal", 50.0)
	check(life(a) == DOWNED and approx(float(gv(a, "hp", -1)), 0.0), "heal no-op while DOWNED (%s)" % state_str(a))
	# respawn from DOWNED also works
	a.call("respawn_at", Transform3D(Basis(), Vector3(-5, 1, 0)))
	await physics_frames(2)
	check(life(a) == ALIVE and approx(float(gv(a, "hp", 0)), 100.0, 0.01), "respawn_at from DOWNED -> ALIVE full hp (%s)" % state_str(a))
