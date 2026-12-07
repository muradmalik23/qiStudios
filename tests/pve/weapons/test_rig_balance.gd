extends SceneTree
## WeaponContext balance fixes (weapons_balance.md / adversarial review):
##  - Overwhelmed applied exactly once (x1.25) on a REAL EnemyBase for source==null AND player sources (P0 #4)
##  - plasma + weapon shield_mult: no bonus leak into hull (P2 double shield split)
##  - apply_status overwhelmed merge (higher mult + later expiry, 0 slow never overwrites) and _apply_slow merge
##  - Lucky Gold Rivet bb_per_kill (flat BB to the killer), Hail Purdue Keychain heals the REVIVER
##  - ctx.log bounded; public emit_damage_dealt fires exactly once

const H := preload("res://tests/pve/weapons/_harness.gd")
const ENF := "res://entities/enemies/StarshipEnforcer.tscn"

var _events: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _on_dmg(_a = null, _b = null, _c = null, _d = null, _e = null, _f = null) -> void:
	_events += 1


func _enforcer(w: Dictionary, pos: Vector3, n: String) -> Node3D:
	var e: Node3D = (load(ENF) as PackedScene).instantiate()
	e.name = n
	w.root.add_child(e)
	e.global_position = pos
	return e


func _pool(e: Node) -> float:
	return float(e.get("hp")) + float(e.get("shield"))


func _ctx(w: Dictionary, id: StringName = &"zucrow_carbine") -> RefCounted:
	var stats := H.stats_for(id, 0)
	stats["crit_chance"] = 0.0
	var c: RefCounted = H.make_ctx(w, id, stats, H.fresh_entry(id, stats))
	c.set("deterministic", true)
	return c


func _run() -> void:
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.connect(&"damage_dealt", _on_dmg)
	var w := H.build(self, {"rig": false, "wall_z": -60, "watchdog_sec": 120.0})
	await H.await_physics(self, 2)
	var ctx := _ctx(w)

	# ---------------------------------------------------------------- Overwhelmed exactly x1.25 on a real EnemyBase
	H.ok(ResourceLoader.exists(ENF), "StarshipEnforcer.tscn exists")
	var base_e := _enforcer(w, Vector3(-4, 0, -12), "EnfBase")
	var null_e := _enforcer(w, Vector3(0, 0, -12), "EnfNull")
	var ply_e := _enforcer(w, Vector3(4, 0, -12), "EnfPlayer")
	await H.await_physics(self, 4)
	for e in [base_e, null_e, ply_e]:
		e.set("max_hp", 5000.0)
		e.set("hp", 5000.0)
		e.set("shield", 0.0)
		if "max_shield" in e:
			e.set("max_shield", 0.0)
	for e2 in [null_e, ply_e]:
		ctx.apply_status(e2, &"overwhelmed", {"mult": 1.25, "slow": 0.0, "sec": 6.0})
	var b0 := _pool(base_e)
	ctx.deal_damage(base_e, 20.0, &"kinetic", base_e.global_position, false, {"no_procs": true})
	var d_base := b0 - _pool(base_e)
	var n0 := _pool(null_e)
	ctx.deal_damage(null_e, 20.0, &"kinetic", null_e.global_position, false, {"no_procs": true, "source": null})
	var d_null := n0 - _pool(null_e)
	var p0 := _pool(ply_e)
	ctx.deal_damage(ply_e, 20.0, &"kinetic", ply_e.global_position, false, {"no_procs": true})
	var d_ply := p0 - _pool(ply_e)
	print("overwhelmed: base %.3f, null-source %.3f, player-source %.3f" % [d_base, d_null, d_ply])
	H.ok(d_base > 0.0, "real Enforcer takes base damage (%.2f)" % d_base)
	if d_base > 0.0:
		H.near(d_null / d_base, 1.25, 0.01, "Overwhelmed source==null: exactly x1.25 on EnemyBase (not x1.5625)")
		H.near(d_ply / d_base, 1.25, 0.01, "Overwhelmed player source: exactly x1.25 on EnemyBase")

	# ---------------------------------------------------------------- double shield split (dummy: plasma x1.5 on shield)
	var sd: Node = H.spawn_dummy(w, Vector3(8, 0, -8), 100.0, 10.0)
	await H.await_physics(self, 1)
	ctx.deal_damage(sd, 4.0, &"plasma", (sd as Node3D).global_position, false, {"no_procs": true, "shield_mult": 2.0})
	# raw shield units 10/1.5 = 6.667 -> 3.333 base breaks it at x2; 0.667 base left for hull.
	H.near(float(sd.get("shield")), 0.0, 0.01, "plasma x2 shield_mult: 4 dmg breaks a 10 shield")
	H.near(100.0 - float(sd.get("hp")), 0.6667, 0.02, "plasma x2 shield_mult: only the 0.667 remainder hits hull (no bonus leak)")
	var sd2: Node = H.spawn_dummy(w, Vector3(10, 0, -8), 100.0, 30.0)
	await H.await_physics(self, 1)
	ctx.deal_damage(sd2, 4.0, &"plasma", (sd2 as Node3D).global_position, false, {"no_procs": true, "shield_mult": 2.0})
	H.near(30.0 - float(sd2.get("shield")), 12.0, 0.02, "plasma x2 into a deep shield: 4 x 2 x 1.5 = 12 shield")
	H.near(float(sd2.get("hp")), 100.0, 0.01, "deep shield: hull untouched")

	# ---------------------------------------------------------------- overwhelmed + slow merge
	var md: Node = H.spawn_dummy(w, Vector3(-8, 0, -8), 1000.0)
	await H.await_physics(self, 1)
	var t0 := Time.get_ticks_msec()
	ctx.apply_status(md, &"overwhelmed", {"mult": 1.25, "slow": 0.3, "sec": 6.0})
	ctx.apply_status(md, &"overwhelmed", {"mult": 1.2, "slow": 0.0, "sec": 2.0})
	H.near(float(md.get_meta(&"pve_overwhelmed_mult", 0.0)), 1.25, 0.001, "overwhelmed merge keeps the higher mult")
	H.near(float(int(md.get_meta(&"pve_overwhelmed_until", 0)) - t0) / 1000.0, 6.0, 0.15, "overwhelmed merge keeps the later expiry")
	H.near(float(md.get_meta(&"pve_slow_mult", 1.0)), 0.7, 0.001, "0% slow never overwrites the active 30% slow")
	ctx.apply_status(md, &"slow", {"mult": 0.9, "sec": 20.0})
	H.near(float(md.get_meta(&"pve_slow_mult", 1.0)), 0.7, 0.001, "_apply_slow keeps the stronger (lower) mult")
	H.near(float(int(md.get_meta(&"pve_slow_until", 0)) - t0) / 1000.0, 20.0, 0.15, "_apply_slow keeps the later expiry")

	# ---------------------------------------------------------------- rivet + keychain on kill
	var player: Node = w.player
	var bb0 := int(player.get("boiler_bucks"))
	ctx._on_kill(md, false, {"bb_per_kill": 3.0})
	H.eq(int(player.get("boiler_bucks")) - bb0, 3, "Lucky Gold Rivet: +3 BB flat per kill to the killer")
	var reviver := H.FakePlayer.new()
	reviver.name = "2"
	reviver.peer_id = 2
	reviver.hp = 50.0
	reviver.reviving = true
	reviver.add_to_group(&"player")
	w.root.add_child(reviver)
	player.set("hp", 50.0)
	player.set("reviving", false)
	ctx._on_kill(md, false, {"revive_kill_heal": 15.0})
	H.near(float(reviver.hp), 65.0, 0.01, "Hail Purdue Keychain: the REVIVER is healed 15")
	H.near(float(player.get("hp")), 50.0, 0.01, "Keychain: the non-reviving killer is not healed")

	# ---------------------------------------------------------------- emit_damage_dealt alias + bounded log
	_events = 0
	ctx.emit_damage_dealt(md, 5.0, false, Vector3.ZERO)
	H.eq(_events, 1, "ctx.emit_damage_dealt fires damage_dealt exactly once")
	var ld: Node = H.spawn_dummy(w, Vector3(-10, 0, -8), 1.0e9)
	await H.await_physics(self, 1)
	for _i in 400:
		ctx.deal_damage(ld, 1.0, &"kinetic", Vector3.ZERO, false, {"no_procs": true, "no_event": true})
	H.ok((ctx.get("log") as Array).size() <= 256, "ctx.log bounded (%d <= 256)" % (ctx.get("log") as Array).size())

	# ---------------------------------------------------------------- taunt meta cleared when the taunter is freed
	# (LAN probe: freed Pete-Bot left in pve_taunt_target -> EnemyBase 'is' on a freed instance every tick)
	var te := H.spawn_dummy(w, Vector3(10, 0, -8), 1000.0)
	var taunter := Node3D.new()
	taunter.name = "FakeTaunter"
	w.root.add_child(taunter)
	await H.await_physics(self, 1)
	ctx.apply_status(te, &"taunt", {"node": taunter, "sec": 3.0})
	H.ok(te.get_meta(&"pve_taunt_target", null) == taunter, "taunt: meta points at the taunter")
	taunter.queue_free()
	await H.await_physics(self, 2)
	H.ok(not te.has_meta(&"pve_taunt_target"), "taunt: meta cleared when the taunter left the tree (no freed ref)")
	var keep := Node3D.new()
	w.root.add_child(keep)
	var other := Node3D.new()
	w.root.add_child(other)
	await H.await_physics(self, 1)
	ctx.apply_status(te, &"taunt", {"node": keep, "sec": 3.0})
	ctx.apply_status(te, &"taunt", {"node": other, "sec": 3.0})
	keep.queue_free()
	await H.await_physics(self, 2)
	H.ok(te.get_meta(&"pve_taunt_target", null) == other, "taunt: a newer taunter is kept when an older one is freed")

	H.done(self)
