extends SceneTree
## Headless smoke test for EnemyFX builders + EnemyProjectiles death/telegraph FX (VFX artist).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_fx.gd
## Then grep the log for "SCRIPT ERROR" (must be none from EnemyFX/EnemyProjectiles).

const EnemyFX = preload("res://entities/enemies/EnemyFX.gd")
const EnemyProjectilesScript = preload("res://entities/enemies/EnemyProjectiles.gd")

var _fails: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	# Floor so physics scrap has something to land on.
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100, 1, 100)
	cs.shape = box
	cs.position.y = -0.5
	floor_body.add_child(cs)
	world.add_child(floor_body)

	# ---- every static builder, old and new
	var built: Array = []
	built.append(["neon_material", EnemyFX.neon_material(Color.RED, 3.0, true)])
	built.append(["hull_material", EnemyFX.hull_material(Color.GRAY, 0.5, 0.5, Color.CYAN, 1.0)])
	for kind: StringName in [&"bolt", &"shell", &"rocket", &"slag", &"water"]:
		built.append(["make_projectile " + kind, EnemyFX.make_projectile(kind, Color.ORANGE, 1.0)])
	built.append(["make_circle_telegraph", EnemyFX.make_circle_telegraph(3.0, Color(1, 0.1, 0.1))])
	built.append(["make_beam", EnemyFX.make_beam(Color.RED, 0.05)])
	built.append(["make_explosion small", EnemyFX.make_explosion(0.4, Color.ORANGE)])
	built.append(["make_explosion big", EnemyFX.make_explosion(2.0, Color.ORANGE)])
	built.append(["make_scrap_piece", EnemyFX.make_scrap_piece(1.0, Color.ORANGE)])
	built.append(["make_shield_bubble", EnemyFX.make_shield_bubble(2.0, Color.CYAN)])
	built.append(["make_holo_wall", EnemyFX.make_holo_wall(6.0, 3.0, Color.CYAN)])
	built.append(["make_neon_sign", EnemyFX.make_neon_sign("BOLT BUCKET", Color(1, 0.2, 0.7), 0.4, true)])
	built.append(["make_holo_panel", EnemyFX.make_holo_panel(Vector2(2.0, 1.0), Color.CYAN)])
	built.append(["make_cable", EnemyFX.make_cable(Vector3(0, 3, 0), Vector3(5, 2.5, 1), Color.CYAN)])
	built.append(["make_cable degenerate", EnemyFX.make_cable(Vector3.ONE, Vector3.ONE, Color.CYAN)])
	built.append(["make_warning_stripes_material", EnemyFX.make_warning_stripes_material()])
	built.append(["make_wind_cone", EnemyFX.make_wind_cone(6.0, 20.0)])
	built.append(["make_spotlight_cone", EnemyFX.make_spotlight_cone(12.0, 18.0, Color(1, 0.95, 0.8))])
	built.append(["make_shield_hex_material", EnemyFX.make_shield_hex_material(Color.CYAN)])
	built.append(["make_laser_telegraph", EnemyFX.make_laser_telegraph(Color.RED, 0.05)])
	built.append(["make_death_explosion", EnemyFX.make_death_explosion(1.0, Color.ORANGE, false)])
	built.append(["make_death_explosion boss", EnemyFX.make_death_explosion(2.6, Color.ORANGE, true)])
	built.append(["make_fireball", EnemyFX.make_fireball(1.0)])
	built.append(["make_spark_burst", EnemyFX.make_spark_burst(20)])
	built.append(["make_smoke_puff", EnemyFX.make_smoke_puff(6)])
	built.append(["make_shock_ring", EnemyFX.make_shock_ring()])
	built.append(["make_scorch_decal", EnemyFX.make_scorch_decal(1.5)])
	built.append(["make_hot_scrap_body", EnemyFX.make_hot_scrap_body(1.0, Color.ORANGE)])
	built.append(["heat_material 0", EnemyFX.heat_material(Color.ORANGE, 0)])
	built.append(["heat_material last", EnemyFX.heat_material(Color.ORANGE, EnemyFX.HEAT_LEVELS - 1)])
	built.append(["particle_texture puff", EnemyFX.particle_texture(&"puff")])
	built.append(["particle_texture dot", EnemyFX.particle_texture(&"dot")])
	for b: Array in built:
		_check(b[1] != null, "built " + String(b[0]))
		if b[1] is Node:
			world.add_child(b[1])
	var bubble: MeshInstance3D = EnemyFX.make_shield_bubble(1.5, Color.CYAN)
	bubble.material_override = EnemyFX.make_shield_hex_material(Color.CYAN)
	world.add_child(bubble)
	var sign: Label3D = EnemyFX.make_neon_sign("OVERCLOCKED", Color.CYAN)
	_check(sign.text == "OVERCLOCKED" and is_equal_approx(sign.pixel_size * 64.0, 0.5), "neon sign text/size")
	var spot: Node3D = EnemyFX.make_spotlight_cone(10.0, 20.0)
	_check(spot.get_node_or_null(^"SpotLight") is SpotLight3D, "spotlight cone has SpotLight3D")
	spot.free()
	var tel: Node3D = EnemyFX.make_circle_telegraph(2.0, Color.RED)
	world.add_child(tel)
	EnemyFX.set_telegraph_progress(tel, 0.5)
	EnemyFX.set_telegraph_progress(null, 0.5)
	_check(tel.get_node_or_null(^"Decal") != null and tel.get_node_or_null(^"Fill") != null, "telegraph has Decal + legacy Fill")
	var de: Node3D = EnemyFX.make_death_explosion(1.0)
	world.add_child(de)
	var alive_mid: bool = EnemyFX.step_death_explosion(de, 0.2)
	var alive_end: bool = EnemyFX.step_death_explosion(de, 10.0)
	_check(alive_mid and not alive_end, "step_death_explosion lifetime")
	EnemyFX.step_laser_telegraph(EnemyFX.make_laser_telegraph(Color.RED), 0.9, 0.3)
	await _frames(5)

	# ---- EnemyProjectiles FX paths
	var fx: Node = EnemyProjectilesScript.new()
	fx.name = "EnemyProjectiles"
	world.add_child(fx)
	await _frames(2)
	fx.call(&"telegraph_circle", Vector3(3, 0, 0), 2.5, 0.5)
	fx.call(&"telegraph_line", Vector3(0, 1, 0), Vector3(0, 1, -10), 0.6)
	fx.call(&"explosion", Vector3(0, 1, 3), 2.0)
	fx.call(&"play_generic_fx", &"muzzle", Vector3.ZERO, Vector3.ZERO, 0.0, &"")
	fx.call(&"play_generic_fx", &"scrap", Vector3(0, 1, 0), Vector3.ZERO, 0.5, &"")
	fx.call(&"spawn_scrap_burst", Vector3(0, 0.6, 0), 1.0, Color(1.0, 0.45, 0.1))
	await _frames(3)
	var c1: int = int(fx.call(&"active_scrap_count"))
	_check(c1 >= 3, "scrap bodies spawned (%d)" % c1)
	var found_boom: bool = false
	for n: Node in world.get_children():
		if String(n.name).begins_with("DeathExplosion"):
			found_boom = true
	_check(found_boom, "death explosion node spawned")
	# Boss multi-stage
	fx.call(&"spawn_scrap_burst", Vector3(5, 1.0, 5), 2.6, Color(1.0, 0.3, 0.1))
	for i in 12:
		fx.call(&"spawn_scrap_burst", Vector3(randf_range(-8, 8), 0.6, randf_range(-8, 8)), 1.0, Color(1.0, 0.45, 0.1))
	await _frames(90)
	var c2: int = int(fx.call(&"active_scrap_count"))
	_check(c2 <= EnemyProjectilesScript.MAX_SCRAP, "scrap global cap respected (%d <= %d)" % [c2, EnemyProjectilesScript.MAX_SCRAP])
	_check(c2 >= 20, "boss final stage + bursts produced scrap (%d)" % c2)
	# Garbage input must not crash
	fx.call(&"spawn_scrap_burst", Vector3(NAN, 0, 0), NAN, Color.RED)
	# Lifetime: scrap despawns after ~6 s (run ~7.5 s of frames at fixed delta)
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 7500:
		await process_frame
	var c3: int = int(fx.call(&"active_scrap_count"))
	_check(c3 == 0, "scrap despawned after lifetime (%d left)" % c3)

	print("TEST_FX RESULT: ", "OK" if _fails == 0 else "FAILED (%d)" % _fails)
	world.queue_free()
	await _frames(2)
	EnemyFX.clear_caches()
	quit(0 if _fails == 0 else 1)
