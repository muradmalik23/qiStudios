extends SceneTree
## Audio INTEGRATION: match-load prewarm of every combat-critical patch.
## - EventBus.match_state_changed("intro") starts it under Dummy too, without blocking (start cost on
##   the main thread < 10 ms: match load does not wait, the bakes overlap the intro)
## - the critical set covers all 16 weapons x all events, enemies/robots, bosses, stingers, sfx_player_*, UI
## - combat starting early ("sector") moves the still-unbaked critical patches to the queue front
## - all critical patches finish on the WorkerThreadPool; worst frame time is reported
## - afterwards every critical id plays from cache: zero placeholder plays
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_match_load_prewarm.gd

const DIRECTOR_PATH := "res://autoload/AudioDirector.gd"
const REGISTRY_PATH := "res://audio/director/SoundRegistry.gd"
const PLAY_BUDGET_USEC := 5000
const START_BUDGET_USEC := 10000
const DONE_TIMEOUT_MS := 180000

var _fails: int = 0
var _passes: int = 0
var d: Node = null
var _own: bool = false


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _run() -> void:
	d = root.get_node_or_null(^"AudioDirector")
	if d == null:
		d = (load(DIRECTOR_PATH) as GDScript).new()
		d.name = "AudioDirector"
		root.add_child(d)
		_own = true
	for i: int in range(5):
		await process_frame
	var reg: Object = d.get(&"registry")
	var sfx: Node = d.get(&"sfx")
	var bus: Node = root.get_node_or_null(^"EventBus")
	_ok(reg != null and sfx != null and bus != null, "director modules + EventBus present")
	_ok(d.has_method(&"start_match_prewarm") and d.has_method(&"ensure_critical_urgent") and reg.has_method(&"request_prewarm_front"), "match prewarm API present")
	if reg == null or sfx == null or bus == null or not d.has_method(&"start_match_prewarm"):
		await _finish()
		return
	sfx.set(&"culling_enabled", false)
	var R: GDScript = load(REGISTRY_PATH)
	var consts: Dictionary = R.get_script_constant_map()
	_ok((d.call(&"get_match_prewarm_report") as Dictionary).get("started_ms") == null, "no match prewarm before a match starts loading")

	# ---- 1. match load trigger (Dummy driver): non-blocking start.
	var t0: int = Time.get_ticks_usec()
	bus.emit_signal(&"match_state_changed", &"intro")
	var emit_us: int = Time.get_ticks_usec() - t0
	var rep: Dictionary = d.call(&"get_match_prewarm_report")
	print("METRIC: match_prewarm_start reason=%s critical_ids=%s critical_patches=%s already_baked=%s queued_front=%s inflight=%s start_cost_us=%s emit_total_us=%d"
		% [rep.get("reason"), rep.get("critical_ids"), rep.get("critical_patches"), rep.get("already_baked"), rep.get("queued_front"), rep.get("inflight"), rep.get("start_cost_us"), emit_us])
	_ok(str(rep.get("reason", "")) == "match_state:intro", "match_state_changed(intro) started the match prewarm under Dummy (%s)" % rep.get("reason"))
	_ok(bool(reg.get(&"nonblocking")), "non-blocking play path on during the match")
	_ok(int(rep.get("start_cost_us", 999999)) < START_BUDGET_USEC, "start cost on the main thread %s us (< %d): match load does not wait" % [rep.get("start_cost_us"), START_BUDGET_USEC])
	_ok(int(rep.get("critical_patches", 0)) >= 60, "critical patch set is large (%s patches, %s ids)" % [rep.get("critical_patches"), rep.get("critical_ids")])

	# ---- 2. coverage of the critical set.
	var crit: Array = d.call(&"get_critical_ids")
	var crit_set: Dictionary = {}
	for c: Variant in crit:
		crit_set[StringName(str(c))] = true
	var missing_w: Array = []
	for w: StringName in consts["GDD_WEAPON_IDS"]:
		for ev: StringName in consts["WEAPON_EVENTS"]:
			var sid: StringName = StringName(str(reg.call(&"resolve_weapon", w, ev)))
			if not crit_set.has(sid):
				missing_w.append(sid)
	_ok((consts["GDD_WEAPON_IDS"] as Array).size() == 16 and missing_w.is_empty(), "all 16 weapons x %d events in the critical set (missing %s)" % [(consts["WEAPON_EVENTS"] as Array).size(), str(missing_w)])
	var groups: Dictionary = {"sfx_player_": 0, "ui_": 0, "boss": 0, "enemy_": 0, "sting": 0}
	var missing_g: Array = []
	for id: StringName in reg.call(&"all_ids"):
		var s: String = String(id)
		for g: String in groups.keys():
			if (g.ends_with("_") and s.begins_with(g)) or (not g.ends_with("_") and s.contains(g)):
				groups[g] = int(groups[g]) + 1
				if not crit_set.has(id):
					missing_g.append(id)
	print("METRIC: critical coverage by group ", str(groups))
	_ok(missing_g.is_empty(), "every sfx_player_/ui_/boss/enemy_/stinger id is critical (missing %s)" % str(missing_g))
	for g2: String in ["sfx_player_", "ui_", "boss", "enemy_"]:
		_ok(int(groups[g2]) > 0, "group %s has ids (%d)" % [g2, int(groups[g2])])
	_ok(not crit_set.has(&"cine_bell_gong"), "cinematic ids are not in the critical set (vehicle ids are, at lower priority)")

	# ---- 3. combat starts before the bakes are done -> unbaked critical patches jump the queue.
	await process_frame
	bus.emit_signal(&"match_state_changed", &"sector")
	rep = d.call(&"get_match_prewarm_report")
	print("METRIC: combat_start unbaked_at_combat=%s combat_requeues=%s" % [rep.get("unbaked_at_combat"), rep.get("combat_requeues")])
	_ok(int(rep.get("unbaked_at_combat", -1)) > 0 and int(rep.get("combat_requeues", 0)) >= 1, "early combat start re-queued the unbaked critical patches urgently (%s unbaked)" % rep.get("unbaked_at_combat"))
	_ok(int(reg.call(&"bakes_pending")) > 0, "bakes pending while the match runs")

	# ---- 4. wait for every critical patch (frames keep running: nothing waits on the main thread).
	var frame_max_us: int = 0
	var frames: int = 0
	var long_frames: int = 0
	var t_last: int = Time.get_ticks_usec()
	var t_start: int = Time.get_ticks_msec()
	while bool((d.call(&"get_match_prewarm_report") as Dictionary).get("active", false)) and Time.get_ticks_msec() - t_start < DONE_TIMEOUT_MS:
		await process_frame
		var now_us: int = Time.get_ticks_usec()
		var fd: int = now_us - t_last
		t_last = now_us
		frames += 1
		frame_max_us = maxi(frame_max_us, fd)
		if fd > 16700:
			long_frames += 1
	rep = d.call(&"get_match_prewarm_report")
	var rr: Dictionary = reg.call(&"get_bake_report")
	print("METRIC: match_prewarm done_ms=%s critical_patches=%s inflight=%s director_frames=%s director_frame_max_us=%s director_frames_over_16ms=%s over_33ms=%s test_frames=%d test_frame_max_us=%d test_frames_over_16ms=%d max_pump_usec=%s"
		% [rep.get("done_ms"), rep.get("critical_patches"), rep.get("inflight"), rep.get("frames"), rep.get("frame_max_us"), rep.get("frames_over_16ms"), rep.get("frames_over_33ms"), frames, frame_max_us, long_frames, rr.get("max_pump_usec")])
	_ok(int(rep.get("done_ms", -1)) >= 0 and int(rep.get("unbaked_now", 1)) == 0, "all critical patches baked (%s ms)" % rep.get("done_ms"))
	_ok(int(reg.get(&"max_inflight")) == int(consts.get("MAX_INFLIGHT_BAKES", 2)), "bake concurrency restored after the critical set (%s)" % reg.get(&"max_inflight"))
	_ok(int(rr.get("max_pump_usec", 999999)) < 2000, "pump cost per frame < 2 ms (max %s us)" % rr.get("max_pump_usec"))

	# ---- 5. every critical id plays from cache: zero placeholders, < 5 ms.
	var ph0: int = int((reg.get(&"bake_stats") as Dictionary)["placeholder_plays"])
	var max_play: int = 0
	var worst: StringName = &""
	var k: int = 0
	d.call(&"set_debug_clock_ms", 5000)
	for id2: Variant in crit:
		d.call(&"advance_debug_clock", 80)
		var t2: int = Time.get_ticks_usec()
		d.call(&"play_sfx", StringName(str(id2)), null, {"ignore_rate_limit": true})
		var dt2: int = Time.get_ticks_usec() - t2
		if dt2 > max_play:
			max_play = dt2
			worst = StringName(str(id2))
		k += 1
		if k % 20 == 0:
			sfx.call(&"stop_all")
	var ph1: int = int((reg.get(&"bake_stats") as Dictionary)["placeholder_plays"])
	print("METRIC: critical_plays=%d placeholder_delta=%d max_play_usec=%d (%s)" % [crit.size(), ph1 - ph0, max_play, worst])
	_ok(ph1 == ph0, "no critical id hits the placeholder after the match prewarm (delta %d)" % (ph1 - ph0))
	_ok(max_play < PLAY_BUDGET_USEC, "every critical id plays < 5 ms (max %d us on %s)" % [max_play, worst])

	# ---- 6. once per session.
	bus.emit_signal(&"match_state_changed", &"lobby")
	var rep2: Dictionary = d.call(&"get_match_prewarm_report")
	_ok(int(rep2.get("started_ms", -1)) == int(rep.get("started_ms", -2)), "a second match-load signal does not restart the prewarm")
	_ok(int(d.call(&"ensure_critical_urgent", "test")) == 0, "combat start with everything baked queues nothing")
	await _finish()


func _finish() -> void:
	if d != null:
		var reg: Object = d.get(&"registry")
		if reg != null:
			reg.set(&"nonblocking", false)
		var sfx: Node = d.get(&"sfx")
		if sfx != null:
			sfx.call(&"stop_all")
			sfx.set(&"culling_enabled", true)
		d.call(&"set_debug_clock_ms", -1)
		if _own:
			d.queue_free()
	await process_frame
	await process_frame
	print("SUMMARY: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
