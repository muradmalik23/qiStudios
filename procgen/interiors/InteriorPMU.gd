class_name InteriorPMU
extends RefCounted
## Squad 2G walkable interior for Purdue Memorial Union (PMU · 1924 Pond & Pond Collegiate Gothic).
## Supports 3-tier streaming (Tier 0 shell, Tier 1 Great Hall + Campus Scale Model, Tier 2 full
## multi-wing layout: 1869 Tap / Sagamore Oak Lounge, West Grand Stair Atrium, Stewart Concourse
## Tunnel, Union Rack & Roll 8-lane Bowling Alley, and PMU Tower Spire 3F Sable 99.9 FM Mezzanine).

const InteriorKitScript = preload("res://procgen/InteriorKit.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")

const BOILERKEY_DOOR_SCENE_PATH: String = "res://entities/interactables/BoilerKeyDoor.tscn"
const BUILDING_ID: StringName = &"pmu"
const DISPLAY_NAME: String = "PMU · Purdue Memorial Union"
const CANONICAL_WORLD_POS: Vector3 = Vector3(205.0, 0.0, 235.0)
const CANONICAL_YAW_DEG: float = 0.0
const INTERIOR_BOUNDS_LOCAL: AABB = AABB(Vector3(-26.5, -5.0, -20.8), Vector3(50.5, 18.8, 41.6))

const WALL_T: float = 0.45
const SLAB_T: float = 0.35

const PORTAL_SOUTH_ID: StringName = &"Portal_South_StateSt"
const PORTAL_NORTH_ID: StringName = &"Portal_North_Campus"
const PORTAL_WEST_ID: StringName = &"Portal_West_StewartLink"

const SOCKET_DOOR_STEWART: StringName = &"Socket_Door_PMU_StewartTunnel"
const SOCKET_DOOR_SPIRE: StringName = &"Socket_Door_PMU_TowerSpire"
const SOCKET_SCALE_MODEL: StringName = &"Socket_PMU_CampusScaleModel"
const SOCKET_SABLE_CONSOLE: StringName = &"Socket_SableBroadcastConsole"

const GREAT_HALL_PIER_ZS: Array[float] = [-16.20, -10.80, -5.40, 0.00, 5.40, 10.80, 16.20]
const GREAT_HALL_BAY_ZS: Array[float] = [-13.50, -8.10, -2.70, 2.70, 8.10, 13.50]

static var _resource_cache: Dictionary = {}


# ==============================================================================
# 1. Public Static Interface & Metadata
# ==============================================================================

static func clear_cache() -> void:
	_resource_cache.clear()


static func get_portal_specs() -> Array[Dictionary]:
	var south_local: Vector3 = Vector3(0.0, 0.0, 19.225)
	var north_local: Vector3 = Vector3(0.0, 0.0, -19.225)
	var west_local: Vector3 = Vector3(-25.025, -4.50, -8.40)

	var specs: Array[Dictionary] = [
		{
			"portal_id": PORTAL_SOUTH_ID,
			"id": PORTAL_SOUTH_ID,
			"name": String(PORTAL_SOUTH_ID),
			"socket_name": PORTAL_SOUTH_ID,
			"local_pos": south_local,
			"position": south_local,
			"world_pos": CANONICAL_WORLD_POS + south_local,
			"local_normal": Vector3(0.0, 0.0, 1.0),
			"outward_normal": Vector3(0.0, 0.0, 1.0),
			"normal": Vector3(0.0, 0.0, 1.0),
			"inward_normal": Vector3(0.0, 0.0, -1.0),
			"width": 4.00,
			"height": 3.80,
			"size": Vector2(4.00, 3.80),
			"floor_y": 0.0,
			"is_underground": false,
			"boilerkey_door": false,
			"door_socket": &"",
		},
		{
			"portal_id": PORTAL_NORTH_ID,
			"id": PORTAL_NORTH_ID,
			"name": String(PORTAL_NORTH_ID),
			"socket_name": PORTAL_NORTH_ID,
			"local_pos": north_local,
			"position": north_local,
			"world_pos": CANONICAL_WORLD_POS + north_local,
			"local_normal": Vector3(0.0, 0.0, -1.0),
			"outward_normal": Vector3(0.0, 0.0, -1.0),
			"normal": Vector3(0.0, 0.0, -1.0),
			"inward_normal": Vector3(0.0, 0.0, 1.0),
			"width": 3.60,
			"height": 3.40,
			"size": Vector2(3.60, 3.40),
			"floor_y": 0.0,
			"is_underground": false,
			"boilerkey_door": false,
			"door_socket": &"",
		},
		{
			"portal_id": PORTAL_WEST_ID,
			"id": PORTAL_WEST_ID,
			"name": String(PORTAL_WEST_ID),
			"socket_name": PORTAL_WEST_ID,
			"local_pos": west_local,
			"position": west_local,
			"world_pos": CANONICAL_WORLD_POS + west_local,
			"local_normal": Vector3(-1.0, 0.0, 0.0),
			"outward_normal": Vector3(-1.0, 0.0, 0.0),
			"normal": Vector3(-1.0, 0.0, 0.0),
			"inward_normal": Vector3(1.0, 0.0, 0.0),
			"width": 3.60,
			"height": 3.40,
			"size": Vector2(3.60, 3.40),
			"floor_y": -4.50,
			"is_underground": true,
			"boilerkey_door": true,
			"door_socket": SOCKET_DOOR_STEWART,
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
		"has_basement": true,
		"portals": get_portal_specs(),
	}


static func build(tier: int = 2, mode: StringName = &"standalone") -> Node3D:
	return build_interior(tier, mode)


static func build_interior(tier: int = 2, mode: StringName = &"standalone") -> Node3D:
	var safe_tier: int = clampi(tier, 0, 2)

	var root: Node3D = Node3D.new()
	root.name = "Interior_PMU"
	root.position = Vector3.ZERO

	var portals: Array[Dictionary] = get_portal_specs()
	root.set_meta(&"building_id", BUILDING_ID)
	root.set_meta(&"display_name", DISPLAY_NAME)
	root.set_meta(&"tier", safe_tier)
	root.set_meta(&"mode", mode)
	root.set_meta(&"canonical_world_pos", CANONICAL_WORLD_POS)
	root.set_meta(&"canonical_yaw_deg", CANONICAL_YAW_DEG)
	root.set_meta(&"interior_bounds_local", INTERIOR_BOUNDS_LOCAL)
	root.set_meta(&"has_basement", true)
	root.set_meta(&"portal_specs", portals)

	var arch_root: Node3D = Node3D.new()
	arch_root.name = "Architecture"
	root.add_child(arch_root)

	var col_root: Node3D = Node3D.new()
	col_root.name = "Colliders"
	root.add_child(col_root)

	var props_root: Node3D = Node3D.new()
	props_root.name = "Props"
	root.add_child(props_root)

	var lights_root: Node3D = Node3D.new()
	lights_root.name = "Lights"
	root.add_child(lights_root)

	var sockets_root: Node3D = Node3D.new()
	sockets_root.name = "Sockets"
	root.add_child(sockets_root)

	var interactables_root: Node3D = Node3D.new()
	interactables_root.name = "Interactables"
	root.add_child(interactables_root)

	var buckets: InteriorKitScript.SurfaceBucketSet = InteriorKitScript.create_bucket_set()

	if safe_tier == 0:
		_build_tier0_portal_shell(buckets, col_root, sockets_root)
		_ensure_all_canonical_sockets(sockets_root)
		buckets.commit_to_single_multimaterial_mesh(arch_root, "PMU_Tier0_Shell")
		InteriorKitScript.sanitize_interior_hierarchy(root)
		return root

	# Tier 1 & Tier 2: Full 1924 Collegiate Gothic Great Hall + Scale Model + 3 Portals
	_build_great_hall(buckets, col_root, sockets_root, safe_tier >= 2)
	_build_memorial_floor_cross(buckets)
	_build_campus_scale_model_vitrine(buckets, col_root, sockets_root)

	if safe_tier == 1:
		_build_tier1_west_portal_vestibule(buckets, col_root, sockets_root)
	else:
		_build_sagamore_oak_lounge(buckets, col_root, props_root)
		_build_west_stair_and_basement_wings(buckets, col_root, props_root, sockets_root)
		_build_tower_spire_stair_and_mezzanine(buckets, col_root, sockets_root)

	_build_portal_and_doorway_floor_bridges(buckets, col_root, safe_tier >= 2)
	_ensure_all_canonical_sockets(sockets_root)

	# ReflectionProbe in Tier 1 & Tier 2; Light3D nodes strictly in Tier 2 ONLY!
	InteriorKitScript.add_interior_reflection_probe(
		lights_root,
		"PMU_ReflectionProbe",
		Vector3(0.0, 4.20, 0.0),
		Vector3(50.0, 18.4, 41.0),
		Color(0.30, 0.25, 0.20, 1.0),
		0.72
	)

	if safe_tier >= 2:
		_build_tier2_lighting(lights_root)

	buckets.commit_buckets(arch_root, "PMU")
	InteriorKitScript.sanitize_interior_hierarchy(root)
	return root


static func mount_interactables(interior_root: Node3D) -> Array[Node3D]:
	var mounted: Array[Node3D] = []
	if not is_instance_valid(interior_root) or not (interior_root is Node3D):
		return mounted

	var sockets_node: Node = interior_root.get_node_or_null("Sockets")
	var sockets_root: Node3D = null
	if is_instance_valid(sockets_node) and sockets_node is Node3D:
		sockets_root = sockets_node as Node3D
	else:
		sockets_root = Node3D.new()
		sockets_root.name = "Sockets"
		interior_root.add_child(sockets_root)
		_ensure_all_canonical_sockets(sockets_root)

	var interact_node: Node = interior_root.get_node_or_null("Interactables")
	var interactables_parent: Node3D = null
	if is_instance_valid(interact_node) and interact_node is Node3D:
		interactables_parent = interact_node as Node3D
	else:
		interactables_parent = Node3D.new()
		interactables_parent.name = "Interactables"
		interior_root.add_child(interactables_parent)

	var door_scene: PackedScene = _get_boilerkey_door_scene()
	if door_scene == null:
		InteriorKitScript.sanitize_interior_hierarchy(interior_root)
		return mounted

	var door_configs: Array[Dictionary] = [
		{
			"socket": SOCKET_DOOR_STEWART,
			"node_name": "Door_PMU_StewartTunnel",
			"door_id": &"DOOR_PMU_STEWART_TUNNEL",
			"door_label": "PMU · Stewart Concourse Tunnel",
		},
		{
			"socket": SOCKET_DOOR_SPIRE,
			"node_name": "Door_PMU_TowerSpire",
			"door_id": &"DOOR_PMU_TOWER_SPIRE",
			"door_label": "PMU · Sable 99.9 FM Spire Bulkhead",
		},
	]

	for cfg: Dictionary in door_configs:
		var socket_id: StringName = cfg["socket"] as StringName
		var door_node_name: String = str(cfg["node_name"])
		var door_id_val: StringName = cfg["door_id"] as StringName
		var door_label_val: String = str(cfg["door_label"])

		var marker_raw: Node = sockets_root.get_node_or_null(NodePath(String(socket_id)))
		var marker: Marker3D = null
		if is_instance_valid(marker_raw) and marker_raw is Marker3D:
			marker = marker_raw as Marker3D
		if marker == null:
			continue

		var existing_raw: Node = interactables_parent.get_node_or_null(NodePath(door_node_name))
		var door_inst: Node3D = null
		if is_instance_valid(existing_raw) and existing_raw is Node3D:
			door_inst = existing_raw as Node3D
		else:
			var inst_var: Node = door_scene.instantiate()
			if is_instance_valid(inst_var) and inst_var is Node3D:
				door_inst = inst_var as Node3D
			elif is_instance_valid(inst_var):
				inst_var.free()

		if door_inst == null:
			continue

		door_inst.name = door_node_name
		door_inst.set(&"is_tunnel_hatch", false)
		door_inst.set(&"door_id", door_id_val)
		door_inst.set(&"door_label", door_label_val)

		InteriorKitScript.mount_boilerkey_door(door_inst, marker, interactables_parent)
		_enforce_door_light_budget(door_inst)
		mounted.append(door_inst)

	InteriorKitScript.sanitize_interior_hierarchy(interior_root)
	return mounted


# ==============================================================================
# 2. Cached Dry Indoor Materials & Socket Helpers
# ==============================================================================

static func _get_boilerkey_door_scene() -> PackedScene:
	var key: StringName = &"scene:boilerkey_door"
	if _resource_cache.has(key):
		var cached_var: Variant = _resource_cache[key]
		if cached_var is PackedScene:
			return cached_var as PackedScene

	if not ResourceLoader.exists(BOILERKEY_DOOR_SCENE_PATH):
		return null
	var loaded: Resource = ResourceLoader.load(BOILERKEY_DOOR_SCENE_PATH)
	if loaded is PackedScene:
		var ps: PackedScene = loaded as PackedScene
		_resource_cache[key] = ps
		return ps
	return null


static func _get_scale_model_lawn_material() -> StandardMaterial3D:
	var key: StringName = &"mat:scale_model_mall_lawn_dry"
	if _resource_cache.has(key):
		var cached_var: Variant = _resource_cache[key]
		if cached_var is StandardMaterial3D:
			return cached_var as StandardMaterial3D

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.21, 0.37, 0.22, 1.0)
	mat.roughness = 0.88
	mat.metallic = 0.0
	mat.metallic_specular = 0.20
	mat.vertex_color_use_as_albedo = false
	mat.vertex_color_is_srgb = false
	mat.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
	mat.specular_mode = BaseMaterial3D.SPECULAR_SCHLICK_GGX
	_resource_cache[key] = mat
	return mat


static func _make_portal_basis(inward_normal: Vector3) -> Basis:
	var n_horiz: Vector3 = Vector3(inward_normal.x, 0.0, inward_normal.z)
	if n_horiz.length_squared() <= 1e-6:
		n_horiz = Vector3.BACK
	n_horiz = n_horiz.normalized()
	var right: Vector3 = Vector3.UP.cross(n_horiz).normalized()
	return Basis(right, Vector3.UP, n_horiz)


static func _ensure_socket(
	sockets_root: Node3D,
	socket_id: StringName,
	xform: Transform3D
) -> Marker3D:
	if not is_instance_valid(sockets_root) or not (sockets_root is Node3D):
		return null
	var s_name: String = String(socket_id)
	var existing: Node = sockets_root.get_node_or_null(NodePath(s_name))
	if is_instance_valid(existing) and existing is Marker3D:
		var existing_marker: Marker3D = existing as Marker3D
		existing_marker.transform = xform
		return existing_marker

	var marker: Marker3D = Marker3D.new()
	marker.name = s_name
	marker.transform = xform
	sockets_root.add_child(marker)
	return marker


static func _ensure_all_canonical_sockets(sockets_root: Node3D) -> void:
	if not is_instance_valid(sockets_root) or not (sockets_root is Node3D):
		return

	var south_xf: Transform3D = Transform3D(
		_make_portal_basis(Vector3.FORWARD),
		Vector3(0.0, 0.0, 19.225)
	)
	var north_xf: Transform3D = Transform3D(
		_make_portal_basis(Vector3.BACK),
		Vector3(0.0, 0.0, -19.225)
	)
	var west_xf: Transform3D = Transform3D(
		_make_portal_basis(Vector3.RIGHT),
		Vector3(-25.025, -4.50, -8.40)
	)
	var spire_xf: Transform3D = Transform3D(
		_make_portal_basis(Vector3.BACK),
		Vector3(10.35, 9.00, -18.825)
	)
	var model_xf: Transform3D = Transform3D(Basis.IDENTITY, Vector3(0.0, 0.90, 4.50))
	var sable_xf: Transform3D = Transform3D(Basis.IDENTITY, Vector3(10.35, 9.00, -9.50))

	_ensure_socket(sockets_root, PORTAL_SOUTH_ID, south_xf)
	_ensure_socket(sockets_root, PORTAL_NORTH_ID, north_xf)
	_ensure_socket(sockets_root, PORTAL_WEST_ID, west_xf)
	_ensure_socket(sockets_root, SOCKET_DOOR_STEWART, west_xf)
	_ensure_socket(sockets_root, SOCKET_DOOR_SPIRE, spire_xf)
	_ensure_socket(sockets_root, SOCKET_SCALE_MODEL, model_xf)
	_ensure_socket(sockets_root, SOCKET_SABLE_CONSOLE, sable_xf)


static func _enforce_door_light_budget(door_node: Node) -> void:
	if not is_instance_valid(door_node):
		return
	var stack: Array[Node] = [door_node]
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


# ==============================================================================
# 3. Tier 0 Shell & Tier 1 West Portal Vestibule
# ==============================================================================

static func _build_tier0_portal_shell(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	sockets_root: Node3D
) -> void:
	var gh_mats: Dictionary = {
		"wall": MaterialLibraryScript.get_brick_indoor_dry(&"default"),
		"floor": MaterialLibraryScript.get_terrazzo_floor(&"default"),
		"ceiling": MaterialLibraryScript.get_oak_wood(&"walnut"),
		"reveal": MaterialLibraryScript.get_limestone_indoor_dry(&"trim"),
		"baseboard": MaterialLibraryScript.get_limestone_indoor_dry(&"trim"),
	}
	var gh_openings: Array[Dictionary] = [
		{
			"wall": "south",
			"center": 0.0,
			"sill_y": 0.0,
			"width": 4.00,
			"height": 3.80,
			"frame": true,
			"boilerkey_door": false,
			"portal_id": PORTAL_SOUTH_ID,
		},
		{
			"wall": "north",
			"center": 0.0,
			"sill_y": 0.0,
			"width": 3.60,
			"height": 3.40,
			"frame": true,
			"boilerkey_door": false,
			"portal_id": PORTAL_NORTH_ID,
		},
	]
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"PMU_Tier0_GreatHall",
		AABB(Vector3(-8.00, 0.00, -19.00), Vector3(16.00, 11.50, 38.00)),
		gh_mats,
		gh_openings,
		{
			"wall_thickness": WALL_T,
			"slab_thickness": SLAB_T,
			"baseboards": false,
			"sockets_parent": sockets_root,
		}
	)

	_build_tier1_west_portal_vestibule(buckets, col_root, sockets_root)

	# Compact Spire bulkhead pocket & pad for Tier 0 BoilerKeyDoor socket completeness
	InteriorKitScript.add_portal_frame_and_reveals(
		buckets,
		col_root,
		sockets_root,
		Vector3(10.35, 9.00, -18.825),
		Vector3.BACK,
		2.80,
		3.00,
		WALL_T,
		true,
		SOCKET_DOOR_SPIRE
	)
	var st_floor: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_terrazzo_floor(&"default")
	)
	InteriorKitScript.add_solid_aabb(
		st_floor,
		Vector3(8.45, 8.65, -20.25),
		Vector3(12.25, 9.00, -17.00)
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"PMU_Tier0_SpirePad",
		Vector3(8.45, 8.65, -20.25),
		Vector3(12.25, 9.00, -17.00)
	)

	_build_portal_and_doorway_floor_bridges(buckets, col_root, false)


static func _build_tier1_west_portal_vestibule(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	sockets_root: Node3D
) -> void:
	var vest_mats: Dictionary = {
		"wall": MaterialLibraryScript.get_brick_indoor_dry(&"glazed"),
		"floor": MaterialLibraryScript.get_terrazzo_floor(&"dark"),
		"ceiling": MaterialLibraryScript.get_acoustic_ceiling(&"default"),
		"reveal": MaterialLibraryScript.get_limestone_indoor_dry(&"trim"),
		"baseboard": MaterialLibraryScript.get_limestone_indoor_dry(&"trim"),
	}
	var vest_openings: Array[Dictionary] = [
		{
			"wall": "west",
			"center": -8.40,
			"sill_y": 0.0,
			"width": 3.60,
			"height": 3.40,
			"frame": true,
			"boilerkey_door": true,
			"portal_id": PORTAL_WEST_ID,
		},
	]
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"PMU_WestPortal_Vestibule",
		AABB(Vector3(-24.80, -4.50, -11.00), Vector3(4.20, 3.80, 5.20)),
		vest_mats,
		vest_openings,
		{
			"wall_thickness": WALL_T,
			"slab_thickness": SLAB_T,
			"baseboards": true,
			"sockets_parent": sockets_root,
		}
	)


# ==============================================================================
# 4. 1924 Collegiate Gothic Great Hall (`Tier >= 1`)
# ==============================================================================

static func _build_great_hall(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	sockets_root: Node3D,
	include_side_wings: bool
) -> void:
	var gh_mats: Dictionary = {
		"wall": MaterialLibraryScript.get_brick_indoor_dry(&"default"),
		"floor": MaterialLibraryScript.get_terrazzo_floor(&"default"),
		"ceiling": MaterialLibraryScript.get_oak_wood(&"walnut"),
		"reveal": MaterialLibraryScript.get_limestone_indoor_dry(&"trim"),
		"baseboard": MaterialLibraryScript.get_limestone_indoor_dry(&"trim"),
	}

	var openings: Array[Dictionary] = [
		{
			"wall": "south",
			"center": 0.0,
			"sill_y": 0.0,
			"width": 4.00,
			"height": 3.80,
			"frame": true,
			"boilerkey_door": false,
			"portal_id": PORTAL_SOUTH_ID,
		},
		{
			"wall": "south",
			"center": 0.0,
			"sill_y": 4.80,
			"width": 5.40,
			"height": 5.00,
			"frame": true,
		},
		{
			"wall": "north",
			"center": 0.0,
			"sill_y": 0.0,
			"width": 3.60,
			"height": 3.40,
			"frame": true,
			"boilerkey_door": false,
			"portal_id": PORTAL_NORTH_ID,
		},
		{
			"wall": "north",
			"center": 0.0,
			"sill_y": 4.60,
			"width": 4.80,
			"height": 4.80,
			"frame": true,
		},
	]

	if include_side_wings:
		openings.append({
			"wall": "east",
			"center": -13.50,
			"sill_y": 0.0,
			"width": 3.60,
			"height": 3.40,
			"frame": true,
		})
		openings.append({
			"wall": "east",
			"center": 2.70,
			"sill_y": 0.0,
			"width": 3.60,
			"height": 3.50,
			"frame": true,
		})
		openings.append({
			"wall": "east",
			"center": 13.50,
			"sill_y": 0.0,
			"width": 3.60,
			"height": 3.50,
			"frame": true,
		})
		openings.append({
			"wall": "west",
			"center": 8.10,
			"sill_y": 0.0,
			"width": 3.80,
			"height": 3.60,
			"frame": true,
		})

	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"PMU_GreatHall",
		AABB(Vector3(-8.00, 0.00, -19.00), Vector3(16.00, 11.50, 38.00)),
		gh_mats,
		openings,
		{
			"wall_thickness": WALL_T,
			"slab_thickness": SLAB_T,
			"baseboards": true,
			"sockets_parent": sockets_root,
		}
	)

	_build_great_hall_piers_arches_and_trusses(buckets, col_root)
	_build_great_hall_stained_glass(buckets, col_root, include_side_wings)
	_build_great_hall_chandeliers(buckets)


static func _build_great_hall_piers_arches_and_trusses(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var st_stone: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"default")
	)
	var st_stone_trim: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	)
	var st_walnut: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"walnut")
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)

	var pier_idx: int = 0
	for z_pier: float in GREAT_HALL_PIER_ZS:
		var hz: float = 0.28
		# Engaged West & East limestone piers (0.48m inward projection, Y = 0.00 .. 6.40m)
		InteriorKitScript.add_solid_aabb(
			st_stone,
			Vector3(-8.00, 0.00, z_pier - hz),
			Vector3(-7.52, 6.40, z_pier + hz)
		)
		InteriorKitScript.add_solid_aabb(
			st_stone_trim,
			Vector3(-8.00, 0.00, z_pier - 0.32),
			Vector3(-7.47, 0.44, z_pier + 0.32)
		)
		InteriorKitScript.add_solid_aabb(
			st_stone_trim,
			Vector3(-8.00, 6.08, z_pier - 0.33),
			Vector3(-7.45, 6.40, z_pier + 0.33)
		)
		InteriorKitScript.add_static_aabb_collider(
			col_root,
			"PMU_GreatHall_PierW_%d" % pier_idx,
			Vector3(-8.00, 0.00, z_pier - hz),
			Vector3(-7.52, 6.40, z_pier + hz)
		)

		InteriorKitScript.add_solid_aabb(
			st_stone,
			Vector3(7.52, 0.00, z_pier - hz),
			Vector3(8.00, 6.40, z_pier + hz)
		)
		InteriorKitScript.add_solid_aabb(
			st_stone_trim,
			Vector3(7.47, 0.00, z_pier - 0.32),
			Vector3(8.00, 0.44, z_pier + 0.32)
		)
		InteriorKitScript.add_solid_aabb(
			st_stone_trim,
			Vector3(7.45, 6.08, z_pier - 0.33),
			Vector3(8.00, 6.40, z_pier + 0.33)
		)
		InteriorKitScript.add_static_aabb_collider(
			col_root,
			"PMU_GreatHall_PierE_%d" % pier_idx,
			Vector3(7.52, 0.00, z_pier - hz),
			Vector3(8.00, 6.40, z_pier + hz)
		)

		# Pointed Tudor-Gothic limestone transverse arch rib (Y = 6.40m -> 10.75m pointed apex)
		var arch_profile: Array[Vector2] = [
			Vector2(7.60, 6.40),
			Vector2(6.95, 7.65),
			Vector2(5.55, 8.85),
			Vector2(3.75, 9.75),
			Vector2(1.85, 10.35),
			Vector2(0.00, 10.75),
		]
		for side_s: float in [-1.0, 1.0]:
			for seg_i: int in range(arch_profile.size() - 1):
				var a2: Vector2 = arch_profile[seg_i]
				var b2: Vector2 = arch_profile[seg_i + 1]
				var p_a: Vector3 = Vector3(side_s * a2.x, a2.y, z_pier)
				var p_b: Vector3 = Vector3(side_s * b2.x, b2.y, z_pier)
				InteriorKitScript._add_sloped_beam(
					st_stone_trim,
					p_a,
					p_b,
					Vector3.BACK,
					0.36,
					0.42,
					0.84,
					0.98
				)

		# Pointed Gothic keystone boss at apex (0.00, 10.75, z_pier)
		InteriorKitScript.add_solid_box(
			st_stone_trim,
			Vector3(0.0, 10.75, z_pier),
			Vector3(0.46, 0.62, 0.50)
		)

		# Dark Walnut Hammerbeam Timber Roof Truss (offset 0.34m alongside stone rib for crisp depth)
		var z_truss: float = z_pier + (0.34 if z_pier < 15.0 else -0.34)
		for side_s: float in [-1.0, 1.0]:
			# Limestone wall corbel + vertical walnut wall-post
			InteriorKitScript.add_solid_box(
				st_stone_trim,
				Vector3(side_s * 7.72, 5.38, z_truss),
				Vector3(0.52, 0.28, 0.30)
			)
			InteriorKitScript.add_solid_box(
				st_walnut,
				Vector3(side_s * 7.62, 6.10, z_truss),
				Vector3(0.24, 1.20, 0.26)
			)
			# Curved/angled lower knee brace from wall-post to hammerbeam
			InteriorKitScript._add_sloped_beam(
				st_walnut,
				Vector3(side_s * 7.55, 5.58, z_truss),
				Vector3(side_s * 5.65, 6.66, z_truss),
				Vector3.BACK,
				0.20,
				0.22
			)
			# Projecting horizontal walnut hammerbeam + bronze pendant finial
			InteriorKitScript.add_solid_box(
				st_walnut,
				Vector3(side_s * 6.45, 6.72, z_truss),
				Vector3(2.70, 0.26, 0.28)
			)
			InteriorKitScript.add_solid_box(
				st_bronze,
				Vector3(side_s * 5.30, 6.46, z_truss),
				Vector3(0.14, 0.28, 0.14)
			)
			# Vertical hammer-post rising to collar tie
			InteriorKitScript.add_solid_box(
				st_walnut,
				Vector3(side_s * 5.42, 7.98, z_truss),
				Vector3(0.24, 2.38, 0.24)
			)
			# Angled walnut arch strut from hammer-post to collar tie beam
			InteriorKitScript._add_sloped_beam(
				st_walnut,
				Vector3(side_s * 5.42, 7.22, z_truss),
				Vector3(side_s * 2.15, 9.18, z_truss),
				Vector3.BACK,
				0.20,
				0.22
			)
			# Upper principal rafter up to ridge
			InteriorKitScript._add_sloped_beam(
				st_walnut,
				Vector3(side_s * 7.75, 6.75, z_truss),
				Vector3(0.0, 11.34, z_truss),
				Vector3.BACK,
				0.22,
				0.26
			)

		# Upper horizontal walnut collar tie beam + central king-post
		InteriorKitScript.add_solid_box(
			st_walnut,
			Vector3(0.0, 9.18, z_truss),
			Vector3(11.10, 0.26, 0.28)
		)
		InteriorKitScript.add_solid_box(
			st_walnut,
			Vector3(0.0, 10.26, z_truss),
			Vector3(0.24, 2.10, 0.24)
		)
		pier_idx += 1

	# Longitudinal walnut roof purlins, wall-plates & central ridge beam spanning Z in [-18.96, +18.96]
	InteriorKitScript.add_solid_aabb(
		st_walnut,
		Vector3(-0.14, 11.24, -18.96),
		Vector3(0.14, 11.50, 18.96)
	)
	for side_s: float in [-1.0, 1.0]:
		InteriorKitScript.add_solid_aabb(
			st_walnut,
			Vector3(side_s * 2.85 - 0.11, 10.18, -18.96),
			Vector3(side_s * 2.85 + 0.11, 10.42, 18.96)
		)
		InteriorKitScript.add_solid_aabb(
			st_walnut,
			Vector3(side_s * 5.42 - 0.11, 9.26, -18.96),
			Vector3(side_s * 5.42 + 0.11, 9.50, 18.96)
		)
		InteriorKitScript.add_solid_aabb(
			st_walnut,
			Vector3(side_s * 7.82 - 0.12, 6.42, -18.96),
			Vector3(side_s * 7.82 + 0.12, 6.68, 18.96)
		)


static func _build_stained_glass_lancet_panel(
	buckets: InteriorKitScript.SurfaceBucketSet,
	center_pos: Vector3,
	inward_normal: Vector3,
	width: float,
	height: float,
	palette_offset: int
) -> void:
	var frame_basis: Basis = _make_portal_basis(inward_normal)
	var st_stone: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	)
	var st_lead: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var st_sapphire: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(0.16, 0.44, 0.96, 1.0), 1.65)
	)
	var st_ruby: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(0.92, 0.16, 0.24, 1.0), 1.55)
	)
	var st_amber: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(0.98, 0.56, 0.14, 1.0), 1.60)
	)
	var st_gold: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(1.00, 0.78, 0.22, 1.0), 1.75)
	)
	var glass_sts: Array[SurfaceTool] = [st_sapphire, st_ruby, st_amber, st_gold]

	var hw: float = width * 0.5
	var hh: float = height * 0.5
	var jamb_w: float = 0.11
	var frame_d: float = 0.085

	# Carved limestone outer surround + sill + Gothic hood lintel
	InteriorKitScript.add_solid_box(
		st_stone,
		center_pos + frame_basis * Vector3(-hw + jamb_w * 0.5, 0.0, frame_d * 0.5),
		Vector3(jamb_w, height, frame_d),
		1.0,
		frame_basis
	)
	InteriorKitScript.add_solid_box(
		st_stone,
		center_pos + frame_basis * Vector3(hw - jamb_w * 0.5, 0.0, frame_d * 0.5),
		Vector3(jamb_w, height, frame_d),
		1.0,
		frame_basis
	)
	InteriorKitScript.add_solid_box(
		st_stone,
		center_pos + frame_basis * Vector3(0.0, -hh - 0.04, frame_d * 0.6),
		Vector3(width + 0.16, 0.08, frame_d * 1.2),
		1.0,
		frame_basis
	)
	InteriorKitScript.add_solid_box(
		st_stone,
		center_pos + frame_basis * Vector3(0.0, hh + 0.05, frame_d * 0.6),
		Vector3(width + 0.18, 0.10, frame_d * 1.2),
		1.0,
		frame_basis
	)

	# 3-lancet triptych subdivision with 2 vertical stone mullions & horizontal leaded transoms
	var inner_w: float = maxf(width - 2.0 * jamb_w, 0.45)
	var inner_h: float = maxf(height - 0.08, 0.45)
	var mul_w: float = 0.075
	var lancet_w: float = (inner_w - 2.0 * mul_w) / 3.0

	for m_i: int in [-1, 1]:
		var mu_x: float = float(m_i) * (lancet_w * 0.5 + mul_w * 0.5)
		InteriorKitScript.add_solid_box(
			st_stone,
			center_pos + frame_basis * Vector3(mu_x, 0.0, frame_d * 0.45),
			Vector3(mul_w, inner_h, frame_d * 0.85),
			1.0,
			frame_basis
		)

	var rows: int = 4
	var row_h: float = inner_h / float(rows)
	for r_i: int in range(1, rows):
		var ry: float = -inner_h * 0.5 + float(r_i) * row_h
		InteriorKitScript.add_solid_box(
			st_lead,
			center_pos + frame_basis * Vector3(0.0, ry, 0.036),
			Vector3(inner_w, 0.032, 0.03),
			1.0,
			frame_basis
		)

	# Jewel-toned leaded glass quarries (proud by 0.022m from masonry plane -> zero z-fighting)
	for col_i: int in range(3):
		var col_x: float = (float(col_i) - 1.0) * (lancet_w + mul_w)
		for row_i: int in range(rows):
			var row_y: float = -inner_h * 0.5 + (float(row_i) + 0.5) * row_h
			var color_idx: int = posmod(palette_offset + col_i * 3 + row_i, 4)
			var st_q: SurfaceTool = glass_sts[color_idx]
			InteriorKitScript.add_solid_box(
				st_q,
				center_pos + frame_basis * Vector3(col_x, row_y, 0.022),
				Vector3(maxf(lancet_w - 0.02, 0.12), maxf(row_h - 0.035, 0.12), 0.018),
				1.0,
				frame_basis
			)


static func _build_great_hall_stained_glass(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	include_side_wings: bool
) -> void:
	# 1. High South Gable Rose/Lancet Window (sill_y = 4.80, w = 5.40, h = 5.00 at Z = 19.225)
	_build_stained_glass_lancet_panel(
		buckets,
		Vector3(0.0, 7.30, 19.225),
		Vector3.FORWARD,
		5.36,
		4.96,
		0
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"PMU_GreatHall_SouthRoseGlass_Col",
		Vector3(-2.70, 4.80, 19.12),
		Vector3(2.70, 9.80, 19.33)
	)

	# 2. High North Gable Lancet Window (sill_y = 4.60, w = 4.80, h = 4.80 at Z = -19.225)
	_build_stained_glass_lancet_panel(
		buckets,
		Vector3(0.0, 7.00, -19.225),
		Vector3.BACK,
		4.76,
		4.76,
		2
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"PMU_GreatHall_NorthLancetGlass_Col",
		Vector3(-2.40, 4.60, -19.33),
		Vector3(2.40, 9.40, -19.12)
	)

	# 3. Clerestory stained-glass lancets along ALL 6 bay centers (Y = 5.20 .. 9.60m) on West & East
	var bay_idx: int = 0
	for z_bay: float in GREAT_HALL_BAY_ZS:
		_build_stained_glass_lancet_panel(
			buckets,
			Vector3(-7.99, 7.40, z_bay),
			Vector3.RIGHT,
			2.76,
			4.40,
			bay_idx
		)
		_build_stained_glass_lancet_panel(
			buckets,
			Vector3(7.99, 7.40, z_bay),
			Vector3.LEFT,
			2.76,
			4.40,
			bay_idx + 1
		)

		# 4. Lower-register stained-glass lancets on non-door bays (Y = 1.45 .. 4.55m)
		var west_has_door: bool = include_side_wings and is_equal_approx(z_bay, 8.10)
		if not west_has_door:
			_build_stained_glass_lancet_panel(
				buckets,
				Vector3(-7.99, 3.00, z_bay),
				Vector3.RIGHT,
				2.36,
				3.10,
				bay_idx + 2
			)

		var east_has_door: bool = include_side_wings and (
			is_equal_approx(z_bay, -13.50)
			or is_equal_approx(z_bay, 2.70)
			or is_equal_approx(z_bay, 13.50)
		)
		if not east_has_door:
			_build_stained_glass_lancet_panel(
				buckets,
				Vector3(7.99, 3.00, z_bay),
				Vector3.LEFT,
				2.36,
				3.10,
				bay_idx + 3
			)
		bay_idx += 1


static func _build_great_hall_chandeliers(buckets: InteriorKitScript.SurfaceBucketSet) -> void:
	var st_iron: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_amber: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.80, 0.36, 1.0), 2.1)
	)
	var vc_b: Color = ArchPrimitivesScript.encode_vcolor(0.84, 0.0, 0.0, 0.0)
	var vc_t: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.0, 0.0, 0.0)

	var chand_zs: Array[float] = [-10.80, 0.00, 10.80]
	for cz: float in chand_zs:
		# Suspension rod from collar beam (Y = 9.18m) down to wrought-iron ring (Y = 6.35m)
		ArchPrimitivesScript.add_cylinder(
			st_iron,
			Vector3(0.0, 6.35, cz),
			0.03,
			0.03,
			2.85,
			8,
			false,
			false,
			vc_b,
			vc_t
		)
		ArchPrimitivesScript.add_cylinder(
			st_iron,
			Vector3(0.0, 6.32, cz),
			1.18,
			1.18,
			0.10,
			16,
			true,
			true,
			vc_b,
			vc_t
		)
		for l_i: int in range(6):
			var ang: float = float(l_i) * TAU / 6.0
			var lx: float = cos(ang) * 1.12
			var lz: float = cz + sin(ang) * 1.12
			ArchPrimitivesScript.add_cylinder(
				st_amber,
				Vector3(lx, 6.42, lz),
				0.09,
				0.10,
				0.28,
				8,
				true,
				true,
				vc_t,
				vc_t
			)
			ArchPrimitivesScript.add_cylinder(
				st_bronze,
				Vector3(lx, 6.70, lz),
				0.12,
				0.02,
				0.08,
				8,
				true,
				true,
				vc_b,
				vc_t
			)


# ==============================================================================
# 5. Memorial Floor Cross & Glass-Cased Campus Scale Model (`Tier >= 1`)
# ==============================================================================

static func _build_memorial_floor_cross(buckets: InteriorKitScript.SurfaceBucketSet) -> void:
	# Flush 4mm-proud terrazzo & bronze inlay centered at (0.0, 0.002, -4.50) — visual ONLY, zero snag!
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_crimson: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_terrazzo_floor(&"crimson_deco")
	)
	var st_gold: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	)

	var cz: float = -4.50
	# Outer bronze border (3.40m x 4.80m)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(-1.70, 0.0002, cz - 2.40),
		Vector3(1.70, 0.0028, cz + 2.40)
	)
	# Crimson deco terrazzo memorial field
	InteriorKitScript.add_solid_aabb(
		st_crimson,
		Vector3(-1.62, 0.0004, cz - 2.32),
		Vector3(1.62, 0.0036, cz + 2.32)
	)
	# Old Gold inlay Latin/Greek Memorial Cross + central bronze seal
	InteriorKitScript.add_solid_aabb(
		st_gold,
		Vector3(-0.34, 0.0006, cz - 2.16),
		Vector3(0.34, 0.0044, cz + 2.16)
	)
	InteriorKitScript.add_solid_aabb(
		st_gold,
		Vector3(-1.48, 0.0006, cz - 0.68),
		Vector3(1.48, 0.0044, cz + 0.00)
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(-0.42, 0.0008, cz - 0.76),
		Vector3(0.42, 0.0050, cz + 0.08)
	)


static func _build_campus_scale_model_vitrine(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	sockets_root: Node3D
) -> void:
	var mc: Vector3 = Vector3(0.0, 0.0, 4.50)

	var st_oak: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"default")
	)
	var st_walnut: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"walnut")
	)
	var st_stone_honed: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	)
	var st_stone_trim: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_STONE_TRIM,
		MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	)
	var st_brick: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WALLS_BRICK,
		MaterialLibraryScript.get_brick_indoor_dry(&"default")
	)
	var st_lawn: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		_get_scale_model_lawn_material()
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_glass: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_glass_atrium(false)
	)
	var st_water: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(0.22, 0.78, 0.96, 1.0), 1.35)
	)

	var vc_b: Color = ArchPrimitivesScript.encode_vcolor(0.82, 0.0, 0.0, 0.0)
	var vc_t: Color = ArchPrimitivesScript.encode_vcolor(0.98, 0.0, 0.0, 0.0)

	# 1. Quartersawn Oak & Walnut Pedestal Table (2.80m X x 0.86m Y x 2.20m Z -> 6.12m side promenades!)
	InteriorKitScript.add_solid_box(st_walnut, mc + Vector3(0.0, 0.06, 0.0), Vector3(2.62, 0.12, 2.02))
	InteriorKitScript.add_solid_box(st_oak, mc + Vector3(0.0, 0.45, 0.0), Vector3(2.72, 0.66, 2.12))
	InteriorKitScript.add_solid_box(st_walnut, mc + Vector3(0.0, 0.82, 0.0), Vector3(2.80, 0.08, 2.20))

	# 2. Miniature 3D Architectural Scale Model of Purdue Campus (Y = 0.86 .. 1.38m)
	InteriorKitScript.add_solid_box(st_stone_honed, mc + Vector3(0.0, 0.872, 0.0), Vector3(2.58, 0.024, 1.98))
	InteriorKitScript.add_solid_box(st_lawn, mc + Vector3(0.0, 0.892, 0.0), Vector3(2.38, 0.016, 1.78))

	# Limestone Memorial Mall walkways & diagonal paths
	InteriorKitScript.add_solid_box(st_stone_trim, mc + Vector3(0.0, 0.903, 0.0), Vector3(0.14, 0.006, 1.72))
	InteriorKitScript.add_solid_box(st_stone_trim, mc + Vector3(0.0, 0.903, -0.26), Vector3(2.26, 0.006, 0.11))
	InteriorKitScript.add_solid_box(st_stone_trim, mc + Vector3(0.0, 0.903, 0.62), Vector3(2.26, 0.006, 0.14))
	var diag_a: Basis = Basis.IDENTITY.rotated(Vector3.UP, deg_to_rad(32.0))
	var diag_b: Basis = Basis.IDENTITY.rotated(Vector3.UP, deg_to_rad(-32.0))
	InteriorKitScript.add_solid_box(st_stone_trim, mc + Vector3(0.0, 0.903, 0.12), Vector3(0.08, 0.006, 1.45), 1.0, diag_a)
	InteriorKitScript.add_solid_box(st_stone_trim, mc + Vector3(0.0, 0.903, 0.12), Vector3(0.08, 0.006, 1.45), 1.0, diag_b)

	# Mini Landmark 1: Purdue Bell Tower (brick shaft + limestone clock band + gold spire up to Y = 1.38m)
	var bt_p: Vector3 = mc + Vector3(-0.34, 0.90, -0.32)
	InteriorKitScript.add_solid_box(st_brick, bt_p + Vector3(0.0, 0.18, 0.0), Vector3(0.11, 0.36, 0.11))
	InteriorKitScript.add_solid_box(st_stone_trim, bt_p + Vector3(0.0, 0.39, 0.0), Vector3(0.125, 0.06, 0.125))
	ArchPrimitivesScript.add_tapered_prism(
		st_bronze,
		bt_p + Vector3(0.0, 0.42, 0.0),
		Vector2(0.10, 0.10),
		Vector2(0.01, 0.01),
		0.06,
		vc_b,
		vc_t
	)

	# Mini Landmark 2: Hovde Hall (brick block + limestone portico + bronze dome)
	var hv_p: Vector3 = mc + Vector3(0.0, 0.90, -0.66)
	InteriorKitScript.add_solid_box(st_brick, hv_p + Vector3(0.0, 0.08, 0.0), Vector3(0.46, 0.16, 0.18))
	InteriorKitScript.add_solid_box(st_stone_trim, hv_p + Vector3(0.0, 0.075, 0.11), Vector3(0.18, 0.15, 0.07))
	ArchPrimitivesScript.add_cylinder(st_stone_trim, hv_p + Vector3(0.0, 0.16, 0.0), 0.065, 0.065, 0.06, 10, false, true, vc_b, vc_t)
	ArchPrimitivesScript.add_cylinder(st_bronze, hv_p + Vector3(0.0, 0.22, 0.0), 0.06, 0.012, 0.05, 10, false, true, vc_b, vc_t)

	# Mini Landmark 3: Engineering Fountain (round limestone basin + cyan water + central spire)
	var ef_p: Vector3 = mc + Vector3(0.0, 0.90, -0.26)
	ArchPrimitivesScript.add_cylinder(st_stone_trim, ef_p, 0.145, 0.145, 0.026, 14, false, true, vc_b, vc_t)
	ArchPrimitivesScript.add_cylinder(st_water, ef_p + Vector3(0.0, 0.004, 0.0), 0.125, 0.125, 0.025, 14, false, true, vc_t, vc_t)
	InteriorKitScript.add_solid_box(st_stone_trim, ef_p + Vector3(0.0, 0.095, 0.0), Vector3(0.055, 0.16, 0.055))

	# Mini Landmark 4: WALC (brick mass + classical limestone colonnade)
	var wl_p: Vector3 = mc + Vector3(0.56, 0.90, -0.18)
	InteriorKitScript.add_solid_box(st_brick, wl_p + Vector3(0.0, 0.095, 0.0), Vector3(0.42, 0.19, 0.24))
	InteriorKitScript.add_solid_box(st_stone_trim, wl_p + Vector3(-0.20, 0.09, 0.0), Vector3(0.05, 0.18, 0.22))
	InteriorKitScript.add_solid_box(st_stone_honed, wl_p + Vector3(0.0, 0.205, 0.0), Vector3(0.44, 0.03, 0.26))

	# Mini Landmark 5: PMU (Tudor-Gothic Great Hall + corner Tower Spire)
	var pmu_p: Vector3 = mc + Vector3(0.38, 0.90, 0.52)
	InteriorKitScript.add_solid_box(st_brick, pmu_p + Vector3(0.0, 0.08, 0.0), Vector3(0.54, 0.16, 0.22))
	InteriorKitScript.add_solid_box(st_stone_trim, pmu_p + Vector3(0.0, 0.17, 0.0), Vector3(0.56, 0.025, 0.24))
	InteriorKitScript.add_solid_box(st_brick, pmu_p + Vector3(0.20, 0.14, -0.06), Vector3(0.11, 0.28, 0.11))
	ArchPrimitivesScript.add_tapered_prism(
		st_bronze,
		pmu_p + Vector3(0.20, 0.28, -0.06),
		Vector2(0.10, 0.10),
		Vector2(0.015, 0.015),
		0.06,
		vc_b,
		vc_t
	)

	# 3. Clear Tempered-Glass Vitrine Case (Y = 0.86 .. 1.44m) + slender bronze corner mullions
	var vx: float = 1.34
	var vz: float = 1.04
	var vh: float = 0.58
	var vy_mid: float = 0.86 + vh * 0.5
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			InteriorKitScript.add_solid_box(
				st_bronze,
				mc + Vector3(sx * vx, vy_mid, sz * vz),
				Vector3(0.032, vh, 0.032)
			)
	for sz: float in [-1.0, 1.0]:
		InteriorKitScript.add_solid_box(
			st_bronze,
			mc + Vector3(0.0, 1.425, sz * vz),
			Vector3(vx * 2.0 + 0.032, 0.03, 0.032)
		)
		InteriorKitScript.add_solid_box(
			st_glass,
			mc + Vector3(0.0, vy_mid, sz * vz),
			Vector3(vx * 2.0 - 0.032, vh - 0.03, 0.012)
		)
	for sx: float in [-1.0, 1.0]:
		InteriorKitScript.add_solid_box(
			st_bronze,
			mc + Vector3(sx * vx, 1.425, 0.0),
			Vector3(0.032, 0.03, vz * 2.0 - 0.032)
		)
		InteriorKitScript.add_solid_box(
			st_glass,
			mc + Vector3(sx * vx, vy_mid, 0.0),
			Vector3(0.012, vh - 0.03, vz * 2.0 - 0.032)
		)
	InteriorKitScript.add_solid_box(
		st_glass,
		mc + Vector3(0.0, 1.425, 0.0),
		Vector3(vx * 2.0 - 0.032, 0.012, vz * 2.0 - 0.032)
	)

	# Single clean WORLD_STATIC box collider (2.80m x 1.44m x 2.20m centered at (0.0, 0.72, 4.50))
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"PMU_CampusScaleModel_Vitrine",
		Vector3(-1.40, 0.00, 3.40),
		Vector3(1.40, 1.44, 5.60)
	)

	_ensure_socket(
		sockets_root,
		SOCKET_SCALE_MODEL,
		Transform3D(Basis.IDENTITY, Vector3(0.0, 0.90, 4.50))
	)


# ==============================================================================
# 6. 1869 Tap / Sagamore Heritage Oak Lounge (`Tier 2`)
# ==============================================================================

static func _build_sagamore_oak_lounge(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	props_root: Node3D
) -> void:
	var oak_mat: StandardMaterial3D = MaterialLibraryScript.get_oak_wood(&"default")
	var walnut_mat: StandardMaterial3D = MaterialLibraryScript.get_oak_wood(&"walnut")
	var stone_mat: StandardMaterial3D = MaterialLibraryScript.get_limestone_indoor_dry(&"default")
	var stone_trim_mat: StandardMaterial3D = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")

	var lounge_mats: Dictionary = {
		"wall": oak_mat,
		"floor": walnut_mat,
		"ceiling": MaterialLibraryScript.get_acoustic_ceiling(&"coffered"),
		"reveal": stone_trim_mat,
		"baseboard": walnut_mat,
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"PMU_Sagamore_Lounge",
		AABB(Vector3(8.45, 0.00, -6.00), Vector3(12.00, 5.60, 24.50)),
		lounge_mats,
		[],
		{
			"omit_faces": ["west"],
			"wall_thickness": WALL_T,
			"slab_thickness": SLAB_T,
			"baseboards": true,
		}
	)

	# Seal West interior face (X = 8.45..8.50) with quartersawn white oak paneling EXCEPT the two archways
	var st_oak: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, oak_mat)
	var st_walnut: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, walnut_mat)
	var west_holes: Array[Rect2] = [
		Rect2(0.80, 0.00, 3.80, 3.64),
		Rect2(11.60, 0.00, 3.80, 3.64),
	]
	var west_panels: Array[Rect2] = InteriorKitScript._subtract_rects_2d(
		Rect2(-6.00, 0.00, 24.50, 5.60),
		west_holes
	)
	for wp: Rect2 in west_panels:
		InteriorKitScript.add_solid_aabb(
			st_oak,
			Vector3(8.45, wp.position.y, wp.position.x),
			Vector3(8.50, wp.position.y + wp.size.y, wp.position.x + wp.size.x)
		)

	# Coffered dark walnut ceiling beams across Sagamore Lounge (Y in [5.32, 5.60])
	var beam_zs: Array[float] = [-2.00, 2.00, 6.25, 10.50, 14.50]
	for bz: float in beam_zs:
		InteriorKitScript.add_solid_aabb(
			st_walnut,
			Vector3(8.45, 5.32, bz - 0.14),
			Vector3(20.45, 5.60, bz + 0.14)
		)
	var beam_xs: Array[float] = [11.45, 14.45, 17.45]
	for bx: float in beam_xs:
		InteriorKitScript.add_solid_aabb(
			st_walnut,
			Vector3(bx - 0.12, 5.36, -6.00),
			Vector3(bx + 0.12, 5.60, 18.50)
		)

	# Carved Indiana Limestone Hearth Fireplace on East wall (X = 19.65, Z = 6.25) with glowing embers
	var st_stone: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, stone_mat)
	var st_stone_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, stone_trim_mat)
	var st_firebrick: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WALLS_BRICK,
		MaterialLibraryScript.get_brick_indoor_dry(&"dark")
	)
	var st_embers: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(1.00, 0.42, 0.10, 1.0), 2.50)
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)

	# Chimney piers, overmantel & mantel shelf surrounding firebox opening Z in [5.35, 7.15], Y in [0.16, 1.36]
	InteriorKitScript.add_solid_aabb(st_stone, Vector3(19.45, 0.00, 4.65), Vector3(20.45, 1.60, 5.35))
	InteriorKitScript.add_solid_aabb(st_stone, Vector3(19.45, 0.00, 7.15), Vector3(20.45, 1.60, 7.85))
	InteriorKitScript.add_solid_aabb(st_stone, Vector3(19.45, 1.36, 5.35), Vector3(20.45, 5.60, 7.15))
	InteriorKitScript.add_solid_aabb(st_stone, Vector3(19.55, 1.60, 4.75), Vector3(20.45, 5.60, 7.75))
	InteriorKitScript.add_solid_aabb(st_stone_trim, Vector3(19.32, 1.56, 4.52), Vector3(20.45, 1.72, 7.98))
	InteriorKitScript.add_solid_aabb(st_stone_trim, Vector3(19.15, 0.00, 4.60), Vector3(20.45, 0.16, 7.90))
	InteriorKitScript.add_solid_aabb(st_firebrick, Vector3(20.10, 0.16, 5.35), Vector3(20.45, 1.36, 7.15))
	InteriorKitScript.add_solid_aabb(st_embers, Vector3(19.72, 0.18, 5.65), Vector3(20.08, 0.34, 6.85))
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"PMU_Sagamore_Fireplace",
		Vector3(19.40, 0.00, 4.60),
		Vector3(20.45, 5.60, 7.90)
	)

	# 1869 Tap Heritage Oak Bar / Espresso Counter & Back-Bar at North end (X in [12.20, 18.80], Z in [-5.95, -3.20])
	InteriorKitScript.add_solid_aabb(st_oak, Vector3(12.20, 0.00, -3.95), Vector3(18.80, 1.06, -3.25))
	InteriorKitScript.add_solid_aabb(st_walnut, Vector3(12.14, 1.06, -4.02), Vector3(18.86, 1.14, -3.18))
	InteriorKitScript.add_solid_aabb(st_bronze, Vector3(12.25, 0.18, -3.12), Vector3(18.75, 0.23, -3.07))
	InteriorKitScript.add_solid_aabb(st_walnut, Vector3(12.20, 0.00, -5.96), Vector3(18.80, 2.55, -5.28))
	InteriorKitScript.add_solid_aabb(
		buckets.bucket(
			InteriorKitScript.BUCKET_GLASS_EMISSIVE,
			MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.76, 0.30, 1.0), 1.55)
		),
		Vector3(12.60, 1.25, -5.27),
		Vector3(18.40, 2.15, -5.24)
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"PMU_Sagamore_1869TapBar",
		Vector3(12.20, 0.00, -5.98),
		Vector3(18.80, 1.15, -3.20)
	)

	# 8 Lounge Armchairs (MM_Sagamore_Armchairs) in spacious conversational groupings (>= 1.34m gaps)
	var chair_xforms: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(13.70, 0.00, 1.45)),
		Transform3D(Basis.IDENTITY, Vector3(16.60, 0.00, 1.45)),
		Transform3D(Basis.IDENTITY.rotated(Vector3.UP, PI), Vector3(13.70, 0.00, 4.05)),
		Transform3D(Basis.IDENTITY.rotated(Vector3.UP, PI), Vector3(16.60, 0.00, 4.05)),
		Transform3D(Basis.IDENTITY, Vector3(12.70, 0.00, 7.55)),
		Transform3D(Basis.IDENTITY, Vector3(17.85, 0.00, 9.25)),
		Transform3D(Basis.IDENTITY.rotated(Vector3.UP, PI), Vector3(12.70, 0.00, 9.75)),
		Transform3D(Basis.IDENTITY.rotated(Vector3.UP, PI), Vector3(17.85, 0.00, 11.45)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"MM_Sagamore_Armchairs",
		&"lounge_armchair",
		chair_xforms,
		col_root,
		true
	)

	# 4 Oak Reading Tables (MM_Sagamore_ReadingTables) with >= 1.25m clearance from all colliders & walls
	var table_xforms: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(13.70, 0.00, 14.00)),
		Transform3D(Basis.IDENTITY, Vector3(17.90, 0.00, 14.00)),
		Transform3D(Basis.IDENTITY, Vector3(13.70, 0.00, 16.70)),
		Transform3D(Basis.IDENTITY, Vector3(17.90, 0.00, 16.70)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"MM_Sagamore_ReadingTables",
		&"oak_reading_table",
		table_xforms,
		col_root,
		true
	)


# ==============================================================================
# 7. West Grand Stair Atrium, Stewart Tunnel & Union Rack & Roll (`Tier 2`)
# ==============================================================================

static func _build_west_stair_and_basement_wings(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	props_root: Node3D,
	sockets_root: Node3D
) -> void:
	var stone_honed: StandardMaterial3D = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var stone_trim: StandardMaterial3D = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var terrazzo_def: StandardMaterial3D = MaterialLibraryScript.get_terrazzo_floor(&"default")
	var ceil_coffered: StandardMaterial3D = MaterialLibraryScript.get_acoustic_ceiling(&"coffered")

	# 1. West Grand Stair Atrium: X in [-15.20, -8.45], Y in [-4.50, +5.20], Z in [-12.50, +11.00]
	var atrium_mats: Dictionary = {
		"wall": stone_honed,
		"floor": terrazzo_def,
		"ceiling": ceil_coffered,
		"reveal": stone_trim,
		"baseboard": stone_trim,
	}
	var atrium_openings: Array[Dictionary] = [
		{
			"wall": "west",
			"center": -8.40,
			"sill_y": 0.0,
			"width": 4.00,
			"height": 3.40,
			"frame": true,
		},
	]
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"PMU_WestStair_Atrium",
		AABB(Vector3(-15.20, -4.50, -12.50), Vector3(6.75, 9.70, 23.50)),
		atrium_mats,
		atrium_openings,
		{
			"omit_faces": ["east"],
			"wall_thickness": WALL_T,
			"slab_thickness": SLAB_T,
			"baseboards": true,
		}
	)

	# Seal the Y in [-0.70, 0.00] floor-spandrel band along X in [-8.45, -8.00] between basement & Great Hall
	var st_spandrel: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, stone_honed)
	InteriorKitScript.add_solid_aabb(
		st_spandrel,
		Vector3(-8.45, -0.70, -12.50),
		Vector3(-8.00, 0.00, 11.00)
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"PMU_WestAtrium_EastSpandrel",
		Vector3(-8.45, -0.70, -12.50),
		Vector3(-8.00, 0.00, 11.00)
	)

	# 1F Upper Landing Slab at Y = 0.00m with void Z in [-12.05, +4.80] & solid landing Z in [+4.80, +11.00]
	InteriorKitScript.add_atrium_slab_with_void(
		buckets,
		col_root,
		"PMU_WestAtrium_1FLanding",
		Rect2(-15.20, -12.50, 6.75, 23.50),
		Rect2(-14.75, -12.05, 5.85, 16.85),
		0.00,
		SLAB_T,
		terrazzo_def,
		ceil_coffered,
		[{"edge": "south", "center": -11.825, "width": 3.50}]
	)

	# Grand Limestone Staircase (-4.50m -> 0.00m, slope = 27.62 deg <= 28.5 deg)
	InteriorKitScript.add_stair_flight(
		buckets,
		col_root,
		"PMU_WestGrandStair",
		Vector3(-11.825, -4.50, -3.80),
		Vector3.BACK,
		3.10,
		4.50,
		8.60,
		stone_trim,
		MaterialLibraryScript.get_dark_metal(),
		true
	)

	# 2. Stewart Concourse Tunnel: X in [-24.80, -15.65], Y in [-4.50, -0.70], Z in [-11.00, -5.80]
	var tunnel_mats: Dictionary = {
		"wall": MaterialLibraryScript.get_brick_indoor_dry(&"glazed"),
		"floor": MaterialLibraryScript.get_terrazzo_floor(&"dark"),
		"ceiling": MaterialLibraryScript.get_acoustic_ceiling(&"default"),
		"reveal": stone_trim,
		"baseboard": stone_trim,
	}
	var tunnel_openings: Array[Dictionary] = [
		{
			"wall": "west",
			"center": -8.40,
			"sill_y": 0.0,
			"width": 3.60,
			"height": 3.40,
			"frame": true,
			"boilerkey_door": true,
			"portal_id": PORTAL_WEST_ID,
		},
	]
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"PMU_Stewart_Tunnel",
		AABB(Vector3(-24.80, -4.50, -11.00), Vector3(9.15, 3.80, 5.20)),
		tunnel_mats,
		tunnel_openings,
		{
			"omit_faces": ["east"],
			"wall_thickness": WALL_T,
			"slab_thickness": SLAB_T,
			"baseboards": true,
			"sockets_parent": sockets_root,
		}
	)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-24.20, -10.40, 8.00, 4.00),
		-0.70,
		3,
		1,
		Vector2(1.18, 0.58),
		true,
		2.0
	)
	_ensure_socket(
		sockets_root,
		SOCKET_DOOR_STEWART,
		Transform3D(_make_portal_basis(Vector3.RIGHT), Vector3(-25.025, -4.50, -8.40))
	)

	# 3. Union Rack & Roll Bowling Alley: X in [-8.00, +18.00], Y in [-4.50, -0.70], Z in [-18.00, +12.50]
	var bowling_mats: Dictionary = {
		"wall": MaterialLibraryScript.get_plaster_wall(&"warm_cream"),
		"west_wall": stone_honed,
		"south_wall": MaterialLibraryScript.get_brick_indoor_dry(&"dark"),
		"floor": MaterialLibraryScript.get_epoxy_shop_floor(&"default"),
		"ceiling": MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft"),
		"reveal": stone_trim,
		"baseboard": MaterialLibraryScript.get_oak_wood(&"walnut"),
	}
	var bowling_openings: Array[Dictionary] = [
		{
			"wall": "west",
			"center": -8.40,
			"sill_y": 0.0,
			"width": 4.20,
			"height": 3.40,
			"frame": true,
		},
	]
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"PMU_RackAndRoll_Bowling",
		AABB(Vector3(-8.00, -4.50, -18.00), Vector3(26.00, 3.80, 30.50)),
		bowling_mats,
		bowling_openings,
		{
			"wall_thickness": WALL_T,
			"slab_thickness": SLAB_T,
			"baseboards": true,
		}
	)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-6.50, -15.00, 22.50, 8.20),
		-0.70,
		5,
		2,
		Vector2(1.18, 0.58),
		true,
		2.1
	)

	# 8 Maple Bowling Lanes rotated 180 deg around Y (approaches face North Concourse Z in [-18.0, -6.2])
	var lane_xs: Array[float] = [-3.35, -1.25, 0.85, 2.95, 5.05, 7.15, 9.25, 11.35]
	var lane_basis: Basis = Basis.IDENTITY.rotated(Vector3.UP, PI)
	var lane_xforms: Array[Transform3D] = []
	for lx: float in lane_xs:
		lane_xforms.append(Transform3D(lane_basis, Vector3(lx, -4.50, 2.80)))

	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"MM_RackAndRoll_BowlingLanes",
		&"bowling_lane",
		lane_xforms,
		col_root,
		true
	)

	_build_rack_and_roll_custom_fixtures(buckets, col_root)


static func _build_rack_and_roll_custom_fixtures(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var st_metal: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_oak: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"default")
	)
	var st_walnut: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"walnut")
	)
	var st_gold_glow: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.78, 0.22, 1.0), 1.95)
	)
	var st_cyan_glow: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(0.18, 0.88, 1.0, 1.0), 1.85)
	)

	# 4 Dual-Rail Ball-Return Racks (Z = -5.60) + 4 Electronic Scorer Consoles & Overhead Monitors (Z = -6.30)
	var pair_xs: Array[float] = [-2.30, 1.90, 6.10, 10.30]
	var pair_idx: int = 0
	for px: float in pair_xs:
		# Ball-return hood & twin steel rails
		InteriorKitScript.add_solid_box(
			st_metal,
			Vector3(px, -4.16, -5.15),
			Vector3(0.42, 0.68, 0.52)
		)
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(px - 0.11, -4.02, -5.62),
			Vector3(0.05, 0.05, 1.24)
		)
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(px + 0.11, -4.02, -5.62),
			Vector3(0.05, 0.05, 1.24)
		)
		InteriorKitScript.add_solid_box(
			st_metal,
			Vector3(px, -4.26, -6.12),
			Vector3(0.36, 0.48, 0.24)
		)
		InteriorKitScript.add_static_aabb_collider(
			col_root,
			"PMU_BallReturn_%d" % pair_idx,
			Vector3(px - 0.21, -4.50, -6.24),
			Vector3(px + 0.21, -3.82, -4.90)
		)

		# Pedestal Electronic Scorer Console at Z = -6.30 + overhead dual-lane scoring marquee
		InteriorKitScript.add_solid_box(
			st_metal,
			Vector3(px, -3.96, -6.30),
			Vector3(0.24, 1.08, 0.24)
		)
		var tablet_basis: Basis = Basis.IDENTITY.rotated(Vector3.RIGHT, deg_to_rad(-28.0))
		InteriorKitScript.add_solid_box(
			st_metal,
			Vector3(px, -3.38, -6.32),
			Vector3(0.56, 0.06, 0.40),
			1.0,
			tablet_basis
		)
		InteriorKitScript.add_solid_box(
			st_cyan_glow,
			Vector3(px, -3.345, -6.335),
			Vector3(0.48, 0.02, 0.32),
			1.0,
			tablet_basis
		)
		InteriorKitScript.add_static_aabb_collider(
			col_root,
			"PMU_ScorerPedestal_%d" % pair_idx,
			Vector3(px - 0.28, -4.50, -6.52),
			Vector3(px + 0.28, -3.32, -6.08)
		)

		# Overhead suspended scoring monitor bank (Y in [-1.42, -0.70], 3.08m clear headroom!)
		InteriorKitScript.add_solid_box(st_metal, Vector3(px, -0.92, -6.30), Vector3(0.12, 0.44, 0.12))
		InteriorKitScript.add_solid_box(st_metal, Vector3(px, -1.26, -6.30), Vector3(2.20, 0.56, 0.16))
		InteriorKitScript.add_solid_box(st_gold_glow, Vector3(px - 0.54, -1.26, -6.39), Vector3(0.94, 0.42, 0.02))
		InteriorKitScript.add_solid_box(st_cyan_glow, Vector3(px + 0.54, -1.26, -6.39), Vector3(0.94, 0.42, 0.02))
		pair_idx += 1

	# Shoe-Rental Counter & Cubby Shelves (X in [+8.50, +16.50], Z in [-17.95, -15.60])
	InteriorKitScript.add_solid_aabb(st_oak, Vector3(8.50, -4.50, -16.35), Vector3(16.50, -3.44, -15.65))
	InteriorKitScript.add_solid_aabb(st_walnut, Vector3(8.44, -3.44, -16.42), Vector3(16.56, -3.36, -15.58))
	InteriorKitScript.add_solid_aabb(st_walnut, Vector3(8.50, -4.50, -17.96), Vector3(16.50, -1.90, -17.32))

	# Horizontal & vertical oak shoe-cubby shelf grid
	for shelf_i: int in range(5):
		var sy: float = -4.25 + float(shelf_i) * 0.46
		InteriorKitScript.add_solid_aabb(
			st_oak,
			Vector3(8.56, sy, -17.34),
			Vector3(16.44, sy + 0.04, -17.24)
		)
	for div_i: int in range(9):
		var dx: float = 8.90 + float(div_i) * 0.90
		InteriorKitScript.add_solid_aabb(
			st_oak,
			Vector3(dx - 0.02, -4.45, -17.34),
			Vector3(dx + 0.02, -1.95, -17.24)
		)

	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"PMU_RackAndRoll_ShoeCounter",
		Vector3(8.50, -4.50, -17.98),
		Vector3(16.50, -3.36, -15.60)
	)


# ==============================================================================
# 8. PMU Tower Spire Switchback Stair & 3F Sable 99.9 FM Mezzanine (`Tier 2`)
# ==============================================================================

static func _build_tower_spire_stair_and_mezzanine(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	sockets_root: Node3D
) -> void:
	var brick_mat: StandardMaterial3D = MaterialLibraryScript.get_brick_indoor_dry(&"default")
	var stone_trim: StandardMaterial3D = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var terrazzo_mat: StandardMaterial3D = MaterialLibraryScript.get_terrazzo_floor(&"default")
	var ceil_dark: StandardMaterial3D = MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")

	var shaft_mats: Dictionary = {
		"wall": brick_mat,
		"floor": terrazzo_mat,
		"ceiling": ceil_dark,
		"reveal": stone_trim,
		"baseboard": stone_trim,
	}
	# Cut exact [8.95, 11.75] x [9.00, 12.00] opening in North wall with frame=false, then build BoilerKey portal frame!
	var shaft_openings: Array[Dictionary] = [
		{
			"wall": "north",
			"center": 10.35,
			"sill_y": 9.00,
			"width": 2.80,
			"height": 3.00,
			"frame": false,
		},
	]
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"PMU_TowerSpire_Shaft",
		AABB(Vector3(8.45, 0.00, -18.60), Vector3(15.00, 13.20, 11.20)),
		shaft_mats,
		shaft_openings,
		{
			"omit_faces": ["west"],
			"wall_thickness": WALL_T,
			"slab_thickness": SLAB_T,
			"baseboards": true,
		}
	)

	# Close upper West wall band above Great Hall roof (X in [8.00, 8.45], Y in [11.50, 13.20], Z in [-19.05, -6.95])
	var st_brick: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_BRICK, brick_mat)
	InteriorKitScript.add_solid_aabb(
		st_brick,
		Vector3(8.00, 11.50, -19.05),
		Vector3(8.45, 13.20, -6.95)
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"PMU_TowerSpire_UpperWestClosure",
		Vector3(8.00, 11.50, -19.05),
		Vector3(8.45, 13.20, -6.95)
	)

	# Flight 1 (0.00m -> +4.50m, +X, run = 8.40m, slope = 28.18 deg <= 29.0 deg)
	InteriorKitScript.add_stair_flight(
		buckets,
		col_root,
		"PMU_SpireStair_Flight1",
		Vector3(12.25, 0.00, -10.20),
		Vector3.RIGHT,
		2.20,
		4.50,
		8.40,
		stone_trim,
		MaterialLibraryScript.get_dark_metal(),
		true
	)

	# Wall-to-Wall 2F Mid-Landing (Y = +4.50m, X in [20.65, 23.45], Z in [-18.60, -7.40])
	var st_stone: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, stone_trim)
	var st_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, terrazzo_mat)
	var vc_floor: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.0)

	InteriorKitScript.add_solid_aabb(
		st_stone,
		Vector3(20.65, 4.15, -18.60),
		Vector3(23.45, 4.498, -7.40)
	)
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(20.65, 4.50, -18.60),
		Vector3(23.45, 4.50, -18.60),
		Vector3(23.45, 4.50, -7.40),
		Vector3(20.65, 4.50, -7.40),
		Vector3.UP,
		1.0,
		vc_floor
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"PMU_Spire_MidLanding_2F",
		Vector3(20.65, 4.15, -18.60),
		Vector3(23.45, 4.50, -7.40)
	)

	# Guardrails on all non-stair West edges of 2F Mid-Landing (X = 20.71)
	InteriorKitScript._add_balustrade_segment(
		buckets,
		col_root,
		"PMU_Spire2F_Rail_North",
		Vector3(20.71, 4.50, -18.55),
		Vector3(20.71, 4.50, -16.20),
		1.10
	)
	InteriorKitScript._add_balustrade_segment(
		buckets,
		col_root,
		"PMU_Spire2F_Rail_Well",
		Vector3(20.71, 4.50, -13.80),
		Vector3(20.71, 4.50, -11.40),
		1.10
	)
	InteriorKitScript._add_balustrade_segment(
		buckets,
		col_root,
		"PMU_Spire2F_Rail_South",
		Vector3(20.71, 4.50, -9.00),
		Vector3(20.71, 4.50, -7.45),
		1.10
	)

	# Flight 2 (+4.50m -> +9.00m, -X, run = 8.40m, slope = 28.18 deg <= 29.0 deg)
	InteriorKitScript.add_stair_flight(
		buckets,
		col_root,
		"PMU_SpireStair_Flight2",
		Vector3(20.65, 4.50, -15.00),
		Vector3.LEFT,
		2.20,
		4.50,
		8.40,
		stone_trim,
		MaterialLibraryScript.get_dark_metal(),
		true
	)

	# 3F Spire Mezzanine (Y = +9.00m, X in [8.45, 12.25], Z in [-18.60, -7.40])
	InteriorKitScript.add_solid_aabb(
		st_stone,
		Vector3(8.45, 8.65, -18.60),
		Vector3(12.25, 8.998, -7.40)
	)
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(8.45, 9.00, -18.60),
		Vector3(12.25, 9.00, -18.60),
		Vector3(12.25, 9.00, -7.40),
		Vector3(8.45, 9.00, -7.40),
		Vector3.UP,
		1.0,
		vc_floor
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"PMU_Spire_Mezzanine_3F",
		Vector3(8.45, 8.65, -18.60),
		Vector3(12.25, 9.00, -7.40)
	)

	# 1.10m Guardrails along X = 12.19 EXCEPT stair arrival opening Z in [-16.25, -13.75]
	InteriorKitScript._add_balustrade_segment(
		buckets,
		col_root,
		"PMU_Spire3F_Rail_North",
		Vector3(12.19, 9.00, -18.55),
		Vector3(12.19, 9.00, -16.25),
		1.10
	)
	InteriorKitScript._add_balustrade_segment(
		buckets,
		col_root,
		"PMU_Spire3F_Rail_South",
		Vector3(12.19, 9.00, -13.75),
		Vector3(12.19, 9.00, -7.45),
		1.10
	)

	# Exact 2.80m x 3.00m BoilerKeyDoor bulkhead frame & Socket_Door_PMU_TowerSpire at (10.35, 9.00, -18.825)
	InteriorKitScript.add_portal_frame_and_reveals(
		buckets,
		col_root,
		sockets_root,
		Vector3(10.35, 9.00, -18.825),
		Vector3.BACK,
		2.80,
		3.00,
		WALL_T,
		true,
		SOCKET_DOOR_SPIRE
	)

	_build_sable_broadcast_console(buckets, col_root, sockets_root)


static func _build_sable_broadcast_console(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	sockets_root: Node3D
) -> void:
	var st_walnut: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_WOOD,
		MaterialLibraryScript.get_oak_wood(&"walnut")
	)
	var st_metal: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_gold_vu: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.78, 0.22, 1.0), 2.15)
	)
	var st_cyan_vu: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(0.18, 0.90, 1.0, 1.0), 2.05)
	)

	# Sable 99.9 FM Broadcast Console at (10.35, 9.00, -8.35), strictly inside Z in [-8.90, -7.40]
	InteriorKitScript.add_solid_aabb(st_metal, Vector3(9.20, 9.00, -8.82), Vector3(11.50, 9.76, -7.82))
	InteriorKitScript.add_solid_aabb(st_walnut, Vector3(9.15, 9.76, -8.86), Vector3(11.55, 9.83, -7.78))

	# Twin 19-inch rackmount FM exciter bays + glowing Old Gold & cyan VU displays
	InteriorKitScript.add_solid_aabb(st_metal, Vector3(9.25, 9.83, -8.18), Vector3(10.22, 10.58, -7.45))
	InteriorKitScript.add_solid_aabb(st_metal, Vector3(10.48, 9.83, -8.18), Vector3(11.45, 10.58, -7.45))
	InteriorKitScript.add_solid_aabb(st_gold_vu, Vector3(9.35, 10.22, -8.20), Vector3(10.12, 10.46, -8.17))
	InteriorKitScript.add_solid_aabb(st_cyan_vu, Vector3(10.58, 10.22, -8.20), Vector3(11.35, 10.46, -8.17))
	InteriorKitScript.add_solid_aabb(st_gold_vu, Vector3(9.85, 9.835, -8.62), Vector3(10.85, 9.865, -8.28))

	# Articulated broadcast boom mic arm & brass studio capsule
	InteriorKitScript.add_solid_box(st_metal, Vector3(10.35, 10.08, -8.32), Vector3(0.04, 0.50, 0.04))
	InteriorKitScript.add_solid_box(st_bronze, Vector3(10.35, 10.28, -8.48), Vector3(0.06, 0.14, 0.06))

	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"PMU_SableBroadcastConsole_Col",
		Vector3(9.15, 9.00, -8.88),
		Vector3(11.55, 10.60, -7.40)
	)

	_ensure_socket(
		sockets_root,
		SOCKET_SABLE_CONSOLE,
		Transform3D(Basis.IDENTITY, Vector3(10.35, 9.00, -9.50))
	)


# ==============================================================================
# 9. Explicit Doorway & Exterior Portal Floor Bridges (Zero Jolt Capsule Seams!)
# ==============================================================================

static func _add_floor_bridge(
	st_floor: SurfaceTool,
	col_root: Node3D,
	bridge_name: String,
	x0: float,
	x1: float,
	z0: float,
	z1: float,
	floor_y: float,
	solid_apron: bool
) -> void:
	if solid_apron:
		InteriorKitScript.add_solid_aabb(
			st_floor,
			Vector3(x0, floor_y - SLAB_T, z0),
			Vector3(x1, floor_y, z1)
		)
	else:
		var vc_f: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.0)
		InteriorKitScript.emit_quad_facing(
			st_floor,
			Vector3(x0, floor_y, z0),
			Vector3(x1, floor_y, z0),
			Vector3(x1, floor_y, z1),
			Vector3(x0, floor_y, z1),
			Vector3.UP,
			1.0,
			vc_f
		)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		bridge_name,
		Vector3(x0, floor_y - SLAB_T, z0),
		Vector3(x1, floor_y, z1)
	)


static func _build_portal_and_doorway_floor_bridges(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	include_side_wings: bool
) -> void:
	var st_terrazzo: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_terrazzo_floor(&"default")
	)
	var st_terrazzo_dark: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_FLOORS,
		MaterialLibraryScript.get_terrazzo_floor(&"dark")
	)

	# 1. Exterior Portal Threshold Aprons (extending 1.20m outside all 3 exterior portals)
	_add_floor_bridge(
		st_terrazzo,
		col_root,
		"PMU_Bridge_PortalSouth",
		-2.20,
		2.20,
		18.95,
		20.65,
		0.00,
		true
	)
	_add_floor_bridge(
		st_terrazzo,
		col_root,
		"PMU_Bridge_PortalNorth",
		-2.00,
		2.00,
		-20.65,
		-18.95,
		0.00,
		true
	)
	_add_floor_bridge(
		st_terrazzo_dark,
		col_root,
		"PMU_Bridge_PortalWestStewart",
		-26.45,
		-24.75,
		-10.40,
		-6.40,
		-4.50,
		true
	)

	if not include_side_wings:
		return

	# 2. Spire 3F Bulkhead Threshold Apron (extending 1.20m outside Socket_Door_PMU_TowerSpire)
	_add_floor_bridge(
		st_terrazzo,
		col_root,
		"PMU_Bridge_TowerSpireBulkhead",
		8.75,
		11.95,
		-20.25,
		-18.55,
		9.00,
		true
	)

	# 3. All 6 Interior 0.45m Wall-Gap Doorway Floor Bridges
	_add_floor_bridge(st_terrazzo, col_root, "PMU_Bridge_SagamoreNorth", 7.95, 8.50, 0.90, 4.50, 0.00, false)
	_add_floor_bridge(st_terrazzo, col_root, "PMU_Bridge_SagamoreSouth", 7.95, 8.50, 11.70, 15.30, 0.00, false)
	_add_floor_bridge(st_terrazzo, col_root, "PMU_Bridge_SpireEntry", 7.95, 8.50, -15.30, -11.70, 0.00, false)
	_add_floor_bridge(st_terrazzo, col_root, "PMU_Bridge_WestAtrium1F", -8.50, -7.95, 6.20, 10.00, 0.00, false)
	_add_floor_bridge(st_terrazzo, col_root, "PMU_Bridge_RackAndRollGF", -8.50, -7.95, -10.50, -6.30, -4.50, false)
	_add_floor_bridge(st_terrazzo_dark, col_root, "PMU_Bridge_StewartTunnelGF", -15.70, -15.15, -10.40, -6.40, -4.50, false)


# ==============================================================================
# 10. Tier 2 Shadowless Distance-Faded Lighting (`9` Light3D <= 11 Budget!)
# ==============================================================================

static func _build_tier2_lighting(lights_root: Node3D) -> void:
	# 4 Great Hall warm Tudor-Gothic chandelier / vitrine lights
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_GreatHall_North",
		Vector3(0.0, 6.20, -11.50),
		Color(1.0, 0.88, 0.68, 1.0),
		1.45,
		16.5
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_GreatHall_Cross",
		Vector3(0.0, 6.20, -2.50),
		Color(1.0, 0.90, 0.72, 1.0),
		1.45,
		16.5
	)
	InteriorKitScript.add_interior_spot_light(
		lights_root,
		"Light_GreatHall_ScaleModel",
		Vector3(0.0, 6.40, 4.50),
		Vector3(0.0, 0.90, 4.50),
		Color(1.0, 0.93, 0.80, 1.0),
		1.95,
		14.0,
		46.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_GreatHall_South",
		Vector3(0.0, 6.20, 12.50),
		Color(1.0, 0.88, 0.68, 1.0),
		1.45,
		16.5
	)

	# 5 Side-Wing & Basement Lights (Sagamore Lounge, West Stair, Stewart Tunnel, Rack & Roll, Spire 3F)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_Sagamore_Hearth",
		Vector3(16.20, 2.80, 6.25),
		Color(1.0, 0.78, 0.52, 1.0),
		1.50,
		15.5
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_WestStair_Atrium",
		Vector3(-11.825, 2.40, -1.50),
		Color(1.0, 0.91, 0.76, 1.0),
		1.40,
		16.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_Stewart_Tunnel",
		Vector3(-20.20, -1.40, -8.40),
		Color(1.0, 0.90, 0.76, 1.0),
		1.25,
		12.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_RackAndRoll_Lanes",
		Vector3(3.80, -1.35, -3.50),
		Color(1.0, 0.89, 0.72, 1.0),
		1.55,
		19.5
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_Spire_Mezzanine",
		Vector3(12.80, 11.40, -12.80),
		Color(1.0, 0.86, 0.64, 1.0),
		1.45,
		16.0
	)
