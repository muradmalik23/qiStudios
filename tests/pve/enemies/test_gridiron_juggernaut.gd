extends SceneTree
## Headless test: GRIDIRON JUGGERNAUT (registry gridiron_juggernaut) + legacy PeteOmegaBoss shim.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_gridiron_juggernaut.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")
const GJ = preload("res://entities/bosses/GridironJuggernaut.gd")

var _fails: int = 0
var _kills: Array = []
var _defeated: Array = []


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var damage_taken: float = 0.0
	var types: Dictionary = {}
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
			types[StringName(arg2)] = true
		return amount

	func apply_knockback(impulse: Vector3) -> void:
		knock += impulse

	func reset() -> void:
		damage_taken = 0.0
		types.clear()
		knock = Vector3.ZERO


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


## Physics frames for a duration (project may run at 120 Hz).
func _secs(s: float) -> int:
	return maxi(1, int(ceil(s * float(Engine.physics_ticks_per_second))))


func _count(node: Node, name_prefix: String) -> int:
	var c: int = 0
	for ch: Node in node.find_children(name_prefix + "*", "", true, false):
		if String(ch.name).begins_with(name_prefix):
			c += 1
	return c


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
	player.global_position = Vector3(0, 0, 250)   # out of detection while we inspect
	MOUNT.mount(world)
	await _frames(2)
	var svc: Node = world.get_node_or_null("EnemyService")
	_check(svc != null, "EnemyService mounted")
	var bus: Node = root.get_node_or_null("EventBus")
	if bus != null:
		bus.connect(&"enemy_killed", func(t: StringName, k: int, p: Vector3, b: int, w: bool) -> void: _kills.append([t, k, p, b, w]))
		bus.connect(&"boss_defeated", func(id: StringName) -> void: _defeated.append(id))

	var b: Node = svc.call(&"spawn_boss", &"gridiron_juggernaut", Vector3(0, 0.5, -10), {"arena_center": Vector3(0, 0, -10), "arena_radius": 45.0})
	await _frames(3)
	_check(b != null and is_instance_valid(b), "spawn_boss(gridiron_juggernaut) returns a node")
	if b == null:
		print("RESULT: FAIL (%d failures)" % (_fails + 1))
		quit(1)
		return
	_check(b.get_script() != null and String((b.get_script() as Script).resource_path).ends_with("GridironJuggernaut.gd"), "registry instantiates GridironJuggernaut.gd (%s)" % (b.get_script() as Script).resource_path)
	_check(is_equal_approx(float(b.max_hp), 4200.0) and is_equal_approx(float(b.max_shield), 800.0), "4200 HP / 800 shield (%.0f/%.0f)" % [b.max_hp, b.max_shield])
	_check(int(b.bounty_credits) == 1500 and bool(b.is_boss), "boss, bounty 1500 (%d)" % b.bounty_credits)
	_check(b.phase_count() == 3 and int(b.net_phase) == 1, "3 phases, starts in phase 1")
	_check(b.get_node_or_null("BossArena") != null and b.get_node_or_null("BossArena/HoloBarrier") != null, "arena + holo barrier built")
	var arena: Node = b.get_node_or_null("BossArena")
	_check(arena != null and arena.find_child("Jumbotron", true, false) != null, "Jumbotron in arena dressing")
	_check(arena != null and _count(arena, "Turf") == 0 and _count(arena, "YardLine_") == 0, "no opaque field overlay over the real Ross-Ade turf")
	_check(arena != null and _count(arena, "FloodTower") == 4, "4 floodlight towers")
	var fifty: Node3D = arena.find_child("FiftyLine", true, false) as Node3D if arena != null else null
	_check(fifty != null and absf(fifty.global_basis.x.normalized().dot(Vector3(0.96604, 0.0, -0.25840))) > 0.99, "50-yard line runs across the real field axis")
	_check(b.get_node_or_null("NetSync") is MultiplayerSynchronizer, "NetSync present")
	_check(b.get_node_or_null("VisualRoot") != null and b.find_child("HammerMesh", true, false) != null, "mesh built without .tscn (hammer present)")
	var shapes: int = 0
	for ch: Node in b.get_children():
		if ch is CollisionShape3D:
			shapes += 1
	_check(shapes == 2, "2 body collision shapes (%d)" % shapes)

	# --- weakpoints
	var wps: Array = b.get_weakpoint_areas()
	var mult_ok: bool = wps.size() == 2
	for a: Area3D in wps:
		mult_ok = mult_ok and is_equal_approx(float(a.get_meta(&"weakpoint_multiplier", 0.0)), 2.0)
	_check(mult_ok, "2 weakpoints, multiplier 2.0 (%d)" % wps.size())
	b.shield = 0.0
	var h0: float = b.hp
	b.apply_damage(100.0, b.global_position, null, &"kinetic", false)
	var body_d: float = h0 - b.hp
	var h1: float = b.hp
	if wps.size() > 0:
		b.apply_weakpoint_damage(100.0, wps[0], (wps[0] as Area3D).global_position, null, &"kinetic")
	var wp_d: float = h1 - b.hp
	_check(body_d > 0.0 and is_equal_approx(wp_d, body_d * 2.0), "weakpoint hit x2 (body %.1f wp %.1f)" % [body_d, wp_d])
	b.heal(1000.0)
	b.shield = b.max_shield

	# --- Two-minute warning not active yet
	_check(not b.is_enraged(), "not enraged at start")

	# --- Hammer slam
	player.global_position = Vector3(0, 0, -6)
	await _frames(4)
	player.reset()
	b.start_hammer_slam()
	_check(b.get_attack_state() == GJ.ATK_HAMMER_WINDUP and b.ai_state == 4, "hammer telegraph state (TELEGRAPH)")
	await _frames(_secs(1.5))
	_check(player.damage_taken > 0.0 and player.types.has(&"thermite"), "hammer slam damages player (%.1f)" % player.damage_taken)
	_check(player.knock.length() > 1.0, "hammer knocks player back")
	player.global_position = Vector3(0, 2.2, -6)   # airborne: jump the shockwave
	player.reset()
	b.start_hammer_slam()
	await _frames(_secs(1.5))
	_check(not player.types.has(&"thermite"), "jumping over the shockwave avoids hammer damage (%.1f)" % player.damage_taken)

	# --- Bull charge
	player.global_position = b.global_position + Vector3(0, -b.global_position.y, -20)
	await _frames(4)
	player.reset()
	b.start_bull_charge()
	_check(b.get_attack_state() == GJ.ATK_CHARGE_WINDUP, "charge windup state")
	var saw_charging: bool = false
	var top_speed: float = 0.0
	for i in _secs(2.6):
		await physics_frame
		if b.get_attack_state() == GJ.ATK_CHARGING:
			saw_charging = true
			top_speed = maxf(top_speed, Vector2(b.velocity.x, b.velocity.z).length())
		if player.types.has(&"kinetic"):
			break
	_check(saw_charging and top_speed > 13.0, "bull charge at ~15 m/s (%.1f)" % top_speed)
	_check(player.types.has(&"kinetic") and player.knock.length() > 5.0, "charge rams + knocks back player (%.1f dmg)" % player.damage_taken)
	await _frames(_secs(1.0))

	# --- Stagger rules
	_check(not b.apply_stagger(2.0, true) and not b.is_staggered(), "unstaggerable normally (even with bypass flag)")
	b.apply_brittle_frozen(2.0)
	b.start_hammer_slam()
	_check(b.apply_stagger(1.0) and b.is_staggered(), "staggerable while BRITTLE")
	_check(b.get_attack_state() == GJ.ATK_NONE, "stagger cancels the attack in progress (%d)" % b.get_attack_state())
	b.clear_brittle_frozen()
	b.stagger_timer = 0.0
	# weak EMP: no stun, meter only
	b.apply_emp(0.5, 10.0, null)
	_check(not b.is_emp_stunned() and not b.is_emp_overloaded() and b.get_emp_meter() > 0.0, "weak EMP fills meter, no stun (%.1f)" % b.get_emp_meter())
	b.apply_emp(3.5, 95.0, null)   # Short-Circuit class
	_check(b.is_emp_overloaded() and b.is_emp_stunned(), "heavy EMP -> EMP OVERLOAD stun")
	_check(b.is_staggered(), "EMP overload staggers")
	await _frames(1)
	_check(b.apply_stagger(1.0), "stagger accepted during EMP overload")
	_check(not b.apply_emp_overload(4.0), "overload refused while active/cooldown")
	await _frames(_secs(5.3))
	_check(not b.is_emp_overloaded(), "overload expires")

	# --- Phase 2: adds via EnemyService, mortar, laser
	player.global_position = b.global_position + Vector3(0, -b.global_position.y, -16)
	var adds0: int = int(svc.call(&"alive_count", &"delivery_bot"))
	b.debug_set_phase(2)
	await _frames(1)
	_check(int(b.net_phase) == 2, "debug_set_phase(2) -> phase 2")
	var adds_ok: bool = false
	for i in _secs(2.0):
		await physics_frame
		if int(svc.call(&"alive_count", &"delivery_bot")) > adds0:
			adds_ok = true
			break
	_check(adds_ok and b.get_adds_spawned_total() > 0, "phase 2 summons delivery_bot adds through EnemyService (%d -> %d)" % [adds0, int(svc.call(&"alive_count", &"delivery_bot"))])
	await _frames(_secs(0.8))
	var proj: Node = world.get_node_or_null("EnemyProjectiles")
	b.start_slag_mortar_barrage()
	_check(b.get_attack_state() == GJ.ATK_MORTAR, "slag mortar state")
	var shells_seen: int = 0
	for i in _secs(2.0):
		await physics_frame
		if proj != null and proj.has_method(&"active_shot_count"):
			shells_seen = maxi(shells_seen, int(proj.call(&"active_shot_count")))
	_check(shells_seen >= 3, "slag mortar fires >= 3 telegraphed shells (%d)" % shells_seen)
	await _frames(_secs(1.5))
	player.global_position = b.global_position + Vector3(0, -b.global_position.y, 0) + (-b.global_transform.basis.z).normalized() * 14.0
	player.global_position.y = 0.0
	await _frames(2)
	player.reset()
	b.start_eye_laser_sweep()
	_check(b.get_attack_state() == GJ.ATK_LASER_CHARGE, "eye laser charge (telegraph)")
	var beam_seen: bool = false
	for i in _secs(3.5):
		await physics_frame
		var beam: Node3D = b.get_node_or_null("EyeLaserBeam")
		if beam != null and beam.visible:
			beam_seen = true
		if player.types.has(&"plasma") and beam_seen:
			break
	_check(beam_seen, "eye laser beam visible during sweep")
	_check(player.types.has(&"plasma"), "eye laser sweep burns player (%.1f)" % player.damage_taken)

	# --- Phase 3 overdrive
	b.debug_set_phase(3)
	await _frames(2)
	_check(int(b.net_phase) == 3 and b.is_overdrive_active(), "phase 3 -> THERMAL OVERDRIVE")
	_check((int(b.net_aux) & GJ.AUX_OVERDRIVE) != 0, "overdrive replicated in net_aux")

	# --- Enrage: Two-Minute Warning at 600 s
	b.fight_time = 599.0
	await _frames(2)
	_check(not b.is_enraged(), "no enrage before 600 s")
	b.fight_time = 600.0
	await _frames(2)
	_check(b.is_enraged() and (int(b.net_aux) & GJ.AUX_ENRAGE) != 0, "TWO-MINUTE WARNING enrage at fight_time >= 600")
	_check(b.get_jumbotron_text() == "TWO-MINUTE WARNING", "Jumbotron shows TWO-MINUTE WARNING (%s)" % b.get_jumbotron_text())

	# --- Jumbotron IU FAN CAM on player_downed
	if bus != null and bus.has_signal(&"player_downed"):
		bus.emit_signal(&"player_downed", 7)
		await _frames(1)
		_check(b.get_jumbotron_text() == "IU FAN CAM", "Jumbotron shows IU FAN CAM on player_downed (%s)" % b.get_jumbotron_text())
	else:
		_check(false, "EventBus.player_downed available")

	# --- Death
	_kills.clear()
	_defeated.clear()
	var bid: StringName = b.get_registry_id()
	b.apply_damage(999999.0, b.global_position, player, &"kinetic", false)
	await _frames(3)
	var mine: Array = _kills.filter(func(k: Array) -> bool: return StringName(k[0]) == bid)
	_check(b.is_dead and mine.size() == 1 and int(mine[0][3]) == 1500, "death emits enemy_killed once with bounty 1500 (%s)" % str(mine))
	_check(_defeated.count(bid) == 1, "boss_defeated emitted once (%s)" % str(_defeated))

	# --- Legacy shim
	var legacy: Node = (load("res://entities/enemies/PeteOmegaBoss.tscn") as PackedScene).instantiate()
	world.add_child(legacy)
	legacy.global_position = Vector3(60, 0.5, 60)
	await _frames(3)
	var lshapes: int = 0
	for ch: Node in legacy.get_children():
		if ch is CollisionShape3D:
			lshapes += 1
	_check(legacy.has_method(&"start_hammer_slam") and is_equal_approx(float(legacy.max_hp), 4200.0) and legacy.get_weakpoint_areas().size() == 2, "PeteOmegaBoss.tscn -> Juggernaut shim works")
	_check(lshapes == 2, "legacy tscn keeps its 2 collision shapes, no duplicates (%d)" % lshapes)
	_check(not legacy.apply_stagger(1.0), "legacy shim unstaggerable")
	legacy.queue_free()
	await _frames(2)

	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
