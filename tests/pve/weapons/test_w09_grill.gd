extends SceneTree
## Weapon #9 Tailgate Grill Flamethrower (stream.gd + world/Briquette.gd + world/CookoutSmoke.gd) â€” proves GDD Â§1
## numbers headless. Owner: weapons worker D.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w09_grill.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const S := preload("res://entities/weapons/behaviors/stream.gd")
const FXS := preload("res://entities/weapons/fx/WeaponFX.gd")
const ID := &"tailgate_grill"

var _events: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _on_dmg(_a = null, _b = null, _c = null, _d = null, _e = null, _f = null) -> void:
	_events += 1


func _ctx(w: Dictionary, stats: Dictionary, entry: Dictionary) -> RefCounted:
	var c: RefCounted = H.make_ctx(w, ID, stats, entry)
	c.set("deterministic", true)
	return c


func _fire(w: Dictionary, ctx: RefCounted, stats: Dictionary, entry: Dictionary, target: Variant, n: int) -> Dictionary:
	var fx: Dictionary = {}
	var o := H.head_pos(w)
	var d: Vector3 = (target - o).normalized() if target is Vector3 else H.dir_to(w, target)
	for _i in n:
		fx = S.server_fire(ctx, stats, entry, o, d, {})
	return fx


func _group(g: StringName) -> Array:
	var out: Array = []
	for n in get_nodes_in_group(g):
		if is_instance_valid(n) and not n.is_queued_for_deletion() and not bool(n.get("replica")):
			out.append(n)
	return out


func _freeze_world() -> void:
	for g in [&"weapon_briquettes", &"cookout_smoke"]:
		for n in get_nodes_in_group(g):
			n.set_physics_process(false)


func _clear_world() -> void:
	for g in [&"weapon_briquettes", &"cookout_smoke"]:
		for n in get_nodes_in_group(g):
			n.queue_free()


func _run() -> void:
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.connect(&"damage_dealt", _on_dmg)
	var w := H.build(self, {"rig": false, "wall_z": -40})
	var stats := H.stats_for(ID, 0)
	var p := S._params(stats)
	H.eq(String(stats.get("kind", "")), "stream", "def kind stream")
	H.eq(String(stats.get("damage_type", "")), "thermite", "damage type thermite")
	H.near(float(stats.get("damage", 0)), 14.0, 0.001, "14 per tick")
	H.near(S._f(p, "tick_hz", 0), 15.0, 0.001, "15 Hz -> 210 DPS")
	H.near(float(stats.get("range_m", 0)), 8.0, 0.001, "range 8 m")
	H.near(float(stats.get("mag", 0)), 200.0, 0.001, "fuel tank (mag) 200")
	H.near(float(stats.get("ammo_per_shot", 0)), 1.0, 0.001, "1 fuel per tick")
	H.near(S._f(p, "tick_hz", 0) * float(stats.get("ammo_per_shot", 0)), 15.0, 0.001, "burn 15 fuel/s")
	H.near(float(stats.get("mag", 0)) / (S._f(p, "tick_hz", 0) * float(stats.get("ammo_per_shot", 0))), 13.333, 0.01, "full tank lasts 13.3 s")
	H.near(float(stats.get("reload_sec", 0)), 3.0, 0.001, "refuel 3.0 s")

	# --- 1 s of flame at 5 m = 210; 7.5 m in, 9 m out; cryo cleared.
	var d5 := H.spawn_dummy(w, Vector3(0, 0, -5), 5000.0, 0.0, {"name": "At5m"})
	d5.cryo_stacks = 3.0
	await H.await_physics(self, 3)
	var entry := H.fresh_entry(ID, stats)
	var ctx := _ctx(w, stats, entry)
	_events = 0
	var fx := _fire(w, ctx, stats, entry, d5, 15)
	H.near(d5.total_dealt(), 210.0, 0.01, "15 ticks (1 s) at 5 m = 210 damage")
	H.eq(_events, 15, "EventBus.damage_dealt once per tick")
	H.eq(String(d5.last(&"apply_damage").get("type", "")), "thermite", "damage type thermite")
	H.near(float(d5.cryo_stacks), 0.0, 0.001, "flame clears cryo stacks (3 -> 0)")
	H.ok(d5.count(&"clear_cryo") >= 1, "clear_cryo called on the robot")
	d5.queue_free()
	var d75 := H.spawn_dummy(w, Vector3(0, 0, -7.5), 5000.0, 0.0, {"name": "At7_5m"})
	var d9 := H.spawn_dummy(w, Vector3(1.2, 0, -9.0), 5000.0, 0.0, {"name": "At9m"})
	await H.await_physics(self, 3)
	_fire(w, ctx, stats, entry, d75, 1)
	H.eq(d75.count(&"apply_damage"), 1, "robot at 7.5 m is in the flame")
	_fire(w, ctx, stats, entry, d9, 3)
	H.eq(d9.count(&"apply_damage"), 0, "robot at 9 m is out of reach")
	d75.queue_free()
	d9.queue_free()
	_clear_world()
	await H.await_physics(self, 2)

	# --- fuel spending through the harness (rig-style ammo): 15 ticks -> 185.
	var hb := {"entry": {}}
	var spend: Dictionary = {}
	for _i in 15:
		spend = H.server_fire_behavior(w, ID, Vector3(0, -0.3, -1), {}, hb)
	H.near(float(spend.entry.get("mag", 0)), 185.0, 0.001, "15 ticks burn 15 fuel (200 -> 185)")
	_clear_world()
	await H.await_physics(self, 2)

	# --- briquette: every 5 ticks a briquette lands where the flame hits the ground.
	var e2 := H.fresh_entry(ID, stats)
	var c2 := _ctx(w, stats, e2)
	var floor_pt := Vector3(0, 0, -4)
	_fire(w, c2, stats, e2, floor_pt, 4)
	H.eq(_group(&"weapon_briquettes").size(), 0, "no briquette before the 5th tick")
	fx = _fire(w, c2, stats, e2, floor_pt, 1)
	_freeze_world()
	var brqs := _group(&"weapon_briquettes")
	H.eq(brqs.size(), 1, "5th tick drops a briquette")
	H.ok(fx.get("brq", null) is Vector3, "fx carries briquette position")
	var smokes := _group(&"cookout_smoke")
	H.eq(smokes.size(), 1, "cookout smoke spawned with the briquette")
	if brqs.size() == 1:
		var bq: Node3D = brqs[0]
		H.ok(bq.global_position.distance_to(floor_pt) < 0.8 and absf(bq.global_position.y) < 0.2, "briquette sits on the floor under the flame end (%s)" % str(bq.global_position))
		var on := H.spawn_dummy(w, bq.global_position, 5000.0, 0.0, {"name": "OnCoals"})
		var off := H.spawn_dummy(w, bq.global_position + Vector3(2.0, 0, 0), 5000.0, 0.0, {"name": "OffCoals"})
		await H.await_physics(self, 2)
		for _i in 8:
			bq.step(0.25)
		H.near(on.total_dealt(), 50.0, 0.01, "briquette 25 DPS (50 after 2 s)")
		for _i in 8:
			bq.step(0.25)
		H.near(on.total_dealt(), 100.0, 0.01, "briquette total 100 over 4 s")
		H.eq(off.count(&"apply_damage"), 0, "robot 2 m from the briquette not burned")
		H.ok(not is_instance_valid(bq) or bq.is_queued_for_deletion(), "briquette burns out after 4 s")
		H.eq(String(on.last(&"apply_damage").get("type", "")), "thermite", "briquette damage is thermite")
		on.queue_free()
		off.queue_free()
	# second smoke near the first is a refresh, not a new cloud
	_fire(w, c2, stats, e2, floor_pt, 5)
	_freeze_world()
	H.eq(_group(&"cookout_smoke").size(), 1, "next briquette refreshes the same smoke (no pile-up)")
	_clear_world()
	await H.await_physics(self, 2)

	# --- cookout smoke heals allies 3 HP/s; overlapping clouds don't stack.
	var pl: Node3D = w.player
	pl.set("hp", 50.0)
	var sm1: Node = ctx.spawn_world(S.SMOKE_PATH, {"spawn_pos": pl.global_position, "radius": 3.5, "life_sec": 5.0, "heal_per_sec": S._f(p, "smoke_heal_per_sec", 0), "owner_peer": 1, "uid": 9001})
	var sm2: Node = ctx.spawn_world(S.SMOKE_PATH, {"spawn_pos": pl.global_position + Vector3(0.5, 0, 0), "radius": 3.5, "life_sec": 5.0, "heal_per_sec": S._f(p, "smoke_heal_per_sec", 0), "owner_peer": 1, "uid": 9002})
	_freeze_world()
	H.ok(sm1 != null and sm2 != null, "smoke spawned via ctx.spawn_world")
	if sm1 != null and sm2 != null:
		for _i in 40:
			sm1.step(0.05)
			sm2.step(0.05)
		H.near(float(pl.get("hp")), 56.0, 0.01, "2 s in cookout smoke heals 6 (3 HP/s), two clouds don't stack")
		pl.global_position = Vector3(10, 0, 10)
		for _i in 20:
			sm1.step(0.05)
			sm2.step(0.05)
		H.near(float(pl.get("hp")), 56.0, 0.01, "no heal outside the smoke")
		for _i in 60:
			if is_instance_valid(sm1):
				sm1.step(0.05)
		H.ok(not is_instance_valid(sm1) or sm1.is_queued_for_deletion() or bool(sm1.get("_dying")), "smoke dissipates after 5 s")
		pl.global_position = Vector3.ZERO
	_clear_world()
	await H.await_physics(self, 2)

	# --- client replicas: spawn / despawn by uid, cosmetic only (no damage).
	var fake_rig := Node3D.new()
	fake_rig.name = "FakeRig"
	w.root.add_child(fake_rig)
	var rep_dummy := H.spawn_dummy(w, Vector3(3, 0, 3), 5000.0, 0.0, {"name": "RepDummy"})
	S.replicate(fake_rig, &"briquette", {"op": "spawn", "uid": 777, "spawn_pos": Vector3(3, 0.06, 3), "life_sec": 4.0, "radius": 1.2})
	S.replicate(fake_rig, &"cookout_smoke", {"op": "spawn", "uid": 778, "spawn_pos": Vector3(3, 0.06, 3), "life_sec": 5.0, "radius": 3.5})
	var wp: Node = FXS.world_parent(fake_rig)
	var rb: Node = wp.get_node_or_null(^"briquette_777") if wp != null else null
	var rs: Node = wp.get_node_or_null(^"cookout_smoke_778") if wp != null else null
	H.ok(rb != null and bool(rb.get("replica")), "replica briquette created by uid")
	H.ok(rs != null and bool(rs.get("replica")), "replica smoke created by uid")
	if rb != null:
		rb.set_physics_process(false)
		for _i in 8:
			rb.step(0.25)
		H.eq(rep_dummy.count(&"apply_damage"), 0, "replica briquette never deals damage")
	S.replicate(fake_rig, &"briquette", {"op": "despawn", "uid": 777})
	S.replicate(fake_rig, &"cookout_smoke", {"op": "despawn", "uid": 778})
	H.ok(rb == null or not is_instance_valid(rb) or rb.is_queued_for_deletion(), "replica briquette despawned")
	H.ok(rs == null or not is_instance_valid(rs) or rs.is_queued_for_deletion() or bool(rs.get("_dying")), "replica smoke despawning")
	rep_dummy.queue_free()
	fake_rig.queue_free()
	await H.await_physics(self, 2)

	# --- tier 3 Second Helping: briquettes 7 s, smoke 5 HP/s.
	var s3 := H.stats_for(ID, 3)
	var p3 := S._params(s3)
	H.near(S._f(p3, "briquette_sec", 0), 7.0, 0.001, "tier 3 briquettes burn 7 s")
	H.near(S._f(p3, "smoke_heal_per_sec", 0), 5.0, 0.001, "tier 3 smoke heals 5 HP/s")
	var e3 := H.fresh_entry(ID, s3)
	var c3 := _ctx(w, s3, e3)
	_fire(w, c3, s3, e3, floor_pt, 5)
	_freeze_world()
	var b3 := _group(&"weapon_briquettes")
	H.ok(b3.size() == 1 and absf(float(b3[0].get("life_sec")) - 7.0) < 0.001, "tier 3 spawned briquette life 7 s")
	var sm3 := _group(&"cookout_smoke")
	H.ok(sm3.size() == 1 and absf(float(sm3[0].get("heal_per_sec")) - 5.0) < 0.001, "tier 3 spawned smoke heals 5/s")
	_clear_world()
	await H.await_physics(self, 2)

	# --- tier 4 Brat-Wurst Case: flame kill bursts for burst_damage in burst_radius.
	var s4 := H.stats_for(ID, 4)
	var p4 := S._params(s4)
	var burst := S._f(p4, "burst_damage", 0)
	H.ok(S.has_perk(s4, &"brat_wurst_case"), "tier 4 has Brat-Wurst Case")
	H.near(burst, 40.0, 0.001, "tier 4 brat burst damage 40 (GDD; perk params not tier-scaled)")
	H.near(S._f(p4, "burst_radius", 0), 3.0, 0.001, "burst radius 3 m")
	var victim := H.spawn_dummy(w, Vector3(0, 0, -5), 10.0, 0.0, {"name": "Victim"})
	var nb := H.spawn_dummy(w, Vector3(2.0, 0, -5), 500.0, 0.0, {"name": "Neighbor"})
	var nfar := H.spawn_dummy(w, Vector3(-4.5, 0, -5), 500.0, 0.0, {"name": "FarNeighbor"})
	await H.await_physics(self, 3)
	var e4 := H.fresh_entry(ID, s4)
	var c4 := _ctx(w, s4, e4)
	fx = _fire(w, c4, s4, e4, victim, 1)
	H.ok(bool(victim.get("is_dead")), "victim cooked")
	H.near(float(nb.last(&"apply_damage").get("amount", 0)), burst, 0.01, "neighbor 2 m away takes the brat burst")
	H.eq(nfar.count(&"apply_damage"), 0, "robot 4.5 m away outside burst radius")
	H.eq((fx.get("brat", PackedVector3Array()) as PackedVector3Array).size(), 1, "fx lists the burst")
	# briquette kill also bursts
	victim.queue_free()
	nb.reset_dummy()
	nb.clear_calls()
	var bv := H.spawn_dummy(w, Vector3(0, 0, 4), 5.0, 0.0, {"name": "BriqVictim"})
	var bn := H.spawn_dummy(w, Vector3(1.8, 0, 4), 500.0, 0.0, {"name": "BriqNeighbor"})
	await H.await_physics(self, 2)
	var bq4: Node = c4.spawn_world(S.BRIQUETTE_PATH, {"spawn_pos": Vector3(0, 0.06, 4), "dps": 25.0, "life_sec": 4.0, "radius": 1.2,
		"brat_damage": burst, "brat_radius": 3.0, "owner_peer": 1, "uid": 4242})
	if bq4 != null:
		bq4.set_physics_process(false)
		bq4.step(0.25)
		H.ok(bool(bv.get("is_dead")), "briquette kills the 5 HP robot")
		H.near(float(bn.last(&"apply_damage").get("amount", 0)), burst, 0.01, "briquette kill also bursts")
	else:
		H.ok(false, "spawn_world briquette")
	_clear_world()
	for n in [bv, bn, nb, nfar]:
		n.queue_free()
	await H.await_physics(self, 2)

	# --- real enemies.
	for path in ["res://entities/enemies/StarshipEnforcer.tscn", "res://entities/enemies/HeavyQuadMech.tscn"]:
		if not ResourceLoader.exists(path):
			H.ok(false, "missing " + path)
			continue
		var en: Node3D = (load(path) as PackedScene).instantiate()
		w.root.add_child(en)
		en.global_position = Vector3(0, 0, -5)
		await H.await_physics(self, 3)
		if "cryo_stacks" in en:
			en.set("cryo_stacks", 2.0)
		var hp0 := float(en.get("hp")) + float(en.get("shield") if en.get("shield") != null else 0.0)
		var er := H.fresh_entry(ID, stats)
		var cr := _ctx(w, stats, er)
		var o := H.head_pos(w)
		var tp: Vector3 = cr.aim_point(en)
		S.server_fire(cr, stats, er, o, (tp - o).normalized(), {})
		var hp1 := float(en.get("hp")) + float(en.get("shield") if en.get("shield") != null else 0.0)
		H.ok(hp1 < hp0, "%s takes flame damage (%.0f -> %.0f)" % [path.get_file(), hp0, hp1])
		if "cryo_stacks" in en:
			H.near(float(en.get("cryo_stacks")), 0.0, 0.001, "%s cryo cleared by flame" % path.get_file())
		en.queue_free()
		_clear_world()
		await H.await_physics(self, 2)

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
