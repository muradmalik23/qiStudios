extends SceneTree
## Debug: dump Witt head centerline profile + positions of non-GLB nodes.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var w: Node3D = load("res://gameplay/cinematics/WittActor.gd").new()
	root.add_child(w)
	w.build()
	var head: Node3D = w.find_child("HeadPivot", true, false)
	print("HeadPivot global ", head.global_position)
	var inv: Transform3D = head.global_transform.affine_inverse()
	var bins := {}
	for mi: Node in head.find_children("*", "MeshInstance3D", true, false):
		if String(mi.get_path()).contains("FaceRig"):
			continue
		var m := mi as MeshInstance3D
		var xf: Transform3D = inv * m.global_transform
		for s in m.mesh.get_surface_count():
			var verts: PackedVector3Array = m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for v0 in verts:
				var v: Vector3 = xf * v0
				if absf(v.x) < 0.006:
					var b := int(floor(v.y / 0.004))
					if not bins.has(b) or v.z < bins[b]:
						bins[b] = v.z
		print("mesh ", m.name, " surfaces ", m.mesh.get_surface_count())
	var keys := bins.keys()
	keys.sort()
	for b in keys:
		print("y=%.3f  zmin=%.4f" % [b * 0.004, bins[b]])
	for n: Node in w.find_children("*", "MeshInstance3D", true, false):
		var p := String(n.get_path())
		if not p.contains("HeadMesh") and not p.contains("TorsoMesh") and not p.contains("LegsMesh") and not p.contains("Arm"):
			print("node ", w.get_path_to(n), " g=", (n as Node3D).global_position, " vis=", (n as Node3D).is_visible_in_tree())
	quit(0)
