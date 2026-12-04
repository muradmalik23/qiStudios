class_name InteriorElliott
extends RefCounted
## Elliott Hall of Music · Grand Auditorium (6,005-Seat Art Deco Auditorium Interior).
## Implements Tier 0/1/2 streaming shells, curved 1940 Art Deco crimson-deco terrazzo foyer,
## twin sweeping balcony staircases, 52m x 64m x 21m raked auditorium bowl, two full-width
## cantilevered balconies, 1,244 batched auditorium seats (1 MultiMeshInstance3D), sunken
## Y=-1.60m orchestra pit, 26m gilded proscenium arch with pipe-organ grilles, Y=+1.00m
## maple stage deck, backstage dimmer vault BoilerKey pocket, and Y=+8.50m steel fly-loft catwalk.

const InteriorKitScript = preload("res://procgen/InteriorKit.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")

const BOILERKEY_DOOR_SCENE_PATH: String = "res://entities/interactables/BoilerKeyDoor.tscn"
const AUDIO_LOG_SCENE_PATH: String = "res://entities/interactables/BrightspaceAudioLog.tscn"
const HACKABLE_TERMINAL_SCENE_PATH: String = "res://entities/interactables/HackableTerminal.tscn"

const BUILDING_ID: StringName = &"elliott"
const DISPLAY_NAME: String = "Elliott Hall of Music · Grand Auditorium"
const CANONICAL_WORLD_POS: Vector3 = Vector3(-135.0, 0.0, -55.0)
const CANONICAL_YAW_DEG: float = 0.0
const INTERIOR_BOUNDS_LOCAL: AABB = AABB(Vector3(-40.5, -2.2, -26.5), Vector3(85.0, 24.0, 53.0))

const WALL_THICKNESS: float = 0.45
const SLAB_THICKNESS: float = 0.35

const PORTAL_EAST_FOYER_POS: Vector3 = Vector3(44.0, 0.0, 0.0)
const PORTAL_EAST_FOYER_WIDTH: float = 4.20
const PORTAL_EAST_FOYER_HEIGHT: float = 3.60

const PORTAL_NORTH_STAGEDOOR_POS: Vector3 = Vector3(-35.0, 0.0, -26.0)
const PORTAL_NORTH_STAGEDOOR_WIDTH: float = 3.00
const PORTAL_NORTH_STAGEDOOR_HEIGHT: float = 3.20

const SOCKET_DOOR_BACKSTAGE_POS: Vector3 = Vector3(-36.5, 0.0, 14.0)
const SOCKET_LOG_BS09_POS: Vector3 = Vector3(-15.8, -1.60, 0.0)
const SOCKET_FLYLOFT_CONSOLE_POS: Vector3 = Vector3(-29.22, 8.50, 0.0)

static var _scene_cache: Dictionary = {}


# ==============================================================================
# 1. Public Static Interface & Metadata
# ==============================================================================

static func clear_cache() -> void:
	_scene_cache.clear()


static func get_portal_specs() -> Array[Dictionary]:
	var east_foyer: Dictionary = {
		"portal_id": &"Portal_East_Foyer",
		"id": &"Portal_East_Foyer",
		"name": "Portal_East_Foyer",
		"local_pos": PORTAL_EAST_FOYER_POS,
		"position": PORTAL_EAST_FOYER_POS,
		"outward_normal": Vector3.RIGHT,
		"inward_normal": Vector3.LEFT,
		"normal": Vector3.RIGHT,
		"yaw_deg": 90.0,
		"width": PORTAL_EAST_FOYER_WIDTH,
		"height": PORTAL_EAST_FOYER_HEIGHT,
		"size": Vector2(PORTAL_EAST_FOYER_WIDTH, PORTAL_EAST_FOYER_HEIGHT),
		"wall_thickness": WALL_THICKNESS,
		"sill_height": 0.025,
	}
	var north_stage: Dictionary = {
		"portal_id": &"Portal_North_StageDoor",
		"id": &"Portal_North_StageDoor",
		"name": "Portal_North_StageDoor",
		"local_pos": PORTAL_NORTH_STAGEDOOR_POS,
		"position": PORTAL_NORTH_STAGEDOOR_POS,
		"outward_normal": Vector3.FORWARD,
		"inward_normal": Vector3.BACK,
		"normal": Vector3.FORWARD,
		"yaw_deg": 180.0,
		"width": PORTAL_NORTH_STAGEDOOR_WIDTH,
		"height": PORTAL_NORTH_STAGEDOOR_HEIGHT,
		"size": Vector2(PORTAL_NORTH_STAGEDOOR_WIDTH, PORTAL_NORTH_STAGEDOOR_HEIGHT),
		"wall_thickness": WALL_THICKNESS,
		"sill_height": 0.025,
	}
	var specs: Array[Dictionary] = [east_foyer, north_stage]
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

	var root := Node3D.new()
	root.name = "Interior_Elliott"
	root.position = Vector3.ZERO
	root.set_meta("building_id", BUILDING_ID)
	root.set_meta("display_name", DISPLAY_NAME)
	root.set_meta("tier", clamped_tier)
	root.set_meta("mode", mode)
	root.set_meta("canonical_world_pos", CANONICAL_WORLD_POS)
	root.set_meta("canonical_yaw_deg", CANONICAL_YAW_DEG)
	root.set_meta("interior_bounds_local", INTERIOR_BOUNDS_LOCAL)
	root.set_meta("portal_specs", get_portal_specs())

	var geom_root := Node3D.new()
	geom_root.name = "Geometry"
	root.add_child(geom_root)

	var col_root := Node3D.new()
	col_root.name = "Collision"
	root.add_child(col_root)

	var sockets_root := Node3D.new()
	sockets_root.name = "Sockets"
	root.add_child(sockets_root)

	var props_root := Node3D.new()
	props_root.name = "Props"
	root.add_child(props_root)

	var lights_root := Node3D.new()
	lights_root.name = "Lights"
	root.add_child(lights_root)

	_populate_canonical_sockets(sockets_root)

	var buckets: InteriorKitScript.SurfaceBucketSet = InteriorKitScript.create_bucket_set()

	if clamped_tier == 0:
		_build_tier0_shell(buckets, col_root)
		buckets.commit_to_single_multimaterial_mesh(geom_root, "Elliott_Tier0_Shell")
	elif clamped_tier == 1:
		_build_foyer(buckets, col_root, true)
		_build_north_stagedoor_stub(buckets, col_root)
		buckets.commit_buckets(geom_root, "Elliott_T1")
		InteriorKitScript.add_interior_reflection_probe(
			lights_root,
			"Elliott_FoyerProbe",
			Vector3(34.0, 9.0, 0.0),
			Vector3(21.0, 19.0, 53.0),
			Color(0.30, 0.25, 0.21),
			0.68
		)
	else:
		_build_foyer(buckets, col_root, false)
		_build_auditorium_and_stagehouse(buckets, col_root)
		buckets.commit_buckets(geom_root, "Elliott_T2")
		_spawn_auditorium_seats(props_root)
		_build_tier2_lighting(lights_root)
		InteriorKitScript.add_interior_reflection_probe(
			lights_root,
			"Elliott_GrandHallProbe",
			Vector3(2.0, 10.0, 0.0),
			Vector3(85.0, 23.5, 53.0),
			Color(0.28, 0.23, 0.20),
			0.65
		)

	InteriorKitScript.sanitize_interior_hierarchy(root)
	return root


# ==============================================================================
# 2. Idempotent Interactables Mounting
# ==============================================================================

static func _load_cached_scene(scene_path: String) -> PackedScene:
	if _scene_cache.has(scene_path):
		var cached_var: Variant = _scene_cache[scene_path]
		if is_instance_valid(cached_var) and cached_var is PackedScene:
			return cached_var as PackedScene
	if not ResourceLoader.exists(scene_path):
		return null
	var loaded: Resource = ResourceLoader.load(scene_path)
	if is_instance_valid(loaded) and loaded is PackedScene:
		var packed: PackedScene = loaded as PackedScene
		_scene_cache[scene_path] = packed
		return packed
	return null


static func _compute_local_to_ancestor(node: Node3D, ancestor: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = node
	while is_instance_valid(cur) and cur is Node3D and cur != ancestor:
		xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


static func _align_node_to_socket(instance_node: Node3D, socket_marker: Marker3D, container: Node3D, root: Node3D) -> void:
	if not (is_instance_valid(instance_node) and instance_node is Node3D):
		return
	if not (is_instance_valid(socket_marker) and socket_marker is Marker3D):
		return
	if instance_node.is_inside_tree() and socket_marker.is_inside_tree():
		instance_node.global_transform = socket_marker.global_transform
	elif (
		is_instance_valid(container) and container is Node3D
		and is_instance_valid(root) and root is Node3D
	):
		var cont_xf: Transform3D = _compute_local_to_ancestor(container, root)
		var sock_xf: Transform3D = _compute_local_to_ancestor(socket_marker, root)
		instance_node.transform = cont_xf.affine_inverse() * sock_xf
	else:
		instance_node.transform = socket_marker.transform


static func mount_interactables(interior_root: Node3D) -> Array[Node3D]:
	var mounted: Array[Node3D] = []
	if not (is_instance_valid(interior_root) and interior_root is Node3D):
		return mounted

	var interactables_node: Node = interior_root.get_node_or_null("Interactables")
	var interactables_root: Node3D = null
	if is_instance_valid(interactables_node) and interactables_node is Node3D:
		interactables_root = interactables_node as Node3D
	else:
		interactables_root = Node3D.new()
		interactables_root.name = "Interactables"
		interior_root.add_child(interactables_root)

	var sockets_node: Node = interior_root.get_node_or_null("Sockets")
	var sockets_root: Node3D = sockets_node as Node3D if (is_instance_valid(sockets_node) and sockets_node is Node3D) else null
	if sockets_root == null:
		sockets_root = Node3D.new()
		sockets_root.name = "Sockets"
		interior_root.add_child(sockets_root)
		_populate_canonical_sockets(sockets_root)

	# 1. Backstage Dimmer Vault BoilerKeyDoor
	var sock_door_node: Node = sockets_root.get_node_or_null("Socket_Door_Elliott_Backstage")
	var sock_door: Marker3D = sock_door_node as Marker3D if (is_instance_valid(sock_door_node) and sock_door_node is Marker3D) else null
	if sock_door != null:
		var existing_door: Node = interactables_root.get_node_or_null("BoilerKeyDoor_ElliottBackstage")
		var door_inst: Node3D = null
		if is_instance_valid(existing_door) and existing_door is Node3D:
			door_inst = existing_door as Node3D
		else:
			var door_scene: PackedScene = _load_cached_scene(BOILERKEY_DOOR_SCENE_PATH)
			if door_scene != null:
				var raw_door: Node = door_scene.instantiate()
				if is_instance_valid(raw_door) and raw_door is Node3D:
					door_inst = raw_door as Node3D
					door_inst.name = "BoilerKeyDoor_ElliottBackstage"
					door_inst.set(&"door_id", &"DOOR_ELLIOTT_BACKSTAGE")
					door_inst.set(&"door_label", "Elliott Stagehouse Dimmer Vault")
					door_inst.set(&"is_locked", true)
		if is_instance_valid(door_inst) and door_inst is Node3D:
			InteriorKitScript.mount_boilerkey_door(door_inst, sock_door, interactables_root)
			mounted.append(door_inst)

	# 2. Orchestra Pit Collectible Audio Log (LOG_BS_09)
	var sock_log_node: Node = sockets_root.get_node_or_null("Socket_Log_BS09")
	var sock_log: Marker3D = sock_log_node as Marker3D if (is_instance_valid(sock_log_node) and sock_log_node is Marker3D) else null
	if sock_log != null:
		var existing_log: Node = interactables_root.get_node_or_null("AudioLog_BS09")
		var log_inst: Node3D = null
		if is_instance_valid(existing_log) and existing_log is Node3D:
			log_inst = existing_log as Node3D
		else:
			var log_scene: PackedScene = _load_cached_scene(AUDIO_LOG_SCENE_PATH)
			if log_scene != null:
				var raw_log: Node = log_scene.instantiate()
				if is_instance_valid(raw_log) and raw_log is Node3D:
					log_inst = raw_log as Node3D
					log_inst.name = "AudioLog_BS09"
					log_inst.set(&"log_id", &"LOG_BS_09")
					interactables_root.add_child(log_inst)
		if is_instance_valid(log_inst) and log_inst is Node3D:
			_align_node_to_socket(log_inst, sock_log, interactables_root, interior_root)
			mounted.append(log_inst)

	# 3. Overhead Fly-Loft Acoustic Console (HackableTerminal)
	var sock_term_node: Node = sockets_root.get_node_or_null("Socket_ElliottFlyLoftConsole")
	var sock_term: Marker3D = sock_term_node as Marker3D if (is_instance_valid(sock_term_node) and sock_term_node is Marker3D) else null
	if sock_term != null:
		var existing_term: Node = interactables_root.get_node_or_null("Terminal_ElliottFlyLoft")
		var term_inst: Node3D = null
		if is_instance_valid(existing_term) and existing_term is Node3D:
			term_inst = existing_term as Node3D
		else:
			var term_scene: PackedScene = _load_cached_scene(HACKABLE_TERMINAL_SCENE_PATH)
			if term_scene != null:
				var raw_term: Node = term_scene.instantiate()
				if is_instance_valid(raw_term) and raw_term is Node3D:
					term_inst = raw_term as Node3D
					term_inst.name = "Terminal_ElliottFlyLoft"
					if term_inst.has_method(&"configure"):
						term_inst.call(&"configure", &"term_elliott_flyloft", &"acoustic_box", "")
					term_inst.set(&"terminal_id", &"term_elliott_flyloft")
					term_inst.set(&"terminal_type", &"acoustic_box")
					term_inst.set(&"display_name", "Elliott Fly-Loft Acoustic Console")
					interactables_root.add_child(term_inst)
		if is_instance_valid(term_inst) and term_inst is Node3D:
			_align_node_to_socket(term_inst, sock_term, interactables_root, interior_root)
			mounted.append(term_inst)

	InteriorKitScript.sanitize_interior_hierarchy(interior_root)
	_normalize_mounted_lights(interactables_root)
	return mounted


static func _normalize_mounted_lights(subtree_root: Node) -> void:
	if not (is_instance_valid(subtree_root) and subtree_root is Node):
		return
	var stack: Array[Node] = [subtree_root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not (is_instance_valid(cur) and cur is Node):
			continue
		if is_instance_valid(cur) and cur is Light3D:
			var light: Light3D = cur as Light3D
			light.shadow_enabled = false
			light.distance_fade_enabled = true
			light.distance_fade_begin = 24.0
			light.distance_fade_length = 8.0
		var children: Array[Node] = cur.get_children(true)
		for child: Node in children:
			if is_instance_valid(child) and child is Node:
				stack.append(child)


# ==============================================================================
# 3. Canonical Sockets & Low-Level Architectural Helpers
# ==============================================================================

static func _add_socket_marker(
	sockets_root: Node3D,
	socket_name: String,
	pos: Vector3,
	facing_dir: Vector3
) -> Marker3D:
	var existing: Node = sockets_root.get_node_or_null(NodePath(socket_name))
	if is_instance_valid(existing) and existing is Marker3D:
		return existing as Marker3D

	var fwd_h := Vector3(facing_dir.x, 0.0, facing_dir.z)
	if fwd_h.length_squared() <= 1e-6:
		fwd_h = Vector3.BACK
	fwd_h = fwd_h.normalized()
	var right: Vector3 = Vector3.UP.cross(fwd_h).normalized()
	var b := Basis(right, Vector3.UP, fwd_h)

	var marker := Marker3D.new()
	marker.name = socket_name
	marker.transform = Transform3D(b, pos)
	sockets_root.add_child(marker)
	return marker


static func _populate_canonical_sockets(sockets_root: Node3D) -> void:
	if not (is_instance_valid(sockets_root) and sockets_root is Node3D):
		return
	_add_socket_marker(sockets_root, "Portal_East_Foyer", PORTAL_EAST_FOYER_POS, Vector3.LEFT)
	_add_socket_marker(sockets_root, "Portal_North_StageDoor", PORTAL_NORTH_STAGEDOOR_POS, Vector3.BACK)
	_add_socket_marker(sockets_root, "Socket_Door_Elliott_Backstage", SOCKET_DOOR_BACKSTAGE_POS, Vector3.FORWARD)
	_add_socket_marker(sockets_root, "Socket_Log_BS09", SOCKET_LOG_BS09_POS, Vector3.RIGHT)
	_add_socket_marker(sockets_root, "Socket_ElliottFlyLoftConsole", SOCKET_FLYLOFT_CONSOLE_POS, Vector3.RIGHT)


static func _add_walkable_slab(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	slab_name: String,
	x0: float,
	x1: float,
	z0: float,
	z1: float,
	y_top: float,
	thickness: float,
	floor_mat: Material,
	ceiling_mat: Material = null,
	trim_mat: Material = null
) -> void:
	var lx0: float = minf(x0, x1)
	var lx1: float = maxf(x0, x1)
	var lz0: float = minf(z0, z1)
	var lz1: float = maxf(z0, z1)
	if (lx1 - lx0) <= 1e-3 or (lz1 - lz0) <= 1e-3:
		return
	var st_t: float = maxf(thickness, 0.10)
	var y_bot: float = y_top - st_t

	var st_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, floor_mat)
	var vc_top: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.0)
	InteriorKitScript.emit_quad_facing(
		st_floor,
		Vector3(lx0, y_top, lz0),
		Vector3(lx1, y_top, lz0),
		Vector3(lx1, y_top, lz1),
		Vector3(lx0, y_top, lz1),
		Vector3.UP,
		1.0,
		vc_top
	)

	if ceiling_mat != null:
		var st_ceil: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, ceiling_mat)
		var vc_bot: Color = ArchPrimitivesScript.encode_vcolor(0.92, 0.0, 0.0, 0.0)
		InteriorKitScript.emit_quad_facing(
			st_ceil,
			Vector3(lx0, y_bot, lz1),
			Vector3(lx1, y_bot, lz1),
			Vector3(lx1, y_bot, lz0),
			Vector3(lx0, y_bot, lz0),
			Vector3.DOWN,
			1.0,
			vc_bot
		)

	if trim_mat != null:
		var st_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, trim_mat)
		var vc_trim: Color = ArchPrimitivesScript.encode_vcolor(0.88, 0.02, 0.0, 0.1)
		# 4 perimeter edge fascias of the slab
		InteriorKitScript.emit_quad_facing(
			st_trim,
			Vector3(lx0, y_bot, lz1),
			Vector3(lx1, y_bot, lz1),
			Vector3(lx1, y_top, lz1),
			Vector3(lx0, y_top, lz1),
			Vector3.BACK,
			1.0,
			vc_trim
		)
		InteriorKitScript.emit_quad_facing(
			st_trim,
			Vector3(lx1, y_bot, lz0),
			Vector3(lx0, y_bot, lz0),
			Vector3(lx0, y_top, lz0),
			Vector3(lx1, y_top, lz0),
			Vector3.FORWARD,
			1.0,
			vc_trim
		)
		InteriorKitScript.emit_quad_facing(
			st_trim,
			Vector3(lx1, y_bot, lz1),
			Vector3(lx1, y_bot, lz0),
			Vector3(lx1, y_top, lz0),
			Vector3(lx1, y_top, lz1),
			Vector3.RIGHT,
			1.0,
			vc_trim
		)
		InteriorKitScript.emit_quad_facing(
			st_trim,
			Vector3(lx0, y_bot, lz0),
			Vector3(lx0, y_bot, lz1),
			Vector3(lx0, y_top, lz1),
			Vector3(lx0, y_top, lz0),
			Vector3.LEFT,
			1.0,
			vc_trim
		)

	InteriorKitScript.add_static_aabb_collider(
		col_root,
		slab_name,
		Vector3(lx0, y_bot, lz0),
		Vector3(lx1, y_top, lz1)
	)


static func _add_ceiling_slab(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	ceil_name: String,
	x0: float,
	x1: float,
	z0: float,
	z1: float,
	y_ceiling: float,
	thickness: float,
	ceil_mat: Material
) -> void:
	var lx0: float = minf(x0, x1)
	var lx1: float = maxf(x0, x1)
	var lz0: float = minf(z0, z1)
	var lz1: float = maxf(z0, z1)
	var st_ceil: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, ceil_mat)
	var vc_ceil: Color = ArchPrimitivesScript.encode_vcolor(0.94, 0.0, 0.0, 0.0)
	InteriorKitScript.emit_quad_facing(
		st_ceil,
		Vector3(lx0, y_ceiling, lz1),
		Vector3(lx1, y_ceiling, lz1),
		Vector3(lx1, y_ceiling, lz0),
		Vector3(lx0, y_ceiling, lz0),
		Vector3.DOWN,
		1.0,
		vc_ceil
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		ceil_name,
		Vector3(lx0, y_ceiling, lz0),
		Vector3(lx1, y_ceiling + maxf(thickness, 0.20), lz1)
	)


static func _add_understair_wedge_collider(
	col_root: Node3D,
	col_name: String,
	toe_center: Vector3,
	run_dir_horiz: Vector3,
	width: float,
	run_len: float,
	rise_height: float
) -> void:
	var body: StaticBody3D = InteriorKitScript.ensure_static_body(col_root)
	if body == null or not toe_center.is_finite():
		return
	var fwd_raw := Vector3(run_dir_horiz.x, 0.0, run_dir_horiz.z)
	if not fwd_raw.is_finite() or fwd_raw.length_squared() <= 1e-8:
		fwd_raw = Vector3.FORWARD
	var fwd: Vector3 = fwd_raw.normalized()
	var right: Vector3 = Vector3.UP.cross(fwd).normalized()
	var hw: float = maxf(absf(width), 0.10) * 0.5
	var safe_run: float = maxf(run_len, 0.10)
	var safe_rise: float = maxf(rise_height, 0.10)

	var hull := ConvexPolygonShape3D.new()
	hull.points = PackedVector3Array([
		right * (-hw),
		right * hw,
		fwd * safe_run + right * (-hw),
		fwd * safe_run + right * hw,
		fwd * safe_run + right * (-hw) + Vector3(0.0, safe_rise, 0.0),
		fwd * safe_run + right * hw + Vector3(0.0, safe_rise, 0.0),
	])

	var cs := CollisionShape3D.new()
	cs.name = col_name
	cs.shape = hull
	cs.position = toe_center
	body.add_child(cs)


static func _add_guardrail(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	rail_name: String,
	p_start: Vector3,
	p_end: Vector3,
	rail_height: float = 1.10,
	industrial_steel: bool = false
) -> void:
	var delta_xz := Vector3(p_end.x - p_start.x, 0.0, p_end.z - p_start.z)
	var seg_len: float = delta_xz.length()
	if seg_len <= 0.08:
		return

	if not industrial_steel and is_equal_approx(p_start.y, p_end.y):
		InteriorKitScript._add_balustrade_segment(buckets, col_root, rail_name, p_start, p_end, rail_height)
		return

	var dir_xz: Vector3 = delta_xz / seg_len
	var side_n: Vector3 = dir_xz.cross(Vector3.UP).normalized()
	var basis_xz := Basis(dir_xz, Vector3.UP, side_n)

	var mat_dark: Material = MaterialLibraryScript.get_dark_metal()
	var mat_top: Material = mat_dark if industrial_steel else MaterialLibraryScript.get_bronze_gold_metal()
	var st_post: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_dark)
	var st_top: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_top)

	InteriorKitScript._add_sloped_beam(
		st_top,
		p_start + Vector3(0.0, rail_height, 0.0),
		p_end + Vector3(0.0, rail_height, 0.0),
		Vector3.UP,
		0.055,
		0.055,
		0.88,
		0.98
	)
	InteriorKitScript._add_sloped_beam(
		st_post,
		p_start + Vector3(0.0, rail_height * 0.52, 0.0),
		p_end + Vector3(0.0, rail_height * 0.52, 0.0),
		Vector3.UP,
		0.032,
		0.032,
		0.80,
		0.94
	)
	InteriorKitScript._add_sloped_beam(
		st_post,
		p_start + Vector3(0.0, 0.08, 0.0),
		p_end + Vector3(0.0, 0.08, 0.0),
		Vector3.UP,
		0.045,
		0.08,
		0.72,
		0.88
	)

	var post_count: int = maxi(ceili(seg_len / 1.55), 1)
	for i: int in range(post_count + 1):
		var t: float = float(i) / float(post_count)
		var base_p: Vector3 = p_start.lerp(p_end, t)
		InteriorKitScript.add_solid_box(
			st_post,
			base_p + Vector3(0.0, rail_height * 0.5, 0.0),
			Vector3(0.045, rail_height, 0.045),
			1.0,
			basis_xz,
			0.76,
			0.94
		)

	if is_equal_approx(p_start.y, p_end.y):
		var mid_p: Vector3 = 0.5 * (p_start + p_end)
		InteriorKitScript.add_static_box_collider(
			col_root,
			rail_name,
			mid_p + Vector3(0.0, rail_height * 0.5, 0.0),
			Vector3(seg_len, rail_height, 0.09),
			basis_xz
		)
	else:
		# Sloped convex guardrail collider
		var low_p: Vector3 = p_start if p_start.y <= p_end.y else p_end
		var high_p: Vector3 = p_end if p_start.y <= p_end.y else p_start
		var run_v := Vector3(high_p.x - low_p.x, 0.0, high_p.z - low_p.z)
		var run_len: float = run_v.length()
		if run_len > 0.10:
			var fwd: Vector3 = run_v / run_len
			var right: Vector3 = Vector3.UP.cross(fwd).normalized()
			var hw: float = 0.05
			var rise_v: float = high_p.y - low_p.y
			var hull := ConvexPolygonShape3D.new()
			hull.points = PackedVector3Array([
				right * (-hw),
				right * hw,
				right * (-hw) + Vector3(0.0, rail_height, 0.0),
				right * hw + Vector3(0.0, rail_height, 0.0),
				fwd * run_len + right * (-hw) + Vector3(0.0, rise_v, 0.0),
				fwd * run_len + right * hw + Vector3(0.0, rise_v, 0.0),
				fwd * run_len + right * (-hw) + Vector3(0.0, rise_v + rail_height, 0.0),
				fwd * run_len + right * hw + Vector3(0.0, rise_v + rail_height, 0.0),
			])
			var body: StaticBody3D = InteriorKitScript.ensure_static_body(col_root)
			if body != null:
				var cs := CollisionShape3D.new()
				cs.name = rail_name
				cs.shape = hull
				cs.position = low_p
				body.add_child(cs)


static func _add_faceted_corner_sweep(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	sweep_name: String,
	arc_center_xz: Vector2,
	radius: float,
	ang_start_rad: float,
	ang_end_rad: float,
	y_bot: float,
	y_top: float,
	segments: int,
	wall_mat: Material,
	trim_mat: Material
) -> void:
	var h: float = y_top - y_bot
	if h <= 0.05 or radius <= 0.10 or segments < 2:
		return
	var st_wall: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_PLASTER, wall_mat, true, 42.0)
	var st_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, trim_mat)
	var wall_t: float = 0.42

	for i: int in range(segments):
		var a0: float = lerpf(ang_start_rad, ang_end_rad, float(i) / float(segments))
		var a1: float = lerpf(ang_start_rad, ang_end_rad, float(i + 1) / float(segments))
		var p0 := Vector3(arc_center_xz.x + cos(a0) * radius, y_bot, arc_center_xz.y + sin(a0) * radius)
		var p1 := Vector3(arc_center_xz.x + cos(a1) * radius, y_bot, arc_center_xz.y + sin(a1) * radius)
		var chord: Vector3 = p1 - p0
		var seg_len: float = chord.length()
		if seg_len <= 0.04:
			continue
		var dir_x: Vector3 = chord / seg_len
		# Outward normal points away from arc_center_xz toward the exterior corner
		var mid_ang: float = 0.5 * (a0 + a1)
		var outward_dir := Vector3(cos(mid_ang), 0.0, sin(mid_ang)).normalized()
		var inward_n: Vector3 = -outward_dir
		# Orthonormal right-handed basis: x = dir_x, y = UP, z = dir_x.cross(UP)
		var bz: Vector3 = dir_x.cross(Vector3.UP).normalized()
		if bz.dot(inward_n) < 0.0:
			dir_x = -dir_x
			bz = -bz
		var seg_basis := Basis(dir_x, Vector3.UP, bz)
		var mid_base: Vector3 = 0.5 * (p0 + p1) - bz * (wall_t * 0.5)

		InteriorKitScript.add_solid_box(
			st_wall,
			mid_base + Vector3(0.0, h * 0.5, 0.0),
			Vector3(seg_len + 0.05, h, wall_t),
			1.0,
			seg_basis,
			0.78,
			0.97
		)
		# Limestone Art Deco crown & base band on the curved wall
		InteriorKitScript.add_solid_box(
			st_trim,
			0.5 * (p0 + p1) + bz * 0.02 + Vector3(0.0, 0.14, 0.0),
			Vector3(seg_len + 0.04, 0.28, 0.06),
			1.0,
			seg_basis,
			0.76,
			0.92
		)
		InteriorKitScript.add_static_box_collider(
			col_root,
			"%s_Seg_%d" % [sweep_name, i],
			mid_base + Vector3(0.0, h * 0.5, 0.0),
			Vector3(seg_len + 0.05, h, wall_t),
			seg_basis
		)


# ==============================================================================
# 4. Tier 0 Minimal Portal Shell
# ==============================================================================

static func _build_tier0_shell(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var mat_terrazzo_deco: Material = MaterialLibraryScript.get_terrazzo_floor(&"crimson_deco")
	var mat_terrazzo_util: Material = MaterialLibraryScript.get_terrazzo_floor(&"default")
	var mat_plaster: Material = MaterialLibraryScript.get_plaster_wall(&"warm_cream")
	var mat_brick: Material = MaterialLibraryScript.get_brick_indoor_dry(&"dark")

	# East Foyer portal surround & ground pad
	_add_walkable_slab(
		buckets,
		col_root,
		"Tier0_EastPortalPad",
		41.5,
		44.35,
		-4.0,
		4.0,
		0.0,
		SLAB_THICKNESS,
		mat_terrazzo_deco
	)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"Tier0_EastPortalWall",
		&"z",
		44.0,
		-4.0,
		4.0,
		0.0,
		5.2,
		mat_plaster,
		[
			{
				"center": 0.0,
				"sill_y": 0.0,
				"width": PORTAL_EAST_FOYER_WIDTH,
				"height": PORTAL_EAST_FOYER_HEIGHT,
				"frame": true,
				"normal": Vector3.LEFT,
			}
		],
		WALL_THICKNESS
	)

	# North StageDoor portal surround & ground pad
	_add_walkable_slab(
		buckets,
		col_root,
		"Tier0_NorthStagePad",
		-38.0,
		-32.0,
		-26.35,
		-23.5,
		0.0,
		SLAB_THICKNESS,
		mat_terrazzo_util
	)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"Tier0_NorthStageWall",
		&"x",
		-26.0,
		-38.0,
		-32.0,
		0.0,
		4.8,
		mat_brick,
		[
			{
				"center": -35.0,
				"sill_y": 0.0,
				"width": PORTAL_NORTH_STAGEDOOR_WIDTH,
				"height": PORTAL_NORTH_STAGEDOOR_HEIGHT,
				"frame": true,
				"normal": Vector3.BACK,
			}
		],
		WALL_THICKNESS
	)


static func _build_north_stagedoor_stub(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var mat_terrazzo_util: Material = MaterialLibraryScript.get_terrazzo_floor(&"default")
	var mat_brick: Material = MaterialLibraryScript.get_brick_indoor_dry(&"dark")
	_add_walkable_slab(
		buckets,
		col_root,
		"T1_NorthStagePad",
		-38.5,
		-31.5,
		-26.35,
		-23.0,
		0.0,
		SLAB_THICKNESS,
		mat_terrazzo_util
	)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"T1_NorthStageWall",
		&"x",
		-26.0,
		-38.5,
		-31.5,
		0.0,
		5.0,
		mat_brick,
		[
			{
				"center": -35.0,
				"sill_y": 0.0,
				"width": PORTAL_NORTH_STAGEDOOR_WIDTH,
				"height": PORTAL_NORTH_STAGEDOOR_HEIGHT,
				"frame": true,
				"normal": Vector3.BACK,
			}
		],
		WALL_THICKNESS
	)


# ==============================================================================
# 5. Curved Art Deco Terrazzo Foyer & Twin Sweeping Staircases (X in [+24..+44])
# ==============================================================================

static func _build_foyer(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	add_tier1_portal_baffles: bool
) -> void:
	var mat_crimson_deco: Material = MaterialLibraryScript.get_terrazzo_floor(&"crimson_deco")
	var mat_gold_terrazzo: Material = MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	var mat_plaster_cream: Material = MaterialLibraryScript.get_plaster_wall(&"warm_cream")
	var mat_velvet: Material = MaterialLibraryScript.get_plaster_wall(&"burgundy_velvet")
	var mat_limestone_honed: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var mat_limestone_trim: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var mat_ceil_coffered: Material = MaterialLibraryScript.get_acoustic_ceiling(&"coffered")
	var mat_walnut: Material = MaterialLibraryScript.get_oak_wood(&"walnut")
	var mat_bronze: Material = MaterialLibraryScript.get_bronze_gold_metal()
	var mat_dark_metal: Material = MaterialLibraryScript.get_dark_metal()
	var mat_glass: Material = MaterialLibraryScript.get_glass_atrium(true)
	var mat_cove_glow: Material = MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.86, 0.56), 2.1)

	# --------------------------------------------------------------------------
	# A. Foyer Perimeter Shell (East X=+44.0, North Z=-26.0, South Z=+26.0, Ceiling Y=+18.0)
	# --------------------------------------------------------------------------
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"Foyer_EastWall",
		&"z",
		44.0,
		-26.225,
		26.225,
		0.0,
		18.0,
		mat_plaster_cream,
		[
			{
				"center": 0.0,
				"sill_y": 0.0,
				"width": PORTAL_EAST_FOYER_WIDTH,
				"height": PORTAL_EAST_FOYER_HEIGHT,
				"frame": true,
				"normal": Vector3.LEFT,
			}
		],
		WALL_THICKNESS
	)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"Foyer_NorthWall",
		&"x",
		-26.0,
		24.0,
		44.225,
		0.0,
		18.0,
		mat_plaster_cream,
		[],
		WALL_THICKNESS
	)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"Foyer_SouthWall",
		&"x",
		26.0,
		24.0,
		44.225,
		0.0,
		18.0,
		mat_plaster_cream,
		[],
		WALL_THICKNESS
	)
	_add_ceiling_slab(
		buckets,
		col_root,
		"Foyer_MainCeiling",
		23.775,
		44.225,
		-26.225,
		26.225,
		18.0,
		0.40,
		mat_ceil_coffered
	)

	# Streamlined 1940 Art Deco curved NE & SE corner sweeps (R = 1.70m, keeping X in [40.0..42.3] open)
	_add_faceted_corner_sweep(
		buckets,
		col_root,
		"Foyer_CornerSweep_NE",
		Vector2(42.08, -24.08),
		1.70,
		-0.5 * PI,
		0.0,
		0.0,
		18.0,
		4,
		mat_plaster_cream,
		mat_limestone_trim
	)
	_add_faceted_corner_sweep(
		buckets,
		col_root,
		"Foyer_CornerSweep_SE",
		Vector2(42.08, 24.08),
		1.70,
		0.0,
		0.5 * PI,
		0.0,
		18.0,
		4,
		mat_plaster_cream,
		mat_limestone_trim
	)

	# Fluted Indiana limestone pilasters along East Foyer wall (visual relief along X = 43.68)
	var st_stone_honed: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, mat_limestone_honed, true, 38.0)
	var st_stone_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, mat_limestone_trim)
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_bronze)
	var st_cove_emissive: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_cove_glow)
	var st_plaster: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_PLASTER, mat_plaster_cream)

	var pilaster_zs: Array[float] = [-18.5, -13.0, -7.5, -3.2, 3.2, 7.5, 13.0, 18.5]
	for pz: float in pilaster_zs:
		ArchPrimitivesScript.add_fluted_column(
			st_stone_honed,
			Vector3(43.66, 0.0, pz),
			0.24,
			11.15,
			14,
			&"ionic"
		)

	# Stepped illuminated Art Deco ceiling coves in Foyer (Y = 16.85 .. 18.00)
	for cove_idx: int in range(3):
		var inset_x: float = 1.4 + float(cove_idx) * 1.9
		var inset_z: float = 2.0 + float(cove_idx) * 3.2
		var cy: float = 17.82 - float(cove_idx) * 0.32
		var cx0: float = 25.0 + inset_x
		var cx1: float = 42.6 - inset_x
		var cz0: float = -24.0 + inset_z
		var cz1: float = 24.0 - inset_z
		if cx1 - cx0 > 2.0 and cz1 - cz0 > 4.0:
			# Plaster cove drop collar + golden indirect upward/inward light strip
			InteriorKitScript.add_solid_aabb(st_plaster, Vector3(cx0, cy, cz0), Vector3(cx1, cy + 0.28, cz0 + 0.35), 1.0, 0.86, 0.98)
			InteriorKitScript.add_solid_aabb(st_plaster, Vector3(cx0, cy, cz1 - 0.35), Vector3(cx1, cy + 0.28, cz1), 1.0, 0.86, 0.98)
			InteriorKitScript.add_solid_aabb(st_plaster, Vector3(cx0, cy, cz0 + 0.35), Vector3(cx0 + 0.35, cy + 0.28, cz1 - 0.35), 1.0, 0.86, 0.98)
			InteriorKitScript.add_solid_aabb(st_plaster, Vector3(cx1 - 0.35, cy, cz0 + 0.35), Vector3(cx1, cy + 0.28, cz1 - 0.35), 1.0, 0.86, 0.98)
			InteriorKitScript.add_solid_aabb(st_cove_emissive, Vector3(cx0 + 0.35, cy + 0.04, cz0 + 0.35), Vector3(cx1 - 0.35, cy + 0.10, cz0 + 0.43), 1.0, 1.0, 1.0)
			InteriorKitScript.add_solid_aabb(st_cove_emissive, Vector3(cx0 + 0.35, cy + 0.04, cz1 - 0.43), Vector3(cx1 - 0.35, cy + 0.10, cz1 - 0.35), 1.0, 1.0, 1.0)

	# --------------------------------------------------------------------------
	# B. Ground Floor Slabs (Y = 0.00m) + Flush Brass Chevron Inlays + Ticket Booth
	# --------------------------------------------------------------------------
	_add_walkable_slab(
		buckets,
		col_root,
		"Foyer_Ground_EastConcourse",
		35.0,
		44.30,
		-26.0,
		26.0,
		0.0,
		SLAB_THICKNESS,
		mat_crimson_deco
	)
	_add_walkable_slab(
		buckets,
		col_root,
		"Foyer_Ground_NorthGallery",
		24.0,
		35.0,
		-26.0,
		-15.6,
		0.0,
		SLAB_THICKNESS,
		mat_crimson_deco
	)
	_add_walkable_slab(
		buckets,
		col_root,
		"Foyer_Ground_SouthGallery",
		24.0,
		35.0,
		15.6,
		26.0,
		0.0,
		SLAB_THICKNESS,
		mat_crimson_deco
	)

	# Flush 3mm Art Deco brass chevron inlays along center foyer axis (visual only -> 0 snag)
	for chev_i: int in range(6):
		var cx: float = 35.8 + float(chev_i) * 1.35
		for side_s: float in [-1.0, 1.0]:
			var ang_c: float = side_s * deg_to_rad(32.0)
			var b_chev := Basis.IDENTITY.rotated(Vector3.UP, ang_c)
			InteriorKitScript.add_solid_box(
				st_bronze,
				Vector3(cx, 0.002, side_s * 1.25),
				Vector3(0.11, 0.004, 2.75),
				1.0,
				b_chev,
				0.95,
				1.0
			)
	# Longitudinal brass border strips framing the promenade approach
	for bz_line: float in [-3.4, 3.4]:
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(35.05, 0.001, bz_line - 0.045),
			Vector3(43.75, 0.004, bz_line + 0.045),
			1.0,
			0.95,
			1.0
		)

	# Sculpted Brass & Walnut Art Deco Ticket Booth at X in [37.6, 40.6], Z in [6.4, 9.6], Y in [0.0, 2.85]
	var st_walnut: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, mat_walnut)
	var st_glass: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_glass)
	# Counter base (Y = 0.0 .. 1.05)
	InteriorKitScript.add_solid_aabb(st_walnut, Vector3(37.6, 0.0, 6.4), Vector3(40.6, 1.05, 9.6), 1.0, 0.78, 0.96)
	InteriorKitScript.add_solid_aabb(st_stone_trim, Vector3(37.52, 1.02, 6.32), Vector3(40.68, 1.12, 9.68), 1.0, 0.88, 0.99)
	# Brass corner mullions & glazed cashier enclosure (Y = 1.12 .. 2.48)
	for tx: float in [37.72, 40.48]:
		for tz: float in [6.52, 9.48]:
			InteriorKitScript.add_solid_aabb(st_bronze, Vector3(tx - 0.07, 1.12, tz - 0.07), Vector3(tx + 0.07, 2.48, tz + 0.07), 1.0, 0.84, 0.98)
	InteriorKitScript.add_solid_aabb(st_glass, Vector3(37.68, 1.12, 6.58), Vector3(37.74, 2.46, 9.42), 1.0, 0.94, 0.99)
	InteriorKitScript.add_solid_aabb(st_glass, Vector3(40.46, 1.12, 6.58), Vector3(40.52, 2.46, 9.42), 1.0, 0.94, 0.99)
	InteriorKitScript.add_solid_aabb(st_glass, Vector3(37.78, 1.12, 6.48), Vector3(40.42, 2.46, 6.54), 1.0, 0.94, 0.99)
	InteriorKitScript.add_solid_aabb(st_glass, Vector3(37.78, 1.12, 9.46), Vector3(40.42, 2.46, 9.52), 1.0, 0.94, 0.99)
	# Stepped Art Deco brass & walnut marquee canopy (Y = 2.48 .. 2.85)
	InteriorKitScript.add_solid_aabb(st_walnut, Vector3(37.48, 2.48, 6.28), Vector3(40.72, 2.70, 9.72), 1.0, 0.86, 0.98)
	InteriorKitScript.add_solid_aabb(st_bronze, Vector3(37.66, 2.70, 6.46), Vector3(40.54, 2.85, 9.54), 1.0, 0.90, 0.99)
	InteriorKitScript.add_solid_aabb(st_cove_emissive, Vector3(37.45, 2.54, 6.65), Vector3(37.48, 2.64, 9.35), 1.0, 1.0, 1.0)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"Foyer_TicketBooth_Col",
		Vector3(37.52, 0.0, 6.32),
		Vector3(40.68, 2.85, 9.68)
	)

	# --------------------------------------------------------------------------
	# C. Center Foyer Promenade Ramp (X: +35.0 @ Y=0.00 -> +26.5 @ Y=+2.20, slope = 14.51 deg)
	# --------------------------------------------------------------------------
	var st_ramp_floor: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, mat_crimson_deco)
	var vc_ramp: Color = ArchPrimitivesScript.encode_vcolor(0.96, 0.02, 0.0, 0.0)
	var ramp_n: Vector3 = Vector3(2.20, 8.50, 0.0).normalized()
	InteriorKitScript.emit_quad_facing(
		st_ramp_floor,
		Vector3(26.5, 2.20, -15.6),
		Vector3(35.0, 0.00, -15.6),
		Vector3(35.0, 0.00, 15.6),
		Vector3(26.5, 2.20, 15.6),
		ramp_n,
		1.0,
		vc_ramp
	)
	InteriorKitScript.add_static_convex_ramp_collider(
		col_root,
		"Foyer_PromenadeRamp_Col",
		Vector3(35.0, 0.0, 0.0),
		Vector3.LEFT,
		31.2,
		8.50,
		2.20,
		0.45
	)

	# Flat Upper Foyer Promenade Landing (X in [23.775, 26.5], Z in [-15.6, +15.6], Y = +2.20m)
	_add_walkable_slab(
		buckets,
		col_root,
		"Foyer_UpperPromenadeLanding",
		23.775,
		26.50,
		-15.6,
		15.6,
		2.20,
		2.20,
		mat_gold_terrazzo
	)

	# Solid stepped side cheek walls + 1.08m sloped brass guardrails sealing Z = +-15.6 along the ramp
	for side_z: float in [-1.0, 1.0]:
		var z_cheek_lo: float = -15.84 if side_z < 0.0 else 15.56
		var z_cheek_hi: float = -15.56 if side_z < 0.0 else 15.84
		var z_rail: float = side_z * 15.68
		# Solid triangular/wedge wall under ramp edge + upper landing cheek
		var cheek_segs: int = 8
		for cs_i: int in range(cheek_segs):
			var x_hi: float = 35.0 - (float(cs_i) / float(cheek_segs)) * 8.50
			var x_lo: float = 35.0 - (float(cs_i + 1) / float(cheek_segs)) * 8.50
			var y_seg_top: float = 2.20 * (35.0 - 0.5 * (x_lo + x_hi)) / 8.50 + 0.06
			InteriorKitScript.add_solid_aabb(
				st_stone_trim,
				Vector3(x_lo, 0.0, z_cheek_lo),
				Vector3(x_hi, y_seg_top, z_cheek_hi),
				1.0,
				0.78,
				0.96
			)
		InteriorKitScript.add_solid_aabb(
			st_stone_trim,
			Vector3(24.0, 0.0, z_cheek_lo),
			Vector3(26.5, 2.24, z_cheek_hi),
			1.0,
			0.78,
			0.96
		)
		InteriorKitScript.add_static_aabb_collider(
			col_root,
			"Foyer_PromenadeCheekUpper_%s" % ("N" if side_z < 0.0 else "S"),
			Vector3(24.0, 0.0, z_cheek_lo),
			Vector3(26.5, 2.24, z_cheek_hi)
		)
		# Sloped convex cheek wedge collider along ramp (strictly Y >= 0.0)
		_add_understair_wedge_collider(
			col_root,
			"Foyer_PromenadeCheekRamp_%s" % ("N" if side_z < 0.0 else "S"),
			Vector3(35.0, 0.0, z_rail),
			Vector3.LEFT,
			0.28,
			8.50,
			2.20
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_PromenadeRail_Slope_%s" % ("N" if side_z < 0.0 else "S"),
			Vector3(34.80, 0.05, z_rail),
			Vector3(26.50, 2.20, z_rail),
			1.08,
			false
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_PromenadeRail_Flat_%s" % ("N" if side_z < 0.0 else "S"),
			Vector3(26.50, 2.20, z_rail),
			Vector3(24.25, 2.20, z_rail),
			1.08,
			false
		)

	# --------------------------------------------------------------------------
	# D. Foyer-to-Auditorium Partition Wall at X = +24.0 (7 Clean Acoustic Portals!)
	# --------------------------------------------------------------------------
	# Pass frame = false in add_partition_wall so elevated doorways do NOT receive projecting
	# window sills, then call add_portal_frame_and_reveals explicitly for all 7 portals!
	var part_openings: Array[Dictionary] = [
		{"center": -12.5, "sill_y": 2.20, "width": 3.60, "height": 3.40, "frame": false},
		{"center": 0.0, "sill_y": 2.20, "width": 3.60, "height": 3.40, "frame": false},
		{"center": 12.5, "sill_y": 2.20, "width": 3.60, "height": 3.40, "frame": false},
		{"center": -23.7, "sill_y": 6.00, "width": 3.20, "height": 3.20, "frame": false},
		{"center": 23.7, "sill_y": 6.00, "width": 3.20, "height": 3.20, "frame": false},
		{"center": -23.7, "sill_y": 11.50, "width": 3.20, "height": 3.20, "frame": false},
		{"center": 23.7, "sill_y": 11.50, "width": 3.20, "height": 3.20, "frame": false},
	]
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"Foyer_AuditoriumPartition",
		&"z",
		24.0,
		-26.0,
		26.0,
		0.0,
		21.0,
		mat_plaster_cream,
		part_openings,
		WALL_THICKNESS
	)
	for pop: Dictionary in part_openings:
		var pz_c: float = float(pop["center"])
		var py_c: float = float(pop["sill_y"])
		var pw_c: float = float(pop["width"])
		var ph_c: float = float(pop["height"])
		InteriorKitScript.add_portal_frame_and_reveals(
			buckets,
			col_root,
			null,
			Vector3(24.0, py_c, pz_c),
			Vector3.RIGHT,
			pw_c,
			ph_c,
			WALL_THICKNESS,
			false,
			&""
		)
		if add_tier1_portal_baffles:
			# Tier 1 visual acoustic velvet baffle behind doorway so outside views never see void
			var st_baf: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_PLASTER, mat_velvet)
			InteriorKitScript.add_solid_aabb(
				st_baf,
				Vector3(23.55, py_c, pz_c - pw_c * 0.52),
				Vector3(23.75, py_c + ph_c, pz_c + pw_c * 0.52),
				1.0,
				0.72,
				0.90
			)

	# --------------------------------------------------------------------------
	# E. Twin Sweeping Foyer Staircases (North s = -1.0 & South s = +1.0) + Mezzanine Bridge
	# --------------------------------------------------------------------------
	for side_s: float in [-1.0, 1.0]:
		var tag: String = "North" if side_s < 0.0 else "South"
		var z_in: float = side_s * 21.1
		var z_out: float = side_s * 24.1

		# Enclose low under-stair space on ground floor (X in [30.6, 40.0], Z in [s*19.7, s*25.85])
		# so zero walkable ground area ever encounters a < 3.2m soffit while keeping Flight 1 open at X=40.0!
		var uz_lo: float = minf(side_s * 19.7, side_s * 25.85)
		var uz_hi: float = maxf(side_s * 19.7, side_s * 25.85)
		InteriorKitScript.add_solid_aabb(
			st_plaster,
			Vector3(30.6, 0.0, uz_lo),
			Vector3(34.0, 2.70, uz_hi),
			1.0,
			0.78,
			0.96
		)
		InteriorKitScript.add_static_aabb_collider(
			col_root,
			"Foyer_%s_UnderLandingPlinth" % tag,
			Vector3(30.6, 0.0, uz_lo),
			Vector3(34.0, 2.70, uz_hi)
		)
		# Under Flight 2 outer lane (X in [34.0, 40.0], Z in [s*22.35, s*25.85])
		var u2_lo: float = minf(side_s * 22.35, side_s * 25.85)
		var u2_hi: float = maxf(side_s * 22.35, side_s * 25.85)
		InteriorKitScript.add_solid_aabb(
			st_plaster,
			Vector3(34.0, 0.0, u2_lo),
			Vector3(40.0, 2.95, u2_hi),
			1.0,
			0.78,
			0.96
		)
		InteriorKitScript.add_static_aabb_collider(
			col_root,
			"Foyer_%s_UnderFlight2Plinth" % tag,
			Vector3(34.0, 0.0, u2_lo),
			Vector3(40.0, 2.95, u2_hi)
		)
		# Stepped spandrel wall directly beneath Flight 1 (X in [34.0, 39.85], Z in [s*19.7, s*22.35])
		var u1_lo: float = minf(side_s * 19.7, side_s * 22.35)
		var u1_hi: float = maxf(side_s * 19.7, side_s * 22.35)
		for sp_i: int in range(6):
			var sx_hi: float = 39.85 - (float(sp_i) / 6.0) * 5.85
			var sx_lo: float = 39.85 - (float(sp_i + 1) / 6.0) * 5.85
			var sy_top: float = maxf(3.00 * (40.0 - sx_hi) / 6.0 - 0.12, 0.25)
			InteriorKitScript.add_solid_aabb(
				st_plaster,
				Vector3(sx_lo, 0.0, u1_lo),
				Vector3(sx_hi, sy_top, u1_hi),
				1.0,
				0.78,
				0.95
			)
		_add_understair_wedge_collider(
			col_root,
			"Foyer_%s_UnderFlight1Spandrel" % tag,
			Vector3(39.85, 0.0, side_s * 21.025),
			Vector3.LEFT,
			2.65,
			5.85,
			2.85
		)

		# 1. Flight 1 (Y = 0.00 -> +3.00m, slope = 26.57 deg <= 28.0 deg)
		InteriorKitScript.add_stair_flight(
			buckets,
			col_root,
			"Foyer_%s_Flight1" % tag,
			Vector3(40.0, 0.0, z_in),
			Vector3.LEFT,
			2.40,
			3.00,
			6.00,
			mat_limestone_trim,
			mat_dark_metal,
			true
		)

		# 2. Mid-Landing 1 (Y = +3.00m)
		_add_walkable_slab(
			buckets,
			col_root,
			"Foyer_%s_MidLanding1" % tag,
			30.6,
			34.0,
			side_s * 19.7,
			side_s * 25.5,
			3.00,
			0.32,
			mat_gold_terrazzo,
			mat_plaster_cream,
			mat_limestone_trim
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_ML1_RailWest" % tag,
			Vector3(30.66, 3.00, side_s * 19.76),
			Vector3(30.66, 3.00, side_s * 25.44),
			1.10
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_ML1_RailInner" % tag,
			Vector3(30.66, 3.00, side_s * 19.76),
			Vector3(33.94, 3.00, side_s * 19.76),
			1.10
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_ML1_RailOuter" % tag,
			Vector3(30.66, 3.00, side_s * 25.44),
			Vector3(33.94, 3.00, side_s * 25.44),
			1.10
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_ML1_RailWell" % tag,
			Vector3(33.94, 3.00, side_s * 22.35),
			Vector3(33.94, 3.00, side_s * 22.85),
			1.10
		)

		# 3. Flight 2 (Y = +3.00 -> +6.00m, slope = 26.57 deg <= 28.0 deg)
		InteriorKitScript.add_stair_flight(
			buckets,
			col_root,
			"Foyer_%s_Flight2" % tag,
			Vector3(34.0, 3.00, z_out),
			Vector3.RIGHT,
			2.40,
			3.00,
			6.00,
			mat_limestone_trim,
			mat_dark_metal,
			true
		)

		# 4. Balcony 1 Foyer Concourse (Y = +6.00m)
		_add_walkable_slab(
			buckets,
			col_root,
			"Foyer_%s_B1_EastLanding" % tag,
			40.0,
			43.8,
			side_s * 15.8,
			side_s * 25.8,
			6.00,
			SLAB_THICKNESS,
			mat_gold_terrazzo,
			mat_plaster_cream,
			mat_limestone_trim
		)
		_add_walkable_slab(
			buckets,
			col_root,
			"Foyer_%s_B1_InnerGallery" % tag,
			30.4,
			40.0,
			side_s * 15.8,
			side_s * 19.65,
			6.00,
			SLAB_THICKNESS,
			mat_gold_terrazzo,
			mat_plaster_cream,
			mat_limestone_trim
		)
		_add_walkable_slab(
			buckets,
			col_root,
			"Foyer_%s_B1_WestVestibule" % tag,
			23.775,
			30.4,
			side_s * 15.8,
			side_s * 25.8,
			6.00,
			SLAB_THICKNESS,
			mat_gold_terrazzo,
			mat_plaster_cream,
			mat_limestone_trim
		)
		# Balcony 1 Foyer Concourse guardrails (1.10m)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_B1_RailOverlook" % tag,
			Vector3(24.25, 6.00, side_s * 15.86),
			Vector3(43.72, 6.00, side_s * 15.86),
			1.10
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_B1_RailWellWest" % tag,
			Vector3(30.34, 6.00, side_s * 19.60),
			Vector3(30.34, 6.00, side_s * 25.74),
			1.10
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_B1_RailWellInner" % tag,
			Vector3(30.34, 6.00, side_s * 19.60),
			Vector3(40.00, 6.00, side_s * 19.60),
			1.10
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_B1_RailWellDivider" % tag,
			Vector3(40.04, 6.00, side_s * 22.35),
			Vector3(40.04, 6.00, side_s * 22.85),
			1.10
		)

		# 5. Flight 3 (Y = +6.00 -> +8.75m, slope = 26.15 deg <= 28.0 deg)
		InteriorKitScript.add_stair_flight(
			buckets,
			col_root,
			"Foyer_%s_Flight3" % tag,
			Vector3(40.0, 6.00, z_in),
			Vector3.LEFT,
			2.40,
			2.75,
			5.60,
			mat_limestone_trim,
			mat_dark_metal,
			true
		)

		# 6. Mid-Landing 2 (Y = +8.75m)
		_add_walkable_slab(
			buckets,
			col_root,
			"Foyer_%s_MidLanding2" % tag,
			30.8,
			34.4,
			side_s * 19.7,
			side_s * 25.5,
			8.75,
			0.32,
			mat_gold_terrazzo,
			mat_plaster_cream,
			mat_limestone_trim
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_ML2_RailWest" % tag,
			Vector3(30.86, 8.75, side_s * 19.76),
			Vector3(30.86, 8.75, side_s * 25.44),
			1.10
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_ML2_RailInner" % tag,
			Vector3(30.86, 8.75, side_s * 19.76),
			Vector3(34.34, 8.75, side_s * 19.76),
			1.10
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_ML2_RailOuter" % tag,
			Vector3(30.86, 8.75, side_s * 25.44),
			Vector3(34.34, 8.75, side_s * 25.44),
			1.10
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_ML2_RailWell" % tag,
			Vector3(34.34, 8.75, side_s * 22.35),
			Vector3(34.34, 8.75, side_s * 22.85),
			1.10
		)

		# 7. Flight 4 (Y = +8.75 -> +11.50m, slope = 26.15 deg <= 28.0 deg)
		InteriorKitScript.add_stair_flight(
			buckets,
			col_root,
			"Foyer_%s_Flight4" % tag,
			Vector3(34.4, 8.75, z_out),
			Vector3.RIGHT,
			2.40,
			2.75,
			5.60,
			mat_limestone_trim,
			mat_dark_metal,
			true
		)

		# 8. Balcony 2 Foyer Concourse (Y = +11.50m)
		_add_walkable_slab(
			buckets,
			col_root,
			"Foyer_%s_B2_EastLanding" % tag,
			40.0,
			43.8,
			side_s * 15.8,
			side_s * 25.8,
			11.50,
			SLAB_THICKNESS,
			mat_gold_terrazzo,
			mat_plaster_cream,
			mat_limestone_trim
		)
		_add_walkable_slab(
			buckets,
			col_root,
			"Foyer_%s_B2_InnerGallery" % tag,
			30.6,
			40.0,
			side_s * 15.8,
			side_s * 19.65,
			11.50,
			SLAB_THICKNESS,
			mat_gold_terrazzo,
			mat_plaster_cream,
			mat_limestone_trim
		)
		_add_walkable_slab(
			buckets,
			col_root,
			"Foyer_%s_B2_WestVestibule" % tag,
			23.775,
			30.6,
			side_s * 15.8,
			side_s * 25.8,
			11.50,
			SLAB_THICKNESS,
			mat_gold_terrazzo,
			mat_plaster_cream,
			mat_limestone_trim
		)
		# Balcony 2 Foyer Concourse guardrails (1.10m; closes z_in since Flight 4 is the top flight!)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_B2_RailOverlook" % tag,
			Vector3(24.25, 11.50, side_s * 15.86),
			Vector3(40.42, 11.50, side_s * 15.86),
			1.10
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_B2_RailWellWest" % tag,
			Vector3(30.54, 11.50, side_s * 19.60),
			Vector3(30.54, 11.50, side_s * 25.74),
			1.10
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_B2_RailWellInner" % tag,
			Vector3(30.54, 11.50, side_s * 19.60),
			Vector3(40.04, 11.50, side_s * 19.60),
			1.10
		)
		_add_guardrail(
			buckets,
			col_root,
			"Foyer_%s_B2_RailWellEastClosed" % tag,
			Vector3(40.04, 11.50, side_s * 19.60),
			Vector3(40.04, 11.50, side_s * 22.85),
			1.10
		)

	# Grand East Mezzanine Overlook Bridge spanning Z in [-15.8, +15.8] at Y = +11.50m
	_add_walkable_slab(
		buckets,
		col_root,
		"Foyer_B2_EastMezzanineBridge",
		40.4,
		43.8,
		-15.8,
		15.8,
		11.50,
		SLAB_THICKNESS,
		mat_gold_terrazzo,
		mat_plaster_cream,
		mat_limestone_trim
	)
	_add_guardrail(
		buckets,
		col_root,
		"Foyer_B2_EastMezzanineBridgeRail",
		Vector3(40.46, 11.50, -15.8),
		Vector3(40.46, 11.50, 15.8),
		1.10
	)


# ==============================================================================
# 6. Monumental Raked Auditorium, Cantilevered Balconies, Pit, Stage & Fly-Loft
# ==============================================================================

static func _build_auditorium_and_stagehouse(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D
) -> void:
	var mat_gold_terrazzo: Material = MaterialLibraryScript.get_terrazzo_floor(&"gold_inlay")
	var mat_util_terrazzo: Material = MaterialLibraryScript.get_terrazzo_floor(&"default")
	var mat_plaster_cream: Material = MaterialLibraryScript.get_plaster_wall(&"warm_cream")
	var mat_velvet: Material = MaterialLibraryScript.get_plaster_wall(&"burgundy_velvet")
	var mat_brick_dark: Material = MaterialLibraryScript.get_brick_indoor_dry(&"dark")
	var mat_limestone_honed: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"honed")
	var mat_limestone_trim: Material = MaterialLibraryScript.get_limestone_indoor_dry(&"trim")
	var mat_ceil_coffered: Material = MaterialLibraryScript.get_acoustic_ceiling(&"coffered")
	var mat_ceil_loft: Material = MaterialLibraryScript.get_acoustic_ceiling(&"dark_loft")
	var mat_maple_stage: Material = MaterialLibraryScript.get_oak_wood(&"maple_lane")
	var mat_walnut: Material = MaterialLibraryScript.get_oak_wood(&"walnut")
	var mat_bronze: Material = MaterialLibraryScript.get_bronze_gold_metal()
	var mat_dark_metal: Material = MaterialLibraryScript.get_dark_metal()
	var mat_cove_glow: Material = MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.85, 0.52), 2.2)
	var mat_organ_glow: Material = MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.72, 0.30), 2.0)

	# --------------------------------------------------------------------------
	# A. Outer Auditorium & Stagehouse Perimeter Envelope (X in [-40..+24], Z in [-26..+26], Y up to +21.0m)
	# --------------------------------------------------------------------------
	# Auditorium acoustic velvet walls (X in [-19.0, +24.0])
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"Aud_NorthWall",
		&"x",
		-26.0,
		-19.0,
		24.0,
		0.0,
		21.0,
		mat_velvet,
		[],
		WALL_THICKNESS
	)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"Aud_SouthWall",
		&"x",
		26.0,
		-19.0,
		24.0,
		0.0,
		21.0,
		mat_velvet,
		[],
		WALL_THICKNESS
	)
	# Stagehouse dark indoor brick walls (X in [-40.0, -19.0], with Portal_North_StageDoor at (-35, 0, -26))
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"Stagehouse_NorthWall",
		&"x",
		-26.0,
		-40.225,
		-19.0,
		0.0,
		21.0,
		mat_brick_dark,
		[
			{
				"center": -35.0,
				"sill_y": 0.0,
				"width": PORTAL_NORTH_STAGEDOOR_WIDTH,
				"height": PORTAL_NORTH_STAGEDOOR_HEIGHT,
				"frame": true,
				"normal": Vector3.BACK,
			}
		],
		WALL_THICKNESS
	)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"Stagehouse_SouthWall",
		&"x",
		26.0,
		-40.225,
		-19.0,
		0.0,
		21.0,
		mat_brick_dark,
		[],
		WALL_THICKNESS
	)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"Stagehouse_WestWall",
		&"z",
		-40.0,
		-26.225,
		26.225,
		0.0,
		21.0,
		mat_brick_dark,
		[],
		WALL_THICKNESS
	)

	# Roof / Top Ceilings at Y = +21.0m
	_add_ceiling_slab(
		buckets,
		col_root,
		"Aud_MainCeiling",
		-19.0,
		24.0,
		-26.225,
		26.225,
		21.0,
		0.45,
		mat_ceil_coffered
	)
	_add_ceiling_slab(
		buckets,
		col_root,
		"Stagehouse_FlyTowerCeiling",
		-40.225,
		-19.0,
		-26.225,
		26.225,
		21.0,
		0.45,
		mat_ceil_loft
	)

	# Stepped Concentric Art Deco Acoustic Cove Ceiling Bands across Auditorium (X in [-18.5..+23.5], Y = +18.5..+21.0)
	var st_plaster_cream: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_PLASTER, mat_plaster_cream)
	var st_cove_emissive: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_cove_glow)
	var st_stone_honed: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, mat_limestone_honed, true, 38.0)
	var st_stone_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, mat_limestone_trim)
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_bronze)

	for band_i: int in range(5):
		var bx0: float = -18.5 + float(band_i) * 8.4
		var bx1: float = bx0 + 7.9
		var by_soffit: float = 18.45 + float(band_i) * 0.48
		var bz_span: float = 21.0 + float(band_i) * 1.15
		# Sculpted acoustic plaster rib arch + warm golden indirect cove strip facing the stage
		InteriorKitScript.add_solid_aabb(
			st_plaster_cream,
			Vector3(bx0, by_soffit, -bz_span),
			Vector3(bx1, by_soffit + 0.36, bz_span),
			1.0,
			0.88,
			0.98
		)
		InteriorKitScript.add_solid_aabb(
			st_cove_emissive,
			Vector3(bx0 - 0.06, by_soffit + 0.06, -(bz_span - 0.6)),
			Vector3(bx0, by_soffit + 0.22, bz_span - 0.6),
			1.0,
			1.0,
			1.0
		)
		InteriorKitScript.add_solid_aabb(
			st_bronze,
			Vector3(bx0 - 0.02, by_soffit - 0.03, -bz_span),
			Vector3(bx0 + 0.14, by_soffit + 0.02, bz_span),
			1.0,
			0.90,
			0.99
		)

	# Decorative fluted acoustic pilasters along North & South Auditorium walls
	for px_idx: int in range(6):
		var pil_x: float = -11.0 + float(px_idx) * 6.4
		for side_z: float in [-25.68, 25.68]:
			ArchPrimitivesScript.add_fluted_column(
				st_stone_honed,
				Vector3(pil_x, 0.0, side_z),
				0.26,
				18.2,
				14,
				&"doric"
			)

	# --------------------------------------------------------------------------
	# B. Rear Orchestra Cross-Aisle (Y = +2.20m) & Gently Raked Orchestra Bowl (4.49 deg <= 15.0 deg)
	# --------------------------------------------------------------------------
	_add_walkable_slab(
		buckets,
		col_root,
		"Aud_RearOrchestraCrossAisle",
		20.0,
		23.775,
		-26.0,
		26.0,
		2.20,
		0.45,
		mat_gold_terrazzo
	)

	# Full-width ConvexPolygonShape3D collider for Raked Orchestra Bowl (X: -8.0 @ Y=0.00 -> +20.0 @ Y=+2.20)
	InteriorKitScript.add_static_convex_ramp_collider(
		col_root,
		"Aud_RakedOrchestraBowl_Col",
		Vector3(-8.0, 0.0, 0.0),
		Vector3.RIGHT,
		52.0,
		28.0,
		2.20,
		0.45
	)

	# Render crisp gold-inlay terrazzo longitudinal aisles + burgundy velvet carpeted seating banks
	var orch_n: Vector3 = Vector3(-2.20, 28.0, 0.0).normalized()
	var st_floor_gold: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, mat_gold_terrazzo)
	var st_floor_carpet: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, mat_velvet)
	var vc_bowl: Color = ArchPrimitivesScript.encode_vcolor(0.95, 0.02, 0.0, 0.0)

	var z_strips_aisles: Array[Vector2] = [
		Vector2(-26.0, -22.35),
		Vector2(-14.45, -10.55),
		Vector2(-2.05, 2.05),
		Vector2(10.55, 14.45),
		Vector2(22.35, 26.0),
	]
	var z_strips_carpet: Array[Vector2] = [
		Vector2(-22.35, -14.45),
		Vector2(-10.55, -2.05),
		Vector2(2.05, 10.55),
		Vector2(14.45, 22.35),
	]
	for az: Vector2 in z_strips_aisles:
		InteriorKitScript.emit_quad_facing(
			st_floor_gold,
			Vector3(-8.0, 0.0, az.x),
			Vector3(20.0, 2.20, az.x),
			Vector3(20.0, 2.20, az.y),
			Vector3(-8.0, 0.0, az.y),
			orch_n,
			1.0,
			vc_bowl
		)
	for cz: Vector2 in z_strips_carpet:
		InteriorKitScript.emit_quad_facing(
			st_floor_carpet,
			Vector3(-8.0, 0.0, cz.x),
			Vector3(20.0, 2.20, cz.x),
			Vector3(20.0, 2.20, cz.y),
			Vector3(-8.0, 0.0, cz.y),
			orch_n,
			1.0,
			vc_bowl
		)

	# --------------------------------------------------------------------------
	# C. Front Orchestra Cross-Aisle (Y = 0.00m) & Sunken Orchestra Pit (Y = -1.60m)
	# --------------------------------------------------------------------------
	var front_outer := Rect2(-19.0, -26.0, 11.0, 52.0)
	var pit_holes: Array[Rect2] = [
		Rect2(-18.4, -6.3, 5.4, 12.6),
		Rect2(-16.9, -9.8, 2.4, 3.5),
		Rect2(-16.9, 6.3, 2.4, 3.5),
	]
	var front_pieces: Array[Rect2] = InteriorKitScript._subtract_rects_2d(front_outer, pit_holes)
	var fp_idx: int = 0
	for fp: Rect2 in front_pieces:
		_add_walkable_slab(
			buckets,
			col_root,
			"Aud_FrontOrchestraSlab_%d" % fp_idx,
			fp.position.x,
			fp.position.x + fp.size.x,
			fp.position.y,
			fp.position.y + fp.size.y,
			0.0,
			0.40,
			mat_gold_terrazzo
		)
		fp_idx += 1

	# Sunken Orchestra Pit Floor at Y = -1.60m (X in [-18.4, -13.0], Z in [-6.3, +6.3])
	_add_walkable_slab(
		buckets,
		col_root,
		"Aud_OrchestraPit_Floor",
		-18.4,
		-13.0,
		-6.3,
		6.3,
		-1.60,
		0.40,
		mat_util_terrazzo
	)

	# Twin Walkable Side Pit Stairs (width = 2.40m, run = 3.50m, rise = 1.60m -> slope = 24.57 deg <= 26.0 deg)
	InteriorKitScript.add_stair_flight(
		buckets,
		col_root,
		"Aud_PitStair_North",
		Vector3(-15.7, -1.60, -6.3),
		Vector3.FORWARD,
		2.40,
		1.60,
		3.50,
		mat_limestone_trim,
		mat_dark_metal,
		false
	)
	InteriorKitScript.add_stair_flight(
		buckets,
		col_root,
		"Aud_PitStair_South",
		Vector3(-15.7, -1.60, 6.3),
		Vector3.BACK,
		2.40,
		1.60,
		3.50,
		mat_limestone_trim,
		mat_dark_metal,
		false
	)

	# Solid Orchestra Pit Perimeter & Stair Cheek Walls (Y in [-1.60, 0.00])
	var pit_wall_t: float = 0.24
	# East & West main pit walls
	InteriorKitScript.add_partition_wall(buckets, col_root, "PitWall_East", &"z", -12.88, -6.42, 6.42, -1.60, 1.60, mat_limestone_honed, [], pit_wall_t)
	InteriorKitScript.add_partition_wall(buckets, col_root, "PitWall_West", &"z", -18.52, -6.42, 6.42, -1.60, 1.60, mat_limestone_honed, [], pit_wall_t)
	# North & South pit basin end-walls flanking the stair mouths
	for ps_s: float in [-1.0, 1.0]:
		var ptag: String = "N" if ps_s < 0.0 else "S"
		InteriorKitScript.add_partition_wall(buckets, col_root, "PitWall_%s_W" % ptag, &"x", ps_s * 6.42, -18.52, -16.90, -1.60, 1.60, mat_limestone_honed, [], pit_wall_t)
		InteriorKitScript.add_partition_wall(buckets, col_root, "PitWall_%s_E" % ptag, &"x", ps_s * 6.42, -14.50, -12.88, -1.60, 1.60, mat_limestone_honed, [], pit_wall_t)
		# Stair cheek retaining walls along X = -17.02 and X = -14.38 for Z in [6.3, 9.8]
		var z_lo_st: float = minf(ps_s * 6.30, ps_s * 9.85)
		var z_hi_st: float = maxf(ps_s * 6.30, ps_s * 9.85)
		InteriorKitScript.add_partition_wall(buckets, col_root, "PitCheek_%s_W" % ptag, &"z", -17.02, z_lo_st, z_hi_st, -1.60, 1.60, mat_limestone_honed, [], pit_wall_t)
		InteriorKitScript.add_partition_wall(buckets, col_root, "PitCheek_%s_E" % ptag, &"z", -14.38, z_lo_st, z_hi_st, -1.60, 1.60, mat_limestone_honed, [], pit_wall_t)

	# 1.05m Brass Orchestra Pit Safety Guardrails at Y = 0.00m (leaving exact 2.40m stair mouths open!)
	_add_guardrail(buckets, col_root, "PitRail_East", Vector3(-12.92, 0.0, -6.36), Vector3(-12.92, 0.0, 6.36), 1.05)
	_add_guardrail(buckets, col_root, "PitRail_West", Vector3(-18.48, 0.0, -6.36), Vector3(-18.48, 0.0, 6.36), 1.05)
	for ps_s2: float in [-1.0, 1.0]:
		var ptag2: String = "N" if ps_s2 < 0.0 else "S"
		_add_guardrail(buckets, col_root, "PitRail_%s_BasinW" % ptag2, Vector3(-18.48, 0.0, ps_s2 * 6.36), Vector3(-16.96, 0.0, ps_s2 * 6.36), 1.05)
		_add_guardrail(buckets, col_root, "PitRail_%s_BasinE" % ptag2, Vector3(-14.44, 0.0, ps_s2 * 6.36), Vector3(-12.92, 0.0, ps_s2 * 6.36), 1.05)
		_add_guardrail(buckets, col_root, "PitRail_%s_StairW" % ptag2, Vector3(-16.96, 0.0, ps_s2 * 6.36), Vector3(-16.96, 0.0, ps_s2 * 9.75), 1.05)
		_add_guardrail(buckets, col_root, "PitRail_%s_StairE" % ptag2, Vector3(-14.44, 0.0, ps_s2 * 6.36), Vector3(-14.44, 0.0, ps_s2 * 9.75), 1.05)

	# --------------------------------------------------------------------------
	# D. Cantilevered Balcony 1 (Y = +6.00 .. +8.20m) & Balcony 2 (Y = +11.50 .. +13.80m)
	# --------------------------------------------------------------------------
	_build_cantilevered_balcony(
		buckets,
		col_root,
		"Balcony1",
		6.5,
		10.0,
		20.5,
		6.00,
		8.20,
		mat_gold_terrazzo,
		mat_velvet,
		mat_plaster_cream,
		mat_limestone_trim,
		mat_bronze,
		mat_cove_glow
	)
	_build_cantilevered_balcony(
		buckets,
		col_root,
		"Balcony2",
		11.0,
		14.2,
		21.0,
		11.50,
		13.80,
		mat_gold_terrazzo,
		mat_velvet,
		mat_plaster_cream,
		mat_limestone_trim,
		mat_bronze,
		mat_cove_glow
	)

	# --------------------------------------------------------------------------
	# E. 26m Gilded Proscenium Arch, Pipe-Organ Grilles & Maple Stage (Y = +1.00m)
	# --------------------------------------------------------------------------
	# Proscenium wall at X = -19.0 with 26.0m x 12.0m clear opening (Z in [-13.0, +13.0], Y in [1.00, 13.00])
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"Aud_ProsceniumWall",
		&"z",
		-19.0,
		-26.0,
		26.0,
		0.0,
		21.0,
		mat_velvet,
		[
			{
				"center": 0.0,
				"sill_y": 1.00,
				"width": 26.0,
				"height": 12.00,
				"frame": false,
			}
		],
		0.50
	)

	# Monumental Stepped Gilded Art Deco Proscenium Architrave Molding
	for step_p: int in range(3):
		var off_p: float = float(step_p) * 0.42
		var depth_p: float = 0.72 - float(step_p) * 0.14
		# Left & Right gilded proscenium piers (Z in [-14.3, -13.0] and [+13.0, +14.3])
		for ps_sign: float in [-1.0, 1.0]:
			var z_pier: float = ps_sign * (13.22 + off_p)
			InteriorKitScript.add_solid_box(
				st_bronze,
				Vector3(-18.88, 7.20, z_pier),
				Vector3(depth_p, 12.40 + off_p * 0.8, 0.44),
				1.0,
				Basis.IDENTITY,
				0.82,
				0.99
			)
		# Overhead stepped gilded header lintel across Z in [-14.4, +14.4]
		InteriorKitScript.add_solid_box(
			st_bronze,
			Vector3(-18.88, 13.22 + off_p, 0.0),
			Vector3(depth_p, 0.44, 26.88 + off_p * 1.8),
			1.0,
			Basis.IDENTITY,
			0.88,
			1.0
		)

	# Pleated Burgundy Velvet Grand Valance (Y in [10.8, 13.0], leaving 9.8m clear height!) & Upstage Curtain Legs
	var st_velvet_wall: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_PLASTER, mat_velvet)
	for pleat_i: int in range(26):
		var pz_val: float = -12.5 + float(pleat_i) * 1.0
		var px_wave: float = -19.35 + (0.07 if (pleat_i % 2) == 0 else -0.07)
		InteriorKitScript.add_solid_box(
			st_velvet_wall,
			Vector3(px_wave, 11.90, pz_val),
			Vector3(0.26, 2.20, 1.04),
			1.0,
			Basis.IDENTITY,
			0.74,
			0.95
		)
	# Gold bullion fringe along bottom of Grand Valance
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(-19.48, 10.72, -13.0),
		Vector3(-19.22, 10.82, 13.0),
		1.0,
		0.90,
		1.0
	)
	# Decorative side tormentor drapes upstage at X = -20.6, Z in [+-12.82..+-13.30] (clear of [-12.7..+12.7])
	for drape_s: float in [-1.0, 1.0]:
		InteriorKitScript.add_solid_aabb(
			st_velvet_wall,
			Vector3(-20.85, 1.00, minf(drape_s * 12.82, drape_s * 13.35)),
			Vector3(-20.35, 13.00, maxf(drape_s * 12.82, drape_s * 13.35)),
			1.0,
			0.72,
			0.94
		)

	# Flanking Art Deco Pipe-Organ Grille Chambers (North & South Proscenium Bays Z in [+-14.8..+-24.8], Y in [2.8..15.2])
	var st_organ_glow: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_organ_glow)
	var st_walnut_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WOOD, mat_walnut)
	var vc_pipe_b: Color = ArchPrimitivesScript.encode_vcolor(0.80, 0.02, 0.0, 0.0)
	var vc_pipe_t: Color = ArchPrimitivesScript.encode_vcolor(0.99, 0.0, 0.0, 0.0)

	for org_s: float in [-1.0, 1.0]:
		var oz_lo: float = minf(org_s * 15.0, org_s * 24.4)
		var oz_hi: float = maxf(org_s * 15.0, org_s * 24.4)
		# Limestone & walnut Art Deco chamber surround on X = -18.72 face
		InteriorKitScript.add_solid_aabb(st_stone_trim, Vector3(-18.78, 2.60, oz_lo - 0.35), Vector3(-18.48, 15.40, oz_hi + 0.35), 1.0, 0.80, 0.96)
		InteriorKitScript.add_solid_aabb(st_walnut_trim, Vector3(-18.48, 3.00, oz_lo), Vector3(-18.36, 14.90, oz_hi), 1.0, 0.78, 0.94)
		# Warm amber backlit acoustic organ screen
		InteriorKitScript.add_solid_aabb(st_organ_glow, Vector3(-18.36, 3.35, oz_lo + 0.45), Vector3(-18.31, 14.45, oz_hi - 0.45), 1.0, 1.0, 1.0)
		# Rank of 13 vertical gilded bronze Great Organ pipes in symmetric cathedral chevron crown
		for pipe_i: int in range(13):
			var frac_p: float = float(pipe_i) / 12.0
			var pz_pipe: float = lerpf(oz_lo + 0.75, oz_hi - 0.75, frac_p)
			var center_dist: float = absf(frac_p - 0.5) * 2.0
			var pipe_h: float = lerpf(10.6, 6.8, center_dist)
			var pipe_r: float = lerpf(0.22, 0.13, center_dist)
			ArchPrimitivesScript.add_cylinder(
				st_bronze,
				Vector3(-18.14, 3.40, pz_pipe),
				pipe_r,
				pipe_r,
				pipe_h,
				12,
				true,
				true,
				vc_pipe_b,
				vc_pipe_t
			)
		# Horizontal Art Deco brass acoustic louvers across chamber
		for louv_i: int in range(4):
			var ly_org: float = 4.6 + float(louv_i) * 2.8
			InteriorKitScript.add_solid_aabb(
				st_bronze,
				Vector3(-18.38, ly_org, oz_lo + 0.20),
				Vector3(-17.90, ly_org + 0.14, oz_hi - 0.20),
				1.0,
				0.88,
				0.99
			)

	# Maple Hardwood Stage Deck (Y = +1.00m, X in [-32.5, -18.75], Z in [-19.0, +19.0])
	_add_walkable_slab(
		buckets,
		col_root,
		"Stage_MapleDeck",
		-32.5,
		-18.75,
		-19.0,
		19.0,
		1.00,
		1.00,
		mat_maple_stage,
		null,
		mat_limestone_trim
	)
	# Subtle brass footlight trough along center Stage front apron (visual 2cm trim only -> 0 snag)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(-18.92, 1.00, -10.15),
		Vector3(-18.76, 1.02, 10.15),
		1.0,
		0.92,
		1.0
	)

	# Walkable Stage-Right (Z = -11.4) & Stage-Left (Z = +11.4) Front Stairs (Y: 0.00 -> +1.00m, slope = 21.04 deg)
	for stg_s: float in [-1.0, 1.0]:
		var stg_tag: String = "RightNorth" if stg_s < 0.0 else "LeftSouth"
		InteriorKitScript.add_stair_flight(
			buckets,
			col_root,
			"Stage_FrontStair_%s" % stg_tag,
			Vector3(-16.15, 0.0, stg_s * 11.4),
			Vector3.LEFT,
			2.40,
			1.00,
			2.60,
			mat_limestone_trim,
			mat_bronze,
			true
		)

	# 1.08m Brass Stage Front Apron & Orchestra-Pit Drop Protection (leaving 2.50m clear stair mouths!)
	_add_guardrail(buckets, col_root, "StageRail_FrontCenterPit", Vector3(-18.82, 1.00, -10.15), Vector3(-18.82, 1.00, 10.15), 1.08, false)
	_add_guardrail(buckets, col_root, "StageRail_FrontWingN", Vector3(-18.82, 1.00, -13.00), Vector3(-18.82, 1.00, -12.65), 1.08, false)
	_add_guardrail(buckets, col_root, "StageRail_FrontWingS", Vector3(-18.82, 1.00, 12.65), Vector3(-18.82, 1.00, 13.00), 1.08, false)

	# --------------------------------------------------------------------------
	# F. Backstage Stagehouse Ground Floor (Y = 0.00m), Dimmer Vault & Fly-Loft (Y = +8.50m)
	# --------------------------------------------------------------------------
	_add_walkable_slab(
		buckets,
		col_root,
		"Stagehouse_GroundFloor",
		-40.225,
		-19.0,
		-26.35,
		26.0,
		0.0,
		SLAB_THICKNESS,
		mat_util_terrazzo
	)

	# Backstage Stage-to-Ground Stairs (West @ Z=0.0, North @ X=-25.5; width = 2.80m, slope = 21.04 deg)
	InteriorKitScript.add_stair_flight(
		buckets,
		col_root,
		"Stage_BackStair_West",
		Vector3(-35.1, 0.0, 0.0),
		Vector3.RIGHT,
		2.80,
		1.00,
		2.60,
		mat_limestone_trim,
		mat_dark_metal,
		true
	)
	InteriorKitScript.add_stair_flight(
		buckets,
		col_root,
		"Stage_BackStair_North",
		Vector3(-25.5, 0.0, -21.6),
		Vector3.BACK,
		2.80,
		1.00,
		2.60,
		mat_limestone_trim,
		mat_dark_metal,
		true
	)

	# Stage Backstage Drop-Edge Guardrails (1.08m steel rails leaving stair openings clear)
	_add_guardrail(buckets, col_root, "StageRail_West_N", Vector3(-32.44, 1.00, -18.94), Vector3(-32.44, 1.00, -1.45), 1.08, true)
	_add_guardrail(buckets, col_root, "StageRail_West_S", Vector3(-32.44, 1.00, 1.45), Vector3(-32.44, 1.00, 18.94), 1.08, true)
	_add_guardrail(buckets, col_root, "StageRail_North_W", Vector3(-32.44, 1.00, -18.94), Vector3(-26.95, 1.00, -18.94), 1.08, true)
	_add_guardrail(buckets, col_root, "StageRail_North_E", Vector3(-24.05, 1.00, -18.94), Vector3(-19.30, 1.00, -18.94), 1.08, true)
	_add_guardrail(buckets, col_root, "StageRail_South", Vector3(-32.44, 1.00, 18.94), Vector3(-19.30, 1.00, 18.94), 1.08, true)

	# Counterweight Pin-Rail Arbor Rack along North Stagehouse wall (X in [-30.5..-20.5], Z in [-25.75..-24.95])
	var st_steel: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_dark_metal)
	InteriorKitScript.add_solid_aabb(st_steel, Vector3(-30.5, 0.0, -25.72), Vector3(-20.5, 0.18, -24.98), 1.0, 0.72, 0.90)
	InteriorKitScript.add_solid_aabb(st_steel, Vector3(-30.5, 1.35, -25.68), Vector3(-20.5, 1.52, -25.02), 1.0, 0.80, 0.95)
	InteriorKitScript.add_solid_aabb(st_steel, Vector3(-30.5, 4.80, -25.68), Vector3(-20.5, 4.98, -25.02), 1.0, 0.82, 0.96)
	for arb_i: int in range(11):
		var ax_p: float = -30.1 + float(arb_i) * 0.96
		InteriorKitScript.add_solid_aabb(st_steel, Vector3(ax_p - 0.05, 0.18, -25.62), Vector3(ax_p + 0.05, 16.5, -25.52), 1.0, 0.76, 0.94)
		InteriorKitScript.add_solid_aabb(st_bronze, Vector3(ax_p - 0.18, 2.2 + float(arb_i % 3) * 0.75, -25.50), Vector3(ax_p + 0.18, 3.1 + float(arb_i % 3) * 0.75, -25.12), 1.0, 0.84, 0.98)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"Stagehouse_PinRailArbor_Col",
		Vector3(-30.5, 0.0, -25.75),
		Vector3(-20.5, 5.0, -24.95)
	)

	# SW Backstage Dimmer Vault Room (X in [-40.0, -33.0], Z in [+14.0, +26.0], Y in [0.0, +4.6])
	# Exact 2.80m x 3.00m BoilerKeyDoor pocket centered at X = -36.5, Y = 0.0, Z = +14.0!
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"DimmerVault_NorthWall",
		&"x",
		14.0,
		-40.0,
		-32.775,
		0.0,
		4.60,
		mat_brick_dark,
		[
			{
				"center": -36.5,
				"sill_y": 0.0,
				"width": 2.80,
				"height": 3.00,
				"frame": true,
				"for_boilerkey_door": true,
				"normal": Vector3.FORWARD,
			}
		],
		WALL_THICKNESS
	)
	InteriorKitScript.add_partition_wall(
		buckets,
		col_root,
		"DimmerVault_EastWall",
		&"z",
		-33.0,
		14.0,
		26.0,
		0.0,
		4.60,
		mat_brick_dark,
		[],
		WALL_THICKNESS
	)
	_add_walkable_slab(
		buckets,
		col_root,
		"DimmerVault_RoofDeck",
		-40.0,
		-32.775,
		13.775,
		26.0,
		4.60,
		0.32,
		mat_util_terrazzo,
		mat_ceil_loft
	)
	# Interior Dimmer Vault industrial switchgear cabinets along West wall (X in [-39.7, -38.7], Z in [16.5, 24.5])
	for cab_i: int in range(4):
		var cz_cab: float = 17.2 + float(cab_i) * 1.95
		InteriorKitScript.add_solid_aabb(st_steel, Vector3(-39.72, 0.0, cz_cab - 0.75), Vector3(-38.78, 2.25, cz_cab + 0.75), 1.0, 0.74, 0.94)
		InteriorKitScript.add_solid_aabb(st_organ_glow, Vector3(-38.78, 1.62, cz_cab - 0.35), Vector3(-38.75, 1.72, cz_cab + 0.35), 1.0, 1.0, 1.0)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"DimmerVault_Cabinets_Col",
		Vector3(-39.75, 0.0, 16.4),
		Vector3(-38.75, 2.25, 24.6)
	)

	# --------------------------------------------------------------------------
	# G. Walkable Steel Backstage Stair (26.57 deg <= 29.0 deg) & Y=+8.50m Fly-Loft Catwalk
	# --------------------------------------------------------------------------
	# Enclose low space beneath Flight 1 & Mid-Landing (X in [-39.775, -36.75], Z in [-14.35, -3.0])
	# so ground floor maintains >= 3.2m headroom everywhere!
	for sw_i: int in range(6):
		var sz_lo: float = -14.35 + (float(sw_i) / 6.0) * 8.35
		var sz_hi: float = -14.35 + (float(sw_i + 1) / 6.0) * 8.35
		var sy_st: float = maxf(4.25 * (sz_lo - (-14.5)) / 8.50, 0.30)
		InteriorKitScript.add_solid_aabb(st_steel, Vector3(-39.75, 0.0, sz_lo), Vector3(-36.75, sy_st, sz_hi), 1.0, 0.72, 0.90)
	InteriorKitScript.add_solid_aabb(st_steel, Vector3(-39.75, 0.0, -6.0), Vector3(-36.75, 3.95, -3.0), 1.0, 0.72, 0.92)
	_add_understair_wedge_collider(
		col_root,
		"FlyLoft_UnderFlight1Skirt_Col",
		Vector3(-38.25, 0.0, -14.35),
		Vector3.BACK,
		3.00,
		8.35,
		4.15
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"FlyLoft_UnderMidLandingSkirt_Col",
		Vector3(-39.75, 0.0, -6.0),
		Vector3(-36.75, 3.95, -3.0)
	)

	# 1. Flight 1 (Y: 0.00 -> +4.25m, run = 8.50m, slope = 26.57 deg <= 29.0 deg)
	InteriorKitScript.add_stair_flight(
		buckets,
		col_root,
		"FlyLoft_Stair_Flight1",
		Vector3(-38.0, 0.0, -14.5),
		Vector3.BACK,
		2.40,
		4.25,
		8.50,
		mat_dark_metal,
		mat_dark_metal,
		true
	)

	# 2. Mid-Landing (Y = +4.25m, X in [-39.4, -36.6], Z in [-6.0, -3.0])
	_add_walkable_slab(
		buckets,
		col_root,
		"FlyLoft_Stair_MidLanding",
		-39.4,
		-36.6,
		-6.0,
		-3.0,
		4.25,
		0.30,
		mat_util_terrazzo,
		mat_ceil_loft
	)
	_add_guardrail(buckets, col_root, "FlyLoft_ML_RailEast", Vector3(-36.65, 4.25, -6.0), Vector3(-36.65, 4.25, -3.0), 1.10, true)
	_add_guardrail(buckets, col_root, "FlyLoft_ML_RailWest", Vector3(-39.35, 4.25, -6.0), Vector3(-39.35, 4.25, -3.0), 1.10, true)

	# 3. Flight 2 (Y: +4.25 -> +8.50m, run = 8.50m, slope = 26.57 deg <= 29.0 deg)
	InteriorKitScript.add_stair_flight(
		buckets,
		col_root,
		"FlyLoft_Stair_Flight2",
		Vector3(-38.0, 4.25, -3.0),
		Vector3.BACK,
		2.40,
		4.25,
		8.50,
		mat_dark_metal,
		mat_dark_metal,
		true
	)

	# 4. Upper West Landing (Y = +8.50m, X in [-39.4, -35.5], Z in [+5.5, +9.5])
	_add_walkable_slab(
		buckets,
		col_root,
		"FlyLoft_UpperWestLanding",
		-39.4,
		-35.5,
		5.5,
		9.5,
		8.50,
		0.28,
		mat_util_terrazzo,
		mat_ceil_loft
	)
	_add_guardrail(buckets, col_root, "FlyLoft_UWL_RailWest", Vector3(-39.35, 8.50, 5.5), Vector3(-39.35, 8.50, 9.5), 1.10, true)
	_add_guardrail(buckets, col_root, "FlyLoft_UWL_RailSouth", Vector3(-39.35, 8.50, 9.45), Vector3(-35.5, 8.50, 9.45), 1.10, true)
	_add_guardrail(buckets, col_root, "FlyLoft_UWL_RailNorthE", Vector3(-36.75, 8.50, 5.55), Vector3(-35.5, 8.50, 5.55), 1.10, true)
	_add_guardrail(buckets, col_root, "FlyLoft_UWL_RailEastN", Vector3(-35.55, 8.50, 5.55), Vector3(-35.55, 8.50, 6.05), 1.10, true)
	_add_guardrail(buckets, col_root, "FlyLoft_UWL_RailEastS", Vector3(-35.55, 8.50, 9.15), Vector3(-35.55, 8.50, 9.45), 1.10, true)

	# 5. Connecting Steel Bridge (Y = +8.50m, X in [-35.5, -28.5], Z in [+6.0, +9.2], width = 3.20m)
	_add_walkable_slab(
		buckets,
		col_root,
		"FlyLoft_ConnectingBridge",
		-35.5,
		-28.5,
		6.0,
		9.2,
		8.50,
		0.28,
		mat_util_terrazzo,
		mat_ceil_loft
	)
	_add_guardrail(buckets, col_root, "FlyLoft_Bridge_RailN", Vector3(-35.5, 8.50, 6.05), Vector3(-28.45, 8.50, 6.05), 1.10, true)
	_add_guardrail(buckets, col_root, "FlyLoft_Bridge_RailS", Vector3(-35.5, 8.50, 9.15), Vector3(-28.45, 8.50, 9.15), 1.10, true)

	# 6. Main Overhead Steel Fly-Loft Catwalk (Y = +8.50m, X in [-28.5, -25.2] -> 3.30m wide, Z in [-22.0, +16.0])
	_add_walkable_slab(
		buckets,
		col_root,
		"FlyLoft_MainCatwalk",
		-28.5,
		-25.2,
		-22.0,
		16.0,
		8.50,
		0.28,
		mat_util_terrazzo,
		mat_ceil_loft
	)
	# Cantilevered Steel Operator Console Alcove on West side of Main Catwalk (keeps full 3.11m catwalk clear!)
	_add_walkable_slab(
		buckets,
		col_root,
		"FlyLoft_ConsoleAlcove",
		-29.75,
		-28.5,
		-1.6,
		1.6,
		8.50,
		0.28,
		mat_util_terrazzo,
		mat_ceil_loft
	)

	# Structural steel side fascia beams along main catwalk & console alcove (flush with Y = 8.50m)
	InteriorKitScript.add_solid_aabb(st_steel, Vector3(-25.26, 8.16, -22.0), Vector3(-25.16, 8.50, 16.0), 1.0, 0.76, 0.94)
	InteriorKitScript.add_solid_aabb(st_steel, Vector3(-28.54, 8.16, -22.0), Vector3(-28.44, 8.50, -1.6), 1.0, 0.76, 0.94)
	InteriorKitScript.add_solid_aabb(st_steel, Vector3(-29.79, 8.16, -1.64), Vector3(-29.69, 8.50, 1.64), 1.0, 0.76, 0.94)
	InteriorKitScript.add_solid_aabb(st_steel, Vector3(-29.79, 8.16, -1.64), Vector3(-28.44, 8.50, -1.54), 1.0, 0.76, 0.94)
	InteriorKitScript.add_solid_aabb(st_steel, Vector3(-29.79, 8.16, 1.54), Vector3(-28.44, 8.50, 1.64), 1.0, 0.76, 0.94)
	InteriorKitScript.add_solid_aabb(st_steel, Vector3(-28.54, 8.16, 1.6), Vector3(-28.44, 8.50, 6.0), 1.0, 0.76, 0.94)
	InteriorKitScript.add_solid_aabb(st_steel, Vector3(-28.54, 8.16, 9.2), Vector3(-28.44, 8.50, 16.0), 1.0, 0.76, 0.94)

	_add_guardrail(buckets, col_root, "FlyLoft_Catwalk_RailEast", Vector3(-25.25, 8.50, -22.0), Vector3(-25.25, 8.50, 16.0), 1.10, true)
	_add_guardrail(buckets, col_root, "FlyLoft_Catwalk_RailNorth", Vector3(-28.5, 8.50, -21.95), Vector3(-25.2, 8.50, -21.95), 1.10, true)
	_add_guardrail(buckets, col_root, "FlyLoft_Catwalk_RailSouth", Vector3(-28.5, 8.50, 15.95), Vector3(-25.2, 8.50, 15.95), 1.10, true)
	_add_guardrail(buckets, col_root, "FlyLoft_Catwalk_RailWestN", Vector3(-28.45, 8.50, -22.0), Vector3(-28.45, 8.50, -1.55), 1.10, true)
	_add_guardrail(buckets, col_root, "FlyLoft_Alcove_RailNorth", Vector3(-29.70, 8.50, -1.55), Vector3(-28.45, 8.50, -1.55), 1.10, true)
	_add_guardrail(buckets, col_root, "FlyLoft_Alcove_RailWest", Vector3(-29.70, 8.50, -1.55), Vector3(-29.70, 8.50, 1.55), 1.10, true)
	_add_guardrail(buckets, col_root, "FlyLoft_Alcove_RailSouth", Vector3(-29.70, 8.50, 1.55), Vector3(-28.45, 8.50, 1.55), 1.10, true)
	_add_guardrail(buckets, col_root, "FlyLoft_Catwalk_RailWestMid", Vector3(-28.45, 8.50, 1.55), Vector3(-28.45, 8.50, 6.0), 1.10, true)
	_add_guardrail(buckets, col_root, "FlyLoft_Catwalk_RailWestS", Vector3(-28.45, 8.50, 9.2), Vector3(-28.45, 8.50, 16.0), 1.10, true)

	# Overhead theatrical fly-loft steel grid & scenic pipe battens at Y = +16.2..+19.2m (>= 7.7m clear above catwalk!)
	for bat_i: int in range(6):
		var bx_bat: float = -31.0 + float(bat_i) * 2.1
		var by_bat: float = 16.4 + float(bat_i % 2) * 1.4
		InteriorKitScript.add_solid_aabb(
			st_steel,
			Vector3(bx_bat - 0.06, by_bat - 0.06, -18.5),
			Vector3(bx_bat + 0.06, by_bat + 0.06, 18.5),
			1.0,
			0.78,
			0.95
		)


static func _build_cantilevered_balcony(
	buckets: InteriorKitScript.SurfaceBucketSet,
	col_root: Node3D,
	balc_name: String,
	x_front: float,
	x_rake_start: float,
	x_rake_end: float,
	y_front: float,
	y_rear: float,
	mat_aisle: Material,
	mat_carpet: Material,
	mat_soffit: Material,
	mat_trim: Material,
	mat_bronze: Material,
	mat_glow: Material
) -> void:
	# 1. Flat Side Vomitory Walkways (Z in [-26.0, -21.8] & [+21.8, +26.0], X in [x_front, 23.775])
	_add_walkable_slab(
		buckets,
		col_root,
		"%s_Vomitory_North" % balc_name,
		x_front,
		23.775,
		-26.0,
		-21.8,
		y_front,
		SLAB_THICKNESS,
		mat_aisle,
		mat_soffit,
		mat_trim
	)
	_add_walkable_slab(
		buckets,
		col_root,
		"%s_Vomitory_South" % balc_name,
		x_front,
		23.775,
		21.8,
		26.0,
		y_front,
		SLAB_THICKNESS,
		mat_aisle,
		mat_soffit,
		mat_trim
	)

	# 2. Flat Front Cantilevered Promenade Cross-Aisle (X in [x_front, x_rake_start], Z in [-21.8, +21.8])
	_add_walkable_slab(
		buckets,
		col_root,
		"%s_FrontPromenade" % balc_name,
		x_front,
		x_rake_start,
		-21.8,
		21.8,
		y_front,
		SLAB_THICKNESS,
		mat_aisle,
		mat_soffit,
		mat_trim
	)

	# 3. Sculpted Art Deco Plaster & Brass Front Fascia Parapet along X = x_front, Z in [-26.0, +26.0] (1.12m >= 1.05m!)
	var st_plaster: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_WALLS_PLASTER, mat_soffit)
	var st_trim: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_STONE_TRIM, mat_trim)
	var st_bronze: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_METAL_BRONZE, mat_bronze)
	var st_glow: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_GLASS_EMISSIVE, mat_glow)

	InteriorKitScript.add_solid_aabb(
		st_plaster,
		Vector3(x_front - 0.14, y_front - SLAB_THICKNESS, -26.0),
		Vector3(x_front + 0.18, y_front + 0.96, 26.0),
		1.0,
		0.84,
		0.98
	)
	InteriorKitScript.add_solid_aabb(
		st_trim,
		Vector3(x_front - 0.22, y_front + 0.88, -26.0),
		Vector3(x_front + 0.22, y_front + 1.04, 26.0),
		1.0,
		0.88,
		0.99
	)
	InteriorKitScript.add_solid_aabb(
		st_bronze,
		Vector3(x_front - 0.18, y_front + 1.04, -26.0),
		Vector3(x_front + 0.16, y_front + 1.12, 26.0),
		1.0,
		0.92,
		1.0
	)
	InteriorKitScript.add_solid_aabb(
		st_glow,
		Vector3(x_front - 0.20, y_front + 0.36, -24.5),
		Vector3(x_front - 0.14, y_front + 0.44, 24.5),
		1.0,
		1.0,
		1.0
	)
	InteriorKitScript.add_static_aabb_collider(
		col_root,
		"%s_FrontParapet_Col" % balc_name,
		Vector3(x_front - 0.18, y_front, -26.0),
		Vector3(x_front + 0.18, y_front + 1.12, 26.0)
	)

	# 4. Smooth Raked Balcony Bowl (X in [x_rake_start, x_rake_end], Z in [-21.8, +21.8])
	var run_len: float = x_rake_end - x_rake_start
	var rise_len: float = y_rear - y_front
	InteriorKitScript.add_static_convex_ramp_collider(
		col_root,
		"%s_RakedBowl_Col" % balc_name,
		Vector3(x_rake_start, y_front, 0.0),
		Vector3.RIGHT,
		43.6,
		run_len,
		rise_len,
		SLAB_THICKNESS
	)

	var rake_up_n: Vector3 = Vector3(-rise_len, run_len, 0.0).normalized()
	var rake_down_n: Vector3 = -rake_up_n
	var st_floor_aisle: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, mat_aisle)
	var st_floor_carpet: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_FLOORS, mat_carpet)
	var st_ceil_soffit: SurfaceTool = buckets.bucket(InteriorKitScript.BUCKET_CEILINGS, mat_soffit)
	var vc_top: Color = ArchPrimitivesScript.encode_vcolor(0.95, 0.02, 0.0, 0.0)
	var vc_bot: Color = ArchPrimitivesScript.encode_vcolor(0.90, 0.0, 0.0, 0.0)

	# Sloped aisles & carpet strips on top of balcony bowl
	var b_aisles: Array[Vector2] = [
		Vector2(-21.8, -21.1),
		Vector2(-14.45, -10.55),
		Vector2(-2.05, 2.05),
		Vector2(10.55, 14.45),
		Vector2(21.1, 21.8),
	]
	var b_carpets: Array[Vector2] = [
		Vector2(-21.1, -14.45),
		Vector2(-10.55, -2.05),
		Vector2(2.05, 10.55),
		Vector2(14.45, 21.1),
	]
	for baz: Vector2 in b_aisles:
		InteriorKitScript.emit_quad_facing(
			st_floor_aisle,
			Vector3(x_rake_start, y_front, baz.x),
			Vector3(x_rake_end, y_rear, baz.x),
			Vector3(x_rake_end, y_rear, baz.y),
			Vector3(x_rake_start, y_front, baz.y),
			rake_up_n,
			1.0,
			vc_top
		)
	for bcz: Vector2 in b_carpets:
		InteriorKitScript.emit_quad_facing(
			st_floor_carpet,
			Vector3(x_rake_start, y_front, bcz.x),
			Vector3(x_rake_end, y_rear, bcz.x),
			Vector3(x_rake_end, y_rear, bcz.y),
			Vector3(x_rake_start, y_front, bcz.y),
			rake_up_n,
			1.0,
			vc_top
		)
	# Sloped plaster underside soffit of the raked balcony bowl (maximizing headroom below!)
	InteriorKitScript.emit_quad_facing(
		st_ceil_soffit,
		Vector3(x_rake_start, y_front - SLAB_THICKNESS, 21.8),
		Vector3(x_rake_end, y_rear - SLAB_THICKNESS, 21.8),
		Vector3(x_rake_end, y_rear - SLAB_THICKNESS, -21.8),
		Vector3(x_rake_start, y_front - SLAB_THICKNESS, -21.8),
		rake_down_n,
		1.0,
		vc_bot
	)

	# 5. Flat Walkable Rear Balcony Cross-Aisle (X in [x_rake_end, 23.775], Z in [-21.8, +21.8])
	_add_walkable_slab(
		buckets,
		col_root,
		"%s_RearCrossAisle" % balc_name,
		x_rake_end,
		23.775,
		-21.8,
		21.8,
		y_rear,
		SLAB_THICKNESS,
		mat_aisle,
		mat_soffit,
		mat_trim
	)

	# 6. Side Step-Cheek Walls & 1.08m Guardrails separating Vomitories (Y = y_front) from Raked Bowl (Z = +-21.8)
	for v_s: float in [-1.0, 1.0]:
		var vtag: String = "N" if v_s < 0.0 else "S"
		var z_c_lo: float = -21.92 if v_s < 0.0 else 21.68
		var z_c_hi: float = -21.68 if v_s < 0.0 else 21.92
		var z_r_line: float = v_s * 21.80
		for seg_b: int in range(5):
			var sx0: float = x_rake_start + (float(seg_b) / 5.0) * run_len
			var sx1: float = x_rake_start + (float(seg_b + 1) / 5.0) * run_len
			var sy_hi: float = y_front + rise_len * ((0.5 * (sx0 + sx1) - x_rake_start) / run_len) + 0.05
			InteriorKitScript.add_solid_aabb(st_plaster, Vector3(sx0, y_front, z_c_lo), Vector3(sx1, sy_hi, z_c_hi), 1.0, 0.80, 0.96)
		InteriorKitScript.add_solid_aabb(st_plaster, Vector3(x_rake_end, y_front, z_c_lo), Vector3(23.775, y_rear + 0.05, z_c_hi), 1.0, 0.80, 0.96)
		InteriorKitScript.add_static_aabb_collider(
			col_root,
			"%s_VomCheekRear_%s" % [balc_name, vtag],
			Vector3(x_rake_end, y_front, z_c_lo),
			Vector3(23.775, y_rear + 0.05, z_c_hi)
		)
		_add_guardrail(
			buckets,
			col_root,
			"%s_VomRailSlope_%s" % [balc_name, vtag],
			Vector3(x_rake_start + 0.15, y_front + 0.03, z_r_line),
			Vector3(x_rake_end, y_rear, z_r_line),
			1.08
		)
		_add_guardrail(
			buckets,
			col_root,
			"%s_VomRailRear_%s" % [balc_name, vtag],
			Vector3(x_rake_end, y_rear, z_r_line),
			Vector3(23.75, y_rear, z_r_line),
			1.08
		)


# ==============================================================================
# 7. Batched 1,244 Burgundy Velvet Auditorium Seats (STRICTLY 1 MultiMeshInstance3D)
# ==============================================================================

static func _append_seat_row_bank(
	out_transforms: Array[Transform3D],
	seat_x: float,
	seat_y: float,
	z_start: float,
	z_end: float,
	seat_count: int
) -> void:
	if seat_count <= 0:
		return
	for i: int in range(seat_count):
		var t: float = float(i) / float(maxi(seat_count - 1, 1)) if seat_count > 1 else 0.5
		var seat_z: float = lerpf(z_start, z_end, t)
		var dir_to_stage: Vector3 = Vector3(-22.0 - seat_x, 0.0, -seat_z * 0.32).normalized()
		var right: Vector3 = Vector3.UP.cross(dir_to_stage).normalized()
		var seat_basis := Basis(right, Vector3.UP, dir_to_stage)
		out_transforms.append(Transform3D(seat_basis, Vector3(seat_x, seat_y, seat_z)))


static func _spawn_auditorium_seats(props_root: Node3D) -> MultiMeshInstance3D:
	var all_seats: Array[Transform3D] = []

	# 1. Orchestra Bowl: 16 rows x 50 seats/row = 800 seats
	for r_orch: int in range(16):
		var sx_o: float = -6.60 + float(r_orch) * 1.70
		var sy_o: float = 2.20 * ((sx_o - (-8.0)) / 28.0)
		_append_seat_row_bank(all_seats, sx_o, sy_o, -21.90, -14.90, 12)
		_append_seat_row_bank(all_seats, sx_o, sy_o, -10.10, -2.50, 13)
		_append_seat_row_bank(all_seats, sx_o, sy_o, 2.50, 10.10, 13)
		_append_seat_row_bank(all_seats, sx_o, sy_o, 14.90, 21.90, 12)

	# 2. Balcony 1: 6 rows x 46 seats/row = 276 seats
	for r_b1: int in range(6):
		var sx_b1: float = 10.90 + float(r_b1) * 1.72
		var sy_b1: float = 6.00 + 2.20 * ((sx_b1 - 10.0) / 10.5)
		_append_seat_row_bank(all_seats, sx_b1, sy_b1, -20.65, -14.90, 10)
		_append_seat_row_bank(all_seats, sx_b1, sy_b1, -10.10, -2.50, 13)
		_append_seat_row_bank(all_seats, sx_b1, sy_b1, 2.50, 10.10, 13)
		_append_seat_row_bank(all_seats, sx_b1, sy_b1, 14.90, 20.65, 10)

	# 3. Balcony 2: 4 rows x 42 seats/row = 168 seats
	for r_b2: int in range(4):
		var sx_b2: float = 15.05 + float(r_b2) * 1.68
		var sy_b2: float = 11.50 + 2.30 * ((sx_b2 - 14.2) / 6.8)
		_append_seat_row_bank(all_seats, sx_b2, sy_b2, -20.65, -14.90, 9)
		_append_seat_row_bank(all_seats, sx_b2, sy_b2, -10.10, -2.50, 12)
		_append_seat_row_bank(all_seats, sx_b2, sy_b2, 2.50, 10.10, 12)
		_append_seat_row_bank(all_seats, sx_b2, sy_b2, 14.90, 20.65, 9)

	var mmi: MultiMeshInstance3D = InteriorKitScript.spawn_prop_multimesh(
		props_root,
		"Elliott_AuditoriumSeats",
		&"auditorium_seat",
		all_seats,
		null,
		false
	)
	if is_instance_valid(mmi) and mmi is MultiMeshInstance3D:
		mmi.set_meta(&"seat_transforms", all_seats)
	return mmi


# ==============================================================================
# 8. Tier 2 Shadowless Distance-Faded Lighting (9 Light3D <= 12 Budget!)
# ==============================================================================

static func _build_tier2_lighting(lights_root: Node3D) -> void:
	var warm_gold := Color(1.0, 0.90, 0.72)
	var stage_amber := Color(1.0, 0.86, 0.66)
	var loft_cool := Color(0.86, 0.92, 1.0)

	# 3 Foyer Art Deco chandelier / cove fills
	InteriorKitScript.add_interior_light(lights_root, "Elliott_FoyerCenter_Omni", Vector3(35.0, 13.5, 0.0), warm_gold, 1.45, 24.0)
	InteriorKitScript.add_interior_light(lights_root, "Elliott_FoyerNorth_Omni", Vector3(35.0, 10.5, -19.5), warm_gold, 1.15, 18.0)
	InteriorKitScript.add_interior_light(lights_root, "Elliott_FoyerSouth_Omni", Vector3(35.0, 10.5, 19.5), warm_gold, 1.15, 18.0)

	# 3 Grand Auditorium house / balcony cove fills
	InteriorKitScript.add_interior_light(lights_root, "Elliott_HouseFront_Omni", Vector3(-4.0, 14.5, 0.0), warm_gold, 1.55, 28.0)
	InteriorKitScript.add_interior_light(lights_root, "Elliott_HouseMidNorth_Omni", Vector3(11.0, 15.0, -13.0), warm_gold, 1.20, 24.0)
	InteriorKitScript.add_interior_light(lights_root, "Elliott_HouseMidSouth_Omni", Vector3(11.0, 15.0, 13.0), warm_gold, 1.20, 24.0)

	# 2 Theatrical Proscenium Stage Spotlights washing the Maple Stage & Pit
	InteriorKitScript.add_interior_spot_light(
		lights_root,
		"Elliott_ProsceniumSpot_North",
		Vector3(-9.0, 15.5, -9.5),
		Vector3(-23.5, 1.0, -3.5),
		stage_amber,
		2.25,
		28.0,
		46.0
	)
	InteriorKitScript.add_interior_spot_light(
		lights_root,
		"Elliott_ProsceniumSpot_South",
		Vector3(-9.0, 15.5, 9.5),
		Vector3(-23.5, 1.0, 3.5),
		stage_amber,
		2.25,
		28.0,
		46.0
	)

	# 1 Backstage & Overhead Fly-Loft work light
	InteriorKitScript.add_interior_light(lights_root, "Elliott_FlyLoftWork_Omni", Vector3(-30.5, 11.5, 0.0), loft_cool, 1.25, 24.0)
