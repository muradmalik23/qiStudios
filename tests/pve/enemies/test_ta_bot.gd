extends SceneTree
## Headless test: TA-Bot Proctor (registry id `ta_bot`).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_ta_bot.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")

var _fails: int = 0
var _kills: Array = []


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var life_state: int = 0
	var damage_taken: float = 0.0
	var last_type: StringName = &""
	var statuses: Array = []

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

	func apply_status(id: StringName, opts: Dictionary) -> void:
		statuses.append([id, opts])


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


func _pool(e: Node) -> float:
	return float(e.get("hp")) + float(e.get("shield"))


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
	player.global_position = Vector3.ZERO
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

	# --- stats
	var ta: Node = svc.call(&"spawn_enemy", &"ta_bot", Vector3(0, 0.5, -14), {})
	_check(ta != null and is_instance_valid(ta), "spawn_enemy(ta_bot) returns a node")
	if ta == null:
		_finish()
		return
	_check(is_equal_approx(float(ta.get("max_hp")), 160.0), "max_hp 160")
	_check(is_equal_approx(float(ta.get("max_shield")), 150.0), "max_shield 150")
	_check(is_equal_approx(float(ta.get("move_speed")), 5.0), "move_speed 5")
	_check(int(ta.get("bounty_credits")) == 45, "bounty 45")
	_check(StringName(ta.get("enemy_type")) == &"ta_bot", "enemy_type ta_bot")
	_check(String(ta.get("enemy_display_name")) == "TA-Bot Proctor", "display name")
	_check(StringName(ta.get("taunt_pool")) == &"robot_ta", "taunt_pool robot_ta")
	_check(is_equal_approx(float(ta.get_script().get_script_constant_map().get("PULSE_INTERVAL_SEC", 0.0)), 8.0), "pulse every 8 s")
	ta.set("_beam_cd", 999.0)  # keep the beam quiet until the beam test
	var ally: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(3, 0.5, -14), {})
	var far_ally: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(20, 0.5, -14), {})
	await _frames(3)
	ally.set_physics_process(false)
	far_ally.set_physics_process(false)
	ta.set("_beam_cd", 999.0)
	await _frames(20)
	_check((int(ta.get("net_aux")) & 1) != 0, "shield bubble on (net_aux BUBBLE)")
	var bubble: Node = ta.find_child("ShieldAura", true, false)
	_check(bubble != null and (bubble as Node3D).visible, "6 m bubble mesh visible")
	_check(ta.find_child("Socket_Weakpoint", true, false) != null, "antenna Socket_Weakpoint present")

	# --- shield pulse
	var far0: float = float(far_ally.get("shield"))
	var n: int = int(ta.call(&"_shield_pulse"))
	_check(n >= 1, "pulse reaches allies in bubble (%d)" % n)
	_check(float(ally.get("shield")) >= 99.9, "near ally +100 shield (%.1f)" % float(ally.get("shield")))
	_check(is_equal_approx(float(far_ally.get("shield")), far0), "ally outside 6 m gets nothing")
	ta.call(&"_shield_pulse")
	_check(float(ally.get("shield")) <= float(ally.get_meta(&"ta_base_max_shield")) + 100.1, "pulse does not stack past +100")
	# Other TA-Bots and bosses are never buffed.
	var ta_peer: Node = svc.call(&"spawn_enemy", &"ta_bot", Vector3(-3, 0.5, -14), {})
	var fake_boss: Node = svc.call(&"spawn_enemy", &"delivery_bot", Vector3(0, 0.5, -11), {})
	await _frames(2)
	if ta_peer:
		ta_peer.set_physics_process(false)
	if fake_boss:
		fake_boss.set_physics_process(false)
		fake_boss.set("is_boss", true)
	var peer_sh0: float = float(ta_peer.get("shield")) if ta_peer else 0.0
	var peer_max0: float = float(ta_peer.get("max_shield")) if ta_peer else 0.0
	var boss_sh0: float = float(fake_boss.get("shield")) if fake_boss else 0.0
	ta.call(&"_shield_pulse")
	_check(ta_peer != null and is_equal_approx(float(ta_peer.get("shield")), peer_sh0) and is_equal_approx(float(ta_peer.get("max_shield")), peer_max0), "pulse skips other TA-Bots")
	_check(fake_boss != null and is_equal_approx(float(fake_boss.get("shield")), boss_sh0), "pulse skips is_boss nodes")
	if ta_peer:
		ta_peer.queue_free()
	if fake_boss:
		fake_boss.queue_free()
	await _frames(1)
	ally.call(&"apply_damage", 60.0, Vector3(3, 1, -14), null, &"kinetic", false)
	var dented: float = float(ally.get("shield"))
	var pulses0: int = int(ta.get("pulses_done"))
	ta.set("_pulse_t", 0.5)
	await _frames(60)
	_check(int(ta.get("pulses_done")) > pulses0, "timer-driven pulse fires")
	_check(float(ally.get("shield")) > dented + 50.0, "timer pulse refreshes ally shield (%.1f -> %.1f)" % [dented, float(ally.get("shield"))])

	# --- grading beam
	ta.set("_beam_cd", 0.0)
	var saw_charge: bool = false
	var dmg0: float = player.damage_taken
	for i in 200:
		await physics_frame
		if (int(ta.get("net_aux")) & 2) != 0:
			saw_charge = true
		if player.statuses.size() > 0:
			break
	_check(saw_charge, "beam telegraph (net_aux CHARGING)")
	_check(player.damage_taken > dmg0, "grading beam damages player (%.1f)" % (player.damage_taken - dmg0))
	_check(player.statuses.size() >= 1, "apply_status called on player")
	if player.statuses.size() >= 1:
		var st: Array = player.statuses[0]
		var opts: Dictionary = st[1]
		_check(st[0] == &"graded" and is_equal_approx(float(opts.get("mult", 0)), 1.2) and is_equal_approx(float(opts.get("sec", 0)), 6.0), "graded {mult=1.2, sec=6} (%s)" % str(st))
	_check(int(ta.get("graded_hits")) >= 1, "graded_hits counted")
	_check(int(ta.get("stamps_shown")) >= 1, "red F stamp FX shown (%d)" % int(ta.get("stamps_shown")))
	# A target without apply_status: still stamps, no error.
	var plain := Node3D.new()
	world.add_child(plain)
	plain.global_position = Vector3(0, 0, -4)
	var stamps0: int = int(ta.get("stamps_shown"))
	ta.call(&"_grade", plain)
	await _frames(1)
	_check(int(ta.get("stamps_shown")) > stamps0, "stamp shown even without apply_status")
	plain.queue_free()

	# --- weakpoint (antenna) 2x
	ta.set("_beam_cd", 999.0)
	var p0: float = _pool(ta)
	var sock: Node3D = ta.find_child("Socket_Weakpoint", true, false) as Node3D
	ta.call(&"apply_damage", 10.0, sock.global_position if sock else Vector3.ZERO, player, &"kinetic", true)
	_check(is_equal_approx(p0 - _pool(ta), 20.0), "antenna weakpoint 2x (%.1f)" % (p0 - _pool(ta)))

	# --- death
	_kills.clear()
	ta.call(&"apply_damage", 99999.0, Vector3(0, 1, -14), player, &"kinetic", false)
	await _frames(2)
	_check(bool(ta.get("is_dead")), "lethal damage kills")
	var tk: Array = []
	for k: Array in _kills:
		if k[0] == &"ta_bot":
			tk.append(k)
	_check(tk.size() == 1, "enemy_killed once (got %d)" % tk.size())
	if tk.size() == 1:
		_check(int(tk[0][3]) == 45 and int(tk[0][1]) == 7, "enemy_killed bounty 45 / killer 7 (%s)" % str(tk[0]))

	# --- showcase
	var ta2: Node = svc.call(&"spawn_enemy", &"ta_bot", Vector3(30, 0.5, -30), {})
	await _frames(2)
	ta2.call(&"debug_showcase")
	await _frames(10)
	_check(is_instance_valid(ta2) and (int(ta2.get("net_aux")) & 3) == 3, "debug_showcase: bubble + charging")
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
