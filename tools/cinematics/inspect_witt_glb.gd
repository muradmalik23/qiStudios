extends SceneTree
## Headless inspector: dumps the node tree of the Witt GLB (pivots / skeleton / meshes + AABB).
## Run: godot --headless --audio-driver Dummy --path . -s res://tools/cinematics/inspect_witt_glb.gd

const GLB := "res://assets/models/npc_professor_witt.glb"


func _init() -> void:
	print("exists=", ResourceLoader.exists(GLB), " import=", FileAccess.file_exists(GLB + ".import"))
	var res: Resource = load(GLB) if ResourceLoader.exists(GLB) else null
	if res is PackedScene:
		var n: Node = (res as PackedScene).instantiate()
		_dump(n, 0, Transform3D.IDENTITY)
		n.free()
	else:
		print("GLB not loadable: ", res)
	quit(0)


func _dump(n: Node, depth: int, parent_xf: Transform3D) -> void:
	var xf := parent_xf
	var extra := ""
	if n is Node3D:
		xf = parent_xf * (n as Node3D).transform
		extra = " pos=%s gpos=%s rot=%s" % [(n as Node3D).position, xf.origin, (n as Node3D).rotation_degrees]
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var aabb := (n as MeshInstance3D).mesh.get_aabb()
		extra += " aabb=%s surf=%d" % [xf * aabb, (n as MeshInstance3D).mesh.get_surface_count()]
		var m := (n as MeshInstance3D).mesh
		for s in m.get_surface_count():
			var mat := m.surface_get_material(s)
			if mat is StandardMaterial3D:
				extra += " mat%d=%s" % [s, (mat as StandardMaterial3D).albedo_color]
	if n is Skeleton3D:
		var sk := n as Skeleton3D
		extra += " bones=%d" % sk.get_bone_count()
		for b in sk.get_bone_count():
			print("  ".repeat(depth + 1), "bone ", b, " ", sk.get_bone_name(b), " parent=", sk.get_bone_parent(b))
	print("  ".repeat(depth), n.name, " [", n.get_class(), "]", extra)
	for c in n.get_children():
		_dump(c, depth + 1, xf)
