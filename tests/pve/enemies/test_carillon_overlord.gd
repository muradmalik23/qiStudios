extends SceneTree
## Headless test for CARILLON OVERLORD (final boss): stats, spawn offset, P1 toll cadence + skipping-rope ring,
## bell weakpoint windows, P2 beat clock + on-beat bonus + spawn mult, P3 uproot/core/pillars/walk,
## P4 Last Bell heal on expiry, phase order 1->2->3->4, death signals + finale meta.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_carillon_overlord.gd

const CO = preload("res://entities/bosses/CarillonOverlord.gd")

var _fails: int = 0


class FakePlayer extends CharacterBody3D:
	var peer_id: int = 7
	var life_state: int = 0
	var damage_taken: float = 0.0
	var knock: Vector3 = Vector3.ZERO

	func _ready() -> void:
		add_to_group(&"player")
		add_to_group(&"player_alive")
		collision_layer = 2
		collision_mask = 0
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


## Wait `sec` seconds of the boss's own host clock (independent of physics tick rate).
func _boss_sec(b: Node, sec: float) -> void:
	var t0: float = float(b.get(&"_co_clock"))
	var guard: int = 0
	while float(b.get(&"_co_clock")) < t0 + sec and guard < 4000:
		await physics_frame
		guard += 1


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var fcs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(200, 1, 200)
	fcs.shape = fbox
	fcs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(fcs)
	world.add_child(floor_body)

	var kills: Array = []
	var defeats: Array = []
	var bus: Node = root.get_node_or_null("EventBus")
	if bus != null:
		bus.connect(&"enemy_killed", func(t: StringName, kp: int, _p: Vector3, bounty: int, _wp: bool) -> void: kills.append([t, kp, bounty]))
		bus.connect(&"boss_defeated", func(id: StringName) -> void: defeats.append(id))

	var grounded := FakePlayer.new()
	grounded.peer_id = 7
	world.add_child(grounded)
	grounded.global_position = Vector3(8, 0, 16)
	var airborne := FakePlayer.new()
	airborne.peer_id = 8
	world.add_child(airborne)
	airborne.global_position = Vector3(-8, 2.0, 16)

	var b = CO.new()
	b.adds_enabled = false
	b.toll_interval = 1.2
	b.bell_window_sec = 0.6
	b.apply_spawn_data({"x": {"arena_center": Vector3.ZERO, "arena_radius": 40.0}})
	_check(Vector2(b.position.x, b.position.z).length() >= 11.0, "spawn at tower centre is offset off the real Bell Tower (%s)" % str(b.position))
	world.add_child(b)
	b.global_position = Vector3(0, 0, 16)
	await _frames(2)

	# --- stats -----------------------------------------------------------------------------
	_check(b.is_boss and b.registry_id == &"carillon_overlord", "is boss, registry id carillon_overlord")
	_check(is_equal_approx(b.max_hp, 9000.0) and is_equal_approx(b.max_shield, 2000.0), "9000 HP / 2000 shield")
	_check(b.bounty_credits == 500, "bounty 500")
	_check(b.phase_count() == 4, "4 phases")
	_check(b.taunt_pool == &"boss_carillon", "taunt pool boss_carillon")
	_check(b.get_bell_areas().size() == 4 and b.get_core_area() != null, "4 bell weakpoints + core registered")
	_check(not b.bells_are_open() and not b.is_core_exposed(), "bells closed + core hidden at P1 start")
	_check(b.phases_entered == [1], "phase 1 entered at spawn (%s)" % str(b.phases_entered))

	# --- P1 toll + skipping-rope ring --------------------------------------------------------
	var guard: int = 0
	while b.toll_count < 1 and guard < 400:
		await physics_frame
		guard += 1
	_check(b.toll_count == 1, "P1 bell toll fired (frames=%d)" % guard)
	_check(b.bells_are_open(), "bells open right after toll")
	await _boss_sec(b, 0.5)   # ring 3 m + 15 m/s * 0.5 s = 10.5 m > 8 m
	_check(is_equal_approx(grounded.damage_taken, 50.0), "shock ring hits grounded player for 50 (%.1f)" % grounded.damage_taken)
	_check(is_equal_approx(airborne.damage_taken, 0.0), "airborne player jumps the rope (%.1f)" % airborne.damage_taken)
	guard = 0
	while b.bells_are_open() and guard < 120:
		await physics_frame
		guard += 1
	_check(not b.bells_are_open(), "bell window closes after bell_window_sec")
	guard = 0
	while b.toll_count < 3 and guard < 400:
		await physics_frame
		guard += 1
	var cad_ok: bool = b.toll_times.size() >= 3
	if cad_ok:
		for i in range(1, 3):
			if absf((b.toll_times[i] - b.toll_times[i - 1]) - 1.2) > 0.1:
				cad_ok = false
	_check(cad_ok, "toll cadence = toll_interval (%s)" % str(b.toll_times))

	# --- P1 damage rules (synchronous; shield drained first) ---------------------------------
	b.shield = 0.0
	var bell0: Area3D = b.get_bell_areas()[0]
	b._co_set_bells(true, 30.0)
	var d_open: float = b.apply_weakpoint_damage(100.0, bell0)
	b._co_set_bells(false)
	var d_closed: float = b.apply_weakpoint_damage(100.0, bell0)
	var d_body: float = b.apply_damage(100.0, Vector3.ZERO, null, &"kinetic", false)
	var d_core_hidden: float = b.apply_weakpoint_damage(100.0, b.get_core_area())
	_check(is_equal_approx(d_open, 200.0), "open bell takes 2.0x (%.1f)" % d_open)
	_check(is_equal_approx(d_closed, 35.0), "closed bell takes 0.35x (%.1f)" % d_closed)
	_check(is_equal_approx(d_body, 60.0), "P1 armored body takes 0.6x (%.1f)" % d_body)
	_check(is_equal_approx(d_core_hidden, 50.0), "hidden core takes 0.5x (%.1f)" % d_core_hidden)

	# --- P2 Hail Purdue Remix ----------------------------------------------------------------
	b.debug_set_phase(2)
	await _frames(2)
	b.shield = 0.0
	_check(b.net_phase == 2 and b.is_beat_active(), "P2 beat clock active")
	_check(is_equal_approx(b.get_beat_bpm(), 96.0), "BPM 96")
	_check(b.get_spawn_rate_mult() > 1.0, "spawn rate mult > 1 in P2 (%.2f)" % b.get_spawn_rate_mult())
	_check(((b.net_aux >> 8) & 0xFF) == 96, "BPM packed in net_aux")
	var p: float = b.get_beat_period()
	_check(b.is_on_beat(p * 3.0 + 0.1) and b.is_on_beat(p * 3.0 - 0.1) and not b.is_on_beat(p * 3.0 + 0.3), "is_on_beat window +-0.15 s")
	b._co_beat_clock = p * 4.0
	_check(is_equal_approx(b.get_beat_phase(), 0.0) or b.get_beat_phase() > 0.999, "beat phase 0 on the beat")
	var d_on: float = b.apply_damage(100.0, Vector3.ZERO, grounded, &"kinetic", false)
	var on_flag: bool = b.last_hit_on_beat
	var d_on_npc: float = b.apply_damage(100.0, Vector3.ZERO, null, &"kinetic", false)
	b._co_beat_clock = p * 4.5
	var d_off: float = b.apply_damage(100.0, Vector3.ZERO, grounded, &"kinetic", false)
	_check(is_equal_approx(d_on, 130.0) and on_flag, "player shot on the beat deals +30%% (%.1f)" % d_on)
	_check(is_equal_approx(d_off, 100.0) and not b.last_hit_on_beat, "off-beat shot deals 1.0x (%.1f)" % d_off)
	_check(is_equal_approx(d_on_npc, 100.0), "non-player source gets no beat bonus (%.1f)" % d_on_npc)
	var tc: int = b.toll_count
	b._co_beat_clock = p * 12.5
	await _boss_sec(b, p * 4.2)
	_check(b.toll_count == tc + 1, "P2 toll lands on beat 16 (%d -> %d)" % [tc, b.toll_count])
	_check(absf(fposmod(b._co_beat_clock, p * 16.0) - p * 0.7) < p * 0.3, "beat clock advanced past beat 16")

	# --- P3 uproot ---------------------------------------------------------------------------
	grounded.global_position = Vector3(26, 0, 22)
	airborne.global_position = Vector3(-30, 2.0, 30)
	b.debug_set_phase(3)
	await _frames(2)
	b.shield = 0.0
	_check(b.net_phase == 3 and b.is_uprooted() and not b.is_beat_active(), "P3 uprooted, beat off")
	_check(is_equal_approx(b.get_spawn_rate_mult(), 1.0), "spawn mult back to 1.0 outside P2")
	_check(b.is_core_exposed(), "AURELIUS core exposed")
	var d_core: float = b.apply_weakpoint_damage(100.0, b.get_core_area())
	_check(is_equal_approx(d_core, 300.0), "exposed core takes 3x (%.1f)" % d_core)
	b._co_uproot_lock = 0.0
	b._co_pillar_timer = 0.1
	var pos0: Vector3 = b.global_position
	var dmg0: float = grounded.damage_taken
	guard = 0
	while b.pillar_count < 1 and guard < 300:
		await physics_frame
		guard += 1
	await _frames(2)
	_check(b.pillar_count >= 1, "ground-slam pillar erupted (count=%d)" % b.pillar_count)
	_check(grounded.damage_taken - dmg0 >= 59.0, "pillar damaged the player under it (+%.1f)" % (grounded.damage_taken - dmg0))
	await _frames(60)
	var moved: float = Vector2(b.global_position.x - pos0.x, b.global_position.z - pos0.z).length()
	_check(moved > 0.5, "walking cyber-tower moves (%.2f m)" % moved)
	var dc: float = Vector2(b.global_position.x, b.global_position.z).length()
	_check(dc >= 10.0, "keeps clear of the real Bell Tower (%.1f m)" % dc)

	# --- P4 Last Bell ------------------------------------------------------------------------
	b.debug_set_phase(4)
	await _frames(2)
	b.shield = 0.0
	_check(b.net_phase == 4 and b.get_last_bell_remaining() > 55.0, "P4 Last Bell timer running (%.1f)" % b.get_last_bell_remaining())
	_check((b.net_aux & (1 << 27)) != 0, "Last Bell flag synced in net_aux")
	_check(b.phases_entered == [1, 2, 3, 4], "phases 1->2->3->4 each once (%s)" % str(b.phases_entered))
	var hp0: float = b.hp
	b._co_last_bell_left = 0.05
	await _frames(10)
	_check(b.last_bell_heals == 1, "Last Bell expiry heals once (%d)" % b.last_bell_heals)
	_check(absf((b.hp - hp0) - 1800.0) < 1.0, "heal = 20%% max HP (+%.1f)" % (b.hp - hp0))
	_check(b.get_last_bell_remaining() > 55.0, "Last Bell timer restarts (%.1f)" % b.get_last_bell_remaining())
	_check(b.net_phase == 4, "heal never reverts phase")

	# --- death -------------------------------------------------------------------------------
	b.apply_damage(999999.0, Vector3.ZERO, grounded, &"kinetic", false)
	await _frames(10)
	_check(b.is_dead, "boss dies")
	_check(kills.size() == 1 and kills[0][0] == &"carillon_overlord" and int(kills[0][2]) == 500, "enemy_killed once, bounty 500 (%s)" % str(kills))
	_check(defeats.size() == 1 and defeats[0] == &"carillon_overlord", "boss_defeated once (%s)" % str(defeats))
	_check(b.finale_triggered and b.has_meta(&"carillon_finale"), "finale flag + meta on boss")
	_check(root.has_meta(&"carillon_finale"), "finale meta on SceneTree root for Match")
	_check(not b.is_beat_active() and b.get_last_bell_remaining() < 0.0, "clocks stop on death")
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
