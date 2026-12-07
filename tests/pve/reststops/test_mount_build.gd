extends SceneTree
## Mount: builds every stops.json stop under World/Systems/RestStops/Stops/<id> in a minimal fake world
## (Node3D + Players), deterministic names, parts + groups + map-marker meta, services, idempotent re-mount,
## deferred post-mount (callbox placement), live frames without script errors, storefront culling,
## standalone Blue-Light respawn beacon + Knoy Garage armor/ammo bay.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/reststops/test_mount_build.gd

const Mount := preload("res://gameplay/mounts/reststop_mount.gd")

const FAKE_PLAYER_SRC := """extends Node3D
var peer_id: int = 1
var display_name: String = "P"
var hp: float = 100.0
var max_hp: float = 100.0
var shield: float = 0.0
var max_shield: float = 100.0
var boiler_bucks: int = 0
var life_state: int = 0
var ammo_refills: int = 0
var respawned: int = 0
func heal(a: float, overheal: float = 0.0) -> void:
	hp = minf(max_hp + overheal, hp + a)
func add_shield(a: float) -> void:
	shield = minf(max_shield, shield + a)
func add_boiler_bucks(d: int) -> void:
	boiler_bucks += d
func is_alive() -> bool:
	return life_state == 0
func is_dead() -> bool:
	return life_state == 2
func is_local() -> bool:
	return peer_id == 1
func respawn_at(xf: Transform3D) -> void:
	global_transform = xf
	life_state = 0
	hp = max_hp
	respawned += 1
func refill_ammo(_f: float = 1.0) -> void:
	ammo_refills += 1
"""

const PARTS: Array = ["Storefront", "OccupationNode", "SafeZone", "HealStation", "Clerk", "Workbench", "BusStop", "Respawn", "MapIcon"]

var fails: int = 0
var _match_node: Node = null


func _initialize() -> void:
	_run.call_deferred()


func check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS: " + msg)
	else:
		fails += 1
		print("FAIL: " + msg)


func make_player(players_root: Node, peer: int, pos: Vector3) -> Node3D:
	var scr := GDScript.new()
	scr.source_code = FAKE_PLAYER_SRC
	scr.reload()
	var p := Node3D.new()
	p.set_script(scr)
	p.name = str(peer)
	p.set("peer_id", peer)
	p.add_to_group(&"player")
	players_root.add_child(p)
	p.global_position = pos
	return p


func _run() -> void:
	_match_node = root.get_node_or_null("Match")
	if _match_node != null:
		root.remove_child(_match_node)
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var players := Node3D.new()
	players.name = "Players"
	world.add_child(players)
	var p1: Node3D = make_player(players, 1, Vector3.ZERO)
	var p2: Node3D = make_player(players, 2, Vector3(50, 0, 50))

	var expected: Array = []
	for d: Variant in Mount.load_stop_list():
		if d is Dictionary:
			expected.append(str((d as Dictionary).get("id", "")))
	check(expected.size() >= 6, "stop list loaded (%d stops)" % expected.size())

	var t0: int = Time.get_ticks_msec()
	var sys: Node = Mount.mount(world)
	var mount_ms: int = Time.get_ticks_msec() - t0
	print("INFO: mount took %d ms" % mount_ms)
	check(sys != null and sys.get_path() == NodePath("/root/World/Systems/RestStops"), "system at World/Systems/RestStops")
	if sys == null:
		_finish()
		return
	check(sys.is_in_group(&"rest_stop_system"), "system in group rest_stop_system")
	for svc: String in ["ShopService", "PerkService", "HungerDirector", "CityBus", "Stops"]:
		check(sys.get_node_or_null(svc) != null, "service node %s" % svc)
	var stops: Array = sys.call(&"get_stops")
	check(stops.size() == expected.size(), "all %d stops built (got %d)" % [expected.size(), stops.size()])
	var missing: PackedStringArray = []
	var bad_parts: PackedStringArray = []
	var bad_meta: PackedStringArray = []
	var methods: Dictionary = {}
	var positions: Array = []
	for sid: String in expected:
		var s: Node3D = world.get_node_or_null("Systems/RestStops/Stops/" + sid)
		if s == null:
			missing.append(sid)
			continue
		for part: String in PARTS:
			if s.get_node_or_null(part) == null:
				bad_parts.append("%s/%s" % [sid, part])
		var mm: Variant = s.get_meta(&"map_marker", null)
		if not (s.is_in_group(&"map_marker") and mm is Dictionary and str(mm.get("kind", "")) == "rest_stop" \
				and str(mm.get("stop_id", "")) == sid and mm.has("label") and mm.has("color") and mm.has("state")):
			bad_meta.append(sid)
		var m: String = str(s.get_meta(&"placement", "?"))
		methods[m] = int(methods.get(m, 0)) + 1
		positions.append(s.global_position)
	check(missing.is_empty(), "every stop node exists by id %s" % str(missing))
	check(bad_parts.is_empty(), "every stop has all parts %s" % str(bad_parts))
	check(bad_meta.is_empty(), "map_marker group + meta on every stop %s" % str(bad_meta))
	print("INFO: placement methods ", methods)
	var spread: float = 0.0
	for pos: Vector3 in positions:
		spread = maxf(spread, (pos as Vector3).distance_to(positions[0]))
	check(spread > 200.0, "stops are spread across campus (max %.0f m from first)" % spread)
	var ford: Node3D = sys.call(&"get_stop", "ford")
	if ford != null:
		var d: Dictionary = sys.call(&"get_stop_data", "ford")
		var ent: Variant = d.get("entrance_xz", null)
		if ent is Array:
			check(Vector2(ford.global_position.x, ford.global_position.z).distance_to(Vector2(float(ent[0]), float(ent[1]))) < 0.5, "ford placed at its entrance_xz")
		var fwd: Vector3 = ford.global_transform.basis.z
		var expect_n: Vector2 = Vector2(sin(deg_to_rad(float(d.get("facing_deg", 0.0)))), cos(deg_to_rad(float(d.get("facing_deg", 0.0)))))
		check(Vector2(fwd.x, fwd.z).normalized().dot(expect_n) > 0.99, "ford local +Z = facing_deg outward normal")
	check(sys.get_tree().get_nodes_in_group(&"rest_stop").size() == stops.size(), "every stop in group rest_stop")
	check(sys.get_tree().get_nodes_in_group(&"respawn_point").size() == stops.size(), "every stop has a respawn_point marker")

	# idempotent
	var sys2: Node = Mount.mount(world)
	check(sys2 == sys and (sys.call(&"get_stops") as Array).size() == expected.size(), "second mount is a no-op")

	# Let real frames run (physics + process + deferred post-mount) to catch runtime errors.
	sys.process_mode = Node.PROCESS_MODE_INHERIT
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.global_position = ford.global_position + Vector3(0, 5, 20) if ford != null else Vector3.ZERO
	cam.current = true
	for i: int in 90:
		await physics_frame
	var callboxes: int = sys.get_tree().get_nodes_in_group(&"callboxes").size() + sys.get_tree().get_nodes_in_group(&"blue_light_callboxes").size()
	print("INFO: callboxes in tree: %d" % callboxes)
	var cbroot: Node = sys.get_node_or_null("Callboxes")
	var cb_names: PackedStringArray = []
	if cbroot != null:
		for c: Node in cbroot.get_children():
			cb_names.append(str(c.name))
	print("INFO: RestStops/Callboxes: %s" % ", ".join(cb_names))
	check(cb_names.size() > 0 and cb_names[0].begins_with("RS_Callbox_"), "mount placed Blue-Light callboxes synchronously under RestStops/Callboxes/RS_Callbox_NN")
	# #11: a second fresh mount (other peer) - even in a world that already has its own callboxes - yields the same paths.
	var world_b := Node3D.new()
	world_b.name = "WorldB"
	root.add_child(world_b)
	var cb_pre_scene: PackedScene = load("res://entities/interactables/BlueLightCallbox.tscn")
	if cb_pre_scene != null:
		var pre: Node3D = cb_pre_scene.instantiate()
		pre.name = "WorldOwnCallbox"
		world_b.add_child(pre)
	var sys_b: Node = Mount.mount(world_b)
	var names_b: PackedStringArray = []
	if sys_b != null and sys_b.get_node_or_null("Callboxes") != null:
		sys_b.process_mode = Node.PROCESS_MODE_DISABLED
		for c: Node in sys_b.get_node("Callboxes").get_children():
			names_b.append(str(c.name))
	check(names_b == cb_names, "callbox node names deterministic across mounts and independent of world callboxes (%s)" % ", ".join(names_b))
	world_b.free()
	# #20: respawn fallback when nothing is captured.
	if not bool(sys.call(&"has_respawn_point")):
		var sxf: Transform3D = sys.call(&"get_respawn_transform", Vector3.ZERO)
		check(Vector2(sxf.origin.x, sxf.origin.z).distance_to(Vector2(0, 10)) < 0.01, "no captured stop -> Bell Tower spawn fallback (%s)" % str(sxf.origin))
	else:
		print("INFO: a stop starts captured; fallback spawn check skipped")
	if ford != null:
		check(not bool(ford.call(&"is_culled")), "storefront near camera is visible")
	var far_culled: int = 0
	for s: Node3D in sys.call(&"get_stops"):
		if s.global_position.distance_to(cam.global_position) > 320.0 and bool(s.call(&"is_culled")):
			far_culled += 1
	check(far_culled > 0, "storefronts > 300 m from camera are culled (%d)" % far_culled)
	check(not bool(sys.call(&"is_point_safe", Vector3(99999, 0, 99999))), "is_point_safe false far away")

	# --- Blue-Light respawn beacon, standalone ---
	var cb_scene: PackedScene = load("res://entities/interactables/BlueLightCallbox.tscn")
	check(cb_scene != null, "BlueLightCallbox.tscn loads")
	if cb_scene != null:
		var cb: Node3D = cb_scene.instantiate()
		world.add_child(cb)
		cb.global_position = Vector3(3000, 0, 3000)
		cb.process_mode = Node.PROCESS_MODE_DISABLED
		p1.global_position = cb.global_position + Vector3(1, 0, 0)
		p1.set("boiler_bucks", 1000)
		var r: Dictionary = cb.call(&"host_begin", 1)
		check(not bool(r["ok"]), "callbox refuses with nobody dead (%s)" % str(r["text"]))
		p2.set("life_state", 2)
		r = cb.call(&"host_begin", 1)
		check(bool(r["ok"]), "callbox channel starts")
		cb.call(&"host_tick", 2.0)
		check(int(p2.get("respawned")) == 0, "not respawned before 2.5 s")
		cb.call(&"host_tick", 0.6)
		check(int(p2.get("respawned")) == 1 and int(p1.get("boiler_bucks")) == 250, "callbox respawned teammate for 750 BB")
		check(p2.global_position.distance_to(cb.global_position) < 5.0, "respawned next to the callbox")
		check(float(cb.call(&"get_cooldown_remaining")) > 89.0, "90 s callbox cooldown")
		cb.call(&"host_tick", 91.0)
		p2.set("life_state", 2)
		p1.set("boiler_bucks", 1000)
		r = cb.call(&"host_begin", 1)
		p1.global_position = cb.global_position + Vector3(8, 0, 0)
		cb.call(&"host_tick", 0.2)
		check(not bool(cb.get("is_channeling")), "callbox channel cancels when payer walks away")
		check(str(cb.call(&"get_interaction_prompt")).contains("750"), "callbox prompt mentions 750 BB")
		p2.set("life_state", 0)

	# --- Knoy garage bay ---
	var bay_scene: PackedScene = load("res://entities/interactables/KnoyGarageBay.tscn")
	check(bay_scene != null, "KnoyGarageBay.tscn loads")
	if bay_scene != null:
		var bay: Node3D = bay_scene.instantiate()
		world.add_child(bay)
		bay.global_position = Vector3(-3000, 0, -3000)
		p1.global_position = bay.call(&"_kiosk_pos")
		p1.set("shield", 0.0)
		var refills: int = int(p1.get("ammo_refills"))
		var r2: Dictionary = bay.call(&"host_use", 1)
		check(bool(r2.get("ok", false)) and float(p1.get("shield")) >= 99.9 and int(p1.get("ammo_refills")) == refills + 1, "garage bay: shield to max + ammo refill (%s)" % str(r2.get("text", "")))
		r2 = bay.call(&"host_use", 1)
		check(not bool(r2.get("ok", false)), "garage bay per-player cooldown")
		bay.call(&"debug_advance", 61.0)
		r2 = bay.call(&"host_use", 1)
		check(bool(r2.get("ok", false)), "garage bay ready after 60 s")
	_finish()


func _finish() -> void:
	if _match_node != null:
		root.add_child(_match_node)   # re-attach the real autoload; engine frees it at exit
	var w: Node = root.get_node_or_null("World")
	if w != null:
		w.free()
	print("RESULT: %s (%d failures)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(1 if fails > 0 else 0)
