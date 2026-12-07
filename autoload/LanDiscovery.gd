extends Node
## LanDiscovery (autoload at /root/LanDiscovery). Owner: Net team (net/NET_SPEC.md).
##
## Host side: a UDP beacon (ephemeral local port, NEVER bound to DISCOVERY_PORT) that sends a
## small JSON packet 2x per second to 255.255.255.255, to every IPv4 interface's subnet
## broadcast (assumed /24) and to 127.0.0.1 (so same-PC discovery always works).
## Client side: a listener bound to DISCOVERY_PORT on "*" that collects beacons, validates
## them (game id / protocol version), dedupes, prunes stale entries and emits servers_changed
## only when the visible list actually changes.
##
## Never references the Net global by identifier; uses get_node_or_null("/root/Net").

signal servers_changed
signal listen_failed(reason: String)

const DISCOVERY_PORT := 24566
const GAME_PORT := 24565
const GAME_ID := "BOILERDOWN"
const PROTOCOL_VERSION := 1
const BEACON_HZ := 2.0
const STALE_SEC := 3.5
const MAX_PACKET_BYTES := 1024
const DEFAULT_MAX_PLAYERS := 5
const MAX_PACKETS_PER_FRAME := 256
const MAX_TRACKED_HOSTS := 64

## "ip:port" -> server Dictionary (see get_servers()).
var servers: Dictionary = {}
var listen_error: String = ""
## Extra visible info the lobby may set (otherwise derived from /root/Net).
var beacon_mode: String = "short"
## When > 0, advertised instead of Net's game port (tests / custom setups).
var beacon_port_override: int = 0

var _beacon: PacketPeerUDP = null
var _beacon_accum: float = 0.0
var _beacon_name: String = ""
var _beacon_state: String = "lobby"
var _beacon_targets: PackedStringArray = PackedStringArray()
var _beacon_targets_age: float = 999.0
var _instance_id: String = ""

var _listener: PacketPeerUDP = null
var _prune_accum: float = 0.0
## host id -> {info:Dictionary, ips:{ip:String -> last_seen_ms:int}, last_seen_ms:int}
var _hosts: Dictionary = {}
var _local_prefixes: PackedStringArray = PackedStringArray()


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	_instance_id = "%08x%08x" % [rng.randi(), Time.get_ticks_usec() & 0xffffffff]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _exit_tree() -> void:
	stop_beacon()
	stop_listening()


# ---------------------------------------------------------------- beacon (host)

## Accepts a host/lobby name (String). A Dictionary {name, mode, state} is also accepted for
## compatibility with the old Foundation stub signature.
func start_beacon(host_name: Variant = "") -> void:
	if host_name is Dictionary:
		var d: Dictionary = host_name
		_beacon_name = str(d.get("name", ""))
		if d.has("mode"):
			beacon_mode = str(d["mode"])
		if d.has("state"):
			set_beacon_state(str(d["state"]))
	else:
		_beacon_name = str(host_name)
	if _beacon == null:
		_beacon = PacketPeerUDP.new()
		_beacon.set_broadcast_enabled(true)  # must precede any broadcast destination
		var err := _beacon.bind(0)  # ephemeral port; never DISCOVERY_PORT
		if err != OK:
			push_warning("LanDiscovery: beacon bind(0) failed (%s)" % error_string(err))
			_beacon = null
			return
	_beacon_targets_age = 999.0  # refresh interface list now
	_beacon_accum = 0.0
	_send_beacon()  # first packet right away, then every 1/BEACON_HZ s


func stop_beacon() -> void:
	if _beacon != null:
		_beacon.close()
		_beacon = null
	_beacon_accum = 0.0


func is_beaconing() -> bool:
	return _beacon != null


func set_beacon_state(state: String) -> void:
	_beacon_state = "in_game" if state == "in_game" else "lobby"
	if _beacon != null:
		_send_beacon()


func set_beacon_mode(mode: String) -> void:
	beacon_mode = mode


func get_beacon_info() -> Dictionary:
	var net := get_node_or_null("/root/Net")
	var host_player := ""
	var count := 1
	var max_players := DEFAULT_MAX_PLAYERS
	var port := GAME_PORT
	var mode := beacon_mode
	var state := _beacon_state
	if net != null:
		var players: Variant = net.get("players")
		if players is Dictionary:
			count = maxi(1, (players as Dictionary).size())
			var p1: Variant = (players as Dictionary).get(1, null)
			if p1 is Dictionary:
				host_player = str((p1 as Dictionary).get("name", ""))
		if host_player == "" and net.has_method("get_player_name"):
			host_player = str(net.call("get_player_name", 1))
		var mp: Variant = net.get("MAX_PLAYERS")
		if mp is int and int(mp) > 0:
			max_players = int(mp)
		port = _net_game_port(net, port)
		var mo: Variant = net.get("match_options")
		if mo is Dictionary and str((mo as Dictionary).get("mode", "")) != "":
			mode = str((mo as Dictionary)["mode"])
		var cfg: Variant = net.get("match_config")
		if cfg is Dictionary and (cfg as Dictionary).has("mode") and str((cfg as Dictionary)["mode"]) != "":
			mode = str((cfg as Dictionary)["mode"])
		var im: Variant = net.get("in_match")
		if im is bool and bool(im):
			state = "in_game"
	if beacon_port_override > 0 and beacon_port_override <= 65535:
		port = beacon_port_override
	if host_player == "":
		host_player = _beacon_name if _beacon_name != "" else "Host"
	var lobby_name := _beacon_name if _beacon_name != "" else "%s's squad" % host_player
	return {
		"g": GAME_ID, "v": PROTOCOL_VERSION, "id": _instance_id,
		"name": lobby_name.left(32), "host": host_player.left(16),
		"n": count, "max": max_players, "port": port, "state": state, "mode": mode.left(16),
	}


## The port the host's ENet server actually uses (honours a --port CLI override).
## Prefers a public Net getter, then Net._game_port(), then Net.cli["port"], then Net.PORT.
static func _net_game_port(net: Node, fallback: int) -> int:
	for m in ["get_port", "get_game_port", "_game_port"]:
		if net.has_method(m):
			var r: Variant = net.call(m)
			if (r is int or r is float) and int(r) > 0 and int(r) <= 65535:
				return int(r)
	var cli: Variant = net.get("cli")
	if cli is Dictionary and (cli as Dictionary).has("port"):
		var c: Variant = (cli as Dictionary)["port"]
		var ci := int(c) if (c is int or c is float) else (str(c).to_int() if c is String else 0)
		if ci > 0 and ci <= 65535:
			return ci
	var np: Variant = net.get("PORT")
	if np is int and int(np) > 0:
		return int(np)
	return fallback


func _send_beacon() -> void:
	if _beacon == null:
		return
	if _beacon_targets_age > 5.0:
		_beacon_targets = _compute_beacon_targets()
		_beacon_targets_age = 0.0
	var payload := JSON.stringify(get_beacon_info()).to_utf8_buffer()
	for target in _beacon_targets:
		if _beacon.set_dest_address(target, DISCOVERY_PORT) == OK:
			_beacon.put_packet(payload)  # errors (no route, etc.) are non-fatal


func _compute_beacon_targets() -> PackedStringArray:
	var out := PackedStringArray(["127.0.0.1", "255.255.255.255"])
	for ip in _local_ipv4s():
		var parts := ip.split(".")
		var bcast := "%s.%s.%s.255" % [parts[0], parts[1], parts[2]]
		if not out.has(bcast):
			out.append(bcast)
	return out


static func _local_ipv4s() -> PackedStringArray:
	var out := PackedStringArray()
	for iface in IP.get_local_interfaces():
		var addrs: Variant = iface.get("addresses", [])
		if not (addrs is Array):
			continue
		for a in addrs:
			var s := str(a)
			if s.count(".") != 3 or s.contains(":"):
				continue
			if s.begins_with("127.") or s.begins_with("169.254."):
				continue
			if not out.has(s):
				out.append(s)
	return out


# ---------------------------------------------------------------- listener (client)

func start_listening() -> bool:
	if _listener != null:
		return true
	listen_error = ""
	var sock := PacketPeerUDP.new()
	var err := sock.bind(DISCOVERY_PORT, "*")
	if err != OK:
		sock.close()
		listen_error = "Could not listen for LAN games on UDP %d (%s). Another copy of the game may be browsing; use Join by IP." % [DISCOVERY_PORT, error_string(err)]
		listen_failed.emit(listen_error)
		return false
	_listener = sock
	_local_prefixes = PackedStringArray()
	for ip in _local_ipv4s():
		_local_prefixes.append(ip.substr(0, ip.rfind(".") + 1))
	return true


func stop_listening() -> void:
	if _listener != null:
		_listener.close()
		_listener = null


func is_listening() -> bool:
	return _listener != null


func clear_servers() -> void:
	var had := not servers.is_empty()
	_hosts.clear()
	servers.clear()
	if had:
		servers_changed.emit()


## Entries: {ip, port, name, host, players, max, state, mode, version, compatible, last_seen_ms,
## age_ms (ms since last beacon; signal-strength proxy), ping (-1: no RTT probe implemented)}.
func get_servers() -> Array:
	var out: Array = []
	var now := Time.get_ticks_msec()
	for k in servers:
		var e: Dictionary = (servers[k] as Dictionary).duplicate()
		e["age_ms"] = maxi(0, now - int(e.get("last_seen_ms", now)))
		e["ping"] = -1
		out.append(e)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var na := str(a.get("name", "")).to_lower()
		var nb := str(b.get("name", "")).to_lower()
		if na == nb:
			return str(a.get("ip", "")) < str(b.get("ip", ""))
		return na < nb)
	return out


func _process(delta: float) -> void:
	if _beacon != null:
		_beacon_targets_age += delta
		_beacon_accum += delta
		if _beacon_accum >= 1.0 / BEACON_HZ:
			_beacon_accum = 0.0
			_send_beacon()
	if _listener != null:
		var changed := _drain_packets()
		_prune_accum += delta
		if changed or _prune_accum >= 0.25:
			_prune_accum = 0.0
			_rebuild_servers()


func _drain_packets() -> bool:
	var got := false
	var budget := MAX_PACKETS_PER_FRAME
	while _listener != null and _listener.get_available_packet_count() > 0 and budget > 0:
		budget -= 1
		var pkt := _listener.get_packet()
		var ip := _normalize_ip(_listener.get_packet_ip())  # must follow get_packet() directly
		if _listener.get_packet_error() != OK or pkt.size() == 0 or pkt.size() > MAX_PACKET_BYTES or ip == "":
			continue
		var json := JSON.new()  # instance parse: no error spam on junk packets
		if json.parse(pkt.get_string_from_utf8()) != OK:
			continue
		var parsed: Variant = json.data
		if not (parsed is Dictionary):
			continue
		var info: Dictionary = parsed
		if str(info.get("g", "")) != GAME_ID:
			continue
		var v: Variant = info.get("v", null)
		if not (v is float or v is int):
			continue
		var port := int(_num(info.get("port"), GAME_PORT))
		if port <= 0 or port > 65535:
			continue
		var hid := str(info.get("id", ""))
		if hid == "" or hid.length() > 32:
			hid = "%s:%d" % [ip, port]
		if not _hosts.has(hid) and _hosts.size() >= MAX_TRACKED_HOSTS:
			continue
		var now := Time.get_ticks_msec()
		var h: Dictionary = _hosts.get(hid, {"ips": {}})
		h["info"] = info
		h["last_seen_ms"] = now
		(h["ips"] as Dictionary)[ip] = now
		_hosts[hid] = h
		got = true
	return got


func _rebuild_servers() -> void:
	var now := Time.get_ticks_msec()
	var stale_ms := int(STALE_SEC * 1000.0)
	var fresh: Dictionary = {}
	for hid in _hosts.keys():
		var h: Dictionary = _hosts[hid]
		var ips: Dictionary = h["ips"]
		for ip in ips.keys():
			if now - int(ips[ip]) > stale_ms:
				ips.erase(ip)
		if ips.is_empty():
			_hosts.erase(hid)
			continue
		var info: Dictionary = h["info"]
		var ip_pick := _pick_ip(ips)
		var port := int(_num(info.get("port"), GAME_PORT))
		var ver := int(_num(info.get("v"), -1))
		var state := str(info.get("state", "lobby"))
		var entry := {
			"ip": ip_pick, "port": port,
			"name": str(info.get("name", "")).left(32),
			"host": str(info.get("host", "")).left(16),
			"players": int(_num(info.get("n"), 1)),
			"max": int(_num(info.get("max"), DEFAULT_MAX_PLAYERS)),
			"state": "in_game" if state == "in_game" else "lobby",
			"mode": str(info.get("mode", "")).left(16),
			"version": ver,
			"last_seen_ms": int(h["last_seen_ms"]),
			"compatible": ver == PROTOCOL_VERSION,
		}
		var key := "%s:%d" % [ip_pick, port]
		if fresh.has(key) and int((fresh[key] as Dictionary)["last_seen_ms"]) > int(entry["last_seen_ms"]):
			continue  # same ip:port from two ids (host restarted) -> keep newest
		fresh[key] = entry
	var changed := fresh.size() != servers.size()
	if not changed:
		for key in fresh:
			if not servers.has(key) or not _same_visible(fresh[key], servers[key]):
				changed = true
				break
	servers = fresh
	if changed:
		servers_changed.emit()


## Stable join-address choice when one host is heard via several routes:
## loopback (same PC) > an address on one of our own /24 subnets > lexicographically smallest.
func _pick_ip(ips: Dictionary) -> String:
	if ips.has("127.0.0.1"):
		return "127.0.0.1"
	var keys: Array = ips.keys()
	keys.sort()
	for ip in keys:
		for pre in _local_prefixes:
			if str(ip).begins_with(pre):
				return str(ip)
	return str(keys[0])


static func _same_visible(a: Dictionary, b: Dictionary) -> bool:
	for k in ["ip", "port", "name", "host", "players", "max", "state", "mode", "version", "compatible"]:
		if a.get(k) != b.get(k):
			return false
	return true


static func _normalize_ip(ip: String) -> String:
	if ip.begins_with("::ffff:"):
		return ip.substr(7)
	return ip


static func _num(v: Variant, fallback: float) -> float:
	if v is float or v is int:
		return float(v)
	return fallback
