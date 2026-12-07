extends RefCounted
## John Purdue statue + John Purdue Memorial Fountain (Memorial Mall) — landmarks-a, MAP team.
## One builder, two EXTRAS: bldg.id containing "fountain" builds the small memorial fountain
## (OSM way/942935560, r≈3.1 limestone rim, water, bubbler); anything else builds the larger-than-life bronze
## John Purdue (frock coat, top hat in his left hand, cane in his right) on a granite/limestone pedestal.
## Also hosts the shared stylised bronze FIGURE kit used by UnfinishedPBuilder.
## Contract: static build(bldg) -> Node3D at world origin; own StaticBody3D; <=2 lights; no imported textures.

const BT := preload("res://procgen/BellTowerBuilder.gd")
const EF := preload("res://procgen/EngineeringFountainBuilder.gd")

const STATUE_XZ := Vector2(-49.0, 239.0)
const FOUNTAIN_XZ := Vector2(-53.6, 222.67)
const FOUNTAIN_OSM := "way/942935560"


static func build(bldg: Dictionary = {}) -> Node3D:
	var id := str(bldg.get("id", ""))
	if id.contains("fountain"):
		return _build_fountain(bldg)
	return _build_statue(bldg)


# ==============================================================================
# Shared figure kit
# ==============================================================================

## Sphere (lathe) at c.
static func sphere(k: Variant, key: String, c: Vector3, r: float, segs: int = 10) -> void:
	var prof := PackedVector2Array()
	var rings := maxi(4, segs / 2)
	for i in range(rings + 1):
		var a := -PI * 0.5 + PI * float(i) / rings
		prof.append(Vector2(cos(a) * r, sin(a) * r))
	k.lathe(key, c, prof, segs, 60.0)


## Tapered capsule between a and b.
static func limb(k: Variant, key: String, a: Vector3, b: Vector3, ra: float, rb: float, segs: int = 9, caps: bool = true) -> void:
	EF.tube_path(k, key, PackedVector3Array([a, a.lerp(b, 0.5), b]), PackedFloat32Array([ra, (ra + rb) * 0.5 * 1.04, rb]), segs)
	if caps:
		sphere(k, key, a, ra, segs)
		sphere(k, key, b, rb, segs)


## Shaped solid of revolution with non-uniform (depth) scale, placed with transform `part` (composed with the
## figure frame F). prof (r, y) bottom->top.
static func shaped(k: Variant, key: String, F: Transform3D, part: Transform3D, prof: PackedVector2Array, depth: float,
		segs: int = 14) -> void:
	var old: Transform3D = k.xf
	k.xf = old * F * part * Transform3D(Basis.from_scale(Vector3(1.0, 1.0, depth)), Vector3.ZERO)
	k.lathe(key, Vector3.ZERO, prof, segs, 55.0)
	k.xf = old


## Stylised human figure. Frame F: origin between the feet, facing +Z, right side = -X. j = joint dict
## (Vector3 in figure frame, metres for a 1.0 scale figure ~1.8 m). Missing joints use a neutral stance.
static func figure(k: Variant, key: String, F: Transform3D, j: Dictionary, opts: Dictionary = {}) -> void:
	var d := {
		"pelvis": Vector3(0, 0.98, 0), "chest": Vector3(0, 1.36, 0), "neck": Vector3(0, 1.53, 0.0),
		"head": Vector3(0, 1.67, 0.01),
		"sh_r": Vector3(-0.20, 1.45, 0), "sh_l": Vector3(0.20, 1.45, 0),
		"el_r": Vector3(-0.25, 1.17, -0.02), "el_l": Vector3(0.25, 1.17, -0.02),
		"wr_r": Vector3(-0.27, 0.92, 0.04), "wr_l": Vector3(0.27, 0.92, 0.04),
		"hip_r": Vector3(-0.10, 0.94, 0), "hip_l": Vector3(0.10, 0.94, 0),
		"kn_r": Vector3(-0.11, 0.52, 0.02), "kn_l": Vector3(0.11, 0.52, 0.02),
		"an_r": Vector3(-0.12, 0.09, -0.02), "an_l": Vector3(0.12, 0.09, -0.02),
	}
	for key2: String in j.keys():
		d[key2] = j[key2]
	var P := func(n: String) -> Vector3: return F * (d[n] as Vector3)
	# legs
	for s: String in ["r", "l"]:
		limb(k, key, P.call("hip_" + s), P.call("kn_" + s), 0.085, 0.062)
		limb(k, key, P.call("kn_" + s), P.call("an_" + s), 0.060, 0.045)
		# shoe
		var an: Vector3 = d["an_" + s]
		var fwd := Vector3(0, 0, 1)
		var shoe := Transform3D(Basis.IDENTITY, an + Vector3(0, -0.05, 0.07))
		var old: Transform3D = k.xf
		k.xf = old * F * shoe
		k.box(key, Vector3.ZERO, Vector3(0.10, 0.08, 0.27))
		k.xf = old
		fwd = fwd
	# torso: lathe between pelvis and neck, oriented along the spine
	var pel: Vector3 = d["pelvis"]
	var nek: Vector3 = d["neck"]
	var spine := (nek - pel)
	var up := spine.normalized()
	var x_ax := Vector3.RIGHT
	var z_ax := x_ax.cross(up).normalized()
	x_ax = up.cross(z_ax).normalized()
	var L := spine.length()
	var torso := PackedVector2Array([
		Vector2(0.0, -0.06), Vector2(0.15, -0.04), Vector2(0.17, 0.08), Vector2(0.155, L * 0.38),
		Vector2(0.18, L * 0.70), Vector2(0.17, L * 0.86), Vector2(0.10, L * 0.97), Vector2(0.055, L)])
	if opts.has("torso_prof"):
		torso = opts["torso_prof"]
	shaped(k, key, F, Transform3D(Basis(x_ax, up, z_ax), pel), torso, float(opts.get("torso_depth", 0.66)))
	if opts.has("coat_prof"):
		shaped(k, key, F, Transform3D(Basis(x_ax, up, z_ax), pel), opts["coat_prof"], float(opts.get("coat_depth", 0.8)), 16)
	# neck + head
	limb(k, key, P.call("neck"), P.call("head") + F.basis * Vector3(0, -0.06, 0), 0.05, 0.05, 8, false)
	var hd: Vector3 = d["head"]
	shaped(k, key, F, Transform3D(Basis.IDENTITY, hd + Vector3(0, -0.115, 0)), PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(0.055, 0.01), Vector2(0.085, 0.06), Vector2(0.10, 0.13), Vector2(0.095, 0.19),
		Vector2(0.07, 0.235), Vector2(0.0, 0.25)]), 1.12, 12)
	# nose bump (front, +Z)
	sphere(k, key, F * (hd + Vector3(0, -0.005, 0.105)), 0.022, 6)
	# arms
	for s: String in ["r", "l"]:
		var r_up := float(opts.get("arm_r", 0.056))
		limb(k, key, P.call("sh_" + s), P.call("el_" + s), r_up, r_up * 0.85)
		limb(k, key, P.call("el_" + s), P.call("wr_" + s), r_up * 0.82, 0.036)
		var wr: Vector3 = P.call("wr_" + s)
		var el: Vector3 = P.call("el_" + s)
		sphere(k, key, wr + (wr - el).normalized() * 0.06, 0.048, 8)
	# shoulder yoke
	limb(k, key, P.call("sh_r"), P.call("sh_l"), 0.075, 0.075, 9, false)


# ==============================================================================
# Statue
# ==============================================================================

static func _build_statue(bldg: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "JohnPurdueStatue"
	var xz := BT.extra_pos(bldg, STATUE_XZ)
	var mm := BT.ground_min_max_circle(xz.x, xz.y, 1.6, float(bldg.get("base_y", 0.0)))
	var yaw := deg_to_rad(float(bldg.get("yaw_deg", 180.0)))   # faces north (towards the mall) by default
	var anchor := Node3D.new()
	anchor.name = "StatueAnchor"
	anchor.position = Vector3(xz.x, mm.x, xz.y)
	anchor.rotation.y = yaw
	root.add_child(anchor)
	var wxf := anchor.transform
	var k := BT.Kit.new()
	var body := BT.Kit.make_body(root, "JohnPurdueStatueStaticBody")
	var skirt := (mm.y - mm.x) + 0.3
	# pedestal: granite base slab, limestone die with inscription panel, cap
	k.box_mm("granite", Vector3(-1.05, -skirt, -1.05), Vector3(1.05, 0.30, 1.05), true)
	k.box_mm("limestone", Vector3(-0.78, 0.30, -0.78), Vector3(0.78, 0.42, 0.78))
	k.box_mm("limestone", Vector3(-0.66, 0.42, -0.66), Vector3(0.66, 1.22, 0.66))
	k.box_mm("granite", Vector3(-0.42, 0.62, 0.66), Vector3(0.42, 1.02, 0.68))   # bronze-plaque recess
	k.box_mm("bronze", Vector3(-0.36, 0.67, 0.68), Vector3(0.36, 0.97, 0.695))
	k.box_mm("limestone", Vector3(-0.76, 1.22, -0.76), Vector3(0.76, 1.34, 0.76))
	BT.Kit.col_box(body, wxf, Vector3(0, (1.34 - skirt) * 0.5, 0), Vector3(2.1, 1.34 + skirt, 2.1))
	# bronze base plate + figure (scale 1.18 — larger than life)
	k.box_mm("bronze", Vector3(-0.5, 1.34, -0.42), Vector3(0.5, 1.40, 0.42))
	var s := 1.18
	var F := Transform3D(Basis.from_scale(Vector3(s, s, s)), Vector3(0, 1.40, 0))
	var pose := {
		"el_r": Vector3(-0.30, 1.16, 0.06), "wr_r": Vector3(-0.36, 0.95, 0.20),    # right hand on cane
		"el_l": Vector3(0.27, 1.18, 0.05), "wr_l": Vector3(0.24, 1.02, 0.25),     # left hand holds hat
		"kn_l": Vector3(0.12, 0.52, 0.08), "an_l": Vector3(0.14, 0.09, 0.06),
		"head": Vector3(0, 1.67, 0.03),
	}
	var coat := PackedVector2Array([
		Vector2(0.30, -0.50), Vector2(0.27, -0.25), Vector2(0.22, 0.0), Vector2(0.19, 0.12), Vector2(0.19, 0.30),
		Vector2(0.205, 0.40), Vector2(0.185, 0.50), Vector2(0.12, 0.55)])
	figure(k, "bronze", F, pose, {"coat_prof": coat, "coat_depth": 0.78, "arm_r": 0.062})
	# cane
	k.cylinder("bronze", F * Vector3(-0.40, 0.0, 0.26), 0.015, 0.015, (0.95) * s, 6, true, false)
	# top hat held at the left hip (crown pointing down/out)
	var hat_c := F * Vector3(0.30, 0.86, 0.30)
	var old: Transform3D = k.xf
	k.xf = old * Transform3D(Basis(Vector3.FORWARD, 0.5), hat_c)
	k.cylinder("bronze", Vector3(0, -0.10, 0), 0.10, 0.11, 0.20, 12, true, true)
	k.lathe("bronze", Vector3(0, 0.10, 0), PackedVector2Array([Vector2(0.11, 0.0), Vector2(0.17, 0.0), Vector2(0.17, 0.015), Vector2(0.11, 0.015)]), 12, 10.0)
	k.xf = old
	# hair + whiskers volume
	sphere(k, "bronze", F * Vector3(0, 1.70, -0.02), 0.105, 10)
	BT.Kit.col_box(body, wxf, Vector3(0, 1.40 + 0.95 * s, 0), Vector3(0.7, 1.9 * s, 0.6))
	var tris := k.commit(anchor, "JohnPurdue", {
		"granite": BT.shader_mat(EF.SHADER_STONE, {"base_col": Color(0.36, 0.34, 0.33), "base_col2": Color(0.30, 0.29, 0.29), "speckle": 0.7, "roughness_base": 0.45}),
		"limestone": BT.shader_mat(EF.SHADER_STONE, {"base_col": Color(0.82, 0.78, 0.68), "base_col2": Color(0.76, 0.72, 0.62), "roughness_base": 0.8}),
		"bronze": BT.bronze_mat(),
	})
	root.set_meta("tri_count", tris)
	root.set_meta("landmark_id", str(bldg.get("id", "extra/john_purdue_statue")))
	return root


# ==============================================================================
# Memorial fountain
# ==============================================================================

static func _build_fountain(bldg: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "JohnPurdueMemorialFountain"
	var xz := BT.extra_pos(bldg, FOUNTAIN_XZ)
	var R := 3.1
	var mm := BT.ground_min_max_circle(xz.x, xz.y, R, float(bldg.get("base_y", 0.0)))
	var anchor := Node3D.new()
	anchor.name = "FountainAnchor"
	anchor.position = Vector3(xz.x, mm.x, xz.y)
	root.add_child(anchor)
	var wxf := anchor.transform
	var k := BT.Kit.new()
	var body := BT.Kit.make_body(root, "JohnPurdueFountainStaticBody")
	var skirt := (mm.y - mm.x) + 0.3
	var rim_h := 0.50 + (mm.y - mm.x)
	var wall_t := 0.40
	# limestone rim wall with rounded coping
	k.lathe("limestone", Vector3(0, -skirt, 0), PackedVector2Array([Vector2(R, 0.0), Vector2(R, rim_h + skirt - 0.06),
		Vector2(R - 0.06, rim_h + skirt), Vector2(R - wall_t + 0.06, rim_h + skirt), Vector2(R - wall_t, rim_h + skirt - 0.06),
		Vector2(R - wall_t, skirt + 0.10)]), 40, 40.0)
	# granite plinth ring around the base
	k.lathe("granite", Vector3(0, -skirt, 0), PackedVector2Array([Vector2(R + 0.35, 0.0), Vector2(R + 0.35, skirt + (mm.y - mm.x) + 0.06), Vector2(R, skirt + (mm.y - mm.x) + 0.06)]), 40, 10.0)
	# basin floor
	k.cylinder("basin", Vector3(0, -skirt, 0), R - wall_t, R - wall_t, skirt + 0.10, 32, true, false)
	# central pedestal bowl (limestone) with bubbler
	k.lathe("limestone", Vector3(0, 0.10, 0), PackedVector2Array([Vector2(0.38, 0.0), Vector2(0.30, 0.15), Vector2(0.18, 0.35),
		Vector2(0.16, 0.62), Vector2(0.30, 0.68), Vector2(0.62, 0.80), Vector2(0.66, 0.90), Vector2(0.58, 0.92), Vector2(0.20, 0.82), Vector2(0.0, 0.82)]), 24, 35.0)
	for i in range(8):
		var a := TAU * float(i) / 8.0
		BT.Kit.col_box(body, wxf, Vector3(cos(a), 0, sin(a)) * (R - wall_t * 0.5) + Vector3(0, (rim_h - skirt) * 0.5, 0),
			Vector3(wall_t, rim_h + skirt, 2.0 * R * sin(PI / 8.0) + 0.1), Basis(Vector3.UP, -a))
	BT.Kit.col_cyl(body, wxf, Vector3(0, 0.1, 0), 0.4, 0.82)
	var tris := k.commit(anchor, "JPFountain", {
		"limestone": BT.shader_mat(EF.SHADER_STONE, {"base_col": Color(0.82, 0.78, 0.68), "base_col2": Color(0.75, 0.71, 0.61),
			"roughness_base": 0.8, "wet_line_y": mm.x + rim_h - 0.12}),
		"granite": BT.shader_mat(EF.SHADER_STONE, {"base_col": Color(0.40, 0.38, 0.37), "base_col2": Color(0.33, 0.32, 0.31), "speckle": 0.7, "roughness_base": 0.5}),
		"basin": BT.std_mat(Color(0.16, 0.19, 0.20), 0.0, 0.85),
	})
	var wk := BT.Kit.new()
	var wy := rim_h - 0.14
	EF.water_disc(wk, "water", Vector3(0, wy, 0), 0.0, R - wall_t + 0.01, 40)
	# bowl water + overflow sheet + bubbler
	EF.water_disc(wk, "water", Vector3(0, 0.10 + 0.88, 0), 0.0, 0.58, 20)
	EF.jet_lathe(wk, "sheet", Vector3(0, 0.0, 0), [Vector2(0.66, 0.10 + 0.90), Vector2(0.70, 0.10 + 0.70), Vector2(0.72, wy)], 24, 6.0)
	EF.jet_lathe(wk, "jet", Vector3(0, 0.98, 0), [Vector2(0.05, 0.0), Vector2(0.06, 0.55), Vector2(0.12, 0.85), Vector2(0.2, 0.75), Vector2(0.25, 0.0)], 12, 2.0)
	var wm := EF.water_mat(Vector4(0, 0, 0.9, 0.8), Vector4(0, 0, 0, 0))
	tris += wk.commit(anchor, "JPFountainWater", {"water": wm, "sheet": EF.jet_mat(0.55, 0.8), "jet": EF.jet_mat(0.7, 1.4)}, false)
	var l := OmniLight3D.new()
	l.name = "JPFountainUplight"
	l.position = Vector3(0, wy + 0.3, 0)
	l.light_color = Color(1.0, 0.9, 0.75)
	l.light_energy = 1.0
	l.omni_range = 5.0
	l.distance_fade_enabled = true
	l.distance_fade_begin = 90.0
	l.distance_fade_length = 30.0
	anchor.add_child(l)
	root.set_meta("osm_id", FOUNTAIN_OSM)
	root.set_meta("tri_count", tris)
	root.set_meta("landmark_id", str(bldg.get("id", "extra/john_purdue_memorial_fountain")))
	return root
