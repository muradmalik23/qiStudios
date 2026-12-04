class_name InteriorKit
extends RefCounted
## Shared procedural indoor architecture, multi-bucket SurfaceTool draw-call merger,
## Jolt WORLD_STATIC (0x01) box & convex-prism ramp collider builders, MultiMesh
## interior prop factories, and hierarchy safety sanitizer for Squad 2-0+.
##
## Winding Convention (Godot 4.6 Vulkan Forward+ `cull_back`):
##   `ArchPrimitives.commit_surface()` computes front-face normal of `(v0, v1, v2)` as
##   `normalize((v2 - v0).cross(v1 - v0))`. Every quad/box emitted by `InteriorKit`
##   explicitly checks triangle cross-product orientation against `desired_normal` so
##   inward room shells, floors (+Y), ceilings (-Y), reveals, and stairs are 100% CW
##   front-facing with zero inverted normals.

const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")

const WALL_THICKNESS_DEFAULT: float = 0.45
const SLAB_THICKNESS_DEFAULT: float = 0.35
const MIN_DOOR_WIDTH: float = 2.80
const MIN_DOOR_HEIGHT: float = 3.00
const BOILERKEY_POCKET_WIDTH: float = 2.80
const BOILERKEY_POCKET_HEIGHT: float = 3.00
const MAX_STAIR_SLOPE_DEG: float = 29.0

const BUCKET_WALLS_PLASTER: StringName = &"walls_plaster"
const BUCKET_WALLS_BRICK: StringName = &"walls_brick"
const BUCKET_STONE_TRIM: StringName = &"stone_trim"
const BUCKET_FLOORS: StringName = &"floors"
const BUCKET_CEILINGS: StringName = &"ceilings"
const BUCKET_WOOD: StringName = &"wood"
const BUCKET_METAL_BRONZE: StringName = &"metal_bronze"
const BUCKET_GLASS_EMISSIVE: StringName = &"glass_emissive"

const _EPS: float = 1e-4
const _AREA_EPS: float = 1e-8
const _FORBIDDEN_NAME_TOKENS: Array[String] = [
	"coupler",
	"resonance",
	"relay",
	"hatch",
	"callbox",
	"pylon",
	"regulator",
	"bluelight",
]

static var _prop_mesh_cache: Dictionary = {}
static var _fallback_mat_cache: Dictionary = {}


# ==============================================================================
# 1. Static Cache Teardown & Parallel-Safe MaterialLibrary Resolution
# ==============================================================================

static func clear_cache() -> void:
	_prop_mesh_cache.clear()
	_fallback_mat_cache.clear()


static func _script_has_callable_method(scr: Script, method_name: StringName) -> bool:
	if scr == null:
		return false
	if scr.has_method(method_name):
		return true
	var methods: Array[Dictionary] = scr.get_script_method_list()
	var target: String = String(method_name)
	for entry: Dictionary in methods:
		if str(entry.get("name", "")) == target:
			return true
	return false


static func _get_lib_material(
	method_name: StringName,
	args: Array = [],
	fallback_color: Color = Color(0.85, 0.83, 0.78, 1.0),
	fallback_roughness: float = 0.86,
	fallback_metallic: float = 0.0
) -> Material:
	var lib_scr: Script = MaterialLibraryScript as Script
	if _script_has_callable_method(lib_scr, method_name):
		var res_var: Variant = lib_scr.callv(method_name, args)
		if res_var is Material:
			return res_var as Material

	var arg_tag: String = ""
	for a_var: Variant in args:
		arg_tag += ":" + str(a_var)
	var fkey: StringName = StringName("fallback:" + String(method_name) + arg_tag)
	if _fallback_mat_cache.has(fkey):
		var cached_var: Variant = _fallback_mat_cache[fkey]
		if cached_var is Material:
			return cached_var as Material

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = false
	mat.vertex_color_is_srgb = false
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	mat.cull_mode = BaseMaterial3D.CULL_BACK
	mat.albedo_color = fallback_color
	mat.roughness = clampf(fallback_roughness, 0.04, 1.0)
	mat.metallic = clampf(fallback_metallic, 0.0, 1.0)
	if fallback_color.a < 0.995:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_OPAQUE_ONLY
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_fallback_mat_cache[fkey] = mat
	return mat


static func _mat_plaster(variant: StringName = &"warm_cream") -> Material:
	var fallback_col := Color(0.88, 0.85, 0.79, 1.0)
	var v_low: String = String(variant).to_lower()
	if v_low.contains("burgundy") or v_low.contains("velvet"):
		fallback_col = Color(0.36, 0.08, 0.12, 1.0)
	elif v_low.contains("slate") or v_low.contains("dark"):
		fallback_col = Color(0.20, 0.22, 0.25, 1.0)
	elif v_low.contains("white") or v_low.contains("lab"):
		fallback_col = Color(0.91, 0.92, 0.93, 1.0)
	return _get_lib_material(&"get_plaster_wall", [variant], fallback_col, 0.88, 0.0)


static func _mat_terrazzo(variant: StringName = &"default") -> Material:
	return _get_lib_material(&"get_terrazzo_floor", [variant], Color(0.76, 0.73, 0.66, 1.0), 0.34, 0.02)


static func _mat_epoxy(variant: StringName = &"default") -> Material:
	return _get_lib_material(&"get_epoxy_shop_floor", [variant], Color(0.24, 0.27, 0.30, 1.0), 0.30, 0.04)


static func _mat_ceiling() -> Material:
	return _get_lib_material(&"get_acoustic_ceiling", [], Color(0.90, 0.90, 0.89, 1.0), 0.92, 0.0)


static func _mat_limestone_dry(variant: StringName = &"trim") -> Material:
	return _get_lib_material(&"get_limestone_indoor_dry", [variant], Color(0.86, 0.82, 0.74, 1.0), 0.78, 0.0)


static func _mat_brick_dry(variant: StringName = &"default") -> Material:
	return _get_lib_material(&"get_brick_indoor_dry", [variant], Color(0.52, 0.18, 0.14, 1.0), 0.84, 0.0)


static func _mat_oak(variant: StringName = &"default") -> Material:
	var fallback_col := Color(0.46, 0.31, 0.17, 1.0)
	var v_low: String = String(variant).to_lower()
	if v_low.contains("maple") or v_low.contains("blonde"):
		fallback_col = Color(0.74, 0.58, 0.36, 1.0)
	elif v_low.contains("walnut") or v_low.contains("dark"):
		fallback_col = Color(0.26, 0.17, 0.10, 1.0)
	return _get_lib_material(&"get_oak_wood", [variant], fallback_col, 0.42, 0.0)


static func _mat_copper_faraday() -> Material:
	return _get_lib_material(&"get_copper_faraday_mesh", [], Color(0.78, 0.46, 0.26, 1.0), 0.34, 0.88)


static func _mat_dark_metal() -> Material:
	return _get_lib_material(&"get_dark_metal", [], Color(0.14, 0.16, 0.19, 1.0), 0.38, 0.85)


static func _mat_bronze_gold() -> Material:
	return _get_lib_material(&"get_bronze_gold_metal", [], Color(0.78, 0.62, 0.30, 1.0), 0.32, 0.90)


static func _mat_glass(emissive_interior: bool = false) -> Material:
	var fb_col := Color(0.14, 0.22, 0.30, 0.48) if emissive_interior else Color(0.10, 0.16, 0.22, 0.52)
	return _get_lib_material(&"get_glass_atrium", [emissive_interior], fb_col, 0.08, 0.15)


static func _mat_emissive(color: Color, energy: float = 2.0) -> Material:
	return _get_lib_material(&"get_emissive_accent", [color, energy], color, 0.22, 0.08)


static func _mat_leather() -> Material:
	return _get_lib_material(&"get_worn_leather", [], Color(0.24, 0.14, 0.08, 1.0), 0.64, 0.0)


static func _sanitize_node_token(raw_name: String, fallback_name: String = "InteriorPart") -> String:
	var cleaned: String = raw_name.strip_edges()
	if cleaned.is_empty():
		cleaned = fallback_name
	for token: String in _FORBIDDEN_NAME_TOKENS:
		var lower: String = cleaned.to_lower()
		var idx: int = lower.find(token)
		while idx != -1:
			cleaned = cleaned.substr(0, idx) + "Trim" + cleaned.substr(idx + token.length())
			lower = cleaned.to_lower()
			idx = lower.find(token)
	cleaned = cleaned.replace("//", " · ")
	if cleaned.strip_edges().is_empty():
		return fallback_name
	return cleaned


# ==============================================================================
# 2. Multi-Bucket SurfaceTool Merger (`SurfaceBucketSet`)
# ==============================================================================

class SurfaceBucketSet extends RefCounted:
	var _buckets: Dictionary = {}

	func bucket(
		bucket_id: StringName,
		material: Material,
		smooth: bool = false,
		crease_deg: float = 38.0
	) -> SurfaceTool:
		var safe_id: StringName = bucket_id if bucket_id != &"" else &"default"
		if not _buckets.has(safe_id):
			var st_new: SurfaceTool = ArchPrimitivesScript.begin_surface()
			_buckets[safe_id] = {
				"st": st_new,
				"material": material,
				"smooth": smooth,
				"crease_deg": crease_deg,
				"cast_shadow": false,
				"gi_static": false,
				"tri_count": 0,
				"sub_surfaces": [],
			}
			return st_new

		var entry: Dictionary = _buckets[safe_id] as Dictionary
		var cur_mat: Material = entry.get("material", null) as Material
		if material == null or cur_mat == material:
			return entry["st"] as SurfaceTool
		if cur_mat == null:
			entry["material"] = material
			return entry["st"] as SurfaceTool

		var subs: Array = entry["sub_surfaces"] as Array
		for sub_var: Variant in subs:
			if sub_var is Dictionary:
				var sub_d: Dictionary = sub_var as Dictionary
				var sub_mat: Material = sub_d.get("material", null) as Material
				if sub_mat == material:
					return sub_d["st"] as SurfaceTool

		var st_sub: SurfaceTool = ArchPrimitivesScript.begin_surface()
		subs.append({
			"st": st_sub,
			"material": material,
			"smooth": smooth,
			"crease_deg": crease_deg,
		})
		return st_sub

	func set_bucket_options(
		bucket_id: StringName,
		cast_shadow: bool = false,
		gi_static: bool = false
	) -> void:
		var safe_id: StringName = bucket_id if bucket_id != &"" else &"default"
		if not _buckets.has(safe_id):
			var st_new: SurfaceTool = ArchPrimitivesScript.begin_surface()
			_buckets[safe_id] = {
				"st": st_new,
				"material": null,
				"smooth": false,
				"crease_deg": 38.0,
				"cast_shadow": cast_shadow,
				"gi_static": gi_static,
				"tri_count": 0,
				"sub_surfaces": [],
			}
			return
		var entry: Dictionary = _buckets[safe_id] as Dictionary
		entry["cast_shadow"] = cast_shadow
		entry["gi_static"] = gi_static

	static func _clean_bucket_name(raw_name: String, fallback_name: String) -> String:
		var cleaned: String = raw_name.strip_edges()
		if cleaned.is_empty():
			cleaned = fallback_name
		for token: String in _FORBIDDEN_NAME_TOKENS:
			var lower: String = cleaned.to_lower()
			var idx: int = lower.find(token)
			while idx != -1:
				cleaned = cleaned.substr(0, idx) + "Trim" + cleaned.substr(idx + token.length())
				lower = cleaned.to_lower()
				idx = lower.find(token)
		cleaned = cleaned.replace("//", " · ")
		return fallback_name if cleaned.strip_edges().is_empty() else cleaned

	func get_bucket_count() -> int:
		return _buckets.size()

	func commit_buckets(parent: Node3D, prefix: String = "Interior") -> Array[MeshInstance3D]:
		var result: Array[MeshInstance3D] = []
		var safe_prefix: String = _clean_bucket_name(prefix, "Interior")

		for key_var: Variant in _buckets.keys():
			var bucket_id: StringName = StringName(str(key_var))
			var entry: Dictionary = _buckets[key_var] as Dictionary
			var st_main: SurfaceTool = entry.get("st", null) as SurfaceTool
			var mat_main: Material = entry.get("material", null) as Material
			var smooth_main: bool = bool(entry.get("smooth", false))
			var crease_main: float = float(entry.get("crease_deg", 38.0))
			var cast_sh: bool = bool(entry.get("cast_shadow", false))
			var gi_stat: bool = bool(entry.get("gi_static", false))

			var mesh := ArrayMesh.new()
			if st_main != null:
				mesh = ArchPrimitivesScript.commit_surface(st_main, mat_main, mesh, smooth_main, crease_main)

			var subs: Array = entry.get("sub_surfaces", []) as Array
			for sub_var: Variant in subs:
				if sub_var is Dictionary:
					var sub_d: Dictionary = sub_var as Dictionary
					var st_sub: SurfaceTool = sub_d.get("st", null) as SurfaceTool
					var mat_sub: Material = sub_d.get("material", null) as Material
					var smooth_sub: bool = bool(sub_d.get("smooth", smooth_main))
					var crease_sub: float = float(sub_d.get("crease_deg", crease_main))
					if st_sub != null:
						mesh = ArchPrimitivesScript.commit_surface(st_sub, mat_sub, mesh, smooth_sub, crease_sub)

			if mesh.get_surface_count() <= 0:
				continue

			var total_tris: int = 0
			for s_idx: int in range(mesh.get_surface_count()):
				var arr: Array = mesh.surface_get_arrays(s_idx)
				if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] != null:
					var indices: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
					total_tris += int(indices.size() / 3)
				elif arr.size() > Mesh.ARRAY_VERTEX and arr[Mesh.ARRAY_VERTEX] != null:
					var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					total_tris += int(verts.size() / 3)
			entry["tri_count"] = total_tris

			var mi := MeshInstance3D.new()
			mi.name = _clean_bucket_name("%s_%s" % [safe_prefix, String(bucket_id)], "Interior_Mesh")
			mi.mesh = mesh
			mi.cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				if cast_sh
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
			mi.gi_mode = (
				GeometryInstance3D.GI_MODE_STATIC
				if gi_stat
				else GeometryInstance3D.GI_MODE_DISABLED
			)
			if is_instance_valid(parent) and parent is Node3D:
				parent.add_child(mi)
			result.append(mi)

		return result

	func commit_to_single_multimaterial_mesh(
		parent: Node3D,
		node_name: String = "InteriorMergedMesh"
	) -> MeshInstance3D:
		var merged := ArrayMesh.new()
		var any_shadow: bool = false
		var any_gi: bool = false

		for key_var: Variant in _buckets.keys():
			var entry: Dictionary = _buckets[key_var] as Dictionary
			var st_main: SurfaceTool = entry.get("st", null) as SurfaceTool
			var mat_main: Material = entry.get("material", null) as Material
			var smooth_main: bool = bool(entry.get("smooth", false))
			var crease_main: float = float(entry.get("crease_deg", 38.0))
			if bool(entry.get("cast_shadow", false)):
				any_shadow = true
			if bool(entry.get("gi_static", false)):
				any_gi = true

			if st_main != null:
				merged = ArchPrimitivesScript.commit_surface(st_main, mat_main, merged, smooth_main, crease_main)

			var subs: Array = entry.get("sub_surfaces", []) as Array
			for sub_var: Variant in subs:
				if sub_var is Dictionary:
					var sub_d: Dictionary = sub_var as Dictionary
					var st_sub: SurfaceTool = sub_d.get("st", null) as SurfaceTool
					var mat_sub: Material = sub_d.get("material", null) as Material
					var smooth_sub: bool = bool(sub_d.get("smooth", smooth_main))
					var crease_sub: float = float(sub_d.get("crease_deg", crease_main))
					if st_sub != null:
						merged = ArchPrimitivesScript.commit_surface(st_sub, mat_sub, merged, smooth_sub, crease_sub)

		var mi := MeshInstance3D.new()
		mi.name = _clean_bucket_name(node_name, "InteriorMergedMesh")
		if merged.get_surface_count() > 0:
			mi.mesh = merged
		mi.cast_shadow = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			if any_shadow
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		)
		mi.gi_mode = (
			GeometryInstance3D.GI_MODE_STATIC
			if any_gi
			else GeometryInstance3D.GI_MODE_DISABLED
		)
		if is_instance_valid(parent) and parent is Node3D:
			parent.add_child(mi)
		return mi


static func create_bucket_set() -> SurfaceBucketSet:
	return SurfaceBucketSet.new()


# ==============================================================================
# 3. Guaranteed Clockwise (CW) Front-Face Primitives & Jolt Static Colliders
# ==============================================================================

static func _project_planar_uv(p: Vector3, n: Vector3, uv_scale: float) -> Vector2:
	var ax: float = absf(n.x)
	var ay: float = absf(n.y)
	var az: float = absf(n.z)
	if ay >= ax and ay >= az:
		return Vector2(p.x * uv_scale, p.z * uv_scale)
	if ax >= az:
		var sign_z: float = 1.0 if n.x >= 0.0 else -1.0
		return Vector2(p.z * sign_z * uv_scale, p.y * uv_scale)
	var sign_x: float = -1.0 if n.z >= 0.0 else 1.0
	return Vector2(p.x * sign_x * uv_scale, p.y * uv_scale)


static func _emit_tri_facing(
	st: SurfaceTool,
	a: Vector3, uv_a: Vector2, c_a: Color,
	b: Vector3, uv_b: Vector2, c_b: Color,
	c: Vector3, uv_c: Vector2, c_c: Color,
	desired_normal: Vector3
) -> void:
	var cross_v: Vector3 = (c - a).cross(b - a)
	if cross_v.length_squared() <= _AREA_EPS:
		return
	if cross_v.dot(desired_normal) >= 0.0:
		st.set_uv(uv_a)
		st.set_color(c_a)
		st.add_vertex(a)
		st.set_uv(uv_b)
		st.set_color(c_b)
		st.add_vertex(b)
		st.set_uv(uv_c)
		st.set_color(c_c)
		st.add_vertex(c)
	else:
		st.set_uv(uv_a)
		st.set_color(c_a)
		st.add_vertex(a)
		st.set_uv(uv_c)
		st.set_color(c_c)
		st.add_vertex(c)
		st.set_uv(uv_b)
		st.set_color(c_b)
		st.add_vertex(b)


static func emit_quad_facing_uv(
	st: SurfaceTool,
	p0: Vector3, uv0: Vector2, c0: Color,
	p1: Vector3, uv1: Vector2, c1: Color,
	p2: Vector3, uv2: Vector2, c2: Color,
	p3: Vector3, uv3: Vector2, c3: Color,
	desired_normal: Vector3
) -> void:
	if st == null:
		return
	if not p0.is_finite() or not p1.is_finite() or not p2.is_finite() or not p3.is_finite():
		return
	if not desired_normal.is_finite() or desired_normal.length_squared() <= _AREA_EPS:
		return
	var n: Vector3 = desired_normal.normalized()
	_emit_tri_facing(st, p0, uv0, c0, p1, uv1, c1, p2, uv2, c2, n)
	_emit_tri_facing(st, p0, uv0, c0, p2, uv2, c2, p3, uv3, c3, n)


static func emit_quad_facing(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	desired_normal: Vector3,
	uv_scale: float = 1.0,
	vcolor: Color = Color(0.92, 0.0, 0.0, 0.1)
) -> void:
	if st == null:
		return
	if not desired_normal.is_finite() or desired_normal.length_squared() <= _AREA_EPS:
		return
	var n: Vector3 = desired_normal.normalized()
	var s: float = uv_scale if (is_finite(uv_scale) and absf(uv_scale) > _EPS) else 1.0
	var vc: Color = ArchPrimitivesScript.encode_vcolor(vcolor.r, vcolor.g, vcolor.b, vcolor.a)
	var uv0: Vector2 = _project_planar_uv(p0, n, s)
	var uv1: Vector2 = _project_planar_uv(p1, n, s)
	var uv2: Vector2 = _project_planar_uv(p2, n, s)
	var uv3: Vector2 = _project_planar_uv(p3, n, s)
	emit_quad_facing_uv(st, p0, uv0, vc, p1, uv1, vc, p2, uv2, vc, p3, uv3, vc, n)


static func add_solid_box(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	uv_scale: float = 1.0,
	basis: Basis = Basis.IDENTITY,
	ao_bot: float = 0.78,
	ao_top: float = 0.98
) -> void:
	if st == null or not center.is_finite() or not size.is_finite() or not basis.is_finite():
		return
	if size.x <= _EPS or size.y <= _EPS or size.z <= _EPS:
		return
	if absf(basis.determinant()) <= _AREA_EPS:
		return

	var s: float = uv_scale if (is_finite(uv_scale) and absf(uv_scale) > _EPS) else 1.0
	var cb: Color = ArchPrimitivesScript.encode_vcolor(ao_bot, 0.02, 0.0, 0.0)
	var ct: Color = ArchPrimitivesScript.encode_vcolor(ao_top, 0.0, 0.0, 0.0)

	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5

	var wx: float = size.x * basis.x.length() * s
	var wy: float = size.y * basis.y.length() * s
	var wz: float = size.z * basis.z.length() * s

	var b_nn: Vector3 = center + basis * Vector3(-hx, -hy, -hz)
	var b_pn: Vector3 = center + basis * Vector3(hx, -hy, -hz)
	var b_pp: Vector3 = center + basis * Vector3(hx, -hy, hz)
	var b_np: Vector3 = center + basis * Vector3(-hx, -hy, hz)

	var t_nn: Vector3 = center + basis * Vector3(-hx, hy, -hz)
	var t_pn: Vector3 = center + basis * Vector3(hx, hy, -hz)
	var t_pp: Vector3 = center + basis * Vector3(hx, hy, hz)
	var t_np: Vector3 = center + basis * Vector3(-hx, hy, hz)

	var nx: Vector3 = basis.x.normalized()
	var ny: Vector3 = basis.y.normalized()
	var nz: Vector3 = basis.z.normalized()

	emit_quad_facing_uv(st, b_np, Vector2(0.0, 0.0), cb, b_pp, Vector2(wx, 0.0), cb, t_pp, Vector2(wx, wy), ct, t_np, Vector2(0.0, wy), ct, nz)
	emit_quad_facing_uv(st, b_pn, Vector2(0.0, 0.0), cb, b_nn, Vector2(wx, 0.0), cb, t_nn, Vector2(wx, wy), ct, t_pn, Vector2(0.0, wy), ct, -nz)
	emit_quad_facing_uv(st, b_pp, Vector2(0.0, 0.0), cb, b_pn, Vector2(wz, 0.0), cb, t_pn, Vector2(wz, wy), ct, t_pp, Vector2(0.0, wy), ct, nx)
	emit_quad_facing_uv(st, b_nn, Vector2(0.0, 0.0), cb, b_np, Vector2(wz, 0.0), cb, t_np, Vector2(wz, wy), ct, t_nn, Vector2(0.0, wy), ct, -nx)
	emit_quad_facing_uv(st, t_nn, Vector2(0.0, 0.0), ct, t_pn, Vector2(wx, 0.0), ct, t_pp, Vector2(wx, wz), ct, t_np, Vector2(0.0, wz), ct, ny)
	emit_quad_facing_uv(st, b_np, Vector2(0.0, 0.0), cb, b_pp, Vector2(wx, 0.0), cb, b_pn, Vector2(wx, wz), cb, b_nn, Vector2(0.0, wz), cb, -ny)


static func add_solid_aabb(
	st: SurfaceTool,
	min_pt: Vector3,
	max_pt: Vector3,
	uv_scale: float = 1.0,
	ao_bot: float = 0.78,
	ao_top: float = 0.98
) -> void:
	if st == null or not min_pt.is_finite() or not max_pt.is_finite():
		return
	var lo := Vector3(minf(min_pt.x, max_pt.x), minf(min_pt.y, max_pt.y), minf(min_pt.z, max_pt.z))
	var hi := Vector3(maxf(min_pt.x, max_pt.x), maxf(min_pt.y, max_pt.y), maxf(min_pt.z, max_pt.z))
	var sz: Vector3 = hi - lo
	if sz.x <= _EPS or sz.y <= _EPS or sz.z <= _EPS:
		return
	var s: float = uv_scale if (is_finite(uv_scale) and absf(uv_scale) > _EPS) else 1.0
	var cb: Color = ArchPrimitivesScript.encode_vcolor(ao_bot, 0.02, 0.0, 0.0)
	var ct: Color = ArchPrimitivesScript.encode_vcolor(ao_top, 0.0, 0.0, 0.0)

	var b_nn := Vector3(lo.x, lo.y, lo.z)
	var b_pn := Vector3(hi.x, lo.y, lo.z)
	var b_pp := Vector3(hi.x, lo.y, hi.z)
	var b_np := Vector3(lo.x, lo.y, hi.z)

	var t_nn := Vector3(lo.x, hi.y, lo.z)
	var t_pn := Vector3(hi.x, hi.y, lo.z)
	var t_pp := Vector3(hi.x, hi.y, hi.z)
	var t_np := Vector3(lo.x, hi.y, hi.z)

	# World-continuous planar UVs so adjacent decomposed wall segments tile seamlessly!
	emit_quad_facing_uv(st, b_np, Vector2(lo.x * s, lo.y * s), cb, b_pp, Vector2(hi.x * s, lo.y * s), cb, t_pp, Vector2(hi.x * s, hi.y * s), ct, t_np, Vector2(lo.x * s, hi.y * s), ct, Vector3.BACK)
	emit_quad_facing_uv(st, b_pn, Vector2(hi.x * s, lo.y * s), cb, b_nn, Vector2(lo.x * s, lo.y * s), cb, t_nn, Vector2(lo.x * s, hi.y * s), ct, t_pn, Vector2(hi.x * s, hi.y * s), ct, Vector3.FORWARD)
	emit_quad_facing_uv(st, b_pp, Vector2(hi.z * s, lo.y * s), cb, b_pn, Vector2(lo.z * s, lo.y * s), cb, t_pn, Vector2(lo.z * s, hi.y * s), ct, t_pp, Vector2(hi.z * s, hi.y * s), ct, Vector3.RIGHT)
	emit_quad_facing_uv(st, b_nn, Vector2(lo.z * s, lo.y * s), cb, b_np, Vector2(hi.z * s, lo.y * s), cb, t_np, Vector2(hi.z * s, hi.y * s), ct, t_nn, Vector2(lo.z * s, hi.y * s), ct, Vector3.LEFT)
	emit_quad_facing_uv(st, t_nn, Vector2(lo.x * s, lo.z * s), ct, t_pn, Vector2(hi.x * s, lo.z * s), ct, t_pp, Vector2(hi.x * s, hi.z * s), ct, t_np, Vector2(lo.x * s, hi.z * s), ct, Vector3.UP)
	emit_quad_facing_uv(st, b_np, Vector2(lo.x * s, hi.z * s), cb, b_pp, Vector2(hi.x * s, hi.z * s), cb, b_pn, Vector2(hi.x * s, lo.z * s), cb, b_nn, Vector2(lo.x * s, lo.z * s), cb, Vector3.DOWN)


static func ensure_static_body(
	col_parent: Node3D,
	body_name: String = "InteriorStaticBody"
) -> StaticBody3D:
	if not is_instance_valid(col_parent) or not (col_parent is Node3D):
		return null
	if col_parent is StaticBody3D:
		var direct_body: StaticBody3D = col_parent as StaticBody3D
		PhysicsLayersScript.configure_static(direct_body)
		return direct_body

	var safe_name: String = _sanitize_node_token(body_name, "InteriorStaticBody")
	var existing: Node = col_parent.get_node_or_null(NodePath(safe_name))
	if is_instance_valid(existing) and existing is StaticBody3D:
		var reused: StaticBody3D = existing as StaticBody3D
		PhysicsLayersScript.configure_static(reused)
		return reused

	var body := StaticBody3D.new()
	body.name = safe_name
	PhysicsLayersScript.configure_static(body)
	col_parent.add_child(body)
	return body


static func add_static_box_collider(
	col_parent: Node3D,
	col_name: String,
	center: Vector3,
	size: Vector3,
	basis: Basis = Basis.IDENTITY
) -> StaticBody3D:
	var body: StaticBody3D = ensure_static_body(col_parent)
	if body == null:
		return null
	if not center.is_finite() or not size.is_finite():
		return body

	var sx: float = maxf(absf(size.x) * (basis.x.length() if basis.is_finite() else 1.0), 0.01)
	var sy: float = maxf(absf(size.y) * (basis.y.length() if basis.is_finite() else 1.0), 0.01)
	var sz: float = maxf(absf(size.z) * (basis.z.length() if basis.is_finite() else 1.0), 0.01)

	var ortho_basis := Basis.IDENTITY
	if basis.is_finite() and absf(basis.determinant()) > _AREA_EPS:
		ortho_basis = basis.orthonormalized()
		if ortho_basis.determinant() < 0.0:
			ortho_basis.x = -ortho_basis.x

	var box := BoxShape3D.new()
	box.size = Vector3(sx, sy, sz)

	var shape_node := CollisionShape3D.new()
	shape_node.name = _sanitize_node_token(col_name, "ColBox")
	shape_node.shape = box
	shape_node.transform = Transform3D(ortho_basis, center)
	body.add_child(shape_node)
	return body


static func add_static_aabb_collider(
	col_parent: Node3D,
	col_name: String,
	min_pt: Vector3,
	max_pt: Vector3
) -> CollisionShape3D:
	var body: StaticBody3D = ensure_static_body(col_parent)
	if body == null or not min_pt.is_finite() or not max_pt.is_finite():
		return null

	var lo := Vector3(minf(min_pt.x, max_pt.x), minf(min_pt.y, max_pt.y), minf(min_pt.z, max_pt.z))
	var hi := Vector3(maxf(min_pt.x, max_pt.x), maxf(min_pt.y, max_pt.y), maxf(min_pt.z, max_pt.z))
	var sz: Vector3 = hi - lo
	if sz.x <= _EPS or sz.y <= _EPS or sz.z <= _EPS:
		return null

	var box := BoxShape3D.new()
	box.size = Vector3(maxf(sz.x, 0.01), maxf(sz.y, 0.01), maxf(sz.z, 0.01))

	var shape_node := CollisionShape3D.new()
	shape_node.name = _sanitize_node_token(col_name, "ColAABB")
	shape_node.shape = box
	shape_node.position = 0.5 * (lo + hi)
	body.add_child(shape_node)
	return shape_node


static func add_static_convex_ramp_collider(
	col_parent: Node3D,
	col_name: String,
	bottom_center: Vector3,
	run_dir_horiz: Vector3,
	width: float,
	total_run: float,
	total_rise: float,
	slab_depth: float = 0.30
) -> CollisionShape3D:
	var body: StaticBody3D = ensure_static_body(col_parent)
	if body == null or not bottom_center.is_finite():
		return null

	var fwd_raw := Vector3(run_dir_horiz.x, 0.0, run_dir_horiz.z)
	if not fwd_raw.is_finite() or fwd_raw.length_squared() <= _AREA_EPS:
		fwd_raw = Vector3.FORWARD
	var fwd: Vector3 = fwd_raw.normalized()
	var right: Vector3 = Vector3.UP.cross(fwd).normalized()

	var safe_rise: float = total_rise if is_finite(total_rise) else 0.0
	var min_run_for_30_deg: float = absf(safe_rise) / tan(deg_to_rad(30.0))
	var safe_run: float = maxf(maxf(total_run if is_finite(total_run) else 1.0, min_run_for_30_deg), 0.25)
	var half_w: float = maxf(absf(width) if is_finite(width) else 1.0, 0.20) * 0.5
	var d: float = maxf(absf(slab_depth) if is_finite(slab_depth) else 0.30, 0.12)

	var pts := PackedVector3Array([
		right * (-half_w),
		right * half_w,
		right * (-half_w) + Vector3(0.0, -d, 0.0),
		right * half_w + Vector3(0.0, -d, 0.0),
		fwd * safe_run + right * (-half_w) + Vector3(0.0, safe_rise, 0.0),
		fwd * safe_run + right * half_w + Vector3(0.0, safe_rise, 0.0),
		fwd * safe_run + right * (-half_w) + Vector3(0.0, safe_rise - d, 0.0),
		fwd * safe_run + right * half_w + Vector3(0.0, safe_rise - d, 0.0),
	])

	var hull := ConvexPolygonShape3D.new()
	hull.points = pts

	var shape_node := CollisionShape3D.new()
	shape_node.name = _sanitize_node_token(col_name, "ColRamp")
	shape_node.shape = hull
	shape_node.position = bottom_center
	body.add_child(shape_node)
	return shape_node


# ==============================================================================
# 4. Exact 2D Rectangle-Minus-Holes Decomposition & High-Level Builders
# ==============================================================================

static func _subtract_single_rect_2d(base: Rect2, hole: Rect2) -> Array[Rect2]:
	var b_x0: float = base.position.x
	var b_y0: float = base.position.y
	var b_x1: float = b_x0 + base.size.x
	var b_y1: float = b_y0 + base.size.y

	var h_x0: float = maxf(b_x0, hole.position.x)
	var h_y0: float = maxf(b_y0, hole.position.y)
	var h_x1: float = minf(b_x1, hole.position.x + hole.size.x)
	var h_y1: float = minf(b_y1, hole.position.y + hole.size.y)

	if (h_x1 - h_x0) <= _EPS or (h_y1 - h_y0) <= _EPS:
		return [base]

	var pieces: Array[Rect2] = []
	# Bottom band (y in [b_y0, h_y0], full X)
	if (h_y0 - b_y0) > _EPS:
		pieces.append(Rect2(b_x0, b_y0, b_x1 - b_x0, h_y0 - b_y0))
	# Top band (y in [h_y1, b_y1], full X)
	if (b_y1 - h_y1) > _EPS:
		pieces.append(Rect2(b_x0, h_y1, b_x1 - b_x0, b_y1 - h_y1))
	# Left middle band (x in [b_x0, h_x0], y in [h_y0, h_y1])
	if (h_x0 - b_x0) > _EPS:
		pieces.append(Rect2(b_x0, h_y0, h_x0 - b_x0, h_y1 - h_y0))
	# Right middle band (x in [h_x1, b_x1], y in [h_y0, h_y1])
	if (b_x1 - h_x1) > _EPS:
		pieces.append(Rect2(h_x1, h_y0, b_x1 - h_x1, h_y1 - h_y0))
	return pieces


static func _subtract_rects_2d(outer: Rect2, holes: Array[Rect2]) -> Array[Rect2]:
	if outer.size.x <= _EPS or outer.size.y <= _EPS:
		return []
	var current: Array[Rect2] = [outer]
	for hole: Rect2 in holes:
		if hole.size.x <= _EPS or hole.size.y <= _EPS:
			continue
		var next_list: Array[Rect2] = []
		for r: Rect2 in current:
			var sub_pieces: Array[Rect2] = _subtract_single_rect_2d(r, hole)
			for sp: Rect2 in sub_pieces:
				next_list.append(sp)
		current = next_list
		if current.is_empty():
			break
	return current


static func _subtract_intervals_1d(u_min: float, u_max: float, gaps: Array[Vector2]) -> Array[Vector2]:
	if (u_max - u_min) <= _EPS:
		return []
	var segs: Array[Vector2] = [Vector2(u_min, u_max)]
	for g: Vector2 in gaps:
		var g0: float = minf(g.x, g.y)
		var g1: float = maxf(g.x, g.y)
		if (g1 - g0) <= _EPS:
			continue
		var next_segs: Array[Vector2] = []
		for seg: Vector2 in segs:
			var s0: float = seg.x
			var s1: float = seg.y
			if g1 <= s0 + _EPS or g0 >= s1 - _EPS:
				next_segs.append(seg)
			else:
				if (g0 - s0) > _EPS:
					next_segs.append(Vector2(s0, g0))
				if (s1 - g1) > _EPS:
					next_segs.append(Vector2(g1, s1))
		segs = next_segs
		if segs.is_empty():
			break
	return segs


static func _emit_void_rim_fascia(
	st_trim: SurfaceTool,
	outer_rect: Rect2,
	void_rect: Rect2,
	y_bot: float,
	y_top: float
) -> void:
	if st_trim == null or (y_top - y_bot) <= _EPS:
		return
	var ox0: float = outer_rect.position.x
	var oz0: float = outer_rect.position.y
	var ox1: float = ox0 + outer_rect.size.x
	var oz1: float = oz0 + outer_rect.size.y

	var vx0: float = maxf(ox0, void_rect.position.x)
	var vz0: float = maxf(oz0, void_rect.position.y)
	var vx1: float = minf(ox1, void_rect.position.x + void_rect.size.x)
	var vz1: float = minf(oz1, void_rect.position.y + void_rect.size.y)
	if (vx1 - vx0) <= _EPS or (vz1 - vz0) <= _EPS:
		return

	var vc: Color = ArchPrimitivesScript.encode_vcolor(0.86, 0.02, 0.0, 0.2)
	# North rim of void (at z = vz0, faces +Z into void)
	if vz0 > oz0 + _EPS:
		emit_quad_facing(
			st_trim,
			Vector3(vx0, y_bot, vz0),
			Vector3(vx1, y_bot, vz0),
			Vector3(vx1, y_top, vz0),
			Vector3(vx0, y_top, vz0),
			Vector3.BACK,
			1.0,
			vc
		)
	# South rim of void (at z = vz1, faces -Z into void)
	if vz1 < oz1 - _EPS:
		emit_quad_facing(
			st_trim,
			Vector3(vx1, y_bot, vz1),
			Vector3(vx0, y_bot, vz1),
			Vector3(vx0, y_top, vz1),
			Vector3(vx1, y_top, vz1),
			Vector3.FORWARD,
			1.0,
			vc
		)
	# West rim of void (at x = vx0, faces +X into void)
	if vx0 > ox0 + _EPS:
		emit_quad_facing(
			st_trim,
			Vector3(vx0, y_bot, vz1),
			Vector3(vx0, y_bot, vz0),
			Vector3(vx0, y_top, vz0),
			Vector3(vx0, y_top, vz1),
			Vector3.RIGHT,
			1.0,
			vc
		)
	# East rim of void (at x = vx1, faces -X into void)
	if vx1 < ox1 - _EPS:
		emit_quad_facing(
			st_trim,
			Vector3(vx1, y_bot, vz0),
			Vector3(vx1, y_bot, vz1),
			Vector3(vx1, y_top, vz1),
			Vector3(vx1, y_top, vz0),
			Vector3.LEFT,
			1.0,
			vc
		)


static func _add_window_casing_and_sill(
	buckets: SurfaceBucketSet,
	center_bottom: Vector3,
	wall_normal: Vector3,
	opening_w: float,
	opening_h: float,
	wall_thickness: float,
	reveal_mat: Material
) -> void:
	if buckets == null or opening_w <= _EPS or opening_h <= _EPS:
		return
	var n_horiz := Vector3(wall_normal.x, 0.0, wall_normal.z)
	if n_horiz.length_squared() <= _AREA_EPS:
		n_horiz = Vector3.BACK
	n_horiz = n_horiz.normalized()
	var right: Vector3 = Vector3.UP.cross(n_horiz).normalized()
	var frame_basis := Basis(right, Vector3.UP, n_horiz)

	var st_trim: SurfaceTool = buckets.bucket(
		BUCKET_STONE_TRIM,
		reveal_mat if reveal_mat != null else _mat_limestone_dry(&"trim")
	)
	var wt: float = maxf(wall_thickness, 0.10)
	var sill_h: float = 0.055
	var sill_d: float = wt + 0.08
	# Projecting limestone window sill below opening (y in [-sill_h, 0.0] so clear opening stays intact)
	add_solid_box(
		st_trim,
		center_bottom + Vector3(0.0, -sill_h * 0.5, 0.0),
		Vector3(opening_w + 0.16, sill_h, sill_d),
		1.0,
		frame_basis,
		0.84,
		0.96
	)
	# Header trim band above window opening
	var head_h: float = 0.07
	add_solid_box(
		st_trim,
		center_bottom + Vector3(0.0, opening_h + head_h * 0.5, 0.0),
		Vector3(opening_w + 0.16, head_h, wt + 0.04),
		1.0,
		frame_basis,
		0.86,
		0.98
	)


static func add_room_box_inward(
	buckets: SurfaceBucketSet,
	col_parent: Node3D,
	room_name: String,
	interior_aabb: AABB,
	materials: Dictionary = {},
	openings: Array = [],
	options: Dictionary = {}
) -> Dictionary:
	var portals_map: Dictionary = {}
	var safe_room: String = _sanitize_node_token(room_name, "Room")
	if buckets == null:
		return {
			"room_name": safe_room,
			"interior_aabb": interior_aabb,
			"portals": portals_map,
			"wall_segments": 0,
		}

	var pos: Vector3 = interior_aabb.position
	var sz: Vector3 = interior_aabb.size
	if not pos.is_finite() or not sz.is_finite() or sz.x <= _EPS or sz.y <= _EPS or sz.z <= _EPS:
		return {
			"room_name": safe_room,
			"interior_aabb": interior_aabb,
			"portals": portals_map,
			"wall_segments": 0,
		}

	var x0: float = pos.x
	var y0: float = pos.y
	var z0: float = pos.z
	var x1: float = x0 + sz.x
	var y1: float = y0 + sz.y
	var z1: float = z0 + sz.z

	var wall_t: float = maxf(float(options.get("wall_thickness", WALL_THICKNESS_DEFAULT)), 0.08)
	var slab_t: float = maxf(float(options.get("slab_thickness", SLAB_THICKNESS_DEFAULT)), 0.08)
	var build_baseboards: bool = bool(options.get("baseboards", true))
	var sockets_parent: Node3D = options.get("sockets_parent", null) as Node3D

	var omit_set: Dictionary = {}
	var omit_raw: Variant = options.get("omit_faces", [])
	if omit_raw is Array:
		for f_var: Variant in (omit_raw as Array):
			omit_set[str(f_var).strip_edges().to_lower()] = true

	var wall_mat_default: Material = materials.get("wall", null) as Material
	if wall_mat_default == null:
		wall_mat_default = _mat_plaster(&"warm_cream")
	var floor_mat: Material = materials.get("floor", null) as Material
	if floor_mat == null:
		floor_mat = _mat_terrazzo()
	var ceiling_mat: Material = materials.get("ceiling", null) as Material
	if ceiling_mat == null:
		ceiling_mat = _mat_ceiling()
	var reveal_mat: Material = materials.get("reveal", null) as Material
	if reveal_mat == null:
		reveal_mat = _mat_limestone_dry(&"trim")
	var baseboard_mat: Material = materials.get("baseboard", null) as Material
	if baseboard_mat == null:
		baseboard_mat = _mat_dark_metal()

	var floor_rect := Rect2(x0, z0, sz.x, sz.z)

	# 1. Floor slab (+Y CW inward normal) & floor voids
	if not omit_set.has("floor"):
		var f_holes: Array[Rect2] = []
		var fv_raw: Variant = options.get("floor_voids", [])
		if fv_raw is Array:
			for v_var: Variant in (fv_raw as Array):
				if v_var is Rect2:
					f_holes.append(v_var as Rect2)

		var f_pieces: Array[Rect2] = _subtract_rects_2d(floor_rect, f_holes)
		var st_floor: SurfaceTool = buckets.bucket(BUCKET_FLOORS, floor_mat)
		var vc_floor: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.0)
		var f_idx: int = 0
		for fp: Rect2 in f_pieces:
			var fx0: float = fp.position.x
			var fz0: float = fp.position.y
			var fx1: float = fx0 + fp.size.x
			var fz1: float = fz0 + fp.size.y
			emit_quad_facing(
				st_floor,
				Vector3(fx0, y0, fz0),
				Vector3(fx1, y0, fz0),
				Vector3(fx1, y0, fz1),
				Vector3(fx0, y0, fz1),
				Vector3.UP,
				1.0,
				vc_floor
			)
			add_static_aabb_collider(
				col_parent,
				"%s_Floor_%d" % [safe_room, f_idx],
				Vector3(fx0, y0 - slab_t, fz0),
				Vector3(fx1, y0, fz1)
			)
			f_idx += 1

		if not f_holes.is_empty():
			var st_f_trim: SurfaceTool = buckets.bucket(BUCKET_STONE_TRIM, reveal_mat)
			for fh: Rect2 in f_holes:
				_emit_void_rim_fascia(st_f_trim, floor_rect, fh, y0 - slab_t, y0)

	# 2. Ceiling slab (-Y CW inward normal) & ceiling voids
	if not omit_set.has("ceiling"):
		var c_holes: Array[Rect2] = []
		var cv_raw: Variant = options.get("ceiling_voids", [])
		if cv_raw is Array:
			for v_var: Variant in (cv_raw as Array):
				if v_var is Rect2:
					c_holes.append(v_var as Rect2)

		var c_pieces: Array[Rect2] = _subtract_rects_2d(floor_rect, c_holes)
		var st_ceil: SurfaceTool = buckets.bucket(BUCKET_CEILINGS, ceiling_mat)
		var vc_ceil: Color = ArchPrimitivesScript.encode_vcolor(0.94, 0.0, 0.0, 0.0)
		var c_idx: int = 0
		for cp: Rect2 in c_pieces:
			var cx0: float = cp.position.x
			var cz0: float = cp.position.y
			var cx1: float = cx0 + cp.size.x
			var cz1: float = cz0 + cp.size.y
			emit_quad_facing(
				st_ceil,
				Vector3(cx0, y1, cz1),
				Vector3(cx1, y1, cz1),
				Vector3(cx1, y1, cz0),
				Vector3(cx0, y1, cz0),
				Vector3.DOWN,
				1.0,
				vc_ceil
			)
			add_static_aabb_collider(
				col_parent,
				"%s_Ceiling_%d" % [safe_room, c_idx],
				Vector3(cx0, y1, cz0),
				Vector3(cx1, y1 + slab_t, cz1)
			)
			c_idx += 1

		if not c_holes.is_empty():
			var st_c_trim: SurfaceTool = buckets.bucket(BUCKET_STONE_TRIM, reveal_mat)
			for ch: Rect2 in c_holes:
				_emit_void_rim_fascia(st_c_trim, floor_rect, ch, y1, y1 + slab_t)

	# 3. Four perimeter walls (`north` -Z, `south` +Z, `west` -X, `east` +X)
	var has_west: bool = not omit_set.has("west")
	var has_east: bool = not omit_set.has("east")
	var total_wall_segs: int = 0

	var wall_defs: Array[Dictionary] = [
		{
			"id": "north",
			"mat_key": "north_wall",
			"along_x": true,
			"u_wall_min": x0 - (wall_t if has_west else 0.0),
			"u_wall_max": x1 + (wall_t if has_east else 0.0),
			"u_clear_min": x0,
			"u_clear_max": x1,
			"fixed_lo": z0 - wall_t,
			"fixed_hi": z0,
			"inward_normal": Vector3.BACK,
			"inner_plane": z0,
		},
		{
			"id": "south",
			"mat_key": "south_wall",
			"along_x": true,
			"u_wall_min": x0 - (wall_t if has_west else 0.0),
			"u_wall_max": x1 + (wall_t if has_east else 0.0),
			"u_clear_min": x0,
			"u_clear_max": x1,
			"fixed_lo": z1,
			"fixed_hi": z1 + wall_t,
			"inward_normal": Vector3.FORWARD,
			"inner_plane": z1,
		},
		{
			"id": "west",
			"mat_key": "west_wall",
			"along_x": false,
			"u_wall_min": z0,
			"u_wall_max": z1,
			"u_clear_min": z0,
			"u_clear_max": z1,
			"fixed_lo": x0 - wall_t,
			"fixed_hi": x0,
			"inward_normal": Vector3.RIGHT,
			"inner_plane": x0,
		},
		{
			"id": "east",
			"mat_key": "east_wall",
			"along_x": false,
			"u_wall_min": z0,
			"u_wall_max": z1,
			"u_clear_min": z0,
			"u_clear_max": z1,
			"fixed_lo": x1,
			"fixed_hi": x1 + wall_t,
			"inward_normal": Vector3.LEFT,
			"inner_plane": x1,
		},
	]

	for wdef: Dictionary in wall_defs:
		var wid: String = str(wdef["id"])
		if omit_set.has(wid):
			continue

		var along_x: bool = bool(wdef["along_x"])
		var u_w_min: float = float(wdef["u_wall_min"])
		var u_w_max: float = float(wdef["u_wall_max"])
		var u_c_min: float = float(wdef["u_clear_min"])
		var u_c_max: float = float(wdef["u_clear_max"])
		var u_mid: float = 0.5 * (u_c_min + u_c_max)
		var fixed_lo: float = float(wdef["fixed_lo"])
		var fixed_hi: float = float(wdef["fixed_hi"])
		var fixed_mid: float = 0.5 * (fixed_lo + fixed_hi)
		var inward_n: Vector3 = wdef["inward_normal"] as Vector3
		var inner_plane: float = float(wdef["inner_plane"])

		var mat_override_key: String = str(wdef["mat_key"])
		var w_mat: Material = materials.get(mat_override_key, null) as Material
		if w_mat == null:
			w_mat = wall_mat_default

		var w_holes: Array[Rect2] = []
		var floor_door_gaps: Array[Vector2] = []
		var resolved_openings: Array[Dictionary] = []

		for op_var: Variant in openings:
			if not (op_var is Dictionary):
				continue
			var op: Dictionary = op_var as Dictionary
			var op_wall: String = str(op.get("wall", op.get("face", ""))).strip_edges().to_lower()
			if op_wall != wid:
				continue

			var sill_rel: float = maxf(float(op.get("sill_y", 0.0)), 0.0)
			var is_door: bool = sill_rel <= 0.05
			var req_w: float = float(op.get("width", MIN_DOOR_WIDTH))
			var req_h: float = float(op.get("height", MIN_DOOR_HEIGHT))
			if is_door:
				req_w = maxf(req_w, MIN_DOOR_WIDTH)
				req_h = maxf(req_h, MIN_DOOR_HEIGHT)
			else:
				req_w = maxf(req_w, 0.40)
				req_h = maxf(req_h, 0.40)

			var clear_span: float = u_c_max - u_c_min
			var eff_w: float = minf(req_w, clear_span) if clear_span < req_w else req_w
			var eff_h: float = minf(req_h, maxf(sz.y - sill_rel, 0.20))

			var u_center: float = u_mid
			var use_rel: bool = bool(op.get("relative", false))
			if op.has("center") and not use_rel:
				u_center = float(op.get("center", u_mid))
			elif op.has("offset"):
				u_center = u_mid + float(op.get("offset", 0.0))
			elif op.has("center"):
				u_center = u_mid + float(op.get("center", 0.0))

			if clear_span >= eff_w:
				u_center = clampf(u_center, u_c_min + eff_w * 0.5, u_c_max - eff_w * 0.5)

			var op_u0: float = u_center - eff_w * 0.5
			var op_y0: float = y0 + sill_rel
			w_holes.append(Rect2(op_u0, op_y0, eff_w, eff_h))
			if sill_rel <= 0.14:
				floor_door_gaps.append(Vector2(op_u0 - 0.10, op_u0 + eff_w + 0.10))

			resolved_openings.append({
				"u_center": u_center,
				"op_y0": op_y0,
				"eff_w": eff_w,
				"eff_h": eff_h,
				"is_door": is_door,
				"frame": bool(op.get("frame", true)),
				"boilerkey": bool(op.get("boilerkey_door", op.get("for_boilerkey_door", op.get("boilerkey", false)))),
				"portal_id": StringName(str(op.get("portal_id", ""))),
				"op_sockets_parent": op.get("sockets_parent", sockets_parent) as Node3D,
			})

		var wall_rect := Rect2(u_w_min, y0, u_w_max - u_w_min, sz.y)
		var wall_pieces: Array[Rect2] = _subtract_rects_2d(wall_rect, w_holes)
		var st_wall: SurfaceTool = buckets.bucket(BUCKET_WALLS_PLASTER, w_mat)
		var seg_idx: int = 0

		for wp: Rect2 in wall_pieces:
			var wu0: float = wp.position.x
			var wy0: float = wp.position.y
			var wu1: float = wu0 + wp.size.x
			var wy1: float = wy0 + wp.size.y
			var min_p: Vector3
			var max_p: Vector3
			if along_x:
				min_p = Vector3(wu0, wy0, fixed_lo)
				max_p = Vector3(wu1, wy1, fixed_hi)
			else:
				min_p = Vector3(fixed_lo, wy0, wu0)
				max_p = Vector3(fixed_hi, wy1, wu1)

			add_solid_aabb(st_wall, min_p, max_p, 1.0, 0.78, 0.98)
			add_static_aabb_collider(col_parent, "%s_%s_%d" % [safe_room, wid, seg_idx], min_p, max_p)
			seg_idx += 1
			total_wall_segs += 1

		# Baseboard trim along clear interior wall face (visual only, zero snag collider)
		if build_baseboards:
			var bb_segs: Array[Vector2] = _subtract_intervals_1d(u_c_min, u_c_max, floor_door_gaps)
			if not bb_segs.is_empty():
				var st_bb: SurfaceTool = buckets.bucket(BUCKET_METAL_BRONZE, baseboard_mat)
				var bb_h: float = 0.12
				var bb_d: float = 0.016
				for bseg: Vector2 in bb_segs:
					var bu0: float = bseg.x
					var bu1: float = bseg.y
					if along_x:
						var z_bb_lo: float = inner_plane if inward_n.z > 0.0 else (inner_plane - bb_d)
						var z_bb_hi: float = (inner_plane + bb_d) if inward_n.z > 0.0 else inner_plane
						add_solid_aabb(st_bb, Vector3(bu0, y0, z_bb_lo), Vector3(bu1, y0 + bb_h, z_bb_hi), 1.0, 0.70, 0.90)
					else:
						var x_bb_lo: float = inner_plane if inward_n.x > 0.0 else (inner_plane - bb_d)
						var x_bb_hi: float = (inner_plane + bb_d) if inward_n.x > 0.0 else inner_plane
						add_solid_aabb(st_bb, Vector3(x_bb_lo, y0, bu0), Vector3(x_bb_hi, y0 + bb_h, bu1), 1.0, 0.70, 0.90)

		# Portal frames, BoilerKey pockets/sidelights, window sills, and Marker3D sockets
		for rop: Dictionary in resolved_openings:
			var uc: float = float(rop["u_center"])
			var oy0: float = float(rop["op_y0"])
			var ew: float = float(rop["eff_w"])
			var eh: float = float(rop["eff_h"])
			var is_door_op: bool = bool(rop["is_door"])
			var want_frame: bool = bool(rop["frame"])
			var is_bk: bool = bool(rop["boilerkey"])
			var pid: StringName = rop["portal_id"] as StringName
			var sp_node: Node3D = rop["op_sockets_parent"] as Node3D

			var cb_pos: Vector3 = Vector3(uc, oy0, fixed_mid) if along_x else Vector3(fixed_mid, oy0, uc)
			if is_door_op and (want_frame or is_bk or pid != &""):
				var marker: Marker3D = add_portal_frame_and_reveals(
					buckets,
					col_parent,
					sp_node,
					cb_pos,
					inward_n,
					ew,
					eh,
					wall_t,
					is_bk,
					pid
				)
				if marker != null and pid != &"":
					portals_map[pid] = marker
			elif not is_door_op and want_frame:
				_add_window_casing_and_sill(buckets, cb_pos, inward_n, ew, eh, wall_t, reveal_mat)

	return {
		"room_name": safe_room,
		"interior_aabb": interior_aabb,
		"portals": portals_map,
		"wall_segments": total_wall_segs,
	}


static func add_partition_wall(
	buckets: SurfaceBucketSet,
	col_parent: Node3D,
	wall_name: String,
	axis: StringName,
	fixed_coord: float,
	span_min: float,
	span_max: float,
	y_bottom: float,
	height: float,
	wall_mat: Material = null,
	openings: Array = [],
	wall_thickness: float = 0.45
) -> void:
	if buckets == null or height <= _EPS:
		return
	var u_min: float = minf(span_min, span_max)
	var u_max: float = maxf(span_min, span_max)
	var u_len: float = u_max - u_min
	if u_len <= _EPS:
		return

	var safe_wall: String = _sanitize_node_token(wall_name, "PartitionWall")
	var along_x: bool = String(axis).strip_edges().to_lower() != "z"
	var wt: float = maxf(wall_thickness, 0.08)
	var half_t: float = wt * 0.5
	var fixed_lo: float = fixed_coord - half_t
	var fixed_hi: float = fixed_coord + half_t
	var u_mid: float = 0.5 * (u_min + u_max)
	var wall_normal: Vector3 = Vector3.BACK if along_x else Vector3.RIGHT

	var resolved_mat: Material = wall_mat if wall_mat != null else _mat_plaster(&"warm_cream")

	var holes: Array[Rect2] = []
	var resolved_ops: Array[Dictionary] = []

	for op_var: Variant in openings:
		if not (op_var is Dictionary):
			continue
		var op: Dictionary = op_var as Dictionary
		var sill_rel: float = maxf(float(op.get("sill_y", 0.0)), 0.0)
		var is_door: bool = sill_rel <= 0.05
		var req_w: float = float(op.get("width", MIN_DOOR_WIDTH))
		var req_h: float = float(op.get("height", MIN_DOOR_HEIGHT))
		if is_door:
			req_w = maxf(req_w, MIN_DOOR_WIDTH)
			req_h = maxf(req_h, MIN_DOOR_HEIGHT)
		else:
			req_w = maxf(req_w, 0.40)
			req_h = maxf(req_h, 0.40)

		var eff_w: float = minf(req_w, u_len) if u_len < req_w else req_w
		var eff_h: float = minf(req_h, maxf(height - sill_rel, 0.20))

		var u_center: float = u_mid
		var use_rel: bool = bool(op.get("relative", false))
		if op.has("center") and not use_rel:
			u_center = float(op.get("center", u_mid))
		elif op.has("offset"):
			u_center = u_mid + float(op.get("offset", 0.0))
		elif op.has("center"):
			u_center = u_mid + float(op.get("center", 0.0))

		if u_len >= eff_w:
			u_center = clampf(u_center, u_min + eff_w * 0.5, u_max - eff_w * 0.5)

		var op_u0: float = u_center - eff_w * 0.5
		var op_y0: float = y_bottom + sill_rel
		holes.append(Rect2(op_u0, op_y0, eff_w, eff_h))

		var op_norm: Vector3 = wall_normal
		var custom_n_var: Variant = op.get("normal", null)
		if custom_n_var is Vector3:
			var cn: Vector3 = custom_n_var as Vector3
			if cn.length_squared() > _AREA_EPS:
				op_norm = cn

		resolved_ops.append({
			"u_center": u_center,
			"op_y0": op_y0,
			"eff_w": eff_w,
			"eff_h": eff_h,
			"is_door": is_door,
			"frame": bool(op.get("frame", true)),
			"boilerkey": bool(op.get("boilerkey_door", op.get("for_boilerkey_door", op.get("boilerkey", false)))),
			"portal_id": StringName(str(op.get("portal_id", ""))),
			"sockets_parent": op.get("sockets_parent", null) as Node3D,
			"normal": op_norm,
		})

	var pieces: Array[Rect2] = _subtract_rects_2d(Rect2(u_min, y_bottom, u_len, height), holes)
	var st_wall: SurfaceTool = buckets.bucket(BUCKET_WALLS_PLASTER, resolved_mat)
	var idx: int = 0
	for p: Rect2 in pieces:
		var pu0: float = p.position.x
		var py0: float = p.position.y
		var pu1: float = pu0 + p.size.x
		var py1: float = py0 + p.size.y
		var min_p: Vector3 = Vector3(pu0, py0, fixed_lo) if along_x else Vector3(fixed_lo, py0, pu0)
		var max_p: Vector3 = Vector3(pu1, py1, fixed_hi) if along_x else Vector3(fixed_hi, py1, pu1)
		add_solid_aabb(st_wall, min_p, max_p, 1.0, 0.78, 0.98)
		add_static_aabb_collider(col_parent, "%s_Seg_%d" % [safe_wall, idx], min_p, max_p)
		idx += 1

	for rop: Dictionary in resolved_ops:
		var uc: float = float(rop["u_center"])
		var oy0: float = float(rop["op_y0"])
		var ew: float = float(rop["eff_w"])
		var eh: float = float(rop["eff_h"])
		var cb_pos: Vector3 = Vector3(uc, oy0, fixed_coord) if along_x else Vector3(fixed_coord, oy0, uc)
		if bool(rop["is_door"]) and (bool(rop["frame"]) or bool(rop["boilerkey"]) or (rop["portal_id"] as StringName) != &""):
			add_portal_frame_and_reveals(
				buckets,
				col_parent,
				rop["sockets_parent"] as Node3D,
				cb_pos,
				rop["normal"] as Vector3,
				ew,
				eh,
				wt,
				bool(rop["boilerkey"]),
				rop["portal_id"] as StringName
			)
		elif not bool(rop["is_door"]) and bool(rop["frame"]):
			_add_window_casing_and_sill(
				buckets,
				cb_pos,
				rop["normal"] as Vector3,
				ew,
				eh,
				wt,
				_mat_limestone_dry(&"trim")
			)


static func add_portal_frame_and_reveals(
	buckets: SurfaceBucketSet,
	col_parent: Node3D,
	sockets_parent: Node3D,
	center_bottom: Vector3,
	wall_normal: Vector3,
	opening_width: float,
	opening_height: float,
	wall_thickness: float = 0.45,
	for_boilerkey_door: bool = false,
	portal_id: StringName = &""
) -> Marker3D:
	var n_horiz := Vector3(wall_normal.x, 0.0, wall_normal.z)
	if not n_horiz.is_finite() or n_horiz.length_squared() <= _AREA_EPS:
		n_horiz = Vector3.BACK
	n_horiz = n_horiz.normalized()
	var right: Vector3 = Vector3.UP.cross(n_horiz).normalized()
	var frame_basis := Basis(right, Vector3.UP, n_horiz)

	var w: float = maxf(opening_width if is_finite(opening_width) else MIN_DOOR_WIDTH, MIN_DOOR_WIDTH)
	var h: float = maxf(opening_height if is_finite(opening_height) else MIN_DOOR_HEIGHT, MIN_DOOR_HEIGHT)
	var wt: float = maxf(wall_thickness if is_finite(wall_thickness) else WALL_THICKNESS_DEFAULT, 0.12)
	var half_w: float = w * 0.5

	if buckets != null and center_bottom.is_finite():
		var st_trim: SurfaceTool = buckets.bucket(BUCKET_STONE_TRIM, _mat_limestone_dry(&"trim"))
		var st_metal: SurfaceTool = buckets.bucket(BUCKET_METAL_BRONZE, _mat_dark_metal())
		var st_bronze: SurfaceTool = buckets.bucket(BUCKET_METAL_BRONZE, _mat_bronze_gold())

		# Exterior/interior projecting architrave jamb & lintel casing OUTSIDE the clear [w x h] opening!
		var casing_w: float = 0.10
		var casing_d: float = wt + 0.045
		add_solid_box(
			st_trim,
			center_bottom + frame_basis * Vector3(-(half_w + casing_w * 0.5), h * 0.5, 0.0),
			Vector3(casing_w, h, casing_d),
			1.0,
			frame_basis,
			0.80,
			0.96
		)
		add_solid_box(
			st_trim,
			center_bottom + frame_basis * Vector3(half_w + casing_w * 0.5, h * 0.5, 0.0),
			Vector3(casing_w, h, casing_d),
			1.0,
			frame_basis,
			0.80,
			0.96
		)
		add_solid_box(
			st_trim,
			center_bottom + frame_basis * Vector3(0.0, h + casing_w * 0.6, 0.0),
			Vector3(w + 2.0 * casing_w, casing_w * 1.2, casing_d),
			1.0,
			frame_basis,
			0.88,
			0.98
		)

		# Beveled 25mm (0.025m) bronze/limestone floor threshold sill (visual ONLY -> zero capsule snag!)
		var vc_sill_b: Color = ArchPrimitivesScript.encode_vcolor(0.76, 0.04, 0.0, 0.1)
		var vc_sill_t: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.1)
		var pocket_span: float = BOILERKEY_POCKET_WIDTH if for_boilerkey_door else w
		ArchPrimitivesScript.add_tapered_prism(
			st_bronze,
			center_bottom,
			Vector2(pocket_span, wt + 0.05),
			Vector2(maxf(pocket_span - 0.04, 0.20), maxf(wt - 0.03, 0.08)),
			0.025,
			vc_sill_b,
			vc_sill_t,
			1.0,
			frame_basis
		)

		# Exact 2.80m x 3.00m BoilerKeyDoor pocket + zero-gap sidelight mullions & transom!
		if for_boilerkey_door:
			var half_bk: float = BOILERKEY_POCKET_WIDTH * 0.5 # 1.40m
			var bk_h: float = BOILERKEY_POCKET_HEIGHT         # 3.00m
			var st_glass: SurfaceTool = buckets.bucket(BUCKET_GLASS_EMISSIVE, _mat_glass(false))
			var col_tag: String = _sanitize_node_token(String(portal_id) if portal_id != &"" else "PortalBK", "PortalBK")

			# Left & right glazed sidelights when opening is wider than 2.80m
			var side_span: float = half_w - half_bk
			if side_span > 0.002:
				var mul_t: float = minf(0.06, side_span * 0.45)
				var frame_d: float = minf(wt * 0.72, 0.34)
				for side_sign: float in [-1.0, 1.0]:
					var u_inner: float = side_sign * half_bk
					var u_outer: float = side_sign * half_w
					var u_lo: float = minf(u_inner, u_outer)
					var u_hi: float = maxf(u_inner, u_outer)
					var u_mid_side: float = 0.5 * (u_lo + u_hi)

					# Vertical mullion post flush at u = ±1.40m (0.00mm air gap against BoilerKeyDoor!)
					var post_u: float = u_inner + side_sign * (mul_t * 0.5)
					add_solid_box(
						st_metal,
						center_bottom + frame_basis * Vector3(post_u, bk_h * 0.5, 0.0),
						Vector3(mul_t, bk_h, frame_d),
						1.0,
						frame_basis,
						0.78,
						0.96
					)
					# Bottom kickplate + top sidelight rail
					var rail_h: float = 0.10
					add_solid_box(
						st_metal,
						center_bottom + frame_basis * Vector3(u_mid_side, rail_h * 0.5, 0.0),
						Vector3(side_span, rail_h, frame_d * 0.90),
						1.0,
						frame_basis,
						0.74,
						0.90
					)
					add_solid_box(
						st_metal,
						center_bottom + frame_basis * Vector3(u_mid_side, bk_h - rail_h * 0.5, 0.0),
						Vector3(side_span, rail_h, frame_d * 0.90),
						1.0,
						frame_basis,
						0.86,
						0.96
					)
					# Glazed sidelight pane
					var pane_w: float = side_span - mul_t
					var pane_h: float = bk_h - 2.0 * rail_h
					if pane_w > 0.01 and pane_h > 0.01:
						var pane_u: float = u_inner + side_sign * (mul_t + pane_w * 0.5)
						add_solid_box(
							st_glass,
							center_bottom + frame_basis * Vector3(pane_u, rail_h + pane_h * 0.5, 0.0),
							Vector3(pane_w, pane_h, 0.028),
							1.0,
							frame_basis,
							0.92,
							0.98
						)
					# WORLD_STATIC collider for sidelight assembly:
					# Inner boundary strictly at u = ±1.400m; overlaps 0.01m outward into masonry pier,
					# 0.01m downward into floor (-0.01m), and 0.01m upward into transom/lintel (3.01m).
					var col_u_lo: float = minf(side_sign * half_bk, side_sign * (half_w + 0.01))
					var col_u_hi: float = maxf(side_sign * half_bk, side_sign * (half_w + 0.01))
					var col_u_w: float = col_u_hi - col_u_lo
					var col_u_mid: float = 0.5 * (col_u_lo + col_u_hi)
					var col_y_lo: float = -0.01
					var col_y_hi: float = bk_h + 0.01
					add_static_box_collider(
						col_parent,
						"%s_Sidelight_%s" % [col_tag, "R" if side_sign > 0.0 else "L"],
						center_bottom + frame_basis * Vector3(col_u_mid, 0.5 * (col_y_lo + col_y_hi), 0.0),
						Vector3(col_u_w, col_y_hi - col_y_lo, wt),
						frame_basis
					)

			# Overhead glazed transom when opening is taller than 3.00m
			var transom_h: float = h - bk_h
			if transom_h > 0.002:
				var bar_h: float = minf(0.08, transom_h)
				var frame_d_t: float = minf(wt * 0.72, 0.34)
				# Transom header bar flush at y = 3.00m
				add_solid_box(
					st_metal,
					center_bottom + frame_basis * Vector3(0.0, bk_h + bar_h * 0.5, 0.0),
					Vector3(w, bar_h, frame_d_t),
					1.0,
					frame_basis,
					0.84,
					0.96
				)
				var glass_th: float = transom_h - bar_h
				if glass_th > 0.015:
					add_solid_box(
						st_glass,
						center_bottom + frame_basis * Vector3(0.0, bk_h + bar_h + glass_th * 0.5, 0.0),
						Vector3(maxf(w - 0.08, 0.20), glass_th, 0.028),
						1.0,
						frame_basis,
						0.94,
						0.99
					)
				# Bottom boundary strictly at y = 3.000m; overlaps 0.01m outward into left/right piers
				# and 0.01m upward into masonry lintel (h + 0.01m).
				var col_t_h: float = transom_h + 0.01
				add_static_box_collider(
					col_parent,
					"%s_Transom" % col_tag,
					center_bottom + frame_basis * Vector3(0.0, bk_h + col_t_h * 0.5, 0.0),
					Vector3(w + 0.02, col_t_h, wt),
					frame_basis
				)

	# Only allocate Marker3D when sockets_parent is provided so callers ignoring return value never leak!
	if portal_id != &"" and is_instance_valid(sockets_parent) and sockets_parent is Node3D:
		var marker := Marker3D.new()
		marker.name = _sanitize_node_token(String(portal_id), "PortalSocket")
		marker.transform = Transform3D(frame_basis, center_bottom if center_bottom.is_finite() else Vector3.ZERO)
		sockets_parent.add_child(marker)
		return marker
	return null


static func _compute_offtree_transform(node: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while is_instance_valid(cur) and cur is Node3D:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _seal_boilerkey_door_pocket_blocker(door_node: Node) -> void:
	if not is_instance_valid(door_node):
		return
	var blocker_node: Node = door_node.get_node_or_null(
		"DoorVisualRoot/DoorLeafPivot/DoorBlockerBody/DoorBlockerShape"
	)
	if is_instance_valid(blocker_node) and blocker_node is CollisionShape3D:
		var cs: CollisionShape3D = blocker_node as CollisionShape3D
		var sealed_box: BoxShape3D = null
		if cs.shape is BoxShape3D:
			sealed_box = (cs.shape as BoxShape3D).duplicate() as BoxShape3D
		else:
			sealed_box = BoxShape3D.new()
		sealed_box.size = Vector3(2.82, 3.02, 0.28)
		cs.shape = sealed_box
		cs.position = Vector3(0.0, 1.50, 0.0)


static func mount_boilerkey_door(
	door_instance: Node3D,
	portal_marker: Marker3D,
	doors_parent: Node3D = null
) -> Node3D:
	if not is_instance_valid(door_instance) or not (door_instance is Node3D):
		return null

	if is_instance_valid(doors_parent) and doors_parent is Node3D and door_instance.get_parent() == null:
		doors_parent.add_child(door_instance)

	if is_instance_valid(portal_marker) and portal_marker is Marker3D:
		if door_instance.is_inside_tree() and portal_marker.is_inside_tree():
			door_instance.global_transform = portal_marker.global_transform
		else:
			var dp: Node = door_instance.get_parent()
			var mp: Node = portal_marker.get_parent()
			var dp_ok: bool = is_instance_valid(dp) and dp is Node3D
			var mp_ok: bool = is_instance_valid(mp) and mp is Node3D
			if dp_ok and mp_ok and dp != mp:
				var dp_xf: Transform3D = _compute_offtree_transform(dp as Node3D)
				var mk_xf: Transform3D = _compute_offtree_transform(portal_marker)
				door_instance.transform = dp_xf.affine_inverse() * mk_xf
			else:
				door_instance.transform = portal_marker.transform

	_seal_boilerkey_door_pocket_blocker(door_instance)
	return door_instance


static func _add_balustrade_segment(
	buckets: SurfaceBucketSet,
	col_parent: Node3D,
	seg_name: String,
	p_start: Vector3,
	p_end: Vector3,
	rail_height: float = 1.10
) -> void:
	var chord: Vector3 = p_end - p_start
	chord.y = 0.0
	var seg_len: float = chord.length()
	if seg_len <= 0.08 or buckets == null:
		return

	var dir: Vector3 = chord / seg_len
	var side_n: Vector3 = dir.cross(Vector3.UP).normalized()
	var seg_basis := Basis(dir, Vector3.UP, side_n)
	var mid_base: Vector3 = 0.5 * (p_start + p_end)

	var st_metal: SurfaceTool = buckets.bucket(BUCKET_METAL_BRONZE, _mat_dark_metal())
	var st_bronze: SurfaceTool = buckets.bucket(BUCKET_METAL_BRONZE, _mat_bronze_gold())
	var st_glass: SurfaceTool = buckets.bucket(BUCKET_GLASS_EMISSIVE, _mat_glass(false))

	var shoe_h: float = 0.07
	var top_h: float = 0.05
	var rail_t: float = 0.065

	# Bottom steel base shoe + brushed bronze-gold top handrail
	add_solid_box(
		st_metal,
		mid_base + Vector3(0.0, shoe_h * 0.5, 0.0),
		Vector3(seg_len, shoe_h, rail_t),
		1.0,
		seg_basis,
		0.72,
		0.88
	)
	add_solid_box(
		st_bronze,
		mid_base + Vector3(0.0, rail_height - top_h * 0.5, 0.0),
		Vector3(seg_len, top_h, rail_t + 0.015),
		1.0,
		seg_basis,
		0.90,
		0.99
	)

	# Vertical stanchion posts every ~1.6m
	var bay_count: int = maxi(ceili(seg_len / 1.65), 1)
	var post_w: float = 0.048
	for i: int in range(bay_count + 1):
		var u: float = -0.5 * seg_len + seg_len * (float(i) / float(bay_count))
		u = clampf(u, -0.5 * seg_len + post_w * 0.5, 0.5 * seg_len - post_w * 0.5)
		add_solid_box(
			st_metal,
			mid_base + seg_basis * Vector3(u, (rail_height - top_h) * 0.5, 0.0),
			Vector3(post_w, rail_height - top_h, post_w),
			1.0,
			seg_basis,
			0.76,
			0.94
		)

	# Tempered glass infill panels between posts
	var glass_h: float = maxf(rail_height - shoe_h - top_h - 0.04, 0.20)
	var glass_y: float = shoe_h + 0.02 + glass_h * 0.5
	var bay_len: float = seg_len / float(bay_count)
	if bay_len > post_w + 0.06:
		for b_i: int in range(bay_count):
			var u_c: float = -0.5 * seg_len + (float(b_i) + 0.5) * bay_len
			add_solid_box(
				st_glass,
				mid_base + seg_basis * Vector3(u_c, glass_y, 0.0),
				Vector3(bay_len - post_w - 0.03, glass_h, 0.018),
				1.0,
				seg_basis,
				0.92,
				0.99
			)

	add_static_box_collider(
		col_parent,
		seg_name,
		mid_base + Vector3(0.0, rail_height * 0.5, 0.0),
		Vector3(seg_len, rail_height, 0.09),
		seg_basis
	)


static func add_atrium_slab_with_void(
	buckets: SurfaceBucketSet,
	col_parent: Node3D,
	slab_name: String,
	outer_rect: Rect2,
	void_rect: Rect2,
	y_top: float,
	slab_thickness: float = 0.36,
	floor_mat: Material = null,
	ceiling_mat: Material = null,
	balustrade_openings: Array = []
) -> void:
	if buckets == null or outer_rect.size.x <= _EPS or outer_rect.size.y <= _EPS:
		return
	var safe_slab: String = _sanitize_node_token(slab_name, "AtriumSlab")
	var st_t: float = maxf(slab_thickness if is_finite(slab_thickness) else 0.36, 0.08)
	var y_bot: float = y_top - st_t

	var f_mat: Material = floor_mat if floor_mat != null else _mat_terrazzo()
	var c_mat: Material = ceiling_mat if ceiling_mat != null else _mat_ceiling()
	var trim_mat: Material = _mat_limestone_dry(&"trim")

	var holes: Array[Rect2] = []
	if void_rect.size.x > _EPS and void_rect.size.y > _EPS:
		holes.append(void_rect)
	var strips: Array[Rect2] = _subtract_rects_2d(outer_rect, holes)

	var st_floor: SurfaceTool = buckets.bucket(BUCKET_FLOORS, f_mat)
	var st_ceil: SurfaceTool = buckets.bucket(BUCKET_CEILINGS, c_mat)
	var st_trim: SurfaceTool = buckets.bucket(BUCKET_STONE_TRIM, trim_mat)

	var vc_top: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.0)
	var vc_bot: Color = ArchPrimitivesScript.encode_vcolor(0.92, 0.0, 0.0, 0.0)

	var s_idx: int = 0
	for sp: Rect2 in strips:
		var sx0: float = sp.position.x
		var sz0: float = sp.position.y
		var sx1: float = sx0 + sp.size.x
		var sz1: float = sz0 + sp.size.y
		emit_quad_facing(
			st_floor,
			Vector3(sx0, y_top, sz0),
			Vector3(sx1, y_top, sz0),
			Vector3(sx1, y_top, sz1),
			Vector3(sx0, y_top, sz1),
			Vector3.UP,
			1.0,
			vc_top
		)
		emit_quad_facing(
			st_ceil,
			Vector3(sx0, y_bot, sz1),
			Vector3(sx1, y_bot, sz1),
			Vector3(sx1, y_bot, sz0),
			Vector3(sx0, y_bot, sz0),
			Vector3.DOWN,
			1.0,
			vc_bot
		)
		add_static_aabb_collider(
			col_parent,
			"%s_Strip_%d" % [safe_slab, s_idx],
			Vector3(sx0, y_bot, sz0),
			Vector3(sx1, y_top, sz1)
		)
		s_idx += 1

	if void_rect.size.x <= _EPS or void_rect.size.y <= _EPS:
		return

	_emit_void_rim_fascia(st_trim, outer_rect, void_rect, y_bot, y_top)

	# 1.10m glass & brushed-steel balustrades along interior void drop edges
	var ox0: float = outer_rect.position.x
	var oz0: float = outer_rect.position.y
	var ox1: float = ox0 + outer_rect.size.x
	var oz1: float = oz0 + outer_rect.size.y

	var vx0: float = maxf(ox0, void_rect.position.x)
	var vz0: float = maxf(oz0, void_rect.position.y)
	var vx1: float = minf(ox1, void_rect.position.x + void_rect.size.x)
	var vz1: float = minf(oz1, void_rect.position.y + void_rect.size.y)
	if (vx1 - vx0) <= _EPS or (vz1 - vz0) <= _EPS:
		return

	var inset: float = 0.06
	var edge_specs: Array[Dictionary] = [
		{"id": "north", "active": (vz0 - oz0) > 0.35, "along_x": true, "u0": vx0, "u1": vx1, "fixed": vz0 - inset},
		{"id": "south", "active": (oz1 - vz1) > 0.35, "along_x": true, "u0": vx0, "u1": vx1, "fixed": vz1 + inset},
		{"id": "west", "active": (vx0 - ox0) > 0.35, "along_x": false, "u0": vz0, "u1": vz1, "fixed": vx0 - inset},
		{"id": "east", "active": (ox1 - vx1) > 0.35, "along_x": false, "u0": vz0, "u1": vz1, "fixed": vx1 + inset},
	]

	for es: Dictionary in edge_specs:
		if not bool(es["active"]):
			continue
		var eid: String = str(es["id"])
		var along_x: bool = bool(es["along_x"])
		var u0: float = float(es["u0"])
		var u1: float = float(es["u1"])
		var fixed_c: float = float(es["fixed"])
		var u_mid: float = 0.5 * (u0 + u1)

		var gaps: Array[Vector2] = []
		for bo_var: Variant in balustrade_openings:
			if bo_var is Dictionary:
				var bo: Dictionary = bo_var as Dictionary
				var bo_edge: String = str(bo.get("edge", bo.get("side", ""))).strip_edges().to_lower()
				if bo_edge != eid:
					continue
				var gw: float = maxf(float(bo.get("width", MIN_DOOR_WIDTH)), 0.40)
				var gc: float = u_mid
				if bo.has("center"):
					gc = float(bo.get("center", u_mid))
				elif bo.has("offset"):
					gc = u_mid + float(bo.get("offset", 0.0))
				gaps.append(Vector2(gc - gw * 0.5, gc + gw * 0.5))
			elif bo_var is Rect2:
				var gr: Rect2 = bo_var as Rect2
				if along_x:
					if fixed_c >= gr.position.y - 0.35 and fixed_c <= gr.position.y + gr.size.y + 0.35:
						gaps.append(Vector2(gr.position.x, gr.position.x + gr.size.x))
				else:
					if fixed_c >= gr.position.x - 0.35 and fixed_c <= gr.position.x + gr.size.x + 0.35:
						gaps.append(Vector2(gr.position.y, gr.position.y + gr.size.y))

		var rail_segs: Array[Vector2] = _subtract_intervals_1d(u0, u1, gaps)
		var r_idx: int = 0
		for rseg: Vector2 in rail_segs:
			var p_a: Vector3 = Vector3(rseg.x, y_top, fixed_c) if along_x else Vector3(fixed_c, y_top, rseg.x)
			var p_b: Vector3 = Vector3(rseg.y, y_top, fixed_c) if along_x else Vector3(fixed_c, y_top, rseg.y)
			_add_balustrade_segment(
				buckets,
				col_parent,
				"%s_Rail_%s_%d" % [safe_slab, eid, r_idx],
				p_a,
				p_b,
				1.10
			)
			r_idx += 1


# ==============================================================================
# 5. Staircases (`<= 29.0°` Slope + Flush `ConvexPolygonShape3D` Ramps)
# ==============================================================================

static func _add_sloped_beam(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	up_hint: Vector3,
	thickness_w: float,
	thickness_h: float,
	ao_b: float = 0.80,
	ao_t: float = 0.96
) -> void:
	var delta: Vector3 = p1 - p0
	var len_d: float = delta.length()
	if st == null or len_d <= _EPS:
		return
	var z_axis: Vector3 = delta / len_d
	var x_axis: Vector3 = up_hint.cross(z_axis)
	if x_axis.length_squared() <= _AREA_EPS:
		x_axis = Vector3.RIGHT.cross(z_axis)
	x_axis = x_axis.normalized()
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized()
	var b := Basis(x_axis, y_axis, z_axis)
	add_solid_box(st, 0.5 * (p0 + p1), Vector3(thickness_w, thickness_h, len_d), 1.0, b, ao_b, ao_t)


static func add_stair_flight(
	buckets: SurfaceBucketSet,
	col_parent: Node3D,
	stair_name: String,
	bottom_center: Vector3,
	run_dir_horiz: Vector3,
	width: float,
	total_rise: float,
	custom_run: float = -1.0,
	tread_mat: Material = null,
	rail_mat: Material = null,
	include_handrails: bool = true
) -> Dictionary:
	var fwd_raw := Vector3(run_dir_horiz.x, 0.0, run_dir_horiz.z)
	if not fwd_raw.is_finite() or fwd_raw.length_squared() <= _AREA_EPS:
		fwd_raw = Vector3.FORWARD
	var fwd: Vector3 = fwd_raw.normalized()
	var right: Vector3 = Vector3.UP.cross(fwd).normalized()
	var stair_basis := Basis(right, Vector3.UP, fwd)

	var safe_w: float = maxf(absf(width) if is_finite(width) else 1.8, 0.60)
	var safe_rise: float = total_rise if is_finite(total_rise) else 0.0
	var abs_rise: float = absf(safe_rise)
	var step_count: int = maxi(ceili(abs_rise / 0.175), 1)

	var min_run_max_slope: float = abs_rise / tan(deg_to_rad(MAX_STAIR_SLOPE_DEG))
	var req_run: float = custom_run if (is_finite(custom_run) and custom_run > 0.0) else min_run_max_slope
	var safe_run: float = maxf(maxf(req_run, min_run_max_slope), 0.30)
	var slope_deg: float = rad_to_deg(atan2(abs_rise, safe_run))
	var top_center: Vector3 = bottom_center + fwd * safe_run + Vector3(0.0, safe_rise, 0.0)
	var safe_stair: String = _sanitize_node_token(stair_name, "StairFlight")

	if buckets != null and bottom_center.is_finite():
		var resolved_tread: Material = tread_mat if tread_mat != null else _mat_limestone_dry(&"trim")
		var resolved_rail: Material = rail_mat if rail_mat != null else _mat_dark_metal()
		var st_tread: SurfaceTool = buckets.bucket(BUCKET_STONE_TRIM, resolved_tread)
		var st_rail: SurfaceTool = buckets.bucket(BUCKET_METAL_BRONZE, resolved_rail)
		var st_bronze: SurfaceTool = buckets.bucket(BUCKET_METAL_BRONZE, _mat_bronze_gold())

		var step_run: float = safe_run / float(step_count)
		var step_rise: float = safe_rise / float(step_count)
		var tread_t: float = minf(0.045, maxf(absf(step_rise) * 0.45, 0.025))
		var nosing: float = 0.022
		var inner_w: float = maxf(safe_w - 0.10, 0.30)

		for i: int in range(step_count):
			var z0: float = float(i) * step_run
			var z1: float = float(i + 1) * step_run
			var y_prev: float = float(i) * step_rise
			var y_curr: float = float(i + 1) * step_rise
			var y_tread_top: float = maxf(y_prev, y_curr) if safe_rise >= 0.0 else minf(y_prev, y_curr)

			# Crisp horizontal tread slab with subtle front nosing
			add_solid_box(
				st_tread,
				bottom_center + stair_basis * Vector3(0.0, y_tread_top - tread_t * 0.5, 0.5 * (z0 + z1) - nosing * 0.5),
				Vector3(inner_w, tread_t, step_run + nosing),
				1.0,
				stair_basis,
				0.84,
				0.98
			)
			# Vertical riser plate
			var riser_h: float = absf(step_rise) - tread_t
			if riser_h > 0.01:
				var y_riser_lo: float = minf(y_prev, y_curr)
				add_solid_box(
					st_tread,
					bottom_center + stair_basis * Vector3(0.0, y_riser_lo + riser_h * 0.5, z0 + 0.015),
					Vector3(inner_w - 0.02, riser_h, 0.03),
					1.0,
					stair_basis,
					0.70,
					0.86
				)

		# Sloped structural steel side stringers
		for side_s: float in [-1.0, 1.0]:
			var u_str: float = side_s * (safe_w * 0.5 - 0.025)
			var p_str_b: Vector3 = bottom_center + right * u_str + Vector3(0.0, -0.09, 0.0)
			var p_str_t: Vector3 = top_center + right * u_str + Vector3(0.0, -0.09, 0.0)
			_add_sloped_beam(st_rail, p_str_b, p_str_t, Vector3.UP, 0.05, 0.22, 0.74, 0.92)

		# 1.00m-tall handrails with stanchion posts, bronze top rail, and steel mid rail
		if include_handrails:
			var rail_h: float = 1.00
			var post_count: int = maxi(ceili(safe_run / 1.45), 1)
			for side_s: float in [-1.0, 1.0]:
				var u_rail: float = side_s * (safe_w * 0.5 - 0.04)
				var p_bot_rail: Vector3 = bottom_center + right * u_rail
				var p_top_rail: Vector3 = top_center + right * u_rail

				_add_sloped_beam(
					st_bronze,
					p_bot_rail + Vector3(0.0, rail_h, 0.0),
					p_top_rail + Vector3(0.0, rail_h, 0.0),
					Vector3.UP,
					0.048,
					0.048,
					0.88,
					0.99
				)
				_add_sloped_beam(
					st_rail,
					p_bot_rail + Vector3(0.0, rail_h * 0.52, 0.0),
					p_top_rail + Vector3(0.0, rail_h * 0.52, 0.0),
					Vector3.UP,
					0.028,
					0.028,
					0.80,
					0.94
				)

				for p_i: int in range(post_count + 1):
					var t_f: float = float(p_i) / float(post_count)
					var post_base: Vector3 = p_bot_rail.lerp(p_top_rail, t_f)
					add_solid_box(
						st_rail,
						post_base + Vector3(0.0, rail_h * 0.5, 0.0),
						Vector3(0.04, rail_h, 0.04),
						1.0,
						stair_basis,
						0.76,
						0.94
					)

	add_static_convex_ramp_collider(
		col_parent,
		"%s_Ramp" % safe_stair,
		bottom_center,
		fwd,
		safe_w,
		safe_run,
		safe_rise,
		0.30
	)

	return {
		"bottom": bottom_center,
		"top": top_center,
		"run": safe_run,
		"slope_deg": slope_deg,
		"step_count": step_count,
		"width": safe_w,
	}


static func add_switchback_staircase(
	buckets: SurfaceBucketSet,
	col_parent: Node3D,
	stair_name: String,
	origin_bottom_center: Vector3,
	forward_dir: Vector3,
	total_rise: float,
	flight_width: float = 2.0,
	well_gap: float = 0.30,
	landing_depth: float = 2.20,
	tread_mat: Material = null,
	rail_mat: Material = null
) -> Dictionary:
	var fwd_raw := Vector3(forward_dir.x, 0.0, forward_dir.z)
	if not fwd_raw.is_finite() or fwd_raw.length_squared() <= _AREA_EPS:
		fwd_raw = Vector3.FORWARD
	var fwd: Vector3 = fwd_raw.normalized()
	var right: Vector3 = Vector3.UP.cross(fwd).normalized()
	var sb_basis := Basis(right, Vector3.UP, fwd)

	var safe_stair: String = _sanitize_node_token(stair_name, "SwitchbackStair")
	var fw: float = maxf(flight_width if is_finite(flight_width) else 2.0, 0.90)
	var wg: float = maxf(well_gap if is_finite(well_gap) else 0.30, 0.10)
	var ld: float = maxf(landing_depth if is_finite(landing_depth) else 2.20, maxf(2.20, fw))
	var half_rise: float = 0.5 * (total_rise if is_finite(total_rise) else 4.0)
	var total_w: float = 2.0 * fw + wg

	# Flight 1: 0 -> half_rise along +fwd
	var f1: Dictionary = add_stair_flight(
		buckets,
		col_parent,
		"%s_Flight1" % safe_stair,
		origin_bottom_center,
		fwd,
		fw,
		half_rise,
		-1.0,
		tread_mat,
		rail_mat,
		true
	)
	var f1_top: Vector3 = f1["top"] as Vector3
	var flight_run: float = float(f1["run"])
	var slope_deg: float = float(f1["slope_deg"])

	# Mid-landing spanning across Flight 1 + well_gap + Flight 2
	var lateral_shift: float = 0.5 * (fw + wg)
	var slab_t: float = 0.30
	var mid_top_center: Vector3 = f1_top + right * lateral_shift + fwd * (0.5 * ld)
	var mid_box_center: Vector3 = mid_top_center - Vector3(0.0, 0.5 * slab_t, 0.0)

	if buckets != null and origin_bottom_center.is_finite():
		var resolved_tread: Material = tread_mat if tread_mat != null else _mat_limestone_dry(&"trim")
		var st_land: SurfaceTool = buckets.bucket(BUCKET_STONE_TRIM, resolved_tread)
		add_solid_box(
			st_land,
			mid_box_center,
			Vector3(total_w, slab_t, ld),
			1.0,
			sb_basis,
			0.82,
			0.97
		)

	add_static_box_collider(
		col_parent,
		"%s_MidLanding" % safe_stair,
		mid_box_center,
		Vector3(total_w, slab_t, ld),
		sb_basis
	)

	# 1.10m guardrails + WORLD_STATIC colliders on the 3 non-stair outer edges of the mid-landing
	var inset_r: float = 0.05
	var c_fl: Vector3 = f1_top + right * (-0.5 * fw + inset_r) + fwd * inset_r
	var c_bl: Vector3 = f1_top + right * (-0.5 * fw + inset_r) + fwd * (ld - inset_r)
	var c_br: Vector3 = f1_top + right * (1.5 * fw + wg - inset_r) + fwd * (ld - inset_r)
	var c_fr: Vector3 = f1_top + right * (1.5 * fw + wg - inset_r) + fwd * inset_r
	var c_well_l: Vector3 = f1_top + right * (0.5 * fw - inset_r) + fwd * inset_r
	var c_well_r: Vector3 = f1_top + right * (0.5 * fw + wg + inset_r) + fwd * inset_r

	_add_balustrade_segment(buckets, col_parent, "%s_MidRail_Left" % safe_stair, c_fl, c_bl, 1.10)
	_add_balustrade_segment(buckets, col_parent, "%s_MidRail_Far" % safe_stair, c_bl, c_br, 1.10)
	_add_balustrade_segment(buckets, col_parent, "%s_MidRail_Right" % safe_stair, c_br, c_fr, 1.10)
	if wg > 0.22:
		_add_balustrade_segment(buckets, col_parent, "%s_MidRail_Well" % safe_stair, c_well_l, c_well_r, 1.10)

	# Flight 2: half_rise -> total_rise returning along -fwd
	var f2_bot: Vector3 = f1_top + right * (fw + wg)
	var f2: Dictionary = add_stair_flight(
		buckets,
		col_parent,
		"%s_Flight2" % safe_stair,
		f2_bot,
		-fwd,
		fw,
		total_rise - half_rise,
		flight_run,
		tread_mat,
		rail_mat,
		true
	)
	var f2_top: Vector3 = f2["top"] as Vector3

	# Compute exact world-space XZ footprint Rect2 & mid-landing AABB
	var corners_xz: Array[Vector3] = [
		origin_bottom_center + right * (-0.5 * fw),
		origin_bottom_center + right * (1.5 * fw + wg),
		f1_top + fwd * ld + right * (-0.5 * fw),
		f1_top + fwd * ld + right * (1.5 * fw + wg),
		f2_top + right * (-0.5 * fw),
		f2_top + right * (0.5 * fw),
	]
	var min_x: float = corners_xz[0].x
	var max_x: float = corners_xz[0].x
	var min_z: float = corners_xz[0].z
	var max_z: float = corners_xz[0].z
	for pt: Vector3 in corners_xz:
		min_x = minf(min_x, pt.x)
		max_x = maxf(max_x, pt.x)
		min_z = minf(min_z, pt.z)
		max_z = maxf(max_z, pt.z)

	var mid_corners: Array[Vector3] = [c_fl, c_bl, c_br, c_fr]
	var ml_x0: float = mid_corners[0].x
	var ml_x1: float = mid_corners[0].x
	var ml_z0: float = mid_corners[0].z
	var ml_z1: float = mid_corners[0].z
	for mpt: Vector3 in mid_corners:
		ml_x0 = minf(ml_x0, mpt.x)
		ml_x1 = maxf(ml_x1, mpt.x)
		ml_z0 = minf(ml_z0, mpt.z)
		ml_z1 = maxf(ml_z1, mpt.z)
	var mid_aabb := AABB(
		Vector3(ml_x0, f1_top.y - slab_t, ml_z0),
		Vector3(maxf(ml_x1 - ml_x0, 0.1), slab_t, maxf(ml_z1 - ml_z0, 0.1))
	)

	return {
		"footprint_rect": Rect2(min_x, min_z, max_x - min_x, max_z - min_z),
		"top_landing_pos": f2_top,
		"mid_landing_aabb": mid_aabb,
		"bottom_pos": origin_bottom_center,
		"flight_run": flight_run,
		"slope_deg": slope_deg,
		"total_width": total_w,
	}


# ==============================================================================
# 6. Lighting & ReflectionProbe Builders (Zero Shadow-Casting Light3D Cost!)
# ==============================================================================

static func add_ceiling_troffer_grid(
	buckets: SurfaceBucketSet,
	room_rect: Rect2,
	ceiling_y: float,
	cols: int,
	rows: int,
	troffer_size: Vector2 = Vector2(1.18, 0.58),
	warm_kelvin: bool = false,
	energy: float = 2.2
) -> int:
	if buckets == null or cols <= 0 or rows <= 0:
		return 0
	if room_rect.size.x <= 0.4 or room_rect.size.y <= 0.4:
		return 0

	var led_col: Color = Color(1.0, 0.89, 0.72, 1.0) if warm_kelvin else Color(0.88, 0.95, 1.0, 1.0)
	var st_bezel: SurfaceTool = buckets.bucket(BUCKET_METAL_BRONZE, _mat_dark_metal())
	var st_led: SurfaceTool = buckets.bucket(BUCKET_GLASS_EMISSIVE, _mat_emissive(led_col, energy))

	var cell_w: float = room_rect.size.x / float(cols)
	var cell_d: float = room_rect.size.y / float(rows)
	var tw: float = clampf(troffer_size.x, 0.20, maxf(cell_w * 0.82, 0.22))
	var td: float = clampf(troffer_size.y, 0.20, maxf(cell_d * 0.82, 0.22))
	var bezel_h: float = 0.024
	var vc_led: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.0, 0.0)

	var count: int = 0
	for r: int in range(rows):
		var cz: float = room_rect.position.y + (float(r) + 0.5) * cell_d
		for c: int in range(cols):
			var cx: float = room_rect.position.x + (float(c) + 0.5) * cell_w
			# Recessed anodized bezel housing
			add_solid_box(
				st_bezel,
				Vector3(cx, ceiling_y - bezel_h * 0.5, cz),
				Vector3(tw + 0.08, bezel_h, td + 0.08),
				1.0,
				Basis.IDENTITY,
				0.82,
				0.96
			)
			# Downward-facing (-Y CW normal) HDR diffuser panel
			var hx: float = tw * 0.5
			var hz: float = td * 0.5
			var y_diff: float = ceiling_y - bezel_h - 0.002
			emit_quad_facing_uv(
				st_led,
				Vector3(cx - hx, y_diff, cz + hz), Vector2(0.0, 0.0), vc_led,
				Vector3(cx + hx, y_diff, cz + hz), Vector2(1.0, 0.0), vc_led,
				Vector3(cx + hx, y_diff, cz - hz), Vector2(1.0, 1.0), vc_led,
				Vector3(cx - hx, y_diff, cz - hz), Vector2(0.0, 1.0), vc_led,
				Vector3.DOWN
			)
			count += 1
	return count


static func add_interior_light(
	lights_parent: Node3D,
	light_name: String,
	pos: Vector3,
	color: Color = Color(1.0, 0.93, 0.82),
	energy: float = 1.35,
	omni_range: float = 14.0
) -> OmniLight3D:
	var omni := OmniLight3D.new()
	omni.name = _sanitize_node_token(light_name, "InteriorOmni")
	omni.position = pos if pos.is_finite() else Vector3.ZERO
	omni.light_color = color
	omni.light_energy = clampf(energy if is_finite(energy) else 1.35, 0.0, 16.0)
	omni.omni_range = maxf(omni_range if is_finite(omni_range) else 14.0, 0.5)
	omni.omni_attenuation = 1.45
	omni.shadow_enabled = false
	omni.distance_fade_enabled = true
	omni.distance_fade_begin = 24.0
	omni.distance_fade_length = 8.0
	if is_instance_valid(lights_parent) and lights_parent is Node3D:
		lights_parent.add_child(omni)
	return omni


static func add_interior_spot_light(
	lights_parent: Node3D,
	light_name: String,
	pos: Vector3,
	target_pos: Vector3,
	color: Color = Color(1.0, 0.92, 0.78),
	energy: float = 1.8,
	spot_range: float = 18.0,
	spot_angle_deg: float = 42.0
) -> SpotLight3D:
	var spot := SpotLight3D.new()
	spot.name = _sanitize_node_token(light_name, "InteriorSpot")
	var safe_pos: Vector3 = pos if pos.is_finite() else Vector3.ZERO
	var safe_tgt: Vector3 = target_pos if target_pos.is_finite() else (safe_pos + Vector3.DOWN)
	var dir: Vector3 = safe_tgt - safe_pos
	if dir.length_squared() <= _AREA_EPS:
		dir = Vector3.DOWN
	else:
		dir = dir.normalized()

	var up_vec: Vector3 = Vector3.UP
	if absf(dir.dot(Vector3.UP)) > 0.985:
		up_vec = Vector3.FORWARD

	spot.transform = Transform3D(Basis.looking_at(dir, up_vec), safe_pos)
	spot.light_color = color
	spot.light_energy = clampf(energy if is_finite(energy) else 1.8, 0.0, 16.0)
	spot.spot_range = maxf(spot_range if is_finite(spot_range) else 18.0, 0.5)
	spot.spot_angle = clampf(spot_angle_deg if is_finite(spot_angle_deg) else 42.0, 5.0, 89.0)
	spot.spot_attenuation = 1.35
	spot.shadow_enabled = false
	spot.distance_fade_enabled = true
	spot.distance_fade_begin = 24.0
	spot.distance_fade_length = 8.0
	if is_instance_valid(lights_parent) and lights_parent is Node3D:
		lights_parent.add_child(spot)
	return spot


static func add_interior_reflection_probe(
	parent: Node3D,
	probe_name: String,
	center: Vector3,
	box_size: Vector3,
	ambient_color: Color = Color(0.26, 0.24, 0.22),
	ambient_energy: float = 0.65
) -> ReflectionProbe:
	var probe := ReflectionProbe.new()
	probe.name = _sanitize_node_token(probe_name, "InteriorReflectionProbe")
	probe.position = center if center.is_finite() else Vector3.ZERO
	var sx: float = maxf(absf(box_size.x) if is_finite(box_size.x) else 8.0, 1.0)
	var sy: float = maxf(absf(box_size.y) if is_finite(box_size.y) else 4.0, 1.0)
	var sz: float = maxf(absf(box_size.z) if is_finite(box_size.z) else 8.0, 1.0)
	probe.size = Vector3(sx, sy, sz)
	probe.interior = true
	probe.box_projection = true
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = ambient_color
	probe.ambient_color_energy = clampf(ambient_energy if is_finite(ambient_energy) else 0.65, 0.0, 4.0)
	if is_instance_valid(parent) and parent is Node3D:
		parent.add_child(probe)
	return probe


# ==============================================================================
# 7. Procedural `MultiMeshInstance3D` Prop Mesh Factories (7 Cached ArrayMeshes)
# ==============================================================================

static func get_or_build_ece_lab_bench_mesh() -> ArrayMesh:
	var key: StringName = &"ece_lab_bench"
	if _prop_mesh_cache.has(key):
		var cached: Variant = _prop_mesh_cache[key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var mesh := ArrayMesh.new()
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_top: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_white: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cyan: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_amber: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Steel tubular legs + crossbars (1.80m x 0.88m x 0.85m)
	for sx: float in [-0.84, 0.84]:
		for sz: float in [-0.36, 0.36]:
			add_solid_box(st_metal, Vector3(sx, 0.42, sz), Vector3(0.05, 0.84, 0.05))
		add_solid_box(st_metal, Vector3(sx, 0.16, 0.0), Vector3(0.04, 0.04, 0.72))
	add_solid_box(st_metal, Vector3(0.0, 0.16, -0.36), Vector3(1.68, 0.04, 0.04))
	add_solid_box(st_metal, Vector3(0.0, 0.81, 0.0), Vector3(1.74, 0.05, 0.78))

	# Dark ESD slate worktop + raised instrument shelf riser
	add_solid_box(st_top, Vector3(0.0, 0.86, 0.0), Vector3(1.80, 0.04, 0.85))
	add_solid_box(st_metal, Vector3(-0.78, 1.06, -0.26), Vector3(0.04, 0.36, 0.26))
	add_solid_box(st_metal, Vector3(0.78, 1.06, -0.26), Vector3(0.04, 0.36, 0.26))
	add_solid_box(st_top, Vector3(0.0, 1.25, -0.26), Vector3(1.76, 0.03, 0.30))

	# Dual-trace digital oscilloscope on shelf (-0.42) + glowing cyan waveform screen
	add_solid_box(st_metal, Vector3(-0.42, 1.39, -0.25), Vector3(0.38, 0.24, 0.22))
	add_solid_box(st_cyan, Vector3(-0.46, 1.40, -0.136), Vector3(0.22, 0.15, 0.01))
	# Triple-output DC bench power supply (+0.38) + glowing amber 7-seg readout
	add_solid_box(st_metal, Vector3(0.38, 1.37, -0.25), Vector3(0.32, 0.20, 0.22))
	add_solid_box(st_amber, Vector3(0.38, 1.41, -0.136), Vector3(0.22, 0.06, 0.01))
	# White solderless breadboard + jumper block on main worktop
	add_solid_box(st_white, Vector3(-0.18, 0.892, 0.12), Vector3(0.24, 0.02, 0.17))
	add_solid_box(st_cyan, Vector3(-0.18, 0.906, 0.12), Vector3(0.08, 0.012, 0.04))

	mesh = ArchPrimitivesScript.commit_surface(st_metal, _mat_dark_metal(), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_top, _mat_epoxy(), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_white, _mat_plaster(&"default"), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_cyan, _mat_emissive(Color(0.16, 0.92, 1.0), 2.4), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_amber, _mat_emissive(Color(1.0, 0.72, 0.16), 2.2), mesh)
	_prop_mesh_cache[key] = mesh
	return mesh


static func get_or_build_oak_reading_table_mesh() -> ArrayMesh:
	var key: StringName = &"oak_reading_table"
	if _prop_mesh_cache.has(key):
		var cached: Variant = _prop_mesh_cache[key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var mesh := ArrayMesh.new()
	var st_oak: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_brass: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_emerald: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Heritage WALC/PMU quartersawn oak reading table (2.40m x 0.78m x 1.10m)
	add_solid_box(st_oak, Vector3(0.0, 0.75, 0.0), Vector3(2.40, 0.06, 1.10))
	add_solid_box(st_oak, Vector3(0.0, 0.68, 0.0), Vector3(2.22, 0.08, 0.94))
	for lx: float in [-1.04, 1.04]:
		for lz: float in [-0.42, 0.42]:
			add_solid_box(st_oak, Vector3(lx, 0.36, lz), Vector3(0.09, 0.72, 0.09))
		add_solid_box(st_oak, Vector3(lx, 0.16, 0.0), Vector3(0.07, 0.06, 0.84))
	add_solid_box(st_oak, Vector3(0.0, 0.16, 0.0), Vector3(2.08, 0.06, 0.08))

	# 4 tucked oak study chairs (2 north, 2 south)
	for cx: float in [-0.58, 0.58]:
		for side_z: float in [-1.0, 1.0]:
			var cz: float = side_z * 0.52
			var back_z: float = side_z * 0.72
			add_solid_box(st_oak, Vector3(cx, 0.45, cz), Vector3(0.46, 0.04, 0.44))
			add_solid_box(st_oak, Vector3(cx, 0.68, back_z), Vector3(0.46, 0.44, 0.04))
			for clx: float in [-0.20, 0.20]:
				for clz: float in [-0.18, 0.18]:
					add_solid_box(st_oak, Vector3(cx + clx, 0.225, cz + clz), Vector3(0.04, 0.45, 0.04))

	# Twin brass & glowing emerald-green glass banker's lamps!
	var vc_b: Color = ArchPrimitivesScript.encode_vcolor(0.84, 0.02, 0.0, 0.0)
	var vc_t: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.0, 0.0)
	for bx: float in [-0.62, 0.62]:
		ArchPrimitivesScript.add_cylinder(st_brass, Vector3(bx, 0.78, 0.0), 0.09, 0.07, 0.03, 12, true, true, vc_b, vc_t)
		ArchPrimitivesScript.add_cylinder(st_brass, Vector3(bx, 0.81, 0.0), 0.018, 0.018, 0.26, 8, false, false, vc_b, vc_t)
		add_solid_box(st_brass, Vector3(bx, 1.07, 0.0), Vector3(0.24, 0.02, 0.04))
		ArchPrimitivesScript.add_tapered_prism(
			st_emerald,
			Vector3(bx, 1.03, 0.0),
			Vector2(0.26, 0.16),
			Vector2(0.20, 0.09),
			0.085,
			vc_t,
			vc_t
		)

	mesh = ArchPrimitivesScript.commit_surface(st_oak, _mat_oak(), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_brass, _mat_bronze_gold(), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_emerald, _mat_emissive(Color(0.12, 0.88, 0.42), 2.5), mesh)
	_prop_mesh_cache[key] = mesh
	return mesh


static func get_or_build_anvil_server_rack_mesh() -> ArrayMesh:
	var key: StringName = &"anvil_server_rack"
	if _prop_mesh_cache.has(key):
		var cached: Variant = _prop_mesh_cache[key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var mesh := ArrayMesh.new()
	var st_cab: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_gold: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cyan: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_amber: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# 42U Anvil RCAC supercomputing cabinet (0.80m x 2.15m x 1.05m)
	add_solid_box(st_cab, Vector3(0.0, 1.075, 0.0), Vector3(0.80, 2.15, 1.02))
	# Recessed perforated front door bezel & side mullions
	add_solid_box(st_cab, Vector3(-0.37, 1.075, 0.52), Vector3(0.06, 2.12, 0.03))
	add_solid_box(st_cab, Vector3(0.37, 1.075, 0.52), Vector3(0.06, 2.12, 0.03))
	add_solid_box(st_cab, Vector3(0.0, 2.11, 0.52), Vector3(0.80, 0.07, 0.03))
	add_solid_box(st_cab, Vector3(0.0, 0.04, 0.52), Vector3(0.80, 0.08, 0.03))

	# Old Gold Purdue RCAC header accent bar
	add_solid_box(st_gold, Vector3(0.0, 2.03, 0.525), Vector3(0.66, 0.035, 0.02))

	# 10 compute blade chassis LED strips (cyan telemetry + amber activity nodes)
	for b_idx: int in range(10):
		var by: float = 0.22 + float(b_idx) * 0.175
		if (b_idx % 3) == 1:
			add_solid_box(st_amber, Vector3(-0.14, by, 0.518), Vector3(0.34, 0.018, 0.015))
			add_solid_box(st_cyan, Vector3(0.20, by, 0.518), Vector3(0.14, 0.018, 0.015))
		else:
			add_solid_box(st_cyan, Vector3(-0.06, by, 0.518), Vector3(0.48, 0.018, 0.015))
			add_solid_box(st_amber, Vector3(0.25, by, 0.518), Vector3(0.06, 0.018, 0.015))

	mesh = ArchPrimitivesScript.commit_surface(st_cab, _mat_dark_metal(), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_gold, _mat_bronze_gold(), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_cyan, _mat_emissive(Color(0.14, 0.90, 1.0), 2.5), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_amber, _mat_emissive(Color(1.0, 0.74, 0.14), 2.3), mesh)
	_prop_mesh_cache[key] = mesh
	return mesh


static func get_or_build_auditorium_seat_mesh() -> ArrayMesh:
	var key: StringName = &"auditorium_seat"
	if _prop_mesh_cache.has(key):
		var cached: Variant = _prop_mesh_cache[key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var mesh := ArrayMesh.new()
	var st_iron: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_velvet: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_oak: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Elliott / Lawson lecture-bowl theatre seat (0.56m x 0.86m x 0.62m)
	for sx: float in [-0.25, 0.25]:
		add_solid_box(st_iron, Vector3(sx, 0.28, -0.04), Vector3(0.04, 0.56, 0.34))
		add_solid_box(st_iron, Vector3(sx, 0.02, -0.02), Vector3(0.07, 0.04, 0.42))
		add_solid_box(st_oak, Vector3(sx, 0.58, 0.02), Vector3(0.06, 0.035, 0.42))

	# Upholstered burgundy velvet seat cushion + angled ergonomic backrest + oak back shell
	add_solid_box(st_velvet, Vector3(0.0, 0.44, 0.06), Vector3(0.46, 0.09, 0.44))
	var back_basis := Basis.IDENTITY.rotated(Vector3.RIGHT, deg_to_rad(-10.0))
	add_solid_box(st_velvet, Vector3(0.0, 0.67, -0.17), Vector3(0.46, 0.42, 0.08), 1.0, back_basis)
	add_solid_box(st_oak, Vector3(0.0, 0.67, -0.22), Vector3(0.48, 0.43, 0.025), 1.0, back_basis)

	mesh = ArchPrimitivesScript.commit_surface(st_iron, _mat_dark_metal(), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_velvet, _mat_plaster(&"burgundy_velvet"), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_oak, _mat_oak(), mesh)
	_prop_mesh_cache[key] = mesh
	return mesh


static func get_or_build_bowling_lane_mesh() -> ArrayMesh:
	var key: StringName = &"bowling_lane"
	if _prop_mesh_cache.has(key):
		var cached: Variant = _prop_mesh_cache[key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var mesh := ArrayMesh.new()
	var st_maple: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_dark: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_pins: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_red: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_glow: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# PMU Union Rack & Roll oiled maple lane + approach (1.65m wide x 18.0m long, z in [-9.0, +9.0])
	add_solid_box(st_maple, Vector3(0.0, 0.02, 0.0), Vector3(1.08, 0.04, 18.0))
	# Side gutters + outer capping rails
	for sx: float in [-1.0, 1.0]:
		add_solid_box(st_dark, Vector3(sx * 0.66, 0.015, -1.5), Vector3(0.24, 0.03, 15.0))
		add_solid_box(st_maple, Vector3(sx * 0.80, 0.03, 0.0), Vector3(0.05, 0.06, 18.0))

	# Foul line at z = +5.2m + 7 chevron rangefinder arrows around z = +1.8m
	add_solid_box(st_dark, Vector3(0.0, 0.042, 5.20), Vector3(1.08, 0.005, 0.04))
	for a_i: int in range(-3, 4):
		var ax: float = float(a_i) * 0.13
		var az: float = 1.60 + absf(float(a_i)) * 0.22
		add_solid_box(st_dark, Vector3(ax, 0.042, az), Vector3(0.035, 0.005, 0.16))

	# 10 bowling pins in 1-2-3-4 triangle at pin deck (z around -7.6m .. -8.4m)
	var vc_b: Color = ArchPrimitivesScript.encode_vcolor(0.86, 0.0, 0.0, 0.0)
	var vc_t: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.0, 0.0)
	var row_spacing_z: float = 0.265
	var col_spacing_x: float = 0.305
	for row_idx: int in range(4):
		var pz: float = -7.55 - float(row_idx) * row_spacing_z
		var count_in_row: int = row_idx + 1
		var x_start: float = -0.5 * float(count_in_row - 1) * col_spacing_x
		for c_idx: int in range(count_in_row):
			var px: float = x_start + float(c_idx) * col_spacing_x
			ArchPrimitivesScript.add_cylinder(st_pins, Vector3(px, 0.04, pz), 0.038, 0.060, 0.16, 10, true, false, vc_b, vc_t)
			ArchPrimitivesScript.add_cylinder(st_pins, Vector3(px, 0.20, pz), 0.060, 0.026, 0.11, 10, false, false, vc_t, vc_t)
			ArchPrimitivesScript.add_cylinder(st_red, Vector3(px, 0.31, pz), 0.026, 0.028, 0.03, 10, false, false, vc_t, vc_t)
			ArchPrimitivesScript.add_cylinder(st_pins, Vector3(px, 0.34, pz), 0.028, 0.034, 0.08, 10, false, true, vc_t, vc_t)

	# Pinsetter machine hood at z in [-9.0, -7.25], y in [0.0, 1.35] with Old Gold/Cyan marquee
	add_solid_box(st_dark, Vector3(-0.78, 0.675, -8.15), Vector3(0.09, 1.35, 1.70))
	add_solid_box(st_dark, Vector3(0.78, 0.675, -8.15), Vector3(0.09, 1.35, 1.70))
	add_solid_box(st_dark, Vector3(0.0, 1.12, -8.15), Vector3(1.65, 0.46, 1.70))
	add_solid_box(st_dark, Vector3(0.0, 0.675, -8.94), Vector3(1.65, 1.35, 0.12))
	add_solid_box(st_glow, Vector3(0.0, 1.06, -7.29), Vector3(1.42, 0.14, 0.02))

	mesh = ArchPrimitivesScript.commit_surface(st_maple, _mat_oak(&"maple_lane"), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_dark, _mat_dark_metal(), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_pins, _mat_plaster(&"default"), mesh, true, 42.0)
	mesh = ArchPrimitivesScript.commit_surface(st_red, _mat_emissive(Color(0.92, 0.16, 0.18), 1.4), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_glow, _mat_emissive(Color(1.0, 0.76, 0.20), 2.4), mesh)
	_prop_mesh_cache[key] = mesh
	return mesh


static func get_or_build_cnc_mill_mesh() -> ArrayMesh:
	var key: StringName = &"cnc_mill"
	if _prop_mesh_cache.has(key):
		var cached: Variant = _prop_mesh_cache[key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var mesh := ArrayMesh.new()
	var st_steel: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_white: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_gold: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_glass: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_led: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# BIDC 5-axis CNC machining center (1.85m x 2.08m x 1.50m)
	add_solid_box(st_steel, Vector3(0.0, 0.42, 0.0), Vector3(1.85, 0.84, 1.50))
	add_solid_box(st_white, Vector3(-0.62, 1.44, 0.0), Vector3(0.60, 1.20, 1.46))
	add_solid_box(st_white, Vector3(0.62, 1.44, 0.0), Vector3(0.60, 1.20, 1.46))
	add_solid_box(st_white, Vector3(0.0, 1.44, -0.46), Vector3(0.66, 1.20, 0.54))
	add_solid_box(st_white, Vector3(0.0, 1.94, 0.0), Vector3(1.85, 0.20, 1.48))

	# Interior 5-axis spindle head + rotary trunnion table + safety glass window
	var vc_b: Color = ArchPrimitivesScript.encode_vcolor(0.78, 0.04, 0.0, 0.0)
	var vc_t: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.0, 0.0, 0.0)
	ArchPrimitivesScript.add_cylinder(st_steel, Vector3(0.0, 0.84, 0.10), 0.24, 0.24, 0.14, 14, true, true, vc_b, vc_t)
	ArchPrimitivesScript.add_cylinder(st_steel, Vector3(0.0, 1.42, 0.10), 0.11, 0.15, 0.36, 12, true, true, vc_b, vc_t)
	add_solid_box(st_glass, Vector3(0.0, 1.36, 0.72), Vector3(0.64, 0.88, 0.025))

	# Swivel HMI operator console + Purdue BIDC Old Gold stripe + status stack light
	add_solid_box(st_steel, Vector3(0.74, 1.32, 0.78), Vector3(0.32, 0.42, 0.08))
	add_solid_box(st_led, Vector3(0.74, 1.36, 0.825), Vector3(0.24, 0.22, 0.01))
	add_solid_box(st_gold, Vector3(0.0, 1.88, 0.745), Vector3(1.82, 0.05, 0.02))
	ArchPrimitivesScript.add_cylinder(st_led, Vector3(-0.76, 2.04, 0.56), 0.035, 0.035, 0.18, 10, true, true, vc_t, vc_t)

	mesh = ArchPrimitivesScript.commit_surface(st_steel, _mat_dark_metal(), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_white, _mat_plaster(&"default"), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_gold, _mat_bronze_gold(), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_glass, _mat_glass(true), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_led, _mat_emissive(Color(0.20, 0.94, 0.62), 2.2), mesh)
	_prop_mesh_cache[key] = mesh
	return mesh


static func get_or_build_lounge_armchair_mesh() -> ArrayMesh:
	var key: StringName = &"lounge_armchair"
	if _prop_mesh_cache.has(key):
		var cached: Variant = _prop_mesh_cache[key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var mesh := ArrayMesh.new()
	var st_leather: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_walnut: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_brass: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# PMU / Hovde heritage club armchair (0.88m x 0.84m x 0.86m)
	for lx: float in [-0.36, 0.36]:
		for lz: float in [-0.34, 0.34]:
			add_solid_box(st_walnut, Vector3(lx, 0.09, lz), Vector3(0.07, 0.18, 0.07))
			add_solid_box(st_brass, Vector3(lx, 0.02, lz), Vector3(0.075, 0.04, 0.075))
	add_solid_box(st_walnut, Vector3(0.0, 0.20, 0.0), Vector3(0.84, 0.06, 0.82))

	# Tufted leather seat cushion, rolled arms, and reclined club backrest
	add_solid_box(st_leather, Vector3(0.0, 0.33, 0.04), Vector3(0.62, 0.20, 0.68))
	add_solid_box(st_leather, Vector3(-0.37, 0.44, 0.0), Vector3(0.14, 0.44, 0.84))
	add_solid_box(st_leather, Vector3(0.37, 0.44, 0.0), Vector3(0.14, 0.44, 0.84))
	var back_b := Basis.IDENTITY.rotated(Vector3.RIGHT, deg_to_rad(-8.0))
	add_solid_box(st_leather, Vector3(0.0, 0.56, -0.32), Vector3(0.64, 0.56, 0.18), 1.0, back_b)

	mesh = ArchPrimitivesScript.commit_surface(st_leather, _mat_leather(), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_walnut, _mat_oak(&"walnut"), mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_brass, _mat_bronze_gold(), mesh)
	_prop_mesh_cache[key] = mesh
	return mesh


static func get_or_build_prop_mesh(prop_id: StringName) -> ArrayMesh:
	var norm: String = String(prop_id).strip_edges().to_lower()
	match norm:
		"ece_lab_bench", "lab_bench":
			return get_or_build_ece_lab_bench_mesh()
		"oak_reading_table", "reading_table":
			return get_or_build_oak_reading_table_mesh()
		"anvil_server_rack", "server_rack":
			return get_or_build_anvil_server_rack_mesh()
		"auditorium_seat", "seat":
			return get_or_build_auditorium_seat_mesh()
		"bowling_lane":
			return get_or_build_bowling_lane_mesh()
		"cnc_mill":
			return get_or_build_cnc_mill_mesh()
		"lounge_armchair", "armchair":
			return get_or_build_lounge_armchair_mesh()
		_:
			return get_or_build_lounge_armchair_mesh()


static func _get_prop_collider_spec(prop_id: StringName) -> Dictionary:
	var norm: String = String(prop_id).strip_edges().to_lower()
	match norm:
		"ece_lab_bench", "lab_bench":
			return {"enabled": true, "offset": Vector3(0.0, 0.46, 0.0), "size": Vector3(1.80, 0.92, 0.85)}
		"oak_reading_table", "reading_table":
			return {"enabled": true, "offset": Vector3(0.0, 0.40, 0.0), "size": Vector3(2.40, 0.80, 1.10)}
		"anvil_server_rack", "server_rack":
			return {"enabled": true, "offset": Vector3(0.0, 1.075, 0.0), "size": Vector3(0.80, 2.15, 1.05)}
		"auditorium_seat", "seat":
			return {"enabled": false, "offset": Vector3.ZERO, "size": Vector3.ONE}
		"bowling_lane":
			return {"enabled": true, "offset": Vector3(0.0, 0.675, -8.15), "size": Vector3(1.65, 1.35, 1.75)}
		"cnc_mill":
			return {"enabled": true, "offset": Vector3(0.0, 1.04, 0.0), "size": Vector3(1.85, 2.08, 1.50)}
		"lounge_armchair", "armchair":
			return {"enabled": true, "offset": Vector3(0.0, 0.42, 0.0), "size": Vector3(0.88, 0.84, 0.86)}
		_:
			return {"enabled": true, "offset": Vector3(0.0, 0.42, 0.0), "size": Vector3(0.88, 0.84, 0.86)}


static func spawn_prop_multimesh(
	parent: Node3D,
	node_name: String,
	prop_id: StringName,
	transforms: Array[Transform3D],
	col_parent: Node3D = null,
	add_colliders: bool = true
) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	var safe_name: String = _sanitize_node_token(node_name, "PropMultiMesh")
	mmi.name = safe_name
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visibility_range_end = 85.0
	mmi.visibility_range_end_margin = 5.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = get_or_build_prop_mesh(prop_id)
	var count: int = transforms.size()
	mm.instance_count = count
	for i: int in range(count):
		var xf: Transform3D = transforms[i]
		mm.set_instance_transform(i, xf if xf.is_finite() else Transform3D.IDENTITY)
	mmi.multimesh = mm

	if is_instance_valid(parent) and parent is Node3D:
		parent.add_child(mmi)

	if add_colliders and is_instance_valid(col_parent) and col_parent is Node3D and count > 0:
		var cspec: Dictionary = _get_prop_collider_spec(prop_id)
		if bool(cspec.get("enabled", false)):
			var local_off: Vector3 = cspec["offset"] as Vector3
			var box_sz: Vector3 = cspec["size"] as Vector3
			for i: int in range(count):
				var xf: Transform3D = transforms[i]
				if not xf.is_finite():
					continue
				add_static_box_collider(
					col_parent,
					"%s_Col_%d" % [safe_name, i],
					xf * local_off,
					box_sz,
					xf.basis
				)

	return mmi


# ==============================================================================
# 8. Hierarchy Safety Sanitizer (Zero Forbidden Names + Shadowless Light3D!)
# ==============================================================================

static func _is_real_interactable_node(node: Node) -> bool:
	if not is_instance_valid(node):
		return false
	if (
		node.is_in_group(&"interactable")
		or node.is_in_group(&"hackable")
		or node.is_in_group(&"steam_hatches")
		or node.is_in_group(&"boilerkey_doors")
		or node.is_in_group(&"laser_relays")
		or node.is_in_group(&"callboxes")
		or node.is_in_group(&"blue_light_callboxes")
		or node.is_in_group(&"resonance_pylons")
		or node.is_in_group(&"power_couplers")
	):
		return true

	var sfp: String = node.scene_file_path
	if not sfp.is_empty() and (sfp.begins_with("res://entities/") or sfp.begins_with("res://levels/")):
		return true

	var scr_var: Variant = node.get_script()
	if scr_var is Script:
		var scr_path: String = String((scr_var as Script).resource_path)
		if scr_path.begins_with("res://entities/") or scr_path.begins_with("res://levels/"):
			return true

	return false


static func _is_non_hatch_boilerkey_door(node: Node) -> bool:
	if not is_instance_valid(node):
		return false
	var is_bk: bool = node.is_in_group(&"boilerkey_doors") or node.scene_file_path.ends_with("BoilerKeyDoor.tscn")
	if not is_bk:
		var scr_var: Variant = node.get_script()
		if scr_var is Script:
			is_bk = String((scr_var as Script).resource_path).ends_with("BoilerKeyDoor.gd")
	if not is_bk:
		return false
	var raw_th: Variant = node.get(&"is_tunnel_hatch")
	if raw_th != null and bool(raw_th):
		return false
	var raw_did: Variant = node.get(&"door_id")
	var did: String = (str(raw_did) if raw_did != null else "").to_upper()
	if did.begins_with("HATCH_"):
		return false
	return true


static func _contains_forbidden_token(raw_name: String) -> bool:
	var lower: String = raw_name.to_lower()
	for token: String in _FORBIDDEN_NAME_TOKENS:
		if lower.contains(token):
			return true
	return false


static func sanitize_interior_hierarchy(root: Node) -> int:
	if not is_instance_valid(root) or not (root is Node):
		return 0

	var issues_fixed: int = 0
	var stack: Array[Node] = [root]
	var in_entity_stack: Array[bool] = [_is_real_interactable_node(root)]
	var rename_seq: int = 0

	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		var parent_in_entity: bool = in_entity_stack.pop_back()
		if not is_instance_valid(cur):
			continue

		var inside_entity: bool = parent_in_entity or _is_real_interactable_node(cur)

		if _is_non_hatch_boilerkey_door(cur):
			_seal_boilerkey_door_pocket_blocker(cur)

		if not inside_entity:
			var cur_name: String = String(cur.name)
			if _contains_forbidden_token(cur_name):
				cur.name = "%s_%d" % [_sanitize_node_token(cur_name, "InteriorTrim"), rename_seq]
				rename_seq += 1
				issues_fixed += 1

		if cur is Light3D:
			var light: Light3D = cur as Light3D
			var light_changed: bool = false
			if light.shadow_enabled:
				light.shadow_enabled = false
				light_changed = true
			if not light.distance_fade_enabled:
				light.distance_fade_enabled = true
				light_changed = true
			if light.distance_fade_begin <= 0.0:
				light.distance_fade_begin = 24.0
				light_changed = true
			if light.distance_fade_length <= 0.0:
				light.distance_fade_length = 8.0
				light_changed = true
			if light_changed:
				issues_fixed += 1

		for ch: Node in cur.get_children():
			stack.append(ch)
			in_entity_stack.append(inside_entity)

	return issues_fixed
