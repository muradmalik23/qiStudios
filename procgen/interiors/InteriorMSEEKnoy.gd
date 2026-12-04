class_name InteriorMSEEKnoy
extends RefCounted
## Walkable multi-wing interior builder for the MSEE · Knoy · BIDC Innovation Foundry
## complex (Squad 2B):
##   1. MSEE 3-Story Glass-Vaulted Atrium (26m x 24m x 15m) with dry Purdue brick &
##      Indiana limestone colonnade pilasters, overhead steel-truss skylight vault,
##      cantilevered 2F study gallery, and walkable switchback staircase.
##   2. 2F Enclosed Glass Skybridge (4.8m wide x 14.0m span at Y = +4.80m) linking
##      MSEE 2F Gallery directly to Knoy 2F Overlook (`Socket_Skybridge_MSEE_Knoy`).
##   3. 1F Innovation Concourse Hub seamlessly connecting MSEE 1F, Knoy 1F, and BIDC 1F.
##   4. Knoy Polytechnic Robotics Bullpen (27.55m x 22m x 9.2m) with central robotics
##      calibration test-ring arena, 2F overlook & stair, 8 `ece_lab_bench` diagnostic
##      stations, and glazed Faculty Control Booth / Secure Autonomy Lab gated by a
##      2.80m x 3.00m `BoilerKeyDoor` pocket (`Socket_Door_Knoy_Lab`).
##   5. Bechtel Innovation Design Center (BIDC) 2-Story High-Bay Fabrication Shop
##      (28m x 22m x 9.0m) with overhead Purdue Old Gold 5-ton bridge crane, 8 5-axis
##      `cnc_mill` centers, 2F observation mezzanine & stair, and `Torque` Motor-Pool
##      Customization Bay (`Socket_TorqueMotorPoolBay`, `Socket_GarageBay`).

const InteriorKitScript = preload("res://procgen/InteriorKit.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const BoilerKeyDoorScenePath: String = "res://entities/interactables/BoilerKeyDoor.tscn"

const BUILDING_ID: StringName = &"msee_knoy"
const DISPLAY_NAME: String = "MSEE · Knoy · BIDC Innovation Foundry"
const CANONICAL_WORLD_POS: Vector3 = Vector3(225.0, 0.0, -140.0)
const CANONICAL_YAW_DEG: float = 0.0
const INTERIOR_BOUNDS_LOCAL: AABB = AABB(
	Vector3(-37.50, -0.45, -28.50),
	Vector3(61.00, 16.05, 62.00)
)
const INDOOR_VOLUMES_LOCAL: Array[AABB] = [
	# 1. MSEE Atrium (Z up to -3.45)
	AABB(Vector3(-36.45, -0.40, -28.45), Vector3(26.90, 15.95, 25.00)),
	# 2. 2F Glass Skybridge (strictly elevated Y in [4.40, 9.20]; overlaps MSEE & Knoy by >= 1.0m in Z)
	AABB(Vector3(-25.40, 4.40, -5.00), Vector3(5.60, 4.80, 16.00)),
	# 3. 1F Innovation Concourse (overlaps MSEE, Knoy & BIDC shared doorways by >= 0.80m)
	AABB(Vector3(-16.45, -0.40, -4.50), Vector3(10.80, 5.20, 15.00)),
	# 4. Knoy Polytechnic Robotics Bullpen
	AABB(Vector3(-34.45, -0.40, 9.50), Vector3(28.45, 10.00, 22.95)),
	# 5. BIDC High-Bay Shop
	AABB(Vector3(-6.45, -0.40, -8.45), Vector3(28.90, 9.85, 22.90)),
]

const WALL_T: float = 0.45
const SLAB_T: float = 0.35
const GALLERY_SLAB_T: float = 0.36
const GALLERY_Y: float = 4.80


# ==============================================================================
# 1. Public Static Interface & Metadata
# ==============================================================================

static func clear_cache() -> void:
	# InteriorMSEEKnoy stores zero persistent Node or RID state; MaterialLibrary and
	# InteriorKit own their shared resource caches.
	pass


static func get_indoor_volumes_local() -> Array[AABB]:
	var volumes: Array[AABB] = []
	volumes.append_array(INDOOR_VOLUMES_LOCAL)
	return volumes


static func get_portal_specs() -> Array[Dictionary]:
	var west_local := Vector3(-36.225, 0.0, -16.0)
	var south_local := Vector3(-19.0, 0.0, 32.225)
	var east_local := Vector3(22.225, 0.0, 0.0)
	return [
		{
			"portal_id": &"Portal_West_Mall",
			"id": &"Portal_West_Mall",
			"name": "Portal_West_Mall",
			"socket_name": "Portal_West_Mall",
			"label": "MSEE Atrium · West Mall Entrance",
			"local_pos": west_local,
			"position": west_local,
			"world_pos": CANONICAL_WORLD_POS + west_local,
			"local_normal": Vector3.LEFT,
			"outward_normal": Vector3.LEFT,
			"inward_normal": Vector3.RIGHT,
			"normal": Vector3.LEFT,
			"yaw_deg": -90.0,
			"width": 3.80,
			"height": 3.60,
			"wall_thickness": WALL_T,
			"threshold_height": 0.025,
			"vehicle_capable": false,
		},
		{
			"portal_id": &"Portal_South_Knoy",
			"id": &"Portal_South_Knoy",
			"name": "Portal_South_Knoy",
			"socket_name": "Portal_South_Knoy",
			"label": "Knoy Hall · South Polytechnic Entrance",
			"local_pos": south_local,
			"position": south_local,
			"world_pos": CANONICAL_WORLD_POS + south_local,
			"local_normal": Vector3.BACK,
			"outward_normal": Vector3.BACK,
			"inward_normal": Vector3.FORWARD,
			"normal": Vector3.BACK,
			"yaw_deg": 0.0,
			"width": 3.60,
			"height": 3.40,
			"wall_thickness": WALL_T,
			"threshold_height": 0.025,
			"vehicle_capable": false,
		},
		{
			"portal_id": &"Portal_East_MotorPool",
			"id": &"Portal_East_MotorPool",
			"name": "Portal_East_MotorPool",
			"socket_name": "Portal_East_MotorPool",
			"label": "BIDC Foundry · Torque Motor-Pool Bay",
			"local_pos": east_local,
			"position": east_local,
			"world_pos": CANONICAL_WORLD_POS + east_local,
			"local_normal": Vector3.RIGHT,
			"outward_normal": Vector3.RIGHT,
			"inward_normal": Vector3.LEFT,
			"normal": Vector3.RIGHT,
			"yaw_deg": 90.0,
			"width": 4.40,
			"height": 4.20,
			"wall_thickness": WALL_T,
			"threshold_height": 0.025,
			"vehicle_capable": true,
		},
	]


static func get_building_metadata() -> Dictionary:
	return {
		"building_id": BUILDING_ID,
		"display_name": DISPLAY_NAME,
		"canonical_world_pos": CANONICAL_WORLD_POS,
		"canonical_yaw_deg": CANONICAL_YAW_DEG,
		"interior_bounds_local": INTERIOR_BOUNDS_LOCAL,
		"indoor_volumes_local": get_indoor_volumes_local(),
		"has_basement": false,
		"portals": get_portal_specs(),
	}


static func build(tier: int = 2, mode: StringName = &"standalone") -> Node3D:
	return build_interior(tier, mode)


static func build_interior(tier: int = 2, mode: StringName = &"standalone") -> Node3D:
	var clamped_tier: int = clampi(tier, 0, 2)
	var root := Node3D.new()
	root.name = "Interior_MSEEKnoy"
	root.position = Vector3.ZERO

	var portals: Array[Dictionary] = get_portal_specs()
	var indoor_volumes: Array[AABB] = get_indoor_volumes_local()
	root.set_meta(&"building_id", BUILDING_ID)
	root.set_meta(&"display_name", DISPLAY_NAME)
	root.set_meta(&"tier", clamped_tier)
	root.set_meta(&"mode", mode)
	root.set_meta(&"canonical_world_pos", CANONICAL_WORLD_POS)
	root.set_meta(&"canonical_yaw_deg", CANONICAL_YAW_DEG)
	root.set_meta(&"interior_bounds_local", INTERIOR_BOUNDS_LOCAL)
	root.set_meta(&"indoor_volumes_local", indoor_volumes)
	root.set_meta(&"portal_specs", portals)

	var arch_root := Node3D.new()
	arch_root.name = "Architecture"
	root.add_child(arch_root)

	var sockets_root := Node3D.new()
	sockets_root.name = "Sockets"
	root.add_child(sockets_root)

	if clamped_tier == 0:
		_build_tier_0(arch_root, sockets_root, portals)
	elif clamped_tier == 1:
		_build_tier_1(root, arch_root, sockets_root, portals)
	else:
		_build_tier_2(root, arch_root, sockets_root)

	_ensure_all_canonical_sockets(sockets_root)
	InteriorKitScript.sanitize_interior_hierarchy(root)
	return root


static func mount_interactables(interior_root: Node3D) -> Array[Node3D]:
	var mounted: Array[Node3D] = []
	if not is_instance_valid(interior_root) or not (interior_root is Node3D):
		return mounted

	var tier_meta: Variant = interior_root.get_meta(&"tier", 2)
	var tier_val: int = int(tier_meta) if (typeof(tier_meta) == TYPE_INT or typeof(tier_meta) == TYPE_FLOAT) else 2
	if tier_val < 2:
		return mounted

	var sockets_node: Node = interior_root.get_node_or_null("Sockets")
	if not is_instance_valid(sockets_node) or not (sockets_node is Node3D):
		return mounted

	var socket_cand: Node = (sockets_node as Node3D).get_node_or_null("Socket_Door_Knoy_Lab")
	if not is_instance_valid(socket_cand) or not (socket_cand is Marker3D):
		return mounted
	var door_socket: Marker3D = socket_cand as Marker3D

	var interactables_cand: Node = interior_root.get_node_or_null("Interactables")
	var interactables_root: Node3D = null
	if is_instance_valid(interactables_cand) and interactables_cand is Node3D:
		interactables_root = interactables_cand as Node3D
	else:
		interactables_root = Node3D.new()
		interactables_root.name = "Interactables"
		interior_root.add_child(interactables_root)

	for child: Node in interactables_root.get_children():
		if is_instance_valid(child) and child is Node3D:
			var raw_did: Variant = child.get(&"door_id")
			if raw_did != null and StringName(str(raw_did)) == &"DOOR_KNOY_ROBOTICS_LAB":
				var existing_door: Node3D = child as Node3D
				_normalize_subtree_lights(existing_door)
				InteriorKitScript.sanitize_interior_hierarchy(interior_root)
				mounted.append(existing_door)
				return mounted

	if not ResourceLoader.exists(BoilerKeyDoorScenePath):
		return mounted

	var packed_res: Resource = ResourceLoader.load(BoilerKeyDoorScenePath)
	if not (packed_res is PackedScene):
		return mounted

	var inst_raw: Node = (packed_res as PackedScene).instantiate()
	if not is_instance_valid(inst_raw) or not (inst_raw is Node3D):
		if is_instance_valid(inst_raw):
			inst_raw.free()
		return mounted

	var door_inst: Node3D = inst_raw as Node3D
	door_inst.name = "Door_Knoy_Robotics_Lab"
	door_inst.set(&"is_tunnel_hatch", false)
	door_inst.set(&"door_id", &"DOOR_KNOY_ROBOTICS_LAB")
	door_inst.set(&"door_label", "Knoy Robotics Autonomy Lab")
	door_inst.set(&"is_locked", true)
	door_inst.set(&"allow_quickhack_unlock", true)

	InteriorKitScript.mount_boilerkey_door(door_inst, door_socket, interactables_root)
	_normalize_subtree_lights(door_inst)
	InteriorKitScript.sanitize_interior_hierarchy(interior_root)
	mounted.append(door_inst)
	return mounted


# ==============================================================================
# 2. Tier 0 & Tier 1 Builders (Horizon Shell & Window-Visible Atrium Preview)
# ==============================================================================

static func _build_tier_0(
	arch_root: Node3D,
	sockets_root: Node3D,
	portals: Array[Dictionary]
) -> void:
	var buckets: InteriorKitScript.SurfaceBucketSet = InteriorKitScript.create_bucket_set()
	var dark_backing_mat: Material = MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")
	var st_back: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, dark_backing_mat)

	for pspec: Dictionary in portals:
		var pid: StringName = pspec["portal_id"] as StringName
		var lpos: Vector3 = pspec["local_pos"] as Vector3
		var in_n: Vector3 = pspec["inward_normal"] as Vector3
		var pw: float = float(pspec["width"])
		var ph: float = float(pspec["height"])

		InteriorKitScript.add_portal_frame_and_reveals(
			buckets,
			null,
			sockets_root,
			lpos,
			in_n,
			pw,
			ph,
			WALL_T,
			false,
			pid
		)

		var right_v: Vector3 = Vector3.UP.cross(in_n).normalized()
		var p_basis := Basis(right_v, Vector3.UP, in_n)
		var back_center: Vector3 = lpos + in_n * 0.24 + Vector3(0.0, ph * 0.5, 0.0)
		InteriorKitScript.add_solid_box(
			st_back,
			back_center,
			Vector3(pw + 0.16, ph + 0.12, 0.08),
			1.0,
			p_basis,
			0.72,
			0.86
		)

	buckets.commit_to_single_multimaterial_mesh(arch_root, "MSEEKnoy_Tier0Shell")


static func _build_tier_1(
	root: Node3D,
	arch_root: Node3D,
	sockets_root: Node3D,
	portals: Array[Dictionary]
) -> void:
	var buckets: InteriorKitScript.SurfaceBucketSet = InteriorKitScript.create_bucket_set()

	# Window-visible MSEE 3-story atrium + 2F gallery + 2F glass skybridge + BIDC Foundry preview (no colliders, 0 Light3Ds)
	_build_msee_atrium_zone(buckets, null, sockets_root, false)
	_build_skybridge_zone(buckets, null, sockets_root)
	_build_bidc_tier1_preview(buckets, sockets_root)

	# Include South Knoy exterior portal frame so all 3 entrances remain visually framed
	for pspec: Dictionary in portals:
		var pid: StringName = pspec["portal_id"] as StringName
		if pid == &"Portal_West_Mall" or pid == &"Portal_East_MotorPool":
			continue
		var lpos: Vector3 = pspec["local_pos"] as Vector3
		var in_n: Vector3 = pspec["inward_normal"] as Vector3
		var pw: float = float(pspec["width"])
		var ph: float = float(pspec["height"])
		InteriorKitScript.add_portal_frame_and_reveals(
			buckets,
			null,
			sockets_root,
			lpos,
			in_n,
			pw,
			ph,
			WALL_T,
			false,
			pid
		)

	buckets.commit_buckets(arch_root, "MSEEKnoy_T1")

	var props_root := Node3D.new()
	props_root.name = "Props"
	root.add_child(props_root)

	var t1_tables: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(-33.2, 0.0, -24.5)),
		Transform3D(Basis.IDENTITY, Vector3(-33.2, 0.0, -8.5)),
		Transform3D(Basis.IDENTITY, Vector3(-12.8, 0.0, -24.5)),
		Transform3D(Basis.IDENTITY, Vector3(-33.2, GALLERY_Y, -16.0)),
		Transform3D(Basis.IDENTITY, Vector3(-23.0, GALLERY_Y, -25.2)),
		Transform3D(Basis.IDENTITY, Vector3(-12.8, GALLERY_Y, -16.0)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"MSEE_T1_ReadingTables",
		&"oak_reading_table",
		t1_tables,
		null,
		false
	)

	var basis_neg_z := Basis.IDENTITY.rotated(Vector3.UP, PI)
	var t1_cnc_mills: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(5.40, 0.0, -5.80)),
		Transform3D(Basis.IDENTITY, Vector3(9.20, 0.0, -5.80)),
		Transform3D(basis_neg_z, Vector3(5.40, 0.0, 6.80)),
		Transform3D(basis_neg_z, Vector3(9.20, 0.0, 6.80)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"BIDC_T1_CNCMills",
		&"cnc_mill",
		t1_cnc_mills,
		null,
		false
	)

	var lighting_root := Node3D.new()
	lighting_root.name = "Lighting"
	root.add_child(lighting_root)
	InteriorKitScript.add_interior_reflection_probe(
		lighting_root,
		"MSEEKnoy_T1_ReflectionProbe",
		Vector3(-7.0, 7.6, -4.0),
		Vector3(60.0, 15.6, 46.0),
		Color(0.28, 0.25, 0.22),
		0.70
	)


static func _build_bidc_tier1_preview(
	buckets: InteriorKitScript.SurfaceBucketSet,
	sockets_root: Node3D
) -> void:
	var brick_glazed: Material = MaterialLibraryScript.get_brick_indoor_dry(&"glazed")
	var plaster_sage: Material = MaterialLibraryScript.get_plaster_wall(&"sage_ece")
	var epoxy_std: Material = MaterialLibraryScript.get_epoxy_shop_floor(&"default")
	var epoxy_stripe: Material = MaterialLibraryScript.get_epoxy_shop_floor(&"safety_stripe")
	var dark_loft: Material = MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")
	var limestone_trim: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")

	var bidc_aabb := AABB(Vector3(-6.00, 0.0, -8.00), Vector3(28.00, 9.00, 22.00))
	var bidc_mats: Dictionary = {
		"wall": brick_glazed,
		"north_wall": plaster_sage,
		"floor": epoxy_std,
		"ceiling": dark_loft,
		"reveal": limestone_trim,
	}
	var bidc_openings: Array = [
		{
			"wall": "west",
			"center": 3.00,
			"sill_y": 0.0,
			"width": 4.20,
			"height": 3.80,
			"frame": true,
		},
		{
			"wall": "east",
			"center": 0.0,
			"sill_y": 0.0,
			"width": 4.40,
			"height": 4.20,
			"frame": true,
			"portal_id": &"Portal_East_MotorPool",
		},
	]
	var bidc_opts: Dictionary = {
		"wall_thickness": WALL_T,
		"slab_thickness": SLAB_T,
		"sockets_parent": sockets_root,
		"baseboards": false,
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		null,
		"BIDC_T1_HighBayPreview",
		bidc_aabb,
		bidc_mats,
		bidc_openings,
		bidc_opts
	)

	var st_loft: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, dark_loft)
	var st_gold_crane: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, epoxy_stripe)
	for rz: float in [-7.30, 9.10]:
		InteriorKitScript.add_solid_aabb(
			st_loft,
			Vector3(-5.95, 7.22, rz - 0.14),
			Vector3(21.95, 7.58, rz + 0.14),
			1.0,
			0.78,
			0.95
		)
	for gx_off: float in [-0.46, 0.46]:
		InteriorKitScript.add_solid_aabb(
			st_gold_crane,
			Vector3(7.50 + gx_off - 0.14, 7.72, -7.45),
			Vector3(7.50 + gx_off + 0.14, 8.18, 9.25),
			1.0,
			0.84,
			0.98
		)
	for track_z: float in [-1.15, 1.15]:
		InteriorKitScript.add_solid_aabb(
			st_loft,
			Vector3(13.20, 0.001, track_z - 0.26),
			Vector3(18.20, 0.018, track_z + 0.26)
		)

	_add_bidc_torque_overhead_boom(buckets)


# ==============================================================================
# 3. Tier 2 Full Walkable Multi-Wing Interior Builder
# ==============================================================================

static func _build_tier_2(
	root: Node3D,
	arch_root: Node3D,
	sockets_root: Node3D
) -> void:
	var col_root := Node3D.new()
	col_root.name = "Collision"
	root.add_child(col_root)
	InteriorKitScript.ensure_static_body(col_root, "InteriorStaticBody")

	var buckets: InteriorKitScript.SurfaceBucketSet = InteriorKitScript.create_bucket_set()

	# 1. MSEE 3-Story Glass-Vaulted Atrium + Switchback Staircase
	_build_msee_atrium_zone(buckets, col_root, sockets_root, true)

	# 2. 2F Enclosed Glass Skybridge (`Socket_Skybridge_MSEE_Knoy`)
	_build_skybridge_zone(buckets, col_root, sockets_root)

	# 3. 1F Innovation Concourse Hub + Seamless Doorway Threshold Slabs
	_build_concourse_zone(buckets, col_root)

	# 4. Knoy Polytechnic Robotics Bullpen + Glazed Control Booth (`Socket_Door_Knoy_Lab`)
	_build_knoy_bullpen_zone(buckets, col_root, sockets_root)

	# 5. BIDC 2-Story High-Bay Shop + Old Gold 5-Ton Crane + Mezzanine + Torque Motor-Pool Bay
	_build_bidc_highbay_zone(buckets, col_root, sockets_root)

	# 6. Flush exterior portal approach aprons so standalone physics sweeps enter smoothly at Y = 0
	_build_exterior_portal_aprons(buckets, col_root)

	buckets.commit_buckets(arch_root, "MSEEKnoy")

	# 7. Batched MultiMesh Interior Props (`<= 5` MultiMeshInstance3D batches)
	var props_root := Node3D.new()
	props_root.name = "Props"
	root.add_child(props_root)
	_spawn_tier_2_props(props_root, col_root)

	# 8. ReflectionProbe (1) + Shadowless Distance-Faded Light3D Rig (9 <= 10)
	var lighting_root := Node3D.new()
	lighting_root.name = "Lighting"
	root.add_child(lighting_root)
	_build_tier_2_lighting(lighting_root)


# ==============================================================================
# 4. Zone Builders — MSEE Atrium, 2F Skybridge, 1F Concourse, Knoy & BIDC
# ==============================================================================

static func _build_msee_atrium_zone(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_parent: Node3D,
	sockets_root: Node3D,
	include_staircase: bool
) -> void:
	var brick_dry: Material = MaterialLibraryScript.get_brick_indoor_dry(&"default")
	var limestone_honed: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var limestone_trim: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var terrazzo_gold: Material = MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	var terrazzo_std: Material = MaterialLibraryScript.get_terrazzo_floor(&"default")
	var ceiling_coffered: Material = MaterialLibraryScript.get_acoustic_ceiling(&"coffered")
	var dark_loft: Material = MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")
	var oak_walnut: Material = MaterialLibraryScript.get_oak_wood(&"walnut")
	var glass_lit: Material = MaterialLibraryScript.get_glass_atrium(true)
	var old_gold_mat: Material = MaterialLibraryScript.get_epoxy_shop_floor(&"safety_stripe")
	var copper_mat: Material = MaterialLibraryScript.get_copper_faraday_mesh()

	var msee_aabb := AABB(Vector3(-36.0, 0.0, -28.0), Vector3(26.0, 15.0, 24.0))
	var skylight_void := Rect2(-31.0, -23.5, 16.0, 15.0)

	var msee_mats: Dictionary = {
		"wall": brick_dry,
		"floor": terrazzo_gold,
		"ceiling": ceiling_coffered,
		"reveal": limestone_trim,
		"baseboard": limestone_honed,
	}
	var msee_openings: Array = [
		{
			"wall": "west",
			"center": -16.0,
			"sill_y": 0.0,
			"width": 3.80,
			"height": 3.60,
			"frame": true,
			"portal_id": &"Portal_West_Mall",
		},
		{
			"wall": "west",
			"center": -23.0,
			"sill_y": 1.15,
			"width": 4.40,
			"height": 11.60,
			"frame": true,
		},
		{
			"wall": "west",
			"center": -9.0,
			"sill_y": 1.15,
			"width": 4.40,
			"height": 11.60,
			"frame": true,
		},
		{
			"wall": "south",
			"center": -13.0,
			"sill_y": 0.0,
			"width": 4.20,
			"height": 3.80,
			"frame": true,
		},
		{
			"wall": "south",
			"center": -22.60,
			"sill_y": GALLERY_Y,
			"width": 4.80,
			"height": 4.00,
			"frame": false,
		},
	]
	var msee_opts: Dictionary = {
		"wall_thickness": WALL_T,
		"slab_thickness": SLAB_T,
		"ceiling_voids": [skylight_void],
		"sockets_parent": sockets_root,
		"baseboards": true,
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_parent,
		"MSEE_Atrium",
		msee_aabb,
		msee_mats,
		msee_openings,
		msee_opts
	)

	# Glazed tall atrium window panes + static glass colliders on MSEE West facade
	var st_glass: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, glass_lit)
	var st_loft: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, dark_loft)
	var win_centers: Array[float] = [-23.0, -9.0]
	for w_idx: int in range(win_centers.size()):
		var wz: float = win_centers[w_idx]
		InteriorKitScript.add_solid_aabb(
			st_glass,
			Vector3(-36.25, 1.15, wz - 2.20),
			Vector3(-36.19, 12.75, wz + 2.20),
			1.0,
			0.92,
			0.99
		)
		for trans_y: float in [4.80, 9.20]:
			InteriorKitScript.add_solid_aabb(
				st_loft,
				Vector3(-36.34, trans_y - 0.06, wz - 2.20),
				Vector3(-36.10, trans_y + 0.06, wz + 2.20),
				1.0,
				0.80,
				0.94
			)
		if col_parent != null:
			InteriorKitScript.add_static_aabb_collider(
				col_parent,
				"MSEE_WestAtriumGlass_%d" % w_idx,
				Vector3(-36.42, 1.15, wz - 2.20),
				Vector3(-36.02, 12.75, wz + 2.20)
			)

	# Cantilevered 2F Gallery Slab (Y = +4.80m) with balustrade gap aligned to Switchback Flight 2
	var outer_2f := Rect2(-36.0, -28.0, 26.0, 24.0)
	var void_2f := Rect2(-30.5, -22.5, 15.0, 13.0)
	var msee_balustrade_gaps: Array = [
		{"edge": "south", "center": -22.60, "width": 2.35},
	]
	InteriorKitScript.add_atrium_slab_with_void(
		buckets,
		col_parent,
		"MSEE_Gallery2F",
		outer_2f,
		void_2f,
		GALLERY_Y,
		GALLERY_SLAB_T,
		terrazzo_std,
		ceiling_coffered,
		msee_balustrade_gaps
	)

	# Walkable Switchback Staircase (1F -> 2F):
	# Flight 1 starts at (-20.20, 0.0, -9.50) along -Z into the void;
	# Flight 2 returns along +Z and lands exact flush at (-22.60, 4.80, -9.50)!
	if include_staircase:
		InteriorKitScript.add_switchback_staircase(
			buckets,
			col_parent,
			"MSEE_AtriumSwitchback",
			Vector3(-20.20, 0.0, -9.50),
			Vector3.FORWARD,
			GALLERY_Y,
			2.00,
			0.40,
			2.40,
			limestone_honed,
			dark_loft
		)

	# Overhead 15.0m Pitched Glass-Vaulted Skylight & Spanning Steel Roof Trusses
	var st_stone: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, limestone_honed)
	var st_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, limestone_trim)
	var vx0: float = skylight_void.position.x
	var vz0: float = skylight_void.position.y
	var vx1: float = vx0 + skylight_void.size.x
	var vz1: float = vz0 + skylight_void.size.y
	var vx_mid: float = 0.5 * (vx0 + vx1) # -23.0
	var y_eave: float = 15.05
	var y_ridge: float = 15.50

	# West & East inward-facing skylight slopes + North & South glazed gable ends
	InteriorKitScript.emit_quad_facing(
		st_glass,
		Vector3(vx0, y_eave, vz0),
		Vector3(vx0, y_eave, vz1),
		Vector3(vx_mid, y_ridge, vz1),
		Vector3(vx_mid, y_ridge, vz0),
		Vector3(0.26, -0.96, 0.0).normalized(),
		0.5
	)
	InteriorKitScript.emit_quad_facing(
		st_glass,
		Vector3(vx_mid, y_ridge, vz0),
		Vector3(vx_mid, y_ridge, vz1),
		Vector3(vx1, y_eave, vz1),
		Vector3(vx1, y_eave, vz0),
		Vector3(-0.26, -0.96, 0.0).normalized(),
		0.5
	)
	InteriorKitScript.emit_quad_facing(
		st_glass,
		Vector3(vx_mid, y_eave, vz0),
		Vector3(vx0, y_eave, vz0),
		Vector3(vx_mid, y_ridge, vz0),
		Vector3(vx1, y_eave, vz0),
		Vector3.BACK,
		0.5
	)
	InteriorKitScript.emit_quad_facing(
		st_glass,
		Vector3(vx_mid, y_eave, vz1),
		Vector3(vx1, y_eave, vz1),
		Vector3(vx_mid, y_ridge, vz1),
		Vector3(vx0, y_eave, vz1),
		Vector3.FORWARD,
		0.5
	)

	# Ridge spine purlin + 6 spanning dark-loft steel trusses across the 16.0m skylight void
	InteriorKitScript.add_solid_aabb(
		st_loft,
		Vector3(vx_mid - 0.12, y_ridge - 0.14, vz0 - 0.15),
		Vector3(vx_mid + 0.12, y_ridge + 0.04, vz1 + 0.15),
		1.0,
		0.80,
		0.95
	)
	for t_i: int in range(6):
		var tz: float = lerpf(vz0 + 1.0, vz1 - 1.0, float(t_i) / 5.0)
		# Horizontal bottom tie chord
		InteriorKitScript.add_solid_aabb(
			st_loft,
			Vector3(vx0 - 0.20, 14.32, tz - 0.09),
			Vector3(vx1 + 0.20, 14.48, tz + 0.09),
			1.0,
			0.78,
			0.94
		)
		# King-post & queen-post verticals connecting tie chord to skylight ridge/rafters
		InteriorKitScript.add_solid_aabb(
			st_loft,
			Vector3(vx_mid - 0.08, 14.48, tz - 0.08),
			Vector3(vx_mid + 0.08, y_ridge - 0.04, tz + 0.08),
			1.0,
			0.80,
			0.95
		)
		for qx: float in [vx0 + 4.0, vx1 - 4.0]:
			InteriorKitScript.add_solid_aabb(
				st_loft,
				Vector3(qx - 0.07, 14.48, tz - 0.07),
				Vector3(qx + 0.07, 15.22, tz + 0.07),
				1.0,
				0.80,
				0.95
			)
		# Sloped top chords
		InteriorKitScript._add_sloped_beam(
			st_loft,
			Vector3(vx0, y_eave - 0.06, tz),
			Vector3(vx_mid, y_ridge - 0.06, tz),
			Vector3.UP,
			0.14,
			0.16
		)
		InteriorKitScript._add_sloped_beam(
			st_loft,
			Vector3(vx_mid, y_ridge - 0.06, tz),
			Vector3(vx1, y_eave - 0.06, tz),
			Vector3.UP,
			0.14,
			0.16
		)

	if col_parent != null:
		InteriorKitScript.add_static_aabb_collider(
			col_parent,
			"MSEE_SkylightVaultCap",
			Vector3(vx0 - 0.25, 15.10, vz0 - 0.25),
			Vector3(vx1 + 0.25, 15.55, vz1 + 0.25)
		)

	# Dry Indiana Limestone Colonnade Pilasters & 3F Cornice Frieze Bands (flush <= 0.22m against walls)
	var north_pilasters_x: Array[float] = [-33.5, -28.25, -23.0, -17.75, -12.5]
	for px: float in north_pilasters_x:
		InteriorKitScript.add_solid_aabb(
			st_stone,
			Vector3(px - 0.28, 0.0, -28.00),
			Vector3(px + 0.28, 4.44, -27.78),
			1.0,
			0.80,
			0.96
		)
		InteriorKitScript.add_solid_aabb(
			st_stone,
			Vector3(px - 0.26, GALLERY_Y, -28.00),
			Vector3(px + 0.26, 14.65, -27.80),
			1.0,
			0.82,
			0.98
		)

	var east_pilasters_z: Array[float] = [-25.0, -20.0, -15.0, -10.0]
	for pz: float in east_pilasters_z:
		InteriorKitScript.add_solid_aabb(
			st_stone,
			Vector3(-10.22, 0.0, pz - 0.28),
			Vector3(-10.00, 4.44, pz + 0.28),
			1.0,
			0.80,
			0.96
		)
		InteriorKitScript.add_solid_aabb(
			st_stone,
			Vector3(-10.20, GALLERY_Y, pz - 0.26),
			Vector3(-10.00, 14.65, pz + 0.26),
			1.0,
			0.82,
			0.98
		)

	# Upper 3F limestone entablature band at Y = 9.55m across North & East walls
	InteriorKitScript.add_solid_aabb(
		st_trim,
		Vector3(-36.0, 9.50, -28.00),
		Vector3(-10.0, 9.82, -27.84),
		1.0,
		0.84,
		0.98
	)
	InteriorKitScript.add_solid_aabb(
		st_trim,
		Vector3(-10.16, 9.50, -28.0),
		Vector3(-10.00, 9.82, -4.0),
		1.0,
		0.84,
		0.98
	)

	# Flush 2mm Boilermaker Terrazzo Atrium Medallion Border on 1F Floor (visual only, zero snag!)
	var st_gold_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, old_gold_mat)
	var st_copper: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, copper_mat)
	var st_wood: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, oak_walnut)
	InteriorKitScript.add_solid_aabb(
		st_gold_floor,
		Vector3(-26.2, 0.001, -19.2),
		Vector3(-19.8, 0.004, -19.02)
	)
	InteriorKitScript.add_solid_aabb(
		st_gold_floor,
		Vector3(-26.2, 0.001, -12.98),
		Vector3(-19.8, 0.004, -12.80)
	)
	InteriorKitScript.add_solid_aabb(
		st_gold_floor,
		Vector3(-26.2, 0.001, -19.02),
		Vector3(-26.02, 0.004, -12.98)
	)
	InteriorKitScript.add_solid_aabb(
		st_gold_floor,
		Vector3(-19.98, 0.001, -19.02),
		Vector3(-19.8, 0.004, -12.98)
	)
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(-23.6, 0.002, -16.6),
		Vector3(-22.4, 0.005, -15.4)
	)

	# Walnut & Old Gold architectural wayfinding plaque above 1F Concourse Archway
	InteriorKitScript.add_solid_aabb(
		st_wood,
		Vector3(-14.60, 3.94, -4.06),
		Vector3(-11.40, 4.30, -3.98)
	)
	InteriorKitScript.add_solid_aabb(
		st_gold_floor,
		Vector3(-14.40, 4.06, -4.08),
		Vector3(-11.60, 4.18, -4.05)
	)

	# Recessed gallery underside troffers under North & West 2F walkways
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-35.2, -27.2, 24.4, 3.8),
		GALLERY_Y - GALLERY_SLAB_T,
		4,
		1,
		Vector2(1.20, 0.56),
		true,
		2.0
	)


static func _build_skybridge_zone(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_parent: Node3D,
	sockets_root: Node3D
) -> void:
	var terrazzo_gold: Material = MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	var ceiling_std: Material = MaterialLibraryScript.get_acoustic_ceiling(&"default")
	var limestone_trim: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var limestone_honed: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var dark_loft: Material = MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")
	var oak_walnut: Material = MaterialLibraryScript.get_oak_wood(&"walnut")
	var glass_lit: Material = MaterialLibraryScript.get_glass_atrium(true)
	var copper_mat: Material = MaterialLibraryScript.get_copper_faraday_mesh()

	var sb_x0: float = -25.00
	var sb_x1: float = -20.20
	var sb_z0: float = -4.00
	var sb_z1: float = 10.00
	var sb_y0: float = GALLERY_Y          # 4.80m
	var sb_y1: float = GALLERY_Y + 4.00   # 8.80m
	var sb_bot: float = sb_y0 - GALLERY_SLAB_T # 4.44m
	var sb_top: float = sb_y1 + GALLERY_SLAB_T # 9.16m

	var st_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, terrazzo_gold)
	var st_ceil: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, ceiling_std)
	var st_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, limestone_trim)
	var st_stone: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, limestone_honed)
	var st_loft: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, dark_loft)
	var st_wood: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, oak_walnut)
	var st_glass: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, glass_lit)
	var st_copper: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, copper_mat)

	# Continuous 14.0m Skybridge Floor Deck (Z in [-4.00, +10.00], 0.00mm gap at both ends!)
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(sb_x0, sb_y0, sb_z0),
		Vector3(sb_x1, sb_y0, sb_z0),
		Vector3(sb_x1, sb_y0, sb_z1),
		Vector3(sb_x0, sb_y0, sb_z1),
		Vector3.UP,
		1.0
	)
	InteriorKitScript.add_solid_aabb(
		st_trim,
		Vector3(sb_x0 - 0.22, sb_bot, -3.55),
		Vector3(sb_x1 + 0.22, sb_y0 - 0.002, 9.55),
		1.0,
		0.78,
		0.94
	)
	if col_parent != null:
		InteriorKitScript.add_static_aabb_collider(
			col_parent,
			"Skybridge_FloorDeck",
			Vector3(sb_x0, sb_bot, sb_z0),
			Vector3(sb_x1, sb_y0, sb_z1)
		)

	# Continuous Skybridge Roof / Ceiling Slab + Recessed Troffer Lighting
	InteriorKitScript.emit_quad_facing(
		st_ceil,
		Vector3(sb_x0, sb_y1, sb_z1),
		Vector3(sb_x1, sb_y1, sb_z1),
		Vector3(sb_x1, sb_y1, sb_z0),
		Vector3(sb_x0, sb_y1, sb_z0),
		Vector3.DOWN,
		1.0
	)
	InteriorKitScript.add_solid_aabb(
		st_loft,
		Vector3(sb_x0 - 0.22, sb_y1 + 0.002, -3.55),
		Vector3(sb_x1 + 0.22, sb_top, 9.55),
		1.0,
		0.82,
		0.96
	)
	if col_parent != null:
		InteriorKitScript.add_static_aabb_collider(
			col_parent,
			"Skybridge_RoofSlab",
			Vector3(sb_x0 - 0.22, sb_y1, sb_z0),
			Vector3(sb_x1 + 0.22, sb_top, sb_z1)
		)

	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(sb_x0 + 0.45, -3.10, (sb_x1 - sb_x0) - 0.90, 12.20),
		sb_y1,
		1,
		4,
		Vector2(1.25, 0.56),
		true,
		2.15
	)

	# Glazed East & West Skybridge Curtain Walls (Z in [-3.55, +9.55]) + Side Colliders
	var span_z0: float = -3.55
	var span_z1: float = 9.55
	for side_i: int in range(2):
		var is_west: bool = (side_i == 0)
		var wall_x_in: float = sb_x0 if is_west else sb_x1
		var wall_x_out: float = (sb_x0 - 0.20) if is_west else (sb_x1 + 0.20)
		var x_lo: float = minf(wall_x_in, wall_x_out)
		var x_hi: float = maxf(wall_x_in, wall_x_out)

		# Limestone knee-wall sill (Y in [4.80, 5.16]) + overhead transom spandrel (Y in [8.54, 8.80])
		InteriorKitScript.add_solid_aabb(
			st_stone,
			Vector3(x_lo, sb_y0, span_z0),
			Vector3(x_hi, sb_y0 + 0.36, span_z1),
			1.0,
			0.80,
			0.95
		)
		InteriorKitScript.add_solid_aabb(
			st_loft,
			Vector3(x_lo, sb_y1 - 0.26, span_z0),
			Vector3(x_hi, sb_y1, span_z1),
			1.0,
			0.82,
			0.96
		)

		# Full-span tempered skybridge curtain glass (Y in [5.16, 8.54])
		var gx_lo: float = 0.5 * (x_lo + x_hi) - 0.02
		var gx_hi: float = 0.5 * (x_lo + x_hi) + 0.02
		InteriorKitScript.add_solid_aabb(
			st_glass,
			Vector3(gx_lo, sb_y0 + 0.36, span_z0),
			Vector3(gx_hi, sb_y1 - 0.26, span_z1),
			0.6,
			0.94,
			0.99
		)

		# Warm walnut pedestrian handrail bar at Y = +5.86m (1.06m above deck)
		var rail_x0: float = wall_x_in if is_west else (wall_x_in - 0.07)
		var rail_x1: float = (wall_x_in + 0.07) if is_west else wall_x_in
		InteriorKitScript.add_solid_aabb(
			st_wood,
			Vector3(rail_x0, sb_y0 + 1.01, span_z0),
			Vector3(rail_x1, sb_y0 + 1.08, span_z1),
			1.0,
			0.84,
			0.98
		)

		# 6 two-tone dark-steel + bronze structural curtain-wall mullions
		# (strictly outside the 4.80m clear walkway X in [-25.00, -20.20], faceplates <= 0.015m proud)
		var mull_x_lo: float = x_lo if is_west else (x_lo + 0.014)
		var mull_x_hi: float = (x_hi - 0.014) if is_west else x_hi
		var face_in_lo: float = (x_hi - 0.014) if is_west else (x_lo + 0.001)
		var face_in_hi: float = (x_hi - 0.001) if is_west else (x_lo + 0.014)
		var face_out_lo: float = (x_lo - 0.014) if is_west else x_hi
		var face_out_hi: float = x_lo if is_west else (x_hi + 0.014)

		# Exterior bronze transom spandrel reveal band (0.014m proud, strictly outside walkway)
		InteriorKitScript.add_solid_aabb(
			st_copper,
			Vector3(face_out_lo, 8.58, span_z0),
			Vector3(face_out_hi, 8.68, span_z1),
			1.0,
			0.86,
			0.98
		)

		for m_i: int in range(6):
			var mz: float = lerpf(span_z0 + 0.90, span_z1 - 0.90, float(m_i) / 5.0)
			InteriorKitScript.add_solid_aabb(
				st_loft,
				Vector3(mull_x_lo, sb_y0 + 0.36, mz - 0.070),
				Vector3(mull_x_hi, sb_y1 - 0.26, mz + 0.070),
				1.0,
				0.78,
				0.94
			)
			InteriorKitScript.add_solid_aabb(
				st_copper,
				Vector3(face_in_lo, sb_y0 + 0.36, mz - 0.042),
				Vector3(face_in_hi, sb_y1 - 0.26, mz + 0.042),
				1.0,
				0.86,
				0.98
			)
			InteriorKitScript.add_solid_aabb(
				st_copper,
				Vector3(face_out_lo, sb_y0 + 0.36, mz - 0.042),
				Vector3(face_out_hi, sb_y1 - 0.26, mz + 0.042),
				1.0,
				0.86,
				0.98
			)

		if col_parent != null:
			InteriorKitScript.add_static_aabb_collider(
				col_parent,
				"Skybridge_Wall_%s" % ("West" if is_west else "East"),
				Vector3(x_lo, sb_y0, sb_z0),
				Vector3(x_hi, sb_y1, sb_z1)
			)

	# 6 overhead two-tone dark-steel + bronze structural cross-tie ribs at Y in [8.58, 8.78]
	for m_i: int in range(6):
		var mz: float = lerpf(span_z0 + 0.90, span_z1 - 0.90, float(m_i) / 5.0)
		InteriorKitScript.add_solid_aabb(
			st_loft,
			Vector3(sb_x0, 8.62, mz - 0.065),
			Vector3(sb_x1, 8.78, mz + 0.065),
			1.0,
			0.80,
			0.96
		)
		InteriorKitScript.add_solid_aabb(
			st_copper,
			Vector3(sb_x0, 8.58, mz - 0.042),
			Vector3(sb_x1, 8.62, mz + 0.042),
			1.0,
			0.88,
			0.99
		)

	# Portal jamb & header reveal trim at MSEE (Z in [-4.00, -3.55]) & Knoy (Z in [+9.55, +10.00])
	var end_ranges: Array[Vector2] = [Vector2(-4.02, -3.53), Vector2(9.53, 10.02)]
	for er: Vector2 in end_ranges:
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(sb_x0 - 0.12, sb_y0, er.x),
			Vector3(sb_x0, sb_y1, er.y)
		)
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(sb_x1, sb_y0, er.x),
			Vector3(sb_x1 + 0.12, sb_y1, er.y)
		)
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(sb_x0 - 0.12, sb_y1, er.x),
			Vector3(sb_x1 + 0.12, sb_y1 + 0.12, er.y)
		)

	_ensure_named_socket(
		sockets_root,
		"Socket_Skybridge_MSEE_Knoy",
		Vector3(-22.60, GALLERY_Y, 3.00),
		Vector3.ZERO
	)


static func _build_concourse_zone(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_parent: Node3D
) -> void:
	var plaster_cream: Material = MaterialLibraryScript.get_plaster_wall(&"warm_cream")
	var terrazzo_std: Material = MaterialLibraryScript.get_terrazzo_floor(&"default")
	var terrazzo_gold: Material = MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	var ceiling_std: Material = MaterialLibraryScript.get_acoustic_ceiling(&"default")
	var limestone_trim: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var oak_walnut: Material = MaterialLibraryScript.get_oak_wood(&"walnut")

	# 1F Innovation Concourse clear space: X in [-16.00, -6.45], Z in [-3.55, +9.55], Y in [0.0, +4.40]
	# North is closed by MSEE South wall (X <= -9.55) + NE filler segment [-9.55, -6.45];
	# South is closed by Knoy North wall (Z in [+9.55, +10.00]);
	# East is closed by BIDC West wall (X in [-6.45, -6.00]).
	var concourse_aabb := AABB(Vector3(-16.00, 0.0, -3.55), Vector3(9.55, 4.40, 13.10))
	var concourse_mats: Dictionary = {
		"wall": plaster_cream,
		"floor": terrazzo_std,
		"ceiling": ceiling_std,
		"reveal": limestone_trim,
		"baseboard": oak_walnut,
	}
	var concourse_opts: Dictionary = {
		"wall_thickness": WALL_T,
		"slab_thickness": SLAB_T,
		"omit_faces": ["north", "south", "east"],
		"baseboards": true,
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_parent,
		"Innovation_Concourse1F",
		concourse_aabb,
		concourse_mats,
		[],
		concourse_opts
	)

	# Exact North-East header closure between MSEE East wall (X = -9.55) and BIDC West wall (X = -6.45)
	var st_plaster: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_PLASTER, plaster_cream)
	var ne_min := Vector3(-9.55, 0.0, -4.00)
	var ne_max := Vector3(-6.45, 4.40, -3.55)
	InteriorKitScript.add_solid_aabb(st_plaster, ne_min, ne_max, 1.0, 0.78, 0.98)
	if col_parent != null:
		InteriorKitScript.add_static_aabb_collider(col_parent, "Concourse_NorthEastClosure", ne_min, ne_max)

	# Walnut acoustic wainscot feature slats along Concourse West wall
	var st_wood: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, oak_walnut)
	for s_i: int in range(8):
		var sz: float = -2.20 + float(s_i) * 1.48
		InteriorKitScript.add_solid_aabb(
			st_wood,
			Vector3(-16.00, 0.95, sz - 0.42),
			Vector3(-15.94, 2.95, sz + 0.42),
			1.0,
			0.82,
			0.97
		)

	# Recessed LED troffer grid in Concourse ceiling
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-15.20, -2.80, 8.00, 11.60),
		4.40,
		2,
		3,
		Vector2(1.18, 0.58),
		true,
		2.1
	)

	# Seamless 1F Doorway Floor Threshold Slabs (0.00mm floor gap across all 3 inter-wing portals!)
	var st_thresh: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, terrazzo_gold)
	var doorway_slabs: Array[Dictionary] = [
		{
			"name": "Thresh_MSEE_Concourse",
			"min": Vector3(-15.10, -SLAB_T, -4.00),
			"max": Vector3(-10.90, 0.0, -3.55),
		},
		{
			"name": "Thresh_Concourse_Knoy",
			"min": Vector3(-13.60, -SLAB_T, 9.55),
			"max": Vector3(-9.40, 0.0, 10.00),
		},
		{
			"name": "Thresh_Concourse_BIDC",
			"min": Vector3(-6.45, -SLAB_T, 0.90),
			"max": Vector3(-6.00, 0.0, 5.10),
		},
	]
	for dspec: Dictionary in doorway_slabs:
		var dmin: Vector3 = dspec["min"] as Vector3
		var dmax: Vector3 = dspec["max"] as Vector3
		InteriorKitScript.emit_quad_facing(
			st_thresh,
			Vector3(dmin.x, 0.0, dmin.z),
			Vector3(dmax.x, 0.0, dmin.z),
			Vector3(dmax.x, 0.0, dmax.z),
			Vector3(dmin.x, 0.0, dmax.z),
			Vector3.UP,
			1.0
		)
		if col_parent != null:
			InteriorKitScript.add_static_aabb_collider(
				col_parent,
				str(dspec["name"]),
				dmin,
				dmax
			)


static func _build_knoy_bullpen_zone(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_parent: Node3D,
	sockets_root: Node3D
) -> void:
	var plaster_sage: Material = MaterialLibraryScript.get_plaster_wall(&"sage_ece")
	var plaster_std: Material = MaterialLibraryScript.get_plaster_wall(&"default")
	var brick_dark: Material = MaterialLibraryScript.get_brick_indoor_dry(&"dark")
	var epoxy_std: Material = MaterialLibraryScript.get_epoxy_shop_floor(&"default")
	var epoxy_stripe: Material = MaterialLibraryScript.get_epoxy_shop_floor(&"safety_stripe")
	var epoxy_cold: Material = MaterialLibraryScript.get_epoxy_shop_floor(&"cold_aisle")
	var terrazzo_std: Material = MaterialLibraryScript.get_terrazzo_floor(&"default")
	var ceiling_std: Material = MaterialLibraryScript.get_acoustic_ceiling(&"default")
	var dark_loft: Material = MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")
	var limestone_honed: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var limestone_trim: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var copper_mat: Material = MaterialLibraryScript.get_copper_faraday_mesh()
	var glass_dark: Material = MaterialLibraryScript.get_glass_atrium(false)

	# Knoy Bullpen clear space: X in [-34.00, -6.45], Z in [+10.00, +32.00], Y in [0.0, +9.20]
	# East face at X = -6.45 shares BIDC's West wall across Z in [10.00, 14.45] with zero overlap!
	var knoy_aabb := AABB(Vector3(-34.00, 0.0, 10.00), Vector3(27.55, 9.20, 22.00))
	var knoy_mats: Dictionary = {
		"wall": plaster_sage,
		"south_wall": brick_dark,
		"floor": epoxy_std,
		"ceiling": ceiling_std,
		"reveal": limestone_trim,
		"baseboard": limestone_honed,
	}
	var knoy_openings: Array = [
		{
			"wall": "north",
			"center": -11.50,
			"sill_y": 0.0,
			"width": 4.20,
			"height": 3.80,
			"frame": true,
		},
		{
			"wall": "north",
			"center": -22.60,
			"sill_y": GALLERY_Y,
			"width": 4.80,
			"height": 4.00,
			"frame": false,
		},
		{
			"wall": "south",
			"center": -19.00,
			"sill_y": 0.0,
			"width": 3.60,
			"height": 3.40,
			"frame": true,
			"portal_id": &"Portal_South_Knoy",
		},
	]
	var knoy_opts: Dictionary = {
		"wall_thickness": WALL_T,
		"slab_thickness": SLAB_T,
		"omit_faces": ["east"],
		"sockets_parent": sockets_root,
		"baseboards": true,
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_parent,
		"Knoy_RoboticsBullpen",
		knoy_aabb,
		knoy_mats,
		knoy_openings,
		knoy_opts
	)

	# Non-overlapping East closure for Knoy south of BIDC's South wall (Z in [14.45, 32.45])
	# plus top 0.20m parapet strip (Y in [9.00, 9.20], Z in [9.55, 14.45])
	var st_knoy_wall: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_PLASTER, plaster_sage)
	var ke_south_min := Vector3(-6.45, 0.0, 14.45)
	var ke_south_max := Vector3(-6.00, 9.20, 32.45)
	InteriorKitScript.add_solid_aabb(st_knoy_wall, ke_south_min, ke_south_max, 1.0, 0.78, 0.98)
	var ke_top_min := Vector3(-6.45, 9.00, 9.55)
	var ke_top_max := Vector3(-6.00, 9.20, 14.45)
	InteriorKitScript.add_solid_aabb(st_knoy_wall, ke_top_min, ke_top_max, 1.0, 0.88, 0.98)
	if col_parent != null:
		InteriorKitScript.add_static_aabb_collider(col_parent, "Knoy_EastWall_South", ke_south_min, ke_south_max)
		InteriorKitScript.add_static_aabb_collider(col_parent, "Knoy_EastWall_TopStrip", ke_top_min, ke_top_max)

	# 2F Overlook Gallery (Y = +4.80m) connecting directly to 2F Skybridge + Walkable Staircase
	var knoy_outer_2f := Rect2(-34.00, 10.00, 27.55, 22.00)
	var knoy_void_2f := Rect2(-28.50, 14.80, 22.05, 17.20)
	InteriorKitScript.add_atrium_slab_with_void(
		buckets,
		col_parent,
		"Knoy_Overlook2F",
		knoy_outer_2f,
		knoy_void_2f,
		GALLERY_Y,
		GALLERY_SLAB_T,
		terrazzo_std,
		ceiling_std,
		[{"edge": "north", "center": -26.80, "width": 2.50}]
	)

	InteriorKitScript.add_stair_flight(
		buckets,
		col_parent,
		"Knoy_OverlookStair",
		Vector3(-26.80, 0.0, 23.80),
		Vector3.FORWARD,
		2.20,
		GALLERY_Y,
		9.00,
		limestone_honed,
		dark_loft,
		true
	)

	# Overhead Knoy ceiling LED troffers
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-32.80, 11.20, 25.00, 19.60),
		9.20,
		4,
		4,
		Vector2(1.25, 0.58),
		false,
		2.2
	)

	# Central 1F Robotics Calibration Test-Ring Arena (visual-only 4mm floor inlay -> zero snag!)
	var st_cold: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, epoxy_cold)
	var st_stripe: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, epoxy_stripe)
	var st_copper: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, copper_mat)
	var arena_cx: float = -19.50
	var arena_cz: float = 20.50
	var arena_half: float = 2.50
	var stripe_w: float = 0.16

	InteriorKitScript.add_solid_aabb(
		st_cold,
		Vector3(arena_cx - arena_half, 0.001, arena_cz - arena_half),
		Vector3(arena_cx + arena_half, 0.004, arena_cz + arena_half)
	)
	# Perimeter Old Gold safety stripes + calibration crosshairs
	InteriorKitScript.add_solid_aabb(
		st_stripe,
		Vector3(arena_cx - arena_half - stripe_w, 0.002, arena_cz - arena_half - stripe_w),
		Vector3(arena_cx + arena_half + stripe_w, 0.005, arena_cz - arena_half)
	)
	InteriorKitScript.add_solid_aabb(
		st_stripe,
		Vector3(arena_cx - arena_half - stripe_w, 0.002, arena_cz + arena_half),
		Vector3(arena_cx + arena_half + stripe_w, 0.005, arena_cz + arena_half + stripe_w)
	)
	InteriorKitScript.add_solid_aabb(
		st_stripe,
		Vector3(arena_cx - arena_half - stripe_w, 0.002, arena_cz - arena_half),
		Vector3(arena_cx - arena_half, 0.005, arena_cz + arena_half)
	)
	InteriorKitScript.add_solid_aabb(
		st_stripe,
		Vector3(arena_cx + arena_half, 0.002, arena_cz - arena_half),
		Vector3(arena_cx + arena_half + stripe_w, 0.005, arena_cz + arena_half)
	)
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(arena_cx - 1.80, 0.003, arena_cz - 0.05),
		Vector3(arena_cx + 1.80, 0.006, arena_cz + 0.05)
	)
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(arena_cx - 0.05, 0.003, arena_cz - 1.80),
		Vector3(arena_cx + 0.05, 0.006, arena_cz + 1.80)
	)

	# Glazed Faculty / Robotics Control Booth & Secure Autonomy Lab (SE corner of Knoy):
	# X in [-13.50, -6.45], Z in [+22.50, +32.00], Y in [0.0, +4.10]
	InteriorKitScript.add_partition_wall(
		buckets,
		col_parent,
		"Knoy_LabPartitionNorth",
		&"x",
		22.50,
		-13.725,
		-6.45,
		0.0,
		4.10,
		plaster_std,
		[
			{
				"sill_y": 1.05,
				"width": 4.40,
				"height": 2.00,
				"center": -10.00,
				"frame": true,
			},
		],
		WALL_T
	)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_parent,
		"Knoy_LabPartitionWest",
		&"z",
		-13.50,
		22.50,
		32.00,
		0.0,
		4.10,
		plaster_std,
		[
			{
				"sill_y": 0.0,
				"width": 2.80,
				"height": 3.00,
				"center": 25.20,
				"frame": true,
				"boilerkey_door": true,
				"portal_id": &"Socket_Door_Knoy_Lab",
				"sockets_parent": sockets_root,
				"normal": Vector3.LEFT,
			},
			{
				"sill_y": 1.05,
				"width": 2.80,
				"height": 1.95,
				"center": 29.40,
				"frame": true,
			},
		],
		WALL_T
	)

	# Observation glass panes + static colliders sealing Control Booth windows
	var st_glass_dark: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, glass_dark)
	InteriorKitScript.add_solid_aabb(
		st_glass_dark,
		Vector3(-12.20, 1.05, 22.48),
		Vector3(-7.80, 3.05, 22.52)
	)
	InteriorKitScript.add_solid_aabb(
		st_glass_dark,
		Vector3(-13.52, 1.05, 28.00),
		Vector3(-13.48, 3.00, 30.80)
	)
	if col_parent != null:
		InteriorKitScript.add_static_aabb_collider(
			col_parent,
			"Knoy_LabWindowNorthCol",
			Vector3(-12.20, 1.05, 22.42),
			Vector3(-7.80, 3.05, 22.58)
		)
		InteriorKitScript.add_static_aabb_collider(
			col_parent,
			"Knoy_LabWindowWestCol",
			Vector3(-13.58, 1.05, 28.00),
			Vector3(-13.42, 3.00, 30.80)
		)

	# Solid roof slab + copper Faraday RF shielding trim capping the Secure Autonomy Lab
	var st_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, limestone_trim)
	var lab_roof_min := Vector3(-13.725, 4.10, 22.275)
	var lab_roof_max := Vector3(-6.45, 4.42, 32.00)
	InteriorKitScript.add_solid_aabb(st_trim, lab_roof_min, lab_roof_max, 1.0, 0.84, 0.98)
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(-13.74, 4.02, 22.26),
		Vector3(-6.45, 4.10, 22.34)
	)
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(-13.74, 4.02, 22.26),
		Vector3(-13.66, 4.10, 32.00)
	)
	if col_parent != null:
		InteriorKitScript.add_static_aabb_collider(col_parent, "Knoy_LabRoofCap", lab_roof_min, lab_roof_max)

	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-12.80, 23.40, 5.60, 7.80),
		4.10,
		1,
		2,
		Vector2(1.18, 0.56),
		false,
		2.1
	)


static func _build_bidc_highbay_zone(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_parent: Node3D,
	sockets_root: Node3D
) -> void:
	var brick_glazed: Material = MaterialLibraryScript.get_brick_indoor_dry(&"glazed")
	var brick_dark: Material = MaterialLibraryScript.get_brick_indoor_dry(&"dark")
	var plaster_sage: Material = MaterialLibraryScript.get_plaster_wall(&"sage_ece")
	var epoxy_std: Material = MaterialLibraryScript.get_epoxy_shop_floor(&"default")
	var epoxy_stripe: Material = MaterialLibraryScript.get_epoxy_shop_floor(&"safety_stripe")
	var epoxy_cold: Material = MaterialLibraryScript.get_epoxy_shop_floor(&"cold_aisle")
	var dark_loft: Material = MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")
	var ceiling_std: Material = MaterialLibraryScript.get_acoustic_ceiling(&"default")
	var limestone_honed: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var limestone_trim: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var oak_walnut: Material = MaterialLibraryScript.get_oak_wood(&"walnut")
	var copper_mat: Material = MaterialLibraryScript.get_copper_faraday_mesh()
	var led_cyan: Material = MaterialLibraryScript.get_emissive_accent(Color(0.18, 0.92, 1.0), 2.3)

	# BIDC 2-Story High-Bay Fabrication Shop: EXACT 28.0m x 22.0m x 9.0m
	var bidc_aabb := AABB(Vector3(-6.00, 0.0, -8.00), Vector3(28.00, 9.00, 22.00))
	var bidc_mats: Dictionary = {
		"wall": brick_glazed,
		"north_wall": plaster_sage,
		"floor": epoxy_std,
		"ceiling": dark_loft,
		"reveal": limestone_trim,
		"baseboard": limestone_honed,
	}
	var bidc_openings: Array = [
		{
			"wall": "west",
			"center": 3.00,
			"sill_y": 0.0,
			"width": 4.20,
			"height": 3.80,
			"frame": true,
		},
		{
			"wall": "east",
			"center": 0.0,
			"sill_y": 0.0,
			"width": 4.40,
			"height": 4.20,
			"frame": true,
			"portal_id": &"Portal_East_MotorPool",
		},
	]
	var bidc_opts: Dictionary = {
		"wall_thickness": WALL_T,
		"slab_thickness": SLAB_T,
		"sockets_parent": sockets_root,
		"baseboards": true,
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_parent,
		"BIDC_HighBayShop",
		bidc_aabb,
		bidc_mats,
		bidc_openings,
		bidc_opts
	)

	# 2F Observation Mezzanine Walkway along South wall (X in [-6.00, +9.80], Z in [+9.80, +14.00], Y = +4.80m)
	InteriorKitScript.add_atrium_slab_with_void(
		buckets,
		col_parent,
		"BIDC_Mezzanine2F",
		Rect2(-6.00, -8.00, 15.80, 22.00),
		Rect2(-6.00, -8.00, 15.80, 17.80),
		GALLERY_Y,
		GALLERY_SLAB_T,
		epoxy_cold,
		ceiling_std,
		[]
	)

	# East edge balustrades flanking the stair landing at (9.80, 4.80, 11.90)
	InteriorKitScript._add_balustrade_segment(
		buckets,
		col_parent,
		"BIDC_MezzRail_EastN",
		Vector3(9.74, GALLERY_Y, 9.86),
		Vector3(9.74, GALLERY_Y, 10.80),
		1.10
	)
	InteriorKitScript._add_balustrade_segment(
		buckets,
		col_parent,
		"BIDC_MezzRail_EastS",
		Vector3(9.74, GALLERY_Y, 13.00),
		Vector3(9.74, GALLERY_Y, 13.94),
		1.10
	)

	# Walkable Industrial Mezzanine Staircase (28.07° <= 29.0°)
	InteriorKitScript.add_stair_flight(
		buckets,
		col_parent,
		"BIDC_MezzanineStair",
		Vector3(18.80, 0.0, 11.90),
		Vector3.LEFT,
		2.00,
		GALLERY_Y,
		9.00,
		limestone_honed,
		dark_loft,
		true
	)

	# High-bay steel roof trusses + Industrial LED high-bay troffers
	var st_loft: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, dark_loft)
	for tx: float in [-3.0, 2.5, 8.0, 13.5, 19.0]:
		InteriorKitScript.add_solid_aabb(
			st_loft,
			Vector3(tx - 0.11, 8.42, -7.95),
			Vector3(tx + 0.11, 8.64, 13.95),
			1.0,
			0.76,
			0.94
		)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-4.80, -6.80, 25.40, 19.20),
		9.00,
		4,
		3,
		Vector2(1.40, 0.62),
		false,
		2.35
	)

	# Overhead Purdue Old Gold 5-Ton Bridge Crane (Y = +7.40m runways, Hoist bottom strictly >= +5.60m!)
	var st_gold_crane: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, epoxy_stripe)
	var st_copper: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, copper_mat)
	var runway_z_north: float = -7.30
	var runway_z_south: float = 9.10

	# North & South elevated 28m steel runway I-beams at Y = +7.40m + roof hanger struts
	for rz: float in [runway_z_north, runway_z_south]:
		InteriorKitScript.add_solid_aabb(
			st_loft,
			Vector3(-5.95, 7.22, rz - 0.14),
			Vector3(21.95, 7.58, rz + 0.14),
			1.0,
			0.78,
			0.95
		)
		for hx: float in [-4.5, 1.5, 7.5, 13.5, 19.5]:
			InteriorKitScript.add_solid_aabb(
				st_loft,
				Vector3(hx - 0.08, 7.58, rz - 0.08),
				Vector3(hx + 0.08, 8.98, rz + 0.08),
				1.0,
				0.78,
				0.94
			)

	# End trucks + Twin Purdue Old Gold 5-Ton Bridge Girders at X = +7.50m
	var bridge_x: float = 7.50
	for rz: float in [runway_z_north, runway_z_south]:
		InteriorKitScript.add_solid_aabb(
			st_loft,
			Vector3(bridge_x - 0.85, 7.58, rz - 0.22),
			Vector3(bridge_x + 0.85, 7.92, rz + 0.22),
			1.0,
			0.80,
			0.96
		)
	for gx_off: float in [-0.46, 0.46]:
		InteriorKitScript.add_solid_aabb(
			st_gold_crane,
			Vector3(bridge_x + gx_off - 0.14, 7.72, runway_z_north - 0.15),
			Vector3(bridge_x + gx_off + 0.14, 8.18, runway_z_south + 0.15),
			1.0,
			0.84,
			0.98
		)

	# Cross-travel hoist trolley + 4 wire cables + 5-Ton Hoist Block (Y in [+5.60, +6.14] > +5.20m!)
	var trolley_z: float = 0.50
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(bridge_x - 0.62, 8.12, trolley_z - 0.55),
		Vector3(bridge_x + 0.62, 8.38, trolley_z + 0.55),
		1.0,
		0.84,
		0.98
	)
	for cx_s: float in [-0.15, 0.15]:
		for cz_s: float in [-0.15, 0.15]:
			InteriorKitScript.add_solid_aabb(
				st_loft,
				Vector3(bridge_x + cx_s - 0.018, 6.10, trolley_z + cz_s - 0.018),
				Vector3(bridge_x + cx_s + 0.018, 8.12, trolley_z + cz_s + 0.018)
			)
	# Sheave block & heavy forged lower hook assembly (strictly Y >= +5.60m!)
	InteriorKitScript.add_solid_aabb(
		st_gold_crane,
		Vector3(bridge_x - 0.28, 5.82, trolley_z - 0.24),
		Vector3(bridge_x + 0.28, 6.14, trolley_z + 0.24),
		1.0,
		0.82,
		0.98
	)
	InteriorKitScript.add_solid_aabb(
		st_loft,
		Vector3(bridge_x - 0.10, 5.60, trolley_z - 0.14),
		Vector3(bridge_x + 0.10, 5.82, trolley_z + 0.14),
		1.0,
		0.76,
		0.92
	)

	# Flush Shop-Floor Safety-Stripe Hazard Borders framing Central Drive Aisle & CNC Machine Bays
	InteriorKitScript.add_solid_aabb(
		st_gold_crane,
		Vector3(-5.40, 0.001, -4.15),
		Vector3(21.40, 0.004, -3.99)
	)
	InteriorKitScript.add_solid_aabb(
		st_gold_crane,
		Vector3(-5.40, 0.001, 4.85),
		Vector3(11.60, 0.004, 5.01)
	)

	# `Torque` Motor-Pool Customization Bay (X in [+12.60, +21.40], centered at Z = 0.0):
	# Low-profile 18mm visual-only hydraulic lift tracks + bay outline (0 floor collider snags!)
	for track_z: float in [-1.15, 1.15]:
		InteriorKitScript.add_solid_aabb(
			st_loft,
			Vector3(13.20, 0.001, track_z - 0.26),
			Vector3(18.20, 0.018, track_z + 0.26)
		)
		InteriorKitScript.add_solid_aabb(
			st_gold_crane,
			Vector3(18.20, 0.001, track_z - 0.26),
			Vector3(18.55, 0.010, track_z + 0.26)
		)
	InteriorKitScript.add_solid_aabb(
		st_gold_crane,
		Vector3(12.60, 0.001, -2.75),
		Vector3(19.20, 0.004, -2.60)
	)
	InteriorKitScript.add_solid_aabb(
		st_gold_crane,
		Vector3(12.60, 0.001, 2.60),
		Vector3(19.20, 0.004, 2.75)
	)

	# Flanking Motor-Pool Tool Cabinet & Diagnostic Telemetry Console (outside +/-5.0m clear lane!)
	var st_cab_dark: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_BRICK, brick_dark)
	var st_wood: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, oak_walnut)
	var st_led: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, led_cyan)

	var north_bench_min := Vector3(13.60, 0.0, -6.20)
	var north_bench_max := Vector3(18.40, 0.94, -5.20)
	InteriorKitScript.add_solid_aabb(st_cab_dark, north_bench_min, north_bench_max, 1.0, 0.78, 0.94)
	InteriorKitScript.add_solid_aabb(
		st_wood,
		Vector3(13.55, 0.94, -6.24),
		Vector3(18.45, 1.00, -5.16),
		1.0,
		0.86,
		0.98
	)
	InteriorKitScript.add_solid_aabb(
		st_loft,
		Vector3(15.20, 1.00, -6.18),
		Vector3(16.80, 1.88, -5.92),
		1.0,
		0.80,
		0.95
	)
	InteriorKitScript.add_solid_aabb(
		st_led,
		Vector3(15.35, 1.18, -5.91),
		Vector3(16.65, 1.72, -5.89)
	)

	var south_rack_min := Vector3(13.60, 0.0, 5.20)
	var south_rack_max := Vector3(17.40, 1.75, 6.05)
	InteriorKitScript.add_solid_aabb(st_cab_dark, south_rack_min, south_rack_max, 1.0, 0.78, 0.94)
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(13.65, 0.85, 5.18),
		Vector3(17.35, 0.92, 6.07)
	)

	# Overhead articulated `Torque` vehicle telemetry & welding gantry boom (strictly Y >= +5.44m > +5.20m!)
	_add_bidc_torque_overhead_boom(buckets)

	if col_parent != null:
		InteriorKitScript.add_static_aabb_collider(
			col_parent,
			"BIDC_MotorPoolToolBenchN",
			Vector3(13.55, 0.0, -6.24),
			Vector3(18.45, 1.88, -5.16)
		)
		InteriorKitScript.add_static_aabb_collider(
			col_parent,
			"BIDC_MotorPoolPartsRackS",
			south_rack_min,
			south_rack_max
		)

	_ensure_named_socket(
		sockets_root,
		"Socket_TorqueMotorPoolBay",
		Vector3(15.50, 0.0, 0.0),
		Vector3.ZERO
	)
	_ensure_named_socket(
		sockets_root,
		"Socket_GarageBay",
		Vector3(19.50, 0.0, 0.0),
		Vector3(0.0, 90.0, 0.0)
	)


static func _add_bidc_torque_overhead_boom(
	buckets: InteriorKitScript.SurfaceBucketSet
) -> void:
	var dark_loft: Material = MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")
	var epoxy_stripe: Material = MaterialLibraryScript.get_epoxy_shop_floor(&"safety_stripe")
	var copper_mat: Material = MaterialLibraryScript.get_copper_faraday_mesh()
	var led_cyan: Material = MaterialLibraryScript.get_emissive_accent(Color(0.18, 0.92, 1.0), 2.3)

	var st_loft: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, dark_loft)
	var st_gold: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, epoxy_stripe)
	var st_copper: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, copper_mat)
	var st_led: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, led_cyan)

	# Ceiling-mounted gantry suspension frame (X in [14.85, 17.15], Z in [-2.35, +2.35], Y in [7.88, 8.98])
	for sx: float in [15.00, 17.00]:
		for sz: float in [-2.10, 2.10]:
			InteriorKitScript.add_solid_aabb(
				st_loft,
				Vector3(sx - 0.06, 8.16, sz - 0.06),
				Vector3(sx + 0.06, 8.98, sz + 0.06),
				1.0,
				0.78,
				0.94
			)
	for sz: float in [-2.10, 2.10]:
		InteriorKitScript.add_solid_aabb(
			st_loft,
			Vector3(14.85, 8.02, sz - 0.08),
			Vector3(17.15, 8.18, sz + 0.08),
			1.0,
			0.80,
			0.95
		)
	InteriorKitScript.add_solid_aabb(
		st_gold,
		Vector3(15.82, 7.88, -2.35),
		Vector3(16.18, 8.14, 2.35),
		1.0,
		0.84,
		0.98
	)

	# North articulated robotic welding & plasma extraction arm (lowest point Y = +5.44m >= +5.40m)
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(15.80, 7.62, -1.85),
		Vector3(16.20, 7.88, -1.45),
		1.0,
		0.86,
		0.98
	)
	InteriorKitScript._add_sloped_beam(
		st_gold,
		Vector3(16.00, 7.66, -1.65),
		Vector3(15.05, 6.46, -1.20),
		Vector3.UP,
		0.13,
		0.15
	)
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(14.93, 6.34, -1.32),
		Vector3(15.17, 6.58, -1.08),
		1.0,
		0.86,
		0.98
	)
	InteriorKitScript._add_sloped_beam(
		st_loft,
		Vector3(15.05, 6.42, -1.20),
		Vector3(15.35, 5.66, -0.88),
		Vector3.UP,
		0.10,
		0.11
	)
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(15.22, 5.48, -1.00),
		Vector3(15.48, 5.68, -0.76),
		1.0,
		0.86,
		0.98
	)
	InteriorKitScript.add_solid_aabb(
		st_led,
		Vector3(15.27, 5.44, -0.95),
		Vector3(15.43, 5.48, -0.81)
	)

	# South articulated `Torque` optical chassis-telemetry boom arm (lowest point Y = +5.44m >= +5.40m)
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(15.80, 7.62, 1.45),
		Vector3(16.20, 7.88, 1.85),
		1.0,
		0.86,
		0.98
	)
	InteriorKitScript._add_sloped_beam(
		st_gold,
		Vector3(16.00, 7.66, 1.65),
		Vector3(16.95, 6.48, 1.20),
		Vector3.UP,
		0.13,
		0.15
	)
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(16.83, 6.36, 1.08),
		Vector3(17.07, 6.60, 1.32),
		1.0,
		0.86,
		0.98
	)
	InteriorKitScript._add_sloped_beam(
		st_loft,
		Vector3(16.95, 6.44, 1.20),
		Vector3(16.55, 5.70, 0.88),
		Vector3.UP,
		0.10,
		0.11
	)
	InteriorKitScript.add_solid_aabb(
		st_loft,
		Vector3(16.15, 5.50, 0.76),
		Vector3(16.95, 5.72, 1.00),
		1.0,
		0.80,
		0.95
	)
	InteriorKitScript.add_solid_aabb(
		st_led,
		Vector3(16.22, 5.44, 0.81),
		Vector3(16.88, 5.50, 0.95)
	)


static func _build_exterior_portal_aprons(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_parent: Node3D
) -> void:
	var limestone_honed: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var st_apron: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, limestone_honed)

	var aprons: Array[Dictionary] = [
		{
			"name": "Apron_Portal_West_Mall",
			"min": Vector3(-37.45, -SLAB_T, -18.10),
			"max": Vector3(-36.00, 0.0, -13.90),
		},
		{
			"name": "Apron_Portal_South_Knoy",
			"min": Vector3(-21.00, -SLAB_T, 32.00),
			"max": Vector3(-17.00, 0.0, 33.45),
		},
		{
			"name": "Apron_Portal_East_MotorPool",
			"min": Vector3(22.00, -SLAB_T, -2.40),
			"max": Vector3(23.45, 0.0, 2.40),
		},
	]
	for aspec: Dictionary in aprons:
		var amin: Vector3 = aspec["min"] as Vector3
		var amax: Vector3 = aspec["max"] as Vector3
		InteriorKitScript.emit_quad_facing(
			st_apron,
			Vector3(amin.x, 0.0, amin.z),
			Vector3(amax.x, 0.0, amin.z),
			Vector3(amax.x, 0.0, amax.z),
			Vector3(amin.x, 0.0, amax.z),
			Vector3.UP,
			1.0
		)
		if col_parent != null:
			InteriorKitScript.add_static_aabb_collider(
				col_parent,
				str(aspec["name"]),
				amin,
				amax
			)


# ==============================================================================
# 5. Batched MultiMesh Props, Lighting & Canonical Socket Helpers
# ==============================================================================

static func _spawn_tier_2_props(props_root: Node3D, col_parent: Node3D) -> void:
	var basis_pos_x := Basis.IDENTITY.rotated(Vector3.UP, PI * 0.5)
	var basis_neg_x := Basis.IDENTITY.rotated(Vector3.UP, -PI * 0.5)
	var basis_neg_z := Basis.IDENTITY.rotated(Vector3.UP, PI)

	# 1. MSEE 1F & 2F Heritage Oak Reading Tables (8 instances)
	var reading_tables: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(-33.20, 0.0, -24.50)),
		Transform3D(Basis.IDENTITY, Vector3(-33.20, 0.0, -8.50)),
		Transform3D(Basis.IDENTITY, Vector3(-12.80, 0.0, -24.50)),
		Transform3D(Basis.IDENTITY, Vector3(-12.80, 0.0, -17.50)),
		Transform3D(Basis.IDENTITY, Vector3(-33.20, GALLERY_Y, -16.00)),
		Transform3D(Basis.IDENTITY, Vector3(-23.00, GALLERY_Y, -25.20)),
		Transform3D(Basis.IDENTITY, Vector3(-12.80, GALLERY_Y, -16.00)),
		Transform3D(Basis.IDENTITY, Vector3(-12.80, GALLERY_Y, -6.80)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"MSEE_ReadingTables",
		&"oak_reading_table",
		reading_tables,
		col_parent,
		true
	)

	# 2. MSEE Sunlit Court & 1F Innovation Concourse Club Armchairs (8 instances)
	var lounge_chairs: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(-24.40, 0.0, -21.20)),
		Transform3D(Basis.IDENTITY, Vector3(-21.60, 0.0, -21.20)),
		Transform3D(basis_neg_z, Vector3(-24.40, 0.0, -18.80)),
		Transform3D(basis_neg_z, Vector3(-21.60, 0.0, -18.80)),
		Transform3D(basis_pos_x, Vector3(-14.90, 0.0, 0.80)),
		Transform3D(basis_pos_x, Vector3(-14.90, 0.0, 2.80)),
		Transform3D(basis_pos_x, Vector3(-14.90, 0.0, 4.80)),
		Transform3D(basis_pos_x, Vector3(-14.90, 0.0, 6.80)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"MSEE_ConcourseLounge",
		&"lounge_armchair",
		lounge_chairs,
		col_parent,
		true
	)

	# 3. Knoy Polytechnic Robotics Diagnostic Stations (`ece_lab_bench`, 8 instances)
	var lab_benches: Array[Transform3D] = [
		Transform3D(basis_pos_x, Vector3(-33.25, 0.0, 16.50)),
		Transform3D(basis_pos_x, Vector3(-33.25, 0.0, 20.00)),
		Transform3D(basis_pos_x, Vector3(-33.25, 0.0, 23.50)),
		Transform3D(basis_pos_x, Vector3(-33.25, 0.0, 27.00)),
		Transform3D(basis_neg_x, Vector3(-7.20, 0.0, 13.50)),
		Transform3D(basis_neg_x, Vector3(-7.20, 0.0, 17.50)),
		Transform3D(basis_pos_x, Vector3(-33.25, GALLERY_Y, 18.00)),
		Transform3D(basis_pos_x, Vector3(-33.25, GALLERY_Y, 23.00)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"Knoy_LabBenches",
		&"ece_lab_bench",
		lab_benches,
		col_parent,
		true
	)

	# 4. Knoy Secure Autonomy Lab Compute Cabinets (`anvil_server_rack`, 3 instances)
	var autonomy_racks: Array[Transform3D] = [
		Transform3D(basis_neg_x, Vector3(-7.15, 0.0, 24.40)),
		Transform3D(basis_neg_x, Vector3(-7.15, 0.0, 26.40)),
		Transform3D(basis_neg_x, Vector3(-7.15, 0.0, 28.40)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"Knoy_AutonomyRacks",
		&"anvil_server_rack",
		autonomy_racks,
		col_parent,
		true
	)

	# 5. BIDC High-Bay 5-Axis CNC Machining Centers (`cnc_mill`, 8 instances)
	var cnc_mills: Array[Transform3D] = [
		Transform3D(Basis.IDENTITY, Vector3(-2.20, 0.0, -5.80)),
		Transform3D(Basis.IDENTITY, Vector3(1.60, 0.0, -5.80)),
		Transform3D(Basis.IDENTITY, Vector3(5.40, 0.0, -5.80)),
		Transform3D(Basis.IDENTITY, Vector3(9.20, 0.0, -5.80)),
		Transform3D(basis_neg_z, Vector3(-2.20, 0.0, 6.80)),
		Transform3D(basis_neg_z, Vector3(1.60, 0.0, 6.80)),
		Transform3D(basis_neg_z, Vector3(5.40, 0.0, 6.80)),
		Transform3D(basis_neg_z, Vector3(9.20, 0.0, 6.80)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"BIDC_CNCMills",
		&"cnc_mill",
		cnc_mills,
		col_parent,
		true
	)


static func _build_tier_2_lighting(lighting_root: Node3D) -> void:
	InteriorKitScript.add_interior_reflection_probe(
		lighting_root,
		"MSEEKnoy_ReflectionProbe",
		Vector3(-7.0, 7.6, 2.5),
		Vector3(60.0, 15.8, 61.0),
		Color(0.27, 0.25, 0.23),
		0.68
	)

	# Strictly 9 shadowless, distance-faded (24.0 / 8.0) Light3Ds across all 5 zones
	InteriorKitScript.add_interior_light(
		lighting_root,
		"MSEE_AtriumNorthOmni",
		Vector3(-23.0, 6.2, -20.0),
		Color(1.0, 0.92, 0.80),
		1.45,
		18.0
	)
	InteriorKitScript.add_interior_light(
		lighting_root,
		"MSEE_AtriumSouthOmni",
		Vector3(-23.0, 6.2, -10.5),
		Color(1.0, 0.91, 0.78),
		1.40,
		17.0
	)
	InteriorKitScript.add_interior_spot_light(
		lighting_root,
		"MSEE_SkylightVaultSpot",
		Vector3(-23.0, 14.4, -16.0),
		Vector3(-23.0, 0.0, -16.0),
		Color(0.86, 0.93, 1.0),
		1.85,
		20.0,
		52.0
	)
	InteriorKitScript.add_interior_light(
		lighting_root,
		"Skybridge_SpanOmni",
		Vector3(-22.6, 7.9, 3.0),
		Color(0.98, 0.93, 0.84),
		1.25,
		12.0
	)
	InteriorKitScript.add_interior_light(
		lighting_root,
		"Concourse_HubOmni",
		Vector3(-11.2, 3.8, 3.0),
		Color(1.0, 0.92, 0.80),
		1.35,
		14.0
	)
	InteriorKitScript.add_interior_light(
		lighting_root,
		"Knoy_TestArenaOmni",
		Vector3(-19.5, 7.6, 20.5),
		Color(0.90, 0.96, 1.0),
		1.50,
		18.0
	)
	InteriorKitScript.add_interior_light(
		lighting_root,
		"Knoy_ControlLabOmni",
		Vector3(-10.5, 3.6, 26.8),
		Color(0.86, 0.95, 1.0),
		1.25,
		12.0
	)
	InteriorKitScript.add_interior_light(
		lighting_root,
		"BIDC_HighBayCNCOmni",
		Vector3(3.5, 7.2, 0.5),
		Color(0.94, 0.96, 1.0),
		1.55,
		19.0
	)
	InteriorKitScript.add_interior_light(
		lighting_root,
		"BIDC_TorqueMotorPoolOmni",
		Vector3(16.5, 6.8, 0.0),
		Color(1.0, 0.91, 0.76),
		1.50,
		17.0
	)


static func _ensure_named_socket(
	sockets_root: Node3D,
	socket_name: String,
	local_pos: Vector3,
	rot_deg: Vector3
) -> Marker3D:
	if not is_instance_valid(sockets_root) or not (sockets_root is Node3D):
		return null
	var existing: Node = sockets_root.get_node_or_null(NodePath(socket_name))
	if is_instance_valid(existing) and existing is Marker3D:
		return existing as Marker3D
	var marker := Marker3D.new()
	marker.name = socket_name
	marker.position = local_pos
	marker.rotation_degrees = rot_deg
	sockets_root.add_child(marker)
	return marker


static func _ensure_directional_socket(
	sockets_root: Node3D,
	socket_name: String,
	local_pos: Vector3,
	plus_z_dir: Vector3
) -> Marker3D:
	if not is_instance_valid(sockets_root) or not (sockets_root is Node3D):
		return null
	var existing: Node = sockets_root.get_node_or_null(NodePath(socket_name))
	if is_instance_valid(existing) and existing is Marker3D:
		return existing as Marker3D
	var n_horiz := Vector3(plus_z_dir.x, 0.0, plus_z_dir.z).normalized()
	var right_v: Vector3 = Vector3.UP.cross(n_horiz).normalized()
	var marker := Marker3D.new()
	marker.name = socket_name
	marker.transform = Transform3D(Basis(right_v, Vector3.UP, n_horiz), local_pos)
	sockets_root.add_child(marker)
	return marker


static func _ensure_all_canonical_sockets(sockets_root: Node3D) -> void:
	_ensure_directional_socket(sockets_root, "Portal_West_Mall", Vector3(-36.225, 0.0, -16.0), Vector3.RIGHT)
	_ensure_directional_socket(sockets_root, "Portal_South_Knoy", Vector3(-19.0, 0.0, 32.225), Vector3.FORWARD)
	_ensure_directional_socket(sockets_root, "Portal_East_MotorPool", Vector3(22.225, 0.0, 0.0), Vector3.LEFT)
	_ensure_named_socket(sockets_root, "Socket_Skybridge_MSEE_Knoy", Vector3(-22.60, GALLERY_Y, 3.00), Vector3.ZERO)
	_ensure_directional_socket(sockets_root, "Socket_Door_Knoy_Lab", Vector3(-13.50, 0.0, 25.20), Vector3.LEFT)
	_ensure_named_socket(sockets_root, "Socket_TorqueMotorPoolBay", Vector3(15.50, 0.0, 0.0), Vector3.ZERO)
	_ensure_named_socket(sockets_root, "Socket_GarageBay", Vector3(19.50, 0.0, 0.0), Vector3(0.0, 90.0, 0.0))


static func _normalize_subtree_lights(subtree_root: Node) -> void:
	if not is_instance_valid(subtree_root):
		return
	var stack: Array[Node] = [subtree_root]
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
