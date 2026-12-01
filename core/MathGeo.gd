class_name MathGeo
extends RefCounted
## Zero-dependency 3D procedural geometry, Bezier spline, orthonormal frame,
## 2D polygon triangulation/extrusion, and crease-angle bevel normal utilities.
##
## Winding Convention (Godot 4.6 Vulkan Forward+ `cull_back`):
##   Front-facing triangles use CLOCKWISE (CW) winding when viewed from outside.
##   Outward front-face normal of triangle (v0, v1, v2) is normalize((v2 - v0).cross(v1 - v0)).
##
## Vertex Color Channel Convention (docs/03 §1.4):
##   R = Baked AO, G = Weathering/Soot, B = PAL-9000 Corruption, A = Material Sub-ID.

const EPSILON: float = 1e-6
const AREA_EPSILON: float = 1e-10


# ==============================================================================
# 1. Vertex Color & ArrayMesh Commit Helpers
# ==============================================================================

static func pack_vertex_color(
	ao: float = 1.0,
	weather: float = 0.0,
	corruption: float = 0.0,
	mat_sub_id: float = 0.0
) -> Color:
	return Color(
		clampf(ao, 0.0, 1.0),
		clampf(weather, 0.0, 1.0),
		clampf(corruption, 0.0, 1.0),
		clampf(mat_sub_id, 0.0, 1.0)
	)


static func build_array_mesh(
	buffers: Dictionary,
	existing_mesh: ArrayMesh = null,
	material: Material = null
) -> ArrayMesh:
	var mesh: ArrayMesh = existing_mesh if existing_mesh != null else ArrayMesh.new()
	var verts: PackedVector3Array = buffers.get("vertices", PackedVector3Array())
	var indices: PackedInt32Array = buffers.get("indices", PackedInt32Array())
	if verts.is_empty() or indices.size() < 3 or (indices.size() % 3) != 0:
		return mesh

	var normals: PackedVector3Array = buffers.get("normals", PackedVector3Array())
	var uvs: PackedVector2Array = buffers.get("uvs", PackedVector2Array())
	var colors: PackedColorArray = buffers.get("colors", PackedColorArray())

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	if normals.size() == verts.size():
		arrays[Mesh.ARRAY_NORMAL] = normals
	else:
		arrays[Mesh.ARRAY_NORMAL] = compute_smooth_normals(verts, indices, true)
	if uvs.size() == verts.size():
		arrays[Mesh.ARRAY_TEX_UV] = uvs
	if colors.size() == verts.size():
		arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices

	var surface_idx: int = mesh.get_surface_count()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if material != null:
		mesh.surface_set_material(surface_idx, material)
	return mesh


# ==============================================================================
# 2. Quadratic & Cubic Bezier Splines + Uniform Arc-Length Resampling
# ==============================================================================

static func eval_quadratic_bezier(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	t: float
) -> Vector3:
	var u: float = clampf(t, 0.0, 1.0)
	var inv: float = 1.0 - u
	return (inv * inv) * p0 + (2.0 * inv * u) * p1 + (u * u) * p2


static func eval_quadratic_bezier_tangent(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	t: float
) -> Vector3:
	var u: float = clampf(t, 0.0, 1.0)
	var deriv: Vector3 = 2.0 * (1.0 - u) * (p1 - p0) + 2.0 * u * (p2 - p1)
	if deriv.length_squared() > AREA_EPSILON:
		return deriv.normalized()
	var chord: Vector3 = p2 - p0
	if chord.length_squared() > AREA_EPSILON:
		return chord.normalized()
	return Vector3.FORWARD


static func eval_cubic_bezier(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	t: float
) -> Vector3:
	var u: float = clampf(t, 0.0, 1.0)
	var inv: float = 1.0 - u
	var inv2: float = inv * inv
	var u2: float = u * u
	return (inv2 * inv) * p0 + (3.0 * inv2 * u) * p1 + (3.0 * inv * u2) * p2 + (u2 * u) * p3


static func eval_cubic_bezier_derivative(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	t: float
) -> Vector3:
	var u: float = clampf(t, 0.0, 1.0)
	var inv: float = 1.0 - u
	return (
		3.0 * (inv * inv) * (p1 - p0)
		+ 6.0 * inv * u * (p2 - p1)
		+ 3.0 * (u * u) * (p3 - p2)
	)


static func eval_cubic_bezier_tangent(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	t: float
) -> Vector3:
	var u: float = clampf(t, 0.0, 1.0)
	var deriv: Vector3 = eval_cubic_bezier_derivative(p0, p1, p2, p3, u)
	if deriv.length_squared() > AREA_EPSILON:
		return deriv.normalized()
	# Probe slightly inward when endpoint handles coincide with endpoints.
	var probe_t: float = clampf(u + (1e-3 if u < 0.5 else -1e-3), 0.0, 1.0)
	deriv = eval_cubic_bezier_derivative(p0, p1, p2, p3, probe_t)
	if deriv.length_squared() > AREA_EPSILON:
		return deriv.normalized()
	var chord: Vector3 = p3 - p0
	if chord.length_squared() > AREA_EPSILON:
		return chord.normalized()
	return Vector3.FORWARD


static func build_cubic_bezier_lut(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	steps: int = 64
) -> Dictionary:
	var n_steps: int = maxi(steps, 1)
	var ts := PackedFloat32Array()
	var lengths := PackedFloat32Array()
	ts.resize(n_steps + 1)
	lengths.resize(n_steps + 1)

	var prev: Vector3 = eval_cubic_bezier(p0, p1, p2, p3, 0.0)
	var accum: float = 0.0
	ts[0] = 0.0
	lengths[0] = 0.0

	for i: int in range(1, n_steps + 1):
		var u: float = float(i) / float(n_steps)
		var cur: Vector3 = eval_cubic_bezier(p0, p1, p2, p3, u)
		accum += cur.distance_to(prev)
		ts[i] = u
		lengths[i] = accum
		prev = cur

	return {
		"ts": ts,
		"lengths": lengths,
		"total_length": accum,
	}


static func estimate_cubic_bezier_length(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	steps: int = 64
) -> float:
	var lut: Dictionary = build_cubic_bezier_lut(p0, p1, p2, p3, steps)
	return float(lut["total_length"])


static func _lut_length_to_t(lut: Dictionary, target_dist: float) -> float:
	var ts: PackedFloat32Array = lut["ts"]
	var lengths: PackedFloat32Array = lut["lengths"]
	var total_len: float = float(lut["total_length"])
	if lengths.size() <= 1 or total_len <= EPSILON:
		return 0.0
	if target_dist <= 0.0:
		return 0.0
	if target_dist >= total_len:
		return 1.0

	var lo: int = 0
	var hi: int = lengths.size() - 1
	while lo + 1 < hi:
		var mid: int = (lo + hi) >> 1
		if lengths[mid] < target_dist:
			lo = mid
		else:
			hi = mid

	var seg_len: float = lengths[hi] - lengths[lo]
	if seg_len <= EPSILON:
		return ts[lo]
	var frac: float = (target_dist - lengths[lo]) / seg_len
	return lerpf(ts[lo], ts[hi], clampf(frac, 0.0, 1.0))


static func sample_cubic_bezier_by_arc_length(
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	sample_count: int,
	lut_steps: int = 128
) -> Dictionary:
	var count: int = maxi(sample_count, 2)
	var lut: Dictionary = build_cubic_bezier_lut(p0, p1, p2, p3, maxi(lut_steps, count * 2))
	var total_len: float = float(lut["total_length"])

	var points := PackedVector3Array()
	var tangents := PackedVector3Array()
	var distances := PackedFloat32Array()
	points.resize(count)
	tangents.resize(count)
	distances.resize(count)

	for i: int in range(count):
		var alpha: float = float(i) / float(count - 1)
		var dist: float = alpha * total_len
		var u: float = alpha if total_len <= EPSILON else _lut_length_to_t(lut, dist)
		points[i] = eval_cubic_bezier(p0, p1, p2, p3, u)
		tangents[i] = eval_cubic_bezier_tangent(p0, p1, p2, p3, u)
		distances[i] = dist

	return {
		"points": points,
		"tangents": tangents,
		"distances": distances,
		"total_length": total_len,
	}


# ==============================================================================
# 3. Orthonormal Up-Stabilized Frames
# ==============================================================================

static func compute_up_stabilized_frame(
	tangent: Vector3,
	world_up: Vector3 = Vector3.UP
) -> Basis:
	var forward: Vector3 = tangent.normalized() if tangent.length_squared() > AREA_EPSILON else Vector3.FORWARD
	var up_ref: Vector3 = world_up.normalized() if world_up.length_squared() > AREA_EPSILON else Vector3.UP
	if absf(forward.dot(up_ref)) > 0.999:
		up_ref = Vector3.RIGHT if absf(forward.dot(Vector3.RIGHT)) <= 0.99 else Vector3.BACK

	var right: Vector3 = forward.cross(up_ref).normalized()
	var up: Vector3 = right.cross(forward).normalized()
	# Right-handed Godot Basis: +X = right, +Y = up, -Z = forward (det = +1).
	return Basis(right, up, -forward)


static func compute_frame_vectors(
	tangent: Vector3,
	world_up: Vector3 = Vector3.UP
) -> Dictionary:
	var b: Basis = compute_up_stabilized_frame(tangent, world_up)
	return {
		"right": b.x,
		"up": b.y,
		"forward": -b.z,
		"basis": b,
	}


# ==============================================================================
# 4. Road Ribbon Mesh Generator (Godot 4 CW Outward Winding)
# ==============================================================================

static func generate_road_ribbon(
	points: PackedVector3Array,
	width: float,
	crown_height: float = 0.0,
	uv_v_scale: float = 1.0,
	subdivisions_across: int = 2,
	vertex_color: Color = Color(1.0, 0.0, 0.0, 0.0),
	edge_ao: float = 0.72,
	world_up: Vector3 = Vector3.UP
) -> Dictionary:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	if points.size() < 2 or not is_finite(width) or width <= EPSILON:
		return {
			"vertices": vertices,
			"normals": normals,
			"uvs": uvs,
			"colors": colors,
			"indices": indices,
		}

	var cleaned_points := PackedVector3Array()
	for i: int in range(points.size()):
		var pt: Vector3 = points[i]
		if not pt.is_finite():
			continue
		if cleaned_points.is_empty() or pt.distance_squared_to(cleaned_points[cleaned_points.size() - 1]) > AREA_EPSILON:
			cleaned_points.append(pt)

	if cleaned_points.size() < 2:
		return {
			"vertices": vertices,
			"normals": normals,
			"uvs": uvs,
			"colors": colors,
			"indices": indices,
		}

	var across: int = maxi(subdivisions_across, 1)
	var cols: int = across + 1
	var rows: int = cleaned_points.size()
	var half_w: float = width * 0.5

	vertices.resize(rows * cols)
	normals.resize(rows * cols)
	uvs.resize(rows * cols)
	colors.resize(rows * cols)

	var cum_dist: float = 0.0
	var last_tangent: Vector3 = Vector3.FORWARD

	for i: int in range(rows):
		if i > 0:
			cum_dist += cleaned_points[i].distance_to(cleaned_points[i - 1])

		var raw_tan: Vector3
		if i == 0:
			raw_tan = cleaned_points[1] - cleaned_points[0]
		elif i == rows - 1:
			raw_tan = cleaned_points[rows - 1] - cleaned_points[rows - 2]
		else:
			raw_tan = cleaned_points[i + 1] - cleaned_points[i - 1]

		if raw_tan.length_squared() > AREA_EPSILON:
			last_tangent = raw_tan.normalized()

		var frame: Basis = compute_up_stabilized_frame(last_tangent, world_up)
		var right: Vector3 = frame.x
		var up: Vector3 = frame.y
		var center: Vector3 = cleaned_points[i]
		var v_coord: float = cum_dist * uv_v_scale

		for j: int in range(cols):
			var u: float = float(j) / float(across)
			var s: float = 2.0 * u - 1.0  # [-1, +1] across width
			var lateral_offset: float = s * half_w
			var camber_y: float = crown_height * (1.0 - s * s)
			var pos: Vector3 = center + right * lateral_offset + up * camber_y

			# Parabolic crown derivative dy/d(lateral) = (-2 * crown_height * s) / half_w.
			var slope: float = (-2.0 * crown_height * s) / half_w
			var n: Vector3 = (up - right * slope).normalized()

			# Edge curb AO darkening at u = 0 and u = 1.
			var edge_factor: float = 1.0 - absf(s)
			var ao_mult: float = lerpf(edge_ao, 1.0, edge_factor)
			var col := Color(
				clampf(vertex_color.r * ao_mult, 0.0, 1.0),
				vertex_color.g,
				vertex_color.b,
				vertex_color.a
			)

			var v_idx: int = i * cols + j
			vertices[v_idx] = pos
			normals[v_idx] = n
			uvs[v_idx] = Vector2(u, v_coord)
			colors[v_idx] = col

	# Emit Godot 4 CW outward (+up) triangles for each quad (a, b, c, d).
	# For quad a=(i,j), b=(i,j+1), c=(i+1,j), d=(i+1,j+1):
	#   Tri 1 (a, c, d): (d - a) x (c - a) aligns with +up.
	#   Tri 2 (a, d, b): (b - a) x (d - a) aligns with +up.
	var quad_count: int = (rows - 1) * across
	indices.resize(quad_count * 6)
	var write_idx: int = 0
	for i: int in range(rows - 1):
		var row0: int = i * cols
		var row1: int = (i + 1) * cols
		for j: int in range(across):
			var a: int = row0 + j
			var b: int = row0 + j + 1
			var c: int = row1 + j
			var d: int = row1 + j + 1

			indices[write_idx] = a
			indices[write_idx + 1] = c
			indices[write_idx + 2] = d
			indices[write_idx + 3] = a
			indices[write_idx + 4] = d
			indices[write_idx + 5] = b
			write_idx += 6

	return {
		"vertices": vertices,
		"normals": normals,
		"uvs": uvs,
		"colors": colors,
		"indices": indices,
	}


# ==============================================================================
# 5. 2D Polygon Operations & 3D Prism Extrusion (Godot 4 CW Outward Winding)
# ==============================================================================

static func _clean_polygon_2d(poly: PackedVector2Array) -> PackedVector2Array:
	var cleaned := PackedVector2Array()
	if poly.is_empty():
		return cleaned
	for i: int in range(poly.size()):
		var pt: Vector2 = poly[i]
		if cleaned.is_empty() or pt.distance_squared_to(cleaned[cleaned.size() - 1]) > AREA_EPSILON:
			cleaned.append(pt)
	while cleaned.size() > 1 and cleaned[0].distance_squared_to(cleaned[cleaned.size() - 1]) <= AREA_EPSILON:
		cleaned.resize(cleaned.size() - 1)
	return cleaned


static func polygon_signed_area(poly: PackedVector2Array) -> float:
	var n: int = poly.size()
	if n < 3:
		return 0.0
	var double_area: float = 0.0
	for i: int in range(n):
		var p0: Vector2 = poly[i]
		var p1: Vector2 = poly[(i + 1) % n]
		double_area += p0.x * p1.y - p1.x * p0.y
	return 0.5 * double_area


static func is_polygon_ccw(poly: PackedVector2Array) -> bool:
	return polygon_signed_area(poly) > 0.0


static func ensure_ccw_polygon(poly: PackedVector2Array) -> PackedVector2Array:
	var cleaned: PackedVector2Array = _clean_polygon_2d(poly)
	if cleaned.size() < 3:
		return cleaned
	if polygon_signed_area(cleaned) < 0.0:
		cleaned.reverse()
	return cleaned


static func ensure_cw_polygon(poly: PackedVector2Array) -> PackedVector2Array:
	var cleaned: PackedVector2Array = _clean_polygon_2d(poly)
	if cleaned.size() < 3:
		return cleaned
	if polygon_signed_area(cleaned) > 0.0:
		cleaned.reverse()
	return cleaned


static func _point_in_triangle_2d(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
	var ab: Vector2 = b - a
	var bc: Vector2 = c - b
	var ca: Vector2 = a - c
	var c1: float = ab.cross(p - a)
	var c2: float = bc.cross(p - b)
	var c3: float = ca.cross(p - c)
	return c1 >= -EPSILON and c2 >= -EPSILON and c3 >= -EPSILON


static func _triangulate_ear_clip(poly_ccw: PackedVector2Array) -> PackedInt32Array:
	var result := PackedInt32Array()
	var n: int = poly_ccw.size()
	if n < 3:
		return result

	var active: Array[int] = []
	active.resize(n)
	for i: int in range(n):
		active[i] = i

	var max_guard: int = n * n + n
	var guard: int = 0
	while active.size() > 3 and guard < max_guard:
		guard += 1
		var clipped: bool = false
		var count: int = active.size()
		for i: int in range(count):
			var prev_idx: int = active[(i - 1 + count) % count]
			var curr_idx: int = active[i]
			var next_idx: int = active[(i + 1) % count]

			var a: Vector2 = poly_ccw[prev_idx]
			var b: Vector2 = poly_ccw[curr_idx]
			var c: Vector2 = poly_ccw[next_idx]

			# Ear vertex must be strictly convex in CCW order.
			if (b - a).cross(c - a) <= EPSILON:
				continue

			var contains_other: bool = false
			for j: int in range(count):
				var test_idx: int = active[j]
				if test_idx == prev_idx or test_idx == curr_idx or test_idx == next_idx:
					continue
				if _point_in_triangle_2d(poly_ccw[test_idx], a, b, c):
					contains_other = true
					break

			if not contains_other:
				result.append(prev_idx)
				result.append(curr_idx)
				result.append(next_idx)
				active.remove_at(i)
				clipped = true
				break

		if not clipped:
			# Degenerate/collinear corner fallback: clip first non-negative corner to guarantee termination.
			var fallback_clipped: bool = false
			for i: int in range(active.size()):
				var prev_idx: int = active[(i - 1 + active.size()) % active.size()]
				var curr_idx: int = active[i]
				var next_idx: int = active[(i + 1) % active.size()]
				if (poly_ccw[curr_idx] - poly_ccw[prev_idx]).cross(poly_ccw[next_idx] - poly_ccw[prev_idx]) >= -EPSILON:
					result.append(prev_idx)
					result.append(curr_idx)
					result.append(next_idx)
					active.remove_at(i)
					fallback_clipped = true
					break
			if not fallback_clipped:
				break

	if active.size() == 3:
		result.append(active[0])
		result.append(active[1])
		result.append(active[2])

	return result


static func triangulate_polygon_2d(poly: PackedVector2Array) -> PackedInt32Array:
	if poly.size() < 3:
		return PackedInt32Array()

	var raw_tris: PackedInt32Array = Geometry2D.triangulate_polygon(poly)
	if raw_tris.size() < 3:
		var oriented: PackedVector2Array = poly
		var reversed: bool = false
		if polygon_signed_area(poly) < 0.0:
			oriented = poly.duplicate()
			oriented.reverse()
			reversed = true
		raw_tris = _triangulate_ear_clip(oriented)
		if reversed:
			var n: int = poly.size()
			for k: int in range(raw_tris.size()):
				raw_tris[k] = (n - 1) - raw_tris[k]

	# Normalize every triangle to positive 2D cross product (i1 - i0) x (i2 - i0) > 0,
	# which maps directly to Godot 4 CW outward +Y winding in 3D XZ space.
	var normalized := PackedInt32Array()
	var tri_count: int = raw_tris.size() / 3
	for t: int in range(tri_count):
		var i0: int = raw_tris[t * 3]
		var i1: int = raw_tris[t * 3 + 1]
		var i2: int = raw_tris[t * 3 + 2]
		if i0 < 0 or i1 < 0 or i2 < 0 or i0 >= poly.size() or i1 >= poly.size() or i2 >= poly.size():
			continue
		var cross_2d: float = (poly[i1] - poly[i0]).cross(poly[i2] - poly[i0])
		if absf(cross_2d) <= AREA_EPSILON:
			continue
		if cross_2d > 0.0:
			normalized.append(i0)
			normalized.append(i1)
			normalized.append(i2)
		else:
			normalized.append(i0)
			normalized.append(i2)
			normalized.append(i1)
	return normalized


static func extrude_polygon_prism(
	footprint_xz: PackedVector2Array,
	height: float,
	base_y: float = 0.0,
	uv_scale: float = 1.0,
	include_top: bool = true,
	include_bottom: bool = true,
	wall_color: Color = Color(1.0, 0.0, 0.0, 0.0),
	cap_color: Color = Color(1.0, 0.0, 0.0, 0.5)
) -> Dictionary:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	var poly: PackedVector2Array = ensure_ccw_polygon(footprint_xz)
	if poly.size() < 3 or not is_finite(height) or absf(height) <= EPSILON or absf(polygon_signed_area(poly)) <= AREA_EPSILON:
		return {
			"vertices": vertices,
			"normals": normals,
			"uvs": uvs,
			"colors": colors,
			"indices": indices,
		}

	var y0: float = minf(base_y, base_y + height)
	var y1: float = maxf(base_y, base_y + height)
	var wall_h: float = y1 - y0
	var n: int = poly.size()

	# 1. Side walls: per-edge split quads with crisp outward normals and Godot CW indices.
	var bottom_wall_color := Color(
		clampf(wall_color.r * 0.72, 0.0, 1.0),
		clampf(maxf(wall_color.g, 0.35), 0.0, 1.0),
		wall_color.b,
		wall_color.a
	)
	var u_accum: float = 0.0
	for i: int in range(n):
		var p0: Vector2 = poly[i]
		var p1: Vector2 = poly[(i + 1) % n]
		var edge: Vector2 = p1 - p0
		var edge_len: float = edge.length()
		if edge_len <= EPSILON:
			continue

		# For 2D CCW poly mapped to 3D (x, y, z) = (p.x, y, p.y), outward wall normal is (edge.y, 0, -edge.x).
		var out_n: Vector3 = Vector3(edge.y, 0.0, -edge.x).normalized()
		var base_idx: int = vertices.size()

		var b0 := Vector3(p0.x, y0, p0.y)
		var b1 := Vector3(p1.x, y0, p1.y)
		var t1 := Vector3(p1.x, y1, p1.y)
		var t0 := Vector3(p0.x, y1, p0.y)

		var u0: float = u_accum * uv_scale
		var u1: float = (u_accum + edge_len) * uv_scale
		var v1: float = wall_h * uv_scale
		u_accum += edge_len

		vertices.append(b0)
		vertices.append(b1)
		vertices.append(t1)
		vertices.append(t0)

		normals.append(out_n)
		normals.append(out_n)
		normals.append(out_n)
		normals.append(out_n)

		uvs.append(Vector2(u0, 0.0))
		uvs.append(Vector2(u1, 0.0))
		uvs.append(Vector2(u1, v1))
		uvs.append(Vector2(u0, v1))

		colors.append(bottom_wall_color)
		colors.append(bottom_wall_color)
		colors.append(wall_color)
		colors.append(wall_color)

		# Godot 4 CW outward winding: (b0, b1, t1) and (b0, t1, t0).
		indices.append(base_idx)
		indices.append(base_idx + 1)
		indices.append(base_idx + 2)
		indices.append(base_idx)
		indices.append(base_idx + 2)
		indices.append(base_idx + 3)

	# 2. Top & bottom caps using normalized 2D triangulation.
	if include_top or include_bottom:
		var cap_tris: PackedInt32Array = triangulate_polygon_2d(poly)
		var tri_count: int = cap_tris.size() / 3

		if include_top and tri_count > 0:
			var top_offset: int = vertices.size()
			for i: int in range(n):
				var p: Vector2 = poly[i]
				vertices.append(Vector3(p.x, y1, p.y))
				normals.append(Vector3.UP)
				uvs.append(Vector2(p.x * uv_scale, p.y * uv_scale))
				colors.append(cap_color)
			for t: int in range(tri_count):
				indices.append(top_offset + cap_tris[t * 3])
				indices.append(top_offset + cap_tris[t * 3 + 1])
				indices.append(top_offset + cap_tris[t * 3 + 2])

		if include_bottom and tri_count > 0:
			var bot_offset: int = vertices.size()
			var bot_color := Color(
				clampf(cap_color.r * 0.6, 0.0, 1.0),
				cap_color.g,
				cap_color.b,
				cap_color.a
			)
			for i: int in range(n):
				var p: Vector2 = poly[i]
				vertices.append(Vector3(p.x, y0, p.y))
				normals.append(Vector3.DOWN)
				uvs.append(Vector2(p.x * uv_scale, p.y * uv_scale))
				colors.append(bot_color)
			for t: int in range(tri_count):
				indices.append(bot_offset + cap_tris[t * 3])
				indices.append(bot_offset + cap_tris[t * 3 + 2])
				indices.append(bot_offset + cap_tris[t * 3 + 1])

	return {
		"vertices": vertices,
		"normals": normals,
		"uvs": uvs,
		"colors": colors,
		"indices": indices,
	}


# ==============================================================================
# 6. Weighted Smooth & Crease-Angle Bevel Normals (Zero NaN Guaranteed)
# ==============================================================================

static func _safe_corner_angle(a: Vector3, b: Vector3) -> float:
	var len_a: float = a.length()
	var len_b: float = b.length()
	if len_a <= EPSILON or len_b <= EPSILON:
		return 0.0
	var cos_val: float = clampf(a.dot(b) / (len_a * len_b), -1.0, 1.0)
	return acos(cos_val)


static func compute_smooth_normals(
	vertices: PackedVector3Array,
	indices: PackedInt32Array,
	angle_weighted: bool = true
) -> PackedVector3Array:
	var vert_count: int = vertices.size()
	var accum := PackedVector3Array()
	accum.resize(vert_count)
	for i: int in range(vert_count):
		accum[i] = Vector3.ZERO

	var tri_count: int = indices.size() / 3
	for t: int in range(tri_count):
		var i0: int = indices[t * 3]
		var i1: int = indices[t * 3 + 1]
		var i2: int = indices[t * 3 + 2]
		if i0 < 0 or i1 < 0 or i2 < 0 or i0 >= vert_count or i1 >= vert_count or i2 >= vert_count:
			continue

		var v0: Vector3 = vertices[i0]
		var v1: Vector3 = vertices[i1]
		var v2: Vector3 = vertices[i2]

		# Godot 4 CW outward normal cross product: (v2 - v0) x (v1 - v0).
		var face_cross: Vector3 = (v2 - v0).cross(v1 - v0)
		var dbl_area: float = face_cross.length()
		if not is_finite(dbl_area) or dbl_area <= AREA_EPSILON:
			continue

		if angle_weighted:
			var unit_n: Vector3 = face_cross / dbl_area
			var a0: float = _safe_corner_angle(v1 - v0, v2 - v0)
			var a1: float = _safe_corner_angle(v2 - v1, v0 - v1)
			var a2: float = _safe_corner_angle(v0 - v2, v1 - v2)
			accum[i0] += unit_n * (dbl_area * a0)
			accum[i1] += unit_n * (dbl_area * a1)
			accum[i2] += unit_n * (dbl_area * a2)
		else:
			accum[i0] += face_cross
			accum[i1] += face_cross
			accum[i2] += face_cross

	for i: int in range(vert_count):
		var n_vec: Vector3 = accum[i]
		var n_len: float = n_vec.length()
		if is_finite(n_len) and n_len > AREA_EPSILON:
			accum[i] = n_vec / n_len
		else:
			accum[i] = Vector3.UP

	return accum


static func compute_bevel_normals(
	vertices: PackedVector3Array,
	indices: PackedInt32Array,
	crease_angle_deg: float = 40.0,
	uvs: PackedVector2Array = PackedVector2Array(),
	colors: PackedColorArray = PackedColorArray()
) -> Dictionary:
	var out_verts := PackedVector3Array()
	var out_normals := PackedVector3Array()
	var out_uvs := PackedVector2Array()
	var out_colors := PackedColorArray()
	var out_indices := PackedInt32Array()

	var vert_count: int = vertices.size()
	var tri_count: int = indices.size() / 3
	if vert_count == 0 or tri_count == 0:
		return {
			"vertices": out_verts,
			"normals": out_normals,
			"uvs": out_uvs,
			"colors": out_colors,
			"indices": out_indices,
		}

	var cos_threshold: float = cos(deg_to_rad(clampf(crease_angle_deg, 0.0, 180.0)))
	var has_uvs: bool = uvs.size() == vert_count
	var has_colors: bool = colors.size() == vert_count

	# Pass 1: Compute per-face outward normals, areas, corner angles, and vertex->face adjacency.
	var face_normals := PackedVector3Array()
	var face_areas := PackedFloat32Array()
	var face_valid: Array[bool] = []
	var face_angles: Array[Vector3] = []
	face_normals.resize(tri_count)
	face_areas.resize(tri_count)
	face_valid.resize(tri_count)
	face_angles.resize(tri_count)

	var vert_faces: Array = []
	vert_faces.resize(vert_count)
	for i: int in range(vert_count):
		vert_faces[i] = PackedInt32Array()

	for t: int in range(tri_count):
		var i0: int = indices[t * 3]
		var i1: int = indices[t * 3 + 1]
		var i2: int = indices[t * 3 + 2]
		if i0 < 0 or i1 < 0 or i2 < 0 or i0 >= vert_count or i1 >= vert_count or i2 >= vert_count:
			face_valid[t] = false
			face_normals[t] = Vector3.UP
			face_areas[t] = 0.0
			face_angles[t] = Vector3.ZERO
			continue

		var v0: Vector3 = vertices[i0]
		var v1: Vector3 = vertices[i1]
		var v2: Vector3 = vertices[i2]
		var face_cross: Vector3 = (v2 - v0).cross(v1 - v0)
		var dbl_area: float = face_cross.length()
		if not is_finite(dbl_area) or dbl_area <= AREA_EPSILON:
			face_valid[t] = false
			face_normals[t] = Vector3.UP
			face_areas[t] = 0.0
			face_angles[t] = Vector3.ZERO
			continue

		face_valid[t] = true
		face_normals[t] = face_cross / dbl_area
		face_areas[t] = dbl_area
		face_angles[t] = Vector3(
			_safe_corner_angle(v1 - v0, v2 - v0),
			_safe_corner_angle(v2 - v1, v0 - v1),
			_safe_corner_angle(v0 - v2, v1 - v2)
		)

		var adj0: PackedInt32Array = vert_faces[i0]
		adj0.append(t)
		vert_faces[i0] = adj0
		var adj1: PackedInt32Array = vert_faces[i1]
		adj1.append(t)
		vert_faces[i1] = adj1
		var adj2: PackedInt32Array = vert_faces[i2]
		adj2.append(t)
		vert_faces[i2] = adj2

	# Pass 2: Split corners along creases > crease_angle_deg and deduplicate smooth corners.
	var dedup_map: Dictionary = {}
	for t: int in range(tri_count):
		if not face_valid[t]:
			continue
		var fn: Vector3 = face_normals[t]
		for corner: int in range(3):
			var orig_idx: int = indices[t * 3 + corner]
			var adj: PackedInt32Array = vert_faces[orig_idx]
			var sum_n: Vector3 = Vector3.ZERO

			for k: int in range(adj.size()):
				var nb_t: int = adj[k]
				if not face_valid[nb_t]:
					continue
				var nb_n: Vector3 = face_normals[nb_t]
				if fn.dot(nb_n) >= cos_threshold - EPSILON:
					var nb_angle: float = 1.0
					if indices[nb_t * 3] == orig_idx:
						nb_angle = face_angles[nb_t].x
					elif indices[nb_t * 3 + 1] == orig_idx:
						nb_angle = face_angles[nb_t].y
					elif indices[nb_t * 3 + 2] == orig_idx:
						nb_angle = face_angles[nb_t].z
					sum_n += nb_n * (face_areas[nb_t] * maxf(nb_angle, 1e-4))

			var sum_len: float = sum_n.length()
			var final_n: Vector3 = (sum_n / sum_len) if (is_finite(sum_len) and sum_len > AREA_EPSILON) else fn
			var qx: int = roundi(final_n.x * 1000.0)
			var qy: int = roundi(final_n.y * 1000.0)
			var qz: int = roundi(final_n.z * 1000.0)
			var key: String = "%d:%d:%d:%d" % [orig_idx, qx, qy, qz]

			var mapped_idx: int = dedup_map.get(key, -1)
			if mapped_idx == -1:
				mapped_idx = out_verts.size()
				dedup_map[key] = mapped_idx
				out_verts.append(vertices[orig_idx])
				out_normals.append(final_n)
				out_uvs.append(uvs[orig_idx] if has_uvs else Vector2.ZERO)
				out_colors.append(colors[orig_idx] if has_colors else Color(1.0, 0.0, 0.0, 0.0))

			out_indices.append(mapped_idx)

	return {
		"vertices": out_verts,
		"normals": out_normals,
		"uvs": out_uvs,
		"colors": out_colors,
		"indices": out_indices,
	}
