class_name InteriorWALC
extends RefCounted
## AAA Walkable Procedural Interior for WALC · Wilmeth Active Learning Center.
## Features a monumental 22.0m x 22.0m x 18.5m 3-story Grand Central Rotunda with
## Purdue Old Gold & brushed-bronze compass terrazzo floor inlay, 8 fluted Corinthian
## honed-limestone columns, coffered skylight oculus drum, 2 optical BoilerKey turnstile
## vestibules (West Colonnade & South Centennial), sweeping white-terrazzo & quartersawn
## white-oak grand staircases (1F -> 2F -> 3F), 1F glass-mullioned active learning
## classrooms (WALC 1018 & WALC 1055), 2F Library of Engineering & Science Reading Room,
## and 3F Faraday-shielded Neural Weight Vault Mezzanine.

const InteriorKitScript = preload("res://procgen/InteriorKit.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")

const BUILDING_ID: StringName = &"walc"
const DISPLAY_NAME: String = "WALC · Wilmeth Active Learning Center"
const CANONICAL_WORLD_POS: Vector3 = Vector3(105.0, 0.0, 55.0)
const CANONICAL_YAW_DEG: float = 0.0
const INTERIOR_BOUNDS_LOCAL: AABB = AABB(Vector3(-26.10, -0.45, -34.60), Vector3(50.70, 20.05, 75.70))

const SHELL_INTERIOR_AABB: AABB = AABB(Vector3(-22.00, 0.00, -34.00), Vector3(46.00, 18.50, 71.00))
const OUTER_SLAB_RECT: Rect2 = Rect2(-22.00, -34.00, 46.00, 71.00)
const ROTUNDA_VOID_RECT: Rect2 = Rect2(-11.00, -11.00, 22.00, 22.00)
const OCULUS_VOID_RECT: Rect2 = Rect2(-6.50, -6.50, 13.00, 13.00)

const SCENE_BOILERKEY_DOOR: String = "res://entities/interactables/BoilerKeyDoor.tscn"
const SCENE_BRIGHTSPACE_LOG: String = "res://entities/interactables/BrightspaceAudioLog.tscn"
const SCENE_HACKABLE_TERMINAL: String = "res://entities/interactables/HackableTerminal.tscn"

const SOCKET_PORTAL_WEST: StringName = &"Portal_West_Colonnade"
const SOCKET_PORTAL_SOUTH: StringName = &"Portal_South_Centennial"
const SOCKET_LOG_BS01: StringName = &"Socket_Log_BS01"
const SOCKET_DOOR_WEIGHT_VAULT: StringName = &"Socket_Door_WALC_WeightVault"
const SOCKET_VAULT_TERMINAL: StringName = &"Socket_WALC_WeightVaultTerminal"

const VAULT_DOOR_ID: StringName = &"DOOR_WALC_WEIGHT_VAULT"
const VAULT_DOOR_LABEL: String = "WALC 3F · Neural Weight Vault"
const VAULT_TERMINAL_ID: StringName = &"term_walc_weight_vault"
const VAULT_TERMINAL_TYPE: StringName = &"relay"
const VAULT_TERMINAL_DISPLAY_NAME: String = "WALC 3F · Alignment Weight Vault Console"
const READING_LOG_ID: StringName = &"LOG_BS_01"

static var _scene_cache: Dictionary = {}
static var _custom_mesh_cache: Dictionary = {}


# ==============================================================================
# Public Static Interface & Metadata
# ==============================================================================

static func clear_cache() -> void:
	_scene_cache.clear()
	_custom_mesh_cache.clear()
	InteriorKitScript.clear_cache()


static func get_portal_specs() -> Array[Dictionary]:
	var west_local: Vector3 = Vector3(-22.225, 0.0, 0.0)
	var south_local: Vector3 = Vector3(0.0, 0.0, 37.225)
	var specs: Array[Dictionary] = [
		{
			"portal_id": SOCKET_PORTAL_WEST,
			"id": SOCKET_PORTAL_WEST,
			"socket_name": "Portal_West_Colonnade",
			"label": "WALC · West Corinthian Colonnade",
			"position": west_local,
			"local_pos": west_local,
			"world_pos": CANONICAL_WORLD_POS + west_local,
			"inward_normal": Vector3.RIGHT,
			"outward_normal": Vector3.LEFT,
			"normal": Vector3.LEFT,
			"width": 4.40,
			"height": 3.80,
			"wall_thickness": 0.45,
			"sill_height": 0.025,
			"for_boilerkey_door": false,
		},
		{
			"portal_id": SOCKET_PORTAL_SOUTH,
			"id": SOCKET_PORTAL_SOUTH,
			"socket_name": "Portal_South_Centennial",
			"label": "WALC · South Centennial Mall",
			"position": south_local,
			"local_pos": south_local,
			"world_pos": CANONICAL_WORLD_POS + south_local,
			"inward_normal": Vector3.FORWARD,
			"outward_normal": Vector3.BACK,
			"normal": Vector3.BACK,
			"width": 3.80,
			"height": 3.60,
			"wall_thickness": 0.45,
			"sill_height": 0.025,
			"for_boilerkey_door": false,
		},
	]
	return specs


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


static func build(tier: int = 2, mode: StringName = &"standalone") -> Node3D:
	return build_interior(tier, mode)


static func build_interior(tier: int = 2, mode: StringName = &"standalone") -> Node3D:
	var clamped_tier: int = clampi(tier, 0, 2)

	var root: Node3D = Node3D.new()
	root.name = "Interior_WALC"
	root.position = Vector3.ZERO
	root.set_meta("building_id", BUILDING_ID)
	root.set_meta("display_name", DISPLAY_NAME)
	root.set_meta("tier", clamped_tier)
	root.set_meta("mode", mode)
	root.set_meta("canonical_world_pos", CANONICAL_WORLD_POS)
	root.set_meta("canonical_yaw_deg", CANONICAL_YAW_DEG)
	root.set_meta("interior_bounds_local", INTERIOR_BOUNDS_LOCAL)
	root.set_meta("portal_specs", get_portal_specs())

	var geom_node: Node3D = Node3D.new()
	geom_node.name = "Geometry"
	root.add_child(geom_node)

	var col_node: Node3D = Node3D.new()
	col_node.name = "Colliders"
	root.add_child(col_node)

	var mm_node: Node3D = Node3D.new()
	mm_node.name = "MultiMeshes"
	root.add_child(mm_node)

	var sockets_node: Node3D = Node3D.new()
	sockets_node.name = "Sockets"
	root.add_child(sockets_node)

	var lights_node: Node3D = Node3D.new()
	lights_node.name = "Lights"
	root.add_child(lights_node)

	var interactables_node: Node3D = Node3D.new()
	interactables_node.name = "Interactables"
	root.add_child(interactables_node)

	var mats: Dictionary = _load_materials()
	var buckets: InteriorKitScript.SurfaceBucketSet = InteriorKitScript.create_bucket_set()

	if clamped_tier == 0:
		_build_exterior_portal_aprons(buckets, col_node, mats)
		_build_tier0_portals_and_vestibules(buckets, col_node, sockets_node, mats)
		_ensure_interior_gameplay_sockets(sockets_node)
		buckets.commit_to_single_multimaterial_mesh(geom_node, "WALC_Tier0_Portals")
	else:
		_build_outer_shell(buckets, col_node, sockets_node, mats)
		_build_exterior_portal_aprons(buckets, col_node, mats)
		_build_rotunda_compass_inlay(buckets, mats)
		_build_rotunda_columns_and_oculus(buckets, col_node, mats, clamped_tier == 2)
		_build_gallery_slabs_and_grand_stairs(buckets, col_node, mats)
		_build_reading_room_shell_and_tables(buckets, col_node, mm_node, mats, clamped_tier == 2)
		_build_weight_vault_shell(buckets, col_node, sockets_node, mats, clamped_tier == 2)
		_ensure_interior_gameplay_sockets(sockets_node)

		if clamped_tier == 2:
			_build_vestibules_and_turnstiles(buckets, col_node, mats)
			_build_active_learning_classrooms(buckets, col_node, mats)
			_build_east_heritage_donor_wall(buckets, mats)
			_build_reading_room_stacks_and_trim(buckets, col_node, mats)
			_build_gallery_lounge_alcoves(col_node, mm_node, mats)
			_build_weight_vault_interior(buckets, col_node, mm_node, mats)

		buckets.commit_buckets(geom_node, "WALC")

		InteriorKitScript.add_interior_reflection_probe(
			lights_node,
			"WALC_RotundaProbe",
			Vector3(0.0, 9.25, 1.50),
			Vector3(47.0, 19.5, 72.0),
			Color(0.28, 0.25, 0.21),
			0.72
		)

		if clamped_tier == 2:
			_build_tier2_lights(lights_node)

	InteriorKitScript.sanitize_interior_hierarchy(root)
	return root


static func mount_interactables(interior_root: Node3D) -> Array[Node3D]:
	var mounted: Array[Node3D] = []
	if not is_instance_valid(interior_root) or not (interior_root is Node3D):
		return mounted

	var sockets_node: Node3D = null
	var raw_sockets: Node = interior_root.get_node_or_null("Sockets")
	if is_instance_valid(raw_sockets) and raw_sockets is Node3D:
		sockets_node = raw_sockets as Node3D

	var interactables_parent: Node3D = null
	var raw_inter: Node = interior_root.get_node_or_null("Interactables")
	if is_instance_valid(raw_inter) and raw_inter is Node3D:
		interactables_parent = raw_inter as Node3D
	else:
		interactables_parent = Node3D.new()
		interactables_parent.name = "Interactables"
		interior_root.add_child(interactables_parent)

	# 1. BoilerKeyDoor at Sockets/Socket_Door_WALC_WeightVault
	var existing_door: Node3D = _find_mounted_interactable(
		interactables_parent,
		"Door_WALC_WeightVault",
		&"door_id",
		VAULT_DOOR_ID
	)
	if is_instance_valid(existing_door) and existing_door is Node3D:
		mounted.append(existing_door)
	elif is_instance_valid(sockets_node) and sockets_node is Node3D:
		var raw_door_mk: Node = sockets_node.get_node_or_null("Socket_Door_WALC_WeightVault")
		if is_instance_valid(raw_door_mk) and raw_door_mk is Marker3D:
			var door_scene: PackedScene = _load_packed_scene(SCENE_BOILERKEY_DOOR)
			if is_instance_valid(door_scene) and door_scene is PackedScene:
				var door_var: Node = door_scene.instantiate()
				if is_instance_valid(door_var) and door_var is Node3D:
					var door_inst: Node3D = door_var as Node3D
					door_inst.name = "Door_WALC_WeightVault"
					door_inst.set(&"is_tunnel_hatch", false)
					door_inst.set(&"door_id", VAULT_DOOR_ID)
					door_inst.set(&"door_label", VAULT_DOOR_LABEL)
					door_inst.set(&"open_slide_distance", 2.85)
					InteriorKitScript.mount_boilerkey_door(
						door_inst,
						raw_door_mk as Marker3D,
						interactables_parent
					)
					mounted.append(door_inst)

	# 2. BrightspaceAudioLog at Sockets/Socket_Log_BS01
	var existing_log: Node3D = _find_mounted_interactable(
		interactables_parent,
		"AudioLog_BS01",
		&"log_id",
		READING_LOG_ID
	)
	if is_instance_valid(existing_log) and existing_log is Node3D:
		mounted.append(existing_log)
	elif is_instance_valid(sockets_node) and sockets_node is Node3D:
		var raw_log_mk: Node = sockets_node.get_node_or_null("Socket_Log_BS01")
		if is_instance_valid(raw_log_mk) and raw_log_mk is Marker3D:
			var log_scene: PackedScene = _load_packed_scene(SCENE_BRIGHTSPACE_LOG)
			if is_instance_valid(log_scene) and log_scene is PackedScene:
				var log_var: Node = log_scene.instantiate()
				if is_instance_valid(log_var) and log_var is Node3D:
					var log_inst: Node3D = log_var as Node3D
					log_inst.name = "AudioLog_BS01"
					log_inst.set(&"log_id", READING_LOG_ID)
					interactables_parent.add_child(log_inst)
					_align_node_to_socket(log_inst, raw_log_mk as Marker3D, interactables_parent)
					mounted.append(log_inst)

	# 3. HackableTerminal at Sockets/Socket_WALC_WeightVaultTerminal
	var existing_term: Node3D = _find_mounted_interactable(
		interactables_parent,
		"Terminal_WALC_WeightVault",
		&"terminal_id",
		VAULT_TERMINAL_ID
	)
	if is_instance_valid(existing_term) and existing_term is Node3D:
		mounted.append(existing_term)
	elif is_instance_valid(sockets_node) and sockets_node is Node3D:
		var raw_term_mk: Node = sockets_node.get_node_or_null("Socket_WALC_WeightVaultTerminal")
		if is_instance_valid(raw_term_mk) and raw_term_mk is Marker3D:
			var term_scene: PackedScene = _load_packed_scene(SCENE_HACKABLE_TERMINAL)
			if is_instance_valid(term_scene) and term_scene is PackedScene:
				var term_var: Node = term_scene.instantiate()
				if is_instance_valid(term_var) and term_var is Node3D:
					var term_inst: Node3D = term_var as Node3D
					term_inst.name = "Terminal_WALC_WeightVault"
					term_inst.set(&"terminal_id", VAULT_TERMINAL_ID)
					term_inst.set(&"terminal_type", VAULT_TERMINAL_TYPE)
					term_inst.set(&"display_name", VAULT_TERMINAL_DISPLAY_NAME)
					interactables_parent.add_child(term_inst)
					term_inst.set(&"display_name", VAULT_TERMINAL_DISPLAY_NAME)
					_align_node_to_socket(term_inst, raw_term_mk as Marker3D, interactables_parent)
					mounted.append(term_inst)

	_enforce_light_budgets_recursive(interior_root)
	InteriorKitScript.sanitize_interior_hierarchy(interior_root)
	return mounted


# ==============================================================================
# Dry Indoor PBR Material Palette
# ==============================================================================

static func _load_materials() -> Dictionary:
	return {
		"brick": MaterialLibraryScript.get_brick_indoor_dry(&"default"),
		"lime": MaterialLibraryScript.get_limestone_indoor_dry(&"default"),
		"lime_honed": MaterialLibraryScript.get_limestone_indoor_dry(&"honed"),
		"lime_trim": MaterialLibraryScript.get_limestone_indoor_dry(&"trim"),
		"terrazzo": MaterialLibraryScript.get_terrazzo_floor(&"default"),
		"terrazzo_gold": MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay"),
		"terrazzo_dark": MaterialLibraryScript.get_terrazzo_floor(&"dark"),
		"cold_aisle": MaterialLibraryScript.get_epoxy_shop_floor(&"cold_aisle"),
		"plaster": MaterialLibraryScript.get_plaster_wall(&"warm_cream"),
		"plaster_white": MaterialLibraryScript.get_plaster_wall(&"default"),
		"burgundy": MaterialLibraryScript.get_plaster_wall(&"burgundy_velvet"),
		"sage": MaterialLibraryScript.get_plaster_wall(&"sage_ece"),
		"ceil_coffered": MaterialLibraryScript.get_acoustic_ceiling(&"coffered"),
		"ceil_default": MaterialLibraryScript.get_acoustic_ceiling(&"default"),
		"oak": MaterialLibraryScript.get_oak_wood(&"default"),
		"walnut": MaterialLibraryScript.get_oak_wood(&"walnut"),
		"faraday": MaterialLibraryScript.get_copper_faraday_mesh(),
		"dark_metal": MaterialLibraryScript.get_dark_metal(),
		"bronze_gold": MaterialLibraryScript.get_bronze_gold_metal(),
		"glass": MaterialLibraryScript.get_glass_atrium(false),
		"emissive_skylight": MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.94, 0.80, 1.0), 2.4),
		"emissive_cyan": MaterialLibraryScript.get_emissive_accent(Color(0.16, 0.90, 1.0, 1.0), 2.3),
		"emissive_gold": MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.78, 0.22, 1.0), 2.2),
	}


# ==============================================================================
# Exterior Portal Walk-In Threshold Aprons (All Tiers: 0, 1 & 2)
# ==============================================================================

static func _build_exterior_portal_aprons(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_node: Node3D,
	mats: Dictionary
) -> void:
	var st_apron_top: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		mats["lime_honed"] as Material
	)
	var st_apron_skirt: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		mats["lime_trim"] as Material
	)

	var vc_top: Color = Color(0.95, 0.02, 0.0, 0.0)
	var vc_skirt: Color = Color(0.84, 0.02, 0.0, 0.0)
	var vc_soffit: Color = Color(0.68, 0.0, 0.0, 0.0)

	# 1. West Colonnade Threshold & Portico Apron: X in [-26.00, -22.00], Z in [-4.40, +4.40]
	# Abuts X = -22.00 with 0.000m overlap & supports Route A1 walk-in from X = -24.5
	InteriorKitScript.emit_quad_facing(
		st_apron_top,
		Vector3(-26.00, 0.00, -4.40),
		Vector3(-22.00, 0.00, -4.40),
		Vector3(-22.00, 0.00, 4.40),
		Vector3(-26.00, 0.00, 4.40),
		Vector3.UP,
		1.0,
		vc_top
	)
	InteriorKitScript.emit_quad_facing(
		st_apron_skirt,
		Vector3(-26.00, -0.35, -4.40),
		Vector3(-26.00, -0.35, 4.40),
		Vector3(-26.00, 0.00, 4.40),
		Vector3(-26.00, 0.00, -4.40),
		Vector3.LEFT,
		1.0,
		vc_skirt
	)
	InteriorKitScript.emit_quad_facing(
		st_apron_skirt,
		Vector3(-22.00, -0.35, -4.40),
		Vector3(-26.00, -0.35, -4.40),
		Vector3(-26.00, 0.00, -4.40),
		Vector3(-22.00, 0.00, -4.40),
		Vector3.FORWARD,
		1.0,
		vc_skirt
	)
	InteriorKitScript.emit_quad_facing(
		st_apron_skirt,
		Vector3(-26.00, -0.35, 4.40),
		Vector3(-22.00, -0.35, 4.40),
		Vector3(-22.00, 0.00, 4.40),
		Vector3(-26.00, 0.00, 4.40),
		Vector3.BACK,
		1.0,
		vc_skirt
	)
	InteriorKitScript.emit_quad_facing(
		st_apron_skirt,
		Vector3(-26.00, -0.35, 4.40),
		Vector3(-22.00, -0.35, 4.40),
		Vector3(-22.00, -0.35, -4.40),
		Vector3(-26.00, -0.35, -4.40),
		Vector3.DOWN,
		1.0,
		vc_soffit
	)
	InteriorKitScript.add_static_aabb_collider(
		col_node,
		"WestPortal_ThresholdApron",
		Vector3(-26.00, -0.35, -4.40),
		Vector3(-22.00, 0.00, 4.40)
	)

	# 2. South Centennial Threshold & Stoop Apron: X in [-4.40, +4.40], Z in [+37.00, +41.00]
	# Abuts Z = +37.00 with 0.000m overlap & supports Route B1 walk-in from Z = +39.5
	InteriorKitScript.emit_quad_facing(
		st_apron_top,
		Vector3(-4.40, 0.00, 37.00),
		Vector3(4.40, 0.00, 37.00),
		Vector3(4.40, 0.00, 41.00),
		Vector3(-4.40, 0.00, 41.00),
		Vector3.UP,
		1.0,
		vc_top
	)
	InteriorKitScript.emit_quad_facing(
		st_apron_skirt,
		Vector3(-4.40, -0.35, 41.00),
		Vector3(4.40, -0.35, 41.00),
		Vector3(4.40, 0.00, 41.00),
		Vector3(-4.40, 0.00, 41.00),
		Vector3.BACK,
		1.0,
		vc_skirt
	)
	InteriorKitScript.emit_quad_facing(
		st_apron_skirt,
		Vector3(-4.40, -0.35, 37.00),
		Vector3(-4.40, -0.35, 41.00),
		Vector3(-4.40, 0.00, 41.00),
		Vector3(-4.40, 0.00, 37.00),
		Vector3.LEFT,
		1.0,
		vc_skirt
	)
	InteriorKitScript.emit_quad_facing(
		st_apron_skirt,
		Vector3(4.40, -0.35, 41.00),
		Vector3(4.40, -0.35, 37.00),
		Vector3(4.40, 0.00, 37.00),
		Vector3(4.40, 0.00, 41.00),
		Vector3.RIGHT,
		1.0,
		vc_skirt
	)
	InteriorKitScript.emit_quad_facing(
		st_apron_skirt,
		Vector3(-4.40, -0.35, 41.00),
		Vector3(4.40, -0.35, 41.00),
		Vector3(4.40, -0.35, 37.00),
		Vector3(-4.40, -0.35, 37.00),
		Vector3.DOWN,
		1.0,
		vc_soffit
	)
	InteriorKitScript.add_static_aabb_collider(
		col_node,
		"SouthPortal_ThresholdApron",
		Vector3(-4.40, -0.35, 37.00),
		Vector3(4.40, 0.00, 41.00)
	)


# ==============================================================================
# Tier 0: Exterior Portal Frames & Shallow Dark Vestibule Backdrops
# ==============================================================================

static func _build_tier0_portals_and_vestibules(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_node: Node3D,
	sockets_node: Node3D,
	mats: Dictionary
) -> void:
	var mat_floor_dark: Material = mats["terrazzo_dark"] as Material
	var mat_ceil: Material = mats["ceil_default"] as Material
	var mat_wall: Material = mats["lime_honed"] as Material
	var mat_back: Material = mats["dark_metal"] as Material

	var st_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, mat_floor_dark)
	var st_ceil: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, mat_ceil)
	var st_wall: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, mat_wall)
	var st_back: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_back)

	# 1. West Corinthian Colonnade Portal & 2.2m shallow dark vestibule
	InteriorKitScript.add_portal_frame_and_reveals(
		buckets,
		col_node,
		sockets_node,
		Vector3(-22.225, 0.0, 0.0),
		Vector3.RIGHT,
		4.40,
		3.80,
		0.45,
		false,
		SOCKET_PORTAL_WEST
	)
	var vc_dark: Color = Color(0.55, 0.0, 0.0, 0.0)
	var vc_mid: Color = Color(0.75, 0.0, 0.0, 0.0)
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(-22.00, 0.0, -2.35),
		Vector3(-19.80, 0.0, -2.35),
		Vector3(-19.80, 0.0, 2.35),
		Vector3(-22.00, 0.0, 2.35),
		Vector3.UP,
		1.0,
		vc_mid
	)
	InteriorKitScript.emit_quad_facing(
		st_ceil,
		Vector3(-22.45, 3.92, 2.35),
		Vector3(-19.80, 3.92, 2.35),
		Vector3(-19.80, 3.92, -2.35),
		Vector3(-22.45, 3.92, -2.35),
		Vector3.DOWN,
		1.0,
		vc_dark
	)
	InteriorKitScript.emit_quad_facing(
		st_wall,
		Vector3(-22.00, 0.0, -2.35),
		Vector3(-19.80, 0.0, -2.35),
		Vector3(-19.80, 3.92, -2.35),
		Vector3(-22.00, 3.92, -2.35),
		Vector3.BACK,
		1.0,
		vc_mid
	)
	InteriorKitScript.emit_quad_facing(
		st_wall,
		Vector3(-19.80, 0.0, 2.35),
		Vector3(-22.00, 0.0, 2.35),
		Vector3(-22.00, 3.92, 2.35),
		Vector3(-19.80, 3.92, 2.35),
		Vector3.FORWARD,
		1.0,
		vc_mid
	)
	InteriorKitScript.emit_quad_facing(
		st_back,
		Vector3(-19.80, 0.0, -2.35),
		Vector3(-19.80, 0.0, 2.35),
		Vector3(-19.80, 3.92, 2.35),
		Vector3(-19.80, 3.92, -2.35),
		Vector3.LEFT,
		1.0,
		vc_dark
	)
	InteriorKitScript.add_static_aabb_collider(
		col_node,
		"Tier0_WestVest_Floor",
		Vector3(-22.00, -0.35, -2.50),
		Vector3(-19.60, 0.0, 2.50)
	)
	InteriorKitScript.add_static_aabb_collider(
		col_node,
		"Tier0_WestVest_Back",
		Vector3(-19.80, 0.0, -2.50),
		Vector3(-19.55, 4.00, 2.50)
	)

	# 2. South Centennial Mall Portal & 2.2m shallow dark vestibule
	InteriorKitScript.add_portal_frame_and_reveals(
		buckets,
		col_node,
		sockets_node,
		Vector3(0.0, 0.0, 37.225),
		Vector3.FORWARD,
		3.80,
		3.60,
		0.45,
		false,
		SOCKET_PORTAL_SOUTH
	)
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(-2.05, 0.0, 34.80),
		Vector3(2.05, 0.0, 34.80),
		Vector3(2.05, 0.0, 37.00),
		Vector3(-2.05, 0.0, 37.00),
		Vector3.UP,
		1.0,
		vc_mid
	)
	InteriorKitScript.emit_quad_facing(
		st_ceil,
		Vector3(-2.05, 3.72, 37.45),
		Vector3(2.05, 3.72, 37.45),
		Vector3(2.05, 3.72, 34.80),
		Vector3(-2.05, 3.72, 34.80),
		Vector3.DOWN,
		1.0,
		vc_dark
	)
	InteriorKitScript.emit_quad_facing(
		st_wall,
		Vector3(-2.05, 0.0, 37.00),
		Vector3(-2.05, 0.0, 34.80),
		Vector3(-2.05, 3.72, 34.80),
		Vector3(-2.05, 3.72, 37.00),
		Vector3.RIGHT,
		1.0,
		vc_mid
	)
	InteriorKitScript.emit_quad_facing(
		st_wall,
		Vector3(2.05, 0.0, 34.80),
		Vector3(2.05, 0.0, 37.00),
		Vector3(2.05, 3.72, 37.00),
		Vector3(2.05, 3.72, 34.80),
		Vector3.LEFT,
		1.0,
		vc_mid
	)
	InteriorKitScript.emit_quad_facing(
		st_back,
		Vector3(-2.05, 0.0, 34.80),
		Vector3(2.05, 0.0, 34.80),
		Vector3(2.05, 3.72, 34.80),
		Vector3(-2.05, 3.72, 34.80),
		Vector3.BACK,
		1.0,
		vc_dark
	)
	InteriorKitScript.add_static_aabb_collider(
		col_node,
		"Tier0_SouthVest_Floor",
		Vector3(-2.20, -0.35, 34.60),
		Vector3(2.20, 0.0, 37.00)
	)
	InteriorKitScript.add_static_aabb_collider(
		col_node,
		"Tier0_SouthVest_Back",
		Vector3(-2.20, 0.0, 34.55),
		Vector3(2.20, 3.85, 34.80)
	)


static func _ensure_interior_gameplay_sockets(sockets_node: Node3D) -> void:
	if not is_instance_valid(sockets_node) or not (sockets_node is Node3D):
		return

	if sockets_node.get_node_or_null("Socket_Log_BS01") == null:
		var mk_log: Marker3D = Marker3D.new()
		mk_log.name = "Socket_Log_BS01"
		mk_log.transform = Transform3D(Basis.IDENTITY, Vector3(2.40, 5.50, -23.00))
		sockets_node.add_child(mk_log)

	if sockets_node.get_node_or_null("Socket_Door_WALC_WeightVault") == null:
		var mk_door: Marker3D = Marker3D.new()
		mk_door.name = "Socket_Door_WALC_WeightVault"
		var door_basis: Basis = Basis(Vector3.LEFT, Vector3.UP, Vector3.FORWARD)
		mk_door.transform = Transform3D(door_basis, Vector3(0.0, 11.00, 17.50))
		sockets_node.add_child(mk_door)

	if sockets_node.get_node_or_null("Socket_WALC_WeightVaultTerminal") == null:
		var mk_term: Marker3D = Marker3D.new()
		mk_term.name = "Socket_WALC_WeightVaultTerminal"
		var term_basis: Basis = Basis.IDENTITY.rotated(Vector3.UP, PI)
		mk_term.transform = Transform3D(term_basis, Vector3(0.0, 11.00, 32.00))
		sockets_node.add_child(mk_term)


# ==============================================================================
# Tier 1 & Tier 2: Outer Shell, Grand Rotunda, Compass Inlay, Oculus & Stairs
# ==============================================================================

static func _build_outer_shell(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_node: Node3D,
	sockets_node: Node3D,
	mats: Dictionary
) -> void:
	var shell_mats: Dictionary = {
		"wall": mats["lime"],
		"north_wall": mats["brick"],
		"east_wall": mats["brick"],
		"floor": mats["terrazzo"],
		"ceiling": mats["ceil_coffered"],
		"reveal": mats["lime_trim"],
		"baseboard": mats["walnut"],
	}
	var shell_openings: Array[Dictionary] = [
		{
			"wall": "west",
			"center": 0.0,
			"width": 4.40,
			"height": 3.80,
			"sill_y": 0.0,
			"frame": true,
			"for_boilerkey_door": false,
			"portal_id": SOCKET_PORTAL_WEST,
			"sockets_parent": sockets_node,
		},
		{
			"wall": "south",
			"center": 0.0,
			"width": 3.80,
			"height": 3.60,
			"sill_y": 0.0,
			"frame": true,
			"for_boilerkey_door": false,
			"portal_id": SOCKET_PORTAL_SOUTH,
			"sockets_parent": sockets_node,
		},
	]
	var shell_opts: Dictionary = {
		"wall_thickness": 0.45,
		"slab_thickness": 0.35,
		"baseboards": true,
		"sockets_parent": sockets_node,
		"ceiling_voids": [OCULUS_VOID_RECT],
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_node,
		"WALC_OuterShell",
		SHELL_INTERIOR_AABB,
		shell_mats,
		shell_openings,
		shell_opts
	)


static func _emit_flat_annulus_up(
	st: SurfaceTool,
	center_xz: Vector2,
	y_level: float,
	r_inner: float,
	r_outer: float,
	segments: int,
	uv_scale: float,
	ao: float
) -> void:
	var segs: int = maxi(segments, 8)
	var vc: Color = ArchPrimitivesScript.encode_vcolor(ao, 0.01, 0.0, 0.0)
	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float(i + 1) / float(segs)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)

		if r_inner <= 0.001:
			var p_c: Vector3 = Vector3(center_xz.x, y_level, center_xz.y)
			var p_0: Vector3 = Vector3(center_xz.x + r_outer * c0, y_level, center_xz.y + r_outer * s0)
			var p_1: Vector3 = Vector3(center_xz.x + r_outer * c1, y_level, center_xz.y + r_outer * s1)
			InteriorKitScript._emit_tri_facing(
				st,
				p_c, Vector2(p_c.x * uv_scale, p_c.z * uv_scale), vc,
				p_0, Vector2(p_0.x * uv_scale, p_0.z * uv_scale), vc,
				p_1, Vector2(p_1.x * uv_scale, p_1.z * uv_scale), vc,
				Vector3.UP
			)
		else:
			var p00: Vector3 = Vector3(center_xz.x + r_inner * c0, y_level, center_xz.y + r_inner * s0)
			var p10: Vector3 = Vector3(center_xz.x + r_outer * c0, y_level, center_xz.y + r_outer * s0)
			var p11: Vector3 = Vector3(center_xz.x + r_outer * c1, y_level, center_xz.y + r_outer * s1)
			var p01: Vector3 = Vector3(center_xz.x + r_inner * c1, y_level, center_xz.y + r_inner * s1)
			InteriorKitScript.emit_quad_facing(
				st,
				p00,
				p10,
				p11,
				p01,
				Vector3.UP,
				uv_scale,
				Color(ao, 0.01, 0.0, 0.0)
			)


static func _build_rotunda_compass_inlay(
	buckets: InteriorKitScript.SurfaceBucketSet,
	mats: Dictionary
) -> void:
	var st_dark: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		mats["terrazzo_dark"] as Material
	)
	var st_gold_floor: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		mats["terrazzo_gold"] as Material
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		mats["bronze_gold"] as Material
	)

	# Visual-only non-coplanar stepped inlay rings (zero Z-fighting, zero physics snag)
	_emit_flat_annulus_up(st_dark, Vector2.ZERO, 0.003, 4.20, 5.40, 32, 0.45, 0.94)
	_emit_flat_annulus_up(st_gold_floor, Vector2.ZERO, 0.004, 0.85, 4.20, 32, 0.45, 0.98)

	# Brushed-bronze bezel rings + central medallion + 8-point Purdue compass rose
	_emit_flat_annulus_up(st_bronze, Vector2.ZERO, 0.0055, 5.32, 5.44, 32, 0.80, 0.99)
	_emit_flat_annulus_up(st_bronze, Vector2.ZERO, 0.0055, 4.14, 4.26, 32, 0.80, 0.99)
	_emit_flat_annulus_up(st_bronze, Vector2.ZERO, 0.0055, 0.82, 0.94, 24, 0.80, 0.99)
	_emit_flat_annulus_up(st_bronze, Vector2.ZERO, 0.0065, 0.0, 0.82, 24, 0.80, 1.00)

	var vc_star: Color = ArchPrimitivesScript.encode_vcolor(1.0, 0.0, 0.0, 0.0)
	for k: int in range(8):
		var is_cardinal: bool = (k % 2) == 0
		var ang: float = float(k) * (PI * 0.25)
		var r_tip: float = 5.12 if is_cardinal else 3.55
		var half_base_w: float = 0.44 if is_cardinal else 0.28
		var dir_x: float = cos(ang)
		var dir_z: float = sin(ang)
		var perp_x: float = -dir_z
		var perp_z: float = dir_x
		var y_ray: float = 0.0065 if is_cardinal else 0.0060

		var p_base_l: Vector3 = Vector3(dir_x * 0.82 + perp_x * half_base_w, y_ray, dir_z * 0.82 + perp_z * half_base_w)
		var p_base_r: Vector3 = Vector3(dir_x * 0.82 - perp_x * half_base_w, y_ray, dir_z * 0.82 - perp_z * half_base_w)
		var p_tip: Vector3 = Vector3(dir_x * r_tip, y_ray, dir_z * r_tip)
		InteriorKitScript._emit_tri_facing(
			st_bronze,
			p_base_l, Vector2(0.0, 0.0), vc_star,
			p_base_r, Vector2(1.0, 0.0), vc_star,
			p_tip, Vector2(0.5, 1.0), vc_star,
			Vector3.UP
		)


static func _build_rotunda_columns_and_oculus(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_node: Node3D,
	mats: Dictionary,
	is_tier2: bool
) -> void:
	var st_col: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		mats["lime_honed"] as Material,
		true,
		38.0
	)
	var st_trim: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		mats["lime_trim"] as Material
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		mats["bronze_gold"] as Material
	)
	var st_sky: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		mats["emissive_skylight"] as Material
	)

	var col_positions: Array[Vector2] = [
		Vector2(-11.80, -11.80),
		Vector2(11.80, -11.80),
		Vector2(-11.80, 11.80),
		Vector2(11.80, 11.80),
		Vector2(-11.80, -4.20),
		Vector2(-11.80, 4.20),
		Vector2(11.80, -4.20),
		Vector2(11.80, 4.20),
	]

	var vc_col_b: Color = ArchPrimitivesScript.encode_vcolor(0.80, 0.02, 0.0, 0.1)
	var vc_col_t: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.0, 0.0, 0.1)
	var flutes_lower: int = 12 if is_tier2 else 8
	var flutes_upper: int = 10 if is_tier2 else 8
	var style_lower: StringName = &"corinthian" if is_tier2 else &"ionic"

	for c_idx: int in range(col_positions.size()):
		var cpos: Vector2 = col_positions[c_idx]
		# 1F Corinthian tier: Y = 0.00 -> 5.14m
		ArchPrimitivesScript.add_fluted_column(
			st_col,
			Vector3(cpos.x, 0.00, cpos.y),
			0.52,
			5.14,
			flutes_lower,
			style_lower,
			vc_col_b,
			vc_col_t
		)
		InteriorKitScript.add_static_aabb_collider(
			col_node,
			"RotundaCol_1F_%d" % c_idx,
			Vector3(cpos.x - 0.52, 0.00, cpos.y - 0.52),
			Vector3(cpos.x + 0.52, 5.14, cpos.y + 0.52)
		)

		# 2F Corinthian tier: Y = 5.50 -> 10.64m
		ArchPrimitivesScript.add_fluted_column(
			st_col,
			Vector3(cpos.x, 5.50, cpos.y),
			0.48,
			5.14,
			flutes_lower,
			style_lower,
			vc_col_b,
			vc_col_t
		)
		InteriorKitScript.add_static_aabb_collider(
			col_node,
			"RotundaCol_2F_%d" % c_idx,
			Vector3(cpos.x - 0.48, 5.50, cpos.y - 0.48),
			Vector3(cpos.x + 0.48, 10.64, cpos.y + 0.48)
		)

		# 3F Classical tier: Y = 11.00 -> 18.50m
		ArchPrimitivesScript.add_fluted_column(
			st_col,
			Vector3(cpos.x, 11.00, cpos.y),
			0.44,
			7.50,
			flutes_upper,
			&"ionic",
			vc_col_b,
			vc_col_t
		)
		InteriorKitScript.add_static_aabb_collider(
			col_node,
			"RotundaCol_3F_%d" % c_idx,
			Vector3(cpos.x - 0.44, 11.00, cpos.y - 0.44),
			Vector3(cpos.x + 0.44, 18.50, cpos.y + 0.44)
		)

	# Coffered limestone ceiling ribs framing the Rotunda & Oculus below Y = 18.50m
	InteriorKitScript.add_solid_aabb(st_trim, Vector3(-11.00, 18.16, -6.90), Vector3(11.00, 18.498, -6.50))
	InteriorKitScript.add_solid_aabb(st_trim, Vector3(-11.00, 18.16, 6.50), Vector3(11.00, 18.498, 6.90))
	InteriorKitScript.add_solid_aabb(st_trim, Vector3(-6.90, 18.16, -6.48), Vector3(-6.50, 18.498, 6.48))
	InteriorKitScript.add_solid_aabb(st_trim, Vector3(6.50, 18.16, -6.48), Vector3(6.90, 18.498, 6.48))

	InteriorKitScript.add_solid_aabb(st_trim, Vector3(-11.00, 18.20, -11.00), Vector3(11.00, 18.498, -10.64))
	InteriorKitScript.add_solid_aabb(st_trim, Vector3(-11.00, 18.20, 10.64), Vector3(11.00, 18.498, 11.00))
	InteriorKitScript.add_solid_aabb(st_trim, Vector3(-11.00, 18.20, -10.62), Vector3(-10.64, 18.498, 10.62))
	InteriorKitScript.add_solid_aabb(st_trim, Vector3(10.64, 18.20, -10.62), Vector3(11.00, 18.498, 10.62))

	for rib_c: float in [-3.25, 0.0, 3.25]:
		InteriorKitScript.add_solid_aabb(st_trim, Vector3(rib_c - 0.16, 18.24, -10.62), Vector3(rib_c + 0.16, 18.498, -6.92))
		InteriorKitScript.add_solid_aabb(st_trim, Vector3(rib_c - 0.16, 18.24, 6.92), Vector3(rib_c + 0.16, 18.498, 10.62))
		InteriorKitScript.add_solid_aabb(st_trim, Vector3(-10.62, 18.24, rib_c - 0.16), Vector3(-6.92, 18.498, rib_c + 0.16))
		InteriorKitScript.add_solid_aabb(st_trim, Vector3(6.92, 18.24, rib_c - 0.16), Vector3(10.62, 18.498, rib_c + 0.16))

	# Stepped octagonal/circular skylight oculus drum rising Y = 18.85 -> 19.40m
	InteriorKitScript.add_solid_aabb(st_trim, Vector3(-6.85, 18.85, -6.85), Vector3(6.85, 19.40, -6.50))
	InteriorKitScript.add_solid_aabb(st_trim, Vector3(-6.85, 18.85, 6.50), Vector3(6.85, 19.40, 6.85))
	InteriorKitScript.add_solid_aabb(st_trim, Vector3(-6.85, 18.85, -6.50), Vector3(-6.50, 19.40, 6.50))
	InteriorKitScript.add_solid_aabb(st_trim, Vector3(6.50, 18.85, -6.50), Vector3(6.85, 19.40, 6.50))

	# 4 diagonal corner spandrel blocks turning the 13m x 13m shaft into an octagonal skylight drum
	var diag_basis: Basis = Basis.IDENTITY.rotated(Vector3.UP, PI * 0.25)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			InteriorKitScript.add_solid_box(
				st_trim,
				Vector3(sx * 5.45, 18.96, sz * 5.45),
				Vector3(3.80, 0.86, 1.60),
				1.0,
				diag_basis,
				0.84,
				0.98
			)

	# Radial brushed-bronze skylight mullions + central medallion hub
	for ang_idx: int in range(4):
		var m_basis: Basis = Basis.IDENTITY.rotated(Vector3.UP, float(ang_idx) * (PI * 0.25))
		var m_len: float = 12.90 if (ang_idx % 2) == 0 else 12.60
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(0.0, 19.31, 0.0),
			Vector3(m_len, 0.12, 0.14),
			1.0,
			m_basis,
			0.88,
			0.99
		)
	ArchPrimitivesScript.add_cylinder(
		st_bronze,
		Vector3(0.0, 19.22, 0.0),
		0.72,
		0.72,
		0.17,
		16,
		true,
		true,
		vc_col_b,
		vc_col_t
	)

	# Illuminated daylight skylight cap at Y = +19.40m (facing DOWN) + sealed ceiling colliders
	InteriorKitScript.emit_quad_facing(
		st_sky,
		Vector3(-6.55, 19.40, 6.55),
		Vector3(6.55, 19.40, 6.55),
		Vector3(6.55, 19.40, -6.55),
		Vector3(-6.55, 19.40, -6.55),
		Vector3.DOWN,
		0.25,
		Color(1.0, 0.0, 0.0, 0.0)
	)
	InteriorKitScript.add_static_aabb_collider(
		col_node,
		"WALC_OculusCap_Ceiling",
		Vector3(-6.90, 19.40, -6.90),
		Vector3(6.90, 19.56, 6.90)
	)
	InteriorKitScript.add_static_aabb_collider(
		col_node,
		"WALC_OculusDrum_N",
		Vector3(-6.90, 18.50, -6.90),
		Vector3(6.90, 19.40, -6.50)
	)
	InteriorKitScript.add_static_aabb_collider(
		col_node,
		"WALC_OculusDrum_S",
		Vector3(-6.90, 18.50, 6.50),
		Vector3(6.90, 19.40, 6.90)
	)
	InteriorKitScript.add_static_aabb_collider(
		col_node,
		"WALC_OculusDrum_W",
		Vector3(-6.90, 18.50, -6.50),
		Vector3(-6.50, 19.40, 6.50)
	)
	InteriorKitScript.add_static_aabb_collider(
		col_node,
		"WALC_OculusDrum_E",
		Vector3(6.50, 18.50, -6.50),
		Vector3(6.90, 19.40, 6.50)
	)


static func _build_gallery_slabs_and_grand_stairs(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_node: Node3D,
	mats: Dictionary
) -> void:
	var mat_terrazzo: Material = mats["terrazzo"] as Material
	var mat_ceil: Material = mats["ceil_coffered"] as Material
	var mat_oak: Material = mats["oak"] as Material
	var mat_dark_metal: Material = mats["dark_metal"] as Material
	var mat_glass: Material = mats["glass"] as Material

	# 1. 2F Gallery Slab (Y = +5.50m) with balustrade openings for Flight 1 arrival (+8.60) & Flight 2 departure (-8.60)
	var openings_2f: Array[Dictionary] = [
		{"edge": "north", "center": 8.60, "width": 3.60},
		{"edge": "north", "center": -8.60, "width": 3.60},
	]
	InteriorKitScript.add_atrium_slab_with_void(
		buckets,
		col_node,
		"WALC_Slab_2F",
		OUTER_SLAB_RECT,
		ROTUNDA_VOID_RECT,
		5.50,
		0.36,
		mat_terrazzo,
		mat_ceil,
		openings_2f
	)

	# 2. 3F Gallery Slab (Y = +11.00m) with balustrade opening for Flight 2 arrival (-8.60 on South rim)
	var openings_3f: Array[Dictionary] = [
		{"edge": "south", "center": -8.60, "width": 3.60},
	]
	InteriorKitScript.add_atrium_slab_with_void(
		buckets,
		col_node,
		"WALC_Slab_3F",
		OUTER_SLAB_RECT,
		ROTUNDA_VOID_RECT,
		11.00,
		0.36,
		mat_terrazzo,
		mat_ceil,
		openings_3f
	)

	# Subtle honed-limestone & brushed-bronze Rotunda Gallery spandrel cornice bands (0 snag colliders)
	_emit_rotunda_spandrel_cornice_bands(buckets, mats)

	# 3. Grand Staircase Flight 1 (1F -> 2F): (8.60, 0.0, 1.50) -> (8.60, 5.50, -11.00), slope = 23.75 deg
	InteriorKitScript.add_stair_flight(
		buckets,
		col_node,
		"GrandStair_1F_2F",
		Vector3(8.60, 0.00, 1.50),
		Vector3(0.0, 0.0, -1.0),
		3.40,
		5.50,
		12.50,
		mat_oak,
		mat_dark_metal,
		true
	)

	var st_spandrel_terrazzo: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, mat_terrazzo)
	var st_spandrel_oak: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, mat_oak)
	var st_glass: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_glass)

	# Stepped architectural white-terrazzo & quartersawn white-oak spandrel enclosing Flight 1 under-stair wedge
	# Strictly >= 0.16m below the ramp top surface everywhere so zero snag on steps & zero crouchable wedge below!
	var spandrel_slices: int = 10
	var z_sp_start: float = -11.00
	var z_sp_end: float = 0.40
	var z_sp_step: float = (z_sp_end - z_sp_start) / float(spandrel_slices)
	for s_i: int in range(spandrel_slices):
		var z_lo: float = z_sp_start + float(s_i) * z_sp_step
		var z_hi: float = z_sp_start + float(s_i + 1) * z_sp_step
		var y_ramp_at_hi: float = 5.50 * (1.50 - z_hi) / 12.50
		var y_block_top: float = maxf(y_ramp_at_hi - 0.16, 0.24)
		InteriorKitScript.add_solid_aabb(
			st_spandrel_terrazzo,
			Vector3(6.98, 0.002, z_lo),
			Vector3(10.22, y_block_top, z_hi),
			0.60,
			0.82,
			0.96
		)
		if y_block_top > 0.55:
			InteriorKitScript.add_solid_aabb(
				st_spandrel_oak,
				Vector3(6.95, 0.14, z_lo + 0.06),
				Vector3(10.25, y_block_top - 0.12, z_hi - 0.06),
				0.75,
				0.84,
				0.96
			)
		InteriorKitScript.add_static_aabb_collider(
			col_node,
			"GrandStair_1F_2F_Spandrel_%d" % s_i,
			Vector3(6.96, 0.00, z_lo),
			Vector3(10.24, y_block_top, z_hi)
		)

	# Sloped white-terrazzo fascia stringers, glass balustrade infill & side rail colliders for Flight 1
	_add_stair_architectural_trim_and_guardrails(
		buckets,
		col_node,
		st_spandrel_terrazzo,
		st_glass,
		"GrandStair_1F_2F",
		Vector3(8.60, 0.00, 1.50),
		Vector3(8.60, 5.50, -11.00),
		3.40
	)

	# 4. Grand Staircase Flight 2 (2F -> 3F): (-8.60, 5.50, -11.00) -> (-8.60, 11.00, +11.00), slope = 14.04 deg
	InteriorKitScript.add_stair_flight(
		buckets,
		col_node,
		"GrandStair_2F_3F",
		Vector3(-8.60, 5.50, -11.00),
		Vector3(0.0, 0.0, 1.0),
		3.40,
		5.50,
		22.00,
		mat_oak,
		mat_dark_metal,
		true
	)

	# Sculpted white-terrazzo & white-oak underside soffit beam along Flight 2 (lowest Y = 5.20m >= 3.40m!)
	InteriorKitScript._add_sloped_beam(
		st_spandrel_terrazzo,
		Vector3(-8.60, 5.34, -10.90),
		Vector3(-8.60, 10.84, 10.90),
		Vector3.UP,
		3.26,
		0.22,
		0.84,
		0.96
	)
	InteriorKitScript._add_sloped_beam(
		st_spandrel_oak,
		Vector3(-8.60, 5.21, -10.85),
		Vector3(-8.60, 10.71, 10.85),
		Vector3.UP,
		2.70,
		0.05,
		0.86,
		0.98
	)
	_add_stair_architectural_trim_and_guardrails(
		buckets,
		col_node,
		st_spandrel_terrazzo,
		st_glass,
		"GrandStair_2F_3F",
		Vector3(-8.60, 5.50, -11.00),
		Vector3(-8.60, 11.00, 11.00),
		3.40
	)


static func _add_stair_architectural_trim_and_guardrails(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_node: Node3D,
	st_terrazzo: SurfaceTool,
	st_glass: SurfaceTool,
	tag: String,
	p_bot: Vector3,
	p_top: Vector3,
	stair_width: float
) -> void:
	if buckets == null:
		return
	var delta: Vector3 = p_top - p_bot
	var horiz: Vector3 = Vector3(delta.x, 0.0, delta.z)
	var h_len: float = horiz.length()
	var total_len: float = delta.length()
	if h_len <= 0.20 or total_len <= 0.20:
		return

	var fwd_h: Vector3 = horiz / h_len
	var right_v: Vector3 = Vector3.UP.cross(fwd_h).normalized()
	var z_slope: Vector3 = delta / total_len
	var y_perp: Vector3 = z_slope.cross(right_v).normalized()
	var rail_basis: Basis = Basis(right_v, y_perp, z_slope)

	for side_s: float in [-1.0, 1.0]:
		var u_fascia: float = side_s * (stair_width * 0.5 + 0.03)
		InteriorKitScript._add_sloped_beam(
			st_terrazzo,
			p_bot + right_v * u_fascia + Vector3(0.0, -0.06, 0.0),
			p_top + right_v * u_fascia + Vector3(0.0, -0.06, 0.0),
			Vector3.UP,
			0.055,
			0.28,
			0.86,
			0.98
		)

		var u_rail: float = side_s * (stair_width * 0.5 - 0.04)
		var g_bot: Vector3 = p_bot.lerp(p_top, 0.03) + right_v * u_rail + Vector3(0.0, 0.50, 0.0)
		var g_top: Vector3 = p_bot.lerp(p_top, 0.97) + right_v * u_rail + Vector3(0.0, 0.50, 0.0)
		InteriorKitScript._add_sloped_beam(
			st_glass,
			g_bot,
			g_top,
			Vector3.UP,
			0.018,
			0.74,
			0.92,
			0.99
		)

		var c_mid: Vector3 = 0.5 * (p_bot + p_top) + right_v * u_rail + Vector3(0.0, 0.52, 0.0)
		var side_lbl: String = "R" if side_s > 0.0 else "L"
		InteriorKitScript.add_static_box_collider(
			col_node,
			"%s_SideGuard_%s" % [tag, side_lbl],
			c_mid,
			Vector3(0.08, 1.00, maxf(total_len - 0.36, 0.50)),
			rail_basis
		)


static func _emit_rotunda_spandrel_cornice_bands(
	buckets: InteriorKitScript.SurfaceBucketSet,
	mats: Dictionary
) -> void:
	var st_honed: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		mats["lime_honed"] as Material
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		mats["bronze_gold"] as Material
	)

	var cornice_specs: Array[Dictionary] = [
		# 2F Rotunda Void Fascia (slab Y in [5.14, 5.50], gapped cleanly around North grand stairs)
		{"along_x": true, "u0": -6.75, "u1": 6.75, "rim": -11.00, "in_sign": 1.0, "y_bot": 5.14, "y_top": 5.50},
		{"along_x": true, "u0": -10.92, "u1": 10.92, "rim": 11.00, "in_sign": -1.0, "y_bot": 5.14, "y_top": 5.50},
		{"along_x": false, "u0": -10.92, "u1": 10.92, "rim": -11.00, "in_sign": 1.0, "y_bot": 5.14, "y_top": 5.50},
		{"along_x": false, "u0": -10.92, "u1": 10.92, "rim": 11.00, "in_sign": -1.0, "y_bot": 5.14, "y_top": 5.50},
		# 3F Rotunda Void Fascia (slab Y in [10.64, 11.00], gapped cleanly around South Flight 2 arrival)
		{"along_x": true, "u0": -10.92, "u1": 10.92, "rim": -11.00, "in_sign": 1.0, "y_bot": 10.64, "y_top": 11.00},
		{"along_x": true, "u0": -6.75, "u1": 10.92, "rim": 11.00, "in_sign": -1.0, "y_bot": 10.64, "y_top": 11.00},
		{"along_x": false, "u0": -10.92, "u1": 10.92, "rim": -11.00, "in_sign": 1.0, "y_bot": 10.64, "y_top": 11.00},
		{"along_x": false, "u0": -10.92, "u1": 10.92, "rim": 11.00, "in_sign": -1.0, "y_bot": 10.64, "y_top": 11.00},
	]

	for spec: Dictionary in cornice_specs:
		var along_x: bool = bool(spec["along_x"])
		var u0: float = float(spec["u0"])
		var u1: float = float(spec["u1"])
		var rim: float = float(spec["rim"])
		var in_sign: float = float(spec["in_sign"])
		var y_bot: float = float(spec["y_bot"])
		var y_top: float = float(spec["y_top"])

		var f_back: float = rim - in_sign * 0.002
		var f_up_front: float = rim + in_sign * 0.062
		var f_lo_front: float = rim + in_sign * 0.050
		var f_br_front: float = rim + in_sign * 0.028

		if along_x:
			InteriorKitScript.add_solid_aabb(
				st_honed,
				Vector3(u0, y_top - 0.10, minf(f_back, f_up_front)),
				Vector3(u1, y_top - 0.03, maxf(f_back, f_up_front)),
				1.0,
				0.88,
				0.99
			)
			InteriorKitScript.add_solid_aabb(
				st_honed,
				Vector3(u0, y_bot - 0.02, minf(f_back, f_lo_front)),
				Vector3(u1, y_bot + 0.05, maxf(f_back, f_lo_front)),
				1.0,
				0.82,
				0.96
			)
			InteriorKitScript.add_solid_aabb(
				st_bronze,
				Vector3(u0 + 0.04, y_bot + 0.16, minf(f_back, f_br_front)),
				Vector3(u1 - 0.04, y_bot + 0.195, maxf(f_back, f_br_front)),
				1.0,
				0.92,
				1.00
			)
		else:
			InteriorKitScript.add_solid_aabb(
				st_honed,
				Vector3(minf(f_back, f_up_front), y_top - 0.10, u0),
				Vector3(maxf(f_back, f_up_front), y_top - 0.03, u1),
				1.0,
				0.88,
				0.99
			)
			InteriorKitScript.add_solid_aabb(
				st_honed,
				Vector3(minf(f_back, f_lo_front), y_bot - 0.02, u0),
				Vector3(maxf(f_back, f_lo_front), y_bot + 0.05, u1),
				1.0,
				0.82,
				0.96
			)
			InteriorKitScript.add_solid_aabb(
				st_bronze,
				Vector3(minf(f_back, f_br_front), y_bot + 0.16, u0 + 0.04),
				Vector3(maxf(f_back, f_br_front), y_bot + 0.195, u1 - 0.04),
				1.0,
				0.92,
				1.00
			)


# ==============================================================================
# 2F Library of Engineering & Science Reading Room (Shell + MultiMesh Tables)
# ==============================================================================

static func _build_reading_room_shell_and_tables(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_node: Node3D,
	mm_node: Node3D,
	mats: Dictionary,
	is_tier2: bool
) -> void:
	var mat_lime_honed: Material = mats["lime_honed"] as Material
	var mat_lime_trim: Material = mats["lime_trim"] as Material
	var mat_bronze: Material = mats["bronze_gold"] as Material

	var rr_openings: Array[Dictionary] = [
		{"center": 0.0, "width": 4.80, "height": 4.00, "sill_y": 0.0, "frame": true},
		{"center": -9.50, "width": 5.20, "height": 2.80, "sill_y": 0.95, "frame": true},
		{"center": 9.50, "width": 5.20, "height": 2.80, "sill_y": 0.95, "frame": true},
	]
	InteriorKitScript.add_partition_wall(
		buckets,
		col_node,
		"WALC_2F_ReadingRoom_SouthWall",
		&"x",
		-16.50,
		-21.98,
		23.98,
		5.50,
		5.14,
		mat_lime_honed,
		rr_openings,
		0.42
	)

	# Glazed heritage windows looking from 2F Rotunda Gallery into Reading Room
	_add_mullioned_window_assembly(
		buckets,
		col_node,
		mats,
		"ReadingRoom_Win_W",
		Vector3(-9.50, 6.45, -16.50),
		Vector3.BACK,
		5.20,
		2.80,
		3
	)
	_add_mullioned_window_assembly(
		buckets,
		col_node,
		mats,
		"ReadingRoom_Win_E",
		Vector3(9.50, 6.45, -16.50),
		Vector3.BACK,
		5.20,
		2.80,
		3
	)

	# Sculpted honed-limestone & brushed-bronze Arched/Stepped Heritage Tympanum Tablet (Z = -16.50, Y in [9.65, 10.45])
	var st_honed: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, mat_lime_honed)
	var st_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, mat_lime_trim)
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_bronze)

	# Architrave base plinth & flanking carved limestone console brackets
	InteriorKitScript.add_solid_aabb(
		st_honed,
		Vector3(-2.86, 9.65, -16.76),
		Vector3(2.86, 9.80, -16.24),
		1.0,
		0.84,
		0.96
	)
	for cor_s: float in [-1.0, 1.0]:
		var cx0: float = -2.78 if cor_s < 0.0 else 2.44
		var cx1: float = -2.44 if cor_s < 0.0 else 2.78
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(cx0, 9.65, -16.78),
			Vector3(cx1, 10.22, -16.22),
			1.0,
			0.82,
			0.97
		)

	# Recessed honed-limestone tympanum frieze & dual brushed-bronze inscription tablets
	InteriorKitScript.add_solid_aabb(
		st_honed,
		Vector3(-2.44, 9.80, -16.75),
		Vector3(2.44, 10.16, -16.25),
		1.0,
		0.86,
		0.98
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(-2.14, 9.85, -16.25),
		Vector3(2.14, 10.11, -16.225),
		1.0,
		0.92,
		1.00
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(-2.14, 9.85, -16.775),
		Vector3(2.14, 10.11, -16.75),
		1.0,
		0.92,
		1.00
	)

	# Projecting dentil cornice ledge & stepped/arched tympanum crown with Old Gold keystone medallion
	InteriorKitScript.add_solid_aabb(
		st_trim,
		Vector3(-3.02, 10.16, -16.80),
		Vector3(3.02, 10.26, -16.20),
		1.0,
		0.88,
		0.99
	)
	InteriorKitScript.add_solid_aabb(
		st_honed,
		Vector3(-2.32, 10.26, -16.77),
		Vector3(2.32, 10.34, -16.23),
		1.0,
		0.90,
		0.99
	)
	InteriorKitScript.add_solid_aabb(
		st_honed,
		Vector3(-1.54, 10.34, -16.76),
		Vector3(1.54, 10.41, -16.24),
		1.0,
		0.92,
		1.00
	)
	InteriorKitScript.add_solid_aabb(
		st_trim,
		Vector3(-0.46, 10.24, -16.81),
		Vector3(0.46, 10.45, -16.19),
		1.0,
		0.92,
		1.00
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(-0.28, 10.28, -16.19),
		Vector3(0.28, 10.42, -16.175),
		1.0,
		0.95,
		1.00
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(-0.28, 10.28, -16.825),
		Vector3(0.28, 10.42, -16.81),
		1.0,
		0.95,
		1.00
	)

	# 12 heritage quartersawn oak reading tables (3 rows x 4 cols, leaving 9.20m clear central hall!)
	var x_cols: Array[float] = [-13.00, -5.80, 5.80, 13.00]
	var z_rows: Array[float] = [-20.80, -25.20, -29.60]
	var table_xforms: Array[Transform3D] = []
	for zr: float in z_rows:
		for xc: float in x_cols:
			table_xforms.append(Transform3D(Basis.IDENTITY, Vector3(xc, 5.50, zr)))

	InteriorKitScript.spawn_prop_multimesh(
		mm_node,
		"MM_ReadingRoom_OakTables",
		&"oak_reading_table",
		table_xforms,
		col_node,
		is_tier2
	)


# ==============================================================================
# 3F Neural Archive / Weight Vault Bulkhead Shell
# ==============================================================================

static func _build_weight_vault_shell(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_node: Node3D,
	sockets_node: Node3D,
	mats: Dictionary,
	is_tier2: bool
) -> void:
	var mat_faraday: Material = mats["faraday"] as Material
	var vault_openings: Array[Dictionary] = [
		{
			"center": 0.0,
			"width": 2.80,
			"height": 3.00,
			"sill_y": 0.0,
			"frame": true,
			"for_boilerkey_door": true,
			"portal_id": SOCKET_DOOR_WEIGHT_VAULT,
			"sockets_parent": sockets_node,
			"normal": Vector3.FORWARD,
		},
	]
	InteriorKitScript.add_partition_wall(
		buckets,
		col_node,
		"WALC_3F_Vault_NorthBulkhead",
		&"x",
		17.50,
		-15.225,
		15.225,
		11.00,
		7.498,
		mat_faraday,
		vault_openings,
		0.45
	)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_node,
		"WALC_3F_Vault_WestWall",
		&"z",
		-15.00,
		17.725,
		36.98,
		11.00,
		7.498,
		mat_faraday,
		[],
		0.45
	)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_node,
		"WALC_3F_Vault_EastWall",
		&"z",
		15.00,
		17.725,
		36.98,
		11.00,
		7.498,
		mat_faraday,
		[],
		0.45
	)

	if is_tier2:
		var st_metal: SurfaceTool = buckets.bucket(
			InteriorKitScript.BUCKET_METAL_BRONZE,
			mats["dark_metal"] as Material
		)
		var st_bronze: SurfaceTool = buckets.bucket(
			InteriorKitScript.BUCKET_METAL_BRONZE,
			mats["bronze_gold"] as Material
		)
		var st_cyan: SurfaceTool = buckets.bucket(
			InteriorKitScript.BUCKET_GLASS_EMISSIVE,
			mats["emissive_cyan"] as Material
		)

		# Exterior RF-shielding structural ribs & header marquee on North Faraday Bulkhead
		for rx: float in [-11.50, -6.50, -2.10, 2.10, 6.50, 11.50]:
			InteriorKitScript.add_solid_aabb(
				st_metal,
				Vector3(rx - 0.14, 11.002, 17.18),
				Vector3(rx + 0.14, 18.48, 17.27),
				1.0,
				0.80,
				0.96
			)
		InteriorKitScript.add_solid_aabb(
			st_metal,
			Vector3(-2.24, 14.16, 17.16),
			Vector3(2.24, 14.66, 17.27),
			1.0,
			0.84,
			0.98
		)
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(-2.16, 14.20, 17.145),
			Vector3(2.16, 14.26, 17.16),
			1.0,
			0.90,
			1.00
		)
		InteriorKitScript.add_solid_aabb(
			st_cyan,
			Vector3(-1.85, 14.36, 17.145),
			Vector3(1.85, 14.48, 17.16),
			1.0,
			0.98,
			1.00
		)


# ==============================================================================
# Tier 2 Detail Builders: Vestibules, Turnstiles, Classrooms, Stacks & Vault
# ==============================================================================

static func _build_vestibules_and_turnstiles(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_node: Node3D,
	mats: Dictionary
) -> void:
	var st_stone: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		mats["lime_honed"] as Material
	)
	var st_metal: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		mats["dark_metal"] as Material
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		mats["bronze_gold"] as Material
	)
	var st_cyan: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		mats["emissive_cyan"] as Material
	)
	var st_gold: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		mats["emissive_gold"] as Material
	)

	# 1. West Colonnade Vestibule Canopy & Wing Piers (X in [-21.98, -16.20], clear Z in [-4.10, +4.10])
	InteriorKitScript.add_solid_aabb(
		st_stone,
		Vector3(-21.98, 4.25, -4.40),
		Vector3(-16.20, 4.55, 4.40),
		0.80,
		0.86,
		0.98
	)
	InteriorKitScript.add_static_aabb_collider(
		col_node,
		"WestVestibule_Soffit",
		Vector3(-21.98, 4.25, -4.40),
		Vector3(-16.20, 4.55, 4.40)
	)
	for side_z: float in [-1.0, 1.0]:
		var z_lo: float = -4.40 if side_z < 0.0 else 4.10
		var z_hi: float = -4.10 if side_z < 0.0 else 4.40
		InteriorKitScript.add_solid_aabb(
			st_stone,
			Vector3(-21.98, 0.002, z_lo),
			Vector3(-16.40, 4.25, z_hi),
			0.80,
			0.80,
			0.96
		)
		InteriorKitScript.add_static_aabb_collider(
			col_node,
			"WestVestibule_Wing_%s" % ("N" if side_z < 0.0 else "S"),
			Vector3(-21.98, 0.00, z_lo),
			Vector3(-16.40, 4.25, z_hi)
		)

	# Optical BoilerKey Turnstile Array at X = -18.50
	# Center concourse Z in [-1.80, +1.80] = 3.60m clear; ADA side lanes = 1.53m clear each!
	var west_ped_z: Array[float] = [-3.72, -1.93, 1.93, 3.72]
	for p_idx: int in range(west_ped_z.size()):
		var zp: float = west_ped_z[p_idx]
		_emit_turnstile_pedestal(
			st_metal,
			st_bronze,
			st_cyan,
			st_gold,
			col_node,
			"WestTurnstile_Ped_%d" % p_idx,
			Vector3(-18.50, 0.0, zp),
			true
		)

	# 2. South Centennial Vestibule Canopy & Wing Piers (Z in [+31.20, +36.98], clear X in [-4.10, +4.10])
	InteriorKitScript.add_solid_aabb(
		st_stone,
		Vector3(-4.40, 4.25, 31.20),
		Vector3(4.40, 4.55, 36.98),
		0.80,
		0.86,
		0.98
	)
	InteriorKitScript.add_static_aabb_collider(
		col_node,
		"SouthVestibule_Soffit",
		Vector3(-4.40, 4.25, 31.20),
		Vector3(4.40, 4.55, 36.98)
	)
	for side_x: float in [-1.0, 1.0]:
		var x_lo: float = -4.40 if side_x < 0.0 else 4.10
		var x_hi: float = -4.10 if side_x < 0.0 else 4.40
		InteriorKitScript.add_solid_aabb(
			st_stone,
			Vector3(x_lo, 0.002, 31.40),
			Vector3(x_hi, 4.25, 36.98),
			0.80,
			0.80,
			0.96
		)
		InteriorKitScript.add_static_aabb_collider(
			col_node,
			"SouthVestibule_Wing_%s" % ("W" if side_x < 0.0 else "E"),
			Vector3(x_lo, 0.00, 31.40),
			Vector3(x_hi, 4.25, 36.98)
		)

	# Optical BoilerKey Turnstile Array at Z = +33.50
	# Center concourse X in [-1.80, +1.80] = 3.60m clear; ADA side lanes = 1.53m clear each!
	var south_ped_x: Array[float] = [-3.72, -1.93, 1.93, 3.72]
	for p_idx: int in range(south_ped_x.size()):
		var xp: float = south_ped_x[p_idx]
		_emit_turnstile_pedestal(
			st_metal,
			st_bronze,
			st_cyan,
			st_gold,
			col_node,
			"SouthTurnstile_Ped_%d" % p_idx,
			Vector3(xp, 0.0, 33.50),
			false
		)


static func _emit_turnstile_pedestal(
	st_metal: SurfaceTool,
	st_bronze: SurfaceTool,
	st_cyan: SurfaceTool,
	st_gold: SurfaceTool,
	col_node: Node3D,
	col_name: String,
	base_pos: Vector3,
	along_x: bool
) -> void:
	var ped_basis: Basis = Basis.IDENTITY if along_x else Basis.IDENTITY.rotated(Vector3.UP, PI * 0.5)
	# Brushed steel pedestal body (1.30m long x 1.02m tall x 0.26m wide)
	InteriorKitScript.add_solid_box(
		st_metal,
		base_pos + Vector3(0.0, 0.51, 0.0),
		Vector3(1.30, 1.02, 0.26),
		1.0,
		ped_basis,
		0.78,
		0.96
	)
	# Brushed-bronze / Old Gold card-reader top deck
	InteriorKitScript.add_solid_box(
		st_bronze,
		base_pos + Vector3(0.0, 1.035, 0.0),
		Vector3(1.26, 0.03, 0.24),
		1.0,
		ped_basis,
		0.90,
		1.00
	)
	# Dual sloped BoilerKey RFID/Duo reader bezels at entry & exit ends
	for end_s: float in [-1.0, 1.0]:
		InteriorKitScript.add_solid_box(
			st_bronze,
			base_pos + ped_basis * Vector3(end_s * 0.50, 1.06, 0.0),
			Vector3(0.22, 0.025, 0.18),
			1.0,
			ped_basis,
			0.92,
			1.00
		)
		InteriorKitScript.add_solid_box(
			st_gold,
			base_pos + ped_basis * Vector3(end_s * 0.50, 1.076, 0.0),
			Vector3(0.11, 0.012, 0.10),
			1.0,
			ped_basis,
			0.98,
			1.00
		)
	# Glowing cyan optical lane-open light bars recessed flush on both sides
	for side_s: float in [-1.0, 1.0]:
		InteriorKitScript.add_solid_box(
			st_cyan,
			base_pos + ped_basis * Vector3(0.0, 0.86, side_s * 0.132),
			Vector3(0.92, 0.036, 0.008),
			1.0,
			ped_basis,
			0.98,
			1.00
		)

	InteriorKitScript.add_static_box_collider(
		col_node,
		col_name,
		base_pos + Vector3(0.0, 0.525, 0.0),
		Vector3(1.30, 1.05, 0.26),
		ped_basis
	)


static func _add_mullioned_window_assembly(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_node: Node3D,
	mats: Dictionary,
	win_name: String,
	center_bottom: Vector3,
	wall_normal: Vector3,
	width: float,
	height: float,
	vertical_mullions: int
) -> void:
	var n_h: Vector3 = Vector3(wall_normal.x, 0.0, wall_normal.z).normalized()
	var right_v: Vector3 = Vector3.UP.cross(n_h).normalized()
	var w_basis: Basis = Basis(right_v, Vector3.UP, n_h)

	var st_metal: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		mats["dark_metal"] as Material
	)
	var st_glass: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		mats["glass"] as Material
	)

	var frame_t: float = 0.055
	var frame_d: float = 0.16
	# Outer anodized dark-metal window frame
	InteriorKitScript.add_solid_box(
		st_metal,
		center_bottom + w_basis * Vector3(0.0, frame_t * 0.5, 0.0),
		Vector3(width, frame_t, frame_d),
		1.0,
		w_basis
	)
	InteriorKitScript.add_solid_box(
		st_metal,
		center_bottom + w_basis * Vector3(0.0, height - frame_t * 0.5, 0.0),
		Vector3(width, frame_t, frame_d),
		1.0,
		w_basis
	)
	for side_s: float in [-1.0, 1.0]:
		InteriorKitScript.add_solid_box(
			st_metal,
			center_bottom + w_basis * Vector3(side_s * (width * 0.5 - frame_t * 0.5), height * 0.5, 0.0),
			Vector3(frame_t, height, frame_d),
			1.0,
			w_basis
		)

	# Upper horizontal transom bar
	var transom_y: float = height * 0.72
	InteriorKitScript.add_solid_box(
		st_metal,
		center_bottom + w_basis * Vector3(0.0, transom_y, 0.0),
		Vector3(width - 2.0 * frame_t, 0.045, frame_d * 0.85),
		1.0,
		w_basis
	)

	# Vertical mullions
	var m_count: int = maxi(vertical_mullions, 1)
	for m_i: int in range(1, m_count + 1):
		var frac: float = float(m_i) / float(m_count + 1)
		var u_m: float = -0.5 * width + frac * width
		InteriorKitScript.add_solid_box(
			st_metal,
			center_bottom + w_basis * Vector3(u_m, height * 0.5, 0.0),
			Vector3(0.045, height - 2.0 * frame_t, frame_d * 0.85),
			1.0,
			w_basis
		)

	# Clear tempered architectural glass pane + solid window collider
	InteriorKitScript.add_solid_box(
		st_glass,
		center_bottom + w_basis * Vector3(0.0, height * 0.5, 0.0),
		Vector3(maxf(width - 2.0 * frame_t, 0.20), maxf(height - 2.0 * frame_t, 0.20), 0.024),
		1.0,
		w_basis,
		0.94,
		0.99
	)
	InteriorKitScript.add_static_box_collider(
		col_node,
		"%s_GlassCol" % win_name,
		center_bottom + w_basis * Vector3(0.0, height * 0.5, 0.0),
		Vector3(width, height, 0.14),
		w_basis
	)


static func _build_active_learning_classrooms(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_node: Node3D,
	mats: Dictionary
) -> void:
	_build_single_classroom_suite(buckets, col_node, mats, "WALC_1018", -25.00, -5.00)
	_build_single_classroom_suite(buckets, col_node, mats, "WALC_1055", 5.00, 25.00)


static func _build_single_classroom_suite(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_node: Node3D,
	mats: Dictionary,
	room_tag: String,
	z_min: float,
	z_max: float
) -> void:
	var z_mid: float = 0.5 * (z_min + z_max)
	var mat_lime_honed: Material = mats["lime_honed"] as Material
	var mat_plaster: Material = mats["plaster"] as Material
	var mat_plaster_white: Material = mats["plaster_white"] as Material
	var mat_oak: Material = mats["oak"] as Material
	var mat_metal: Material = mats["dark_metal"] as Material
	var mat_bronze: Material = mats["bronze_gold"] as Material
	var mat_cyan: Material = mats["emissive_cyan"] as Material
	var mat_gold: Material = mats["emissive_gold"] as Material

	# North & South classroom closure walls (inset 0.02m from X=24.00 East brick wall)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_node,
		"%s_NorthWall" % room_tag,
		&"x",
		z_min,
		14.38,
		23.98,
		0.00,
		5.14,
		mat_plaster,
		[],
		0.32
	)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_node,
		"%s_SouthWall" % room_tag,
		&"x",
		z_max,
		14.38,
		23.98,
		0.00,
		5.14,
		mat_plaster,
		[],
		0.32
	)

	# West glass-mullioned classroom storefront along X = +14.20
	var win_z_a: float = z_mid - 5.50
	var win_z_b: float = z_mid + 5.50
	var storefront_openings: Array[Dictionary] = [
		{"center": z_mid, "width": 3.20, "height": 3.20, "sill_y": 0.0, "frame": true},
		{"center": win_z_a, "width": 5.20, "height": 2.70, "sill_y": 0.90, "frame": true},
		{"center": win_z_b, "width": 5.20, "height": 2.70, "sill_y": 0.90, "frame": true},
	]
	InteriorKitScript.add_partition_wall(
		buckets,
		col_node,
		"%s_WestStorefront" % room_tag,
		&"z",
		14.20,
		z_min - 0.16,
		z_max + 0.16,
		0.00,
		5.14,
		mat_lime_honed,
		storefront_openings,
		0.36
	)
	_add_mullioned_window_assembly(
		buckets,
		col_node,
		mats,
		"%s_WinA" % room_tag,
		Vector3(14.20, 0.90, win_z_a),
		Vector3.LEFT,
		5.20,
		2.70,
		3
	)
	_add_mullioned_window_assembly(
		buckets,
		col_node,
		mats,
		"%s_WinB" % room_tag,
		Vector3(14.20, 0.90, win_z_b),
		Vector3.LEFT,
		5.20,
		2.70,
		3
	)

	var st_oak: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, mat_oak)
	var st_metal: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_metal)
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_bronze)
	var st_white: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_PLASTER, mat_plaster_white)
	var st_cyan: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_cyan)
	var st_gold: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_gold)

	# Brushed-bronze room header nameplate plaque above classroom doorway facing Rotunda
	InteriorKitScript.add_solid_aabb(
		st_metal,
		Vector3(13.97, 3.44, z_mid - 1.10),
		Vector3(14.01, 3.74, z_mid + 1.10),
		1.0,
		0.84,
		0.98
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(13.955, 3.50, z_mid - 0.95),
		Vector3(13.97, 3.68, z_mid + 0.95),
		1.0,
		0.92,
		1.00
	)

	# 3 collaborative active-learning oak pod tables at X = 20.80 (leaving X in [14.40, 19.20] = 4.80m clear!)
	var pod_z_offsets: Array[float] = [-6.00, 0.00, 6.00]
	for p_i: int in range(pod_z_offsets.size()):
		var pz: float = z_mid + pod_z_offsets[p_i]
		var px: float = 20.80
		# Tabletop (2.20m x 0.06m x 1.20m)
		InteriorKitScript.add_solid_aabb(
			st_oak,
			Vector3(px - 1.10, 0.72, pz - 0.60),
			Vector3(px + 1.10, 0.78, pz + 0.60),
			0.80,
			0.84,
			0.98
		)
		# Dark-metal tubular legs + central AV/power hub
		for lx: float in [-0.92, 0.92]:
			for lz: float in [-0.46, 0.46]:
				InteriorKitScript.add_solid_aabb(
					st_metal,
					Vector3(px + lx - 0.035, 0.002, pz + lz - 0.035),
					Vector3(px + lx + 0.035, 0.72, pz + lz + 0.035)
				)
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(px - 0.24, 0.78, pz - 0.12),
			Vector3(px + 0.24, 0.805, pz + 0.12)
		)
		InteriorKitScript.add_solid_aabb(
			st_cyan,
			Vector3(px - 0.14, 0.805, pz - 0.04),
			Vector3(px + 0.14, 0.818, pz + 0.04)
		)
		# 4 tucked collaborative stools
		for sx: float in [-0.55, 0.55]:
			for sz_s: float in [-1.0, 1.0]:
				var sz_c: float = pz + sz_s * 0.54
				InteriorKitScript.add_solid_aabb(
					st_oak,
					Vector3(px + sx - 0.21, 0.43, sz_c - 0.19),
					Vector3(px + sx + 0.21, 0.47, sz_c + 0.19)
				)
				InteriorKitScript.add_solid_aabb(
					st_metal,
					Vector3(px + sx - 0.04, 0.002, sz_c - 0.04),
					Vector3(px + sx + 0.04, 0.43, sz_c + 0.04)
				)

		InteriorKitScript.add_static_aabb_collider(
			col_node,
			"%s_Pod_%d" % [room_tag, p_i],
			Vector3(px - 1.10, 0.00, pz - 0.64),
			Vector3(px + 1.10, 0.78, pz + 0.64)
		)

	# Porcelain wall whiteboards & glowing smart LCD presentation monitors on East wall (X = 23.95)
	for wb_off: float in [-4.20, 4.20]:
		var wz: float = z_mid + wb_off
		InteriorKitScript.add_solid_aabb(
			st_white,
			Vector3(23.93, 1.05, wz - 2.10),
			Vector3(23.97, 2.45, wz + 2.10),
			1.0,
			0.92,
			1.00
		)
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(23.89, 1.00, wz - 2.14),
			Vector3(23.97, 1.05, wz + 2.14),
			1.0,
			0.88,
			0.98
		)

	# Dual central smart presentation monitors on East wall at z_mid
	for mon_off: float in [-1.05, 1.05]:
		var mz: float = z_mid + mon_off
		InteriorKitScript.add_solid_aabb(
			st_metal,
			Vector3(23.90, 1.65, mz - 0.88),
			Vector3(23.97, 2.68, mz + 0.88),
			1.0,
			0.80,
			0.96
		)
		var st_scr: SurfaceTool = st_cyan if mon_off < 0.0 else st_gold
		InteriorKitScript.add_solid_aabb(
			st_scr,
			Vector3(23.885, 1.72, mz - 0.80),
			Vector3(23.90, 2.61, mz + 0.80),
			1.0,
			0.98,
			1.00
		)

	# Recessed 2x4 LED classroom ceiling troffer grid
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(14.60, z_min + 0.40, 9.00, (z_max - z_min) - 0.80),
		5.135,
		2,
		4,
		Vector2(1.18, 0.58),
		false,
		2.0
	)


static func _build_east_heritage_donor_wall(
	buckets: InteriorKitScript.SurfaceBucketSet,
	mats: Dictionary
) -> void:
	var st_walnut: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		mats["walnut"] as Material
	)
	var st_trim: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		mats["lime_trim"] as Material
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		mats["bronze_gold"] as Material
	)

	# Architectural Boilermaker Heritage & Donor Recognition feature wall on East 1F concourse (Z in [-4.0, +4.0])
	InteriorKitScript.add_solid_aabb(
		st_trim,
		Vector3(23.88, 0.20, -3.80),
		Vector3(23.98, 4.20, 3.80),
		0.80,
		0.84,
		0.98
	)
	InteriorKitScript.add_solid_aabb(
		st_walnut,
		Vector3(23.84, 0.55, -3.40),
		Vector3(23.88, 3.85, 3.40),
		0.80,
		0.82,
		0.96
	)
	for b_z: float in [-2.20, 0.00, 2.20]:
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(23.815, 1.20, b_z - 0.72),
			Vector3(23.84, 3.20, b_z + 0.72),
			1.0,
			0.92,
			1.00
		)


# ==============================================================================
# Tier 2 Reading Room Perimeter Walnut Book Stacks & Gallery Lounge Alcoves
# ==============================================================================

static func _build_reading_room_stacks_and_trim(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_node: Node3D,
	mats: Dictionary
) -> void:
	var st_walnut: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		mats["walnut"] as Material
	)
	var st_oak: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		mats["oak"] as Material
	)
	var st_burgundy: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WALLS_PLASTER,
		mats["burgundy"] as Material
	)
	var st_sage: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WALLS_PLASTER,
		mats["sage"] as Material
	)
	var st_plaster: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WALLS_PLASTER,
		mats["plaster"] as Material
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		mats["bronze_gold"] as Material
	)
	var st_gold_floor: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		mats["terrazzo_gold"] as Material
	)
	var st_dark_floor: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		mats["terrazzo_dark"] as Material
	)

	# Visual-only inlaid Old Gold & dark terrazzo runner along the 9.20m central hall of 2F Reading Room
	InteriorKitScript.emit_quad_facing(
		st_dark_floor,
		Vector3(-2.30, 5.503, -32.40),
		Vector3(2.30, 5.503, -32.40),
		Vector3(2.30, 5.503, -17.20),
		Vector3(-2.30, 5.503, -17.20),
		Vector3.UP,
		0.50,
		Color(0.95, 0.01, 0.0, 0.0)
	)
	InteriorKitScript.emit_quad_facing(
		st_gold_floor,
		Vector3(-1.95, 5.504, -32.05),
		Vector3(1.95, 5.504, -32.05),
		Vector3(1.95, 5.504, -17.55),
		Vector3(-1.95, 5.504, -17.55),
		Vector3.UP,
		0.50,
		Color(0.98, 0.01, 0.0, 0.0)
	)

	# 1. North wall dark walnut bookcases (6 bays across X, leaving central heritage frieze open)
	var north_bay_x: Array[float] = [-17.20, -12.60, -8.00, 8.00, 12.60, 17.20]
	for b_idx: int in range(north_bay_x.size()):
		_emit_walnut_bookcase_bay(
			st_walnut,
			st_oak,
			st_burgundy,
			st_sage,
			st_plaster,
			st_bronze,
			col_node,
			"ReadingStack_North_%d" % b_idx,
			Vector3(north_bay_x[b_idx], 5.50, -33.60),
			Vector3.BACK,
			3.40
		)

	# Central North wall Library of Engineering & Science walnut & bronze dedicatory frieze
	InteriorKitScript.add_solid_aabb(
		st_walnut,
		Vector3(-3.40, 5.80, -33.96),
		Vector3(3.40, 9.40, -33.80),
		0.75,
		0.82,
		0.96
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(-2.60, 6.40, -33.80),
		Vector3(2.60, 8.80, -33.76),
		1.0,
		0.92,
		1.00
	)

	# 2. West wall dark walnut bookcases (3 bays along Z)
	var side_bay_z: Array[float] = [-29.60, -25.20, -20.80]
	for b_idx: int in range(side_bay_z.size()):
		_emit_walnut_bookcase_bay(
			st_walnut,
			st_oak,
			st_burgundy,
			st_sage,
			st_plaster,
			st_bronze,
			col_node,
			"ReadingStack_West_%d" % b_idx,
			Vector3(-21.60, 5.50, side_bay_z[b_idx]),
			Vector3.RIGHT,
			3.20
		)

	# 3. East wall dark walnut bookcases (3 bays along Z)
	for b_idx: int in range(side_bay_z.size()):
		_emit_walnut_bookcase_bay(
			st_walnut,
			st_oak,
			st_burgundy,
			st_sage,
			st_plaster,
			st_bronze,
			col_node,
			"ReadingStack_East_%d" % b_idx,
			Vector3(23.60, 5.50, side_bay_z[b_idx]),
			Vector3.LEFT,
			3.20
		)

	# Warm heritage recessed ceiling troffer grid across 2F Reading Room
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-20.50, -33.00, 43.00, 15.80),
		10.635,
		5,
		3,
		Vector2(1.40, 0.65),
		true,
		2.2
	)


static func _emit_walnut_bookcase_bay(
	st_walnut: SurfaceTool,
	st_oak: SurfaceTool,
	st_burgundy: SurfaceTool,
	st_sage: SurfaceTool,
	st_plaster: SurfaceTool,
	st_bronze: SurfaceTool,
	col_node: Node3D,
	bay_name: String,
	base_center: Vector3,
	front_normal: Vector3,
	width: float
) -> void:
	var n_h: Vector3 = Vector3(front_normal.x, 0.0, front_normal.z).normalized()
	var right_v: Vector3 = Vector3.UP.cross(n_h).normalized()
	var b_basis: Basis = Basis(right_v, Vector3.UP, n_h)

	var h: float = 3.20
	var d: float = 0.72
	# Back panel + base plinth + crown cornice + 3 vertical pilasters
	InteriorKitScript.add_solid_box(
		st_walnut,
		base_center + b_basis * Vector3(0.0, h * 0.5, -d * 0.5 + 0.03),
		Vector3(width, h, 0.06),
		0.80,
		b_basis,
		0.76,
		0.94
	)
	InteriorKitScript.add_solid_box(
		st_walnut,
		base_center + b_basis * Vector3(0.0, 0.07, 0.0),
		Vector3(width, 0.14, d),
		0.80,
		b_basis,
		0.72,
		0.88
	)
	InteriorKitScript.add_solid_box(
		st_walnut,
		base_center + b_basis * Vector3(0.0, h - 0.08, 0.03),
		Vector3(width + 0.12, 0.16, d + 0.08),
		0.80,
		b_basis,
		0.88,
		0.98
	)
	for px_frac: float in [-0.5, 0.0, 0.5]:
		var pu: float = px_frac * (width - 0.08)
		InteriorKitScript.add_solid_box(
			st_walnut,
			base_center + b_basis * Vector3(pu, h * 0.5, 0.0),
			Vector3(0.08, h - 0.16, d),
			0.80,
			b_basis,
			0.78,
			0.95
		)

	# Brass catalog range plate on center pilaster
	InteriorKitScript.add_solid_box(
		st_bronze,
		base_center + b_basis * Vector3(0.0, 1.72, d * 0.5 + 0.008),
		Vector3(0.16, 0.08, 0.015),
		1.0,
		b_basis,
		0.92,
		1.00
	)

	# 6 walnut shelves + clustered dry-cloth bound book volumes (0.82 .. 0.90 roughness)
	var half_bay: float = (width - 0.24) * 0.5
	for s_idx: int in range(6):
		var sy: float = 0.16 + float(s_idx) * 0.48
		if s_idx > 0:
			InteriorKitScript.add_solid_box(
				st_walnut,
				base_center + b_basis * Vector3(0.0, sy, -0.01),
				Vector3(width - 0.08, 0.035, d - 0.04),
				0.80,
				b_basis,
				0.80,
				0.94
			)
		var book_h: float = 0.34 if (s_idx % 2) == 0 else 0.30
		var book_y: float = sy + 0.02 + book_h * 0.5
		for sub_side: int in range(2):
			var side_sign: float = -1.0 if sub_side == 0 else 1.0
			var u_center: float = side_sign * (half_bay * 0.5 + 0.04)
			var st_books: SurfaceTool = st_burgundy
			var bind_mod: int = (s_idx + sub_side) % 4
			if bind_mod == 1:
				st_books = st_oak
			elif bind_mod == 2:
				st_books = st_sage
			elif bind_mod == 3:
				st_books = st_plaster
			InteriorKitScript.add_solid_box(
				st_books,
				base_center + b_basis * Vector3(u_center, book_y, 0.02),
				Vector3(half_bay - 0.14, book_h, 0.28),
				1.20,
				b_basis,
				0.78,
				0.94
			)

	InteriorKitScript.add_static_box_collider(
		col_node,
		bay_name,
		base_center + Vector3(0.0, h * 0.5, 0.0),
		Vector3(width, h, d),
		b_basis
	)


static func _get_or_build_walc_heritage_chair_mesh(mats: Dictionary) -> ArrayMesh:
	var cache_key: StringName = &"walc_heritage_chair"
	if _custom_mesh_cache.has(cache_key):
		var cached_var: Variant = _custom_mesh_cache[cache_key]
		if is_instance_valid(cached_var) and cached_var is ArrayMesh:
			return cached_var as ArrayMesh

	var mesh: ArrayMesh = ArrayMesh.new()
	var st_burgundy: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_walnut: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_bronze: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Boilermaker heritage club armchair (0.88m x 0.84m x 0.86m)
	# Turned walnut legs, brushed-bronze ferrules & show-wood base apron
	for lx: float in [-0.36, 0.36]:
		for lz: float in [-0.34, 0.34]:
			InteriorKitScript.add_solid_box(st_bronze, Vector3(lx, 0.025, lz), Vector3(0.076, 0.05, 0.076))
			InteriorKitScript.add_solid_box(st_walnut, Vector3(lx, 0.11, lz), Vector3(0.07, 0.12, 0.07))
	InteriorKitScript.add_solid_box(st_walnut, Vector3(0.0, 0.20, 0.0), Vector3(0.84, 0.06, 0.82))
	InteriorKitScript.add_solid_box(st_bronze, Vector3(0.0, 0.20, 0.412), Vector3(0.58, 0.018, 0.012))

	# Plush burgundy-velvet seat cushion, rolled club arms & walnut front knuckles
	InteriorKitScript.add_solid_box(st_burgundy, Vector3(0.0, 0.33, 0.04), Vector3(0.60, 0.20, 0.68))
	for sx: float in [-0.37, 0.37]:
		InteriorKitScript.add_solid_box(st_burgundy, Vector3(sx, 0.43, 0.0), Vector3(0.14, 0.40, 0.84))
		InteriorKitScript.add_solid_box(st_burgundy, Vector3(sx, 0.645, 0.01), Vector3(0.15, 0.04, 0.80))
		InteriorKitScript.add_solid_box(st_walnut, Vector3(sx, 0.50, 0.422), Vector3(0.11, 0.22, 0.024))

	# Reclined burgundy-velvet backrest with walnut crest rail & Old Gold crest plate
	var back_b: Basis = Basis.IDENTITY.rotated(Vector3.RIGHT, deg_to_rad(-8.0))
	InteriorKitScript.add_solid_box(st_burgundy, Vector3(0.0, 0.56, -0.31), Vector3(0.62, 0.55, 0.18), 1.0, back_b)
	InteriorKitScript.add_solid_box(st_walnut, Vector3(0.0, 0.815, -0.355), Vector3(0.64, 0.05, 0.06), 1.0, back_b)
	InteriorKitScript.add_solid_box(st_bronze, Vector3(0.0, 0.72, -0.404), Vector3(0.18, 0.04, 0.014), 1.0, back_b)

	mesh = ArchPrimitivesScript.commit_surface(st_burgundy, mats["burgundy"] as Material, mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_walnut, mats["walnut"] as Material, mesh)
	mesh = ArchPrimitivesScript.commit_surface(st_bronze, mats["bronze_gold"] as Material, mesh)
	_custom_mesh_cache[cache_key] = mesh
	return mesh


static func _build_gallery_lounge_alcoves(
	col_node: Node3D,
	mm_node: Node3D,
	mats: Dictionary
) -> void:
	var chair_xforms: Array[Transform3D] = []
	var basis_face_east: Basis = Basis.IDENTITY.rotated(Vector3.UP, PI * 0.5)
	var basis_face_west: Basis = Basis.IDENTITY.rotated(Vector3.UP, -PI * 0.5)
	var z_slots: Array[float] = [-6.00, -2.00, 2.00, 6.00]

	for zs: float in z_slots:
		chair_xforms.append(Transform3D(basis_face_east, Vector3(-18.50, 5.50, zs)))
	for zs: float in z_slots:
		chair_xforms.append(Transform3D(basis_face_west, Vector3(20.50, 5.50, zs)))

	var count: int = chair_xforms.size()
	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = "MM_Gallery_LoungeArmchairs"
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mmi.visibility_range_end = 85.0
	mmi.visibility_range_end_margin = 5.0
	mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _get_or_build_walc_heritage_chair_mesh(mats)
	mm.instance_count = count
	for i: int in range(count):
		var xf: Transform3D = chair_xforms[i]
		mm.set_instance_transform(i, xf if xf.is_finite() else Transform3D.IDENTITY)
	mmi.multimesh = mm

	if is_instance_valid(mm_node) and mm_node is Node3D:
		mm_node.add_child(mmi)

	if is_instance_valid(col_node) and col_node is Node3D:
		var local_off: Vector3 = Vector3(0.0, 0.42, 0.0)
		var box_sz: Vector3 = Vector3(0.88, 0.84, 0.86)
		for i: int in range(count):
			var xf: Transform3D = chair_xforms[i]
			if not xf.is_finite():
				continue
			InteriorKitScript.add_static_box_collider(
				col_node,
				"MM_Gallery_LoungeArmchairs_Col_%d" % i,
				xf * local_off,
				box_sz,
				xf.basis
			)


# ==============================================================================
# Tier 2: 3F Neural Archive / Weight Vault Interior & Server Rack Array
# ==============================================================================

static func _build_weight_vault_interior(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_node: Node3D,
	mm_node: Node3D,
	mats: Dictionary
) -> void:
	var st_cold: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		mats["cold_aisle"] as Material
	)
	var st_metal: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		mats["dark_metal"] as Material
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		mats["bronze_gold"] as Material
	)
	var st_cyan: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		mats["emissive_cyan"] as Material
	)
	var st_gold: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		mats["emissive_gold"] as Material
	)

	# Visual-only perforated cold-aisle floor runner (Y = +11.004m -> zero Z-fighting, zero snag!)
	InteriorKitScript.emit_quad_facing(
		st_cold,
		Vector3(-3.40, 11.004, 18.00),
		Vector3(3.40, 11.004, 18.00),
		Vector3(3.40, 11.004, 33.50),
		Vector3(-3.40, 11.004, 33.50),
		Vector3.UP,
		0.50,
		Color(0.96, 0.01, 0.0, 0.0)
	)
	for sx: float in [-1.0, 1.0]:
		var bx0: float = -3.48 if sx < 0.0 else 3.40
		var bx1: float = -3.40 if sx < 0.0 else 3.48
		InteriorKitScript.emit_quad_facing(
			st_bronze,
			Vector3(bx0, 11.0045, 18.00),
			Vector3(bx1, 11.0045, 18.00),
			Vector3(bx1, 11.0045, 33.50),
			Vector3(bx0, 11.0045, 33.50),
			Vector3.UP,
			1.0,
			Color(0.98, 0.0, 0.0, 0.0)
		)

	# Overhead dark-metal & bronze fiber-optic busway trays at Y = 14.10m (3.10m clear above 3F floor)
	for rx: float in [-5.20, 5.20]:
		InteriorKitScript.add_solid_aabb(
			st_metal,
			Vector3(rx - 0.32, 14.05, 19.60),
			Vector3(rx + 0.32, 14.16, 30.00),
			1.0,
			0.80,
			0.95
		)
	for bz: float in [20.20, 24.70, 29.20]:
		InteriorKitScript.add_solid_aabb(
			st_metal,
			Vector3(-5.52, 14.16, bz - 0.20),
			Vector3(5.52, 14.26, bz + 0.20),
			1.0,
			0.82,
			0.96
		)
		InteriorKitScript.add_solid_aabb(
			st_cyan,
			Vector3(-4.60, 14.135, bz - 0.04),
			Vector3(4.60, 14.155, bz + 0.04),
			1.0,
			0.98,
			1.00
		)

	# 12 Anvil server racks facing inward into the 9.35m central cold aisle
	var rack_z_list: Array[float] = [20.20, 22.00, 23.80, 25.60, 27.40, 29.20]
	var rack_xforms: Array[Transform3D] = []
	var basis_west_row: Basis = Basis.IDENTITY.rotated(Vector3.UP, PI * 0.5)
	var basis_east_row: Basis = Basis.IDENTITY.rotated(Vector3.UP, -PI * 0.5)

	for rz: float in rack_z_list:
		rack_xforms.append(Transform3D(basis_west_row, Vector3(-5.20, 11.00, rz)))
	for rz: float in rack_z_list:
		rack_xforms.append(Transform3D(basis_east_row, Vector3(5.20, 11.00, rz)))

	InteriorKitScript.spawn_prop_multimesh(
		mm_node,
		"MM_WeightVault_ServerRacks",
		&"anvil_server_rack",
		rack_xforms,
		col_node,
		true
	)

	# Faraday Core Alignment Weight Monolith Backdrop at Z in [33.80, 34.80] (1.80m behind terminal socket at Z=32.00)
	InteriorKitScript.add_solid_aabb(
		st_metal,
		Vector3(-2.20, 11.002, 33.80),
		Vector3(2.20, 13.80, 34.80),
		0.80,
		0.78,
		0.96
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(-2.28, 11.002, 33.76),
		Vector3(-1.96, 13.86, 34.84),
		1.0,
		0.86,
		0.98
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(1.96, 11.002, 33.76),
		Vector3(2.28, 13.86, 34.84),
		1.0,
		0.86,
		0.98
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(-2.28, 13.72, 33.74),
		Vector3(2.28, 13.90, 34.84),
		1.0,
		0.90,
		1.00
	)
	for row_i: int in range(5):
		var ty: float = 11.55 + float(row_i) * 0.42
		var st_bar: SurfaceTool = st_gold if (row_i % 2) == 0 else st_cyan
		InteriorKitScript.add_solid_aabb(
			st_bar,
			Vector3(-1.65, ty, 33.775),
			Vector3(1.65, ty + 0.08, 33.80),
			1.0,
			0.98,
			1.00
		)
	InteriorKitScript.add_static_aabb_collider(
		col_node,
		"WALC_3F_VaultCoreBackdrop",
		Vector3(-2.28, 11.00, 33.76),
		Vector3(2.28, 13.90, 34.84)
	)

	# Vault ceiling troffer grid
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-14.00, 18.50, 28.00, 17.50),
		18.48,
		4,
		3,
		Vector2(1.20, 0.60),
		false,
		2.2
	)


# ==============================================================================
# Tier 2 Lighting (Exact 9 Shadowless Distance-Faded Light3D Nodes)
# ==============================================================================

static func _build_tier2_lights(lights_node: Node3D) -> void:
	# 1. Rotunda Oculus Sun SpotLight3D
	InteriorKitScript.add_interior_spot_light(
		lights_node,
		"RotundaOculusSunSpot",
		Vector3(0.0, 18.20, 0.0),
		Vector3(0.0, 0.0, 0.0),
		Color(1.0, 0.93, 0.78),
		2.4,
		24.0,
		46.0
	)
	# 2. Rotunda Compass Warm Fill OmniLight3D
	InteriorKitScript.add_interior_light(
		lights_node,
		"RotundaCompassFill",
		Vector3(0.0, 4.80, 0.0),
		Color(1.0, 0.90, 0.72),
		1.6,
		18.0
	)
	# 3. West Vestibule OmniLight3D
	InteriorKitScript.add_interior_light(
		lights_node,
		"WestVestibuleLight",
		Vector3(-18.50, 3.80, 0.0),
		Color(0.92, 0.96, 1.0),
		1.35,
		14.0
	)
	# 4. South Vestibule OmniLight3D
	InteriorKitScript.add_interior_light(
		lights_node,
		"SouthVestibuleLight",
		Vector3(0.0, 3.80, 33.50),
		Color(0.92, 0.96, 1.0),
		1.35,
		14.0
	)
	# 5. Classroom WALC 1018 OmniLight3D
	InteriorKitScript.add_interior_light(
		lights_node,
		"Classroom1018Light",
		Vector3(19.00, 4.40, -15.00),
		Color(0.96, 0.97, 1.0),
		1.4,
		15.0
	)
	# 6. Classroom WALC 1055 OmniLight3D
	InteriorKitScript.add_interior_light(
		lights_node,
		"Classroom1055Light",
		Vector3(19.00, 4.40, 15.00),
		Color(0.96, 0.97, 1.0),
		1.4,
		15.0
	)
	# 7. 2F Reading Room West Heritage OmniLight3D
	InteriorKitScript.add_interior_light(
		lights_node,
		"ReadingRoomWestLight",
		Vector3(-8.50, 9.60, -25.00),
		Color(1.0, 0.89, 0.70),
		1.55,
		18.0
	)
	# 8. 2F Reading Room East Heritage OmniLight3D
	InteriorKitScript.add_interior_light(
		lights_node,
		"ReadingRoomEastLight",
		Vector3(8.50, 9.60, -25.00),
		Color(1.0, 0.89, 0.70),
		1.55,
		18.0
	)
	# 9. 3F Neural Weight Vault Archive OmniLight3D
	InteriorKitScript.add_interior_light(
		lights_node,
		"WeightVaultArchiveLight",
		Vector3(0.0, 15.80, 25.50),
		Color(0.42, 0.88, 1.0),
		1.65,
		18.0
	)


# ==============================================================================
# Internal Mounting & Safety Helpers
# ==============================================================================

static func _load_packed_scene(res_path: String) -> PackedScene:
	if _scene_cache.has(res_path):
		var cached_var: Variant = _scene_cache[res_path]
		if is_instance_valid(cached_var) and cached_var is PackedScene:
			return cached_var as PackedScene

	if not ResourceLoader.exists(res_path):
		return null

	var res: Resource = ResourceLoader.load(res_path)
	if is_instance_valid(res) and res is PackedScene:
		var ps: PackedScene = res as PackedScene
		_scene_cache[res_path] = ps
		return ps
	return null


static func _find_mounted_interactable(
	parent_node: Node3D,
	expected_name: String,
	id_prop: StringName,
	expected_id: StringName
) -> Node3D:
	if not is_instance_valid(parent_node) or not (parent_node is Node3D):
		return null

	var by_name: Node = parent_node.get_node_or_null(NodePath(expected_name))
	if is_instance_valid(by_name) and by_name is Node3D:
		return by_name as Node3D

	for ch: Node in parent_node.get_children():
		if is_instance_valid(ch) and ch is Node3D:
			var raw_val: Variant = ch.get(id_prop)
			if raw_val != null and StringName(str(raw_val)) == expected_id:
				return ch as Node3D
	return null


static func _compute_relative_transform_to_root(node: Node3D) -> Transform3D:
	var xf: Transform3D = Transform3D.IDENTITY
	var cur: Node = node
	while is_instance_valid(cur) and cur is Node3D:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _align_node_to_socket(inst: Node3D, socket_marker: Marker3D, parent_node: Node3D) -> void:
	if not is_instance_valid(inst) or not (inst is Node3D):
		return
	if not is_instance_valid(socket_marker) or not (socket_marker is Marker3D):
		return

	if inst.is_inside_tree() and socket_marker.is_inside_tree():
		inst.global_transform = socket_marker.global_transform
		return

	if is_instance_valid(parent_node) and parent_node is Node3D:
		var p_xf: Transform3D = _compute_relative_transform_to_root(parent_node)
		var m_xf: Transform3D = _compute_relative_transform_to_root(socket_marker)
		inst.transform = p_xf.affine_inverse() * m_xf
	else:
		inst.transform = socket_marker.transform


static func _enforce_light_budgets_recursive(root_node: Node) -> void:
	if not is_instance_valid(root_node) or not (root_node is Node):
		return

	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if cur is Light3D:
			var light: Light3D = cur as Light3D
			light.shadow_enabled = false
			light.distance_fade_enabled = true
			light.distance_fade_begin = 24.0
			light.distance_fade_length = 8.0
		for ch: Node in cur.get_children():
			stack.append(ch)
