extends RefCounted
## Behavior: deploy_drone (gadget #13 Pete-Bot Sidekick Drone). Owner: Weapons worker F.
## Static functions per WEAPONS_CONTRACT §4. Host-authoritative; clients get cosmetic replicas via replicate().
##
## Rules implemented:
##  - Deploy is gated by entry.cooldown (params.cooldown = 75 s, starts at deploy). No ammo is spent (fx.ammo = 0).
##  - Slot drones per player: params.drones_per_deploy (1; Pete's Posse grad perk = 2) spawned per deploy,
##    params.max_active (1; Posse = 2) alive at once -> the oldest ones are retired ("replaced").
##  - Solo free drone: ensure_solo_drone(ctx) keeps one free drone alive for the only player in the session,
##    independent of gadget slots; it respawns SOLO_RESPAWN_SEC (5 s) after the previous free drone dies/expires.
##  - Static registries are cleared on every match start (EventBus.match_state_changed lobby/intro).
##  - Senior perk Hammer Time (hp 450 / life 60) arrives pre-merged in stats.params (A-data `overrides`).

const DRONE_SCRIPT := "res://entities/weapons/world/PeteBotDrone.gd"
const SELF_PATH := "res://entities/weapons/behaviors/deploy_drone.gd"
const WEAPON_DB_PATH := "res://data/weapons/weapon_db.gd"
const WEAPON_ID := &"pete_bot_drone"
const NET_KIND := &"petebot"
const SOLO_RESPAWN_SEC := 5.0   # adversarial review: solo free drone returns ~5 s after death/expiry

const DEFAULT_PARAMS := {
	"turret_damage": 12.0, "turret_rpm": 400.0, "life_sec": 45.0, "hp": 300.0, "cooldown": 75.0,
	"follow_m": 3.0, "taunt_radius": 10.0, "taunt_sec": 3.0, "taunt_every": 15.0, "range_m": 30.0,
	"drones_per_deploy": 1, "max_active": 1,
}

static var _uid_counter: int = 0
static var _slot_drones: Dictionary = {}    # peer -> Array[WeakRef] (oldest first)
static var _solo: Dictionary = {}           # peer -> {"ref": WeakRef, "next": float}
static var _replicas: Dictionary = {}       # uid -> WeakRef(replica)


# ---------------------------------------------------------------------------------------------
# Contract hooks
# ---------------------------------------------------------------------------------------------

static func can_fire(entry: Dictionary, _stats: Dictionary) -> bool:
	return float(entry.get("cooldown", 0.0)) <= 0.0


static func tick_entry(entry: Dictionary, _stats: Dictionary, delta: float, _firing: bool) -> void:
	var cd: float = float(entry.get("cooldown", 0.0))
	if cd > 0.0:
		entry["cooldown"] = maxf(0.0, cd - delta)


static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, _params: Dictionary) -> Dictionary:
	if ctx == null or not can_fire(entry, stats):
		return {"ok": false}
	var owner: Node3D = _ctx_owner(ctx)
	if owner == null:
		return {"ok": false}
	_hook_match(owner)
	var p: Dictionary = merged_params(stats)
	var peer: int = _ctx_peer(ctx)
	var n_new: int = clampi(int(p.get("drones_per_deploy", 1)), 1, 4)
	var max_active: int = maxi(n_new, int(p.get("max_active", 1)))
	var alive: Array = get_slot_drones(peer)
	while alive.size() + n_new > max_active and not alive.is_empty():
		var old: Node = alive.pop_front()
		if old.has_method(&"expire"):
			old.call(&"expire", &"replaced")
	var f: Vector3 = dir.normalized() if dir.length_squared() > 1e-6 else Vector3.FORWARD
	var spawn_pos: Vector3 = origin + f * 0.8 + Vector3(0.0, 0.3, 0.0)
	var right: Vector3 = f.cross(Vector3.UP).normalized() if absf(f.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	var uids: Array = []
	var refs: Array = []
	for d in alive:
		refs.append(weakref(d))
	for i in n_new:
		var side: float = 1.0 if i % 2 == 0 else -1.0
		var pos_i: Vector3 = spawn_pos + right * (0.6 * side if n_new > 1 else 0.0)
		var drone: Node = spawn_drone(ctx, p, pos_i, false, stats, side)
		if drone == null:
			continue
		refs.append(weakref(drone))
		uids.append(int(drone.get("uid")))
	if uids.is_empty():
		return {"ok": false}
	_slot_drones[peer] = refs
	var cd: float = float(p.get("cooldown", 75.0))
	entry["cooldown"] = cd
	return {"ok": true, "ammo": 0, "pos": spawn_pos, "cooldown": cd, "uid": int(uids[0]), "uids": uids, "count": uids.size()}


static func predict(rig, _stats: Dictionary, _entry: Dictionary, origin: Vector3, _dir: Vector3, _params: Dictionary) -> void:
	_sfx_weapon(rig, &"fire", origin)


static func play_fx(rig, _stats: Dictionary, fx: Dictionary, is_shooter: bool) -> void:
	if is_shooter:
		return
	_sfx_weapon(rig, &"fire", fx.get("pos", Vector3.ZERO))


## Client: spawn/update/despawn cosmetic replicas from rig._world_fx / rig._world_state.
static func replicate(rig, kind: StringName, data: Dictionary) -> void:
	if rig == null or not is_instance_valid(rig) or not (rig as Node).is_inside_tree():
		return
	if kind != NET_KIND and str(data.get("behavior", "")) != "deploy_drone":
		return
	_hook_match(rig)
	var mp: MultiplayerAPI = (rig as Node).multiplayer
	if mp != null and mp.multiplayer_peer != null and not (mp.multiplayer_peer is OfflineMultiplayerPeer) and mp.is_server():
		return   # the host owns the real drone
	var uid: int = int(data.get("uid", 0))
	var ev: String = str(data.get("ev", "state"))
	var node: Node = _alive_ref(_replicas.get(uid, null))
	if ev == "spawn":
		if node != null:
			return
		node = _spawn_replica(rig, uid, data)
		return
	if node == null and ev == "state" and data.has("p"):
		# Late joiner / lost spawn packet: build the replica from the first state packet.
		node = _spawn_replica(rig, uid, {"pos": data.get("p", Vector3.ZERO), "yaw": data.get("y", 0.0)})
	if node != null:
		node.call(&"apply_net", data)
		if ev == "despawn":
			_replicas.erase(uid)


static func _spawn_replica(rig: Node, uid: int, data: Dictionary) -> Node:
	var s: GDScript = load(DRONE_SCRIPT)
	var parent: Node = _world_parent(rig)
	if s == null or parent == null:
		return null
	var node: Node3D = s.new()
	node.call(&"setup", {
		"replica": true, "uid": uid, "pos": data.get("pos", Vector3.ZERO), "yaw": float(data.get("yaw", 0.0)),
		"owner_peer": int(data.get("owner_peer", 0)), "free": bool(data.get("free", false)), "rig": rig,
		"params": {"hp": float(data.get("max_hp", 300.0)), "life_sec": float(data.get("life", 45.0))},
	})
	parent.add_child(node)
	node.global_position = data.get("pos", Vector3.ZERO)
	_replicas[uid] = weakref(node)
	return node


# ---------------------------------------------------------------------------------------------
# Solo free drone (ROSTER ruling 3: the rig calls this ~1 Hz on the host when the session has one player)
# ---------------------------------------------------------------------------------------------

static func ensure_solo_drone(ctx) -> Node:
	if ctx == null:
		return null
	var owner: Node3D = _ctx_owner(ctx)
	if owner == null or not owner.is_inside_tree():
		return null
	_hook_match(owner)
	var peer: int = _ctx_peer(ctx)
	var rec: Dictionary = _solo.get(peer, {"ref": null, "next": -INF})
	var existing: Node = _alive_ref(rec.get("ref", null))
	# Defensive: only in a solo session.
	var players: Array = owner.get_tree().get_nodes_in_group(&"player")
	if players.size() > 1:
		if existing != null and existing.has_method(&"expire"):
			existing.call(&"expire", &"not_solo")
		_solo.erase(peer)
		return null
	if existing != null:
		return existing
	var now: float = _ctx_now(ctx)
	if rec.get("ref", null) != null:
		# The previous free drone just died / expired: respawn SOLO_RESPAWN_SEC later (not +75 s from deploy).
		rec = {"ref": null, "next": now + SOLO_RESPAWN_SEC}
		_solo[peer] = rec
	if owner.has_method(&"is_alive") and not bool(owner.call(&"is_alive")):
		return null
	if now < float(rec.get("next", -INF)):
		return null
	var stats: Dictionary = _drone_stats()
	var p: Dictionary = merged_params(stats)
	var spawn_pos: Vector3 = owner.global_position + Vector3(0.0, 2.2, 0.0)
	var drone: Node = spawn_drone(ctx, p, spawn_pos, true, stats, -1.0)
	if drone == null:
		return null
	_solo[peer] = {"ref": weakref(drone), "next": -INF}
	return drone


static func get_solo_drone(peer: int) -> Node:
	var rec: Dictionary = _solo.get(peer, {})
	return _alive_ref(rec.get("ref", null))


static func get_solo_next_time(peer: int) -> float:
	return float((_solo.get(peer, {}) as Dictionary).get("next", -INF))


## Alive slot drones of a peer (oldest first).
static func get_slot_drones(peer: int) -> Array:
	var out: Array = []
	var refs: Variant = _slot_drones.get(peer, [])
	if refs is Array:
		for r in refs:
			var n: Node = _alive_ref(r)
			if n != null:
				out.append(n)
	return out


static func get_slot_drone(peer: int) -> Node:
	var a: Array = get_slot_drones(peer)
	return a.back() if not a.is_empty() else null


static func reset_state() -> void:
	_slot_drones.clear()
	_solo.clear()
	_replicas.clear()


## Adversarial review: clear the static registries at every match start (EventBus.match_state_changed
## lobby/intro). Connected lazily (idempotent) from server_fire / ensure_solo_drone / replicate.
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
# Helpers
# ---------------------------------------------------------------------------------------------

static func spawn_drone(ctx, p: Dictionary, pos: Vector3, free: bool, stats: Dictionary = {}, side: float = 1.0) -> Node:
	var s: GDScript = load(DRONE_SCRIPT)
	if s == null:
		push_warning("deploy_drone: PeteBotDrone.gd missing")
		return null
	var owner: Node3D = _ctx_owner(ctx)
	var parent: Node = _ctx_world(ctx)
	if parent == null:
		return null
	_uid_counter += 1
	var peer: int = _ctx_peer(ctx)
	var drone: Node3D = s.new()
	var dt: String = str(stats.get("damage_type", ""))
	drone.call(&"setup", {
		"rig": _ctx_get(ctx, "rig"), "ctx": ctx, "owner": owner, "owner_peer": peer,
		"uid": peer * 100000 + _uid_counter, "free": free, "params": p, "pos": pos, "side": side,
		"yaw": owner.global_rotation.y if owner != null else 0.0,
		"damage_type": dt if dt != "" else "kinetic",
	})
	parent.add_child(drone)
	drone.global_position = pos
	return drone


## Perk params for an ACTIVE perk id (stats.active_perks + stats.perks.<tier>.params), else {}.
static func perk_params(stats: Dictionary, perk_id: String) -> Dictionary:
	var act: Variant = stats.get("active_perks", [])
	var active: bool = false
	if act is Array:
		for a in act:
			if str(a) == perk_id:
				active = true
	if not active:
		return {}
	var perks: Variant = stats.get("perks", {})
	if perks is Dictionary:
		for k in (perks as Dictionary).keys():
			var pk: Variant = perks[k]
			if pk is Dictionary and str((pk as Dictionary).get("id", "")) == perk_id:
				var pp: Variant = (pk as Dictionary).get("params", {})
				return (pp as Dictionary).duplicate() if pp is Dictionary else {}
	return {}


static func merged_params(stats: Dictionary) -> Dictionary:
	var out: Dictionary = DEFAULT_PARAMS.duplicate()
	var p: Variant = stats.get("params", {})
	if p is Dictionary:
		for k in (p as Dictionary).keys():
			out[k] = p[k]
	if float(stats.get("damage", 0.0)) > 0.0 and not (p is Dictionary and (p as Dictionary).has("turret_damage")):
		out["turret_damage"] = float(stats["damage"])
	if float(stats.get("rpm", 0.0)) > 0.0 and not (p is Dictionary and (p as Dictionary).has("turret_rpm")):
		out["turret_rpm"] = float(stats["rpm"])
	# Grad perk Pete's Posse: {drones_per_deploy 2, max_active 2} (not pre-merged by A-data).
	var posse: Dictionary = perk_params(stats, "petes_posse")
	for k in posse.keys():
		out[k] = posse[k]
	return out


static func _drone_stats() -> Dictionary:
	if ResourceLoader.exists(WEAPON_DB_PATH):
		var db: Script = load(WEAPON_DB_PATH)
		if db != null:
			for m in db.get_script_method_list():
				if str(m.get("name", "")) == "compute_stats":
					var st: Variant = db.call(&"compute_stats", WEAPON_ID, 0, [])
					if st is Dictionary and not (st as Dictionary).is_empty():
						return st
	return {"params": DEFAULT_PARAMS.duplicate()}


static func _alive_ref(r: Variant) -> Node:
	if r is WeakRef:
		var o: Variant = (r as WeakRef).get_ref()
		if is_instance_valid(o) and o is Node and not (o as Node).is_queued_for_deletion():
			if (o as Node).has_method(&"is_alive") and not bool((o as Node).call(&"is_alive")):
				return null
			return o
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
	if is_instance_valid(o) and o is Node3D:
		return o
	return null


static func _ctx_peer(ctx) -> int:
	var v: Variant = _ctx_get(ctx, "peer_id")
	return int(v) if (v is int or v is float) else 1


static func _ctx_now(ctx) -> float:
	var v: Variant = _ctx_get(ctx, "now")
	if v is float or v is int:
		return float(v)
	return Time.get_ticks_msec() / 1000.0


static func _ctx_world(ctx) -> Node:
	var w: Variant = _ctx_get(ctx, "world")
	if is_instance_valid(w) and w is Node and (w as Node).is_inside_tree():
		return w
	var o: Node3D = _ctx_owner(ctx)
	if o != null and o.is_inside_tree():
		var tree: SceneTree = o.get_tree()
		return tree.current_scene if tree.current_scene != null else tree.root
	return null


static func _world_parent(rig: Node) -> Node:
	var tree: SceneTree = rig.get_tree()
	return tree.current_scene if tree.current_scene != null else tree.root


static func _sfx_weapon(rig, event: StringName, pos: Vector3) -> void:
	if rig == null or not is_instance_valid(rig) or not (rig as Node).is_inside_tree():
		return
	if (rig as Node).has_method(&"sfx_weapon"):
		(rig as Node).call(&"sfx_weapon", WEAPON_ID, event, pos)
		return
	var ad: Node = (rig as Node).get_node_or_null(^"/root/AudioDirector")
	if ad != null and ad.has_method(&"play_weapon"):
		ad.call(&"play_weapon", WEAPON_ID, event, pos)
