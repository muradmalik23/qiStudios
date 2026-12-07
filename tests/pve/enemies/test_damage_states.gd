extends SceneTree
## Headless test: generic damage states driven from the (replicated) hp ratio on every peer.
##  <=60% hp: level 1 (spark bursts + eye flicker), <=30%: level 2 (heavier sparks, heavy smoke, limp/jitter on visual).
##  Kit "DamageRig" is found / lazily created; bosses get bigger + extra rigs; heal / death clean up the offsets.
##  Client path: _net_client_tick (non-authority branch) drives the same states from hp alone.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_damage_states.gd

const U = preload("res://tests/pve/enemies/eb_test_util.gd")

var _fails: int = 0


class StubBoss extends "res://entities/bosses/BossBase.gd":
	func _init() -> void:
		super._init()
		enemy_type = &"stub_boss_dmg"
		max_hp = 4000.0
		max_shield = 0.0
		phase_thresholds = []

	func _boss_tick(_delta: float, _target: Node3D) -> void:
		velocity = Vector3.ZERO


class StubEnemy extends "res://entities/enemies/EnemyBase.gd":
	func _init() -> void:
		enemy_type = &"stub_dmg"
		max_hp = 100.0
		max_shield = 0.0
		move_speed = 0.0

	func _ready() -> void:
		super._ready()
		if visual_root == null:
			visual_root = Node3D.new()
			visual_root.name = "Visual"
			add_child(visual_root)
		var eye := MeshInstance3D.new()
		eye.name = "EyeL"
		eye.mesh = SphereMesh.new()
		visual_root.add_child(eye)


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	call_deferred("_run")


func _secs(s: float) -> void:
	var n: int = int(ceil(s * float(Engine.physics_ticks_per_second)))
	for i in n:
		await physics_frame


func _set_ratio(e: Node, r: float) -> void:
	e.set(&"shield", 0.0)
	e.set(&"hp", float(e.get(&"max_hp")) * r)


func _run() -> void:
	var world: Node3D = U.make_world(root)
	var player := U.FakePlayer.new()
	player.name = "7"
	world.add_child(player)
	player.global_position = Vector3(0, 0, 0)
	var svc: Node = U.mount(world)
	await _secs(0.05)

	# --- real robot (ta_bot) on the host path
	var e: Node = svc.call(&"spawn_enemy", &"ta_bot", Vector3(0, 0.5, -15), {"force": true}) if svc != null else null
	_check(e != null, "spawned ta_bot")
	if e == null:
		_finish()
		return
	await _secs(0.4)
	_check(int(e.call(&"get_damage_fx_level")) == 0, "full hp -> level 0")
	_set_ratio(e, 0.4)
	await _secs(0.4)
	_check(int(e.call(&"get_damage_fx_level")) == 1, "40%% hp -> level 1 (%d)" % int(e.call(&"get_damage_fx_level")))
	_check(e.find_child("DamageRig", true, false) != null, "DamageRig present (robot-attached or lazily created)")
	_check(e.find_child("EBDamageSparks", true, false) != null, "spark burst node created lazily")
	_set_ratio(e, 0.2)
	await _secs(0.4)
	_check(int(e.call(&"get_damage_fx_level")) == 2, "20%% hp -> level 2")
	var hs: Node = e.find_child("EBHeavySmoke", true, false)
	_check(hs is GPUParticles3D and (hs as GPUParticles3D).emitting, "heavy low-hp smoke column emitting at level 2")
	_set_ratio(e, 0.55)
	await _secs(0.4)
	_check(int(e.call(&"get_damage_fx_level")) == 1, "55% hp -> level 1 (thresholds match kit 0.6/0.3)")
	_check(hs is GPUParticles3D and not (hs as GPUParticles3D).emitting, "heavy smoke stops above 30%")
	_set_ratio(e, 0.2)
	await _secs(0.4)
	var vr: Node3D = e.get(&"visual_root") as Node3D
	if vr != null:
		var seen: Dictionary = {}
		for i in 12:
			await physics_frame
			seen[str(vr.position.snapped(Vector3.ONE * 0.0005))] = true
		_check(seen.size() > 3, "limp/jitter moves the visual at level 2 (%d distinct offsets)" % seen.size())
	_set_ratio(e, 1.0)
	await _secs(0.4)
	_check(int(e.call(&"get_damage_fx_level")) == 0, "healed -> level 0")
	_check((e.get(&"_eb_dmg_jitter") as Vector3) == Vector3.ZERO, "jitter offset removed after heal")

	# --- eye flicker on a stub with an "Eye" node
	var s := StubEnemy.new()
	world.add_child(s)
	s.global_position = Vector3(6, 0.5, -6)
	await _secs(0.1)
	_set_ratio(s, 0.4)
	var eye: Node3D = s.find_child("EyeL", true, false) as Node3D
	var hidden_seen: bool = false
	for i in int(3.0 * Engine.physics_ticks_per_second):
		await physics_frame
		if eye != null and not eye.visible:
			hidden_seen = true
			break
	_check(hidden_seen, "emissive eye flickers below 50%")
	_set_ratio(s, 0.0)
	s.call(&"apply_damage", 10.0, Vector3.ZERO, null, &"kinetic", false)
	await _secs(0.3)
	_check(eye != null and eye.visible, "eye restored on death")

	# --- boss: bigger, extra rigs
	var b := StubBoss.new()
	b.apply_spawn_data({"x": {"arena_center": Vector3(20, 0, 20), "arena_radius": 20.0}})
	world.add_child(b)
	b.global_position = Vector3(20, 0.5, 20)
	await _secs(0.1)
	_set_ratio(b, 0.2)
	await _secs(0.4)
	var rigs: Array = b.get(&"_eb_dmg_rigs")
	_check(int(b.call(&"get_damage_fx_level")) == 2, "boss 20%% -> level 2")
	_check(rigs.size() >= 3, "boss gets extra damage rigs (%d)" % rigs.size())

	# --- client path: non-authority tick derives the state from hp alone
	var c := StubEnemy.new()
	world.add_child(c)
	c.global_position = Vector3(-6, 0.5, -6)
	await _secs(0.05)
	c.set_physics_process(false)   # no host AI tick; drive the client branch directly
	_set_ratio(c, 0.2)
	for i in 30:
		c.call(&"_net_client_tick", 1.0 / 60.0)
	_check(int(c.call(&"get_damage_fx_level")) == 2, "client tick derives level 2 from replicated hp")
	_finish()


func _finish() -> void:
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
