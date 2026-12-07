extends SceneTree
## Weapon #12 Unfinished-P Boomerang (boomerang.gd + BoomerangProjectile.gd): proves the GDD §1 numbers headless.
## Owner: weapons worker E.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w12_boomerang.gd
## The projectile is host-simulated in _physics_process (real time), so this test drives it with real physics frames.

const H := preload("res://tests/pve/weapons/_harness.gd")
const B := preload("res://entities/weapons/behaviors/boomerang.gd")
const PROJ := preload("res://entities/weapons/world/BoomerangProjectile.gd")
const ID := &"unfinished_p_boomerang"
const DIR := Vector3(1, 0, 0)  # +X: open range (the harness wall is at z = -20)


func _initialize() -> void:
	_run.call_deferred()


func _ctx(w: Dictionary, stats: Dictionary, entry: Dictionary) -> RefCounted:
	var c: RefCounted = H.make_ctx(w, ID, stats, entry)
	c.set("deterministic", true)
	return c


func _throw(w: Dictionary, stats: Dictionary, entry: Dictionary, params: Dictionary = {}, dir: Vector3 = DIR) -> Dictionary:
	return B.server_fire(_ctx(w, stats, entry), stats, entry, H.head_pos(w), dir, params)


func _node(w: Dictionary, uid: int) -> Node3D:
	if uid == 0:
		return null
	var n: Node = (w.root as Node).find_child("Boomerang_%d" % uid, true, false)
	return n as Node3D


func _primary(w: Dictionary, entry: Dictionary) -> Node3D:
	var st: Dictionary = entry.get("state", {})
	return _node(w, int(st.get("uid", 0)))


func _done(n: Node3D) -> bool:
	return n == null or not is_instance_valid(n) or int(n.get(&"phase")) == 2


## Waits until the node reaches `phase` (or is done). Returns false on timeout.
func _wait_phase(n: Node3D, phase: int, timeout: float = 6.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not _done(n) and int(n.get(&"phase")) < phase:
		if (Time.get_ticks_msec() - t0) / 1000.0 > timeout:
			return false
		await physics_frame
	return not _done(n) or phase == 2


func _wait_done(n: Node3D, timeout: float = 8.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not _done(n):
		if (Time.get_ticks_msec() - t0) / 1000.0 > timeout:
			return false
		await physics_frame
	return true


func _out_point(origin: Vector3, u: float, range_m: float = 25.0) -> Vector3:
	# Analytic out leg for DIR = +X: right = DIR x UP = +Z, lateral = LATERAL_FRAC * range (banana curve).
	return origin + DIR * range_m * sin(PI * 0.5 * u) + Vector3(0, 0, 1) * range_m * PROJ.LATERAL_FRAC * u * u


func _legs(n: Node3D, target: Node) -> Array:
	var out: Array = []
	if n == null or not is_instance_valid(n):
		return out
	for h: Variant in (n.get(&"hit_log") as Array):
		if (h as Dictionary).get("t") == target:
			out.append(h)
	return out


func _run() -> void:
	var w := H.build(self, {"rig": false})
	await H.await_physics(self, 3)
	var origin := H.head_pos(w)
	var stats := H.stats_for(ID, 0)
	stats["crit_chance"] = 0.0
	# Expected numbers come from the def (A owns balance): compute_stats must pass them through unchanged at Common.
	var def: Dictionary = H.db().call(&"get_def", ID)
	var DMG := float(def.get("damage", 0))
	var BKD := float((def.get("params", {}) as Dictionary).get("back_damage", 0))
	H.ok(DMG > 0.0 and BKD > 0.0, "def has out damage %.0f and back damage %.0f" % [DMG, BKD])
	H.near(float(stats.get("damage", 0)), DMG, 0.01, "out damage %.0f (Common)" % DMG)
	H.near(B._p(stats, "back_damage", 0), BKD, 0.01, "back damage %.0f" % BKD)
	H.near(B.range_of(stats), 25.0, 0.001, "range 25 m")
	H.eq(int(B._p(stats, "max_hits_each_way", 0)), 4, "max 4 targets each way")
	H.near(B._p(stats, "cooldown", 0), 1.2, 0.001, "cooldown 1.2 s")
	H.near(B._p(stats, "catch_window", 0), 0.25, 0.001, "catch window 0.25 s")
	H.near(B.half_window(stats), 0.125, 0.0001, "window centred on arrival (+-0.125 s)")
	H.near(B._p(stats, "catch_bonus", 0), 0.5, 0.001, "perfect catch +50%")

	# ------------------------------------------------------------------ A: 70 out + 70 back on the same robot
	var dl := H.spawn_dummy(w, _out_point(origin, 0.2) * Vector3(1, 0, 1), 5000.0)
	await H.await_physics(self, 3)
	var e1 := H.fresh_entry(ID, stats)
	var f1 := _throw(w, stats, e1)
	H.ok(bool(f1.get("ok", false)), "throw accepted")
	var p1 := _primary(w, e1)
	H.ok(p1 != null, "a BoomerangProjectile was spawned under the world")
	H.ok(bool((e1.state as Dictionary).get("in_flight", false)), "entry.state.in_flight while flying")
	# Can't throw while in flight (out leg).
	H.ok(not B.can_fire(e1, stats), "can_fire false on the out leg")
	var f1b := _throw(w, stats, e1)
	H.ok(not bool(f1b.get("ok", true)), "second throw while in flight is rejected")
	H.eq(str(f1b.get("why", "")), "in_flight", "rejection reason in_flight")
	await _wait_phase(p1, 1)
	if not _done(p1):
		var apex: Vector3 = p1.get(&"apex")
		H.near(Vector2(apex.x - origin.x, apex.z - origin.z).length(), 25.0 * sqrt(1.0 + PROJ.LATERAL_FRAC * PROJ.LATERAL_FRAC), 0.8, "apex of the arc ~25 m out (plus the curve drift)")
		var side := apex.z - origin.z
		H.ok(side >= 25.0 * PROJ.LATERAL_FRAC * 0.9, "banana curve: apex %.1f m to the side of the aim line" % side)
		var mid_back: Vector3 = p1.call(&"back_pos", 0.5, p1.call(&"hand_pos"))
		var chord_mid := (apex + (p1.call(&"hand_pos") as Vector3)) * 0.5
		H.ok(mid_back.z - chord_mid.z >= 3.0, "return leg bows out sideways (%.1f m off the straight chord)" % (mid_back.z - chord_mid.z))
		# Put the robot on the return path so the back leg crosses it too.
		var bp: Vector3 = p1.call(&"back_pos", 0.55, p1.call(&"hand_pos"))
		(dl as Node3D).global_position = Vector3(bp.x, 0.0, bp.z)
		H.ok(B.can_fire(e1, stats), "can_fire true on the return leg (catch attempt allowed)")
	var log1: Array = _legs(p1, dl)
	await _wait_done(p1)
	var calls: Array = dl.damage_calls()
	H.eq(calls.size(), 2, "same robot hit once out + once back")
	if calls.size() >= 2:
		H.near(float(calls[0].get("amount", 0)), DMG, 0.01, "out leg %.0f" % DMG)
		H.near(float(calls[1].get("amount", 0)), BKD, 0.01, "back leg %.0f" % BKD)
		H.eq(str(calls[0].get("type", "")), "kinetic", "kinetic damage")
	H.ok(log1.size() >= 1 and str((log1[0] as Dictionary).get("leg", "")) == "out", "hit_log first leg = out")
	H.ok(not bool((e1.state as Dictionary).get("in_flight", true)), "auto-caught: in_flight false")
	H.near(float(e1.get("cooldown", 0.0)), 1.2, 0.001, "auto-catch starts the 1.2 s cooldown")
	await H.await_sec(self, 0.3)  # leave the late half of the catch window first (a press right at arrival is a perfect catch)
	var fcd := _throw(w, stats, e1)
	H.eq(str(fcd.get("why", "")), "cooldown", "throw during the cooldown is rejected")
	B.tick_entry(e1, stats, 0.6, false)
	H.ok(not B.can_fire(e1, stats), "still cooling at 0.6 s")
	B.tick_entry(e1, stats, 0.61, false)
	H.ok(B.can_fire(e1, stats), "ready again after 1.2 s")
	dl.queue_free()
	await H.await_physics(self, 2)

	# ------------------------------------------------------------------ B: max 4 per leg + returns to the moving thrower
	var line: Array = []
	for x in [4.0, 7.0, 10.0, 13.0, 16.0, 19.0]:
		var u := asin(x / 25.0) / (PI * 0.5)
		line.append(H.spawn_dummy(w, _out_point(origin, u) * Vector3(1, 0, 1), 5000.0))
	await H.await_physics(self, 3)
	var e2 := H.fresh_entry(ID, stats)
	_throw(w, stats, e2)
	var p2 := _primary(w, e2)
	await _wait_phase(p2, 1)
	var out_hits := 0
	if not _done(p2):
		for h: Variant in (p2.get(&"hit_log") as Array):
			if str((h as Dictionary).get("leg", "")) == "out":
				out_hits += 1
		# Thrower walks 5 m sideways during the return.
		(w.player as Node3D).global_position = Vector3(0, 0, 5)
	H.eq(out_hits, 4, "6 robots on the out path -> exactly 4 hit on the out leg")
	var near_four := 0
	for i in 4:
		near_four += 1 if (line[i] as Node).count(&"apply_damage") >= 1 else 0
	H.eq(near_four, 4, "the first 4 robots along the path are the ones hit")
	var last_pos := Vector3.ZERO
	var t0 := Time.get_ticks_msec()
	while not _done(p2) and (Time.get_ticks_msec() - t0) < 8000:
		last_pos = p2.global_position
		await physics_frame
	var hand := (w.player as Node3D).global_position + Vector3(0, 1.35, 0)
	if (w.player as Node).has_method(&"get_aim_origin"):
		hand = ((w.player as Node).call(&"get_aim_origin") as Vector3) + Vector3(0, -0.25, 0)
	H.ok(last_pos.distance_to(hand) <= 2.0, "boomerang homed on the thrower's CURRENT position (%.2f m from the hand)" % last_pos.distance_to(hand))
	H.ok(not bool((e2.state as Dictionary).get("in_flight", true)), "caught after homing")
	(w.player as Node3D).global_position = Vector3.ZERO
	for d in line:
		(d as Node).queue_free()
	await H.await_physics(self, 3)

	# ------------------------------------------------------------------ C: perfect catch inside the window -> instant +50% rethrow
	var e3 := H.fresh_entry(ID, stats)
	_throw(w, stats, e3)
	var p3 := _primary(w, e3)
	var uid3 := int((e3.state as Dictionary).get("uid", 0))
	await _wait_phase(p3, 1)
	var t1 := Time.get_ticks_msec()
	while not _done(p3) and float(p3.call(&"eta")) > 0.08 and (Time.get_ticks_msec() - t1) < 6000:
		await physics_frame
	var eta3 := float(p3.call(&"eta")) if not _done(p3) else -1.0
	var f3 := _throw(w, stats, e3)
	H.ok(eta3 >= 0.0 and eta3 <= 0.125, "press arrives inside the window (eta %.3f s <= 0.125)" % eta3)
	H.ok(bool(f3.get("ok", false)), "perfect catch accepted")
	H.ok(bool(f3.get("perfect", false)), "fx.perfect")
	H.near(float(f3.get("mult", 0)), 1.5, 0.001, "perfect rethrow multiplier 1.5")
	H.ok(is_instance_valid(p3) and bool(p3.get(&"arrived_perfect")), "old boomerang caught instantly (arrived_perfect)")
	var p3b := _primary(w, e3)
	H.ok(p3b != null and int((e3.state as Dictionary).get("uid", 0)) != uid3, "instantly re-thrown (new flight)")
	if p3b != null:
		H.near(float(p3b.get(&"dmg_out")), DMG * 1.5, 0.01, "rethrow out damage %.0f (+50%%)" % (DMG * 1.5))
		H.near(float(p3b.get(&"dmg_back")), BKD * 1.5, 0.01, "rethrow back damage %.0f (+50%%)" % (BKD * 1.5))
	H.near(float(e3.get("cooldown", 0.0)), 0.0, 0.001, "no cooldown after a perfect catch")
	await _wait_done(p3b)

	# ------------------------------------------------------------------ D: early press -> rejected + fumble (no bonus)
	var e4 := H.fresh_entry(ID, stats)
	_throw(w, stats, e4)
	var p4 := _primary(w, e4)
	await _wait_phase(p4, 1)
	var t2 := Time.get_ticks_msec()
	while not _done(p4) and float(p4.call(&"eta")) < 0.4 and (Time.get_ticks_msec() - t2) < 3000:
		await physics_frame
	var f4 := _throw(w, stats, e4)
	H.ok(not bool(f4.get("ok", true)), "early press (eta %.2f s) rejected" % float(f4.get("eta", -1)))
	H.eq(str(f4.get("why", "")), "early", "rejection reason early")
	var t3 := Time.get_ticks_msec()
	while not _done(p4) and float(p4.call(&"eta")) > 0.08 and (Time.get_ticks_msec() - t3) < 6000:
		await physics_frame
	var f4b := _throw(w, stats, e4)
	H.ok(not bool(f4b.get("ok", true)), "after a fumble, even an in-window press gets no perfect catch")
	await _wait_done(p4)
	H.near(float(e4.get("cooldown", 0.0)), 1.2, 0.001, "fumbled flight auto-catches with the normal cooldown")

	# ------------------------------------------------------------------ E: late press just after arrival (<= 0.125 s) is still perfect
	var e5 := H.fresh_entry(ID, stats)
	_throw(w, stats, e5)
	var p5 := _primary(w, e5)
	await _wait_done(p5)
	var since5 := Time.get_ticks_msec() / 1000.0 - float((e5.state as Dictionary).get("arrive_t", 0.0))
	var f5 := _throw(w, stats, e5)
	H.ok(since5 <= 0.125, "press %.3f s after arrival (inside the late half of the window)" % since5)
	H.ok(bool(f5.get("perfect", false)), "late in-window press = perfect catch")
	H.near(float(e5.get("cooldown", -1.0)), 0.0, 0.001, "late perfect skips the cooldown")
	await _wait_done(_primary(w, e5))

	var e6 := H.fresh_entry(ID, stats)
	_throw(w, stats, e6)
	await _wait_done(_primary(w, e6))
	await H.await_sec(self, 0.3)
	var f6 := _throw(w, stats, e6, {"catch": true})
	H.ok(not bool(f6.get("ok", true)) and not bool(f6.get("perfect", false)), "press 0.3 s after arrival: outside the window, no bonus (%s)" % str(f6.get("why", "")))

	# ------------------------------------------------------------------ F: perks
	var s3 := H.stats_for(ID, 3)
	s3["crit_chance"] = 0.0
	var sc_range := float((((def.get("perks", {}) as Dictionary).get("senior", {}) as Dictionary).get("params", {}) as Dictionary).get("range_m", 25.0))
	H.near(B.range_of(s3), sc_range, 0.001, "Scope Creep: range %.0f m (from the def)" % sc_range)
	H.eq(int(B._p(s3, "max_hits_each_way", 0)), 6, "Scope Creep: 6 targets each way")
	H.ok(not B.has_grad_split(s3), "tier 3: no split yet")
	var e7 := H.fresh_entry(ID, s3)
	_throw(w, s3, e7)
	var p7 := _primary(w, e7)
	if p7 != null:
		H.near(float(p7.get(&"range_m")), sc_range, 0.001, "projectile flies %.0f m" % sc_range)
		H.eq(int(p7.get(&"max_hits")), 6, "projectile max_hits 6")
	await _wait_done(p7)

	var s4 := H.stats_for(ID, 4)
	s4["crit_chance"] = 0.0
	H.ok(B.has_grad_split(s4), "tier 4 has Finished P")
	var e8 := H.fresh_entry(ID, s4)
	var f8 := _throw(w, s4, e8)
	H.eq(int(f8.get("n", 0)), 3, "Finished P: splits into 3")
	var uids: Array = (e8.state as Dictionary).get("uids", [])
	H.eq(uids.size(), 3, "3 boomerang uids tracked")
	var nodes: Array = []
	for u: Variant in uids:
		var nn := _node(w, int(u))
		if nn != null:
			nodes.append(nn)
	H.eq(nodes.size(), 3, "3 BoomerangProjectile nodes in the world")
	var prim := 0
	var max_ang := 0.0
	for nn: Variant in nodes:
		prim += 1 if bool((nn as Node).get(&"primary")) else 0
		max_ang = maxf(max_ang, rad_to_deg(DIR.angle_to((nn as Node).get(&"fwd"))))
	H.eq(prim, 1, "exactly one primary (catch target)")
	H.near(max_ang, B.split_spread(s4), 0.5, "side boomerangs %.0f deg off the aim" % B.split_spread(s4))
	for nn: Variant in nodes:
		await _wait_done(nn as Node3D)
	H.ok(not bool((e8.state as Dictionary).get("in_flight", true)), "split throw fully caught")

	# ------------------------------------------------------------------ H: catch window runs on the injected ctx clock
	var fake := {"t": 1000.0}
	var clk := func() -> float: return float(fake["t"])
	var e9 := H.fresh_entry(ID, stats)
	var c9 := _ctx(w, stats, e9)
	c9.set_meta(&"clock", clk)
	B.server_fire(c9, stats, e9, H.head_pos(w), DIR, {})
	var p9 := _primary(w, e9)
	H.ok(p9 != null and (p9.get(&"clock") as Callable).is_valid(), "projectile received the ctx clock")
	H.near(float((e9.state as Dictionary).get("throw_t", 0.0)), 1000.0, 0.0001, "throw_t from the ctx clock")
	fake["t"] = 1001.0  # the injected clock advances 1 s during the flight
	await _wait_done(p9)
	H.near(float((e9.state as Dictionary).get("arrive_t", 0.0)), 1001.0, 0.0001, "arrive_t from the ctx clock (not wall time)")
	await H.await_sec(self, 0.4)  # wall time passes; the injected clock does not
	fake["t"] = 1001.1
	var c9b := _ctx(w, stats, e9)
	c9b.set_meta(&"clock", clk)
	var f9 := B.server_fire(c9b, stats, e9, H.head_pos(w), DIR, {})
	H.ok(bool(f9.get("perfect", false)), "ctx clock +0.10 s after arrival -> perfect (0.4 s of wall time ignored)")
	await _wait_done(_primary(w, e9))
	var e10 := H.fresh_entry(ID, stats)
	fake["t"] = 2000.0
	var c10 := _ctx(w, stats, e10)
	c10.set_meta(&"clock", clk)
	B.server_fire(c10, stats, e10, H.head_pos(w), DIR, {})
	fake["t"] = 2001.0
	await _wait_done(_primary(w, e10))
	fake["t"] = 2001.2
	var c10b := _ctx(w, stats, e10)
	c10b.set_meta(&"clock", clk)
	var f10 := B.server_fire(c10b, stats, e10, H.head_pos(w), DIR, {"catch": true})
	H.ok(not bool(f10.get("ok", true)) and not bool(f10.get("perfect", false)), "ctx clock +0.20 s after arrival -> outside the window (%s)" % str(f10.get("why", "")))

	# ------------------------------------------------------------------ G: real enemy integration
	for path in ["res://entities/enemies/StarshipEnforcer.tscn", "res://entities/enemies/HeavyQuadMech.tscn"]:
		if not ResourceLoader.exists(path):
			H.ok(false, "missing " + path)
			continue
		var en: Node3D = (load(path) as PackedScene).instantiate()
		w.root.add_child(en)
		en.global_position = _out_point(origin, 0.25) * Vector3(1, 0, 1)
		await H.await_physics(self, 4)
		en.set_physics_process(false)  # freeze the AI so it stays on the analytic flight path
		en.global_position = _out_point(origin, 0.25) * Vector3(1, 0, 1)
		en.set(&"max_hp", 5000.0)  # can't die mid-test: the damage sum below must be exact
		en.set(&"hp", 5000.0)
		await H.await_physics(self, 2)
		var hp0 := float(en.get("hp")) + float(en.get("shield") if en.get("shield") != null else 0.0)
		var er := H.fresh_entry(ID, stats)
		_throw(w, stats, er, {}, DIR)  # the robot stands on the analytic curved out path
		var pr := _primary(w, er)
		var hit := false
		var expect := 0.0
		var t4 := Time.get_ticks_msec()
		while not _done(pr) and (Time.get_ticks_msec() - t4) < 8000:
			if not hit and _legs(pr, en).size() > 0:
				hit = true
			if pr != null and is_instance_valid(pr):
				expect = 0.0
				for hl: Dictionary in (pr.get(&"hit_log") as Array):
					if hl.get("t") == en:
						expect += float(hl.get("dmg", 0.0))
						var want := DMG if str(hl.get("leg", "")) == "out" else BKD
						if absf(float(hl.get("dmg", 0.0)) - want) > 0.01:
							H.ok(false, "%s %s-leg hit is %.1f, want %.0f" % [path.get_file(), str(hl.get("leg", "")), float(hl.get("dmg", 0.0)), want])
			await physics_frame
		var hp1 := 0.0
		if is_instance_valid(en):
			hp1 = float(en.get("hp")) + float(en.get("shield") if en.get("shield") != null else 0.0)
		H.ok(hit, "%s is struck by the boomerang" % path.get_file())
		H.ok(is_instance_valid(en), "%s survives at 5000 HP" % path.get_file())
		H.ok(expect >= DMG - 0.01, "%s logged at least the out-leg hit (%.0f)" % [path.get_file(), expect])
		H.near(hp0 - hp1, expect, 0.5, "%s HP drop equals the logged leg damage exactly (%.1f vs %.1f)" % [path.get_file(), hp0 - hp1, expect])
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
		H.ok(bool(rig.call(&"give_weapon", rslot, ID, 0)), "rig: give_weapon(%s, boomerang)" % rslot)
		rig.call(&"switch_slot", rslot)
		await H.await_physics(self, 3)
		var ro := H.head_pos(wr)
		var rd := H.spawn_dummy(wr, _out_point(ro, 0.2) * Vector3(1, 0, 1), 5000.0)
		await H.await_physics(self, 3)
		var rfx: Dictionary = H.fire_at(rig, rslot, DIR)
		H.ok(bool(rfx.get("ok", false)), "rig: throw accepted through server_fire_direct (%s)" % str(rfx.get("reason", rfx.get("why", ""))))
		var rentry: Dictionary = rig.call(&"get_slot_entry", rslot)
		var rp := _primary(wr, rentry)
		H.ok(rp != null, "rig: BoomerangProjectile spawned")
		var rfx2: Dictionary = H.fire_at(rig, rslot, DIR)
		H.ok(not bool(rfx2.get("ok", true)), "rig: second throw while in flight rejected")
		await _wait_phase(rp, 1)
		if not _done(rp):
			var rbp: Vector3 = rp.call(&"back_pos", 0.55, rp.call(&"hand_pos"))
			(rd as Node3D).global_position = Vector3(rbp.x, 0.0, rbp.z)  # stand on the return path too
		await _wait_done(rp)
		await H.await_physics(self, 2)
		rentry = rig.call(&"get_slot_entry", rslot)  # re-read (the rig may hand out copies)
		var rcalls: Array = rd.damage_calls()
		H.eq(rcalls.size(), 2, "rig: robot on the curved path hit out + back")
		if rcalls.size() >= 2:
			var rst12: Dictionary = rig.call(&"get_stats", rslot)
			var r_out := float(rst12.get("damage", DMG))
			var r_back := B._p(rst12, "back_damage", BKD)
			H.near(float(rcalls[0].get("amount", 0)) + float(rcalls[1].get("amount", 0)), r_out + r_back, 0.01, "rig: out %.1f + back %.1f (rig stats, tier %s)" % [r_out, r_back, str(rst12.get("tier"))])
		H.ok(not bool((rentry.get("state", {}) as Dictionary).get("in_flight", true)), "rig: caught (in_flight false)")
	H.done(self)
