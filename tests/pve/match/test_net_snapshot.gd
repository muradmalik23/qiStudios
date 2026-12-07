extends SceneTree
## Host -> client state sync without a network: the host's build_snapshot()/tick payload is round-tripped
## through var_to_bytes/bytes_to_var (the same Variant encoding RPCs use; objects are rejected) and fed to
## a second Match instance forced into the client role with its own world.
##   Godot --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_net_snapshot.gd

const Kit := preload("res://tests/pve/match/fakes/MatchTestKit.gd")
const FakeWorld := preload("res://tests/pve/match/fakes/FakeWorld.gd")

var kit: Kit
var host: Node
var client: Node
var cworld: Node3D
var client_states: Array = []
var client_results: Array = []
var max_snapshot_bytes: int = 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	await process_frame
	kit = Kit.new(self)
	host = kit.setup(2, &"full", 31337, {"skip_intro": true, "force_fallback_boss": true, "force_fallback_extract": true})
	kit.mount()
	kit.run(0.5)
	client = load("res://autoload/Match.gd").new()
	client.name = "MatchClient"
	root.add_child(client)
	client.set(&"manual_clock", true)
	client.set(&"debug_force_role", 2)
	client.set(&"auto_return_to_lobby", false)
	client.state_changed.connect(func(s: StringName) -> void: client_states.append(String(s)))
	client.results_ready.connect(func(r: Dictionary) -> void: client_results.append(r))
	# Snapshot that arrives before the client world exists is kept and applied on mount.
	_wire_snapshot()
	kit.check(StringName(str(client.get(&"state"))) == &"lobby", "client without a world defers the snapshot")
	cworld = FakeWorld.new()
	cworld.name = "ClientWorld"
	root.add_child(cworld)
	client.call(&"mount_world", cworld)
	_compare("after mount (pending snapshot)")
	var croot: Node = cworld.get_node_or_null("Systems/Match")
	kit.check(croot != null, "client World/Systems/Match created")
	var hroot: Node = kit.world.get_node_or_null("Systems/Match")
	if croot != null and hroot != null:
		for c: Node in hroot.get_children():
			if String(c.name).begins_with("Sector_"):
				kit.check(croot.get_node_or_null(NodePath(c.name)) != null, "client has %s (same node name)" % c.name)
				var ho: Array = c.get_children().map(func(x: Node) -> String: return String(x.name))
				var co: Array = croot.get_node(NodePath(c.name)).get_children().map(func(x: Node) -> String: return String(x.name)) if croot.get_node_or_null(NodePath(c.name)) != null else []
				kit.check(ho == co, "%s child names match host %s vs client %s" % [c.name, str(ho), str(co)])
		kit.check(croot.get_node_or_null("WaveDirector") == null, "client has no WaveDirector (host only)")
	kit.check(client.get(&"economy") == null, "client has no Economy (host only)")
	# Steps on the client never drive the state machine.
	client.call(&"step", 5.0)
	kit.check(StringName(str(client.get(&"state"))) == &"sector", "client step() does not advance state")

	# Objective progress via the 5 Hz tick.
	host.call(&"debug_complete_objective")
	kit.run(0.2)
	var ao: Node = host.call(&"get_active_objective")
	if ao != null:
		ao.call(&"set_progress", 0.4)
	_wire_tick()
	_compare("after tick (1 objective done, 40% on the next)")
	var cobj: Array = client.call(&"get_objectives")
	var done_n: int = 0
	for o: Dictionary in cobj:
		if bool(o.get("done", false)):
			done_n += 1
	kit.check(done_n == 1, "client sees 1 objective done (got %d)" % done_n)
	kit.check(absf(float(client.call(&"get_objective_progress")) - 0.4) < 0.01, "client objective progress 0.4 (got %.2f)" % float(client.call(&"get_objective_progress")))

	# Tick with a structural change is ignored (the reliable snapshot carries it).
	kit.complete_sector()
	_wire_tick()
	kit.check(StringName(str(client.get(&"phase"))) == &"active", "tick ignored across a structural change (client phase still active)")
	_wire_snapshot()
	_compare("breather")
	kit.check(client.call(&"get_phase") == &"breather", "client get_phase() breather")
	var bl0: float = float(client.call(&"get_breather_time_left"))
	client.call(&"step", 10.0)
	kit.check(absf(float(client.call(&"get_breather_time_left")) - (bl0 - 10.0)) < 0.01, "client breather countdown runs locally")

	# March the host to the mid boss.
	var guard: int = 0
	while not (kit.state() == &"boss" and kit.phase() == &"active") and guard < 100:
		guard += 1
		if kit.phase() == &"breather":
			host.call(&"debug_vote_skip", 1)
			host.call(&"debug_vote_skip", 2)
			kit.run(0.2)
		else:
			kit.complete_sector()
	kit.run(1.0)
	_wire_snapshot()
	_compare("mid boss")
	var hb: Dictionary = host.call(&"get_boss_arena_info")
	var cb: Dictionary = client.call(&"get_boss_arena_info")
	kit.check(str(hb.get("boss_id")) == str(cb.get("boss_id")) and str(cb.get("boss_id")) != "", "client boss info %s == host %s" % [cb.get("boss_id"), hb.get("boss_id")])
	kit.check(str(client.call(&"get_objective_text")) != "", "client boss objective text: %s" % client.call(&"get_objective_text"))

	# Finish: kill bosses, sectors, fallback extract -> results.
	guard = 0
	while not (kit.state() in [&"extract", &"results", &"failed"]) and guard < 200:
		guard += 1
		var stp: Dictionary = host.call(&"get_current_step")
		if kit.phase() == &"breather":
			host.call(&"debug_vote_skip", 1)
			host.call(&"debug_vote_skip", 2)
			kit.run(0.2)
		elif StringName(str(stp.get("kind"))) == &"boss":
			kit.emit(&"boss_defeated", [StringName(str(stp.get("id")))])
			kit.run(0.3)
		else:
			kit.complete_sector()
	_wire_snapshot()
	_compare("extract")
	kit.check(client.call(&"get_extraction_pos") is Vector3, "client get_extraction_pos()")
	kit.run(61.0)
	kit.check(kit.state() == &"results", "host reached results")
	_wire_snapshot()
	_compare("results")
	kit.check(client_results.size() == 1, "client results_ready emitted once (got %d)" % client_results.size())
	var cres: Dictionary = client.call(&"get_results")
	kit.check(str(cres.get("outcome")) == "victory", "client results outcome victory")
	kit.check(str(cres) == str(host.call(&"get_results")), "client results equal host results")
	_wire_snapshot()
	kit.check(client_results.size() == 1, "repeated snapshot does not re-emit results_ready")
	kit.info("client state_changed sequence: %s" % str(client_states))
	kit.check(client_states == ["sector", "boss", "extract", "results"] or client_states == ["sector", "boss", "sector", "boss", "extract", "results"],
		"client state sequence %s" % str(client_states))
	kit.info("largest snapshot: %d bytes" % max_snapshot_bytes)
	kit.check(max_snapshot_bytes < 60000, "snapshot under 60 KB (%d)" % max_snapshot_bytes)
	print("test_net_snapshot: %d checks passed, %d failed" % [kit.passes, kit.fails])
	if kit.fails == 0:
		print("PASS: test_net_snapshot")
	quit(1 if kit.fails > 0 else 0)


func _wire(d: Dictionary) -> Dictionary:
	var b: PackedByteArray = var_to_bytes(d)   # rejects Objects: snapshot must be pure data
	max_snapshot_bytes = maxi(max_snapshot_bytes, b.size())
	var back: Variant = bytes_to_var(b)
	kit.check(back is Dictionary, "payload survives Variant encoding (%d bytes)" % b.size())
	return back if back is Dictionary else {}


func _wire_snapshot() -> void:
	var snap: Dictionary = host.call(&"build_snapshot")
	_assert_no_objects(snap, "snapshot")
	client.call(&"apply_snapshot", _wire(snap))


func _wire_tick() -> void:
	var t: Dictionary = host.call(&"_tick_payload")
	_assert_no_objects(t, "tick")
	client.call(&"apply_tick", _wire(t))


func _assert_no_objects(v: Variant, path: String) -> void:
	if v is Object:
		kit.check(false, "Object in net payload at %s" % path)
	elif v is Dictionary:
		for k: Variant in (v as Dictionary).keys():
			_assert_no_objects(v[k], "%s.%s" % [path, k])
	elif v is Array:
		for i: int in (v as Array).size():
			_assert_no_objects(v[i], "%s[%d]" % [path, i])


func _compare(label: String) -> void:
	for k: StringName in [&"state", &"phase", &"step_index", &"mode", &"match_seed"]:
		kit.check(str(client.get(k)) == str(host.get(k)), "%s: %s client %s == host %s" % [label, k, client.get(k), host.get(k)])
	kit.check(str(client.get(&"route")) == str(host.get(&"route")), "%s: route equal" % label)
	for sid: StringName in [&"S1", &"S2", &"S3", &"S4", &"S5", &"S6", &"S7"]:
		var hs: StringName = host.call(&"get_sector_state", sid)
		var cs: StringName = client.call(&"get_sector_state", sid)
		if hs != cs:
			kit.check(false, "%s: sector %s client %s != host %s" % [label, sid, cs, hs])
	kit.check(client.call(&"get_current_sector_id") == host.call(&"get_current_sector_id"), "%s: current sector %s" % [label, client.call(&"get_current_sector_id")])
	kit.check(client.call(&"get_phase") == host.call(&"get_phase"), "%s: get_phase %s" % [label, client.call(&"get_phase")])
	var ho: Array = host.call(&"get_objectives")
	var co: Array = client.call(&"get_objectives")
	kit.check(ho.size() == co.size(), "%s: objective count %d == %d" % [label, co.size(), ho.size()])
	for i: int in mini(ho.size(), co.size()):
		var a: Dictionary = ho[i]
		var b: Dictionary = co[i]
		var same: bool = str(a.get("id")) == str(b.get("id")) and bool(a.get("done")) == bool(b.get("done")) \
			and absf(float(a.get("progress", 0.0)) - float(b.get("progress", 0.0))) < 0.01 and bool(a.get("active", false)) == bool(b.get("active", false))
		kit.check(same, "%s: objective %d client %s == host %s" % [label, i, str(b), str(a)])
	kit.check(str(client.call(&"get_objective_text")) == str(host.call(&"get_objective_text")), "%s: objective text '%s'" % [label, client.call(&"get_objective_text")])
	kit.check(client.call(&"get_hub_position") == host.call(&"get_hub_position"), "%s: hub position" % label)
	var hd: Array = host.call(&"get_sector_defs")
	var cd: Array = client.call(&"get_sector_defs")
	kit.check(str(hd) == str(cd), "%s: get_sector_defs equal (%d entries)" % [label, cd.size()])
	kit.check(bool(client.call(&"raids_allowed")) == bool(host.call(&"raids_allowed")), "%s: raids_allowed %s" % [label, client.call(&"raids_allowed")])
	for pid: int in [1, 2]:
		kit.check(int(client.call(&"get_bb", pid)) == int(host.call(&"get_bb", pid)), "%s: peer %d BB %d == %d" % [label, pid, client.call(&"get_bb", pid), host.call(&"get_bb", pid)])
