extends SceneTree
## WaveDirector tests (headless, no real waiting: host_tick(0.25) is called manually).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_wave_director.gd

const WaveDirector := preload("res://gameplay/match/WaveDirector.gd")
const EnemyApi := preload("res://gameplay/match/EnemyApi.gd")
const Scaling := preload("res://gameplay/match/Scaling.gd")
const FakeApi := preload("res://tests/pve/match/wave_fakes/fake_spawn_api.gd")
const FakeQueueApi := preload("res://tests/pve/match/wave_fakes/fake_queue_spawn_api.gd")
const FakePlayer := preload("res://tests/pve/match/wave_fakes/fake_player.gd")
const FakeRestStops := preload("res://tests/pve/match/wave_fakes/fake_rest_stops.gd")
const FakeMatch := preload("res://tests/pve/match/wave_fakes/fake_match.gd")

const DT := 0.25

var _fails: int = 0
var _passes: int = 0
var _log_lines: PackedStringArray = PackedStringArray()

# per-world state
var world: Node3D
var wd: Node
var api_node: Node
var rest: Node
var players: Array = []
var spawn_events: Array = []      # [{type, pos, tag, alive_pts, budget, largest}]
var _last_ambient_budget: float = 0.0
var _spawn_over: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		_out("PASS: " + label)
	else:
		_fails += 1
		_out("FAIL: " + label)


func _out(s: String) -> void:
	print(s)
	_log_lines.append(s)


# ---------------------------------------------------------------- world helpers
func _build_world(player_positions: Array, walls: bool = false, ground_min_x: float = -INF) -> void:
	world = Node3D.new()
	world.name = "World"
	root.add_child(world)
	var ground := StaticBody3D.new()
	ground.name = "Ground"
	ground.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5000.0, 2.0, 5000.0)
	cs.shape = box
	ground.add_child(cs)
	world.add_child(ground)
	ground.position = Vector3(0.0, -1.0, 0.0)
	if is_finite(ground_min_x):
		# only x >= ground_min_x is "streamed in"; the rest has no collision at all
		box.size = Vector3(2500.0, 2.0, 5000.0)
		ground.position = Vector3(ground_min_x + 1250.0, -1.0, 0.0)
	if walls:
		# closed 16-gon of 10 m tall walls, radius 30 m, around the origin
		var n := 16
		for i in n:
			var a := TAU * float(i) / float(n)
			var w := StaticBody3D.new()
			w.collision_layer = 1
			var wcs := CollisionShape3D.new()
			var wb := BoxShape3D.new()
			wb.size = Vector3(13.5, 10.0, 1.0)
			wcs.shape = wb
			w.add_child(wcs)
			world.add_child(w)
			w.position = Vector3(cos(a) * 30.0, 5.0, sin(a) * 30.0)
			w.rotation.y = -a + PI * 0.5
	var enemies := Node3D.new()
	enemies.name = "Enemies"
	world.add_child(enemies)
	var plist := Node3D.new()
	plist.name = "Players"
	world.add_child(plist)
	players.clear()
	for i in player_positions.size():
		var p: Node3D = FakePlayer.new()
		p.name = str(i + 1)
		p.set("peer_id", i + 1)
		p.add_to_group(&"player")
		plist.add_child(p)
		p.global_position = player_positions[i]
		players.append(p)
	var systems := Node.new()
	systems.name = "Systems"
	world.add_child(systems)
	rest = FakeRestStops.new()
	rest.name = "RestStops"
	systems.add_child(rest)
	var mnode: Node = FakeMatch.new()
	mnode.name = "Match"
	systems.add_child(mnode)
	api_node = FakeApi.new()
	api_node.name = "FakeSpawnApi"
	api_node.set("parent", enemies)
	world.add_child(api_node)
	wd = WaveDirector.new()
	wd.name = "WaveDirector"
	mnode.add_child(wd)
	wd.setup(world, mnode)
	spawn_events.clear()
	_last_ambient_budget = 0.0
	_spawn_over = 0
	wd.enemy_spawned.connect(_on_spawned)


func _free_world() -> void:
	if world != null and is_instance_valid(world):
		world.free()
	world = null
	wd = null
	players.clear()


func _on_spawned(n: Node, type: StringName) -> void:
	var tag: StringName = n.get_meta(&"wd_tag", &"")
	if tag == &"ambient":
		_last_ambient_budget = wd.budget_now()
		if float(wd.alive_points()) > wd.budget_now() + 0.001:
			_spawn_over += 1
	spawn_events.append({
		type = type, pos = (n as Node3D).global_position, tag = tag,
		min_dist = _min_player_dist((n as Node3D).global_position), mins = wd.minutes(),
	})


func _min_player_dist(p: Vector3) -> float:
	var d := INF
	for pl: Node3D in players:
		if is_instance_valid(pl):
			d = minf(d, Vector2(p.x - pl.global_position.x, p.z - pl.global_position.z).length())
	return d


func _physics_settle() -> void:
	await physics_frame
	await physics_frame
	await process_frame


func _ring(n: int, r: float) -> Array:
	var out: Array = []
	for i in n:
		var a := TAU * float(i) / float(maxi(n, 1))
		out.append(Vector3(cos(a) * r, 0.0, sin(a) * r) if n > 1 else Vector3.ZERO)
	return out


func _kill_some(prob: float, rng: RandomNumberGenerator) -> void:
	for n: Node in wd.get_tracked_nodes():
		if rng.randf() < prob:
			n.call(&"apply_damage", 99999.0)


# ---------------------------------------------------------------- tests
func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/logs/match"))
	await _test_budget_formula()
	await _test_spawn_smoke()
	await _test_long_sim(1)
	await _test_long_sim(3)
	await _test_long_sim(5)
	await _test_caps()
	await _test_objective_load()
	await _test_walls_occlusion()
	await _test_safe_zone_and_sector()
	await _test_rescale_stuck_scaling()
	await _test_offline_fallback()
	await _test_unstreamed_ground()
	await _test_removed_unkilled()
	await _test_spread_spawns()
	_out("SUMMARY: %d passed, %d failed" % [_passes, _fails])
	var f := FileAccess.open("res://build/logs/match/test_wave_director.log", FileAccess.WRITE)
	if f != null:
		f.store_string("\n".join(_log_lines))
		f.close()
	quit(1 if _fails > 0 else 0)


func _test_objective_load() -> void:
	_build_world(_ring(3, 6.0))
	await _physics_settle()
	wd.set_match_time(300.0)  # 5 min -> budget (40+60) x 2.1 = 210
	wd.set_intensity(&"sector")
	for _i in int(70.0 / DT):  # past the ramp, ambient fills up
		wd.host_tick(DT)
	var amb_before := _tag_points(&"ambient")
	var obj: Array = wd.spawn_squad({&"boiler_hound": 4, &"delivery_bot": 6}, players[0].global_position, {tag = &"obj_hold"})
	var obj_pts := _tag_points(&"obj_hold")
	var viol := 0
	var max_load := 0.0
	var amb_spawn_ticks := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var amb_prev := _tag_points(&"ambient")
	for _i in int(120.0 / DT):
		wd.host_tick(DT)
		var amb := _tag_points(&"ambient")
		var load_v := float(amb) + 1.5 * float(_tag_points(&"obj_hold"))
		max_load = maxf(max_load, load_v)
		# ambient may only grow while ambient + 1.5 x objective stays within the budget
		if amb > amb_prev:
			amb_spawn_ticks += 1
			if load_v > wd.budget_now() + 0.001:
				viol += 1
		_kill_some(0.003, rng)
		amb_prev = _tag_points(&"ambient")
	_out("  [obj] budget=%.1f ambient_before=%d objective=%d pts (%d nodes) ambient_after=%d ambient_refills=%d max_load=%.1f ambient_cap=%d" % [
		wd.budget_now(), amb_before, obj_pts, obj.size(), _tag_points(&"ambient"), amb_spawn_ticks, max_load, wd.ambient_cap()])
	_check(obj.size() > 0 and viol == 0, "[obj] ambient never refills past budget - 1.5 x objective points (%d violations, %d refills)" % [viol, amb_spawn_ticks])
	wd.host_tick(DT)  # fresh per-tick cache after the test's out-of-tick kills
	_check(absf(wd.ambient_load() - (float(_tag_points(&"ambient")) + 1.5 * float(_tag_points(&"obj_hold")))) < 0.01, "[obj] ambient_load() = ambient + 1.5 x objective")
	_free_world()


func _tag_points(tag: StringName) -> int:
	var p := 0
	for n: Node in wd.get_tracked_nodes(tag):
		if EnemyApi.is_alive(n):
			p += int(n.get_meta(&"wd_points", 0))
	return p


## Smoke: ambient spawns actually happen at minute 0 and minute 7 for 1 and 3 players.
func _test_spawn_smoke() -> void:
	for pc: int in [1, 3]:
		for start_min: float in [0.0, 7.0]:
			_build_world(_ring(pc, 6.0))
			await _physics_settle()
			if start_min > 0.0:
				wd.set_match_time(start_min * 60.0)
			wd.set_intensity(&"sector")
			for _i in int(40.0 / DT):
				wd.host_tick(DT)
			var st: Dictionary = wd.get_debug_state().stats
			var heavy := 0
			for e: Dictionary in spawn_events:
				if pc == 1 and (e.type == &"detour_dozer" or e.type == &"hotbox_mortar") and float(e.mins) < 6.0:
					heavy += 1
			_check(int(st.spawned) > 0 and wd.alive_count() > 0 and heavy == 0,
				"[smoke p=%d min=%.0f] ambient spawns within 40 s (spawned=%d alive=%d fail=%d budget=%.1f heavy_early=%d)" % [
					pc, start_min, st.spawned, wd.alive_count(), st.spawn_fail, wd.budget_now(), heavy])
			_free_world()


func _test_budget_formula() -> void:
	_build_world(_ring(1, 0.0))
	await _physics_settle()
	var ok := true
	for pc: int in [1, 2, 3, 5]:
		for m: StringName in [&"off", &"breather", &"sector", &"boss", &"extract"]:
			var boss_f: float = [0.2, 0.35, 0.45][mini(pc, 3) - 1]
			var f: float = {&"off": 0.0, &"breather": 0.1, &"sector": 1.0, &"boss": boss_f, &"extract": 1.3}[m]
			for mins: float in [0.0, 7.5, 30.0]:
				var base: float = (25.0 + 8.0 * mins) if pc == 1 else (40.0 + 12.0 * mins)
				var exp_b := base * Scaling.get_value(&"spawn_budget", pc) * f
				var got: float = WaveDirector.budget_formula(mins, pc, m)
				if absf(got - exp_b) > 0.001:
					ok = false
					_out("  mismatch p=%d m=%s min=%.1f exp=%.2f got=%.2f" % [pc, m, mins, exp_b, got])
	_check(ok, "budget formula: solo (25+8*min), 2p+ (40+12*min) x spawn_budget x intensity (boss 0.2/0.35/0.45, breather 0.1)")
	# live director (1 player): clock + ramp + intensity changes + pressure + clock pause
	wd.set_intensity(&"sector")
	_check(absf(wd.budget_now() - 25.0 * 0.25) < 0.01, "first sector minute ramps from 25%% (budget_now=%.2f)" % wd.budget_now())
	for _i in int(60.0 / DT):
		wd.host_tick(DT)
	var exp1: float = (25.0 + 8.0 * wd.minutes()) * 1.0
	_check(absf(wd.budget_now() - exp1) < 0.01 and absf(wd.minutes() - 1.0) < 0.01,
		"after 60 s solo budget_now = 25+8*1 = %.2f (got %.2f, minutes %.3f)" % [exp1, wd.budget_now(), wd.minutes()])
	_check(wd.ambient_cap() == int(floor(25.0 * 0.85 * lerpf(0.55, 1.0, 60.0 / 360.0))),
		"solo ambient cap ramps (1 sector-minute -> %d of 25)" % wd.ambient_cap())
	wd.set_intensity(&"breather")
	_check(wd.budget_now() == 0.0, "breather: budget 0 for the first 45 s (%.2f)" % wd.budget_now())
	for _i in int(50.0 / DT):
		wd.host_tick(DT)
	_check(absf(wd.budget_now() - 33.0 * 0.1) < 0.01, "breather after 45 s = x0.1 (%.2f)" % wd.budget_now())
	_check(absf(wd.minutes() - 1.0) < 0.01, "wave clock paused during breather (minutes %.3f after 50 s)" % wd.minutes())
	wd.set_intensity(&"boss")
	_check(absf(wd.budget_now() - 33.0 * 0.2) < 0.01, "solo boss intensity 0.2 applies (%.2f)" % wd.budget_now())
	wd.set_intensity(&"extract")
	_check(absf(wd.budget_now() - 33.0 * 1.3) < 0.01, "extract intensity applies (%.2f)" % wd.budget_now())
	wd.set_intensity(&"off")
	_check(wd.budget_now() == 0.0, "off intensity -> budget 0")
	for _i in int(20.0 / DT):
		wd.host_tick(DT)
	_check(absf(wd.minutes() - 1.0) < 0.01, "wave clock paused while off (minutes %.3f)" % wd.minutes())
	wd.set_intensity(&"sector")
	wd.set_pressure(1.5)
	for _i in int(61.0 / DT):
		wd.host_tick(DT)
	var exp2: float = (25.0 + 8.0 * wd.minutes()) * 1.5
	_check(absf(wd.budget_now() - exp2) < 0.01, "objective pressure x1.5 applies in sector mode (%.2f vs %.2f)" % [wd.budget_now(), exp2])
	var dbg: Dictionary = wd.get_debug_state()
	_check(dbg.has("budget") and dbg.has("alive_points") and dbg.has("stats"), "get_debug_state returns a populated Dictionary")
	_free_world()


func _test_long_sim(pc: int) -> void:
	_build_world(_ring(pc, 6.0))
	await _physics_settle()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99 + pc
	var cap := int(Scaling.get_value(&"max_enemies", pc))
	var schedule := [[0.0, &"sector"], [8.0, &"breather"], [10.0, &"sector"], [18.0, &"boss"], [22.0, &"sector"], [28.0, &"extract"]]
	var si := 0
	var max_alive := 0
	var max_pts := 0
	var viol_budget := 0
	var viol_cap := 0
	var viol_type := 0
	var threat_bad := 0
	var walk_dir := Vector3(1, 0, 0.3).normalized()
	var ticks := int(30.0 * 60.0 / DT)
	var t0 := Time.get_ticks_msec()
	for i in ticks:
		var tmin := float(i) * DT / 60.0
		if si < schedule.size() and tmin >= float(schedule[si][0]):
			wd.set_intensity(schedule[si][1])
			si += 1
		# players walk slowly (1.2 m/s) and turn around every 2 minutes
		if i % int(120.0 / DT) == 0:
			walk_dir = Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized()
		for p: Node3D in players:
			p.global_position += walk_dir * 1.2 * DT
			p.look_at(p.global_position + walk_dir, Vector3.UP)
		wd.host_tick(DT)
		_kill_some(0.004, rng)
		var ac: int = wd.alive_count()
		var ap: int = wd.alive_points()
		max_alive = maxi(max_alive, ac)
		max_pts = maxi(max_pts, ap)
		var lim: float = maxf(wd.budget_now(), _last_ambient_budget) + float(wd.largest_squad_points())
		if float(ap) > lim + 0.001:
			viol_budget += 1
		if wd._net_alive_count() > cap:
			viol_cap += 1
		if wd.count_type(&"hotbox_mortar") > 3 or wd.count_type(&"detour_dozer") > 2 or wd.count_type(&"sniper") > 3:
			viol_type += 1
		var th: float = wd.get_threat_level()
		if th < 0.0 or th > 1.0:
			threat_bad += 1
	var ms := Time.get_ticks_msec() - t0
	var near := 0
	var early_heavy := 0
	for e: Dictionary in spawn_events:
		if float(e.min_dist) < 25.0 - 0.01:
			near += 1
	var st: Dictionary = wd.get_debug_state().stats
	_out("  [p=%d] 30 min sim: spawned=%d killed=%d stuck_despawn=%d squads=%d relaxed=%d max_alive=%d max_pts=%d cap=%d largest_squad=%d final_budget=%.1f ms=%d" % [
		pc, st.spawned, st.killed, st.despawned_stuck, st.squads, st.relaxed, max_alive, max_pts, cap, wd.largest_squad_points(), wd.budget_now(), ms])
	_out("  [p=%d] rejects: dist=%d visible=%d ground=%d offmap=%d safe=%d sector=%d cache_hits=%d place_fail=%d" % [
		pc, st.rej_dist, st.rej_visible, st.rej_ground, st.rej_offmap, st.rej_safe, st.rej_sector, st.cache_hits, st.place_fail])
	_check(int(st.spawned) > 50, "[p=%d] director spawned enemies over 30 min (%d)" % [pc, st.spawned])
	_check(viol_budget == 0, "[p=%d] alive points never exceeded budget + largest squad (%d violations)" % [pc, viol_budget])
	_check(_spawn_over == 0, "[p=%d] no ambient spawn ever pushed alive points above the current budget (%d over)" % [pc, _spawn_over])
	_check(viol_cap == 0 and max_alive <= cap, "[p=%d] network cap %d respected (max alive %d)" % [pc, cap, max_alive])
	_check(viol_type == 0, "[p=%d] type caps (mortar 3, dozer 2, sniper 3) held every tick" % pc)
	_check(near == 0, "[p=%d] every spawn >= 25 m from all players (%d too close of %d)" % [pc, near, spawn_events.size()])
	_check(threat_bad == 0, "[p=%d] threat level stayed in 0..1" % pc)
	# composition gating: no dozers/mortars before minute 4, no snipers before minute 3
	# (spawn_events is chronological; ambient only)
	var types_seen := {}
	var heavy_gate: float = 6.0 if pc == 1 else 4.0
	for e: Dictionary in spawn_events:
		types_seen[e.type] = true
		if (e.type == &"detour_dozer" or e.type == &"hotbox_mortar") and float(e.mins) < heavy_gate:
			early_heavy += 1
		if e.type == &"sniper" and float(e.mins) < 3.0:
			early_heavy += 1
	_check(early_heavy == 0, "[p=%d] gates: no dozer/mortar before minute %.0f, no sniper before 3 (%d early)" % [pc, heavy_gate, early_heavy])
	_out("  [p=%d] final wave-clock minutes=%.2f (30 real min, breather paused)" % [pc, wd.minutes()])
	_out("  [p=%d] types seen: %s" % [pc, str(types_seen.keys())])
	_check(types_seen.size() >= 4, "[p=%d] mixed composition (%d types)" % [pc, types_seen.size()])
	wd.despawn_all(&"test")
	_check(wd.alive_count() == 0 and wd.alive_points() == 0, "[p=%d] despawn_all clears everything" % pc)
	await process_frame
	var left := 0
	for n: Node in world.get_node("Enemies").get_children():
		if not n.is_queued_for_deletion():
			left += 1
	_check(left == 0, "[p=%d] despawned nodes left the tree (%d left)" % [pc, left])
	_free_world()


func _test_caps() -> void:
	for pc: int in [1, 3, 5]:
		_build_world(_ring(pc, 5.0))
		await _physics_settle()
		var cap := int(Scaling.get_value(&"max_enemies", pc))
		wd.set_intensity(&"extract")
		wd.set_match_time(30.0 * 60.0)
		for _i in int(120.0 / DT):
			wd.host_tick(DT)
		var ambient_n: int = wd.alive_count()
		var nodes: Array = wd.spawn_squad({&"delivery_bot": 80}, Vector3.ZERO, {tag = &"flood", min_dist = 30.0, max_dist = 70.0})
		_check(wd._net_alive_count() <= cap and wd.alive_count() <= cap,
			"[p=%d] spawn_squad flood respects network cap %d (ambient %d + flood %d = %d)" % [pc, cap, ambient_n, nodes.size(), wd.alive_count()])
		_check(ambient_n <= int(floor(cap * 0.85)), "[p=%d] ambient stays under 85%% of cap (%d)" % [pc, ambient_n])
		wd.despawn_tag(&"flood")
		_check(wd.count_tag(&"flood") == 0, "[p=%d] despawn_tag removes only that tag (ambient left %d)" % [pc, wd.count_tag(&"ambient")])
		wd.despawn_all()
		wd.spawn_squad({&"hotbox_mortar": 5, &"detour_dozer": 4, &"sniper": 6}, Vector3.ZERO, {tag = &"heavy"})
		_check(wd.count_type(&"hotbox_mortar") == 3 and wd.count_type(&"detour_dozer") == 2 and wd.count_type(&"sniper") == 3,
			"[p=%d] spawn_squad type caps: mortar %d/3 dozer %d/2 sniper %d/3" % [pc, wd.count_type(&"hotbox_mortar"), wd.count_type(&"detour_dozer"), wd.count_type(&"sniper")])
		var extra: Node = wd.spawn_at(&"detour_dozer", Vector3(50, 0, 0))
		_check(extra == null, "[p=%d] spawn_at refuses a 3rd dozer" % pc)
		_free_world()


func _test_walls_occlusion() -> void:
	_build_world([Vector3(0, 0, 0), Vector3(5, 0, 3), Vector3(-4, 0, -2)], true)
	await _physics_settle()
	wd.set_intensity(&"sector")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var max_rays := 0
	for _i in int(300.0 / DT):
		wd.host_tick(DT)
		max_rays = maxi(max_rays, int(wd.get_debug_state().rays_last_tick))
		_kill_some(0.01, rng)
	var space := world.get_world_3d().direct_space_state
	var visible := 0
	var near := 0
	for e: Dictionary in spawn_events:
		if float(e.min_dist) < 25.0:
			near += 1
		for p: Node3D in players:
			var q := PhysicsRayQueryParameters3D.create(p.global_position + Vector3(0, 1.6, 0), (e.pos as Vector3) + Vector3(0, 1.6, 0), 1)
			if space.intersect_ray(q).is_empty():
				visible += 1
				break
	var st: Dictionary = wd.get_debug_state().stats
	_out("  [walls] spawns=%d visible=%d near=%d relaxed=%d rej_visible=%d rej_ground=%d max_rays_tick=%d" % [
		spawn_events.size(), visible, near, st.relaxed, st.rej_visible, st.rej_ground, max_rays])
	_check(spawn_events.size() > 10, "[walls] director spawned behind walls (%d)" % spawn_events.size())
	_check(visible == 0, "[walls] every spawn is occluded from every player eye (%d visible)" % visible)
	_check(near == 0, "[walls] every spawn >= 25 m from players")
	_check(int(st.relaxed) == 0, "[walls] strict search succeeded (no relaxed spawns)")
	_check(max_rays <= 24, "[walls] ambient raycast budget <= 24/tick (max %d)" % max_rays)
	# open world comparison: with no occluders strict LOS fails and the director must relax (out of view cone)
	_free_world()
	_build_world([Vector3.ZERO])
	await _physics_settle()
	players[0].look_at(Vector3(0, 0, -10), Vector3.UP)  # facing -Z (north)
	wd.set_intensity(&"sector")
	for _i in int(120.0 / DT):
		wd.host_tick(DT)
	var in_cone := 0
	for e: Dictionary in spawn_events:
		var dir: Vector3 = ((e.pos as Vector3) - players[0].global_position).normalized()
		if dir.dot(Vector3(0, 0, -1)) > 0.5:
			in_cone += 1
	_check(spawn_events.size() > 0 and in_cone == 0,
		"[open] relaxed spawns avoid the player's view cone (%d spawns, %d in cone)" % [spawn_events.size(), in_cone])
	_free_world()


func _test_safe_zone_and_sector() -> void:
	_build_world([Vector3.ZERO])
	await _physics_settle()
	var zc := Vector3(50, 0, 0)
	rest.get("zones").append({center = zc, radius = 20.0})
	for a in 8:
		rest.get("zones").append({center = Vector3(cos(a * TAU / 8.0) * 55.0, 0, sin(a * TAU / 8.0) * 55.0), radius = 12.0})
	wd.set_intensity(&"sector")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for _i in int(300.0 / DT):
		wd.host_tick(DT)
		_kill_some(0.01, rng)
	var in_safe := 0
	for e: Dictionary in spawn_events:
		if rest.call(&"is_point_safe", e.pos):
			in_safe += 1
	var st: Dictionary = wd.get_debug_state().stats
	_check(spawn_events.size() > 5 and in_safe == 0 and int(st.rej_safe) > 0,
		"[safe] no spawns inside rest-stop safe zones (%d spawns, %d inside, %d rejected)" % [spawn_events.size(), in_safe, st.rej_safe])
	_free_world()
	# sector polygon (soft 30 m): sector is a 200x200 box east of the player; nothing should spawn > 30 m outside
	_build_world([Vector3(10, 0, 0)])
	await _physics_settle()
	var poly := PackedVector2Array([Vector2(0, -100), Vector2(200, -100), Vector2(200, 100), Vector2(0, 100)])
	wd.set_sector(&"S4", poly)
	wd.set_intensity(&"sector")
	for _i in int(240.0 / DT):
		wd.host_tick(DT)
		_kill_some(0.01, rng)
	var outside := 0
	for e: Dictionary in spawn_events:
		var xz := Vector2(e.pos.x, e.pos.z)
		if not Geometry2D.is_point_in_polygon(xz, poly) and xz.x < -30.0:
			outside += 1
	_check(spawn_events.size() > 5 and outside == 0,
		"[sector] spawns stay within the sector polygon + 30 m (%d spawns, %d outside)" % [spawn_events.size(), outside])
	# focus + spawn_squad target
	wd.set_focus(Vector3(80, 0, 0), 15.0)
	var sq: Array = wd.spawn_squad({&"delivery_bot": 4}, Vector3(80, 0, 0), {tag = &"obj_test", target_pos = Vector3(80, 0, 0), min_dist = 20.0, max_dist = 40.0})
	var tgt_ok := sq.size() == 4
	for n: Node in sq:
		if not n.has_meta(&"wd_target_pos") or n.get("move_target") != Vector3(80, 0, 0) or n.get_meta(&"wd_tag") != &"obj_test":
			tgt_ok = false
		if not n.is_in_group(&"match_enemy") or int(n.get_meta(&"wd_points", 0)) != 2:
			tgt_ok = false
	_check(tgt_ok, "spawn_squad sets tag/points/group meta, wd_target_pos and calls set_move_target (%d nodes)" % sq.size())
	_free_world()


func _test_rescale_stuck_scaling() -> void:
	_build_world([Vector3.ZERO])
	await _physics_settle()
	wd.set_intensity(&"sector")
	for _i in int(70.0 / DT):
		wd.host_tick(DT)
	var b1: float = wd.budget_now()
	# two players join
	for k in 2:
		var p: Node3D = FakePlayer.new()
		p.name = str(10 + k)
		p.set("peer_id", 10 + k)
		p.add_to_group(&"player")
		world.get_node("Players").add_child(p)
		p.global_position = Vector3(3 * k, 0, 2)
		players.append(p)
	for _i in int(10.0 / DT):
		wd.host_tick(DT)
	_check(wd.players_effective() == 1, "rescale waits: still 1 player 10 s after join")
	for _i in int(6.0 / DT):
		wd.host_tick(DT)
	var b2: float = wd.budget_now()
	var exp_b2: float = (40.0 + 12.0 * wd.minutes()) * Scaling.get_value(&"spawn_budget", 3)
	var exp_b1: float = 25.0 + 8.0 * (70.0 / 60.0)
	_check(wd.players_effective() == 3 and wd.max_enemies() == 45,
		"rescaled to 3 players after 15 s (cap %d)" % wd.max_enemies())
	_check(absf(b1 - exp_b1) < 0.05 and absf(b2 - exp_b2) < 0.05,
		"budget rescaled solo (25+8/min) -> 3p (40+12/min) x 2.1 (%.1f -> %.1f, exp %.1f -> %.1f)" % [b1, b2, exp_b1, exp_b2])
	# HP scaling at 3 players: elite 1.3, fodder 1.05
	wd.set_intensity(&"off")
	wd.despawn_all()
	var hound: Node = wd.spawn_at(&"boiler_hound", Vector3(60, 0, 0))
	var scoot: Node = wd.spawn_at(&"scooter", Vector3(60, 0, 5))
	_check(hound != null and absf(float(hound.get("max_hp")) - 130.0) < 0.01 and absf(float(hound.get("hp")) - 130.0) < 0.01,
		"apply_scaling: hound HP x1.3 at 3 players (%.1f)" % float(hound.get("max_hp")))
	_check(scoot != null and absf(float(scoot.get("max_hp")) - 105.0) < 0.01, "apply_scaling: fodder HP x1.05 at 3 players")
	# stuck despawn: an ambient enemy 200 m away for 20 s gets despawned and refunded
	var far: Node = wd.spawn_at(&"delivery_bot", Vector3(200, 0, 0), {tag = &"ambient"})
	for _i in int(19.0 / DT):
		wd.host_tick(DT)
	_check(is_instance_valid(far) and wd.get_tracked_nodes(&"ambient").size() == 1, "far enemy still alive at 19 s")
	for _i in int(3.0 / DT):
		wd.host_tick(DT)
	var st: Dictionary = wd.get_debug_state().stats
	_check(wd.get_tracked_nodes(&"ambient").size() == 0 and int(st.despawned_stuck) == 1 and int(st.refunded_points) == 2,
		"stuck enemy (>140 m for 20 s) despawned and refunded")
	# kill tracking via tree_exited
	var before: int = int(st.killed)
	hound.call(&"apply_damage", 99999.0)
	await process_frame
	wd.host_tick(DT)
	_check(int(wd.get_debug_state().stats.killed) == before + 1 and wd.count_type(&"boiler_hound") == 0, "kills are tracked (tree_exited / is_alive)")
	_free_world()


func _test_offline_fallback() -> void:
	_build_world([Vector3.ZERO])
	await _physics_settle()
	api_node.remove_from_group(&"enemy_spawn_api")
	var api = EnemyApi.new()
	_check(EnemyApi.is_offline(), "no multiplayer peer -> offline fallback allowed")
	_check(api.schema_key_for(&"scooter") == &"enemy_star_stalker" and api.schema_key_for(&"spotlight_drone") == &"enemy_valkyrie_drone"
		and api.schema_key_for(&"carillon_overlord") == &"boss_pete_omega" and api.schema_key_for(&"ta_bot") == &"enemy_star_stalker",
		"alias map scooter/drone/boss/default")
	var n: Node = api.spawn(&"boiler_hound", Vector3(40, 0, 0), {tag = &"x"}, world, 2)
	var ok := n != null and n.get_parent() == world.get_node("Enemies")
	_check(ok, "offline fallback instanced %s under World/Enemies (path=%s)" % [n.get_class() if n else "null", api.last_path])
	if n != null:
		var base_hp: float = float(n.get("max_hp"))
		for _f in 4:
			await physics_frame
		var mh: float = float(n.get("max_hp"))
		_out("  offline hound max_hp before tick=%.1f after=%.1f scene=%s" % [base_hp, mh, n.scene_file_path])
		_check(absf(mh - base_hp * 1.15) < 0.6, "offline hound HP scaled exactly once at 2 players (x1.15: %.1f -> %.1f)" % [base_hp, mh])
		n.free()
	# real Enemies-team EnemyService (group enemy_spawn_api) through EnemyApi: HP must scale once, not twice
	var svc_path := "res://entities/enemies/EnemyService.gd"
	if ResourceLoader.exists(svc_path):
		var svc: Node = (load(svc_path) as GDScript).new()
		svc.name = "EnemyService"
		world.add_child(svc)
		var api2 = EnemyApi.new()
		var n2: Node = api2.spawn(&"boiler_hound", Vector3(-40, 0, 0), {tag = &"raid_stopA", target_pos = Vector3(0, 0, 0)}, world, 2)
		_check(n2 != null and api2.last_path == &"api", "EnemyService spawn_enemy used via group enemy_spawn_api (path=%s, node=%s)" % [api2.last_path, str(n2)])
		if n2 != null:
			var b2: float = float(n2.get("max_hp"))
			for _f in 4:
				await physics_frame
			var m2: float = float(n2.get("max_hp"))
			_out("  service hound max_hp before tick=%.1f after=%.1f wd_target_pos=%s raid_stop=%s" % [b2, m2, str(n2.get("wd_target_pos")), str(n2.get_meta(&"raid_stop_id", ""))])
			_check(absf(m2 - b2 * 1.15) < 0.6, "EnemyService hound HP scaled exactly once (x1.15: %.1f -> %.1f)" % [b2, m2])
			_check(n2.get_meta(&"raid_stop_id", "") == "stopA", "raid_stop_id forwarded from tag raid_stopA")
			n2.free()
		svc.free()
	else:
		_out("  (EnemyService.gd not present; skipped)")
	_free_world()


## Unstreamed terrain: ground only exists for x >= -20. No spawn may land where the ground ray misses.
func _test_unstreamed_ground() -> void:
	var gx := -20.0
	_build_world([Vector3(0, 0, 0), Vector3(4, 0, 3), Vector3(-3, 0, -4)], false, gx)
	await _physics_settle()
	wd.set_match_time(300.0)
	wd.set_intensity(&"sector")
	# a hint that is in ring range of a squad request but > 120 m from every player
	wd.set_spawn_hints([Vector3(260.0, 0.0, 0.0)])
	for _i in int(180.0 / DT):
		wd.host_tick(DT)
	var void_amb := 0
	for e: Dictionary in spawn_events:
		if (e.pos as Vector3).x < gx:
			void_amb += 1
	var st: Dictionary = wd.get_debug_state().stats
	_out("  [unstreamed] ambient spawned=%d void=%d rej_unstreamed=%d ground_at_calls=%d" % [
		spawn_events.size(), void_amb, st.rej_unstreamed, api_node.get("ground_at_calls")])
	_check(spawn_events.size() > 0 and void_amb == 0 and int(st.rej_unstreamed) > 0,
		"[unstreamed] ambient never spawns over missing ground (spawned=%d void=%d rej_unstreamed=%d)" % [spawn_events.size(), void_amb, st.rej_unstreamed])
	_check(int(api_node.get("ground_at_calls")) > 0, "[unstreamed] EnemyService.ground_at is consulted for the height hint")
	# squad requested entirely inside the void: nothing spawns, no fallback over the void
	var n_before := spawn_events.size()
	var sq: Array = wd.spawn_squad({&"delivery_bot": 5}, Vector3(-140.0, 0.0, 0.0), {min_dist = 0.0, max_dist = 30.0, tag = &"void_sq"})
	st = wd.get_debug_state().stats
	var void_sq := 0
	for k in range(n_before, spawn_events.size()):
		if (spawn_events[k].pos as Vector3).x < gx:
			void_sq += 1
	_check(sq.is_empty() and void_sq == 0 and int(st.anchor_none) > 0,
		"[unstreamed] spawn_squad into a void region spawns 0 (got %d, void=%d, anchor_none=%d)" % [sq.size(), void_sq, st.anchor_none])
	# raid at a stop over the void edge: wave still finishes on time, no void spawns
	var rr: Node = wd.get("raid_responder")
	n_before = spawn_events.size()
	rr.call(&"begin_raid", &"void_stop", Vector3(-60.0, 0.0, 0.0), 24)
	for _i in int(50.0 / DT):
		wd.host_tick(DT)
	var void_raid := 0
	var raid_sp := 0
	for k in range(n_before, spawn_events.size()):
		if StringName(spawn_events[k].tag) == &"raid_void_stop":
			raid_sp += 1
			if (spawn_events[k].pos as Vector3).x < gx:
				void_raid += 1
	_check((rr.call(&"get_active") as Array).is_empty() and void_raid == 0,
		"[unstreamed] raid near the void finishes in 45 s with 0 void spawns (raid spawned=%d void=%d)" % [raid_sp, void_raid])
	# far hint: squad near the hint (players 260 m away) must never pick the hint
	st = wd.get_debug_state().stats
	var hs0 := int(st.hints_skipped)
	for _r in 6:
		wd.spawn_squad({&"scooter": 2}, Vector3(230.0, 0.0, 0.0), {min_dist = 25.0, max_dist = 40.0, tag = &"far_sq", visible_ok = true})
	st = wd.get_debug_state().stats
	_check(int(st.hints_skipped) > hs0, "[unstreamed] spawn hints > 120 m from every player are skipped (hints_skipped %d -> %d)" % [hs0, st.hints_skipped])
	_free_world()


## Kill-plane style removal (node freed without dying) frees the points and counts as removed_unkilled.
func _test_removed_unkilled() -> void:
	_build_world(_ring(2, 6.0))
	await _physics_settle()
	wd.set_match_time(120.0)
	var sq: Array = wd.spawn_squad({&"delivery_bot": 3}, players[0].global_position, {tag = &"kp"})
	_check(sq.size() == 3, "[kplane] squad of 3 spawned (%d)" % sq.size())
	if sq.size() < 3:
		_free_world()
		return
	var st0: Dictionary = (wd.get_debug_state().stats as Dictionary).duplicate()
	var pts0 := _tag_points(&"kp")
	var one_pts := int((sq[0] as Node).get_meta(&"wd_points", 0))
	# 1) fell through the world: removed from the tree and freed, still hp > 0 / not dead
	var n0: Node = sq[0]
	n0.get_parent().remove_child(n0)
	n0.queue_free()
	# 2) a real kill
	(sq[1] as Node).call(&"apply_damage", 99999.0)
	await process_frame
	await process_frame
	wd.host_tick(DT)
	var st: Dictionary = wd.get_debug_state().stats
	var removed := int(st.removed_unkilled) - int(st0.removed_unkilled)
	var killed := int(st.killed) - int(st0.killed)
	_out("  [kplane] removed_unkilled +%d killed +%d kp_points %d -> %d tracked=%d" % [removed, killed, pts0, _tag_points(&"kp"), wd.get_tracked_nodes(&"kp").size()])
	_check(removed == 1 and killed == 1, "[kplane] unkilled removal -> removed_unkilled +1, real kill -> killed +1 (got +%d / +%d)" % [removed, killed])
	_check(_tag_points(&"kp") == pts0 - 2 * one_pts and wd.get_tracked_nodes(&"kp").size() == 1,
		"[kplane] tracked points freed for both (kp=%d expected %d)" % [_tag_points(&"kp"), pts0 - 2 * one_pts])
	# capture wave whose robots all vanish unkilled still completes on its clock
	var rr: Node = wd.get("raid_responder")
	rr.call(&"begin_capture_wave", &"kp_stop", players[0].global_position + Vector3(40, 0, 0), 30.0)
	for _i in int(12.0 / DT):
		wd.host_tick(DT)
	for n: Node in wd.get_tracked_nodes(&"capture_kp_stop"):
		n.get_parent().remove_child(n)
		n.queue_free()
	await process_frame
	for _i in int(25.0 / DT):
		wd.host_tick(DT)
	st = wd.get_debug_state().stats
	_check((rr.call(&"get_active") as Array).is_empty() and int(st.removed_unkilled) > 1,
		"[kplane] capture wave with unkilled removals finishes on time (active=%d removed_unkilled=%d)" % [(rr.call(&"get_active") as Array).size(), st.removed_unkilled])
	_free_world()


## P0 hitch fix: squads are spread over frames. (B) no service queue: ambient <= 3 members per host_tick.
## (A) EnemyService.queue_spawn: nothing spawns inside host_tick, callbacks register, cancel + epoch guard.
func _test_spread_spawns() -> void:
	# ---- B: local feed (fake API without queue_spawn)
	_build_world(_ring(3, 6.0))
	await _physics_settle()
	wd.set_match_time(300.0)
	wd.set_intensity(&"sector")
	var max_per_tick := 0
	for _i in int(90.0 / DT):
		var before := spawn_events.size()
		wd.host_tick(DT)
		max_per_tick = maxi(max_per_tick, spawn_events.size() - before)
	_check(spawn_events.size() > 0 and max_per_tick <= 3,
		"[spread B] ambient without a service queue spawns <= 3 per host_tick (max %d, total %d)" % [max_per_tick, spawn_events.size()])
	_free_world()

	# ---- A: service queue
	_build_world(_ring(3, 6.0))
	var enemies: Node = world.get_node("Enemies")
	api_node.free()
	var q: Node = FakeQueueApi.new()
	q.name = "FakeQueueApi"
	q.set("parent", enemies)
	world.add_child(q)
	api_node = q
	await _physics_settle()
	var squads: Array = []
	wd.squad_spawned.connect(func(tag: StringName, nodes: Array) -> void: squads.append([tag, nodes.size()]))
	wd.set_match_time(300.0)
	wd.set_intensity(&"sector")
	var in_tick := 0
	var lag_ok := true
	for _i in int(90.0 / DT):
		var b := spawn_events.size()
		wd.host_tick(DT)
		in_tick += spawn_events.size() - b
		var ds: Dictionary = wd.get_debug_state()
		if int(ds.net_alive) < wd.alive_count() + int(ds.queued_service):
			lag_ok = false
		q.call(&"drain_frame")
	var pf: Array = q.get("per_frame_log")
	var pf_max := 0
	for v: int in pf:
		pf_max = maxi(pf_max, v)
	var amb_squads := 0
	for s: Array in squads:
		if s[0] == &"ambient":
			amb_squads += 1
	_out("  [spread A] ambient spawned=%d in_tick=%d frames=%d max/frame=%d ambient squads=%d" % [spawn_events.size(), in_tick, pf.size(), pf_max, amb_squads])
	_check(spawn_events.size() > 0 and in_tick == 0 and pf_max <= 3,
		"[spread A] ambient goes through queue_spawn: 0 spawns inside host_tick, <= 3 per frame (spawned %d, in_tick %d, max %d)" % [spawn_events.size(), in_tick, pf_max])
	_check(lag_ok, "[spread A] _net_alive_count includes queued members (pending_spawn_count)")
	_check(amb_squads > 0, "[spread A] squad_spawned emitted on the last queued callback (%d ambient squads)" % amb_squads)
	# spawn_squad: first member sync, rest queued; squad_spawned once all arrived
	squads.clear()
	var sq: Array = wd.spawn_squad({&"delivery_bot": 6}, players[0].global_position, {tag = &"qsq", visible_ok = true})
	var queued_n: int = wd.get("last_queued_count")
	_check(sq.size() == 1 and queued_n == 5 and squads.is_empty(),
		"[spread A] spawn_squad returns the first member now and queues the rest (ret %d, queued %d)" % [sq.size(), queued_n])
	q.call(&"drain_frame")
	q.call(&"drain_frame")
	var got_sq := false
	for s: Array in squads:
		if s[0] == &"qsq" and int(s[1]) == 6:
			got_sq = true
	_check(wd.get_tracked_nodes(&"qsq").size() == 6 and got_sq,
		"[spread A] queued members registered (tracked %d) and squad_spawned(qsq, 6) fired" % wd.get_tracked_nodes(&"qsq").size())
	# cancel on reset + epoch guard for callbacks arriving after the reset
	# (clear the field first so the network cap leaves room for the queued members)
	wd.set_intensity(&"off")
	wd.despawn_all(&"test_clear")
	await process_frame
	wd.host_tick(DT)
	var sq2: Array = wd.spawn_squad({&"scooter": 6}, players[0].global_position, {tag = &"qsq2", visible_ok = true})
	var stale: Array = (q.get("_q") as Array).duplicate()
	var pend_before: int = q.call(&"pending_spawn_count")
	wd.despawn_all(&"test_reset")
	var pend_after: int = q.call(&"pending_spawn_count")
	_check(sq2.size() == 1 and pend_before == 5 and pend_after == 0 and wd.queued_count() == 0,
		"[spread A] despawn_all cancels its queued tickets (%d -> %d, net_cap %d)" % [pend_before, pend_after, wd.max_enemies()])
	var late0: int = wd.get_debug_state().stats.late_discarded
	for d: Dictionary in stale:
		var n: Node = q.call(&"spawn_enemy", StringName(d.t), d.p, d.o)
		(d.cb as Callable).call(n, int(d.k))
	await process_frame
	var st: Dictionary = wd.get_debug_state().stats
	_check(stale.size() == 5 and int(st.late_discarded) - late0 == stale.size() and wd.get_tracked_nodes(&"qsq2").is_empty(),
		"[spread A] callbacks after reset are discarded and despawned (late %d of %d)" % [int(st.late_discarded) - late0, stale.size()])
	# raid through the queue: finishes, spawns, nothing inside host_tick beyond the first member per squad
	var rr: Node = wd.get("raid_responder")
	rr.call(&"begin_raid", &"qstop", players[0].global_position + Vector3(30, 0, 0), 30)
	for _i in int(50.0 / DT):
		wd.host_tick(DT)
		q.call(&"drain_frame")
	var hist: Array = rr.get("history")
	var raid_spawned := 0
	for w: Dictionary in hist:
		if w.tag == &"raid_qstop":
			raid_spawned = int(w.spawned)
	_check((rr.call(&"get_active") as Array).is_empty() and raid_spawned > 0,
		"[spread A] raid via queued spawn_squad completes (spawned %d)" % raid_spawned)
	_free_world()
