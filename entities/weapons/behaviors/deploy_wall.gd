extends RefCounted
## Behavior: deploy_wall (gadget #16 Orange-Barrel Detour Wall). Owner: Weapons worker F.
## Deploys a 5-barrel, 6 m wall ~3 m in front of the player, perpendicular to the aim, snapped to the ground
## (raycast against layer 1; OsmCampusLoader.get_ground_height fallback). Carry = entry.mag (rig spends 1).

const WALL_SCRIPT := "res://entities/weapons/world/DetourWall.gd"
const SELF_PATH := "res://entities/weapons/behaviors/deploy_wall.gd"
const OSM_LOADER_PATH := "res://world/osm/OsmCampusLoader.gd"
const DEPLOY_DIST := 3.0
const MAX_WALLS_PER_PLAYER := 2
const DEFAULT_PARAMS := {"width_m": 6.0, "barrels": 5, "hp": 1200.0, "life_sec": 40.0, "carry": 2, "detour_stun": 1.5}

static var _uid_counter: int = 0
static var _walls: Dictionary = {}      # peer -> Array[WeakRef]
static var _replicas: Dictionary = {}   # uid -> WeakRef


static func merged_params(stats: Dictionary) -> Dictionary:
	var out: Dictionary = DEFAULT_PARAMS.duplicate()
	var p: Variant = stats.get("params", {})
	if p is Dictionary:
		for k in (p as Dictionary).keys():
			out[k] = p[k]
	# Perks (lane_closure 9 m/7 barrels, indefinitely_delayed 80 s/3 s stun) are pre-merged into params
	# by WeaponStats; no perk code is needed here.
	return out


static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, _params: Dictionary) -> Dictionary:
	if ctx == null:
		return {"ok": false}
	if entry.has("mag") and float(entry.get("mag", 0.0)) < 1.0:
		return {"ok": false}
	var wall: Node = deploy(ctx, stats, origin, dir)
	if wall == null:
		return {"ok": false}
	return {"ok": true, "ammo": 1, "pos": (wall as Node3D).global_position, "uid": int(wall.get("uid"))}


static func compute_placement(ctx, origin: Vector3, dir: Vector3) -> Transform3D:
	var owner: Node3D = _ctx_owner(ctx)
	var f: Vector3 = Vector3(dir.x, 0.0, dir.z)
	if f.length_squared() < 0.0001:
		f = -owner.global_transform.basis.z if owner != null else Vector3.FORWARD
		f.y = 0.0
	f = f.normalized()
	var base: Vector3 = owner.global_position if owner != null else origin - Vector3(0, 1.6, 0)
	var dist: float = DEPLOY_DIST
	var space: PhysicsDirectSpaceState3D = _space(ctx)
	if space != null:
		var from: Vector3 = base + Vector3(0, 1.0, 0)
		var q := PhysicsRayQueryParameters3D.create(from, from + f * (DEPLOY_DIST + 0.6), 0x01)
		if owner is CollisionObject3D:
			q.exclude = [(owner as CollisionObject3D).get_rid()]
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			dist = maxf(1.0, from.distance_to(hit["position"]) - 0.6)
	var center: Vector3 = base + f * dist
	center.y = ground_y(space, center, base.y)
	var basis := Basis.looking_at(f, Vector3.UP)   # local -Z = away from the player (robot side)
	return Transform3D(basis, center)


static func deploy(ctx, stats: Dictionary, origin: Vector3, dir: Vector3) -> Node:
	var s: GDScript = load(WALL_SCRIPT)
	if s == null:
		push_warning("deploy_wall: DetourWall.gd missing")
		return null
	var parent: Node = _ctx_world(ctx)
	if parent == null:
		return null
	var peer: int = _ctx_peer(ctx)
	_hook_match(parent)
	# Cap live walls per player (oldest collapses).
	var list: Array = (_walls.get(peer, []) as Array).filter(func(r): return _alive_ref(r) != null)
	while list.size() >= MAX_WALLS_PER_PLAYER:
		var oldest: Node = _alive_ref(list.pop_front())
		if oldest != null:
			oldest.call(&"collapse", &"replaced")
	var xf: Transform3D = compute_placement(ctx, origin, dir)
	_uid_counter += 1
	var wall: Node3D = s.new()
	wall.call(&"setup", {
		"rig": _ctx_get(ctx, "rig"), "ctx": ctx, "owner": _ctx_owner(ctx), "owner_peer": peer,
		"uid": peer * 100000 + 70000 + _uid_counter, "params": merged_params(stats), "xform": xf,
	})
	parent.add_child(wall)
	wall.global_transform = xf
	list.append(weakref(wall))
	_walls[peer] = list
	return wall


## Deploy sfx: the wall itself plays the thunk when it spawns (host wall + every client replica), so the
## behavior plays nothing here (adversarial review: the deploy sfx used to play twice).
static func predict(_rig, _stats: Dictionary, _entry: Dictionary, _origin: Vector3, _dir: Vector3, _params: Dictionary) -> void:
	pass


static func play_fx(_rig, _stats: Dictionary, _fx: Dictionary, _is_shooter: bool) -> void:
	pass


static func replicate(rig, kind: StringName, data: Dictionary) -> void:
	if rig == null or not is_instance_valid(rig) or not (rig as Node).is_inside_tree():
		return
	if kind != &"detour_wall" and str(data.get("behavior", "")) != "deploy_wall":
		return
	var mp: MultiplayerAPI = (rig as Node).multiplayer
	if mp != null and mp.multiplayer_peer != null and not (mp.multiplayer_peer is OfflineMultiplayerPeer) and mp.is_server():
		return
	if str(data.get("op", "")) == "state" and not data.has("ev"):
		data["ev"] = "state"
	var uid: int = int(data.get("uid", 0))
	var ev: String = str(data.get("ev", ""))
	var node: Node = _alive_ref(_replicas.get(uid, null))
	if ev == "spawn":
		if node != null:
			return
		var s: GDScript = load(WALL_SCRIPT)
		if s == null:
			return
		node = s.new()
		node.call(&"setup", {"replica": true, "uid": uid, "rig": rig, "params": data.get("params", {}),
			"hp": float(data.get("hp", 1200.0)), "life": float(data.get("life", 40.0)), "xform": data.get("xform", Transform3D())})
		var tree: SceneTree = rig.get_tree()
		(tree.current_scene if tree.current_scene != null else tree.root).add_child(node)
		var xf: Variant = data.get("xform", null)
		if xf is Transform3D:
			(node as Node3D).global_transform = xf
		_replicas[uid] = weakref(node)
	elif node != null:
		node.call(&"apply_net", data)
		if ev == "despawn":
			_replicas.erase(uid)


static func reset_state() -> void:
	_walls.clear()
	_replicas.clear()


## Adversarial review: clear static registries at every match start (EventBus.match_state_changed lobby/intro).
static func _hook_match(n: Variant) -> void:
	if not (is_instance_valid(n) and n is Node and (n as Node).is_inside_tree()):
		return
	var eb: Node = (n as Node).get_tree().root.get_node_or_null(^"EventBus")
	if eb == null or not eb.has_signal(&"match_state_changed"):
		return
	var s: Script = load(SELF_PATH)
	if s == null:
		return
	var cb := Callable(s, &"_on_match_state")
	if not eb.is_connected(&"match_state_changed", cb):
		eb.connect(&"match_state_changed", cb)


static func _on_match_state(state: Variant = &"") -> void:
	var st := StringName(str(state))
	if st == &"lobby" or st == &"intro":
		reset_state()


# ---------------------------------------------------------------------------------------------
static func ground_y(space: PhysicsDirectSpaceState3D, p: Vector3, fallback: float) -> float:
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(p + Vector3(0, 2.5, 0), p - Vector3(0, 12.0, 0), 0x01)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			return (hit["position"] as Vector3).y
	if ResourceLoader.exists(OSM_LOADER_PATH):
		var s: Script = load(OSM_LOADER_PATH)
		if s != null:
			for m in s.get_script_method_list():
				if str(m.get("name", "")) == "get_ground_height":
					var v: Variant = s.call(&"get_ground_height", Vector2(p.x, p.z))
					if v is float and is_finite(v):
						return v
	return fallback


static func _alive_ref(r: Variant) -> Node:
	if r is WeakRef:
		var o: Variant = (r as WeakRef).get_ref()
		if is_instance_valid(o) and o is Node and not (o as Node).is_queued_for_deletion():
			if (o as Node).has_method(&"is_alive") and not bool((o as Node).call(&"is_alive")):
				return null
			return o
	return null


static func _space(ctx) -> PhysicsDirectSpaceState3D:
	var sp: Variant = _ctx_get(ctx, "space")
	if sp is PhysicsDirectSpaceState3D:
		return sp
	var o: Node3D = _ctx_owner(ctx)
	if o != null and o.is_inside_tree():
		return o.get_world_3d().direct_space_state
	return null


static func _ctx_get(ctx, key: String) -> Variant:
	if ctx == null:
		return null
	if ctx is Dictionary:
		return (ctx as Dictionary).get(key, null)
	if key in ctx:
		return ctx.get(key)
	return null


static func _ctx_owner(ctx) -> Node3D:
	var o: Variant = _ctx_get(ctx, "owner")
	return o if (is_instance_valid(o) and o is Node3D) else null


static func _ctx_peer(ctx) -> int:
	var v: Variant = _ctx_get(ctx, "peer_id")
	return int(v) if (v is int or v is float) else 1


static func _ctx_world(ctx) -> Node:
	var w: Variant = _ctx_get(ctx, "world")
	if is_instance_valid(w) and w is Node and (w as Node).is_inside_tree():
		return w
	var o: Node3D = _ctx_owner(ctx)
	if o != null and o.is_inside_tree():
		var tree: SceneTree = o.get_tree()
		return tree.current_scene if tree.current_scene != null else tree.root
	return null


static func _sfx_weapon(rig, event: StringName, pos: Vector3) -> void:
	if rig == null or not is_instance_valid(rig) or not (rig as Node).is_inside_tree():
		return
	if (rig as Node).has_method(&"sfx_weapon"):
		(rig as Node).call(&"sfx_weapon", &"detour_wall", event, pos)
		return
	var ad: Node = (rig as Node).get_node_or_null(^"/root/AudioDirector")
	if ad != null and ad.has_method(&"play_weapon"):
		ad.call(&"play_weapon", &"detour_wall", event, pos)
