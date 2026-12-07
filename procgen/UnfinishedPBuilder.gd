extends RefCounted
## "The Unfinished Block P" (Academy Park, just north of Stewart Center) — landmarks-a, MAP team.
## Real piece (Iron Key, 2008, Rick & Rita Hadley): an ~8 ft (2.44 m) Block P cast in bronze and patinated to
## read as limestone, its crisp upper letter emerging from a rough, chisel-marked quarry block with stone chips
## at the foot. No human figure. Stylised but recognisable. Local frame: the P's front face looks +Z (south,
## towards the walkway) unless bldg.yaw_deg overrides.
## Contract: static build(bldg) -> Node3D at world origin; own StaticBody3D; <=2 lights; no imported textures.

const BT := preload("res://procgen/BellTowerBuilder.gd")
const EF := preload("res://procgen/EngineeringFountainBuilder.gd")

const DEFAULT_XZ := Vector2(80.0, 177.0)
const TOTAL_H := 2.44   # 8 ft, ground to top of the P


static func _hash3(p: Vector3, seed: float) -> float:
	var s := sin(p.x * 12.9898 + p.y * 78.233 + p.z * 37.719 + seed) * 43758.5453
	return s - floor(s)


## Box whose faces are subdivided and displaced (deterministic in position so edges stay shut) — quarried stone.
static func rough_box(k: Variant, key: String, mn: Vector3, mx: Vector3, amp: float, n: int, seed: float, skip_bottom := true) -> void:
	var c := (mn + mx) * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0)], [Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, -1)], [Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
	]
	var he := (mx - mn) * 0.5
	for f: Array in faces:
		var nrm: Vector3 = f[0]
		if skip_bottom and nrm.y < -0.5:
			continue
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var grid: Array = []
		for jj in range(n + 1):
			var row: Array = []
			for ii in range(n + 1):
				var fu := -1.0 + 2.0 * ii / n
				var fv := -1.0 + 2.0 * jj / n
				var p := c + nrm * absf(nrm.dot(he)) + u * fu * absf(u.dot(he)) + v * fv * absf(v.dot(he))
				var key_p := (p * 100.0).round() / 100.0
				var dsp := (_hash3(key_p, seed) - 0.5) * 2.0 * amp
				var dir := (p - c)
				dir = Vector3(dir.x / maxf(he.x, 0.01), dir.y / maxf(he.y, 0.01), dir.z / maxf(he.z, 0.01))
				if nrm.y < -0.5 or (p.y <= mn.y + 0.001 and skip_bottom):
					dsp = 0.0 if p.y <= mn.y + 0.001 else dsp
				row.append(p + dir.normalized() * dsp)
			grid.append(row)
		for jj in range(n):
			for ii in range(n):
				var a: Vector3 = grid[jj][ii]
				var b: Vector3 = grid[jj][ii + 1]
				var cc: Vector3 = grid[jj + 1][ii + 1]
				var d: Vector3 = grid[jj + 1][ii]
				# true facet normals (flat face normal on displaced verts caused striped self-shadow acne)
				var n1 := (b - a).cross(cc - a).normalized()
				if n1.dot(nrm) < 0.0:
					n1 = -n1
				var n2 := (cc - a).cross(d - a).normalized()
				if n2.dot(nrm) < 0.0:
					n2 = -n2
				k.face(key, [a, b, cc], n1 if n1.length_squared() > 0.5 else nrm)
				k.face(key, [a, cc, d], n2 if n2.length_squared() > 0.5 else nrm)


static func build(bldg: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = "UnfinishedBlockP"
	var xz := BT.extra_pos(bldg, DEFAULT_XZ)
	var mm := BT.ground_min_max_circle(xz.x, xz.y, 1.5, float(bldg.get("base_y", 0.0)))
	var anchor := Node3D.new()
	anchor.name = "SculptureAnchor"
	anchor.position = Vector3(xz.x, mm.x, xz.y)
	anchor.rotation.y = deg_to_rad(float(bldg.get("yaw_deg", 20.0)))
	root.add_child(anchor)
	var wxf := anchor.transform
	var k := BT.Kit.new()
	var body := BT.Kit.make_body(root, "UnfinishedPStaticBody")
	var skirt := (mm.y - mm.x) + 0.25
	var base_top := 0.12 + (mm.y - mm.x)
	# low limestone pad the block sits on
	k.box_mm("limestone", Vector3(-1.2, -skirt, -0.72), Vector3(1.2, base_top, 0.72), true)
	BT.Kit.col_box(body, wxf, Vector3(0, (base_top - skirt) * 0.5, 0), Vector3(2.4, base_top + skirt, 1.44))
	var y0 := base_top
	# rough quarry block the letter is being cut from (lower ~third of the piece)
	rough_box(k, "rough", Vector3(-0.95, y0, -0.50), Vector3(0.95, y0 + 0.80, 0.50), 0.05, 6, 1.7)
	BT.Kit.col_box(body, wxf, Vector3(0, y0 + 0.40, 0), Vector3(1.9, 0.80, 1.0))
	# uncut stone still clinging to the lower bowl (right) and the stem foot (left): the "unfinished" transition
	rough_box(k, "rough", Vector3(0.05, y0 + 0.78, -0.42), Vector3(0.90, y0 + 1.16, 0.36), 0.05, 4, 4.3)
	rough_box(k, "rough", Vector3(-0.95, y0 + 0.78, -0.40), Vector3(-0.42, y0 + 0.98, 0.30), 0.04, 3, 7.9)
	BT.Kit.col_box(body, wxf, Vector3(0.475, y0 + 0.97, -0.03), Vector3(0.85, 0.38, 0.78))
	# crisp Block P emerging from the top (front face +Z); its foot is buried in the rough block
	var W_stem := 0.52
	var bar_t := 0.40
	var Hp := TOTAL_H - (y0 - (mm.y - mm.x)) - 0.42   # top of the P lands at TOTAL_H above grade
	var m0 := 0.62                                    # underside of the bowl's lower bar
	var xb := 0.90                                    # where the bars meet the bowl curve
	var pz := 0.31
	var pd := 0.62
	var px := -0.77
	var py := y0 + 0.42
	var stem := PackedVector2Array([Vector2(0, 0), Vector2(W_stem, 0), Vector2(W_stem, Hp), Vector2(0, Hp)])
	var top_bar := PackedVector2Array([Vector2(W_stem, Hp - bar_t), Vector2(xb, Hp - bar_t), Vector2(xb, Hp), Vector2(W_stem, Hp)])
	var mid_bar := PackedVector2Array([Vector2(W_stem, m0), Vector2(xb, m0), Vector2(xb, m0 + bar_t), Vector2(W_stem, m0 + bar_t)])
	var bowl := PackedVector2Array()
	var bc := Vector2(xb, (m0 + Hp) * 0.5)
	var ro := (Hp - m0) * 0.5
	var ri := ro - bar_t
	var nseg := 14
	for i in range(nseg + 1):
		var a := -PI * 0.5 + PI * float(i) / nseg
		bowl.append(bc + Vector2(cos(a), sin(a)) * ro)
	for i in range(nseg, -1, -1):
		var a := -PI * 0.5 + PI * float(i) / nseg
		bowl.append(bc + Vector2(cos(a), sin(a)) * ri)
	var org := Vector3(px, py, pz)
	for poly: PackedVector2Array in [stem, top_bar, mid_bar, bowl]:
		k.extrude("pstone", poly, org, Vector3.RIGHT, Vector3.UP, Vector3(0, 0, 1), pd, true)
	BT.Kit.col_box(body, wxf, Vector3(px + W_stem * 0.5, py + Hp * 0.5, pz - pd * 0.5), Vector3(W_stem, Hp, pd))
	BT.Kit.col_box(body, wxf, Vector3(px + (xb + ro + W_stem) * 0.5, py + (m0 + Hp) * 0.5, pz - pd * 0.5),
		Vector3(xb + ro - W_stem, Hp - m0, pd))
	# chips / rubble at the foot
	for i in range(12):
		var h := _hash3(Vector3(i, 2, 3), 9.1)
		var h2 := _hash3(Vector3(i, 5, 1), 3.3)
		var cpos := Vector3(lerpf(-1.05, 1.05, h), y0 + 0.03, lerpf(0.55, 0.68, h2))
		k.box("rough", cpos, Vector3(0.10, 0.06, 0.08) * (0.6 + h2), Basis(Vector3.UP, h * 6.0))
	var tris := k.commit(anchor, "UnfinishedP", {
		"limestone": BT.std_mat(Color(0.74, 0.70, 0.61), 0.0, 0.85),  # plain pad (stone shader banding read as dark stripes)
		"rough": BT.std_mat(Color(0.80, 0.76, 0.66), 0.0, 0.95),  # rough quarry block, matte limestone-look patina
		"pstone": BT.shader_mat(EF.SHADER_STONE, {"base_col": Color(0.88, 0.85, 0.76), "base_col2": Color(0.84, 0.81, 0.72), "speckle": 0.15, "roughness_base": 0.7}),
	})
	root.set_meta("tri_count", tris)
	root.set_meta("landmark_id", str(bldg.get("id", "extra/unfinished_p")))
	return root
