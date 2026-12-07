extends SceneTree
## Weapon #3 Cryo-12 LN2 Scattergun (pellets.gd) - proves GDD numbers headless. Owner: weapons worker C-ballistics.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w03_cryo.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const B := preload("res://entities/weapons/behaviors/pellets.gd")
const BC := preload("res://entities/projectiles/BallisticsCommon.gd")
const ID := &"cryo_scatter_12"

var _events: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _on_dmg(_a = null, _b = null, _c = null, _d = null, _e = null, _f = null) -> void:
	_events += 1


func _ctx(w: Dictionary, stats: Dictionary, entry: Dictionary) -> RefCounted:
	var c: RefCounted = H.make_ctx(w, ID, stats, entry)
	c.set("deterministic", true)
	c.set("now", 100.0)
	return c


func _with_perk(stats: Dictionary, tier_key: String) -> Dictionary:
	var s := stats.duplicate(true)
	var pid := String(((s.get("perks", {}) as Dictionary).get(tier_key, {}) as Dictionary).get("id", ""))
	s["active_perks"] = [StringName(pid)]
	return s


func _cryo_total(d: Node) -> float:
	var t := 0.0
	for c: Dictionary in d.calls_of(&"apply_cryo"):
		t += float(c.get("stacks", 0))
	return t


func _shoot(w: Dictionary, ctx: RefCounted, stats: Dictionary, entry: Dictionary, target: Node3D, head: bool = false) -> Dictionary:
	var fx: Dictionary = B.server_fire(ctx, stats, entry, H.head_pos(w), H.dir_to(w, target, head), {})
	ctx.set("now", float(ctx.get("now")) + 0.7)
	return fx


func _run() -> void:
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.connect(&"damage_dealt", _on_dmg)
	var w := H.build(self, {"rig": false, "wall_z": -40})
	var stats := H.stats_for(ID, 0)
	H.eq(String(stats.get("kind", "")), "pellets", "def kind pellets")
	H.eq(int(stats.get("pellets", 0)), 8, "8 pellets")
	H.near(float(stats.get("damage", 0)), 14.0, 0.001, "14 per pellet")
	H.eq(String(stats.get("damage_type", "")), "cryo", "cryo type")
	H.near(float(stats.get("rpm", 0)), 96.0, 0.001, "96 rpm (pump)")
	H.near(float(stats.get("mag", 0)), 8.0, 0.001, "mag 8")
	H.near(float(stats.get("range_m", 0)), 24.0, 0.001, "range 24")
	var PER: float = BC.pf(stats, "cryo_per_pellet", 0)
	H.ok(PER > 0.0 and PER <= 2.0, "cryo_per_pellet %.2f read from the def (balance pass: 0.5)" % PER)
	var WPPER: float = BC.perk_pf(_with_perk(stats, "senior"), "senior", "weakpoint_cryo_per_pellet", PER)
	H.eq(B.pellet_dirs(stats, Vector3.ZERO, Vector3.FORWARD, {}), B.pellet_dirs(stats, Vector3.ZERO, Vector3.FORWARD, {}), "pellet pattern is deterministic (predict == server)")

	# --- point blank: all 8 pellets on one enemy = ONE damage call of 112 and ONE damage_dealt, then cryo.
	var d := H.spawn_dummy(w, Vector3(0, 0, -4), 100000.0, 0.0, {"name": "D", "radius": 0.8})
	await H.await_physics(self, 3)
	var entry := H.fresh_entry(ID, stats)
	var ctx := _ctx(w, stats, entry)
	_events = 0
	var fx := _shoot(w, ctx, stats, entry, d)
	H.eq(int(fx.get("hits", 0)), 8, "8/8 pellets connect at 4 m")
	H.eq(d.count(&"apply_damage"), 1, "pellets summed into ONE damage call")
	H.near(float(d.last(&"apply_damage").get("amount", 0)), 112.0, 0.01, "8 x 14 = 112")
	H.eq(String(d.last(&"apply_damage").get("type", "")), "cryo", "type cryo")
	H.eq(_events, 1, "damage_dealt exactly once for the whole blast")
	H.near(_cryo_total(d), 8.0 * PER, 0.01, "8 x cryo_per_pellet = %.1f stacks applied (fractional, never rounded)" % (8.0 * PER))
	H.ok(d.is_brittle_frozen(), "2+ stacks -> BRITTLE")
	H.ok(not bool(d.last(&"apply_damage").get("shatter", false)), "cryo damage itself never shatters")
	var stk: Array = fx.get("stacked", [])
	H.ok(stk.size() == 1 and bool((stk[0] as Dictionary).get("brittle", false)), "fx.stacked reports brittle")
	# order: damage dealt before stacks (a fresh target takes the first blast un-brittled)
	var calls: Array = d.calls
	var i_dmg := -1
	var i_cryo := -1
	for i in calls.size():
		var fn := String((calls[i] as Dictionary).get("fn", ""))
		if fn == "apply_damage" and i_dmg < 0:
			i_dmg = i
		if fn == "apply_cryo" and i_cryo < 0:
			i_cryo = i
	H.ok(i_dmg >= 0 and i_cryo > i_dmg, "damage is dealt BEFORE cryo stacks")

	# --- far target: some pellets miss; damage always = 14 x pellets that hit.
	var far := H.spawn_dummy(w, Vector3(8, 0, -20), 100000.0, 0.0, {"name": "Far"})
	await H.await_physics(self, 2)
	fx = _shoot(w, ctx, stats, entry, far)
	var hits: int = int(fx.get("hits", 0))
	H.ok(hits >= 1 and hits < 8, "at ~21 m only some pellets hit (got %d)" % hits)
	H.near(float(far.last(&"apply_damage").get("amount", 0)), 14.0 * hits, 0.01, "far damage = 14 x hits")
	H.near(_cryo_total(far), PER * hits, 0.001, "far: stacks = cryo_per_pellet x hits = %.2f (fractions kept)" % (PER * hits))

	# --- Senior Brain Freeze: weakpoint pellets add 2 stacks each.
	var so := _with_perk(stats, "senior")
	var hd := H.spawn_dummy(w, Vector3(-8, 0, 6), 100000.0, 0.0, {"name": "Head", "weakpoint": true, "weakpoint_radius": 0.35})
	await H.await_physics(self, 2)
	var e2 := H.fresh_entry(ID, so)
	var c2 := _ctx(w, so, e2)
	_events = 0
	fx = _shoot(w, c2, so, e2, hd, true)
	var wp_hits := 0
	var body_hits := 0
	for c: Dictionary in hd.damage_calls():
		var n := int(round(float(c.get("amount", 0)) / 14.0))
		if bool(c.get("weakpoint", false)):
			wp_hits += n
		else:
			body_hits += n
	H.ok(wp_hits >= 1, "centre pellet lands on the weakpoint (wp hits %d, body %d)" % [wp_hits, body_hits])
	H.near(_cryo_total(hd), WPPER * wp_hits + PER * body_hits, 0.01, "Brain Freeze: stacks = %.1f x weakpoint + %.1f x body" % [WPPER, PER])
	H.ok(hd.damage_calls().size() <= 2, "at most one damage call per (target, weakpoint) group")
	H.eq(_events, 1, "body + weakpoint pellets on one enemy = ONE damage_dealt (calls %d, wp %d, body %d)" % [hd.damage_calls().size(), wp_hits, body_hits])
	# --- aggregation proof: a blast where BOTH a body group and a weakpoint group connect still reports ONE event.
	var hd2 := H.spawn_dummy(w, Vector3(-4, 0, 1), 100000.0, 0.0, {"name": "Head2", "weakpoint": true, "weakpoint_radius": 0.35, "radius": 0.8})
	await H.await_physics(self, 2)
	var mixed := false
	for k in 16:
		hd2.clear_calls()
		_events = 0
		var ek := H.fresh_entry(ID, stats)
		var ok_o: Vector3 = H.head_pos(w) + Vector3(0.013 * k, 0.0, 0.0)
		B.server_fire(_ctx(w, stats, ek), stats, ek, ok_o, H.dir_to(w, hd2, true), {})
		if hd2.damage_calls().size() == 2:
			mixed = true
			var tot := 0.0
			for c: Dictionary in hd2.damage_calls():
				tot += float(c.get("dealt", c.get("amount", 0)))
			H.eq(_events, 1, "mixed blast (2 damage groups, %.1f total): exactly ONE damage_dealt" % tot)
			break
	H.ok(mixed, "found a blast with both body and weakpoint pellets on one enemy")

	# --- Grad Ice Cream Social: killing a BRITTLE enemy releases a 4 m frost nova (+1 stack).
	var gs := _with_perk(stats, "grad")
	var e3 := H.fresh_entry(ID, gs)
	var c3 := _ctx(w, gs, e3)
	var A := H.spawn_dummy(w, Vector3(20, 0, -4), 50.0, 0.0, {"name": "NovaA", "radius": 0.8})
	var Bn := H.spawn_dummy(w, Vector3(22.5, 0, -5), 100000.0, 0.0, {"name": "NovaB"})
	var Cn := H.spawn_dummy(w, Vector3(26, 0, -4), 100000.0, 0.0, {"name": "NovaC"})
	await H.await_physics(self, 2)
	A.apply_brittle_frozen()
	H.ok(A.is_brittle_frozen(), "A pre-frozen brittle")
	var o := Vector3(20, 1.0, 0)
	fx = B.server_fire(c3, gs, e3, o, (A.body_point() - o).normalized(), {})
	H.ok(bool(fx.get("kill", false)), "brittle A killed")
	var nova: Array = fx.get("nova", [])
	H.eq(nova.size(), 1, "one frost nova")
	H.near(_cryo_total(Bn), 1.0, 0.01, "B (2.7 m away) gets 1 nova stack")
	H.near(_cryo_total(Cn), 0.0, 0.01, "C (6 m away) outside the 4 m nova")
	# non-brittle kill -> no nova
	var Dn := H.spawn_dummy(w, Vector3(-20, 0, -4), 50.0, 0.0, {"name": "NovaD", "radius": 0.8})
	var En := H.spawn_dummy(w, Vector3(-22, 0, -4.5), 100000.0, 0.0, {"name": "NovaE"})
	await H.await_physics(self, 2)
	var o2 := Vector3(-20, 1.0, 0)
	fx = B.server_fire(c3, gs, e3, o2, (Dn.body_point() - o2).normalized(), {})
	H.ok(bool(fx.get("kill", false)), "non-brittle D killed")
	H.eq((fx.get("nova", []) as Array).size(), 0, "no nova when the victim was not brittle")
	H.near(_cryo_total(En), 0.0, 0.01, "neighbour of a non-brittle kill gets nothing")

	H.done(self)
