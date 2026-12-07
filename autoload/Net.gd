extends Node
## Net (autoload at /root/Net). Owner: Net team. Binding spec: net/NET_SPEC.md, docs/pve/ARCHITECTURE.md §3.
##
## ENet host/join for 1-5 player LAN co-op, the authoritative `players` dictionary, lobby state
## (ready / loadout / names / colors), match scene loading on every peer, the level-ready barrier,
## the generic network spawn registry and CLI flags for automated tests.
##
## Same code online and offline: single player uses OfflineMultiplayerPeer (is_server() == true,
## unique id 1). The peer is NEVER set to null.
## Other autoloads (LanDiscovery, EventBus, Settings) are only reached via get_node_or_null.
## Works both as a registered autoload and as a plain child of /root named "Net" (net/NetBoot.tscn).

signal player_list_changed
signal connection_succeeded
signal connection_failed(reason: String)
signal session_ended(reason: String)
signal peer_joined(peer_id: int, player_name: String)
signal peer_left(peer_id: int, player_name: String)
signal match_loading(scene_path: String, mode: String)
signal all_peers_level_ready(peer_ids: Array)
signal toast(text: String, kind: StringName)
## Host-chosen lobby options (mode, difficulty), synced host -> all clients.
signal match_options_changed(options: Dictionary)

const PORT: int = 24565
const LOADOUT_SCRIPT_PATH: String = "res://entities/weapons/Loadout.gd"
const GAME_PORT: int = PORT  # legacy alias (Foundation stub)
const DISCOVERY_PORT: int = 24566
const MAX_PLAYERS: int = 5
const MAX_CLIENTS: int = 4
const PROTOCOL_VERSION: int = 1
const GAME_ID: String = "BOILERDOWN"
const MATCH_SCENE: String = "res://world/PurdueOneToOneWorld.tscn"
const LOBBY_SCENE: String = "res://ui/frontend/Lobby.tscn"
const FRONTEND_SCENE: String = "res://ui/frontend/FrontEnd.tscn"
const LEGACY_TITLE_SCENE: String = "res://ui/TitleScreen.tscn"

const MODES: Array[String] = ["short", "full", "dead"]
const DIFFICULTIES: Array[String] = ["easy", "normal", "hard"]
const MAX_NAME_LEN: int = 16
const CONNECT_TIMEOUT_MS: int = 8000
const REGISTER_TIMEOUT_MS: int = 6000
const UNREGISTERED_PEER_TIMEOUT_MS: int = 10000
const LEVEL_READY_TIMEOUT_MS: int = 60000
const REJECT_DISCONNECT_DELAY: float = 1.0
const RATE_LIMIT_PER_SEC: int = 4
const AUTOSTART_SETTLE_MS: int = 1000
const PING_BROADCAST_MS: int = 2000
const PENDING_TOAST_TTL_MS: int = 20000
const ENET_TIMEOUT_LIMIT: int = 0
const ENET_TIMEOUT_MIN_MS: int = 5000
const ENET_TIMEOUT_MAX_MS: int = 20000

## peer_id:int -> {name:String, ready:bool, color:int, loadout:Dictionary}
var players: Dictionary = {}
## Parsed user args (after `--`), keys without leading "--"; flag-only -> true.
var cli: Dictionary = {}
var in_match: bool = false
## {mode:String, seed:int, skip_intro:bool, scene:String}
var match_config: Dictionary = {}
## {mode:String, difficulty:String}. Host-authoritative; sent to clients on join and on change.
var match_options: Dictionary = {"mode": "short", "difficulty": "normal"}
var _opts_synced: bool = false  # client: first options packet of this session received
var last_error: String = ""

# "offline" (no session) | "offline_session" | "hosting" | "joining" | "connected" | "registered"
var _state: String = "offline"
var _join_ip: String = ""
var _join_port: int = PORT
var _pending_name: String = "Player"
var _connect_deadline_ms: int = -1
var _register_deadline_ms: int = -1
var _unregistered: Dictionary = {}  # host: peer_id -> deadline ms
var _rejected: bool = false

var _ready_set: Dictionary = {}
var _all_ready_emitted: bool = false
var _level_ready_reported: bool = false
var _level_wait_deadline_ms: int = -1

var _loading_path: String = ""
var _load_gen: int = 0      # bumped on session reset / return to lobby; stale loads are drained+discarded
var _loading_gen: int = 0
var _stale_loads: Array[String] = []
var _spawn_queue: Array = []  # host: [kind, data] queued until all_peers_level_ready
var _rate: Dictionary = {}     # host: peer_id -> [window_start_ms, count]

var _pending_toast: Dictionary = {}

var _autostart_armed: bool = false
var _autostart_at_ms: int = -1
var _quit_deadline_ms: int = -1
var _quit_done: bool = false

var _pings: Dictionary = {}
var _next_ping_ms: int = 0

# Spawn registry: kind(StringName) -> {type_id(StringName) -> String scene path | Callable(data)->Node}
var _registry: Dictionary = {}
# kind(StringName) -> WeakRef(MultiplayerSpawner), bound by net_mount for the current match world.
var _spawners: Dictionary = {}
var _entity_counter: int = 0

# SceneMultiplayer auth handshake. Peers are only admitted (and only then receive RPCs / spawn
# replication) after the host validated game id / version / full / in_match.
var _authenticating: Dictionary = {}  # host: peer_id -> true while pending (incl. rejected, until dropped)
var _auth_names: Dictionary = {}      # host: peer_id -> name accepted at auth, until _rpc_register

# Session role cache (survives leave(), used by NET_SUMMARY).
var _session_role: String = ""  # "host" | "client" | "offline"
var _session_id: int = 0
# Match-ready bookkeeping (reported by net_mount via note_match_ready()).
var _mr_reached: bool = false
var _mr_count: int = 0
var _mr_players: int = 0
var _mr_local_spawned: bool = false
var _was_in_match: bool = false

# ==============================================================================
# Lifecycle
# ==============================================================================

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not (multiplayer.multiplayer_peer is OfflineMultiplayerPeer) and not (multiplayer.multiplayer_peer is ENetMultiplayerPeer):
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if multiplayer is SceneMultiplayer:
		var sm: SceneMultiplayer = multiplayer as SceneMultiplayer
		sm.auth_callback = _auth_callback
		sm.auth_timeout = float(REGISTER_TIMEOUT_MS) / 1000.0
		# Clients only ever talk to the host (input/requests go to peer 1); no client<->client relay.
		sm.server_relay = false
		if not sm.peer_authenticating.is_connected(_on_peer_authenticating):
			sm.peer_authenticating.connect(_on_peer_authenticating)
		if not sm.peer_authentication_failed.is_connected(_on_peer_authentication_failed):
			sm.peer_authentication_failed.connect(_on_peer_authentication_failed)
	else:
		push_warning("Net: multiplayer is not SceneMultiplayer; auth handshake disabled")
	# Connect ONCE; handlers branch on _state.
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	if not multiplayer.peer_disconnected.is_connected(_on_peer_disconnected):
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	if not multiplayer.connected_to_server.is_connected(_on_connected_to_server):
		multiplayer.connected_to_server.connect(_on_connected_to_server)
	if not multiplayer.connection_failed.is_connected(_on_connection_failed):
		multiplayer.connection_failed.connect(_on_connection_failed)
	if not multiplayer.server_disconnected.is_connected(_on_server_disconnected):
		multiplayer.server_disconnected.connect(_on_server_disconnected)
	_parse_cli()
	_pending_name = _sanitize_name(_default_name(), -1)
	set_process(true)
	call_deferred("_run_cli_actions")


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	_poll_scene_load()
	# Client: connect attempt timeout.
	if _state == "joining" and _connect_deadline_ms > 0 and now >= _connect_deadline_ms:
		_connect_deadline_ms = -1
		_fail_connection("Host not responding at %s" % _join_ip)
	# Client: connected but never received the player list.
	if _state == "connected" and _register_deadline_ms > 0 and now >= _register_deadline_ms:
		_register_deadline_ms = -1
		_fail_connection("Host at %s did not answer the handshake" % _join_ip)
	if _state == "hosting":
		_process_host(now)
	# Autostart (host / offline).
	if _autostart_at_ms > 0 and now >= _autostart_at_ms:
		_autostart_at_ms = -1
		if _autostart_armed and is_host() and not in_match and players.size() >= _expect():
			_autostart_armed = false
			start_match(_cli_mode(), true)
	if _quit_deadline_ms > 0 and not _quit_done and now >= _quit_deadline_ms:
		_quit_with_summary()


func _process_host(now: int) -> void:
	# Drop connected peers that never registered.
	for id_v in _unregistered.keys():
		var id: int = int(id_v)
		if players.has(id):
			_unregistered.erase(id)
		elif now >= int(_unregistered[id]):
			_unregistered.erase(id)
			_disconnect_peer_now(id)
	# Level-ready wait timeout: kick stragglers and proceed.
	if in_match and not _all_ready_emitted and _level_wait_deadline_ms > 0 and now >= _level_wait_deadline_ms:
		_level_wait_deadline_ms = -1
		var kicked: bool = false
		for id_v in players.keys():
			var pid: int = int(id_v)
			if pid == 1 or _ready_set.has(pid):
				continue
			var pname: String = get_player_name(pid)
			_toast("%s took too long to load and was dropped" % pname, &"warn")
			_kick(pid, "Timed out loading the match")
			players.erase(pid)
			peer_left.emit(pid, pname)
			kicked = true
		if kicked:
			_sync_players()
		_check_all_ready()
	# Ping table for clients' HUD.
	if now >= _next_ping_ms:
		_next_ping_ms = now + PING_BROADCAST_MS
		if players.size() > 1:
			var table: Dictionary = {}
			for id_v in players.keys():
				table[int(id_v)] = get_ping_ms(int(id_v))
			for id_v in _remote_player_ids():
				_rpc_pings.rpc_id(id_v, table)


## Host: registered remote player ids (never authed-but-unregistered peers).
func _remote_player_ids() -> Array:
	var out: Array = []
	var connected: PackedInt32Array = multiplayer.get_peers()
	for k in players.keys():
		var id: int = int(k)
		if id != 1 and id in connected:
			out.append(id)
	return out


## Host: true if `id` may perform a rate-limited request now (RATE_LIMIT_PER_SEC per peer).
func _rate_ok(id: int) -> bool:
	var now: int = Time.get_ticks_msec()
	var r: Array = _rate.get(id, [now, 0])
	if now - int(r[0]) >= 1000:
		r = [now, 0]
	if int(r[1]) >= RATE_LIMIT_PER_SEC:
		_rate[id] = r
		return false
	r[1] = int(r[1]) + 1
	_rate[id] = r
	return true


# ==============================================================================
# Public API
# ==============================================================================

func host(player_name: String) -> Error:
	_close_peer_silent()
	var peer := ENetMultiplayerPeer.new()
	var port: int = _game_port()
	# +1 so a 5th client can still connect long enough to receive the "Squad is full" reason.
	var err: Error = peer.create_server(port, MAX_CLIENTS + 1)
	if err != OK:
		last_error = "Could not host on port %d (already in use?) [%s]" % [port, error_string(err)]
		print("NET_STATE host_failed port=%d err=%d" % [port, err])
		_toast(last_error, &"error")
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		if _state == "closing":  # an old online session was torn down above
			_state = "offline"
			players.clear()
		return err
	multiplayer.multiplayer_peer = peer
	_reset_session_vars()
	_state = "hosting"
	_begin_session("host", 1)
	_pending_name = _sanitize_name(player_name, -1)
	players = {1: _make_player(_pending_name, 0)}
	last_error = ""
	print("NET_STATE hosting port=%d" % port)
	var ld: Node = _lan()
	if ld != null:
		if ld.has_method("set_beacon_state"):
			ld.call("set_beacon_state", "lobby")
		if ld.has_method("start_beacon"):
			ld.call("start_beacon")
	_emit_players_changed()
	return OK


func join(ip: String, player_name: String) -> Error:
	_close_peer_silent()
	var addr: String = ip.strip_edges()
	var port: int = _game_port()
	if addr.is_empty():
		addr = "127.0.0.1"
	if addr.count(":") == 1:  # "ip:port"
		var parts: PackedStringArray = addr.split(":")
		addr = parts[0]
		if parts[1].is_valid_int():
			port = parts[1].to_int()
	var peer := ENetMultiplayerPeer.new()
	var err: Error = peer.create_client(addr, port)
	if err != OK:
		last_error = "Could not start connection to %s [%s]" % [addr, error_string(err)]
		print("NET_STATE join_failed ip=%s err=%d" % [addr, err])
		_toast(last_error, &"error")
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		if _state == "closing":  # an old online session was torn down above
			_state = "offline"
			players.clear()
		return err
	multiplayer.multiplayer_peer = peer
	_reset_session_vars()
	_state = "joining"
	_begin_session("client", 0)
	_join_ip = addr
	_join_port = port
	_pending_name = _sanitize_name(player_name, -1)
	players = {}
	last_error = ""
	_connect_deadline_ms = Time.get_ticks_msec() + CONNECT_TIMEOUT_MS
	print("NET_STATE joining ip=%s" % addr)
	return OK


func start_offline(player_name: String = "") -> void:
	_close_peer_silent()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_reset_session_vars()
	_state = "offline_session"
	_begin_session("offline", 1)
	if not player_name.strip_edges().is_empty():
		_pending_name = _sanitize_name(player_name, -1)
	players = {1: _make_player(_pending_name, 0)}
	print("NET_STATE offline")
	_emit_players_changed()


func leave(reason: String = "") -> void:
	var had_session: bool = _state != "offline" or not players.is_empty()
	_close_peer_silent()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_reset_session_vars()
	_state = "offline"
	players.clear()
	_pending_toast = {}
	print("NET_STATE left reason=%s" % reason)
	if had_session:
		_emit_players_changed()
	session_ended.emit(reason)


func start_match(mode: String = "short", force: bool = false) -> Error:
	if not is_host():
		last_error = "Only the host can start the match"
		return ERR_UNAUTHORIZED
	if _state == "offline" or players.is_empty():
		start_offline(_pending_name)
	if not force and not can_start():
		last_error = "Not everyone is ready"
		return ERR_UNAVAILABLE
	if not _loading_path.is_empty() and _loading_gen == _load_gen:
		return ERR_BUSY
	var m: String = mode if MODES.has(mode) else "short"
	var seed_v: int = randi() & 0x7fffffff
	var cli_seed: Variant = cli.get("seed", null)
	if cli_seed is String and String(cli_seed).is_valid_int():
		seed_v = String(cli_seed).to_int()
	var skip: bool = cli.has("skip_intro") or _settings_skip_intro()
	var scene: String = MATCH_SCENE
	var override: Variant = cli.get("match_scene", null)
	if override is String and String(override).begins_with("res://"):
		scene = String(override)
	in_match = true
	_autostart_armed = false
	var ld: Node = _lan()
	if ld != null and ld.has_method("set_beacon_state"):
		ld.call("set_beacon_state", "in_game")
	var diff: String = str(match_options.get("difficulty", "normal"))
	if not DIFFICULTIES.has(diff):
		diff = "normal"
	if is_online():
		for id in _remote_player_ids():
			_rpc_load_match.rpc_id(id, scene, m, seed_v, skip, diff)
	_rpc_load_match(scene, m, seed_v, skip, diff)
	return OK


func return_to_lobby() -> void:
	if not is_host():
		return
	in_match = false
	for id_v in players.keys():
		players[id_v]["ready"] = false
	var ld: Node = _lan()
	if ld != null and ld.has_method("set_beacon_state"):
		ld.call("set_beacon_state", "lobby")
	if is_online():
		_sync_players()
		for id in _remote_player_ids():
			_rpc_return_to_lobby.rpc_id(id)
		_rpc_return_to_lobby()
	else:
		_emit_players_changed()
		_rpc_return_to_lobby()


func set_ready(ready: bool) -> void:
	if is_host():
		_host_set_ready(1, ready)
	elif _state == "registered":
		_rpc_set_ready.rpc_id(1, ready)


func set_loadout(loadout: Dictionary) -> void:
	if is_host():
		_host_set_loadout(1, loadout)
	elif _state == "registered":
		_rpc_set_loadout.rpc_id(1, loadout)


func set_player_name(n: String) -> void:
	_pending_name = _sanitize_name(n, -1)
	if is_host():
		if players.has(1):
			players[1]["name"] = _sanitize_name(n, 1)
			_sync_players()
	elif _state == "registered":
		_rpc_set_name.rpc_id(1, n)


func can_start() -> bool:
	if not is_host() or players.is_empty():
		return false
	for id_v in players.keys():
		if int(id_v) == 1:
			continue
		if not bool(players[id_v].get("ready", false)):
			return false
	return true


## "" when START is allowed, else a human-readable reason (START button tooltip).
func can_start_reason() -> String:
	if not is_host():
		return "Only the host can start the match"
	if players.is_empty():
		return "No active session"
	if not _loading_path.is_empty() and _loading_gen == _load_gen:
		return "Match is already loading"
	var waiting: Array[String] = []
	for id_v in _sorted_ids():
		if int(id_v) == 1:
			continue
		if not bool(players[id_v].get("ready", false)):
			waiting.append(get_player_name(int(id_v)))
	if waiting.size() == 1:
		return "Waiting for %s to ready up" % waiting[0]
	if waiting.size() > 1:
		return "Waiting for %d players to ready up" % waiting.size()
	return ""


## Host only (clients are ignored). key: "mode" (short|full|dead) or "difficulty" (easy|normal|hard).
func set_match_option(key: StringName, value: Variant) -> void:
	if not is_host() or in_match:
		return
	var k: String = String(key)
	var v: String = str(value)
	if k == "mode" and not MODES.has(v):
		return
	if k == "difficulty" and not DIFFICULTIES.has(v):
		return
	if k != "mode" and k != "difficulty":
		return
	if str(match_options.get(k, "")) == v:
		return
	match_options[k] = v
	var ld: Node = _lan()
	if k == "mode" and ld != null and ld.has_method("set_beacon_mode"):
		ld.call("set_beacon_mode", v)
	_broadcast_match_options()
	# Coordinator decision: an option change un-readies everyone except the host.
	var cleared: bool = false
	for id_v in players.keys():
		if int(id_v) != 1 and bool(players[id_v].get("ready", false)):
			players[id_v]["ready"] = false
			cleared = true
	if cleared:
		print("NET_READY_CLEARED reason=option_%s" % k)
		_toast("Host changed the %s; ready up again" % k, &"info")
		_sync_players()


## Client: "ip:port" of the host we joined (or are joining); "" when not a client session.
func get_join_address() -> String:
	if _join_ip.is_empty() or not (_state == "joining" or _state == "connected" or _state == "registered"):
		return ""
	return "%s:%d" % [_join_ip, _join_port]


func get_match_options() -> Dictionary:
	return match_options.duplicate()


## Alias for the lobby (FeApi.ping_ms): RTT in ms, 0 for yourself, -1 unknown.
func get_ping(peer_id: int) -> int:
	return get_ping_ms(peer_id)


func _broadcast_match_options() -> void:
	print("NET_OPTIONS mode=%s difficulty=%s" % [match_options.get("mode", ""), match_options.get("difficulty", "")])
	if is_host() and is_online():
		for id in _remote_player_ids():
			_rpc_match_options.rpc_id(id, match_options)
	match_options_changed.emit(match_options.duplicate())


func report_level_ready() -> void:
	if not in_match:
		# World loaded directly (no start_match): treat each load as a fresh barrier.
		_ready_set.clear()
		_all_ready_emitted = false
		_level_ready_reported = false
	if _level_ready_reported:
		return
	_level_ready_reported = true
	var me: int = local_peer_id()
	print("NET_LEVEL_READY id=%d" % me)
	if is_host():
		_mark_level_ready(me)
	elif _state == "registered":
		_rpc_level_ready.rpc_id(1)


func is_host() -> bool:
	return multiplayer.is_server()


func is_online() -> bool:
	var p: MultiplayerPeer = multiplayer.multiplayer_peer
	return p is ENetMultiplayerPeer and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func local_peer_id() -> int:
	return multiplayer.get_unique_id()


func get_player_name(peer_id: int) -> String:
	if players.has(peer_id):
		return String(players[peer_id].get("name", "Player"))
	return "Player %d" % peer_id


func get_local_ips() -> Array[String]:
	var preferred: Array[String] = []
	var others: Array[String] = []
	for a in IP.get_local_addresses():
		var s: String = String(a)
		if s.contains(":") or s.count(".") != 3:
			continue
		if s.begins_with("127.") or s.begins_with("169.254."):
			continue
		if s.begins_with("192.168.") or s.begins_with("10.") or s.begins_with("172."):
			if not preferred.has(s):
				preferred.append(s)
		elif not others.has(s):
			others.append(s)
	preferred.append_array(others)
	return preferred


func pop_pending_toast() -> Dictionary:
	if _pending_toast.is_empty():
		return {}
	var t: Dictionary = _pending_toast
	_pending_toast = {}
	if Time.get_ticks_msec() - int(t.get("t", 0)) > PENDING_TOAST_TTL_MS:
		return {}
	return {"text": t.get("text", ""), "kind": t.get("kind", &"info")}


func get_cli(key: String, default: Variant = null) -> Variant:
	return cli.get(key, default)


## Round-trip time in ms for HUD squad cards; 0 for yourself, -1 unknown.
func get_ping_ms(peer_id: int) -> int:
	if peer_id == local_peer_id():
		return 0
	if is_host() or peer_id == 1:
		var pp: ENetPacketPeer = _enet_peer(peer_id)
		if pp != null:
			return int(pp.get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
	return int(_pings.get(peer_id, -1))


## Called by net_mount when NET_MATCH_READY is printed (local player spawned, count == players).
func note_match_ready(local_id: int, count: int) -> void:
	_mr_reached = true
	_mr_count = maxi(_mr_count, count)
	_mr_players = players.size()
	if local_id > 0:
		_session_id = local_id


## Called by net_mount whenever a player node is announced (count = live Players children).
func note_player_spawned(is_local: bool, count: int) -> void:
	if not in_match:
		return
	if is_local:
		_mr_local_spawned = true
	_mr_count = maxi(_mr_count, count)


# ==============================================================================
# Spawn registry (used by gameplay/mounts/net_mount.gd and other teams)
# ==============================================================================

## kind: &"enemy" | &"pickup" | &"vehicle". scene_or_factory: "res://..." scene path or Callable(data)->Node.
## Must be called identically on ALL peers (e.g. from a mount script).
func register_spawnable(kind: StringName, type_id: StringName, scene_or_factory: Variant) -> void:
	if not (scene_or_factory is String or scene_or_factory is Callable):
		push_warning("Net.register_spawnable: %s/%s needs a scene path or Callable" % [kind, type_id])
		return
	if not _registry.has(kind):
		_registry[kind] = {}
	_registry[kind][type_id] = scene_or_factory
	if scene_or_factory is String:
		var sp: MultiplayerSpawner = _get_spawner(kind)
		if sp != null:
			_add_spawnable_scene_once(sp, String(scene_or_factory))


func get_spawnable(kind: StringName, type_id: StringName) -> Variant:
	var d: Dictionary = _registry.get(kind, {})
	return d.get(type_id, null)


func get_registered_scene_paths(kind: StringName) -> Array[String]:
	var out: Array[String] = []
	var d: Dictionary = _registry.get(kind, {})
	for v in d.values():
		if v is String:
			out.append(String(v))
	return out


## Host only. data: {t:type_id, p:Vector3, id:int (assigned if missing), ...}. Returns the node or null.
## Online, between start_match and all_peers_level_ready, spawns are QUEUED (returns null) and flushed
## right after the barrier (players first), because clients without the world would desync forever.
## The assigned id is written back into the caller's `data["id"]`; the node will be named "<t>_<id>".
func spawn_entity(kind: StringName, data: Dictionary) -> Node:
	if not is_host():
		push_warning("Net.spawn_entity: host only")
		return null
	var d: Dictionary = data.duplicate()
	if not d.has("id"):
		_entity_counter += 1
		d["id"] = _entity_counter
	else:
		_entity_counter = maxi(_entity_counter, int(d["id"]))
	data["id"] = d["id"]
	if d.has("t"):
		d["t"] = String(d["t"])
	if is_online() and in_match and not _all_ready_emitted:
		_spawn_queue.append([kind, d])
		print("NET_SPAWN_QUEUED kind=%s t=%s id=%d" % [kind, String(d.get("t", "")), int(d["id"])])
		return null
	var sp: MultiplayerSpawner = _get_spawner(kind)
	if sp == null or not sp.is_inside_tree():
		push_warning("Net.spawn_entity: no spawner bound for kind %s (net_mount not run?)" % kind)
		return null
	return sp.spawn(d)


func _flush_spawn_queue() -> void:
	var q: Array = _spawn_queue
	_spawn_queue = []
	for e in q:
		var sp: MultiplayerSpawner = _get_spawner(StringName(e[0]))
		if sp == null or not sp.is_inside_tree():
			push_warning("Net: dropped queued %s spawn (no spawner bound)" % e[0])
			continue
		sp.spawn(e[1])


## Host only: frees a spawned node (the spawner replicates the despawn).
func despawn_entity(node: Node) -> void:
	if not is_host():
		return
	if is_instance_valid(node) and not node.is_queued_for_deletion():
		node.queue_free()


## Called by net_mount: {&"player": spawner, &"enemy": spawner, ...}.
func bind_spawners(spawners: Dictionary) -> void:
	_spawners.clear()
	for k in spawners.keys():
		var sp: Variant = spawners[k]
		if sp is MultiplayerSpawner:
			_spawners[StringName(k)] = weakref(sp)
			for path in get_registered_scene_paths(StringName(k)):
				_add_spawnable_scene_once(sp, path)


func _get_spawner(kind: StringName) -> MultiplayerSpawner:
	var w: Variant = _spawners.get(kind, null)
	if w is WeakRef:
		var o: Variant = (w as WeakRef).get_ref()
		if o is MultiplayerSpawner:
			return o
	return null


func _add_spawnable_scene_once(sp: MultiplayerSpawner, path: String) -> void:
	for i in sp.get_spawnable_scene_count():
		if sp.get_spawnable_scene(i) == path:
			return
	sp.add_spawnable_scene(path)


# ==============================================================================
# RPCs (identical on all peers at /root/Net)
# ==============================================================================

@rpc("any_peer", "call_remote", "reliable")
func _rpc_register(player_name: String, version: int) -> void:
	if not multiplayer.is_server():
		return
	var id: int = multiplayer.get_remote_sender_id()
	if id <= 1 or players.has(id):
		return
	var reason: String = ""
	# Prefer the name validated at auth time (the RPC arg is only a fallback).
	var raw_name: String = String(_auth_names.get(id, player_name))
	_auth_names.erase(id)
	if version != PROTOCOL_VERSION:
		reason = "Version mismatch (host v%d, you v%d)" % [PROTOCOL_VERSION, version]
	elif in_match:
		reason = "Match already in progress"
	elif players.size() >= MAX_PLAYERS:
		reason = "Squad is full (%d/%d)" % [players.size(), MAX_PLAYERS]
	if not reason.is_empty():
		print("NET_STATE rejected id=%d reason=%s" % [id, reason])
		_unregistered.erase(id)
		_rpc_rejected.rpc_id(id, reason)
		_disconnect_peer_later(id)
		return
	_unregistered.erase(id)
	var pname: String = _sanitize_name(raw_name, id)
	players[id] = _make_player(pname, _free_color())
	print("NET_JOIN id=%d name=%s" % [id, pname])
	_sync_players()
	_rpc_match_options.rpc_id(id, match_options)
	_toast("%s joined the squad" % pname, &"info")
	peer_joined.emit(id, pname)


@rpc("authority", "call_remote", "reliable")
func _rpc_rejected(reason: String) -> void:
	_rejected = true
	call_deferred("_fail_connection", reason)


@rpc("authority", "call_remote", "reliable")
func _rpc_kicked(reason: String) -> void:
	_rejected = true
	call_deferred("_handle_session_lost", reason)


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_players(p: Dictionary) -> void:
	if multiplayer.is_server():
		return
	if _state != "connected" and _state != "registered":
		return
	var old: Dictionary = players
	var fresh: Dictionary = {}
	for k in p.keys():
		var v: Variant = p[k]
		if v is Dictionary:
			fresh[int(k)] = v
	players = fresh
	var me: int = local_peer_id()
	var just_registered: bool = false
	if _state == "connected" and players.has(me):
		_state = "registered"
		_session_id = me
		_register_deadline_ms = -1
		just_registered = true
		print("NET_STATE registered id=%d players=%d" % [me, players.size()])
	if not just_registered and _state == "registered":
		for k in old.keys():
			if not players.has(k):
				var nm: String = String(old[k].get("name", "Player"))
				_toast("%s left the squad" % nm, &"info")
				peer_left.emit(int(k), nm)
		for k in players.keys():
			if not old.has(k) and int(k) != me:
				peer_joined.emit(int(k), get_player_name(int(k)))
	if just_registered:
		connection_succeeded.emit()
	_emit_players_changed()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_ready(ready: bool) -> void:
	if multiplayer.is_server():
		_host_set_ready(multiplayer.get_remote_sender_id(), ready)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_loadout(loadout: Dictionary) -> void:
	if not multiplayer.is_server():
		return
	var id: int = multiplayer.get_remote_sender_id()
	if players.has(id) and not in_match and _rate_ok(id):
		_host_set_loadout(id, loadout)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_name(n: String) -> void:
	if not multiplayer.is_server():
		return
	var id: int = multiplayer.get_remote_sender_id()
	if players.has(id) and _rate_ok(id):
		players[id]["name"] = _sanitize_name(n, id)
		_sync_players()


@rpc("authority", "call_local", "reliable")
func _rpc_load_match(scene: String, mode: String, seed_v: int, skip_intro: bool, difficulty: String = "normal") -> void:
	if not multiplayer.is_server() and _state != "registered":
		return
	in_match = true
	match_config = {"mode": mode, "seed": seed_v, "skip_intro": skip_intro, "scene": scene, "difficulty": difficulty}
	_ready_set.clear()
	_all_ready_emitted = false
	_level_ready_reported = false
	_level_wait_deadline_ms = -1
	_mr_reached = false
	_mr_count = 0
	_mr_players = 0
	_mr_local_spawned = false
	_was_in_match = true
	print("NET_MATCH_LOADING scene=%s mode=%s seed=%d" % [scene, mode, seed_v])
	match_loading.emit(scene, mode)
	_begin_scene_load(scene)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_level_ready() -> void:
	if not multiplayer.is_server():
		return
	var id: int = multiplayer.get_remote_sender_id()
	if players.has(id):
		_mark_level_ready(id)


@rpc("authority", "call_local", "reliable")
func _rpc_return_to_lobby() -> void:
	if not multiplayer.is_server() and _state != "registered":
		return
	in_match = false
	match_config = {}
	_load_gen += 1  # any in-flight match load is now stale
	_spawn_queue.clear()
	_ready_set.clear()
	_all_ready_emitted = false
	_level_ready_reported = false
	_spawners.clear()
	var target: String = LOBBY_SCENE
	if not ResourceLoader.exists(target):
		target = _frontend_scene()
	_change_scene_file(target)


@rpc("authority", "call_remote", "unreliable")
func _rpc_pings(table: Dictionary) -> void:
	if multiplayer.is_server() or _state != "registered":
		return
	_pings = {}
	for k in table.keys():
		_pings[int(k)] = int(table[k])


@rpc("authority", "call_remote", "reliable")
func _rpc_match_options(opts: Dictionary) -> void:
	if multiplayer.is_server():
		return
	if _state != "connected" and _state != "registered":
		return
	var m: String = str(opts.get("mode", "short"))
	var d: String = str(opts.get("difficulty", "normal"))
	var prev: Dictionary = match_options.duplicate()
	match_options = {
		"mode": m if MODES.has(m) else "short",
		"difficulty": d if DIFFICULTIES.has(d) else "normal",
	}
	if _state == "registered" and _opts_synced and prev != match_options:
		_toast("Host changed match options (%s / %s)" % [match_options["mode"], match_options["difficulty"]], &"info")
	_opts_synced = true
	print("NET_OPTIONS mode=%s difficulty=%s" % [match_options["mode"], match_options["difficulty"]])
	match_options_changed.emit(match_options.duplicate())


# ==============================================================================
# Multiplayer signal handlers (connected once)
# ==============================================================================

func _on_peer_authenticating(id: int) -> void:
	# ENet peer exists right now (emitted from the ENet connect event), so get_peer() is safe here.
	var p: MultiplayerPeer = multiplayer.multiplayer_peer
	if p is ENetMultiplayerPeer:
		var pp: ENetPacketPeer = (p as ENetMultiplayerPeer).get_peer(id)
		if pp != null:
			pp.set_timeout(ENET_TIMEOUT_LIMIT, ENET_TIMEOUT_MIN_MS, ENET_TIMEOUT_MAX_MS)
	if multiplayer.is_server():
		if _state != "hosting":
			return
		_authenticating[id] = true
		print("NET_AUTH begin id=%d" % id)
	elif id == 1 and _state == "joining":
		var hello: Dictionary = {"g": GAME_ID, "v": PROTOCOL_VERSION, "name": _pending_name}
		(multiplayer as SceneMultiplayer).send_auth(1, JSON.stringify(hello).to_utf8_buffer())


func _on_peer_authentication_failed(id: int) -> void:
	if multiplayer.is_server():
		_authenticating.erase(id)
		_auth_names.erase(id)
		print("NET_AUTH failed id=%d" % id)
	elif id == 1 and (_state == "joining" or _state == "connected") and not _rejected:
		call_deferred("_fail_connection", "Host at %s did not answer the handshake" % _join_ip)


func _auth_callback(id: int, data: PackedByteArray) -> void:
	var sm: SceneMultiplayer = multiplayer as SceneMultiplayer
	if sm == null:
		return
	var msg: Variant = null
	if data.size() <= 1024:
		msg = JSON.parse_string(data.get_string_from_utf8())
	var d: Dictionary = msg if msg is Dictionary else {}
	if multiplayer.is_server():
		if _state != "hosting" or not _authenticating.has(id) or _auth_names.has(id):
			return
		var reason: String = ""
		var ver: int = int(d.get("v", -1)) if (d.get("v", null) is float or d.get("v", null) is int) else -1
		if String(d.get("g", "")) != GAME_ID:
			reason = "Not a %s host" % GAME_ID
		elif ver != PROTOCOL_VERSION:
			reason = "Version mismatch (host v%d, you v%d)" % [PROTOCOL_VERSION, ver]
		elif in_match:
			reason = "Match already in progress"
		elif players.size() + _auth_names.size() >= MAX_PLAYERS:
			reason = "Squad is full (%d/%d)" % [players.size() + _auth_names.size(), MAX_PLAYERS]
		if not reason.is_empty():
			print("NET_STATE rejected id=%d reason=%s" % [id, reason])
			sm.send_auth(id, JSON.stringify({"ok": false, "reason": reason}).to_utf8_buffer())
			_disconnect_peer_later(id)  # never complete_auth -> never admitted, never replicated to
			return
		_auth_names[id] = String(d.get("name", "Player"))
		sm.send_auth(id, JSON.stringify({"ok": true, "v": PROTOCOL_VERSION}).to_utf8_buffer())
		var err: Error = sm.complete_auth(id)
		_authenticating.erase(id)
		print("NET_AUTH ok id=%d err=%d" % [id, err])
	else:
		if id != 1 or _state != "joining":
			return
		if bool(d.get("ok", false)):
			sm.complete_auth(1)
		else:
			var r: String = String(d.get("reason", "Rejected by host"))
			_rejected = true
			call_deferred("_fail_connection", r)


func _on_peer_connected(id: int) -> void:
	if not multiplayer.is_server() or _state != "hosting":
		return
	_authenticating.erase(id)
	var pp: ENetPacketPeer = _enet_peer(id)
	if pp != null:
		pp.set_timeout(ENET_TIMEOUT_LIMIT, ENET_TIMEOUT_MIN_MS, ENET_TIMEOUT_MAX_MS)
	_unregistered[id] = Time.get_ticks_msec() + UNREGISTERED_PEER_TIMEOUT_MS
	print("NET_PEER_CONNECTED id=%d" % id)


func _on_peer_disconnected(id: int) -> void:
	if not multiplayer.is_server() or _state != "hosting":
		return
	_unregistered.erase(id)
	_authenticating.erase(id)
	_auth_names.erase(id)
	if not players.has(id):
		return
	var pname: String = get_player_name(id)
	players.erase(id)
	_ready_set.erase(id)
	print("NET_PEER_LEFT id=%d" % id)
	_sync_players()
	_toast("%s left the squad" % pname, &"info")
	peer_left.emit(id, pname)
	if in_match:
		_check_all_ready()


func _on_connected_to_server() -> void:
	if _state != "joining":
		return
	_state = "connected"
	_connect_deadline_ms = -1
	_register_deadline_ms = Time.get_ticks_msec() + REGISTER_TIMEOUT_MS
	var pp: ENetPacketPeer = _enet_peer(1)
	if pp != null:
		pp.set_timeout(ENET_TIMEOUT_LIMIT, ENET_TIMEOUT_MIN_MS, ENET_TIMEOUT_MAX_MS)
	_session_id = local_peer_id()
	print("NET_STATE connected id=%d" % local_peer_id())
	_rpc_register.rpc_id(1, _pending_name, PROTOCOL_VERSION)


func _on_connection_failed() -> void:
	if _state != "joining":
		return
	call_deferred("_fail_connection", "Host not responding at %s" % _join_ip)


func _on_server_disconnected() -> void:
	if _rejected:
		return
	if _state == "joining" or _state == "connected":
		call_deferred("_fail_connection", "Disconnected by host at %s" % _join_ip)
	elif _state == "registered":
		call_deferred("_handle_session_lost", "Host disconnected")


# ==============================================================================
# Internals
# ==============================================================================

func _fail_connection(reason: String) -> void:
	if _state != "joining" and _state != "connected":
		return
	last_error = reason
	print("NET_STATE failed reason=%s" % reason)
	_close_peer_silent()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_reset_session_vars()
	_rejected = true  # ignore late server_disconnected from the old peer
	_state = "offline"
	players.clear()
	_toast(reason, &"error")
	connection_failed.emit(reason)


func _handle_session_lost(reason: String) -> void:
	if _state == "offline":
		return
	leave(reason)
	_toast(reason, &"error")
	if _quit_deadline_ms > 0 and not _quit_done:
		# Automated run (--quit_after): host gone = run over. Quit now instead of loading the
		# frontend mid-teardown (a scene change racing quit crashed clients at exit).
		_quit_with_summary()
		return
	_change_scene_file(_frontend_scene())


func _host_set_ready(id: int, ready: bool) -> void:
	if not players.has(id) or in_match:
		return
	players[id]["ready"] = ready
	_sync_players()


func _host_set_loadout(id: int, loadout: Dictionary) -> void:
	if not players.has(id) or in_match:
		return
	var clean: Variant = _sanitize_variant(loadout, 0)
	var clean_dict: Dictionary = clean if clean is Dictionary else {}
	# Weapons allowlist (docs/pve/requests/weapons_to_net_loadout_sanitize.md): never store client-chosen ids/tiers.
	var loadout_script: Variant = load(LOADOUT_SCRIPT_PATH) if ResourceLoader.exists(LOADOUT_SCRIPT_PATH) else null
	if loadout_script is Script and (loadout_script as Script).has_method(&"sanitize_lobby_dict"):
		var allowed: Variant = (loadout_script as Script).call(&"sanitize_lobby_dict", clean_dict)
		clean_dict = allowed if allowed is Dictionary else {}
	players[id]["loadout"] = clean_dict
	_sync_players()


func _mark_level_ready(id: int) -> void:
	_ready_set[id] = true
	if id == 1 and _level_wait_deadline_ms < 0:
		_level_wait_deadline_ms = Time.get_ticks_msec() + LEVEL_READY_TIMEOUT_MS
	_check_all_ready()


func _check_all_ready() -> void:
	if not multiplayer.is_server() or _all_ready_emitted or players.is_empty():
		return
	if not _ready_set.has(1):
		return
	for id_v in players.keys():
		if not _ready_set.has(int(id_v)):
			return
	_all_ready_emitted = true
	_level_wait_deadline_ms = -1
	var ids: Array = _sorted_ids()
	print("NET_ALL_READY ids=%s" % _join_ids(ids))
	all_peers_level_ready.emit(ids)
	# Player spawns happen in the handlers above; queued entity spawns follow them.
	_flush_spawn_queue()


func _sync_players() -> void:
	if not multiplayer.is_server():
		return
	if is_online():
		for id in _remote_player_ids():
			_rpc_sync_players.rpc_id(id, players)
	_emit_players_changed()


func _emit_players_changed() -> void:
	print("NET_PLAYERS n=%d ids=%s" % [players.size(), _join_ids(_sorted_ids())])
	player_list_changed.emit()
	if _autostart_armed and is_host() and not in_match and players.size() >= _expect():
		_autostart_at_ms = Time.get_ticks_msec() + AUTOSTART_SETTLE_MS


func _kick(id: int, reason: String) -> void:
	if not is_online():
		return
	_rpc_kicked.rpc_id(id, reason)
	_disconnect_peer_later(id)


func _disconnect_peer_later(id: int) -> void:
	var t: SceneTreeTimer = get_tree().create_timer(REJECT_DISCONNECT_DELAY, true, false, true)
	t.timeout.connect(_disconnect_peer_now.bind(id))


func _disconnect_peer_now(id: int) -> void:
	var p: MultiplayerPeer = multiplayer.multiplayer_peer
	if not (p is ENetMultiplayerPeer) or p.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	# Only touch peers SceneMultiplayer still knows (admitted or pending auth); a peer that already
	# dropped is gone from ENet too and get_peer()/disconnect_peer() would log "!peers.has(p_id)".
	var pending: bool = _authenticating.has(id)
	if not pending and not (id in multiplayer.get_peers()):
		return
	_authenticating.erase(id)
	_auth_names.erase(id)
	if multiplayer is SceneMultiplayer:
		(multiplayer as SceneMultiplayer).disconnect_peer(id)
	else:
		p.disconnect_peer(id)


func _enet_peer(id: int) -> ENetPacketPeer:
	var p: MultiplayerPeer = multiplayer.multiplayer_peer
	if not (p is ENetMultiplayerPeer) or p.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return null
	if not (id in multiplayer.get_peers()):
		return null
	return (p as ENetMultiplayerPeer).get_peer(id)


func _begin_session(role: String, id: int) -> void:
	_session_role = role
	_session_id = id
	_mr_reached = false
	_mr_count = 0
	_mr_players = 0
	_mr_local_spawned = false
	_was_in_match = false

func _close_peer_silent() -> void:
	var p: MultiplayerPeer = multiplayer.multiplayer_peer
	if p is ENetMultiplayerPeer:
		# Handlers ignore peer_disconnected / server_disconnected while "closing", so tearing down
		# our own session never produces spurious "X left the squad" toasts. Callers set the final state.
		_state = "closing"
		p.close()
	var ld: Node = _lan()
	if ld != null and ld.has_method("stop_beacon"):
		ld.call("stop_beacon")


func _reset_session_vars() -> void:
	in_match = false
	_opts_synced = false
	match_config = {}
	_rejected = false
	_connect_deadline_ms = -1
	_register_deadline_ms = -1
	_unregistered.clear()
	_authenticating.clear()
	_auth_names.clear()
	_ready_set.clear()
	_all_ready_emitted = false
	_level_ready_reported = false
	_level_wait_deadline_ms = -1
	_pings.clear()
	_spawners.clear()
	_entity_counter = 0
	_spawn_queue.clear()
	_rate.clear()
	_load_gen += 1  # in-flight threaded loads are drained but never applied


func _make_player(pname: String, color: int) -> Dictionary:
	return {"name": pname, "ready": false, "color": color, "loadout": {}}


func _free_color() -> int:
	var used: Dictionary = {}
	for v in players.values():
		used[int(v.get("color", -1))] = true
	for c in MAX_PLAYERS:
		if not used.has(c):
			return c
	return 0


func _sanitize_name(n: String, exclude_id: int) -> String:
	var s: String = ""
	for ch in n.left(MAX_NAME_LEN * 4).strip_edges():
		if ch.unicode_at(0) >= 32 and ch.unicode_at(0) != 127:
			s += ch
	s = s.strip_edges().left(MAX_NAME_LEN).strip_edges()
	if s.is_empty():
		s = "Player"
	var taken: Dictionary = {}
	for k in players.keys():
		if int(k) != exclude_id:
			taken[String(players[k].get("name", "")).to_lower()] = true
	if not taken.has(s.to_lower()):
		return s
	var i: int = 2
	while i < 100:
		var suffix: String = " (%d)" % i
		var cand: String = s.left(MAX_NAME_LEN - suffix.length()).strip_edges() + suffix
		if not taken.has(cand.to_lower()):
			return cand
		i += 1
	return s


func _sanitize_variant(v: Variant, depth: int) -> Variant:
	match typeof(v):
		TYPE_BOOL, TYPE_INT:
			return v
		TYPE_FLOAT:
			return v if is_finite(float(v)) else 0.0
		TYPE_STRING, TYPE_STRING_NAME:
			return String(v).left(64)
		TYPE_ARRAY:
			if depth >= 3:
				return []
			var a: Array = []
			for e in (v as Array):
				if a.size() >= 16:
					break
				var c: Variant = _sanitize_variant(e, depth + 1)
				if c != null:
					a.append(c)
			return a
		TYPE_DICTIONARY:
			if depth >= 3:
				return {}
			var d: Dictionary = {}
			for k in (v as Dictionary).keys():
				if d.size() >= 16:
					break
				if not (k is String or k is StringName or k is int):
					continue
				var c2: Variant = _sanitize_variant((v as Dictionary)[k], depth + 1)
				if c2 != null:
					d[String(k).left(32) if not (k is int) else k] = c2
			return d
	return null


func _sorted_ids() -> Array:
	var ids: Array = []
	for k in players.keys():
		ids.append(int(k))
	ids.sort()
	return ids


func _join_ids(ids: Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for i in ids:
		parts.append(str(i))
	return ",".join(parts)


func _toast(text: String, kind: StringName) -> void:
	print("NET_TOAST ", kind, " ", text)
	if kind == &"warn" or kind == &"error":
		_pending_toast = {"text": text, "kind": kind, "t": Time.get_ticks_msec()}
	toast.emit(text, kind)


func _lan() -> Node:
	return get_node_or_null("/root/LanDiscovery")


func _frontend_scene() -> String:
	if ResourceLoader.exists(FRONTEND_SCENE):
		return FRONTEND_SCENE
	return LEGACY_TITLE_SCENE


func _game_port() -> int:
	var v: Variant = cli.get("port", null)
	if v is String and String(v).is_valid_int():
		var p: int = String(v).to_int()
		if p > 0 and p < 65536:
			return p
	return PORT


func _default_name() -> String:
	var v: Variant = cli.get("name", null)
	if v is String and not String(v).strip_edges().is_empty():
		return String(v)
	var st: Node = get_node_or_null("/root/Settings")
	if st != null and st.has_method("get_value"):
		var n: Variant = st.call("get_value", "network", "player_name", "")
		if n is String and not String(n).strip_edges().is_empty():
			return String(n)
	return "Player"


func _settings_skip_intro() -> bool:
	var st: Node = get_node_or_null("/root/Settings")
	if st != null and st.has_method("get_value"):
		var v: Variant = st.call("get_value", "gameplay", "skip_intro", false)
		return v is bool and bool(v)
	return false


# ---------------- Scene loading ----------------

func _begin_scene_load(path: String) -> void:
	_spawners.clear()
	if not ResourceLoader.exists(path):
		_toast("Match scene missing: %s" % path, &"error")
		return
	# NOTE: loading is deliberately SYNCHRONOUS (deferred change_scene_to_file).
	# ResourceLoader.load_threaded_request() of the real world scene caused an
	# access violation (exit code -1073741819) at process exit, both offline and
	# on LAN. A/B probe (tests/pve/net/probe_exit_crash.gd): change_scene_to_file
	# -> exit 0; load_threaded_request + change_scene_to_packed -> crash.
	_loading_path = path
	_loading_gen = _load_gen
	call_deferred("_sync_scene_load", path, _load_gen)


func _sync_scene_load(path: String, gen: int) -> void:
	if _loading_path == path:
		_loading_path = ""
	if gen != _load_gen:
		print("NET_STATE discarded_stale_load scene=%s" % path)
		return
	if path.is_empty() or not ResourceLoader.exists(path):
		push_warning("Net: scene missing: %s" % path)
		return
	# Show a loading screen and let it draw before the (blocking) synchronous load.
	var overlay := _make_loading_overlay()
	get_tree().root.add_child(overlay)
	await get_tree().process_frame
	await get_tree().process_frame
	if gen != _load_gen:
		overlay.queue_free()
		print("NET_STATE discarded_stale_load scene=%s" % path)
		return
	var err: Error = get_tree().change_scene_to_file(path)
	if err != OK:
		push_warning("Net: change_scene_to_file failed (%d): %s" % [err, path])
	for _i in 3:
		await get_tree().process_frame
	if is_instance_valid(overlay):
		overlay.queue_free()


func _make_loading_overlay() -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = "NetLoadingOverlay"
	layer.layer = 120
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.04, 0.05, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(bg)
	var lbl := Label.new()
	lbl.text = "CLOCKING IN…\nLOADING PURDUE CAMPUS"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl.add_theme_font_size_override("font_size", 40)
	lbl.add_theme_color_override("font_color", Color(0.81, 0.73, 0.57))
	bg.add_child(lbl)
	return layer


func _poll_scene_load() -> void:
	# Threaded loading removed (see _begin_scene_load); kept as a no-op hook.
	pass


func _change_scene_file(path: String) -> void:
	if path.is_empty() or not ResourceLoader.exists(path):
		push_warning("Net: scene missing: %s" % path)
		return
	get_tree().call_deferred("change_scene_to_file", path)


# ---------------- CLI ----------------

func _parse_cli() -> void:
	cli = {}
	for a in OS.get_cmdline_user_args():
		var s: String = String(a)
		if not s.begins_with("--"):
			continue
		s = s.substr(2)
		var eq: int = s.find("=")
		if eq < 0:
			if not s.is_empty():
				cli[s] = true
		else:
			cli[s.substr(0, eq)] = s.substr(eq + 1)


func _expect() -> int:
	var v: Variant = cli.get("expect", null)
	if v is String and String(v).is_valid_int():
		return maxi(1, String(v).to_int())
	return 1


func _cli_mode() -> String:
	var v: Variant = cli.get("mode", "short")
	var m: String = String(v) if v is String else "short"
	return m if MODES.has(m) else "short"


func _run_cli_actions() -> void:
	var qa: Variant = cli.get("quit_after", null)
	if qa is String and String(qa).is_valid_float() and String(qa).to_float() > 0.0:
		_quit_deadline_ms = int(String(qa).to_float() * 1000.0)
	var autostart: bool = cli.has("autostart")
	if cli.has("offline"):
		start_offline(_pending_name)
		start_match(_cli_mode(), true)
	elif cli.has("host"):
		if host(_pending_name) == OK:
			if autostart:
				_autostart_armed = true
				_emit_players_changed()
			elif ResourceLoader.exists(LOBBY_SCENE):
				_change_scene_file(LOBBY_SCENE)
	elif cli.has("join"):
		var jv: Variant = cli.get("join")
		var ip: String = String(jv) if jv is String else "127.0.0.1"
		if not autostart and ResourceLoader.exists(LOBBY_SCENE):
			connection_succeeded.connect(_change_scene_file.bind(LOBBY_SCENE), CONNECT_ONE_SHOT)
		join(ip, _pending_name)


func _quit_with_summary() -> void:
	_quit_done = true
	var spawned: int = 0
	var local_spawned: bool = false
	var scene: Node = get_tree().current_scene
	if scene != null:
		var pl: Node = scene.get_node_or_null("Players")
		if pl != null:
			for c in pl.get_children():
				if not c.is_queued_for_deletion():
					spawned += 1
			local_spawned = pl.get_node_or_null(str(local_peer_id())) != null
	var code: int = 0
	# Fold live state into the cached bookkeeping (covers callers without net_mount notes).
	if in_match and local_spawned:
		_mr_local_spawned = true
		_mr_count = maxi(_mr_count, spawned)
		if spawned >= maxi(1, players.size()):
			_mr_reached = true
	var is_client: bool = _session_role == "client"
	if cli.has("expect") or is_client:
		var threshold_ok: bool = (_mr_count >= _expect()) if cli.has("expect") else _mr_reached
		code = 0 if (_was_in_match and _mr_local_spawned and threshold_ok) else 3
	var role_host: bool = is_host() if _session_role.is_empty() else (_session_role != "client")
	var sid: int = _session_id if _session_id > 0 else local_peer_id()
	var summary: Dictionary = {
		"id": sid, "host": role_host, "in_match": in_match, "players": players.size(),
		"spawned": spawned, "local_spawned": local_spawned, "exit": code,
		"role": _session_role, "match_ready": _mr_reached, "max_spawned": _mr_count,
	}
	print("NET_SUMMARY ", JSON.stringify(summary))
	_graceful_quit(code)


## Orderly teardown before quit (avoids exit-time access violations): close ENet first (so
## peers stop sending RPCs for nodes we are about to free), free the match scene while the
## autoloads are alive, let queued frees flush, then quit.
func _graceful_quit(code: int) -> void:
	var tree: SceneTree = get_tree()
	_spawn_queue.clear()
	_spawners.clear()
	var p: MultiplayerPeer = multiplayer.multiplayer_peer
	if p is ENetMultiplayerPeer:
		_state = "closing"
		p.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	await tree.process_frame
	if tree.current_scene != null:
		tree.unload_current_scene()
	for i in 3:
		await tree.process_frame
	print("NET_QUIT code=%d" % code)
	tree.quit(code)
