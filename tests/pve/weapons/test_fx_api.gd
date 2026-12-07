extends SceneTree
## Headless API test for WeaponFX (owner: weapons worker G).
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_fx_api.gd
## Calls every WeaponFX function with valid, null and degenerate inputs, runs frames, and asserts that
## every effect frees itself (no leaks), caps hold, layers are right and materials are shared.

const FX := preload("res://entities/weapons/fx/WeaponFX.gd")
const FxNode := preload("res://entities/weapons/fx/FxNode.gd")

var _fails: int = 0
var _passes: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	create_timer(60.0).timeout.connect(func() -> void:
		print("FAIL: watchdog timeout (60 s)")
		quit(1))
	_run()


func _frames(n: int) -> void:
	for i: int in range(n):
		await process_frame


func _all_visual_layers(n: Node, out: Array) -> void:
	if n is VisualInstance3D:
		out.append((n as VisualInstance3D).layers)
	for c: Node in n.get_children():
		_all_visual_layers(c, out)


func _call_everything(p: Node, target: Node3D, vm_parent: Node3D) -> Array:
	var c := Color(1.0, 0.76, 0.18)
	var o := Vector3(0, 1, 0)
	var t := Vector3(0, 1, -20)
	var out: Array = []
	out.append(["tracer", FX.tracer(p, o, t, c)])
	out.append(["beam_arc", FX.beam_arc(p, o, t * 0.4, Color(0.64, 0.38, 1.0))])
	for k: StringName in [&"spark", &"plasma", &"cryo", &"emp", &"thermite", &"rail", &"dust", &"unknown_kind"]:
		out.append(["impact_" + String(k), FX.impact(p, t, Vector3.BACK, c, k, 1.0)])
	out.append(["ring", FX.ring(p, o, 6.0, c)])
	out.append(["burst", FX.burst(p, o, c)])
	out.append(["muzzle_world", FX.muzzle_world(p, o, Vector3.FORWARD, c)])
	out.append(["cone_ripple", FX.cone_ripple(p, o, Vector3.FORWARD, 18.0, 40.0, c)])
	out.append(["flame_jet", FX.flame_jet(p, o, Vector3.FORWARD, 8.0, Color(1, 0.4, 0.1))])
	out.append(["smoke_puff", FX.smoke_puff(p, o, Color(0.3, 0.3, 0.3), 1.0, 1.5)])
	out.append(["text_pop", FX.text_pop(p, o, "A+", Color(0.9, 0.1, 0.1))])
	out.append(["text_pop_math", FX.text_pop(p, o, "∫∂Σ", Color.WHITE)])
	out.append(["confetti", FX.confetti(p, o)])
	out.append(["confetti_cols", FX.confetti(p, o, [Color.RED, "#00ff00", 5], 20)])
	out.append(["reveal_marker", FX.reveal_marker(p, target, 4.0, Color(1, 0.3, 0.2))])
	out.append(["light_flash", FX.light_flash(p, o, c)])
	out.append(["decal_nail", FX.decal_stick(p, t, Vector3.BACK, &"nail")])
	out.append(["decal_ink", FX.decal_stick(p, t, Vector3.BACK, &"ink")])
	out.append(["decal_sticky", FX.decal_stick(p, t, Vector3.BACK, &"sticky")])
	out.append(["decal_scorch", FX.decal_stick(p, t, Vector3.UP, &"scorch")])
	out.append(["ion_trail", FX.ion_trail(p, o, t, Color(0.85, 0.95, 1.0))])
	out.append(["formula_flurry", FX.formula_flurry(p, o, 3.0)])
	out.append(["viewmodel_muzzle_flash", FX.viewmodel_muzzle_flash(vm_parent, c, 1.0)])
	out.append(["screen_tint", FX.screen_tint(p, Color(0.6, 0.4, 1.0, 0.1), 0.3)])
	return out


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	await _frames(2)
	var holder: Node = FX.world_parent(world)
	_check(holder != null and holder.is_inside_tree(), "world_parent creates an in-tree holder")
	_check(FX.world_parent(world) == holder, "world_parent is stable (same holder)")
	_check(FX.world_parent(null) == null, "world_parent(null) == null")

	# 1. Null / detached parents -> null, no crash.
	var detached := Node3D.new()
	var nulls: Array = _call_everything(null, null, null)
	var all_null: bool = true
	for e: Array in nulls:
		if e[1] != null:
			all_null = false
			print("  non-null with null parent: ", e[0])
	_check(all_null, "every function returns null for a null parent (%d calls)" % nulls.size())
	var det: Array = _call_everything(detached, detached, detached)
	var det_null: bool = true
	for e2: Array in det:
		if e2[1] != null:
			det_null = false
			print("  non-null with detached parent: ", e2[0])
	_check(det_null, "every function returns null for a parent outside the tree")
	detached.free()

	# 2. Degenerate inputs.
	var c := Color.WHITE
	_check(FX.tracer(holder, Vector3.ONE, Vector3.ONE, c) == null, "tracer with from==to returns null")
	_check(FX.beam_arc(holder, Vector3.ONE, Vector3.ONE, c) == null, "beam_arc with from==to returns null")
	_check(FX.tracer(holder, Vector3(NAN, 0, 0), Vector3.ONE, c) == null, "tracer with NaN returns null")
	_check(FX.impact(holder, Vector3.ZERO, Vector3.ZERO, c) != null, "impact with zero normal still works")
	_check(FX.ring(holder, Vector3.ZERO, 0.0, c) == null, "ring radius 0 returns null")
	_check(FX.burst(holder, Vector3.ZERO, c, 0) == null, "burst count 0 returns null")
	_check(FX.text_pop(holder, Vector3.ZERO, "", c) == null, "text_pop empty text returns null")
	_check(FX.cone_ripple(holder, Vector3.ZERO, Vector3.ZERO, 10.0, 40.0, c) != null, "cone_ripple zero dir falls back")
	_check(FX.muzzle_world(holder, Vector3.ZERO, Vector3.ZERO, c) != null, "muzzle_world zero dir falls back")

	# 3. Every function, valid inputs.
	var target := Node3D.new()
	target.name = "Target"
	world.add_child(target)
	target.global_position = Vector3(3, 0, -5)
	var muzzle := Marker3D.new()
	world.add_child(muzzle)
	var made: Array = _call_everything(holder, target, muzzle)
	var all_made: bool = true
	for e3: Array in made:
		if e3[1] == null or not is_instance_valid(e3[1]):
			all_made = false
			print("  returned null with valid input: ", e3[0])
	_check(all_made, "every function returns a node with valid input (%d calls)" % made.size())

	# Layers.
	var world_ok: bool = true
	for e4: Array in made:
		if e4[0] == "viewmodel_muzzle_flash" or e4[0] == "screen_tint" or e4[1] == null or not is_instance_valid(e4[1]):
			continue
		var layers: Array = []
		_all_visual_layers(e4[1], layers)
		for l: int in layers:
			if l != 1:
				world_ok = false
				print("  ", e4[0], " has layer mask ", l)
	_check(world_ok, "world FX render on layer 1 only")
	var vm_layers: Array = []
	var vmf: Variant = null
	for e5: Array in made:
		if e5[0] == "viewmodel_muzzle_flash" and is_instance_valid(e5[1]):
			vmf = e5[1]
	if vmf != null and is_instance_valid(vmf):
		_all_visual_layers(vmf, vm_layers)
		_check(vmf.get_parent() == muzzle, "viewmodel flash is parented to the muzzle marker")
	_check(not vm_layers.is_empty() and vm_layers.all(func(x: int) -> bool: return x == (1 << 19)), "viewmodel flash visuals are on layer 20 only")
	await _frames(3)

	# Shared materials.
	var t1: Node = FX.tracer(holder, Vector3.ZERO, Vector3(0, 0, -10), c)
	var t2: Node = FX.tracer(holder, Vector3.ZERO, Vector3(0, 0, -12), Color.RED)
	var m1: Material = (t1.get_child(0) as MeshInstance3D).material_override
	var m2: Material = (t2.get_child(0) as MeshInstance3D).material_override
	_check(m1 != null and m1 == m2, "tracers share one cached material (colour via instance uniforms)")

	# Reveal marker follows + refreshes.
	var marker: Variant = null
	for e6: Array in made:
		if e6[0] == "reveal_marker" and is_instance_valid(e6[1]):
			marker = e6[1]
	target.global_position = Vector3(10, 0, -2)
	await _frames(2)
	_check(marker != null and is_instance_valid(marker) and marker.global_position.distance_to(target.global_position + Vector3(0, 2.3, 0)) < 0.01, "reveal_marker follows its target")
	var again: Variant = FX.reveal_marker(holder, target, 4.0, Color.RED)
	_check(again == marker, "re-revealing refreshes the same marker (no stacking)")
	var tint2: Node = FX.screen_tint(holder, Color(0.6, 0.4, 1.0, 0.1), 0.3)
	var tint1: Variant = null
	for e7: Array in made:
		if e7[0] == "screen_tint" and is_instance_valid(e7[1]):
			tint1 = e7[1]
	_check(tint1 != null and tint2 == tint1, "screen_tint refreshes a single overlay")
	var target2 := Node3D.new()
	world.add_child(target2)
	var m_dead: Variant = FX.reveal_marker(holder, target2, 30.0, Color.RED)
	target2.queue_free()
	await _frames(3)
	_check(not is_instance_valid(m_dead), "reveal marker frees itself when its target is freed")

	# Squirrel's Foot cosmetic.
	var sq_owner := Node3D.new()
	world.add_child(sq_owner)
	sq_owner.global_position = Vector3(3, 0, 3)
	FX.sync_mod_effects(sq_owner, {"squirrel_followers": 1})
	var sq: Variant = FX.squirrel_followers(sq_owner, 2)
	var sq_ok: bool = sq != null and is_instance_valid(sq) and (sq as Node).get_child_count() == 2
	_check(sq_ok, "sync_mod_effects spawns 2 squirrels; second call returns the same group (idempotent)")
	sq_owner.global_position = Vector3(6, 0, 3)
	await create_timer(1.2).timeout
	var near_ok: bool = sq != null and is_instance_valid(sq)
	if near_ok:
		for ch: Node in (sq as Node).get_children():
			if (ch as Node3D).global_position.distance_to(sq_owner.global_position) > 2.0:
				near_ok = false
	_check(near_ok, "squirrels follow the owner's feet (all within 2 m after moving)")
	FX.sync_mod_effects(sq_owner, {})
	await _frames(2)
	_check(not is_instance_valid(sq), "sync_mod_effects without the effect frees the squirrels (unequip)")
	var sq2: Variant = FX.squirrel_followers(sq_owner, 1)
	var sq2_id: int = (sq2 as Object).get_instance_id() if sq2 != null else 0
	sq2 = null
	sq_owner.queue_free()
	await _frames(3)
	_check(sq2_id != 0 and not is_instance_id_valid(sq2_id), "squirrels free themselves when the owner is freed")

	# Presets.
	var ids: Array = [&"zucrow_carbine", &"coil_nailer_2k1", &"cryo_scatter_12", &"tesla_arc_rifle", &"slide_rule_sidearm",
		&"grade_curve_revolver", &"train_whistle_cannon", &"lorentz_railgun", &"tailgate_grill", &"drum_mortar",
		&"boilermaker_sledge", &"unfinished_p_boomerang", &"pete_bot_drone", &"textbook_grenade", &"bluelight_emp", &"detour_wall", &"nope", &""]
	var presets_ok: bool = true
	for id: StringName in ids:
		var mp: Dictionary = FX.muzzle_preset(id)
		var ip: Dictionary = FX.impact_preset(id)
		if not (mp.get("color") is Color and ip.get("color") is Color and ip.get("kind") is StringName and mp.has("scale")):
			presets_ok = false
			print("  bad preset for ", id, mp, ip)
	_check(presets_ok, "muzzle_preset/impact_preset return colour+kind for all 16 ids and unknown ids")
	_check(FX.impact_preset(&"cryo_scatter_12")["kind"] == &"cryo" and FX.impact_preset(&"lorentz_railgun")["kind"] == &"rail", "impact kinds map per weapon")

	# 4. Caps.
	var before: int = FxNode.total_spawned
	for i: int in range(420):
		FX.impact(holder, Vector3(randf() * 10, 0, randf() * 10), Vector3.UP, c, &"spark", 1.0)
	var lights_now: int = FxNode.live_lights
	_check(lights_now > 0 and lights_now <= FxNode.MAX_LIGHTS, "lights capped right after 420 impacts: 0 < %d <= %d" % [lights_now, FxNode.MAX_LIGHTS])
	await _frames(1)
	var st: Dictionary = FX.stats()
	_check(FxNode.live_fx.size() <= FxNode.MAX_LIVE, "transient FX capped: live %d <= %d after 420 impacts" % [FxNode.live_fx.size(), FxNode.MAX_LIVE])
	_check(FxNode.live_lights <= FxNode.MAX_LIGHTS, "lights capped: %d <= %d" % [FxNode.live_lights, FxNode.MAX_LIGHTS])
	for i2: int in range(80):
		FX.decal_stick(holder, Vector3(i2, 0, 0), Vector3.UP, &"nail", 10.0)
	await _frames(1)
	_check(FxNode.live_decals.size() <= FxNode.MAX_DECALS, "decals capped: %d <= %d" % [FxNode.live_decals.size(), FxNode.MAX_DECALS])
	_check(FxNode.total_spawned - before >= 500, "spawned counter advanced")

	# 5. Everything frees itself (longest: decals 10 s, reveal 4 s).
	var t0: int = Time.get_ticks_msec()
	while FX.stats()["live"] > 0 and Time.get_ticks_msec() - t0 < 14000:
		await create_timer(0.25).timeout
	var secs: float = float(Time.get_ticks_msec() - t0) / 1000.0
	st = FX.stats()
	_check(int(st["live"]) == 0, "all FX self-freed within %.1f s (live=%d)" % [secs, int(st["live"])])
	var leaked: Array = []
	for e8: Array in made:
		if e8[1] != null and is_instance_valid(e8[1]):
			leaked.append(e8[0])
	_check(leaked.is_empty(), "no returned FX node still alive: %s" % str(leaked))
	_check(holder.get_child_count() == 0, "FX holder empty after expiry (children=%d)" % holder.get_child_count())
	_check(FxNode.live_lights == 0, "light counter back to 0")
	_check(FxNode.total_spawned == FxNode.total_freed, "spawned (%d) == freed (%d)" % [FxNode.total_spawned, FxNode.total_freed])

	# 6. Disabled mode.
	FX.set_enabled(false)
	_check(FX.tracer(holder, Vector3.ZERO, Vector3.ONE, c) == null and FX.impact(holder, Vector3.ZERO, Vector3.UP, c) == null, "set_enabled(false) suppresses FX")
	FX.set_enabled(true)

	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(0 if _fails == 0 else 1)
