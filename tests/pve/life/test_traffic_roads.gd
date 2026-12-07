extends SceneTree
## Headless test for ambient traffic (contract §3).
## godot --headless --audio-driver Dummy --path . -s res://tests/pve/life/test_traffic_roads.gd

const TM_PATH := "res://world/TrafficManager.gd"
const LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"
const BUS_PATH := "res://entities/vehicles/CityBus.tscn"

var _fails: int = 0
var _loader: Script
var _saw_reverse: bool = false


func _check(ok: bool, msg: String) -> void:
	if ok:
		print("PASS: ", msg)
	else:
		print("FAIL: ", msg)
		_fails += 1


func _initialize() -> void:
	# root is only inside the tree once the main loop iterates; run then.
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var t0: int = Time.get_ticks_msec()
	_loader = load(LOADER_PATH)
	_check(_loader != null and bool(_loader.call("ensure_loaded")), "OSM loader loads")
	var roads: Array = _loader.call("get_all_roads")
	_check(roads.size() > 100, "real OSM roads present (%d)" % roads.size())

	# Focus: the primary/tertiary street nearest the campus centre (Bell Tower = origin), where play happens.
	var focus := Vector3.ZERO
	var best_len: float = INF
	for r: Dictionary in roads:
		var hw: String = str(r.get("highway", ""))
		if not (hw.begins_with("primary") or hw.begins_with("tertiary")):
			continue
		var pts: PackedVector2Array = r.points
		var m: Vector2 = pts[pts.size() / 2]
		if m.length() < best_len and float(r.get("length_m", 0.0)) > 150.0:
			best_len = m.length()
			focus = Vector3(m.x, 0.0, m.y)
	print("INFO: focus ", focus, " (%.0f m from Bell Tower)" % best_len)

	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var npcs := Node3D.new()
	npcs.name = "NPCs"
	world.add_child(npcs)
	var tm: Node3D = (load(TM_PATH) as Script).new()
	tm.name = "TrafficManager"
	npcs.add_child(tm)
	var focus_ref := [focus]
	tm.call("setup", world, {"seed": 1234, "max_vehicles": 30, "max_bots": 6, "visuals": false,
		"focus_provider": func() -> Vector3: return focus_ref[0]})
	var g: RefCounted = tm.call("get_lane_graph")
	_check(g != null and int(g.call("lane_count")) > 300, "lane graph built (%d lanes, %d clusters)" % [
		int(g.call("lane_count")) if g else 0, (g.get("cluster_nodes") as Array).size() if g else 0])
	print("INFO: setup %d ms" % (Time.get_ticks_msec() - t0))

	# ---------------- 30 s simulation: on-road + overlap ----------------
	var off_road: int = 0
	var overlaps: int = 0
	var samples: int = 0
	var max_count: int = 0
	var moved: float = 0.0
	var last_pos: Dictionary = {}
	var worst_off := ""
	var worst_ov := ""
	var t1: int = Time.get_ticks_msec()
	for chunk: int in range(60):
		tm.call("step_simulation", 0.5)
		var snap: Array = tm.call("get_traffic_snapshot")
		max_count = maxi(max_count, snap.size())
		var road_snap: Array = []
		for v: Dictionary in snap:
			var p: Vector3 = v.pos
			if last_pos.has(v.id):
				moved += (last_pos[v.id] as Vector3).distance_to(p)
			last_pos[v.id] = p
			if StringName(v.kind) == &"delivery_bot":
				continue
			road_snap.append(v)
			samples += 1
			if not bool(_loader.call("is_point_on_any_road", Vector2(p.x, p.z), 1.5)):
				off_road += 1
				if worst_off == "":
					worst_off = "%s id=%d at %s t=%.1f" % [v.kind, v.id, p, (chunk + 1) * 0.5]
		for i: int in range(road_snap.size()):
			for j: int in range(i + 1, road_snap.size()):
				if _obb_overlap(road_snap[i], road_snap[j], 0.85):
					overlaps += 1
					if worst_ov == "":
						worst_ov = "%s#%d vs %s#%d at %s t=%.1f" % [road_snap[i].kind, road_snap[i].id, road_snap[j].kind,
							road_snap[j].id, road_snap[i].pos, (chunk + 1) * 0.5]
	print("INFO: 30 s sim took %d ms, max vehicles %d, vehicle-samples %d, total distance %.0f m" % [
		Time.get_ticks_msec() - t1, max_count, samples, moved])
	print("INFO: stats ", tm.call("get_stats"))
	_check(max_count >= 15, "traffic spawned (max %d vehicles)" % max_count)
	_check(moved > 1500.0, "traffic actually moves (%.0f m total)" % moved)
	_check(off_road == 0, "vehicles stay on roads (margin 1.5 m): %d/%d off %s" % [off_road, samples, worst_off])
	_check(overlaps == 0, "no vehicle overlaps (85%% footprint): %d %s" % [overlaps, worst_ov])

	# ---------------- enemy reaction ----------------
	var snap0: Array = tm.call("get_traffic_snapshot")
	var target: Dictionary = {}
	var best_n: int = -1
	for v: Dictionary in snap0:
		if StringName(v.kind) == &"delivery_bot" or float(v.speed) < 3.0:
			continue
		var n: int = 0
		for w: Dictionary in snap0:
			if (w.pos as Vector3).distance_to(v.pos) < 30.0 and float(w.speed) > 1.0:
				n += 1
		if n > best_n:
			best_n = n
			target = v
	_check(not target.is_empty(), "found a moving vehicle to threaten")
	if not target.is_empty():
		var ep: Vector3 = (target.pos as Vector3) + (target.dir as Vector3) * 20.0
		var enemy := Node3D.new()
		enemy.name = "FakeRobot"
		world.add_child(enemy)
		enemy.global_position = ep
		enemy.add_to_group("enemies")
		var near_ids: Array = []
		for v: Dictionary in snap0:
			if (v.pos as Vector3).distance_to(ep) < 28.0:
				near_ids.append(v.id)
		var stop_t: float = -1.0
		var tt: float = 0.0
		while tt < 4.0:
			tm.call("step_simulation", 0.1)
			tt += 0.1
			var all_stopped: bool = true
			var hz: bool = true
			for v: Dictionary in tm.call("get_traffic_snapshot"):
				if str(v.state) == "reverse":
					_saw_reverse = true
				if near_ids.has(v.id) and (v.pos as Vector3).distance_to(ep) < 35.0:
					if str(v.state) != "reverse" and float(v.speed) > 0.2:
						all_stopped = false
			if all_stopped and stop_t < 0.0:
				stop_t = tt
		var states: Array = []
		var hazards_ok: bool = true
		for v: Dictionary in tm.call("get_traffic_snapshot"):
			if near_ids.has(v.id) and (v.pos as Vector3).distance_to(ep) < 35.0:
				states.append("%s:%s v=%.2f hz=%s" % [v.kind, v.state, v.speed, v.hazards])
				hazards_ok = hazards_ok and bool(v.hazards)
		print("INFO: near-enemy vehicles: ", states)
		_check(stop_t >= 0.0 and stop_t <= 3.05, "vehicles near enemy stop/reverse within 3 s (t=%.1f, %d vehicles)" % [stop_t, near_ids.size()])
		_check(hazards_ok, "hazards on near enemy")
		enemy.remove_from_group("enemies")
		enemy.queue_free()
		# calm -> resume
		tm.call("step_simulation", 13.0)
		var resumed: int = 0
		var cnt: int = 0
		for v: Dictionary in tm.call("get_traffic_snapshot"):
			if near_ids.has(v.id):
				cnt += 1
				if str(v.state) in ["cruise", "bus_stop"]:
					resumed += 1
		_check(cnt == 0 or resumed == cnt, "traffic resumes after calm (%d/%d cruising)" % [resumed, cnt])

	# ---------------- set_combat_alert ----------------
	var snap1: Array = tm.call("get_traffic_snapshot")
	if snap1.size() > 0:
		var ap: Vector3 = snap1[0].pos
		tm.call("set_combat_alert", ap, 30.0)
		tm.call("step_simulation", 1.0)
		var reacting: int = 0
		for v: Dictionary in tm.call("get_traffic_snapshot"):
			if (v.pos as Vector3).distance_to(ap) < 25.0 and str(v.state) != "cruise":
				reacting += 1
		_check(reacting >= 1, "set_combat_alert triggers reaction (%d vehicles)" % reacting)

	# ---------------- lane points / exclusions ----------------
	var lp: Array = tm.call("get_lane_points_near", focus, 60.0)
	var lp_ok: bool = lp.size() > 0
	for d: Dictionary in lp:
		var p: Vector3 = d.pos
		if not (d.has("yaw") and is_finite(float(d.yaw))) or not bool(_loader.call("is_point_on_any_road", Vector2(p.x, p.z), 0.0)):
			lp_ok = false
	_check(lp_ok, "get_lane_points_near returns on-road {pos,yaw} (%d)" % lp.size())
	# right-hand traffic: on two-way roads the lane point sits right of the centreline w.r.t. travel yaw
	var node_pos: PackedVector2Array = g.get("node_pos")
	var lane_a: PackedInt32Array = g.get("lane_a")
	var lane_b: PackedInt32Array = g.get("lane_b")
	var rh_ok: int = 0
	var rh_n: int = 0
	var lrev: PackedInt32Array = g.get("lane_rev")
	var n_one: int = 0
	for x: int in lrev:
		if x < 0:
			n_one += 1
	var ow: Dictionary = {}
	for r: Dictionary in roads:
		var k: String = "%s:%s" % [type_string(typeof(r.get("oneway"))), str(r.get("oneway"))]
		ow[k] = int(ow.get(k, 0)) + 1
	print("INFO: lanes without reverse twin %d/%d; road oneway values %s" % [n_one, lrev.size(), ow])
	var lp_rh: Array = lp.duplicate()
	var probes: int = 0
	for r: Dictionary in roads:
		if probes >= 12:
			break
		if bool(r.get("oneway", false)) or float(r.get("width_m", 0.0)) < 6.0:
			continue
		var rp: PackedVector2Array = r.points
		var mp: Vector2 = rp[rp.size() / 2]
		if mp.length() > 900.0:
			continue
		probes += 1
		lp_rh.append_array(tm.call("get_lane_points_near", Vector3(mp.x, 0, mp.y), 25.0))
	for d: Dictionary in lp_rh:
		if bool(d.oneway):
			continue
		var l: int = int(d.lane)
		var a: Vector2 = node_pos[lane_a[l]]
		var b: Vector2 = node_pos[lane_b[l]]
		var p2 := Vector2((d.pos as Vector3).x, (d.pos as Vector3).z)
		var ab: Vector2 = b - a
		var cpt: Vector2 = a + ab * clampf((p2 - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var yaw: float = float(d.yaw)
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var rgt := Vector2(-fwd.y, fwd.x)   # world right of travel (+X east, -Z north)
		rh_n += 1
		if (p2 - cpt).dot(rgt) > 0.3:
			rh_ok += 1
	_check(rh_n > 0 and rh_ok == rh_n, "right-hand lanes on two-way roads (%d/%d right of centreline)" % [rh_ok, rh_n])
	var ex_id: int = int(tm.call("add_exclusion", focus, 25.0))
	var lp2: Array = tm.call("get_lane_points_near", focus, 60.0)
	var inside: int = 0
	for d: Dictionary in lp2:
		if (d.pos as Vector3).distance_to(focus) < 25.0:
			inside += 1
	_check(inside == 0 and lp2.size() < lp.size(), "add_exclusion removes lane points inside (%d -> %d)" % [lp.size(), lp2.size()])
	# remove_exclusion(stable id) + cap
	var ex2: int = int(tm.call("add_exclusion", focus + Vector3(500, 0, 0), 10.0))
	var rm_ok: bool = bool(tm.call("remove_exclusion", ex_id))
	var lp3: Array = tm.call("get_lane_points_near", focus, 60.0)
	_check(rm_ok and ex2 != ex_id and lp3.size() == lp.size() and not bool(tm.call("remove_exclusion", ex_id)),
		"remove_exclusion(id) restores lane points, stable ids (%d -> %d, ids %d/%d)" % [lp2.size(), lp3.size(), ex_id, ex2])
	var last_id: int = -1
	for i: int in range(100):
		last_id = int(tm.call("add_exclusion", Vector3(5000 + i * 10, 0, 5000), 1.0))
	_check(int(tm.call("get_exclusion_count")) == 64 and not bool(tm.call("remove_exclusion", ex2)) and bool(tm.call("remove_exclusion", last_id)),
		"exclusions capped at 64, oldest dropped (count %d)" % int(tm.call("get_exclusion_count")))
	tm.call("clear_exclusions")
	# EventBus reconnect on remove/re-add
	var eb: Node = root.get_node_or_null("EventBus")
	if eb != null and eb.has_signal(&"sector_state_changed"):
		var cb := Callable(tm, &"_on_sector_state_changed")
		var c0: bool = eb.is_connected(&"sector_state_changed", cb)
		npcs.remove_child(tm)
		var c1: bool = eb.is_connected(&"sector_state_changed", cb)
		npcs.add_child(tm)
		var c2: bool = eb.is_connected(&"sector_state_changed", cb)
		_check(c0 and not c1 and c2, "EventBus reconnects after remove/re-add (before=%s removed=%s re-added=%s)" % [c0, c1, c2])
	else:
		print("INFO: EventBus.sector_state_changed missing; reconnect check skipped")

	tm.call("set_max_vehicles", 5)
	_check(int(tm.call("get_road_vehicle_count")) <= 5, "set_max_vehicles trims (%d)" % int(tm.call("get_road_vehicle_count")))
	tm.call("notify_sector_state", "S1", "locked")
	var sd: Script = load("res://gameplay/match/SectorDefs.gd") if ResourceLoader.exists("res://gameplay/match/SectorDefs.gd") else null
	if sd != null:
		var s1c: Vector2 = Vector2(104, -96)   # Mechanical Engineering, S1
		var sid: StringName = StringName(str(sd.call("sector_id_at", s1c)))
		var dens: float = float(tm.call("_density_at", s1c))
		var exp_locked: float = 0.9 if bool(tm.call("_is_safe", s1c)) else 0.4
		_check(sid != &"S1" or absf(dens - exp_locked) < 0.01, "sector density from SectorDefs + notify_sector_state (sector %s locked -> %.2f, expected %.2f)" % [sid, dens, exp_locked])
		var hub_d: float = float(tm.call("_density_at", Vector2(0, 10)))
		_check(hub_d >= 0.9, "HUB safe-zone density floor (%.2f)" % hub_d)
		_check(is_equal_approx(float(tm.call("_state_density", &"locked")), 0.4) and is_equal_approx(float(tm.call("_state_density", &"contested")), 0.65),
			"density policy locked 0.4 / contested 0.65")
		var sp: PackedVector2Array = tm.call("get_safe_points")
		_check(sp.size() > 1, "safe points include Rest Stop entrances (%d)" % sp.size())
		tm.call("notify_sector_state", "S1", "liberated")
		_check(float(tm.call("_density_at", s1c)) > 0.9, "liberated sector -> full density")
	else:
		print("INFO: SectorDefs.gd missing; sector density check skipped")
	var has_h: bool = false
	for m: Dictionary in _loader.get_script_method_list():
		if str(m.name) == "get_ground_height":
			has_h = true
	if has_h:
		var worst: float = 0.0
		for v: Dictionary in tm.call("get_traffic_snapshot"):
			var p: Vector3 = v.pos
			worst = maxf(worst, absf(p.y - float(_loader.call("get_ground_height", Vector2(p.x, p.z)))))
		_check(worst < 0.6, "vehicles follow DEM ground height (max |dy| %.2f m)" % worst)
	else:
		print("INFO: OsmCampusLoader.get_ground_height missing; flat y used")

	# ---------------- traffic signals ----------------
	_check_signals(world, npcs)

	# ---------------- CityBus API ----------------
	var bus_scene: PackedScene = load(BUS_PATH)
	_check(bus_scene != null, "CityBus.tscn loads")
	if bus_scene:
		var bus: Node3D = bus_scene.instantiate()
		world.add_child(bus)
		var missing: Array = []
		for n: String in ["DoorFront", "DoorRear", "CameraRide", "Seat_0"]:
			if not (bus.get_node_or_null(n) is Marker3D):
				missing.append(n)
		var seats: int = 0
		while bus.get_node_or_null("Seat_%d" % seats) is Marker3D:
			seats += 1
		_check(missing.is_empty() and seats >= 30, "CityBus sockets exist (missing %s, %d seats)" % [missing, seats])
		for m: String in ["set_doors_open", "set_destination_sign", "set_wheel_speed", "set_hazards"]:
			_check(bus.has_method(m), "CityBus has " + m)
		bus.call("set_doors_open", true)
		for i: int in range(90):
			bus.call("_process", 1.0 / 30.0)
		_check(float(bus.call("get_doors_open_amount")) >= 0.99, "doors open animation completes (%.2f)" % float(bus.call("get_doors_open_amount")))
		bus.call("set_doors_open", false)
		for i: int in range(90):
			bus.call("_process", 1.0 / 30.0)
		_check(float(bus.call("get_doors_open_amount")) <= 0.01, "doors close")
		bus.call("set_destination_sign", "42 UNIVERSITY")
		var sign: Label3D = bus.find_child("SignFront", true, false) as Label3D
		_check(sign != null and sign.text.contains("42 UNIVERSITY"), "destination sign updates (%s)" % (sign.text if sign else "<none>"))
		bus.call("set_wheel_speed", 8.0)
		bus.call("set_hazards", true)
		for i: int in range(10):
			bus.call("_process", 1.0 / 30.0)
		var df: Marker3D = bus.get_node("DoorFront")
		_check(df.position.x > 1.0, "DoorFront socket is curbside +X (%s)" % df.position)

	# ---------------- cinematic pause API (CutsceneDirector) ----------------
	if tm != null and is_instance_valid(tm) and tm.has_method("set_cinematic_pause"):
		tm.call("set_max_vehicles", 30)
		tm.call("step_simulation", 8.0)
		var pre: int = int(tm.call("get_road_vehicle_count"))
		tm.call("set_cinematic_pause", true, focus, 60.0)
		tm.call("step_simulation", 6.0)
		var inside_c: int = 0
		for v: Dictionary in tm.call("get_traffic_snapshot"):
			if (v.pos as Vector3).distance_to(Vector3(focus.x, (v.pos as Vector3).y, focus.z)) < 60.0:
				inside_c += 1
		var during: int = int(tm.call("get_road_vehicle_count"))
		_check(inside_c == 0, "cinematic pause clears %d m around the stage (inside=%d, road vehicles %d -> %d)" % [60, inside_c, pre, during])
		tm.call("set_cinematic_pause", false)
		tm.call("step_simulation", 8.0)
		_check(not bool(tm.call("is_cinematic_paused")) and int(tm.call("get_road_vehicle_count")) > 0,
			"traffic restored after cinematic (%d road vehicles)" % int(tm.call("get_road_vehicle_count")))
		tm.call("set_cinematic_pause", true)
		_check(not tm.visible, "full cinematic pause hides traffic")
		tm.call("set_cinematic_pause", false)
		_check(tm.visible, "full cinematic pause restored")
	if tm != null and is_instance_valid(tm):
		var st_end: Dictionary = tm.call("get_stats")
		print("INFO: final stats ", st_end)
		_check(not _saw_reverse or int(st_end.get("reversals", 0)) > 0, "reversals counter counts observed reversals (saw=%s, count=%d)" % [_saw_reverse, int(st_end.get("reversals", 0))])
	print("RESULT: %s (%d failures) in %d ms" % ["PASS" if _fails == 0 else "FAIL", _fails, Time.get_ticks_msec() - t0])
	quit(0 if _fails == 0 else 1)


func _names_have(names: Variant, toks: Array) -> bool:
	for nm: Variant in names:
		var low: String = String(nm).to_lower()
		for t: Variant in toks:
			if low.contains(String(t)):
				return true
	return false


## Signals: count + named intersections, no stop-line crossing on red, queues form, no overlaps, crossing API.
func _check_signals(world: Node3D, npcs: Node3D) -> void:
	var tm2: Node3D = (load(TM_PATH) as Script).new()
	tm2.name = "TrafficManagerSignals"
	npcs.add_child(tm2)
	var sig_focus := [Vector3(314.6, 0.0, 366.6)]
	tm2.call("setup", world, {"seed": 77, "max_vehicles": 40, "max_bots": 0, "visuals": false, "signal_t0": 0.0,
		"focus_provider": func() -> Vector3: return sig_focus[0]})
	if not tm2.has_method("get_signals"):
		_check(false, "TrafficManager.get_signals exists")
		return
	var sigs: Array = tm2.call("get_signals")
	var n_osm: int = 0
	for s: Dictionary in sigs:
		if str(s.source) == "osm":
			n_osm += 1
	_check(sigs.size() > 0 and int(tm2.call("get_signal_count")) == sigs.size(),
		"signalized junctions built (%d: %d from OSM traffic_signals, %d named)" % [sigs.size(), n_osm, sigs.size() - n_osm])
	var pairs: Array = [
		["State/Mitch Daniels", ["state street"], ["mitch daniels"]],
		["Northwestern/State", ["northwestern"], ["state street"]],
		["Northwestern/Stadium", ["northwestern"], ["stadium"]],
		["Grant/State", ["grant"], ["state street"]],
		["Grant/Stadium", ["grant"], ["stadium"]],
		["University/State(Mitch Daniels)", ["university street"], ["state street", "mitch daniels"]],
		["University/Stadium", ["university street"], ["stadium"]],
	]
	var missing: Array = []
	var found: Array = []
	var target: Dictionary = {}
	for pr: Array in pairs:
		var hit: Dictionary = {}
		for s: Dictionary in sigs:
			if _names_have(s.names, pr[1]) and _names_have(s.names, pr[2]):
				hit = s
				break
		if hit.is_empty():
			missing.append(pr[0])
		else:
			found.append("%s@(%.0f,%.0f)[%s]" % [pr[0], (hit.pos as Vector3).x, (hit.pos as Vector3).z, hit.source])
			if str(pr[0]) == "Grant/State":
				target = hit
	print("INFO: named signals ", found)
	_check(missing.is_empty(), "signals at the named intersections (%d/%d, missing %s)" % [found.size(), pairs.size(), missing])
	if target.is_empty() and not sigs.is_empty():
		target = sigs[0]
	if target.is_empty():
		return
	sig_focus[0] = target.pos
	var tp := Vector2((target.pos as Vector3).x, (target.pos as Vector3).z)
	var near_sigs: Array = []
	for s: Dictionary in sigs:
		var p2 := Vector2((s.pos as Vector3).x, (s.pos as Vector3).z)
		if p2.distance_to(tp) < 450.0:
			near_sigs.append([int(s.cluster), p2, float(s.radius), s.axis as Vector2])
	print("INFO: signal sim around %s (%s), %d signals within 450 m" % [tp, target.names, near_sigs.size()])
	var timing: Dictionary = tm2.call("get_signal_timing")
	var red_start: float = float(timing.green) + float(timing.amber)
	var inside: Dictionary = {}
	var entries: int = 0
	var amber_entries: int = 0
	var late_red: int = 0
	var red_viol: int = 0
	var viol_desc: String = ""
	var max_queue: int = 0
	var queue_desc: String = ""
	var overlaps: int = 0
	var ov_desc: String = ""
	var stopped_on_red: int = 0
	for step: int in range(900):     # 90 s, sampled every 0.1 s
		tm2.call("step_simulation", 0.1)
		var snap: Array = tm2.call("get_traffic_snapshot")
		var qc: Dictionary = {}
		var road_snap: Array = []
		for v: Dictionary in snap:
			if StringName(v.kind) == &"delivery_bot":
				continue
			road_snap.append(v)
			var p2 := Vector2((v.pos as Vector3).x, (v.pos as Vector3).z)
			var d2 := Vector2((v.dir as Vector3).x, (v.dir as Vector3).z).normalized()
			var cur: int = -1
			var cur_axis := Vector2.RIGHT
			for ns: Array in near_sigs:
				if p2.distance_to(ns[1]) < float(ns[2]) - 0.5:
					cur = int(ns[0])
					cur_axis = ns[3]
					break
			var prev: int = int(inside.get(v.id, -2))
			if prev == -1 and cur >= 0:
				entries += 1
				var ph: int = 0 if absf(d2.dot(cur_axis)) >= 0.7071 else 1
				var info: Dictionary = tm2.call("get_signal_phase", cur, ph)
				var st: String = str(info.state)
				if st == "amber":
					amber_entries += 1
				elif st == "red":
					if float(info.t) - red_start > 1.6:
						red_viol += 1
						if viol_desc == "":
							viol_desc = "%s#%d into junction %d at t=%.1f (red for %.1f s, v=%.1f, committed=%s)" % [v.kind, v.id, cur, step * 0.1,
								float(info.t) - red_start, float(v.speed), v.get("signal_committed", -1)]
					else:
						late_red += 1
			inside[v.id] = cur
			if float(v.speed) < 0.3 and cur < 0:
				for ns: Array in near_sigs:
					var to_c: Vector2 = (ns[1] as Vector2) - p2
					var dist: float = to_c.length()
					if dist < 60.0 and dist > float(ns[2]) and d2.dot(to_c / dist) > 0.8:
						var ph2: int = 0 if absf(d2.dot(ns[3] as Vector2)) >= 0.7071 else 1
						if str((tm2.call("get_signal_phase", int(ns[0]), ph2) as Dictionary).state) != "green":
							var key: String = "%d:%d" % [int(ns[0]), ph2]
							qc[key] = int(qc.get(key, 0)) + 1
							stopped_on_red += 1
						break
		for k: String in qc.keys():
			if int(qc[k]) > max_queue:
				max_queue = int(qc[k])
				queue_desc = "junction:phase %s at t=%.1f" % [k, step * 0.1]
		if step % 5 == 4:
			for i: int in range(road_snap.size()):
				for j: int in range(i + 1, road_snap.size()):
					if _obb_overlap(road_snap[i], road_snap[j], 0.85):
						overlaps += 1
						if ov_desc == "":
							ov_desc = "%s#%d vs %s#%d at %s t=%.1f" % [road_snap[i].kind, road_snap[i].id, road_snap[j].kind, road_snap[j].id, road_snap[i].pos, step * 0.1]
	var st2: Dictionary = tm2.call("get_stats")
	print("INFO: signal sim: %d junction entries (%d on amber, %d in first 1.6 s of red), red_runs stat %d, stopped-at-red samples %d, stats %s" % [
		entries, amber_entries, late_red, int(st2.get("red_runs", -1)), stopped_on_red, st2])
	_check(entries >= 10, "cars pass signalized junctions (%d entries in 90 s)" % entries)
	_check(red_viol == 0, "no car crosses the stop line on red (%d violations) %s" % [red_viol, viol_desc])
	_check(max_queue >= 2, "queues form at red lights (max %d stopped cars on one red approach, %s)" % [max_queue, queue_desc])
	_check(overlaps == 0, "no overlaps around signals (85%% footprint): %d %s" % [overlaps, ov_desc])
	# crowd hook: walking along the green axis is allowed early in the green, across it never
	var tc: int = int(target.cluster)
	var ax: Vector2 = target.axis
	var cross_ok: bool = true
	var cross_desc: Array = []
	for k: int in range(7):
		tm2.call("step_simulation", 7.0)
		var p0: Dictionary = tm2.call("get_signal_phase", tc, 0)
		var p1: Dictionary = tm2.call("get_signal_phase", tc, 1)
		var a_along: bool = bool(tm2.call("is_crossing_allowed", tc, ax))
		var a_across: bool = bool(tm2.call("is_crossing_allowed", tc, Vector2(-ax.y, ax.x)))
		var exp_along: bool = float(p0.t) < float(timing.green) - 6.0
		var exp_across: bool = float(p1.t) < float(timing.green) - 6.0
		cross_desc.append("%s/%s" % [a_along, a_across])
		if a_along != exp_along or a_across != exp_across or (a_along and a_across):
			cross_ok = false
	_check(cross_ok, "is_crossing_allowed follows the phases %s" % [cross_desc])
	_check(bool(tm2.call("is_crossing_allowed", -12345, Vector2.ZERO)), "unsignalized junction -> crossing allowed")
	npcs.remove_child(tm2)
	tm2.queue_free()


func _obb_overlap(a: Dictionary, b: Dictionary, shrink: float) -> bool:
	var pa := Vector2((a.pos as Vector3).x, (a.pos as Vector3).z)
	var pb := Vector2((b.pos as Vector3).x, (b.pos as Vector3).z)
	var ra: float = 0.5 * Vector2(float(a.length), float(a.width)).length()
	var rb: float = 0.5 * Vector2(float(b.length), float(b.width)).length()
	if pa.distance_to(pb) > ra + rb:
		return false
	var da := Vector2((a.dir as Vector3).x, (a.dir as Vector3).z).normalized()
	var db := Vector2((b.dir as Vector3).x, (b.dir as Vector3).z).normalized()
	var ha := Vector2(float(a.length), float(a.width)) * 0.5 * shrink
	var hb := Vector2(float(b.length), float(b.width)) * 0.5 * shrink
	var axes := [da, Vector2(-da.y, da.x), db, Vector2(-db.y, db.x)]
	var d: Vector2 = pb - pa
	for ax: Vector2 in axes:
		var pra: float = ha.x * absf(da.dot(ax)) + ha.y * absf(Vector2(-da.y, da.x).dot(ax))
		var prb: float = hb.x * absf(db.dot(ax)) + hb.y * absf(Vector2(-db.y, db.x).dot(ax))
		if absf(d.dot(ax)) > pra + prb:
			return false
	return true
