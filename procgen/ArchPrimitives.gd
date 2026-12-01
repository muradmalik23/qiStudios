class_name ArchPrimitives
extends RefCounted
## Shared procedural architectural geometry builders, unified SurfaceTool commit
## pipeline (flat & crease-angle bevel normals + MikkTSpace tangents), 4-channel
## vertex color encoding, and Jolt Physics 3D WORLD_STATIC (0x01) collider helpers.
##
## Winding Convention (Godot 4.6 Vulkan Forward+ `cull_back` & Jolt Trimesh):
##   Front-facing triangles use CLOCKWISE (CW) winding when viewed from outside.
##   Outward normal of triangle (v0, v1, v2) is normalize((v2 - v0).cross(v1 - v0)).
##   `add_vaulted_tunnel_segment` intentionally emits INWARD CW winding for walkable
##   subterranean interiors.
##
## Vertex Color Channel Convention (docs/03 §1.4):
##   R = Baked AO, G = Weathering/Soot/Drip, B = PAL-9000 Corruption, A = Material Sub-ID.

const _WELD_SCALE: float = 10000.0
const _WELD_CLAMP: float = 2.0e9
const _MIN_DIM: float = 1e-4


# ==============================================================================
# 1. Vertex Color & SurfaceTool Pipeline
# ==============================================================================

static func encode_vcolor(
	ao: float = 1.0,
	weather: float = 0.0,
	corruption: float = 0.0,
	sub_id: float = 0.0
) -> Color:
	var s_ao: float = _clamp_unit(ao, 1.0)
	var s_weather: float = _clamp_unit(weather, 0.0)
	var s_corruption: float = _clamp_unit(corruption, 0.0)
	var s_sub_id: float = _clamp_unit(sub_id, 0.0)
	return MathGeo.pack_vertex_color(s_ao, s_weather, s_corruption, s_sub_id)


static func begin_surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func commit_surface(
	st: SurfaceTool,
	material: Material = null,
	existing_mesh: ArrayMesh = null,
	smooth_normals: bool = false,
	crease_angle_deg: float = 38.0
) -> ArrayMesh:
	var target_mesh: ArrayMesh = existing_mesh if existing_mesh != null else ArrayMesh.new()
	if st == null:
		return target_mesh

	var raw: Array = st.commit_to_arrays()
	if raw.size() <= Mesh.ARRAY_VERTEX or raw[Mesh.ARRAY_VERTEX] == null:
		return target_mesh

	var raw_verts: PackedVector3Array = raw[Mesh.ARRAY_VERTEX]
	if raw_verts.size() < 3:
		return target_mesh

	var has_index: bool = raw.size() > Mesh.ARRAY_INDEX and raw[Mesh.ARRAY_INDEX] != null
	var raw_indices: PackedInt32Array = raw[Mesh.ARRAY_INDEX] if has_index else PackedInt32Array()
	var has_uvs: bool = raw.size() > Mesh.ARRAY_TEX_UV and raw[Mesh.ARRAY_TEX_UV] != null
	var raw_uvs: PackedVector2Array = raw[Mesh.ARRAY_TEX_UV] if has_uvs else PackedVector2Array()
	if raw_uvs.size() != raw_verts.size():
		has_uvs = false

	var has_cols: bool = raw.size() > Mesh.ARRAY_COLOR and raw[Mesh.ARRAY_COLOR] != null
	var raw_cols: PackedColorArray = raw[Mesh.ARRAY_COLOR] if has_cols else PackedColorArray()
	if raw_cols.size() != raw_verts.size():
		has_cols = false

	var corner_count: int = raw_indices.size() if has_index else raw_verts.size()
	if corner_count < 3:
		return target_mesh

	var valid_pos := PackedVector3Array()
	var valid_uvs := PackedVector2Array()
	var valid_cols := PackedColorArray()
	var valid_flat_n := PackedVector3Array()
	var vert_count: int = raw_verts.size()
	var default_col := Color(1.0, 0.0, 0.0, 0.0)

	for base: int in range(0, corner_count - 2, 3):
		var i0: int = raw_indices[base] if has_index else base
		var i1: int = raw_indices[base + 1] if has_index else (base + 1)
		var i2: int = raw_indices[base + 2] if has_index else (base + 2)
		if i0 < 0 or i1 < 0 or i2 < 0 or i0 >= vert_count or i1 >= vert_count or i2 >= vert_count:
			continue

		var v0: Vector3 = raw_verts[i0]
		var v1: Vector3 = raw_verts[i1]
		var v2: Vector3 = raw_verts[i2]
		if not v0.is_finite() or not v1.is_finite() or not v2.is_finite():
			continue

		var cross_v: Vector3 = (v2 - v0).cross(v1 - v0)
		var dbl_area: float = cross_v.length()
		if not is_finite(dbl_area) or dbl_area <= MathGeo.AREA_EPSILON:
			continue

		var fn: Vector3 = cross_v / dbl_area
		if not fn.is_finite():
			continue

		var uv0: Vector2 = _sanitize_uv(raw_uvs[i0], v0, fn) if has_uvs else _box_project_uv(v0, fn)
		var uv1: Vector2 = _sanitize_uv(raw_uvs[i1], v1, fn) if has_uvs else _box_project_uv(v1, fn)
		var uv2: Vector2 = _sanitize_uv(raw_uvs[i2], v2, fn) if has_uvs else _box_project_uv(v2, fn)

		var c0: Color = _sanitize_color(raw_cols[i0]) if has_cols else default_col
		var c1: Color = _sanitize_color(raw_cols[i1]) if has_cols else default_col
		var c2: Color = _sanitize_color(raw_cols[i2]) if has_cols else default_col

		valid_pos.append(v0)
		valid_pos.append(v1)
		valid_pos.append(v2)
		valid_uvs.append(uv0)
		valid_uvs.append(uv1)
		valid_uvs.append(uv2)
		valid_cols.append(c0)
		valid_cols.append(c1)
		valid_cols.append(c2)
		valid_flat_n.append(fn)
		valid_flat_n.append(fn)
		valid_flat_n.append(fn)

	if valid_pos.is_empty():
		return target_mesh

	var safe_crease: float = crease_angle_deg if is_finite(crease_angle_deg) else 38.0
	var final_pos: PackedVector3Array = valid_pos
	var final_uvs: PackedVector2Array = valid_uvs
	var final_cols: PackedColorArray = valid_cols
	var final_norms: PackedVector3Array = valid_flat_n

	if smooth_normals and safe_crease > 0.0:
		var weld_map: Dictionary = {}
		var welded_verts := PackedVector3Array()
		var welded_indices := PackedInt32Array()
		var kept_pos := PackedVector3Array()
		var kept_uvs := PackedVector2Array()
		var kept_cols := PackedColorArray()
		var kept_flat_n := PackedVector3Array()

		var vp_count: int = valid_pos.size()
		for base: int in range(0, vp_count - 2, 3):
			var p0: Vector3 = valid_pos[base]
			var p1: Vector3 = valid_pos[base + 1]
			var p2: Vector3 = valid_pos[base + 2]
			var k0: Vector3i = _pos_key(p0)
			var k1: Vector3i = _pos_key(p1)
			var k2: Vector3i = _pos_key(p2)
			if k0 == k1 or k1 == k2 or k2 == k0:
				continue

			var w0: int = _get_or_add_weld_vert(weld_map, welded_verts, k0, p0)
			var w1: int = _get_or_add_weld_vert(weld_map, welded_verts, k1, p1)
			var w2: int = _get_or_add_weld_vert(weld_map, welded_verts, k2, p2)
			var w_cross: Vector3 = (welded_verts[w2] - welded_verts[w0]).cross(welded_verts[w1] - welded_verts[w0])
			var w_area: float = w_cross.length()
			if not is_finite(w_area) or w_area <= MathGeo.AREA_EPSILON:
				continue

			welded_indices.append(w0)
			welded_indices.append(w1)
			welded_indices.append(w2)
			for off: int in range(3):
				kept_pos.append(valid_pos[base + off])
				kept_uvs.append(valid_uvs[base + off])
				kept_cols.append(valid_cols[base + off])
				kept_flat_n.append(valid_flat_n[base + off])

		if not kept_pos.is_empty():
			var bevel: Dictionary = MathGeo.compute_bevel_normals(
				welded_verts,
				welded_indices,
				clampf(safe_crease, 0.0, 180.0)
			)
			var b_norms: PackedVector3Array = bevel.get("normals", PackedVector3Array())
			var b_indices: PackedInt32Array = bevel.get("indices", PackedInt32Array())
			var kp_count: int = kept_pos.size()
			if b_indices.size() == kp_count and not b_norms.is_empty():
				var smoothed := PackedVector3Array()
				smoothed.resize(kp_count)
				var b_n_count: int = b_norms.size()
				for c: int in range(kp_count):
					var bi: int = b_indices[c]
					var n: Vector3 = b_norms[bi] if (bi >= 0 and bi < b_n_count) else kept_flat_n[c]
					var n_len: float = n.length()
					if is_finite(n_len) and n_len > MathGeo.EPSILON and n.is_finite():
						smoothed[c] = n / n_len
					else:
						smoothed[c] = kept_flat_n[c]
				final_pos = kept_pos
				final_uvs = kept_uvs
				final_cols = kept_cols
				final_norms = smoothed

	# Deduplicate (pos, normal, uv, color) into indexed arrays while preserving UV seams.
	var out_verts := PackedVector3Array()
	var out_norms := PackedVector3Array()
	var out_uvs := PackedVector2Array()
	var out_cols := PackedColorArray()
	var out_indices := PackedInt32Array()
	var pos_buckets: Dictionary = {}

	var total_corners: int = final_pos.size()
	for base: int in range(0, total_corners - 2, 3):
		var c0: int = base
		var c1: int = base + 1
		var c2: int = base + 2

		var p0: Vector3 = final_pos[c0]
		var n0: Vector3 = final_norms[c0]
		var uv0: Vector2 = final_uvs[c0]
		var col0: Color = final_cols[c0]
		var pk0: Vector3i = _pos_key(p0)

		var p1: Vector3 = final_pos[c1]
		var n1: Vector3 = final_norms[c1]
		var uv1: Vector2 = final_uvs[c1]
		var col1: Color = final_cols[c1]
		var pk1: Vector3i = _pos_key(p1)

		var p2: Vector3 = final_pos[c2]
		var n2: Vector3 = final_norms[c2]
		var uv2: Vector2 = final_uvs[c2]
		var col2: Color = final_cols[c2]
		var pk2: Vector3i = _pos_key(p2)

		var i0: int = _find_dedup_vert(pos_buckets, pk0, out_verts, out_norms, out_uvs, out_cols, p0, n0, uv0, col0)
		var i1: int = _find_dedup_vert(pos_buckets, pk1, out_verts, out_norms, out_uvs, out_cols, p1, n1, uv1, col1)
		var i2: int = _find_dedup_vert(pos_buckets, pk2, out_verts, out_norms, out_uvs, out_cols, p2, n2, uv2, col2)

		if (i0 != -1 and (i0 == i1 or i0 == i2)) or (i1 != -1 and i1 == i2):
			continue
		if i0 == -1 and i1 == -1 and pk0 == pk1 and _verts_match(p0, n0, uv0, col0, p1, n1, uv1, col1):
			continue
		if i1 == -1 and i2 == -1 and pk1 == pk2 and _verts_match(p1, n1, uv1, col1, p2, n2, uv2, col2):
			continue
		if i2 == -1 and i0 == -1 and pk2 == pk0 and _verts_match(p2, n2, uv2, col2, p0, n0, uv0, col0):
			continue

		if i0 == -1:
			i0 = out_verts.size()
			out_verts.append(p0)
			out_norms.append(n0)
			out_uvs.append(uv0)
			out_cols.append(col0)
			var b0_var: Variant = pos_buckets.get(pk0, null)
			if b0_var != null:
				var b0: Array = b0_var
				b0.append(i0)
			else:
				pos_buckets[pk0] = [i0]

		if i1 == -1:
			i1 = out_verts.size()
			out_verts.append(p1)
			out_norms.append(n1)
			out_uvs.append(uv1)
			out_cols.append(col1)
			var b1_var: Variant = pos_buckets.get(pk1, null)
			if b1_var != null:
				var b1: Array = b1_var
				b1.append(i1)
			else:
				pos_buckets[pk1] = [i1]

		if i2 == -1:
			i2 = out_verts.size()
			out_verts.append(p2)
			out_norms.append(n2)
			out_uvs.append(uv2)
			out_cols.append(col2)
			var b2_var: Variant = pos_buckets.get(pk2, null)
			if b2_var != null:
				var b2: Array = b2_var
				b2.append(i2)
			else:
				pos_buckets[pk2] = [i2]

		if i0 == i1 or i1 == i2 or i2 == i0:
			continue

		out_indices.append(i0)
		out_indices.append(i1)
		out_indices.append(i2)

	if out_indices.is_empty():
		return target_mesh

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = out_verts
	arrays[Mesh.ARRAY_NORMAL] = out_norms
	arrays[Mesh.ARRAY_TEX_UV] = out_uvs
	arrays[Mesh.ARRAY_COLOR] = out_cols
	arrays[Mesh.ARRAY_INDEX] = out_indices

	var st_out := SurfaceTool.new()
	st_out.create_from_arrays(arrays, Mesh.PRIMITIVE_TRIANGLES)
	st_out.generate_tangents()

	var surf_idx: int = target_mesh.get_surface_count()
	if material != null:
		st_out.set_material(material)

	var result: ArrayMesh = st_out.commit(target_mesh)
	if material != null and result.get_surface_count() > surf_idx:
		result.surface_set_material(surf_idx, material)
	return result


# ==============================================================================
# 2. Core Procedural Geometry Primitives
# ==============================================================================

static func add_box(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	vcolor_bottom: Color = Color(0.62, 0.32, 0.0, 0.0),
	vcolor_top: Color = Color(1.0, 0.08, 0.0, 0.0),
	uv_scale: float = 1.0,
	basis: Basis = Basis.IDENTITY
) -> void:
	if st == null or not center.is_finite() or not size.is_finite():
		return
	if size.x <= MathGeo.EPSILON or size.y <= MathGeo.EPSILON or size.z <= MathGeo.EPSILON:
		return
	if not _is_valid_basis(basis):
		return

	var uv_s: float = uv_scale if (is_finite(uv_scale) and uv_scale > MathGeo.EPSILON) else 1.0
	var cb: Color = _sanitize_color(vcolor_bottom)
	var ct: Color = _sanitize_color(vcolor_top)
	var flip: bool = basis.determinant() < 0.0

	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5

	var wx: float = size.x * basis.x.length() * uv_s
	var wy: float = size.y * basis.y.length() * uv_s
	var wz: float = size.z * basis.z.length() * uv_s

	var b_nn: Vector3 = center + basis * Vector3(-hx, -hy, -hz)
	var b_pn: Vector3 = center + basis * Vector3(hx, -hy, -hz)
	var b_pp: Vector3 = center + basis * Vector3(hx, -hy, hz)
	var b_np: Vector3 = center + basis * Vector3(-hx, -hy, hz)

	var t_nn: Vector3 = center + basis * Vector3(-hx, hy, -hz)
	var t_pn: Vector3 = center + basis * Vector3(hx, hy, -hz)
	var t_pp: Vector3 = center + basis * Vector3(hx, hy, hz)
	var t_np: Vector3 = center + basis * Vector3(-hx, hy, hz)

	# +Z face
	_emit_quad(
		st,
		b_np, Vector2(0.0, 0.0), cb,
		b_pp, Vector2(wx, 0.0), cb,
		t_pp, Vector2(wx, wy), ct,
		t_np, Vector2(0.0, wy), ct,
		flip
	)
	# -Z face
	_emit_quad(
		st,
		b_pn, Vector2(0.0, 0.0), cb,
		b_nn, Vector2(wx, 0.0), cb,
		t_nn, Vector2(wx, wy), ct,
		t_pn, Vector2(0.0, wy), ct,
		flip
	)
	# +X face
	_emit_quad(
		st,
		b_pp, Vector2(0.0, 0.0), cb,
		b_pn, Vector2(wz, 0.0), cb,
		t_pn, Vector2(wz, wy), ct,
		t_pp, Vector2(0.0, wy), ct,
		flip
	)
	# -X face
	_emit_quad(
		st,
		b_nn, Vector2(0.0, 0.0), cb,
		b_np, Vector2(wz, 0.0), cb,
		t_np, Vector2(wz, wy), ct,
		t_nn, Vector2(0.0, wy), ct,
		flip
	)
	# +Y top face
	_emit_quad(
		st,
		t_np, Vector2(0.0, 0.0), ct,
		t_pp, Vector2(wx, 0.0), ct,
		t_pn, Vector2(wx, wz), ct,
		t_nn, Vector2(0.0, wz), ct,
		flip
	)
	# -Y bottom face
	_emit_quad(
		st,
		b_nn, Vector2(0.0, 0.0), cb,
		b_pn, Vector2(wx, 0.0), cb,
		b_pp, Vector2(wx, wz), cb,
		b_np, Vector2(0.0, wz), cb,
		flip
	)


static func add_tapered_prism(
	st: SurfaceTool,
	base_center: Vector3,
	bottom_size: Vector2,
	top_size: Vector2,
	height: float,
	vcolor_bottom: Color = Color(0.68, 0.25, 0.0, 0.0),
	vcolor_top: Color = Color(1.0, 0.08, 0.0, 0.0),
	uv_scale: float = 1.0,
	basis: Basis = Basis.IDENTITY
) -> void:
	if st == null or not base_center.is_finite() or not bottom_size.is_finite() or not top_size.is_finite():
		return
	if not is_finite(height) or height <= MathGeo.EPSILON:
		return
	if bottom_size.x < 0.0 or bottom_size.y < 0.0 or top_size.x < 0.0 or top_size.y < 0.0:
		return
	if not _is_valid_basis(basis):
		return

	var bx: float = bottom_size.x * 0.5
	var bz: float = bottom_size.y * 0.5
	var tx: float = top_size.x * 0.5
	var tz: float = top_size.y * 0.5
	var eps: float = MathGeo.EPSILON
	if bx <= eps and bz <= eps and tx <= eps and tz <= eps:
		return

	var uv_s: float = uv_scale if (is_finite(uv_scale) and uv_scale > eps) else 1.0
	var cb: Color = _sanitize_color(vcolor_bottom)
	var ct: Color = _sanitize_color(vcolor_top)
	var flip: bool = basis.determinant() < 0.0

	var sx: float = basis.x.length() * uv_s
	var sy: float = basis.y.length() * uv_s
	var sz: float = basis.z.length() * uv_s

	var b_nn: Vector3 = base_center + basis * Vector3(-bx, 0.0, -bz)
	var b_pn: Vector3 = base_center + basis * Vector3(bx, 0.0, -bz)
	var b_pp: Vector3 = base_center + basis * Vector3(bx, 0.0, bz)
	var b_np: Vector3 = base_center + basis * Vector3(-bx, 0.0, bz)

	var t_nn: Vector3 = base_center + basis * Vector3(-tx, height, -tz)
	var t_pn: Vector3 = base_center + basis * Vector3(tx, height, -tz)
	var t_pp: Vector3 = base_center + basis * Vector3(tx, height, tz)
	var t_np: Vector3 = base_center + basis * Vector3(-tx, height, tz)

	var slant_z: float = sqrt((height * sy) * (height * sy) + ((bz - tz) * sz) * ((bz - tz) * sz))
	var slant_x: float = sqrt((height * sy) * (height * sy) + ((bx - tx) * sx) * ((bx - tx) * sx))

	# +Z face
	_emit_tapered_side(st, b_np, b_pp, t_pp, t_np, 2.0 * bx * sx, 2.0 * tx * sx, slant_z, cb, ct, flip)
	# -Z face
	_emit_tapered_side(st, b_pn, b_nn, t_nn, t_pn, 2.0 * bx * sx, 2.0 * tx * sx, slant_z, cb, ct, flip)
	# +X face
	_emit_tapered_side(st, b_pp, b_pn, t_pn, t_pp, 2.0 * bz * sz, 2.0 * tz * sz, slant_x, cb, ct, flip)
	# -X face
	_emit_tapered_side(st, b_nn, b_np, t_np, t_nn, 2.0 * bz * sz, 2.0 * tz * sz, slant_x, cb, ct, flip)

	# +Y top cap
	if tx > eps and tz > eps:
		var tw_x: float = 2.0 * tx * sx
		var tw_z: float = 2.0 * tz * sz
		_emit_quad(
			st,
			t_np, Vector2(0.0, 0.0), ct,
			t_pp, Vector2(tw_x, 0.0), ct,
			t_pn, Vector2(tw_x, tw_z), ct,
			t_nn, Vector2(0.0, tw_z), ct,
			flip
		)

	# -Y bottom cap
	if bx > eps and bz > eps:
		var bw_x: float = 2.0 * bx * sx
		var bw_z: float = 2.0 * bz * sz
		_emit_quad(
			st,
			b_nn, Vector2(0.0, 0.0), cb,
			b_pn, Vector2(bw_x, 0.0), cb,
			b_pp, Vector2(bw_x, bw_z), cb,
			b_np, Vector2(0.0, bw_z), cb,
			flip
		)


static func add_cylinder(
	st: SurfaceTool,
	base_pos: Vector3,
	radius_bottom: float,
	radius_top: float,
	height: float,
	segments: int = 16,
	cap_bottom: bool = true,
	cap_top: bool = true,
	vcolor_bottom: Color = Color(0.75, 0.25, 0.0, 0.0),
	vcolor_top: Color = Color(1.0, 0.1, 0.0, 0.0),
	basis: Basis = Basis.IDENTITY
) -> void:
	if st == null or not base_pos.is_finite():
		return
	if not is_finite(radius_bottom) or not is_finite(radius_top) or not is_finite(height):
		return
	if height <= MathGeo.EPSILON or radius_bottom < 0.0 or radius_top < 0.0:
		return
	if not _is_valid_basis(basis):
		return

	var eps: float = MathGeo.EPSILON
	var rb: float = radius_bottom
	var rt: float = radius_top
	if rb <= eps and rt <= eps:
		return

	var segs: int = clampi(segments, 3, 64)
	var cb: Color = _sanitize_color(vcolor_bottom)
	var ct: Color = _sanitize_color(vcolor_top)
	var flip: bool = basis.determinant() < 0.0

	var scale_r: float = 0.5 * (basis.x.length() + basis.z.length())
	var scale_h: float = basis.y.length()
	var circ: float = TAU * maxf(0.5 * (rb + rt), 0.1) * scale_r
	var slant: float = sqrt((height * scale_h) * (height * scale_h) + ((rb - rt) * scale_r) * ((rb - rt) * scale_r))

	var cos_a := PackedFloat32Array()
	var sin_a := PackedFloat32Array()
	cos_a.resize(segs + 1)
	sin_a.resize(segs + 1)
	for i: int in range(segs):
		var a: float = TAU * float(i) / float(segs)
		cos_a[i] = cos(a)
		sin_a[i] = sin(a)
	cos_a[segs] = 1.0
	sin_a[segs] = 0.0

	var bot_center: Vector3 = base_pos
	var top_center: Vector3 = base_pos + basis * Vector3(0.0, height, 0.0)

	for i: int in range(segs):
		var c0: float = cos_a[i]
		var s0: float = sin_a[i]
		var c1: float = cos_a[i + 1]
		var s1: float = sin_a[i + 1]

		var u0: float = circ * float(i) / float(segs)
		var u1: float = circ * float(i + 1) / float(segs)

		var b0: Vector3 = base_pos + basis * Vector3(rb * c0, 0.0, rb * s0)
		var b1: Vector3 = base_pos + basis * Vector3(rb * c1, 0.0, rb * s1)
		var t0: Vector3 = base_pos + basis * Vector3(rt * c0, height, rt * s0)
		var t1: Vector3 = base_pos + basis * Vector3(rt * c1, height, rt * s1)

		if rb > eps and rt > eps:
			_emit_tri(st, b0, Vector2(u0, 0.0), cb, b1, Vector2(u1, 0.0), cb, t1, Vector2(u1, slant), ct, flip)
			_emit_tri(st, b0, Vector2(u0, 0.0), cb, t1, Vector2(u1, slant), ct, t0, Vector2(u0, slant), ct, flip)
		elif rb > eps:
			var u_mid: float = 0.5 * (u0 + u1)
			_emit_tri(st, b0, Vector2(u0, 0.0), cb, b1, Vector2(u1, 0.0), cb, top_center, Vector2(u_mid, slant), ct, flip)
		else:
			var u_mid: float = 0.5 * (u0 + u1)
			_emit_tri(st, bot_center, Vector2(u_mid, 0.0), cb, t1, Vector2(u1, slant), ct, t0, Vector2(u0, slant), ct, flip)

		if cap_top and rt > eps:
			var r_uv_t: float = rt * scale_r
			_emit_tri(
				st,
				top_center, Vector2.ZERO, ct,
				t0, Vector2(r_uv_t * c0, r_uv_t * s0), ct,
				t1, Vector2(r_uv_t * c1, r_uv_t * s1), ct,
				flip
			)

		if cap_bottom and rb > eps:
			var r_uv_b: float = rb * scale_r
			_emit_tri(
				st,
				bot_center, Vector2.ZERO, cb,
				b1, Vector2(r_uv_b * c1, r_uv_b * s1), cb,
				b0, Vector2(r_uv_b * c0, r_uv_b * s0), cb,
				flip
			)


# ==============================================================================
# 3. Complex Architectural Detail Builders
# ==============================================================================

static func add_fluted_column(
	st: SurfaceTool,
	base_pos: Vector3,
	radius: float,
	height: float,
	flutes: int = 16,
	style: StringName = &"ionic",
	vcolor_base: Color = Color(0.72, 0.28, 0.0, 0.2),
	vcolor_top: Color = Color(1.0, 0.12, 0.0, 0.2)
) -> void:
	if st == null or not base_pos.is_finite() or not is_finite(radius) or not is_finite(height):
		return
	if radius <= _MIN_DIM or height <= _MIN_DIM:
		return

	var n_flutes: int = clampi(flutes, 3, 32)
	var st_key: String = String(style).to_lower()
	if st_key != "doric" and st_key != "corinthian":
		st_key = "ionic"

	var cb: Color = _sanitize_color(vcolor_base)
	var ct: Color = _sanitize_color(vcolor_top)

	# Exact proportional split summing to 1.000 * height (fits [base_pos.y, base_pos.y + height]).
	var h_base: float = clampf(minf(height * 0.115, radius * 1.10), height * 0.08, height * 0.14)
	var h_cap: float
	if st_key == "doric":
		h_cap = clampf(minf(height * 0.11, radius * 1.15), height * 0.08, height * 0.13)
	elif st_key == "corinthian":
		h_cap = clampf(minf(height * 0.145, radius * 1.75), height * 0.11, height * 0.16)
	else:
		h_cap = clampf(minf(height * 0.125, radius * 1.30), height * 0.09, height * 0.14)

	var h_shaft: float = height - h_base - h_cap
	var y0: float = base_pos.y
	var y_base_top: float = y0 + h_base
	var y_shaft_top: float = y_base_top + h_shaft

	# Part A: Square plinth + 7-ring Attic molded torus/scotia base.
	var plinth_h: float = 0.44 * h_base
	add_box(
		st,
		Vector3(base_pos.x, y0 + 0.5 * plinth_h, base_pos.z),
		Vector3(2.64 * radius, plinth_h, 2.64 * radius),
		_mod_vcolor(cb, 0.85, 0.12),
		cb.lerp(ct, 0.10),
		1.0,
		Basis.IDENTITY
	)

	var base_segs: int = clampi(n_flutes * 2, 16, 32)
	var attic_y := PackedFloat32Array([
		y0 + 0.44 * h_base,
		y0 + 0.55 * h_base,
		y0 + 0.66 * h_base,
		y0 + 0.74 * h_base,
		y0 + 0.84 * h_base,
		y0 + 0.94 * h_base,
		y_base_top,
	])
	var attic_r := PackedFloat32Array([
		1.24 * radius,
		1.30 * radius,
		1.18 * radius,
		1.07 * radius,
		1.14 * radius,
		1.06 * radius,
		1.00 * radius,
	])
	var attic_c := PackedColorArray([
		_mod_vcolor(cb, 0.84, 0.08),
		_mod_vcolor(cb, 1.00, 0.00),
		_mod_vcolor(cb, 0.86, 0.04),
		_mod_vcolor(cb, 0.70, 0.12),
		_mod_vcolor(cb, 0.96, 0.02),
		_mod_vcolor(cb, 0.90, 0.02),
		_mod_vcolor(cb, 0.88, 0.04),
	])
	_add_lathe_stack(st, base_pos.x, base_pos.z, attic_y, attic_r, attic_c, base_segs, true, true, y0)

	# Part B: 7-ring entasis fluted shaft with circular end-seams and sculpted flutes.
	var t_rings := PackedFloat32Array([0.00, 0.035, 0.22, 0.45, 0.72, 0.965, 1.00])
	var flute_masks := PackedFloat32Array([0.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.0])
	var sub_per_flute: int = 5 if n_flutes <= 24 else 3
	var fillet_frac: float = 0.04 if st_key == "doric" else 0.16
	var flute_depth: float = 0.075
	var d_theta: float = TAU / float(n_flutes)
	var perim_count: int = n_flutes * sub_per_flute
	var circ_ref: float = TAU * radius

	var sub_fracs := PackedFloat32Array()
	var sub_depth_k := PackedFloat32Array()
	var sub_ao := PackedFloat32Array()
	var sub_weather := PackedFloat32Array()
	if sub_per_flute == 5:
		sub_fracs = PackedFloat32Array([
			0.0,
			fillet_frac,
			fillet_frac + (1.0 - fillet_frac) * 0.28,
			fillet_frac + (1.0 - fillet_frac) * 0.50,
			fillet_frac + (1.0 - fillet_frac) * 0.72,
		])
		sub_depth_k = PackedFloat32Array([0.0, 0.0, 0.80, 1.00, 0.80])
		sub_ao = PackedFloat32Array([1.00, 1.00, 0.78, 0.66, 0.78])
		sub_weather = PackedFloat32Array([0.0, 0.0, 0.07, 0.12, 0.07])
	else:
		sub_fracs = PackedFloat32Array([
			0.0,
			fillet_frac,
			fillet_frac + (1.0 - fillet_frac) * 0.50,
		])
		sub_depth_k = PackedFloat32Array([0.0, 0.0, 1.00])
		sub_ao = PackedFloat32Array([1.00, 1.00, 0.66])
		sub_weather = PackedFloat32Array([0.0, 0.0, 0.12])

	var ring_cos := PackedFloat32Array()
	var ring_sin := PackedFloat32Array()
	var ring_u := PackedFloat32Array()
	var ring_dk := PackedFloat32Array()
	var ring_ao := PackedFloat32Array()
	var ring_w := PackedFloat32Array()
	ring_cos.resize(perim_count + 1)
	ring_sin.resize(perim_count + 1)
	ring_u.resize(perim_count + 1)
	ring_dk.resize(perim_count + 1)
	ring_ao.resize(perim_count + 1)
	ring_w.resize(perim_count + 1)

	for f: int in range(n_flutes):
		var theta0: float = float(f) * d_theta
		for j: int in range(sub_per_flute):
			var idx: int = f * sub_per_flute + j
			var ang: float = theta0 + sub_fracs[j] * d_theta
			ring_cos[idx] = cos(ang)
			ring_sin[idx] = sin(ang)
			ring_u[idx] = (ang / TAU) * circ_ref
			ring_dk[idx] = sub_depth_k[j]
			ring_ao[idx] = sub_ao[j]
			ring_w[idx] = sub_weather[j]

	ring_cos[perim_count] = ring_cos[0]
	ring_sin[perim_count] = ring_sin[0]
	ring_u[perim_count] = circ_ref
	ring_dk[perim_count] = ring_dk[0]
	ring_ao[perim_count] = ring_ao[0]
	ring_w[perim_count] = ring_w[0]

	var ring_count: int = t_rings.size()
	for r_idx: int in range(ring_count - 1):
		var t0: float = t_rings[r_idx]
		var t1: float = t_rings[r_idx + 1]
		var m0: float = flute_masks[r_idx]
		var m1: float = flute_masks[r_idx + 1]

		var y_lo: float = y_base_top + t0 * h_shaft
		var y_hi: float = y_base_top + t1 * h_shaft
		var rad0: float = radius * (1.0 + 0.025 * sin(PI * t0) - 0.14 * t0 * t0)
		var rad1: float = radius * (1.0 + 0.025 * sin(PI * t1) - 0.14 * t1 * t1)
		var col0_base: Color = cb.lerp(ct, t0)
		var col1_base: Color = cb.lerp(ct, t1)
		var neck_ao1: float = 0.86 if (r_idx + 1) == ring_count - 1 else 1.0
		var v0_uv: float = y_lo - y0
		var v1_uv: float = y_hi - y0

		for i: int in range(perim_count):
			var c_a0: float = ring_cos[i]
			var s_a0: float = ring_sin[i]
			var c_a1: float = ring_cos[i + 1]
			var s_a1: float = ring_sin[i + 1]

			var r00: float = rad0 * (1.0 - m0 * ring_dk[i] * flute_depth)
			var r10: float = rad0 * (1.0 - m0 * ring_dk[i + 1] * flute_depth)
			var r01: float = rad1 * (1.0 - m1 * ring_dk[i] * flute_depth)
			var r11: float = rad1 * (1.0 - m1 * ring_dk[i + 1] * flute_depth)

			var p00 := Vector3(base_pos.x + r00 * c_a0, y_lo, base_pos.z + r00 * s_a0)
			var p10 := Vector3(base_pos.x + r10 * c_a1, y_lo, base_pos.z + r10 * s_a1)
			var p11 := Vector3(base_pos.x + r11 * c_a1, y_hi, base_pos.z + r11 * s_a1)
			var p01 := Vector3(base_pos.x + r01 * c_a0, y_hi, base_pos.z + r01 * s_a0)

			var ao00: float = lerpf(1.0, ring_ao[i], m0)
			var ao10: float = lerpf(1.0, ring_ao[i + 1], m0)
			var ao01: float = lerpf(1.0, ring_ao[i], m1) * neck_ao1
			var ao11: float = lerpf(1.0, ring_ao[i + 1], m1) * neck_ao1

			var c00: Color = _mod_vcolor(col0_base, ao00, ring_w[i] * m0)
			var c10: Color = _mod_vcolor(col0_base, ao10, ring_w[i + 1] * m0)
			var c01: Color = _mod_vcolor(col1_base, ao01, ring_w[i] * m1)
			var c11: Color = _mod_vcolor(col1_base, ao11, ring_w[i + 1] * m1)

			var u0: float = ring_u[i]
			var u1: float = ring_u[i + 1]
			# CW outward winding: T_y x T_theta = outward radial.
			_emit_tri(st, p00, Vector2(u0, v0_uv), c00, p10, Vector2(u1, v0_uv), c10, p11, Vector2(u1, v1_uv), c11, false)
			_emit_tri(st, p00, Vector2(u0, v0_uv), c00, p11, Vector2(u1, v1_uv), c11, p01, Vector2(u0, v1_uv), c01, false)

	# Part C: Style-differentiated capital (flush at y_shaft_top + h_cap == base_pos.y + height).
	var c_neck: Color = _mod_vcolor(ct, 0.72, 0.10)
	var c_mid: Color = _mod_vcolor(ct, 0.90, 0.04)
	var c_bright: Color = _mod_vcolor(ct, 1.00, 0.00)
	var c_under: Color = _mod_vcolor(ct, 0.64, 0.14)

	if st_key == "doric":
		var doric_y := PackedFloat32Array([
			y_shaft_top,
			y_shaft_top + 0.07 * h_cap,
			y_shaft_top + 0.14 * h_cap,
			y_shaft_top + 0.40 * h_cap,
			y_shaft_top + 0.62 * h_cap,
		])
		var doric_r := PackedFloat32Array([
			0.86 * radius,
			0.96 * radius,
			0.90 * radius,
			1.14 * radius,
			1.28 * radius,
		])
		var doric_c := PackedColorArray([c_neck, c_mid, c_neck, _mod_vcolor(ct, 0.76, 0.08), c_bright])
		_add_lathe_stack(st, base_pos.x, base_pos.z, doric_y, doric_r, doric_c, base_segs, true, true, y0)

		var ab_h: float = 0.38 * h_cap
		add_box(
			st,
			Vector3(base_pos.x, y_shaft_top + 0.62 * h_cap + 0.5 * ab_h, base_pos.z),
			Vector3(2.64 * radius, ab_h, 2.64 * radius),
			c_under,
			c_bright,
			1.0,
			Basis.IDENTITY
		)
	elif st_key == "corinthian":
		var bell_y := PackedFloat32Array([
			y_shaft_top,
			y_shaft_top + 0.05 * h_cap,
			y_shaft_top + 0.10 * h_cap,
			y_shaft_top + 0.42 * h_cap,
			y_shaft_top + 0.68 * h_cap,
			y_shaft_top + 0.80 * h_cap,
		])
		var bell_r := PackedFloat32Array([
			0.86 * radius,
			0.96 * radius,
			0.88 * radius,
			0.96 * radius,
			1.12 * radius,
			1.28 * radius,
		])
		var bell_c := PackedColorArray([c_neck, c_mid, c_neck, _mod_vcolor(ct, 0.78, 0.08), c_mid, c_bright])
		_add_lathe_stack(st, base_pos.x, base_pos.z, bell_y, bell_r, bell_c, base_segs, true, true, y0)

		# Two staggered tiers of 8 acanthus leaves + 4 corner helices.
		var c_leaf_base: Color = _mod_vcolor(ct, 0.60, 0.14)
		var c_leaf_tip: Color = _mod_vcolor(ct, 0.96, 0.02)
		var leaf_t: float = minf(0.15 * radius, 0.14 * h_cap)
		var tilt_lower: float = deg_to_rad(20.0)
		var tilt_upper: float = deg_to_rad(23.0)
		var lower_h: float = 0.36 * h_cap
		var upper_h: float = 0.40 * h_cap

		for tier: int in range(2):
			var phase: float = 0.0 if tier == 0 else (TAU / 16.0)
			var y_leaf: float = y_shaft_top + (0.10 if tier == 0 else 0.36) * h_cap
			var r_start: float = (0.94 if tier == 0 else 1.02) * radius
			var l_h: float = lower_h if tier == 0 else upper_h
			var tilt: float = tilt_lower if tier == 0 else tilt_upper
			var w_bot: float = (0.42 if tier == 0 else 0.40) * radius
			var w_top: float = (0.22 if tier == 0 else 0.20) * radius

			for k: int in range(8):
				var ang: float = float(k) * (TAU / 8.0) + phase
				var rad_v := Vector3(cos(ang), 0.0, sin(ang))
				var tan_v := Vector3(-sin(ang), 0.0, cos(ang))
				var leaf_x: Vector3 = -tan_v
				var leaf_y: Vector3 = (Vector3.UP * cos(tilt) + rad_v * sin(tilt)).normalized()
				var leaf_z: Vector3 = (rad_v * cos(tilt) - Vector3.UP * sin(tilt)).normalized()
				var leaf_basis := Basis(leaf_x, leaf_y, leaf_z)
				var leaf_origin := Vector3(base_pos.x + rad_v.x * r_start, y_leaf, base_pos.z + rad_v.z * r_start)
				add_tapered_prism(
					st,
					leaf_origin,
					Vector2(w_bot, leaf_t),
					Vector2(w_top, leaf_t * 0.55),
					l_h,
					c_leaf_base,
					c_leaf_tip,
					1.0,
					leaf_basis
				)

		# 4 Corner Helices supporting abacus corners.
		var helix_t: float = minf(0.14 * radius, 0.12 * h_cap)
		var helix_h: float = 0.16 * h_cap
		var helix_tilt: float = deg_to_rad(32.0)
		for k: int in range(4):
			var ang: float = (float(k) + 0.5) * (PI * 0.5)
			var rad_v := Vector3(cos(ang), 0.0, sin(ang))
			var tan_v := Vector3(-sin(ang), 0.0, cos(ang))
			var h_x: Vector3 = -tan_v
			var h_y: Vector3 = (Vector3.UP * cos(helix_tilt) + rad_v * sin(helix_tilt)).normalized()
			var h_z: Vector3 = (rad_v * cos(helix_tilt) - Vector3.UP * sin(helix_tilt)).normalized()
			var h_basis := Basis(h_x, h_y, h_z)
			var h_origin := Vector3(base_pos.x + rad_v.x * 1.24 * radius, y_shaft_top + 0.65 * h_cap, base_pos.z + rad_v.z * 1.24 * radius)
			add_tapered_prism(
				st,
				h_origin,
				Vector2(0.28 * radius, helix_t),
				Vector2(0.22 * radius, helix_t * 0.85),
				helix_h,
				_mod_vcolor(ct, 0.72, 0.10),
				c_leaf_tip,
				1.0,
				h_basis
			)

		# Two-tier molded Corinthian abacus (0.80 -> 1.00 * h_cap).
		var ab_lo_h: float = 0.08 * h_cap
		var ab_hi_h: float = 0.12 * h_cap
		add_box(
			st,
			Vector3(base_pos.x, y_shaft_top + 0.80 * h_cap + 0.5 * ab_lo_h, base_pos.z),
			Vector3(2.50 * radius, ab_lo_h, 2.50 * radius),
			c_under,
			c_mid,
			1.0,
			Basis.IDENTITY
		)
		add_box(
			st,
			Vector3(base_pos.x, y_shaft_top + 0.88 * h_cap + 0.5 * ab_hi_h, base_pos.z),
			Vector3(2.76 * radius, ab_hi_h, 2.76 * radius),
			c_mid,
			c_bright,
			1.0,
			Basis.IDENTITY
		)
	else:
		# Ionic capital: astragal + echinus + bolster cushion + paired lateral scroll volutes + 2-tier abacus.
		var ionic_y := PackedFloat32Array([
			y_shaft_top,
			y_shaft_top + 0.08 * h_cap,
			y_shaft_top + 0.16 * h_cap,
			y_shaft_top + 0.36 * h_cap,
			y_shaft_top + 0.56 * h_cap,
		])
		var ionic_r := PackedFloat32Array([
			0.86 * radius,
			0.98 * radius,
			0.92 * radius,
			1.06 * radius,
			1.18 * radius,
		])
		var ionic_c := PackedColorArray([c_neck, c_mid, c_neck, _mod_vcolor(ct, 0.82, 0.06), c_bright])
		_add_lathe_stack(st, base_pos.x, base_pos.z, ionic_y, ionic_r, ionic_c, base_segs, true, true, y0)

		var bol_h: float = 0.28 * h_cap
		add_box(
			st,
			Vector3(base_pos.x, y_shaft_top + 0.48 * h_cap + 0.5 * bol_h, base_pos.z),
			Vector3(3.04 * radius, bol_h, 1.90 * radius),
			_mod_vcolor(ct, 0.74, 0.10),
			c_mid,
			1.0,
			Basis.IDENTITY
		)

		# Paired lateral scroll volutes along +/-X with horizontal axis along Z (det = +1).
		var vol_basis := Basis(Vector3.RIGHT, Vector3.FORWARD, Vector3.UP)
		var r_vol: float = minf(0.36 * radius, 0.28 * h_cap)
		var y_vol: float = y_shaft_top + 0.48 * h_cap
		var vol_len: float = 2.18 * radius
		var eye_len: float = 2.34 * radius
		var c_eye: Color = _mod_vcolor(ct, 0.96, 0.02)
		for side_sign: float in [-1.0, 1.0]:
			var vx: float = base_pos.x + side_sign * 1.32 * radius
			add_cylinder(
				st,
				Vector3(vx, y_vol, base_pos.z + 0.5 * vol_len),
				r_vol,
				r_vol,
				vol_len,
				12,
				true,
				true,
				_mod_vcolor(ct, 0.76, 0.08),
				c_mid,
				vol_basis
			)
			add_cylinder(
				st,
				Vector3(vx, y_vol, base_pos.z + 0.5 * eye_len),
				0.45 * r_vol,
				0.45 * r_vol,
				eye_len,
				10,
				true,
				true,
				c_eye,
				c_bright,
				vol_basis
			)

		# Two-tier molded square abacus (0.76 -> 1.00 * h_cap).
		var ab_lo_h: float = 0.10 * h_cap
		var ab_hi_h: float = 0.14 * h_cap
		add_box(
			st,
			Vector3(base_pos.x, y_shaft_top + 0.76 * h_cap + 0.5 * ab_lo_h, base_pos.z),
			Vector3(2.36 * radius, ab_lo_h, 2.36 * radius),
			_mod_vcolor(ct, 0.74, 0.10),
			c_mid,
			1.0,
			Basis.IDENTITY
		)
		add_box(
			st,
			Vector3(base_pos.x, y_shaft_top + 0.86 * h_cap + 0.5 * ab_hi_h, base_pos.z),
			Vector3(2.58 * radius, ab_hi_h, 2.58 * radius),
			c_mid,
			c_bright,
			1.0,
			Basis.IDENTITY
		)


static func add_voussoir_arch(
	st: SurfaceTool,
	center_base: Vector3,
	span_width: float,
	clear_height: float,
	depth: float,
	arch_thickness: float = 0.65,
	segments: int = 12,
	facing_axis: Vector3 = Vector3.FORWARD,
	gothic_pointed: bool = false,
	vcolor: Color = Color(0.85, 0.2, 0.0, 0.15)
) -> void:
	if st == null or not center_base.is_finite():
		return
	if not is_finite(span_width) or not is_finite(clear_height) or not is_finite(depth) or not is_finite(arch_thickness):
		return
	if span_width <= _MIN_DIM or clear_height <= _MIN_DIM or depth <= _MIN_DIM or arch_thickness <= _MIN_DIM:
		return

	var frame: Dictionary = _make_local_frame(facing_axis)
	var right: Vector3 = frame["right"]
	var up: Vector3 = frame["up"]
	var fwd: Vector3 = frame["forward"]

	var vc: Color = _sanitize_color(vcolor)
	var half_span: float = span_width * 0.5
	var half_depth: float = depth * 0.5

	var n_segs: int = clampi(segments, 4, 48)
	if gothic_pointed and (n_segs % 2) != 0:
		n_segs += 1
	var half_segs: int = n_segs >> 1

	var p_in := PackedVector2Array()
	var p_out := PackedVector2Array()
	p_in.resize(n_segs + 1)
	p_out.resize(n_segs + 1)

	var spring_y: float = 0.0
	if not gothic_pointed:
		var rx: float = half_span
		var ry: float = minf(half_span, clear_height)
		spring_y = maxf(0.0, clear_height - ry)
		for k: int in range(n_segs + 1):
			var t: float = float(k) / float(n_segs)
			var theta: float = PI * (1.0 - t)
			var pt_in := Vector2(rx * cos(theta), spring_y + ry * sin(theta))
			var n_rad: Vector2 = Vector2(ry * cos(theta), rx * sin(theta)).normalized()
			p_in[k] = pt_in
			p_out[k] = pt_in + n_rad * arch_thickness
		p_in[0] = Vector2(-half_span, spring_y)
		p_out[0] = Vector2(-half_span - arch_thickness, spring_y)
		p_in[n_segs] = Vector2(half_span, spring_y)
		p_out[n_segs] = Vector2(half_span + arch_thickness, spring_y)
		if (n_segs % 2) == 0:
			p_in[half_segs] = Vector2(0.0, clear_height)
			p_out[half_segs] = Vector2(0.0, clear_height + arch_thickness)
	else:
		var arch_rise: float = minf(clear_height, half_span * 1.45)
		spring_y = maxf(0.0, clear_height - arch_rise)
		var c_x: float
		var c_y: float = 0.0
		var rad_in: float
		if arch_rise > half_span * 1.05:
			c_x = (arch_rise * arch_rise - half_span * half_span) / (2.0 * half_span)
			rad_in = c_x + half_span
		else:
			c_x = 0.35 * half_span
			c_y = (arch_rise * arch_rise - half_span * half_span - 2.0 * c_x * half_span) / (2.0 * maxf(arch_rise, _MIN_DIM))
			rad_in = Vector2(-half_span - c_x, -c_y).length()

		var center_l := Vector2(c_x, spring_y + c_y)
		# Avoid IEEE-754 signed-zero branch flip: atan2(-0.0, negative) == -PI.
		var theta_start: float = PI if absf(c_y) <= MathGeo.EPSILON else atan2(-c_y, -half_span - c_x)
		if theta_start < 0.0:
			theta_start += TAU
		var theta_in_apex: float = atan2(arch_rise - c_y, -c_x)
		if theta_in_apex < 0.0:
			theta_in_apex += TAU
		var rad_out: float = rad_in + arch_thickness
		var v_out_apex: float = spring_y + c_y + sqrt(maxf(rad_out * rad_out - c_x * c_x, 1e-6))
		var theta_out_apex: float = atan2(v_out_apex - (spring_y + c_y), -c_x)
		if theta_out_apex < 0.0:
			theta_out_apex += TAU

		for k: int in range(half_segs + 1):
			var s: float = float(k) / float(half_segs)
			var th_in: float = lerpf(theta_start, theta_in_apex, s)
			var th_out: float = lerpf(theta_start, theta_out_apex, s)
			p_in[k] = center_l + Vector2(cos(th_in), sin(th_in)) * rad_in
			p_out[k] = center_l + Vector2(cos(th_out), sin(th_out)) * rad_out

		p_in[0] = Vector2(-half_span, spring_y)
		p_out[0] = Vector2(-half_span - arch_thickness, spring_y)
		p_in[half_segs] = Vector2(0.0, clear_height)
		p_out[half_segs] = Vector2(0.0, v_out_apex)

		for k: int in range(half_segs + 1, n_segs + 1):
			var m: int = n_segs - k
			p_in[k] = Vector2(-p_in[m].x, p_in[m].y)
			p_out[k] = Vector2(-p_out[m].x, p_out[m].y)

	# Jamb piers & flush impost molding (strictly outside |u| < half_span, zero pier/impost overlap).
	if spring_y > 0.005:
		var pier_bot_col: Color = _mod_vcolor(vc, 0.78, 0.14)
		var pier_top_col: Color = _mod_vcolor(vc, 0.96, 0.02)
		var imp_h: float = minf(clampf(minf(spring_y * 0.12, 0.14), 0.04, 0.16), spring_y)
		var pier_h: float = spring_y - imp_h
		var imp_out: float = minf(0.04, arch_thickness * 0.15)
		var imp_w: float = arch_thickness + imp_out
		var imp_d: float = depth + 2.0 * minf(0.04, depth * 0.10)
		var imp_bot_col: Color = _mod_vcolor(vc, 0.66, 0.16)
		var imp_top_col: Color = _mod_vcolor(vc, 1.04, 0.00)

		var imp_half_d: float = 0.5 * imp_d
		for side_sign: float in [-1.0, 1.0]:
			var pier_u0: float = -half_span - arch_thickness if side_sign < 0.0 else half_span
			var pier_u1: float = -half_span if side_sign < 0.0 else (half_span + arch_thickness)
			if pier_h > _MIN_DIM:
				_emit_frame_box(
					st,
					center_base,
					right,
					up,
					fwd,
					pier_u0,
					pier_u1,
					0.0,
					pier_h,
					-half_depth,
					half_depth,
					pier_bot_col,
					pier_top_col
				)
			var imp_u0: float = -half_span - imp_w if side_sign < 0.0 else half_span
			var imp_u1: float = -half_span if side_sign < 0.0 else (half_span + imp_w)
			_emit_frame_box(
				st,
				center_base,
				right,
				up,
				fwd,
				imp_u0,
				imp_u1,
				pier_h,
				spring_y,
				-imp_half_d,
				imp_half_d,
				imp_bot_col,
				imp_top_col
			)

	# Closed 6-face rusticated voussoir wedges + proud keystone.
	var c_front: Color = vc
	var c_intrados: Color = _mod_vcolor(vc, 0.68, 0.18)
	var c_extrados: Color = _mod_vcolor(vc, 1.12, 0.00)
	var c_bed: Color = _mod_vcolor(vc, 0.80, 0.08)

	for k: int in range(n_segs):
		var is_keystone: bool
		if not gothic_pointed and (n_segs % 2) == 1:
			is_keystone = (k == half_segs)
		else:
			is_keystone = (k == half_segs - 1 or k == half_segs)

		var proud_d: float = (0.07 if is_keystone else (0.022 if (k % 2) == 0 else 0.0)) * minf(depth, 1.2)
		var proud_ext: float = (0.14 if is_keystone else (0.03 if (k % 2) == 0 else 0.0)) * arch_thickness

		var in0: Vector2 = p_in[k]
		var in1: Vector2 = p_in[k + 1]
		var base_out0: Vector2 = p_out[k]
		var base_out1: Vector2 = p_out[k + 1]

		var dir0: Vector2 = Vector2(0.0, 1.0) if (gothic_pointed and k == half_segs) else (base_out0 - in0).normalized()
		var dir1: Vector2 = Vector2(0.0, 1.0) if (gothic_pointed and (k + 1) == half_segs) else (base_out1 - in1).normalized()
		var q_out0: Vector2 = base_out0 + dir0 * proud_ext
		var q_out1: Vector2 = base_out1 + dir1 * proud_ext
		var w_k: float = half_depth + proud_d

		var stone_front: Color = _mod_vcolor(c_front, 1.06 if is_keystone else (0.98 if (k % 2) == 0 else 0.92), 0.0)
		_emit_quad_prism_6face(
			st,
			center_base,
			right,
			up,
			fwd,
			in0,
			in1,
			q_out1,
			q_out0,
			-w_k,
			w_k,
			stone_front,
			c_intrados,
			c_extrados,
			c_bed
		)


static func add_corbeled_cornice(
	st: SurfaceTool,
	center_base: Vector3,
	footprint: Vector2,
	depth_steps: int = 3,
	step_height: float = 0.28,
	step_outset: float = 0.22,
	vcolor: Color = Color(0.72, 0.35, 0.0, 0.3)
) -> void:
	if st == null or not center_base.is_finite() or not footprint.is_finite():
		return
	if not is_finite(step_height) or not is_finite(step_outset):
		return
	if footprint.x <= _MIN_DIM or footprint.y <= _MIN_DIM or step_height <= _MIN_DIM:
		return

	var steps: int = clampi(depth_steps, 1, 16)
	var outset: float = maxf(step_outset, 0.0)
	var vc: Color = _sanitize_color(vcolor)
	var denom: float = float(maxi(steps - 1, 1))

	for i: int in range(steps):
		var tier_w: float = footprint.x + 2.0 * float(i + 1) * outset
		var tier_d: float = footprint.y + 2.0 * float(i + 1) * outset
		var y_bot: float = center_base.y + float(i) * step_height
		var y_top: float = y_bot + step_height
		var t_tier: float = float(i) / denom

		var c_soffit: Color = _mod_vcolor(vc, lerpf(0.52, 0.64, t_tier), 0.22, 0.25)
		var c_side_bot: Color = _mod_vcolor(vc, lerpf(0.78, 0.94, t_tier), 0.08 * (1.0 - t_tier), 0.30)
		var c_side_top: Color = _mod_vcolor(vc, lerpf(0.92, 1.08, t_tier), -vc.g * 0.15, 0.30)
		var c_crown: Color = MathGeo.pack_vertex_color(
			clampf(lerpf(0.88, 1.0, t_tier), 0.0, 1.0),
			clampf(vc.g * 0.75 + 0.12, 0.0, 1.0),
			vc.b,
			vc.a
		)

		_add_cornice_tier_box(
			st,
			center_base.x,
			center_base.z,
			y_bot,
			y_top,
			tier_w,
			tier_d,
			c_soffit,
			c_side_bot,
			c_side_top,
			c_crown
		)

	# Classical dentil course tucked strictly inside the top crown overhang.
	if steps >= 2 and outset >= 0.06 and minf(footprint.x, footprint.y) >= 1.5:
		var p_tier: int = steps - 2
		var pw: float = footprint.x + 2.0 * float(p_tier + 1) * outset
		var pd: float = footprint.y + 2.0 * float(p_tier + 1) * outset
		var y_dentil_top: float = center_base.y + float(steps - 1) * step_height
		var dh: float = step_height * 0.72
		var dd: float = outset * 0.70
		var dw: float = clampf(step_height * 0.65, 0.12, 0.38)
		var dp: float = dw * 2.0
		var dentil_y: float = y_dentil_top - 0.5 * dh
		var c_dent_bot: Color = _mod_vcolor(vc, 0.66, 0.18, 0.25)
		var c_dent_top: Color = _mod_vcolor(vc, 0.90, 0.06, 0.30)

		var cnt_x: int = mini(maxi(int(floorf((pw - 2.0 * dw) / dp)), 1), 48)
		var span_x: float = float(cnt_x - 1) * dp
		for d: int in range(cnt_x):
			var dx: float = -0.5 * span_x + float(d) * dp
			for z_sign: float in [-1.0, 1.0]:
				var dz: float = z_sign * (0.5 * pd + 0.5 * dd)
				add_box(
					st,
					Vector3(center_base.x + dx, dentil_y, center_base.z + dz),
					Vector3(dw, dh, dd),
					c_dent_bot,
					c_dent_top,
					1.0,
					Basis.IDENTITY
				)

		var cnt_z: int = mini(maxi(int(floorf((pd - 2.0 * dw) / dp)), 1), 48)
		var span_z: float = float(cnt_z - 1) * dp
		for d: int in range(cnt_z):
			var dz: float = -0.5 * span_z + float(d) * dp
			for x_sign: float in [-1.0, 1.0]:
				var dx: float = x_sign * (0.5 * pw + 0.5 * dd)
				add_box(
					st,
					Vector3(center_base.x + dx, dentil_y, center_base.z + dz),
					Vector3(dd, dh, dw),
					c_dent_bot,
					c_dent_top,
					1.0,
					Basis.IDENTITY
				)


static func add_cornice(
	st: SurfaceTool,
	center_base: Vector3,
	footprint: Vector2,
	depth_steps: int = 3,
	step_height: float = 0.28,
	step_outset: float = 0.22,
	vcolor: Color = Color(0.72, 0.35, 0.0, 0.3)
) -> void:
	add_corbeled_cornice(st, center_base, footprint, depth_steps, step_height, step_outset, vcolor)


static func add_window_mullion_grid(
	st: SurfaceTool,
	center: Vector3,
	width: float,
	height: float,
	cols: int,
	rows: int,
	frame_depth: float = 0.18,
	bar_width: float = 0.09,
	normal_dir: Vector3 = Vector3.FORWARD,
	vcolor: Color = Color(0.65, 0.2, 0.0, 0.5)
) -> void:
	if st == null or not center.is_finite():
		return
	if not is_finite(width) or not is_finite(height) or not is_finite(frame_depth) or not is_finite(bar_width):
		return
	if width <= _MIN_DIM or height <= _MIN_DIM:
		return

	var frame: Dictionary = _make_local_frame(normal_dir)
	var right: Vector3 = frame["right"]
	var up: Vector3 = frame["up"]
	var fwd: Vector3 = frame["forward"]
	var frame_basis: Basis = frame["basis"]

	var vc: Color = _sanitize_color(vcolor)
	var c_count: int = clampi(cols, 1, 32)
	var r_count: int = clampi(rows, 1, 32)
	var fd: float = clampf(frame_depth, 0.02, 4.0)
	var bw_max: float = minf(width, height) * 0.25
	var bw: float = clampf(bar_width, minf(0.015, bw_max), bw_max)

	var half_w: float = width * 0.5
	var half_h: float = height * 0.5
	var inner_w: float = width - 2.0 * bw
	var inner_h: float = height - 2.0 * bw
	var sill_extra: float = clampf(fd * 0.32, 0.02, 0.12)

	# Top Lintel
	add_box(
		st,
		center + up * (half_h - 0.5 * bw),
		Vector3(width, bw, fd),
		_mod_vcolor(vc, 0.80, 0.06),
		_mod_vcolor(vc, 1.12, 0.00),
		1.0,
		frame_basis
	)
	# Bottom Proud Sill
	add_box(
		st,
		center + up * (-half_h + 0.5 * bw) + fwd * (0.5 * sill_extra),
		Vector3(width + 0.70 * bw, bw, fd + sill_extra),
		_mod_vcolor(vc, 0.72, 0.12),
		_mod_vcolor(vc, 1.10, 0.00),
		1.0,
		frame_basis
	)
	# Left & Right Jambs (butted strictly inside top lintel and bottom sill)
	if inner_h > _MIN_DIM:
		var c_jamb_bot: Color = _mod_vcolor(vc, 0.85, 0.06)
		var c_jamb_top: Color = vc
		add_box(
			st,
			center + right * (-half_w + 0.5 * bw),
			Vector3(bw, inner_h, fd),
			c_jamb_bot,
			c_jamb_top,
			1.0,
			frame_basis
		)
		add_box(
			st,
			center + right * (half_w - 0.5 * bw),
			Vector3(bw, inner_h, fd),
			c_jamb_bot,
			c_jamb_top,
			1.0,
			frame_basis
		)

	# Recessed Vertical Mullions (0.70 * fd)
	if c_count > 1 and inner_w > _MIN_DIM and inner_h > _MIN_DIM:
		var mw_max: float = (inner_w / float(c_count)) * 0.45
		var mullion_w: float = clampf(bw * 0.75, minf(0.012, mw_max), mw_max)
		var m_bot: Color = _mod_vcolor(vc, 0.82, 0.06)
		var m_top: Color = _mod_vcolor(vc, 0.92, 0.02)
		for ci: int in range(1, c_count):
			var u_off: float = -0.5 * inner_w + inner_w * float(ci) / float(c_count)
			add_box(
				st,
				center + right * u_off + fwd * (-0.10 * fd),
				Vector3(mullion_w, inner_h, 0.70 * fd),
				m_bot,
				m_top,
				1.0,
				frame_basis
			)

	# Recessed Shallower Horizontal Transoms (0.62 * fd -> zero T-junction Z-fighting)
	if r_count > 1 and inner_w > _MIN_DIM and inner_h > _MIN_DIM:
		var th_max: float = (inner_h / float(r_count)) * 0.45
		var transom_h: float = clampf(bw * 0.75, minf(0.012, th_max), th_max)
		var t_bot: Color = _mod_vcolor(vc, 0.78, 0.08)
		var t_top: Color = _mod_vcolor(vc, 0.90, 0.02)
		for ri: int in range(1, r_count):
			var v_off: float = -0.5 * inner_h + inner_h * float(ri) / float(r_count)
			add_box(
				st,
				center + up * v_off + fwd * (-0.10 * fd),
				Vector3(inner_w, transom_h, 0.62 * fd),
				t_bot,
				t_top,
				1.0,
				frame_basis
			)


static func add_gabled_pediment(
	st: SurfaceTool,
	base_center: Vector3,
	width: float,
	rise: float,
	depth: float,
	facing_axis: Vector3 = Vector3.FORWARD,
	vcolor: Color = Color(0.88, 0.18, 0.0, 0.2)
) -> void:
	if st == null or not base_center.is_finite():
		return
	if not is_finite(width) or not is_finite(rise) or not is_finite(depth):
		return
	if width <= _MIN_DIM or rise <= _MIN_DIM or depth <= _MIN_DIM:
		return

	var frame: Dictionary = _make_local_frame(facing_axis)
	var right: Vector3 = frame["right"]
	var up: Vector3 = frame["up"]
	var fwd: Vector3 = frame["forward"]

	var vc: Color = _sanitize_color(vcolor)
	var half_w: float = width * 0.5
	var half_d: float = depth * 0.5

	var geison_max: float = minf(rise * 0.30, 0.55)
	var geison_h: float = clampf(minf(rise * 0.16, width * 0.045), minf(0.08, geison_max), geison_max)
	var rake_max: float = minf(rise * 0.28, 0.50)
	var rake_h: float = clampf(minf(rise * 0.15, width * 0.042), minf(0.07, rake_max), rake_max)
	var eave_overhang: float = clampf(width * 0.035, minf(0.08, width * 0.10), 0.45)
	var recess_max: float = minf(depth * 0.42, 0.45)
	var front_recess: float = clampf(depth * 0.24, minf(0.08, recess_max), recess_max)
	var proud_max: float = minf(0.10, depth * 0.25)
	var rake_front_proud: float = clampf(front_recess * 0.25, minf(0.02, proud_max), proud_max)

	# Partition 2D (u, v) profile into 3 strictly disjoint edge-to-edge regions:
	# (1) geison v in [0, geison_h], (2) tympanum cavity, (3) raking cornice beams.
	var u_eave: float = half_w + eave_overhang
	var v_in_eave: float = geison_h
	var v_in_apex: float = maxf(geison_h + 0.01 * rise, rise - rake_h)
	var v_out_eave: float = minf(geison_h + rake_h, rise)

	# 1. Two-step horizontal geison base shelf (v in [0, geison_h]).
	var bed_h: float = 0.40 * geison_h
	var bed_d: float = maxf(depth - 0.04 * front_recess, depth * 0.5)
	var bed_half_w: float = half_w + 0.5 * eave_overhang
	var w_back: float = -half_d
	_emit_frame_box(
		st,
		base_center,
		right,
		up,
		fwd,
		-bed_half_w,
		bed_half_w,
		0.0,
		bed_h,
		w_back,
		w_back + bed_d,
		_mod_vcolor(vc, 0.62, 0.18),
		_mod_vcolor(vc, 0.88, 0.06)
	)
	_emit_frame_box(
		st,
		base_center,
		right,
		up,
		fwd,
		-u_eave,
		u_eave,
		bed_h,
		v_in_eave,
		w_back,
		half_d,
		_mod_vcolor(vc, 0.82, 0.08),
		_mod_vcolor(vc, 1.05, 0.00)
	)

	# 2. Recessed 5-face closed triangular tympanum prism (strictly fills cavity above geison & under raking soffits).
	var w_front: float = half_d - front_recess
	var tymp_depth: float = w_front - w_back
	var t_l := Vector2(-u_eave, v_in_eave)
	var t_r := Vector2(u_eave, v_in_eave)
	var t_a := Vector2(0.0, v_in_apex)

	var c_tymp: Color = _mod_vcolor(vc, 0.76, 0.10)
	var c_tymp_back: Color = _mod_vcolor(vc, 0.70, 0.14)
	var tl_f: Vector3 = base_center + right * t_l.x + up * t_l.y + fwd * w_front
	var tr_f: Vector3 = base_center + right * t_r.x + up * t_r.y + fwd * w_front
	var ta_f: Vector3 = base_center + right * t_a.x + up * t_a.y + fwd * w_front
	var tl_b: Vector3 = base_center + right * t_l.x + up * t_l.y + fwd * w_back
	var tr_b: Vector3 = base_center + right * t_r.x + up * t_r.y + fwd * w_back
	var ta_b: Vector3 = base_center + right * t_a.x + up * t_a.y + fwd * w_back

	# Front triangle (+fwd)
	_emit_tri_oriented(st, tl_f, t_l, c_tymp, tr_f, t_r, c_tymp, ta_f, t_a, c_tymp, fwd)
	# Back triangle (-fwd)
	_emit_tri_oriented(st, tl_b, t_l, c_tymp_back, ta_b, t_a, c_tymp_back, tr_b, t_r, c_tymp_back, -fwd)
	# Left slope
	var l_edge2: Vector2 = t_a - t_l
	var l_len: float = l_edge2.length()
	var l_n2: Vector2 = Vector2(-l_edge2.y, l_edge2.x).normalized()
	_emit_quad_oriented(
		st,
		tl_b, Vector2(0.0, 0.0), c_tymp,
		tl_f, Vector2(tymp_depth, 0.0), c_tymp,
		ta_f, Vector2(tymp_depth, l_len), c_tymp,
		ta_b, Vector2(0.0, l_len), c_tymp,
		right * l_n2.x + up * l_n2.y
	)
	# Right slope
	var r_edge2: Vector2 = t_r - t_a
	var r_len: float = r_edge2.length()
	var r_n2: Vector2 = Vector2(-r_edge2.y, r_edge2.x).normalized()
	_emit_quad_oriented(
		st,
		ta_b, Vector2(0.0, 0.0), c_tymp,
		ta_f, Vector2(tymp_depth, 0.0), c_tymp,
		tr_f, Vector2(tymp_depth, r_len), c_tymp,
		tr_b, Vector2(0.0, r_len), c_tymp,
		right * r_n2.x + up * r_n2.y
	)
	# Bottom (-up)
	var tymp_w: float = t_r.x - t_l.x
	_emit_quad_oriented(
		st,
		tl_b, Vector2(0.0, 0.0), c_tymp_back,
		tr_b, Vector2(tymp_w, 0.0), c_tymp_back,
		tr_f, Vector2(tymp_w, tymp_depth), c_tymp_back,
		tl_f, Vector2(0.0, tymp_depth), c_tymp_back,
		-up
	)

	# 3. Left & right mitered raking cornice roof beams resting flush on upper geison (v >= geison_h).
	var rake_w_front: float = half_d + rake_front_proud

	var c_rake_front: Color = _mod_vcolor(vc, 0.96, 0.02)
	var c_rake_soffit: Color = _mod_vcolor(vc, 0.62, 0.20)
	var c_rake_roof: Color = MathGeo.pack_vertex_color(1.0, clampf(vc.g * 0.70, 0.0, 1.0), vc.b, vc.a)
	var c_rake_end: Color = _mod_vcolor(vc, 0.84, 0.06)

	# Left raking beam
	_emit_quad_prism_6face(
		st,
		base_center,
		right,
		up,
		fwd,
		Vector2(-u_eave, v_in_eave),
		Vector2(0.0, v_in_apex),
		Vector2(0.0, rise),
		Vector2(-u_eave, v_out_eave),
		w_back,
		rake_w_front,
		c_rake_front,
		c_rake_soffit,
		c_rake_roof,
		c_rake_end
	)
	# Right raking beam
	_emit_quad_prism_6face(
		st,
		base_center,
		right,
		up,
		fwd,
		Vector2(0.0, v_in_apex),
		Vector2(u_eave, v_in_eave),
		Vector2(u_eave, v_out_eave),
		Vector2(0.0, rise),
		w_back,
		rake_w_front,
		c_rake_front,
		c_rake_soffit,
		c_rake_roof,
		c_rake_end
	)


static func add_vaulted_tunnel_segment(
	st: SurfaceTool,
	p_start: Vector3,
	p_end: Vector3,
	width: float = 3.6,
	wall_height: float = 2.0,
	arch_rise: float = 1.4,
	arch_segments: int = 10,
	vcolor_floor: Color = Color(0.55, 0.45, 0.0, 0.0),
	vcolor_vault: Color = Color(0.78, 0.35, 0.0, 0.1)
) -> void:
	if st == null or not p_start.is_finite() or not p_end.is_finite():
		return
	if not is_finite(width) or not is_finite(wall_height) or not is_finite(arch_rise):
		return
	if width <= _MIN_DIM or wall_height < 0.0 or arch_rise < 0.0 or (wall_height + arch_rise) <= _MIN_DIM:
		return

	var delta: Vector3 = p_end - p_start
	var seg_len: float = delta.length()
	if not is_finite(seg_len) or seg_len < 1e-3:
		return

	var fwd: Vector3 = delta / seg_len
	var frame: Dictionary = _make_local_frame(fwd)
	var right: Vector3 = frame["right"]
	var up: Vector3 = frame["up"]

	var half_w: float = width * 0.5
	var n_arch: int = clampi(arch_segments, 3, 32)
	var z_slices: int = clampi(int(ceilf(seg_len / 12.0)), 1, 16)

	var cf: Color = _sanitize_color(vcolor_floor)
	var cv: Color = _sanitize_color(vcolor_vault)
	var cf_center: Color = MathGeo.pack_vertex_color(
		minf(cf.r * 1.18, 1.0),
		cf.g * 0.80,
		cf.b,
		cf.a
	)
	var c_spring: Color = cf.lerp(cv, 0.72)

	# Precompute elliptical barrel vault cross-section & meter arc-length UVs.
	var vault_x := PackedFloat32Array()
	var vault_y := PackedFloat32Array()
	var vault_u := PackedFloat32Array()
	var vault_col := PackedColorArray()
	if arch_rise > _MIN_DIM:
		vault_x.resize(n_arch + 1)
		vault_y.resize(n_arch + 1)
		vault_u.resize(n_arch + 1)
		vault_col.resize(n_arch + 1)
		var accum_u: float = 0.0
		for i: int in range(n_arch + 1):
			var th: float = PI * float(i) / float(n_arch)
			var vx: float = half_w * cos(th)
			var vy: float = wall_height + arch_rise * sin(th)
			if i == 0:
				vx = half_w
				vy = wall_height
			elif i == n_arch:
				vx = -half_w
				vy = wall_height
			vault_x[i] = vx
			vault_y[i] = vy
			if i > 0:
				accum_u += Vector2(vx - vault_x[i - 1], vy - vault_y[i - 1]).length()
			vault_u[i] = accum_u
			vault_col[i] = c_spring.lerp(cv, sin(th))

	for s: int in range(z_slices):
		var z0: float = seg_len * float(s) / float(z_slices)
		var z1: float = seg_len * float(s + 1) / float(z_slices)
		var p_z0: Vector3 = p_start + fwd * z0
		var p_z1: Vector3 = p_start + fwd * z1

		# 1. Strictly flat y=0 floor split into 2 coplanar damp-gutter strips (INWARD normal = +up).
		var fl_s: Vector3 = p_z0 - right * half_w
		var fc_s: Vector3 = p_z0
		var fr_s: Vector3 = p_z0 + right * half_w
		var fl_e: Vector3 = p_z1 - right * half_w
		var fc_e: Vector3 = p_z1
		var fr_e: Vector3 = p_z1 + right * half_w

		_emit_quad_oriented(
			st,
			fl_s, Vector2(0.0, z0), cf,
			fl_e, Vector2(0.0, z1), cf,
			fc_e, Vector2(half_w, z1), cf_center,
			fc_s, Vector2(half_w, z0), cf_center,
			up
		)
		_emit_quad_oriented(
			st,
			fc_s, Vector2(half_w, z0), cf_center,
			fc_e, Vector2(half_w, z1), cf_center,
			fr_e, Vector2(width, z1), cf,
			fr_s, Vector2(width, z0), cf,
			up
		)

		# 2. Left & right side walls (INWARD normals = +right / -right).
		if wall_height > _MIN_DIM:
			var up_wall: Vector3 = up * wall_height
			var lw_sb: Vector3 = fl_s
			var lw_st: Vector3 = fl_s + up_wall
			var lw_et: Vector3 = fl_e + up_wall
			var lw_eb: Vector3 = fl_e
			_emit_quad_oriented(
				st,
				lw_sb, Vector2(0.0, z0), cf,
				lw_st, Vector2(wall_height, z0), c_spring,
				lw_et, Vector2(wall_height, z1), c_spring,
				lw_eb, Vector2(0.0, z1), cf,
				right
			)

			var rw_sb: Vector3 = fr_s
			var rw_eb: Vector3 = fr_e
			var rw_et: Vector3 = fr_e + up_wall
			var rw_st: Vector3 = fr_s + up_wall
			_emit_quad_oriented(
				st,
				rw_sb, Vector2(0.0, z0), cf,
				rw_eb, Vector2(0.0, z1), cf,
				rw_et, Vector2(wall_height, z1), c_spring,
				rw_st, Vector2(wall_height, z0), c_spring,
				-right
			)

		# 3. Elliptical barrel vault ceiling (or flat ceiling fallback if arch_rise <= 1e-4).
		if arch_rise <= _MIN_DIM:
			var up_c: Vector3 = up * wall_height
			_emit_quad_oriented(
				st,
				fl_s + up_c, Vector2(0.0, z0), cv,
				fr_s + up_c, Vector2(width, z0), cv,
				fr_e + up_c, Vector2(width, z1), cv,
				fl_e + up_c, Vector2(0.0, z1), cv,
				-up
			)
		else:
			for i: int in range(n_arch):
				var x0: float = vault_x[i]
				var y0_v: float = vault_y[i]
				var x1: float = vault_x[i + 1]
				var y1_v: float = vault_y[i + 1]
				var u0_v: float = vault_u[i]
				var u1_v: float = vault_u[i + 1]
				var col0_v: Color = vault_col[i]
				var col1_v: Color = vault_col[i + 1]

				var s0: Vector3 = p_z0 + right * x0 + up * y0_v
				var s1: Vector3 = p_z0 + right * x1 + up * y1_v
				var e0: Vector3 = p_z1 + right * x0 + up * y0_v
				var e1: Vector3 = p_z1 + right * x1 + up * y1_v

				var th_mid: float = PI * (float(i) + 0.5) / float(n_arch)
				var n_in: Vector3 = (-right * (arch_rise * cos(th_mid)) - up * (half_w * sin(th_mid))).normalized()
				_emit_quad_oriented(
					st,
					s0, Vector2(u0_v, z0), col0_v,
					e0, Vector2(u0_v, z1), col0_v,
					e1, Vector2(u1_v, z1), col1_v,
					s1, Vector2(u1_v, z0), col1_v,
					n_in
				)


# ==============================================================================
# 4. Scene Node, Jolt WORLD_STATIC (0x01) Collider & Socket Helpers
# ==============================================================================

static func create_mesh_instance(
	node_name: String,
	mesh: ArrayMesh,
	local_pos: Vector3 = Vector3.ZERO,
	parent: Node3D = null
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name if not node_name.is_empty() else "MeshInstance"
	mi.mesh = mesh
	mi.position = local_pos if local_pos.is_finite() else Vector3.ZERO
	if parent != null:
		parent.add_child(mi)
	return mi


static func create_static_box_collider(
	node_name: String,
	center: Vector3,
	size: Vector3,
	parent: Node3D = null,
	basis: Basis = Basis.IDENTITY
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name if not node_name.is_empty() else "StaticBoxCollider"
	PhysicsLayers.configure_static(body)

	var sx: float = 1.0
	var sy: float = 1.0
	var sz: float = 1.0
	var rot: Basis = Basis.IDENTITY
	if _is_valid_basis(basis):
		sx = basis.x.length()
		sy = basis.y.length()
		sz = basis.z.length()
		var bx: Vector3 = basis.x / sx
		var by: Vector3 = basis.y / sy
		var bz: Vector3 = basis.z / sz
		if basis.determinant() < 0.0:
			bx = -bx
		rot = Basis(bx, by, bz).orthonormalized()
		if rot.determinant() < 0.0:
			rot = Basis(-rot.x, rot.y, rot.z).orthonormalized()

	var safe_center: Vector3 = center if center.is_finite() else Vector3.ZERO
	body.transform = Transform3D(rot, safe_center)

	var safe_x: float = maxf(absf(size.x) * sx, 0.01) if is_finite(size.x) else 0.1
	var safe_y: float = maxf(absf(size.y) * sy, 0.01) if is_finite(size.y) else 0.1
	var safe_z: float = maxf(absf(size.z) * sz, 0.01) if is_finite(size.z) else 0.1

	var shape := BoxShape3D.new()
	shape.size = Vector3(safe_x, safe_y, safe_z)
	var col := CollisionShape3D.new()
	col.name = "CollisionShape"
	col.shape = shape
	body.add_child(col)

	if parent != null:
		parent.add_child(body)
	return body


static func create_static_trimesh_collider(
	node_name: String,
	mesh: ArrayMesh,
	local_pos: Vector3 = Vector3.ZERO,
	parent: Node3D = null
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name if not node_name.is_empty() else "StaticTrimeshCollider"
	PhysicsLayers.configure_static(body)
	body.position = local_pos if local_pos.is_finite() else Vector3.ZERO

	if mesh != null and mesh.get_surface_count() > 0:
		var shape: ConcavePolygonShape3D = mesh.create_trimesh_shape()
		if shape != null and not shape.get_faces().is_empty():
			var col := CollisionShape3D.new()
			col.name = "CollisionShape"
			col.shape = shape
			body.add_child(col)

	if parent != null:
		parent.add_child(body)
	return body


static func create_static_cylinder_collider(
	node_name: String,
	center: Vector3,
	radius: float,
	height: float,
	parent: Node3D = null
) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name if not node_name.is_empty() else "StaticCylinderCollider"
	PhysicsLayers.configure_static(body)
	body.position = center if center.is_finite() else Vector3.ZERO

	var shape := CylinderShape3D.new()
	shape.radius = maxf(absf(radius), 0.01) if is_finite(radius) else 0.1
	shape.height = maxf(absf(height), 0.01) if is_finite(height) else 0.1

	var col := CollisionShape3D.new()
	col.name = "CollisionShape"
	col.shape = shape
	body.add_child(col)

	if parent != null:
		parent.add_child(body)
	return body


static func add_socket(
	parent: Node3D,
	socket_name: String,
	local_pos: Vector3,
	local_rot_deg: Vector3 = Vector3.ZERO
) -> Marker3D:
	var marker := Marker3D.new()
	marker.name = socket_name if not socket_name.is_empty() else "Socket"
	marker.position = local_pos if local_pos.is_finite() else Vector3.ZERO
	marker.rotation_degrees = local_rot_deg if local_rot_deg.is_finite() else Vector3.ZERO
	if parent != null:
		parent.add_child(marker)
	return marker


# ==============================================================================
# 5. Internal Shared Math, Winding & Geometry Helpers
# ==============================================================================

static func _clamp_unit(val: float, nan_fallback: float) -> float:
	if is_nan(val):
		return nan_fallback
	if is_inf(val):
		return 1.0 if val > 0.0 else 0.0
	return clampf(val, 0.0, 1.0)


static func _sanitize_color(c: Color) -> Color:
	return encode_vcolor(c.r, c.g, c.b, c.a)


static func _mod_vcolor(base: Color, ao_mult: float, weather_add: float, ao_min: float = 0.0) -> Color:
	return MathGeo.pack_vertex_color(
		clampf(base.r * ao_mult, ao_min, 1.0),
		clampf(base.g + weather_add, 0.0, 1.0),
		base.b,
		base.a
	)


static func _is_valid_basis(b: Basis) -> bool:
	return b.is_finite() and absf(b.determinant()) > MathGeo.AREA_EPSILON


static func _pos_key(p: Vector3) -> Vector3i:
	return Vector3i(
		roundi(clampf(p.x * _WELD_SCALE, -_WELD_CLAMP, _WELD_CLAMP)),
		roundi(clampf(p.y * _WELD_SCALE, -_WELD_CLAMP, _WELD_CLAMP)),
		roundi(clampf(p.z * _WELD_SCALE, -_WELD_CLAMP, _WELD_CLAMP))
	)


static func _get_or_add_weld_vert(
	weld_map: Dictionary,
	welded_verts: PackedVector3Array,
	key: Vector3i,
	pos: Vector3
) -> int:
	var existing: Variant = weld_map.get(key, null)
	if existing != null:
		return int(existing)
	var idx: int = welded_verts.size()
	weld_map[key] = idx
	welded_verts.append(pos)
	return idx


static func _verts_match(
	p0: Vector3,
	n0: Vector3,
	uv0: Vector2,
	c0: Color,
	p1: Vector3,
	n1: Vector3,
	uv1: Vector2,
	c1: Color
) -> bool:
	return p0.distance_squared_to(p1) <= MathGeo.AREA_EPSILON \
		and n0.distance_squared_to(n1) <= 1e-6 \
		and uv0.distance_squared_to(uv1) <= 1e-6 \
		and absf(c0.r - c1.r) <= 0.002 \
		and absf(c0.g - c1.g) <= 0.002 \
		and absf(c0.b - c1.b) <= 0.002 \
		and absf(c0.a - c1.a) <= 0.002


static func _find_dedup_vert(
	pos_buckets: Dictionary,
	pk: Vector3i,
	out_verts: PackedVector3Array,
	out_norms: PackedVector3Array,
	out_uvs: PackedVector2Array,
	out_cols: PackedColorArray,
	p: Vector3,
	n: Vector3,
	uv: Vector2,
	col: Color
) -> int:
	var bucket_var: Variant = pos_buckets.get(pk, null)
	if bucket_var == null:
		return -1
	var bucket: Array = bucket_var
	for b_i: int in range(bucket.size()):
		var cand: int = bucket[b_i]
		if out_verts[cand].distance_squared_to(p) <= MathGeo.AREA_EPSILON \
			and out_norms[cand].distance_squared_to(n) <= 1e-6 \
			and out_uvs[cand].distance_squared_to(uv) <= 1e-6 \
			and absf(out_cols[cand].r - col.r) <= 0.002 \
			and absf(out_cols[cand].g - col.g) <= 0.002 \
			and absf(out_cols[cand].b - col.b) <= 0.002 \
			and absf(out_cols[cand].a - col.a) <= 0.002:
			return cand
	return -1


static func _box_project_uv(v: Vector3, n: Vector3) -> Vector2:
	var ax: float = absf(n.x)
	var ay: float = absf(n.y)
	var az: float = absf(n.z)
	if ay >= ax and ay >= az:
		return Vector2(v.x, v.z)
	if ax >= az:
		return Vector2(v.z, v.y)
	return Vector2(v.x, v.y)


static func _sanitize_uv(uv: Vector2, v: Vector3, n: Vector3) -> Vector2:
	if uv.is_finite():
		return uv
	return _box_project_uv(v, n)


static func _make_local_frame(axis: Vector3) -> Dictionary:
	var safe_axis: Vector3 = Vector3.FORWARD
	if axis.is_finite() and axis.length_squared() > MathGeo.AREA_EPSILON:
		safe_axis = axis.normalized()
	return MathGeo.compute_frame_vectors(safe_axis, Vector3.UP)


static func _emit_tri(
	st: SurfaceTool,
	p0: Vector3, uv0: Vector2, c0: Color,
	p1: Vector3, uv1: Vector2, c1: Color,
	p2: Vector3, uv2: Vector2, c2: Color,
	flip_winding: bool = false
) -> void:
	if not flip_winding:
		st.set_uv(uv0)
		st.set_color(c0)
		st.add_vertex(p0)
		st.set_uv(uv1)
		st.set_color(c1)
		st.add_vertex(p1)
		st.set_uv(uv2)
		st.set_color(c2)
		st.add_vertex(p2)
	else:
		st.set_uv(uv0)
		st.set_color(c0)
		st.add_vertex(p0)
		st.set_uv(uv2)
		st.set_color(c2)
		st.add_vertex(p2)
		st.set_uv(uv1)
		st.set_color(c1)
		st.add_vertex(p1)


static func _emit_tri_oriented(
	st: SurfaceTool,
	p0: Vector3, uv0: Vector2, c0: Color,
	p1: Vector3, uv1: Vector2, c1: Color,
	p2: Vector3, uv2: Vector2, c2: Color,
	desired_normal: Vector3
) -> void:
	var geo_n: Vector3 = (p2 - p0).cross(p1 - p0)
	if geo_n.length_squared() <= MathGeo.AREA_EPSILON:
		return
	var flip: bool = geo_n.dot(desired_normal) < 0.0
	_emit_tri(st, p0, uv0, c0, p1, uv1, c1, p2, uv2, c2, flip)


static func _emit_quad(
	st: SurfaceTool,
	p00: Vector3, uv00: Vector2, c00: Color,
	p10: Vector3, uv10: Vector2, c10: Color,
	p11: Vector3, uv11: Vector2, c11: Color,
	p01: Vector3, uv01: Vector2, c01: Color,
	flip_winding: bool = false
) -> void:
	_emit_tri(st, p00, uv00, c00, p01, uv01, c01, p11, uv11, c11, flip_winding)
	_emit_tri(st, p00, uv00, c00, p11, uv11, c11, p10, uv10, c10, flip_winding)


static func _emit_quad_oriented(
	st: SurfaceTool,
	a: Vector3, uv_a: Vector2, c_a: Color,
	b: Vector3, uv_b: Vector2, c_b: Color,
	c: Vector3, uv_c: Vector2, c_c: Color,
	d: Vector3, uv_d: Vector2, c_d: Color,
	desired_normal: Vector3
) -> void:
	var g1: Vector3 = (c - a).cross(b - a)
	var g2: Vector3 = (d - a).cross(c - a)
	var l1: float = g1.length_squared()
	var l2: float = g2.length_squared()
	var ref_g: Vector3 = g1 if l1 >= l2 else g2
	if ref_g.length_squared() <= MathGeo.AREA_EPSILON:
		return
	var flip: bool = ref_g.dot(desired_normal) < 0.0
	if l1 > MathGeo.AREA_EPSILON:
		_emit_tri(st, a, uv_a, c_a, b, uv_b, c_b, c, uv_c, c_c, flip)
	if l2 > MathGeo.AREA_EPSILON:
		_emit_tri(st, a, uv_a, c_a, c, uv_c, c_c, d, uv_d, c_d, flip)


static func _emit_tapered_side(
	st: SurfaceTool,
	p_bl: Vector3,
	p_br: Vector3,
	p_tr: Vector3,
	p_tl: Vector3,
	bw: float,
	tw: float,
	slant: float,
	cb: Color,
	ct: Color,
	flip: bool
) -> void:
	var eps: float = MathGeo.EPSILON
	var geo_bw: float = (p_br - p_bl).length()
	var geo_tw: float = (p_tr - p_tl).length()
	if geo_bw > eps and geo_tw > eps:
		var u_max: float = maxf(bw, tw)
		var b_pad: float = 0.5 * (u_max - bw)
		var t_pad: float = 0.5 * (u_max - tw)
		_emit_quad(
			st,
			p_bl, Vector2(b_pad, 0.0), cb,
			p_br, Vector2(b_pad + bw, 0.0), cb,
			p_tr, Vector2(t_pad + tw, slant), ct,
			p_tl, Vector2(t_pad, slant), ct,
			flip
		)
	elif geo_bw > eps:
		var apex: Vector3 = 0.5 * (p_tl + p_tr)
		_emit_tri(st, p_bl, Vector2(0.0, 0.0), cb, apex, Vector2(0.5 * bw, slant), ct, p_br, Vector2(bw, 0.0), cb, flip)
	elif geo_tw > eps:
		var apex: Vector3 = 0.5 * (p_bl + p_br)
		_emit_tri(st, apex, Vector2(0.5 * tw, 0.0), cb, p_tl, Vector2(0.0, slant), ct, p_tr, Vector2(tw, slant), ct, flip)


static func _add_lathe_stack(
	st: SurfaceTool,
	cx: float,
	cz: float,
	ring_ys: PackedFloat32Array,
	ring_rs: PackedFloat32Array,
	ring_cols: PackedColorArray,
	segs: int,
	cap_bottom: bool,
	cap_top: bool,
	y_uv_origin: float
) -> void:
	var n_rings: int = ring_ys.size()
	if n_rings < 2:
		return

	var cos_a := PackedFloat32Array()
	var sin_a := PackedFloat32Array()
	cos_a.resize(segs + 1)
	sin_a.resize(segs + 1)
	for i: int in range(segs):
		var a: float = TAU * float(i) / float(segs)
		cos_a[i] = cos(a)
		sin_a[i] = sin(a)
	cos_a[segs] = 1.0
	sin_a[segs] = 0.0

	for r: int in range(n_rings - 1):
		var y0: float = ring_ys[r]
		var y1: float = ring_ys[r + 1]
		var rad0: float = ring_rs[r]
		var rad1: float = ring_rs[r + 1]
		var col0: Color = ring_cols[r]
		var col1: Color = ring_cols[r + 1]
		var circ: float = TAU * maxf(0.5 * (rad0 + rad1), 0.1)
		var v0_uv: float = y0 - y_uv_origin
		var v1_uv: float = y1 - y_uv_origin

		for i: int in range(segs):
			var c0: float = cos_a[i]
			var s0: float = sin_a[i]
			var c1: float = cos_a[i + 1]
			var s1: float = sin_a[i + 1]
			var u0: float = circ * float(i) / float(segs)
			var u1: float = circ * float(i + 1) / float(segs)

			var b0 := Vector3(cx + rad0 * c0, y0, cz + rad0 * s0)
			var b1 := Vector3(cx + rad0 * c1, y0, cz + rad0 * s1)
			var t0 := Vector3(cx + rad1 * c0, y1, cz + rad1 * s0)
			var t1 := Vector3(cx + rad1 * c1, y1, cz + rad1 * s1)

			_emit_tri(st, b0, Vector2(u0, v0_uv), col0, b1, Vector2(u1, v0_uv), col0, t1, Vector2(u1, v1_uv), col1, false)
			_emit_tri(st, b0, Vector2(u0, v0_uv), col0, t1, Vector2(u1, v1_uv), col1, t0, Vector2(u0, v1_uv), col1, false)

	if cap_bottom and ring_rs[0] > MathGeo.EPSILON:
		var yb: float = ring_ys[0]
		var rb: float = ring_rs[0]
		var cb: Color = ring_cols[0]
		var bc := Vector3(cx, yb, cz)
		for i: int in range(segs):
			var p0 := Vector3(cx + rb * cos_a[i], yb, cz + rb * sin_a[i])
			var p1 := Vector3(cx + rb * cos_a[i + 1], yb, cz + rb * sin_a[i + 1])
			_emit_tri(
				st,
				bc, Vector2.ZERO, cb,
				p1, Vector2(rb * cos_a[i + 1], rb * sin_a[i + 1]), cb,
				p0, Vector2(rb * cos_a[i], rb * sin_a[i]), cb,
				false
			)

	if cap_top and ring_rs[n_rings - 1] > MathGeo.EPSILON:
		var yt: float = ring_ys[n_rings - 1]
		var rt: float = ring_rs[n_rings - 1]
		var ct: Color = ring_cols[n_rings - 1]
		var tc := Vector3(cx, yt, cz)
		for i: int in range(segs):
			var p0 := Vector3(cx + rt * cos_a[i], yt, cz + rt * sin_a[i])
			var p1 := Vector3(cx + rt * cos_a[i + 1], yt, cz + rt * sin_a[i + 1])
			_emit_tri(
				st,
				tc, Vector2.ZERO, ct,
				p0, Vector2(rt * cos_a[i], rt * sin_a[i]), ct,
				p1, Vector2(rt * cos_a[i + 1], rt * sin_a[i + 1]), ct,
				false
			)


static func _emit_quad_prism_6face(
	st: SurfaceTool,
	origin: Vector3,
	right: Vector3,
	up: Vector3,
	fwd: Vector3,
	in0: Vector2,
	in1: Vector2,
	out1: Vector2,
	out0: Vector2,
	w_back: float,
	w_front: float,
	c_front: Color,
	c_intrados: Color,
	c_extrados: Color,
	c_bed: Color
) -> void:
	var depth_len: float = absf(w_front - w_back)
	if depth_len <= MathGeo.EPSILON:
		return

	var i0_f: Vector3 = origin + right * in0.x + up * in0.y + fwd * w_front
	var i1_f: Vector3 = origin + right * in1.x + up * in1.y + fwd * w_front
	var o1_f: Vector3 = origin + right * out1.x + up * out1.y + fwd * w_front
	var o0_f: Vector3 = origin + right * out0.x + up * out0.y + fwd * w_front

	var i0_b: Vector3 = origin + right * in0.x + up * in0.y + fwd * w_back
	var i1_b: Vector3 = origin + right * in1.x + up * in1.y + fwd * w_back
	var o1_b: Vector3 = origin + right * out1.x + up * out1.y + fwd * w_back
	var o0_b: Vector3 = origin + right * out0.x + up * out0.y + fwd * w_back

	# 1. Front face (+fwd)
	_emit_quad_oriented(st, i0_f, in0, c_front, i1_f, in1, c_front, o1_f, out1, c_front, o0_f, out0, c_front, fwd)
	# 2. Back face (-fwd)
	_emit_quad_oriented(st, i0_b, in0, c_front, o0_b, out0, c_front, o1_b, out1, c_front, i1_b, in1, c_front, -fwd)

	# 3. Intrados / underside soffit (in0 -> in1, normal points toward interior opening)
	var t_in: Vector2 = in1 - in0
	var in_len: float = t_in.length()
	if in_len > MathGeo.EPSILON:
		var n_in2: Vector2 = Vector2(t_in.y, -t_in.x) / in_len
		_emit_quad_oriented(
			st,
			i0_b, Vector2(0.0, 0.0), c_intrados,
			i1_b, Vector2(in_len, 0.0), c_intrados,
			i1_f, Vector2(in_len, depth_len), c_intrados,
			i0_f, Vector2(0.0, depth_len), c_intrados,
			right * n_in2.x + up * n_in2.y
		)

	# 4. Extrados / top slope (out0 -> out1, normal points outward)
	var t_out: Vector2 = out1 - out0
	var out_len: float = t_out.length()
	if out_len > MathGeo.EPSILON:
		var n_out2: Vector2 = Vector2(-t_out.y, t_out.x) / out_len
		_emit_quad_oriented(
			st,
			o0_b, Vector2(0.0, 0.0), c_extrados,
			o0_f, Vector2(depth_len, 0.0), c_extrados,
			o1_f, Vector2(depth_len, out_len), c_extrados,
			o1_b, Vector2(0.0, out_len), c_extrados,
			right * n_out2.x + up * n_out2.y
		)

	# 5. Left bed / eave face (in0 -> out0)
	var b_l: Vector2 = out0 - in0
	var bl_len: float = b_l.length()
	if bl_len > MathGeo.EPSILON:
		var n_bl2: Vector2 = Vector2(-b_l.y, b_l.x) / bl_len
		_emit_quad_oriented(
			st,
			i0_b, Vector2(0.0, 0.0), c_bed,
			i0_f, Vector2(depth_len, 0.0), c_bed,
			o0_f, Vector2(depth_len, bl_len), c_bed,
			o0_b, Vector2(0.0, bl_len), c_bed,
			right * n_bl2.x + up * n_bl2.y
		)

	# 6. Right bed / eave face (in1 -> out1)
	var b_r: Vector2 = out1 - in1
	var br_len: float = b_r.length()
	if br_len > MathGeo.EPSILON:
		var n_br2: Vector2 = Vector2(b_r.y, -b_r.x) / br_len
		_emit_quad_oriented(
			st,
			i1_b, Vector2(0.0, 0.0), c_bed,
			o1_b, Vector2(0.0, br_len), c_bed,
			o1_f, Vector2(depth_len, br_len), c_bed,
			i1_f, Vector2(depth_len, 0.0), c_bed,
			right * n_br2.x + up * n_br2.y
		)


static func _add_cornice_tier_box(
	st: SurfaceTool,
	cx: float,
	cz: float,
	y_bot: float,
	y_top: float,
	w: float,
	d: float,
	c_soffit: Color,
	c_side_bot: Color,
	c_side_top: Color,
	c_crown: Color
) -> void:
	var hx: float = w * 0.5
	var hz: float = d * 0.5
	var h: float = y_top - y_bot

	var b_nn := Vector3(cx - hx, y_bot, cz - hz)
	var b_pn := Vector3(cx + hx, y_bot, cz - hz)
	var b_pp := Vector3(cx + hx, y_bot, cz + hz)
	var b_np := Vector3(cx - hx, y_bot, cz + hz)

	var t_nn := Vector3(cx - hx, y_top, cz - hz)
	var t_pn := Vector3(cx + hx, y_top, cz - hz)
	var t_pp := Vector3(cx + hx, y_top, cz + hz)
	var t_np := Vector3(cx - hx, y_top, cz + hz)

	# +Z fascia
	_emit_quad(st, b_np, Vector2(0.0, 0.0), c_side_bot, b_pp, Vector2(w, 0.0), c_side_bot, t_pp, Vector2(w, h), c_side_top, t_np, Vector2(0.0, h), c_side_top, false)
	# -Z fascia
	_emit_quad(st, b_pn, Vector2(0.0, 0.0), c_side_bot, b_nn, Vector2(w, 0.0), c_side_bot, t_nn, Vector2(w, h), c_side_top, t_pn, Vector2(0.0, h), c_side_top, false)
	# +X fascia
	_emit_quad(st, b_pp, Vector2(0.0, 0.0), c_side_bot, b_pn, Vector2(d, 0.0), c_side_bot, t_pn, Vector2(d, h), c_side_top, t_pp, Vector2(0.0, h), c_side_top, false)
	# -X fascia
	_emit_quad(st, b_nn, Vector2(0.0, 0.0), c_side_bot, b_np, Vector2(d, 0.0), c_side_bot, t_np, Vector2(d, h), c_side_top, t_nn, Vector2(0.0, h), c_side_top, false)
	# +Y top crown
	_emit_quad(st, t_np, Vector2(0.0, 0.0), c_crown, t_pp, Vector2(w, 0.0), c_crown, t_pn, Vector2(w, d), c_crown, t_nn, Vector2(0.0, d), c_crown, false)
	# -Y dark underside soffit
	_emit_quad(st, b_nn, Vector2(0.0, 0.0), c_soffit, b_pn, Vector2(w, 0.0), c_soffit, b_pp, Vector2(w, d), c_soffit, b_np, Vector2(0.0, d), c_soffit, false)


static func _emit_frame_box(
	st: SurfaceTool,
	origin: Vector3,
	right: Vector3,
	up: Vector3,
	fwd: Vector3,
	u_min: float,
	u_max: float,
	v_min: float,
	v_max: float,
	w_min: float,
	w_max: float,
	cb: Color,
	ct: Color
) -> void:
	var du: float = u_max - u_min
	var dv: float = v_max - v_min
	var dw: float = w_max - w_min
	if du <= MathGeo.EPSILON or dv <= MathGeo.EPSILON or dw <= MathGeo.EPSILON:
		return

	var b_nn: Vector3 = origin + right * u_min + up * v_min + fwd * w_min
	var b_pn: Vector3 = origin + right * u_max + up * v_min + fwd * w_min
	var b_pp: Vector3 = origin + right * u_max + up * v_min + fwd * w_max
	var b_np: Vector3 = origin + right * u_min + up * v_min + fwd * w_max

	var t_nn: Vector3 = origin + right * u_min + up * v_max + fwd * w_min
	var t_pn: Vector3 = origin + right * u_max + up * v_max + fwd * w_min
	var t_pp: Vector3 = origin + right * u_max + up * v_max + fwd * w_max
	var t_np: Vector3 = origin + right * u_min + up * v_max + fwd * w_max

	# +fwd face
	_emit_quad(st, b_pp, Vector2(0.0, 0.0), cb, b_np, Vector2(du, 0.0), cb, t_np, Vector2(du, dv), ct, t_pp, Vector2(0.0, dv), ct, false)
	# -fwd face
	_emit_quad(st, b_nn, Vector2(0.0, 0.0), cb, b_pn, Vector2(du, 0.0), cb, t_pn, Vector2(du, dv), ct, t_nn, Vector2(0.0, dv), ct, false)
	# +right face
	_emit_quad(st, b_pn, Vector2(0.0, 0.0), cb, b_pp, Vector2(dw, 0.0), cb, t_pp, Vector2(dw, dv), ct, t_pn, Vector2(0.0, dv), ct, false)
	# -right face
	_emit_quad(st, b_np, Vector2(0.0, 0.0), cb, b_nn, Vector2(dw, 0.0), cb, t_nn, Vector2(dw, dv), ct, t_np, Vector2(0.0, dv), ct, false)
	# +up top face
	_emit_quad(st, t_nn, Vector2(0.0, 0.0), ct, t_pn, Vector2(du, 0.0), ct, t_pp, Vector2(du, dw), ct, t_np, Vector2(0.0, dw), ct, false)
	# -up bottom face
	_emit_quad(st, b_np, Vector2(0.0, 0.0), cb, b_pp, Vector2(du, 0.0), cb, b_pn, Vector2(du, dw), cb, b_nn, Vector2(0.0, dw), cb, false)
