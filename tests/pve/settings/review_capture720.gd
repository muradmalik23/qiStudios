extends SceneTree
## Vulkan screenshot sweep of the whole Settings menu (NOT a headless test).
## Run via build/logs/settings/capture_all.ps1 (takes .tools\capture.lock), once per resolution:
##   godot --audio-driver Dummy --path . -s res://tests/pve/settings/capture_all_tabs.gd -- --res=1080 [--backdrop=frontend]
## --res=1080 -> windowed 1920x1080; --res=1440 -> borderless fullscreen (2560x1440 monitor).
## Uses a temp config so the player's settings are never touched.
## Output: build/logs/settings/tab_<id>_<res>.png (+ _bottom scrolled variants) and state shots.

const TEST_CFG: String = "user://test_settings_review_capture720.cfg"

var _out: String = ""
var _res_tag: String = "1080"
var _shots: Array = []


func _init() -> void:
	call_deferred(&"_run")


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _shot(name: String) -> void:
	await _frames(8)
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path: String = _out.path_join("%s_%s.png" % [name, _res_tag])
	img.save_png(path)
	_shots.append(path)
	var focus: Control = root.gui_get_focus_owner()
	print("CAPTURED: ", path, " ", img.get_size(), " focus=", (focus.get_path() if focus != null else NodePath("<none>")))


func _build_backdrop() -> Node:
	var want_frontend: bool = OS.get_cmdline_user_args().has("--backdrop=frontend")
	if want_frontend and ResourceLoader.exists("res://ui/frontend/FrontEnd.tscn"):
		var ps: PackedScene = load("res://ui/frontend/FrontEnd.tscn") as PackedScene
		if ps != null:
			var fe: Node = ps.instantiate()
			if fe != null:
				root.add_child(fe)
				print("BACKDROP: FrontEnd.tscn")
				return fe
		print("BACKDROP: FrontEnd failed to load, using procedural 3D")
	# Procedural "campus" 3D scene: sky, sun, ground, brick/limestone blocks.
	var w := Node3D.new()
	w.name = "CaptureBackdrop3D"
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.32, 0.52, 0.85)
	sm.sky_horizon_color = Color(0.75, 0.82, 0.9)
	sky.sky_material = sm
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	w.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.25, 0.42, 0.2)
	ground.material_override = gmat
	w.add_child(ground)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1869
	for i: int in 26:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(rng.randf_range(6, 16), rng.randf_range(5, 22), rng.randf_range(6, 16))
		b.mesh = bm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.55, 0.25, 0.18) if i % 3 != 0 else Color(0.82, 0.78, 0.66)
		b.material_override = m
		b.position = Vector3(rng.randf_range(-90, 90), bm.size.y * 0.5, rng.randf_range(-140, -20))
		w.add_child(b)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 6, 18)
	cam.rotation_degrees = Vector3(-6, 0, 0)
	cam.fov = 75
	w.add_child(cam)
	root.add_child(w)
	cam.make_current()
	print("BACKDROP: procedural 3D")
	return w


func _scroll_bottom(n: Node) -> bool:
	var any: bool = false
	for c: Node in n.find_children("*", "ScrollContainer", true, false):
		var sc: ScrollContainer = c as ScrollContainer
		if sc.is_visible_in_tree():
			sc.scroll_vertical = 1000000
			any = true
	return any


func _run() -> void:
	_out = "build/logs/settings"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
		elif a.begins_with("--res="):
			_res_tag = a.trim_prefix("--res=")
	_out = ProjectSettings.globalize_path("res://").path_join(_out)
	DirAccess.make_dir_recursive_absolute(_out)

	var settings: Node = root.get_node(^"Settings")
	var orig: String = settings.get(&"config_path")
	settings.call(&"load_settings", TEST_CFG)
	if _res_tag == "1440":
		settings.call(&"set_value", "video", "window_mode", "borderless", false)
	else:
		settings.call(&"set_value", "video", "window_mode", "windowed", false)
		settings.call(&"set_value", "video", "resolution", "1280x720", false)
	await _frames(20)
	print("WINDOW: ", root.size, " screen=", DisplayServer.screen_get_size())

	var backdrop: Node = _build_backdrop()
	await _frames(20)

	var menu: Control = settings.call(&"open_menu", null)
	await _frames(6)
	var ids: Array = menu.call(&"get_tab_ids")
	for id: Variant in ids:
		menu.call(&"open_tab", StringName(id))
		await _frames(4)
		menu.call(&"focus_first")
		print("TAB ", id, " current=", menu.call(&"get_current_tab"))
		await _shot("tab_%s" % String(id))
		var tab: Control = menu.call(&"get_tab_node", StringName(id))
		if tab != null and _scroll_bottom(tab):
			await _shot("tab_%s_bottom" % String(id))
			for c: Node in tab.find_children("*", "ScrollContainer", true, false):
				(c as ScrollContainer).scroll_vertical = 0

	# Controls: capturing a key.
	menu.call(&"open_tab", &"controls")
	await _frames(4)
	var ctl: Control = menu.call(&"get_tab_node", &"controls")
	if ctl != null and ctl.has_method(&"start_capture"):
		var order: Array = ctl.call(&"get_bind_order")
		if not order.is_empty():
			# Mimic a real click: focus + scroll the slot into view first.
			var slot_btn: Button = ctl.call(&"get_slot_button", StringName(order[0]), 0) as Button
			if slot_btn != null:
				slot_btn.grab_focus()
				await _frames(2)
				for c: Node in ctl.find_children("*", "ScrollContainer", true, false):
					(c as ScrollContainer).ensure_control_visible(slot_btn)
				await _frames(2)
			ctl.call(&"start_capture", StringName(order[0]), 0, 0)
			await _shot("state_controls_capturing")
			ctl.call(&"cancel_capture")
			# Let the transient status line ("Rebind cancelled") time out before the next shot.
			await create_timer(3.0).timeout
	else:
		print("SKIP: controls capture state (no start_capture)")

	# Accessibility: deutan palette (post filter affects menu too).
	menu.call(&"open_tab", &"accessibility")
	settings.call(&"set_value", "accessibility", "colorblind", "deutan", false)
	var acc: Control = menu.call(&"get_tab_node", &"accessibility")
	if acc != null and acc.has_method(&"refresh"):
		acc.call(&"refresh")
	menu.call(&"focus_first")
	await _shot("state_accessibility_deutan")
	settings.call(&"set_value", "accessibility", "colorblind", "none", false)
	if acc != null and acc.has_method(&"refresh"):
		acc.call(&"refresh")

	# Video: Keep/Revert countdown, triggered by a VSync change (window mode untouched).
	menu.call(&"open_tab", &"video")
	await _frames(4)
	var vid: Control = menu.call(&"get_tab_node", &"video")
	if vid != null and vid.has_method(&"apply_display"):
		var cur_vs: String = String(settings.call(&"get_value", "video", "vsync"))
		vid.call(&"stage_value", "vsync", "on" if cur_vs != "on" else "off")
		if bool(vid.call(&"apply_display")):
			await _frames(30)
			await _shot("state_video_confirm")
			vid.call(&"revert_display")
			await create_timer(3.0).timeout
		else:
			print("SKIP: video confirm (apply_display returned false)")
	else:
		print("SKIP: video confirm (no apply_display)")

	# Reset confirm dialog (on the Gameplay tab).
	menu.call(&"open_tab", &"gameplay")
	await _frames(4)
	var rb: Button = menu.get(&"_reset_btn") as Button
	if rb != null:
		rb.pressed.emit()
		await _shot("state_reset_confirm")
		if bool(menu.call(&"is_confirm_open")):
			menu.call(&"_close_confirm")
	else:
		print("SKIP: reset confirm (no reset button)")

	menu.call(&"close")
	await _frames(3)
	if backdrop != null:
		backdrop.queue_free()
	settings.call(&"load_settings", orig)
	var abs_cfg: String = ProjectSettings.globalize_path(TEST_CFG)
	if FileAccess.file_exists(TEST_CFG):
		DirAccess.remove_absolute(abs_cfg)
	if FileAccess.file_exists(TEST_CFG + ".bak"):
		DirAccess.remove_absolute(abs_cfg + ".bak")
	print("DONE: %d shots" % _shots.size())
	quit(0)
