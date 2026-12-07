extends SceneTree
## Night-only lights (CityHorizonRim) are hidden by day and faded in at night by WeatherTimeController;
## the bound MoonLight (also the in-game sun) stays visible + shadowed by day.

var _fails: int = 0


func _check(ok: bool, msg: String) -> void:
	print(("PASS: " if ok else "FAIL: ") + msg)
	if not ok:
		_fails += 1


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var env_node := WorldEnvironment.new()
	env_node.environment = Environment.new()
	world.add_child(env_node)
	var moon := DirectionalLight3D.new()
	moon.name = "MoonLight"
	moon.shadow_enabled = true
	world.add_child(moon)
	var rim := DirectionalLight3D.new()
	rim.name = "CityHorizonRim"
	rim.light_energy = 0.24
	world.add_child(rim)
	var wtc: Node3D = (load("res://world/WeatherTimeController.gd") as GDScript).new() as Node3D
	world.add_child(wtc)
	await process_frame
	wtc.call(&"bind_environment", env_node)
	wtc.call(&"bind_directional_light", moon)
	for h: float in [13.0, 22.0, 9.0, 1.0]:
		wtc.call(&"set_time_of_day", h)
		wtc.call(&"_apply_environment_atmosphere")
		await process_frame
		var night: bool = h >= 20.0 or h < 5.0
		_check(moon.visible and moon.shadow_enabled, "%.0fh MoonLight/sun visible + shadowed (energy %.2f)" % [h, moon.light_energy])
		if night:
			_check(rim.visible and absf(rim.light_energy - 0.24) < 0.03, "%.0fh CityHorizonRim on (energy %.3f)" % [h, rim.light_energy])
		else:
			_check(not rim.visible, "%.0fh CityHorizonRim hidden by day" % h)
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)
