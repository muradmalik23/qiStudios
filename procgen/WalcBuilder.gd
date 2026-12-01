class_name WalcBuilder
extends RefCounted
## Procedural Hero Landmark Builder: Wilmeth Active Learning Center (WALC)
## Canonical campus coordinates: (+105.0, 0.0, +55.0)
## Footprint: 58m (X) x 76m (Z) x 22m main roofline (<= 26.80m w/ corner neural spires)
## Monumental West-facing (-X) 6-column fluted Corinthian Indiana limestone portico
## with flush 7.50m Spin-Scooter drive-in lane, 4-facade transparent glass curtain-wall
## atrium (5 facade-centered single-quad MeshInstance3D nodes), Purdue brick corner
## pavilions, genuinely hollow 31.4m x 42.0m x 19.8m Reading Rotunda, 2 wide unobstructed
## double entryways (West 6.0x4.6m & South 5.4x4.4m), U-shaped Y=6.00m 2F Mezzanine Vault,
## 11.31-deg (0.34m thick, 4.0m wide) Spin-Scooter-navigable sloped ramp, dedicated 6x6m
## clear Socket_Hatch_WALC alcove at local (-10, 0, +15), 2F East cyber-corrupted Neural
## Server Archive Vault, and all 12 standardized Socket_* Marker3D anchors.
##
## Architecture:
## - Single cached 11-surface opaque/emissive/cyber/hologram ArrayMesh + 5 facade-centered
##   single-quad transparent glass MeshInstance3Ds (clean Forward+ alpha sorting).
## - Separate Jolt WORLD_STATIC (0x01 / 0x00) primitive colliders keeping entryways,
##   rotunda, promenades, ramp, and HATCH_WALC alcove 100% unobstructed.
## - Strictly 0.0000 m^2 coplanar same-normal Z-fighting across all opaque surfaces.

const _Arch := preload("res://procgen/ArchPrimitives.gd")
const _Materials := preload("res://materials/MaterialLibrary.gd")
const _PhysicsLayers := preload("res://core/PhysicsLayers.gd")

const ASSET_ID: StringName = &"landmark_walc"
const CANONICAL_POSITION: Vector3 = Vector3(105.0, 0.0, 55.0)
const FOOTPRINT_SIZE: Vector2 = Vector2(58.0, 76.0)
const MAIN_HEIGHT_M: float = 22.06
const TOTAL_HEIGHT_M: float = 26.80

# Exact ramp parameters (11.3099 deg, 0.34m thickness -> bottom tucks inside Y >= -0.35m slab)
const _RAMP_RISE: float = 6.00
const _RAMP_RUN: float = 30.00
const _RAMP_WIDTH: float = 4.00
const _RAMP_THICK: float = 0.34
const _RAMP_CENTER_X: float = 11.40
const _RAMP_Z_BOT: float = 12.50
const _RAMP_Z_TOP: float = -17.50

# Vertex color sub-IDs (strictly < 0.99 so brick/limestone is_default_white == 0.0)
const _SUB_BRICK: float = 0.00
const _SUB_LIMESTONE: float = 0.20
const _SUB_PORTICO: float = 0.25
const _SUB_TRIM: float = 0.30
const _SUB_WOOD: float = 0.40
const _SUB_METAL: float = 0.50
const _SUB_BRONZE: float = 0.70
const _SUB_WINDOW: float = 0.85
const _SUB_CYBER: float = 0.90

static var _cached_opaque_mesh: ArrayMesh = null
static var _cached_glass_meshes: Dictionary = {}


# ==============================================================================
# Public API
# ==============================================================================

static func build() -> Node3D:
	return build_walc(CANONICAL_POSITION)


static func build_walc(world_pos: Vector3 = CANONICAL_POSITION) -> Node3D:
	var root := Node3D.new()
	root.name = "WALC"
	root.position = world_pos if world_pos.is_finite() else CANONICAL_POSITION
	root.set_meta(&"asset_id", ASSET_ID)
	root.set_meta(&"landmark_id", &"walc")
	root.set_meta(&"canonical_position", CANONICAL_POSITION)

	var opaque_mesh: ArrayMesh = _get_or_build_opaque_mesh()
	var opaque_inst: MeshInstance3D = _Arch.create_mesh_instance(
		"WALC_OpaqueMesh",
		opaque_mesh,
		Vector3.ZERO,
		root
	)
	opaque_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	_attach_glass_curtain_walls(root)
	_attach_colliders(root)
	_attach_sockets(root)
	_attach_lights(root)
	return root


static func clear_mesh_cache() -> void:
	_cached_opaque_mesh = null
	_cached_glass_meshes.clear()


# ==============================================================================
# Opaque Multi-Surface Mesh Assembly (11 Surfaces)
# ==============================================================================

static func _get_or_build_opaque_mesh() -> ArrayMesh:
	if _cached_opaque_mesh != null and _cached_opaque_mesh.get_surface_count() > 0:
		return _cached_opaque_mesh

	var st_brick: SurfaceTool = _Arch.begin_surface()
	var st_limestone: SurfaceTool = _Arch.begin_surface()
	var st_portico: SurfaceTool = _Arch.begin_surface()
	var st_trim: SurfaceTool = _Arch.begin_surface()
	var st_dark_metal: SurfaceTool = _Arch.begin_surface()
	var st_bronze: SurfaceTool = _Arch.begin_surface()
	var st_wood: SurfaceTool = _Arch.begin_surface()
	var st_window_lit: SurfaceTool = _Arch.begin_surface()
	var st_emissive: SurfaceTool = _Arch.begin_surface()
	var st_cyber: SurfaceTool = _Arch.begin_surface()
	var st_holo: SurfaceTool = _Arch.begin_surface()

	_build_ground_and_west_portico(st_limestone, st_portico, st_trim, st_bronze)
	_build_perimeter_walls_and_mullions(st_brick, st_limestone, st_trim, st_dark_metal, st_bronze, st_window_lit)
	_build_roof_cornice_skylight_and_spires(st_limestone, st_trim, st_dark_metal, st_bronze, st_emissive, st_cyber)
	_build_mezzanine_ramp_and_interior_columns(st_limestone, st_portico, st_trim, st_dark_metal, st_bronze, st_wood, st_emissive)
	_build_interior_furniture_and_vault(st_dark_metal, st_bronze, st_wood, st_window_lit, st_cyber, st_holo)

	var mesh := ArrayMesh.new()
	mesh = _Arch.commit_surface(st_brick, _Materials.get_purdue_brick(&"default"), mesh, false)
	mesh = _Arch.commit_surface(st_limestone, _Materials.get_indiana_limestone(&"default"), mesh, false)
	mesh = _Arch.commit_surface(st_portico, _Materials.get_indiana_limestone(&"portico"), mesh, true, 38.0)
	mesh = _Arch.commit_surface(st_trim, _Materials.get_indiana_limestone(&"trim"), mesh, false)
	mesh = _Arch.commit_surface(st_dark_metal, _Materials.get_dark_metal(), mesh, false)
	mesh = _Arch.commit_surface(st_bronze, _Materials.get_bronze_gold_metal(), mesh, true, 40.0)
	mesh = _Arch.commit_surface(st_wood, _Materials.get_bark_wood(), mesh, false)
	mesh = _Arch.commit_surface(st_window_lit, _Materials.get_window_lit(true), mesh, false)
	mesh = _Arch.commit_surface(
		st_emissive,
		_Materials.get_emissive_accent(Color(1.0, 0.85, 0.55), 3.0),
		mesh,
		false
	)
	mesh = _Arch.commit_surface(st_cyber, _Materials.get_cyber_corruption(0.80, 8.0), mesh, false)
	mesh = _Arch.commit_surface(st_holo, _Materials.get_hologram_cyan(), mesh, false)

	_cached_opaque_mesh = mesh
	return _cached_opaque_mesh


# ==============================================================================
# Helper Primitives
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


static func _emit_glass_quad(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	u_span: float,
	v_span: float,
	vcolor: Color
) -> void:
	# Single planar quad (2 Godot 4 CW outward triangles: (p0, p2, p1) & (p0, p3, p2)).
	st.set_color(vcolor)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p0)
	st.set_color(vcolor)
	st.set_uv(Vector2(u_span, v_span))
	st.add_vertex(p2)
	st.set_color(vcolor)
	st.set_uv(Vector2(u_span, 0.0))
	st.add_vertex(p1)

	st.set_color(vcolor)
	st.set_uv(Vector2(0.0, 0.0))
	st.add_vertex(p0)
	st.set_color(vcolor)
	st.set_uv(Vector2(0.0, v_span))
	st.add_vertex(p3)
	st.set_color(vcolor)
	st.set_uv(Vector2(u_span, v_span))
	st.add_vertex(p2)


static func _ramp_basis() -> Basis:
	return Basis(Vector3.RIGHT, atan2(_RAMP_RISE, _RAMP_RUN))


static func _ramp_hypotenuse() -> float:
	return sqrt(_RAMP_RISE * _RAMP_RISE + _RAMP_RUN * _RAMP_RUN)


static func _ramp_center() -> Vector3:
	var theta: float = atan2(_RAMP_RISE, _RAMP_RUN)
	return Vector3(
		_RAMP_CENTER_X,
		0.5 * _RAMP_RISE - 0.5 * _RAMP_THICK * cos(theta),
		0.5 * (_RAMP_Z_BOT + _RAMP_Z_TOP) - 0.5 * _RAMP_THICK * sin(theta)
	)


static func _ramp_guardrail_center(side_sign: float = -1.0) -> Vector3:
	var theta: float = atan2(_RAMP_RISE, _RAMP_RUN)
	var rail_half_h: float = 0.525
	return Vector3(
		_RAMP_CENTER_X + side_sign * (0.5 * _RAMP_WIDTH - 0.08),
		0.5 * _RAMP_RISE + rail_half_h * cos(theta),
		0.5 * (_RAMP_Z_BOT + _RAMP_Z_TOP) + rail_half_h * sin(theta)
	)


static func _get_ramp_spandrel_specs() -> Array[Dictionary]:
	# 10 stepped blocks (2.70m each, Z in [-17.40, +9.60]) keeping every spandrel top
	# 0.06m..0.605m below ramp underside y_ramp(z) - _RAMP_THICK / cos(theta) (< 0.90m,
	# strictly below crouched Player.tscn 1.08m height, zero coplanar overlap w/ ramp).
	var theta: float = atan2(_RAMP_RISE, _RAMP_RUN)
	var slope: float = _RAMP_RISE / _RAMP_RUN
	var vert_thick: float = _RAMP_THICK / cos(theta)
	var specs: Array[Dictionary] = []
	for i: int in range(10):
		var z0: float = -17.40 + float(i) * 2.70
		var z1: float = z0 + 2.70
		var y_under_low: float = slope * (_RAMP_Z_BOT - z1) - vert_thick
		var y_top: float = floor((y_under_low - 0.06) * 100.0) * 0.01
		if y_top > 0.05:
			specs.append({
				"idx": i,
				"z0": z0,
				"z1": z1,
				"y_top": y_top,
				"x_inset": 0.00 if (i % 2 == 0) else 0.01,
			})
	return specs


static func _get_roof_spire_coords() -> Array[Vector2]:
	return [
		Vector2(-20.20, -34.50),
		Vector2(25.20, -34.50),
		Vector2(-20.20, 34.50),
		Vector2(25.20, 34.50),
	]


# ==============================================================================
# 1. Ground Slab & Monumental West 6-Column Corinthian Portico
# ==============================================================================

static func _build_ground_and_west_portico(
	st_limestone: SurfaceTool,
	st_portico: SurfaceTool,
	st_trim: SurfaceTool,
	st_bronze: SurfaceTool
) -> void:
	var c_floor_bot: Color = _Arch.encode_vcolor(0.55, 0.35, 0.0, _SUB_LIMESTONE)
	var c_floor_top: Color = _Arch.encode_vcolor(0.92, 0.14, 0.0, _SUB_LIMESTONE)
	var c_port_bot: Color = _Arch.encode_vcolor(0.76, 0.22, 0.0, _SUB_PORTICO)
	var c_port_top: Color = _Arch.encode_vcolor(1.00, 0.08, 0.0, _SUB_PORTICO)
	var c_trim_bot: Color = _Arch.encode_vcolor(0.74, 0.24, 0.0, _SUB_TRIM)
	var c_trim_top: Color = _Arch.encode_vcolor(0.96, 0.10, 0.0, _SUB_TRIM)
	var c_bronze_bot: Color = _Arch.encode_vcolor(0.76, 0.16, 0.0, _SUB_BRONZE)
	var c_bronze_top: Color = _Arch.encode_vcolor(1.00, 0.06, 0.0, _SUB_BRONZE)

	# 1. Unified Beveled Ground Floor Plinth (walkable top Y = +0.025m matching BellTowerBuilder.PLAZA_TOP_Y,
	# grounded Y_min = -0.35m; 58.20x76.20 -> 58.12x76.12 skirt clears GroundApron Y=0.000m & +/-29.04/+/-38.04 walls with 0 Z-fighting!)
	_Arch.add_tapered_prism(
		st_limestone,
		Vector3(0.0, -0.35, 0.0),
		Vector2(58.20, 76.20),
		Vector2(58.12, 76.12),
		0.375,
		c_floor_bot,
		c_floor_top,
		1.0
	)

	# 2. Flanking Stepped Stylobate Wings strictly outside central drive-in lane Z in [-3.75, +3.75]
	for sz: float in [-1.0, 1.0]:
		var z0: float = 3.75 if sz > 0.0 else -22.00
		var z1: float = 22.00 if sz > 0.0 else -3.75
		# Step 1 (X = -29.00..-28.80, Y = 0.00..0.20)
		_add_aabb_box(st_limestone, -29.00, -28.80, 0.00, 0.20, z0, z1, c_floor_bot, c_floor_top)
		# Step 2 (X = -28.80..-28.60, Y = 0.00..0.40)
		_add_aabb_box(st_limestone, -28.80, -28.60, 0.00, 0.40, z0, z1, c_floor_bot, c_floor_top)
		# Stylobate Terrace (X = -28.60..-23.00, Y = 0.00..0.60)
		_add_aabb_box(st_limestone, -28.60, -23.00, 0.00, 0.60, z0, z1, c_floor_bot, c_floor_top)

	# 3. Six Monumental Fluted Corinthian Limestone Columns (facing West along Centennial Mall)
	# Central column pair at Z = +/-4.80 leaves 7.54m clear between plinths for flush drive-in lane!
	var col_zs: Array[float] = [-18.50, -11.50, -4.80, 4.80, 11.50, 18.50]
	for cz: float in col_zs:
		_Arch.add_fluted_column(
			st_portico,
			Vector3(-27.20, 0.60, cz),
			0.78,
			15.40,
			16,
			&"corinthian",
			c_port_bot,
			c_port_top
		)

	# 4. Portico Entablature (Y = 16.00..18.20)
	_add_aabb_box(st_portico, -28.30, -23.00, 16.00, 17.00, -21.30, 21.30, c_port_bot, c_port_top)
	_add_aabb_box(st_trim, -28.40, -23.00, 17.00, 18.20, -21.50, 21.50, c_trim_bot, c_trim_top)
	# Proud West Bronze Frieze Accent Band
	_add_aabb_box(st_bronze, -28.48, -28.40, 17.45, 17.75, -20.80, 20.80, c_bronze_bot, c_bronze_top)

	# 5. West-Facing Classical Gabled Pediment (Y = 18.20..22.80, facing -X)
	_Arch.add_gabled_pediment(
		st_portico,
		Vector3(-25.80, 18.20, 0.0),
		42.60,
		4.60,
		5.60,
		Vector3.LEFT,
		_Arch.encode_vcolor(0.90, 0.14, 0.0, _SUB_PORTICO)
	)
	# Bronze Medallion in West Pediment Tympanum (front at X = -28.60 + 0.45 = -28.15)
	var med_basis := Basis(Vector3.FORWARD, PI * 0.5)
	_Arch.add_cylinder(
		st_bronze,
		Vector3(-28.20, 20.20, 0.0),
		0.95,
		0.90,
		0.14,
		20,
		true,
		true,
		c_bronze_bot,
		c_bronze_top,
		med_basis
	)


# ==============================================================================
# 2. Disjoint Perimeter Walls, Brick Corner Pavilions & Curtain Wall Mullions
# ==============================================================================

static func _emit_corner_brick_window(
	st_trim: SurfaceTool,
	st_dark_metal: SurfaceTool,
	st_window_lit: SurfaceTool,
	wall_pt: Vector3,
	normal_dir: Vector3,
	width: float,
	height: float
) -> void:
	var n: Vector3 = normal_dir.normalized()
	var right: Vector3 = Vector3.UP.cross(n).normalized()
	if right.length_squared() < 0.5:
		right = Vector3.RIGHT
	var basis := Basis(right, Vector3.UP, n)
	if basis.determinant() < 0.0:
		basis = Basis(-right, Vector3.UP, n)

	var bw: float = 0.09
	var c_win: Color = _Arch.encode_vcolor(0.95, 0.04, 0.0, _SUB_WINDOW)
	_Arch.add_box(
		st_window_lit,
		wall_pt + n * 0.045,
		Vector3(width - 2.0 * bw - 0.02, height - 2.0 * bw - 0.02, 0.050),
		c_win,
		c_win,
		1.0,
		basis
	)
	_Arch.add_window_mullion_grid(
		st_dark_metal,
		wall_pt + n * 0.100,
		width,
		height,
		2,
		3,
		0.24,
		bw,
		n,
		_Arch.encode_vcolor(0.64, 0.20, 0.0, _SUB_METAL)
	)
	var c_lt_bot: Color = _Arch.encode_vcolor(0.76, 0.22, 0.0, _SUB_TRIM)
	var c_lt_top: Color = _Arch.encode_vcolor(0.96, 0.08, 0.0, _SUB_TRIM)
	_Arch.add_box(
		st_trim,
		wall_pt + Vector3(0.0, 0.5 * height + 0.15, 0.0) + n * 0.07,
		Vector3(width + 0.24, 0.28, 0.18),
		c_lt_bot,
		c_lt_top,
		1.0,
		basis
	)


static func _build_perimeter_walls_and_mullions(
	st_brick: SurfaceTool,
	st_limestone: SurfaceTool,
	st_trim: SurfaceTool,
	st_dark_metal: SurfaceTool,
	st_bronze: SurfaceTool,
	st_window_lit: SurfaceTool
) -> void:
	var c_brick_bot: Color = _Arch.encode_vcolor(0.62, 0.30, 0.0, _SUB_BRICK)
	var c_brick_top: Color = _Arch.encode_vcolor(0.98, 0.10, 0.0, _SUB_BRICK)
	var c_lime_bot: Color = _Arch.encode_vcolor(0.60, 0.34, 0.0, _SUB_LIMESTONE)
	var c_lime_top: Color = _Arch.encode_vcolor(0.94, 0.12, 0.0, _SUB_LIMESTONE)
	var c_trim_bot: Color = _Arch.encode_vcolor(0.74, 0.22, 0.0, _SUB_TRIM)
	var c_trim_top: Color = _Arch.encode_vcolor(0.98, 0.08, 0.0, _SUB_TRIM)
	var c_metal: Color = _Arch.encode_vcolor(0.62, 0.20, 0.0, _SUB_METAL)
	var c_bronze_bot: Color = _Arch.encode_vcolor(0.76, 0.16, 0.0, _SUB_BRONZE)
	var c_bronze_top: Color = _Arch.encode_vcolor(1.00, 0.06, 0.0, _SUB_BRONZE)

	# --- A. WEST WALL (X in [-23.0, -22.0], full Z in [-38.0, +38.0]) ---
	# North & South Brick Corner Wings (Z in [-38,-22] and [+22,+38])
	for sz: float in [-1.0, 1.0]:
		var z0: float = 22.00 if sz > 0.0 else -38.00
		var z1: float = 38.00 if sz > 0.0 else -22.00
		var pz0: float = z0 if sz > 0.0 else -38.04
		var pz1: float = 38.04 if sz > 0.0 else z1
		_add_aabb_box(st_limestone, -23.04, -22.00, 0.00, 1.40, pz0, pz1, c_lime_bot, c_lime_top)
		_add_aabb_box(st_brick, -23.00, -22.00, 1.40, 20.60, z0, z1, c_brick_bot, c_brick_top)
		# Lit brick corner windows facing West (3 floors x 3 bays)
		for wy: float in [4.50, 10.50, 16.50]:
			for dz: float in [-4.8, 0.0, 4.8]:
				var wz: float = sz * 30.00 + dz
				_emit_corner_brick_window(st_trim, st_dark_metal, st_window_lit, Vector3(-23.00, wy, wz), Vector3.LEFT, 2.20, 3.20)

	# West Glass Atrium North & South Bays (Z in [-22,-3] and [+3,+22])
	# Knee wall starts at |Z| = 3.34 (strictly outside Bronze Door Jambs |Z| in [3.02, 3.32]);
	# Mullion grids inset 0.10m each side so proud sills never overlap jambs/brick!
	for sz: float in [-1.0, 1.0]:
		var z0: float = 3.00 if sz > 0.0 else -22.00
		var z1: float = 22.00 if sz > 0.0 else -3.00
		var kz0: float = 3.34 if sz > 0.0 else -22.00
		var kz1: float = 22.00 if sz > 0.0 else -3.34
		_add_aabb_box(st_limestone, -23.00, -22.00, 0.00, 0.90, kz0, kz1, c_lime_bot, c_lime_top)
		_Arch.add_window_mullion_grid(
			st_dark_metal,
			Vector3(-22.50, 10.75, 0.5 * (z0 + z1)),
			18.76,
			19.70,
			6,
			5,
			0.36,
			0.14,
			Vector3.LEFT,
			c_metal
		)

	# West Main Entryway (Z in [-3.0, +3.0], Y in [0.0, 4.6] = 100% OPEN 6.0m x 4.6m VOID!)
	# Limestone & bronze portal header (Y = 4.60..5.40) + flanking bronze portal jambs outside doorway
	_add_aabb_box(st_trim, -23.08, -21.92, 4.60, 5.40, -3.00, 3.00, c_trim_bot, c_trim_top)
	_add_aabb_box(st_bronze, -23.12, -23.08, 4.80, 5.20, -2.90, 2.90, c_bronze_bot, c_bronze_top)
	for sz: float in [-1.0, 1.0]:
		var jz0: float = 3.02 if sz > 0.0 else -3.32
		var jz1: float = 3.32 if sz > 0.0 else -3.02
		_add_aabb_box(st_bronze, -23.12, -21.96, 0.00, 4.60, jz0, jz1, c_bronze_bot, c_bronze_top)
		# Decorative folded-open double glass door leaves tucked strictly outside doorway (|Z| in [3.08, 3.38])
		var dz0: float = 3.08 if sz > 0.0 else -3.38
		var dz1: float = 3.38 if sz > 0.0 else -3.08
		_add_aabb_box(st_dark_metal, -21.94, -20.80, 0.025, 4.40, dz0, dz1, c_metal, c_metal)
	# Upper curtain wall mullions above West doorway lintel (Y = 5.40..20.60)
	_Arch.add_window_mullion_grid(
		st_dark_metal,
		Vector3(-22.50, 13.00, 0.0),
		5.76,
		15.20,
		2,
		4,
		0.36,
		0.14,
		Vector3.LEFT,
		c_metal
	)

	# --- B. EAST WALL (X in [+28.0, +29.0], full Z in [-38.0, +38.0]) ---
	for sz: float in [-1.0, 1.0]:
		var z0: float = 22.00 if sz > 0.0 else -38.00
		var z1: float = 38.00 if sz > 0.0 else -22.00
		var pz0: float = z0 if sz > 0.0 else -38.04
		var pz1: float = 38.04 if sz > 0.0 else z1
		_add_aabb_box(st_limestone, 28.00, 29.04, 0.00, 1.40, pz0, pz1, c_lime_bot, c_lime_top)
		_add_aabb_box(st_brick, 28.00, 29.00, 1.40, 20.60, z0, z1, c_brick_bot, c_brick_top)
		for wy: float in [4.50, 10.50, 16.50]:
			for dz: float in [-4.8, 0.0, 4.8]:
				var wz: float = sz * 30.00 + dz
				_emit_corner_brick_window(st_trim, st_dark_metal, st_window_lit, Vector3(29.00, wy, wz), Vector3.RIGHT, 2.20, 3.20)
	# East 44m Glass Curtain Wall Bay (Z in [-22, +22])
	_add_aabb_box(st_limestone, 28.00, 29.00, 0.00, 0.90, -22.00, 22.00, c_lime_bot, c_lime_top)
	_Arch.add_window_mullion_grid(
		st_dark_metal,
		Vector3(28.50, 10.75, 0.0),
		43.76,
		19.70,
		12,
		5,
		0.36,
		0.14,
		Vector3.RIGHT,
		c_metal
	)

	# --- C. NORTH WALL (Z in [-38.0, -37.0], strictly X in [-22.0, +28.0]) ---
	# NW & NE Brick Wings
	_add_aabb_box(st_limestone, -22.00, -12.00, 0.00, 1.40, -38.04, -37.00, c_lime_bot, c_lime_top)
	_add_aabb_box(st_brick, -22.00, -12.00, 1.40, 20.60, -38.00, -37.00, c_brick_bot, c_brick_top)
	_add_aabb_box(st_limestone, 16.00, 28.00, 0.00, 1.40, -38.04, -37.00, c_lime_bot, c_lime_top)
	_add_aabb_box(st_brick, 16.00, 28.00, 1.40, 20.60, -38.00, -37.00, c_brick_bot, c_brick_top)
	for wy: float in [4.50, 10.50, 16.50]:
		for wx: float in [-19.2, -14.8, 19.2, 24.8]:
			_emit_corner_brick_window(st_trim, st_dark_metal, st_window_lit, Vector3(wx, wy, -38.00), Vector3.FORWARD, 2.20, 3.20)
	# North 28m Glass Curtain Wall Bay (X in [-12, +16])
	_add_aabb_box(st_limestone, -12.00, 16.00, 0.00, 0.90, -38.00, -37.00, c_lime_bot, c_lime_top)
	_Arch.add_window_mullion_grid(
		st_dark_metal,
		Vector3(2.00, 10.75, -37.50),
		27.76,
		19.70,
		8,
		5,
		0.36,
		0.14,
		Vector3.FORWARD,
		c_metal
	)

	# --- D. SOUTH WALL (Z in [+37.0, +38.0], strictly X in [-22.0, +28.0]) ---
	# SW & SE Brick Wings
	_add_aabb_box(st_limestone, -22.00, -14.00, 0.00, 1.40, 37.00, 38.04, c_lime_bot, c_lime_top)
	_add_aabb_box(st_brick, -22.00, -14.00, 1.40, 20.60, 37.00, 38.00, c_brick_bot, c_brick_top)
	_add_aabb_box(st_limestone, 16.00, 28.00, 0.00, 1.40, 37.00, 38.04, c_lime_bot, c_lime_top)
	_add_aabb_box(st_brick, 16.00, 28.00, 1.40, 20.60, 37.00, 38.00, c_brick_bot, c_brick_top)
	for wy: float in [4.50, 10.50, 16.50]:
		for wx: float in [-18.0, 19.2, 24.8]:
			_emit_corner_brick_window(st_trim, st_dark_metal, st_window_lit, Vector3(wx, wy, 38.00), Vector3.BACK, 2.20, 3.20)
	# South West & East Curtain Wall Bays flanking the 5.4m x 4.4m South Side Entryway
	# Knee walls stop strictly outside Bronze Door Jambs (|X| in [2.72, 3.00]).
	_add_aabb_box(st_limestone, -14.00, -3.02, 0.00, 0.90, 37.00, 38.00, c_lime_bot, c_lime_top)
	_Arch.add_window_mullion_grid(
		st_dark_metal,
		Vector3(-8.35, 10.75, 37.50),
		11.06,
		19.70,
		4,
		5,
		0.36,
		0.14,
		Vector3.BACK,
		c_metal
	)
	_add_aabb_box(st_limestone, 3.02, 16.00, 0.00, 0.90, 37.00, 38.00, c_lime_bot, c_lime_top)
	_Arch.add_window_mullion_grid(
		st_dark_metal,
		Vector3(9.35, 10.75, 37.50),
		13.06,
		19.70,
		4,
		5,
		0.36,
		0.14,
		Vector3.BACK,
		c_metal
	)
	# South Side Entryway (X in [-2.70, +2.70], Y in [0.0, 4.4] = 100% OPEN 5.4m x 4.4m VOID!)
	_add_aabb_box(st_trim, -2.70, 2.70, 4.40, 5.20, 36.92, 38.08, c_trim_bot, c_trim_top)
	_add_aabb_box(st_bronze, -2.60, 2.60, 4.60, 5.00, 38.08, 38.12, c_bronze_bot, c_bronze_top)
	for sx: float in [-1.0, 1.0]:
		var jx0: float = 2.72 if sx > 0.0 else -3.00
		var jx1: float = 3.00 if sx > 0.0 else -2.72
		_add_aabb_box(st_bronze, jx0, jx1, 0.00, 4.40, 36.96, 38.12, c_bronze_bot, c_bronze_top)
	_Arch.add_window_mullion_grid(
		st_dark_metal,
		Vector3(0.0, 12.90, 37.50),
		5.16,
		15.40,
		2,
		4,
		0.36,
		0.14,
		Vector3.BACK,
		c_metal
	)


# ==============================================================================
# 3. Open-Skylight Roof Deck, Corbeled Cornice Ring, Trusses & Neural Spires
# ==============================================================================

static func _build_roof_cornice_skylight_and_spires(
	st_limestone: SurfaceTool,
	st_trim: SurfaceTool,
	st_dark_metal: SurfaceTool,
	st_bronze: SurfaceTool,
	st_emissive: SurfaceTool,
	st_cyber: SurfaceTool
) -> void:
	var c_roof_bot: Color = _Arch.encode_vcolor(0.68, 0.24, 0.0, _SUB_LIMESTONE)
	var c_roof_top: Color = _Arch.encode_vcolor(0.92, 0.14, 0.0, _SUB_LIMESTONE)
	var c_trim_bot: Color = _Arch.encode_vcolor(0.70, 0.28, 0.0, _SUB_TRIM)
	var c_trim_top: Color = _Arch.encode_vcolor(0.96, 0.10, 0.0, _SUB_TRIM)
	var c_metal_bot: Color = _Arch.encode_vcolor(0.56, 0.22, 0.0, _SUB_METAL)
	var c_metal_top: Color = _Arch.encode_vcolor(0.88, 0.10, 0.0, _SUB_METAL)
	var c_bronze_bot: Color = _Arch.encode_vcolor(0.74, 0.16, 0.0, _SUB_BRONZE)
	var c_bronze_top: Color = _Arch.encode_vcolor(1.00, 0.05, 0.0, _SUB_BRONZE)
	var c_glow: Color = _Arch.encode_vcolor(1.00, 0.00, 0.0, _SUB_WINDOW)
	var c_cyber: Color = _Arch.encode_vcolor(0.86, 0.12, 0.90, _SUB_CYBER)

	# 1. Four Disjoint Roof Structural Deck Slabs framing Open Central Skylight (X in [-18,+8], Z in [-14,+21])
	_add_aabb_box(st_limestone, -23.00, 29.00, 20.60, 21.40, -38.00, -14.00, c_roof_bot, c_roof_top)
	_add_aabb_box(st_limestone, -23.00, 29.00, 20.60, 21.40, 21.00, 38.00, c_roof_bot, c_roof_top)
	_add_aabb_box(st_limestone, -23.00, -18.00, 20.60, 21.40, -14.00, 21.00, c_roof_bot, c_roof_top)
	_add_aabb_box(st_limestone, 8.00, 29.00, 20.60, 21.40, -14.00, 21.00, c_roof_bot, c_roof_top)

	# 2. Skylight Structural Steel Trusses (Y = 19.84..20.58 -> clear rotunda height 19.84m >= 19.8m!)
	var truss_zs: Array[float] = [-9.0, -2.0, 5.0, 12.0, 17.5]
	for tz: float in truss_zs:
		# Lower chord & upper chord spanning X in [-18.0, +8.0]
		_add_aabb_box(st_dark_metal, -17.98, 7.98, 19.84, 20.06, tz - 0.14, tz + 0.14, c_metal_bot, c_metal_top)
		_add_aabb_box(st_dark_metal, -17.98, 7.98, 20.38, 20.58, tz - 0.14, tz + 0.14, c_metal_bot, c_metal_top)
		# Vertical web struts strictly between chords
		for wx: float in [-14.0, -9.0, -4.0, 1.0, 5.5]:
			_add_aabb_box(st_dark_metal, wx - 0.08, wx + 0.08, 20.06, 20.38, tz - 0.10, tz + 0.10, c_metal_bot, c_metal_top)
	# Recessed Ceiling Emissive Cove Strips around skylight perimeter (Y = 20.46..20.58)
	_add_aabb_box(st_emissive, -17.90, 7.90, 20.46, 20.58, -14.12, -14.02, c_glow, c_glow)
	_add_aabb_box(st_emissive, -17.90, 7.90, 20.46, 20.58, 21.02, 21.12, c_glow, c_glow)
	_add_aabb_box(st_emissive, -18.12, -18.02, 20.46, 20.58, -13.90, 20.90, c_glow, c_glow)
	_add_aabb_box(st_emissive, 8.02, 8.12, 20.46, 20.58, -13.90, 20.90, c_glow, c_glow)

	# 3. Open-Center 3-Tier Corbeled Limestone Roof Cornice Ring (Y = 21.40..22.06, X = [-23.6,+29.6], Z = [-38.6,+38.6])
	# Leaves central roof deck & skylight 100% open while delivering crisp stepped classical overhang + dentils!
	for ti: int in range(3):
		var outset: float = float(ti + 1) * 0.20
		var y0: float = 21.40 + float(ti) * 0.22
		var y1: float = y0 + 0.22
		var ox0: float = -23.00 - outset
		var ox1: float = 29.00 + outset
		var oz0: float = -38.00 - outset
		var oz1: float = 38.00 + outset
		var ix0: float = -22.20 - float(ti) * 0.03
		var ix1: float = 28.20 + float(ti) * 0.03
		var iz0: float = -37.20 - float(ti) * 0.03
		var iz1: float = 37.20 + float(ti) * 0.03
		_add_aabb_box(st_trim, ox0, ox1, y0, y1, oz0, iz0, c_trim_bot, c_trim_top)
		_add_aabb_box(st_trim, ox0, ox1, y0, y1, iz1, oz1, c_trim_bot, c_trim_top)
		_add_aabb_box(st_trim, ox0, ix0, y0, y1, iz0, iz1, c_trim_bot, c_trim_top)
		_add_aabb_box(st_trim, ix1, ox1, y0, y1, iz0, iz1, c_trim_bot, c_trim_top)

	# Classical dentils strictly tucked under top cornice tier (Y = 21.66..21.84)
	for di: int in range(24):
		var dx: float = -21.5 + float(di) * 2.10
		if dx <= 27.5:
			_add_aabb_box(st_trim, dx - 0.14, dx + 0.14, 21.66, 21.84, -38.54, -38.40, c_trim_bot, c_trim_top)
			_add_aabb_box(st_trim, dx - 0.14, dx + 0.14, 21.66, 21.84, 38.40, 38.54, c_trim_bot, c_trim_top)
	for di: int in range(34):
		var dz: float = -36.0 + float(di) * 2.18
		if dz <= 36.0:
			_add_aabb_box(st_trim, 29.40, 29.54, 21.66, 21.84, dz - 0.14, dz + 0.14, c_trim_bot, c_trim_top)
			if absf(dz) > 22.0:
				_add_aabb_box(st_trim, -23.54, -23.40, 21.66, 21.84, dz - 0.14, dz + 0.14, c_trim_bot, c_trim_top)

	# 4. Rooftop Cyber-Corrupted Neural Penthouse (over North roof slab, Y = 21.40..24.84)
	_add_aabb_box(st_trim, -10.00, 16.00, 21.40, 22.10, -34.00, -20.00, c_trim_bot, c_trim_top)
	_add_aabb_box(st_cyber, -9.20, 15.20, 22.10, 24.40, -33.20, -20.80, c_cyber, c_cyber)
	_Arch.add_corbeled_cornice(
		st_trim,
		Vector3(3.00, 24.40, -27.00),
		Vector2(24.40, 12.40),
		2,
		0.22,
		0.18,
		_Arch.encode_vcolor(0.76, 0.24, 0.0, _SUB_TRIM)
	)

	# 5. Four Corner Cyber-Corrupted Neural Server Spires (capped strictly at Y = 26.80m <= 29m!)
	var spire_coords: Array[Vector2] = _get_roof_spire_coords()
	var c_spire_cyber: Color = _Arch.encode_vcolor(0.88, 0.10, 0.94, _SUB_CYBER)
	for sp: Vector2 in spire_coords:
		# Pedestal base (Y = 21.40..22.50, strictly inside cornice ring)
		_add_aabb_box(st_dark_metal, sp.x - 1.30, sp.x + 1.30, 21.40, 22.50, sp.y - 1.30, sp.y + 1.30, c_metal_bot, c_metal_top)
		# Tapered cyber neural tower (Y = 22.50..25.60)
		_Arch.add_tapered_prism(
			st_cyber,
			Vector3(sp.x, 22.50, sp.y),
			Vector2(2.10, 2.10),
			Vector2(0.70, 0.70),
			3.10,
			c_spire_cyber,
			c_spire_cyber
		)
		# Bronze finial antenna mast (Y = 25.60..26.80 exact cap)
		_Arch.add_cylinder(
			st_bronze,
			Vector3(sp.x, 25.60, sp.y),
			0.32,
			0.08,
			1.20,
			14,
			true,
			true,
			c_bronze_bot,
			c_bronze_top
		)


# ==============================================================================
# 4. U-Shaped 2F Mezzanine Vault (Y = 6.00m), 11.31-Deg Ramp & Interior Columns
# ==============================================================================

static func _build_mezzanine_ramp_and_interior_columns(
	st_limestone: SurfaceTool,
	st_portico: SurfaceTool,
	st_trim: SurfaceTool,
	st_dark_metal: SurfaceTool,
	st_bronze: SurfaceTool,
	st_wood: SurfaceTool,
	st_emissive: SurfaceTool
) -> void:
	var c_slab_bot: Color = _Arch.encode_vcolor(0.62, 0.24, 0.0, _SUB_LIMESTONE)
	var c_slab_top: Color = _Arch.encode_vcolor(0.95, 0.08, 0.0, _SUB_LIMESTONE)
	var c_port_bot: Color = _Arch.encode_vcolor(0.76, 0.20, 0.0, _SUB_PORTICO)
	var c_port_top: Color = _Arch.encode_vcolor(0.98, 0.08, 0.0, _SUB_PORTICO)
	var c_trim_bot: Color = _Arch.encode_vcolor(0.74, 0.20, 0.0, _SUB_TRIM)
	var c_trim_top: Color = _Arch.encode_vcolor(0.96, 0.08, 0.0, _SUB_TRIM)
	var c_metal_bot: Color = _Arch.encode_vcolor(0.54, 0.20, 0.0, _SUB_METAL)
	var c_metal_top: Color = _Arch.encode_vcolor(0.86, 0.10, 0.0, _SUB_METAL)
	var c_bronze_bot: Color = _Arch.encode_vcolor(0.76, 0.16, 0.0, _SUB_BRONZE)
	var c_bronze_top: Color = _Arch.encode_vcolor(1.00, 0.05, 0.0, _SUB_BRONZE)
	var c_wood_bot: Color = _Arch.encode_vcolor(0.68, 0.20, 0.0, _SUB_WOOD)
	var c_wood_top: Color = _Arch.encode_vcolor(0.92, 0.08, 0.0, _SUB_WOOD)
	var c_glow: Color = _Arch.encode_vcolor(1.00, 0.00, 0.0, _SUB_WINDOW)

	# 1. U-Shaped 2F Mezzanine Vault Slabs (exact walking surface Y = 6.00m, slab Y = 5.60..6.00)
	# Strictly 3 disjoint slabs leaving Central Reading Rotunda (X in [-22,+9.4], Z in [-17.5,+24.5]) hollow!
	_add_aabb_box(st_limestone, -22.00, 28.00, 5.60, 6.00, -37.00, -17.50, c_slab_bot, c_slab_top)
	_add_aabb_box(st_limestone, 13.50, 28.00, 5.60, 6.00, -17.50, 24.50, c_slab_bot, c_slab_top)
	_add_aabb_box(st_limestone, -22.00, 28.00, 5.60, 6.00, 24.50, 37.00, c_slab_bot, c_slab_top)

	# Recessed Warm Emissive Soffit Light Strips along Mezzanine lip (Y = 5.52..5.60, strictly clear of columns & relays)
	_add_aabb_box(st_emissive, -20.50, 8.50, 5.52, 5.60, -17.76, -17.56, c_glow, c_glow)
	_add_aabb_box(st_emissive, 13.56, 13.76, 5.52, 5.60, -16.50, 23.50, c_glow, c_glow)
	_add_aabb_box(st_emissive, -20.50, 12.50, 5.52, 5.60, 24.56, 24.76, c_glow, c_glow)

	# 2. 2F Mezzanine Protective Balustrades (Y = 6.00..7.10), leaving X in [+9.40, +13.40] at Z = -17.50 100% OPEN!
	# North-West Balustrade (X in [-21.96, +9.38], Z in [-17.73, -17.57])
	_add_aabb_box(st_trim, -21.96, 9.38, 6.00, 6.24, -17.73, -17.57, c_trim_bot, c_trim_top)
	_add_aabb_box(st_wood, -21.96, 9.38, 7.00, 7.10, -17.75, -17.55, c_wood_bot, c_wood_top)
	for bi: int in range(32):
		var bx: float = -21.40 + float(bi) * 0.98
		if bx <= 9.10:
			_add_aabb_box(st_dark_metal, bx - 0.03, bx + 0.03, 6.24, 7.00, -17.68, -17.62, c_metal_bot, c_metal_top)

	# East Balustrade (X in [+13.57, +13.73], Z in [-17.48, +24.55])
	_add_aabb_box(st_trim, 13.57, 13.73, 6.00, 6.24, -17.48, 24.55, c_trim_bot, c_trim_top)
	_add_aabb_box(st_wood, 13.55, 13.75, 7.00, 7.10, -17.48, 24.55, c_wood_bot, c_wood_top)
	for bi: int in range(42):
		var bz: float = -16.90 + float(bi) * 1.00
		if bz <= 24.10:
			_add_aabb_box(st_dark_metal, 13.62, 13.68, 6.24, 7.00, bz - 0.03, bz + 0.03, c_metal_bot, c_metal_top)

	# South Balustrade (X in [-21.96, +13.55], Z in [+24.57, +24.73])
	_add_aabb_box(st_trim, -21.96, 13.55, 6.00, 6.24, 24.57, 24.73, c_trim_bot, c_trim_top)
	_add_aabb_box(st_wood, -21.96, 13.55, 7.00, 7.10, 24.55, 24.75, c_wood_bot, c_wood_top)
	for bi: int in range(36):
		var bx: float = -21.40 + float(bi) * 0.98
		if bx <= 13.20:
			_add_aabb_box(st_dark_metal, bx - 0.03, bx + 0.03, 6.24, 7.00, 24.62, 24.68, c_metal_bot, c_metal_top)

	# 3. 11.31-Degree Spin-Scooter Sloped Ramp (Y = 0.00m at Z=+12.50 -> Y = 6.00m at Z=-17.50)
	# X in [+9.40, +13.40] (0.10m clear of Mezz_East X=+13.50), thickness 0.34m (tucks cleanly inside Y >= -0.35m!)
	var b_ramp: Basis = _ramp_basis()
	var hyp: float = _ramp_hypotenuse()
	_Arch.add_box(
		st_limestone,
		_ramp_center(),
		Vector3(_RAMP_WIDTH, _RAMP_THICK, hyp),
		c_slab_bot,
		c_slab_top,
		1.0,
		b_ramp
	)
	# Ramp West & East Protective Guardrails (inset 1cm inside ramp edges X=+9.40/+13.40 -> 3.70m clear width, zero Z-fighting)
	_Arch.add_box(
		st_dark_metal,
		_ramp_guardrail_center(-1.0),
		Vector3(0.14, 1.05, hyp),
		c_metal_bot,
		c_metal_top,
		1.0,
		b_ramp
	)
	_Arch.add_box(
		st_dark_metal,
		_ramp_guardrail_center(1.0),
		Vector3(0.14, 1.05, hyp),
		c_metal_bot,
		c_metal_top,
		1.0,
		b_ramp
	)
	# Ten Tight Stepped Under-Ramp Spandrel Blocks (0.06m..0.605m below ramp underside -> zero crouch-jump void)
	for sp_spec: Dictionary in _get_ramp_spandrel_specs():
		var x_in: float = float(sp_spec["x_inset"])
		var y_base: float = 0.00 if (int(sp_spec["idx"]) % 2 == 0) else -0.02
		_add_aabb_box(
			st_limestone,
			9.45 + x_in,
			13.35 - x_in,
			y_base,
			float(sp_spec["y_top"]),
			float(sp_spec["z0"]),
			float(sp_spec["z1"]),
			c_slab_bot,
			c_slab_top
		)

	# 4. 14 Interior Corinthian Columns (1F Y=0..5.60 + 2F Y=6.00..20.60, strictly clear of balustrades & promenades)
	var int_cols: Array[Vector2] = _get_interior_column_positions()
	for cp: Vector2 in int_cols:
		_Arch.add_fluted_column(
			st_portico,
			Vector3(cp.x, 0.00, cp.y),
			0.55,
			5.60,
			14,
			&"corinthian",
			c_port_bot,
			c_port_top
		)
		_Arch.add_fluted_column(
			st_portico,
			Vector3(cp.x, 6.00, cp.y),
			0.50,
			14.60,
			14,
			&"corinthian",
			c_port_bot,
			c_port_top
		)

	# 5. Physical Ceiling Acoustic Relay Mount Housings at Socket_AcousticRelay_0/1/2 soffit anchors
	var relay_pos: Array[Vector3] = [
		Vector3(-12.0, 5.30, -18.2),
		Vector3(14.2, 5.30, 2.0),
		Vector3(-10.0, 5.30, 25.2),
	]
	for rp: Vector3 in relay_pos:
		# Bronze ceiling bracket (Y = 5.42..5.60, flush under mezzanine soffit Y = 5.60)
		_add_aabb_box(st_bronze, rp.x - 0.35, rp.x + 0.35, 5.42, 5.60, rp.z - 0.35, rp.z + 0.35, c_bronze_bot, c_bronze_top)
		# Dark metal acoustic sensor pod (Y = 5.18..5.42)
		_add_aabb_box(st_dark_metal, rp.x - 0.24, rp.x + 0.24, 5.18, 5.42, rp.z - 0.24, rp.z + 0.24, c_metal_bot, c_metal_top)


static func _get_interior_column_positions() -> Array[Vector2]:
	# Positioned 9.4cm clear of balustrade edges & strictly beneath solid roof slabs (never inside skylight!)
	# Strictly outside EW promenade (Z in [-4.5,+4.5]), NS promenade (X in [-5.5,+5.5]), ramp, and HATCH_WALC alcove.
	return [
		# East Mezzanine Rim (6 columns at X = +14.55)
		Vector2(14.55, -16.50),
		Vector2(14.55, -8.50),
		Vector2(14.55, -0.50),
		Vector2(14.55, 7.50),
		Vector2(14.55, 15.50),
		Vector2(14.55, 23.50),
		# North Mezzanine Rim (4 columns at Z = -18.55, clear of ramp entry X in [9.4, 13.4])
		Vector2(-16.00, -18.55),
		Vector2(-7.50, -18.55),
		Vector2(1.00, -18.55),
		Vector2(8.20, -18.55),
		# South Mezzanine Rim (4 columns at Z = +25.55, clear of South doorway & t3_12 runway X in [-5.5, +5.5])
		Vector2(-16.00, 25.55),
		Vector2(-7.50, 25.55),
		Vector2(7.50, 25.55),
		Vector2(14.55, 25.55),
	]


# ==============================================================================
# 5. Interior Study Desks, SW Library Stacks & 2F East Neural Server Archive Vault
# ==============================================================================

static func _emit_reading_table_with_lamp(
	st_dark_metal: SurfaceTool,
	st_bronze: SurfaceTool,
	st_wood: SurfaceTool,
	st_window_lit: SurfaceTool,
	cx: float,
	floor_y: float,
	cz: float
) -> void:
	var c_wood_bot: Color = _Arch.encode_vcolor(0.68, 0.18, 0.0, _SUB_WOOD)
	var c_wood_top: Color = _Arch.encode_vcolor(0.94, 0.06, 0.0, _SUB_WOOD)
	var c_metal: Color = _Arch.encode_vcolor(0.56, 0.22, 0.0, _SUB_METAL)
	var c_bronze: Color = _Arch.encode_vcolor(0.86, 0.10, 0.0, _SUB_BRONZE)
	var c_lamp: Color = _Arch.encode_vcolor(1.00, 0.00, 0.0, _SUB_WINDOW)

	# Oak tabletop (3.20m x 1.40m, Y = floor_y + 0.72..0.80)
	_add_aabb_box(st_wood, cx - 1.60, cx + 1.60, floor_y + 0.72, floor_y + 0.80, cz - 0.70, cz + 0.70, c_wood_bot, c_wood_top)
	# Four sturdy metal legs (Y = floor_y..floor_y + 0.72)
	for lx: float in [-1.42, 1.42]:
		for lz: float in [-0.56, 0.56]:
			_add_aabb_box(
				st_dark_metal,
				cx + lx - 0.05,
				cx + lx + 0.05,
				floor_y,
				floor_y + 0.72,
				cz + lz - 0.05,
				cz + lz + 0.05,
				c_metal,
				c_metal
			)
	# Iconic Purdue Library Banker's Lamp centered on oak table
	_add_aabb_box(st_bronze, cx - 0.12, cx + 0.12, floor_y + 0.80, floor_y + 0.86, cz - 0.10, cz + 0.10, c_bronze, c_bronze)
	_add_aabb_box(st_bronze, cx - 0.04, cx + 0.04, floor_y + 0.86, floor_y + 1.12, cz - 0.04, cz + 0.04, c_bronze, c_bronze)
	_add_aabb_box(st_window_lit, cx - 0.24, cx + 0.24, floor_y + 1.12, floor_y + 1.24, cz - 0.12, cz + 0.12, c_lamp, c_lamp)


static func _build_interior_furniture_and_vault(
	st_dark_metal: SurfaceTool,
	st_bronze: SurfaceTool,
	st_wood: SurfaceTool,
	st_window_lit: SurfaceTool,
	st_cyber: SurfaceTool,
	st_holo: SurfaceTool
) -> void:
	var c_metal_bot: Color = _Arch.encode_vcolor(0.56, 0.22, 0.0, _SUB_METAL)
	var c_metal_top: Color = _Arch.encode_vcolor(0.86, 0.10, 0.0, _SUB_METAL)
	var c_wood_bot: Color = _Arch.encode_vcolor(0.68, 0.18, 0.0, _SUB_WOOD)
	var c_wood_top: Color = _Arch.encode_vcolor(0.92, 0.08, 0.0, _SUB_WOOD)
	var c_cyber: Color = _Arch.encode_vcolor(0.88, 0.10, 0.92, _SUB_CYBER)
	var c_holo: Color = _Arch.encode_vcolor(0.95, 0.05, 0.80, _SUB_WINDOW)

	# 1. NW 1F Reading Alcove (4 oak tables w/ banker's lamps, >= 2.8m aisles, clear of promenades)
	var desks_1f: Array[Vector2] = [
		Vector2(-16.0, -13.0),
		Vector2(-10.0, -13.0),
		Vector2(-16.0, -8.5),
		Vector2(-10.0, -8.5),
	]
	for d: Vector2 in desks_1f:
		_emit_reading_table_with_lamp(st_dark_metal, st_bronze, st_wood, st_window_lit, d.x, 0.00, d.y)

	# 2. SW 1F Basement Library Stacks (X in [-20.2, -15.0], strictly >= 5.0m West of Socket_Hatch_WALC (-10,0,+15)!)
	var stack_zs: Array[float] = [9.50, 15.00, 20.50]
	for sz: float in stack_zs:
		# Outer dark metal end-frames
		_add_aabb_box(st_dark_metal, -20.20, -20.06, 0.00, 2.60, sz - 0.45, sz + 0.45, c_metal_bot, c_metal_top)
		_add_aabb_box(st_dark_metal, -15.14, -15.00, 0.00, 2.60, sz - 0.45, sz + 0.45, c_metal_bot, c_metal_top)
		# Oak bookstack shelves (5 tiers)
		for tier: int in range(5):
			var sy: float = 0.14 + float(tier) * 0.58
			_add_aabb_box(st_wood, -20.06, -15.14, sy, sy + 0.08, sz - 0.42, sz + 0.42, c_wood_bot, c_wood_top)
		# Central book-spine divider core
		_add_aabb_box(st_wood, -20.04, -15.16, 0.22, 2.46, sz - 0.16, sz + 0.16, c_wood_bot, c_wood_top)

	# 3. 2F North Reading Room Oak Study Tables (Y = 6.00m, Socket_Log_BS01 at (-8, 6.0, -25) clear beside table!)
	var desks_2f: Array[Vector2] = [
		Vector2(-14.0, -29.0),
		Vector2(-14.0, -24.0),
		Vector2(-4.0, -29.0),
		Vector2(-4.0, -24.0),
	]
	for d: Vector2 in desks_2f:
		_emit_reading_table_with_lamp(st_dark_metal, st_bronze, st_wood, st_window_lit, d.x, 6.00, d.y)

	# 4. 2F East Neural Server Archive Vault Racks (Y = 6.00..9.20m, framing Socket_WeightTerminal (+21, 6, 0))
	var rack_xs: Array[float] = [18.20, 24.80]
	var rack_zs: Array[float] = [-10.00, -5.50, 5.50, 10.00]
	for rx: float in rack_xs:
		for rz: float in rack_zs:
			# Armored server rack chassis
			_add_aabb_box(st_dark_metal, rx - 0.60, rx + 0.60, 6.00, 9.20, rz - 1.40, rz + 1.40, c_metal_bot, c_metal_top)
			# Cyber-corrupted glowing neural panels on aisle-facing side
			var face_x0: float = (rx + 0.60) if rx < 21.0 else (rx - 0.68)
			var face_x1: float = (rx + 0.68) if rx < 21.0 else (rx - 0.60)
			_add_aabb_box(st_cyber, face_x0, face_x1, 6.24, 9.00, rz - 1.24, rz + 1.24, c_cyber, c_cyber)
			# Hologram cyan telemetry strip proud of cyber panel
			var holo_x0: float = (rx + 0.70) if rx < 21.0 else (rx - 0.76)
			var holo_x1: float = (rx + 0.76) if rx < 21.0 else (rx - 0.70)
			_add_aabb_box(st_holo, holo_x0, holo_x1, 7.20, 8.60, rz - 0.40, rz + 0.40, c_holo, c_holo)

	# Alignment Weight Server Vault Console Pedestal right behind Socket_WeightTerminal (+21.0, 6.0, 0.0)
	_add_aabb_box(st_dark_metal, 21.80, 23.00, 6.00, 7.15, -1.20, 1.20, c_metal_bot, c_metal_top)
	_add_aabb_box(st_cyber, 21.74, 21.80, 6.15, 7.05, -1.05, 1.05, c_cyber, c_cyber)
	_add_aabb_box(st_holo, 22.10, 22.20, 7.20, 8.35, -0.95, 0.95, c_holo, c_holo)


# ==============================================================================
# 6. Five Facade-Centered Single-Quad Transparent Glass Curtain Wall Nodes
# ==============================================================================

static func _get_or_build_glass_meshes() -> Dictionary:
	if _cached_glass_meshes.size() == 5:
		return _cached_glass_meshes

	var mat_glass: StandardMaterial3D = _Materials.get_glass_atrium(true)
	var c_glass: Color = _Arch.encode_vcolor(0.95, 0.08, 0.0, _SUB_WINDOW)

	# 1. Glass_West (centered at (-22.50, 11.0, 0.0); 100% open West doorway Z in [-3,+3], Y in [0,4.6]!)
	var st_w: SurfaceTool = _Arch.begin_surface()
	# North bay Z in [-21.98, -3.02], Y in [0.92, 20.58] -> local y in [-10.08, +9.58]
	_emit_glass_quad(
		st_w,
		Vector3(0.0, -10.08, -21.98), Vector3(0.0, -10.08, -3.02),
		Vector3(0.0, 9.58, -3.02), Vector3(0.0, 9.58, -21.98),
		18.96, 19.66, c_glass
	)
	# Upper doorway transom Z in [-2.98, +2.98], Y in [5.42, 20.58] -> local y in [-5.58, +9.58]
	_emit_glass_quad(
		st_w,
		Vector3(0.0, -5.58, -2.98), Vector3(0.0, -5.58, 2.98),
		Vector3(0.0, 9.58, 2.98), Vector3(0.0, 9.58, -2.98),
		5.96, 15.16, c_glass
	)
	# South bay Z in [+3.02, +21.98], Y in [0.92, 20.58]
	_emit_glass_quad(
		st_w,
		Vector3(0.0, -10.08, 3.02), Vector3(0.0, -10.08, 21.98),
		Vector3(0.0, 9.58, 21.98), Vector3(0.0, 9.58, 3.02),
		18.96, 19.66, c_glass
	)
	_cached_glass_meshes["Glass_West"] = _Arch.commit_surface(st_w, mat_glass, null, false)

	# 2. Glass_East (centered at (+28.50, 11.0, 0.0))
	var st_e: SurfaceTool = _Arch.begin_surface()
	_emit_glass_quad(
		st_e,
		Vector3(0.0, -10.08, 21.98), Vector3(0.0, -10.08, -21.98),
		Vector3(0.0, 9.58, -21.98), Vector3(0.0, 9.58, 21.98),
		43.96, 19.66, c_glass
	)
	_cached_glass_meshes["Glass_East"] = _Arch.commit_surface(st_e, mat_glass, null, false)

	# 3. Glass_North (centered at (+2.00, 11.0, -37.50); world X in [-11.98, +15.98] -> local x in [-13.98, +13.98])
	var st_n: SurfaceTool = _Arch.begin_surface()
	_emit_glass_quad(
		st_n,
		Vector3(13.98, -10.08, 0.0), Vector3(-13.98, -10.08, 0.0),
		Vector3(-13.98, 9.58, 0.0), Vector3(13.98, 9.58, 0.0),
		27.96, 19.66, c_glass
	)
	_cached_glass_meshes["Glass_North"] = _Arch.commit_surface(st_n, mat_glass, null, false)

	# 4. Glass_South (centered at (+1.00, 11.0, +37.50); 100% open South doorway X in [-2.7,+2.7], Y in [0,4.4]!)
	var st_s: SurfaceTool = _Arch.begin_surface()
	# West bay world X in [-13.98, -2.72] -> local x in [-14.98, -3.72]
	_emit_glass_quad(
		st_s,
		Vector3(-14.98, -10.08, 0.0), Vector3(-3.72, -10.08, 0.0),
		Vector3(-3.72, 9.58, 0.0), Vector3(-14.98, 9.58, 0.0),
		11.26, 19.66, c_glass
	)
	# Upper doorway transom world X in [-2.68, +2.68] -> local x in [-3.68, +1.68], Y in [5.22, 20.58] -> local y [-5.78, +9.58]
	_emit_glass_quad(
		st_s,
		Vector3(-3.68, -5.78, 0.0), Vector3(1.68, -5.78, 0.0),
		Vector3(1.68, 9.58, 0.0), Vector3(-3.68, 9.58, 0.0),
		5.36, 15.36, c_glass
	)
	# East bay world X in [+2.72, +15.98] -> local x in [+1.72, +14.98]
	_emit_glass_quad(
		st_s,
		Vector3(1.72, -10.08, 0.0), Vector3(14.98, -10.08, 0.0),
		Vector3(14.98, 9.58, 0.0), Vector3(1.72, 9.58, 0.0),
		13.26, 19.66, c_glass
	)
	_cached_glass_meshes["Glass_South"] = _Arch.commit_surface(st_s, mat_glass, null, false)

	# 5. Glass_Skylight (centered at (-5.00, 21.00, +3.50); world X in [-17.98, +7.98], Z in [-13.98, +20.98])
	var st_sky: SurfaceTool = _Arch.begin_surface()
	_emit_glass_quad(
		st_sky,
		Vector3(-12.98, 0.0, 17.48), Vector3(12.98, 0.0, 17.48),
		Vector3(12.98, 0.0, -17.48), Vector3(-12.98, 0.0, -17.48),
		25.96, 34.96, c_glass
	)
	_cached_glass_meshes["Glass_Skylight"] = _Arch.commit_surface(st_sky, mat_glass, null, false)

	return _cached_glass_meshes


static func _attach_glass_curtain_walls(root: Node3D) -> void:
	var glass_meshes: Dictionary = _get_or_build_glass_meshes()
	var placements: Array[Dictionary] = [
		{"name": "Glass_West", "pos": Vector3(-22.50, 11.00, 0.00)},
		{"name": "Glass_East", "pos": Vector3(28.50, 11.00, 0.00)},
		{"name": "Glass_North", "pos": Vector3(2.00, 11.00, -37.50)},
		{"name": "Glass_South", "pos": Vector3(1.00, 11.00, 37.50)},
		{"name": "Glass_Skylight", "pos": Vector3(-5.00, 21.00, 3.50)},
	]
	for item: Dictionary in placements:
		var node_name: String = String(item["name"])
		var mesh: ArrayMesh = glass_meshes.get(node_name, null) as ArrayMesh
		var mi: MeshInstance3D = _Arch.create_mesh_instance(
			node_name,
			mesh,
			item["pos"] as Vector3,
			root
		)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# ==============================================================================
# 7. Separate Jolt WORLD_STATIC (0x01 / 0x00) Colliders (Hollow & Navigable!)
# ==============================================================================

static func _attach_colliders(root: Node3D) -> void:
	# 1. Unified Seamless Ground Floor Slab (exact walkable top Y = +0.025m matching visual plinth)
	_Arch.create_static_box_collider(
		"Col_Ground_Floor",
		Vector3(0.0, -0.1625, 0.0),
		Vector3(58.0, 0.375, 76.0),
		root
	)

	# 2. West Portico Flanking Stepped Stylobates (strictly outside central Z in [-3.75, +3.75] drive-in lane!)
	_Arch.create_static_box_collider("Col_Stylobate_North", Vector3(-25.80, 0.30, -12.875), Vector3(5.60, 0.60, 18.25), root)
	_Arch.create_static_box_collider("Col_Stylobate_South", Vector3(-25.80, 0.30, 12.875), Vector3(5.60, 0.60, 18.25), root)
	_Arch.create_static_box_collider("Col_PorticoStep1_N", Vector3(-28.90, 0.10, -12.875), Vector3(0.20, 0.20, 18.25), root)
	_Arch.create_static_box_collider("Col_PorticoStep1_S", Vector3(-28.90, 0.10, 12.875), Vector3(0.20, 0.20, 18.25), root)
	_Arch.create_static_box_collider("Col_PorticoStep2_N", Vector3(-28.70, 0.20, -12.875), Vector3(0.20, 0.40, 18.25), root)
	_Arch.create_static_box_collider("Col_PorticoStep2_S", Vector3(-28.70, 0.20, 12.875), Vector3(0.20, 0.40, 18.25), root)

	# 3. Six Exterior Corinthian Portico Columns + Overhead Entablature/Pediment
	var col_zs: Array[float] = [-18.50, -11.50, -4.80, 4.80, 11.50, 18.50]
	for i: int in range(col_zs.size()):
		_Arch.create_static_cylinder_collider(
			"Col_PorticoCol_%d" % i,
			Vector3(-27.20, 8.30, col_zs[i]),
			0.90,
			15.40,
			root
		)
	_Arch.create_static_box_collider("Col_PorticoEntablature", Vector3(-25.80, 19.40, 0.0), Vector3(5.60, 6.80, 43.00), root)

	# 4. Perimeter Walls with 100% OPEN West (6.0x4.6m) & South (5.4x4.4m) Entryways
	# West Wall (5 disjoint boxes leaving Z in [-3,+3], Y in [0, 4.6] open)
	_Arch.create_static_box_collider("Col_Wall_West_NorthCorner", Vector3(-22.50, 11.00, -30.00), Vector3(1.00, 22.00, 16.00), root)
	_Arch.create_static_box_collider("Col_Wall_West_NorthBay", Vector3(-22.50, 11.00, -12.50), Vector3(1.00, 22.00, 19.00), root)
	_Arch.create_static_box_collider("Col_Wall_West_DoorLintel", Vector3(-22.50, 13.30, 0.00), Vector3(1.00, 17.40, 6.00), root)
	_Arch.create_static_box_collider("Col_Wall_West_SouthBay", Vector3(-22.50, 11.00, 12.50), Vector3(1.00, 22.00, 19.00), root)
	_Arch.create_static_box_collider("Col_Wall_West_SouthCorner", Vector3(-22.50, 11.00, 30.00), Vector3(1.00, 22.00, 16.00), root)
	# Folded-open West interior metal door leaves (strictly outside 6.0m doorway Z in [-3.0, +3.0])
	_Arch.create_static_box_collider("Col_WestDoorLeaf_N", Vector3(-21.37, 2.28, -3.23), Vector3(1.14, 4.56, 0.30), root)
	_Arch.create_static_box_collider("Col_WestDoorLeaf_S", Vector3(-21.37, 2.28, 3.23), Vector3(1.14, 4.56, 0.30), root)

	# South Wall (3 disjoint boxes leaving X in [-2.7,+2.7], Y in [0, 4.4] open)
	_Arch.create_static_box_collider("Col_Wall_South_West", Vector3(-12.35, 11.00, 37.50), Vector3(19.30, 22.00, 1.00), root)
	_Arch.create_static_box_collider("Col_Wall_South_DoorLintel", Vector3(0.00, 13.20, 37.50), Vector3(5.40, 17.60, 1.00), root)
	_Arch.create_static_box_collider("Col_Wall_South_East", Vector3(15.35, 11.00, 37.50), Vector3(25.30, 22.00, 1.00), root)

	# East & North Perimeter Walls + Roof Structural Deck (20.6m clear 1F headroom) + Rooftop Superstructure
	_Arch.create_static_box_collider("Col_Wall_East", Vector3(28.50, 11.00, 0.00), Vector3(1.00, 22.00, 76.00), root)
	_Arch.create_static_box_collider("Col_Wall_North", Vector3(3.00, 11.00, -37.50), Vector3(50.00, 22.00, 1.00), root)
	_Arch.create_static_box_collider("Col_Roof_Deck", Vector3(3.00, 21.00, 0.00), Vector3(52.00, 0.80, 76.00), root)
	_Arch.create_static_box_collider("Col_RoofPenthouse", Vector3(3.00, 23.12, -27.00), Vector3(26.00, 3.44, 14.00), root)
	var spire_coords: Array[Vector2] = _get_roof_spire_coords()
	for sp_idx: int in range(spire_coords.size()):
		var sp: Vector2 = spire_coords[sp_idx]
		_Arch.create_static_box_collider("Col_RoofSpire_%d" % sp_idx, Vector3(sp.x, 24.10, sp.y), Vector3(2.60, 5.40, 2.60), root)

	# 5. U-Shaped 2F Mezzanine Vault Slabs (exact Y_top = 6.00m) + Balustrades (ramp entry 100% OPEN!)
	_Arch.create_static_box_collider("Col_Mezz_North", Vector3(3.00, 5.80, -27.25), Vector3(50.00, 0.40, 19.50), root)
	_Arch.create_static_box_collider("Col_Mezz_East", Vector3(20.75, 5.80, 3.50), Vector3(14.50, 0.40, 42.00), root)
	_Arch.create_static_box_collider("Col_Mezz_South", Vector3(3.00, 5.80, 30.75), Vector3(50.00, 0.40, 12.50), root)
	_Arch.create_static_box_collider("Col_Balustrade_NorthW", Vector3(-6.29, 6.55, -17.65), Vector3(31.34, 1.10, 0.16), root)
	_Arch.create_static_box_collider("Col_Balustrade_East", Vector3(13.65, 6.55, 3.535), Vector3(0.16, 1.10, 42.03), root)
	_Arch.create_static_box_collider("Col_Balustrade_South", Vector3(-4.205, 6.55, 24.65), Vector3(35.51, 1.10, 0.16), root)

	# 6. 11.31-Degree Sloped Ramp (0.34m thick, 0.000mm flush seams at Y=0.0 and Y=6.0) + Dual Guardrails + 10 Tight Spandrels
	var b_ramp: Basis = _ramp_basis()
	var hyp: float = _ramp_hypotenuse()
	_Arch.create_static_box_collider(
		"Col_Ramp_Deck",
		_ramp_center(),
		Vector3(_RAMP_WIDTH, _RAMP_THICK, hyp),
		root,
		b_ramp
	)
	_Arch.create_static_box_collider(
		"Col_Ramp_Guardrail_W",
		_ramp_guardrail_center(-1.0),
		Vector3(0.14, 1.05, hyp),
		root,
		b_ramp
	)
	_Arch.create_static_box_collider(
		"Col_Ramp_Guardrail_E",
		_ramp_guardrail_center(1.0),
		Vector3(0.14, 1.05, hyp),
		root,
		b_ramp
	)
	for sp_spec: Dictionary in _get_ramp_spandrel_specs():
		var z0: float = float(sp_spec["z0"])
		var z1: float = float(sp_spec["z1"])
		var y_top: float = float(sp_spec["y_top"])
		_Arch.create_static_box_collider(
			"Col_Ramp_Spandrel_%d" % int(sp_spec["idx"]),
			Vector3(11.40, 0.5 * y_top, 0.5 * (z0 + z1)),
			Vector3(3.90, y_top, z1 - z0),
			root
		)

	# 7. 14 Interior Rim Columns (1F + 2F vertical cylinder colliders, clear of promenades & hatch)
	var int_cols: Array[Vector2] = _get_interior_column_positions()
	for idx: int in range(int_cols.size()):
		var cp: Vector2 = int_cols[idx]
		_Arch.create_static_cylinder_collider("Col_IntCol_1F_%d" % idx, Vector3(cp.x, 2.80, cp.y), 0.58, 5.60, root)
		_Arch.create_static_cylinder_collider("Col_IntCol_2F_%d" % idx, Vector3(cp.x, 13.30, cp.y), 0.54, 14.60, root)

	# 8. Interior Furniture & 2F Server Vault Colliders (strictly outside promenades & HATCH_WALC 6x6m alcove!)
	var desks_1f: Array[Vector2] = [Vector2(-16.0, -13.0), Vector2(-10.0, -13.0), Vector2(-16.0, -8.5), Vector2(-10.0, -8.5)]
	for idx: int in range(desks_1f.size()):
		var d: Vector2 = desks_1f[idx]
		_Arch.create_static_box_collider("Col_Desk_1F_%d" % idx, Vector3(d.x, 0.40, d.y), Vector3(3.20, 0.80, 1.40), root)

	var stack_zs: Array[float] = [9.50, 15.00, 20.50]
	for idx: int in range(stack_zs.size()):
		_Arch.create_static_box_collider("Col_Stack_SW_%d" % idx, Vector3(-17.60, 1.30, stack_zs[idx]), Vector3(5.20, 2.60, 0.90), root)

	var desks_2f: Array[Vector2] = [Vector2(-14.0, -29.0), Vector2(-14.0, -24.0), Vector2(-4.0, -29.0), Vector2(-4.0, -24.0)]
	for idx: int in range(desks_2f.size()):
		var d: Vector2 = desks_2f[idx]
		_Arch.create_static_box_collider("Col_Desk_2F_%d" % idx, Vector3(d.x, 6.40, d.y), Vector3(3.20, 0.80, 1.40), root)

	var rack_idx: int = 0
	for rx: float in [18.20, 24.80]:
		for rz: float in [-10.00, -5.50, 5.50, 10.00]:
			_Arch.create_static_box_collider("Col_Rack_Vault_%d" % rack_idx, Vector3(rx, 7.60, rz), Vector3(1.36, 3.20, 2.80), root)
			rack_idx += 1
	_Arch.create_static_box_collider("Col_WeightConsole", Vector3(22.40, 6.575, 0.00), Vector3(1.26, 1.15, 2.40), root)

	# Enforce PhysicsLayers WORLD_STATIC (0x01 / 0x00) across all attached colliders
	for child: Node in root.get_children():
		if child is CollisionObject3D:
			_PhysicsLayers.configure_static(child as CollisionObject3D)


# ==============================================================================
# 8. Standardized Sockets (All 9 Required + 3 Navigation/Beacon Sockets) & Lights
# ==============================================================================

static func _attach_sockets(root: Node3D) -> void:
	_Arch.add_socket(root, "Socket_MainEntrance_West", Vector3(-22.5, 0.0, 0.0), Vector3(0.0, 90.0, 0.0))
	_Arch.add_socket(root, "Socket_SideEntrance_South", Vector3(0.0, 0.0, 37.5), Vector3(0.0, 180.0, 0.0))
	_Arch.add_socket(root, "Socket_AcousticRelay_0", Vector3(-12.0, 5.3, -18.2), Vector3.ZERO)
	_Arch.add_socket(root, "Socket_AcousticRelay_1", Vector3(14.2, 5.3, 2.0), Vector3(0.0, 90.0, 0.0))
	_Arch.add_socket(root, "Socket_AcousticRelay_2", Vector3(-10.0, 5.3, 25.2), Vector3(0.0, 180.0, 0.0))
	_Arch.add_socket(root, "Socket_WeightTerminal", Vector3(21.0, 6.0, 0.0), Vector3(0.0, 90.0, 0.0))
	_Arch.add_socket(root, "Socket_Hatch_WALC", Vector3(-10.0, 0.0, 15.0), Vector3.ZERO)
	_Arch.add_socket(root, "Socket_Log_BS01", Vector3(-8.0, 6.0, -25.0), Vector3.ZERO)
	_Arch.add_socket(root, "Socket_M03Corona", Vector3(-28.0, 0.0, 0.0), Vector3(0.0, 90.0, 0.0))
	_Arch.add_socket(root, "Socket_RampBottom", Vector3(11.4, 0.0, 12.5), Vector3.ZERO)
	_Arch.add_socket(root, "Socket_RampTop", Vector3(11.4, 6.0, -17.5), Vector3.ZERO)
	_Arch.add_socket(root, "Socket_RoofBeacon", Vector3(0.0, 26.80, 0.0), Vector3.ZERO)


static func _attach_lights(root: Node3D) -> void:
	var light_specs: Array[Dictionary] = [
		{
			"name": "RotundaAtriumLight",
			"pos": Vector3(0.0, 14.0, 0.0),
			"color": Color(1.0, 0.86, 0.58, 1.0),
			"energy": 2.6,
			"range": 38.0,
		},
		{
			"name": "VaultArchiveLight",
			"pos": Vector3(21.0, 11.5, 0.0),
			"color": Color(0.28, 0.88, 1.0, 1.0),
			"energy": 2.2,
			"range": 26.0,
		},
		{
			"name": "PorticoWashLight",
			"pos": Vector3(-25.5, 11.0, 0.0),
			"color": Color(1.0, 0.82, 0.48, 1.0),
			"energy": 2.4,
			"range": 28.0,
		},
		{
			"name": "NorthReadingRoomLight",
			"pos": Vector3(-6.0, 11.0, -25.0),
			"color": Color(1.0, 0.84, 0.52, 1.0),
			"energy": 2.0,
			"range": 28.0,
		},
	]
	for spec: Dictionary in light_specs:
		var light := OmniLight3D.new()
		light.name = String(spec["name"])
		light.position = spec["pos"] as Vector3
		light.light_color = spec["color"] as Color
		light.light_energy = float(spec["energy"])
		light.omni_range = float(spec["range"])
		light.omni_attenuation = 1.35
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = 90.0
		light.distance_fade_length = 30.0
		root.add_child(light)
