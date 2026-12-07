extends SceneTree
## Headless smoke test for the networked EnemyBase layer, EnemyRegistry/EnemyService, EnemyProjectiles.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_net_base.gd

const EnemyRegistry = preload("res://entities/enemies/EnemyRegistry.gd")
const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")

var _fails: int = 0
var _kills: Array = []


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

	# Real PlayerController defines is_dead() as a METHOD; acquire_target must not read it as a property.
	func is_dead() -> bool:
		return false

	func apply_damage(amount: float, arg2: Variant = &"kinetic", _arg3: Variant = null, _arg4: Variant = Vector3.ZERO, _arg5: Variant = false) -> float:
		damage_taken += amount
		if arg2 is StringName or arg2 is String:
			last_type = StringName(arg2)
		return amount

	func apply_knockback(impulse: Vector3) -> void:
		knock += impulse


class WeirdTarget extends Node3D:
	var is_dead: Variant = null

	func _ready() -> void:
		add_to_group(&"player_alive")

	func is_alive() -> Variant:
		return null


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
	# --- registry / scaling (GDD §8)
	_check(is_equal_approx(EnemyRegistry.hp_mult(&"hydra_pump", 3), 2.35), "boss hp mult 3p = 2.35")
	_check(is_equal_approx(EnemyRegistry.hp_mult(&"boiler_hound", 5), 1.6), "elite hp mult 5p = 1.6")
	_check(is_equal_approx(EnemyRegistry.hp_mult(&"scooter", 4), 1.1), "fodder hp mult 4p = 1.1")
	_check(EnemyRegistry.max_alive(2) == 35, "max alive 2p = 35")
	_check(is_equal_approx(EnemyRegistry.spawn_budget(10.0, 2), (40.0 + 120.0) * 1.6), "spawn budget 10 min 2p")
	_check(EnemyRegistry.canonical(&"drone") == &"spotlight_drone", "alias drone -> spotlight_drone")
	_check(EnemyRegistry.get_cost(&"detour_dozer") == 10 and EnemyRegistry.get_cap(&"hotbox_mortar") == 3, "costs/caps per GDD §3")

	# --- world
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
	_check(svc != null and svc.is_in_group(&"enemy_spawn_api"), "EnemyService mounted in enemy_spawn_api group")
	_check(world.get_node_or_null("EnemyProjectiles") != null, "EnemyProjectiles mounted")
	var arena: Dictionary = svc.call(&"get_arena", &"carillon_overlord")
	_check(arena.has("center") and float(arena["radius"]) > 20.0, "get_arena returns center/radius (%s)" % str(arena))

	var bus: Node = root.get_node_or_null("EventBus")
	if bus != null and bus.has_signal(&"enemy_killed"):
		bus.connect(&"enemy_killed", func(t: StringName, k: int, p: Vector3, b: int, w: bool) -> void: _kills.append([t, k, p, b, w]))

	# --- spawn + kill
	var e: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(0, 0.5, -12), {"hp_mult": 2.0})
	_check(e != null and is_instance_valid(e), "spawn_enemy(delivery_bot) returns a node")
	if e == null:
		_finish()
		return
	var base_max: float = float(e.get("max_hp"))
	await _frames(3)
	_check(e.is_in_group(&"enemies"), "spawned enemy is in group enemies")
	_check(StringName(e.call(&"get_registry_id")) == &"delivery_bot", "registry_id = delivery_bot")
	_check(float(e.get("max_hp")) > base_max * 1.9, "hp_mult 2.0 applied after first tick (%.0f -> %.0f)" % [base_max, float(e.get("max_hp"))])
	_check(e.get_node_or_null("NetSync") is MultiplayerSynchronizer, "NetSync MultiplayerSynchronizer present")

	# new-order damage (vehicles) + legacy order (weapons)
	var hp0: float = float(e.get("hp")) + float(e.get("shield"))
	e.call(&"apply_damage", 10.0, &"impact", null, Vector3(0, 1, -12))
	var hp1: float = float(e.get("hp")) + float(e.get("shield"))
	_check(hp1 < hp0, "new-order apply_damage(amount, &impact, src, pos) works")
	e.call(&"apply_damage", 10.0, Vector3(0, 1, -12), player, &"kinetic", false)
	_check(float(e.get("hp")) + float(e.get("shield")) < hp1, "legacy apply_damage(amount, pos, src, type, wp) works")

	# status hooks
	var spd0: float = float(e.call(&"get_effective_move_speed"))
	e.call(&"apply_slow", 0.5, 2.0)
	_check(float(e.call(&"get_effective_move_speed")) < spd0 * 0.6, "apply_slow halves move speed")
	e.call(&"apply_status", &"detour", {"sec": 1.0})
	_check(bool(e.call(&"is_detoured")), "apply_status(detour) sets detoured")
	e.call(&"apply_knockback", Vector3(0, 0, -10))
	e.call(&"set_faction", &"player", 5.0)
	_check(bool(e.call(&"is_player_faction")), "set_faction(player)")
	e.call(&"set_faction", &"robot", 0.0)

	e.call(&"apply_damage", 99999.0, Vector3(0, 1, -12), player, &"kinetic", false)
	await _frames(1)
	_check(bool(e.get("is_dead")), "enemy dies on lethal damage")
	if bus != null:
		_check(_kills.size() == 1, "enemy_killed emitted exactly once (got %d)" % _kills.size())
		if _kills.size() >= 1:
			_check(_kills[0][0] == &"delivery_bot" and int(_kills[0][1]) == 7, "enemy_killed(type=delivery_bot, killer_peer=7)")
			_check(int(_kills[0][3]) > 0, "enemy_killed carries bounty %d" % int(_kills[0][3]))

	# --- projectiles hit the player via apply_damage
	var e2: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(0, 0.5, -20), {})
	await _frames(2)
	var dmg_before: float = player.damage_taken
	e2.call(&"fire_projectile", Vector3(0, 1.0, -10), Vector3(0, 0, 30), 12.0, {"size": 1.0})
	await _frames(40)
	_check(player.damage_taken >= dmg_before + 11.9, "fire_projectile damages player through apply_damage (%.1f)" % (player.damage_taken - dmg_before))
	var dmg2: float = player.damage_taken
	var hit: Variant = e2.call(&"fire_hitscan", Vector3(0, 1.0, -8), Vector3(0, 1.0, 5), 7.0, {})
	_check(hit == player and player.damage_taken >= dmg2 + 6.9, "fire_hitscan returns and damages player")
	var dmg3: float = player.damage_taken
	e2.call(&"explode_at", Vector3(0, 0.5, 1.0), 4.0, 50.0)
	await _frames(2)
	_check(player.damage_taken > dmg3, "explode_at damages player in radius")

	# regression (P0 26k errors): targets whose is_dead / is_alive() are null must not break acquire_target
	var weird := WeirdTarget.new()
	world.add_child(weird)
	weird.global_position = Vector3(0, 0, -19)
	e2.call(&"alert_to", Vector3.ZERO)
	# being shot opens the full sensory arc (the bot may face away from the player after its earlier moves)
	e2.call(&"apply_damage", 1.0, &"bullet", player)
	var tgt: Variant = e2.call(&"acquire_target")
	if tgt != player:
		print("DIAG e2 pos=%s dead=%s blind=%s alerted=%s los=%s player_pos=%s groups=%s leash=%s home=%s" % [
			str(e2.global_position), str(e2.get("is_dead")), str(e2.call(&"is_blinded")), str(e2.get("_alerted_timer")),
			str(e2.call(&"has_static_los_to_target", player)), str(player.global_position), str(player.get_groups()),
			str(e2.get("leash_radius")), str(e2.call(&"_get_leash_anchor_pos", e2.global_position))])
	_check(tgt == player, "acquire_target skips null is_dead/is_alive targets and finds the player (got %s)" % str(tgt))
	_check(bool(e2.call(&"_as_bool", null)) == false and bool(e2.call(&"_as_bool", weird)) == true, "_as_bool(null/Object)")
	weird.queue_free()

	# caps
	for i in 3:
		svc.call(&"spawn_enemy", &"hotbox_mortar", Vector3(30 + i * 6, 0.5, 30), {})
	await _frames(1)
	var fourth: Variant = svc.call(&"spawn_enemy", &"hotbox_mortar", Vector3(60, 0.5, 30), {})
	_check(fourth == null, "hotbox_mortar cap 3 enforced")
	_check(int(svc.call(&"alive_count", &"hotbox_mortar")) == 3, "alive_count(hotbox_mortar) == 3")
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
