extends "res://tests/pve/combat/combat_test_base.gd"
## DOWNED crawl speed cap (<=1.6 m/s, no jump) and auto-respawn on sector "liberated".


func _measure_speed(p: Node3D, frames: int) -> float:
	var p0 := p.global_position
	await physics_frames(frames)
	var sim_t := float(frames) / float(Engine.physics_ticks_per_second)
	var d := Vector2(p.global_position.x - p0.x, p.global_position.z - p0.z).length()
	return d / sim_t


func _run() -> void:
	var a: Node = await spawn_player("1", Vector3(0, 0.5, 0))
	var b: Node = await spawn_player("2", Vector3(6, 0.5, 0))
	if a == null or b == null:
		return
	if not require_api(a, ["apply_damage", "set_move_input_override", "clear_move_input_override", "kill"]):
		return
	var a3 := a as Node3D
	var tps := Engine.physics_ticks_per_second

	# ---- sanity: ALIVE walk is fast (proves the override drives movement)
	a.call("set_move_input_override", Vector2(0, -1))
	await physics_frames(int(tps * 0.3))  # accelerate
	var walk := await _measure_speed(a3, int(tps * 0.5))
	check(walk > 3.0, "ALIVE walk via override moves > 3 m/s (%.2f)" % walk)
	a.call("clear_move_input_override")
	await physics_frames(int(tps * 0.3))

	# ---- DOWNED crawl
	dmg(a, 1000.0)
	await physics_frames(2)
	check(life(a) == DOWNED, "A DOWNED for crawl (%s)" % state_str(a))
	a.call("set_move_input_override", Vector2(0, -1), true)  # forward + sprint held
	await physics_frames(int(tps * 0.3))
	var crawl := await _measure_speed(a3, int(tps * 1.0))
	var hv := Vector2((a as CharacterBody3D).velocity.x, (a as CharacterBody3D).velocity.z).length()
	check(crawl <= 1.6, "DOWNED crawl speed <= 1.6 m/s even with sprint (%.2f m/s)" % crawl)
	check(hv <= 1.6, "DOWNED horizontal velocity <= 1.6 (%.2f)" % hv)
	check(crawl > 0.5, "DOWNED can still crawl (> 0.5 m/s) (%.2f)" % crawl)
	# jump attempt
	a.call("clear_move_input_override")
	await physics_frames(int(tps * 0.2))
	var y0 := a3.global_position.y
	var ymax := y0
	a.call("set_move_input_override", Vector2.ZERO, false, false, true)
	for i in int(tps * 0.6):
		await physics_frame
		ymax = maxf(ymax, a3.global_position.y)
	check(ymax - y0 < 0.1, "DOWNED cannot jump (rose %.3f m)" % (ymax - y0))
	a.call("clear_move_input_override")
	check(life(a) == DOWNED, "still DOWNED after crawl/jump test")

	# ---- auto-respawn on sector liberated
	var eb := eventbus()
	if eb == null or not eb.has_signal("sector_state_changed"):
		info("EventBus.sector_state_changed missing; auto-respawn test skipped")
		return
	# give B one down so we can see downs reset on the living teammate too
	if has_m(b, "revive"):
		dmg(b, 1000.0)
		await physics_frames(2)
		b.call("revive", 1)
		await advance([a, b], 2.2)
	check(int(gv(b, "downs_this_sector", 0)) == 1, "B has 1 down before liberation (%s)" % gv(b, "downs_this_sector"))
	a.call("kill")
	await physics_frames(2)
	check(life(a) == DEAD, "A DEAD before liberation")
	var c: Node = await spawn_player("3", Vector3(-6, 0.5, 0))
	dmg(c, 1000.0)
	await physics_frames(2)
	check(life(c) == DOWNED, "C DOWNED before liberation")

	clear_sigs()
	eb.emit_signal("sector_state_changed", &"s1", &"contested", 0.5)
	await physics_frames(4)
	check(life(a) == DEAD, "'contested' does not respawn A")

	eb.emit_signal("sector_state_changed", &"s1", &"liberated", 1.0)
	await physics_frames(6)
	check(life(a) == ALIVE, "liberated -> DEAD A auto-respawned ALIVE (%s)" % state_str(a))
	var d := a3.global_position.distance_to((b as Node3D).global_position)
	check(d < 3.0, "A respawned near living teammate B (%.2f m)" % d)
	check(approx(float(gv(a, "hp", 0)), float(gv(a, "max_hp", -1)), 0.01), "A full hp (%s)" % gv(a, "hp"))
	check(int(gv(a, "downs_this_sector", -1)) == 0, "A downs reset (%s)" % gv(a, "downs_this_sector"))
	check(int(gv(b, "downs_this_sector", -1)) == 0, "B downs reset (%s)" % gv(b, "downs_this_sector"))
	check(int(gv(c, "downs_this_sector", -1)) == 0, "C downs reset (%s)" % gv(c, "downs_this_sector"))
	check(life(c) == DOWNED, "DOWNED C is not auto-respawned (only DEAD players) (%s)" % life_name(c))
	check_sig("player_respawned", 1, "player_respawned once (A)", 1)
	check(a.is_in_group("player_alive"), "A back in player_alive")
