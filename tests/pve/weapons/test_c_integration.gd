extends SceneTree
## C-ballistics integration: real StarshipEnforcer.tscn takes damage from carbine / revolver / railgun / cryo / nailer
## through the real WeaponContext, and EventBus.damage_dealt fires exactly once per hit.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_c_integration.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const HS := preload("res://entities/weapons/behaviors/hitscan.gd")
const RAIL := preload("res://entities/weapons/behaviors/rail.gd")
const PEL := preload("res://entities/weapons/behaviors/pellets.gd")
const PRJ := preload("res://entities/weapons/behaviors/projectile.gd")
const ENF := "res://entities/enemies/StarshipEnforcer.tscn"

var _events: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _on_dmg(_a = null, _b = null, _c = null, _d = null, _e = null, _f = null) -> void:
	_events += 1


func _enforcer(w: Dictionary, pos: Vector3, n: String) -> Node3D:
	var e: Node3D = (load(ENF) as PackedScene).instantiate()
	e.name = n
	w.root.add_child(e)
	e.global_position = pos
	return e


func _pool(e: Node) -> float:
	return float(e.get("hp")) + float(e.get("shield"))


func _aim(w: Dictionary, e: Node3D) -> Vector3:
	# Enforcer hull is a 0.72 m tall box centred 0.36 m above the origin; aim at the collider centre.
	var cs: Node3D = e.get_node_or_null(^"BodyCollisionShape") as Node3D
	var tgt: Vector3 = cs.global_position if cs != null else e.global_position + Vector3(0, 0.36, 0)
	return (tgt - H.head_pos(w)).normalized()


func _fire(w: Dictionary, beh: Script, id: StringName, e: Node3D, params: Dictionary = {}) -> Dictionary:
	var stats := H.stats_for(id, 0)
	stats["spread_deg"] = 0.0
	var entry := H.fresh_entry(id, stats)
	var ctx: RefCounted = H.make_ctx(w, id, stats, entry)
	ctx.set("deterministic", true)
	ctx.set("now", 100.0)
	return beh.server_fire(ctx, stats, entry, H.head_pos(w), _aim(w, e), params)


func _run() -> void:
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.connect(&"damage_dealt", _on_dmg)
	var w := H.build(self, {"rig": false, "wall_z": -60})
	var pm: Node = load("res://entities/projectiles/ProjectileManager.gd").new()
	pm.name = "ProjectileManager"
	w.root.add_child(pm)
	H.ok(ResourceLoader.exists(ENF), "StarshipEnforcer.tscn exists")
	var cases: Array = [
		[HS, &"zucrow_carbine", Vector3(-6, 0, -12), {}, 24.0],
		[HS, &"grade_curve_revolver", Vector3(-2, 0, -12), {}, 85.0],
		[RAIL, &"lorentz_railgun", Vector3(2, 0, -12), {"hold_sec": 0.4}, 90.0],
		[PEL, &"cryo_scatter_12", Vector3(0, 0, 6), {}, 14.0],
		[HS, &"slide_rule_sidearm", Vector3(6, 0, -12), {}, 42.0],
	]
	var enfs: Array = []
	for i in cases.size():
		enfs.append(_enforcer(w, cases[i][2], "Enf%d" % i))
	var nail_enf := _enforcer(w, Vector3(-6, 0, 8), "EnfNail")
	await H.await_physics(self, 6)
	for i in cases.size():
		var c: Array = cases[i]
		var e: Node3D = enfs[i]
		var before := _pool(e)
		_events = 0
		var fx := _fire(w, c[0], c[1], e, c[3])
		H.ok(bool(fx.get("ok", false)), "%s fires at the real Enforcer" % c[1])
		var lost := before - _pool(e)
		var dst: Dictionary = H.stats_for(c[1], 0)
		var raw: float = float(dst.get("damage", 0)) * (float(int(fx.get("hits", 0))) if String(dst.get("kind", "")) == "pellets" else 1.0)
		var want: float = minf(raw, before)
		H.near(lost, want, 0.5, "%s: Enforcer lost %.1f, exact min(def %.1f, pool %.1f)" % [c[1], lost, raw, before])
		H.eq(_events, 1, "%s: damage_dealt exactly once" % c[1])
	# railgun killed its 90 hp enforcer
	var re: Variant = enfs[2]
	var rdead: bool = (not is_instance_valid(re)) or bool((re as Node).get("is_dead") == true) or (re as Node).is_queued_for_deletion() or float((re as Node).get("hp")) <= 0.0
	H.ok(rdead, "railgun one-shots a 90 hp Enforcer")
	# cryo stacks from a real blast reach the real EnemyBase (hp raised so the 112-dmg blast cannot kill it first)
	var ce: Node3D = _enforcer(w, Vector3(14, 0, 20), "EnfCryoStacks")
	await H.await_physics(self, 2)
	ce.set("max_hp", 5000.0)
	ce.set("hp", 5000.0)
	var cfx := _fire(w, PEL, &"cryo_scatter_12", ce)
	var stacks_v = ce.get("cryo_stacks")
	var cst: Dictionary = H.stats_for(&"cryo_scatter_12", 0)
	var want_st: float = minf(6.0, float(int(cfx.get("hits", 0))) * float((cst.get("params", {}) as Dictionary).get("cryo_per_pellet", 1.0)))
	H.ok(stacks_v != null and absf(float(stacks_v) - want_st) < 0.01, "cryo blast puts exactly hits x cryo_per_pellet = %.2f fractional stacks on the real Enforcer (cryo_stacks=%s)" % [want_st, str(stacks_v)])

	# nailer: real PM projectile flight into the real Enforcer
	var before_n := _pool(nail_enf)
	_events = 0
	var fxn := _fire(w, PRJ, &"coil_nailer_2k1", nail_enf)
	H.ok(bool(fxn.get("projectile", false)), "nailer spawns a PM projectile")
	await H.await_physics(self, 25)
	var nd: float = minf(float(H.stats_for(&"coil_nailer_2k1", 0).get("damage", 0)), before_n)
	H.near(before_n - _pool(nail_enf), nd, 0.5, "nailer nail: Enforcer lost exactly the def damage (%.1f)" % nd)
	H.eq(_events, 1, "nailer: damage_dealt exactly once")

	H.done(self)
