extends SceneTree
## Weapon #2 Coil-Nailer 2K1 (projectile.gd + ProjectileManager) - proves GDD numbers headless. Owner: weapons worker C-ballistics.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w02_nailer.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const B := preload("res://entities/weapons/behaviors/projectile.gd")
const BC := preload("res://entities/projectiles/BallisticsCommon.gd")
const PM_PATH := "res://entities/projectiles/ProjectileManager.gd"
const ID := &"coil_nailer_2k1"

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


func _alt(w: Dictionary, ctx: RefCounted, stats: Dictionary, entry: Dictionary, target: Node3D) -> Dictionary:
	return B.alt_fire(ctx, stats, entry, H.head_pos(w), H.dir_to(w, target), {})


func _hit(arr: Array) -> int:
	var n := 0
	for d: Node in arr:
		if d.count(&"apply_damage") > 0:
			n += 1
	return n


func _clear(arr: Array) -> void:
	for d: Node in arr:
		d.clear_calls()


func _run() -> void:
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.connect(&"damage_dealt", _on_dmg)
	var w := H.build(self, {"rig": false, "wall_z": -40})
	var pm: Node = (load(PM_PATH) as Script).new()
	pm.name = "ProjectileManager"
	w.root.add_child(pm)
	var stats := H.stats_for(ID, 0)
	H.eq(String(stats.get("kind", "")), "projectile", "def kind projectile")
	var DMG: float = float(stats.get("damage", 0))
	H.ok(DMG >= 20.0 and DMG <= 80.0, "nail damage %.1f read from the def (balance pass: 42)" % DMG)
	H.eq(String(stats.get("damage_type", "")), "kinetic", "kinetic")
	H.eq(String(stats.get("fire_mode", "")), "semi", "semi-auto")
	H.near(float(stats.get("rpm", 0)), 330.0, 0.001, "330 rpm")
	H.near(float(stats.get("mag", 0)), 18.0, 0.001, "mag 18")
	H.near(float(stats.get("muzzle_speed", 0)), 180.0, 0.001, "muzzle 180 m/s")
	H.near(BC.pf(stats, "alt_damage", 0), 45.0, 0.001, "Arc-Pin 45")
	H.eq(BC.pi_(stats, "alt_cost", 0), 2, "Arc-Pin costs 2")
	H.eq(BC.pi_(stats, "alt_chains", 0), 3, "3 chains")
	H.near(BC.pf(stats, "alt_chain_radius", 0), 10.0, 0.001, "10 m chain radius")
	H.near(BC.pf(stats, "alt_stun", 0), 1.5, 0.001, "1.5 s stun")
	H.near(BC.pf(stats, "alt_cooldown", 0), 0.45, 0.001, "0.45 s cooldown")
	stats["spread_deg"] = 0.0   # travel-time assertions need the nail to fly straight

	# --- travelling nail: no damage on the fire frame, exactly one hit of 34 on arrival.
	var d := H.spawn_dummy(w, Vector3(0, 0, -10), 100000.0, 0.0, {"name": "D"})
	await H.await_physics(self, 3)
	var entry := H.fresh_entry(ID, stats)
	var ctx := _ctx(w, stats, entry)
	_events = 0
	var fx: Dictionary = B.server_fire(ctx, stats, entry, H.head_pos(w), H.dir_to(w, d), {})
	H.ok(bool(fx.get("projectile", false)), "nail is a real PM projectile (fx.projectile)")
	H.eq(d.count(&"apply_damage"), 0, "no damage on the fire frame (travel time)")
	await H.await_physics(self, 20)
	H.eq(d.count(&"apply_damage"), 1, "nail hits once")
	H.near(float(d.last(&"apply_damage").get("amount", 0)), DMG, 0.01, "nail deals the def damage")
	H.eq(String(d.last(&"apply_damage").get("type", "")), "kinetic", "nail kinetic")
	H.eq(_events, 1, "damage_dealt exactly once per nail (PM on_hit path)")

	# --- kinetic nail shatters BRITTLE enemies (EnemyBase x3): 102, once.
	var br := H.spawn_dummy(w, Vector3(4, 0, -10), 100000.0, 0.0, {"name": "Brittle"})
	await H.await_physics(self, 2)
	br.apply_brittle_frozen()
	_events = 0
	B.server_fire(ctx, stats, entry, H.head_pos(w), H.dir_to(w, br), {})
	await H.await_physics(self, 20)
	H.eq(br.count(&"apply_damage"), 1, "brittle nail one hit")
	H.ok(bool(br.last(&"apply_damage").get("shatter", false)), "SHATTER")
	H.near(float(br.last(&"apply_damage").get("dealt", 0)), DMG * 3.0, 0.01, "kinetic shatter = def damage x 3")
	H.eq(_events, 1, "shatter damage_dealt once")

	# --- no-PM / instant fallback still deals 34 immediately.
	d.clear_calls()
	fx = B.server_fire(ctx, stats, entry, H.head_pos(w), H.dir_to(w, d), {"instant": true})
	H.near(float(d.last(&"apply_damage").get("amount", 0)), DMG, 0.01, "instant fallback deals the def damage")
	H.ok(not fx.has("projectile"), "instant fallback is not a PM projectile")

	# --- Arc-Pin: 45 EMP + 1.5 s stun to the primary, chains to 3 more within 10 m.
	var prim := H.spawn_dummy(w, Vector3(-20, 0, 0), 100000.0, 0.0, {"name": "Prim"})
	var near_list: Array = [
		H.spawn_dummy(w, Vector3(-20, 0, 3), 100000.0, 0.0, {"name": "N1"}),
		H.spawn_dummy(w, Vector3(-20, 0, -3), 100000.0, 0.0, {"name": "N2"}),
		H.spawn_dummy(w, Vector3(-24, 0, 0), 100000.0, 0.0, {"name": "N3"}),
		H.spawn_dummy(w, Vector3(-22, 0, 5), 100000.0, 0.0, {"name": "N4"}),
	]
	var farc := H.spawn_dummy(w, Vector3(-20, 0, 14), 100000.0, 0.0, {"name": "FarChain"})
	await H.await_physics(self, 3)
	var ea := H.fresh_entry(ID, stats)
	var ca := _ctx(w, stats, ea)
	_events = 0
	fx = _alt(w, ca, stats, ea, prim)
	H.ok(bool(fx.get("ok", false)) and bool(fx.get("alt", false)), "Arc-Pin fires")
	H.eq(int(fx.get("ammo", 0)), 2, "Arc-Pin spends 2 nails")
	H.near(float(prim.last(&"apply_damage").get("amount", 0)), 45.0, 0.01, "primary takes 45")
	H.eq(String(prim.last(&"apply_damage").get("type", "")), "emp", "Arc-Pin damage type emp")
	var emp_calls: Array = prim.calls_of(&"apply_emp")
	H.ok(emp_calls.size() == 1 and is_equal_approx(float((emp_calls[0] as Dictionary).get("sec", 0)), 1.5), "primary EMP-stunned 1.5 s")
	H.eq(int(fx.get("chain_count", 0)), 3, "3 chain links")
	H.eq(_hit(near_list), 3, "3 of the 4 nearby robots zapped")
	H.eq(farc.count(&"apply_damage"), 0, "robot 14 m away is out of the 10 m chain")
	H.eq(_events, 4, "damage_dealt once per zapped robot (1 + 3)")
	# cooldown 0.45 s
	ca.set("now", 100.2)
	fx = _alt(w, ca, stats, ea, prim)
	H.eq(String(fx.get("reason", "")), "cooldown", "re-fire at +0.2 s blocked by cooldown")
	ca.set("now", 100.46)
	H.ok(bool(_alt(w, ca, stats, ea, prim).get("ok", false)), "re-fire at +0.46 s ok")
	# not enough nails
	var e1 := H.fresh_entry(ID, stats)
	e1["mag"] = 1.0
	H.eq(String(_alt(w, _ctx(w, stats, e1), stats, e1, prim).get("reason", "")), "ammo", "1 nail left: Arc-Pin refused (needs 2)")
	# wet target: the GDD number (3) holds in the default campus drizzle; a def can opt in to a wet bonus.
	prim.set_meta(&"is_wet", true)
	var ew := H.fresh_entry(ID, stats)
	fx = _alt(w, _ctx(w, stats, ew), stats, ew, prim)
	H.eq(int(fx.get("chain_count", 0)), 3, "wet target, default def: still 3 chains (GDD)")
	var wet_stats := stats.duplicate(true)
	(wet_stats["params"] as Dictionary)["alt_wet_bonus_chains"] = 1
	var ew2 := H.fresh_entry(ID, wet_stats)
	fx = _alt(w, _ctx(w, wet_stats, ew2), wet_stats, ew2, prim)
	H.eq(int(fx.get("chain_count", 0)), 4, "opt-in alt_wet_bonus_chains 1: wet target -> 4 chains")
	prim.remove_meta(&"is_wet")
	# senior Lab Partner: 4 chains
	var so := _with_perk(stats, "senior")
	H.near(BC.eff_pf(so, "alt_chains", 0), 4.0, 0.001, "Lab Partner override alt_chains 4")
	_clear(near_list)
	var es := H.fresh_entry(ID, so)
	fx = _alt(w, _ctx(w, so, es), so, es, prim)
	H.eq(int(fx.get("chain_count", 0)), 4, "Lab Partner: 4 chains")
	H.eq(_hit(near_list), 4, "Lab Partner zaps all 4 nearby")

	# --- grad Kirchhoff's Law: an Arc-Pin kill refunds 2 nails and resets the cooldown.
	var gs := _with_perk(stats, "grad")
	var victim := H.spawn_dummy(w, Vector3(0, 0, 12), 40.0, 0.0, {"name": "Kirch"})
	await H.await_physics(self, 2)
	var eg := H.fresh_entry(ID, gs)
	var cg := _ctx(w, gs, eg)
	fx = _alt(w, cg, gs, eg, victim)
	H.ok(bool(fx.get("kill", false)), "Arc-Pin kills the 40 hp robot")
	H.eq(int(fx.get("ammo", -99)), 0, "Kirchhoff: net 0 nails spent (refund 2)")
	H.ok(bool(fx.get("cooldown_reset", false)), "Kirchhoff: cooldown reset")
	H.ok(bool(_alt(w, cg, gs, eg, prim).get("ok", false)), "Arc-Pin again at the same instant")

	H.done(self)
