extends RefCounted
## Loeb Fountain (Founders Park, in front of University Hall) — landmarks-a, MAP team.
## Circular splash plaza (OSM way/283274229, r≈7.2): red-brown granite paver floor, ring of grey domed granite
## bollards, limestone seat-wall ring with four openings, a tall central jet with a foam mound and a ring of
## arcing jets, shallow water film, warm uplight. Photo: loeb_fountain_1. Local frame +X east, +Z south.
## Contract: static build(bldg) -> Node3D at world origin; own StaticBody3D; <=2 lights; no imported textures.

const BT := preload("res://procgen/BellTowerBuilder.gd")
const EF := preload("res://procgen/EngineeringFountainBuilder.gd")

const OSM_ID := "way/283274229"
const DEFAULT_XZ := Vector2(-150.16, 252.41)
const R_FLOOR := 6.6
const R_WALL_IN := 7.0
const R_WALL_OUT := 7.5
const WALL_H := 0.46
const N_ARCS := 32
const R_ARC := 5.15


static func build(bldg: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = "LoebFountain"
	var xz := BT.extra_pos(bldg, DEFAULT_XZ)
	var mm := BT.ground_min_max_circle(xz.x, xz.y, R_WALL_OUT, float(bldg.get("base_y", 0.0)))
	var anchor := Node3D.new()
	anchor.name = "FountainAnchor"
	# floor sits just above the highest ground so it never gets buried; skirt reaches the lowest ground
	var top := mm.y + 0.06
	anchor.position = Vector3(xz.x, top, xz.y)
	root.add_child(anchor)
	var wxf := anchor.transform
	var skirt := (top - mm.x) + 0.3

	var k := BT.Kit.new()
	var body := BT.Kit.make_body(root, "LoebFountainStaticBody")
	# paver floor disc (slightly dished to a central drain) + curb skirt
	k.lathe("pavers", Vector3.ZERO, PackedVector2Array([Vector2(R_FLOOR, -skirt), Vector2(R_FLOOR, 0.0),
		Vector2(5.0, -0.03), Vector2(1.6, -0.06), Vector2(0.0, -0.06)]), 48, 25.0)
	BT.Kit.col_cyl(body, wxf, Vector3(0, -skirt, 0), R_FLOOR, skirt - 0.03)
	# ring paving band between floor and wall
	k.lathe("granite", Vector3.ZERO, PackedVector2Array([Vector2(R_WALL_IN, 0.02), Vector2(R_FLOOR, 0.02),
		Vector2(R_FLOOR, -0.02)]), 48, 10.0)
	# seat-wall ring with 4 openings (NE/NW/SE/SW gaps of ~1.6 m)
	var gap_half := 0.12
	for q in range(4):
		var a0 := q * PI * 0.5 + gap_half
		var a1 := (q + 1) * PI * 0.5 - gap_half
		k.lathe("limestone", Vector3(0, -skirt, 0), PackedVector2Array([
			Vector2(R_WALL_IN, WALL_H + skirt), Vector2(R_WALL_IN, 0.0)]), 14, 10.0, a0, a1)
		k.lathe("limestone", Vector3(0, -skirt, 0), PackedVector2Array([
			Vector2(R_WALL_OUT, 0.0), Vector2(R_WALL_OUT, WALL_H + skirt)]), 14, 10.0, a0, a1)
		# rounded coping
		k.lathe("limestone", Vector3(0, WALL_H, 0), PackedVector2Array([
			Vector2(R_WALL_OUT + 0.04, -0.06), Vector2(R_WALL_OUT + 0.04, 0.02), Vector2(R_WALL_OUT - 0.08, 0.07),
			Vector2(R_WALL_IN + 0.08, 0.07), Vector2(R_WALL_IN - 0.04, 0.02), Vector2(R_WALL_IN - 0.04, -0.06)]), 14, 40.0, a0, a1)
		for a: float in [a0, a1]:
			var d := Vector3(cos(a), 0, sin(a))
			var t := Vector3(-sin(a), 0, cos(a)) * (1.0 if a == a1 else -1.0)
			k.face("limestone", [d * R_WALL_IN + Vector3(0, -skirt, 0), d * R_WALL_OUT + Vector3(0, -skirt, 0),
				d * R_WALL_OUT + Vector3(0, WALL_H, 0), d * R_WALL_IN + Vector3(0, WALL_H, 0)], t)
		for s in range(3):
			var am := lerpf(a0, a1, (float(s) + 0.5) / 3.0)
			var dm := Vector3(cos(am), 0, sin(am)) * (R_WALL_IN + R_WALL_OUT) * 0.5
			var arc_len := (a1 - a0) / 3.0 * R_WALL_OUT
			BT.Kit.col_box(body, wxf, dm + Vector3(0, (WALL_H - skirt) * 0.5, 0), Vector3(R_WALL_OUT - R_WALL_IN, WALL_H + skirt, arc_len),
				Basis(Vector3.UP, -am))
	# domed granite bollards
	var nb := 14
	for i in range(nb):
		var a := TAU * (float(i) + 0.5) / nb
		var c := Vector3(cos(a), 0, sin(a)) * 5.6
		k.lathe("bollard", c, PackedVector2Array([Vector2(0.30, -0.05), Vector2(0.30, 0.50), Vector2(0.27, 0.62),
			Vector2(0.20, 0.70), Vector2(0.10, 0.745), Vector2(0.0, 0.755)]), 14, 40.0)
		BT.Kit.col_cyl(body, wxf, c, 0.30, 0.75)
	# central jet nozzle plate + bronze ring
	k.cylinder("granite", Vector3(0, -0.06, 0), 0.9, 0.9, 0.08, 24, true, false)
	k.cylinder("metal", Vector3(0, 0.02, 0), 0.16, 0.12, 0.06, 12, true, false)
	# arc-jet nozzles flush in the floor
	for i in range(N_ARCS):
		var a := TAU * float(i) / N_ARCS
		k.cylinder("metal", Vector3(cos(a), 0, sin(a)) * R_ARC + Vector3(0, -0.03, 0), 0.05, 0.05, 0.035, 6, true, false)

	var tris := k.commit(anchor, "Loeb", {
		"pavers": BT.shader_mat(EF.SHADER_STONE, {"base_col": Color(0.42, 0.24, 0.20), "base_col2": Color(0.33, 0.19, 0.16),
			"block_size": Vector2(0.6, 0.3), "joint_w": 0.006, "joint_col": Color(0.2, 0.15, 0.13), "roughness_base": 0.55, "speckle": 0.5}),
		"granite": BT.shader_mat(EF.SHADER_STONE, {"base_col": Color(0.52, 0.52, 0.51), "base_col2": Color(0.44, 0.44, 0.44),
			"speckle": 0.7, "roughness_base": 0.5}),
		"bollard": BT.shader_mat(EF.SHADER_STONE, {"base_col": Color(0.62, 0.62, 0.60), "base_col2": Color(0.55, 0.55, 0.54),
			"speckle": 0.6, "roughness_base": 0.55}),
		"limestone": BT.shader_mat(EF.SHADER_STONE, {"base_col": Color(0.82, 0.78, 0.68), "base_col2": Color(0.76, 0.72, 0.62),
			"block_size": Vector2(1.6, 0.0), "roughness_base": 0.8}),
		"metal": BT.std_mat(Color(0.55, 0.45, 0.30), 0.9, 0.35),
	})

	# water: thin film over the dished floor, central jet + foam mound, arcing jets
	var wk := BT.Kit.new()
	EF.water_disc(wk, "water", Vector3(0, -0.012, 0), 0.0, 5.05, 40)
	EF.jet_lathe(wk, "jet", Vector3.ZERO, [Vector2(0.07, 0.0), Vector2(0.09, 2.5), Vector2(0.14, 5.4), Vector2(0.07, 6.9)], 10, 2.0)
	# big aerated foam mound where all the arcs converge
	EF.jet_lathe(wk, "foam", Vector3.ZERO, [Vector2(1.75, 0.0), Vector2(1.55, 0.35), Vector2(1.15, 0.95), Vector2(0.70, 1.5), Vector2(0.30, 1.85), Vector2(0.05, 2.0)], 20, 3.0)
	EF.jet_lathe(wk, "fall", Vector3.ZERO, [Vector2(0.12, 6.85), Vector2(0.40, 5.9), Vector2(0.62, 3.6), Vector2(0.80, 1.2)], 14, 2.0)
	for i in range(N_ARCS):
		var a := TAU * (float(i) + 0.25) / N_ARCS
		var d := Vector3(cos(a), 0, sin(a))
		var p0 := d * R_ARC
		# low, flat inward sprays (photo): apex ~1.15 m, landing on the foam mound at r ~1.4 (travel 3.75 m)
		var vy := sqrt(2.0 * 9.81 * 1.15)
		var t_f := 2.0 * vy / 9.81
		var v0 := -d * (3.75 / t_f) + Vector3(0, vy, 0)
		var pts := EF.arc_points(p0, v0, -0.01, 12)
		var radii := PackedFloat32Array()
		for j in range(pts.size()):
			radii.append(lerpf(0.022, 0.05, float(j) / (pts.size() - 1)))
		EF.tube_path(wk, "arcs", pts, radii, 5)
	var arc_m := EF.jet_mat(0.62, 2.2)
	arc_m.set_shader_parameter("streak_freq", 3.0)
	arc_m.set_shader_parameter("fade_in", 0.02)
	arc_m.set_shader_parameter("fade_out", 0.08)
	var foam_m := EF.jet_mat(0.65, 1.2)
	foam_m.set_shader_parameter("fade_in", 0.0)
	foam_m.set_shader_parameter("fade_out", 0.3)
	var fall_m := EF.jet_mat(0.16, 1.0)
	fall_m.set_shader_parameter("fade_in", 0.05)
	fall_m.set_shader_parameter("fade_out", 0.15)
	var wm := EF.water_mat(Vector4(0, 0, 1.2, 1.0), Vector4(0, 0, 0, 0))
	wm.set_shader_parameter("depth_fade", 0.06)
	wm.set_shader_parameter("shallow_col", Color(0.55, 0.45, 0.42))
	tris += wk.commit(anchor, "LoebWater", {"water": wm, "jet": EF.jet_mat(0.8, 1.8), "foam": foam_m,
		"fall": fall_m, "arcs": arc_m}, false)
	anchor.add_child(EF.spray_particles("JetSpray", Vector3(0, 6.2, 0), 0.25, 3.0, 35.0, 120, 1.3, 0.22))
	anchor.add_child(EF.spray_particles("FoamSplash", Vector3(0, 0.2, 0), 1.0, 2.0, 50.0, 90, 0.8, 0.20))

	var l := OmniLight3D.new()
	l.name = "LoebUplight"
	l.position = Vector3(0, 0.5, 0)
	l.light_color = Color(1.0, 0.88, 0.70)
	l.light_energy = 1.4
	l.omni_range = 8.5
	l.distance_fade_enabled = true
	l.distance_fade_begin = 120.0
	l.distance_fade_length = 40.0
	anchor.add_child(l)

	root.set_meta("osm_id", OSM_ID)
	root.set_meta("tri_count", tris)
	root.set_meta("landmark_id", str(bldg.get("id", "extra/loeb_fountain")))
	return root
