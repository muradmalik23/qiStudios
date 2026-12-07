extends SceneTree
## Harness + WeaponContext self-test (owner: worker B). No-rig mode; uses a runtime test behavior.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_rig_harness.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const Reg := preload("res://entities/weapons/behaviors/BehaviorRegistry.gd")

const TEST_BEHAVIOR := """
extends RefCounted
static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary) -> Dictionary:
	var r: Dictionary = ctx.raycast(origin, dir, float(stats.get("range_m", 100.0)))
	var fx := {"ok": true, "origin": origin, "end": r["position"], "hit": r["hit"]}
	if r["target"] != null:
		var d: Dictionary = ctx.deal_damage(r["target"], float(stats.get("damage", 10.0)), stats.get("damage_type", &"kinetic"), r["position"], r["weakpoint"], {"wp_area": r["wp_area"]})
		fx["dealt"] = d["dealt"]
		fx["killed"] = d["killed"]
		fx["wp"] = r["weakpoint"]
	return fx
"""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var gs := GDScript.new()
	gs.source_code = TEST_BEHAVIOR
	gs.reload()
	Reg.register(&"test_hitscan", gs)
	var stats := {"id": &"test_gun", "name": "Test Gun", "kind": &"test_hitscan", "damage": 20.0, "damage_type": &"kinetic", "range_m": 100.0, "mag": 10, "ammo_per_shot": 1}

	var w: Dictionary = H.build(self, {"rig": false})
	await H.await_physics(self, 2)
	H.ok(w.player.name == "1" and w.player.is_in_group(&"player"), "fake player '1' in group player")
	H.ok(w.ctx != null and w.ctx.space != null, "ctx has physics space")

	var d = H.spawn_dummy(w, Vector3(0, 0, -10), 100.0, 0.0, {"weakpoint": true, "name": "D1"})
	var shd = H.spawn_dummy(w, Vector3(6, 0, -10), 100.0, 60.0, {"name": "D2"})
	await H.await_physics(self, 3)

	# body shot
	var r: Dictionary = H.server_fire_behavior(w, &"test_gun", d, {}, {"stats": stats})
	H.ok(bool(r.fx.get("ok", false)), "test behavior server_fire ok")
	H.near(d.total_dealt(), 20.0, 0.01, "body shot deals 20")
	H.eq(r.entry.mag, 9.0, "harness spends 1 ammo")
	H.ok(d.last(&"apply_damage").get("order") == "legacy", "ctx uses EnemyBase legacy arg order")

	# head shot -> weakpoint x2 (EnemyBase/dummy applies it, ctx must not)
	d.clear_calls()
	r = H.server_fire_behavior(w, &"test_gun", d, {}, {"stats": stats, "head": true})
	H.ok(bool(r.fx.get("wp", false)), "head ray resolves weakpoint area")
	H.near(d.total_dealt(), 40.0, 0.01, "weakpoint x2 applied once (20 -> 40)")

	# plasma vs shield 1.5x (dummy), shield_mult opts only when shield active
	var ctx = H.make_ctx(w, &"test_gun", stats)
	ctx.deterministic = true
	var res: Dictionary = ctx.deal_damage(shd, 20.0, &"plasma", shd.body_point(), false)
	H.near(res.dealt, 30.0, 0.01, "plasma 1.5x vs shield via enemy (20 -> 30)")
	res = ctx.deal_damage(shd, 10.0, &"sonic", shd.body_point(), false, {"shield_mult": 2.0})
	H.near(res.dealt, 20.0, 0.01, "shield_mult 2.0 applied while shield up")
	# lead ruling: shield_mult only on the shield-absorbed part. S=10, D=20, m=2 -> 10 shield + (20-5)=15 hp = 25
	shd.shield = 10.0
	var hp_b: float = shd.hp
	res = ctx.deal_damage(shd, 20.0, &"sonic", shd.body_point(), false, {"shield_mult": 2.0})
	H.near(res.amount, 25.0, 0.01, "shield split: effective 25 (10 shield x2-absorbed + 15 hp)")
	H.near(hp_b - float(shd.hp), 15.0, 0.01, "shield split: hp takes leftover raw 15 (HP never multiplied)")
	H.near(float(shd.shield), 0.0, 0.01, "shield split: shield emptied")
	shd.shield = 0.0
	res = ctx.deal_damage(shd, 10.0, &"sonic", shd.body_point(), false, {"shield_mult": 2.0})
	H.near(res.dealt, 10.0, 0.01, "shield_mult ignored when no shield")

	# overwhelmed meta
	shd.set_meta(&"pve_overwhelmed_until", Time.get_ticks_msec() + 5000)
	shd.set_meta(&"pve_overwhelmed_mult", 1.25)
	res = ctx.deal_damage(shd, 20.0, &"kinetic", shd.body_point(), false)
	H.near(res.dealt, 25.0, 0.01, "overwhelmed x1.25")
	shd.remove_meta(&"pve_overwhelmed_until")

	# downed owner -> 0.5
	w.player.set_downed(true)
	res = ctx.deal_damage(shd, 20.0, &"kinetic", shd.body_point(), false)
	H.near(res.dealt, 10.0, 0.01, "downed owner deals 50%")
	w.player.set_downed(false)

	# brittle 3x via cryo status (enemy applies)
	ctx.apply_status(shd, &"cryo", {"stacks": 2})
	res = ctx.deal_damage(shd, 10.0, &"kinetic", shd.body_point(), false)
	H.near(res.dealt, 30.0, 0.01, "brittle shatter 3x applied once by enemy")

	# EventBus damage_dealt + kill_feed
	var got := {"dmg": 0, "kill": 0}
	var bus := root.get_node_or_null("EventBus")
	if bus != null:
		bus.damage_dealt.connect(func(_p, _t, _a, _c, _pos): got["dmg"] += 1)
		bus.kill_feed.connect(func(_e): got["kill"] += 1)
	var k = H.spawn_dummy(w, Vector3(-4, 0, -8), 15.0, 0.0, {"name": "K", "display_name": "Scrapper"})
	await H.await_physics(self, 2)
	res = ctx.deal_damage(k, 20.0, &"kinetic", k.body_point(), false)
	H.ok(bool(res.killed), "kill detected")
	if bus != null:
		H.eq(got["dmg"], 1, "EventBus.damage_dealt emitted once")
		H.eq(got["kill"], 1, "EventBus.kill_feed emitted once")
	res = ctx.deal_damage(k, 20.0, &"kinetic", k.body_point(), false)
	H.near(res.dealt, 0.0, 0.001, "no damage to dead target")

	# statuses
	ctx.apply_status(d, &"stagger", {"sec": 1.2})
	ctx.apply_status(d, &"emp", {"sec": 8.0, "damage": 0.0})
	ctx.apply_status(d, &"knockback", {"vec": Vector3(0, 0, -12)})
	ctx.apply_status(d, &"overwhelmed", {"mult": 1.25, "slow": 0.3, "sec": 6.0})
	ctx.apply_status(d, &"detour", {"sec": 1.5})
	ctx.apply_status(d, &"clear_cryo")
	H.ok(d.count(&"apply_stagger") == 1 and is_equal_approx(d.last(&"apply_stagger").sec, 1.2), "stagger 1.2 s routed")
	H.ok(d.count(&"apply_emp") == 1 and is_equal_approx(d.last(&"apply_emp").sec, 8.0), "emp 8 s routed")
	H.ok(d.knockback_total.is_equal_approx(Vector3(0, 0, -12)), "knockback routed")
	H.ok(d.count(&"apply_slow") == 1 and is_equal_approx(d.last(&"apply_slow").mult, 0.7), "overwhelmed slow 0.7")
	H.ok(d.statuses.has(&"detour"), "detour via apply_status")
	H.ok(d.count(&"clear_cryo") == 1, "clear_cryo routed")

	# queries
	var near: Array = ctx.targets_in_radius(Vector3(0, 1, -10), 3.0)
	H.ok(near.has(d) and not near.has(shd), "targets_in_radius 3 m picks only D1")
	var cone: Array = ctx.targets_in_cone(H.head_pos(w), Vector3(0, 0, -1), 18.0, 20.0)
	H.ok(cone.has(d) and not cone.has(shd), "targets_in_cone 40deg picks D1 only")
	# pierce: line of 3 dummies, then wall
	var p1 = H.spawn_dummy(w, Vector3(0, 0, -13), 500.0, 0.0, {"name": "P1"})
	var p2 = H.spawn_dummy(w, Vector3(0, 0, -16), 500.0, 0.0, {"name": "P2"})
	await H.await_physics(self, 2)
	var pr: Array = ctx.raycast_pierce(H.head_pos(w) + Vector3(0, -0.7, 0), Vector3(0, 0, -1), 60.0, 5, 0.0)
	var tcount := 0
	for h in pr:
		if h["target"] != null:
			tcount += 1
	H.eq(tcount, 3, "raycast_pierce hits 3 targets in line")
	H.ok(pr.size() == 4 and pr[3]["target"] == null, "raycast_pierce ends with blocking wall hit")
	var pr2: Array = ctx.raycast_pierce(H.head_pos(w) + Vector3(0, -0.7, 0), Vector3(0, 0, -1), 60.0, 5, 0.5)
	H.ok(ctx.last_pierce_end.z < -21.0, "wall_pierce 0.5 m passes 0.4 m wall (end z=%.1f)" % ctx.last_pierce_end.z)
	H.ok(pr2.size() == 3, "pierced-wall result has no wall entry")

	# spawn_world
	var gs2 := GDScript.new()
	gs2.source_code = "extends Node3D\nvar rig\nvar ctx\nvar hp := 0.0\nvar setup_called := false\nfunc setup(init: Dictionary) -> void:\n\tsetup_called = is_inside_tree()\n"
	gs2.reload()
	var tmp := "user://_wpn_spawn_test.gd"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	f.store_string(gs2.source_code)
	f.close()
	var n: Node = ctx.spawn_world(tmp, {"hp": 300.0, "pos": Vector3(1, 0, -3)})
	H.ok(n != null and is_equal_approx(n.hp, 300.0) and n.ctx == ctx and n.setup_called, "spawn_world sets init/ctx and calls setup() in tree")
	H.ok(n != null and n.global_position.is_equal_approx(Vector3(1, 0, -3)), "spawn_world positions node")

	# award_bb / heal
	ctx.award_bb(10, &"test")
	H.eq(w.player.boiler_bucks, 10, "award_bb -> add_boiler_bucks")
	Reg.register(&"test_hitscan", null)
	H.ok(Reg.behavior(&"definitely_missing_kind") == null, "registry tolerates missing behavior")
	H.done(self)
