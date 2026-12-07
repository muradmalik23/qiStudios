extends SceneTree
## landmarks-a: Bell Tower entrance route sanity (tower + aligned InteriorBellTowerAnvil T2, no terrain).
## Down-rays along the entrance stair / gallery / alcove: floor present + headroom; ring of rays around the tower:
## nothing at grade taller than the plinth/apron. Prints RESULT: PASS/FAIL.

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
	var bt: Script = load("res://procgen/BellTowerBuilder.gd")
	var tower: Node3D = bt.call("build", {"id": "way/301837711", "footprint_xz": [[3.81, 0.26], [-0.26, 3.8], [-3.81, -0.26], [0.26, -3.8]],
		"height_m": 48.8, "base_y": 0.08, "ground_min_y": 0.08, "ground_max_y": 0.08})
	root.add_child(tower)
	var ia: Script = load("res://procgen/interiors/InteriorBellTowerAnvil.gd")
	var interior: Node3D = ia.call("build_interior", 2, &"standalone")
	var z := PORTAL_N.normalized()
	var x := Vector3.UP.cross(z).normalized()
	var ixf := Transform3D(Basis(x, Vector3.UP, z), PORTAL_W - z * 6.0)
	interior.transform = ixf
	root.add_child(interior)
	print("INFO: hole meta ", tower.get_meta(&"terrain_hole_xz", null))
	for i in range(4):
		await physics_frame
	var ss := root.get_world_3d().direct_space_state
	# 1) entrance route (interior-local z from outside the door down the stair into the gallery and alcove)
	var min_head := 99.0
	var path: Array[Vector3] = []
	for i in range(0, 17):
		path.append(Vector3(0.0, 0.0, 7.0 - 0.5 * float(i)))     # z 7.0 .. -1.0 (door, threshold, stair)
	for i in range(0, 15):
		path.append(Vector3(0.0, 0.0, -2.0 - 1.0 * float(i)))    # gallery to z -16
	path.append(Vector3(-2.5, 0.0, -18.5))                        # alcove
	path.append(Vector3(-1.5, 0.0, -18.5))
	for i in range(0, 5):
		path.append(Vector3(-2.5, 0.0, -19.5 - 0.75 * float(i)))  # alcove -> shaft top landing
	var prev_y := 0.08
	for lp in path:
		var wp: Vector3 = ixf * lp
		var hit := _ray(ss, Vector3(wp.x, prev_y + 1.6, wp.z), Vector3(wp.x, prev_y - 3.0, wp.z))
		if hit.is_empty():
			_check(false, "no floor at local %s" % str(lp))
			continue
		var fy: float = (hit.position as Vector3).y
		var up := _ray(ss, Vector3(wp.x, fy + 0.05, wp.z), Vector3(wp.x, fy + 6.0, wp.z))
		var head: float = ((up.position as Vector3).y - fy) if not up.is_empty() else 99.0
		min_head = minf(min_head, head)
		print("ROUTE local z=%6.2f x=%5.2f floor_y=%6.2f step=%5.2f head=%5.2f" % [lp.z, lp.x, fy, fy - prev_y, head])
		_check(absf(fy - prev_y) < 0.75, "step too big at local %s (%.2f)" % [str(lp), fy - prev_y])
		_check(head > 2.0, "headroom %.2f at local %s" % [head, str(lp)])
		prev_y = fy
	print("INFO: min headroom %.2f" % min_head)
	# 2) at-grade clutter ring around the tower: nothing (but plinth/apron) above 0.6 m within 3.3..14 m
	var worst := -99.0
	var worst_p := Vector3.ZERO
	for ri in range(0, 12):
		var r := 3.9 + float(ri)
		for ai in range(0, 48):
			var a := TAU * float(ai) / 48.0
			var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
			var h := _ray(ss, Vector3(p.x, 20.0, p.z), Vector3(p.x, -1.0, p.z))
			if not h.is_empty():
				var y: float = (h.position as Vector3).y
				if y > worst:
					worst = y
					worst_p = p
	print("INFO: highest collider top within r 3.9..15 = %.2f at %s" % [worst, str(worst_p)])
	_check(worst < 0.6, "at-grade obstruction near the tower")
	# 3) door gap is open at chest height from outside
	var dout: Vector3 = ixf * Vector3(0.0, 1.3, 8.0)
	var din: Vector3 = ixf * Vector3(0.0, 1.3, 4.5)
	_check(_ray(ss, dout, din).is_empty(), "door blocked at 1.3 m")
	print("RESULT: %s (%d failures)" % ["PASS" if _fails == 0 else "FAIL", _fails])
	quit(0 if _fails == 0 else 1)


func _ray(ss: PhysicsDirectSpaceState3D, a: Vector3, b: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(a, b)
	q.collide_with_areas = false
	return ss.intersect_ray(q)
