extends SceneTree
## Debug helper: which bone owns the lowest deformed vertex per state.
const SA := preload("res://entities/npcs/visual/StudentAppearance.gd")
const RIG := preload("res://entities/npcs/visual/StudentRig.gd")


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for seed in [1555, 1629, 1000, 1037, 1481, 1074]:
		var p := SA.random_profile(seed)
		var st: Node3D = SA.build_student(p)
		var body := st.get_node("Skeleton/Body") as MeshInstance3D
		var arr := body.mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var bstride := bones.size() / vs.size()
		var dims: Dictionary = st.dims
		var J: PackedVector3Array = dims["joints"]
		for state in [&"sit_ground", &"lie_lawn"]:
			var pose: Dictionary = RIG.pose_for(state, 1.0, 0.0, 1.4, dims, p)
			var g := RIG.fk(pose, dims)
			var lo := INF
			var lob := -1
			var lop := Vector3.ZERO
			for vi in vs.size():
				var b: int = bones[vi * bstride]
				if b == RIG.B_PHONE:
					continue
				var w: Vector3 = (g[b] as Transform3D) * (vs[vi] - J[b])
				if w.y < lo:
					lo = w.y
					lob = b
					lop = w
			var jp := []
			for b2 in [RIG.B_HIPS, RIG.B_SH_L, RIG.B_SH_R, RIG.B_FA_L, RIG.B_FA_R, RIG.B_HEAD]:
				jp.append(str((g[b2] as Transform3D).origin.snapped(Vector3.ONE * 0.01)))
			print("DBG seed %d %s backpack=%s lowest %.3f bone %s at %s | hips,shL,shR,faL,faR,head %s" % [seed, state, p["backpack"], lo, RIG.BONE_NAMES[lob], lop.snapped(Vector3.ONE * 0.01), " ".join(jp)])
		st.free()
	quit(0)
