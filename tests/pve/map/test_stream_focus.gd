extends SceneTree
## Stream-focus contract test (lod worker; docs/pve/requests/match_to_map_stream_preload.md). Headless:
##   Godot --headless --audio-driver Dummy --path . -s res://tests/pve/map/test_stream_focus.gd
## ChunkStreamer3D.request_stream_focus(pos, radius, duration) must:
##  1. mount the campus chunks around a far point and get TerrainStreamer ground collision there (ray hits),
##  2. load RoadStreamer chunks around a focus beyond the road unload radius,
##  3. never evict the real player's area meanwhile,
##  4. extend the expiry when called again for the same pos,
##  5. expire: afterwards the far chunks / collision tiles are released again.

const LoaderScript = preload("res://world/osm/OsmCampusLoader.gd")
const StreamerPath := "res://world/streaming/ChunkStreamer3D.gd"
const TerrainPath := "res://procgen/terrain/TerrainStreamer.gd"
const RoadsBuilderPath := "res://procgen/roads/RoadNetworkBuilder.gd"
const TerrainData := preload("res://procgen/terrain/TerrainData.gd")

const PLAYER_POS := Vector3(0.0, 0.3, 42.0)
const FAR_POS := Vector3(-360.0, 0.0, -1000.0)  # Slayter Hill, ~1.1 km from spawn (outside every evict radius)
const FOCUS_RADIUS := 200.0
const FOCUS_DURATION := 2.0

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


func _ray(space: PhysicsDirectSpaceState3D, x: float, z: float) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, 400.0, z), Vector3(x, -400.0, z)))


func _frames(n: int) -> void:
	for i in n:
		await process_frame
	await physics_frame


func _wait_until_ms(t_ms: int) -> void:
	while Time.get_ticks_msec() < t_ms:
		await process_frame


func _run() -> void:
	print("[test_stream_focus] start")
	if not LoaderScript.ensure_loaded():
		print("FAIL: OsmCampusLoader.ensure_loaded() failed")
		quit(1)
		return
	var world := Node3D.new()
	world.name = "TestWorld"
	root.add_child(world)
	var ground := Node3D.new()
	ground.name = "CampusGround"
	world.add_child(ground)
	var body := StaticBody3D.new()
	body.name = "CampusApronStaticBody"
	ground.add_child(body)
	var player := Node3D.new()
	player.name = "Player"
	player.add_to_group(&"player")
	world.add_child(player)
	player.global_position = PLAYER_POS
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.global_position = PLAYER_POS + Vector3(0.0, 2.0, 0.0)
	cam.current = true

	var terrain_script: Script = load(TerrainPath)
	var terrain: Node3D = terrain_script.call(&"build", ground)
	if terrain != null and terrain.get_parent() == null:
		ground.add_child(terrain)
	_ok(terrain != null, "TerrainStreamer built")
	var roads_script: Script = load(RoadsBuilderPath)
	var rn: Node3D = roads_script.call(&"build", world)
	_ok(rn != null, "RoadNetwork built")

	var st: Node3D = (load(StreamerPath) as Script).new()
	st.name = "ChunkStreamer3D"
	st.set(&"enable_patrol_spawning", false)
	st.set(&"building_builder_cb", func() -> Variant: return null)
	st.set(&"street_life_builder_cb", func() -> Variant: return null)
	world.add_child(st)
	st.call(&"setup", player, null, {"enable_patrol_spawning": false})
	_ok(st.has_method(&"request_stream_focus"), "ChunkStreamer3D.request_stream_focus exists")
	if not st.has_method(&"request_stream_focus"):
		_finish(world)
		return

	await _frames(120)
	var space: PhysicsDirectSpaceState3D = body.get_world_3d().direct_space_state
	var active: float = float(st.get(&"active_radius_m"))
	var evict: float = float(st.get(&"evict_radius_m"))
	var non_empty: Array = LoaderScript.get_all_non_empty_chunks()
	var player_xz := Vector2(PLAYER_POS.x, PLAYER_POS.z)
	var far_xz := Vector2(FAR_POS.x, FAR_POS.z)
	var player_ring: Array[Vector2i] = []
	var far_ring: Array[Vector2i] = []
	for c: Vector2i in non_empty:
		if float(st.call(&"get_chunk_distance_m", c, player_xz)) <= active:
			player_ring.append(c)
		var df: float = float(st.call(&"get_chunk_distance_m", c, far_xz))
		if df <= FOCUS_RADIUS + 80.0 and float(st.call(&"get_chunk_distance_m", c, player_xz)) > evict:
			far_ring.append(c)
	var pr_loaded: int = 0
	for c: Vector2i in player_ring:
		if bool(st.call(&"is_chunk_loaded", c)):
			pr_loaded += 1
	_ok(not player_ring.is_empty() and pr_loaded == player_ring.size(), "baseline: player ring loaded (%d/%d)" % [pr_loaded, player_ring.size()])
	_ok(not far_ring.is_empty(), "far ring has campus chunks (%d)" % far_ring.size())
	var far_before: int = 0
	for c: Vector2i in far_ring:
		if bool(st.call(&"is_chunk_loaded", c)):
			far_before += 1
	_ok(far_before == 0, "baseline: far ring not loaded (%d)" % far_before)
	var r0: Dictionary = _ray(space, FAR_POS.x, FAR_POS.z)
	_ok(r0.is_empty(), "baseline: no ground collision at the far point")

	# road chunk beyond the road unload radius (1400 m) of the camera
	var road_key := Vector2i(999999, 999999)
	var road_files: Dictionary = rn.get(&"_files") if rn != null else {}
	var best: float = INF
	for k: Vector2i in road_files:
		var ctr := Vector2((float(k.x) + 0.5) * 160.0, (float(k.y) + 0.5) * 160.0)
		var dd: float = ctr.distance_to(player_xz)
		if dd > 1700.0 and dd < best:
			best = dd
			road_key = k
	var road_pos := Vector3((float(road_key.x) + 0.5) * 160.0, 0.0, (float(road_key.y) + 0.5) * 160.0)
	var road_name := "RoadChunk_%d_%d" % [road_key.x, road_key.y]
	_ok(rn != null and rn.get_node_or_null(road_name) == null, "baseline: road chunk %s (%.0f m away) not loaded" % [road_name, best])

	# ---- request ---------------------------------------------------------------------------------
	var t0: int = Time.get_ticks_msec()
	st.call(&"request_stream_focus", FAR_POS, FOCUS_RADIUS, FOCUS_DURATION)
	st.call(&"request_stream_focus", road_pos, FOCUS_RADIUS, FOCUS_DURATION)
	_ok(int(st.call(&"get_stream_focus_count")) == 2, "two foci registered")
	var hit_ms: int = -1
	var r1: Dictionary = {}
	while Time.get_ticks_msec() - t0 < 1400:
		await physics_frame
		r1 = _ray(space, FAR_POS.x, FAR_POS.z)
		if not r1.is_empty():
			hit_ms = Time.get_ticks_msec() - t0
			break
	_ok(not r1.is_empty(), "ground ray hits at the focus point (after %d ms)" % hit_ms)
	if not r1.is_empty():
		var dy: float = absf(float((r1["position"] as Vector3).y) - TerrainData.height_at(FAR_POS.x, FAR_POS.z))
		_ok(dy < 0.1, "hit is the terrain surface (dy %.3f m)" % dy)
	var edge_hits: int = 0
	var t_disc: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_disc < 1500:
		edge_hits = 0
		for a_i in 8:
			var ang: float = TAU * float(a_i) / 8.0
			var q: Vector2 = far_xz + Vector2(cos(ang), sin(ang)) * (FOCUS_RADIUS * 0.6)
			if not _ray(space, q.x, q.y).is_empty():
				edge_hits += 1
		if edge_hits == 8:
			break
		await physics_frame
	_ok(edge_hits == 8, "ground collision across the focus disc (%d/8 at 0.6 r, %d ms after request)" % [edge_hits, Time.get_ticks_msec() - t0])
	await _frames(40)
	var far_loaded: int = 0
	for c: Vector2i in far_ring:
		if bool(st.call(&"is_chunk_loaded", c)):
			far_loaded += 1
	_ok(far_loaded == far_ring.size(), "campus chunks within the focus radius mounted (%d/%d)" % [far_loaded, far_ring.size()])
	pr_loaded = 0
	for c: Vector2i in player_ring:
		if bool(st.call(&"is_chunk_loaded", c)):
			pr_loaded += 1
	_ok(pr_loaded == player_ring.size(), "player ring not evicted while focused (%d/%d)" % [pr_loaded, player_ring.size()])
	_ok(not _ray(space, PLAYER_POS.x, PLAYER_POS.z).is_empty(), "player ground collision kept")
	var t_road: int = Time.get_ticks_msec()
	while rn != null and rn.get_node_or_null(road_name) == null and Time.get_ticks_msec() - t_road < 1000:
		await process_frame
	_ok(rn != null and rn.get_node_or_null(road_name) != null, "RoadStreamer loads %s around the focus" % road_name)

	# ---- extend: same pos again at ~1.5 s -> expiry t0 + 3.5 s ----------------------------------
	await _wait_until_ms(t0 + 1500)
	st.call(&"request_stream_focus", FAR_POS, FOCUS_RADIUS, FOCUS_DURATION)
	_ok(int(st.call(&"get_stream_focus_count")) == 2, "re-request for the same pos does not add a focus")
	await _wait_until_ms(t0 + 2600)
	var pts: PackedVector3Array = st.call(&"get_stream_focus_points")
	_ok(pts.size() == 1 and Vector2(pts[0].x, pts[0].y).distance_to(far_xz) < 1.0,
		"at 2.6 s only the re-requested focus is live (extended; the road one expired) (%d)" % pts.size())
	await _frames(10)
	far_loaded = 0
	for c: Vector2i in far_ring:
		if bool(st.call(&"is_chunk_loaded", c)):
			far_loaded += 1
	_ok(far_loaded == far_ring.size(), "extended focus still holds its chunks (%d/%d)" % [far_loaded, far_ring.size()])

	# ---- expire --------------------------------------------------------------------------------
	await _wait_until_ms(t0 + 3700)
	_ok(int(st.call(&"get_stream_focus_count")) == 0, "focus expired after the extended duration")
	await _frames(30)
	far_loaded = 0
	for c: Vector2i in far_ring:
		if bool(st.call(&"is_chunk_loaded", c)):
			far_loaded += 1
	_ok(far_loaded == 0, "far chunks evicted after expiry (%d left)" % far_loaded)
	_ok(_ray(space, FAR_POS.x, FAR_POS.z).is_empty(), "far collision tiles released after expiry")
	pr_loaded = 0
	for c: Vector2i in player_ring:
		if bool(st.call(&"is_chunk_loaded", c)):
			pr_loaded += 1
	_ok(pr_loaded == player_ring.size(), "player ring still loaded (%d/%d)" % [pr_loaded, player_ring.size()])
	# junk input is ignored
	st.call(&"request_stream_focus", Vector3(NAN, 0.0, 0.0), 100.0, 5.0)
	st.call(&"request_stream_focus", FAR_POS, 100.0, -1.0)
	_ok(int(st.call(&"get_stream_focus_count")) == 0, "NaN pos / non-positive duration ignored")
	_finish(world)


func _finish(world: Node) -> void:
	if is_instance_valid(world):
		world.queue_free()
	for i in 4:
		await process_frame
	if _fails == 0:
		print("PASS: test_stream_focus (%d checks)" % _checks)
		quit(0)
	else:
		print("FAIL: test_stream_focus (%d/%d checks failed)" % [_fails, _checks])
		quit(1)
