extends SceneTree
## Exit-crash probe: loads the real match world offline, waits, then quits either directly
## (mode=direct) or after freeing the world and waiting frames (mode=free).
## Usage: godot --headless --audio-driver Dummy --path . -s res://tests/pve/net/probe_exit_crash.gd -- --mode=free --wait=30

var _mode: String = "direct"
var _wait: float = 30.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="):
			_mode = a.trim_prefix("--mode=")
		elif a.begins_with("--wait="):
			_wait = a.trim_prefix("--wait=").to_float()
	_run.call_deferred()


func _run() -> void:
	var net: Node = root.get_node_or_null("Net")
	if net != null and net.has_method("start_offline"):
		net.call("start_offline", "Probe")
		net.set("in_match", true)
	if _mode.begins_with("threaded"):
		var path: String = "res://world/PurdueOneToOneWorld.tscn"
		ResourceLoader.load_threaded_request(path, "PackedScene", false)
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await process_frame
		var ps: PackedScene = ResourceLoader.load_threaded_get(path) as PackedScene
		if _mode == "threaded_ref":
			set_meta("held_scene", ps)
		change_scene_to_packed(ps)
		ps = null
	else:
		change_scene_to_file("res://world/PurdueOneToOneWorld.tscn")
	await create_timer(_wait).timeout
	print("PROBE quitting mode=", _mode)
	if _mode == "free":
		var s: Node = current_scene
		if s != null:
			unload_current_scene()
		for i in 30:
			await process_frame
		print("PROBE world freed; quitting")
	elif _mode == "freewait":
		var s2: Node = current_scene
		if s2 != null:
			unload_current_scene()
		await create_timer(8.0).timeout
		print("PROBE world freed+8s; quitting")
	quit(0)
