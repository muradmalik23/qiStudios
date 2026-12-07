extends SceneTree
## MAP perf probe (lod worker). Run via tools/map/perf_probe.ps1 (takes .tools/capture.lock, Vulkan).
## Godot args after `--`:
##   --tag=<name>           output build/logs/map/perf_<tag>.json (+ .txt)
##   --preset=<name>        GraphicsPresetManager preset (default high)
##   --views=<list>         views.json names / prefixes / groups (default: 03,01,dorm_cary_quad_ground,lm_ross_ade,19)
##   --frames=<n>           measured frames per view (default 300; camera yaws 360 deg for ground views)
##   --no-fly               skip the live-streaming flythrough
## The world keeps its own lighting/fog (realistic cost); only the player is hidden and the clock is pinned
## to 13:00. vsync off, max_fps 0. Frame time = wall time between process frames.

const WORLD_SCENE := "res://world/PurdueOneToOneWorld.tscn"
const TERRAIN_DATA_PATH := "res://procgen/terrain/TerrainData.gd"
const FLY_SPEED_MPS := 22.0
const FLY_PATH: Array = [
	Vector2(60, 40), Vector2(330, 20), Vector2(330, -480), Vector2(-120, -560),
	Vector2(-360, -620), Vector2(-620, -200), Vector2(-300, 120), Vector2(60, 40),
]

var _tag: String = "default"
var _preset: String = "high"
var _views_arg: String = "03,perf_spawn,01,dorm_cary_quad_ground,lm_ross_ade,19"
var _frames_n: int = 300
var _fly: bool = true

var _harness: Node3D
var _world: Node3D
var _cam: Camera3D
var _focus: Node3D
var _terrain_data: Script
var _vp_rid: RID
var _lines: PackedStringArray = []


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a.begins_with("--preset="):
			_preset = a.substr(9)
		elif a.begins_with("--views="):
			_views_arg = a.substr(8)
		elif a.begins_with("--frames="):
			_frames_n = maxi(30, int(a.substr(9)))
		elif a == "--no-fly":
			_fly = false
		elif a == "--attrib":
			_attrib_on = true
		elif a == "--no-gameplay":
			_no_gameplay = true
		elif a == "--hud-ab":
			_hud_ab = true
		elif a.begins_with("--size="):
			var wh: PackedStringArray = a.substr(7).split("x")
			if wh.size() == 2:
				_want_size = Vector2i(int(wh[0]), int(wh[1]))
	_run.call_deferred()


var _attrib_on: bool = false
var _no_gameplay: bool = false
var _hud_ab: bool = false  # --hud-ab: every view is measured again with all 2D (HUD) hidden
var _want_size := Vector2i.ZERO
var _added_frame: Dictionary = {}  # "Top/Sub" -> nodes added this frame


## --no-gameplay: isolates Map cost (no AI/vehicles/pickups processing, no chunk patrol spawns).
func _disable_gameplay() -> void:
	for nm: String in ["Enemies", "NPCs", "Vehicles", "Pickups", "VehicleSpawner", "PickupSpawner"]:
		var n: Node = _world.get_node_or_null(nm)
		if n != null:
			n.process_mode = Node.PROCESS_MODE_DISABLED
			if n is Node3D:
				(n as Node3D).visible = false
	var cs: Node = _streamer()
	if cs != null and &"enable_patrol_spawning" in cs:
		cs.set(&"enable_patrol_spawning", false)
	_log("gameplay disabled (Enemies/NPCs/Vehicles/Pickups, patrol spawning off)")


func _pipeline_compiles() -> int:
	var total: int = 0
	for m: int in [Performance.PIPELINE_COMPILATIONS_CANVAS, Performance.PIPELINE_COMPILATIONS_MESH,
			Performance.PIPELINE_COMPILATIONS_SURFACE, Performance.PIPELINE_COMPILATIONS_DRAW,
			Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]:
		total += int(Performance.get_monitor(m))
	return total


## node_added hook: attributes new nodes to their first two ancestors below the world root.
func _on_node_added(n: Node) -> void:
	if _world == null or not _world.is_ancestor_of(n):
		return
	var chain: Array[String] = []
	var cur: Node = n
	while cur != null and cur != _world:
		chain.push_front(String(cur.name))
		cur = cur.get_parent()
	var key: String = chain[0] if chain.size() < 2 else chain[0] + "/" + chain[1]
	if key.begins_with("Chunk_") or chain.size() >= 2 and chain[1].begins_with("Chunk_"):
		key = chain[0] + "/Chunk_*"
	elif chain.size() >= 3 and chain[1] == "OsmGroundAndRoadsRoot":
		key += "/" + chain[2]  # Terrain / RoadNetwork / PedestrianSurfaces / Greenspace / FarLod
	_added_frame[key] = int(_added_frame.get(key, 0)) + 1


func _top_added(k: int) -> String:
	var keys: Array = _added_frame.keys()
	keys.sort_custom(func(a, b): return int(_added_frame[a]) > int(_added_frame[b]))
	var parts: PackedStringArray = []
	for i in mini(k, keys.size()):
		parts.append("%s+%d" % [keys[i], int(_added_frame[keys[i]])])
	return ",".join(parts)


## Per-subsystem CPU attribution: disable each world child / autoload (process + physics, bodies removed)
## for a window and measure the drop in frame time, _process time and physics time.
func _attribution(v: Dictionary) -> Array:
	var pl: Dictionary = _place(v)
	var eye: Vector3 = pl["eye"]
	_cam.global_position = eye
	_cam.look_at(pl["tgt"], Vector3.UP)
	_focus.global_position = eye
	_force_stream(eye)
	await _frames(90)
	var cands: Array[Node] = []
	for c in _world.get_children():
		if c != _cam and c != _focus:
			cands.append(c)
	for c in root.get_children():
		if c != _harness:
			cands.append(c)
	var base: Dictionary = await _attrib_window()
	_log("attrib baseline @%s: frame %.2f ms proc %.2f phys %.2f" % [v.get("name", "?"), base["frame"], base["proc"], base["phys"]])
	var rows: Array = []
	for n: Node in cands:
		if not is_instance_valid(n) or n.process_mode == Node.PROCESS_MODE_DISABLED:
			continue
		var pm: int = n.process_mode
		n.process_mode = Node.PROCESS_MODE_DISABLED
		await _frames(15)
		var m: Dictionary = await _attrib_window()
		if is_instance_valid(n):
			n.process_mode = pm
		await _frames(15)
		rows.append({"node": String(n.name), "script": (n.get_script() as Script).resource_path if n.get_script() != null else n.get_class(),
			"d_frame_ms": snappedf(base["frame"] - m["frame"], 0.01), "d_proc_ms": snappedf(base["proc"] - m["proc"], 0.01),
			"d_phys_ms": snappedf(base["phys"] - m["phys"], 0.01)})
	rows.sort_custom(func(a, b): return float(a["d_frame_ms"]) > float(b["d_frame_ms"]))
	for r: Dictionary in rows.slice(0, 15):
		_log("attrib %-28s dframe %6.2f dproc %6.2f dphys %6.2f  %s" % [r["node"], r["d_frame_ms"], r["d_proc_ms"], r["d_phys_ms"], r["script"]])
	return rows


func _attrib_window() -> Dictionary:
	var n: int = 120
	var t_sum: float = 0.0
	var p_sum: float = 0.0
	var ph_sum: float = 0.0
	var last: int = Time.get_ticks_usec()
	for i in n:
		await process_frame
		var now: int = Time.get_ticks_usec()
		t_sum += float(now - last) / 1000.0
		last = now
		p_sum += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		ph_sum += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	return {"frame": t_sum / n, "proc": p_sum / n, "phys": ph_sum / n}


func _log(s: String) -> void:
	print("[perf] ", s)
	_lines.append(s)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _ground(x: float, z: float) -> float:
	if _terrain_data != null:
		return float(_terrain_data.call(&"height_at", x, z))
	return 0.0


func _streamer() -> Node:
	var cs: Variant = _world.get(&"_chunk_streamer")
	if cs is Node and is_instance_valid(cs):
		return cs
	return _world.find_child("ChunkStreamer3D", true, false)


func _run() -> void:
	if ResourceLoader.exists(TERRAIN_DATA_PATH):
		_terrain_data = load(TERRAIN_DATA_PATH)
		if _terrain_data != null and not bool(_terrain_data.call(&"ensure_loaded")):
			_terrain_data = null
	var gpm: Node = root.get_node_or_null("GraphicsPresetManager")
	if gpm != null and gpm.has_method(&"set_preset"):
		if gpm.has_method(&"get_all_preset_names"):
			for pn: Variant in gpm.call(&"get_all_preset_names"):
				if String(pn).to_lower() == _preset.to_lower() or String(pn).to_lower().contains(_preset.to_lower()):
					_preset = String(pn)
					break
		_log("preset %s -> %s" % [_preset, str(gpm.call(&"set_preset", StringName(_preset)))])
	else:
		_log("WARN: GraphicsPresetManager missing")

	_harness = Node3D.new()
	_harness.name = "VisualCaptureHarness"
	root.add_child(_harness)
	var tw: int = Time.get_ticks_msec()
	var ps: PackedScene = load(WORLD_SCENE)
	_world = ps.instantiate() as Node3D
	_harness.add_child(_world)
	await _frames(10)
	if _world.get_script() == null:
		_log("FAIL: world script failed to load")
		await _shutdown_and_quit(4)
		return
	var world_ms: int = Time.get_ticks_msec() - tw
	_log("world ready in %d ms" % world_ms)
	if gpm != null and gpm.has_method(&"set_preset"):
		gpm.call(&"set_preset", StringName(_preset))  # re-apply now the world env/sun registered

	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	if _want_size.x > 0 and _want_size.y > 0:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_size(_want_size)
		await _frames(5)
	node_added.connect(_on_node_added)
	_vp_rid = root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp_rid, true)

	_focus = Node3D.new()
	_focus.name = "PerfFocus"
	_world.add_child(_focus)
	_cam = Camera3D.new()
	_cam.name = "PerfCamera"
	_cam.near = 0.1
	_cam.far = 9000.0
	_world.add_child(_cam)
	_pin_world()
	if _no_gameplay:
		_disable_gameplay()

	var size: Vector2 = Vector2(DisplayServer.window_get_size())
	var cur_preset: String = str(gpm.call(&"get_preset_name")) if gpm != null and gpm.has_method(&"get_preset_name") else "?"
	_log("render size (window) %dx%d adapter=%s preset_now=%s" % [int(size.x), int(size.y), RenderingServer.get_video_adapter_name(), cur_preset])
	var result: Dictionary = {
		"tag": _tag, "preset": cur_preset, "viewport": [int(size.x), int(size.y)],
		"adapter": RenderingServer.get_video_adapter_name(), "world_ready_ms": world_ms,
		"views": [], "flythrough": {},
	}
	for v: Dictionary in _select_views():
		var r: Dictionary = await _measure_view(v)
		(result["views"] as Array).append(r)
	if _fly:
		result["flythrough"] = await _flythrough()
	if _attrib_on:
		var av: Dictionary = {}
		for v: Dictionary in _select_views():
			if String(v.get("name", "")) == "perf_spawn":
				av = v
		if av.is_empty():
			av = {"name": "perf_spawn", "eye": [0, 1.7, 42], "target": [0, 3, 0]}
		result["attribution"] = await _attribution(av)

	var log_dir: String = ProjectSettings.globalize_path("res://build/logs/map")
	DirAccess.make_dir_recursive_absolute(log_dir)
	var f := FileAccess.open(log_dir.path_join("perf_%s.json" % _tag), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(result, "  "))
		f.close()
	var ft := FileAccess.open(log_dir.path_join("perf_%s.txt" % _tag), FileAccess.WRITE)
	if ft:
		ft.store_string("\n".join(_lines) + "\n")
		ft.close()
	_log("done")
	await _shutdown_and_quit(0)


## Clean exit: free the world while the engine is alive (same as capture_tour.gd), drain background
## tasks / static caches, let the servers process the frees, then quit (bare quit() => 0xC0000005 risk).
func _shutdown_and_quit(code: int) -> void:
	if node_added.is_connected(_on_node_added):
		node_added.disconnect(_on_node_added)
	if is_instance_valid(_harness):
		root.remove_child(_harness)
		_harness.free()
	_harness = null
	_world = null
	_cam = null
	_focus = null
	const STREAMER := "res://world/streaming/ChunkStreamer3D.gd"
	if ResourceLoader.has_cached(STREAMER):
		var cs: Script = load(STREAMER) as Script
		if _has_static(cs, "wait_all_payload_tasks"):
			cs.call(&"wait_all_payload_tasks")
	for p: String in ["res://procgen/OsmGroundAndRoadsBuilder.gd", "res://procgen/OsmBuildingExtruder.gd"]:
		if ResourceLoader.has_cached(p):
			var s: Script = load(p) as Script
			if _has_static(s, "clear_cache"):
				s.call(&"clear_cache")
	_terrain_data = null
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	quit(code)


func _has_static(scr: Script, method: String) -> bool:
	if scr == null:
		return false
	for m: Dictionary in scr.get_script_method_list():
		if str(m.get("name", "")) == method and (int(m.get("flags", 0)) & METHOD_FLAG_STATIC) != 0:
			return true
	return false

func _pin_world() -> void:
	var cd: Node = _world.find_child("CutsceneDirector", true, false)
	var cdv: Variant = _world.get(&"_cutscene_director")
	if cdv is Node and is_instance_valid(cdv):
		cd = cdv
	if cd != null:
		if cd.has_method(&"is_playing") and bool(cd.call(&"is_playing")) and cd.has_method(&"skip_cutscene"):
			cd.call(&"skip_cutscene")
		cd.process_mode = Node.PROCESS_MODE_DISABLED
	var wt: Node = _world.find_child("WeatherTimeController", true, false)
	if wt != null:
		for p in [&"auto_cycle_enabled", &"auto_weather_cycle_enabled"]:
			if p in wt:
				wt.set(p, false)
		if wt.has_method(&"set_weather"):
			wt.call(&"set_weather", &"clear_night", true)
		if wt.has_method(&"set_time_of_day"):
			wt.call(&"set_time_of_day", 13.0)
	for p in get_nodes_in_group(&"player"):
		if p is Node3D:
			(p as Node3D).visible = false
			p.process_mode = Node.PROCESS_MODE_DISABLED
	for c in _world.find_children("*", "Camera3D", true, false):
		if c != _cam:
			(c as Camera3D).current = false
	_cam.current = true


func _select_views() -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tools/map/views.json"))
	if not (parsed is Dictionary):
		return []
	var all: Array = (parsed as Dictionary).get("views", [])
	var out: Array = []
	for w: String in _views_arg.split(",", false):
		w = w.strip_edges()
		for v: Dictionary in all:
			var name: String = v.get("name", "")
			if w == "all" or w == name or (v.get("groups", []) as Array).has(w) or name.begins_with(w + "_"):
				if not out.has(v):
					out.append(v)
				if w != "all" and not (v.get("groups", []) as Array).has(w):
					break
	return out


func _place(v: Dictionary) -> Dictionary:
	var e: Array = v.get("eye", [0, 50, 0])
	var t: Array = v.get("target", [0, 0, 0])
	var abs_y: bool = bool(v.get("abs", false))
	var eye := Vector3(float(e[0]), float(e[1]) + (0.0 if abs_y else _ground(float(e[0]), float(e[2]))), float(e[2]))
	var tgt := Vector3(float(t[0]), float(t[1]) + (0.0 if abs_y else _ground(float(t[0]), float(t[2]))), float(t[2]))
	return {"eye": eye, "tgt": tgt}


func _force_stream(pos: Vector3) -> void:
	var cs: Node = _streamer()
	if cs != null:
		if &"include_player_group_foci" in cs:
			cs.set(&"include_player_group_foci", false)
		if cs.has_method(&"set_focus_target"):
			cs.call(&"set_focus_target", _focus)
		cs.call(&"force_update_streaming", pos, true)
	for tname in ["Terrain", "RoadNetwork", "PedestrianSurfaces", "Greenspace"]:
		var n: Node = _world.find_child(tname, true, false)
		if n == null:
			continue
		for m in ["prime_at_position", "force_update_streaming", "force_update", "prime"]:
			if n.has_method(m):
				var argc: int = 1
				for md: Dictionary in n.get_method_list():
					if md.get("name", "") == m:
						argc = (md.get("args", []) as Array).size()
						break
				var args: Array = []
				if argc >= 1:
					args.append(pos)
				if argc >= 2:
					args.append(true)
				n.callv(m, args)
				break


func _stats_sample(acc: Dictionary) -> void:
	var dc: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var pr: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var ob: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	acc["dc_sum"] = int(acc.get("dc_sum", 0)) + dc
	acc["dc_max"] = maxi(int(acc.get("dc_max", 0)), dc)
	acc["pr_sum"] = int(acc.get("pr_sum", 0)) + pr
	acc["pr_max"] = maxi(int(acc.get("pr_max", 0)), pr)
	acc["ob_sum"] = int(acc.get("ob_sum", 0)) + ob
	acc["gpu_sum"] = float(acc.get("gpu_sum", 0.0)) + RenderingServer.viewport_get_measured_render_time_gpu(_vp_rid)
	acc["gpu_max"] = maxf(float(acc.get("gpu_max", 0.0)), RenderingServer.viewport_get_measured_render_time_gpu(_vp_rid))
	acc["cpu_sum"] = float(acc.get("cpu_sum", 0.0)) + RenderingServer.viewport_get_measured_render_time_cpu(_vp_rid)
	acc["proc_sum"] = float(acc.get("proc_sum", 0.0)) + Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	acc["phys_sum"] = float(acc.get("phys_sum", 0.0)) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	acc["n"] = int(acc.get("n", 0)) + 1


func _summarize(times_ms: PackedFloat32Array, acc: Dictionary) -> Dictionary:
	var sorted := times_ms.duplicate()
	sorted.sort()
	var n: int = sorted.size()
	var total: float = 0.0
	var hitches: int = 0
	for t in sorted:
		total += t
		if t > 33.3:
			hitches += 1
	var avg: float = total / maxf(1.0, float(n))
	var p99: float = sorted[clampi(int(ceil(0.99 * n)) - 1, 0, n - 1)] if n > 0 else 0.0
	var cnt: float = maxf(1.0, float(acc.get("n", 1)))
	var cs: Node = _streamer()
	var st: Dictionary = cs.call(&"get_streaming_stats") if cs != null and cs.has_method(&"get_streaming_stats") else {}
	return {
		"frames": n,
		"avg_ms": snappedf(avg, 0.01), "avg_fps": snappedf(1000.0 / maxf(avg, 0.001), 0.1),
		"p99_ms": snappedf(p99, 0.01), "low1_fps": snappedf(1000.0 / maxf(p99, 0.001), 0.1),
		"max_ms": snappedf(sorted[n - 1] if n > 0 else 0.0, 0.01), "hitches_33ms": hitches,
		"gpu_avg_ms": snappedf(float(acc.get("gpu_sum", 0.0)) / cnt, 0.01),
		"gpu_max_ms": snappedf(float(acc.get("gpu_max", 0.0)), 0.01),
		"render_cpu_avg_ms": snappedf(float(acc.get("cpu_sum", 0.0)) / cnt, 0.01),
		"process_avg_ms": snappedf(float(acc.get("proc_sum", 0.0)) / cnt, 0.01),
		"physics_avg_ms": snappedf(float(acc.get("phys_sum", 0.0)) / cnt, 0.01),
		"draws_avg": int(float(acc.get("dc_sum", 0)) / cnt), "draws_max": int(acc.get("dc_max", 0)),
		"prims_avg": int(float(acc.get("pr_sum", 0)) / cnt), "prims_max": int(acc.get("pr_max", 0)),
		"objects_avg": int(float(acc.get("ob_sum", 0)) / cnt),
		"vram_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"tex_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0, 0.1),
		"buf_mb": snappedf(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0, 0.1),
		"chunks_loaded": int(st.get("loaded_count", -1)),
		"stream_max_frame_ms": snappedf(float(st.get("max_frame_mount_ms", 0.0)), 0.01),
		"stream_max_mount_ms": snappedf(float(st.get("max_mount_ms", 0.0)), 0.01),
		"stream_max_deferred_ms": snappedf(float(st.get("max_deferred_ms", 0.0)), 0.01),
		"static_mem_mb": snappedf(Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, 0.1),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
	}


func _measure_view(v: Dictionary) -> Dictionary:
	var name: String = v.get("name", "?")
	var pl: Dictionary = _place(v)
	var eye: Vector3 = pl["eye"]
	var tgt: Vector3 = pl["tgt"]
	_pin_world()
	_cam.fov = float(v.get("fov", 60.0))
	_cam.global_position = eye
	_cam.look_at(tgt, Vector3(0, 0, -1) if bool(v.get("topdown", false)) else Vector3.UP)
	var fp: Vector3 = eye if eye.y - _ground(eye.x, eye.z) < 30.0 else tgt  # player stands at the eye
	_focus.global_position = Vector3(fp.x, _ground(fp.x, fp.z), fp.z)
	_force_stream(_focus.global_position)
	await _frames(90)  # settle shader compiles / async loads
	var cs: Node = _streamer()
	if cs != null and cs.has_method(&"reset_mount_timing_stats"):
		cs.call(&"reset_mount_timing_stats")
	var ground_view: bool = eye.y - _ground(eye.x, eye.z) < 12.0 and not bool(v.get("topdown", false))
	var base_dir: Vector3 = tgt - eye
	var r: Dictionary = await _sample_view(eye, base_dir, ground_view)
	if _hud_ab:
		# Interleaved A/B (HUD 12-07: the old on-then-off order put warm-up in the HUD-on phase). ABBA pairs of
		# AB_BLOCK frames, both phases of a pair replay the same yaw range; a short settle after every toggle is
		# dropped and the first pair is discarded as warm-up.
		var saved: Array = []
		var n2d: int = 0
		var on_t := PackedFloat32Array()
		var off_t := PackedFloat32Array()
		var on_acc: Dictionary = {}
		var off_acc: Dictionary = {}
		var npairs: int = AB_PAIRS + 1
		for p in npairs:
			var a0: float = TAU * float(p) / float(npairs)
			var a1: float = TAU * float(p + 1) / float(npairs)
			var order: Array = [false, true] if p % 2 == 0 else [true, false]
			for off: bool in order:
				if off:
					n2d = _hud_hide(saved)
				else:
					_hud_restore(saved)
				await _frames(AB_SETTLE)
				var junk: Dictionary = {}
				var tt: PackedFloat32Array = await _sample_block(eye, base_dir, ground_view, a0, a1, AB_BLOCK,
						junk if p == 0 else (off_acc if off else on_acc))
				if p == 0:
					continue
				if off:
					off_t.append_array(tt)
				else:
					on_t.append_array(tt)
		_hud_restore(saved)
		await _frames(10)
		var rn: Dictionary = _summarize(on_t, on_acc)
		var rh: Dictionary = _summarize(off_t, off_acc)
		r["hud_visible_2d_roots"] = n2d
		r["hud_ab_method"] = "ABBA interleaved, %d-frame blocks, %d pairs (+1 discarded), %d-frame settle per toggle" % [AB_BLOCK, AB_PAIRS, AB_SETTLE]
		r["hud_on"] = {"avg_ms": rn["avg_ms"], "avg_fps": rn["avg_fps"], "low1_fps": rn["low1_fps"], "max_ms": rn["max_ms"],
			"process_avg_ms": rn["process_avg_ms"], "render_cpu_avg_ms": rn["render_cpu_avg_ms"], "gpu_avg_ms": rn["gpu_avg_ms"]}
		r["hud_off"] = {"avg_ms": rh["avg_ms"], "avg_fps": rh["avg_fps"], "low1_fps": rh["low1_fps"], "max_ms": rh["max_ms"],
			"process_avg_ms": rh["process_avg_ms"], "render_cpu_avg_ms": rh["render_cpu_avg_ms"], "gpu_avg_ms": rh["gpu_avg_ms"]}
		r["hud_cost_ms"] = snappedf(float(rn["avg_ms"]) - float(rh["avg_ms"]), 0.01)
		_log("%-34s [ABBA] HUD on %5.1f fps %6.2f ms (1%%low %5.1f, rcpu %5.2f gpu %5.2f) | HUD off %5.1f fps %6.2f ms (1%%low %5.1f, rcpu %5.2f gpu %5.2f) | HUD cost %+5.2f ms | 2D roots hidden %d" % [
			name, rn["avg_fps"], rn["avg_ms"], rn["low1_fps"], rn["render_cpu_avg_ms"], rn["gpu_avg_ms"],
			rh["avg_fps"], rh["avg_ms"], rh["low1_fps"], rh["render_cpu_avg_ms"], rh["gpu_avg_ms"], r["hud_cost_ms"], n2d])
	r["view"] = name
	r["eye"] = [snappedf(eye.x, 0.1), snappedf(eye.y, 0.1), snappedf(eye.z, 0.1)]
	r["yaw_sweep"] = ground_view
	_log("%-34s avg %6.2f ms (%5.1f fps) 1%%low %5.1f fps max %6.1f gpu %5.2f ms proc %5.2f phys %5.2f rcpu %5.2f draws %5d/%5d prims %5.2fM vram %6.0f MB chunks %d" % [
		name, r["avg_ms"], r["avg_fps"], r["low1_fps"], r["max_ms"], r["gpu_avg_ms"], r["process_avg_ms"], r["physics_avg_ms"], r["render_cpu_avg_ms"],
		r["draws_avg"], r["draws_max"], float(r["prims_avg"]) / 1e6, r["vram_mb"], r["chunks_loaded"]])
	return r


func _road_streamer() -> Node:
	var n: Node = _world.find_child("RoadNetwork", true, false) if _world != null else null
	return n if n != null and n.has_method(&"get_stream_stats") else null


const AB_BLOCK: int = 45
const AB_PAIRS: int = 4
const AB_SETTLE: int = 6


## Hides every visible CanvasLayer / top-level CanvasItem (+ disable_2d); fills `saved`, returns the count.
func _hud_hide(saved: Array) -> int:
	saved.clear()
	for c in root.find_children("*", "CanvasLayer", true, false):
		if (c as CanvasLayer).visible:
			saved.append(c)
			(c as CanvasLayer).visible = false
	for c in root.find_children("*", "CanvasItem", true, false):
		if not (c.get_parent() is CanvasItem) and (c as CanvasItem).visible:
			saved.append(c)
			(c as CanvasItem).visible = false
	root.set(&"disable_2d", true)
	return saved.size()


func _hud_restore(saved: Array) -> void:
	root.set(&"disable_2d", false)
	for c: Variant in saved:
		if is_instance_valid(c):
			if c is CanvasLayer:
				(c as CanvasLayer).visible = true
			else:
				(c as CanvasItem).visible = true
	saved.clear()


## n frames with the ground-view yaw sweeping a0..a1 (same range replayed for both A/B phases).
func _sample_block(eye: Vector3, base_dir: Vector3, ground_view: bool, a0: float, a1: float, n: int, acc: Dictionary) -> PackedFloat32Array:
	var times := PackedFloat32Array()
	if ground_view:
		_cam.look_at(eye + base_dir.rotated(Vector3.UP, a0), Vector3.UP)
	await process_frame
	var last: int = Time.get_ticks_usec()
	for i in n:
		if ground_view:
			_cam.look_at(eye + base_dir.rotated(Vector3.UP, lerpf(a0, a1, float(i) / float(n))), Vector3.UP)
		await process_frame
		var now: int = Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
		_stats_sample(acc)
	return times


func _sample_view(eye: Vector3, base_dir: Vector3, ground_view: bool) -> Dictionary:
	var times := PackedFloat32Array()
	var acc: Dictionary = {}
	var last: int = Time.get_ticks_usec()
	for i in _frames_n:
		if ground_view:
			var ang: float = TAU * float(i) / float(_frames_n)
			_cam.look_at(eye + base_dir.rotated(Vector3.UP, ang), Vector3.UP)
		await process_frame
		var now: int = Time.get_ticks_usec()
		times.append(float(now - last) / 1000.0)
		last = now
		_stats_sample(acc)
	return _summarize(times, acc)


func _flythrough() -> Dictionary:
	var start: Vector2 = FLY_PATH[0]
	var p0 := Vector3(start.x, _ground(start.x, start.y) + 1.8, start.y)
	_cam.global_position = p0
	_focus.global_position = p0
	_force_stream(p0)
	await _frames(60)
	var cs: Node = _streamer()
	if cs != null and cs.has_method(&"reset_mount_timing_stats"):
		cs.call(&"reset_mount_timing_stats")
	var rs: Node = _road_streamer()
	if rs != null and rs.has_method(&"reset_stream_stats"):
		rs.call(&"reset_stream_stats")
	const EXTRUDER := "res://procgen/OsmBuildingExtruder.gd"
	var ext: Script = load(EXTRUDER) as Script if ResourceLoader.has_cached(EXTRUDER) else null
	if ext != null and _has_static(ext, "reset_deferred_stats"):
		ext.call(&"reset_deferred_stats")
	var times := PackedFloat32Array()
	var acc: Dictionary = {}
	var dist_total: float = 0.0
	var seg: int = 0
	var seg_t: float = 0.0
	var last: int = Time.get_ticks_usec()
	var dt: float = 1.0 / 60.0
	var hitch_log: PackedStringArray = []
	while seg < FLY_PATH.size() - 1:
		var a: Vector2 = FLY_PATH[seg]
		var b: Vector2 = FLY_PATH[seg + 1]
		var seg_len: float = a.distance_to(b)
		seg_t += FLY_SPEED_MPS * dt
		if seg_t >= seg_len:
			seg_t -= seg_len
			seg += 1
			dist_total += seg_len
			continue
		var p: Vector2 = a.lerp(b, seg_t / seg_len)
		var ahead: Vector2 = a.lerp(b, minf(1.0, (seg_t + 10.0) / seg_len))
		var pos := Vector3(p.x, _ground(p.x, p.y) + 1.8, p.y)
		_cam.global_position = pos
		if ahead.distance_to(p) > 0.5:
			_cam.look_at(Vector3(ahead.x, pos.y, ahead.y), Vector3.UP)
		_focus.global_position = pos
		_added_frame.clear()
		var pc0: int = _pipeline_compiles()
		var obj0: int = int(Performance.get_monitor(Performance.OBJECT_COUNT))
		await process_frame
		var now: int = Time.get_ticks_usec()
		var ft: float = float(now - last) / 1000.0
		last = now
		times.append(ft)
		if ft > 50.0 and hitch_log.size() < 40:
			var stx: Dictionary = cs.call(&"get_streaming_stats") if cs != null else {}
			var rsx: Dictionary = rs.call(&"get_stream_stats") if rs != null else {}
			hitch_log.append("%.0fms@(%.0f,%.0f) stream=%.1fms road=%.1fms pso+%d proc=%.1f phys=%.1f rcpu=%.2f gpu=%.2f objs%+d added[%s]" % [ft, pos.x, pos.z, float(stx.get("last_frame_mount_ms", 0.0)), float(rsx.get("frame_last_ms", 0.0)), _pipeline_compiles() - pc0, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, RenderingServer.viewport_get_measured_render_time_cpu(_vp_rid), RenderingServer.viewport_get_measured_render_time_gpu(_vp_rid), int(Performance.get_monitor(Performance.OBJECT_COUNT)) - obj0, _top_added(3)])
		dt = clampf(ft / 1000.0, 1.0 / 240.0, 0.1)
		_stats_sample(acc)
	var r: Dictionary = _summarize(times, acc)
	r["path_m"] = snappedf(dist_total, 1.0)
	r["speed_mps"] = FLY_SPEED_MPS
	r["hitches_gt50"] = hitch_log
	_log("hitches>50ms: " + ", ".join(hitch_log))
	_log("flythrough %.0f m @ %.0f m/s: avg %.2f ms (%.1f fps) 1%%low %.1f fps max %.1f ms hitches>33ms %d stream max frame %.2f ms mount %.2f ms deferred %.2f ms vram %.0f MB" % [
		dist_total, FLY_SPEED_MPS, r["avg_ms"], r["avg_fps"], r["low1_fps"], r["max_ms"], r["hitches_33ms"],
		r["stream_max_frame_ms"], r["stream_max_mount_ms"], r["stream_max_deferred_ms"], r["vram_mb"]])
	var stf: Dictionary = cs.call(&"get_streaming_stats") if cs != null else {}
	r["mount_phase_max_ms"] = stf.get("mount_phase_max_ms", {})
	r["mount_phase_avg_ms"] = stf.get("mount_phase_avg_ms", {})
	r["mount_phase_count"] = int(stf.get("mount_phase_count", 0))
	_log("mount phases (n=%d) max %s avg %s" % [r["mount_phase_count"], str(r["mount_phase_max_ms"]), str(r["mount_phase_avg_ms"])])
	if rs != null:
		var rst: Dictionary = rs.call(&"get_stream_stats")
		r["road_stream"] = rst
		_log("road stream: mounts %d sync %d mount max %.2f ms read(worker) max %.2f ms main frame max %.2f ms" % [
			int(rst.get("mounts", 0)), int(rst.get("sync_loads", 0)), float(rst.get("mount_max_ms", 0.0)),
			float(rst.get("read_max_ms", 0.0)), float(rst.get("frame_max_ms", 0.0))])
	if ext != null and _has_static(ext, "get_deferred_stats"):
		var dst: Dictionary = ext.call(&"get_deferred_stats")
		r["deferred_items"] = dst.get("items", {})
		r["deferred_worst_key"] = dst.get("worst_key", "")
		r["deferred_worst_ms"] = dst.get("worst_ms", 0.0)
		var items: Dictionary = dst.get("items", {})
		var ks: Array = items.keys()
		ks.sort_custom(func(a, b): return float((items[a] as Dictionary).get("ms", 0.0)) > float((items[b] as Dictionary).get("ms", 0.0)))
		var top: PackedStringArray = []
		for i in mini(5, ks.size()):
			var it: Dictionary = items[ks[i]]
			top.append("%s %.2fms %s%s" % [ks[i], float(it.get("ms", 0.0)), str(it.get("kind", "")), " forced" if bool(it.get("forced", false)) else ""])
		_log("deferred items (n=%d) worst=%s top: %s" % [items.size(), str(dst.get("worst_key", "")), ", ".join(top)])
	return r
