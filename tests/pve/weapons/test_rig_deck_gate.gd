extends SceneTree
## CyberDeckAbility host gate for REMOTE quickhack requests (LAN probe finding, lead-approved option a).
## The host's copy of a remote player's deck always has hacking_enabled=false (PlayerController enables it only for
## the local player), so _rpc_request_quickhack now gates on _host_owner_can_hack(): owner valid + in tree, alive,
## not downed, can_use_weapons(), not in a vehicle. The host's OWN deck keeps its local hacking_enabled.

const DECK_PATH := "res://entities/player/CyberDeckAbility.gd"

var _checks := 0
var _fails := 0


func _ck(c: bool, msg: String) -> void:
	_checks += 1
	if c:
		print("PASS: " + msg)
	else:
		_fails += 1
		print("FAIL: " + msg)


func _make_script(src: String) -> GDScript:
	var s := GDScript.new()
	s.source_code = src
	s.reload()
	return s


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var owner_src := "extends Node3D\nvar peer_id := 2\nvar alive := true\nvar downed := false\nvar weapons := true\nvar vehicle := false\n" \
		+ "func get_peer_id():\n\treturn peer_id\nfunc is_alive():\n\treturn alive\nfunc is_downed():\n\treturn downed\n" \
		+ "func can_use_weapons():\n\treturn weapons\nfunc is_in_vehicle():\n\treturn vehicle\n"
	var owner_script := _make_script(owner_src)
	var remote: Node3D = Node3D.new()
	remote.set_script(owner_script)
	remote.name = "2"
	root.add_child(remote)
	var deck: Node3D = (load(DECK_PATH) as GDScript).new()
	deck.use_game_state = false
	remote.add_child(deck)
	deck.setup(remote, null)
	await physics_frame
	_ck(deck.has_method(&"_host_owner_can_hack"), "deck has _host_owner_can_hack")
	_ck(deck.get_owner_peer() == 2, "owner peer resolves to 2 (remote)")

	# Remote owner: the copy's local hacking_enabled must NOT matter (always false on the host copy).
	deck.set("hacking_enabled", false)
	_ck(bool(deck._host_owner_can_hack()), "remote owner ALIVE: accepted even though the host copy's hacking_enabled=false")
	remote.set("alive", false)
	_ck(not bool(deck._host_owner_can_hack()), "remote owner dead/not alive: rejected")
	remote.set("alive", true)
	remote.set("downed", true)
	_ck(not bool(deck._host_owner_can_hack()), "remote owner DOWNED: rejected")
	remote.set("downed", false)
	remote.set("weapons", false)
	_ck(not bool(deck._host_owner_can_hack()), "remote owner can_use_weapons()=false (driving/carrying/reviving): rejected")
	remote.set("weapons", true)
	remote.set("vehicle", true)
	_ck(not bool(deck._host_owner_can_hack()), "remote owner in a vehicle: rejected")
	remote.set("vehicle", false)
	_ck(bool(deck._host_owner_can_hack()), "remote owner restored: accepted again")

	# Owner node gone -> rejected.
	var lone: Node3D = (load(DECK_PATH) as GDScript).new()
	lone.use_game_state = false
	root.add_child(lone)
	await physics_frame
	_ck(not bool(lone._host_owner_can_hack()), "no owner player: rejected")

	# Host's OWN deck (owner peer == my peer, 1 offline): keeps the local hacking_enabled gate.
	var mine: Node3D = Node3D.new()
	mine.set_script(owner_script)
	mine.set("peer_id", 1)
	mine.name = "1"
	root.add_child(mine)
	var mdeck: Node3D = (load(DECK_PATH) as GDScript).new()
	mdeck.use_game_state = false
	mine.add_child(mdeck)
	mdeck.setup(mine, null)
	await physics_frame
	mdeck.set("hacking_enabled", false)
	_ck(not bool(mdeck._host_owner_can_hack()), "host-owned deck with hacking_enabled=false: rejected (local gate kept)")
	mdeck.set("hacking_enabled", true)
	_ck(bool(mdeck._host_owner_can_hack()), "host-owned deck with hacking_enabled=true: accepted")

	print("SUMMARY: %d passed, %d failed" % [_checks - _fails, _fails])
	quit(0 if _fails == 0 else 1)
