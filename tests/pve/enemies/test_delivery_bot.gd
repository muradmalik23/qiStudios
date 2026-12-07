extends SceneTree
## Headless test: Rogue Delivery Bot (delivery_bot, StarshipEnforcer.gd), GDD §3.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_delivery_bot.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")

var _fails: int = 0
var _kills: Array = []


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var life_state: int = 0
	var damage_taken: float = 0.0
	var hits: Array = []  # [amount, type]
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
		var t: StringName = StringName(arg2) if (arg2 is StringName or arg2 is String) else &"?"
		hits.append([amount, t])
		return amount

	func apply_knockback(impulse: Vector3) -> void:
		knock += impulse

	func sum_type(t: StringName, from_idx: int = 0) -> float:
		var s: float = 0.0
		for i in range(from_idx, hits.size()):
			if hits[i][1] == t:
				s += float(hits[i][0])
		return s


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


## Time-based wait: project physics runs at 120 Hz, so durations must not be raw frame counts.
func _secs(s: float) -> void:
	await _frames(maxi(1, int(ceil(s * float(Engine.physics_ticks_per_second)))))


func _kills_for(t: StringName) -> Array:
	var out: Array = []
	for k in _kills:
		if k[0] == t:
			out.append(k)
	return out


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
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
	else:
		print("NOTE: EventBus.enemy_killed unavailable; kill checks skipped")

	# --- stats (GDD §3)
	var e: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(0, 0.5, -6), {})
	_check(e != null and is_instance_valid(e), "spawn_enemy(delivery_bot) returns a node")
	if e == null:
		_finish()
		return
	_check(e.get(&"enemy_type") == &"delivery_bot", "enemy_type == delivery_bot")
	_check(is_equal_approx(float(e.get(&"max_hp")), 90.0), "max_hp 90 (%.1f)" % float(e.get(&"max_hp")))
	_check(is_equal_approx(float(e.get(&"max_shield")), 0.0), "max_shield 0")
	_check(is_equal_approx(float(e.get(&"move_speed")), 8.5), "move_speed 8.5")
	_check(int(e.get(&"bounty_credits")) == 10, "bounty 10 (%d)" % int(e.get(&"bounty_credits")))
	_check(String(e.get(&"enemy_display_name")) == "Rogue Delivery Bot", "display name")
	_check(e.get(&"taunt_pool") == &"robot_delivery", "taunt_pool robot_delivery")
	await _frames(3)
	_check(e.get_node_or_null("VisualRoot/FlagPivot/FlagMesh") != null, "orange flag mesh present")

	# --- pellets damage FakePlayer (8 dmg each, kinetic)
	var h0: int = player.hits.size()
	for i in 3:
		e.call(&"_fire_pellet", player)
	await _secs(0.5)
	var pellet_hits: int = 0
	var all_eight: bool = true
	for i in range(h0, player.hits.size()):
		if player.hits[i][1] == &"kinetic":
			pellet_hits += 1
			if not is_equal_approx(float(player.hits[i][0]), 8.0):
				all_eight = false
	_check(pellet_hits >= 1 and all_eight, "pellets hit FakePlayer for 8 kinetic each (%d hits)" % pellet_hits)
	# AI runs on its own for a while (flank + burst) without errors.
	var h1: int = player.hits.size()
	await _secs(2.5)
	_check(player.sum_type(&"kinetic", h1) >= 8.0, "AI burst fires on its own (%.0f dmg in 2.5 s)" % player.sum_type(&"kinetic", h1))
	_check(not bool(e.call(&"is_kamikaze")), "no kamikaze at full hp")

	# --- weakpoint (flag) 2x
	var wps: Array = e.call(&"get_weakpoint_areas")
	_check(wps.size() >= 1, "weakpoint area registered")
	if wps.size() >= 1:
		var wp: Area3D = wps[0]
		_check(is_equal_approx(float(wp.get_meta(&"weakpoint_multiplier", 0.0)), 2.0), "flag weakpoint multiplier 2.0")
		var hp_a: float = float(e.get(&"hp"))
		e.call(&"apply_damage", 10.0, wp.global_position, player, &"kinetic", true)
		var hp_b: float = float(e.get(&"hp"))
		_check(is_equal_approx(hp_a - hp_b, 20.0), "weakpoint hit deals 2x (10 -> %.1f)" % (hp_a - hp_b))
		e.call(&"apply_damage", 10.0, e.global_position, player, &"kinetic", false)
		_check(is_equal_approx(hp_b - float(e.get(&"hp")), 10.0), "body hit deals 1x")
	e.queue_free()
	await _frames(2)

	# --- self-destruct below 15%: telegraph, rush, 60 dmg / 3 m, dies once with bounty
	var k: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(0, 0.5, -9), {})
	await _frames(3)
	var kills0: int = _kills_for(&"delivery_bot").size()
	k.call(&"apply_damage", 20.0, k.global_position, player, &"kinetic", false)
	_check(not bool(k.call(&"is_kamikaze")), "no kamikaze at 78% hp")
	k.call(&"apply_damage", 58.0, k.global_position, player, &"kinetic", false)  # 12/90 = 13%
	_check(bool(k.call(&"is_kamikaze")), "kamikaze armed below 15% hp")
	_check((int(k.get(&"net_aux")) & 1) != 0, "kamikaze flag synced via net_aux (flash on clients)")
	_check(int(k.get(&"ai_state")) == 6, "ai_state SPECIAL during rush")
	var hx: int = player.hits.size()
	var frames_waited: int = 0
	var max_frames: int = int(6.0 * float(Engine.physics_ticks_per_second))
	while is_instance_valid(k) and not bool(k.get(&"is_dead")) and frames_waited < max_frames:
		await physics_frame
		frames_waited += 1
	_check(is_instance_valid(k) and bool(k.get(&"is_dead")), "bot detonated and died (%d frames)" % frames_waited)
	var blast: float = player.sum_type(&"explosive", hx)
	_check(blast >= 40.0 and blast <= 60.01, "blast hits player for 40-60 explosive (%.1f)" % blast)
	if bus != null:
		var kk: Array = _kills_for(&"delivery_bot")
		_check(kk.size() == kills0 + 1, "enemy_killed emitted once for detonation (%d)" % (kk.size() - kills0))
		if kk.size() > kills0:
			_check(int(kk[kk.size() - 1][3]) == 10, "kill carries bounty 10")
			_check(int(kk[kk.size() - 1][1]) == 7, "detonation credited to last attacker (peer 7)")
	if is_instance_valid(k):
		k.call(&"detonate")
		k.call(&"apply_damage", 999.0, Vector3.ZERO, player, &"kinetic", false)
	await _frames(1)
	if bus != null:
		_check(_kills_for(&"delivery_bot").size() == kills0 + 1, "detonate/damage after death does not re-emit")

	# --- point-blank blast = full 60
	var pb: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(20, 0.5, 20), {})
	await _frames(3)
	var hp_blast: int = player.hits.size()
	player.global_position = Vector3(20, 0, 20.0)
	pb.global_position = Vector3(20, 0.4, 20.0)
	pb.call(&"detonate")
	_check(is_equal_approx(player.sum_type(&"explosive", hp_blast), 60.0) or player.sum_type(&"explosive", hp_blast) > 57.0, "point-blank blast ~60 (%.1f)" % player.sum_type(&"explosive", hp_blast))
	player.global_position = Vector3.ZERO

	# --- plain lethal kill emits once with bounty
	var d: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(-10, 0.5, -10), {})
	await _frames(3)
	var kills1: int = _kills_for(&"delivery_bot").size()
	d.call(&"apply_damage", 9999.0, d.global_position, player, &"kinetic", false)
	await _frames(2)
	if bus != null:
		_check(_kills_for(&"delivery_bot").size() == kills1 + 1, "lethal hit: enemy_killed exactly once")
	_check(bool(d.get(&"is_dead")), "lethal hit kills")

	# --- showcase hook does not error
	var sc: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(-20, 0.5, 10), {})
	await _frames(2)
	sc.call(&"debug_showcase")
	await _frames(5)
	_check(true, "debug_showcase ran")
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
