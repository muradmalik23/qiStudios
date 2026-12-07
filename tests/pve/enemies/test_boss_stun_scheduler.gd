extends SceneTree
## Headless test: BossBase scheduler freezes while the boss is stunned (EMP / stagger) and resumes with the
## remaining time; callbacks scheduled DURING the stun (stun recovery) still run; cooldowns freeze too.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_boss_stun_scheduler.gd

const U = preload("res://tests/pve/enemies/eb_test_util.gd")

var _fails: int = 0


class StubBoss extends "res://entities/bosses/BossBase.gd":
	var victim: Node = null
	var recovered: int = 0

	func _init() -> void:
		super._init()
		enemy_type = &"stub_boss"
		max_hp = 5000.0
		max_shield = 0.0
		phase_thresholds = [0.5]

	func _boss_tick(delta: float, _target: Node3D) -> void:
		velocity.x = move_toward(velocity.x, 0.0, 20.0 * delta)
		velocity.z = move_toward(velocity.z, 0.0, 20.0 * delta)

	## Telegraph -> attack: the slam lands TELE sec later via after().
	func start_slam(tele: float) -> void:
		set_ai_state(AIState.TELEGRAPH, tele)
		after(tele, _slam)

	func _slam() -> void:
		if victim != null and is_instance_valid(victim):
			victim.call(&"apply_damage", 30.0, &"kinetic", self, global_position, false)


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	call_deferred("_run")


func _secs(s: float) -> void:
	var n: int = int(ceil(s * float(Engine.physics_ticks_per_second)))
	for i in n:
		await physics_frame


func _run() -> void:
	var world: Node3D = U.make_world(root)
	var player := U.FakePlayer.new()
	player.name = "7"
	world.add_child(player)
	player.global_position = Vector3(0, 0, 12)
	var b := StubBoss.new()
	b.apply_spawn_data({"x": {"arena_center": Vector3(0, 0, 0), "arena_radius": 30.0}})
	world.add_child(b)
	b.global_position = Vector3(0, 0.5, 0)
	b.victim = player
	await _secs(0.1)

	# Baseline: no stun -> slam lands after the telegraph.
	b.start_slam(0.5)
	await _secs(0.7)
	_check(player.damage_taken > 0.0, "baseline: slam lands after telegraph (%.0f)" % player.damage_taken)
	player.damage_taken = 0.0

	# Stun mid-telegraph.
	b.start_slam(1.0)
	b.start_cooldown(&"slam", 1.0)
	await _secs(0.5)                  # 0.5 s of telegraph left
	b.apply_emp(2.0, 0.0, null)
	var stun_left: float = float(b.get(&"emp_stun_timer"))
	_check(b.is_emp_stunned() and b.is_scheduler_frozen(), "EMP stuns boss and freezes scheduler (stun %.2fs)" % stun_left)
	# Recovery-style callback scheduled during the stun must still run while stunned.
	b.after(0.3, func() -> void: b.recovered += 1)
	await _secs(0.6)
	_check(b.recovered == 1, "callback scheduled during stun (recovery) runs while stunned")
	# Wait until just before the stun ends: no damage may land.
	await _secs(maxf(0.0, stun_left - 0.6 - 0.1))
	_check(b.is_emp_stunned(), "still stunned before window end")
	_check(player.damage_taken == 0.0, "no damage lands during stun (%.0f)" % player.damage_taken)
	_check(not b.cooldown_ready(&"slam"), "cooldown frozen during stun")
	# Stun ends; slam has ~0.5 s remaining -> not instantly.
	await _secs(0.25)
	_check(not b.is_emp_stunned(), "stun over")
	_check(player.damage_taken == 0.0, "slam does not fire instantly on recovery (remaining time kept)")
	await _secs(0.6)
	_check(player.damage_taken > 0.0, "slam resumes and lands after recovery (%.0f)" % player.damage_taken)

	# Stagger also freezes.
	player.damage_taken = 0.0
	b.start_slam(0.4)
	b.apply_stagger(1.0, true)
	if b.is_staggered():
		await _secs(0.7)
		_check(player.damage_taken == 0.0, "stagger freezes scheduled slam")
		await _secs(1.0)
		_check(player.damage_taken > 0.0, "slam lands after stagger ends")
	else:
		print("NOTE: stub boss not staggerable; skipped stagger case")
	await _test_real_bosses(world, player)
	_finish()


func _stun(bo: Node, sec: float) -> bool:
	bo.call(&"apply_emp", sec, 0.0, null)
	await physics_frame
	if not bool(bo.call(&"is_scheduler_frozen")):
		bo.call(&"apply_stagger", sec, true)
		await physics_frame
	return bool(bo.call(&"is_scheduler_frozen"))


## HydraPump and UnionMainframe run their own attack timers in _host_mechanics/_um_host_tick: they must
## freeze while the boss is stunned and resume afterwards.
func _test_real_bosses(world: Node3D, player: Node3D) -> void:
	var svc: Node = U.mount(world)
	await _secs(0.05)
	# --- HydraPump: jet telegraph + Fountain Run ring timers
	var hy: Node = svc.call(&"spawn_boss", &"hydra_pump", Vector3.INF, {"hp_mult": 1.0}) if svc != null else null
	_check(hy != null and is_instance_valid(hy), "spawned hydra_pump")
	if hy != null and is_instance_valid(hy):
		hy.set(&"auto_attacks", false)
		await _secs(0.3)
		var head: int = -1
		for i in 6:
			if bool(hy.call(&"start_jet", i, player)):
				head = i
				break
		_check(head >= 0, "hydra: jet telegraph started (head %d)" % head)
		hy.call(&"start_ring")
		await _secs(0.1)
		var frozen: bool = await _stun(hy, 2.0)
		_check(frozen, "hydra: stun freezes its scheduler")
		if head >= 0 and frozen:
			var jt0: float = float(hy.get(&"jet_t")[head])
			var js0: int = int(hy.get(&"jet_state")[head])
			var rs0: int = int(hy.get(&"ring_state"))
			var rt0: float = float(hy.get(&"ring_t"))
			await _secs(1.0)
			_check(absf(float(hy.get(&"jet_t")[head]) - jt0) < 1e-4 and int(hy.get(&"jet_state")[head]) == js0,
				"hydra: jet telegraph timer frozen during stun (%.3f -> %.3f)" % [jt0, float(hy.get(&"jet_t")[head])])
			_check(int(hy.get(&"ring_state")) == rs0 and absf(float(hy.get(&"ring_t")) - rt0) < 1e-4,
				"hydra: ring timer frozen during stun")
			var w: int = 0
			while bool(hy.call(&"is_scheduler_frozen")) and w < 600:
				await physics_frame
				w += 1
			await _secs(0.25)
			var jt1: float = float(hy.get(&"jet_t")[head])
			var js1: int = int(hy.get(&"jet_state")[head])
			_check(js1 != js0 or jt1 < jt0 - 0.05, "hydra: jet resumes after the stun (state %d->%d, t %.2f->%.2f)" % [js0, js1, jt0, jt1])
			_check(int(hy.get(&"ring_state")) != rs0 or float(hy.get(&"ring_t")) != rt0, "hydra: ring resumes after the stun")
		hy.queue_free()
		await _secs(0.1)
	# --- UnionMainframe: Blue Screen nova charge (EMP interrupts it outright, so use stagger here)
	var um: Node = svc.call(&"spawn_boss", &"union_mainframe", Vector3(0, 0.5, -40)) if svc != null else null
	_check(um != null and is_instance_valid(um), "spawned union_mainframe")
	if um != null and is_instance_valid(um):
		um.call(&"debug_set_phase", 3)
		await _secs(0.2)
		um.call(&"debug_start_nova")
		await _secs(0.2)
		var casts0: int = int(um.get(&"nova_casts"))
		um.call(&"apply_stagger", 2.0, true)
		await physics_frame
		var frozen2: bool = bool(um.call(&"is_scheduler_frozen"))
		_check(frozen2, "union: stagger freezes its scheduler")
		if frozen2:
			var nt0: float = float(um.get(&"_nova_t"))
			await _secs(1.0)
			_check(absf(float(um.get(&"_nova_t")) - nt0) < 1e-4 and bool(um.call(&"is_nova_charging")) and int(um.get(&"nova_casts")) == casts0,
				"union: nova charge frozen during stun (%.3f -> %.3f)" % [nt0, float(um.get(&"_nova_t"))])
			var w2: int = 0
			while bool(um.call(&"is_scheduler_frozen")) and w2 < 600:
				await physics_frame
				w2 += 1
			await _secs(0.3)
			_check(float(um.get(&"_nova_t")) > nt0 + 0.1 or int(um.get(&"nova_casts")) > casts0,
				"union: nova charge resumes after the stun (%.3f)" % float(um.get(&"_nova_t")))
		um.queue_free()
		await _secs(0.1)
	await _test_carillon(world, player)


## CarillonOverlord runs its toll cadence / beat clock / pillar eruptions in _host_clock_tick: those
## must hold while stunned (in-flight rings and the bell window keep going).
func _test_carillon(world: Node3D, player: Node3D) -> void:
	var co_script: Script = load("res://entities/bosses/CarillonOverlord.gd")
	var b: Node3D = co_script.new()
	b.set(&"adds_enabled", false)
	b.set(&"toll_interval", 6.0)
	var centre: Vector3 = player.global_position
	b.call(&"apply_spawn_data", {"x": {"arena_center": centre, "arena_radius": 40.0}})
	world.add_child(b)
	b.global_position = centre + Vector3(0, 0, 16)
	await _secs(0.3)
	_check(bool(b.get(&"fight_active")), "carillon: fight active")
	b.set(&"fight_active", true)
	# P1 toll timer + a harmless pending eruption, then stun.
	b.set(&"_co_toll_timer", 4.0)
	var far: Vector3 = centre + Vector3(30, 0, 30)
	(b.get(&"_co_pending") as Array).append({"p": far, "t": 1.5, "r": 0.5, "dmg": 0.0, "launch": 0.0, "pillar": false})
	var tolls0: int = int(b.get(&"toll_count"))
	var frozen: bool = await _stun(b, 2.0)
	_check(frozen, "carillon: stun freezes its scheduler")
	if frozen:
		var tt0: float = float(b.get(&"_co_toll_timer"))
		var pend: Array = b.get(&"_co_pending")
		var pt0: float = float(pend[0]["t"]) if pend.size() > 0 else -1.0
		await _secs(1.0)
		pend = b.get(&"_co_pending")
		var pt1: float = float(pend[0]["t"]) if pend.size() > 0 else -9.0
		_check(absf(float(b.get(&"_co_toll_timer")) - tt0) < 1e-4 and int(b.get(&"toll_count")) == tolls0,
			"carillon: P1 toll timer frozen during stun (%.3f -> %.3f)" % [tt0, float(b.get(&"_co_toll_timer"))])
		_check(pt0 > 0.0 and absf(pt1 - pt0) < 1e-4, "carillon: pending pillar eruption frozen during stun (%.3f -> %.3f)" % [pt0, pt1])
		var w: int = 0
		while bool(b.call(&"is_scheduler_frozen")) and w < 600:
			await physics_frame
			w += 1
		await _secs(0.3)
		pend = b.get(&"_co_pending")
		_check(float(b.get(&"_co_toll_timer")) < tt0 - 0.15, "carillon: toll timer resumes after the stun (%.3f)" % float(b.get(&"_co_toll_timer")))
		_check(pend.size() == 0 or float(pend[0]["t"]) < pt0 - 0.15, "carillon: pending eruption resumes after the stun")
	# P2 beat clock (drives the beat-synced tolls).
	b.call(&"debug_set_phase", 2)
	await _secs(0.3)
	if bool(b.call(&"is_beat_active")):
		var f2: bool = await _stun(b, 1.5)
		_check(f2, "carillon P2: stun freezes its scheduler")
		if f2:
			var bc0: float = float(b.get(&"_co_beat_clock"))
			var tc0: int = int(b.get(&"toll_count"))
			await _secs(0.8)
			_check(absf(float(b.get(&"_co_beat_clock")) - bc0) < 1e-4 and int(b.get(&"toll_count")) == tc0,
				"carillon P2: beat clock frozen during stun (%.3f -> %.3f)" % [bc0, float(b.get(&"_co_beat_clock"))])
			var w3: int = 0
			while bool(b.call(&"is_scheduler_frozen")) and w3 < 600:
				await physics_frame
				w3 += 1
			await _secs(0.3)
			_check(float(b.get(&"_co_beat_clock")) > bc0 + 0.15, "carillon P2: beat clock resumes after the stun")
	else:
		_check(false, "carillon P2: beat clock active")
	b.queue_free()
	await _secs(0.1)


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
