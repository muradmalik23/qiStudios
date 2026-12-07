extends SceneTree
## BUS: gameplay/mounts/audio_mount.gd: starts AmbientBeds (parked under /root/AudioDirector), wires the
## world clock, stops beds when the world exits, and the music-state rules (explore unless Match says otherwise).
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_bus_mount.gd

const MountScript := preload("res://gameplay/mounts/audio_mount.gd")


class FakeClock:
	extends Node
	var hour: float = 15.25
	func get_time_of_day() -> float:
		return hour


class StubDirector:
	extends Node
	var states: Array = []
	var music_state: StringName = &"off"
	func set_music_state(s: StringName, _force: bool = false) -> void:
		states.append(s)
	func get_debug_snapshot() -> Dictionary:
		return {"music": {"state": music_state}}


var _fails: int = 0
var _passes: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for i in 2:
		await process_frame
	var director := root.get_node_or_null(^"AudioDirector")
	_check(director != null, "/root/AudioDirector autoload present")

	# World with a WeatherTimeController-like clock two levels down.
	var world := Node3D.new()
	world.name = "FakeWorld"
	var env := Node3D.new()
	env.name = "Environment"
	var clock := FakeClock.new()
	clock.name = "WeatherTimeController"
	env.add_child(clock)
	world.add_child(env)
	root.add_child(world)
	await process_frame

	MountScript.mount(world)
	var parent: Node = director if director != null else world
	var beds := parent.get_node_or_null(^"AmbientBeds")
	_check(beds != null, "AmbientBeds created under %s" % parent.name)
	if beds != null:
		_check(beds.call(&"is_running"), "beds started by mount")
		var info: Dictionary = beds.call(&"get_debug_info")
		_check(absf(float(info.hour) - 15.25) < 0.001, "beds use the world's clock (hour %.2f)" % float(info.hour))
		_check(info.zone == &"campus", "zone campus")
	# Mounting twice (re-entry) must reuse the instance.
	MountScript.mount(world)
	var count := 0
	for c in parent.get_children():
		if String(c.name).begins_with("AmbientBeds"):
			count += 1
	_check(count == 1, "re-mount reuses the single AmbientBeds instance")

	# Wait for the background bake to finish so the streams attach.
	var t0 := Time.get_ticks_msec()
	while beds != null and not beds.call(&"is_baked") and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	_check(beds != null and beds.call(&"is_baked"), "ambient streams baked in background")

	# World leaves -> beds stop (they live on under the director for the next match).
	world.queue_free()
	await process_frame
	await process_frame
	# AudioServer releases stopped playbacks on its mix thread after a short fade-out.
	await create_timer(0.5).timeout
	if beds != null and director != null:
		_check(is_instance_valid(beds) and not beds.call(&"is_running"), "world exit stops the beds (instance kept for next match)")
		# The world's clock is now freed; ticking must not touch the dead object.
		beds.call(&"start")
		beds.call(&"tick", Time.get_ticks_msec() + 3_600_000)
		beds.call(&"update_gains", 0.1)
		var info = beds.call(&"get_debug_info")
		_check(info is Dictionary and beds.call(&"is_running"), "freed clock tolerated by tick/update_gains")
		beds.call(&"stop")

	# Music rules (static helper with a stub director so we can observe the calls).
	var stub := StubDirector.new()
	root.add_child(stub)
	var match_node := root.get_node_or_null(^"Match")
	var prev_state: Variant = match_node.get("state") if match_node != null and "state" in match_node else null
	var set_state := func(s: StringName) -> void:
		if match_node != null and "state" in match_node:
			match_node.set("state", s)
	for pair in [[&"lobby", true], [&"sector", true], [&"extract", true], [&"intro", false], [&"boss", false], [&"results", false], [&"failed", false]]:
		stub.states.clear()
		set_state.call(pair[0])
		MountScript._apply_music(self, stub)
		var called: bool = stub.states == [&"explore"]
		if match_node == null:
			_check(called, "no Match autoload -> explore")
			break
		_check(called == pair[1], "Match %s -> %s" % [pair[0], "explore" if pair[1] else "hands off"])
	stub.states.clear()
	set_state.call(&"sector")
	stub.music_state = &"combat"
	MountScript._apply_music(self, stub)
	_check(stub.states.is_empty(), "does not downgrade combat music to explore")
	if prev_state != null:
		set_state.call(prev_state)
	stub.queue_free()
	# Teardown: freeing the beds must release players/streams (checked via ObjectDB leak warning).
	if beds != null and is_instance_valid(beds):
		beds.queue_free()

	await process_frame
	await process_frame
	# AudioServer releases stopped playbacks on its mix thread after a short fade-out.
	await create_timer(0.5).timeout
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
