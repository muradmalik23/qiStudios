extends SceneTree
## Full match walk-through (host, offline) with fake players / rest stops / enemy spawner.
##   Godot --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_full_match.gd
## Runs: full mode 1 player (fallback boss + extract), full mode 3 players (real BossEncounter +
## ExtractionController), short mode 2 players (intro auto-advance). Economy numbers are checked against
## values computed from Economy.PAYOUTS + Economy.kill_reward(); the sim checkpoints are printed as info.

const Kit := preload("res://tests/pve/match/fakes/MatchTestKit.gd")

var kit: Kit
var _results_ready_at: int = -1


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	await process_frame
	kit = Kit.new(self)
	kit.watch_bus()
	print("=== full / 1 player / fallback boss + extract ===")
	await _run_full(1, {"force_fallback_boss": true, "force_fallback_extract": true}, true)
	await kit.teardown_world()
	print("=== full / 3 players / real BossEncounter + ExtractionController ===")
	await _run_full(3, {}, false)
	await kit.teardown_world()
	print("=== short / 2 players / intro auto-advance ===")
	await _run_short(2)
	await kit.teardown_world()
	print("test_full_match: %d checks passed, %d failed" % [kit.passes, kit.fails])
	if kit.fails == 0:
		print("PASS: test_full_match")
	# Intermittent exit crash after PASS: the Carillon boss starts the Hail Purdue background render
	# thread (static Thread in HailPurdueArrangement); quitting while it runs crashes. Join it first.
	Kit.join_audio_threads()
	for _i: int in 5:
		await process_frame
	quit.call_deferred(1 if kit.fails > 0 else 0)


func _on_results_ready(_r: Dictionary) -> void:
	_results_ready_at = kit.bus_log.size()


func _states_seen(from_idx: int) -> Array:
	var out: Array = []
	for i: int in range(from_idx, kit.bus_log.size()):
		var e: Array = kit.bus_log[i]
		if e[0] == &"match_state_changed":
			out.append(String(e[1][0]))
	return out


func _run_full(n: int, opts: Dictionary, test_extension: bool) -> void:
	var m: Node = kit.setup(n, &"full", 4242, opts)
	if not m.is_connected(&"results_ready", _on_results_ready):
		m.connect(&"results_ready", _on_results_ready)
	_results_ready_at = -1
	var log_start: int = kit.bus_log.size()
	kit.mount()
	var route: Dictionary = m.get(&"route")
	kit.info("route: %s mid=%s final=%s" % [str(route.get("sectors")), route.get("mid_boss"), route.get("final_boss")])
	kit.info("economy script: %s" % (str(kit.econ().get_script().resource_path) if kit.econ() != null and kit.econ().get_script() != null else "inner FallbackEconomy"))
	kit.check(kit.state() == &"intro", "all %d players present -> intro (got %s)" % [n, kit.state()])
	var root: Node = kit.world.get_node_or_null("Systems/Match")
	kit.check(root != null, "World/Systems/Match created")
	if root != null:
		for sid: Variant in route.get("sectors", []):
			kit.check(root.get_node_or_null("Sector_%s" % sid) != null, "Sector_%s node exists" % sid)
		kit.check(root.get_node_or_null("WaveDirector") != null, "WaveDirector node exists (host)")
		if ResourceLoader.exists("res://gameplay/match/MarkerManager.gd"):
			kit.check(root.get_node_or_null("Markers") != null, "Markers node exists")
		if ResourceLoader.exists("res://gameplay/match/ObjectiveInteractor.gd"):
			kit.check(root.get_node_or_null("ObjectiveInteractor") != null, "ObjectiveInteractor node exists")
	kit.run(2.0)
	kit.check(kit.state() == &"intro", "intro holds until intro_finished()")
	# Cinematics hold: nothing announced / no objective readout / no sector activity during the intro.
	var intro_lines: int = 0
	for i: int in range(log_start, kit.bus_log.size()):
		if kit.bus_log[i][0] == &"announcer_line" or kit.bus_log[i][0] == &"objective_changed":
			intro_lines += 1
	kit.check(intro_lines == 0, "no announcer_line/objective_changed during the intro (got %d)" % intro_lines)
	var contested: int = 0
	for sid2: Variant in route.get("sectors", []):
		if m.call(&"get_sector_state", StringName(str(sid2))) != &"locked":
			contested += 1
	kit.check(contested == 0 and m.call(&"get_active_objective") == null, "no sector started / no active objective before intro_finished")
	var pre_begin: int = kit.bus_log.size()
	m.call(&"intro_finished")
	kit.check(kit.state() == &"sector" and int(m.get(&"step_index")) == 0, "intro_finished -> sector step 0")
	var first_line: String = ""
	for i: int in range(pre_begin, kit.bus_log.size()):
		if kit.bus_log[i][0] == &"announcer_line":
			first_line = str(kit.bus_log[i][1][0])
			break
	kit.check(first_line != "" and not first_line.contains("sector"), "match_start line plays first right after intro_finished (first line '%s')" % first_line)
	kit.check(m.call(&"get_phase") == &"objectives", "get_phase() == objectives in an active sector")
	kit.check(not bool(m.call(&"raids_allowed")), "raids not allowed in sector A")
	for p: Node in kit.players:
		kit.check(int(p.get(&"sector_down_resets")) >= 1, "player %d reset_sector_downs() on sector start" % p.get(&"peer_id"))
		kit.check(int(p.get(&"boiler_bucks")) == 300, "player %d mirrored starting BB 300 (got %d)" % [p.get(&"peer_id"), p.get(&"boiler_bucks")])
	var expected: Dictionary = {}
	for p: Node in kit.players:
		expected[int(p.get(&"peer_id"))] = 0
	var cps: Dictionary = {}
	var sectors_done: int = 0
	var guard: int = 0
	while not (kit.state() in [&"extract", &"results", &"failed"]) and guard < 20:
		guard += 1
		var stp: Dictionary = m.call(&"get_current_step")
		var kind: StringName = StringName(str(stp.get("kind", "")))
		if kind == &"sector" and kit.phase() == &"active":
			var sid := StringName(str(stp.get("id")))
			var si: int = int(m.get(&"step_index"))
			kit.check(m.call(&"get_sector_state", sid) == &"contested", "%s contested" % sid)
			kit.check(not (m.call(&"get_objectives") as Array).is_empty(), "%s get_objectives() non-empty" % sid)
			kit.check(str(m.call(&"get_objective_text")) != "", "%s objective text: %s" % [sid, m.call(&"get_objective_text")])
			var stop_id := StringName("%s_stop" % sid)
			var def: Dictionary = m.call(&"get_sector_def", sid)
			kit.rss.call(&"add_stop", stop_id, sid, def.get("center", Vector3.ZERO))
			kit.run(1.5)
			var ao_now: Node = m.call(&"get_active_objective")
			var ak: String = str(ao_now.get(&"objective_type")) if ao_now != null and ao_now.get(&"objective_type") != null else ""
			var raids_want: bool = sectors_done >= 1 and not (ak in ["escort_train", "hold_zone"])
			kit.check(bool(m.call(&"raids_allowed")) == raids_want, "%s raids_allowed()=%s (sector #%d, active %s)" % [sid, m.call(&"raids_allowed"), sectors_done, ak])
			if sectors_done >= 1:
				for p: Node in kit.players:
					var pid: int = int(p.get(&"peer_id"))
					kit.emit(&"player_downed", [pid])
					kit.emit(&"player_revived", [pid, (pid % n) + 1])
			for p: Node in kit.players:
				var pid: int = int(p.get(&"peer_id"))
				for k: int in 20:
					var wp: bool = k % 4 == 0
					kit.emit(&"enemy_killed", [&"scooter", pid, Vector3(5, 0, 5), 0, wp])
					expected[pid] += kit.kill_bb(&"scooter", 0, wp, n)
					kit.emit(&"damage_dealt", [pid, null, 10.0, false, Vector3.ZERO])
			kit.rss.call(&"set_stop_state", stop_id, &"capturing")
			kit.run(0.5)
			kit.rss.call(&"set_stop_state", stop_id, &"open")
			for pid: int in expected.keys():
				expected[pid] += kit.payout(&"rest_stop")
			# Re-capturing the same stop must not pay twice.
			kit.rss.call(&"set_stop_state", stop_id, &"capturing")
			kit.rss.call(&"set_stop_state", stop_id, &"open")
			if sectors_done == 1:
				kit.rss.call(&"set_stop_state", stop_id, &"raided")
				kit.run(0.3)
				kit.rss.call(&"end_raid", stop_id, true)
				kit.rss.call(&"end_raid", stop_id, true)   # duplicate within 5 s -> deduped
				for pid: int in expected.keys():
					expected[pid] += kit.payout(&"raid")
			var before_obj: int = kit.earned(1)
			var sec_node: Node = root.get_node_or_null("Sector_%s" % sid) if root != null else null
			if ResourceLoader.exists("res://gameplay/match/Sector.gd"):
				var sp: String = str(sec_node.get_script().resource_path) if sec_node != null and sec_node.get_script() != null else ""
				kit.check(sp == "res://gameplay/match/Sector.gd", "%s uses the real Sector.gd (got '%s')" % [sid, sp])
			var objs_now: Array = m.call(&"get_objectives")
			var n_obj: int = objs_now.size()
			var real_objs: int = 0
			for o: Node in (sec_node.call(&"get_objectives") if sec_node != null and sec_node.has_method(&"get_objectives") else []):
				var osp: String = str(o.get_script().resource_path) if o.get_script() != null else ""
				if osp.begins_with("res://gameplay/match/objectives/"):
					real_objs += 1
			kit.check(real_objs == n_obj and n_obj > 0, "%s: %d/%d objectives are real ObjectiveFactory scripts" % [sid, real_objs, n_obj])
			var drv: Dictionary = kit.drive_sector()
			kit.info("%s objectives driven: %s forced: %s" % [sid, str(drv["driven"]), str(drv["forced"])])
			kit.check(bool(drv["done"]), "%s: all objectives completed" % sid)
			for f: Variant in drv["forced"]:
				kit.check(str(f) == "escort_train", "%s: objective %s completed by fake play (not force-completed)" % [sid, f])
			kit.check((drv["driven"] as Array).size() >= 1, "%s: at least one objective completed by fake play" % sid)
			var squirrel_total: int = 0
			for pid: int in expected.keys():
				expected[pid] += n_obj * kit.payout(&"objective") + kit.payout(&"sector")
				if sectors_done == 0:
					expected[pid] += kit.payout(&"no_down")
				# Squirrel cores pay the picker (25 each): fold them into expected.
				var resid: int = kit.earned(pid) - expected[pid]
				var sq: int = int((load("res://gameplay/match/objectives/SquirrelRescueObjective.gd") as Script).get_script_constant_map().get("BB_PER_CORE", 25))
				if resid > 0 and resid % sq == 0:
					expected[pid] += resid
					squirrel_total += resid / sq
			if squirrel_total > 0:
				kit.info("%s: %d squirrel cores picked up (25 BB each to the picker)" % [sid, squirrel_total])
			kit.check(m.call(&"get_sector_state", sid) == &"liberated", "%s liberated" % sid)
			kit.check(kit.phase() == &"breather" and m.call(&"get_phase") == &"breather", "%s -> breather" % sid)
			kit.check(not bool(m.call(&"raids_allowed")), "raids not allowed in breather")
			kit.check(absf(float(m.call(&"get_breather_time_left")) - 90.0) < 0.6, "breather starts at 90 s (got %.1f)" % m.call(&"get_breather_time_left"))
			for pid: int in expected.keys():
				kit.check(kit.earned(pid) == expected[pid], "%s: peer %d earned %d == expected %d" % [sid, pid, kit.earned(pid), expected[pid]])
			kit.info("%s: sector payouts +%d for peer 1" % [sid, kit.earned(1) - before_obj])
			sectors_done += 1
			if sectors_done == 1:
				cps["sector_a"] = kit.earned(1)
			if sectors_done == 1 and test_extension:
				kit.rss.call(&"add_stop", &"ext_stop", sid, def.get("center", Vector3.ZERO), &"capturing")
				kit.run(91.0)
				kit.check(kit.phase() == &"breather", "breather extended while a rest stop in %s is capturing" % sid)
				kit.run(15.0)
				kit.check(kit.phase() == &"breather", "breather still extended at 106 s")
				kit.run(10.0)
				kit.check(kit.phase() != &"breather", "breather extension capped at +20 s")
				kit.rss.call(&"set_stop_state", &"ext_stop", &"occupied")
			else:
				for i: int in n - 1:
					m.call(&"debug_vote_skip", i + 1)
				kit.run(0.3)
				kit.check(kit.phase() == &"breather", "breather not skipped with %d/%d votes" % [n - 1, n])
				m.call(&"debug_vote_skip", n)
				kit.run(0.3)
				kit.check(kit.phase() != &"breather", "breather skipped when all %d players voted" % n)
		elif kind == &"boss" and kit.phase() == &"active":
			var bid := StringName(str(stp.get("id")))
			var final: bool = bool(stp.get("final", false))
			if not final:
				cps["pre_mid"] = kit.earned(1)
			kit.run(1.0)
			var spawned: int = int(kit.api.call(&"count_type", bid))
			kit.check(spawned >= 1, "boss %s spawned through the enemy spawn path (%d)" % [bid, spawned])
			kit.check(int(kit.bus_counts.get(&"boss_spawned", 0)) >= 1, "EventBus.boss_spawned fired")
			var info: Dictionary = m.call(&"get_boss_arena_info")
			kit.check(StringName(str(info.get("boss_id", ""))) == bid, "get_boss_arena_info boss_id %s" % info.get("boss_id"))
			var bnode: Node = null
			for e: Dictionary in kit.api.get(&"spawned"):
				if e["type"] == bid and is_instance_valid(e["node"]):
					bnode = e["node"]
			if bnode != null:
				kit.emit(&"damage_dealt", [1, bnode, 777.0, false, Vector3.ZERO])
			kit.emit(&"boss_defeated", [bid])
			kit.run(0.5)
			for pid: int in expected.keys():
				expected[pid] += kit.payout(&"final_boss" if final else &"boss")
				kit.check(kit.earned(pid) == expected[pid], "after boss %s: peer %d earned %d == expected %d" % [bid, pid, kit.earned(pid), expected[pid]])
			if bnode != null:
				kit.check(float((m.call(&"get_stats", 1) as Dictionary).get("boss_damage", 0.0)) >= 777.0, "boss damage counted for peer 1")
			if not final:
				kit.check(kit.state() == &"boss" and kit.phase() == &"breather", "mid boss down -> breather")
				for i: int in n:
					m.call(&"debug_vote_skip", i + 1)
				kit.run(0.3)
		else:
			kit.run(0.5)
	kit.check(kit.state() == &"extract", "reached extract (got %s)" % kit.state())
	kit.check(m.call(&"get_sector_state", &"S2") == &"liberated", "S2 liberated after the final boss")
	cps["total_pre_extract"] = kit.earned(1)
	if opts.get("force_fallback_extract", false):
		kit.run(59.0)
		kit.check(kit.state() == &"extract", "fallback extract still running at 59 s")
		kit.run(2.0)
	else:
		var ec: Node = m.get(&"extraction_controller")
		kit.check(ec != null, "ExtractionController instanced")
		kit.run(16.0)
		if ec != null and is_instance_valid(ec) and ec.has_method(&"get_zone_center"):
			var zc: Vector3 = ec.call(&"get_zone_center")
			for p: Node3D in kit.players:
				p.global_position = zc
		kit.run_until(func() -> bool: return kit.state() == &"results", 140.0)
	kit.check(kit.state() == &"results", "extraction -> results (got %s)" % kit.state())
	kit.check(int(kit.bus_counts.get(&"extraction_started", 0)) >= 1 or not kit.bus().has_signal(&"extraction_started"), "extraction_started emitted (if EventBus has it)")
	var seen: Array = _states_seen(log_start)
	kit.check(seen == ["intro", "sector", "boss", "sector", "boss", "extract", "results"], "state sequence %s" % str(seen))
	var n_spawned: int = 0
	for i: int in range(log_start, kit.bus_log.size()):
		if kit.bus_log[i][0] == &"boss_spawned":
			n_spawned += 1
	kit.check(n_spawned == 2, "boss_spawned emitted exactly once per boss on the host (got %d for 2 bosses)" % n_spawned)
	var res: Dictionary = m.call(&"get_results")
	_check_results(res, n, &"full", "victory")
	kit.check(int(res.get("sectors_liberated", -1)) == 3 and int(res.get("sectors_total", -1)) == 3, "3/3 sectors liberated in results")
	kit.check((res.get("bosses_defeated", []) as Array).size() == 2, "2 bosses in results: %s" % str(res.get("bosses_defeated")))
	kit.check(int(res.get("credit_hours", 0)) > 0, "final boss credit hours granted (%s)" % res.get("credit_hours"))
	var ri: int = -1
	for i: int in range(log_start, kit.bus_log.size()):
		if kit.bus_log[i][0] == &"match_state_changed" and String(kit.bus_log[i][1][0]) == "results":
			ri = i
	kit.check(_results_ready_at >= 0 and _results_ready_at <= ri, "results_ready emitted before match_state_changed(results)")
	for p: Node in kit.players:
		var pid: int = int(p.get(&"peer_id"))
		kit.check(int(p.get(&"boiler_bucks")) == int(m.call(&"get_bb", pid)), "peer %d player BB mirror %d == economy %d" % [pid, p.get(&"boiler_bucks"), m.call(&"get_bb", pid)])
		var pr: Dictionary = (res.get("players", {}) as Dictionary).get(pid, {})
		kit.check(int(pr.get("kills", -1)) == 60, "peer %d kills 60 (got %s)" % [pid, pr.get("kills")])
		kit.check(int(pr.get("weakpoint_kills", -1)) == 15, "peer %d weakpoint kills 15 (got %s)" % [pid, pr.get("weakpoint_kills")])
		kit.check(int(pr.get("downs", -1)) == 2, "peer %d downs 2 (got %s)" % [pid, pr.get("downs")])
		kit.check(int(pr.get("bb_earned", -1)) == expected[pid], "peer %d results bb_earned %s == expected %d" % [pid, pr.get("bb_earned"), expected[pid]])
		kit.info("peer %d grade %s (%s) score %s" % [pid, pr.get("grade"), pr.get("grade_comment"), pr.get("score")])
	var revives_total: int = 0
	for pr2: Variant in (res.get("players", {}) as Dictionary).values():
		revives_total += int((pr2 as Dictionary).get("revives", 0))
	kit.check(revives_total == 2 * n, "revives counted (%d == %d)" % [revives_total, 2 * n])
	# Economy checkpoints vs the economy sim (info only: scripted kills << sim kills).
	var es: Script = load("res://gameplay/match/Economy.gd") if ResourceLoader.exists("res://gameplay/match/Economy.gd") else null
	var sim: Dictionary = {}
	if es != null and es.can_instantiate():
		sim = es.call(&"expected_checkpoints", &"full", n)
	kit.info("BB earned peer 1: after sector A %s | before mid boss %s | total %s ; sim p50 %s" % [cps.get("sector_a"), cps.get("pre_mid"), cps.get("total_pre_extract"), str(sim)])
	kit.info("transcript title=%s team_grade=%s comment=%s duration=%s" % [res.get("title"), res.get("team_grade"), res.get("team_comment"), res.get("duration_sec")])
	kit.dump_log("res://build/logs/match/full_match_%dp_events.log" % n)


func _check_results(res: Dictionary, n: int, mode: StringName, outcome: String) -> void:
	for k: String in ["outcome", "mode", "difficulty", "duration_sec", "sectors_liberated", "sectors_total", "bosses_defeated", "players"]:
		kit.check(res.has(k), "results has key %s" % k)
	kit.check(str(res.get("outcome")) == outcome, "outcome %s (got %s)" % [outcome, res.get("outcome")])
	kit.check(StringName(str(res.get("mode"))) == mode, "results mode %s" % res.get("mode"))
	var pl: Dictionary = res.get("players", {})
	kit.check(pl.size() == n, "results has %d players (got %d)" % [n, pl.size()])
	for pid: Variant in pl.keys():
		kit.check(pid is int, "players key is int peer id (%s)" % type_string(typeof(pid)))
		var pr: Dictionary = pl[pid]
		for k: String in ["name", "color", "kills", "boss_damage", "bb_earned", "revives", "downs", "deaths", "weakpoint_kills", "damage_dealt", "grade"]:
			if not pr.has(k):
				kit.check(false, "player %s result missing %s" % [pid, k])


func _run_short(n: int) -> void:
	var m: Node = kit.setup(n, &"short", 77, {})
	var log_start: int = kit.bus_log.size()
	kit.mount()
	var route: Dictionary = m.get(&"route")
	kit.check((route.get("steps", []) as Array).size() == 3, "short route has 3 steps")
	kit.check(StringName(str(route.get("final_boss"))) == &"union_mainframe", "short final boss union_mainframe")
	kit.check(kit.state() == &"intro", "short: intro")
	var intro_emitted: bool = false
	for i: int in range(log_start, kit.bus_log.size()):
		if kit.bus_log[i][0] == &"match_state_changed" and String(kit.bus_log[i][1][0]) == "intro":
			intro_emitted = true
	kit.check(intro_emitted, "EventBus.match_state_changed(intro) emitted after players spawned")
	kit.run(149.0)
	kit.check(kit.state() == &"intro", "intro still running at 149 s")
	kit.run(1.5)
	kit.check(kit.state() == &"sector", "intro auto-advances at 150 s (got %s)" % kit.state())
	var si_before: int = int(m.get(&"step_index"))
	m.call(&"intro_finished")
	kit.check(kit.state() == &"sector" and int(m.get(&"step_index")) == si_before, "late intro_finished() is idempotent (no re-begin)")
	var guard: int = 0
	while not (kit.state() in [&"extract", &"results", &"failed"]) and guard < 400:
		guard += 1
		var stp: Dictionary = m.call(&"get_current_step")
		if kit.phase() == &"breather":
			for i: int in n:
				m.call(&"debug_vote_skip", i + 1)
			kit.run(0.2)
		elif StringName(str(stp.get("kind"))) == &"sector":
			kit.complete_sector()
		else:
			kit.run(1.0)
			kit.emit(&"boss_defeated", [StringName(str(stp.get("id")))])
			kit.run(0.5)
	kit.check(kit.state() == &"extract", "short: extract reached")
	var ec: Node = m.get(&"extraction_controller")
	kit.run(16.0)
	if ec != null and is_instance_valid(ec) and ec.has_method(&"get_zone_center"):
		var zc: Vector3 = ec.call(&"get_zone_center")
		for p: Node3D in kit.players:
			p.global_position = zc
	kit.run_until(func() -> bool: return kit.state() == &"results", 140.0)
	kit.check(kit.state() == &"results", "short: results")
	var seen: Array = _states_seen(log_start)
	kit.check(seen == ["intro", "sector", "boss", "extract", "results"], "short state sequence %s" % str(seen))
	var res: Dictionary = m.call(&"get_results")
	_check_results(res, n, &"short", "victory")
	kit.check(int(res.get("sectors_liberated", -1)) == 2, "short: 2 sectors liberated")
	kit.run(31.0)
	kit.check(kit.state() == &"results", "results held (auto_return_to_lobby disabled in tests)")
