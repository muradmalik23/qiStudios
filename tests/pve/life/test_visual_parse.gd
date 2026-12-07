extends SceneTree
## Parse-check helper: Godot --headless -s res://tests/pve/life/test_visual_parse.gd -- res://path/a.gd [...]


func _initialize() -> void:
	var bad := 0
	for a in OS.get_cmdline_user_args():
		var s: Script = load(a)
		var ok := s != null and s.can_instantiate()
		print("PARSE %s %s" % ["OK" if ok else "FAIL", a])
		if not ok:
			bad += 1
	quit(1 if bad > 0 else 0)
