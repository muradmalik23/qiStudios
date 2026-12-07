extends SceneTree
## Weapons worker F — adversarial-review follow-ups:
##   A. static registries cleared on match start (EventBus.match_state_changed lobby/intro)
##   B. Pete-Bot turret sfx throttled to <= 2/s
##   C. Detour Wall deploy sfx plays exactly once
##   D. Textbook/EMP detonation FX share cached meshes/materials
##   E. REAL-enemy integration (res://entities/enemies/StarshipEnforcer.tscn) for #13 drone, #14 textbook, #16 wall
## Exact asserts only; nothing is skipped-as-PASS (a missing prerequisite is a FAIL).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_f_review.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const DRONE_B := "res://entities/weapons/behaviors/deploy_drone.gd"
const THROW_B := "res://entities/weapons/behaviors/throwable.gd"
const WALL_B := "res://entities/weapons/behaviors/deploy_wall.gd"
const TG_PATH := "res://entities/weapons/world/ThrownGadget.gd"
const WALL_PATH := "res://entities/weapons/world/DetourWall.gd"
const ENF := "res://entities/enemies/StarshipEnforcer.tscn"
const DT := 1.0 / 60.0


class SfxRig extends Node:
	var calls: Array = []

	func sfx_weapon(wid: StringName, ev: StringName, pos: Vector3) -> void:
		calls.append({"wid": wid, "ev": ev, "pos": pos})


func _initialize() -> void:
	_run.call_deferred()


func _step(n: Node, sec: float, dt: float = DT) -> void:
	var t: float = 0.0
	while t < sec - 1e-6 and is_instance_valid(n) and not n.is_queued_for_deletion() and not (n.get("dead") == true):
		n.call(&"sim_step", dt)
		t += dt


func _wall_dead(n: Variant) -> bool:
	return not (is_instance_valid(n) and n is Node) or bool((n as Node).get("dead")) or (n as Node).is_queued_for_deletion()


func _enforcer(w: Dictionary, pos: Vector3, n: String, hp: float) -> Node3D:
	var e: Node3D = (load(ENF) as PackedScene).instantiate()
	e.name = n
	w.root.add_child(e)
	e.global_position = pos
	e.set("max_hp", hp)
	e.set("hp", hp)
	e.set("shield", 0.0)
	# Freeze the AI so positions are deterministic (Area3D overlap / raycasts / damage still work).
	e.set_physics_process(false)
	e.set_process(false)
	return e


func _pool(e: Node) -> float:
	return float(e.get("hp")) + float(e.get("shield"))


func _run() -> void:
	var w: Dictionary = H.build(self, {"rig": false, "wall_z": -60})
	await H.await_physics(self, 3)
	var BD: Script = load(DRONE_B)
	var BT: Script = load(THROW_B)
	var BW: Script = load(WALL_B)
	BD.call(&"reset_state")
	BW.call(&"reset_state")
	var bus: Node = root.get_node_or_null(^"EventBus")
	H.ok(bus != null and bus.has_signal(&"match_state_changed"), "A: EventBus autoload with match_state_changed")

	# ============================================================ A. match-start registry reset
	var r: Dictionary = H.server_fire_behavior(w, &"pete_bot_drone", Vector3.FORWARD)
	H.ok(bool(r["fx"].get("ok", false)), "A: drone deployed")
	var d0: Node = BD.call(&"get_slot_drone", 1)
	if d0 != null:
		d0.set("manual_sim", true)
	H.eq((BD.call(&"get_slot_drones", 1) as Array).size(), 1, "A: 1 slot drone registered")
	var ws: Dictionary = H.stats_for(&"detour_wall", 0)
	var w1: Node = _deploy_wall(w, ws, Vector3(0, 0, -1))
	var w2: Node = _deploy_wall(w, ws, Vector3(0, 0, -1))
	H.ok(w1 != null and w2 != null, "A: two walls deployed (cap 2)")
	var tg_ctx: RefCounted = H.make_ctx(w, &"textbook_grenade")
	var g0: Node = BT.call(&"spawn_throw", tg_ctx, &"textbook_grenade", H.stats_for(&"textbook_grenade", 0), Vector3(0, 0.2, 20), Vector3.FORWARD, {"manual_sim": true, "pos": Vector3(0, 0.2, 20), "vel": Vector3.ZERO})
	H.ok(g0 != null, "A: textbook thrown (hooks throwable)")
	if bus != null:
		H.ok(bus.is_connected(&"match_state_changed", Callable(BD, &"_on_match_state")), "A: deploy_drone hooked to EventBus.match_state_changed")
		H.ok(bus.is_connected(&"match_state_changed", Callable(BT, &"_on_match_state")), "A: throwable hooked to EventBus.match_state_changed")
		H.ok(bus.is_connected(&"match_state_changed", Callable(BW, &"_on_match_state")), "A: deploy_wall hooked to EventBus.match_state_changed")
		# A mid-match state must NOT reset.
		bus.emit_signal(&"match_state_changed", &"sector")
		H.eq((BD.call(&"get_slot_drones", 1) as Array).size(), 1, "A: 'sector' keeps the registry")
		bus.emit_signal(&"match_state_changed", &"intro")
		H.eq((BD.call(&"get_slot_drones", 1) as Array).size(), 0, "A: 'intro' clears the drone registry")
	else:
		H.ok(false, "A: EventBus missing -> cannot test the match reset")
	# Wall registry cleared: a 3rd wall must NOT collapse w1 (it would without the reset: cap 2 per player).
	var w3: Node = _deploy_wall(w, ws, Vector3(0, 0, -1))
	H.ok(w3 != null, "A: 3rd wall deployed after reset")
	H.ok(not _wall_dead(w1), "A: pre-reset wall #1 was NOT 'replaced' (registry cleared)")
	var w4: Node = _deploy_wall(w, ws, Vector3(0, 0, -1))
	var w5: Node = _deploy_wall(w, ws, Vector3(0, 0, -1))
	H.ok(w4 != null and w5 != null, "A: walls 4+5 deployed")
	H.ok(_wall_dead(w3), "A: cap still enforced after reset (wall #3 replaced by #5)")
	H.ok(not _wall_dead(w4), "A: wall #4 alive")
	for n in [w1, w2, w3, w4, w5, d0, g0]:
		if is_instance_valid(n):
			(n as Node).queue_free()
	await H.await_frames(self, 2)
	BD.call(&"reset_state")
	BW.call(&"reset_state")

	# ============================================================ B. turret sfx throttle
	var rb: Dictionary = H.server_fire_behavior(w, &"pete_bot_drone", Vector3.FORWARD)
	var drone: Node = BD.call(&"get_slot_drone", 1)
	H.ok(drone != null and drone.has_method(&"turret_sfx_allowed"), "B: drone has turret_sfx_allowed")
	if drone != null and drone.has_method(&"turret_sfx_allowed"):
		drone.set("manual_sim", true)
		var plays: int = 0
		var t_ms: int = 100000
		while t_ms < 103000:   # 3 s of shots every 150 ms (400 rpm)
			if bool(drone.call(&"turret_sfx_allowed", t_ms)):
				plays += 1
			t_ms += 150
		H.eq(plays, 5, "B: 20 shots in 3 s -> exactly 5 turret sfx (t=0,0.6,1.2,1.8,2.4 s; <= 2/s)")
	if is_instance_valid(drone):
		drone.queue_free()
	await H.await_frames(self, 2)
	BD.call(&"reset_state")

	# ============================================================ C. detour deploy sfx exactly once
	var srig := SfxRig.new()
	srig.name = "SfxRig"
	w.root.add_child(srig)
	BW.call(&"predict", srig, ws, {}, Vector3.ZERO, Vector3.FORWARD, {})
	BW.call(&"play_fx", srig, ws, {"ok": true, "pos": Vector3.ZERO}, true)
	BW.call(&"play_fx", srig, ws, {"ok": true, "pos": Vector3.ZERO}, false)
	H.eq(srig.calls.size(), 0, "C: behavior predict/play_fx play no deploy sfx (the wall owns it)")
	var WS: Script = load(WALL_PATH)
	var rep: Node3D = WS.new()
	rep.call(&"setup", {"replica": true, "uid": 4242, "rig": srig, "params": {"width_m": 6.0, "barrels": 5, "hp": 1200.0, "life_sec": 40.0},
		"hp": 1200.0, "life": 40.0, "xform": Transform3D(Basis(), Vector3(20, 0, 20))})
	w.root.add_child(rep)
	await H.await_frames(self, 2)
	var fires: int = 0
	for c in srig.calls:
		if StringName(str(c.get("ev", ""))) == &"fire":
			fires += 1
	H.eq(fires, 1, "C: one wall spawn -> exactly 1 deploy ('fire') sfx (calls=%s)" % str(srig.calls))
	rep.queue_free()

	# ============================================================ D. FX caching
	var TG: Script = load(TG_PATH)
	var m1: Variant = TG.call(&"_cached_page_mesh")
	var m2: Variant = TG.call(&"_cached_page_mesh")
	H.ok(m1 != null and m1 == m2, "D: page QuadMesh is cached/shared")
	var pm1: Variant = TG.call(&"_cached_page_mat")
	H.ok(pm1 != null and pm1 == TG.call(&"_cached_page_mat"), "D: page material is cached/shared")
	var rm1: Variant = TG.call(&"_cached_emp_ring_mesh")
	H.ok(rm1 != null and rm1 == TG.call(&"_cached_emp_ring_mesh"), "D: EMP ring TorusMesh is cached/shared")
	var fxp := Node3D.new()
	fxp.name = "FxProbe"
	w.root.add_child(fxp)
	TG.call(&"_fx_textbook", fxp, Vector3(30, 0, 30), 6.0)
	var pages: int = 0
	var shared_pages: int = 0
	var labels: int = 0
	for ch in fxp.get_children():
		if ch is MeshInstance3D and (ch as MeshInstance3D).mesh is QuadMesh:
			pages += 1
			if (ch as MeshInstance3D).mesh == m1 and (ch as MeshInstance3D).material_override == pm1:
				shared_pages += 1
		if ch is Label3D:
			labels += 1
	print("INFO: textbook FX direct children=%d pages=%d labels=%d" % [fxp.get_child_count(), pages, labels])
	H.eq(shared_pages, int(TG.get(&"PAGE_COUNT")) if TG.get(&"PAGE_COUNT") != null else 14, "D: textbook FX = 14 pages, all sharing the cached mesh + material (was 22 unique meshes)")
	fxp.queue_free()
	await H.await_frames(self, 2)

	# ============================================================ E. real StarshipEnforcer
	H.ok(ResourceLoader.exists(ENF), "E: StarshipEnforcer.tscn exists")
	var ps: Variant = load(ENF)
	H.ok(ps is PackedScene, "E: StarshipEnforcer.tscn loads (compiles)")
	if not (ps is PackedScene):
		H.done(self)
		return
	await _real_drone(w, BD)
	await _real_textbook(w, BT)
	await _real_wall(w, BW)
	H.done(self)


func _deploy_wall(w: Dictionary, ws: Dictionary, dir: Vector3) -> Node:
	var e: Dictionary = H.fresh_entry(&"detour_wall", ws, 0)
	var rr: Dictionary = H.server_fire_behavior(w, &"detour_wall", dir, {}, {"entry": e, "stats": ws})
	var fx: Dictionary = rr["fx"]
	if not bool(fx.get("ok", false)):
		return null
	var n: Node = w["root"].get_node_or_null("DetourWall_%d" % int(fx.get("uid", 0)))
	if n != null:
		n.set("manual_sim", true)
	return n


# ---- #13: the drone taunts + shoots a real Enforcer; damage is exactly 12 per shot, credited to the owner.
func _real_drone(w: Dictionary, BD: Script) -> void:
	BD.call(&"reset_state")
	var e: Node3D = _enforcer(w, Vector3(0, 0, -6), "EnfDrone", 100000.0)
	await H.await_physics(self, 3)
	var r: Dictionary = H.server_fire_behavior(w, &"pete_bot_drone", Vector3.FORWARD)
	H.ok(bool(r["fx"].get("ok", false)), "E13: drone deployed next to a real Enforcer")
	var drone: Node = BD.call(&"get_slot_drone", 1)
	if drone == null:
		H.ok(false, "E13: drone missing")
		return
	drone.set("manual_sim", true)
	var before: float = _pool(e)
	var shots0: int = int(drone.get("shots_fired"))
	_step(drone, 3.0)
	# The first taunt pulse fires on the drone's first sim tick (enemy AI is frozen, so its taunt timer does not decay).
	H.eq(int(drone.get("taunt_pulses")), 1, "E13: first taunt pulse fired")
	H.ok(e.has_meta(&"pve_taunt_until"), "E13: taunt pulse reached the real Enforcer (6 m < 10 m)")
	H.ok(e.get("_taunt_target") == drone, "E13: EnemyBase._taunt_target is the drone (apply_taunt)")
	H.near(float(e.get("_taunt_timer")), 3.0, 0.05, "E13: EnemyBase taunt timer 3 s")
	var shots: int = int(drone.get("shots_fired")) - shots0
	var lost: float = before - _pool(e)
	print("INFO: E13 shots=%d lost=%.1f" % [shots, lost])
	H.ok(shots >= 15, "E13: drone fired at the real Enforcer (%d shots in 3 s)" % shots)
	H.near(lost, 12.0 * shots, 0.01, "E13: Enforcer lost exactly 12 x shots (%.1f)" % (12.0 * shots))
	drone.queue_free()
	e.queue_free()
	await H.await_frames(self, 2)
	BD.call(&"reset_state")


# ---- #14: textbook on a real Enforcer: exactly 120 dmg + Overwhelmed 1.25 / 6 s / -30 % speed.
func _real_textbook(w: Dictionary, BT: Script) -> void:
	var e: Node3D = _enforcer(w, Vector3(8, 0, -8), "EnfBook", 100000.0)
	await H.await_physics(self, 3)
	var stats: Dictionary = H.stats_for(&"textbook_grenade", 0)
	var ctx: RefCounted = H.make_ctx(w, &"textbook_grenade", stats, H.fresh_entry(&"textbook_grenade", stats, 0))
	var c: Vector3 = e.global_position + Vector3(2, 0.1, 0)
	var g: Node = BT.call(&"spawn_throw", ctx, &"textbook_grenade", stats, c, Vector3.FORWARD, {"manual_sim": true, "pos": c, "vel": Vector3.ZERO})
	if g == null:
		H.ok(false, "E14: textbook spawn failed")
		return
	var before: float = _pool(e)
	_step(g, 0.95)
	var t_ref: int = Time.get_ticks_msec()
	_step(g, 0.1)
	H.ok((not is_instance_valid(g)) or g.get("exploded") == true, "E14: textbook detonated at 1.0 s")
	H.near(before - _pool(e), 120.0, 0.01, "E14: real Enforcer lost exactly 120")
	H.near(float(e.get_meta(&"pve_overwhelmed_mult", 0.0)), 1.25, 0.001, "E14: real Enforcer Overwhelmed x1.25")
	H.near((float(e.get_meta(&"pve_overwhelmed_until", 0)) - t_ref) / 1000.0, 6.0, 0.2, "E14: Overwhelmed lasts 6 s")
	H.near(float(e.get_meta(&"pve_slow_mult", 0.0)), 0.70, 0.001, "E14: -30 % move speed meta")
	H.ok(bool(e.call(&"_status_overwhelmed_active")), "E14: EnemyBase._status_overwhelmed_active() == true")
	if is_instance_valid(g):
		g.queue_free()
	e.queue_free()
	await H.await_frames(self, 2)


# ---- #16: a real Enforcer body is blocked by the wall and gets DETOUR (1.5 s) on touch.
func _real_wall(w: Dictionary, BW: Script) -> void:
	BW.call(&"reset_state")
	var ws: Dictionary = H.stats_for(&"detour_wall", 0)
	var wall: Node = _deploy_wall(w, ws, Vector3(0, 0, -1))
	H.ok(wall != null, "E16: wall deployed")
	if wall == null:
		return
	var e: Node3D = _enforcer(w, Vector3(0, 0.05, -7), "EnfWall", 100000.0)
	await H.await_physics(self, 3)
	H.ok(e is CharacterBody3D, "E16: Enforcer is a CharacterBody3D")
	if e is CharacterBody3D:
		var col: KinematicCollision3D = (e as CharacterBody3D).move_and_collide(Vector3(0, 0, 6), true)
		H.ok(col != null and col.get_collider() == wall, "E16: real Enforcer body is blocked by the wall")
	e.global_position = Vector3(0, 0.05, -3.7)   # touching the robot-side face
	await H.await_physics(self, 4)
	_step(wall, 0.25, 0.05)
	H.eq(int(wall.get("detours_applied")), 1, "E16: touching real Enforcer gets exactly 1 DETOUR")
	H.ok(bool(e.call(&"is_detoured")), "E16: EnemyBase.is_detoured() == true")
	var timer_left: float = float(e.get("_detour_timer"))
	var meta_left: float = (float(e.get_meta(&"pve_detour_until", 0)) - Time.get_ticks_msec()) / 1000.0
	print("INFO: E16 detour timer=%.2f meta_left=%.2f" % [timer_left, meta_left])
	H.near(maxf(timer_left, meta_left), 1.5, 0.15, "E16: DETOUR lasts 1.5 s on the real Enforcer")
	wall.queue_free()
	e.queue_free()
	await H.await_frames(self, 2)
