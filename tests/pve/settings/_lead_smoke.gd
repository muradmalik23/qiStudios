extends SceneTree
## Lead's quick smoke: open menu, visit tabs, close. (Kept as a dev check.)

func _initialize() -> void:
	call_deferred(&"_run")


func _run() -> void:
	await process_frame
	var s: Node = root.get_node_or_null(^"Settings")
	if s == null:
		print("FAIL: no Settings autoload")
		quit(1)
		return
	var m: Control = s.call(&"open_menu", null)
	await process_frame
	await process_frame
	if m == null:
		print("FAIL: open_menu returned null")
		quit(1)
		return
	for id: Variant in m.call(&"get_tab_ids"):
		m.call(&"open_tab", id)
		await process_frame
		print("INFO: tab ", id, " -> ", m.call(&"get_tab_node", id).get_script())
	print("PASS: paused=", paused)
	s.call(&"close_menu")
	await process_frame
	await process_frame
	print("PASS: menu open after close = ", s.call(&"is_menu_open"))
	quit(0)
