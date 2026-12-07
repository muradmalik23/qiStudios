extends SceneTree
## Smoke test for EnemyMeshKit: meshes build, are cached, normals face outward,
## materials cache, decals/eyes/damage rig construct and toggle.

const Kit := preload("res://entities/enemies/EnemyMeshKit.gd")

var _fails: Array[String] = []


func _check(cond: bool, msg: String) -> void:
	if not cond:
		_fails.append(msg)
		print("FAIL: ", msg)


func _outward_ok(m: ArrayMesh) -> bool:
	# every triangle's (clockwise-front) winding must agree with its normal and point away from centre
	var arr := m.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	for i in range(0, v.size(), 3):
		var face := (v[i + 1] - v[i]).cross(v[i + 2] - v[i])
		var nn := n[i] + n[i + 1] + n[i + 2]
		if face.dot(nn) > 0.0:
			return false
		var cen := (v[i] + v[i + 1] + v[i + 2]) / 3.0
		if nn.dot(cen) < -0.0001:
			return false
	return true


func _init() -> void:
	var b := Kit.bevel_box(Vector3(1, 0.5, 2), 0.05)
	_check(b != null and b.get_surface_count() == 1, "bevel_box builds")
	_check(Kit.bevel_box(Vector3(1, 0.5, 2), 0.05) == b, "bevel_box cached")
	_check(b.get_aabb().size.is_equal_approx(Vector3(1, 0.5, 2)), "bevel_box size %s" % b.get_aabb().size)
	_check(_outward_ok(b), "bevel_box winding/normals outward")
	_check(b.surface_get_array_len(0) == (6 * 2 + 12 * 2 + 8) * 3, "bevel_box tri count")
	var c := Kit.bevel_cyl(0.3, 0.4, 12, 0.03)
	_check(_outward_ok(c), "bevel_cyl winding/normals outward")
	_check(c.get_aabb().size.is_equal_approx(Vector3(0.6, 0.4, 0.6)) or c.get_aabb().size.y > 0.39, "bevel_cyl size")
	var mb := Kit.bevel_boxes([[Vector3(1, 1, 1), Vector3.ZERO, 0.05], [Vector3(0.2, 0.2, 0.2), Vector3(0, 0.7, 0), 0.02]], "t")
	_check(mb.get_surface_count() == 1, "bevel_boxes one surface")
	var paint := Kit.mat_paint(Color(0.8, 0.2, 0.1), 0.45, 0.3, true)
	_check(paint == Kit.mat_paint(Color(0.8, 0.2, 0.1), 0.45, 0.3, true), "mat_paint cached")
	_check(paint.clearcoat_enabled and paint.albedo_texture != null, "paint clearcoat+noise")
	var tb := Kit.trim_box(Vector3(1, 1, 1), 0.05, paint, Kit.mat_groove(), 2, 1)
	_check(tb.get_surface_count() == 2 and tb.surface_get_material(1) == Kit.mat_groove(), "trim_box surfaces")
	_check(Kit.mat_gunmetal().metallic >= 0.85, "gunmetal metallic")
	_check(Kit.mat_emissive(Color.RED, 3.0).emission_energy_multiplier == 3.0, "emissive energy")
	_check(Kit.mat_glass_visor().transparency != BaseMaterial3D.TRANSPARENCY_DISABLED, "visor transparent")
	for p in ["hazard", "chevron", "vent", "barcode", "stripe", "warning", "grid"]:
		_check(Kit.mat_decal(p).albedo_texture != null, "decal " + p)
	var root := Node3D.new()
	get_root().add_child(root)
	Kit.box(root, Vector3(1, 1, 1), paint, Vector3(0, 1, 0))
	Kit.decal(root, "hazard", Vector2(0.3, 0.1), Vector3(0, 1, 0.51))
	Kit.decal_text(root, "PURDUE PARKING", Vector3(0, 1.2, 0.51))
	var eyes := Kit.add_eyes(root, [Vector3(-0.1, 1.3, -0.5), Vector3(0.1, 1.3, -0.5)], Color(1, 0.3, 0.1))
	_check(eyes.size() == 2, "two eyes")
	var lights := 0
	for ch in root.get_children():
		if ch is OmniLight3D:
			lights += 1
	_check(lights == 1, "one eye light per unit")
	var rig := Kit.add_damage_rig(root, 1.0)
	var smoke := rig.get_node("Smoke") as GPUParticles3D
	var sparks := rig.get_node("Sparks") as GPUParticles3D
	_check(not smoke.emitting and not sparks.emitting and not smoke.visible, "rig hidden at 0")
	Kit.set_damage_level(rig, 1)
	_check(smoke.emitting and not sparks.emitting, "level 1 smoke only")
	Kit.set_damage_level(rig, 2)
	_check(smoke.emitting and sparks.emitting, "level 2 smoke+sparks")
	Kit.set_damage_level(rig, 0)
	_check(not smoke.emitting and not sparks.emitting, "level 0 off")
	_check(Kit.damage_level_for_ratio(0.9) == 0 and Kit.damage_level_for_ratio(0.5) == 1 and Kit.damage_level_for_ratio(0.1) == 2, "ratio map")
	root.queue_free()
	print("RESULT ", "PASS" if _fails.is_empty() else "FAIL")
	quit(0 if _fails.is_empty() else 1)
