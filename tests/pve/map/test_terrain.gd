extends SceneTree
## Headless terrain tests (MAP terrain worker). Run:
##   Godot --headless --audio-driver Dummy --path . -s res://tests/pve/map/test_terrain.gd
## Prints PASS:/FAIL: lines, exits 0 when all pass.

const TerrainData := preload("res://procgen/terrain/TerrainData.gd")
const STREAMER_PATH := "res://procgen/terrain/TerrainStreamer.gd"

var _fails: int = 0
var _passes: int = 0


func _check(ok: bool, msg: String) -> void:
	if ok:
		_passes += 1
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	_check(TerrainData.ensure_loaded(), "TerrainData.ensure_loaded()")
	print("  load ms: ", Time.get_ticks_msec() - t0)
	var b: Rect2 = TerrainData.get_bounds()
	_check(b.size.x > 4000.0 and b.size.y > 4600.0, "bounds cover bbox: %s" % b)
	_check(b.has_point(Vector2(-2621, -2191)) and b.has_point(Vector2(1361, 2476)), "bounds contain the bbox corners")
	var bell := TerrainData.height_at(0, 0)
	var spawn := TerrainData.height_at(0, 42)
	var slayter := TerrainData.height_at(-360, -1000)
	var wabash := TerrainData.height_at(1300, 400)
	var rossade := TerrainData.height_at(-372, -819)
	print("  bell=%.2f spawn=%.2f slayter=%.2f wabash=%.2f rossade=%.2f" % [bell, spawn, slayter, wabash, rossade])
	_check(absf(bell) < 0.5, "Bell Tower ~0 (%.2f)" % bell)
	_check(absf(spawn + 0.1) < 0.3, "spawn ~ -0.1 (%.2f)" % spawn)
	_check(absf(slayter - 14.0) <= 3.0, "Slayter Hill ~ +14 +-3 (%.2f)" % slayter)
	_check(wabash < -15.0, "Wabash bank well below campus (%.2f)" % wabash)
	_check(absf(rossade - 4.9) < 1.5, "Ross-Ade ~ +4.9 (%.2f)" % rossade)
	# continuity: sweep across the near/far boundary and across every 128 m tile border
	var maxjump := 0.0
	var fb: Rect2 = TerrainData.get_far_bounds()
	_check(fb.size.x > 9000.0 and fb.size.y > 9000.0, "far grid covers ~10 km tile: %s" % fb)
	for k in 400:
		var z := b.position.y + 25.0 + float(k) * 12.3
		var x_edge := b.end.x
		var a := TerrainData.height_at(x_edge - 0.01, z)
		var c := TerrainData.height_at(x_edge + 0.01, z)
		maxjump = maxf(maxjump, absf(a - c))
		var x_w := b.position.x
		a = TerrainData.height_at(x_w + 0.01, z)
		c = TerrainData.height_at(x_w - 0.01, z)
		maxjump = maxf(maxjump, absf(a - c))
	_check(maxjump < 0.05, "near/far boundary continuous (max jump %.3f m)" % maxjump)
	var tjump := 0.0
	for k in 2000:
		var x := b.position.x + 128.0 * float(1 + k % 38)
		var z := b.position.y + 3.0 + float(k) * 2.37
		tjump = maxf(tjump, absf(TerrainData.height_at(x - 0.001, z) - TerrainData.height_at(x + 0.001, z)))
	_check(tjump < 0.02, "continuous across 128 m tile borders (max %.4f m)" % tjump)
	var n := TerrainData.normal_at(0, 0)
	_check(n.y > 0.95, "normal at Bell Tower ~up %s" % n)
	# the real Slayter Center (-716,-513) sits at the foot of the hill that rises to the NW
	var slayter_c := TerrainData.height_at(-716.5, -513.2)
	var hill_max := -INF
	for gx in range(-1000, -700, 10):
		for gz in range(-800, -500, 10):
			hill_max = maxf(hill_max, TerrainData.height_at(float(gx), float(gz)))
	_check(hill_max >= 10.0 and hill_max - slayter_c >= 8.0,
		"Slayter hill rises NW of the Slayter Center (centre %.2f, hill max %.2f)" % [slayter_c, hill_max])
	# per-triangle interpolation on the (i,j)->(i+1,j+1) diagonal: a point on the diagonal = mean of its two ends
	var g: Dictionary = TerrainData.get_near_grid()
	var o: Vector2 = g["origin"]
	var sp := float(g["spacing"])
	var dmax := 0.0
	for k in 50:
		var cx := o.x + sp * float(1000 + k * 7)
		var cz := o.y + sp * float(900 + k * 11)
		var a := TerrainData.height_at(cx, cz)
		var c := TerrainData.height_at(cx + sp, cz + sp)
		dmax = maxf(dmax, absf(TerrainData.height_at(cx + sp * 0.5, cz + sp * 0.5) - 0.5 * (a + c)))
	_check(dmax < 0.001, "height_at follows the +X+Z diagonal triangulation (max err %.5f)" % dmax)
	var sq := PackedVector2Array([Vector2(-10, -10), Vector2(10, -10), Vector2(10, 10), Vector2(-10, 10)])
	var mm: Vector2 = TerrainData.min_max_under_polygon(sq)
	_check(mm.x <= bell and mm.y >= bell and mm.y - mm.x < 3.0, "min_max_under_polygon around Bell Tower %s" % mm)
	var t1 := Time.get_ticks_usec()
	var acc := 0.0
	for k in 100000:
		acc += TerrainData.height_at(float(k % 3000) - 1500.0, float(k % 2711) - 1300.0)
	var us := float(Time.get_ticks_usec() - t1) / 100000.0
	print("  height_at cost: %.3f us/call" % us)
	_check(us < 5.0, "height_at fast (%.3f us)" % us)

	if ResourceLoader.exists(STREAMER_PATH):
		await _test_streamer()
	else:
		print("  (TerrainStreamer.gd not present yet — streamer tests skipped)")

	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


func _test_streamer() -> void:
	var Streamer: Script = load(STREAMER_PATH)
	var root := Node3D.new()
	root.name = "CampusGround"
	get_root().add_child(root)
	var body := StaticBody3D.new()
	body.name = "CampusApronStaticBody"
	root.add_child(body)
	var player := CharacterBody3D.new()
	player.name = "Player"
	player.add_to_group("player")
	get_root().add_child(player)
	player.global_position = Vector3(0, 0.3, 42)
	var cam := Camera3D.new()
	get_root().add_child(cam)
	cam.global_position = Vector3(0, 2.0, 42)
	cam.current = true
	var t0 := Time.get_ticks_msec()
	var terrain: Node3D = Streamer.build(root)
	_check(terrain != null and terrain.name == "Terrain", "TerrainStreamer.build returns Node3D 'Terrain'")
	if terrain == null:
		return
	if terrain.get_parent() == null:
		root.add_child(terrain)
	Streamer.prime(root, Vector3(0, 0.3, 42))
	print("  build+prime ms: ", Time.get_ticks_msec() - t0)
	_check(body.get_child_count() > 0, "collision shapes under CampusApronStaticBody (%d)" % body.get_child_count())
	for i in 4:
		await physics_frame
	var space := body.get_world_3d().direct_space_state
	var worst := 0.0
	var hits := 0
	var pts := [Vector2(0, 42), Vector2(0, 0), Vector2(37.3, 81.1), Vector2(-120.7, 150.2), Vector2(150.0, -60.3),
		Vector2(-63.9, -127.0), Vector2(127.99, 5.0), Vector2(1.0, 128.0)]
	for p in pts:
		var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 200, p.y), Vector3(p.x, -200, p.y))
		var r := space.intersect_ray(q)
		if r.is_empty():
			continue
		hits += 1
		var d := absf(float(r.position.y) - TerrainData.height_at(p.x, p.y))
		worst = maxf(worst, d)
	_check(hits == pts.size(), "collision rays hit (%d/%d)" % [hits, pts.size()])
	_check(worst < 0.05, "collision within 5 cm of height_at (worst %.3f m)" % worst)
	# move the player far away: collision must follow
	player.global_position = Vector3(-360, 20, -1000)
	cam.global_position = Vector3(-360, 30, -1000)
	for i in 30:
		await process_frame
	await physics_frame
	await physics_frame
	var q2 := PhysicsRayQueryParameters3D.create(Vector3(-360, 200, -1000), Vector3(-360, -200, -1000))
	var r2 := space.intersect_ray(q2)
	_check(not r2.is_empty() and absf(float(r2.get("position", Vector3.ZERO).y) - TerrainData.height_at(-360, -1000)) < 0.05,
		"collision streams to Slayter Hill with the player")
	var stats: Dictionary = terrain.call("get_stats") if terrain.has_method("get_stats") else {}
	print("  streamer stats: ", stats)
	var far := terrain.get_node_or_null("FarTerrain")
	_check(far != null and far.get_child_count() > 0, "far terrain present (%d children)" % (far.get_child_count() if far else 0))
	_check(int(stats.get("patches", 0)) > 0, "visual patches selected (%d)" % int(stats.get("patches", 0)))
	# steady-state main-thread cost per frame (select + collision streaming) must stay < 4 ms
	var worst_us := 0
	for i in 60:
		cam.global_position = Vector3(-360 + i * 6.0, 30, -1000 + i * 4.0)
		player.global_position = cam.global_position
		await process_frame
		var st: Dictionary = terrain.call("get_stats")
		worst_us = maxi(worst_us, int(st.get("select_us", 0)) + int(st.get("collision_us", 0)))
	_check(worst_us < 4000, "main-thread streaming cost while moving < 4 ms (worst %d us)" % worst_us)
	root.queue_free()
	player.queue_free()
	cam.queue_free()
	await process_frame
