extends SceneTree
## Headless: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_objectives.gd
## Drives every objective type to completion with fake players / fake Match (no WaveDirector),
## then again with a fake WaveDirector, plus reset_for_wipe and net-state round trips.

const SectorDefs := preload("res://gameplay/match/SectorDefs.gd")
const Sector := preload("res://gameplay/match/Sector.gd")
const ObjectiveFactory := preload("res://gameplay/match/ObjectiveFactory.gd")
const HoldZone := preload("res://gameplay/match/objectives/HoldZoneObjective.gd")
const HackSentry := preload("res://gameplay/match/objectives/HackSentryObjective.gd")
const FixConstruction := preload("res://gameplay/match/objectives/FixConstructionObjective.gd")
const SquirrelRescue := preload("res://gameplay/match/objectives/SquirrelRescueObjective.gd")

const DT: float = 0.1


class FakePlayer extends Node3D:
	var peer_id: int = 1
	var life_state: int = 0


class FakeEnemy extends Node3D:
	var hp_ratio: float = 1.0
	var faction: StringName = &"enemy"
	var stunned: bool = false
	var flipped_for: float = 0.0
	var damage_taken: float = 0.0

	func is_alive() -> bool:
		return hp_ratio > 0.0

	func get_hp_ratio() -> float:
		return hp_ratio

	func is_emp_stunned() -> bool:
		return stunned

	func set_faction(f: StringName, sec: float) -> void:
		faction = f
		flipped_for = sec

	func apply_damage(amount: float, _a: Variant = null, _b: Variant = null, _c: Variant = null) -> void:
		damage_taken += amount


class FakeWD extends Node:
	var squads: Array = []
	var spawned: Array = []
	var despawned: Array = []
	var ret_empty: bool = false

	func spawn_squad(comp: Dictionary, near: Vector3, opts: Dictionary = {}) -> Array:
		squads.append([comp, near, opts])
		return [] if ret_empty else [comp]

	func spawn_at(type: StringName, pos: Vector3, _opts: Dictionary = {}) -> Node:
		var e := FakeEnemy.new()
		e.name = "fake_%s_%d" % [type, spawned.size()]
		e.position = pos
		(Engine.get_main_loop() as SceneTree).root.add_child(e)
		spawned.append(e)
		return e

	func despawn_tag(tag: StringName) -> void:
		despawned.append(tag)


class FakeMatch extends Node:
	var bb: Array = []
	var lines: Array = []
	var wave_director: Variant = null
	var world: Variant = null
	var pc: int = 2

	func add_bb(peer: int, amount: int, reason: StringName) -> void:
		bb.append([peer, amount, reason])

	func announce(id: StringName, text: String) -> void:
		lines.append([id, text])

	func player_count() -> int:
		return pc


var fails: int = 0
var passes: int = 0
var fm: FakeMatch = null


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
	else:
		fails += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	# root is not "ready" during _initialize, so children wouldn't get _ready(); run on the first frame.
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	fm = FakeMatch.new()
	fm.name = "Match"
	root.add_child(fm)
	test_factory()
	test_hold_zone()
	test_hack_sentry_no_wd()
	test_hack_sentry_with_wd()
	test_fix_construction()
	test_squirrel_rescue()
	test_sector_flow()
	test_sector_net()
	print("--- test_objectives: %d passed, %d failed" % [passes, fails])
	if fails == 0:
		print("PASS: test_objectives")
	quit(1 if fails > 0 else 0)


# ---- helpers -------------------------------------------------------------------
func mk_player(peer: int, pos: Vector3, life: int = 0) -> FakePlayer:
	var p := FakePlayer.new()
	p.peer_id = peer
	p.life_state = life
	p.name = str(peer)
	p.position = pos
	root.add_child(p)
	p.add_to_group(&"player")
	return p


func mk_obj(scr: Script, id: String, type: StringName, anchor: Vector3, params: Dictionary, add: bool = true) -> Node:
	var o: Node = scr.new()
	o.setup(StringName(id), type, &"T", anchor, params)
	o.match_node = fm
	if add:
		root.add_child(o)
	return o


func tick(o: Node, secs: float, players: Array) -> void:
	var n: int = int(round(secs / DT))
	for i: int in range(n):
		o.host_tick(DT, players)


func free_all(nodes: Array) -> void:
	for n: Variant in nodes:
		if n is Node and is_instance_valid(n):
			(n as Node).free()


func _billboard_labels(n: Node, out: Array) -> void:
	for c: Node in n.get_children():
		if c is Label3D and (c as Label3D).billboard != BaseMaterial3D.BILLBOARD_DISABLED and c.name != &"CoreTag":
			out.append(c)
		_billboard_labels(c, out)


## Readability rules from the Vulkan capture review: one floating label per prop
## (title + 1 status line), HUD text <= 2 lines with a <= 40 char second line,
## interaction prompts <= 32 chars.
func check_text_rules(o: Node, tag: String) -> void:
	var labels: Array = []
	_billboard_labels(o, labels)
	check(labels.size() == 1, "%s: exactly one floating label (got %d)" % [tag, labels.size()])
	if labels.size() >= 1:
		var lt: PackedStringArray = (labels[0] as Label3D).text.split("\n")
		check(lt.size() == 2, "%s: label is title + 1 status line ('%s')" % [tag, (labels[0] as Label3D).text.c_escape()])
		check(lt[0].length() <= 24, "%s: label title <= 24 chars ('%s')" % [tag, lt[0]])
		var lb: Label3D = labels[0]
		check(lb.fixed_size and lb.pixel_size <= 0.002 and lb.no_depth_test, "%s: label is fixed-size (px %.4f), no depth test" % [tag, lb.pixel_size])
		check(lb.position.y <= 4.5, "%s: label sits low over the prop (y %.1f)" % [tag, lb.position.y])
		check(o.sign_alpha_for_distance(2.0) == 0.0 and o.sign_alpha_for_distance(6.0) == 1.0, "%s: label hidden < 3 m, full by 5 m" % tag)
		var mid: float = o.sign_alpha_for_distance(17.0)
		check(o.sign_alpha_for_distance(14.0) == 1.0 and mid > 0.0 and mid < 1.0 and o.sign_alpha_for_distance(21.0) == 0.0, "%s: label fades 14->20 m, hidden beyond" % tag)
		check(o.is_active() == (o.sign_gate_alpha() == 1.0), "%s: label gate follows active state" % tag)
	var dt: PackedStringArray = o.get_display_text().split("\n")
	check(dt.size() <= 2, "%s: display text <= 2 lines" % tag)
	if dt.size() == 2:
		check(dt[1].length() <= 40, "%s: display line 2 <= 40 chars ('%s' = %d)" % [tag, dt[1], dt[1].length()])
	for ip: Variant in o.get_interact_points():
		var pr: String = str((ip as Dictionary).get("prompt", ""))
		check(pr.length() <= 32, "%s: prompt <= 32 chars ('%s')" % [tag, pr])
	# the prop sign is the ONE floating label: the 3D markers for this objective carry no text
	var mm_scr: Script = load("res://gameplay/match/MarkerManager.gd")
	if mm_scr != null:
		var marks: Array = []
		mm_scr._append_objective_points(marks, o)
		var texted: int = 0
		for mk: Dictionary in marks:
			if not str(mk.get("label", "")).is_empty():
				texted += 1
		check(marks.size() >= 1 and texted == 0, "%s: %d markers, none with a duplicate floating label (%d)" % [tag, marks.size(), texted])


func roundtrip(src: Node, scr: Script, id: String, type: StringName, anchor: Vector3, params: Dictionary) -> Node:
	var dst: Node = mk_obj(scr, id, type, anchor, params)
	dst.apply_net_state(src.get_net_state())
	check(dst.obj_state == src.obj_state, "%s net: state %d == %d" % [type, dst.obj_state, src.obj_state])
	check(is_equal_approx(dst.progress, src.progress), "%s net: progress %.3f == %.3f" % [type, dst.progress, src.progress])
	check(dst.get_display_text() == src.get_display_text(), "%s net: text '%s' == '%s'" % [type, dst.get_display_text(), src.get_display_text()])
	return dst


# ---- tests ---------------------------------------------------------------------
func test_factory() -> void:
	for t: StringName in [&"hack_sentry", &"fix_construction", &"squirrel_rescue", &"hold_zone", &"escort_train"]:
		var o: Node = ObjectiveFactory.create(t, StringName("f_" + String(t)), &"S3", Vector3(1, 0, 2), {"label": "x"})
		check(o != null, "factory creates %s" % t)
		check(o.objective_type == t, "factory %s type kept (got %s)" % [t, o.objective_type])
		check(String(o.name) == "f_" + String(t), "factory sets name")
		check(o.anchor == Vector3(1, 0, 2), "factory sets anchor")
		o.free()
	var fb: Node = ObjectiveFactory.create(&"definitely_not_a_type", &"fb", &"S1", Vector3.ZERO, {})
	check(fb.objective_type == &"hold_zone", "unknown type falls back to hold_zone")
	check(str(fb.params.get("fallback_from", "")) == "definitely_not_a_type", "fallback recorded")
	fb.free()
	print("escort script available: ", ObjectiveFactory.has_type(&"escort_train"))


func test_hold_zone() -> void:
	var hz: Node = mk_obj(HoldZone, "hz1", &"hold_zone", Vector3(100, 0, 100), {"label": "Meredith courtyard defense", "duration": 10.0})
	var done: Array = []
	hz.completed.connect(func(o: Node) -> void: done.append(o))
	check(hz.get_wave_pressure() >= 1.39, "hold pressure 1.4")
	hz.activate()
	var p_in := mk_player(1, Vector3(103, 0, 100))
	var p_far := mk_player(2, Vector3(200, 0, 100))
	var p_down := mk_player(3, Vector3(100, 0, 101), 1)
	tick(hz, 3.0, [p_far, p_down])
	check(hz.progress == 0.0, "hold: no progress without alive players inside (downed doesn't count)")
	tick(hz, 5.0, [p_in, p_far])
	check(absf(hz.progress - 0.5) < 0.02, "hold: 5 s of 10 s -> 0.5 (got %.3f)" % hz.progress)
	tick(hz, 4.0, [p_far])
	check(absf(hz.progress - 0.46) < 0.01, "hold: decays at 10%% of fill rate when empty (got %.3f)" % hz.progress)
	# contested: 5 enemies vs 1 player (margin 4 for a 2-player squad)
	var enemies: Array = []
	for i: int in range(5):
		var e := FakeEnemy.new()
		e.position = Vector3(100 + i, 0, 98)
		root.add_child(e)
		e.add_to_group(&"enemies")
		enemies.append(e)
	var before: float = hz.progress
	tick(hz, 3.0, [p_in])
	check(hz.contested, "hold: contested with 5 enemies vs 1 player")
	check(is_equal_approx(hz.progress, before), "hold: paused while contested")
	check(hz.get_display_text().contains("CONTESTED"), "hold: text says contested")
	check_text_rules(hz, "hold(contested)")
	check(hz.get_sign_status().contains("HOLD ") and hz.get_sign_status().ends_with("%"), "hold: world status says 'HOLD n%%' ('%s')" % hz.get_sign_status())
	enemies[0].hp_ratio = 0.0     # dead enemy no longer counts -> 4 vs 1 = margin 3 < 4 -> not contested
	tick(hz, 0.5, [p_in])
	check(not hz.contested, "hold: dead enemies don't count")
	free_all(enemies)
	tick(hz, 7.0, [p_in])
	check(hz.is_complete(), "hold: completes (progress %.3f)" % hz.progress)
	check(hz.sign_gate_alpha() > 0.0, "hold: done text flashes right after completion")
	hz._sign_done_ms = Time.get_ticks_msec() - 4500
	check(hz.sign_gate_alpha() == 0.0, "hold: done label hidden after the 4 s flash")
	check(done.size() == 1, "hold: completed emitted once")
	var hz2: Node = roundtrip(hz, HoldZone, "hz1b", &"hold_zone", Vector3(100, 0, 100), {"label": "Meredith courtyard defense", "duration": 10.0})
	# reset_for_wipe semantics
	var hz3: Node = mk_obj(HoldZone, "hz3", &"hold_zone", Vector3(0, 0, 0), {"duration": 10.0})
	hz3.activate()
	tick(hz3, 4.0, [mk_player(4, Vector3(1, 0, 0))])
	var mid: float = hz3.progress
	var hz4: Node = roundtrip(hz3, HoldZone, "hz4", &"hold_zone", Vector3(0, 0, 0), {"duration": 10.0})
	hz3.reset_progress()
	check(mid > 0.3 and hz3.progress == 0.0 and hz3.is_active(), "hold: reset_progress zeroes and stays active")
	check(int(hz.params.get("duration", 0)) == 10, "hold: duration param kept")
	var hzd: Node = mk_obj(HoldZone, "hzd", &"hold_zone", Vector3.ZERO, {})
	check(is_equal_approx(hzd.duration, 60.0), "hold: default duration 60")
	check(not hzd.is_active() and hzd.sign_gate_alpha() == 0.0, "hold: inactive objective's label stays hidden")
	check(HoldZone.contest_margin(2) == 4 and HoldZone.contest_margin(3) == 3, "hold: contest margin 4 (1-2p) / 3 (3+p)")
	free_all([hz, hz2, hz3, hz4, hzd, p_in, p_far, p_down])
	for n: Node in root.get_children():
		if n is FakePlayer:
			n.free()


func test_hack_sentry_no_wd() -> void:
	fm.lines.clear()
	var hs: Node = mk_obj(HackSentry, "hs1", &"hack_sentry", Vector3(0, 0, 0), {"label": "WALC turnstiles"})
	hs.activate()
	var p := mk_player(1, Vector3(2, 0, 0))
	var p_far := mk_player(2, Vector3(10, 0, 0))
	check(hs.get_interact_points().size() == 1, "hack: one interact point")
	check(str(hs.get_interact_points()[0].prompt) == "Hold [E] Approve Duo push", "hack: prompt text ('%s')" % str(hs.get_interact_points()[0].prompt))
	check_text_rules(hs, "hack(healthy)")
	check(hs.get_display_text().contains("\nTip:"), "hack: tip on display line 2")
	check(is_equal_approx(hs.required_time(), 14.0), "hack: healthy sentry needs 14 s")
	hs.on_interact_hold(2, 0, true)       # holder out of range -> nothing
	tick(hs, 2.0, [p, p_far])
	check(hs.progress == 0.0, "hack: out-of-range holder makes no progress")
	hs.on_interact_hold(2, 0, false)
	hs.on_interact_hold(1, 0, true)
	tick(hs, 4.0, [p, p_far])
	check(absf(hs.progress - 4.0 / 14.0) < 0.02, "hack: 4 s of 14 s -> 0.286 (got %.3f)" % hs.progress)
	hs.on_interact_hold(1, 0, false)
	tick(hs, 1.0, [p])
	check(absf(hs.progress - (4.0 / 14.0 - 0.08)) < 0.02, "hack: releasing decays 8%%/s (got %.3f)" % hs.progress)
	# soften the terminal prop by shooting it (no real sentry without a WaveDirector)
	var body: Node = hs.get_node("DuoTerminal")
	check(body.collision_layer == 144, "hack: terminal on DYNAMIC_PROPS|INTERACT_HACK")
	body.apply_damage(250.0, &"bullet", null, Vector3.ZERO)
	tick(hs, DT, [p])
	check(hs.softened, "hack: prop below 50%% softens (hp %.0f/%.0f)" % [hs.prop_hp, hs.prop_max_hp])
	check(is_equal_approx(hs.required_time(), 7.0), "hack: softened needs 7 s")
	hs.on_interact_hold(1, 0, true)
	tick(hs, 4.0, [p])
	check(not hs.is_complete(), "hack: softened hold not done after 4 s (progress %.3f)" % hs.progress)
	tick(hs, 2.0, [p])
	check(hs.is_complete(), "hack: completes after softened hold (progress %.3f)" % hs.progress)
	var said_done: bool = false
	var said_start: bool = false
	for l: Array in fm.lines:
		if str(l[1]).contains("Push sent to your device"):
			said_done = true
		if StringName(l[0]) == &"ann_objective_hack":
			said_start = true
	check(said_start and not said_done, "hack: only the start line is announced (Match announces completion)")
	check(hs.friendly_left > 29.0, "hack: friendly for 30 s")
	check(hs.get_interact_points().is_empty(), "hack: no interact after completion")
	var hs2: Node = roundtrip(hs, HackSentry, "hs1b", &"hack_sentry", Vector3(0, 0, 0), {"label": "WALC turnstiles"})
	check(hs2.softened and hs2.friendly_left > 29.0, "hack net: softened+friendly mirrored")
	# reset
	var hs3: Node = mk_obj(HackSentry, "hs3", &"hack_sentry", Vector3(50, 0, 0), {})
	hs3.activate()
	var p3 := mk_player(3, Vector3(51, 0, 0))
	hs3.on_interact_hold(3, 0, true)
	tick(hs3, 2.0, [p3])
	hs3.reset_progress()
	check(hs3.progress == 0.0 and hs3.holders.is_empty(), "hack: reset clears progress + holders")
	# two holders go faster (1.5x)
	var p4 := mk_player(4, Vector3(49, 0, 0))
	hs3.on_interact_hold(3, 0, true)
	hs3.on_interact_hold(4, 0, true)
	tick(hs3, 2.0, [p3, p4])
	check(absf(hs3.progress - 3.0 / 14.0) < 0.02, "hack: 2 holders = 1.5x (got %.3f)" % hs3.progress)
	hs3.on_peer_left(4)
	check(not hs3.holders.has(4) and hs3.holders.has(3), "hack: on_peer_left drops only that peer's hold")
	free_all([hs, hs2, hs3, p, p_far, p3, p4])


func test_hack_sentry_with_wd() -> void:
	var wd := FakeWD.new()
	root.add_child(wd)
	fm.wave_director = wd
	var hs: Node = mk_obj(HackSentry, "hs_wd", &"hack_sentry", Vector3(0, 0, 0), {})
	hs.activate()
	check(wd.spawned.size() == 1, "hack+wd: real sentry spawned via spawn_at")
	var p := mk_player(1, Vector3(1, 0, 1))
	tick(hs, 2.5, [p])
	check(wd.squads.size() >= 1, "hack+wd: guard squad requested")
	var sentry: FakeEnemy = wd.spawned[0]
	check(not hs.softened, "hack+wd: healthy real sentry -> not softened")
	sentry.stunned = true
	tick(hs, DT, [p])
	check(hs.softened, "hack+wd: EMP-stunned sentry softens")
	sentry.stunned = false
	sentry.hp_ratio = 0.4
	tick(hs, DT, [p])
	check(hs.softened, "hack+wd: <50%% HP softens")
	hs.on_interact_hold(1, 0, true)
	tick(hs, 7.6, [p])
	check(hs.is_complete(), "hack+wd: complete")
	check(sentry.faction == &"player" and sentry.flipped_for >= 30.0, "hack+wd: sentry flipped to player side for 30 s")
	tick(hs, 25.0, [p])
	check(wd.squads.size() <= 2, "hack+wd: no more guards after completion")
	hs.cleanup()
	check(wd.despawned.has(&"hack_sentry"), "hack+wd: cleanup despawns tag")
	fm.wave_director = null
	free_all([hs, p, sentry, wd])


func test_fix_construction() -> void:
	var wd := FakeWD.new()
	root.add_child(wd)
	fm.wave_director = wd
	fm.pc = 2
	var fc: Node = mk_obj(FixConstruction, "fc1", &"fix_construction", Vector3(10, 0, 10), {"label": "State St construction"})
	var bodies: Array = []
	for c: Node in fc.get_children():
		if c is StaticBody3D:
			bodies.append(c)
	check(bodies.size() == 5, "fix: 5 barrel spawners")
	for b: Node3D in bodies:
		var d: float = Vector2(b.position.x, b.position.z).length()
		check(d >= 9.99 and d <= 30.01, "fix: spawner %.1f m from anchor in [10,30]" % d)
		check(b.collision_layer == 144, "fix: spawner layers DYNAMIC_PROPS|INTERACT_HACK")
		check(b.has_method(&"apply_damage"), "fix: spawner has apply_damage")
	fc.activate()
	check(is_equal_approx(fc.max_hp, 540.0), "fix: 400 HP x 1.35 for 2 players (got %.0f)" % fc.max_hp)
	check_text_rules(fc, "fix")
	tick(fc, 13.0, [])
	check(wd.squads.size() >= 5, "fix: each live spawner sends a pack (%d squads)" % wd.squads.size())
	var comp: Dictionary = wd.squads[0][0]
	check(comp.has(&"scooter") or comp.has(&"delivery_bot"), "fix: packs are scooters/delivery bots")
	var o0: Dictionary = wd.squads[0][2]
	check(is_equal_approx(float(o0.get("min_dist", 0)), 10.0) and is_equal_approx(float(o0.get("max_dist", 0)), 18.0) and o0.get("visible_ok", true) == false,
		"fix: packs spawn hidden on a 10-18 m ring (%s)" % str(o0))
	# fallback: when nothing hidden is found, retry with visible_ok=true
	var fc_fb: Node = mk_obj(FixConstruction, "fc_fb", &"fix_construction", Vector3(80, 0, 0), {})
	fc_fb.activate()
	var n0: int = wd.squads.size()
	wd.ret_empty = true
	tick(fc_fb, 3.0 + DT, [])
	wd.ret_empty = false
	var fb_ok: bool = wd.squads.size() - n0 == 2 and wd.squads[n0][2].get("visible_ok") == false and wd.squads[n0 + 1][2].get("visible_ok") == true
	check(fb_ok, "fix: falls back to visible spawn when hidden spawn fails (%d calls)" % (wd.squads.size() - n0))
	fc_fb.cleanup()
	free_all([fc_fb])
	bodies[0].apply_damage(300.0, &"bullet", null, Vector3.ZERO)
	check(fc.destroyed == 0 and fc.progress == 0.0, "fix: partial damage doesn't destroy")
	bodies[0].apply_damage(300.0, &"bullet", null, Vector3.ZERO)
	check(fc.destroyed == 1 and absf(fc.progress - 0.2) < 0.001, "fix: 1/5 destroyed -> 0.2")
	check(bodies[0].collision_layer == 0, "fix: destroyed spawner loses collision")
	bodies[1].apply_damage(9999.0, &"explosive", null, Vector3.ZERO)
	var fc_net: Node = roundtrip(fc, FixConstruction, "fc1", &"fix_construction", Vector3(10, 0, 10), {"label": "State St construction"})
	check(fc_net.destroyed == 2, "fix net: destroyed count mirrored (%d)" % fc_net.destroyed)
	var n_before: int = wd.squads.size()
	wd.squads.clear()
	tick(fc, 18.0, [])
	check(wd.squads.size() == 3, "fix: only 3 live spawners keep spawning (%d)" % wd.squads.size())
	# wipe reset: all barrels come back
	var fc_r: Node = mk_obj(FixConstruction, "fc_r", &"fix_construction", Vector3(-50, 0, 0), {})
	fc_r.activate()
	fc_r.damage_spawner(0, 99999.0)
	check(fc_r.destroyed == 1, "fix reset: 1 destroyed")
	fc_r.reset_progress()
	check(fc_r.destroyed == 0 and fc_r.progress == 0.0 and fc_r.is_spawner_alive(0), "fix reset: barrels restored")
	for i: int in range(2, 5):
		bodies[i].apply_damage(9999.0, &"bullet", null, Vector3.ZERO)
	check(fc.is_complete(), "fix: completes at 5/5")
	check(n_before >= 5, "fix: spawns happened")
	fm.wave_director = null
	free_all([fc, fc_net, fc_r, wd])


func test_squirrel_rescue() -> void:
	fm.bb.clear()
	var sq: Node = mk_obj(SquirrelRescue, "sq1", &"squirrel_rescue", Vector3(0, 0, 0), {"label": "Memorial Mall"})
	sq.activate()
	check_text_rules(sq, "squirrel")
	var tags: int = 0
	for cn: Node in sq.find_children("CoreTag", "Label3D", true, false):
		tags += 1
	check(tags == 6 and sq.core_tag_alpha(10.0) == 1.0 and sq.core_tag_alpha(26.0) == 0.0, "squirrel: 6 tiny core tags, visible <= 25 m (%d)" % tags)
	for i: int in range(6):
		var o: Vector2 = sq.core_xz[i]
		check(o.length() >= 7.99 and o.length() <= 40.01, "squirrel: core %d at %.1f m in [8,40]" % [i, o.length()])
	var p := mk_player(7, Vector3(0, 0, 0))
	for i: int in range(6):
		var target: Vector3 = sq.core_world_pos(i)
		p.position = Vector3(target.x + 0.5, 0, target.z)
		tick(sq, DT, [p])
		check(bool(sq.collected[i]), "squirrel: core %d picked up at 0.5 m" % i)
	check(sq.is_complete(), "squirrel: complete after 6 pickups")
	check(fm.bb.size() == 6, "squirrel: 6 BB payouts (%d)" % fm.bb.size())
	var extra_ann: bool = false
	for l: Array in fm.lines:
		if str(l[1]).contains("Squirrel core secured") or str(l[1]).contains("Every squirrel accounted"):
			extra_ann = true
	check(not extra_ann, "squirrel: no pickup/completion announces (Match announces centrally)")
	check(is_equal_approx(SquirrelRescue.flee_speed_for(0), 3.5) and is_equal_approx(SquirrelRescue.flee_speed_for(3), 3.5)
		and is_equal_approx(SquirrelRescue.flee_speed_for(4), 4.5) and is_equal_approx(SquirrelRescue.flee_speed_for(5), 4.5),
		"squirrel: flee 3.5 m/s, last 2 cores skittish at 4.5")
	var ok_pay: bool = true
	for e: Array in fm.bb:
		if e[0] != 7 or e[1] != 25 or e[2] != &"squirrel":
			ok_pay = false
	check(ok_pay, "squirrel: each payout is add_bb(7, 25, &squirrel)")
	var sq_net: Node = roundtrip(sq, SquirrelRescue, "sq1", &"squirrel_rescue", Vector3(0, 0, 0), {"label": "Memorial Mall"})
	check(sq_net.collected_count == 6, "squirrel net: collected mirrored")
	# fleeing + leash
	var sq2: Node = mk_obj(SquirrelRescue, "sq2", &"squirrel_rescue", Vector3(500, 0, 0), {})
	sq2.activate()
	var c0: Vector3 = sq2.core_world_pos(0)
	var dir: Vector2 = (sq2.core_xz[0] as Vector2).normalized()
	var chaser := mk_player(8, Vector3(c0.x - dir.x * 5.0, 0, c0.z - dir.y * 5.0))
	var start_d: float = (sq2.core_xz[0] as Vector2).length()
	tick(sq2, 1.0, [chaser])
	var moved: float = (sq2.core_xz[0] as Vector2).length() - start_d
	check(moved > 1.0 or start_d > 43.0, "squirrel: core flees from a player within 8 m (moved %.2f)" % moved)
	var mid_state: Dictionary = sq2.get_net_state()
	tick(sq2, 60.0, [chaser])
	check((sq2.core_xz[0] as Vector2).length() <= 45.01, "squirrel: leash 45 m (%.1f)" % (sq2.core_xz[0] as Vector2).length())
	check(not bool(sq2.collected[0]), "squirrel: fleeing core not auto-collected at 5 m")
	var sq3: Node = mk_obj(SquirrelRescue, "sq2", &"squirrel_rescue", Vector3(500, 0, 0), {})
	sq3.apply_net_state(mid_state)
	check((sq3.core_xz[0] as Vector2).distance_to(Vector2(mid_state.xz[0], mid_state.xz[1])) < 0.02, "squirrel net: core positions mirrored")
	# reset: cores respawn, BB kept
	var near: Vector3 = sq2.core_world_pos(1)
	chaser.position = Vector3(near.x, 0, near.z)
	tick(sq2, DT, [chaser])
	check(sq2.collected_count == 1, "squirrel reset: one collected first")
	var bb_before: int = fm.bb.size()
	sq2.reset_progress()
	check(sq2.collected_count == 0 and not bool(sq2.collected[1]) and sq2.progress == 0.0, "squirrel reset: cores respawn")
	check(fm.bb.size() == bb_before, "squirrel reset: no refunds")
	free_all([sq, sq_net, sq2, sq3, p, chaser])


func _drive_active(sec: Node, players: Array) -> void:
	var a: Node = sec.get_active_objective()
	if a == null:
		return
	match a.objective_type:
		&"hold_zone":
			var hp: Node3D = players[0]
			hp.position = a.anchor + Vector3(1, 0, 0)
			for i: int in range(1200):
				if a.is_complete():
					break
				sec.host_tick(DT, players)
		&"hack_sentry":
			var pp: Node3D = players[0]
			pp.position = a.anchor + Vector3(1, 0, 0)
			a.on_interact_hold(players[0].peer_id, 0, true)
			for i: int in range(200):
				if a.is_complete():
					break
				sec.host_tick(DT, players)
		&"fix_construction":
			for i: int in range(5):
				a.damage_spawner(i, 99999.0)
		&"squirrel_rescue":
			var sp: Node3D = players[0]
			for i: int in range(6):
				var t: Vector3 = a.core_world_pos(i)
				sp.position = t
				sec.host_tick(DT, players)
		_:
			a.complete()


func test_sector_flow() -> void:
	var sec: Node = Sector.new()
	sec.match_node = fm
	var seed_v: int = hash([1234, &"S5"])
	sec.setup(SectorDefs.get_def(&"S5"), seed_v)
	check(String(sec.name) == "Sector_S5", "sector: node name Sector_S5")
	root.add_child(sec)
	check(sec.get_state() == &"locked" and sec.get_progress() == 0.0, "sector: starts locked")
	var completed: Array = []
	var liberated: Array = []
	var states: Array = []
	sec.objective_completed.connect(func(o: Node) -> void: completed.append(o))
	sec.sector_liberated.connect(func(s: Node) -> void: liberated.append(s))
	sec.state_changed.connect(func(_s: Node, st: StringName, _p: float) -> void: states.append(st))
	sec.start()
	check(sec.get_state() == &"contested", "sector: contested after start")
	check(sec.objectives.size() == 3 and sec.get_objectives().size() == 3, "sector: 3 objectives built")
	check(sec.objectives[0].is_active() and not sec.objectives[1].is_active() and not sec.objectives[2].is_active(), "sector: only first objective active")
	check(sec.get_objective_text().begins_with("Objective 1/3: "), "sector: text '%s'" % sec.get_objective_text())
	check(String(sec.objectives[2].params.get("label", "")).contains("Meredith"), "sector: S5 finale (Meredith) is objective 3")
	check(sec.get_boundary_vertex_count() > 100, "sector: boundary mesh built (%d verts)" % sec.get_boundary_vertex_count())
	var bnd: Node3D = sec.get_node_or_null("Boundary")
	check(bnd != null and bnd.visible, "sector: boundary visible while contested")
	var bm: StandardMaterial3D = sec.get_boundary_material()
	check(bm != null and bm.distance_fade_mode == BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA and bm.distance_fade_max_distance < bm.distance_fade_min_distance and bm.distance_fade_max_distance >= 70.0, "sector: boundary fades out with distance (visible <= ~75 m)")
	check(bm != null and bm.emission_energy_multiplier >= 2.0 and is_equal_approx(sec.STRIP_H, 2.5), "sector: boundary 2.5 m tall, strong emission")
	check(sec.get_boundary_surface_count() == 2, "sector: boundary has edge band + gradient curtain layers")
	check(sec.contains_xz(Vector2(-782, 104)) and not sec.contains_xz(Vector2(0, 0)), "sector: contains_xz")
	var pl := mk_player(1, Vector3(-780, 0, 100))
	var players: Array = [pl]
	# reset_for_wipe only touches the active objective
	_drive_active(sec, players)
	check(completed.size() == 1 and sec.get_active_index() == 1, "sector: objective 1 complete -> 2 active")
	check(absf(sec.get_progress() - 1.0 / 3.0) < 0.01, "sector: progress 1/3 (%.3f)" % sec.get_progress())
	check(sec.get_objective_text().begins_with("Objective 2/3: "), "sector: text 2/3")
	sec.objectives[1].set_progress(0.5)
	check(absf(sec.get_progress() - 0.5) < 0.01, "sector: progress = 1/3 + 0.5/3 (%.3f)" % sec.get_progress())
	sec.reset_for_wipe()
	check(sec.objectives[1].progress == 0.0 and sec.objectives[0].is_complete(), "sector: wipe resets only active objective")
	check(absf(sec.get_progress() - 1.0 / 3.0) < 0.01, "sector: progress back to 1/3")
	_drive_active(sec, players)
	if completed.size() != 2:
		var dbg: Node = sec.objectives[1]
		print("DEBUG obj2 type=%s state=%d progress=%.3f holders=%s anchor=%s player=%s text=%s" % [dbg.objective_type,
			dbg.obj_state, dbg.progress, str(dbg.get("holders")), dbg.anchor, pl.global_position, dbg.get_display_text()])
	check(completed.size() == 2 and sec.get_active_index() == 2, "sector: objective 2 complete -> 3 active")
	_drive_active(sec, players)
	check(completed.size() == 3, "sector: 3 objective_completed signals (1 arg each)")
	check(liberated.size() == 1 and liberated[0] == sec, "sector: sector_liberated once")
	check(sec.get_state() == &"liberated" and sec.get_progress() == 1.0, "sector: liberated, progress 1")
	check(bnd != null and not bnd.visible, "sector: boundary hidden after liberation")
	check(states.has(&"contested") and states.has(&"liberated"), "sector: state_changed emitted for transitions")
	print("S5 picks: ", sec.get_picks().map(func(p: Dictionary) -> String: return "%s@%s" % [p.type, p.label]))
	sec.cleanup()
	free_all([sec, pl])


func test_sector_net() -> void:
	for sid: StringName in [&"S1", &"S3", &"S4", &"S6", &"S7"]:
		var seed_v: int = hash([777, sid])
		var host: Node = Sector.new()
		host.match_node = fm
		host.setup(SectorDefs.get_def(sid), seed_v)
		root.add_child(host)
		host.start()
		var pl := mk_player(1, Vector3.ZERO)
		var players: Array = [pl]
		if host.get_active_objective().objective_type != &"escort_train":
			_drive_active(host, players)
		if host.get_active_index() == 1:
			host.get_active_objective().set_progress(0.3)
		var client: Node = Sector.new()
		client.match_node = fm
		client.setup(SectorDefs.get_def(sid), 0)        # wrong seed on purpose: picks must come from net state
		root.add_child(client)
		var client_states: Array = []
		var client_completed: Array = []
		client.state_changed.connect(func(_s: Node, st: StringName, _p: float) -> void: client_states.append(st))
		client.objective_completed.connect(func(o: Node) -> void: client_completed.append(o))
		client.apply_net_state(host.get_net_state())
		check(client.get_state() == &"contested", "%s net: client contested" % sid)
		check(client.objectives.size() == 3, "%s net: client rebuilt 3 objectives" % sid)
		var same: bool = true
		for i: int in range(3):
			var a: Node = host.objectives[i]
			var b: Node = client.objectives[i]
			if a.objective_type != b.objective_type or a.name != b.name or not a.anchor.is_equal_approx(b.anchor) or a.obj_state != b.obj_state:
				same = false
		check(same, "%s net: same picks/types/anchors/states" % sid)
		check(client.get_active_index() == host.get_active_index(), "%s net: same active index" % sid)
		check(absf(client.get_progress() - host.get_progress()) < 0.001, "%s net: progress %.3f == %.3f" % [sid, client.get_progress(), host.get_progress()])
		check(client.get_objective_text() == host.get_objective_text(), "%s net: text '%s'" % [sid, client.get_objective_text()])
		check(client_states.has(&"contested"), "%s net: client state_changed fired" % sid)
		check(client_completed.is_empty(), "%s net: client does not emit objective_completed" % sid)
		if sid == &"S3":
			check(host.objectives[2].objective_type == &"escort_train", "S3: escort is the last objective")
		if sid == &"S4":
			check(String(host.objectives[2].params.get("label", "")).contains("Cary"), "S4: Cary Quad clocktower finale last")
		# liberation mirrored
		for k: int in range(3):
			if host.get_state() == &"contested":
				host.debug_complete_active()
		client.apply_net_state(host.get_net_state())
		check(host.get_state() == &"liberated" and client.get_state() == &"liberated", "%s net: liberation mirrored" % sid)
		host.cleanup()
		client.cleanup()
		free_all([host, client, pl])
	test_sector_net_pkless()


## 5 Hz ticks carry pk only on the first send / full=true; a client that only sees pk-less ticks
## must still rebuild identical objectives from the seed.
func test_sector_net_pkless() -> void:
	for sid: StringName in [&"S1", &"S4", &"S5", &"S6", &"S7"]:
		var seed_v: int = hash([4242, sid])
		var host: Node = Sector.new()
		host.match_node = fm
		host.setup(SectorDefs.get_def(sid), seed_v)
		root.add_child(host)
		host.start()
		var first: Dictionary = host.get_net_state()
		var second: Dictionary = host.get_net_state()
		var full: Dictionary = host.get_net_state(true)
		check(first.has("pk"), "%s pk: first send carries pk" % sid)
		check(not second.has("pk"), "%s pk: plain tick omits pk" % sid)
		check(full.has("pk"), "%s pk: full=true carries pk" % sid)
		check(second.has("sd") and int(second["sd"]) == seed_v, "%s pk: tick carries the seed" % sid)
		var client: Node = Sector.new()
		client.match_node = fm
		client.setup(SectorDefs.get_def(sid), 0)      # wrong seed on purpose
		root.add_child(client)
		client.apply_net_state(second)
		var same: bool = client.objectives.size() == 3
		if same:
			for i: int in range(3):
				var a: Node = host.objectives[i]
				var b: Node = client.objectives[i]
				if a.objective_type != b.objective_type or a.name != b.name or not a.anchor.is_equal_approx(b.anchor) or a.obj_state != b.obj_state:
					same = false
		check(same, "%s pk: client rebuilt identical objectives from seed only" % sid)
		check(client.rng_seed == seed_v, "%s pk: client adopted host seed" % sid)
		host.cleanup()
		client.cleanup()
		free_all([host, client])
	# on_peer_left forwards to objectives (hack holders dropped)
	var sec: Node = Sector.new()
	sec.match_node = fm
	sec.setup(SectorDefs.get_def(&"S1"), 1)
	root.add_child(sec)
	sec.start()
	var called: bool = true
	for o: Node in sec.objectives:
		if o.has_method(&"on_interact_hold"):
			o.on_interact_hold(9, 0, true)
	sec.on_peer_left(9)
	for o: Node in sec.objectives:
		var h: Variant = o.get("holders")
		if h is Dictionary and (h as Dictionary).has(9):
			called = false
	check(called, "sector: on_peer_left drops holders in objectives")
	sec.cleanup()
	free_all([sec])
