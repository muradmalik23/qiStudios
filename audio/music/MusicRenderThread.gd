extends RefCounted
## BOILER DOWN MusicRenderThread: renders MusicDirector's decks / stingers off the main thread.
##
## Ownership: every MusicDeck and the shared MusicSynth live on the render thread (built there from "make"
## commands, rendered there, primed there, freed there). The main thread never touches them; it only
##   - sends commands (make / layer gains / remove) through a mutex-protected queue, and
##   - pops finished 1024-frame chunks from each deck's ring (pop_into -> AudioStreamGeneratorPlayback).
## Each ring is kept RING_TARGET frames (~250 ms) ahead; the generator buffer adds GEN_BUFFER_SEC on top.
## The thread also publishes each deck's scheduled bar infos (bar_info) so the main thread's bar clock never
## has to call into ProceduralComposer, plus render stats (frames, CPU, synth cache size).
## When Thread.start fails (or the owner asks for it) the same code runs inline via run_inline(budget).
## stop() joins the thread (bounded by one 1024-frame slice / one synthesis slice) and drops everything.
## No class_name (project rule): const RenderThread := preload("res://audio/music/MusicRenderThread.gd")

const Synth := preload("res://audio/music/MusicSynth.gd")
const Deck := preload("res://audio/music/MusicDeck.gd")

const SR := Synth.SR
const SLICE := 1024
const RING_TARGET := 8000           # frames rendered ahead per deck (250 ms at 32 kHz)
const IDLE_SLEEP_MS := 3
const WORK_SLICE_USEC := 1500       # background note synthesis per step when every ring is full
const MAX_PUB_BARS := 48

enum { OP_MAKE, OP_GAINS, OP_REMOVE }

var threaded := false
## Caller-thread results of the last pop_into / peek (main thread only).
var last_frames: int = 0
var last_done: bool = false
var last_busy: bool = false         # last pop_into found the lock taken and skipped (no data pushed)
var busy_skips: int = 0             # pop_into calls skipped because the lock was taken
var _thread: Thread = null
var _mx := Mutex.new()
var _quit := false
var _cmds: Array = []
## id -> {"chunks": Array[PackedVector2Array], "frames": int, "done": bool, "bars": {bar: info}}  (under _mx)
var _rings: Dictionary = {}
# ---- stats (under _mx)
var _st_frames: int = 0
var _st_usec: int = 0
var _st_slice_max: int = 0
var _st_cache: int = 0
var _st_steps: int = 0
# ---- render-thread owned (touched by the caller only after stop() has joined, or in inline mode)
var _synth = null
var _decks: Dictionary = {}         # id -> {"deck": MusicDeck, "len": int, "pub": int}


# =====================================================================================  lifecycle (main)
func start() -> bool:
	if _thread != null:
		return threaded
	_quit = false
	_thread = Thread.new()
	if _thread.start(_loop, Thread.PRIORITY_NORMAL) == OK:
		threaded = true
	else:
		_thread = null
		threaded = false
	return threaded


## Joins the render thread and frees every deck / the synth. Idempotent.
func stop() -> void:
	_mx.lock()
	_quit = true
	_mx.unlock()
	if _thread != null:
		if _thread.is_started():
			_thread.wait_to_finish()
		_thread = null
	threaded = false
	_decks.clear()
	if _synth != null:
		_synth.clear()
	_synth = null
	_mx.lock()
	_cmds.clear()
	_rings.clear()
	_st_cache = 0
	_mx.unlock()


func is_running() -> bool:
	return _thread != null and _thread.is_alive()


# =====================================================================================  commands (main)
## Builds a deck on the render thread (custom_bars: stinger timeline, else composer state) and starts filling
## its ring. prime_all: schedule the whole custom timeline for background synthesis (stingers).
func make_deck(id: int, state: StringName, seed: int, custom_bars: Array, gains: PackedFloat32Array, prime_all: bool) -> void:
	_mx.lock()
	_rings[id] = {"chunks": [], "frames": 0, "done": false, "bars": {}}
	_cmds.append({"op": OP_MAKE, "id": id, "state": state, "seed": seed, "bars": custom_bars, "gains": gains, "all": prime_all})
	_mx.unlock()


func set_gains(id: int, gains: PackedFloat32Array) -> void:
	_mx.lock()
	_cmds.append({"op": OP_GAINS, "id": id, "gains": gains})
	_mx.unlock()


func remove(id: int) -> void:
	_mx.lock()
	_rings.erase(id)
	_cmds.append({"op": OP_REMOVE, "id": id})
	_mx.unlock()


# =====================================================================================  reads (main)
## Moves whole chunks (up to `room` frames) from the deck's ring into the generator. Never blocks on the
## renderer: the lock only guards the chunk list. Returns the frames pushed. capture (optional Array): the
## pushed chunks are appended to it (debug previews of the exact ring output).
## Also sets last_frames / last_done (ring state after the pop) so the caller needs a single lock per deck.
## Never waits: if the render thread holds the lock right now (it only does so for a few microseconds, but
## the OS may preempt it there) nothing is pushed this frame, last_busy is set, and the generator's own
## 500 ms buffer covers the gap.
func pop_into(id: int, pb: AudioStreamGeneratorPlayback, room: int, capture = null) -> int:
	var take: Array = []
	var n := 0
	if not _mx.try_lock():
		last_busy = true
		busy_skips += 1
		return 0
	last_busy = false
	var r = _rings.get(id)
	if r != null:
		var ch: Array = r["chunks"]
		while not ch.is_empty() and n + (ch[0] as PackedVector2Array).size() <= room:
			var c: PackedVector2Array = ch.pop_front()
			n += c.size()
			take.append(c)
		r["frames"] = int(r["frames"]) - n
		last_frames = int(r["frames"])
		last_done = bool(r["done"])
	else:
		last_frames = 0
		last_done = false
	_mx.unlock()
	for c in take:
		pb.push_buffer(c)
		if capture != null:
			capture.append(c)
	return n


## Ring frames of a deck; sets last_done too (one lock).
func peek(id: int) -> int:
	_mx.lock()
	var r = _rings.get(id)
	last_frames = int(r["frames"]) if r != null else 0
	last_done = bool(r["done"]) if r != null else false
	_mx.unlock()
	return last_frames


func ring_frames(id: int) -> int:
	_mx.lock()
	var r = _rings.get(id)
	var f: int = int(r["frames"]) if r != null else 0
	_mx.unlock()
	return f


## True once a custom (stinger) timeline has been rendered completely.
func ring_done(id: int) -> bool:
	_mx.lock()
	var r = _rings.get(id)
	var d: bool = bool(r["done"]) if r != null else false
	_mx.unlock()
	return d


## Composer bar info of `bar` for this deck as scheduled by the renderer ({} until published).
func bar_info(id: int, bar: int) -> Dictionary:
	_mx.lock()
	var r = _rings.get(id)
	var inf: Dictionary = (r["bars"] as Dictionary).get(bar, {}) if r != null else {}
	_mx.unlock()
	return inf


func stats() -> Dictionary:
	_mx.lock()
	var d := {"frames": _st_frames, "usec": _st_usec, "slice_max_usec": _st_slice_max, "cache_bytes": _st_cache,
		"rings": _rings.size(), "queued_cmds": _cmds.size(), "steps": _st_steps}
	_mx.unlock()
	d["threaded"] = threaded
	d["busy_skips"] = busy_skips
	return d


## Inline fallback (no thread): do render work on the caller's thread for up to budget_usec.
func run_inline(budget_usec: int) -> void:
	var t0 := Time.get_ticks_usec()
	while Time.get_ticks_usec() - t0 < budget_usec:
		if not _step():
			break


# =====================================================================================  render thread
func _loop() -> void:
	while not _should_quit():
		if not _step():
			OS.delay_msec(IDLE_SLEEP_MS)


func _should_quit() -> bool:
	_mx.lock()
	var q := _quit
	_mx.unlock()
	return q


## One unit of work: apply queued commands, then render one slice for the emptiest ring below RING_TARGET,
## else one background synthesis slice. Returns false when there was nothing to do.
func _step() -> bool:
	_mx.lock()
	var cmds: Array = _cmds
	_cmds = []
	_mx.unlock()
	for c in cmds:
		_apply(c)
	var best_id := -1
	var best_frames := RING_TARGET
	_mx.lock()
	for id in _decks:
		var r = _rings.get(id)
		if r == null or bool(r["done"]):
			continue
		var f: int = int(r["frames"])
		if f < best_frames:
			best_frames = f
			best_id = id
	_mx.unlock()
	if best_id >= 0:
		_render_one(best_id)
		return true
	if _synth != null and _synth.pending_jobs() > 0:
		_synth.work(WORK_SLICE_USEC)
		_mx.lock()
		_st_cache = _synth.cache_bytes()
		_st_steps += 1
		_mx.unlock()
		return true
	return not cmds.is_empty()


func _apply(c: Dictionary) -> void:
	var id: int = int(c["id"])
	match int(c["op"]):
		OP_MAKE:
			_mx.lock()
			var alive := _rings.has(id)
			_mx.unlock()
			if not alive:
				return   # removed before it was built
			if _synth == null:
				_synth = Synth.new()
			var cb: Array = c["bars"]
			var deck = Deck.new(_synth, c["state"], int(c["seed"]), 0, cb)
			deck.set_layer_gains(c["gains"])
			var e := {"deck": deck, "len": deck.custom_length_samples() if not cb.is_empty() else 0, "pub": -1}
			if bool(c["all"]):
				deck.prime_all()
			else:
				deck.prime()
			var bars := _collect_bars(e)
			_mx.lock()
			var r = _rings.get(id)
			if r != null:
				_merge_bars(r, bars)
				_decks[id] = e
			_st_cache = _synth.cache_bytes()
			_mx.unlock()
		OP_GAINS:
			if _decks.has(id):
				_decks[id]["deck"].set_layer_gains(c["gains"])
		OP_REMOVE:
			_decks.erase(id)


func _render_one(id: int) -> void:
	var e: Dictionary = _decks[id]
	var deck = e["deck"]
	var u0 := Time.get_ticks_usec()
	var frames: PackedVector2Array = deck.render(SLICE)
	var us: int = Time.get_ticks_usec() - u0
	var length: int = int(e["len"])
	var done: bool = length > 0 and int(deck.stream_pos) >= length
	var bars := _collect_bars(e)
	_mx.lock()
	var r = _rings.get(id)
	if r != null:
		(r["chunks"] as Array).append(frames)
		r["frames"] = int(r["frames"]) + frames.size()
		r["done"] = done
		_merge_bars(r, bars)
	_st_frames += frames.size()
	_st_usec += us
	_st_slice_max = maxi(_st_slice_max, us)
	_st_cache = _synth.cache_bytes() if _synth != null else 0
	_st_steps += 1
	_mx.unlock()
	if r == null:
		_decks.erase(id)


## New entries of deck.scheduled since the last publish: [[bar, info_copy], ...]. Render thread only.
func _collect_bars(e: Dictionary) -> Array:
	var out: Array = []
	var pub: int = int(e["pub"])
	for s in e["deck"].scheduled:
		var b: int = int(s[0])
		if b > pub:
			out.append([b, (s[2] as Dictionary).duplicate()])
			pub = b
	e["pub"] = pub
	return out


## Caller holds _mx.
func _merge_bars(r: Dictionary, bars: Array) -> void:
	if bars.is_empty():
		return
	var d: Dictionary = r["bars"]
	for p in bars:
		d[int(p[0])] = p[1]
	if d.size() > MAX_PUB_BARS:
		var keys: Array = d.keys()
		keys.sort()
		for i in range(keys.size() - MAX_PUB_BARS):
			d.erase(keys[i])
