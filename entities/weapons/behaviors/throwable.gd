extends RefCounted
## Behavior: throwable (gadgets #14 MA 26100 Textbook Grenade, #15 Blue-Light EMP Charge). Owner: Weapons worker F.
## server_fire spawns a host-simulated ThrownGadget (arc, bounce, settle, fuse). Carry count = entry.mag
## (spent by the rig, 1 per throw). Detonation applies damage through ctx.deal_damage and statuses through
## ctx.apply_status (overwhelmed / emp). Clients get a ballistic replica + detonation FX through replicate().
##
## Perks: senior perks with `overrides` (New Edition) arrive pre-merged in stats.params. Perks without overrides
## are merged here from stats.perks.<tier>.params when their id is in stats.active_perks:
##   required_reading (textbook grad) -> zone_radius / zone_sec / zone_tick_sec
##   safe_walk (emp senior)           -> ally_shield
##   emergency_broadcast (emp grad)   -> stunned_dmg_mult / slow

const GADGET_SCRIPT := "res://entities/weapons/world/ThrownGadget.gd"
const SELF_PATH := "res://entities/weapons/behaviors/throwable.gd"
const THROW_SPEED := 17.0
const THROW_UP := 3.2
const NET_KIND := &"thrown_gadget"
const CODE_PERKS := ["required_reading", "safe_walk", "emergency_broadcast"]

const DEFAULTS := {
	&"textbook_grenade": {"gadget": "textbook", "damage": 120.0, "damage_type": "kinetic",
		"params": {"radius": 6.0, "fuse": 1.0, "carry": 3, "overwhelmed_mult": 1.25, "overwhelmed_slow": 0.30,
			"overwhelmed_sec": 6.0, "boss_mult": 1.10, "boss_sec": 3.0}},
	&"bluelight_emp": {"gadget": "emp", "damage": 95.0, "damage_type": "emp",
		"params": {"radius": 12.0, "stun_sec": 8.0, "carry": 2, "fuse": 1.0}},
}

static var _uid_counter: int = 0
static var _replicas: Dictionary = {}   # uid -> WeakRef


static func gadget_for(weapon_id: StringName) -> StringName:
	return &"emp" if String(weapon_id).contains("emp") else &"textbook"


static func resolve(weapon_id: StringName, stats: Dictionary) -> Dictionary:
	var base: Dictionary = DEFAULTS.get(weapon_id, DEFAULTS[&"textbook_grenade"] if gadget_for(weapon_id) == &"textbook" else DEFAULTS[&"bluelight_emp"])
	var p: Dictionary = (base["params"] as Dictionary).duplicate()
	var sp: Variant = stats.get("params", {})
	if sp is Dictionary:
		for k in (sp as Dictionary).keys():
			p[k] = sp[k]
	for perk_id in CODE_PERKS:
		var pp: Dictionary = perk_params(stats, perk_id)
		for k in pp.keys():
			p[k] = pp[k]
	var dmg: float = float(stats.get("damage", 0.0))
	if dmg <= 0.0:
		dmg = float(base["damage"])
	var dt: String = str(stats.get("damage_type", ""))
	if dt == "":
		dt = str(base["damage_type"])
	return {"gadget": base["gadget"], "damage": dmg, "damage_type": dt, "params": p}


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


static func server_fire(ctx, stats: Dictionary, entry: Dictionary, origin: Vector3, dir: Vector3, _params: Dictionary) -> Dictionary:
	if ctx == null:
		return {"ok": false}
	if entry.has("mag") and float(entry.get("mag", 0.0)) < 1.0:
		return {"ok": false}
	var wid: StringName = StringName(str(stats.get("id", _ctx_get(ctx, "weapon_id"))))
	var node: Node = spawn_throw(ctx, wid, stats, origin, dir)
	if node == null:
		return {"ok": false}
	return {"ok": true, "ammo": 1, "pos": origin, "gadget": str(node.get("gadget")), "uid": int(node.get("uid"))}


static func spawn_throw(ctx, weapon_id: StringName, stats: Dictionary, origin: Vector3, dir: Vector3, extra_init: Dictionary = {}) -> Node:
	var s: GDScript = load(GADGET_SCRIPT)
	if s == null:
		push_warning("throwable: ThrownGadget.gd missing")
		return null
	var parent: Node = _ctx_world(ctx)
	if parent == null:
		return null
	var r: Dictionary = resolve(weapon_id, stats)
	var d: Vector3 = dir.normalized() if dir.length_squared() > 0.0001 else Vector3.FORWARD
	var owner: Node3D = _ctx_owner(ctx)
	_hook_match(owner if owner != null else parent)
	var inherit: Vector3 = Vector3.ZERO
	if owner != null and "velocity" in owner:
		var v: Variant = owner.get("velocity")
		if v is Vector3:
			inherit = (v as Vector3) * 0.5
	var speed: float = float(stats.get("muzzle_speed", 0.0))
	if speed <= 0.0:
		speed = THROW_SPEED
	var vel: Vector3 = d * speed + Vector3(0.0, THROW_UP, 0.0) + inherit
	_uid_counter += 1
	var peer: int = _ctx_peer(ctx)
	var g: Node3D = s.new()
	var init: Dictionary = {
		"rig": _ctx_get(ctx, "rig"), "ctx": ctx, "owner": owner, "owner_peer": peer,
		"uid": peer * 100000 + 50000 + _uid_counter, "gadget": r["gadget"], "weapon_id": weapon_id,
		"damage": r["damage"], "damage_type": r["damage_type"], "params": r["params"],
		"pos": origin + d * 0.6, "vel": vel,
	}
	for k in extra_init.keys():
		init[k] = extra_init[k]
	g.call(&"setup", init)
	parent.add_child(g)
	g.global_position = init["pos"]
	return g


static func predict(rig, stats: Dictionary, _entry: Dictionary, origin: Vector3, _dir: Vector3, _params: Dictionary) -> void:
	_sfx_weapon(rig, StringName(str(stats.get("id", "textbook_grenade"))), &"fire", origin)


static func play_fx(rig, stats: Dictionary, fx: Dictionary, is_shooter: bool) -> void:
	if is_shooter:
		return
	_sfx_weapon(rig, StringName(str(stats.get("id", "textbook_grenade"))), &"fire", fx.get("pos", Vector3.ZERO))


static func replicate(rig, kind: StringName, data: Dictionary) -> void:
	if rig == null or not is_instance_valid(rig) or not (rig as Node).is_inside_tree():
		return
	if kind != NET_KIND and str(data.get("behavior", "")) != "throwable":
		return
	var mp: MultiplayerAPI = (rig as Node).multiplayer
	if mp != null and mp.multiplayer_peer != null and not (mp.multiplayer_peer is OfflineMultiplayerPeer) and mp.is_server():
		return
	var uid: int = int(data.get("uid", 0))
	var ev: String = str(data.get("ev", ""))
	var node: Node = null
	var ref: Variant = _replicas.get(uid, null)
	if ref is WeakRef:
		var o: Variant = (ref as WeakRef).get_ref()
		if is_instance_valid(o) and o is Node:
			node = o
	if ev == "spawn":
		if node != null:
			return
		var s: GDScript = load(GADGET_SCRIPT)
		if s == null:
			return
		node = s.new()
		node.call(&"setup", {"replica": true, "uid": uid, "gadget": str(data.get("gadget", "textbook")),
			"pos": data.get("pos", Vector3.ZERO), "vel": data.get("vel", Vector3.ZERO), "rig": rig,
			"params": {"radius": float(data.get("radius", 6.0)), "fuse": float(data.get("fuse", 1.0))}})
		_world_parent(rig).add_child(node)
		(node as Node3D).global_position = data.get("pos", Vector3.ZERO)
		_replicas[uid] = weakref(node)
	elif ev == "detonate":
		if node != null:
			node.call(&"apply_net", data)
		else:
			var s2: GDScript = load(GADGET_SCRIPT)
			if s2 != null:
				s2.call(&"play_detonation_fx", rig, StringName(str(data.get("gadget", "textbook"))), data.get("pos", Vector3.ZERO),
					float(data.get("radius", 6.0)), float(data.get("zone_sec", 0.0)), float(data.get("zone_radius", 6.0)))
		_replicas.erase(uid)


static func reset_state() -> void:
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


static func _world_parent(rig: Node) -> Node:
	var tree: SceneTree = rig.get_tree()
	return tree.current_scene if tree.current_scene != null else tree.root


static func _sfx_weapon(rig, wid: StringName, event: StringName, pos: Vector3) -> void:
	if rig == null or not is_instance_valid(rig) or not (rig as Node).is_inside_tree():
		return
	if (rig as Node).has_method(&"sfx_weapon"):
		(rig as Node).call(&"sfx_weapon", wid, event, pos)
		return
	var ad: Node = (rig as Node).get_node_or_null(^"/root/AudioDirector")
	if ad != null and ad.has_method(&"play_weapon"):
		ad.call(&"play_weapon", wid, event, pos)
