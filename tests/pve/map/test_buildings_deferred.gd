extends SceneTree
## MAP team perf test: main-thread cost of every deferred landmark / legacy flagship / EXTRA item.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/map/test_buildings_deferred.gd
## Phase A: prewarm_all() must return quickly (non-blocking); before prewarm completes, build_next_deferred must
##          requeue instead of blocking. Phase B: wait for prewarm, then pump ONE item per frame (like
##          ChunkStreamer3D) for every chunk that has deferred work, and report per-item main-thread ms.

const Loader := preload("res://world/osm/OsmCampusLoader.gd")
const Extruder := preload("res://procgen/OsmBuildingExtruder.gd")
const Registry := preload("res://procgen/CampusLandmarkRegistry.gd")
const CHUNK := 160.0
const BUDGET_MS := 4.0

var _fails: int = 0
var _phase: int = 0
var _t_wait: int = 0
var _chunks: Array = []
var _ci: int = -1
var _payload: Dictionary = {}
var _root: Node3D = null
var _early_ms: float = 0.0
var _early_calls: int = 0
var _frames: int = 0


func _check(cond: bool, label: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + label)
	if not cond:
		_fails += 1


func _init() -> void:
	_check(Loader.ensure_loaded(), "loader ensure_loaded")
	Extruder.prepare_threaded_build()
	var cs: Dictionary = {}
	for id: Variant in Registry.get_all_ids():
		var b: Dictionary = Loader.get_building_by_id(str(id))
		if not b.is_empty():
			var c: Vector2 = b.get("center_vec2", Vector2.ZERO) as Vector2
			cs[Vector2i(floori(c.x / CHUNK), floori(c.y / CHUNK))] = true
	for e: Dictionary in Registry.EXTRAS:
		var p: Vector3 = e["pos"]
		cs[Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))] = true
	for b2: Dictionary in Loader.get_flagship_walkable_buildings():
		var c2: Vector2 = b2.get("center_vec2", Vector2.ZERO) as Vector2
		cs[Vector2i(floori(c2.x / CHUNK), floori(c2.y / CHUNK))] = true
	# legacy builders that are deferred without being flagships (steeples / domes / bell tower)
	for b3: Dictionary in Loader.get_all_buildings():
		var rs: String = str(b3.get("roof_shape", ""))
		if rs == "spired_tower" or rs == "dome" or str(b3.get("short_code", "")) == "BELL":
			var c3: Vector2 = b3.get("center_vec2", Vector2.ZERO) as Vector2
			cs[Vector2i(floori(c3.x / CHUNK), floori(c3.y / CHUNK))] = true
	# optional: every chunk along lod's flythrough route (--route) to catch items only seen in-game
	if "--route" in OS.get_cmdline_user_args():
		for ch: Vector2i in Loader.get_all_non_empty_chunks():
			var cx0: float = (float(ch.x) + 0.5) * CHUNK
			var cz0: float = (float(ch.y) + 0.5) * CHUNK
			if (absf(cx0 - 330.0) < 260.0) or (cz0 < -400.0 and cz0 > -700.0):
				cs[ch] = true
	_chunks = cs.keys()
	print("INFO: %d chunks with deferred work candidates" % _chunks.size())
	var t0: int = Time.get_ticks_usec()
	var started: int = Registry.prewarm_all()
	var pw_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	print("INFO: prewarm_all started %d background prewarms in %.1f ms (main)" % [started, pw_ms])
	_check(started > 0, "prewarm_all started background work")
	_t_wait = Time.get_ticks_msec()


func _process(_delta: float) -> bool:
	_frames += 1
	if _phase == 0:
		# Phase A: pump one item per frame on the first chunk while prewarm is still running.
		if _payload.is_empty():
			_payload = Extruder.generate_chunk_payload(_chunks[0] as Vector2i, {})
			_root = Extruder.instantiate_chunk_payload(_payload)
		if not Registry.is_prewarm_done() or not Extruder.is_legacy_prewarm_done():
			if Extruder.deferred_remaining(_payload) > 0:
				var t: int = Time.get_ticks_usec()
				Extruder.build_next_deferred(_payload, _root)
				_early_ms = maxf(_early_ms, float(Time.get_ticks_usec() - t) / 1000.0)
				_early_calls += 1
			if Time.get_ticks_msec() - _t_wait > 180000:
				_check(false, "prewarm finished within 180 s")
				_phase = 1
			return false
		var wait_s: float = float(Time.get_ticks_msec() - _t_wait) / 1000.0
		print("INFO: prewarm done after %.1f s; %d early pump calls, worst %.2f ms" % [wait_s, _early_calls, _early_ms])
		_root.free()
		_root = null
		_payload = {}
		Extruder.reset_deferred_stats()
		_phase = 1
		return false
	if _phase == 1:
		# Phase B: one deferred item per frame, chunk after chunk.
		if _payload.is_empty() or Extruder.deferred_remaining(_payload) == 0:
			if _root != null:
				_root.free()
				_root = null
			_ci += 1
			if _ci >= _chunks.size():
				_phase = 2
				return false
			_payload = Extruder.generate_chunk_payload(_chunks[_ci] as Vector2i, {})
			_root = Extruder.instantiate_chunk_payload(_payload)
			return false
		Extruder.build_next_deferred(_payload, _root)
		return false
	# Report
	var st: Dictionary = Extruder.get_deferred_stats()
	var items: Dictionary = st["items"] as Dictionary
	var keys: Array = items.keys()
	keys.sort_custom(func(a: Variant, b: Variant) -> bool: return float(items[a]["ms"]) > float(items[b]["ms"]))
	var over: int = 0
	for k: Variant in keys:
		var it: Dictionary = items[k]
		if float(it["ms"]) >= BUDGET_MS:
			over += 1
		print("INFO: item %-40s %-8s %7.2f ms forced=%s waited=%s" % [str(k), str(it["kind"]), float(it["ms"]), str(it.get("forced", false)), str(it.get("waited", false))])
	print("INFO: %d deferred items, %d >= %.0f ms, worst %.2f ms (%s)" % [keys.size(), over, BUDGET_MS, float(st["worst_ms"]), str(st["worst_key"])])
	_check(keys.size() > 0, "deferred items were built")
	_check(_early_ms < BUDGET_MS * 4.0, "pump before prewarm completes does not block (worst %.2f ms)" % _early_ms)
	_check(float(st["worst_ms"]) < BUDGET_MS, "every deferred item <= %.0f ms on main (worst %.2f ms %s)" % [BUDGET_MS, float(st["worst_ms"]), str(st["worst_key"])])
	print("RESULT: %s" % ("PASS" if _fails == 0 else "FAIL (%d)" % _fails))
	Extruder.clear_cache()   # waits for background builds, frees templates
	quit(0 if _fails == 0 else 1)
	return true
