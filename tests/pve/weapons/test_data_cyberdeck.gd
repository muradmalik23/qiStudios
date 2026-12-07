extends SceneTree
## A-data: CyberDeckAbility refactor. RAM state is per player on the node, GameState is an optional
## mirror, quickhacks are host-authoritative (offline = host), and input is local-deck only.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_data_cyberdeck.gd

const DECK_PATH := "res://entities/player/CyberDeckAbility.gd"

var _fails := 0
var _checks := 0
var _skips := 0


func _ck(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		print("FAIL: ", msg)


func _near(a, b, eps := 0.01) -> bool:
	return absf(float(a) - float(b)) < eps


func _make_script(src: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = src
	var err := s.reload()
	if err != OK:
		push_error("dummy script failed to compile: %d" % err)
	return s


var _hack_target_script: GDScript
var _emp_target_script: GDScript


func _new_target(script: GDScript, pos: Vector3) -> Node3D:
	var t := Node3D.new()
	t.set_script(script)
	root.add_child(t)
	t.global_position = pos
	return t


func _new_deck(use_gs: bool, gs_override: Node = null) -> Node3D:
	var deck: Node3D = (load(DECK_PATH) as GDScript).new()
	deck.use_game_state = use_gs
	deck.game_state_override = gs_override
	root.add_child(deck)
	deck.global_position = Vector3.ZERO
	return deck


func _initialize() -> void:
	# root is not inside the tree yet during _initialize; run once the main loop has started.
	_run.call_deferred()


func _run() -> void:
	_hack_target_script = _make_script("extends Node3D\nvar calls: Array = []\nfunc apply_quickhack(hack_id, source, params):\n\tcalls.append([hack_id, source, params])\n\treturn true\n")
	_emp_target_script = _make_script("extends Node3D\nvar emp_calls: Array = []\nfunc apply_emp(stun, dmg, src):\n\temp_calls.append([stun, dmg, src])\n")
	_ck(load(DECK_PATH) != null, "CyberDeckAbility.gd loads")

	# --- A: no GameState at all (standalone node state)
	var deck: Node3D = _new_deck(false)
	_ck(deck.is_local_deck(), "offline deck is local")
	_ck(deck.get_owner_peer() == 1, "offline owner peer 1")
	var rs: Dictionary = deck.get_ram_state()
	for k in ["current", "max", "regen_per_sec", "visor_active", "selected_quickhack"]:
		_ck(rs.has(k), "ram state key %s" % k)
	_ck(_near(rs["current"], 8.0) and _near(rs["max"], 8.0), "start RAM 8/8 (got %s/%s)" % [rs["current"], rs["max"]])
	var tgt: Node3D = _new_target(_hack_target_script, Vector3(0, 0, -5))
	var ok: bool = deck.execute_quickhack(&"hack_short_circuit", tgt)
	_ck(ok, "offline short-circuit executes")
	_ck(tgt.calls.size() == 1, "target.apply_quickhack called once (got %d)" % tgt.calls.size())
	if tgt.calls.size() == 1:
		_ck(tgt.calls[0][0] == &"hack_short_circuit" and _near(tgt.calls[0][2].get("damage", 0), 95.0), "hack id + damage 95 params")
	_ck(_near(deck.get_ram_state()["current"], 6.0), "RAM 8 -> 6 after 2-cost hack (got %s)" % deck.get_ram_state()["current"])
	deck.execute_quickhack(&"hack_short_circuit", tgt)
	deck.execute_quickhack(&"hack_short_circuit", tgt)
	deck.execute_quickhack(&"hack_short_circuit", tgt)
	_ck(tgt.calls.size() == 4 and deck.get_ram_state()["current"] < 0.01, "4 hacks drain 8 RAM")
	_ck(not deck.execute_quickhack(&"hack_short_circuit", tgt), "no RAM -> rejected")
	_ck(tgt.calls.size() == 4, "rejected hack does not reach target")
	deck.add_weakpoint_kill_ram()
	_ck(_near(deck.get_ram_state()["current"], 1.5), "weakpoint kill +1.5 RAM")
	_ck(_near(deck.upgrade_max_ram(2.0), 10.0), "upgrade_max_ram -> 10")
	var far: Node3D = _new_target(_hack_target_script, Vector3(0, 0, -200))
	deck.add_weakpoint_kill_ram()
	_ck(not deck.execute_quickhack(&"hack_short_circuit", far) and far.calls.is_empty(), "out of range rejected")
	_ck(not deck.execute_quickhack(&"nope", tgt), "unknown hack rejected")
	_ck(not deck.execute_quickhack(null), "null arg rejected")
	# regen on the node
	var before: float = deck.get_ram_state()["current"]
	deck._step_ram_regen(1.0)
	_ck(_near(deck.get_ram_state()["current"], before + 0.85), "node regen +0.85/s (got %s from %s)" % [deck.get_ram_state()["current"], before])
	# selection / visor
	_ck(deck.select_quickhack(&"hack_optic_blind"), "select optic blind")
	_ck(deck.get_selected_quickhack() == &"hack_optic_blind", "selected optic blind")
	_ck(deck.toggle_visor(true) and deck.is_visor_active(), "visor on")
	_ck(not deck.toggle_visor(false), "visor off")
	# input gate: remote copies ignore input entirely
	deck.set_local_controlled(false)
	_ck(not deck.is_local_deck(), "set_local_controlled(false)")
	var ram_pre: float = deck.get_ram_state()["current"]
	var ev := InputEventAction.new()
	ev.action = &"hack_visor"
	ev.pressed = true
	deck._unhandled_input(ev)
	_ck(not deck.is_visor_active(), "remote deck ignores hack_visor input")
	_ck(_near(deck.get_ram_state()["current"], ram_pre), "remote deck input changes nothing")
	deck.set_local_controlled(true)

	# --- B: GameState present but lacking every field/method -> no crash, node state used
	var bare := Node.new()
	bare.name = "BareGameState"
	root.add_child(bare)
	var deck_b: Node3D = _new_deck(true, bare)
	var tgt_b: Node3D = _new_target(_hack_target_script, Vector3(3, 0, -3))
	_ck(deck_b.execute_quickhack(&"hack_iff_frenzy", tgt_b), "bare GameState: IFF frenzy executes (treated unlocked)")
	_ck(_near(deck_b.get_ram_state()["current"], 4.0), "bare GameState: RAM 8 -> 4 on node")
	deck_b._step_ram_regen(0.5)
	deck_b.toggle_visor()
	deck_b.select_quickhack(&"hack_can_hijack")
	deck_b.cycle_quickhack(1)
	deck_b.upgrade_max_ram(2.0)
	deck_b.add_weakpoint_kill_ram()
	_ck(_near(deck_b.get_ram_state()["max"], 10.0), "bare GameState: max upgraded on node")

	# --- C: fallback target without apply_quickhack (apply_emp)
	var emp_t: Node3D = _new_target(_emp_target_script, Vector3(-2, 0, -4))
	_ck(deck_b.execute_quickhack(&"hack_short_circuit", emp_t), "apply_emp fallback accepted")
	_ck(emp_t.emp_calls.size() == 1 and _near(emp_t.emp_calls[0][0], 3.5) and _near(emp_t.emp_calls[0][1], 95.0), "apply_emp(3.5, 95)")

	# --- D: GameState mirror (local deck only). Uses /root/GameState when the autoload is present,
	#     otherwise instantiates autoload/GameState.gd as an override so the checks always run.
	#     If neither works the group is reported as SKIPPED and the test does NOT pass.
	var gs: Node = root.get_node_or_null("GameState")
	if gs == null and ResourceLoader.exists("res://autoload/GameState.gd"):
		var gss: Variant = load("res://autoload/GameState.gd")
		if gss is GDScript and (gss as GDScript).can_instantiate():
			gs = (gss as GDScript).new() as Node
			if gs != null:
				gs.name = "GameStateTest"
				root.add_child(gs)
	if gs != null and ("cyber_ram" in gs) and gs.has_method("set_cyber_ram"):
		gs.set("max_cyber_ram", 8.0)
		gs.call("set_cyber_ram", 8.0)
		if gs.has_method("unlock_quickhack"):
			gs.call("unlock_quickhack", &"hack_short_circuit")
		var deck_d: Node3D = _new_deck(true, gs)
		var tgt_d: Node3D = _new_target(_hack_target_script, Vector3(0, 0, -6))
		_ck(deck_d.execute_quickhack(&"hack_short_circuit", tgt_d), "with GameState: executes")
		_ck(_near(float(gs.get("cyber_ram")), 6.0) and _near(deck_d.get_ram_state()["current"], 6.0), "GameState mirror 8 -> 6 (gs %s, deck %s)" % [gs.get("cyber_ram"), deck_d.get_ram_state()["current"]])
		gs.call("set_cyber_ram", 3.0)
		_ck(_near(deck_d.get_ram_state()["current"], 3.0), "external GameState change adopted by local deck")
		deck_d.set_local_controlled(false)
		gs.call("set_cyber_ram", 7.0)
		deck_d.add_weakpoint_kill_ram()
		_ck(_near(float(gs.get("cyber_ram")), 7.0), "remote deck never writes GameState mirror")
		print("INFO: GameState mirror checks ran (%s)" % gs.name)
	else:
		_skips += 1
		print("SKIP: GameState unavailable; mirror checks did not run (not counted as a pass)")

	# --- E: host-side validation of remote quickhack requests (adversarial review P0-4)
	await _run_host_validation()

	if _fails == 0 and _skips == 0:
		print("PASS: test_data_cyberdeck (%d checks)" % _checks)
		quit(0)
	elif _fails == 0:
		print("INCOMPLETE: test_data_cyberdeck %d checks passed but %d check group(s) SKIPPED" % [_checks, _skips])
		quit(1)
	else:
		print("FAIL: test_data_cyberdeck %d/%d checks failed (%d skipped groups)" % [_fails, _checks, _skips])
		quit(1)


func _run_host_validation() -> void:
	var locked_gs: Node = Node.new()
	locked_gs.set_script(_make_script("extends Node\nfunc has_quickhack(h):\n\treturn h != &\"hack_iff_frenzy\"\n"))
	locked_gs.name = "LockedGameState"
	root.add_child(locked_gs)
	var deck: Node3D = _new_deck(true, locked_gs)
	var enemy_script: GDScript = _make_script("extends Node3D\nvar calls: Array = []\nvar accept := true\nfunc _ready():\n\tadd_to_group(&\"enemies\")\nfunc apply_quickhack(hack_id, source, params):\n\tcalls.append(hack_id)\n\treturn accept\n")
	var mate_script: GDScript = _make_script("extends Node3D\nvar calls: Array = []\nfunc _ready():\n\tadd_to_group(&\"player\")\nfunc apply_quickhack(hack_id, source, params):\n\tcalls.append(hack_id)\n\treturn true\n")
	var origin := Vector3.ZERO
	var enemy: Node3D = _new_target(enemy_script, Vector3(0, 0, -6))
	var side: Node3D = _new_target(enemy_script, Vector3(6, 0, 0))
	await physics_frame
	await physics_frame
	_ck(deck._host_validate_quickhack(&"hack_short_circuit", enemy, origin), "host: unlocked hack on visible enemy accepted")
	_ck(not deck._host_validate_quickhack(&"hack_iff_frenzy", enemy, origin), "host: LOCKED hack rejected")
	_ck(not deck._host_validate_quickhack(&"nope", enemy, origin), "host: unknown hack rejected")
	_ck(not deck._host_validate_quickhack(&"hack_short_circuit", null, origin), "host: null target rejected")
	# teammate / player targets
	var mate: Node3D = _new_target(mate_script, Vector3(0, 0, -4))
	_ck(not deck._host_validate_quickhack(&"hack_short_circuit", mate, origin), "host: teammate (player group) target rejected")
	_ck(not deck._apply_quickhack_to_target(mate, &"hack_short_circuit", {}), "apply refuses player-group target")
	_ck(mate.calls.is_empty(), "teammate never receives the quickhack")
	var emp_mate: Node3D = _new_target(_emp_target_script, Vector3(0, 0, -4))
	emp_mate.add_to_group(&"player")
	_ck(not deck._apply_quickhack_to_target(emp_mate, &"hack_short_circuit", {"damage": 95.0}), "apply_emp fallback refuses player")
	_ck(emp_mate.emp_calls.is_empty(), "player apply_emp never called")
	var plain: Node3D = Node3D.new()
	root.add_child(plain)
	plain.global_position = Vector3(0, 0, -3)
	_ck(not deck._host_validate_quickhack(&"hack_short_circuit", plain, origin), "host: non-hackable node rejected")
	var far_e: Node3D = _new_target(enemy_script, Vector3(0, 0, -120))
	_ck(not deck._host_validate_quickhack(&"hack_short_circuit", far_e, origin), "host: out-of-range enemy rejected")
	# line of sight: a layer-1 wall between the owner and the enemy
	var wall := StaticBody3D.new()
	wall.collision_layer = 1
	wall.collision_mask = 0
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(6, 6, 0.5)
	cs.shape = box
	wall.add_child(cs)
	root.add_child(wall)
	wall.global_position = Vector3(0, 1, -3)
	await physics_frame
	await physics_frame
	_ck(not deck._host_validate_quickhack(&"hack_short_circuit", enemy, origin), "host: enemy behind a layer-1 wall rejected (no LOS)")
	_ck(deck._host_validate_quickhack(&"hack_short_circuit", side, origin), "host: enemy with clear LOS still accepted with the wall present")
	wall.collision_layer = 1 << 3
	await physics_frame
	await physics_frame
	_ck(deck._host_validate_quickhack(&"hack_short_circuit", enemy, origin), "host: non-layer-1 blocker does not break LOS")
	wall.queue_free()
	# RAM reserved before apply, refunded when the target rejects
	var ram0: float = deck.get_ram_state()["current"]
	var refuser: Node3D = _new_target(enemy_script, Vector3(0, 0, -5))
	refuser.accept = false
	_ck(not deck.execute_quickhack(&"hack_short_circuit", refuser), "target rejecting the hack -> execute false")
	_ck(_near(deck.get_ram_state()["current"], ram0), "rejected hack refunds reserved RAM (%s vs %s)" % [deck.get_ram_state()["current"], ram0])
	# Fallback damage goes through WeaponContext.deal_damage
	var dmg_script: GDScript = _make_script("extends Node3D\nvar hp := 300.0\nvar hits: Array = []\nfunc _ready():\n\tadd_to_group(&\"enemies\")\nfunc is_alive():\n\treturn hp > 0.0\nfunc apply_damage(amount, pos, src, type, wp):\n\thits.append([amount, type])\n\thp -= amount\n\treturn amount\n")
	var dmg_t: Node3D = _new_target(dmg_script, Vector3(1, 0, -5))
	_ck(deck.execute_quickhack(&"hack_short_circuit", dmg_t), "fallback apply_damage target accepted")
	_ck(dmg_t.hits.size() == 1 and _near(dmg_t.hits[0][0], 95.0) and dmg_t.hits[0][1] == &"emp", "fallback deals 95 emp via deal_damage (hits %s)" % [dmg_t.hits])

