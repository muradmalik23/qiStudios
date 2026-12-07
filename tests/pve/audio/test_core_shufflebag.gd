extends SceneTree
## Audio CORE: ShuffleBag rules.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_core_shufflebag.gd

const ShuffleBag := preload("res://audio/director/ShuffleBag.gd")
const PICKS := 1000

var _fails: int = 0
var _passes: int = 0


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
	for size: int in range(2, 13):
		_check_size(size, -1)
	# Explicit windows, including the contract's min(4, size-1) value.
	for size: int in [5, 6, 8, 12]:
		_check_size(size, mini(4, size - 1))
	_check_edge_cases()
	_check_determinism()
	print("SUMMARY: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


func _check_size(size: int, window_cfg: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1000 + size * 31 + window_cfg
	var bag = ShuffleBag.new(size, window_cfg, rng)
	var w: int = bag.get_window()
	var tag: String = "size=%d window_cfg=%d (w=%d)" % [size, window_cfg, w]
	var seq: Array[int] = []
	for i: int in range(PICKS):
		seq.append(bag.next())

	# Range.
	var in_range := true
	for v: int in seq:
		if v < 0 or v >= size:
			in_range = false
	_ok(in_range, "%s: all %d picks in [0,%d)" % [tag, PICKS, size])

	# No back-to-back repeat anywhere (this includes the boundary between bags).
	var b2b := 0
	for i: int in range(1, seq.size()):
		if seq[i] == seq[i - 1]:
			b2b += 1
	_ok(b2b == 0, "%s: no back-to-back repeats (%d found)" % [tag, b2b])

	# Sliding window: no pick equals any of the previous w picks.
	var win_viol := 0
	var min_gap := PICKS
	var last_at: Dictionary = {}
	for i: int in range(seq.size()):
		var v: int = seq[i]
		if last_at.has(v):
			var gap: int = i - int(last_at[v])
			min_gap = mini(min_gap, gap)
			if gap <= w:
				win_viol += 1
		last_at[v] = i
	_ok(win_viol == 0, "%s: no repeat within the window (min distance between repeats %d > w)" % [tag, min_gap])

	# Bag property: every aligned block of `size` picks is a permutation of 0..size-1.
	var bad_blocks := 0
	var blocks := seq.size() / size
	for b: int in range(blocks):
		var seen: Dictionary = {}
		for j: int in range(size):
			seen[seq[b * size + j]] = true
		if seen.size() != size:
			bad_blocks += 1
	_ok(bad_blocks == 0, "%s: all %d aligned bags are permutations" % [tag, blocks])

	# Coverage: every item appears in every sliding window of 2*size-1 picks.
	var cov_viol := 0
	var span: int = 2 * size - 1
	for start: int in range(0, seq.size() - span + 1):
		var seen2: Dictionary = {}
		for j: int in range(span):
			seen2[seq[start + j]] = true
		if seen2.size() != size:
			cov_viol += 1
	_ok(cov_viol == 0, "%s: every item appears within every window of %d picks" % [tag, span])

	# Counts are balanced (bag => each item count differs by at most 1).
	var counts: Array[int] = []
	counts.resize(size)
	counts.fill(0)
	for v2: int in seq:
		counts[v2] += 1
	_ok(counts.max() - counts.min() <= 1, "%s: counts balanced (min %d max %d)" % [tag, counts.min(), counts.max()])

	# GDD §9 for size >= 6 with the default window: last 4 never eligible and an item only repeats
	# after >= 70% of the pool (itself included) has played.
	if window_cfg < 0 and size >= 6:
		var need: int = int(ceil(0.7 * float(size)))
		_ok(w >= 4 and min_gap >= 5 and min_gap >= need,
			"%s: GDD rule (min repeat distance %d >= max(5, ceil(0.7*size)=%d))" % [tag, min_gap, need])

	# Not a fixed cycle (for sizes where the window leaves freedom): bag orders vary.
	if w <= size - 2 and size >= 3:
		var orders: Dictionary = {}
		for b2: int in range(blocks):
			orders[str(seq.slice(b2 * size, b2 * size + size))] = true
		_ok(orders.size() > 1, "%s: bag order varies (%d distinct orders in %d bags)" % [tag, orders.size(), blocks])


func _check_edge_cases() -> void:
	var b0 = ShuffleBag.new(0)
	_ok(b0.next() == -1, "size 0: next() returns -1")
	var b1 = ShuffleBag.new(1)
	var all_zero := true
	for i: int in range(10):
		if b1.next() != 0:
			all_zero = false
	_ok(all_zero, "size 1: always returns 0")

	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var b = ShuffleBag.new(6, -1, rng)
	for i: int in range(4):
		b.next()
	var hist: Array = b.peek_history()
	_ok(hist.size() == 4, "peek_history returns the picks made (%d)" % hist.size())
	b.set_size(3)
	var ok_resize := true
	var prev := -1
	for i: int in range(60):
		var v: int = b.next()
		if v < 0 or v >= 3 or v == prev:
			ok_resize = false
		prev = v
	_ok(ok_resize, "set_size(3): picks stay in range with no back-to-back repeat")
	b.reset()
	_ok(b.peek_history().is_empty(), "reset() clears history")
	b.set_size(0)
	_ok(b.next() == -1, "set_size(0): next() returns -1")


func _check_determinism() -> void:
	var r1 := RandomNumberGenerator.new()
	r1.seed = 424242
	var r2 := RandomNumberGenerator.new()
	r2.seed = 424242
	var a = ShuffleBag.new(9, -1, r1)
	var c = ShuffleBag.new(9, -1, r2)
	var same := true
	for i: int in range(200):
		if a.next() != c.next():
			same = false
	_ok(same, "same seed -> identical sequences")
