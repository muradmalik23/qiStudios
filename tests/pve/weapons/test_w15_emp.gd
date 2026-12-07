extends SceneTree
## Weapons worker F — gadget #15 Blue-Light EMP Charge (behavior throwable + world/ThrownGadget.gd).
## GDD: 95 EMP dmg, 12 m radius, 8 s stun, carry 2; SafeWalk: allies in radius +25 shield;
## Emergency Broadcast: stunned robots take +20% damage (Overwhelmed, no slow) for the 8 s stun.
## Also probes the real HotBoxMortar hatch behavior (reported honestly; Enemies team owns the hook).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_w15_emp.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const BEH_PATH := "res://entities/weapons/behaviors/throwable.gd"
const HOTBOX_SCENE := "res://entities/enemies/HotBoxMortar.tscn"
const DT := 1.0 / 60.0
const WID := &"bluelight_emp"

var t_ref: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _spawn(w: Dictionary, tier: int, center: Vector3) -> Node:
	var B: Script = load(BEH_PATH)
	var stats: Dictionary = H.stats_for(WID, tier)
	var entry: Dictionary = H.fresh_entry(WID, stats, tier)
	var ctx: RefCounted = H.make_ctx(w, WID, stats, entry)
	return B.call(&"spawn_throw", ctx, WID, stats, center, Vector3.FORWARD, {"manual_sim": true, "pos": center, "vel": Vector3.ZERO})


func _detonate(g: Node) -> void:
	var t: float = 0.0
	while t < 0.9 and is_instance_valid(g):
		g.call(&"sim_step", DT)
		t += DT
	t_ref = Time.get_ticks_msec()
	while t < 1.05 and is_instance_valid(g) and not bool(g.get("exploded")):
		g.call(&"sim_step", DT)
		t += DT


func _left(d: Node, key: StringName) -> float:
	return (float(d.get_meta(key, 0)) - t_ref) / 1000.0


func _clear(w: Dictionary) -> void:
	for d in w["dummies"]:
		if is_instance_valid(d):
			d.queue_free()
	(w["dummies"] as Array).clear()


func _run() -> void:
	var w: Dictionary = H.build(self, {"rig": false})
	await H.await_physics(self, 3)
	var player: Node = w["player"]
	var c := Vector3(0, 0.1, -8)

	# ---------------------------------------------------------------- A: base EMP
	var stats0: Dictionary = H.stats_for(WID, 0)
	H.eq(int(stats0.get("mag", 0)), 2, "carry 2 (mag)")
	var d5: Node = H.spawn_dummy(w, Vector3(5, 0, -8), 10000.0)
	var d11: Node = H.spawn_dummy(w, Vector3(-11, 0, -8), 10000.0)
	var d14: Node = H.spawn_dummy(w, Vector3(0, 0, 6.5), 10000.0)   # 14.5 m from the blast
	var dboss: Node = H.spawn_dummy(w, Vector3(0, 0, -15), 10000.0, 0.0, {"boss": true})   # 7 m, boss
	await H.await_physics(self, 3)
	var shield0: float = float(player.get("shield"))
	var g: Node = _spawn(w, 0, c)
	H.near(float(g.get("radius")), 12.0, 0.001, "radius 12 m")
	H.near(float(g.get("damage")), 95.0, 0.001, "damage 95")
	_detonate(g)
	H.ok(bool(g.get("exploded")), "EMP detonated after the 1 s fuse")
	H.near(float(d5.call(&"total_dealt")), 95.0, 0.01, "robot 5 m away takes 95")
	H.near(float(d11.call(&"total_dealt")), 95.0, 0.01, "robot 11 m away takes 95")
	H.near(float(d14.call(&"total_dealt")), 0.0, 0.001, "robot 14.5 m away untouched")
	var lc: Dictionary = d5.call(&"last", &"apply_damage")
	H.eq(StringName(str(lc.get("type", ""))), &"emp", "damage type emp")
	H.eq(int(d5.call(&"count", &"apply_emp")), 1, "EnemyBase.apply_emp called once")
	H.near(float(d5.call(&"last", &"apply_emp").get("sec", 0.0)), 8.0, 0.001, "EMP stun 8 s")
	H.near(_left(d5, &"pve_emp_until"), 8.0, 0.25, "pve_emp_until meta = +8 s")
	H.eq(int(d14.call(&"count", &"apply_emp")), 0, "outside robot not stunned")
	H.near(float(dboss.call(&"total_dealt")), 95.0, 0.01, "boss takes the full 95 EMP damage")
	H.near(float(dboss.call(&"last", &"apply_emp").get("sec", 0.0)), 2.0, 0.001, "balance P0#2: boss EMP stun 8 s x0.25 = 2 s")
	H.near(float(player.get("shield")) - shield0, 0.0, 0.001, "no ally shield without SafeWalk")
	H.ok(not d5.has_meta(&"pve_overwhelmed_until"), "no Overwhelmed without Emergency Broadcast")
	_clear(w)
	await H.await_frames(self, 2)

	# ---------------------------------------------------------------- B: Senior SafeWalk
	var ds: Node = H.spawn_dummy(w, Vector3(3, 0, -8), 10000.0)
	await H.await_physics(self, 3)
	shield0 = float(player.get("shield"))
	var gs: Node = _spawn(w, 3, c)
	H.near(float((gs.get("params") as Dictionary).get("ally_shield", 0.0)), 25.0, 0.001, "SafeWalk param ally_shield 25")
	_detonate(gs)
	H.near(float(player.get("shield")) - shield0, 25.0, 0.001, "SafeWalk: player 8 m from blast gains 25 shield")
	H.eq((gs.get("shields_given") as Array).size(), 1, "SafeWalk: exactly one ally shielded")
	H.ok(int(ds.call(&"count", &"apply_emp")) == 1, "senior EMP still stuns")
	_clear(w)
	await H.await_frames(self, 2)

	# ---------------------------------------------------------------- C: Grad Emergency Broadcast
	var dg: Node = H.spawn_dummy(w, Vector3(3, 0, -8), 10000.0)
	var dgb: Node = H.spawn_dummy(w, Vector3(-3, 0, -8), 10000.0, 0.0, {"boss": true})
	await H.await_physics(self, 3)
	var gg: Node = _spawn(w, 4, c)
	_detonate(gg)
	H.near(float(dg.get_meta(&"pve_overwhelmed_mult", 0.0)), 1.2, 0.001, "Emergency Broadcast: +20% damage taken")
	H.near(_left(dg, &"pve_overwhelmed_until"), 8.0, 0.25, "Emergency Broadcast lasts the full 8 s stun")
	H.near(float(dg.get_meta(&"pve_slow_mult", 1.0)), 1.0, 0.001, "Emergency Broadcast: no slow")
	H.near(float(dgb.get_meta(&"pve_overwhelmed_mult", 0.0)), 1.10, 0.001, "Emergency Broadcast on bosses: boss_mult 1.10")
	H.near(_left(dgb, &"pve_overwhelmed_until"), 4.0, 0.25, "Emergency Broadcast on bosses: boss_sec 4 s")
	H.near(float(dgb.call(&"last", &"apply_emp").get("sec", 0.0)), 2.0, 0.001, "Grad EMP boss stun 2 s")
	var ctx0: RefCounted = H.make_ctx(w, &"")
	var before: float = float(dg.call(&"total_dealt"))
	ctx0.call(&"deal_damage", dg, 100.0, &"kinetic", Vector3(3, 1, -8), false, {})
	H.near(float(dg.call(&"total_dealt")) - before, 120.0, 0.5, "player hit on broadcast-stunned robot: 100 -> 120")
	_clear(w)
	await H.await_frames(self, 2)

	# ---------------------------------------------------------------- C2: Overwhelmed merge (balance P0 #3)
	var TG: Script = load("res://entities/weapons/world/ThrownGadget.gd")
	var dm: Node = H.spawn_dummy(w, Vector3(0, 0, -20), 10000.0)
	await H.await_physics(self, 2)
	t_ref = Time.get_ticks_msec()
	TG.call(&"apply_overwhelmed", null, dm, 1.25, 0.3, 6.0, {})   # Textbook
	TG.call(&"apply_overwhelmed", null, dm, 1.2, 0.0, 2.0, {})    # then Emergency Broadcast
	H.near(float(dm.get_meta(&"pve_overwhelmed_mult", 0.0)), 1.25, 0.001, "merge (no-ctx): stronger mult 1.25 kept")
	H.near(_left(dm, &"pve_overwhelmed_until"), 6.0, 0.1, "merge (no-ctx): longer 6 s kept")
	H.near(float(dm.get_meta(&"pve_slow_mult", 1.0)), 0.7, 0.001, "merge (no-ctx): 30% slow kept (slow 0 never written)")
	var ctxm: RefCounted = H.make_ctx(w, WID)
	var dm2: Node = H.spawn_dummy(w, Vector3(2, 0, -20), 10000.0)
	await H.await_physics(self, 2)
	t_ref = Time.get_ticks_msec()
	TG.call(&"apply_overwhelmed", ctxm, dm2, 1.25, 0.3, 6.0, {})
	TG.call(&"apply_overwhelmed", ctxm, dm2, 1.2, 0.0, 2.0, {})
	print("INFO: ctx path (B owns WeaponContext.apply_status merge): mult=%s left=%.2f slow=%s" % [str(dm2.get_meta(&"pve_overwhelmed_mult", "-")), _left(dm2, &"pve_overwhelmed_until"), str(dm2.get_meta(&"pve_slow_mult", "-"))])
	H.near(float(dm2.get_meta(&"pve_overwhelmed_mult", 0.0)), 1.25, 0.001, "merge (ctx): stronger mult 1.25 kept")
	H.near(_left(dm2, &"pve_overwhelmed_until"), 6.0, 0.1, "merge (ctx): longer 6 s kept")
	H.near(float(dm2.get_meta(&"pve_slow_mult", 1.0)), 0.7, 0.001, "merge (ctx): 30% slow kept")
	_clear(w)
	await H.await_frames(self, 2)

	# ---------------------------------------------------------------- D: real HotBoxMortar hatch (exact; no silent skips)
	var hb_ok: bool = ResourceLoader.exists(HOTBOX_SCENE)
	H.ok(hb_ok, "HotBoxMortar.tscn exists")
	var ps: PackedScene = load(HOTBOX_SCENE) if hb_ok else null
	var hb: Node3D = ps.instantiate() if ps != null else null
	H.ok(hb != null, "HotBoxMortar instantiates")
	if hb != null:
		w["root"].add_child(hb)
		hb.global_position = Vector3(4, 0, -8)
		await H.await_physics(self, 3)
		var a0: float = float(hb.get("_hatch_angle_rad")) if hb.get("_hatch_angle_rad") != null else NAN
		var gh: Node = _spawn(w, 0, c)
		_detonate(gh)
		await H.await_physics(self, 30)
		H.ok(hb.has_method(&"is_emp_stunned") and bool(hb.call(&"is_emp_stunned")), "real HotBoxMortar is EMP-stunned by the charge")
		H.ok(hb.has_method(&"emp_open_hatch"), "HotBoxMortar exposes emp_open_hatch(sec)")
		var a1: float = float(hb.get("_hatch_angle_rad")) if hb.get("_hatch_angle_rad") != null else NAN
		print("INFO: HotBox hatch before=%.1f deg after EMP=%.1f deg" % [rad_to_deg(a0), rad_to_deg(a1)])
		H.ok(is_finite(a1) and a1 >= deg_to_rad(52.0), "EMP forces the Hot-Box hatch open (>= 52 deg)")
		hb.queue_free()
	H.done(self)
