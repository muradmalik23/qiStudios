extends Node
## Net boot scene (harness). Used by run_lan_*.bat and tools/run_lan_test.ps1.
##
## 1. If /root/Net or /root/LanDiscovery are not registered as autoloads, instantiate
##    res://autoload/Net.gd / LanDiscovery.gd and add them to /root under those exact names
##    (deferred; Net then parses the CLI in its own _ready). If Net IS a real autoload it has
##    already parsed the CLI — we never re-run CLI handling here.
## 2. No --host / --join / --offline in the user args → go to the project's main scene.
## 3. Otherwise Net drives the flow (lobby / autostart / match). If no lobby scene exists and we
##    are not autostarting, this scene stays up and shows a tiny fallback lobby
##    (player list + host "START" button / Enter key) so the .bat launchers are usable.

const NET_SCRIPT := "res://autoload/Net.gd"
const DISCOVERY_SCRIPT := "res://autoload/LanDiscovery.gd"
const SELF_SCENE := "res://net/NetBoot.tscn"
const FALLBACK_MAIN := "res://ui/TitleScreen.tscn"

var _args: Dictionary = {}
var _label: Label = null
var _start_btn: Button = null
var _status_time: float = 0.0


func _ready() -> void:
	_args = _parse_user_args()
	var created_net: bool = _ensure_autoload("Net", NET_SCRIPT)
	_ensure_autoload("LanDiscovery", DISCOVERY_SCRIPT)
	print("NET_BOOT args=", _args, " net_created=", created_net)
	var wants_net: bool = _args.has("host") or _args.has("join") or _args.has("offline")
	if not wants_net:
		call_deferred("_goto_main_scene")
		return
	if not DisplayServer.get_name() == "headless":
		_build_fallback_ui()


## Returns true if we had to create the node ourselves.
func _ensure_autoload(node_name: String, script_path: String) -> bool:
	var root: Window = get_tree().root
	if root.get_node_or_null(node_name) != null:
		return false
	if not ResourceLoader.exists(script_path):
		push_warning("NetBoot: %s missing, cannot create /root/%s" % [script_path, node_name])
		return false
	var scr: Variant = load(script_path)
	if not (scr is Script):
		push_warning("NetBoot: %s failed to load" % script_path)
		return false
	var inst: Object = (scr as Script).new()
	if not (inst is Node):
		push_warning("NetBoot: %s is not a Node script" % script_path)
		return false
	var n: Node = inst as Node
	n.name = node_name
	root.add_child.call_deferred(n)
	return true


func _parse_user_args() -> Dictionary:
	var out: Dictionary = {}
	for a: String in OS.get_cmdline_user_args():
		if not a.begins_with("--"):
			continue
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		out[kv[0]] = kv[1] if kv.size() > 1 else true
	return out


func _goto_main_scene() -> void:
	var main: String = str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if main == "" or main == SELF_SCENE or not ResourceLoader.exists(main):
		main = FALLBACK_MAIN
	if not ResourceLoader.exists(main):
		push_error("NetBoot: no main scene to go to")
		return
	print("NET_BOOT goto_main ", main)
	get_tree().change_scene_to_file(main)


# ---------------------------------------------------------------- fallback lobby UI

func _build_fallback_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = Vector2(40, 40)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(460, 0)
	panel.add_child(box)
	_label = Label.new()
	_label.text = "Connecting..."
	box.add_child(_label)
	_start_btn = Button.new()
	_start_btn.text = "START MATCH (Enter)"
	_start_btn.visible = false
	_start_btn.pressed.connect(_on_start_pressed)
	box.add_child(_start_btn)


func _process(delta: float) -> void:
	if _label == null:
		return
	_status_time += delta
	if _status_time < 0.25:
		return
	_status_time = 0.0
	var net: Node = get_node_or_null("/root/Net")
	if net == null:
		_label.text = "Net autoload missing."
		return
	var lines: PackedStringArray = []
	var hosting: bool = _args.has("host")
	lines.append("BOILER DOWN — LAN " + ("HOST" if hosting else "CLIENT"))
	if hosting and net.has_method("get_local_ips"):
		var ips: Variant = net.call("get_local_ips")
		lines.append("Your IP(s): " + ", ".join(PackedStringArray(ips if ips is Array else [])))
		lines.append("Port %d (UDP)" % _net_port(net))
	var players: Variant = net.get("players")
	if players is Dictionary:
		lines.append("Squad (%d/5):" % (players as Dictionary).size())
		var ids: Array = (players as Dictionary).keys()
		ids.sort()
		for id: Variant in ids:
			var info: Variant = (players as Dictionary)[id]
			var pname: String = str((info as Dictionary).get("name", "?")) if info is Dictionary else str(info)
			lines.append("  [%s] %s" % [str(id), pname])
	var err: Variant = net.get("last_error")
	if err is String and (err as String) != "":
		lines.append("Last error: " + str(err))
	var is_host: bool = net.has_method("is_host") and bool(net.call("is_host"))
	if hosting and is_host:
		lines.append("Press Enter / click START when everyone has joined.")
	elif not hosting:
		lines.append("Waiting for host to start...")
	_label.text = "\n".join(lines)
	if _start_btn != null:
		_start_btn.visible = hosting and is_host


func _net_port(net: Node) -> int:
	# Prefer Net's own resolution (cli --port or PORT const), then cli, then the contract default.
	if net.has_method("_game_port"):
		var v: Variant = net.call("_game_port")
		if v is int and int(v) > 0:
			return int(v)
	var cli: Variant = net.get("cli")
	if cli is Dictionary and (cli as Dictionary).has("port"):
		var p: int = str((cli as Dictionary)["port"]).to_int()
		if p > 0:
			return p
	var consts: Dictionary = net.get_script().get_script_constant_map() if net.get_script() != null else {}
	if consts.has("PORT"):
		return int(consts["PORT"])
	return 24565


func _unhandled_input(event: InputEvent) -> void:
	if _start_btn == null or not _start_btn.visible:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var k: Key = (event as InputEventKey).keycode
		if k == KEY_ENTER or k == KEY_KP_ENTER:
			_on_start_pressed()


func _on_start_pressed() -> void:
	var net: Node = get_node_or_null("/root/Net")
	if net == null or not net.has_method("start_match"):
		return
	var mode: String = str(_args.get("mode", "short"))
	var err: Variant = net.call("start_match", mode, true)
	print("NET_BOOT start_match -> ", err)
