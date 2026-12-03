class_name LandmarkBuilders
extends RefCounted
## Procedural 3D architectural builders for the 4 remaining major campus complexes
## (Lawson CS + West Transformer Courtyard, MSEE/Knoy/BIDC + Hollow Garage Bay,
## PMU & Stewart Center + 32.5m Spire & Sable Roost, Birck Nanotech + State St W
## Hollow Checkpoint) and all 5 secondary Purdue landmarks/barricades (BHEE
## Faraday Lab, MATH Tower, Elliott Hall, Purdue Armory & Reamer Garage, and
## Chauncey/Wabash Quarantine Barricade).
##
## Architecture & Invariants (Godot 4.6.3-stable Vulkan Forward+ / Jolt 120 Hz):
##   - Preloads dependencies with non-colliding *Script aliases.
##   - Batches each landmark into 2 cached ArrayMeshes (OpaqueMesh + GlassHoloMesh),
##     caching strictly Resource/ArrayMesh objects (never Nodes).
##   - Zero dynamic lights inside LandmarkBuilders (HDR emissives + AgX + SDFGI).
##   - COLOR.a < 0.99 on all brick/limestone surfaces so shader AO/weather is preserved.
##   - Even segments (8/10/12) on all semicircular add_voussoir_arch calls.
##   - Minimum geometric/collider dimension >= 0.05m; non-coplanar separation >= 0.02m.
##   - All static colliders on PhysicsLayers.WORLD_STATIC (0x01 / 0x00) with scale = ONE
##     and unobstructed hollow drive-through / walkable portals.

const SchemasScript = preload("res://core/Schemas.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")

# Canonical World Coordinates (mirrors Schemas.POS_*)
const POS_LAWSON_CS: Vector3 = SchemasScript.POS_LAWSON_CS
const POS_MSEE_KNOY_BIDC: Vector3 = SchemasScript.POS_MSEE_KNOY_BIDC
const POS_PMU_STEW_COMPLEX: Vector3 = SchemasScript.POS_PMU_STEW_COMPLEX
const POS_BIRCK_NANOTECH: Vector3 = SchemasScript.POS_BIRCK_NANOTECH
const POS_STATE_ST_CHECKPOINT: Vector3 = SchemasScript.POS_STATE_ST_CHECKPOINT
const POS_BHEE_SPAWN: Vector3 = SchemasScript.POS_BHEE_SPAWN
const POS_MATH: Vector3 = SchemasScript.POS_MATH
const POS_ELLIOTT_HALL: Vector3 = SchemasScript.POS_ELLIOTT_HALL
const POS_ARMORY: Vector3 = SchemasScript.POS_ARMORY
const POS_CHAUNCEY_BARRICADE: Vector3 = SchemasScript.POS_CHAUNCEY_BARRICADE

const _BASE_Y: float = -0.25

# Strictly Resource/ArrayMesh cache (never Node references).
static var _mesh_cache: Dictionary = {}


# ==============================================================================
# 1. Public API (Frozen M2B-4 Contract + Additive E2E Single Builders)
# ==============================================================================

static func clear_cache() -> void:
	_mesh_cache.clear()


static func build_all_landmarks() -> Node3D:
	var root := Node3D.new()
	root.name = "CampusLandmarks"
	root.position = Vector3.ZERO
	root.add_child(build_lawson_cs())
	root.add_child(build_msee_knoy_bidc())
	root.add_child(build_pmu_stewart())
	root.add_child(build_birck_and_checkpoint())
	root.add_child(build_secondary_landmarks())
	root.add_child(build_campus_archways())
	return root


static func build_birck_and_checkpoint() -> Node3D:
	var container := Node3D.new()
	container.name = "BirckAndStateStCheckpoint"
	container.position = Vector3.ZERO
	container.add_child(build_birck_nanotech())
	container.add_child(build_state_st_checkpoint())
	return container


static func build_secondary_landmarks() -> Node3D:
	var container := Node3D.new()
	container.name = "SecondaryLandmarks"
	container.position = Vector3.ZERO
	container.add_child(build_bhee())
	container.add_child(build_math())
	container.add_child(build_elliott())
	container.add_child(build_armory())
	container.add_child(build_wabash_barricade())
	return container


static func build_secondary_structures() -> Node3D:
	return build_secondary_landmarks()


# ==============================================================================
# 2. Shared Surface Batching & Architectural Motif Helpers
# ==============================================================================

static func _new_batch() -> Dictionary:
	return {
		"opaque": {},
		"opaque_smooth": {},
		"glass": {},
		"glass_smooth": {},
	}


static func _get_st(batch: Dictionary, bucket: String, key: StringName) -> SurfaceTool:
	var map: Dictionary = batch[bucket]
	if map.has(key):
		return map[key] as SurfaceTool
	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	map[key] = st
	return st


static func _st_opaque(batch: Dictionary, mat_key: StringName, smooth: bool = false) -> SurfaceTool:
	return _get_st(batch, "opaque_smooth" if smooth else "opaque", mat_key)


static func _st_glass(batch: Dictionary, mat_key: StringName, smooth: bool = false) -> SurfaceTool:
	return _get_st(batch, "glass_smooth" if smooth else "glass", mat_key)


static func _resolve_material(mat_key: StringName) -> Material:
	match mat_key:
		&"brick":
			return MaterialLibraryScript.get_purdue_brick(&"default")
		&"brick_weathered":
			return MaterialLibraryScript.get_purdue_brick(&"weathered")
		&"brick_dark":
			return MaterialLibraryScript.get_purdue_brick(&"dark")
		&"brick_corrupt":
			return MaterialLibraryScript.get_purdue_brick(&"corrupted")
		&"limestone":
			return MaterialLibraryScript.get_indiana_limestone(&"default")
		&"limestone_trim":
			return MaterialLibraryScript.get_indiana_limestone(&"trim")
		&"limestone_portico":
			return MaterialLibraryScript.get_indiana_limestone(&"portico")
		&"limestone_weathered":
			return MaterialLibraryScript.get_indiana_limestone(&"weathered")
		&"dark_metal":
			return _get_landmark_dark_metal_material()
		&"bronze":
			return MaterialLibraryScript.get_bronze_gold_metal()
		&"concrete":
			return MaterialLibraryScript.get_sidewalk_concrete()
		&"cyber":
			return MaterialLibraryScript.get_cyber_corruption(0.75, 7.0)
		&"cyber_high":
			return MaterialLibraryScript.get_cyber_corruption(0.88, 8.2)
		&"win_gold":
			return _get_landmark_window_material(true)
		&"win_cyan":
			return _get_landmark_window_material(false)
		&"clock_glow":
			return MaterialLibraryScript.get_clock_face_glow()
		&"cryo_ice":
			return MaterialLibraryScript.get_cryo_ice()
		&"glass_lit":
			return _get_landmark_glass_material(true)
		&"glass_dark":
			return _get_landmark_glass_material(false)
		&"holo_gold":
			return MaterialLibraryScript.get_hologram_gold()
		&"holo_cyan":
			return MaterialLibraryScript.get_hologram_cyan()
		&"holo_crimson":
			return MaterialLibraryScript.get_hologram_crimson()
		&"emissive_gold":
			return MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.78, 0.24), 5.0)
		&"emissive_cyan":
			return MaterialLibraryScript.get_emissive_accent(Color(0.18, 0.90, 1.0), 4.8)
		&"emissive_crimson":
			return MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.16, 0.18), 5.5)
		_:
			return MaterialLibraryScript.get_dark_metal()


static func _get_landmark_window_no_ssr_shader(base_shader: Shader) -> Shader:
	var cache_key: StringName = &"landmark_window_no_ssr_shader"
	if _mesh_cache.has(cache_key):
		var cached: Shader = _mesh_cache[cache_key] as Shader
		if cached != null:
			return cached
	if base_shader == null:
		return null
	var src: String = base_shader.code
	if src.is_empty():
		return base_shader
	var target_a: String = "float wet_rough = clamp(glass_roughness * mix(1.0, 0.68, rain_w) - rain_streak * 0.025, 0.03, 0.40);"
	var target_b: String = "ROUGHNESS = mix(mix(wet_rough, 0.36, mullion_mask), 0.24, flat_fallback);"
	if src.contains(target_a) and src.contains(target_b):
		var patched: String = src.replace(
			target_a,
			"float wet_rough = clamp(glass_roughness * mix(1.0, 0.68, rain_w) - rain_streak * 0.025, 0.58, 0.76);"
		).replace(
			target_b,
			"ROUGHNESS = mix(mix(wet_rough, 0.60, mullion_mask), 0.60, flat_fallback);"
		).replace(
			"float fresnel = 0.04 + 0.96 * pow(max(1.0 - ndotv, 1e-5), 5.0);",
			"float _f1 = max(1.0 - ndotv, 0.0); float _f2 = _f1 * _f1; float fresnel = 0.04 + 0.96 * (_f2 * _f2 * _f1);"
		).replace(
			"pow(max(r_up, 1e-5), 0.55)",
			"sqrt(max(r_up, 1e-5))"
		).replace(
			"exp(-abs(R_w.y) * 8.5)",
			"(1.0 / (1.0 + abs(R_w.y) * 8.5))"
		)
		if patched != src:
			var sh := Shader.new()
			sh.code = patched
			_mesh_cache[cache_key] = sh
			return sh
	return base_shader


static func _get_landmark_window_material(warm_gold: bool) -> Material:
	var cache_key: StringName = &"landmark_win_gold_nossr" if warm_gold else &"landmark_win_cyan_nossr"
	if _mesh_cache.has(cache_key):
		var cached: Material = _mesh_cache[cache_key] as Material
		if cached != null:
			return cached
	var base_mat: Material = MaterialLibraryScript.get_window_lit(warm_gold)
	if base_mat is ShaderMaterial:
		var smat: ShaderMaterial = (base_mat as ShaderMaterial).duplicate(false) as ShaderMaterial
		smat.shader = _get_landmark_window_no_ssr_shader(smat.shader)
		smat.set_shader_parameter(&"glass_roughness", 0.85)
		_mesh_cache[cache_key] = smat
		return smat
	return base_mat


static func _get_landmark_dark_metal_material() -> Material:
	var cache_key: StringName = &"landmark_dark_metal_anodized"
	if _mesh_cache.has(cache_key):
		var cached: Material = _mesh_cache[cache_key] as Material
		if cached != null:
			return cached
	var base_mat: StandardMaterial3D = MaterialLibraryScript.get_dark_metal()
	if base_mat != null:
		var dup: StandardMaterial3D = base_mat.duplicate(false) as StandardMaterial3D
		dup.roughness_texture = null
		dup.roughness = 0.62
		dup.clearcoat_enabled = false
		_mesh_cache[cache_key] = dup
		return dup
	return base_mat


static func _get_landmark_glass_material(emissive_interior: bool) -> Material:
	var cache_key: StringName = &"landmark_glass_lit_cullback" if emissive_interior else &"landmark_glass_dark_cullback"
	if _mesh_cache.has(cache_key):
		var cached: Material = _mesh_cache[cache_key] as Material
		if cached != null:
			return cached
	var base_mat: StandardMaterial3D = MaterialLibraryScript.get_glass_atrium(emissive_interior)
	if base_mat != null:
		var dup: StandardMaterial3D = base_mat.duplicate(false) as StandardMaterial3D
		dup.cull_mode = BaseMaterial3D.CULL_BACK
		dup.roughness = 0.58
		_mesh_cache[cache_key] = dup
		return dup
	return base_mat


static func _commit_batch(cache_key: StringName, batch: Dictionary) -> Dictionary:
	var opaque_mesh: ArrayMesh = ArrayMesh.new()
	var opaque_flat: Dictionary = batch["opaque"]
	for k: StringName in opaque_flat.keys():
		ArchPrimitivesScript.commit_surface(
			opaque_flat[k] as SurfaceTool,
			_resolve_material(k),
			opaque_mesh,
			false
		)
	var opaque_smooth: Dictionary = batch["opaque_smooth"]
	for k: StringName in opaque_smooth.keys():
		ArchPrimitivesScript.commit_surface(
			opaque_smooth[k] as SurfaceTool,
			_resolve_material(k),
			opaque_mesh,
			true,
			38.0
		)

	var glass_mesh: ArrayMesh = ArrayMesh.new()
	var glass_flat: Dictionary = batch["glass"]
	for k: StringName in glass_flat.keys():
		ArchPrimitivesScript.commit_surface(
			glass_flat[k] as SurfaceTool,
			_resolve_material(k),
			glass_mesh,
			false
		)
	var glass_smooth: Dictionary = batch["glass_smooth"]
	for k: StringName in glass_smooth.keys():
		ArchPrimitivesScript.commit_surface(
			glass_smooth[k] as SurfaceTool,
			_resolve_material(k),
			glass_mesh,
			true,
			38.0
		)

	var pack: Dictionary = {
		"opaque": opaque_mesh,
		"glass": glass_mesh,
	}
	_mesh_cache[cache_key] = pack
	return pack


static func _attach_cached_meshes(parent: Node3D, pack: Dictionary, prefix: String) -> void:
	var op_mesh: ArrayMesh = pack.get("opaque", null) as ArrayMesh
	if op_mesh != null and op_mesh.get_surface_count() > 0:
		var mi_op: MeshInstance3D = ArchPrimitivesScript.create_mesh_instance(
			prefix + "OpaqueMesh",
			op_mesh,
			Vector3.ZERO,
			parent
		)
		mi_op.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi_op.gi_mode = GeometryInstance3D.GI_MODE_STATIC

	var gl_mesh: ArrayMesh = pack.get("glass", null) as ArrayMesh
	if gl_mesh != null and gl_mesh.get_surface_count() > 0:
		var mi_gl: MeshInstance3D = ArchPrimitivesScript.create_mesh_instance(
			prefix + "GlassHoloMesh",
			gl_mesh,
			Vector3.ZERO,
			parent
		)
		mi_gl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi_gl.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


static func _vc(ao: float, weather: float, corruption: float = 0.0, sub_id: float = 0.0) -> Color:
	# Strictly keep alpha <= 0.50 (< 0.99 shader default-white guard).
	return ArchPrimitivesScript.encode_vcolor(ao, weather, corruption, clampf(sub_id, 0.0, 0.50))


static func _basis_for_normal(normal_dir: Vector3) -> Basis:
	var fwd: Vector3 = normal_dir.normalized()
	if not fwd.is_finite() or fwd.length_squared() < 0.5:
		fwd = Vector3.FORWARD
	var up: Vector3 = Vector3.UP
	var right: Vector3 = up.cross(fwd)
	if right.length_squared() < 1e-4:
		right = Vector3.RIGHT
	right = right.normalized()
	up = fwd.cross(right).normalized()
	return Basis(right, up, fwd)


## Emits a grounded architectural volume with proud limestone watertable, brick/limestone
## shaft, intermediate belt course, corbeled cornice crown, and dark-metal parapet coping.
static func _add_masonry_wing(
	batch: Dictionary,
	x0: float,
	x1: float,
	z0: float,
	z1: float,
	y_bot: float,
	y_top: float,
	brick_mat: StringName = &"brick",
	trim_mat: StringName = &"limestone_trim",
	corruption: float = 0.0,
	include_watertable: bool = true,
	include_cornice: bool = true,
	wt_y_delta: float = 0.0,
	wt_outset_delta: float = 0.0
) -> void:
	var w: float = maxf(x1 - x0, 0.2)
	var d: float = maxf(z1 - z0, 0.2)
	var cx: float = 0.5 * (x0 + x1)
	var cz: float = 0.5 * (z0 + z1)

	var shaft_bot: float = y_bot
	if include_watertable and (y_top - y_bot) > 3.2:
		var wt_top: float = maxf(y_bot + 1.55, 1.30) + wt_y_delta
		var wt_h: float = wt_top - y_bot
		var wt_out: float = maxf(0.30 + wt_outset_delta, 0.14)
		var cap_out: float = maxf(0.44 + wt_outset_delta, 0.24)
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, trim_mat),
			Vector3(cx, y_bot + 0.5 * wt_h, cz),
			Vector3(w + wt_out, wt_h, d + wt_out),
			_vc(0.60, 0.42, corruption * 0.5, 0.10),
			_vc(0.88, 0.20, corruption * 0.3, 0.10)
		)
		# Beveled limestone watertable cap ledge (non-coplanar proud step)
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, trim_mat),
			Vector3(cx, wt_top + 0.09, cz),
			Vector3(w + cap_out, 0.18, d + cap_out),
			_vc(0.72, 0.30, 0.0, 0.15),
			_vc(0.98, 0.10, 0.0, 0.15)
		)
		shaft_bot = wt_top + 0.18

	var cornice_h: float = 0.84 if (include_cornice and (y_top - shaft_bot) > 2.4) else 0.0
	var shaft_top: float = maxf(y_top - cornice_h, shaft_bot + 0.2)
	var shaft_h: float = shaft_top - shaft_bot

	ArchPrimitivesScript.add_box(
		_st_opaque(batch, brick_mat),
		Vector3(cx, shaft_bot + 0.5 * shaft_h, cz),
		Vector3(w, shaft_h, d),
		_vc(0.66, 0.32, corruption, 0.05),
		_vc(0.96, 0.10, corruption * 0.65, 0.05)
	)

	# Intermediate limestone belt course on tall wings
	if shaft_h >= 8.0:
		var belt_y: float = shaft_bot + shaft_h * 0.48
		var belt_out: float = maxf(0.24 + wt_outset_delta * 0.5, 0.14)
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, trim_mat),
			Vector3(cx, belt_y, cz),
			Vector3(w + belt_out, 0.34, d + belt_out),
			_vc(0.72, 0.28, 0.0, 0.20),
			_vc(0.96, 0.10, 0.0, 0.20)
		)

	if cornice_h > 0.0:
		ArchPrimitivesScript.add_corbeled_cornice(
			_st_opaque(batch, trim_mat),
			Vector3(cx, shaft_top, cz),
			Vector2(w, d),
			3,
			cornice_h / 3.0,
			0.20,
			_vc(0.80, 0.24, 0.0, 0.25)
		)
		# Dark-metal roof parapet coping rim sitting atop cornice (top at y_top + 0.20)
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"dark_metal"),
			Vector3(cx, y_top + 0.10, cz),
			Vector3(w + 1.05, 0.20, d + 1.05),
			_vc(0.65, 0.22, 0.0, 0.30),
			_vc(0.92, 0.10, 0.0, 0.30)
		)


## Emits a non-coplanar recessed lit window pane + proud mullion grid on any vertical wall.
static func _add_window_unit(
	batch: Dictionary,
	wall_point: Vector3,
	normal_dir: Vector3,
	width: float,
	height: float,
	cols: int,
	rows: int,
	warm_gold: bool = true,
	frame_mat: StringName = &"limestone_trim",
	glass_overlay: bool = false
) -> void:
	var n: Vector3 = normal_dir.normalized()
	var basis: Basis = _basis_for_normal(n)
	var pane_mat: StringName = &"win_gold" if warm_gold else &"win_cyan"
	# Lit pane box: thickness 0.06m centered at +0.05m -> [0.02, 0.08] (strictly clear of wall & frame)
	ArchPrimitivesScript.add_box(
		_st_opaque(batch, pane_mat),
		wall_point + n * 0.05,
		Vector3(maxf(width - 0.22, 0.18), maxf(height - 0.22, 0.18), 0.06),
		_vc(0.90, 0.05, 0.0, 0.35),
		_vc(1.00, 0.00, 0.0, 0.35),
		1.0,
		basis
	)
	# Mullion grid: frame_depth 0.24m centered at +0.22m -> outer [0.10, 0.34],
	# mullions [0.112, 0.280], transoms [0.1216, 0.2704] (all parallel faces >= 0.0096m apart!)
	ArchPrimitivesScript.add_window_mullion_grid(
		_st_opaque(batch, frame_mat),
		wall_point + n * 0.22,
		width,
		height,
		cols,
		rows,
		0.24,
		0.09,
		n,
		_vc(0.76, 0.20, 0.0, 0.25)
	)
	if glass_overlay:
		# Strictly inset inside inner_w/inner_h (width - 0.18) and depth [0.155, 0.205]
		ArchPrimitivesScript.add_box(
			_st_glass(batch, &"glass_lit"),
			wall_point + n * 0.18,
			Vector3(maxf(width - 0.24, 0.16), maxf(height - 0.24, 0.16), 0.05),
			_vc(0.90, 0.0, 0.0, 0.40),
			_vc(1.00, 0.0, 0.0, 0.40),
			1.0,
			basis
		)


## Populates a rhythmic multi-story facade array of mullioned windows along a wall face.
static func _add_window_facade_grid(
	batch: Dictionary,
	face_center: Vector3,
	normal_dir: Vector3,
	span_len: float,
	bay_count: int,
	floor_ys: Array[float],
	win_w: float,
	win_h: float,
	cols: int,
	rows: int,
	warm_gold: bool = true,
	frame_mat: StringName = &"limestone_trim",
	alternate_cyan_mod: int = 0
) -> void:
	var n: Vector3 = normal_dir.normalized()
	var basis: Basis = _basis_for_normal(n)
	var right: Vector3 = basis.x
	var safe_bays: int = maxi(bay_count, 1)
	var step: float = span_len / float(safe_bays)
	var start_u: float = -0.5 * span_len + 0.5 * step
	for fi: int in range(floor_ys.size()):
		var fy: float = floor_ys[fi]
		for bi: int in range(safe_bays):
			var u: float = start_u + float(bi) * step
			var use_gold: bool = warm_gold
			if alternate_cyan_mod > 0 and ((bi + fi) % alternate_cyan_mod) == 0:
				use_gold = not warm_gold
			var pt := Vector3(face_center.x + right.x * u, fy, face_center.z + right.z * u)
			_add_window_unit(batch, pt, n, win_w, win_h, cols, rows, use_gold, frame_mat)


## Emits a proud cyber-corruption circuit strip (>= 0.04m clear of wall face).
static func _add_cyber_strip(
	batch: Dictionary,
	wall_point: Vector3,
	normal_dir: Vector3,
	width: float,
	height: float,
	thickness: float = 0.10,
	high_energy: bool = false
) -> void:
	var n: Vector3 = normal_dir.normalized()
	var basis: Basis = _basis_for_normal(n)
	var t: float = maxf(thickness, 0.06)
	var mat_key: StringName = &"cyber_high" if high_energy else &"cyber"
	# Back sits at +0.04m proud of masonry wall to avoid displacement Z-fighting.
	ArchPrimitivesScript.add_box(
		_st_opaque(batch, mat_key),
		wall_point + n * (0.04 + 0.5 * t),
		Vector3(maxf(width, 0.08), maxf(height, 0.08), t),
		_vc(0.75, 0.15, 0.88, 0.45),
		_vc(1.00, 0.05, 0.96, 0.45),
		1.0,
		basis
	)


## Emits a rooftop mechanical penthouse + cooling louver unit.
static func _add_rooftop_hvac(batch: Dictionary, center_base: Vector3, size: Vector3) -> void:
	ArchPrimitivesScript.add_box(
		_st_opaque(batch, &"dark_metal"),
		center_base + Vector3(0.0, 0.5 * size.y, 0.0),
		size,
		_vc(0.62, 0.30, 0.0, 0.35),
		_vc(0.92, 0.12, 0.0, 0.35)
	)
	ArchPrimitivesScript.add_box(
		_st_opaque(batch, &"bronze"),
		center_base + Vector3(0.0, size.y + 0.09, 0.0),
		Vector3(size.x + 0.24, 0.18, size.z + 0.24),
		_vc(0.75, 0.18, 0.0, 0.40),
		_vc(0.98, 0.06, 0.0, 0.40)
	)


## Emits a pitched dark-slate roof ridge + matching limestone gabled ends.
static func _add_gabled_roof(
	batch: Dictionary,
	cx: float,
	cz: float,
	y_eave: float,
	span_x: float,
	span_z: float,
	ridge_rise: float,
	ridge_along_x: bool = true
) -> void:
	var top_sz: Vector2 = Vector2(maxf(span_x - 0.8, 0.4), 0.36) if ridge_along_x else Vector2(0.36, maxf(span_z - 0.8, 0.4))
	ArchPrimitivesScript.add_tapered_prism(
		_st_opaque(batch, &"dark_metal"),
		Vector3(cx, y_eave, cz),
		Vector2(span_x + 0.9, span_z + 0.9),
		top_sz,
		ridge_rise,
		_vc(0.58, 0.35, 0.0, 0.30),
		_vc(0.94, 0.12, 0.0, 0.30)
	)
	# Bronze ridge crest cap along apex
	var crest_sz: Vector3 = Vector3(maxf(span_x - 0.6, 0.5), 0.24, 0.44) if ridge_along_x else Vector3(0.44, 0.24, maxf(span_z - 0.6, 0.5))
	ArchPrimitivesScript.add_box(
		_st_opaque(batch, &"bronze"),
		Vector3(cx, y_eave + ridge_rise + 0.12, cz),
		crest_sz,
		_vc(0.78, 0.15, 0.0, 0.40),
		_vc(1.00, 0.05, 0.0, 0.40)
	)


## Emits a classic gabled roof dormer with warm lit window facing normal_dir.
static func _add_dormer(
	batch: Dictionary,
	base_pos: Vector3,
	normal_dir: Vector3,
	width: float = 2.6,
	height: float = 2.4,
	depth: float = 2.4
) -> void:
	var n: Vector3 = normal_dir.normalized()
	var basis: Basis = _basis_for_normal(n)
	ArchPrimitivesScript.add_box(
		_st_opaque(batch, &"brick_weathered"),
		base_pos + Vector3(0.0, 0.5 * height, 0.0),
		Vector3(width, height, depth),
		_vc(0.68, 0.28, 0.0, 0.10),
		_vc(0.94, 0.12, 0.0, 0.10),
		1.0,
		basis
	)
	ArchPrimitivesScript.add_gabled_pediment(
		_st_opaque(batch, &"limestone_trim"),
		base_pos + Vector3(0.0, height, 0.0),
		width + 0.30,
		1.15,
		depth + 0.36,
		n,
		_vc(0.84, 0.18, 0.0, 0.20)
	)
	_add_window_unit(
		batch,
		base_pos + Vector3(0.0, 0.52 * height, 0.0) + n * (0.5 * depth),
		n,
		width - 0.72,
		height - 0.68,
		2,
		2,
		true,
		&"limestone_trim"
	)


## Emits a stepped walkable exterior stair flight (visual geometry + Jolt step colliders).
static func _add_stair_flight(
	batch: Dictionary,
	parent: Node3D,
	collider_prefix: String,
	start_pos: Vector3,
	run_dir: Vector3,
	width: float,
	total_run: float,
	total_rise: float,
	step_count: int
) -> void:
	var dir_h: Vector3 = Vector3(run_dir.x, 0.0, run_dir.z).normalized()
	if dir_h.length_squared() < 0.5:
		dir_h = Vector3.FORWARD
	var basis: Basis = _basis_for_normal(dir_h)
	var steps: int = clampi(step_count, 4, 24)
	var step_d: float = maxf(total_run / float(steps), 0.28)
	var step_h: float = maxf(total_rise / float(steps), 0.15)
	var st_metal: SurfaceTool = _st_opaque(batch, &"dark_metal")
	var st_conc: SurfaceTool = _st_opaque(batch, &"concrete")

	for i: int in range(steps):
		var frac_z: float = (float(i) + 0.5) * step_d
		var y_top: float = start_pos.y + float(i + 1) * step_h
		var tread_h: float = maxf(step_h, 0.18)
		var tread_d: float = (step_d + 0.02) if (i < steps - 1) else step_d
		var tread_c := Vector3(
			start_pos.x + dir_h.x * frac_z,
			y_top - 0.5 * tread_h,
			start_pos.z + dir_h.z * frac_z
		)
		ArchPrimitivesScript.add_box(
			st_conc,
			tread_c,
			Vector3(width, tread_h, tread_d),
			_vc(0.65, 0.28, 0.0, 0.20),
			_vc(0.92, 0.12, 0.0, 0.20),
			1.0,
			basis
		)

	# Side stringers + handrail posts (posts 0.06m wide -> strictly inset 0.01m inside 0.08m handrail!)
	var mid_run: Vector3 = start_pos + dir_h * (0.5 * total_run) + Vector3(0.0, 0.5 * total_rise, 0.0)
	var slope_len: float = sqrt(total_run * total_run + total_rise * total_rise)
	var pitch: float = atan2(total_rise, total_run)
	var slope_basis: Basis = basis * Basis(Vector3.RIGHT, -pitch)
	for side: float in [-1.0, 1.0]:
		var side_off: Vector3 = basis.x * (side * (0.5 * width + 0.08))
		ArchPrimitivesScript.add_box(
			st_metal,
			mid_run + side_off,
			Vector3(0.14, 0.34, slope_len),
			_vc(0.62, 0.22, 0.0, 0.35),
			_vc(0.90, 0.10, 0.0, 0.35),
			1.0,
			slope_basis
		)
		ArchPrimitivesScript.add_box(
			st_metal,
			mid_run + side_off + Vector3(0.0, 1.02, 0.0),
			Vector3(0.08, 0.08, slope_len),
			_vc(0.75, 0.15, 0.0, 0.40),
			_vc(0.96, 0.05, 0.0, 0.40),
			1.0,
			slope_basis
		)
		for pi: int in range(3):
			var pf: float = 0.08 + float(pi) * 0.42
			var post_base: Vector3 = start_pos + dir_h * (pf * total_run) + Vector3(0.0, pf * total_rise + 0.50, 0.0) + side_off
			ArchPrimitivesScript.add_box(
				st_metal,
				post_base,
				Vector3(0.06, 0.96, 0.06),
				_vc(0.65, 0.20, 0.0, 0.35),
				_vc(0.92, 0.08, 0.0, 0.35),
				1.0,
				basis
			)

	# Smooth walkable inclined Jolt collider ramp for seamless CharacterBody3D climbing
	if parent != null:
		ArchPrimitivesScript.create_static_box_collider(
			collider_prefix,
			mid_run - Vector3(0.0, 0.18, 0.0),
			Vector3(width, 0.36, slope_len),
			parent,
			slope_basis
		)


static func _add_box_col(parent: Node3D, col_name: String, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float) -> void:
	ArchPrimitivesScript.create_static_box_collider(
		col_name,
		Vector3(0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.5 * (z0 + z1)),
		Vector3(maxf(x1 - x0, 0.05), maxf(y1 - y0, 0.05), maxf(z1 - z0, 0.05)),
		parent
	)


# ==============================================================================
# 3. Major Landmark 1 — Lawson CS (LWSN) + West Transformer Courtyard
#    Position: (-245, 0, -45) | World X[-284,-210], Z[-88,-34], Y[-0.25,+19.5]
# ==============================================================================

static func build_lawson_cs() -> Node3D:
	var root := Node3D.new()
	root.name = "LawsonCS"
	root.position = POS_LAWSON_CS

	var cache_key: StringName = &"landmark:lawson_cs"
	var pack: Dictionary
	if _mesh_cache.has(cache_key):
		pack = _mesh_cache[cache_key]
	else:
		var batch: Dictionary = _new_batch()

		# 1. North Brick & Limestone Main CS Block: local X[-11,+34], Z[-42,-14], H=18.2m
		_add_masonry_wing(batch, -11.0, 34.0, -42.0, -14.0, _BASE_Y, 18.2, &"brick", &"limestone_trim", 0.0)

		# East Curved-Style Modern Glass Atrium Pavilion (facing N. University St): local X[+26,+34.8], Z[-36,-14.5]
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"dark_metal"),
			Vector3(34.4, 8.9, -25.25),
			Vector3(0.70, 17.8, 21.0),
			_vc(0.60, 0.25, 0.0, 0.30),
			_vc(0.92, 0.10, 0.0, 0.30)
		)
		ArchPrimitivesScript.add_box(
			_st_glass(batch, &"glass_lit"),
			Vector3(34.86, 8.9, -25.25),
			Vector3(0.14, 15.8, 19.6),
			_vc(0.90, 0.0, 0.0, 0.40),
			_vc(1.00, 0.0, 0.0, 0.40)
		)
		# Vertical steel atrium mullions (strictly proud of glass at X=34.96..35.06)
		for mi: int in range(7):
			var mz: float = -34.6 + float(mi) * 3.12
			ArchPrimitivesScript.add_box(
				_st_opaque(batch, &"bronze"),
				Vector3(35.00, 8.9, mz),
				Vector3(0.14, 16.4, 0.16),
				_vc(0.75, 0.15, 0.0, 0.35),
				_vc(0.98, 0.05, 0.0, 0.35)
			)

		# Solar-louvered steel rooftop canopy sitting cleanly ON North CS coping (Y=18.40..19.51m)
		for pi: int in range(5):
			var px: float = -7.0 + float(pi) * 9.5
			ArchPrimitivesScript.add_box(
				_st_opaque(batch, &"dark_metal"),
				Vector3(px, 18.88, -28.0),
				Vector3(0.40, 0.96, 22.0),
				_vc(0.65, 0.22, 0.0, 0.35),
				_vc(0.92, 0.10, 0.0, 0.35)
			)
		for li: int in range(9):
			var lz: float = -38.0 + float(li) * 2.5
			ArchPrimitivesScript.add_box(
				_st_opaque(batch, &"dark_metal"),
				Vector3(11.5, 19.44, lz),
				Vector3(41.0, 0.14, 1.35),
				_vc(0.68, 0.20, 0.0, 0.35),
				_vc(0.95, 0.08, 0.0, 0.35)
			)
		# Rooftop HVAC strictly between solar canopy piers (pi=1 at X=2.5, pi=2 at X=12.0 -> 0 pier overlap!)
		_add_rooftop_hvac(batch, Vector3(7.25, 18.40, -32.0), Vector3(7.8, 1.25, 7.0))

		# Facade windows on North Wing (North -Z, West -X, South +Z upper)
		_add_window_facade_grid(batch, Vector3(11.5, 0.0, -42.0), Vector3.FORWARD, 38.0, 8, [4.0, 8.6, 13.4], 3.1, 2.8, 3, 2, true, &"dark_metal", 3)
		_add_window_facade_grid(batch, Vector3(-11.0, 0.0, -28.0), Vector3.LEFT, 22.0, 4, [4.0, 8.6, 13.4], 3.4, 2.8, 3, 2, false, &"dark_metal", 2)
		_add_window_facade_grid(batch, Vector3(23.0, 0.0, -14.0), Vector3.BACK, 18.0, 4, [4.2, 8.8, 13.4], 3.0, 2.7, 3, 2, true, &"limestone_trim", 3)

		# 2. South-West Commons Wing with Open 2F Terrace at (0, 5.5, 0) for Socket_Log_BS03
		#    SE notch X[+14,+35], Z[-2,+11] completely open for HATCH_LWSN (+20, 0, +5)!
		#    1F Commons Core: X[-10.96,+12], Z[-14,+10], Y[-0.29,+5.20] (strictly below 5.26..5.50 terrace slab!)
		_add_masonry_wing(batch, -10.96, 12.0, -14.0, 10.0, _BASE_Y - 0.04, 5.20, &"brick_weathered", &"limestone_trim", 0.0, true, false, 0.04, -0.04)
		# Walkable 2F Concrete/Limestone Terrace Deck capping 1F at Y = 5.26..5.50 (0.06m above 1F brick top!)
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"limestone"),
			Vector3(0.5, 5.38, -2.0),
			Vector3(23.4, 0.24, 24.4),
			_vc(0.74, 0.22, 0.0, 0.15),
			_vc(0.96, 0.08, 0.0, 0.15)
		)
		# Terrace metal/glass safety railing around South (+Z=9.95) & East (+X=11.95, Z in [-3.0,+9.88])
		# leaving Z in [-8.0, -3.0] cleanly open for exterior stair arrival!
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(0.5, 6.50, 9.95), Vector3(23.0, 0.10, 0.12), _vc(0.75, 0.12, 0.0, 0.35), _vc(0.95, 0.05, 0.0, 0.35))
		ArchPrimitivesScript.add_box(_st_glass(batch, &"glass_dark"), Vector3(0.5, 6.00, 9.95), Vector3(22.6, 0.88, 0.06), _vc(0.85, 0.0, 0.0, 0.40), _vc(1.0, 0.0, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(11.95, 6.50, 3.44), Vector3(0.12, 0.10, 12.88), _vc(0.75, 0.12, 0.0, 0.35), _vc(0.95, 0.05, 0.0, 0.35))
		ArchPrimitivesScript.add_box(_st_glass(batch, &"glass_dark"), Vector3(11.95, 6.00, 3.44), Vector3(0.06, 0.88, 12.48), _vc(0.85, 0.0, 0.0, 0.40), _vc(1.0, 0.0, 0.0, 0.40))
		# Upper 3F Cantilevered Server Lab Block over North half of Terrace (Z[-14,-4.5], Y[9.2,17.2])
		# Intentionally corrupted server vault accent (brick_corrupt, COLOR.b = 0.32)
		_add_masonry_wing(batch, -10.5, 11.5, -14.0, -4.5, 9.2, 17.2, &"brick_corrupt", &"limestone_trim", 0.32, false, true)
		_add_window_facade_grid(batch, Vector3(0.5, 0.0, -4.5), Vector3.BACK, 18.0, 4, [12.8], 3.2, 3.0, 3, 2, false, &"dark_metal")
		# Support steel columns under cantilever at Z=-5.2 (leaving (0,5.5,0) wide open!)
		for sx: float in [-8.5, 8.5]:
			ArchPrimitivesScript.add_cylinder(
				_st_opaque(batch, &"dark_metal", true),
				Vector3(sx, 5.5, -5.2),
				0.34, 0.34, 3.7, 12, true, true,
				_vc(0.65, 0.25, 0.0, 0.35),
				_vc(0.95, 0.08, 0.0, 0.35)
			)
		# Cyber-corruption server conduits pulsing along Lawson West/South masonry
		_add_cyber_strip(batch, Vector3(-11.0, 11.5, -9.2), Vector3.LEFT, 0.45, 13.0, 0.12, true)
		_add_cyber_strip(batch, Vector3(12.0, 2.8, -2.0), Vector3.RIGHT, 18.0, 0.35, 0.10, false)
		_add_window_facade_grid(batch, Vector3(0.5, 0.0, 10.0), Vector3.BACK, 18.0, 4, [3.1], 3.0, 2.4, 3, 2, true, &"dark_metal")

		# 3. West HV Cryo-Transformer Courtyard: local X[-38,-12], Z[-18,+10]
		# Concrete courtyard pad (Y[-0.22, +0.05], strictly clear underground of -0.25/-0.29!)
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"concrete"),
			Vector3(-25.0, -0.085, -4.0),
			Vector3(26.5, 0.27, 28.0),
			_vc(0.62, 0.35, 0.0, 0.10),
			_vc(0.84, 0.22, 0.0, 0.10)
		)
		# Perimeter Security Fence Piers & Rails along West (X=-38), North (Z=-17.5), South (Z=+9.5)
		var fence_posts: Array[Vector3] = [
			Vector3(-38.0, 0.0, -17.5), Vector3(-38.0, 0.0, -9.0), Vector3(-38.0, 0.0, 0.0), Vector3(-38.0, 0.0, 9.5),
			Vector3(-30.0, 0.0, -17.5), Vector3(-21.0, 0.0, -17.5), Vector3(-13.0, 0.0, -17.5),
			Vector3(-30.0, 0.0, 9.5), Vector3(-21.0, 0.0, 9.5), Vector3(-13.0, 0.0, 9.5),
		]
		for fp: Vector3 in fence_posts:
			ArchPrimitivesScript.add_box(
				_st_opaque(batch, &"concrete"),
				fp + Vector3(0.0, 0.45, 0.0),
				Vector3(0.55, 1.15, 0.55),
				_vc(0.62, 0.35, 0.0, 0.15),
				_vc(0.88, 0.18, 0.0, 0.15)
			)
			ArchPrimitivesScript.add_box(
				_st_opaque(batch, &"dark_metal"),
				fp + Vector3(0.0, 1.95, 0.0),
				Vector3(0.20, 2.20, 0.20),
				_vc(0.65, 0.20, 0.0, 0.35),
				_vc(0.92, 0.08, 0.0, 0.35)
			)
		# Fence horizontal bars (N/S rails stop cleanly at X=-37.90 inside West posts -> 0 corner coplanarity!)
		for ry: float in [1.15, 2.15, 2.95]:
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(-38.0, ry, -4.0), Vector3(0.10, 0.10, 26.8), _vc(0.7, 0.15, 0.0, 0.35), _vc(0.9, 0.08, 0.0, 0.35))
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(-25.45, ry, -17.5), Vector3(24.9, 0.10, 0.10), _vc(0.7, 0.15, 0.0, 0.35), _vc(0.9, 0.08, 0.0, 0.35))
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(-25.45, ry, 9.5), Vector3(24.9, 0.10, 0.10), _vc(0.7, 0.15, 0.0, 0.35), _vc(0.9, 0.08, 0.0, 0.35))

		# 3 Detailed HV Cryo-Transformer Banks at (-20,0,-11), (-20,0,0), (-30,0,0)
		var tf_positions: Array[Vector3] = [
			Vector3(-20.0, 0.0, -11.0),
			Vector3(-20.0, 0.0, 0.0),
			Vector3(-30.0, 0.0, 0.0),
		]
		for tp: Vector3 in tf_positions:
			_add_hv_transformer_bank(batch, tp)

		# Overhead power busbar gantry connecting the 3 transformers into Lawson main building
		# N-S busbar rests cleanly ON TOP of E-W busbars (Y=5.03 vs 4.85 -> 0 crossing coplanarity!)
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"bronze"), Vector3(-25.0, 4.85, 0.0), Vector3(11.0, 0.18, 0.18), _vc(0.78, 0.12, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"bronze"), Vector3(-20.0, 5.03, -5.5), Vector3(0.18, 0.18, 12.0), _vc(0.78, 0.12, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"bronze"), Vector3(-15.5, 4.85, -5.5), Vector3(9.5, 0.18, 0.18), _vc(0.78, 0.12, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_glass(batch, &"holo_cyan"), Vector3(-25.0, 5.55, -5.5), Vector3(6.4, 1.35, 0.08), _vc(0.9, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

		# Exterior steel stair climbing up east face of Commons to flush top landing pad at Z[-5.0,-3.4]
		_add_stair_flight(batch, null, "", Vector3(13.25, 0.05, -13.4), Vector3.BACK, 2.1, 8.38, 5.435, 14)
		# Flush top landing pad (X[+12.20,+14.30], Z[-5.00,-3.40], Y[+5.20,+5.50], disjoint from terrace slab!)
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"dark_metal"),
			Vector3(13.25, 5.35, -4.20),
			Vector3(2.10, 0.30, 1.60),
			_vc(0.64, 0.22, 0.0, 0.35),
			_vc(0.94, 0.08, 0.0, 0.35)
		)
		ArchPrimitivesScript.add_cylinder(
			_st_opaque(batch, &"dark_metal", true),
			Vector3(14.12, -0.22, -3.60),
			0.14, 0.14, 5.42, 10, true, true,
			_vc(0.62, 0.24, 0.0, 0.35),
			_vc(0.92, 0.08, 0.0, 0.35)
		)

		pack = _commit_batch(cache_key, batch)

	_attach_cached_meshes(root, pack, "Lawson")

	# Hero rooftop HVAC array on open-sky 3F South Cantilever Roof (Y = 17.40m; strictly clear of North solar louvers at Y = 19.44m!)
	var hvac_lawson: Node3D = _try_instantiate_glb(&"hero_rooftop_hvac_array")
	if hvac_lawson != null:
		_mount_hero_glb(root, hvac_lawson, "LawsonRooftopHvacHeroVisual", Vector3(0.5, 17.40, -9.25), 0.0, "HvacAnchor", "HvacMesh")

	# Jolt WORLD_STATIC Colliders (notched around HATCH_LWSN (+20,0,+5) & open 2F Terrace)
	_add_box_col(root, "LawsonNorthWingCol", -11.2, 34.8, _BASE_Y, 18.6, -42.2, -13.9)
	_add_box_col(root, "LawsonCommons1FCol", -11.2, 12.2, _BASE_Y, 5.50, -14.0, 10.2)
	_add_box_col(root, "LawsonCantilever3FCol", -10.7, 11.7, 9.20, 17.4, -14.0, -4.4)
	_add_box_col(root, "LawsonCourtyardPadCol", -38.3, -11.7, -0.25, 0.05, -18.0, 10.0)
	# Walkable ramp & flush top landing colliders matching exterior stair to 2F Terrace
	var st_basis := _basis_for_normal(Vector3.BACK) * Basis(Vector3.RIGHT, -atan2(5.45, 8.4))
	ArchPrimitivesScript.create_static_box_collider(
		"LawsonTerraceStairCol",
		Vector3(13.25, 2.60, -9.2),
		Vector3(2.1, 0.36, sqrt(8.4 * 8.4 + 5.45 * 5.45)),
		root,
		st_basis
	)
	_add_box_col(root, "LawsonTerraceLandingCol", 12.15, 14.35, 5.20, 5.50, -5.05, -3.35)
	# 3 Transformer Bank colliders
	var tf_cols: Array[Vector3] = [Vector3(-20.0, 0.0, -11.0), Vector3(-20.0, 0.0, 0.0), Vector3(-30.0, 0.0, 0.0)]
	for ti: int in range(tf_cols.size()):
		var tc: Vector3 = tf_cols[ti]
		ArchPrimitivesScript.create_static_box_collider(
			"LawsonTransformerCol_%d" % ti,
			tc + Vector3(0.0, 2.35, 0.0),
			Vector3(4.2, 4.7, 3.6),
			root
		)
	# Perimeter fence colliders (W, N, S)
	_add_box_col(root, "LawsonFenceWestCol", -38.3, -37.7, 0.0, 3.1, -17.8, 9.8)
	_add_box_col(root, "LawsonFenceNorthCol", -38.0, -12.8, 0.0, 3.1, -17.8, -17.2)
	_add_box_col(root, "LawsonFenceSouthCol", -38.0, -12.8, 0.0, 3.1, 9.2, 9.8)

	# Canonical Sockets (6)
	ArchPrimitivesScript.add_socket(root, "Socket_Transformer_0", Vector3(-20.0, 0.0, -11.0))
	ArchPrimitivesScript.add_socket(root, "Socket_Transformer_1", Vector3(-20.0, 0.0, 0.0))
	ArchPrimitivesScript.add_socket(root, "Socket_Transformer_2", Vector3(-30.0, 0.0, 0.0))
	ArchPrimitivesScript.add_socket(root, "Socket_M05Corona", Vector3(40.0, 0.0, 0.0))
	ArchPrimitivesScript.add_socket(root, "Socket_Hatch_LWSN", Vector3(20.0, 0.0, 5.0))
	ArchPrimitivesScript.add_socket(root, "Socket_Log_BS03", Vector3(0.0, 5.5, 0.0))
	return root


static func _add_hv_transformer_bank(batch: Dictionary, base_pos: Vector3) -> void:
	# Raised concrete plinth
	ArchPrimitivesScript.add_box(
		_st_opaque(batch, &"concrete"),
		base_pos + Vector3(0.0, 0.22, 0.0),
		Vector3(4.4, 0.44, 3.8),
		_vc(0.60, 0.35, 0.0, 0.15),
		_vc(0.86, 0.18, 0.0, 0.15)
	)
	# Main dark-metal transformer tank hull
	ArchPrimitivesScript.add_box(
		_st_opaque(batch, &"dark_metal"),
		base_pos + Vector3(0.0, 1.85, 0.0),
		Vector3(3.2, 2.82, 2.5),
		_vc(0.58, 0.32, 0.0, 0.30),
		_vc(0.90, 0.12, 0.0, 0.30)
	)
	# Radiator cooling fins along +/-Z faces
	for fi: int in range(6):
		var fx: float = -1.25 + float(fi) * 0.50
		for zs: float in [-1.0, 1.0]:
			ArchPrimitivesScript.add_box(
				_st_opaque(batch, &"dark_metal"),
				base_pos + Vector3(fx, 1.80, zs * 1.48),
				Vector3(0.12, 2.25, 0.46),
				_vc(0.62, 0.25, 0.0, 0.35),
				_vc(0.92, 0.08, 0.0, 0.35)
			)
	# Cyber-corrupted containment coils on +/-X sides (proud >= 0.04m)
	for xs: float in [-1.0, 1.0]:
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"cyber_high"),
			base_pos + Vector3(xs * 1.72, 1.90, 0.0),
			Vector3(0.16, 2.10, 1.80),
			_vc(0.75, 0.12, 0.92, 0.45),
			_vc(1.00, 0.04, 0.98, 0.45)
		)
	# 3 Cylindrical Ceramic/Bronze HV Insulator Bushings + Glowing Cryo Rings on top
	for bi: int in range(3):
		var bx: float = -0.95 + float(bi) * 0.95
		ArchPrimitivesScript.add_cylinder(
			_st_opaque(batch, &"limestone_trim", true),
			base_pos + Vector3(bx, 3.26, 0.0),
			0.22, 0.15, 1.45, 12, true, true,
			_vc(0.76, 0.20, 0.0, 0.25),
			_vc(0.98, 0.05, 0.0, 0.25)
		)
		ArchPrimitivesScript.add_cylinder(
			_st_opaque(batch, &"bronze", true),
			base_pos + Vector3(bx, 4.71, 0.0),
			0.18, 0.18, 0.24, 12, true, true,
			_vc(0.80, 0.10, 0.0, 0.40),
			_vc(1.00, 0.04, 0.0, 0.40)
		)
		ArchPrimitivesScript.add_cylinder(
			_st_glass(batch, &"emissive_cyan", true),
			base_pos + Vector3(bx, 3.85, 0.0),
			0.27, 0.27, 0.18, 12, true, true,
			_vc(0.92, 0.0, 0.0, 0.45),
			_vc(1.00, 0.0, 0.0, 0.45)
		)


# ==============================================================================
# 4. Major Landmark 2 — MSEE / Knoy / BIDC Motor Pool + Hollow Garage Bay
#    Position: (+225, 0, -140) | Stepped strictly West of diagonal NW Ave!
# ==============================================================================

static func build_msee_knoy_bidc() -> Node3D:
	var root := Node3D.new()
	root.name = "MseeKnoyBidc"
	root.position = POS_MSEE_KNOY_BIDC

	var hvac_msee: Node3D = _try_instantiate_glb(&"hero_rooftop_hvac_array")
	var hvac_knoy: Node3D = _try_instantiate_glb(&"hero_rooftop_hvac_array")
	var cache_key: StringName
	if hvac_msee != null and hvac_knoy != null:
		cache_key = &"landmark:msee_knoy_bidc:glb"
	elif hvac_msee == null and hvac_knoy == null:
		cache_key = &"landmark:msee_knoy_bidc:proc"
	else:
		cache_key = StringName("landmark:msee_knoy_bidc:h_%d_%d" % [1 if hvac_msee != null else 0, 1 if hvac_knoy != null else 0])
	var pack: Dictionary
	if _mesh_cache.has(cache_key):
		pack = _mesh_cache[cache_key]
	else:
		var batch: Dictionary = _new_batch()

		# 1. MSEE NW Brick & Glass Wing: local X[-38.5,-5.5], Z[-31.5,-2.5], H=19.0m
		_add_masonry_wing(batch, -38.5, -5.5, -31.5, -2.5, _BASE_Y, 19.0, &"brick", &"limestone_trim", 0.0)
		_add_window_facade_grid(batch, Vector3(-22.0, 0.0, -31.5), Vector3.FORWARD, 28.0, 6, [4.2, 9.2, 14.2], 3.0, 2.8, 3, 2, true, &"limestone_trim", 4)
		_add_window_facade_grid(batch, Vector3(-38.5, 0.0, -17.0), Vector3.LEFT, 24.0, 5, [4.2, 9.2, 14.2], 3.1, 2.8, 3, 2, true, &"dark_metal", 3)
		_add_window_facade_grid(batch, Vector3(-22.0, 0.0, -2.5), Vector3.BACK, 26.0, 5, [4.2, 14.2], 3.2, 2.8, 3, 2, false, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(-5.5, 0.0, -17.0), Vector3.RIGHT, 24.0, 5, [4.2, 9.2, 14.2], 3.0, 2.7, 3, 2, true, &"dark_metal")
		# Rooftop HVAC & RF mast sit cleanly ON MSEE coping top (Y=19.20m)
		if hvac_msee == null:
			_add_rooftop_hvac(batch, Vector3(-24.0, 19.20, -18.0), Vector3(12.0, 0.80, 9.0))
		ArchPrimitivesScript.add_cylinder(_st_opaque(batch, &"dark_metal", true), Vector3(-13.0, 19.20, -10.0), 0.28, 0.16, 0.80, 10, true, true)

		# 2. Knoy Hall SW Wing: local X[-36.5,+2.5], Z[+10.5,+33.5], H=16.5m
		_add_masonry_wing(batch, -36.5, 2.5, 10.5, 33.5, _BASE_Y, 16.5, &"brick_weathered", &"limestone_trim", 0.0)
		_add_window_facade_grid(batch, Vector3(-17.0, 0.0, 33.5), Vector3.BACK, 33.0, 7, [4.0, 8.6, 13.0], 3.2, 2.6, 3, 2, true, &"dark_metal", 3)
		_add_window_facade_grid(batch, Vector3(-36.5, 0.0, 22.0), Vector3.LEFT, 18.0, 4, [4.0, 8.6, 13.0], 3.0, 2.6, 3, 2, false, &"dark_metal")
		_add_window_facade_grid(batch, Vector3(-17.0, 0.0, 10.5), Vector3.FORWARD, 32.0, 6, [4.0, 13.0], 3.2, 2.6, 3, 2, true, &"limestone_trim")
		if hvac_knoy == null:
			_add_rooftop_hvac(batch, Vector3(-18.0, 16.70, 22.0), Vector3(10.0, 1.35, 7.5))

		# 3. Elevated Architectural Glass & Steel Skybridge: local X[-27,-17], Z[-2.5,+10.5], Y[+7.0,+11.8]
		#    Ground underneath (Y in [0, 7.0]) stays completely open!
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"dark_metal"),
			Vector3(-22.0, 7.35, 4.0),
			Vector3(10.2, 0.70, 13.4),
			_vc(0.60, 0.25, 0.0, 0.35),
			_vc(0.90, 0.10, 0.0, 0.35)
		)
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"dark_metal"),
			Vector3(-22.0, 11.45, 4.0),
			Vector3(10.4, 0.70, 13.4),
			_vc(0.65, 0.20, 0.0, 0.35),
			_vc(0.94, 0.08, 0.0, 0.35)
		)
		# Skybridge glazed curtain walls + vertical steel ribs along +/-X faces
		for side_x: float in [-27.0, -17.0]:
			var n_dir: Vector3 = Vector3.LEFT if side_x < -22.0 else Vector3.RIGHT
			ArchPrimitivesScript.add_box(
				_st_glass(batch, &"glass_lit"),
				Vector3(side_x, 9.40, 4.0),
				Vector3(0.14, 3.40, 12.6),
				_vc(0.90, 0.0, 0.0, 0.40),
				_vc(1.00, 0.0, 0.0, 0.40)
			)
			for ri: int in range(6):
				var rz: float = -1.2 + float(ri) * 2.08
				ArchPrimitivesScript.add_box(
					_st_opaque(batch, &"bronze"),
					Vector3(side_x + n_dir.x * 0.12, 9.40, rz),
					Vector3(0.14, 3.80, 0.16),
					_vc(0.78, 0.14, 0.0, 0.40),
					_vc(0.98, 0.04, 0.0, 0.40)
				)

		# 4. BIDC East Wing & Hollow Recessed Drive-In Garage Bay (opening East toward (+25,0,0))
		#    Clipped strictly West of diagonal Northwestern Ave (local X <= 20.5 -> World X <= 245.5,
		#    d_perp = 8.75m > 8.0m at Z=-148)! Flush top Y = +0.015m (< 0.022m NW Ave, < 0.03m splitter!).
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"concrete"),
			Vector3(12.75, -0.1025, 0.0),
			Vector3(15.5, 0.235, 16.0),
			_vc(0.62, 0.32, 0.0, 0.15),
			_vc(0.86, 0.18, 0.0, 0.15)
		)
		#    A. Garage Backstop & West Tool Shop: X[+4.5,+7.5], Z[-12.0,+28.0], H=15.2m
		_add_masonry_wing(batch, 4.5, 7.5, -12.0, 28.0, _BASE_Y, 15.2, &"brick_dark", &"limestone_trim", 0.0)
		#    B. BIDC North Flank (north of portal): X[+7.55,+15.0], Z[-11.96,-4.45], H=14.6m
		_add_masonry_wing(batch, 7.55, 15.0, -11.96, -4.45, _BASE_Y - 0.04, 14.6, &"brick", &"limestone_trim", 0.0, true, true, 0.04, -0.04)
		#       Stepped North Portal Jamb: X[+15.05,+20.0], Z[-6.6,-4.49], H=13.8m
		_add_masonry_wing(batch, 15.05, 20.0, -6.6, -4.49, _BASE_Y - 0.08, 13.8, &"limestone", &"limestone_trim", 0.0, true, true, 0.08, -0.08)
		#    C. BIDC South Shop Wing (south of portal): X[+7.55,+22.5], Z[+4.45,+27.96], H=14.6m
		_add_masonry_wing(batch, 7.55, 22.5, 4.45, 27.96, _BASE_Y - 0.04, 14.6, &"brick", &"limestone_trim", 0.0, true, true, 0.04, -0.04)
		_add_window_facade_grid(batch, Vector3(22.5, 0.0, 16.5), Vector3.RIGHT, 20.0, 4, [4.0, 9.4], 3.2, 2.8, 3, 2, true, &"dark_metal", 2)
		_add_window_facade_grid(batch, Vector3(15.0, 0.0, 27.96), Vector3.BACK, 12.0, 3, [4.0, 9.4], 2.8, 2.8, 2, 2, false, &"dark_metal")
		#    D. Garage Overhead Header & 2F Mezzanine Overhang: X[+7.6,+20.05], Z[-4.40,+4.40], Y[+5.85,+13.4]
		_add_masonry_wing(batch, 7.6, 20.05, -4.40, 4.40, 5.85, 13.4, &"brick_weathered", &"limestone_trim", 0.0, false, false)
		_add_window_facade_grid(batch, Vector3(20.05, 0.0, 0.0), Vector3.RIGHT, 7.2, 2, [9.8], 2.6, 2.8, 2, 2, true, &"dark_metal")

		#    E. Garage Bay Portal Frame, Interior Ceiling Strips & Gold Beacon!
		#       Portal clear span: Z[-4.2,+4.2] (8.4m W), Y[+0.015,+5.85] (5.83m H), X[+7.5,+20.0] (12.5m D)
		#       Jamb top 5.80m < 5.85m header bottom; Z=+-4.54 -> inner +-4.35 clear of watertable cap +-4.31!
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(20.24, 2.90, -4.54), Vector3(0.38, 5.80, 0.38), _vc(0.65, 0.20, 0.0, 0.35), _vc(0.95, 0.08, 0.0, 0.35))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(20.24, 2.90, 4.54), Vector3(0.38, 5.80, 0.38), _vc(0.65, 0.20, 0.0, 0.35), _vc(0.95, 0.08, 0.0, 0.35))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"bronze"), Vector3(20.25, 6.12, 0.0), Vector3(0.65, 0.46, 9.48), _vc(0.78, 0.14, 0.0, 0.40), _vc(1.00, 0.04, 0.0, 0.40))
		# Glowing Old Gold Garage Bay Beacon Strips (immediately readable from Northwestern Ave)
		ArchPrimitivesScript.add_box(_st_glass(batch, &"emissive_gold"), Vector3(20.62, 6.12, 0.0), Vector3(0.14, 0.26, 8.80), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
		ArchPrimitivesScript.add_box(_st_glass(batch, &"emissive_gold"), Vector3(20.49, 2.95, -4.54), Vector3(0.12, 5.30, 0.16), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
		ArchPrimitivesScript.add_box(_st_glass(batch, &"emissive_gold"), Vector3(20.49, 2.95, 4.54), Vector3(0.12, 5.30, 0.16), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
		# Hovering holographic "BIDC MOTOR POOL" beacon sign above portal
		ArchPrimitivesScript.add_box(_st_glass(batch, &"holo_gold"), Vector3(21.10, 7.35, 0.0), Vector3(0.10, 1.45, 7.60), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
		# Interior ceiling light strips inside recessed bay (visual only, flush below Y=5.85 at Y=5.74..5.84)
		for lx: float in [10.5, 14.0, 17.5]:
			ArchPrimitivesScript.add_box(_st_glass(batch, &"emissive_gold"), Vector3(lx, 5.78, 0.0), Vector3(0.32, 0.10, 6.20), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
		# Cyber-corruption conduit along Knoy Courtyard flank
		_add_cyber_strip(batch, Vector3(4.5, 6.5, 2.0), Vector3.LEFT, 6.0, 0.40, 0.12, false)

		pack = _commit_batch(cache_key, batch)

	_attach_cached_meshes(root, pack, "MseeKnoyBidc")
	if hvac_msee != null:
		_mount_hero_glb(root, hvac_msee, "MseeRooftopHvacHeroVisual", Vector3(-24.0, 19.20, -18.0), 0.0, "HvacAnchor", "HvacMesh")
	if hvac_knoy != null:
		_mount_hero_glb(root, hvac_knoy, "KnoyRooftopHvacHeroVisual", Vector3(-18.0, 16.70, 22.0), 180.0, "HvacAnchor", "HvacMesh")

	# Jolt WORLD_STATIC Colliders — STRICTLY HOLLOW GARAGE PORTAL & APRON WEST OF NW AVE (X <= 20.5)!
	_add_box_col(root, "MseeNorthWestWingCol", -38.7, -5.3, _BASE_Y, 19.4, -31.7, -2.3)
	_add_box_col(root, "KnoySouthWestWingCol", -36.7, 2.7, _BASE_Y, 16.9, 10.3, 33.7)
	_add_box_col(root, "MseeKnoySkybridgeCol", -27.2, -16.8, 7.00, 11.80, -2.5, 10.5)
	_add_box_col(root, "BidcBackstopWallCol", 4.3, 7.5, _BASE_Y, 14.9, -12.2, 28.2)
	_add_box_col(root, "BidcNorthFlankCol", 7.5, 15.1, _BASE_Y, 14.9, -12.2, -4.20)
	_add_box_col(root, "BidcNorthJambCol", 15.0, 20.1, _BASE_Y, 14.9, -6.7, -4.20)
	_add_box_col(root, "BidcSouthShopCol", 7.5, 22.7, _BASE_Y, 14.9, 4.20, 28.2)
	_add_box_col(root, "BidcGarageHeaderCol", 7.5, 20.6, 5.85, 14.9, -4.20, 4.20)
	_add_box_col(root, "BidcGarageFloorCol", 5.0, 20.5, -0.22, 0.015, -8.0, 8.0)

	# Canonical Sockets (2)
	ArchPrimitivesScript.add_socket(root, "Socket_GarageBay", Vector3(25.0, 0.0, 0.0), Vector3(0.0, 90.0, 0.0))
	ArchPrimitivesScript.add_socket(root, "Socket_Hatch_KNOY", Vector3(-10.0, 0.0, 5.0))
	return root


# ==============================================================================
# 5. Major Landmark 3 — PMU & Stewart Center + 32.5m Gothic Spire & Sable Roost
#    Position: (+160, 0, +230) | World X[+88,+238], Z[+216,+262], Y[-0.25,+36.0]
# ==============================================================================

static func build_pmu_stewart() -> Node3D:
	var root := Node3D.new()
	root.name = "PmuStewartComplex"
	root.position = POS_PMU_STEW_COMPLEX

	var spire_glb: Node3D = _try_instantiate_glb(&"hero_pmu_spire_roost")
	var cache_key: StringName = &"landmark:pmu_stewart:glb" if spire_glb != null else &"landmark:pmu_stewart:proc"
	var pack: Dictionary
	if _mesh_cache.has(cache_key):
		pack = _mesh_cache[cache_key]
	else:
		var batch: Dictionary = _new_batch()

		# 1. Stewart Center West Collegiate Block: local X[-71,-18], Z[-13,+25], H=16.8m + pitched roof to 20.65m
		_add_masonry_wing(batch, -71.0, -18.0, -13.0, 25.0, _BASE_Y, 16.8, &"brick", &"limestone_trim", 0.0)
		_add_gabled_roof(batch, -44.5, 6.0, 17.00, 52.8, 37.8, 3.65, true)
		# South State St showcase windows + Tudor-Gothic pointed limestone portal
		_add_window_facade_grid(batch, Vector3(-44.5, 0.0, 25.0), Vector3.BACK, 44.0, 8, [4.6, 10.6], 3.2, 3.8, 3, 3, true, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(-44.5, 0.0, -13.0), Vector3.FORWARD, 44.0, 8, [4.6, 10.6], 3.2, 3.4, 3, 2, true, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(-71.0, 0.0, 6.0), Vector3.LEFT, 30.0, 5, [4.6, 10.6], 3.2, 3.4, 3, 2, true, &"limestone_trim")
		# Stewart South Gothic Limestone Portal (proud at Z=+25.6)
		ArchPrimitivesScript.add_voussoir_arch(
			_st_opaque(batch, &"limestone_portico"),
			Vector3(-44.5, 0.0, 25.65),
			5.4, 6.6, 1.4, 0.72, 10, Vector3.BACK, true, _vc(0.86, 0.16, 0.0, 0.20)
		)
		ArchPrimitivesScript.add_gabled_pediment(
			_st_opaque(batch, &"limestone_portico"),
			Vector3(-44.5, 7.25, 25.75),
			8.4, 2.8, 1.5, Vector3.BACK, _vc(0.88, 0.14, 0.0, 0.20)
		)
		# 4 South-facing Stewart Roof Dormers (visible in VP02 State St shot, base 17.05 > 17.00 eave!)
		for di: int in range(4):
			var dx: float = -62.0 + float(di) * 11.5
			_add_dormer(batch, Vector3(dx, 17.05, 21.8), Vector3.BACK, 2.8, 2.5, 2.6)

		# 2. Central Concourse Gallery Link: local X[-18,+14], Z[-7,+21], H=13.5m (staggered watertable & base)
		_add_masonry_wing(batch, -18.0, 14.0, -7.0, 21.0, _BASE_Y - 0.04, 13.5, &"limestone", &"limestone_trim", 0.0, true, true, 0.04, -0.04)
		_add_gabled_roof(batch, -2.0, 7.0, 13.70, 31.0, 27.8, 2.8, true)
		# South pointed gothic glass arcade along Concourse
		for ai: int in range(4):
			var ax: float = -13.2 + float(ai) * 7.5
			ArchPrimitivesScript.add_voussoir_arch(
				_st_opaque(batch, &"limestone_portico"),
				Vector3(ax, 0.0, 21.55),
				4.2, 5.4, 1.1, 0.55, 10, Vector3.BACK, true, _vc(0.84, 0.18, 0.0, 0.20)
			)
			_add_window_unit(batch, Vector3(ax, 3.45, 21.0), Vector3.BACK, 3.8, 3.5, 3, 3, true, &"bronze", true)
		_add_window_facade_grid(batch, Vector3(-2.0, 0.0, 21.0), Vector3.BACK, 28.0, 5, [9.2], 3.4, 3.0, 3, 2, true, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(-2.0, 0.0, -7.0), Vector3.FORWARD, 28.0, 5, [4.2, 9.2], 3.4, 3.0, 3, 2, true, &"limestone_trim")

		# 3. Purdue Memorial Union (PMU) East Collegiate-Gothic Hall: local X[+14,+77], Z[-9.5,+31.0], H=17.5m
		_add_masonry_wing(batch, 14.0, 77.0, -9.5, 31.0, _BASE_Y, 17.5, &"brick", &"limestone_trim", 0.0)
		# Gabled dark-slate roof resting cleanly ON Y=17.70 coping top (peak Y=22.75m at ridge Z=+10.75)
		_add_gabled_roof(batch, 45.5, 10.75, 17.70, 62.6, 40.2, 5.05, true)

		# Grand South Tudor-Gothic Great Hall Gabled Portico (facing State St / VP02 hero!)
		_add_masonry_wing(batch, 36.0, 56.0, 31.05, 32.0, _BASE_Y - 0.04, 17.2, &"brick_weathered", &"limestone_portico", 0.0, false, false)
		ArchPrimitivesScript.add_gabled_pediment(
			_st_opaque(batch, &"limestone_portico"),
			Vector3(46.0, 17.2, 31.6),
			21.2, 6.2, 2.2, Vector3.BACK, _vc(0.88, 0.14, 0.0, 0.20)
		)
		ArchPrimitivesScript.add_voussoir_arch(
			_st_opaque(batch, &"limestone_portico"),
			Vector3(46.0, 0.0, 32.15),
			6.4, 7.6, 1.6, 0.78, 10, Vector3.BACK, true, _vc(0.88, 0.14, 0.0, 0.20)
		)
		_add_window_unit(batch, Vector3(46.0, 12.2, 32.0), Vector3.BACK, 9.2, 6.8, 5, 4, true, &"limestone_trim", true)
		# Flanking warm mullioned Great Hall windows along PMU South, North & East walls
		_add_window_facade_grid(batch, Vector3(25.0, 0.0, 31.0), Vector3.BACK, 18.0, 3, [4.8, 11.4], 3.8, 4.4, 3, 3, true, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(66.5, 0.0, 31.0), Vector3.BACK, 18.0, 3, [4.8, 11.4], 3.8, 4.4, 3, 3, true, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(45.5, 0.0, -9.5), Vector3.FORWARD, 56.0, 10, [4.6, 11.0], 3.4, 3.8, 3, 3, true, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(77.0, 0.0, 10.75), Vector3.RIGHT, 34.0, 6, [4.6, 11.0], 3.4, 3.8, 3, 3, true, &"limestone_trim")
		# PMU South Gabled Dormers + Gothic Limestone Corner Pinnacles (resting ON Y=17.70 coping!)
		for pdi: int in [-2, -1, 1, 2]:
			var pdx: float = 46.0 + float(pdi) * 13.5
			_add_dormer(batch, Vector3(pdx, 17.75, 27.6), Vector3.BACK, 3.0, 2.8, 2.8)
		for cx_p: float in [14.5, 76.5]:
			for cz_p: float in [-9.0, 30.5]:
				ArchPrimitivesScript.add_tapered_prism(
					_st_opaque(batch, &"limestone_trim"),
					Vector3(cx_p, 17.74, cz_p),
					Vector2(1.4, 1.4), Vector2(0.24, 0.24), 4.0,
					_vc(0.76, 0.20, 0.0, 0.20), _vc(0.98, 0.06, 0.0, 0.20)
				)

		# 4. Iconic 32.5m PMU Clock/Bell Spire + Sable 99.9 FM Broadcast Roost (Y = 25.5..36.0m)
		#    Centered at local (+50, 0, +5) -> World (+210, 0, +235) = POS_PMU_SABLE_SPIRE!
		#    Suppressed when hero_pmu_spire_roost.glb supplies the spire visual; colliders & Section 5 stairs stay intact.
		if spire_glb == null:
			var sp_x: float = 50.0
			var sp_z: float = 5.0
			# Square Gothic Tower Shaft rising through PMU roof to Y=25.0m (coping top 25.20m strictly below 25.20..25.50 deck!)
			_add_masonry_wing(batch, sp_x - 4.8, sp_x + 4.8, sp_z - 4.8, sp_z + 4.8, 17.75, 25.0, &"brick", &"limestone_portico", 0.0, false, true)
			# Corner Gothic Buttress Piers stopping cleanly below Spire cornice (Y=17.78..24.12 -> 0 cornice overlap!)
			for bsx: float in [-1.0, 1.0]:
				for bsz: float in [-1.0, 1.0]:
					ArchPrimitivesScript.add_box(
						_st_opaque(batch, &"limestone_trim"),
						Vector3(sp_x + bsx * 4.95, 20.95, sp_z + bsz * 4.95),
						Vector3(1.05, 6.34, 1.05),
						_vc(0.72, 0.24, 0.0, 0.20), _vc(0.96, 0.08, 0.0, 0.20)
					)
					# Corner Spire Pinnacles resting cleanly ON Y=25.50 Sable Roost Deck
					ArchPrimitivesScript.add_tapered_prism(
						_st_opaque(batch, &"limestone_portico"),
						Vector3(sp_x + bsx * 5.65, 25.50, sp_z + bsz * 5.65),
						Vector2(0.95, 0.95), Vector2(0.18, 0.18), 3.4,
						_vc(0.78, 0.18, 0.0, 0.20), _vc(1.00, 0.05, 0.0, 0.20)
					)
			# Illuminated Old Gold Clock Faces on all 4 faces of Spire at Y=22.1m (visible across State St!)
			var clock_dirs: Array[Vector3] = [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]
			for cd: Vector3 in clock_dirs:
				var cb: Basis = _basis_for_normal(cd)
				var c_pt: Vector3 = Vector3(sp_x, 22.1, sp_z) + cd * 4.86
				ArchPrimitivesScript.add_box(_st_opaque(batch, &"bronze"), c_pt, Vector3(3.15, 3.15, 0.14), _vc(0.75, 0.15, 0.0, 0.35), _vc(0.98, 0.05, 0.0, 0.35), 1.0, cb)
				ArchPrimitivesScript.add_box(_st_opaque(batch, &"clock_glow"), c_pt + cd * 0.10, Vector3(2.65, 2.65, 0.08), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45), 1.0, cb)

			# Walkable Sable 99.9 FM Rooftop Broadcast Roost Deck resting cleanly ON Spire coping (Y = 25.20..25.50m!)
			ArchPrimitivesScript.add_box(
				_st_opaque(batch, &"limestone"),
				Vector3(sp_x, 25.35, sp_z),
				Vector3(12.4, 0.30, 12.4),
				_vc(0.74, 0.22, 0.0, 0.15), _vc(0.96, 0.08, 0.0, 0.15)
			)
			# Low limestone crenellated parapet around Roost Deck (Y=25.5..26.5), cleanly stopping between Corner Pinnacles
			# with OPEN North edge for Flight 3 arrival!
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"limestone_trim"), Vector3(sp_x, 26.0, sp_z + 6.0), Vector3(10.2, 1.0, 0.40), _vc(0.76, 0.20, 0.0, 0.20), _vc(0.96, 0.06, 0.0, 0.20))
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"limestone_trim"), Vector3(sp_x + 6.0, 26.0, sp_z), Vector3(0.40, 1.0, 10.2), _vc(0.76, 0.20, 0.0, 0.20), _vc(0.96, 0.06, 0.0, 0.20))
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"limestone_trim"), Vector3(sp_x - 6.0, 26.0, sp_z + 1.5), Vector3(0.40, 1.0, 7.2), _vc(0.76, 0.20, 0.0, 0.20), _vc(0.96, 0.06, 0.0, 0.20))
			# Sable 99.9 FM Pirate Radio Transmitter Console (strictly clear of SE belfry pillar!) & Zipline Anchor Stanchion
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(sp_x + 4.5, 26.35, sp_z + 0.5), Vector3(1.4, 1.7, 1.8), _vc(0.62, 0.25, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
			ArchPrimitivesScript.add_box(_st_glass(batch, &"holo_gold"), Vector3(sp_x + 4.5, 27.65, sp_z + 0.5), Vector3(0.08, 0.9, 2.2), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"bronze"), Vector3(46.0, 26.45, 1.0), Vector3(0.36, 1.90, 0.36), _vc(0.78, 0.14, 0.0, 0.40), _vc(1.0, 0.05, 0.0, 0.40))
			ArchPrimitivesScript.add_box(_st_glass(batch, &"emissive_cyan"), Vector3(46.0, 27.45, 1.0), Vector3(0.42, 0.22, 0.42), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

			# Open 4-Pillar Gothic Belfry Pavilion (Y=25.5..29.2m -> 3.7m clear headroom over Socket_SableRoost!)
			# + Tapered Octagonal Gothic Spire Steeple (Y=29.2..32.6m) + 99.9 FM Broadcast Mast (Y=32.6..36.0m)
			for bpx: float in [-3.2, 3.2]:
				for bpz: float in [-3.2, 3.2]:
					ArchPrimitivesScript.add_cylinder(
						_st_opaque(batch, &"limestone_portico", true),
						Vector3(sp_x + bpx, 25.5, sp_z + bpz),
						0.44, 0.38, 3.70, 10, true, true,
						_vc(0.76, 0.22, 0.0, 0.20), _vc(0.98, 0.06, 0.0, 0.20)
					)
			# Overhead Gothic Belfry Ring Beam & Glowing Lantern Crown (Y=28.84..29.56m, clears Socket_SableRoost!)
			ArchPrimitivesScript.add_box(
				_st_opaque(batch, &"limestone_portico"),
				Vector3(sp_x, 29.20, sp_z),
				Vector3(7.4, 0.72, 7.4),
				_vc(0.76, 0.20, 0.0, 0.20), _vc(0.98, 0.06, 0.0, 0.20)
			)
			ArchPrimitivesScript.add_cylinder(
				_st_glass(batch, &"emissive_gold", true),
				Vector3(sp_x, 29.56, sp_z),
				2.70, 2.55, 0.95, 8, false, false,
				_vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45)
			)
			ArchPrimitivesScript.add_cylinder(
				_st_opaque(batch, &"dark_metal", true),
				Vector3(sp_x, 29.56, sp_z),
				2.60, 0.22, 3.04, 8, true, true,
				_vc(0.64, 0.28, 0.0, 0.30), _vc(0.96, 0.08, 0.0, 0.30)
			)
			# Broadcast Antenna Mast & Staggered Twin Dipole Crossbars (Y=32.6..36.0m -> 0 crossing coplanarity!)
			ArchPrimitivesScript.add_cylinder(
				_st_opaque(batch, &"bronze", true),
				Vector3(sp_x, 32.6, sp_z),
				0.14, 0.06, 3.15, 8, true, true,
				_vc(0.80, 0.12, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40)
			)
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"bronze"), Vector3(sp_x, 34.36, sp_z), Vector3(2.4, 0.10, 0.10), _vc(0.8, 0.1, 0.0, 0.4), _vc(1.0, 0.04, 0.0, 0.4))
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"bronze"), Vector3(sp_x, 34.52, sp_z), Vector3(0.10, 0.10, 2.4), _vc(0.8, 0.1, 0.0, 0.4), _vc(1.0, 0.04, 0.0, 0.4))
			ArchPrimitivesScript.add_cylinder(
				_st_glass(batch, &"emissive_crimson", true),
				Vector3(sp_x, 35.65, sp_z),
				0.22, 0.22, 0.35, 10, true, true,
				_vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45)
			)

		# 5. Walkable M02 Exterior Maintenance Scaffolding Stairs, Elevated Roof Catwalk & Southbound Roost Stair
		#    Flight 1 (Z=-11.2) and Flight 2 (Z=-13.6) laterally separated by 2.4m c-to-c (>= 9.1m headroom on F1!),
		#    East Upper Landing + Roof Catwalk at Y=18.85m strictly ABOVE roof eave (17.70m),
		#    Flight 3 climbs South (+Z) at X=53.5 from Z=-10.20..Z=-1.20 strictly ABOVE gabled roof slope (+1.1m..+5.3m)
		#    and connects flush onto PmuSableRoostDeck (Z=-1.20, Y=25.50m, 0.00m gap, clear of North clock face!).
		#    Flight 1: Ground (72.0, 0.05, -11.2) -> West Switchback Landing (57.5, 9.45, -11.2)
		_add_stair_flight(batch, null, "", Vector3(72.0, 0.05, -11.2), Vector3.LEFT, 2.0, 14.48, 9.385, 20)
		#    Shared West Switchback Landing: X[54.4,57.5], Z[-14.7,-10.1], Y[9.21,9.45]
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"dark_metal"),
			Vector3(55.95, 9.33, -12.40),
			Vector3(3.10, 0.24, 4.60),
			_vc(0.65, 0.20, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35)
		)
		#    West Landing outer safety rails (West/North/South; East side open for Flight 1 & Flight 2)
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(54.48, 10.40, -12.40), Vector3(0.08, 0.08, 4.44), _vc(0.75, 0.14, 0.0, 0.40), _vc(0.96, 0.05, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(55.98, 10.40, -14.62), Vector3(2.90, 0.08, 0.08), _vc(0.75, 0.14, 0.0, 0.40), _vc(0.96, 0.05, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(55.98, 10.40, -10.18), Vector3(2.90, 0.08, 0.08), _vc(0.75, 0.14, 0.0, 0.40), _vc(0.96, 0.05, 0.0, 0.40))
		for wl_p: Vector2 in [Vector2(54.48, -14.54), Vector2(54.48, -10.26), Vector2(57.32, -14.62), Vector2(57.32, -10.18)]:
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(wl_p.x, 9.90, wl_p.y), Vector3(0.06, 0.90, 0.06), _vc(0.68, 0.18, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
		for wl_col: Vector2 in [Vector2(54.65, -14.45), Vector2(57.25, -14.45), Vector2(54.65, -10.35)]:
			ArchPrimitivesScript.add_cylinder(_st_opaque(batch, &"dark_metal", true), Vector3(wl_col.x, -0.22, wl_col.y), 0.14, 0.14, 9.43, 8, true, true)

		#    Flight 2 (laterally separated at Z=-13.6): West Landing (57.5, 9.45) -> East Upper Landing (72.0, 18.85)
		_add_stair_flight(batch, null, "", Vector3(57.52, 9.45, -13.6), Vector3.RIGHT, 2.0, 14.46, 9.385, 20)
		#    East Upper Turn Landing: X[72.0,75.0], Z[-14.7,-10.1], Y[18.61,18.85] (above 17.70m roof eave!)
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"dark_metal"),
			Vector3(73.50, 18.73, -12.40),
			Vector3(3.00, 0.24, 4.60),
			_vc(0.65, 0.20, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35)
		)
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(74.92, 19.80, -12.40), Vector3(0.08, 0.08, 4.44), _vc(0.75, 0.14, 0.0, 0.40), _vc(0.96, 0.05, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(73.46, 19.80, -14.62), Vector3(2.84, 0.08, 0.08), _vc(0.75, 0.14, 0.0, 0.40), _vc(0.96, 0.05, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(73.46, 19.80, -10.18), Vector3(2.84, 0.08, 0.08), _vc(0.75, 0.14, 0.0, 0.40), _vc(0.96, 0.05, 0.0, 0.40))
		for el_p: Vector2 in [Vector2(74.92, -14.54), Vector2(74.92, -10.26), Vector2(72.18, -14.62), Vector2(72.18, -10.18)]:
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(el_p.x, 19.30, el_p.y), Vector3(0.06, 0.90, 0.06), _vc(0.68, 0.18, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
		for el_col: Vector2 in [Vector2(74.75, -14.45), Vector2(72.25, -14.45), Vector2(74.75, -10.35)]:
			ArchPrimitivesScript.add_cylinder(_st_opaque(batch, &"dark_metal", true), Vector3(el_col.x, -0.22, el_col.y), 0.15, 0.15, 18.83, 8, true, true)

		#    Elevated Above-Roof Steel Catwalk: X[52.3,72.0], Z[-12.2,-10.2], Y[18.61,18.85]
		#    Runs cleanly West along PMU North parapet (outside roof eave Z=-9.80 & 1.15m above Y=17.70!)
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"dark_metal"),
			Vector3(62.15, 18.73, -11.20),
			Vector3(19.70, 0.24, 2.00),
			_vc(0.65, 0.20, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35)
		)
		#    Catwalk guardrails (North full span, West cap, South clear of Flight 3 entry X[52.5,54.5]!)
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(62.15, 19.80, -12.12), Vector3(19.50, 0.08, 0.08), _vc(0.75, 0.14, 0.0, 0.40), _vc(0.96, 0.05, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(52.38, 19.80, -11.20), Vector3(0.08, 0.08, 1.82), _vc(0.75, 0.14, 0.0, 0.40), _vc(0.96, 0.05, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(63.35, 19.80, -10.28), Vector3(17.10, 0.08, 0.08), _vc(0.75, 0.14, 0.0, 0.40), _vc(0.96, 0.05, 0.0, 0.40))
		for cx_post: float in [52.45, 56.5, 62.0, 67.5, 71.7]:
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(cx_post, 19.30, -12.12), Vector3(0.06, 0.90, 0.06), _vc(0.68, 0.18, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
		for cx_spost: float in [55.0, 60.5, 66.0, 71.7]:
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(cx_spost, 19.30, -10.28), Vector3(0.06, 0.90, 0.06), _vc(0.68, 0.18, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
		#    Catwalk West support columns (strictly West of Flight 1 & Landing X_min=54.4!)
		for cw_z: float in [-12.02, -10.38]:
			ArchPrimitivesScript.add_cylinder(_st_opaque(batch, &"dark_metal", true), Vector3(52.55, -0.22, cw_z), 0.15, 0.15, 18.83, 8, true, true)

		#    Flight 3 (PmuRoostStair): climbs South (+Z) from Catwalk (53.5, 18.85, -10.18) straight onto
		#    PmuSableRoostDeck (53.5, 25.50, -1.20), >= +1.1m..+5.3m ABOVE gabled roof & clear of North clock face!
		_add_stair_flight(batch, null, "", Vector3(53.5, 18.85, -10.18), Vector3.BACK, 2.0, 8.96, 6.635, 18)

		pack = _commit_batch(cache_key, batch)

	_attach_cached_meshes(root, pack, "PmuStewart")
	if spire_glb != null:
		_mount_hero_glb(root, spire_glb, "PmuSpireRoostHeroVisual", Vector3(50.0, 17.20, 5.0), -90.0, "SpireAnchor", "SpireMesh")

	# Jolt WORLD_STATIC Colliders
	_add_box_col(root, "StewartCenterCol", -71.3, -17.8, _BASE_Y, 17.2, -13.3, 25.3)
	_add_box_col(root, "ConcourseGalleryCol", -18.0, 14.2, _BASE_Y, 13.8, -7.2, 21.3)
	_add_box_col(root, "PmuMainHallCol", 14.0, 77.3, _BASE_Y, 17.7, -9.8, 31.3)
	_add_box_col(root, "PmuSpireShaftCol", 45.0, 55.0, 17.7, 25.2, 0.0, 10.0)
	_add_box_col(root, "PmuSableRoostDeckCol", 43.8, 56.2, 25.2, 25.5, -1.2, 11.2)
	# 4 slender belfry corner columns + overhead spire crown (keeps Socket_SableRoost (50,26,5) 100% open!)
	var bp_idx: int = 0
	for bpx_c: float in [-3.2, 3.2]:
		for bpz_c: float in [-3.2, 3.2]:
			ArchPrimitivesScript.create_static_cylinder_collider("PmuBelfryPillarCol_%d" % bp_idx, Vector3(50.0 + bpx_c, 27.35, 5.0 + bpz_c), 0.44, 3.70, root)
			bp_idx += 1
	ArchPrimitivesScript.create_static_cylinder_collider("PmuSpireSteepleCol", Vector3(50.0, 31.2, 5.0), 2.55, 4.0, root)
	# Walkable M02 maintenance stair, landing, catwalk & flush Roost stair colliders (0.00m gaps, >= 2.0m headroom!)
	# Each ramp meets its upper landing flush (+0.02m blend) with landing edges strictly non-protruding so a 0.4m capsule rolls smoothly!
	var run_12: float = 14.5
	var rise_12: float = 9.40
	var pitch_12: float = atan2(rise_12, run_12)
	var ramp_len_12: float = sqrt(run_12 * run_12 + rise_12 * rise_12)
	var y_off_12: float = 0.18 / cos(pitch_12)
	var b_left := _basis_for_normal(Vector3.LEFT) * Basis(Vector3.RIGHT, -pitch_12)
	var b_right := _basis_for_normal(Vector3.RIGHT) * Basis(Vector3.RIGHT, -pitch_12)
	ArchPrimitivesScript.create_static_box_collider("PmuStairFlight1Col", Vector3(64.75, 4.75 - y_off_12 + 0.02, -11.2), Vector3(2.0, 0.36, ramp_len_12 + 0.04), root, b_left)
	_add_box_col(root, "PmuStairLandingCol", 54.40, 57.48, 9.21, 9.45, -14.7, -10.1)
	ArchPrimitivesScript.create_static_box_collider("PmuStairFlight2Col", Vector3(64.75, 14.15 - y_off_12 + 0.02, -13.6), Vector3(2.0, 0.36, ramp_len_12 + 0.04), root, b_right)
	_add_box_col(root, "PmuEastUpperLandingCol", 72.02, 75.00, 18.61, 18.85, -14.7, -10.1)
	_add_box_col(root, "PmuRoofCatwalkCol", 52.30, 72.02, 18.61, 18.85, -12.2, -10.22)
	var run_3: float = 9.00
	var rise_3: float = 6.65
	var pitch_3: float = atan2(rise_3, run_3)
	var ramp_len_3: float = sqrt(run_3 * run_3 + rise_3 * rise_3)
	var y_off_3: float = 0.18 / cos(pitch_3)
	var b_roost := _basis_for_normal(Vector3.BACK) * Basis(Vector3.RIGHT, -pitch_3)
	ArchPrimitivesScript.create_static_box_collider("PmuRoostStairCol", Vector3(53.5, 22.175 - y_off_3 + 0.02, -5.70), Vector3(2.0, 0.36, ramp_len_3 + 0.08), root, b_roost)

	# Canonical Sockets (4)
	ArchPrimitivesScript.add_socket(root, "Socket_SableRoost", Vector3(50.0, 26.0, 5.0))
	ArchPrimitivesScript.add_socket(root, "Socket_ZiplineAnchor", Vector3(46.0, 26.5, 1.0), Vector3(0.0, -135.0, 0.0))
	ArchPrimitivesScript.add_socket(root, "Socket_M02Corona", Vector3(45.0, 0.0, -15.0))
	ArchPrimitivesScript.add_socket(root, "Socket_Hatch_STEW", Vector3(-80.0, 0.0, -25.0))
	return root


# ==============================================================================
# 6. Major Landmark 4A — Birck Nanotechnology Center
#    Position: (-275, 0, +335) | World X[-309,-241], Z[+303,+345], Y[-0.25,+18.5]
# ==============================================================================

static func build_birck_nanotech() -> Node3D:
	var root := Node3D.new()
	root.name = "BirckNanotech"
	root.position = POS_BIRCK_NANOTECH

	var cache_key: StringName = &"landmark:birck_nanotech"
	var pack: Dictionary
	if _mesh_cache.has(cache_key):
		pack = _mesh_cache[cache_key]
	else:
		var batch: Dictionary = _new_batch()

		# 1. Cleanroom Main Spine: local X[-33.5,+33.5], Z[-24.0,-7.0], H=16.2m
		_add_masonry_wing(batch, -33.5, 33.5, -24.0, -7.0, _BASE_Y, 16.2, &"limestone", &"dark_metal", 0.0)
		# West & East South Cleanroom Wings framing open Airlock Bay 4 at local (0, 1.2, 0)!
		_add_masonry_wing(batch, -33.46, -8.0, -7.0, 9.5, _BASE_Y - 0.04, 14.5, &"limestone_weathered", &"dark_metal", 0.0, true, true, 0.04, -0.04)
		_add_masonry_wing(batch, 8.0, 33.46, -7.0, 9.5, _BASE_Y - 0.04, 14.5, &"limestone_weathered", &"dark_metal", 0.0, true, true, 0.04, -0.04)

		# Open Airlock Bay 4 Floor Slab & Overhead Glass/Steel Canopy (local X[-7.98,+7.98], Z[-6.96,+9.5])
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"concrete"),
			Vector3(0.0, -0.085, 1.27),
			Vector3(15.96, 0.27, 16.46),
			_vc(0.65, 0.25, 0.0, 0.15), _vc(0.88, 0.14, 0.0, 0.15)
		)
		# Overhead Airlock Canopy (Y=6.2..8.8m -> 6.15m clear height over Socket_Log_BS04, strictly inside X[-7.98,+7.98]!)
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(0.0, 6.50, 1.02), Vector3(15.96, 0.60, 15.92), _vc(0.60, 0.22, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
		ArchPrimitivesScript.add_box(_st_glass(batch, &"glass_lit"), Vector3(0.0, 7.65, 8.8), Vector3(15.2, 1.70, 0.14), _vc(0.90, 0.0, 0.0, 0.40), _vc(1.0, 0.0, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"bronze"), Vector3(0.0, 8.65, 8.85), Vector3(15.96, 0.30, 0.55), _vc(0.78, 0.12, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_glass(batch, &"holo_cyan"), Vector3(0.0, 7.60, 9.15), Vector3(10.0, 1.15, 0.08), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

		# High-tech Cleanroom Ribbon Windows (amber cleanroom gold + diagnostic cyan)
		_add_window_facade_grid(batch, Vector3(0.0, 0.0, -24.0), Vector3.FORWARD, 60.0, 10, [5.4, 11.2], 4.2, 3.0, 4, 2, false, &"dark_metal", 3)
		_add_window_facade_grid(batch, Vector3(-20.75, 0.0, 9.5), Vector3.BACK, 20.0, 4, [4.6, 10.2], 3.6, 2.8, 3, 2, true, &"dark_metal", 2)
		_add_window_facade_grid(batch, Vector3(20.75, 0.0, 9.5), Vector3.BACK, 20.0, 4, [4.6, 10.2], 3.6, 2.8, 3, 2, true, &"dark_metal", 2)
		_add_window_facade_grid(batch, Vector3(-33.5, 0.0, -15.5), Vector3.LEFT, 13.0, 2, [4.6, 10.2], 3.8, 2.8, 3, 2, false, &"dark_metal")
		_add_window_facade_grid(batch, Vector3(-33.46, 0.0, 1.25), Vector3.LEFT, 13.0, 2, [4.6, 10.2], 3.8, 2.8, 3, 2, false, &"dark_metal")
		_add_window_facade_grid(batch, Vector3(33.5, 0.0, -15.5), Vector3.RIGHT, 13.0, 2, [4.6, 10.2], 3.8, 2.8, 3, 2, false, &"dark_metal")
		_add_window_facade_grid(batch, Vector3(33.46, 0.0, 1.25), Vector3.RIGHT, 13.0, 2, [4.6, 10.2], 3.8, 2.8, 3, 2, false, &"dark_metal")

		# Horizontal Metallic Cleanroom Louver Fins + Cyber-Corruption Conduits
		_add_cyber_strip(batch, Vector3(0.0, 13.8, -24.0), Vector3.FORWARD, 58.0, 0.55, 0.14, true)
		_add_cyber_strip(batch, Vector3(-20.75, 7.6, 9.5), Vector3.BACK, 22.0, 0.45, 0.12, false)
		_add_cyber_strip(batch, Vector3(20.75, 7.6, 9.5), Vector3.BACK, 22.0, 0.45, 0.12, false)

		# Rooftop Cleanroom Cryo-Chiller Exhaust Stacks sitting cleanly ON Main Spine coping (Y=16.40..18.45m!)
		for sx: float in [-20.0, -6.0, 6.0, 20.0]:
			ArchPrimitivesScript.add_cylinder(
				_st_opaque(batch, &"dark_metal", true),
				Vector3(sx, 16.40, -15.5),
				1.35, 1.15, 2.05, 14, true, true,
				_vc(0.62, 0.25, 0.0, 0.35), _vc(0.95, 0.08, 0.0, 0.35)
			)
			ArchPrimitivesScript.add_cylinder(
				_st_glass(batch, &"emissive_cyan", true),
				Vector3(sx, 18.15, -15.5),
				1.22, 1.22, 0.25, 14, false, false,
				_vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45)
			)

		# 3 Exterior Star-Stalker Assembly Conveyor Bays on North Loading Apron (Z[-31.5,-24.0])
		for cx: float in [-20.0, 0.0, 20.0]:
			# Concrete pad & conveyor bed
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"concrete"), Vector3(cx, 0.35, -27.8), Vector3(6.2, 0.70, 7.2), _vc(0.62, 0.32, 0.0, 0.15), _vc(0.88, 0.16, 0.0, 0.15))
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(cx, 0.90, -27.8), Vector3(2.8, 0.40, 6.6), _vc(0.60, 0.25, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
			# Gantry crane legs + overhead scanner beam
			for side_x: float in [-2.6, 2.6]:
				ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(cx + side_x, 2.90, -28.0), Vector3(0.45, 4.40, 0.55), _vc(0.62, 0.22, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"cyber"), Vector3(cx, 5.20, -28.0), Vector3(6.0, 0.55, 0.80), _vc(0.76, 0.12, 0.90, 0.45), _vc(1.0, 0.04, 0.96, 0.45))
			ArchPrimitivesScript.add_box(_st_glass(batch, &"emissive_crimson"), Vector3(cx, 4.86, -28.0), Vector3(4.8, 0.12, 0.22), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

		pack = _commit_batch(cache_key, batch)

	_attach_cached_meshes(root, pack, "BirckNanotech")
	var hvac_birck_w: Node3D = _try_instantiate_glb(&"hero_rooftop_hvac_array")
	if hvac_birck_w != null:
		_mount_hero_glb(root, hvac_birck_w, "BirckWestRooftopHvacHeroVisual", Vector3(-20.7, 14.70, 1.25), 0.0, "HvacAnchor", "HvacMesh")
	var hvac_birck_e: Node3D = _try_instantiate_glb(&"hero_rooftop_hvac_array")
	if hvac_birck_e != null:
		_mount_hero_glb(root, hvac_birck_e, "BirckEastRooftopHvacHeroVisual", Vector3(20.7, 14.70, 1.25), 180.0, "HvacAnchor", "HvacMesh")

	# Jolt WORLD_STATIC Colliders (Airlock Bay 4 at local X[-8,+8], Z[-7,+9.5] stays open!)
	_add_box_col(root, "BirckMainSpineCol", -33.7, 33.7, _BASE_Y, 16.5, -24.2, -7.0)
	_add_box_col(root, "BirckWestWingCol", -33.7, -8.0, _BASE_Y, 14.8, -7.0, 9.7)
	_add_box_col(root, "BirckEastWingCol", 8.0, 33.7, _BASE_Y, 14.8, -7.0, 9.7)
	_add_box_col(root, "BirckAirlockFloorCol", -8.0, 8.0, -0.25, 0.05, -7.0, 9.5)
	_add_box_col(root, "BirckAirlockCanopyCol", -8.0, 8.0, 6.20, 8.80, -7.0, 9.0)
	for ci: int in range(3):
		var cbx: float = -20.0 + float(ci) * 20.0
		_add_box_col(root, "BirckConveyorBayCol_%d" % ci, cbx - 3.1, cbx + 3.1, 0.0, 1.15, -31.4, -24.2)

	# Canonical Socket (1)
	ArchPrimitivesScript.add_socket(root, "Socket_Log_BS04", Vector3(0.0, 1.2, 0.0))
	return root


# ==============================================================================
# 7. Major Landmark 4B — State Street West Armored Quarantine Checkpoint
#    Position: (-320, 0, +285) | Hollow 21.0m W x 6.45m H Drive-Through Portal!
# ==============================================================================

static func build_state_st_checkpoint() -> Node3D:
	var root := Node3D.new()
	root.name = "StateStWestCheckpoint"
	root.position = POS_STATE_ST_CHECKPOINT

	var gate_glb: Node3D = _try_instantiate_glb(&"hero_checkpoint_gate")
	var cache_key: StringName = &"landmark:state_st_checkpoint:glb" if gate_glb != null else &"landmark:state_st_checkpoint:proc"
	var pack: Dictionary
	if _mesh_cache.has(cache_key):
		pack = _mesh_cache[cache_key]
	else:
		var batch: Dictionary = _new_batch()

		if gate_glb == null:
			# 1. Twin Armored Guardhouses strictly OFF 18m State St asphalt (Z[-16.8,-10.6] & Z[+10.6,+16.8])
			for side_z: float in [-1.0, 1.0]:
				var cz: float = side_z * 13.7
				# Heavy sloped concrete blast base
				ArchPrimitivesScript.add_tapered_prism(
					_st_opaque(batch, &"concrete"),
					Vector3(0.0, _BASE_Y, cz),
					Vector2(11.4, 6.2), Vector2(10.6, 5.6), 2.45,
					_vc(0.58, 0.38, 0.0, 0.15), _vc(0.86, 0.18, 0.0, 0.15)
				)
				# Upper armored steel security booth (Y=2.2..7.0m)
				ArchPrimitivesScript.add_box(
					_st_opaque(batch, &"dark_metal"),
					Vector3(0.0, 4.60, cz),
					Vector3(10.2, 4.80, 5.4),
					_vc(0.60, 0.26, 0.0, 0.35), _vc(0.92, 0.10, 0.0, 0.35)
				)
				# Cyber-corruption vertical armor ribs facing State St traffic
				_add_cyber_strip(batch, Vector3(5.10, 4.60, cz), Vector3.RIGHT, 4.2, 3.6, 0.12, true)
				_add_cyber_strip(batch, Vector3(-5.10, 4.60, cz), Vector3.LEFT, 4.2, 3.6, 0.12, true)
				# Glowing crimson observation slit facing roadway
				var road_n: Vector3 = Vector3.BACK if side_z < 0.0 else Vector3.FORWARD
				ArchPrimitivesScript.add_box(
					_st_glass(batch, &"emissive_crimson"),
					Vector3(0.0, 5.20, cz + road_n.z * 2.78),
					Vector3(7.4, 0.65, 0.14),
					_vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45)
				)
				# Rooftop sensor mast & beacon pod (Y=7.0..12.2m)
				ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(0.0, 8.60, cz), Vector3(2.8, 3.2, 2.8), _vc(0.65, 0.20, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))
				ArchPrimitivesScript.add_cylinder(_st_opaque(batch, &"bronze", true), Vector3(0.0, 10.2, cz), 0.18, 0.10, 1.80, 10, true, true)
				ArchPrimitivesScript.add_cylinder(_st_glass(batch, &"emissive_crimson", true), Vector3(0.0, 11.85, cz), 0.28, 0.28, 0.35, 10, true, true)

			# 2. Overhead Armored Security Gantry Bridge spanning 21.2m clear portal (Y = +6.45..+9.80m!)
			ArchPrimitivesScript.add_box(
				_st_opaque(batch, &"dark_metal"),
				Vector3(0.0, 8.125, 0.0),
				Vector3(8.6, 3.35, 22.8),
				_vc(0.58, 0.28, 0.0, 0.35), _vc(0.94, 0.10, 0.0, 0.35)
			)
			# Bronze lower soffit framing + cyber-corruption chevron trim on East & West faces
			ArchPrimitivesScript.add_box(_st_opaque(batch, &"bronze"), Vector3(0.0, 6.52, 0.0), Vector3(9.0, 0.24, 21.6), _vc(0.76, 0.14, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
			_add_cyber_strip(batch, Vector3(4.30, 8.15, 0.0), Vector3.RIGHT, 20.0, 0.65, 0.14, true)
			_add_cyber_strip(batch, Vector3(-4.30, 8.15, 0.0), Vector3.LEFT, 20.0, 0.65, 0.14, true)
			# AURELIUS Holographic Quarantine Signboards above gantry (Y=9.8..12.1m)
			ArchPrimitivesScript.add_box(_st_glass(batch, &"holo_crimson"), Vector3(4.45, 10.95, 0.0), Vector3(0.10, 2.15, 16.5), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
			ArchPrimitivesScript.add_box(_st_glass(batch, &"holo_gold"), Vector3(-4.45, 10.95, 0.0), Vector3(0.10, 2.15, 16.5), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

		# 3. Visual-Only Holographic Laser Scanner Curtain (ZERO collider! Vehicles pass cleanly!)
		ArchPrimitivesScript.add_box(_st_glass(batch, &"holo_crimson"), Vector3(0.0, 5.10, 0.0), Vector3(0.08, 2.50, 19.6), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
		if gate_glb == null:
			# Overhead lane scanner LED bars
			for lz: float in [-6.0, 0.0, 6.0]:
				ArchPrimitivesScript.add_box(_st_glass(batch, &"emissive_gold"), Vector3(4.38, 6.85, lz), Vector3(0.14, 0.28, 3.6), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
				ArchPrimitivesScript.add_box(_st_glass(batch, &"emissive_gold"), Vector3(-4.38, 6.85, lz), Vector3(0.14, 0.28, 3.6), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

		pack = _commit_batch(cache_key, batch)

	_attach_cached_meshes(root, pack, "Checkpoint")
	if gate_glb != null:
		_mount_hero_glb(root, gate_glb, "CheckpointGateHeroVisual", Vector3.ZERO, 0.0, "GateAnchor", "GateMesh")

	# Jolt WORLD_STATIC Colliders — STRICTLY 3 DISJOINT BOXES (Z[-10.6,+10.6], Y[0,+6.45] 100% OPEN!)
	_add_box_col(root, "CheckpointNorthGuardhouseCol", -5.7, 5.7, _BASE_Y, 10.2, -16.8, -10.6)
	_add_box_col(root, "CheckpointSouthGuardhouseCol", -5.7, 5.7, _BASE_Y, 10.2, 10.6, 16.8)
	_add_box_col(root, "CheckpointOverheadGantryCol", -4.6, 4.6, 6.45, 9.85, -11.4, 11.4)

	# Canonical Sockets (2)
	ArchPrimitivesScript.add_socket(root, "Socket_CheckpointGate", Vector3(0.0, 0.0, 0.0))
	ArchPrimitivesScript.add_socket(root, "Socket_InterceptorSpawn", Vector3(10.0, 0.0, 4.0), Vector3(0.0, 90.0, 0.0))
	return root


# ==============================================================================
# 8. Secondary Landmark 1 — BHEE Faraday Lab (Room 007B M01 Player Spawn)
#    Position: (+145, 0, -155) | World X[+125,+165], Z[-177,-143], Y[-0.25,+17.5]
# ==============================================================================

static func build_bhee() -> Node3D:
	var root := Node3D.new()
	root.name = "BheeFaradayLab"
	root.position = POS_BHEE_SPAWN

	var hvac_bhee: Node3D = _try_instantiate_glb(&"hero_rooftop_hvac_array")
	var cache_key: StringName = &"landmark:bhee:glb" if hvac_bhee != null else &"landmark:bhee:proc"
	var pack: Dictionary
	if _mesh_cache.has(cache_key):
		pack = _mesh_cache[cache_key]
	else:
		var batch: Dictionary = _new_batch()

		# 1. North Main Electrical Engineering Wing: local X[-19.5,+19.5], Z[-21.5,-8.5], H=16.5m
		_add_masonry_wing(batch, -19.5, 19.5, -21.5, -8.5, _BASE_Y, 16.5, &"brick", &"limestone_trim", 0.0)
		# Semicircular limestone voussoir arch portal facing South into courtyard (EVEN segments = 10!)
		ArchPrimitivesScript.add_voussoir_arch(
			_st_opaque(batch, &"limestone_portico"),
			Vector3(0.0, 0.0, -8.05),
			4.6, 5.2, 1.1, 0.62, 10, Vector3.BACK, false, _vc(0.84, 0.18, 0.0, 0.20)
		)
		# Classic Electrical Engineering window grid + copper Faraday cage louvers (strictly inside courtyard X[-11,+11]!)
		_add_window_facade_grid(batch, Vector3(0.0, 0.0, -21.5), Vector3.FORWARD, 34.0, 7, [4.0, 8.8, 13.4], 3.0, 2.8, 3, 2, true, &"limestone_trim", 3)
		_add_window_facade_grid(batch, Vector3(0.0, 0.0, -8.5), Vector3.BACK, 21.0, 4, [9.2, 13.6], 2.8, 2.6, 3, 2, false, &"limestone_trim")
		# Rooftop HVAC & Faraday RF Antenna Mast resting cleanly ON Y=16.70 coping top!
		if hvac_bhee == null:
			_add_rooftop_hvac(batch, Vector3(-6.0, 16.70, -15.0), Vector3(8.5, 1.0, 6.0))
		ArchPrimitivesScript.add_cylinder(_st_opaque(batch, &"bronze", true), Vector3(11.0, 16.70, -15.0), 0.18, 0.08, 1.0, 10, true, true)

		# 2. West Wing (ends at Z=+4.5 so HATCH_BHEE (-10,0,+10) stays wide open; inset 0.04m on X_min!)
		_add_masonry_wing(batch, -19.46, -12.5, -8.5, 4.5, _BASE_Y - 0.04, 14.5, &"brick_weathered", &"limestone_trim", 0.0, true, true, 0.04, -0.04)
		_add_window_facade_grid(batch, Vector3(-19.46, 0.0, -2.0), Vector3.LEFT, 10.0, 2, [4.0, 9.2], 3.0, 2.8, 3, 2, true, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(-12.5, 0.0, -2.0), Vector3.RIGHT, 10.0, 2, [4.0, 9.2], 2.8, 2.6, 2, 2, false, &"dark_metal")

		# 3. East Wing: local X[+12.5,+19.46], Z[-8.5,+11.5], H=14.5m (inset 0.04m on X_max!)
		_add_masonry_wing(batch, 12.5, 19.46, -8.5, 11.5, _BASE_Y - 0.04, 14.5, &"brick_weathered", &"limestone_trim", 0.0, true, true, 0.04, -0.04)
		_add_window_facade_grid(batch, Vector3(19.46, 0.0, 1.5), Vector3.RIGHT, 16.0, 3, [4.0, 9.2], 3.2, 2.8, 3, 2, true, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(12.5, 0.0, 1.5), Vector3.LEFT, 16.0, 3, [9.2], 3.0, 2.6, 3, 2, true, &"dark_metal")

		# 4. Open Room 007B Faraday Courtyard Floor Slabs — NOTCHED cleanly around HATCH_BHEE (-10, 0, +10)!
		#    Notch leaves X[-12.6, -7.2], Z[+7.2, +12.0] completely open so SteamGrate_BHEE sits proud & unburied!
		#    North courtyard slab: X[-12.4, +12.4], Z[-8.4, +7.2], Y[-0.22, +0.04]
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"concrete"),
			Vector3(0.0, -0.09, -0.60),
			Vector3(24.8, 0.26, 15.6),
			_vc(0.64, 0.30, 0.0, 0.15), _vc(0.88, 0.16, 0.0, 0.15)
		)
		#    South-East courtyard slab: X[-7.2, +12.4], Z[+7.2, +12.0], Y[-0.21, +0.04] (edge-adjacent at Z=+7.2!)
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"concrete"),
			Vector3(2.60, -0.085, 9.60),
			Vector3(19.6, 0.25, 4.8),
			_vc(0.64, 0.30, 0.0, 0.15), _vc(0.88, 0.16, 0.0, 0.15)
		)
		# Copper/Bronze Faraday Grounding Bus Conduit around courtyard walls
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"bronze"), Vector3(-12.38, 2.6, -2.0), Vector3(0.14, 0.24, 12.0), _vc(0.76, 0.14, 0.0, 0.40), _vc(0.98, 0.05, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"bronze"), Vector3(12.38, 2.6, 1.5), Vector3(0.14, 0.24, 18.0), _vc(0.76, 0.14, 0.0, 0.40), _vc(0.98, 0.05, 0.0, 0.40))

		# 5. Walkable 2F Faraday Balcony (Y=4.5m, for Socket_Log_BS02 (0,4.5,-6.5)) + East Stair Flight
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"dark_metal"),
			Vector3(1.0, 4.35, -6.75),
			Vector3(21.6, 0.30, 3.50),
			_vc(0.62, 0.24, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35)
		)
		# Balcony handrail along South edge (Z=-5.05) leaving stair landing at X[+9.2,+11.8] open
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(-0.6, 5.45, -5.05), Vector3(18.4, 0.10, 0.10), _vc(0.74, 0.14, 0.0, 0.35), _vc(0.96, 0.05, 0.0, 0.35))
		ArchPrimitivesScript.add_box(_st_glass(batch, &"glass_dark"), Vector3(-0.6, 4.96, -5.05), Vector3(18.0, 0.86, 0.06), _vc(0.85, 0.0, 0.0, 0.40), _vc(1.0, 0.0, 0.0, 0.40))
		# Balcony support struts at X=-8.5, +4.0
		for bx: float in [-8.5, 4.0]:
			ArchPrimitivesScript.add_cylinder(_st_opaque(batch, &"dark_metal", true), Vector3(bx, 0.04, -5.4), 0.18, 0.18, 4.16, 10, true, true)
		# Exterior Stair Flight climbing North along East Wing inner face: stops at Z=-4.96 (0.04m clear of balcony!)
		_add_stair_flight(batch, null, "", Vector3(10.8, 0.04, 2.50), Vector3.FORWARD, 1.94, 7.46, 4.445, 12)

		pack = _commit_batch(cache_key, batch)

	_attach_cached_meshes(root, pack, "Bhee")
	if hvac_bhee != null:
		_mount_hero_glb(root, hvac_bhee, "BheeRooftopHvacHeroVisual", Vector3(-6.0, 16.70, -15.0), 0.0, "HvacAnchor", "HvacMesh")

	# Jolt WORLD_STATIC Colliders (Courtyard (0,0,0) open & HATCH_BHEE (-10,0,+10) strictly NOTCHED clear!)
	_add_box_col(root, "BheeNorthWingCol", -19.7, 19.7, _BASE_Y, 16.9, -21.7, -8.4)
	_add_box_col(root, "BheeWestWingCol", -19.7, -12.4, _BASE_Y, 14.9, -8.5, 4.6)
	_add_box_col(root, "BheeEastWingCol", 12.4, 19.7, _BASE_Y, 14.9, -8.5, 11.7)
	_add_box_col(root, "BheeCourtyardFloorCol", -12.4, 12.4, -0.22, 0.04, -8.4, 7.2)
	_add_box_col(root, "BheeCourtyardFloorSECol", -7.2, 12.4, -0.21, 0.04, 7.2, 12.0)
	_add_box_col(root, "BheeBalcony2FCol", -9.8, 11.8, 4.20, 4.50, -8.5, -5.0)
	var b_stair := _basis_for_normal(Vector3.FORWARD) * Basis(Vector3.RIGHT, -atan2(4.46, 7.5))
	ArchPrimitivesScript.create_static_box_collider(
		"BheeBalconyStairCol",
		Vector3(10.8, 2.09, -1.25),
		Vector3(1.94, 0.36, sqrt(7.5 * 7.5 + 4.46 * 4.46) + 0.12),
		root,
		b_stair
	)

	# Canonical Sockets (3)
	ArchPrimitivesScript.add_socket(root, "Socket_PlayerSpawn_BHEE", Vector3(0.0, 0.0, 0.0))
	ArchPrimitivesScript.add_socket(root, "Socket_Log_BS02", Vector3(0.0, 4.5, -6.5))
	ArchPrimitivesScript.add_socket(root, "Socket_Hatch_BHEE", Vector3(-10.0, 0.0, 10.0))
	return root


# ==============================================================================
# 9. Secondary Landmark 2 — Purdue MATH Tower (32m Iconic Vertical Slab + Penthouse)
#    Position: (-105, 0, +145) | World X[-125,-85], Z[+123,+167], Y[-0.25,+35.2]
# ==============================================================================

static func build_math() -> Node3D:
	var root := Node3D.new()
	root.name = "MathBuilding"
	root.position = POS_MATH

	var hvac_math_n: Node3D = _try_instantiate_glb(&"hero_rooftop_hvac_array")
	var hvac_math_s: Node3D = _try_instantiate_glb(&"hero_rooftop_hvac_array")
	var use_glb_hvac: bool = (hvac_math_n != null or hvac_math_s != null)
	var cache_key: StringName = &"landmark:math:glb" if use_glb_hvac else &"landmark:math:proc"
	var pack: Dictionary
	if _mesh_cache.has(cache_key):
		pack = _mesh_cache[cache_key]
	else:
		var batch: Dictionary = _new_batch()

		# 1. Broad 2-Story Limestone & Brick Lecture Podium: local X[-19.5,+19.5], Z[-21.5,+21.5], H=7.6m (coping top 7.80)
		_add_masonry_wing(batch, -19.5, 19.5, -21.5, 21.5, _BASE_Y, 7.6, &"brick_weathered", &"limestone_trim", 0.0)
		_add_window_facade_grid(batch, Vector3(19.5, 0.0, 0.0), Vector3.RIGHT, 36.0, 7, [4.2], 3.4, 3.0, 3, 2, true, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(-19.5, 0.0, 0.0), Vector3.LEFT, 36.0, 7, [4.2], 3.4, 3.0, 3, 2, true, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(0.0, 0.0, -21.5), Vector3.FORWARD, 32.0, 6, [4.2], 3.4, 3.0, 3, 2, false, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(0.0, 0.0, 21.5), Vector3.BACK, 32.0, 6, [4.2], 3.4, 3.0, 3, 2, true, &"limestone_trim")

		# 2. Iconic 9-Story Vertical Brick & Limestone Slab Tower resting cleanly ON Y=7.80 podium coping!
		_add_masonry_wing(batch, -11.5, 11.5, -19.0, 19.0, 7.80, 32.0, &"brick", &"limestone", 0.0, false, true)
		# Rhythmic vertical Indiana limestone brise-soleil fins along East (+X) and West (-X) faces
		for fi: int in range(9):
			var fz: float = -16.8 + float(fi) * 4.2
			for sx: float in [-1.0, 1.0]:
				ArchPrimitivesScript.add_box(
					_st_opaque(batch, &"limestone_trim"),
					Vector3(sx * 11.82, 19.7, fz),
					Vector3(0.68, 23.0, 0.42),
					_vc(0.70, 0.25, 0.0, 0.20), _vc(0.98, 0.06, 0.0, 0.20)
				)
		# Multi-floor illuminated Math/CS office windows (6 upper stories across E, W, N, S)
		var tower_floors: Array[float] = [10.4, 14.0, 17.6, 21.2, 24.8, 28.4]
		_add_window_facade_grid(batch, Vector3(11.5, 0.0, 0.0), Vector3.RIGHT, 33.6, 8, tower_floors, 2.8, 2.1, 3, 2, true, &"dark_metal", 4)
		_add_window_facade_grid(batch, Vector3(-11.5, 0.0, 0.0), Vector3.LEFT, 33.6, 8, tower_floors, 2.8, 2.1, 3, 2, true, &"dark_metal", 3)
		_add_window_facade_grid(batch, Vector3(0.0, 0.0, -19.0), Vector3.FORWARD, 18.0, 4, tower_floors, 2.8, 2.1, 2, 2, false, &"dark_metal", 3)
		_add_window_facade_grid(batch, Vector3(0.0, 0.0, 19.0), Vector3.BACK, 18.0, 4, tower_floors, 2.8, 2.1, 2, 2, true, &"dark_metal", 3)

		# Cyber-corruption vertical data vein running down the North-East corner toward Memorial Mall
		_add_cyber_strip(batch, Vector3(11.5, 19.8, -17.8), Vector3.RIGHT, 0.55, 22.0, 0.14, true)

		# 3. Rooftop Mechanical Penthouse resting ON Y=32.20 tower coping + Beacon resting ON Y=34.78 bronze cap!
		if not use_glb_hvac:
			_add_rooftop_hvac(batch, Vector3(0.0, 32.20, 0.0), Vector3(12.0, 2.40, 18.0))
			ArchPrimitivesScript.add_cylinder(_st_opaque(batch, &"bronze", true), Vector3(0.0, 34.78, 0.0), 0.24, 0.12, 0.40, 10, true, true)
			ArchPrimitivesScript.add_box(_st_glass(batch, &"emissive_gold"), Vector3(6.12, 33.4, 0.0), Vector3(0.10, 0.40, 14.0), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

		pack = _commit_batch(cache_key, batch)

	_attach_cached_meshes(root, pack, "Math")
	if hvac_math_n != null:
		_mount_hero_glb(root, hvac_math_n, "MathNorthRooftopHvacHeroVisual", Vector3(0.0, 32.20, -4.2), 0.0, "HvacAnchor", "HvacMesh")
	if hvac_math_s != null:
		_mount_hero_glb(root, hvac_math_s, "MathSouthRooftopHvacHeroVisual", Vector3(0.0, 32.20, 4.2), 180.0, "HvacAnchor", "HvacMesh")

	# Jolt WORLD_STATIC Colliders
	_add_box_col(root, "MathPodiumCol", -19.7, 19.7, _BASE_Y, 7.8, -21.7, 21.7)
	_add_box_col(root, "MathTowerShaftCol", -12.0, 12.0, 7.6, 32.4, -19.3, 19.3)
	_add_box_col(root, "MathPenthouseCol", -6.2, 6.2, 32.0, 35.0, -9.2, 9.2)

	# Canonical Sockets (2)
	ArchPrimitivesScript.add_socket(root, "Socket_Log_BS06", Vector3(0.0, -12.0, 0.0))
	ArchPrimitivesScript.add_socket(root, "Socket_Hatch_AnvilEntry", Vector3(16.0, 0.0, -24.0))
	return root


# ==============================================================================
# 10. Secondary Landmark 3 — Elliott Hall of Music (Art Deco Auditorium Block)
#     Position: (-135, 0, -55) | World X[-159,-106], Z[-75,-35], Y[-0.25,+23.5]
# ==============================================================================

static func build_elliott() -> Node3D:
	var root := Node3D.new()
	root.name = "ElliottHall"
	root.position = POS_ELLIOTT_HALL

	var cache_key: StringName = &"landmark:elliott"
	var pack: Dictionary
	if _mesh_cache.has(cache_key):
		pack = _mesh_cache[cache_key]
	else:
		var batch: Dictionary = _new_batch()

		# 1. West Art Deco Stage Fly-Tower: local X[-23.5,-6.0], Z[-19.5,+19.5], H=23.2m (coping top 23.40)
		_add_masonry_wing(batch, -23.5, -6.0, -19.5, 19.5, _BASE_Y, 23.2, &"limestone", &"limestone_portico", 0.0)
		# Art Deco stepped parapet crown resting cleanly ON Y=23.40 coping top (Y=23.40..23.70)
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"limestone_trim"),
			Vector3(-14.75, 23.55, 0.0),
			Vector3(14.5, 0.30, 33.0),
			_vc(0.78, 0.18, 0.0, 0.20), _vc(0.98, 0.06, 0.0, 0.20)
		)

		# 2. North & South Auditorium Flanks framing Open East Orchestra Vestibule at (0, 1.2, 0)!
		#    Inset 0.04m on outer Z=+-19.46 + staggered base & watertable -> 0 Fly-Tower seam Z-fighting!
		_add_masonry_wing(batch, -6.0, 27.5, -19.46, -6.0, _BASE_Y - 0.04, 16.5, &"brick", &"limestone_trim", 0.0, true, true, 0.04, -0.04)
		_add_masonry_wing(batch, -6.0, 27.5, 6.0, 19.46, _BASE_Y - 0.04, 16.5, &"brick", &"limestone_trim", 0.0, true, true, 0.04, -0.04)
		# Upper Auditorium Hall Bridge above open vestibule (Y[+5.5,+15.6], stepped Art Deco setback!)
		_add_masonry_wing(batch, -5.9, 27.4, -5.95, 5.95, 5.5, 15.6, &"limestone", &"limestone_portico", 0.0, false, false)
		# Walkable Vestibule Marble/Concrete Floor Slab (Y[-0.22,+0.05], strictly clear underground!)
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"concrete"),
			Vector3(10.75, -0.085, 0.0),
			Vector3(33.4, 0.27, 11.96),
			_vc(0.66, 0.24, 0.0, 0.15), _vc(0.90, 0.12, 0.0, 0.15)
		)

		# 3. Monumental Art Deco Fluted Pilasters along North, South & East Facades
		for pi: int in range(6):
			var px: float = -2.0 + float(pi) * 5.4
			for sz: float in [-1.0, 1.0]:
				ArchPrimitivesScript.add_box(
					_st_opaque(batch, &"limestone_portico"),
					Vector3(px, 8.2, sz * 19.72),
					Vector3(1.15, 15.2, 0.48),
					_vc(0.72, 0.22, 0.0, 0.20), _vc(0.98, 0.06, 0.0, 0.20)
				)
		# Fluted Ionic/Doric limestone columns framing the East Grand Vestibule Entrance
		for cz: float in [-14.5, -9.5, 9.5, 14.5]:
			ArchPrimitivesScript.add_fluted_column(
				_st_opaque(batch, &"limestone_portico", true),
				Vector3(27.8, 0.05, cz),
				0.58, 14.8, 14, &"doric",
				_vc(0.74, 0.24, 0.0, 0.20), _vc(0.98, 0.08, 0.0, 0.20)
			)

		# 4. East Art Deco Marquee Canopy (X[+24,+29], Z[-9,+9], Y[+4.5,+5.3]) + Bronze Glow Trim
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"dark_metal"), Vector3(26.5, 4.90, 0.0), Vector3(5.0, 0.80, 18.0), _vc(0.62, 0.22, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"bronze"), Vector3(26.5, 5.34, 0.0), Vector3(5.2, 0.16, 18.4), _vc(0.78, 0.12, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_glass(batch, &"emissive_gold"), Vector3(29.06, 4.90, 0.0), Vector3(0.12, 0.42, 17.2), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
		ArchPrimitivesScript.add_box(_st_glass(batch, &"holo_gold"), Vector3(28.90, 6.25, 0.0), Vector3(0.10, 1.45, 11.4), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

		# Tall Art Deco vertical windows on East upper facade & North/South bays
		_add_window_facade_grid(batch, Vector3(27.5, 0.0, 0.0), Vector3.RIGHT, 10.0, 3, [10.6], 2.2, 6.4, 2, 4, true, &"bronze")
		_add_window_facade_grid(batch, Vector3(11.0, 0.0, -19.46), Vector3.FORWARD, 28.0, 5, [8.6], 2.6, 8.2, 2, 4, true, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(11.0, 0.0, 19.46), Vector3.BACK, 28.0, 5, [8.6], 2.6, 8.2, 2, 4, true, &"limestone_trim")

		pack = _commit_batch(cache_key, batch)

	_attach_cached_meshes(root, pack, "Elliott")

	# Jolt WORLD_STATIC Colliders (East Orchestra Vestibule X[-6,+27.5], Z[-6,+6], Y[+0.05,+5.5] OPEN!)
	_add_box_col(root, "ElliottFlyTowerCol", -23.7, -6.0, _BASE_Y, 23.5, -19.7, 19.7)
	_add_box_col(root, "ElliottNorthFlankCol", -6.0, 27.7, _BASE_Y, 16.9, -19.7, -6.0)
	_add_box_col(root, "ElliottSouthFlankCol", -6.0, 27.7, _BASE_Y, 16.9, 6.0, 19.7)
	_add_box_col(root, "ElliottUpperBridgeCol", -6.0, 27.7, 5.50, 16.9, -6.0, 6.0)
	_add_box_col(root, "ElliottVestibuleFloorCol", -6.0, 28.0, -0.25, 0.05, -6.0, 6.0)
	_add_box_col(root, "ElliottMarqueeCanopyCol", 24.0, 29.1, 4.50, 5.42, -9.2, 9.2)

	# Canonical Socket (1)
	ArchPrimitivesScript.add_socket(root, "Socket_Log_BS09", Vector3(0.0, 1.2, 0.0))
	return root


# ==============================================================================
# 11. Secondary Landmark 4 — Purdue Armory & Reamer Garage Annex
#     Position: (-190, 0, -285) | Massing shifted into local X[-46,-6] (4m W of Univ St!)
# ==============================================================================

static func build_armory() -> Node3D:
	var root := Node3D.new()
	root.name = "PurdueArmoryReamerGarage"
	root.position = POS_ARMORY

	var cache_key: StringName = &"landmark:armory"
	var pack: Dictionary
	if _mesh_cache.has(cache_key):
		pack = _mesh_cache[cache_key]
	else:
		var batch: Dictionary = _new_batch()

		# 1. Fortress-Style Brick Drill Hall: local X[-45,-7], Z[-23,+10], H=12.2m (coping top 12.40)
		_add_masonry_wing(batch, -45.0, -7.0, -23.0, 10.0, _BASE_Y, 12.2, &"brick_dark", &"limestone_trim", 0.0)

		# Stepped Vaulted Barrel Roof Truss resting cleanly ON Y=12.40 coping top (rising to Y=16.55m)
		ArchPrimitivesScript.add_tapered_prism(
			_st_opaque(batch, &"dark_metal"),
			Vector3(-26.0, 12.40, -6.5),
			Vector2(37.6, 32.2), Vector2(36.4, 21.0), 2.45,
			_vc(0.60, 0.32, 0.0, 0.30), _vc(0.88, 0.15, 0.0, 0.30)
		)
		ArchPrimitivesScript.add_tapered_prism(
			_st_opaque(batch, &"dark_metal"),
			Vector3(-26.0, 14.85, -6.5),
			Vector2(36.4, 21.0), Vector2(35.0, 6.5), 1.70,
			_vc(0.68, 0.22, 0.0, 0.30), _vc(0.96, 0.08, 0.0, 0.30)
		)
		# Roof skylight monitor rib
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"win_gold"), Vector3(-26.0, 15.15, -17.1), Vector3(28.0, 0.70, 0.14), _vc(0.95, 0.0, 0.0, 0.40), _vc(1.0, 0.0, 0.0, 0.40))
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"win_gold"), Vector3(-26.0, 15.15, 4.1), Vector3(28.0, 0.70, 0.14), _vc(0.95, 0.0, 0.0, 0.40), _vc(1.0, 0.0, 0.0, 0.40))

		# 2. 4 Crenellated Brick Corner Turrets (H=17.6m, staggered base/watertable -> 0 Drill Hall overlap!)
		var turret_corners: Array[Vector2] = [
			Vector2(-43.6, -21.6), Vector2(-8.4, -21.6),
			Vector2(-43.6, 8.6), Vector2(-8.4, 8.6),
		]
		for tc: Vector2 in turret_corners:
			_add_masonry_wing(batch, tc.x - 2.3, tc.x + 2.3, tc.y - 2.3, tc.y + 2.3, _BASE_Y - 0.04, 16.4, &"brick", &"limestone_trim", 0.0, true, true, 0.08, -0.04)
			# Battlement merlons resting cleanly ON Y=16.60 turret coping (Y=16.60..17.60m)
			for mx: float in [-1.8, 0.0, 1.8]:
				for mz: float in [-1.8, 1.8]:
					ArchPrimitivesScript.add_box(_st_opaque(batch, &"limestone_trim"), Vector3(tc.x + mx, 17.10, tc.y + mz), Vector3(0.85, 1.0, 0.65), _vc(0.75, 0.20, 0.0, 0.20), _vc(0.98, 0.06, 0.0, 0.20))

		# East Semicircular Limestone Entrance Arch facing N. University St (EVEN segments = 10!)
		ArchPrimitivesScript.add_voussoir_arch(
			_st_opaque(batch, &"limestone_portico"),
			Vector3(-6.55, 0.0, -6.5),
			5.2, 6.0, 1.2, 0.68, 10, Vector3.RIGHT, false, _vc(0.86, 0.16, 0.0, 0.20)
		)
		_add_window_facade_grid(batch, Vector3(-7.0, 0.0, -6.5), Vector3.RIGHT, 22.0, 4, [8.4], 3.2, 2.8, 3, 2, true, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(-26.0, 0.0, -23.0), Vector3.FORWARD, 30.0, 6, [4.6, 8.8], 3.0, 2.6, 3, 2, true, &"limestone_trim")
		_add_window_facade_grid(batch, Vector3(-45.0, 0.0, -6.5), Vector3.LEFT, 24.0, 5, [4.6, 8.8], 3.0, 2.6, 3, 2, false, &"limestone_trim")

		# 3. Reamer Garage South Annex: local X[-34,-7], Z[+10,+21.5], H=7.4m
		#    With open recessed East Garage Bay Alcove X[-11.5,-6.5], Z[+12.5,+19.5] for Socket_Log_BS07 (-7.5,1.2,+16)!
		_add_masonry_wing(batch, -34.0, -11.5, 10.05, 21.5, _BASE_Y - 0.04, 7.4, &"brick_weathered", &"limestone_trim", 0.0, true, true, 0.04, -0.04)
		_add_masonry_wing(batch, -11.45, -7.0, 10.05, 12.45, _BASE_Y - 0.08, 7.0, &"brick_weathered", &"limestone_trim", 0.0, false, false)
		_add_masonry_wing(batch, -11.45, -7.0, 19.55, 21.46, _BASE_Y - 0.08, 7.0, &"brick_weathered", &"limestone_trim", 0.0, false, false)
		_add_masonry_wing(batch, -11.45, -7.0, 12.5, 19.5, 4.8, 6.7, &"brick_weathered", &"limestone_trim", 0.0, false, false)
		# Alcove walkable concrete slab (Y[-0.22, +0.05]) & Boilermaker Special gold garage header strip
		ArchPrimitivesScript.add_box(_st_opaque(batch, &"concrete"), Vector3(-9.0, -0.085, 16.0), Vector3(5.2, 0.27, 7.2), _vc(0.62, 0.30, 0.0, 0.15), _vc(0.88, 0.14, 0.0, 0.15))
		ArchPrimitivesScript.add_box(_st_glass(batch, &"emissive_gold"), Vector3(-6.90, 5.10, 16.0), Vector3(0.14, 0.24, 6.8), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

		pack = _commit_batch(cache_key, batch)

	_attach_cached_meshes(root, pack, "Armory")

	# Jolt WORLD_STATIC Colliders (strictly West of local X=-6.0 -> World X=-196.0, 4m clear of Univ St!)
	_add_box_col(root, "ArmoryDrillHallCol", -45.8, -6.2, _BASE_Y, 16.6, -23.8, 10.6)
	_add_box_col(root, "ReamerAnnexWestCol", -34.2, -11.5, _BASE_Y, 7.4, 10.0, 21.7)
	_add_box_col(root, "ReamerAnnexNorthJambCol", -11.5, -6.8, _BASE_Y, 7.4, 10.0, 12.5)
	_add_box_col(root, "ReamerAnnexSouthJambCol", -11.5, -6.8, _BASE_Y, 7.4, 19.5, 21.7)
	_add_box_col(root, "ReamerAnnexHeaderCol", -11.5, -6.8, 4.80, 7.4, 12.5, 19.5)
	_add_box_col(root, "ReamerAlcoveFloorCol", -11.5, -6.4, -0.25, 0.05, 12.5, 19.5)

	# Canonical Socket (1)
	ArchPrimitivesScript.add_socket(root, "Socket_Log_BS07", Vector3(-7.5, 1.2, 16.0))
	return root


# ==============================================================================
# 12. Secondary Landmark 5 — Chauncey / Wabash East State St Quarantine Barricade
#     Position: (+365, 0, +285) | World X[+360,+370], Z[+271,+299], Y[-0.25,+12.0]
# ==============================================================================

static func build_wabash_barricade() -> Node3D:
	var root := Node3D.new()
	root.name = "ChaunceyWabashBarricade"
	root.position = POS_CHAUNCEY_BARRICADE

	var cache_key: StringName = &"landmark:wabash_barricade"
	var pack: Dictionary
	if _mesh_cache.has(cache_key):
		pack = _mesh_cache[cache_key]
	else:
		var batch: Dictionary = _new_batch()

		# 1. Heavy Sloped Concrete & Armored Steel Quarantine Blast Wall (Z[-13.8,+13.8], H=5.4m)
		ArchPrimitivesScript.add_tapered_prism(
			_st_opaque(batch, &"concrete"),
			Vector3(0.0, _BASE_Y, 0.0),
			Vector2(5.6, 27.6), Vector2(3.4, 26.8), 3.65,
			_vc(0.56, 0.42, 0.05, 0.15), _vc(0.84, 0.22, 0.05, 0.15)
		)
		ArchPrimitivesScript.add_box(
			_st_opaque(batch, &"dark_metal"),
			Vector3(0.0, 4.40, 0.0),
			Vector3(3.6, 2.00, 27.0),
			_vc(0.58, 0.28, 0.0, 0.35), _vc(0.92, 0.10, 0.0, 0.35)
		)
		# Cyber-corruption circuit armor stripe facing West down State St (VP02 vista!)
		_add_cyber_strip(batch, Vector3(-1.80, 4.40, 0.0), Vector3.LEFT, 25.0, 1.20, 0.14, true)
		_add_cyber_strip(batch, Vector3(1.80, 4.40, 0.0), Vector3.RIGHT, 25.0, 1.20, 0.14, false)

		# 2. 4 Armored Containment Buttress Towers (staggered underground base -0.29 -> 0 underground Z-fight!)
		for tz: float in [-12.0, -4.2, 4.2, 12.0]:
			ArchPrimitivesScript.add_tapered_prism(
				_st_opaque(batch, &"dark_metal"),
				Vector3(0.0, _BASE_Y - 0.04, tz),
				Vector2(8.8, 3.2), Vector2(6.6, 2.4), 8.89,
				_vc(0.58, 0.30, 0.0, 0.35), _vc(0.92, 0.10, 0.0, 0.35)
			)
			ArchPrimitivesScript.add_box(
				_st_opaque(batch, &"cyber_high"),
				Vector3(-3.42, 6.20, tz),
				Vector3(0.24, 4.60, 1.80),
				_vc(0.75, 0.12, 0.92, 0.45), _vc(1.0, 0.04, 0.98, 0.45)
			)
			# Upper emitter spire & crimson warning beacon (Y=8.6..12.0m)
			ArchPrimitivesScript.add_cylinder(_st_opaque(batch, &"bronze", true), Vector3(0.0, 8.60, tz), 0.72, 0.42, 2.75, 10, true, true)
			ArchPrimitivesScript.add_cylinder(_st_glass(batch, &"emissive_crimson", true), Vector3(0.0, 11.35, tz), 0.50, 0.50, 0.65, 10, true, true)

		# 3. Towering Crimson & Gold Holographic Quarantine Containment Shield (Y=5.4..11.2m)
		ArchPrimitivesScript.add_box(_st_glass(batch, &"holo_crimson"), Vector3(-0.35, 8.30, 0.0), Vector3(0.14, 5.70, 24.0), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
		ArchPrimitivesScript.add_box(_st_glass(batch, &"holo_gold"), Vector3(-1.95, 9.60, 0.0), Vector3(0.10, 1.85, 14.5), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

		pack = _commit_batch(cache_key, batch)

	_attach_cached_meshes(root, pack, "WabashBarricade")

	# Jolt WORLD_STATIC Colliders (Solid East State St quarantine seal; counts as perimeter collider)
	_add_box_col(root, "WabashBarricadeWallCol", -3.0, 3.0, _BASE_Y, 11.6, -13.9, 13.9)
	_add_box_col(root, "WabashBarricadeButtressNorthCol", -4.4, 4.4, _BASE_Y, 11.8, -13.8, -10.2)
	_add_box_col(root, "WabashBarricadeButtressSouthCol", -4.4, 4.4, _BASE_Y, 11.8, 10.2, 13.8)

	# Canonical Socket (1)
	ArchPrimitivesScript.add_socket(root, "Socket_WabashBarricade", Vector3(-4.0, 0.0, 0.0), Vector3(0.0, -90.0, 0.0))
	return root


# ==============================================================================
# 13. Ceremonial Purdue Brick-and-Limestone Campus Archways (4 Clear Mall Sites)
# ==============================================================================

static func build_campus_archways() -> Node3D:
	var container := Node3D.new()
	container.name = "CampusArchways"
	container.position = Vector3.ZERO

	var archway_sites: Array[Dictionary] = [
		{"name": "PurdueArchway_CentennialNorth", "pos": Vector3(65.0, 0.02, -108.5), "rot_y": 0.0},
		{"name": "PurdueArchway_CentennialSouth", "pos": Vector3(65.0, 0.02, 178.0), "rot_y": 0.0},
		{"name": "PurdueArchway_HelloWalkWest", "pos": Vector3(-75.0, 0.02, 50.0), "rot_y": 90.0},
		{"name": "PurdueArchway_MemorialSouth", "pos": Vector3(0.0, 0.02, 235.0), "rot_y": 0.0},
	]

	for site: Dictionary in archway_sites:
		var arch_glb: Node3D = _try_instantiate_glb(&"hero_purdue_archway")
		if arch_glb == null:
			continue
		var arch_node := Node3D.new()
		arch_node.name = String(site["name"])
		arch_node.position = site["pos"] as Vector3
		arch_node.rotation_degrees = Vector3(0.0, float(site["rot_y"]), 0.0)
		arch_node.scale = Vector3.ONE

		_mount_hero_glb(arch_node, arch_glb, "ArchwayHeroVisual", Vector3.ZERO, 0.0, "ArchwayAnchor", "ArchwayMesh")

		# 3-box WORLD_STATIC (0x01 / 0x00) Jolt colliders preserving exact 5.60 x 5.20m open walk-through portal
		_add_box_col(arch_node, "LeftPierCol", -5.00, -2.82, 0.0, 6.20, -1.20, 1.20)
		_add_box_col(arch_node, "RightPierCol", 2.82, 5.00, 0.0, 6.20, -1.20, 1.20)
		_add_box_col(arch_node, "HeaderArchCol", -5.00, 5.00, 5.25, 7.50, -1.20, 1.20)

		container.add_child(arch_node)

	return container


# ==============================================================================
# 14. Autoload-Safe Hero .glb Loader & Descendant Sanitizers
# ==============================================================================

static func _get_asset_registry() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var root_vp: Window = (ml as SceneTree).root
		if root_vp != null:
			return root_vp.get_node_or_null("AssetRegistry")
	return null


static func _is_glb_import_ready(glb_path: String) -> bool:
	if glb_path.is_empty():
		return false
	if not OS.has_feature("standalone") and not FileAccess.file_exists(glb_path + ".import"):
		return false
	return ResourceLoader.exists(glb_path)


static func _subtree_has_valid_mesh(root: Node) -> bool:
	if root == null or not is_instance_valid(root):
		return false
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				return true
		for ch: Node in cur.get_children():
			stack.append(ch)
	return false


static func _try_instantiate_glb(asset_id: StringName) -> Node3D:
	var glb_path: String = "res://assets/models/%s.glb" % String(asset_id)
	var reg: Node = _get_asset_registry()
	if reg != null and reg.has_method(&"resolve_glb_path"):
		var resolved: String = str(reg.call(&"resolve_glb_path", asset_id))
		if not resolved.is_empty():
			glb_path = resolved
	var import_ready: bool = _is_glb_import_ready(glb_path)
	var reg_has_glb: bool = false
	if reg != null:
		if reg.has_method(&"has_glb"):
			reg_has_glb = bool(reg.call(&"has_glb", asset_id))
		elif reg.has_method(&"has_glb_override"):
			reg_has_glb = bool(reg.call(&"has_glb_override", asset_id))
	if reg != null and reg.has_method(&"instantiate_visual") and (import_ready or reg_has_glb):
		var inst_var: Variant = reg.call(&"instantiate_visual", asset_id, Callable())
		if is_instance_valid(inst_var) and inst_var is Node3D:
			var n3: Node3D = inst_var as Node3D
			if _subtree_has_valid_mesh(n3):
				return n3
			n3.free()
		elif is_instance_valid(inst_var) and inst_var is Node:
			(inst_var as Node).free()
	if import_ready:
		var res: Resource = ResourceLoader.load(glb_path)
		if res is PackedScene:
			var raw: Node = (res as PackedScene).instantiate()
			if raw is Node3D and _subtree_has_valid_mesh(raw):
				return raw as Node3D
			if raw != null:
				raw.free()
	return null


static func _mount_hero_glb(
	parent: Node3D,
	glb_node: Node3D,
	node_name: String,
	local_pos: Vector3,
	rot_y_deg: float,
	anchor_prefix: String,
	mesh_prefix: String
) -> void:
	glb_node.name = node_name
	glb_node.position = local_pos
	glb_node.rotation_degrees = Vector3(0.0, rot_y_deg, 0.0)
	glb_node.scale = Vector3.ONE
	_sanitize_hero_glb(glb_node, anchor_prefix, mesh_prefix)
	var hero_vis_end: float = 0.0
	var hero_disable_shadow: bool = false
	if node_name.contains("Hvac"):
		hero_vis_end = 135.0
		hero_disable_shadow = true
	elif node_name.contains("Archway"):
		hero_vis_end = 210.0
		hero_disable_shadow = true
	elif node_name.contains("CheckpointGate"):
		hero_vis_end = 220.0
		hero_disable_shadow = true
	elif node_name.contains("PmuSpireRoost"):
		hero_vis_end = 240.0
		hero_disable_shadow = true
	if hero_vis_end > 0.0:
		var hero_stack: Array[Node] = [glb_node]
		while not hero_stack.is_empty():
			var hcur: Node = hero_stack.pop_back()
			if hcur is MeshInstance3D:
				var hmi: MeshInstance3D = hcur as MeshInstance3D
				if hero_disable_shadow:
					hmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				hmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
				hmi.visibility_range_end = hero_vis_end
				hmi.visibility_range_end_margin = 16.0
				hmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			for hch: Node in hcur.get_children():
				hero_stack.append(hch)
	parent.add_child(glb_node)


static func _sanitize_hero_glb(glb_root: Node3D, anchor_prefix: String, mesh_prefix: String) -> void:
	var forbidden: Array[String] = [
		"hatch",
		"coupler",
		"resonance",
		"relay",
		"pylon",
		"regulator",
		"callbox",
		"bluelight",
	]
	var anchor_idx: int = 0
	var mesh_idx: int = 0
	var stack: Array[Node] = []
	for ch: Node in glb_root.get_children():
		stack.append(ch)
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch: Node in cur.get_children():
			stack.append(ch)
		var lower: String = String(cur.name).to_lower()
		if lower.begins_with("socket_"):
			cur.name = "%s_%d" % [anchor_prefix, anchor_idx]
			anchor_idx += 1
			continue
		var has_forbidden: bool = false
		for tok: String in forbidden:
			if lower.contains(tok):
				has_forbidden = true
				break
		if has_forbidden:
			if cur is MeshInstance3D:
				cur.name = "%s_%d" % [mesh_prefix, mesh_idx]
				mesh_idx += 1
			else:
				cur.name = "%s_%d" % [anchor_prefix, anchor_idx]
				anchor_idx += 1
