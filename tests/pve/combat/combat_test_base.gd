extends SceneTree
## Shared harness for Combat & Life headless tests (not a test itself: no "test_" prefix).
## Tests extend this file by path:  extends "res://tests/pve/combat/combat_test_base.gd"
## and override _run() (async). Run a test with:
##   .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/combat/test_x.gd

const PLAYER_SCENE_PATH := "res://entities/player/Player.tscn"
const ALIVE := 0
const DOWNED := 1
const DEAD := 2
const LIFE_NAMES := ["ALIVE", "DOWNED", "DEAD"]

var hard_timeout_sec: float = 20.0
var _fails: int = 0
var _passes: int = 0
var _start_ms: int = 0
var _finished: bool = false
var _world: Node3D = null
## signal name -> Array of arg arrays
var sig_log: Dictionary = {}
var _warned_no_advance: bool = false


func _initialize() -> void:
	_start_ms = Time.get_ticks_msec()
	_boot.call_deferred()


func _process(_delta: float) -> bool:
	if not _finished and float(Time.get_ticks_msec() - _start_ms) / 1000.0 > hard_timeout_sec:
		_finished = true
		Engine.time_scale = 1.0
		print("FAIL: hard timeout after %.0f s (test hung or waited too long)" % hard_timeout_sec)
		print("RESULT: %d passed, %d failed (timeout)" % [_passes, _fails + 1])
		quit(1)
	return false


func _boot() -> void:
	_world = Node3D.new()
	_world.name = "CombatTestWorld"
	root.add_child(_world)
	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(200, 1, 200)
	cs.shape = box
	floor_body.add_child(cs)
	floor_body.position = Vector3(0, -0.5, 0)
	_world.add_child(floor_body)
	_connect_eventbus()
	await physics_frames(2)
	await _run()
	finish()


## Override in tests.
func _run() -> void:
	pass


func finish() -> void:
	if _finished:
		return
	_finished = true
	Engine.time_scale = 1.0
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)


# ---------------------------------------------------------------- assertions
func check(cond: bool, label: String) -> bool:
	if cond:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)
	return cond


func info(msg: String) -> void:
	print("INFO: ", msg)


func approx(a: float, b: float, tol: float = 0.05) -> bool:
	return absf(a - b) <= tol


# ---------------------------------------------------------------- scene helpers
func physics_frames(n: int) -> void:
	for i in n:
		await physics_frame


func spawn_player(node_name: String, pos: Vector3) -> Node:
	var packed: PackedScene = load(PLAYER_SCENE_PATH)
	if packed == null:
		check(false, "load %s" % PLAYER_SCENE_PATH)
		return null
	var p: Node = packed.instantiate()
	p.name = node_name
	if p is Node3D:
		(p as Node3D).position = pos
	_world.add_child(p)
	await physics_frames(6)
	return p


func despawn(p: Node) -> void:
	if is_instance_valid(p):
		p.queue_free()
	await physics_frames(3)


func gv(p: Node, prop: String, def: Variant = null) -> Variant:
	if not is_instance_valid(p):
		return def
	var v: Variant = p.get(prop)
	return def if v == null else v


func life(p: Node) -> int:
	return int(gv(p, "life_state", -1))


func life_name(p: Node) -> String:
	var l := life(p)
	return LIFE_NAMES[l] if l >= 0 and l < 3 else "?(%d)" % l


func has_m(p: Node, m: String) -> bool:
	return is_instance_valid(p) and p.has_method(m)


func method_arg_count(p: Object, m: String) -> int:
	for d in p.get_method_list():
		if String(d.name) == m:
			return (d.args as Array).size()
	return -1


## New-order damage: apply_damage(amount, dmg_type, source, hit_pos)
func dmg(p: Node, amount: float, dmg_type: StringName = &"kinetic") -> float:
	if not has_m(p, "apply_damage"):
		check(false, "player has apply_damage()")
		return 0.0
	var r: Variant = p.call("apply_damage", amount, dmg_type, null, Vector3.ZERO)
	return float(r) if (r is float or r is int) else 0.0


func state_str(p: Node) -> String:
	return "life=%s hp=%s shield=%s bleed=%s downs=%s self_rev=%s/%s invuln=%s rev_prog=%s revivers=%s" % [
		life_name(p), gv(p, "hp"), gv(p, "shield"), gv(p, "bleed_left"), gv(p, "downs_this_sector"),
		gv(p, "self_reviving"), gv(p, "self_revives_left"), gv(p, "invuln_left"),
		gv(p, "revive_progress"), gv(p, "revivers")]


## Advance life timers by `seconds` on every given player. Uses the host debug hook
## `debug_advance_life(seconds)` if present; otherwise waits real (time-scaled) time.
func advance(players: Array, seconds: float) -> void:
	var all_have := true
	for p in players:
		if not has_m(p, "debug_advance_life"):
			all_have = false
	if all_have and not players.is_empty():
		# Step in small slices so per-tick logic (revive accumulation, transitions) behaves like real time.
		# NOTE: the controller's debug_advance_life advances life rules for ALL players, so call it
		# on ONE player only (calling per player would multiply elapsed time).
		var remaining := seconds
		while remaining > 0.0001:
			var step := minf(0.25, remaining)
			for p in players:
				if is_instance_valid(p):
					p.call("debug_advance_life", step)
					break
			remaining -= step
			await physics_frame
		await physics_frames(2)
		return
	if not _warned_no_advance:
		_warned_no_advance = true
		info("debug_advance_life() missing; falling back to real time at Engine.time_scale=10")
	Engine.time_scale = 10.0
	await create_timer(seconds).timeout
	Engine.time_scale = 1.0
	await physics_frames(2)


# ---------------------------------------------------------------- EventBus
func eventbus() -> Node:
	return root.get_node_or_null("EventBus")


func _connect_eventbus() -> void:
	var eb := eventbus()
	if eb == null:
		info("EventBus autoload missing")
		return
	for s in ["player_downed", "player_revived", "player_died", "player_respawned", "squad_wiped",
			"player_hurt", "local_player_ready", "player_spawned", "player_health_changed", "player_damaged"]:
		if not eb.has_signal(s):
			continue
		var argc := 0
		for d in eb.get_signal_list():
			if String(d.name) == s:
				argc = (d.args as Array).size()
		sig_log[s] = []
		var cb: Callable
		match argc:
			0: cb = func() -> void: _rec(s, [])
			1: cb = func(a: Variant) -> void: _rec(s, [a])
			2: cb = func(a: Variant, b: Variant) -> void: _rec(s, [a, b])
			3: cb = func(a: Variant, b: Variant, c: Variant) -> void: _rec(s, [a, b, c])
			_: cb = func(a: Variant, b: Variant, c: Variant, d: Variant) -> void: _rec(s, [a, b, c, d])
		eb.connect(s, cb)


func _rec(s: String, args: Array) -> void:
	(sig_log[s] as Array).append(args)


func has_sig(s: String) -> bool:
	return sig_log.has(s)


func sig_count(s: String, first_arg: Variant = null) -> int:
	if not sig_log.has(s):
		return -1
	if first_arg == null:
		return (sig_log[s] as Array).size()
	var n := 0
	for a in sig_log[s]:
		if not (a as Array).is_empty() and a[0] == first_arg:
			n += 1
	return n


func clear_sigs() -> void:
	for k in sig_log.keys():
		sig_log[k] = []


## If the signal exists, assert it fired `expected` times (optionally for first arg); otherwise INFO.
func check_sig(s: String, expected: int, label: String, first_arg: Variant = null) -> void:
	if not has_sig(s):
		info("EventBus.%s missing; skipped: %s" % [s, label])
		return
	var n := sig_count(s, first_arg)
	check(n == expected, "%s (EventBus.%s count=%d, expected %d)" % [label, s, n, expected])


func check_sig_at_least(s: String, expected: int, label: String, first_arg: Variant = null) -> void:
	if not has_sig(s):
		info("EventBus.%s missing; skipped: %s" % [s, label])
		return
	var n := sig_count(s, first_arg)
	check(n >= expected, "%s (EventBus.%s count=%d, expected >= %d)" % [label, s, n, expected])


func require_api(p: Node, methods: Array) -> bool:
	var ok := true
	if not is_instance_valid(p) or not ("life_state" in p):
		check(false, "player exposes life_state")
		ok = false
	for m in methods:
		if not has_m(p, m):
			check(false, "player API has %s()" % m)
			ok = false
	return ok
