class_name InteriorBHEE
extends RefCounted
## Procedural dry indoor architecture, Jolt-safe multi-story circulation, and
## Faraday Lab interior generator for BHEE · Brown Family Hall of Electrical Engineering
## (Squad 2A — Protocol: Boilermaker).
##
## Spatial Hierarchy:
##   - 1F (`Y = 0.00m`): West Entrance Vestibule (`Portal_West_EngMall`), South Courtyard
##     Portal (`Portal_South_Courtyard`), 3-Story Brick & Concrete Flynn/BHEE Atrium
##     (`18.0m x 22.0m x 13.5m`) with dry limestone pilasters, bronze ECE heritage patent
##     plaques, terrazzo gold-inlay floor, and recessed coffered skylight clerestory.
##   - 2F (`Y = +4.50m`) & 3F (`Y = +9.00m`): Cantilevered perimeter walkways (`3.6m–4.8m`
##     wide) with 1.10m tempered-glass & brushed-bronze balustrades, `Socket_Log_BS02` on
##     2F North walkway, and gentle feature staircases (`23.4°` and `17.35°` slopes).
##   - B-Level (`Y = -4.50m`, Tier 2): Walkable stairwell shaft (`27.62°` slope), glazed-block
##     `ECE 001–019` corridor with overhead Purdue Old Gold anodized fiber-optic cable trays,
##     open `ECE 005` Electronics Teaching Lab, and dry indoor `ECE 007B` Copper-Mesh Faraday
##     Lab with bronze copper grounding straps, Maxwell's Equations whiteboard, `BoilerKeyDoor`
##     pocket (`SecurityDoor_BHEE_007B`), `Socket_PlayerWakeup_007B`, and `Socket_CircuitWorkbench`.

const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const InteriorKitScript = preload("res://procgen/InteriorKit.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")
const CircuitWorkbenchScript = preload("res://entities/interactables/CircuitWorkbench.gd")

const BUILDING_ID: StringName = &"bhee"
const DISPLAY_NAME: String = "BHEE · Brown Family Hall of Electrical Engineering"
const CANONICAL_WORLD_POS: Vector3 = Vector3(145.0, 0.0, -155.0)
const CANONICAL_YAW_DEG: float = 0.0
const INTERIOR_BOUNDS_LOCAL: AABB = AABB(Vector3(-19.0, -4.9, -14.2), Vector3(28.5, 18.9, 28.2))

const BOILERKEY_DOOR_SCENE_PATH: String = "res://entities/interactables/BoilerKeyDoor.tscn"
const CIRCUIT_WORKBENCH_SCENE_PATH: String = "res://entities/interactables/CircuitWorkbench.tscn"

const SECURITY_DOOR_ID: StringName = &"SecurityDoor_BHEE_007B"
const SECURITY_DOOR_LABEL: String = "ECE 007B · Faraday Lab"

# Static cache stores strictly Resource objects (PackedScene, ArrayMesh, Shape3D)
# and pure Variant value specs (String, bool, Transform3D), NEVER Node instances.
static var _resource_cache: Dictionary = {}


# ==============================================================================
# 1. Public Static Interface & Metadata Contract
# ==============================================================================

static func clear_cache() -> void:
	_resource_cache.clear()
	InteriorKitScript.clear_cache()
	CircuitWorkbenchScript.clear_cache()


static func get_portal_specs() -> Array[Dictionary]:
	var specs: Array[Dictionary] = [
		{
			"portal_id": &"Portal_West_EngMall",
			"local_pos": Vector3(-13.225, 0.0, 0.0),
			"outward_normal": Vector3(-1.0, 0.0, 0.0),
			"width": 3.60,
			"height": 3.40,
			"boilerkey_door_id": &"",
		},
		{
			"portal_id": &"Portal_South_Courtyard",
			"local_pos": Vector3(0.0, 0.0, 11.225),
			"outward_normal": Vector3(0.0, 0.0, 1.0),
			"width": 3.60,
			"height": 3.40,
			"boilerkey_door_id": &"",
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
	var clamped_tier: int = clampi(tier, 0, 2)
	var safe_mode: StringName = mode if mode != &"" else &"standalone"

	var root: Node3D = Node3D.new()
	root.name = "Interior_BHEE"
	root.position = Vector3.ZERO
	root.set_meta(&"building_id", BUILDING_ID)
	root.set_meta(&"display_name", DISPLAY_NAME)
	root.set_meta(&"tier", clamped_tier)
	root.set_meta(&"mode", safe_mode)
	root.set_meta(&"canonical_world_pos", CANONICAL_WORLD_POS)
	root.set_meta(&"canonical_yaw_deg", CANONICAL_YAW_DEG)
	root.set_meta(&"interior_bounds_local", INTERIOR_BOUNDS_LOCAL)
	root.set_meta(&"portal_specs", get_portal_specs())

	var geom_root: Node3D = Node3D.new()
	geom_root.name = "Geometry"
	root.add_child(geom_root)

	var col_root: Node3D = Node3D.new()
	col_root.name = "Colliders"
	root.add_child(col_root)

	var props_root: Node3D = Node3D.new()
	props_root.name = "Props"
	root.add_child(props_root)

	var lights_root: Node3D = Node3D.new()
	lights_root.name = "Lights"
	root.add_child(lights_root)

	var probes_root: Node3D = Node3D.new()
	probes_root.name = "Probes"
	root.add_child(probes_root)

	var sockets_root: Node3D = Node3D.new()
	sockets_root.name = "Sockets"
	root.add_child(sockets_root)

	if _has_cached_tier_shell(clamped_tier):
		_instantiate_cached_tier_shell(clamped_tier, geom_root, col_root, sockets_root)
	else:
		var buckets: InteriorKitScript.SurfaceBucketSet = InteriorKitScript.create_bucket_set()
		if clamped_tier == 0:
			_build_tier0_shell(buckets, col_root, sockets_root)
			buckets.commit_to_single_multimaterial_mesh(geom_root, "BHEE_Tier0_Shell")
		else:
			_build_vestibule_and_stoops(buckets, col_root, sockets_root)
			_build_atrium_and_walkways(buckets, col_root, sockets_root, clamped_tier >= 2)
			if clamped_tier >= 2:
				_build_blevel_complex(buckets, col_root, sockets_root)
			_ensure_canonical_sockets(sockets_root)
			buckets.commit_buckets(geom_root, "BHEE")
		_record_tier_shell_cache(clamped_tier, geom_root, col_root, sockets_root)

	if clamped_tier >= 1:
		_spawn_atrium_lounge_props(props_root, col_root)
		_build_reflection_probes(probes_root)
		if clamped_tier >= 2:
			_spawn_blevel_lab_props(props_root, col_root)
			_build_tier2_lights(lights_root)

	if safe_mode == &"campaign" and clamped_tier >= 2:
		mount_interactables(root, true)

	InteriorKitScript.sanitize_interior_hierarchy(root)
	return root


static func mount_interactables(interior_root: Node3D, include_workbench: bool = true) -> Array[Node3D]:
	var mounted: Array[Node3D] = []
	if not (is_instance_valid(interior_root) and interior_root is Node3D):
		return mounted

	var interactables_root: Node3D = null
	var existing_ir: Node = interior_root.get_node_or_null("Interactables")
	if is_instance_valid(existing_ir) and existing_ir is Node3D:
		interactables_root = existing_ir as Node3D
	else:
		interactables_root = Node3D.new()
		interactables_root.name = "Interactables"
		interior_root.add_child(interactables_root)

	var sockets_root: Node3D = null
	var existing_sr: Node = interior_root.get_node_or_null("Sockets")
	if is_instance_valid(existing_sr) and existing_sr is Node3D:
		sockets_root = existing_sr as Node3D

	# 1. Idempotent SecurityDoor_BHEE_007B BoilerKeyDoor mount
	var door_inst: Node3D = null
	var existing_door: Node = interactables_root.get_node_or_null(NodePath(String(SECURITY_DOOR_ID)))
	if is_instance_valid(existing_door) and existing_door is Node3D:
		door_inst = existing_door as Node3D
	elif is_instance_valid(sockets_root) and sockets_root is Node3D:
		var door_marker: Marker3D = _find_socket_marker(
			sockets_root,
			[SECURITY_DOOR_ID, &"Socket_SecurityDoor_BHEE_007B"]
		)
		if is_instance_valid(door_marker) and door_marker is Marker3D:
			var door_scene: PackedScene = _load_cached_packed_scene(BOILERKEY_DOOR_SCENE_PATH)
			if door_scene != null:
				var raw_door: Node = door_scene.instantiate()
				if is_instance_valid(raw_door) and raw_door is Node3D:
					door_inst = raw_door as Node3D
					door_inst.name = String(SECURITY_DOOR_ID)
					InteriorKitScript.mount_boilerkey_door(door_inst, door_marker, interactables_root)

	if is_instance_valid(door_inst) and door_inst is Node3D:
		_configure_security_door_instance(door_inst)
		mounted.append(door_inst)

	# 2. Idempotent CircuitWorkbench_007B mount inside ECE 007B Faraday Lab
	if include_workbench:
		var wb_inst: Node3D = null
		var existing_wb: Node = interactables_root.get_node_or_null("CircuitWorkbench_007B")
		if is_instance_valid(existing_wb) and existing_wb is Node3D:
			wb_inst = existing_wb as Node3D
		elif is_instance_valid(sockets_root) and sockets_root is Node3D:
			var wb_marker: Marker3D = _find_socket_marker(sockets_root, [&"Socket_CircuitWorkbench"])
			if is_instance_valid(wb_marker) and wb_marker is Marker3D:
				var wb_scene: PackedScene = _load_cached_packed_scene(CIRCUIT_WORKBENCH_SCENE_PATH)
				if wb_scene != null:
					var raw_wb: Node = wb_scene.instantiate()
					if is_instance_valid(raw_wb) and raw_wb is Node3D:
						wb_inst = raw_wb as Node3D
						wb_inst.name = "CircuitWorkbench_007B"
						interactables_root.add_child(wb_inst)
						if wb_inst.is_inside_tree() and wb_marker.is_inside_tree():
							wb_inst.global_transform = wb_marker.global_transform
						else:
							wb_inst.transform = wb_marker.transform

		if is_instance_valid(wb_inst) and wb_inst is Node3D:
			_clamp_interactable_visual_cost(wb_inst)
			mounted.append(wb_inst)

	InteriorKitScript.sanitize_interior_hierarchy(interior_root)
	return mounted


# ==============================================================================
# 2. Cached Resource Helpers, Streaming Mesh Cache & Interactable Safety Clamps
# ==============================================================================

static func _tier_mesh_cache_key(clamped_tier: int) -> String:
	if clamped_tier <= 0:
		return "tier0_shell"
	if clamped_tier == 1:
		return "tier1_buckets"
	return "tier2_buckets"


static func _tier_collider_cache_key(clamped_tier: int) -> String:
	return "tier%d_colliders" % clamped_tier


static func _tier_socket_cache_key(clamped_tier: int) -> String:
	return "tier%d_sockets" % clamped_tier


static func _has_cached_tier_shell(clamped_tier: int) -> bool:
	return (
		_resource_cache.has(_tier_mesh_cache_key(clamped_tier))
		and _resource_cache.has(_tier_collider_cache_key(clamped_tier))
		and _resource_cache.has(_tier_socket_cache_key(clamped_tier))
	)


static func _record_tier_shell_cache(
	clamped_tier: int,
	geom_root: Node3D,
	col_root: Node3D,
	sockets_root: Node3D
) -> void:
	var mesh_specs: Array[Dictionary] = []
	for ch: Node in geom_root.get_children():
		if is_instance_valid(ch) and ch is MeshInstance3D:
			var mi: MeshInstance3D = ch as MeshInstance3D
			if mi.mesh is ArrayMesh:
				mesh_specs.append({
					"name": String(mi.name),
					"mesh": mi.mesh as ArrayMesh,
					"cast_shadow_on": mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
					"gi_static": mi.gi_mode == GeometryInstance3D.GI_MODE_STATIC,
				})

	var col_specs: Array[Dictionary] = []
	var body_node: Node = col_root.get_node_or_null("InteriorStaticBody")
	if is_instance_valid(body_node) and body_node is StaticBody3D:
		for c_ch: Node in body_node.get_children():
			if is_instance_valid(c_ch) and c_ch is CollisionShape3D:
				var cs: CollisionShape3D = c_ch as CollisionShape3D
				if cs.shape != null:
					col_specs.append({
						"name": String(cs.name),
						"shape": cs.shape,
						"transform": cs.transform,
					})

	var sock_specs: Array[Dictionary] = []
	for s_ch: Node in sockets_root.get_children():
		if is_instance_valid(s_ch) and s_ch is Marker3D:
			var mk: Marker3D = s_ch as Marker3D
			sock_specs.append({
				"name": String(mk.name),
				"transform": mk.transform,
			})

	_resource_cache[_tier_mesh_cache_key(clamped_tier)] = mesh_specs
	_resource_cache[_tier_collider_cache_key(clamped_tier)] = col_specs
	_resource_cache[_tier_socket_cache_key(clamped_tier)] = sock_specs


static func _instantiate_cached_tier_shell(
	clamped_tier: int,
	geom_root: Node3D,
	col_root: Node3D,
	sockets_root: Node3D
) -> void:
	var m_var: Variant = _resource_cache.get(_tier_mesh_cache_key(clamped_tier), [])
	if m_var is Array:
		for item_var: Variant in (m_var as Array):
			if item_var is Dictionary:
				var spec: Dictionary = item_var as Dictionary
				var mesh_res: ArrayMesh = spec.get("mesh", null) as ArrayMesh
				if mesh_res == null:
					continue
				var cast_sh: bool = bool(spec.get("cast_shadow_on", false))
				var gi_stat: bool = bool(spec.get("gi_static", false))
				var mi: MeshInstance3D = MeshInstance3D.new()
				mi.name = str(spec.get("name", "BHEE_Mesh"))
				mi.mesh = mesh_res
				mi.cast_shadow = (
					GeometryInstance3D.SHADOW_CASTING_SETTING_ON
					if cast_sh
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				)
				mi.gi_mode = (
					GeometryInstance3D.GI_MODE_STATIC
					if gi_stat
					else GeometryInstance3D.GI_MODE_DISABLED
				)
				geom_root.add_child(mi)

	var c_var: Variant = _resource_cache.get(_tier_collider_cache_key(clamped_tier), [])
	if c_var is Array:
		var col_arr: Array = c_var as Array
		if not col_arr.is_empty():
			var body: StaticBody3D = InteriorKitScript.ensure_static_body(col_root)
			if is_instance_valid(body) and body is StaticBody3D:
				for item_var: Variant in col_arr:
					if item_var is Dictionary:
						var c_spec: Dictionary = item_var as Dictionary
						var shp: Shape3D = c_spec.get("shape", null) as Shape3D
						if shp == null:
							continue
						var cs: CollisionShape3D = CollisionShape3D.new()
						cs.name = str(c_spec.get("name", "ColShape"))
						cs.shape = shp
						var xf_var: Variant = c_spec.get("transform", Transform3D.IDENTITY)
						cs.transform = (xf_var as Transform3D) if xf_var is Transform3D else Transform3D.IDENTITY
						body.add_child(cs)

	var s_var: Variant = _resource_cache.get(_tier_socket_cache_key(clamped_tier), [])
	if s_var is Array:
		for item_var: Variant in (s_var as Array):
			if item_var is Dictionary:
				var s_spec: Dictionary = item_var as Dictionary
				var s_name: String = str(s_spec.get("name", "Socket"))
				var s_xf_var: Variant = s_spec.get("transform", Transform3D.IDENTITY)
				var s_xf: Transform3D = (s_xf_var as Transform3D) if s_xf_var is Transform3D else Transform3D.IDENTITY
				_ensure_marker(sockets_root, s_name, s_xf)


static func _load_cached_packed_scene(res_path: String) -> PackedScene:
	if _resource_cache.has(res_path):
		var cached_var: Variant = _resource_cache[res_path]
		if cached_var is PackedScene:
			return cached_var as PackedScene
	if not ResourceLoader.exists(res_path):
		return null
	var loaded: Resource = ResourceLoader.load(res_path)
	if loaded is PackedScene:
		var scene: PackedScene = loaded as PackedScene
		_resource_cache[res_path] = scene
		return scene
	return null


static func _find_socket_marker(sockets_root: Node3D, candidate_names: Array[StringName]) -> Marker3D:
	if not (is_instance_valid(sockets_root) and sockets_root is Node3D):
		return null
	for cname: StringName in candidate_names:
		var found: Node = sockets_root.get_node_or_null(NodePath(String(cname)))
		if is_instance_valid(found) and found is Marker3D:
			return found as Marker3D
	return null


static func _configure_security_door_instance(door_inst: Node3D) -> void:
	if not (is_instance_valid(door_inst) and door_inst is Node3D):
		return
	door_inst.name = String(SECURITY_DOOR_ID)
	if door_inst.is_inside_tree() and door_inst.has_method(&"configure_door"):
		door_inst.call(&"configure_door", SECURITY_DOOR_ID, true, &"", SECURITY_DOOR_LABEL)
	else:
		door_inst.set(&"door_id", SECURITY_DOOR_ID)
		door_inst.set(&"is_tunnel_hatch", false)
		door_inst.set(&"required_unlock_flag", &"")
		door_inst.set(&"door_label", SECURITY_DOOR_LABEL)
		door_inst.set(&"is_locked", true)
		door_inst.set(&"is_open", false)
		door_inst.set_meta(
			&"interaction_label",
			"%s — BoilerKey 2FA Locked (Use [Q] Optic Blind)" % SECURITY_DOOR_LABEL
		)

	_clamp_interactable_visual_cost(door_inst)


static func _clamp_interactable_visual_cost(root_node: Node3D) -> void:
	if not (is_instance_valid(root_node) and root_node is Node3D):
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
		elif cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for ch: Node in cur.get_children():
			stack.append(ch)


# ==============================================================================
# 3. Tier 0 Lightweight Portal Shell & Canonical Socket Guarantees
# ==============================================================================

static func _add_stoop_curb_fascia(
	st_curb: SurfaceTool,
	min_pt: Vector3,
	max_pt: Vector3,
	emit_west: bool,
	emit_east: bool,
	emit_north: bool,
	emit_south: bool
) -> void:
	if st_curb == null:
		return
	var vc_curb: Color = ArchPrimitivesScript.encode_vcolor(0.84, 0.03, 0.0, 0.15)
	var x0: float = minf(min_pt.x, max_pt.x)
	var x1: float = maxf(min_pt.x, max_pt.x)
	var y0: float = minf(min_pt.y, max_pt.y)
	var y1: float = maxf(min_pt.y, max_pt.y)
	var z0: float = minf(min_pt.z, max_pt.z)
	var z1: float = maxf(min_pt.z, max_pt.z)

	if emit_west:
		InteriorKitScript.emit_quad_facing(
			st_curb,
			Vector3(x0, y0, z0),
			Vector3(x0, y0, z1),
			Vector3(x0, y1, z1),
			Vector3(x0, y1, z0),
			Vector3.LEFT,
			1.0,
			vc_curb
		)
	if emit_east:
		InteriorKitScript.emit_quad_facing(
			st_curb,
			Vector3(x1, y0, z1),
			Vector3(x1, y0, z0),
			Vector3(x1, y1, z0),
			Vector3(x1, y1, z1),
			Vector3.RIGHT,
			1.0,
			vc_curb
		)
	if emit_north:
		InteriorKitScript.emit_quad_facing(
			st_curb,
			Vector3(x1, y0, z0),
			Vector3(x0, y0, z0),
			Vector3(x0, y1, z0),
			Vector3(x1, y1, z0),
			Vector3.FORWARD,
			1.0,
			vc_curb
		)
	if emit_south:
		InteriorKitScript.emit_quad_facing(
			st_curb,
			Vector3(x0, y0, z1),
			Vector3(x1, y0, z1),
			Vector3(x1, y1, z1),
			Vector3(x0, y1, z1),
			Vector3.BACK,
			1.0,
			vc_curb
		)


static func _build_tier0_shell(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	sockets_root: Node3D
) -> void:
	var mat_floor: StandardMaterial3D = MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	var mat_limestone: StandardMaterial3D = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var st_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, mat_floor)
	var st_curb: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, mat_limestone)
	var vc_top: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.0)

	# Lightweight West & South portal threshold pads (+Y floor walking surface + stone curb fascia)
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(-14.60, 0.00, -2.20),
		Vector3(-11.85, 0.00, -2.20),
		Vector3(-11.85, 0.00, 2.20),
		Vector3(-14.60, 0.00, 2.20),
		Vector3.UP,
		1.0,
		vc_top
	)
	_add_stoop_curb_fascia(
		st_curb,
		Vector3(-14.60, -0.40, -2.20),
		Vector3(-11.85, 0.00, 2.20),
		true,
		true,
		true,
		true
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"Tier0_WestPortal_Pad",
		Vector3(-14.60, -0.40, -2.20),
		Vector3(-11.85, 0.00, 2.20)
	)
	InteriorKitScript.add_portal_frame_and_reveals(
		buckets,
		col_root,
		sockets_root,
		Vector3(-13.225, 0.0, 0.0),
		Vector3.RIGHT,
		3.60,
		3.40,
		0.45,
		false,
		&"Portal_West_EngMall"
	)

	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(-2.20, 0.00, 9.85),
		Vector3(2.20, 0.00, 9.85),
		Vector3(2.20, 0.00, 12.60),
		Vector3(-2.20, 0.00, 12.60),
		Vector3.UP,
		1.0,
		vc_top
	)
	_add_stoop_curb_fascia(
		st_curb,
		Vector3(-2.20, -0.40, 9.85),
		Vector3(2.20, 0.00, 12.60),
		true,
		true,
		true,
		true
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"Tier0_SouthPortal_Pad",
		Vector3(-2.20, -0.40, 9.85),
		Vector3(2.20, 0.00, 12.60)
	)
	InteriorKitScript.add_portal_frame_and_reveals(
		buckets,
		col_root,
		sockets_root,
		Vector3(0.0, 0.0, 11.225),
		Vector3.FORWARD,
		3.60,
		3.40,
		0.45,
		false,
		&"Portal_South_Courtyard"
	)

	_ensure_canonical_sockets(sockets_root)


static func _ensure_marker(sockets_root: Node3D, marker_name: String, xf: Transform3D) -> Marker3D:
	var existing: Node = sockets_root.get_node_or_null(NodePath(marker_name))
	if is_instance_valid(existing) and existing is Marker3D:
		return existing as Marker3D
	var m: Marker3D = Marker3D.new()
	m.name = marker_name
	m.transform = xf
	sockets_root.add_child(m)
	return m


static func _portal_frame_basis(inward_normal: Vector3) -> Basis:
	var n_horiz: Vector3 = Vector3(inward_normal.x, 0.0, inward_normal.z).normalized()
	var right: Vector3 = Vector3.UP.cross(n_horiz).normalized()
	return Basis(right, Vector3.UP, n_horiz)


static func _ensure_canonical_sockets(sockets_root: Node3D) -> void:
	if not (is_instance_valid(sockets_root) and sockets_root is Node3D):
		return

	_ensure_marker(
		sockets_root,
		"Portal_West_EngMall",
		Transform3D(_portal_frame_basis(Vector3.RIGHT), Vector3(-13.225, 0.0, 0.0))
	)
	_ensure_marker(
		sockets_root,
		"Portal_South_Courtyard",
		Transform3D(_portal_frame_basis(Vector3.FORWARD), Vector3(0.0, 0.0, 11.225))
	)
	_ensure_marker(
		sockets_root,
		"Socket_Log_BS02",
		Transform3D(Basis.IDENTITY, Vector3(0.0, 4.50, -9.10))
	)

	var sec_xf: Transform3D = Transform3D(
		_portal_frame_basis(Vector3.RIGHT),
		Vector3(-9.225, -4.50, -8.625)
	)
	var existing_sec: Node = sockets_root.get_node_or_null("SecurityDoor_BHEE_007B")
	if is_instance_valid(existing_sec) and existing_sec is Marker3D:
		sec_xf = (existing_sec as Marker3D).transform
	else:
		_ensure_marker(sockets_root, "SecurityDoor_BHEE_007B", sec_xf)

	_ensure_marker(sockets_root, "Socket_SecurityDoor_BHEE_007B", sec_xf)

	var wb_basis: Basis = Basis.looking_at(Vector3.RIGHT, Vector3.UP)
	_ensure_marker(
		sockets_root,
		"Socket_CircuitWorkbench",
		Transform3D(wb_basis, Vector3(-17.75, -4.50, -8.625))
	)

	var wakeup_basis: Basis = Basis.looking_at(Vector3.LEFT, Vector3.UP)
	_ensure_marker(
		sockets_root,
		"Socket_PlayerWakeup_007B",
		Transform3D(wakeup_basis, Vector3(-13.50, -4.50, -8.625))
	)


# ==============================================================================
# 4. West Entrance Vestibule & Flush Exterior Stoops (Tier >= 1)
# ==============================================================================

static func _add_floor_bridge_slab(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	bridge_name: String,
	min_pt: Vector3,
	max_pt: Vector3,
	floor_mat: Material
) -> void:
	var st_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, floor_mat)
	var vc_floor: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.0)
	var y_top: float = maxf(min_pt.y, max_pt.y)
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(min_pt.x, y_top, min_pt.z),
		Vector3(max_pt.x, y_top, min_pt.z),
		Vector3(max_pt.x, y_top, max_pt.z),
		Vector3(min_pt.x, y_top, max_pt.z),
		Vector3.UP,
		1.0,
		vc_floor
	)
	InteriorKitScript.add_static_aabb_collider(col_root, bridge_name, min_pt, max_pt)


static func _add_custom_ceiling_slab(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	ceil_name: String,
	min_pt: Vector3,
	max_pt: Vector3,
	ceiling_mat: Material
) -> void:
	var st_ceil: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, ceiling_mat)
	var vc_ceil: Color = ArchPrimitivesScript.encode_vcolor(0.94, 0.0, 0.0, 0.0)
	var y_bot: float = minf(min_pt.y, max_pt.y)
	InteriorKitScript.emit_quad_facing(
		st_ceil,
		Vector3(min_pt.x, y_bot, max_pt.z),
		Vector3(max_pt.x, y_bot, max_pt.z),
		Vector3(max_pt.x, y_bot, min_pt.z),
		Vector3(min_pt.x, y_bot, min_pt.z),
		Vector3.DOWN,
		1.0,
		vc_ceil
	)
	InteriorKitScript.add_static_aabb_collider(col_root, ceil_name, min_pt, max_pt)


static func _build_vestibule_and_stoops(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	sockets_root: Node3D
) -> void:
	var mat_terrazzo_gold: StandardMaterial3D = MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	var mat_terrazzo_def: StandardMaterial3D = MaterialLibraryScript.get_terrazzo_floor(&"default")
	var mat_brick: StandardMaterial3D = MaterialLibraryScript.get_brick_indoor_dry(&"default")
	var mat_limestone: StandardMaterial3D = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var mat_limestone_honed: StandardMaterial3D = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var mat_ceil: StandardMaterial3D = MaterialLibraryScript.get_acoustic_ceiling(&"default")
	var mat_metal: StandardMaterial3D = MaterialLibraryScript.get_dark_metal()

	var st_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, mat_terrazzo_def)
	var st_curb: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, mat_limestone)
	var vc_top: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.0)

	# 1. Exterior Stoop Pads + Doorway Bridges (pure +Y floor quads + stone curb fascia)
	# West Engineering Mall stoop: X in [-16.0, -13.0], Z in [-2.6, +2.6], Y in [-0.40, 0.0]
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(-16.00, 0.0, -2.60),
		Vector3(-13.45, 0.0, -2.60),
		Vector3(-13.45, 0.0, 2.60),
		Vector3(-16.00, 0.0, 2.60),
		Vector3.UP,
		1.0,
		vc_top
	)
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(-13.45, 0.0, -1.80),
		Vector3(-13.00, 0.0, -1.80),
		Vector3(-13.00, 0.0, 1.80),
		Vector3(-13.45, 0.0, 1.80),
		Vector3.UP,
		1.0,
		vc_top
	)
	_add_stoop_curb_fascia(
		st_curb,
		Vector3(-16.00, -0.40, -2.60),
		Vector3(-13.00, 0.00, 2.60),
		true,
		false,
		true,
		true
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"West_Stoop_Slab",
		Vector3(-16.00, -0.40, -2.60),
		Vector3(-13.00, 0.00, 2.60)
	)

	# South Courtyard stoop: X in [-2.6, +2.6], Z in [11.0, 13.8], Y in [-0.40, 0.0]
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(-2.60, 0.0, 11.45),
		Vector3(2.60, 0.0, 11.45),
		Vector3(2.60, 0.0, 13.80),
		Vector3(-2.60, 0.0, 13.80),
		Vector3.UP,
		1.0,
		vc_top
	)
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(-1.80, 0.0, 11.00),
		Vector3(1.80, 0.0, 11.00),
		Vector3(1.80, 0.0, 11.45),
		Vector3(-1.80, 0.0, 11.45),
		Vector3.UP,
		1.0,
		vc_top
	)
	_add_stoop_curb_fascia(
		st_curb,
		Vector3(-2.60, -0.40, 11.00),
		Vector3(2.60, 0.00, 13.80),
		true,
		true,
		false,
		true
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"South_Stoop_Slab",
		Vector3(-2.60, -0.40, 11.00),
		Vector3(2.60, 0.00, 13.80)
	)

	# 2. West Entrance Vestibule: X in [-13.0, -9.45], Y in [0.0, 4.10], Z in [-3.2, +3.2]
	var vest_mats: Dictionary = {
		"wall": mat_limestone_honed,
		"west_wall": mat_brick,
		"floor": mat_terrazzo_gold,
		"ceiling": mat_ceil,
		"reveal": mat_limestone,
		"baseboard": mat_metal,
	}
	var vest_openings: Array[Dictionary] = [
		{
			"wall": "west",
			"center": 0.0,
			"width": 3.60,
			"height": 3.40,
			"portal_id": &"Portal_West_EngMall",
		},
	]
	var vest_opts: Dictionary = {
		"wall_thickness": 0.45,
		"slab_thickness": 0.40,
		"omit_faces": ["east"],
		"sockets_parent": sockets_root,
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"West_Vestibule",
		AABB(Vector3(-13.00, 0.00, -3.20), Vector3(3.55, 4.10, 6.40)),
		vest_mats,
		vest_openings,
		vest_opts
	)

	# Flush floor bridge across Atrium west wall inner archway: X in [-9.45, -9.00], Z in [-1.90, +1.90]
	_add_floor_bridge_slab(
		buckets,
		col_root,
		"West_Atrium_Bridge",
		Vector3(-9.45, -0.40, -1.90),
		Vector3(-9.00, 0.00, 1.90),
		mat_terrazzo_gold
	)

	# Warm welcome troffers in West Vestibule ceiling
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-12.60, -2.60, 2.80, 5.20),
		4.10,
		1,
		2,
		Vector2(1.10, 0.56),
		true,
		2.1
	)

	# Brushed-bronze BHEE directory plaque on West Vestibule north wall (visual only)
	var st_bronze: SurfaceTool = buckets.bucket(
		InteriorKitScript.BUCKET_METAL_BRONZE,
		MaterialLibraryScript.get_bronze_gold_metal()
	)
	var st_dark: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_metal)
	InteriorKitScript.add_solid_box(
		st_dark,
		Vector3(-11.22, 1.62, -3.185),
		Vector3(1.56, 0.92, 0.028)
	)
	InteriorKitScript.add_solid_box(
		st_bronze,
		Vector3(-11.22, 1.96, -3.168),
		Vector3(1.42, 0.14, 0.014)
	)
	for row_i: int in range(3):
		var ry: float = 1.72 - float(row_i) * 0.17
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(-11.22, ry, -3.168),
			Vector3(1.36, 0.06, 0.012)
		)


# ==============================================================================
# 5. 3-Story Brick & Concrete Flynn/BHEE Atrium, Walkways & Stairs (Tier >= 1)
# ==============================================================================

static func _build_atrium_and_walkways(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	sockets_root: Node3D,
	include_blevel_cutout: bool
) -> void:
	var mat_brick: StandardMaterial3D = MaterialLibraryScript.get_brick_indoor_dry(&"default")
	var mat_terrazzo_gold: StandardMaterial3D = MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	var mat_terrazzo_walk: StandardMaterial3D = MaterialLibraryScript.get_terrazzo_floor(&"default")
	var mat_terrazzo_dark: StandardMaterial3D = MaterialLibraryScript.get_terrazzo_floor(&"dark")
	var mat_ceil_coffered: StandardMaterial3D = MaterialLibraryScript.get_acoustic_ceiling(&"coffered")
	var mat_ceil_std: StandardMaterial3D = MaterialLibraryScript.get_acoustic_ceiling(&"default")
	var mat_limestone_trim: StandardMaterial3D = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var mat_limestone_honed: StandardMaterial3D = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var mat_limestone_def: StandardMaterial3D = MaterialLibraryScript.get_limestone_indoor_dry(&"default")
	var mat_metal: StandardMaterial3D = MaterialLibraryScript.get_dark_metal()
	var mat_bronze: StandardMaterial3D = MaterialLibraryScript.get_bronze_gold_metal()
	var mat_glass: StandardMaterial3D = MaterialLibraryScript.get_glass_atrium(false)
	var mat_oak: StandardMaterial3D = MaterialLibraryScript.get_oak_wood(&"walnut")

	var skylight_void: Rect2 = Rect2(-3.60, -5.20, 6.40, 10.40)
	var floor_voids: Array[Rect2] = []
	if include_blevel_cutout:
		floor_voids.append(Rect2(5.45, -6.20, 2.80, 11.20))

	var atrium_mats: Dictionary = {
		"wall": mat_brick,
		"floor": mat_terrazzo_gold,
		"ceiling": mat_ceil_coffered,
		"reveal": mat_limestone_trim,
		"baseboard": mat_metal,
	}
	var atrium_openings: Array[Dictionary] = [
		{
			"wall": "west",
			"center": 0.0,
			"width": 3.80,
			"height": 3.50,
			"frame": true,
		},
		{
			"wall": "south",
			"center": 0.0,
			"width": 3.60,
			"height": 3.40,
			"portal_id": &"Portal_South_Courtyard",
		},
	]
	var atrium_opts: Dictionary = {
		"wall_thickness": 0.45,
		"slab_thickness": 0.40,
		"floor_voids": floor_voids,
		"ceiling_voids": [skylight_void],
		"sockets_parent": sockets_root,
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"Atrium_Main",
		AABB(Vector3(-9.00, 0.00, -11.00), Vector3(18.00, 13.50, 22.00)),
		atrium_mats,
		atrium_openings,
		atrium_opts
	)

	# Recessed Coffered Skylight Clerestory Cap at Y in [13.90, 13.96] (strictly <= 14.0m!)
	_add_custom_ceiling_slab(
		buckets,
		col_root,
		"Atrium_Skylight_Cap",
		Vector3(-3.60, 13.90, -5.20),
		Vector3(2.80, 13.96, 5.20),
		mat_ceil_coffered
	)
	var st_metal: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_metal)
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_bronze)
	for beam_z: float in [-2.60, 0.0, 2.60]:
		InteriorKitScript.add_solid_box(
			st_metal,
			Vector3(-0.40, 13.70, beam_z),
			Vector3(6.36, 0.36, 0.14)
		)
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(-0.40, 13.51, beam_z),
			Vector3(6.36, 0.03, 0.16)
		)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		skylight_void,
		13.90,
		3,
		4,
		Vector2(1.40, 1.80),
		false,
		2.3
	)

	# 1F Terrazzo Nave Geometric Medallion Border (pure +Y quads at Y=0.003..0.004, zero -Y faces)
	var st_floor_dark: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, mat_terrazzo_dark)
	var vc_inlay: Color = ArchPrimitivesScript.encode_vcolor(0.97, 0.02, 0.0, 0.0)
	InteriorKitScript.emit_quad_facing(
		st_floor_dark,
		Vector3(-2.10, 0.003, 5.60),
		Vector3(1.30, 0.003, 5.60),
		Vector3(1.30, 0.003, 9.20),
		Vector3(-2.10, 0.003, 9.20),
		Vector3.UP,
		1.0,
		vc_inlay
	)
	InteriorKitScript.emit_quad_facing(
		st_bronze,
		Vector3(-1.90, 0.004, 5.80),
		Vector3(1.10, 0.004, 5.80),
		Vector3(1.10, 0.004, 5.88),
		Vector3(-1.90, 0.004, 5.88),
		Vector3.UP,
		1.0,
		vc_inlay
	)
	InteriorKitScript.emit_quad_facing(
		st_bronze,
		Vector3(-1.90, 0.004, 9.00),
		Vector3(1.10, 0.004, 9.00),
		Vector3(1.10, 0.004, 9.08),
		Vector3(-1.90, 0.004, 9.08),
		Vector3.UP,
		1.0,
		vc_inlay
	)
	InteriorKitScript.emit_quad_facing(
		st_bronze,
		Vector3(-1.90, 0.004, 5.88),
		Vector3(-1.82, 0.004, 5.88),
		Vector3(-1.82, 0.004, 9.00),
		Vector3(-1.90, 0.004, 9.00),
		Vector3.UP,
		1.0,
		vc_inlay
	)
	InteriorKitScript.emit_quad_facing(
		st_bronze,
		Vector3(1.02, 0.004, 5.88),
		Vector3(1.10, 0.004, 5.88),
		Vector3(1.10, 0.004, 9.00),
		Vector3(1.02, 0.004, 9.00),
		Vector3.UP,
		1.0,
		vc_inlay
	)

	# Cantilevered 2F (+4.50m) and 3F (+9.00m) Perimeter Walkways
	var outer_rect: Rect2 = Rect2(-9.00, -11.00, 18.00, 22.00)
	var void_rect: Rect2 = Rect2(-5.40, -7.20, 9.60, 14.40)

	var openings_2f: Array[Dictionary] = [
		{"edge": "north", "center": -3.80, "width": 2.40},
		{"edge": "north", "center": 2.60, "width": 2.40},
	]
	InteriorKitScript.add_atrium_slab_with_void(
		buckets,
		col_root,
		"Atrium_2F_Walkway",
		outer_rect,
		void_rect,
		4.50,
		0.36,
		mat_terrazzo_walk,
		mat_ceil_std,
		openings_2f
	)

	var openings_3f: Array[Dictionary] = [
		{"edge": "south", "center": 2.60, "width": 2.40},
	]
	InteriorKitScript.add_atrium_slab_with_void(
		buckets,
		col_root,
		"Atrium_3F_Walkway",
		outer_rect,
		void_rect,
		9.00,
		0.36,
		mat_terrazzo_walk,
		mat_ceil_std,
		openings_3f
	)

	# Socket_Log_BS02 on 2F North walkway overlooking Atrium
	_ensure_marker(
		sockets_root,
		"Socket_Log_BS02",
		Transform3D(Basis.IDENTITY, Vector3(0.0, 4.50, -9.10))
	)

	# Walkable Atrium Feature Staircases (<= 29.0 deg slope, >= 4.14m headroom)
	# Stair 1F -> 2F: (-3.80, 0.0, 3.20) -> (-3.80, 4.50, -7.20), slope = 23.4 deg
	InteriorKitScript.add_stair_flight(
		buckets,
		col_root,
		"AtriumStair_1F_2F",
		Vector3(-3.80, 0.00, 3.20),
		Vector3.FORWARD,
		2.00,
		4.50,
		10.40,
		mat_limestone_honed,
		mat_metal,
		true
	)

	# Stair 2F -> 3F: (2.60, 4.50, -7.20) -> (2.60, 9.00, 7.20), slope = 17.35 deg
	InteriorKitScript.add_stair_flight(
		buckets,
		col_root,
		"AtriumStair_2F_3F",
		Vector3(2.60, 4.50, -7.20),
		Vector3.BACK,
		2.00,
		4.50,
		14.40,
		mat_limestone_honed,
		mat_metal,
		true
	)

	# Brushed-steel & bronze structural cradle brackets + diagonal knee/outrigger struts (>= 4.20m clear headroom)
	_build_atrium_stair_support_struts(buckets, mat_metal, mat_bronze)

	# 1F Basement Stairwell Cutout Balustrades (Tier 2 ONLY; South entry at Z=+5.00 left 100% open)
	if include_blevel_cutout:
		_add_cutout_balustrade(
			buckets,
			col_root,
			"BLevel_Cutout_Rail_West",
			Vector3(5.39, 0.00, -6.26),
			Vector3(5.39, 0.00, 5.00),
			1.10,
			mat_metal,
			mat_bronze,
			mat_glass
		)
		_add_cutout_balustrade(
			buckets,
			col_root,
			"BLevel_Cutout_Rail_East",
			Vector3(8.31, 0.00, -6.26),
			Vector3(8.31, 0.00, 5.00),
			1.10,
			mat_metal,
			mat_bronze,
			mat_glass
		)
		_add_cutout_balustrade(
			buckets,
			col_root,
			"BLevel_Cutout_Rail_North",
			Vector3(5.39, 0.00, -6.26),
			Vector3(8.31, 0.00, -6.26),
			1.10,
			mat_metal,
			mat_bronze,
			mat_glass
		)

	# Dry Limestone Architectural Pilasters, Belt Courses, Clerestory Niches & Bronze ECE Plaques
	_build_atrium_pilasters_and_plaques(
		buckets,
		mat_limestone_def,
		mat_limestone_trim,
		mat_brick,
		mat_metal,
		mat_bronze,
		mat_glass,
		mat_oak
	)

	# Under-walkway soffit & 3F perimeter LED troffer strips
	for soffit_y: float in [4.14, 8.64, 13.50]:
		var warm_flag: bool = soffit_y < 10.0
		InteriorKitScript.add_ceiling_troffer_grid(
			buckets,
			Rect2(-8.40, -10.40, 16.80, 2.60),
			soffit_y,
			4,
			1,
			Vector2(1.24, 0.52),
			warm_flag,
			2.0
		)
		InteriorKitScript.add_ceiling_troffer_grid(
			buckets,
			Rect2(-8.40, 7.80, 16.80, 2.60),
			soffit_y,
			4,
			1,
			Vector2(1.24, 0.52),
			warm_flag,
			2.0
		)
		InteriorKitScript.add_ceiling_troffer_grid(
			buckets,
			Rect2(-8.40, -6.60, 2.40, 13.20),
			soffit_y,
			1,
			3,
			Vector2(0.52, 1.24),
			warm_flag,
			1.9
		)
		InteriorKitScript.add_ceiling_troffer_grid(
			buckets,
			Rect2(4.80, -6.60, 3.60, 13.20),
			soffit_y,
			1,
			3,
			Vector2(0.56, 1.24),
			warm_flag,
			1.9
		)


static func _add_cutout_balustrade(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_parent: Node3D,
	seg_name: String,
	p_start: Vector3,
	p_end: Vector3,
	rail_height: float,
	mat_metal: Material,
	mat_bronze: Material,
	mat_glass: Material
) -> void:
	var chord: Vector3 = Vector3(p_end.x - p_start.x, 0.0, p_end.z - p_start.z)
	var seg_len: float = chord.length()
	if seg_len <= 0.08:
		return

	var dir: Vector3 = chord / seg_len
	var side_n: Vector3 = dir.cross(Vector3.UP).normalized()
	var seg_basis: Basis = Basis(dir, Vector3.UP, side_n)
	var mid_base: Vector3 = 0.5 * (p_start + p_end)

	if buckets != null:
		var st_metal: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_metal)
		var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_bronze)
		var st_glass: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_glass)

		var shoe_h: float = 0.07
		var top_h: float = 0.05
		var rail_t: float = 0.065

		# Bottom dark-steel base shoe + brushed bronze-gold top handrail
		InteriorKitScript.add_solid_box(
			st_metal,
			mid_base + Vector3(0.0, shoe_h * 0.5, 0.0),
			Vector3(seg_len, shoe_h, rail_t),
			1.0,
			seg_basis,
			0.72,
			0.88
		)
		InteriorKitScript.add_solid_box(
			st_bronze,
			mid_base + Vector3(0.0, rail_height - top_h * 0.5, 0.0),
			Vector3(seg_len, top_h, rail_t + 0.015),
			1.0,
			seg_basis,
			0.90,
			0.99
		)

		# Vertical stanchion posts every ~1.65m
		var bay_count: int = maxi(ceili(seg_len / 1.65), 1)
		var post_w: float = 0.048
		for i: int in range(bay_count + 1):
			var u: float = -0.5 * seg_len + seg_len * (float(i) / float(bay_count))
			u = clampf(u, -0.5 * seg_len + post_w * 0.5, 0.5 * seg_len - post_w * 0.5)
			InteriorKitScript.add_solid_box(
				st_metal,
				mid_base + seg_basis * Vector3(u, (rail_height - top_h) * 0.5, 0.0),
				Vector3(post_w, rail_height - top_h, post_w),
				1.0,
				seg_basis,
				0.76,
				0.94
			)

		# Tempered glass infill panels between posts
		var glass_h: float = maxf(rail_height - shoe_h - top_h - 0.04, 0.20)
		var glass_y: float = shoe_h + 0.02 + glass_h * 0.5
		var bay_len: float = seg_len / float(bay_count)
		if bay_len > post_w + 0.06:
			for b_i: int in range(bay_count):
				var u_c: float = -0.5 * seg_len + (float(b_i) + 0.5) * bay_len
				InteriorKitScript.add_solid_box(
					st_glass,
					mid_base + seg_basis * Vector3(u_c, glass_y, 0.0),
					Vector3(bay_len - post_w - 0.03, glass_h, 0.018),
					1.0,
					seg_basis,
					0.92,
					0.99
				)

	InteriorKitScript.add_static_box_collider(
		col_parent,
		seg_name,
		mid_base + Vector3(0.0, rail_height * 0.5, 0.0),
		Vector3(seg_len, rail_height, 0.09),
		seg_basis
	)


static func _add_sloped_metal_strut(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	width_x: float,
	depth_y: float,
	up_hint: Vector3 = Vector3.UP
) -> void:
	var delta: Vector3 = p1 - p0
	var span_len: float = delta.length()
	if st == null or span_len <= 0.005:
		return
	var z_axis: Vector3 = delta / span_len
	var x_axis: Vector3 = up_hint.cross(z_axis)
	if x_axis.length_squared() <= 1e-6:
		x_axis = Vector3.RIGHT.cross(z_axis)
	x_axis = x_axis.normalized()
	var y_axis: Vector3 = z_axis.cross(x_axis).normalized()
	var strut_basis: Basis = Basis(x_axis, y_axis, z_axis)
	InteriorKitScript.add_solid_box(
		st,
		0.5 * (p0 + p1),
		Vector3(width_x, depth_y, span_len),
		1.0,
		strut_basis,
		0.76,
		0.95
	)


static func _build_atrium_stair_support_struts(
	buckets: InteriorKitScript.SurfaceBucketSet,
	mat_metal: Material,
	mat_bronze: Material
) -> void:
	if buckets == null:
		return
	var st_metal: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_metal)
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_bronze)

	# 1. AtriumStair_2F_3F North Anchor Brackets at 2F North Slab Fascia (Z = -7.20, Y >= 4.20m)
	InteriorKitScript.add_solid_box(
		st_metal,
		Vector3(2.60, 4.28, -7.14),
		Vector3(2.12, 0.14, 0.12)
	)
	for sx_n: float in [1.625, 3.575]:
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(sx_n, 4.32, -7.17),
			Vector3(0.14, 0.24, 0.06)
		)
		_add_sloped_metal_strut(
			st_metal,
			Vector3(sx_n, 4.25, -7.14),
			Vector3(sx_n, 4.86, -5.40),
			0.065,
			0.10
		)

	# 2. AtriumStair_2F_3F South Anchor Brackets at 3F South Slab Fascia (Z = +7.20, Y >= 8.20m)
	InteriorKitScript.add_solid_box(
		st_metal,
		Vector3(2.60, 8.76, 7.14),
		Vector3(2.12, 0.14, 0.12)
	)
	for sx_s: float in [1.625, 3.575]:
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(sx_s, 8.80, 7.17),
			Vector3(0.14, 0.24, 0.06)
		)
		_add_sloped_metal_strut(
			st_metal,
			Vector3(sx_s, 8.72, 7.14),
			Vector3(sx_s, 8.24, 5.40),
			0.065,
			0.10
		)

	# 3. Under-stair transverse steel spreader beams & East walkway slab outrigger struts (Y >= 4.21m)
	var spreader_specs: Array[Vector3] = [
		Vector3(-3.60, 5.38, 4.32),
		Vector3(0.00, 6.50, 4.32),
		Vector3(3.60, 7.62, 8.80),
	]
	for sp: Vector3 in spreader_specs:
		var z_sp: float = sp.x
		var y_str: float = sp.y
		var y_fascia: float = sp.z
		InteriorKitScript.add_solid_box(
			st_metal,
			Vector3(2.60, y_str, z_sp),
			Vector3(1.98, 0.09, 0.10)
		)
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(4.175, y_fascia, z_sp),
			Vector3(0.05, 0.22, 0.16)
		)
		_add_sloped_metal_strut(
			st_metal,
			Vector3(4.17, y_fascia, z_sp),
			Vector3(3.575, y_str, z_sp),
			0.065,
			0.09,
			Vector3.FORWARD
		)

	# 4. Matching top-landing steel cradle on 2F North Slab Fascia for AtriumStair_1F_2F (Y >= 4.20m)
	InteriorKitScript.add_solid_box(
		st_metal,
		Vector3(-3.80, 4.28, -7.14),
		Vector3(2.12, 0.14, 0.12)
	)
	for sx_1f: float in [-4.775, -2.825]:
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(sx_1f, 4.32, -7.17),
			Vector3(0.14, 0.24, 0.06)
		)


static func _build_atrium_pilasters_and_plaques(
	buckets: InteriorKitScript.SurfaceBucketSet,
	mat_limestone_def: Material,
	mat_limestone_trim: Material,
	mat_brick: Material,
	mat_metal: Material,
	mat_bronze: Material,
	mat_glass: Material,
	mat_oak: Material
) -> void:
	var st_stone: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, mat_limestone_def)
	var st_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, mat_limestone_trim)
	var st_brick: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_BRICK, mat_brick)
	var st_metal: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_metal)
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_bronze)
	var st_glass: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_glass)
	var st_wood: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, mat_oak)

	# 1. Dry indoor limestone vertical pilasters & brick pier reliefs (<= 0.08m relief, visual only)
	var north_south_pilaster_x: Array[float] = [-6.40, -3.00, 3.00, 6.40]
	for px: float in north_south_pilaster_x:
		# North wall pilasters (Z in [-11.00, -10.92])
		InteriorKitScript.add_solid_aabb(
			st_stone,
			Vector3(px - 0.24, 0.00, -11.00),
			Vector3(px + 0.24, 13.50, -10.92)
		)
		# South wall pilasters (Z in [10.92, 11.00], clear of South portal [-1.90, +1.90])
		InteriorKitScript.add_solid_aabb(
			st_stone,
			Vector3(px - 0.24, 0.00, 10.92),
			Vector3(px + 0.24, 13.50, 11.00)
		)

	var east_west_pilaster_z: Array[float] = [-8.20, -4.40, 4.40, 8.20]
	for pz: float in east_west_pilaster_z:
		# West wall pilasters (X in [-9.00, -8.92], clear of West archway [-2.00, +2.00])
		InteriorKitScript.add_solid_aabb(
			st_stone,
			Vector3(-9.00, 0.00, pz - 0.24),
			Vector3(-8.92, 13.50, pz + 0.24)
		)
		# East wall pilasters (X in [8.92, 9.00])
		InteriorKitScript.add_solid_aabb(
			st_stone,
			Vector3(8.92, 0.00, pz - 0.24),
			Vector3(9.00, 13.50, pz + 0.24)
		)

	# Horizontal limestone spandrel belt-courses at 2Fslab (4.14..4.50) and 3Fslab (8.64..9.00)
	for slab_y: float in [4.32, 8.82]:
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(-9.00, slab_y - 0.18, -11.00),
			Vector3(9.00, slab_y + 0.18, -10.95)
		)
		InteriorKitScript.add_solid_aabb(
			st_trim,
			Vector3(-9.00, slab_y - 0.18, 10.95),
			Vector3(9.00, slab_y + 0.18, 11.00)
		)

	# 2. High-bay 3F Clerestory Window Niches (Y in [10.15, 12.65], strictly inside Atrium bounds!)
	var clerestory_bays_x: Array[float] = [-4.70, 0.00, 4.70]
	for cx: float in clerestory_bays_x:
		for side_z: float in [-1.0, 1.0]:
			var z_wall: float = side_z * 10.96
			var z_glass: float = side_z * 10.94
			InteriorKitScript.add_solid_box(
				st_trim,
				Vector3(cx, 11.40, z_wall),
				Vector3(2.36, 2.52, 0.07)
			)
			InteriorKitScript.add_solid_box(
				st_metal,
				Vector3(cx, 11.40, z_glass),
				Vector3(2.14, 2.30, 0.05)
			)
			InteriorKitScript.add_solid_box(
				st_glass,
				Vector3(cx, 11.40, z_glass - side_z * 0.015),
				Vector3(2.02, 2.18, 0.024)
			)
			InteriorKitScript.add_solid_box(
				st_metal,
				Vector3(cx, 11.40, z_glass - side_z * 0.022),
				Vector3(0.05, 2.22, 0.03)
			)

	# 3. Bronze ECE Heritage Donor & Patent Plaques on 1F & 2F Brick Piers (0.03m relief, visual only)
	var plaque_heights: Array[float] = [1.62, 6.12]
	var plaque_x_coords: Array[float] = [-4.70, 0.00, 4.70]
	for py: float in plaque_heights:
		for px: float in plaque_x_coords:
			# North wall ECE patent plaques
			InteriorKitScript.add_solid_box(
				st_brick,
				Vector3(px, py, -10.985),
				Vector3(1.52, 1.06, 0.028)
			)
			InteriorKitScript.add_solid_box(
				st_wood,
				Vector3(px, py, -10.972),
				Vector3(1.36, 0.90, 0.022)
			)
			InteriorKitScript.add_solid_box(
				st_metal,
				Vector3(px, py, -10.958),
				Vector3(1.24, 0.78, 0.016)
			)
			InteriorKitScript.add_solid_box(
				st_bronze,
				Vector3(px, py + 0.24, -10.946),
				Vector3(1.10, 0.14, 0.012)
			)
			InteriorKitScript.add_solid_box(
				st_bronze,
				Vector3(px - 0.28, py - 0.10, -10.946),
				Vector3(0.46, 0.36, 0.010)
			)
			InteriorKitScript.add_solid_box(
				st_bronze,
				Vector3(px + 0.28, py - 0.10, -10.946),
				Vector3(0.46, 0.36, 0.010)
			)

	# East wall 1F & 2F donor recognition plaques at Z = ±6.30
	for py_e: float in [1.62, 6.12]:
		for pz_e: float in [-6.30, 6.30]:
			InteriorKitScript.add_solid_box(
				st_metal,
				Vector3(8.982, py_e, pz_e),
				Vector3(0.028, 0.88, 1.48)
			)
			InteriorKitScript.add_solid_box(
				st_bronze,
				Vector3(8.966, py_e + 0.22, pz_e),
				Vector3(0.014, 0.15, 1.32)
			)
			for bar_i: int in range(3):
				var by_e: float = py_e - 0.02 - float(bar_i) * 0.14
				InteriorKitScript.add_solid_box(
					st_bronze,
					Vector3(8.966, by_e, pz_e),
					Vector3(0.012, 0.06, 1.26)
				)


# ==============================================================================
# 6. B-Level Complex (`Y = -4.50m`, Tier >= 2): Stairwell, Corridor, ECE 005 & 007B
# ==============================================================================

static func _build_blevel_complex(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	sockets_root: Node3D
) -> void:
	var mat_brick_glazed: StandardMaterial3D = MaterialLibraryScript.get_brick_indoor_dry(&"glazed")
	var mat_plaster_sage: StandardMaterial3D = MaterialLibraryScript.get_plaster_wall(&"sage_ece")
	var mat_plaster_cream: StandardMaterial3D = MaterialLibraryScript.get_plaster_wall(&"warm_cream")
	var mat_plaster_board: StandardMaterial3D = MaterialLibraryScript.get_plaster_wall(&"default")
	var mat_terrazzo_dark: StandardMaterial3D = MaterialLibraryScript.get_terrazzo_floor(&"dark")
	var mat_epoxy: StandardMaterial3D = MaterialLibraryScript.get_epoxy_shop_floor(&"default")
	var mat_ceil: StandardMaterial3D = MaterialLibraryScript.get_acoustic_ceiling(&"default")
	var mat_limestone_trim: StandardMaterial3D = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var mat_limestone_honed: StandardMaterial3D = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var mat_copper: StandardMaterial3D = MaterialLibraryScript.get_copper_faraday_mesh()
	var mat_metal: StandardMaterial3D = MaterialLibraryScript.get_dark_metal()
	var mat_bronze: StandardMaterial3D = MaterialLibraryScript.get_bronze_gold_metal()
	var mat_oak: StandardMaterial3D = MaterialLibraryScript.get_oak_wood(&"default")
	var mat_walnut: StandardMaterial3D = MaterialLibraryScript.get_oak_wood(&"walnut")
	var mat_glass: StandardMaterial3D = MaterialLibraryScript.get_glass_atrium(false)

	# --------------------------------------------------------------------------
	# A. Basement Stairwell Shaft & Ramp (`BLevel_Stairwell`)
	#    Walls span Y in [-4.50, -0.40] so they meet the 1F slab bottom (-0.40)
	#    with 0.00mm overlap and zero Z-fighting against 1F terrazzo & void fascia!
	# --------------------------------------------------------------------------
	var stair_mats: Dictionary = {
		"wall": mat_brick_glazed,
		"floor": mat_terrazzo_dark,
		"ceiling": mat_ceil,
		"reveal": mat_limestone_trim,
		"baseboard": mat_metal,
	}
	var stair_opts: Dictionary = {
		"wall_thickness": 0.45,
		"slab_thickness": 0.40,
		"omit_faces": ["ceiling", "north"],
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"BLevel_Stairwell",
		AABB(Vector3(5.45, -4.50, -6.20), Vector3(2.80, 4.10, 11.20)),
		stair_mats,
		[],
		stair_opts
	)

	# Header closure beam above BLevel_Corridor south wall (-0.70..-0.40) at stairwell north face
	var st_stone_hdr: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, mat_limestone_trim)
	InteriorKitScript.add_solid_aabb(
		st_stone_hdr,
		Vector3(5.00, -0.70, -6.65),
		Vector3(8.70, -0.40, -6.20)
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"BLevel_Stairwell_NorthHeader",
		Vector3(5.00, -0.70, -6.65),
		Vector3(8.70, -0.40, -6.20)
	)

	# Walkable Basement Stair Flight: (6.85, -4.50, -3.60) -> (6.85, 0.00, 5.00), slope = 27.62 deg <= 29 deg
	InteriorKitScript.add_stair_flight(
		buckets,
		col_root,
		"BasementStair_B_1F",
		Vector3(6.85, -4.50, -3.60),
		Vector3.BACK,
		2.76,
		4.50,
		8.60,
		mat_limestone_honed,
		mat_metal,
		true
	)

	# --------------------------------------------------------------------------
	# B. B-Level ECE 001–019 Glazed-Block Corridor (`Y = -4.50m`)
	#    X in [-9.00, +9.00], Z in [-10.60, -6.65], Y in [-4.50, -0.70]
	#    Floor [-4.90, -4.50] (0.40m), Ceiling [-0.70, -0.40] (0.30m -> 0.00m overlap with 1F!)
	# --------------------------------------------------------------------------
	var corr_mats: Dictionary = {
		"wall": mat_brick_glazed,
		"north_wall": mat_plaster_sage,
		"floor": mat_terrazzo_dark,
		"ceiling": mat_ceil,
		"reveal": mat_limestone_trim,
		"baseboard": mat_metal,
	}
	var corr_openings: Array[Dictionary] = [
		{
			"wall": "south",
			"center": 6.85,
			"width": 2.80,
			"height": 3.40,
			"frame": true,
		},
		{
			"wall": "south",
			"center": 0.50,
			"width": 3.00,
			"height": 3.20,
			"frame": true,
		},
		{
			"wall": "south",
			"center": -2.60,
			"sill_y": 1.05,
			"width": 2.20,
			"height": 1.50,
			"frame": true,
		},
		{
			"wall": "west",
			"center": -8.625,
			"width": 3.40,
			"height": 3.40,
			"for_boilerkey_door": true,
			"portal_id": SECURITY_DOOR_ID,
		},
	]
	var corr_opts: Dictionary = {
		"wall_thickness": 0.45,
		"slab_thickness": 0.40,
		"omit_faces": ["ceiling"],
		"sockets_parent": sockets_root,
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"BLevel_Corridor",
		AABB(Vector3(-9.00, -4.50, -10.60), Vector3(18.00, 3.80, 3.95)),
		corr_mats,
		corr_openings,
		corr_opts
	)
	_add_custom_ceiling_slab(
		buckets,
		col_root,
		"BLevel_Corridor_Ceiling",
		Vector3(-9.00, -0.70, -10.60),
		Vector3(9.00, -0.40, -6.65),
		mat_ceil
	)

	# Doorway floor bridges across BLevel_Corridor walls (flush Y = -4.50m, zero capsule dip!)
	_add_floor_bridge_slab(
		buckets,
		col_root,
		"BLevel_Stairwell_Bridge",
		Vector3(5.45, -4.90, -6.65),
		Vector3(8.25, -4.50, -6.20),
		mat_terrazzo_dark
	)
	_add_floor_bridge_slab(
		buckets,
		col_root,
		"BLevel_ECE005_Bridge",
		Vector3(-1.00, -4.90, -6.65),
		Vector3(2.00, -4.50, -6.20),
		mat_terrazzo_dark
	)
	_add_floor_bridge_slab(
		buckets,
		col_root,
		"BLevel_ECE007B_Bridge",
		Vector3(-9.45, -4.90, -10.35),
		Vector3(-9.00, -4.50, -6.90),
		mat_terrazzo_dark
	)

	# Glazed observation window pane + solid blocker between BLevel_Corridor and ECE 005
	var st_glass: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_glass)
	var st_metal: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_metal)
	InteriorKitScript.add_solid_box(
		st_glass,
		Vector3(-2.60, -2.70, -6.425),
		Vector3(2.16, 1.46, 0.032)
	)
	InteriorKitScript.add_solid_box(
		st_metal,
		Vector3(-2.60, -2.70, -6.425),
		Vector3(0.045, 1.48, 0.09)
	)
	InteriorKitScript.add_static_box_collider(
		col_root,
		"BLevel_ECE005_WindowCol",
		Vector3(-2.60, -2.70, -6.425),
		Vector3(2.20, 1.50, 0.14)
	)

	# Overhead Old Gold cable trays, glazed brick wainscoting & ECE 001–019 framed lab doors
	_build_blevel_corridor_details(
		buckets,
		mat_brick_glazed,
		mat_metal,
		mat_bronze,
		mat_walnut,
		mat_glass,
		mat_plaster_cream
	)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-8.20, -10.20, 16.40, 3.15),
		-0.70,
		6,
		1,
		Vector2(1.18, 0.56),
		false,
		2.1
	)

	# --------------------------------------------------------------------------
	# C. Open Side Electronics Teaching Lab (`ECE 005`, Y = -4.50m)
	#    X in [-4.20, +4.50], Z in [-6.20, +0.80], Y in [-4.50, -0.70]
	#    East outer wall x1+0.45 = +4.95 < +5.00 stairwell west outer wall -> 0.05m clean gap!
	# --------------------------------------------------------------------------
	var ece005_mats: Dictionary = {
		"wall": mat_plaster_sage,
		"floor": mat_epoxy,
		"ceiling": mat_ceil,
		"reveal": mat_limestone_trim,
		"baseboard": mat_metal,
	}
	var ece005_opts: Dictionary = {
		"wall_thickness": 0.45,
		"slab_thickness": 0.40,
		"omit_faces": ["north", "ceiling"],
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"ECE005_Lab",
		AABB(Vector3(-4.20, -4.50, -6.20), Vector3(8.70, 3.80, 7.00)),
		ece005_mats,
		[],
		ece005_opts
	)
	_add_custom_ceiling_slab(
		buckets,
		col_root,
		"ECE005_Lab_Ceiling",
		Vector3(-4.20, -0.70, -6.20),
		Vector3(4.50, -0.40, 0.80),
		mat_ceil
	)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-3.70, -5.60, 7.70, 5.80),
		-0.70,
		3,
		2,
		Vector2(1.18, 0.58),
		false,
		2.2
	)
	_build_ece005_teaching_details(buckets, mat_plaster_board, mat_metal, mat_bronze, mat_oak)

	# --------------------------------------------------------------------------
	# D. Dry Indoor `ECE 007B` Copper-Mesh Faraday Lab (`Y = -4.50m`)
	#    X in [-18.50, -9.45], Z in [-13.625, -3.625], Y in [-4.50, -0.70]
	#    Outer min_x = -18.95 >= -19.0, min_z = -14.075 >= -14.2, min_y = -4.90 >= -4.9!
	# --------------------------------------------------------------------------
	var faraday_mats: Dictionary = {
		"wall": mat_copper,
		"floor": mat_epoxy,
		"ceiling": mat_copper,
		"reveal": mat_limestone_trim,
		"baseboard": mat_bronze,
	}
	var faraday_opts: Dictionary = {
		"wall_thickness": 0.45,
		"slab_thickness": 0.40,
		"omit_faces": ["east", "ceiling"],
	}
	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"ECE007B_FaradayLab",
		AABB(Vector3(-18.50, -4.50, -13.625), Vector3(9.05, 3.80, 10.00)),
		faraday_mats,
		[],
		faraday_opts
	)
	_add_custom_ceiling_slab(
		buckets,
		col_root,
		"ECE007B_Faraday_Ceiling",
		Vector3(-18.50, -0.70, -13.625),
		Vector3(-9.45, -0.40, -3.625),
		mat_copper
	)

	# Close the two East copper-mesh wall wings beyond BLevel_Corridor's north/south outer walls
	# ([-13.625, -11.05] and [-6.20, -3.625]) with 0.00mm overlap against BLevel_Corridor!
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"ECE007B_EastWing_North",
		&"z",
		-9.225,
		-13.625,
		-11.05,
		-4.50,
		3.80,
		mat_copper,
		[],
		0.45
	)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"ECE007B_EastWing_South",
		&"z",
		-9.225,
		-6.20,
		-3.625,
		-4.50,
		3.80,
		mat_copper,
		[],
		0.45
	)

	# Copper Faraday inner liner panels over shared corridor masonry piers on X = -9.45
	var st_copper: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_copper)
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(-9.462, -4.50, -11.05),
		Vector3(-9.450, -0.70, -10.43)
	)
	InteriorKitScript.add_solid_aabb(
		st_copper,
		Vector3(-9.462, -4.50, -6.82),
		Vector3(-9.450, -0.70, -6.20)
	)

	# Bronze copper grounding straps + Maxwell's Equations whiteboard + RF-shielded LED troffers
	_build_faraday_lab_details(buckets, mat_plaster_board, mat_metal, mat_bronze, mat_oak)
	InteriorKitScript.add_ceiling_troffer_grid(
		buckets,
		Rect2(-17.90, -12.80, 7.80, 8.35),
		-0.70,
		3,
		3,
		Vector2(1.16, 0.54),
		false,
		2.1
	)


static func _build_blevel_corridor_details(
	buckets: InteriorKitScript.SurfaceBucketSet,
	mat_brick_glazed: Material,
	mat_metal: Material,
	mat_bronze: Material,
	mat_walnut: Material,
	mat_glass: Material,
	mat_plaster_cream: Material
) -> void:
	var st_glazed: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_BRICK, mat_brick_glazed)
	var st_metal: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_metal)
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_bronze)
	var st_wood: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, mat_walnut)
	var st_glass: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_glass)
	var st_cream: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_PLASTER, mat_plaster_cream)
	var mat_fiber_cyan: StandardMaterial3D = MaterialLibraryScript.get_emissive_accent(
		Color(0.16, 0.88, 0.98),
		1.6
	)
	var st_fiber: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_fiber_cyan)

	# 1. Glazed-brick lower wainscoting + bronze chair-rail along North corridor wall (0.018m proud)
	InteriorKitScript.add_solid_aabb(
		st_glazed,
		Vector3(-8.95, -4.38, -10.60),
		Vector3(8.95, -3.22, -10.582)
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(-8.95, -3.22, -10.60),
		Vector3(8.95, -3.17, -10.576)
	)

	# 2. Overhead Purdue Old Gold Anodized Fiber-Optic Cable Trays & Conduit Busbars
	#    Lowest point Y = -1.06m > -1.20m -> 3.44m clear corridor headroom (>= 3.30m)!
	for tray_z: float in [-9.45, -7.80]:
		# Left/right Old Gold anodized tray side channels
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(-8.60, -1.05, tray_z - 0.21),
			Vector3(8.60, -0.95, tray_z - 0.175)
		)
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(-8.60, -1.05, tray_z + 0.175),
			Vector3(8.60, -0.95, tray_z + 0.21)
		)
		# Dark steel tray bed & glowing fiber-optic trunk bundle
		InteriorKitScript.add_solid_aabb(
			st_metal,
			Vector3(-8.60, -1.055, tray_z - 0.175),
			Vector3(8.60, -1.030, tray_z + 0.175)
		)
		InteriorKitScript.add_solid_aabb(
			st_fiber,
			Vector3(-8.55, -1.028, tray_z - 0.045),
			Vector3(8.55, -1.008, tray_z + 0.045)
		)
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(-8.55, -1.028, tray_z + 0.075),
			Vector3(8.55, -1.004, tray_z + 0.115)
		)

		# Vertical steel trapeze hangers every 2.40m up to ceiling (-0.70m)
		for h_idx: int in range(8):
			var hx: float = -8.40 + float(h_idx) * 2.40
			InteriorKitScript.add_solid_aabb(
				st_metal,
				Vector3(hx - 0.02, -1.06, tray_z - 0.24),
				Vector3(hx + 0.02, -1.03, tray_z + 0.24)
			)
			for side_s: float in [-0.22, 0.22]:
				InteriorKitScript.add_solid_aabb(
					st_metal,
					Vector3(hx - 0.015, -1.05, tray_z + side_s - 0.015),
					Vector3(hx + 0.015, -0.70, tray_z + side_s + 0.015)
				)

	# 3. Framed ECE Lab Doorways & Brushed-Bronze Room Plaques (ECE 001..019, <= 0.036m projection)
	var north_door_xs: Array[float] = [-7.20, -4.40, -1.60, 1.40, 4.40, 7.30]
	for dx: float in north_door_xs:
		# Recessed steel door frame + walnut lab door leaf + narrow vision lite on Z = -10.60
		InteriorKitScript.add_solid_box(
			st_metal,
			Vector3(dx, -3.32, -10.582),
			Vector3(1.16, 2.36, 0.036)
		)
		InteriorKitScript.add_solid_box(
			st_wood,
			Vector3(dx, -3.35, -10.576),
			Vector3(1.02, 2.28, 0.024)
		)
		InteriorKitScript.add_solid_box(
			st_glass,
			Vector3(dx + 0.24, -2.95, -10.562),
			Vector3(0.22, 0.92, 0.012)
		)
		# Brushed-bronze ECE room number plaque beside jamb
		InteriorKitScript.add_solid_box(
			st_metal,
			Vector3(dx + 0.78, -2.92, -10.576),
			Vector3(0.28, 0.18, 0.018)
		)
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(dx + 0.78, -2.92, -10.564),
			Vector3(0.24, 0.13, 0.010)
		)
		InteriorKitScript.add_solid_box(
			st_cream,
			Vector3(dx + 0.78, -2.96, -10.558),
			Vector3(0.18, 0.03, 0.006)
		)

	# South wall bronze room plaques for ECE 005 (`X = 2.36`) and ECE 007B (`X = -8.99` west pier)
	InteriorKitScript.add_solid_box(
		st_metal,
		Vector3(2.36, -2.92, -6.666),
		Vector3(0.36, 0.22, 0.022)
	)
	InteriorKitScript.add_solid_box(
		st_bronze,
		Vector3(2.36, -2.92, -6.678),
		Vector3(0.31, 0.16, 0.012)
	)
	InteriorKitScript.add_solid_box(
		st_metal,
		Vector3(-8.99, -2.88, -6.78),
		Vector3(0.022, 0.22, 0.36)
	)
	InteriorKitScript.add_solid_box(
		st_bronze,
		Vector3(-8.978, -2.88, -6.78),
		Vector3(0.012, 0.16, 0.31)
	)


static func _build_ece005_teaching_details(
	buckets: InteriorKitScript.SurfaceBucketSet,
	mat_board: Material,
	mat_metal: Material,
	mat_bronze: Material,
	mat_oak: Material
) -> void:
	var st_board: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_PLASTER, mat_board)
	var st_metal: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_metal)
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_bronze)
	var st_wood: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, mat_oak)

	# ECE 20007 Teaching Whiteboard on South wall between corridor door axis & server racks
	InteriorKitScript.add_solid_box(
		st_metal,
		Vector3(-2.60, -2.65, 0.782),
		Vector3(2.24, 1.18, 0.028)
	)
	InteriorKitScript.add_solid_box(
		st_board,
		Vector3(-2.60, -2.65, 0.768),
		Vector3(2.12, 1.06, 0.016)
	)
	InteriorKitScript.add_solid_box(
		st_wood,
		Vector3(-2.60, -3.22, 0.745),
		Vector3(2.16, 0.036, 0.058)
	)
	InteriorKitScript.add_solid_box(
		st_bronze,
		Vector3(-2.60, -2.35, 0.756),
		Vector3(1.65, 0.026, 0.008)
	)


static func _build_faraday_lab_details(
	buckets: InteriorKitScript.SurfaceBucketSet,
	mat_board: Material,
	mat_metal: Material,
	mat_bronze: Material,
	mat_oak: Material
) -> void:
	var st_board: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_PLASTER, mat_board)
	var st_metal: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_metal)
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_bronze)
	var st_wood: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, mat_oak)

	var mat_gold_diag: StandardMaterial3D = MaterialLibraryScript.get_emissive_accent(
		Color(0.95, 0.74, 0.24),
		1.2
	)
	var mat_cyan_diag: StandardMaterial3D = MaterialLibraryScript.get_emissive_accent(
		Color(0.16, 0.86, 0.96),
		1.2
	)
	var mat_crimson_diag: StandardMaterial3D = MaterialLibraryScript.get_emissive_accent(
		Color(0.92, 0.24, 0.28),
		1.2
	)
	var st_gold_diag: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_gold_diag)
	var st_cyan_diag: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_cyan_diag)
	var st_crim_diag: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_crimson_diag)

	# 1. Perimeter Horizontal RF Bonding Busbars (Y = -3.40m and Y = -0.76m, 0.022m proud of copper)
	for bus_y: float in [-3.40, -0.76]:
		# North & South copper wall bonding bars
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(-18.48, bus_y - 0.032, -13.625),
			Vector3(-9.47, bus_y + 0.032, -13.603)
		)
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(-18.48, bus_y - 0.032, -3.647),
			Vector3(-9.47, bus_y + 0.032, -3.625)
		)
		# West copper wall bonding bar
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(-18.50, bus_y - 0.032, -13.60),
			Vector3(-18.478, bus_y + 0.032, -3.65)
		)
		# East wings bonding bars (clear of SecurityDoor_BHEE_007B pocket [-10.43, -6.82])
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(-9.472, bus_y - 0.032, -13.60),
			Vector3(-9.450, bus_y + 0.032, -10.46)
		)
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(-9.472, bus_y - 0.032, -6.79),
			Vector3(-9.450, bus_y + 0.032, -3.65)
		)

	# Vertical braided-copper grounding straps every ~2.4m around Faraday Lab perimeter
	var strap_xs: Array[float] = [-17.40, -15.00, -12.60, -10.20]
	for sx: float in strap_xs:
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(sx - 0.028, -4.50, -13.625),
			Vector3(sx + 0.028, -0.70, -13.605)
		)
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(sx - 0.028, -4.50, -3.645),
			Vector3(sx + 0.028, -0.70, -3.625)
		)
	var strap_zs: Array[float] = [-12.425, -10.025, -7.225, -4.825]
	for sz: float in strap_zs:
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(-18.50, -4.50, sz - 0.028),
			Vector3(-18.48, -0.70, sz + 0.028)
		)

	# 2. Maxwell's Equations Whiteboard on North Copper Wall at (-14.0, -2.55, -13.59)
	var wb_x: float = -14.00
	var wb_y: float = -2.55
	var wb_z: float = -13.59
	var wb_w: float = 3.20
	var wb_h: float = 1.35

	# Anodized dark-steel frame + porcelain whiteboard panel
	InteriorKitScript.add_solid_box(
		st_metal,
		Vector3(wb_x, wb_y, wb_z - 0.012),
		Vector3(wb_w + 0.08, wb_h + 0.08, 0.032)
	)
	InteriorKitScript.add_solid_box(
		st_board,
		Vector3(wb_x, wb_y, wb_z),
		Vector3(wb_w, wb_h, 0.018)
	)

	# Oak bottom marker tray + colored dry-erase markers
	var tray_y: float = wb_y - wb_h * 0.5 - 0.025
	InteriorKitScript.add_solid_box(
		st_wood,
		Vector3(wb_x, tray_y, wb_z + 0.032),
		Vector3(wb_w + 0.04, 0.036, 0.068)
	)
	InteriorKitScript.add_solid_box(
		st_gold_diag,
		Vector3(wb_x - 0.42, tray_y + 0.026, wb_z + 0.036),
		Vector3(0.14, 0.016, 0.016)
	)
	InteriorKitScript.add_solid_box(
		st_cyan_diag,
		Vector3(wb_x - 0.22, tray_y + 0.026, wb_z + 0.036),
		Vector3(0.14, 0.016, 0.016)
	)
	InteriorKitScript.add_solid_box(
		st_crim_diag,
		Vector3(wb_x - 0.02, tray_y + 0.026, wb_z + 0.036),
		Vector3(0.14, 0.016, 0.016)
	)

	# Left column: 4 Maxwell Differential Equations bars (∇·E, ∇·B, ∇×E, ∇×B)
	var ink_z: float = wb_z + 0.012
	InteriorKitScript.add_solid_box(
		st_metal,
		Vector3(wb_x - 0.78, wb_y + 0.50, ink_z),
		Vector3(1.26, 0.032, 0.006)
	)
	for eq_i: int in range(4):
		var ey: float = wb_y + 0.30 - float(eq_i) * 0.24
		var eq_st: SurfaceTool = st_gold_diag if (eq_i % 2) == 0 else st_cyan_diag
		# Nabla operator glyph + equation body + RHS term
		InteriorKitScript.add_solid_box(
			eq_st,
			Vector3(wb_x - 1.32, ey, ink_z),
			Vector3(0.12, 0.085, 0.006)
		)
		InteriorKitScript.add_solid_box(
			st_metal,
			Vector3(wb_x - 0.88, ey, ink_z),
			Vector3(0.62, 0.026, 0.006)
		)
		InteriorKitScript.add_solid_box(
			st_crim_diag if eq_i >= 2 else eq_st,
			Vector3(wb_x - 0.36, ey, ink_z),
			Vector3(0.28, 0.034, 0.006)
		)

	# Right column: Orthogonal Transverse EM Wave Propagation Vector Diagram (E x B -> k)
	var diag_cx: float = wb_x + 0.72
	var diag_cy: float = wb_y - 0.02
	# Propagation axis k (+X)
	InteriorKitScript.add_solid_box(
		st_metal,
		Vector3(diag_cx, diag_cy, ink_z),
		Vector3(1.36, 0.022, 0.006)
	)
	# Vertical E-field axis (+Y)
	InteriorKitScript.add_solid_box(
		st_gold_diag,
		Vector3(diag_cx - 0.56, diag_cy, ink_z),
		Vector3(0.024, 0.92, 0.006)
	)
	# Oblique B-field axis
	var b_axis_basis: Basis = Basis.IDENTITY.rotated(Vector3.BACK, deg_to_rad(-32.0))
	InteriorKitScript.add_solid_box(
		st_cyan_diag,
		Vector3(diag_cx - 0.56, diag_cy, ink_z),
		Vector3(0.76, 0.022, 0.006),
		1.0,
		b_axis_basis
	)
	# Sampled E-field (Gold vertical) and B-field (Cyan oblique) wave vectors along propagation axis
	for w_i: int in range(9):
		var wx: float = diag_cx - 0.44 + float(w_i) * 0.13
		var phase: float = float(w_i) * (PI * 0.38)
		var amp: float = sin(phase)
		var abs_e: float = absf(amp) * 0.38
		if abs_e > 0.025:
			InteriorKitScript.add_solid_box(
				st_gold_diag,
				Vector3(wx, diag_cy + amp * 0.19, ink_z),
				Vector3(0.022, abs_e, 0.006)
			)
			InteriorKitScript.add_solid_box(
				st_cyan_diag,
				Vector3(wx + amp * 0.09, diag_cy - amp * 0.06, ink_z),
				Vector3(abs_e * 0.72, 0.020, 0.006),
				1.0,
				b_axis_basis
			)
	# Faraday Cage Shielding Attenuation curve highlight in Crimson at bottom-right
	InteriorKitScript.add_solid_box(
		st_crim_diag,
		Vector3(diag_cx + 0.12, wb_y - 0.50, ink_z),
		Vector3(0.96, 0.030, 0.006)
	)


# ==============================================================================
# 7. MultiMesh Interior Prop Batches (`Props` Container)
# ==============================================================================

static func _spawn_atrium_lounge_props(props_root: Node3D, col_root: Node3D) -> void:
	var face_east: Basis = Basis(Vector3.UP, PI * 0.5)
	var face_west: Basis = Basis(Vector3.UP, -PI * 0.5)

	# 8 club armchairs in corner seating alcoves across 1F, 2F, and 3F (>= 2.46m clear path everywhere!)
	var chair_xfs: Array[Transform3D] = [
		Transform3D(face_east, Vector3(-8.35, 0.00, -9.80)),
		Transform3D(face_east, Vector3(-8.35, 0.00, 9.80)),
		Transform3D(face_west, Vector3(8.35, 0.00, 9.60)),
		Transform3D(face_east, Vector3(-8.35, 4.50, 0.00)),
		Transform3D(face_east, Vector3(-8.35, 4.50, 10.22)),
		Transform3D(face_west, Vector3(8.35, 4.50, 10.22)),
		Transform3D(face_east, Vector3(-8.35, 9.00, -10.22)),
		Transform3D(face_west, Vector3(8.35, 9.00, -10.22)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"PropMM_AtriumLounge",
		&"lounge_armchair",
		chair_xfs,
		col_root,
		true
	)


static func _spawn_blevel_lab_props(props_root: Node3D, col_root: Node3D) -> void:
	var face_south: Basis = Basis.IDENTITY
	var face_north: Basis = Basis(Vector3.UP, PI)
	var face_east: Basis = Basis(Vector3.UP, PI * 0.5)
	var face_west: Basis = Basis(Vector3.UP, -PI * 0.5)

	# 1. PropMM_EceLabBenches: 6 in ECE 007B (7.40m central aisle!) + 4 in ECE 005 (6.05m central aisle!)
	var bench_xfs: Array[Transform3D] = [
		# ECE 007B North wall (Z = -12.75, facing +Z South)
		Transform3D(face_south, Vector3(-11.55, -4.50, -12.75)),
		Transform3D(face_south, Vector3(-14.10, -4.50, -12.75)),
		Transform3D(face_south, Vector3(-16.65, -4.50, -12.75)),
		# ECE 007B South wall (Z = -4.50, facing -Z North)
		Transform3D(face_north, Vector3(-11.55, -4.50, -4.50)),
		Transform3D(face_north, Vector3(-14.10, -4.50, -4.50)),
		Transform3D(face_north, Vector3(-16.65, -4.50, -4.50)),
		# ECE 005 West wall (X = -3.30, facing +X East)
		Transform3D(face_east, Vector3(-3.30, -4.50, -4.20)),
		Transform3D(face_east, Vector3(-3.30, -4.50, -1.60)),
		# ECE 005 East wall (X = +3.60, facing -X West)
		Transform3D(face_west, Vector3(3.60, -4.50, -4.20)),
		Transform3D(face_west, Vector3(3.60, -4.50, -1.60)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"PropMM_EceLabBenches",
		&"ece_lab_bench",
		bench_xfs,
		col_root,
		true
	)

	# 2. PropMM_ServerRacks: 2 in ECE 005 South wall + 2 in ECE 007B East corners
	var rack_xfs: Array[Transform3D] = [
		Transform3D(face_north, Vector3(-0.80, -4.50, 0.22)),
		Transform3D(face_north, Vector3(1.80, -4.50, 0.22)),
		Transform3D(face_west, Vector3(-10.02, -4.50, -12.60)),
		Transform3D(face_west, Vector3(-10.02, -4.50, -4.65)),
	]
	InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"PropMM_ServerRacks",
		&"anvil_server_rack",
		rack_xfs,
		col_root,
		true
	)


# ==============================================================================
# 8. ReflectionProbes & Shadowless Distance-Faded Light3D Budget
# ==============================================================================

static func _build_reflection_probes(probes_root: Node3D) -> void:
	InteriorKitScript.add_interior_reflection_probe(
		probes_root,
		"BHEE_AtriumProbe",
		Vector3(-4.75, 4.55, -0.10),
		Vector3(28.40, 18.80, 28.00),
		Color(0.27, 0.25, 0.23),
		0.68
	)


static func _build_tier2_lights(lights_root: Node3D) -> void:
	# Exactly 9 shadowless distance-faded Light3D nodes (10 in campaign with BoilerKeyDoor StatusLight, <= 12!)
	# 1–3: Flynn/BHEE 3-Story Atrium
	InteriorKitScript.add_interior_light(
		lights_root,
		"AtriumKey_North",
		Vector3(-0.60, 11.20, -4.50),
		Color(1.00, 0.94, 0.84),
		1.45,
		17.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"AtriumKey_South",
		Vector3(-0.60, 11.20, 4.50),
		Color(1.00, 0.94, 0.84),
		1.45,
		17.0
	)
	InteriorKitScript.add_interior_spot_light(
		lights_root,
		"AtriumFill_Mid",
		Vector3(-0.40, 12.80, 0.00),
		Vector3(-0.40, 0.00, 0.00),
		Color(0.96, 0.95, 1.00),
		1.85,
		18.0,
		48.0
	)

	# 4: West Entrance Vestibule
	InteriorKitScript.add_interior_light(
		lights_root,
		"Vestibule_West_Light",
		Vector3(-11.20, 3.45, 0.00),
		Color(1.00, 0.91, 0.76),
		1.25,
		9.5
	)

	# 5–6: B-Level ECE 001–019 Corridor
	InteriorKitScript.add_interior_light(
		lights_root,
		"BLevel_Corridor_East",
		Vector3(4.20, -1.25, -8.625),
		Color(0.94, 0.96, 1.00),
		1.25,
		12.0
	)
	InteriorKitScript.add_interior_light(
		lights_root,
		"BLevel_Corridor_West",
		Vector3(-4.50, -1.25, -8.625),
		Color(0.94, 0.96, 1.00),
		1.25,
		12.0
	)

	# 7: ECE 005 Electronics Teaching Lab
	InteriorKitScript.add_interior_light(
		lights_root,
		"ECE005_TeachingLab",
		Vector3(0.15, -1.20, -2.70),
		Color(0.90, 0.96, 1.00),
		1.40,
		12.5
	)

	# 8–9: ECE 007B Copper-Mesh Faraday Lab & CircuitWorkbench Task Spot
	InteriorKitScript.add_interior_light(
		lights_root,
		"ECE007B_Faraday_East",
		Vector3(-12.20, -1.20, -8.625),
		Color(1.00, 0.92, 0.80),
		1.35,
		11.5
	)
	InteriorKitScript.add_interior_spot_light(
		lights_root,
		"ECE007B_Faraday_Workbench",
		Vector3(-16.20, -1.05, -8.625),
		Vector3(-17.75, -3.60, -8.625),
		Color(0.94, 0.97, 1.00),
		1.75,
		9.5,
		44.0
	)
