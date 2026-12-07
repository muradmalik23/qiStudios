extends SceneTree
## MAP team test: OsmBuildingExtruder styled kit, terrain snap, residence styles, landmark registry fallback, perf.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/map/test_buildings.gd [-- --full]
## Prints PASS:/FAIL:/INFO: lines, exits 0 on success, 1 on any failure.

const Loader := preload("res://world/osm/OsmCampusLoader.gd")
const Extruder := preload("res://procgen/OsmBuildingExtruder.gd")
const Registry := preload("res://procgen/CampusLandmarkRegistry.gd")

const DORM_STYLES: Array[String] = ["dorm_tower", "dorm_lowrise", "collegiate_gothic", "modern_glass"]
const FIXTURE_BUILD := "res://tests/pve/map/test_buildings_fixture_build.gd"
const FIXTURE_NOBUILD := "res://tests/pve/map/test_buildings_fixture_nobuild.gd"
const CHUNK := 160.0

var _fails: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		print("FAIL: ", label)
		_fails += 1


static func _chunk_of(b: Dictionary) -> Vector2i:
	var c: Vector2 = b.get("center_vec2", Vector2.ZERO) as Vector2
	return Vector2i(floori(c.x / CHUNK), floori(c.y / CHUNK))


static func _mesh_of(root: Node3D) -> ArrayMesh:
	var mi: Node = root.get_node_or_null("BuildingsMesh")
	if mi is MeshInstance3D:
		return (mi as MeshInstance3D).mesh as ArrayMesh
	return null


static func _min_y(mesh: ArrayMesh) -> float:
	var m: float = INF
	for s: int in range(mesh.get_surface_count()):
		var arr: Array = mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
		for p: Vector3 in v:
			m = minf(m, p.y)
	return m


func _init() -> void:
	var full: bool = OS.get_cmdline_user_args().has("--full")
	_check(Loader.ensure_loaded(), "loader ensure_loaded")
	var all_b: Array[Dictionary] = Loader.get_all_buildings()
	print("INFO: buildings=%d path=%s" % [all_b.size(), Loader.get_loaded_path()])
	_check(all_b.size() >= 3000, "full campus dataset (>=3000 buildings)")

	# ---- index chunks
	var by_chunk: Dictionary = {}
	for b: Dictionary in all_b:
		var ck: Vector2i = _chunk_of(b)
		if not by_chunk.has(ck):
			by_chunk[ck] = []
		(by_chunk[ck] as Array).append(b)
	var house_chunk: Vector2i = Vector2i.ZERO
	var best_h: int = -1
	var slope_chunk: Vector2i = Vector2i.ZERO
	var best_s: float = -1.0
	for ck: Vector2i in by_chunk.keys():
		var nh: int = 0
		for b: Dictionary in by_chunk[ck]:
			if str(b.get("style", "")) == "house":
				nh += 1
			var rng: float = float(b.get("ground_max_y", 0.0)) - float(b.get("ground_min_y", 0.0))
			if rng > best_s and float(b.get("area_m2", 0.0)) > 300.0:
				best_s = rng
				slope_chunk = ck
		if nh > best_h:
			best_h = nh
			house_chunk = ck
	print("INFO: house chunk %s (%d houses), slope chunk %s (max ground range %.2f m)" % [house_chunk, best_h, slope_chunk, best_s])

	var samples: Dictionary = {
		"engineering_mall": Vector2i(0, -1),
		"cary_quad": Vector2i(-2, -4),
		"windsor": Vector2i(-4, 0),
		"hillenbrand": Vector2i(-7, 0),
		"earhart": Vector2i(-6, 1),
		"garage_grant": Vector2i(2, 1),
		"pmu": Vector2i(0, 1),
		"wl_houses": house_chunk,
		"slope": slope_chunk,
	}

	# ---- per-building generation + terrain snap on sample chunks
	var n_checked: int = 0
	var n_empty: int = 0
	var n_snap_bad: int = 0
	var worst_snap: float = 0.0
	var worst_id: String = ""
	var style_counts: Dictionary = {}
	for sname: String in samples.keys():
		var ck: Vector2i = samples[sname]
		var lst: Array = by_chunk.get(ck, [])
		for b: Dictionary in lst:
			var bid: String = str(b.get("id", ""))
			var st: String = Extruder.get_building_style(b)
			style_counts[st] = int(style_counts.get(st, 0)) + 1
			var one: Array[Dictionary] = [b]
			var r: Node3D = Extruder.build_buildings_list(one, "T", Vector2.ZERO, {"include_hvac": false})
			var stats: Dictionary = Extruder.last_build_stats
			n_checked += 1
			if int(stats.get("landmarks", 0)) > 0:
				r.free()
				continue
			var mesh: ArrayMesh = _mesh_of(r)
			if mesh == null or mesh.get_surface_count() == 0:
				n_empty += 1
				print("INFO: empty geometry %s (%s) style=%s" % [bid, str(b.get("name", "")), st])
			else:
				var want: float = float(b.get("ground_min_y", 0.0)) - 0.4
				var got: float = _min_y(mesh)
				var err: float = absf(got - want)
				if err > 0.05:
					n_snap_bad += 1
					if n_snap_bad <= 12:
						print("INFO: snap off %s (%s) style=%s legacy=%d min_y=%.3f want=%.3f" % [bid, str(b.get("name", "")), st, int(stats.get("legacy", 0)), got, want])
				if err > worst_snap:
					worst_snap = err
					worst_id = bid
			r.free()
	print("INFO: sample styles %s" % [style_counts])
	_check(n_checked > 50, "sampled %d buildings across %d chunks" % [n_checked, samples.size()])
	_check(n_empty == 0, "every sampled building generates geometry (%d empty)" % n_empty)
	_check(n_snap_bad == 0, "foundation base within 5 cm of ground_min_y-0.4 (%d off, worst %.3f m at %s)" % [n_snap_bad, worst_snap, worst_id])

	# ---- residence halls get dorm styles
	var n_res: int = 0
	var n_res_bad: int = 0
	for b: Dictionary in all_b:
		if not bool(b.get("is_residence_hall", false)):
			continue
		n_res += 1
		var st2: String = Extruder.get_building_style(b)
		if not DORM_STYLES.has(st2):
			n_res_bad += 1
			print("INFO: residence %s (%s) got style %s" % [str(b.get("id", "")), str(b.get("name", "")), st2])
	_check(n_res >= 40, "residence halls present (%d)" % n_res)
	_check(n_res_bad == 0, "all residence halls styled dorm/gothic/modern (%d bad)" % n_res_bad)

	# ---- colour hints are distinct-ish and valid
	var hint_set: Dictionary = {}
	for i: int in range(0, all_b.size(), 37):
		var c: Color = Extruder.get_building_color_hint(all_b[i])
		if i < 37 * 3:
			_check(c.a > 0.99 and c.r >= 0.0 and c.r <= 1.0, "color hint valid %s" % str(all_b[i].get("id", "")))
		hint_set[c.to_html(false)] = true
	_check(hint_set.size() >= 8, "color hints vary (%d distinct over sample)" % hint_set.size())

	# ---- registry fallback
	var probe: Dictionary = {}
	for b: Dictionary in by_chunk.get(Vector2i(0, -1), []):
		if str(b.get("style", "")) == "academic_brick" and not Registry.is_registered(str(b.get("id", ""))):
			probe = b
			break
	_check(not probe.is_empty(), "found probe building for registry tests")
	if not probe.is_empty():
		var cases: Array = [
			["missing script", "res://tests/pve/map/__does_not_exist.gd", false],
			["script without static build()", FIXTURE_NOBUILD, false],
			["script with static build()", FIXTURE_BUILD, true],
		]
		var i_case: int = 0
		for cs: Array in cases:
			var fake: Dictionary = probe.duplicate(false)
			var fid: String = "test/registry_%d" % i_case
			i_case += 1
			fake["id"] = fid
			Registry.register(fid, str(cs[1]))
			var one2: Array[Dictionary] = [fake]
			var r2: Node3D = Extruder.build_buildings_list(one2, "T", Vector2.ZERO, {"include_hvac": false})
			var st3: Dictionary = Extruder.last_build_stats
			if bool(cs[2]):
				var fx: Node = r2.get_node_or_null("FixtureLandmark")
				_check(fx != null and int(st3.get("landmarks", 0)) == 1, "registry: %s -> builder used" % str(cs[0]))
				_check(fx != null and absf(float(fx.get_meta("base_y", -999.0)) - float(probe.get("base_y", 0.0))) < 0.01, "registry: builder receives base_y")
				_check(_mesh_of(r2) == null, "registry: no generic extrusion for registered landmark")
			else:
				_check(int(st3.get("landmarks", 0)) == 0 and _mesh_of(r2) != null, "registry: %s -> falls back to extrusion" % str(cs[0]))
			Registry.unregister(fid)
			r2.free()
		Registry.clear_cache()

	# ---- registered real landmarks: report builder availability
	for lid: Variant in Registry.get_all_ids():
		print("INFO: landmark %s -> %s has_builder=%s" % [str(lid), Registry.get_builder_path(str(lid)), str(Registry.has_builder(str(lid)))])

	# ---- per-chunk perf on sample chunks (full build incl. colliders/occluders/hvac)
	var max_ms: float = 0.0
	var max_tris: int = 0
	for sname2: String in samples.keys():
		var ck2: Vector2i = samples[sname2]
		var r3: Node3D = Extruder.build_chunk_buildings(ck2, {})
		var s3: Dictionary = Extruder.last_build_stats
		print("INFO: chunk %-16s %s n=%d styled=%d legacy=%d landmarks=%d extras=%d ms=%.1f tris=%d" % [sname2, ck2, int(s3.get("buildings", 0)), int(s3.get("styled", 0)), int(s3.get("legacy", 0)), int(s3.get("landmarks", 0)), int(s3.get("extras", 0)), float(s3.get("ms", 0.0)), int(s3.get("tris", 0))])
		if int(s3.get("landmarks", 0)) == 0:
			max_ms = maxf(max_ms, float(s3.get("ms", 0.0)))
		max_tris = maxi(max_tris, int(s3.get("tris", 0)))
		r3.free()
	_check(max_tris < 300000, "sample chunk tris < 300k (max %d)" % max_tris)
	print("INFO: max sample chunk build %.1f ms (non-landmark chunks; budget 25 ms)" % max_ms)

	# ---- threaded path: generate_chunk_payload on WorkerThreadPool, instantiate on main thread
	Extruder.prepare_threaded_build()
	var th_chunks: Array = samples.values()
	var payloads: Array = []
	payloads.resize(th_chunks.size())
	var t_th: int = Time.get_ticks_usec()
	var gid: int = WorkerThreadPool.add_group_task(func(i: int) -> void:
		payloads[i] = Extruder.generate_chunk_payload(th_chunks[i] as Vector2i, {}), th_chunks.size(), -1, true, "bld_payload")
	WorkerThreadPool.wait_for_group_task_completion(gid)
	print("INFO: threaded payload gen for %d chunks: %.1f ms wall" % [th_chunks.size(), float(Time.get_ticks_usec() - t_th) / 1000.0])
	var worst_inst: float = 0.0
	var worst_def: float = 0.0
	for pi: int in range(th_chunks.size()):
		var pl: Dictionary = payloads[pi] as Dictionary
		_check(not pl.is_empty(), "threaded payload generated for %s" % str(th_chunks[pi]))
		if pl.is_empty():
			continue
		var t_i: int = Time.get_ticks_usec()
		var rr: Node3D = Extruder.instantiate_chunk_payload(pl)
		var inst_ms: float = float(Time.get_ticks_usec() - t_i) / 1000.0
		worst_inst = maxf(worst_inst, inst_ms)
		while true:
			var t_d: int = Time.get_ticks_usec()
			var more: bool = Extruder.build_next_deferred(pl, rr)
			worst_def = maxf(worst_def, float(Time.get_ticks_usec() - t_d) / 1000.0)
			if not more:
				break
		var ps: Dictionary = pl["stats"] as Dictionary
		var sync_root: Node3D = Extruder.build_chunk_buildings(th_chunks[pi] as Vector2i, {})
		var ss: Dictionary = Extruder.last_build_stats
		if int(ps.get("deferred", 0)) == 0:
			_check(int(ps.get("tris", -1)) == int(ss.get("tris", -2)), "threaded tris == sync tris for %s (%d vs %d)" % [str(th_chunks[pi]), int(ps.get("tris", -1)), int(ss.get("tris", -2))])
		_check(rr.get_child_count() >= sync_root.get_child_count() - 1, "threaded root has the chunk nodes for %s" % str(th_chunks[pi]))
		print("INFO: threaded %s gen=%.1f ms (worker) instantiate=%.2f ms (main) deferred=%d extras=%d tris=%d" % [str(th_chunks[pi]), float(ps.get("gen_ms", 0.0)), inst_ms, int(ps.get("deferred", 0)), int(ps.get("extras", 0)), int(ps.get("tris", 0))])
		rr.free()
		sync_root.free()
	print("INFO: threaded worst main-thread instantiate %.2f ms, worst single deferred item %.1f ms" % [worst_inst, worst_def])
	_check(worst_inst < 6.0, "main-thread instantiate < 6 ms (worst %.2f)" % worst_inst)

	if full:
		var t_all: int = Time.get_ticks_usec()
		var worst: float = 0.0
		var worst_ck: Vector2i = Vector2i.ZERO
		var worst_tris: int = 0
		var tot_tris: int = 0
		var over: int = 0
		var tot_b: int = 0
		for ck3: Vector2i in by_chunk.keys():
			var r4: Node3D = Extruder.build_chunk_buildings(ck3, {})
			var s4: Dictionary = Extruder.last_build_stats
			var ms4: float = float(s4.get("ms", 0.0))
			tot_b += int(s4.get("buildings", 0))
			tot_tris += int(s4.get("tris", 0))
			worst_tris = maxi(worst_tris, int(s4.get("tris", 0)))
			if ms4 > worst:
				worst = ms4
				worst_ck = ck3
			if ms4 > 25.0:
				over += 1
			r4.free()
		print("INFO: FULL chunks=%d buildings=%d total %.0f ms, worst %.1f ms at %s, chunks>25ms=%d, worst tris=%d, total tris=%d" % [by_chunk.size(), tot_b, float(Time.get_ticks_usec() - t_all) / 1000.0, worst, worst_ck, over, worst_tris, tot_tris])
		_check(worst_tris < 300000, "all chunks tris < 300k (worst %d)" % worst_tris)

	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
