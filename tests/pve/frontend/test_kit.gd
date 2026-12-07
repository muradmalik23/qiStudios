extends SceneTree
## Headless smoke test for the shared front-end kit.

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var ok := true
	var FeStyle = load("res://ui/frontend/FeStyle.gd")
	var FeApi = load("res://ui/frontend/FeApi.gd")
	var FeButton = load("res://ui/frontend/FeButton.gd")
	if FeStyle == null or FeApi == null or FeButton == null:
		print("FAIL: kit scripts failed to load")
		quit(1)
		return
	var f: Font = FeStyle.font(&"bold")
	ok = _check(f != null and f != ThemeDB.fallback_font, "ChakraPetch Bold loads") and ok
	var th: Theme = FeStyle.theme()
	ok = _check(th != null and th.default_font != null, "theme builds") and ok
	var root_ctl := Control.new()
	root_ctl.theme = th
	root.add_child(root_ctl)
	for st in [&"primary", &"secondary", &"menu", &"ghost", &"danger"]:
		var b: Button = FeButton.new()
		b.setup("Play", st)
		root_ctl.add_child(b)
		ok = _check(b.text == "PLAY" and b.get_combined_minimum_size().x > 40, "button %s sizes" % st) and ok
	await process_frame
	ok = _check(FeApi.player_name() != "", "player_name fallback") and ok
	ok = _check(FeApi.local_ips().size() > 0, "local_ips") and ok
	var ranked: PackedStringArray = FeApi.rank_ips(PackedStringArray(["172.18.32.1", "169.254.1.2", "100.77.89.59", "100.64.33.206", "192.168.1.20", "127.0.0.1"]),
		{"172.18.32.1": "vEthernet (WSL (Hyper-V firewall))", "100.77.89.59": "Tailscale", "100.64.33.206": "Ethernet", "192.168.1.20": "Wi-Fi"})
	ok = _check(ranked.size() == 4 and ranked[0] == "192.168.1.20" and ranked[1] == "100.64.33.206" and ranked[3] == "172.18.32.1", "rank_ips prefers physical LAN, demotes WSL/VPN: %s" % [ranked]) and ok
	print("  local_ips on this machine: ", FeApi.local_ips())
	FeApi.ui_sound(&"click")  # must not error without AudioDirector
	ok = _check(FeApi.can_start_reason() is String, "can_start_reason") and ok
	print("PASS: kit" if ok else "FAIL: kit")
	quit(0 if ok else 1)


func _check(cond: bool, what: String) -> bool:
	print(("PASS: " if cond else "FAIL: ") + what)
	return cond
