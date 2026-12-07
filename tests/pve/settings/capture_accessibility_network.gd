extends SceneTree
## Visual capture of the ACCESSIBILITY + NETWORK tabs (needs Vulkan; hold .tools/capture.lock).

const OUT := "res://build/logs/settings/"
const TEST_CFG := "user://test_settings_capture_accnet.cfg"


func _initialize() -> void:
	call_deferred(&"_run")


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var p: String = ProjectSettings.globalize_path(OUT + name)
	img.save_png(p)
	print("SHOT: ", p, " ", img.get_size())


func _scroll(tab: Control, v: int) -> void:
	for c: Node in tab.get_children():
		if c is ScrollContainer:
			(c as ScrollContainer).scroll_vertical = v


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var st: Node = root.get_node(^"Settings")
	var orig: String = st.get(&"config_path")
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	st.call(&"load_settings", TEST_CFG)
	st.call(&"apply_all")
	var bg := ColorRect.new()
	bg.color = Color(0.12, 0.16, 0.22)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var menu: Control = st.call(&"open_menu")
	await _frames(10)
	menu.call(&"open_tab", &"accessibility")
	await _frames(10)
	await _shot("acc_off.png")
	var acc: Control = menu.call(&"get_tab_node", &"accessibility")
	_scroll(acc, 700)
	await _frames(6)
	await _shot("acc_subtitles.png")
	_scroll(acc, 0)
	st.call(&"set_value", "accessibility", "colorblind", "deutan")
	st.call(&"set_value", "accessibility", "subtitle_size", "huge")
	await _frames(8)
	await _shot("acc_deutan.png")
	_scroll(acc, 700)
	await _frames(6)
	await _shot("acc_subtitles_huge.png")
	st.call(&"set_value", "accessibility", "colorblind", "none")
	menu.call(&"open_tab", &"network")
	await _frames(10)
	var net: Control = menu.call(&"get_tab_node", &"network")
	var le: LineEdit = (net.call(&"get_row", "player_name") as Dictionary)["line_edit"]
	le.text = "[b]Evil<>Name"
	le.text_changed.emit(le.text)
	await _frames(6)
	await _shot("net.png")
	st.call(&"close_menu")
	await _frames(4)
	st.call(&"save_now")
	st.call(&"load_settings", orig)
	st.call(&"apply_all")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	quit(0)
