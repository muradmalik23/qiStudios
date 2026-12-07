extends SceneTree
## Weapon #11 Boilermaker Sledge (melee.gd): proves the GDD §1 numbers headless. Owner: weapons worker E.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w11_sledge.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const B := preload("res://entities/weapons/behaviors/melee.gd")
const ID := &"boilermaker_sledge"


func _initialize() -> void:
	_run.call_deferred()


func _ctx(w: Dictionary, stats: Dictionary, entry: Dictionary, now: float) -> RefCounted:
	var c: RefCounted = H.make_ctx(w, ID, stats, entry)
	c.set("deterministic", true)
	c.set("now", now)
	return c


func _fire(w: Dictionary, stats: Dictionary, entry: Dictionary, now: float, params: Dictionary = {}, dir: Vector3 = Vector3(0, 0, -1)) -> Dictionary:
	var ctx := _ctx(w, stats, entry, now)
	return B.server_fire(ctx, stats, entry, H.head_pos(w), dir, params)


func _bb(w: Dictionary) -> float:
	var p: Node = w.player
	var v: Variant = p.get("boiler_bucks")
	return float(v) if (v is int or v is float) else 0.0


func _clear(w: Dictionary) -> void:
	for d in (w.dummies as Array):
		if is_instance_valid(d):
			d.queue_free()
	(w.dummies as Array).clear()


func _run() -> void:
	var w := H.build(self, {"rig": false})
	await H.await_physics(self, 3)
	var stats := H.stats_for(ID, 0)
	stats["crit_chance"] = 0.0
	H.near(float(stats.get("damage", 0)), 95.0, 0.01, "swing damage 95 (Common)")
	H.eq(str(stats.get("damage_type", "")), "kinetic", "sledge damage type kinetic")
	H.near(B._p(stats, "swing_sec", 0), 0.8, 0.001, "swing every 0.8 s")
	H.near(B._p(stats, "slam_hold_sec", 0), 0.7, 0.001, "slam hold 0.7 s")
	H.near(B._p(stats, "slam_damage", 0), 220.0, 0.01, "slam 220")
	H.near(B._p(stats, "slam_radius", 0), 6.0, 0.001, "slam radius 6 m")
	H.near(B._p(stats, "slam_stagger", 0), 1.2, 0.001, "slam stagger 1.2 s")

	# ------------------------------------------------------------------ A: swing 95, 0.8 s cadence, cone
	var front := H.spawn_dummy(w, Vector3(0, 0, -1.8), 5000.0)
	var behind := H.spawn_dummy(w, Vector3(0, 0, 2.0), 5000.0)
	var far := H.spawn_dummy(w, Vector3(0, 0, -4.5), 5000.0)
	var side := H.spawn_dummy(w, Vector3(2.2, 0, 0.3), 5000.0)  # ~ 82 deg off the aim: outside the 70 deg arc
	await H.await_physics(self, 3)
	var e := H.fresh_entry(ID, stats)
	var fx1 := _fire(w, stats, e, 100.0)
	H.ok(bool(fx1.get("ok", false)), "swing accepted")
	H.eq(str(fx1.get("mode", "")), "swing", "tap = swing")
	H.eq(int(fx1.get("ammo", -1)), 0, "melee spends no ammo")
	H.eq(front.count(&"apply_damage"), 1, "robot 1.8 m in front is hit")
	H.near(float(front.last(&"apply_damage").get("amount", 0)), 95.0, 0.01, "swing deals 95")
	H.eq(str(front.last(&"apply_damage").get("type", "")), "kinetic", "swing is kinetic")
	H.eq(behind.count(&"apply_damage"), 0, "robot behind is not hit")
	H.eq(far.count(&"apply_damage"), 0, "robot 4.5 m away (reach 2.6) is not hit")
	H.eq(side.count(&"apply_damage"), 0, "robot outside the 70 deg arc is not hit")
	var fx2 := _fire(w, stats, e, 100.5)
	H.ok(not bool(fx2.get("ok", true)), "second swing 0.5 s later is rejected (0.8 s cadence)")
	H.eq(front.count(&"apply_damage"), 1, "rejected swing deals nothing")
	var fx3 := _fire(w, stats, e, 100.8)
	H.ok(bool(fx3.get("ok", false)), "swing 0.8 s later is accepted")
	H.eq(front.count(&"apply_damage"), 2, "second swing lands")
	_clear(w)
	await H.await_physics(self, 2)
	# Max 3 per swing.
	var crowd: Array = []
	for i in 5:
		crowd.append(H.spawn_dummy(w, Vector3(-0.8 + 0.4 * i, 0, -1.5 - 0.15 * i), 5000.0))
	await H.await_physics(self, 3)
	var ec := H.fresh_entry(ID, stats)
	var fxc := _fire(w, stats, ec, 200.0)
	var hit_n := 0
	for d in crowd:
		hit_n += 1 if d.count(&"apply_damage") > 0 else 0
	H.eq(hit_n, 3, "a swing hits at most 3 robots")
	H.eq((fxc.get("hits", []) as Array).size(), 3, "fx lists 3 hits")
	_clear(w)
	await H.await_physics(self, 2)

	# ------------------------------------------------------------------ B: slam 220, 6 m shockwave, falloff, stagger
	H.ok(not B.is_slam(stats, {"slam": true, "charged": true, "charge": 1.0}), "client slam/charged/charge flags alone are NOT trusted")
	H.ok(B.is_slam(stats, {"hold_sec": 0.7}), "hold 0.7 s = slam")
	H.ok(not B.is_slam(stats, {"hold_sec": 0.5}), "hold 0.5 s = swing")
	H.ok(B.is_slam(stats, {"host_hold_sec": 0.8, "hold_sec": 0.0}), "host_hold_sec 0.8 s = slam (preferred over hold_sec)")
	H.ok(not B.is_slam(stats, {"host_hold_sec": 0.2, "hold_sec": 5.0}), "host_hold_sec 0.2 s = swing even if client hold_sec lies")
	var s_near := H.spawn_dummy(w, Vector3(1.5, 0, 0), 5000.0)
	var s_mid := H.spawn_dummy(w, Vector3(0, 0, 4.25), 5000.0)
	var s_edge := H.spawn_dummy(w, Vector3(-5.8, 0, 0), 5000.0)
	var s_out := H.spawn_dummy(w, Vector3(0, 0, -7.0), 5000.0)
	await H.await_physics(self, 3)
	var es := H.fresh_entry(ID, stats)
	var fxs := _fire(w, stats, es, 300.0, {"hold_sec": 0.8})
	H.ok(bool(fxs.get("ok", false)), "slam accepted")
	H.eq(str(fxs.get("mode", "")), "slam", "mode slam")
	var c: Vector3 = fxs.get("c", Vector3(INF, INF, INF))
	H.near(c.y, 0.0, 0.05, "slam centre = ground point under the player (raycast)")
	H.near(Vector2(c.x, c.z).length(), 0.0, 0.05, "slam centre under the player")
	H.near(float(s_near.last(&"apply_damage").get("amount", 0)), 220.0, 0.01, "slam 220 at 1.5 m")
	H.near(float(s_mid.last(&"apply_damage").get("amount", 0)), 220.0 * 0.7, 0.05, "slam falloff: 154 at 4.25 m (linear 100%@2.5 -> 40%@6)")
	H.ok(s_edge.count(&"apply_damage") == 1 and float(s_edge.last(&"apply_damage").get("amount", 0)) >= 88.0, "slam still hits at 5.8 m (>= 88)")
	H.eq(s_out.count(&"apply_damage"), 0, "nothing at 7 m")
	H.near(float(s_near.get("stagger_timer")), 1.2, 0.05, "slam staggers 1.2 s (near)")
	H.near(float(s_edge.get("stagger_timer")), 1.2, 0.05, "slam staggers 1.2 s (edge)")
	H.near(float(s_out.get("stagger_timer")), 0.0, 0.001, "no stagger at 7 m")
	H.ok(s_mid.knockback_total.length() > 0.5, "shockwave knocks robots outward")
	H.near(B.slam_damage_at(stats, 6.0), 88.0, 0.01, "falloff edge 40% = 88 at 6 m")
	H.near(B.slam_damage_at(stats, 6.01), 0.0, 0.001, "0 beyond 6 m")
	_clear(w)
	await H.await_physics(self, 2)
	# Ground on a raised platform (not y = 0).
	var plat := H._box_body("Plat", Vector3(4, 1.5, 4), Vector3(30, 0.75, 30))
	w.root.add_child(plat)
	(w.player as Node3D).global_position = Vector3(30, 1.5, 30)
	await H.await_physics(self, 3)
	var cg := H.make_ctx(w, ID, stats, es)
	var gp: Vector3 = B.ground_below(cg, Vector3(30, 3.1, 30))
	H.near(gp.y, 1.5, 0.05, "ground_below finds the platform top (y=1.5), not y=0")
	(w.player as Node3D).global_position = Vector3.ZERO
	await H.await_physics(self, 2)

	# ------------------------------------------------------------------ C: brittle x3 (not x9) + rivet +10 BB
	var fr := H.spawn_dummy(w, Vector3(0, 0, -1.8), 5000.0)
	await H.await_physics(self, 2)
	fr.apply_brittle_frozen()
	H.ok(fr.is_brittle_frozen(), "dummy is BRITTLE_FROZEN")
	var bb0 := _bb(w)
	var eb := H.fresh_entry(ID, stats)
	_fire(w, stats, eb, 400.0)
	var lc: Dictionary = fr.last(&"apply_damage")
	H.near(float(lc.get("amount", 0)), 95.0, 0.01, "behavior passes 95 to a frozen robot (no own x3)")
	H.near(float(lc.get("dealt", 0)), 285.0, 0.01, "EnemyBase brittle shatter -> 285 dealt (x3, not x9)")
	H.ok(bool(lc.get("shatter", false)), "freeze shattered")
	H.near(_bb(w) - bb0, 10.0, 0.001, "+10 BB rivet for the frozen hit")
	_fire(w, stats, eb, 401.0)
	H.near(float(fr.last(&"apply_damage").get("dealt", 0)), 95.0, 0.01, "next swing (freeze consumed) = 95")
	H.near(_bb(w) - bb0, 10.0, 0.001, "no rivet on a non-frozen robot")
	fr.apply_brittle_frozen()
	_fire(w, stats, eb, 402.0, {"hold_sec": 0.8})
	H.near(float(fr.last(&"apply_damage").get("amount", 0)), 220.0, 0.01, "slam passes 220 to a frozen robot")
	H.near(float(fr.last(&"apply_damage").get("dealt", 0)), 660.0, 0.01, "frozen slam -> 660 (x3, not 1980)")
	H.near(_bb(w) - bb0, 20.0, 0.001, "slam on a frozen robot: another +10 BB")
	_clear(w)
	await H.await_physics(self, 2)

	# ------------------------------------------------------------------ D: perks
	var s3 := H.stats_for(ID, 3)
	s3["crit_chance"] = 0.0
	H.ok(B.has_perk(s3, "strike_while_hot"), "tier 3 has Strike While Hot")
	H.near(B._p(s3, "slam_hold_sec", 0), 0.45, 0.001, "Strike While Hot: slam hold 0.45 s")
	H.ok(B.is_slam(s3, {"hold_sec": 0.5}), "Strike While Hot: 0.5 s hold is a slam")
	var s4 := H.stats_for(ID, 4)
	s4["crit_chance"] = 0.0
	H.ok(B.has_perk(s4, "earn_your_rivets"), "tier 4 has Earn Your Rivets")
	var fr4 := H.spawn_dummy(w, Vector3(0, 0, -1.8), 50000.0)
	var weak := H.spawn_dummy(w, Vector3(1.2, 0, 0.5), 100.0)
	var weak2 := H.spawn_dummy(w, Vector3(-1.2, 0, 0.5), 100.0)
	await H.await_physics(self, 2)
	fr4.apply_brittle_frozen()
	var bb1 := _bb(w)
	var heals0: int = (w.player.get("heals") as Array).size()
	var e4 := H.fresh_entry(ID, s4)
	var fx4 := _fire(w, s4, e4, 500.0, {"hold_sec": 0.8})
	H.near(_bb(w) - bb1, 25.0, 0.001, "Earn Your Rivets: frozen rivet pays 25 BB")
	H.ok(not weak.is_alive() and not weak2.is_alive(), "slam kills two weak robots")
	H.near(float(fx4.get("heal", 0)), 20.0, 0.001, "Earn Your Rivets: 10 HP per slam kill (2 kills = 20)")
	var heals: Array = w.player.get("heals")
	H.ok(heals.size() > heals0, "player.heal called")
	_clear(w)
	await H.await_physics(self, 2)

	# ------------------------------------------------------------------ E: real enemy integration (brittle x3 on EnemyBase)
	for path in ["res://entities/enemies/StarshipEnforcer.tscn", "res://entities/enemies/HeavyQuadMech.tscn"]:
		if not ResourceLoader.exists(path):
			H.ok(false, "missing " + path)
			continue
		var en: Node3D = (load(path) as PackedScene).instantiate()
		w.root.add_child(en)
		en.global_position = Vector3(0, 0, -2.0)
		await H.await_physics(self, 4)
		# Raise HP so one plain + one brittle swing can never kill it: the x3 check must always run (no skip-on-kill).
		en.set(&"max_hp", 5000.0)
		en.set(&"hp", 5000.0)
		en.set_physics_process(false)
		var hp0 := float(en.get("hp")) + float(en.get("shield") if en.get("shield") != null else 0.0)
		var er := H.fresh_entry(ID, stats)
		_fire(w, stats, er, 600.0)
		var hp1 := float(en.get("hp")) + float(en.get("shield") if en.get("shield") != null else 0.0) if is_instance_valid(en) else 0.0
		var plain := hp0 - hp1
		var swing_dmg := float(stats.get("damage", 0))
		H.near(plain, swing_dmg, 0.5, "%s takes exactly one plain swing (%.1f of %.0f, kinetic, no weakpoint)" % [path.get_file(), plain, swing_dmg])
		var alive1 := is_instance_valid(en) and hp1 > 0.0 and not (en.has_method(&"is_alive") and not bool(en.call(&"is_alive")))
		H.ok(alive1, "%s survives the plain swing at 5000 HP" % path.get_file())
		H.ok(en.has_method(&"apply_brittle_frozen"), "%s exposes apply_brittle_frozen" % path.get_file())
		if alive1 and en.has_method(&"apply_brittle_frozen") and plain > 0.0:
			en.call(&"apply_brittle_frozen")
			var bbr := _bb(w)
			_fire(w, stats, er, 601.0)
			var hp2 := float(en.get("hp")) + float(en.get("shield") if en.get("shield") != null else 0.0) if is_instance_valid(en) else 0.0
			var brittle := hp1 - hp2
			var dead := not is_instance_valid(en) or (en.has_method(&"is_alive") and not bool(en.call(&"is_alive")))
			H.ok(not dead, "%s survives the brittle swing at 5000 HP" % path.get_file())
			H.near(brittle, plain * 3.0, 1.0, "%s brittle swing = x3 of a plain swing (%.0f vs %.0f), not x9" % [path.get_file(), brittle, plain])
			H.near(_bb(w) - bbr, 10.0, 0.001, "%s frozen hit pays the +10 BB rivet" % path.get_file())
		if is_instance_valid(en):
			en.queue_free()
		await H.await_physics(self, 3)

	# ------------------------------------------------------------------ RIG: H.fire_at -> WeaponRig host path -> server_fire
	(w.root as Node).queue_free()
	await H.await_physics(self, 3)
	var wr := H.build(self, {})
	await H.await_physics(self, 3)
	var rig: Node = wr.rig
	if rig == null or not rig.has_method(&"server_fire_direct"):
		H.ok(false, "rig mode: WeaponRig with server_fire_direct present")
	else:
		var rslot := StringName(str(H.db().call(&"get_def", ID).get("slot", "melee")))
		H.ok(bool(rig.call(&"give_weapon", rslot, ID, 0)), "rig: give_weapon(%s, sledge)" % rslot)
		rig.call(&"switch_slot", rslot)
		await H.await_physics(self, 3)
		var rs := H.spawn_dummy(wr, Vector3(0, 0, -1.8), 5000.0)
		await H.await_physics(self, 3)
		var rfx: Dictionary = H.fire_at(rig, rslot, Vector3(0, 0, -1))
		# The rig ctx is not deterministic: a weapon crit roll may multiply by crit_mult.
		var cm := float((rig.call(&"get_stats", rslot) as Dictionary).get("crit_mult", 1.5))
		var rst: Dictionary = rig.call(&"get_stats", rslot)
		print("RIG sledge stats: tier=", rst.get("tier"), " damage=", rst.get("damage"), " slam=", (rst.get("params", {}) as Dictionary).get("slam_damage"), " mult=", (wr.player as Node).call(&"get_outgoing_damage_mult"), " crit_chance=", rst.get("crit_chance"))
		# Expected numbers come from the rig's own compute_stats (give_weapon may roll the tier up; Common = 95 / 220).
		var sw_base := float(rst.get("damage", 95.0))
		var sl_base := float((rst.get("params", {}) as Dictionary).get("slam_damage", 220.0))
		H.near(sw_base / 95.0, sl_base / 220.0, 0.001, "rig: swing and slam scale together with the tier (x%.2f)" % (sw_base / 95.0))
		var amt_ok := func(a: float, base: float) -> bool: return absf(a - base) < 0.6 or absf(a - base * cm) < 0.6
		H.ok(bool(rfx.get("ok", false)), "rig: swing through server_fire_direct (%s)" % str(rfx.get("reason", "")))
		H.eq(rs.count(&"apply_damage"), 1, "rig: swing hits the robot in front once")
		if rs.count(&"apply_damage") > 0:
			var a1 := float(rs.last(&"apply_damage").get("amount", 0.0))
			H.ok(amt_ok.call(a1, sw_base), "rig: swing = rig stats damage %.1f (or crit x%.2f) -> %.1f" % [sw_base, cm, a1])
		await H.await_sec(self, 0.9)
		var rn := H.spawn_dummy(wr, Vector3(1.5, 0, 1.0), 5000.0)  # 1.8 m away, behind/side: only the slam AoE reaches it
		var rf := H.spawn_dummy(wr, Vector3(0, 0, 5.0), 5000.0)  # 5 m: falloff zone
		await H.await_physics(self, 3)
		var rfx2: Dictionary = H.fire_at(rig, rslot, Vector3(0, 0, -1), {"slam": true, "hold_sec": 0.8})
		H.ok(bool(rfx2.get("ok", false)), "rig: slam through server_fire_direct (%s, slam=%s)" % [str(rfx2.get("reason", "")), str(rfx2.get("slam", "?"))])
		var an := float(rn.last(&"apply_damage").get("amount", 0.0)) if rn.count(&"apply_damage") > 0 else 0.0
		H.ok(rn.count(&"apply_damage") == 1 and amt_ok.call(an, sl_base), "rig: full slam damage %.1f at 1.8 m (got %d hits, %.1f)" % [sl_base, rn.count(&"apply_damage"), an])
		var exp5 := sl_base * lerpf(1.0, 0.4, (5.0 - 2.5) / (6.0 - 2.5))
		var af := float(rf.last(&"apply_damage").get("amount", 0.0)) if rf.count(&"apply_damage") > 0 else 0.0
		H.ok(rf.count(&"apply_damage") == 1 and amt_ok.call(af, exp5), "rig: slam falloff at 5 m (~%.0f, got %.1f)" % [exp5, af])
	H.done(self)
