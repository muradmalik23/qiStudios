extends RefCounted
## Guarded façade over the autoloads the front-end talks to (Net, LanDiscovery, Settings,
## AudioDirector, Match, EventBus). Those autoloads are being built in parallel by other
## teams, so EVERY call here is null/has_method-guarded and has an offline fallback.
## Usage:  const FeApi := preload("res://ui/frontend/FeApi.gd")
## No class_name on purpose.

const FRONTEND_SCENE := "res://ui/frontend/FrontEnd.tscn"
const LOBBY_SCENE := "res://ui/frontend/Lobby.tscn"
const RESULTS_SCENE := "res://ui/frontend/Results.tscn"
const GAME_PORT := 24565

## Mode ids match the CLI flag (--mode=short|full|dead) and Net.start_match(mode).
const MODES: Array[Dictionary] = [
	{"id": &"short", "name": "Short Shift", "blurb": "2 sectors + landmark boss", "minutes": 22},
	{"id": &"full", "name": "Full Semester", "blurb": "3 sectors, mid-boss + final boss", "minutes": 35},
	{"id": &"dead", "name": "Dead Week", "blurb": "Hard. 4 sectors. Boss wipe = run over", "minutes": 45},
]

const DIFFICULTIES: Array[Dictionary] = [
	{"id": &"easy", "name": "Pass / Fail", "blurb": "Forgiving robots, generous bleed-out"},
	{"id": &"normal", "name": "Standard Grading", "blurb": "The intended experience"},
	{"id": &"hard", "name": "Curved Against You", "blurb": "Tougher robots, fewer second chances"},
]


static func tree() -> SceneTree:
	return Engine.get_main_loop() as SceneTree


static func autoload(name: String) -> Node:
	var t := tree()
	if t == null or t.root == null:
		return null
	return t.root.get_node_or_null(name)


static func net() -> Node:
	return autoload("Net")


static func lan() -> Node:
	return autoload("LanDiscovery")


static func settings() -> Node:
	return autoload("Settings")


static func audio() -> Node:
	return autoload("AudioDirector")


static func match_node() -> Node:
	return autoload("Match")


static func event_bus() -> Node:
	return autoload("EventBus")


## Call `method` on `obj` with `args` if it exists, else return `fallback`.
static func call_safe(obj: Object, method: StringName, args: Array = [], fallback: Variant = null) -> Variant:
	if obj == null or not is_instance_valid(obj) or not obj.has_method(method):
		return fallback
	return obj.callv(method, args)


static func connect_safe(obj: Object, sig: StringName, cb: Callable) -> bool:
	if obj == null or not is_instance_valid(obj) or not obj.has_signal(sig):
		return false
	if not obj.is_connected(sig, cb):
		obj.connect(sig, cb)
	return true


static func disconnect_safe(obj: Object, sig: StringName, cb: Callable) -> void:
	if obj == null or not is_instance_valid(obj) or not obj.has_signal(sig):
		return
	if obj.is_connected(sig, cb):
		obj.disconnect(sig, cb)


# ---------------------------------------------------------------- audio
## UI sound ids used by the front-end: hover, click, back, confirm, error, ready, unready,
## toast, start, join, leave, tab.
## Frontend id -> AudioDirector/SoundRegistry id (audio/director/SoundRegistry.gd).
const UI_SOUND_MAP: Dictionary = {
	&"hover": &"ui_hover", &"click": &"sfx_ui_click", &"tab": &"ui_hover",
	&"back": &"ui_back", &"cancel": &"ui_back", &"confirm": &"ui_confirm",
	&"select": &"ui_confirm", &"error": &"ui_deny", &"deny": &"ui_deny",
	&"ready": &"ui_ready", &"unready": &"ui_back", &"toast": &"ui_confirm",
	&"start": &"ui_ready", &"join": &"ui_confirm", &"leave": &"ui_back",
	&"copy": &"ui_confirm",
}


static func ui_sound(id: StringName) -> void:
	call_safe(audio(), &"play_ui", [UI_SOUND_MAP.get(id, id)])


static func music(state: StringName) -> void:
	call_safe(audio(), &"set_music_state", [state])


# ---------------------------------------------------------------- settings
static func get_setting(section: StringName, key: StringName, default_value: Variant) -> Variant:
	var s := settings()
	if s != null and s.has_method(&"get_value"):
		return s.call(&"get_value", section, key, default_value)
	# Fallback: our own tiny cfg so name / last_ip still persist before Settings lands.
	var cfg := ConfigFile.new()
	if cfg.load("user://frontend_fallback.cfg") == OK:
		return cfg.get_value(String(section), String(key), default_value)
	return default_value


static func set_setting(section: StringName, key: StringName, value: Variant) -> void:
	var s := settings()
	if s != null and s.has_method(&"set_value"):
		s.call(&"set_value", section, key, value)
		return
	var cfg := ConfigFile.new()
	cfg.load("user://frontend_fallback.cfg")
	cfg.set_value(String(section), String(key), value)
	cfg.save("user://frontend_fallback.cfg")


static func player_name() -> String:
	var n := str(get_setting(&"network", &"player_name", "")).strip_edges()
	# Settings' schema default is "Boilermaker": treat it as unset (never use the OS user name).
	if n == "" or n == "Boilermaker":
		n = "Operator"
	return n.left(16)


## True once the player has chosen their own callsign.
static func has_custom_name() -> bool:
	var n := str(get_setting(&"network", &"player_name", "")).strip_edges()
	return n != "" and n != "Boilermaker"


static func set_player_name(n: String) -> void:
	set_setting(&"network", &"player_name", n.strip_edges().left(16))


static func last_ip() -> String:
	return str(get_setting(&"network", &"last_ip", "127.0.0.1"))


static func set_last_ip(ip: String) -> void:
	set_setting(&"network", &"last_ip", ip.strip_edges())


## Opens the Settings panel (Settings team) under `parent`. Returns the panel or null.
static func open_settings(parent: Node) -> Node:
	var s := settings()
	if s != null and s.has_method(&"open_menu"):
		return s.call(&"open_menu", parent) as Node
	return null


# ---------------------------------------------------------------- net
static func is_host() -> bool:
	var n := net()
	if n != null and n.has_method(&"is_host"):
		return bool(n.call(&"is_host"))
	var t := tree()
	return t != null and t.root.multiplayer.is_server()


static func local_peer_id() -> int:
	var n := net()
	if n != null and n.has_method(&"local_peer_id"):
		return int(n.call(&"local_peer_id"))
	var t := tree()
	return t.root.multiplayer.get_unique_id() if t != null else 1


static func is_online() -> bool:
	var t := tree()
	if t == null:
		return false
	var p := t.root.multiplayer.multiplayer_peer
	return p != null and not (p is OfflineMultiplayerPeer) \
		and p.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## peer_id -> {name, ready, color, loadout}
static func players() -> Dictionary:
	var n := net()
	if n != null:
		var p: Variant = n.get(&"players")
		if p is Dictionary:
			return p
	return {}


static func host_game(pname: String) -> int:
	var r: Variant = call_safe(net(), &"host", [pname], ERR_UNAVAILABLE)
	return int(r) if r != null else OK


static func join_game(ip: String, pname: String) -> int:
	var r: Variant = call_safe(net(), &"join", [ip, pname], ERR_UNAVAILABLE)
	return int(r) if r != null else OK


static func leave_game() -> void:
	call_safe(net(), &"leave")


static func set_ready(ready: bool) -> void:
	call_safe(net(), &"set_ready", [ready])


static func set_loadout(loadout: Dictionary) -> void:
	call_safe(net(), &"set_loadout", [loadout])


static func set_match_option(key: StringName, value: Variant) -> void:
	call_safe(net(), &"set_match_option", [key, value])


static func match_options() -> Dictionary:
	var n := net()
	if n != null:
		if n.has_method(&"get_match_options"):
			var r: Variant = n.call(&"get_match_options")
			if r is Dictionary:
				return r
		var mo: Variant = n.get(&"match_options")
		if mo is Dictionary:
			return mo
	return {}


static func start_match(mode: StringName) -> void:
	call_safe(net(), &"start_match", [mode])


static func ping_ms(peer_id: int) -> int:
	var r: Variant = call_safe(net(), &"get_ping", [peer_id], null)
	if r != null:
		return int(r)
	var p: Variant = players().get(peer_id, {})
	if p is Dictionary and p.has("ping"):
		return int(p["ping"])
	return -1


## LAN IPv4 addresses of this machine (for "share this IP" in the lobby).
## "ip:port" a client joined (or "" when unknown / hosting). Wraps Net.get_join_address().
static func join_address() -> String:
	var r: Variant = call_safe(net(), &"get_join_address", [], "")
	return str(r) if r != null else ""


static func local_ips() -> PackedStringArray:
	var n := net()
	var raw := PackedStringArray()
	if n != null and n.has_method(&"get_local_ips"):
		var r: Variant = n.call(&"get_local_ips")
		if r is PackedStringArray or r is Array:
			raw = PackedStringArray(r)
	if raw.is_empty():
		for a in IP.get_local_addresses():
			if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254"):
				raw.append(a)
	var out := rank_ips(raw, _iface_names())
	if out.is_empty():
		out.append("127.0.0.1")
	return out


## ip -> interface friendly name (best effort; empty on platforms without names).
static func _iface_names() -> Dictionary:
	var m := {}
	for iface in IP.get_local_interfaces():
		var nm := str(iface.get("friendly", iface.get("name", "")))
		for a in iface.get("addresses", []):
			m[str(a)] = nm
	return m


## Orders IPv4 addresses so the one friends on the same LAN should type comes first:
## physical LAN private ranges first; virtual adapters (WSL/Hyper-V/VirtualBox/VMware/Docker)
## and overlay VPNs (Tailscale/ZeroTier/Hamachi) last. Drops loopback/link-local/IPv6.
static func rank_ips(addrs: PackedStringArray, names: Dictionary = {}) -> PackedStringArray:
	var scored: Array = []
	for a in addrs:
		if a.count(".") != 3 or a.begins_with("127.") or a.begins_with("169.254"):
			continue
		var s := 50
		if a.begins_with("192.168."):
			s = 0
		elif a.begins_with("10."):
			s = 5
		elif _in_172_private(a):
			s = 10
		elif a.begins_with("100.") and _second_octet(a) >= 64 and _second_octet(a) <= 127:
			s = 30  # CGNAT: could be campus LAN or a VPN overlay
		var nm := str(names.get(a, "")).to_lower()
		for v in ["vethernet", "wsl", "hyper-v", "virtualbox", "vmware", "docker", "vbox", "loopback"]:
			if nm.contains(v):
				s += 200
		for v in ["tailscale", "zerotier", "hamachi", "wireguard", "vpn"]:
			if nm.contains(v):
				s += 100
		if nm.contains("ethernet") or nm.contains("wi-fi") or nm.contains("wifi") or nm.contains("wlan") or nm.begins_with("en") or nm.begins_with("eth"):
			s -= 3
		scored.append([s, a])
	scored.sort_custom(func(x, y): return x[0] < y[0])
	var out := PackedStringArray()
	for e in scored:
		if not out.has(e[1]):
			out.append(e[1])
	return out


static func _second_octet(a: String) -> int:
	var p := a.split(".")
	return int(p[1]) if p.size() > 1 else -1


static func _in_172_private(a: String) -> bool:
	if not a.begins_with("172."):
		return false
	var o := _second_octet(a)
	return o >= 16 and o <= 31


static func game_port() -> int:
	var n := net()
	if n != null:
		var p: Variant = n.get(&"PORT")
		if p is int:
			return p
	return GAME_PORT


# ---------------------------------------------------------------- lan discovery
## Returns Array[Dictionary] normalized to {ip, port, name, n, max, state, ping, compatible, mode}.
## Accepts LanDiscovery.get_servers() entries using either `players` or `n` for the count,
## or the research-doc `found` dict (ip -> {info, t}).
static func lan_servers() -> Array:
	var l := lan()
	if l == null:
		return []
	var raw: Array = []
	if l.has_method(&"get_servers"):
		var r: Variant = l.call(&"get_servers")
		if r is Array:
			raw = r
	else:
		var found: Variant = l.get(&"found")
		if found is Dictionary:
			for ip in found.keys():
				var e: Variant = found[ip]
				var info: Dictionary = (e.get("info", {}) if e is Dictionary else {}).duplicate()
				info["ip"] = str(ip)
				raw.append(info)
	var out: Array = []
	for e in raw:
		if not (e is Dictionary):
			continue
		var d: Dictionary = e
		var count: Variant = d.get("players", d.get("n", 1))
		if count is Array or count is Dictionary:
			count = count.size()
		out.append({
			"ip": str(d.get("ip", "")), "port": int(d.get("port", GAME_PORT)),
			"name": str(d.get("name", d.get("host_name", "Host"))),
			"n": int(count), "max": int(d.get("max", 5)),
			"state": str(d.get("state", "lobby")), "ping": int(d.get("ping", -1)),
			"age_ms": int(d.get("age_ms", -1)),
			"compatible": bool(d.get("compatible", true)), "mode": str(d.get("mode", "")),
		})
	return out


## Starts the LAN listener. Returns false when the port is held by another instance on this
## PC (then the UI shows "Join by IP"). Returns true if LanDiscovery is absent (no error to show).
static func lan_start_listen() -> bool:
	var l := lan()
	if l == null:
		return true
	for m in [&"start_listening", &"start_listen"]:
		if l.has_method(m):
			return bool(l.call(m))
	return true


static func lan_stop_listen() -> void:
	var l := lan()
	if l == null:
		return
	for m in [&"stop_listening", &"stop_listen"]:
		if l.has_method(m):
			l.call(m)
			return


static func lan_refresh() -> void:
	var l := lan()
	if l == null:
		return
	if l.has_method(&"refresh"):
		l.call(&"refresh")
	else:
		lan_stop_listen()
		lan_start_listen()


static func start_offline(pname: String) -> void:
	call_safe(net(), &"start_offline", [pname])


static func return_to_lobby() -> void:
	call_safe(net(), &"return_to_lobby")


static func can_start() -> bool:
	var r: Variant = call_safe(net(), &"can_start", [], null)
	if r != null:
		return bool(r)
	return can_start_reason() == ""


## "" when the host may START; otherwise a human reason for the disabled tooltip.
static func can_start_reason() -> String:
	var n := net()
	if n != null and n.has_method(&"can_start_reason"):
		return str(n.call(&"can_start_reason"))
	if not is_host():
		return "Only the host can start the match"
	var ps := players()
	if ps.is_empty():
		return ""  # offline / Net not ready: solo start allowed
	var waiting: Array[String] = []
	var me := local_peer_id()
	for id in ps.keys():
		if int(id) == me:
			continue
		var p: Dictionary = ps[id]
		if not bool(p.get("ready", false)):
			waiting.append(str(p.get("name", "Player")))
	if waiting.is_empty():
		return ""
	if waiting.size() == 1:
		return "Waiting for %s to ready up" % waiting[0]
	return "Waiting for %d players to ready up (%s)" % [waiting.size(), ", ".join(waiting)]


## Toast that survived a scene change ({text, kind} or {}).
static func pop_pending_toast() -> Dictionary:
	var r: Variant = call_safe(net(), &"pop_pending_toast", [], {})
	return r if r is Dictionary else {}


static func last_error() -> String:
	var n := net()
	if n == null:
		return ""
	return str(n.get(&"last_error")) if n.get(&"last_error") != null else ""


# ---------------------------------------------------------------- match results
static func match_results() -> Dictionary:
	var r: Variant = call_safe(match_node(), &"get_results", [], {})
	return r if r is Dictionary else {}


# ---------------------------------------------------------------- scenes
static func goto_scene(path: String) -> void:
	var t := tree()
	if t != null and ResourceLoader.exists(path):
		t.change_scene_to_file.call_deferred(path)
