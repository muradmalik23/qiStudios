extends SceneTree
## Weapon #5 Slide-Rule Sidearm (hitscan.gd) - proves GDD numbers headless. Owner: weapons worker C-ballistics.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w05_sliderule.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const B := preload("res://entities/weapons/behaviors/hitscan.gd")
const BC := preload("res://entities/projectiles/BallisticsCommon.gd")
const ID := &"slide_rule_sidearm"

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


func _shoot(w: Dictionary, ctx: RefCounted, stats: Dictionary, entry: Dictionary, target: Node3D, head: bool) -> Dictionary:
	var fx: Dictionary = B.server_fire(ctx, stats, entry, H.head_pos(w), H.dir_to(w, target, head), {})
	ctx.set("now", float(ctx.get("now")) + 0.25)
	return fx


func _run() -> void:
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.connect(&"damage_dealt", _on_dmg)
	var w := H.build(self, {"rig": false, "wall_z": -40})
	var stats := H.stats_for(ID, 0)
	H.eq(String(stats.get("kind", "")), "hitscan", "def kind hitscan")
	H.near(float(stats.get("damage", 0)), 42.0, 0.001, "42 dmg")
	H.near(float(stats.get("rpm", 0)), 300.0, 0.001, "300 rpm")
	H.near(float(stats.get("mag", 0)), 12.0, 0.001, "mag 12")
	H.ok(bool(stats.get("infinite_reserve", false)), "infinite reserve")
	H.eq(BC.pi_(stats, "headshot_refund", 0), 1, "headshot refunds 1")
	# Headshot tests need pixel-exact aim: the weakpoint sphere is 0.25 m, so zero the cone for determinism.
	stats["spread_deg"] = 0.0

	var d := H.spawn_dummy(w, Vector3(0, 0, -8), 100000.0, 0.0, {"name": "D", "weakpoint": true})
	await H.await_physics(self, 3)
	var entry := H.fresh_entry(ID, stats)
	var ctx := _ctx(w, stats, entry)
	_events = 0
	var fx := _shoot(w, ctx, stats, entry, d, false)
	H.near(float(d.last(&"apply_damage").get("amount", 0)), 42.0, 0.001, "body shot 42")
	H.ok(not bool(d.last(&"apply_damage").get("weakpoint", false)), "body shot not weakpoint")
	H.ok(not fx.has("ammo"), "body shot: normal ammo use (no refund)")
	H.eq(_events, 1, "body shot: damage_dealt once")
	_events = 0
	fx = _shoot(w, ctx, stats, entry, d, true)
	var rec: Dictionary = d.last(&"apply_damage")
	H.ok(bool(rec.get("weakpoint", false)), "headshot registers weakpoint")
	H.near(float(rec.get("dealt", 0)), 84.0, 0.01, "headshot dealt 84 (x2 weakpoint)")
	H.eq(int(fx.get("ammo", -99)), 0, "headshot refunds the round (fx.ammo 0)")
	H.eq(String(fx.get("refund_reason", "")), "headshot", "refund reason headshot")
	H.eq(_events, 1, "headshot: damage_dealt once")

	# --- Senior Show Your Work: +10%/consecutive headshot, max 3; body shot resets.
	var so := _with_perk(stats, "senior")
	var e2 := H.fresh_entry(ID, so)
	var c2 := _ctx(w, so, e2)
	var amts: Array = []
	for i in 5:
		_shoot(w, c2, so, e2, d, true)
		amts.append(snappedf(float(d.last(&"apply_damage").get("amount", 0)), 0.01))
	H.eq(amts, [42.0, 46.2, 50.4, 54.6, 54.6], "Show Your Work 42/46.2/50.4/54.6/54.6 (cap 3 stacks)")
	fx = _shoot(w, c2, so, e2, d, false)
	H.eq(int(fx.get("stacks", -1)), 0, "body shot resets stacks")
	_shoot(w, c2, so, e2, d, true)
	H.near(float(d.last(&"apply_damage").get("amount", 0)), 42.0, 0.01, "after reset headshot back to 42")

	# --- Grad Log-Log Scale: every 3rd consecutive headshot ricochets to an enemy within 10 m for base damage.
	var gs := _with_perk(stats, "grad")
	var e3 := H.fresh_entry(ID, gs)
	var c3 := _ctx(w, gs, e3)
	var buddy := H.spawn_dummy(w, Vector3(3, 0, -8), 100000.0, 0.0, {"name": "Buddy"})
	var far := H.spawn_dummy(w, Vector3(-14, 0, -8), 100000.0, 0.0, {"name": "Far"})
	await H.await_physics(self, 2)
	var rico_at: Array = []
	for i in 6:
		var f := _shoot(w, c3, gs, e3, d, true)
		if f.has("ricochet"):
			rico_at.append(i + 1)
	H.eq(rico_at, [3, 6], "ricochet on headshots 3 and 6")
	H.eq(buddy.count(&"apply_damage"), 2, "buddy hit by both ricochets")
	H.near(float(buddy.last(&"apply_damage").get("amount", 0)), 42.0, 0.01, "ricochet deals base 42")
	H.eq(far.count(&"apply_damage"), 0, "enemy 14 m away is out of the 10 m ricochet radius")
	var e4 := H.fresh_entry(ID, gs)
	var c4 := _ctx(w, gs, e4)
	_shoot(w, c4, gs, e4, d, true)
	_shoot(w, c4, gs, e4, d, false)
	_shoot(w, c4, gs, e4, d, true)
	H.ok(not _shoot(w, c4, gs, e4, d, true).has("ricochet"), "a body shot breaks the headshot streak")

	H.done(self)
