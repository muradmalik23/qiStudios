extends SceneTree
## terrain: Bell Tower stairwell hole (docs/pve/requests/map_to_terrain_belltower_hole.md).
##  A) terrain only + the hole polygon: Jolt honours HeightMapShape3D NaN holes (rays inside miss), terrain intact
##     just outside, extent of the removed collision region reported.
##  B) real terrain + BellTowerHero (meta auto-registration) + InteriorBellTowerAnvil T2 + landmarks-a apron:
##     route down the entrance stair has floors/steps/headroom, ring around the tower has no fall-through gap.
## Prints RESULT: PASS/FAIL.

const TerrainData := preload("res://procgen/terrain/TerrainData.gd")
const TerrainStreamer := preload("res://procgen/terrain/TerrainStreamer.gd")
const FOOT := [[3.81, 0.26], [-0.26, 3.8], [-3.81, -0.26], [0.26, -3.8]]
const HOLE_FALLBACK := [Vector2(2.335, 1.085), Vector2(0.749, 2.463), Vector2(-2.335, -1.085), Vector2(-0.749, -2.463)]
const PORTAL_W := Vector3(1.78, 0.08, 2.03)
const PORTAL_N := Vector3(0.657, 0.0, 0.754)

var _fails := 0


func _check(c: bool, label: String) -> void:
	if not c:
		_fails += 1
		print("FAIL: ", label)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	if not TerrainData.ensure_loaded():
		print("FAIL: no terrain data")
		quit(1)
		return
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var terrain: Node3D = TerrainStreamer.build(world)
	world.add_child(terrain)
	await process_frame
	var hole := PackedVector2Array(HOLE_FALLBACK)
	TerrainStreamer.register_hole(hole)
	TerrainStreamer.prime(terrain, Vector3(0.0, TerrainData.height_at(0.0, 0.0), 0.0))
	for i in 4:
		await physics_frame
	var ss := root.get_world_3d().direct_space_state

	# ---- A) collision hole (terrain only in the world)
	var inside_miss := 0
	var inside_n := 0
	var max_r := 0.0
	var outside_bad := 0
	for gz in range(-40, 41):
		for gx in range(-40, 41):
			var x := float(gx) * 0.25
			var z := float(gz) * 0.25
			var ty := TerrainData.height_at(x, z)
			var h := _ray(ss, Vector3(x, ty + 5.0, z), Vector3(x, ty - 5.0, z))
			var in_poly := Geometry2D.is_point_in_polygon(Vector2(x, z), hole)
			if in_poly:
				inside_n += 1
				if h.is_empty():
					inside_miss += 1
			if h.is_empty():
				max_r = maxf(max_r, Vector2(x, z).length())
			elif absf((h.position as Vector3).y - ty) > 0.05:
				outside_bad += 1
	print("INFO: A inside-polygon rays %d, missing terrain %d; removed region max r = %.2f m; off-surface hits %d"
		% [inside_n, inside_miss, max_r, outside_bad])
	_check(inside_n > 0 and inside_miss == inside_n, "terrain collision still present inside the hole polygon (Jolt NaN holes?)")
	_check(max_r < 6.0, "removed collision region too large (%.2f m)" % max_r)
	_check(outside_bad == 0, "terrain hits off the height field near the hole")
	# far from the hole the terrain is untouched
	for p in [Vector2(12.0, 0.0), Vector2(-9.0, 7.0), Vector2(0.0, -10.0)]:
		var ty2 := TerrainData.height_at(p.x, p.y)
		var h2 := _ray(ss, Vector3(p.x, ty2 + 5.0, p.y), Vector3(p.x, ty2 - 5.0, p.y))
		_check(not h2.is_empty() and absf((h2.position as Vector3).y - ty2) < 0.05, "terrain missing at %s" % str(p))
	var mat_ok := false
	for c in terrain.find_child("Patches", false, false).get_children():
		var mi := c as MeshInstance3D
		if mi != null and mi.material_override != null and (mi.material_override as ShaderMaterial).shader.code.contains("#define TERRAIN_HOLES"):
			var aabb := Rect2(mi.position.x, mi.position.z, 64.0 * mi.scale.x, 64.0 * mi.scale.x)
			if aabb.has_point(Vector2.ZERO):
				mat_ok = true
	_check(mat_ok, "patch over the hole does not use the TERRAIN_HOLES material")

	# ---- B) tower + interior on the real terrain
	var mm := TerrainData.min_max_under_polygon(PackedVector2Array([Vector2(3.81, 0.26), Vector2(-0.26, 3.8), Vector2(-3.81, -0.26), Vector2(0.26, -3.8)]))
	var base_y: float = mm.y
	print("INFO: ground under tower min %.2f max %.2f" % [mm.x, mm.y])
	var bt: Script = load("res://procgen/BellTowerBuilder.gd")
	var tower: Node3D = bt.call("build", {"id": "way/301837711", "footprint_xz": FOOT, "height_m": 48.8,
		"base_y": base_y, "ground_min_y": mm.x, "ground_max_y": mm.y})
	world.add_child(tower)
	print("INFO: tower meta ", tower.get_meta(&"terrain_hole_xz", null), " holes registered ", TerrainStreamer.get_holes().size())
	_check(tower.has_meta(&"terrain_hole_xz") and TerrainStreamer.get_holes().size() >= 2, "tower hole meta not auto-registered")
	var ia: Script = load("res://procgen/interiors/InteriorBellTowerAnvil.gd")
	var interior: Node3D = ia.call("build_interior", 2, &"standalone")
	var zax := PORTAL_N.normalized()
	var xax := Vector3.UP.cross(zax).normalized()
	var dy := base_y - 0.08
	var ixf := Transform3D(Basis(xax, Vector3.UP, zax), PORTAL_W + Vector3(0.0, dy, 0.0) - zax * 6.0)
	interior.transform = ixf
	world.add_child(interior)
	for i in 6:
		await physics_frame
	var path: Array[Vector3] = []
	for i in range(0, 17):
		path.append(Vector3(0.0, 0.0, 7.0 - 0.5 * float(i)))
	for i in range(0, 15):
		path.append(Vector3(0.0, 0.0, -2.0 - 1.0 * float(i)))
	var prev_y := base_y
	var lowest := base_y
	for lp in path:
		var wp: Vector3 = ixf * lp
		var hit := _ray(ss, Vector3(wp.x, prev_y + 1.6, wp.z), Vector3(wp.x, prev_y - 3.0, wp.z))
		if hit.is_empty():
			_check(false, "no floor at local %s" % str(lp))
			continue
		var fy: float = (hit.position as Vector3).y
		var up := _ray(ss, Vector3(wp.x, fy + 0.05, wp.z), Vector3(wp.x, fy + 6.0, wp.z))
		var head: float = ((up.position as Vector3).y - fy) if not up.is_empty() else 99.0
		print("ROUTE local z=%6.2f floor_y=%7.2f step=%5.2f head=%5.2f" % [lp.z, fy, fy - prev_y, head])
		_check(absf(fy - prev_y) < 0.75, "step too big at local %s (%.2f)" % [str(lp), fy - prev_y])
		_check(head > 2.0, "headroom %.2f at local %s" % [head, str(lp)])
		lowest = minf(lowest, fy)
		prev_y = fy
	_check(lowest < base_y - 3.0, "route never descends below grade (terrain still floors the stairwell?) lowest %.2f" % lowest)
	# ring around the tower: something walkable everywhere (terrain or apron), close to grade
	var gaps := 0
	for ri in range(0, 9):
		var r := 3.9 + 0.5 * float(ri)
		for ai in range(0, 72):
			var a := TAU * float(ai) / 72.0
			var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
			var ty3 := TerrainData.height_at(p.x, p.z)
			var h3 := _ray(ss, Vector3(p.x, ty3 + 1.0, p.z), Vector3(p.x, ty3 - 1.0, p.z))
			if h3.is_empty():
				gaps += 1
				if gaps <= 8:
					print("GAP at r=%.1f a=%.0f (%.2f, %.2f)" % [r, rad_to_deg(a), p.x, p.z])
	print("INFO: ring r 3.9..7.9 gaps %d" % gaps)
	_check(gaps == 0, "fall-through gaps around the tower")
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)


func _ray(ss: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.collide_with_areas = false
	q.hit_back_faces = false
	return ss.intersect_ray(q)
