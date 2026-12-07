extends SceneTree
## ProjectileManager regression (worker C owns PM): enemy bolts still hurt players, player hooks (on_hit / cosmetic /
## on_impact / invisible) work, and legacy player projectiles emit damage_dealt exactly once.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_pm_regression.gd

const H := preload("res://tests/pve/weapons/_harness.gd")
const PM_PATH := "res://entities/projectiles/ProjectileManager.gd"

var _events: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _on_dmg(_a = null, _b = null, _c = null, _d = null, _e = null, _f = null) -> void:
	_events += 1


func _run() -> void:
	var bus: Node = root.get_node_or_null(^"EventBus")
	if bus != null and bus.has_signal(&"damage_dealt"):
		bus.connect(&"damage_dealt", _on_dmg)
	var w := H.build(self, {"rig": false, "wall_z": -40})
	var pm: Node = (load(PM_PATH) as Script).new()
	pm.name = "ProjectileManager"
	w.root.add_child(pm)
	await H.await_physics(self, 2)
	H.ok(pm.is_in_group(&"projectile_manager"), "PM registers in group projectile_manager")
	for m in [&"spawn_projectile", &"detonate_thermite"]:
		H.ok(pm.has_method(m), "enemy-facing API still present: %s" % m)

	var player: Node3D = w.player
	# --- 1) enemy bolt (is_player=false) still hurts the player through apply_damage, once.
	var shooter := H.spawn_dummy(w, Vector3(0, 0, -12), 1000.0, 0.0, {"name": "Shooter"})
	await H.await_physics(self, 2)
	_events = 0
	var from := Vector3(0, 0.9, -6)
	pm.spawn_projectile(from, (player.global_position + Vector3(0, 0.9, 0) - from).normalized(), 60.0, 12.0, shooter, false, &"plasma", {})
	await H.await_physics(self, 30)
	var hl: Array = player.get("hurt_log")
	H.eq(hl.size(), 1, "enemy bolt hits the player once")
	H.near(float((hl[0] as Dictionary).get("amount", 0)) if hl.size() > 0 else 0.0, 12.0, 0.01, "player takes 12")
	H.eq(String((hl[0] as Dictionary).get("type", "")) if hl.size() > 0 else "", "plasma", "bolt type plasma")
	H.eq(_events, 0, "enemy damage to a player is NOT a player damage_dealt")

	# --- 2) cosmetic player projectile: never damages, on_impact fires once.
	var d := H.spawn_dummy(w, Vector3(0, 0, -10), 100000.0, 0.0, {"name": "D", "weakpoint": true})
	await H.await_physics(self, 2)
	var impacts: Array = []
	var cb := func(pos: Vector3, normal: Vector3, target: Node, wp: bool) -> void:
		impacts.append({"pos": pos, "target": target, "wp": wp})
	var o := H.head_pos(w)
	_events = 0
	pm.spawn_projectile(o, H.dir_to(w, d), 180.0, 34.0, player, true, &"kinetic", {"cosmetic": true, "on_impact": cb})
	await H.await_physics(self, 20)
	H.eq(d.count(&"apply_damage"), 0, "cosmetic projectile deals no damage")
	H.eq(impacts.size(), 1, "cosmetic on_impact called once")
	H.ok(impacts.size() == 1 and (impacts[0] as Dictionary).get("target") == d, "on_impact reports the target hit")
	H.eq(_events, 0, "cosmetic: no damage_dealt")

	# --- 3) on_hit replaces PM damage: called once with weakpoint info, PM itself applies nothing.
	var hits: Array = []
	var on_hit := func(target: Node, hit_pos: Vector3, amount: float, info: Dictionary) -> void:
		hits.append({"target": target, "amount": amount, "info": info})
	var node: Node3D = pm.spawn_projectile(o, H.dir_to(w, d, true), 180.0, 34.0, player, true, &"kinetic",
			{"on_hit": on_hit, "invisible": true, "silent": true})
	H.ok(node != null and not node.visible, "invisible projectile node is hidden")
	await H.await_physics(self, 20)
	H.eq(hits.size(), 1, "on_hit called exactly once")
	H.eq(d.count(&"apply_damage"), 0, "PM applies no damage itself when on_hit is set")
	if hits.size() == 1:
		var h: Dictionary = hits[0]
		H.ok(h.get("target") == d, "on_hit target")
		H.near(float(h.get("amount", 0)), 34.0, 0.01, "on_hit amount = projectile damage")
		H.ok(bool((h.get("info", {}) as Dictionary).get("weakpoint", false)), "on_hit info.weakpoint true for a head hit")
		H.ok((h.get("info", {}) as Dictionary).get("wp_area", null) != null, "on_hit info.wp_area provided")
	H.eq(_events, 0, "PM emits nothing for on_hit shots (the ctx emits on deal)")

	# --- 4) legacy player projectile (no hooks): dummy takes 20 and damage_dealt fires once.
	var d2 := H.spawn_dummy(w, Vector3(5, 0, -10), 100000.0, 0.0, {"name": "D2"})
	await H.await_physics(self, 2)
	_events = 0
	pm.spawn_projectile(o, H.dir_to(w, d2), 120.0, 20.0, player, true, &"kinetic", {})
	await H.await_physics(self, 20)
	H.eq(d2.count(&"apply_damage"), 1, "legacy projectile hits once")
	H.near(d2.total_dealt(), 20.0, 0.01, "legacy projectile deals 20")
	H.eq(_events, 1, "legacy player projectile: damage_dealt exactly once")

	# --- 5) host authority: a client (non-server peer) never applies projectile damage.
	H.ok(pm.has_method(&"_has_damage_authority") and bool(pm.call(&"_has_damage_authority")), "offline peer has damage authority")

	H.done(self)
