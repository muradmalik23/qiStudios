extends SceneTree
## Weapons worker F — gadget #16 Orange-Barrel Detour Wall (behavior deploy_wall + world/DetourWall.gd).
## GDD: 5 barrels across 6 m, 1,200 HP, 40 s, carry 2, robots touching it get DETOUR (1.5 s stun);
## Lane Closure 9 m / 7 barrels; Indefinitely Delayed 80 s / 3 s. Collision: blocks robots + robot shots,
## not players / player shots. Snaps to the ground (non-flat terrain).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w16_detour.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const PL := preload("res://core/PhysicsLayers.gd")
const BEH_PATH := "res://entities/weapons/behaviors/deploy_wall.gd"
const WID := &"detour_wall"


func _initialize() -> void:
	_run.call_deferred()


func _step(n: Node, sec: float, dt: float = 0.05) -> void:
	var t: float = 0.0
	while t < sec - 1e-6 and is_instance_valid(n) and not bool(n.get("dead")):
		n.call(&"sim_step", dt)
		t += dt


func _last_wall(fx: Dictionary, w: Dictionary) -> Node:
	return w["root"].get_node_or_null("DetourWall_%d" % int(fx.get("uid", 0)))


func _ray(w: Dictionary, from: Vector3, to: Vector3, mask: int) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = (w["root"] as Node3D).get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	q.exclude = [(w["player"] as CollisionObject3D).get_rid()]
	return space.intersect_ray(q)


func _run() -> void:
	var B: Script = load(BEH_PATH)
	var w: Dictionary = H.build(self, {"rig": false})
	await H.await_physics(self, 3)
	B.call(&"reset_state")

	# ---------------------------------------------------------------- deploy, shape, numbers
	var stats: Dictionary = H.stats_for(WID, 0)
	H.eq(int(stats.get("mag", 0)), 2, "carry 2 (mag)")
	var entry: Dictionary = H.fresh_entry(WID, stats, 0)
	var r: Dictionary = H.server_fire_behavior(w, WID, Vector3(0, 0, -1), {}, {"entry": entry, "stats": stats})
	var fx: Dictionary = r["fx"]
	H.ok(bool(fx.get("ok", false)), "deploy ok")
	H.eq(int(fx.get("ammo", 0)), 1, "deploy spends 1 carry")
	H.near(float(entry.get("mag", 0)), 1.0, 0.001, "1 wall left")
	var wall: Node3D = _last_wall(fx, w)
	H.ok(wall != null, "wall node in the world")
	if wall == null:
		H.done(self)
		return
	wall.set("manual_sim", true)
	H.eq(int(wall.call(&"get_barrel_count")), 5, "5 barrels")
	var bp: Array = wall.call(&"get_barrel_positions")
	var minx: float = INF
	var maxx: float = -INF
	for p in bp:
		minx = minf(minx, (p as Vector3).x)
		maxx = maxf(maxx, (p as Vector3).x)
	H.near(maxx - minx, 6.0 * 4.0 / 5.0, 0.05, "barrels spread across 6 m (centres 4.8 m apart end-to-end)")
	H.near(wall.global_position.z, -3.0, 0.05, "placed 3 m in front of the player")
	H.near(wall.global_position.y, 0.0, 0.02, "snapped to the ground")
	H.near(float(wall.get("max_hp")), 1200.0, 0.001, "1,200 HP")
	H.near(float(wall.get("life_sec")), 40.0, 0.001, "40 s life")
	H.near(float(wall.get("detour_stun")), 1.5, 0.001, "DETOUR 1.5 s")
	H.eq(int((wall as CollisionObject3D).collision_layer), PL.PLAYER_BODY, "collision layer PLAYER_BODY (0x02)")
	H.ok(wall.is_in_group(&"detour_wall"), "group detour_wall")
	H.ok(wall.get_node_or_null("Sign") != null or wall.find_child("Sign", true, false) != null, "ROAD WORK AHEAD sign present")
	H.ok(wall.find_child("NavObstacle", true, false) != null, "NavigationObstacle3D present")
	await H.await_physics(self, 3)

	# ---------------------------------------------------------------- collision semantics
	var h1: Dictionary = _ray(w, Vector3(0, 1, -0.5), Vector3(0, 1, -8), PL.MASK_PROJ_ENEMY)
	H.ok(not h1.is_empty() and h1.get("collider") == wall, "robot projectile mask is blocked by the wall")
	var h2: Dictionary = _ray(w, Vector3(0, 1, -0.5), Vector3(0, 1, -8), PL.MASK_PROJ_PLAYER)
	H.ok(h2.is_empty() or h2.get("collider") != wall, "player shots pass through the wall")
	var h3: Dictionary = _ray(w, Vector3(0, 1, -0.5), Vector3(0, 1, -8), PL.MASK_LOS_OCCLUSION)
	H.ok(not h3.is_empty() and h3.get("collider") == wall, "wall occludes robot line-of-sight")
	var bot: CharacterBody3D = H.spawn_dummy(w, Vector3(0, 0.05, -7), 10000.0)
	await H.await_physics(self, 3)
	var col: KinematicCollision3D = bot.move_and_collide(Vector3(0, 0, 6), true)
	H.ok(col != null and col.get_collider() == wall, "robot body is blocked by the wall")
	var player: CharacterBody3D = w["player"]
	var pcol: KinematicCollision3D = player.move_and_collide(Vector3(0, 0, -6), true)
	H.ok(pcol == null or pcol.get_collider() != wall, "player walks through own wall")

	# ---------------------------------------------------------------- DETOUR on touch + recharge
	bot.global_position = Vector3(0, 0.05, -3.9)   # touching the robot-side face
	await H.await_physics(self, 4)
	_step(wall, 0.25)
	H.eq(int(wall.get("detours_applied")), 1, "touching robot gets DETOUR (Area3D overlap)")
	var dl: float = (float(bot.get_meta(&"pve_detour_until", 0)) - Time.get_ticks_msec()) / 1000.0
	var st: Variant = (bot.get("statuses") as Dictionary).get(&"detour", null)
	print("INFO: detour meta left=%.2f statuses=%s stagger=%s" % [dl, str(st), str(bot.get("stagger_timer"))])
	H.ok(bot.has_meta(&"pve_detour_until") or st != null, "detour status reached the robot")
	_step(wall, 2.0)
	H.eq(int(wall.get("detours_applied")), 1, "no re-DETOUR within the 4 s per-robot recharge")
	_step(wall, 2.2)
	H.eq(int(wall.get("detours_applied")), 2, "re-DETOUR after the 4 s recharge")
	bot.global_position = Vector3(0, 0.05, -12)
	await H.await_physics(self, 2)

	# ---------------------------------------------------------------- HP: robots only
	H.near(float(wall.call(&"apply_damage", 500.0, Vector3.ZERO, player, &"kinetic", false)), 0.0, 0.001, "player damage ignored")
	wall.call(&"apply_damage", 1199.0, Vector3.ZERO, bot, &"kinetic", false)
	H.ok(not bool(wall.get("dead")), "alive at 1 HP")
	var reasons: Array = []
	wall.connect(&"destroyed", func(rr: StringName) -> void: reasons.append(rr))
	wall.call(&"apply_damage", 10.0, Vector3.ZERO, bot, &"kinetic", false)
	H.ok(bool(wall.get("dead")), "destroyed at 1,200 damage")
	H.eq(reasons, [&"destroyed"], "destroyed signal reason")
	await H.await_frames(self, 2)

	# ---------------------------------------------------------------- lifetime 40 s, carry, cap
	var r2: Dictionary = H.server_fire_behavior(w, WID, Vector3(0, 0, -1), {}, {"entry": entry, "stats": stats})
	var w2: Node = _last_wall(r2["fx"], w)
	H.ok(w2 != null, "second wall deployed")
	H.near(float(entry.get("mag", 0)), 0.0, 0.001, "carry empty after 2 walls")
	var fx3: Dictionary = H.server_fire_behavior(w, WID, Vector3(0, 0, -1), {}, {"entry": entry, "stats": stats})["fx"]
	H.ok(not bool(fx3.get("ok", false)), "3rd wall refused without carry")
	if w2 != null:
		w2.set("manual_sim", true)
		_step(w2, 39.9)
		H.ok(not bool(w2.get("dead")), "alive at 39.9 s")
		_step(w2, 0.2)
		H.ok(bool(w2.get("dead")), "expires at 40 s")
	await H.await_frames(self, 2)
	B.call(&"reset_state")

	# ---------------------------------------------------------------- Senior Lane Closure
	var s3: Dictionary = H.stats_for(WID, 3)
	var r3: Dictionary = H.server_fire_behavior(w, WID, Vector3(0, 0, -1), {}, {"stats": s3, "tier": 3})
	var ws: Node = _last_wall(r3["fx"], w)
	H.ok(ws != null, "senior wall deployed")
	if ws != null:
		ws.set("manual_sim", true)
		H.eq(int(ws.call(&"get_barrel_count")), 7, "Lane Closure: 7 barrels")
		H.near(float(ws.get("width_m")), 9.0, 0.001, "Lane Closure: 9 m wide")
		H.near(float(ws.get("max_hp")), 1200.0, 0.5, "Senior wall HP stays 1200 (gadgets not rarity-scaled)")
		H.eq(int(s3.get("mag", 0)), 2, "Senior carry stays 2")
		ws.call(&"collapse", &"test")
	await H.await_frames(self, 2)
	B.call(&"reset_state")

	# ---------------------------------------------------------------- Grad Indefinitely Delayed
	var s4: Dictionary = H.stats_for(WID, 4)
	var r4: Dictionary = H.server_fire_behavior(w, WID, Vector3(0, 0, -1), {}, {"stats": s4, "tier": 4})
	var wg: Node = _last_wall(r4["fx"], w)
	H.ok(wg != null, "grad wall deployed")
	if wg != null:
		wg.set("manual_sim", true)
		H.near(float(wg.get("life_sec")), 80.0, 0.001, "Indefinitely Delayed: 80 s")
		H.near(float(wg.get("detour_stun")), 3.0, 0.001, "Indefinitely Delayed: DETOUR 3 s")
		wg.call(&"collapse", &"test")
	await H.await_frames(self, 2)
	B.call(&"reset_state")

	# ---------------------------------------------------------------- uneven ground
	var plat := StaticBody3D.new()
	plat.name = "RaisedGround"
	PL.configure_static(plat)
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(4, 1, 20)
	cs.shape = bx
	plat.add_child(cs)
	w["root"].add_child(plat)
	plat.global_position = Vector3(3.5, 0.2, 0)   # top at y = 0.7
	await H.await_physics(self, 3)
	var e5: Dictionary = H.fresh_entry(WID, stats, 0)
	var r5: Dictionary = H.server_fire_behavior(w, WID, Vector3(1, 0, 0), {}, {"entry": e5, "stats": stats})
	var wr: Node3D = _last_wall(r5["fx"], w)
	H.ok(wr != null, "wall deployed toward raised ground")
	if wr != null:
		wr.set("manual_sim", true)
		H.near(wr.global_position.y, 0.7, 0.05, "wall base snapped onto raised terrain (raycast down, layer 1)")
		H.near(wr.global_position.x, 3.0, 0.1, "wall 3 m toward the aim")
		wr.call(&"collapse", &"test")
	B.call(&"reset_state")
	H.done(self)
