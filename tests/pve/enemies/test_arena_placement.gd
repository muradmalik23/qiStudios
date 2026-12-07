extends SceneTree
## Arena placement: boss arenas sit on open ground (not inside OSM building footprints), ground_at ignores roofs,
## landmark-point boss spawns (Match path: spawn_enemy at SectorDefs/MatchRoute points) are moved onto the arena.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_arena_placement.gd

const EnemyRegistry = preload("res://entities/enemies/EnemyRegistry.gd")
const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")
const OSM = preload("res://world/osm/OsmCampusLoader.gd")

const BOSSES: Array[StringName] = [&"hydra_pump", &"apollo_mech", &"gridiron_juggernaut", &"phantom_elliott",
	&"union_mainframe", &"carillon_overlord"]
const CORE_CLEAR_M: float = 25.0   # no building footprint within this distance of the arena centre

var _fails: int = 0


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


func _box(parent: Node, center: Vector3, size: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	parent.add_child(b)
	b.global_position = center
	return b


func _xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var enemies := Node3D.new()
	enemies.name = "Enemies"
	world.add_child(enemies)
	_box(world, Vector3(0, -0.5, -300), Vector3(2000, 1, 2000))
	MOUNT.mount(world)
	await _frames(2)
	var svc: Node = world.get_node_or_null("EnemyService")
	_check(svc != null, "EnemyService mounted")
	if svc == null:
		_finish()
		return

	# (a) arenas are on open ground
	for id: StringName in BOSSES:
		var ar: Dictionary = svc.call(&"get_arena", id)
		var c: Vector3 = ar.get("center", Vector3.ZERO)
		var sp: Vector3 = ar.get("spawn", c)
		_check(String(ar.get("source", "")) in ["arena_center", "poi.json:arena"], "%s arena source %s" % [id, ar.get("source")])
		_check(ar.has("yaw") and ar.has("spawn") and float(ar.get("radius", 0.0)) >= 30.0, "%s arena has spawn/yaw/radius>=30 (%s)" % [id, str(ar)])
		if id == &"carillon_overlord":
			_check(not OSM.is_point_inside_any_building(_xz(sp), 3.0), "carillon spawn %s is clear of buildings (3 m)" % str(sp))
		else:
			_check(not OSM.is_point_inside_any_building(_xz(c), CORE_CLEAR_M), "%s arena centre %s has no building within %.0f m" % [id, str(c), CORE_CLEAR_M])
		var lp: Variant = ar.get("landmark_pos", null)
		if lp is Vector3:
			_check(_xz(c).distance_to(_xz(lp)) < 160.0, "%s arena within 160 m of its landmark (%.1f m)" % [id, _xz(c).distance_to(_xz(lp))])

	# (b) ground_at skips roofs / decks and returns the lowest walkable surface near terrain height
	var p := Vector3(900.0, 0.0, 900.0)
	var th: float = svc.call(&"_terrain_height", p.x, p.z)
	if not is_finite(th):
		th = 0.0
	var gfloor := _box(world, Vector3(p.x, th - 1.5, p.z), Vector3(30, 1, 30))       # top at th-1
	var roof := _box(world, Vector3(p.x, th + 10.0, p.z), Vector3(20, 2, 20))        # roof slab
	var deck := _box(world, Vector3(p.x, th + 3.0, p.z), Vector3(10, 0.4, 10))       # canopy / deck at th+3
	await _frames(2)
	var g: Vector3 = svc.call(&"ground_at", Vector3(p.x, th + 30.0, p.z))
	_check(absf(g.y - (th - 1.0)) < 0.1, "ground_at under roof+deck returns floor y %.2f (got %.2f, terrain %.2f)" % [th - 1.0, g.y, th])
	var step := _box(world, Vector3(p.x + 12.0, th + 0.5, p.z), Vector3(2, 1, 2))    # plinth top at th+1 is walkable
	await _frames(2)
	var g2: Vector3 = svc.call(&"ground_at", Vector3(p.x + 12.0, 50.0, p.z))
	_check(absf(g2.y - (th + 1.0)) < 0.1, "ground_at accepts low plinth top %.2f (got %.2f)" % [th + 1.0, g2.y])
	for n: Node in [gfloor, roof, deck, step]:
		n.queue_free()
	await _frames(1)

	# (c) Match-style landmark spawn (inside Armstrong) is moved onto the arena
	var ap: Dictionary = svc.call(&"get_arena", &"apollo_mech")
	var b: Node = svc.call(&"spawn_enemy", &"apollo_mech", Vector3(-99.55, 0.0, -404.16), {"boss": true, "force": true})
	await _frames(2)
	_check(b != null and is_instance_valid(b), "spawn_enemy(apollo_mech) at landmark returns a node")
	if b != null and is_instance_valid(b):
		var bp: Vector3 = (b as Node3D).global_position
		_check(_xz(bp).distance_to(_xz(ap["spawn"])) < 2.0, "landmark spawn relocated to arena spawn %s (got %s)" % [str(ap["spawn"]), str(bp)])
		var ac: Variant = b.get(&"arena_center")
		_check(ac is Vector3 and _xz(ac).distance_to(_xz(ap["center"])) < 0.5, "relocated boss arena_center = get_arena centre (%s)" % str(ac))
		b.queue_free()
	await _frames(2)

	# (d) spawn_boss with an explicit pos is NOT relocated
	var e: Node = svc.call(&"spawn_boss", &"apollo_mech", Vector3(-90.0, 0.0, -400.0))
	await _frames(2)
	if e != null and is_instance_valid(e):
		var ep: Vector3 = (e as Node3D).global_position
		_check(_xz(ep).distance_to(Vector2(-90.0, -400.0)) < 2.0, "spawn_boss explicit pos kept (%s)" % str(ep))
		e.queue_free()
	else:
		_check(false, "spawn_boss(apollo_mech, explicit pos) returns a node")
	await _frames(2)

	# (e) a boss already on its arena is left alone
	var hy: Node = svc.call(&"spawn_enemy", &"hydra_pump", Vector3(26.0, 0.0, -148.0), {"boss": true, "force": true})
	await _frames(2)
	if hy != null and is_instance_valid(hy):
		_check(_xz((hy as Node3D).global_position).distance_to(Vector2(26.0, -148.0)) < 2.0, "hydra spawned on its arena is not moved")
		hy.queue_free()
	else:
		_check(false, "spawn_enemy(hydra_pump) returns a node")
	_finish()


func _finish() -> void:
	# Free the world and the static OSM cache before quitting (avoids a flaky exit-time crash with live bosses).
	var w: Node = root.get_node_or_null("World")
	if w != null:
		w.queue_free()
	await _frames(3)
	OSM.clear_cache()
	print("RESULT: %s (%d fails)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
