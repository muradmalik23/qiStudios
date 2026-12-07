extends RefCounted
## net_mount (docs/pve/ARCHITECTURE.md §8, net/NET_SPEC.md "net_mount.gd"). Owner: Net team.
##
## Called on host AND clients after the match world is built: `mount(world)`.
## - Ensures Players/Enemies/Pickups/Vehicles containers + their MultiplayerSpawners (direct children
##   of the world, identical names on every peer) and installs the spawn functions BEFORE any spawn.
## - Host spawns one player per Net.players id once every peer reported level-ready.
## - Every peer announces spawned players (EventBus.player_spawned / local_player_ready) and prints
##   the NET_SPAWNED / NET_MATCH_READY lines the LAN harness greps.
## Never references Net/EventBus globals by identifier (they may not be registered as autoloads).

const PLAYER_SCENE_PATH: String = "res://entities/player/Player.tscn"
const FALLBACK_SPAWN_POS: Vector3 = Vector3(0.0, 0.3, 42.0)
const SPAWN_SPACING: float = 2.5
const STATE_NODE_NAME: String = "NetMountState"

## [container, spawner, kind]
const LAYOUT: Array = [
	["Players", "PlayerSpawner", &"player"],
	["Enemies", "EnemySpawner", &"enemy"],
	["Pickups", "PickupSpawner", &"pickup"],
	["Vehicles", "VehicleSpawner", &"vehicle"],
]


static func mount(world: Node3D) -> void:
	if world == null or not is_instance_valid(world):
		push_warning("net_mount: no world")
		return
	var old: Node = world.get_node_or_null(STATE_NODE_NAME)
	if old != null:
		push_warning("net_mount: already mounted on %s" % world.name)
		return
	var state := MountState.new()
	state.name = STATE_NODE_NAME
	state.world = world
	var spawners: Dictionary = {}
	for entry in LAYOUT:
		var cname: String = entry[0]
		var sname: String = entry[1]
		var kind: StringName = entry[2]
		var container: Node = world.get_node_or_null(cname)
		if container == null:
			var c3 := Node3D.new()
			c3.name = cname
			world.add_child(c3)
			container = c3
		var sp: MultiplayerSpawner = world.get_node_or_null(sname) as MultiplayerSpawner
		if sp == null:
			sp = MultiplayerSpawner.new()
			sp.name = sname
			sp.spawn_path = NodePath("../" + cname)
			world.add_child(sp)
		elif sp.spawn_path.is_empty():
			sp.spawn_path = sp.get_path_to(container)
		# Spawn functions must be set on every peer before any spawn packet arrives.
		if kind == &"player":
			sp.spawn_function = state._spawn_player
			sp.spawned.connect(state._on_remote_spawned)
		else:
			sp.spawn_function = state._spawn_entity.bind(kind)
		spawners[kind] = sp
	state.spawners = spawners
	world.add_child(state)
	state.start()


class MountState extends Node:
	var world: Node3D = null
	var spawners: Dictionary = {}
	var _player_scene: PackedScene = null
	var _match_ready_printed: bool = false
	var _local_node: Node = null
	var _suppress_player_spawn: bool = false
	var _offline_fallback: bool = false

	func _net() -> Node:
		return get_node_or_null("/root/Net")

	func _players_node() -> Node:
		return world.get_node_or_null("Players") if is_instance_valid(world) else null

	func start() -> void:
		var net: Node = _net()
		if net != null and net.has_method("bind_spawners"):
			net.call("bind_spawners", spawners)
		var legacy: bool = world.get_node_or_null("Player") != null
		if legacy:
			print("NET_WARN legacy Player node present")
		var in_match: bool = net != null and bool(net.get("in_match"))
		_offline_fallback = not in_match
		if _offline_fallback and legacy:
			# World loaded directly with the old single Player: do not add a second controllable player.
			_suppress_player_spawn = true
		if net != null:
			if not net.is_connected("player_list_changed", _check_match_ready):
				net.connect("player_list_changed", _check_match_ready)
			if world.multiplayer.is_server():
				net.connect("all_peers_level_ready", _on_all_peers_level_ready)
		if world.multiplayer.is_server():
			world.multiplayer.peer_disconnected.connect(_on_peer_disconnected)
		if net == null:
			# No Net at all: single player, spawn immediately.
			if world.multiplayer.is_server() and not _suppress_player_spawn:
				call_deferred("_spawn_all", [1])
			return
		if _offline_fallback and world.multiplayer.is_server():
			var pl: Variant = net.get("players")
			if (pl is Dictionary and (pl as Dictionary).is_empty()) and net.has_method("start_offline"):
				if not bool(net.call("is_online")):
					net.call("start_offline", "")
		net.call_deferred("report_level_ready")

	func _exit_tree() -> void:
		var net: Node = _net()
		if net != null:
			if net.is_connected("player_list_changed", _check_match_ready):
				net.disconnect("player_list_changed", _check_match_ready)
			if net.is_connected("all_peers_level_ready", _on_all_peers_level_ready):
				net.disconnect("all_peers_level_ready", _on_all_peers_level_ready)
		if is_instance_valid(world) and world.multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
			world.multiplayer.peer_disconnected.disconnect(_on_peer_disconnected)

	# ---------------- host ----------------

	func _on_all_peers_level_ready(peer_ids: Array) -> void:
		if _suppress_player_spawn:
			return
		_spawn_all(peer_ids)

	func _spawn_all(peer_ids: Array) -> void:
		if not is_instance_valid(world) or not world.multiplayer.is_server():
			return
		var sp: MultiplayerSpawner = spawners.get(&"player", null)
		var players_node: Node = _players_node()
		if sp == null or players_node == null:
			return
		var ids: Array = []
		for i in peer_ids:
			ids.append(int(i))
		var net: Node = _net()
		if net != null:
			var pl: Variant = net.get("players")
			if pl is Dictionary:
				for k in (pl as Dictionary).keys():
					if not ids.has(int(k)):
						ids.append(int(k))
		ids.sort()
		var points: Array = _spawn_points()
		for slot in ids.size():
			var id: int = ids[slot]
			if players_node.get_node_or_null(str(id)) != null:
				continue
			var xf: Dictionary = _slot_transform(points, slot, ids.size())
			var node: Node = sp.spawn({"id": id, "pos": xf.pos, "yaw": xf.yaw})
			if node != null:
				call_deferred("_announce", node)

	func _on_peer_disconnected(id: int) -> void:
		var players_node: Node = _players_node()
		if players_node == null:
			return
		var n: Node = players_node.get_node_or_null(str(id))
		if n != null and not n.is_queued_for_deletion():
			n.queue_free()
		call_deferred("_check_match_ready")

	# ---------------- spawn functions (all peers) ----------------

	func _spawn_player(data: Variant) -> Node:
		var d: Dictionary = data if data is Dictionary else {"id": int(data)}
		var id: int = int(d.get("id", 1))
		if _player_scene == null:
			_player_scene = load(PLAYER_SCENE_PATH) as PackedScene
		var node: Node = null
		if _player_scene != null:
			node = _player_scene.instantiate()
		if node == null:
			push_error("net_mount: could not instantiate %s" % PLAYER_SCENE_PATH)
			node = Node3D.new()
		node.name = str(id)
		node.set_meta("net_peer_id", id)
		if "peer_id" in node:
			node.set("peer_id", id)
		var input_node: Node = node.get_node_or_null("Input")
		if input_node != null:
			input_node.set_multiplayer_authority(id)
		if node is Node3D:
			var pos: Variant = d.get("pos", FALLBACK_SPAWN_POS)
			(node as Node3D).position = pos if pos is Vector3 else FALLBACK_SPAWN_POS
			(node as Node3D).rotation = Vector3(0.0, float(d.get("yaw", 0.0)), 0.0)
		if not node.is_in_group(&"player"):
			node.add_to_group(&"player")
		return node

	func _spawn_entity(data: Variant, kind: StringName) -> Node:
		var d: Dictionary = data if data is Dictionary else {}
		var t: String = String(d.get("t", ""))
		var id: int = int(d.get("id", 0))
		var node: Node = null
		var net: Node = _net()
		var src: Variant = null
		if net != null and net.has_method("get_spawnable"):
			src = net.call("get_spawnable", kind, StringName(t))
		if src is String:
			var ps: PackedScene = load(String(src)) as PackedScene
			if ps != null:
				node = ps.instantiate()
		elif src is Callable and (src as Callable).is_valid():
			var r: Variant = (src as Callable).call(d)
			if r is Node:
				node = r
		if node == null:
			push_warning("net_mount: unknown %s type '%s' (not registered on this peer); placeholder used" % [kind, t])
			node = Node3D.new()
		node.name = ("%s_%d" % [t, id]).validate_node_name()
		if node is Node3D:
			var p: Variant = d.get("p", Vector3.ZERO)
			if p is Vector3:
				(node as Node3D).position = p
		node.set_meta("net_spawn_data", d)
		if node.has_method("apply_spawn_data"):
			node.call("apply_spawn_data", d)
		return node

	# ---------------- announce (all peers) ----------------

	func _on_remote_spawned(node: Node) -> void:
		call_deferred("_announce", node)

	func _announce(node: Node) -> void:
		if not is_instance_valid(node) or not node.is_inside_tree():
			return
		var peer: int = int(node.get("peer_id")) if ("peer_id" in node) else int(node.get_meta("net_peer_id", str(node.name).to_int()))
		var me: int = world.multiplayer.get_unique_id()
		var is_local: bool = peer == me
		var count: int = _player_count()
		print("NET_SPAWNED peer=%d local=%s count=%d" % [peer, "true" if is_local else "false", count])
		var nt: Node = _net()
		if nt != null and nt.has_method("note_player_spawned"):
			nt.call("note_player_spawned", is_local, count)
		var eb: Node = get_node_or_null("/root/EventBus")
		if eb != null:
			if eb.has_signal("player_spawned"):
				eb.emit_signal("player_spawned", peer, node)
			if is_local and eb.has_signal("local_player_ready"):
				eb.emit_signal("local_player_ready", node)
		if is_local:
			_local_node = node
		_check_match_ready()

	func _player_count() -> int:
		var players_node: Node = _players_node()
		if players_node == null:
			return 0
		var n: int = 0
		for c in players_node.get_children():
			if not c.is_queued_for_deletion():
				n += 1
		return n

	func _check_match_ready() -> void:
		if _match_ready_printed or not is_instance_valid(_local_node) or not is_instance_valid(world):
			return
		var expected: int = 1
		var net: Node = _net()
		if net != null:
			var pl: Variant = net.get("players")
			if pl is Dictionary:
				expected = maxi(1, (pl as Dictionary).size())
		if _player_count() < expected:
			return
		_match_ready_printed = true
		print("NET_MATCH_READY local=%d players=%d" % [world.multiplayer.get_unique_id(), expected])
		if net != null and net.has_method("note_match_ready"):
			net.call("note_match_ready", world.multiplayer.get_unique_id(), _player_count())

	# ---------------- spawn points ----------------

	func _spawn_points() -> Array:
		var out: Array = []
		if world.has_method("get_player_spawn_points"):
			var r: Variant = world.call("get_player_spawn_points")
			if r is Array:
				for e in (r as Array):
					if e is Transform3D:
						out.append({"pos": (e as Transform3D).origin, "yaw": (e as Transform3D).basis.get_euler().y})
					elif e is Vector3:
						out.append({"pos": e, "yaw": _default_yaw()})
		if out.is_empty() and world.is_inside_tree():
			for n in world.get_tree().get_nodes_in_group(&"player_spawn"):
				if n is Node3D and (n as Node3D).is_inside_tree():
					out.append({"pos": (n as Node3D).global_position, "yaw": (n as Node3D).global_rotation.y})
		if out.is_empty():
			var pos: Vector3 = FALLBACK_SPAWN_POS
			var scr: Script = world.get_script() as Script
			if scr != null:
				var consts: Dictionary = scr.get_script_constant_map()
				if consts.get("DEFAULT_PLAYER_SPAWN_POS", null) is Vector3:
					pos = consts["DEFAULT_PLAYER_SPAWN_POS"]
			out.append({"pos": pos, "yaw": _default_yaw()})
		return out

	func _default_yaw() -> float:
		var scr: Script = world.get_script() as Script
		if scr != null:
			var v: Variant = scr.get_script_constant_map().get("DEFAULT_PLAYER_SPAWN_YAW", 0.0)
			if v is float or v is int:
				return float(v)
		return 0.0

	func _slot_transform(points: Array, slot: int, total: int) -> Dictionary:
		if points.size() >= 2:
			var base: Dictionary = points[slot % points.size()]
			var ring: int = floori(float(slot) / float(points.size()))
			var p: Vector3 = base.pos
			if ring > 0:
				var ang: float = float(ring) * 2.1
				p += Vector3(cos(ang), 0.0, sin(ang)) * SPAWN_SPACING
			return {"pos": p, "yaw": float(base.yaw)}
		var b: Dictionary = points[0]
		var yaw: float = float(b.yaw)
		# Line perpendicular to facing, centred on the base point.
		var right: Vector3 = Vector3(cos(yaw), 0.0, -sin(yaw))
		var off: float = (float(slot) - float(total - 1) * 0.5) * SPAWN_SPACING
		return {"pos": (b.pos as Vector3) + right * off, "yaw": yaw}
