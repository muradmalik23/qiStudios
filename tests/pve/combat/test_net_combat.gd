extends SceneTree
## Combat & Life 2-instance network test, wrapper so tests/pve/combat/run_all.ps1 picks it up.
## The real work happens in two separate Godot processes (host + client) launched by
## tests/pve/combat/run_net.ps1 through the Net harness (tools/run_lan_test.ps1) on the match scene
## res://tests/pve/combat/NetCombatTestWorld.tscn; the scenario is in net_combat_driver.gd.
## This wrapper runs that script (blocking, ~60-90 s), echoes its PASS:/FAIL:/INFO: lines and exits 0/1.
## NOTE: run_all.ps1's default -TimeoutSec 45 is too short; use -TimeoutSec 200 (or run run_net.ps1 directly).
## Windows only (needs powershell).


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var script_path: String = ProjectSettings.globalize_path("res://tests/pve/combat/run_net.ps1")
	var out: Array = []
	var code: int = OS.execute("powershell", ["-NoProfile", "-ExecutionPolicy", "Bypass", "-File", script_path], out, true)
	var passes: int = 0
	var fails: int = 0
	for chunk: Variant in out:
		for line: String in str(chunk).split("\n"):
			var l: String = line.strip_edges()
			if l.begins_with("PASS: ["):
				passes += 1
				print(l)
			elif l.begins_with("FAIL: "):
				fails += 1
				print(l)
			elif l.begins_with("INFO: ") or l.begins_with("RESULT: "):
				print(l)
	if code != 0 and fails == 0:
		fails += 1
		print("FAIL: run_net.ps1 exited %d (see build/logs/combat/net_harness_output.txt)" % code)
	print("RESULT: %d passed, %d failed (run_net exit %d)" % [passes, fails, code])
	quit(0 if fails == 0 and passes > 0 else 1)
