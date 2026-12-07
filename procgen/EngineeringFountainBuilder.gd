extends RefCounted
class_name EngineeringFountainBuilder
## Engineering Fountain (Purdue Mall). Originally by landmarks-a, rebuilt by landmarks-c (MAP team, ACCURACY_REVIEW P0-2).
## Tall buff precast-concrete slab fins stand RADIALLY around a central steel jet nozzle. Each fin has a vertical
## inner edge next to the jet, a flat top and an outer edge that sweeps down in a concave curve to a long low tail
## resting on a plinth with square cut-outs. The fins taper in thickness (thicker at the base). Shallow light lattice
## reliefs sit on the lower faces. There are two low swoop walls and a narrow blade fin. A CIRCULAR basin (OSM
## way/283274213, r about 9.2) has a stone lip, a dark floor and an animated water surface. There is a central jet
## (glassy core plus a faint white veil) and six small arcing ring jets. Spray is small, white, short-lived and stays
## inside the basin. References: Commons photos engineering_fountain_1/2 and purdue_mall_fountain_1/2.
## Local frame: +X east, +Z south. Origin = fountain centre at the HIGHEST ground under the basin circle, so terrain
## can never poke through the basin. Skirts reach down to the lowest ground. The anchor sits at
## OsmGroundAndRoadsBuilder.ENGINEERING_FOUNTAIN_POS (23.40, y, -151.36) and exposes Marker3D "Socket_CryoFogCenter".
##
## This file also hosts the shared WATER utilities used by the other fountains (Loeb, John Purdue Memorial):
## jet_lathe, tube_path, water_surface, spray_particles and the water materials. Keep their signatures stable.
## Contract: static build(bldg) -> Node3D at the world origin; own StaticBody3D; <=2 lights; no imported textures.

const BT := preload("res://procgen/BellTowerBuilder.gd")

const SHADER_STONE := "res://shaders/landmark_fountain_stone.gdshader"
const SHADER_WATER := "res://shaders/water_fountain_surface.gdshader"
const SHADER_JET := "res://shaders/water_fountain_jet.gdshader"
const SHADER_JET_MIST := "res://shaders/water_fountain_jet_mist.gdshader"
const SHADER_DROP := "res://shaders/water_fountain_droplet.gdshader"

const OSM_ID := "way/283274213"
const DEFAULT_XZ := Vector2(23.40, -151.36)
const BASIN_R := 9.2

const POOL_R := 8.2      # inner face of the basin lip (water edge)
const LIP_R := 8.75      # outer face of the lip
const APRON_R := 9.6     # light concrete apron ring around the lip (covers the OSM grass disc)
const LIP_H := 0.55
const WATER_Y := 0.34
const FLOOR_Y := 0.05

## Radial fins: [angle_deg (0 = +X east, 90 = +Z south), r_in, H, w_top, r_out, tail_h, p, th_base, th_top, relief]
const FINS := [
	[180.0, 1.15, 11.6, 0.95, 8.9, 0.85, 4.3, 1.50, 0.75, true],    # west: tallest, long tail onto a plinth
	[158.0, 1.60, 10.8, 0.85, 6.3, 3.2, 3.3, 1.30, 0.70, true],     # west-south-west second layer
	[0.0, 1.15, 11.0, 0.80, 8.6, 0.90, 4.0, 1.50, 0.75, true],      # east: long tail onto a plinth
	[-24.0, 1.55, 11.3, 0.80, 5.9, 3.0, 3.0, 1.30, 0.70, true],     # east-north-east second layer
	[-96.0, 1.05, 10.1, 0.62, 2.3, 7.6, 1.6, 0.70, 0.50, false],    # north: narrow inner blade
	[84.0, 1.35, 9.4, 0.70, 4.6, 4.2, 2.4, 1.0, 0.55, true],        # south: short fin, keeps the ring 3D from the Mall
]
## Low swoop walls: [angle_deg, r_in, r_out, H]
const SWOOPS := [[196.0, 6.6, 10.8, 4.6], [18.0, 6.9, 10.6, 3.9]]
## Small arcing ring jets (angles chosen to fall between the fins)
const RING_JET_ANGLES := [45.0, 110.0, 135.0, 225.0, 245.0, 305.0]


# ==============================================================================
# Public entry
# ==============================================================================

static func build_fountain() -> Node3D:
	return build({})


static func build_engineering_fountain() -> Node3D:
	return build({})


static func build(bldg: Dictionary = {}) -> Node3D:
	var root := Node3D.new()
	root.name = "EngineeringFountain"
	var xz := BT.extra_pos(bldg, DEFAULT_XZ)
	var mm := BT.ground_min_max_circle(xz.x, xz.y, APRON_R, float(bldg.get("base_y", 0.0)))
	var anchor := Node3D.new()
	anchor.name = "FountainAnchor"
	anchor.position = Vector3(xz.x, mm.y, xz.y)
	root.add_child(anchor)
	var wxf := anchor.transform
	var skirt := clampf(mm.y - mm.x + 0.25, 0.25, 3.0)

	var k := BT.Kit.new()
	var body := BT.Kit.make_body(root, "EngineeringFountainStaticBody")

	_basin(k, body, wxf, skirt)
	for f: Array in FINS:
		_fin(k, body, wxf, f, skirt)
	for s: Array in SWOOPS:
		_swoop_wall(k, body, wxf, s, skirt)
	_nozzle(k, body, wxf)
	k.xf = Transform3D.IDENTITY

	var tris := k.commit(anchor, "EngFountain", {
		"stone": stone_mat(Color(0.80, 0.77, 0.70), Color(0.74, 0.71, 0.64), wxf.origin.y + WATER_Y + 0.05),
		"apron": stone_mat(Color(0.70, 0.68, 0.64), Color(0.64, 0.62, 0.58), -1000.0, Vector2(1.2, 1.2), 0.85),
		"stone_dark": BT.std_mat(Color(0.20, 0.19, 0.18), 0.0, 0.9),
		"pool_floor": BT.std_mat(Color(0.16, 0.19, 0.20), 0.0, 0.55),
		"steel": BT.std_mat(Color(0.62, 0.64, 0.66), 0.85, 0.32),
	})

	# ---- water (no shadows)
	var wk := BT.Kit.new()
	water_disc(wk, "water", Vector3(0, WATER_Y, 0), 0.0, POOL_R + 0.02, 48)
	var top := 8.6
	# thin glassy core inside a faint white veil, then a falling curtain. It must never read as a solid tube or a cyan blob.
	jet_lathe(wk, "jet_core", Vector3(0, 2.45, 0), [Vector2(0.09, 0.0), Vector2(0.11, 2.0), Vector2(0.13, top - 3.6), Vector2(0.16, top - 2.45)], 12, 3.0)
	jet_lathe(wk, "jet_sleeve", Vector3(0, 2.3, 0), [Vector2(0.20, 0.0), Vector2(0.28, 2.5), Vector2(0.36, top - 3.0), Vector2(0.42, top - 2.1)], 16, 2.0)
	jet_lathe(wk, "jet_fall", Vector3(0, 0, 0), [Vector2(0.28, top + 0.12), Vector2(0.46, top - 0.7), Vector2(0.54, top - 3.0), Vector2(0.58, 2.6), Vector2(0.62, WATER_Y)], 18, 2.5)
	# ring jets: short arcs from nozzles near the lip toward the centre
	for a_deg: float in RING_JET_ANGLES:
		var a := deg_to_rad(a_deg)
		var d := Vector3(cos(a), 0, sin(a))
		var p0 := d * (POOL_R - 1.0) + Vector3(0, WATER_Y + 0.06, 0)
		var pts := arc_points(p0, -d * 1.9 + Vector3(0, 4.3, 0), WATER_Y, 10)
		var radii := PackedFloat32Array()
		for i in range(pts.size()):
			radii.append(lerpf(0.035, 0.07, float(i) / float(pts.size() - 1)))
		tube_path(wk, "ring_jets", pts, radii, 6)
	var jm := jet_mat(0.55, 1.5)
	jm.set_shader_parameter("core", 0.9)
	var sm := BT.shader_mat(SHADER_JET_MIST, {"intensity": 0.20, "speed": 1.8, "edge_soft": 1.8})
	var fm := BT.shader_mat(SHADER_JET_MIST, {"intensity": 0.10, "speed": 1.1, "edge_soft": 2.2, "fade_in": 0.02, "fade_out": 0.12, "uplight_strength": 0.10})
	var impacts := Vector4(0, 0, 1.4, 1.0)
	tris += wk.commit(anchor, "EngFountainWater", {
		"water": water_mat(impacts, Vector4(0, 0, 0, 0)),
		"jet_core": jm,
		"jet_sleeve": sm,
		"jet_fall": fm,
		"ring_jets": jet_mat(0.6, 2.0),
	}, false)
	# small white spray, kept inside the basin
	var js := spray_particles("JetSpray", Vector3(0, top - 0.3, 0), 0.30, 3.0, 22.0, 90, 1.1, 0.20)
	js.visibility_aabb = AABB(Vector3(-3, -9, -3), Vector3(6, 11, 6))
	anchor.add_child(js)
	var bs := spray_particles("BasinSplash", Vector3(0, WATER_Y + 0.1, 0), 0.6, 1.6, 50.0, 60, 0.6, 0.16)
	bs.visibility_aabb = AABB(Vector3(-2.5, -0.5, -2.5), Vector3(5, 3, 5))
	anchor.add_child(bs)

	# night lighting: an uplight in the basin and one washing the inner fin faces
	var l1 := OmniLight3D.new()
	l1.name = "FountainBasinUplight"
	l1.position = Vector3(0, WATER_Y + 0.6, 0)
	l1.light_color = Color(0.85, 0.92, 1.0)
	l1.light_energy = 1.5
	l1.omni_range = 9.0
	l1.omni_attenuation = 1.3
	l1.distance_fade_enabled = true
	l1.distance_fade_begin = 140.0
	l1.distance_fade_length = 40.0
	anchor.add_child(l1)
	var l2 := OmniLight3D.new()
	l2.name = "FountainFinWash"
	l2.position = Vector3(0, 6.5, 0)
	l2.light_color = Color(0.92, 0.95, 1.0)
	l2.light_energy = 0.9
	l2.omni_range = 9.5
	l2.distance_fade_enabled = true
	l2.distance_fade_begin = 140.0
	l2.distance_fade_length = 40.0
	anchor.add_child(l2)

	var m := Marker3D.new()
	m.name = "Socket_CryoFogCenter"
	m.position = Vector3(0, 1.5, 0)
	anchor.add_child(m)
	root.set_meta("osm_id", OSM_ID)
	root.set_meta("tri_count", tris)
	root.set_meta("landmark_id", str(bldg.get("id", "extra/engineering_fountain")))
	return root


# ==============================================================================
# Basin
# ==============================================================================

## Vertical ring wall from y0 to y1 at radius r; normals face outward if `outward`, else inward.
static func _ring_wall(k: Variant, key: String, r: float, y0: float, y1: float, segs: int, outward: bool) -> void:
	for j in range(segs):
		var a0 := TAU * float(j) / segs
		var a1 := TAU * float(j + 1) / segs
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var dm := (d0 + d1).normalized() * (1.0 if outward else -1.0)
		var u0 := r * a0
		var u1 := r * a1
		k.face(key, [d0 * r + Vector3(0, y0, 0), d1 * r + Vector3(0, y0, 0), d1 * r + Vector3(0, y1, 0), d0 * r + Vector3(0, y1, 0)],
			dm, [Vector2(u0, -y0), Vector2(u1, -y0), Vector2(u1, -y1), Vector2(u0, -y1)])


static func _basin(k: Variant, body: StaticBody3D, wxf: Transform3D, skirt: float) -> void:
	var segs := 64
	k.xf = Transform3D.IDENTITY
	k.color = Color(1, 1, 1, 1)
	# pool floor (dark wet concrete): covers the OSM grass disc inside the ring
	k.disc("pool_floor", Vector3(0, FLOOR_Y, 0), Vector3.UP, Vector3.RIGHT, POOL_R + 0.01, segs)
	# lip: inner face, coping top, outer face down into the terrain
	_ring_wall(k, "stone", POOL_R, FLOOR_Y - 0.02, LIP_H, segs, false)
	k.annulus("stone", Vector3.ZERO, POOL_R, LIP_R, LIP_H, segs, true)
	_ring_wall(k, "stone", LIP_R, 0.02, LIP_H, segs, true)
	# apron ring with a skirt reaching down to the lowest ground
	k.annulus("apron", Vector3.ZERO, LIP_R, APRON_R, 0.02, segs, true)
	_ring_wall(k, "apron", APRON_R, -skirt, 0.02, segs, true)
	# collision: floor slab + lip segments + apron slab
	BT.Kit.col_cyl(body, wxf, Vector3(0, -skirt, 0), POOL_R, skirt + FLOOR_Y)
	var n := 24
	var chord := 2.0 * LIP_R * sin(PI / n) + 0.06
	for j in range(n):
		var a := TAU * (float(j) + 0.5) / n
		var d := Vector3(cos(a), 0, sin(a))
		var bas := Basis(d, Vector3.UP, d.cross(Vector3.UP))
		var rm := (POOL_R + LIP_R) * 0.5
		BT.Kit.col_box(body, wxf, d * rm + Vector3(0, (LIP_H - skirt) * 0.5, 0), Vector3(LIP_R - POOL_R, LIP_H + skirt, chord), bas)
		var ra := (LIP_R + APRON_R) * 0.5
		var chord_a := 2.0 * APRON_R * sin(PI / n) + 0.06
		BT.Kit.col_box(body, wxf, d * ra + Vector3(0, (0.02 - skirt) * 0.5, 0), Vector3(APRON_R - LIP_R, 0.02 + skirt, chord_a), bas)


# ==============================================================================
# Sculpture
# ==============================================================================

static func _radial_xf(angle_deg: float) -> Transform3D:
	var a := deg_to_rad(angle_deg)
	var d := Vector3(cos(a), 0, sin(a))
	return Transform3D(Basis(d, Vector3.UP, d.cross(Vector3.UP)), Vector3.ZERO)


## Fin outline in fin-local (x = radial distance, y up), counter-clockwise: bottom, tail, concave sweep, flat top, inner edge.
static func _fin_poly(r_in: float, H: float, w_top: float, r_out: float, tail_h: float, p: float) -> PackedVector2Array:
	var poly := PackedVector2Array()
	poly.append(Vector2(r_in, -0.4))
	poly.append(Vector2(r_out, -0.4))
	var x0 := r_in + w_top
	var n := 18
	for i in range(n, 0, -1):
		var t := float(i) / float(n)
		poly.append(Vector2(lerpf(x0, r_out, t), tail_h + (H - 0.05 - tail_h) * pow(1.0 - t, p)))
	poly.append(Vector2(x0, H - 0.05))
	poly.append(Vector2(r_in, H))
	return poly


static func _fin_h(r_in: float, H: float, w_top: float, r_out: float, tail_h: float, p: float, x: float) -> float:
	var x0 := r_in + w_top
	if x <= x0:
		return H
	var t := clampf((x - x0) / (r_out - x0), 0.0, 1.0)
	return tail_h + (H - 0.05 - tail_h) * pow(1.0 - t, p)


## Tapered slab: polygon in (x, y); thickness th(y) = lerp(th0, th1, y / H), symmetric about z = 0.
static func _tapered_slab(k: Variant, key: String, poly: PackedVector2Array, H: float, th0: float, th1: float) -> void:
	var s := (th1 - th0) / (2.0 * H)
	var nf := Vector3(0, -s, 1).normalized()
	var nb := Vector3(0, -s, -1).normalized()
	var idx := Geometry2D.triangulate_polygon(poly)
	var cnt := poly.size()
	var zf := PackedFloat32Array()
	zf.resize(cnt)
	for i in range(cnt):
		zf[i] = 0.5 * (th0 + (th1 - th0) * poly[i].y / H)
	for t in range(0, idx.size(), 3):
		var a := idx[t]
		var b := idx[t + 1]
		var c := idx[t + 2]
		var pa := poly[a]
		var pb := poly[b]
		var pc := poly[c]
		k.tri(key, Vector3(pa.x, pa.y, zf[a]), Vector3(pb.x, pb.y, zf[b]), Vector3(pc.x, pc.y, zf[c]), nf, nf, nf,
			Vector2(-pa.x, -pa.y), Vector2(-pb.x, -pb.y), Vector2(-pc.x, -pc.y))
		k.tri(key, Vector3(pa.x, pa.y, -zf[a]), Vector3(pb.x, pb.y, -zf[b]), Vector3(pc.x, pc.y, -zf[c]), nb, nb, nb,
			Vector2(pa.x, -pa.y), Vector2(pb.x, -pb.y), Vector2(pc.x, -pc.y))
	# sides (polygon is CCW, so the outward 2D normal of edge d is (d.y, -d.x))
	var acc := 0.0
	for i in range(cnt):
		var i1 := (i + 1) % cnt
		var p0 := poly[i]
		var p1 := poly[i1]
		var e := p1 - p0
		var el := e.length()
		if el < 1e-4:
			continue
		var on := Vector3(e.y, -e.x, 0).normalized()
		k.face(key, [Vector3(p0.x, p0.y, zf[i]), Vector3(p1.x, p1.y, zf[i1]), Vector3(p1.x, p1.y, -zf[i1]), Vector3(p0.x, p0.y, -zf[i])], on,
			[Vector2(acc, -zf[i]), Vector2(acc + el, -zf[i1]), Vector2(acc + el, zf[i1]), Vector2(acc, zf[i])])
		acc += el


static func _fin(k: Variant, body: StaticBody3D, wxf: Transform3D, f: Array, skirt: float) -> void:
	var ang: float = f[0]
	var r_in: float = f[1]
	var H: float = f[2]
	var w_top: float = f[3]
	var r_out: float = f[4]
	var tail_h: float = f[5]
	var p: float = f[6]
	var th0: float = f[7]
	var th1: float = f[8]
	var relief: bool = f[9]
	var fxf := _radial_xf(ang)
	var cxf := wxf * fxf
	k.xf = fxf
	k.color = Color(1, 1, 1, 1)
	var poly := _fin_poly(r_in, H, w_top, r_out, tail_h, p)
	_tapered_slab(k, "stone", poly, H, th0, th1)
	# shallow lattice relief panels on both broad faces, lower inner zone (vertex alpha 0 = relief in the shader)
	if relief:
		var px0 := r_in + 0.25
		var px1 := r_in + minf((r_out - r_in) * 0.55, 3.2)
		var py0 := 0.95
		var py1 := minf(5.4, _fin_h(r_in, H, w_top, r_out, tail_h, p, px1) - 0.5)
		if py1 > py0 + 0.8:
			k.color = Color(1, 1, 1, 0)
			for sg: float in [1.0, -1.0]:
				var z0 := sg * (0.5 * (th0 + (th1 - th0) * py0 / H) + 0.015)
				var z1 := sg * (0.5 * (th0 + (th1 - th0) * py1 / H) + 0.015)
				k.face("stone", [Vector3(px0, py0, z0), Vector3(px1, py0, z0), Vector3(px1, py1, z1), Vector3(px0, py1, z1)],
					Vector3(0, 0, sg), [Vector2(-sg * px0, -py0), Vector2(-sg * px1, -py0), Vector2(-sg * px1, -py1), Vector2(-sg * px0, -py1)])
			k.color = Color(1, 1, 1, 1)
	# incised vertical channel on the inner edge face (dark slot)
	k.box_mm("stone_dark", Vector3(r_in - 0.02, 1.2, -0.07), Vector3(r_in + 0.02, H - 1.2, 0.07), true)
	# plinth under a low tail
	if tail_h < 2.0:
		var pa := maxf(r_in + 2.2, 4.6)
		var hw := th0 * 0.5 + 0.28
		_plinth(k, body, cxf, Vector3(pa, 0, -hw), Vector3(r_out + 0.45, 0.74, hw), 1, skirt)
	# collision: top block + tail strips (convex hulls in fin space)
	var x0 := r_in + w_top
	BT.Kit.col_box(body, cxf, Vector3((r_in + x0) * 0.5, H * 0.5, 0), Vector3(w_top, H, th0))
	var segs := 5
	for i in range(segs):
		var xa := lerpf(x0, r_out, float(i) / segs)
		var xb := lerpf(x0, r_out, float(i + 1) / segs)
		var ha := _fin_h(r_in, H, w_top, r_out, tail_h, p, xa)
		var hb := _fin_h(r_in, H, w_top, r_out, tail_h, p, xb)
		var pts := PackedVector3Array()
		for zz: float in [-th0 * 0.5, th0 * 0.5]:
			pts.append(Vector3(xa, 0, zz))
			pts.append(Vector3(xa, ha, zz))
			pts.append(Vector3(xb, hb, zz))
			pts.append(Vector3(xb, 0, zz))
		BT.Kit.col_convex(body, cxf, pts)


static func _swoop_wall(k: Variant, body: StaticBody3D, wxf: Transform3D, s: Array, skirt: float) -> void:
	# low curved wall: its tall end faces the jet and it sweeps down outward over the lip
	var r_in: float = s[1]
	var r_out: float = s[2]
	var H: float = s[3]
	var fxf := _radial_xf(s[0])
	var cxf := wxf * fxf
	k.xf = fxf
	k.color = Color(1, 1, 1, 1)
	var poly := PackedVector2Array()
	poly.append(Vector2(r_in, 0.3))
	poly.append(Vector2(r_out, 0.3))
	var n := 14
	for i in range(n, 0, -1):
		var t := float(i) / n
		poly.append(Vector2(lerpf(r_in + 0.3, r_out, t), 0.95 + (H - 0.95) * pow(1.0 - t, 2.0)))
	poly.append(Vector2(r_in, H))
	_tapered_slab(k, "stone", poly, H, 0.62, 0.42)
	var py1 := minf(2.6, H - 1.0)
	k.color = Color(1, 1, 1, 0)
	for sg: float in [1.0, -1.0]:
		var z0 := sg * (0.5 * (0.62 - 0.20 * 0.8 / H) + 0.015)
		k.face("stone", [Vector3(r_in + 0.3, 0.8, z0), Vector3(r_in + 2.4, 0.8, z0), Vector3(r_in + 0.3, py1, z0)],
			Vector3(0, 0, sg), [Vector2(-sg * (r_in + 0.3), -0.8), Vector2(-sg * (r_in + 2.4), -0.8), Vector2(-sg * (r_in + 0.3), -py1)])
	k.color = Color(1, 1, 1, 1)
	_plinth(k, body, cxf, Vector3(r_in - 0.4, 0, -0.62), Vector3(r_out + 0.4, 0.62, 0.62), 1, skirt)
	BT.Kit.col_box(body, cxf, Vector3((r_in + r_out) * 0.5, 1.4, 0), Vector3(r_out - r_in, 2.8, 0.62))


static func _plinth(k: Variant, body: StaticBody3D, wxf: Transform3D, mn: Vector3, mx: Vector3, holes_face: int,
		skirt: float) -> void:
	# low concrete plinth block on a shadow-gap recess, square cut-outs along its long faces
	var gap := 0.12
	k.box_mm("stone", Vector3(mn.x, mn.y + gap, mn.z), mx, true)
	k.box_mm("stone_dark", Vector3(mn.x + 0.10, mn.y - skirt, mn.z + 0.10), Vector3(mx.x - 0.10, mn.y + gap, mx.z - 0.10), true)
	BT.Kit.col_box(body, wxf, (Vector3(mn.x, mn.y - skirt, mn.z) + mx) * 0.5, mx - Vector3(mn.x, mn.y - skirt, mn.z))
	if holes_face == 0:
		return
	var hy := (mn.y + gap + mx.y) * 0.5 + 0.04
	var hs := 0.20
	var lx := mx.x - mn.x
	var lz := mx.z - mn.z
	if lx >= lz:
		var cnt := int(floor((lx - 0.6) / 0.95))
		for i in range(cnt):
			var x := mn.x + 0.3 + (lx - 0.6) * (float(i) + 0.5) / cnt
			for zz: float in [mn.z - 0.006, mx.z + 0.006 - 0.012]:
				k.box_mm("stone_dark", Vector3(x - hs * 0.5, hy - hs * 0.5, zz), Vector3(x + hs * 0.5, hy + hs * 0.5, zz + 0.012))
	else:
		var cnt2 := int(floor((lz - 0.6) / 0.95))
		for i in range(cnt2):
			var z := mn.z + 0.3 + (lz - 0.6) * (float(i) + 0.5) / cnt2
			for xx: float in [mn.x - 0.006, mx.x + 0.006 - 0.012]:
				k.box_mm("stone_dark", Vector3(xx, hy - hs * 0.5, z - hs * 0.5), Vector3(xx + 0.012, hy + hs * 0.5, z + hs * 0.5))


static func _nozzle(k: Variant, body: StaticBody3D, wxf: Transform3D) -> void:
	k.xf = Transform3D.IDENTITY
	k.color = Color(1, 1, 1, 1)
	k.cylinder("steel", Vector3(0, FLOOR_Y, 0), 0.40, 0.38, 2.45 - FLOOR_Y, 20, true, false)
	k.cylinder("steel", Vector3(0, 2.45, 0), 0.22, 0.16, 0.14, 12, true, false)
	BT.Kit.col_cyl(body, wxf, Vector3(0, FLOOR_Y, 0), 0.40, 2.45 - FLOOR_Y)
	# ring-jet nozzle stubs near the lip
	for a_deg: float in RING_JET_ANGLES:
		var a := deg_to_rad(a_deg)
		var d := Vector3(cos(a), 0, sin(a))
		k.cylinder("steel", d * (POOL_R - 1.0) + Vector3(0, FLOOR_Y, 0), 0.07, 0.06, WATER_Y + 0.06 - FLOOR_Y, 8, true, false)


# ==============================================================================
# Shared water utilities (Loeb / John Purdue Memorial use these via preload)
# ==============================================================================

static func stone_mat(c1: Color, c2: Color, wet_world_y: float = -1000.0, block := Vector2.ZERO, rough := 0.82) -> ShaderMaterial:
	return BT.shader_mat(SHADER_STONE, {"base_col": c1, "base_col2": c2, "block_size": block,
		"roughness_base": rough, "wet_line_y": wet_world_y})


static func water_mat(impact_a: Vector4, impact_b: Vector4) -> ShaderMaterial:
	return BT.shader_mat(SHADER_WATER, {"impact_a": impact_a, "impact_b": impact_b})


static func jet_mat(opacity: float, speed: float) -> ShaderMaterial:
	return BT.shader_mat(SHADER_JET, {"opacity": opacity, "speed": speed})


## Water surface rectangle (local to the kit's parent), UV metres.
static func water_rect(k: Variant, key: String, mn: Vector2, mx: Vector2, y: float) -> void:
	var nx := maxi(1, int(ceil((mx.x - mn.x) / 2.0)))
	var nz := maxi(1, int(ceil((mx.y - mn.y) / 2.0)))
	for j in range(nz):
		for i in range(nx):
			var x0 := lerpf(mn.x, mx.x, float(i) / nx)
			var x1 := lerpf(mn.x, mx.x, float(i + 1) / nx)
			var z0 := lerpf(mn.y, mx.y, float(j) / nz)
			var z1 := lerpf(mn.y, mx.y, float(j + 1) / nz)
			k.face(key, [Vector3(x0, y, z0), Vector3(x1, y, z0), Vector3(x1, y, z1), Vector3(x0, y, z1)], Vector3.UP)


## Water disc / annulus (local), UV metres.
static func water_disc(k: Variant, key: String, c: Vector3, r_in: float, r_out: float, segs: int) -> void:
	if r_in <= 0.001:
		for j in range(segs):
			var t0 := TAU * float(j) / segs
			var t1 := TAU * float(j + 1) / segs
			k.face(key, [c, c + Vector3(cos(t0), 0, sin(t0)) * r_out, c + Vector3(cos(t1), 0, sin(t1)) * r_out], Vector3.UP)
	else:
		k.annulus(key, c, r_in, r_out, 0.0, segs, true)


## Surface of revolution with jet UVs (u around 0..1*u_rep, v along the profile 0..1). prof: Array of Vector2(r, y).
static func jet_lathe(k: Variant, key: String, c: Vector3, prof: Array, segs: int, u_rep: float) -> void:
	var np := prof.size()
	var acc := PackedFloat32Array()
	acc.resize(np)
	acc[0] = 0.0
	for i in range(1, np):
		acc[i] = acc[i - 1] + ((prof[i] as Vector2) - (prof[i - 1] as Vector2)).length()
	var total := maxf(acc[np - 1], 1e-4)
	for i in range(np - 1):
		var pa: Vector2 = prof[i]
		var pb: Vector2 = prof[i + 1]
		var tg := pb - pa
		var n2 := Vector2(tg.y, -tg.x).normalized()
		if n2.x < 0.0:
			n2 = -n2
		for j in range(segs):
			var a0 := TAU * float(j) / segs
			var a1 := TAU * float(j + 1) / segs
			var d0 := Vector3(cos(a0), 0, sin(a0))
			var d1 := Vector3(cos(a1), 0, sin(a1))
			var p00 := c + d0 * pa.x + Vector3(0, pa.y, 0)
			var p01 := c + d1 * pa.x + Vector3(0, pa.y, 0)
			var p10 := c + d0 * pb.x + Vector3(0, pb.y, 0)
			var p11 := c + d1 * pb.x + Vector3(0, pb.y, 0)
			var n0 := d0 * n2.x + Vector3(0, n2.y, 0)
			var n1 := d1 * n2.x + Vector3(0, n2.y, 0)
			var u0 := float(j) / segs * u_rep
			var u1 := float(j + 1) / segs * u_rep
			var v0 := acc[i] / total
			var v1 := acc[i + 1] / total
			k.tri(key, p00, p01, p11, n0, n1, n1, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1))
			k.tri(key, p00, p11, p10, n0, n1, n0, Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1))


## Tube along a polyline (jet arcs). radii per point. UV u around, v along 0..1.
static func tube_path(k: Variant, key: String, pts: PackedVector3Array, radii: PackedFloat32Array, segs: int) -> void:
	var n := pts.size()
	if n < 2:
		return
	var acc := PackedFloat32Array()
	acc.resize(n)
	acc[0] = 0.0
	for i in range(1, n):
		acc[i] = acc[i - 1] + pts[i].distance_to(pts[i - 1])
	var total := maxf(acc[n - 1], 1e-4)
	var frames: Array = []
	for i in range(n):
		var t: Vector3
		if i == 0:
			t = pts[1] - pts[0]
		elif i == n - 1:
			t = pts[n - 1] - pts[n - 2]
		else:
			t = pts[i + 1] - pts[i - 1]
		t = t.normalized()
		var side := t.cross(Vector3.UP)
		if side.length() < 1e-3:
			side = t.cross(Vector3.RIGHT)
		side = side.normalized()
		var up := side.cross(t).normalized()
		frames.append([side, up])
	for i in range(n - 1):
		var fa: Array = frames[i]
		var fb: Array = frames[i + 1]
		for j in range(segs):
			var a0 := TAU * float(j) / segs
			var a1 := TAU * float(j + 1) / segs
			var da0: Vector3 = (fa[0] as Vector3) * cos(a0) + (fa[1] as Vector3) * sin(a0)
			var da1: Vector3 = (fa[0] as Vector3) * cos(a1) + (fa[1] as Vector3) * sin(a1)
			var db0: Vector3 = (fb[0] as Vector3) * cos(a0) + (fb[1] as Vector3) * sin(a0)
			var db1: Vector3 = (fb[0] as Vector3) * cos(a1) + (fb[1] as Vector3) * sin(a1)
			var p00 := pts[i] + da0 * radii[i]
			var p01 := pts[i] + da1 * radii[i]
			var p10 := pts[i + 1] + db0 * radii[i + 1]
			var p11 := pts[i + 1] + db1 * radii[i + 1]
			var u0 := float(j) / segs
			var u1 := float(j + 1) / segs
			var v0 := acc[i] / total
			var v1 := acc[i + 1] / total
			k.tri(key, p00, p01, p11, da0, da1, db1, Vector2(u0, v0), Vector2(u1, v0), Vector2(u1, v1))
			k.tri(key, p00, p11, p10, da0, db1, db0, Vector2(u0, v0), Vector2(u1, v1), Vector2(u0, v1))


## Ballistic arc points from p0 with velocity v0 until y <= y_end.
static func arc_points(p0: Vector3, v0: Vector3, y_end: float, steps: int) -> PackedVector3Array:
	var g := 9.81
	# time to hit y_end: p0.y + v0.y t - g/2 t^2 = y_end
	var a := -0.5 * g
	var b := v0.y
	var c := p0.y - y_end
	var disc := b * b - 4.0 * a * c
	var t_end := (-b - sqrt(maxf(disc, 0.0))) / (2.0 * a)
	var out := PackedVector3Array()
	for i in range(steps + 1):
		var t := t_end * float(i) / steps
		out.append(p0 + v0 * t + Vector3(0, -0.5 * g * t * t, 0))
	return out


## GPU spray particles (droplet billboard shader). Local position `pos` (child of an anchor).
static func spray_particles(pname: String, pos: Vector3, emit_r: float, vel: float, spread: float, amount: int,
		life: float, size: float) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.name = pname
	gp.position = pos
	gp.amount = amount
	gp.lifetime = life
	gp.preprocess = life
	gp.explosiveness = 0.0
	gp.randomness = 0.5
	gp.visibility_aabb = AABB(Vector3(-6, -10, -6), Vector3(12, 14, 12))
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = emit_r
	pm.direction = Vector3(0, 1, 0)
	pm.spread = spread
	pm.initial_velocity_min = vel * 0.6
	pm.initial_velocity_max = vel
	pm.gravity = Vector3(0, -9.8, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.5
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.0))
	grad.add_point(0.15, Color(1, 1, 1, 0.9))
	grad.set_color(grad.get_point_count() - 1, Color(1, 1, 1, 0.0))
	var gt := GradientTexture1D.new()
	gt.gradient = grad
	pm.color_ramp = gt
	gp.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = BT.shader_mat(SHADER_DROP, {"opacity": 0.5})
	gp.draw_pass_1 = q
	return gp
