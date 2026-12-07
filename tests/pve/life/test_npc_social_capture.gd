extends SceneTree
## Vulkan capture of the social crowd behaviour in the real match world (NOT a headless test).
##   Godot --audio-driver Dummy --path . --resolution 1600x900 -s res://tests/pve/life/test_npc_social_capture.gd
## Loads res://world/PurdueOneToOneWorld.tscn (life_mount runs normally) and reuses the mounted
## World/NPCs/PedestrianCrowdManager. Liberates the Memorial Mall sector, then frames a real campus bench with
## a seated student, a lawn sitter and a chatting group. Writes build/captures/life/crowd_social.png.
## Run under .tools\capture.lock.

const WORLD_PATH := "res://world/PurdueOneToOneWorld.tscn"
const LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"
const OUT_DIR := "res://build/captures/life/"
const MALL := Vector3(-21.0, 0.0, 248.0)

var _loader: Script
var _world: Node3D
var _cam: Camera3D
var _crowd: Node
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("SKIP: social capture needs a Vulkan display")
		quit(0)
		return
	_rng.seed = 77
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _gh(x: float, z: float) -> float:
	if _loader == null or not _has_static(_loader, "get_ground_height"):
		return 0.0
	return float(_loader.call(&"get_ground_height", Vector2(x, z)))


static func _has_static(scr: Script, fn: String) -> bool:
	for m: Dictionary in scr.get_script_method_list():
		if String(m.get("name", "")) == fn:
			return true
	return false


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	root.size = Vector2i(1600, 900)
	_loader = load(LOADER_PATH)
	if _loader != null and _has_static(_loader, "ensure_loaded"):
		_loader.call(&"ensure_loaded")
	var ps: Variant = load(WORLD_PATH)
	if ps is PackedScene:
		_world = (ps as PackedScene).instantiate() as Node3D
	if _world == null:
		print("ERROR: world failed to load")
		quit(1)
		return
	root.add_child(_world)
	_cam = Camera3D.new()
	_cam.fov = 55.0
	_cam.far = 3000.0
	_world.add_child(_cam)
	_cam.make_current()
	for i: int in range(240):
		if bool(_world.get(&"mounts_complete")):
			break
		await _frames(1)
	_crowd = _world.get_node_or_null(^"NPCs/PedestrianCrowdManager")
	if _crowd == null:
		print("ERROR: no mounted PedestrianCrowdManager")
		quit(1)
		return
	await _frames(30)
	_crowd.call(&"rescan_benches")
	var spots: Variant = _crowd.call(&"get_social_spots")
	print("INFO: social stats after bench scan: ", _crowd.call(&"get_social_stats"))
	# Liberate the sector holding the mall so students relax there.
	var sidx: int = int(_crowd.call(&"_sector_index_at", MALL))
	var sid: StringName = &"S2"
	var ids: Variant = _crowd.get(&"_sector_ids")
	if ids is Array and sidx >= 0 and sidx < (ids as Array).size():
		sid = StringName((ids as Array)[sidx])
	_crowd.call(&"set_focus_positions", PackedVector3Array([MALL]))
	_crowd.call(&"notify_sector_state", sid, &"liberated")
	print("INFO: liberated %s for the mall" % sid)
	await _frames(150)   # cheer + refill
	# Pick a real bench seat (prefer a bench with both seats free, close to a lawn).
	var bench_n: int = int(spots.bench_seats)
	var s: int = int(spots.find_free_seat(MALL, 90.0, bench_n == 0))
	if s < 0:
		s = int(spots.find_free_seat(MALL, 250.0, true))
	if s < 0:
		print("ERROR: no seat found")
		quit(1)
		return
	var seat: Vector3 = spots.seat_pos[s]
	var syaw: float = float(spots.seat_yaw[s])
	print("INFO: seat %d at %s yaw %.2f kind %d (bench seats in world: %d)" % [s, seat, syaw, int(spots.seat_kind[s]), bench_n])
	_crowd.call(&"set_focus_positions", PackedVector3Array([seat]))
	await _frames(60)
	var used: Dictionary = {}
	# (1) bench sitter(s)
	var a1: int = _nearest_free(seat, used)
	if a1 >= 0:
		_crowd.call(&"_start_sit", a1, s)
		_crowd.call(&"_settle_now", a1)
		used[a1] = true
	var s2: int = int(spots.find_free_seat(seat, 1.2, bench_n == 0))
	if s2 >= 0:
		var a2: int = _nearest_free(seat, used)
		if a2 >= 0:
			_crowd.call(&"_start_sit", a2, s2)
			_crowd.call(&"_settle_now", a2)
			used[a2] = true
	# front of the bench (where the camera and group go)
	var front := Vector3(-sin(syaw), 0.0, -cos(syaw))
	var side := Vector3(front.z, 0.0, -front.x)
	# (2) lawn sitter / lier near the bench
	var lawn_pos := Vector3.INF
	# prefer a lawn spot 3-7 m in front of / beside the bench so everything fits in one frame
	for cand: Vector3 in [seat + front * 3.5 - side * 3.0, seat + front * 4.5 - side * 1.5, seat + front * 3.0 - side * 4.5, seat + front * 5.5]:
		if int(spots.lawn_at(Vector2(cand.x, cand.z))) >= 0 and bool(spots.is_lawn_spot_ok(Vector2(cand.x, cand.z))):
			lawn_pos = Vector3(cand.x, _gh(cand.x, cand.z), cand.z)
			break
	for k: int in range(12):
		if lawn_pos.is_finite():
			break
		var spot: Dictionary = spots.sample_lawn(seat + front * 4.0, 6.0 + k * 3.0, _rng, 8)
		if not spot.is_empty():
			lawn_pos = spot["pos"]
			break
	if lawn_pos.is_finite():
		for n: int in range(2):
			var al: int = _nearest_free(lawn_pos, used)
			if al < 0:
				break
			var lp: Vector3 = lawn_pos - side * (1.4 * n) + front * (0.8 * n)
			if n > 0 and int(spots.lawn_at(Vector2(lp.x, lp.z))) < 0:
				break
			lp.y = _gh(lp.x, lp.z)
			_crowd.call(&"_start_lawn", al, lp)
			_crowd.call(&"_settle_now", al)
			used[al] = true
		print("INFO: lawn spot ", lawn_pos)
	else:
		print("WARN: no lawn near the bench")
	# (3) chatting group: a leader on the walkway near the bench, friends recruited, circle formed
	var lead: int = -1
	var chat_c := seat + front * 3.5 + side * 3.5
	for attempt: int in range(6):
		lead = _nearest_free(chat_c, used, true)
		if lead < 0:
			break
		_free_slots(4, chat_c, used)
		var got: int = int(_crowd.call(&"_recruit_group", lead))
		# move the leader (and so the circle centre) next to the bench
		var px: PackedFloat32Array = _crowd.get(&"_px")
		var pz: PackedFloat32Array = _crowd.get(&"_pz")
		px[lead] = chat_c.x
		pz[lead] = chat_c.z
		_crowd.set(&"_px", px)
		_crowd.set(&"_pz", pz)
		if got > 0 and bool(_crowd.call(&"_start_group_chat", lead, 90.0)):
			break
		used[lead] = true
		lead = -1
	var members: Array[int] = []
	if lead >= 0:
		for e: Dictionary in _crowd.call(&"get_agent_snapshot"):
			if int(e["lead"]) == lead:
				members.append(int(e["index"]))
		for m: int in members:
			_crowd.call(&"_settle_now", m)
			used[m] = true
		print("INFO: chat group leader %d members %s" % [lead, members])
	else:
		print("WARN: no chat group formed")
	await _frames(20)
	# Camera: in front of the bench, slightly to the side, framing bench + group + lawn.
	var subj: Array[Vector3] = [seat]
	var chat_pos := Vector3.INF
	for e: Dictionary in _crowd.call(&"get_agent_snapshot"):
		var idx: int = int(e["index"])
		if used.has(idx):
			print("INFO:   agent %d state=%s pos=%s yaw=%.2f settled=%s pose=%s seat=%d" % [idx, e["state"], e["pos"], float(e["yaw"]), e["settled"], e.get("pose", ""), int(e["seat"])])
		if members.has(idx):
			chat_pos = e["pos"]
			subj.append(e["pos"])
	if lawn_pos.is_finite() and lawn_pos.distance_to(seat) < 30.0:
		subj.append(lawn_pos)
	var c := Vector3.ZERO
	for p: Vector3 in subj:
		c += p
	c /= float(subj.size())
	var radius: float = 0.0
	for p: Vector3 in subj:
		radius = maxf(radius, Vector2(p.x - c.x, p.z - c.z).length())
	var dist: float = clampf(radius * 1.7 + 6.0, 8.0, 26.0)
	var pref: Vector3 = (front * 0.9 + side * 0.25).normalized()
	var dir: Vector3 = _clear_dir(c, pref, dist)
	var eye: Vector3 = c + dir * dist
	eye.y = _gh(eye.x, eye.z) + 2.2
	_cam.global_position = eye
	_cam.look_at(Vector3(c.x, _gh(c.x, c.z) + 0.7, c.z))
	_crowd.call(&"set_focus_positions", PackedVector3Array([c]))
	await _frames(20)
	print("INFO: camera eye %s looking at %s (subjects %d, r=%.1f m)" % [eye, c, subj.size(), radius])
	print("INFO: render ", _crowd.call(&"get_render_stats"), " states=", _crowd.call(&"get_state_counts"), " social=", _crowd.call(&"get_social_stats"))
	await _shot("crowd_social")
	# Close-up of the bench sitter for scale/height checks.
	var eye2: Vector3 = seat + front * 3.2 + side * 1.6
	eye2.y = _gh(eye2.x, eye2.z) + 1.5
	_cam.global_position = eye2
	_cam.look_at(Vector3(seat.x, seat.y + 0.6, seat.z))
	await _frames(8)
	await _shot("crowd_social_bench")
	print("CAPTURE DONE")
	quit(0)


## Nearest active, solo, unmounted agent not yet used.
func _nearest_free(p: Vector3, used: Dictionary, walking: bool = false) -> int:
	var best: int = -1
	var bd: float = INF
	var mount: PackedByteArray = _crowd.get(&"_mount")
	for e: Dictionary in _crowd.call(&"get_agent_snapshot"):
		var idx: int = int(e["index"])
		if used.has(idx) or int(e["lead"]) >= 0 or (idx < mount.size() and mount[idx] != 0):
			continue
		var st: StringName = e["state"]
		if walking and st != &"walk" and st != &"idle":
			continue
		if not walking and (st == &"sit" or st == &"lawn" or st == &"chat"):
			continue
		var d: float = (e["pos"] as Vector3).distance_to(p)
		if d < bd:
			bd = d
			best = idx
	return best


## Send the farthest agents inside so the group can recruit dormant slots.
func _free_slots(n: int, near: Vector3, used: Dictionary) -> void:
	var snap: Array = _crowd.call(&"get_agent_snapshot")
	snap.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return (a["pos"] as Vector3).distance_to(near) > (b["pos"] as Vector3).distance_to(near))
	var k: int = 0
	for e: Dictionary in snap:
		if k >= n:
			break
		var idx: int = int(e["index"])
		if used.has(idx) or int(e["lead"]) >= 0:
			continue
		_crowd.call(&"_make_dormant", idx)
		k += 1


func _clear_dir(target: Vector3, pref: Vector3, dist: float) -> Vector3:
	if _loader == null or not _has_static(_loader, "is_point_inside_any_building"):
		return pref
	var best: Vector3 = pref
	var best_score: float = INF
	var t2 := Vector2(target.x, target.z)
	for k: int in range(32):
		var ang: float = TAU * float(k) / 32.0
		var d := Vector3(cos(ang), 0.0, sin(ang))
		var hits: int = 0
		for s: int in range(1, 15):
			var p: Vector2 = t2 + Vector2(d.x, d.z) * dist * float(s) / 14.0
			var m: float = 2.5 if s == 14 else 0.5
			if bool(_loader.call(&"is_point_inside_any_building", p, m)):
				hits += 1
		var score: float = float(hits) * 10.0 + (1.0 - d.dot(pref))
		if score < best_score:
			best_score = score
			best = d
	return best


func _frames(n: int) -> void:
	for i: int in range(n):
		_force_view()
		await process_frame
	_force_view()


func _force_view() -> void:
	if _cam != null and not _cam.current:
		_cam.make_current()
	for cl: Node in root.find_children("*", "CanvasLayer", true, false):
		(cl as CanvasLayer).visible = false
	for c: Node in root.find_children("*", "Control", true, false):
		if c.get_parent() == root or c.get_parent() is Window:
			(c as Control).visible = false


func _shot(name: String) -> void:
	_force_view()
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path: String = OUT_DIR + name + ".png"
	img.save_png(path)
	print("SAVED ", ProjectSettings.globalize_path(path))
