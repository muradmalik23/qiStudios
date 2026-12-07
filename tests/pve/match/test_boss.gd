extends SceneTree
## BossEncounter tests. Run:
## Godot --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_boss.gd

const BossEnc := preload("res://gameplay/match/BossEncounter.gd")
const Scaling := preload("res://gameplay/match/Scaling.gd")

var _fails: int = 0
var _passes: int = 0


class StubBoss extends Node3D:
	var enemy_type: StringName = &"hydra_pump"
	var max_hp: float = 1000.0
	var hp: float = 1000.0
	var max_shield: float = 200.0
	var shield: float = 200.0
	var is_dead: bool = false
	func is_alive() -> bool:
		return not is_dead


class SelfScalingBoss extends StubBoss:
	var scaled_with: int = -1
	func apply_player_scaling(n: int) -> void:
		scaled_with = n
		max_hp = 777.0
		hp = 777.0


class RateBoss extends StubBoss:
	var rate: float = 2.0
	func get_spawn_rate_mult() -> float:
		return rate


class SelfReportBoss extends StubBoss:
	var is_boss: bool = true


class FakeWD extends Node:
	var spawned: Array = []
	var squads: Array = []
	var intensity: StringName = &""
	var tags_despawned: Array = []
	var boss_class: int = 0           # 0 StubBoss, 1 SelfScalingBoss, 2 return null, 3 RateBoss, 4 SelfReportBoss
	var offset: Vector3 = Vector3.ZERO   # where the "spawner" really puts the boss relative to pos
	func spawn_at(type: StringName, pos: Vector3, opts: Dictionary = {}) -> Node:
		if boss_class == 2:
			return null
		var b: StubBoss = SelfScalingBoss.new() if boss_class == 1 else (RateBoss.new() if boss_class == 3 else (SelfReportBoss.new() if boss_class == 4 else StubBoss.new()))
		b.enemy_type = type
		get_tree().root.add_child(b)
		b.global_position = pos + offset
		spawned.append({"type": type, "pos": pos, "opts": opts, "node": b})
		return b
	func spawn_squad(comp: Dictionary, near: Vector3, opts: Dictionary = {}) -> Array:
		squads.append({"comp": comp, "near": near, "opts": opts})
		return []
	func set_intensity(m: StringName) -> void:
		intensity = m
	func set_focus(_p: Vector3, _r: float) -> void:
		pass
	func despawn_tag(t: StringName) -> void:
		tags_despawned.append(t)
	func alive_count() -> int:
		return 0


class FakeMatch extends Node:
	var wave_director: Object = null
	var lines: Array = []
	var players: int = 3
	func announce(id: StringName, text: String) -> void:
		lines.append([id, text])
	func player_count() -> int:
		return players


var _sig: Dictionary = {}


func _initialize() -> void:
	_run.call_deferred()


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _enc(fm: FakeMatch, id: StringName, final: bool, mode: StringName, new_api: bool = false) -> Node:
	var e: Node = BossEnc.new()
	if new_api:
		e.setup(null, fm, id, Vector3(10, 0, 20), {"final": final, "mode": mode})
	else:
		e.setup(null, fm, id, {"display_name": "Test Boss", "arena": Vector3(10, 0, 20), "radius": 35.0}, final, mode)
	root.add_child(e)
	_sig[e] = []
	e.boss_defeated.connect(func(b: StringName) -> void: _sig[e].append("defeated:" + String(b)))
	e.failed.connect(func(b: StringName) -> void: _sig[e].append("failed:" + String(b)))
	e.wipe_retake.connect(func(b: StringName) -> void: _sig[e].append("retake:" + String(b)))
	return e


func _players(n: int) -> Array:
	var out: Array = []
	for i in range(n):
		out.append(Node3D.new())
	return out


func _run() -> void:
	var fm := FakeMatch.new()
	var wd := FakeWD.new()
	fm.wave_director = wd
	root.add_child(fm)
	root.add_child(wd)
	var ps: Array = _players(3)

	# A) spawn + scaling + defeat via EventBus signal
	var e: Node = _enc(fm, &"hydra_pump", false, &"full")
	e.start()
	check(wd.spawned.size() == 1 and wd.spawned[0]["type"] == &"hydra_pump", "boss spawned through wave_director.spawn_at")
	check(bool(wd.spawned[0]["opts"].get("boss", false)) and wd.spawned[0]["opts"].get("tag") == &"boss", "spawn opts {boss=true, tag=&boss}")
	check(wd.intensity == &"boss", "wave intensity set to boss")
	var b: StubBoss = wd.spawned[0]["node"]
	check(is_equal_approx(b.max_hp, 2350.0) and is_equal_approx(b.hp, 2350.0) and is_equal_approx(b.max_shield, 470.0), "3-player boss HP scaling x2.35 (max_hp=%.0f)" % b.max_hp)
	check(fm.lines.any(func(l: Array) -> bool: return String(l[1]) == "Boss engagement detected. Recommend dropping out now."), "announcer line 7")
	check(not fm.lines.any(func(l: Array) -> bool: return String(l[1]).begins_with("Final exam")), "no final-exam line for a mid-boss")
	check(e.get_display_text().begins_with("Defeat Test Boss"), "display text: " + e.get_display_text())
	var ring: Node = e.get_node_or_null("ArenaRing")
	check(ring != null and (ring as Node3D).visible, "arena ring visible while active")
	for i in range(300):
		e.host_tick(0.1, ps)
	check(wd.squads.size() >= 1, "boss add waves requested (%d)" % wd.squads.size())
	if wd.squads.size() > 0:
		var comp: Dictionary = wd.squads[0]["comp"]
		check(int(comp.get(&"scooter", 0)) == 8, "hydra adds scaled by boss_adds x1.6 (5 -> %d scooters)" % int(comp.get(&"scooter", 0)))
	var bus: Node = root.get_node_or_null("EventBus")
	if bus != null and bus.has_signal(&"boss_defeated"):
		bus.emit_signal(&"boss_defeated", &"hydra_pump")
		check(_sig[e].has("defeated:hydra_pump"), "defeat detected via EventBus.boss_defeated")
		check(e.is_done() and not (ring as Node3D).visible, "encounter done, ring hidden")
	else:
		check(false, "EventBus.boss_defeated exists")
	b.queue_free()

	# B) defeat via node death (is_alive()==false) + two-minute warning
	wd.boss_class = 0
	var e2: Node = _enc(fm, &"gridiron_juggernaut", false, &"full", true)
	e2.start()
	var b2: StubBoss = wd.spawned[wd.spawned.size() - 1]["node"]
	fm.lines.clear()
	for i in range(6010):
		e2.host_tick(0.1, ps)
	var warn_line := func(l: Array) -> bool: return String(l[1]) == "Two-minute warning. The robots have stopped pretending to be fair."
	var warn_at: float = e2.get_two_minute_warning_sec()
	check(is_equal_approx(warn_at, 960.0), "two-minute warning time scales with boss HP (3p: 600 x min(2.35,1.6) = %.0f s)" % warn_at)
	check(not fm.lines.any(warn_line), "no two-minute warning at 10 min for a 3-player (scaled) boss")
	for i in range(3600):
		e2.host_tick(0.1, ps)
	check(fm.lines.any(warn_line), "two-minute warning line at the scaled time (16 min)")
	check(e2.get_display_text().begins_with("Gridiron Juggernaut (") and e2.get_hud_title().length() <= 24, "new setup API resolves display name; long title shortened to <= 24: " + e2.get_display_text())
	b2.is_dead = true
	e2.host_tick(0.1, ps)
	check(_sig[e2].has("defeated:gridiron_juggernaut"), "defeat detected via boss node is_alive()==false")

	# C) defeat via tree_exited (the node reported dead before leaving)
	var e3: Node = _enc(fm, &"apollo_mech", false, &"full")
	e3.start()
	var b3: StubBoss = wd.spawned[wd.spawned.size() - 1]["node"]
	b3.is_dead = true
	b3.queue_free()
	await process_frame
	check(_sig[e3].has("defeated:apollo_mech"), "defeat detected via boss tree_exited (dead boss)")

	# C2) a LIVE boss that vanishes (kill plane / unstreamed despawn) is respawned, not a victory
	var e3b: Node = _enc(fm, &"apollo_mech", false, &"full")
	e3b.start()
	var n_before: int = wd.spawned.size()
	var b3b: StubBoss = wd.spawned[n_before - 1]["node"]
	b3b.hp = b3b.max_hp * 0.4
	b3b.shield = 0.0
	e3b.host_tick(0.1, ps)
	b3b.queue_free()
	await process_frame
	check(not _sig[e3b].has("defeated:apollo_mech") and e3b.is_active(), "vanished live boss is NOT counted as defeated")
	check(int(e3b.get("respawns")) == 1, "vanish counted as a respawn (%d)" % int(e3b.get("respawns")))
	e3b.host_tick(0.1, ps)
	check(wd.spawned.size() == n_before + 1, "replacement boss spawned via spawn_at (%d -> %d)" % [n_before, wd.spawned.size()])
	var b3c: StubBoss = wd.spawned[wd.spawned.size() - 1]["node"]
	check(absf(b3c.hp / b3c.max_hp - 0.4) < 0.01 and is_equal_approx(b3c.max_hp, 2350.0), "respawned boss keeps its HP fraction (%.0f / %.0f)" % [b3c.hp, b3c.max_hp])
	check(is_equal_approx(b3c.shield, 0.0), "respawned boss keeps its shield fraction (%.0f)" % b3c.shield)
	check(e3b.get("boss_node") == b3c, "encounter tracks the replacement boss")
	# same-frame path: queued for deletion, host_tick runs before tree_exited fires
	b3c.queue_free()
	e3b.host_tick(0.1, ps)
	check(not _sig[e3b].has("defeated:apollo_mech") and int(e3b.get("respawns")) == 2, "queued-for-deletion live boss -> respawn, not defeat")
	await process_frame
	e3b.host_tick(0.1, ps)
	check(wd.spawned.size() == n_before + 2 and int(e3b.get("respawns")) == 2, "second replacement spawned; late tree_exited of the old node ignored")
	# C3) hp <= 0 before leaving counts as a real defeat even without is_dead / the bus signal
	var b3d: StubBoss = wd.spawned[wd.spawned.size() - 1]["node"]
	b3d.hp = 0.0
	b3d.get_parent().remove_child(b3d)
	check(_sig[e3b].has("defeated:apollo_mech"), "boss with hp<=0 leaving the tree counts as defeated")
	b3d.free()

	# D) self-scaling boss uses apply_player_scaling
	wd.boss_class = 1
	var e4: Node = _enc(fm, &"phantom_elliott", false, &"full")
	e4.start()
	var b4: SelfScalingBoss = wd.spawned[wd.spawned.size() - 1]["node"]
	check(b4.scaled_with == 3 and is_equal_approx(b4.max_hp, 777.0), "boss with apply_player_scaling(players) is scaled by itself")

	# E) wipe rules: full -> retake (heal 50% of damage), second wipe -> failed
	wd.boss_class = 0
	var e5: Node = _enc(fm, &"union_mainframe", false, &"full")
	e5.start()
	var b5: StubBoss = wd.spawned[wd.spawned.size() - 1]["node"]
	b5.hp = b5.max_hp - 1000.0          # 1000 damage dealt to hp
	b5.shield = 0.0                     # all shield gone
	var mh: float = b5.max_hp
	var ms: float = b5.max_shield
	e5.on_squad_wiped()
	check(_sig[e5].has("retake:union_mainframe") and e5.is_active(), "first wipe on Full Semester -> Retake the Exam")
	check(is_equal_approx(b5.hp, mh - 500.0) and is_equal_approx(b5.shield, ms * 0.5), "retake heals 50%% of damage dealt (hp=%.0f, shield=%.0f)" % [b5.hp, b5.shield])
	e5.on_squad_wiped()
	check(_sig[e5].has("failed:union_mainframe") and e5.is_done(), "second wipe -> failed")

	# F) Dead Week: one retake like other modes, second wipe fails
	var e6: Node = _enc(fm, &"carillon_overlord", true, &"dead")
	fm.lines.clear()
	e6.start()
	check(fm.lines.any(func(l: Array) -> bool: return String(l[1]) == "Final exam begins at the Bell Tower. No calculators. Lots of lasers."), "final boss announcer line 13")
	e6.on_squad_wiped()
	check(_sig[e6].has("retake:carillon_overlord") and e6.is_active(), "Dead Week first wipe -> Retake the Exam")
	e6.on_squad_wiped()
	check(_sig[e6].has("failed:carillon_overlord") and e6.is_done(), "Dead Week second wipe -> failed")

	# F2) solo add waves are 0.75x
	var n_sq: int = wd.squads.size()
	var e9: Node = _enc(fm, &"hydra_pump", false, &"full")
	e9.start()
	var solo: Array = _players(1)
	for i in range(300):
		e9.host_tick(0.1, solo)
	if wd.squads.size() > n_sq:
		var sc: int = int(wd.squads[n_sq]["comp"].get(&"scooter", 0))
		var want: int = maxi(1, int(round(5.0 * Scaling.get_value(&"boss_adds", 1) * 0.75)))
		check(sc == want, "solo adds scaled x0.75 (%d scooters, want %d)" % [sc, want])
	else:
		check(false, "solo add wave requested")
	e9.cleanup()

	# G) net state round trip into a client-side instance
	var e7: Node = _enc(fm, &"carillon_overlord", true, &"full")
	e7.apply_net_state(e5.get_net_state())
	check(e7.retakes_used == 1 and e7.bstate == e5.bstate, "net state round trip")

	# H) spawn path returns nothing -> retries then placeholder boss (still defeatable)
	wd.boss_class = 2
	var e8: Node = _enc(fm, &"hydra_pump", false, &"full")
	e8.start()
	for i in range(80):
		e8.host_tick(0.1, ps)
	check(e8.boss_node != null and e8.used_fake, "no spawn result after retries -> placeholder boss")
	if e8.boss_node != null:
		var n_mesh: int = 0
		var has_lbl: bool = false
		for ch: Node in e8.boss_node.get_children():
			if ch is MeshInstance3D:
				n_mesh += 1
			elif ch is Label3D:
				has_lbl = true
		check(n_mesh >= 10 and has_lbl and e8.spawn_path == &"fake", "placeholder is a visible procedural mainframe (%d meshes, label %s)" % [n_mesh, str(has_lbl)])
		check((e8.boss_node as Node3D).global_position.is_equal_approx(e8.get_spawn_pos()), "placeholder stands at the spawn point")
		e8.boss_node.apply_damage(1.0e9)
		e8.host_tick(0.1, ps)
		check(_sig[e8].has("defeated:hydra_pump"), "placeholder boss defeat detected")

	# I) Carillon Overlord finale: P2 spawn-rate multiplier + Hail Purdue request on defeat
	wd.boss_class = 3
	var ec: Node = _enc(fm, &"carillon_overlord", true, &"full", true)
	ec.start()
	var rb: RateBoss = wd.spawned[wd.spawned.size() - 1]["node"]
	var base_n: int = wd.squads.size()
	var t: float = 0.0
	var t1: float = -1.0
	var t2: float = -1.0
	while t < 120.0 and t2 < 0.0:
		ec.host_tick(0.1, ps)
		t += 0.1
		if t1 < 0.0 and wd.squads.size() >= base_n + 1:
			t1 = t
		elif t1 >= 0.0 and wd.squads.size() >= base_n + 2:
			t2 = t
	var gap: float = t2 - t1
	check(t2 > 0.0 and absf(gap - 26.0 / 2.0) < 0.35, "spawn_rate_mult 2.0 halves the final add interval (gap %.1f s, want 13)" % gap)
	check(is_equal_approx(ec.spawn_rate_mult, 2.0), "spawn_rate_mult polled from boss.get_spawn_rate_mult()")
	rb.rate = 1.0
	var n_sq_before: int = wd.squads.size()
	for i in range(140):
		ec.host_tick(0.1, ps)
	check(wd.squads.size() == n_sq_before, "rate back to 1.0 -> no add within 14 s (interval 26 s)")
	check(not e._finale_music_done, "no finale music for a non-Carillon boss")
	rb.is_dead = true
	ec.host_tick(0.1, ps)
	check(_sig[ec].has("defeated:carillon_overlord") and ec._finale_music_done, "Carillon defeat -> finale music requested (used=%s)" % String(ec.finale_music_used))
	var ecl: Node = _enc(fm, &"carillon_overlord", true, &"full", true)
	ecl.apply_net_state({"st": ec.bstate, "t": ec.elapsed, "rt": 0, "r": 0.0})
	check(ecl._finale_music_done, "client instance requests finale music on net DEFEATED")

	# J) boss_spawned on the bus: EnemyBase-style bosses (is_boss) emit it themselves -> no duplicate
	var spawned_bus: Array = []
	if bus != null and bus.has_signal(&"boss_spawned"):
		var cb := func(a: Variant = null, b2v: Variant = null) -> void: spawned_bus.append(a)
		bus.connect(&"boss_spawned", cb)
		wd.boss_class = 0
		var ej: Node = _enc(fm, &"hydra_pump", false, &"full")
		ej.start()
		check(spawned_bus.size() == 1, "non-EnemyBase boss: BossEncounter emits boss_spawned once (%d)" % spawned_bus.size())
		wd.boss_class = 4
		var ek: Node = _enc(fm, &"hydra_pump", false, &"full")
		ek.start()
		check(spawned_bus.size() == 1, "is_boss boss: BossEncounter does not re-emit boss_spawned (%d)" % spawned_bus.size())
		bus.disconnect(&"boss_spawned", cb)
	else:
		check(false, "EventBus.boss_spawned exists")

	# K) arena: EnemyService's open-ground arena wins over Match's landmark point (Union Mainframe)
	wd.boss_class = 0
	var es: Node = root.get_node_or_null("EnemyService")
	if es == null and ResourceLoader.exists("res://entities/enemies/EnemyService.gd"):
		# In the game enemy_mount.gd adds EnemyService under the world (not an autoload); mimic that.
		var es_scr: Script = load("res://entities/enemies/EnemyService.gd")
		if es_scr != null:
			es = es_scr.new()
			var holder := Node3D.new()
			holder.name = "FakeWorld"
			root.add_child(holder)
			holder.add_child(es)
	var eu: Node = BossEnc.new()
	eu.setup(null, fm, &"union_mainframe", Vector3(260, 0, 286), {"final": false, "mode": &"full"})
	root.add_child(eu)
	if es != null and es.has_method(&"get_arena"):
		var ea: Dictionary = es.call(&"get_arena", &"union_mainframe")
		var ec2: Vector3 = ea.get("center", Vector3.ZERO)
		check(Vector2(eu.arena.x - ec2.x, eu.arena.z - ec2.z).length() < 0.5, "union_mainframe arena = EnemyService arena %s (got %s, src %s)" % [str(ec2), str(eu.arena), String(eu.arena_source)])
		check(is_equal_approx(eu.get_arena_radius(), float(ea.get("radius", 0.0))), "arena radius from EnemyService (%.0f)" % eu.get_arena_radius())
	else:
		check(false, "EnemyService (group enemy_service) with get_arena available")
	check(eu.get_arena() == eu.arena and eu.landmark_pos.distance_to(Vector3(260, eu.landmark_pos.y, 286)) < 0.01, "get_arena() exposed; landmark kept")
	eu.start()
	var ub: StubBoss = wd.spawned[wd.spawned.size() - 1]["node"]
	check((wd.spawned[wd.spawned.size() - 1]["pos"] as Vector3).is_equal_approx(eu.get_spawn_pos()), "boss spawned at the EnemyService spawn point")
	var ux: Variant = (wd.spawned[wd.spawned.size() - 1]["opts"] as Dictionary).get("x")
	check(ux is Dictionary and (ux as Dictionary).get("arena_center") == eu.arena, "spawn opts carry x.arena_center (no EnemyService relocation)")
	check(eu.spawn_path == &"spawn_at", "spawn path recorded (%s)" % String(eu.spawn_path))
	check((eu.get_net_state().get("a") as Vector3) == eu.arena, "net state carries the arena")
	ub.is_dead = true
	eu.host_tick(0.1, ps)

	# L) a spawner that puts the boss far from our arena -> arena (ring/marker) re-centres on the boss
	wd.offset = Vector3(120, 0, -90)
	var ef: Node = BossEnc.new()
	ef.setup(null, fm, &"test_far_boss", Vector3(-500, 0, 500), {"final": false, "mode": &"full"})
	root.add_child(ef)
	ef.start()
	var fb2: StubBoss = wd.spawned[wd.spawned.size() - 1]["node"]
	check(Vector2(ef.arena.x - fb2.global_position.x, ef.arena.z - fb2.global_position.z).length() < 0.5, "arena re-centred on the far-spawned boss (%s vs %s)" % [str(ef.arena), str(fb2.global_position)])
	check(ef.arena_source == &"boss_position", "arena source boss_position")
	var ring2: Node3D = null
	for ch: Node in ef.get_children():
		if ch is Node3D and not ch.is_queued_for_deletion():
			ring2 = ch
	check(ring2 != null and ring2.visible, "ring rebuilt at the new arena")
	var efc: Node = BossEnc.new()
	efc.setup(null, fm, &"test_far_boss", Vector3(-500, 0, 500), {"final": false, "mode": &"full"})
	root.add_child(efc)
	efc.apply_net_state(ef.get_net_state())
	check(efc.arena.distance_to(ef.arena) < 0.01, "client picks up the re-centred arena from net state")
	wd.offset = Vector3.ZERO
	fb2.is_dead = true
	ef.host_tick(0.1, ps)

	print("boss: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
