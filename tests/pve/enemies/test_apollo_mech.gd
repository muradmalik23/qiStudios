extends SceneTree
## Headless test for the APOLLO MECH boss (entities/bosses/ApolloMech.gd).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_apollo_mech.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")

var _fails: int = 0
var _kills: Array = []
var _defeated: Array = []
var _pods_destroyed: Array = []
var _crashes: int = 0


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var damage_taken: float = 0.0
	var knock: Vector3 = Vector3.ZERO

	func _ready() -> void:
		add_to_group(&"player")
		add_to_group(&"player_alive")
		collision_layer = 2
		collision_mask = 0
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.4
		cap.height = 1.8
		cs.shape = cap
		cs.position.y = 0.9
		add_child(cs)

	func is_alive() -> bool:
		return true

	func apply_damage(amount: float, _arg2: Variant = &"kinetic", _arg3: Variant = null, _arg4: Variant = Vector3.ZERO, _arg5: Variant = false) -> float:
		damage_taken += amount
		return amount

	func apply_knockback(impulse: Vector3) -> void:
		knock += impulse


class LowGravPlayer extends FakePlayer:
	var statuses: Array = []

	func apply_status(id: StringName, params: Dictionary = {}) -> void:
		statuses.append([id, params])


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _secs(s: float) -> void:
	await _frames(ceili(s * float(Engine.physics_ticks_per_second)))


func _add_player(world: Node3D, cls: Variant, pos: Vector3, pname: String) -> FakePlayer:
	var p: FakePlayer = (cls as GDScript).new() if cls is GDScript else FakePlayer.new()
	p.name = pname
	world.add_child(p)
	p.global_position = pos
	return p


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var enemies := Node3D.new()
	enemies.name = "Enemies"
	world.add_child(enemies)
	MOUNT.mount(world)
	await _frames(1)
	var svc: Node = world.get_node_or_null("EnemyService")
	_check(svc != null, "EnemyService mounted")
	if svc == null:
		_finish()
		return
	var arena: Dictionary = svc.call(&"get_arena", &"apollo_mech")
	var c0: Vector3 = arena.get("center", Vector3.ZERO)
	var gy: float = (svc.call(&"ground_at", c0) as Vector3).y
	print("INFO arena=", arena, " ground_y=", gy)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var fcs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(600, 1, 600)
	fcs.shape = box
	floor_body.add_child(fcs)
	world.add_child(floor_body)
	floor_body.global_position = Vector3(c0.x, gy - 0.5, c0.z)
	await _frames(2)

	var bus: Node = root.get_node_or_null("EventBus")
	if bus != null and bus.has_signal(&"enemy_killed"):
		bus.connect(&"enemy_killed", func(t: StringName, k: int, p: Vector3, b: int, w: bool) -> void: _kills.append([t, k, p, b, w]))
	if bus != null and bus.has_signal(&"boss_defeated"):
		bus.connect(&"boss_defeated", func(id: Variant) -> void: _defeated.append(id))

	var boss: Node = svc.call(&"spawn_boss", &"apollo_mech", Vector3.INF, {"hp_mult": 1.0})
	_check(boss != null and is_instance_valid(boss), "spawn_boss(apollo_mech) returns a node")
	if boss == null:
		_finish()
		return
	boss.set(&"debug_ai_paused", true)
	await _frames(3)
	var B: Vector3 = (boss as Node3D).global_position
	print("INFO boss at ", B)

	# ---- stats / build
	_check(String((boss.get_script() as Script).resource_path) == "res://entities/bosses/ApolloMech.gd", "registry instantiates ApolloMech.gd")
	_check(StringName(boss.call(&"get_registry_id")) == &"apollo_mech", "registry id apollo_mech")
	_check(is_equal_approx(float(boss.get(&"max_hp")), 6000.0) and is_equal_approx(float(boss.get(&"max_shield")), 1200.0), "6000 HP / 1200 shield (got %s / %s)" % [boss.get(&"max_hp"), boss.get(&"max_shield")])
	_check(int(boss.get(&"bounty_credits")) == 1500, "bounty 1500")
	var th: Array = boss.get(&"phase_thresholds")
	_check(th.size() == 2 and is_equal_approx(float(th[0]), 0.66) and is_equal_approx(float(th[1]), 0.33), "phase thresholds [0.66, 0.33]")
	_check(bool(boss.get(&"is_boss")) and int(boss.get(&"net_phase")) == 1, "is_boss, starts in phase 1")
	_check(boss.find_child("LaunchGantry", true, false) != null, "arena: launch gantry built")
	_check(boss.find_child("TMinusCountdown", true, false) is Label3D, "arena: T-MINUS holo countdown built")
	var plinth: Node = boss.find_child("ArmstrongPlinth*", true, false)
	_check(plinth is StaticBody3D and (plinth as StaticBody3D).collision_layer == 1, "arena: plinth collider on layer 1 (stand_in=%s)" % str(boss.get(&"plinth_is_stand_in")))
	var pod_l: Area3D = boss.call(&"get_pod_area", 0)
	var pod_r: Area3D = boss.call(&"get_pod_area", 1)
	var bst_l: Area3D = boss.call(&"get_booster_area", 0)
	_check(pod_l != null and pod_r != null and is_equal_approx(float(pod_l.get_meta(&"weakpoint_multiplier")), 2.0), "rocket pods are 2.0x weakpoints")
	_check(bst_l != null and is_equal_approx(float(bst_l.get_meta(&"weakpoint_multiplier")), 2.5) and bst_l.collision_layer == 0, "boosters are 2.5x weakpoints, inactive in P1")
	var dealt: float = float(boss.call(&"apply_weakpoint_damage", 10.0, pod_l, pod_l.global_position, null, &"kinetic"))
	_check(is_equal_approx(dealt, 20.0) and is_equal_approx(float((boss.get(&"pod_hp") as Array)[0]), 480.0), "pod weakpoint hit deals 2x and tracks per-pod HP (dealt %.1f, pod %.1f)" % [dealt, float((boss.get(&"pod_hp") as Array)[0])])
	# ---- 4-player scaling (x3.5) scales pod HP + booster-crash threshold too, then restore
	boss.call(&"apply_hp_multiplier", 3.5)
	var s_pod_max: float = float(boss.get(&"pod_max_hp"))
	var s_pod0: float = float((boss.get(&"pod_hp") as Array)[0])
	var s_crash: float = float(boss.get(&"booster_crash_dmg"))
	_check(absf(float(boss.get(&"max_hp")) - 21000.0) < 0.5 and absf(s_pod_max - 1750.0) < 0.01 and absf(s_pod0 - 1680.0) < 0.01 and absf(s_crash - 2800.0) < 0.01,
		"hp_mult 3.5 scales core 21000 / pod max %.0f / pod L %.0f / crash threshold %.0f" % [s_pod_max, s_pod0, s_crash])
	boss.call(&"apply_hp_multiplier", 1.0 / 3.5)
	_check(absf(float(boss.get(&"pod_max_hp")) - 500.0) < 0.01 and absf(float(boss.get(&"booster_crash_dmg")) - 800.0) < 0.01, "hp_mult restore -> pod 500 / crash 800")

	# ---- stomp ring: grounded hit for 80, elevated not
	var pg: FakePlayer = _add_player(world, null, B + Vector3(4.0, 0.0, 0.0), "11")
	var pe: FakePlayer = _add_player(world, null, B + Vector3(-4.0, 1.5, 0.0), "12")
	await _frames(1)
	boss.call(&"_start_stomp")
	_check((int(boss.get(&"net_aux")) & 32) != 0 or bool(boss.get(&"_stomp_pending")), "stomp telegraph pending")
	await _secs(2.0)
	_check(int((boss.get(&"debug_counts") as Dictionary)["stomps"]) == 1, "stomp fired once")
	_check(is_equal_approx(pg.damage_taken, 80.0), "stomp ring hits grounded player for exactly 80 (got %.1f)" % pg.damage_taken)
	_check(pe.damage_taken == 0.0, "stomp ring misses a jumping player (got %.1f)" % pe.damage_taken)
	pg.queue_free()
	pe.queue_free()

	# ---- rocket salvos + pod destruction
	boss.connect(&"pod_destroyed", func(i: int) -> void: _pods_destroyed.append(i))
	var pt: FakePlayer = _add_player(world, null, B + Vector3(0.0, 0.0, -20.0), "13")
	await _frames(1)
	var r0: int = int((boss.get(&"debug_counts") as Dictionary)["rockets"])
	boss.call(&"_start_salvo", pt)
	await _secs(1.1)
	var r1: int = int((boss.get(&"debug_counts") as Dictionary)["rockets"])
	_check(r1 - r0 == 6, "salvo with 2 pods fires 6 rockets (got %d)" % (r1 - r0))
	boss.call(&"apply_weakpoint_damage", 300.0, pod_l, pod_l.global_position, null, &"kinetic")
	_check(_pods_destroyed == [0], "pod L destroyed -> pod_destroyed(0) (got %s)" % str(_pods_destroyed))
	_check((int(boss.get(&"net_aux")) & 1) != 0 and pod_l.collision_layer == 0, "pod L aux bit set + weakpoint disabled")
	boss.call(&"_start_salvo", pt)
	await _secs(1.1)
	var r2: int = int((boss.get(&"debug_counts") as Dictionary)["rockets"])
	_check(r2 - r1 == 3, "salvo with 1 pod fires 3 rockets (got %d)" % (r2 - r1))
	boss.call(&"apply_weakpoint_damage", 300.0, pod_r, pod_r.global_position, null, &"kinetic")
	_check(_pods_destroyed == [0, 1] and int(boss.call(&"pods_alive")) == 0, "pod R destroyed -> both pods down")
	boss.call(&"_start_salvo", pt)
	await _secs(1.1)
	_check(int((boss.get(&"debug_counts") as Dictionary)["rockets"]) == r2, "no pods -> no rockets")

	# ---- P2 liftoff / strafe / crash
	boss.connect(&"crash_landed", func() -> void: _crashes += 1)
	boss.call(&"debug_set_phase", 2)
	_check(int(boss.get(&"net_phase")) == 2 and int(boss.get(&"_phase_seen")) == 2, "phase 1 -> 2 transition")
	_check(bst_l.collision_layer != 0, "boosters active in P2")
	await _secs(1.3)
	_check(bool(boss.call(&"is_airborne")), "P2 liftoff: airborne")
	await _secs(2.2)
	var alt: float = (boss as Node3D).global_position.y - gy
	_check(alt > 12.0, "P2 altitude climbs toward 20 m (alt %.1f)" % alt)
	boss.call(&"plan_strafe", pt.global_position)
	await _secs(3.6)
	var dc: Dictionary = boss.get(&"debug_counts")
	_check(int(dc["strafe_runs"]) >= 1 and int(dc["strafe_shots"]) >= 3, "strafing run telegraphed and firing (runs %d, shots %d)" % [int(dc["strafe_runs"]), int(dc["strafe_shots"])])
	boss.call(&"apply_weakpoint_damage", 330.0, bst_l, bst_l.global_position, null, &"kinetic")
	_check(int((boss.get(&"debug_counts") as Dictionary)["crashes"]) == 1 and not bool(boss.call(&"is_airborne")), "800+ booster damage -> crash")
	await _secs(1.3)
	var st: float = float(boss.get(&"stagger_timer"))
	_check(_crashes == 1, "crash_landed emitted (got %d)" % _crashes)
	_check(bool(boss.call(&"is_staggered")) and st > 4.0 and st <= 6.0, "crash-landed staggered ~6 s (timer %.2f)" % st)
	_check((int(boss.get(&"net_aux")) & 8) != 0, "CRASHED aux bit while staggered")
	boss.set(&"stagger_timer", 0.0)
	await _frames(2)
	boss.call(&"_liftoff")
	_check(bool(boss.call(&"is_airborne")), "relaunch works")
	await _frames(20)
	boss.call(&"apply_emp", 1.0, 0.0, null)
	_check(int((boss.get(&"debug_counts") as Dictionary)["crashes"]) == 2, "EMP while airborne -> crash")
	await _secs(1.3)
	_check(_crashes == 2, "second crash_landed (got %d)" % _crashes)
	boss.set(&"stagger_timer", 0.0)
	boss.set(&"emp_stun_timer", 0.0)

	# ---- P3 moonwalk: low gravity + laser + plinth cover
	var lg: FakePlayer = _add_player(world, LowGravPlayer, B + Vector3(10.0, 0.0, 6.0), "14")
	await _frames(1)
	boss.call(&"debug_set_phase", 3)
	_check(int(boss.get(&"net_phase")) == 3 and int(boss.get(&"_phase_seen")) == 3, "phase 2 -> 3 transition")
	_check(is_equal_approx(float(boss.get(&"cadence")), 1.3), "P3 overdrive cadence x1.3")
	var sts: Array = (lg as LowGravPlayer).statuses
	_check(sts.size() >= 1 and sts[0][0] == &"low_gravity" and is_equal_approx(float((sts[0][1] as Dictionary).get("mult", 0.0)), 0.4), "P3 applies low_gravity mult 0.4 to players with apply_status")
	_check(bool(boss.get(&"_low_gravity_unsupported")), "players without apply_status are skipped + flagged")
	await _secs(0.3)
	var center: Vector3 = boss.get(&"arena_center")
	(boss as Node3D).global_position = Vector3(center.x, gy + 0.05, center.z)
	(boss as CharacterBody3D).velocity = Vector3.ZERO
	await _frames(20)
	var X: Vector3 = (boss as Node3D).global_position
	var P: Vector3 = boss.call(&"get_plinth_position")
	var dirp := Vector3(P.x - X.x, 0.0, P.z - X.z).normalized()
	var behind: Vector3 = Vector3(P.x, gy, P.z) + dirp * 3.4
	var dist: float = Vector2(behind.x - X.x, behind.z - X.z).length()
	var dira: Vector3 = dirp.rotated(Vector3.UP, 1.05)
	var exposed: Vector3 = Vector3(X.x, gy, X.z) + dira * dist
	var pb: FakePlayer = _add_player(world, null, behind, "15")
	var pa: FakePlayer = _add_player(world, null, exposed, "16")
	await _frames(1)
	var aim: Vector3 = X + (dirp + dira).normalized() * 10.0
	boss.call(&"_start_laser", aim)
	await _secs(4.6)
	dc = boss.get(&"debug_counts")
	_check(int(dc["laser_sweeps"]) == 1, "laser sweep ran (sweeps %d)" % int(dc["laser_sweeps"]))
	_check(pa.damage_taken >= 60.0, "laser hits exposed player (%.1f)" % pa.damage_taken)
	_check(pb.damage_taken == 0.0 and int(dc["laser_blocked"]) >= 1, "Armstrong plinth blocks the laser (behind dmg %.1f, blocked %d)" % [pb.damage_taken, int(dc["laser_blocked"])])

	# ---- death
	boss.call(&"apply_damage", 99999.0, X + Vector3(0, 3, 0), pa, &"kinetic", false)
	await _frames(2)
	_check(bool(boss.get(&"is_dead")), "boss dies on lethal damage")
	if bus != null:
		_check(_kills.size() == 1, "enemy_killed emitted once (got %d)" % _kills.size())
		if _kills.size() >= 1:
			_check(_kills[0][0] == &"apollo_mech" and int(_kills[0][3]) == 1500, "enemy_killed(apollo_mech, bounty 1500) got %s" % str(_kills[0]))
		_check(_defeated.size() == 1 and StringName(str(_defeated[0])) == &"apollo_mech", "boss_defeated(apollo_mech) once (got %s)" % str(_defeated))
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
