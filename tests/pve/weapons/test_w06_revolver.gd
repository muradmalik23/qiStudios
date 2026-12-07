extends SceneTree
## Weapon #6 Grade-Curve Revolver (hitscan.gd) - proves GDD numbers headless. Owner: weapons worker C-ballistics.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w06_revolver.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const B := preload("res://entities/weapons/behaviors/hitscan.gd")
const BC := preload("res://entities/projectiles/BallisticsCommon.gd")
const ID := &"grade_curve_revolver"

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


func _shoot(w: Dictionary, ctx: RefCounted, stats: Dictionary, entry: Dictionary, target: Node3D, head: bool = false) -> Dictionary:
	var fx: Dictionary = B.server_fire(ctx, stats, entry, H.head_pos(w), H.dir_to(w, target, head), {})
	ctx.set("now", float(ctx.get("now")) + 0.5)
	return fx


func _run() -> void:
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.connect(&"damage_dealt", _on_dmg)
	var w := H.build(self, {"rig": false, "wall_z": -40})
	var stats := H.stats_for(ID, 0)
	var DMG: float = float(stats.get("damage", 0))
	var CC: float = BC.pf(stats, "curve_crit", 2.5)
	H.ok(DMG >= 50.0 and DMG <= 150.0, "revolver damage %.1f read from the def (balance pass: 95)" % DMG)
	H.near(float(stats.get("rpm", 0)), 120.0, 0.001, "120 rpm")
	H.near(float(stats.get("mag", 0)), 6.0, 0.001, "mag 6")
	H.eq(BC.pi_(stats, "curve_chamber", 0), 6, "curve chamber 6")
	H.near(BC.pf(stats, "curve_crit", 0), 2.5, 0.001, "curve crit x2.5")
	H.eq(BC.pi_(stats, "curve_kill_refund", 0), 2, "curve kill refunds 2")
	H.eq(String(BC.param(stats, "reload_mode", "")), "single", "reload one round at a time (lead ruling 2)")
	var RPR: float = BC.pf(stats, "reload_per_round", 0)
	H.ok(RPR > 0.0 and RPR < 1.0, "reload_per_round %.2f s read from the def (balance pass: 0.35)" % RPR)
	H.near(BC.pf(stats, "single_load_sec", 0), RPR, 0.001, "single_load_sec matches reload_per_round")
	stats["spread_deg"] = 0.0   # headshot aim must be exact (0.25 m weakpoint)

	var d := H.spawn_dummy(w, Vector3(0, 0, -8), 100000.0, 0.0, {"name": "D", "weakpoint": true})
	await H.await_physics(self, 3)
	var entry := H.fresh_entry(ID, stats)
	var ctx := _ctx(w, stats, entry)
	_events = 0
	var amts: Array = []
	var curve_at: Array = []
	var fx: Dictionary = {}
	for i in 6:
		fx = _shoot(w, ctx, stats, entry, d)
		amts.append(snappedf(float(d.last(&"apply_damage").get("amount", 0)), 0.01))
		if fx.has("curve"):
			curve_at.append(int(fx.get("chamber", 0)))
	var body_c: float = snappedf(DMG, 0.01)
	H.eq(amts, [body_c, body_c, body_c, body_c, body_c, snappedf(DMG * CC, 0.01)], "chambers 1-5 = %.1f, chamber 6 = %.2f (x%.1f curve)" % [DMG, DMG * CC, CC])
	H.eq(curve_at, [6], "only chamber 6 is the curve shot")
	H.eq(_events, 6, "damage_dealt once per shot")
	# cylinder loops: next 6 again ends on a curve
	for i in 5:
		_shoot(w, ctx, stats, entry, d)
	H.ok(_shoot(w, ctx, stats, entry, d).has("curve"), "cylinder loops: shot 12 curves again")

	# --- Curve headshot: guaranteed crit replaces the weakpoint mult (212.5, not 425).
	for i in 5:
		_shoot(w, ctx, stats, entry, d)
	fx = _shoot(w, ctx, stats, entry, d, true)
	H.ok(fx.has("curve"), "6th shot of the 3rd cylinder is a curve")
	H.near(float(d.last(&"apply_damage").get("dealt", 0)), DMG * CC, 0.01, "curve headshot dealt def x curve_crit (crit does not stack with weakpoint)")

	# --- Curve shots never ALSO roll the random weapon crit (adversarial review): crit_chance 1.0, live rolls.
	var cs := stats.duplicate(true)
	cs["crit_chance"] = 1.0
	cs["crit_mult"] = 1.5
	var ec := H.fresh_entry(ID, cs)
	var cx: RefCounted = H.make_ctx(w, ID, cs, ec)
	cx.set("deterministic", false)
	cx.set("now", 100.0)
	var camts: Array = []
	for i in 6:
		_shoot(w, cx, cs, ec, d)
		camts.append(snappedf(float(d.last(&"apply_damage").get("amount", 0)), 0.01))
	H.near(float(camts[0]), DMG * 1.5, 0.01, "control: a normal chamber with crit_chance 1.0 does roll the weapon crit (%.1f)" % float(camts[0]))
	H.near(float(camts[5]), DMG * CC, 0.01, "curve chamber with crit_chance 1.0 stays x%.1f (no extra x1.5): %.1f" % [CC, float(camts[5])])

	# --- Curve kill refunds 2 rounds (fx.ammo = 1 - 2 = -1).
	var e2 := H.fresh_entry(ID, stats)
	var c2 := _ctx(w, stats, e2)
	var v := H.spawn_dummy(w, Vector3(0, 0, 10), 600.0, 0.0, {"name": "Victim"})
	await H.await_physics(self, 2)
	for i in 5:
		fx = _shoot(w, c2, stats, e2, v)
		H.ok(not fx.has("ammo"), "normal shot %d: no refund" % (i + 1))
	fx = _shoot(w, c2, stats, e2, v)
	H.ok(bool(fx.get("kill", false)), "curve shot kills (425 + 212.5 > 600)")
	H.eq(int(fx.get("ammo", -99)), -1, "curve kill: fx.ammo -1 (refund 2)")
	H.eq(int(fx.get("refund", 0)), 2, "refund 2")
	H.eq(String(fx.get("refund_reason", "")), "curve_kill", "refund reason curve_kill")

	# --- Grad Bell Curve: chambers 5 and 6 both curve.
	var gs := _with_perk(stats, "grad")
	var e3 := H.fresh_entry(ID, gs)
	var c3 := _ctx(w, gs, e3)
	curve_at = []
	for i in 6:
		fx = _shoot(w, c3, gs, e3, d)
		if fx.has("curve"):
			curve_at.append(int(fx.get("chamber", 0)))
	H.eq(curve_at, [5, 6], "Bell Curve: chambers 5 and 6 curve")

	# --- Senior Extra Credit: the curve shot pierces 1 extra enemy.
	var so := _with_perk(stats, "senior")
	var a := H.spawn_dummy(w, Vector3(6, 0, -6), 100000.0, 0.0, {"name": "LaneA"})
	var b := H.spawn_dummy(w, Vector3(10, 0, -10), 100000.0, 0.0, {"name": "LaneB"})
	await H.await_physics(self, 2)
	var e4 := H.fresh_entry(ID, so)
	var c4 := _ctx(w, so, e4)
	var lane_dir := Vector3(6, 0.9, -6) - H.head_pos(w)
	var o := H.head_pos(w)
	for i in 5:
		B.server_fire(c4, so, e4, o, lane_dir.normalized(), {})
	H.eq(a.count(&"apply_damage"), 5, "normal shots hit the front enemy")
	H.eq(b.count(&"apply_damage"), 0, "normal shots do not pierce")
	_events = 0
	fx = B.server_fire(c4, so, e4, o, lane_dir.normalized(), {})
	H.ok(fx.has("curve"), "6th is the curve")
	H.near(float(b.last(&"apply_damage").get("amount", 0)), DMG * CC, 0.01, "Extra Credit: curve pierces into the 2nd enemy for def x curve_crit")
	H.eq(_events, 2, "pierce: damage_dealt once per enemy")

	H.done(self)
