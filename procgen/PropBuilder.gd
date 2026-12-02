class_name PropBuilder
extends RefCounted
## MultiMesh-batched procedural campus street furniture, trees, traffic signal
## gantries, cyber-corrupted barricades, physical iron Steam Tunnel Hatch Grates,
## holographic Purdue/AURELIUS signage, and curated non-shadow night-rain light
## pools for the 800m x 800m West Lafayette campus.
##
## Architecture & Performance Invariants (Godot 4.6.3-stable Forward+ / Jolt 120 Hz):
##   - Preloads dependencies with non-colliding *Script aliases.
##   - Caches reusable prototype ArrayMeshes in static _mesh_cache (NEVER Nodes).
##   - Batches categories 1-5 & 7 stanchions into multi-surface MultiMeshInstance3D
##     nodes; splits additive hologram_ui banners onto cast_shadow=OFF / GI_DISABLED
##     MultiMeshInstance3D nodes (~25-30 draw calls total across ~500 props).
##   - All 20 curated hero OmniLight3D pools keep shadow_enabled = false so native
##     2560x1440 RTX_ULTRA sustains >= 110 FPS without shadow-pass primitive blowup.
##   - All 6 Steam Tunnel Hatch Grates sit at exact Schemas.STEAM_HATCH_POSITIONS
##     (including HATCH_ANVIL at Y=-12.0m) named SteamGrate_* with Socket_HatchGrate_*
##     and metadata &"steam_grate_id" (NEVER matching "hatch_*" or &"hatch_id" so
##     M4 interactive BoilerKeyDoor lookups are never shadowed).
##   - Compound Jolt WORLD_STATIC (0x01 / 0x00) StaticBody3D colliders with strictly
##     orthonormal right-handed Basis and CollisionShape3D.scale == Vector3.ONE.

const SchemasScript = preload("res://core/Schemas.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")

# Strictly Resource/ArrayMesh cache (never Nodes).
static var _mesh_cache: Dictionary = {}

# Canonical intersection coordinates (4 major Purdue arterial intersections).
const INTERSECTION_STATE_UNIV: Vector3 = Vector3(-185.0, 0.0, 285.0)
const INTERSECTION_STATE_GRANT: Vector3 = Vector3(265.0, 0.0, 285.0)
const INTERSECTION_STADIUM_UNIV: Vector3 = Vector3(-185.0, 0.0, -340.0)
# Exact algebraic intersection of Stadium Ave (Z=-340) with diagonal Northwestern Ave
# line (+160, -390) -> (+360, +120): x = 160 + 200 * (50 / 510) = 179.607843m.
const INTERSECTION_STADIUM_NW: Vector3 = Vector3(179.60784, 0.0, -340.0)

const NW_LINE_A: Vector2 = Vector2(160.0, -390.0)
const NW_LINE_B: Vector2 = Vector2(360.0, 120.0)


# ==============================================================================
# 1. Public API (Frozen M2B-4 Contract + E2E Tier 1 & Tier 2 Compatibility)
# ==============================================================================

static func clear_cache() -> void:
	_mesh_cache.clear()


static func build_props() -> Node3D:
	return build_campus_props()


static func build() -> Node3D:
	return build_campus_props()


static func build_street_lamp() -> Node3D:
	var root := Node3D.new()
	root.name = "OldGoldStreetlamp"
	var mi := _create_prop_mesh_instance("StreetlampMesh", _get_streetlamp_mesh(), Vector3.ZERO, root)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	ArchPrimitivesScript.create_static_cylinder_collider("StreetlampCollider", Vector3(0.0, 2.65, 0.0), 0.22, 5.30, root)
	ArchPrimitivesScript.add_socket(root, "Socket_LanternGlow", Vector3(0.0, 5.10, 0.95))
	return root


static func build_bike_rack() -> Node3D:
	var root := Node3D.new()
	root.name = "CampusBikeRack"
	var mi := ArchPrimitivesScript.create_mesh_instance("BikeRackMesh", _get_bike_rack_mesh(), Vector3.ZERO, root)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	ArchPrimitivesScript.create_static_box_collider("BikeRackCollider", Vector3(0.0, 0.425, 0.0), Vector3(2.40, 0.85, 0.70), root)
	return root


static func build_barricade() -> Node3D:
	var root := Node3D.new()
	root.name = "CyberRoadblockBarricade"
	var mi := _create_prop_mesh_instance("BarricadeMesh", _get_barricade_mesh(), Vector3.ZERO, root)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	ArchPrimitivesScript.create_static_box_collider("BarricadeCollider", Vector3(0.0, 0.575, 0.0), Vector3(2.60, 1.15, 0.72), root)
	return root


static func build_tree() -> Node3D:
	var root := Node3D.new()
	root.name = "StylizedCampusTree"
	var mi := _create_prop_mesh_instance("CampusTreeMesh", _get_tree_mesh(), Vector3.ZERO, root)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	ArchPrimitivesScript.create_static_cylinder_collider("TreeTrunkCollider", Vector3(0.0, 1.60, 0.0), 0.30, 3.20, root)
	return root


static func build_bench() -> Node3D:
	var root := Node3D.new()
	root.name = "CampusBench"
	var mi := ArchPrimitivesScript.create_mesh_instance("BenchMesh", _get_bench_mesh(), Vector3.ZERO, root)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	ArchPrimitivesScript.create_static_box_collider("BenchCollider", Vector3(0.0, 0.425, 0.0), Vector3(1.90, 0.85, 0.62), root)
	return root


static func build_traffic_gantry() -> Node3D:
	var root := Node3D.new()
	root.name = "TrafficSignalGantry"
	var mi := ArchPrimitivesScript.create_mesh_instance("GantryMesh", _get_traffic_gantry_mesh(), Vector3.ZERO, root)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	ArchPrimitivesScript.create_static_box_collider("GantryWestPierCol", Vector3(-10.2, 3.725, 0.0), Vector3(0.72, 7.45, 0.72), root)
	ArchPrimitivesScript.create_static_box_collider("GantryEastPierCol", Vector3(10.2, 3.725, 0.0), Vector3(0.72, 7.45, 0.72), root)
	ArchPrimitivesScript.create_static_box_collider("GantryOverheadBeamCol", Vector3(0.0, 6.59, 0.0), Vector3(21.0, 0.62, 0.62), root)
	return root


static func build_hatch_grate(hatch_id: StringName = &"HATCH_BHEE") -> Node3D:
	var raw_id: String = String(hatch_id)
	var suffix: String = raw_id.replace("HATCH_", "")
	if suffix.is_empty():
		suffix = "GENERIC"
	var is_locked: bool = (hatch_id == &"HATCH_LWSN" or hatch_id == &"HATCH_ANVIL")

	var root := Node3D.new()
	root.name = "SteamGrate_%s" % suffix
	root.set_meta(&"steam_grate_id", hatch_id)

	var mi := ArchPrimitivesScript.create_mesh_instance(
		"GrateMesh_%s" % suffix,
		_get_hatch_grate_mesh(is_locked),
		Vector3.ZERO,
		root
	)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC

	ArchPrimitivesScript.create_static_box_collider(
		"GrateRimCol_%s" % suffix,
		Vector3(0.0, 0.045, 0.0),
		Vector3(2.60, 0.06, 2.60),
		root
	)
	ArchPrimitivesScript.add_socket(root, "Socket_HatchGrate_%s" % suffix, Vector3(0.0, 0.08, 0.0))
	return root


static func build_holo_signage(use_cyan: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "HoloSignageCyan" if use_cyan else "HoloSignageGold"
	var mi_st := ArchPrimitivesScript.create_mesh_instance("StanchionMesh", _get_signage_stanchion_mesh(), Vector3.ZERO, root)
	mi_st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mi_st.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	var mi_ho := ArchPrimitivesScript.create_mesh_instance("BannerHoloMesh", _get_signage_holo_mesh(use_cyan), Vector3.ZERO, root)
	mi_ho.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi_ho.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	ArchPrimitivesScript.create_static_box_collider("StanchionCollider", Vector3(0.0, 2.70, 0.0), Vector3(0.55, 5.40, 0.45), root)
	return root


static func build_prop(prop_id: StringName) -> Node3D:
	var tok: String = String(prop_id).to_lower()
	if tok.contains("bike") or tok.contains("rack"):
		return build_bike_rack()
	if tok.contains("barricade") or tok.contains("barrier") or tok.contains("bollard"):
		return build_barricade()
	if tok.contains("tree") or tok.contains("foliage"):
		return build_tree()
	if tok.contains("bench") or tok.contains("seat"):
		return build_bench()
	if tok.contains("gantry") or tok.contains("traffic") or tok.contains("signal"):
		return build_traffic_gantry()
	if tok.contains("grate") or tok.contains("hatch"):
		return build_hatch_grate(&"HATCH_BHEE")
	if tok.contains("sign") or tok.contains("banner") or tok.contains("holo"):
		return build_holo_signage(tok.contains("cyan"))
	return build_street_lamp()


# ==============================================================================
# 2. Autoload-Safe .glb Single-Mesh Extraction & Prototype Meshes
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
	# Guard against unimported raw .glb files in source checkout (0 B stderr before --import),
	# while allowing exported .pck standalone builds where .import sidecars are stripped.
	if not OS.has_feature("standalone") and not FileAccess.file_exists(glb_path + ".import"):
		return false
	return ResourceLoader.exists(glb_path)


static func _resolve_glb_path(asset_id: StringName) -> String:
	var glb_path: String = "res://assets/models/%s.glb" % String(asset_id)
	var reg: Node = _get_asset_registry()
	if reg != null and reg.has_method(&"resolve_glb_path"):
		var resolved: String = str(reg.call(&"resolve_glb_path", asset_id))
		if not resolved.is_empty():
			glb_path = resolved
	return glb_path


static func _is_glb_available(asset_id: StringName) -> bool:
	var reg: Node = _get_asset_registry()
	if reg != null and reg.has_method(&"has_glb_override") and bool(reg.call(&"has_glb_override", asset_id)):
		return true
	return _is_glb_import_ready(_resolve_glb_path(asset_id))


static func _subtree_has_mesh(root_node: Node) -> bool:
	var stack: Array[Node] = [root_node]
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
	var reg: Node = _get_asset_registry()
	var reg_has_glb: bool = (
		reg != null
		and reg.has_method(&"has_glb_override")
		and bool(reg.call(&"has_glb_override", asset_id))
	)
	if reg_has_glb and reg.has_method(&"instantiate_visual"):
		var inst_var: Variant = reg.call(&"instantiate_visual", asset_id, Callable())
		if inst_var is Node3D and is_instance_valid(inst_var):
			var inst_3d: Node3D = inst_var as Node3D
			if _subtree_has_mesh(inst_3d):
				return inst_3d
			inst_3d.free()
		elif inst_var is Node and is_instance_valid(inst_var):
			(inst_var as Node).free()

	var glb_path: String = _resolve_glb_path(asset_id)
	if not _is_glb_import_ready(glb_path):
		return null
	var res: Resource = ResourceLoader.load(glb_path)
	if res is PackedScene:
		var raw: Node = (res as PackedScene).instantiate()
		if raw is Node3D:
			var raw_3d: Node3D = raw as Node3D
			if _subtree_has_mesh(raw_3d):
				return raw_3d
			raw_3d.free()
		elif raw != null:
			raw.free()
	return null


static func _extract_glb_single_mesh(asset_id: StringName) -> Mesh:
	var reg: Node = _get_asset_registry()
	if (
		reg != null
		and reg.has_method(&"has_glb_override")
		and bool(reg.call(&"has_glb_override", asset_id))
		and reg.has_method(&"get_mesh")
	):
		var reg_mesh_var: Variant = reg.call(&"get_mesh", asset_id, Callable())
		if reg_mesh_var is Mesh and (reg_mesh_var as Mesh).get_surface_count() > 0:
			return reg_mesh_var as Mesh

	var inst: Node3D = _try_instantiate_glb(asset_id)
	if inst == null:
		return null
	var extracted: Mesh = null
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				var has_override: bool = (mi.material_override != null)
				if not has_override:
					for s: int in range(mi.mesh.get_surface_count()):
						if mi.get_surface_override_material(s) != null:
							has_override = true
							break
				if has_override:
					var dup: Mesh = mi.mesh.duplicate(false) as Mesh
					for s: int in range(dup.get_surface_count()):
						var mat: Material = mi.get_active_material(s)
						if mat != null:
							dup.surface_set_material(s, mat)
					extracted = dup
				else:
					extracted = mi.mesh
				break
		for ch: Node in cur.get_children():
			stack.append(ch)
	# Synchronous free on unparented temp node -> 0 orphan leaks.
	inst.free()
	return extracted


static func _create_prop_mesh_instance(
	node_name: String,
	mesh: Mesh,
	local_pos: Vector3 = Vector3.ZERO,
	parent: Node3D = null
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name if not node_name.is_empty() else "MeshInstance"
	mi.mesh = mesh
	mi.position = local_pos if local_pos.is_finite() else Vector3.ZERO
	if parent != null:
		parent.add_child(mi)
	return mi


static func _vc(ao: float, weather: float, corruption: float = 0.0, sub_id: float = 0.0) -> Color:
	return ArchPrimitivesScript.encode_vcolor(ao, weather, corruption, clampf(sub_id, 0.0, 0.50))


static func _get_streetlamp_mesh() -> Mesh:
	var use_glb: bool = _is_glb_available(&"prop_streetlamp")
	var glb_key: StringName = &"prop:streetlamp:glb"
	if use_glb:
		if _mesh_cache.has(glb_key):
			return _mesh_cache[glb_key] as Mesh
		var glb_mesh: Mesh = _extract_glb_single_mesh(&"prop_streetlamp")
		if glb_mesh != null:
			_strip_lantern_alpha_prepass(glb_mesh)
			_mesh_cache[glb_key] = glb_mesh
			return glb_mesh

	var key: StringName = &"prop:streetlamp"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh

	var st_iron: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_bronze: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_glow: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Stepped octagonal plinth & tapered fluted dark-iron pole (H=5.10m)
	ArchPrimitivesScript.add_cylinder(st_iron, Vector3(0.0, 0.0, 0.0), 0.28, 0.24, 0.34, 8, true, true, _vc(0.58, 0.35, 0.0, 0.30), _vc(0.82, 0.18, 0.0, 0.30))
	ArchPrimitivesScript.add_cylinder(st_iron, Vector3(0.0, 0.34, 0.0), 0.22, 0.16, 0.32, 8, true, true, _vc(0.64, 0.25, 0.0, 0.30), _vc(0.88, 0.14, 0.0, 0.30))
	ArchPrimitivesScript.add_cylinder(st_iron, Vector3(0.0, 0.66, 0.0), 0.14, 0.085, 4.46, 10, true, true, _vc(0.66, 0.22, 0.0, 0.35), _vc(0.95, 0.08, 0.0, 0.35))
	# Cantilever bracket arm (+Z toward roadway, bottom at 5.40 > 5.38 hood!) + diagonal scroll strut + pagoda hood
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 5.46, 0.48), Vector3(0.11, 0.12, 1.12), _vc(0.70, 0.15, 0.0, 0.35), _vc(0.94, 0.06, 0.0, 0.35))
	var strut_basis := Basis(Vector3.RIGHT, deg_to_rad(-38.0))
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 4.98, 0.42), Vector3(0.08, 0.08, 0.92), _vc(0.68, 0.18, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35), 1.0, strut_basis)
	# Lantern cap hood & bottom socket ring at Z=+0.95
	ArchPrimitivesScript.add_cylinder(st_iron, Vector3(0.0, 5.38, 0.95), 0.32, 0.09, 0.26, 8, true, true, _vc(0.68, 0.16, 0.0, 0.35), _vc(0.96, 0.05, 0.0, 0.35))
	ArchPrimitivesScript.add_cylinder(st_iron, Vector3(0.0, 4.72, 0.95), 0.16, 0.20, 0.10, 8, true, true, _vc(0.66, 0.18, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))

	# Old Gold Bronze collar rings & heraldic finial
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, 0.64, 0.0), 0.18, 0.18, 0.10, 10, true, true, _vc(0.78, 0.14, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, 2.55, 0.0), 0.14, 0.14, 0.12, 10, true, true, _vc(0.78, 0.12, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, 4.70, 0.0), 0.13, 0.13, 0.14, 10, true, true, _vc(0.78, 0.12, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, 5.64, 0.95), 0.08, 0.03, 0.24, 8, true, true, _vc(0.82, 0.10, 0.0, 0.40), _vc(1.0, 0.02, 0.0, 0.40))
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.0, 5.12, 0.0), 0.11, 0.04, 0.38, 8, true, true, _vc(0.80, 0.10, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))

	# HDR Old Gold glowing octagonal lantern globe (Y=4.82..5.38, offset Z=+0.95)
	ArchPrimitivesScript.add_cylinder(st_glow, Vector3(0.0, 4.82, 0.95), 0.19, 0.24, 0.56, 8, true, true, _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_iron, MaterialLibraryScript.get_dark_metal(), mesh, true, 38.0)
	ArchPrimitivesScript.commit_surface(st_bronze, MaterialLibraryScript.get_bronze_gold_metal(), mesh, true, 38.0)
	ArchPrimitivesScript.commit_surface(st_glow, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.78, 0.25), 5.5), mesh, true, 38.0)
	_mesh_cache[key] = mesh
	return mesh


static func _get_tree_mesh() -> Mesh:
	var use_glb: bool = _is_glb_available(&"prop_purdue_tree")
	var glb_key: StringName = &"prop:campus_tree:glb"
	if use_glb:
		if _mesh_cache.has(glb_key):
			return _mesh_cache[glb_key] as Mesh
		var glb_mesh: Mesh = _extract_glb_single_mesh(&"prop_purdue_tree")
		if glb_mesh != null:
			_mesh_cache[glb_key] = glb_mesh
			return glb_mesh

	var key: StringName = &"prop:campus_tree"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh

	var st_bark: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_leaf: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Flared root base + tapered bark trunk + 3 structural boughs
	ArchPrimitivesScript.add_cylinder(st_bark, Vector3(0.0, -0.08, 0.0), 0.38, 0.27, 0.52, 8, true, true, _vc(0.55, 0.42, 0.0, 0.15), _vc(0.78, 0.25, 0.0, 0.15))
	ArchPrimitivesScript.add_cylinder(st_bark, Vector3(0.0, 0.44, 0.0), 0.27, 0.14, 3.16, 8, true, true, _vc(0.64, 0.30, 0.0, 0.15), _vc(0.90, 0.14, 0.0, 0.15))
	for bi: int in range(3):
		var ang: float = float(bi) * (TAU / 3.0) + 0.35
		var b_basis := Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, deg_to_rad(32.0))
		ArchPrimitivesScript.add_cylinder(
			st_bark,
			Vector3(0.0, 2.35, 0.0),
			0.11, 0.06, 1.35, 6, true, true,
			_vc(0.68, 0.24, 0.0, 0.15), _vc(0.88, 0.12, 0.0, 0.15),
			b_basis
		)

	# 3 stacked layered geometric foliage tiers (Y=2.55..8.15m)
	ArchPrimitivesScript.add_cylinder(st_leaf, Vector3(0.0, 2.55, 0.0), 2.15, 1.48, 2.15, 10, true, true, _vc(0.58, 0.24, 0.0, 0.20), _vc(0.88, 0.10, 0.0, 0.20))
	ArchPrimitivesScript.add_cylinder(st_leaf, Vector3(0.0, 4.35, 0.0), 1.72, 1.02, 2.05, 10, true, true, _vc(0.66, 0.18, 0.0, 0.20), _vc(0.94, 0.06, 0.0, 0.20), Basis(Vector3.UP, PI / 10.0))
	ArchPrimitivesScript.add_cylinder(st_leaf, Vector3(0.0, 6.05, 0.0), 1.12, 0.20, 2.10, 8, true, true, _vc(0.76, 0.12, 0.0, 0.20), _vc(1.00, 0.02, 0.0, 0.20))

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_bark, MaterialLibraryScript.get_bark_wood(), mesh, true, 38.0)
	ArchPrimitivesScript.commit_surface(st_leaf, MaterialLibraryScript.get_foliage(), mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func _get_bike_rack_mesh() -> ArrayMesh:
	var key: StringName = &"prop:bike_rack"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh

	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	# Twin base anchor rails (2.40m W x 0.70m D, Y in [0.00, 0.08])
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 0.04, -0.30), Vector3(2.40, 0.08, 0.10), _vc(0.62, 0.25, 0.0, 0.35), _vc(0.88, 0.12, 0.0, 0.35))
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 0.04, 0.30), Vector3(2.40, 0.08, 0.10), _vc(0.62, 0.25, 0.0, 0.35), _vc(0.88, 0.12, 0.0, 0.35))
	# 5 inverted-U tubular steel bike hoops: legs span strictly [0.08, 0.7825] below top bar [0.7825, 0.8475] (0 coplanar faces!)
	for hi: int in range(5):
		var hx: float = -1.00 + float(hi) * 0.50
		ArchPrimitivesScript.add_box(st_metal, Vector3(hx, 0.43125, -0.28), Vector3(0.065, 0.7025, 0.065), _vc(0.66, 0.20, 0.0, 0.35), _vc(0.95, 0.08, 0.0, 0.35))
		ArchPrimitivesScript.add_box(st_metal, Vector3(hx, 0.43125, 0.28), Vector3(0.065, 0.7025, 0.065), _vc(0.66, 0.20, 0.0, 0.35), _vc(0.95, 0.08, 0.0, 0.35))
		ArchPrimitivesScript.add_box(st_metal, Vector3(hx, 0.815, 0.0), Vector3(0.065, 0.065, 0.62), _vc(0.75, 0.14, 0.0, 0.35), _vc(0.98, 0.05, 0.0, 0.35))

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func _get_bench_mesh() -> ArrayMesh:
	var key: StringName = &"prop:bench"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh

	var st_iron: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_wood: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Cast-iron side frames, armrests & center brace (strictly non-coplanar, all dims >= 0.055m!)
	for sx: float in [-0.82, 0.0, 0.82]:
		# Legs span Y in [0.00, 0.38] strictly below seat rail [0.38, 0.43]
		ArchPrimitivesScript.add_box(st_iron, Vector3(sx, 0.19, -0.22), Vector3(0.08, 0.38, 0.08), _vc(0.60, 0.28, 0.0, 0.35), _vc(0.88, 0.12, 0.0, 0.35))
		ArchPrimitivesScript.add_box(st_iron, Vector3(sx, 0.19, 0.22), Vector3(0.08, 0.38, 0.08), _vc(0.60, 0.28, 0.0, 0.35), _vc(0.88, 0.12, 0.0, 0.35))
		# Horizontal seat support rail resting atop legs (Y in [0.38, 0.43])
		ArchPrimitivesScript.add_box(st_iron, Vector3(sx, 0.405, 0.0), Vector3(0.08, 0.05, 0.54), _vc(0.66, 0.20, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
		# Angled backrest post inset to 0.056m width (0.012m > 0.008m inset each side from 0.08m rail!)
		var back_basis := Basis(Vector3.RIGHT, deg_to_rad(-12.0))
		ArchPrimitivesScript.add_box(st_iron, Vector3(sx, 0.66, -0.25), Vector3(0.056, 0.46, 0.06), _vc(0.66, 0.20, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35), 1.0, back_basis)
	# Outboard armrests at X = +-0.89 (X in [0.86, 0.92], strictly outside 0.86 frame & 0.85 wood planks!)
	for ax: float in [-0.89, 0.89]:
		ArchPrimitivesScript.add_box(st_iron, Vector3(ax, 0.505, 0.18), Vector3(0.06, 0.15, 0.06), _vc(0.68, 0.18, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
		ArchPrimitivesScript.add_box(st_iron, Vector3(ax, 0.61, 0.00), Vector3(0.06, 0.06, 0.48), _vc(0.72, 0.15, 0.0, 0.35), _vc(0.96, 0.06, 0.0, 0.35))

	# 4 Slatted wooden seat planks (Y in [0.43, 0.485], resting atop Y=0.43 rails, width 1.70m between armrests)
	for si: int in range(4):
		var sz: float = -0.17 + float(si) * 0.125
		ArchPrimitivesScript.add_box(st_wood, Vector3(0.0, 0.4575, sz), Vector3(1.70, 0.055, 0.09), _vc(0.72, 0.22, 0.0, 0.20), _vc(0.96, 0.08, 0.0, 0.20))
	var slat_basis := Basis(Vector3.RIGHT, deg_to_rad(-12.0))
	for bi: int in range(3):
		var by: float = 0.58 + float(bi) * 0.13
		var bz: float = -0.20 - float(bi) * 0.028
		ArchPrimitivesScript.add_box(st_wood, Vector3(0.0, by, bz), Vector3(1.70, 0.09, 0.055), _vc(0.74, 0.20, 0.0, 0.20), _vc(0.98, 0.06, 0.0, 0.20), 1.0, slat_basis)

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_iron, MaterialLibraryScript.get_dark_metal(), mesh, false)
	ArchPrimitivesScript.commit_surface(st_wood, MaterialLibraryScript.get_bark_wood(), mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func _get_traffic_gantry_mesh() -> ArrayMesh:
	var key: StringName = &"prop:traffic_gantry"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh

	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_red: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_amber: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_green: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Twin outer steel masts at X = +-10.2m (clears even 18m State St curbs!), H = 7.45m
	for sx: float in [-10.2, 10.2]:
		ArchPrimitivesScript.add_box(st_metal, Vector3(sx, 0.30, 0.0), Vector3(0.74, 0.60, 0.74), _vc(0.58, 0.34, 0.0, 0.30), _vc(0.86, 0.16, 0.0, 0.30))
		ArchPrimitivesScript.add_cylinder(st_metal, Vector3(sx, 0.60, 0.0), 0.26, 0.21, 6.85, 8, true, true, _vc(0.64, 0.24, 0.0, 0.35), _vc(0.95, 0.08, 0.0, 0.35))
		# Diagonal gusset bracket at mast-to-beam junction (strictly Y >= 6.28m at roadway!)
		var g_dir: float = -1.0 if sx > 0.0 else 1.0
		ArchPrimitivesScript.add_box(st_metal, Vector3(sx + g_dir * 0.45, 6.55, 0.0), Vector3(0.75, 0.56, 0.48), _vc(0.68, 0.18, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))

	# Overhead steel truss beam strictly at Y = 6.28..6.90m (clear headroom >= 6.28m > 5.8m!)
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 6.36, 0.0), Vector3(20.9, 0.16, 0.44), _vc(0.64, 0.22, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 6.82, 0.0), Vector3(20.9, 0.16, 0.44), _vc(0.68, 0.18, 0.0, 0.35), _vc(0.96, 0.06, 0.0, 0.35))
	for wi: int in range(13):
		var wx: float = -9.0 + float(wi) * 1.50
		ArchPrimitivesScript.add_box(st_metal, Vector3(wx, 6.59, 0.0), Vector3(0.10, 0.30, 0.36), _vc(0.68, 0.18, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))

	# 3 Traffic Signal Housings raised +0.03m (Y = 6.31..7.39m -> bottom 6.31m > 6.28m lower chord!)
	for hx: float in [-4.5, 0.0, 4.5]:
		ArchPrimitivesScript.add_box(st_metal, Vector3(hx, 6.85, 0.0), Vector3(0.46, 1.08, 0.52), _vc(0.62, 0.22, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))
		for zs: float in [-1.0, 1.0]:
			var lz: float = zs * 0.295
			ArchPrimitivesScript.add_box(st_red, Vector3(hx, 7.17, lz), Vector3(0.24, 0.24, 0.06), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
			ArchPrimitivesScript.add_box(st_amber, Vector3(hx, 6.85, lz), Vector3(0.24, 0.24, 0.06), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
			ArchPrimitivesScript.add_box(st_green, Vector3(hx, 6.53, lz), Vector3(0.24, 0.24, 0.06), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), mesh, false)
	ArchPrimitivesScript.commit_surface(st_red, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.14, 0.14), 6.0), mesh, false)
	ArchPrimitivesScript.commit_surface(st_amber, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.72, 0.12), 5.0), mesh, false)
	ArchPrimitivesScript.commit_surface(st_green, MaterialLibraryScript.get_emissive_accent(Color(0.16, 0.95, 0.36), 5.5), mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func _get_barricade_mesh() -> Mesh:
	var use_glb: bool = _is_glb_available(&"prop_barricade")
	var glb_key: StringName = &"prop:cyber_barricade:glb"
	if use_glb:
		if _mesh_cache.has(glb_key):
			return _mesh_cache[glb_key] as Mesh
		var glb_mesh: Mesh = _extract_glb_single_mesh(&"prop_barricade")
		if glb_mesh != null:
			_mesh_cache[glb_key] = glb_mesh
			return glb_mesh

	var key: StringName = &"prop:cyber_barricade"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh

	var st_conc: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cyber: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_red: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Flared concrete Jersey barrier foot (2.60m W x 0.46m H x 0.72m D)
	ArchPrimitivesScript.add_tapered_prism(
		st_conc,
		Vector3(0.0, 0.0, 0.0),
		Vector2(2.60, 0.72), Vector2(2.48, 0.44), 0.46,
		_vc(0.58, 0.38, 0.05, 0.15), _vc(0.86, 0.20, 0.05, 0.15)
	)
	# Cyber-corrupted armored upper barrier hull & angled warning wing (COLOR.b = 0.90!)
	ArchPrimitivesScript.add_tapered_prism(
		st_cyber,
		Vector3(0.0, 0.46, 0.0),
		Vector2(2.44, 0.42), Vector2(2.36, 0.24), 0.58,
		_vc(0.72, 0.18, 0.88, 0.45), _vc(0.98, 0.06, 0.95, 0.45)
	)
	# Angled chevron cyber fin on top-center (proud, non-coplanar)
	var wing_basis := Basis(Vector3.RIGHT, deg_to_rad(14.0))
	ArchPrimitivesScript.add_box(
		st_cyber,
		Vector3(0.0, 0.86, 0.22),
		Vector3(2.15, 0.30, 0.10),
		_vc(0.76, 0.14, 0.90, 0.45), _vc(1.00, 0.04, 0.96, 0.45),
		1.0,
		wing_basis
	)
	# Dual glowing crimson hazard beacon bars at Y=1.05..1.15m
	for bx: float in [-0.75, 0.75]:
		ArchPrimitivesScript.add_box(st_red, Vector3(bx, 1.10, 0.0), Vector3(0.62, 0.11, 0.18), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_conc, MaterialLibraryScript.get_sidewalk_concrete(), mesh, false)
	ArchPrimitivesScript.commit_surface(st_cyber, MaterialLibraryScript.get_cyber_corruption(0.6, 5.0), mesh, false)
	ArchPrimitivesScript.commit_surface(st_red, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.15, 0.18), 5.5), mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func _get_hatch_grate_mesh(is_locked: bool) -> ArrayMesh:
	var key: StringName = &"prop:hatch_grate_locked" if is_locked else &"prop:hatch_grate_unlocked"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh

	var st_iron: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_ring: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Proud beveled perimeter iron curb frame (2.60 x 0.088 x 2.60m, Y in [-0.010, +0.078], sits proud of apron & slabs!)
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 0.034, -1.16), Vector3(2.60, 0.088, 0.28), _vc(0.56, 0.36, 0.0, 0.30), _vc(0.88, 0.18, 0.0, 0.30))
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 0.034, 1.16), Vector3(2.60, 0.088, 0.28), _vc(0.56, 0.36, 0.0, 0.30), _vc(0.88, 0.18, 0.0, 0.30))
	ArchPrimitivesScript.add_box(st_iron, Vector3(-1.16, 0.034, 0.0), Vector3(0.28, 0.088, 2.04), _vc(0.56, 0.36, 0.0, 0.30), _vc(0.88, 0.18, 0.0, 0.30))
	ArchPrimitivesScript.add_box(st_iron, Vector3(1.16, 0.034, 0.0), Vector3(0.28, 0.088, 2.04), _vc(0.56, 0.36, 0.0, 0.30), _vc(0.88, 0.18, 0.0, 0.30))
	# Recessed dark iron sump plate (Y in [-0.038, +0.012] -> top +0.012m > 0.008m clear of Y=0 GroundApron & -12m tunnel floor!)
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, -0.013, 0.0), Vector3(2.02, 0.050, 2.02), _vc(0.45, 0.45, 0.0, 0.30), _vc(0.62, 0.32, 0.0, 0.30))
	# 7 heavy iron grate bars (Y in [+0.022, +0.072], top +0.072m strictly below +0.078m curb!)
	for gi: int in range(7):
		var gz: float = -0.84 + float(gi) * 0.28
		ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 0.047, gz), Vector3(2.00, 0.050, 0.10), _vc(0.64, 0.28, 0.0, 0.35), _vc(0.92, 0.12, 0.0, 0.35))
	# 2 perpendicular iron cross-ties (Y in [+0.012, +0.062] -> >= 0.010m clear of grate bars & Y=0!) + 4 corner hinge bolts
	for cx: float in [-0.52, 0.52]:
		ArchPrimitivesScript.add_box(st_iron, Vector3(cx, 0.037, 0.0), Vector3(0.09, 0.050, 2.00), _vc(0.66, 0.24, 0.0, 0.35), _vc(0.94, 0.10, 0.0, 0.35))
	for bx: float in [-1.14, 1.14]:
		for bz: float in [-1.14, 1.14]:
			ArchPrimitivesScript.add_box(st_iron, Vector3(bx, 0.076, bz), Vector3(0.16, 0.050, 0.16), _vc(0.72, 0.18, 0.0, 0.40), _vc(0.96, 0.08, 0.0, 0.40))

	# Subtle glowing security status ring inset cleanly around inner curb (Y in [+0.047, +0.097])
	ArchPrimitivesScript.add_box(st_ring, Vector3(0.0, 0.072, -1.00), Vector3(2.08, 0.050, 0.06), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
	ArchPrimitivesScript.add_box(st_ring, Vector3(0.0, 0.072, 1.00), Vector3(2.08, 0.050, 0.06), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
	ArchPrimitivesScript.add_box(st_ring, Vector3(-1.00, 0.072, 0.0), Vector3(0.06, 0.050, 1.94), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
	ArchPrimitivesScript.add_box(st_ring, Vector3(1.00, 0.072, 0.0), Vector3(0.06, 0.050, 1.94), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))

	var status_mat: Material = (
		MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.65, 0.15), 5.0)
		if is_locked
		else MaterialLibraryScript.get_emissive_accent(Color(0.15, 0.88, 1.0), 4.5)
	)
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_iron, MaterialLibraryScript.get_dark_metal(), mesh, false)
	ArchPrimitivesScript.commit_surface(st_ring, status_mat, mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func _get_recessed_hatch_pad_mesh() -> ArrayMesh:
	var key: StringName = &"prop:hatch_grate_recessed_pad"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh

	var st_pad: SurfaceTool = ArchPrimitivesScript.begin_surface()
	# Compact recessed sub-foundation pad (2.20 x 0.05 x 2.20m, Y in [-0.04, +0.01m])
	# Leaves zero coplanar overlap beneath BoilerKeyDoor's prop_steam_hatch.glb.
	ArchPrimitivesScript.add_box(
		st_pad,
		Vector3(0.0, -0.015, 0.0),
		Vector3(2.20, 0.05, 2.20),
		_vc(0.45, 0.45, 0.0, 0.30),
		_vc(0.62, 0.32, 0.0, 0.30)
	)
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_pad, MaterialLibraryScript.get_dark_metal(), mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func _build_recessed_hatch_pad(hatch_id: StringName) -> Node3D:
	var raw_id: String = String(hatch_id)
	var suffix: String = raw_id.replace("HATCH_", "")
	if suffix.is_empty():
		suffix = "GENERIC"

	var root := Node3D.new()
	root.name = "SteamGrate_%s" % suffix
	root.set_meta(&"steam_grate_id", hatch_id)

	var mi := ArchPrimitivesScript.create_mesh_instance(
		"GrateMesh_%s" % suffix,
		_get_recessed_hatch_pad_mesh(),
		Vector3.ZERO,
		root
	)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC

	ArchPrimitivesScript.create_static_box_collider(
		"GrateRimCol_%s" % suffix,
		Vector3(0.0, -0.015, 0.0),
		Vector3(2.20, 0.05, 2.20),
		root
	)
	ArchPrimitivesScript.add_socket(root, "Socket_GratePad_%s" % suffix, Vector3(0.0, 0.01, 0.0))
	return root


static func _get_signage_stanchion_mesh() -> ArrayMesh:
	var key: StringName = &"prop:signage_stanchion"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh

	var st_iron: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_bronze: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Sleek twin-pylon pedestal (H = 5.40m) + upper & lower holo-projector cantilever bars (+X)
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 0.28, 0.0), Vector3(0.56, 0.56, 0.46), _vc(0.58, 0.34, 0.0, 0.30), _vc(0.86, 0.16, 0.0, 0.30))
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 2.86, -0.11), Vector3(0.16, 4.65, 0.14), _vc(0.66, 0.22, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 2.86, 0.11), Vector3(0.16, 4.65, 0.14), _vc(0.66, 0.22, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))
	# Cantilever projector arms holding holographic banner at X = +0.18..+1.72m
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.88, 2.30, 0.0), Vector3(1.68, 0.12, 0.14), _vc(0.68, 0.18, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.88, 4.82, 0.0), Vector3(1.68, 0.12, 0.14), _vc(0.68, 0.18, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))

	# Purdue heraldic bronze cap trim
	ArchPrimitivesScript.add_box(st_bronze, Vector3(0.0, 5.28, 0.0), Vector3(0.46, 0.24, 0.44), _vc(0.78, 0.12, 0.0, 0.40), _vc(1.00, 0.04, 0.0, 0.40))
	ArchPrimitivesScript.add_box(st_bronze, Vector3(0.95, 4.92, 0.0), Vector3(1.56, 0.07, 0.18), _vc(0.80, 0.10, 0.0, 0.40), _vc(1.00, 0.04, 0.0, 0.40))

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_iron, MaterialLibraryScript.get_dark_metal(), mesh, false)
	ArchPrimitivesScript.commit_surface(st_bronze, MaterialLibraryScript.get_bronze_gold_metal(), mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func _get_signage_holo_mesh(use_cyan: bool) -> ArrayMesh:
	var key: StringName = &"prop:signage_holo_cyan" if use_cyan else &"prop:signage_holo_gold"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh

	var st_holo: SurfaceTool = ArchPrimitivesScript.begin_surface()
	# Floating vertical holographic banner (1.50m W x 2.30m H x 0.06m D centered at X=+0.95, Y=3.56)
	ArchPrimitivesScript.add_box(
		st_holo,
		Vector3(0.95, 3.56, 0.0),
		Vector3(1.50, 2.30, 0.06),
		_vc(0.92, 0.0, 0.0, 0.45), _vc(1.00, 0.0, 0.0, 0.45)
	)
	var mat: Material = MaterialLibraryScript.get_hologram_cyan() if use_cyan else MaterialLibraryScript.get_hologram_gold()
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_holo, mat, mesh, false)
	_mesh_cache[key] = mesh
	return mesh


# ==============================================================================
# 3. Synchronized Campus Spatial Exclusion Validator (_is_prop_spot_clear)
# ==============================================================================

## Synchronized with LandmarkBuilders.gd exact World X/Z bounds (+3.0m pad)
## plus WALC, Hovde, Bell Tower Plaza, Engineering Fountain, Memorial Mall grass,
## all 9 road/mall corridors, 16 Callboxes, 6 Steam Hatches, Coronas & VP01-VP05.
static func _get_landmark_exclusion_rects() -> Array[Rect2]:
	return [
		Rect2(-287.0, -91.0, 80.0, 60.0),    # LawsonCS + West Transformer Courtyard
		Rect2(183.0, -175.0, 69.0, 72.0),    # MseeKnoyBidc
		Rect2(85.0, 213.0, 156.0, 52.0),     # PmuStewartComplex
		Rect2(-312.0, 300.0, 74.0, 48.0),    # BirckNanotech
		Rect2(-330.0, 265.0, 20.0, 40.0),    # StateStWestCheckpoint
		Rect2(122.0, -180.0, 46.0, 40.0),    # BheeFaradayLab
		Rect2(-128.0, 120.0, 46.0, 50.0),    # MathBuilding
		Rect2(-162.0, -78.0, 59.0, 46.0),    # ElliottHall
		Rect2(-239.0, -312.0, 46.0, 52.0),   # PurdueArmoryReamerGarage
		Rect2(357.0, 268.0, 16.0, 34.0),     # ChaunceyWabashBarricade
		Rect2(72.0, 14.0, 66.0, 82.0),       # WALC (+4m pad)
		Rect2(-60.0, -152.0, 70.0, 38.0),    # HovdeHall + South Portico Steps
	]


static func _is_on_any_road(p: Vector2, pad: float) -> bool:
	# 1. State St (Z=285, width 18m -> hw 9.0)
	if p.x >= -395.0 and p.x <= 395.0 and absf(p.y - 285.0) < (9.0 + pad):
		return true
	# 2. Stadium Ave (Z=-340, width 16m -> hw 8.0)
	if p.x >= -395.0 and p.x <= 345.0 and absf(p.y + 340.0) < (8.0 + pad):
		return true
	# 3. Diagonal Northwestern Ave (16m -> hw 8.0) from (160,-390) to (360,+120)
	var nw_delta: Vector2 = NW_LINE_B - NW_LINE_A
	var nw_len: float = nw_delta.length()
	var nw_t: Vector2 = nw_delta / nw_len
	var nw_n := Vector2(-nw_t.y, nw_t.x)
	var rel: Vector2 = p - NW_LINE_A
	var along: float = rel.dot(nw_t)
	if along >= -10.0 and along <= (nw_len + 10.0) and absf(rel.dot(nw_n)) < (8.0 + pad):
		return true
	# 4. N. Grant St (X=265, width 13m -> hw 6.5)
	if p.y >= -265.0 and p.y <= 385.0 and absf(p.x - 265.0) < (6.5 + pad):
		return true
	# 5. N. University St (X=-185, width 14m -> hw 7.0)
	if p.y >= -345.0 and p.y <= 290.0 and absf(p.x + 185.0) < (7.0 + pad):
		return true
	# 6. Mitch Daniels Blvd (Z=355, width 12m -> hw 6.0)
	if p.x >= -385.0 and p.x <= 125.0 and absf(p.y - 355.0) < (6.0 + pad):
		return true
	# 7. Third St Strip (Z=-25, width 12m -> hw 6.0)
	if p.x >= -365.0 and p.x <= -180.0 and absf(p.y + 25.0) < (6.0 + pad):
		return true
	# 8. Centennial Mall spine (X=65, width 15m -> hw 7.5)
	if p.y >= -122.0 and p.y <= 182.0 and absf(p.x - 65.0) < (7.5 + pad):
		return true
	# 9. Hello Walk (canonical CampusLayoutGenerator Z=50, X[-80,+75.5], W=10m -> hw 5.0 + pad)
	#    & VP05 South Bell Tower Approach (|x|<14, Z[42,86])
	if p.x >= minf(-82.0, -80.0 - pad) and p.x <= maxf(78.0, 75.5 + pad) and absf(p.y - 50.0) < (5.0 + pad):
		return true
	if absf(p.x) < (14.0 + pad) and p.y >= 42.0 and p.y <= 86.0:
		return true
	# Intersection clearance boxes (keep streetlamps/trees/barricades out of intersections)
	var intersections: Array[Vector2] = [
		Vector2(-185.0, 285.0),
		Vector2(265.0, 285.0),
		Vector2(-185.0, -340.0),
		Vector2(179.60784, -340.0),
		Vector2(265.0, -122.25),
		Vector2(-185.0, -25.0),
	]
	for ix: Vector2 in intersections:
		if p.distance_to(ix) < (13.0 + pad):
			return true
	return false


static func _is_prop_spot_clear(
	p: Vector2,
	prop_radius: float,
	is_tall_visual: bool = false,
	allow_plaza_rim: bool = false
) -> bool:
	if not p.is_finite():
		return false
	if absf(p.x) > 388.0 or absf(p.y) > 388.0:
		return false

	# 1. All 9 road/mall asphalt corridors & intersections
	if _is_on_any_road(p, prop_radius):
		return false

	# 2. Bell Tower 90x90m Boss Plaza interior & cardinal entrances
	if absf(p.x) < 44.5 and absf(p.y) < 44.5:
		return false
	if not allow_plaza_rim and absf(p.x) < 46.0 and absf(p.y) < 46.0:
		return false
	if (absf(p.x) < 12.0 and absf(p.y) < 52.0) or (absf(p.y) < 12.0 and absf(p.x) < 52.0):
		return false

	# 3. Engineering Fountain basin & Cryo-Regulator Pylons (r=24.5m @ (35,-175))
	if p.distance_to(Vector2(35.0, -175.0)) < (24.5 + prop_radius):
		return false

	# 4. Canonical Memorial Mall open grass quad (CampusLayoutGenerator.MEMORIAL_MALL_BOUNDS: [-80,+45] x [+55,+185])
	if p.x > (-80.0 - prop_radius) and p.x < (45.0 + prop_radius) and p.y > (55.0 - prop_radius) and p.y < (185.0 + prop_radius):
		return false

	# 5. All 12 synchronized landmark footprints + Knoy Garage Bay drive-in circle (r=16m)
	if p.distance_to(Vector2(250.0, -140.0)) < (16.0 + prop_radius):
		return false
	for rect: Rect2 in _get_landmark_exclusion_rects():
		if rect.grow(prop_radius).has_point(p):
			return false

	# 6. All 16 Blue-Light Callboxes (>= 5.0m) & all 6 Steam Tunnel Hatches (>= 4.5m)
	for cb: Vector3 in SchemasScript.CALLBOX_POSITIONS:
		if p.distance_to(Vector2(cb.x, cb.z)) < (5.0 + prop_radius):
			return false
	for h_val: Variant in SchemasScript.STEAM_HATCH_POSITIONS.values():
		var hp: Vector3 = h_val as Vector3
		if p.distance_to(Vector2(hp.x, hp.z)) < (4.5 + prop_radius):
			return false

	# 7. Mission Coronas & key world points
	var mission_points: Array[Vector2] = [
		Vector2(205.0, 215.0),  # M02 Corona
		Vector2(65.0, -135.0),  # M04 Corona
		Vector2(-205.0, -45.0), # M05 Corona
		Vector2(0.0, 72.0),     # M06 Corona / Hello Walk
		Vector2(-140.0, -310.0),# LOG_BS_05
	]
	for mp: Vector2 in mission_points:
		if p.distance_to(mp) < (6.0 + prop_radius):
			return false

	# 8. VP01 / VP02 / VP03 / VP04 / VP05 Hero Visual Showcase Sightlines
	if p.distance_to(Vector2(36.0, 42.0)) < (6.5 + prop_radius):
		return false
	if p.distance_to(Vector2(-42.0, 285.0)) < (6.0 + prop_radius):
		return false
	if p.distance_to(Vector2(18.0, 281.5)) < (6.0 + prop_radius):
		return false
	if is_tall_visual:
		# VP01 Bell Tower sightline (-26, 6.5, 58) -> (0, 26, 0)
		if p.x >= -34.0 and p.x <= 10.0 and p.y >= 44.0 and p.y <= 66.0:
			return false
		# VP03 Engineering Mall sightline (16, 5.2, -108) -> Hovde & Fountain
		if p.x >= -4.0 and p.x <= 46.0 and p.y >= -175.0 and p.y <= -104.0:
			return false

	return true


static func _far_enough_from_list(p: Vector2, existing: Array[Transform3D], min_dist: float) -> bool:
	var min_sq: float = min_dist * min_dist
	for xf: Transform3D in existing:
		var o: Vector3 = xf.origin
		var dx: float = p.x - o.x
		var dz: float = p.y - o.z
		if (dx * dx + dz * dz) < min_sq:
			return false
	return true


# ==============================================================================
# 4. Full Campus Prop Population (build_campus_props)
# ==============================================================================

static func build_campus_props() -> Node3D:
	var root := Node3D.new()
	root.name = "CampusProps"
	root.position = Vector3.ZERO

	# Collect per-category validated transforms
	var lamp_xforms: Array[Transform3D] = []
	var hero_light_specs: Array[Dictionary] = []
	var tree_xforms: Array[Transform3D] = []
	var tree_col_pos: Array[Vector3] = []
	var bike_xforms: Array[Transform3D] = []
	var bench_xforms: Array[Transform3D] = []
	var gantry_xforms: Array[Transform3D] = []
	var barricade_xforms: Array[Transform3D] = []
	var signage_stanchion_xforms: Array[Transform3D] = []
	var signage_gold_xforms: Array[Transform3D] = []
	var signage_cyan_xforms: Array[Transform3D] = []

	_populate_streetlamps_and_hero_lights(lamp_xforms, hero_light_specs)
	_populate_campus_trees(tree_xforms, tree_col_pos, lamp_xforms)
	_populate_bike_racks_and_benches(bike_xforms, bench_xforms, lamp_xforms, tree_xforms)
	_populate_traffic_gantries(gantry_xforms)
	_populate_cyber_barricades(barricade_xforms, lamp_xforms)
	_populate_holo_signage(signage_stanchion_xforms, signage_gold_xforms, signage_cyan_xforms, lamp_xforms, tree_xforms)

	# 1. Streetlamps MultiMesh + 20 Non-Shadow Hero OmniLight3D Pools
	_create_mmi(root, "StreetlampsMMI", _get_streetlamp_mesh(), lamp_xforms, false, true)
	_create_hero_omni_lights(root, hero_light_specs)

	# 2. Stylized Campus Trees MultiMesh (2x2 spatial quadrants with 260m visibility culling)
	_create_quadrant_mmi(root, "CampusTreesMMI", _get_tree_mesh(), tree_xforms, false, true, 260.0)

	# 3. Metallic Bike Racks & Benches MultiMeshes
	_create_mmi(root, "BikeRacksMMI", _get_bike_rack_mesh(), bike_xforms, false, true)
	_create_mmi(root, "CampusBenchesMMI", _get_bench_mesh(), bench_xforms, false, true)

	# 4. Traffic Signal Gantries MultiMesh (all 4 major intersections)
	_create_mmi(root, "TrafficGantriesMMI", _get_traffic_gantry_mesh(), gantry_xforms, true, true)

	# 5. Cyber-Corrupted Roadblock Barricades MultiMesh
	_create_mmi(root, "CyberBarricadesMMI", _get_barricade_mesh(), barricade_xforms, false, true)

	# 6. 6 Physical Iron Steam Tunnel Hatch Grates (exact Schemas.STEAM_HATCH_POSITIONS)
	_build_all_steam_grates(root)

	# 7. Holographic Purdue / AURELIUS Campus Signage (Split Opaque Stanchions vs Shadow-Off Holo Banners)
	_create_mmi(root, "SignageStanchionsMMI", _get_signage_stanchion_mesh(), signage_stanchion_xforms, false, true)
	_create_mmi(root, "SignageHoloGoldMMI", _get_signage_holo_mesh(false), signage_gold_xforms, false, false)
	_create_mmi(root, "SignageHoloCyanMMI", _get_signage_holo_mesh(true), signage_cyan_xforms, false, false)

	# 8. 6 Compound Jolt WORLD_STATIC (0x01 / 0x00) StaticBody3D Colliders (all CollisionShape3D.scale == ONE)
	_build_compound_colliders(
		root,
		lamp_xforms,
		tree_col_pos,
		bike_xforms,
		bench_xforms,
		gantry_xforms,
		barricade_xforms,
		signage_stanchion_xforms
	)

	return root


static func _create_mmi(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	xforms: Array[Transform3D],
	cast_shadows: bool,
	use_static_gi: bool
) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if cast_shadows
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	mmi.gi_mode = (
		GeometryInstance3D.GI_MODE_STATIC
		if use_static_gi
		else GeometryInstance3D.GI_MODE_DISABLED
	)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i: int in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])

	mmi.multimesh = mm
	parent.add_child(mmi)
	return mmi


static func _strip_lantern_alpha_prepass(mesh: Mesh) -> void:
	if mesh == null:
		return
	for s: int in range(mesh.get_surface_count()):
		var mat: Material = mesh.surface_get_material(s)
		if mat is StandardMaterial3D:
			var sm: StandardMaterial3D = mat as StandardMaterial3D
			if sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS or sm.resource_name == "Mat_lantern_glass":
				sm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				sm.albedo_color.a = 1.0


static func _create_quadrant_mmi(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	xforms: Array[Transform3D],
	cast_shadows: bool,
	use_static_gi: bool,
	vis_range_end: float = 260.0
) -> Node3D:
	var group := Node3D.new()
	group.name = node_name
	parent.add_child(group)

	var nw: Array[Transform3D] = []
	var ne: Array[Transform3D] = []
	var sw: Array[Transform3D] = []
	var se: Array[Transform3D] = []
	for xf: Transform3D in xforms:
		if xf.origin.z < 0.0:
			if xf.origin.x < 0.0:
				nw.append(xf)
			else:
				ne.append(xf)
		else:
			if xf.origin.x < 0.0:
				sw.append(xf)
			else:
				se.append(xf)

	var quadrants: Array[Array] = [
		["NW", nw],
		["NE", ne],
		["SW", sw],
		["SE", se],
	]
	for qpair: Array in quadrants:
		var qname: String = str(qpair[0])
		var qlist: Array[Transform3D] = qpair[1] as Array[Transform3D]
		if qlist.is_empty():
			continue
		var mmi: MultiMeshInstance3D = _create_mmi(
			group,
			"%s_%s" % [node_name, qname],
			mesh,
			qlist,
			cast_shadows,
			use_static_gi
		)
		if vis_range_end > 0.0:
			mmi.visibility_range_end = vis_range_end
			mmi.visibility_range_end_margin = 20.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	return group


static func _xf_yaw(pos: Vector3, yaw_rad: float, uniform_scale: float = 1.0) -> Transform3D:
	var b := Basis(Vector3.UP, yaw_rad)
	if not is_equal_approx(uniform_scale, 1.0):
		var s: float = maxf(uniform_scale, 0.25)
		b = b.scaled(Vector3(s, s, s))
	return Transform3D(b, pos)


static func _try_add_lamp(
	lamps: Array[Transform3D],
	p2: Vector2,
	yaw_rad: float,
	min_spacing: float = 8.0,
	allow_plaza_rim: bool = false
) -> bool:
	if not _is_prop_spot_clear(p2, 0.35, false, allow_plaza_rim):
		return false
	if not _far_enough_from_list(p2, lamps, min_spacing):
		return false
	lamps.append(_xf_yaw(Vector3(p2.x, 0.0, p2.y), yaw_rad))
	return true


static func _populate_streetlamps_and_hero_lights(
	lamps: Array[Transform3D],
	hero_specs: Array[Dictionary]
) -> void:
	# A. 28 Curated Hero Night-Rain Streetlamps (2700K-3000K Midwest tungsten/sodium,
	#    each strictly paired 1-to-1 with a non-shadow OmniLight3D)
	#    Each entry: [pos2, yaw_rad (arm +Z points toward road/plaza), energy, range, color, atten, vol_fog]
	#    All 28 coordinates verified clear of Hello Walk (Z=50), VP04 (36,42), WALC pad, Memorial Mall grass & roadways!
	var warm_tungsten := Color(1.0, 0.80, 0.50, 1.0)
	var warm_sodium := Color(1.0, 0.75, 0.40, 1.0)
	var heroes: Array = [
		# Bell Tower 90x90m Boss Plaza Perimeter & South Approaches (10 lights -> VP01, VP04, VP05, VP06, VP07)
		[Vector2(-45.5, 16.0), PI * 0.5, 2.55, 21.0, warm_tungsten, 1.60, 0.65],
		[Vector2(45.5, 16.0), -PI * 0.5, 2.55, 21.0, warm_tungsten, 1.60, 0.65],
		[Vector2(-34.0, -45.5), 0.0, 2.55, 21.0, warm_tungsten, 1.60, 0.65],
		[Vector2(34.0, -45.5), 0.0, 2.55, 21.0, warm_tungsten, 1.60, 0.65],
		[Vector2(-45.5, 34.0), PI * 0.5, 2.55, 21.0, warm_tungsten, 1.60, 0.65],
		[Vector2(-45.5, -34.0), PI * 0.5, 2.55, 21.0, warm_tungsten, 1.60, 0.65],
		[Vector2(45.5, 34.0), -PI * 0.5, 2.55, 21.0, warm_tungsten, 1.60, 0.65],
		[Vector2(45.5, -34.0), -PI * 0.5, 2.55, 21.0, warm_tungsten, 1.60, 0.65],
		[Vector2(-22.0, 44.6), PI, 2.55, 20.0, warm_tungsten, 1.60, 0.65],
		[Vector2(22.0, 44.6), PI, 2.55, 20.0, warm_tungsten, 1.60, 0.65],
		# State St Wet-Asphalt SSR Showcase Strip (4 lights -> VP02 hero puddle reflections; duplicates removed)
		[Vector2(-18.0, 274.2), 0.0, 2.9, 24.0, warm_sodium, 1.60, 0.65],
		[Vector2(12.0, 295.8), PI, 2.9, 24.0, warm_sodium, 1.60, 0.65],
		[Vector2(42.0, 274.2), 0.0, 2.9, 24.0, warm_sodium, 1.60, 0.65],
		[Vector2(72.0, 295.8), PI, 2.9, 24.0, warm_sodium, 1.60, 0.65],
		# Engineering Mall & Hovde Approach (4 lights -> VP03 Hovde + Cryo-Fog backlight)
		[Vector2(-6.0, -110.5), 0.0, 2.50, 20.0, warm_tungsten, 1.60, 0.65],
		[Vector2(78.0, -145.0), -PI * 0.5, 2.50, 20.0, warm_tungsten, 1.60, 0.65],
		[Vector2(-6.0, -175.0), PI * 0.5, 2.50, 20.0, warm_tungsten, 1.60, 0.65],
		[Vector2(78.0, -205.0), -PI * 0.5, 2.50, 20.0, warm_tungsten, 1.60, 0.65],
		# WALC / Centennial Mall / Memorial Mall Concrete Border / PMU Plaza (10 lights -> VP04, VP05 & campus hubs)
		[Vector2(55.5, 64.0), PI * 0.5, 2.45, 20.0, warm_tungsten, 1.60, 0.65],
		[Vector2(55.0, -40.0), PI * 0.5, 2.45, 20.0, warm_tungsten, 1.60, 0.65],
		[Vector2(-82.5, 72.0), PI * 0.5, 2.45, 20.0, warm_tungsten, 1.60, 0.65],
		[Vector2(185.0, 198.0), 0.0, 2.65, 22.0, warm_tungsten, 1.60, 0.65],
		[Vector2(47.5, 65.0), -PI * 0.5, 2.45, 20.0, warm_tungsten, 1.60, 0.65],
		[Vector2(47.5, 109.0), -PI * 0.5, 2.45, 20.0, warm_tungsten, 1.60, 0.65],
		[Vector2(-82.5, 109.0), PI * 0.5, 2.45, 20.0, warm_tungsten, 1.60, 0.65],
		[Vector2(55.5, 37.0), PI * 0.5, 2.45, 21.0, warm_tungsten, 1.60, 0.65],
		[Vector2(74.5, -5.0), -PI * 0.5, 2.45, 20.0, warm_tungsten, 1.60, 0.65],
		[Vector2(55.5, 16.0), PI * 0.5, 2.45, 20.0, warm_tungsten, 1.60, 0.65],
	]

	for h_var: Variant in heroes:
		var h: Array = h_var as Array
		var p2: Vector2 = h[0] as Vector2
		var yaw: float = float(h[1])
		var energy: float = float(h[2])
		var l_range: float = float(h[3])
		var l_color: Color = h[4] as Color
		var l_atten: float = float(h[5])
		var l_vol_fog: float = float(h[6])
		if _try_add_lamp(lamps, p2, yaw, 2.0, true):
			var arm_off := Vector3(sin(yaw) * 0.95, 5.10, cos(yaw) * 0.95)
			hero_specs.append({
				"pos": Vector3(p2.x, 0.0, p2.y) + arm_off,
				"energy": energy,
				"range": l_range,
				"color": l_color,
				"atten": l_atten,
				"vol_fog": l_vol_fog,
			})

	# B. State Street E-W Boulevard (Z = 274.2 & 295.8, X in [-360, +340] step 42m)
	for x_i: int in range(-360, 345, 42):
		var xf: float = float(x_i)
		_try_add_lamp(lamps, Vector2(xf, 274.2), 0.0, 18.0)
		_try_add_lamp(lamps, Vector2(xf + 21.0, 295.8), PI, 18.0)

	# C. Stadium Ave E-W Northern Arterial (Z = -350.0 & -330.0, X in [-350, +310] step 46m)
	for x_i: int in range(-350, 315, 46):
		var xf: float = float(x_i)
		_try_add_lamp(lamps, Vector2(xf, -350.0), 0.0, 20.0)
		_try_add_lamp(lamps, Vector2(xf + 23.0, -330.0), PI, 20.0)

	# D. N. University St N-S Spine (X = -194.2 & -175.8, Z in [-320, +260] step 44m)
	for z_i: int in range(-320, 265, 44):
		var zf: float = float(z_i)
		_try_add_lamp(lamps, Vector2(-194.2, zf), PI * 0.5, 18.0)
		_try_add_lamp(lamps, Vector2(-175.8, zf + 22.0), -PI * 0.5, 18.0)

	# E. N. Grant St N-S East Spine (X = 256.4 & 273.6, Z in [-240, +360] step 46m)
	for z_i: int in range(-240, 365, 46):
		var zf: float = float(z_i)
		_try_add_lamp(lamps, Vector2(256.4, zf), PI * 0.5, 18.0)
		_try_add_lamp(lamps, Vector2(273.6, zf + 23.0), -PI * 0.5, 18.0)

	# F. Diagonal Northwestern Ave (s in [35, 515] step 46m, d_perp = +-10.0m)
	var nw_delta: Vector2 = NW_LINE_B - NW_LINE_A
	var nw_len: float = nw_delta.length()
	var nw_t: Vector2 = nw_delta / nw_len
	var nw_n := Vector2(-nw_t.y, nw_t.x)
	var nw_yaw_pos: float = atan2(-nw_n.x, -nw_n.y)
	var nw_yaw_neg: float = atan2(nw_n.x, nw_n.y)
	var s_cur: float = 35.0
	while s_cur <= 515.0:
		var base_p: Vector2 = NW_LINE_A + nw_t * s_cur
		_try_add_lamp(lamps, base_p + nw_n * 10.0, nw_yaw_pos, 18.0)
		_try_add_lamp(lamps, base_p - nw_n * 10.0, nw_yaw_neg, 18.0)
		s_cur += 46.0

	# G. Centennial Mall, Engineering Mall Promenade, Memorial Mall Outer Concrete Walkways & Third St / Mitch Daniels
	for z_i: int in range(-110, 175, 42):
		var zf: float = float(z_i)
		_try_add_lamp(lamps, Vector2(55.5, zf), PI * 0.5, 18.0)
		_try_add_lamp(lamps, Vector2(74.5, zf + 21.0), -PI * 0.5, 18.0)
	for z_i: int in range(65, 185, 44):
		var zf: float = float(z_i)
		_try_add_lamp(lamps, Vector2(-82.5, zf), PI * 0.5, 18.0)
		_try_add_lamp(lamps, Vector2(47.5, zf), -PI * 0.5, 18.0)
	for x_i: int in range(-355, -200, 44):
		_try_add_lamp(lamps, Vector2(float(x_i), -16.8), PI, 18.0)
	for x_i: int in range(-360, 110, 48):
		_try_add_lamp(lamps, Vector2(float(x_i), 363.0), PI, 20.0)


static func _create_hero_omni_lights(parent: Node3D, hero_specs: Array[Dictionary]) -> void:
	var lights_root := Node3D.new()
	lights_root.name = "StreetlampHeroLights"
	parent.add_child(lights_root)

	for i: int in range(hero_specs.size()):
		var spec: Dictionary = hero_specs[i]
		var omni := OmniLight3D.new()
		omni.name = "HeroLampLight_%02d" % i
		omni.position = spec["pos"] as Vector3
		omni.light_color = spec.get("color", Color(1.0, 0.80, 0.50, 1.0)) as Color
		omni.light_energy = float(spec["energy"])
		omni.omni_range = float(spec["range"])
		omni.omni_attenuation = float(spec.get("atten", 1.60))
		omni.light_volumetric_fog_energy = float(spec.get("vol_fog", 0.65))
		# CRITICAL: shadow_enabled = false prevents RTX_ULTRA 1440p primitive blowup (keeps >= 110 FPS!)
		omni.shadow_enabled = false
		omni.distance_fade_enabled = true
		omni.distance_fade_begin = 78.0
		omni.distance_fade_length = 28.0
		lights_root.add_child(omni)


static func _populate_campus_trees(
	trees: Array[Transform3D],
	tree_cols: Array[Vector3],
	lamps: Array[Transform3D]
) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 18690506  # Purdue founding date deterministic seed

	var candidates: Array[Vector2] = []
	# 1. Memorial Mall outer perimeter walkways (strictly outside canonical MEMORIAL_MALL_BOUNDS [-80,+45]x[+55,+185]!)
	for z_i: int in range(62, 186, 13):
		candidates.append(Vector2(-85.0, float(z_i)))
		candidates.append(Vector2(50.0, float(z_i)))
	for x_i: int in range(-76, 44, 14):
		candidates.append(Vector2(float(x_i), 190.5))
		candidates.append(Vector2(float(x_i), 206.0))
	# 2. North of Hello Walk & West Plaza parkway groves (strictly clear of Hello Walk Z[45,55], VP01 & VP05!)
	for x_i: int in range(-78, -50, 12):
		candidates.append(Vector2(float(x_i), 38.0))
	for z_i: int in range(60, 114, 16):
		candidates.append(Vector2(-98.0, float(z_i)))
	# 3. Engineering Mall & Hovde outer groves (strictly clear of VP03 sightline X[-4,+46], Z[-175,-104]!)
	for z_i: int in range(-280, -155, 16):
		candidates.append(Vector2(-75.0, float(z_i)))
		candidates.append(Vector2(-95.0, float(z_i)))
		candidates.append(Vector2(88.5, float(z_i)))
		candidates.append(Vector2(106.0, float(z_i)))
	for x_i: int in range(-65, 110, 18):
		candidates.append(Vector2(float(x_i), -230.0))
		candidates.append(Vector2(float(x_i), -265.0))
		candidates.append(Vector2(float(x_i), -305.0))
	# 4. West Campus lawns (between Elliott, Bell Tower, MATH, University St & Lawson)
	for z_i: int in range(-120, 110, 20):
		candidates.append(Vector2(-68.0, float(z_i)))
		candidates.append(Vector2(-95.0, float(z_i)))
		candidates.append(Vector2(-158.0, float(z_i)))
	# 5. State St & Stadium Ave greenway borders + East Campus parks (around WALC & PMU approaches)
	for x_i: int in range(-220, 240, 22):
		candidates.append(Vector2(float(x_i), 266.0))
		candidates.append(Vector2(float(x_i), 305.0))
	for x_i: int in range(-340, 140, 26):
		candidates.append(Vector2(float(x_i), -362.0))
	for z_i: int in range(-95, 175, 18):
		candidates.append(Vector2(158.0, float(z_i)))
		candidates.append(Vector2(195.0, float(z_i)))
		candidates.append(Vector2(232.0, float(z_i)))
	# 6. Outer South / West / North campus woodland framing (inside [-380, +380])
	for x_i: int in range(-360, 100, 28):
		candidates.append(Vector2(float(x_i), 374.0))
	for z_i: int in range(-240, 240, 28):
		candidates.append(Vector2(-325.0, float(z_i)))
		candidates.append(Vector2(-355.0, float(z_i)))

	for raw_p: Vector2 in candidates:
		if trees.size() >= 165:
			break
		var jitter := Vector2(rng.randf_range(-2.2, 2.2), rng.randf_range(-2.2, 2.2))
		var p2: Vector2 = raw_p + jitter
		if not _is_prop_spot_clear(p2, 2.35, true, false):
			continue
		if not _far_enough_from_list(p2, lamps, 4.5):
			continue
		if not _far_enough_from_list(p2, trees, 9.5):
			continue
		var yaw: float = rng.randf_range(0.0, TAU)
		var sc: float = rng.randf_range(0.86, 1.18)
		trees.append(_xf_yaw(Vector3(p2.x, 0.0, p2.y), yaw, sc))
		tree_cols.append(Vector3(p2.x, 1.60, p2.y))


static func _populate_bike_racks_and_benches(
	bikes: Array[Transform3D],
	benches: Array[Transform3D],
	lamps: Array[Transform3D],
	trees: Array[Transform3D]
) -> void:
	# Bike Racks near WALC, Hovde, BHEE, PMU/Stewart, Lawson, MATH, Elliott, Knoy
	var bike_candidates: Array = [
		# WALC West & South plaza edge
		[Vector2(66.0, 28.0), PI * 0.5], [Vector2(66.0, 35.0), PI * 0.5],
		[Vector2(66.0, 74.0), PI * 0.5], [Vector2(66.0, 81.0), PI * 0.5],
		[Vector2(146.0, 35.0), PI * 0.5], [Vector2(146.0, 72.0), PI * 0.5],
		[Vector2(92.0, 102.0), 0.0], [Vector2(118.0, 102.0), 0.0],
		# Hovde South & Engineering Mall East promenade (outside VP03 corridor)
		[Vector2(-52.0, -106.0), 0.0], [Vector2(-42.0, -106.0), 0.0],
		[Vector2(80.0, -125.0), -PI * 0.5], [Vector2(80.0, -135.0), -PI * 0.5],
		# BHEE & Knoy / MSEE edges
		[Vector2(116.0, -155.0), PI * 0.5], [Vector2(116.0, -165.0), PI * 0.5],
		[Vector2(176.0, -118.0), PI * 0.5], [Vector2(176.0, -126.0), PI * 0.5],
		[Vector2(195.0, -98.0), 0.0], [Vector2(205.0, -98.0), 0.0],
		# PMU & Stewart North & South plazas
		[Vector2(105.0, 206.0), 0.0], [Vector2(118.0, 206.0), 0.0],
		[Vector2(148.0, 206.0), 0.0], [Vector2(162.0, 206.0), 0.0],
		[Vector2(115.0, 269.0), 0.0], [Vector2(145.0, 269.0), 0.0],
		[Vector2(215.0, 269.0), 0.0], [Vector2(230.0, 269.0), 0.0],
		# Lawson CS & Elliott & MATH (West concrete border walkway X=-82.5!) & Armory
		[Vector2(-202.0, -68.0), PI * 0.5], [Vector2(-202.0, -76.0), PI * 0.5],
		[Vector2(-255.0, -96.0), 0.0], [Vector2(-240.0, -96.0), 0.0],
		[Vector2(-98.0, -52.0), PI * 0.5], [Vector2(-98.0, -60.0), PI * 0.5],
		[Vector2(-82.5, 138.0), PI * 0.5], [Vector2(-82.5, 152.0), PI * 0.5],
		[Vector2(-202.0, -252.0), 0.0], [Vector2(-216.0, -252.0), 0.0],
	]
	for bc_var: Variant in bike_candidates:
		var bc: Array = bc_var as Array
		var p2: Vector2 = bc[0] as Vector2
		var yaw: float = float(bc[1])
		if not _is_prop_spot_clear(p2, 1.45, false, false):
			continue
		if not _far_enough_from_list(p2, lamps, 3.0):
			continue
		if not _far_enough_from_list(p2, trees, 3.5):
			continue
		if not _far_enough_from_list(p2, bikes, 4.0):
			continue
		bikes.append(_xf_yaw(Vector3(p2.x, 0.0, p2.y), yaw))

	# Campus Benches lining Memorial Mall outer concrete walkways (X=-82.5, X=+47.5, Z=+187.5),
	# Bell Tower Plaza rim (clear of Hello Walk Z[45,55]), Engineering Mall, WALC & PMU
	var bench_candidates: Array = []
	for z_i: int in range(68, 180, 18):
		bench_candidates.append([Vector2(-82.5, float(z_i)), PI * 0.5])
		bench_candidates.append([Vector2(47.5, float(z_i)), -PI * 0.5])
	for x_i: int in range(-66, 36, 20):
		bench_candidates.append([Vector2(float(x_i), 187.5), PI])
	# Bell Tower Plaza outer rim seating (North, West, East — keeping Hello Walk Z[45,55] 100% unobstructed!)
	for s: float in [-26.0, 26.0]:
		bench_candidates.append([Vector2(s, -47.0), 0.0])
		bench_candidates.append([Vector2(-47.0, s), PI * 0.5])
		bench_candidates.append([Vector2(47.0, s), -PI * 0.5])
	for s2: float in [-38.0, 38.0]:
		bench_candidates.append([Vector2(s2, -47.0), 0.0])
	# Engineering Mall, Centennial Mall, WALC, PMU & Lawson seating
	for z_i: int in range(-210, -110, 26):
		bench_candidates.append([Vector2(82.0, float(z_i)), -PI * 0.5])
		bench_candidates.append([Vector2(-12.0, float(z_i)), PI * 0.5])
	for z_i: int in range(-80, 140, 32):
		bench_candidates.append([Vector2(53.0, float(z_i)), PI * 0.5])
	bench_candidates.append([Vector2(53.0, 36.0), PI * 0.5])
	bench_candidates.append([Vector2(53.0, 62.0), PI * 0.5])
	for x_i: int in range(96, 224, 24):
		bench_candidates.append([Vector2(float(x_i), 208.5), 0.0])
		bench_candidates.append([Vector2(float(x_i), 268.0), PI])

	for bn_var: Variant in bench_candidates:
		var bn: Array = bn_var as Array
		var p2: Vector2 = bn[0] as Vector2
		var yaw: float = float(bn[1])
		if benches.size() >= 48:
			break
		if not _is_prop_spot_clear(p2, 1.25, false, true):
			continue
		if not _far_enough_from_list(p2, lamps, 3.0):
			continue
		if not _far_enough_from_list(p2, trees, 3.5):
			continue
		if not _far_enough_from_list(p2, bikes, 3.5):
			continue
		if not _far_enough_from_list(p2, benches, 5.0):
			continue
		benches.append(_xf_yaw(Vector3(p2.x, 0.0, p2.y), yaw))


static func _populate_traffic_gantries(gantries: Array[Transform3D]) -> void:
	# Paired stop-line traffic signal gantries at ALL 4 major campus intersections.
	# Every pier sits strictly outside BOTH intersecting roadways (clear beam headroom >= 6.28m!).
	# 1. State St (Z=285) x N. University St (X=-185)
	gantries.append(_xf_yaw(Vector3(-176.2, 0.0, 285.0), PI * 0.5))  # spans State St Eastbound/Westbound
	gantries.append(_xf_yaw(Vector3(-185.0, 0.0, 274.5), 0.0))       # spans University St North/South
	# 2. State St (Z=285) x N. Grant St (X=+265)
	gantries.append(_xf_yaw(Vector3(256.8, 0.0, 285.0), PI * 0.5))   # spans State St
	gantries.append(_xf_yaw(Vector3(265.0, 0.0, 274.5), 0.0))        # spans Grant St
	# 3. Stadium Ave (Z=-340) x N. University St (X=-185)
	gantries.append(_xf_yaw(Vector3(-176.2, 0.0, -340.0), PI * 0.5)) # spans Stadium Ave
	gantries.append(_xf_yaw(Vector3(-185.0, 0.0, -330.2), 0.0))      # spans University St
	# 4. Stadium Ave (Z=-340) x Diagonal Northwestern Ave (exact algebraic x = +179.60784)
	gantries.append(_xf_yaw(Vector3(165.0, 0.0, -340.0), PI * 0.5))  # spans Stadium Ave (West stop line)
	var nw_yaw: float = atan2(200.0, 510.0)
	var nw_t: Vector2 = (NW_LINE_B - NW_LINE_A).normalized()
	var nw_stop: Vector2 = Vector2(INTERSECTION_STADIUM_NW.x, INTERSECTION_STADIUM_NW.z) + nw_t * 15.0
	gantries.append(_xf_yaw(Vector3(nw_stop.x, 0.0, nw_stop.y), nw_yaw))  # spans diagonal Northwestern Ave


static func _populate_cyber_barricades(
	barricades: Array[Transform3D],
	lamps: Array[Transform3D]
) -> void:
	# Shoulder-flanking cyber-corrupted roadblock barricades (NEVER blocking drivable road lanes or Hello Walk!)
	var candidates: Array = [
		# State St West Checkpoint approaches (N & S shoulders Z=273.5 & Z=296.5)
		[Vector2(-304.0, 273.5), 0.0], [Vector2(-296.0, 273.5), 0.0], [Vector2(-288.0, 273.5), 0.0],
		[Vector2(-304.0, 296.5), PI], [Vector2(-296.0, 296.5), PI], [Vector2(-288.0, 296.5), PI],
		[Vector2(-342.0, 273.5), 0.0], [Vector2(-350.0, 273.5), 0.0], [Vector2(-358.0, 273.5), 0.0],
		[Vector2(-342.0, 296.5), PI], [Vector2(-350.0, 296.5), PI], [Vector2(-358.0, 296.5), PI],
		# Chauncey / Wabash East Barricade approach shoulders (X=338..352)
		[Vector2(342.0, 273.5), 0.0], [Vector2(350.0, 273.5), 0.0],
		[Vector2(342.0, 296.5), PI], [Vector2(350.0, 296.5), PI],
		# Stadium Ave West & East perimeter shoulders
		[Vector2(-355.0, -350.5), 0.0], [Vector2(-345.0, -350.5), 0.0],
		[Vector2(-355.0, -329.5), PI], [Vector2(-345.0, -329.5), PI],
		[Vector2(305.0, -350.5), 0.0], [Vector2(315.0, -350.5), 0.0],
		[Vector2(305.0, -329.5), PI], [Vector2(315.0, -329.5), PI],
		# Bell Tower Plaza security perimeter corners (strictly north of Hello Walk Z[45,55]!)
		[Vector2(-48.0, -48.0), PI * 0.25], [Vector2(48.0, -48.0), -PI * 0.25],
		[Vector2(-48.0, 40.5), PI * 0.75], [Vector2(48.0, 40.5), -PI * 0.75],
		# Lawson Transformer Courtyard & Birck perimeter security flanks
		[Vector2(-292.0, -48.0), PI * 0.5], [Vector2(-292.0, -58.0), PI * 0.5],
		[Vector2(-292.0, -68.0), PI * 0.5], [Vector2(-232.0, 298.0), 0.0],
		[Vector2(-224.0, 298.0), 0.0], [Vector2(-318.0, 326.0), PI * 0.5],
		# N. Grant St & Mitch Daniels Blvd perimeter shoulders
		[Vector2(275.0, 345.0), PI * 0.5], [Vector2(275.0, 355.0), PI * 0.5],
		[Vector2(255.0, 345.0), -PI * 0.5], [Vector2(255.0, 355.0), -PI * 0.5],
		[Vector2(-355.0, 346.5), 0.0], [Vector2(-345.0, 346.5), 0.0],
		[Vector2(-355.0, 363.5), PI], [Vector2(-345.0, 363.5), PI],
	]
	for cb_var: Variant in candidates:
		var cb: Array = cb_var as Array
		var p2: Vector2 = cb[0] as Vector2
		var yaw: float = float(cb[1])
		if not _is_prop_spot_clear(p2, 1.45, false, false):
			continue
		if not _far_enough_from_list(p2, lamps, 2.5):
			continue
		if not _far_enough_from_list(p2, barricades, 3.6):
			continue
		barricades.append(_xf_yaw(Vector3(p2.x, 0.0, p2.y), yaw))


static func _populate_holo_signage(
	stanchions: Array[Transform3D],
	holo_gold: Array[Transform3D],
	holo_cyan: Array[Transform3D],
	lamps: Array[Transform3D],
	trees: Array[Transform3D]
) -> void:
	# Gold Purdue / AURELIUS banners framing Bell Tower Plaza approaches, Engineering Mall, State St, Memorial Mall Border & PMU
	var gold_spots: Array = [
		# Bell Tower Plaza outer cardinal flanks (clear of |x|<12 / |z|<12 entrances & Hello Walk Z[45,55]!)
		[Vector2(-20.0, -47.0), 0.0], [Vector2(20.0, -47.0), PI],
		[Vector2(-47.0, -20.0), PI * 0.5], [Vector2(-47.0, 20.0), -PI * 0.5],
		[Vector2(47.0, -20.0), PI * 0.5], [Vector2(47.0, 20.0), -PI * 0.5],
		# State Street Promenade (VP02 showcase depth!)
		[Vector2(-60.0, 273.5), 0.0], [Vector2(-8.0, 296.5), PI],
		[Vector2(56.0, 273.5), 0.0], [Vector2(104.0, 296.5), PI],
		[Vector2(160.0, 273.5), 0.0], [Vector2(215.0, 296.5), PI],
		# Engineering Mall & Hovde Promenade (strictly outside VP03 corridor X[-4,+46])
		[Vector2(-10.0, -195.0), PI * 0.5], [Vector2(79.0, -170.0), -PI * 0.5],
		[Vector2(79.0, -225.0), -PI * 0.5], [Vector2(-10.0, -230.0), PI * 0.5],
		# PMU North Plaza, Memorial Mall Outer Concrete Walkways & Stadium Ave
		[Vector2(132.0, 206.0), 0.0], [Vector2(174.0, 206.0), 0.0],
		[Vector2(-82.5, 92.0), PI * 0.5], [Vector2(47.5, 92.0), -PI * 0.5],
		[Vector2(-82.5, 168.0), PI * 0.5], [Vector2(47.5, 168.0), -PI * 0.5],
		[Vector2(-50.0, -329.5), 0.0], [Vector2(50.0, -329.5), 0.0],
	]
	for gs_var: Variant in gold_spots:
		var gs: Array = gs_var as Array
		var p2: Vector2 = gs[0] as Vector2
		var yaw: float = float(gs[1])
		if not _is_prop_spot_clear(p2, 0.90, true, true):
			continue
		if not _far_enough_from_list(p2, lamps, 3.2):
			continue
		if not _far_enough_from_list(p2, trees, 3.8):
			continue
		if not _far_enough_from_list(p2, stanchions, 6.0):
			continue
		var xf: Transform3D = _xf_yaw(Vector3(p2.x, 0.0, p2.y), yaw)
		stanchions.append(xf)
		holo_gold.append(xf)

	# Cyan Tech / Academic Wayfinding banners framing WALC, Centennial Mall, Lawson & Birck
	var cyan_spots: Array = [
		[Vector2(54.5, 20.0), PI * 0.5], [Vector2(54.5, 86.0), PI * 0.5],
		[Vector2(54.5, -18.0), PI * 0.5], [Vector2(54.5, -75.0), PI * 0.5],
		[Vector2(75.5, -18.0), -PI * 0.5], [Vector2(75.5, 118.0), -PI * 0.5],
		[Vector2(148.0, 46.0), -PI * 0.5], [Vector2(148.0, 68.0), -PI * 0.5],
		[Vector2(-202.0, -56.0), PI * 0.5], [Vector2(-202.0, -84.0), PI * 0.5],
		[Vector2(-235.0, 315.0), -PI * 0.5], [Vector2(-275.0, 297.5), 0.0],
	]
	for cs_var: Variant in cyan_spots:
		var cs: Array = cs_var as Array
		var p2: Vector2 = cs[0] as Vector2
		var yaw: float = float(cs[1])
		if not _is_prop_spot_clear(p2, 0.90, true, false):
			continue
		if not _far_enough_from_list(p2, lamps, 3.2):
			continue
		if not _far_enough_from_list(p2, trees, 3.8):
			continue
		if not _far_enough_from_list(p2, stanchions, 6.0):
			continue
		var xf: Transform3D = _xf_yaw(Vector3(p2.x, 0.0, p2.y), yaw)
		stanchions.append(xf)
		holo_cyan.append(xf)


static func _build_all_steam_grates(parent: Node3D) -> void:
	var grates_root := Node3D.new()
	grates_root.name = "SteamTunnelGrates"
	parent.add_child(grates_root)

	var use_recessed_pad: bool = _is_glb_available(&"prop_steam_hatch")
	var ordered_ids: Array[StringName] = [
		&"HATCH_BHEE",
		&"HATCH_STEW",
		&"HATCH_KNOY",
		&"HATCH_WALC",
		&"HATCH_LWSN",
		&"HATCH_ANVIL",
	]
	for hid: StringName in ordered_ids:
		if not SchemasScript.STEAM_HATCH_POSITIONS.has(hid):
			continue
		var pos: Vector3 = SchemasScript.STEAM_HATCH_POSITIONS[hid] as Vector3
		var grate: Node3D = null
		if use_recessed_pad:
			grate = _build_recessed_hatch_pad(hid)
		else:
			if hid == &"HATCH_WALC":
				pos = Vector3(pos.x, pos.y + 0.025, pos.z)
			grate = build_hatch_grate(hid)
		grate.position = pos
		grates_root.add_child(grate)


# ==============================================================================
# 5. Compound Jolt WORLD_STATIC (0x01 / 0x00) Colliders (All Scale == ONE)
# ==============================================================================

static func _new_compound_body(parent: Node3D, body_name: String) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = body_name
	PhysicsLayersScript.configure_static(body)
	parent.add_child(body)
	return body


static func _add_shape_to_body(body: StaticBody3D, shape: Shape3D, local_xform: Transform3D, idx: int) -> void:
	var col := CollisionShape3D.new()
	col.name = "Col_%d" % idx
	col.shape = shape
	# Strictly orthonormal right-handed rotation + scale == Vector3.ONE!
	var rot: Basis = local_xform.basis.orthonormalized()
	if rot.determinant() < 0.0:
		rot = Basis(-rot.x, rot.y, rot.z).orthonormalized()
	col.transform = Transform3D(rot, local_xform.origin)
	col.scale = Vector3.ONE
	body.add_child(col)


static func _build_compound_colliders(
	parent: Node3D,
	lamp_xforms: Array[Transform3D],
	tree_col_pos: Array[Vector3],
	bike_xforms: Array[Transform3D],
	bench_xforms: Array[Transform3D],
	gantry_xforms: Array[Transform3D],
	barricade_xforms: Array[Transform3D],
	signage_xforms: Array[Transform3D]
) -> void:
	# 1. StreetlampColliders (shared CylinderShape3D r=0.22, h=5.30)
	var b_lamps: StaticBody3D = _new_compound_body(parent, "StreetlampColliders")
	var sh_lamp := CylinderShape3D.new()
	sh_lamp.radius = 0.22
	sh_lamp.height = 5.30
	for i: int in range(lamp_xforms.size()):
		var o: Vector3 = lamp_xforms[i].origin
		_add_shape_to_body(b_lamps, sh_lamp, Transform3D(Basis.IDENTITY, Vector3(o.x, 2.65, o.z)), i)

	# 2. TreeTrunkColliders (shared CylinderShape3D r=0.30, h=3.20; unscaled!)
	var b_trees: StaticBody3D = _new_compound_body(parent, "TreeTrunkColliders")
	var sh_tree := CylinderShape3D.new()
	sh_tree.radius = 0.30
	sh_tree.height = 3.20
	for i: int in range(tree_col_pos.size()):
		_add_shape_to_body(b_trees, sh_tree, Transform3D(Basis.IDENTITY, tree_col_pos[i]), i)

	# 3. FurnitureColliders (shared BoxShape3D for bike racks & benches)
	var b_furn: StaticBody3D = _new_compound_body(parent, "FurnitureColliders")
	var sh_bike := BoxShape3D.new()
	sh_bike.size = Vector3(2.40, 0.85, 0.70)
	var sh_bench := BoxShape3D.new()
	sh_bench.size = Vector3(1.90, 0.85, 0.62)
	var fi: int = 0
	for xf: Transform3D in bike_xforms:
		var rot: Basis = xf.basis.orthonormalized()
		_add_shape_to_body(b_furn, sh_bike, Transform3D(rot, xf.origin + Vector3(0.0, 0.425, 0.0)), fi)
		fi += 1
	for xf: Transform3D in bench_xforms:
		var rot: Basis = xf.basis.orthonormalized()
		_add_shape_to_body(b_furn, sh_bench, Transform3D(rot, xf.origin + Vector3(0.0, 0.425, 0.0)), fi)
		fi += 1

	# 4. TrafficGantryColliders (outer side piers +-10.2m + overhead beam Y=6.28..6.90m)
	var b_gantry: StaticBody3D = _new_compound_body(parent, "TrafficGantryColliders")
	var sh_pier := BoxShape3D.new()
	sh_pier.size = Vector3(0.72, 7.45, 0.72)
	var sh_beam := BoxShape3D.new()
	sh_beam.size = Vector3(21.0, 0.62, 0.62)
	var gi: int = 0
	for xf: Transform3D in gantry_xforms:
		var rot: Basis = xf.basis.orthonormalized()
		var p_left: Vector3 = xf.origin + rot * Vector3(-10.2, 3.725, 0.0)
		var p_right: Vector3 = xf.origin + rot * Vector3(10.2, 3.725, 0.0)
		var p_beam: Vector3 = xf.origin + rot * Vector3(0.0, 6.59, 0.0)
		_add_shape_to_body(b_gantry, sh_pier, Transform3D(rot, p_left), gi)
		gi += 1
		_add_shape_to_body(b_gantry, sh_pier, Transform3D(rot, p_right), gi)
		gi += 1
		_add_shape_to_body(b_gantry, sh_beam, Transform3D(rot, p_beam), gi)
		gi += 1

	# 5. BarricadeColliders (shared BoxShape3D 2.60 x 1.15 x 0.72)
	var b_bar: StaticBody3D = _new_compound_body(parent, "BarricadeColliders")
	var sh_bar := BoxShape3D.new()
	sh_bar.size = Vector3(2.60, 1.15, 0.72)
	for i: int in range(barricade_xforms.size()):
		var xf: Transform3D = barricade_xforms[i]
		var rot: Basis = xf.basis.orthonormalized()
		_add_shape_to_body(b_bar, sh_bar, Transform3D(rot, xf.origin + Vector3(0.0, 0.575, 0.0)), i)

	# 6. SignageColliders (shared BoxShape3D 0.55 x 5.40 x 0.45 at stanchion base only)
	var b_sign: StaticBody3D = _new_compound_body(parent, "SignageColliders")
	var sh_sign := BoxShape3D.new()
	sh_sign.size = Vector3(0.55, 5.40, 0.45)
	for i: int in range(signage_xforms.size()):
		var xf: Transform3D = signage_xforms[i]
		var rot: Basis = xf.basis.orthonormalized()
		_add_shape_to_body(b_sign, sh_sign, Transform3D(rot, xf.origin + Vector3(0.0, 2.70, 0.0)), i)
