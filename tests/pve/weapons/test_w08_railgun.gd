extends SceneTree
## Weapon #8 Lorentz Lab Railgun (rail.gd) - proves GDD numbers headless. Owner: weapons worker C-ballistics.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w08_railgun.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const B := preload("res://entities/weapons/behaviors/rail.gd")
const BC := preload("res://entities/projectiles/BallisticsCommon.gd")
const ID := &"lorentz_railgun"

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


func _fire(ctx: RefCounted, stats: Dictionary, entry: Dictionary, x: float, hold: float) -> Dictionary:
	var fx: Dictionary = B.server_fire(ctx, stats, entry, Vector3(x, 0.9, 0), Vector3(0, 0, -1), {"hold_sec": hold})
	ctx.set("now", float(ctx.get("now")) + 1.5)
	return fx


func _lane(w: Dictionary, x: float, n: int, hp: float, tag: String) -> Array:
	var out: Array = []
	for i in n:
		out.append(H.spawn_dummy(w, Vector3(x, 0, -6.0 - 3.0 * i), hp, 0.0, {"name": "%s%d" % [tag, i]}))
	return out


func _hit_count(arr: Array) -> int:
	var n := 0
	for d: Node in arr:
		if d.count(&"apply_damage") > 0:
			n += 1
	return n


func _run() -> void:
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.connect(&"damage_dealt", _on_dmg)
	var w := H.build(self, {"rig": false, "wall_z": -60})
	var stats := H.stats_for(ID, 0)
	H.eq(String(stats.get("kind", "")), "rail", "def kind rail")
	H.near(float(stats.get("damage", 0)), 260.0, 0.001, "260 dmg")
	var OC: float = float(stats.get("damage", 0)) * BC.pf(stats, "overcharge_mult", 1.8)
	H.ok(BC.pf(stats, "overcharge_mult", 0) > 1.0, "overcharge_mult %.2f read from the def (balance pass: 1.55)" % BC.pf(stats, "overcharge_mult", 0))
	H.eq(String(stats.get("damage_type", "")), "railgun", "railgun type")
	H.near(float(stats.get("charge_sec", 0)), 0.35, 0.001, "charge 0.35 s")
	H.near(float(stats.get("rpm", 0)), 45.0, 0.001, "45 rpm")
	H.near(float(stats.get("mag", 0)), 5.0, 0.001, "mag 5")
	H.near(float(stats.get("range_m", 0)), 220.0, 0.001, "range 220")
	H.eq(BC.pi_(stats, "pierce", 0), 3, "pierce 3 targets")

	# Lanes along -Z: x=0 open (4 enemies), x=-20 behind a 0.5 m wall, x=20 behind a 0.6 m wall.
	var lane := _lane(w, 0.0, 4, 100000.0, "L")
	var w05 := H._box_body("Wall05", Vector3(3, 3, 0.5), Vector3(-20, 1.5, -10))
	var w06 := H._box_body("Wall06", Vector3(3, 3, 0.6), Vector3(20, 1.5, -10))
	w.root.add_child(w05)
	w.root.add_child(w06)
	var behind05 := H.spawn_dummy(w, Vector3(-20, 0, -14), 100000.0, 0.0, {"name": "Behind05"})
	var behind06 := H.spawn_dummy(w, Vector3(20, 0, -14), 100000.0, 0.0, {"name": "Behind06"})
	await H.await_physics(self, 3)

	var entry := H.fresh_entry(ID, stats)
	var ctx := _ctx(w, stats, entry)
	# --- undercharged tap is rejected (no damage)
	_events = 0
	var fx := _fire(ctx, stats, entry, 0.0, 0.2)
	H.ok(not bool(fx.get("ok", true)) and String(fx.get("reason", "")) == "undercharged", "0.2 s hold rejected (undercharged)")
	H.eq(_hit_count(lane), 0, "no damage when undercharged")
	# --- full charge: pierces 3 of 4 inline enemies, 260 each, one event each
	fx = _fire(ctx, stats, entry, 0.0, 0.4)
	H.ok(bool(fx.get("ok", false)) and not bool(fx.get("overcharge", true)), "0.4 s hold fires a normal shot")
	H.eq(_hit_count(lane), 3, "pierces exactly 3 targets")
	H.eq((lane[3] as Node).count(&"apply_damage"), 0, "4th enemy untouched")
	H.near(float((lane[0] as Node).last(&"apply_damage").get("amount", 0)), 260.0, 0.01, "260 to the 1st")
	H.near(float((lane[2] as Node).last(&"apply_damage").get("amount", 0)), 260.0, 0.01, "260 to the 3rd (no falloff)")
	H.eq(String((lane[0] as Node).last(&"apply_damage").get("type", "")), "railgun", "type railgun")
	H.eq(_events, 3, "damage_dealt once per pierced target")
	H.eq(int(fx.get("targets", 0)), 3, "fx.targets 3")
	# --- overcharge (>= 1.5 s): x1.8 = 468
	for d: Node in lane:
		d.clear_calls()
	fx = _fire(ctx, stats, entry, 0.0, 1.6)
	H.ok(bool(fx.get("overcharge", false)), "1.6 s hold overcharges")
	H.near(float((lane[0] as Node).last(&"apply_damage").get("amount", 0)), OC, 0.01, "overcharge = def damage x overcharge_mult (%.1f)" % OC)
	H.ok(not B.is_overcharged(stats, {"hold_sec": 1.4}), "1.4 s is not overcharged")
	# --- host-sanitized hold (B-rig: params.host_hold_sec / host_charge win over the client's hold_sec / charge)
	H.ok(not B.is_overcharged(stats, {"host_hold_sec": 0.0, "hold_sec": 30.0}), "lying hold_sec 30 with host_hold_sec 0: NOT overcharged")
	H.near(B.hold_seconds(stats, {"host_hold_sec": 0.0, "hold_sec": 30.0}), 0.0, 0.0001, "host_hold_sec 0 beats a client hold_sec of 30")
	H.ok(not B.is_overcharged(stats, {"host_hold_sec": 0.4, "hold_sec": 30.0}), "host_hold_sec 0.4 + lying hold_sec 30: normal shot, no overcharge")
	H.ok(B.is_overcharged(stats, {"host_hold_sec": 1.6, "hold_sec": 0.1}), "honest host_hold_sec 1.6 overcharges whatever the client says")
	H.near(B.hold_seconds(stats, {"host_charge": 0.0, "charge": 1.0, "hold_sec": 30.0}), 0.0, 0.0001, "host_charge 0 beats client charge 1")
	H.near(B.hold_seconds(stats, {"hold_sec": INF}), 0.0, 0.0001, "non-finite hold_sec is treated as 0")
	for d: Node in lane:
		d.clear_calls()
	_events = 0
	fx = B.server_fire(ctx, stats, entry, H.head_pos(w), H.dir_to(w, lane[0] as Node3D), {"host_hold_sec": 0.0, "hold_sec": 30.0, "charge": 1.0})
	H.ok(not bool(fx.get("ok", true)) and String(fx.get("reason", "")) == "undercharged", "forged rail (hold_sec 30, host_hold_sec 0) rejected as undercharged (reason=%s)" % str(fx.get("reason", "")))
	H.eq(_hit_count(lane), 0, "forged rail deals no damage")
	H.eq(_events, 0, "forged rail emits no damage_dealt")

	# --- walls: normal shot stops at 0.5 m wall; overcharge passes 0.5 m but not 0.6 m.
	_fire(ctx, stats, entry, -20.0, 0.4)
	H.eq(behind05.count(&"apply_damage"), 0, "normal shot blocked by a 0.5 m wall")
	_fire(ctx, stats, entry, -20.0, 1.6)
	H.eq(behind05.count(&"apply_damage"), 1, "overcharge punches through 0.5 m of wall")
	H.near(float(behind05.last(&"apply_damage").get("amount", 0)), OC, 0.01, "through-wall overcharge = def x overcharge_mult")
	_fire(ctx, stats, entry, 20.0, 1.6)
	H.eq(behind06.count(&"apply_damage"), 0, "0.6 m wall stops even the overcharge")

	# --- Senior Merge Conflict: overcharge at 1.0 s.
	var so := _with_perk(stats, "senior")
	H.ok(B.is_overcharged(so, {"hold_sec": 1.1}), "Merge Conflict: 1.1 s overcharges")
	H.ok(not B.is_overcharged(stats, {"hold_sec": 1.1}), "without perk 1.1 s does not")
	var e2 := H.fresh_entry(ID, so)
	var c2 := _ctx(w, so, e2)
	for d: Node in lane:
		d.clear_calls()
	fx = _fire(c2, so, e2, 0.0, 1.0)
	H.ok(bool(fx.get("overcharge", false)), "Merge Conflict: 1.0 s shot is overcharged")
	H.near(float((lane[0] as Node).last(&"apply_damage").get("amount", 0)), OC, 0.01, "Merge Conflict shot = def x overcharge_mult")

	# --- Grad Thesis Defense: a kill refunds the round; one refund per shot.
	var gs := _with_perk(stats, "grad")
	var e3 := H.fresh_entry(ID, gs)
	var c3 := _ctx(w, gs, e3)
	var weak := _lane(w, 8.0, 2, 100.0, "K")
	var tough := H.spawn_dummy(w, Vector3(-8, 0, -6), 100000.0, 0.0, {"name": "Tough"})
	await H.await_physics(self, 2)
	fx = _fire(c3, gs, e3, -8.0, 0.4)
	H.ok(not fx.has("ammo"), "no kill: normal ammo use")
	fx = _fire(c3, gs, e3, 8.0, 0.4)
	H.eq(int(fx.get("kills", 0)), 2, "double kill")
	H.eq(int(fx.get("ammo", -99)), 0, "Thesis Defense: fx.ammo 0 (one refund per shot even for 2 kills)")
	H.eq(String(fx.get("refund_reason", "")), "thesis_defense", "refund reason")
	H.ok(tough.count(&"apply_damage") == 1, "tough target was hit once")

	H.done(self)
