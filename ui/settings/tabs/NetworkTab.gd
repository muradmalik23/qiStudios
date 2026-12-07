extends Control
## NETWORK tab. Owner: Settings team.
## Player name (sanitized exactly like the lobby does, live "will appear as" preview,
## pushed to /root/Net immediately if you're already in a lobby), last Join-by-IP address
## with format validation, and a LAN info card (ports + this PC's LAN addresses) so friends
## know what to type.

const ST := preload("res://ui/settings/SettingsTheme.gd")

const SECTION: String = "network"
const NAME_MAX: int = 16
const FALLBACK_GAME_PORT: int = 24565
const FALLBACK_DISCOVERY_PORT: int = 24566

var _settings: Node = null
var _menu: Control = null
var _rows: Dictionary = {}
var _first: Control = null
var _name_edit: LineEdit = null
var _name_hint: Label = null
var _ip_edit: LineEdit = null
var _ip_hint: Label = null
var _ports_label: Label = null
var _ips_label: Label = null
var _local_ips: Array = []


func setup(settings: Node, menu: Control) -> void:
	_settings = settings
	_menu = menu
	var body: Dictionary = ST.make_tab_body(self)
	var list: VBoxContainer = body["list"]

	# --- Identity -----------------------------------------------------------
	ST.section_header(list, "Identity")
	var nr: Dictionary = ST.line_edit_row(list, "Player Name", String(_sv_get("player_name", "Boilermaker")), NAME_MAX,
		func(t: String) -> void: commit_player_name(t),
		"Shown above your head, in the lobby and on the scoreboard. Up to 16 characters. Brackets, quotes and most symbols are removed.",
		"Boilermaker")
	_rows["player_name"] = nr
	_name_edit = nr["line_edit"]
	_name_edit.name = "PlayerNameEdit"
	_name_edit.text_changed.connect(_on_name_text_changed)
	ST.wire_sounds(_name_edit)
	_name_hint = _hint_label(list)

	# --- Join by IP ---------------------------------------------------------
	ST.section_header(list, "Join by IP")
	var ir: Dictionary = ST.line_edit_row(list, "Last Join Address", String(_sv_get("last_ip", "127.0.0.1")), 64,
		func(t: String) -> void: commit_last_ip(t),
		"Pre-filled in \"Join by IP\". An IPv4 address (192.168.1.23), a hostname, optionally with :port.",
		"192.168.1.23")
	_rows["last_ip"] = ir
	_ip_edit = ir["line_edit"]
	_ip_edit.name = "LastIpEdit"
	_ip_edit.text_changed.connect(_on_ip_text_changed)
	ST.wire_sounds(_ip_edit)
	_ip_hint = _hint_label(list)

	# --- LAN info -----------------------------------------------------------
	ST.section_header(list, "Hosting on LAN")
	var card := PanelContainer.new()
	card.add_theme_stylebox_override(&"panel", ST._sb(ST.BG_WELL, Color(1, 1, 1, 0.10), 1, 8, 22, 14))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override(&"separation", 8)
	card.add_child(cv)
	_ips_label = ST.make_label("", ST.FONT_LABEL, ST.TEXT)
	_ips_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(_ips_label)
	_ports_label = ST.make_label("", ST.FONT_DESC, ST.TEXT_MUTED)
	_ports_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(_ports_label)
	var fw := ST.make_label("Friends on the same Wi-Fi/LAN pick your game from the server list, or type your address in \"Join by IP\". "
		+ "If they can't see you, allow BOILER DOWN through Windows Firewall on Private networks.", ST.FONT_DESC, ST.TEXT_DIM)
	fw.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cv.add_child(fw)
	_rows["copy_ip"] = ST.button_row(list, "Copy My Address", "Copy",
		func() -> void: _copy_ip(),
		"Copies your LAN address to the clipboard so you can paste it in chat.")
	_rows["refresh_ips"] = ST.button_row(list, "Re-detect Network", "Refresh",
		func() -> void:
			_refresh_lan_info()
			_status("Network addresses refreshed"),
		"Run this after switching Wi-Fi or plugging in a cable.")

	_refresh_lan_info()
	_on_name_text_changed(_name_edit.text)
	_on_ip_text_changed(_ip_edit.text)
	if _settings != null and _settings.has_signal(&"changed"):
		_settings.connect(&"changed", _on_settings_changed)


func _on_settings_changed(section: StringName, _key: StringName, _value: Variant) -> void:
	if section == &"network":
		refresh()  # skips fields the player is currently typing in


func _hint_label(list: VBoxContainer) -> Label:
	var m := MarginContainer.new()
	m.add_theme_constant_override(&"margin_right", 18)
	m.add_theme_constant_override(&"margin_top", -2)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_child(m)
	var l := ST.make_label("", ST.FONT_DESC, ST.TEXT_MUTED)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	m.add_child(l)
	return l


# ---------------------------------------------------------------------------
# Player name
# ---------------------------------------------------------------------------

func sanitize_name(raw: String) -> String:
	if _settings != null and _settings.has_method(&"sanitize_player_name"):
		return String(_settings.call(&"sanitize_player_name", raw))
	return raw.strip_edges().substr(0, NAME_MAX)


func _on_name_text_changed(t: String) -> void:
	if _name_hint == null:
		return
	var clean: String = sanitize_name(t)
	if clean.is_empty():
		_name_hint.text = "Name can't be empty — it would stay \"%s\"." % String(_sv_get("player_name", "Boilermaker"))
		_name_hint.add_theme_color_override(&"font_color", ST.DANGER)
	elif clean != t.strip_edges():
		_name_hint.text = "Will appear as: %s   (some characters aren't allowed)" % clean
		_name_hint.add_theme_color_override(&"font_color", ST.GOLD_BRIGHT)
	else:
		_name_hint.text = "Will appear as: %s" % clean
		_name_hint.add_theme_color_override(&"font_color", ST.TEXT_MUTED)


## Commits a name (Enter / focus loss). Returns the stored name. Empty/invalid input is
## rejected and the previous name is kept.
func commit_player_name(raw: String) -> String:
	var prev: String = String(_sv_get("player_name", "Boilermaker"))
	var clean: String = sanitize_name(raw)
	if clean.is_empty():
		_set_text_silent(_name_edit, prev)
		_on_name_text_changed(prev)
		if not raw.strip_edges().is_empty() or raw != prev:
			_status("Name can't be empty — kept \"%s\"" % prev, ST.DANGER)
		return prev
	var changed: bool = false
	if _settings != null:
		changed = bool(_settings.call(&"set_value", SECTION, "player_name", clean, true))
	var stored: String = String(_sv_get("player_name", clean))
	_set_text_silent(_name_edit, stored)
	_on_name_text_changed(stored)
	if changed:
		_push_name_to_net(stored)
		_status("Player name set to \"%s\"" % stored)
	return stored


func _push_name_to_net(n: String) -> void:
	if not is_inside_tree():
		return
	var net: Node = get_node_or_null(^"/root/Net")
	if net != null and net.has_method(&"set_player_name"):
		net.call(&"set_player_name", n)


# ---------------------------------------------------------------------------
# Last IP
# ---------------------------------------------------------------------------

## True for IPv4 ("192.168.1.23"), hostnames ("gamepc", "box.local") and either with ":port".
static func is_valid_address(raw: String) -> bool:
	var s: String = raw.strip_edges()
	if s.is_empty() or s.length() > 64:
		return false
	var host: String = s
	if s.count(":") == 1:
		var parts: PackedStringArray = s.split(":")
		host = parts[0]
		if not parts[1].is_valid_int():
			return false
		var port: int = parts[1].to_int()
		if port < 1 or port > 65535:
			return false
	elif s.count(":") > 1:
		return false
	if host.is_empty():
		return false
	var octets: PackedStringArray = host.split(".")
	var all_numeric: bool = true
	for o: String in octets:
		if not o.is_valid_int() or o.begins_with("+") or o.begins_with("-"):
			all_numeric = false
			break
	if all_numeric:
		if octets.size() != 4:
			return false
		for o2: String in octets:
			if o2.is_empty() or o2.length() > 3 or o2.to_int() > 255:
				return false
		return true
	# Hostname (RFC 1123 labels).
	if host.length() > 253:
		return false
	for label: String in octets:
		if label.is_empty() or label.length() > 63 or label.begins_with("-") or label.ends_with("-"):
			return false
		for i: int in label.length():
			var c: int = label.unicode_at(i)
			var ok: bool = (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 45
			if not ok:
				return false
	return true


func _on_ip_text_changed(t: String) -> void:
	if _ip_hint == null:
		return
	if is_valid_address(t):
		_ip_hint.text = "Looks good."
		_ip_hint.add_theme_color_override(&"font_color", ST.OK)
	else:
		_ip_hint.text = "Not a valid address — use an IPv4 like 192.168.1.23 or a PC name (optionally :port)."
		_ip_hint.add_theme_color_override(&"font_color", ST.DANGER)


func commit_last_ip(raw: String) -> String:
	var prev: String = String(_sv_get("last_ip", "127.0.0.1"))
	var s: String = raw.strip_edges()
	if not is_valid_address(s):
		_set_text_silent(_ip_edit, prev)
		_on_ip_text_changed(prev)
		if s != prev:
			_status("Invalid address — kept %s" % prev, ST.DANGER)
		return prev
	var changed: bool = false
	if _settings != null:
		changed = bool(_settings.call(&"set_value", SECTION, "last_ip", s, true))
	var stored: String = String(_sv_get("last_ip", s))
	_set_text_silent(_ip_edit, stored)
	_on_ip_text_changed(stored)
	if changed:
		_status("Join address saved: %s" % stored)
	return stored


# ---------------------------------------------------------------------------
# LAN info
# ---------------------------------------------------------------------------

static func is_private_ipv4(s: String) -> bool:
	if s.contains(":") or s.count(".") != 3:
		return false
	var p: PackedStringArray = s.split(".")
	for o: String in p:
		if not o.is_valid_int():
			return false
	var a: int = p[0].to_int()
	var b: int = p[1].to_int()
	return a == 10 or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168)


## RFC1918 private ranges plus 100.64.0.0/10 (carrier-grade/shared address space). Campus and
## dorm networks (and Tailscale) hand out 100.64/10 addresses, so a strict RFC1918 filter would
## hide the only usable address on those networks.
static func is_lan_ipv4(s: String) -> bool:
	if is_private_ipv4(s):
		return true
	if s.contains(":") or s.count(".") != 3:
		return false
	var p: PackedStringArray = s.split(".")
	if not p[0].is_valid_int() or not p[1].is_valid_int():
		return false
	return p[0].to_int() == 100 and p[1].to_int() >= 64 and p[1].to_int() <= 127


const _VIRTUAL_IFACE_HINTS: Array = ["vethernet", "wsl", "hyper-v", "virtualbox", "vmware", "docker", "vbox", "loopback", "npcap"]
const _VPN_IFACE_HINTS: Array = ["tailscale", "zerotier", "hamachi", "radmin", "wireguard", "openvpn", "tap-windows", "tun"]


static func _iface_kind(friendly: String) -> String:
	var f: String = friendly.to_lower()
	for h: String in _VIRTUAL_IFACE_HINTS:
		if f.contains(h):
			return "virtual"
	for h2: String in _VPN_IFACE_HINTS:
		if f.contains(h2):
			return "vpn"
	return "lan"


## Returns [{ip, iface, kind}] for this PC's LAN-usable IPv4 addresses. kind: "lan" (real
## adapter), "vpn" (Tailscale/ZeroTier/...: works for friends on the same VPN), "virtual"
## (WSL/Hyper-V/VM adapters: useless to friends). Sorted lan → vpn → virtual, 192.168 first.
static func get_lan_entries() -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	for itf: Variant in IP.get_local_interfaces():
		if not (itf is Dictionary):
			continue
		var d: Dictionary = itf
		var friendly: String = String(d.get("friendly", d.get("name", "")))
		for a: Variant in d.get("addresses", []):
			var s: String = String(a)
			if is_lan_ipv4(s) and not seen.has(s):
				seen[s] = true
				out.append({"ip": s, "iface": friendly, "kind": _iface_kind(friendly)})
	# Fallback when interface enumeration isn't available on the platform.
	for a2: Variant in IP.get_local_addresses():
		var s2: String = String(a2)
		if is_lan_ipv4(s2) and not seen.has(s2):
			seen[s2] = true
			out.append({"ip": s2, "iface": "", "kind": "lan"})
	var rank := func(e: Dictionary) -> int:
		var k: int = {"lan": 0, "vpn": 10, "virtual": 20}.get(String(e["kind"]), 5)
		var ip: String = String(e["ip"])
		if ip.begins_with("192.168."):
			return k
		if ip.begins_with("10."):
			return k + 1
		if ip.begins_with("100."):
			return k + 2
		return k + 3
	out.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
		var rx: int = rank.call(x)
		var ry: int = rank.call(y)
		return rx < ry if rx != ry else String(x["ip"]) < String(y["ip"]))
	return out


static func get_lan_addresses() -> Array:
	var out: Array = []
	for e: Dictionary in get_lan_entries():
		out.append(String(e["ip"]))
	return out


func _ports() -> Vector2i:
	var gp: int = FALLBACK_GAME_PORT
	var dp: int = FALLBACK_DISCOVERY_PORT
	if is_inside_tree():
		var net: Node = get_node_or_null(^"/root/Net")
		if net != null:
			var g: Variant = net.get(&"PORT")
			var d: Variant = net.get(&"DISCOVERY_PORT")
			if g is int and int(g) > 0:
				gp = int(g)
			if d is int and int(d) > 0:
				dp = int(d)
	return Vector2i(gp, dp)


func _refresh_lan_info() -> void:
	var entries: Array = get_lan_entries()
	var useful: Array = entries.filter(func(e: Dictionary) -> bool: return String(e["kind"]) != "virtual")
	var shown: Array = useful if not useful.is_empty() else entries
	_local_ips = []
	var parts: PackedStringArray = []
	for e: Dictionary in shown:
		_local_ips.append(String(e["ip"]))
		var tag: String = String(e["iface"])
		match String(e["kind"]):
			"vpn":
				tag = "%s, VPN: friends on it only" % tag
			"virtual":
				tag = "%s, virtual adapter" % tag
		parts.append(String(e["ip"]) + ("  (%s)" % tag if not tag.is_empty() else ""))
	var p: Vector2i = _ports()
	if _ips_label != null:
		if _local_ips.is_empty():
			_ips_label.text = "Your LAN address: not detected (are you connected to a network?)"
			_ips_label.add_theme_color_override(&"font_color", ST.GOLD_BRIGHT)
		else:
			_ips_label.text = "Your LAN address%s:\n%s" % ["" if _local_ips.size() == 1 else "es", "\n".join(parts)]
			_ips_label.add_theme_color_override(&"font_color", ST.TEXT)
	if _ports_label != null:
		_ports_label.text = "Ports: %d UDP (game)  ·  %d UDP (LAN discovery)" % [p.x, p.y]
	var cr: Dictionary = _rows.get("copy_ip", {})
	if not cr.is_empty():
		(cr["button"] as Button).disabled = _local_ips.is_empty()


func get_local_ips_shown() -> Array:
	return _local_ips.duplicate()


func _copy_ip() -> void:
	if _local_ips.is_empty():
		_status("No LAN address detected", ST.DANGER)
		return
	DisplayServer.clipboard_set(String(_local_ips[0]))
	_status("Copied %s" % String(_local_ips[0]))


# ---------------------------------------------------------------------------
# Helpers + tab contract
# ---------------------------------------------------------------------------

func _set_text_silent(le: LineEdit, t: String) -> void:
	if le == null or le.text == t:
		return
	var caret: int = le.caret_column
	le.text = t
	le.caret_column = mini(caret, t.length())


func _status(text: String, col: Color = ST.OK) -> void:
	if _menu != null and _menu.has_method(&"show_status"):
		_menu.call(&"show_status", text, col)


func _sv_get(key: String, fallback: Variant) -> Variant:
	if _settings == null:
		return fallback
	return _settings.call(&"get_value", SECTION, key, fallback)


func refresh() -> void:
	if _name_edit != null and not _name_edit.has_focus():
		_set_text_silent(_name_edit, String(_sv_get("player_name", "Boilermaker")))
		_on_name_text_changed(_name_edit.text)
	if _ip_edit != null and not _ip_edit.has_focus():
		_set_text_silent(_ip_edit, String(_sv_get("last_ip", "127.0.0.1")))
		_on_ip_text_changed(_ip_edit.text)
	_refresh_lan_info()


func reset_to_defaults() -> void:
	if _settings != null:
		_settings.call(&"reset_section", SECTION)
		_push_name_to_net(String(_sv_get("player_name", "Boilermaker")))
	refresh()


## Esc while typing: throw away the edit and leave the field (instead of closing the menu).
func handle_back() -> bool:
	for le: LineEdit in [_name_edit, _ip_edit]:
		if le != null and le.has_focus():
			var editing: bool = bool(le.call(&"is_editing")) if le.has_method(&"is_editing") else true
			if not editing:
				return false
			var key: String = "player_name" if le == _name_edit else "last_ip"
			var saved: String = String(_sv_get(key, ""))
			_set_text_silent(le, saved)
			if le == _name_edit:
				_on_name_text_changed(saved)
			else:
				_on_ip_text_changed(saved)
			# Leave edit mode but keep keyboard focus on the field so navigation continues.
			if le.has_method(&"unedit"):
				le.call(&"unedit")
			else:
				le.release_focus()
			return true
	return false


## Non-text control on purpose: focusing a LineEdit would swallow Q/E tab switching.
func first_focus() -> Control:
	for key: String in ["copy_ip", "refresh_ips"]:
		var r: Dictionary = _rows.get(key, {})
		if not r.is_empty() and not (r["button"] as Button).disabled:
			return r["button"]
	return null


func get_row(key: String) -> Dictionary:
	return _rows.get(key, {})
