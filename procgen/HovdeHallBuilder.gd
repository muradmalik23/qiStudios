class_name HovdeHallBuilder
extends RefCounted
## Procedural Hero Landmark Builder: Frederick L. Hovde Hall of Administration
## Canonical campus coordinates: (-25.0, 0.0, -135.0)
## Footprint: 64m (X) x 28m (Z) Georgian Revival Purdue red brick & Indiana limestone
## administrative headquarters facing South (+Z) toward Bell Tower Plaza, with
## hero-articulated East/West side wings (framed in VP03), 4-column fluted Ionic
## portico, 9 ceremonial steps, walkable 2F Executive Balcony (LOG_BS_08), ornate
## arched roof cupola w/ glowing beacon, Dual Plasma Auto-Turret pedestals, and
## AURELIUS security conduits.
##
## Architecture:
## - Single cached 10-surface ArrayMesh (10 draw calls) via ArchPrimitives.
## - 19 Jolt WORLD_STATIC (0x01 / 0x00) primitive colliders (smooth steps ramp + balcony rails).
## - 7 standardized Socket_* Marker3D anchors & 2 non-shadow-casting OmniLight3Ds.
## - Strictly 0.0000 m^2 coplanar same-normal Z-fighting across all surfaces.

const _Arch := preload("res://procgen/ArchPrimitives.gd")
const _Materials := preload("res://materials/MaterialLibrary.gd")
const _PhysicsLayers := preload("res://core/PhysicsLayers.gd")

const ASSET_ID: StringName = &"landmark_hovde_hall"
const CANONICAL_POSITION: Vector3 = Vector3(-25.0, 0.0, -135.0)
const FOOTPRINT_SIZE: Vector2 = Vector2(64.0, 28.0)
const MAIN_HEIGHT_M: float = 20.3
const TOTAL_HEIGHT_M: float = 25.85

# Vertex color sub-IDs (strictly < 0.99 so brick/limestone is_default_white == 0.0)
const _SUB_BRICK: float = 0.00
const _SUB_LIMESTONE: float = 0.20
const _SUB_PORTICO: float = 0.25
const _SUB_TRIM: float = 0.30
const _SUB_METAL: float = 0.50
const _SUB_BRONZE: float = 0.70
const _SUB_WINDOW: float = 0.85
const _SUB_CYBER: float = 0.90

static var _cached_mesh: ArrayMesh = null


# ==============================================================================
# Public API
# ==============================================================================

static func build() -> Node3D:
	return build_hovde_hall(CANONICAL_POSITION)


static func build_hovde(world_pos: Vector3 = CANONICAL_POSITION) -> Node3D:
	return build_hovde_hall(world_pos)


static func build_hovde_hall(world_pos: Vector3 = CANONICAL_POSITION) -> Node3D:
	var root := Node3D.new()
	root.name = "HovdeHall"
	root.position = world_pos if world_pos.is_finite() else CANONICAL_POSITION
	root.set_meta(&"asset_id", ASSET_ID)
	root.set_meta(&"landmark_id", &"hovde_hall")
	root.set_meta(&"canonical_position", CANONICAL_POSITION)

	var mesh: ArrayMesh = _get_or_build_mesh()
	var mesh_inst: MeshInstance3D = _Arch.create_mesh_instance(
		"HovdeHallMesh",
		mesh,
		Vector3.ZERO,
		root
	)
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	_attach_colliders(root)
	_attach_sockets(root)
	_attach_lights(root)
	return root


static func clear_mesh_cache() -> void:
	_cached_mesh = null


# ==============================================================================
# Multi-Surface Procedural Mesh Assembly (10 Surfaces = 10 Draw Calls)
# ==============================================================================

static func _get_or_build_mesh() -> ArrayMesh:
	if _cached_mesh != null and _cached_mesh.get_surface_count() > 0:
		return _cached_mesh

	var st_brick: SurfaceTool = _Arch.begin_surface()
	var st_limestone: SurfaceTool = _Arch.begin_surface()
	var st_trim: SurfaceTool = _Arch.begin_surface()
	var st_portico: SurfaceTool = _Arch.begin_surface()
	var st_dark_metal: SurfaceTool = _Arch.begin_surface()
	var st_bronze: SurfaceTool = _Arch.begin_surface()
	var st_window_warm: SurfaceTool = _Arch.begin_surface()
	var st_window_cool: SurfaceTool = _Arch.begin_surface()
	var st_cyber: SurfaceTool = _Arch.begin_surface()
	var st_beacon: SurfaceTool = _Arch.begin_surface()

	_build_plinths_and_watertables(st_limestone, st_trim)
	_build_brick_massing_and_pilasters(st_brick, st_trim)
	_build_belt_courses_and_quoins(st_trim)
	_build_cornices_roofs_and_chimneys(st_brick, st_trim, st_dark_metal)
	_build_south_ionic_portico(st_limestone, st_trim, st_portico, st_dark_metal, st_bronze, st_window_warm)
	_build_east_west_side_articulation(st_portico)
	_build_all_windows(st_trim, st_dark_metal, st_window_warm, st_window_cool)
	_build_roof_cupola(st_limestone, st_trim, st_dark_metal, st_bronze, st_beacon)
	_build_turret_pedestals_and_conduits(st_limestone, st_dark_metal, st_cyber)

	var mesh := ArrayMesh.new()
	mesh = _Arch.commit_surface(
		st_brick,
		_Materials.get_purdue_brick(&"default"),
		mesh,
		false
	)
	mesh = _Arch.commit_surface(
		st_limestone,
		_Materials.get_indiana_limestone(&"default"),
		mesh,
		false
	)
	mesh = _Arch.commit_surface(
		st_trim,
		_Materials.get_indiana_limestone(&"trim"),
		mesh,
		false
	)
	mesh = _Arch.commit_surface(
		st_portico,
		_Materials.get_indiana_limestone(&"portico"),
		mesh,
		true,
		38.0
	)
	mesh = _Arch.commit_surface(
		st_dark_metal,
		_Materials.get_dark_metal(),
		mesh,
		false
	)
	mesh = _Arch.commit_surface(
		st_bronze,
		_Materials.get_bronze_gold_metal(),
		mesh,
		true,
		42.0
	)
	mesh = _Arch.commit_surface(
		st_window_warm,
		_Materials.get_window_lit(true),
		mesh,
		false
	)
	mesh = _Arch.commit_surface(
		st_window_cool,
		_Materials.get_window_lit(false),
		mesh,
		false
	)
	mesh = _Arch.commit_surface(
		st_cyber,
		_Materials.get_cyber_corruption(0.55, 5.5),
		mesh,
		false
	)
	mesh = _Arch.commit_surface(
		st_beacon,
		_Materials.get_emissive_accent(Color(1.0, 0.78, 0.28), 3.6),
		mesh,
		true,
		40.0
	)

	_cached_mesh = mesh
	return _cached_mesh


# ==============================================================================
# Architectural Sub-Assemblies
# ==============================================================================

static func _add_aabb_box(
	st: SurfaceTool,
	x0: float,
	x1: float,
	y0: float,
	y1: float,
	z0: float,
	z1: float,
	c_bot: Color,
	c_top: Color,
	uv_scale: float = 1.0
) -> void:
	var sx: float = x1 - x0
	var sy: float = y1 - y0
	var sz: float = z1 - z0
	if sx <= 0.001 or sy <= 0.001 or sz <= 0.001:
		return
	_Arch.add_box(
		st,
		Vector3(0.5 * (x0 + x1), 0.5 * (y0 + y1), 0.5 * (z0 + z1)),
		Vector3(sx, sy, sz),
		c_bot,
		c_top,
		uv_scale,
		Basis.IDENTITY
	)


static func _build_plinths_and_watertables(st_limestone: SurfaceTool, st_trim: SurfaceTool) -> void:
	var c_lime_bot: Color = _Arch.encode_vcolor(0.56, 0.42, 0.0, _SUB_LIMESTONE)
	var c_lime_top: Color = _Arch.encode_vcolor(0.92, 0.14, 0.0, _SUB_LIMESTONE)
	var c_trim_bot: Color = _Arch.encode_vcolor(0.74, 0.24, 0.0, _SUB_TRIM)
	var c_trim_top: Color = _Arch.encode_vcolor(0.96, 0.10, 0.0, _SUB_TRIM)

	# 1. Central Pavilion rusticated Indiana limestone plinth (Y = -0.25..+2.36)
	_add_aabb_box(st_limestone, -14.24, 14.24, -0.25, 2.36, -14.24, 14.24, c_lime_bot, c_lime_top)

	# 2. West & East Wing plinths (distinct Y = -0.23..+2.35, tucked 6cm inside pavilion plinth)
	_add_aabb_box(st_limestone, -32.24, -14.18, -0.23, 2.35, -13.04, 13.04, c_lime_bot, c_lime_top)
	_add_aabb_box(st_limestone, 14.18, 32.24, -0.23, 2.35, -13.04, 13.04, c_lime_bot, c_lime_top)

	# 3. East & West Side Wing Projection plinths (distinct Y = -0.21..+2.34, tucked 6cm inside wing plinth)
	_add_aabb_box(st_limestone, -32.84, -32.18, -0.21, 2.34, -7.24, 7.24, c_lime_bot, c_lime_top)
	_add_aabb_box(st_limestone, 32.18, 32.84, -0.21, 2.34, -7.24, 7.24, c_lime_bot, c_lime_top)

	# 4. Proud Plinth Watertable Caps (disjoint per section, split cleanly around South portico landing)
	# Pavilion North/Middle cap
	_add_aabb_box(st_trim, -14.36, 14.36, 2.36, 2.64, -14.36, 13.94, c_trim_bot, c_trim_top)
	# Pavilion South-West & South-East cap segments (clear of portico landing X = [-10.84, +10.84])
	_add_aabb_box(st_trim, -14.36, -10.88, 2.36, 2.64, 13.96, 14.36, c_trim_bot, c_trim_top)
	_add_aabb_box(st_trim, 10.88, 14.36, 2.36, 2.64, 13.96, 14.36, c_trim_bot, c_trim_top)
	# West & East Wing watertable caps (distinct Y = 2.35..2.63, tucked inside pavilion cap X)
	_add_aabb_box(st_trim, -32.36, -14.26, 2.35, 2.63, -13.16, 13.16, c_trim_bot, c_trim_top)
	_add_aabb_box(st_trim, 14.26, 32.36, 2.35, 2.63, -13.16, 13.16, c_trim_bot, c_trim_top)
	# Side Wing Projection watertable caps (distinct Y = 2.34..2.62, tucked inside wing cap X)
	_add_aabb_box(st_trim, -32.96, -32.28, 2.34, 2.62, -7.36, 7.36, c_trim_bot, c_trim_top)
	_add_aabb_box(st_trim, 32.28, 32.96, 2.34, 2.62, -7.36, 7.36, c_trim_bot, c_trim_top)


static func _build_brick_massing_and_pilasters(st_brick: SurfaceTool, st_trim: SurfaceTool) -> void:
	var c_brick_bot: Color = _Arch.encode_vcolor(0.62, 0.30, 0.0, _SUB_BRICK)
	var c_brick_top: Color = _Arch.encode_vcolor(0.98, 0.10, 0.0, _SUB_BRICK)
	var c_trim_bot: Color = _Arch.encode_vcolor(0.72, 0.24, 0.0, _SUB_TRIM)
	var c_trim_top: Color = _Arch.encode_vcolor(0.95, 0.10, 0.0, _SUB_TRIM)

	# 1. Central Pavilion Purdue Brick (28.0m x 28.0m, Y = 2.32..16.84 tucked into plinth & cornice)
	_add_aabb_box(st_brick, -14.00, 14.00, 2.32, 16.84, -14.00, 14.00, c_brick_bot, c_brick_top)

	# 2. West & East Wings Purdue Brick (distinct Y = 2.30..16.24, tucked 6cm into central pavilion)
	_add_aabb_box(st_brick, -32.00, -13.94, 2.30, 16.24, -12.80, 12.80, c_brick_bot, c_brick_top)
	_add_aabb_box(st_brick, 13.94, 32.00, 2.30, 16.24, -12.80, 12.80, c_brick_bot, c_brick_top)

	# 3. Hero East & West Side Wing Projections (distinct Y = 2.28..16.22, proud +0.60m on +/-X)
	_add_aabb_box(st_brick, -32.60, -31.94, 2.28, 16.22, -7.00, 7.00, c_brick_bot, c_brick_top)
	_add_aabb_box(st_brick, 31.94, 32.60, 2.28, 16.22, -7.00, 7.00, c_brick_bot, c_brick_top)

	# 4. Re-Entrant Corner Limestone Pilasters sealing Pavilion-to-Wing transitions
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var cx: float = sx * 14.02
			var cz: float = sz * 12.80
			_add_aabb_box(
				st_trim,
				cx - 0.18,
				cx + 0.18,
				2.64,
				16.20,
				cz - 0.18,
				cz + 0.18,
				c_trim_bot,
				c_trim_top
			)


static func _build_belt_courses_and_quoins(st_trim: SurfaceTool) -> void:
	var c_belt_bot: Color = _Arch.encode_vcolor(0.70, 0.28, 0.0, _SUB_TRIM)
	var c_belt_top: Color = _Arch.encode_vcolor(0.98, 0.08, 0.0, _SUB_TRIM)
	var c_quoin_bot: Color = _Arch.encode_vcolor(0.76, 0.22, 0.0, _SUB_TRIM)
	var c_quoin_top: Color = _Arch.encode_vcolor(0.96, 0.10, 0.0, _SUB_TRIM)

	# 1. Horizontal Belt Stringcourses (2F & 3F) — proud +0.16m, strictly clear of windows & pilasters
	var pav_bands: Array[Vector2] = [Vector2(6.66, 7.04), Vector2(11.16, 11.44)]
	for band_idx: int in range(pav_bands.size()):
		var y0: float = pav_bands[band_idx].x
		var y1: float = pav_bands[band_idx].y
		# Pavilion North face
		_add_aabb_box(st_trim, -14.16, 14.16, y0, y1, -14.16, -13.94, c_belt_bot, c_belt_top)
		# Pavilion South face (2F band split around Executive Balcony doorway X in [-2.34, +2.34])
		if band_idx == 0:
			_add_aabb_box(st_trim, -14.16, -2.36, y0, y1, 13.94, 14.16, c_belt_bot, c_belt_top)
			_add_aabb_box(st_trim, 2.36, 14.16, y0, y1, 13.94, 14.16, c_belt_bot, c_belt_top)
		else:
			_add_aabb_box(st_trim, -14.16, 14.16, y0, y1, 13.94, 14.16, c_belt_bot, c_belt_top)
		# Pavilion East & West upper exposed sides (tucked cleanly between N/S bars)
		_add_aabb_box(st_trim, -14.16, -13.94, y0, y1, -13.92, -13.00, c_belt_bot, c_belt_top)
		_add_aabb_box(st_trim, -14.16, -13.94, y0, y1, 13.00, 13.92, c_belt_bot, c_belt_top)
		_add_aabb_box(st_trim, 13.94, 14.16, y0, y1, -13.92, -13.00, c_belt_bot, c_belt_top)
		_add_aabb_box(st_trim, 13.94, 14.16, y0, y1, 13.00, 13.92, c_belt_bot, c_belt_top)

		# Wings (distinct Y = y0 - 0.02 .. y1 - 0.02)
		var wy0: float = y0 - 0.02
		var wy1: float = y1 - 0.02
		for sx: float in [-1.0, 1.0]:
			var wx_in: float = sx * 14.22
			var wx_out: float = sx * 32.16
			var x_lo: float = minf(wx_in, wx_out)
			var x_hi: float = maxf(wx_in, wx_out)
			# Wing North & South belt bars
			_add_aabb_box(st_trim, x_lo, x_hi, wy0, wy1, -12.96, -12.74, c_belt_bot, c_belt_top)
			_add_aabb_box(st_trim, x_lo, x_hi, wy0, wy1, 12.74, 12.96, c_belt_bot, c_belt_top)
			# Wing outer E/W face bars (split around Side Projection Z in [-7.00, +7.00])
			var x_e0: float = 31.94 if sx > 0.0 else -32.16
			var x_e1: float = 32.16 if sx > 0.0 else -31.94
			_add_aabb_box(st_trim, x_e0, x_e1, wy0, wy1, -12.72, -7.04, c_belt_bot, c_belt_top)
			_add_aabb_box(st_trim, x_e0, x_e1, wy0, wy1, 7.04, 12.72, c_belt_bot, c_belt_top)

			# Side Projection belt bars (distinct Y = y0 - 0.04 .. y1 - 0.04)
			var sy0: float = y0 - 0.04
			var sy1: float = y1 - 0.04
			var sp_x0: float = 32.54 if sx > 0.0 else -32.76
			var sp_x1: float = 32.76 if sx > 0.0 else -32.54
			_add_aabb_box(st_trim, sp_x0, sp_x1, sy0, sy1, -7.16, 7.16, c_belt_bot, c_belt_top)
			var sr_x0: float = 32.02 if sx > 0.0 else -32.52
			var sr_x1: float = 32.52 if sx > 0.0 else -32.02
			_add_aabb_box(st_trim, sr_x0, sr_x1, sy0, sy1, -7.16, -6.94, c_belt_bot, c_belt_top)
			_add_aabb_box(st_trim, sr_x0, sr_x1, sy0, sy1, 6.94, 7.16, c_belt_bot, c_belt_top)

	# 2. Alternating Corner Ashlar Quoins (Pavilion corners, Wing outer corners, Side Projection corners)
	var quoin_corners: Array[Dictionary] = [
		{"x": -14.00, "z": -14.00, "sx": -1.0, "sz": -1.0, "y_max": 16.32},
		{"x": 14.00, "z": -14.00, "sx": 1.0, "sz": -1.0, "y_max": 16.32},
		{"x": -14.00, "z": 14.00, "sx": -1.0, "sz": 1.0, "y_max": 16.32},
		{"x": 14.00, "z": 14.00, "sx": 1.0, "sz": 1.0, "y_max": 16.32},
		{"x": -32.00, "z": -12.80, "sx": -1.0, "sz": -1.0, "y_max": 15.72},
		{"x": 32.00, "z": -12.80, "sx": 1.0, "sz": -1.0, "y_max": 15.72},
		{"x": -32.00, "z": 12.80, "sx": -1.0, "sz": 1.0, "y_max": 15.72},
		{"x": 32.00, "z": 12.80, "sx": 1.0, "sz": 1.0, "y_max": 15.72},
		{"x": -32.60, "z": -7.00, "sx": -1.0, "sz": -1.0, "y_max": 15.72},
		{"x": 32.60, "z": -7.00, "sx": 1.0, "sz": -1.0, "y_max": 15.72},
		{"x": -32.60, "z": 7.00, "sx": -1.0, "sz": 1.0, "y_max": 15.72},
		{"x": 32.60, "z": 7.00, "sx": 1.0, "sz": 1.0, "y_max": 15.72},
	]

	for qinfo: Dictionary in quoin_corners:
		var cx: float = float(qinfo["x"])
		var cz: float = float(qinfo["z"])
		var sx: float = float(qinfo["sx"])
		var sz: float = float(qinfo["sz"])
		var y_max: float = float(qinfo["y_max"])
		var course: int = 0
		var y_cur: float = 2.74
		while y_cur + 0.44 <= y_max:
			var y_top: float = y_cur + 0.44
			# Skip courses intersecting 2F or 3F belt stringcourses
			var hits_2f: bool = y_top >= 6.56 and y_cur <= 7.10
			var hits_3f: bool = y_top >= 11.06 and y_cur <= 11.50
			if not hits_2f and not hits_3f:
				var len_x: float = 0.80 if (course % 2 == 0) else 0.50
				var len_z: float = 0.50 if (course % 2 == 0) else 0.80
				var x_out: float = cx + sx * 0.10
				var x_in: float = cx - sx * (len_x - 0.10)
				var z_out: float = cz + sz * 0.10
				var z_in: float = cz - sz * (len_z - 0.10)
				_add_aabb_box(
					st_trim,
					minf(x_in, x_out),
					maxf(x_in, x_out),
					y_cur,
					y_top,
					minf(z_in, z_out),
					maxf(z_in, z_out),
					c_quoin_bot,
					c_quoin_top
				)
			y_cur += 0.50
			course += 1


static func _build_cornices_roofs_and_chimneys(
	st_brick: SurfaceTool,
	st_trim: SurfaceTool,
	st_dark_metal: SurfaceTool
) -> void:
	var c_cornice: Color = _Arch.encode_vcolor(0.76, 0.30, 0.0, _SUB_TRIM)
	var c_roof_bot: Color = _Arch.encode_vcolor(0.58, 0.32, 0.0, _SUB_METAL)
	var c_roof_top: Color = _Arch.encode_vcolor(0.92, 0.12, 0.0, _SUB_METAL)
	var c_brick_bot: Color = _Arch.encode_vcolor(0.68, 0.28, 0.0, _SUB_BRICK)
	var c_brick_top: Color = _Arch.encode_vcolor(0.96, 0.14, 0.0, _SUB_BRICK)
	var c_cap_bot: Color = _Arch.encode_vcolor(0.76, 0.22, 0.0, _SUB_TRIM)
	var c_cap_top: Color = _Arch.encode_vcolor(0.98, 0.08, 0.0, _SUB_TRIM)

	# 1. Central Pavilion Corbeled Cornice (Y = 16.80..17.70)
	_Arch.add_corbeled_cornice(
		st_trim,
		Vector3(0.0, 16.80, 0.0),
		Vector2(28.0, 28.0),
		3,
		0.30,
		0.24,
		c_cornice
	)

	# 2. West & East Wing Corbeled Cornices (Y = 16.20..17.04)
	_Arch.add_corbeled_cornice(
		st_trim,
		Vector3(-23.02, 16.20, 0.0),
		Vector2(17.96, 25.60),
		3,
		0.28,
		0.22,
		c_cornice
	)
	_Arch.add_corbeled_cornice(
		st_trim,
		Vector3(23.02, 16.20, 0.0),
		Vector2(17.96, 25.60),
		3,
		0.28,
		0.22,
		c_cornice
	)

	# 3. Hipped Slate/Zinc Roofs (tucked 4cm inside cornice crowns -> zero coplanar overlap)
	# Central Pavilion Roof: Y = 17.66..20.30 (canonical 20.3m ridge)
	_Arch.add_tapered_prism(
		st_dark_metal,
		Vector3(0.0, 17.66, 0.0),
		Vector2(28.60, 28.60),
		Vector2(14.00, 12.00),
		2.64,
		c_roof_bot,
		c_roof_top,
		0.5
	)
	# West & East Wing Hipped Roofs: Y = 17.00..19.30
	_Arch.add_tapered_prism(
		st_dark_metal,
		Vector3(-23.02, 17.00, 0.0),
		Vector2(18.50, 26.00),
		Vector2(10.00, 14.00),
		2.30,
		c_roof_bot,
		c_roof_top,
		0.5
	)
	_Arch.add_tapered_prism(
		st_dark_metal,
		Vector3(23.02, 17.00, 0.0),
		Vector2(18.50, 26.00),
		Vector2(10.00, 14.00),
		2.30,
		c_roof_bot,
		c_roof_top,
		0.5
	)

	# 4. Four Georgian Brick Chimneys w/ Limestone Caps & Metal Flue Crowns
	var chimney_xs: Array[float] = [-27.5, -19.5, 19.5, 27.5]
	for idx: int in range(chimney_xs.size()):
		var cx: float = chimney_xs[idx]
		var cz: float = -5.0 if (idx % 2 == 0) else 5.0
		_add_aabb_box(st_brick, cx - 0.90, cx + 0.90, 18.60, 21.20, cz - 0.65, cz + 0.65, c_brick_bot, c_brick_top)
		_add_aabb_box(st_trim, cx - 1.02, cx + 1.02, 21.20, 21.48, cz - 0.77, cz + 0.77, c_cap_bot, c_cap_top)
		_add_aabb_box(st_dark_metal, cx - 0.70, cx + 0.70, 21.48, 21.64, cz - 0.45, cz + 0.45, c_roof_bot, c_roof_top)


static func _build_south_ionic_portico(
	st_limestone: SurfaceTool,
	st_trim: SurfaceTool,
	st_portico: SurfaceTool,
	st_dark_metal: SurfaceTool,
	st_bronze: SurfaceTool,
	st_window_warm: SurfaceTool
) -> void:
	var c_lime_bot: Color = _Arch.encode_vcolor(0.58, 0.36, 0.0, _SUB_LIMESTONE)
	var c_lime_top: Color = _Arch.encode_vcolor(0.94, 0.12, 0.0, _SUB_LIMESTONE)
	var c_port_bot: Color = _Arch.encode_vcolor(0.76, 0.22, 0.0, _SUB_PORTICO)
	var c_port_top: Color = _Arch.encode_vcolor(1.00, 0.08, 0.0, _SUB_PORTICO)
	var c_trim_bot: Color = _Arch.encode_vcolor(0.74, 0.22, 0.0, _SUB_TRIM)
	var c_trim_top: Color = _Arch.encode_vcolor(0.96, 0.10, 0.0, _SUB_TRIM)
	var c_metal_bot: Color = _Arch.encode_vcolor(0.54, 0.24, 0.0, _SUB_METAL)
	var c_metal_top: Color = _Arch.encode_vcolor(0.86, 0.12, 0.0, _SUB_METAL)
	var c_bronze_bot: Color = _Arch.encode_vcolor(0.74, 0.18, 0.0, _SUB_BRONZE)
	var c_bronze_top: Color = _Arch.encode_vcolor(1.00, 0.06, 0.0, _SUB_BRONZE)
	var c_win: Color = _Arch.encode_vcolor(0.95, 0.05, 0.0, _SUB_WINDOW)

	# 1. South Portico Deck Base & Landing Cap (Y_top = +2.40m exact deck grade)
	_add_aabb_box(st_limestone, -10.80, 10.80, -0.23, 2.35, 14.20, 19.60, c_lime_bot, c_lime_top)
	_add_aabb_box(st_limestone, -10.84, 10.84, 2.35, 2.40, 13.96, 19.64, c_lime_bot, c_lime_top)

	# 2. Nine Ceremonial South Steps (10 equal 0.24m rises: grade 0.0 -> deck 2.40m, Z = 19.60..23.20)
	for k: int in range(9):
		var step_top: float = 2.40 - float(k + 1) * 0.24
		var z0: float = 19.60 + float(k) * 0.40
		var z1: float = z0 + 0.40
		_add_aabb_box(st_limestone, -8.20, 8.20, -0.25, step_top, z0, z1, c_lime_bot, c_lime_top)

	# Flanking Limestone Stair Cheek Walls w/ Proud Coping
	for sx: float in [-1.0, 1.0]:
		var x0: float = 8.20 if sx > 0.0 else -9.14
		var x1: float = 9.14 if sx > 0.0 else -8.20
		_add_aabb_box(st_limestone, x0, x1, -0.24, 3.10, 19.64, 23.28, c_lime_bot, c_lime_top)
		_add_aabb_box(st_trim, x0 - 0.06, x1 + 0.06, 3.10, 3.26, 19.60, 23.34, c_trim_bot, c_trim_top)

	# 3. Four Monumental Fluted Ionic Limestone Columns (Y = 2.40..13.80, volutes naturally face +Z)
	var col_xs: Array[float] = [-7.80, -2.85, 2.85, 7.80]
	for cx: float in col_xs:
		_Arch.add_fluted_column(
			st_portico,
			Vector3(cx, 2.40, 18.30),
			0.65,
			11.40,
			16,
			&"ionic",
			c_port_bot,
			c_port_top
		)

	# Two Engaged South Wall Pilasters behind outer Ionic columns (tucked to Z=13.88, clear of belt stringcourse Z=13.94)
	for sx: float in [-1.0, 1.0]:
		var px: float = sx * 7.80
		_add_aabb_box(st_portico, px - 0.55, px + 0.55, 2.40, 13.80, 13.88, 14.32, c_port_bot, c_port_top)

	# 4. Portico Entablature (Architrave + Frieze + Bed Moulding, tucked 15cm into Z = +14.00)
	_add_aabb_box(st_portico, -9.40, 9.40, 13.80, 14.42, 13.85, 19.20, c_port_bot, c_port_top)
	_add_aabb_box(st_portico, -9.30, 9.30, 14.42, 15.16, 13.87, 19.16, c_port_bot, c_port_top)
	_add_aabb_box(st_portico, -9.60, 9.60, 15.16, 15.60, 13.83, 19.38, c_port_bot, c_port_top)
	# Bronze Purdue Administration Frieze Nameplate
	_add_aabb_box(st_bronze, -6.20, 6.20, 14.62, 14.96, 19.16, 19.24, c_bronze_bot, c_bronze_top)

	# 5. Grand South Gabled Pediment (facing +Z, tucked 15cm inside Pavilion wall)
	_Arch.add_gabled_pediment(
		st_portico,
		Vector3(0.0, 15.60, 16.65),
		19.40,
		3.50,
		5.60,
		Vector3.BACK,
		_Arch.encode_vcolor(0.90, 0.14, 0.0, _SUB_PORTICO)
	)
	# Bronze Purdue Seal Medallion centered in recessed South tympanum (tympanum front = +19.00)
	var med_basis := Basis(Vector3.RIGHT, PI * 0.5)
	_Arch.add_cylinder(
		st_bronze,
		Vector3(0.0, 17.15, 19.04),
		0.78,
		0.74,
		0.14,
		20,
		true,
		true,
		c_bronze_bot,
		c_bronze_top,
		med_basis
	)

	# 6. Grand 1F South Entry Portal (beneath 2F Executive Balcony soffit Y = 4.90)
	# Limestone portal jambs & header
	_add_aabb_box(st_trim, -2.18, -1.68, 2.40, 4.88, 13.94, 14.28, c_trim_bot, c_trim_top)
	_add_aabb_box(st_trim, 1.68, 2.18, 2.40, 4.88, 13.94, 14.28, c_trim_bot, c_trim_top)
	# Recessed double bronze doors + central mullion + warm entry transom
	_add_aabb_box(st_bronze, -1.58, -0.06, 2.40, 4.54, 14.02, 14.16, c_bronze_bot, c_bronze_top)
	_add_aabb_box(st_bronze, 0.06, 1.58, 2.40, 4.54, 14.02, 14.16, c_bronze_bot, c_bronze_top)
	_add_aabb_box(st_dark_metal, -0.05, 0.05, 2.40, 4.54, 14.04, 14.20, c_metal_bot, c_metal_top)
	_add_aabb_box(st_dark_metal, -1.66, 1.66, 4.54, 4.62, 14.02, 14.22, c_metal_bot, c_metal_top)
	_add_aabb_box(st_window_warm, -1.62, 1.62, 4.62, 4.88, 14.02, 14.09, c_win, c_win)

	# 7. Walkable 2F Executive Balcony (Y_top = 5.20m, supporting Socket_Log_BS08 at (0, 5.50, 15.20))
	_add_aabb_box(st_limestone, -5.40, 5.40, 4.90, 5.20, 13.96, 16.30, c_lime_bot, c_lime_top)
	# Decorative limestone corbel brackets beneath balcony
	for bx: float in [-4.50, -1.80, 1.80, 4.50]:
		_add_aabb_box(st_trim, bx - 0.22, bx + 0.22, 4.46, 4.90, 14.00, 15.80, c_trim_bot, c_trim_top)
	# Balcony Metal Balustrade (non-overlapping corner newels, top/bottom rails & balusters)
	for sx: float in [-1.0, 1.0]:
		var nx0: float = 5.24 if sx > 0.0 else -5.36
		var nx1: float = 5.36 if sx > 0.0 else -5.24
		# Front corner newels
		_add_aabb_box(st_dark_metal, nx0, nx1, 5.20, 6.30, 16.14, 16.26, c_metal_bot, c_metal_top)
		# Wall return posts
		_add_aabb_box(st_dark_metal, nx0, nx1, 5.20, 6.30, 14.04, 14.16, c_metal_bot, c_metal_top)
		# Side top & bottom rails strictly between wall post & front newel
		_add_aabb_box(st_dark_metal, nx0 + 0.02, nx1 - 0.02, 6.16, 6.25, 14.16, 16.14, c_metal_bot, c_metal_top)
		_add_aabb_box(st_dark_metal, nx0 + 0.02, nx1 - 0.02, 5.24, 5.32, 14.16, 16.14, c_metal_bot, c_metal_top)
		# Side balusters
		for bz: float in [14.60, 15.15, 15.70]:
			_add_aabb_box(st_dark_metal, nx0 + 0.03, nx1 - 0.03, 5.32, 6.16, bz - 0.03, bz + 0.03, c_metal_bot, c_metal_top)
	# Front top & bottom rails strictly between corner newels
	_add_aabb_box(st_dark_metal, -5.24, 5.24, 6.16, 6.25, 16.16, 16.24, c_metal_bot, c_metal_top)
	_add_aabb_box(st_dark_metal, -5.24, 5.24, 5.24, 5.32, 16.16, 16.24, c_metal_bot, c_metal_top)
	# Front balusters
	for bi: int in range(17):
		var bx: float = -4.80 + float(bi) * 0.60
		_add_aabb_box(st_dark_metal, bx - 0.03, bx + 0.03, 5.32, 6.16, 16.17, 16.23, c_metal_bot, c_metal_top)

	# 2F Executive Suite French Balcony Doorway (Y = 5.20..8.60)
	_add_aabb_box(st_trim, -2.18, -1.72, 5.20, 8.58, 13.94, 14.26, c_trim_bot, c_trim_top)
	_add_aabb_box(st_trim, 1.72, 2.18, 5.20, 8.58, 13.94, 14.26, c_trim_bot, c_trim_top)
	_add_aabb_box(st_trim, -2.32, 2.32, 8.58, 8.94, 13.92, 14.32, c_trim_bot, c_trim_top)
	_add_aabb_box(st_window_warm, -1.68, 1.68, 5.24, 8.54, 14.02, 14.07, c_win, c_win)
	_Arch.add_window_mullion_grid(
		st_dark_metal,
		Vector3(0.0, 6.89, 14.10),
		3.40,
		3.34,
		4,
		3,
		0.22,
		0.08,
		Vector3.BACK,
		_Arch.encode_vcolor(0.64, 0.18, 0.0, _SUB_METAL)
	)


static func _build_east_west_side_articulation(st_portico: SurfaceTool) -> void:
	# Hero East (+X) & West (-X) side-wing pavilions (close-up hero facade for VP03!)
	var c_port_bot: Color = _Arch.encode_vcolor(0.76, 0.22, 0.0, _SUB_PORTICO)
	var c_port_top: Color = _Arch.encode_vcolor(1.00, 0.08, 0.0, _SUB_PORTICO)
	var c_ped: Color = _Arch.encode_vcolor(0.90, 0.14, 0.0, _SUB_PORTICO)

	var pilaster_zs: Array[float] = [-6.20, -2.20, 2.20, 6.20]
	for sx: float in [-1.0, 1.0]:
		# 4 Fluted/Articulated Limestone Pilasters per side standing on Side Projection cap (Y = 2.62..16.26)
		# Inner tuck X=+/-32.48 stays clear of Side Projection belt stringcourse X=+/-32.54; base top Y=3.20 clear of quoin Y=3.24.
		var x_inner: float = sx * 32.48
		var x_outer: float = sx * 32.88
		var x0: float = minf(x_inner, x_outer)
		var x1: float = maxf(x_inner, x_outer)
		for pz: float in pilaster_zs:
			# Base pedestal block
			_add_aabb_box(st_portico, x0 - 0.04, x1 + 0.04, 2.62, 3.20, pz - 0.48, pz + 0.48, c_port_bot, c_port_top)
			# Pilaster shaft
			_add_aabb_box(st_portico, x0, x1, 3.20, 15.56, pz - 0.38, pz + 0.38, c_port_bot, c_port_top)
			# Pilaster Ionic-style capital necking & abacus
			_add_aabb_box(st_portico, x0 - 0.04, x1 + 0.04, 15.56, 15.96, pz - 0.46, pz + 0.46, c_port_bot, c_port_top)
			_add_aabb_box(st_portico, x0 - 0.06, x1 + 0.06, 15.96, 16.26, pz - 0.54, pz + 0.54, c_port_bot, c_port_top)

		# Classical Side Gabled Pediment (base_y = 16.26 distinct from wing cornice 16.20 & brick 16.22/16.24)
		var facing: Vector3 = Vector3.RIGHT if sx > 0.0 else Vector3.LEFT
		_Arch.add_gabled_pediment(
			st_portico,
			Vector3(sx * 32.10, 16.26, 0.0),
			14.20,
			2.35,
			1.60,
			facing,
			c_ped
		)


static func _emit_georgian_window(
	st_trim: SurfaceTool,
	st_dark_metal: SurfaceTool,
	st_window_warm: SurfaceTool,
	st_window_cool: SurfaceTool,
	wall_pt: Vector3,
	normal_dir: Vector3,
	width: float,
	height: float,
	cols: int,
	rows: int,
	is_cool: bool
) -> void:
	# Zero-Z-fighting 10-plane offset formula along outward unit normal N:
	# Wall = 0.000, Mullion grid center = +0.100 (fd=0.24, bw=0.09 -> frame [-0.020, +0.220],
	# mullions [-0.008, +0.160], transoms [+0.002, +0.150], sill +0.297),
	# Lit glass pane center = +0.045 (thickness 0.050 -> [+0.020, +0.070]).
	var n: Vector3 = normal_dir.normalized()
	var right: Vector3 = Vector3.UP.cross(n).normalized()
	if right.length_squared() < 0.5:
		right = Vector3.RIGHT
	var basis := Basis(right, Vector3.UP, n)
	if basis.determinant() < 0.0:
		basis = Basis(-right, Vector3.UP, n)

	var bw: float = 0.09
	var glass_w: float = maxf(width - 2.0 * bw - 0.02, 0.20)
	var glass_h: float = maxf(height - 2.0 * bw - 0.02, 0.20)
	var st_glass: SurfaceTool = st_window_cool if is_cool else st_window_warm
	var c_glass: Color = _Arch.encode_vcolor(0.95, 0.04, 0.0, _SUB_WINDOW)
	_Arch.add_box(
		st_glass,
		wall_pt + n * 0.045,
		Vector3(glass_w, glass_h, 0.050),
		c_glass,
		c_glass,
		1.0,
		basis
	)

	_Arch.add_window_mullion_grid(
		st_dark_metal,
		wall_pt + n * 0.100,
		width,
		height,
		cols,
		rows,
		0.24,
		bw,
		n,
		_Arch.encode_vcolor(0.65, 0.20, 0.0, _SUB_METAL)
	)

	# Flat-arch Indiana limestone keystoned lintel header above window (zero overlap with frame top)
	var lintel_h: float = 0.28
	var lintel_w: float = width + 0.24
	var lintel_c: Vector3 = wall_pt + Vector3(0.0, 0.5 * height + 0.5 * lintel_h + 0.01, 0.0) + n * 0.07
	var c_lt_bot: Color = _Arch.encode_vcolor(0.76, 0.22, 0.0, _SUB_TRIM)
	var c_lt_top: Color = _Arch.encode_vcolor(0.96, 0.08, 0.0, _SUB_TRIM)
	_Arch.add_box(st_trim, lintel_c, Vector3(lintel_w, lintel_h, 0.18), c_lt_bot, c_lt_top, 1.0, basis)
	# Central proud keystone
	var key_c: Vector3 = wall_pt + Vector3(0.0, 0.5 * height + 0.5 * lintel_h + 0.03, 0.0) + n * 0.14
	_Arch.add_box(st_trim, key_c, Vector3(0.30, lintel_h + 0.10, 0.12), c_lt_bot, c_lt_top, 1.0, basis)


static func _build_all_windows(
	st_trim: SurfaceTool,
	st_dark_metal: SurfaceTool,
	st_window_warm: SurfaceTool,
	st_window_cool: SurfaceTool
) -> void:
	# Floor window band centers & heights:
	# 1F: Y=4.65 (h=2.85 -> 3.225..6.075), 2F: Y=9.05 (h=2.85 -> 7.625..10.475), 3F: Y=13.55 (h=2.35 -> 12.375..14.725)
	var floor_ys: Array[float] = [4.65, 9.05, 13.55]
	var floor_hs: Array[float] = [2.85, 2.85, 2.35]
	var win_w: float = 1.95
	var win_idx: int = 0

	# --- 1. SOUTH FACADE (+Z) ---
	# Wing bays on Z = +12.80 (4 bays per wing x 3 floors = 24 windows)
	var wing_xs: Array[float] = [-29.2, -25.1, -21.0, -16.9, 16.9, 21.0, 25.1, 29.2]
	for fi: int in range(3):
		for wx: float in wing_xs:
			var cool: bool = (fi >= 1) and ((win_idx % 7) == 2)
			_emit_georgian_window(
				st_trim, st_dark_metal, st_window_warm, st_window_cool,
				Vector3(wx, floor_ys[fi], 12.80),
				Vector3.BACK,
				win_w,
				floor_hs[fi],
				2,
				3 if fi < 2 else 2,
				cool
			)
			win_idx += 1

	# Pavilion South bays on Z = +14.00 (outside portico + clear bays inside portico)
	# Outer Pavilion bays at X = +/-11.35 (all 3 floors, clear of pediment eave +/-10.15 & quoins +/-13.18)
	for fi: int in range(3):
		for wx: float in [-11.35, 11.35]:
			var cool: bool = (fi == 2) and (wx > 0.0)
			_emit_georgian_window(
				st_trim, st_dark_metal, st_window_warm, st_window_cool,
				Vector3(wx, floor_ys[fi], 14.00),
				Vector3.BACK,
				win_w,
				floor_hs[fi],
				2,
				3 if fi < 2 else 2,
				cool
			)
			win_idx += 1
	# Portico 1F flanking windows strictly below balcony soffit (Y = 2.68..4.52)
	for wx: float in [-4.20, 4.20]:
		_emit_georgian_window(
			st_trim, st_dark_metal, st_window_warm, st_window_cool,
			Vector3(wx, 3.60, 14.00),
			Vector3.BACK,
			1.80,
			1.84,
			2,
			2,
			false
		)
		win_idx += 1
	# Portico 2F flanking windows (Y = 7.62..10.48, clear of balcony French doors & engaged pilasters)
	for wx: float in [-4.80, 4.80]:
		_emit_georgian_window(
			st_trim, st_dark_metal, st_window_warm, st_window_cool,
			Vector3(wx, 9.05, 14.00),
			Vector3.BACK,
			1.90,
			2.85,
			2,
			3,
			false
		)
		win_idx += 1
	# Portico 3F clerestory windows strictly below Entablature (Y = 11.75..13.35)
	for wx: float in [-4.80, 0.0, 4.80]:
		_emit_georgian_window(
			st_trim, st_dark_metal, st_window_warm, st_window_cool,
			Vector3(wx, 12.55, 14.00),
			Vector3.BACK,
			1.80,
			1.50,
			2,
			2,
			wx == 0.0
		)
		win_idx += 1

	# --- 2. NORTH FACADE (-Z) ---
	# Wings Z = -12.80 (8 bays x 3 floors = 24) + Pavilion Z = -14.00 (5 bays x 3 floors = 15) -> 39 windows
	var pav_north_xs: Array[float] = [-10.4, -5.2, 0.0, 5.2, 10.4]
	for fi: int in range(3):
		for wx: float in wing_xs:
			var cool: bool = (fi >= 1) and ((win_idx % 6) == 1)
			_emit_georgian_window(
				st_trim, st_dark_metal, st_window_warm, st_window_cool,
				Vector3(wx, floor_ys[fi], -12.80),
				Vector3.FORWARD,
				win_w,
				floor_hs[fi],
				2,
				3 if fi < 2 else 2,
				cool
			)
			win_idx += 1
		for wx: float in pav_north_xs:
			var cool: bool = (fi == 1) and (absf(wx) < 1.0)
			_emit_georgian_window(
				st_trim, st_dark_metal, st_window_warm, st_window_cool,
				Vector3(wx, floor_ys[fi], -14.00),
				Vector3.FORWARD,
				win_w,
				floor_hs[fi],
				2,
				3 if fi < 2 else 2,
				cool
			)
			win_idx += 1

	# --- 3. EAST (+X) & WEST (-X) FACADES (15 windows per side — HERO for VP03!) ---
	# Outer wing bays at Z = +/-9.80 sit on X = +/-32.00;
	# Central side projection bays at Z = -4.20, 0.0, +4.20 sit on X = +/-32.60 cleanly between pilasters (+/-6.2, +/-2.2)!
	var side_bays: Array[Dictionary] = [
		{"z": -9.80, "x_abs": 32.00},
		{"z": -4.20, "x_abs": 32.60},
		{"z": 0.00, "x_abs": 32.60},
		{"z": 4.20, "x_abs": 32.60},
		{"z": 9.80, "x_abs": 32.00},
	]
	for sx: float in [-1.0, 1.0]:
		var norm: Vector3 = Vector3.RIGHT if sx > 0.0 else Vector3.LEFT
		for fi: int in range(3):
			for bay: Dictionary in side_bays:
				var wz: float = float(bay["z"])
				var wx: float = sx * float(bay["x_abs"])
				var cool: bool = (fi == 2) and (absf(wz) > 8.0)
				_emit_georgian_window(
					st_trim, st_dark_metal, st_window_warm, st_window_cool,
					Vector3(wx, floor_ys[fi], wz),
					norm,
					1.85,
					floor_hs[fi],
					2,
					3 if fi < 2 else 2,
					cool
				)
				win_idx += 1


static func _build_roof_cupola(
	st_limestone: SurfaceTool,
	st_trim: SurfaceTool,
	st_dark_metal: SurfaceTool,
	st_bronze: SurfaceTool,
	st_beacon: SurfaceTool
) -> void:
	var c_lime_bot: Color = _Arch.encode_vcolor(0.70, 0.24, 0.0, _SUB_LIMESTONE)
	var c_lime_top: Color = _Arch.encode_vcolor(0.96, 0.08, 0.0, _SUB_LIMESTONE)
	var c_trim_bot: Color = _Arch.encode_vcolor(0.76, 0.22, 0.0, _SUB_TRIM)
	var c_trim_top: Color = _Arch.encode_vcolor(0.98, 0.08, 0.0, _SUB_TRIM)
	var c_metal: Color = _Arch.encode_vcolor(0.62, 0.20, 0.0, _SUB_METAL)
	var c_bronze_bot: Color = _Arch.encode_vcolor(0.74, 0.16, 0.0, _SUB_BRONZE)
	var c_bronze_top: Color = _Arch.encode_vcolor(1.00, 0.04, 0.0, _SUB_BRONZE)
	var c_beacon: Color = _Arch.encode_vcolor(1.00, 0.00, 0.0, _SUB_WINDOW)

	# 1. Square Limestone Pedestal (Y = 20.20..21.10, tucked 10cm into Pavilion roof top 20.30) + Cap (21.10..21.24)
	_add_aabb_box(st_limestone, -2.70, 2.70, 20.20, 21.10, -2.70, 2.70, c_lime_bot, c_lime_top)
	_add_aabb_box(st_trim, -2.82, 2.82, 21.10, 21.24, -2.82, 2.82, c_trim_bot, c_trim_top)

	# 2. Four Corner Lantern Piers (X/Z in [+/-1.30, +/-2.20], Y = 21.24..23.70)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var x0: float = 1.30 if sx > 0.0 else -2.20
			var x1: float = 2.20 if sx > 0.0 else -1.30
			var z0: float = 1.30 if sz > 0.0 else -2.20
			var z1: float = 2.20 if sz > 0.0 else -1.30
			_add_aabb_box(st_limestone, x0, x1, 21.24, 23.70, z0, z1, c_lime_bot, c_lime_top)

	# 3. Four Semicircular Voussoir Arched Lantern Openings (even segments = 12!)
	var c_arch: Color = _Arch.encode_vcolor(0.88, 0.16, 0.0, _SUB_LIMESTONE)
	var arch_specs: Array[Dictionary] = [
		{"pos": Vector3(0.0, 21.24, 1.82), "axis": Vector3.BACK},
		{"pos": Vector3(0.0, 21.24, -1.82), "axis": Vector3.FORWARD},
		{"pos": Vector3(1.82, 21.24, 0.0), "axis": Vector3.RIGHT},
		{"pos": Vector3(-1.82, 21.24, 0.0), "axis": Vector3.LEFT},
	]
	for spec: Dictionary in arch_specs:
		_Arch.add_voussoir_arch(
			st_limestone,
			spec["pos"] as Vector3,
			1.84,
			2.16,
			0.54,
			0.24,
			12,
			spec["axis"] as Vector3,
			false,
			c_arch
		)

	# Thin decorative lower louver sills inside the 4 arched openings
	_add_aabb_box(st_dark_metal, -0.88, 0.88, 21.26, 21.52, 1.72, 1.92, c_metal, c_metal)
	_add_aabb_box(st_dark_metal, -0.88, 0.88, 21.26, 21.52, -1.92, -1.72, c_metal, c_metal)
	_add_aabb_box(st_dark_metal, 1.72, 1.92, 21.26, 21.52, -0.88, 0.88, c_metal, c_metal)
	_add_aabb_box(st_dark_metal, -1.92, -1.72, 21.26, 21.52, -0.88, 0.88, c_metal, c_metal)

	# 4. Glowing Warm-Gold Cupola Beacon Core visible through all 4 arches (Y = 21.28..23.62)
	_Arch.add_cylinder(
		st_beacon,
		Vector3(0.0, 21.28, 0.0),
		1.06,
		1.06,
		2.34,
		20,
		true,
		true,
		c_beacon,
		c_beacon
	)

	# 5. Upper Lantern Frieze Ring (Y = 23.70..23.86, clear above arch keystones at 23.67) + Cornice (23.86..24.18)
	_add_aabb_box(st_limestone, -2.20, 2.20, 23.70, 23.86, -2.20, 2.20, c_lime_bot, c_lime_top)
	_Arch.add_corbeled_cornice(
		st_trim,
		Vector3(0.0, 23.86, 0.0),
		Vector2(4.40, 4.40),
		2,
		0.16,
		0.16,
		_Arch.encode_vcolor(0.78, 0.24, 0.0, _SUB_TRIM)
	)

	# 6. Copper-Bronze Ribbed Dome (4 smooth convex tiers, Y = 24.18..25.26, no internal caps)
	_Arch.add_cylinder(st_bronze, Vector3(0.0, 24.18, 0.0), 2.04, 1.84, 0.34, 20, true, false, c_bronze_bot, c_bronze_top)
	_Arch.add_cylinder(st_bronze, Vector3(0.0, 24.52, 0.0), 1.84, 1.44, 0.32, 20, false, false, c_bronze_bot, c_bronze_top)
	_Arch.add_cylinder(st_bronze, Vector3(0.0, 24.84, 0.0), 1.44, 0.86, 0.26, 20, false, false, c_bronze_bot, c_bronze_top)
	_Arch.add_cylinder(st_bronze, Vector3(0.0, 25.10, 0.0), 0.86, 0.26, 0.16, 20, false, true, c_bronze_bot, c_bronze_top)

	# 7. Spire Finial & Purdue Gold Crown Orb (Y = 25.26..25.85)
	_Arch.add_cylinder(st_bronze, Vector3(0.0, 25.26, 0.0), 0.20, 0.06, 0.34, 14, false, false, c_bronze_bot, c_bronze_top)
	_Arch.add_cylinder(st_bronze, Vector3(0.0, 25.60, 0.0), 0.16, 0.16, 0.12, 14, true, false, c_bronze_top, c_bronze_top)
	_Arch.add_cylinder(st_bronze, Vector3(0.0, 25.72, 0.0), 0.16, 0.03, 0.13, 14, false, true, c_bronze_top, c_bronze_top)


static func _build_turret_pedestals_and_conduits(
	st_limestone: SurfaceTool,
	st_dark_metal: SurfaceTool,
	st_cyber: SurfaceTool
) -> void:
	var c_lime_bot: Color = _Arch.encode_vcolor(0.58, 0.36, 0.0, _SUB_LIMESTONE)
	var c_lime_top: Color = _Arch.encode_vcolor(0.94, 0.12, 0.0, _SUB_LIMESTONE)
	var c_metal_bot: Color = _Arch.encode_vcolor(0.56, 0.26, 0.0, _SUB_METAL)
	var c_metal_top: Color = _Arch.encode_vcolor(0.88, 0.12, 0.0, _SUB_METAL)
	var c_cyber_ring: Color = _Arch.encode_vcolor(0.86, 0.12, 0.90, _SUB_CYBER)
	var c_cyber_rail: Color = _Arch.encode_vcolor(0.82, 0.14, 0.85, _SUB_CYBER)

	# 1. Dual Plasma Auto-Turret Armored Security Pedestals at (+/-13.80, Y, +17.80)
	for sx: float in [-1.0, 1.0]:
		var tx: float = sx * 13.80
		var tz: float = 17.80
		# Limestone plinth
		_add_aabb_box(st_limestone, tx - 1.20, tx + 1.20, -0.25, 1.55, tz - 1.20, tz + 1.20, c_lime_bot, c_lime_top)
		# Dark metal armored turret collar (Y_top = 2.05m)
		_add_aabb_box(st_dark_metal, tx - 0.90, tx + 0.90, 1.55, 2.05, tz - 0.90, tz + 0.90, c_metal_bot, c_metal_top)
		# Cyber-corrupted power band (4 non-overlapping proud strips around collar)
		_add_aabb_box(st_cyber, tx - 0.98, tx + 0.98, 1.68, 1.92, tz + 0.90, tz + 0.98, c_cyber_ring, c_cyber_ring)
		_add_aabb_box(st_cyber, tx - 0.98, tx + 0.98, 1.68, 1.92, tz - 0.98, tz - 0.90, c_cyber_ring, c_cyber_ring)
		_add_aabb_box(st_cyber, tx - 0.98, tx - 0.90, 1.68, 1.92, tz - 0.88, tz + 0.88, c_cyber_ring, c_cyber_ring)
		_add_aabb_box(st_cyber, tx + 0.90, tx + 0.98, 1.68, 1.92, tz - 0.88, tz + 0.88, c_cyber_ring, c_cyber_ring)

	# 2. Subtle AURELIUS Upper-Cornice Security Conduit Rails (strictly below cornice soffits)
	# Pavilion upper conduit (Y = 16.46..16.70, 10cm below cornice 16.80)
	_add_aabb_box(st_cyber, -14.10, 14.10, 16.46, 16.70, 14.00, 14.10, c_cyber_rail, c_cyber_rail)
	_add_aabb_box(st_cyber, -14.10, 14.10, 16.46, 16.70, -14.10, -14.00, c_cyber_rail, c_cyber_rail)
	_add_aabb_box(st_cyber, -14.10, -14.00, 16.46, 16.70, -13.98, 13.98, c_cyber_rail, c_cyber_rail)
	_add_aabb_box(st_cyber, 14.00, 14.10, 16.46, 16.70, -13.98, 13.98, c_cyber_rail, c_cyber_rail)

	# Wing upper conduits (Y = 15.86..16.10, 10cm below wing cornice 16.20)
	for sx: float in [-1.0, 1.0]:
		var x_lo: float = 14.22 if sx > 0.0 else -32.10
		var x_hi: float = 32.10 if sx > 0.0 else -14.22
		_add_aabb_box(st_cyber, x_lo, x_hi, 15.86, 16.10, 12.80, 12.90, c_cyber_rail, c_cyber_rail)
		_add_aabb_box(st_cyber, x_lo, x_hi, 15.86, 16.10, -12.90, -12.80, c_cyber_rail, c_cyber_rail)
		var ox0: float = 32.00 if sx > 0.0 else -32.10
		var ox1: float = 32.10 if sx > 0.0 else -32.00
		_add_aabb_box(st_cyber, ox0, ox1, 15.86, 16.10, -12.78, -7.06, c_cyber_rail, c_cyber_rail)
		_add_aabb_box(st_cyber, ox0, ox1, 15.86, 16.10, 7.06, 12.78, c_cyber_rail, c_cyber_rail)

	# 3. Four Vertical Pavilion Corner Power Risers (segmented cleanly between belt stringcourses)
	var v_segs: Array[Vector2] = [Vector2(2.68, 6.62), Vector2(7.08, 11.12), Vector2(11.48, 16.42)]
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var rx: float = sx * 12.82
			var z0: float = 14.00 if sz > 0.0 else -14.10
			var z1: float = 14.10 if sz > 0.0 else -14.00
			for seg: Vector2 in v_segs:
				_add_aabb_box(st_cyber, rx - 0.07, rx + 0.07, seg.x, seg.y, z0, z1, c_cyber_rail, c_cyber_rail)


# ==============================================================================
# 19 Primitive Jolt WORLD_STATIC (0x01 / 0x00) Colliders
# ==============================================================================

static func _attach_colliders(root: Node3D) -> void:
	# 1-3. Main Central Pavilion & West/East Wings
	_Arch.create_static_box_collider(
		"Col_PavilionMain",
		Vector3(0.0, 10.025, 0.0),
		Vector3(28.50, 20.55, 28.50),
		root
	)
	_Arch.create_static_box_collider(
		"Col_WestWing",
		Vector3(-23.30, 9.525, 0.0),
		Vector3(19.20, 19.55, 26.20),
		root
	)
	_Arch.create_static_box_collider(
		"Col_EastWing",
		Vector3(23.30, 9.525, 0.0),
		Vector3(19.20, 19.55, 26.20),
		root
	)

	# 4. Walkable South Portico Deck (exact Y_top = +2.40m)
	_Arch.create_static_box_collider(
		"Col_PorticoDeck",
		Vector3(0.0, 1.075, 16.80),
		Vector3(21.68, 2.65, 5.60),
		root
	)

	# 5. Smooth Walkable South Steps Ramp (Y=0.0 at Z=+23.60 -> Y=2.40 at Z=+19.60, aligned to step nosings)
	var step_rise: float = 2.40
	var step_run: float = 4.00
	var ramp_theta: float = atan2(step_rise, step_run)
	var ramp_hyp: float = sqrt(step_rise * step_rise + step_run * step_run)
	var ramp_thick: float = 0.36
	var ramp_basis := Basis(Vector3.RIGHT, ramp_theta)
	var ramp_center := Vector3(
		0.0,
		0.5 * step_rise - 0.5 * ramp_thick * cos(ramp_theta),
		21.60 - 0.5 * ramp_thick * sin(ramp_theta)
	)
	_Arch.create_static_box_collider(
		"Col_SouthStepsRamp",
		ramp_center,
		Vector3(16.40, ramp_thick, ramp_hyp),
		root,
		ramp_basis
	)

	# 6-7. Stair Cheek Walls
	_Arch.create_static_box_collider(
		"Col_StepCheekL",
		Vector3(-8.67, 1.425, 21.46),
		Vector3(0.94, 3.35, 3.64),
		root
	)
	_Arch.create_static_box_collider(
		"Col_StepCheekR",
		Vector3(8.67, 1.425, 21.46),
		Vector3(0.94, 3.35, 3.64),
		root
	)

	# 8-11. Four Walkable-Between Fluted Ionic Columns
	var col_xs: Array[float] = [-7.80, -2.85, 2.85, 7.80]
	for i: int in range(col_xs.size()):
		_Arch.create_static_cylinder_collider(
			"Col_IonicCol_%d" % i,
			Vector3(col_xs[i], 8.10, 18.30),
			0.72,
			11.40,
			root
		)

	# 12. Overhead Portico Entablature & Pediment
	_Arch.create_static_box_collider(
		"Col_PorticoEntablature",
		Vector3(0.0, 16.45, 16.70),
		Vector3(20.30, 5.30, 5.75),
		root
	)

	# 13. Walkable 2F Executive Balcony (exact Y_top = +5.20m) + 3 Slim Balustrade Colliders (14-16)
	_Arch.create_static_box_collider(
		"Col_ExecutiveBalcony",
		Vector3(0.0, 5.05, 15.13),
		Vector3(10.80, 0.30, 2.34),
		root
	)
	_Arch.create_static_box_collider(
		"Col_BalconyRail_Front",
		Vector3(0.0, 5.73, 16.20),
		Vector3(10.72, 1.06, 0.12),
		root
	)
	_Arch.create_static_box_collider(
		"Col_BalconyRail_Left",
		Vector3(-5.30, 5.73, 15.09),
		Vector3(0.12, 1.06, 2.10),
		root
	)
	_Arch.create_static_box_collider(
		"Col_BalconyRail_Right",
		Vector3(5.30, 5.73, 15.09),
		Vector3(0.12, 1.06, 2.10),
		root
	)

	# 17-18. Dual Plasma Auto-Turret Pedestals (Y_top = +2.05m)
	_Arch.create_static_box_collider(
		"Col_TurretPedestalL",
		Vector3(-13.80, 0.90, 17.80),
		Vector3(2.40, 2.30, 2.40),
		root
	)
	_Arch.create_static_box_collider(
		"Col_TurretPedestalR",
		Vector3(13.80, 0.90, 17.80),
		Vector3(2.40, 2.30, 2.40),
		root
	)

	# 19. Roof Cupola & Bronze Dome
	_Arch.create_static_box_collider(
		"Col_Cupola",
		Vector3(0.0, 23.025, 0.0),
		Vector3(5.40, 5.65, 5.40),
		root
	)

	# Verify every attached collider enforces PhysicsLayers WORLD_STATIC
	for child: Node in root.get_children():
		if child is CollisionObject3D:
			_PhysicsLayers.configure_static(child as CollisionObject3D)


# ==============================================================================
# Standardized Sockets & Lightweight Non-Shadow Architectural Lights
# ==============================================================================

static func _attach_sockets(root: Node3D) -> void:
	_Arch.add_socket(root, "Socket_MainEntrance", Vector3(0.0, 2.40, 15.00), Vector3(0.0, 180.0, 0.0))
	_Arch.add_socket(root, "Socket_Turret_Left", Vector3(-13.80, 2.10, 17.80), Vector3(0.0, 180.0, 0.0))
	_Arch.add_socket(root, "Socket_Turret_Right", Vector3(13.80, 2.10, 17.80), Vector3(0.0, 180.0, 0.0))
	_Arch.add_socket(root, "Socket_Log_BS08", Vector3(0.0, 5.50, 15.20), Vector3.ZERO)
	_Arch.add_socket(root, "Socket_RoofBeacon", Vector3(0.0, 25.85, 0.0), Vector3.ZERO)
	_Arch.add_socket(root, "Socket_Bollard_Left", Vector3(-9.50, 0.0, 24.80), Vector3.ZERO)
	_Arch.add_socket(root, "Socket_Bollard_Right", Vector3(9.50, 0.0, 24.80), Vector3.ZERO)


static func _attach_lights(root: Node3D) -> void:
	var cupola_light := OmniLight3D.new()
	cupola_light.name = "CupolaBeaconLight"
	cupola_light.position = Vector3(0.0, 22.70, 0.0)
	cupola_light.light_color = Color(1.0, 0.78, 0.34, 1.0)
	cupola_light.light_energy = 2.4
	cupola_light.omni_range = 24.0
	cupola_light.omni_attenuation = 1.4
	cupola_light.shadow_enabled = false
	cupola_light.distance_fade_enabled = true
	cupola_light.distance_fade_begin = 110.0
	cupola_light.distance_fade_length = 35.0
	root.add_child(cupola_light)

	var portico_light := OmniLight3D.new()
	portico_light.name = "PorticoUplight"
	portico_light.position = Vector3(0.0, 4.20, 17.40)
	portico_light.light_color = Color(1.0, 0.80, 0.45, 1.0)
	portico_light.light_energy = 2.0
	portico_light.omni_range = 22.0
	portico_light.omni_attenuation = 1.3
	portico_light.shadow_enabled = false
	portico_light.distance_fade_enabled = true
	portico_light.distance_fade_begin = 95.0
	portico_light.distance_fade_length = 30.0
	root.add_child(portico_light)
