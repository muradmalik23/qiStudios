extends SceneTree
## Weapon #10 World's Largest Drum Mortar (lob.gd + MortarShell.gd): proves the GDD §1 numbers headless.
## Owner: weapons worker E.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w10_drum.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const B := preload("res://entities/weapons/behaviors/lob.gd")
const SHELL_PATH := "res://entities/weapons/world/MortarShell.gd"
const ID := &"drum_mortar"


func _initialize() -> void:
	_run.call_deferred()


func _ctx(w: Dictionary, stats: Dictionary, entry: Dictionary) -> RefCounted:
	var c: RefCounted = H.make_ctx(w, ID, stats, entry)
	c.set("deterministic", true)
	return c


func _shell(w: Dictionary, uid: int) -> Node:
	return (w.root as Node).find_child("MortarShell_%d" % uid, true, false)


## Fire through the behavior and wait for the host shell to explode. Returns {fx, shell, result, entry}.
func _fire(w: Dictionary, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, params: Dictionary = {}) -> Dictionary:
	var ctx := _ctx(w, stats, entry)
	var fx: Dictionary = B.server_fire(ctx, stats, entry, origin, dir, params)
	var out := {"fx": fx, "shell": null, "result": {}, "entry": entry, "ctx": ctx}
	if not bool(fx.get("ok", false)):
		return out
	var sh := _shell(w, int(fx.get("uid", 0)))
	out["shell"] = sh
	# The explosion happens between boom_lo_ms and boom_hi_ms (the last await window): reveal timing is
	# bounded by this window, so a stalled frame on a loaded machine can't fail the check.
	var lo_ms := Time.get_ticks_msec()
	for _i in 600:
		if sh == null or not is_instance_valid(sh):
			break
		if bool(sh.get("exploded")):
			out["result"] = sh.get("result")
			out["boom_lo_ms"] = lo_ms
			out["boom_hi_ms"] = Time.get_ticks_msec()
			break
		lo_ms = Time.get_ticks_msec()
		await physics_frame
	return out


## Analytic landing point on a flat floor at y = floor_y (trapezoid integration of constant gravity is exact).
func _predict_landing(origin: Vector3, vel: Vector3, g: float, floor_y: float) -> Vector3:
	# origin.y + vy t - 0.5 g t^2 = floor_y
	var a := 0.5 * g
	var b := -vel.y
	var c := floor_y - origin.y
	var t := (-b + sqrt(b * b - 4.0 * a * c)) / (2.0 * a)
	return Vector3(origin.x + vel.x * t, floor_y, origin.z + vel.z * t)


func _run() -> void:
	var w := H.build(self, {"rig": false})
	await H.await_physics(self, 3)
	var stats := H.stats_for(ID, 0)
	stats["crit_chance"] = 0.0

	# ------------------------------------------------------------------ data numbers
	H.near(float(stats.get("damage", 0)), 180.0, 0.01, "mortar damage 180 (Common)")
	H.eq(str(stats.get("damage_type", "")), "thermite", "mortar damage type thermite")
	H.eq(int(stats.get("mag", 0)), 4, "mortar mag 4")
	H.near(float(stats.get("reload_sec", 0)), 2.8, 0.001, "mortar reload 2.8 s")
	H.eq(int(stats.get("reserve", 0)), 16, "mortar reserve 16")
	H.near(float(stats.get("rpm", 0)), 60.0, 0.01, "mortar 60 RPM")
	H.near(B._p(stats, "aoe_radius", 0.0), 5.0, 0.001, "AoE radius 5 m")
	H.near(B._p(stats, "reveal_radius", 0.0), 20.0, 0.001, "reveal radius 20 m")
	H.near(B._p(stats, "reveal_sec", 0.0), 4.0, 0.001, "reveal 4 s")

	# ------------------------------------------------------------------ A: arc lands where physics says
	var origin := Vector3(0, 1.6, 0)
	var dir := Vector3(1.0, 0.15, 0.0).normalized()
	var v0 := B.launch_velocity(dir, B._p(stats, "shell_speed", 28.0))
	var g := B._p(stats, "gravity", 14.0)
	var land := _predict_landing(origin, v0, g, 0.0)
	print("predicted landing ", land, " v0 ", v0)
	H.ok(v0.y > dir.y * v0.length(), "launch is lofted above the aim ray")
	# Dummies off the flight line (perpendicular, +-Z): 4 m (inside 5), 6.5 m (outside), 15 m (reveal), 25 m (no reveal).
	var d_in := H.spawn_dummy(w, land + Vector3(0, 0, 4.0), 1000.0)
	var d_out := H.spawn_dummy(w, land + Vector3(0, 0, -6.5), 1000.0)
	var d_rev := H.spawn_dummy(w, land + Vector3(0, 0, 15.0), 1000.0)
	var d_far := H.spawn_dummy(w, land + Vector3(0, 0, -25.0), 1000.0)
	await H.await_physics(self, 3)
	var e1 := H.fresh_entry(ID, stats)
	var r1 := await _fire(w, stats, e1, origin, dir)
	H.ok(bool(r1.fx.get("ok", false)), "server_fire ok")
	H.ok(r1.shell != null, "a MortarShell world node was spawned under the world")
	var res: Dictionary = r1.result
	H.ok(not res.is_empty(), "shell exploded on its own (physics sweep hit the floor)")
	var hit_pos: Vector3 = res.get("pos", Vector3(INF, INF, INF))
	H.near(hit_pos.distance_to(land), 0.0, 0.6, "shell landed at the ballistic landing point (lobbed arc)")
	H.near(hit_pos.y, 0.0, 0.05, "impact on the floor surface (raycast), not a y=0 assumption")
	H.ok(hit_pos.x > 25.0, "lob carried > 25 m downrange (x=%.1f)" % hit_pos.x)
	# AoE: 180 flat inside 5 m, none outside.
	H.eq(d_in.count(&"apply_damage"), 1, "dummy 4 m from the blast is hit once")
	H.near(float(d_in.last(&"apply_damage").get("amount", 0.0)), 180.0, 0.01, "dummy at 4 m takes exactly 180")
	H.eq(str(d_in.last(&"apply_damage").get("type", "")), "thermite", "AoE damage type thermite")
	H.eq(d_out.count(&"apply_damage"), 0, "dummy 6.5 m from the blast takes nothing")
	H.eq(d_rev.count(&"apply_damage"), 0, "dummy 15 m away takes nothing")
	# Reveal: within 20 m for 4 s.
	var now_ms := Time.get_ticks_msec()
	var until_rev := int(d_rev.get_meta(&"pve_revealed_until", 0))
	H.ok(until_rev > now_ms, "dummy 15 m away is revealed")
	var rev_ms := int(B._p(stats, "reveal_sec", 4.0) * 1000.0)
	var lo := int(r1.get("boom_lo_ms", 0)) + rev_ms - 20
	var hi := int(r1.get("boom_hi_ms", 0)) + rev_ms + 20
	H.ok(until_rev >= lo and until_rev <= hi, "reveal lasts %.1f s from the blast (until %d in [%d, %d])" % [rev_ms / 1000.0, until_rev, lo, hi])
	H.ok(d_out.has_meta(&"pve_revealed_until"), "dummy 6.5 m away is revealed too")
	H.ok(not d_far.has_meta(&"pve_revealed_until"), "dummy 25 m away is NOT revealed")
	H.eq((res.get("revealed", []) as Array).size(), 3, "3 robots revealed (4, 6.5, 15 m)")
	H.ok(d_in.knockback_total.length() > 0.1, "AoE knocks the robot back")
	for d in [d_in, d_out, d_rev, d_far]:
		d.queue_free()
	await H.await_physics(self, 3)

	# ------------------------------------------------------------------ B: ammo (rig-equivalent spend)
	var e2 := H.fresh_entry(ID, stats)
	var shots := 0
	for _i in 4:
		var rr := H.server_fire_behavior(w, ID, Vector3(0.0, 0.4, -1.0), {}, {"entry": e2, "stats": stats, "origin": Vector3(0, 1.6, 0)})
		if bool((rr.fx as Dictionary).get("ok", false)):
			shots += 1
	H.eq(shots, 4, "4 shells fired")
	H.near(float(e2.get("mag", -1)), 0.0, 0.001, "mag 4 -> 0 after 4 shells (1 per shot)")
	await H.await_sec(self, 2.5)

	# ------------------------------------------------------------------ C: direct hatch hit x2.5 (EnemyBase mult only)
	var hb := H.spawn_dummy(w, Vector3(10, 0, 8), 5000.0, 0.0, {"weakpoint": true, "weakpoint_mult": 2.5})
	var area: Area3D = hb.get("weakpoint_area")
	area.name = "Hatch"
	area.set_meta(&"socket_name", "hatch")
	await H.await_physics(self, 3)
	var hpos := area.global_position
	var o2 := Vector3(0, hpos.y, 8)
	var ctx2 := _ctx(w, stats, H.fresh_entry(ID, stats))
	var init := B.shell_init(ctx2, stats, o2, (hpos - o2).normalized())
	init["velocity"] = (hpos - o2).normalized() * 28.0
	init["gravity"] = 0.0
	var hs: Node = ctx2.spawn_world(SHELL_PATH, init)
	H.ok(hs != null, "test shell spawned via ctx.spawn_world")
	var hres: Dictionary = {}
	for _i in 120:
		if hs == null or not is_instance_valid(hs):
			break
		if bool(hs.get("exploded")):
			hres = hs.get("result")
			break
		await physics_frame
	H.ok(bool(hres.get("direct_hatch", false)), "shell sweep stopped on the open hatch weakpoint")
	var hc: Array = hb.damage_calls()
	H.eq(hc.size(), 1, "hatch robot takes ONE damage call (no extra AoE hit on top)")
	if hc.size() > 0:
		H.ok(bool(hc[0].get("weakpoint", false)), "hatch hit is a weakpoint hit")
		H.near(float(hc[0].get("amount", 0.0)), 180.0, 0.01, "behavior passes 180 (does not pre-multiply)")
		H.near(float(hc[0].get("dealt", 0.0)), 450.0, 0.01, "EnemyBase hatch mult -> 450 dealt (x2.5, not x6.25)")
	hb.queue_free()
	await H.await_physics(self, 3)

	# ------------------------------------------------------------------ D: perks
	# Senior Big Ten Encore: last shell in the mag = x1.5 damage, x1.5 radius.
	var s3 := H.stats_for(ID, 3)
	s3["crit_chance"] = 0.0
	H.ok(B.has_perk(s3, "big_ten_encore"), "tier 3 has Big Ten Encore")
	var e3 := H.fresh_entry(ID, s3)
	e3["mag"] = 1.0
	var land3 := _predict_landing(origin, B.launch_velocity(dir, 28.0), g, 0.0)
	var d7 := H.spawn_dummy(w, land3 + Vector3(0, 0, 7.0), 2000.0)  # outside 5 m, inside 7.5 m
	await H.await_physics(self, 3)
	var r3 := await _fire(w, s3, e3, origin, dir)
	H.ok(bool(r3.fx.get("finale", false)), "last shell is the finale")
	H.eq(d7.count(&"apply_damage"), 1, "finale radius 7.5 m reaches a robot at 7 m")
	H.near(float(d7.last(&"apply_damage").get("amount", 0.0)), float(s3.get("damage", 0.0)) * 1.5, 0.05, "finale damage x1.5")
	var e3b := H.fresh_entry(ID, s3)  # full mag -> not the finale
	var r3b := await _fire(w, s3, e3b, origin, dir)
	H.ok(not bool(r3b.fx.get("finale", true)), "a full-mag shell is not the finale")
	H.eq(d7.count(&"apply_damage"), 1, "normal shell (5 m) does not reach the robot at 7 m")
	d7.queue_free()
	await H.await_physics(self, 3)
	# Grad World's LARGEST: echo blast 0.4 s later, same spot, 50% damage.
	var s4 := H.stats_for(ID, 4)
	s4["crit_chance"] = 0.0
	var e4 := H.fresh_entry(ID, s4)
	var d3 := H.spawn_dummy(w, land3 + Vector3(0, 0, 3.0), 5000.0)
	await H.await_physics(self, 3)
	var r4 := await _fire(w, s4, e4, origin, dir)
	H.eq(d3.count(&"apply_damage"), 1, "grad: first blast hits once")
	await H.await_sec(self, 0.6)
	H.eq(d3.count(&"apply_damage"), 2, "grad: echo blast hits a second time ~0.4 s later")
	var calls4: Array = d3.damage_calls()
	if calls4.size() >= 2:
		H.near(float(calls4[1].get("amount", 0.0)), float(calls4[0].get("amount", 0.0)) * 0.5, 0.05, "echo blast = 50% damage")
		var dt := (int(calls4[1].get("t_msec", 0)) - int(calls4[0].get("t_msec", 0))) / 1000.0
		H.near(dt, 0.4, 0.12, "echo delay ~0.4 s")
	d3.queue_free()
	await H.await_physics(self, 3)

	# ------------------------------------------------------------------ E: real enemy integration
	for path in ["res://entities/enemies/StarshipEnforcer.tscn", "res://entities/enemies/HotBoxMortar.tscn"]:
		if not ResourceLoader.exists(path):
			H.ok(false, "missing " + path)
			continue
		var en: Node3D = (load(path) as PackedScene).instantiate()
		w.root.add_child(en)
		en.global_position = land + Vector3(0, 0, 2.5)
		await H.await_physics(self, 4)
		# Freeze the AI so it can't walk out of the 5 m blast during the ~1.5 s shell flight (damage still applies).
		en.set_physics_process(false)
		en.global_position = land + Vector3(0, 0, 2.5)
		# High HP so the blast can never kill it: the damage and reveal checks must always run exactly.
		en.set(&"max_hp", 5000.0)
		en.set(&"hp", 5000.0)
		var hp0 := float(en.get("hp")) + float(en.get("shield") if en.get("shield") != null else 0.0)
		var er := H.fresh_entry(ID, stats)
		await _fire(w, stats, er, origin, dir)
		H.ok(is_instance_valid(en), "%s still exists after the blast" % path.get_file())
		if not is_instance_valid(en):
			continue
		var hp1 := float(en.get("hp")) + float(en.get("shield") if en.get("shield") != null else 0.0)
		var blast := float(stats.get("damage", 0))
		H.near(hp0 - hp1, blast, 0.5, "%s takes exactly one flat blast (%.1f of %.0f; thermite, no falloff, no hatch)" % [path.get_file(), hp0 - hp1, blast])
		var dead: bool = ("is_dead" in en and en.get("is_dead") == true) or hp1 <= 0.0
		H.ok(not dead, "%s survives the blast at 5000 HP" % path.get_file())
		H.ok(en.has_meta(&"pve_revealed_until"), "%s is revealed by the blast" % path.get_file())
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
		var rslot := StringName(str(H.db().call(&"get_def", ID).get("slot", "heavy")))
		H.ok(bool(rig.call(&"give_weapon", rslot, ID, 0)), "rig: give_weapon(%s, drum_mortar)" % rslot)
		rig.call(&"switch_slot", rslot)
		await H.await_physics(self, 3)
		var cam_o: Vector3 = (wr.camera as Node3D).global_position
		var rland := _predict_landing(cam_o, B.launch_velocity(dir, B._p(stats, "shell_speed", 28.0)), g, 0.0)
		var rd := H.spawn_dummy(wr, rland + Vector3(0, 0, 3.0), 5000.0)
		await H.await_physics(self, 3)
		var mag0 := float((rig.call(&"get_slot_entry", rslot) as Dictionary).get("mag", 0))
		var rfx: Dictionary = H.fire_at(rig, rslot, dir)
		H.ok(bool(rfx.get("ok", false)), "rig: mortar fired through server_fire_direct (%s)" % str(rfx.get("reason", "")))
		H.near(float((rig.call(&"get_slot_entry", rslot) as Dictionary).get("mag", 0)), mag0 - 1.0, 0.001, "rig: authoritative ammo spent 1 (mag %.0f -> %.0f)" % [mag0, mag0 - 1.0])
		var t_r := Time.get_ticks_msec()
		while rd.count(&"apply_damage") == 0 and Time.get_ticks_msec() - t_r < 5000:
			await physics_frame
		H.eq(rd.count(&"apply_damage"), 1, "rig: shell landed and the 3 m robot was hit once")
		if rd.count(&"apply_damage") > 0:
			var rdmg := float((rig.call(&"get_stats", rslot) as Dictionary).get("damage", 180.0))
			var ramt := float(rd.last(&"apply_damage").get("amount", 0.0))
			var rcm := float((rig.call(&"get_stats", rslot) as Dictionary).get("crit_mult", 1.5))
			H.ok(absf(ramt - rdmg) < 0.6 or absf(ramt - rdmg * rcm) < 0.6, "rig: flat AoE = rig stats damage %.1f (Common 180) -> %.1f" % [rdmg, ramt])
	H.done(self)
