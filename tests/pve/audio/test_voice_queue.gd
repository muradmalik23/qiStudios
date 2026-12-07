extends SceneTree
## VOICE: VoiceManager queue rules on an injectable clock (no real audio needed).
## priority preemption, TTL expiry, 3-6 s breathing gap, chatter off/rare, 30% queue
## pressure skip, distance culling, concurrency (1 narrative + 1 bark, cap 2), nag growth,
## subtitle / EventBus emission and is_own_emission().

const VoiceManager := preload("res://audio/director/VoiceManager.gd")
const BarkLibrary := preload("res://audio/director/BarkLibrary.gd")

const LINE_30 := "Delivery bots on the mall now!"   # 30 chars -> 2.9 s


class FakeDirector extends Node:
	signal subtitle(speaker: StringName, text: String, duration_sec: float, category: StringName)
	signal voice_started(line_id: StringName, category: StringName, text: String, duration_sec: float)
	var t: int = 100_000
	var bark_library: Object = null
	func now_ms() -> int:
		return t


var _fails := 0
var _passes := 0
var _dirs: Array = []


func _initialize() -> void:
	# root only enters the tree after _initialize returns; run once it is (viewport/camera needed).
	_go.call_deferred()


func _go() -> void:
	var code := _run()
	quit(code)


func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", msg)


func _make(seed_value: int = 1) -> Array:
	var dir := FakeDirector.new()
	root.add_child(dir)
	var vm: Node = VoiceManager.new()
	vm.render_policy = &"never"
	dir.add_child(vm)
	vm.set_process(false)
	vm.setup(dir)
	vm.set_chatter(&"normal")
	vm.set_seed(seed_value)
	_dirs.append(dir)
	return [dir, vm]


func _step_until(dir: FakeDirector, vm: Node, cond: Callable, max_ms: int, step: int = 50) -> int:
	var waited := 0
	while waited <= max_ms:
		vm.update(dir.t)
		if cond.call():
			return waited
		dir.t += step
		waited += step
	return -1


func _bark_ids(vm: Node) -> Array:
	var out: Array = []
	for b in vm.current()["barks"]:
		out.append(b["line_id"])
	return out


func _narr_id(vm: Node) -> StringName:
	var n: Dictionary = vm.current()["narrative"]
	return n.get("line_id", &"")


func _run() -> int:
	_test_duration()
	_test_preemption()
	_test_ttl()
	_test_gap()
	_test_chatter()
	_test_queue_pressure()
	_test_culling()
	_test_concurrency()
	_test_nag()
	_test_emissions()
	_test_rare_reduces_with_real_pools()
	for d in _dirs:
		if is_instance_valid(d):
			d.free()
	print("%s: test_voice_queue (%d checks passed, %d failed)" % ["PASS" if _fails == 0 else "FAIL", _passes, _fails])
	return 0 if _fails == 0 else 1


func _test_duration() -> void:
	_ok(is_equal_approx(VoiceManager.estimate_duration_sec(LINE_30), 2.9), "duration estimate 0.9 + chars/15")
	_ok(is_equal_approx(VoiceManager.estimate_duration_sec("Hi"), 1.2), "duration clamps to 1.2 s")
	_ok(is_equal_approx(VoiceManager.estimate_duration_sec("x".repeat(400)), 7.0), "duration clamps to 7 s")


func _test_preemption() -> void:
	var r := _make()
	var dir: FakeDirector = r[0]
	var vm: Node = r[1]
	_ok(vm.play_voice(&"c1", &"callout", 40, 4.0, LINE_30), "callout accepted")
	_ok(_bark_ids(vm) == [&"c1"], "callout playing")
	dir.t += 500
	_ok(vm.play_voice(&"d1", &"downed", 70, 4.0, "I'm down! Tell my advisor I tried!"), "downed accepted")
	_ok(_bark_ids(vm) == [&"d1"], "downed (70) preempts callout (40)")
	_ok(int(vm.stats()["preempted"]) == 1, "preempted counter = 1")
	_ok(vm.play_voice(&"d2", &"revive", 70, 6.0, "Got you, Sam. Back on your feet."), "equal priority accepted")
	_ok(_bark_ids(vm) == [&"d1"] and vm.queue_snapshot().size() == 1, "equal priority waits in the queue")
	# Lower priority while busy also waits (if TTL allows).
	_ok(vm.play_voice(&"c2", &"taunt", 25, 10.0, "PLEASE RATE YOUR EXPERIENCE: ONE STAR."), "low prio accepted into queue")
	_ok(_bark_ids(vm) == [&"d1"], "lower priority does not preempt")
	# d2 (70) should play next, without a gap (>= 70 is gap exempt), before c2.
	var w := _step_until(dir, vm, func(): return _bark_ids(vm) == [&"d2"], 8000)
	_ok(w >= 0, "queued equal-priority line started after the current one finished")
	# Narrative channel: story preempts announcer; bark channel unaffected.
	_ok(vm.play_voice(&"a1", &"announcer", 80, 8.0, "Attention, students: campus is closed. Permanently."), "announcer accepted")
	_ok(_narr_id(vm) == &"a1" and _bark_ids(vm) == [&"d2"], "announcer plays on the narrative channel alongside a bark")
	_ok(vm.play_voice(&"s1", &"story", 100, 8.0, "The bell tower is ringing."), "story accepted")
	_ok(_narr_id(vm) == &"s1", "story (100) preempts announcer (80)")
	_ok(not vm.play_voice(&"s1", &"story", 100, 8.0, "dup"), "duplicate line id rejected")


func _test_ttl() -> void:
	var r := _make()
	var dir: FakeDirector = r[0]
	var vm: Node = r[1]
	vm.play_voice(&"long", &"announcer", 80, 8.0, "x".repeat(120))   # 7 s
	_ok(vm.play_voice(&"short_ttl", &"announcer", 80, 1.0, "Sector reclaimed by Boilermakers. Disappointing."), "queued with ttl 1 s")
	_ok(vm.queue_snapshot().size() == 1, "one line queued")
	dir.t += 900
	vm.update(dir.t)
	_ok(vm.queue_snapshot().size() == 1, "still queued at 0.9 s")
	dir.t += 300
	vm.update(dir.t)
	_ok(vm.queue_snapshot().is_empty(), "expired after ttl")
	_ok(int(vm.stats()["expired"]) == 1, "expired counter = 1")
	var started := []
	vm.line_started.connect(func(id, _c, _t, _d): started.append(id))
	_step_until(dir, vm, func(): return _narr_id(vm) == &"", 9000)
	dir.t += 10000
	vm.update(dir.t)
	_ok(not started.has(&"short_ttl"), "an expired line never plays late")
	_ok(not vm.play_voice(&"zero", &"announcer", 80, 0.0, "ttl zero while busy") or _narr_id(vm) == &"zero", "ttl 0 lines are never queued")


func _test_gap() -> void:
	var gaps: Array[int] = []
	for trial in 24:
		var r := _make(1000 + trial)
		var dir: FakeDirector = r[0]
		var vm: Node = r[1]
		vm.play_voice(&"g_a", &"callout", 40, 4.0, LINE_30)
		var end_ms: int = vm.current()["barks"][0]["end_ms"]
		dir.t = end_ms
		vm.update(dir.t)
		_ok(vm.current()["barks"].is_empty(), "line A finished at its estimated end")
		_ok(vm.play_voice(&"g_b", &"reaction", 15, 10.0, "That was a Dean's List shot."), "line B accepted during the gap")
		_ok(vm.current()["barks"].is_empty(), "line B does not start inside the breathing gap")
		var w := _step_until(dir, vm, func(): return _bark_ids(vm) == [&"g_b"], 9000, 10)
		if w < 0:
			_ok(false, "line B never started (trial %d)" % trial)
			continue
		gaps.append(dir.t - end_ms)
		# Gap-exempt priority starts immediately even inside a gap.
		var end_b: int = vm.current()["barks"][0]["end_ms"]
		dir.t = end_b + 100
		vm.update(dir.t)
		_ok(vm.play_voice(&"g_down", &"downed", 70, 4.0, "I'm down!") and _bark_ids(vm) == [&"g_down"], "downed (70) ignores the breathing gap")
	var lo := 99999
	var hi := 0
	for g in gaps:
		lo = mini(lo, g)
		hi = maxi(hi, g)
	print("INFO: breathing gaps over %d trials: min %d ms, max %d ms" % [gaps.size(), lo, hi])
	_ok(gaps.size() == 24 and lo >= 3000 and hi <= 6010, "breathing gap within 3-6 s (min %d, max %d)" % [lo, hi])
	_ok(hi - lo >= 800, "breathing gap is randomized (spread %d ms)" % (hi - lo))
	# No gap after a critical line.
	var r2 := _make(5)
	var d2: FakeDirector = r2[0]
	var vm2: Node = r2[1]
	vm2.play_voice(&"crit", &"downed", 70, 4.0, "I'm down!")
	d2.t = int(vm2.current()["barks"][0]["end_ms"])
	vm2.update(d2.t)
	_ok(vm2.play_voice(&"after_crit", &"callout", 40, 4.0, LINE_30) and _bark_ids(vm2) == [&"after_crit"], "no breathing gap after a critical (>= 70) line")


func _test_chatter() -> void:
	var r := _make()
	var dir: FakeDirector = r[0]
	var vm: Node = r[1]
	vm.set_chatter(&"off")
	var accepted := 0
	var i := 0
	for p in [10, 15, 25, 30, 40, 60, 70, 79]:
		dir.t += 60_000
		vm.update(dir.t)
		if vm.play_voice(StringName("off_%d" % i), &"callout", p, 4.0, "line %d" % i):
			accepted += 1
		i += 1
	_ok(accepted == 0, "chatter off suppresses every priority < 80 (accepted %d)" % accepted)
	dir.t += 60_000
	_ok(vm.play_voice(&"off_ann", &"announcer", 80, 4.0, "Boss engagement detected."), "chatter off still plays priority 80")
	_ok(vm.play_voice(&"off_story", &"story", 100, 4.0, "Story beat."), "chatter off still plays priority 100")
	# Switching to off drops queued chatter.
	var r2 := _make()
	var d2: FakeDirector = r2[0]
	var vm2: Node = r2[1]
	vm2.play_voice(&"busy", &"downed", 70, 4.0, "x".repeat(90))
	vm2.play_voice(&"q_low", &"callout", 40, 10.0, LINE_30)
	_ok(vm2.queue_snapshot().size() == 1, "low line queued")
	vm2.set_chatter(&"off")
	_ok(vm2.queue_snapshot().is_empty(), "set_chatter(off) drops queued chatter")
	# Rare.
	var r3 := _make()
	var d3: FakeDirector = r3[0]
	var vm3: Node = r3[1]
	vm3.set_chatter(&"rare")
	_ok(not vm3.play_voice(&"r_idle", &"idle", 10, 4.0, "Ever notice the construction never ends?"), "rare disables idle")
	_ok(not vm3.play_voice(&"r_react", &"reaction", 15, 4.0, "Another one for the trophy case."), "rare disables reaction")
	_ok(vm3.play_voice(&"r_call", &"callout", 40, 4.0, LINE_30), "rare keeps callouts")
	_ok(int(vm3.category_cooldown_ms(&"callout")) == 9000, "rare multiplies bark category cooldown x3 (got %d)" % vm3.category_cooldown_ms(&"callout"))
	vm3.set_chatter(&"normal")
	_ok(int(vm3.category_cooldown_ms(&"callout")) == 3000, "normal category cooldown 3 s")
	vm3.set_chatter(&"rare")
	d3.t += 5000
	_ok(not vm3.play_voice(&"r_call2", &"callout", 40, 4.0, LINE_30), "rare: second callout 5 s later blocked by 9 s cooldown")
	d3.t += 5000
	_ok(vm3.play_voice(&"r_call3", &"callout", 40, 10.0, LINE_30), "rare: callout allowed after 10 s")


func _test_queue_pressure() -> void:
	var rejected := 0
	var trials := 600
	for trial in trials:
		var r := _make(50_000 + trial)
		var vm: Node = r[1]
		vm.play_voice(&"busy", &"downed", 70, 4.0, "x".repeat(90))
		vm.play_voice(&"q1", &"callout", 40, 10.0, "one")
		vm.play_voice(&"q2", &"clerk", 30, 10.0, "two")
		vm.play_voice(&"q3", &"boss", 60, 10.0, "three")
		if vm.queue_snapshot().size() != 3:
			_ok(false, "queue pressure setup: expected 3 queued, got %d" % vm.queue_snapshot().size())
			break
		if not vm.play_voice(&"low", &"idle", 10, 10.0, "Hail Purdue! Sorry, it just comes out."):
			rejected += 1
		# A non-low line is never skipped by the pressure rule.
		_ok(vm.play_voice(&"hi", &"callout", 45, 10.0, "Sniper!") or int(vm.stats()["rejected_queue_pressure"]) <= 1, "callout >= 40 not subject to 30% skip")
		r[0].free()
	_dirs.clear()
	var rate := float(rejected) / float(trials)
	print("INFO: low-priority skip rate with 3 queued = %.3f" % rate)
	_ok(rate > 0.24 and rate < 0.36, "30%% skip with 3+ queued (got %.3f)" % rate)
	# With fewer than 3 queued, never skipped.
	var r2 := _make(3)
	var vm2: Node = r2[1]
	vm2.play_voice(&"busy", &"downed", 70, 4.0, "x".repeat(90))
	vm2.play_voice(&"q1", &"callout", 40, 10.0, "one")
	var all_ok := true
	for k in 1:
		all_ok = all_ok and vm2.play_voice(StringName("low_%d" % k), &"idle", 10, 10.0, "idle")
	_ok(all_ok, "no skip below the queue pressure threshold")


func _test_culling() -> void:
	var r := _make()
	var vm: Node = r[1]
	_ok(vm.play_voice(&"far_nocam", &"taunt", 25, 4.0, "GOOD BOY MODE: DISABLED.", {"pos": Vector3(1000, 0, 0), "voice": &"aurelius", "speaker": &"hound_1"}), "no camera/listener: barks are not culled")
	var r2 := _make()
	var vm2: Node = r2[1]
	vm2.listener_override = Vector3.ZERO
	_ok(not vm2.play_voice(&"far", &"taunt", 25, 4.0, "INCOMING: HOT TAKES.", {"pos": Vector3(50, 0, 0), "voice": &"aurelius"}), "bark 50 m away culled")
	_ok(int(vm2.stats()["rejected_culled"]) == 1, "culled counter")
	_ok(vm2.play_voice(&"near", &"taunt", 25, 4.0, "INCOMING: HOT TAKES.", {"pos": Vector3(30, 0, 10), "voice": &"aurelius"}), "bark 32 m away plays")
	_ok(vm2.play_voice(&"far_ann", &"announcer", 80, 4.0, "PA line", {"pos": Vector3(500, 0, 0)}), "narrative lines are never distance culled")
	# Camera3D as listener.
	var r3 := _make()
	var d3: FakeDirector = r3[0]
	var vm3: Node = r3[1]
	var cam := Camera3D.new()
	d3.add_child(cam)
	cam.global_position = Vector3(100, 0, 0)
	cam.current = true
	_ok(not vm3.play_voice(&"cam_far", &"callout", 40, 4.0, LINE_30, {"pos": Vector3.ZERO}), "culled relative to the active Camera3D")
	_ok(vm3.play_voice(&"cam_near", &"callout", 40, 4.0, LINE_30, {"pos": Vector3(90, 0, 0)}), "near the active Camera3D plays")
	cam.free()


func _test_concurrency() -> void:
	var r := _make()
	var vm: Node = r[1]
	vm.play_voice(&"b1", &"callout", 40, 10.0, LINE_30, {"speaker": &"p1"})
	vm.play_voice(&"b2", &"callout", 40, 10.0, "Another callout here", {"speaker": &"p2"})
	_ok(_bark_ids(vm) == [&"b1"], "only 1 non-positional bark at a time")
	var r2 := _make()
	var vm2: Node = r2[1]
	# Different categories: the 3 s category cooldown would (correctly) block a 2nd taunt.
	vm2.play_voice(&"t1", &"taunt", 25, 10.0, "ROAD CLOSED.", {"speaker": &"dozer_1", "pos": Vector3(5, 0, 0), "voice": &"aurelius"})
	vm2.play_voice(&"t2", &"callout", 25, 10.0, "Dozer on the left!", {"speaker": &"riley", "pos": Vector3(-5, 0, 0)})
	vm2.play_voice(&"t3", &"reaction", 25, 10.0, "INCOMING.", {"speaker": &"mortar_1", "pos": Vector3(0, 0, 5), "voice": &"aurelius"})
	var ids := _bark_ids(vm2)
	_ok(ids.size() == 2 and ids.has(&"t1") and ids.has(&"t2"), "two positional barks from different speakers overlap (got %s)" % [ids])
	_ok(vm2.queue_snapshot().size() == 1, "third bark waits: global bark cap 2")
	vm2.play_voice(&"t4", &"taunt", 25, 10.0, "SAME SPEAKER.", {"speaker": &"dozer_1", "pos": Vector3(5, 0, 0), "voice": &"aurelius"})
	_ok(_bark_ids(vm2).size() == 2, "cap holds")
	vm2.play_voice(&"n1", &"announcer", 80, 4.0, "PA line.")
	_ok(_narr_id(vm2) == &"n1" and _bark_ids(vm2).size() == 2, "narrative plays on top of barks (1 narrative + barks)")


func _test_nag() -> void:
	var r := _make()
	var dir: FakeDirector = r[0]
	var vm: Node = r[1]
	_ok(vm.category_cooldown_ms(&"nag") == 90_000, "nag base cooldown 90 s")
	vm.play_voice(&"nag1", &"nag", 50, 4.0, "Go to the objective.")
	dir.t += 89_000
	_ok(not vm.play_voice(&"nag2", &"nag", 50, 4.0, "Objective, please."), "nag blocked inside 90 s")
	dir.t += 2_000
	_ok(vm.play_voice(&"nag3", &"nag", 50, 4.0, "Objective, please."), "nag allowed after 90 s")
	_ok(vm.category_cooldown_ms(&"nag") == 135_000, "repeat grows nag cooldown x1.5 (got %d)" % vm.category_cooldown_ms(&"nag"))
	dir.t += 136_000
	vm.update(dir.t)
	_ok(vm.play_voice(&"nag4", &"nag", 50, 4.0, "Still waiting."), "nag allowed after grown cooldown")
	_ok(vm.category_cooldown_ms(&"nag") == 202_500, "grows again x1.5 (got %d)" % vm.category_cooldown_ms(&"nag"))
	vm.notify_state_changed(&"nag")
	_ok(vm.category_cooldown_ms(&"nag") == 90_000, "notify_state_changed resets nag growth")


func _test_emissions() -> void:
	var r := _make()
	var dir: FakeDirector = r[0]
	var vm: Node = r[1]
	var subs: Array = []
	dir.subtitle.connect(func(spk, text, dur, cat): subs.append([spk, text, dur, cat]))
	var started: Array = []
	dir.voice_started.connect(func(id, cat, text, dur): started.append(id))
	vm.play_voice(&"e1", &"callout", 40, 4.0, LINE_30, {"speaker": &"riley"})
	_ok(subs.size() == 1 and subs[0][0] == &"riley" and subs[0][1] == LINE_30 and is_equal_approx(subs[0][2], 2.9) and subs[0][3] == &"callout", "director.subtitle emitted with speaker/text/duration/category (%s)" % [subs])
	_ok(started == [&"e1"], "director.voice_started emitted")
	var bus := root.get_node_or_null("EventBus")
	if bus == null or not bus.has_signal(&"announcer_line"):
		print("INFO: EventBus.announcer_line not available; own-emission check skipped")
		return
	var seen: Array = []
	var own_during: Array = []
	var on_ann := func(id, text):
		seen.append(id)
		own_during.append(vm.is_own_emission(id))
	bus.announcer_line.connect(on_ann)
	var barks: Array = []
	var on_bark := func(spk, id, text, pos): barks.append([spk, id, pos])
	if bus.has_signal(&"bark"):
		bus.bark.connect(on_bark)
	vm.play_voice(&"own_ann", &"announcer", 80, 4.0, "Unauthorized gathering detected at Hovde. Disperse or be dispersed.")
	_ok(seen == [&"own_ann"] and own_during == [true], "announcer_line emitted once and flagged as own emission (%s %s)" % [seen, own_during])
	_ok(vm.is_own_emission(&"own_ann"), "is_own_emission true after emit")
	# A line announced by someone else is not ours and is not re-emitted when voiced.
	bus.announcer_line.emit(&"ext_ann", "External line.")
	_ok(not vm.is_own_emission(&"ext_ann"), "foreign announcer_line is not our emission")
	dir.t += 10_000
	vm.update(dir.t)
	seen.clear()
	vm.play_voice(&"ext_ann", &"announcer", 80, 4.0, "External line.")
	_ok(_narr_id(vm) == &"ext_ann" and seen.is_empty(), "voicing a foreign announcer_line does not re-emit it (%s)" % [seen])
	dir.t += 20_000
	vm.update(dir.t)
	_ok(not vm.is_own_emission(&"own_ann"), "own-emission mark expires")
	if bus.has_signal(&"bark"):
		vm.play_voice(&"bk1", &"callout", 40, 4.0, LINE_30, {"speaker": &"sam", "pos": Vector3(1, 2, 3)})
		_ok(barks.size() == 1 and barks[0][0] == &"sam" and barks[0][1] == &"bk1" and barks[0][2] == Vector3(1, 2, 3), "EventBus.bark emitted (%s)" % [barks])
		bus.bark.disconnect(on_bark)
	bus.announcer_line.disconnect(on_ann)


## Integration: 5 simulated minutes of bark requests through BarkLibrary + VoiceManager.bark().
func _test_rare_reduces_with_real_pools() -> void:
	var counts := {}
	for mode in [&"normal", &"rare", &"off"]:
		var r := _make(77)
		var dir: FakeDirector = r[0]
		var vm: Node = r[1]
		var lib: Node = BarkLibrary.new()
		dir.add_child(lib)
		lib.setup(dir)
		lib.set_seed(77)
		lib.load_dir("res://data/audio/barks")
		dir.bark_library = lib
		vm.set_chatter(mode)
		var pools: Array = []
		for pid in lib.pool_ids():
			var p: Dictionary = lib.get_pool(pid)
			if int(p["priority"]) < 80 and str(p["category"]) in ["callout", "reaction", "idle", "taunt"]:
				pools.append(pid)
		if pools.is_empty():
			print("INFO: no bark pools loaded; rare-reduction integration skipped")
			return
		var rr := RandomNumberGenerator.new()
		rr.seed = 4242
		var spoken := 0
		var tags := {"name": "Sam", "enemy": "Hound", "location": "Hovde Hall", "stop": "Ford", "boss": "Pete"}
		for sec in 300 * 2:
			dir.t += 500
			vm.update(dir.t)
			var pid: StringName = pools[rr.randi_range(0, pools.size() - 1)]
			if vm.bark(pid, StringName("spk_%d" % rr.randi_range(0, 3)), null, tags) != "":
				spoken += 1
		counts[mode] = int(vm.stats()["started"])
	print("INFO: lines started in 5 simulated minutes (2 bark requests/s): %s" % [counts])
	_ok(int(counts.get(&"off", 1)) == 0, "chatter off: no barks below 80")
	_ok(int(counts[&"rare"]) < int(counts[&"normal"]) * 0.6, "chatter rare clearly reduces barks (%s)" % [counts])
	_ok(int(counts[&"normal"]) <= 300 / 3 + 5, "normal: breathing gap + durations keep barks <= ~1 per 3 s (%d)" % counts[&"normal"])
