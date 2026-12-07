class_name HovdeHallBuilder
extends RefCounted
## Frederick L. Hovde Hall of Administration (1937) — landmark builder (MAP team, landmarks-b).
##
## Contract (docs/pve/map/PLAN.md §5): `static func build(bldg: Dictionary) -> Node3D` returns a root Node3D at the
## world origin whose children are in WORLD coordinates (Bell Tower frame, +X east, +Z south, Y = terrain datum).
## The model is fitted to the real OSM footprint (way/75498146): a ~71 x 21 m symmetric red-brick block whose long
## axis runs NW-SE, facing NE onto Purdue Mall / the Engineering Fountain. Raised limestone basement + 3 floors,
## limestone water table / string course / cornice / quoins, red clay-tile hip roof, full-height limestone portico
## with six columns, entablature and triangular pediment topped by a gold-tipped finial, broad front stair.
##
## This file also hosts `Kit` / `Frame`, the small procedural mesh kit shared by the landmarks-b builders
## (PmuBuilder.gd, ElliottHallBuilder.gd, ArmstrongHallBuilder.gd preload this script and use `HK.Kit`).

const OSM_ID := "way/75498146"
const SHADER_PATH := "res://shaders/landmark_hovde_kit.gdshader"
const TERRAIN_PATH := "res://procgen/terrain/TerrainData.gd"
const FRONT_HINT := Vector2(0.771, -0.637)   # facade normal (NE, toward Purdue Mall)

# Heights above base_y (m)
const H_MAIN := 3.0          # main floor (top of front stair / portico floor)
const H_EAVE := 15.4         # top of main cornice
const ROOF_RISE := 4.2
const PED_BASE := 15.85      # pediment springing (top of portico entablature)
const PED_RISE := 4.0


static func footprint_fallback() -> PackedVector2Array:
	# OSM way/75498146 (projected with tools/map/geo.py latlon_to_world).
	return PackedVector2Array([
		Vector2(-15.68, -109.43), Vector2(-19.35, -106.4), Vector2(-17.48, -104.15), Vector2(-9.71, -94.78),
		Vector2(-8.86, -95.48), Vector2(-0.72, -85.65), Vector2(-1.54, -84.97), Vector2(-6.87, -80.57),
		Vector2(-9.24, -78.61), Vector2(-17.29, -71.97), Vector2(-25.4, -81.77), Vector2(-24.66, -82.38),
		Vector2(-34.31, -94.05), Vector2(-34.98, -93.5), Vector2(-37.37, -96.5), Vector2(-42.1, -102.21),
		Vector2(-44.56, -105.09), Vector2(-43.94, -105.61), Vector2(-53.27, -116.89), Vector2(-53.92, -116.36),
		Vector2(-62.47, -126.66), Vector2(-55.68, -132.27), Vector2(-54.23, -133.47), Vector2(-52.12, -135.21),
		Vector2(-45.36, -140.79), Vector2(-36.73, -130.38), Vector2(-37.61, -129.66), Vector2(-30.03, -120.52),
		Vector2(-28.29, -118.43), Vector2(-25.24, -120.96), Vector2(-20.21, -114.9),
	])


# ==============================================================================================================
# Public API
# ==============================================================================================================

## Cached: first call (or prewarm) builds a template; later calls return template.duplicate() (~1 ms).
static func build(bldg: Dictionary = {}) -> Node3D:
	return Kit.cached_build(Kit.bkey("hovde", bldg), _build_impl.bind(bldg))


## Off-main-thread warm-up: call at registry init / when the chunk is queued.
static func prewarm(bldg: Dictionary = {}) -> void:
	Kit.prewarm(Kit.bkey("hovde", bldg), _build_impl.bind(bldg))


## CampusLandmarkRegistry.prewarm_all() hook: non-blocking, builds the OSM-fitted template on a worker thread.
static func prewarm_async() -> void:
	Kit.prewarm_ids("hovde", [OSM_ID], _build_impl)


static func is_prewarm_done() -> bool:
	return Kit.tag_done("hovde")


static func _build_impl(bldg: Dictionary) -> Node3D:
	var root := Node3D.new()
	root.name = "HovdeHall"
	root.set_meta(&"landmark_id", &"hovde_hall")
	root.set_meta(&"osm_id", OSM_ID)
	var poly: PackedVector2Array = Kit.to_poly(bldg.get("footprint_xz", null))
	if poly.size() < 3:
		poly = footprint_fallback()
	poly = Kit.ccw(poly)
	var gm: Vector2 = Kit.ground_min_max(bldg, poly)
	var base: float = gm.x + clampf(gm.y - gm.x, 0.0, 0.6)
	var y0: float = gm.x - 0.4

	# ---- frame: long axis of the minimum-area OBB, oriented so +n faces the Mall ----
	var obb: Dictionary = Kit.obb_frame(poly, FRONT_HINT)
	var f: Frame = obb.frame
	var amin: float = obb.amin
	var amax: float = obb.amax
	var dmin: float = obb.dmin
	var dmax: float = obb.dmax
	# Portico = footprint vertices at the very front.
	var pa0 := INF
	var pa1 := -INF
	for p in poly:
		var l: Vector2 = Kit.to_local(f, p)
		if l.y > dmax - 0.6:
			pa0 = minf(pa0, l.x)
			pa1 = maxf(pa1, l.x)
	var d_rec_lo := INF
	var d_rec_hi := -INF
	for p in poly:
		var l: Vector2 = Kit.to_local(f, p)
		if (absf(l.x - pa0) < 0.4 or absf(l.x - pa1) < 0.4) and l.y < dmax - 1.0 and l.y > 0.0:
			d_rec_lo = minf(d_rec_lo, l.y)
			d_rec_hi = maxf(d_rec_hi, l.y)
	if not is_finite(d_rec_lo):
		d_rec_lo = dmax - 4.0
		d_rec_hi = dmax - 4.0
	var ac: float = (pa0 + pa1) * 0.5
	root.set_meta(&"front_center", f.p(ac, base + H_MAIN, dmax))
	root.set_meta(&"facing", Vector3(f.n.x, 0.0, f.n.z))

	var k := Kit.new()
	_define_materials(k)
	var bh := func(h: float) -> float: return base + h

	# ---- brick body with windows (portico edges skipped) ----
	var skip := func(p0: Vector2, p1: Vector2) -> bool:
		var m: Vector2 = Kit.to_local(f, (p0 + p1) * 0.5)
		return m.x > pa0 - 0.3 and m.x < pa1 + 0.3 and m.y > d_rec_hi + 0.4
	var win := {
		"glass_key": "glass", "frame_key": "frame", "reveal_key": "limestone", "sill_key": "limestone",
		"depth": 0.22, "frame_w": 0.075, "mull_v": 1, "mull_h": 1, "sill_proj": 0.09, "lintel_key": "limestone",
		"keystone": true,
	}
	k.facade_ring(poly, {
		"wall_key": "brick", "y0": y0, "y1": bh.call(H_EAVE - 0.5), "wall_h0": bh.call(0.55),
		"bay": 3.45, "margin": 1.5, "min_edge": 4.0, "skip_edge": skip, "win": win,
		"rows": [
			{"sill": bh.call(0.75), "h": 1.7, "w": 1.35, "mull_h": 1},
			{"sill": bh.call(3.85), "h": 2.55, "w": 1.5, "mull_h": 2, "head_cap": true},
			{"sill": bh.call(7.8), "h": 2.3, "w": 1.5, "mull_h": 2},
			{"sill": bh.call(11.35), "h": 2.0, "w": 1.45, "mull_h": 1},
		],
		"plinth": {"key": "limestone", "y1": bh.call(0.55), "proj": 0.07},
		"belts": [
			{"key": "limestone", "y": bh.call(2.8), "h": 0.42, "proj": 0.09},
			{"key": "limestone", "y": bh.call(7.25), "h": 0.26, "proj": 0.06},
			{"key": "limestone", "y": bh.call(H_EAVE - 1.1), "h": 0.6, "proj": 0.03},
			{"key": "limestone", "y": bh.call(H_EAVE - 0.5), "h": 0.5, "proj": 0.42},
		],
		"quoins": {"key": "limestone", "h0": bh.call(3.25), "h1": bh.call(H_EAVE - 1.1), "course": 0.42,
			"long": 1.05, "short": 0.6, "proj": 0.035, "min_edge": 6.0},
	})

	# ---- hip roof (red clay tile) ----
	var front_roof_d: float = dmax - 4.0 + 1.1
	k.hip_roof("tile", f, amin - 0.45, amax + 0.45, dmin - 0.45, front_roof_d + 0.45, bh.call(H_EAVE), ROOF_RISE,
		"soffit", true)

	# ---- portico ----
	_build_portico(k, f, base, y0, pa0, pa1, d_rec_lo, d_rec_hi, dmax, ac)

	# ---- collision: body prism with the portico carved back to the recessed wall ----
	var cpoly := PackedVector2Array()
	for p in poly:
		var l: Vector2 = Kit.to_local(f, p)
		if l.x > pa0 - 0.3 and l.x < pa1 + 0.3 and l.y > d_rec_hi + 0.4:
			l.y = d_rec_lo
		var w2: Vector2 = f.xz(l.x, l.y)
		if cpoly.size() == 0 or cpoly[cpoly.size() - 1].distance_to(w2) > 0.05:
			cpoly.append(w2)
	if cpoly.size() > 3 and cpoly[0].distance_to(cpoly[cpoly.size() - 1]) < 0.05:
		cpoly.remove_at(cpoly.size() - 1)
	k.col_prism(cpoly, y0, bh.call(H_EAVE))
	k.col_fbox(f, amin, amax, bh.call(H_EAVE), bh.call(H_EAVE + ROOF_RISE * 0.6), dmin + 3.0, front_roof_d - 3.0)

	var mi: MeshInstance3D = k.finish(root, "HovdeHall")
	root.set_meta(&"tri_count", k.tris)
	mi.set_meta(&"tri_count", k.tris)
	return root


## Legacy entry points (old hard-coded layout) — kept compiling; they now build the OSM-fitted model.
static func build_hovde(_world_pos: Vector3 = Vector3.ZERO) -> Node3D:
	return build({})


static func build_hovde_hall(_world_pos: Vector3 = Vector3.ZERO) -> Node3D:
	return build({})


static func clear_mesh_cache() -> void:
	Kit.clear_cache()


## MAIN THREAD. Waits for in-flight hall-kit prewarm tasks, then frees the cached template trees
## (Hovde / PMU / Union Club / Armstrong / Elliott; never in the scene tree). Called from
## CampusLandmarkRegistry.clear_cache() at world teardown. Without it the 5 templates (+ their
## StaticBody3D/MeshInstance3D/OmniLight3D RIDs) were orphaned into engine finalize.
static func clear_build_cache() -> void:
	Kit.clear_build_cache()


# ==============================================================================================================
# Hovde internals
# ==============================================================================================================

static func _define_materials(k: Kit) -> void:
	k.define("brick", Kit.mat_srgb("hovde_brick", 0, Color(0.56, 0.255, 0.185), Color(0.45, 0.19, 0.15), 0.88, 0.0,
		Vector2(0.215, 0.077), 0.011, Color(0.64, 0.60, 0.53), 1.0, 0.2, 0.4))
	k.define("limestone", Kit.mat_srgb("hovde_limestone", 1, Color(0.80, 0.75, 0.64), Color(0.72, 0.67, 0.56), 0.8, 0.0,
		Vector2(1.2, 0.46), 0.008, Color(0.66, 0.60, 0.50), 0.6, 0.18, 0.3))
	k.define("stone", Kit.mat_srgb("hovde_stone", 9, Color(0.82, 0.77, 0.66), Color(0.74, 0.69, 0.58), 0.7, 0.0,
		Vector2(1.0, 1.0), 0.0, Color(0.7, 0.66, 0.57), 0.0, 0.12, 0.25))
	# Linear-space albedo (shader uniforms are not source_color): deep red clay tile as in hovde_hall_1/2.
	k.define("tile", Kit.mat_srgb("hovde_tile", 2, Color(0.64, 0.27, 0.19), Color(0.54, 0.22, 0.16), 0.78, 0.0,
		Vector2(0.26, 0.38), 0.0, Color(0.4, 0.2, 0.1), 1.6, 0.25, 0.5))
	k.define("glass", Kit.mat("hovde_glass", 4, Color(0.11, 0.15, 0.19), Color(1.0, 0.8, 0.55), 0.06, 0.3))
	k.define("frame", Kit.mat("hovde_frame", 6, Color(0.90, 0.90, 0.87), Color(0.9, 0.9, 0.87), 0.5))
	k.define("soffit", Kit.mat("hovde_soffit", 6, Color(0.78, 0.74, 0.66), Color(0.78, 0.74, 0.66), 0.8))
	k.define("gold", Kit.mat("hovde_gold", 7, Color(1.0, 0.78, 0.36), Color(0.86, 0.64, 0.28), 0.28, 1.0))
	k.define("door", Kit.mat("hovde_door", 4, Color(0.07, 0.08, 0.09), Color(1.0, 0.8, 0.55), 0.12, 0.2))


static func _build_portico(k: Kit, f: Frame, base: float, y0: float, pa0: float, pa1: float, d_lo: float,
		d_hi: float, dmax: float, ac: float) -> void:
	var hp: float = base + H_MAIN
	var top_e: float = base + PED_BASE
	# Podium (portico floor) — limestone, from below grade to the main floor.
	k.fbox("limestone", f, pa0, pa1, y0, hp, d_lo - 0.5, dmax)
	k.fbox("stone", f, pa0 - 0.05, pa1 + 0.05, hp - 0.3, hp, dmax - 0.02, dmax + 0.08)
	k.col_fbox(f, pa0, pa1, y0, hp, d_lo - 0.5, dmax)

	# Recessed limestone wall behind the colonnade (3 doors + windows, 5 bays).
	var wall_d: float = d_hi
	var n_bays := 5
	var col_a0: float = pa0 + 0.95
	var col_a1: float = pa1 - 0.95
	var step: float = (col_a1 - col_a0) / float(n_bays)
	var openings: Array = []
	var wopt := {
		"glass_key": "glass", "frame_key": "frame", "reveal_key": "limestone", "sill_key": "limestone",
		"depth": 0.25, "frame_w": 0.075, "mull_v": 1, "mull_h": 2, "sill_proj": 0.06,
	}
	for i in n_bays:
		var a: float = col_a0 + step * (float(i) + 0.5)
		if i >= 1 and i <= 3:
			var dopt := wopt.duplicate()
			dopt["glass_key"] = "door"
			dopt["mull_v"] = 1
			dopt["mull_h"] = 1
			dopt["arch"] = false
			openings.append(k.window(f, a, hp, 1.75, 3.35, wall_d, dopt))
			# transom
			openings.append(k.window(f, a, hp + 3.55, 1.75, 0.75, wall_d, wopt))
		else:
			openings.append(k.window(f, a, base + 3.85, 1.45, 2.55, wall_d, wopt))
		openings.append(k.window(f, a, base + 7.8, 1.45, 2.3, wall_d, wopt))
		openings.append(k.window(f, a, base + 11.35, 1.45, 2.0, wall_d, wopt))
	k.wall_openings("limestone", f, pa0, pa1, hp, top_e - 1.8, wall_d, openings)
	# jambs where the recessed wall meets the wings (footprint has 8.1 / 8.9 m set-backs)
	k.fbox("limestone", f, pa0 - 0.6, pa0, hp, top_e - 1.8, d_lo - 0.4, wall_d)
	k.fbox("limestone", f, pa1, pa1 + 0.6, hp, top_e - 1.8, d_lo - 0.4, wall_d)
	k.col_fbox(f, pa0, pa1, hp, top_e, d_lo - 0.6, wall_d)
	# Pilasters behind the end columns.
	for a in [col_a0, col_a1]:
		k.fbox("stone", f, a - 0.55, a + 0.55, hp, top_e - 1.8, wall_d, wall_d + 0.22)

	# Six columns (Corinthian-type capitals as in the photos).
	var d_col: float = dmax - 0.95
	for i in 6:
		var a: float = col_a0 + (col_a1 - col_a0) * float(i) / 5.0
		_column(k, f.p(a, hp, d_col), base + 13.95, f)
		k.col_box(f.p(a, (hp + top_e) * 0.5, d_col), f.basis(), Vector3(1.1, top_e - hp, 1.1))

	# Entablature: architrave / frieze / cornice, wrapping the portico front and sides.
	var e0: float = base + 13.95
	k.fbox("stone", f, pa0 - 0.05, pa1 + 0.05, e0, e0 + 0.7, d_lo, dmax - 0.15)
	k.fbox("limestone", f, pa0 - 0.1, pa1 + 0.1, e0 + 0.7, e0 + 1.35, d_lo, dmax - 0.1)
	k.fbox("stone", f, pa0 - 0.4, pa1 + 0.4, e0 + 1.35, top_e, d_lo, dmax + 0.3)
	k.fbox("stone", f, pa0 - 0.25, pa1 + 0.25, e0 + 1.35, e0 + 1.55, d_lo, dmax + 0.16)
	# dentil course under the cornice
	var nd := int((pa1 - pa0) / 0.36)
	for i in nd:
		var a: float = pa0 + 0.1 + (pa1 - pa0 - 0.2) * (float(i) + 0.5) / float(nd)
		k.fbox("stone", f, a - 0.09, a + 0.09, e0 + 1.55, e0 + 1.72, dmax - 0.1, dmax + 0.12)

	# Pediment: limestone tympanum block, raking cornices, clay-tile gable roof, gold-tipped finial.
	var pw: float = (pa1 - pa0) * 0.5 + 0.4
	var apex: float = top_e + PED_RISE
	var tri_prof := PackedVector2Array([Vector2(-pw + 0.35, top_e), Vector2(pw - 0.35, top_e), Vector2(0.0, apex - 0.3)])
	k.extrude_profile_ah("limestone", f, ac, tri_prof, d_lo, dmax - 0.25)
	var slope_len: float = sqrt(pw * pw + PED_RISE * PED_RISE)
	var ang: float = atan2(PED_RISE, pw)
	for s in [-1.0, 1.0]:
		var mid_a: float = ac + s * pw * 0.5
		var mid_h: float = top_e + PED_RISE * 0.5
		var along: Vector3 = (f.u * (-s) * pw + Vector3.UP * PED_RISE).normalized()
		var upn: Vector3 = along.cross(f.n).normalized()
		if upn.y < 0.0:
			upn = -upn
		var c: Vector3 = f.p(mid_a, mid_h + 0.18, (d_lo + dmax + 0.3) * 0.5)
		k.box("stone", c, along * (slope_len * 0.5 + 0.35), upn * 0.27, f.n * ((dmax + 0.3 - d_lo) * 0.5))
		# tile slope behind the pediment
		var t0: Vector3 = f.p(ac, apex + 0.42, dmax + 0.2)
		var t1: Vector3 = f.p(ac + s * (pw + 0.35), top_e + 0.2, dmax + 0.2)
		var t2: Vector3 = f.p(ac + s * (pw + 0.35), top_e + 0.2, d_lo - 6.0)
		var t3: Vector3 = f.p(ac, apex + 0.42, d_lo - 6.0)
		k.quad("tile", t0, t1, t2, t3, Vector3.UP)
	var _unused := ang
	# Finial (acroterion) with gold tip.
	k.fbox("stone", f, ac - 0.35, ac + 0.35, apex - 0.1, apex + 0.75, dmax - 0.1, dmax + 0.45)
	k.cyl("stone", f.p(ac, apex + 0.75, dmax + 0.18), 0.3, 0.18, 0.35, 10)
	k.sphere("gold", f.p(ac, apex + 1.32, dmax + 0.18), 0.22, 6, 10)
	k.cyl("gold", f.p(ac, apex + 1.48, dmax + 0.18), 0.08, 0.0, 0.5, 8)

	# Front stair from grade to the portico floor, with limestone cheek walls.
	var foot_d0: float = dmax
	var g_foot: float = Kit.ground_y(f.p(ac, 0.0, dmax + 6.0), base)
	var rise: float = maxf(hp - g_foot, 0.4)
	var n_steps: int = maxi(int(round(rise / 0.175)), 2)
	var rr: float = rise / float(n_steps)
	var run := 0.36
	var sa0: float = ac - 6.3
	var sa1: float = ac + 6.3
	for i in n_steps:
		var top: float = g_foot + rr * float(i + 1)
		var dd: float = foot_d0 + run * float(n_steps - 1 - i) + run
		k.fbox("limestone", f, sa0, sa1, g_foot - 0.5, top, foot_d0 - 0.2, dd, Color.WHITE, true)
	var d_end: float = foot_d0 + run * float(n_steps)
	for side in [[sa0 - 0.75, sa0], [sa1, sa1 + 0.75]]:
		var prof := PackedVector2Array([
			Vector2(foot_d0 - 0.2, g_foot - 0.5), Vector2(d_end + 1.1, g_foot - 0.5), Vector2(d_end + 1.1, g_foot + 1.15),
			Vector2(d_end, g_foot + 1.15), Vector2(foot_d0, hp + 0.95), Vector2(foot_d0 - 0.2, hp + 0.95),
		])
		k.extrude_profile_dh("limestone", f, side[0], side[1], prof)
		k.col_fbox(f, side[0], side[1], g_foot, g_foot + 1.15, foot_d0, d_end + 1.1)
		# handrail posts / railing (white metal like the photo)
	for ra in [ac - 2.2, ac + 2.2]:
		var r0: Vector3 = f.p(ra, hp + 0.95, foot_d0 + 0.2)
		var r1: Vector3 = f.p(ra, g_foot + 0.95, d_end - 0.2)
		var dir: Vector3 = r1 - r0
		k.box("frame", (r0 + r1) * 0.5, dir * 0.5, Vector3.UP * 0.025, f.u * 0.025)
		for t in [0.0, 0.5, 1.0]:
			var pp: Vector3 = r0.lerp(r1, t)
			k.box("frame", pp - Vector3.UP * 0.475, f.u * 0.025, Vector3.UP * 0.475, f.n * 0.025)
	# walkable ramp collision over the steps
	k.col_ramp(f, sa0, sa1, foot_d0, hp, d_end, g_foot)

	# Walk pedestals with domed caps (pairs flanking the walk, as in the photos).
	var ped_d: float = d_end + 9.5
	for pa in [ac - 4.9, ac - 3.75, ac + 3.75, ac + 4.9]:
		var gy: float = Kit.ground_y(f.p(pa, 0.0, ped_d), g_foot)
		k.fbox("limestone", f, pa - 0.36, pa + 0.36, gy - 0.3, gy + 0.95, ped_d - 0.36 + (0.9 if absf(pa - ac) > 4.0 else 0.0), ped_d + 0.36 + (0.9 if absf(pa - ac) > 4.0 else 0.0))
		var dz: float = 0.9 if absf(pa - ac) > 4.0 else 0.0
		k.fbox("stone", f, pa - 0.42, pa + 0.42, gy + 0.95, gy + 1.08, ped_d - 0.42 + dz, ped_d + 0.42 + dz)
		k.sphere("stone", f.p(pa, gy + 1.08, ped_d + dz), 0.33, 4, 10, Color.WHITE, true)
		k.col_box(f.p(pa, gy + 0.5, ped_d + dz), f.basis(), Vector3(0.8, 1.4, 0.8))


static func _column(k: Kit, foot: Vector3, top_y: float, f: Frame) -> void:
	# Attic base: plinth + two tori; entasis shaft in 3 frusta; bell capital with leaf rings + abacus.
	var y: float = foot.y
	k.box("stone", foot + Vector3(0, 0.12, 0), f.u * 0.72, Vector3.UP * 0.12, f.n * 0.72)
	k.cyl("stone", foot + Vector3(0, 0.24, 0), 0.68, 0.64, 0.12, 16)
	k.cyl("stone", foot + Vector3(0, 0.36, 0), 0.62, 0.57, 0.12, 16)
	var cap_h := 1.05
	var aba_h := 0.24
	var shaft0: float = y + 0.48
	var shaft1: float = top_y - cap_h - aba_h
	var hs: float = shaft1 - shaft0
	var r := [0.565, 0.565, 0.53, 0.475]
	var hs3: float = hs / 3.0
	for i in 3:
		k.cyl("stone", Vector3(foot.x, shaft0 + hs3 * float(i), foot.z), r[i], r[i + 1], hs3, 16, Color.WHITE, false)
	k.cyl("stone", Vector3(foot.x, shaft1 - 0.02, foot.z), 0.52, 0.5, 0.1, 16, Color.WHITE, false)
	var cb: float = shaft1 + 0.08
	k.cyl("stone", Vector3(foot.x, cb, foot.z), 0.48, 0.62, cap_h, 12, Color(0.96, 0.95, 0.92), false)
	k.cyl("stone", Vector3(foot.x, cb + 0.05, foot.z), 0.56, 0.6, 0.32, 8, Color(0.93, 0.92, 0.88), false, 0.39)
	k.cyl("stone", Vector3(foot.x, cb + 0.42, foot.z), 0.6, 0.66, 0.32, 8, Color(0.93, 0.92, 0.88), false, 0.0)
	# corner volutes
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var vp: Vector3 = Vector3(foot.x, cb + cap_h - 0.2, foot.z) + f.u * (sx * 0.58) + f.n * (sz * 0.58)
			k.sphere("stone", vp, 0.13, 3, 6)
	k.box("stone", Vector3(foot.x, top_y - aba_h * 0.5, foot.z), f.u * 0.8, Vector3.UP * (aba_h * 0.5), f.n * 0.8)


# ==============================================================================================================
# Frame — local building frame (a along facade, h up, d outward)
# ==============================================================================================================

class Frame:
	extends RefCounted
	var o: Vector3
	var u: Vector3
	var n: Vector3

	func _init(origin: Vector3, along: Vector3) -> void:
		o = Vector3(origin.x, 0.0, origin.z)
		u = Vector3(along.x, 0.0, along.z).normalized()
		n = Vector3(u.z, 0.0, -u.x)

	func p(a: float, h: float, d: float) -> Vector3:
		return o + u * a + Vector3(0.0, h, 0.0) + n * d

	func xz(a: float, d: float) -> Vector2:
		var q: Vector3 = o + u * a + n * d
		return Vector2(q.x, q.z)

	func basis() -> Basis:
		return Basis(u, Vector3.UP, -n)


# ==============================================================================================================
# Kit — tiny procedural mesh kit (multi-surface ArrayMesh + StaticBody3D), world-space geometry
# ==============================================================================================================

class Kit:
	extends RefCounted

	static var _shader: Shader = null
	static var _mats: Dictionary = {}
	static var _terrain: Variant = null
	static var _terrain_tried: bool = false
	static var _mlock: Mutex = Mutex.new()
	static var _block: Mutex = Mutex.new()
	static var _bcache: Dictionary = {}   # key -> Node3D template (never added to the tree)
	static var _btasks: Dictionary = {}   # key -> WorkerThreadPool task id

	var _st: Dictionary = {}
	var _mat: Dictionary = {}
	var _order: Array = []
	var col_faces: PackedVector3Array = PackedVector3Array()
	var col_boxes: Array = []
	var tris: int = 0

	# ---------------------------------------------------------------- materials / data helpers
	static func clear_cache() -> void:
		_mats.clear()

	## Same as mat() but the colours are authored in sRGB (photo-picked / BuildingMaterials palette) and converted to
	## linear here, because the kit shader's albedo uniforms are linear (not source_color).
	static func mat_srgb(cache_key: String, mode: int, a: Color, a2: Color, rough: float, metal: float = 0.0,
			unit: Vector2 = Vector2(0.215, 0.077), joint: float = 0.011, jcol: Color = Color(0.72, 0.68, 0.62),
			bump: float = 1.0, grime: float = 0.22, variation: float = 0.35) -> ShaderMaterial:
		return mat(cache_key, mode, a.srgb_to_linear(), a2.srgb_to_linear(), rough, metal, unit, joint,
			jcol.srgb_to_linear(), bump, grime, variation)

	static func mat(cache_key: String, mode: int, a: Color, a2: Color, rough: float, metal: float = 0.0,
			unit: Vector2 = Vector2(0.215, 0.077), joint: float = 0.011, jcol: Color = Color(0.72, 0.68, 0.62),
			bump: float = 1.0, grime: float = 0.22, variation: float = 0.35) -> ShaderMaterial:
		_mlock.lock()
		if _mats.has(cache_key):
			var cm: ShaderMaterial = _mats[cache_key]
			_mlock.unlock()
			return cm
		if _shader == null:
			_shader = load(HovdeHallBuilder.SHADER_PATH) as Shader
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("mode", mode)
		m.set_shader_parameter("albedo", Vector3(a.r, a.g, a.b))
		m.set_shader_parameter("albedo2", Vector3(a2.r, a2.g, a2.b))
		m.set_shader_parameter("joint_color", Vector3(jcol.r, jcol.g, jcol.b))
		m.set_shader_parameter("roughness_base", rough)
		m.set_shader_parameter("metallic_base", metal)
		m.set_shader_parameter("unit_size", unit)
		m.set_shader_parameter("joint_width", joint)
		m.set_shader_parameter("bump_strength", bump)
		m.set_shader_parameter("grime", grime)
		m.set_shader_parameter("variation", variation)
		_mats[cache_key] = m
		_mlock.unlock()
		return m

	# ---------------------------------------------------------------- build cache + off-main-thread prewarm
	# Chunks are built on the main thread (25 ms budget). Each landmark build() goes through cached_build():
	# the first result is kept as a template (never in the tree) and every call returns template.duplicate()
	# (meshes/shapes shared; ~1 ms). prewarm() builds the template on a WorkerThreadPool thread ahead of time,
	# so the chunk's main-thread cost is just the duplicate (waits for the task if still running).
	static func bkey(tag: String, bldg: Dictionary) -> String:
		# Terrain is static, so geometry depends only on id + footprint source (OSM ring vs hard-coded fallback);
		# ground_min/max passed by the extruder are computed from the same TerrainData as Kit.ground_min_max().
		var has_fp: bool = bldg.has("footprint_xz") or bldg.has("outer_ring")
		return "%s|%s|%s" % [tag, str(bldg.get("id", "")), "osm" if has_fp else "fb"]

	# ---- campus_osm.json lookup (parsed once, on whichever thread asks first; mutex-guarded) ----
	const OSM_JSON := "res://data/purdue/campus_osm.json"
	static var _olock: Mutex = Mutex.new()
	static var _osm_by_id: Dictionary = {}
	static var _osm_loaded: bool = false

	static func osm_bldg(id: String) -> Dictionary:
		_olock.lock()
		if not _osm_loaded:
			_osm_loaded = true
			if FileAccess.file_exists(OSM_JSON):
				var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(OSM_JSON))
				var list: Array = []
				if data is Dictionary:
					list = (data as Dictionary).get("buildings", [])
				elif data is Array:
					list = data
				for b: Variant in list:
					if b is Dictionary:
						var bid: String = str((b as Dictionary).get("id", ""))
						if bid.begins_with("way/") or bid.begins_with("relation/"):
							_osm_by_id[bid] = b
		var r: Dictionary = _osm_by_id.get(id, {})
		_olock.unlock()
		return r

	## No-arg prewarm used by CampusLandmarkRegistry.prewarm_all(): one WorkerThreadPool task per id that looks the
	## building up in campus_osm.json and builds the template under the same key build(bldg) will use.
	static func prewarm_ids(tag: String, ids: Array, impl: Callable) -> void:
		terrain()   # lazy terrain load stays on the calling (main) thread
		for id: String in ids:
			var key: String = "%s|%s|osm" % [tag, id]
			_block.lock()
			if _bcache.has(key) or _btasks.has(key):
				_block.unlock()
				continue
			var job := func() -> void:
				var b: Dictionary = osm_bldg(id)
				if b.is_empty():
					return
				var r: Node3D = impl.call(b)
				if r != null:
					_block.lock()
					_bcache[key] = r
					_block.unlock()
			_btasks[key] = WorkerThreadPool.add_task(job, false, "landmark_prewarm " + key)
			_block.unlock()

	## True when no prewarm task for this tag is still running (completed tasks are reaped here; main thread).
	static func tag_done(tag: String) -> bool:
		var pre: String = tag + "|"
		_block.lock()
		var keys: Array = _btasks.keys()
		_block.unlock()
		for k: String in keys:
			if not k.begins_with(pre):
				continue
			_block.lock()
			var tid: int = int(_btasks.get(k, -1))
			_block.unlock()
			if tid < 0:
				continue
			if not WorkerThreadPool.is_task_completed(tid):
				return false
			WorkerThreadPool.wait_for_task_completion(tid)
			_block.lock()
			_btasks.erase(k)
			_block.unlock()
		return true

	static func cached_build(key: String, builder: Callable) -> Node3D:
		_block.lock()
		var tid: int = int(_btasks.get(key, -1))
		_block.unlock()
		if tid >= 0:
			WorkerThreadPool.wait_for_task_completion(tid)
			_block.lock()
			_btasks.erase(key)
			_block.unlock()
		_block.lock()
		var tpl: Node3D = _bcache.get(key, null)
		_block.unlock()
		if tpl == null:
			tpl = builder.call()
			if tpl == null:
				return null
			_block.lock()
			_bcache[key] = tpl
			_block.unlock()
		return tpl.duplicate() as Node3D

	static func prewarm(key: String, builder: Callable) -> void:
		terrain()   # lazy terrain load stays on the calling (main) thread
		_block.lock()
		if _bcache.has(key) or _btasks.has(key):
			_block.unlock()
			return
		var job := func() -> void:
			var r: Node3D = builder.call()
			if r != null:
				_block.lock()
				_bcache[key] = r
				_block.unlock()
		_btasks[key] = WorkerThreadPool.add_task(job, false, "landmark_prewarm " + key)
		_block.unlock()

	static func is_warm(key: String) -> bool:
		_block.lock()
		var ok: bool = _bcache.has(key)
		var tid: int = int(_btasks.get(key, -1))
		_block.unlock()
		return ok and (tid < 0 or WorkerThreadPool.is_task_completed(tid))

	## MAIN THREAD, idempotent. Joins every prewarm task (re-checking until none is left, since a task may be
	## added while we wait), then detaches the templates under the lock and frees them outside it.
	static func clear_build_cache() -> void:
		for _pass in 4:
			_block.lock()
			var pending: Array = _btasks.values()
			_btasks.clear()
			_block.unlock()
			if pending.is_empty():
				break
			for t in pending:
				var tid: int = int(t)
				if tid >= 0:
					WorkerThreadPool.wait_for_task_completion(tid)
		_block.lock()
		var tpls: Array = _bcache.values()
		_bcache.clear()
		_block.unlock()
		for v in tpls:
			if is_instance_valid(v) and v is Node and not (v as Node).is_inside_tree():
				(v as Node).free()

	static func terrain() -> Variant:
		if not _terrain_tried:
			_terrain_tried = true
			if ResourceLoader.exists(HovdeHallBuilder.TERRAIN_PATH):
				var s: Variant = load(HovdeHallBuilder.TERRAIN_PATH)
				if s != null:
					var ok: bool = s.ensure_loaded()
					if ok:
						_terrain = s
		return _terrain

	static func ground_y(p: Vector3, fallback: float) -> float:
		var t: Variant = terrain()
		if t == null:
			return fallback
		return t.height_at(p.x, p.z)

	static func ground_min_max(bldg: Dictionary, poly: PackedVector2Array) -> Vector2:
		if bldg.has("ground_min_y") and bldg.has("ground_max_y"):
			return Vector2(float(bldg["ground_min_y"]), float(bldg["ground_max_y"]))
		var t: Variant = terrain()
		if t != null:
			return t.min_max_under_polygon(poly)
		var b: float = float(bldg.get("base_y", 0.0))
		return Vector2(b, b)

	static func to_poly(v: Variant) -> PackedVector2Array:
		var out := PackedVector2Array()
		if v == null:
			return out
		if v is PackedVector2Array:
			out = v
		elif v is Array:
			for q in v:
				if q is Vector2:
					out.append(q)
				elif q is Array and q.size() >= 2:
					out.append(Vector2(float(q[0]), float(q[1])))
				elif q is Dictionary and q.has("x"):
					out.append(Vector2(float(q["x"]), float(q.get("z", q.get("y", 0.0)))))
		if out.size() > 3 and out[0].distance_to(out[out.size() - 1]) < 0.01:
			out.remove_at(out.size() - 1)
		return out

	static func signed_area(poly: PackedVector2Array) -> float:
		var s := 0.0
		var n := poly.size()
		for i in n:
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % n]
			s += a.x * b.y - b.x * a.y
		return s * 0.5

	static func ccw(poly: PackedVector2Array) -> PackedVector2Array:
		# "CCW" in the (x, z) math sense -> outward edge normal = (e.z, -e.x).
		if signed_area(poly) < 0.0:
			var r := poly.duplicate()
			r.reverse()
			return r
		return poly

	static func to_local(f: Frame, p: Vector2) -> Vector2:
		var dx: float = p.x - f.o.x
		var dz: float = p.y - f.o.z
		return Vector2(dx * f.u.x + dz * f.u.z, dx * f.n.x + dz * f.n.z)

	## Minimum-area oriented bounding box; returns {frame, amin, amax, dmin, dmax} with frame.n closest to hint.
	static func obb_frame(poly: PackedVector2Array, hint: Vector2) -> Dictionary:
		var best_area := INF
		var best_dir := Vector2(1, 0)
		var n := poly.size()
		for i in n:
			var e: Vector2 = poly[(i + 1) % n] - poly[i]
			if e.length() < 1.0:
				continue
			var u: Vector2 = e.normalized()
			var v := Vector2(u.y, -u.x)
			var a0 := INF
			var a1 := -INF
			var b0 := INF
			var b1 := -INF
			for p in poly:
				var a: float = p.dot(u)
				var b: float = p.dot(v)
				a0 = minf(a0, a)
				a1 = maxf(a1, a)
				b0 = minf(b0, b)
				b1 = maxf(b1, b)
			var area: float = (a1 - a0) * (b1 - b0)
			if area < best_area - 0.01:
				best_area = area
				best_dir = u
		# Pick the one of the 4 rotations whose outward normal n = (u.y, -u.x) best matches hint.
		var cands := [best_dir, -best_dir, Vector2(best_dir.y, -best_dir.x), Vector2(-best_dir.y, best_dir.x)]
		var pick: Vector2 = cands[0]
		var bd := -INF
		for c in cands:
			var nn := Vector2(c.y, -c.x)
			var dd: float = nn.dot(hint.normalized())
			if dd > bd:
				bd = dd
				pick = c
		var cen := Vector2.ZERO
		for p in poly:
			cen += p
		cen /= float(n)
		var f := Frame.new(Vector3(cen.x, 0.0, cen.y), Vector3(pick.x, 0.0, pick.y))
		var amin := INF
		var amax := -INF
		var dmin := INF
		var dmax := -INF
		for p in poly:
			var l: Vector2 = to_local(f, p)
			amin = minf(amin, l.x)
			amax = maxf(amax, l.x)
			dmin = minf(dmin, l.y)
			dmax = maxf(dmax, l.y)
		return {"frame": f, "amin": amin, "amax": amax, "dmin": dmin, "dmax": dmax}

	# ---------------------------------------------------------------- low-level emit
	func define(key: String, m: Material) -> void:
		_mat[key] = m

	# Per-surface buffers [verts, normals, colors] as reference-type Arrays (packed at finish(); avoids both
	# SurfaceTool per-vertex call overhead and Packed*Array copy-on-write inside containers).
	func _s(key: String) -> Array:
		var s: Variant = _st.get(key, null)
		if s == null:
			s = [[], [], []]
			_st[key] = s
			_order.append(key)
		return s

	func _emit(key: String, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color) -> void:
		var s: Array = _s(key)
		var v: Array = s[0]
		var nn: Array = s[1]
		var cc: Array = s[2]
		v.append(a)
		v.append(b)
		v.append(c)
		nn.append(na)
		nn.append(nb)
		nn.append(nc)
		cc.append(col)
		cc.append(col)
		cc.append(col)
		tris += 1

	## Flat triangle; winding fixed automatically so the face normal agrees with `hint` (or a,b,c CCW if hint=0).
	func tri(key: String, a: Vector3, b: Vector3, c: Vector3, hint: Vector3, col: Color = Color.WHITE) -> void:
		var g: Vector3 = (b - a).cross(c - a)
		var l: float = g.length()
		if l < 1e-9:
			return
		var nn: Vector3 = g / l
		if hint != Vector3.ZERO and nn.dot(hint) < 0.0:
			_emit(key, a, b, c, -nn, -nn, -nn, col)
		else:
			_emit(key, a, c, b, nn, nn, nn, col)

	func tri_s(key: String, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, col: Color = Color.WHITE) -> void:
		var g: Vector3 = (b - a).cross(c - a)
		if g.length_squared() < 1e-18:
			return
		if g.dot(na + nb + nc) < 0.0:
			_emit(key, a, b, c, na, nb, nc, col)
		else:
			_emit(key, a, c, b, na, nc, nb, col)

	func quad(key: String, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, hint: Vector3, col: Color = Color.WHITE) -> void:
		tri(key, p0, p1, p2, hint, col)
		tri(key, p0, p2, p3, hint, col)

	func poly3(key: String, pts: PackedVector3Array, hint: Vector3, col: Color = Color.WHITE) -> void:
		for i in range(1, pts.size() - 1):
			tri(key, pts[0], pts[i], pts[i + 1], hint, col)

	# ---------------------------------------------------------------- solids
	func box(key: String, c: Vector3, ex: Vector3, ey: Vector3, ez: Vector3, col: Color = Color.WHITE,
			skip_bottom: bool = false, skip_top: bool = false) -> void:
		var axes := [ex, ey, ez]
		for ax in 3:
			var A: Vector3 = axes[ax]
			var B: Vector3 = axes[(ax + 1) % 3]
			var C: Vector3 = axes[(ax + 2) % 3]
			for s in [-1.0, 1.0]:
				if ax == 1 and s < 0.0 and skip_bottom:
					continue
				if ax == 1 and s > 0.0 and skip_top:
					continue
				var fc: Vector3 = c + A * s
				quad(key, fc - B - C, fc + B - C, fc + B + C, fc - B + C, A * s, col)

	func aabb(key: String, mn: Vector3, mx: Vector3, col: Color = Color.WHITE, skip_bottom: bool = true) -> void:
		var h: Vector3 = (mx - mn) * 0.5
		box(key, (mn + mx) * 0.5, Vector3(h.x, 0, 0), Vector3(0, h.y, 0), Vector3(0, 0, h.z), col, skip_bottom)

	func fbox(key: String, f: Frame, a0: float, a1: float, h0: float, h1: float, d0: float, d1: float,
			col: Color = Color.WHITE, skip_bottom: bool = false) -> void:
		var c: Vector3 = f.p((a0 + a1) * 0.5, (h0 + h1) * 0.5, (d0 + d1) * 0.5)
		box(key, c, f.u * ((a1 - a0) * 0.5), Vector3.UP * ((h1 - h0) * 0.5), f.n * ((d1 - d0) * 0.5), col, skip_bottom)

	func cyl(key: String, base: Vector3, r0: float, r1: float, h: float, seg: int, col: Color = Color.WHITE,
			cap_top: bool = true, phase: float = 0.0) -> void:
		var slope: float = (r0 - r1) / maxf(h, 0.001)
		for i in seg:
			var t0: float = phase + TAU * float(i) / float(seg)
			var t1: float = phase + TAU * float(i + 1) / float(seg)
			var d0 := Vector3(cos(t0), 0.0, sin(t0))
			var d1 := Vector3(cos(t1), 0.0, sin(t1))
			var n0: Vector3 = (d0 + Vector3.UP * slope).normalized()
			var n1: Vector3 = (d1 + Vector3.UP * slope).normalized()
			var a: Vector3 = base + d0 * r0
			var b: Vector3 = base + d1 * r0
			var c: Vector3 = base + d1 * r1 + Vector3.UP * h
			var e: Vector3 = base + d0 * r1 + Vector3.UP * h
			if r0 > 0.0005:
				tri_s(key, a, b, c, n0, n1, n1, col)
			if r1 > 0.0005:
				tri_s(key, a, c, e, n0, n1, n0, col)
			if cap_top and r1 > 0.0005:
				tri(key, base + Vector3.UP * h, c, e, Vector3.UP, col)

	func sphere(key: String, c: Vector3, r: float, rings: int, seg: int, col: Color = Color.WHITE, hemi: bool = false) -> void:
		var r0 := 0 if not hemi else rings
		var total: int = rings * 2
		for j in range(r0, total):
			var p0: float = PI * float(j) / float(total) - PI * 0.5
			var p1: float = PI * float(j + 1) / float(total) - PI * 0.5
			for i in seg:
				var t0: float = TAU * float(i) / float(seg)
				var t1: float = TAU * float(i + 1) / float(seg)
				var n00 := Vector3(cos(p0) * cos(t0), sin(p0), cos(p0) * sin(t0))
				var n01 := Vector3(cos(p0) * cos(t1), sin(p0), cos(p0) * sin(t1))
				var n10 := Vector3(cos(p1) * cos(t0), sin(p1), cos(p1) * sin(t0))
				var n11 := Vector3(cos(p1) * cos(t1), sin(p1), cos(p1) * sin(t1))
				if j > 0:
					tri_s(key, c + n00 * r, c + n01 * r, c + n11 * r, n00, n01, n11, col)
				if j < total - 1:
					tri_s(key, c + n00 * r, c + n11 * r, c + n10 * r, n00, n11, n10, col)

	func cap(key: String, poly: PackedVector2Array, y: float, up: bool, col: Color = Color.WHITE) -> void:
		var idx: PackedInt32Array = Geometry2D.triangulate_polygon(poly)
		var hint: Vector3 = Vector3.UP if up else Vector3.DOWN
		for i in range(0, idx.size(), 3):
			var a: Vector2 = poly[idx[i]]
			var b: Vector2 = poly[idx[i + 1]]
			var c: Vector2 = poly[idx[i + 2]]
			tri(key, Vector3(a.x, y, a.y), Vector3(b.x, y, b.y), Vector3(c.x, y, c.y), hint, col)

	## Vertical prism over a world (x,z) polygon, walls + optional caps. Edge keys may be overridden per edge.
	func prism(key: String, poly_in: PackedVector2Array, y0: float, y1: float, top: bool = true,
			bottom: bool = false, edge_keys: Array = [], col: Color = Color.WHITE) -> void:
		var poly: PackedVector2Array = ccw(poly_in)
		var flipped: bool = signed_area(poly_in) < 0.0
		var n: int = poly.size()
		for i in n:
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % n]
			var e: Vector2 = b - a
			if e.length() < 1e-4:
				continue
			var kk: String = key
			if not edge_keys.is_empty():
				var src_i: int = (n - 2 - i + n) % n if flipped else i
				kk = str(edge_keys[src_i % edge_keys.size()])
			quad(kk, Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y),
				Vector3(e.y, 0.0, -e.x), col)
		if top:
			cap(key, poly, y1, true, col)
		if bottom:
			cap(key, poly, y0, false, col)

	## Extrude a profile drawn in the frame's (d, h) plane across a ∈ [a0, a1].
	func extrude_profile_dh(key: String, f: Frame, a0: float, a1: float, prof: PackedVector2Array, col: Color = Color.WHITE) -> void:
		var idx: PackedInt32Array = Geometry2D.triangulate_polygon(prof)
		for i in range(0, idx.size(), 3):
			var p: Vector2 = prof[idx[i]]
			var q: Vector2 = prof[idx[i + 1]]
			var r: Vector2 = prof[idx[i + 2]]
			tri(key, f.p(a0, p.y, p.x), f.p(a0, q.y, q.x), f.p(a0, r.y, r.x), -f.u, col)
			tri(key, f.p(a1, p.y, p.x), f.p(a1, q.y, q.x), f.p(a1, r.y, r.x), f.u, col)
		var ccw_sign: float = 1.0 if signed_area(prof) > 0.0 else -1.0
		for i in prof.size():
			var p: Vector2 = prof[i]
			var q: Vector2 = prof[(i + 1) % prof.size()]
			var e: Vector2 = q - p
			if e.length() < 1e-5:
				continue
			var nrm2 := Vector2(e.y, -e.x) * ccw_sign   # outward in (d,h)
			var hint: Vector3 = f.n * nrm2.x + Vector3.UP * nrm2.y
			quad(key, f.p(a0, p.y, p.x), f.p(a1, p.y, p.x), f.p(a1, q.y, q.x), f.p(a0, q.y, q.x), hint, col)

	## Extrude a profile drawn in the frame's (a - a_center, h) plane along d ∈ [d0, d1].
	func extrude_profile_ah(key: String, f: Frame, ac: float, prof: PackedVector2Array, d0: float, d1: float, col: Color = Color.WHITE) -> void:
		var idx: PackedInt32Array = Geometry2D.triangulate_polygon(prof)
		for i in range(0, idx.size(), 3):
			var p: Vector2 = prof[idx[i]]
			var q: Vector2 = prof[idx[i + 1]]
			var r: Vector2 = prof[idx[i + 2]]
			tri(key, f.p(ac + p.x, p.y, d1), f.p(ac + q.x, q.y, d1), f.p(ac + r.x, r.y, d1), f.n, col)
			tri(key, f.p(ac + p.x, p.y, d0), f.p(ac + q.x, q.y, d0), f.p(ac + r.x, r.y, d0), -f.n, col)
		var ccw_sign: float = 1.0 if signed_area(prof) > 0.0 else -1.0
		for i in prof.size():
			var p: Vector2 = prof[i]
			var q: Vector2 = prof[(i + 1) % prof.size()]
			var e: Vector2 = q - p
			if e.length() < 1e-5:
				continue
			var nrm2 := Vector2(e.y, -e.x) * ccw_sign
			var hint: Vector3 = f.u * nrm2.x + Vector3.UP * nrm2.y
			quad(key, f.p(ac + p.x, p.y, d0), f.p(ac + q.x, q.y, d0), f.p(ac + q.x, q.y, d1), f.p(ac + p.x, p.y, d1), hint, col)

	## Hip roof over a frame-aligned rectangle (ridge along the longer side), with fascia + soffit.
	func hip_roof(key: String, f: Frame, a0: float, a1: float, d0: float, d1: float, y: float, rise: float,
			soffit_key: String = "", add_col: bool = false, col: Color = Color.WHITE) -> void:
		var la: float = a1 - a0
		var ld: float = d1 - d0
		var yr: float = y + rise
		var pts: Array = []
		if la >= ld:
			var hd: float = ld * 0.5
			var r0: Vector3 = f.p(a0 + hd, yr, (d0 + d1) * 0.5)
			var r1: Vector3 = f.p(a1 - hd, yr, (d0 + d1) * 0.5)
			pts = [
				[f.p(a0, y, d1), f.p(a1, y, d1), r1, r0, f.n],
				[f.p(a1, y, d0), f.p(a0, y, d0), r0, r1, -f.n],
				[f.p(a1, y, d1), f.p(a1, y, d0), r1, r1, f.u],
				[f.p(a0, y, d0), f.p(a0, y, d1), r0, r0, -f.u],
			]
		else:
			var ha: float = la * 0.5
			var r0: Vector3 = f.p((a0 + a1) * 0.5, yr, d0 + ha)
			var r1: Vector3 = f.p((a0 + a1) * 0.5, yr, d1 - ha)
			pts = [
				[f.p(a1, y, d0), f.p(a1, y, d1), r1, r0, f.u],
				[f.p(a0, y, d1), f.p(a0, y, d0), r0, r1, -f.u],
				[f.p(a0, y, d1), f.p(a1, y, d1), r1, r1, f.n],
				[f.p(a1, y, d0), f.p(a0, y, d0), r0, r0, -f.n],
			]
		for q in pts:
			var hint: Vector3 = (q[4] as Vector3) + Vector3.UP
			if (q[2] as Vector3).distance_to(q[3]) < 0.01:
				tri(key, q[0], q[1], q[2], hint, col)
				if add_col:
					col_faces.append_array(PackedVector3Array([q[0], q[1], q[2]]))
			else:
				quad(key, q[0], q[1], q[2], q[3], hint, col)
				if add_col:
					col_faces.append_array(PackedVector3Array([q[0], q[1], q[2], q[0], q[2], q[3]]))
		if soffit_key != "":
			var t := 0.18
			quad(soffit_key, f.p(a0, y - t, d0), f.p(a1, y - t, d0), f.p(a1, y - t, d1), f.p(a0, y - t, d1), Vector3.DOWN)
			quad(soffit_key, f.p(a0, y - t, d1), f.p(a1, y - t, d1), f.p(a1, y, d1), f.p(a0, y, d1), f.n)
			quad(soffit_key, f.p(a1, y - t, d0), f.p(a0, y - t, d0), f.p(a0, y, d0), f.p(a1, y, d0), -f.n)
			quad(soffit_key, f.p(a1, y - t, d1), f.p(a1, y - t, d0), f.p(a1, y, d0), f.p(a1, y, d1), f.u)
			quad(soffit_key, f.p(a0, y - t, d0), f.p(a0, y - t, d1), f.p(a0, y, d1), f.p(a0, y, d0), -f.u)

	## Truncated hip ("hip ring" with a flat deck) — for deep blocks with dark slate roofs (PMU).
	func hip_ring_roof(key: String, deck_key: String, f: Frame, a0: float, a1: float, d0: float, d1: float,
			y: float, rise: float, inset: float, soffit_key: String = "", col: Color = Color.WHITE) -> void:
		var yt: float = y + rise
		var i0 := f.p(a0 + inset, yt, d0 + inset)
		var i1 := f.p(a1 - inset, yt, d0 + inset)
		var i2 := f.p(a1 - inset, yt, d1 - inset)
		var i3 := f.p(a0 + inset, yt, d1 - inset)
		var o0 := f.p(a0, y, d0)
		var o1 := f.p(a1, y, d0)
		var o2 := f.p(a1, y, d1)
		var o3 := f.p(a0, y, d1)
		quad(key, o3, o2, i2, i3, f.n + Vector3.UP, col)
		quad(key, o1, o0, i0, i1, -f.n + Vector3.UP, col)
		quad(key, o2, o1, i1, i2, f.u + Vector3.UP, col)
		quad(key, o0, o3, i3, i0, -f.u + Vector3.UP, col)
		quad(deck_key, i0, i1, i2, i3, Vector3.UP, col)
		col_faces.append_array(PackedVector3Array([o3, o2, i2, o3, i2, i3, o1, o0, i0, o1, i0, i1, o2, o1, i1, o2, i1, i2,
			o0, o3, i3, o0, i3, i0, i0, i1, i2, i0, i2, i3]))
		if soffit_key != "":
			quad(soffit_key, f.p(a0, y - 0.2, d0), f.p(a1, y - 0.2, d0), f.p(a1, y - 0.2, d1), f.p(a0, y - 0.2, d1), Vector3.DOWN)
			quad(soffit_key, f.p(a0, y - 0.2, d1), f.p(a1, y - 0.2, d1), o2, o3, f.n)
			quad(soffit_key, f.p(a1, y - 0.2, d0), f.p(a0, y - 0.2, d0), o0, o1, -f.n)
			quad(soffit_key, f.p(a1, y - 0.2, d1), f.p(a1, y - 0.2, d0), o1, o2, f.u)
			quad(soffit_key, f.p(a0, y - 0.2, d0), f.p(a0, y - 0.2, d1), o3, o0, -f.u)

	# ---------------------------------------------------------------- facades
	## Wall plane d (normal +n) over a ∈ [a0,a1], h ∈ [h0,h1] with rectangular holes (Rect2: pos=(a,h), size).
	func wall_openings(key: String, f: Frame, a0: float, a1: float, h0: float, h1: float, d: float, openings: Array,
			col: Color = Color.WHITE) -> void:
		var xs: Array = [a0, a1]
		var ys: Array = [h0, h1]
		var ops: Array = []
		for r0 in openings:
			var r: Rect2 = r0
			var rx0: float = clampf(r.position.x, a0, a1)
			var rx1: float = clampf(r.end.x, a0, a1)
			var ry0: float = clampf(r.position.y, h0, h1)
			var ry1: float = clampf(r.end.y, h0, h1)
			if rx1 - rx0 < 0.01 or ry1 - ry0 < 0.01:
				continue
			ops.append(Rect2(rx0, ry0, rx1 - rx0, ry1 - ry0))
			xs.append(rx0)
			xs.append(rx1)
			ys.append(ry0)
			ys.append(ry1)
		xs.sort()
		ys.sort()
		var ux: Array = []
		for x in xs:
			if ux.is_empty() or float(x) - float(ux[ux.size() - 1]) > 0.004:
				ux.append(x)
		var uy: Array = []
		for yv in ys:
			if uy.is_empty() or float(yv) - float(uy[uy.size() - 1]) > 0.004:
				uy.append(yv)
		for j in uy.size() - 1:
			var y0: float = uy[j]
			var y1: float = uy[j + 1]
			var cy: float = (y0 + y1) * 0.5
			var run_start := -1
			for i in ux.size():
				var solid := false
				if i < ux.size() - 1:
					var cx: float = (float(ux[i]) + float(ux[i + 1])) * 0.5
					solid = true
					for r1 in ops:
						var rr: Rect2 = r1
						if cx > rr.position.x and cx < rr.end.x and cy > rr.position.y and cy < rr.end.y:
							solid = false
							break
				if solid and run_start < 0:
					run_start = i
				elif not solid and run_start >= 0:
					var xa: float = ux[run_start]
					var xb: float = ux[i]
					quad(key, f.p(xa, y0, d), f.p(xb, y0, d), f.p(xb, y1, d), f.p(xa, y1, d), f.n, col)
					run_start = -1

	## Window/door in a wall plane at depth d: reveal, glass, frame + mullions, sill, optional lintel/keystone,
	## round arch, head cap. Returns the opening Rect2 (frame a/h coords) for wall_openings().
	func window(f: Frame, a: float, sill: float, w: float, h: float, d: float, o: Dictionary) -> Rect2:
		var depth: float = o.get("depth", 0.2)
		var glass_key: String = o.get("glass_key", "glass")
		var frame_key: String = o.get("frame_key", "frame")
		var reveal_key: String = o.get("reveal_key", "limestone")
		var arch: bool = o.get("arch", false)
		var fw: float = o.get("frame_w", 0.07)
		var a0: float = a - w * 0.5
		var a1: float = a + w * 0.5
		var top: float = sill + h
		var dg: float = d - depth
		var rr: float = w * 0.5
		var spring: float = top - rr if arch else top
		# reveals (jambs face inward)
		quad(reveal_key, f.p(a0, sill, d), f.p(a0, spring, d), f.p(a0, spring, dg), f.p(a0, sill, dg), f.u)
		quad(reveal_key, f.p(a1, sill, d), f.p(a1, spring, d), f.p(a1, spring, dg), f.p(a1, sill, dg), -f.u)
		quad(reveal_key, f.p(a0, sill, d), f.p(a1, sill, d), f.p(a1, sill, dg), f.p(a0, sill, dg), Vector3.UP)
		var arc: Array = []
		if arch:
			var segs := 8
			for i in segs + 1:
				var t: float = PI * float(i) / float(segs)
				arc.append(Vector2(a + cos(t) * rr, spring + sin(t) * rr))   # from right (t=0) to left (t=PI)
			for i in segs:
				var p: Vector2 = arc[i]
				var q: Vector2 = arc[i + 1]
				var cen := Vector2(a, spring)
				var mid: Vector2 = (p + q) * 0.5
				var inward: Vector2 = (cen - mid).normalized()
				quad(reveal_key, f.p(p.x, p.y, d), f.p(q.x, q.y, d), f.p(q.x, q.y, dg), f.p(p.x, p.y, dg), f.u * inward.x + Vector3.UP * inward.y)
			# spandrels (fill wall between the arc and the rectangular opening corners)
			var wall_key: String = o.get("wall_key", "brick")
			var cr := Vector2(a1, top)
			var cl := Vector2(a0, top)
			for i in segs:
				var p: Vector2 = arc[i]
				var q: Vector2 = arc[i + 1]
				var corner: Vector2 = cr if i < segs / 2 else cl
				tri(wall_key, f.p(corner.x, corner.y, d), f.p(p.x, p.y, d), f.p(q.x, q.y, d), f.n)
			var gp := PackedVector3Array([f.p(a0, sill, dg), f.p(a1, sill, dg)])
			for v in arc:
				gp.append(f.p(v.x, v.y, dg))
			poly3(glass_key, gp, f.n)
		else:
			quad(reveal_key, f.p(a0, top, d), f.p(a1, top, d), f.p(a1, top, dg), f.p(a0, top, dg), Vector3.DOWN)
			quad(glass_key, f.p(a0, sill, dg), f.p(a1, sill, dg), f.p(a1, top, dg), f.p(a0, top, dg), f.n)
		# frame + mullions
		var df0: float = dg
		var df1: float = dg + 0.06
		if fw > 0.0:
			fbox(frame_key, f, a0, a0 + fw, sill, spring, df0, df1)
			fbox(frame_key, f, a1 - fw, a1, sill, spring, df0, df1)
			fbox(frame_key, f, a0, a1, sill, sill + fw, df0, df1)
			if not arch:
				fbox(frame_key, f, a0, a1, top - fw, top, df0, df1)
			var mv: int = o.get("mull_v", 1)
			var mh: int = o.get("mull_h", 1)
			for i in mv:
				var x: float = a0 + w * float(i + 1) / float(mv + 1)
				var yt: float = top
				if arch:
					var dx: float = x - a
					yt = spring + sqrt(maxf(rr * rr - dx * dx, 0.0))
				fbox(frame_key, f, x - fw * 0.4, x + fw * 0.4, sill, yt, df0, df1 - 0.01)
			for j in mh:
				var yy: float = sill + (spring - sill) * float(j + 1) / float(mh + 1)
				fbox(frame_key, f, a0, a1, yy - fw * 0.4, yy + fw * 0.4, df0, df1 - 0.01)
			if arch:
				fbox(frame_key, f, a0, a1, spring - fw * 0.5, spring + fw * 0.5, df0, df1)
		# sill
		var sill_key: String = o.get("sill_key", "")
		if sill_key != "":
			var sp: float = o.get("sill_proj", 0.08)
			fbox(sill_key, f, a0 - 0.1, a1 + 0.1, sill - 0.14, sill, dg + 0.02, d + sp)
		# flat lintel with keystone
		var lk: String = o.get("lintel_key", "")
		if lk != "" and not arch:
			fbox(lk, f, a0 - 0.14, a1 + 0.14, top, top + 0.3, d - 0.05, d + 0.025)
			if o.get("keystone", false):
				fbox(lk, f, a - 0.17, a + 0.17, top - 0.06, top + 0.38, d - 0.05, d + 0.06)
		if o.get("head_cap", false) and lk != "":
			fbox(lk, f, a0 - 0.28, a1 + 0.28, top + 0.3, top + 0.46, d - 0.05, d + 0.14)
		var sk: String = o.get("surround_key", "")
		if sk != "":
			var sw: float = o.get("surround_w", 0.18)
			var spr: float = o.get("surround_proj", 0.04)
			fbox(sk, f, a0 - sw, a0, sill, spring, d - 0.05, d + spr)
			fbox(sk, f, a1, a1 + sw, sill, spring, d - 0.05, d + spr)
			if not arch:
				fbox(sk, f, a0 - sw, a1 + sw, top, top + sw, d - 0.05, d + spr)
			else:
				for i in arc.size() - 1:
					var p: Vector2 = arc[i]
					var q: Vector2 = arc[i + 1]
					var cen := Vector2(a, spring)
					var po: Vector2 = cen + (p - cen) * ((rr + sw) / rr)
					var qo: Vector2 = cen + (q - cen) * ((rr + sw) / rr)
					quad(sk, f.p(p.x, p.y, d + spr), f.p(q.x, q.y, d + spr), f.p(qo.x, qo.y, d + spr), f.p(po.x, po.y, d + spr), f.n)
					quad(sk, f.p(po.x, po.y, d - 0.05), f.p(qo.x, qo.y, d - 0.05), f.p(qo.x, qo.y, d + spr), f.p(po.x, po.y, d + spr), f.u * ((po + qo) * 0.5 - cen).normalized().x + Vector3.UP * ((po + qo) * 0.5 - cen).normalized().y)
		return Rect2(a0, sill, w, h)

	## Drop vertices where the ring barely turns (OSM split points), so window bays span the whole wall.
	static func merge_collinear(poly: PackedVector2Array, max_deg: float) -> PackedVector2Array:
		var out := poly.duplicate()
		var changed := true
		var lim: float = deg_to_rad(max_deg)
		while changed and out.size() > 3:
			changed = false
			var n: int = out.size()
			for i in n:
				var pp: Vector2 = out[(i - 1 + n) % n]
				var pc: Vector2 = out[i]
				var pn: Vector2 = out[(i + 1) % n]
				var e1: Vector2 = pc - pp
				var e2: Vector2 = pn - pc
				if e1.length() < 0.05 or e2.length() < 0.05 or absf(e1.angle_to(e2)) < lim:
					out.remove_at(i)
					changed = true
					break
		return out

	## Brick (or any) facade around a footprint ring, with window rows, plinth, belt courses, quoins.
	func facade_ring(poly_in: PackedVector2Array, cfg: Dictionary) -> void:
		var poly: PackedVector2Array = ccw(poly_in)
		if cfg.get("merge_collinear", true):
			poly = merge_collinear(poly, float(cfg.get("merge_deg", 4.0)))
		var n: int = poly.size()
		var wall_key: String = cfg.get("wall_key", "brick")
		var y0: float = cfg["y0"]
		var y1: float = cfg["y1"]
		var wall_h0: float = cfg.get("wall_h0", y0)
		var rows: Array = cfg.get("rows", [])
		var bay: float = cfg.get("bay", 3.6)
		var margin: float = cfg.get("margin", 1.2)
		var min_edge: float = cfg.get("min_edge", 3.0)
		var wopt: Dictionary = cfg.get("win", {})
		var skip: Callable = cfg.get("skip_edge", Callable())
		var win_filter: Callable = cfg.get("win_filter", Callable())
		var convex: Array = []
		for i in n:
			var pp: Vector2 = poly[(i - 1 + n) % n]
			var pc: Vector2 = poly[i]
			var pn: Vector2 = poly[(i + 1) % n]
			var e1: Vector2 = pc - pp
			var e2: Vector2 = pn - pc
			convex.append(e1.x * e2.y - e1.y * e2.x >= 0.0)
		for i in n:
			var p0: Vector2 = poly[i]
			var p1: Vector2 = poly[(i + 1) % n]
			var e: Vector2 = p1 - p0
			var L: float = e.length()
			if L < 0.05:
				continue
			if skip.is_valid() and bool(skip.call(p0, p1)):
				continue
			var f := Frame.new(Vector3(p0.x, 0.0, p0.y), Vector3(e.x, 0.0, e.y))
			var c0: bool = convex[i]
			var c1: bool = convex[(i + 1) % n]
			var openings: Array = []
			if L >= min_edge and not rows.is_empty():
				var usable: float = L - 2.0 * margin
				var cnt: int = int(floor(usable / bay + 0.35))
				if cnt < 1 and usable > 1.6:
					cnt = 1
				for kk in cnt:
					var a: float = margin + usable * (float(kk) + 0.5) / float(cnt)
					for r0 in rows:
						var r: Dictionary = r0
						var w: float = r.get("w", 1.4)
						if a - w * 0.5 < 0.35 or a + w * 0.5 > L - 0.35:
							continue
						if win_filter.is_valid() and not bool(win_filter.call(f.xz(a, 0.0), r, L)):
							continue
						var o: Dictionary = wopt.duplicate()
						o.merge(r, true)
						o["wall_key"] = wall_key
						openings.append(window(f, a, float(r["sill"]), w, float(r["h"]), 0.0, o))
			wall_openings(wall_key, f, 0.0, L, wall_h0, y1, 0.0, openings)
			if cfg.has("plinth"):
				var pl: Dictionary = cfg["plinth"]
				band(str(pl["key"]), f, L, c0, c1, y0, float(pl["y1"]), float(pl.get("proj", 0.06)))
			for b0 in cfg.get("belts", []):
				var b: Dictionary = b0
				band(str(b["key"]), f, L, c0, c1, float(b["y"]), float(b["y"]) + float(b["h"]), float(b["proj"]))
			if cfg.has("quoins") and L >= float(cfg["quoins"].get("min_edge", 5.0)):
				var q: Dictionary = cfg["quoins"]
				var qh0: float = q["h0"]
				var qh1: float = q["h1"]
				var course: float = q.get("course", 0.4)
				var lq: float = q.get("long", 1.0)
				var sq: float = q.get("short", 0.6)
				var qp: float = q.get("proj", 0.035)
				var nc: int = int(floor((qh1 - qh0) / course))
				for kk in nc:
					var hb: float = qh0 + course * float(kk) + 0.025
					var ht: float = qh0 + course * float(kk + 1) - 0.025
					if c0:
						var ln0: float = lq if kk % 2 == 0 else sq
						fbox(str(q["key"]), f, -qp, ln0, hb, ht, -0.05, qp)
					if c1:
						var ln1: float = lq if kk % 2 == 1 else sq
						fbox(str(q["key"]), f, L - ln1, L + qp, hb, ht, -0.05, qp)
		if cfg.get("collision", true):
			col_prism(poly, y0, y1)

	## Horizontal band along an edge (plinth, belt, cornice) with mitre-safe ends at convex/reflex corners.
	func band(key: String, f: Frame, L: float, c0: bool, c1: bool, h0: float, h1: float, proj: float) -> void:
		var a0: float = -proj if c0 else proj
		var a1: float = L + proj if c1 else L - proj
		if a1 - a0 < 0.02:
			return
		fbox(key, f, a0, a1, h0, h1, -0.3, proj)

	# ---------------------------------------------------------------- collision
	func col_prism(poly: PackedVector2Array, y0: float, y1: float) -> void:
		var n: int = poly.size()
		for i in n:
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % n]
			var p0 := Vector3(a.x, y0, a.y)
			var p1 := Vector3(b.x, y0, b.y)
			var p2 := Vector3(b.x, y1, b.y)
			var p3 := Vector3(a.x, y1, a.y)
			col_faces.append_array(PackedVector3Array([p0, p1, p2, p0, p2, p3]))
		var idx: PackedInt32Array = Geometry2D.triangulate_polygon(poly)
		for i in range(0, idx.size(), 3):
			for j in 3:
				var q: Vector2 = poly[idx[i + j]]
				col_faces.append(Vector3(q.x, y1, q.y))

	func col_box(center: Vector3, basis: Basis, size: Vector3) -> void:
		col_boxes.append([Transform3D(basis.orthonormalized(), center), size])

	func col_fbox(f: Frame, a0: float, a1: float, h0: float, h1: float, d0: float, d1: float) -> void:
		col_box(f.p((a0 + a1) * 0.5, (h0 + h1) * 0.5, (d0 + d1) * 0.5), f.basis(), Vector3(absf(a1 - a0), absf(h1 - h0), absf(d1 - d0)))

	## Walkable ramp collider from (d_top, h_top) down to (d_foot, h_foot) across a ∈ [a0, a1].
	func col_ramp(f: Frame, a0: float, a1: float, d_top: float, h_top: float, d_foot: float, h_foot: float) -> void:
		var top: Vector3 = f.p((a0 + a1) * 0.5, h_top, d_top)
		var foot: Vector3 = f.p((a0 + a1) * 0.5, h_foot, d_foot)
		var r: Vector3 = (top - foot)
		var length: float = r.length()
		r = r / length
		var yax: Vector3 = r.cross(f.u).normalized()
		if yax.y < 0.0:
			yax = -yax
		var xax: Vector3 = yax.cross(r).normalized()
		var th := 0.3
		var c: Vector3 = (top + foot) * 0.5 - yax * (th * 0.5)
		col_boxes.append([Transform3D(Basis(xax, yax, r), c), Vector3(a1 - a0, th, length)])

	# ---------------------------------------------------------------- output
	func finish(root: Node3D, name: String) -> MeshInstance3D:
		var mesh := ArrayMesh.new()
		for key in _order:
			var s: Array = _st[key]
			var arr: Array = []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = PackedVector3Array(s[0])
			arr[Mesh.ARRAY_NORMAL] = PackedVector3Array(s[1])
			arr[Mesh.ARRAY_COLOR] = PackedColorArray(s[2])
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var m: Material = _mat.get(key, null)
			if m != null:
				mesh.surface_set_material(mesh.get_surface_count() - 1, m)
			mesh.surface_set_name(mesh.get_surface_count() - 1, str(key))
		var mi := MeshInstance3D.new()
		mi.name = name + "Mesh"
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		root.add_child(mi)
		var body := StaticBody3D.new()
		body.name = name + "Collision"
		body.collision_layer = 1
		body.collision_mask = 0
		root.add_child(body)
		if col_faces.size() >= 3:
			var shp := ConcavePolygonShape3D.new()
			shp.backface_collision = true
			shp.set_faces(col_faces)
			var cs := CollisionShape3D.new()
			cs.name = "Shell"
			cs.shape = shp
			body.add_child(cs)
		var bi := 0
		for b in col_boxes:
			var bs := BoxShape3D.new()
			bs.size = b[1]
			var cs2 := CollisionShape3D.new()
			cs2.name = "Box%d" % bi
			cs2.shape = bs
			cs2.transform = b[0]
			body.add_child(cs2)
			bi += 1
		return mi
