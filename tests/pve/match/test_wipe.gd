extends SceneTree
## Squad-wipe handling: sector wipe (penalty, respawn, objective reset, grace) and boss wipes
## (one "Retake the Exam" in every mode, Dead Week included; the second boss wipe fails the run).
##   Godot --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_wipe.gd

const Kit := preload("res://tests/pve/match/fakes/MatchTestKit.gd")

var kit: Kit


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	await process_frame
	kit = Kit.new(self)
	kit.watch_bus()
	print("=== sector wipe ===")
	await _sector_wipe()
	await kit.teardown_world()
	print("=== sector wipe without RestStopSystem ===")
	await _sector_wipe_no_rss()
	await kit.teardown_world()
	print("=== boss wipe, full mode, fallback boss ===")
	await _boss_wipe(&"full", {"force_fallback_boss": true})
	await kit.teardown_world()
	print("=== boss wipe, full mode, real BossEncounter ===")
	await _boss_wipe(&"full", {})
	await kit.teardown_world()
	print("=== boss wipe, dead mode, fallback boss ===")
	await _boss_wipe(&"dead", {"force_fallback_boss": true})
	await kit.teardown_world()
	print("=== boss wipe, dead mode, real BossEncounter ===")
	await _boss_wipe(&"dead", {})
	await kit.teardown_world()
	print("test_wipe: %d checks passed, %d failed" % [kit.passes, kit.fails])
	if kit.fails == 0:
		print("PASS: test_wipe")
	quit(1 if kit.fails > 0 else 0)


func _start(n: int, mode: StringName, opts: Dictionary) -> Node:
	opts["skip_intro"] = true
	var m: Node = kit.setup(n, mode, 9001, opts)
	kit.mount()
	kit.run(0.2)
	return m


func _down_all() -> void:
	for p: Node in kit.players:
		p.set(&"life_state", 2)


func _count_ann(prefix: String) -> int:
	var c: int = 0
	for e: Array in kit.bus_log:
		if e[0] == &"announcer_line" and String(e[1][0]).begins_with(prefix):
			c += 1
	return c


func _sector_wipe() -> void:
	var m: Node = _start(2, &"full", {})
	kit.check(kit.state() == &"sector", "skip_intro -> sector")
	kit.run(1.5)  # let Match find Systems/RestStops
	var sec: Node = m.call(&"_current_sector")
	var objs: Array = m.call(&"_sector_objectives", sec)
	kit.check(objs.size() >= 2, "sector has >= 2 objectives")
	m.call(&"debug_complete_objective")
	kit.run(0.2)
	var first: Node = objs[0]
	kit.check(bool(first.call(&"is_complete")), "objective 1 complete before the wipe")
	var ao: Node = m.call(&"get_active_objective")
	kit.check(ao != null and ao != first, "objective 2 active")
	if ao != null:
		ao.call(&"set_progress", 0.5)
	for p: Node in kit.players:
		m.call(&"add_bb", int(p.get(&"peer_id")), 700, &"admin")
	var before: Dictionary = {}
	for p: Node in kit.players:
		before[int(p.get(&"peer_id"))] = int(m.call(&"get_bb", int(p.get(&"peer_id"))))
	var ann_before: int = _count_ann("")
	var wipe_lines_before: int = kit.bus_log.size()
	_down_all()
	kit.emit(&"squad_wiped", [])
	for pid: int in before.keys():
		var want: int = before[pid] - int(floor(before[pid] * 0.2))
		var got: int = int(m.call(&"get_bb", pid))
		kit.check(absi(got - want) <= 1, "peer %d BB %d -> %d (want ~%d, -20%%)" % [pid, before[pid], got, want])
	kit.check(bool(first.call(&"is_complete")), "completed objective stays done after the wipe")
	if ao != null:
		kit.check(float(ao.get(&"progress")) == 0.0, "active objective progress reset (got %.2f)" % float(ao.get(&"progress")))
	kit.run(1.0)
	var mid_bb: Dictionary = {}
	for pid: int in before.keys():
		mid_bb[pid] = int(m.call(&"get_bb", pid))
	kit.emit(&"squad_wiped", [])
	for pid: int in before.keys():
		kit.check(int(m.call(&"get_bb", pid)) == mid_bb[pid], "peer %d: second squad_wiped within grace not penalized" % pid)
	for p: Node in kit.players:
		kit.check((p.get(&"respawns") as Array).is_empty(), "peer %d not respawned before the 4 s delay" % p.get(&"peer_id"))
	kit.run(3.2)
	# Announcer lines are queued with a 3.5 s minimum gap, so check after the respawn delay.
	kit.check(_count_ann("") > ann_before, "announcer line played on wipe")
	var wipe_line: String = ""
	for i: int in range(wipe_lines_before, kit.bus_log.size()):
		if kit.bus_log[i][0] == &"announcer_line" and String(kit.bus_log[i][1][0]).contains("wipe"):
			wipe_line = "%s: %s" % [kit.bus_log[i][1][0], kit.bus_log[i][1][1]]
	kit.check(wipe_line != "", "squad-wipe announcer line played (queued, within 4.2 s)")
	kit.info("wipe announcer line -> %s" % wipe_line)
	var pos: Array = []
	for p: Node in kit.players:
		var rs: Array = p.get(&"respawns")
		kit.check(rs.size() == 1, "peer %d respawned once after ~4 s (got %d)" % [p.get(&"peer_id"), rs.size()])
		if not rs.is_empty():
			pos.append((rs[0] as Transform3D).origin)
		kit.check(int(p.get(&"sector_down_resets")) >= 2, "peer %d reset_sector_downs() after the wipe" % p.get(&"peer_id"))
	kit.check(not (kit.rss.get(&"respawn_queries") as Array).is_empty(), "RestStopSystem.get_respawn_transform() queried")
	if pos.size() == 2:
		var rp: Vector3 = kit.rss.get(&"respawn_point")
		kit.check(Vector2(pos[0].x - rp.x, pos[0].z - rp.z).length() < 3.0, "respawned at the rest stop point %s (got %s)" % [rp, pos[0]])
		kit.check(absf((pos[0] as Vector3).distance_to(pos[1]) - 2.0) < 0.05, "players spread 2 m apart (%.2f)" % (pos[0] as Vector3).distance_to(pos[1]))
	kit.check(kit.state() == &"sector" and kit.phase() == &"active", "still in the sector after the wipe")
	# After grace, a new wipe penalizes again.
	kit.run(4.0)
	var b2: int = int(m.call(&"get_bb", 1))
	kit.emit(&"squad_wiped", [])
	kit.check(int(m.call(&"get_bb", 1)) < b2, "a wipe after the grace window is penalized again")
	kit.run(5.0)
	kit.check(kit.complete_sector(), "sector still completable after wipes")


func _sector_wipe_no_rss() -> void:
	var m: Node = _start(1, &"short", {})
	kit.rss.free()
	kit.rss = null
	kit.run(1.5)
	_down_all()
	kit.emit(&"squad_wiped", [])
	kit.run(4.2)
	var p: Node = kit.players[0]
	var rs: Array = p.get(&"respawns")
	kit.check(rs.size() == 1, "respawned without a RestStopSystem")
	if not rs.is_empty():
		var sid: StringName = m.call(&"get_current_sector_id")
		var def: Dictionary = m.call(&"get_sector_def", sid)
		var want: Vector3 = def.get("drop_point", m.call(&"get_hub_position"))
		var got: Vector3 = (rs[0] as Transform3D).origin
		kit.check(Vector2(got.x - want.x, got.z - want.z).length() < 0.5, "fallback respawn at drop_point/hub %s (got %s)" % [want, got])


func _advance_to_boss(m: Node, n: int) -> bool:
	var guard: int = 0
	while guard < 200:
		guard += 1
		if kit.state() == &"boss" and kit.phase() == &"active":
			return true
		if kit.state() != &"sector":
			return false
		if kit.phase() == &"breather":
			for i: int in n:
				m.call(&"debug_vote_skip", i + 1)
			kit.run(0.2)
		else:
			kit.complete_sector()
	return false


func _boss_wipe(mode: StringName, opts: Dictionary) -> void:
	var n: int = 2
	var m: Node = _start(n, mode, opts)
	kit.check(_advance_to_boss(m, n), "%s: reached the mid boss" % mode)
	kit.run(1.0)
	var bid: StringName = StringName(str((m.call(&"get_current_step") as Dictionary).get("id", "")))
	var bnode: Node = null
	for e: Dictionary in kit.api.get(&"spawned"):
		if e["type"] == bid and is_instance_valid(e["node"]):
			bnode = e["node"]
	kit.check(bnode != null, "boss %s node spawned" % bid)
	if bnode != null:
		bnode.call(&"take_damage", 1000.0)
		kit.emit(&"damage_dealt", [1, bnode, 1000.0, false, Vector3.ZERO])
	var hp_before: float = float(bnode.get(&"hp")) if bnode != null else 0.0
	_down_all()
	kit.emit(&"squad_wiped", [])
	kit.run(0.1)
	kit.check(kit.state() == &"boss", "%s mode: first boss wipe -> Retake the Exam (state %s)" % [mode, kit.state()])
	if bnode != null and is_instance_valid(bnode):
		var healed: float = float(bnode.get(&"hp")) - hp_before
		kit.info("boss healed by %.0f (damage dealt 1000)" % healed)
		kit.check(absf(healed - 500.0) < 1.0, "boss healed by 50%% of damage dealt (got %.0f)" % healed)
	kit.run(4.2)
	var arena: Vector3 = (m.call(&"get_boss_arena_info") as Dictionary).get("pos", Vector3.ZERO)
	for p: Node in kit.players:
		var rs: Array = p.get(&"respawns")
		kit.check(rs.size() >= 1, "peer %d respawned for the retake" % p.get(&"peer_id"))
		if not rs.is_empty():
			var o: Vector3 = (rs[rs.size() - 1] as Transform3D).origin
			var d: float = Vector2(o.x - arena.x, o.z - arena.z).length()
			kit.info("peer %d retake respawn %.1f m from the arena centre" % [p.get(&"peer_id"), d])
			kit.check(d > 10.0 and d < 60.0, "retake respawn at the arena edge (%.1f m)" % d)
	kit.run(4.0)
	_down_all()
	kit.emit(&"squad_wiped", [])
	kit.run(0.1)
	kit.check(kit.state() == &"failed", "second boss wipe -> failed (got %s)" % kit.state())
	kit.run(4.5)
	kit.check(kit.state() == &"results", "failed -> results")
	var res: Dictionary = m.call(&"get_results")
	kit.check(str(res.get("outcome")) == "defeat", "%s: outcome defeat after the 2nd wipe (got %s)" % [mode, res.get("outcome")])
	var res2: Dictionary = m.call(&"get_results")
	kit.check(str(res2.get("outcome")) == "defeat", "outcome defeat")
	kit.check(int(res2.get("sectors_liberated", -1)) == 2, "2 sectors liberated recorded on defeat (got %s)" % res2.get("sectors_liberated"))
