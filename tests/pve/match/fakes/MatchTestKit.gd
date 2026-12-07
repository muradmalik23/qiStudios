extends RefCounted
## Shared helpers for the Match state-machine tests (tests/pve/match/test_*.gd).

const FakeWorld := preload("res://tests/pve/match/fakes/FakeWorld.gd")
const FakeRestStops := preload("res://tests/pve/match/fakes/FakeRestStops.gd")
const FakeEnemyApi := preload("res://tests/pve/match/fakes/FakeEnemyApi.gd")
const MATCH_SCRIPT: String = "res://autoload/Match.gd"

var tree: SceneTree
var match_node: Node
var world: Node3D
var rss: Node
var api: Node
var players: Array = []
var fails: int = 0
var passes: int = 0
var log_lines: Array = []
var bus_counts: Dictionary = {}
var bus_log: Array = []


func _init(p_tree: SceneTree) -> void:
	tree = p_tree


func check(cond: bool, msg: String) -> bool:
	if cond:
		passes += 1
		print("  ok   ", msg)
	else:
		fails += 1
		print("FAIL: ", msg)
	return cond


func info(msg: String) -> void:
	print("  info ", msg)


func bus() -> Node:
	return tree.root.get_node_or_null(^"EventBus")


func emit(sig: StringName, args: Array) -> void:
	var b: Node = bus()
	if b != null and b.has_signal(sig):
		b.callv(&"emit_signal", [sig] + args)


## Records every Match-relevant EventBus emission (count + ordered log).
func watch_bus() -> void:
	var b: Node = bus()
	if b == null:
		return
	for sig: StringName in [&"match_state_changed", &"sector_state_changed", &"objective_changed", &"announcer_line",
			&"boss_spawned", &"boss_defeated", &"currency_changed", &"extraction_started", &"train_departed"]:
		if not b.has_signal(sig):
			continue
		var argc: int = 0
		for s: Dictionary in b.get_signal_list():
			if StringName(s["name"]) == sig:
				argc = (s["args"] as Array).size()
		var cb: Callable
		match argc:
			0: cb = func() -> void: _on_bus(sig, [])
			1: cb = func(a: Variant) -> void: _on_bus(sig, [a])
			2: cb = func(a: Variant, c: Variant) -> void: _on_bus(sig, [a, c])
			_: cb = func(a: Variant, c: Variant, d: Variant) -> void: _on_bus(sig, [a, c, d])
		b.connect(sig, cb)


func _on_bus(sig: StringName, args: Array) -> void:
	bus_counts[sig] = int(bus_counts.get(sig, 0)) + 1
	bus_log.append([sig, args])


## Fresh world + players + fakes; returns the Match node (the /root/Match autoload, else a new instance).
## Call `await kit.teardown_world()` first when re-using the kit (old players stay in group "player").
func setup(n_players: int, mode: StringName, seed_v: int, opts: Dictionary = {}) -> Node:
	match_node = tree.root.get_node_or_null(^"Match")
	if match_node == null or opts.get("own_instance", false):
		match_node = load(MATCH_SCRIPT).new()
		match_node.name = "MatchUnderTest"
		tree.root.add_child(match_node)
	var m: Node = match_node
	m.set(&"manual_clock", true)
	m.set(&"auto_return_to_lobby", false)
	m.set(&"debug_force_role", int(opts.get("role", 1)))
	m.set(&"verbose", bool(opts.get("verbose", false)))
	m.set(&"expected_players_override", n_players)
	m.set(&"skip_intro", bool(opts.get("skip_intro", false)))
	for k: String in ["force_fallback_waves", "force_fallback_economy", "force_fallback_sectors", "force_fallback_boss", "force_fallback_extract"]:
		m.set(StringName(k), bool(opts.get(k, k == "force_fallback_waves")))
	m.call(&"configure", mode, seed_v)
	world = FakeWorld.new()
	tree.root.add_child(world)
	rss = FakeRestStops.new()
	world.get_node("Systems").add_child(rss)
	api = FakeEnemyApi.new()
	world.add_child(api)
	api.set(&"parent_node", world.get_node("Enemies"))
	players.clear()
	for i: int in n_players:
		players.append(world.call(&"add_player", i + 1))
	return m


func mount() -> void:
	match_node.call(&"mount_world", world)


func teardown_world() -> void:
	# Unmount Match first so it drops refs/signals to world nodes before they are freed.
	if match_node != null and is_instance_valid(match_node) and match_node.has_method(&"_unmount"):
		match_node.call(&"_unmount")
	if world != null and is_instance_valid(world):
		world.queue_free()
		world = null
		await tree.process_frame
		await tree.process_frame


## Advances the Match clock in fixed steps (does not yield to the engine).
func run(seconds: float, dt: float = 0.1) -> void:
	var t: float = 0.0
	while t < seconds - 0.0001:
		match_node.call(&"step", dt)
		t += dt


## Steps until cond() is true or timeout; returns true if met.
func run_until(cond: Callable, timeout: float, dt: float = 0.1) -> bool:
	var t: float = 0.0
	while t < timeout:
		if bool(cond.call()):
			return true
		match_node.call(&"step", dt)
		t += dt
	return bool(cond.call())


func state() -> StringName:
	return StringName(str(match_node.get(&"state")))


func phase() -> StringName:
	return StringName(str(match_node.get(&"phase")))


func econ() -> Object:
	return match_node.get(&"economy")


func earned(peer: int) -> int:
	var e: Object = econ()
	if e == null or not e.has_method(&"get_stats"):
		return -1
	var s: Dictionary = e.call(&"get_stats", peer)
	return int(s.get(&"earned_total", s.get("earned_total", -1)))


func payouts() -> Dictionary:
	var e: Object = econ()
	if e != null:
		var s: Variant = e.get_script()
		if s is Script:
			var cm: Dictionary = (s as Script).get_script_constant_map()
			if cm.has("PAYOUTS"):
				return cm["PAYOUTS"]
		var v: Variant = e.get(&"PAYOUTS")
		if v is Dictionary:
			return v
	return {}


func payout(key: StringName) -> int:
	var p: Dictionary = payouts()
	return int(p.get(key, p.get(String(key), 0)))


## Expected per-kill BB using Economy's own static formula when available.
func kill_bb(type: StringName, bounty: int, weakpoint: bool, n_players: int) -> int:
	var e: Object = econ()
	var s: Variant = e.get_script() if e != null else null
	if s is Script and (s as Script).resource_path == "res://gameplay/match/Economy.gd":
		var base: int = int((s as Script).call(&"base_bounty", type, bounty))
		return int((s as Script).call(&"kill_reward", base, weakpoint, n_players))
	var sc: Script = load("res://gameplay/match/Scaling.gd")
	var base2: int = bounty if bounty > 0 else 20
	return maxi(1, roundi(float(base2) * (1.25 if weakpoint else 1.0) * float(sc.call(&"get_value", &"bb_per_kill", n_players)) * 0.25))


## Completes every objective of the current sector (one per tick, like play).
func complete_sector(max_seconds: float = 30.0) -> bool:
	var t: float = 0.0
	while t < max_seconds:
		if state() != &"sector" or phase() != &"active":
			return true
		match_node.call(&"debug_complete_objective")
		match_node.call(&"step", 0.1)
		t += 0.1
	return state() != &"sector" or phase() != &"active"


## Plays the current sector's real objectives like players would, without debug-completing them:
## stands everyone at the interact point / anchor, holds via Match.request_hold (peer 1, the offline
## host path) and Sector.on_interact_hold (other peers), walks onto squirrel cores, shoots barrel
## spawners via damage_spawner(), and clears fake enemies so hold zones are not contested.
## An objective still incomplete after `per_obj_sec` is force-completed and counted as forced.
## Returns {"driven": [type...], "forced": [type...], "done": bool}.
func drive_sector(per_obj_sec: float = 240.0, dt: float = 0.1) -> Dictionary:
	var out: Dictionary = {"driven": [], "forced": [], "done": false}
	var guard: int = 0
	while state() == &"sector" and phase() == &"active" and guard < 12:
		guard += 1
		var obj: Node = match_node.call(&"get_active_objective")
		if obj == null:
			match_node.call(&"step", dt)
			continue
		var typ: String = str(obj.get(&"objective_type")) if obj.get(&"objective_type") != null else str(obj.name)
		var t: float = 0.0
		var held: Dictionary = {}
		while t < per_obj_sec and is_instance_valid(obj) and not bool(obj.call(&"is_complete")):
			_drive_tick(obj, held)
			match_node.call(&"step", dt)
			t += dt
		if not is_instance_valid(obj):
			break
		if bool(obj.call(&"is_complete")):
			(out["driven"] as Array).append("%s(%.0fs)" % [typ, t])
		else:
			(out["forced"] as Array).append(typ)
			obj.call(&"complete")
		match_node.call(&"step", dt)
	out["done"] = state() != &"sector" or phase() != &"active"
	return out


func _drive_tick(obj: Node, held: Dictionary) -> void:
	_clear_fake_enemies()
	var typ: StringName = StringName(str(obj.get(&"objective_type")))
	var target: Vector3 = obj.call(&"get_spawn_focus") if obj.has_method(&"get_spawn_focus") else (obj as Node3D).global_position
	var pts: Variant = obj.call(&"get_interact_points") if obj.has_method(&"get_interact_points") else []
	if pts is Array and not (pts as Array).is_empty() and (pts as Array)[0] is Dictionary:
		var ip: Variant = (pts as Array)[0].get("pos", target)
		if ip is Vector3:
			target = ip
	if typ == &"squirrel_rescue" and obj.has_method(&"core_world_pos"):
		var col: Variant = obj.get(&"collected")
		if col is Array:
			for i: int in (col as Array).size():
				if not bool(col[i]):
					target = obj.call(&"core_world_pos", i)
					break
	if typ == &"fix_construction" and obj.has_method(&"damage_spawner"):
		var hp: Variant = obj.get(&"hp")
		if hp is Array:
			for i: int in (hp as Array).size():
				if float(hp[i]) > 0.0:
					obj.call(&"damage_spawner", i, 40.0)
					break
	for k: int in players.size():
		var p: Node3D = players[k]
		p.global_position = target + Vector3(0.6 * float(k), 0.0, 0.0)
	if pts is Array:
		var oid := StringName(str(obj.get(&"objective_id")))
		for e: Variant in pts:
			if not (e is Dictionary):
				continue
			var sub: int = int((e as Dictionary).get("sub_id", 0))
			var key: String = "%s/%d" % [oid, sub]
			if held.has(key):
				continue
			held[key] = true
			match_node.call(&"request_hold", oid, sub, true)
			var sec: Node = obj.get_parent()
			for k: int in range(1, players.size()):
				var pid: int = int(players[k].get(&"peer_id"))
				if sec != null and sec.has_method(&"on_interact_hold"):
					sec.call(&"on_interact_hold", pid, sub, true)
				else:
					obj.call(&"on_interact_hold", pid, sub, true)


func _clear_fake_enemies() -> void:
	for g: StringName in [&"enemies", &"enemy"]:
		for e: Node in tree.get_nodes_in_group(g):
			if world != null and is_instance_valid(world) and world.is_ancestor_of(e) and not e.is_queued_for_deletion():
				e.remove_from_group(g)
				e.queue_free()


## Call right before quit(). The Carillon final boss makes AudioDirector -> MusicDirector.set_boss_theme()
## call HailPurdueArrangement.prewarm(), which renders the finale cue on a *static* Thread. If the test
## quits before that render finishes, the Thread is destroyed while still running ("Thread object is
## being destroyed without its completion..." + MusicSynth script errors at exit) and the worker
## touches freed script instances -> intermittent 0xC0000005 at shutdown. Join (and drop) it first.
## Uses the Audio team's public static API only (clear_cache() = wait_to_finish + clear).
static func join_audio_threads() -> void:
	const HP_PATH := "res://audio/music/HailPurdueArrangement.gd"
	if not ResourceLoader.exists(HP_PATH):
		return
	var hp: Script = load(HP_PATH)
	if hp != null and hp.has_method(&"clear_cache"):
		hp.call(&"clear_cache")


func dump_log(path: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	for l: Variant in match_node.get(&"event_log"):
		f.store_line(str(l))
	f.close()
