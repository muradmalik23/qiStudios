extends SceneTree
## VOICE: bark rotation rules (GDD §9) on every pool loaded from data/audio/barks.
## For each pool, 500 picks with all tags supplied and cooldowns elapsed:
##   * no back-to-back repeats
##   * last-4 rule: any 5 consecutive picks are distinct (pools with >= 5 lines)
##   * 70% rule: a line only comes back after >= ceil(0.7 n) picks (pools with >= 6 lines)
##   * every line is heard
## Run for both pick modes (CORE ShuffleBag and the built-in picker), plus tag filtering
## and determinism checks.

const BarkLibrary := preload("res://audio/director/BarkLibrary.gd")
const PICKS := 500
const ALL_TAGS := {"name": "Riley", "enemy": "Hound", "location": "the Engineering Mall", "stop": "Wiley", "boss": "Purdue Pete-OMEGA"}


class FakeDirector extends Node:
	var t: int = 1000
	func now_ms() -> int:
		return t


var _fails := 0
var _passes := 0


func _initialize() -> void:
	var code := _run()
	quit(code)


func _ok(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", msg)


func _make_lib(dir: FakeDirector, seed_value: int, mode: StringName) -> Node:
	var lib: Node = BarkLibrary.new()
	lib.setup(dir)
	lib.set_chatter(&"normal")   # tests must not depend on the user's settings.cfg
	lib.set_pick_mode(mode)
	lib.set_seed(seed_value)
	lib.load_dir("res://data/audio/barks")
	return lib


func _run() -> int:
	var dir := FakeDirector.new()
	root.add_child(dir)
	var lib_probe: Node = _make_lib(dir, 1, &"auto")
	var ids: Array = lib_probe.pool_ids()
	if ids.is_empty():
		print("FAIL: no bark pools loaded from res://data/audio/barks (errors: %s)" % [lib_probe.get_load_errors()])
		lib_probe.free()
		return 1
	print("INFO: %d pools loaded, ShuffleBag in use: %s" % [ids.size(), lib_probe.uses_shuffle_bag()])
	_ok(lib_probe.uses_shuffle_bag(), "auto mode should use audio/director/ShuffleBag.gd when it exists")
	lib_probe.free()

	for mode in [&"auto", &"gdd70"]:
		var lib: Node = _make_lib(dir, 12345, mode)
		var worst_ratio := 1.0
		for pid in lib.pool_ids():
			var r := _check_pool(lib, dir, pid, mode)
			worst_ratio = minf(worst_ratio, r)
		print("INFO: mode=%s worst min-gap/pool-size ratio over all pools = %.2f" % [mode, worst_ratio])
		lib.free()

	_check_tag_filtering(dir)
	_check_determinism(dir)
	_check_cooldowns(dir)

	print("%s: test_voice_bag (%d checks passed, %d failed)" % ["PASS" if _fails == 0 else "FAIL", _passes, _fails])
	dir.free()
	return 0 if _fails == 0 else 1


## Returns the smallest repeat distance / n seen in this pool.
func _check_pool(lib: Node, dir: FakeDirector, pid: StringName, mode: StringName) -> float:
	var n: int = lib.pool_size(pid)
	var seq: Array[String] = []
	for i in PICKS:
		dir.t += 3_600_000   # every cooldown has elapsed
		var res: Dictionary = lib.pick(pid, StringName("spk_%d" % (i % 3)), ALL_TAGS)
		if res.is_empty():
			_ok(false, "[%s] pool %s returned {} on pick %d with all tags" % [mode, pid, i])
			return 0.0
		seq.append(str(res["line_id"]))
		if str(res["text"]).contains("{"):
			_ok(false, "[%s] pool %s line %s left an unfilled tag: %s" % [mode, pid, res["line_id"], res["text"]])
	var b2b := 0
	var last4 := 0
	var r70 := 0
	var min_gap := PICKS
	var last_seen := {}
	var need70 := ceili(0.7 * float(n))
	for i in seq.size():
		var id := seq[i]
		if i > 0 and seq[i - 1] == id:
			b2b += 1
		if last_seen.has(id):
			var gap: int = i - int(last_seen[id])
			min_gap = mini(min_gap, gap)
			if n >= 5 and gap <= 4:
				last4 += 1
			if n >= 6 and gap < need70:
				r70 += 1
		last_seen[id] = i
	_ok(n < 2 or b2b == 0, "[%s] pool %s (n=%d): %d back-to-back repeats" % [mode, pid, n, b2b])
	_ok(last4 == 0, "[%s] pool %s (n=%d): %d picks repeated one of the last 4" % [mode, pid, n, last4])
	_ok(r70 == 0, "[%s] pool %s (n=%d): %d picks repeated before 70%% of the pool played (min gap %d, need %d)" % [mode, pid, n, r70, min_gap, need70])
	_ok(last_seen.size() == n, "[%s] pool %s: only %d of %d lines heard in %d picks" % [mode, pid, last_seen.size(), n, PICKS])
	return float(min_gap) / float(maxi(1, n))


func _check_tag_filtering(dir: FakeDirector) -> void:
	var lib: Node = BarkLibrary.new()
	lib.setup(dir)
	lib.set_chatter(&"normal")
	lib.set_seed(7)
	var lines: Array = []
	for i in 8:
		lines.append({"id": "t_plain_%02d" % i, "text": "Plain line number %d." % i})
	for i in 4:
		lines.append({"id": "t_loc_%02d" % i, "text": "Bots at {location}, wave %d!" % i})
	lines.append({"id": "t_req_00", "text": "Nice one.", "requires": ["name"]})
	lib.load_data({"version": 1, "pools": [{"id": "t_pool", "category": "callout", "priority": 40, "voice": "player", "lines": lines}]}, "inline")
	var tagged_seen := 0
	for i in 300:
		dir.t += 3_600_000
		var res: Dictionary = lib.pick(&"t_pool", &"a", {})
		_ok(not res.is_empty(), "tag test: pick %d returned {}" % i)
		if res.is_empty():
			break
		var lid := str(res["line_id"])
		if lid.begins_with("t_loc_") or lid == "t_req_00":
			tagged_seen += 1
	_ok(tagged_seen == 0, "lines with missing required tags were picked %d times" % tagged_seen)
	# With tags supplied, the tagged lines become eligible and are filled.
	var filled_ok := true
	var loc_seen := 0
	for i in 300:
		dir.t += 3_600_000
		var res: Dictionary = lib.pick(&"t_pool", &"a", {"location": "Hovde Hall", &"name": "Sam"})
		if str(res.get("line_id", "")).begins_with("t_loc_"):
			loc_seen += 1
			filled_ok = filled_ok and str(res["text"]).contains("Hovde Hall") and not str(res["text"]).contains("{")
	_ok(loc_seen > 0 and filled_ok, "tagged lines not picked/filled when tags provided (seen %d)" % loc_seen)
	# Last-4 still holds while filtering (only 9 eligible lines: built-in picker).
	var seq: Array[String] = []
	for i in 200:
		dir.t += 3_600_000
		seq.append(str(lib.pick(&"t_pool", &"a", {"name": "Sam"}).get("line_id", "")))
	var viol := 0
	for i in seq.size():
		for k in range(maxi(0, i - 4), i):
			if seq[k] == seq[i]:
				viol += 1
	_ok(viol == 0, "last-4 rule broken %d times while tags filter the pool" % viol)
	_ok(lib.pick(&"no_such_pool", &"a", {}).is_empty(), "unknown pool should return {}")
	lib.free()


func _check_determinism(dir: FakeDirector) -> void:
	var a: Node = _make_lib(dir, 99, &"auto")
	var b: Node = _make_lib(dir, 99, &"auto")
	var pid: StringName = a.pool_ids()[0]
	var same := true
	for i in 60:
		dir.t += 3_600_000
		var x: Dictionary = a.pick(pid, &"s", ALL_TAGS)
		var y: Dictionary = b.pick(pid, &"s", ALL_TAGS)
		same = same and x.get("line_id") == y.get("line_id")
	_ok(same, "same seed should give the same pick sequence")
	a.free()
	b.free()


func _check_cooldowns(dir: FakeDirector) -> void:
	var lib: Node = BarkLibrary.new()
	lib.setup(dir)
	lib.set_chatter(&"normal")
	var lines: Array = []
	for i in 12:
		lines.append({"id": "cd_%02d" % i, "text": "Line %d" % i})
	var lines2: Array = []
	for i in 12:
		lines2.append({"id": "cd2_%02d" % i, "text": "Other %d" % i})
	var lines3: Array = []
	for i in 12:
		lines3.append({"id": "cd3_%02d" % i, "text": "Down %d" % i})
	lib.load_data({"pools": [
		{"id": "cd_a", "category": "callout", "priority": 40, "voice": "player", "speaker_cooldown_sec": 6, "pool_cooldown_sec": 0, "lines": lines},
		{"id": "cd_b", "category": "reaction", "priority": 15, "voice": "player", "speaker_cooldown_sec": 6, "pool_cooldown_sec": 0, "lines": lines2},
		{"id": "cd_down", "category": "downed", "priority": 70, "voice": "player", "pool_cooldown_sec": 0, "lines": lines3},
	]}, "inline")
	dir.t = 10_000_000
	_ok(not lib.pick(&"cd_a", &"p1", {}).is_empty(), "first pick allowed")
	dir.t += 1000
	_ok(lib.pick(&"cd_a", &"p2", {}).is_empty(), "category cooldown (3 s) should block another callout after 1 s")
	_ok(lib.pick(&"cd_b", &"p1", {}).is_empty(), "speaker cooldown (6 s) should block p1 after 1 s")
	_ok(not lib.pick(&"cd_down", &"p1", {}).is_empty(), "downed (priority 70) must ignore speaker/category cooldowns")
	dir.t += 2500   # 3.5 s
	_ok(not lib.pick(&"cd_a", &"p2", {}).is_empty(), "callout from another speaker allowed after 3.5 s")
	dir.t += 3000   # 6.5 s since p1's first line, but only 5.5 s since p1's downed line
	_ok(lib.pick(&"cd_b", &"p1", {}).is_empty(), "p1's downed line restarts p1's speaker cooldown")
	dir.t += 600    # 6.1 s since p1 last spoke
	_ok(not lib.pick(&"cd_b", &"p1", {}).is_empty(), "p1 allowed again 6.1 s after last speaking")
	# Chatter.
	lib.set_chatter(&"off")
	dir.t += 3_600_000
	_ok(lib.pick(&"cd_a", &"p9", {}).is_empty(), "chatter off blocks priority 40")
	lib.set_chatter(&"rare")
	dir.t += 3_600_000
	_ok(lib.pick(&"cd_b", &"p9", {}).is_empty(), "chatter rare blocks reaction pools")
	_ok(not lib.pick(&"cd_a", &"p9", {}).is_empty(), "chatter rare allows callouts")
	dir.t += 4000
	_ok(lib.pick(&"cd_a", &"p8", {}).is_empty(), "chatter rare: category cooldown x3 (9 s) blocks after 4 s")
	dir.t += 6000
	_ok(not lib.pick(&"cd_a", &"p8", {}).is_empty(), "chatter rare: allowed after 10 s")
	lib.free()
