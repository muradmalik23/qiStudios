extends SceneTree
## OperatorCharacter API surface: methods, variants, idempotent build, cosmetics, shadow-only,
## every-frame-safe fire/reload hooks, far-LOD weapon parenting.

const OC := preload("res://entities/characters/OperatorCharacter.gd")
const VF := preload("res://entities/weapons/viewmodels/ViewmodelFactory.gd")
const DT := 1.0 / 60.0

var _fails := 0


func _check(ok: bool, what: String) -> void:
	if ok:
		print("PASS: ", what)
	else:
		print("FAIL: ", what)
		_fails += 1


func _initialize() -> void:
	await process_frame
	var methods := ["build", "set_cosmetics", "get_variant_count", "set_motion", "set_aim", "set_life",
		"set_reviving", "set_seated", "set_weapon_model", "play_fire", "play_reload", "play_switch",
		"play_hit", "play_jump", "play_land", "play_pose", "get_head_position", "get_muzzle_world_position",
		"get_hand_node", "set_lod_bias", "set_shadow", "advance", "set_auto_advance", "set_shadow_only",
		"set_far_lod", "get_head_top_height"]
	var c: Node3D = OC.new()
	root.add_child(c)
	var missing: Array[String] = []
	for m: String in methods:
		if not c.has_method(m):
			missing.append(m)
	_check(missing.is_empty(), "API methods present %s" % [missing])
	_check(OC.get_variant_count() == 5, "get_variant_count() == 5")
	c.set_auto_advance(false)
	for v in 5:
		c.build(v, OC.PALETTE[v])
		c.advance(DT)
		_check(c.get_skeleton() != null and c.get_skeleton().get_bone_count() >= 53, "variant %d builds a UAL skeleton" % v)
	var body: Skeleton3D = c.get_skeleton()
	c.build(4, Color.RED)
	_check(c.get_skeleton() == body, "build() with the same variant is idempotent (no rebuild)")
	c.build(0, OC.PALETTE[0])
	c.set_weapon_model(VF.build_world_model(&"zucrow_carbine"), &"zucrow_carbine")
	for i in 10:
		c.advance(DT)
	var head: Vector3 = c.get_head_position()
	_check(head.y > 1.4 and head.y < 1.85, "head position plausible (%.2f)" % head.y)
	var mz: Vector3 = c.get_muzzle_world_position()
	_check(mz.is_finite() and mz.y > 1.0 and mz.z < -0.3, "muzzle in front of the chest %s" % mz)
	_check(c.get_hand_node(true) is BoneAttachment3D and c.get_hand_node(false) is BoneAttachment3D, "hand nodes are BoneAttachment3D")
	# Cosmetics: helmet none hides every cos_helmet_* mesh.
	c.set_cosmetics({"helmet": "none"})
	var helm_vis := 0
	var helm_n := 0
	for m in c.find_children("cos_helmet_*", "MeshInstance3D", true, false):
		helm_n += 1
		if (m as MeshInstance3D).visible:
			helm_vis += 1
	_check(helm_n == 0 or helm_vis == 0, "helmet=none hides cos_helmet meshes (%d/%d visible)" % [helm_vis, helm_n])
	c.set_cosmetics({})
	# Shadow-only (first-person owner).
	c.set_shadow_only(true)
	c.advance(DT)
	var bad := 0
	for g in c.find_children("*", "GeometryInstance3D", true, false):
		if (g as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			bad += 1
	_check(bad == 0, "set_shadow_only(true): every mesh incl. weapon is SHADOWS_ONLY (%d not)" % bad)
	c.set_shadow(true)
	c.set_shadow(false)
	bad = 0
	for g in c.find_children("*", "GeometryInstance3D", true, false):
		if (g as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY:
			bad += 1
	_check(bad == 0, "set_shadow() does not override shadow-only")
	c.set_shadow_only(false)
	c.set_shadow(true)
	# Fire every frame for 2 s: bounded recoil, no NaN.
	var piv0: Vector3 = c.get_weapon_pivot().position
	var maxd := 0.0
	for i in 120:
		c.play_fire(1.0)
		c.advance(DT)
		maxd = maxf(maxd, c.get_weapon_pivot().position.distance_to(piv0))
	_check(is_finite(maxd) and maxd < 0.2, "play_fire every frame stays bounded (max pivot drift %.3f m)" % maxd)
	# Reload idempotent.
	c.play_reload(2.0)
	for i in 30:
		c.advance(DT)
	var r0: float = c.get("_reload_t")
	c.play_reload(2.0)
	_check(is_equal_approx(float(c.get("_reload_t")), r0) and r0 > 0.2, "play_reload while reloading is ignored")
	for i in 150:
		c.advance(DT)
	_check(float(c.get("_reload_t")) < 0.0, "reload gesture finishes")
	# Switch: model swap deferred to the mid-point.
	var old_w: Node3D = c.get("_weapon")
	c.play_switch()
	c.set_weapon_model(VF.build_world_model(&"slide_rule_sidearm"), &"slide_rule_sidearm")
	_check(c.get("_weapon") == old_w, "switch defers the model swap")
	for i in 40:
		c.advance(DT)
	_check(c.get_weapon_class() == &"pistol", "switch completes with the new weapon class")
	# Far LOD.
	c.set_far_lod(true)
	c.advance(DT)
	var w: Node3D = c.get("_weapon")
	_check(w.get_parent() == c.get_hand_node(true), "far LOD parents the weapon to the right hand")
	c.set_far_lod(false)
	c.advance(DT)
	_check(w.get_parent() == c.get_weapon_pivot(), "near LOD returns the weapon to the pivot")
	# Poses.
	for p in [&"idle", &"look_up", &"draw_weapon", &"lobby_idle", &"lobby_ready", &"lobby_inspect"]:
		c.play_pose(p)
		for i in 20:
			c.advance(DT)
		_check(c.get_mode() == OC.MODE_POSE, "play_pose(%s) enters pose mode" % p)
	c.queue_free()
	await process_frame
	quit(1 if _fails > 0 else 0)
