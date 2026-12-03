class_name BellTowerBuilder
extends RefCounted
## Procedural Hero Landmark Builder — 49m Neo-Gothic Purdue Bell Tower,
## 52m Panopticon Singularity Eye Crown, Custom-UV Dual-Aperture Volumetric
## Searchlight Beacon, 90x90m Wet-Asphalt Boss Plaza & 4 Ceramic Resonance
## Couplers at (+-28, 0, +-28).
##
## Canonical World Position: (0.0, 0.0, 0.0) (SchemasScript.POS_BELL_TOWER).
## All procedural masonry/trim surfaces use ArchPrimitives (Godot 4 CW outward
## winding, 4-channel vertex colors R=AO, G=Weather, B=Corruption, A=SubID < 0.99)
## and Jolt WORLD_STATIC (0x01 / 0x00) orthonormal colliders.

const ArchPrimitivesScript := preload("res://procgen/ArchPrimitives.gd")
const MaterialLibraryScript := preload("res://materials/MaterialLibrary.gd")
const PhysicsLayersScript := preload("res://core/PhysicsLayers.gd")
const SchemasScript := preload("res://core/Schemas.gd")

const WORLD_POSITION: Vector3 = Vector3(0.0, 0.0, 0.0)
const PANOPTICON_EYE_POS: Vector3 = Vector3(0.0, 52.0, 0.0)
const PLAZA_TOP_Y: float = 0.025
const PLAZA_HALF_EXTENT: float = 45.0

# Volumetric Panopticon searchlight frustum cone constants
const BEAM_START_Z: float = -0.85
const BEAM_LENGTH: float = 120.0
const BEAM_APEX_RADIUS: float = 0.60
const BEAM_FAR_RADIUS: float = 17.5
const BEAM_PITCH_DEG: float = -17.0
const BEAM_INITIAL_YAW_DEG: float = -125.0
const BEAM_RADIAL_SEGS: int = 32
const BEAM_AXIAL_RINGS: int = 6


static func build_bell_tower() -> Node3D:
	return build()


static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "BellTower"
	root.position = SchemasScript.POS_BELL_TOWER

	# SurfaceTools for shared tower shaft & architectural meshes (NOT excluded from shaft_bb)
	var st_brick: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_stone: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_clock: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_bells: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cyber: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_eye_core: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_eye_iris: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# SurfaceTools for 90x90m boss plaza meshes (names contain "Plaza" for shaft_bb filter)
	var st_plaza_asphalt: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_plaza_stone: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_plaza_bronze: SurfaceTool = ArchPrimitivesScript.begin_surface()

	var crown_glb: Node3D = _try_instantiate_glb(&"hero_bell_tower_crown")
	var build_upper_visuals: bool = (crown_glb == null)

	# Build architectural tiers bottom-to-top with strict non-coplanar clearances
	_build_boss_plaza(st_plaza_asphalt, st_plaza_stone, st_plaza_bronze, root)
	_build_vaulted_base(st_brick, st_stone, st_metal, st_bells, root)
	_build_mid_shaft(st_brick, st_stone, st_metal, st_cyber, root)
	_build_clock_tier(st_brick, st_stone, st_clock, st_metal, root, build_upper_visuals)
	_build_gothic_belfry(st_brick, st_stone, st_bells, st_metal, root, build_upper_visuals)
	_build_spire_crown_and_eye(st_stone, st_metal, st_cyber, st_eye_core, st_eye_iris, root, build_upper_visuals)

	# Commit tower shaft meshes (guard surface_count > 0 so suppressed tiers never create 0-surface MeshInstance3Ds)
	var brick_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_brick, MaterialLibraryScript.get_purdue_brick(&"bell_tower"), null, false
	)
	if brick_mesh != null and brick_mesh.get_surface_count() > 0:
		ArchPrimitivesScript.create_mesh_instance("TowerBrickShaftMesh", brick_mesh, Vector3.ZERO, root)

	var stone_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_stone, MaterialLibraryScript.get_indiana_limestone(&"trim"), null, false
	)
	if stone_mesh != null and stone_mesh.get_surface_count() > 0:
		ArchPrimitivesScript.create_mesh_instance("TowerLimestoneTrimMesh", stone_mesh, Vector3.ZERO, root)

	var clock_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_clock, MaterialLibraryScript.get_clock_face_glow(), null, true, 42.0
	)
	if clock_mesh != null and clock_mesh.get_surface_count() > 0:
		ArchPrimitivesScript.create_mesh_instance("TowerClockFacesMesh", clock_mesh, Vector3.ZERO, root)

	var bells_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_bells, MaterialLibraryScript.get_bronze_gold_metal(), null, true, 42.0
	)
	if bells_mesh != null and bells_mesh.get_surface_count() > 0:
		ArchPrimitivesScript.create_mesh_instance("TowerBelfryBellsMesh", bells_mesh, Vector3.ZERO, root)

	var metal_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_metal, MaterialLibraryScript.get_dark_metal(), null, false
	)
	if metal_mesh != null and metal_mesh.get_surface_count() > 0:
		ArchPrimitivesScript.create_mesh_instance("TowerMetalDetailsMesh", metal_mesh, Vector3.ZERO, root)

	var cyber_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_cyber, MaterialLibraryScript.get_cyber_corruption(0.92, 8.5), null, false
	)
	if cyber_mesh != null and cyber_mesh.get_surface_count() > 0:
		ArchPrimitivesScript.create_mesh_instance("TowerCyberConduitMesh", cyber_mesh, Vector3.ZERO, root)

	var eye_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_eye_core, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.18, 0.10, 1.0), 9.5), null, true, 65.0
	)
	eye_mesh = ArchPrimitivesScript.commit_surface(
		st_eye_iris, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.78, 0.18, 1.0), 7.5), eye_mesh, true, 45.0
	)
	if eye_mesh != null and eye_mesh.get_surface_count() > 0:
		ArchPrimitivesScript.create_mesh_instance("TowerPanopticonEyeMesh", eye_mesh, Vector3.ZERO, root)

	if crown_glb != null:
		crown_glb.name = "TowerCrownHeroVisual"
		crown_glb.position = Vector3(0.0, 33.40, 0.0)
		crown_glb.rotation_degrees = Vector3.ZERO
		crown_glb.scale = Vector3.ONE
		_sanitize_tower_crown_glb(crown_glb)
		root.add_child(crown_glb)

	# Commit 90x90m boss plaza meshes (all names contain "Plaza")
	var plaza_asphalt_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_plaza_asphalt, MaterialLibraryScript.get_wet_asphalt(false, 2.0, 0.68), null, false
	)
	if plaza_asphalt_mesh != null and plaza_asphalt_mesh.get_surface_count() > 0:
		ArchPrimitivesScript.create_mesh_instance("BossPlazaSurface", plaza_asphalt_mesh, Vector3.ZERO, root)

	var plaza_stone_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_plaza_stone, MaterialLibraryScript.get_indiana_limestone(&"default"), null, false
	)
	if plaza_stone_mesh != null and plaza_stone_mesh.get_surface_count() > 0:
		ArchPrimitivesScript.create_mesh_instance("PlazaPerimeterLimestone", plaza_stone_mesh, Vector3.ZERO, root)

	var plaza_bronze_mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_plaza_bronze, MaterialLibraryScript.get_bronze_gold_metal(), null, false
	)
	if plaza_bronze_mesh != null and plaza_bronze_mesh.get_surface_count() > 0:
		ArchPrimitivesScript.create_mesh_instance("PlazaBronzeCompass", plaza_bronze_mesh, Vector3.ZERO, root)

	# Build 4 Ceramic Resonance Couplers directly under BellTower as Socket_Coupler_0..3
	_build_resonance_couplers(root)

	# Build Panopticon Eye socket, rotatable beam pivot, and dual-aperture custom-UV cones
	_build_panopticon_beam_rig(root)

	# Standardized gameplay & mission sockets
	ArchPrimitivesScript.add_socket(root, "Socket_UnderArchTrigger", Vector3(0.0, 2.0, 0.0))
	ArchPrimitivesScript.add_socket(root, "Socket_M06Corona", SchemasScript.POS_HELLO_WALK_START)
	ArchPrimitivesScript.add_socket(root, "Socket_Log_BS10", Vector3(6.5, 0.8, 6.5))
	ArchPrimitivesScript.add_socket(root, "Socket_BossSpawn", Vector3(0.0, 0.0, 34.0))

	# 3 zero-shadow architectural OmniLight3D accents (1440p >= 110 FPS shadow budget)
	_build_accent_lights(root)

	return root


# ==============================================================================
# Tier 0: 90x90m Wet-Asphalt Boss Plaza, Medallion, Compass & Tactical Curbs
# ==============================================================================

static func _build_boss_plaza(
	st_asphalt: SurfaceTool,
	st_stone: SurfaceTool,
	st_bronze: SurfaceTool,
	root: Node3D
) -> void:
	var vc_plaza_edge: Color = ArchPrimitivesScript.encode_vcolor(0.76, 0.25, 0.0, 0.0)
	var vc_plaza_top: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.14, 0.0, 0.0)
	var vc_curb_bot: Color = ArchPrimitivesScript.encode_vcolor(0.68, 0.36, 0.0, 0.15)
	var vc_curb_top: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.12, 0.0, 0.15)
	var vc_bronze_bot: Color = ArchPrimitivesScript.encode_vcolor(0.78, 0.18, 0.0, 0.30)
	var vc_bronze_top: Color = ArchPrimitivesScript.encode_vcolor(1.00, 0.06, 0.0, 0.30)

	# Beveled 90.6 -> 90.0m wet-asphalt boss plaza slab (Y = -0.050 .. +0.025m)
	ArchPrimitivesScript.add_tapered_prism(
		st_asphalt,
		Vector3(0.0, -0.050, 0.0),
		Vector2(90.6, 90.6),
		Vector2(90.0, 90.0),
		0.075,
		vc_plaza_edge,
		vc_plaza_top,
		1.0
	)
	# Exact flush Jolt floor collider (top surface at Y = +0.025m)
	ArchPrimitivesScript.create_static_box_collider(
		"BossPlazaFloorCol",
		Vector3(0.0, -0.475, 0.0),
		Vector3(90.0, 1.00, 90.0),
		root
	)

	# Central under-tower octagonal Indiana limestone medallion (top Y = +0.045m, open bottom)
	ArchPrimitivesScript.add_cylinder(
		st_stone,
		Vector3(0.0, -0.015, 0.0),
		6.50,
		6.35,
		0.060,
		8,
		false,
		true,
		vc_curb_bot,
		vc_curb_top
	)

	# Disjoint bronze compass inlay (center boss + annular ring + 4 cardinal radial bars)
	ArchPrimitivesScript.add_cylinder(
		st_bronze,
		Vector3(0.0, 0.005, 0.0),
		0.68,
		0.62,
		0.057,
		8,
		false,
		true,
		vc_bronze_bot,
		vc_bronze_top
	)
	_add_open_bottom_annulus(
		st_bronze,
		Vector3.ZERO,
		1.45,
		1.85,
		0.005,
		0.058,
		24,
		vc_bronze_bot,
		vc_bronze_top
	)
	# 4 disjoint cardinal compass pointer bars starting cleanly outside ring (r in [1.90, 5.45]m)
	for dir_i: int in range(4):
		var bar_center: Vector3
		var bar_size: Vector3
		match dir_i:
			0:
				bar_center = Vector3(0.0, 0.0325, -3.675)
				bar_size = Vector3(0.26, 0.055, 3.55)
			1:
				bar_center = Vector3(0.0, 0.0325, 3.675)
				bar_size = Vector3(0.26, 0.055, 3.55)
			2:
				bar_center = Vector3(3.675, 0.0325, 0.0)
				bar_size = Vector3(3.55, 0.055, 0.26)
			_:
				bar_center = Vector3(-3.675, 0.0325, 0.0)
				bar_size = Vector3(3.55, 0.055, 0.26)
		ArchPrimitivesScript.add_box(st_bronze, bar_center, bar_size, vc_bronze_bot, vc_bronze_top)

	# Perimeter Indiana limestone curbs & waist-high cover walls leaving 16m-wide N/S/E/W vehicle approaches
	# 4 Corner stone piers (|X|, |Z| in [44.30, 45.10], Y in [-0.02, +1.12])
	var corner_idx: int = 0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var cpos := Vector3(sx * 44.70, 0.55, sz * 44.70)
			ArchPrimitivesScript.add_box(st_stone, cpos, Vector3(0.80, 1.14, 0.80), vc_curb_bot, vc_curb_top)
			ArchPrimitivesScript.add_box(
				st_stone,
				Vector3(sx * 44.70, 1.19, sz * 44.70),
				Vector3(0.92, 0.14, 0.92),
				vc_curb_bot,
				vc_curb_top
			)
			ArchPrimitivesScript.create_static_box_collider(
				"PlazaCornerPierCol_%d" % corner_idx,
				Vector3(sx * 44.70, 0.63, sz * 44.70),
				Vector3(0.92, 1.26, 0.92),
				root
			)
			corner_idx += 1

	# 8 half-edge curbs (|u| in [8.00, 44.30], |w| in [44.40, 45.00], Y in [-0.02, +0.18])
	# plus 16 waist-high tactical seating/cover walls (Y in [0.18, 0.83], width 0.44m < 0.60m curb)
	var wall_idx: int = 0
	var cover_spans: Array[Vector2] = [Vector2(13.0, 23.0), Vector2(28.0, 38.0)]
	for side_sign: float in [-1.0, 1.0]:
		for half_sign: float in [-1.0, 1.0]:
			var u_mid: float = half_sign * 26.15
			var curb_len: float = 36.30
			# N/S curb along X
			ArchPrimitivesScript.add_box(
				st_stone,
				Vector3(u_mid, 0.08, side_sign * 44.70),
				Vector3(curb_len, 0.20, 0.60),
				vc_curb_bot,
				vc_curb_top
			)
			# E/W curb along Z
			ArchPrimitivesScript.add_box(
				st_stone,
				Vector3(side_sign * 44.70, 0.08, u_mid),
				Vector3(0.60, 0.20, curb_len),
				vc_curb_bot,
				vc_curb_top
			)

			# Tactical seating/cover walls atop each half-edge curb
			for span: Vector2 in cover_spans:
				var seg_mid: float = half_sign * 0.5 * (span.x + span.y)
				var seg_len: float = span.y - span.x
				# N/S seating wall + cap
				var ns_pos := Vector3(seg_mid, 0.505, side_sign * 44.70)
				ArchPrimitivesScript.add_box(st_stone, ns_pos, Vector3(seg_len, 0.65, 0.44), vc_curb_bot, vc_curb_top)
				ArchPrimitivesScript.add_box(
					st_stone,
					Vector3(seg_mid, 0.87, side_sign * 44.70),
					Vector3(seg_len + 0.16, 0.08, 0.56),
					vc_curb_bot,
					vc_curb_top
				)
				ArchPrimitivesScript.create_static_box_collider(
					"PlazaCoverWallCol_%d" % wall_idx,
					Vector3(seg_mid, 0.455, side_sign * 44.70),
					Vector3(seg_len + 0.16, 0.91, 0.56),
					root
				)
				wall_idx += 1

				# E/W seating wall + cap
				var ew_pos := Vector3(side_sign * 44.70, 0.505, seg_mid)
				ArchPrimitivesScript.add_box(st_stone, ew_pos, Vector3(0.44, 0.65, seg_len), vc_curb_bot, vc_curb_top)
				ArchPrimitivesScript.add_box(
					st_stone,
					Vector3(side_sign * 44.70, 0.87, seg_mid),
					Vector3(0.56, 0.08, seg_len + 0.16),
					vc_curb_bot,
					vc_curb_top
				)
				ArchPrimitivesScript.create_static_box_collider(
					"PlazaCoverWallCol_%d" % wall_idx,
					Vector3(side_sign * 44.70, 0.455, seg_mid),
					Vector3(0.56, 0.91, seg_len + 0.16),
					root
				)
				wall_idx += 1


# ==============================================================================
# Tier 1: Vaulted Base (Y = 0.00..9.09m), Corner Buttresses & Open Pointed Arches
# ==============================================================================

static func _build_vaulted_base(
	st_brick: SurfaceTool,
	st_stone: SurfaceTool,
	st_metal: SurfaceTool,
	st_bells: SurfaceTool,
	root: Node3D
) -> void:
	var vc_brick_bot: Color = ArchPrimitivesScript.encode_vcolor(0.68, 0.42, 0.0, 0.0)
	var vc_brick_top: Color = ArchPrimitivesScript.encode_vcolor(0.95, 0.14, 0.05, 0.0)
	var vc_stone_bot: Color = ArchPrimitivesScript.encode_vcolor(0.74, 0.34, 0.0, 0.15)
	var vc_stone_top: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.12, 0.0, 0.15)
	var vc_arch: Color = ArchPrimitivesScript.encode_vcolor(0.88, 0.22, 0.0, 0.15)
	var vc_cornice: Color = ArchPrimitivesScript.encode_vcolor(0.82, 0.28, 0.0, 0.25)
	var vc_metal_bot: Color = ArchPrimitivesScript.encode_vcolor(0.70, 0.25, 0.0, 0.45)
	var vc_metal_top: Color = ArchPrimitivesScript.encode_vcolor(0.92, 0.12, 0.0, 0.45)

	# 4 Corner Brick Piers (|X|, |Z| in [2.95, 6.15], Y in [0.00, 8.25])
	# plus 8 stepped 3-stage orthogonal Neo-Gothic buttress wings (stopping at 5.40 so SE (6.5,0.8,6.5) is open air!)
	var pier_idx: int = 0
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			# Main corner pier
			ArchPrimitivesScript.add_box(
				st_brick,
				Vector3(sx * 4.55, 4.125, sz * 4.55),
				Vector3(3.20, 8.25, 3.20),
				vc_brick_bot,
				vc_brick_top
			)

			# X-wing 3-stage setback buttress (X in [6.15, 7.10], Z in [3.50, 5.40])
			ArchPrimitivesScript.add_box(
				st_brick,
				Vector3(sx * 6.625, 1.80, sz * 4.45),
				Vector3(0.95, 3.60, 1.90),
				vc_brick_bot,
				vc_brick_top
			)
			ArchPrimitivesScript.add_box(
				st_stone,
				Vector3(sx * 6.665, 3.71, sz * 4.45),
				Vector3(1.03, 0.22, 2.02),
				vc_stone_bot,
				vc_stone_top
			)
			ArchPrimitivesScript.add_box(
				st_brick,
				Vector3(sx * 6.475, 5.21, sz * 4.45),
				Vector3(0.65, 2.78, 1.60),
				vc_brick_bot,
				vc_brick_top
			)
			ArchPrimitivesScript.add_box(
				st_stone,
				Vector3(sx * 6.515, 6.70, sz * 4.45),
				Vector3(0.73, 0.20, 1.72),
				vc_stone_bot,
				vc_stone_top
			)
			ArchPrimitivesScript.add_box(
				st_brick,
				Vector3(sx * 6.325, 7.525, sz * 4.45),
				Vector3(0.35, 1.45, 1.20),
				vc_brick_bot,
				vc_brick_top
			)

			# Z-wing 3-stage setback buttress (Z in [6.15, 7.10], X in [3.50, 5.40])
			ArchPrimitivesScript.add_box(
				st_brick,
				Vector3(sx * 4.45, 1.80, sz * 6.625),
				Vector3(1.90, 3.60, 0.95),
				vc_brick_bot,
				vc_brick_top
			)
			ArchPrimitivesScript.add_box(
				st_stone,
				Vector3(sx * 4.45, 3.71, sz * 6.665),
				Vector3(2.02, 0.22, 1.03),
				vc_stone_bot,
				vc_stone_top
			)
			ArchPrimitivesScript.add_box(
				st_brick,
				Vector3(sx * 4.45, 5.21, sz * 6.475),
				Vector3(1.60, 2.78, 0.65),
				vc_brick_bot,
				vc_brick_top
			)
			ArchPrimitivesScript.add_box(
				st_stone,
				Vector3(sx * 4.45, 6.70, sz * 6.515),
				Vector3(1.72, 0.20, 0.73),
				vc_stone_bot,
				vc_stone_top
			)
			ArchPrimitivesScript.add_box(
				st_brick,
				Vector3(sx * 4.45, 7.525, sz * 6.325),
				Vector3(1.20, 1.45, 0.35),
				vc_brick_bot,
				vc_brick_top
			)

			# Limestone plinth water-table trim on exposed outer corner faces (zero overlap with buttresses)
			ArchPrimitivesScript.add_box(
				st_stone,
				Vector3(sx * 6.19, 0.4725, sz * 5.845),
				Vector3(0.08, 0.895, 0.77),
				vc_stone_bot,
				vc_stone_top
			)
			ArchPrimitivesScript.add_box(
				st_stone,
				Vector3(sx * 5.805, 0.4725, sz * 6.19),
				Vector3(0.69, 0.895, 0.08),
				vc_stone_bot,
				vc_stone_top
			)

			# Limestone water-table wrap around Stage 1 X-wing & Z-wing buttress toes
			ArchPrimitivesScript.add_box(
				st_stone,
				Vector3(sx * 7.14, 0.4375, sz * 4.45),
				Vector3(0.08, 0.825, 2.06),
				vc_stone_bot,
				vc_stone_top
			)
			ArchPrimitivesScript.add_box(
				st_stone,
				Vector3(sx * 4.45, 0.4375, sz * 7.14),
				Vector3(2.06, 0.825, 0.08),
				vc_stone_bot,
				vc_stone_top
			)

			# Corner pier + buttress Jolt colliders (strictly leaves SE alcove (6.5, 0.8, 6.5) unobstructed!)
			# Pier box covers |X|, |Z| in [2.95, 6.15]
			ArchPrimitivesScript.create_static_box_collider(
				"BasePierCol_%d" % pier_idx,
				Vector3(sx * 4.55, 4.50, sz * 4.55),
				Vector3(3.20, 9.00, 3.20),
				root
			)
			# X-wing buttress collider covers |X| in [6.15, 7.18], |Z| in [3.42, 5.48]
			ArchPrimitivesScript.create_static_box_collider(
				"BaseButtressXCol_%d" % pier_idx,
				Vector3(sx * 6.665, 3.60, sz * 4.45),
				Vector3(1.03, 7.20, 2.06),
				root
			)
			# Z-wing buttress collider covers |Z| in [6.15, 7.18], |X| in [3.42, 5.48]
			ArchPrimitivesScript.create_static_box_collider(
				"BaseButtressZCol_%d" % pier_idx,
				Vector3(sx * 4.45, 3.60, sz * 6.665),
				Vector3(2.06, 7.20, 1.03),
				root
			)
			pier_idx += 1

	# SE corner maintenance hatch panel beside open-air Socket_Log_BS10 (6.5, 0.8, 6.5)
	ArchPrimitivesScript.add_box(
		st_metal,
		Vector3(6.27, 0.90, 5.80),
		Vector3(0.08, 1.30, 0.60),
		vc_metal_bot,
		vc_metal_top
	)
	ArchPrimitivesScript.add_box(
		st_metal,
		Vector3(6.34, 0.90, 6.02),
		Vector3(0.06, 0.24, 0.06),
		vc_metal_bot,
		vc_metal_top
	)

	# 4 Open Pointed Gothic Voussoir Arches (N/S/E/W, 4.60m wide x 6.20m clear walk-through!)
	var arch_defs: Array[Dictionary] = [
		{"pos": Vector3(0.0, PLAZA_TOP_Y, -5.00), "axis": Vector3.FORWARD},
		{"pos": Vector3(0.0, PLAZA_TOP_Y, 5.00), "axis": Vector3.BACK},
		{"pos": Vector3(5.00, PLAZA_TOP_Y, 0.0), "axis": Vector3.RIGHT},
		{"pos": Vector3(-5.00, PLAZA_TOP_Y, 0.0), "axis": Vector3.LEFT},
	]
	for adef: Dictionary in arch_defs:
		ArchPrimitivesScript.add_voussoir_arch(
			st_stone,
			adef["pos"] as Vector3,
			4.60,
			6.20,
			2.00,
			0.65,
			14,
			adef["axis"] as Vector3,
			true,
			vc_arch
		)

	# 8 Arch Jamb Jolt Colliders (|u| in [2.30, 2.95], leaving (-2.30, +2.30) x [0..6.50] 100% open!)
	var jamb_idx: int = 0
	for s_end: float in [-1.0, 1.0]:
		for s_side: float in [-1.0, 1.0]:
			# N/S arch jambs
			ArchPrimitivesScript.create_static_box_collider(
				"BaseArchJambCol_%d" % jamb_idx,
				Vector3(s_side * 2.625, 3.10, s_end * 5.00),
				Vector3(0.65, 6.20, 2.00),
				root
			)
			jamb_idx += 1
			# E/W arch jambs
			ArchPrimitivesScript.create_static_box_collider(
				"BaseArchJambCol_%d" % jamb_idx,
				Vector3(s_end * 5.00, 3.10, s_side * 2.625),
				Vector3(2.00, 6.20, 0.65),
				root
			)
			jamb_idx += 1

	# Upper brick lintel beams & recessed spandrel cheeks above arches (strictly clear of keystones & piers)
	for s_dir: float in [-1.0, 1.0]:
		# N/S upper lintel (Y in [7.06, 8.25], |X| <= 2.94, |Z| in [4.12, 5.88])
		ArchPrimitivesScript.add_box(
			st_brick,
			Vector3(0.0, 7.655, s_dir * 5.00),
			Vector3(5.88, 1.19, 1.76),
			vc_brick_bot,
			vc_brick_top
		)
		# E/W upper lintel
		ArchPrimitivesScript.add_box(
			st_brick,
			Vector3(s_dir * 5.00, 7.655, 0.0),
			Vector3(1.76, 1.19, 5.88),
			vc_brick_bot,
			vc_brick_top
		)
		# Recessed spandrel cheeks filling behind outer voussoirs (depth 1.56m strictly inside 2.00m arch)
		for s_lat: float in [-1.0, 1.0]:
			ArchPrimitivesScript.add_box(
				st_brick,
				Vector3(s_lat * 2.26, 6.32, s_dir * 5.00),
				Vector3(1.36, 1.48, 1.56),
				vc_brick_bot,
				vc_brick_top
			)
			ArchPrimitivesScript.add_box(
				st_brick,
				Vector3(s_dir * 5.00, 6.32, s_lat * 2.26),
				Vector3(1.56, 1.48, 1.36),
				vc_brick_bot,
				vc_brick_top
			)

	# Interior Coffered Vault Ceiling (Y in [6.52, 7.02], 6.495m clear headroom above plaza!)
	ArchPrimitivesScript.add_box(
		st_stone,
		Vector3(0.0, 6.77, 0.0),
		Vector3(7.96, 0.50, 7.96),
		vc_stone_bot,
		vc_stone_top
	)
	# Solid upper brick drum bridging ceiling top (7.02) under cornice (top 8.22 != 8.25 pier tops!)
	ArchPrimitivesScript.add_box(
		st_brick,
		Vector3(0.0, 7.62, 0.0),
		Vector3(7.80, 1.20, 7.80),
		vc_brick_bot,
		vc_brick_top
	)

	# Ceiling decorative central bronze boss + 4 disjoint dark-metal vault ribs (zero center crossing!)
	ArchPrimitivesScript.add_cylinder(
		st_bells,
		Vector3(0.0, 6.26, 0.0),
		0.48,
		0.64,
		0.26,
		8,
		true,
		false,
		ArchPrimitivesScript.encode_vcolor(0.75, 0.16, 0.0, 0.30),
		ArchPrimitivesScript.encode_vcolor(0.98, 0.08, 0.0, 0.30)
	)
	for rib_dir: int in range(4):
		var rpos: Vector3
		var rsize: Vector3
		match rib_dir:
			0:
				rpos = Vector3(0.0, 6.44, -2.30)
				rsize = Vector3(0.24, 0.16, 3.28)
			1:
				rpos = Vector3(0.0, 6.44, 2.30)
				rsize = Vector3(0.24, 0.16, 3.28)
			2:
				rpos = Vector3(2.30, 6.44, 0.0)
				rsize = Vector3(3.28, 0.16, 0.24)
			_:
				rpos = Vector3(-2.30, 6.44, 0.0)
				rsize = Vector3(3.28, 0.16, 0.24)
		ArchPrimitivesScript.add_box(st_metal, rpos, rsize, vc_metal_bot, vc_metal_top)

	# Upper Base Vault Cap Jolt Collider (Y in [6.50, 9.09])
	ArchPrimitivesScript.create_static_box_collider(
		"BaseVaultCapCol",
		Vector3(0.0, 7.795, 0.0),
		Vector3(13.64, 2.59, 13.64),
		root
	)

	# Base Crown Corbeled Limestone Cornice (Y = 8.25..9.09m, expands 12.20 -> 13.64m)
	ArchPrimitivesScript.add_corbeled_cornice(
		st_stone,
		Vector3(0.0, 8.25, 0.0),
		Vector2(12.20, 12.20),
		3,
		0.28,
		0.24,
		vc_cornice
	)


# ==============================================================================
# Tier 2: Tapered Mid Shaft (Y = 9.09..33.40m), Pilasters, Lancets & Conduits
# ==============================================================================

static func _build_mid_shaft(
	st_brick: SurfaceTool,
	st_stone: SurfaceTool,
	st_metal: SurfaceTool,
	st_cyber: SurfaceTool,
	root: Node3D
) -> void:
	var vc_stone_bot: Color = ArchPrimitivesScript.encode_vcolor(0.76, 0.28, 0.0, 0.15)
	var vc_stone_top: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.10, 0.0, 0.15)
	var vc_cornice: Color = ArchPrimitivesScript.encode_vcolor(0.84, 0.24, 0.0, 0.25)
	var vc_mullion: Color = ArchPrimitivesScript.encode_vcolor(0.78, 0.22, 0.0, 0.35)
	var vc_metal_bot: Color = ArchPrimitivesScript.encode_vcolor(0.65, 0.22, 0.0, 0.45)
	var vc_metal_top: Color = ArchPrimitivesScript.encode_vcolor(0.88, 0.12, 0.0, 0.45)

	# 3 Stacked Tapered Brick Prisms with subtle ascending COLOR.b mortar corruption veins (0.00 -> 0.32)
	ArchPrimitivesScript.add_tapered_prism(
		st_brick,
		Vector3(0.0, 9.09, 0.0),
		Vector2(10.80, 10.80),
		Vector2(10.10, 10.10),
		7.41,
		ArchPrimitivesScript.encode_vcolor(0.82, 0.26, 0.00, 0.0),
		ArchPrimitivesScript.encode_vcolor(0.94, 0.16, 0.08, 0.0)
	)
	ArchPrimitivesScript.add_tapered_prism(
		st_brick,
		Vector3(0.0, 16.50, 0.0),
		Vector2(10.10, 10.10),
		Vector2(9.40, 9.40),
		8.00,
		ArchPrimitivesScript.encode_vcolor(0.86, 0.20, 0.08, 0.0),
		ArchPrimitivesScript.encode_vcolor(0.96, 0.12, 0.18, 0.0)
	)
	ArchPrimitivesScript.add_tapered_prism(
		st_brick,
		Vector3(0.0, 24.50, 0.0),
		Vector2(9.40, 9.40),
		Vector2(8.70, 8.70),
		8.90,
		ArchPrimitivesScript.encode_vcolor(0.88, 0.16, 0.18, 0.0),
		ArchPrimitivesScript.encode_vcolor(0.98, 0.08, 0.32, 0.0)
	)

	# 2 Intermediate Corbeled Indiana Limestone Stringcourses (mid-planes 16.53 & 24.53 != 16.50 & 24.50)
	ArchPrimitivesScript.add_corbeled_cornice(
		st_stone,
		Vector3(0.0, 16.33, 0.0),
		Vector2(10.16, 10.16),
		2,
		0.20,
		0.18,
		vc_cornice
	)
	ArchPrimitivesScript.add_corbeled_cornice(
		st_stone,
		Vector3(0.0, 24.33, 0.0),
		Vector2(9.46, 9.46),
		2,
		0.20,
		0.18,
		vc_cornice
	)

	# 4 Stepped Limestone Corner Pilasters + 4 Climbing Diagonal Cyber-Corruption Conduit Spines
	# Pilaster Tier 1 embeds 2cm inside base cornice (9.07 != 9.09) and Tier 3 embeds 2cm into clock cornice (33.42 != 33.40)
	var rot_45 := Basis(Vector3.UP, PI * 0.25)
	var pilaster_tiers: Array[Dictionary] = [
		{
			"y0": 9.07, "y1": 16.33, "p_off": 4.92, "p_w": 1.36,
			"c_off": 5.76, "cb0": 0.80, "cb1": 0.87,
		},
		{
			"y0": 16.73, "y1": 24.33, "p_off": 4.58, "p_w": 1.28,
			"c_off": 5.38, "cb0": 0.87, "cb1": 0.93,
		},
		{
			"y0": 24.73, "y1": 33.42, "p_off": 4.24, "p_w": 1.20,
			"c_off": 5.00, "cb0": 0.93, "cb1": 0.98,
		},
	]
	for tier: Dictionary in pilaster_tiers:
		var y0: float = float(tier["y0"])
		var y1: float = float(tier["y1"])
		var th: float = y1 - y0
		var y_mid: float = 0.5 * (y0 + y1)
		var p_off: float = float(tier["p_off"])
		var p_w: float = float(tier["p_w"])
		var c_off: float = float(tier["c_off"])
		var vc_c0: Color = ArchPrimitivesScript.encode_vcolor(0.92, 0.04, float(tier["cb0"]), 0.40)
		var vc_c1: Color = ArchPrimitivesScript.encode_vcolor(1.00, 0.00, float(tier["cb1"]), 0.40)

		for sx: float in [-1.0, 1.0]:
			for sz: float in [-1.0, 1.0]:
				# Stepped limestone corner pilaster (vertical faces non-coplanar with sloped brick)
				ArchPrimitivesScript.add_box(
					st_stone,
					Vector3(sx * p_off, y_mid, sz * p_off),
					Vector3(p_w, th, p_w),
					vc_stone_bot,
					vc_stone_top
				)
				# Diagonal 45-deg cyber-corruption conduit spine strictly clear of pilaster corner
				ArchPrimitivesScript.add_box(
					st_cyber,
					Vector3(sx * c_off, y_mid, sz * c_off),
					Vector3(0.32, th - 0.24, 0.32),
					vc_c0,
					vc_c1,
					1.0,
					rot_45
				)
				# 2 dark-metal conduit mounting brackets per tier bridging conduit to pilaster
				var clamp_off: float = 0.5 * (p_off + 0.5 * p_w + c_off - 0.12)
				for cy: float in [y0 + 0.55, y1 - 0.55]:
					ArchPrimitivesScript.add_box(
						st_metal,
						Vector3(sx * clamp_off, cy, sz * clamp_off),
						Vector3(0.18, 0.16, 0.38),
						vc_metal_bot,
						vc_metal_top,
						1.0,
						rot_45
					)

	# Recessed Vertical Lancet Window Slits (3 vertical tiers x 4 cardinal faces x 2 slits)
	var lancet_tiers: Array[Dictionary] = [
		{"y": 12.70, "hw": 5.23, "h": 4.20},
		{"y": 20.50, "hw": 4.87, "h": 4.40},
		{"y": 29.00, "hw": 4.51, "h": 4.60},
	]
	var face_normals: Array[Vector3] = [
		Vector3.FORWARD,
		Vector3.BACK,
		Vector3.RIGHT,
		Vector3.LEFT,
	]
	for lt: Dictionary in lancet_tiers:
		var ly: float = float(lt["y"])
		var hw: float = float(lt["hw"])
		var lh: float = float(lt["h"])
		for fn: Vector3 in face_normals:
			var lat_axis: Vector3 = fn.cross(Vector3.UP).normalized()
			for lat_off: float in [-1.35, 1.35]:
				var back_center: Vector3 = fn * hw + lat_axis * lat_off + Vector3(0.0, ly, 0.0)
				var b_size: Vector3 = Vector3(0.76, lh - 0.16, 0.28) if absf(fn.z) > 0.5 else Vector3(0.28, lh - 0.16, 0.76)
				ArchPrimitivesScript.add_box(st_metal, back_center, b_size, vc_metal_bot, vc_metal_top)

				var grid_center: Vector3 = fn * (hw + 0.25) + lat_axis * lat_off + Vector3(0.0, ly, 0.0)
				ArchPrimitivesScript.add_window_mullion_grid(
					st_stone,
					grid_center,
					0.88,
					lh,
					1,
					3,
					0.22,
					0.10,
					fn,
					vc_mullion
				)

	# Mid-Shaft Jolt Collider
	ArchPrimitivesScript.create_static_box_collider(
		"MidShaftCol",
		Vector3(0.0, 21.245, 0.0),
		Vector3(10.40, 24.31, 10.40),
		root
	)


# ==============================================================================
# Tier 3: Clock Tier (Y = 33.40..39.29m) — 4 Illuminated Old Gold Clock Faces
# ==============================================================================

static func _build_clock_tier(
	st_brick: SurfaceTool,
	st_stone: SurfaceTool,
	st_clock: SurfaceTool,
	st_metal: SurfaceTool,
	root: Node3D,
	build_visuals: bool = true
) -> void:
	# Clock Tier Jolt Collider (always active even when hero_bell_tower_crown.glb supplies visuals)
	ArchPrimitivesScript.create_static_box_collider(
		"ClockTierCol",
		Vector3(0.0, 36.345, 0.0),
		Vector3(9.20, 5.89, 9.20),
		root
	)
	if not build_visuals:
		return

	var vc_clk_bot: Color = ArchPrimitivesScript.encode_vcolor(0.88, 0.14, 0.28, 0.0)
	var vc_clk_top: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.08, 0.36, 0.0)
	var vc_stone_bot: Color = ArchPrimitivesScript.encode_vcolor(0.80, 0.22, 0.0, 0.15)
	var vc_stone_top: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.08, 0.0, 0.15)
	var vc_cornice: Color = ArchPrimitivesScript.encode_vcolor(0.84, 0.22, 0.0, 0.25)
	var vc_glow: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.0, 0.0)
	var vc_metal_bot: Color = ArchPrimitivesScript.encode_vcolor(0.76, 0.16, 0.0, 0.45)
	var vc_metal_top: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.06, 0.0, 0.45)

	# Lower corbeled cornice (Y = 33.40..34.24m)
	ArchPrimitivesScript.add_corbeled_cornice(
		st_stone,
		Vector3(0.0, 33.40, 0.0),
		Vector2(8.72, 8.72),
		3,
		0.28,
		0.20,
		vc_cornice
	)

	# Clock housing brick core (Y = 34.24..38.45m, 8.60 x 8.60m -> |X|, |Z| <= 4.30)
	ArchPrimitivesScript.add_box(
		st_brick,
		Vector3(0.0, 36.345, 0.0),
		Vector3(8.60, 4.21, 8.60),
		vc_clk_bot,
		vc_clk_top
	)

	# 4 Cardinal Illuminated Clock Assemblies centered at Y = 36.35m (strict outward layering >= 4-6cm)
	var cy: float = 36.35
	var face_normals: Array[Vector3] = [
		Vector3.FORWARD,
		Vector3.BACK,
		Vector3.RIGHT,
		Vector3.LEFT,
	]
	for fn: Vector3 in face_normals:
		var right: Vector3 = fn.cross(Vector3.UP).normalized()
		var up := Vector3.UP
		# Orthonormal basis with +X = right, +Y = up, +Z = fn (right-handed: right x up = -fn? Check!)
		# Note: fn.cross(up) = right => right.cross(up) = (fn x up) x up = -fn.
		# Therefore Basis(right, up, -fn) has det = +1! Let's verify: right x up = -fn!
		var face_basis := Basis(right, up, -fn)
		# Cylinder axis basis: +Y = fn, +X = right, +Z = right.cross(fn) = up!
		# Verify det: right.cross(fn) = (fn x up) x fn = +up => Basis(right, fn, up) has det = +1!
		var cyl_basis := Basis(right, fn, up)

		# 1. Proud Indiana limestone clock surround frame (d_out in [4.30, 4.62], aperture 3.04 x 3.04m)
		var f_out: float = 4.46
		for v_sign: float in [-1.0, 1.0]:
			ArchPrimitivesScript.add_box(
				st_stone,
				fn * f_out + Vector3(0.0, cy + v_sign * 1.70, 0.0),
				Vector3(3.76, 0.36, 0.32),
				vc_stone_bot,
				vc_stone_top,
				1.0,
				face_basis
			)
		for u_sign: float in [-1.0, 1.0]:
			ArchPrimitivesScript.add_box(
				st_stone,
				fn * f_out + right * (u_sign * 1.70) + Vector3(0.0, cy, 0.0),
				Vector3(0.36, 3.04, 0.32),
				vc_stone_bot,
				vc_stone_top,
				1.0,
				face_basis
			)

		# 2. Glowing Old Gold circular clock face disc (d_out in [4.34, 4.42], r = 1.44m)
		ArchPrimitivesScript.add_cylinder(
			st_clock,
			fn * 4.34 + Vector3(0.0, cy, 0.0),
			1.44,
			1.44,
			0.08,
			24,
			false,
			true,
			vc_glow,
			vc_glow,
			cyl_basis
		)

		# 3. 12 Radial 3D dark-metal hour tick marks (d_out in [4.46, 4.52])
		for hr: int in range(12):
			var ang: float = TAU * float(hr) / 12.0
			var is_cardinal: bool = (hr % 3 == 0)
			var tick_w: float = 0.11 if is_cardinal else 0.07
			var tick_h: float = 0.32 if is_cardinal else 0.22
			var rad_dir: Vector3 = right * sin(ang) + up * cos(ang)
			var tan_dir: Vector3 = right * cos(ang) - up * sin(ang)
			# Orthonormal right-handed tick basis: +X = tan_dir, +Y = rad_dir, +Z = tan x rad = -fn!
			var tick_basis := Basis(tan_dir, rad_dir, -fn)
			var tick_pos: Vector3 = fn * 4.49 + Vector3(0.0, cy, 0.0) + rad_dir * 1.15
			ArchPrimitivesScript.add_box(
				st_metal,
				tick_pos,
				Vector3(tick_w, tick_h, 0.06),
				vc_metal_bot,
				vc_metal_top,
				1.0,
				tick_basis
			)

		# 4. 3D Midnight / Dead-Week Hour Hand (11:55, d_out in [4.54, 4.60])
		var hr_ang: float = deg_to_rad(-18.0)
		var hr_dir: Vector3 = right * sin(hr_ang) + up * cos(hr_ang)
		var hr_tan: Vector3 = right * cos(hr_ang) - up * sin(hr_ang)
		var hr_basis := Basis(hr_tan, hr_dir, -fn)
		ArchPrimitivesScript.add_box(
			st_metal,
			fn * 4.57 + Vector3(0.0, cy, 0.0) + hr_dir * 0.36,
			Vector3(0.11, 0.84, 0.06),
			vc_metal_bot,
			vc_metal_top,
			1.0,
			hr_basis
		)

		# 5. 3D Minute Hand (pointing to 11:58, d_out in [4.62, 4.68], +2cm proud of hour hand)
		var min_ang: float = deg_to_rad(-4.0)
		var min_dir: Vector3 = right * sin(min_ang) + up * cos(min_ang)
		var min_tan: Vector3 = right * cos(min_ang) - up * sin(min_ang)
		var min_basis := Basis(min_tan, min_dir, -fn)
		ArchPrimitivesScript.add_box(
			st_metal,
			fn * 4.65 + Vector3(0.0, cy, 0.0) + min_dir * 0.48,
			Vector3(0.08, 1.16, 0.06),
			vc_metal_bot,
			vc_metal_top,
			1.0,
			min_basis
		)

		# 6. Center clock hand boss cap (d_out in [4.68, 4.76], open bottom abutting minute hand)
		ArchPrimitivesScript.add_cylinder(
			st_metal,
			fn * 4.68 + Vector3(0.0, cy, 0.0),
			0.14,
			0.11,
			0.08,
			12,
			false,
			true,
			vc_metal_bot,
			vc_metal_top,
			cyl_basis
		)

	# Upper corbeled cornice (Y = 38.45..39.29m)
	ArchPrimitivesScript.add_corbeled_cornice(
		st_stone,
		Vector3(0.0, 38.45, 0.0),
		Vector2(8.64, 8.64),
		3,
		0.28,
		0.22,
		vc_cornice
	)


# ==============================================================================
# Tier 4: Open Gothic Belfry (Y = 39.29..46.20m) & 4 Bronze Carillon Bells
# ==============================================================================

static func _build_gothic_belfry(
	st_brick: SurfaceTool,
	st_stone: SurfaceTool,
	st_bells: SurfaceTool,
	st_metal: SurfaceTool,
	root: Node3D,
	build_visuals: bool = true
) -> void:
	# Belfry Jolt Collider (always active even when hero_bell_tower_crown.glb supplies visuals)
	ArchPrimitivesScript.create_static_box_collider(
		"BelfryCol",
		Vector3(0.0, 42.745, 0.0),
		Vector3(8.40, 6.91, 8.40),
		root
	)
	if not build_visuals:
		return

	var vc_brick_bot: Color = ArchPrimitivesScript.encode_vcolor(0.86, 0.16, 0.26, 0.0)
	var vc_brick_top: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.10, 0.38, 0.0)
	var vc_stone_bot: Color = ArchPrimitivesScript.encode_vcolor(0.80, 0.22, 0.0, 0.15)
	var vc_stone_top: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.08, 0.0, 0.15)
	var vc_arch: Color = ArchPrimitivesScript.encode_vcolor(0.90, 0.16, 0.0, 0.15)
	var vc_bell_bot: Color = ArchPrimitivesScript.encode_vcolor(0.76, 0.16, 0.0, 0.30)
	var vc_bell_top: Color = ArchPrimitivesScript.encode_vcolor(1.00, 0.06, 0.0, 0.30)
	var vc_metal_bot: Color = ArchPrimitivesScript.encode_vcolor(0.70, 0.20, 0.0, 0.45)
	var vc_metal_top: Color = ArchPrimitivesScript.encode_vcolor(0.92, 0.08, 0.0, 0.45)

	# Belfry floor slab (Y = 39.29..39.65m)
	ArchPrimitivesScript.add_box(
		st_stone,
		Vector3(0.0, 39.47, 0.0),
		Vector3(8.30, 0.36, 8.30),
		vc_stone_bot,
		vc_stone_top
	)

	# 4 Corner Belfry Piers (|X|, |Z| in [2.25, 4.15], Y = 39.65..46.20m)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			ArchPrimitivesScript.add_box(
				st_brick,
				Vector3(sx * 3.20, 42.925, sz * 3.20),
				Vector3(1.90, 6.55, 1.90),
				vc_brick_bot,
				vc_brick_top
			)
			# Proud outer limestone corner quoin strips on belfry pier exterior corner
			ArchPrimitivesScript.add_box(
				st_stone,
				Vector3(sx * 4.21, 42.925, sz * 3.75),
				Vector3(0.12, 6.55, 0.92),
				vc_stone_bot,
				vc_stone_top
			)
			ArchPrimitivesScript.add_box(
				st_stone,
				Vector3(sx * 3.69, 42.925, sz * 4.21),
				Vector3(0.92, 6.55, 0.12),
				vc_stone_bot,
				vc_stone_top
			)

	# 4 Open Pointed Gothic Belfry Arches (N/S/E/W, 3.40m wide x 5.20m clear)
	var belfry_arches: Array[Dictionary] = [
		{"pos": Vector3(0.0, 39.65, -3.35), "axis": Vector3.FORWARD},
		{"pos": Vector3(0.0, 39.65, 3.35), "axis": Vector3.BACK},
		{"pos": Vector3(3.35, 39.65, 0.0), "axis": Vector3.RIGHT},
		{"pos": Vector3(-3.35, 39.65, 0.0), "axis": Vector3.LEFT},
	]
	for bdef: Dictionary in belfry_arches:
		var bpos: Vector3 = bdef["pos"] as Vector3
		var baxis: Vector3 = bdef["axis"] as Vector3
		ArchPrimitivesScript.add_voussoir_arch(
			st_stone,
			bpos,
			3.40,
			5.20,
			1.10,
			0.55,
			12,
			baxis,
			true,
			vc_arch
		)
		# Central slender limestone gothic mullion preserving wide sightlines to the bronze bells
		var m_size: Vector3 = Vector3(0.16, 4.60, 0.26) if absf(baxis.z) > 0.5 else Vector3(0.26, 4.60, 0.16)
		ArchPrimitivesScript.add_box(
			st_stone,
			Vector3(bpos.x, 41.95, bpos.z),
			m_size,
			vc_stone_bot,
			vc_stone_top
		)

	# Upper belfry lintel beams above arch keystones (Y = 45.58..46.20m, recessed inside piers)
	for s_dir: float in [-1.0, 1.0]:
		ArchPrimitivesScript.add_box(
			st_brick,
			Vector3(0.0, 45.89, s_dir * 3.35),
			Vector3(4.48, 0.62, 0.88),
			vc_brick_bot,
			vc_brick_top
		)
		ArchPrimitivesScript.add_box(
			st_brick,
			Vector3(s_dir * 3.35, 45.89, 0.0),
			Vector3(0.88, 0.62, 4.48),
			vc_brick_bot,
			vc_brick_top
		)

	# Interior dark-metal parallel bell-yoke beams (Y = 44.75..45.05m, non-crossing)
	for z_beam: float in [-1.05, 1.05]:
		ArchPrimitivesScript.add_box(
			st_metal,
			Vector3(0.0, 44.90, z_beam),
			Vector3(4.48, 0.30, 0.28),
			vc_metal_bot,
			vc_metal_top
		)

	# 4 Suspended Flared Bronze Carillon Bells at (+-1.05, 42.15..44.75, +-1.05)
	for bx: float in [-1.05, 1.05]:
		for bz: float in [-1.05, 1.05]:
			# Headstock & crown (Y = 44.30..44.75)
			ArchPrimitivesScript.add_cylinder(
				st_bells,
				Vector3(bx, 44.30, bz),
				0.24,
				0.18,
				0.45,
				16,
				false,
				true,
				vc_bell_bot,
				vc_bell_top
			)
			# Upper bell waist (Y = 43.20..44.30)
			ArchPrimitivesScript.add_cylinder(
				st_bells,
				Vector3(bx, 43.20, bz),
				0.44,
				0.24,
				1.10,
				16,
				false,
				false,
				vc_bell_bot,
				vc_bell_top
			)
			# Flared sound bow (Y = 42.15..43.20, open bell mouth)
			ArchPrimitivesScript.add_cylinder(
				st_bells,
				Vector3(bx, 42.15, bz),
				0.72,
				0.44,
				1.05,
				16,
				false,
				false,
				vc_bell_bot,
				vc_bell_top
			)
			# Hanging dark-metal clapper rod + striker ball
			ArchPrimitivesScript.add_cylinder(
				st_metal,
				Vector3(bx, 41.96, bz),
				0.055,
				0.055,
				2.34,
				10,
				false,
				false,
				vc_metal_bot,
				vc_metal_top
			)
			ArchPrimitivesScript.add_cylinder(
				st_metal,
				Vector3(bx, 41.74, bz),
				0.11,
				0.13,
				0.22,
				12,
				true,
				true,
				vc_metal_bot,
				vc_metal_top
			)


# ==============================================================================
# Tier 5: Spire Crown, Gothic Pinnacles & Panopticon Singularity Eye (Y = 46.2..53.8m)
# ==============================================================================

static func _build_spire_crown_and_eye(
	st_stone: SurfaceTool,
	st_metal: SurfaceTool,
	st_cyber: SurfaceTool,
	st_eye_core: SurfaceTool,
	st_eye_iris: SurfaceTool,
	root: Node3D,
	build_visuals: bool = true
) -> void:
	# Spire Crown Jolt Collider (always active even when hero_bell_tower_crown.glb supplies visuals)
	ArchPrimitivesScript.create_static_cylinder_collider(
		"SpireCrownCol",
		Vector3(0.0, 50.00, 0.0),
		3.40,
		7.60,
		root
	)
	if not build_visuals:
		return

	var vc_cornice: Color = ArchPrimitivesScript.encode_vcolor(0.84, 0.20, 0.0, 0.25)
	var vc_stone_bot: Color = ArchPrimitivesScript.encode_vcolor(0.80, 0.20, 0.0, 0.15)
	var vc_stone_top: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.08, 0.0, 0.15)
	var vc_cyber_bot: Color = ArchPrimitivesScript.encode_vcolor(0.90, 0.04, 0.90, 0.45)
	var vc_cyber_top: Color = ArchPrimitivesScript.encode_vcolor(1.00, 0.00, 0.98, 0.45)
	var vc_metal_top: Color = ArchPrimitivesScript.encode_vcolor(0.95, 0.05, 0.0, 0.45)
	var vc_emissive: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.95, 0.50)

	# Crown corbeled cornice (Y = 46.20..46.80m, expands 8.00 -> 8.80m)
	ArchPrimitivesScript.add_corbeled_cornice(
		st_stone,
		Vector3(0.0, 46.20, 0.0),
		Vector2(8.00, 8.00),
		2,
		0.30,
		0.20,
		vc_cornice
	)

	# 4 Neo-Gothic Corner Spire Pinnacles (Y = 46.80..50.54m)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			ArchPrimitivesScript.add_box(
				st_stone,
				Vector3(sx * 3.65, 47.25, sz * 3.65),
				Vector3(0.84, 0.90, 0.84),
				vc_stone_bot,
				vc_stone_top
			)
			ArchPrimitivesScript.add_tapered_prism(
				st_stone,
				Vector3(sx * 3.65, 47.70, sz * 3.65),
				Vector2(0.70, 0.70),
				Vector2(0.08, 0.08),
				2.60,
				vc_stone_bot,
				vc_stone_top
			)
			ArchPrimitivesScript.add_tapered_prism(
				st_cyber,
				Vector3(sx * 3.65, 50.30, sz * 3.65),
				Vector2(0.14, 0.14),
				Vector2(0.06, 0.06),
				0.24,
				vc_cyber_bot,
				vc_cyber_top
			)

	# 4 Crown Parapet Walls stopping cleanly clear of corner pinnacle pedestals (|u| <= 3.15m)
	for s_dir: float in [-1.0, 1.0]:
		ArchPrimitivesScript.add_box(
			st_stone,
			Vector3(0.0, 47.125, s_dir * 3.85),
			Vector3(6.30, 0.65, 0.42),
			vc_stone_bot,
			vc_stone_top
		)
		ArchPrimitivesScript.add_box(
			st_stone,
			Vector3(s_dir * 3.85, 47.125, 0.0),
			Vector3(0.42, 0.65, 6.30),
			vc_stone_bot,
			vc_stone_top
		)

	# Armored Cyber-Corrupted Spire Pedestal (Y = 46.80..49.00m)
	ArchPrimitivesScript.add_tapered_prism(
		st_cyber,
		Vector3(0.0, 46.80, 0.0),
		Vector2(5.80, 5.80),
		Vector2(3.20, 3.20),
		2.20,
		vc_cyber_bot,
		vc_cyber_top
	)

	# 8 Soaring Cyber-Corrupted Titanium Pylon Ribs cradling the Panopticon Eye (Y = 47.20..53.30m)
	for rib_i: int in range(8):
		var ang: float = TAU * float(rib_i) / 8.0
		var rad_dir := Vector3(cos(ang), 0.0, sin(ang))
		var p0: Vector3 = rad_dir * 3.05 + Vector3(0.0, 47.20, 0.0)
		var p1: Vector3 = rad_dir * 3.45 + Vector3(0.0, 50.25, 0.0)
		var p2: Vector3 = rad_dir * 2.35 + Vector3(0.0, 53.30, 0.0)

		_add_oriented_tapered_strut(st_cyber, p0, p1, Vector2(0.38, 0.34), Vector2(0.30, 0.26), vc_cyber_bot, vc_cyber_top)
		_add_oriented_tapered_strut(st_cyber, p1, p2, Vector2(0.26, 0.22), Vector2(0.14, 0.14), vc_cyber_bot, vc_cyber_top)

	# Levitating Concentric Panopticon Gimbal Rings (centered at (0, 52.0, 0), top <= 53.80m)
	_add_polygonal_ring(
		st_cyber,
		PANOPTICON_EYE_POS,
		1.70,
		0.18,
		0.18,
		20,
		Basis.IDENTITY,
		vc_cyber_top
	)
	var inner_gimbal_basis := Basis(Vector3.UP, deg_to_rad(55.0)) * Basis(Vector3.RIGHT, deg_to_rad(28.0))
	_add_polygonal_ring(
		st_metal,
		PANOPTICON_EYE_POS,
		1.32,
		0.14,
		0.14,
		20,
		inner_gimbal_basis,
		vc_metal_top
	)

	# Singularity Eye Crimson Core Sphere (r = 0.80m) + Old Gold Equatorial Iris Ring (r = 1.04m)
	_add_uv_sphere(st_eye_core, PANOPTICON_EYE_POS, 0.80, 16, 10, vc_emissive)
	var iris_basis := Basis(Vector3.RIGHT, deg_to_rad(90.0))
	_add_polygonal_ring(
		st_eye_iris,
		PANOPTICON_EYE_POS,
		1.04,
		0.10,
		0.12,
		20,
		iris_basis,
		vc_emissive
	)


# ==============================================================================
# 4 Ceramic Resonance Couplers at SchemasScript.BELL_TOWER_COUPLER_POSITIONS (+-28, 0, +-28)
# ==============================================================================

static func _build_resonance_couplers(root: Node3D) -> void:
	var shared_mesh: ArrayMesh = null
	var positions: Array[Vector3] = SchemasScript.BELL_TOWER_COUPLER_POSITIONS

	for i: int in range(positions.size()):
		# ONLY these 4 Marker3D roots contain "Coupler" in their name (satisfies T1_F08_05, t2_f06_02, t2_f08_06)
		var coupler_socket: Marker3D = ArchPrimitivesScript.add_socket(
			root,
			"Socket_Coupler_%d" % i,
			positions[i]
		)
		var coupler_glb: Node3D = _try_instantiate_glb(&"hero_resonance_coupler")
		if coupler_glb != null:
			coupler_glb.name = "PlazaPadVisual_%d" % i
			coupler_glb.position = Vector3.ZERO
			coupler_glb.rotation_degrees = Vector3.ZERO
			coupler_glb.scale = Vector3.ONE
			_sanitize_coupler_glb(coupler_glb, i)
			coupler_socket.add_child(coupler_glb)
		else:
			if shared_mesh == null:
				shared_mesh = _build_shared_coupler_mesh()
			# Child MeshInstance3D name contains "Plaza" & "Pad" (excluded from shaft_bb) and NO "coupler" token
			ArchPrimitivesScript.create_mesh_instance(
				"PlazaPadMesh_%d" % i,
				shared_mesh,
				Vector3.ZERO,
				coupler_socket
			)
		# WORLD_STATIC (0x01 / 0x00) cylinder collider hitable by PROJ_PLAYER (0x9D)
		ArchPrimitivesScript.create_static_cylinder_collider(
			"PlazaPadCollider_%d" % i,
			Vector3(0.0, 2.00, 0.0),
			1.15,
			4.00,
			coupler_socket
		)


static func _build_shared_coupler_mesh() -> ArrayMesh:
	var st_stone: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cyber: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_core: SurfaceTool = ArchPrimitivesScript.begin_surface()

	var vc_stone_bot: Color = ArchPrimitivesScript.encode_vcolor(0.70, 0.34, 0.0, 0.15)
	var vc_stone_top: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.10, 0.0, 0.15)
	var vc_metal_bot: Color = ArchPrimitivesScript.encode_vcolor(0.72, 0.22, 0.0, 0.45)
	var vc_metal_top: Color = ArchPrimitivesScript.encode_vcolor(0.94, 0.08, 0.0, 0.45)
	var vc_cyber_bot: Color = ArchPrimitivesScript.encode_vcolor(0.90, 0.04, 0.88, 0.40)
	var vc_cyber_top: Color = ArchPrimitivesScript.encode_vcolor(1.00, 0.00, 0.96, 0.40)
	var vc_core: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.90, 0.50)

	# Surface 0: 2-tier stepped Indiana limestone plinth (Y = 0.00..1.10m)
	ArchPrimitivesScript.add_box(st_stone, Vector3(0.0, 0.275, 0.0), Vector3(2.40, 0.55, 2.40), vc_stone_bot, vc_stone_top)
	ArchPrimitivesScript.add_box(st_stone, Vector3(0.0, 0.825, 0.0), Vector3(1.70, 0.55, 1.70), vc_stone_bot, vc_stone_top)

	# Surface 1: Dark-metal collar, 4 grounding cage struts & top armored cap
	ArchPrimitivesScript.add_cylinder(
		st_metal,
		Vector3(0.0, 1.10, 0.0),
		0.72,
		0.68,
		0.25,
		16,
		false,
		true,
		vc_metal_bot,
		vc_metal_top
	)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			ArchPrimitivesScript.add_box(
				st_metal,
				Vector3(sx * 0.56, 2.50, sz * 0.56),
				Vector3(0.12, 2.30, 0.12),
				vc_metal_bot,
				vc_metal_top
			)
	ArchPrimitivesScript.add_cylinder(
		st_metal,
		Vector3(0.0, 3.65, 0.0),
		0.86,
		0.32,
		0.34,
		16,
		true,
		true,
		vc_metal_bot,
		vc_metal_top
	)

	# Surface 2: 4 Flared ceramic/titanium cyber-corrupted high-voltage insulator discs
	for disc_y: float in [1.50, 2.02, 2.54, 3.06]:
		ArchPrimitivesScript.add_cylinder(
			st_cyber,
			Vector3(0.0, disc_y, 0.0),
			0.64,
			0.48,
			0.24,
			16,
			true,
			true,
			vc_cyber_bot,
			vc_cyber_top
		)

	# Surface 3: Glowing Old Gold resonance energy core cylinder (Y = 1.35..3.65m, open caps)
	ArchPrimitivesScript.add_cylinder(
		st_core,
		Vector3(0.0, 1.35, 0.0),
		0.34,
		0.34,
		2.30,
		16,
		false,
		false,
		vc_core,
		vc_core
	)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(
		st_stone, MaterialLibraryScript.get_indiana_limestone(&"default"), null, false
	)
	mesh = ArchPrimitivesScript.commit_surface(
		st_metal, MaterialLibraryScript.get_dark_metal(), mesh, false
	)
	mesh = ArchPrimitivesScript.commit_surface(
		st_cyber, MaterialLibraryScript.get_cyber_corruption(0.85, 7.5), mesh, false
	)
	mesh = ArchPrimitivesScript.commit_surface(
		st_core, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.76, 0.16, 1.0), 6.5), mesh, true, 45.0
	)
	return mesh


# ==============================================================================
# Custom-UV Dual-Aperture Volumetric Panopticon Searchlight Beacon
# ==============================================================================

static func _build_panopticon_beam_rig(root: Node3D) -> void:
	var eye_socket: Marker3D = ArchPrimitivesScript.add_socket(
		root,
		"Socket_PanopticonEye",
		PANOPTICON_EYE_POS
	)
	var beam_pivot: Marker3D = ArchPrimitivesScript.add_socket(
		eye_socket,
		"Socket_VolumetricBeam",
		Vector3.ZERO,
		Vector3(0.0, BEAM_INITIAL_YAW_DEG, 0.0)
	)

	# Bake the -17.0 deg downward pitch directly into the custom-UV frustum mesh so
	# local AABB corners never inflate Y_max above 52.35m under pure Y-axis sweep rotation!
	var beam_mesh: ArrayMesh = _build_volumetric_beam_cone_mesh()

	var primary_cone: MeshInstance3D = ArchPrimitivesScript.create_mesh_instance(
		"VolumetricBeamMesh",
		beam_mesh,
		Vector3.ZERO,
		beam_pivot
	)
	primary_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	primary_cone.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	# Symmetric opposing counter-lobe (pure 180 deg Y yaw) guarantees center_xz == (0, 0)
	var counter_cone: MeshInstance3D = ArchPrimitivesScript.create_mesh_instance(
		"VolumetricBeamCounterCone",
		beam_mesh,
		Vector3.ZERO,
		beam_pivot
	)
	counter_cone.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	counter_cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	counter_cone.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


static func _build_volumetric_beam_cone_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var pitch_basis := Basis(Vector3.RIGHT, deg_to_rad(BEAM_PITCH_DEG))
	var dr: float = BEAM_FAR_RADIUS - BEAM_APEX_RADIUS
	var inv_slant: float = 1.0 / sqrt(BEAM_LENGTH * BEAM_LENGTH + dr * dr)
	var vcol: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.85, 0.0)

	var cols: int = BEAM_RADIAL_SEGS + 1
	var rings: int = BEAM_AXIAL_RINGS + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	verts.resize(cols * rings)
	norms.resize(cols * rings)
	uvs.resize(cols * rings)

	for j: int in range(rings):
		var v: float = float(j) / float(BEAM_AXIAL_RINGS)
		var z_c: float = BEAM_START_Z - v * BEAM_LENGTH
		var rad: float = lerpf(BEAM_APEX_RADIUS, BEAM_FAR_RADIUS, v)
		for i: int in range(cols):
			var u: float = float(i) / float(BEAM_RADIAL_SEGS)
			var ang: float = TAU * u
			var ca: float = 1.0 if i == BEAM_RADIAL_SEGS else cos(ang)
			var sa: float = 0.0 if i == BEAM_RADIAL_SEGS else sin(ang)

			var p_local := Vector3(rad * ca, rad * sa, z_c)
			var n_local := Vector3(ca * BEAM_LENGTH, sa * BEAM_LENGTH, dr) * inv_slant
			var idx: int = j * cols + i
			verts[idx] = pitch_basis * p_local
			norms[idx] = (pitch_basis * n_local).normalized()
			uvs[idx] = Vector2(u, v)

	# Emit open frustum quads with Godot 4 CW outward winding ((v2 - v0).cross(v1 - v0) == +n)
	for j: int in range(BEAM_AXIAL_RINGS):
		for i: int in range(BEAM_RADIAL_SEGS):
			var i00: int = j * cols + i
			var i10: int = j * cols + (i + 1)
			var i11: int = (j + 1) * cols + (i + 1)
			var i01: int = (j + 1) * cols + i

			# Triangle 1: (p00, p10, p11)
			st.set_normal(norms[i00])
			st.set_uv(uvs[i00])
			st.set_color(vcol)
			st.add_vertex(verts[i00])
			st.set_normal(norms[i10])
			st.set_uv(uvs[i10])
			st.set_color(vcol)
			st.add_vertex(verts[i10])
			st.set_normal(norms[i11])
			st.set_uv(uvs[i11])
			st.set_color(vcol)
			st.add_vertex(verts[i11])

			# Triangle 2: (p00, p11, p01)
			st.set_normal(norms[i00])
			st.set_uv(uvs[i00])
			st.set_color(vcol)
			st.add_vertex(verts[i00])
			st.set_normal(norms[i11])
			st.set_uv(uvs[i11])
			st.set_color(vcol)
			st.add_vertex(verts[i11])
			st.set_normal(norms[i01])
			st.set_uv(uvs[i01])
			st.set_color(vcol)
			st.add_vertex(verts[i01])

	st.index()
	var mesh: ArrayMesh = st.commit()
	if mesh != null and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, MaterialLibraryScript.get_volumetric_beam(false))
	return mesh


# ==============================================================================
# Zero-Shadow Architectural Accent Lights & Pier Uplights (Explicit 110/40m Fade)
# ==============================================================================

static func _build_accent_lights(root: Node3D) -> void:
	var belfry_light := OmniLight3D.new()
	belfry_light.name = "BelfryInteriorLight"
	belfry_light.position = Vector3(0.0, 42.6, 0.0)
	belfry_light.light_color = Color(1.0, 0.78, 0.44, 1.0)
	belfry_light.light_energy = 2.4
	belfry_light.light_volumetric_fog_energy = 0.65
	belfry_light.omni_range = 18.0
	belfry_light.omni_attenuation = 1.55
	belfry_light.shadow_enabled = false
	belfry_light.distance_fade_enabled = true
	belfry_light.distance_fade_begin = 110.0
	belfry_light.distance_fade_length = 40.0
	root.add_child(belfry_light)

	var eye_light := OmniLight3D.new()
	eye_light.name = "PanopticonEyeGlowLight"
	eye_light.position = PANOPTICON_EYE_POS
	eye_light.light_color = Color(1.0, 0.22, 0.14, 1.0)
	eye_light.light_energy = 2.8
	eye_light.light_volumetric_fog_energy = 0.75
	eye_light.omni_range = 22.0
	eye_light.omni_attenuation = 1.55
	eye_light.shadow_enabled = false
	eye_light.distance_fade_enabled = true
	eye_light.distance_fade_begin = 110.0
	eye_light.distance_fade_length = 40.0
	root.add_child(eye_light)

	var arch_light := OmniLight3D.new()
	arch_light.name = "UnderArchWarmGlow"
	arch_light.position = Vector3(0.0, 5.5, 0.0)
	arch_light.light_color = Color(1.0, 0.80, 0.52, 1.0)
	arch_light.light_energy = 1.05
	arch_light.light_volumetric_fog_energy = 0.40
	arch_light.omni_range = 9.5
	arch_light.omni_attenuation = 2.0
	arch_light.shadow_enabled = false
	arch_light.distance_fade_enabled = true
	arch_light.distance_fade_begin = 110.0
	arch_light.distance_fade_length = 40.0
	root.add_child(arch_light)

	# 4 upward-aimed architectural pier uplights grazing Indiana limestone & red-brick shaft
	# with zero wet-puddle floor spill and explicit 110/40m distance fade.
	var uplight_specs: Array[Array] = [
		["BellTowerPierUplight_NW", Vector3(-5.2, 1.2, -5.2), Vector3(-2.5, 22.0, -2.5)],
		["BellTowerPierUplight_NE", Vector3(5.2, 1.2, -5.2), Vector3(2.5, 22.0, -2.5)],
		["BellTowerPierUplight_SW", Vector3(-5.2, 1.2, 5.2), Vector3(-2.5, 22.0, 2.5)],
		["BellTowerPierUplight_SE", Vector3(5.2, 1.2, 5.2), Vector3(2.5, 22.0, 2.5)],
	]
	for u_spec: Array in uplight_specs:
		var spot := SpotLight3D.new()
		spot.name = String(u_spec[0])
		var u_pos: Vector3 = u_spec[1] as Vector3
		var u_target: Vector3 = u_spec[2] as Vector3
		spot.transform = Transform3D(Basis.IDENTITY, u_pos).looking_at(u_target, Vector3.UP)
		spot.light_color = Color(1.0, 0.78, 0.46, 1.0)
		spot.light_energy = 2.2
		spot.light_volumetric_fog_energy = 0.25
		spot.spot_angle = 36.0
		spot.spot_range = 28.0
		spot.spot_attenuation = 1.35
		spot.shadow_enabled = false
		spot.distance_fade_enabled = true
		spot.distance_fade_begin = 110.0
		spot.distance_fade_length = 40.0
		root.add_child(spot)


# ==============================================================================
# Internal Zero-Z-Fighting Procedural Geometry Helpers (Godot 4 CW Outward)
# ==============================================================================

static func _emit_quad_cw(
	st: SurfaceTool,
	p00: Vector3, uv00: Vector2, c00: Color,
	p10: Vector3, uv10: Vector2, c10: Color,
	p11: Vector3, uv11: Vector2, c11: Color,
	p01: Vector3, uv01: Vector2, c01: Color,
	desired_normal: Vector3
) -> void:
	var g1: Vector3 = (p11 - p00).cross(p10 - p00)
	var g2: Vector3 = (p01 - p00).cross(p11 - p00)
	var ref_g: Vector3 = g1 if g1.length_squared() >= g2.length_squared() else g2
	if ref_g.length_squared() <= 1e-10:
		return
	var flip: bool = ref_g.dot(desired_normal) < 0.0
	if g1.length_squared() > 1e-10:
		_emit_tri_raw(st, p00, uv00, c00, p10, uv10, c10, p11, uv11, c11, flip)
	if g2.length_squared() > 1e-10:
		_emit_tri_raw(st, p00, uv00, c00, p11, uv11, c11, p01, uv01, c01, flip)


static func _emit_tri_raw(
	st: SurfaceTool,
	a: Vector3, uva: Vector2, ca: Color,
	b: Vector3, uvb: Vector2, cb: Color,
	c: Vector3, uvc: Vector2, cc: Color,
	flip: bool
) -> void:
	if not flip:
		st.set_uv(uva)
		st.set_color(ca)
		st.add_vertex(a)
		st.set_uv(uvb)
		st.set_color(cb)
		st.add_vertex(b)
		st.set_uv(uvc)
		st.set_color(cc)
		st.add_vertex(c)
	else:
		st.set_uv(uva)
		st.set_color(ca)
		st.add_vertex(a)
		st.set_uv(uvc)
		st.set_color(cc)
		st.add_vertex(c)
		st.set_uv(uvb)
		st.set_color(cb)
		st.add_vertex(b)


static func _add_open_bottom_annulus(
	st: SurfaceTool,
	center_xz: Vector3,
	r_in: float,
	r_out: float,
	y_bot: float,
	y_top: float,
	segs: int,
	vc_bot: Color,
	vc_top: Color
) -> void:
	var h: float = y_top - y_bot
	var circ_out: float = TAU * r_out
	var circ_in: float = TAU * r_in
	var rw: float = r_out - r_in
	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)
		var mid_r := Vector3(cos(0.5 * (a0 + a1)), 0.0, sin(0.5 * (a0 + a1)))

		var ob0 := Vector3(center_xz.x + r_out * c0, y_bot, center_xz.z + r_out * s0)
		var ob1 := Vector3(center_xz.x + r_out * c1, y_bot, center_xz.z + r_out * s1)
		var ot0 := Vector3(center_xz.x + r_out * c0, y_top, center_xz.z + r_out * s0)
		var ot1 := Vector3(center_xz.x + r_out * c1, y_top, center_xz.z + r_out * s1)

		var ib0 := Vector3(center_xz.x + r_in * c0, y_bot, center_xz.z + r_in * s0)
		var ib1 := Vector3(center_xz.x + r_in * c1, y_bot, center_xz.z + r_in * s1)
		var it0 := Vector3(center_xz.x + r_in * c0, y_top, center_xz.z + r_in * s0)
		var it1 := Vector3(center_xz.x + r_in * c1, y_top, center_xz.z + r_in * s1)

		var uo0: float = circ_out * float(i) / float(segs)
		var uo1: float = circ_out * float(i + 1) / float(segs)
		var ui0: float = circ_in * float(i) / float(segs)
		var ui1: float = circ_in * float(i + 1) / float(segs)

		# Outer wall (+r)
		_emit_quad_cw(st, ob0, Vector2(uo0, 0.0), vc_bot, ob1, Vector2(uo1, 0.0), vc_bot, ot1, Vector2(uo1, h), vc_top, ot0, Vector2(uo0, h), vc_top, mid_r)
		# Inner wall (-r)
		_emit_quad_cw(st, ib1, Vector2(ui1, 0.0), vc_bot, ib0, Vector2(ui0, 0.0), vc_bot, it0, Vector2(ui0, h), vc_top, it1, Vector2(ui1, h), vc_top, -mid_r)
		# Top flat (+Y)
		_emit_quad_cw(st, it0, Vector2(ui0, 0.0), vc_top, it1, Vector2(ui1, 0.0), vc_top, ot1, Vector2(uo1, rw), vc_top, ot0, Vector2(uo0, rw), vc_top, Vector3.UP)


static func _add_oriented_tapered_strut(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	bot_size: Vector2,
	top_size: Vector2,
	vc_bot: Color,
	vc_top: Color
) -> void:
	var diff: Vector3 = p1 - p0
	var length: float = diff.length()
	if length <= 1e-4:
		return
	var y_axis: Vector3 = diff / length
	var ref: Vector3 = Vector3.UP if absf(y_axis.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x_axis: Vector3 = ref.cross(y_axis).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	var basis := Basis(x_axis, y_axis, z_axis)
	ArchPrimitivesScript.add_tapered_prism(st, p0, bot_size, top_size, length, vc_bot, vc_top, 1.0, basis)


static func _add_polygonal_ring(
	st: SurfaceTool,
	center: Vector3,
	r_major: float,
	tube_radial: float,
	tube_axial: float,
	segs: int,
	ring_basis: Basis,
	vc: Color
) -> void:
	# Seamless closed 4-sided polygonal torus ring (zero internal end-caps, zero Z-fighting)
	var hr: float = 0.5 * tube_radial
	var ha: float = 0.5 * tube_axial
	var prof: Array[Vector2] = [
		Vector2(hr, -ha),
		Vector2(hr, ha),
		Vector2(-hr, ha),
		Vector2(-hr, -ha),
	]
	var prof_n: Array[Vector2] = [
		Vector2(1.0, 0.0),
		Vector2(0.0, 1.0),
		Vector2(-1.0, 0.0),
		Vector2(0.0, -1.0),
	]
	var circ: float = TAU * r_major
	var side_lens: PackedFloat32Array = PackedFloat32Array([tube_axial, tube_radial, tube_axial, tube_radial])

	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var r0 := Vector3(cos(a0), sin(a0), 0.0)
		var r1 := Vector3(cos(a1), sin(a1), 0.0)
		var r_mid := Vector3(cos(0.5 * (a0 + a1)), sin(0.5 * (a0 + a1)), 0.0)
		var u0: float = circ * float(i) / float(segs)
		var u1: float = circ * float(i + 1) / float(segs)

		for f: int in range(4):
			var fn_idx: int = (f + 1) % 4
			var pr0: Vector2 = prof[f]
			var pr1: Vector2 = prof[fn_idx]
			var p00: Vector3 = center + ring_basis * (r0 * (r_major + pr0.x) + Vector3(0.0, 0.0, pr0.y))
			var p10: Vector3 = center + ring_basis * (r1 * (r_major + pr0.x) + Vector3(0.0, 0.0, pr0.y))
			var p11: Vector3 = center + ring_basis * (r1 * (r_major + pr1.x) + Vector3(0.0, 0.0, pr1.y))
			var p01: Vector3 = center + ring_basis * (r0 * (r_major + pr1.x) + Vector3(0.0, 0.0, pr1.y))
			var des_n: Vector3 = ring_basis * (r_mid * prof_n[f].x + Vector3(0.0, 0.0, prof_n[f].y))
			var sl: float = side_lens[f]
			_emit_quad_cw(
				st,
				p00, Vector2(u0, 0.0), vc,
				p10, Vector2(u1, 0.0), vc,
				p11, Vector2(u1, sl), vc,
				p01, Vector2(u0, sl), vc,
				des_n
			)


static func _add_uv_sphere(
	st: SurfaceTool,
	center: Vector3,
	radius: float,
	lon_segs: int,
	lat_segs: int,
	vc: Color
) -> void:
	for j: int in range(lat_segs):
		var phi0: float = PI * float(j) / float(lat_segs)
		var phi1: float = PI * float(j + 1) / float(lat_segs)
		var y0: float = cos(phi0)
		var r0: float = sin(phi0)
		var y1: float = cos(phi1)
		var r1: float = sin(phi1)
		var v0: float = float(j) / float(lat_segs)
		var v1: float = float(j + 1) / float(lat_segs)

		for i: int in range(lon_segs):
			var th0: float = TAU * float(i) / float(lon_segs)
			var th1: float = TAU * float(i + 1) / float(lon_segs)
			var u0: float = float(i) / float(lon_segs)
			var u1: float = float(i + 1) / float(lon_segs)

			var p00: Vector3 = center + Vector3(r0 * cos(th0), y0, r0 * sin(th0)) * radius
			var p10: Vector3 = center + Vector3(r0 * cos(th1), y0, r0 * sin(th1)) * radius
			var p11: Vector3 = center + Vector3(r1 * cos(th1), y1, r1 * sin(th1)) * radius
			var p01: Vector3 = center + Vector3(r1 * cos(th0), y1, r1 * sin(th0)) * radius

			if j == 0:
				var des_t: Vector3 = ((p00 + p11 + p01) / 3.0 - center).normalized()
				var gn: Vector3 = (p01 - p00).cross(p11 - p00)
				_emit_tri_raw(st, p00, Vector2(0.5 * (u0 + u1), v0), vc, p11, Vector2(u1, v1), vc, p01, Vector2(u0, v1), vc, gn.dot(des_t) < 0.0)
			elif j == lat_segs - 1:
				var des_b: Vector3 = ((p00 + p10 + p11) / 3.0 - center).normalized()
				var gn2: Vector3 = (p11 - p00).cross(p10 - p00)
				_emit_tri_raw(st, p00, Vector2(u0, v0), vc, p10, Vector2(u1, v0), vc, p11, Vector2(0.5 * (u0 + u1), v1), vc, gn2.dot(des_b) < 0.0)
			else:
				var des_m: Vector3 = ((p00 + p10 + p11 + p01) * 0.25 - center).normalized()
				_emit_quad_cw(
					st,
					p00, Vector2(u0, v0), vc,
					p10, Vector2(u1, v0), vc,
					p11, Vector2(u1, v1), vc,
					p01, Vector2(u0, v1), vc,
					des_m
				)


# ==============================================================================
# Autoload-Safe Hero .glb Loader & Strict Descendant Sanitizers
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


static func _sanitize_tower_crown_glb(crown_root: Node3D) -> void:
	var forbidden: Array[String] = [
		"plaza",
		"pad",
		"ground",
		"coupler",
		"resonance",
		"relay",
		"beam",
		"cone",
		"hatch",
	]
	var mesh_idx: int = 0
	var aux_idx: int = 0
	var stack: Array[Node] = []
	for ch: Node in crown_root.get_children():
		stack.append(ch)
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch: Node in cur.get_children():
			stack.append(ch)
		var lower: String = String(cur.name).to_lower()
		if lower == "socket_panopticoneye":
			cur.name = "CrownEyeAnchor"
			continue
		if lower == "socket_volumetricbeam":
			cur.name = "CrownBeamAnchor"
			continue
		if lower.begins_with("socket_"):
			cur.name = "CrownAnchor_%d" % aux_idx
			aux_idx += 1
			continue
		var has_forbidden: bool = false
		for tok: String in forbidden:
			if lower.contains(tok):
				has_forbidden = true
				break
		if has_forbidden:
			if cur is MeshInstance3D:
				cur.name = "TowerCrownMesh_%d" % mesh_idx
				mesh_idx += 1
			else:
				cur.name = "CrownAnchor_%d" % aux_idx
				aux_idx += 1


static func _sanitize_coupler_glb(coupler_root: Node3D, idx: int) -> void:
	var mesh_idx: int = 0
	var aux_idx: int = 0
	var stack: Array[Node] = []
	for ch: Node in coupler_root.get_children():
		stack.append(ch)
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		for ch: Node in cur.get_children():
			stack.append(ch)
		if cur is MeshInstance3D:
			cur.name = "PlazaPadMesh_%d_%d" % [idx, mesh_idx]
			mesh_idx += 1
		else:
			cur.name = "PlazaPadAnchor_%d_%d" % [idx, aux_idx]
			aux_idx += 1
