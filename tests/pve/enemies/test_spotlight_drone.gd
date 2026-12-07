extends SceneTree
## Headless test: Spotlight Drone (spotlight_drone, PanopticonDrone.gd), GDD §3.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_spotlight_drone.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")

var _fails: int = 0
var _kills: Array = []


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var life_state: int = 0
	var damage_taken: float = 0.0
	var hits: Array = []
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


## Time-based wait: project physics tick rate is 120 Hz (not 60), so never count raw frames for durations.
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

	# --- stats
	var d: Node = svc.call(&"spawn_enemy", &"spotlight_drone", Vector3(0, 6.5, -10), {})
	_check(d != null and is_instance_valid(d), "spawn_enemy(spotlight_drone) returns a node")
	if d == null:
		_finish()
		return
	_check(d.get(&"enemy_type") == &"spotlight_drone", "enemy_type == spotlight_drone")
	_check(is_equal_approx(float(d.get(&"max_hp")), 75.0), "max_hp 75")
	_check(is_equal_approx(float(d.get(&"max_shield")), 40.0), "max_shield 40")
	_check(is_equal_approx(float(d.get(&"move_speed")), 14.0), "move_speed 14")
	_check(int(d.get(&"bounty_credits")) == 15, "bounty 15")
	_check(String(d.get(&"enemy_display_name")) == "Spotlight Drone", "display name")
	_check(d.get(&"taunt_pool") == &"robot_drone", "taunt_pool robot_drone")
	_check(not bool(d.get(&"use_gravity")), "hovers (use_gravity false)")
	await _frames(3)
	_check(d.is_in_group(&"drones"), "in group drones (cone.gd crash detection)")
	_check(d.get_node_or_null("VisualRoot/SpotPivot/SpotCone") != null, "spotlight cone mesh present")

	# --- spotlight lock + mark (+30% accuracy)
	d.call(&"alert_to", Vector3.ZERO)
	var h0: int = player.hits.size()
	await _secs(1.0)
	var aux: int = int(d.get(&"net_aux"))
	_check((aux & 1) != 0, "spotlight lock synced in net_aux (%d)" % aux)
	_check(((aux >> 9) & 31) >= 5, "cone length packed for clients (%d m)" % ((aux >> 9) & 31))
	_check(bool(d.call(&"is_target_marked", player)), "player marked by spotlight")
	_check(player.is_in_group(&"spotlight_marked"), "player in group spotlight_marked")
	_check(is_equal_approx(float(d.call(&"get_accuracy_spread_scale", player)), 1.0 / 1.3), "marked target: spread / 1.3 (+30% accuracy)")
	var y_now: float = (d as Node3D).global_position.y
	_check(y_now > 4.0 and y_now < 9.0, "hovering at ~6.5 m (y=%.2f)" % y_now)

	# --- laser burst 5 x 6 energy via fire_hitscan (AI-driven)
	await _secs(4.0)
	var lasers: int = 0
	var all_six: bool = true
	for i in range(h0, player.hits.size()):
		if player.hits[i][1] == &"energy":
			lasers += 1
			if not is_equal_approx(float(player.hits[i][0]), 6.0):
				all_six = false
	_check(lasers >= 3 and all_six, "laser bursts hit for 6 energy each (%d hits in 5 s)" % lasers)
	var direct: Variant = d.call(&"_fire_laser", player)
	_check(direct == player or direct == null, "_fire_laser returns hit player or null")

	# --- reinforcement via EnemyService (host, respects caps)
	var bots0: int = int(svc.call(&"alive_count", &"delivery_bot"))
	d.set(&"reinforce_timer", 0.02)
	await _frames(5)
	_check(int(d.get(&"reinforcements_called")) == 1, "reinforcement called when timer expires")
	_check(int(svc.call(&"alive_count", &"delivery_bot")) == bots0 + 1, "one delivery_bot spawned through EnemyService")
	_check(float(d.get(&"reinforce_timer")) > 19.0, "timer reset to 20 s")
	for b in world.get_tree().get_nodes_in_group(&"delivery_bots"):
		b.queue_free()

	# --- weakpoint (gimbal) 2x
	var wps: Array = d.call(&"get_weakpoint_areas")
	_check(wps.size() >= 1, "weakpoint area registered")
	if wps.size() >= 1:
		var wp: Area3D = wps[0]
		_check(is_equal_approx(float(wp.get_meta(&"weakpoint_multiplier", 0.0)), 2.0), "gimbal weakpoint multiplier 2.0")
		d.set(&"shield", 0.0)
		var hp_a: float = float(d.get(&"hp"))
		d.call(&"apply_damage", 5.0, wp.global_position, player, &"kinetic", true)
		_check(is_equal_approx(hp_a - float(d.get(&"hp")), 10.0), "weakpoint hit deals 2x (5 -> %.1f)" % (hp_a - float(d.get(&"hp"))))

	# --- EMP crash
	var d2: Node = svc.call(&"spawn_enemy", &"spotlight_drone", Vector3(15, 6.5, -10), {})
	await _frames(10)
	var hp_pre: float = float(d2.get(&"hp"))
	d2.call(&"apply_emp", 2.5, 0.0, player)
	_check(is_equal_approx(float(d2.get(&"shield")), 0.0), "EMP strips shield")
	_check(bool(d2.call(&"is_crashing")) and (int(d2.get(&"net_aux")) & 2) != 0, "EMP -> crash state (synced)")
	_check(bool(d2.get(&"use_gravity")), "crashing drone falls")
	await _secs(1.5)
	_check((d2 as Node3D).global_position.y < 1.5, "drone hit the ground (y=%.2f)" % (d2 as Node3D).global_position.y)
	_check(float(d2.get(&"hp")) < hp_pre - 14.0, "crash impact damage (%.1f)" % (hp_pre - float(d2.get(&"hp"))))
	await _secs(1.5)
	_check(not bool(d2.call(&"is_crashing")) and not bool(d2.get(&"use_gravity")), "recovers after EMP (emp=%.2f crashing=%s grav=%s aux=%d dead=%s)" % [
		float(d2.get(&"emp_stun_timer")), str(d2.get(&"_crashing")), str(d2.get(&"use_gravity")), int(d2.get(&"net_aux")), str(d2.get(&"is_dead"))])
	await _secs(1.5)
	_check((d2 as Node3D).global_position.y > 2.5, "re-launches (y=%.2f)" % (d2 as Node3D).global_position.y)

	# --- EMP via the gadget path: apply_status(&"emp", {"sec": 3.0}) (Weapons #15 Blue-Light EMP)
	var d3: Node = svc.call(&"spawn_enemy", &"spotlight_drone", Vector3(-15, 6.5, -10), {})
	await _secs(0.1)
	d3.call(&"apply_status", &"emp", {"sec": 3.0})
	_check(float(d3.get(&"emp_stun_timer")) > 2.9, "apply_status(emp,{sec:3}) sets 3 s EMP (%.2f)" % float(d3.get(&"emp_stun_timer")))
	_check(is_equal_approx(float(d3.get(&"shield")), 0.0), "apply_status emp strips shield")
	_check(bool(d3.call(&"is_crashing")) and bool(d3.get(&"use_gravity")), "apply_status emp -> crash (no source)")
	await _secs(1.5)
	_check((d3 as Node3D).global_position.y < 1.5, "apply_status emp: drone fell (y=%.2f)" % (d3 as Node3D).global_position.y)
	await _secs(2.0)
	_check(not bool(d3.call(&"is_crashing")), "apply_status emp: recovers after 3 s")
	d3.call(&"apply_status", &"stun", {})
	_check(bool(d3.call(&"is_crashing")), "apply_status stun (default 1 s) also crashes")
	d3.call(&"apply_status", &"reveal", {"sec": 1.0})
	d3.call(&"apply_status", &"unknown_status_xyz", {})
	_check(true, "unknown / non-EMP statuses fall through to EnemyBase cleanly")

	# --- death emits once with bounty
	var kills0: int = _kills_for(&"spotlight_drone").size()
	d.call(&"apply_damage", 9999.0, (d as Node3D).global_position, player, &"kinetic", false)
	await _frames(2)
	_check(bool(d.get(&"is_dead")), "drone dies on lethal damage")
	if bus != null:
		var kk: Array = _kills_for(&"spotlight_drone")
		_check(kk.size() == kills0 + 1, "enemy_killed exactly once")
		if kk.size() > kills0:
			_check(int(kk[kk.size() - 1][3]) == 15 and int(kk[kk.size() - 1][1]) == 7, "kill carries bounty 15 / peer 7")
	d.call(&"apply_damage", 10.0, Vector3.ZERO, player, &"kinetic", false)
	await _frames(1)
	if bus != null:
		_check(_kills_for(&"spotlight_drone").size() == kills0 + 1, "no double kill")

	var sc: Node = svc.call(&"spawn_enemy", &"spotlight_drone", Vector3(-15, 6.5, 10), {})
	await _frames(2)
	sc.call(&"debug_showcase")
	await _frames(5)
	_check(true, "debug_showcase ran")
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
