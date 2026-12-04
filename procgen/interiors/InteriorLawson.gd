class_name InteriorLawson
extends RefCounted
## Walkable procedural interior for the Purdue Lawson Computer Science Building (LWSN).
## Features the 2-story sunlit Farmwald Commons atrium, Port Cafe espresso counter
## with slatted blonde-maple cloud canopy, suspended Echo Spiral double-helix atrium
## sculpture, maple & steel monumental staircase, glass-fronted Living Lab Data Center
## (16 Anvil-X server racks + yellow overhead fiber-optic cable trays), 2F LWSN 3102
## Dr. Vance Autonomy Vault (copper Faraday wall + Zero-Day console), and 1F LWSN 1142
## Tiered Computer Science Lecture Hall (dual 11.31-deg side aisle ramps + 65 seats).

const InteriorKitScript = preload("res://procgen/InteriorKit.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")
const HackableTerminalScript = preload("res://entities/interactables/HackableTerminal.gd")

const BOILERKEY_DOOR_SCENE_PATH: String = "res://entities/interactables/BoilerKeyDoor.tscn"
const HACKABLE_TERMINAL_SCENE_PATH: String = "res://entities/interactables/HackableTerminal.tscn"
const AUDIO_LOG_SCENE_PATH: String = "res://entities/interactables/BrightspaceAudioLog.tscn"

const BUILDING_ID: StringName = &"lawson"
const DISPLAY_NAME: String = "LWSN · Lawson Computer Science Building"
const CANONICAL_WORLD_POS: Vector3 = Vector3(-245.0, 0.0, -45.0)
const CANONICAL_YAW_DEG: float = 0.0
const INTERIOR_BOUNDS_LOCAL: AABB = AABB(
	Vector3(-11.0, -0.40, -42.0),
	Vector3(47.8, 11.0, 31.0)
)

const WALL_THICKNESS: float = 0.45
const SLAB_THICKNESS: float = 0.35

const PORTAL_EAST_ID: StringName = &"Portal_East_UnivSt"
const PORTAL_SOUTH_ID: StringName = &"Portal_South_Plaza"
const PORTAL_1142_NORTH_ID: StringName = &"Portal_LWSN_1142_North"
const PORTAL_1142_SOUTH_ID: StringName = &"Portal_LWSN_1142_South"

const SOCKET_DOOR_DATACENTER: StringName = &"Socket_Door_LWSN_DataCenter"
const SOCKET_DOOR_VAULT: StringName = &"Socket_Door_LWSN_3102Vault"
const SOCKET_TERM_CORE_SWITCH: StringName = &"Socket_LawsonCoreSwitch"
const SOCKET_TERM_VANCE_ZERODAY: StringName = &"Socket_VanceZeroDayTerminal"
const SOCKET_AUDIO_LOG_BS03: StringName = &"Socket_Log_BS03"

const BASIS_FACE_EAST: Basis = Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT)
const BASIS_FACE_WEST: Basis = Basis(Vector3.BACK, Vector3.UP, Vector3.LEFT)


# ==============================================================================
# 1. Public Static Interface & Metadata
# ==============================================================================

static func clear_cache() -> void:
	InteriorKitScript.clear_cache()
	MaterialLibraryScript.clear_cache()
	HackableTerminalScript.clear_cache()


static func get_portal_specs() -> Array[Dictionary]:
	var east_local: Vector3 = Vector3(34.225, 0.0, -25.0)
	var south_local: Vector3 = Vector3(24.0, 0.0, -13.775)
	var specs: Array[Dictionary] = [
		{
			"portal_id": PORTAL_EAST_ID,
			"id": PORTAL_EAST_ID,
			"name": String(PORTAL_EAST_ID),
			"socket_name": String(PORTAL_EAST_ID),
			"local_pos": east_local,
			"position": east_local,
			"world_pos": CANONICAL_WORLD_POS + east_local,
			"outward_normal": Vector3.RIGHT,
			"normal": Vector3.RIGHT,
			"inward_normal": Vector3.LEFT,
			"width": 3.80,
			"height": 3.60,
			"sill_height": 0.025,
			"wall_thickness": WALL_THICKNESS,
			"for_boilerkey_door": false,
			"label": "LWSN · East Commons Entrance (N. University St)",
		},
		{
			"portal_id": PORTAL_SOUTH_ID,
			"id": PORTAL_SOUTH_ID,
			"name": String(PORTAL_SOUTH_ID),
			"socket_name": String(PORTAL_SOUTH_ID),
			"local_pos": south_local,
			"position": south_local,
			"world_pos": CANONICAL_WORLD_POS + south_local,
			"outward_normal": Vector3.BACK,
			"normal": Vector3.BACK,
			"inward_normal": Vector3.FORWARD,
			"width": 3.40,
			"height": 3.40,
			"sill_height": 0.025,
			"wall_thickness": WALL_THICKNESS,
			"for_boilerkey_door": false,
			"label": "LWSN · South Plaza Commons Entrance",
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
	var safe_tier: int = clampi(tier, 0, 2)

	var root: Node3D = Node3D.new()
	root.name = "Interior_Lawson"
	root.position = Vector3.ZERO
	root.set_meta(&"building_id", BUILDING_ID)
	root.set_meta(&"display_name", DISPLAY_NAME)
	root.set_meta(&"tier", safe_tier)
	root.set_meta(&"mode", mode)
	root.set_meta(&"canonical_world_pos", CANONICAL_WORLD_POS)
	root.set_meta(&"canonical_yaw_deg", CANONICAL_YAW_DEG)
	root.set_meta(&"interior_bounds_local", INTERIOR_BOUNDS_LOCAL)
	root.set_meta(&"portal_specs", get_portal_specs())

	var static_meshes: Node3D = _create_child_group(root, "StaticMeshes")
	var props: Node3D = _create_child_group(root, "Props")
	var colliders: Node3D = _create_child_group(root, "Colliders")
	var lights: Node3D = _create_child_group(root, "Lights")
	var sockets: Node3D = _create_child_group(root, "Sockets")
	var _interactables: Node3D = _create_child_group(root, "Interactables")

	var buckets: InteriorKitScript.SurfaceBucketSet = InteriorKitScript.create_bucket_set()

	# Smooth walk-in threshold aprons outside both exterior portals (all tiers)
	_build_exterior_portal_aprons(buckets, colliders)

	if safe_tier == 0:
		_build_tier0_portal_shell(buckets, colliders, sockets)
		buckets.commit_to_single_multimaterial_mesh(static_meshes, "LWSN_Tier0Shell")
		InteriorKitScript.sanitize_interior_hierarchy(root)
		return root

	# Tier 1 & Tier 2 shared architectural shell & window-visible Living Lab
	_build_farmwald_commons(buckets, colliders, sockets, safe_tier)
	_build_west_partition_walls(buckets, colliders, sockets, safe_tier)
	_build_living_lab_datacenter(buckets, props, colliders, sockets)

	if safe_tier >= 2:
		_build_vance_autonomy_vault_3102(buckets, colliders, sockets)
		_build_lecture_hall_1142(buckets, props, colliders)
		_build_commons_study_seating(props, colliders)
		_build_tier2_troffers_and_lights(buckets, lights)
	else:
		# Ensure Tier 1 still exposes all canonical interior sockets at exact transforms
		_ensure_marker(sockets, SOCKET_TERM_VANCE_ZERODAY, Transform3D(BASIS_FACE_EAST, Vector3(4.2, 5.20, -35.0)))

	InteriorKitScript.add_interior_reflection_probe(
		root,
		"Probe_LawsonCommons",
		Vector3(12.25, 5.1, -27.75),
		Vector3(48.5, 10.8, 29.0),
		Color(0.28, 0.26, 0.23),
		0.68
	)

	buckets.commit_buckets(static_meshes, "LWSN")
	InteriorKitScript.sanitize_interior_hierarchy(root)
	return root


static func mount_interactables(interior_root: Node3D) -> Array[Node3D]:
	var empty_list: Array[Node3D] = []
	if not is_instance_valid(interior_root) or not (interior_root is Node3D):
		return empty_list

	var tier_val: int = int(interior_root.get_meta(&"tier", 2))
	if tier_val < 2:
		return empty_list

	var interactables_parent: Node3D = _get_or_create_group_node(interior_root, "Interactables")
	var existing: Array[Node3D] = []
	for ch: Node in interactables_parent.get_children():
		if is_instance_valid(ch) and ch is Node3D:
			existing.append(ch as Node3D)
	if not existing.is_empty():
		return existing

	var sockets: Node3D = interior_root.get_node_or_null("Sockets") as Node3D
	var spawned: Array[Node3D] = []

	# 1. BoilerKey 2FA Security Doors (Data Center 1F & Dr. Vance Vault 2F)
	if ResourceLoader.exists(BOILERKEY_DOOR_SCENE_PATH):
		var door_res: Resource = ResourceLoader.load(BOILERKEY_DOOR_SCENE_PATH)
		if is_instance_valid(door_res) and door_res is PackedScene:
			var door_scene: PackedScene = door_res as PackedScene

			var sock_dc: Marker3D = _find_socket(sockets, SOCKET_DOOR_DATACENTER)
			var inst_dc: Node = door_scene.instantiate()
			if is_instance_valid(inst_dc) and inst_dc is Node3D:
				var door_dc: Node3D = inst_dc as Node3D
				door_dc.name = "Door_LWSN_DataCenter"
				door_dc.set(&"is_tunnel_hatch", false)
				door_dc.set(&"door_id", &"DOOR_LWSN_DATACENTER")
				door_dc.set(&"door_label", "LWSN · Living Lab Data Center")
				door_dc.set(&"is_locked", true)
				InteriorKitScript.mount_boilerkey_door(door_dc, sock_dc, interactables_parent)
				spawned.append(door_dc)

			var sock_vault: Marker3D = _find_socket(sockets, SOCKET_DOOR_VAULT)
			var inst_vault: Node = door_scene.instantiate()
			if is_instance_valid(inst_vault) and inst_vault is Node3D:
				var door_vault: Node3D = inst_vault as Node3D
				door_vault.name = "Door_LWSN_3102_Vault"
				door_vault.set(&"is_tunnel_hatch", false)
				door_vault.set(&"door_id", &"DOOR_LWSN_3102_VAULT")
				door_vault.set(&"door_label", "LWSN 3102 · Dr. Vance Autonomy Vault")
				door_vault.set(&"is_locked", true)
				InteriorKitScript.mount_boilerkey_door(door_vault, sock_vault, interactables_parent)
				spawned.append(door_vault)

	# 2. Hackable Terminals (Living Lab Core Switch 1F & Vance Zero-Day Console 2F)
	if ResourceLoader.exists(HACKABLE_TERMINAL_SCENE_PATH):
		var term_res: Resource = ResourceLoader.load(HACKABLE_TERMINAL_SCENE_PATH)
		if is_instance_valid(term_res) and term_res is PackedScene:
			var term_scene: PackedScene = term_res as PackedScene

			var sock_core: Marker3D = _find_socket(sockets, SOCKET_TERM_CORE_SWITCH)
			var inst_core: Node = term_scene.instantiate()
			if is_instance_valid(inst_core) and inst_core is Node3D:
				var term_core: Node3D = inst_core as Node3D
				term_core.name = "Terminal_LawsonCoreSwitch"
				if term_core.has_method(&"configure"):
					term_core.call(
						&"configure",
						&"term_lwsn_core_switch",
						&"safehouse",
						"Access LWSN · Living Lab Core Switch"
					)
				else:
					term_core.set(&"terminal_id", &"term_lwsn_core_switch")
					term_core.set(&"terminal_type", &"safehouse")
				term_core.set(&"display_name", "LWSN · Living Lab Core Switch")
				_mount_node_at_socket(
					term_core,
					sock_core,
					interactables_parent,
					Transform3D(BASIS_FACE_EAST, Vector3(-8.4, 0.0, -34.75))
				)
				spawned.append(term_core)

			var sock_vance: Marker3D = _find_socket(sockets, SOCKET_TERM_VANCE_ZERODAY)
			var inst_vance: Node = term_scene.instantiate()
			if is_instance_valid(inst_vance) and inst_vance is Node3D:
				var term_vance: Node3D = inst_vance as Node3D
				term_vance.name = "Terminal_VanceZeroDay"
				if term_vance.has_method(&"configure"):
					term_vance.call(
						&"configure",
						&"term_lwsn_vance_zeroday",
						&"safehouse",
						"Access LWSN 3102 · Vance Zero-Day Console"
					)
				else:
					term_vance.set(&"terminal_id", &"term_lwsn_vance_zeroday")
					term_vance.set(&"terminal_type", &"safehouse")
				term_vance.set(&"display_name", "LWSN 3102 · Vance Zero-Day Console")
				_mount_node_at_socket(
					term_vance,
					sock_vance,
					interactables_parent,
					Transform3D(BASIS_FACE_EAST, Vector3(4.2, 5.20, -35.0))
				)
				spawned.append(term_vance)

	# 3. Collectible Brightspace Audio Log (LOG_BS_03 on 2F Commons North Balcony)
	if ResourceLoader.exists(AUDIO_LOG_SCENE_PATH):
		var log_res: Resource = ResourceLoader.load(AUDIO_LOG_SCENE_PATH)
		if is_instance_valid(log_res) and log_res is PackedScene:
			var log_scene: PackedScene = log_res as PackedScene
			var sock_log: Marker3D = _find_socket(sockets, SOCKET_AUDIO_LOG_BS03)
			var inst_log: Node = log_scene.instantiate()
			if is_instance_valid(inst_log) and inst_log is Node3D:
				var audio_log: Node3D = inst_log as Node3D
				audio_log.name = "AudioLog_BS03"
				if audio_log.has_method(&"set_log_id"):
					audio_log.call(&"set_log_id", &"LOG_BS_03")
				else:
					audio_log.set(&"log_id", &"LOG_BS_03")
				_mount_node_at_socket(
					audio_log,
					sock_log,
					interactables_parent,
					Transform3D(Basis.IDENTITY, Vector3(27.5, 5.20, -37.8))
				)
				spawned.append(audio_log)

	for item: Node3D in spawned:
		_normalize_lights_recursive(item)

	InteriorKitScript.sanitize_interior_hierarchy(interior_root)
	return spawned


# ==============================================================================
# 2. Tier 0 Lightweight Portal Vestibule Shell & Exterior Walk-In Aprons
# ==============================================================================

static func _build_exterior_portal_aprons(
	buckets: InteriorKitScript.SurfaceBucketSet,
	colliders: Node3D
) -> void:
	var st_apron: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	)
	var vc_apron: Color = ArchPrimitivesScript.encode_vcolor(0.95, 0.02, 0.0, 0.0)

	# East entrance apron (X in [34.0, 36.6], Z in [-27.6, -22.4], Y = 0.0)
	InteriorKitScript.emit_quad_facing(
		st_apron,
		Vector3(34.0, 0.0, -27.6),
		Vector3(36.6, 0.0, -27.6),
		Vector3(36.6, 0.0, -22.4),
		Vector3(34.0, 0.0, -22.4),
		Vector3.UP,
		1.0,
		vc_apron
	)
	InteriorKitScript.add_static_aabb_collider(
		colliders,
		"Apron_Portal_East_UnivSt",
		Vector3(34.0, -SLAB_THICKNESS, -27.6),
		Vector3(36.6, 0.0, -22.4)
	)

	# South plaza entrance apron (X in [21.4, 26.6], Z in [-14.0, -11.4], Y = 0.0)
	InteriorKitScript.emit_quad_facing(
		st_apron,
		Vector3(21.4, 0.0, -14.0),
		Vector3(26.6, 0.0, -14.0),
		Vector3(26.6, 0.0, -11.4),
		Vector3(21.4, 0.0, -11.4),
		Vector3.UP,
		1.0,
		vc_apron
	)
	InteriorKitScript.add_static_aabb_collider(
		colliders,
		"Apron_Portal_South_Plaza",
		Vector3(21.4, -SLAB_THICKNESS, -14.0),
		Vector3(26.6, 0.0, -11.4)
	)


static func _build_tier0_portal_shell(
	buckets: InteriorKitScript.SurfaceBucketSet,
	colliders: Node3D,
	sockets: Node3D
) -> void:
	# Compact corner lobby shell behind East & South portals for >=80m LOD0 transitions
	var shell_aabb: AABB = AABB(Vector3(19.5, 0.0, -29.5), Vector3(14.5, 4.40, 15.5))
	var shell_mats: Dictionary = {
		"wall": MaterialLibraryScript.get_brick_indoor_dry(&"default"),
		"floor": MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay"),
		"ceiling": MaterialLibraryScript.get_acoustic_ceiling(&"coffered"),
		"reveal": MaterialLibraryScript.get_limestone_indoor_dry(&"trim"),
	}
	var shell_openings: Array[Dictionary] = [
		{
			"wall": "east",
			"center": -25.0,
			"sill_y": 0.0,
			"width": 3.80,
			"height": 3.60,
			"portal_id": PORTAL_EAST_ID,
		},
		{
			"wall": "south",
			"center": 24.0,
			"sill_y": 0.0,
			"width": 3.40,
			"height": 3.40,
			"portal_id": PORTAL_SOUTH_ID,
		},
	]
	InteriorKitScript.add_room_box_inward(
		buckets,
		colliders,
		"LWSN_Tier0Vestibule",
		shell_aabb,
		shell_mats,
		shell_openings,
		{
			"wall_thickness": WALL_THICKNESS,
			"slab_thickness": SLAB_THICKNESS,
			"sockets_parent": sockets,
		}
	)

	# Populate all remaining canonical Marker3D sockets at exact Tier 2 transforms
	var bk_frame_basis: Basis = Basis(Vector3.FORWARD, Vector3.UP, Vector3.RIGHT)
	_ensure_marker(sockets, SOCKET_DOOR_DATACENTER, Transform3D(bk_frame_basis, Vector3(12.0, 0.0, -34.75)))
	_ensure_marker(sockets, SOCKET_DOOR_VAULT, Transform3D(bk_frame_basis, Vector3(12.0, 5.20, -35.0)))
	_ensure_marker(sockets, PORTAL_1142_NORTH_ID, Transform3D(bk_frame_basis, Vector3(12.0, 0.0, -25.60)))
	_ensure_marker(sockets, PORTAL_1142_SOUTH_ID, Transform3D(bk_frame_basis, Vector3(12.0, 0.0, -15.95)))
	_ensure_marker(sockets, SOCKET_TERM_CORE_SWITCH, Transform3D(BASIS_FACE_EAST, Vector3(-8.4, 0.0, -34.75)))
	_ensure_marker(sockets, SOCKET_TERM_VANCE_ZERODAY, Transform3D(BASIS_FACE_EAST, Vector3(4.2, 5.20, -35.0)))
	_ensure_marker(sockets, SOCKET_AUDIO_LOG_BS03, Transform3D(Basis.IDENTITY, Vector3(27.5, 5.20, -37.8)))


# ==============================================================================
# 3. 2-Story Farmwald Commons, Port Cafe, Echo Spiral & Monumental Staircase
# ==============================================================================

static func _build_farmwald_commons(
	buckets: InteriorKitScript.SurfaceBucketSet,
	colliders: Node3D,
	sockets: Node3D,
	_safe_tier: int
) -> void:
	var commons_aabb: AABB = AABB(Vector3(12.0, 0.0, -41.5), Vector3(22.0, 10.2, 27.5))
	var commons_mats: Dictionary = {
		"wall": MaterialLibraryScript.get_brick_indoor_dry(&"default"),
		"north_wall": MaterialLibraryScript.get_oak_wood(&"maple_lane"),
		"floor": MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay"),
		"ceiling": MaterialLibraryScript.get_acoustic_ceiling(&"coffered"),
		"reveal": MaterialLibraryScript.get_limestone_indoor_dry(&"trim"),
	}

	var east_curtain_windows: Array[Dictionary] = [
		{"name": "Curtain1F_North", "center": -35.2, "sill_y": 0.45, "width": 7.40, "height": 3.35, "mullions": 4},
		{"name": "Curtain1F_South", "center": -18.5, "sill_y": 0.45, "width": 6.40, "height": 3.35, "mullions": 3},
		{"name": "Curtain2F_NorthGallery", "center": -37.3, "sill_y": 5.65, "width": 5.00, "height": 3.55, "mullions": 3},
		{"name": "CurtainAtrium_Center", "center": -26.8, "sill_y": 4.40, "width": 9.20, "height": 4.80, "mullions": 5},
		{"name": "CurtainAtrium_South", "center": -18.5, "sill_y": 4.40, "width": 6.40, "height": 4.80, "mullions": 3},
	]

	var commons_openings: Array[Dictionary] = [
		{
			"wall": "east",
			"center": -25.0,
			"sill_y": 0.0,
			"width": 3.80,
			"height": 3.60,
			"portal_id": PORTAL_EAST_ID,
		},
		{
			"wall": "south",
			"center": 24.0,
			"sill_y": 0.0,
			"width": 3.40,
			"height": 3.40,
			"portal_id": PORTAL_SOUTH_ID,
		},
	]
	for win_spec: Dictionary in east_curtain_windows:
		commons_openings.append({
			"wall": "east",
			"center": float(win_spec["center"]),
			"sill_y": float(win_spec["sill_y"]),
			"width": float(win_spec["width"]),
			"height": float(win_spec["height"]),
			"frame": true,
		})

	InteriorKitScript.add_room_box_inward(
		buckets,
		colliders,
		"FarmwaldCommons",
		commons_aabb,
		commons_mats,
		commons_openings,
		{
			"wall_thickness": WALL_THICKNESS,
			"slab_thickness": SLAB_THICKNESS,
			"omit_faces": ["west"],
			"sockets_parent": sockets,
		}
	)

	# Glaze and seal all 5 East Curtain Wall window bays along X in [34.0, 34.45]
	for win_spec: Dictionary in east_curtain_windows:
		var z_c: float = float(win_spec["center"])
		var y_0: float = float(win_spec["sill_y"])
		var w_z: float = float(win_spec["width"])
		var h_y: float = float(win_spec["height"])
		var mul_cnt: int = int(win_spec["mullions"])
		var w_name: String = str(win_spec["name"])
		_add_glazed_window_along_z(
			buckets,
			colliders,
			"Commons_%s" % w_name,
			34.225,
			z_c,
			y_0,
			w_z,
			h_y,
			WALL_THICKNESS,
			mul_cnt
		)

	# Architectural vertical steel curtain-wall pilaster fins along the East facade
	var st_steel: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var pilaster_zs: Array[float] = [-39.2, -31.2, -22.2, -15.0]
	for pz: float in pilaster_zs:
		InteriorKitScript.add_solid_aabb(
			st_steel,
			Vector3(33.88, 0.0, pz - 0.07),
			Vector3(34.02, 10.20, pz + 0.07),
			1.0,
			0.78,
			0.96
		)

	# 2F Commons Gallery Balcony Slab (Y_top = +5.20m) with 2-Story Atrium Void
	var outer_rect: Rect2 = Rect2(12.0, -41.5, 22.0, 27.5)
	var void_rect: Rect2 = Rect2(18.5, -34.0, 15.5, 20.0)
	InteriorKitScript.add_atrium_slab_with_void(
		buckets,
		colliders,
		"Commons2FBalcony",
		outer_rect,
		void_rect,
		5.20,
		0.36,
		MaterialLibraryScript.get_terrazzo_floor(&"default"),
		MaterialLibraryScript.get_acoustic_ceiling(&"default"),
		[
			{"edge": "north", "center": 20.8, "width": 2.56},
		]
	)

	# Structural atrium support columns tucked at the NW and SW corners of the void
	var st_stone: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	)
	var atrium_cols: Array[Vector2] = [
		Vector2(18.22, -34.28),
		Vector2(18.22, -14.32),
	]
	var col_i: int = 0
	for c_xz: Vector2 in atrium_cols:
		var c_min: Vector3 = Vector3(c_xz.x - 0.22, 0.0, c_xz.y - 0.22)
		var c_max: Vector3 = Vector3(c_xz.x + 0.22, 10.20, c_xz.y + 0.22)
		InteriorKitScript.add_solid_aabb(st_stone, c_min, c_max, 1.0, 0.80, 0.98)
		InteriorKitScript.add_static_aabb_collider(
			colliders,
			"CommonsAtriumColumn_%d" % col_i,
			c_min,
			c_max
		)
		col_i += 1

	# Maple & Steel Monumental Staircase (0.0m -> +5.20m, slope = 27.95 deg <= 29.0 deg)
	InteriorKitScript.add_stair_flight(
		buckets,
		colliders,
		"CommonsMonumentalStair",
		Vector3(20.8, 0.0, -24.20),
		Vector3.FORWARD,
		2.40,
		5.20,
		9.80,
		MaterialLibraryScript.get_oak_wood(&"maple_lane"),
		MaterialLibraryScript.get_dark_metal(),
		true
	)

	# Stepped blonde-maple under-stair plinth sealing low stringer zone (<2.2m) from side wedging
	var st_maple: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"maple_lane")
	)
	var plinth_slices: Array[Vector3] = [
		Vector3(-26.20, -25.00, 0.30),
		Vector3(-27.40, -26.20, 0.94),
		Vector3(-28.60, -27.40, 1.58),
		Vector3(-29.80, -28.60, 2.20),
	]
	var ps_idx: int = 0
	for ps: Vector3 in plinth_slices:
		var p_min: Vector3 = Vector3(19.66, 0.0, ps.x)
		var p_max: Vector3 = Vector3(21.94, ps.z, ps.y)
		InteriorKitScript.add_solid_aabb(st_maple, p_min, p_max, 1.0, 0.78, 0.95)
		InteriorKitScript.add_static_aabb_collider(
			colliders,
			"CommonsStairPlinth_%d" % ps_idx,
			p_min,
			p_max
		)
		ps_idx += 1

	# 2F North Balcony Brightspace Audio Log socket (LOG_BS_03)
	_ensure_marker(
		sockets,
		SOCKET_AUDIO_LOG_BS03,
		Transform3D(Basis.IDENTITY, Vector3(27.5, 5.20, -37.8))
	)

	# Wall-mounted Lawson CS bronze & dark-metal architectural directory plaque on 1F West Partition pier
	var st_bronze_dir: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	InteriorKitScript.add_solid_aabb(
		st_steel,
		Vector3(12.223, 1.35, -28.40),
		Vector3(12.244, 2.25, -27.40),
		1.0,
		0.78,
		0.95
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze_dir,
		Vector3(12.242, 2.11, -28.36),
		Vector3(12.250, 2.22, -27.44),
		1.0,
		0.90,
		0.99
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze_dir,
		Vector3(12.242, 1.37, -28.36),
		Vector3(12.249, 1.41, -27.44),
		1.0,
		0.86,
		0.96
	)
	for dir_row: int in range(4):
		var ry0: float = 1.47 + float(dir_row) * 0.15
		var ry1: float = ry0 + 0.095
		InteriorKitScript.add_solid_aabb(
			st_bronze_dir,
			Vector3(12.243, ry0, -28.34),
			Vector3(12.250, ry1, -28.14),
			1.0,
			0.88,
			0.98
		)
		InteriorKitScript.add_solid_aabb(
			st_bronze_dir,
			Vector3(12.243, ry0 + 0.014, -28.10),
			Vector3(12.249, ry1 - 0.014, -27.46),
			1.0,
			0.86,
			0.97
		)

	_build_port_cafe(buckets, colliders)
	_build_echo_spiral_sculpture(buckets)


static func _build_port_cafe(
	buckets: InteriorKitScript.SurfaceBucketSet,
	colliders: Node3D
) -> void:
	var st_maple: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"maple_lane")
	)
	var st_top: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_epoxy_shop_floor(&"default")
	)
	var st_metal: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_glass: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_glass_atrium(false)
	)
	var st_menu_glow: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.86, 0.56), 1.8)
	)

	# L-shaped Port Cafe espresso bar counter (NE corner of 1F Commons) with 45-deg beveled SW corner
	InteriorKitScript.add_solid_aabb(
		st_maple,
		Vector3(26.35, 0.0, -37.65),
		Vector3(32.60, 1.02, -36.80),
		1.0,
		0.76,
		0.96
	)
	InteriorKitScript.add_solid_aabb(
		st_top,
		Vector3(26.32, 1.02, -37.72),
		Vector3(32.68, 1.08, -36.72),
		1.0,
		0.88,
		0.99
	)
	InteriorKitScript.add_static_aabb_collider(
		colliders,
		"PortCafe_FrontCounter",
		Vector3(26.32, 0.0, -37.72),
		Vector3(32.68, 1.08, -36.72)
	)

	# West return wing of Port Cafe counter
	InteriorKitScript.add_solid_aabb(
		st_maple,
		Vector3(25.80, 0.0, -40.80),
		Vector3(26.65, 1.02, -37.35),
		1.0,
		0.76,
		0.96
	)
	InteriorKitScript.add_solid_aabb(
		st_top,
		Vector3(25.74, 1.02, -40.85),
		Vector3(26.72, 1.08, -37.30),
		1.0,
		0.88,
		0.99
	)
	InteriorKitScript.add_static_aabb_collider(
		colliders,
		"PortCafe_WestCounter",
		Vector3(25.74, 0.0, -40.85),
		Vector3(26.72, 1.08, -37.30)
	)

	# Angled 45-deg maple, brushed-bronze & dark-slate corner facet beveling SW customer corner
	var chamfer_basis: Basis = Basis.IDENTITY.rotated(Vector3.UP, PI * 0.25)
	InteriorKitScript.add_solid_box(
		st_maple,
		Vector3(26.2871, 0.5095, -37.2871),
		Vector3(0.60, 1.017, 0.7778),
		1.0,
		chamfer_basis,
		0.76,
		0.96
	)
	InteriorKitScript.add_solid_box(
		st_bronze,
		Vector3(26.280, 0.96, -37.280),
		Vector3(0.616, 0.036, 0.776),
		1.0,
		chamfer_basis,
		0.88,
		0.99
	)
	InteriorKitScript.add_solid_box(
		st_top,
		Vector3(26.2563, 1.0505, -37.2363),
		Vector3(0.64, 0.060, 0.8202),
		1.0,
		chamfer_basis,
		0.88,
		0.99
	)
	InteriorKitScript.add_static_box_collider(
		colliders,
		"PortCafe_BevelCorner",
		Vector3(26.256274, 0.54, -37.236274),
		Vector3(0.64, 1.08, 0.820244),
		chamfer_basis
	)

	# Backista prep counter against the north maple feature wall
	InteriorKitScript.add_solid_aabb(
		st_maple,
		Vector3(27.20, 0.0, -41.45),
		Vector3(32.60, 0.94, -40.65),
		1.0,
		0.74,
		0.94
	)
	InteriorKitScript.add_solid_aabb(
		st_top,
		Vector3(27.16, 0.94, -41.45),
		Vector3(32.64, 0.99, -40.60),
		1.0,
		0.86,
		0.98
	)
	InteriorKitScript.add_static_aabb_collider(
		colliders,
		"PortCafe_BackPrep",
		Vector3(27.16, 0.0, -41.45),
		Vector3(32.64, 0.99, -40.60)
	)

	# Glazed pastry display case + dual-group brushed-bronze espresso machine on front bar
	InteriorKitScript.add_solid_aabb(
		st_metal,
		Vector3(27.20, 1.08, -37.56),
		Vector3(28.85, 1.14, -36.84)
	)
	InteriorKitScript.add_solid_aabb(
		st_glass,
		Vector3(27.22, 1.14, -37.54),
		Vector3(28.83, 1.60, -36.86)
	)
	InteriorKitScript.add_solid_aabb(
		st_maple,
		Vector3(27.28, 1.35, -37.48),
		Vector3(28.77, 1.38, -36.94)
	)
	# Dual-group Italian espresso machine + twin bean grinders
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(30.10, 1.08, -37.52),
		Vector3(31.05, 1.54, -36.96)
	)
	InteriorKitScript.add_solid_aabb(
		st_metal,
		Vector3(31.25, 1.08, -37.44),
		Vector3(31.52, 1.62, -37.12)
	)
	InteriorKitScript.add_solid_aabb(
		st_metal,
		Vector3(31.62, 1.08, -37.44),
		Vector3(31.89, 1.62, -37.12)
	)

	# 3 illuminated cafe menu boards mounted along the north wall (Z = -41.44)
	for m_idx: int in range(3):
		var mx0: float = 27.55 + float(m_idx) * 1.65
		var mx1: float = mx0 + 1.42
		InteriorKitScript.add_solid_aabb(
			st_metal,
			Vector3(mx0 - 0.04, 2.26, -41.48),
			Vector3(mx1 + 0.04, 3.06, -41.40)
		)
		InteriorKitScript.add_solid_aabb(
			st_menu_glow,
			Vector3(mx0, 2.30, -41.395),
			Vector3(mx1, 3.02, -41.375)
		)

	# Overhead slatted blonde-maple wood cloud canopy (Y = +3.45m..+3.65m, anchored to 2F soffit Y = 4.84m)
	var slat_count: int = 10
	for s_i: int in range(slat_count):
		var sz: float = -40.95 + float(s_i) * 0.52
		InteriorKitScript.add_solid_aabb(
			st_maple,
			Vector3(25.55, 3.45, sz - 0.09),
			Vector3(33.15, 3.63, sz + 0.09),
			1.0,
			0.86,
			0.99
		)
	# Transverse dark-metal spine beams + 4 vertical hanger rods to Y = 4.84m
	for rx: float in [26.6, 32.1]:
		InteriorKitScript.add_solid_aabb(
			st_metal,
			Vector3(rx - 0.04, 3.63, -41.05),
			Vector3(rx + 0.04, 3.71, -36.15)
		)
		for rz: float in [-40.4, -36.8]:
			InteriorKitScript.add_solid_aabb(
				st_metal,
				Vector3(rx - 0.02, 3.71, rz - 0.02),
				Vector3(rx + 0.02, 4.84, rz + 0.02)
			)


static func _build_echo_spiral_sculpture(buckets: InteriorKitScript.SurfaceBucketSet) -> void:
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_steel: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)

	var center_xz: Vector2 = Vector2(27.6, -25.0)
	var y_lo: float = 4.85
	var y_hi: float = 9.25
	var radius: float = 1.62
	var step_count: int = 28
	var total_twist: float = 5.0 * PI

	# Central brushed-steel torsion spine + ceiling canopy plate + 3 aircraft cables to Y = 10.20m
	var vc_b: Color = ArchPrimitivesScript.encode_vcolor(0.84, 0.0, 0.0, 0.0)
	var vc_t: Color = ArchPrimitivesScript.encode_vcolor(0.99, 0.0, 0.0, 0.0)
	ArchPrimitivesScript.add_cylinder(
		st_steel,
		Vector3(center_xz.x, y_lo - 0.10, center_xz.y),
		0.055,
		0.055,
		(y_hi - y_lo) + 0.25,
		12,
		true,
		true,
		vc_b,
		vc_t
	)
	ArchPrimitivesScript.add_cylinder(
		st_bronze,
		Vector3(center_xz.x, 10.14, center_xz.y),
		0.95,
		0.95,
		0.06,
		16,
		true,
		true,
		vc_b,
		vc_t
	)
	for c_i: int in range(3):
		var c_ang: float = float(c_i) * (TAU / 3.0)
		var cx: float = center_xz.x + cos(c_ang) * 0.72
		var cz: float = center_xz.y + sin(c_ang) * 0.72
		InteriorKitScript._add_sloped_beam(
			st_steel,
			Vector3(cx, y_hi - 0.20, cz),
			Vector3(cx, 10.16, cz),
			Vector3.RIGHT,
			0.022,
			0.022,
			0.88,
			0.98
		)

	# Double-helix ribbons + radial cross-spokes
	for s_idx: int in range(step_count):
		var t0: float = float(s_idx) / float(step_count)
		var t1: float = float(s_idx + 1) / float(step_count)
		var ang0: float = t0 * total_twist
		var ang1: float = t1 * total_twist
		var y0: float = lerpf(y_lo, y_hi, t0)
		var y1: float = lerpf(y_lo, y_hi, t1)
		var r0: float = radius * (0.78 + 0.22 * sin(t0 * PI))
		var r1: float = radius * (0.78 + 0.22 * sin(t1 * PI))

		var a0: Vector3 = Vector3(center_xz.x + cos(ang0) * r0, y0, center_xz.y + sin(ang0) * r0)
		var a1: Vector3 = Vector3(center_xz.x + cos(ang1) * r1, y1, center_xz.y + sin(ang1) * r1)
		var b0: Vector3 = Vector3(center_xz.x - cos(ang0) * r0, y0, center_xz.y - sin(ang0) * r0)
		var b1: Vector3 = Vector3(center_xz.x - cos(ang1) * r1, y1, center_xz.y - sin(ang1) * r1)

		InteriorKitScript._add_sloped_beam(st_bronze, a0, a1, Vector3.UP, 0.16, 0.045, 0.88, 0.99)
		InteriorKitScript._add_sloped_beam(st_bronze, b0, b1, Vector3.UP, 0.16, 0.045, 0.88, 0.99)

		if (s_idx % 2) == 0:
			InteriorKitScript._add_sloped_beam(st_steel, a0, b0, Vector3.UP, 0.036, 0.036, 0.82, 0.96)


# ==============================================================================
# 4. West Dividing Partition Walls (X = 12.0, 1F & 2F)
# ==============================================================================

static func _build_west_partition_walls(
	buckets: InteriorKitScript.SurfaceBucketSet,
	colliders: Node3D,
	sockets: Node3D,
	safe_tier: int
) -> void:
	# 1F West Partition Wall (Y in [0.0, 4.84], Z in [-41.5, -14.0])
	var ops_1f: Array[Dictionary] = [
		{
			"center": -39.45,
			"sill_y": 0.45,
			"width": 3.10,
			"height": 3.40,
			"frame": true,
			"normal": Vector3.RIGHT,
		},
		{
			"center": -34.75,
			"sill_y": 0.0,
			"width": 2.80,
			"height": 3.00,
			"boilerkey_door": true,
			"portal_id": SOCKET_DOOR_DATACENTER,
			"sockets_parent": sockets,
			"normal": Vector3.RIGHT,
		},
		{
			"center": -30.55,
			"sill_y": 0.45,
			"width": 3.50,
			"height": 3.40,
			"frame": true,
			"normal": Vector3.RIGHT,
		},
		{
			"center": -25.60,
			"sill_y": 0.0,
			"width": 3.00,
			"height": 3.20,
			"frame": true,
			"portal_id": PORTAL_1142_NORTH_ID,
			"sockets_parent": sockets,
			"normal": Vector3.RIGHT,
		},
		{
			"center": -15.95,
			"sill_y": 0.0,
			"width": 3.00,
			"height": 3.20,
			"frame": true,
			"portal_id": PORTAL_1142_SOUTH_ID,
			"sockets_parent": sockets,
			"normal": Vector3.RIGHT,
		},
	]
	InteriorKitScript.add_partition_wall(
		buckets,
		colliders,
		"WestPartition1F",
		&"z",
		12.0,
		-41.5,
		-14.0,
		0.0,
		4.84,
		MaterialLibraryScript.get_plaster_wall(&"warm_cream"),
		ops_1f,
		WALL_THICKNESS
	)

	# Acoustic observation glass panes + Jolt colliders into the Living Lab Data Center
	_add_glazed_window_along_z(
		buckets,
		colliders,
		"LivingLabWindow_North",
		12.0,
		-39.45,
		0.45,
		3.10,
		3.40,
		WALL_THICKNESS,
		2
	)
	_add_glazed_window_along_z(
		buckets,
		colliders,
		"LivingLabWindow_South",
		12.0,
		-30.55,
		0.45,
		3.50,
		3.40,
		WALL_THICKNESS,
		2
	)

	# Plenum fascia cap between 1F wall top (4.84m) and 2F balcony floor (5.20m)
	var st_trim: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	)
	InteriorKitScript.add_solid_aabb(
		st_trim,
		Vector3(11.775, 4.84, -41.5),
		Vector3(12.02, 5.20, -14.0),
		1.0,
		0.84,
		0.96
	)
	InteriorKitScript.add_static_aabb_collider(
		colliders,
		"WestPartition_PlenumCap",
		Vector3(11.775, 4.84, -41.5),
		Vector3(12.02, 5.20, -14.0)
	)

	# 2F West Partition Wall (Y in [5.20, 10.20], Z in [-41.5, -14.0])
	var ops_2f: Array[Dictionary] = [
		{
			"center": -35.0,
			"sill_y": 0.0,
			"width": 2.80,
			"height": 3.00,
			"boilerkey_door": true,
			"portal_id": SOCKET_DOOR_VAULT,
			"sockets_parent": sockets,
			"normal": Vector3.RIGHT,
		},
	]
	InteriorKitScript.add_partition_wall(
		buckets,
		colliders,
		"WestPartition2F",
		&"z",
		12.0,
		-41.5,
		-14.0,
		5.20,
		5.00,
		MaterialLibraryScript.get_oak_wood(&"maple_lane"),
		ops_2f,
		WALL_THICKNESS
	)

	# In Tier 1 (window-visible shell), seal unbuilt Tier-2 room portals cleanly from behind
	if safe_tier == 1:
		var st_back: SurfaceTool = buckets.bucket(
			InteriorKitScript.BUCKET_WOOD,
			MaterialLibraryScript.get_oak_wood(&"walnut")
		)
		var tier1_caps: Array[AABB] = [
			AABB(Vector3(11.62, 0.0, -27.15), Vector3(0.15, 3.25, 3.10)),
			AABB(Vector3(11.62, 0.0, -17.50), Vector3(0.15, 3.25, 3.10)),
			AABB(Vector3(11.62, 5.20, -36.45), Vector3(0.15, 3.05, 2.90)),
		]
		var tc_i: int = 0
		for cap: AABB in tier1_caps:
			var c_lo: Vector3 = cap.position
			var c_hi: Vector3 = cap.position + cap.size
			InteriorKitScript.add_solid_aabb(st_back, c_lo, c_hi)
			InteriorKitScript.add_static_aabb_collider(colliders, "Tier1DoorCap_%d" % tc_i, c_lo, c_hi)
			tc_i += 1


# ==============================================================================
# 5. Glass-Fronted Living Lab Data Center (1F NW)
# ==============================================================================

static func _build_living_lab_datacenter(
	buckets: InteriorKitScript.SurfaceBucketSet,
	props: Node3D,
	colliders: Node3D,
	sockets: Node3D
) -> void:
	var dc_aabb: AABB = AABB(Vector3(-10.5, 0.0, -41.5), Vector3(22.5, 4.84, 13.5))
	var dc_mats: Dictionary = {
		"wall": MaterialLibraryScript.get_plaster_wall(&"default"),
		"floor": MaterialLibraryScript.get_epoxy_shop_floor(&"cold_aisle"),
		"ceiling": MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft"),
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		colliders,
		"LivingLabDataCenter",
		dc_aabb,
		dc_mats,
		[],
		{
			"wall_thickness": WALL_THICKNESS,
			"slab_thickness": 0.18,
			"omit_faces": ["east"],
		}
	)

	# 16 Anvil-X Server Racks (2 rows of 8 flanking a 3.95m walkable cold aisle at Z = -34.75)
	var rack_xforms: Array[Transform3D] = []
	var basis_south: Basis = Basis.IDENTITY
	var basis_north: Basis = Basis.IDENTITY.rotated(Vector3.UP, PI)
	for r_i: int in range(8):
		var rx: float = -4.2 + float(r_i) * 1.50
		rack_xforms.append(Transform3D(basis_south, Vector3(rx, 0.0, -37.25)))
		rack_xforms.append(Transform3D(basis_north, Vector3(rx, 0.0, -32.25)))

	InteriorKitScript.spawn_prop_multimesh(
		props,
		"LivingLabServerRacks",
		&"anvil_server_rack",
		rack_xforms,
		colliders,
		true
	)

	# Bright yellow / Old Gold overhead fiber-optic cable trays (Y = +3.08m..+3.22m, > +2.85m clearance)
	var st_yellow_tray: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_epoxy_shop_floor(&"safety_stripe")
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_steel: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var st_cyan: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(0.14, 0.90, 1.0), 2.0)
	)

	for tz: float in [-37.05, -32.45]:
		# Main longitudinal yellow fiber-optic raceway trough + side rails
		InteriorKitScript.add_solid_aabb(
			st_yellow_tray,
			Vector3(-8.4, 3.06, tz - 0.24),
			Vector3(8.2, 3.12, tz + 0.24),
			1.0,
			0.88,
			0.99
		)
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(-8.4, 3.12, tz - 0.25),
			Vector3(8.2, 3.18, tz - 0.21)
		)
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(-8.4, 3.12, tz + 0.21),
			Vector3(8.2, 3.18, tz + 0.25)
		)
		# Threaded ceiling hanger rods every 3.2m
		for h_i: int in range(6):
			var hx: float = -7.6 + float(h_i) * 3.10
			InteriorKitScript.add_solid_aabb(
				st_steel,
				Vector3(hx - 0.02, 3.16, tz - 0.02),
				Vector3(hx + 0.02, 4.84, tz + 0.02)
			)

	# 4 transverse fiber-optic bridge trays spanning the cold aisle + cyan telemetry header
	var bridge_xs: Array[float] = [-7.8, -3.5, 1.0, 5.5]
	for bx: float in bridge_xs:
		InteriorKitScript.add_solid_aabb(
			st_yellow_tray,
			Vector3(bx - 0.18, 3.15, -37.25),
			Vector3(bx + 0.18, 3.21, -32.25),
			1.0,
			0.88,
			0.99
		)
	InteriorKitScript.add_solid_aabb(
		st_cyan,
		Vector3(-4.6, 3.30, -34.78),
		Vector3(6.7, 3.33, -34.72)
	)

	# Core network patch cabinet framing behind Socket_LawsonCoreSwitch along west wall
	InteriorKitScript.add_solid_aabb(
		st_steel,
		Vector3(-10.45, 0.0, -37.10),
		Vector3(-9.55, 2.35, -32.40)
	)
	InteriorKitScript.add_static_aabb_collider(
		colliders,
		"LivingLab_WestPatchWall",
		Vector3(-10.45, 0.0, -37.10),
		Vector3(-9.55, 2.35, -32.40)
	)

	_ensure_marker(
		sockets,
		SOCKET_TERM_CORE_SWITCH,
		Transform3D(BASIS_FACE_EAST, Vector3(-8.4, 0.0, -34.75))
	)


# ==============================================================================
# 6. Dr. Vance's LWSN 3102 Autonomy Vault (2F NW, Tier 2)
# ==============================================================================

static func _build_vance_autonomy_vault_3102(
	buckets: InteriorKitScript.SurfaceBucketSet,
	colliders: Node3D,
	sockets: Node3D
) -> void:
	var vault_aabb: AABB = AABB(Vector3(2.0, 5.20, -40.5), Vector3(10.0, 4.00, 11.0))
	var vault_mats: Dictionary = {
		"wall": MaterialLibraryScript.get_plaster_wall(&"sage_ece"),
		"west_wall": MaterialLibraryScript.get_copper_faraday_mesh(),
		"floor": MaterialLibraryScript.get_oak_wood(&"default"),
		"ceiling": MaterialLibraryScript.get_acoustic_ceiling(&"default"),
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		colliders,
		"VanceVault3102",
		vault_aabb,
		vault_mats,
		[],
		{
			"wall_thickness": WALL_THICKNESS,
			"slab_thickness": 0.16,
			"omit_faces": ["east"],
		}
	)

	var st_walnut: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"walnut")
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_steel: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var st_copper: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_copper_faraday_mesh()
	)
	var st_screen: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(0.22, 0.92, 0.88), 1.9)
	)

	# Perimeter copper Faraday grounding busbars near ceiling
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(2.00, 9.02, -40.48),
		Vector3(11.77, 9.10, -40.40)
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(2.00, 9.02, -29.60),
		Vector3(11.77, 9.10, -29.52)
	)

	# Dr. Elena Vance's walnut research desk on the north side (clear of central Z = -35.0 path)
	InteriorKitScript.add_solid_aabb(
		st_walnut,
		Vector3(6.10, 5.92, -39.20),
		Vector3(8.30, 5.98, -38.24)
	)
	InteriorKitScript.add_solid_aabb(
		st_walnut,
		Vector3(6.18, 5.20, -39.14),
		Vector3(6.62, 5.92, -38.30)
	)
	InteriorKitScript.add_solid_aabb(
		st_walnut,
		Vector3(7.78, 5.20, -39.14),
		Vector3(8.22, 5.92, -38.30)
	)
	InteriorKitScript.add_static_aabb_collider(
		colliders,
		"VanceVault_WalnutDesk",
		Vector3(6.10, 5.20, -39.20),
		Vector3(8.30, 5.98, -38.24)
	)

	# Dual research monitors on Dr. Vance's desk + Faraday coffee tin Easter egg beneath desk
	for mx: float in [6.80, 7.56]:
		InteriorKitScript.add_solid_aabb(
			st_steel,
			Vector3(mx - 0.30, 6.04, -38.96),
			Vector3(mx + 0.30, 6.42, -38.90)
		)
		InteriorKitScript.add_solid_aabb(
			st_screen,
			Vector3(mx - 0.27, 6.07, -38.895),
			Vector3(mx + 0.27, 6.39, -38.88)
		)
	var vc_b: Color = ArchPrimitivesScript.encode_vcolor(0.76, 0.0, 0.0, 0.0)
	var vc_t: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.0, 0.0, 0.0)
	ArchPrimitivesScript.add_cylinder(
		st_bronze,
		Vector3(7.15, 5.20, -38.72),
		0.085,
		0.085,
		0.21,
		12,
		true,
		true,
		vc_b,
		vc_t
	)

	# Copper-shielded air-gapped telemetry cabinet along south wall (Z in [-30.35, -29.55])
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(4.80, 5.20, -30.32),
		Vector3(7.60, 7.25, -29.55)
	)
	InteriorKitScript.add_static_aabb_collider(
		colliders,
		"VanceVault_ShieldedCabinet",
		Vector3(4.80, 5.20, -30.32),
		Vector3(7.60, 7.25, -29.55)
	)

	_ensure_marker(
		sockets,
		SOCKET_TERM_VANCE_ZERODAY,
		Transform3D(BASIS_FACE_EAST, Vector3(4.2, 5.20, -35.0))
	)


# ==============================================================================
# 7. LWSN 1142 Tiered Computer Science Lecture Hall (1F SW, Tier 2)
# ==============================================================================

static func _build_lecture_hall_1142(
	buckets: InteriorKitScript.SurfaceBucketSet,
	props: Node3D,
	colliders: Node3D
) -> void:
	# Shares Data Center's 0.45m south wall (Z in [-28.00, -27.55]) cleanly via omit_faces=["east","north"]
	var hall_aabb: AABB = AABB(Vector3(-10.5, 0.0, -27.55), Vector3(22.5, 4.84, 13.55))
	var hall_mats: Dictionary = {
		"wall": MaterialLibraryScript.get_oak_wood(&"maple_lane"),
		"south_wall": MaterialLibraryScript.get_brick_indoor_dry(&"default"),
		"floor": MaterialLibraryScript.get_terrazzo_floor(&"dark"),
		"ceiling": MaterialLibraryScript.get_acoustic_ceiling(&"coffered"),
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		colliders,
		"LectureHall1142",
		hall_aabb,
		hall_mats,
		[],
		{
			"wall_thickness": WALL_THICKNESS,
			"slab_thickness": SLAB_THICKNESS,
			"omit_faces": ["east", "north"],
		}
	)

	var st_floor: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_terrazzo_floor(&"default")
	)
	var st_maple: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"maple_lane")
	)
	var st_slate: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_epoxy_shop_floor(&"default")
	)
	var st_steel: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_screen: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(0.86, 0.94, 1.0), 1.5)
	)

	# 1. Instructor Podium + CS-25200 Chalkboard + Dual Projection Screens at East Stage
	InteriorKitScript.add_solid_aabb(
		st_maple,
		Vector3(8.88, 0.0, -21.62),
		Vector3(9.72, 1.10, -19.93),
		1.0,
		0.78,
		0.97
	)
	InteriorKitScript.add_solid_aabb(
		st_slate,
		Vector3(8.84, 1.10, -21.66),
		Vector3(9.76, 1.15, -19.89)
	)
	InteriorKitScript.add_solid_aabb(
		st_steel,
		Vector3(9.10, 1.15, -21.25),
		Vector3(9.26, 1.42, -20.30)
	)
	InteriorKitScript.add_static_aabb_collider(
		colliders,
		"Lecture1142_Podium",
		Vector3(8.84, 0.0, -21.66),
		Vector3(9.76, 1.15, -19.89)
	)

	# CS-25200 Systems Programming slate chalkboard + maple frame on central East wall
	InteriorKitScript.add_solid_aabb(
		st_maple,
		Vector3(11.68, 1.04, -22.88),
		Vector3(11.77, 2.38, -18.67)
	)
	InteriorKitScript.add_solid_aabb(
		st_slate,
		Vector3(11.65, 1.12, -22.78),
		Vector3(11.69, 2.30, -18.77)
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(11.58, 1.06, -22.78),
		Vector3(11.68, 1.10, -18.77)
	)

	# CS-25200 chalk-white process-pipe / fork-exec lecture diagram (proud 0.008m west at X = 11.642)
	var st_chalk: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WALLS_PLASTER,
		MaterialLibraryScript.get_plaster_wall(&"default")
	)
	# Course header bar across top of slate chalkboard
	InteriorKitScript.add_solid_aabb(
		st_chalk,
		Vector3(11.642, 2.10, -22.42),
		Vector3(11.656, 2.16, -19.12),
		1.0,
		0.95,
		1.0
	)
	# 4 Systems Programming fork() / pipe(fd) / dup2() / execvp() process blocks
	var chalk_blocks: Array[AABB] = [
		AABB(Vector3(11.642, 1.54, -22.36), Vector3(0.014, 0.36, 0.68)),
		AABB(Vector3(11.642, 1.74, -21.18), Vector3(0.014, 0.24, 0.72)),
		AABB(Vector3(11.642, 1.52, -20.06), Vector3(0.014, 0.36, 0.82)),
		AABB(Vector3(11.642, 1.30, -21.18), Vector3(0.014, 0.24, 0.72)),
	]
	for cb: AABB in chalk_blocks:
		InteriorKitScript.add_solid_aabb(
			st_chalk,
			cb.position,
			cb.position + cb.size,
			1.0,
			0.94,
			1.0
		)
	# Connecting pipe / fd conduit bars stepped 2mm east of block front faces (zero coplanarity)
	var chalk_pipes: Array[AABB] = [
		AABB(Vector3(11.644, 1.82, -21.68), Vector3(0.012, 0.04, 0.50)),
		AABB(Vector3(11.644, 1.40, -21.68), Vector3(0.012, 0.04, 0.50)),
		AABB(Vector3(11.644, 1.80, -20.46), Vector3(0.012, 0.04, 0.40)),
		AABB(Vector3(11.644, 1.40, -20.46), Vector3(0.012, 0.04, 0.82)),
	]
	for cp: AABB in chalk_pipes:
		InteriorKitScript.add_solid_aabb(
			st_chalk,
			cp.position,
			cp.position + cp.size,
			1.0,
			0.92,
			0.99
		)

	# Dual wide illuminated projection screens above the chalkboard
	for sz_c: float in [-22.18, -19.37]:
		InteriorKitScript.add_solid_aabb(
			st_steel,
			Vector3(11.66, 2.50, sz_c - 1.18),
			Vector3(11.76, 3.84, sz_c + 1.18)
		)
		InteriorKitScript.add_solid_aabb(
			st_screen,
			Vector3(11.63, 2.56, sz_c - 1.12),
			Vector3(11.67, 3.78, sz_c + 1.12)
		)

	# 2. Smooth Walkable Side Aisle Ramps (North & South, X = +6.00 -> -4.00, Y = 0.00 -> +2.00m, 11.31 deg)
	_build_lecture_side_ramp(
		buckets,
		colliders,
		"Lecture1142_NorthRamp",
		-27.55,
		-24.29,
		-24.19
	)
	_build_lecture_side_ramp(
		buckets,
		colliders,
		"Lecture1142_SouthRamp",
		-17.26,
		-14.00,
		-17.36
	)

	# 3. Rear Cross-Aisle Platform (X in [-10.50, -4.00], Z in [-27.55, -14.00], Y = +2.00m)
	InteriorKitScript.add_solid_aabb(
		st_floor,
		Vector3(-10.50, 0.0, -27.55),
		Vector3(-4.00, 2.00, -14.00),
		1.0,
		0.84,
		0.98
	)
	InteriorKitScript.add_static_aabb_collider(
		colliders,
		"Lecture1142_RearCrossAisle",
		Vector3(-10.50, 0.0, -27.55),
		Vector3(-4.00, 2.00, -14.00)
	)

	# 4. 5 Raked Stepped Central Tiers + Curved Maple Desks + 65 Auditorium Seats
	var bowl_z_lo: float = -24.09
	var bowl_z_hi: float = -17.46
	var bowl_z_mid: float = 0.5 * (bowl_z_lo + bowl_z_hi)
	var seat_xforms: Array[Transform3D] = []
	var seats_per_tier: int = 13

	for t_idx: int in range(5):
		var x_hi: float = 6.00 - float(t_idx) * 2.00
		var x_lo: float = x_hi - 2.00
		var y_tier: float = 0.40 * float(t_idx + 1)

		InteriorKitScript.add_solid_aabb(
			st_floor,
			Vector3(x_lo, 0.0, bowl_z_lo),
			Vector3(x_hi, y_tier, bowl_z_hi),
			1.0,
			0.82,
			0.97
		)
		InteriorKitScript.add_static_aabb_collider(
			colliders,
			"Lecture1142_Tier_%d" % t_idx,
			Vector3(x_lo, 0.0, bowl_z_lo),
			Vector3(x_hi, y_tier, bowl_z_hi)
		)

		# 5-chord gently curved continuous blonde-maple lecture desk along front of tier
		var desk_z0: float = -23.82
		var desk_z1: float = -17.73
		var chord_count: int = 5
		for c_i: int in range(chord_count):
			var u0: float = float(c_i) / float(chord_count)
			var u1: float = float(c_i + 1) / float(chord_count)
			var z_a: float = lerpf(desk_z0, desk_z1, u0)
			var z_b: float = lerpf(desk_z0, desk_z1, u1)
			var zn_a: float = (z_a - bowl_z_mid) / 3.10
			var zn_b: float = (z_b - bowl_z_mid) / 3.10
			var bow_a: float = 0.20 * maxf(0.0, 1.0 - zn_a * zn_a)
			var bow_b: float = 0.20 * maxf(0.0, 1.0 - zn_b * zn_b)
			var p_a: Vector3 = Vector3(x_hi - 0.46 + bow_a, y_tier + 0.74, z_a)
			var p_b: Vector3 = Vector3(x_hi - 0.46 + bow_b, y_tier + 0.74, z_b)
			InteriorKitScript._add_sloped_beam(st_maple, p_a, p_b, Vector3.UP, 0.42, 0.045, 0.88, 0.99)

			var p_mod_a: Vector3 = Vector3(p_a.x + 0.16, y_tier + 0.46, z_a)
			var p_mod_b: Vector3 = Vector3(p_b.x + 0.16, y_tier + 0.46, z_b)
			InteriorKitScript._add_sloped_beam(st_steel, p_mod_a, p_mod_b, Vector3.UP, 0.03, 0.50, 0.76, 0.92)

			var p_mid: Vector3 = 0.5 * (p_a + p_b)
			InteriorKitScript.add_solid_aabb(
				st_steel,
				Vector3(p_mid.x - 0.03, y_tier, p_mid.z - 0.03),
				Vector3(p_mid.x + 0.03, y_tier + 0.72, p_mid.z + 0.03)
			)

		# 13 upholstered lecture seats behind the curved desk, fanned gently toward the podium
		for s_i: int in range(seats_per_tier):
			var su: float = float(s_i) / float(seats_per_tier - 1)
			var sz: float = lerpf(-23.68, -17.87, su)
			var zn: float = (sz - bowl_z_mid) / 3.10
			var bow_s: float = 0.20 * maxf(0.0, 1.0 - zn * zn)
			var sx: float = x_hi - 1.02 + bow_s
			var fwd_to_stage: Vector3 = Vector3(11.4 - sx, 0.0, (bowl_z_mid - sz) * 0.28).normalized()
			var right_s: Vector3 = Vector3.UP.cross(fwd_to_stage).normalized()
			var seat_basis: Basis = Basis(right_s, Vector3.UP, fwd_to_stage)
			seat_xforms.append(Transform3D(seat_basis, Vector3(sx, y_tier, sz)))

	InteriorKitScript.spawn_prop_multimesh(
		props,
		"LectureHall1142Seats",
		&"auditorium_seat",
		seat_xforms,
		null,
		false
	)


static func _build_lecture_side_ramp(
	buckets: InteriorKitScript.SurfaceBucketSet,
	colliders: Node3D,
	ramp_name: String,
	z_lo: float,
	z_hi: float,
	guard_z_center: float
) -> void:
	var st_ramp: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_terrazzo_floor(&"default")
	)
	var st_maple: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"maple_lane")
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)

	var x_east: float = 6.00
	var x_west: float = -4.00
	var y_east: float = 0.00
	var y_west: float = 2.00
	var ramp_w: float = z_hi - z_lo
	var z_mid: float = 0.5 * (z_lo + z_hi)
	var vc_ramp: Color = ArchPrimitivesScript.encode_vcolor(0.95, 0.02, 0.0, 0.0)

	# Sloped +Y walkable terrazzo ramp deck
	var slope_n: Vector3 = Vector3(2.00, 10.00, 0.0).normalized()
	InteriorKitScript.emit_quad_facing(
		st_ramp,
		Vector3(x_west, y_west, z_lo),
		Vector3(x_east, y_east, z_lo),
		Vector3(x_east, y_east, z_hi),
		Vector3(x_west, y_west, z_hi),
		slope_n,
		1.0,
		vc_ramp
	)
	InteriorKitScript.add_static_convex_ramp_collider(
		colliders,
		"%s_WalkDeck" % ramp_name,
		Vector3(x_east, y_east, z_mid),
		Vector3.LEFT,
		ramp_w,
		10.00,
		2.00,
		0.32
	)

	# Smooth sloped cheek guardwall + bronze top handrail sealing the 0.20m divider zone
	InteriorKitScript.add_solid_aabb(
		st_maple,
		Vector3(x_east - 0.16, 0.0, guard_z_center - 0.108),
		Vector3(x_east, 0.88, guard_z_center + 0.108),
		1.0,
		0.78,
		0.95
	)
	var p_guard_e: Vector3 = Vector3(x_east - 0.08, y_east + 0.44, guard_z_center)
	var p_guard_w: Vector3 = Vector3(x_west - 0.08, y_west + 0.44, guard_z_center)
	InteriorKitScript._add_sloped_beam(st_maple, p_guard_e, p_guard_w, Vector3.UP, 0.22, 0.92, 0.78, 0.95)
	InteriorKitScript._add_sloped_beam(
		st_bronze,
		Vector3(x_east - 0.08, y_east + 0.94, guard_z_center),
		Vector3(x_west - 0.08, y_west + 0.94, guard_z_center),
		Vector3.UP,
		0.24,
		0.06,
		0.90,
		0.99
	)
	InteriorKitScript.add_static_convex_ramp_collider(
		colliders,
		"%s_CheekGuard" % ramp_name,
		Vector3(x_east, y_east + 0.96, guard_z_center),
		Vector3.LEFT,
		0.20,
		10.00,
		2.00,
		0.96
	)


# ==============================================================================
# 8. Commons Study Seating, Troffer Grids & Shadowless Lighting (Tier 2)
# ==============================================================================

static func _build_commons_study_seating(props: Node3D, colliders: Node3D) -> void:
	var table_xforms: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(30.8, 0.0, -18.8)),
		Transform3D(Basis.IDENTITY, Vector3(29.8, 0.0, -31.2)),
		Transform3D(BASIS_FACE_EAST, Vector3(15.2, 5.20, -21.0)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props,
		"CommonsReadingTables",
		&"oak_reading_table",
		table_xforms,
		colliders,
		true
	)

	var chair_xforms: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY.rotated(Vector3.UP, deg_to_rad(155.0)), Vector3(29.8, 0.0, -15.8)),
		Transform3D(Basis.IDENTITY.rotated(Vector3.UP, deg_to_rad(-155.0)), Vector3(31.8, 0.0, -15.8)),
		Transform3D(BASIS_FACE_EAST, Vector3(16.6, 5.20, -16.8)),
		Transform3D(BASIS_FACE_EAST, Vector3(16.6, 5.20, -18.2)),
		Transform3D(BASIS_FACE_WEST, Vector3(31.8, 5.20, -36.4)),
		Transform3D(BASIS_FACE_WEST, Vector3(31.8, 5.20, -39.2)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props,
		"CommonsLoungeChairs",
		&"lounge_armchair",
		chair_xforms,
		colliders,
		true
	)


static func _build_tier2_troffers_and_lights(
	buckets: InteriorKitScript.SurfaceBucketSet,
	lights: Node3D
) -> void:
	# Emissive HDR ceiling troffer grids (merged into StaticMeshes -> 0 Light3D cost)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(13.2, -40.2, 19.6, 25.0),
		10.19,
		3,
		4,
		Vector2(1.24, 0.62),
		true,
		2.1
	)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(12.6, -33.2, 5.4, 18.2),
		4.83,
		1,
		4,
		Vector2(1.10, 0.55),
		true,
		1.9
	)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-9.2, -40.5, 19.8, 11.5),
		4.83,
		3,
		2,
		Vector2(1.20, 0.58),
		false,
		2.2
	)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-9.2, -26.8, 19.8, 12.0),
		4.83,
		3,
		2,
		Vector2(1.20, 0.58),
		true,
		2.0
	)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(2.8, -39.6, 8.4, 9.2),
		9.19,
		2,
		2,
		Vector2(1.12, 0.56),
		false,
		2.0
	)

	# 6 shadowless distance-faded (24.0 / 8.0) architectural lights (6 + 5 interactables = 11 <= 12)
	InteriorKitScript.add_interior_light(
		lights,
		"Light_CommonsLower",
		Vector3(25.2, 4.3, -24.8),
		Color(1.0, 0.93, 0.82),
		1.45,
		18.0
	)
	InteriorKitScript.add_interior_spot_light(
		lights,
		"Spot_EchoSpiralSculpture",
		Vector3(27.6, 9.85, -25.0),
		Vector3(27.6, 5.10, -25.0),
		Color(1.0, 0.86, 0.62),
		2.00,
		16.5,
		46.0
	)
	InteriorKitScript.add_interior_light(
		lights,
		"Light_PortCafe",
		Vector3(29.2, 3.15, -37.6),
		Color(1.0, 0.88, 0.70),
		1.25,
		12.5
	)
	InteriorKitScript.add_interior_light(
		lights,
		"Light_LivingLabColdAisle",
		Vector3(1.0, 3.85, -34.75),
		Color(0.72, 0.92, 1.0),
		1.35,
		16.5
	)
	InteriorKitScript.add_interior_light(
		lights,
		"Light_LectureHall1142",
		Vector3(2.2, 4.30, -20.78),
		Color(1.0, 0.94, 0.84),
		1.40,
		17.5
	)
	InteriorKitScript.add_interior_light(
		lights,
		"Light_VanceVault3102",
		Vector3(7.0, 8.55, -35.0),
		Color(0.90, 0.95, 1.0),
		1.25,
		12.0
	)


# ==============================================================================
# 9. Internal Geometry, Socket & Light Normalization Helpers
# ==============================================================================

static func _add_glazed_window_along_z(
	buckets: InteriorKitScript.SurfaceBucketSet,
	colliders: Node3D,
	win_name: String,
	x_center: float,
	z_center: float,
	y_bottom: float,
	width_z: float,
	height_y: float,
	wall_t: float,
	mullion_divisions: int
) -> void:
	var st_metal: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var st_glass: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_glass_atrium(false)
	)

	var z0: float = z_center - width_z * 0.5
	var z1: float = z_center + width_z * 0.5
	var y1: float = y_bottom + height_y
	var frame_t: float = 0.055
	var frame_d: float = minf(wall_t * 0.58, 0.26)

	# Perimeter anodized storefront frame
	InteriorKitScript.add_solid_aabb(
		st_metal,
		Vector3(x_center - frame_d * 0.5, y_bottom, z0),
		Vector3(x_center + frame_d * 0.5, y_bottom + frame_t, z1)
	)
	InteriorKitScript.add_solid_aabb(
		st_metal,
		Vector3(x_center - frame_d * 0.5, y1 - frame_t, z0),
		Vector3(x_center + frame_d * 0.5, y1, z1)
	)
	InteriorKitScript.add_solid_aabb(
		st_metal,
		Vector3(x_center - frame_d * 0.5, y_bottom, z0),
		Vector3(x_center + frame_d * 0.5, y1, z0 + frame_t)
	)
	InteriorKitScript.add_solid_aabb(
		st_metal,
		Vector3(x_center - frame_d * 0.5, y_bottom, z1 - frame_t),
		Vector3(x_center + frame_d * 0.5, y1, z1)
	)

	# Intermediate vertical mullions
	var divs: int = maxi(mullion_divisions, 1)
	for m_i: int in range(1, divs):
		var mz: float = lerpf(z0, z1, float(m_i) / float(divs))
		InteriorKitScript.add_solid_aabb(
			st_metal,
			Vector3(x_center - frame_d * 0.45, y_bottom + frame_t, mz - 0.025),
			Vector3(x_center + frame_d * 0.45, y1 - frame_t, mz + 0.025)
		)

	# Glazed pane + sealed static collider
	InteriorKitScript.add_solid_aabb(
		st_glass,
		Vector3(x_center - 0.016, y_bottom + frame_t, z0 + frame_t),
		Vector3(x_center + 0.016, y1 - frame_t, z1 - frame_t)
	)
	InteriorKitScript.add_static_aabb_collider(
		colliders,
		"%s_GlassBlocker" % win_name,
		Vector3(x_center - wall_t * 0.42, y_bottom, z0),
		Vector3(x_center + wall_t * 0.42, y1, z1)
	)


static func _create_child_group(parent: Node3D, group_name: String) -> Node3D:
	var n: Node3D = Node3D.new()
	n.name = group_name
	parent.add_child(n)
	return n


static func _get_or_create_group_node(parent: Node3D, group_name: String) -> Node3D:
	var existing: Node = parent.get_node_or_null(NodePath(group_name))
	if is_instance_valid(existing) and existing is Node3D:
		return existing as Node3D
	return _create_child_group(parent, group_name)


static func _ensure_marker(
	sockets_parent: Node3D,
	socket_id: StringName,
	xf: Transform3D
) -> Marker3D:
	if not is_instance_valid(sockets_parent) or not (sockets_parent is Node3D):
		return null
	var s_name: String = String(socket_id)
	var existing: Node = sockets_parent.get_node_or_null(NodePath(s_name))
	if is_instance_valid(existing) and existing is Marker3D:
		var reused: Marker3D = existing as Marker3D
		reused.transform = xf
		return reused
	var m: Marker3D = Marker3D.new()
	m.name = s_name
	m.transform = xf
	sockets_parent.add_child(m)
	return m


static func _find_socket(sockets_parent: Node3D, socket_id: StringName) -> Marker3D:
	if not is_instance_valid(sockets_parent) or not (sockets_parent is Node3D):
		return null
	var node: Node = sockets_parent.get_node_or_null(NodePath(String(socket_id)))
	if is_instance_valid(node) and node is Marker3D:
		return node as Marker3D
	return null


static func _mount_node_at_socket(
	instance: Node3D,
	socket: Marker3D,
	parent: Node3D,
	fallback_xf: Transform3D
) -> void:
	if not is_instance_valid(instance) or not (instance is Node3D):
		return
	if is_instance_valid(parent) and parent is Node3D and instance.get_parent() == null:
		parent.add_child(instance)
	if is_instance_valid(socket) and socket is Marker3D:
		if instance.is_inside_tree() and socket.is_inside_tree():
			instance.global_transform = socket.global_transform
		else:
			var p_node: Node = instance.get_parent()
			var s_parent: Node = socket.get_parent()
			if (
				is_instance_valid(p_node)
				and p_node is Node3D
				and is_instance_valid(s_parent)
				and s_parent is Node3D
				and p_node != s_parent
			):
				var p_xf: Transform3D = InteriorKitScript._compute_offtree_transform(p_node as Node3D)
				var s_xf: Transform3D = InteriorKitScript._compute_offtree_transform(socket)
				instance.transform = p_xf.affine_inverse() * s_xf
			else:
				instance.transform = socket.transform
	else:
		instance.transform = fallback_xf


static func _normalize_lights_recursive(root: Node) -> void:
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
