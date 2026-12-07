extends SceneTree
## Debug: inspect HeadMesh surfaces (material, vert count, AABB in head-pivot space) and mouth-line topology.

func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var scn: PackedScene = load("res://assets/models/npc_professor_witt.glb")
	var inst: Node3D = scn.instantiate()
	root.add_child(inst)
	var head: Node3D = inst.find_child("HeadPivot", true, false)
	var hm: MeshInstance3D = inst.find_child("HeadMesh", true, false)
	var xf: Transform3D = head.global_transform.affine_inverse() * hm.global_transform
	print("mesh class ", hm.mesh.get_class(), " blend shapes ", hm.mesh.get_blend_shape_count() if hm.mesh is ArrayMesh else -1)
	for s in hm.mesh.get_surface_count():
		var arr: Array = hm.mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		var mn := Vector3(1e9, 1e9, 1e9)
		var mx := -mn
		for v0 in verts:
			var v: Vector3 = xf * v0
			mn = mn.min(v)
			mx = mx.max(v)
		var mat: Material = hm.get_active_material(s)
		var fmt: int = hm.mesh.surface_get_format(s)
		print("surf %d mat=%s verts=%d tris=%d aabb_min=%s max=%s fmt=%d tangent=%s uv2=%s" % [s, mat.resource_name if mat else "null", verts.size(), idx.size() / 3, mn, mx, fmt, arr[Mesh.ARRAY_TANGENT] != null, arr[Mesh.ARRAY_TEX_UV2] != null])
		if s == 0 or verts.size() > 2000:
			# mouth line topology: count triangles near centerline that straddle y in [0.040, 0.050]
			var straddle := 0
			var near := 0
			for t in range(0, idx.size(), 3):
				var a: Vector3 = xf * verts[idx[t]]
				var b: Vector3 = xf * verts[idx[t + 1]]
				var c: Vector3 = xf * verts[idx[t + 2]]
				var cen := (a + b + c) / 3.0
				if absf(cen.x) < 0.02 and cen.z < -0.07 and cen.y > 0.02 and cen.y < 0.07:
					near += 1
					var ymin: float = minf(a.y, minf(b.y, c.y))
					var ymax: float = maxf(a.y, maxf(b.y, c.y))
					if ymax - ymin > 0.006:
						straddle += 1
			print("   mouth-region tris=%d tall(>6mm)=%d" % [near, straddle])
			# centreline z profile, finer
			var bins := {}
			for v0 in verts:
				var v: Vector3 = xf * v0
				if absf(v.x) < 0.004 and v.y > -0.01 and v.y < 0.1 and v.z < -0.05:
					var bkey := int(floor(v.y / 0.002))
					if not bins.has(bkey) or v.z < bins[bkey]:
						bins[bkey] = v.z
			var ks := bins.keys()
			ks.sort()
			var line := ""
			for k in ks:
				line += "%.3f:%.3f  " % [k * 0.002, bins[k]]
			print("   profile ", line)
	quit(0)
