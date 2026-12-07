extends RefCounted
## Resolves how the host spawns/despawns enemies (no class_name; preload this file).
## Order: (a) node in group "enemy_spawn_api" with spawn_enemy(type, pos, opts) -> Node
##        (b) /root/Net.spawn_entity(&"enemy", {t, p, boss, m, x}) when the type (or an alias) is registered
##        (c) OFFLINE ONLY: instance core/Schemas.gd ENEMY_SCENE_PATHS through ALIAS_SCHEMA under World/Enemies.

const Scaling := preload("res://gameplay/match/Scaling.gd")

const BOSS_IDS: Array[StringName] = [
	&"hydra_pump", &"apollo_mech", &"gridiron_juggernaut", &"phantom_elliott", &"union_mainframe", &"carillon_overlord",
]

## Canonical type -> Schemas.ENEMY_SCENE_PATHS key (offline fallback only).
const ALIAS_SCHEMA: Dictionary = {
	&"scooter": &"enemy_star_stalker",
	&"delivery_bot": &"enemy_star_stalker",
	&"spotlight_drone": &"enemy_valkyrie_drone",
	&"boiler_hound": &"enemy_boiler_hound",
	&"hotbox_mortar": &"enemy_hotbox_mortar",
}
const SCHEMA_DEFAULT: StringName = &"enemy_star_stalker"
const SCHEMA_BOSS: StringName = &"boss_pete_omega"

## Alternative ids we try against the Net registry if the canonical id isn't registered.
const ALIAS_NET: Dictionary = {
	&"scooter": [&"scooter_swarmer", &"enemy_scooter"],
	&"delivery_bot": [&"starship", &"star_stalker", &"enemy_star_stalker", &"enemy_delivery_bot"],
	&"spotlight_drone": [&"drone", &"valkyrie_drone", &"enemy_valkyrie_drone"],
	&"groundskeeper": [&"leaf_blower", &"enemy_groundskeeper"],
	&"ta_bot": [&"ta_proctor", &"enemy_ta_bot"],
	&"sniper": [&"powerpoint_sniper", &"enemy_sniper"],
	&"boiler_hound": [&"hound", &"heavy_quad_mech", &"enemy_boiler_hound"],
	&"sentry": [&"turnstile_sentry", &"enemy_sentry"],
	&"hotbox_mortar": [&"mortar", &"enemy_hotbox_mortar"],
	&"detour_dozer": [&"dozer", &"enemy_detour_dozer"],
	&"gridiron_juggernaut": [&"boss_pete_omega", &"pete_omega"],
}

var last_path: StringName = &""          # &"api" | &"net" | &"offline" | &"none" (debug)
var path_counts: Dictionary = {}
var _entity_counter: int = 0


static func is_boss_type(type: StringName) -> bool:
	return type in BOSS_IDS


static func _tree() -> SceneTree:
	var loop := Engine.get_main_loop()
	return loop as SceneTree if loop is SceneTree else null


func find_spawn_api() -> Node:
	var tree := _tree()
	if tree == null:
		return null
	for n: Node in tree.get_nodes_in_group(&"enemy_spawn_api"):
		if is_instance_valid(n) and n.has_method(&"spawn_enemy") and not n.is_queued_for_deletion():
			return n
	return null


func _net() -> Node:
	var tree := _tree()
	return tree.root.get_node_or_null("Net") if tree != null else null


static func is_offline() -> bool:
	var tree := _tree()
	if tree == null:
		return true
	var mp: MultiplayerAPI = tree.root.multiplayer
	if mp == null or mp.multiplayer_peer == null:
		return true
	return mp.multiplayer_peer is OfflineMultiplayerPeer


## Returns the Net type id to use for `type`, or &"" if nothing is registered.
func net_type_for(type: StringName) -> StringName:
	var net := _net()
	if net == null or not net.has_method(&"spawn_entity") or not net.has_method(&"get_spawnable"):
		return &""
	if net.call(&"get_spawnable", &"enemy", type) != null:
		return type
	for alt: StringName in ALIAS_NET.get(type, []):
		if net.call(&"get_spawnable", &"enemy", alt) != null:
			return alt
	return &""


func schema_key_for(type: StringName) -> StringName:
	if is_boss_type(type):
		return SCHEMA_BOSS
	return ALIAS_SCHEMA.get(type, SCHEMA_DEFAULT)


## Spawns one enemy on the host. opts: {tag, target_pos, boss, players}. Returns the node or null.
func spawn(type: StringName, pos: Vector3, opts: Dictionary, world: Node, players: int) -> Node:
	var boss: bool = bool(opts.get("boss", is_boss_type(type)))
	var mult: float = Scaling.get_value(&"boss_hp", players) if boss else Scaling.hp_mult_for(type, players)
	# (a) Enemies-team spawn API
	var api := find_spawn_api()
	if api != null:
		var o: Dictionary = _api_opts(api, opts, boss, players, mult)
		var n: Variant = api.call(&"spawn_enemy", type, pos, o)
		var fin := _api_finish(api, n, type, players, boss)
		if fin != null:
			return fin
	# (b) Net registry
	var net_t := net_type_for(type)
	if net_t != &"":
		var x: Dictionary = {}
		if opts.has("tag"):
			x["tag"] = StringName(str(opts["tag"]))
		if opts.get("target_pos") is Vector3:
			x["target_pos"] = opts["target_pos"]
		x["wd_type"] = type
		var data := {t = net_t, p = pos, boss = boss, m = mult, x = x}
		if opts.get("target_pos") is Vector3:
			data["wd_target_pos"] = opts["target_pos"]
		var sid := raid_stop_of(opts)
		if sid != "":
			data["raid_stop_id"] = sid
		var n2: Variant = _net().call(&"spawn_entity", &"enemy", data)
		if n2 is Node and is_instance_valid(n2):
			(n2 as Node).set_meta(&"wd_scaled", true)  # Net data.m already scaled HP (EnemyBase.apply_spawn_data)
			apply_scaling(n2 as Node, type, players, boss)
			_count(&"net")
			return n2 as Node
	# (c) offline-only fallback
	if is_offline():
		var n3 := _spawn_offline(type, pos, boss, mult, opts, world)
		if n3 != null:
			_count(&"offline")
			return n3
	_count(&"none")
	return null


func _count(p: StringName) -> void:
	last_path = p
	path_counts[p] = int(path_counts.get(p, 0)) + 1


func _api_opts(api: Node, opts: Dictionary, boss: bool, players: int, mult: float) -> Dictionary:
	var o: Dictionary = opts.duplicate()
	o["boss"] = boss
	o["players"] = players
	o["hp_mult"] = mult
	if opts.get("target_pos") is Vector3:
		o["wd_target_pos"] = opts["target_pos"]
	var stop_id := raid_stop_of(opts)
	if stop_id != "":
		o["raid_stop_id"] = stop_id
	# EnemyService (entities/enemies) caps by its own player count: keep it in sync with ours.
	if api.has_method(&"apply_player_scaling"):
		api.call(&"apply_player_scaling", players)
	return o


func _api_finish(api: Node, n: Variant, type: StringName, players: int, boss: bool) -> Node:
	if not (n is Node) or not is_instance_valid(n):
		return null
	var nn := n as Node
	# EnemyService forwards hp_mult as data.m -> EnemyBase.apply_spawn_data (applied on the
	# first physics tick). Only scale ourselves when the API/enemy clearly can't.
	var api_scales: bool = api != null and is_instance_valid(api) and api.has_method(&"apply_player_scaling")
	if api_scales or nn.has_method(&"apply_spawn_data") or nn.has_method(&"apply_hp_multiplier"):
		nn.set_meta(&"wd_scaled", true)
	apply_scaling(nn, type, players, boss)
	_count(&"api")
	return nn


# ---------------------------------------------------------------- budgeted spawn queue
## True when the spawn API offers EnemyService.queue_spawn (spawns spread over frames).
func can_queue() -> bool:
	var api := find_spawn_api()
	return api != null and api.has_method(&"queue_spawn")


## Enqueues one spawn on EnemyService.queue_spawn. `cb` is called as cb.call(node_or_null, ticket)
## after the service spawns it (node already finished: metas/scaling). Returns the ticket, or -1
## when there is no queue (caller should spawn synchronously instead).
func queue(type: StringName, pos: Vector3, opts: Dictionary, players: int, cb: Callable) -> int:
	var api := find_spawn_api()
	if api == null or not api.has_method(&"queue_spawn"):
		return -1
	var boss: bool = bool(opts.get("boss", is_boss_type(type)))
	var mult: float = Scaling.get_value(&"boss_hp", players) if boss else Scaling.hp_mult_for(type, players)
	var o: Dictionary = _api_opts(api, opts, boss, players, mult)
	var wapi: WeakRef = weakref(api)
	var wrapper := func(n: Variant, ticket: int) -> void:
		var a: Variant = wapi.get_ref()
		var fin: Node = _api_finish(a as Node if a is Node else null, n, type, players, boss)
		if cb.is_valid():
			cb.call(fin, ticket)
	var t: Variant = api.call(&"queue_spawn", type, pos, o, wrapper)
	return int(t) if (t is int) else -1


func cancel_queued(ticket: int) -> int:
	if ticket < 0:
		return 0  # never clear the whole service queue (other systems use it)
	var api := find_spawn_api()
	if api == null or not api.has_method(&"cancel_queued"):
		return 0
	var r: Variant = api.call(&"cancel_queued", ticket)
	return int(r) if r is int else 0


func pending_spawn_count() -> int:
	var api := find_spawn_api()
	if api == null or not api.has_method(&"pending_spawn_count"):
		return 0
	var r: Variant = api.call(&"pending_spawn_count")
	return int(r) if r is int else 0


## "raid_<stop>" / "capture_<stop>" tags (RaidResponder) -> stop id, else "" (explicit opts.raid_stop_id wins).
static func raid_stop_of(opts: Dictionary) -> String:
	if opts.has("raid_stop_id"):
		return str(opts["raid_stop_id"])
	var tag := str(opts.get("tag", ""))
	for pre: String in ["raid_", "capture_"]:
		if tag.begins_with(pre) and tag.length() > pre.length():
			return tag.substr(pre.length())
	return ""


func _spawn_offline(type: StringName, pos: Vector3, boss: bool, mult: float, opts: Dictionary, world: Node) -> Node:
	var key := schema_key_for(type)
	var paths: Dictionary = Schemas.ENEMY_SCENE_PATHS
	var path: String = str(paths.get(key, paths.get(SCHEMA_DEFAULT, "")))
	if path == "" or not ResourceLoader.exists(path):
		return null
	var ps: PackedScene = load(path) as PackedScene
	if ps == null:
		return null
	var n: Node = ps.instantiate()
	if n == null:
		return null
	_entity_counter += 1
	n.name = "%s_wd%d" % [String(type), _entity_counter]
	var x: Dictionary = {wd_type = type}
	if opts.get("target_pos") is Vector3:
		x["target_pos"] = opts["target_pos"]
	if n.has_method(&"apply_spawn_data"):
		var sd := {t = type, p = pos, id = 900000 + _entity_counter, boss = boss, m = mult, x = x}
		if opts.get("target_pos") is Vector3:
			sd["wd_target_pos"] = opts["target_pos"]
		n.call(&"apply_spawn_data", sd)
		n.set_meta(&"wd_scaled", true)  # EnemyBase applies data.m on its first host physics tick
	elif n is Node3D:
		(n as Node3D).position = pos
	var parent := _enemies_parent(world)
	if parent == null:
		n.free()
		return null
	parent.add_child(n)
	if n is Node3D and (n as Node3D).is_inside_tree():
		(n as Node3D).global_position = pos
	return n


func _enemies_parent(world: Node) -> Node:
	if world == null or not is_instance_valid(world):
		var tree := _tree()
		world = tree.root.get_node_or_null("World") if tree != null else null
	if world == null:
		return null
	var p: Node = world.get_node_or_null("Enemies")
	if p == null:
		p = Node3D.new()
		p.name = "Enemies"
		world.add_child(p)
	return p


## Applies GDD §8 HP scaling once. Uses the enemy's own apply_player_scaling(players) when present.
func apply_scaling(node: Node, type: StringName, players: int, boss: bool = false) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.has_meta(&"wd_scaled") and bool(node.get_meta(&"wd_scaled")):
		return
	node.set_meta(&"wd_scaled", true)
	if node.has_method(&"apply_player_scaling"):
		node.call(&"apply_player_scaling", players)
		return
	var mult: float = Scaling.get_value(&"boss_hp", players) if boss else Scaling.hp_mult_for(type, players)
	if absf(mult - 1.0) < 0.0001:
		return
	for pair: Array in [[&"max_hp", &"hp"], [&"max_shield", &"shield"]]:
		var mk: StringName = pair[0]
		var ck: StringName = pair[1]
		var mv: Variant = node.get(mk)
		if mv is float or mv is int:
			node.set(mk, float(mv) * mult)
			if node.get(ck) is float or node.get(ck) is int:
				node.set(ck, float(mv) * mult)
		else:
			var cv: Variant = node.get(ck)
			if cv is float or cv is int:
				node.set(ck, float(cv) * mult)


static func is_alive(node: Variant) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	var n := node as Node
	if n == null or n.is_queued_for_deletion() or not n.is_inside_tree():
		return false
	var d: Variant = n.get("is_dead")
	if d is bool and bool(d):
		return false
	if n.has_method(&"is_alive"):
		return bool(n.call(&"is_alive"))
	var hp: Variant = n.get("hp")
	if (hp is float or hp is int) and float(hp) <= 0.0:
		return false
	return true


## Removes an enemy without a kill (no bounty). Replicates via Net when available.
func despawn(node: Variant) -> void:
	if node == null or not is_instance_valid(node):
		return
	var n := node as Node
	if n == null or n.is_queued_for_deletion():
		return
	var net := _net()
	if net != null and net.has_method(&"despawn_entity") and not is_offline():
		net.call(&"despawn_entity", n)
		if n.is_queued_for_deletion():
			return
	n.queue_free()


## Kills an enemy through its damage path (bounties/FX fire). Falls back to despawn.
func kill(node: Variant) -> void:
	if not is_alive(node):
		despawn(node)
		return
	var n := node as Node
	if n.has_method(&"apply_damage"):
		var p: Vector3 = (n as Node3D).global_position if n is Node3D else Vector3.ZERO
		n.call(&"apply_damage", 1.0e7, &"true", null, p)
		if is_alive(n):
			despawn(n)
	else:
		despawn(n)
