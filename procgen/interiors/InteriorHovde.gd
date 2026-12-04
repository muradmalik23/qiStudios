class_name InteriorHovde
extends RefCounted
## Procedural multi-tier interior generator for Hovde Hall of Administration
## (Squad 2E — Executive Rotunda, Twin Grand Staircases, Registrar & Admissions
## Wings, and 2F President & Provost Executive Suite).
##
## Tiers:
##   Tier 0: Exterior portal frames/reveals + threshold slabs + canonical sockets
##           (1 merged MeshInstance3D, 0 Light3D, 0 ReflectionProbe, 0 MultiMesh).
##   Tier 1: Vestibules + 2-Story Octagonal Indiana Limestone & Terrazzo Rotunda +
##           Bronze 1869 Purdue Griffon Seal + Twin Symmetric Honed-Limestone Grand
##           Staircases + 2F Octagonal Mezzanine Balcony + 1 ReflectionProbe
##           (<= 7 MeshInstance3D, 0 Light3D).
##   Tier 2: Full interior with 1F East Registrar & West Admissions Wings + 2F
##           President & Provost Executive Suite + AURELIUS KPI Display + MultiMesh
##           props + 8 shadowless distance-faded Light3D nodes.

const InteriorKitScript = preload("res://procgen/InteriorKit.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")
const HackableTerminalScript = preload("res://entities/interactables/HackableTerminal.gd")

const BOILERKEY_DOOR_SCENE_PATH: String = "res://entities/interactables/BoilerKeyDoor.tscn"
const AUDIO_LOG_SCENE_PATH: String = "res://entities/interactables/BrightspaceAudioLog.tscn"
const HACKABLE_TERMINAL_SCENE_PATH: String = "res://entities/interactables/HackableTerminal.tscn"

const BUILDING_ID: StringName = &"hovde"
const DISPLAY_NAME: String = "Hovde Hall · Executive Administration Rotunda"
const CANONICAL_WORLD_POS: Vector3 = Vector3(-25.0, 0.0, -135.0)
const CANONICAL_YAW_DEG: float = 0.0
const INTERIOR_BOUNDS_LOCAL: AABB = AABB(Vector3(-30.0, -0.5, -16.2), Vector3(60.0, 13.0, 32.4))

const WALL_T: float = 0.45
const SLAB_1F_T: float = 0.40
const SLAB_2F_T: float = 0.36
const FLOOR_1F_Y: float = 0.00
const FLOOR_2F_Y: float = 5.20
const PAVILION_HALF_SPAN: float = 13.60
const PAVILION_CEIL_Y: float = 11.20

const SOCKET_DOOR_PRESIDENT: StringName = &"Socket_Door_Hovde_PresidentSuite"
const SOCKET_LOG_BS08: StringName = &"Socket_Log_BS08"
const SOCKET_EXEC_TERMINAL: StringName = &"Socket_HovdeExecutiveTerminal"


# ==============================================================================
# 1. Public Static Interface
# ==============================================================================

static func build(tier: int = 2, mode: StringName = &"standalone") -> Node3D:
	return build_interior(tier, mode)


static func build_interior(tier: int = 2, mode: StringName = &"standalone") -> Node3D:
	var clamped_tier: int = clampi(tier, 0, 2)
	var root := Node3D.new()
	root.name = "Interior_Hovde"
	root.position = Vector3.ZERO

	var portals: Array[Dictionary] = get_portal_specs()
	root.set_meta(&"building_id", BUILDING_ID)
	root.set_meta(&"display_name", DISPLAY_NAME)
	root.set_meta(&"tier", clamped_tier)
	root.set_meta(&"mode", mode)
	root.set_meta(&"canonical_world_pos", CANONICAL_WORLD_POS)
	root.set_meta(&"canonical_yaw_deg", CANONICAL_YAW_DEG)
	root.set_meta(&"interior_bounds_local", INTERIOR_BOUNDS_LOCAL)
	root.set_meta(&"portal_specs", portals)

	var geom_root := Node3D.new()
	geom_root.name = "StaticGeometry"
	root.add_child(geom_root)

	var col_root := Node3D.new()
	col_root.name = "Colliders"
	root.add_child(col_root)
	InteriorKitScript.ensure_static_body(col_root, "HovdeStaticBody")

	var sockets_root := Node3D.new()
	sockets_root.name = "Sockets"
	root.add_child(sockets_root)

	var buckets: InteriorKitScript.SurfaceBucketSet = InteriorKitScript.create_bucket_set()

	if clamped_tier == 0:
		_build_tier0_portal_shell(buckets, col_root, sockets_root)
		buckets.commit_to_single_multimaterial_mesh(geom_root, "Hovde_Tier0_PortalShell")
	else:
		var include_tier2: bool = (clamped_tier >= 2)
		_build_central_pavilion_and_rotunda(buckets, col_root, sockets_root, include_tier2)
		_build_twin_grand_staircases(buckets, col_root)
		_build_mezzanine_balcony_and_octagon_void(buckets, col_root)
		_build_president_suite_partition_and_sockets(buckets, col_root, sockets_root)

		if include_tier2:
			_build_east_registrar_wing(buckets, col_root)
			_build_west_admissions_wing(buckets, col_root)
			_build_president_executive_chamber(buckets, col_root)

		buckets.commit_buckets(geom_root, "Hovde")

		var probes_root := Node3D.new()
		probes_root.name = "Probes"
		root.add_child(probes_root)
		InteriorKitScript.add_interior_reflection_probe(
			probes_root,
			"Hovde_Rotunda_ReflectionProbe",
			Vector3(0.0, 5.60, 0.0),
			Vector3(58.0, 12.6, 30.0),
			Color(0.28, 0.25, 0.21),
			0.68
		)

		if include_tier2:
			var props_root := Node3D.new()
			props_root.name = "Props"
			root.add_child(props_root)
			_spawn_tier2_multimesh_props(props_root, col_root)

			var lights_root := Node3D.new()
			lights_root.name = "Lights"
			root.add_child(lights_root)
			_spawn_tier2_lights(lights_root)

	InteriorKitScript.sanitize_interior_hierarchy(root)
	_enforce_light_budgets(root)
	return root


static func get_building_metadata() -> Dictionary:
	return {
		"building_id": BUILDING_ID,
		"display_name": DISPLAY_NAME,
		"canonical_world_pos": CANONICAL_WORLD_POS,
		"canonical_yaw_deg": CANONICAL_YAW_DEG,
		"interior_bounds_local": INTERIOR_BOUNDS_LOCAL,
		"has_basement": false,
		"portals": get_portal_specs(),
	}


static func get_portal_specs() -> Array[Dictionary]:
	var south_local := Vector3(0.0, 0.0, 13.825)
	var north_local := Vector3(0.0, 0.0, -13.825)
	var specs: Array[Dictionary] = [
		{
			"portal_id": &"Portal_South_Portico",
			"id": &"Portal_South_Portico",
			"socket_name": "Portal_South_Portico",
			"label": "Hovde Hall · South Executive Portico",
			"local_pos": south_local,
			"position": south_local,
			"world_pos": CANONICAL_WORLD_POS + south_local,
			"outward_normal": Vector3(0.0, 0.0, 1.0),
			"inward_normal": Vector3(0.0, 0.0, -1.0),
			"normal": Vector3(0.0, 0.0, 1.0),
			"width": 3.80,
			"height": 3.60,
			"size": Vector2(3.80, 3.60),
			"wall_thickness": WALL_T,
			"for_boilerkey_door": false,
		},
		{
			"portal_id": &"Portal_North_Mall",
			"id": &"Portal_North_Mall",
			"socket_name": "Portal_North_Mall",
			"label": "Hovde Hall · North Engineering Mall Entrance",
			"local_pos": north_local,
			"position": north_local,
			"world_pos": CANONICAL_WORLD_POS + north_local,
			"outward_normal": Vector3(0.0, 0.0, -1.0),
			"inward_normal": Vector3(0.0, 0.0, 1.0),
			"normal": Vector3(0.0, 0.0, -1.0),
			"width": 3.40,
			"height": 3.40,
			"size": Vector2(3.40, 3.40),
			"wall_thickness": WALL_T,
			"for_boilerkey_door": false,
		},
	]
	return specs


static func mount_interactables(interior_root: Node3D) -> Array[Node3D]:
	var mounted: Array[Node3D] = []
	if not is_instance_valid(interior_root) or not (interior_root is Node3D):
		return mounted

	var interactables_parent: Node3D = null
	var existing_parent: Node = interior_root.get_node_or_null("Interactables")
	if is_instance_valid(existing_parent) and existing_parent is Node3D:
		interactables_parent = existing_parent as Node3D
	else:
		interactables_parent = Node3D.new()
		interactables_parent.name = "Interactables"
		interior_root.add_child(interactables_parent)

	var sockets_node: Node3D = null
	var raw_sockets: Node = interior_root.get_node_or_null("Sockets")
	if is_instance_valid(raw_sockets) and raw_sockets is Node3D:
		sockets_node = raw_sockets as Node3D

	# 1. Door_Hovde_PresidentSuite (BoilerKeyDoor)
	var door_node: Node3D = null
	var existing_door: Node = interactables_parent.get_node_or_null("Door_Hovde_PresidentSuite")
	if is_instance_valid(existing_door) and existing_door is Node3D:
		door_node = existing_door as Node3D
	else:
		var door_scene: PackedScene = load(BOILERKEY_DOOR_SCENE_PATH) as PackedScene
		if door_scene != null:
			var door_inst: Node3D = door_scene.instantiate() as Node3D
			if is_instance_valid(door_inst) and door_inst is Node3D:
				door_inst.name = "Door_Hovde_PresidentSuite"
				if door_inst.has_method(&"configure_door"):
					door_inst.call(
						&"configure_door",
						&"Door_Hovde_PresidentSuite",
						true,
						&"",
						"Hovde 2F · President & Provost Executive Suite"
					)
				var door_marker: Marker3D = _find_socket_marker(sockets_node, "Socket_Door_Hovde_PresidentSuite")
				door_node = InteriorKitScript.mount_boilerkey_door(door_inst, door_marker, interactables_parent)
				if door_marker == null and is_instance_valid(door_node) and door_node is Node3D:
					var fb_door_basis := Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD)
					door_node.transform = Transform3D(fb_door_basis, Vector3(0.0, FLOOR_2F_Y, 6.80))
	if is_instance_valid(door_node) and door_node is Node3D:
		mounted.append(door_node)

	# 2. Log_BS08 (BrightspaceAudioLog)
	var log_node: Node3D = null
	var existing_log: Node = interactables_parent.get_node_or_null("Log_BS08")
	if is_instance_valid(existing_log) and existing_log is Node3D:
		log_node = existing_log as Node3D
	else:
		var log_scene: PackedScene = load(AUDIO_LOG_SCENE_PATH) as PackedScene
		if log_scene != null:
			var log_inst: Node3D = log_scene.instantiate() as Node3D
			if is_instance_valid(log_inst) and log_inst is Node3D:
				log_inst.name = "Log_BS08"
				log_inst.set(&"log_id", &"LOG_BS_08")
				var log_marker: Marker3D = _find_socket_marker(sockets_node, "Socket_Log_BS08")
				var fb_log_xf := Transform3D(Basis.IDENTITY, Vector3(4.20, FLOOR_2F_Y, 10.30))
				_mount_node_at_socket(log_inst, log_marker, interactables_parent, fb_log_xf)
				log_node = log_inst
	if is_instance_valid(log_node) and log_node is Node3D:
		mounted.append(log_node)

	# 3. HovdeExecutiveTerminal (HackableTerminal)
	var term_node: Node3D = null
	var existing_term: Node = interactables_parent.get_node_or_null("HovdeExecutiveTerminal")
	if is_instance_valid(existing_term) and existing_term is Node3D:
		term_node = existing_term as Node3D
	else:
		var term_scene: PackedScene = load(HACKABLE_TERMINAL_SCENE_PATH) as PackedScene
		if term_scene != null:
			var term_inst: Node3D = term_scene.instantiate() as Node3D
			if is_instance_valid(term_inst) and term_inst is Node3D:
				term_inst.name = "HovdeExecutiveTerminal"
				term_inst.set(&"terminal_id", &"Term_Hovde_ExecutiveKPI")
				term_inst.set(&"terminal_type", &"relay")
				term_inst.set(&"display_name", "Hovde 2F · AURELIUS Retention KPI Console")
				var term_marker: Marker3D = _find_socket_marker(sockets_node, "Socket_HovdeExecutiveTerminal")
				var fb_term_xf := Transform3D(Basis(Vector3.UP, PI), Vector3(7.80, FLOOR_2F_Y, 12.10))
				_mount_node_at_socket(term_inst, term_marker, interactables_parent, fb_term_xf)
				term_node = term_inst
	if is_instance_valid(term_node) and term_node is Node3D:
		mounted.append(term_node)

	InteriorKitScript.sanitize_interior_hierarchy(interior_root)
	_enforce_light_budgets(interior_root)
	return mounted


static func clear_cache() -> void:
	InteriorKitScript.clear_cache()
	MaterialLibraryScript.clear_cache()
	HackableTerminalScript.clear_cache()


# ==============================================================================
# 2. Tier 0 — Exterior Portal Shell & Threshold Aprons
# ==============================================================================

static func _build_tier0_portal_shell(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	sockets_root: Node3D
) -> void:
	_add_portal_threshold_aprons(buckets, col_root)

	# South Portico portal frame + recessed vestibule shadowbox reveal
	InteriorKitScript.add_portal_frame_and_reveals(
		buckets,
		col_root,
		sockets_root,
		Vector3(0.0, FLOOR_1F_Y, 13.825),
		Vector3(0.0, 0.0, -1.0),
		3.80,
		3.60,
		WALL_T,
		false,
		&"Portal_South_Portico"
	)

	# North Mall portal frame + recessed vestibule shadowbox reveal
	InteriorKitScript.add_portal_frame_and_reveals(
		buckets,
		col_root,
		sockets_root,
		Vector3(0.0, FLOOR_1F_Y, -13.825),
		Vector3(0.0, 0.0, 1.0),
		3.40,
		3.40,
		WALL_T,
		false,
		&"Portal_North_Mall"
	)

	var st_stone: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"default")
	)
	# Flanking portal masonry piers & upper lintels in Tier 0 (offset 2mm outside 0.10m portal casing)
	InteriorKitScript.add_solid_aabb(st_stone, Vector3(-3.40, 0.00, 13.60), Vector3(-2.002, 3.722, 14.05))
	InteriorKitScript.add_solid_aabb(st_stone, Vector3(2.002, 0.00, 13.60), Vector3(3.40, 3.722, 14.05))
	InteriorKitScript.add_solid_aabb(st_stone, Vector3(-3.40, 3.722, 13.60), Vector3(3.40, 4.10, 14.05))

	InteriorKitScript.add_solid_aabb(st_stone, Vector3(-3.40, 0.00, -14.05), Vector3(-1.802, 3.522, -13.60))
	InteriorKitScript.add_solid_aabb(st_stone, Vector3(1.802, 0.00, -14.05), Vector3(3.40, 3.522, -13.60))
	InteriorKitScript.add_solid_aabb(st_stone, Vector3(-3.40, 3.522, -14.05), Vector3(3.40, 3.90, -13.60))

	# Ensure all 2F interactable sockets also exist in Tier 0
	var door_basis := Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD)
	_ensure_socket_marker(sockets_root, String(SOCKET_DOOR_PRESIDENT), Transform3D(door_basis, Vector3(0.0, FLOOR_2F_Y, 6.80)))
	_ensure_socket_marker(sockets_root, String(SOCKET_LOG_BS08), Transform3D(Basis.IDENTITY, Vector3(4.20, FLOOR_2F_Y, 10.30)))
	_ensure_socket_marker(sockets_root, String(SOCKET_EXEC_TERMINAL), Transform3D(Basis(Vector3.UP, PI), Vector3(7.80, FLOOR_2F_Y, 12.10)))


static func _add_portal_threshold_aprons(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var st_apron: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	)
	# South threshold apron: X in [-3.40, +3.40], Z in [+13.60, +16.00], Y in [-0.40, 0.00]
	InteriorKitScript.add_solid_aabb(
		st_apron,
		Vector3(-3.40, -SLAB_1F_T, 13.60),
		Vector3(3.40, FLOOR_1F_Y, 16.00),
		1.0,
		0.82,
		0.97
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"Floor_ThresholdApron_South",
		Vector3(-3.40, -SLAB_1F_T, 13.60),
		Vector3(3.40, FLOOR_1F_Y, 16.00)
	)

	# North threshold apron: X in [-3.40, +3.40], Z in [-16.00, -13.60], Y in [-0.40, 0.00]
	InteriorKitScript.add_solid_aabb(
		st_apron,
		Vector3(-3.40, -SLAB_1F_T, -16.00),
		Vector3(3.40, FLOOR_1F_Y, -13.60),
		1.0,
		0.82,
		0.97
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"Floor_ThresholdApron_North",
		Vector3(-3.40, -SLAB_1F_T, -16.00),
		Vector3(3.40, FLOOR_1F_Y, -13.60)
	)


# ==============================================================================
# 3. Central Pavilion, South Vestibule, Octagonal Rotunda, Dome & Griffon Seal
# ==============================================================================

static func _build_central_pavilion_and_rotunda(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	sockets_root: Node3D,
	include_tier2_wings: bool
) -> void:
	_add_portal_threshold_aprons(buckets, col_root)

	# Continuous 1F Central Pavilion Floor (Y_top = 0.00m, slab_t = 0.40m)
	var st_floor_def: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_terrazzo_floor(&"default")
	)
	var st_floor_gold: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	)
	var st_ceil: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_CEILINGS,
		MaterialLibraryScript.get_acoustic_ceiling(&"coffered")
	)
	var vc_floor: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.0)
	var vc_bot: Color = ArchPrimitivesScript.encode_vcolor(0.86, 0.02, 0.0, 0.0)

	# Perimeter 1F terrazzo bands surrounding [-6.50, +6.50] rotunda inlay
	var outer_strips: Array[Rect2] = [
		Rect2(-13.60, -13.60, 27.20, 7.10),
		Rect2(-13.60, 6.50, 27.20, 7.10),
		Rect2(-13.60, -6.50, 7.10, 13.00),
		Rect2(6.50, -6.50, 7.10, 13.00),
	]
	for sp: Rect2 in outer_strips:
		var sx0: float = sp.position.x
		var sz0: float = sp.position.y
		var sx1: float = sx0 + sp.size.x
		var sz1: float = sz0 + sp.size.y
		InteriorKitScript.emit_quad_facing(
			st_floor_def,
			Vector3(sx0, FLOOR_1F_Y, sz0),
			Vector3(sx1, FLOOR_1F_Y, sz0),
			Vector3(sx1, FLOOR_1F_Y, sz1),
			Vector3(sx0, FLOOR_1F_Y, sz1),
			Vector3.UP,
			1.0,
			vc_floor
		)

	# Central Rotunda gold-inlay terrazzo field
	InteriorKitScript.emit_quad_facing(
		st_floor_gold,
		Vector3(-6.50, FLOOR_1F_Y, -6.50),
		Vector3(6.50, FLOOR_1F_Y, -6.50),
		Vector3(6.50, FLOOR_1F_Y, 6.50),
		Vector3(-6.50, FLOOR_1F_Y, 6.50),
		Vector3.UP,
		1.0,
		vc_floor
	)

	# Underside slab cap at Y = -0.40m + single solid AABB floor collider
	InteriorKitScript.emit_quad_facing(
		st_ceil,
		Vector3(-13.60, -SLAB_1F_T, 13.60),
		Vector3(13.60, -SLAB_1F_T, 13.60),
		Vector3(13.60, -SLAB_1F_T, -13.60),
		Vector3(-13.60, -SLAB_1F_T, -13.60),
		Vector3.DOWN,
		1.0,
		vc_bot
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"Floor_Pavilion1F_Main",
		Vector3(-13.60, -SLAB_1F_T, -13.60),
		Vector3(13.60, FLOOR_1F_Y, 13.60)
	)

	# Central Pavilion Perimeter Walls (X = +-13.60, Z = +-13.60, Y in [0.00, 11.20])
	var pav_openings: Array[Dictionary] = [
		{
			"wall": "south",
			"center": 0.0,
			"width": 3.80,
			"height": 3.60,
			"frame": true,
			"portal_id": &"Portal_South_Portico",
		},
		{
			"wall": "north",
			"center": 0.0,
			"width": 3.40,
			"height": 3.40,
			"frame": true,
			"portal_id": &"Portal_North_Mall",
		},
	]
	if include_tier2_wings:
		pav_openings.append({
			"wall": "east",
			"center": 0.0,
			"width": 3.80,
			"height": 3.80,
			"frame": true,
		})
		pav_openings.append({
			"wall": "west",
			"center": 0.0,
			"width": 3.80,
			"height": 3.80,
			"frame": true,
		})

	var mat_limestone_def: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"default")
	var mat_limestone_trim: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var mat_bronze: Material = MaterialLibraryScript.get_bronze_gold_metal()

	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"CentralPavilion",
		AABB(Vector3(-13.60, FLOOR_1F_Y, -13.60), Vector3(27.20, PAVILION_CEIL_Y, 27.20)),
		{
			"wall": mat_limestone_def,
			"floor": MaterialLibraryScript.get_terrazzo_floor(&"default"),
			"ceiling": MaterialLibraryScript.get_acoustic_ceiling(&"coffered"),
			"reveal": mat_limestone_trim,
			"baseboard": mat_bronze,
		},
		pav_openings,
		{
			"wall_thickness": WALL_T,
			"slab_thickness": SLAB_1F_T,
			"omit_faces": ["floor", "ceiling"],
			"sockets_parent": sockets_root,
			"baseboards": true,
		}
	)

	# East & West Gallery Arch Spandrels & Keystones (or Tier 1 blind classical arches)
	_build_gallery_arch_ornament(buckets, 13.56, Vector3.LEFT, include_tier2_wings)
	_build_gallery_arch_ornament(buckets, -13.56, Vector3.RIGHT, include_tier2_wings)
	if include_tier2_wings:
		_build_gallery_arch_ornament(buckets, 14.09, Vector3.RIGHT, true)
		_build_gallery_arch_ornament(buckets, -14.09, Vector3.LEFT, true)

	# South Portico Vestibule 1F Partition Wall at Z = +6.80 (Y in [0.00, +4.84])
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"SouthVestibulePartition1F",
		&"x",
		6.80,
		-13.60,
		13.60,
		FLOOR_1F_Y,
		4.84,
		mat_limestone_def,
		[
			{
				"center": 0.0,
				"width": 4.40,
				"height": 4.00,
				"frame": true,
				"normal": Vector3.BACK,
			},
		],
		WALL_T
	)

	# South Portico Vestibule 1F ceiling (Y = +4.84m) + troffers & bronze heritage directory plaques
	InteriorKitScript.emit_quad_facing(
		st_ceil,
		Vector3(-13.60, 4.84, 13.60),
		Vector3(13.60, 4.84, 13.60),
		Vector3(13.60, 4.84, 6.80),
		Vector3(-13.60, 4.84, 6.80),
		Vector3.DOWN,
		1.0,
		vc_bot
	)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-11.60, 7.60, 23.20, 5.20),
		4.84,
		4,
		1,
		Vector2(1.24, 0.58),
		true,
		2.0
	)
	_build_vestibule_trim(buckets)

	# 8 Fluted Doric Pilasters on Octagon Vertices
	_build_eight_doric_pilasters(buckets, col_root)

	# Molded Octagonal Entablature, Coffered Octagonal Dome & Classical Chandelier
	_build_octagonal_dome_and_chandelier(buckets, col_root)

	# Flush Bronze 1869 Purdue Griffon Seal Floor Medallion (0 colliders!)
	_build_griffon_seal_medallion(buckets)


static func _build_gallery_arch_ornament(
	buckets: InteriorKitScript.SurfaceBucketSet,
	plane_x: float,
	face_normal: Vector3,
	is_open_arch: bool
) -> void:
	var st_honed: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	)
	var st_trim: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	)
	var st_velvet: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WALLS_PLASTER,
		MaterialLibraryScript.get_plaster_wall(&"burgundy_velvet")
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_dark: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)

	var sign_x: float = 1.0 if face_normal.x >= 0.0 else -1.0
	var cx: float = plane_x + sign_x * 0.055

	# Sculpted arch spandrel header & classical cornice above Y = 3.80m
	InteriorKitScript.add_solid_box(
		st_honed,
		Vector3(cx, 4.16, 0.0),
		Vector3(0.11, 0.52, 4.36),
		1.0,
		Basis.IDENTITY,
		0.84,
		0.98
	)
	InteriorKitScript.add_solid_box(
		st_trim,
		Vector3(cx + sign_x * 0.035, 4.46, 0.0),
		Vector3(0.16, 0.14, 4.64),
		1.0,
		Basis.IDENTITY,
		0.88,
		0.99
	)
	# Projecting tapered keystone crowning the arch soffit (Y in [3.81, 4.025])
	var ks_b: Color = ArchPrimitivesScript.encode_vcolor(0.84, 0.02, 0.0, 0.0)
	var ks_t: Color = ArchPrimitivesScript.encode_vcolor(0.99, 0.0, 0.0, 0.0)
	ArchPrimitivesScript.add_tapered_prism(
		st_trim,
		Vector3(cx + sign_x * 0.05, 3.81, 0.0),
		Vector2(0.14, 0.34),
		Vector2(0.17, 0.46),
		0.215,
		ks_b,
		ks_t
	)

	# Sculpted brushed-bronze & dark-metal frieze nameplate bar (2.80m x 0.22m x 0.03m at Y = 4.16m)
	# framed by Old Gold trim molding rails & stiles above the East Registrar & West Admissions arches
	var plate_x: float = plane_x + sign_x * 0.127
	InteriorKitScript.add_solid_box(
		st_bronze,
		Vector3(plate_x, 4.16, 0.0),
		Vector3(0.030, 0.218, 2.80),
		1.0,
		Basis.IDENTITY,
		0.88,
		0.99
	)
	for rail_y: float in [4.038, 4.282]:
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(plane_x + sign_x * 0.129, rail_y, 0.0),
			Vector3(0.034, 0.020, 2.86),
			1.0,
			Basis.IDENTITY,
			0.90,
			1.0
		)
	for stile_z: float in [-1.415, 1.415]:
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(plane_x + sign_x * 0.129, 4.16, stile_z),
			Vector3(0.034, 0.220, 0.026),
			1.0,
			Basis.IDENTITY,
			0.88,
			0.99
		)
	InteriorKitScript.add_solid_box(
		st_dark,
		Vector3(plane_x + sign_x * 0.148, 4.16, 0.0),
		Vector3(0.010, 0.168, 2.64),
		1.0,
		Basis.IDENTITY,
		0.84,
		0.96
	)
	# Raised Old Gold heritage lettering glyph blocks & central middot emblem
	var glyph_spans: Array[Vector2] = [
		Vector2(-1.18, 0.34),
		Vector2(-0.72, 0.20),
		Vector2(-0.36, 0.26),
		Vector2(0.00, 0.06),
		Vector2(0.36, 0.26),
		Vector2(0.72, 0.20),
		Vector2(1.14, 0.42),
	]
	for gs: Vector2 in glyph_spans:
		var gh: float = 0.052 if gs.y <= 0.08 else 0.078
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(plane_x + sign_x * 0.158, 4.16, gs.x),
			Vector3(0.008, gh, gs.y),
			1.0,
			Basis.IDENTITY,
			0.92,
			1.0
		)

	if not is_open_arch:
		# Tier 1 blind classical arch framing piers & recessed burgundy tapestry panel
		for side_z: float in [-2.08, 2.08]:
			InteriorKitScript.add_solid_box(
				st_trim,
				Vector3(cx, 1.90, side_z),
				Vector3(0.11, 3.80, 0.36),
				1.0,
				Basis.IDENTITY,
				0.78,
				0.96
			)
		InteriorKitScript.add_solid_box(
			st_velvet,
			Vector3(plane_x + sign_x * 0.02, 2.00, 0.0),
			Vector3(0.04, 3.30, 3.40),
			1.0,
			Basis.IDENTITY,
			0.82,
			0.96
		)


static func _build_vestibule_trim(buckets: InteriorKitScript.SurfaceBucketSet) -> void:
	var st_honed: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_dark: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	# Flanking bronze executive directory tablets on the South Vestibule North wall (Z = +7.04)
	for side_s: float in [-1.0, 1.0]:
		var px: float = side_s * 4.40
		InteriorKitScript.add_solid_box(
			st_honed,
			Vector3(px, 1.75, 7.05),
			Vector3(1.56, 1.86, 0.04)
		)
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(px, 1.75, 7.075),
			Vector3(1.36, 1.62, 0.03)
		)
		InteriorKitScript.add_solid_box(
			st_dark,
			Vector3(px, 1.75, 7.092),
			Vector3(1.22, 1.46, 0.016)
		)


static func _build_eight_doric_pilasters(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var st_honed: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	)
	var st_trim: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)

	var pilaster_coords: Array[Vector2] = [
		Vector2(2.73, -6.45),
		Vector2(6.45, -2.73),
		Vector2(6.45, 2.73),
		Vector2(2.73, 6.45),
		Vector2(-2.73, 6.45),
		Vector2(-6.45, 2.73),
		Vector2(-6.45, -2.73),
		Vector2(-2.73, -6.45),
	]

	var vc_b: Color = ArchPrimitivesScript.encode_vcolor(0.76, 0.02, 0.0, 0.0)
	var vc_t: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.0, 0.0, 0.0)

	var p_idx: int = 0
	for pc: Vector2 in pilaster_coords:
		var px: float = pc.x
		var pz: float = pc.y

		# Moulded base plinth (Y = 0.00 .. 0.56) + bronze base torus fillet
		InteriorKitScript.add_solid_box(
			st_trim,
			Vector3(px, 0.22, pz),
			Vector3(0.64, 0.44, 0.64),
			1.0,
			Basis.IDENTITY,
			0.72,
			0.90
		)
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(px, 0.46, pz),
			Vector3(0.60, 0.04, 0.60),
			1.0,
			Basis.IDENTITY,
			0.86,
			0.96
		)
		InteriorKitScript.add_solid_box(
			st_trim,
			Vector3(px, 0.52, pz),
			Vector3(0.58, 0.08, 0.58),
			1.0,
			Basis.IDENTITY,
			0.82,
			0.94
		)

		# Honed Indiana Limestone core shaft (Y = 0.56 .. 9.80)
		var shaft_h: float = 9.24
		var shaft_cy: float = 0.56 + shaft_h * 0.5
		InteriorKitScript.add_solid_box(
			st_honed,
			Vector3(px, shaft_cy, pz),
			Vector3(0.50, shaft_h, 0.50),
			1.0,
			Basis.IDENTITY,
			0.80,
			0.98
		)

		# Vertical fluted/channeled limestone arris ribs on all 4 shaft faces
		for rib_u: float in [-0.17, 0.0, 0.17]:
			InteriorKitScript.add_solid_box(
				st_trim,
				Vector3(px + rib_u, shaft_cy, pz),
				Vector3(0.055, shaft_h - 0.16, 0.555),
				1.0,
				Basis.IDENTITY,
				0.78,
				0.97
			)
			InteriorKitScript.add_solid_box(
				st_trim,
				Vector3(px, shaft_cy, pz + rib_u),
				Vector3(0.555, shaft_h - 0.164, 0.055),
				1.0,
				Basis.IDENTITY,
				0.78,
				0.97
			)

		# Doric mezzanine-soffit impost collars (Y = 4.52m .. 4.82m) + astragal collar at Y = 5.02m
		InteriorKitScript.add_solid_box(
			st_trim,
			Vector3(px, 4.55, pz),
			Vector3(0.62, 0.06, 0.62),
			1.0,
			Basis.IDENTITY,
			0.82,
			0.96
		)
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(px, 4.64, pz),
			Vector3(0.60, 0.036, 0.60),
			1.0,
			Basis.IDENTITY,
			0.88,
			0.98
		)
		InteriorKitScript.add_solid_box(
			st_trim,
			Vector3(px, 4.79, pz),
			Vector3(0.64, 0.06, 0.64),
			1.0,
			Basis.IDENTITY,
			0.86,
			0.98
		)
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(px, 5.02, pz),
			Vector3(0.60, 0.06, 0.60),
			1.0,
			Basis.IDENTITY,
			0.88,
			0.98
		)

		# Doric necking (Y = 9.80 .. 9.94), flared echinus (9.94 .. 10.16), and square abacus (10.16 .. 10.40)
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(px, 9.83, pz),
			Vector3(0.56, 0.05, 0.56)
		)
		InteriorKitScript.add_solid_box(
			st_trim,
			Vector3(px, 9.90, pz),
			Vector3(0.54, 0.08, 0.54)
		)
		ArchPrimitivesScript.add_tapered_prism(
			st_trim,
			Vector3(px, 9.94, pz),
			Vector2(0.54, 0.54),
			Vector2(0.68, 0.68),
			0.22,
			vc_b,
			vc_t
		)
		InteriorKitScript.add_solid_box(
			st_trim,
			Vector3(px, 10.28, pz),
			Vector3(0.72, 0.24, 0.72),
			1.0,
			Basis.IDENTITY,
			0.88,
			0.99
		)

		# Tight 0.64m x 10.40m x 0.64m static collider
		InteriorKitScript.add_static_box_collider(
			col_root,
			"Rotunda_DoricPilaster_%d" % p_idx,
			Vector3(px, 5.20, pz),
			Vector3(0.64, 10.40, 0.64)
		)
		p_idx += 1


static func _build_octagonal_dome_and_chandelier(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var st_ceil: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_CEILINGS,
		MaterialLibraryScript.get_acoustic_ceiling(&"coffered")
	)
	var st_trim: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	)
	var st_honed: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	)
	var st_velvet: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WALLS_PLASTER,
		MaterialLibraryScript.get_plaster_wall(&"burgundy_velvet")
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_glow: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.88, 0.64), 2.4)
	)

	var vc_ceil: Color = ArchPrimitivesScript.encode_vcolor(0.94, 0.0, 0.0, 0.0)
	var vc_dome_lo: Color = ArchPrimitivesScript.encode_vcolor(0.88, 0.0, 0.0, 0.0)
	var vc_dome_hi: Color = ArchPrimitivesScript.encode_vcolor(0.99, 0.0, 0.0, 0.0)

	# Flat Pavilion ceiling at Y = +11.20m outside the [-6.50, +6.50] octagonal drum box
	var flat_strips: Array[Rect2] = [
		Rect2(-13.60, -13.60, 27.20, 7.10),
		Rect2(-13.60, 6.50, 27.20, 7.10),
		Rect2(-13.60, -6.50, 7.10, 13.00),
		Rect2(6.50, -6.50, 7.10, 13.00),
	]
	for cs: Rect2 in flat_strips:
		var cx0: float = cs.position.x
		var cz0: float = cs.position.y
		var cx1: float = cx0 + cs.size.x
		var cz1: float = cz0 + cs.size.y
		InteriorKitScript.emit_quad_facing(
			st_ceil,
			Vector3(cx0, PAVILION_CEIL_Y, cz1),
			Vector3(cx1, PAVILION_CEIL_Y, cz1),
			Vector3(cx1, PAVILION_CEIL_Y, cz0),
			Vector3(cx0, PAVILION_CEIL_Y, cz0),
			Vector3.DOWN,
			1.0,
			vc_ceil
		)

	# Regular octagon at apothem = 6.50m -> half_side = 6.50 * tan(PI / 8) = 2.692388m
	var ap0: float = 6.50
	var hs0: float = ap0 * tan(PI / 8.0)

	# Fill the 4 corner triangles between Rect2(-6.50, -6.50, 13.00, 13.00) and the apothem=6.50m octagon
	var corner_tris: Array[Array] = [
		[Vector2(hs0, -ap0), Vector2(ap0, -ap0), Vector2(ap0, -hs0)],
		[Vector2(ap0, hs0), Vector2(ap0, ap0), Vector2(hs0, ap0)],
		[Vector2(-hs0, ap0), Vector2(-ap0, ap0), Vector2(-ap0, hs0)],
		[Vector2(-ap0, -hs0), Vector2(-ap0, -ap0), Vector2(-hs0, -ap0)],
	]
	for tri_arr: Array in corner_tris:
		var a2: Vector2 = tri_arr[0] as Vector2
		var b2: Vector2 = tri_arr[1] as Vector2
		var c2: Vector2 = tri_arr[2] as Vector2
		_emit_tri_facing_dir(
			st_ceil,
			Vector3(a2.x, PAVILION_CEIL_Y, a2.y),
			Vector3(b2.x, PAVILION_CEIL_Y, b2.y),
			Vector3(c2.x, PAVILION_CEIL_Y, c2.y),
			Vector3.DOWN,
			vc_ceil
		)

	# North Mall Foyer 1F ceiling (X in [-7.25, +7.25], Z in [-13.60, -7.60], Y = 4.84..5.20)
	InteriorKitScript.emit_quad_facing(
		st_ceil,
		Vector3(-7.25, 4.84, -7.60),
		Vector3(7.25, 4.84, -7.60),
		Vector3(7.25, 4.84, -13.60),
		Vector3(-7.25, 4.84, -13.60),
		Vector3.DOWN,
		1.0,
		vc_ceil
	)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-5.80, -12.80, 11.60, 4.40),
		4.84,
		2,
		1,
		Vector2(1.18, 0.58),
		true,
		1.9
	)

	# 8-sided Classical Entablature Cornice Ring (Y = +10.20 .. +11.20m)
	var oct_r0: Array[Vector2] = _regular_octagon_pts(ap0)
	var oct_r1: Array[Vector2] = _regular_octagon_pts(4.65)
	var oct_r2: Array[Vector2] = _regular_octagon_pts(2.35)
	var oct_r3: Array[Vector2] = _regular_octagon_pts(0.92)
	var dome_target := Vector3(0.0, 5.0, 0.0)

	for i: int in range(8):
		var nxt: int = (i + 1) % 8
		var p_a: Vector2 = oct_r0[i]
		var p_b: Vector2 = oct_r0[nxt]
		var edge_vec := Vector3(p_b.x - p_a.x, 0.0, p_b.y - p_a.y)
		var edge_len: float = edge_vec.length()
		var edge_dir: Vector3 = edge_vec / maxf(edge_len, 0.001)
		var mid_xz := 0.5 * (p_a + p_b)
		var in_n: Vector3 = Vector3(-mid_xz.x, 0.0, -mid_xz.y).normalized()
		var ent_basis := Basis(edge_dir, Vector3.UP, in_n)

		var y_eps: float = 0.0015 + 0.0015 * float(i % 2)

		# 1F Octagonal Doric Mezzanine-Soffit Entablature Ring (Y = 4.52m .. 4.82m, >= 4.50m clear, 0 colliders!)
		# Honed-limestone lower Doric architrave beam (Y = 4.520 .. 4.630)
		InteriorKitScript.add_solid_box(
			st_honed,
			Vector3(mid_xz.x, 4.575 + y_eps, mid_xz.y) + in_n * 0.02,
			Vector3(edge_len - 0.16, 0.110, 0.24),
			1.0,
			ent_basis,
			0.80,
			0.95
		)
		# Projecting brushed-bronze Doric taenia fillet (Y = 4.630 .. 4.646)
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(mid_xz.x, 4.638 + y_eps, mid_xz.y) + in_n * 0.03,
			Vector3(edge_len - 0.14, 0.016, 0.27),
			1.0,
			ent_basis,
			0.88,
			0.99
		)
		# Limestone Doric triglyph-and-metope frieze beam (Y = 4.648 .. 4.762)
		InteriorKitScript.add_solid_box(
			st_trim,
			Vector3(mid_xz.x, 4.705 + y_eps, mid_xz.y) + in_n * 0.015,
			Vector3(edge_len - 0.16, 0.114, 0.22),
			1.0,
			ent_basis,
			0.84,
			0.97
		)
		# Honed-limestone mezzanine-soffit crown molding (Y = 4.764 .. 4.820, 20mm clear below Y = 4.84m soffit)
		InteriorKitScript.add_solid_box(
			st_honed,
			Vector3(mid_xz.x, 4.792 + y_eps, mid_xz.y) + in_n * 0.035,
			Vector3(edge_len - 0.12, 0.056, 0.30),
			1.0,
			ent_basis,
			0.88,
			0.99
		)
		# Sculpted brushed-bronze Doric triglyph blocks & guttae bars along rotunda & gallery faces
		var triglyph_count: int = 7
		for t_i: int in range(triglyph_count):
			var u_t: float = -0.37 * edge_len + (float(t_i) / float(triglyph_count - 1)) * (0.74 * edge_len)
			var t_base: Vector3 = Vector3(mid_xz.x, 4.705 + y_eps, mid_xz.y) + edge_dir * u_t
			InteriorKitScript.add_solid_box(
				st_bronze,
				t_base + in_n * 0.136,
				Vector3(0.18, 0.106, 0.020),
				1.0,
				ent_basis,
				0.88,
				0.99
			)
			InteriorKitScript.add_solid_box(
				st_bronze,
				t_base - in_n * 0.106,
				Vector3(0.18, 0.106, 0.020),
				1.0,
				ent_basis,
				0.86,
				0.98
			)
			InteriorKitScript.add_solid_box(
				st_bronze,
				Vector3(mid_xz.x, 4.616 + y_eps, mid_xz.y) + edge_dir * u_t + in_n * 0.150,
				Vector3(0.18, 0.016, 0.022),
				1.0,
				ent_basis,
				0.86,
				0.98
			)

		# Drum wall connecting Y = 10.80 .. 11.20 seamlessly
		var q0 := Vector3(p_a.x, 10.80, p_a.y)
		var q1 := Vector3(p_b.x, 10.80, p_b.y)
		var q2 := Vector3(p_b.x, 11.20, p_b.y)
		var q3 := Vector3(p_a.x, 11.20, p_a.y)
		InteriorKitScript.emit_quad_facing(st_honed, q0, q1, q2, q3, in_n, 1.0, vc_dome_lo)

		# Architrave beam (Y = 10.20 .. 10.38)
		InteriorKitScript.add_solid_box(
			st_trim,
			Vector3(mid_xz.x, 10.29 + y_eps, mid_xz.y) + in_n * 0.08,
			Vector3(edge_len + 0.24, 0.18, 0.28),
			1.0,
			ent_basis,
			0.84,
			0.96
		)
		# Classical burgundy & bronze frieze band (Y = 10.38 .. 10.62)
		InteriorKitScript.add_solid_box(
			st_velvet,
			Vector3(mid_xz.x, 10.50 + y_eps, mid_xz.y) + in_n * 0.04,
			Vector3(edge_len + 0.16, 0.24, 0.20),
			1.0,
			ent_basis,
			0.82,
			0.94
		)
		# Projecting dentil cornice crown (Y = 10.62 .. 10.82)
		InteriorKitScript.add_solid_box(
			st_trim,
			Vector3(mid_xz.x, 10.72 + y_eps, mid_xz.y) + in_n * 0.16,
			Vector3(edge_len + 0.34, 0.20, 0.42),
			1.0,
			ent_basis,
			0.88,
			0.99
		)
		var dentil_count: int = 9
		for d_i: int in range(dentil_count):
			var u_d: float = -0.42 * edge_len + (float(d_i) / float(dentil_count - 1)) * (0.84 * edge_len)
			InteriorKitScript.add_solid_box(
				st_bronze,
				Vector3(mid_xz.x, 10.60, mid_xz.y) + edge_dir * u_d + in_n * 0.26,
				Vector3(0.14, 0.07, 0.12),
				1.0,
				ent_basis,
				0.86,
				0.98
			)

		# Coffered Octagonal Dome Tier 1: (ap0=6.50 @ Y=10.80) -> (4.65 @ Y=11.30)
		var d0_a := Vector3(oct_r0[i].x, 10.80, oct_r0[i].y)
		var d0_b := Vector3(oct_r0[nxt].x, 10.80, oct_r0[nxt].y)
		var d1_b := Vector3(oct_r1[nxt].x, 11.30, oct_r1[nxt].y)
		var d1_a := Vector3(oct_r1[i].x, 11.30, oct_r1[i].y)
		var c_d01: Vector3 = 0.25 * (d0_a + d0_b + d1_b + d1_a)
		InteriorKitScript.emit_quad_facing(st_ceil, d0_a, d0_b, d1_b, d1_a, dome_target - c_d01, 1.0, vc_dome_lo)

		# Coffered Octagonal Dome Tier 2: (4.65 @ Y=11.30) -> (2.35 @ Y=11.66)
		var d2_b := Vector3(oct_r2[nxt].x, 11.66, oct_r2[nxt].y)
		var d2_a := Vector3(oct_r2[i].x, 11.66, oct_r2[i].y)
		var c_d12: Vector3 = 0.25 * (d1_a + d1_b + d2_b + d2_a)
		InteriorKitScript.emit_quad_facing(st_ceil, d1_a, d1_b, d2_b, d2_a, dome_target - c_d12, 1.0, vc_dome_hi)

		# Coffered Octagonal Dome Tier 3: (2.35 @ Y=11.66) -> (0.92 @ Y=11.78)
		var d3_b := Vector3(oct_r3[nxt].x, 11.78, oct_r3[nxt].y)
		var d3_a := Vector3(oct_r3[i].x, 11.78, oct_r3[i].y)
		var c_d23: Vector3 = 0.25 * (d2_a + d2_b + d3_b + d3_a)
		InteriorKitScript.emit_quad_facing(st_honed, d2_a, d2_b, d3_b, d3_a, dome_target - c_d23, 1.0, vc_dome_hi)

		# Luminous oculus cap triangle: (0.92 @ Y=11.78) -> apex (0.0, 11.80, 0.0)
		var apex := Vector3(0.0, 11.80, 0.0)
		var c_tri: Vector3 = (d3_a + d3_b + apex) / 3.0
		_emit_tri_facing_dir(st_glow, d3_a, d3_b, apex, dome_target - c_tri, vc_dome_hi)

		# Sculpted radial dome ribs & bronze oculus collar
		InteriorKitScript._add_sloped_beam(st_trim, d0_a, d1_a, Vector3.DOWN, 0.22, 0.14, 0.86, 0.98)
		InteriorKitScript._add_sloped_beam(st_trim, d1_a, d2_a, Vector3.DOWN, 0.18, 0.12, 0.88, 0.99)
		InteriorKitScript._add_sloped_beam(st_bronze, d3_a, d3_b, Vector3.DOWN, 0.10, 0.10, 0.92, 1.0)

	# Solid roof collider above Y = +11.82m
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"Ceiling_Pavilion_RoofDome",
		Vector3(-14.05, 11.82, -14.05),
		Vector3(14.05, 12.22, 14.05)
	)

	# Suspended Bronze & Warm-Glowing Classical Chandelier (Y = +11.75m down to +7.45m, 0 colliders)
	var vc_cb: Color = ArchPrimitivesScript.encode_vcolor(0.84, 0.0, 0.0, 0.0)
	var vc_ct: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.0, 0.0)
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, 11.55, 0.0), 0.28, 0.36, 0.22, 12, true, true, vc_cb, vc_ct)
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, 7.58, 0.0), 0.045, 0.045, 4.00, 10, true, false, vc_cb, vc_ct)
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, 7.45, 0.0), 0.02, 0.20, 0.16, 12, true, true, vc_cb, vc_ct)

	var tier_specs: Array[Dictionary] = [
		{"y": 8.55, "r": 1.05},
		{"y": 7.72, "r": 1.72},
	]
	for tspec: Dictionary in tier_specs:
		var ty: float = float(tspec["y"])
		var tr: float = float(tspec["r"])
		for s_i: int in range(8):
			var a0: float = float(s_i) * (TAU / 8.0)
			var a1: float = float(s_i + 1) * (TAU / 8.0)
			var p0 := Vector3(cos(a0) * tr, ty, sin(a0) * tr)
			var p1 := Vector3(cos(a1) * tr, ty, sin(a1) * tr)
			InteriorKitScript._add_sloped_beam(st_bronze, p0, p1, Vector3.UP, 0.055, 0.075, 0.88, 1.0)
			InteriorKitScript._add_sloped_beam(st_bronze, Vector3(0.0, ty + 0.28, 0.0), p0, Vector3.UP, 0.032, 0.032, 0.86, 0.98)
			# Brushed-bronze candle cup + warm glowing lantern globe
			ArchPrimitivesScript.add_cylinder(st_bronze, p0 + Vector3(0.0, 0.03, 0.0), 0.065, 0.085, 0.05, 10, true, true, vc_cb, vc_ct)
			ArchPrimitivesScript.add_cylinder(st_glow, p0 + Vector3(0.0, 0.08, 0.0), 0.075, 0.055, 0.22, 10, false, true, vc_ct, vc_ct)


static func _build_griffon_seal_medallion(buckets: InteriorKitScript.SurfaceBucketSet) -> void:
	# Strictly flush floor inlay relief (Y = +0.001m .. +0.004m, ZERO colliders!)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_dark_metal: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var st_terrazzo_dark: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_terrazzo_floor(&"dark")
	)
	var st_terrazzo_gold: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	)

	var vc_seal: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.0, 0.0, 0.0)

	# Outer bronze bezel ring (R = 2.12 .. 2.40 @ Y = +0.0014m)
	_emit_flat_annulus_up(st_bronze, 2.12, 2.40, 0.0014, 24, vc_seal)
	# Dark terrazzo inscription field (R = 1.62 .. 2.12 @ Y = +0.0017m)
	_emit_flat_annulus_up(st_terrazzo_dark, 1.62, 2.12, 0.0017, 24, vc_seal)
	# Inner bronze ring (R = 1.52 .. 1.62 @ Y = +0.0020m)
	_emit_flat_annulus_up(st_bronze, 1.52, 1.62, 0.0020, 24, vc_seal)
	# Inner gold-inlay terrazzo medallion disk (R = 0.0 .. 1.52 @ Y = +0.0022m)
	_emit_flat_disk_up(st_terrazzo_gold, 1.52, 0.0022, 24, vc_seal)

	# 8-pointed compass rose star rays in brushed bronze (@ Y = +0.0027m)
	for r_i: int in range(8):
		var ang: float = float(r_i) * (TAU / 8.0)
		var tip_r: float = 2.04 if (r_i % 2) == 0 else 1.50
		var dir2 := Vector2(cos(ang), sin(ang))
		var perp2 := Vector2(-dir2.y, dir2.x)
		var p_tip := Vector3(dir2.x * tip_r, 0.0027, dir2.y * tip_r)
		var p_l := Vector3(perp2.x * 0.22 + dir2.x * 0.34, 0.0027, perp2.y * 0.22 + dir2.y * 0.34)
		var p_r := Vector3(-perp2.x * 0.22 + dir2.x * 0.34, 0.0027, -perp2.y * 0.22 + dir2.y * 0.34)
		_emit_tri_facing_dir(st_bronze, p_l, p_tip, p_r, Vector3.UP, vc_seal)

	# Central Purdue Griffon Escutcheon Shield (@ Y = +0.0031m .. +0.0038m)
	InteriorKitScript.emit_quad_facing(
		st_bronze,
		Vector3(-0.62, 0.0031, -0.68),
		Vector3(0.62, 0.0031, -0.68),
		Vector3(0.54, 0.0031, 0.36),
		Vector3(-0.54, 0.0031, 0.36),
		Vector3.UP,
		1.0,
		vc_seal
	)
	_emit_tri_facing_dir(
		st_bronze,
		Vector3(-0.54, 0.0031, 0.36),
		Vector3(0.54, 0.0031, 0.36),
		Vector3(0.0, 0.0031, 0.84),
		Vector3.UP,
		vc_seal
	)
	InteriorKitScript.emit_quad_facing(
		st_dark_metal,
		Vector3(-0.52, 0.0034, -0.58),
		Vector3(0.52, 0.0034, -0.58),
		Vector3(0.45, 0.0034, 0.30),
		Vector3(-0.45, 0.0034, 0.30),
		Vector3.UP,
		1.0,
		vc_seal
	)
	_emit_tri_facing_dir(
		st_dark_metal,
		Vector3(-0.45, 0.0034, 0.30),
		Vector3(0.45, 0.0034, 0.30),
		Vector3(0.0, 0.0034, 0.70),
		Vector3.UP,
		vc_seal
	)

	# Stylized winged Purdue Griffon crest & "1869" heritage bars (@ Y = +0.0038m)
	_emit_tri_facing_dir(
		st_bronze,
		Vector3(0.0, 0.0038, -0.44),
		Vector3(0.40, 0.0038, -0.14),
		Vector3(0.10, 0.0038, 0.04),
		Vector3.UP,
		vc_seal
	)
	_emit_tri_facing_dir(
		st_bronze,
		Vector3(0.0, 0.0038, -0.44),
		Vector3(-0.10, 0.0038, 0.04),
		Vector3(-0.40, 0.0038, -0.14),
		Vector3.UP,
		vc_seal
	)
	InteriorKitScript.emit_quad_facing(
		st_bronze,
		Vector3(-0.14, 0.0038, -0.34),
		Vector3(0.14, 0.0038, -0.34),
		Vector3(0.18, 0.0038, 0.18),
		Vector3(-0.18, 0.0038, 0.18),
		Vector3.UP,
		1.0,
		vc_seal
	)
	# Four crisp bronze "1 · 8 · 6 · 9" foundation glyph bars below crest
	for g_i: int in range(4):
		var gx: float = -0.27 + float(g_i) * 0.18
		InteriorKitScript.emit_quad_facing(
			st_bronze,
			Vector3(gx - 0.045, 0.0038, 0.28),
			Vector3(gx + 0.045, 0.0038, 0.28),
			Vector3(gx + 0.045, 0.0038, 0.44),
			Vector3(gx - 0.045, 0.0038, 0.44),
			Vector3.UP,
			1.0,
			vc_seal
		)


# ==============================================================================
# 4. Twin Symmetric Honed-Limestone Grand Staircases (1F -> 2F, <= 25.71 deg)
# ==============================================================================

static func _build_twin_grand_staircases(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var tread_mat: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var rail_mat: Material = MaterialLibraryScript.get_oak_wood(&"walnut")
	var st_honed: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, tread_mat)
	var st_trim: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	)

	for side_sign: float in [1.0, -1.0]:
		var tag: String = "East" if side_sign > 0.0 else "West"
		var f1_x: float = side_sign * 8.50
		var f2_x: float = side_sign * 11.30

		# Flight 1: ( +-8.50, 0.00, -4.60 ) -> ( +-8.50, +2.60, -10.00 ), slope = 25.71 deg
		InteriorKitScript.add_stair_flight(
			buckets,
			col_root,
			"GrandStair_%s_Flight1" % tag,
			Vector3(f1_x, 0.00, -4.60),
			Vector3.FORWARD,
			2.40,
			2.60,
			5.40,
			tread_mat,
			rail_mat,
			true
		)

		# Mid-Landing (Y_top = +2.60m, slab_t = 0.32m): X in [7.30, 12.50] (or [-12.50, -7.30]), Z in [-12.60, -10.00]
		var ml_x0: float = minf(side_sign * 7.30, side_sign * 12.50)
		var ml_x1: float = maxf(side_sign * 7.30, side_sign * 12.50)
		InteriorKitScript.add_solid_aabb(
			st_honed,
			Vector3(ml_x0, 2.28, -12.60),
			Vector3(ml_x1, 2.60, -10.00),
			1.0,
			0.82,
			0.97
		)
		InteriorKitScript.add_static_aabb_collider(
			col_root,
			"GrandStair_%s_MidLanding" % tag,
			Vector3(ml_x0, 2.28, -12.60),
			Vector3(ml_x1, 2.60, -10.00)
		)

		# Mid-Landing walnut & brushed-bronze balustrades on inner, North, and outer edges
		var x_in: float = side_sign * 7.35
		var x_out: float = side_sign * 12.45
		_add_executive_balustrade(
			buckets,
			col_root,
			"GrandStair_%s_MidRail_Inner" % tag,
			Vector3(x_in, 2.60, -10.05),
			Vector3(x_in, 2.60, -12.55),
			1.10
		)
		_add_executive_balustrade(
			buckets,
			col_root,
			"GrandStair_%s_MidRail_North" % tag,
			Vector3(x_in, 2.60, -12.55),
			Vector3(x_out, 2.60, -12.55),
			1.10
		)
		_add_executive_balustrade(
			buckets,
			col_root,
			"GrandStair_%s_MidRail_Outer" % tag,
			Vector3(x_out, 2.60, -12.55),
			Vector3(x_out, 2.60, -10.05),
			1.10
		)

		# Flight 2: ( +-11.30, +2.60, -10.00 ) -> ( +-11.30, +5.20, -4.60 ), slope = 25.71 deg
		InteriorKitScript.add_stair_flight(
			buckets,
			col_root,
			"GrandStair_%s_Flight2" % tag,
			Vector3(f2_x, 2.60, -10.00),
			Vector3.BACK,
			2.40,
			2.60,
			5.40,
			tread_mat,
			rail_mat,
			true
		)

		# Architectural honed-limestone under-landing plinth enclosures (seals low-headroom zones
		# while staying strictly below Flight 1 & Flight 2 ramps so 0 tread interference!)
		var rear_x0: float = minf(side_sign * 7.30, side_sign * 13.60)
		var rear_x1: float = maxf(side_sign * 7.30, side_sign * 13.60)
		InteriorKitScript.add_solid_aabb(
			st_honed,
			Vector3(rear_x0, 0.00, -13.60),
			Vector3(rear_x1, 2.28, -10.04),
			1.0,
			0.76,
			0.94
		)
		InteriorKitScript.add_static_aabb_collider(
			col_root,
			"GrandStair_%s_UnderPlinth_North" % tag,
			Vector3(rear_x0, 0.00, -13.60),
			Vector3(rear_x1, 2.28, -10.04)
		)

		var under_f2_x0: float = minf(side_sign * 10.08, side_sign * 13.60)
		var under_f2_x1: float = maxf(side_sign * 10.08, side_sign * 13.60)
		InteriorKitScript.add_solid_aabb(
			st_honed,
			Vector3(under_f2_x0, 0.00, -10.04),
			Vector3(under_f2_x1, 2.28, -7.80),
			1.0,
			0.76,
			0.94
		)
		InteriorKitScript.add_static_aabb_collider(
			col_root,
			"GrandStair_%s_UnderPlinth_Outer" % tag,
			Vector3(under_f2_x0, 0.00, -10.04),
			Vector3(under_f2_x1, 2.28, -7.80)
		)

		# Center well spandrel between Flight 1 (|X|<=9.70) and Flight 2 (|X|>=10.10)
		var well_x0: float = minf(side_sign * 9.72, side_sign * 10.08)
		var well_x1: float = maxf(side_sign * 9.72, side_sign * 10.08)
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(well_x0, 0.00, -10.04),
			Vector3(well_x1, 2.28, -4.66),
			1.0,
			0.78,
			0.95
		)
		InteriorKitScript.add_static_aabb_collider(
			col_root,
			"GrandStair_%s_WellSpandrel" % tag,
			Vector3(well_x0, 0.00, -10.04),
			Vector3(well_x1, 2.28, -4.66)
		)

		# Inner cheek balustrade plinth outside |X|=7.30 (X in [7.16, 7.30] / [-7.30, -7.16])
		var cheek_x0: float = minf(side_sign * 7.16, side_sign * 7.29)
		var cheek_x1: float = maxf(side_sign * 7.16, side_sign * 7.29)
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(cheek_x0, 0.00, -10.04),
			Vector3(cheek_x1, 1.12, -4.66),
			1.0,
			0.80,
			0.96
		)
		InteriorKitScript.add_static_aabb_collider(
			col_root,
			"GrandStair_%s_CheekBalustrade" % tag,
			Vector3(cheek_x0, 0.00, -10.04),
			Vector3(cheek_x1, 1.12, -4.66)
		)


# ==============================================================================
# 5. 2F Octagonal Mezzanine Balcony & Complete 360-Degree Overlook Loop
# ==============================================================================

static func _build_mezzanine_balcony_and_octagon_void(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var floor_mat: Material = MaterialLibraryScript.get_terrazzo_floor(&"default")
	var ceil_mat: Material = MaterialLibraryScript.get_acoustic_ceiling(&"coffered")
	var trim_mat: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var limestone_def: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"default")

	# Main 2F Mezzanine Slab: X in [-13.60, +13.60], Z in [-4.60, +6.80] with 8.40x8.40 base void
	# (square rails suppressed so we construct the true 8-sided Octagonal Void & Balustrade!)
	InteriorKitScript.add_atrium_slab_with_void(
		buckets,
		col_root,
		"Mezzanine2F",
		Rect2(-13.60, -4.60, 27.20, 11.40),
		Rect2(-4.20, -4.20, 8.40, 8.40),
		FLOOR_2F_Y,
		SLAB_2F_T,
		floor_mat,
		ceil_mat,
		[
			{"edge": "north", "width": 9.0},
			{"edge": "south", "width": 9.0},
			{"edge": "east", "width": 9.0},
			{"edge": "west", "width": 9.0},
		]
	)

	var y_top: float = FLOOR_2F_Y
	var y_bot: float = FLOOR_2F_Y - SLAB_2F_T
	var st_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, floor_mat)
	var st_ceil: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, ceil_mat)
	var st_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, trim_mat)
	var vc_top: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.0)
	var vc_bot: Color = ArchPrimitivesScript.encode_vcolor(0.92, 0.0, 0.0, 0.0)
	var vc_fascia: Color = ArchPrimitivesScript.encode_vcolor(0.88, 0.02, 0.0, 0.0)

	# Fill the 4 corner right-triangles of Rect2(-4.20, -4.20, 8.40, 8.40) outside the apothem=4.20m octagon
	var ap: float = 4.20
	var hs: float = ap * tan(PI / 8.0)
	var corners: Array[Array] = [
		[Vector2(hs, -ap), Vector2(ap, -ap), Vector2(ap, -hs)],
		[Vector2(ap, hs), Vector2(ap, ap), Vector2(hs, ap)],
		[Vector2(-hs, ap), Vector2(-ap, ap), Vector2(-ap, hs)],
		[Vector2(-ap, -hs), Vector2(-ap, -ap), Vector2(-hs, -ap)],
	]
	var c_idx: int = 0
	for tri_c: Array in corners:
		var p_a2: Vector2 = tri_c[0] as Vector2
		var p_corner2: Vector2 = tri_c[1] as Vector2
		var p_b2: Vector2 = tri_c[2] as Vector2

		_emit_tri_facing_dir(
			st_floor,
			Vector3(p_a2.x, y_top, p_a2.y),
			Vector3(p_corner2.x, y_top, p_corner2.y),
			Vector3(p_b2.x, y_top, p_b2.y),
			Vector3.UP,
			vc_top
		)
		_emit_tri_facing_dir(
			st_ceil,
			Vector3(p_a2.x, y_bot, p_a2.y),
			Vector3(p_b2.x, y_bot, p_b2.y),
			Vector3(p_corner2.x, y_bot, p_corner2.y),
			Vector3.DOWN,
			vc_bot
		)
		# Diagonal inward-facing fascia quad from p_a2 to p_b2
		var diag_mid := 0.5 * (p_a2 + p_b2)
		var diag_in_n: Vector3 = Vector3(-diag_mid.x, 0.0, -diag_mid.y).normalized()
		InteriorKitScript.emit_quad_facing(
			st_trim,
			Vector3(p_a2.x, y_bot, p_a2.y),
			Vector3(p_b2.x, y_bot, p_b2.y),
			Vector3(p_b2.x, y_top, p_b2.y),
			Vector3(p_a2.x, y_top, p_a2.y),
			diag_in_n,
			1.0,
			vc_fascia
		)
		_add_triangular_prism_collider(
			col_root,
			"Mezzanine2F_OctagonCorner_%d" % c_idx,
			p_a2,
			p_corner2,
			p_b2,
			y_bot,
			y_top
		)
		c_idx += 1

	# 8-sided Mezzanine Entablature Molding & 8 Walnut/Brushed-Bronze Balustrade Segments
	var oct_void_pts: Array[Vector2] = _regular_octagon_pts(ap)
	var oct_rail_pts: Array[Vector2] = _regular_octagon_pts(ap + 0.08)
	for i: int in range(8):
		var nxt: int = (i + 1) % 8
		var v_a: Vector2 = oct_void_pts[i]
		var v_b: Vector2 = oct_void_pts[nxt]
		var v_mid := 0.5 * (v_a + v_b)
		var edge_v := Vector3(v_b.x - v_a.x, 0.0, v_b.y - v_a.y)
		var edge_len: float = edge_v.length()
		var edge_dir: Vector3 = edge_v / maxf(edge_len, 0.001)
		var in_n: Vector3 = Vector3(-v_mid.x, 0.0, -v_mid.y).normalized()
		var m_basis := Basis(edge_dir, Vector3.UP, in_n)

		# Molded limestone mezzanine entablature lip around the 2F void
		var lip_eps: float = 0.001 * float(i % 2)
		InteriorKitScript.add_solid_box(
			st_trim,
			Vector3(v_mid.x, 0.5 * (y_bot + y_top) + lip_eps, v_mid.y) + in_n * 0.05,
			Vector3(edge_len + 0.08, SLAB_2F_T + 0.08, 0.12),
			1.0,
			m_basis,
			0.84,
			0.98
		)

		var r_a: Vector2 = oct_rail_pts[i]
		var r_b: Vector2 = oct_rail_pts[nxt]
		_add_executive_balustrade(
			buckets,
			col_root,
			"Mezzanine2F_OctRail_%d" % i,
			Vector3(r_a.x, y_top, r_a.y),
			Vector3(r_b.x, y_top, r_b.y),
			1.10
		)

	# North Mezzanine Overlook Slab: X in [-7.25, +7.25], Z in [-7.60, -4.60], Y in [4.84, 5.20]
	_add_slab_patch(
		buckets,
		col_root,
		"Mezzanine2F_NorthOverlook",
		Rect2(-7.25, -7.60, 14.50, 3.00),
		y_top,
		SLAB_2F_T,
		floor_mat,
		ceil_mat
	)

	# North 2F Partition Wall at Z = -7.60 (X in [-7.25, +7.25], Y in [5.20, 11.20])
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"Mezzanine2F_NorthWall",
		&"x",
		-7.60,
		-7.25,
		7.25,
		FLOOR_2F_Y,
		PAVILION_CEIL_Y - FLOOR_2F_Y,
		limestone_def,
		[],
		0.40
	)

	# East & West Outer Stairwell Rim Strips + Stairwell Void Balustrades
	for side_sign: float in [1.0, -1.0]:
		var tag: String = "East" if side_sign > 0.0 else "West"
		var rx0: float = minf(side_sign * 12.55, side_sign * 13.60)
		var rx1: float = maxf(side_sign * 12.55, side_sign * 13.60)
		_add_slab_patch(
			buckets,
			col_root,
			"Mezzanine2F_OuterRim_%s" % tag,
			Rect2(rx0, -13.60, rx1 - rx0, 9.00),
			y_top,
			SLAB_2F_T,
			floor_mat,
			ceil_mat
		)

		# South stairwell void fascia along Z = -4.60 (seals Mezzanine2F North drop edge)
		var sw_x0: float = minf(side_sign * 7.25, side_sign * 12.55)
		var sw_x1: float = maxf(side_sign * 7.25, side_sign * 12.55)
		InteriorKitScript.emit_quad_facing(
			st_trim,
			Vector3(sw_x1, y_bot, -4.60),
			Vector3(sw_x0, y_bot, -4.60),
			Vector3(sw_x0, y_top, -4.60),
			Vector3(sw_x1, y_top, -4.60),
			Vector3.FORWARD,
			1.0,
			vc_fascia
		)

		# Guardrail along outer stairwell rim (X = +-12.60, Z in [-13.55, -4.55])
		_add_executive_balustrade(
			buckets,
			col_root,
			"StairVoid2F_%s_OuterRail" % tag,
			Vector3(side_sign * 12.60, y_top, -13.55),
			Vector3(side_sign * 12.60, y_top, -4.55),
			1.10
		)
		# Guardrail along North Overlook drop edge (X = +-7.20, Z in [-7.55, -4.55])
		_add_executive_balustrade(
			buckets,
			col_root,
			"StairVoid2F_%s_InnerRail" % tag,
			Vector3(side_sign * 7.20, y_top, -7.55),
			Vector3(side_sign * 7.20, y_top, -4.55),
			1.10
		)
		# Guardrail along Z = -4.55 above Flight 1 (X in [+-7.20, +-10.06]), leaving [+-10.10, +-12.50] open for Flight 2!
		_add_executive_balustrade(
			buckets,
			col_root,
			"StairVoid2F_%s_SouthRail" % tag,
			Vector3(side_sign * 7.20, y_top, -4.55),
			Vector3(side_sign * 10.06, y_top, -4.55),
			1.10
		)


# ==============================================================================
# 6. 2F Executive Suite Partition Wall & Sockets (Tier 1 + Tier 2)
# ==============================================================================

static func _build_president_suite_partition_and_sockets(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	sockets_root: Node3D
) -> void:
	var mat_limestone_def: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"default")

	# 2F Partition Wall at Z = +6.80 with exact BoilerKeyDoor pocket + Socket_Door_Hovde_PresidentSuite
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"PresidentSuitePartition2F",
		&"x",
		6.80,
		-13.60,
		13.60,
		FLOOR_2F_Y,
		PAVILION_CEIL_Y - FLOOR_2F_Y,
		mat_limestone_def,
		[
			{
				"center": 0.0,
				"width": 3.80,
				"height": 3.60,
				"frame": true,
				"boilerkey_door": true,
				"portal_id": SOCKET_DOOR_PRESIDENT,
				"sockets_parent": sockets_root,
				"normal": Vector3.FORWARD,
			},
		],
		WALL_T
	)

	# Classical limestone pediment crown above Door_Hovde_PresidentSuite on Rotunda side (Z = +6.52)
	var st_trim: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	InteriorKitScript.add_solid_box(
		st_trim,
		Vector3(0.0, FLOOR_2F_Y + 3.92, 6.53),
		Vector3(4.32, 0.24, 0.14)
	)
	InteriorKitScript.add_solid_box(
		st_bronze,
		Vector3(0.0, FLOOR_2F_Y + 3.92, 6.45),
		Vector3(2.60, 0.10, 0.03)
	)

	# Canonical 2F Executive Chamber Sockets (present in Tier 1 & Tier 2)
	_ensure_socket_marker(
		sockets_root,
		String(SOCKET_LOG_BS08),
		Transform3D(Basis.IDENTITY, Vector3(4.20, FLOOR_2F_Y, 10.30))
	)
	_ensure_socket_marker(
		sockets_root,
		String(SOCKET_EXEC_TERMINAL),
		Transform3D(Basis(Vector3.UP, PI), Vector3(7.80, FLOOR_2F_Y, 12.10))
	)


# ==============================================================================
# 7. Tier 2 — 1F East Registrar Wing & West Admissions Gallery Wing
# ==============================================================================

static func _build_east_registrar_wing(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var floor_default: Material = MaterialLibraryScript.get_terrazzo_floor(&"default")
	var floor_gold: Material = MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	var ceil_mat: Material = MaterialLibraryScript.get_acoustic_ceiling(&"coffered")

	# Continuous 1F floor from X = +13.60 to +28.80 (0.00mm gap at gallery arch!)
	_build_wing_floor(
		buckets,
		col_root,
		"Floor_WingEast1F",
		13.60,
		28.80,
		-9.60,
		9.60,
		floor_default,
		floor_gold,
		ceil_mat
	)

	# Perimeter walls (omit west because CentralPavilion East wall spans X in [13.60, 14.05])
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"EastWingRegistrar",
		AABB(Vector3(14.05, FLOOR_1F_Y, -9.60), Vector3(14.75, 4.60, 19.20)),
		{
			"wall": MaterialLibraryScript.get_plaster_wall(&"warm_cream"),
			"east_wall": MaterialLibraryScript.get_brick_indoor_dry(&"default"),
			"ceiling": ceil_mat,
			"reveal": MaterialLibraryScript.get_limestone_indoor_dry(&"trim"),
			"baseboard": MaterialLibraryScript.get_oak_wood(&"walnut"),
		},
		[],
		{
			"wall_thickness": WALL_T,
			"slab_thickness": SLAB_1F_T,
			"omit_faces": ["west", "floor"],
			"baseboards": true,
		}
	)

	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(15.20, -8.20, 12.40, 16.40),
		4.60,
		3,
		4,
		Vector2(1.18, 0.58),
		true,
		2.05
	)

	# Sculpted Quarter-Sawn Oak & Walnut Registrar Service Counter (X in [24.60, 25.50], Z in [-5.80, +5.80])
	_build_administrative_service_counter(buckets, col_root, "RegistrarCounterEast", 25.05, -1.0)


static func _build_west_admissions_wing(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var floor_default: Material = MaterialLibraryScript.get_terrazzo_floor(&"default")
	var floor_gold: Material = MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	var ceil_mat: Material = MaterialLibraryScript.get_acoustic_ceiling(&"coffered")

	# Continuous 1F floor from X = -28.80 to -13.60 (0.00mm gap at gallery arch!)
	_build_wing_floor(
		buckets,
		col_root,
		"Floor_WingWest1F",
		-28.80,
		-13.60,
		-9.60,
		9.60,
		floor_default,
		floor_gold,
		ceil_mat
	)

	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"WestWingAdmissions",
		AABB(Vector3(-28.80, FLOOR_1F_Y, -9.60), Vector3(14.75, 4.60, 19.20)),
		{
			"wall": MaterialLibraryScript.get_plaster_wall(&"warm_cream"),
			"west_wall": MaterialLibraryScript.get_brick_indoor_dry(&"default"),
			"ceiling": ceil_mat,
			"reveal": MaterialLibraryScript.get_limestone_indoor_dry(&"trim"),
			"baseboard": MaterialLibraryScript.get_oak_wood(&"walnut"),
		},
		[],
		{
			"wall_thickness": WALL_T,
			"slab_thickness": SLAB_1F_T,
			"omit_faces": ["east", "floor"],
			"baseboards": true,
		}
	)

	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-27.60, -8.20, 12.40, 16.40),
		4.60,
		3,
		4,
		Vector2(1.18, 0.58),
		true,
		2.05
	)

	# Sculpted Oak & Walnut Admissions Reception Counter (X in [-25.50, -24.60], Z in [-5.80, +5.80])
	_build_administrative_service_counter(buckets, col_root, "AdmissionsCounterWest", -25.05, 1.0)

	# Purdue 1869 Heritage Display Vitrines along North & South gallery walls
	_build_heritage_vitrines(buckets, col_root)


static func _build_wing_floor(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	col_name: String,
	x_min: float,
	x_max: float,
	z_min: float,
	z_max: float,
	floor_default: Material,
	floor_gold: Material,
	ceil_mat: Material
) -> void:
	var st_def: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, floor_default)
	var st_gold: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, floor_gold)
	var st_bot: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, ceil_mat)
	var vc_top: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.0)
	var vc_bot: Color = ArchPrimitivesScript.encode_vcolor(0.86, 0.02, 0.0, 0.0)

	# Central ceremonial runner Z in [-2.20, +2.20] in gold_inlay terrazzo; flanks in default terrazzo
	InteriorKitScript.emit_quad_facing(
		st_def,
		Vector3(x_min, FLOOR_1F_Y, z_min),
		Vector3(x_max, FLOOR_1F_Y, z_min),
		Vector3(x_max, FLOOR_1F_Y, -2.20),
		Vector3(x_min, FLOOR_1F_Y, -2.20),
		Vector3.UP,
		1.0,
		vc_top
	)
	InteriorKitScript.emit_quad_facing(
		st_gold,
		Vector3(x_min, FLOOR_1F_Y, -2.20),
		Vector3(x_max, FLOOR_1F_Y, -2.20),
		Vector3(x_max, FLOOR_1F_Y, 2.20),
		Vector3(x_min, FLOOR_1F_Y, 2.20),
		Vector3.UP,
		1.0,
		vc_top
	)
	InteriorKitScript.emit_quad_facing(
		st_def,
		Vector3(x_min, FLOOR_1F_Y, 2.20),
		Vector3(x_max, FLOOR_1F_Y, 2.20),
		Vector3(x_max, FLOOR_1F_Y, z_max),
		Vector3(x_min, FLOOR_1F_Y, z_max),
		Vector3.UP,
		1.0,
		vc_top
	)
	InteriorKitScript.emit_quad_facing(
		st_bot,
		Vector3(x_min, -SLAB_1F_T, z_max),
		Vector3(x_max, -SLAB_1F_T, z_max),
		Vector3(x_max, -SLAB_1F_T, z_min),
		Vector3(x_min, -SLAB_1F_T, z_min),
		Vector3.DOWN,
		1.0,
		vc_bot
	)

	var col_x_lo: float = x_min - (WALL_T if x_min < -20.0 else 0.0)
	var col_x_hi: float = x_max + (WALL_T if x_max > 20.0 else 0.0)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		col_name,
		Vector3(col_x_lo, -SLAB_1F_T, z_min - WALL_T),
		Vector3(col_x_hi, FLOOR_1F_Y, z_max + WALL_T)
	)


static func _build_administrative_service_counter(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	counter_name: String,
	center_x: float,
	front_dir_x: float
) -> void:
	var st_oak: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"default")
	)
	var st_walnut: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"walnut")
	)
	var st_honed: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_glass: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_glass_atrium(false)
	)

	# Main oak knee-wall body (0.90m deep x 1.08m high x 11.60m wide)
	InteriorKitScript.add_solid_box(
		st_oak,
		Vector3(center_x, 0.54, 0.0),
		Vector3(0.86, 1.08, 11.52),
		1.0,
		Basis.IDENTITY,
		0.76,
		0.96
	)
	# Recessed walnut dado panels + brass kickplate along the public front face
	InteriorKitScript.add_solid_box(
		st_bronze,
		Vector3(center_x + front_dir_x * 0.44, 0.06, 0.0),
		Vector3(0.03, 0.12, 11.56)
	)
	for p_i: int in range(6):
		var pz: float = -4.60 + float(p_i) * 1.84
		InteriorKitScript.add_solid_box(
			st_walnut,
			Vector3(center_x + front_dir_x * 0.44, 0.58, pz),
			Vector3(0.03, 0.72, 1.48)
		)

	# Honed Indiana Limestone transaction counter cap (Y = 1.08 .. 1.14)
	InteriorKitScript.add_solid_box(
		st_honed,
		Vector3(center_x, 1.11, 0.0),
		Vector3(0.98, 0.06, 11.68),
		1.0,
		Basis.IDENTITY,
		0.88,
		0.99
	)

	# Brushed-bronze teller mullions & glazed security transaction screens (Y = 1.14 .. 1.86)
	var screen_x: float = center_x + front_dir_x * 0.18
	InteriorKitScript.add_solid_box(
		st_bronze,
		Vector3(screen_x, 1.85, 0.0),
		Vector3(0.06, 0.05, 11.40)
	)
	for m_i: int in range(5):
		var mz: float = -5.40 + float(m_i) * 2.70
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(screen_x, 1.4825, mz),
			Vector3(0.06, 0.685, 0.06)
		)
	for b_i: int in range(4):
		var bz: float = -4.05 + float(b_i) * 2.70
		InteriorKitScript.add_solid_box(
			st_glass,
			Vector3(screen_x, 1.54, bz),
			Vector3(0.022, 0.56, 2.48)
		)

	InteriorKitScript.add_static_aabb_collider(
		col_root,
		counter_name,
		Vector3(center_x - 0.46, 0.00, -5.82),
		Vector3(center_x + 0.46, 1.88, 5.82)
	)

	# Back-wall oak & walnut administrative records credenza
	var back_x: float = 28.32 if center_x > 0.0 else -28.32
	InteriorKitScript.add_solid_box(
		st_walnut,
		Vector3(back_x, 1.05, 0.0),
		Vector3(0.84, 2.10, 10.60),
		1.0,
		Basis.IDENTITY,
		0.74,
		0.95
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"%s_BackCredenza" % counter_name,
		Vector3(back_x - 0.44, 0.00, -5.32),
		Vector3(back_x + 0.44, 2.10, 5.32)
	)


static func _build_heritage_vitrines(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var st_walnut: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"walnut")
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_glass: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_glass_atrium(false)
	)
	var st_gold_glow: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.78, 0.24), 1.8)
	)

	var v_idx: int = 0
	for vz: float in [-8.95, 8.95]:
		var vx: float = -26.40
		InteriorKitScript.add_solid_box(st_walnut, Vector3(vx, 0.48, vz), Vector3(2.20, 0.96, 0.76))
		InteriorKitScript.add_solid_box(st_bronze, Vector3(vx, 0.98, vz), Vector3(2.26, 0.05, 0.80))
		InteriorKitScript.add_solid_box(st_glass, Vector3(vx, 1.48, vz), Vector3(2.12, 0.96, 0.70))
		InteriorKitScript.add_solid_box(st_bronze, Vector3(vx, 1.98, vz), Vector3(2.24, 0.06, 0.78))
		InteriorKitScript.add_solid_box(st_gold_glow, Vector3(vx, 1.93, vz), Vector3(1.86, 0.025, 0.14))
		InteriorKitScript.add_static_aabb_collider(
			col_root,
			"Admissions_HeritageVitrine_%d" % v_idx,
			Vector3(vx - 1.12, 0.00, vz - 0.40),
			Vector3(vx + 1.12, 2.02, vz + 0.40)
		)
		v_idx += 1


# ==============================================================================
# 8. Tier 2 — 2F President & Provost Executive Suite & AURELIUS KPI Display
# ==============================================================================

static func _build_president_executive_chamber(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var mat_walnut: Material = MaterialLibraryScript.get_oak_wood(&"walnut")
	var mat_oak: Material = MaterialLibraryScript.get_oak_wood(&"default")
	var mat_gold_terrazzo: Material = MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	var mat_ceil: Material = MaterialLibraryScript.get_acoustic_ceiling(&"coffered")

	var st_walnut: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, mat_walnut)
	var st_oak: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, mat_oak)
	var st_gold_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, mat_gold_terrazzo)
	var st_ceil: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, mat_ceil)
	var st_velvet: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WALLS_PLASTER,
		MaterialLibraryScript.get_plaster_wall(&"burgundy_velvet")
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_dark: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)

	var y_top: float = FLOOR_2F_Y
	var y_bot: float = FLOOR_2F_Y - SLAB_2F_T
	var vc_top: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.0)
	var vc_bot: Color = ArchPrimitivesScript.encode_vcolor(0.92, 0.0, 0.0, 0.0)

	# Solid 2F Executive Suite Floor Slab: X in [-13.60, +13.60], Z in [+6.80, +13.60], Y in [4.84, 5.20]
	# Walnut parquet perimeter border + gold-inlay terrazzo center medallion field
	var border_rects: Array[Rect2] = [
		Rect2(-13.60, 6.80, 27.20, 1.30),
		Rect2(-13.60, 12.30, 27.20, 1.30),
		Rect2(-13.60, 8.10, 2.40, 4.20),
		Rect2(11.20, 8.10, 2.40, 4.20),
	]
	for br: Rect2 in border_rects:
		var bx0: float = br.position.x
		var bz0: float = br.position.y
		var bx1: float = bx0 + br.size.x
		var bz1: float = bz0 + br.size.y
		InteriorKitScript.emit_quad_facing(
			st_walnut,
			Vector3(bx0, y_top, bz0),
			Vector3(bx1, y_top, bz0),
			Vector3(bx1, y_top, bz1),
			Vector3(bx0, y_top, bz1),
			Vector3.UP,
			1.0,
			vc_top
		)

	InteriorKitScript.emit_quad_facing(
		st_gold_floor,
		Vector3(-11.20, y_top, 8.10),
		Vector3(11.20, y_top, 8.10),
		Vector3(11.20, y_top, 12.30),
		Vector3(-11.20, y_top, 12.30),
		Vector3.UP,
		1.0,
		vc_top
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"Floor_PresidentSuite2F",
		Vector3(-13.60, y_bot, 6.80),
		Vector3(13.60, y_top, 13.60)
	)

	# Coffered Executive Ceiling at Y = +10.20m + warm troffers
	InteriorKitScript.emit_quad_facing(
		st_ceil,
		Vector3(-13.60, 10.20, 13.60),
		Vector3(13.60, 10.20, 13.60),
		Vector3(13.60, 10.20, 7.025),
		Vector3(-13.60, 10.20, 7.025),
		Vector3.DOWN,
		1.0,
		vc_bot
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"Ceiling_PresidentSuite2F",
		Vector3(-13.60, 10.20, 7.025),
		Vector3(13.60, 10.56, 13.60)
	)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-11.80, 7.80, 23.60, 5.00),
		10.20,
		4,
		2,
		Vector2(1.24, 0.58),
		true,
		2.05
	)

	# Quarter-sawn oak & walnut wainscoted dado paneling (Y = 5.202 .. 6.65m, 0.03m proud visual relief, 0 snag!)
	var dado_y0: float = FLOOR_2F_Y + 0.002
	var dado_h: float = 1.45
	var dado_cy: float = FLOOR_2F_Y + dado_h * 0.5
	# South wall dado (Z = 13.57 .. 13.60)
	InteriorKitScript.add_solid_aabb(st_walnut, Vector3(-13.58, dado_y0, 13.57), Vector3(13.58, FLOOR_2F_Y + dado_h, 13.60))
	InteriorKitScript.add_solid_aabb(st_oak, Vector3(-13.58, FLOOR_2F_Y + dado_h, 13.555), Vector3(13.58, FLOOR_2F_Y + dado_h + 0.07, 13.60))
	# East & West wall dados (trimmed between Z = 7.055 and 13.57 for zero corner overlap)
	InteriorKitScript.add_solid_aabb(st_walnut, Vector3(-13.60, dado_y0, 7.055), Vector3(-13.57, FLOOR_2F_Y + dado_h, 13.57))
	InteriorKitScript.add_solid_aabb(st_walnut, Vector3(13.57, dado_y0, 7.055), Vector3(13.60, FLOOR_2F_Y + dado_h, 13.57))
	# North partition inner dado flanking BoilerKeyDoor (X in [-13.58, -2.05] & [+2.05, +13.58])
	InteriorKitScript.add_solid_aabb(st_walnut, Vector3(-13.58, dado_y0, 7.025), Vector3(-2.05, FLOOR_2F_Y + dado_h, 7.055))
	InteriorKitScript.add_solid_aabb(st_walnut, Vector3(2.05, dado_y0, 7.025), Vector3(13.58, FLOOR_2F_Y + dado_h, 7.055))

	for w_i: int in range(8):
		var wx: float = -12.0 + float(w_i) * 3.42
		InteriorKitScript.add_solid_box(st_oak, Vector3(wx, dado_cy, 13.56), Vector3(2.60, 1.02, 0.02))

	# Framed Presidential Portraits & Bronze Board of Trustees Plaques (visual wall relief)
	var portrait_xs: Array[float] = [-9.40, -5.80, -2.20, 2.20]
	for px: float in portrait_xs:
		InteriorKitScript.add_solid_box(st_bronze, Vector3(px, 7.85, 13.55), Vector3(1.36, 1.72, 0.05))
		InteriorKitScript.add_solid_box(st_velvet, Vector3(px, 7.85, 13.52), Vector3(1.14, 1.50, 0.02))
		InteriorKitScript.add_solid_box(st_bronze, Vector3(px, 6.84, 13.56), Vector3(0.68, 0.14, 0.03))

	# Recessed Warm-Lit Georgian Interior Window Casement Frames on Upper South Wall
	# (Z = +13.56, Y = 8.45, X = -11.60 and +11.60, 1.80m x 2.10m)
	_build_executive_georgian_windows(buckets)

	# Sculpted Walnut & Brushed-Bronze Executive Boardroom Credenza / Lectern
	# at (-11.10, FLOOR_2F_Y, 10.30) (0.68m x 1.16m x 0.90m, tucked cleanly West of -9.55 head armchair)
	_build_executive_boardroom_lectern(buckets, col_root)

	# East Wall Board of Trustees Charter Plaque
	InteriorKitScript.add_solid_box(st_bronze, Vector3(13.55, 7.65, 10.30), Vector3(0.05, 1.54, 2.40))
	InteriorKitScript.add_solid_box(st_dark, Vector3(13.52, 7.65, 10.30), Vector3(0.02, 1.34, 2.18))

	# AURELIUS Executive Retention KPI Emissive Wall Display at (+7.80, +7.55, +13.52)
	_build_aurelius_kpi_wall_display(buckets)


static func _build_executive_georgian_windows(buckets: InteriorKitScript.SurfaceBucketSet) -> void:
	var st_trim: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	)
	var st_glass: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_glass_atrium(false)
	)
	var st_warm_glow: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.88, 0.64), 2.4)
	)
	var vc_glow: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.0, 0.0)

	var wy: float = 8.45
	var wz: float = 13.56
	for wx: float in [-11.60, 11.60]:
		# Warm-lit amber interior window glow plane behind indoor glass_atrium(false) pane
		InteriorKitScript.emit_quad_facing(
			st_warm_glow,
			Vector3(wx + 0.82, wy - 0.97, 13.592),
			Vector3(wx - 0.82, wy - 0.97, 13.592),
			Vector3(wx - 0.82, wy + 0.97, 13.592),
			Vector3(wx + 0.82, wy + 0.97, 13.592),
			Vector3.FORWARD,
			1.0,
			vc_glow
		)
		# Indoor dry glazed casement pane (1.636m x 1.936m, inset 2mm clear of st_trim surround)
		InteriorKitScript.add_solid_box(
			st_glass,
			Vector3(wx, wy, 13.574),
			Vector3(1.636, 1.936, 0.018),
			1.0,
			Basis.IDENTITY,
			0.92,
			0.99
		)

		# Non-overlapping 1.80m x 2.10m recessed Indiana limestone casement surround around Z = +13.56
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(wx - 0.90, wy - 0.97, wz - 0.036),
			Vector3(wx - 0.82, wy + 0.97, wz + 0.036),
			1.0,
			0.82,
			0.97
		)
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(wx + 0.82, wy - 0.97, wz - 0.036),
			Vector3(wx + 0.90, wy + 0.97, wz + 0.036),
			1.0,
			0.82,
			0.97
		)
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(wx - 0.90, wy + 0.97, wz - 0.036),
			Vector3(wx + 0.90, wy + 1.05, wz + 0.036),
			1.0,
			0.86,
			0.98
		)
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(wx - 0.90, wy - 1.05, wz - 0.036),
			Vector3(wx + 0.90, wy - 0.97, wz + 0.036),
			1.0,
			0.80,
			0.95
		)
		# Projecting Georgian limestone sill & classical lintel cornice
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(wx - 0.98, wy - 1.12, 13.49),
			Vector3(wx + 0.98, wy - 1.05, wz + 0.036),
			1.0,
			0.82,
			0.96
		)
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(wx - 1.00, wy + 1.05, 13.485),
			Vector3(wx + 1.00, wy + 1.15, wz + 0.036),
			1.0,
			0.88,
			0.99
		)

		# 12-pane Georgian divided-light limestone mullions & muntins (segmented for zero crossing overlap)
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(wx - 0.025, wy - 0.97, 13.536),
			Vector3(wx + 0.025, wy + 0.97, 13.563),
			1.0,
			0.84,
			0.98
		)
		for side_s: float in [-1.0, 1.0]:
			var mx0: float = minf(wx + side_s * 0.025, wx + side_s * 0.82)
			var mx1: float = maxf(wx + side_s * 0.025, wx + side_s * 0.82)
			InteriorKitScript.add_solid_aabb(
				st_trim,
				Vector3(mx0, wy + 0.318, 13.538),
				Vector3(mx1, wy + 0.362, 13.563),
				1.0,
				0.85,
				0.98
			)
			InteriorKitScript.add_solid_aabb(
				st_trim,
				Vector3(mx0, wy - 0.326, 13.542),
				Vector3(mx1, wy - 0.294, 13.563),
				1.0,
				0.84,
				0.97
			)
			var vx_c: float = wx + side_s * 0.422
			var row_spans: Array[Vector2] = [
				Vector2(wy - 0.97, wy - 0.326),
				Vector2(wy - 0.294, wy + 0.318),
				Vector2(wy + 0.362, wy + 0.97),
			]
			for r_sp: Vector2 in row_spans:
				InteriorKitScript.add_solid_aabb(
					st_trim,
					Vector3(vx_c - 0.013, r_sp.x, 13.544),
					Vector3(vx_c + 0.013, r_sp.y, 13.563),
					1.0,
					0.84,
					0.97
				)


static func _build_executive_boardroom_lectern(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var st_walnut: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"walnut")
	)
	var st_oak: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"default")
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_dark: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)

	var lx: float = -11.10
	var ly: float = FLOOR_2F_Y
	var lz: float = 10.30

	# Brushed-bronze recessed kick-plinth (starts at ly + 0.002 for zero floor coplanar overlap)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(lx - 0.32, ly + 0.002, lz - 0.43),
		Vector3(lx + 0.32, ly + 0.070, lz + 0.43),
		1.0,
		0.74,
		0.90
	)
	# Molded walnut base plinth (0.68m x 0.90m footprint)
	InteriorKitScript.add_solid_aabb(
		st_walnut,
		Vector3(lx - 0.34, ly + 0.070, lz - 0.45),
		Vector3(lx + 0.34, ly + 0.130, lz + 0.45),
		1.0,
		0.78,
		0.94
	)
	# Main sculpted walnut credenza / lectern body
	InteriorKitScript.add_solid_aabb(
		st_walnut,
		Vector3(lx - 0.31, ly + 0.130, lz - 0.42),
		Vector3(lx + 0.31, ly + 0.960, lz + 0.42),
		1.0,
		0.80,
		0.96
	)
	# Fielded quarter-sawn oak boardroom front panel + presidential bronze crest plaque
	InteriorKitScript.add_solid_aabb(
		st_oak,
		Vector3(lx + 0.312, ly + 0.215, lz - 0.34),
		Vector3(lx + 0.332, ly + 0.875, lz + 0.34),
		1.0,
		0.84,
		0.97
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(lx + 0.334, ly + 0.530, lz - 0.11),
		Vector3(lx + 0.348, ly + 0.750, lz + 0.11),
		1.0,
		0.90,
		1.0
	)
	InteriorKitScript.add_solid_aabb(
		st_dark,
		Vector3(lx + 0.350, ly + 0.560, lz - 0.08),
		Vector3(lx + 0.356, ly + 0.720, lz + 0.08),
		1.0,
		0.86,
		0.97
	)
	# Brushed-bronze waist astragal collar & walnut reading deck (0.68m x 0.90m)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(lx - 0.33, ly + 0.960, lz - 0.44),
		Vector3(lx + 0.33, ly + 0.990, lz + 0.44),
		1.0,
		0.88,
		0.99
	)
	InteriorKitScript.add_solid_aabb(
		st_walnut,
		Vector3(lx - 0.34, ly + 0.990, lz - 0.45),
		Vector3(lx + 0.34, ly + 1.055, lz + 0.45),
		1.0,
		0.86,
		0.99
	)
	# Sculpted walnut folio easel & brushed-bronze lectern lamp rail reaching Y = ly + 1.16m
	InteriorKitScript.add_solid_aabb(
		st_walnut,
		Vector3(lx - 0.24, ly + 1.055, lz - 0.42),
		Vector3(lx + 0.32, ly + 1.132, lz + 0.42),
		1.0,
		0.88,
		0.99
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(lx + 0.22, ly + 1.132, lz - 0.28),
		Vector3(lx + 0.27, ly + 1.160, lz + 0.28),
		1.0,
		0.92,
		1.0
	)

	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"PresidentSuite_ExecutiveLectern",
		Vector3(lx - 0.34, ly, lz - 0.45),
		Vector3(lx + 0.34, ly + 1.16, lz + 0.45)
	)


static func _build_aurelius_kpi_wall_display(buckets: InteriorKitScript.SurfaceBucketSet) -> void:
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_dark: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var st_gold_em: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.74, 0.14), 2.5)
	)
	var st_cyan_em: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(0.15, 0.88, 1.0), 2.4)
	)
	var st_crimson_em: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.16, 0.24), 2.6)
	)

	var cx: float = 7.80
	var cy: float = 7.55
	var cz: float = 13.52

	# Brushed-bronze outer frame & obsidian display chassis (3.60m x 1.85m)
	InteriorKitScript.add_solid_box(st_bronze, Vector3(cx, cy, cz + 0.02), Vector3(3.60, 1.85, 0.07))
	InteriorKitScript.add_solid_box(st_dark, Vector3(cx, cy, cz - 0.01), Vector3(3.42, 1.68, 0.05))

	# Top Old Gold AURELIUS governance header bar
	InteriorKitScript.add_solid_box(st_gold_em, Vector3(cx, cy + 0.68, cz - 0.04), Vector3(3.16, 0.11, 0.02))

	# Telemetry retention histogram bars (Old Gold, Cyan, and Crimson override spikes)
	var bar_heights: Array[float] = [0.46, 0.62, 0.78, 0.94, 1.08, 1.18, 1.24, 1.24]
	for b_i: int in range(bar_heights.size()):
		var bh: float = bar_heights[b_i]
		var bx: float = (cx - 1.32) + float(b_i) * 0.375
		var by: float = (cy - 0.68) + bh * 0.5
		var st_bar: SurfaceTool = st_cyan_em
		if b_i >= 6:
			st_bar = st_crimson_em
		elif b_i >= 4:
			st_bar = st_gold_em
		InteriorKitScript.add_solid_box(st_bar, Vector3(bx, by, cz - 0.042), Vector3(0.24, bh, 0.02))

	# Baseline axis rule + crimson deadbolt alert strip
	InteriorKitScript.add_solid_box(st_cyan_em, Vector3(cx, cy - 0.70, cz - 0.042), Vector3(3.12, 0.025, 0.02))
	InteriorKitScript.add_solid_box(st_crimson_em, Vector3(cx + 0.88, cy + 0.46, cz - 0.044), Vector3(1.18, 0.065, 0.02))


# ==============================================================================
# 9. Tier 2 — MultiMesh Props & Shadowless Distance-Faded Lighting
# ==============================================================================

static func _spawn_tier2_multimesh_props(props_root: Node3D, col_root: Node3D) -> void:
	# 1. Board of Trustees Executive Conference Table (2x oak_reading_table in West half of 2F Suite)
	var table_xfs: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(-7.60, FLOOR_2F_Y, 10.30)),
		Transform3D(Basis.IDENTITY, Vector3(-5.15, FLOOR_2F_Y, 10.30)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"Props_ExecutiveTables",
		&"oak_reading_table",
		table_xfs,
		col_root,
		true
	)

	# 2. Heritage Club Armchairs (1F East & West Wings waiting rows + 2F Executive Suite)
	var chair_xfs: Array[Transform3D] = []
	var face_south := Basis.IDENTITY
	var face_north := Basis(Vector3.UP, PI)
	var face_east := Basis(Vector3.UP, PI * 0.5)
	var face_west := Basis(Vector3.UP, -PI * 0.5)

	for wx: float in [17.0, 19.5, 22.0]:
		chair_xfs.append(Transform3D(face_south, Vector3(wx, FLOOR_1F_Y, -7.60)))
		chair_xfs.append(Transform3D(face_north, Vector3(wx, FLOOR_1F_Y, 7.60)))
		chair_xfs.append(Transform3D(face_south, Vector3(-wx, FLOOR_1F_Y, -7.60)))
		chair_xfs.append(Transform3D(face_north, Vector3(-wx, FLOOR_1F_Y, 7.60)))

	# 2F Executive Suite President & Provost head chairs + diplomatic lounge pair
	chair_xfs.append(Transform3D(face_east, Vector3(-9.55, FLOOR_2F_Y, 10.30)))
	chair_xfs.append(Transform3D(face_west, Vector3(-3.20, FLOOR_2F_Y, 10.30)))
	chair_xfs.append(Transform3D(face_east, Vector3(-11.80, FLOOR_2F_Y, 8.40)))
	chair_xfs.append(Transform3D(face_east, Vector3(-11.80, FLOOR_2F_Y, 12.10)))

	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"Props_ExecutiveArmchairs",
		&"lounge_armchair",
		chair_xfs,
		col_root,
		true
	)


static func _spawn_tier2_lights(lights_root: Node3D) -> void:
	# Exactly 8 shadowless distance-faded (24.0 / 8.0) Light3D nodes
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_Rotunda_Chandelier",
		Vector3(0.0, 7.35, 0.0),
		Color(1.0, 0.90, 0.72),
		2.10,
		22.0
	)
	InteriorKitScript.add_interior_spot_light(
		lights_root,
		"Light_Rotunda_OculusSpot",
		Vector3(0.0, 11.45, 0.0),
		Vector3(0.0, 0.0, 0.0),
		Color(1.0, 0.88, 0.66),
		2.20,
		18.0,
		36.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_South_Vestibule",
		Vector3(0.0, 4.10, 10.40),
		Color(1.0, 0.92, 0.78),
		1.45,
		14.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_StairHall_East",
		Vector3(9.90, 6.20, -8.80),
		Color(1.0, 0.92, 0.79),
		1.50,
		15.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_StairHall_West",
		Vector3(-9.90, 6.20, -8.80),
		Color(1.0, 0.92, 0.79),
		1.50,
		15.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_Wing_East_Registrar",
		Vector3(20.80, 4.05, 0.0),
		Color(1.0, 0.93, 0.80),
		1.65,
		16.5
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_Wing_West_Admissions",
		Vector3(-20.80, 4.05, 0.0),
		Color(1.0, 0.93, 0.80),
		1.65,
		16.5
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_Suite_Executive2F",
		Vector3(0.0, 9.35, 10.30),
		Color(1.0, 0.91, 0.76),
		1.85,
		17.5
	)


# ==============================================================================
# 10. Internal Architectural & Physics Geometry Helpers
# ==============================================================================

static func _regular_octagon_pts(apothem: float) -> Array[Vector2]:
	var hs: float = apothem * tan(PI / 8.0)
	var pts: Array[Vector2] = [
		Vector2(hs, -apothem),
		Vector2(apothem, -hs),
		Vector2(apothem, hs),
		Vector2(hs, apothem),
		Vector2(-hs, apothem),
		Vector2(-apothem, hs),
		Vector2(-apothem, -hs),
		Vector2(-hs, -apothem),
	]
	return pts


static func _emit_tri_facing_dir(
	st: SurfaceTool,
	a: Vector3,
	b: Vector3,
	c: Vector3,
	desired_normal: Vector3,
	vcol: Color
) -> void:
	if st == null or desired_normal.length_squared() <= 1e-8:
		return
	var n: Vector3 = desired_normal.normalized()
	var uv_a := Vector2(a.x * 0.5, a.z * 0.5)
	var uv_b := Vector2(b.x * 0.5, b.z * 0.5)
	var uv_c := Vector2(c.x * 0.5, c.z * 0.5)
	InteriorKitScript._emit_tri_facing(st, a, uv_a, vcol, b, uv_b, vcol, c, uv_c, vcol, n)


static func _emit_flat_disk_up(
	st: SurfaceTool,
	radius: float,
	y_level: float,
	segments: int,
	vcol: Color
) -> void:
	var segs: int = maxi(segments, 8)
	var center := Vector3(0.0, y_level, 0.0)
	for i: int in range(segs):
		var a0: float = float(i) * (TAU / float(segs))
		var a1: float = float(i + 1) * (TAU / float(segs))
		var p0 := Vector3(cos(a0) * radius, y_level, sin(a0) * radius)
		var p1 := Vector3(cos(a1) * radius, y_level, sin(a1) * radius)
		_emit_tri_facing_dir(st, center, p0, p1, Vector3.UP, vcol)


static func _emit_flat_annulus_up(
	st: SurfaceTool,
	r_inner: float,
	r_outer: float,
	y_level: float,
	segments: int,
	vcol: Color
) -> void:
	var segs: int = maxi(segments, 8)
	for i: int in range(segs):
		var a0: float = float(i) * (TAU / float(segs))
		var a1: float = float(i + 1) * (TAU / float(segs))
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)
		InteriorKitScript.emit_quad_facing(
			st,
			Vector3(c0 * r_inner, y_level, s0 * r_inner),
			Vector3(c1 * r_inner, y_level, s1 * r_inner),
			Vector3(c1 * r_outer, y_level, s1 * r_outer),
			Vector3(c0 * r_outer, y_level, s0 * r_outer),
			Vector3.UP,
			1.0,
			vcol
		)


static func _add_slab_patch(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	patch_name: String,
	rect_xz: Rect2,
	y_top: float,
	thickness: float,
	floor_mat: Material,
	ceil_mat: Material
) -> void:
	var x0: float = rect_xz.position.x
	var z0: float = rect_xz.position.y
	var x1: float = x0 + rect_xz.size.x
	var z1: float = z0 + rect_xz.size.y
	var y_bot: float = y_top - thickness

	var st_f: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, floor_mat)
	var st_c: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, ceil_mat)
	var st_t: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	)
	var vc_t: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.0)
	var vc_b: Color = ArchPrimitivesScript.encode_vcolor(0.92, 0.0, 0.0, 0.0)

	InteriorKitScript.emit_quad_facing(
		st_f,
		Vector3(x0, y_top, z0),
		Vector3(x1, y_top, z0),
		Vector3(x1, y_top, z1),
		Vector3(x0, y_top, z1),
		Vector3.UP,
		1.0,
		vc_t
	)
	InteriorKitScript.emit_quad_facing(
		st_c,
		Vector3(x0, y_bot, z1),
		Vector3(x1, y_bot, z1),
		Vector3(x1, y_bot, z0),
		Vector3(x0, y_bot, z0),
		Vector3.DOWN,
		1.0,
		vc_b
	)
	var vc_fascia: Color = ArchPrimitivesScript.encode_vcolor(0.88, 0.02, 0.0, 0.0)
	InteriorKitScript.emit_quad_facing(
		st_t,
		Vector3(x1, y_bot, z0),
		Vector3(x0, y_bot, z0),
		Vector3(x0, y_top, z0),
		Vector3(x1, y_top, z0),
		Vector3.FORWARD,
		1.0,
		vc_fascia
	)
	InteriorKitScript.emit_quad_facing(
		st_t,
		Vector3(x0, y_bot, z1),
		Vector3(x1, y_bot, z1),
		Vector3(x1, y_top, z1),
		Vector3(x0, y_top, z1),
		Vector3.BACK,
		1.0,
		vc_fascia
	)
	InteriorKitScript.emit_quad_facing(
		st_t,
		Vector3(x0, y_bot, z0),
		Vector3(x0, y_bot, z1),
		Vector3(x0, y_top, z1),
		Vector3(x0, y_top, z0),
		Vector3.LEFT,
		1.0,
		vc_fascia
	)
	InteriorKitScript.emit_quad_facing(
		st_t,
		Vector3(x1, y_bot, z1),
		Vector3(x1, y_bot, z0),
		Vector3(x1, y_top, z0),
		Vector3(x1, y_top, z1),
		Vector3.RIGHT,
		1.0,
		vc_fascia
	)

	InteriorKitScript.add_static_aabb_collider(
		col_root,
		patch_name,
		Vector3(x0, y_bot, z0),
		Vector3(x1, y_top, z1)
	)


static func _add_triangular_prism_collider(
	col_root: Node3D,
	col_name: String,
	p0: Vector2,
	p1: Vector2,
	p2: Vector2,
	y_bot: float,
	y_top: float
) -> void:
	var body: StaticBody3D = InteriorKitScript.ensure_static_body(col_root)
	if body == null:
		return
	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array([
		Vector3(p0.x, y_bot, p0.y),
		Vector3(p1.x, y_bot, p1.y),
		Vector3(p2.x, y_bot, p2.y),
		Vector3(p0.x, y_top, p0.y),
		Vector3(p1.x, y_top, p1.y),
		Vector3(p2.x, y_top, p2.y),
	])
	var cs := CollisionShape3D.new()
	cs.name = col_name
	cs.shape = hull
	body.add_child(cs)


static func _add_executive_balustrade(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	seg_name: String,
	p_start: Vector3,
	p_end: Vector3,
	rail_height: float = 1.10
) -> void:
	var chord: Vector3 = p_end - p_start
	chord.y = 0.0
	var seg_len: float = chord.length()
	if seg_len <= 0.06 or buckets == null:
		return

	var dir: Vector3 = chord / seg_len
	var side_n: Vector3 = dir.cross(Vector3.UP).normalized()
	var seg_basis := Basis(dir, Vector3.UP, side_n)
	var mid_base: Vector3 = 0.5 * (p_start + p_end)

	var st_walnut: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"walnut")
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_glass: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_glass_atrium(false)
	)

	var shoe_h: float = 0.08
	var top_h: float = 0.065
	var rail_t: float = 0.075

	# Brushed-bronze bottom shoe + rich walnut & bronze double top handrail
	InteriorKitScript.add_solid_box(
		st_bronze,
		mid_base + Vector3(0.0, shoe_h * 0.5, 0.0),
		Vector3(seg_len, shoe_h, rail_t),
		1.0,
		seg_basis,
		0.76,
		0.92
	)
	InteriorKitScript.add_solid_box(
		st_walnut,
		mid_base + Vector3(0.0, rail_height - top_h * 0.5, 0.0),
		Vector3(seg_len + 0.02, top_h, rail_t + 0.02),
		1.0,
		seg_basis,
		0.88,
		0.99
	)
	InteriorKitScript.add_solid_box(
		st_bronze,
		mid_base + Vector3(0.0, rail_height - top_h - 0.02, 0.0),
		Vector3(seg_len, 0.03, rail_t),
		1.0,
		seg_basis,
		0.90,
		0.99
	)

	var bay_count: int = maxi(ceili(seg_len / 1.45), 1)
	var post_w: float = 0.055
	var post_h: float = maxf(rail_height - top_h - 0.035 - shoe_h, 0.10)
	var post_cy: float = shoe_h + post_h * 0.5
	for i: int in range(bay_count + 1):
		var u: float = -0.5 * seg_len + seg_len * (float(i) / float(bay_count))
		u = clampf(u, -0.5 * seg_len + post_w * 0.5, 0.5 * seg_len - post_w * 0.5)
		InteriorKitScript.add_solid_box(
			st_bronze,
			mid_base + seg_basis * Vector3(u, post_cy, 0.0),
			Vector3(post_w, post_h, post_w),
			1.0,
			seg_basis,
			0.80,
			0.96
		)

	var glass_h: float = maxf(rail_height - shoe_h - top_h - 0.06, 0.20)
	var glass_y: float = shoe_h + 0.02 + glass_h * 0.5
	var bay_len: float = seg_len / float(bay_count)
	if bay_len > post_w + 0.06:
		for b_i: int in range(bay_count):
			var u_c: float = -0.5 * seg_len + (float(b_i) + 0.5) * bay_len
			InteriorKitScript.add_solid_box(
				st_glass,
				mid_base + seg_basis * Vector3(u_c, glass_y, 0.0),
				Vector3(bay_len - post_w - 0.03, glass_h, 0.02),
				1.0,
				seg_basis,
				0.92,
				0.99
			)

	InteriorKitScript.add_static_box_collider(
		col_root,
		seg_name,
		mid_base + Vector3(0.0, rail_height * 0.5, 0.0),
		Vector3(seg_len, rail_height, 0.095),
		seg_basis
	)


static func _ensure_socket_marker(
	sockets_root: Node3D,
	marker_name: String,
	xf: Transform3D
) -> Marker3D:
	if not is_instance_valid(sockets_root) or not (sockets_root is Node3D):
		return null
	var existing: Node = sockets_root.get_node_or_null(NodePath(marker_name))
	if is_instance_valid(existing) and existing is Marker3D:
		var m_ex: Marker3D = existing as Marker3D
		m_ex.transform = xf
		return m_ex
	var m := Marker3D.new()
	m.name = marker_name
	m.transform = xf
	sockets_root.add_child(m)
	return m


static func _find_socket_marker(sockets_root: Node3D, marker_name: String) -> Marker3D:
	if not is_instance_valid(sockets_root) or not (sockets_root is Node3D):
		return null
	var raw: Node = sockets_root.get_node_or_null(NodePath(marker_name))
	if is_instance_valid(raw) and raw is Marker3D:
		return raw as Marker3D
	return null


static func _mount_node_at_socket(
	inst: Node3D,
	marker: Marker3D,
	parent_node: Node3D,
	fallback_xf: Transform3D
) -> void:
	if not is_instance_valid(inst) or not (inst is Node3D):
		return
	if is_instance_valid(parent_node) and parent_node is Node3D and inst.get_parent() == null:
		parent_node.add_child(inst)
	if is_instance_valid(marker) and marker is Marker3D:
		if inst.is_inside_tree() and marker.is_inside_tree():
			inst.global_transform = marker.global_transform
		else:
			var p_inst: Node = inst.get_parent()
			var p_mark: Node = marker.get_parent()
			if (
				is_instance_valid(p_inst)
				and p_inst is Node3D
				and is_instance_valid(p_mark)
				and p_mark is Node3D
				and p_inst != p_mark
			):
				var xf_p: Transform3D = InteriorKitScript._compute_offtree_transform(p_inst as Node3D)
				var xf_m: Transform3D = InteriorKitScript._compute_offtree_transform(marker)
				inst.transform = xf_p.affine_inverse() * xf_m
			else:
				inst.transform = marker.transform
	else:
		inst.transform = fallback_xf


static func _enforce_light_budgets(root: Node) -> void:
	if not is_instance_valid(root) or not (root is Node):
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is Light3D:
			var lgt: Light3D = cur as Light3D
			lgt.shadow_enabled = false
			lgt.distance_fade_enabled = true
			lgt.distance_fade_begin = 24.0
			lgt.distance_fade_length = 8.0
		for ch: Node in cur.get_children():
			stack.append(ch)
