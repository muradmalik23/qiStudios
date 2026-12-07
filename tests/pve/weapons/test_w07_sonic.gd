extends SceneTree
## Weapon #7 Train-Whistle Sonic Cannon (cone.gd) â€” proves GDD Â§1 numbers headless. Owner: weapons worker D.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w07_sonic.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const C := preload("res://entities/weapons/behaviors/cone.gd")
const ID := &"train_whistle_cannon"
const O := Vector3(0, 0.9, 0)

var _events: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _on_dmg(_a = null, _b = null, _c = null, _d = null, _e = null, _f = null) -> void:
	_events += 1


func _ctx(w: Dictionary, stats: Dictionary, entry: Dictionary) -> RefCounted:
	var c: RefCounted = H.make_ctx(w, ID, stats, entry)
	c.set("deterministic", true)
	return c


func _yaw(deg: float, dist: float) -> Vector3:
	var r := deg_to_rad(deg)
	return Vector3(sin(r) * dist, 0, -cos(r) * dist)


func _free(arr: Array) -> void:
	for n in arr:
		if is_instance_valid(n):
			n.queue_free()


func _run() -> void:
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.connect(&"damage_dealt", _on_dmg)
	var w := H.build(self, {"rig": false, "wall_z": -40})
	var stats := H.stats_for(ID, 0)
	var p := C._params(stats)
	H.eq(String(stats.get("kind", "")), "cone", "def kind cone")
	H.eq(String(stats.get("damage_type", "")), "sonic", "damage type sonic (lead ruling #1)")
	H.near(float(stats.get("damage", 0)), 160.0, 0.001, "160 per blast")
	H.near(float(stats.get("range_m", 0)), 18.0, 0.001, "range 18 m")
	H.near(C._f(p, "cone_deg", 0), 40.0, 0.001, "cone 40 deg")
	H.near(float(stats.get("charge_sec", 0)), 0.6, 0.001, "charge 0.6 s")
	H.near(C.charges_max(stats), 3.0, 0.001, "3 charges")
	H.near(float(stats.get("reserve", 0)), 24.0, 0.001, "reserve 24 (A balance pass)")
	H.near(C._f(C._params(stats), "charge_regen_sec", 0), 3.0, 0.001, "charge regen 3 s (A balance pass)")

	# --- Scenario 1: cone membership + full charge.
	var d15 := H.spawn_dummy(w, _yaw(15, 10), 900.0, 0.0, {"name": "In15_900hp"})
	var d28 := H.spawn_dummy(w, _yaw(28, 9), 900.0, 0.0, {"name": "Out28"})
	var d17 := H.spawn_dummy(w, Vector3(0, 0, -17), 1500.0, 0.0, {"name": "In17m_1500hp"})
	var d20 := H.spawn_dummy(w, Vector3(-1.5, 0, -19.94), 900.0, 0.0, {"name": "Out20m"})
	var dbk := H.spawn_dummy(w, Vector3(0, 0, 6), 900.0, 0.0, {"name": "Behind"})
	var s1 := [d15, d28, d17, d20, dbk]
	await H.await_physics(self, 3)
	var entry := H.fresh_entry(ID, stats)
	var ctx := _ctx(w, stats, entry)
	_events = 0
	var fx := C.server_fire(ctx, stats, entry, O, Vector3.FORWARD, {"charge": 1.0})
	H.ok(bool(fx.get("ok", false)) and bool(fx.get("full", false)), "full-charge blast ok")
	H.near(float(d15.last(&"apply_damage").get("amount", 0)), 160.0, 0.001, "15 deg / 10 m robot takes 160")
	H.near(float(d17.last(&"apply_damage").get("amount", 0)), 160.0, 0.001, "17 m straight-ahead robot takes 160")
	H.eq(d28.count(&"apply_damage"), 0, "28 deg robot outside 40 deg cone")
	H.eq(d20.count(&"apply_damage"), 0, "20 m robot outside 18 m range")
	H.eq(dbk.count(&"apply_damage"), 0, "robot behind the shooter untouched")
	H.eq(String(d15.last(&"apply_damage").get("type", "")), "sonic", "damage type sonic")
	H.eq(_events, 2, "EventBus.damage_dealt once per robot hit")
	var kb: Vector3 = d15.last(&"apply_knockback").get("vec", Vector3.ZERO)
	var flat := Vector3(kb.x, 0, kb.z)
	H.near(flat.length(), 12.0, 0.01, "knockback 12 m (horizontal impulse)")
	H.ok(flat.normalized().dot(Vector3(d15.global_position.x, 0, d15.global_position.z).normalized()) > 0.99, "knockback points away from shooter")
	H.ok(kb.y > 0.0, "knockback has a small lift")
	H.eq(d15.count(&"apply_stagger"), 1, "full charge staggers a robot under 1000 HP")
	H.ok(bool(d15.last(&"apply_stagger").get("bypass", false)), "stagger bypasses immunity")
	H.eq(d17.count(&"apply_stagger"), 0, "1500 HP robot is not staggered")
	H.near(float(entry.charges), 2.0, 0.001, "one charge spent (3 -> 2)")

	# --- partial charge: 0.5 -> lerp(0.6,1,0.5) = 80% (128), knockback 9.6, no stagger.
	for n in s1:
		n.clear_calls()
	fx = C.server_fire(ctx, stats, entry, O, Vector3.FORWARD, {"charge": 0.5})
	H.ok(not bool(fx.get("full", true)), "half charge is not full")
	H.near(float(d15.last(&"apply_damage").get("amount", 0)), 128.0, 0.001, "half-charge tap does 128")
	H.eq(d15.count(&"apply_stagger"), 0, "partial charge: no stagger")
	var kb2: Vector3 = d15.last(&"apply_knockback").get("vec", Vector3.ZERO)
	H.near(Vector3(kb2.x, 0, kb2.z).length(), 9.6, 0.01, "partial knockback scaled (9.6)")

	# --- charges: 3rd shot -> 0, can't fire; regen 1 per 4 s from reserve.
	C.server_fire(ctx, stats, entry, O, Vector3.FORWARD, {"charge": 1.0})
	H.near(float(entry.charges), 0.0, 0.001, "3 blasts empty the charges")
	H.ok(not C.can_fire(entry, stats), "no charges -> can_fire false")
	H.ok(not bool(C.server_fire(ctx, stats, entry, O, Vector3.FORWARD, {"charge": 1.0}).get("ok", true)), "server_fire refuses with 0 charges")
	for _i in 29:
		C.tick_entry(entry, stats, 0.1, false)
	H.near(float(entry.charges), 0.0, 0.001, "no charge back at 2.9 s")
	for _i in 2:
		C.tick_entry(entry, stats, 0.1, false)
	H.near(float(entry.charges), 1.0, 0.001, "1 charge back after 3 s")
	H.near(float(entry.reserve), 23.0, 0.001, "regen pulls 1 from reserve (24 -> 23)")
	for _i in 200:
		C.tick_entry(entry, stats, 0.1, false)
	H.near(float(entry.charges), 3.0, 0.001, "refills to 3 and caps")
	H.near(float(entry.reserve), 21.0, 0.001, "reserve 21 after 3 regens")
	# Review P0-2: a missing/garbage charge param is an un-charged tap, never a free full blast.
	H.near(C.host_charge({}), 0.0, 0.001, "missing charge -> 0")
	H.near(C.host_charge({"charge": NAN}), 0.0, 0.001, "NaN charge -> 0")
	H.near(C.host_charge({"charge": 7.0}), 1.0, 0.001, "charge clamped to 1")
	H.near(C.host_charge({"host_charge": 0.25, "charge": 1.0}), 0.25, 0.001, "rig host_charge beats client charge")
	H.near(C.host_charge({"host_hold_sec": 0.3, "charge": 1.0}, stats), 0.5, 0.001, "host_hold_sec 0.3 / charge_sec 0.6 -> 0.5 (beats client charge)")
	H.near(C.host_charge({"host_hold_sec": 0.4}, H.stats_for(ID, 3)), 1.0, 0.001, "tier 3 Rush Hour: 0.4 s hold = full")
	d15.clear_calls()
	var fx_nc: Dictionary = C.server_fire(ctx, stats, entry, O, Vector3.FORWARD, {})
	H.ok(bool(fx_nc.get("ok", false)) and not bool(fx_nc.get("full", true)), "no charge param -> fires as partial tap (full=false)")
	H.near(float(d15.last(&"apply_damage").get("amount", 0)), 96.0, 0.001, "no-charge tap does 60% (96)")
	H.eq(d15.count(&"apply_stagger"), 0, "no-charge tap: no stagger")
	var e0 := H.fresh_entry(ID, stats)
	e0["charges"] = 0.0
	e0["state"] = {"cone_init": true}
	e0["reserve"] = 0.0
	for _i in 100:
		C.tick_entry(e0, stats, 0.1, false)
	H.near(float(e0.charges), 0.0, 0.001, "no regen with empty reserve")
	_free(s1)
	await H.await_physics(self, 2)

	# --- Scenario 3: shield x2 on full charge, drones crash.
	var sh := H.spawn_dummy(w, _yaw(12, 9), 500.0, 400.0, {"name": "Shielded"})
	var dr := H.spawn_dummy(w, _yaw(-12, 9), 900.0, 0.0, {"name": "Drone"})
	dr.add_to_group(&"drones")
	await H.await_physics(self, 3)
	var e3 := H.fresh_entry(ID, stats)
	var c3 := _ctx(w, stats, e3)
	fx = C.server_fire(c3, stats, e3, O, Vector3.FORWARD, {"charge": 1.0})
	var sh_dmg: Dictionary = sh.last(&"apply_damage")
	H.ok(absf(float(sh_dmg.get("amount", 0)) - 320.0) < 0.01 or absf(float(sh_dmg.get("shield_dealt", 0)) - 320.0) < 0.01,
		"full charge hits shields x2 (amount %s, shield_dealt %s)" % [str(sh_dmg.get("amount")), str(sh_dmg.get("shield_dealt"))])
	H.eq(dr.count(&"apply_emp"), 1, "drone in the cone crashes (apply_emp)")
	H.near(float(dr.last(&"apply_emp").get("sec", 0)), 2.5, 0.001, "drone crash 2.5 s")
	H.eq((fx.get("crash", PackedVector3Array()) as PackedVector3Array).size(), 1, "fx lists the crash")
	sh.reset_dummy()
	sh.clear_calls()
	dr.clear_calls()
	C.server_fire(c3, stats, e3, O, Vector3.FORWARD, {"charge": 0.5})
	H.near(float(sh.last(&"apply_damage").get("amount", 0)), 128.0, 0.01, "partial charge: no shield bonus")
	H.eq(dr.count(&"apply_emp"), 0, "partial charge: drones don't crash")
	_free([sh, dr])
	await H.await_physics(self, 2)
	# B's split ruling: x2 only on the shield-absorbed part. Shield 100, full 160: 100 to shield (=50 raw x2) + 110 leftover = 210.
	var thin := H.spawn_dummy(w, _yaw(12, 9), 500.0, 100.0, {"name": "ThinShield"})
	await H.await_physics(self, 3)
	var e3b := H.fresh_entry(ID, stats)
	C.server_fire(_ctx(w, stats, e3b), stats, e3b, O, Vector3.FORWARD, {"charge": 1.0})
	H.near(float(thin.last(&"apply_damage").get("amount", 0)), 210.0, 0.01, "shield x2 only on the absorbed part (100 shield + 110 leftover = 210)")
	_free([thin])
	await H.await_physics(self, 2)

	# --- tier 3 Rush Hour: charge 0.4 s. Tier 4 Freight Priority: 30 m x 3 m line.
	var s3 := H.stats_for(ID, 3)
	var cs3 := float(s3.get("charge_sec", 0))
	H.ok(absf(cs3 - 0.4) < 0.001 or absf(C._f(C._params(s3), "charge_sec", 0) - 0.4) < 0.001, "tier 3 Rush Hour charge 0.4 s (stats.charge_sec %s)" % str(cs3))
	var s4 := H.stats_for(ID, 4)
	H.ok(C.is_line_mode(s4), "tier 4 Freight Priority -> line mode")
	H.ok(not C.is_line_mode(stats), "tier 0 is cone mode")
	H.near(C.line_half_width(s4), 1.5, 0.001, "line width 3 m")
	H.near(C.charges_max(s4), 4.0, 0.001, "tier 4 charges 4 (3 x 1.4 rounded)")
	var l25 := H.spawn_dummy(w, Vector3(0, 0, -25), 900.0, 0.0, {"name": "Line25"})
	var l15 := H.spawn_dummy(w, Vector3(1.2, 0, -15), 900.0, 0.0, {"name": "Line15_side1.2"})
	var lout := H.spawn_dummy(w, Vector3(3, 0, -10), 900.0, 0.0, {"name": "Lateral3"})
	var lfar := H.spawn_dummy(w, Vector3(-0.8, 0, -33), 900.0, 0.0, {"name": "Beyond30"})
	await H.await_physics(self, 3)
	var e4 := H.fresh_entry(ID, s4)
	var c4 := _ctx(w, s4, e4)
	fx = C.server_fire(c4, s4, e4, O, Vector3.FORWARD, {"charge": 1.0})
	H.ok(bool(fx.get("line", false)), "fx line flag")
	H.eq(l25.count(&"apply_damage"), 1, "line hits robot 25 m ahead (cone only reaches 18)")
	H.eq(l15.count(&"apply_damage"), 1, "line hits robot 1.2 m off-axis")
	H.eq(lout.count(&"apply_damage"), 0, "line misses robot 3 m off-axis")
	H.eq(lfar.count(&"apply_damage"), 0, "line stops at 30 m")
	H.near(float(l25.last(&"apply_damage").get("amount", 0)), float(s4.get("damage", 0)), 0.01, "tier 4 dmg %.1f" % float(s4.get("damage", 0)))
	_free([l25, l15, lout, lfar])
	await H.await_physics(self, 2)

	# --- real enemies: StarshipEnforcer (dies to 160), HeavyQuadMech (big: damage, no stagger), PanopticonDrone.
	for path in ["res://entities/enemies/StarshipEnforcer.tscn", "res://entities/enemies/HeavyQuadMech.tscn", "res://entities/enemies/HotBoxMortar.tscn",
			"res://entities/enemies/PeteOmegaBoss.tscn", "res://entities/enemies/PanopticonDrone.tscn"]:
		if not ResourceLoader.exists(path):
			H.ok(false, "missing " + path)
			continue
		var en: Node3D = (load(path) as PackedScene).instantiate()
		w.root.add_child(en)
		en.global_position = Vector3(0, 1.4, -9) if path.contains("Drone") else Vector3(0, 0, -9)
		await H.await_physics(self, 3)
		var hp0 := float(en.get("hp")) + float(en.get("shield") if en.get("shield") != null else 0.0)
		var er := H.fresh_entry(ID, stats)
		var cr := _ctx(w, stats, er)
		var tp: Vector3 = cr.aim_point(en)
		fx = C.server_fire(cr, stats, er, O, (tp - O).normalized(), {"charge": 1.0})
		var hp1 := float(en.get("hp")) + float(en.get("shield") if en.get("shield") != null else 0.0) if is_instance_valid(en) else 0.0
		H.ok(hp1 < hp0, "%s takes sonic damage (%.0f -> %.0f, max_hp %s, staggered %d)" % [path.get_file(), hp0, hp1, str(en.get("max_hp")), (fx.get("stag", PackedVector3Array()) as PackedVector3Array).size()])
		if is_instance_valid(en) and not bool(en.get("is_dead")):
			var mhp := float(en.get("max_hp"))
			var want := 1 if mhp < 1000.0 else 0
			H.eq((fx.get("stag", PackedVector3Array()) as PackedVector3Array).size(), want, "%s stagger follows <1000 HP rule (max_hp %.0f)" % [path.get_file(), mhp])
			if en.has_method(&"is_staggered"):
				H.eq(bool(en.call(&"is_staggered")), want == 1, "%s is_staggered() after full blast" % path.get_file())
		en.queue_free()
		await H.await_physics(self, 2)

	# --- knockback: WeaponContext applies velocity to a bare CharacterBody3D ONCE; cone's fallback only runs if ctx can't.
	var cbk := CharacterBody3D.new()
	root.add_child(cbk)
	var ok_kb: Variant = _ctx(w, stats, H.fresh_entry(ID, stats)).apply_status(cbk, &"knockback", {"vec": Vector3(12, 3, 0), "distance": 12.0})
	H.ok(ok_kb is bool and ok_kb, "ctx.apply_status(knockback) reports applied on bare CharacterBody3D")
	H.ok(cbk.velocity.is_equal_approx(Vector3(12, 3, 0)), "ctx shoves velocity exactly once (got %s)" % str(cbk.velocity))
	cbk.queue_free()
	# --- cone fallback helper (used only when ctx reports false).
	var cb := CharacterBody3D.new()
	root.add_child(cb)
	C._knockback_fallback(cb, Vector3(12, 3, 0))
	H.ok(cb.velocity.is_equal_approx(Vector3(12, 3, 0)), "fallback: bare CharacterBody3D velocity += knockback vec")
	cb.queue_free()
	var kd := H.spawn_dummy(w, Vector3(20, 0, 20), 100.0, 0.0, {"name": "KbD"})
	var v0: Variant = kd.get("velocity")
	C._knockback_fallback(kd, Vector3(12, 3, 0))
	H.ok(kd.get("velocity") == v0, "fallback skipped when target has apply_knockback")
	kd.queue_free()
	# --- RIG PATH: full host pipeline through the real WeaponRig (server_fire_direct via H.fire_at).
	if is_instance_valid(w.root):
		w.root.queue_free()
	await H.await_physics(self, 2)
	var wr: Dictionary = H.build(self, {"root_name": "RigWorld", "wall_z": -40})
	await H.await_physics(self, 3)
	var rrig: Node = wr.get("rig")
	if rrig == null:
		H.ok(false, "rig path: WeaponRig failed to build")
	else:
		var rdef: Dictionary = load("res://data/weapons/weapon_db.gd").get_def(ID)
		var rslot := StringName(str(rdef.get("slot", "heavy")))
		rrig.give_weapon(rslot, ID, 0)
		if rrig.has_method(&"switch_slot"):
			rrig.call(&"switch_slot", rslot)
		var rdum: Node = H.spawn_dummy(wr, Vector3(0, 0, -5), 1.0e6, 0.0, {"name": "RigDummy"})
		await H.await_physics(self, 3)
		var a0: Dictionary = rrig.get_slot_entry(rslot).duplicate(true)
		var rfx: Dictionary = H.fire_at(rrig, rslot, rdum, {"charge": 1.0})
		var a1: Dictionary = rrig.get_slot_entry(rslot)
		H.ok(bool(rfx.get("ok", false)), "rig path: %s fired through WeaponRig on slot %s (reason %s)" % [ID, rslot, str(rfx.get("reason", "-"))])
		H.ok(float(rdum.get("hp")) < 1.0e6, "rig path: dummy took damage via rig (hp %s)" % str(rdum.get("hp")))
		var spent := false
		for k in ["mag", "energy", "charges", "reserve"]:
			if a0.has(k) and a1.has(k) and float(a1[k]) < float(a0[k]) - 0.0001:
				spent = true
		H.ok(spent, "rig path: resource spent (before %s / after %s)" % [str({"mag": a0.get("mag"), "energy": a0.get("energy"), "charges": a0.get("charges")}), str({"mag": a1.get("mag"), "energy": a1.get("energy"), "charges": a1.get("charges")})])
	H.done(self)
