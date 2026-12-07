extends SceneTree
## Weapons worker F — gadget #14 MA 26100 Textbook Grenade (behavior throwable + world/ThrownGadget.gd).
## GDD: 120 dmg in 6 m after a 1 s fuse, Overwhelmed (+25% dmg taken, -30% speed, 6 s; bosses +10% / 3 s),
## carry 3; New Edition 9 s / bosses 4.5 s; Required Reading: 6 m zone, 4 s, re-applies once per second.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w14_textbook.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const BEH_PATH := "res://entities/weapons/behaviors/throwable.gd"
const DT := 1.0 / 60.0
const WID := &"textbook_grenade"


func _initialize() -> void:
	_run.call_deferred()


func _spawn(w: Dictionary, tier: int, center: Vector3) -> Node:
	var B: Script = load(BEH_PATH)
	var stats: Dictionary = H.stats_for(WID, tier)
	var entry: Dictionary = H.fresh_entry(WID, stats, tier)
	var ctx: RefCounted = H.make_ctx(w, WID, stats, entry)
	return B.call(&"spawn_throw", ctx, WID, stats, center, Vector3.FORWARD, {"manual_sim": true, "pos": center, "vel": Vector3.ZERO})


func _step(n: Node, sec: float, dt: float = DT) -> void:
	var t: float = 0.0
	while t < sec - 1e-6 and is_instance_valid(n) and not n.is_queued_for_deletion():
		n.call(&"sim_step", dt)
		t += dt


var t_ref: int = 0


func _left(d: Node, key: StringName) -> float:
	return (float(d.get_meta(key, 0)) - t_ref) / 1000.0


func _clear(w: Dictionary) -> void:
	for d in w["dummies"]:
		if is_instance_valid(d):
			d.queue_free()
	(w["dummies"] as Array).clear()


func _run() -> void:
	var w: Dictionary = H.build(self, {"rig": false})
	await H.await_physics(self, 3)

	# ---------------------------------------------------------------- A: blast, radius, fuse, Overwhelmed
	var c := Vector3(0, 0.1, -8)
	var d_in: Node = H.spawn_dummy(w, Vector3(3, 0, -8), 10000.0)
	var d_in2: Node = H.spawn_dummy(w, Vector3(0, 0, -12), 10000.0)
	var d_out: Node = H.spawn_dummy(w, Vector3(7.5, 0, -8), 10000.0)
	var boss: Node = H.spawn_dummy(w, Vector3(-3, 0, -8), 10000.0, 0.0, {"boss": true})
	await H.await_physics(self, 3)
	var g: Node = _spawn(w, 0, c)
	H.ok(g != null, "textbook spawned")
	H.near(float(g.get("damage")), 120.0, 0.001, "damage 120")
	H.near(float(g.get("radius")), 6.0, 0.001, "radius 6 m")
	H.near(float(g.get("fuse")), 1.0, 0.001, "fuse 1.0 s")
	_step(g, 0.95)
	H.ok(not bool(g.get("exploded")), "not exploded at 0.95 s")
	H.near(float(d_in.call(&"total_dealt")), 0.0, 0.001, "no damage before the fuse")
	t_ref = Time.get_ticks_msec()
	_step(g, 0.1)
	H.ok(bool(g.get("exploded")), "exploded at 1.0 s")
	H.near(float(d_in.call(&"total_dealt")), 120.0, 0.01, "robot 3 m away takes 120")
	H.near(float(d_in2.call(&"total_dealt")), 120.0, 0.01, "robot 4 m away takes 120")
	H.near(float(d_out.call(&"total_dealt")), 0.0, 0.001, "robot 7.5 m away untouched")
	var lc: Dictionary = d_in.call(&"last", &"apply_damage")
	H.eq(StringName(str(lc.get("type", ""))), &"kinetic", "kinetic damage")
	H.ok(lc.get("source", null) == w["player"], "damage credited to the thrower")
	H.near(float(d_in.get_meta(&"pve_overwhelmed_mult", 0.0)), 1.25, 0.001, "Overwhelmed +25% damage taken")
	H.near(_left(d_in, &"pve_overwhelmed_until"), 6.0, 0.2, "Overwhelmed lasts 6 s")
	H.near(float(d_in.get_meta(&"pve_slow_mult", 0.0)), 0.70, 0.001, "Overwhelmed -30% move speed")
	H.ok(not d_out.has_meta(&"pve_overwhelmed_until"), "outside robot not Overwhelmed")
	H.near(float(boss.get_meta(&"pve_overwhelmed_mult", 0.0)), 1.10, 0.001, "boss: +10% damage taken")
	H.near(_left(boss, &"pve_overwhelmed_until"), 3.0, 0.2, "boss: Overwhelmed 3 s")
	H.near(float(boss.get_meta(&"pve_slow_mult", 1.0)), 0.90, 0.001, "boss: only -10% speed")
	# Overwhelmed actually amplifies the next player hit through WeaponContext.deal_damage.
	var ctx0: RefCounted = H.make_ctx(w, &"")
	var before: float = float(d_in.call(&"total_dealt"))
	ctx0.call(&"deal_damage", d_in, 100.0, &"kinetic", Vector3(3, 1, -8), false, {})
	H.near(float(d_in.call(&"total_dealt")) - before, 125.0, 0.5, "player hit on Overwhelmed robot: 100 -> 125")
	await H.await_frames(self, 2)
	H.ok(not is_instance_valid(g) or g.is_queued_for_deletion(), "grenade node freed after detonation (no zone)")
	_clear(w)
	await H.await_frames(self, 2)

	# ---------------------------------------------------------------- B: walls block the blast
	var d_behind: Node = H.spawn_dummy(w, Vector3(0, 0, -22.5), 10000.0)
	var d_front: Node = H.spawn_dummy(w, Vector3(2, 0, -17), 10000.0)
	await H.await_physics(self, 3)
	var gb: Node = _spawn(w, 0, Vector3(0, 0.1, -19.2))
	_step(gb, 1.05)
	H.near(float(d_front.call(&"total_dealt")), 120.0, 0.01, "robot in front of wall hit")
	H.near(float(d_behind.call(&"total_dealt")), 0.0, 0.001, "robot behind the wall (3.3 m) protected (LOS)")
	_clear(w)
	await H.await_frames(self, 2)

	# ---------------------------------------------------------------- C: real throw, carry 3
	var stats: Dictionary = H.stats_for(WID, 0)
	H.eq(int(stats.get("mag", 0)), 3, "carry 3 (mag)")
	var entry: Dictionary = H.fresh_entry(WID, stats, 0)
	var r: Dictionary = H.server_fire_behavior(w, WID, Vector3(0, 0, -1), {}, {"entry": entry, "stats": stats})
	var fx: Dictionary = r["fx"]
	H.ok(bool(fx.get("ok", false)), "throw ok")
	H.eq(int(fx.get("ammo", 0)), 1, "throw spends 1 carry")
	H.near(float(entry.get("mag", 0)), 2.0, 0.001, "2 left after first throw")
	var node: Node = w["root"].get_node_or_null("Thrown_textbook_%d" % int(fx.get("uid", 0)))
	H.ok(node != null, "thrown node found")
	var land: Array = []
	if node != null:
		node.connect(&"detonated", func(p: Vector3, _h: Array) -> void: land.append(p))
	await H.await_sec(self, 1.4)
	H.eq(land.size(), 1, "thrown textbook detonated on its own fuse")
	if land.size() == 1:
		var p: Vector3 = land[0]
		print("INFO: throw landed/detonated at ", p)
		H.ok(p.z < -5.0 and p.z > -19.8, "lands in front of the thrower (z=%.2f)" % p.z)
		H.near(p.y, 0.08, 0.4, "rests on the ground")
	H.server_fire_behavior(w, WID, Vector3(0, 0, -1), {}, {"entry": entry, "stats": stats})
	H.server_fire_behavior(w, WID, Vector3(0, 0, -1), {}, {"entry": entry, "stats": stats})
	H.near(float(entry.get("mag", 0)), 0.0, 0.001, "3 throws empty the carry")
	var fx4: Dictionary = H.server_fire_behavior(w, WID, Vector3(0, 0, -1), {}, {"entry": entry, "stats": stats})["fx"]
	H.ok(not bool(fx4.get("ok", false)), "4th throw refused (no carry)")
	await H.await_sec(self, 1.4)

	# ---------------------------------------------------------------- D: Senior New Edition
	var ds: Node = H.spawn_dummy(w, Vector3(2, 0, -8), 10000.0)
	var dsb: Node = H.spawn_dummy(w, Vector3(-2, 0, -8), 10000.0, 0.0, {"boss": true})
	await H.await_physics(self, 3)
	var gs: Node = _spawn(w, 3, c)
	t_ref = Time.get_ticks_msec()
	_step(gs, 1.05)
	H.near(_left(ds, &"pve_overwhelmed_until"), 9.0, 0.2, "New Edition: Overwhelmed 9 s")
	H.near(_left(dsb, &"pve_overwhelmed_until"), 4.5, 0.2, "New Edition: bosses 4.5 s")
	_clear(w)
	await H.await_frames(self, 2)

	# ---------------------------------------------------------------- E: Grad Required Reading zone
	var dz: Node = H.spawn_dummy(w, Vector3(3, 0, -8), 10000.0)
	var dz_out: Node = H.spawn_dummy(w, Vector3(8, 0, -8), 10000.0)
	await H.await_physics(self, 3)
	var gz: Node = _spawn(w, 4, c)
	var ended: Array = []
	gz.connect(&"zone_ended", func() -> void: ended.append(true))
	_step(gz, 1.05)
	H.ok(bool(gz.get("exploded")) and bool(gz.get("zone_active")), "Required Reading: zone active after blast")
	H.ok(is_instance_valid(gz) and not gz.is_queued_for_deletion(), "zone node persists")
	var applied0: int = int(dz.call(&"count", &"apply_status"))
	_step(gz, 4.1, 0.05)
	H.eq(int(gz.get("zone_ticks")) if is_instance_valid(gz) else -1, 4, "zone re-applies 4 times (1/s for 4 s)")
	H.eq(int(dz.call(&"count", &"apply_status")) - applied0, 4, "robot inside re-Overwhelmed 4 times")
	H.eq(int(dz_out.call(&"count", &"apply_status")), 0, "robot outside the 6 m zone untouched")
	H.eq(ended.size(), 1, "zone_ended emitted")
	H.ok(gz.is_queued_for_deletion(), "zone node frees itself after 4 s")
	_clear(w)
	H.done(self)
