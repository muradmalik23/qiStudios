extends SceneTree
## C-ballistics through B's real WeaponRig host pipeline: give_weapon -> switch_slot -> server_fire_direct against
## the real StarshipEnforcer.tscn. damage_dealt must fire exactly once per hit (rig + behaviour + ctx, no doubling).
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_c_rig.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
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
	if not is_instance_valid(e):
		return 0.0
	return float(e.get("hp")) + float(e.get("shield"))


func _centre(e: Node3D) -> Vector3:
	var cs: Node3D = e.get_node_or_null(^"BodyCollisionShape") as Node3D
	return cs.global_position if cs != null else e.global_position + Vector3(0, 0.36, 0)


func _slot_of(id: StringName, fallback: StringName) -> StringName:
	var st: Dictionary = H.stats_for(id, 0)
	var s: String = String(st.get("slot", ""))
	return StringName(s) if s != "" else fallback


func _clear_slot(rig: Node, slot: StringName) -> void:
	var lo: Variant = rig.get("loadout")
	if lo is Object and (lo as Object).has_method("remove"):
		(lo as Object).call("remove", slot)


func _run() -> void:
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.connect(&"damage_dealt", _on_dmg)
	var w := H.build(self, {"rig": true, "wall_z": -60})
	var rig: Node = w.get("rig")
	if not H.ok(rig != null and is_instance_valid(rig) and rig.has_method(&"server_fire_direct"), "real WeaponRig present with server_fire_direct"):
		H.done(self)
		return
	var pm: Node = load("res://entities/projectiles/ProjectileManager.gd").new()
	pm.name = "ProjectileManager"
	w.root.add_child(pm)
	# [id, fallback slot, enforcer pos, params, min damage on a 90 hp Enforcer]
	var cases: Array = [
		[&"zucrow_carbine", &"primary", Vector3(-6, 0, -12), {}, 24.0],
		[&"grade_curve_revolver", &"secondary", Vector3(-2, 0, -12), {}, 85.0],
		[&"lorentz_railgun", &"heavy", Vector3(2, 0, -12), {"hold_sec": 0.4}, 90.0],
		[&"cryo_scatter_12", &"primary", Vector3(0, 0, -5), {}, 14.0],
		[&"slide_rule_sidearm", &"secondary", Vector3(6, 0, -12), {}, 42.0],
	]
	var enfs: Array = []
	for i in cases.size():
		enfs.append(_enforcer(w, cases[i][2], "Enf%d" % i))
	var nail_enf := _enforcer(w, Vector3(-6, 0, 8), "EnfNail")
	await H.await_physics(self, 6)
	var head: Vector3 = H.head_pos(w)
	for i in cases.size():
		var c: Array = cases[i]
		var id: StringName = c[0]
		var slot := _slot_of(id, c[1])
		_clear_slot(rig, slot)  # starter kit: a duplicate id would UPGRADE the tier (B-rig), we want Freshman base stats
		H.ok(bool(rig.call(&"give_weapon", slot, id, 0)), "%s: give_weapon(%s)" % [id, slot])
		rig.call(&"switch_slot", slot)
		await H.await_physics(self, 2)
		var e: Node3D = enfs[i]
		var before := _pool(e)
		_events = 0
		var p: Dictionary = (c[3] as Dictionary).duplicate()
		var fx: Dictionary = H.fire_at(rig, slot, (_centre(e) - head).normalized(), p, {"origin": head})
		H.ok(bool(fx.get("ok", false)), "%s fires through the rig (fx.ok, reason=%s)" % [id, str(fx.get("reason", ""))])
		var lost := before - _pool(e)
		var dst: Dictionary = H.stats_for(id, 0)
		var raw: float = float(dst.get("damage", 0)) * (float(int(fx.get("hits", 0))) if String(dst.get("kind", "")) == "pellets" else 1.0)
		var want: float = minf(raw, before)
		H.near(lost, want, 0.5, "%s via rig: Enforcer lost %.1f, exact min(def %.1f, pool %.1f)" % [id, lost, raw, before])
		H.eq(_events, 1, "%s via rig: damage_dealt exactly once" % id)

	# nailer: rig -> projectile behaviour -> PM flight -> real Enforcer
	var nslot := _slot_of(&"coil_nailer_2k1", &"primary")
	_clear_slot(rig, nslot)
	H.ok(bool(rig.call(&"give_weapon", nslot, &"coil_nailer_2k1", 0)), "nailer: give_weapon(%s)" % nslot)
	rig.call(&"switch_slot", nslot)
	await H.await_physics(self, 2)
	var bn := _pool(nail_enf)
	_events = 0
	var fxn: Dictionary = H.fire_at(rig, nslot, (_centre(nail_enf) - head).normalized(), {}, {"origin": head})
	H.ok(bool(fxn.get("ok", false)), "nailer fires through the rig (reason=%s)" % str(fxn.get("reason", "")))
	await H.await_physics(self, 25)
	var nd: float = minf(float(H.stats_for(&"coil_nailer_2k1", 0).get("damage", 0)), bn)
	H.near(bn - _pool(nail_enf), nd, 0.5, "nailer via rig: Enforcer lost exactly the def damage (%.1f)" % nd)
	H.eq(_events, 1, "nailer via rig: damage_dealt exactly once")
	H.done(self)
