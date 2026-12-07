extends SceneTree
## Tests ACCESSIBILITY + NETWORK settings tabs. Uses a temp config; restores the player's settings.

const ACC_PATH := "res://ui/settings/tabs/AccessibilityTab.gd"
const NET_PATH := "res://ui/settings/tabs/NetworkTab.gd"
const TEST_CFG := "user://test_settings_accessibility_network.cfg"

var _fails: int = 0
var _passes: int = 0


func _initialize() -> void:
	call_deferred(&"_run")


func _check(cond: bool, what: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", what)
	else:
		_fails += 1
		print("FAIL: ", what)


func _run() -> void:
	var st: Node = root.get_node_or_null(^"Settings")
	if st == null:
		print("FAIL: /root/Settings autoload missing")
		quit(1)
		return
	var orig_path: String = st.get(&"config_path")
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	st.call(&"load_settings", TEST_CFG)
	st.call(&"apply_all")
	await process_frame

	# ---------------- ACCESSIBILITY ----------------
	var acc_scr: Script = load(ACC_PATH)
	_check(acc_scr != null and acc_scr.can_instantiate(), "AccessibilityTab parses")
	var acc: Control = acc_scr.new()
	acc.size = Vector2(2000, 1200)
	root.add_child(acc)
	acc.call(&"setup", st, null)
	await process_frame
	_check(acc.call(&"first_focus") is Control, "accessibility first_focus returns a control")

	var cb_ob: OptionButton = (acc.call(&"get_row", "colorblind") as Dictionary)["option"]
	var ids: Array = cb_ob.get_meta(&"_st_ids")
	var idx: int = ids.find("deutan")
	cb_ob.select(idx)
	cb_ob.item_selected.emit(idx)
	_check(String(st.call(&"get_value", "accessibility", "colorblind")) == "deutan", "colorblind option writes Settings (deutan)")
	var pf: Dictionary = st.call(&"get_post_filter_state")
	_check(int(pf["mode"]) == 2 and bool(pf["visible"]), "post filter mode=2 and visible after deutan (%s)" % str(pf))
	var preview: Node = acc.call(&"get_preview")
	var want_enemy: Color = st.call(&"get_palette_color", &"enemy")
	_check(preview != null and (preview.call(&"get_swatch_color", "enemy") as Color).is_equal_approx(want_enemy),
		"preview enemy swatch follows deutan palette")

	var str_slider: HSlider = (acc.call(&"get_row", "colorblind_strength") as Dictionary)["slider"]
	str_slider.value = 0.0
	pf = st.call(&"get_post_filter_state")
	_check(is_zero_approx(float(st.call(&"get_value", "accessibility", "colorblind_strength"))), "strength slider writes 0")
	_check(not bool(pf["visible"]), "strength 0 hides post filter (%s)" % str(pf))
	str_slider.value = 0.6
	pf = st.call(&"get_post_filter_state")
	_check(bool(pf["visible"]) and absf(float(pf["strength"]) - 0.6) < 0.001, "strength 0.6 shows filter at 0.6")

	idx = ids.find("none")
	cb_ob.select(idx)
	cb_ob.item_selected.emit(idx)
	pf = st.call(&"get_post_filter_state")
	_check(int(pf["mode"]) == 0 and not bool(pf["visible"]), "colorblind Off hides filter")
	_check(not str_slider.editable and str_slider.focus_mode == Control.FOCUS_NONE and str_slider.modulate.a < 0.5,
		"strength slider disabled + dimmed when colorblind Off")

	var sub_ob: OptionButton = (acc.call(&"get_row", "subtitle_size") as Dictionary)["option"]
	var sids: Array = sub_ob.get_meta(&"_st_ids")
	var px_before: int = int(acc.call(&"get_sample_font_px"))
	var hi: int = sids.find("huge")
	sub_ob.select(hi)
	sub_ob.item_selected.emit(hi)
	var px_huge: int = int(acc.call(&"get_sample_font_px"))
	_check(px_huge == int(st.call(&"get_subtitle_font_px")) and px_huge == 46 and px_huge > px_before,
		"subtitle size huge -> sample font %d px (was %d)" % [px_huge, px_before])
	var lo: int = sids.find("small")
	sub_ob.select(lo)
	sub_ob.item_selected.emit(lo)
	_check(int(acc.call(&"get_sample_font_px")) == 22, "subtitle size small -> sample font 22 px")

	var bg_btn: Button = (acc.call(&"get_row", "subtitle_background") as Dictionary)["button"]
	bg_btn.button_pressed = false
	_check(bool(st.call(&"get_value", "accessibility", "subtitle_background")) == false, "subtitle background toggle writes Settings")

	# Subtitles mirror stays in sync with audio/subtitles set elsewhere.
	st.call(&"set_value", "audio", "subtitles", false)
	var sub_btn: Button = (acc.call(&"get_row", "subtitles") as Dictionary)["button"]
	_check(sub_btn.button_pressed == false, "subtitles mirror follows audio/subtitles change")
	sub_btn.button_pressed = true
	_check(bool(st.call(&"get_value", "audio", "subtitles")) == true, "subtitles mirror writes audio/subtitles")

	var shake_btn: Button = (acc.call(&"get_row", "reduce_shake") as Dictionary)["button"]
	shake_btn.button_pressed = true
	_check(is_equal_approx(float(st.call(&"get_camera_shake_scale")), 0.25), "reduce shake toggle -> shake scale 0.25")
	var hc_btn: Button = (acc.call(&"get_row", "high_contrast_hud") as Dictionary)["button"]
	hc_btn.button_pressed = true
	_check(bool(st.call(&"get_value", "accessibility", "high_contrast_hud")), "high contrast toggle writes Settings")

	acc.call(&"reset_to_defaults")
	_check(String(st.call(&"get_value", "accessibility", "subtitle_size")) == "medium" and not shake_btn.button_pressed
		and int(acc.call(&"get_sample_font_px")) == 28, "accessibility reset restores defaults + widgets")
	st.call(&"set_value", "accessibility", "subtitle_size", "large")
	st.call(&"set_value", "accessibility", "colorblind", "tritan")
	_check(sub_ob.get_item_text(sub_ob.selected) == "Large" and String(ids[cb_ob.selected]) == "tritan"
		and int(acc.call(&"get_sample_font_px")) == 36, "external Settings changes re-sync the tab widgets")
	st.call(&"reset_section", "accessibility")

	# ---------------- NETWORK ----------------
	var net_scr: Script = load(NET_PATH)
	_check(net_scr != null and net_scr.can_instantiate(), "NetworkTab parses")
	var net: Control = net_scr.new()
	net.size = Vector2(2000, 1200)
	root.add_child(net)
	net.call(&"setup", st, null)
	await process_frame
	var le: LineEdit = (net.call(&"get_row", "player_name") as Dictionary)["line_edit"]
	_check(le.text == "Boilermaker", "name field shows default")
	var ff: Variant = net.call(&"first_focus")
	_check(ff == null or (ff is BaseButton), "network first_focus is not a text field (%s)" % str(ff))
	_check(not le.select_all_on_focus, "name field doesn't select-all on focus")
	le.text_submitted.emit("[b]Evil<>Name that is way too long")
	var stored: String = String(st.call(&"get_value", "network", "player_name"))
	_check(stored.length() <= 16 and not stored.contains("[") and not stored.contains("]")
		and not stored.contains("<") and not stored.contains(">") and not stored.is_empty(),
		"evil name sanitized -> '%s'" % stored)
	_check(le.text == stored, "name field shows sanitized name")
	le.text_submitted.emit("   ")
	_check(String(st.call(&"get_value", "network", "player_name")) == stored and le.text == stored, "blank name rejected, previous kept")
	le.text_submitted.emit("[]<>{}")
	_check(String(st.call(&"get_value", "network", "player_name")) == stored, "all-invalid name rejected, previous kept")
	le.text_submitted.emit("Purdue Pete")
	_check(String(st.call(&"get_value", "network", "player_name")) == "Purdue Pete", "valid name stored")

	var ip: LineEdit = (net.call(&"get_row", "last_ip") as Dictionary)["line_edit"]
	ip.text_submitted.emit("192.168.1.42")
	_check(String(st.call(&"get_value", "network", "last_ip")) == "192.168.1.42", "valid IPv4 stored")
	ip.text_submitted.emit("999.1.1.1")
	_check(String(st.call(&"get_value", "network", "last_ip")) == "192.168.1.42" and ip.text == "192.168.1.42", "invalid IPv4 rejected")
	ip.text_submitted.emit("gamer-pc.local:24565")
	_check(String(st.call(&"get_value", "network", "last_ip")) == "gamer-pc.local:24565", "hostname:port stored")
	ip.text_submitted.emit("bad host!")
	_check(String(st.call(&"get_value", "network", "last_ip")) == "gamer-pc.local:24565", "hostname with space/! rejected")
	_check(not bool(net_scr.call(&"is_valid_address", "1.2.3")) and not bool(net_scr.call(&"is_valid_address", "1.2.3.4:70000"))
		and bool(net_scr.call(&"is_valid_address", "10.0.0.5:24565")), "address validator edge cases")
	_check(bool(net_scr.call(&"is_private_ipv4", "172.20.1.1")) and not bool(net_scr.call(&"is_private_ipv4", "172.32.0.1"))
		and not bool(net_scr.call(&"is_private_ipv4", "8.8.8.8")) and not bool(net_scr.call(&"is_private_ipv4", "127.0.0.1")),
		"private IPv4 filter")
	_check(bool(net_scr.call(&"is_lan_ipv4", "100.64.33.206")) and not bool(net_scr.call(&"is_lan_ipv4", "100.128.0.1"))
		and not bool(net_scr.call(&"is_lan_ipv4", "169.254.1.1")), "LAN filter includes 100.64/10 campus range, excludes link-local")
	_check(String(net_scr.call(&"_iface_kind", "vEthernet (WSL (Hyper-V firewall))")) == "virtual"
		and String(net_scr.call(&"_iface_kind", "Tailscale")) == "vpn" and String(net_scr.call(&"_iface_kind", "Ethernet")) == "lan",
		"interface classification (virtual/vpn/lan)")
	var shown: Array = net.call(&"get_local_ips_shown")
	var all_private: bool = true
	for a: Variant in shown:
		if not bool(net_scr.call(&"is_lan_ipv4", String(a))):
			all_private = false
	_check(all_private, "LAN info lists only LAN-range IPv4 (%s)" % str(shown))
	print("INFO: lan entries = ", str(net_scr.call(&"get_lan_entries")))

	net.call(&"reset_to_defaults")
	_check(le.text == "Boilermaker" and ip.text == "127.0.0.1", "network reset restores defaults + fields")

	# ---------------- cleanup ----------------
	acc.queue_free()
	net.queue_free()
	await process_frame
	st.call(&"save_now")  # flush pending test writes to the TEST file before switching back
	st.call(&"load_settings", orig_path)
	st.call(&"apply_all")
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
