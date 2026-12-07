extends SceneTree
## Vulkan capture of C-ballistics weapons through the REAL behaviors (server_fire -> fx -> play_fx). Owner: C-ballistics.
## Run ONLY while holding .tools\capture.lock (see build/logs/weapons/C-ballistics/capture.ps1):
##   .tools\godot\Godot_v4.6.3-stable_win64_console.exe --audio-driver Dummy --path . -s res://tests/pve/weapons/capture_c_ballistics.gd
## Output: build/captures/weapons/C-ballistics/<shot>.png

const H := preload("res://tests/pve/weapons/_harness.gd")
const FX := preload("res://entities/weapons/fx/WeaponFX.gd")
const HS := preload("res://entities/weapons/behaviors/hitscan.gd")
const PRJ := preload("res://entities/weapons/behaviors/projectile.gd")
const PEL := preload("res://entities/weapons/behaviors/pellets.gd")
const RAIL := preload("res://entities/weapons/behaviors/rail.gd")
const OUT_DIR := "res://build/captures/weapons/C-ballistics/"


class RigStub extends Node3D:
	var owner_player: Node = null
	var muzzle: Vector3 = Vector3.ZERO

	func get_muzzle_world_position() -> Vector3:
		return muzzle


var w: Dictionary
var cam: Camera3D
var rig: RigStub
var only: PackedStringArray = PackedStringArray()


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5).split(",")
	root.size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_run.call_deferred()


func _want(k: String) -> bool:
	return only.is_empty() or only.has(k)


func _env() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.05, 0.07, 0.15)
	sm.sky_horizon_color = Color(0.3, 0.22, 0.24)
	sm.ground_bottom_color = Color(0.03, 0.03, 0.04)
	sm.ground_horizon_color = Color(0.2, 0.15, 0.15)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.0
	we.environment = env
	w.root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.75, 0.6)
	sun.light_energy = 0.4
	sun.rotation_degrees = Vector3(-25, -35, 0)
	sun.shadow_enabled = true
	w.root.add_child(sun)


func _cam(pos: Vector3, look: Vector3) -> void:
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)


func _wait(sec: float) -> void:
	await create_timer(sec).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	var path: String = OUT_DIR + n + ".png"
	img.save_png(path)
	print("CAPTURED: ", ProjectSettings.globalize_path(path))


func _ctx(id: StringName, stats: Dictionary, entry: Dictionary) -> RefCounted:
	var c: RefCounted = H.make_ctx(w, id, stats, entry)
	c.set("deterministic", true)
	c.set("now", 100.0)
	return c


func _perk(stats: Dictionary, tier_key: String) -> Dictionary:
	var s := stats.duplicate(true)
	s["active_perks"] = [StringName(String(((s.get("perks", {}) as Dictionary).get(tier_key, {}) as Dictionary).get("id", "")))]
	return s


func _clear() -> void:
	FX.clear_all()
	for d: Node in (w["dummies"] as Array):
		if is_instance_valid(d):
			d.queue_free()
	(w["dummies"] as Array).clear()
	await _wait(0.2)


func _bot(pos: Vector3, hp: float = 100000.0, opts: Dictionary = {}) -> Node3D:
	var o := opts.duplicate()
	if not o.has("color"):
		o["color"] = Color(0.5, 0.52, 0.56)
	return H.spawn_dummy(w, pos, hp, 0.0, o)


func _aim(o: Vector3, t: Node3D, head: bool = false) -> Vector3:
	var p: Vector3 = t.call(&"head_point") if head else t.call(&"body_point")
	return (p - o).normalized()


func _run() -> void:
	w = H.build(self, {"rig": false, "wall_z": -16, "wall_thickness": 0.6})
	_env()
	cam = Camera3D.new()
	cam.fov = 70.0
	w.root.add_child(cam)
	cam.current = true
	rig = RigStub.new()
	rig.owner_player = w.player
	w.root.add_child(rig)
	var pm: Node = load("res://entities/projectiles/ProjectileManager.gd").new()
	pm.name = "ProjectileManager"
	w.root.add_child(pm)
	var o := Vector3(0, 1.6, 0)
	rig.muzzle = Vector3(0.3, 1.45, -0.6)
	await _wait(0.5)

	if _want("carbine"):
		var id := &"zucrow_carbine"
		var st := H.stats_for(id, 0)
		var e := H.fresh_entry(id, st)
		var c := _ctx(id, st, e)
		var bots := [_bot(Vector3(-2.5, 0, -10)), _bot(Vector3(1.5, 0, -11)), _bot(Vector3(4, 0, -9))]
		await _wait(0.1)
		_cam(Vector3(-5, 2.6, 1.5), Vector3(0.5, 1.2, -9))
		for i in 12:
			var fx: Dictionary = HS.server_fire(c, st, e, o, _aim(o, bots[i % 3]), {})
			HS.play_fx(rig, st, fx, true)
			c.set("now", float(c.get("now")) + 0.0952)
			await _wait(0.05)
		await _wait(0.03)
		await _shot("carbine_12th_tracer_ping")
		await _clear()

	if _want("revolver"):
		var id := &"grade_curve_revolver"
		var st := H.stats_for(id, 0)
		st["spread_deg"] = 0.0
		var e := H.fresh_entry(id, st)
		var c := _ctx(id, st, e)
		var b := _bot(Vector3(0, 0, -7), 520.0, {"weakpoint": true})
		await _wait(0.1)
		_cam(Vector3(-2.5, 2.0, -3.0), Vector3(0, 1.4, -7))
		for i in 6:
			var fx: Dictionary = HS.server_fire(c, st, e, o, _aim(o, b, i == 5), {})
			HS.play_fx(rig, st, fx, true)
			c.set("now", float(c.get("now")) + 0.5)
			await _wait(0.12 if i < 5 else 0.08)
		await _shot("revolver_curve_shot")
		await _clear()

	if _want("nailer"):
		var id := &"coil_nailer_2k1"
		var st := H.stats_for(id, 0)
		var e := H.fresh_entry(id, st)
		var c := _ctx(id, st, e)
		var prim := _bot(Vector3(0, 0, -9))
		var ring := [_bot(Vector3(-3, 0, -10)), _bot(Vector3(3, 0, -10.5)), _bot(Vector3(1, 0, -13)), _bot(Vector3(12, 0, -10))]
		await _wait(0.1)
		_cam(Vector3(-4.5, 3.2, -2.5), Vector3(0, 1.0, -10.5))
		for i in 4:
			var fx: Dictionary = PRJ.server_fire(c, st, e, o, _aim(o, prim), {})
			PRJ.play_fx(rig, st, fx, true)
			await _wait(0.09)
		var afx: Dictionary = PRJ.alt_fire(c, st, e, o, _aim(o, prim), {})
		PRJ.play_fx(rig, st, afx, true)
		print("nailer alt fx chain_count=", afx.get("chain_count"))
		await _wait(0.06)
		await _shot("nailer_arc_pin_chain")
		await _clear()

	if _want("cryo"):
		var id := &"cryo_scatter_12"
		var st := _perk(H.stats_for(id, 0), "grad")
		var e := H.fresh_entry(id, st)
		var c := _ctx(id, st, e)
		var a := _bot(Vector3(0, 0, -5), 60.0, {"radius": 0.7})
		var nb := [_bot(Vector3(2.4, 0, -6.5)), _bot(Vector3(-2.2, 0, -6.0))]
		await _wait(0.1)
		a.call(&"apply_brittle_frozen")
		_cam(Vector3(3.5, 2.2, -0.5), Vector3(0, 1.0, -5.5))
		var fx: Dictionary = PEL.server_fire(c, st, e, o, _aim(o, a), {})
		PEL.play_fx(rig, st, fx, true)
		print("cryo fx hits=", fx.get("hits"), " nova=", fx.get("nova"))
		await _wait(0.12)
		await _shot("cryo_blast_nova")
		await _clear()

	if _want("railgun"):
		var id := &"lorentz_railgun"
		var st := H.stats_for(id, 0)
		var e := H.fresh_entry(id, st)
		var c := _ctx(id, st, e)
		for i in 3:
			_bot(Vector3(0, 0, -5.0 - 3.0 * i))
		await _wait(0.1)
		_cam(Vector3(-4.0, 2.4, -1.0), Vector3(0, 1.2, -9))
		var rdir := Vector3(0, -0.05, -1).normalized()
		# the real shooter path: local predict (beam + 1.6 s ion trail) then the authoritative play_fx
		RAIL.predict(rig, st, e, o, rdir, {"hold_sec": 1.6})
		var fx: Dictionary = RAIL.server_fire(c, st, e, o, rdir, {"hold_sec": 1.6})
		RAIL.play_fx(rig, st, fx, true)
		print("rail fx targets=", fx.get("targets"), " over=", fx.get("overcharge"))
		await _wait(0.1)
		await _shot("railgun_overcharge_pierce")
		# second, plain shot into the wall: the sticky note decal lands on world geometry
		var e2 := H.fresh_entry(id, st)
		var c2 := _ctx(id, st, e2)
		var wdir := (Vector3(-3.2, 1.3, -15.7) - o).normalized()
		RAIL.predict(rig, st, e2, o, wdir, {"hold_sec": 1.0})
		var fx2: Dictionary = RAIL.server_fire(c2, st, e2, o, wdir, {"hold_sec": 1.0})
		RAIL.play_fx(rig, st, fx2, true)
		print("rail wall fx impacts=", fx2.get("impacts"))
		await _wait(0.45)
		await _shot("railgun_ion_trail_sticky")
		await _clear()

	print("DONE")
	quit(0)
