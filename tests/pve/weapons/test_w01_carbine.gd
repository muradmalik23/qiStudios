extends SceneTree
## Weapon #1 Zucrow Pulse Carbine (hitscan.gd) - proves GDD numbers headless. Owner: weapons worker C-ballistics.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w01_carbine.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const B := preload("res://entities/weapons/behaviors/hitscan.gd")
const BC := preload("res://entities/projectiles/BallisticsCommon.gd")
const ID := &"zucrow_carbine"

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


func _shoot(w: Dictionary, ctx: RefCounted, stats: Dictionary, entry: Dictionary, target: Node3D) -> Dictionary:
	var fx: Dictionary = B.server_fire(ctx, stats, entry, H.head_pos(w), H.dir_to(w, target), {})
	ctx.set("now", float(ctx.get("now")) + B._fire_interval(stats))
	return fx


func _run() -> void:
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.connect(&"damage_dealt", _on_dmg)
	var w := H.build(self, {"rig": false, "wall_z": -40})
	var stats := H.stats_for(ID, 0)
	H.eq(String(stats.get("kind", "")), "hitscan", "def kind hitscan")
	H.near(float(stats.get("damage", 0)), 24.0, 0.001, "24 dmg")
	H.eq(String(stats.get("damage_type", "")), "plasma", "plasma")
	H.near(float(stats.get("rpm", 0)), 630.0, 0.001, "630 rpm")
	H.near(B._fire_interval(stats), 60.0 / 630.0, 0.0005, "fire interval 0.0952 s")
	H.near(float(stats.get("mag", 0)), 36.0, 0.001, "mag 36")
	H.near(float(stats.get("range_m", 0)), 85.0, 0.001, "range 85")
	H.near(float(stats.get("spread_deg", 0)), 1.6, 0.001, "spread 1.6")
	H.near(float(stats.get("shield_mult", 1.0)), 1.0, 0.001, "shield_mult stays 1.0 (EnemyBase applies plasma x1.5)")
	H.eq(BC.pi_(stats, "tracer_every", 0), 12, "tracer every 12th")

	# --- one shot: 24 plasma, exactly one damage call and one damage_dealt.
	var d1 := H.spawn_dummy(w, Vector3(0, 0, -8), 100000.0, 0.0, {"name": "D1"})
	var sh := H.spawn_dummy(w, Vector3(4, 0, -8), 100000.0, 100.0, {"name": "Shielded"})
	await H.await_physics(self, 3)
	var entry := H.fresh_entry(ID, stats)
	var ctx := _ctx(w, stats, entry)
	_events = 0
	var fx := _shoot(w, ctx, stats, entry, d1)
	H.ok(bool(fx.get("ok", false)), "shot ok")
	H.eq(d1.count(&"apply_damage"), 1, "one damage call")
	H.near(float(d1.last(&"apply_damage").get("amount", 0)), 24.0, 0.001, "amount 24")
	H.eq(String(d1.last(&"apply_damage").get("type", "")), "plasma", "type plasma")
	H.eq(_events, 1, "damage_dealt exactly once")
	H.ok(not fx.has("tracer"), "shot 1 is not a tracer")

	# --- shields: 24 x 1.5 = 36 shield damage, not double-applied.
	var e_sh := H.fresh_entry(ID, stats)
	var c_sh := _ctx(w, stats, e_sh)
	_shoot(w, c_sh, stats, e_sh, sh)
	var rec: Dictionary = sh.last(&"apply_damage")
	H.near(float(rec.get("shield_dealt", 0)), 36.0, 0.01, "plasma vs shield = 36 (x1.5 once)")

	# --- 12th-shot tracer pings (reveal) the target; burst counter resets after a pause.
	d1.clear_calls()
	var e2 := H.fresh_entry(ID, stats)
	var c2 := _ctx(w, stats, e2)
	var tracer_shots: Array = []
	for i in 12:
		var f := _shoot(w, c2, stats, e2, d1)
		if f.has("tracer"):
			tracer_shots.append(i + 1)
		if i == 11:
			fx = f
	H.eq(tracer_shots, [12], "only shot 12 is a tracer")
	var rv: Array = fx.get("reveal", [])
	H.ok(rv.size() == 1 and String((rv[0] as Dictionary).get("path", "")).ends_with("D1"), "fx.reveal names the pinged target")
	H.near(float((rv[0] as Dictionary).get("sec", 0)) if rv.size() > 0 else 0.0, 5.0, 0.001, "ping 5 s")
	H.ok(d1.has_meta(&"pve_revealed_until") or d1.statuses.has(&"reveal"), "target is revealed (meta/status)")
	H.ok(not d1.has_meta(&"pve_marked_until"), "no Office Hours mark without the perk")
	# burst reset: 6 shots, 2 s pause, then 11 more -> none is a tracer; the 12th after the pause is.
	var e3 := H.fresh_entry(ID, stats)
	var c3 := _ctx(w, stats, e3)
	var early := false
	for i in 6:
		early = early or _shoot(w, c3, stats, e3, d1).has("tracer")
	c3.set("now", float(c3.get("now")) + 2.0)
	for i in 11:
		early = early or _shoot(w, c3, stats, e3, d1).has("tracer")
	H.ok(not early, "burst counter resets after a pause (no tracer in 6 + 11)")
	H.ok(_shoot(w, c3, stats, e3, d1).has("tracer"), "12th shot of the new burst is a tracer")

	# --- Senior Office Hours: pinged target takes +10% (13th shot = 26.4).
	var so := _with_perk(stats, "senior")
	H.ok(BC.has_perk(so, "senior"), "office_hours active")
	var d2 := H.spawn_dummy(w, Vector3(-4, 0, -8), 100000.0, 0.0, {"name": "D2"})
	await H.await_physics(self, 2)
	var e4 := H.fresh_entry(ID, so)
	var c4 := _ctx(w, so, e4)
	for i in 12:
		fx = _shoot(w, c4, so, e4, d2)
	H.ok(fx.has("tracer") and bool(((fx.get("reveal", [{}]) as Array)[0] as Dictionary).get("marked", false)), "tracer marks (Office Hours)")
	H.near(float(d2.last(&"apply_damage").get("amount", 0)), 24.0, 0.001, "tracer shot itself = 24")
	_events = 0
	_shoot(w, c4, so, e4, d2)
	H.near(float(d2.last(&"apply_damage").get("amount", 0)), 26.4, 0.01, "marked target takes 24 x 1.10 = 26.4")
	H.eq(_events, 1, "marked shot: damage_dealt once")
	# whole team: any BC.deal on a marked target is boosted (Office Hours is team-wide via target metas)
	H.near(BC.marked_mult(d2), 1.10, 0.001, "mark readable team-wide (pve_marked_mult 1.10)")

	# --- Grad Dean's List: every 5th kill heals an ally (solo -> self) 25.
	var gs := _with_perk(stats, "grad")
	var e5 := H.fresh_entry(ID, gs)
	var c5 := _ctx(w, gs, e5)
	var victims: Array = []
	for i in 5:
		victims.append(H.spawn_dummy(w, Vector3(-6.0 + 3.0 * i, 0, 10), 20.0, 0.0, {"name": "V%d" % i}))
	await H.await_physics(self, 3)
	var heal_at: Array = []
	var heal_amt := 0.0
	var heals_before: int = (w.player.heals as Array).size()
	for i in 5:
		var f := _shoot(w, c5, gs, e5, victims[i])
		H.ok(bool(f.get("kill", false)), "victim %d killed" % i)
		if f.has("heal"):
			heal_at.append(i + 1)
			heal_amt = float((f["heal"] as Dictionary).get("amount", 0))
	H.eq(heal_at, [5], "heal only on the 5th kill")
	H.near(heal_amt, 25.0, 0.001, "Dean's List heals 25")
	var hs: Array = w.player.heals
	H.ok(hs.size() > heals_before and is_equal_approx(float(hs[hs.size() - 1]), 25.0), "player actually healed 25 (solo -> self)")

	H.done(self)
