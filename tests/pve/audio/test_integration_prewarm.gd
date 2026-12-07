extends SceneTree
## Audio INTEGRATION: async stream prewarm + non-blocking first play.
## - first play of an uncached heavy patch costs < 5 ms on the main thread (silent placeholder + urgent async bake)
## - the autoload's _process collects the urgent bake; the replay uses real streams
## - start_prewarm(true): hot ids first, all patches baked on the WorkerThreadPool, frame-time stats
## - afterwards every id plays from cache (no main-thread re-bake, no placeholder)
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_integration_prewarm.gd

const DIRECTOR_PATH := "res://autoload/AudioDirector.gd"
const SFX_PATH := "res://audio/SFXPatches.gd"
const FIRST_PLAY_BUDGET_USEC := 5000
const HEAVY_CANDIDATES: Array[StringName] = [
	&"boss_roar_generic", &"bell_toll", &"explosion_large", &"pa_chime", &"shield_break", &"capture_complete",
]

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
	for i: int in range(3):
		await process_frame
	var reg: Object = d.get(&"registry")
	var sfx: Node = d.get(&"sfx")
	var SFX: Script = load(SFX_PATH)
	_ok(reg != null and sfx != null, "director modules present")
	if reg == null or sfx == null:
		_finish()
		return
	_ok(reg.has_method(&"pump_bakes") and SFX.has_method(&"bake_async") and SFX.has_method(&"peek_variant_streams"), "async bake API present")
	sfx.set(&"culling_enabled", false)
	d.call(&"set_debug_clock_ms", 1000)
	d.call(&"set_seed", 99)

	# ---- 0. Baseline: what a synchronous first bake costs (the old behaviour) on one heavy id.
	var heavy: Array[StringName] = []
	for id: StringName in HEAVY_CANDIDATES:
		if bool(reg.call(&"has_id", id)):
			var pc: Array = reg.call(&"patch_for", id)
			if (SFX.call(&"peek_variant_streams", pc[0], int(pc[1])) as Array).is_empty():
				heavy.append(id)
	var wpn_id: StringName = StringName(str(reg.call(&"resolve_weapon", &"train_whistle_cannon", &"fire")))
	_ok(heavy.size() >= 2, "found %d uncached heavy ids %s" % [heavy.size(), str(heavy)])
	var baseline_id: StringName = heavy.pop_back() if heavy.size() > 2 else &""
	if baseline_id != &"":
		var tb: int = Time.get_ticks_usec()
		reg.call(&"get_streams", baseline_id)
		var sync_us: int = Time.get_ticks_usec() - tb
		print("METRIC: sync_first_bake_usec[%s]=%d (old main-thread path)" % [baseline_id, sync_us])

	# ---- 1. Non-blocking first play.
	reg.set(&"nonblocking", true)
	var ph0: int = int((reg.get(&"bake_stats") as Dictionary)["placeholder_plays"])
	var first_ids: Array[StringName] = heavy.duplicate()
	var max_first: int = 0
	for id2: StringName in first_ids:
		d.call(&"advance_debug_clock", 3000)
		var t0: int = Time.get_ticks_usec()
		var played: bool = bool(d.call(&"play_sfx", id2, null))
		var dt: int = Time.get_ticks_usec() - t0
		max_first = maxi(max_first, dt)
		print("METRIC: first_play_usec[%s]=%d played=%s" % [id2, dt, played])
		_ok(dt < FIRST_PLAY_BUDGET_USEC, "first play of uncached %s took %d us (< %d)" % [id2, dt, FIRST_PLAY_BUDGET_USEC])
	d.call(&"advance_debug_clock", 3000)
	var tw: int = Time.get_ticks_usec()
	d.call(&"play_weapon", &"train_whistle_cannon", &"fire", null)
	var dtw: int = Time.get_ticks_usec() - tw
	print("METRIC: first_play_usec[%s]=%d" % [wpn_id, dtw])
	_ok(dtw < FIRST_PLAY_BUDGET_USEC, "first play of weapon %s took %d us" % [wpn_id, dtw])
	var ph1: int = int((reg.get(&"bake_stats") as Dictionary)["placeholder_plays"])
	_ok(ph1 > ph0, "uncached first plays used placeholders (%d)" % (ph1 - ph0))

	# ---- 2. The autoload pumps the urgent bakes; the replay is real and cheap.
	var waited: int = Time.get_ticks_msec()
	var patches: Array = []
	for id3: StringName in first_ids:
		patches.append((reg.call(&"patch_for", id3) as Array)[0])
	while Time.get_ticks_msec() - waited < 60000:
		var all_done: bool = true
		for p: Variant in patches:
			if not bool(reg.call(&"is_patch_baked", p)):
				all_done = false
		if all_done:
			break
		await process_frame
	var urgent_ms: int = Time.get_ticks_msec() - waited
	print("METRIC: urgent_bakes_ready_ms=%d" % urgent_ms)
	var all_baked: bool = true
	for p2: Variant in patches:
		all_baked = all_baked and bool(reg.call(&"is_patch_baked", p2))
	_ok(all_baked, "urgent bakes collected by the director's _process within %d ms" % urgent_ms)
	var max_replay: int = 0
	for id4: StringName in first_ids:
		d.call(&"advance_debug_clock", 3000)
		var t1: int = Time.get_ticks_usec()
		d.call(&"play_sfx", id4, null)
		max_replay = maxi(max_replay, Time.get_ticks_usec() - t1)
		var def: Dictionary = reg.call(&"get_def", id4)
		_ok(not (def.get("streams", []) as Array).is_empty() and not bool(def.get("_placeholder", false)), "%s replays with real cached streams" % id4)
	print("METRIC: replay_max_usec=%d" % max_replay)
	_ok(max_replay < FIRST_PLAY_BUDGET_USEC, "replays < 5 ms (max %d us)" % max_replay)

	# ---- 3. Full prewarm on the WorkerThreadPool.
	var started: bool = bool(d.call(&"start_prewarm", true))
	_ok(started, "start_prewarm(true) started")
	var frame_max_us: int = 0
	var frames: int = 0
	var long_frames: int = 0
	var t_last: int = Time.get_ticks_usec()
	var t_start: int = Time.get_ticks_msec()
	while bool(d.call(&"is_prewarm_active")) and Time.get_ticks_msec() - t_start < 240000:
		await process_frame
		var now_us: int = Time.get_ticks_usec()
		var fd: int = now_us - t_last
		t_last = now_us
		frames += 1
		frame_max_us = maxi(frame_max_us, fd)
		if fd > 16700:
			long_frames += 1
	var rep: Dictionary = d.call(&"get_prewarm_report")
	var rr: Dictionary = rep.get("registry", {})
	print("METRIC: prewarm hot_patches=%s hot_done_ms=%s all_done_ms=%s frames=%d frame_max_us=%d frames_over_16ms=%d max_pump_usec=%s completed=%s submitted=%s already_cached=%s"
		% [rep.get("hot_patches"), rep.get("hot_done_ms"), rep.get("all_done_ms"), frames, frame_max_us, long_frames,
		rr.get("max_pump_usec"), rr.get("completed"), rr.get("submitted"), rr.get("already_cached")])
	var walls: Dictionary = rr.get("bake_wall_ms", {})
	var slow: Array = []
	for k: Variant in walls.keys():
		slow.append([int(walls[k]), str(k)])
	slow.sort()
	slow.reverse()
	print("METRIC: slowest async bakes (wall ms, worker thread): ", str(slow.slice(0, 8)))
	_ok(not bool(rep.get("active", true)), "prewarm finished")
	_ok(int(rep.get("hot_done_ms", -1)) >= 0 and int(rep.get("hot_done_ms", -1)) <= int(rep.get("all_done_ms", -1)), "hot ids finished first (hot %s ms <= all %s ms)" % [rep.get("hot_done_ms"), rep.get("all_done_ms")])
	_ok(int(rr.get("max_pump_usec", 999999)) < 2000, "pump cost per frame < 2 ms (max %s us)" % rr.get("max_pump_usec"))

	# ---- 4. Everything plays from cache: no placeholder, no main-thread bake.
	var ph2: int = int((reg.get(&"bake_stats") as Dictionary)["placeholder_plays"])
	var bs0: Dictionary = SFX.call(&"get_bake_stats")
	var ids: Array = reg.call(&"all_ids")
	var max_play: int = 0
	var worst: StringName = &""
	for id5: Variant in ids:
		d.call(&"advance_debug_clock", 60)
		var t2: int = Time.get_ticks_usec()
		d.call(&"play_sfx", StringName(str(id5)), null)
		var dt2: int = Time.get_ticks_usec() - t2
		if dt2 > max_play:
			max_play = dt2
			worst = StringName(str(id5))
		if Engine.get_process_frames() % 1 == 0 and (ids.find(id5) % 20) == 19:
			sfx.call(&"stop_all")
	var ph3: int = int((reg.get(&"bake_stats") as Dictionary)["placeholder_plays"])
	var bs1: Dictionary = SFX.call(&"get_bake_stats")
	print("METRIC: post_prewarm ids=%d max_play_usec=%d (%s) placeholder_plays_delta=%d" % [ids.size(), max_play, worst, ph3 - ph2])
	print("METRIC: SFXPatches bake stats before=%s after=%s" % [str(bs0), str(bs1)])
	_ok(ph3 == ph2, "no placeholder plays after prewarm (delta %d)" % (ph3 - ph2))
	_ok(max_play < FIRST_PLAY_BUDGET_USEC, "every id plays from cache < 5 ms (max %d us on %s)" % [max_play, worst])
	_finish()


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
