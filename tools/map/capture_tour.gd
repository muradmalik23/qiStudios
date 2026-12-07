extends SceneTree
## MAP capture tour (lod worker). Run via tools/map/capture.ps1 (takes .tools/capture.lock).
## Godot args after `--`:
##   --views=<comma list|all|core|dorms|landmarks|audit|edges>   (names or group names, mixed OK)
##   --tag=<name>            output dir build/captures/map/<tag>/
##   --night                 keep the world's night lighting for every view (default: audit sun, fog/glow off)
##   --settle=<frames>       extra frames after streaming is idle (default 18)
##   --views-file=<res path> default res://tools/map/views.json
##   --no-clean              keep gameplay overlays (enemies/drones/status labels/cutscene); default hides them.
##   Every view pins WeatherTimeController (auto-cycle off, 13:00 or 22:00 for night views).
## Instantiates res://world/PurdueOneToOneWorld.tscn under a node named "VisualCaptureHarness"
## (=> PurdueOneToOneWorld._is_visual_capture_harness_active() is true => patrol spawning off).

const WORLD_SCENE := "res://world/PurdueOneToOneWorld.tscn"
const TERRAIN_DATA_PATH := "res://procgen/terrain/TerrainData.gd"
const MAX_STREAM_WAIT_FRAMES := 600

var _views_arg: String = "core"
var _tag: String = "default"
var _night_all: bool = false
var _settle: int = 18
var _views_file: String = "res://tools/map/views.json"
var _out_w: int = 0
var _out_h: int = 0
var _clean: bool = true

var _harness: Node3D
var _world: Node3D
var _cam: Camera3D
var _focus: Node3D
var _sun: DirectionalLight3D
var _env: Environment
var _env_saved: Dictionary = {}
var _hidden_lights: Array = []
var _terrain_data: Script
var _log_lines: PackedStringArray = []
var _failures: int = 0


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--views="):
			_views_arg = a.substr(8)
		elif a.begins_with("--tag="):
			_tag = a.substr(6)
		elif a == "--night":
			_night_all = true
		elif a.begins_with("--settle="):
			_settle = int(a.substr(9))
		elif a.begins_with("--width="):
			_out_w = int(a.substr(8))
		elif a.begins_with("--height="):
			_out_h = int(a.substr(9))
		elif a.begins_with("--views-file="):
			_views_file = a.substr(13)
		elif a == "--no-clean":
			_clean = false
	_run.call_deferred()


func _log(s: String) -> void:
	print("[capture] ", s)
	_log_lines.append(s)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _ground(x: float, z: float) -> float:
	if _terrain_data != null:
		return float(_terrain_data.call(&"height_at", x, z))
	return 0.0


func _run() -> void:
	var t0: int = Time.get_ticks_msec()
	var views: Array = _select_views()
	if views.is_empty():
		_log("FAIL: no views matched '%s'" % _views_arg)
		await _shutdown_and_quit(1)
		return
	var out_dir: String = ProjectSettings.globalize_path("res://build/captures/map/%s" % _tag)
	DirAccess.make_dir_recursive_absolute(out_dir)

	if ResourceLoader.exists(TERRAIN_DATA_PATH):
		_terrain_data = load(TERRAIN_DATA_PATH)
		if _terrain_data != null and not bool(_terrain_data.call(&"ensure_loaded")):
			_log("WARN: TerrainData.ensure_loaded() false; heights = 0")
			_terrain_data = null

	_harness = Node3D.new()
	_harness.name = "VisualCaptureHarness"
	root.add_child(_harness)
	var ps: PackedScene = load(WORLD_SCENE)
	if ps == null:
		_log("FAIL: cannot load " + WORLD_SCENE)
		await _shutdown_and_quit(1)
		return
	var tw: int = Time.get_ticks_msec()
	_world = ps.instantiate() as Node3D
	_harness.add_child(_world)
	await _frames(10)
	if _world.get_script() == null:
		_log("FAIL: PurdueOneToOneWorld.gd failed to load (parse error elsewhere in the tree? see .err log)")
		await _shutdown_and_quit(4)
		return
	_log("world ready in %d ms" % (Time.get_ticks_msec() - tw))

	_focus = Node3D.new()
	_focus.name = "CaptureFocus"
	_world.add_child(_focus)
	_cam = Camera3D.new()
	_cam.name = "CaptureCamera"
	_cam.near = 0.1
	_cam.far = 9000.0
	_world.add_child(_cam)
	_find_env()
	_sun = DirectionalLight3D.new()
	_sun.name = "CaptureAuditSun"
	_sun.rotation = Vector3(deg_to_rad(-48.0), deg_to_rad(-35.0), 0.0)
	_sun.light_energy = 1.6
	_sun.light_color = Color(1.0, 0.96, 0.9)
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 600.0
	_sun.visible = false
	_world.add_child(_sun)
	if _out_w > 0 and _out_h > 0 and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_size(Vector2i(_out_w, _out_h))
		await _frames(3)
	_log("window %s viewport %s" % [DisplayServer.window_get_size(), root.get_viewport().get_visible_rect().size])

	for v: Dictionary in views:
		await _capture_view(v, out_dir)

	var log_dir: String = ProjectSettings.globalize_path("res://build/logs/map")
	DirAccess.make_dir_recursive_absolute(log_dir)
	var f := FileAccess.open(log_dir.path_join("capture_%s.txt" % _tag), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log_lines) + "\n")
		f.close()
	_log("done: %d views, %d failures, %.1f s" % [views.size(), _failures, (Time.get_ticks_msec() - t0) / 1000.0])
	await _shutdown_and_quit(1 if _failures > 0 else 0)


## Clean exit (fixes the intermittent 0xC0000005 / -1073741819 after "done: N views").
## A bare quit() with the world still in the tree defers ALL teardown to SceneTree::finalize, where
## PurdueOneToOneWorld/ChunkStreamer3D _exit_tree (unload chunks, wait WorkerThreadPool payload and
## landmark-prewarm tasks, clear static mesh/material caches) races the RenderingServer/physics shutdown.
## Mirror the in-game exit instead: free the world while the engine is fully alive, drain background
## tasks, clear static caches, let the RenderingServer process the frees, then quit.
func _shutdown_and_quit(code: int) -> void:
	_hidden_lights.clear()
	_env = null
	_env_saved.clear()
	if is_instance_valid(_harness):
		if is_instance_valid(_cam):
			_cam.current = false
		printerr("[capture] teardown: freeing harness")
		root.remove_child(_harness)  # => _exit_tree teardown runs now, on the main thread
		_harness.free()
		printerr("[capture] teardown: harness freed")
	_harness = null
	_world = null
	_cam = null
	_sun = null
	_focus = null
	# Defensive: anything still in flight (payload tasks, landmark prewarm) must finish before caches go.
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
	printerr("[capture] teardown: caches cleared")
	# Let the RenderingServer / physics servers process the queued frees before finalize.
	for i in 8:
		await process_frame
	if DisplayServer.get_name() != "headless":  # dummy renderer never emits frame_post_draw
		await RenderingServer.frame_post_draw
	printerr("[capture] teardown: quit(%d)" % code)
	quit(code)


func _has_static(scr: Script, method: String) -> bool:
	if scr == null:
		return false
	for m: Dictionary in scr.get_script_method_list():
		if str(m.get("name", "")) == method and (int(m.get("flags", 0)) & METHOD_FLAG_STATIC) != 0:
			return true
	return false


func _select_views() -> Array:
	var txt: String = FileAccess.get_file_as_string(_views_file)
	var parsed: Variant = JSON.parse_string(txt)
	if not (parsed is Dictionary):
		push_error("views file parse failed: " + _views_file)
		return []
	var all: Array = (parsed as Dictionary).get("views", [])
	var want: PackedStringArray = _views_arg.split(",", false)
	var out: Array = []
	for v: Dictionary in all:
		var name: String = v.get("name", "")
		var groups: Array = v.get("groups", [])
		for w: String in want:
			w = w.strip_edges()
			if w == "all" or w == name or groups.has(w) or (w.length() >= 2 and name.begins_with(w + "_")):
				out.append(v)
				break
	return out


func _find_env() -> void:
	var we: WorldEnvironment = _find_first(_world, "WorldEnvironment") as WorldEnvironment
	if we != null:
		_env = we.environment


func _find_first(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find_first(c, cls)
		if r != null:
			return r
	return null


func _apply_lighting(night: bool) -> void:
	_sun.visible = not night
	if _env == null:
		return
	if _env_saved.is_empty():
		_env_saved = {
			"fog_enabled": _env.fog_enabled,
			"volumetric_fog_enabled": _env.volumetric_fog_enabled,
			"glow_enabled": _env.glow_enabled,
			"ambient_light_energy": _env.ambient_light_energy,
			"background_energy_multiplier": _env.background_energy_multiplier,
		}
	if night:
		for k: String in _env_saved:
			_env.set(k, _env_saved[k])
		for l in _hidden_lights:
			if is_instance_valid(l):
				l.visible = true
		_hidden_lights.clear()
	else:
		_env.fog_enabled = false
		_env.volumetric_fog_enabled = false
		_env.glow_enabled = false
		_env.ambient_light_energy = maxf(float(_env_saved["ambient_light_energy"]), 0.6)
		_env.background_energy_multiplier = maxf(float(_env_saved["background_energy_multiplier"]), 1.5)
		for fv in _world.find_children("*", "FogVolume", true, false):
			if fv.visible:
				fv.visible = false
				_hidden_lights.append(fv)
		# world's own moon/rim directional lights would fight the audit sun
		for l in _world.find_children("*", "DirectionalLight3D", true, false):
			if l != _sun and l.visible:
				l.visible = false
				_hidden_lights.append(l)


## Deterministic world state for captures: no intro cutscene, fixed clock,
## no weather/time auto-cycling (otherwise views drift from noon to night).
func _pin_world_state(night: bool) -> void:
	var cd: Node = null
	var cdv: Variant = _world.get(&"_cutscene_director")
	if cdv is Node and is_instance_valid(cdv):
		cd = cdv
	else:
		cd = _world.find_child("CutsceneDirector", true, false)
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
			wt.call(&"set_time_of_day", 22.0 if night else 13.0)
	for c in _world.find_children("*", "Camera3D", true, false):
		if c != _cam and (c as Camera3D).current:
			(c as Camera3D).current = false
	if _clean:
		_hide_gameplay_overlays()


const _CLEAN_NAME_TOKENS: Array[String] = ["drone", "enemy", "enemies", "patrol", "boss", "waypointbeacon", "sectorlock", "construction", "hostile"]
const MATCH_SCRIPT_DIR := "res://gameplay/match/"
const SECTOR_SCRIPT_PATH := "res://gameplay/match/Sector.gd"
const MARKER_SCRIPT_PATH := "res://gameplay/match/MatchMarker3D.gd"
const _CLEAN_GROUPS: Array[StringName] = [&"enemies", &"enemy", &"drone", &"drones", &"npc", &"hostile"]


## -Clean (default on): hide gameplay overlays so audit shots show only the map.
func _hide_gameplay_overlays() -> void:
	var tree: SceneTree = _world.get_tree()
	for g in _CLEAN_GROUPS:
		for n in tree.get_nodes_in_group(g):
			if n is Node3D:
				(n as Node3D).visible = false
				n.process_mode = Node.PROCESS_MODE_DISABLED
	for n in _world.find_children("*", "Node3D", true, false):
		var low: String = String(n.name).to_lower()
		for tok in _CLEAN_NAME_TOKENS:
			if low.contains(tok):
				(n as Node3D).visible = false
				n.process_mode = Node.PROCESS_MODE_DISABLED
				break
	var dist_re := RegEx.new()
	dist_re.compile("\\d+\\s?m\\b")
	for l in root.find_children("*", "Label3D", true, false):
		var lab := l as Label3D
		var txt: String = lab.text
		if (txt.contains("[") or txt.contains("OCCUPIED") or txt.contains("CLOSED")
				or lab.fixed_size or lab.no_depth_test or dist_re.search(txt) != null):
			lab.visible = false
	# Match overlays (rc3, lead): Sector capture zones (gameplay/match/Sector.gd: gold dashed Boundary band +
	# beige curtain, state-dependent => non-deterministic world shots) and every Label3D owned by a Match node
	# (objective text). Hidden at capture time only; Match files are untouched and keep processing.
	for n in _world.find_children("*", "Node", true, false):
		var sc: Script = n.get_script() as Script
		if sc == null or not sc.resource_path.begins_with(MATCH_SCRIPT_DIR):
			continue
		if (sc.resource_path == SECTOR_SCRIPT_PATH or sc.resource_path == MARKER_SCRIPT_PATH) and n is Node3D:
			(n as Node3D).visible = false
		for l in n.find_children("*", "Label3D", true, false):
			(l as Label3D).visible = false
		if n is Label3D:
			(n as Label3D).visible = false
	# Objective / waypoint HUD: every CanvasLayer and top-level Control anywhere (autoloads included).
	for c in root.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	for c in root.find_children("*", "CanvasItem", true, false):
		if not (c.get_parent() is CanvasItem):
			(c as CanvasItem).visible = false
	# Belt and braces: HUD scripts that re-show themselves every frame or draw straight into the root
	# canvas are cut by not rendering 2D at all in -Clean shots (3D and Label3D are unaffected).
	if &"disable_2d" in root:
		root.set(&"disable_2d", true)


func _hide_player_and_hud() -> void:
	for p in _world.get_tree().get_nodes_in_group("player"):
		if p is Node3D:
			(p as Node3D).visible = false
			p.process_mode = Node.PROCESS_MODE_DISABLED
	var pl: Node = _world.get_node_or_null("Player")
	if pl is Node3D:
		(pl as Node3D).visible = false
		pl.process_mode = Node.PROCESS_MODE_DISABLED
	for c in _world.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	for c in root.get_children():
		if c is CanvasLayer:
			(c as CanvasLayer).visible = false
		elif c is Control:
			(c as Control).visible = false


func _chunk_streamer() -> Node:
	var cs: Variant = _world.get(&"_chunk_streamer")
	if cs is Node and is_instance_valid(cs):
		return cs
	return _world.find_child("ChunkStreamer3D", true, false)


func _call_flex(obj: Object, method: String, pos: Vector3) -> Variant:
	var argc: int = 1
	for m: Dictionary in obj.get_method_list():
		if m.get("name", "") == method:
			argc = (m.get("args", []) as Array).size()
			break
	var args: Array = []
	if argc >= 1:
		args.append(pos)
	if argc >= 2:
		args.append(true)
	return obj.callv(method, args)


func _force_streaming(focus: Vector3, eye: Vector3) -> void:
	var cs: Node = _chunk_streamer()
	if cs != null:
		if cs.has_method(&"set_focus_target"):
			cs.call(&"set_focus_target", _focus)
		if &"include_player_group_foci" in cs:
			cs.set(&"include_player_group_foci", false)
		if cs.has_method(&"force_update_streaming"):
			cs.call(&"force_update_streaming", focus, true)
	for tname in ["Terrain", "RoadNetwork", "PedestrianSurfaces", "Greenspace", "FarLod"]:
		var n: Node = _world.find_child(tname, true, false)
		if n == null:
			continue
		for m in ["set_capture_camera", "set_focus_camera"]:
			if n.has_method(m):
				n.call(m, _cam)
		for m in ["prime_at_position", "force_update_streaming", "force_update", "prime"]:
			if n.has_method(m):
				_call_flex(n, m, eye)
				break


func _capture_view(v: Dictionary, out_dir: String) -> void:
	var name: String = v.get("name", "view")
	var e: Array = v.get("eye", [0, 50, 0])
	var t: Array = v.get("target", [0, 0, 0])
	var ex: float = float(e[0]); var ez: float = float(e[2])
	var tx: float = float(t[0]); var tz: float = float(t[2])
	var abs_y: bool = bool(v.get("abs", false))
	var eye := Vector3(ex, float(e[1]) + (0.0 if abs_y else _ground(ex, ez)), ez)
	var tgt := Vector3(tx, float(t[1]) + (0.0 if abs_y else _ground(tx, tz)), tz)
	# Streaming focus = where a player would stand: the eye for ground-level views (else views looking
	# far down a street load chunks around the distant target and show far LOD next to the camera),
	# the target for aerial views. A view may override with "focus": [x, z].
	var ground_view: bool = (eye.y - _ground(ex, ez)) < 30.0
	var fa: Array = v.get("focus", [ex, ez] if ground_view else [tx, tz])
	var focus := Vector3(float(fa[0]), _ground(float(fa[0]), float(fa[1])), float(fa[1]))
	var night: bool = _night_all or bool(v.get("night", false))

	_pin_world_state(night)
	_hide_player_and_hud()
	_apply_lighting(night)
	_cam.fov = float(v.get("fov", 60.0))
	_cam.global_position = eye
	if bool(v.get("topdown", false)):
		_cam.look_at(tgt, Vector3(0, 0, -1))
	else:
		_cam.look_at(tgt, Vector3.UP)
	_cam.current = true
	_focus.global_position = focus
	_sun.directional_shadow_max_distance = clampf(eye.distance_to(tgt) * 2.0, 200.0, 1500.0)

	var ts: int = Time.get_ticks_msec()
	_force_streaming(focus, eye)
	await _frames(2)
	var cs: Node = _chunk_streamer()
	var waited: int = 0
	while waited < MAX_STREAM_WAIT_FRAMES:
		_force_streaming(focus, eye)
		await _frames(3)
		waited += 3
		var pend: int = 0
		if cs != null and cs.has_method(&"get_pending_queue_count"):
			pend = int(cs.call(&"get_pending_queue_count"))
		if pend == 0 and waited >= 6:
			break
	_cam.current = true
	_hide_player_and_hud()
	await _frames(maxi(_settle, 4))
	if _clean:
		_hide_gameplay_overlays()  # catch HUD/labels spawned or re-shown during the settle frames
		await _frames(1)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	var path: String = out_dir.path_join(name + ".png")
	var err: int = ERR_CANT_CREATE
	if img != null and not img.is_empty():
		if _out_w > 0 and _out_h > 0 and (img.get_width() != _out_w or img.get_height() != _out_h):
			img.resize(_out_w, _out_h, Image.INTERPOLATE_LANCZOS)
		err = img.save_png(path)
	var loaded: int = int(cs.call(&"get_loaded_chunk_count")) if cs != null and cs.has_method(&"get_loaded_chunk_count") else -1
	var pending: int = int(cs.call(&"get_pending_queue_count")) if cs != null and cs.has_method(&"get_pending_queue_count") else -1
	var dc: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var prims: int = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var vram: float = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576.0
	if err != OK or dc == 0:
		_failures += 1
	_log("%s %s eye=(%.0f,%.1f,%.0f) chunks=%d pending=%d wait=%df %dms draws=%d prims=%d vram=%.0fMB fps=%.0f%s -> %s" % [
		"OK  " if err == OK else "FAIL", name, eye.x, eye.y, eye.z, loaded, pending, waited,
		Time.get_ticks_msec() - ts, dc, prims, vram, Engine.get_frames_per_second(),
		" night" if night else "", path])
