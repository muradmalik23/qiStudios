extends SceneTree
## Headless test: PowerPoint Sniper (registry id `sniper`).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_sniper.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")
const Schemas = preload("res://core/Schemas.gd")

var _fails: int = 0
var _kills: Array = []


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var damage_taken: float = 0.0
	var hits: Array = []
	var effects: Array = []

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

	func apply_damage(amount: float, _arg2: Variant = &"kinetic", _arg3: Variant = null, _arg4: Variant = Vector3.ZERO, _arg5: Variant = false) -> float:
		damage_taken += amount
		hits.append(amount)
		return amount

	func apply_screen_effect(id: StringName, sec: float) -> void:
		effects.append([id, sec])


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


func _f(sec: float) -> int:
	return int(round(sec * float(Engine.physics_ticks_per_second)))


func _pool(e: Node) -> float:
	return float(e.get("hp")) + float(e.get("shield"))


func _laser(e: Node) -> int:
	return int(e.get("net_aux")) & 3


## Wait (max frames) until the laser state equals want. Returns frames waited or -1.
func _wait_state(e: Node, want: int, max_frames: int) -> int:
	for i in max_frames:
		if _laser(e) == want:
			return i
		await physics_frame
	return -1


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
	var player := FakePlayer.new()
	player.name = "7"
	world.add_child(player)
	player.global_position = Vector3(0, 0, 0)
	MOUNT.mount(world)
	await _frames(2)
	var svc: Node = world.get_node_or_null("EnemyService")
	_check(svc != null, "EnemyService mounted")
	if svc == null:
		_finish()
		return
	var bus: Node = root.get_node_or_null("EventBus")
	if bus != null and bus.has_signal(&"enemy_killed"):
		bus.connect(&"enemy_killed", func(t: StringName, k: int, p: Vector3, b: int, w: bool) -> void: _kills.append([t, k, p, b, w]))

	var e: Node = svc.call(&"spawn_enemy", &"sniper", Vector3(0, 0.05, -30), {"force": true})
	_check(e != null and is_instance_valid(e), "spawn_enemy(sniper) returns a node")
	if e == null:
		_finish()
		return
	(e as Node3D).rotation.y = PI
	await _frames(1)
	_check(StringName(e.get("enemy_type")) == &"sniper", "enemy_type = sniper")
	_check(is_equal_approx(float(e.get("max_hp")), 120.0) and is_equal_approx(float(e.get("max_shield")), 40.0), "120 HP / 40 shield")
	_check(int(e.get("bounty_credits")) == 40, "bounty 40")
	_check(String(e.get("enemy_display_name")) == "PowerPoint Sniper", "display name")
	_check(StringName(e.get("taunt_pool")) == &"robot_sniper", "taunt pool robot_sniper")
	_check(e.call(&"get_socket", &"Socket_Lens") != null, "Socket_Lens exists")

	# --- telegraph timing: track -> lock at 1.7 s -> 110 dmg hitscan at 2.0 s
	var w_track: int = await _wait_state(e, 1, _f(4.0))
	_check(w_track >= 0, "laser telegraph starts tracking (aux state 1) after %d frames" % w_track)
	var t0: int = Engine.get_physics_frames()
	var dmg0: float = player.damage_taken
	var w_lock: int = await _wait_state(e, 2, _f(3.3))
	var lock_sec: float = float(Engine.get_physics_frames() - t0) / float(Engine.physics_ticks_per_second)
	_check(w_lock >= 0 and absf(lock_sec - 1.1) < 0.1, "laser locks for the final 0.6 s (locked at %.2f s)" % lock_sec)
	_check(player.damage_taken == dmg0, "no damage during the telegraph")
	var aux_len: float = float((int(e.get("net_aux")) >> 12) & 1023) / 4.0
	_check(aux_len > 25.0 and aux_len < 35.0, "laser length synced in net_aux (%.1f m)" % aux_len)
	var fired_at: float = -1.0
	for i in _f(1.2):
		await physics_frame
		if player.damage_taken > dmg0:
			fired_at = float(Engine.get_physics_frames() - t0) / float(Engine.physics_ticks_per_second)
			break
	_check(fired_at > 0.0 and absf(fired_at - 1.7) < 0.1, "hitscan fires at 1.7 s (%.2f s)" % fired_at)
	_check(is_equal_approx(player.damage_taken - dmg0, 70.0), "hitscan deals 70 (%.1f)" % (player.damage_taken - dmg0))
	_check(_laser(e) == 0, "laser off after the shot")
	_check(int(e.call(&"get_consecutive_hits", player)) == 1, "consecutive hits = 1")

	# --- 3 in a row -> Death by PowerPoint
	for shot in 2:
		var before: float = player.damage_taken
		for i in _f(6.6):
			await physics_frame
			if player.damage_taken > before:
				break
	_check(player.hits.size() == 3, "3 hits landed (%d)" % player.hits.size())
	_check(player.effects.size() == 1 and player.effects[0][0] == &"powerpoint_blur" and is_equal_approx(float(player.effects[0][1]), 3.0), "3 consecutive hits -> apply_screen_effect(powerpoint_blur, 3.0) (%s)" % str(player.effects))
	_check(int(e.call(&"get_consecutive_hits", player)) == 0, "streak resets after the blur")

	# --- dodge during the lock -> miss resets the streak
	var wl: int = await _wait_state(e, 1, _f(6.6))
	_check(wl >= 0, "next charge started")
	var wlk: int = await _wait_state(e, 2, _f(3.3))
	_check(wlk >= 0, "next charge locked")
	var d_before: float = player.damage_taken
	player.global_position = Vector3(4.0, 0, 0)
	await _frames(_f(0.8))
	_check(player.damage_taken == d_before, "sidestepping during the 0.6 s lock dodges the shot")
	_check(int(e.get("shots_fired")) == 4, "4 shots fired so far (%d)" % int(e.get("shots_fired")))

	# --- Optic Blind cancels the charge
	var wt: int = await _wait_state(e, 1, _f(6.6))
	_check(wt >= 0, "charge started again")
	var cancels0: int = int(e.get("charges_cancelled"))
	e.call(&"apply_quickhack", Schemas.HACK_OPTIC_BLIND, player, {})
	await _frames(2)
	_check(_laser(e) == 0 and int(e.get("charges_cancelled")) == cancels0 + 1, "Optic Blind cancels the laser charge")
	var d_blind: float = player.damage_taken
	await _frames(_f(2.5))
	_check(player.damage_taken == d_blind, "blinded sniper does not fire")

	# --- lens weakpoint 2.5x
	var lens: Node3D = e.call(&"get_socket", &"Socket_Lens") as Node3D
	var b0: float = _pool(e)
	e.call(&"apply_damage", 8.0, (e as Node3D).global_position + Vector3(0, 0.6, 0), player, &"kinetic", false)
	var body_d: float = b0 - _pool(e)
	var w0: float = _pool(e)
	if lens != null:
		e.call(&"apply_damage", 8.0, lens.global_position, player, &"kinetic", true)
	var wp_d: float = w0 - _pool(e)
	_check(body_d > 0.0 and absf(wp_d / body_d - 2.5) < 0.05, "lens weakpoint 2.5x (body %.1f, lens %.1f)" % [body_d, wp_d])

	# --- death -> enemy_killed once with bounty 40
	_kills.clear()
	e.call(&"apply_damage", 1.0e6, (e as Node3D).global_position + Vector3(0, 1, 0), player, &"kinetic", false)
	await _frames(2)
	_check(bool(e.get("is_dead")), "sniper dies")
	if bus != null:
		var n: int = 0
		var bounty: int = -1
		for k: Array in _kills:
			if k[0] == &"sniper":
				n += 1
				bounty = int(k[3])
		_check(n == 1, "enemy_killed(sniper) emitted exactly once (got %d)" % n)
		_check(bounty == 40, "enemy_killed carries bounty 40 (%d)" % bounty)
	await _frames(5)
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
