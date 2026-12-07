extends RefCounted
## Weapons test harness (owner: worker B). Static helpers for SceneTree tests in tests/pve/weapons/.
##
## Usage (inside `extends SceneTree` test):
##   const H := preload("res://tests/pve/weapons/_harness.gd")
##   func _initialize() -> void: _run.call_deferred()
##   func _run() -> void:
##       var w: Dictionary = H.build(self, {"rig": false})          # no-rig mode: world + fake player + real ctx
##       await H.await_physics(self, 2)
##       var d = H.spawn_dummy(w, Vector3(0, 0, -10), 200.0, 50.0, {"weakpoint": true})
##       await H.await_physics(self, 2)                               # let the physics space register shapes
##       var r: Dictionary = H.server_fire_behavior(w, &"zucrow_carbine", d, {})   # behavior.server_fire via real ctx
##       H.ok(d.total_dealt() > 0.0, "carbine hits dummy")
##       H.near(d.last(&"apply_damage").amount, 24.0, 0.01, "carbine base dmg 24")
##       H.done(self)                                                  # prints summary, quit(0|1)
##
## Rig mode: H.build(self, {"rig": true, "loadout": {...optional Loadout.to_net() dict...}}) -> w.rig is a real
## WeaponRig under 1/HeadPivot/FirstPersonCamera3D/ViewmodelAnchor. H.fire_at(w.rig, &"primary", d, params)
## calls the rig's host path directly (validation + behavior + ammo) and returns the fx dict.
##
## w keys: root, floor, wall, player, head, camera, anchor, rig (or null), ctx (WeaponContext bound to player).

const DummyScript := preload("res://tests/pve/weapons/_dummy_target.gd")
const PhysicsLayersScript := preload("res://core/PhysicsLayers.gd")
const CTX_PATH := "res://entities/weapons/WeaponContext.gd"
const RIG_PATH := "res://entities/player/WeaponRig.gd"
const DB_PATH := "res://data/weapons/weapon_db.gd"
const REG_PATH := "res://entities/weapons/behaviors/BehaviorRegistry.gd"

static var passes: int = 0
static var fails: int = 0
static var fail_msgs: Array = []


# ------------------------------------------------------------------------------
# Fake player (CharacterBody3D, name "1", groups player/player_alive)
# ------------------------------------------------------------------------------
class FakePlayer extends CharacterBody3D:
	var peer_id: int = 1
	var display_name: String = "TestPete"
	var local: bool = true
	var hp: float = 100.0
	var max_hp: float = 100.0
	var shield: float = 50.0
	var life_state: int = 0      # 0 ALIVE, 1 DOWNED, 2 DEAD
	var weapon_id: StringName = &""
	var loadout: Dictionary = {}
	var boiler_bucks: int = 0
	var damage_mult: float = 1.0
	var weapons_enabled: bool = true
	var reviving: bool = false
	var in_vehicle: bool = false
	var heals: Array = []
	var bucks_log: Array = []
	var hurt_log: Array = []
	var rig: Node = null
	var camera: Camera3D = null

	func is_local() -> bool:
		return local

	func is_alive() -> bool:
		return life_state == 0

	func is_downed() -> bool:
		return life_state == 1

	## Property (not a method): EnemyBase.acquire_target reads bool(node.get("is_dead")).
	var is_dead: bool:
		get:
			return life_state == 2

	func get_life_state() -> int:
		return life_state

	func set_downed(v: bool) -> void:
		life_state = 1 if v else 0
		if v:
			remove_from_group(&"player_alive")
		elif not is_in_group(&"player_alive"):
			add_to_group(&"player_alive")

	func can_use_weapons() -> bool:
		return weapons_enabled and life_state != 2 and not in_vehicle

	func can_use_primary() -> bool:
		return life_state == 0

	func get_outgoing_damage_mult() -> float:
		return damage_mult * (0.5 if life_state == 1 else 1.0)

	func get_aim_origin() -> Vector3:
		return camera.global_position if camera != null and camera.is_inside_tree() else global_position + Vector3(0, 1.6, 0)

	func get_aim_direction() -> Vector3:
		return -camera.global_transform.basis.z if camera != null and camera.is_inside_tree() else -global_transform.basis.z

	func get_fp_camera() -> Camera3D:
		return camera

	func get_weapon_rig() -> Node:
		return rig

	func is_in_vehicle() -> bool:
		return in_vehicle

	func is_reviving() -> bool:
		return reviving

	func heal(amount: float, overheal: float = 0.0) -> void:
		heals.append(amount)
		hp = minf(max_hp + overheal, hp + amount)

	func add_shield(amount: float) -> void:
		shield += amount

	func add_boiler_bucks(delta: int) -> void:
		bucks_log.append(delta)
		boiler_bucks += delta

	## Same signature as PlayerController.apply_damage (accepts both arg orders: (amt, type, source, pos) and
	## EnemyBase legacy (amt, pos, source, type, weakpoint)).
	func apply_damage(amount: float, arg2: Variant = &"kinetic", arg3: Variant = null, arg4: Variant = Vector3.ZERO, _arg5: Variant = false) -> float:
		var dmg_type: Variant = arg2
		var hit_pos: Variant = arg4
		if arg2 is Vector3:
			hit_pos = arg2
			dmg_type = arg4 if not (arg4 is Vector3) else &"kinetic"
		var source: Variant = arg3 if (arg3 is Object and is_instance_valid(arg3)) else null
		hurt_log.append({"amount": amount, "type": dmg_type, "source": source, "pos": hit_pos})
		return 0.0


# ------------------------------------------------------------------------------
# World building
# ------------------------------------------------------------------------------

## Build the test world. opts:
##   rig:bool (default true) - create a real WeaponRig; false = no-rig mode (ctx only)
##   loadout:Dictionary (Loadout.to_net()) set on the rig after setup (rig mode)
##   wall_z:float (default -20), wall_thickness:float (0.4), offline_peer:bool (true), player_pos:Vector3
##   name:String (player node name, default "1"), local:bool (true)
static func build(tree: SceneTree, opts: Dictionary = {}) -> Dictionary:
	watchdog(tree, float(opts.get("watchdog_sec", 240.0)))
	if bool(opts.get("offline_peer", true)):
		tree.get_multiplayer().multiplayer_peer = OfflineMultiplayerPeer.new()
	var root := Node3D.new()
	root.name = String(opts.get("root_name", "TestWorld"))
	tree.root.add_child(root)
	tree.current_scene = root

	var floor := _box_body("Floor", Vector3(200, 1, 200), Vector3(0, -0.5, 0))
	root.add_child(floor)
	var wt := float(opts.get("wall_thickness", 0.4))
	var wall := _box_body("Wall", Vector3(12, 5, wt), Vector3(0, 2.5, float(opts.get("wall_z", -20.0))))
	root.add_child(wall)

	var player := FakePlayer.new()
	player.name = String(opts.get("name", "1"))
	player.peer_id = int(opts.get("peer_id", 1))
	player.local = bool(opts.get("local", true))
	PhysicsLayersScript.configure_player(player)
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	player.add_child(cs)
	player.add_to_group(&"player")
	player.add_to_group(&"player_alive")
	var head := Node3D.new()
	head.name = "HeadPivot"
	head.position = Vector3(0, 1.6, 0)
	player.add_child(head)
	var cam := Camera3D.new()
	cam.name = "FirstPersonCamera3D"
	cam.fov = 75.0
	head.add_child(cam)
	player.camera = cam
	var anchor := Node3D.new()
	anchor.name = "ViewmodelAnchor"
	cam.add_child(anchor)
	var rig: Node = null
	if bool(opts.get("rig", true)) and ResourceLoader.exists(RIG_PATH):
		var rs: Resource = load(RIG_PATH)
		if rs is Script and (rs as Script).can_instantiate():
			rig = (rs as Script).new()
			rig.name = "WeaponRig"
			if "solo_drone_enabled" in rig:
				rig.set("solo_drone_enabled", bool(opts.get("solo_drone", false)))
			anchor.add_child(rig)
			player.rig = rig
	root.add_child(player)
	player.global_position = opts.get("player_pos", Vector3.ZERO)
	cam.current = true
	if rig != null:
		if rig.has_method("setup"):
			rig.call("setup", player, cam, null)
		if opts.has("loadout") and rig.has_method("set_loadout"):
			rig.call("set_loadout", opts["loadout"])
	var w := {"root": root, "floor": floor, "wall": wall, "player": player, "head": head, "camera": cam,
		"anchor": anchor, "rig": rig, "tree": tree, "dummies": []}
	w["ctx"] = make_ctx(w, &"")
	return w


static func _box_body(n: String, size: Vector3, pos: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.name = n
	PhysicsLayersScript.configure_static(b)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	b.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	b.add_child(mi)
	b.position = pos
	return b


## Spawn an EnemyBase-compatible dummy. opts: weakpoint:bool, weakpoint_mult, boss, can_be_staggered, name,
## display_name, bounty, radius, height, simulate_motion, visual, color.
static func spawn_dummy(w_or_parent: Variant, pos: Vector3, hp: float = 100.0, shield: float = 0.0, opts: Dictionary = {}) -> Node:
	var parent: Node = null
	if w_or_parent is Dictionary:
		parent = (w_or_parent as Dictionary).get("root")
	elif w_or_parent is Node:
		parent = w_or_parent
	elif w_or_parent is SceneTree:
		parent = (w_or_parent as SceneTree).current_scene
	var d: CharacterBody3D = DummyScript.new()
	d.setup_dummy(hp, shield, opts)
	if not opts.has("name"):
		d.name = "Dummy%d" % (randi() % 100000)
	parent.add_child(d, true)
	d.global_position = pos
	if w_or_parent is Dictionary:
		((w_or_parent as Dictionary)["dummies"] as Array).append(d)
	return d


static func await_physics(tree: SceneTree, n: int = 2) -> void:
	for _i in n:
		await tree.physics_frame


static func await_frames(tree: SceneTree, n: int = 1) -> void:
	for _i in n:
		await tree.process_frame


static func await_sec(tree: SceneTree, sec: float) -> void:
	await tree.create_timer(sec, true, true).timeout


# ------------------------------------------------------------------------------
# Data / ctx / behaviors
# ------------------------------------------------------------------------------

static func db() -> Script:
	if ResourceLoader.exists(DB_PATH):
		var s: Resource = load(DB_PATH)
		if s is Script and (s as Script).can_instantiate():
			return s
	return null


static func registry() -> Script:
	return load(REG_PATH)


## compute_stats via weapon_db (or `fallback` dict when the db hasn't landed yet).
static func stats_for(weapon_id: StringName, tier: int = 0, mods: Array = [], fallback: Dictionary = {}) -> Dictionary:
	var s := db()
	if s != null:
		var has_cs := false
		for m in s.get_script_method_list():
			if StringName(m.get("name", "")) == &"compute_stats":
				has_cs = true
		if has_cs:
			var st: Variant = s.call("compute_stats", weapon_id, tier, mods)
			if st is Dictionary and not (st as Dictionary).is_empty():
				return st
	return fallback.duplicate(true)


static func fresh_entry(weapon_id: StringName, stats: Dictionary, tier: int = 0) -> Dictionary:
	return {"id": weapon_id, "tier": tier, "mods": stats.get("mods", []).duplicate() if stats.get("mods", []) is Array else [],
		"mag": float(stats.get("mag", 0)), "reserve": float(stats.get("reserve", 0)),
		"energy": float(_p(stats, "battery", _p(stats, "fuel", 0.0))), "charges": float(_p(stats, "charges", _p(stats, "carry", 0.0))),
		"cooldown": 0.0, "state": {}}


static func _p(stats: Dictionary, k: String, d: float) -> float:
	var p: Variant = stats.get("params", {})
	if p is Dictionary and (p as Dictionary).has(k):
		return float(p[k])
	return d


## Real WeaponContext bound to w.player (and w.rig if any). stats/entry optional.
static func make_ctx(w: Dictionary, weapon_id: StringName, stats: Dictionary = {}, entry: Dictionary = {}) -> RefCounted:
	var C: Script = load(CTX_PATH)
	var ctx: RefCounted = C.call("make", w.get("rig"), w.get("player"), weapon_id, stats, entry)
	if ctx.get("world") == null:
		ctx.set("world", w.get("root"))
	return ctx


static func head_pos(w: Dictionary) -> Vector3:
	var cam: Camera3D = w.get("camera")
	return cam.global_position if cam != null else Vector3(0, 1.6, 0)


static func dir_to(w: Dictionary, target: Variant, head: bool = false) -> Vector3:
	var o := head_pos(w)
	var p := Vector3.ZERO
	if target is Vector3:
		return (target as Vector3).normalized() if not head else (target as Vector3).normalized()
	if target is Node3D:
		if head and target.has_method("head_point"):
			p = target.call("head_point")
		elif target.has_method("body_point"):
			p = target.call("body_point")
		else:
			p = (target as Node3D).global_position + Vector3(0, 0.9, 0)
	return (p - o).normalized()


## No-rig mode: compute stats (weapon_db or opts.stats), make a real ctx, load the behavior through the registry
## and call server_fire. `target` is a Node3D (aims at body, or head with opts.head) or a direction Vector3.
## opts: tier, mods, stats (override/fallback), entry (reuse across shots), head:bool, origin:Vector3, alt:bool,
##       spend:bool (default true: applies fx.ammo / ammo_per_shot to entry.mag like the rig does).
## Returns {fx, ctx, entry, stats, behavior}.
static func server_fire_behavior(w: Dictionary, weapon_id: StringName, target: Variant, params: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	var stats: Dictionary = opts.get("stats", {})
	if stats.is_empty() or not stats.has("kind"):
		var base := stats_for(weapon_id, int(opts.get("tier", 0)), opts.get("mods", []), stats)
		for k in stats:
			base[k] = stats[k]
		stats = base
	var entry: Dictionary = opts.get("entry", {})
	if entry.is_empty():
		entry = fresh_entry(weapon_id, stats, int(opts.get("tier", 0)))
		if opts.has("entry"):
			for k in entry:
				(opts["entry"] as Dictionary)[k] = entry[k]
			entry = opts["entry"]
	var ctx := make_ctx(w, weapon_id, stats, entry)
	var Reg := registry()
	var b: Script = Reg.call("for_stats", stats)
	var origin: Vector3 = opts.get("origin", head_pos(w))
	var dir := dir_to(w, target, bool(opts.get("head", false)))
	if target is Node3D and opts.has("origin"):
		var tp: Vector3 = target.call("head_point") if bool(opts.get("head", false)) and target.has_method("head_point") else (target.call("body_point") if target.has_method("body_point") else (target as Node3D).global_position)
		dir = (tp - origin).normalized()
	var fn := &"alt_fire" if bool(opts.get("alt", false)) else &"server_fire"
	var fx: Variant = Reg.call("call_static", b, fn, [ctx, stats, entry, origin, dir, params], {})
	var fxd: Dictionary = fx if fx is Dictionary else {}
	if bool(opts.get("spend", true)) and bool(fxd.get("ok", false)):
		var amt := float(fxd.get("ammo", stats.get("ammo_per_shot", 1)))
		var mx := float(stats.get("mag", 0))
		var m := float(entry.get("mag", 0.0)) - amt
		if mx > 0.0:
			m = minf(m, mx)
		entry["mag"] = maxf(0.0, m)
	return {"fx": fxd, "ctx": ctx, "entry": entry, "stats": stats, "behavior": b}


## Rig mode: fire `slot` at `target` through the rig's HOST path (validation + behavior + authoritative ammo).
## params are passed to server_fire. opts: head:bool, ignore_rate:bool (default true), origin:Vector3.
static func fire_at(rig: Node, slot: StringName, target: Variant, params: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	if rig == null or not is_instance_valid(rig):
		return {}
	var player: Node3D = rig.get("owner_player") as Node3D
	var cam: Node3D = rig.get("camera") as Node3D
	var origin: Vector3 = opts.get("origin", cam.global_position if cam != null else (player.global_position + Vector3(0, 1.6, 0) if player != null else Vector3.ZERO))
	var dir := Vector3.FORWARD
	if target is Vector3:
		dir = (target as Vector3).normalized()
	elif target is Node3D:
		var tp: Vector3
		if bool(opts.get("head", false)) and target.has_method("head_point"):
			tp = target.call("head_point")
		elif target.has_method("body_point"):
			tp = target.call("body_point")
		else:
			tp = (target as Node3D).global_position + Vector3(0, 0.9, 0)
		dir = (tp - origin).normalized()
	if rig.has_method("server_fire_direct"):
		var r: Variant = rig.call("server_fire_direct", slot, origin, dir, params, bool(opts.get("ignore_rate", true)), bool(opts.get("alt", false)))
		return r if r is Dictionary else {}
	push_warning("harness.fire_at: rig has no server_fire_direct")
	return {}


## Like fire_at, but as the REMOTE owner would: goes through _host_fire with the owner's peer id as sender,
## so sender checks, the rate bucket (opts.ignore_rate default FALSE), origin checks and the remote-param
## sanitizer (hold/charge clamped to host-measured time, slam/charged stripped) all apply.
## To be "remote", build the world with opts {peer_id: 2} (owner peer 2 while the test process is peer 1).
## opts: head, origin, dir (raw, unnormalized allowed), sender (override), seq, alt.
static func request_fire_as_client(rig: Node, slot: StringName, target: Variant, params: Dictionary = {}, opts: Dictionary = {}) -> Dictionary:
	if rig == null or not is_instance_valid(rig) or not rig.has_method("_host_fire"):
		return {}
	var player: Node3D = rig.get("owner_player") as Node3D
	var cam: Node3D = rig.get("camera") as Node3D
	var origin: Vector3 = opts.get("origin", cam.global_position if cam != null else (player.global_position + Vector3(0, 1.6, 0) if player != null else Vector3.ZERO))
	var dir := Vector3.FORWARD
	if target is Vector3:
		dir = (target as Vector3).normalized()
	elif target is Node3D:
		var tp: Vector3
		if bool(opts.get("head", false)) and target.has_method("head_point"):
			tp = target.call("head_point")
		elif target.has_method("body_point"):
			tp = target.call("body_point")
		else:
			tp = (target as Node3D).global_position + Vector3(0, 0.9, 0)
		dir = (tp - origin).normalized()
	if opts.has("dir"):
		dir = opts["dir"]
	var p := params.duplicate(true)
	if bool(opts.get("alt", false)):
		p["alt"] = true
	var sender := int(opts.get("sender", rig.call("get_owner_peer_id")))
	var r: Variant = rig.call("_host_fire", sender, slot, origin, dir, int(opts.get("seq", 0)), p, bool(opts.get("ignore_rate", false)))
	return r if r is Dictionary else {}


## Fail + quit if the test hasn't finished after `sec` seconds (real time; also runs while paused).
## build() arms this automatically (opts.watchdog_sec, default 240; 0 disables). Safe to call more than once.
static var _watchdog_armed: bool = false
static func watchdog(tree: SceneTree, sec: float = 240.0) -> void:
	if _watchdog_armed or sec <= 0.0 or tree == null:
		return
	_watchdog_armed = true
	var t := tree.create_timer(sec, true, false, true)
	t.timeout.connect(func() -> void:
		ok(false, "WATCHDOG: test did not finish within %.0f s" % sec)
		done(tree))


# ------------------------------------------------------------------------------
# Assertions
# ------------------------------------------------------------------------------

static func ok(cond: bool, msg: String) -> bool:
	if cond:
		passes += 1
		print("PASS: ", msg)
	else:
		fails += 1
		fail_msgs.append(msg)
		print("FAIL: ", msg)
	return cond


static func near(a: Variant, b: Variant, tol: float, msg: String) -> bool:
	var fa := float(a) if (a is float or a is int) else NAN
	var fb := float(b)
	var good := is_finite(fa) and absf(fa - fb) <= tol
	return ok(good, "%s (got %s, want %s +-%s)" % [msg, str(a), str(b), str(tol)])


static func eq(a: Variant, b: Variant, msg: String) -> bool:
	return ok(a == b, "%s (got %s, want %s)" % [msg, str(a), str(b)])


## Print summary and quit(0 on success, 1 on failure).
static func done(tree: SceneTree) -> void:
	print("SUMMARY: %d passed, %d failed" % [passes, fails])
	for m in fail_msgs:
		print("  failed: ", m)
	tree.quit(0 if fails == 0 else 1)
