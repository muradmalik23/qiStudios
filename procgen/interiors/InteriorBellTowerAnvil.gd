class_name InteriorBellTowerAnvil
extends RefCounted
## Procedural 4-Space Subterranean Climax Interior for Protocol: Boilermaker:
##   1. Surface Bell Tower Base Vestibule & Glazed Headhouse Gallery (Y = 0.0m)
##   2. Vertical Armored Elevator Shaft & 14-Flight Clockwise Stair Helix (0.0m -> -12.0m -> -28.0m)
##   3. Reinforced -12.0m Bell Tower Sub-Vault & Cyan Decontamination Airlock
##   4. -28.0m Anvil-X Singularity Cryo-Cavern (44m Vault, LN2 Moat, 3 Radial Catwalks,
##      24 MultiMesh Quantum Racks, Central AURELIUS Island & Old Gold Dilution Chandelier)
##
## Strictly uses 100% dry indoor StandardMaterial3D variants (zero rain-wetness shaders),
## CW inward normals on all interior shells/vaults, Jolt WORLD_STATIC (0x01) colliders,
## and 3-tier streaming support (Tier 0 threshold, Tier 1 surface headhouse, Tier 2 full complex).

const InteriorKitScript = preload("res://procgen/InteriorKit.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")

const BUILDING_ID: StringName = &"bell_tower_anvil"
const DISPLAY_NAME: String = "Bell Tower · Anvil-X Singularity Cryo-Cavern"
const CANONICAL_WORLD_POS: Vector3 = Vector3(0.0, 0.0, 0.0)
const CANONICAL_YAW_DEG: float = 0.0
const INTERIOR_BOUNDS_LOCAL: AABB = AABB(Vector3(-23.0, -31.5, -31.5), Vector3(46.0, 37.0, 54.5))
const SURFACE_BOUNDS_LOCAL: AABB = AABB(Vector3(-5.8, -0.5, -31.0), Vector3(11.6, 5.8, 37.0))

const BOILERKEY_DOOR_SCENE_PATH: String = "res://entities/interactables/BoilerKeyDoor.tscn"
const HACKABLE_TERMINAL_SCENE_PATH: String = "res://entities/interactables/HackableTerminal.tscn"

# Shaft & Stair Helix Constants (Centered at X = 0.0, Z = -25.5)
const SHAFT_CENTER_Z: float = -25.50
const SHAFT_X_MIN: float = -4.95
const SHAFT_X_MAX: float = 4.95
const SHAFT_Z_MIN: float = -30.45
const SHAFT_Z_MAX: float = -20.55
const CAGE_X_MIN: float = -2.05
const CAGE_X_MAX: float = 2.05
const CAGE_Z_MIN: float = -27.55
const CAGE_Z_MAX: float = -23.45
const LANDING_SLAB_T: float = 0.28
const STAIR_FLIGHT_RISE: float = 2.00
const STAIR_FLIGHT_RUN: float = 4.10
const STAIR_FLIGHT_WIDTH: float = 2.84

# Deep Cryo-Cavern Constants (Centered at X = 0.0, Y = -28.0, Z = 0.0)
const CAVERN_DECK_Y: float = -28.00
const CAVERN_MOAT_Y: float = -30.20
const CAVERN_R_OUTER: float = 22.00
const CAVERN_R_RING_INNER: float = 16.50
const CAVERN_R_ISLAND: float = 7.00
const CATWALK_CLEAR_WIDTH: float = 3.60
const CATWALK_DECK_WIDTH: float = 3.82
const GUARDRAIL_HEIGHT: float = 1.05

static var _scene_cache: Dictionary = {}


# ==============================================================================
# 1. Standardized Static API & Metadata
# ==============================================================================

static func clear_cache() -> void:
	_scene_cache.clear()


static func build(tier: int = 2, mode: StringName = &"standalone") -> Node3D:
	return build_interior(tier, mode)


static func get_portal_specs() -> Array[Dictionary]:
	var specs: Array[Dictionary] = [
		{
			"portal_id": &"Portal_Surface_TowerBase",
			"id": &"Portal_Surface_TowerBase",
			"local_pos": Vector3(0.0, 0.0, 6.0),
			"position": Vector3(0.0, 0.0, 6.0),
			"local_normal": Vector3(0.0, 0.0, 1.0),
			"normal": Vector3(0.0, 0.0, 1.0),
			"width": 2.80,
			"height": 3.00,
			"door_socket": &"Socket_Door_BellTower_Surface",
			"boilerkey_door": true,
			"level": &"surface",
		},
		{
			"portal_id": &"Portal_SubVault_Tunnel",
			"id": &"Portal_SubVault_Tunnel",
			"local_pos": Vector3(-14.0, -12.0, 0.0),
			"position": Vector3(-14.0, -12.0, 0.0),
			"local_normal": Vector3(-1.0, 0.0, 0.0),
			"normal": Vector3(-1.0, 0.0, 0.0),
			"width": 3.20,
			"height": 3.20,
			"door_socket": &"Socket_Door_Anvil_SubVault",
			"boilerkey_door": true,
			"level": &"sub_vault",
		},
	]
	return specs


static func get_building_metadata() -> Dictionary:
	var indoor_volumes: Array[AABB] = [
		AABB(Vector3(-2.50, -0.40, 5.70), Vector3(5.00, 3.60, 2.40)),
		AABB(Vector3(-5.95, -0.40, -5.25), Vector3(11.90, 5.20, 11.10)),
		AABB(Vector3(-2.20, -0.40, -16.65), Vector3(4.40, 4.40, 11.45)),
		AABB(Vector3(-4.95, -0.40, -20.60), Vector3(7.15, 4.40, 4.00)),
		AABB(Vector3(-5.00, -28.60, -30.50), Vector3(10.00, 33.40, 10.05)),
		AABB(Vector3(-16.10, -12.50, -20.60), Vector3(20.20, 5.70, 29.70)),
		AABB(Vector3(-22.40, -30.60, -21.00), Vector3(44.80, 18.20, 43.40)),
	]
	return {
		"building_id": BUILDING_ID,
		"id": BUILDING_ID,
		"display_name": DISPLAY_NAME,
		"name": DISPLAY_NAME,
		"canonical_world_pos": CANONICAL_WORLD_POS,
		"world_pos": CANONICAL_WORLD_POS,
		"canonical_yaw_deg": CANONICAL_YAW_DEG,
		"yaw_deg": CANONICAL_YAW_DEG,
		"interior_bounds_local": INTERIOR_BOUNDS_LOCAL,
		"surface_bounds_local": SURFACE_BOUNDS_LOCAL,
		"indoor_volumes_local": indoor_volumes,
		"has_basement": true,
		"portals": get_portal_specs(),
	}


static func build_interior(tier: int = 2, mode: StringName = &"standalone") -> Node3D:
	var clamped_tier: int = clampi(tier, 0, 2)

	var root := Node3D.new()
	root.name = "Interior_BellTowerAnvil"
	root.set_meta(&"building_id", BUILDING_ID)
	root.set_meta(&"display_name", DISPLAY_NAME)
	root.set_meta(&"tier", clamped_tier)
	root.set_meta(&"interior_tier", clamped_tier)
	root.set_meta(&"build_mode", mode)

	var meshes_root := Node3D.new()
	meshes_root.name = "Meshes"
	root.add_child(meshes_root)

	var col_root := Node3D.new()
	col_root.name = "Colliders"
	root.add_child(col_root)

	var sockets_root := Node3D.new()
	sockets_root.name = "Sockets"
	root.add_child(sockets_root)

	var lights_root := Node3D.new()
	lights_root.name = "Lights"
	root.add_child(lights_root)

	var props_root := Node3D.new()
	props_root.name = "Props"
	root.add_child(props_root)

	_populate_standard_sockets(sockets_root)

	var buckets: InteriorKitScript.SurfaceBucketSet = InteriorKitScript.create_bucket_set()

	if clamped_tier == 0:
		_build_tier0_surface_threshold(buckets, col_root)
		buckets.commit_to_single_multimaterial_mesh(meshes_root, "BellTower_Tier0_Threshold")
	elif clamped_tier == 1:
		_build_space1_surface_vestibule_and_headhouse(buckets, col_root, false)
		_build_tier1_shaft_headhouse_shell(buckets, col_root)
		buckets.commit_buckets(meshes_root, "BellTower_T1")
		InteriorKitScript.add_interior_reflection_probe(
			lights_root,
			"Probe_BellTower_Headhouse",
			Vector3(0.0, 2.2, -11.5),
			Vector3(12.0, 6.0, 38.0),
			Color(0.26, 0.24, 0.21),
			0.65
		)
	else:
		_build_space1_surface_vestibule_and_headhouse(buckets, col_root, true)
		_build_space2_vertical_shaft_and_helix(buckets, col_root)
		_build_space3_subvault_and_airlock(buckets, col_root)
		_build_space4_cryo_cavern(buckets, col_root, props_root)
		buckets.commit_buckets(meshes_root, "BellTower_T2")
		_build_tier2_lighting_and_probe(lights_root)

	InteriorKitScript.sanitize_interior_hierarchy(root)
	return root


static func mount_interactables(interior_root: Node3D) -> Array[Node3D]:
	var spawned: Array[Node3D] = []
	if not is_instance_valid(interior_root) or not (interior_root is Node3D):
		return spawned

	var tier_val: int = int(interior_root.get_meta(&"tier", interior_root.get_meta(&"interior_tier", 2)))
	if tier_val <= 1:
		InteriorKitScript.sanitize_interior_hierarchy(interior_root)
		_enforce_light_budget_and_config(interior_root, 0)
		return spawned

	var sockets_root: Node3D = interior_root.get_node_or_null("Sockets") as Node3D
	var interactables_root: Node3D = interior_root.get_node_or_null("Interactables") as Node3D
	if interactables_root == null:
		interactables_root = Node3D.new()
		interactables_root.name = "Interactables"
		interior_root.add_child(interactables_root)

	var door_scene: PackedScene = _load_cached_scene(BOILERKEY_DOOR_SCENE_PATH)
	if door_scene != null:
		var surf_sock: Marker3D = _find_socket_marker(sockets_root, interior_root, "Socket_Door_BellTower_Surface")
		if surf_sock != null:
			var existing_surf: Node = interactables_root.get_node_or_null("Door_BellTower_Surface")
			if is_instance_valid(existing_surf) and existing_surf is Node3D:
				spawned.append(existing_surf as Node3D)
			else:
				var surf_inst: Node = door_scene.instantiate()
				if is_instance_valid(surf_inst) and surf_inst is Node3D:
					var surf_door: Node3D = surf_inst as Node3D
					surf_door.name = "Door_BellTower_Surface"
					if surf_door.has_method(&"configure_door"):
						surf_door.call(
							&"configure_door",
							&"DOOR_BELL_TOWER_SURFACE",
							false,
							&"",
							"Bell Tower · Surface Vestibule"
						)
					else:
						surf_door.set(&"door_id", &"DOOR_BELL_TOWER_SURFACE")
						surf_door.set(&"is_locked", false)
					InteriorKitScript.mount_boilerkey_door(surf_door, surf_sock, interactables_root)
					spawned.append(surf_door)

		var vault_sock: Marker3D = _find_socket_marker(sockets_root, interior_root, "Socket_Door_Anvil_SubVault")
		if vault_sock != null:
			var existing_vault: Node = interactables_root.get_node_or_null("Door_Anvil_SubVault")
			if is_instance_valid(existing_vault) and existing_vault is Node3D:
				spawned.append(existing_vault as Node3D)
			else:
				var vault_inst: Node = door_scene.instantiate()
				if is_instance_valid(vault_inst) and vault_inst is Node3D:
					var vault_door: Node3D = vault_inst as Node3D
					vault_door.name = "Door_Anvil_SubVault"
					if vault_door.has_method(&"configure_door"):
						vault_door.call(
							&"configure_door",
							&"DOOR_ANVIL_SUBVAULT",
							true,
							&"",
							"Bell Tower · Sub-Vault Blast Lock"
						)
					else:
						vault_door.set(&"door_id", &"DOOR_ANVIL_SUBVAULT")
						vault_door.set(&"is_locked", true)
					InteriorKitScript.mount_boilerkey_door(vault_door, vault_sock, interactables_root)
					spawned.append(vault_door)

	var term_scene: PackedScene = _load_cached_scene(HACKABLE_TERMINAL_SCENE_PATH)
	if term_scene != null:
		var nexus_sock: Marker3D = _find_socket_marker(sockets_root, interior_root, "Socket_AnvilNexusConsole")
		if nexus_sock != null:
			var existing_term: Node = interactables_root.get_node_or_null("Terminal_AnvilNexus")
			if is_instance_valid(existing_term) and existing_term is Node3D:
				spawned.append(existing_term as Node3D)
			else:
				var term_inst: Node = term_scene.instantiate()
				if is_instance_valid(term_inst) and term_inst is Node3D:
					var nexus_term: Node3D = term_inst as Node3D
					nexus_term.name = "Terminal_AnvilNexus"
					nexus_term.set(&"terminal_id", &"TERM_ANVIL_NEXUS")
					nexus_term.set(&"terminal_type", &"anvil_nexus")
					nexus_term.set(&"display_name", "AURELIUS · Anvil-X Singularity Core")
					interactables_root.add_child(nexus_term)
					nexus_term.transform = nexus_sock.transform
					spawned.append(nexus_term)

	InteriorKitScript.sanitize_interior_hierarchy(interior_root)
	_enforce_light_budget_and_config(interior_root, 12)
	return spawned


# ==============================================================================
# 2. Sockets & Dry Material Helpers
# ==============================================================================

static func _enforce_light_budget_and_config(interior_root: Node3D, max_lights: int) -> void:
	if not is_instance_valid(interior_root) or not (interior_root is Node3D):
		return
	var all_lights: Array[Light3D] = []
	var decor_lights: Array[Light3D] = []
	var lights_container: Node = interior_root.get_node_or_null("Lights")
	var stack: Array[Node] = [interior_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if is_instance_valid(cur) and cur is Light3D:
			var lt: Light3D = cur as Light3D
			lt.shadow_enabled = false
			lt.distance_fade_enabled = true
			lt.distance_fade_begin = 24.0
			lt.distance_fade_length = 8.0
			all_lights.append(lt)
			if is_instance_valid(lights_container) and lt.get_parent() == lights_container:
				decor_lights.append(lt)
		for ch: Node in cur.get_children():
			stack.append(ch)

	if max_lights <= 0:
		for lt_rm: Light3D in all_lights:
			if is_instance_valid(lt_rm):
				var p_rm: Node = lt_rm.get_parent()
				if is_instance_valid(p_rm):
					p_rm.remove_child(lt_rm)
				lt_rm.free()
		return

	var excess: int = all_lights.size() - max_lights
	while excess > 0 and not decor_lights.is_empty():
		var dec_lt: Light3D = decor_lights.pop_back()
		if is_instance_valid(dec_lt):
			var p_dec: Node = dec_lt.get_parent()
			if is_instance_valid(p_dec):
				p_dec.remove_child(dec_lt)
			dec_lt.free()
			excess -= 1


static func _load_cached_scene(res_path: String) -> PackedScene:
	if _scene_cache.has(res_path):
		var cached: Variant = _scene_cache[res_path]
		if is_instance_valid(cached) and cached is PackedScene:
			return cached as PackedScene
	if not ResourceLoader.exists(res_path):
		return null
	var loaded: Resource = ResourceLoader.load(res_path)
	if is_instance_valid(loaded) and loaded is PackedScene:
		var ps: PackedScene = loaded as PackedScene
		_scene_cache[res_path] = ps
		return ps
	return null


static func _find_socket_marker(sockets_root: Node3D, fallback_root: Node3D, marker_name: String) -> Marker3D:
	if is_instance_valid(sockets_root):
		var direct: Node = sockets_root.get_node_or_null(NodePath(marker_name))
		if is_instance_valid(direct) and direct is Marker3D:
			return direct as Marker3D
	if is_instance_valid(fallback_root):
		var found: Node = fallback_root.find_child(marker_name, true, false)
		if is_instance_valid(found) and found is Marker3D:
			return found as Marker3D
	return null


static func _add_marker(parent: Node3D, marker_name: String, pos: Vector3, normal_dir: Vector3 = Vector3.BACK) -> Marker3D:
	var n_horiz := Vector3(normal_dir.x, 0.0, normal_dir.z)
	if n_horiz.length_squared() <= 1e-6:
		n_horiz = Vector3.BACK
	n_horiz = n_horiz.normalized()
	var right: Vector3 = Vector3.UP.cross(n_horiz).normalized()
	var m := Marker3D.new()
	m.name = marker_name
	m.transform = Transform3D(Basis(right, Vector3.UP, n_horiz), pos)
	parent.add_child(m)
	return m


static func _populate_standard_sockets(sockets_root: Node3D) -> void:
	# Surface BoilerKey Portal (+Z outward normal)
	_add_marker(sockets_root, "Portal_Surface_TowerBase", Vector3(0.0, 0.0, 6.0), Vector3(0.0, 0.0, 1.0))
	_add_marker(sockets_root, "Socket_Door_BellTower_Surface", Vector3(0.0, 0.0, 6.0), Vector3(0.0, 0.0, 1.0))

	# -12m Sub-Vault Steam Tunnel Portal (-X outward normal)
	_add_marker(sockets_root, "Portal_SubVault_Tunnel", Vector3(-14.0, -12.0, 0.0), Vector3(-1.0, 0.0, 0.0))
	_add_marker(sockets_root, "Socket_Door_Anvil_SubVault", Vector3(-14.0, -12.0, 0.0), Vector3(-1.0, 0.0, 0.0))

	# Elevator Car Stops along Shaft Center (X = 0.0, Z = -25.5)
	_add_marker(sockets_root, "Socket_ElevatorCar_Top", Vector3(0.0, 0.0, SHAFT_CENTER_Z), Vector3(0.0, 0.0, 1.0))
	_add_marker(sockets_root, "Socket_ElevatorCar_Mid", Vector3(0.0, -12.0, SHAFT_CENTER_Z), Vector3(0.0, 0.0, 1.0))
	_add_marker(sockets_root, "Socket_ElevatorCar_Bottom", Vector3(0.0, CAVERN_DECK_Y, SHAFT_CENTER_Z), Vector3(0.0, 0.0, 1.0))

	# -28m Central Nexus Island Console & Ending Choice Anchors (facing -Z toward Catwalk 0)
	_add_marker(sockets_root, "Socket_AnvilNexusConsole", Vector3(0.0, CAVERN_DECK_Y, 0.0), Vector3(0.0, 0.0, -1.0))
	_add_marker(sockets_root, "Socket_EndingA_HardReset", Vector3(-1.8, CAVERN_DECK_Y, -1.6), Vector3(0.0, 0.0, -1.0))
	_add_marker(sockets_root, "Socket_EndingB_RootAccess", Vector3(1.8, CAVERN_DECK_Y, -1.6), Vector3(0.0, 0.0, -1.0))


# ==============================================================================
# 3. Tier 0 & Space 1 — Surface Bell Tower Vestibule & Glazed Headhouse (Y = 0.0m)
# ==============================================================================

static func _build_tier0_surface_threshold(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var brick_mat: Material = MaterialLibraryScript.get_brick_indoor_dry(&"default")
	var floor_mat: Material = MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	var st_brick: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_BRICK, brick_mat)
	var st_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, floor_mat)

	# Threshold vestibule recess framing (0, 0, +6.0) + standalone exterior walk-in apron to Z = +8.20m
	InteriorKitScript.add_solid_aabb(st_brick, Vector3(-2.60, 0.0, 5.78), Vector3(-1.40, 3.60, 6.22))
	InteriorKitScript.add_solid_aabb(st_brick, Vector3(1.40, 0.0, 5.78), Vector3(2.60, 3.60, 6.22))
	InteriorKitScript.add_solid_aabb(st_brick, Vector3(-2.60, 3.00, 5.78), Vector3(2.60, 3.60, 6.22))
	InteriorKitScript.add_solid_aabb(st_floor, Vector3(-2.60, -0.30, 5.20), Vector3(2.60, 0.0, 8.20))

	InteriorKitScript.add_static_aabb_collider(col_root, "T0_PierL", Vector3(-2.60, 0.0, 5.78), Vector3(-1.40, 3.60, 6.22))
	InteriorKitScript.add_static_aabb_collider(col_root, "T0_PierR", Vector3(1.40, 0.0, 5.78), Vector3(2.60, 3.60, 6.22))
	InteriorKitScript.add_static_aabb_collider(col_root, "T0_Lintel", Vector3(-1.40, 3.00, 5.78), Vector3(1.40, 3.60, 6.22))
	InteriorKitScript.add_static_aabb_collider(col_root, "T0_Floor", Vector3(-2.60, -0.30, 5.20), Vector3(2.60, 0.0, 8.20))

	InteriorKitScript.add_portal_frame_and_reveals(
		buckets,
		col_root,
		null,
		Vector3(0.0, 0.0, 6.0),
		Vector3(0.0, 0.0, 1.0),
		2.80,
		3.00,
		0.44,
		true,
		&""
	)


static func _build_space1_surface_vestibule_and_headhouse(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	open_to_shaft_stairs: bool
) -> void:
	var brick_mat: Material = MaterialLibraryScript.get_brick_indoor_dry(&"default")
	var stone_honed: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var stone_trim: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var floor_terrazzo: Material = MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	var ceil_dark: Material = MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")
	var dark_metal: Material = MaterialLibraryScript.get_dark_metal()
	var bronze_mat: Material = MaterialLibraryScript.get_bronze_gold_metal()
	var glass_mat: Material = MaterialLibraryScript.get_glass_atrium(false)

	# 1A. South Bell Tower Base Vestibule: X in [-5.20, +5.20], Z in [-5.20, +5.80], Y in [0.00, 4.60]
	# South wall thickness 0.40 spans Z in [5.80, 6.20] -> exact portal midpoint at Z = +6.00!
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"SurfaceVestibule",
		AABB(Vector3(-5.20, 0.0, -5.20), Vector3(10.40, 4.60, 11.00)),
		{
			"wall": brick_mat,
			"north_wall": stone_honed,
			"floor": floor_terrazzo,
			"ceiling": ceil_dark,
			"reveal": stone_trim,
			"baseboard": dark_metal,
		},
		[
			{"wall": "south", "center": 0.0, "width": 2.80, "height": 3.00, "frame": false},
			{"wall": "north", "center": 0.0, "width": 3.60, "height": 3.60, "frame": true},
		],
		{"wall_thickness": 0.40, "slab_thickness": 0.35}
	)

	# Flush exterior threshold pad under South BoilerKey portal (Z in [5.75, 8.20], top Y = 0.000m)
	var st_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, floor_terrazzo)
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(-2.60, 0.0, 5.75),
		Vector3(2.60, 0.0, 5.75),
		Vector3(2.60, 0.0, 8.20),
		Vector3(-2.60, 0.0, 8.20),
		Vector3.UP,
		1.0
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"SurfacePortalThresholdFloor",
		Vector3(-2.60, -0.35, 5.75),
		Vector3(2.60, 0.0, 8.20)
	)

	# Surface BoilerKey portal frame facing +Z at exact (0.0, 0.0, +6.0)
	InteriorKitScript.add_portal_frame_and_reveals(
		buckets,
		col_root,
		null,
		Vector3(0.0, 0.0, 6.0),
		Vector3(0.0, 0.0, 1.0),
		2.80,
		3.00,
		0.40,
		true,
		&""
	)

	# Vestibule Old Gold donor frieze & recessed ceiling troffers
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, bronze_mat)
	InteriorKitScript.add_solid_aabb(st_bronze, Vector3(-5.18, 3.35, -5.18), Vector3(-5.14, 3.45, 5.78))
	InteriorKitScript.add_solid_aabb(st_bronze, Vector3(5.14, 3.35, -5.18), Vector3(5.18, 3.45, 5.78))
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-4.40, -4.40, 8.80, 9.40),
		4.60,
		2,
		2,
		Vector2(1.20, 0.60),
		true,
		2.0
	)

	# 1B. Narrow Glazed Maintenance Headhouse Gallery: X in [-2.20, +2.20], Z in [-16.60, -5.20], Y in [0.00, 4.20]
	# Clears BellTowerBuilder's [-2.95, +2.95] North arch piers with 0.75m margin on each side!
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"HeadhouseGalleryStem",
		AABB(Vector3(-2.20, 0.0, -16.60), Vector3(4.40, 4.20, 11.40)),
		{
			"wall": glass_mat,
			"floor": floor_terrazzo,
			"ceiling": ceil_dark,
			"reveal": stone_trim,
			"baseboard": dark_metal,
		},
		[],
		{
			"wall_thickness": 0.18,
			"slab_thickness": 0.35,
			"omit_faces": ["south", "north"],
		}
	)

	# Structural dark-steel curtain-wall mullions along Headhouse Gallery (visual inside wall plane)
	var st_metal: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, dark_metal)
	for m_i: int in range(6):
		var mz: float = -6.20 - float(m_i) * 1.95
		for sx: float in [-1.0, 1.0]:
			InteriorKitScript.add_solid_box(
				st_metal,
				Vector3(sx * 2.24, 2.10, mz),
				Vector3(0.12, 4.20, 0.12)
			)
		InteriorKitScript.add_solid_box(
			st_metal,
			Vector3(0.0, 4.12, mz),
			Vector3(4.40, 0.14, 0.12)
		)

	# 1C. North Headhouse Turn Alcove: X in [-4.95, +2.20], Z in [-20.55, -16.60], Y in [0.00, 4.20]
	# Shifts cleanly West so the player enters the Shaft at SW Top (X in [-4.90, -2.10]) with 3.72m stair headroom!
	var north_alcove_omit: Array = ["north"] if open_to_shaft_stairs else []
	var north_alcove_ops: Array = []
	if not open_to_shaft_stairs:
		north_alcove_ops.append({"wall": "north", "center": -3.50, "width": 2.80, "height": 3.40, "frame": true})

	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"HeadhouseNorthAlcove",
		AABB(Vector3(-4.95, 0.0, -20.55), Vector3(7.15, 4.20, 3.95)),
		{
			"wall": stone_honed,
			"west_wall": glass_mat,
			"east_wall": glass_mat,
			"floor": floor_terrazzo,
			"ceiling": ceil_dark,
			"reveal": stone_trim,
			"baseboard": dark_metal,
		},
		north_alcove_ops,
		{
			"wall_thickness": 0.24,
			"slab_thickness": 0.35,
			"omit_faces": ["south"] + north_alcove_omit,
		}
	)

	# Seal the South-West shoulder of the North Alcove (X in [-5.19, -2.20] at Z = -16.60)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"HeadhouseAlcoveSouthShoulder",
		&"x",
		-16.48,
		-5.19,
		-2.18,
		0.0,
		4.20,
		stone_honed,
		[],
		0.24
	)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-1.60, -16.20, 3.20, 10.40),
		4.20,
		1,
		3,
		Vector2(1.00, 0.55),
		false,
		1.9
	)


static func _build_tier1_shaft_headhouse_shell(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var stone_honed: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var floor_epoxy: Material = MaterialLibraryScript.get_epoxy_shop_floor(&"cold_aisle")
	var ceil_dark: Material = MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")
	var dark_metal: Material = MaterialLibraryScript.get_dark_metal()

	# Sealed surface-only Shaft Headhouse room for Tier 1 (Y in [0.00, 4.80], solid floor at Y = 0.00)
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"Tier1ShaftHeadhouse",
		AABB(Vector3(SHAFT_X_MIN, 0.0, SHAFT_Z_MIN), Vector3(9.90, 4.80, 9.90)),
		{
			"wall": stone_honed,
			"floor": floor_epoxy,
			"ceiling": ceil_dark,
			"baseboard": dark_metal,
		},
		[
			{"wall": "south", "center": -3.50, "width": 2.80, "height": 3.40, "frame": true},
		],
		{"wall_thickness": 0.40, "slab_thickness": 0.35}
	)
	_build_elevator_cage_segment(buckets, col_root, 0.0, 4.65, "T1")


# ==============================================================================
# 4. Space 2 — Vertical Armored Elevator Shaft & 14-Flight Clockwise Helix
# ==============================================================================

static func _build_space2_vertical_shaft_and_helix(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var stone_honed: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var stone_trim: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var floor_epoxy: Material = MaterialLibraryScript.get_epoxy_shop_floor(&"cold_aisle")
	var ceil_dark: Material = MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")
	var dark_metal: Material = MaterialLibraryScript.get_dark_metal()
	var bronze_mat: Material = MaterialLibraryScript.get_bronze_gold_metal()

	# 2A. Outer 9.90m x 9.90m Armored Shaft Shell: X in [-4.95, +4.95], Z in [-30.45, -20.55], Y in [-28.00, +4.80]
	# South wall at Z = -20.55 has 3 level openings aligned with SW corner (center X = -3.50):
	#   1) Surface Y = 0.00m (sill_y = 28.00, 2.80m x 3.40m)
	#   2) Sub-Vault Y = -12.00m (sill_y = 16.00, 2.80m x 3.40m)
	#   3) Cryo-Cavern Y = -28.00m (sill_y = 0.00, 2.80m x 3.60m)
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"VerticalArmoredShaft",
		AABB(Vector3(SHAFT_X_MIN, CAVERN_DECK_Y, SHAFT_Z_MIN), Vector3(9.90, 32.80, 9.90)),
		{
			"wall": stone_honed,
			"floor": floor_epoxy,
			"ceiling": ceil_dark,
			"reveal": stone_trim,
			"baseboard": dark_metal,
		},
		[
			{"wall": "south", "center": -3.50, "sill_y": 28.00, "width": 2.80, "height": 3.40, "frame": false},
			{"wall": "south", "center": -3.50, "sill_y": 16.00, "width": 2.80, "height": 3.40, "frame": false},
			{"wall": "south", "center": -3.50, "sill_y": 0.00, "width": 2.80, "height": 3.60, "frame": true},
		],
		{
			"wall_thickness": 0.42,
			"slab_thickness": 0.40,
			"baseboards": false,
		}
	)

	# Crisp portal architrave frames at Y = 0.00m and Y = -12.00m shaft doorways (zero bottom sill protrusion!)
	var st_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, stone_trim)
	for door_y: float in [0.0, -12.0]:
		var dh: float = 3.40
		InteriorKitScript.add_solid_aabb(st_trim, Vector3(-4.98, door_y, -20.60), Vector3(-4.90, door_y + dh, -20.10))
		InteriorKitScript.add_solid_aabb(st_trim, Vector3(-2.10, door_y, -20.60), Vector3(-1.98, door_y + dh, -20.10))
		InteriorKitScript.add_solid_aabb(st_trim, Vector3(-4.98, door_y + dh, -20.60), Vector3(-1.98, door_y + dh + 0.14, -20.10))

	# Horizontal dark-steel structural ring girders every 4.0m inside outer shaft walls (visual recess)
	var st_metal: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, dark_metal)
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, bronze_mat)
	for g_i: int in range(8):
		var gy: float = -26.0 + float(g_i) * 4.0
		InteriorKitScript.add_solid_aabb(st_metal, Vector3(SHAFT_X_MIN, gy, SHAFT_Z_MIN), Vector3(SHAFT_X_MAX, gy + 0.14, SHAFT_Z_MIN + 0.04))
		InteriorKitScript.add_solid_aabb(st_metal, Vector3(SHAFT_X_MIN, gy, SHAFT_Z_MAX), Vector3(SHAFT_X_MIN + 0.04, gy + 0.14, SHAFT_Z_MAX))
		InteriorKitScript.add_solid_aabb(st_metal, Vector3(SHAFT_X_MIN, gy, SHAFT_Z_MIN), Vector3(SHAFT_X_MIN + 0.04, gy + 0.14, SHAFT_Z_MAX))
		InteriorKitScript.add_solid_aabb(st_metal, Vector3(SHAFT_X_MAX - 0.04, gy, SHAFT_Z_MIN), Vector3(SHAFT_X_MAX, gy + 0.14, SHAFT_Z_MAX))

	# 2B. Central 4.10m x 4.10m Glazed & Steel Elevator Guide-Rail Cage (X in [-2.05, +2.05], Z in [-27.55, -23.45])
	# Completely encloses the central elevator drop from Y = -28.00m to Y = +4.65m!
	_build_elevator_cage_segment(buckets, col_root, CAVERN_DECK_Y, 4.65, "T2")
	_build_parked_elevator_cab_visual(buckets, Vector3(0.0, CAVERN_DECK_Y, SHAFT_CENTER_Z))

	# 2C. Top Y = 0.00m Shaft Walkway connecting SW Entry -> West -> NW -> North -> NE (L0)
	# Minimum clear headroom over flights below is 3.72m (at SW over L2 = -4.0m), rising to 7.72m at NE!
	_add_shaft_slab(buckets, col_root, "ShaftTop_SW", SHAFT_X_MIN, CAGE_X_MIN, CAGE_Z_MAX, SHAFT_Z_MAX + 0.42, 0.0, floor_epoxy)
	_add_shaft_slab(buckets, col_root, "ShaftTop_West", SHAFT_X_MIN, CAGE_X_MIN, CAGE_Z_MIN, CAGE_Z_MAX, 0.0, floor_epoxy)
	_add_shaft_slab(buckets, col_root, "ShaftTop_NW", SHAFT_X_MIN, CAGE_X_MIN, SHAFT_Z_MIN, CAGE_Z_MAX - 4.10, 0.0, floor_epoxy)
	_add_shaft_slab(buckets, col_root, "ShaftTop_North", CAGE_X_MIN, CAGE_X_MAX, SHAFT_Z_MIN, CAGE_Z_MIN + 2.90, 0.0, floor_epoxy)

	# Safety guardrail at East edge of SW Top Platform (X = -2.09, Z in [-23.45, -20.55]) preventing drop onto Flight 1
	_add_guardrail_box(
		buckets,
		col_root,
		"ShaftTop_SW_EastGuard",
		Vector3(CAGE_X_MIN - 0.04, 0.0, CAGE_Z_MAX),
		Vector3(CAGE_X_MIN - 0.04, 0.0, SHAFT_Z_MAX),
		GUARDRAIL_HEIGHT
	)

	# 2D. Corner Landings L0..L14 (Y = 0.0, -2.0, -4.0, ..., -28.0m)
	for l_idx: int in range(15):
		var ly: float = -float(l_idx) * STAIR_FLIGHT_RISE
		var corner: int = l_idx % 4
		var lx0: float = 0.0
		var lx1: float = 0.0
		var lz0: float = 0.0
		var lz1: float = 0.0
		match corner:
			0: # NE
				lx0 = CAGE_X_MAX
				lx1 = SHAFT_X_MAX
				lz0 = SHAFT_Z_MIN
				lz1 = CAGE_Z_MIN
			1: # SE
				lx0 = CAGE_X_MAX
				lx1 = SHAFT_X_MAX
				lz0 = CAGE_Z_MAX
				lz1 = SHAFT_Z_MAX
			2: # SW
				lx0 = SHAFT_X_MIN
				lx1 = CAGE_X_MIN
				lz0 = CAGE_Z_MAX
				lz1 = SHAFT_Z_MAX
			_: # NW
				lx0 = SHAFT_X_MIN
				lx1 = CAGE_X_MIN
				lz0 = SHAFT_Z_MIN
				lz1 = CAGE_Z_MIN

		# At L6 (Y = -12.0m) extend floor pad through the South doorway (Z in [-20.55, -20.13])
		if l_idx == 6:
			lz1 = SHAFT_Z_MAX + 0.42
		# L14 (Y = -28.0m) already sits on the main shaft floor slab, add flush threshold pad to Z = -20.10
		if l_idx < 14:
			_add_shaft_slab(buckets, col_root, "ShaftLanding_L%d" % l_idx, lx0, lx1, lz0, lz1, ly, floor_epoxy)

	# 2E. 14 Continuous Clockwise Stair Flights (0.0m -> -28.0m, slope = 26.00 deg <= 28.5 deg, width = 2.84m)
	# Bounded on both sides by flush outer shaft wall (±4.95) & elevator cage wall (±2.05) -> zero snag!
	for f_idx: int in range(14):
		var y_low: float = -float(f_idx + 1) * STAIR_FLIGHT_RISE
		var y_high: float = -float(f_idx) * STAIR_FLIGHT_RISE
		var side: int = f_idx % 4
		var bot_center := Vector3.ZERO
		var run_dir := Vector3.ZERO
		var wall_rail_a := Vector3.ZERO
		var wall_rail_b := Vector3.ZERO

		match side:
			0: # East side: NE (y_high) -> SE (y_low), ascending dir = -Z
				bot_center = Vector3(3.50, y_low, CAGE_Z_MAX)
				run_dir = Vector3(0.0, 0.0, -1.0)
				wall_rail_a = Vector3(SHAFT_X_MAX - 0.04, y_low + 0.95, CAGE_Z_MAX)
				wall_rail_b = Vector3(SHAFT_X_MAX - 0.04, y_high + 0.95, CAGE_Z_MIN)
			1: # South side: SE (y_high) -> SW (y_low), ascending dir = +X
				bot_center = Vector3(CAGE_X_MIN, y_low, -22.00)
				run_dir = Vector3(1.0, 0.0, 0.0)
				wall_rail_a = Vector3(CAGE_X_MIN, y_low + 0.95, SHAFT_Z_MAX - 0.04)
				wall_rail_b = Vector3(CAGE_X_MAX, y_high + 0.95, SHAFT_Z_MAX - 0.04)
			2: # West side: SW (y_high) -> NW (y_low), ascending dir = +Z
				bot_center = Vector3(-3.50, y_low, CAGE_Z_MIN)
				run_dir = Vector3(0.0, 0.0, 1.0)
				wall_rail_a = Vector3(SHAFT_X_MIN + 0.04, y_low + 0.95, CAGE_Z_MIN)
				wall_rail_b = Vector3(SHAFT_X_MIN + 0.04, y_high + 0.95, CAGE_Z_MAX)
			_: # North side: NW (y_high) -> NE (y_low), ascending dir = -X
				bot_center = Vector3(CAGE_X_MAX, y_low, -29.00)
				run_dir = Vector3(-1.0, 0.0, 0.0)
				wall_rail_a = Vector3(CAGE_X_MAX, y_low + 0.95, SHAFT_Z_MIN + 0.04)
				wall_rail_b = Vector3(CAGE_X_MIN, y_high + 0.95, SHAFT_Z_MIN + 0.04)

		InteriorKitScript.add_stair_flight(
			buckets,
			col_root,
			"ShaftHelixFlight_%02d" % f_idx,
			bot_center,
			run_dir,
			STAIR_FLIGHT_WIDTH,
			STAIR_FLIGHT_RISE,
			STAIR_FLIGHT_RUN,
			stone_trim,
			dark_metal,
			false
		)

		# Sleek 3cm bronze wall-mounted handrail visual (no protruding box collider)
		var delta_r: Vector3 = wall_rail_b - wall_rail_a
		var r_len: float = delta_r.length()
		if r_len > 0.1:
			var rz: Vector3 = delta_r / r_len
			var rx: Vector3 = Vector3.UP.cross(rz).normalized()
			var ry: Vector3 = rz.cross(rx).normalized()
			InteriorKitScript.add_solid_box(
				st_bronze,
				0.5 * (wall_rail_a + wall_rail_b),
				Vector3(0.032, 0.038, r_len),
				1.0,
				Basis(rx, ry, rz)
			)


static func _add_shaft_slab(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	slab_name: String,
	x0: float,
	x1: float,
	z0: float,
	z1: float,
	y_top: float,
	floor_mat: Material
) -> void:
	var st_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, floor_mat)
	var st_ceil: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_CEILINGS,
		MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")
	)
	var st_metal: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var y_bot: float = y_top - LANDING_SLAB_T

	InteriorKitScript.add_solid_aabb(st_metal, Vector3(x0, y_bot, z0), Vector3(x1, y_top - 0.015, z1))
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(x0, y_top, z0),
		Vector3(x1, y_top, z0),
		Vector3(x1, y_top, z1),
		Vector3(x0, y_top, z1),
		Vector3.UP,
		1.0
	)
	InteriorKitScript.emit_quad_facing(
		st_ceil,
		Vector3(x0, y_bot, z1),
		Vector3(x1, y_bot, z1),
		Vector3(x1, y_bot, z0),
		Vector3(x0, y_bot, z0),
		Vector3.DOWN,
		1.0
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		slab_name,
		Vector3(x0, y_bot, z0),
		Vector3(x1, y_top, z1)
	)


static func _build_elevator_cage_segment(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	y_bot: float,
	y_top: float,
	tag: String
) -> void:
	var h: float = y_top - y_bot
	if h <= 0.1:
		return
	var y_mid: float = 0.5 * (y_bot + y_top)
	var dark_metal: Material = MaterialLibraryScript.get_dark_metal()
	var bronze_mat: Material = MaterialLibraryScript.get_bronze_gold_metal()
	var glass_mat: Material = MaterialLibraryScript.get_glass_atrium(false)

	var st_metal: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, dark_metal)
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, bronze_mat)
	var st_glass: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, glass_mat)

	# 4 corner steel guide-rail columns strictly inside [-2.05, +2.05] x [-27.55, -23.45]
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var cx: float = sx * 1.97
			var cz: float = SHAFT_CENTER_Z + sz * 1.97
			InteriorKitScript.add_solid_box(st_metal, Vector3(cx, y_mid, cz), Vector3(0.16, h, 0.16))
		# Central elevator guide T-rails along X = ±1.82, Z = -25.5
		InteriorKitScript.add_solid_box(st_bronze, Vector3(sx * 1.82, y_mid, SHAFT_CENTER_Z), Vector3(0.08, h, 0.14))

	# Glazed elevator shaft walls + horizontal cross-braces every 2.0m
	var panel_w: float = 3.78
	InteriorKitScript.add_solid_box(st_glass, Vector3(0.0, y_mid, CAGE_Z_MIN + 0.03), Vector3(panel_w, h, 0.03))
	InteriorKitScript.add_solid_box(st_glass, Vector3(0.0, y_mid, CAGE_Z_MAX - 0.03), Vector3(panel_w, h, 0.03))
	InteriorKitScript.add_solid_box(st_glass, Vector3(CAGE_X_MIN + 0.03, y_mid, SHAFT_CENTER_Z), Vector3(0.03, h, panel_w))
	InteriorKitScript.add_solid_box(st_glass, Vector3(CAGE_X_MAX - 0.03, y_mid, SHAFT_CENTER_Z), Vector3(0.03, h, panel_w))

	var ring_count: int = maxi(int(floor(h / 2.0)), 1)
	for r_i: int in range(ring_count + 1):
		var ry: float = minf(y_bot + float(r_i) * 2.0, y_top - 0.06)
		InteriorKitScript.add_solid_aabb(st_metal, Vector3(CAGE_X_MIN, ry, CAGE_Z_MIN), Vector3(CAGE_X_MAX, ry + 0.08, CAGE_Z_MIN + 0.08))
		InteriorKitScript.add_solid_aabb(st_metal, Vector3(CAGE_X_MIN, ry, CAGE_Z_MAX - 0.08), Vector3(CAGE_X_MAX, ry + 0.08, CAGE_Z_MAX))
		InteriorKitScript.add_solid_aabb(st_metal, Vector3(CAGE_X_MIN, ry, CAGE_Z_MIN), Vector3(CAGE_X_MIN + 0.08, ry + 0.08, CAGE_Z_MAX))
		InteriorKitScript.add_solid_aabb(st_metal, Vector3(CAGE_X_MAX - 0.08, ry, CAGE_Z_MIN), Vector3(CAGE_X_MAX, ry + 0.08, CAGE_Z_MAX))

	# 4 flush static wall colliders sealing the 4.10m x 4.10m central cage
	InteriorKitScript.add_static_aabb_collider(col_root, "ElevCageN_%s" % tag, Vector3(CAGE_X_MIN, y_bot, CAGE_Z_MIN), Vector3(CAGE_X_MAX, y_top, CAGE_Z_MIN + 0.12))
	InteriorKitScript.add_static_aabb_collider(col_root, "ElevCageS_%s" % tag, Vector3(CAGE_X_MIN, y_bot, CAGE_Z_MAX - 0.12), Vector3(CAGE_X_MAX, y_top, CAGE_Z_MAX))
	InteriorKitScript.add_static_aabb_collider(col_root, "ElevCageW_%s" % tag, Vector3(CAGE_X_MIN, y_bot, CAGE_Z_MIN), Vector3(CAGE_X_MIN + 0.12, y_top, CAGE_Z_MAX))
	InteriorKitScript.add_static_aabb_collider(col_root, "ElevCageE_%s" % tag, Vector3(CAGE_X_MAX - 0.12, y_bot, CAGE_Z_MIN), Vector3(CAGE_X_MAX, y_top, CAGE_Z_MAX))


static func _build_parked_elevator_cab_visual(
	buckets: InteriorKitScript.SurfaceBucketSet,
	cab_base: Vector3
) -> void:
	var st_metal: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_cyan: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_GLASS_EMISSIVE,
		MaterialLibraryScript.get_emissive_accent(Color(0.14, 0.90, 1.0), 2.4)
	)
	# Armored freight elevator car platform & yoke inside the sealed central cage
	InteriorKitScript.add_solid_box(st_metal, cab_base + Vector3(0.0, 0.12, 0.0), Vector3(3.30, 0.24, 3.30))
	InteriorKitScript.add_solid_box(st_metal, cab_base + Vector3(0.0, 3.10, 0.0), Vector3(3.30, 0.20, 3.30))
	for sx: float in [-1.55, 1.55]:
		for sz: float in [-1.55, 1.55]:
			InteriorKitScript.add_solid_box(st_bronze, cab_base + Vector3(sx, 1.62, sz), Vector3(0.10, 2.80, 0.10))
	InteriorKitScript.add_solid_box(st_cyan, cab_base + Vector3(0.0, 2.94, 1.62), Vector3(2.40, 0.06, 0.04))


# ==============================================================================
# 5. Space 3 — Bell Tower Sub-Vault & Decontamination Airlock (Y = -12.0m)
# ==============================================================================

static func _build_space3_subvault_and_airlock(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var stone_honed: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var stone_trim: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var brick_dark: Material = MaterialLibraryScript.get_brick_indoor_dry(&"dark")
	var floor_epoxy: Material = MaterialLibraryScript.get_epoxy_shop_floor(&"cold_aisle")
	var ceil_dark: Material = MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")
	var dark_metal: Material = MaterialLibraryScript.get_dark_metal()
	var bronze_mat: Material = MaterialLibraryScript.get_bronze_gold_metal()
	var cyan_led: Material = MaterialLibraryScript.get_emissive_accent(Color(0.14, 0.90, 1.0), 2.5)
	var gold_led: Material = MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.76, 0.20), 2.2)

	# 3A. Decontamination Airlock Corridor: X in [-5.20, -1.80], Z in [-20.13, -9.00], Y in [-12.00, -7.80]
	# Connects Shaft L6 (Z = -20.55..-20.13, X in [-4.90, -2.10]) straight South into the Sub-Vault!
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"SubVaultDeconCorridor",
		AABB(Vector3(-5.20, -12.0, -20.13), Vector3(3.40, 4.20, 11.13)),
		{
			"wall": dark_metal,
			"floor": floor_epoxy,
			"ceiling": ceil_dark,
			"reveal": stone_trim,
			"baseboard": bronze_mat,
		},
		[],
		{
			"wall_thickness": 0.30,
			"slab_thickness": 0.35,
			"omit_faces": ["north", "south"],
		}
	)

	# Seal narrow side cheeks at Z = -20.13 outside the 2.80m [-4.90, -2.10] Shaft L6 opening
	var st_metal: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, dark_metal)
	var st_cyan: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, cyan_led)
	var st_gold: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, gold_led)
	InteriorKitScript.add_solid_aabb(st_metal, Vector3(-5.50, -12.0, -20.55), Vector3(-4.90, -7.80, -20.10))
	InteriorKitScript.add_solid_aabb(st_metal, Vector3(-2.10, -12.0, -20.55), Vector3(-1.50, -7.80, -20.10))
	InteriorKitScript.add_solid_aabb(st_metal, Vector3(-5.50, -8.60, -20.55), Vector3(-1.50, -7.80, -20.10))

	# 3 Glowing Cyan Decontamination Scanner Arches (clear opening 3.04m wide x 3.75m high -> zero snag!)
	for z_arch: float in [-17.60, -14.60, -11.60]:
		InteriorKitScript.add_solid_aabb(st_metal, Vector3(-5.20, -12.0, z_arch - 0.16), Vector3(-5.02, -7.80, z_arch + 0.16))
		InteriorKitScript.add_solid_aabb(st_metal, Vector3(-1.98, -12.0, z_arch - 0.16), Vector3(-1.80, -7.80, z_arch + 0.16))
		InteriorKitScript.add_solid_aabb(st_metal, Vector3(-5.20, -8.15, z_arch - 0.16), Vector3(-1.80, -7.80, z_arch + 0.16))
		InteriorKitScript.add_solid_aabb(st_cyan, Vector3(-5.02, -11.85, z_arch - 0.04), Vector3(-4.99, -8.18, z_arch + 0.04))
		InteriorKitScript.add_solid_aabb(st_cyan, Vector3(-2.01, -11.85, z_arch - 0.04), Vector3(-1.98, -8.18, z_arch + 0.04))
		InteriorKitScript.add_solid_aabb(st_cyan, Vector3(-5.00, -8.18, z_arch - 0.04), Vector3(-2.00, -8.15, z_arch + 0.04))

	# 3B. Reinforced Sub-Vault: X in [-13.78, +4.00], Z in [-9.00, +9.00], Y in [-12.00, -7.00]
	# West wall thickness 0.44 spans X in [-14.22, -13.78] -> exact midpoint at X = -14.00!
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"BellTowerSubVault",
		AABB(Vector3(-13.78, -12.0, -9.00), Vector3(17.78, 5.00, 18.00)),
		{
			"wall": stone_honed,
			"west_wall": brick_dark,
			"floor": floor_epoxy,
			"ceiling": ceil_dark,
			"reveal": stone_trim,
			"baseboard": dark_metal,
		},
		[
			{"wall": "north", "center": -3.50, "width": 3.00, "height": 3.60, "frame": true},
			{"wall": "west", "center": 0.0, "width": 3.20, "height": 3.20, "frame": false},
		],
		{"wall_thickness": 0.44, "slab_thickness": 0.38}
	)

	# Flush threshold floor pad extending through Portal_SubVault_Tunnel to X = -16.20 (top Y = -12.000m)
	var st_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, floor_epoxy)
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(-16.20, -12.0, -2.40),
		Vector3(-13.70, -12.0, -2.40),
		Vector3(-13.70, -12.0, 2.40),
		Vector3(-16.20, -12.0, 2.40),
		Vector3.UP,
		1.0
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"SubVaultTunnelThresholdFloor",
		Vector3(-16.20, -12.38, -2.40),
		Vector3(-13.70, -12.0, 2.40)
	)

	# Portal_SubVault_Tunnel BoilerKey blast frame + zero-gap sidelights & transom at exact (-14.0, -12.0, 0.0) facing -X
	InteriorKitScript.add_portal_frame_and_reveals(
		buckets,
		col_root,
		null,
		Vector3(-14.0, -12.0, 0.0),
		Vector3(-1.0, 0.0, 0.0),
		3.20,
		3.20,
		0.44,
		true,
		&"Portal_SubVault_Tunnel"
	)

	# Structural perimeter armored pilasters & ceiling busbars inside Sub-Vault (center & paths 100% clear)
	for pz: float in [-5.80, 5.80]:
		InteriorKitScript.add_solid_aabb(st_metal, Vector3(3.68, -12.0, pz - 0.30), Vector3(4.00, -7.0, pz + 0.30))
		InteriorKitScript.add_solid_aabb(st_gold, Vector3(3.64, -10.8, pz - 0.06), Vector3(3.68, -8.2, pz + 0.06))
	for px: float in [-10.20, -1.20]:
		InteriorKitScript.add_solid_aabb(st_metal, Vector3(px - 0.30, -12.0, 8.68), Vector3(px + 0.30, -7.0, 9.00))
		InteriorKitScript.add_solid_aabb(st_gold, Vector3(px - 0.06, -10.8, 8.64), Vector3(px + 0.06, -8.2, 8.68))

	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-12.60, -7.60, 15.40, 15.20),
		-7.00,
		3,
		3,
		Vector2(1.40, 0.65),
		false,
		2.1
	)


# ==============================================================================
# 6. Space 4 — -28.0m Anvil-X Singularity Cryo-Cavern
# ==============================================================================

static func _get_catwalk_dirs() -> Array[Vector3]:
	return [
		Vector3(0.0, 0.0, -1.0),
		Vector3(0.8660254, 0.0, 0.5),
		Vector3(-0.8660254, 0.0, 0.5),
	]


static func _is_in_catwalk_gap(pt_xz: Vector2, half_gap: float) -> bool:
	var dirs: Array[Vector3] = _get_catwalk_dirs()
	for d: Vector3 in dirs:
		var dir2 := Vector2(d.x, d.z)
		var along: float = pt_xz.dot(dir2)
		if along > 2.0:
			var perp: float = absf(pt_xz.x * dir2.y - pt_xz.y * dir2.x)
			if perp < half_gap:
				return true
	return false


static func _build_space4_cryo_cavern(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	props_root: Node3D
) -> void:
	var stone_honed: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var stone_trim: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var floor_terrazzo: Material = MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	var floor_epoxy: Material = MaterialLibraryScript.get_epoxy_shop_floor(&"cold_aisle")
	var ceil_dark: Material = MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")
	var dark_metal: Material = MaterialLibraryScript.get_dark_metal()
	var bronze_mat: Material = MaterialLibraryScript.get_bronze_gold_metal()
	var cryo_ice_mat: Material = MaterialLibraryScript.get_cryo_ice()
	var cyan_glow: Material = MaterialLibraryScript.get_emissive_accent(Color(0.14, 0.90, 1.0), 2.8)
	var gold_glow: Material = MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.78, 0.22), 2.6)

	var st_wall: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_PLASTER, stone_honed)
	var st_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, stone_trim)
	var st_floor_ep: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, floor_epoxy)
	var st_floor_tz: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, floor_terrazzo)
	var st_ceil: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, ceil_dark)
	var st_metal: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, dark_metal)
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, bronze_mat)
	var st_cryo: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, cryo_ice_mat)
	var st_cyan: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, cyan_glow)
	var st_gold: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, gold_glow)

	var vc_wall := Color(0.88, 0.02, 0.0, 0.1)
	var vc_dome := Color(0.82, 0.02, 0.0, 0.1)
	var vc_floor := Color(0.96, 0.02, 0.0, 0.0)
	var vc_moat := Color(0.98, 0.0, 0.0, 0.0)

	# 4A. Cylindrical Perimeter Wall (R = 22.0m, Y = -28.0m .. -18.5m, 36 segments, CW INWARD normals)
	# Skips the North shaft bulkhead sector (i = 0, 35 -> ±10 deg around North -Z, X in [-3.82, +3.82]..[-7.52, +7.52])
	# and seals side wing cheeks cleanly into the Shaft's East/West walls (X = ±4.95, Z = -20.55)!
	const WALL_SEGS: int = 36
	var wall_y0: float = CAVERN_DECK_Y
	var wall_y1: float = -18.50

	for i: int in range(WALL_SEGS):
		var a0: float = TAU * float(i) / float(WALL_SEGS)
		var a1: float = TAU * float(i + 1) / float(WALL_SEGS)
		var a_mid: float = 0.5 * (a0 + a1)
		# Measure angle from North (-Z): ang = 0 -> (0, -R), ang = PI/2 -> (+R, 0)
		var p0 := Vector3(sin(a0) * CAVERN_R_OUTER, 0.0, -cos(a0) * CAVERN_R_OUTER)
		var p1 := Vector3(sin(a1) * CAVERN_R_OUTER, 0.0, -cos(a1) * CAVERN_R_OUTER)
		var inward_n := Vector3(-sin(a_mid), 0.0, cos(a_mid)).normalized()

		var in_north_shaft_cut: bool = (i == 0 or i == 1 or i == WALL_SEGS - 1 or i == WALL_SEGS - 2)
		if not in_north_shaft_cut:
			InteriorKitScript.emit_quad_facing(
				st_wall,
				Vector3(p0.x, wall_y0, p0.z),
				Vector3(p1.x, wall_y0, p1.z),
				Vector3(p1.x, wall_y1, p1.z),
				Vector3(p0.x, wall_y1, p0.z),
				inward_n,
				0.5,
				vc_wall
			)
			# Vertical structural steel rib along each segment seam
			var rib_basis := Basis(Vector3.UP.cross(inward_n).normalized(), Vector3.UP, inward_n)
			InteriorKitScript.add_solid_box(
				st_metal,
				Vector3(p0.x, 0.5 * (wall_y0 + wall_y1), p0.z) + inward_n * 0.14,
				Vector3(0.24, wall_y1 - wall_y0, 0.28),
				1.0,
				rib_basis
			)
			# Perimeter wall BoxShape3D collider just outside R = 22.0m
			var chord_len: float = (p1 - p0).length() + 0.16
			var seg_mid: Vector3 = 0.5 * (p0 + p1) - inward_n * 0.22
			InteriorKitScript.add_static_box_collider(
				col_root,
				"CavernPerimeterWall_%02d" % i,
				Vector3(seg_mid.x, 0.5 * (wall_y0 + wall_y1), seg_mid.z),
				Vector3(chord_len, wall_y1 - wall_y0 + 1.0, 0.44),
				rib_basis
			)

	# Seal North Bulkhead Cheeks between Shaft (X = ±4.95, Z = -20.55) and Cavern Wall at ±20 deg (X = ±7.52, Z = -20.67)
	var x_20: float = sin(deg_to_rad(20.0)) * CAVERN_R_OUTER # 7.524m
	var z_20: float = -cos(deg_to_rad(20.0)) * CAVERN_R_OUTER # -20.673m
	for side_s: float in [-1.0, 1.0]:
		var pa := Vector3(side_s * SHAFT_X_MAX, 0.0, SHAFT_Z_MAX)
		var pb := Vector3(side_s * x_20, 0.0, z_20)
		var chord: Vector3 = pb - pa
		var clen: float = chord.length()
		var cdir: Vector3 = chord / maxf(clen, 0.01)
		var cnrm: Vector3 = Vector3(-cdir.z, 0.0, cdir.x)
		if cnrm.z < 0.0:
			cnrm = -cnrm
		var cbasis := Basis(Vector3.UP.cross(cnrm).normalized(), Vector3.UP, cnrm)
		var cmid: Vector3 = 0.5 * (pa + pb)
		InteriorKitScript.add_solid_box(
			st_wall,
			Vector3(cmid.x, 0.5 * (wall_y0 + wall_y1), cmid.z) - cnrm * 0.20,
			Vector3(clen + 0.25, wall_y1 - wall_y0, 0.40),
			1.0,
			cbasis
		)
		InteriorKitScript.add_static_box_collider(
			col_root,
			"CavernNorthCheek_%s" % ("E" if side_s > 0.0 else "W"),
			Vector3(cmid.x, 0.5 * (wall_y0 + wall_y1), cmid.z) - cnrm * 0.20,
			Vector3(clen + 0.25, wall_y1 - wall_y0 + 1.0, 0.40),
			cbasis
		)

	# 4B. Domed Concrete & Dark-Steel Vault (R = 22.0m at Y = -18.50m curving up to r = 4.60m at Y = -12.55m)
	# Stays strictly below Sub-Vault bottom (-12.38m) and skips Shaft footprint (|X| < 5.35, Z < -20.15)!
	var dome_r: Array[float] = [22.00, 20.40, 17.60, 13.80, 9.40, 4.60]
	var dome_y: Array[float] = [-18.50, -16.20, -14.40, -13.25, -12.72, -12.55]
	for ring_i: int in range(dome_r.size() - 1):
		var r_lo: float = dome_r[ring_i]
		var y_lo: float = dome_y[ring_i]
		var r_hi: float = dome_r[ring_i + 1]
		var y_hi: float = dome_y[ring_i + 1]
		for i: int in range(WALL_SEGS):
			var a0: float = TAU * float(i) / float(WALL_SEGS)
			var a1: float = TAU * float(i + 1) / float(WALL_SEGS)
			var a_mid: float = 0.5 * (a0 + a1)

			var b0 := Vector3(sin(a0) * r_lo, y_lo, -cos(a0) * r_lo)
			var b1 := Vector3(sin(a1) * r_lo, y_lo, -cos(a1) * r_lo)
			var t1 := Vector3(sin(a1) * r_hi, y_hi, -cos(a1) * r_hi)
			var t0 := Vector3(sin(a0) * r_hi, y_hi, -cos(a0) * r_hi)
			var q_mid: Vector3 = 0.25 * (b0 + b1 + t0 + t1)

			# Omit dome panels inside the vertical armored elevator shaft volume
			if absf(q_mid.x) < 5.35 and q_mid.z < -20.15:
				continue

			var dr: float = r_lo - r_hi
			var dy: float = y_hi - y_lo
			var horiz_in := Vector3(-sin(a_mid), 0.0, cos(a_mid))
			var dome_inward_n: Vector3 = (horiz_in * dy + Vector3.DOWN * dr).normalized()

			InteriorKitScript.emit_quad_facing(
				st_ceil,
				b0,
				b1,
				t1,
				t0,
				dome_inward_n,
				0.4,
				vc_dome
			)

	# Central suspension crown cap at Y = -12.55m (r = 0..4.60m, -Y CW downward normal) + Old Gold collar ring
	for i: int in range(WALL_SEGS):
		var a0: float = TAU * float(i) / float(WALL_SEGS)
		var a1: float = TAU * float(i + 1) / float(WALL_SEGS)
		var c_pt := Vector3(0.0, -12.55, 0.0)
		var p0 := Vector3(sin(a0) * 4.60, -12.55, -cos(a0) * 4.60)
		var p1 := Vector3(sin(a1) * 4.60, -12.55, -cos(a1) * 4.60)
		# Use non-degenerate quad (tiny inner hub r = 0.25m) for emit_quad_facing
		var h0 := Vector3(sin(a0) * 0.25, -12.55, -cos(a0) * 0.25)
		var h1 := Vector3(sin(a1) * 0.25, -12.55, -cos(a1) * 0.25)
		InteriorKitScript.emit_quad_facing(st_ceil, p0, p1, h1, h0, Vector3.DOWN, 0.5, vc_dome)
		if i % 3 == 0:
			var a_m: float = c_pt.x + a0
			var rib_in := Vector3(-sin(a_m), 0.0, cos(a_m))
			InteriorKitScript.add_solid_box(
				st_bronze,
				Vector3(sin(a_m) * 4.55, -12.68, -cos(a_m) * 4.55),
				Vector3(0.95, 0.24, 0.24),
				1.0,
				Basis(Vector3.UP.cross(rib_in).normalized(), Vector3.UP, rib_in)
			)
	InteriorKitScript.emit_quad_facing(
		st_ceil,
		Vector3(-0.26, -12.55, 0.26),
		Vector3(0.26, -12.55, 0.26),
		Vector3(0.26, -12.55, -0.26),
		Vector3(-0.26, -12.55, -0.26),
		Vector3.DOWN,
		0.5,
		vc_dome
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"CavernVaultCrownCeilingCol",
		Vector3(-22.2, -12.55, -20.10),
		Vector3(22.2, -12.40, 22.2)
	)

	# 4C. Outer Perimeter Ring Gallery (r = 16.50m .. 22.00m, top Y = -28.000m, 36 segments)
	var floor_slab_h: float = 0.40
	for i: int in range(WALL_SEGS):
		var a0: float = TAU * float(i) / float(WALL_SEGS)
		var a1: float = TAU * float(i + 1) / float(WALL_SEGS)
		var a_mid: float = 0.5 * (a0 + a1)

		var ri0 := Vector3(sin(a0) * CAVERN_R_RING_INNER, CAVERN_DECK_Y, -cos(a0) * CAVERN_R_RING_INNER)
		var ri1 := Vector3(sin(a1) * CAVERN_R_RING_INNER, CAVERN_DECK_Y, -cos(a1) * CAVERN_R_RING_INNER)
		var ro1 := Vector3(sin(a1) * 22.25, CAVERN_DECK_Y, -cos(a1) * 22.25)
		var ro0 := Vector3(sin(a0) * 22.25, CAVERN_DECK_Y, -cos(a0) * 22.25)

		InteriorKitScript.emit_quad_facing(st_floor_ep, ri0, ri1, ro1, ro0, Vector3.UP, 0.5, vc_floor)

		# Inner vertical moat wall at r = 16.50m facing inward toward center
		var mw_in := Vector3(-sin(a_mid), 0.0, cos(a_mid)).normalized()
		InteriorKitScript.emit_quad_facing(
			st_trim,
			Vector3(ri1.x, CAVERN_MOAT_Y, ri1.z),
			Vector3(ri0.x, CAVERN_MOAT_Y, ri0.z),
			ri0,
			ri1,
			mw_in,
			0.5,
			vc_wall
		)

		# Overlapping sector BoxShape3D floor collider strictly flush at top Y = -28.000m
		var r_mid: float = 0.5 * (CAVERN_R_RING_INNER + 22.35)
		var rad_span: float = 22.35 - CAVERN_R_RING_INNER
		var outer_chord: float = 2.0 * 22.35 * sin(PI / float(WALL_SEGS)) + 0.35
		var rad_out := Vector3(sin(a_mid), 0.0, -cos(a_mid)).normalized()
		var sec_basis := Basis(Vector3.UP.cross(rad_out).normalized(), Vector3.UP, rad_out)
		InteriorKitScript.add_static_box_collider(
			col_root,
			"CavernRingFloor_%02d" % i,
			Vector3(rad_out.x * r_mid, CAVERN_DECK_Y - 0.5 * floor_slab_h, rad_out.z * r_mid),
			Vector3(outer_chord, floor_slab_h, rad_span),
			sec_basis
		)

	# Seamless North Shaft-to-Ring Transition Pad (X in [-5.40, +5.40], Z in [-21.00, -16.50], top Y = -28.000m)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"CavernNorthApronFloor",
		Vector3(-5.40, CAVERN_DECK_Y - floor_slab_h, -21.00),
		Vector3(5.40, CAVERN_DECK_Y, -16.50)
	)

	# 4D. 24 MultiMesh `anvil_server_rack` Quantum Control Cabinets around Outer Ring (r = 20.45m)
	# Distributed cleanly outside ±24 deg of North (-Z) so the Shaft exit & circular 3.4m walkway stay 100% clear!
	var rack_transforms: Array[Transform3D] = []
	var start_deg: float = 24.0
	var end_deg: float = 336.0
	for r_idx: int in range(24):
		var t_r: float = float(r_idx) / 23.0
		var ang_rad: float = deg_to_rad(lerpf(start_deg, end_deg, t_r))
		var r_pos := Vector3(sin(ang_rad) * 20.45, CAVERN_DECK_Y, -cos(ang_rad) * 20.45)
		var inward_dir := Vector3(-sin(ang_rad), 0.0, cos(ang_rad)).normalized()
		var rack_basis := Basis(Vector3.UP.cross(inward_dir).normalized(), Vector3.UP, inward_dir)
		rack_transforms.append(Transform3D(rack_basis, r_pos))

	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"AnvilQuantumServerRacks",
		&"anvil_server_rack",
		rack_transforms,
		col_root,
		true
	)

	# 4E. Boiling Liquid-Nitrogen (LN2) Cryo Moat (r = 7.00m .. 16.50m at Y = -30.20m)
	for i: int in range(WALL_SEGS):
		var a0: float = TAU * float(i) / float(WALL_SEGS)
		var a1: float = TAU * float(i + 1) / float(WALL_SEGS)
		var a_mid: float = 0.5 * (a0 + a1)

		var mi0 := Vector3(sin(a0) * CAVERN_R_ISLAND, CAVERN_MOAT_Y, -cos(a0) * CAVERN_R_ISLAND)
		var mi1 := Vector3(sin(a1) * CAVERN_R_ISLAND, CAVERN_MOAT_Y, -cos(a1) * CAVERN_R_ISLAND)
		var mo1 := Vector3(sin(a1) * CAVERN_R_RING_INNER, CAVERN_MOAT_Y, -cos(a1) * CAVERN_R_RING_INNER)
		var mo0 := Vector3(sin(a0) * CAVERN_R_RING_INNER, CAVERN_MOAT_Y, -cos(a0) * CAVERN_R_RING_INNER)
		InteriorKitScript.emit_quad_facing(st_cryo, mi0, mi1, mo1, mo0, Vector3.UP, 0.35, vc_moat)

		# Central island vertical moat wall at r = 7.00m facing outward into moat
		var isl_out := Vector3(sin(a_mid), 0.0, -cos(a_mid)).normalized()
		InteriorKitScript.emit_quad_facing(
			st_trim,
			mi0,
			mi1,
			Vector3(mi1.x, CAVERN_DECK_Y, mi1.z),
			Vector3(mi0.x, CAVERN_DECK_Y, mi0.z),
			isl_out,
			0.5,
			vc_wall
		)

		# 3 Concentric Glowing Cyan Thermal Rings in the LN2 Moat (r = 9.2m, 11.8m, 14.4m)
		for ring_r: float in [9.20, 11.80, 14.40]:
			var cr0 := Vector3(sin(a0) * (ring_r - 0.14), CAVERN_MOAT_Y + 0.035, -cos(a0) * (ring_r - 0.14))
			var cr1 := Vector3(sin(a1) * (ring_r - 0.14), CAVERN_MOAT_Y + 0.035, -cos(a1) * (ring_r - 0.14))
			var cr2 := Vector3(sin(a1) * (ring_r + 0.14), CAVERN_MOAT_Y + 0.035, -cos(a1) * (ring_r + 0.14))
			var cr3 := Vector3(sin(a0) * (ring_r + 0.14), CAVERN_MOAT_Y + 0.035, -cos(a0) * (ring_r + 0.14))
			InteriorKitScript.emit_quad_facing(st_cyan, cr0, cr1, cr2, cr3, Vector3.UP, 1.0, vc_moat)

	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"CavernMoatBasinFloor",
		Vector3(-17.0, CAVERN_MOAT_Y - 0.40, -17.0),
		Vector3(17.0, CAVERN_MOAT_Y, 17.0)
	)

	# 4F. Central 14.0m-Diameter (r = 7.00m) Nexus Control Island (top Y = -28.000m)
	for i: int in range(WALL_SEGS):
		var a0: float = TAU * float(i) / float(WALL_SEGS)
		var a1: float = TAU * float(i + 1) / float(WALL_SEGS)
		# Inner gold-inlay holo-ring (r = 0.25m .. 2.15m) + main island deck (r = 2.15m .. 7.00m)
		var h0 := Vector3(sin(a0) * 0.22, CAVERN_DECK_Y, -cos(a0) * 0.22)
		var h1 := Vector3(sin(a1) * 0.22, CAVERN_DECK_Y, -cos(a1) * 0.22)
		var m0 := Vector3(sin(a0) * 2.15, CAVERN_DECK_Y, -cos(a0) * 2.15)
		var m1 := Vector3(sin(a1) * 2.15, CAVERN_DECK_Y, -cos(a1) * 2.15)
		var e0 := Vector3(sin(a0) * CAVERN_R_ISLAND, CAVERN_DECK_Y, -cos(a0) * CAVERN_R_ISLAND)
		var e1 := Vector3(sin(a1) * CAVERN_R_ISLAND, CAVERN_DECK_Y, -cos(a1) * CAVERN_R_ISLAND)
		InteriorKitScript.emit_quad_facing(st_floor_tz, h0, h1, m1, m0, Vector3.UP, 0.5, vc_floor)
		InteriorKitScript.emit_quad_facing(st_floor_tz, m0, m1, e1, e0, Vector3.UP, 0.5, vc_floor)

		# Flush inlaid Old Gold & Cyan floor telemetry ring at r = 2.15m (+3mm visual inlay, zero collider!)
		var g0 := Vector3(sin(a0) * 2.08, CAVERN_DECK_Y + 0.003, -cos(a0) * 2.08)
		var g1 := Vector3(sin(a1) * 2.08, CAVERN_DECK_Y + 0.003, -cos(a1) * 2.08)
		var g2 := Vector3(sin(a1) * 2.22, CAVERN_DECK_Y + 0.003, -cos(a1) * 2.22)
		var g3 := Vector3(sin(a0) * 2.22, CAVERN_DECK_Y + 0.003, -cos(a0) * 2.22)
		InteriorKitScript.emit_quad_facing(st_gold, g0, g1, g2, g3, Vector3.UP, 1.0, vc_moat)

	InteriorKitScript.emit_quad_facing(
		st_floor_tz,
		Vector3(-0.24, CAVERN_DECK_Y, -0.24),
		Vector3(0.24, CAVERN_DECK_Y, -0.24),
		Vector3(0.24, CAVERN_DECK_Y, 0.24),
		Vector3(-0.24, CAVERN_DECK_Y, 0.24),
		Vector3.UP,
		0.5,
		vc_floor
	)
	_add_static_cylinder_collider(
		col_root,
		"CavernNexusIslandFloor",
		Vector3(0.0, CAVERN_DECK_Y - 0.5 * floor_slab_h, 0.0),
		CAVERN_R_ISLAND,
		floor_slab_h
	)

	# Curved flanking telemetry desks on South arc of island (Z = +3.8m, leaving (0,-28,0) & all 3 catwalks 100% open!)
	for side_s: float in [-1.0, 1.0]:
		var desk_pos := Vector3(side_s * 1.95, CAVERN_DECK_Y + 0.48, 3.85)
		var desk_yaw: float = side_s * deg_to_rad(-22.0)
		var desk_basis := Basis.IDENTITY.rotated(Vector3.UP, desk_yaw)
		InteriorKitScript.add_solid_box(st_metal, desk_pos, Vector3(1.55, 0.96, 0.68), 1.0, desk_basis)
		InteriorKitScript.add_solid_box(st_bronze, desk_pos + Vector3(0.0, 0.50, 0.0), Vector3(1.62, 0.05, 0.74), 1.0, desk_basis)
		InteriorKitScript.add_solid_box(st_cyan, desk_pos + desk_basis * Vector3(0.0, 0.54, -0.12), Vector3(1.32, 0.02, 0.34), 1.0, desk_basis)
		InteriorKitScript.add_static_box_collider(col_root, "NexusSideDesk_%s" % ("E" if side_s > 0.0 else "W"), desk_pos, Vector3(1.62, 1.02, 0.74), desk_basis)

	# 4G. 3 Radial Steel Catwalks (120 deg apart, 3.60m clear walkable width >= 3.40m, 0.00mm flush at Y = -28.000m!)
	var catwalk_dirs: Array[Vector3] = _get_catwalk_dirs()
	var cw_r0: float = 6.55
	var cw_r1: float = 16.95
	var cw_len: float = cw_r1 - cw_r0
	var cw_mid_r: float = 0.5 * (cw_r0 + cw_r1)
	var cw_rail_offset: float = 0.5 * CATWALK_CLEAR_WIDTH + 0.045 # ±1.845m -> 3.60m exact clear span!

	for cw_i: int in range(catwalk_dirs.size()):
		var cdir: Vector3 = catwalk_dirs[cw_i].normalized()
		var cright: Vector3 = Vector3.UP.cross(cdir).normalized()
		var cw_basis := Basis(cright, Vector3.UP, cdir)
		var cw_center := Vector3(cdir.x * cw_mid_r, CAVERN_DECK_Y, cdir.z * cw_mid_r)

		# Structural steel bridge girders & perforated cold-aisle catwalk deck (top at Y = -28.000m)
		InteriorKitScript.add_solid_box(
			st_metal,
			cw_center + Vector3(0.0, -0.22, 0.0),
			Vector3(CATWALK_DECK_WIDTH, 0.36, cw_len),
			1.0,
			cw_basis
		)
		var d_nn: Vector3 = cw_center + cw_basis * Vector3(-0.5 * CATWALK_DECK_WIDTH, 0.001, -0.5 * cw_len)
		var d_pn: Vector3 = cw_center + cw_basis * Vector3(0.5 * CATWALK_DECK_WIDTH, 0.001, -0.5 * cw_len)
		var d_pp: Vector3 = cw_center + cw_basis * Vector3(0.5 * CATWALK_DECK_WIDTH, 0.001, 0.5 * cw_len)
		var d_np: Vector3 = cw_center + cw_basis * Vector3(-0.5 * CATWALK_DECK_WIDTH, 0.001, 0.5 * cw_len)
		InteriorKitScript.emit_quad_facing(st_floor_ep, d_nn, d_pn, d_pp, d_np, Vector3.UP, 0.5, vc_floor)

		# Glowing cyan catwalk edge guide strips (flush +2mm visual)
		for side_s: float in [-1.0, 1.0]:
			InteriorKitScript.add_solid_box(
				st_cyan,
				cw_center + cright * (side_s * 1.72) + Vector3(0.0, -0.006, 0.0),
				Vector3(0.07, 0.016, cw_len - 0.30),
				1.0,
				cw_basis
			)

		# Exact flush BoxShape3D deck collider (top strictly at Y = -28.000m!)
		InteriorKitScript.add_static_box_collider(
			col_root,
			"CavernCatwalkDeck_%d" % cw_i,
			cw_center + Vector3(0.0, -0.5 * floor_slab_h, 0.0),
			Vector3(CATWALK_DECK_WIDTH, floor_slab_h, cw_len),
			cw_basis
		)

		# 1.05m Steel Safety Handrails on both sides of catwalk (r = 7.00m .. 16.50m, clear width = 3.60m!)
		for side_s: float in [-1.0, 1.0]:
			var r_p0: Vector3 = Vector3(0.0, CAVERN_DECK_Y, 0.0) + cdir * CAVERN_R_ISLAND + cright * (side_s * cw_rail_offset)
			var r_p1: Vector3 = Vector3(0.0, CAVERN_DECK_Y, 0.0) + cdir * CAVERN_R_RING_INNER + cright * (side_s * cw_rail_offset)
			_add_guardrail_box(
				buckets,
				col_root,
				"CavernCatwalkRail_%d_%s" % [cw_i, "R" if side_s > 0.0 else "L"],
				r_p0,
				r_p1,
				GUARDRAIL_HEIGHT
			)

	# 4H. 1.05m Perimeter Safety Guardrails around Outer Ring (r = 16.52m) & Central Island (r = 6.98m)
	# Leaves exact 3.68m clear openings aligned with all 3 radial catwalks!
	const RAIL_SEGS: int = 72
	for r_ring_idx: int in range(2):
		var rr: float = 16.54 if r_ring_idx == 0 else 6.96
		var r_tag: String = "OuterMoatRail" if r_ring_idx == 0 else "IslandMoatRail"
		for i: int in range(RAIL_SEGS):
			var a0: float = TAU * float(i) / float(RAIL_SEGS)
			var a1: float = TAU * float(i + 1) / float(RAIL_SEGS)
			var a_mid: float = 0.5 * (a0 + a1)
			var mid_xz := Vector2(sin(a_mid) * rr, -cos(a_mid) * rr)
			if _is_in_catwalk_gap(mid_xz, 1.845):
				continue
			var pa := Vector3(sin(a0) * rr, CAVERN_DECK_Y, -cos(a0) * rr)
			var pb := Vector3(sin(a1) * rr, CAVERN_DECK_Y, -cos(a1) * rr)
			_add_guardrail_box(buckets, col_root, "%s_%02d" % [r_tag, i], pa, pb, GUARDRAIL_HEIGHT)

	# 4I. Suspended Tiered Old Gold Quantum Dilution-Refrigerator "Chandelier" (Y = -12.55m .. -23.80m)
	# Strictly ZERO geometry or colliders below Y = -23.80m -> 4.20m clear headroom above Y = -28.00m!
	_build_quantum_dilution_chandelier(buckets, st_bronze, st_metal, st_cyan, st_gold)


static func _add_static_cylinder_collider(
	col_root: Node3D,
	col_name: String,
	center: Vector3,
	radius: float,
	height: float
) -> void:
	var body: StaticBody3D = InteriorKitScript.ensure_static_body(col_root)
	if body == null:
		return
	var cyl := CylinderShape3D.new()
	cyl.radius = maxf(radius, 0.1)
	cyl.height = maxf(height, 0.05)
	var cs := CollisionShape3D.new()
	cs.name = col_name
	cs.shape = cyl
	cs.position = center
	body.add_child(cs)


static func _add_guardrail_box(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	seg_name: String,
	p_start: Vector3,
	p_end: Vector3,
	rail_h: float
) -> void:
	var chord: Vector3 = p_end - p_start
	chord.y = 0.0
	var seg_len: float = chord.length()
	if seg_len <= 0.06:
		return
	var dir: Vector3 = chord / seg_len
	var side_n: Vector3 = dir.cross(Vector3.UP).normalized()
	var seg_basis := Basis(dir, Vector3.UP, side_n)
	var mid_base: Vector3 = 0.5 * (p_start + p_end)

	var st_metal: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_dark_metal()
	)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)

	# Base kickplate + mid safety bar + Old Gold top handrail + end stanchions
	InteriorKitScript.add_solid_box(st_metal, mid_base + Vector3(0.0, 0.05, 0.0), Vector3(seg_len, 0.10, 0.06), 1.0, seg_basis)
	InteriorKitScript.add_solid_box(st_metal, mid_base + Vector3(0.0, 0.54, 0.0), Vector3(seg_len, 0.04, 0.045), 1.0, seg_basis)
	InteriorKitScript.add_solid_box(st_bronze, mid_base + Vector3(0.0, rail_h - 0.03, 0.0), Vector3(seg_len + 0.02, 0.06, 0.075), 1.0, seg_basis)
	InteriorKitScript.add_solid_box(st_metal, mid_base + seg_basis * Vector3(-0.5 * seg_len + 0.03, 0.5 * rail_h, 0.0), Vector3(0.05, rail_h, 0.05), 1.0, seg_basis)
	if seg_len > 1.80:
		var post_n: int = maxi(int(floor(seg_len / 1.60)), 1)
		for p_i: int in range(1, post_n + 1):
			var u: float = -0.5 * seg_len + seg_len * (float(p_i) / float(post_n + 1))
			InteriorKitScript.add_solid_box(st_metal, mid_base + seg_basis * Vector3(u, 0.5 * rail_h, 0.0), Vector3(0.045, rail_h, 0.045), 1.0, seg_basis)

	InteriorKitScript.add_static_box_collider(
		col_root,
		seg_name,
		mid_base + Vector3(0.0, 0.5 * rail_h, 0.0),
		Vector3(seg_len + 0.04, rail_h, 0.09),
		seg_basis
	)


static func _build_quantum_dilution_chandelier(
	_buckets: InteriorKitScript.SurfaceBucketSet,
	st_bronze: SurfaceTool,
	st_metal: SurfaceTool,
	st_cyan: SurfaceTool,
	st_gold: SurfaceTool
) -> void:
	var vc_b: Color = ArchPrimitivesScript.encode_vcolor(0.82, 0.02, 0.0, 0.0)
	var vc_t: Color = ArchPrimitivesScript.encode_vcolor(1.00, 0.0, 0.0, 0.0)

	# Upper cryostat vacuum trunk anchored to crown at Y = -12.55m
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, -14.20, 0.0), 1.65, 2.20, 1.65, 24, true, true, vc_b, vc_t)

	# 4 Stepped Old Gold Cryogenic Cold-Stage Flange Plates:
	#   50K (-14.20m, r=4.40m), 4K (-17.40m, r=3.40m), 800mK (-20.40m, r=2.40m), 15mK (-22.90m, r=1.45m)
	var stage_ys: Array[float] = [-14.20, -17.40, -20.40, -22.90]
	var stage_rs: Array[float] = [4.40, 3.40, 2.40, 1.45]
	var stage_ts: Array[float] = [0.22, 0.20, 0.18, 0.16]

	for s_i: int in range(stage_ys.size()):
		var sy: float = stage_ys[s_i]
		var sr: float = stage_rs[s_i]
		var st_h: float = stage_ts[s_i]
		ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, sy, 0.0), sr, sr, st_h, 28, true, true, vc_b, vc_t)
		# Emissive telemetry rim band around each flange plate
		var st_rim: SurfaceTool = st_gold if (s_i % 2 == 0) else st_cyan
		ArchPrimitivesScript.add_cylinder(st_rim, Vector3(0.0, sy + 0.04, 0.0), sr + 0.03, sr + 0.03, st_h - 0.08, 28, false, false, vc_t, vc_t)

	# Central dilution column & cold-finger heat exchangers between stages
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, -17.40, 0.0), 0.78, 0.92, 3.20, 18, false, false, vc_b, vc_t)
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, -20.40, 0.0), 0.52, 0.68, 3.00, 18, false, false, vc_b, vc_t)
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, -22.90, 0.0), 0.34, 0.44, 2.50, 16, false, false, vc_b, vc_t)

	# 6 Structural Hexagonal Tie-Rods + 12 Superconducting Coax Waveguide Bundles between plates
	for s_i: int in range(stage_ys.size() - 1):
		var y_upper: float = stage_ys[s_i]
		var y_lower: float = stage_ys[s_i + 1] + stage_ts[s_i + 1]
		var span_h: float = y_upper - y_lower
		var r_rod: float = stage_rs[s_i + 1] - 0.24
		var r_coax: float = stage_rs[s_i + 1] * 0.62

		for k: int in range(6):
			var ang: float = TAU * float(k) / 6.0
			ArchPrimitivesScript.add_cylinder(
				st_bronze,
				Vector3(cos(ang) * r_rod, y_lower, sin(ang) * r_rod),
				0.055,
				0.055,
				span_h,
				10,
				false,
				false,
				vc_b,
				vc_t
			)
		for w_i: int in range(12):
			var wang: float = TAU * (float(w_i) + 0.5) / 12.0
			ArchPrimitivesScript.add_cylinder(
				st_bronze if (w_i % 2 == 0) else st_metal,
				Vector3(cos(wang) * r_coax, y_lower, sin(wang) * r_coax),
				0.028,
				0.028,
				span_h,
				8,
				false,
				false,
				vc_b,
				vc_t
			)

	# Crown suspension rods from Y = -12.55m to 50K flange (-13.98m)
	for k: int in range(8):
		var c_ang: float = TAU * float(k) / 8.0
		ArchPrimitivesScript.add_cylinder(
			st_metal,
			Vector3(cos(c_ang) * 3.80, -13.98, sin(c_ang) * 3.80),
			0.07,
			0.07,
			1.43,
			10,
			false,
			false,
			vc_b,
			vc_t
		)

	# Bottom 15mK Singularity QPU Mixing Chamber Pod (terminates strictly at Y = -23.80m -> 4.20m headroom!)
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, -23.62, 0.0), 0.62, 0.88, 0.72, 20, true, false, vc_b, vc_t)
	ArchPrimitivesScript.add_cylinder(st_cyan, Vector3(0.0, -23.80, 0.0), 0.42, 0.58, 0.18, 20, true, true, vc_t, vc_t)
	ArchPrimitivesScript.add_cylinder(st_gold, Vector3(0.0, -23.52, 0.0), 1.08, 1.08, 0.08, 24, true, true, vc_t, vc_t)


# ==============================================================================
# 7. Tier 2 Lighting & ReflectionProbe (9 Decorative + 3 Interactable = 12 <= 12!)
# ==============================================================================

static func _build_tier2_lighting_and_probe(lights_root: Node3D) -> void:
	# 1 Interior ReflectionProbe spanning the Anvil-X Cryo-Cavern & vertical complex
	InteriorKitScript.add_interior_reflection_probe(
		lights_root,
		"Probe_AnvilCryoCavern",
		Vector3(0.0, -16.0, -4.0),
		Vector3(46.0, 34.0, 52.0),
		Color(0.16, 0.22, 0.28),
		0.72
	)

	# 9 Shadowless distance-faded decorative Light3D nodes (24.0m begin / 8.0m fade; +3 interactables = 12 <= 12!)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_01_SurfaceVestibule",
		Vector3(0.0, 3.8, 0.6),
		Color(1.0, 0.90, 0.72),
		1.45,
		14.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_02_HeadhouseGallery",
		Vector3(-0.8, 3.5, -14.5),
		Color(0.88, 0.94, 1.0),
		1.30,
		15.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_03_ShaftUpper",
		Vector3(-3.2, -5.0, SHAFT_CENTER_Z),
		Color(0.92, 0.95, 1.0),
		1.35,
		16.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_04_ShaftLower",
		Vector3(3.2, -19.5, SHAFT_CENTER_Z),
		Color(0.76, 0.92, 1.0),
		1.35,
		16.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_05_DeconAirlock",
		Vector3(-3.5, -8.5, -14.6),
		Color(0.24, 0.92, 1.0),
		1.40,
		13.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_06_SubVaultCore",
		Vector3(-5.0, -7.8, 0.0),
		Color(0.90, 0.94, 1.0),
		1.55,
		18.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_07_ChandelierSingularity",
		Vector3(0.0, -23.4, 0.0),
		Color(1.0, 0.80, 0.34),
		2.15,
		23.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"Light_08_CryoMoatGlow",
		Vector3(0.0, -26.8, -11.8),
		Color(0.18, 0.88, 1.0),
		1.75,
		22.0
	)
	InteriorKitScript.add_interior_spot_light(
		lights_root,
		"Light_09_NexusIslandKeySpot",
		Vector3(-8.5, -15.5, 6.5),
		Vector3(0.0, -28.0, 0.0),
		Color(1.0, 0.84, 0.48),
		2.25,
		24.0,
		46.0
	)
