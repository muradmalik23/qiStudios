extends SceneTree
## Headless test: Turnstile Sentry (registry id `sentry`).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_sentry.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")

var _fails: int = 0
var _kills: Array = []


class FakeInput extends Node:
	var held: bool = false

	func is_held(btn: int) -> bool:
		return held and (btn & 8) != 0


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var damage_taken: float = 0.0
	var input: FakeInput = null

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
		input = FakeInput.new()
		add_child(input)

	func is_alive() -> bool:
		return true

	func get_input_node() -> Node:
		return input

	func apply_damage(amount: float, _arg2: Variant = &"kinetic", _arg3: Variant = null, _arg4: Variant = Vector3.ZERO, _arg5: Variant = false) -> float:
		damage_taken += amount
		return amount


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	call_deferred("_run")


func _secs(t: float) -> void:
	await _frames(int(round(t * float(Engine.physics_ticks_per_second))))


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _pool(e: Node) -> float:
	return float(e.get("hp")) + float(e.get("shield"))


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

	# --- spawn + GDD stats
	var s: Node = svc.call(&"spawn_enemy", &"sentry", Vector3(0, 0.05, -14), {"force": true})
	_check(s != null and is_instance_valid(s), "spawn_enemy(sentry) returns a node")
	if s == null:
		_finish()
		return
	(s as Node3D).rotation.y = PI  # face the player (+Z)
	await _frames(2)
	_check(StringName(s.get("enemy_type")) == &"sentry", "enemy_type = sentry")
	_check(is_equal_approx(float(s.get("max_hp")), 400.0) and is_equal_approx(float(s.get("max_shield")), 200.0), "400 HP / 200 shield (%s / %s)" % [s.get("max_hp"), s.get("max_shield")])
	_check(int(s.get("bounty_credits")) == 50, "bounty 50")
	_check(String(s.get("enemy_display_name")) == "Turnstile Sentry", "display name")
	_check(StringName(s.get("taunt_pool")) == &"robot_sentry", "taunt pool robot_sentry")
	_check(s.is_in_group(&"enemies") and s.is_in_group(&"hackable"), "in enemies + hackable groups")
	var ha: Area3D = s.get_node_or_null("HackArea") as Area3D
	_check(ha != null and ha.is_in_group(&"interactable") and (ha.collision_layer & 0x80) != 0, "HackArea on INTERACT_HACK layer + interactable group")
	_check(s.has_method(&"interact") and s.has_method(&"interact_hold") and s.has_method(&"get_interaction_prompt"), "interact / interact_hold / get_interaction_prompt exist")
	_check(String(s.call(&"get_interaction_prompt")).contains("Hold"), "prompt: '%s'" % String(s.call(&"get_interaction_prompt")))

	# --- spin-up then minigun damages the player
	var pos0: Vector3 = (s as Node3D).global_position
	await _secs(0.5)
	_check(player.damage_taken <= 0.0, "no damage during the first 0.5 s (spin-up telegraph)")
	await _secs(3.5)
	_check(player.damage_taken > 0.0, "minigun damages player (%.1f dmg, %d shots)" % [player.damage_taken, int(s.get("shots_fired"))])
	var shots: int = int(s.get("shots_fired"))
	var hits_p: int = int(s.get("shots_hit_players"))
	_check(hits_p > 0 and absf(player.damage_taken / float(hits_p) - 2.5) < 0.01, "2.5 dmg per round vs players = 25 DPS (%.1f dmg / %d hits)" % [player.damage_taken, hits_p])
	print("INFO: opening spread (4 deg -> 1.4 deg): %d/%d rounds hit at 14 m" % [hits_p, shots])
	_check(shots >= 15 and shots <= 40, "~10 rounds/s during bursts (%d shots in 4 s)" % shots)
	_check((s as Node3D).global_position.distance_to(pos0) < 0.3, "sentry stays put (moved %.2f m)" % (s as Node3D).global_position.distance_to(pos0))

	# --- weakpoint (BoilerKey fob) 2.0x vs body
	var wp: Node3D = s.call(&"get_socket", &"Socket_Weakpoint") as Node3D
	_check(wp != null, "Socket_Weakpoint exists")
	var b0: float = _pool(s)
	s.call(&"apply_damage", 20.0, (s as Node3D).global_position + Vector3(0, 0.6, 0), player, &"kinetic", false)
	var body_d: float = b0 - _pool(s)
	var w0: float = _pool(s)
	if wp != null:
		s.call(&"apply_damage", 20.0, wp.global_position, player, &"kinetic", true)
	var wp_d: float = w0 - _pool(s)
	_check(body_d > 0.0 and absf(wp_d / body_d - 2.0) < 0.05, "fob weakpoint 2.0x (body %.1f, wp %.1f)" % [body_d, wp_d])

	# --- hack: hold E 4 s from behind
	var not_player := Node3D.new()
	world.add_child(not_player)
	_check(not bool(s.call(&"interact", not_player)), "non-player cannot start the hack")
	player.global_position = Vector3(0, 0, -16.4)
	await _frames(2)
	_check(bool(s.call(&"interact", player)), "interact(player) starts the hack")
	player.input.held = true
	await _secs(1.0)
	var p1: float = float(s.call(&"get_hack_progress"))
	_check(p1 > 0.2 and p1 < 0.35, "hack progress ~25%% after 1 s (%.2f)" % p1)
	_check((int(s.get("net_aux")) & 0x7F) > 0, "hack %% replicated in net_aux (%d)" % (int(s.get("net_aux")) & 0x7F))
	_check(String(s.call(&"get_interaction_prompt")).contains("%"), "prompt shows progress: '%s'" % String(s.call(&"get_interaction_prompt")))
	player.input.held = false
	await _secs(0.5)
	var p2: float = float(s.call(&"get_hack_progress"))
	_check(p2 < p1, "progress decays on release (%.2f -> %.2f)" % [p1, p2])
	_check(not bool(s.call(&"is_player_faction")), "not hacked after a partial hold")
	s.call(&"interact", player)
	player.input.held = true
	await _secs(4.3)
	player.input.held = false
	_check(bool(s.call(&"is_player_faction")), "hold E 4 s -> player faction")
	_check(int(s.get("hacks_completed")) == 1, "hacks_completed = 1")
	_check((int(s.get("net_aux")) & (1 << 7)) != 0, "hacked bit replicated in net_aux")
	var secs_left: int = (int(s.get("net_aux")) >> 10) & 0x3F
	_check(secs_left >= 25 and secs_left <= 30, "hack lasts 30 s (net_aux secs left %d)" % secs_left)

	# --- hacked: shoots robots via apply_damage, never players
	var dmg_before_hacked: float = player.damage_taken
	var sentry_player_hits0: int = int(s.get("shots_hit_players"))
	var bot: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(0, 0.5, -5), {"force": true})
	_check(bot != null, "spawned a delivery_bot target")
	var bot_pool0: float = _pool(bot) if bot != null else 0.0
	var bot_max: float = float(bot.get("max_hp")) + float(bot.get("max_shield")) if bot != null else 0.0
	await _secs(5.0)
	var robot_hits: int = int(s.get("robot_hits"))
	var bot_dead: bool = bot == null or not is_instance_valid(bot) or bool(bot.get("is_dead"))
	var bot_hurt: bool = bot_dead or _pool(bot) < bot_pool0
	_check(robot_hits > 0 and bot_hurt, "hacked sentry damages robots (%d hits, bot %.0f/%.0f, dead=%s)" % [robot_hits, 0.0 if bot_dead else _pool(bot), bot_max, bot_dead])
	_check(int(s.get("shots_hit_players")) == sentry_player_hits0, "hacked sentry never shoots players (sentry player-hits %d -> %d; player dmg %.1f -> %.1f is from the delivery_bot)" % [sentry_player_hits0, int(s.get("shots_hit_players")), dmg_before_hacked, player.damage_taken])
	if bot_dead:
		var credited: bool = false
		for k: Array in _kills:
			if k[0] == &"delivery_bot" and int(k[1]) == 7:
				credited = true
		_check(credited, "robot kill credited to the hacker (peer 7)")

	# --- hack expires
	s.set("_faction_timer", 0.05)
	await _secs(0.2)
	_check(not bool(s.call(&"is_player_faction")), "hack expires -> robot faction again")
	_check((int(s.get("net_aux")) & (1 << 7)) == 0, "hacked bit cleared")

	# --- death -> enemy_killed once with bounty
	_kills.clear()
	s.call(&"apply_damage", 1.0e6, (s as Node3D).global_position + Vector3(0, 1, 0), player, &"kinetic", false)
	await _frames(2)
	_check(bool(s.get("is_dead")), "sentry dies")
	if bus != null:
		var n: int = 0
		var bounty: int = -1
		for k: Array in _kills:
			if k[0] == &"sentry":
				n += 1
				bounty = int(k[3])
		_check(n == 1, "enemy_killed(sentry) emitted exactly once (got %d)" % n)
		_check(bounty == 50, "enemy_killed carries bounty 50 (%d)" % bounty)
	_check(not bool(s.call(&"interact", player)), "dead sentry cannot be hacked")
	await _frames(5)
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
