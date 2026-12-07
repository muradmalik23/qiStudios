extends "res://tests/pve/combat/combat_test_base.gd"
## revive(by_peer) direct path + proximity hold-Interact revive (1 reviver 4.0 s, 2 revivers 2.5 s).

var _input_api_used: String = ""


## Drive "interact held" on a player's Input node. Tries the APIs the lead may expose.
func set_interact(p: Node, held: bool) -> bool:
	var inp := p.get_node_or_null("Input")
	if inp == null:
		return false
	if inp.has_method("debug_set_buttons"):
		inp.call("debug_set_buttons", held)
		_input_api_used = "Input.debug_set_buttons(held)"
		return true
	if inp.has_method("debug_set_interact"):
		inp.call("debug_set_interact", held)
		_input_api_used = "Input.debug_set_interact(held)"
		return true
	if inp.has_method("set_debug_interact"):
		inp.call("set_debug_interact", held)
		_input_api_used = "Input.set_debug_interact(held)"
		return true
	for prop in ["interact_held", "interact"]:
		if prop in inp:
			inp.set(prop, held)
			_input_api_used = "Input.%s = held" % prop
			return true
	return false


func _down(p: Node) -> void:
	dmg(p, 1000.0)
	await physics_frames(2)


## Advance in 0.25 s slices, return max revive_progress seen on `downed`.
func advance_track(players: Array, downed: Node, seconds: float) -> float:
	var mx := float(gv(downed, "revive_progress", 0.0))
	var t := 0.0
	while t < seconds - 0.0001:
		var step := minf(0.25, seconds - t)
		await advance(players, step)
		t += step
		mx = maxf(mx, float(gv(downed, "revive_progress", 0.0)))
		if life(downed) == ALIVE:
			break
	return mx


func _run() -> void:
	var a: Node = await spawn_player("1", Vector3(0, 0.5, 0))
	var b: Node = await spawn_player("2", Vector3(8, 0.5, 0))
	if a == null or b == null:
		return
	if not require_api(a, ["apply_damage", "revive", "reset_sector_downs"]):
		return

	# ---- direct revive(by_peer)
	clear_sigs()
	await _down(a)
	check(life(a) == DOWNED, "A DOWNED (%s)" % state_str(a))
	a.call("revive", 2)
	await physics_frames(2)
	check(life(a) == ALIVE, "revive(2) -> ALIVE (%s)" % state_str(a))
	check(approx(float(gv(a, "hp", 0)), 35.0, 0.01), "revived at 35%% hp = 35 (%s)" % gv(a, "hp"))
	check(approx(float(gv(a, "invuln_left", 0)), 2.0, 0.15), "invuln_left ~2 (%s)" % gv(a, "invuln_left"))
	check(a.is_in_group("player_alive"), "revived back in 'player_alive'")
	check(int(gv(a, "last_reviver_peer", -1)) == 2, "last_reviver_peer == 2 (%s)" % gv(a, "last_reviver_peer"))
	check_sig("player_revived", 1, "player_revived emitted once", 1)
	if has_sig("player_revived") and sig_count("player_revived") > 0:
		var args: Array = sig_log["player_revived"][0]
		check(args.size() >= 2 and int(args[1]) == 2, "player_revived by_peer == 2 (%s)" % [args])
	var hp0 := float(gv(a, "hp", 0))
	var sh0 := float(gv(a, "shield", 0))
	dmg(a, 50.0)
	check(approx(float(gv(a, "hp", 0)), hp0) and approx(float(gv(a, "shield", 0)), sh0) and life(a) == ALIVE, "damage during invuln ignored (%s)" % state_str(a))
	await advance([a, b], 2.1)
	check(float(gv(a, "invuln_left", 1)) <= 0.001, "invuln expired after 2.1 s (%s)" % gv(a, "invuln_left"))
	dmg(a, 10.0)
	var lost := (hp0 + sh0) - (float(gv(a, "hp", 0)) + float(gv(a, "shield", 0)))
	check(approx(lost, 10.0, 0.01), "damage works after invuln (lost %.2f)" % lost)

	# ---- proximity hold revive, 1 reviver
	a.call("reset_sector_downs")
	(b as Node3D).global_position = (a as Node3D).global_position + Vector3(1.0, 0, 0)
	await physics_frames(4)
	await _down(a)
	check(life(a) == DOWNED, "A DOWNED again")
	if not set_interact(b, true):
		info("no Input interact debug API found on B's Input node; hold-revive tests skipped (lead: tell me the API)")
		return
	info("using %s" % _input_api_used)
	await physics_frames(4)
	var dist := (a as Node3D).global_position.distance_to((b as Node3D).global_position)
	check(dist < 2.5, "B within 2.5 m of A (%.2f m)" % dist)
	check(int(gv(a, "revivers", 0)) == 1, "A.revivers == 1 while B holds (%s)" % gv(a, "revivers"))
	check(int(gv(b, "reviving_peer", 0)) == int(gv(a, "peer_id", 1)), "B.reviving_peer == A.peer_id (%s)" % gv(b, "reviving_peer"))
	if has_m(b, "is_reviving"):
		check(bool(b.call("is_reviving")), "B.is_reviving() true")
	var mx := await advance_track([a, b], a, 3.0)
	check(life(a) == DOWNED, "after 3.0 s of 1-reviver hold still DOWNED (%s)" % state_str(a))
	var prog := float(gv(a, "revive_progress", 0))
	check(prog > 0.6 and prog < 0.85, "revive_progress ~0.75 at 3.0 s (%.3f)" % prog)
	mx = maxf(mx, await advance_track([a, b], a, 1.2))
	check(life(a) == ALIVE, "after ~4.1 s hold -> ALIVE (%s)" % state_str(a))
	check(mx >= 0.99 or life(a) == ALIVE, "revive_progress reached 1 (max seen %.3f)" % mx)
	check(int(gv(a, "last_reviver_peer", -1)) == int(gv(b, "peer_id", 2)), "last_reviver_peer == B.peer_id (%s)" % gv(a, "last_reviver_peer"))
	check(approx(float(gv(a, "hp", 0)), 35.0, 0.01), "hold-revive -> 35 hp (%s)" % gv(a, "hp"))
	set_interact(b, false)
	await physics_frames(3)
	check(int(gv(b, "reviving_peer", 0)) == 0, "B.reviving_peer back to 0 (%s)" % gv(b, "reviving_peer"))

	# ---- release interrupts / no progress without hold
	await advance([a, b], 2.2)
	a.call("reset_sector_downs")
	await _down(a)
	await advance([a, b], 1.0)
	check(float(gv(a, "revive_progress", 0)) < 0.01, "no progress without a reviver holding (%s)" % gv(a, "revive_progress"))

	# ---- two revivers -> 2.5 s
	var c: Node = await spawn_player("3", (a as Node3D).global_position + Vector3(-1.0, 0, 0))
	if c == null:
		return
	set_interact(b, true)
	set_interact(c, true)
	await physics_frames(4)
	check(int(gv(a, "revivers", 0)) == 2, "A.revivers == 2 with B and C holding (%s)" % gv(a, "revivers"))
	await advance_track([a, b, c], a, 2.0)
	check(life(a) == DOWNED, "2 revivers: still DOWNED at 2.0 s (%s)" % state_str(a))
	await advance_track([a, b, c], a, 0.75)
	check(life(a) == ALIVE, "2 revivers: ALIVE by ~2.75 s (%s)" % state_str(a))
	set_interact(b, false)
	set_interact(c, false)
