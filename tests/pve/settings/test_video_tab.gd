extends "res://tests/pve/settings/helpers/settings_test_base.gd"
## VIDEO tab: staged display settings (Apply -> 10 s Keep/Revert countdown), live rows,
## preset <-> GraphicsPresetManager sync, render_scale validation, legacy GraphicsMenu shim.
## Run: godot --headless --audio-driver Dummy --path . -s res://tests/pve/settings/test_video_tab.gd


func _init() -> void:
	test_name = "video_tab"


func _vid(k: String) -> Variant:
	return S.call(&"get_value", "video", k)


func _pick(ob: OptionButton, id: Variant) -> bool:
	var ids: Array = ob.get_meta(&"_st_ids", [])
	for i: int in ids.size():
		if str(ids[i]) == str(id):
			ob.select(i)
			ob.item_selected.emit(i)
			return true
	return false


func run_tests() -> void:
	use_temp_config("main")
	S.call(&"apply_all")
	var gpm: Node = root.get_node_or_null(^"/root/GraphicsPresetManager")
	check(gpm != null, "GraphicsPresetManager autoload present")

	var menu: Control = S.call(&"open_menu", null)
	check(menu != null, "Settings.open_menu returned a menu")
	if menu == null:
		return
	await wait_frames(2)
	menu.call(&"open_tab", &"video")
	await wait_frames(2)
	check_eq(menu.call(&"get_current_tab"), &"video", "menu switched to the video tab")
	var tab: Control = menu.call(&"get_tab_node", &"video")
	check(tab != null and tab.has_method(&"apply_display"), "video tab is the real VideoTab script (not a placeholder)")
	if tab == null or not tab.has_method(&"apply_display"):
		return

	# --- Rows present ------------------------------------------------------
	for k: String in ["window_mode", "resolution", "vsync", "fps_cap", "preset", "render_scale", "upscaler",
			"fov", "brightness", "motion_blur", "apply_bar"]:
		check(not (tab.call(&"get_row", k) as Dictionary).is_empty(), "row '%s' built" % k)
	var first: Variant = tab.call(&"first_focus")
	check(first is Control and (first as Control).focus_mode == Control.FOCUS_ALL, "first_focus is a focusable control")

	var apply_btn: Button = menu.find_child("DisplayApplyButton", true, false) as Button
	var revert_btn: Button = menu.find_child("DisplayRevertButton", true, false) as Button
	check(apply_btn != null and revert_btn != null, "Apply/Revert buttons exist")

	var wm0: String = String(_vid("window_mode"))
	var alt_mode: String = "windowed" if wm0 != "windowed" else "borderless"
	info("initial window_mode=%s, staging %s" % [wm0, alt_mode])
	if apply_btn != null:
		check(apply_btn.disabled, "Apply disabled with nothing staged")

	# --- Stage via the actual OptionButton --------------------------------
	var wm_ob: OptionButton = (tab.call(&"get_row", "window_mode") as Dictionary).get("option") as OptionButton
	check(wm_ob != null and _pick(wm_ob, alt_mode), "window mode option selectable")
	check_eq(String(_vid("window_mode")), wm0, "staging does NOT change Settings")
	check(bool(tab.call(&"has_staged_changes")), "has_staged_changes after edit")
	if apply_btn != null:
		check(not apply_btn.disabled and not revert_btn.disabled, "Apply/Revert enabled when staged != current")
	check(not bool(tab.call(&"is_capturing")), "not capturing while merely staged")

	# Revert button discards staged edits.
	if revert_btn != null:
		revert_btn.pressed.emit()
	check(not bool(tab.call(&"has_staged_changes")), "Revert button discards staged edits")
	check_eq(String(_vid("window_mode")), wm0, "value still unchanged after Revert")

	# --- Apply -> expire -> reverted ---------------------------------------
	tab.call(&"stage_value", "window_mode", alt_mode)
	if apply_btn != null:
		apply_btn.pressed.emit()
	else:
		tab.call(&"apply_display")
	await wait_frames(1)
	check_eq(String(_vid("window_mode")), alt_mode, "Apply changes Settings value")
	check(bool(tab.call(&"is_confirm_pending")), "confirm countdown pending after Apply")
	check(bool(tab.call(&"is_capturing")), "tab captures input (blocks tab cycling) during countdown")
	var rem: float = float(tab.call(&"get_countdown_remaining"))
	check(rem > 8.0 and rem <= 10.0, "countdown starts at ~10 s (%.2f)" % rem)
	var keep_btn: Button = menu.find_child("KeepButton", true, false) as Button
	var cd_label: Label = menu.find_child("CountdownLabel", true, false) as Label
	check(keep_btn != null and menu.find_child("RevertButton", true, false) != null, "Keep/Revert confirm buttons visible")
	check(cd_label != null and cd_label.text.contains("s"), "countdown label shows seconds (%s)" % (cd_label.text if cd_label else "<none>"))
	var disk: ConfigFile = read_cfg(String(S.get(&"config_path")))
	var disk_wm: String = String(disk.get_value("video", "window_mode", wm0)) if disk != null else wm0
	check_eq(disk_wm, wm0, "unconfirmed display value NOT written to disk")
	tab.call(&"expire_countdown")
	check_eq(String(_vid("window_mode")), wm0, "countdown expiry reverts to previous value")
	check(not bool(tab.call(&"is_confirm_pending")), "no longer pending after expiry")
	check(menu.find_child("KeepButton", true, false) == null, "confirm overlay removed after expiry")

	# --- Real timer path -----------------------------------------------------
	tab.set(&"countdown_seconds", 0.3)
	tab.call(&"stage_value", "window_mode", alt_mode)
	check(bool(tab.call(&"apply_display")), "apply_display returns true")
	check_eq(String(_vid("window_mode")), alt_mode, "applied before timer")
	await wait_seconds(0.8)
	check_eq(String(_vid("window_mode")), wm0, "_process countdown auto-reverts at 0")

	# --- Esc during countdown = Revert ------------------------------------
	tab.set(&"countdown_seconds", 10.0)
	tab.call(&"stage_value", "window_mode", alt_mode)
	tab.call(&"apply_display")
	check(bool(tab.call(&"handle_back")), "handle_back consumes Esc during countdown")
	check_eq(String(_vid("window_mode")), wm0, "Esc during countdown reverts")

	# --- Keep persists ------------------------------------------------------
	tab.call(&"stage_value", "window_mode", alt_mode)
	tab.call(&"stage_value", "vsync", "off")
	tab.call(&"apply_display")
	keep_btn = menu.find_child("KeepButton", true, false) as Button
	if keep_btn != null:
		keep_btn.pressed.emit()
	else:
		tab.call(&"keep_display")
	check(not bool(tab.call(&"is_confirm_pending")), "Keep closes the confirm")
	check_eq(String(_vid("window_mode")), alt_mode, "Keep: window_mode persists in memory")
	check_eq(String(_vid("vsync")), "off", "Keep: vsync persists in memory")
	disk = read_cfg(String(S.get(&"config_path")))
	check(disk != null and String(disk.get_value("video", "window_mode", "")) == alt_mode, "Keep: window_mode written to disk")

	# --- handle_back / on_menu_closing -----------------------------------
	tab.call(&"stage_value", "window_mode", wm0)
	check(bool(tab.call(&"handle_back")), "handle_back consumes Esc with staged edits")
	check(not bool(tab.call(&"has_staged_changes")), "staged edits discarded by Esc")
	check(not bool(tab.call(&"handle_back")), "handle_back returns false with nothing staged/pending")
	tab.call(&"stage_value", "window_mode", wm0)
	tab.call(&"apply_display")
	tab.call(&"on_menu_closing")
	check_eq(String(_vid("window_mode")), alt_mode, "on_menu_closing reverts an unconfirmed change")
	check(not bool(tab.call(&"is_confirm_pending")) and not bool(tab.call(&"has_staged_changes")), "on_menu_closing clears pending+staged")

	# --- Reset to defaults: display only staged ---------------------------
	S.call(&"set_value", "video", "fov", 100.0)
	tab.call(&"reset_to_defaults")
	check_eq(float(_vid("fov")), float(S.call(&"get_default", "video", "fov")), "reset restores live key fov")
	check_eq(String(_vid("window_mode")), alt_mode, "reset does NOT apply display defaults directly")
	check(bool(tab.call(&"has_staged_changes")), "reset stages display defaults for Apply")
	tab.call(&"discard_staged")

	# --- Live rows -----------------------------------------------------------
	var fps_ob: OptionButton = (tab.call(&"get_row", "fps_cap") as Dictionary).get("option") as OptionButton
	check(fps_ob != null and _pick(fps_ob, 144), "fps cap option selectable")
	check_eq(int(_vid("fps_cap")), 144, "fps cap applies immediately")
	check_eq(Engine.max_fps, 144, "Engine.max_fps follows fps cap")
	var mb: Dictionary = tab.call(&"get_row", "motion_blur")
	var mb_btn: BaseButton = mb.get("control") as BaseButton
	if mb_btn != null:
		var before: bool = bool(_vid("motion_blur"))
		mb_btn.button_pressed = not before
		check_eq(bool(_vid("motion_blur")), not before, "motion blur toggle applies immediately")

	# --- Preset sync ---------------------------------------------------------
	var pr_ob: OptionButton = (tab.call(&"get_row", "preset") as Dictionary).get("option") as OptionButton
	check(pr_ob != null and pr_ob.item_count >= 4, "preset option has Auto + presets (%d items)" % (pr_ob.item_count if pr_ob else 0))
	if pr_ob != null:
		check(pr_ob.get_item_text(0).begins_with("Auto"), "first preset item is Auto (%s)" % pr_ob.get_item_text(0))
		check(_pick(pr_ob, "HIGH"), "HIGH selectable")
	check_eq(String(_vid("preset")), "HIGH", "preset row writes video/preset")
	if gpm != null:
		check_eq(String(gpm.get(&"current_preset_name")), "HIGH", "GPM follows video/preset")
		gpm.call(&"set_preset", &"LAPTOP")
		check_eq(String(_vid("preset")), "LAPTOP", "legacy GPM.set_preset writes video/preset")
		check_eq(String(gpm.get(&"current_preset_name")), "LAPTOP", "GPM current stays LAPTOP (no ping-pong)")
		if pr_ob != null:
			var pids: Array = pr_ob.get_meta(&"_st_ids", [])
			check(pr_ob.selected >= 0 and pr_ob.selected < pids.size() and str(pids[pr_ob.selected]) == "LAPTOP", "preset widget refreshed to LAPTOP")
		S.call(&"set_value", "video", "preset", "auto")
		var rec: String = String(gpm.call(&"detect_recommended_preset_name"))
		check_eq(String(gpm.get(&"current_preset_name")), rec, "auto -> GPM uses recommended %s" % rec)
		check_eq(String(_vid("preset")), "auto", "auto stays auto after GPM applies recommendation")
		gpm.call(&"set_preset", StringName(rec))
		check_eq(String(_vid("preset")), "auto", "re-applying the recommended preset keeps 'auto'")

	# --- render_scale validation + upscaler dependency -----------------------
	S.call(&"set_value", "video", "render_scale", 0.2)
	check_eq(float(_vid("render_scale")), 0.5, "render_scale 0.2 clamps to 0.5")
	S.call(&"set_value", "video", "render_scale", 3.0)
	check_eq(float(_vid("render_scale")), 1.0, "render_scale 3.0 clamps to 1.0")
	S.call(&"set_value", "video", "render_scale", "abc")
	check_eq(float(_vid("render_scale")), 1.0, "render_scale 'abc' rejected/falls back to 1.0")
	var up_ob: OptionButton = (tab.call(&"get_row", "upscaler") as Dictionary).get("option") as OptionButton
	if up_ob != null:
		check(up_ob.disabled, "upscaler disabled at 100% render scale")
		S.call(&"set_value", "video", "render_scale", 0.75)
		check(not up_ob.disabled, "upscaler enabled at 75% render scale")
		var rs_sl: HSlider = (tab.call(&"get_row", "render_scale") as Dictionary).get("slider") as HSlider
		check(rs_sl != null and is_equal_approx(rs_sl.value, 0.75), "render scale slider refreshed from Settings")
	S.call(&"set_value", "video", "render_scale", 1.0)

	# --- Resolution row disabled when not windowed ----------------------------
	var res_ob: OptionButton = (tab.call(&"get_row", "resolution") as Dictionary).get("option") as OptionButton
	if res_ob != null:
		tab.call(&"stage_value", "window_mode", "borderless")
		check(res_ob.disabled, "resolution disabled when staged mode is borderless")
		tab.call(&"stage_value", "window_mode", "windowed")
		check(not res_ob.disabled, "resolution enabled when staged mode is windowed")
		tab.call(&"discard_staged")

	# Close the menu with a pending confirm: must revert.
	tab.call(&"stage_value", "window_mode", wm0)
	tab.call(&"apply_display")
	S.call(&"close_menu")
	await wait_frames(3)
	check_eq(String(_vid("window_mode")), alt_mode, "closing the menu during countdown reverts")
	check(not bool(S.call(&"is_menu_open")), "menu closed")

	# --- Legacy GraphicsMenu shim -------------------------------------------
	var gm_script: GDScript = load("res://ui/GraphicsMenu.gd")
	check(gm_script != null and gm_script.can_instantiate(), "GraphicsMenu.gd parses")
	if gm_script != null and gm_script.can_instantiate():
		var gm: Node = gm_script.new()
		root.add_child(gm)
		track_node(gm)
		await wait_frames(2)
		check(not bool(gm.call(&"is_open")), "shim starts closed")
		gm.call(&"open_menu")
		await wait_frames(2)
		check(bool(gm.call(&"is_open")), "shim open_menu -> is_open")
		check(bool(S.call(&"is_menu_open")), "shim opened the Settings menu")
		var m2: Variant = S.call(&"get_menu")
		if m2 is Control:
			check_eq((m2 as Control).call(&"get_current_tab"), &"video", "shim opened on the video tab")
		gm.call(&"close_menu")
		await wait_frames(3)
		check(not bool(gm.call(&"is_open")) and not bool(S.call(&"is_menu_open")), "shim close_menu closes Settings menu")
		gm.call(&"toggle_menu")
		await wait_frames(2)
		check(bool(S.call(&"is_menu_open")), "shim toggle_menu opens")
		gm.call(&"toggle_menu")
		await wait_frames(3)
		check(not bool(S.call(&"is_menu_open")), "shim toggle_menu closes")
		var snap: Variant = gm.call(&"get_telemetry_snapshot")
		check(snap is Dictionary, "shim get_telemetry_snapshot returns Dictionary")
		gm.call(&"select_preset", 1)
		check_eq(String(_vid("preset")), String(gpm.call(&"get_preset_name", 1)) if gpm else "HIGH", "shim select_preset(1) writes video/preset")
		gm.call(&"apply_recommended_preset")
		check_eq(String(_vid("preset")), "auto", "shim apply_recommended_preset -> auto")

		var em: Node = gm_script.new()
		em.set(&"embedded_mode", true)
		em.set(&"handle_f2_hotkey", false)
		em.set(&"manage_pause_and_mouse", false)
		root.add_child(em)
		track_node(em)
		await wait_frames(2)
		check(true, "embedded GraphicsMenu instantiated without crashing")
		em.call(&"open_menu")
		await wait_frames(2)
		check(bool(em.call(&"is_open")), "embedded shim open_menu shows the card")
		em.call(&"close_menu")
		await wait_frames(1)
		if S.call(&"is_menu_open"):
			S.call(&"close_menu")
			await wait_frames(2)

	# --- Host freed mid-countdown (reviewer P1) -------------------------------
	if S.call(&"has_unsaved_changes"):
		S.call(&"save_now")
	var host := Control.new()
	root.add_child(host)
	var hm: Control = S.call(&"open_menu", host)
	await wait_frames(2)
	hm.call(&"open_tab", &"video")
	await wait_frames(2)
	var hvt: Control = hm.call(&"get_tab_node", &"video")
	var hbefore: String = String(_vid("window_mode"))
	var htarget: String = "windowed" if hbefore != "windowed" else "borderless"
	hvt.call(&"stage_value", "window_mode", htarget)
	check(bool(hvt.call(&"apply_display")), "host-free: countdown started")
	check_eq(String(_vid("window_mode")), htarget, "host-free: unconfirmed value applied")
	host.free()
	await wait_frames(3)
	check(not bool(S.call(&"is_menu_open")), "host-free: menu gone with host")
	check_eq(String(_vid("window_mode")), hbefore, "host-free: unconfirmed display reverted in memory")
	if S.call(&"has_unsaved_changes"):
		S.call(&"save_now")
	var hdisk: ConfigFile = read_cfg(String(S.get(&"config_path")))
	var hdisk_wm: String = String(hdisk.get_value("video", "window_mode", hbefore)) if hdisk != null else hbefore
	check_eq(hdisk_wm, hbefore, "host-free: unconfirmed display mode NOT persisted to disk")
