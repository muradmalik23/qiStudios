extends SceneTree
## LOD / streaming contract test (lod worker). Headless:
##   Godot --headless --audio-driver Dummy --path . -s res://tests/pve/map/test_lod.gd
## Checks:
##  1. CampusFarLodBuilder covers 100 % of campus buildings (total + per owner chunk) and builds < 1.5 s.
##  2. Far cells are never distance-culled (visibility_range_end == 0) and every non-empty chunk has a cell.
##  3. Streaming simulation along a campus path: at every step every non-empty chunk is either loaded
##     (full detail) or its far cell is visible -> no building is invisible at any distance band; and once
##     the cross-fade finished, loaded chunks' far cells are hidden (no permanent double draw).
##  4. Streamer radii are sane for 160 m chunks (active < preload < evict, hysteresis, coverage).
##  5. Multi-focus: an extra node in group "player" keeps its chunks loaded on the host.

const LoaderScript = preload("res://world/osm/OsmCampusLoader.gd")
const FarLodPath := "res://procgen/CampusFarLodBuilder.gd"
const StreamerPath := "res://world/streaming/ChunkStreamer3D.gd"

var _fails: int = 0
var _checks: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _ok(cond: bool, msg: String) -> void:
	_checks += 1
	if cond:
		print("  ok   ", msg)
	else:
		_fails += 1
		print("  FAIL ", msg)


func _run() -> void:
	print("[test_lod] start")
	if not LoaderScript.ensure_loaded():
		print("FAIL: OsmCampusLoader.ensure_loaded() failed")
		quit(1)
		return
	var buildings: Array = LoaderScript.get_all_buildings()
	var per_chunk: Dictionary = {}
	for b: Dictionary in buildings:
		var c: Vector2i = b.get("owner_chunk", LoaderScript.world_to_chunk(b.get("center_vec2", Vector2.ZERO)))
		per_chunk[c] = int(per_chunk.get(c, 0)) + 1

	var world := Node3D.new()
	world.name = "TestWorld"
	root.add_child(world)

	# ---- 1/2. Far LOD coverage --------------------------------------------------------------
	var fl_script: Script = load(FarLodPath)
	_ok(fl_script != null, "CampusFarLodBuilder loads")
	if fl_script == null:
		_finish()
		return
	var far: Node3D = fl_script.call(&"build", world)
	var stats: Dictionary = fl_script.get(&"last_build_stats")
	print("  far-lod stats: ", stats)
	_ok(far != null and far.get_parent() == world and far.name == "FarLod", "build(parent) returns a 'FarLod' child of parent")
	_ok(int(stats.get("buildings_total", -1)) == buildings.size(), "stats.buildings_total == loader count (%d)" % buildings.size())
	_ok(int(stats.get("buildings_in_far_lod", -1)) == buildings.size(),
		"far LOD covers 100%% of buildings (%d / %d)" % [int(stats.get("buildings_in_far_lod", -1)), buildings.size()])
	_ok(int(far.call(&"get_building_count")) == buildings.size(), "sum of per-cell counts == building count")
	var bad_cells: Array = []
	for c: Vector2i in per_chunk:
		if int(far.call(&"get_cell_building_count", c)) != int(per_chunk[c]):
			bad_cells.append(c)
	_ok(bad_cells.is_empty(), "per-owner-chunk counts match loader (mismatches: %s)" % str(bad_cells.slice(0, 8)))
	var ms: float = float(stats.get("build_ms", stats.get("total_ms", 99999.0)))
	_ok(ms < 1500.0, "far LOD build time %.0f ms < 1500 ms" % ms)
	var culled: int = 0
	var shadowless: int = 0
	for ch in far.get_children():
		if ch is GeometryInstance3D:
			var gi: GeometryInstance3D = ch
			if gi.visibility_range_end > 0.0:
				culled += 1
	_ok(culled == 0, "no far cell has a visibility_range_end (never distance-culled)")
	var non_empty: Array = LoaderScript.get_all_non_empty_chunks()
	var cell_set: Dictionary = {}
	for c in far.call(&"get_cell_chunks"):
		cell_set[c] = true
	var missing: Array = []
	for c: Vector2i in non_empty:
		if int(per_chunk.get(c, 0)) > 0 and not cell_set.has(c):
			missing.append(c)
	_ok(missing.is_empty(), "every non-empty building chunk has a far cell (missing: %s)" % str(missing.slice(0, 8)))

	# ---- 4. Radii -----------------------------------------------------------------------------
	var st_script: Script = load(StreamerPath)
	var st: Node3D = st_script.new()
	st.name = "ChunkStreamer3D"
	var cs: float = float(LoaderScript.CHUNK_SIZE_M)
	var a: float = float(st.get(&"active_radius_m"))
	var p: float = float(st.get(&"preload_radius_m"))
	var e: float = float(st.get(&"evict_radius_m"))
	print("  radii active=%.0f preload=%.0f evict=%.0f chunk=%.0f mounts/frame=%d budget=%.1fms" % [a, p, e, cs, int(st.get(&"max_mounts_per_frame")), float(st.get(&"mount_time_budget_ms"))])
	_ok(a < p and p < e, "active < preload < evict")
	_ok(a >= cs * 1.5, "active radius >= 1.5 chunks (focus chunk + all neighbours fully detailed)")
	_ok(e - p >= 0.25 * cs, "evict hysteresis >= 0.25 chunk (no mount/evict thrash)")
	_ok(e <= 4.0 * cs, "evict radius <= 4 chunks (bounded loaded set)")
	_ok(int(st.get(&"max_mounts_per_frame")) >= 1, "mount budget >= 1 per frame")

	# ---- 3. Streaming simulation ----------------------------------------------------------------
	st.set(&"enable_patrol_spawning", false)
	st.set(&"building_builder_cb", func() -> Variant: return null)
	st.set(&"street_life_builder_cb", func() -> Variant: return null)
	var focus := Node3D.new()
	focus.name = "Focus"
	world.add_child(focus)
	world.add_child(st)
	st.call(&"setup", focus, null, {"enable_patrol_spawning": false})
	await process_frame
	var bounds: Rect2 = LoaderScript.get_bounds_rect()
	print("  campus bounds: ", bounds)
	var path: Array[Vector2] = []
	# diagonal sweep + a cross sweep + a fast jump (teleport) to the opposite corner
	for i in 13:
		path.append(bounds.position + bounds.size * (float(i) / 12.0))
	for i in 9:
		path.append(Vector2(bounds.position.x + bounds.size.x * (float(i) / 8.0), bounds.get_center().y))
	path.append(bounds.position + Vector2(bounds.size.x, 0.0))
	path.append(bounds.position + Vector2(0.0, bounds.size.y))
	var gaps: int = 0
	var gap_examples: Array = []
	var doubles_after_fade: int = 0
	var max_loaded: int = 0
	for pt: Vector2 in path:
		focus.global_position = Vector3(pt.x, 0.0, pt.y)
		st.call(&"force_update_streaming", focus.global_position, true)
		max_loaded = maxi(max_loaded, int(st.call(&"get_loaded_chunk_count")))
		for c: Vector2i in non_empty:
			if int(per_chunk.get(c, 0)) == 0:
				continue
			var loaded: bool = bool(st.call(&"is_chunk_loaded", c))
			var far_vis: bool = bool(far.call(&"is_chunk_far_visible", c))
			if not loaded and not far_vis:
				gaps += 1
				if gap_examples.size() < 6:
					gap_examples.append([pt, c])
		# let the cross-fade finish (0.45 s)
		for k in 40:
			await process_frame
		var t_end: int = Time.get_ticks_msec() + 600
		while Time.get_ticks_msec() < t_end:
			await process_frame
		for c2 in st.call(&"get_loaded_chunks"):
			if bool(far.call(&"is_chunk_far_visible", c2)):
				doubles_after_fade += 1
	print("  sim: %d positions, max loaded chunks %d" % [path.size(), max_loaded])
	_ok(gaps == 0, "no chunk is invisible (neither loaded nor far-visible) at any position (gaps=%d %s)" % [gaps, str(gap_examples)])
	_ok(doubles_after_fade == 0, "far cells of loaded chunks are hidden after the cross-fade (%d lingering)" % doubles_after_fade)
	_ok(max_loaded <= 40, "loaded chunk count bounded (max %d <= 40)" % max_loaded)

	# ---- 5. Multi-focus via group "player" ------------------------------------------------------
	var c_a: Vector2 = bounds.position + bounds.size * 0.3
	var c_b: Vector2 = bounds.position + bounds.size * 0.7
	var other := Node3D.new()
	other.name = "OtherPlayer"
	other.add_to_group(&"player")
	world.add_child(other)
	other.global_position = Vector3(c_b.x, 0.0, c_b.y)
	focus.global_position = Vector3(c_a.x, 0.0, c_a.y)
	st.call(&"force_update_streaming", focus.global_position, true)
	var cb_chunk: Vector2i = LoaderScript.world_to_chunk(c_b)
	var near_b: int = 0
	var near_b_loaded: int = 0
	for c3: Vector2i in non_empty:
		if float(st.call(&"get_chunk_distance_m", c3, c_b)) <= a:
			near_b += 1
			if bool(st.call(&"is_chunk_loaded", c3)):
				near_b_loaded += 1
	_ok(near_b == near_b_loaded, "host streams the active ring around a second group-'player' node (%d/%d loaded near %s)" % [near_b_loaded, near_b, str(cb_chunk)])
	st.set(&"include_player_group_foci", false)
	st.call(&"force_update_streaming", focus.global_position, true)
	var still: int = 0
	for c4: Vector2i in non_empty:
		if float(st.call(&"get_chunk_distance_m", c4, c_b)) <= a and float(st.call(&"get_chunk_distance_m", c4, c_a)) > e:
			if bool(st.call(&"is_chunk_loaded", c4)):
				still += 1
	_ok(still == 0, "include_player_group_foci=false evicts the other player's ring (%d left)" % still)
	var stats2: Dictionary = st.call(&"get_streaming_stats")
	_ok(stats2.has("loaded_count") and stats2.has("max_mount_ms") and stats2.has("extra_foci_count"), "get_streaming_stats keeps old keys + new timing keys")
	_finish()


func _finish() -> void:
	if _fails == 0:
		print("PASS: test_lod (%d checks)" % _checks)
		quit(0)
	else:
		print("FAIL: test_lod (%d/%d checks failed)" % [_fails, _checks])
		quit(1)
