extends SceneTree
## Headless test: Boiler-Hound (boiler_hound) — stats, pounce 40 dmg + 2 s pin, teammate pin-break,
## dodge of uncharged hits, 2.2x rear battery weakpoint, enemy_killed once with bounty 35.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_boiler_hound.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")

var _fails: int = 0
var _kills: Array = []


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var life_state: int = 0
	var damage_taken: float = 0.0
	var last_type: StringName = &""
	var pin_calls: Array = []
	var clear_pin_calls: int = 0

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

	func apply_knockback(_impulse: Vector3) -> void:
		pass

	func apply_pin(sec: float, src: Node) -> void:
		pin_calls.append([sec, src])

	func clear_pin() -> void:
		clear_pin_calls += 1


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

	var e: Node = svc.call(&"spawn_enemy", &"boiler_hound", Vector3(0, 0.5, -14), {})
	_check(e != null and is_instance_valid(e), "spawn_enemy(boiler_hound) returns a node")
	if e == null:
		_finish()
		return
	await _frames(2)
	# Teammate joins after spawn (so 1-player HP scaling applies); far away, used only as a damage source.
	var mate := FakePlayer.new()
	mate.name = "8"
	mate.peer_id = 8
	world.add_child(mate)
	mate.global_position = Vector3(150, 0, 150)

	# --- stats
	_check(StringName(e.get("enemy_type")) == &"boiler_hound", "enemy_type = boiler_hound")
	_check(String(e.get("enemy_display_name")) == "Boiler-Hound", "display name Boiler-Hound")
	_check(is_equal_approx(float(e.get("max_hp")), 240.0) and is_equal_approx(float(e.get("max_shield")), 60.0), "240 HP / 60 shield (%.0f/%.0f)" % [float(e.get("max_hp")), float(e.get("max_shield"))])
	_check(is_equal_approx(float(e.get("move_speed")), 12.5), "move_speed 12.5")
	_check(int(e.get("bounty_credits")) == 35 and StringName(e.get("taunt_pool")) == &"robot_hound", "bounty 35, taunt pool robot_hound")
	_check(e.has_method(&"debug_showcase"), "debug_showcase implemented")

	# --- pounce: telegraphed, 40 dmg, pin 2 s
	var saw_windup: bool = false
	var t: int = 0
	while t < 600 and player.pin_calls.is_empty():
		if int(e.call(&"get_hound_state")) == 1:
			saw_windup = true
		await physics_frame
		t += 1
	_check(saw_windup, "pounce telegraphed by windup crouch state")
	_check(int(e.get("pounces_launched_count")) >= 1, "pounce launched (%d)" % int(e.get("pounces_launched_count")))
	_check(player.damage_taken >= 39.9, "pounce damages player >= 40 (%.1f)" % player.damage_taken)
	_check(player.pin_calls.size() == 1 and is_equal_approx(float(player.pin_calls[0][0]), 2.0) and player.pin_calls[0][1] == e, "apply_pin(2.0, hound) called once (%s)" % str(player.pin_calls.size()))
	_check(bool(e.call(&"is_pinning")), "hound in PIN state holding the victim")

	# --- teammate damage breaks the pin
	var hit_pos: Vector3 = (e as Node3D).global_position + Vector3(0, 0.6, 0)
	e.call(&"apply_damage", 5.0, hit_pos, mate, &"kinetic", false)
	_check(player.clear_pin_calls == 1, "teammate damage calls clear_pin on victim (%d)" % player.clear_pin_calls)
	_check(not bool(e.call(&"is_pinning")) and int(e.get("pins_broken_count")) == 1, "pin broken early")

	# --- pin immunity: 3 s grace stored on the player (shared across hounds)
	var now_s: float = float(Time.get_ticks_msec()) / 1000.0
	var imm: Variant = player.get_meta(&"hound_pin_immune_until", -1.0)
	_check((imm is float) and float(imm) > now_s + 2.5 and float(imm) <= now_s + 3.05, "pin end sets player meta hound_pin_immune_until ~now+3 s (%s)" % str(imm))
	e.call(&"_start_pin", player)
	_check(player.pin_calls.size() == 1 and int(e.get("pins_blocked_by_immunity_count")) == 1, "re-pin inside the 3 s window is refused")
	player.set_meta(&"hound_pin_immune_until", now_s - 1.0)
	e.call(&"_start_pin", player)
	_check(player.pin_calls.size() == 2, "re-pin allowed once immunity expires")
	e.call(&"_end_pin", true)
	player.remove_meta(&"hound_pin_immune_until")

	# --- dodge uncharged shots while stalking
	e.set("dodge_chance", 1.0)
	var d0: int = int(e.get("dodges_triggered_count"))
	var dodged: bool = false
	t = 0
	while t < 400 and not dodged:
		if int(e.call(&"get_hound_state")) == 0 and not bool(e.call(&"is_emp_stunned")):
			e.set("_dodge_cooldown", 0.0)
			e.set("_dodge_timer", 0.0)
			var side_pos: Vector3 = (e as Node3D).global_position + (e as Node3D).global_transform.basis.x * 0.5 + Vector3(0, 0.6, 0)
			e.call(&"apply_damage", 8.0, side_pos, player, &"kinetic", false)
			dodged = int(e.get("dodges_triggered_count")) > d0
			break
		await physics_frame
		t += 1
	_check(dodged, "uncharged 8 dmg hit triggers a sidestep dodge")
	var d1: int = int(e.get("dodges_triggered_count"))
	e.call(&"apply_damage", 8.0, (e as Node3D).global_position, player, &"kinetic", false)
	_check(int(e.get("dodges_triggered_count")) == d1, "dodge respects cooldown")
	e.set("_dodge_cooldown", 0.0)
	e.call(&"apply_damage", 60.0, (e as Node3D).global_position, player, &"kinetic", false)
	_check(int(e.get("dodges_triggered_count")) == d1, "charged (60 dmg) hit is not dodged")
	e.set("dodge_chance", 0.0)

	# --- melee bite: telegraphed windup >= 0.4 s, hit radius <= attack range, needs LOS
	var consts: Dictionary = (e.get_script() as Script).get_script_constant_map()
	_check(float(consts.get("MELEE_WINDUP_SEC", 0.0)) >= 0.4, "melee windup >= 0.4 s (%.2f)" % float(consts.get("MELEE_WINDUP_SEC", 0.0)))
	_check(float(consts.get("MELEE_HIT_RADIUS_M", 99.0)) <= float(consts.get("MELEE_RANGE_M", 0.0)) + 0.001, "melee hit radius <= attack range 3.2")
	e.set("_pounce_cooldown", 999.0)
	e.set("_melee_cooldown", 0.0)
	var h3: Node3D = e as Node3D
	var fwd_h: Vector3 = -h3.global_transform.basis.z
	fwd_h.y = 0.0
	fwd_h = fwd_h.normalized() if fwd_h.length_squared() > 1e-6 else Vector3.FORWARD
	player.global_position = Vector3(h3.global_position.x, 0.0, h3.global_position.z) + fwd_h * 2.2
	var dmg_m0: float = player.damage_taken
	var melee_t0: int = -1
	var melee_dt: float = -1.0
	var melee_entries: int = 0
	var prev_sn: StringName = &""
	t = 0
	while t < 360:
		var sn: StringName = StringName(e.call(&"get_hound_state_name"))
		if sn == &"melee_slash" and prev_sn != &"melee_slash":
			melee_entries += 1
			melee_t0 = t
		prev_sn = sn
		if melee_t0 >= 0 and player.damage_taken > dmg_m0 + 0.01:
			melee_dt = float(t - melee_t0) / float(Engine.physics_ticks_per_second)
			break
		await physics_frame
		t += 1
	print("INFO: melee entries before first landed bite = %d, first-entry frame offset" % melee_entries)
	_check(melee_t0 >= 0 and melee_dt >= 0.38, "melee bite lands after a telegraphed windup (%.2f s after its swing started, entries %d)" % [melee_dt, melee_entries])
	# Wall between hound and victim: bite must not land through it.
	await _frames(int(0.5 * Engine.physics_ticks_per_second))
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	var wcs := CollisionShape3D.new()
	var wbox := BoxShape3D.new()
	wbox.size = Vector3(4.0, 4.0, 0.3)
	wcs.shape = wbox
	wall.add_child(wcs)
	world.add_child(wall)
	var hp3: Vector3 = Vector3(h3.global_position.x, 0.0, h3.global_position.z)
	var pp3: Vector3 = Vector3(player.global_position.x, 0.0, player.global_position.z)
	wall.global_position = (hp3 + pp3) * 0.5 + Vector3(0.0, 2.0, 0.0)
	wall.look_at(pp3 + Vector3(0.0, 2.0, 0.0), Vector3.UP)
	await _frames(2)
	var dmg_w0: float = player.damage_taken
	e.set("_melee_cooldown", 0.0)
	e.call(&"_enter_melee_slash", pp3)
	await _frames(int(0.9 * Engine.physics_ticks_per_second))
	_check(player.damage_taken <= dmg_w0 + 0.01, "melee bite blocked by a wall (no LOS) (+%.1f)" % (player.damage_taken - dmg_w0))
	wall.queue_free()
	player.global_position = Vector3(0, 0, 0)
	await _frames(2)

	# --- weakpoint 2.2x (rear battery)
	e.call(&"set_health", 240.0)
	e.set("shield", 60.0)
	var wp: Node3D = e.call(&"get_socket", &"Socket_Weakpoint") as Node3D
	_check(wp != null, "Socket_Weakpoint present")
	var wp_area: Variant = e.call(&"get_rear_weakpoint")
	_check(wp_area is Area3D, "rear battery weakpoint area registered")
	if wp != null:
		var dealt_wp: float = float(e.call(&"apply_damage", 10.0, wp.global_position, player, &"kinetic", true))
		var dealt_body: float = float(e.call(&"apply_damage", 10.0, (e as Node3D).global_position + Vector3(0, 0.4, -0.6), player, &"kinetic", false))
		_check(absf(dealt_wp - 22.0) < 0.6, "weakpoint hit deals 2.2x (%.2f)" % dealt_wp)
		_check(absf(dealt_body - 10.0) < 0.6, "body hit deals 1.0x (%.2f)" % dealt_body)

	# --- kill: enemy_killed once with bounty 35
	_kills.clear()
	e.call(&"apply_damage", 99999.0, (e as Node3D).global_position, player, &"kinetic", false)
	await _frames(3)
	if is_instance_valid(e):
		e.call(&"apply_damage", 500.0, Vector3.ZERO, player, &"kinetic", false)
	await _frames(2)
	if bus != null:
		_check(_kills.size() == 1, "enemy_killed emitted exactly once (got %d)" % _kills.size())
		if _kills.size() >= 1:
			_check(_kills[0][0] == &"boiler_hound" and int(_kills[0][3]) == 35, "enemy_killed(boiler_hound, bounty 35) got %s/%d" % [str(_kills[0][0]), int(_kills[0][3])])
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
