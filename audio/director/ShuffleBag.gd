extends RefCounted
## Anti-repeat picker (Audio CORE). No class_name: use
## `const ShuffleBag := preload("res://audio/director/ShuffleBag.gd")`.
##
## Rules:
## * Fisher-Yates bag: every index 0..size-1 is returned exactly once per bag before
##   any index repeats.
## * Sliding no-repeat window `w`: a pick is never equal to any of the previous `w`
##   picks, including across bag refills. With w >= 1 this means there is never a
##   back-to-back repeat.
## * Default window (no_repeat_window < 0):
##     size <= 3 -> 1 (only "no back-to-back"; a bigger window would force a fixed cycle)
##     size >= 4 -> clamp(max(4, ceil(0.7 * size) - 1), 1, size - 2)
##   For size >= 6 that gives the GDD §9 rule: the last 4 picks are never eligible, and an
##   item only repeats after at least 70% of the pool (itself included) has played.
##   `size - 2` is the upper bound so a refill is never forced into the previous order.
## * An explicit window is clamped to [0, size - 1]. w == size - 1 is legal but makes the
##   order a fixed cycle after the first bag.
##
## Refill algorithm: an item played k picks ago (k = 0 is the last pick) may only be placed
## at new-bag position j >= w - k. Positions are filled front to back, each picking uniformly
## among the items already allowed there. At position j there are always size - w >= 1 allowed
## unused items, so the fill never gets stuck.

const HISTORY_CAP: int = 64

var _size: int = 0
var _window_cfg: int = -1
var _rng: RandomNumberGenerator = null
var _owns_rng: bool = false
## Upcoming picks; index 0 is returned next.
var _bag: Array[int] = []
## Most recent pick is at the end.
var _history: Array[int] = []
var _refills: int = 0


func _init(size: int = 0, no_repeat_window: int = -1, rng: RandomNumberGenerator = null) -> void:
	if rng == null:
		_rng = RandomNumberGenerator.new()
		_rng.randomize()
		_owns_rng = true
	else:
		_rng = rng
	_window_cfg = no_repeat_window
	_size = maxi(0, size)


func next() -> int:
	if _size <= 0:
		return -1
	if _size == 1:
		_push_history(0)
		return 0
	if _bag.is_empty():
		_refill()
	var v: int = _bag.pop_front()
	_push_history(v)
	return v


func set_size(n: int) -> void:
	n = maxi(0, n)
	if n == _size:
		return
	_size = n
	_bag.clear()
	# Keep only history entries that are still valid indices, so the window still
	# applies after a resize.
	var kept: Array[int] = []
	for h: int in _history:
		if h < _size:
			kept.append(h)
	_history = kept


func get_size() -> int:
	return _size


func set_window(no_repeat_window: int) -> void:
	_window_cfg = no_repeat_window
	_bag.clear()


func get_window() -> int:
	return effective_window(_size, _window_cfg)


func set_rng(rng: RandomNumberGenerator) -> void:
	if rng != null:
		_rng = rng
		_owns_rng = false


func reseed(seed_value: int) -> void:
	## Reseeds the bag's RNG (only meaningful if it owns its RNG) and drops the pending bag
	## and history, so the sequence after this call is deterministic.
	if _owns_rng:
		_rng.seed = seed_value
	reset()


func reset() -> void:
	_bag.clear()
	_history.clear()
	_refills = 0


func peek_history() -> Array:
	return _history.duplicate()


func get_refill_count() -> int:
	return _refills


static func effective_window(size: int, cfg: int) -> int:
	if size <= 1:
		return 0
	if cfg >= 0:
		return clampi(cfg, 0, size - 1)
	if size <= 3:
		return 1
	var gdd: int = int(ceil(0.7 * float(size))) - 1
	return clampi(maxi(4, gdd), 1, size - 2)


func _push_history(v: int) -> void:
	_history.append(v)
	if _history.size() > HISTORY_CAP:
		_history.pop_front()


func _refill() -> void:
	_refills += 1
	var w: int = effective_window(_size, _window_cfg)
	# release[i] = first new-bag position where item i may be placed.
	var release: PackedInt32Array = PackedInt32Array()
	release.resize(_size)
	release.fill(0)
	if w > 0 and not _history.is_empty():
		var hn: int = _history.size()
		for k: int in range(mini(w, hn)):
			var item: int = _history[hn - 1 - k]
			if item >= 0 and item < _size:
				release[item] = maxi(release[item], w - k)
	var unused: Array[int] = []
	for i: int in range(_size):
		unused.append(i)
	_bag.clear()
	for j: int in range(_size):
		var allowed: Array[int] = []
		for item: int in unused:
			if release[item] <= j:
				allowed.append(item)
		var pick: int
		if allowed.is_empty():
			# Unreachable for w <= size - 1; kept so a corrupt state can't stall.
			pick = unused[0]
		else:
			pick = allowed[_rng.randi_range(0, allowed.size() - 1)]
		_bag.append(pick)
		unused.erase(pick)
