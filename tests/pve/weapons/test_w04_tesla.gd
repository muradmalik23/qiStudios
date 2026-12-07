extends SceneTree
## Weapon #4 Tesla-Coil Arc Rifle (beam.gd) â€” proves GDD Â§1 numbers headless. Owner: weapons worker D.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w04_tesla.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const B := preload("res://entities/weapons/behaviors/beam.gd")
const ID := &"tesla_arc_rifle"

var _events: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _on_dmg(_a = null, _b = null, _c = null, _d = null, _e = null, _f = null) -> void:
	_events += 1


func _gs() -> Node:
	return root.get_node_or_null(^"GameState")


func _set_rain(v: float) -> void:
	var gs := _gs()
	if gs != null and ("rain_wetness" in gs):
		gs.set("rain_wetness", v)


func _ctx(w: Dictionary, stats: Dictionary, entry: Dictionary) -> RefCounted:
	var c: RefCounted = H.make_ctx(w, ID, stats, entry)
	c.set("deterministic", true)
	c.set("now", 100.0)
	return c


## Fire `n` 20 Hz ticks at `target`, advancing ctx.now by 1/20 s each tick. Returns last fx.
func _ticks(w: Dictionary, ctx: RefCounted, stats: Dictionary, entry: Dictionary, target: Node3D, n: int) -> Dictionary:
	var fx: Dictionary = {}
	var o := H.head_pos(w)
	var d := H.dir_to(w, target)
	for _i in n:
		fx = B.server_fire(ctx, stats, entry, o, d, {})
		ctx.set("now", float(ctx.get("now")) + 0.05)
	return fx


func _run() -> void:
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.connect(&"damage_dealt", _on_dmg)
	_set_rain(0.0)
	var w := H.build(self, {"rig": false, "wall_z": -40})
	var stats := H.stats_for(ID, 0)
	var p := B._params(stats)
	H.eq(String(stats.get("kind", "")), "beam", "def kind beam")
	H.eq(String(stats.get("fire_mode", "")), "hold", "def fire_mode hold")
	H.near(float(stats.get("damage", 0)), 9.0, 0.001, "9 emp per tick")
	H.near(B._f(p, "tick_hz", 0), 20.0, 0.001, "tick 20 Hz -> 180 DPS")
	H.near(float(stats.get("range_m", 0)), 15.0, 0.001, "range 15 m")
	H.near(B.battery_max(stats), 100.0, 0.001, "battery 100")

	# --- 1 s of beam on one robot: 20 ticks x 9 = 180, 20 damage events, battery 100 -> 88.
	var prim := H.spawn_dummy(w, Vector3(0, 0, -8), 5000.0, 0.0, {"name": "Prim"})
	var far := H.spawn_dummy(w, Vector3(10, 0, -8), 5000.0, 0.0, {"name": "Far"})
	await H.await_physics(self, 3)
	var entry := H.fresh_entry(ID, stats)
	var ctx := _ctx(w, stats, entry)
	_events = 0
	var fx := _ticks(w, ctx, stats, entry, prim, 20)
	H.ok(bool(fx.get("ok", false)) and bool(fx.get("hit", false)), "beam hits primary")
	H.near(prim.total_dealt(), 180.0, 0.01, "1 s of beam = 180 damage (180 DPS)")
	H.eq(String(prim.last(&"apply_damage").get("type", "")), "emp", "damage type emp")
	H.eq(_events, 20, "EventBus.damage_dealt fired once per tick")
	H.near(float(entry.energy), 88.0, 0.01, "battery drains 12/s (100 -> 88 after 1 s)")
	H.near(far.total_dealt(), 0.0, 0.001, "robot 10 m from primary gets no arc")

	# --- drain to empty: 166 ticks leaves charge, the 167th empties; then can't fire.
	var e2 := H.fresh_entry(ID, stats)
	var c2 := _ctx(w, stats, e2)
	_ticks(w, c2, stats, e2, prim, 166)
	H.ok(float(e2.energy) > 0.0 and B.can_fire(e2, stats), "still firing after 166 ticks (8.3 s)")
	_ticks(w, c2, stats, e2, prim, 1)
	H.near(float(e2.energy), 0.0, 0.0001, "battery empty at 167 ticks (~8.33 s)")
	H.ok(not B.can_fire(e2, stats), "empty battery -> can_fire false")
	var dead_fx := B.server_fire(c2, stats, e2, H.head_pos(w), H.dir_to(w, prim), {})
	H.ok(not bool(dead_fx.get("ok", true)), "server_fire refuses on empty battery")

	# --- recharge: 25/s only after 1 s idle.
	B.tick_entry(e2, stats, 0.05, true)
	for _i in 9:
		B.tick_entry(e2, stats, 0.1, false)
	H.near(float(e2.energy), 0.0, 0.0001, "no recharge during first 0.9 s idle")
	for _i in 11:
		B.tick_entry(e2, stats, 0.1, false)
	H.near(float(e2.energy), 25.0, 2.6, "recharged ~25 after 2.0 s idle (1 s delay + 1 s at 25/s)")
	for _i in 40:
		B.tick_entry(e2, stats, 0.1, false)
	H.near(float(e2.energy), 100.0, 0.001, "full 100 after ~5 s idle")
	B.tick_entry(e2, stats, 0.05, true)
	B.tick_entry(e2, stats, 0.5, false)
	H.near(float(e2.energy), 100.0, 0.001, "capped at max")

	# --- hold-to-stun: 3 s continuous (60 ticks) -> 0.75 s emp stun.
	var stun_t := H.spawn_dummy(w, Vector3(-6, 0, -9), 5000.0, 0.0, {"name": "StunT"})
	await H.await_physics(self, 3)
	var e3 := H.fresh_entry(ID, stats)
	var c3 := _ctx(w, stats, e3)
	_ticks(w, c3, stats, e3, stun_t, 59)
	H.eq(stun_t.count(&"apply_emp"), 0, "no stun before 3 s of hold (59 ticks)")
	var sfx := _ticks(w, c3, stats, e3, stun_t, 1)
	H.eq(stun_t.count(&"apply_emp"), 1, "stun applied on the 60th tick (3.0 s)")
	H.near(float(stun_t.last(&"apply_emp").get("sec", 0)), 0.75, 0.001, "stun lasts 0.75 s")
	H.ok(sfx.get("stun", null) is Vector3, "fx carries stun position")
	# A gap > 0.25 s resets the hold timer.
	var e4 := H.fresh_entry(ID, stats)
	var c4 := _ctx(w, stats, e4)
	stun_t.clear_calls()
	_ticks(w, c4, stats, e4, stun_t, 40)
	c4.set("now", float(c4.get("now")) + 0.5)
	_ticks(w, c4, stats, e4, stun_t, 40)
	H.eq(stun_t.count(&"apply_emp"), 0, "releasing the trigger resets the stun hold")
	stun_t.queue_free()
	await H.await_physics(self, 2)

	# --- chain lightning: 2 extra robots within 6 m at 60%.
	var a := H.spawn_dummy(w, Vector3(2.5, 0, -8), 5000.0, 0.0, {"name": "ChA"})
	var b := H.spawn_dummy(w, Vector3(-3, 0, -8.5), 5000.0, 0.0, {"name": "ChB"})
	var c := H.spawn_dummy(w, Vector3(0, 0, -12.5), 5000.0, 0.0, {"name": "ChC"})
	var d := H.spawn_dummy(w, Vector3(4, 0, -11), 5000.0, 0.0, {"name": "ChD"})
	await H.await_physics(self, 3)
	var all := [prim, a, b, c, d, far]
	for n in all:
		n.clear_calls()
	var e5 := H.fresh_entry(ID, stats)
	var c5 := _ctx(w, stats, e5)
	fx = _ticks(w, c5, stats, e5, prim, 1)
	H.ok(not bool(fx.get("wet", true)), "dry weather (rain 0) -> not wet")
	var chained := 0
	for n in [a, b, c, d]:
		if n.count(&"apply_damage") > 0:
			chained += 1
			H.near(float(n.last(&"apply_damage").get("amount", 0)), 5.4, 0.001, "chain arc does 60%% (5.4) to %s" % n.name)
	H.eq(chained, 2, "dry: exactly 2 chain targets (of 4 candidates)")
	H.ok(a.count(&"apply_damage") == 1 and d.count(&"apply_damage") == 1, "dry chain hops nearest-first: Prim -> A -> D")
	H.eq(far.count(&"apply_damage"), 0, "robot > 6 m from every link is never chained")
	H.eq((fx.get("segs", PackedVector3Array()) as PackedVector3Array).size(), 4, "fx has 2 arc segments")

	# --- wet: +2 chains (rain).
	for n in all:
		n.clear_calls()
	_set_rain(0.65)
	fx = _ticks(w, c5, stats, e5, prim, 1)
	H.ok(not bool(fx.get("wet", true)), "default light rain 0.65 -> NOT wet (wet is special)")
	H.ok(not B.is_wet(prim), "is_wet(prim) false at rain 0.65, no soak")
	chained = 0
	for n in [a, b, c, d]:
		chained += 1 if n.count(&"apply_damage") > 0 else 0
	H.eq(chained, 2, "light rain: still 2 chains")
	for n in all:
		n.clear_calls()
	_set_rain(0.85)
	fx = _ticks(w, c5, stats, e5, prim, 1)
	H.ok(bool(fx.get("wet", false)), "downpour 0.85 -> wet")
	H.ok(B.is_wet(prim), "is_wet(prim) true in downpour")
	chained = 0
	for n in [a, b, c, d]:
		chained += 1 if n.count(&"apply_damage") > 0 else 0
	H.eq(chained, 4, "wet: 4 chain targets (2 + 2 wet bonus)")
	H.eq(far.count(&"apply_damage"), 0, "wet still respects 6 m chain radius")
	_set_rain(0.0)
	# wet via target flag
	for n in all:
		n.clear_calls()
	prim.set_meta(&"is_wet", true)
	_ticks(w, c5, stats, e5, prim, 1)
	chained = 0
	for n in [a, b, c, d]:
		chained += 1 if n.count(&"apply_damage") > 0 else 0
	H.eq(chained, 4, "soaked target (meta is_wet) also gets +2 chains")
	prim.remove_meta(&"is_wet")
	H.ok(not B.is_wet(prim), "dry again after meta removed")
	prim.set_meta(&"wet", true)
	H.ok(B.is_wet(prim), "meta 'wet' (cryo/grill-melt soak) -> is_wet true")
	prim.remove_meta(&"wet")
	var sd := H.spawn_dummy(w, Vector3(9, 0, 9), 100.0, 0.0, {"name": "SoakD"})
	H.ok(not B.is_wet(sd), "unsoaked dummy at 0 rain -> dry")
	sd.queue_free()

	# --- tier 3 perk Alternating Current: chain falloff 0.8; tier 4 War of the Currents: 4 chains, 1.5 s stun.
	var s3 := H.stats_for(ID, 3)
	H.near(B._f(B._params(s3), "chain_falloff", 0), 0.8, 0.001, "tier 3 Alternating Current falloff 0.8")
	for n in all:
		n.clear_calls()
	var e6 := H.fresh_entry(ID, s3)
	var c6 := _ctx(w, s3, e6)
	_ticks(w, c6, s3, e6, prim, 1)
	var t3dmg := float(s3.get("damage", 0))
	H.near(float(prim.last(&"apply_damage").get("amount", 0)), t3dmg, 0.001, "tier 3 primary dmg (tier-scaled %.2f)" % t3dmg)
	H.near(float(a.last(&"apply_damage").get("amount", 0)), t3dmg * 0.8, 0.001, "tier 3 chain = 80%")
	var s4 := H.stats_for(ID, 4)
	var p4 := B._params(s4)
	H.near(B._f(p4, "chains", 0), 4.0, 0.001, "tier 4 chains 4")
	H.near(B._f(p4, "stun_hold_sec", 0), 1.5, 0.001, "tier 4 stun hold 1.5 s")
	for n in all:
		n.clear_calls()
	var e7 := H.fresh_entry(ID, s4)
	var c7 := _ctx(w, s4, e7)
	_ticks(w, c7, s4, e7, prim, 29)
	chained = 0
	for n in [a, b, c, d]:
		chained += 1 if n.count(&"apply_damage") > 0 else 0
	H.eq(chained, 4, "tier 4 dry: 4 chain targets")
	H.eq(prim.count(&"apply_emp"), 0, "tier 4: no stun at 1.45 s")
	_ticks(w, c7, s4, e7, prim, 1)
	H.eq(prim.count(&"apply_emp"), 1, "tier 4: stun at 1.5 s (30 ticks)")
	H.near(B.battery_max(s4), 140.0, 0.01, "tier 4 battery 140 (x1.4)")

	# --- aim assist: 3 deg off the robot still connects.
	for n in all:
		n.clear_calls()
	var dir_off := H.dir_to(w, prim).rotated(Vector3.UP, deg_to_rad(3.0))
	var e8 := H.fresh_entry(ID, stats)
	B.server_fire(_ctx(w, stats, e8), stats, e8, H.head_pos(w), dir_off, {})
	H.eq(prim.count(&"apply_damage"), 1, "aim assist: 3 deg off still zaps the robot")

	# --- real enemy integration: StarshipEnforcer + PanopticonDrone.
	for n in all:
		n.queue_free()
	await H.await_physics(self, 2)
	for path in ["res://entities/enemies/StarshipEnforcer.tscn", "res://entities/enemies/PanopticonDrone.tscn"]:
		if not ResourceLoader.exists(path):
			H.ok(false, "missing " + path)
			continue
		var en: Node3D = (load(path) as PackedScene).instantiate()
		w.root.add_child(en)
		en.global_position = Vector3(0, 0, -8) if path.contains("Enforcer") else Vector3(0, 1.4, -8)
		await H.await_physics(self, 3)
		var hp0 := float(en.get("hp")) + float(en.get("shield") if en.get("shield") != null else 0.0)
		var er := H.fresh_entry(ID, stats)
		var cr := _ctx(w, stats, er)
		var o := H.head_pos(w)
		var hit_any := false
		for _i in 20:
			if not is_instance_valid(en):
				break
			var tp: Vector3 = ctx.aim_point(en) if ctx.has_method(&"aim_point") else en.global_position + Vector3.UP
			var fxr := B.server_fire(cr, stats, er, o, (tp - o).normalized(), {})
			hit_any = hit_any or bool(fxr.get("hit", false))
			cr.set("now", float(cr.get("now")) + 0.05)
		var hp1 := float(en.get("hp")) + float(en.get("shield") if en.get("shield") != null else 0.0)
		H.ok(hp1 < hp0, "%s takes Tesla damage (%.0f -> %.0f)" % [path.get_file(), hp0, hp1])
		en.queue_free()
		await H.await_physics(self, 2)

	_set_rain(0.65)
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
		var rfx: Dictionary = H.fire_at(rrig, rslot, rdum, {})
		var a1: Dictionary = rrig.get_slot_entry(rslot)
		H.ok(bool(rfx.get("ok", false)), "rig path: %s fired through WeaponRig on slot %s (reason %s)" % [ID, rslot, str(rfx.get("reason", "-"))])
		H.ok(float(rdum.get("hp")) < 1.0e6, "rig path: dummy took damage via rig (hp %s)" % str(rdum.get("hp")))
		var spent := false
		for k in ["mag", "energy", "charges", "reserve"]:
			if a0.has(k) and a1.has(k) and float(a1[k]) < float(a0[k]) - 0.0001:
				spent = true
		H.ok(spent, "rig path: resource spent (before %s / after %s)" % [str({"mag": a0.get("mag"), "energy": a0.get("energy"), "charges": a0.get("charges")}), str({"mag": a1.get("mag"), "energy": a1.get("energy"), "charges": a1.get("charges")})])
	H.done(self)
