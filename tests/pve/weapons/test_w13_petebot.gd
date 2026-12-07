extends SceneTree
## Weapons worker F — gadget #13 Pete-Bot Sidekick Drone (behavior deploy_drone + world/PeteBotDrone.gd).
## Proves GDD numbers: 12 dmg @ 400 rpm (80 DPS), 45 s life, 300 HP, 75 s cooldown, follows 3 m behind-right,
## taunts robots within 10 m for 3 s every 15 s; Hammer Time (450 HP / 60 s), Pete's Posse (2 drones, max 2);
## solo free drone (ensure_solo_drone) lifecycle.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w13_petebot.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const BEH_PATH := "res://entities/weapons/behaviors/deploy_drone.gd"
const DT := 1.0 / 60.0


func _initialize() -> void:
	_run.call_deferred()


func _step(n: Node, sec: float, dt: float = DT) -> void:
	var t: float = 0.0
	while t < sec - 1e-6 and is_instance_valid(n) and not bool(n.get("dead")):
		n.call(&"sim_step", dt)
		t += dt


func _manual(drones: Array) -> void:
	for d in drones:
		if d is Node and is_instance_valid(d):
			d.set("manual_sim", true)


func _run() -> void:
	var B: Script = load(BEH_PATH)
	var w: Dictionary = H.build(self, {"rig": false})
	await H.await_physics(self, 3)
	var player: Node3D = w["player"]
	B.call(&"reset_state")

	# ---------------------------------------------------------------- deploy + cooldown
	var r: Dictionary = H.server_fire_behavior(w, &"pete_bot_drone", Vector3.FORWARD)
	var fx: Dictionary = r["fx"]
	var entry: Dictionary = r["entry"]
	H.ok(bool(fx.get("ok", false)), "deploy ok")
	H.eq(int(fx.get("ammo", -1)), 0, "deploy spends no ammo (cooldown gadget)")
	H.near(float(entry.get("cooldown", 0.0)), 75.0, 0.001, "entry.cooldown = 75 s after deploy")
	H.ok(not bool(B.call(&"can_fire", entry, r["stats"])), "can_fire false during cooldown")
	var drone: Node3D = B.call(&"get_slot_drone", 1)
	H.ok(drone != null, "slot drone exists")
	if drone == null:
		H.done(self)
		return
	_manual([drone])
	H.near(float(drone.get("turret_damage")), 12.0, 0.001, "turret damage 12")
	H.near(float(drone.get("turret_rpm")), 400.0, 0.001, "turret rpm 400")
	H.near(float(drone.get("max_hp")), 300.0, 0.001, "drone HP 300")
	H.near(float(drone.get("life_sec")), 45.0, 0.001, "drone life 45 s")
	var fx2: Dictionary = H.server_fire_behavior(w, &"pete_bot_drone", Vector3.FORWARD, {}, {"entry": entry, "stats": r["stats"]})["fx"]
	H.ok(not bool(fx2.get("ok", false)), "second deploy refused while on cooldown")
	B.call(&"tick_entry", entry, r["stats"], 74.9, false)
	H.ok(not bool(B.call(&"can_fire", entry, r["stats"])), "still on cooldown at 74.9 s")
	B.call(&"tick_entry", entry, r["stats"], 0.2, false)
	H.ok(bool(B.call(&"can_fire", entry, r["stats"])), "cooldown over after 75 s")

	# ---------------------------------------------------------------- follow (no robots yet)
	_step(drone, 3.0)
	var off: Vector3 = drone.global_position - player.global_position
	H.near(Vector2(off.x, off.z).length(), 3.0, 0.35, "follows 3 m from the player (horizontal)")
	H.ok(off.z > 1.5, "follows BEHIND the player (player faces -Z; drone z=%.2f)" % off.z)
	H.ok(off.x > 0.5, "follows to the RIGHT shoulder (x=%.2f)" % off.x)
	H.near(off.y, 2.2, 0.35, "hovers ~2.2 m above the player's feet (terrain-aware)")
	H.eq(int(drone.get("taunt_pulses")), 1, "first taunt pulse fired on deploy")

	# ---------------------------------------------------------------- turret DPS + taunt radius
	var near_d: Node = H.spawn_dummy(w, Vector3(0, 0, -5), 100000.0)
	var far_d: Node = H.spawn_dummy(w, Vector3(0, 0, -16), 100000.0)
	await H.await_physics(self, 3)
	var shots0: int = int(drone.get("shots_fired"))
	_step(drone, 12.05)   # crosses the 15 s taunt pulse (age 3 -> 15.05)
	H.eq(int(drone.get("taunt_pulses")), 2, "second taunt pulse at 15 s")
	H.ok(near_d.has_meta(&"pve_taunt_until"), "robot within 10 m is taunted")
	H.ok(not far_d.has_meta(&"pve_taunt_until"), "robot beyond 10 m (~17 m) is NOT taunted")
	var tl: float = (float(near_d.get_meta(&"pve_taunt_until", 0)) - Time.get_ticks_msec()) / 1000.0
	H.near(tl, 3.0, 0.25, "taunt lasts 3 s")
	H.ok(near_d.get_meta(&"pve_taunt_target", null) == drone, "taunt target is the drone")
	if near_d.has_method(&"count"):
		H.ok(int(near_d.call(&"count", &"apply_taunt")) >= 1, "EnemyBase.apply_taunt(drone, 3) called")
	var shots: int = int(drone.get("shots_fired")) - shots0
	var dealt: float = float(near_d.call(&"total_dealt"))
	print("INFO: 12.05 s -> shots=%d dealt=%.1f DPS=%.2f" % [shots, dealt, dealt / 12.05])
	H.near(float(shots), 12.05 * 400.0 / 60.0, 1.5, "fires at 400 rpm")
	H.near(dealt / 12.05, 80.0, 2.5, "turret DPS ~80 (12 x 400/60)")
	var dc: Array = near_d.call(&"damage_calls")
	if not dc.is_empty():
		var last: Dictionary = dc.back()
		H.near(float(last.get("amount", 0.0)), 12.0, 0.001, "12 damage per shot")
		var src: Variant = last.get("source", null)
		H.ok(src == player, "kill credit / source = owner player")
	H.near(float(far_d.call(&"total_dealt")), 0.0, 0.001, "nearest robot is focused (far dummy untouched)")

	# ---------------------------------------------------------------- lifetime 45 s
	_step(drone, 45.0 - float(drone.get("age")) - 0.1, 0.05)
	H.ok(not bool(drone.get("dead")), "alive at 44.9 s")
	_step(drone, 0.3, 0.05)
	H.ok(bool(drone.get("dead")), "expired at 45 s")
	await H.await_frames(self, 2)
	H.ok(B.call(&"get_slot_drone", 1) == null, "expired drone no longer listed")

	# ---------------------------------------------------------------- 300 HP, no friendly fire
	near_d.queue_free()
	far_d.queue_free()
	await H.await_frames(self, 2)
	entry["cooldown"] = 0.0
	H.server_fire_behavior(w, &"pete_bot_drone", Vector3.FORWARD, {}, {"entry": entry, "stats": r["stats"]})
	var d2: Node3D = B.call(&"get_slot_drone", 1)
	_manual([d2])
	var enemy_src: Node = H.spawn_dummy(w, Vector3(30, 0, 30), 100.0)
	H.near(float(d2.call(&"apply_damage", 50.0, Vector3.ZERO, player, &"kinetic", false)), 0.0, 0.001, "player shots do not hurt the drone")
	d2.call(&"apply_damage", 299.0, Vector3.ZERO, enemy_src, &"kinetic", false)
	H.ok(not bool(d2.get("dead")), "alive at 1 HP left")
	d2.call(&"apply_damage", 5.0, Vector3.ZERO, enemy_src, &"kinetic", false)
	H.ok(bool(d2.get("dead")), "destroyed after 300 damage")
	await H.await_frames(self, 2)

	# ---------------------------------------------------------------- Senior: Hammer Time
	B.call(&"reset_state")
	var rs: Dictionary = H.server_fire_behavior(w, &"pete_bot_drone", Vector3.FORWARD, {}, {"tier": 3})
	var ds: Node3D = B.call(&"get_slot_drone", 1)
	_manual([ds])
	H.ok(ds != null, "senior deploy ok")
	if ds != null:
		# A-data rule: tier mag mult (Senior 1.3) also scales params.hp, on top of the perk's 450.
		var mm: float = float(rs["stats"].get("mag_mult", 1.0))
		print("INFO: senior mag_mult=%.2f -> drone hp %.1f, turret dmg %.2f" % [mm, float(ds.get("max_hp")), float(ds.get("turret_damage"))])
		H.near(float(ds.get("max_hp")), 450.0, 0.5, "Hammer Time: 450 HP (gadgets not rarity-scaled)")
		H.near(float(ds.get("life_sec")), 60.0, 0.001, "Hammer Time: 60 s")
		ds.call(&"expire", &"test")
	await H.await_frames(self, 2)

	# ---------------------------------------------------------------- Grad: Pete's Posse
	B.call(&"reset_state")
	var rg: Dictionary = H.server_fire_behavior(w, &"pete_bot_drone", Vector3.FORWARD, {}, {"tier": 4})
	var gfx: Dictionary = rg["fx"]
	var posse: Array = B.call(&"get_slot_drones", 1)
	_manual(posse)
	H.eq(int(gfx.get("count", 0)), 2, "Pete's Posse: deploy launches 2 drones")
	H.eq(posse.size(), 2, "2 slot drones alive")
	if posse.size() == 2:
		H.ok(float(posse[0].get("side")) * float(posse[1].get("side")) < 0.0, "posse drones take opposite shoulders")
	rg["entry"]["cooldown"] = 0.0
	H.server_fire_behavior(w, &"pete_bot_drone", Vector3.FORWARD, {}, {"entry": rg["entry"], "stats": rg["stats"]})
	await H.await_frames(self, 2)
	var posse2: Array = B.call(&"get_slot_drones", 1)
	_manual(posse2)
	H.eq(posse2.size(), 2, "max 2 active after a second posse deploy (oldest replaced)")
	for d in posse2:
		d.call(&"expire", &"test")
	await H.await_frames(self, 2)

	# ---------------------------------------------------------------- solo free drone
	B.call(&"reset_state")
	var ctx: RefCounted = H.make_ctx(w, &"pete_bot_drone")
	ctx.set("now", 1000.0)
	var s1: Node = B.call(&"ensure_solo_drone", ctx)
	H.ok(s1 != null, "solo: free drone spawned for the only player")
	if s1 != null:
		_manual([s1])
		H.ok(bool(s1.get("is_free")), "solo drone flagged free")
		H.ok(B.call(&"ensure_solo_drone", ctx) == s1, "solo: ensure is idempotent while alive")
		s1.call(&"expire", &"test")
		await H.await_frames(self, 2)
		ctx.set("now", 1010.0)
		H.ok(B.call(&"ensure_solo_drone", ctx) == null, "solo: death noticed, no instant redeploy")
		H.near(float(B.call(&"get_solo_next_time", 1)), 1015.0, 0.001, "solo: next free deploy 5 s after death was noticed")
		ctx.set("now", 1014.9)
		H.ok(B.call(&"ensure_solo_drone", ctx) == null, "solo: still waiting at +4.9 s")
		ctx.set("now", 1015.0)
		var s2: Node = B.call(&"ensure_solo_drone", ctx)
		H.ok(s2 != null and s2 != s1, "solo: redeploys after the cooldown")
		_manual([s2])
		var p2 := Node3D.new()
		p2.name = "OtherPlayer"
		p2.add_to_group(&"player")
		w["root"].add_child(p2)
		H.ok(B.call(&"ensure_solo_drone", ctx) == null, "solo: second player joins -> no free drone")
		H.ok(s2 == null or not is_instance_valid(s2) or bool(s2.get("dead")), "solo: free drone retired when not solo")
	B.call(&"reset_state")
	H.done(self)
