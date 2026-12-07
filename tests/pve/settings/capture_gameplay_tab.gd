extends SceneTree
## Vulkan capture of the Gameplay tab (NOT a headless test). Run under .tools\capture.lock:
## godot --audio-driver Dummy --path . -s res://tests/pve/settings/capture_gameplay_tab.gd -- --out=build/logs/settings

const TEST_CFG: String = "user://test_settings_gameplay_capture.cfg"


func _init() -> void:
	call_deferred(&"_run")


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _shot(path: String) -> void:
	await _frames(6)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png(path)
	print("CAPTURED: ", path, " ", img.get_size())


func _run() -> void:
	var out_dir: String = "build/logs/settings"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	var abs_dir: String = ProjectSettings.globalize_path("res://").path_join(out_dir)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var settings: Node = root.get_node(^"Settings")
	var orig: String = settings.get(&"config_path")
	settings.call(&"load_settings", TEST_CFG)
	settings.call(&"set_value", "video", "window_mode", "windowed")
	settings.call(&"set_value", "video", "resolution", "1920x1080")
	await _frames(10)
	var menu: Control = settings.call(&"open_menu", null)
	await _frames(4)
	menu.call(&"open_tab", &"gameplay")
	var tab: Control = menu.call(&"get_tab_node", &"gameplay")
	var preview: Control = tab.call(&"get_preview")
	preview.call(&"set_backdrop", "campus")
	await _frames(20)
	await _shot(abs_dir.path_join("gameplay_tab_default.png"))

	settings.call(&"set_subvalue", "gameplay", "crosshair", "style", "circle_dot")
	(tab.call(&"get_swatches")[3] as Button).pressed.emit()
	preview.call(&"set_backdrop", "sky")
	preview.call(&"set_zoom", 2.0)
	tab.call(&"refresh")
	await _shot(abs_dir.path_join("gameplay_tab_circle_sky_2x.png"))

	settings.call(&"set_subvalue", "gameplay", "crosshair", "style", "chevron")
	(tab.call(&"get_swatches")[4] as Button).pressed.emit()
	settings.call(&"set_subvalue", "gameplay", "crosshair", "opacity", 0.6)
	preview.call(&"set_backdrop", "dark")
	preview.call(&"set_zoom", 1.0)
	tab.call(&"refresh")
	await _shot(abs_dir.path_join("gameplay_tab_chevron_dark.png"))
	var scroll: ScrollContainer = tab.get_child(0) as ScrollContainer
	if scroll != null:
		scroll.scroll_vertical = 100000
	await _shot(abs_dir.path_join("gameplay_tab_chevron_scrolled.png"))

	menu.call(&"close")
	await _frames(2)
	settings.call(&"save_now")
	settings.call(&"load_settings", orig)
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_CFG))
	quit(0)
