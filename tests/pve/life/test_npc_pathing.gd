extends SceneTree
## Headless life-team test: crowd walk graph + pedestrian sim (contract section 2).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/life/test_npc_pathing.gd
## Prints PASS:/FAIL: lines; exit code 0 when all pass.

const WalkGraphScript := preload("res://entities/npcs/crowd/WalkGraph.gd")
const CrowdScript := preload("res://world/PedestrianCrowdManager.gd")
const SectorFallbackScript := preload("res://entities/npcs/crowd/SectorFallback.gd")
const LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"

const FOCUS := Vector3(-30.0, 0.0, 60.0)   # between Bell Tower / Hovde / WALC (S2)

var _fails: int = 0
var _passes: int = 0
var _reactions: Dictionary = {}
var _barks: Array = []


func _initialize() -> void:
	call_deferred(&"_run")


func _count_unsafe(c: Node) -> int:
	var n: int = 0
	for e: Dictionary in c.call(&"get_agent_snapshot"):
		if not bool(c.call(&"_is_safe", e["pos"])):
			n += 1
	return n


## Same graph + sim checks on Map's baked graph, plus the real runtime path (WalkGraph.get_shared()).
func _map_graph_block(loader: Script) -> void:
	if not ResourceLoader.exists("res://world/osm/CampusPathGraph.gd"):
		print("INFO: [map] CampusPathGraph.gd missing; map-graph block skipped (OSM fallback in use)")
		return
	var gm: RefCounted = WalkGraphScript.new()
	var ok: bool = gm.call(&"build_from_map")
	var bms: int = int(gm.get(&"build_ms"))
	print("INFO: [map] source=%s build_ms=%d stats %s" % [gm.get(&"source"), bms, gm.get(&"stats")])
	_check(ok and String(gm.get(&"source")) == "campus_path_graph", "[map] walk graph builds from CampusPathGraph (%d ms)" % bms)
	if not ok:
		return
	var n: int = gm.call(&"node_count")
	var ne: int = gm.call(&"edge_count")
	var cs: PackedInt32Array = gm.get(&"comp_sizes")
	var lg: int = cs[0] if cs.size() > 0 else 0
	_check(n >= 2000 and ne >= int(n * 0.9), "[map] graph size: %d nodes, %d edges" % [n, ne])
	_check(float(lg) / maxf(1.0, n) >= 0.7, "[map] connectivity: largest component %d/%d (%.1f%%), %d components" % [lg, n, 100.0 * lg / maxf(1.0, n), cs.size()])
	var nodes: PackedVector3Array = gm.get(&"nodes")
	var adj: Array = gm.get(&"adj")
	var asym: int = 0
	var inside: int = 0
	for i: int in range(n):
		for j: int in (adj[i] as PackedInt32Array):
			if not (adj[j] as PackedInt32Array).has(i):
				asym += 1
		if bool(loader.call(&"is_point_inside_any_building", Vector2(nodes[i].x, nodes[i].z), 0.0)):
			inside += 1
	_check(asym == 0 and inside == 0, "[map] adjacency symmetric (asym=%d), nodes inside building footprints: %d" % [asym, inside])
	var acad: PackedStringArray = gm.call(&"get_poi_keys", &"academic")
	var res: PackedStringArray = gm.call(&"get_poi_keys", &"residence")
	var poi: Dictionary = gm.get(&"poi")
	_check(acad.size() >= 15 and res.size() >= 5, "[map] POIs: %d total, academic=%d, residence=%d" % [poi.size(), acad.size(), res.size()])
	var comp: PackedInt32Array = gm.get(&"comp")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var tried: int = 0
	var good: int = 0
	var att: int = 0
	var t_a: int = Time.get_ticks_usec()
	while tried < 14 and att < 300 and acad.size() > 0 and res.size() > 0:
		att += 1
		var ka: String = acad[rng.randi() % acad.size()]
		var kb: String = res[rng.randi() % res.size()]
		var a: int = gm.call(&"get_poi_node", ka)
		var b: int = gm.call(&"get_poi_node", kb)
		if a < 0 or b < 0 or a == b or comp[a] != comp[b]:
			continue
		tried += 1
		var path: PackedInt32Array = gm.call(&"find_path", a, b, 60000)
		var valid: bool = path.size() >= 2 and path[0] == a and path[path.size() - 1] == b
		if valid:
			for k: int in range(path.size() - 1):
				if not (adj[path[k]] as PackedInt32Array).has(path[k + 1]):
					valid = false
					break
		var plen: float = gm.call(&"path_length", path)
		var straight: float = Vector2(nodes[a].x - nodes[b].x, nodes[a].z - nodes[b].z).length()
		print("INFO: [map] A* %s (%s) -> %s (%s): %d nodes, %.0f m (straight %.0f m) %s" % [ka, poi[ka].get("name", ""), kb, poi[kb].get("name", ""), path.size(), plen, straight, "ok" if valid else "BAD"])
		if valid and plen >= straight - 1.0:
			good += 1
	_check(tried >= 10 and good == tried, "[map] A* academic<->residence: %d/%d valid adjacent paths (%.1f ms total)" % [good, tried, float(Time.get_ticks_usec() - t_a) / 1000.0])
	# Sim walking on the Map graph (same focus, everything liberated so the bubble is full).
	var holder := Node3D.new()
	holder.name = "MapWorld"
	root.add_child(holder)
	var cm: Node3D = CrowdScript.new()
	if OS.get_environment("LIFE_NO_LOD") == "1": cm.set(&"cpu_lod", false)
	cm.set(&"astar_async", false)   # behaviour sim: step_simulation outruns worker threads, so plan synchronously (deterministic per seed)
	holder.add_child(cm)
	cm.call(&"setup", holder, {"seed": 5, "max_agents": 150, "render": false, "graph": gm, "focus_provider": func() -> PackedVector3Array: return PackedVector3Array([FOCUS])})
	cm.call(&"set_focus_positions", PackedVector3Array([FOCUS]))
	for sid: String in ["S1", "S2", "S3", "S4", "S5", "S6", "S7"]:
		cm.call(&"notify_sector_state", StringName(sid), &"liberated")
	for s0: int in range(30):
		cm.call(&"step_simulation", 1.0 / 30.0)
	var start: Dictionary = {}
	for e: Dictionary in cm.call(&"get_agent_snapshot"):
		start[int(e["index"])] = e["pos"]
	var hits: int = 0
	var samples: int = 0
	var ymin: float = INF
	var ymax: float = -INF
	var t_s: int = Time.get_ticks_usec()
	for step: int in range(600):
		cm.call(&"step_simulation", 1.0 / 30.0)
		if step % 15 == 0:
			for e: Dictionary in cm.call(&"get_agent_snapshot"):
				var p: Vector3 = e["pos"]
				samples += 1
				ymin = minf(ymin, p.y)
				ymax = maxf(ymax, p.y)
				if bool(loader.call(&"is_point_inside_any_building", Vector2(p.x, p.z), 0.0)):
					hits += 1
					if hits <= 5:
						print("INFO: [map] agent %d inside footprint at %s state=%s" % [e["index"], p, e["state"]])
	var sms: float = float(Time.get_ticks_usec() - t_s) / 1000.0
	var moved: int = 0
	var tracked: int = 0
	for e: Dictionary in cm.call(&"get_agent_snapshot"):
		var idx: int = e["index"]
		if not start.has(idx):
			continue
		tracked += 1
		if Vector2((e["pos"] as Vector3).x - (start[idx] as Vector3).x, (e["pos"] as Vector3).z - (start[idx] as Vector3).z).length() > 3.0:
			moved += 1
	print("INFO: [map] sim %d agents, %.3f ms/step, height mode %d, feet y %.1f..%.1f, states %s" % [int(cm.call(&"get_agent_count")), sms / 600.0, int(cm.get(&"_height_mode")), ymin, ymax, cm.call(&"get_state_counts")])
	_check(tracked >= 20 and moved >= int(tracked * 0.5), "[map] agents advance along paths: %d/%d moved > 3 m in 20 s" % [moved, tracked])
	_check(hits == 0, "[map] no agent inside building footprints (%d hits / %d samples)" % [hits, samples])
	holder.queue_free()
	# The real runtime path: PedestrianCrowdManager.setup() -> WalkGraph.get_shared().
	WalkGraphScript.clear_shared()
	var t_sh: int = Time.get_ticks_msec()
	var shared: RefCounted = WalkGraphScript.get_shared()
	var sh_ms: int = Time.get_ticks_msec() - t_sh
	print("INFO: runtime WalkGraph.get_shared() source=%s nodes=%d build_ms=%d (wall %d ms)" % [shared.get(&"source"), int(shared.call(&"node_count")), int(shared.get(&"build_ms")), sh_ms])
	_check(String(shared.get(&"source")) == "campus_path_graph", "runtime get_shared() uses Map's CampusPathGraph (source=%s, %d ms)" % [shared.get(&"source"), int(shared.get(&"build_ms"))])
	WalkGraphScript.clear_shared()


func _check(ok: bool, label: String) -> void:
	if ok:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _run() -> void:
	var t0: int = Time.get_ticks_msec()
	var loader: Script = load(LOADER_PATH)
	# ---------------------------------------------------------------- graph
	var g: RefCounted = WalkGraphScript.new()
	var tb: int = Time.get_ticks_msec()
	var built: bool = g.call(&"build_from_osm")
	_check(built, "walk graph builds from real OSM data (%d ms)" % (Time.get_ticks_msec() - tb))
	var stats: Dictionary = g.get(&"stats")
	print("INFO: graph stats ", stats)
	var n_nodes: int = g.call(&"node_count")
	var n_edges: int = g.call(&"edge_count")
	_check(n_nodes >= 2000, "graph size: %d nodes >= 2000" % n_nodes)
	_check(n_edges >= n_nodes, "graph edges: %d >= nodes" % n_edges)
	var comp_sizes: PackedInt32Array = g.get(&"comp_sizes")
	var largest: int = comp_sizes[0] if comp_sizes.size() > 0 else 0
	var frac: float = float(largest) / maxf(1.0, float(n_nodes))
	_check(frac >= 0.7, "connectivity: largest component %d/%d (%.1f%%) >= 70%%, %d components" % [largest, n_nodes, frac * 100.0, comp_sizes.size()])
	# adjacency symmetric + edges not crossing buildings (sample)
	var nodes: PackedVector3Array = g.get(&"nodes")
	var adj: Array = g.get(&"adj")
	var asym: int = 0
	for i: int in range(n_nodes):
		for j: int in (adj[i] as PackedInt32Array):
			if not (adj[j] as PackedInt32Array).has(i):
				asym += 1
	_check(asym == 0, "adjacency symmetric (asym=%d)" % asym)
	var inside_nodes: int = 0
	for i: int in range(n_nodes):
		if bool(loader.call(&"is_point_inside_any_building", Vector2(nodes[i].x, nodes[i].z), 0.0)):
			inside_nodes += 1
	_check(inside_nodes <= int(n_nodes * 0.002), "graph nodes inside building footprints: %d (<= 0.2%%)" % inside_nodes)
	# ---------------------------------------------------------------- POIs + A*
	var acad: PackedStringArray = g.call(&"get_poi_keys", &"academic")
	var res: PackedStringArray = g.call(&"get_poi_keys", &"residence")
	print("INFO: POIs academic=%d residence=%d" % [acad.size(), res.size()])
	_check(acad.size() >= 15 and res.size() >= 5, "POIs: academic=%d >= 15, residence=%d >= 5" % [acad.size(), res.size()])
	var poi: Dictionary = g.get(&"poi")
	var comp: PackedInt32Array = g.get(&"comp")
	var pairs_ok: int = 0
	var pairs_tried: int = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var t_astar: int = Time.get_ticks_usec()
	var attempts: int = 0
	while pairs_tried < 14 and attempts < 200 and acad.size() > 0 and res.size() > 0:
		attempts += 1
		var ka: String = acad[rng.randi() % acad.size()]
		var kb: String = res[rng.randi() % res.size()]
		var a: int = g.call(&"get_poi_node", ka)
		var b: int = g.call(&"get_poi_node", kb)
		if a < 0 or b < 0 or comp[a] != comp[b] or a == b:
			continue
		pairs_tried += 1
		var path: PackedInt32Array = g.call(&"find_path", a, b, 60000)
		var valid: bool = path.size() >= 2 and path[0] == a and path[path.size() - 1] == b
		if valid:
			for k: int in range(path.size() - 1):
				if not (adj[path[k]] as PackedInt32Array).has(path[k + 1]):
					valid = false
					break
		var plen: float = g.call(&"path_length", path)
		var straight: float = Vector2(nodes[a].x - nodes[b].x, nodes[a].z - nodes[b].z).length()
		print("INFO: A* %s (%s) -> %s (%s): %d nodes, %.0f m (straight %.0f m) %s" % [
			ka, poi[ka].get("name", ""), kb, poi[kb].get("name", ""), path.size(), plen, straight, "ok" if valid else "BAD"])
		if valid and plen >= straight - 1.0:
			pairs_ok += 1
	var astar_ms: float = float(Time.get_ticks_usec() - t_astar) / 1000.0
	_check(pairs_tried >= 10 and pairs_ok == pairs_tried, "A* academic<->residence: %d/%d valid adjacent paths (%.1f ms total)" % [pairs_ok, pairs_tried, astar_ms])
	# ---------------------------------------------------------------- Map's CampusPathGraph (preferred source)
	_map_graph_block(loader)
	# ---------------------------------------------------------------- crowd sim
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"bark"):
		bus.connect(&"bark", func(speaker: Variant, line_id: Variant, text: Variant, pos: Variant) -> void:
			_barks.append({"speaker": speaker, "id": line_id, "text": text, "pos": pos}))
	var holder := Node3D.new()
	holder.name = "World"
	root.add_child(holder)
	var npcs := Node3D.new()
	npcs.name = "NPCs"
	holder.add_child(npcs)
	var crowd: Node3D = CrowdScript.new()
	if OS.get_environment("LIFE_NO_LOD") == "1": crowd.set(&"cpu_lod", false)
	crowd.name = "PedestrianCrowdManager"
	npcs.add_child(crowd)
	crowd.connect(&"civilian_reaction", func(kind: StringName, _p: Vector3) -> void:
		_reactions[kind] = int(_reactions.get(kind, 0)) + 1)
	var fp := func() -> PackedVector3Array: return PackedVector3Array([FOCUS])
	crowd.call(&"setup", holder, {"seed": 1, "max_agents": 150, "render": false, "graph": g, "focus_provider": fp})
	crowd.call(&"set_focus_positions", PackedVector3Array([FOCUS]))
	var count0: int = crowd.call(&"get_agent_count")
	var unsafe0: int = _count_unsafe(crowd)
	# Match reports every sector "locked" at start -> density 0.4 of budget, 0.9 inside the HUB safe zone.
	_check(count0 >= 20, "crowd spawned %d agents (budget 150 x locked-sector density)" % count0)
	var snap0: Array = crowd.call(&"get_agent_snapshot")
	var start_pos: Dictionary = {}
	for e: Dictionary in snap0:
		start_pos[int(e["index"])] = e["pos"]
	# Determinism: same seed -> same initial snapshot
	var crowd2: Node3D = CrowdScript.new()
	if OS.get_environment("LIFE_NO_LOD") == "1": crowd2.set(&"cpu_lod", false)
	crowd2.set(&"astar_async", false)   # behaviour sim: step_simulation outruns worker threads, so plan synchronously (deterministic per seed)
	npcs.add_child(crowd2)
	crowd2.call(&"setup", holder, {"seed": 1, "max_agents": 150, "render": false, "graph": g, "focus_provider": fp})
	crowd2.call(&"set_focus_positions", PackedVector3Array([FOCUS]))
	var snap2: Array = crowd2.call(&"get_agent_snapshot")
	var same: bool = snap2.size() == snap0.size()
	if same:
		for k: int in range(snap0.size()):
			if (snap0[k]["pos"] as Vector3).distance_to(snap2[k]["pos"]) > 0.001 or snap0[k]["seed"] != snap2[k]["seed"]:
				same = false
				break
	_check(same, "deterministic spawn per seed (%d agents identical)" % snap0.size())
	crowd2.queue_free()
	# ~20 s simulated
	var dt: float = 1.0 / 30.0
	var inside_hits: int = 0
	var inside_samples: int = 0
	var t_sim: int = Time.get_ticks_usec()
	var max_budget: int = 0
	for step: int in range(600):
		crowd.call(&"step_simulation", dt)
		max_budget = maxi(max_budget, int(crowd.get(&"_path_budget_used")))
		if step % 15 == 0:
			for e: Dictionary in crowd.call(&"get_agent_snapshot"):
				var p: Vector3 = e["pos"]
				inside_samples += 1
				if bool(loader.call(&"is_point_inside_any_building", Vector2(p.x, p.z), 0.0)):
					inside_hits += 1
					if inside_hits <= 5:
						print("INFO: agent %d inside footprint at %s state=%s snap=%s off=(%.2f, %.2f) seg=%d->%d" % [e["index"], p, e["state"], e, crowd.get(&"_off_x")[int(e["index"])], crowd.get(&"_off_z")[int(e["index"])], crowd.get(&"_seg_a")[int(e["index"])], crowd.get(&"_seg_b")[int(e["index"])]])
	var sim_ms: float = float(Time.get_ticks_usec() - t_sim) / 1000.0
	print("INFO: 600 steps x %d agents in %.0f ms (%.3f ms/step)" % [crowd.call(&"get_agent_count"), sim_ms, sim_ms / 600.0])
	var moved: int = 0
	var total_disp: float = 0.0
	var tracked: int = 0
	for e: Dictionary in crowd.call(&"get_agent_snapshot"):
		var idx: int = e["index"]
		if not start_pos.has(idx):
			continue
		tracked += 1
		var d: float = Vector2((e["pos"] as Vector3).x - (start_pos[idx] as Vector3).x, (e["pos"] as Vector3).z - (start_pos[idx] as Vector3).z).length()
		total_disp += d
		if d > 3.0:
			moved += 1
	var mean_disp: float = total_disp / maxf(1.0, float(tracked))
	print("INFO: states after 20 s ", crowd.call(&"get_state_counts"))
	_check(tracked > 0 and moved >= int(tracked * 0.5), "agents advance along paths: %d/%d moved > 3 m, mean %.1f m in 20 s" % [moved, tracked, mean_disp])
	_check(inside_hits == 0, "no agent inside building footprints (%d hits / %d samples)" % [inside_hits, inside_samples])
	# ---------------------------------------------------------------- flee from fake enemy
	var snap: Array = crowd.call(&"get_agent_snapshot")
	var target: Vector3 = FOCUS
	var best_n: int = -1
	for e: Dictionary in snap:  # pick the agent with most neighbours within 20 m
		var c: int = 0
		for f: Dictionary in snap:
			if (e["pos"] as Vector3).distance_to(f["pos"]) < 20.0:
				c += 1
		if c > best_n:
			best_n = c
			target = e["pos"]
	var enemy := Node3D.new()
	enemy.name = "FakeRobot"
	holder.add_child(enemy)
	# ~15 m away: inside THREAT_R (25 m) but outside the cornered radius (11 m), so walkers should run.
	enemy.global_position = target + Vector3(12.0, 0.0, 9.0)
	enemy.add_to_group(&"enemies")
	var before: Dictionary = _reactions.duplicate()
	for step: int in range(30):
		crowd.call(&"step_simulation", dt)
	var sc: Dictionary = crowd.call(&"get_state_counts")
	var fleeing: int = int(sc.get(&"flee", 0)) + int(sc.get(&"cower", 0))
	print("INFO: enemy at %s, neighbours %d, states %s reactions %s" % [enemy.global_position, best_n, sc, _reactions])
	_check(fleeing > 0 and int(_reactions.get(&"flee", 0)) > int(before.get(&"flee", 0)), "flee reaction fires near group 'enemies' node (%d fleeing/cowering)" % fleeing)
	var near_flee_away: int = 0
	var near_total: int = 0
	var snap_b: Array = crowd.call(&"get_agent_snapshot")
	for step: int in range(60):
		crowd.call(&"step_simulation", dt)
	var snap_c: Array = crowd.call(&"get_agent_snapshot")
	var by_idx: Dictionary = {}
	for e: Dictionary in snap_c:
		by_idx[int(e["index"])] = e
	for e: Dictionary in snap_b:
		if String(e["state"]) != "flee":
			continue
		var idx: int = e["index"]
		if not by_idx.has(idx):
			continue
		near_total += 1
		var d0: float = (e["pos"] as Vector3).distance_to(enemy.global_position)
		var d1: float = (by_idx[idx]["pos"] as Vector3).distance_to(enemy.global_position)
		if d1 > d0:
			near_flee_away += 1
	_check(near_total == 0 or near_flee_away >= int(ceil(near_total * 0.6)), "fleeing agents increase distance from threat (%d/%d)" % [near_flee_away, near_total])
	enemy.remove_from_group(&"enemies")
	_drop(enemy)
	for step: int in range(240):
		crowd.call(&"step_simulation", dt)
	# ---------------------------------------------------------------- cheer on liberation
	var sec_count: Dictionary = {}
	for e: Dictionary in crowd.call(&"get_agent_snapshot"):
		var s: StringName = e["sector"]
		if s != &"":
			sec_count[s] = int(sec_count.get(s, 0)) + 1
	var lib_sector: StringName = &"S2"
	var bestc: int = -1
	for s: StringName in sec_count:
		if sec_count[s] > bestc:
			bestc = sec_count[s]
			lib_sector = s
	print("INFO: agents per sector ", sec_count, " -> liberating ", lib_sector)
	var barks_before: int = int((crowd.call(&"get_bark_counts") as Dictionary).get(&"civ_cheer", 0))
	if bus != null and bus.has_signal(&"sector_state_changed"):
		bus.emit_signal(&"sector_state_changed", lib_sector, &"liberated", 1.0)
	else:
		crowd.call(&"notify_sector_state", lib_sector, &"liberated")
	crowd.call(&"step_simulation", dt)
	var sc2: Dictionary = crowd.call(&"get_state_counts")
	_check(int(sc2.get(&"cheer", 0)) > 0 and int(_reactions.get(&"cheer", 0)) > 0, "cheer on sector_state_changed(%s, liberated): %d cheering" % [lib_sector, int(sc2.get(&"cheer", 0))])
	for step: int in range(90):
		crowd.call(&"step_simulation", dt)
	var bc: Dictionary = crowd.call(&"get_bark_counts")
	var cheer_barks: int = int(bc.get(&"civ_cheer", 0)) - barks_before
	var civ_lines: Array = _barks.filter(func(b: Dictionary) -> bool: return StringName(str(b["speaker"])) == &"civilian")
	print("INFO: bark counts ", bc, " last ", crowd.call(&"get_last_bark"))
	for b: Dictionary in civ_lines.slice(0, 6):
		print("INFO: EventBus.bark civilian [%s] \"%s\"" % [b["id"], b["text"]])
	_check(cheer_barks >= 1, "civ_cheer bark emitted after liberation (%d)" % cheer_barks)
	_check(bus == null or civ_lines.size() >= 1, "barks reach EventBus.bark fallback (%d civilian lines)" % civ_lines.size())
	# density scales with sector state: liberated sector refills toward the full budget
	for step: int in range(300):
		crowd.call(&"step_simulation", dt)
	var count_lib: int = crowd.call(&"get_agent_count")
	var unsafe_lib: int = _count_unsafe(crowd)
	# FOCUS is ~60 m from the HUB, so most of this bubble is safe zone (density 0.9 whatever the state) and
	# the locked count is already high. Liberation must fill the bubble to the agent budget (150) and grow
	# the part outside safe zones; the outside share is capped by the budget, not by density.
	var full: bool = count_lib >= int(150 * 0.95)
	_check(count_lib > count0 and unsafe_lib > unsafe0 and (full or unsafe_lib >= int(ceil(unsafe0 * 1.5))), "density scales with sector state: total %d -> %d (budget 150), outside safe zones %d -> %d" % [count0, count_lib, unsafe0, unsafe_lib])
	# second threat probe in the (now busy, liberated) open: walkers should run away along the graph
	var snap_w: Array = crowd.call(&"get_agent_snapshot")
	var walker: Vector3 = FOCUS
	var wn: int = -1
	for e: Dictionary in snap_w:
		if String(e["state"]) != "walk":
			continue
		var c2: int = 0
		for f: Dictionary in snap_w:
			if (e["pos"] as Vector3).distance_to(f["pos"]) < 25.0:
				c2 += 1
		if c2 > wn:
			wn = c2
			walker = e["pos"]
	var enemy2 := Node3D.new()
	holder.add_child(enemy2)
	enemy2.global_position = walker + Vector3(-10.0, 0.0, 10.0)
	enemy2.add_to_group(&"enemies")
	for step: int in range(8):
		crowd.call(&"step_simulation", dt)
	var s_a: Array = crowd.call(&"get_agent_snapshot")
	for step: int in range(45):
		crowd.call(&"step_simulation", dt)
	var s_b: Dictionary = {}
	for e: Dictionary in crowd.call(&"get_agent_snapshot"):
		s_b[int(e["index"])] = e
	var away: int = 0
	var fl: int = 0
	for e: Dictionary in s_a:
		if String(e["state"]) != "flee" or not s_b.has(int(e["index"])):
			continue
		fl += 1
		if (s_b[int(e["index"])]["pos"] as Vector3).distance_to(enemy2.global_position) > (e["pos"] as Vector3).distance_to(enemy2.global_position) + 1.0:
			away += 1
		else:
			var ii: int = int(e["index"])
			var offx: Variant = crowd.get(&"_off_x")
			var offz: Variant = crowd.get(&"_off_z")
			print("INFO: flee probe agent %d not gaining: d %.1f -> %.1f, state now %s, offset (%.1f, %.1f)" % [ii,
				(e["pos"] as Vector3).distance_to(enemy2.global_position), (s_b[ii]["pos"] as Vector3).distance_to(enemy2.global_position),
				s_b[ii]["state"], offx[ii] if ii < offx.size() else 0.0, offz[ii] if ii < offz.size() else 0.0])
	print("INFO: probe 2 states ", crowd.call(&"get_state_counts"))
	_check(fl >= 3 and away >= int(ceil(fl * 0.7)), "open-area flee: %d fleeing, %d gained > 1 m distance in 1.5 s" % [fl, away])
	_drop(enemy2)
	# ---------------------------------------------------------------- reviewer fixes (M5 / L1 / L2)
	var async_on: bool = bool(crowd.get(&"astar_async"))
	_check((async_on and max_budget == 0) or (max_budget > 0 and max_budget <= 3000), "M5: A* %s, max %d main-thread expansions in one frame over 600 steps" % ["on WorkerThreadPool" if async_on else "sliced (shared budget <= 3000)", max_budget])
	# Threaded A* must give exactly the paths the graph's own search gives (timing-independent results).
	var tg: RefCounted = crowd.get(&"_graph")
	var pw: RefCounted = (load("res://entities/npcs/crowd/CrowdPathWorker.gd") as Script).new()
	var same_paths: int = 0
	var tried_paths: int = 0
	var trng := RandomNumberGenerator.new()
	trng.seed = 777
	var tnn: int = int(tg.call(&"node_count"))
	for k2: int in range(24):
		var a2: int = trng.randi() % tnn
		var b2: int = trng.randi() % tnn
		var ref: PackedInt32Array = tg.call(&"find_path", a2, b2, 6000)
		var tid2: int = WorkerThreadPool.add_task(Callable(pw, &"solve").bind(tg.get(&"nodes"), tg.get(&"adj"), tg.get(&"comp"), a2, b2, 6000))
		WorkerThreadPool.wait_for_task_completion(tid2)
		var got: PackedInt32Array = pw.get(&"path") if int(pw.get(&"status")) == 2 else PackedInt32Array()
		tried_paths += 1
		if got == ref:
			same_paths += 1
	_check(same_paths == tried_paths, "worker-thread A* matches WalkGraph.find_path on %d/%d random pairs" % [same_paths, tried_paths])
	for k: int in range(40):
		crowd.call(&"trigger_panic", FOCUS + Vector3(float(k) * 3.0, 0.0, 0.0), 20.0)
	var npp: int = (crowd.get(&"_panic_pts") as Array).size()
	_check(npp <= 24, "L2: trigger_panic x40 keeps the panic list capped (%d <= 24)" % npp)
	crowd.call(&"calm_crowds")
	npcs.remove_child(crowd)
	var off: bool = not bool(crowd.get(&"_bus_connected"))
	npcs.add_child(crowd)
	var on: bool = bool(crowd.get(&"_bus_connected"))
	var relay: String = "n/a"
	if bus != null and bus.has_signal(&"sector_state_changed"):
		bus.emit_signal(&"sector_state_changed", &"S7", &"contested", 0.5)
		relay = str(crowd.call(&"get_sector_state", &"S7"))
	_check(off and on and (relay == "n/a" or relay == "contested"), "L1: EventBus disconnect on exit=%s, reconnect on re-enter=%s, relayed S7 state=%s" % [off, on, relay])
	# ---------------------------------------------------------------- safe zones + locked behaviour
	var crowd3: Node3D = CrowdScript.new()
	if OS.get_environment("LIFE_NO_LOD") == "1": crowd3.set(&"cpu_lod", false)
	crowd3.set(&"astar_async", false)   # behaviour sim: step_simulation outruns worker threads, so plan synchronously (deterministic per seed)
	crowd3.name = "SafeZoneCrowd"
	npcs.add_child(crowd3)
	crowd3.call(&"setup", holder, {"seed": 3, "max_agents": 150, "render": false, "graph": g, "focus_provider": fp})
	for sid: String in ["S1", "S2", "S3", "S4", "S5", "S6", "S7"]:
		crowd3.call(&"notify_sector_state", StringName(sid), &"locked")
	var safe_pts: PackedVector3Array = crowd3.call(&"get_safe_points")
	print("INFO: safe points (HUB + rest stops): %d %s" % [safe_pts.size(), safe_pts])
	var probe_pts: Array[Vector3] = [Vector3(0, 0, 10)]
	if safe_pts.size() > 1:
		probe_pts.append(safe_pts[1])
	for sp: Vector3 in probe_pts:
		crowd3.call(&"set_focus_positions", PackedVector3Array([sp]))
		for step: int in range(240):
			crowd3.call(&"step_simulation", dt)
		var near_n: int = 0
		for e: Dictionary in crowd3.call(&"get_agent_snapshot"):
			var p3: Vector3 = e["pos"]
			if Vector2(p3.x - sp.x, p3.z - sp.z).length() < 120.0:
				near_n += 1
		_check(near_n >= 25, "safe zone at %s (all sectors locked): %d agents within 120 m (>= 25)" % [sp, near_n])
	# Locked area away from every safe point: thinner, and students hide/cower near doors or hurry.
	# Pick the point inside a locked sector that is farthest from every safe point (and on the walk graph).
	var far_pt := Vector3.INF
	var far_d: float = 0.0
	for gx: int in range(-12, 6):
		for gz: int in range(-7, 8):
			var cand := Vector3(gx * 100.0, 0.0, gz * 100.0)
			var sidx: int = int(crowd3.call(&"_sector_index_at", cand))
			if StringName(crowd3.call(&"_sector_state_by_index", sidx)) != &"locked":
				continue
			var dmin: float = INF
			for sp2: Vector3 in safe_pts:
				dmin = minf(dmin, Vector2(cand.x - sp2.x, cand.z - sp2.z).length())
			if dmin > far_d and int(g.call(&"nearest_node", cand, 25.0)) >= 0:
				far_d = dmin
				far_pt = cand
	if far_pt != Vector3.INF:
		crowd3.call(&"set_focus_positions", PackedVector3Array([far_pt]))
		# Room to grow: with 23 safe points the 150 budget saturates on liberation, which hides the density ratio.
		crowd3.call(&"set_max_agents", 300)
		for step: int in range(1800):
			crowd3.call(&"step_simulation", dt)
		var lst: Dictionary = {}
		var lcount: int = 0
		var fast: int = 0
		for e: Dictionary in crowd3.call(&"get_agent_snapshot"):
			if StringName(e["sector"]) == &"" or bool(crowd3.call(&"_is_safe", e["pos"])):
				continue
			lcount += 1
			lst[e["state"]] = int(lst.get(e["state"], 0)) + 1
		var hiding: int = int(lst.get(&"cower", 0)) + int(lst.get(&"idle", 0))
		print("INFO: locked area %s (%.0f m from nearest safe point): %d agents total, %d in locked sectors outside safe zones, states %s" % [far_pt, far_d, int(crowd3.call(&"get_agent_count")), lcount, lst])
		_check(lcount >= 15 and hiding >= int(ceil(lcount * 0.2)), "locked sector reads occupied: %d agents outside safe zones, %d (%.0f%%) huddled/cowering at doors, rest hurrying door to door" % [lcount, hiding, 100.0 * hiding / maxf(1.0, lcount)])
		# Clean density comparison away from safe zones: liberate every sector and count again.
		for sid2: String in ["S1", "S2", "S3", "S4", "S5", "S6", "S7"]:
			crowd3.call(&"notify_sector_state", StringName(sid2), &"liberated")
		for step: int in range(900):
			crowd3.call(&"step_simulation", dt)
		var lcount2: int = 0
		for e: Dictionary in crowd3.call(&"get_agent_snapshot"):
			if StringName(e["sector"]) != &"" and not bool(crowd3.call(&"_is_safe", e["pos"])):
				lcount2 += 1
		_check(lcount2 >= int(ceil(lcount * 1.6)), "density away from safe zones: locked %d -> liberated %d agents (expected ~0.4 -> 1.0)" % [lcount, lcount2])
	else:
		print("INFO: no locked probe point found; skipped locked-behaviour check")
	crowd3.queue_free()
	# ---------------------------------------------------------------- cinematic pause (intro cutscene)
	crowd.call(&"set_max_agents", 150)
	for step: int in range(120):
		crowd.call(&"step_simulation", dt)
	var cine_r: float = 60.0
	var in_zone0: int = _count_within(crowd, FOCUS, cine_r)
	var bark_tot0: int = _bark_total(crowd)
	crowd.call(&"set_cinematic_pause", true, FOCUS, cine_r)
	for step: int in range(90):
		crowd.call(&"step_simulation", dt)
	var in_zone1: int = _count_within(crowd, FOCUS, cine_r)
	var snap_o: Array = crowd.call(&"get_agent_snapshot")
	for step: int in range(60):
		crowd.call(&"step_simulation", dt)
	var by_o: Dictionary = {}
	for e: Dictionary in crowd.call(&"get_agent_snapshot"):
		by_o[int(e["index"])] = e
	var moved_o: int = 0
	var in_zone_max: int = 0
	for e: Dictionary in snap_o:
		var i2: int = int(e["index"])
		if by_o.has(i2) and (by_o[i2]["pos"] as Vector3).distance_to(e["pos"]) > 1.0:
			moved_o += 1
	in_zone_max = maxi(in_zone1, _count_within(crowd, FOCUS, cine_r))
	_check(bool(crowd.call(&"is_cinematic_paused")) and in_zone0 > 0 and in_zone_max == 0 and snap_o.size() > 0 and moved_o > 0, "cinematic pause (finite centre, r=60): in-zone %d -> %d, %d agents outside still active, %d moved in 2 s" % [in_zone0, in_zone_max, snap_o.size(), moved_o])
	# reactions + barks are muted while paused, even with a robot right next to a crowd
	var cine_target: Vector3 = (snap_o[0]["pos"] as Vector3) if snap_o.size() > 0 else FOCUS + Vector3(100, 0, 0)
	var enemy3 := Node3D.new()
	holder.add_child(enemy3)
	enemy3.global_position = cine_target + Vector3(8.0, 0.0, 6.0)
	enemy3.add_to_group(&"enemies")
	var react0: Dictionary = _reactions.duplicate()
	crowd.call(&"notify_sector_state", lib_sector, &"contested")
	crowd.call(&"notify_sector_state", lib_sector, &"liberated")
	for step: int in range(45):
		crowd.call(&"step_simulation", dt)
	var react_d: int = _reaction_delta(react0)
	var bark_d: int = _bark_total(crowd) - bark_tot0
	_check(react_d == 0 and bark_d == 0, "cinematic pause mutes reactions/barks (enemy nearby + liberation): +%d reactions, +%d barks" % [react_d, bark_d])
	enemy3.remove_from_group(&"enemies")
	_drop(enemy3)
	# INF centre: freeze everything and hide
	crowd.call(&"set_cinematic_pause", true)
	var snap_f0: Array = crowd.call(&"get_agent_snapshot")
	for step: int in range(60):
		crowd.call(&"step_simulation", dt)
	var snap_f1: Array = crowd.call(&"get_agent_snapshot")
	var frz_same: bool = snap_f0.size() == snap_f1.size()
	if frz_same:
		for k2: int in range(snap_f0.size()):
			if (snap_f0[k2]["pos"] as Vector3).distance_to(snap_f1[k2]["pos"]) > 0.001:
				frz_same = false
				break
	_check(frz_same and not crowd.visible and bool(crowd.call(&"is_cinematic_paused")), "cinematic pause (INF): frozen %d agents unchanged over 2 s=%s, hidden=%s" % [snap_f1.size(), frz_same, not crowd.visible])
	# off: resume, visible, the zone refills
	crowd.call(&"set_cinematic_pause", false)
	for step: int in range(300):
		crowd.call(&"step_simulation", dt)
	var in_zone2: int = _count_within(crowd, FOCUS, cine_r)
	_check(crowd.visible and not bool(crowd.call(&"is_cinematic_paused")) and in_zone2 > 0, "cinematic pause off: visible=%s, zone refilled to %d agents" % [crowd.visible, in_zone2])
	# safety net: group 'cinematic_playing' non-empty mutes reactions without the API
	var cine_node := Node.new()
	cine_node.name = "FakeCutscene"
	root.add_child(cine_node)
	cine_node.add_to_group(&"cinematic_playing")
	for step: int in range(20):
		crowd.call(&"step_simulation", dt)
	var react1: Dictionary = _reactions.duplicate()
	var bark_tot1: int = _bark_total(crowd)
	crowd.call(&"notify_sector_state", lib_sector, &"contested")
	crowd.call(&"notify_sector_state", lib_sector, &"liberated")
	for step: int in range(30):
		crowd.call(&"step_simulation", dt)
	var react_g: int = _reaction_delta(react1)
	var bark_g: int = _bark_total(crowd) - bark_tot1
	var paused_g: bool = bool(crowd.call(&"is_cinematic_paused"))
	cine_node.remove_from_group(&"cinematic_playing")
	_drop(cine_node)
	for step: int in range(20):
		crowd.call(&"step_simulation", dt)
	var react2: Dictionary = _reactions.duplicate()
	crowd.call(&"notify_sector_state", lib_sector, &"contested")
	crowd.call(&"notify_sector_state", lib_sector, &"liberated")
	for step: int in range(5):
		crowd.call(&"step_simulation", dt)
	var react_after: int = int(_reactions.get(&"cheer", 0)) - int(react2.get(&"cheer", 0))
	_check(react_g == 0 and bark_g == 0 and react_after > 0, "group 'cinematic_playing' safety net: +%d reactions/+%d barks while present (API paused=%s), +%d cheer reactions after removal" % [react_g, bark_g, paused_g, react_after])
	# ---------------------------------------------------------------- social life (groups, chat, benches, lawns)
	_social_block(holder, npcs, g, loader, dt)
	# ---------------------------------------------------------------- budget API
	crowd.call(&"set_max_agents", 40)
	crowd.call(&"step_simulation", dt)
	_check(int(crowd.call(&"get_agent_count")) <= 40, "set_max_agents(40) -> %d active" % int(crowd.call(&"get_agent_count")))
	print("INFO: total test time %d ms" % (Time.get_ticks_msec() - t0))
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	holder.queue_free()
	quit(1 if _fails > 0 else 0)


## Groups walk together and chat in circles; students sit on benches / lawns, stand up to flee and cheer.
func _social_block(holder: Node3D, npcs: Node3D, g: RefCounted, loader: Script, dt: float) -> void:
	var mall := Vector3(-21.0, 0.0, 248.0)   # Memorial Mall
	var c4: Node3D = CrowdScript.new()
	if OS.get_environment("LIFE_NO_LOD") == "1": c4.set(&"cpu_lod", false)
	c4.set(&"astar_async", false)   # behaviour sim: step_simulation outruns worker threads, so plan synchronously (deterministic per seed)
	c4.name = "SocialCrowd"
	npcs.add_child(c4)
	c4.call(&"setup", holder, {"seed": 4, "max_agents": 200, "render": false, "graph": g, "focus_provider": func() -> PackedVector3Array: return PackedVector3Array([mall])})
	c4.call(&"set_focus_positions", PackedVector3Array([mall]))
	for sid: String in ["S1", "S2", "S3", "S4", "S5", "S6", "S7"]:
		c4.call(&"notify_sector_state", StringName(sid), &"liberated")
	var st0: Dictionary = c4.call(&"get_social_stats")
	print("INFO: social spots at start: %s" % st0)
	_check(int(st0["seats"]) > 0 and int(st0["lawns"]) >= 50, "social spots indexed: %d seats (%d bench, %d synthetic), %d lawn polygons" % [int(st0["seats"]), int(st0["bench_seats"]), int(st0["synthetic_seats"]), int(st0["lawns"])])
	var spots: Variant = c4.call(&"get_social_spots")
	var max_groups: int = 0
	var max_chat: int = 0
	var coh_n: int = 0
	var coh_bad: int = 0
	var coh_max: float = 0.0
	var sit_ok: int = 0
	var sit_bad: int = 0
	var lawn_ok: int = 0
	var lawn_bad: int = 0
	var hits: int = 0
	var samples: int = 0
	var seen_sit: Dictionary = {}
	var seen_lawn: Dictionary = {}
	var seen_lie: Dictionary = {}
	var t_s: int = Time.get_ticks_usec()
	for step: int in range(1500):
		c4.call(&"step_simulation", dt)
		if step % 10 != 0:
			continue
		var snap: Array = c4.call(&"get_agent_snapshot")
		var by: Dictionary = {}
		for e: Dictionary in snap:
			by[int(e["index"])] = e
		var groups: int = 0
		var chat: int = 0
		for e: Dictionary in snap:
			var idx: int = int(e["index"])
			var lead: int = int(e["lead"])
			var p: Vector3 = e["pos"]
			var xz := Vector2(p.x, p.z)
			var st: StringName = e["state"]
			if lead == idx:
				groups += 1
			if st == &"chat" and bool(e["settled"]):
				chat += 1
			if lead >= 0 and lead != idx and st == &"walk" and by.has(lead) and by[lead]["state"] == &"walk":
				var lp: Vector3 = by[lead]["pos"]
				var d: float = Vector2(lp.x - p.x, lp.z - p.z).length()
				coh_n += 1
				coh_max = maxf(coh_max, d)
				if d > 3.0:
					coh_bad += 1
			if st == &"sit" and bool(e["settled"]):
				var s: int = int(e["seat"])
				var sp: Vector3 = spots.seat_pos[s] if s >= 0 else Vector3.INF
				if s >= 0 and p.distance_to(sp) <= 0.05 and absf(angle_difference(float(e["yaw"]), spots.seat_yaw[s])) < 0.05 and spots.seat_occ[s] == idx:
					sit_ok += 1
				else:
					sit_bad += 1
				seen_sit[idx] = true
			if st == &"lawn" and bool(e["settled"]):
				if int(spots.lawn_at(xz)) >= 0 and not bool(loader.call(&"is_point_inside_any_building", xz, 0.5)):
					lawn_ok += 1
				else:
					lawn_bad += 1
				seen_lawn[idx] = true
				if e["pose"] == &"lie_lawn":
					seen_lie[idx] = true
			samples += 1
			if bool(loader.call(&"is_point_inside_any_building", xz, 0.0)):
				hits += 1
				if hits <= 5:
					print("INFO: [social] agent %d inside footprint at %s state=%s" % [idx, p, st])
		max_groups = maxi(max_groups, groups)
		max_chat = maxi(max_chat, chat)
	var sms: float = float(Time.get_ticks_usec() - t_s) / 1000.0
	print("INFO: [social] 1500 steps %.3f ms/step, stats %s, states %s" % [sms / 1500.0, c4.call(&"get_social_stats"), c4.call(&"get_state_counts")])
	_check(max_groups >= 3 and coh_n >= 50 and coh_bad == 0, "groups walk together: up to %d groups, follower-leader distance max %.2f m over %d samples (%d > 3 m)" % [max_groups, coh_max, coh_n, coh_bad])
	_check(max_chat >= 2, "chat circles: up to %d students standing in circles" % max_chat)
	_check(seen_sit.size() >= 3 and sit_bad == 0, "seat sitters: %d students sat down, %d/%d samples exactly on the seat (pos <= 5 cm, yaw <= 0.05 rad)" % [seen_sit.size(), sit_ok, sit_ok + sit_bad])
	_check(seen_lawn.size() >= 3 and lawn_bad == 0, "lawn sitters: %d students on lawns (%d lying), %d/%d samples inside a lawn polygon and clear of buildings" % [seen_lawn.size(), seen_lie.size(), lawn_ok, lawn_ok + lawn_bad])
	_check(hits == 0, "[social] no agent inside building footprints (%d hits / %d samples)" % [hits, samples])
	# ---- a real bench prop (group "benches") is picked up and sat on facing its front
	var nodes: PackedVector3Array = g.get(&"nodes")
	var bn: int = int(g.call(&"nearest_node", mall + Vector3(30.0, 0.0, -20.0), 60.0))
	var bench := Node3D.new()
	bench.name = "TestBench"
	holder.add_child(bench)
	var bpos: Vector3 = nodes[bn] + Vector3(2.2, 0.0, 0.0)
	bpos.y = float(loader.call(&"get_ground_height", Vector2(bpos.x, bpos.z)))
	bench.global_transform = Transform3D(Basis(Vector3.UP, 0.7), bpos)
	bench.add_to_group(&"benches")
	var added: int = int(c4.call(&"rescan_benches"))
	var seat: int = int(spots.find_free_seat(bpos, 1.0, false))
	var expect_yaw: float = 0.7 - PI   # rig faces -Z; bench front is its +Z
	var agent: int = -1
	var best: float = INF
	for e: Dictionary in c4.call(&"get_agent_snapshot"):
		if e["state"] == &"walk" and int(e["lead"]) < 0:
			var d2: float = (e["pos"] as Vector3).distance_to(bpos)
			if d2 < best:
				best = d2
				agent = int(e["index"])
	var settled: bool = false
	if seat >= 0 and agent >= 0:
		c4.call(&"_start_sit", agent, seat)
		for step: int in range(int(best / 1.1 * 30.0) + 120):
			c4.call(&"step_simulation", dt)
			if int(c4.get(&"_soc_phase")[agent]) == 1:
				settled = true
				break
	var apos := Vector3(c4.get(&"_px")[agent], c4.get(&"_py")[agent], c4.get(&"_pz")[agent]) if agent >= 0 else Vector3.INF
	var ayaw: float = c4.get(&"_yaw")[agent] if agent >= 0 else 0.0
	var anim: StringName = c4.call(&"_anim_for", agent) if agent >= 0 else &""
	var sp2: Vector3 = spots.seat_pos[seat] if seat >= 0 else Vector3.INF
	print("INFO: bench test: +%d seats, seat %d at %s yaw %.2f (expect %.2f), agent %d walked %.1f m, settled=%s at %s yaw %.2f anim %s" % [added, seat, sp2, spots.seat_yaw[seat] if seat >= 0 else 0.0, wrapf(expect_yaw, -PI, PI), agent, best, settled, apos, ayaw, anim])
	_check(added == 2 and seat >= 0 and settled and apos.distance_to(sp2) < 0.01 and absf(angle_difference(ayaw, expect_yaw)) < 0.02 and anim == &"sit_bench" and absf(apos.y - bpos.y) < 0.01,
		"bench prop: 2 seats found, student sits on it facing the bench front (yaw err %.3f rad), feet at bench ground, anim %s" % [absf(angle_difference(ayaw, expect_yaw)), anim])
	# ---- sitters stand up and flee when a robot comes close
	var lawn_agent: int = -1
	for e: Dictionary in c4.call(&"get_agent_snapshot"):
		if e["state"] == &"lawn" and bool(e["settled"]) and (e["pos"] as Vector3).distance_to(bpos) > 60.0:
			lawn_agent = int(e["index"])
			break
	var enemy := Node3D.new()
	holder.add_child(enemy)
	enemy.global_position = apos + Vector3(6.0, 0.0, 4.0)
	enemy.add_to_group(&"enemies")
	var enemy2: Node3D = null
	if lawn_agent >= 0:
		enemy2 = Node3D.new()
		holder.add_child(enemy2)
		enemy2.global_position = Vector3(c4.get(&"_px")[lawn_agent], 0.0, c4.get(&"_pz")[lawn_agent]) + Vector3(-5.0, 0.0, 5.0)
		enemy2.add_to_group(&"enemies")
	for step: int in range(20):
		c4.call(&"step_simulation", dt)
	var STN: Array = CrowdScript.STATE_NAMES
	var bst: StringName = STN[int(c4.get(&"_state")[agent])] if agent >= 0 else &""
	var lst: StringName = STN[int(c4.get(&"_state")[lawn_agent])] if lawn_agent >= 0 else &"n/a"
	var occ: int = int(spots.seat_occ[seat]) if seat >= 0 else 0
	var lawn_fled: bool = lawn_agent < 0 or lst == &"flee" or lst == &"cower"
	_check((bst == &"flee" or bst == &"cower") and occ == -1 and lawn_fled, "sitters react to robots: bench sitter -> %s (seat freed=%s), lawn sitter -> %s" % [bst, occ == -1, lst])
	enemy.remove_from_group(&"enemies")
	_drop(enemy)
	if enemy2 != null:
		enemy2.remove_from_group(&"enemies")
		_drop(enemy2)
	# ---- sitters stand up and cheer when their sector is liberated
	for step: int in range(60):
		c4.call(&"step_simulation", dt)
	var cheer_agent: int = -1
	for e: Dictionary in c4.call(&"get_agent_snapshot"):
		if (e["state"] == &"sit" or e["state"] == &"lawn") and bool(e["settled"]) and StringName(e["sector"]) != &"" and (e["pos"] as Vector3).distance_to(apos) > 50.0:
			cheer_agent = int(e["index"])
			break
	if cheer_agent < 0:
		# nobody seated far from the robot spot right now: seat one on a lawn ourselves
		for e: Dictionary in c4.call(&"get_agent_snapshot"):
			if e["state"] == &"walk" and int(e["lead"]) < 0 and StringName(e["sector"]) != &"":
				var rng := RandomNumberGenerator.new()
				rng.seed = 7
				var spot: Dictionary = spots.sample_lawn(e["pos"], 40.0, rng, 20)
				if not spot.is_empty():
					cheer_agent = int(e["index"])
					c4.call(&"_start_lawn", cheer_agent, spot["pos"])
					for step: int in range(900):
						c4.call(&"step_simulation", dt)
						if int(c4.get(&"_soc_phase")[cheer_agent]) == 1:
							break
					break
	var cst0: StringName = STN[int(c4.get(&"_state")[cheer_agent])] if cheer_agent >= 0 else &""
	var csec: StringName = &""
	for e: Dictionary in c4.call(&"get_agent_snapshot"):
		if int(e["index"]) == cheer_agent:
			csec = StringName(e["sector"])
	if csec != &"":
		c4.call(&"notify_sector_state", csec, &"locked")
		c4.call(&"notify_sector_state", csec, &"liberated")
	c4.call(&"step_simulation", dt)
	var cst1: StringName = STN[int(c4.get(&"_state")[cheer_agent])] if cheer_agent >= 0 else &""
	_check((cst0 == &"sit" or cst0 == &"lawn") and cst1 == &"cheer", "sitter cheers on liberation of %s: %s -> %s" % [csec, cst0, cst1])
	c4.queue_free()
	bench.queue_free()


func _count_within(c: Node, centre: Vector3, r: float) -> int:
	var n: int = 0
	for e: Dictionary in c.call(&"get_agent_snapshot"):
		var p: Vector3 = e["pos"]
		if Vector2(p.x - centre.x, p.z - centre.z).length() < r:
			n += 1
	return n


func _bark_total(c: Node) -> int:
	var t: int = 0
	var bc: Dictionary = c.call(&"get_bark_counts")
	for k: Variant in bc:
		t += int(bc[k])
	return t


func _reaction_delta(before: Dictionary) -> int:
	var d: int = 0
	for k: Variant in _reactions:
		d += int(_reactions[k]) - int(before.get(k, 0))
	return d


## The test never yields a frame, so queue_free() would leave robots / the cinematic marker in their groups
## and leak them into later blocks (their positions depend on earlier, thread-timed sims). Free immediately.
func _drop(n: Node) -> void:
	if n == null or not is_instance_valid(n):
		return
	for grp: StringName in n.get_groups():
		n.remove_from_group(grp)
	if n.get_parent() != null:
		n.get_parent().remove_child(n)
	n.free()
