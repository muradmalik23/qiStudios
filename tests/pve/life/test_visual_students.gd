extends SceneTree
## Headless test for procedural students (life team, NPC visuals slice).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/life/test_visual_students.gd

const SA := preload("res://entities/npcs/visual/StudentAppearance.gd")
const RIG := preload("res://entities/npcs/visual/StudentRig.gd")

var _fails := 0


func _initialize() -> void:
	call_deferred("_run")


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	var tops := {}
	var skins := {}
	var hairs := {}
	var pants := {}
	var accs := {}
	var mounts := {}
	var heights := []
	var max_tris := 0
	var max_tris_seed := -1
	var min_tris := 1 << 30
	var anim_ok := true
	var feet_ok := true
	var nan_ok := true
	var structure_ok := true
	var mat_ok := true
	var deterministic := true
	var builds := {}
	var girth_heavy := INF
	var girth_slim := -INF
	var sit_ok := true
	var ground_ok := true
	var sit_seats := []
	var sit_hips := []
	var mat := SA.shared_material()
	var holder := Node3D.new()
	root.add_child(holder)
	for i in 50:
		var seed := 1000 + i * 37
		var p := SA.random_profile(seed)
		var p2 := SA.random_profile(seed)
		if str(p) != str(p2):
			deterministic = false
		tops[p["top"]] = true
		skins[(p["skin"] as Color).to_html(false)] = true
		hairs[p["hair_style"]] = true
		pants[p["pants"]] = true
		accs[p["accessory"]] = true
		mounts[p["mount"]] = true
		heights.append(float(p["height"]))
		var st: Node3D = SA.build_student(p)
		holder.add_child(st)
		var tris := SA.count_tris(st)
		if tris > max_tris:
			max_tris = tris
			max_tris_seed = seed
		min_tris = mini(min_tris, tris)
		var sk := st.get_node_or_null("Skeleton") as Skeleton3D
		var body := st.get_node_or_null("Skeleton/Body") as MeshInstance3D
		if sk == null or body == null or not st.has_method("set_anim") or not st.has_method("tick"):
			structure_ok = false
			continue
		if body.mesh.surface_get_material(0) != mat:
			mat_ok = false
		var mount := st.get_node_or_null("Mount")
		if mount != null:
			for mi in mount.find_children("*", "MeshInstance3D", true, false):
				if (mi as MeshInstance3D).mesh.surface_get_material(0) != mat:
					mat_ok = false
		# feet at y=0: lowest vertex of the rest mesh
		var arr := body.mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var miny := INF
		var minz := INF
		var maxz := -INF
		for v in vs:
			miny = minf(miny, v.y)
		if absf(miny) > 0.01:
			feet_ok = false
			print("  feet y=", miny, " seed ", seed)
		# deformed-mesh contact checks for the new sit / lie states and ground clearance of the rest
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var dims: Dictionary = st.dims
		var J: PackedVector3Array = dims["joints"]
		var bstride := bones.size() / maxi(1, vs.size())
		for state2 in RIG.STATES:
			if String(state2).begins_with("ride_"):
				continue
			for tt2 in [0.0, 3.7]:
				var pose: Dictionary = RIG.pose_for(state2, 1.0, tt2, 1.4, dims, p)
				var g := RIG.fk(pose, dims)
				var lo := INF
				var seat := INF
				for vi in vs.size():
					var bi2: int = bones[vi * bstride]
					if bi2 == RIG.B_PHONE:
						continue
					var w: Vector3 = (g[bi2] as Transform3D) * (vs[vi] - J[bi2])
					lo = minf(lo, w.y)
					if (bi2 == RIG.B_HIPS or bi2 == RIG.B_TH_L or bi2 == RIG.B_TH_R) and w.z > -0.12:
						seat = minf(seat, w.y)
				if state2 == &"sit_bench":
					sit_seats.append(seat)
					sit_hips.append((g[RIG.B_HIPS] as Transform3D).origin.y)
					if absf(seat - 0.45) > 0.05:
						sit_ok = false
						print("  sit_bench seat contact y=%.3f seed %d build %s" % [seat, seed, p["build"]])
				elif state2 == &"sit_ground" or state2 == &"lie_lawn":
					if absf(lo) > 0.06:
						ground_ok = false
						print("  %s lowest y=%.3f seed %d" % [state2, lo, seed])
				elif lo < -0.07 or lo > 0.13:
					ground_ok = false
					print("  %s lowest y=%.3f seed %d" % [state2, lo, seed])
		builds[p.get("build", "?")] = true
		if String(p.get("build", "")) == "heavy":
			girth_heavy = minf(girth_heavy, float(p["girth"]))
		elif String(p.get("build", "")) == "slim":
			girth_slim = maxf(girth_slim, float(p["girth"]))
		for state in RIG.STATES:
			st.set_anim(state, 1.6 if state != &"run" else 4.0)
			for f in 8:
				st.tick(1.0 / 30.0)
			for bi in sk.get_bone_count():
				var q := sk.get_bone_pose_rotation(bi)
				var pp := sk.get_bone_pose_position(bi)
				if not (q.is_finite() and pp.is_finite()) or not q.is_normalized():
					nan_ok = false
					print("  bad pose seed ", seed, " state ", state, " bone ", bi)
		if st.state != RIG.STATES[RIG.STATES.size() - 1]:
			anim_ok = false
		st.set_anim(&"not_a_state", 1.0)
		st.tick(0.016)
		if st.state != &"idle":
			anim_ok = false
		# mount visibility follows ride state
		if mount != null:
			st.set_anim(st.get_ride_state(), 4.0)
			st.tick(0.016)
			if not (mount as Node3D).visible:
				anim_ok = false
			st.set_anim(&"walk", 1.3)
			if (mount as Node3D).visible:
				anim_ok = false
	holder.queue_free()

	_check(deterministic, "random_profile is deterministic per seed")
	_check(structure_ok, "build_student returns rig root with Skeleton/Body + set_anim/tick")
	_check(mat_ok, "all student + mount meshes use the single shared_material()")
	_check(tops.size() >= 5, "top variety: %d types %s" % [tops.size(), tops.keys()])
	_check(skins.size() >= 8, "skin variety: %d tones" % skins.size())
	_check(hairs.size() >= 6, "hair variety: %d styles %s" % [hairs.size(), hairs.keys()])
	_check(pants.size() >= 4, "pants variety: %d %s" % [pants.size(), pants.keys()])
	_check(accs.size() >= 5, "accessory variety: %d %s" % [accs.size(), accs.keys()])
	_check(mounts.size() >= 3, "mount variety: %s" % [mounts.keys()])
	heights.sort()
	_check(float(heights[heights.size() - 1]) - float(heights[0]) > 0.3, "height range %.2f..%.2f m" % [heights[0], heights[heights.size() - 1]])
	_check(builds.size() == 4, "build variety: %s" % [builds.keys()])
	_check(girth_heavy > girth_slim + 0.15, "heavy builds clearly wider than slim (girth heavy>=%.2f, slim<=%.2f)" % [girth_heavy, girth_slim])
	sit_seats.sort()
	sit_hips.sort()
	_check(sit_ok and not sit_seats.is_empty(), "sit_bench seat contact (lowest buttock/thigh point) %.3f..%.3f m, target 0.45 +- 0.05; hip joint %.3f..%.3f m" % [sit_seats[0], sit_seats[sit_seats.size() - 1], sit_hips[0], sit_hips[sit_hips.size() - 1]])
	_check(ground_ok, "sit_ground / lie_lawn rest on the ground (lowest |y| <= 0.06); other non-ride states keep the lowest point in -0.07..0.13")
	_check(max_tris <= 3000, "near rig tri budget: max %d (seed %d), min %d (<= 3000)" % [max_tris, max_tris_seed, min_tris])
	_check(feet_ok, "feet at y=0 in rest mesh")
	_check(nan_ok, "all %d anim states produce finite normalized bone poses" % RIG.STATES.size())
	_check(anim_ok, "set_anim state switching / unknown-state fallback / mount visibility")

	var lod_ok := true
	var lod_max := 0
	for v in SA.LOD_VARIANTS:
		for f in SA.LOD_FRAMES:
			var m: ArrayMesh = SA.build_lod_mesh(v, f)
			if m == null or m.get_surface_count() != 1:
				lod_ok = false
				continue
			var a := m.surface_get_arrays(0)
			var tri := (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			lod_max = maxi(lod_max, tri)
			if a[Mesh.ARRAY_COLOR] == null or (a[Mesh.ARRAY_COLOR] as PackedColorArray).size() == 0:
				lod_ok = false
			if m.surface_get_material(0) != mat:
				lod_ok = false
	_check(lod_ok, "build_lod_mesh: %d variants x %d frames (walk A/B, sit_bench, sit_ground, lie), vertex colours, shared material" % [SA.LOD_VARIANTS, SA.LOD_FRAMES])
	_check(lod_max <= 400, "LOD tri budget: max %d (<= 400)" % lod_max)
	_check(SA.build_lod_mesh(3, 0) == SA.build_lod_mesh(3, 0), "LOD meshes are cached/shared")
	var a0 := SA.build_lod_mesh(0, 0).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var a1 := SA.build_lod_mesh(0, 1).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
	_check(a0.size() == a1.size() and a0 != a1, "LOD frames 0/1 differ (walk flipbook)")
	var used := {}
	var range_ok := true
	for i in 200:
		var vv := SA.lod_variant_for_profile(SA.random_profile(i))
		if vv < 0 or vv >= SA.LOD_VARIANTS:
			range_ok = false
		used[vv] = true
	_check(range_ok and used.size() >= 6, "lod_variant_for_profile in range, %d/%d variants used over 200 profiles" % [used.size(), SA.LOD_VARIANTS])
	var m3 := SA.shared_material() as StandardMaterial3D
	_check(m3 != null and m3.vertex_color_use_as_albedo and absf(m3.roughness - 0.8) < 0.01, "shared_material is vertex-colour StandardMaterial3D, roughness 0.8")

	# build-time perf: 24 rigs
	var tb := Time.get_ticks_usec()
	var tmp := []
	for i in 24:
		tmp.append(SA.build_student(SA.random_profile(5000 + i)))
	var build_ms := (Time.get_ticks_usec() - tb) / 1000.0
	var tt := Time.get_ticks_usec()
	for k in 30:
		for st2 in tmp:
			(st2 as Node3D).set_anim(&"walk", 1.4)
			st2.tick(1.0 / 60.0)
	var tick_us := (Time.get_ticks_usec() - tt) / 30.0
	for st3 in tmp:
		(st3 as Node).free()
	print("INFO: build 24 rigs %.1f ms (%.2f ms each); tick 24 rigs %.0f us/frame" % [build_ms, build_ms / 24.0, tick_us])
	_check(tick_us < 4000.0, "tick cost for 24 rigs < 4 ms/frame (%.0f us)" % tick_us)
	print("INFO: total test time %d ms" % (Time.get_ticks_msec() - t0))
	if _fails == 0:
		print("ALL PASS")
	else:
		print("FAILURES: %d" % _fails)
	quit(1 if _fails > 0 else 0)
