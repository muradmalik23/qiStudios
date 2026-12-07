extends SceneTree
## Headless test: PHANTOM OF ELLIOTT (boss 4, registry id phantom_elliott).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_phantom_elliott.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")
const PHANTOM = preload("res://entities/bosses/PhantomOfElliott.gd")

var _fails: int = 0
var _kills: Array = []
var _defeats: Array = []


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var life_state: int = 0
	var damage_taken: float = 0.0
	var last_type: StringName = &""
	var knock: Vector3 = Vector3.ZERO

	func _ready() -> void:
		add_to_group(&"player")
		add_to_group(&"player_alive")
		collision_layer = 2
		var cs := CollisionShape3D.new()
		var cap := CapsuleShape3D.new()
		cap.radius = 0.4
		cap.height = 1.8
		cs.shape = cap
		cs.position.y = 0.9
		add_child(cs)

	func is_alive() -> bool:
		return true

	func apply_damage(amount: float, arg2: Variant = &"kinetic", _arg3: Variant = null, _arg4: Variant = Vector3.ZERO, _arg5: Variant = false) -> float:
		damage_taken += amount
		if arg2 is StringName or arg2 is String:
			last_type = StringName(arg2)
		return amount

	func apply_knockback(impulse: Vector3) -> void:
		knock += impulse


class ShotNode extends Node3D:
	var shooter: Node = null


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


func _pool(b: Node) -> float:
	return float(b.get("hp")) + float(b.get("shield"))


func _place(p: Node3D, pos: Vector3) -> void:
	p.global_position = Vector3(pos.x, pos.y, pos.z)
	p.velocity = Vector3.ZERO


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var enemies := Node3D.new()
	enemies.name = "Enemies"
	world.add_child(enemies)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var fcs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	fcs.shape = box
	fcs.position.y = -0.5
	floor_body.add_child(fcs)
	world.add_child(floor_body)
	var pa := FakePlayer.new()
	pa.name = "7"
	pa.peer_id = 7
	world.add_child(pa)
	pa.global_position = Vector3(-58, 0, 30)
	var pb := FakePlayer.new()
	pb.name = "8"
	pb.peer_id = 8
	world.add_child(pb)
	pb.global_position = Vector3(-50, 0, 30)
	MOUNT.mount(world)
	await _frames(2)

	var svc: Node = world.get_node_or_null("EnemyService")
	_check(svc != null, "EnemyService mounted")
	if svc == null:
		_finish()
		return
	if svc.has_method(&"apply_player_scaling"):
		svc.call(&"apply_player_scaling", 1)

	var bus: Node = root.get_node_or_null("EventBus")
	if bus != null and bus.has_signal(&"enemy_killed"):
		bus.connect(&"enemy_killed", func(t: StringName, k: int, p: Vector3, bty: int, w: bool) -> void: _kills.append([t, k, p, bty, w]))
	if bus != null and bus.has_signal(&"boss_defeated"):
		bus.connect(&"boss_defeated", func(id: Variant) -> void: _defeats.append(id))

	var b: Node = svc.call(&"spawn_boss", &"phantom_elliott")
	_check(b != null and is_instance_valid(b), "spawn_boss(phantom_elliott) returns a node")
	if b == null:
		_finish()
		return
	_check(b.get_script() == PHANTOM, "spawned boss runs PhantomOfElliott.gd")
	b.set(&"combat_ai_enabled", false)
	await _frames(3)

	# --- stats / structure (GDD §4 boss 4)
	_check(StringName(b.get("enemy_type")) == &"phantom_elliott", "enemy_type = phantom_elliott")
	_check(is_equal_approx(float(b.get("max_hp")), 5000.0), "max_hp 5000 (%.0f)" % float(b.get("max_hp")))
	_check(is_equal_approx(float(b.get("max_shield")), 1500.0), "max_shield 1500 (%.0f)" % float(b.get("max_shield")))
	_check(int(b.get("bounty_credits")) == 1500, "bounty 1500")
	var th: Array = b.get("phase_thresholds")
	_check(th.size() == 2 and is_equal_approx(float(th[0]), 0.66) and is_equal_approx(float(th[1]), 0.33), "phase_thresholds [0.66, 0.33]")
	_check(b.get_node_or_null("NetSync") is MultiplayerSynchronizer, "NetSync present")
	var ac: Vector3 = b.get("arena_center")
	var arena: Dictionary = svc.call(&"get_arena", &"phantom_elliott")
	var want_c: Vector3 = arena.get("center", Vector3(-58.0, 0.0, -19.0))
	_check(Vector2(ac.x - want_c.x, ac.z - want_c.z).length() < 0.5 and is_equal_approx(float(b.get("arena_radius")), 32.0), "arena = EnemyService.get_arena (Elliott POI or fallback -58,-19) r32 (%s vs %s r%.1f)" % [str(ac), str(want_c), float(b.get("arena_radius"))])
	var tiles: Array = b.get("_ph_tiles")
	_check(tiles.size() == 64, "Simon grid has 64 tiles (%d)" % tiles.size())
	var forks_ok: bool = true
	for i in 4:
		var f: Node3D = b.call(&"get_fork", i)
		if f == null or not (f is StaticBody3D) or not f.has_method(&"apply_damage"):
			forks_ok = false
	_check(forks_ok, "4 tuning forks are damageable hitbox bodies")
	_check(int(b.get("net_phase")) == 1, "starts in phase 1")
	var plog: Array = b.get("phase_log")
	_check(plog == [1], "phase_log == [1] at spawn (%s)" % str(plog))

	# --- weakpoint (porcelain mask socket)
	var sock: Node3D = b.find_child("Socket_Weakpoint", true, false) as Node3D
	_check(sock != null, "Socket_Weakpoint exists")
	if sock != null:
		var p0: float = _pool(b)
		b.call(&"apply_damage", 100.0, sock.global_position, pa, &"kinetic", true)
		var dwp: float = p0 - _pool(b)
		var p1: float = _pool(b)
		b.call(&"apply_damage", 100.0, b.global_position + Vector3.UP, pa, &"kinetic", false)
		var dn: float = p1 - _pool(b)
		_check(absf(dwp - 250.0) < 1.0 and absf(dn - 100.0) < 1.0, "mask weakpoint x2.5 (wp %.1f, body %.1f)" % [dwp, dn])

	# --- forks are inert in P1
	var fk0: Node3D = b.call(&"get_fork", 0)
	if fk0 != null:
		fk0.call(&"apply_damage", 500.0, fk0.global_position, pa, &"kinetic", false)
	_check(int(b.call(&"fork_mask")) == 0, "forks inert in phase 1")

	# --- Simon Says
	var pat_a: Array = PHANTOM.simon_pattern(1234)
	var pat_b: Array = PHANTOM.simon_pattern(1234)
	_check(pat_a == pat_b and pat_a.size() == 4, "simon_pattern deterministic, 4 beats")
	var safe: PackedInt32Array = PHANTOM.simon_safe_tiles(1234)
	var uniq: Dictionary = {}
	for t: int in safe:
		uniq[t] = true
	_check(safe.size() == 16 and uniq.size() == 16, "16 unique lit tiles (%d/%d)" % [safe.size(), uniq.size()])
	var bpos: Vector3 = b.global_position
	var wrong_idx: int = -1
	var safe_idx: int = -1
	var best_w: float = -1.0
	var best_s: float = -1.0
	for i in 64:
		var c: Vector3 = b.call(&"tile_center", i)
		var d: float = Vector2(c.x - bpos.x, c.z - bpos.z).length()
		if d < 8.0 or d > 28.0:
			continue
		if safe.has(i):
			if d > best_s:
				best_s = d
				safe_idx = i
		elif d > best_w:
			best_w = d
			wrong_idx = i
	_check(wrong_idx >= 0 and safe_idx >= 0, "found a wrong and a safe tile (%d/%d)" % [wrong_idx, safe_idx])
	if wrong_idx >= 0 and safe_idx >= 0:
		var cw: Vector3 = b.call(&"tile_center", wrong_idx)
		var cs: Vector3 = b.call(&"tile_center", safe_idx)
		_check(int(b.call(&"tile_index_at", cw)) == wrong_idx, "tile_index_at(tile_center(i)) == i")
		_place(pa, Vector3(cw.x, 0.0, cw.z))
		_place(pb, Vector3(cs.x, 0.0, cs.z))
		pa.damage_taken = 0.0
		pb.damage_taken = 0.0
		b.call(&"start_simon", 1234)
		_check(int(b.call(&"simon_mode")) == 1 and int(b.call(&"simon_seed")) == 1234 and int(b.call(&"simon_step")) == 1, "simon show synced in net_aux (seed/step/mode)")
		_check(pa.damage_taken == 0.0, "no tile damage during the show")
		var saw_memory: bool = false
		for i in 900:
			await physics_frame
			_place(pa, Vector3(cw.x, 0.0, cw.z))
			_place(pb, Vector3(cs.x, 0.0, cs.z))
			var m: int = int(b.call(&"simon_mode"))
			if m == 2:
				saw_memory = true
			if m == 3:
				break
		_check(saw_memory, "simon passes through memory phase")
		_check(int(b.call(&"simon_mode")) == 3, "simon reaches verdict")
		await _frames(2)
		_check(is_equal_approx(pa.damage_taken, 40.0) and pa.last_type == &"sonic", "wrong tile takes 40 sonic (%.1f %s)" % [pa.damage_taken, str(pa.last_type)])
		_check(pb.damage_taken == 0.0, "safe tile takes nothing (%.1f)" % pb.damage_taken)
		for i in 300:
			await physics_frame
			if int(b.call(&"simon_mode")) == 0:
				break
		_check(int(b.call(&"simon_mode")) == 0, "simon returns to idle")

	# park players away from the stage
	_place(pa, Vector3(-58, 0, 30))
	_place(pb, Vector3(-50, 0, 30))

	# --- P1 -> P2 via real damage
	var amt: float = float(b.get("shield")) + float(b.get("hp")) - 0.64 * float(b.get("max_hp"))
	b.call(&"apply_damage", amt, b.global_position + Vector3.UP, pa, &"kinetic", false)
	await _frames(2)
	_check(int(b.get("net_phase")) == 2, "damage below 66%% -> phase 2 (hp %.0f)" % float(b.get("hp")))
	plog = b.get("phase_log")
	_check(plog == [1, 2], "phase_log [1,2] (%s)" % str(plog))
	_check(bool(b.call(&"resonance_shield_up")), "resonance shield up in P2")
	var hp_before: float = float(b.get("hp"))
	var dealt: float = float(b.call(&"apply_damage", 300.0, b.global_position + Vector3.UP, pa, &"kinetic", false))
	_check(dealt == 0.0 and float(b.get("hp")) == hp_before, "resonance shield blocks damage while tuned")

	# --- fork detune window: 3 forks, wait > 8 s, 4th -> stays closed
	for i in 3:
		var f: Node3D = b.call(&"get_fork", i)
		f.call(&"apply_damage", 200.0, f.global_position, pa, &"kinetic", false)
	_check(int(b.call(&"fork_mask")) == 7, "3 forks struck -> mask 0b0111 (%d)" % int(b.call(&"fork_mask")))
	b.set(&"_boss_time", float(b.get("_boss_time")) + 9.0)
	await _frames(3)
	var f3: Node3D = b.call(&"get_fork", 3)
	f3.call(&"apply_damage", 200.0, f3.global_position, pa, &"kinetic", false)
	_check(not bool(b.call(&"is_detuned")), "4th fork after 9 s -> NOT detuned (stale forks expired)")
	_check(int(b.call(&"fork_mask")) == 8, "stale forks cleared, only fork 3 lit (%d)" % int(b.call(&"fork_mask")))
	_check(bool(b.call(&"resonance_shield_up")), "shield stays closed")
	for i in 3:
		var f: Node3D = b.call(&"get_fork", i)
		f.call(&"apply_damage", 200.0, f.global_position, pa, &"kinetic", false)
	_check(bool(b.call(&"is_detuned")), "all 4 forks within 8 s -> detuned")
	_check(not bool(b.call(&"resonance_shield_up")), "resonance shield open while detuned")
	hp_before = float(b.get("hp"))
	dealt = float(b.call(&"apply_damage", 100.0, b.global_position + Vector3.UP, pa, &"kinetic", false))
	_check(dealt > 0.0 and float(b.get("hp")) < hp_before, "boss damageable while detuned (%.1f)" % dealt)
	b.set(&"_boss_time", float(b.get("_boss_time")) + 10.5)
	await _frames(3)
	_check(not bool(b.call(&"is_detuned")) and int(b.call(&"fork_mask")) == 0, "detune window closes after 10 s, forks reset")
	_check(bool(b.call(&"resonance_shield_up")), "resonance shield back up")

	# --- P2 -> P3: detune again, then burn below 33%
	for i in 4:
		var f: Node3D = b.call(&"get_fork", i)
		f.call(&"apply_damage", 200.0, f.global_position, pa, &"kinetic", false)
	_check(bool(b.call(&"is_detuned")), "re-detuned")
	amt = float(b.get("shield")) + float(b.get("hp")) - 0.30 * float(b.get("max_hp"))
	b.call(&"apply_damage", amt, b.global_position + Vector3.UP, pa, &"kinetic", false)
	await _frames(2)
	_check(int(b.get("net_phase")) == 3, "damage below 33%% -> phase 3 (hp %.0f)" % float(b.get("hp")))
	plog = b.get("phase_log")
	_check(plog == [1, 2, 3], "phase_log [1,2,3] (%s)" % str(plog))
	_check(not bool(b.call(&"resonance_shield_up")), "no resonance shield in the Encore")
	_check(int(b.get("adds_waves")) == 1, "Encore spawns adds immediately (waves %d)" % int(b.get("adds_waves")))
	_check(int(b.get("last_adds_count")) >= 1, "spawn_adds(ta_bot) produced adds (%d)" % int(b.get("last_adds_count")))
	var cds: Dictionary = b.get("_cooldowns")
	var cd: float = float(cds.get(&"encore_adds", 0.0))
	_check(cd > 29.0 and cd <= 30.0, "next adds wave in 30 s (%.2f)" % cd)
	await _frames(30)
	_check(int(b.get("adds_waves")) == 1, "no extra adds before 30 s")
	b.call(&"start_cooldown", &"encore_adds", 0.05)
	await _frames(12)
	_check(int(b.get("adds_waves")) == 2, "adds every 30 s (2nd wave when cooldown elapses)")
	cds = b.get("_cooldowns")
	_check(float(cds.get(&"encore_adds", 0.0)) > 29.0, "cadence re-armed at 30 s")
	# clear adds so they don't hit our fake players
	for e: Node in svc.call(&"get_alive_enemies"):
		if e != b and is_instance_valid(e) and e.has_method(&"apply_damage"):
			e.call(&"apply_damage", 99999.0, e.global_position, pa, &"kinetic", false)
	await _frames(4)

	# --- sonic wave: A unguarded (hit), B guarded by sonic damage (blocked)
	var bp: Vector3 = b.global_position
	_place(pa, Vector3(bp.x + 6.0, bp.y, bp.z))
	_place(pb, Vector3(bp.x - 6.0, bp.y, bp.z))
	pa.damage_taken = 0.0
	pb.damage_taken = 0.0
	b.call(&"apply_damage", 10.0, &"sonic", pb, bp + Vector3.UP)
	_check(bool(b.call(&"is_sonic_guarded", pb)) and not bool(b.call(&"is_sonic_guarded", pa)), "sonic damage arms the guard for its source only")
	# projectile-style sources resolve to their shooter; unknown sources fall back to the nearest player within 3 m
	var proj := ShotNode.new()
	proj.shooter = pa
	world.add_child(proj)
	_check(b.call(&"_resolve_guard_player", proj, bp + Vector3(0, 50, 0)) == pa, "guard resolves projectile.shooter -> player")
	var orphan := Node3D.new()
	world.add_child(orphan)
	_check(b.call(&"_resolve_guard_player", orphan, pb.global_position + Vector3(0, 1, 0)) == pb, "unknown source -> nearest player within 3 m")
	_check(b.call(&"_resolve_guard_player", orphan, bp + Vector3(0, 50, 0)) == null, "unknown source far from players -> no guard")
	proj.queue_free()
	orphan.queue_free()
	b.call(&"start_sonic_wave")
	await _frames(30)
	_check(pa.damage_taken == 0.0, "wave telegraphs before it hits")
	for i in 480:
		await physics_frame
		_place(pa, Vector3(bp.x + 6.0, bp.y, bp.z))
		_place(pb, Vector3(bp.x - 6.0, bp.y, bp.z))
		if not bool(b.call(&"is_wave_active")) and pa.damage_taken > 0.0:
			break
	_check(is_equal_approx(pa.damage_taken, 45.0) and pa.last_type == &"sonic", "expanding ring hits unguarded player for 45 sonic (%.1f)" % pa.damage_taken)
	_check(pb.damage_taken == 0.0 and int(b.get("wave_blocks")) == 1, "sonic-guarded player blocks the wave (%.1f, blocks %d)" % [pb.damage_taken, int(b.get("wave_blocks"))])

	# --- death
	_kills.clear()
	_defeats.clear()
	b.call(&"apply_damage", 999999.0, b.global_position + Vector3.UP, pa, &"kinetic", false)
	await _frames(12)
	var mine: Array = _kills.filter(func(k: Array) -> bool: return StringName(k[0]) == &"phantom_elliott")
	_check(mine.size() == 1, "enemy_killed(phantom_elliott) exactly once (%d)" % mine.size())
	if mine.size() == 1:
		_check(int(mine[0][3]) == 1500, "kill bounty 1500 (%d)" % int(mine[0][3]))
	_check(_defeats.size() == 1, "boss_defeated exactly once (%d)" % _defeats.size())
	if is_instance_valid(b):
		b.call(&"apply_damage", 1000.0, b.global_position, pa, &"kinetic", false)
	await _frames(12)
	mine = _kills.filter(func(k: Array) -> bool: return StringName(k[0]) == &"phantom_elliott")
	_check(mine.size() == 1 and _defeats.size() == 1, "no duplicate death signals")
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
