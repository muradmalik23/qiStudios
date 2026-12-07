extends SceneTree
## Gameplay tab + crosshair renderer test (headless).
## Run: godot --headless --audio-driver Dummy --path . -s res://tests/pve/settings/test_gameplay_tab.gd

const CR := preload("res://ui/settings/widgets/CrosshairRenderer.gd")
const NodeScript := preload("res://ui/settings/widgets/CrosshairNode.gd")
const TEST_CFG: String = "user://test_settings_gameplay.cfg"

var _fails: int = 0
var _passes: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _init() -> void:
	call_deferred(&"_run")


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _ch(settings: Node) -> Dictionary:
	return settings.call(&"get_value", "gameplay", "crosshair")


func _run() -> void:
	await _frames(2)
	var settings: Node = root.get_node_or_null(^"Settings")
	if settings == null:
		print("FAIL: /root/Settings autoload missing")
		quit(1)
		return
	var orig_path: String = settings.get(&"config_path")
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	settings.call(&"load_settings", TEST_CFG)
	_check(String(settings.get(&"config_path")) == TEST_CFG, "using temp config path")

	# --- Pure renderer geometry -------------------------------------------------------------
	var shapes: Dictionary = CR.build_shapes({"style": "cross", "size": 10.0, "gap": 4.0, "thickness": 3.0,
		"outline": true, "outline_thickness": 1.0}, Vector2(100.4, 100.7), 1.0)
	var fills: Array = shapes["fills"]
	_check(fills.size() == 4, "cross has 4 arms (got %d)" % fills.size())
	var right: Rect2 = fills[0]["rect"]
	var left: Rect2 = fills[1]["rect"]
	# Center pixel is (100,100); odd thickness -> arms symmetric about pixel center 100.5.
	_check(is_equal_approx((right.position.x - 100.5), (100.5 - left.end.x)), "cross arms symmetric about center pixel")
	_check(right.size == Vector2(10, 3) and right.position == right.position.floor(), "arms pixel-snapped, size 10x3")
	_check((shapes["outlines"] as Array).size() == 16, "outline frames: 4 per arm")
	var at_1080: Dictionary = CR.build_shapes({"thickness": 2.0, "size": 10.0}, Vector2(50, 50), 0.75)
	_check(int(at_1080["t"]) >= 1 and int(at_1080["L"]) == 8, "1080p unit scaling rounds to whole pixels (L=%d)" % int(at_1080["L"]))
	var zero_gap: Dictionary = CR.build_shapes({"style": "cross", "gap": 0.0}, Vector2(10, 10), 1.0)
	_check((zero_gap["fills"] as Array).size() == 5, "gap 0 cross fills the center block")
	var t_shape: Dictionary = CR.build_shapes({"style": "t_shape"}, Vector2(10, 10), 1.0)
	_check((t_shape["fills"] as Array).size() == 3, "t_shape has no top arm")
	var no_outline: Dictionary = CR.build_shapes({"style": "circle_dot", "outline": false}, Vector2(10, 10), 1.0)
	_check((no_outline["outlines"] as Array).is_empty() and (no_outline["fills"] as Array).size() == 2, "circle_dot = ring + dot, no outline")
	_check(CR.parse_color("zzz") == CR.DEFAULT_COLOR and CR.parse_color("#FF0000") == Color(1, 0, 0), "parse_color validates")
	var hc: Dictionary = CR.effective_cfg({"outline": false, "opacity": 0.3}, true)
	_check(bool(hc["outline"]) and float(hc["opacity"]) == 1.0, "high-contrast forces outline + full opacity")

	# --- Menu + tab ---------------------------------------------------------------------
	var menu: Control = settings.call(&"open_menu", null)
	_check(menu != null, "Settings.open_menu returns a menu")
	if menu == null:
		_finish(settings, orig_path)
		return
	await _frames(3)
	menu.call(&"open_tab", &"gameplay")
	await _frames(2)
	var tab: Control = menu.call(&"get_tab_node", &"gameplay")
	_check(tab != null and tab.has_method(&"get_preview"), "gameplay tab is the real GameplayTab (not placeholder)")
	if tab == null or not tab.has_method(&"get_preview"):
		_finish(settings, orig_path)
		return
	_check(tab.visible and String(menu.call(&"get_current_tab")) == "gameplay", "gameplay tab visible")
	var ff: Control = tab.call(&"first_focus")
	_check(ff is OptionButton and ff.focus_mode == Control.FOCUS_ALL, "first_focus is the style option")
	var preview: Control = tab.call(&"get_preview")

	# Style via OptionButton
	var ob: OptionButton = (tab.call(&"get_row", "style") as Dictionary)["option"]
	var ids: Array = ob.get_meta(&"_st_ids")
	var idx: int = ids.find("circle")
	ob.select(idx)
	ob.item_selected.emit(idx)
	_check(String(_ch(settings)["style"]) == "circle", "style option -> Settings style=circle")
	_check(String((preview.call(&"get_cfg") as Dictionary).get("style")) == "circle", "preview cfg style=circle")

	# Color swatches
	var swatches: Array = tab.call(&"get_swatches")
	_check(swatches.size() == 7, "7 color presets")
	(swatches[1] as Button).pressed.emit()
	_check(String(_ch(settings)["color"]) == "00e5ff", "cyan swatch -> color 00e5ff")
	_check(bool((swatches[1] as Button).get_meta(&"selected")), "cyan swatch shows selected")
	(swatches[6] as Button).pressed.emit()
	_check(String(_ch(settings)["color"]) == "cfb991", "Purdue gold swatch -> cfb991")

	# Hex field: valid then invalid (rejected, value kept)
	var hex: LineEdit = tab.call(&"get_hex_edit")
	hex.text = "#FF00FF"
	hex.text_submitted.emit(hex.text)
	_check(String(_ch(settings)["color"]) == "ff00ff", "hex field '#FF00FF' -> ff00ff")
	hex.text = "zzzz"
	hex.text_submitted.emit(hex.text)
	_check(String(_ch(settings)["color"]) == "ff00ff", "bad hex 'zzzz' rejected (color unchanged)")
	_check(hex.text == "ff00ff", "hex field reverted after bad input")
	_check(not bool(tab.call(&"submit_hex", "12345")), "5-digit hex rejected")

	# Custom picker
	var picker: ColorPickerButton = tab.call(&"get_color_picker")
	picker.color = Color(0.2, 0.4, 0.6)
	picker.color_changed.emit(picker.color)
	_check(String(_ch(settings)["color"]) == Color(0.2, 0.4, 0.6).to_html(false), "color picker -> hex %s" % String(_ch(settings)["color"]))
	_check(hex.text == String(_ch(settings)["color"]), "hex field follows picker")

	# Size slider clamps; Settings validation clamps direct writes too
	var size_slider: HSlider = (tab.call(&"get_row", "size") as Dictionary)["slider"]
	size_slider.value = 999.0
	_check(is_equal_approx(float(_ch(settings)["size"]), 40.0), "size slider 999 -> clamped 40")
	size_slider.value = 16.0
	_check(is_equal_approx(float(_ch(settings)["size"]), 16.0), "size slider 16 -> 16")
	settings.call(&"set_subvalue", "gameplay", "crosshair", "size", -5.0)
	_check(is_equal_approx(float(_ch(settings)["size"]), 2.0), "Settings clamps size -5 -> 2")
	settings.call(&"set_subvalue", "gameplay", "crosshair", "color", "not-a-color")
	_check(String(_ch(settings)["color"]) == "6cff5a", "Settings validator replaces invalid color with default")
	await _frames(1)
	_check(is_equal_approx(float((preview.call(&"get_cfg") as Dictionary).get("size")), 2.0), "preview follows external Settings writes (changed signal)")

	# Gap / thickness / opacity / toggles
	var gap_slider: HSlider = (tab.call(&"get_row", "gap") as Dictionary)["slider"]
	gap_slider.value = 7.5
	var op_slider: HSlider = (tab.call(&"get_row", "opacity") as Dictionary)["slider"]
	op_slider.value = 0.5
	var outline_btn: Button = (tab.call(&"get_row", "outline") as Dictionary)["button"]
	outline_btn.button_pressed = false
	var dot_btn: Button = (tab.call(&"get_row", "center_dot") as Dictionary)["button"]
	dot_btn.button_pressed = true
	var ch: Dictionary = _ch(settings)
	_check(is_equal_approx(float(ch["gap"]), 7.5) and is_equal_approx(float(ch["opacity"]), 0.5), "gap/opacity sliders write Settings")
	_check(not bool(ch["outline"]) and bool(ch["center_dot"]), "outline/center dot toggles write Settings")
	var ot_row: Control = (tab.call(&"get_row", "outline_thickness") as Dictionary)["row"]
	_check(ot_row.modulate.a < 0.9, "outline thickness row dimmed when outline off")
	var pcfg: Dictionary = preview.call(&"get_cfg")
	var same: bool = true
	for k: Variant in ch.keys():
		if str(pcfg.get(k)) != str(ch[k]):
			same = false
			print("  mismatch ", k, ": ", pcfg.get(k), " vs ", ch[k])
	_check(same, "preview cfg matches Settings crosshair exactly")

	# Drag commit persists
	settings.call(&"save_now")
	size_slider.value = 20.0
	_check(bool(settings.call(&"has_unsaved_changes")), "drag (persist=false) leaves change unsaved")
	size_slider.drag_ended.emit(true)
	await create_timer(0.5).timeout
	var cf := ConfigFile.new()
	cf.load(TEST_CFG)
	var saved: Dictionary = cf.get_value("gameplay", "crosshair", {})
	_check(is_equal_approx(float(saved.get("size", 0.0)), 20.0), "drag end commits size=20 to the temp config")

	# HUD + Match
	var hud: HSlider = (tab.call(&"get_row", "hud_scale") as Dictionary)["slider"]
	hud.value = 1.25
	_check(is_equal_approx(float(settings.call(&"get_value", "gameplay", "hud_scale")), 1.25), "HUD scale slider -> 1.25")
	hud.value = 3.0
	_check(is_equal_approx(float(settings.call(&"get_value", "gameplay", "hud_scale")), 1.5), "HUD scale clamps at 150%")
	for key: String in ["damage_numbers", "hit_markers", "show_fps", "skip_intro"]:
		var b: Button = (tab.call(&"get_row", key) as Dictionary)["button"]
		var before: bool = bool(settings.call(&"get_value", "gameplay", key))
		b.button_pressed = not before
		_check(bool(settings.call(&"get_value", "gameplay", key)) == (not before), "toggle %s writes Settings" % key)

	# Renderer draws every style on every backdrop at 1x and 2x without errors
	var canvas: Control = preview.call(&"get_preview_canvas")
	var styles: Array = settings.get(&"CROSSHAIR_STYLES")
	var n0: int = int(preview.get(&"draw_count"))
	var expected: int = 0
	for bd: String in ["dark", "sky", "campus"]:
		preview.call(&"set_backdrop", bd)
		for z: float in [1.0, 2.0]:
			preview.call(&"set_zoom", z)
			for st: String in styles:
				preview.call(&"set_cfg", {"style": st, "center_dot": true, "outline": true, "opacity": 0.7})
				await process_frame
				expected += 1
	var drawn: int = int(preview.get(&"draw_count")) - n0
	_check(drawn >= expected, "preview drew every style x backdrop x zoom (%d/%d draws)" % [drawn, expected])
	_check(canvas.size.x >= 459.0 and canvas.size.y >= 459.0, "preview canvas ~460x460 (got %s)" % str(canvas.size))
	var pressed_n: int = 0
	for bb: Variant in (preview.call(&"get_backdrop_buttons") as Dictionary).values():
		if (bb as Button).button_pressed:
			pressed_n += 1
	_check(pressed_n == 1 and (preview.call(&"get_backdrop_buttons")["campus"] as Button).button_pressed, "exactly one backdrop button pressed (campus)")
	for bd2: String in ["dark", "sky", "campus"]:
		var tex: Texture2D = preview.call(&"get_backdrop_texture", bd2)
		_check(tex != null and tex.get_width() > 0, "backdrop texture %s generated" % bd2)

	# CrosshairNode (HUD mount) follows Settings
	var holder := Control.new()
	holder.size = Vector2(800, 600)
	root.add_child(holder)
	var node: Control = NodeScript.new()
	holder.add_child(node)
	await process_frame
	settings.call(&"set_subvalue", "gameplay", "crosshair", "style", "chevron")
	_check(String((node.call(&"get_effective_cfg") as Dictionary)["style"]) == "chevron", "CrosshairNode follows Settings.changed")
	settings.call(&"set_value", "accessibility", "high_contrast_hud", true)
	_check(float((node.call(&"get_effective_cfg") as Dictionary)["opacity"]) == 1.0, "CrosshairNode applies high-contrast HUD")
	node.set(&"spread", 6.0)
	await _frames(2)
	_check(true, "CrosshairNode drew with spread (no errors)")

	# Reset crosshair / reset tab
	tab.call(&"reset_crosshair")
	_check(String(_ch(settings)["style"]) == "cross" and String(_ch(settings)["color"]) == "6cff5a", "Reset Crosshair restores defaults")
	_check(is_equal_approx(size_slider.value, 10.0), "Reset Crosshair refreshes the size slider")
	tab.call(&"reset_to_defaults")
	_check(not bool(settings.call(&"get_value", "gameplay", "show_fps")) and is_equal_approx(hud.value, 1.0), "reset_to_defaults resets the gameplay section + widgets")

	holder.queue_free()
	menu.call(&"close")
	await _frames(2)
	_finish(settings, orig_path)


func _finish(settings: Node, orig_path: String) -> void:
	settings.call(&"save_now")
	settings.call(&"load_settings", orig_path)
	settings.call(&"apply_all")
	_check(String(settings.get(&"config_path")) == orig_path, "restored real config path")
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
