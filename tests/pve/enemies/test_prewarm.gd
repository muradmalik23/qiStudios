extends SceneTree
## Headless test: EnemyService.prewarm() is inert + leak-free; queue_spawn() honours its per-frame budget.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_prewarm.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")

var _fails: int = 0
var _boss_sig: int = 0
var _bad_groups_seen: int = 0
var _max_group_seen: Dictionary = {}


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		print("FAIL: ", label)
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _on_boss_sig(_a: Variant = null, _b: Variant = null, _c: Variant = null, _d: Variant = null) -> void:
	_boss_sig += 1


func _net_entity_count() -> int:
	var net: Node = root.get_node_or_null("Net")
	if net == null:
		return -1
	for p: String in ["entities", "_entities", "_spawned"]:
		if p in net:
			var v: Variant = net.get(p)
			if v is Dictionary:
				return (v as Dictionary).size()
	return -1


func _watch_groups() -> void:
	for g: StringName in [&"enemies", &"boss", &"hackable", &"weakpoint", &"boss_part", &"drones", &"flying", &"delivery_bots"]:
		var n: int = get_nodes_in_group(g).size()
		if n > int(_max_group_seen.get(g, 0)):
			_max_group_seen[g] = n


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var enemies := Node3D.new()
	enemies.name = "Enemies"
	world.add_child(enemies)
	var cam := Camera3D.new()
	cam.name = "Cam"
	world.add_child(cam)
	cam.current = true
	MOUNT.mount(world)
	await process_frame
	await process_frame
	var svc: Node = world.get_node_or_null("EnemyService")
	_check(svc != null and svc.has_method(&"prewarm") and svc.has_method(&"queue_spawn"), "EnemyService has prewarm + queue_spawn")
	if svc == null:
		quit(1)
		return
	_check(not MOUNT.want_prewarm(), "auto prewarm is off in headless without --enemy_prewarm")

	var bus: Node = root.get_node_or_null("EventBus")
	if bus != null:
		for s: StringName in [&"boss_spawned", &"boss_health_changed", &"boss_phase_changed", &"enemy_spawned", &"enemy_killed"]:
			if bus.has_signal(s):
				bus.connect(s, _on_boss_sig)

	# Settle a few frames so baseline counts are stable.
	for i in 5:
		await process_frame
	var nodes0: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var orph0: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var objs0: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var net0: int = _net_entity_count()
	var en0: int = enemies.get_child_count()

	process_frame.connect(_watch_groups)
	var stats: Dictionary = await svc.call(&"prewarm", cam, {"force": true, "bosses": true, "wait_player": false, "settle_sec": 0.0, "max_wall_ms": 60000.0})
	process_frame.disconnect(_watch_groups)
	print("stats: ", stats)
	_check(bool(stats.get("ok", false)), "prewarm ok")
	_check(int(stats.get("instances", 0)) >= 3 * 5, "prewarm built instances (%d)" % int(stats.get("instances", 0)))
	_check(int(stats.get("bosses", 0)) > 0, "bosses prewarmed (%d, skipped=%s)" % [int(stats.get("bosses", 0)), str(stats.get("bosses_skipped", []))])
	_check(int(stats.get("fx", 0)) > 10, "fx built (%d)" % int(stats.get("fx", 0)))
	_check((stats.get("failed", []) as Array).is_empty(), "no failed types %s" % str(stats.get("failed", [])))
	var groups_ok: bool = true
	for g: StringName in _max_group_seen:
		if int(_max_group_seen[g]) > 0:
			groups_ok = false
	_check(groups_ok, "no gameplay groups populated during prewarm %s" % str(_max_group_seen))
	_check(_boss_sig == 0, "no EventBus enemy/boss signals during prewarm (%d)" % _boss_sig)
	_check(enemies.get_child_count() == en0, "World/Enemies untouched")
	_check(_net_entity_count() == net0, "no Net entities registered (%d -> %d)" % [net0, _net_entity_count()])

	for i in 5:
		await process_frame
	_check(svc.get_node_or_null("EnemyPrewarm") == null, "prewarm node freed (deferred)")
	var nodes1: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var orph1: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var objs1: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	print("nodes %d->%d orphans %d->%d objects %d->%d" % [nodes0, nodes1, orph0, orph1, objs0, objs1])
	_check(nodes1 == nodes0, "node count back to baseline (%+d)" % (nodes1 - nodes0))
	_check(orph1 <= orph0, "no orphan nodes leaked (%+d)" % (orph1 - orph0))
	# First run fills static mesh/material caches (EnemyMeshKit/EnemyFX); a 2nd forced run must not grow objects.
	print("first-run object growth (static caches): %+d" % (objs1 - objs0))
	await svc.call(&"prewarm", cam, {"force": true, "bosses": true, "wait_player": false, "settle_sec": 0.0, "max_wall_ms": 60000.0})
	for i in 5:
		await process_frame
	var objs2: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var nodes2: int = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_check(objs2 - objs1 < 50 and nodes2 == nodes0, "2nd forced prewarm leaks nothing (objects %+d, nodes %+d)" % [objs2 - objs1, nodes2 - nodes0])

	var again: Dictionary = await svc.call(&"prewarm", cam)
	_check(again == stats or String(svc.get(&"prewarm_state")) == "done", "second prewarm is a no-op (state done)")

	# ---- defaults: robots + FX only, wall cap, targeted boss warm, kill switch ----
	var dflt: Dictionary = await svc.call(&"prewarm", cam, {"force": true, "wait_player": false, "settle_sec": 0.0})
	_check(int(dflt.get("bosses", -1)) == 0 and int(dflt.get("fx", 0)) > 10, "default prewarm = robots + FX, no bosses (%d bosses)" % int(dflt.get("bosses", -1)))
	_check(float(dflt.get("total_ms", 1e9)) < 5000.0, "default prewarm wall < 5 s (%.0f ms, max slice %.1f ms)" % [float(dflt.get("total_ms", 0.0)), float(dflt.get("max_slice_ms", 0.0))])
	var capd: Dictionary = await svc.call(&"prewarm", cam, {"force": true, "bosses": true, "wait_player": false, "settle_sec": 0.0, "max_wall_ms": 300.0, "budget_ms": 1.0, "trickle": false})
	_check(bool(capd.get("truncated", false)) and float(capd.get("total_ms", 1e9)) < 1500.0, "max_wall_ms truncates (%.0f ms, instances %d)" % [float(capd.get("total_ms", 0.0)), int(capd.get("instances", 0))])
	var bids: Array = svc.call(&"get_boss_ids")
	var one: Dictionary = await svc.call(&"prewarm", cam, {"types": [bids[0]], "wait_player": false, "settle_sec": 0.0})
	_check(int(one.get("instances", 0)) == 1 and int(one.get("bosses", 0)) == 1 and int(one.get("fx", -1)) == 0, "types=[boss] warms exactly that boss")
	OS.set_environment("QI_NO_ENEMY_PREWARM", "1")
	var off: Dictionary = await svc.call(&"prewarm", cam, {"force": true})
	_check(String(off.get("reason", "")) == "disabled" and not MOUNT.want_prewarm(), "env QI_NO_ENEMY_PREWARM kill switch (%s)" % str(off))
	OS.unset_environment("QI_NO_ENEMY_PREWARM")
	var rem: Array = capd.get("remaining", [])
	_check(rem.size() + (capd.get("warmed", []) as Array).size() == int(capd.get("planned", -1)), "truncated run reports remaining (%d warmed + %d remaining = %d planned, fx_done=%s)" % [(capd.get("warmed", []) as Array).size(), rem.size(), int(capd.get("planned", -1)), str(capd.get("fx_done"))])

	# ---- priority order: FX first, then plain robots by wave frequency, then variants ----
	var pwo: Node3D = (load("res://entities/enemies/EnemyPrewarm.gd") as GDScript).new()
	var pl: Array = pwo.call(&"plan")
	var order_ok: bool = pl.size() > 0 and StringName(pl[0][0]) == &"delivery_bot" and int(pl[0][1]) == 0
	var seen_v: int = 0
	for e: Array in pl:
		if int(e[1]) < seen_v:
			order_ok = false
		seen_v = maxi(seen_v, int(e[1]))
	_check(order_ok, "plan: delivery_bot first, variant passes 0 -> 1 -> 2 (%s ...)" % str(pl.slice(0, 3)))
	pwo.free()

	# ---- FX interleaved with the top-4 robots; capped run never ends with 0 robots ----
	var pwi: Node3D = (load("res://entities/enemies/EnemyPrewarm.gd") as GDScript).new()
	var steps: Array = pwi.call(&"_interleave", pwi.call(&"_fx_calls"), pwi.call(&"plan"))
	_check(steps.size() > 6 and String(steps[0][0]) == "fx" and String(steps[5][0]) == "en" and StringName(steps[5][1][0]) == &"delivery_bot",
		"interleave: 5 FX then delivery_bot:0 (%s)" % str(steps.slice(4, 7)))
	pwi.free()
	_check(int(capd.get("instances", 0)) >= 1, "300 ms capped run still built robots (instances %d, fx %d)" % [int(capd.get("instances", 0)), int(capd.get("fx", 0))])

	# ---- intro window: cap = intro remaining (<= 20 s); falls back to base cap once the intro ends ----
	var intro := Node.new()
	var gi := GDScript.new()
	gi.source_code = "extends Node\nvar _t: float = 0.0\nfunc is_playing() -> bool:\n\treturn true\nfunc get_total_duration(_id: StringName = &\"\", _pc: int = 0) -> float:\n\treturn 12.0\n"
	gi.reload()
	intro.set_script(gi)
	root.add_child(intro)
	intro.add_to_group(&"cinematic_playing")
	_check(absf(float(svc.call(&"intro_remaining_sec")) - 12.0) < 0.01, "intro_remaining_sec reads the playing cinematic (%.2f)" % float(svc.call(&"intro_remaining_sec")))
	var ist: Dictionary = await svc.call(&"prewarm", cam, {"force": true, "wait_player": false, "settle_sec": 0.0, "trickle": false})
	_check(absf(float(ist.get("cap_ms", 0.0)) - 11500.0) < 1.0, "intro playing => cap = remaining - 0.5 s (%.0f ms)" % float(ist.get("cap_ms", 0.0)))
	intro.queue_free()
	await process_frame
	_check(float(svc.call(&"intro_remaining_sec")) < 0.0, "no intro => -1")
	var pwx: Node3D = (load("res://entities/enemies/EnemyPrewarm.gd") as GDScript).new()
	pwx.set(&"camera", cam)
	pwx.set(&"include_bosses", true)
	pwx.set(&"build_budget_ms", 1.0)
	pwx.set(&"max_wall_ms", 20000.0)
	pwx.set(&"base_cap_ms", 300.0)
	pwx.set(&"extend_while", func() -> bool: return false)
	root.add_child(pwx)
	var xst: Dictionary = await pwx.call(&"run")
	pwx.queue_free()
	_check(bool(xst.get("truncated", false)) and float(xst.get("total_ms", 1e9)) < 1500.0, "intro over => extended cap falls back to base cap (%.0f ms)" % float(xst.get("total_ms", 0.0)))
	# ---- calm-time trickle of what the cap cut off ----
	svc.set(&"trickle_interval_sec", 0.05)
	svc.set(&"trickle_still_sec", 0.1)
	var fake_boss := Node3D.new()
	var gs := GDScript.new()
	gs.source_code = "extends Node3D\nvar is_boss: bool = true\nvar is_dead: bool = false\n"
	gs.reload()
	fake_boss.set_script(gs)
	root.add_child(fake_boss)
	fake_boss.add_to_group(&"enemies")
	_check(not bool(svc.call(&"prewarm_is_calm")), "boss alive => not calm")
	var tcap: Dictionary = await svc.call(&"prewarm", cam, {"force": true, "wait_player": false, "settle_sec": 0.0, "max_wall_ms": 300.0, "budget_ms": 1.0})
	var trem: int = (tcap.get("remaining", []) as Array).size()
	for i in 30:
		await process_frame
	await create_timer(0.4).timeout
	_check(String(svc.get(&"prewarm_trickle_state")) == "running" and int(svc.call(&"prewarm_trickle_remaining")) == trem, "trickle paused while boss alive (%s, %d left)" % [String(svc.get(&"prewarm_trickle_state")), int(svc.call(&"prewarm_trickle_remaining"))])
	var cam_home: Vector3 = cam.position
	var pre_t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - pre_t0 < 250:
		cam.position.x += 0.5
		await process_frame
	fake_boss.queue_free()
	var mv_t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - mv_t0 < 700:
		cam.position.x += 0.5
		await process_frame
	_check(int(svc.call(&"prewarm_trickle_remaining")) == trem, "trickle gated while the camera/player moves (%d left)" % int(svc.call(&"prewarm_trickle_remaining")))
	var modal := Control.new()
	root.add_child(modal)
	modal.add_to_group(&"modal_ui")
	_check(bool(svc.call(&"prewarm_ui_modal_open")), "modal_ui visible => modal open")
	mv_t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - mv_t0 < 3000 and int(svc.call(&"prewarm_trickle_remaining")) == trem:
		cam.position.x += 0.5
		await process_frame
	_check(int(svc.call(&"prewarm_trickle_remaining")) < trem, "modal open => trickle proceeds even while moving (%d left)" % int(svc.call(&"prewarm_trickle_remaining")))
	modal.queue_free()
	cam.position = cam_home
	var tf: int = 0
	while String(svc.get(&"prewarm_trickle_state")) == "running" and tf < 6000:
		tf += 1
		await process_frame
	var tst: Dictionary = svc.get(&"prewarm_trickle_stats")
	_check(String(svc.get(&"prewarm_trickle_state")) == "done" and int(tst.get("warmed", -1)) == trem and int(tst.get("pauses", 0)) > 0, "trickle finished after calm: warmed %d/%d, pauses %d" % [int(tst.get("warmed", -1)), trem, int(tst.get("pauses", 0))])
	for i in 5:
		await process_frame
	_check(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) == nodes0, "nodes back to baseline after all prewarms")

	# ---- queue_spawn budget ----
	svc.set(&"spawn_budget_per_frame", 3)
	svc.set(&"spawn_budget_ms", 1000.0)
	var per_frame: Dictionary = {}
	var got: Array = []
	var cb := func(node: Node, ticket: int) -> void:
		var f: int = Engine.get_process_frames()
		per_frame[f] = int(per_frame.get(f, 0)) + 1
		got.append([node, ticket])
	var types: Array = svc.call(&"get_regular_types")
	var tickets: Array = []
	for i in 10:
		tickets.append(svc.call(&"queue_spawn", StringName(types[i % types.size()]), Vector3(float(i) * 3.0, 0.5, 30.0), {"force": true}, cb))
	_check(int(svc.call(&"pending_spawn_count")) == 10, "10 spawns queued, none spawned synchronously")
	for i in 12:
		await process_frame
	var max_pf: int = 0
	for f: int in per_frame:
		max_pf = maxi(max_pf, int(per_frame[f]))
	print("queue per-frame: ", per_frame, " log=", svc.get(&"spawned_per_frame_log"))
	_check(got.size() == 10, "all 10 callbacks fired (%d)" % got.size())
	_check(max_pf <= 3, "<= 3 spawns per frame (max %d)" % max_pf)
	_check(per_frame.size() >= 4, "spread over >= 4 frames (%d)" % per_frame.size())
	var spawned_ok: int = 0
	for e: Array in got:
		if e[0] != null and is_instance_valid(e[0]):
			spawned_ok += 1
	_check(spawned_ok == 10, "all queued spawns produced nodes (%d)" % spawned_ok)
	_check(int(svc.call(&"pending_spawn_count")) == 0, "queue drained")
	# time budget: 0 ms budget still spawns >= 1 per frame
	svc.set(&"spawn_budget_ms", 0.0)
	per_frame.clear()
	got.clear()
	for i in 3:
		svc.call(&"queue_spawn", StringName(types[0]), Vector3(float(i) * 3.0, 0.5, 40.0), {"force": true}, cb)
	var cancelled: int = int(svc.call(&"cancel_queued", int(svc.get(&"_spawn_ticket"))))
	_check(cancelled == 1, "cancel_queued(ticket) removes one")
	for i in 5:
		await process_frame
	_check(got.size() == 2 and per_frame.size() == 2, "ms budget 0 => exactly 1 spawn per frame (%d over %d frames)" % [got.size(), per_frame.size()])

	for n: Node in get_nodes_in_group(&"enemies"):
		n.queue_free()
	await process_frame
	world.queue_free()
	for i in 3:
		await process_frame
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
