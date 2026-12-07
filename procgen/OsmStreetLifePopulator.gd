class_name OsmStreetLifePopulator
extends RefCounted

const OsmCampusLoaderScript = preload("res://world/osm/OsmCampusLoader.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const PropDensityPopulatorScript = preload("res://procgen/PropDensityPopulator.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")

const PLAYER_SAFE_ORIGIN: Vector3 = Vector3(0.0, 0.3, 42.0)
const PLAYER_SAFE_ORIGIN_XZ: Vector2 = Vector2(0.0, 42.0)
## Legacy ambient enemy patrols per chunk. OFF in PvE-LAN: Enemies/Match spawn through Net.spawn_entity.
const LEGACY_CHUNK_PATROLS_ENABLED: bool = false
## MAP (walkways & greenspace): procgen/terrain/GreenspaceBuilder.gd owns ALL trees (OSM + procedural fill, LOD'd
## MultiMesh); the legacy per-chunk oaks here are off so trees are never duplicated.
const STREET_TREES_ENABLED: bool = false
## AURELIUS checkpoint gates on arterials: off (one per chunk put gate arches in fields and at the map edges).
const STREET_CHECKPOINTS_ENABLED: bool = false
## Props only where roads render: roads clip_rect [-3170,-2402,1890,2658] minus their 200 m dither fade.
const PROP_LIVE_RECT: Rect2 = Rect2(-2970.0, -2202.0, 4660.0, 4660.0)
const BELL_TOWER_XZ: Vector2 = Vector2(0.0, -1.0)
## no vehicles / barricades / construction props this close to the Bell Tower (spawn view)
const BELL_TOWER_CLEAR_M: float = 45.0
const TERRAIN_DATA_PATH: String = "res://procgen/terrain/TerrainData.gd"
const PATH_SURFACES_PATH: String = "res://data/purdue/paths/surfaces_xz.json"
enum PropCat { FURNITURE, VEHICLE, BARRIER, FREE }
const MAX_CHUNK_OMNI_LIGHTS: int = 4
const DRONE_HOVER_Y: float = 6.5
const GROUND_BOT_SPAWN_Y: float = 0.3

# Strictly Resource & plain Dictionary caches — NEVER store Node instances in static vars.
static var _mesh_cache: Dictionary = {}
static var _material_cache: Dictionary = {}
static var _shape_cache: Dictionary = {}
static var _enemy_scene_cache: Dictionary = {}
static var _outpost_specs_cache: Array[Dictionary] = []
static var _terrain_script: Script = null
static var _terrain_checked: bool = false
static var _plaza_polys: Array[PackedVector2Array] = []
static var _plaza_rects: Array[Rect2] = []
static var _plazas_loaded: bool = false


# ==============================================================================
# Inner Node Class: OutpostLiberationTracker
# ==============================================================================

class OutpostLiberationTracker extends Node:
	var liberated_outposts: Dictionary = {}
	var remaining_counts: Dictionary = {}
	var _outpost_titles: Dictionary = {}
	var _wave_evicted: Dictionary = {}
	var _counted_instance_ids: Dictionary = {}
	var _tracked_connections: Array[Dictionary] = []

	func is_outpost_liberated(outpost_id: StringName) -> bool:
		return bool(liberated_outposts.get(outpost_id, false))

	static func _clean_text(raw_text: String) -> String:
		var slash_pair: String = "/" + "/"
		return raw_text.replace(slash_pair, " · ").strip_edges()

	func register_outpost_wave(outpost_id: StringName, title: String, units: Array) -> void:
		if units.is_empty() or is_outpost_liberated(outpost_id):
			return

		_disconnect_outpost_connections(outpost_id)

		var valid_units: Array[Node3D] = []
		for u_var: Variant in units:
			if is_instance_valid(u_var) and u_var is Node3D:
				var u3d: Node3D = u_var as Node3D
				valid_units.append(u3d)

		if valid_units.is_empty():
			return

		var clean_title: String = _clean_text(title)
		_outpost_titles[outpost_id] = clean_title
		remaining_counts[outpost_id] = valid_units.size()
		_wave_evicted[outpost_id] = false

		for unit: Node3D in valid_units:
			var exit_cb: Callable = _on_unit_tree_exiting.bind(unit, outpost_id)
			if not unit.is_connected(&"tree_exiting", exit_cb):
				unit.connect(&"tree_exiting", exit_cb)
				_tracked_connections.append({
					"outpost_id": outpost_id,
					"unit": unit,
					"signal": &"tree_exiting",
					"callable": exit_cb,
				})

			if unit.has_signal(&"enemy_damaged"):
				var dmg_arg_count: int = _get_signal_arg_count(unit, &"enemy_damaged")
				var dmg_cb: Callable = Callable()
				if dmg_arg_count == 8:
					dmg_cb = _on_enemy_base_damaged.bind(unit, outpost_id)
				elif dmg_arg_count == 3:
					dmg_cb = _on_unit_damaged.bind(unit, outpost_id)
				elif dmg_arg_count == 2:
					dmg_cb = _on_unit_damaged_2.bind(unit, outpost_id)
				elif dmg_arg_count == 1:
					dmg_cb = _on_unit_damaged_1.bind(unit, outpost_id)

				if dmg_cb.is_valid() and not unit.is_connected(&"enemy_damaged", dmg_cb):
					unit.connect(&"enemy_damaged", dmg_cb)
					_tracked_connections.append({
						"outpost_id": outpost_id,
						"unit": unit,
						"signal": &"enemy_damaged",
						"callable": dmg_cb,
					})

	func _get_signal_arg_count(obj: Object, sig_name: StringName) -> int:
		var target_str: String = String(sig_name)
		var sig_list: Array[Dictionary] = obj.get_signal_list()
		for sig_info: Dictionary in sig_list:
			var s_name_var: Variant = sig_info.get("name", "")
			if String(s_name_var) == target_str:
				var args_var: Variant = sig_info.get("args", [])
				if args_var is Array:
					return (args_var as Array).size()
		return -1

	func _on_enemy_base_damaged(
		_enemy: Variant,
		_damage: float,
		remaining_hp: float,
		_max_hp: float,
		_shield: float,
		_max_shield: float,
		_is_weakpoint: bool,
		_hit_pos: Vector3,
		unit: Node,
		outpost_id: StringName
	) -> void:
		if remaining_hp <= 0.0:
			_handle_potential_kill(unit, outpost_id, true)

	func _on_unit_damaged(
		_amount: float,
		remaining_hp: float,
		_weakpoint: StringName,
		unit: Node,
		outpost_id: StringName
	) -> void:
		if remaining_hp <= 0.0:
			_handle_potential_kill(unit, outpost_id, true)

	func _on_unit_damaged_2(
		_amount: Variant,
		remaining_hp: Variant,
		unit: Node,
		outpost_id: StringName
	) -> void:
		if (remaining_hp is float or remaining_hp is int) and float(remaining_hp) <= 0.0:
			_handle_potential_kill(unit, outpost_id, true)

	func _on_unit_damaged_1(
		remaining_hp: Variant,
		unit: Node,
		outpost_id: StringName
	) -> void:
		if (remaining_hp is float or remaining_hp is int) and float(remaining_hp) <= 0.0:
			_handle_potential_kill(unit, outpost_id, true)

	func _on_unit_tree_exiting(unit: Node, outpost_id: StringName) -> void:
		_handle_potential_kill(unit, outpost_id, false)

	func _handle_potential_kill(unit: Node, outpost_id: StringName, from_lethal_damage: bool) -> void:
		if not is_instance_valid(unit):
			return
		if is_outpost_liberated(outpost_id):
			return

		if unit.has_meta(&"evicted_by_streamer") and bool(unit.get_meta(&"evicted_by_streamer", false)):
			_wave_evicted[outpost_id] = true
			return

		var iid: int = unit.get_instance_id()
		if _counted_instance_ids.has(iid):
			return

		var unit_dead: bool = false
		if "is_dead" in unit:
			unit_dead = bool(unit.get("is_dead"))
		elif unit.has_meta(&"is_dead"):
			unit_dead = bool(unit.get_meta(&"is_dead", false))

		if not from_lethal_damage and not unit_dead:
			_wave_evicted[outpost_id] = true
			return

		_counted_instance_ids[iid] = true
		var prev_rem: int = int(remaining_counts.get(outpost_id, 0))
		var next_rem: int = maxi(0, prev_rem - 1)
		remaining_counts[outpost_id] = next_rem

		if next_rem <= 0 and not bool(_wave_evicted.get(outpost_id, false)) and not is_outpost_liberated(outpost_id):
			liberated_outposts[outpost_id] = true
			var sector_title: String = _clean_text(
				String(_outpost_titles.get(outpost_id, String(outpost_id)))
			)
			var broadcast_line: String = "SECTOR LIBERATED · %s · +75 GRIT" % sector_title
			var ml: MainLoop = Engine.get_main_loop()
			if ml is SceneTree:
				var st: SceneTree = ml as SceneTree
				var root_vp: Window = st.root
				if root_vp != null:
					var gs: Node = root_vp.get_node_or_null("GameState")
					if is_instance_valid(gs) and gs.has_method(&"add_grit_tokens"):
						gs.call(&"add_grit_tokens", 75)
					var eb: Node = root_vp.get_node_or_null("EventBus")
					if is_instance_valid(eb) and eb.has_signal(&"aurelius_broadcast"):
						eb.emit_signal(&"aurelius_broadcast", "RESISTANCE NET", broadcast_line, 2, 4.5)

	func _disconnect_outpost_connections(outpost_id: StringName) -> void:
		var kept: Array[Dictionary] = []
		for entry: Dictionary in _tracked_connections:
			var entry_id_var: Variant = entry.get("outpost_id", &"")
			if entry_id_var is StringName and (entry_id_var as StringName) == outpost_id:
				var u_var: Variant = entry.get("unit", null)
				var sig_var: Variant = entry.get("signal", &"")
				var cb_var: Variant = entry.get("callable", Callable())
				if is_instance_valid(u_var) and u_var is Object and sig_var is StringName and cb_var is Callable:
					var obj: Object = u_var as Object
					var sig_name: StringName = sig_var as StringName
					var cb: Callable = cb_var as Callable
					if cb.is_valid() and obj.is_connected(sig_name, cb):
						obj.disconnect(sig_name, cb)
			else:
				kept.append(entry)
		_tracked_connections = kept

	func _exit_tree() -> void:
		for entry: Dictionary in _tracked_connections:
			var u_var: Variant = entry.get("unit", null)
			var sig_var: Variant = entry.get("signal", &"")
			var cb_var: Variant = entry.get("callable", Callable())
			if is_instance_valid(u_var) and u_var is Object and sig_var is StringName and cb_var is Callable:
				var obj: Object = u_var as Object
				var sig_name: StringName = sig_var as StringName
				var cb: Callable = cb_var as Callable
				if cb.is_valid() and obj.is_connected(sig_name, cb):
					obj.disconnect(sig_name, cb)
		_tracked_connections.clear()


# ==============================================================================
# 1. Cache Lifecycle & Display Sanitization
# ==============================================================================

static func clear_cache() -> void:
	_mesh_cache.clear()
	_material_cache.clear()
	_shape_cache.clear()
	_enemy_scene_cache.clear()
	_outpost_specs_cache.clear()


static func _sanitize_display_text(raw_text: String) -> String:
	var slash_pair: String = "/" + "/"
	var cleaned: String = raw_text.replace(slash_pair, " · ").strip_edges()
	return cleaned


static func create_liberation_tracker(parent: Node) -> Node:
	if is_instance_valid(parent) and parent is Node:
		var existing: Node = parent.get_node_or_null("OsmOutpostLiberationTracker")
		if is_instance_valid(existing):
			return existing
	var tracker: OutpostLiberationTracker = OutpostLiberationTracker.new()
	tracker.name = "OsmOutpostLiberationTracker"
	if is_instance_valid(parent) and parent is Node:
		parent.add_child(tracker)
	return tracker


# ==============================================================================
# 2. Safe Headless + Imported Mesh Loading & Procedural Fallbacks
# ==============================================================================

static func _get_prop_mesh(asset_id: StringName) -> Mesh:
	if _mesh_cache.has(asset_id):
		var cached_var: Variant = _mesh_cache[asset_id]
		if cached_var is Mesh:
			return cached_var as Mesh

	var mesh: Mesh = null
	match asset_id:
		&"prop_lamp_banner":
			mesh = PropDensityPopulatorScript.get_lamp_banner_mesh()
		&"prop_campus_kiosk":
			mesh = PropDensityPopulatorScript.get_campus_kiosk_mesh()
		&"prop_bike_rack":
			mesh = PropDensityPopulatorScript.get_bike_rack_mesh()
		&"veh_spin_scooter":
			mesh = PropDensityPopulatorScript.get_parked_scooter_mesh()
		&"prop_fire_hydrant":
			mesh = PropDensityPopulatorScript.get_fire_hydrant_mesh()
		&"hero_checkpoint_gate":
			mesh = PropDensityPopulatorScript.get_checkpoint_gate_mesh()
		_:
			mesh = _load_or_extract_glb_mesh(asset_id)

	if mesh != null and mesh.get_surface_count() > 0:
		mesh = _postprocess_prop_mesh(asset_id, mesh)
	else:
		mesh = _build_procedural_prop_mesh(asset_id)

	_mesh_cache[asset_id] = mesh
	return mesh


static func _get_asset_registry() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var root_vp: Window = (ml as SceneTree).root
		if root_vp != null:
			return root_vp.get_node_or_null("AssetRegistry")
	return null


static func _load_or_extract_glb_mesh(asset_id: StringName) -> Mesh:
	var reg: Node = _get_asset_registry()
	if is_instance_valid(reg) and reg.has_method(&"get_glb_primary_mesh"):
		var prim_var: Variant = reg.call(&"get_glb_primary_mesh", asset_id)
		if prim_var is Mesh and (prim_var as Mesh).get_surface_count() > 0:
			return prim_var as Mesh

	var glb_path: String = "res://assets/models/%s.glb" % String(asset_id)
	var import_ok: bool = OS.has_feature("standalone") or FileAccess.file_exists(glb_path + ".import")
	if not import_ok or not ResourceLoader.exists(glb_path):
		return null

	var res: Resource = ResourceLoader.load(glb_path)
	if not (res is PackedScene):
		return null

	var inst: Node = (res as PackedScene).instantiate()
	if not is_instance_valid(inst):
		return null

	var entries: Array[Dictionary] = []
	if is_instance_valid(inst) and inst is MeshInstance3D:
		var root_mi: MeshInstance3D = inst as MeshInstance3D
		if root_mi.mesh != null and root_mi.mesh.get_surface_count() > 0:
			entries.append({
				"mesh": root_mi.mesh,
				"xform": Transform3D.IDENTITY,
				"mi": root_mi,
			})
	for child: Node in inst.get_children():
		_collect_glb_mesh_entries(child, Transform3D.IDENTITY, entries)

	var merged: ArrayMesh = _merge_mesh_entries(entries)
	inst.free()
	if merged != null and merged.get_surface_count() > 0:
		return merged
	return null


static func _collect_glb_mesh_entries(
	node: Node,
	parent_xf: Transform3D,
	out_entries: Array[Dictionary]
) -> void:
	if not is_instance_valid(node):
		return
	var cur_xf: Transform3D = parent_xf
	if is_instance_valid(node) and node is Node3D:
		cur_xf = parent_xf * (node as Node3D).transform
	if is_instance_valid(node) and node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			out_entries.append({
				"mesh": mi.mesh,
				"xform": cur_xf,
				"mi": mi,
			})
	for child: Node in node.get_children():
		_collect_glb_mesh_entries(child, cur_xf, out_entries)


static func _merge_mesh_entries(entries: Array[Dictionary]) -> ArrayMesh:
	if entries.is_empty():
		return null
	var tools_by_key: Dictionary = {}
	var mats_by_key: Dictionary = {}
	var key_order: Array[String] = []

	for entry: Dictionary in entries:
		var m_var: Variant = entry.get("mesh", null)
		var xf_var: Variant = entry.get("xform", Transform3D.IDENTITY)
		var mi_var: Variant = entry.get("mi", null)
		if not (m_var is Mesh) or not (xf_var is Transform3D):
			continue
		var m: Mesh = m_var as Mesh
		var xf: Transform3D = xf_var as Transform3D
		var mi: MeshInstance3D = mi_var as MeshInstance3D if (is_instance_valid(mi_var) and mi_var is MeshInstance3D) else null

		var surf_count: int = m.get_surface_count()
		for si: int in range(surf_count):
			var mat: Material = null
			if mi != null:
				mat = mi.get_active_material(si)
			if mat == null:
				mat = m.surface_get_material(si)
			var mat_id: int = mat.get_instance_id() if mat != null else 0
			var fmt_id: int = m.surface_get_format(si)
			var bkey: String = "%d_%d" % [mat_id, fmt_id]
			var st: SurfaceTool = null
			if tools_by_key.has(bkey):
				st = tools_by_key[bkey] as SurfaceTool
			else:
				st = SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				if mat != null:
					st.set_material(mat)
				tools_by_key[bkey] = st
				mats_by_key[bkey] = mat
				key_order.append(bkey)
			st.append_from(m, si, xf)

	var merged: ArrayMesh = ArrayMesh.new()
	for bkey: String in key_order:
		var st_item: SurfaceTool = tools_by_key[bkey] as SurfaceTool
		var mat_item: Material = mats_by_key[bkey] as Material
		var before_cnt: int = merged.get_surface_count()
		merged = st_item.commit(merged)
		if mat_item != null and merged.get_surface_count() > before_cnt:
			merged.surface_set_material(before_cnt, mat_item)
	return merged


static func _get_tree_foliage_material() -> Material:
	var canopy_mat: ShaderMaterial = MaterialLibraryScript.get_foliage_canopy(false)
	if canopy_mat != null:
		var leaf_tex_var: Variant = canopy_mat.get_shader_parameter(&"leaf_albedo_tex")
		if leaf_tex_var is Texture2D:
			return canopy_mat
	return MaterialLibraryScript.get_foliage()


static func _get_sedan_body_material() -> Material:
	var clearcoat_mat: ShaderMaterial = MaterialLibraryScript.get_vehicle_clearcoat_rain(&"prop_parked_sedan")
	if clearcoat_mat != null:
		return clearcoat_mat
	var mkey: StringName = &"osm_sedan_body_fallback"
	if _material_cache.has(mkey):
		return _material_cache[mkey] as Material
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mat.metallic = 0.55
	mat.roughness = 0.24
	mat.clearcoat_enabled = true
	mat.clearcoat = 0.88
	mat.clearcoat_roughness = 0.06
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = false
	_material_cache[mkey] = mat
	return mat


static func _get_cached_flat_material(
	cache_key: StringName,
	albedo: Color,
	roughness_val: float,
	metallic_val: float = 0.0
) -> StandardMaterial3D:
	if _material_cache.has(cache_key):
		return _material_cache[cache_key] as StandardMaterial3D
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness_val
	mat.metallic = metallic_val
	mat.vertex_color_use_as_albedo = false
	_material_cache[cache_key] = mat
	return mat


static func _postprocess_prop_mesh(asset_id: StringName, src_mesh: Mesh) -> Mesh:
	if src_mesh == null:
		return null
	var surf_count: int = src_mesh.get_surface_count()
	if surf_count <= 0:
		return src_mesh

	if asset_id == &"prop_streetlamp":
		var need_dup: bool = false
		for si: int in range(surf_count):
			var mat: Material = src_mesh.surface_get_material(si)
			if mat is StandardMaterial3D:
				var sm: StandardMaterial3D = mat as StandardMaterial3D
				if sm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS:
					need_dup = true
					break
		if not need_dup:
			return src_mesh
		var dup_lamp: Mesh = src_mesh.duplicate(false) as Mesh
		for si: int in range(surf_count):
			var mat2: Material = dup_lamp.surface_get_material(si)
			if mat2 is StandardMaterial3D:
				var sm2: StandardMaterial3D = mat2 as StandardMaterial3D
				if sm2.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS:
					var fixed_mat: StandardMaterial3D = sm2.duplicate() as StandardMaterial3D
					fixed_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
					dup_lamp.surface_set_material(si, fixed_mat)
		return dup_lamp

	if asset_id == &"prop_purdue_tree":
		var dup_tree: Mesh = src_mesh.duplicate(false) as Mesh
		var bark_mat: Material = MaterialLibraryScript.get_bark_wood()
		var leaf_mat: Material = _get_tree_foliage_material()
		for si: int in range(surf_count):
			var cur_mat: Material = dup_tree.surface_get_material(si)
			var mname: String = cur_mat.resource_name.to_lower() if cur_mat != null else ""
			var is_foliage_surf: bool = (
				mname.contains("leaf")
				or mname.contains("leaves")
				or mname.contains("foliage")
				or mname.contains("canopy")
				or (cur_mat == null and si >= 1)
			)
			if is_foliage_surf:
				if cur_mat == null or leaf_mat is ShaderMaterial:
					dup_tree.surface_set_material(si, leaf_mat)
			elif cur_mat == null:
				dup_tree.surface_set_material(si, bark_mat if si == 0 else leaf_mat)
		return dup_tree

	if asset_id == &"prop_parked_sedan":
		var dup_car: Mesh = src_mesh.duplicate(false) as Mesh
		var body_mat: Material = _get_sedan_body_material()
		var assigned_body: bool = false
		for si: int in range(surf_count):
			var cur_mat: Material = dup_car.surface_get_material(si)
			var mname: String = cur_mat.resource_name.to_lower() if cur_mat != null else ""
			if mname.contains("body") or mname.contains("paint") or mname.contains("car") or mname.contains("sedan"):
				dup_car.surface_set_material(si, body_mat)
				assigned_body = true
		if not assigned_body and surf_count > 0:
			dup_car.surface_set_material(0, body_mat)
		return dup_car

	return src_mesh


static func _append_box(st: SurfaceTool, size: Vector3, origin: Vector3, rot: Basis = Basis.IDENTITY) -> void:
	var bm: BoxMesh = BoxMesh.new()
	bm.size = size
	st.append_from(bm, 0, Transform3D(rot, origin))


static func _append_cylinder(
	st: SurfaceTool,
	bottom_r: float,
	top_r: float,
	height: float,
	radial_segs: int,
	center_origin: Vector3,
	rot: Basis = Basis.IDENTITY
) -> void:
	var cm: CylinderMesh = CylinderMesh.new()
	cm.bottom_radius = bottom_r
	cm.top_radius = top_r
	cm.height = height
	cm.radial_segments = radial_segs
	cm.rings = 1
	st.append_from(cm, 0, Transform3D(rot, center_origin))


static func _commit_st_surface(st: SurfaceTool, mat: Material, target: ArrayMesh) -> ArrayMesh:
	if mat != null:
		st.set_material(mat)
	var before_cnt: int = target.get_surface_count()
	var out_mesh: ArrayMesh = st.commit(target)
	if mat != null and out_mesh.get_surface_count() > before_cnt:
		out_mesh.surface_set_material(before_cnt, mat)
	return out_mesh


static func _build_procedural_prop_mesh(asset_id: StringName) -> ArrayMesh:
	var mesh: ArrayMesh = ArrayMesh.new()

	match asset_id:
		&"prop_purdue_tree":
			var st_bark: SurfaceTool = SurfaceTool.new()
			st_bark.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_cylinder(st_bark, 0.36, 0.26, 0.56, 8, Vector3(0.0, 0.28, 0.0))
			_append_cylinder(st_bark, 0.26, 0.14, 3.00, 8, Vector3(0.0, 2.02, 0.0))
			for bi: int in range(3):
				var ang: float = float(bi) * (TAU / 3.0) + 0.35
				var b_rot: Basis = Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, deg_to_rad(30.0))
				var b_off: Vector3 = b_rot * Vector3(0.0, 0.62, 0.0)
				_append_cylinder(st_bark, 0.11, 0.06, 1.24, 6, Vector3(0.0, 2.55, 0.0) + b_off, b_rot)

			var st_leaf: SurfaceTool = SurfaceTool.new()
			st_leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_cylinder(st_leaf, 2.10, 1.50, 2.10, 10, Vector3(0.0, 3.65, 0.0))
			_append_cylinder(st_leaf, 1.72, 1.04, 2.00, 10, Vector3(0.0, 5.35, 0.0), Basis(Vector3.UP, PI * 0.1))
			_append_cylinder(st_leaf, 1.10, 0.24, 1.95, 8, Vector3(0.0, 6.95, 0.0))

			mesh = _commit_st_surface(st_bark, MaterialLibraryScript.get_bark_wood(), mesh)
			var proc_leaf_mat: Material = MaterialLibraryScript.get_foliage()
			if proc_leaf_mat == null:
				proc_leaf_mat = _get_tree_foliage_material()
			mesh = _commit_st_surface(st_leaf, proc_leaf_mat, mesh)
			return mesh

		&"prop_streetlamp":
			var st_iron: SurfaceTool = SurfaceTool.new()
			st_iron.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_cylinder(st_iron, 0.27, 0.22, 0.36, 8, Vector3(0.0, 0.18, 0.0))
			_append_cylinder(st_iron, 0.20, 0.15, 0.32, 8, Vector3(0.0, 0.52, 0.0))
			_append_cylinder(st_iron, 0.13, 0.085, 4.50, 10, Vector3(0.0, 2.93, 0.0))
			_append_box(st_iron, Vector3(0.11, 0.11, 1.05), Vector3(0.0, 5.36, 0.45))
			_append_cylinder(st_iron, 0.30, 0.08, 0.24, 8, Vector3(0.0, 5.34, 0.88))

			var st_bronze: SurfaceTool = SurfaceTool.new()
			st_bronze.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_cylinder(st_bronze, 0.17, 0.17, 0.10, 10, Vector3(0.0, 0.70, 0.0))
			_append_cylinder(st_bronze, 0.13, 0.13, 0.12, 10, Vector3(0.0, 2.95, 0.0))
			_append_cylinder(st_bronze, 0.10, 0.035, 0.28, 8, Vector3(0.0, 5.32, 0.0))

			var st_glow: SurfaceTool = SurfaceTool.new()
			st_glow.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_cylinder(st_glow, 0.17, 0.21, 0.48, 8, Vector3(0.0, 4.98, 0.88))

			mesh = _commit_st_surface(st_iron, MaterialLibraryScript.get_dark_metal(), mesh)
			mesh = _commit_st_surface(st_bronze, MaterialLibraryScript.get_bronze_gold_metal(), mesh)
			mesh = _commit_st_surface(st_glow, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.78, 0.25), 4.5), mesh)
			return mesh

		&"prop_campus_bench":
			var st_frame: SurfaceTool = SurfaceTool.new()
			st_frame.begin(Mesh.PRIMITIVE_TRIANGLES)
			for sx: float in [-0.82, 0.0, 0.82]:
				_append_box(st_frame, Vector3(0.08, 0.40, 0.08), Vector3(sx, 0.20, -0.22))
				_append_box(st_frame, Vector3(0.08, 0.40, 0.08), Vector3(sx, 0.20, 0.22))
				_append_box(st_frame, Vector3(0.08, 0.06, 0.54), Vector3(sx, 0.41, 0.0))
				_append_box(st_frame, Vector3(0.06, 0.44, 0.06), Vector3(sx, 0.65, -0.24), Basis(Vector3.RIGHT, deg_to_rad(-11.0)))
			for ax: float in [-0.88, 0.88]:
				_append_box(st_frame, Vector3(0.06, 0.18, 0.06), Vector3(ax, 0.52, 0.18))
				_append_box(st_frame, Vector3(0.06, 0.05, 0.46), Vector3(ax, 0.62, 0.0))

			var st_slats: SurfaceTool = SurfaceTool.new()
			st_slats.begin(Mesh.PRIMITIVE_TRIANGLES)
			for si: int in range(4):
				var sz: float = -0.17 + float(si) * 0.12
				_append_box(st_slats, Vector3(1.70, 0.05, 0.09), Vector3(0.0, 0.455, sz))
			var back_rot: Basis = Basis(Vector3.RIGHT, deg_to_rad(-11.0))
			for bi: int in range(3):
				var by: float = 0.58 + float(bi) * 0.125
				var bz: float = -0.20 - float(bi) * 0.024
				_append_box(st_slats, Vector3(1.70, 0.085, 0.05), Vector3(0.0, by, bz), back_rot)

			mesh = _commit_st_surface(st_frame, MaterialLibraryScript.get_dark_metal(), mesh)
			mesh = _commit_st_surface(st_slats, MaterialLibraryScript.get_bark_wood(), mesh)
			return mesh

		&"prop_bus_shelter":
			var st_sh: SurfaceTool = SurfaceTool.new()
			st_sh.begin(Mesh.PRIMITIVE_TRIANGLES)
			for px: float in [-1.80, 0.0, 1.80]:
				_append_box(st_sh, Vector3(0.10, 2.42, 0.10), Vector3(px, 1.21, -0.74))
			for fx: float in [-1.80, 1.80]:
				_append_box(st_sh, Vector3(0.09, 2.42, 0.09), Vector3(fx, 1.21, 0.62))
			_append_box(st_sh, Vector3(3.80, 0.14, 1.65), Vector3(0.0, 2.45, -0.02))
			_append_box(st_sh, Vector3(3.54, 2.08, 0.05), Vector3(0.0, 1.20, -0.75))
			_append_box(st_sh, Vector3(2.10, 0.08, 0.44), Vector3(-0.35, 0.46, -0.42))
			_append_box(st_sh, Vector3(0.12, 2.08, 1.24), Vector3(1.36, 1.20, -0.06))

			var st_panel: SurfaceTool = SurfaceTool.new()
			st_panel.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_box(st_panel, Vector3(0.16, 1.48, 0.96), Vector3(1.36, 1.24, -0.06))

			mesh = _commit_st_surface(st_sh, MaterialLibraryScript.get_dark_metal(), mesh)
			mesh = _commit_st_surface(st_panel, MaterialLibraryScript.get_emissive_accent(Color(0.94, 0.78, 0.42), 1.3), mesh)
			return mesh

		&"prop_parked_sedan":
			var st_body: SurfaceTool = SurfaceTool.new()
			st_body.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_box(st_body, Vector3(1.80, 0.56, 4.40), Vector3(0.0, 0.56, 0.0))
			_append_box(st_body, Vector3(1.52, 0.50, 2.18), Vector3(0.0, 1.07, -0.12))

			var st_trim: SurfaceTool = SurfaceTool.new()
			st_trim.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_box(st_trim, Vector3(1.76, 0.24, 0.12), Vector3(0.0, 0.36, 2.20))
			_append_box(st_trim, Vector3(1.76, 0.24, 0.12), Vector3(0.0, 0.36, -2.20))
			_append_box(st_trim, Vector3(1.56, 0.36, 1.88), Vector3(0.0, 1.08, -0.12))
			var wheel_rot: Basis = Basis(Vector3.FORWARD, PI * 0.5)
			for wx: float in [-0.82, 0.82]:
				for wz: float in [-1.36, 1.36]:
					_append_cylinder(st_trim, 0.32, 0.32, 0.24, 10, Vector3(wx, 0.32, wz), wheel_rot)

			var trim_mat: StandardMaterial3D = _get_cached_flat_material(
				&"osm_sedan_trim",
				Color(0.07, 0.08, 0.10, 1.0),
				0.32,
				0.22
			)
			mesh = _commit_st_surface(st_body, _get_sedan_body_material(), mesh)
			mesh = _commit_st_surface(st_trim, trim_mat, mesh)
			return mesh

		&"prop_trash_bin":
			var st_bin: SurfaceTool = SurfaceTool.new()
			st_bin.begin(Mesh.PRIMITIVE_TRIANGLES)
			for ox: float in [-0.27, 0.27]:
				_append_cylinder(st_bin, 0.24, 0.25, 0.78, 8, Vector3(ox, 0.39, 0.0))
				_append_cylinder(st_bin, 0.26, 0.17, 0.18, 8, Vector3(ox, 0.87, 0.0))
			mesh = _commit_st_surface(st_bin, MaterialLibraryScript.get_dark_metal(), mesh)
			return mesh

		&"prop_bollard":
			var st_bol: SurfaceTool = SurfaceTool.new()
			st_bol.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_cylinder(st_bol, 0.11, 0.105, 0.80, 8, Vector3(0.0, 0.40, 0.0))
			_append_cylinder(st_bol, 0.105, 0.04, 0.08, 8, Vector3(0.0, 0.84, 0.0))
			var st_collar: SurfaceTool = SurfaceTool.new()
			st_collar.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_cylinder(st_collar, 0.112, 0.112, 0.07, 8, Vector3(0.0, 0.68, 0.0))
			mesh = _commit_st_surface(st_bol, MaterialLibraryScript.get_dark_metal(), mesh)
			mesh = _commit_st_surface(st_collar, MaterialLibraryScript.get_bronze_gold_metal(), mesh)
			return mesh

		&"prop_barricade":
			var st_conc: SurfaceTool = SurfaceTool.new()
			st_conc.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_box(st_conc, Vector3(2.60, 0.46, 0.72), Vector3(0.0, 0.23, 0.0))

			var st_arm: SurfaceTool = SurfaceTool.new()
			st_arm.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_box(st_arm, Vector3(2.42, 0.56, 0.36), Vector3(0.0, 0.74, 0.0))

			var st_beacon: SurfaceTool = SurfaceTool.new()
			st_beacon.begin(Mesh.PRIMITIVE_TRIANGLES)
			for bx: float in [-0.74, 0.74]:
				_append_box(st_beacon, Vector3(0.60, 0.11, 0.18), Vector3(bx, 1.08, 0.0))

			mesh = _commit_st_surface(st_conc, MaterialLibraryScript.get_sidewalk_concrete(), mesh)
			mesh = _commit_st_surface(st_arm, MaterialLibraryScript.get_dark_metal(), mesh)
			mesh = _commit_st_surface(st_beacon, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.16, 0.18), 3.2), mesh)
			return mesh

		&"prop_caution_cone":
			var st_cone: SurfaceTool = SurfaceTool.new()
			st_cone.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_box(st_cone, Vector3(0.36, 0.06, 0.36), Vector3(0.0, 0.03, 0.0))
			_append_cylinder(st_cone, 0.13, 0.035, 0.64, 8, Vector3(0.0, 0.38, 0.0))
			var cone_mat: StandardMaterial3D = _get_cached_flat_material(
				&"osm_caution_cone",
				Color(0.76, 0.28, 0.07, 1.0),
				0.42,
				0.0
			)
			mesh = _commit_st_surface(st_cone, cone_mat, mesh)
			return mesh

		_:
			var st_def: SurfaceTool = SurfaceTool.new()
			st_def.begin(Mesh.PRIMITIVE_TRIANGLES)
			_append_box(st_def, Vector3(0.8, 0.8, 0.8), Vector3(0.0, 0.4, 0.0))
			mesh = _commit_st_surface(st_def, MaterialLibraryScript.get_dark_metal(), mesh)
			return mesh


static func _get_box_shape(cache_key: StringName, size: Vector3) -> BoxShape3D:
	if _shape_cache.has(cache_key):
		return _shape_cache[cache_key] as BoxShape3D
	var sh: BoxShape3D = BoxShape3D.new()
	sh.size = size
	_shape_cache[cache_key] = sh
	return sh


static func _get_cylinder_shape(cache_key: StringName, radius: float, height: float) -> CylinderShape3D:
	if _shape_cache.has(cache_key):
		return _shape_cache[cache_key] as CylinderShape3D
	var sh: CylinderShape3D = CylinderShape3D.new()
	sh.radius = radius
	sh.height = height
	_shape_cache[cache_key] = sh
	return sh


# ==============================================================================
# 3. Geometry, Orientation & Spatial Clearance Helpers
# ==============================================================================

static func _basis_facing_plus_z(face_xz: Vector2) -> Basis:
	var flen: float = face_xz.length()
	var f: Vector2 = (face_xz / flen) if flen > 1e-6 else Vector2(0.0, 1.0)
	var z_axis: Vector3 = Vector3(f.x, 0.0, f.y)
	var y_axis: Vector3 = Vector3.UP
	var x_axis: Vector3 = Vector3(f.y, 0.0, -f.x)
	return Basis(x_axis, y_axis, z_axis).orthonormalized()


static func _basis_road_checkpoint(tangent_xz: Vector2) -> Basis:
	var tlen: float = tangent_xz.length()
	var t: Vector2 = (tangent_xz / tlen) if tlen > 1e-6 else Vector2(1.0, 0.0)
	var x_axis: Vector3 = Vector3(t.x, 0.0, t.y)
	var y_axis: Vector3 = Vector3.UP
	var z_axis: Vector3 = Vector3(-t.y, 0.0, t.x)
	return Basis(x_axis, y_axis, z_axis).orthonormalized()


static func _dedupe_feature_list(
	owned_var: Variant,
	all_var: Variant
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var seen_ids: Dictionary = {}
	for src_var: Variant in [owned_var, all_var]:
		if typeof(src_var) != TYPE_ARRAY:
			continue
		var arr: Array = src_var as Array
		for item_var: Variant in arr:
			if typeof(item_var) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = item_var as Dictionary
			var fid: String = String(d.get("id", ""))
			if not fid.is_empty():
				if seen_ids.has(fid):
					continue
				seen_ids[fid] = true
			out.append(d)
	return out


static func _is_near_any_point(xz: Vector2, pts: PackedVector2Array, min_dist: float) -> bool:
	var min_sq: float = min_dist * min_dist
	var n: int = pts.size()
	for i: int in range(n):
		if xz.distance_squared_to(pts[i]) < min_sq:
			return true
	return false


static func _is_occupied(xz: Vector2, radius: float, occupied: Array[Vector3]) -> bool:
	for occ: Vector3 in occupied:
		var min_d: float = radius + occ.z
		var dx: float = xz.x - occ.x
		var dz: float = xz.y - occ.y
		if (dx * dx + dz * dz) < (min_d * min_d):
			return true
	return false


static func _is_inside_chunk_safe(xz: Vector2, chunk: Vector2i) -> bool:
	if OsmCampusLoaderScript.world_to_chunk(xz) != chunk:
		return false
	var c_rect: Rect2 = OsmCampusLoaderScript.chunk_to_world_rect(chunk)
	if xz.x < c_rect.position.x + 0.15 or xz.x > c_rect.position.x + c_rect.size.x - 0.15:
		return false
	if xz.y < c_rect.position.y + 0.15 or xz.y > c_rect.position.y + c_rect.size.y - 0.15:
		return false
	return true


static func _validate_prop_candidate(
	xz: Vector2,
	chunk: Vector2i,
	use_clip: bool,
	clip_rect: Rect2,
	occ_radius: float,
	bldg_margin_m: float,
	forbid_road: bool,
	road_margin_m: float,
	entrances_xz: PackedVector2Array,
	portals_xz: PackedVector2Array,
	bot_spawns_xz: PackedVector2Array,
	occupied: Array[Vector3]
) -> bool:
	if not xz.is_finite():
		return false
	if not _is_inside_chunk_safe(xz, chunk):
		return false
	if use_clip and not clip_rect.has_point(xz):
		return false
	if xz.distance_to(PLAYER_SAFE_ORIGIN_XZ) < 8.5:
		return false
	if _is_Occupied_or_Blocked(xz, occ_radius, entrances_xz, portals_xz, bot_spawns_xz, occupied):
		return false
	if forbid_road and OsmCampusLoaderScript.is_point_on_any_road(xz, road_margin_m):
		return false
	if OsmCampusLoaderScript.is_point_inside_any_building(xz, maxf(1.6, bldg_margin_m)):
		return false
	return true


static func _is_Occupied_or_Blocked(
	xz: Vector2,
	occ_radius: float,
	entrances_xz: PackedVector2Array,
	portals_xz: PackedVector2Array,
	bot_spawns_xz: PackedVector2Array,
	occupied: Array[Vector3]
) -> bool:
	if _is_occupied(xz, occ_radius, occupied):
		return true
	if _is_near_any_point(xz, entrances_xz, 3.2 + occ_radius * 0.25):
		return true
	if _is_near_any_point(xz, portals_xz, 4.2 + occ_radius * 0.25):
		return true
	if _is_near_any_point(xz, bot_spawns_xz, 2.6 + occ_radius * 0.5):
		return true
	return false


static func _validate_footprint_corners(
	center_xz: Vector2,
	rot_basis: Basis,
	half_x: float,
	half_z: float,
	bldg_margin_m: float,
	forbid_road: bool,
	road_margin_m: float
) -> bool:
	var rx: Vector2 = Vector2(rot_basis.x.x, rot_basis.x.z)
	var rz: Vector2 = Vector2(rot_basis.z.x, rot_basis.z.z)
	var eff_bldg_margin: float = maxf(1.6, bldg_margin_m)
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var corner_xz: Vector2 = center_xz + rx * (sx * half_x) + rz * (sz * half_z)
			if corner_xz.distance_to(PLAYER_SAFE_ORIGIN_XZ) < 8.0:
				return false
			if forbid_road and OsmCampusLoaderScript.is_point_on_any_road(corner_xz, road_margin_m):
				return false
			if OsmCampusLoaderScript.is_point_inside_any_building(corner_xz, eff_bldg_margin):
				return false
	return true


static func _sample_polyline(
	points: PackedVector2Array,
	start_s: float,
	step_s: float,
	end_trim_m: float = 0.0
) -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	var pt_count: int = points.size()
	if pt_count < 2 or step_s <= 0.1:
		return samples

	var total_len: float = 0.0
	for i: int in range(pt_count - 1):
		total_len += points[i].distance_to(points[i + 1])

	var max_s: float = total_len - maxf(0.0, end_trim_m)
	var next_s: float = maxf(start_s, end_trim_m)
	if next_s > max_s:
		return samples

	var accum: float = 0.0
	for i: int in range(pt_count - 1):
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var seg_vec: Vector2 = b - a
		var seg_len: float = seg_vec.length()
		if seg_len <= 1e-4:
			continue
		var tangent: Vector2 = seg_vec / seg_len
		var normal: Vector2 = Vector2(-tangent.y, tangent.x)
		while next_s <= accum + seg_len and next_s <= max_s:
			var local_t: float = (next_s - accum) / seg_len
			var pos_xz: Vector2 = a.lerp(b, clampf(local_t, 0.0, 1.0))
			samples.append({
				"pos": pos_xz,
				"tangent": tangent,
				"normal": normal,
				"s": next_s,
				"seg_len": seg_len,
			})
			next_s += step_s
		accum += seg_len
		if next_s > max_s:
			break
	return samples


# ==============================================================================
# 4. Chunk & Sector Street Life Builders
# ==============================================================================

static func build_sector_street_life(rect_xz: Rect2, local_origin_xz: Vector2 = Vector2.ZERO) -> Node3D:
	OsmCampusLoaderScript.ensure_loaded()
	var sector_root: Node3D = Node3D.new()
	sector_root.name = "SectorStreetLife"
	sector_root.position = Vector3.ZERO
	sector_root.scale = Vector3.ONE

	if rect_xz.size.x == 0.0 or rect_xz.size.y == 0.0:
		return sector_root

	var norm_rect: Rect2 = rect_xz.abs()
	var min_cx: int = floori(norm_rect.position.x / OsmCampusLoaderScript.CHUNK_SIZE_M)
	var max_cx: int = floori((norm_rect.position.x + norm_rect.size.x - 1e-4) / OsmCampusLoaderScript.CHUNK_SIZE_M)
	var min_cy: int = floori(norm_rect.position.y / OsmCampusLoaderScript.CHUNK_SIZE_M)
	var max_cy: int = floori((norm_rect.position.y + norm_rect.size.y - 1e-4) / OsmCampusLoaderScript.CHUNK_SIZE_M)

	var opts: Dictionary = {
		"clip_rect_xz": norm_rect,
		"local_origin_xz": local_origin_xz,
	}
	for cy: int in range(min_cy, max_cy + 1):
		for cx: int in range(min_cx, max_cx + 1):
			var chunk: Vector2i = Vector2i(cx, cy)
			var chunk_node: Node3D = build_chunk_street_life(chunk, opts)
			if is_instance_valid(chunk_node):
				if chunk_node.get_child_count() > 0:
					sector_root.add_child(chunk_node)
				else:
					chunk_node.free()
	return sector_root


static func build_chunk_street_life(chunk: Vector2i, options: Dictionary = {}) -> Node3D:
	_ensure_keepout()
	return emit_chunk_street_life_plan(compute_chunk_street_life_plan(chunk, options))


## MAP lod: warms every lazy static cache the placement pass touches (loader, terrain, road / tree / plaza grids,
## outpost specs, collision shapes) on the MAIN thread, so compute_chunk_street_life_plan() can then run on
## WorkerThreadPool threads (it only reads shared state afterwards). Safe to call repeatedly.
static func prewarm_threaded_plan() -> void:
	OsmCampusLoaderScript.ensure_loaded()
	_terrain_h(Vector2.ZERO)
	_ensure_plazas()
	_ensure_road_grid()
	_ensure_tree_grid()
	_ensure_noprop()
	_ensure_keepout()
	_ensure_outpost_specs_cached()
	OsmCampusLoaderScript.is_point_on_any_road(Vector2.ZERO, 0.5)
	OsmCampusLoaderScript.is_point_inside_any_building(Vector2.ZERO, 2.8)
	compute_chunk_street_life_plan(Vector2i.ZERO, {})


## Placement pass of build_chunk_street_life (pure data: no nodes, no scene tree). Thread-safe once
## prewarm_threaded_plan() has run. Feed the result to emit_chunk_street_life_plan() on the main thread.
static func compute_chunk_street_life_plan(chunk: Vector2i, options: Dictionary = {}) -> Dictionary:
	OsmCampusLoaderScript.ensure_loaded()

	var seed_val: int = ((chunk.x * 73856093) ^ (chunk.y * 19349663) ^ 0x5A17BEEF) & 0x7FFFFFFF
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_val if seed_val != 0 else 1

	var clip_rect: Rect2 = Rect2()
	var use_clip: bool = false
	if options.has("clip_rect_xz"):
		var cr_var: Variant = options["clip_rect_xz"]
		if cr_var is Rect2:
			var raw_cr: Rect2 = (cr_var as Rect2).abs()
			if raw_cr.size.x > 0.0 and raw_cr.size.y > 0.0:
				clip_rect = raw_cr
				use_clip = true

	var local_origin_xz: Vector2 = Vector2.ZERO
	if options.has("local_origin_xz"):
		var lo_var: Variant = options["local_origin_xz"]
		if lo_var is Vector2:
			local_origin_xz = lo_var as Vector2
	var emit_offset: Vector3 = Vector3(-local_origin_xz.x, 0.0, -local_origin_xz.y)

	var chunk_data: Dictionary = OsmCampusLoaderScript.get_chunk_data(chunk)
	var chunk_rect: Rect2 = OsmCampusLoaderScript.chunk_to_world_rect(chunk)

	var roads: Array[Dictionary] = _dedupe_feature_list(
		chunk_data.get("owned_roads", []),
		chunk_data.get("roads", [])
	)
	var walkways: Array[Dictionary] = _dedupe_feature_list(
		chunk_data.get("owned_walkways", []),
		chunk_data.get("walkways", [])
	)
	var plazas: Array[Dictionary] = _dedupe_feature_list(
		chunk_data.get("owned_plazas", []),
		chunk_data.get("plazas", [])
	)
	var nearby_buildings: Array[Dictionary] = _dedupe_feature_list(
		chunk_data.get("buildings", []),
		chunk_data.get("nearby_buildings", [])
	)

	if roads.is_empty() and walkways.is_empty() and plazas.is_empty():
		return {"chunk": chunk}

	var entrances_xz: PackedVector2Array = PackedVector2Array()
	var portals_xz: PackedVector2Array = PackedVector2Array()
	for bldg: Dictionary in nearby_buildings:
		var ents_var: Variant = bldg.get("entrances", [])
		if ents_var is Array:
			var ents_arr: Array = ents_var as Array
			for ent_item: Variant in ents_arr:
				if ent_item is Dictionary:
					var pv_var: Variant = (ent_item as Dictionary).get("pos_vec2", null)
					if pv_var is Vector2:
						entrances_xz.append(pv_var as Vector2)
		var ports_var: Variant = bldg.get("portals", [])
		if ports_var is Array:
			var ports_arr: Array = ports_var as Array
			for port_item: Variant in ports_arr:
				if port_item is Dictionary:
					var wp_var: Variant = (port_item as Dictionary).get("world_pos", null)
					if wp_var is Vector3:
						var wp3: Vector3 = wp_var as Vector3
						portals_xz.append(Vector2(wp3.x, wp3.z))

	var crossings_xz: PackedVector2Array = PackedVector2Array()
	for ww: Dictionary in walkways:
		var fw_type: String = String(ww.get("footway_type", "")).to_lower()
		if fw_type == "crossing":
			var wpts_var: Variant = ww.get("points", PackedVector2Array())
			if wpts_var is PackedVector2Array:
				var wpts: PackedVector2Array = wpts_var as PackedVector2Array
				for pi: int in range(wpts.size()):
					crossings_xz.append(wpts[pi])
				if wpts.size() >= 2:
					crossings_xz.append(wpts[0].lerp(wpts[wpts.size() - 1], 0.5))

	var road_endpoints_xz: PackedVector2Array = PackedVector2Array()
	for rd: Dictionary in roads:
		var rpts_var: Variant = rd.get("points", PackedVector2Array())
		if rpts_var is PackedVector2Array:
			var rpts: PackedVector2Array = rpts_var as PackedVector2Array
			var rpc: int = rpts.size()
			if rpc >= 2:
				road_endpoints_xz.append(rpts[0])
				road_endpoints_xz.append(rpts[rpc - 1])

	var bot_spawns_xz: PackedVector2Array = PackedVector2Array()
	var chunk_outpost_centers: Array[Vector2] = []
	var all_outposts: Array[Dictionary] = _ensure_outpost_specs_cached()
	var expanded_chunk_rect: Rect2 = chunk_rect.grow(24.0)
	for op_spec: Dictionary in all_outposts:
		var op_center_var: Variant = op_spec.get("center", Vector3.ZERO)
		if op_center_var is Vector3:
			var op_c3: Vector3 = op_center_var as Vector3
			var op_c2: Vector2 = Vector2(op_c3.x, op_c3.z)
			if expanded_chunk_rect.has_point(op_c2):
				chunk_outpost_centers.append(op_c2)
				var u_list_var: Variant = op_spec.get("units", [])
				if u_list_var is Array:
					for u_item: Variant in (u_list_var as Array):
						if u_item is Dictionary:
							var sp_var: Variant = (u_item as Dictionary).get("spawn_pos", Vector3.ZERO)
							if sp_var is Vector3:
								var sp3: Vector3 = sp_var as Vector3
								bot_spawns_xz.append(Vector2(sp3.x, sp3.z))
				var wps_var: Variant = op_spec.get("patrol_waypoints", [])
				if wps_var is Array:
					for wp_item: Variant in (wps_var as Array):
						if wp_item is Vector3:
							var wp3: Vector3 = wp_item as Vector3
							bot_spawns_xz.append(Vector2(wp3.x, wp3.z))

	var occupied: Array[Vector3] = []
	var colliders: Array[Dictionary] = []

	var tree_xforms: Array[Transform3D] = []
	var lamp_xforms: Array[Transform3D] = []
	var lamp_world_xzs: Array[Vector2] = []
	var banner_xforms: Array[Transform3D] = []
	var bench_xforms: Array[Transform3D] = []
	var bin_xforms: Array[Transform3D] = []
	var bollard_xforms: Array[Transform3D] = []
	var hydrant_xforms: Array[Transform3D] = []
	var kiosk_xforms: Array[Transform3D] = []
	var kiosk_label_specs: Array[Dictionary] = []
	var shelter_xforms: Array[Transform3D] = []
	var rack_xforms: Array[Transform3D] = []
	var scooter_xforms: Array[Transform3D] = []
	var sedan_xforms: Array[Transform3D] = []
	var sedan_colors: Array[Color] = []
	var checkpoint_xforms: Array[Transform3D] = []
	var barricade_xforms: Array[Transform3D] = []
	var cone_xforms: Array[Transform3D] = []

	var sh_tree: CylinderShape3D = _get_cylinder_shape(&"col:tree", 0.30, 3.20)
	var sh_lamp: CylinderShape3D = _get_cylinder_shape(&"col:lamp", 0.22, 5.30)
	var sh_bench: BoxShape3D = _get_box_shape(&"col:bench", Vector3(1.90, 0.85, 0.62))
	var sh_hydrant: CylinderShape3D = _get_cylinder_shape(&"col:hydrant", 0.21, 0.84)
	var sh_kiosk: BoxShape3D = _get_box_shape(&"col:kiosk", Vector3(1.36, 2.58, 0.72))
	var sh_shelter: BoxShape3D = _get_box_shape(&"col:shelter", Vector3(3.80, 2.50, 1.65))
	var sh_rack: BoxShape3D = _get_box_shape(&"col:rack", Vector3(2.40, 0.85, 0.70))
	var sh_sedan: BoxShape3D = _get_box_shape(&"col:sedan", Vector3(1.86, 1.44, 4.48))
	var sh_barricade: BoxShape3D = _get_box_shape(&"col:barricade", Vector3(2.60, 1.15, 0.72))
	var sh_chk_gh: BoxShape3D = _get_box_shape(&"col:chk_gh", Vector3(5.60, 8.40, 6.00))
	var sh_chk_beam: BoxShape3D = _get_box_shape(&"col:chk_beam", Vector3(4.40, 2.40, 31.00))

	# --------------------------------------------------------------------------
	# Layer 8A: AURELIUS Street Checkpoints (placed first on wide arterials)
	# --------------------------------------------------------------------------
	for rd: Dictionary in roads:
		if checkpoint_xforms.size() >= 1 or not STREET_CHECKPOINTS_ENABLED:
			break
		var hw: String = String(rd.get("highway", "")).to_lower()
		var svc: String = String(rd.get("service", "")).to_lower()
		var rw: float = float(rd.get("width_m", 6.0))
		var rlen: float = float(rd.get("length_m", 0.0))
		if svc != "" or rw < 7.2 or rlen < 30.0:
			continue
		if hw != "primary" and hw != "secondary" and hw != "tertiary" and hw != "unclassified":
			continue
		var rpts_var: Variant = rd.get("points", PackedVector2Array())
		if not (rpts_var is PackedVector2Array):
			continue
		var chk_samples: Array[Dictionary] = _sample_polyline(rpts_var as PackedVector2Array, 22.0, 36.0, 18.0)
		for csmp: Dictionary in chk_samples:
			var cxz: Vector2 = csmp["pos"] as Vector2
			var tang: Vector2 = csmp["tangent"] as Vector2
			var norm: Vector2 = csmp["normal"] as Vector2
			if not _is_inside_chunk_safe(cxz, chunk):
				continue
			if use_clip and not clip_rect.has_point(cxz):
				continue
			if cxz.distance_to(PLAYER_SAFE_ORIGIN_XZ) < 90.0:
				continue
			if _is_near_any_point(cxz, road_endpoints_xz, 18.0) or _is_near_any_point(cxz, crossings_xz, 14.0):
				continue
			if _is_Occupied_or_Blocked(cxz, 6.0, entrances_xz, portals_xz, bot_spawns_xz, occupied):
				continue
			var chk_basis: Basis = _basis_road_checkpoint(tang)
			var wing_left: Vector2 = cxz - norm * 13.7
			var wing_right: Vector2 = cxz + norm * 13.7
			if OsmCampusLoaderScript.is_point_on_any_road(wing_left, 0.5) or OsmCampusLoaderScript.is_point_on_any_road(wing_right, 0.5):
				continue
			if (
				OsmCampusLoaderScript.is_point_inside_any_building(cxz, 2.8)
				or OsmCampusLoaderScript.is_point_inside_any_building(wing_left, 2.8)
				or OsmCampusLoaderScript.is_point_inside_any_building(wing_right, 2.8)
			):
				continue
			if not _validate_footprint_corners(cxz, chk_basis, 3.0, 16.8, 2.5, false, 0.0):
				continue

			var emit_pos: Vector3 = Vector3(cxz.x, 0.0, cxz.y) + emit_offset
			checkpoint_xforms.append(Transform3D(chk_basis, emit_pos))
			occupied.append(Vector3(cxz.x, cxz.y, 4.5))
			occupied.append(Vector3(wing_left.x, wing_left.y, 4.2))
			occupied.append(Vector3(wing_right.x, wing_right.y, 4.2))
			colliders.append({
				"shape": sh_chk_gh,
				"xform": Transform3D(chk_basis, emit_pos + chk_basis * Vector3(0.0, 4.2, -13.7)),
			})
			colliders.append({
				"shape": sh_chk_gh,
				"xform": Transform3D(chk_basis, emit_pos + chk_basis * Vector3(0.0, 4.2, 13.7)),
			})
			colliders.append({
				"shape": sh_chk_beam,
				"xform": Transform3D(chk_basis, emit_pos + chk_basis * Vector3(0.0, 8.2, 0.0)),
			})

			for side_s: float in [-1.0, 1.0]:
				var bar_xz: Vector2 = cxz + tang * 6.5 + norm * (side_s * (0.5 * rw + 1.8))
				var bar_basis: Basis = _basis_facing_plus_z(-tang)
				if _validate_prop_candidate(bar_xz, chunk, use_clip, clip_rect, 1.6, 2.0, true, 0.85, entrances_xz, portals_xz, bot_spawns_xz, occupied):
					if _validate_footprint_corners(bar_xz, bar_basis, 1.32, 0.40, 1.8, true, 0.80):
						var bar_emit: Vector3 = Vector3(bar_xz.x, 0.0, bar_xz.y) + emit_offset
						barricade_xforms.append(Transform3D(bar_basis, bar_emit))
						occupied.append(Vector3(bar_xz.x, bar_xz.y, 1.35))
						colliders.append({
							"shape": sh_barricade,
							"xform": Transform3D(bar_basis, bar_emit + Vector3(0.0, 0.575, 0.0)),
						})
						var chk_bar_tang: Vector2 = Vector2(bar_basis.x.x, bar_basis.x.z)
						for chk_cs: float in [-1.95, 1.95]:
							var chk_cone_xz: Vector2 = bar_xz + chk_bar_tang * chk_cs
							if _validate_prop_candidate(chk_cone_xz, chunk, use_clip, clip_rect, 0.35, 1.85, true, 0.85, entrances_xz, portals_xz, bot_spawns_xz, occupied):
								cone_xforms.append(Transform3D(Basis.IDENTITY, Vector3(chk_cone_xz.x, 0.0, chk_cone_xz.y) + emit_offset))
								occupied.append(Vector3(chk_cone_xz.x, chk_cone_xz.y, 0.38))
			break

	# --------------------------------------------------------------------------
	# Layer 2: Purdue Streetlamps, Lamp Banners & Warm-Amber Light Pools (<= 4)
	# --------------------------------------------------------------------------
	var lamp_idx_counter: int = 0
	for rd: Dictionary in roads:
		var svc: String = String(rd.get("service", "")).to_lower()
		var rw: float = float(rd.get("width_m", 6.0))
		if svc != "" and rw < 5.5:
			continue
		var rpts_var: Variant = rd.get("points", PackedVector2Array())
		if not (rpts_var is PackedVector2Array):
			continue
		var lamp_samples: Array[Dictionary] = _sample_polyline(rpts_var as PackedVector2Array, 10.0, 28.0, 5.0)
		for lsmp: Dictionary in lamp_samples:
			if lamp_xforms.size() >= 28:
				break
			var base_xz: Vector2 = lsmp["pos"] as Vector2
			var norm: Vector2 = lsmp["normal"] as Vector2
			var side: float = 1.0 if (lamp_idx_counter % 2 == 0) else -1.0
			lamp_idx_counter += 1
			var curb_off: float = 0.5 * rw + 1.25
			var lxz: Vector2 = base_xz + norm * (side * curb_off)
			var face_dir: Vector2 = -norm * side
			if not _validate_prop_candidate(lxz, chunk, use_clip, clip_rect, 1.4, 1.9, true, 0.78, entrances_xz, portals_xz, bot_spawns_xz, occupied):
				continue
			var arm_tip_xz: Vector2 = lxz + face_dir * 0.95
			if OsmCampusLoaderScript.is_point_inside_any_building(arm_tip_xz, 1.6):
				continue
			var l_basis: Basis = _basis_facing_plus_z(face_dir)
			var l_emit: Vector3 = Vector3(lxz.x, 0.0, lxz.y) + emit_offset
			lamp_xforms.append(Transform3D(l_basis, l_emit))
			lamp_world_xzs.append(lxz)
			occupied.append(Vector3(lxz.x, lxz.y, 1.35))
			colliders.append({
				"shape": sh_lamp,
				"xform": Transform3D(Basis.IDENTITY, l_emit + Vector3(0.0, 2.65, 0.0)),
			})
			if rng.randf() < 0.56:
				banner_xforms.append(Transform3D(l_basis, l_emit + Vector3(0.0, 2.95, 0.0)))

	for ww: Dictionary in walkways:
		if lamp_xforms.size() >= 38:
			break
		var fw_type: String = String(ww.get("footway_type", "")).to_lower()
		var ww_w: float = float(ww.get("width_m", 2.0))
		var ww_len: float = float(ww.get("length_m", 0.0))
		if fw_type == "crossing" or ww_w < 2.2 or ww_len < 20.0:
			continue
		var wpts_var: Variant = ww.get("points", PackedVector2Array())
		if not (wpts_var is PackedVector2Array):
			continue
		var w_samples: Array[Dictionary] = _sample_polyline(wpts_var as PackedVector2Array, 12.0, 29.0, 6.0)
		for wsmp: Dictionary in w_samples:
			if lamp_xforms.size() >= 38:
				break
			var base_xz: Vector2 = wsmp["pos"] as Vector2
			var norm: Vector2 = wsmp["normal"] as Vector2
			var side: float = 1.0 if (lamp_idx_counter % 2 == 0) else -1.0
			lamp_idx_counter += 1
			var lxz: Vector2 = base_xz + norm * (side * (0.5 * ww_w + 1.05))
			var face_dir: Vector2 = -norm * side
			if not _validate_prop_candidate(lxz, chunk, use_clip, clip_rect, 1.4, 1.9, true, 0.85, entrances_xz, portals_xz, bot_spawns_xz, occupied):
				continue
			var arm_tip_xz: Vector2 = lxz + face_dir * 0.95
			if OsmCampusLoaderScript.is_point_inside_any_building(arm_tip_xz, 1.6):
				continue
			var l_basis: Basis = _basis_facing_plus_z(face_dir)
			var l_emit: Vector3 = Vector3(lxz.x, 0.0, lxz.y) + emit_offset
			lamp_xforms.append(Transform3D(l_basis, l_emit))
			lamp_world_xzs.append(lxz)
			occupied.append(Vector3(lxz.x, lxz.y, 1.35))
			colliders.append({
				"shape": sh_lamp,
				"xform": Transform3D(Basis.IDENTITY, l_emit + Vector3(0.0, 2.65, 0.0)),
			})
			if rng.randf() < 0.55:
				banner_xforms.append(Transform3D(l_basis, l_emit + Vector3(0.0, 2.95, 0.0)))

	# --------------------------------------------------------------------------
	# Layer 5: CityBus Shelters along major transit corridors
	# --------------------------------------------------------------------------
	for rd: Dictionary in roads:
		if shelter_xforms.size() >= 2:
			break
		var rname: String = (String(rd.get("name", "")) + " " + String(rd.get("alt_name", ""))).to_lower()
		var hw: String = String(rd.get("highway", "")).to_lower()
		var svc: String = String(rd.get("service", "")).to_lower()
		var rw: float = float(rd.get("width_m", 6.0))
		if svc != "":
			continue
		var is_transit_corridor: bool = (
			rname.contains("mitch daniels")
			or rname.contains("state")
			or rname.contains("northwestern")
			or rname.contains("grant")
			or rname.contains("university")
			or rname.contains("stadium")
			or ((hw == "primary" or hw == "secondary" or hw == "tertiary") and rw >= 7.5)
		)
		if not is_transit_corridor:
			continue
		var rpts_var: Variant = rd.get("points", PackedVector2Array())
		if not (rpts_var is PackedVector2Array):
			continue
		var sh_samples: Array[Dictionary] = _sample_polyline(rpts_var as PackedVector2Array, 38.0, 140.0, 16.0)
		for ssmp: Dictionary in sh_samples:
			if shelter_xforms.size() >= 2:
				break
			var base_xz: Vector2 = ssmp["pos"] as Vector2
			var norm: Vector2 = ssmp["normal"] as Vector2
			if _is_near_any_point(base_xz, road_endpoints_xz, 14.0) or _is_near_any_point(base_xz, crossings_xz, 10.0):
				continue
			for side_s: float in [1.0, -1.0]:
				var sh_xz: Vector2 = base_xz + norm * (side_s * (0.5 * rw + 2.25))
				var face_road: Vector2 = -norm * side_s
				var sh_basis: Basis = _basis_facing_plus_z(face_road)
				if not _validate_prop_candidate(sh_xz, chunk, use_clip, clip_rect, 2.4, 2.3, true, 0.90, entrances_xz, portals_xz, bot_spawns_xz, occupied):
					continue
				if not _validate_footprint_corners(sh_xz, sh_basis, 1.95, 0.88, 1.65, true, 0.82):
					continue
				var sh_emit: Vector3 = Vector3(sh_xz.x, 0.0, sh_xz.y) + emit_offset
				shelter_xforms.append(Transform3D(sh_basis, sh_emit))
				occupied.append(Vector3(sh_xz.x, sh_xz.y, 2.55))
				colliders.append({
					"shape": sh_shelter,
					"xform": Transform3D(sh_basis, sh_emit + Vector3(0.0, 1.25, 0.0)),
				})
				break

	# --------------------------------------------------------------------------
	# Layer 4: Illuminated Purdue Wayfinding Kiosks + Dual-Sided Label3D
	# --------------------------------------------------------------------------
	for ww: Dictionary in walkways:
		if kiosk_xforms.size() >= 2:
			break
		var fw_type: String = String(ww.get("footway_type", "")).to_lower()
		var ww_w: float = float(ww.get("width_m", 2.0))
		var ww_len: float = float(ww.get("length_m", 0.0))
		if fw_type == "crossing" or ww_len < 22.0:
			continue
		var wpts_var: Variant = ww.get("points", PackedVector2Array())
		if not (wpts_var is PackedVector2Array):
			continue
		var k_samples: Array[Dictionary] = _sample_polyline(wpts_var as PackedVector2Array, 14.0, 68.0, 8.0)
		for ksmp: Dictionary in k_samples:
			if kiosk_xforms.size() >= 2:
				break
			var base_xz: Vector2 = ksmp["pos"] as Vector2
			var norm: Vector2 = ksmp["normal"] as Vector2
			var kxz: Vector2 = base_xz + norm * (0.5 * ww_w + 1.45)
			var too_close_kiosk: bool = false
			for prev_k: Dictionary in kiosk_label_specs:
				var prev_kxz: Vector2 = prev_k["world_xz"] as Vector2
				if kxz.distance_squared_to(prev_kxz) < (48.0 * 48.0):
					too_close_kiosk = true
					break
			if too_close_kiosk:
				continue
			if not _validate_prop_candidate(kxz, chunk, use_clip, clip_rect, 1.6, 2.3, true, 1.55, entrances_xz, portals_xz, bot_spawns_xz, occupied):
				continue
			var k_basis: Basis = _basis_facing_plus_z(-norm)
			if not _validate_footprint_corners(kxz, k_basis, 0.72, 0.40, 2.2, true, 1.5):
				continue
			var nearest_named: Array[Dictionary] = OsmCampusLoaderScript.get_nearest_buildings(kxz, 2, 280.0, true)
			if nearest_named.is_empty():
				continue
			var k_emit: Vector3 = Vector3(kxz.x, 0.0, kxz.y) + emit_offset
			var k_text: String = _format_kiosk_wayfinding_text(kxz, nearest_named)
			kiosk_xforms.append(Transform3D(k_basis, k_emit))
			kiosk_label_specs.append({
				"world_xz": kxz,
				"emit_origin": k_emit,
				"basis": k_basis,
				"text": k_text,
			})
			occupied.append(Vector3(kxz.x, kxz.y, 1.75))
			colliders.append({
				"shape": sh_kiosk,
				"xform": Transform3D(k_basis, k_emit + Vector3(0.0, 1.29, 0.0)),
			})

	# --------------------------------------------------------------------------
	# Layer 1: Mature Purdue Oaks in lawns/parks/gardens & walkway tree-lawns
	# --------------------------------------------------------------------------
	for pl: Dictionary in plazas:
		if tree_xforms.size() >= 38:
			break
		var p_kind: String = String(pl.get("kind", "")).to_lower()
		var p_surf: String = String(pl.get("surface", "")).to_lower()
		var p_name: String = String(pl.get("name", "")).to_lower()
		if (
			p_kind.contains("fountain")
			or p_kind.contains("water")
			or p_kind.contains("pitch")
			or p_surf.contains("water")
			or p_surf.contains("asphalt")
			or p_name.contains("fountain")
		):
			continue
		var is_green: bool = (
			p_kind == "park_mall"
			or p_kind == "grass"
			or p_kind == "garden"
			or p_surf == "grass"
			or p_surf == "turf"
			or p_surf == "meadow"
		)
		if not is_green:
			continue
		var aabb_var: Variant = pl.get("aabb_xz", Rect2())
		var outer_var: Variant = pl.get("outer_ring", PackedVector2Array())
		var holes_var: Variant = pl.get("hole_rings", [])
		if not (aabb_var is Rect2) or not (outer_var is PackedVector2Array):
			continue
		var inter_rect: Rect2 = (aabb_var as Rect2).intersection(chunk_rect)
		if inter_rect.size.x < 6.0 or inter_rect.size.y < 6.0:
			continue
		var outer_ring: PackedVector2Array = outer_var as PackedVector2Array
		var hole_rings: Array = holes_var as Array if holes_var is Array else []

		var step_m: float = 15.0
		var start_x: float = inter_rect.position.x + 4.5
		var end_x: float = inter_rect.position.x + inter_rect.size.x - 4.5
		var start_z: float = inter_rect.position.y + 4.5
		var end_z: float = inter_rect.position.y + inter_rect.size.y - 4.5
		var gx: float = start_x
		while gx <= end_x and tree_xforms.size() < 38:
			var gz: float = start_z
			while gz <= end_z and tree_xforms.size() < 38:
				var txz: Vector2 = Vector2(
					gx + rng.randf_range(-3.2, 3.2),
					gz + rng.randf_range(-3.2, 3.2)
				)
				gz += step_m
				if not OsmCampusLoaderScript.is_point_inside_polygon_xz(txz, outer_ring, hole_rings):
					continue
				if not _validate_prop_candidate(txz, chunk, use_clip, clip_rect, 3.4, 3.0, true, 2.4, entrances_xz, portals_xz, bot_spawns_xz, occupied):
					continue
				var t_yaw: float = rng.randf_range(0.0, TAU)
				var t_sc: float = rng.randf_range(0.85, 1.20)
				var t_basis: Basis = Basis(Vector3.UP, t_yaw).scaled(Vector3.ONE * t_sc)
				var t_emit: Vector3 = Vector3(txz.x, 0.0, txz.y) + emit_offset
				tree_xforms.append(Transform3D(t_basis, t_emit))
				occupied.append(Vector3(txz.x, txz.y, 3.4))
				colliders.append({
					"shape": sh_tree,
					"xform": Transform3D(Basis.IDENTITY, t_emit + Vector3(0.0, 1.60, 0.0)),
				})
			gx += step_m

	for ww: Dictionary in walkways:
		if tree_xforms.size() >= 42:
			break
		var fw_type: String = String(ww.get("footway_type", "")).to_lower()
		var ww_w: float = float(ww.get("width_m", 2.0))
		var ww_len: float = float(ww.get("length_m", 0.0))
		if fw_type == "crossing" or ww_len < 24.0:
			continue
		var wpts_var: Variant = ww.get("points", PackedVector2Array())
		if not (wpts_var is PackedVector2Array):
			continue
		var wt_samples: Array[Dictionary] = _sample_polyline(wpts_var as PackedVector2Array, 16.0, 32.0, 8.0)
		for wts: Dictionary in wt_samples:
			if tree_xforms.size() >= 42:
				break
			var base_xz: Vector2 = wts["pos"] as Vector2
			var norm: Vector2 = wts["normal"] as Vector2
			var side_t: float = 1.0 if rng.randf() < 0.5 else -1.0
			var lat_off: float = 0.5 * ww_w + rng.randf_range(3.3, 5.2)
			var txz: Vector2 = base_xz + norm * (side_t * lat_off)
			if not _validate_prop_candidate(txz, chunk, use_clip, clip_rect, 3.4, 3.0, true, 2.4, entrances_xz, portals_xz, bot_spawns_xz, occupied):
				continue
			var t_yaw: float = rng.randf_range(0.0, TAU)
			var t_sc: float = rng.randf_range(0.85, 1.20)
			var t_basis: Basis = Basis(Vector3.UP, t_yaw).scaled(Vector3.ONE * t_sc)
			var t_emit: Vector3 = Vector3(txz.x, 0.0, txz.y) + emit_offset
			tree_xforms.append(Transform3D(t_basis, t_emit))
			occupied.append(Vector3(txz.x, txz.y, 3.4))
			colliders.append({
				"shape": sh_tree,
				"xform": Transform3D(Basis.IDENTITY, t_emit + Vector3(0.0, 1.60, 0.0)),
			})

	# --------------------------------------------------------------------------
	# Layer 3: Campus Benches, Trash Bins, Bollards & Fire Hydrants
	# --------------------------------------------------------------------------
	for ww: Dictionary in walkways:
		var fw_type: String = String(ww.get("footway_type", "")).to_lower()
		var ww_w: float = float(ww.get("width_m", 2.0))
		var ww_len: float = float(ww.get("length_m", 0.0))
		var wpts_var: Variant = ww.get("points", PackedVector2Array())
		if not (wpts_var is PackedVector2Array):
			continue
		var wpts: PackedVector2Array = wpts_var as PackedVector2Array

		if fw_type == "crossing" and wpts.size() >= 2 and bollard_xforms.size() < 20:
			for end_i: int in [0, wpts.size() - 1]:
				var c_pt: Vector2 = wpts[end_i]
				var other_pt: Vector2 = wpts[wpts.size() - 1 - end_i]
				var c_dir: Vector2 = (c_pt - other_pt).normalized() if c_pt.distance_to(other_pt) > 0.2 else Vector2(1.0, 0.0)
				var c_perp: Vector2 = Vector2(-c_dir.y, c_dir.x)
				var ref_xz: Vector2 = c_pt + c_dir * 1.45
				for b_side: float in [-0.75, 0.75]:
					var bol_xz: Vector2 = ref_xz + c_perp * b_side
					if _validate_prop_candidate(bol_xz, chunk, use_clip, clip_rect, 0.55, 1.8, true, 0.85, entrances_xz, portals_xz, bot_spawns_xz, occupied):
						var bol_emit: Vector3 = Vector3(bol_xz.x, 0.0, bol_xz.y) + emit_offset
						bollard_xforms.append(Transform3D(Basis.IDENTITY, bol_emit))
						occupied.append(Vector3(bol_xz.x, bol_xz.y, 0.65))
			continue

		if bench_xforms.size() >= 18 or ww_len < 18.0:
			continue
		var b_samples: Array[Dictionary] = _sample_polyline(wpts, 18.0, 38.0, 7.0)
		for bsmp: Dictionary in b_samples:
			if bench_xforms.size() >= 18:
				break
			var base_xz: Vector2 = bsmp["pos"] as Vector2
			var tang: Vector2 = bsmp["tangent"] as Vector2
			var norm: Vector2 = bsmp["normal"] as Vector2
			var side_b: float = 1.0 if rng.randf() < 0.5 else -1.0
			var bxz: Vector2 = base_xz + norm * (side_b * (0.5 * ww_w + 1.00))
			var b_basis: Basis = _basis_facing_plus_z(-norm * side_b)
			if not _validate_prop_candidate(bxz, chunk, use_clip, clip_rect, 1.35, 1.85, true, 0.90, entrances_xz, portals_xz, bot_spawns_xz, occupied):
				continue
			if not _validate_footprint_corners(bxz, b_basis, 0.96, 0.35, 1.7, true, 0.85):
				continue
			var b_emit: Vector3 = Vector3(bxz.x, 0.0, bxz.y) + emit_offset
			bench_xforms.append(Transform3D(b_basis, b_emit))
			occupied.append(Vector3(bxz.x, bxz.y, 1.15))
			colliders.append({
				"shape": sh_bench,
				"xform": Transform3D(b_basis, b_emit + Vector3(0.0, 0.425, 0.0)),
			})

			if bin_xforms.size() < 18 and rng.randf() < 0.68:
				var bin_xz: Vector2 = bxz + tang * 1.90
				if _validate_prop_candidate(bin_xz, chunk, use_clip, clip_rect, 0.55, 1.75, true, 0.85, entrances_xz, portals_xz, bot_spawns_xz, occupied):
					var bin_emit: Vector3 = Vector3(bin_xz.x, 0.0, bin_xz.y) + emit_offset
					bin_xforms.append(Transform3D(b_basis, bin_emit))
					occupied.append(Vector3(bin_xz.x, bin_xz.y, 0.60))

	for rd: Dictionary in roads:
		if hydrant_xforms.size() >= 8:
			break
		var svc: String = String(rd.get("service", "")).to_lower()
		var rw: float = float(rd.get("width_m", 6.0))
		if svc != "" or rw < 5.5:
			continue
		var rpts_var: Variant = rd.get("points", PackedVector2Array())
		if not (rpts_var is PackedVector2Array):
			continue
		var h_samples: Array[Dictionary] = _sample_polyline(rpts_var as PackedVector2Array, 26.0, 75.0, 8.0)
		for hsmp: Dictionary in h_samples:
			if hydrant_xforms.size() >= 8:
				break
			var base_xz: Vector2 = hsmp["pos"] as Vector2
			var norm: Vector2 = hsmp["normal"] as Vector2
			var hxz: Vector2 = base_xz + norm * (0.5 * rw + 1.15)
			var h_basis: Basis = _basis_facing_plus_z(-norm)
			if not _validate_prop_candidate(hxz, chunk, use_clip, clip_rect, 0.75, 1.80, true, 0.85, entrances_xz, portals_xz, bot_spawns_xz, occupied):
				continue
			var h_emit: Vector3 = Vector3(hxz.x, 0.0, hxz.y) + emit_offset
			hydrant_xforms.append(Transform3D(h_basis, h_emit))
			occupied.append(Vector3(hxz.x, hxz.y, 0.85))
			colliders.append({
				"shape": sh_hydrant,
				"xform": Transform3D(Basis.IDENTITY, h_emit + Vector3(0.0, 0.42, 0.0)),
			})

	# --------------------------------------------------------------------------
	# Layer 6: Bike Racks & Spin Scooter Corrals (3-5 scooters validated each)
	# --------------------------------------------------------------------------
	for ww: Dictionary in walkways:
		if rack_xforms.size() >= 6 and scooter_xforms.size() >= 20:
			break
		var fw_type: String = String(ww.get("footway_type", "")).to_lower()
		var ww_w: float = float(ww.get("width_m", 2.0))
		var ww_len: float = float(ww.get("length_m", 0.0))
		if fw_type == "crossing" or ww_len < 20.0:
			continue
		var wpts_var: Variant = ww.get("points", PackedVector2Array())
		if not (wpts_var is PackedVector2Array):
			continue
		var m_samples: Array[Dictionary] = _sample_polyline(wpts_var as PackedVector2Array, 11.0, 44.0, 7.0)
		for msmp: Dictionary in m_samples:
			var base_xz: Vector2 = msmp["pos"] as Vector2
			var tang: Vector2 = msmp["tangent"] as Vector2
			var norm: Vector2 = msmp["normal"] as Vector2
			if OsmCampusLoaderScript.world_to_chunk(base_xz) != chunk:
				continue
			var near_bldgs: Array[Dictionary] = OsmCampusLoaderScript.get_nearest_buildings(base_xz, 1, 95.0, false)
			if near_bldgs.is_empty():
				continue

			if rack_xforms.size() < 6 and rng.randf() < 0.55:
				var rxz: Vector2 = base_xz + norm * (0.5 * ww_w + 1.35)
				var r_basis: Basis = _basis_facing_plus_z(-norm)
				if _validate_prop_candidate(rxz, chunk, use_clip, clip_rect, 1.50, 1.90, true, 0.90, entrances_xz, portals_xz, bot_spawns_xz, occupied):
					if _validate_footprint_corners(rxz, r_basis, 1.22, 0.40, 1.65, true, 0.85):
						var r_emit: Vector3 = Vector3(rxz.x, 0.0, rxz.y) + emit_offset
						rack_xforms.append(Transform3D(r_basis, r_emit))
						occupied.append(Vector3(rxz.x, rxz.y, 1.55))
						colliders.append({
							"shape": sh_rack,
							"xform": Transform3D(r_basis, r_emit + Vector3(0.0, 0.425, 0.0)),
						})
						continue

			if scooter_xforms.size() < 20 and rng.randf() < 0.48:
				var corral_count: int = rng.randi_range(3, 5)
				var corral_center: Vector2 = base_xz - norm * (0.5 * ww_w + 1.25)
				var valid_scooters: Array[Transform3D] = []
				var valid_scooter_xzs: Array[Vector2] = []
				for si: int in range(corral_count):
					var along_off: float = (float(si) - 0.5 * float(corral_count - 1)) * 0.65
					var sxz: Vector2 = corral_center + tang * along_off
					var s_basis: Basis = _basis_facing_plus_z(norm) * Basis(Vector3.UP, rng.randf_range(-0.08, 0.08))
					if not _validate_prop_candidate(sxz, chunk, use_clip, clip_rect, 0.30, 1.75, true, 0.88, entrances_xz, portals_xz, bot_spawns_xz, occupied):
						continue
					if not _validate_footprint_corners(sxz, s_basis, 0.25, 0.58, 1.60, true, 0.85):
						continue
					valid_scooters.append(Transform3D(s_basis, Vector3(sxz.x, 0.0, sxz.y) + emit_offset))
					valid_scooter_xzs.append(sxz)
				if valid_scooters.size() >= 3:
					for vi: int in range(valid_scooters.size()):
						scooter_xforms.append(valid_scooters[vi])
						var vs_xz: Vector2 = valid_scooter_xzs[vi]
						occupied.append(Vector3(vs_xz.x, vs_xz.y, 0.42))

	# --------------------------------------------------------------------------
	# Layer 7: Parallel-Parked Sedans with Realistic .srgb_to_linear() Paints
	# --------------------------------------------------------------------------
	var car_palette: Array[Color] = [
		Color(0.20, 0.22, 0.25, 1.0).srgb_to_linear(),
		Color(0.16, 0.24, 0.40, 1.0).srgb_to_linear(),
		Color(0.62, 0.65, 0.70, 1.0).srgb_to_linear(),
		Color(0.46, 0.14, 0.16, 1.0).srgb_to_linear(),
		Color(0.84, 0.86, 0.88, 1.0).srgb_to_linear(),
		Color(0.16, 0.28, 0.24, 1.0).srgb_to_linear(),
		Color(0.32, 0.38, 0.46, 1.0).srgb_to_linear(),
	]
	for rd: Dictionary in roads:
		if sedan_xforms.size() >= 12:
			break
		var hw: String = String(rd.get("highway", "")).to_lower()
		var svc: String = String(rd.get("service", "")).to_lower()
		var rw: float = float(rd.get("width_m", 6.0))
		var rlen: float = float(rd.get("length_m", 0.0))
		if svc != "" or rw < 6.8 or rlen < 30.0:
			continue
		if hw != "residential" and hw != "unclassified" and hw != "tertiary":
			continue
		var rpts_var: Variant = rd.get("points", PackedVector2Array())
		if not (rpts_var is PackedVector2Array):
			continue
		var c_samples: Array[Dictionary] = _sample_polyline(rpts_var as PackedVector2Array, 15.0, 16.0, 13.0)
		for csmp: Dictionary in c_samples:
			if sedan_xforms.size() >= 12:
				break
			if rng.randf() < 0.35:
				continue
			var seg_len: float = float(csmp.get("seg_len", 0.0))
			if seg_len < 10.0:
				continue
			var base_xz: Vector2 = csmp["pos"] as Vector2
			var tang: Vector2 = csmp["tangent"] as Vector2
			var norm: Vector2 = csmp["normal"] as Vector2
			if _is_near_any_point(base_xz, road_endpoints_xz, 12.5) or _is_near_any_point(base_xz, crossings_xz, 12.5):
				continue
			var side_c: float = 1.0 if rng.randf() < 0.5 else -1.0
			var curb_lat: float = maxf(2.45, 0.5 * rw - 1.05)
			var car_xz: Vector2 = base_xz + norm * (side_c * curb_lat)
			var car_dir: Vector2 = tang * side_c
			var car_basis: Basis = _basis_facing_plus_z(car_dir)
			if not _validate_prop_candidate(car_xz, chunk, use_clip, clip_rect, 2.75, 2.2, false, 0.0, entrances_xz, portals_xz, bot_spawns_xz, occupied):
				continue
			if not _validate_footprint_corners(car_xz, car_basis, 0.95, 2.25, 1.65, false, 0.0):
				continue
			var car_emit: Vector3 = Vector3(car_xz.x, 0.0, car_xz.y) + emit_offset
			sedan_xforms.append(Transform3D(car_basis, car_emit))
			sedan_colors.append(car_palette[rng.randi_range(0, car_palette.size() - 1)])
			occupied.append(Vector3(car_xz.x, car_xz.y, 2.85))
			colliders.append({
				"shape": sh_sedan,
				"xform": Transform3D(car_basis, car_emit + Vector3(0.0, 0.72, 0.0)),
			})

	# --------------------------------------------------------------------------
	# Layer 8B: AURELIUS Outpost Perimeter Barricades & Caution Cones
	# --------------------------------------------------------------------------
	for op_c: Vector2 in chunk_outpost_centers:
		for bi: int in range(4):
			var ang: float = float(bi) * (TAU * 0.25) + 0.40
			var dir_out: Vector2 = Vector2(cos(ang), sin(ang))
			var bar_xz: Vector2 = op_c + dir_out * 9.5
			var bar_basis: Basis = _basis_facing_plus_z(dir_out)
			if _validate_prop_candidate(bar_xz, chunk, use_clip, clip_rect, 1.6, 2.1, true, 0.90, entrances_xz, portals_xz, bot_spawns_xz, occupied):
				if _validate_footprint_corners(bar_xz, bar_basis, 1.32, 0.40, 1.85, true, 0.85):
					var bar_emit: Vector3 = Vector3(bar_xz.x, 0.0, bar_xz.y) + emit_offset
					barricade_xforms.append(Transform3D(bar_basis, bar_emit))
					occupied.append(Vector3(bar_xz.x, bar_xz.y, 1.35))
					colliders.append({
						"shape": sh_barricade,
						"xform": Transform3D(bar_basis, bar_emit + Vector3(0.0, 0.575, 0.0)),
					})
					var bar_tang: Vector2 = Vector2(bar_basis.x.x, bar_basis.x.z)
					for c_side: float in [-1.95, 1.95]:
						var cone_xz: Vector2 = bar_xz + bar_tang * c_side
						if _validate_prop_candidate(cone_xz, chunk, use_clip, clip_rect, 0.35, 1.85, true, 0.85, entrances_xz, portals_xz, bot_spawns_xz, occupied):
							cone_xforms.append(Transform3D(Basis.IDENTITY, Vector3(cone_xz.x, 0.0, cone_xz.y) + emit_offset))
							occupied.append(Vector3(cone_xz.x, cone_xz.y, 0.38))

	for rd: Dictionary in roads:
		if barricade_xforms.size() >= 6:
			break
		var hw: String = String(rd.get("highway", "")).to_lower()
		var svc: String = String(rd.get("service", "")).to_lower()
		var rw: float = float(rd.get("width_m", 6.0))
		if svc != "" or (hw != "primary" and hw != "secondary" and hw != "tertiary") or rw < 7.5:
			continue
		var rpts_var: Variant = rd.get("points", PackedVector2Array())
		if not (rpts_var is PackedVector2Array):
			continue
		var sh_bars: Array[Dictionary] = _sample_polyline(rpts_var as PackedVector2Array, 48.0, 110.0, 14.0)
		for sbs: Dictionary in sh_bars:
			if barricade_xforms.size() >= 6:
				break
			var base_xz: Vector2 = sbs["pos"] as Vector2
			var norm: Vector2 = sbs["normal"] as Vector2
			if base_xz.distance_to(PLAYER_SAFE_ORIGIN_XZ) < 75.0:
				continue
			var bar_xz: Vector2 = base_xz + norm * (0.5 * rw + 1.65)
			var bar_basis: Basis = _basis_facing_plus_z(-norm)
			if _validate_prop_candidate(bar_xz, chunk, use_clip, clip_rect, 1.4, 2.0, true, 0.90, entrances_xz, portals_xz, bot_spawns_xz, occupied):
				if _validate_footprint_corners(bar_xz, bar_basis, 1.32, 0.40, 1.85, true, 0.85):
					var bar_emit: Vector3 = Vector3(bar_xz.x, 0.0, bar_xz.y) + emit_offset
					barricade_xforms.append(Transform3D(bar_basis, bar_emit))
					occupied.append(Vector3(bar_xz.x, bar_xz.y, 1.35))
					colliders.append({
						"shape": sh_barricade,
						"xform": Transform3D(bar_basis, bar_emit + Vector3(0.0, 0.575, 0.0)),
					})
					var bar_tang2: Vector2 = Vector2(bar_basis.x.x, bar_basis.x.z)
					for c_side2: float in [-1.95, 1.95]:
						var cone_xz2: Vector2 = bar_xz + bar_tang2 * c_side2
						if _validate_prop_candidate(cone_xz2, chunk, use_clip, clip_rect, 0.35, 1.85, true, 0.85, entrances_xz, portals_xz, bot_spawns_xz, occupied):
							cone_xforms.append(Transform3D(Basis.IDENTITY, Vector3(cone_xz2.x, 0.0, cone_xz2.y) + emit_offset))
							occupied.append(Vector3(cone_xz2.x, cone_xz2.y, 0.38))

	# --------------------------------------------------------------------------
	# Emit MultiMeshInstance3D Batches (ONLY when xforms.size() > 0)
	# --------------------------------------------------------------------------
	# MAP: drop props outside the rendered road extent / on carriageways / vehicles + barriers on plazas and at the
	# Bell Tower, then ground EVERY remaining prop, collider, light and label on the terrain (TerrainData.height_at).
	if not STREET_TREES_ENABLED:
		tree_xforms.clear()
	var removed_xz: PackedVector2Array = PackedVector2Array()
	var lo: Vector2 = local_origin_xz
	tree_xforms = _ground_props(tree_xforms, lo, PropCat.FURNITURE, removed_xz)
	lamp_xforms = _ground_props(lamp_xforms, lo, PropCat.FURNITURE, removed_xz)
	banner_xforms = _ground_props(banner_xforms, lo, PropCat.FURNITURE, removed_xz)
	bench_xforms = _ground_props(bench_xforms, lo, PropCat.FURNITURE, removed_xz)
	bin_xforms = _ground_props(bin_xforms, lo, PropCat.FURNITURE, removed_xz)
	bollard_xforms = _ground_props(bollard_xforms, lo, PropCat.FREE, removed_xz)
	hydrant_xforms = _ground_props(hydrant_xforms, lo, PropCat.FURNITURE, removed_xz)
	kiosk_xforms = _ground_props(kiosk_xforms, lo, PropCat.FURNITURE, removed_xz)
	shelter_xforms = _ground_props(shelter_xforms, lo, PropCat.FURNITURE, removed_xz)
	rack_xforms = _ground_props(rack_xforms, lo, PropCat.FURNITURE, removed_xz)
	scooter_xforms = _ground_props(scooter_xforms, lo, PropCat.VEHICLE, removed_xz)
	checkpoint_xforms = _ground_props(checkpoint_xforms, lo, PropCat.BARRIER, removed_xz)
	barricade_xforms = _ground_props(barricade_xforms, lo, PropCat.BARRIER, removed_xz)
	cone_xforms = _ground_props(cone_xforms, lo, PropCat.BARRIER, removed_xz)
	var kept_sedan_colors: Array[Color] = []
	var kept_sedans: Array[Transform3D] = []
	for si: int in range(sedan_xforms.size()):
		var one: Array[Transform3D] = [sedan_xforms[si]]
		var res: Array[Transform3D] = _ground_props(one, lo, PropCat.VEHICLE, removed_xz)
		if not res.is_empty():
			kept_sedans.append(res[0])
			if si < sedan_colors.size():
				kept_sedan_colors.append(sedan_colors[si])
	sedan_xforms = kept_sedans
	sedan_colors = kept_sedan_colors
	lamp_world_xzs.clear()
	for lxf: Transform3D in lamp_xforms:
		lamp_world_xzs.append(Vector2(lxf.origin.x, lxf.origin.z) + lo)
	var kept_cols: Array[Dictionary] = []
	for c_ent: Dictionary in colliders:
		var cxf: Transform3D = c_ent["xform"] as Transform3D
		var cw: Vector2 = Vector2(cxf.origin.x, cxf.origin.z) + lo
		if _near_removed(cw, removed_xz, 0.6) or not PROP_LIVE_RECT.has_point(cw):
			continue
		cxf.origin.y += _ground_h(cw)
		kept_cols.append({"shape": c_ent["shape"], "xform": cxf})
	colliders = kept_cols
	var kept_labels: Array[Dictionary] = []
	for ks: Dictionary in kiosk_label_specs:
		var ko: Vector3 = ks["emit_origin"] as Vector3
		var kw: Vector2 = Vector2(ko.x, ko.z) + lo
		if _near_removed(kw, removed_xz, 0.6) or not PROP_LIVE_RECT.has_point(kw):
			continue
		var ks2: Dictionary = ks.duplicate()
		ks2["ground_y"] = _ground_h(kw)
		kept_labels.append(ks2)
	kiosk_label_specs = kept_labels
	return {
		"chunk": chunk,
		"tree_xforms": tree_xforms,
		"lamp_xforms": lamp_xforms,
		"banner_xforms": banner_xforms,
		"bench_xforms": bench_xforms,
		"bin_xforms": bin_xforms,
		"bollard_xforms": bollard_xforms,
		"hydrant_xforms": hydrant_xforms,
		"kiosk_xforms": kiosk_xforms,
		"shelter_xforms": shelter_xforms,
		"rack_xforms": rack_xforms,
		"scooter_xforms": scooter_xforms,
		"sedan_xforms": sedan_xforms,
		"checkpoint_xforms": checkpoint_xforms,
		"barricade_xforms": barricade_xforms,
		"cone_xforms": cone_xforms,
		"sedan_colors": sedan_colors,
		"lamp_world_xzs": lamp_world_xzs,
		"kiosk_label_specs": kiosk_label_specs,
		"colliders": colliders,
	}


## Node emission pass of build_chunk_street_life (MAIN thread): MultiMeshes, lamp pool lights, kiosk labels and
## the consolidated StreetPropsStaticBody, from a compute_chunk_street_life_plan() result.
static func emit_chunk_street_life_plan(plan: Dictionary) -> Node3D:
	var chunk: Vector2i = plan.get("chunk", Vector2i.ZERO)
	var root: Node3D = Node3D.new()
	root.name = "ChunkStreetLife_%d_%d" % [chunk.x, chunk.y]
	root.position = Vector3.ZERO
	root.scale = Vector3.ONE
	if not plan.has("tree_xforms"):
		return root
	var tree_xforms: Array[Transform3D] = []
	tree_xforms.assign(plan.get("tree_xforms", []))
	var lamp_xforms: Array[Transform3D] = []
	lamp_xforms.assign(plan.get("lamp_xforms", []))
	var banner_xforms: Array[Transform3D] = []
	banner_xforms.assign(plan.get("banner_xforms", []))
	var bench_xforms: Array[Transform3D] = []
	bench_xforms.assign(plan.get("bench_xforms", []))
	var bin_xforms: Array[Transform3D] = []
	bin_xforms.assign(plan.get("bin_xforms", []))
	var bollard_xforms: Array[Transform3D] = []
	bollard_xforms.assign(plan.get("bollard_xforms", []))
	var hydrant_xforms: Array[Transform3D] = []
	hydrant_xforms.assign(plan.get("hydrant_xforms", []))
	var kiosk_xforms: Array[Transform3D] = []
	kiosk_xforms.assign(plan.get("kiosk_xforms", []))
	var shelter_xforms: Array[Transform3D] = []
	shelter_xforms.assign(plan.get("shelter_xforms", []))
	var rack_xforms: Array[Transform3D] = []
	rack_xforms.assign(plan.get("rack_xforms", []))
	var scooter_xforms: Array[Transform3D] = []
	scooter_xforms.assign(plan.get("scooter_xforms", []))
	var sedan_xforms: Array[Transform3D] = []
	sedan_xforms.assign(plan.get("sedan_xforms", []))
	var checkpoint_xforms: Array[Transform3D] = []
	checkpoint_xforms.assign(plan.get("checkpoint_xforms", []))
	var barricade_xforms: Array[Transform3D] = []
	barricade_xforms.assign(plan.get("barricade_xforms", []))
	var cone_xforms: Array[Transform3D] = []
	cone_xforms.assign(plan.get("cone_xforms", []))
	var sedan_colors: Array[Color] = []
	sedan_colors.assign(plan.get("sedan_colors", []))
	var lamp_world_xzs: Array[Vector2] = []
	lamp_world_xzs.assign(plan.get("lamp_world_xzs", []))
	var kiosk_label_specs: Array[Dictionary] = []
	kiosk_label_specs.assign(plan.get("kiosk_label_specs", []))
	var colliders: Array[Dictionary] = []
	colliders.assign(plan.get("colliders", []))

	_attach_multimesh(root, "MMI_PurdueOaks", _get_prop_mesh(&"prop_purdue_tree"), tree_xforms)
	_attach_multimesh(root, "MMI_Streetlamps", _get_prop_mesh(&"prop_streetlamp"), lamp_xforms)
	_attach_multimesh(root, "MMI_LampBanners", _get_campus_banner_mesh(), banner_xforms)
	_attach_multimesh(root, "MMI_CampusBenches", _get_prop_mesh(&"prop_campus_bench"), bench_xforms)
	_attach_multimesh(root, "MMI_TrashBins", _get_prop_mesh(&"prop_trash_bin"), bin_xforms)
	_attach_multimesh(root, "MMI_Bollards", _get_prop_mesh(&"prop_bollard"), bollard_xforms)
	_attach_multimesh(root, "MMI_FireHydrants", _get_prop_mesh(&"prop_fire_hydrant"), hydrant_xforms)
	_attach_multimesh(root, "MMI_WayfindingKiosks", _get_prop_mesh(&"prop_campus_kiosk"), kiosk_xforms)
	_attach_multimesh(root, "MMI_BusShelters", _get_prop_mesh(&"prop_bus_shelter"), shelter_xforms)
	_attach_multimesh(root, "MMI_BikeRacks", _get_prop_mesh(&"prop_bike_rack"), rack_xforms)
	_attach_multimesh(root, "MMI_SpinScooters", _get_prop_mesh(&"veh_spin_scooter"), scooter_xforms)
	_attach_multimesh(root, "MMI_ParkedSedans", _get_prop_mesh(&"prop_parked_sedan"), sedan_xforms, sedan_colors)
	_attach_multimesh(root, "MMI_CheckpointGates", _get_prop_mesh(&"hero_checkpoint_gate"), checkpoint_xforms)
	_attach_multimesh(root, "MMI_Barricades", _get_prop_mesh(&"prop_barricade"), barricade_xforms)
	_attach_multimesh(root, "MMI_CautionCones", _get_prop_mesh(&"prop_caution_cone"), cone_xforms)

	# --------------------------------------------------------------------------
	# Emit up to MAX_CHUNK_OMNI_LIGHTS (4) Representative Warm-Amber OmniLight3Ds
	# --------------------------------------------------------------------------
	var chosen_lamp_indices: Array[int] = _select_distributed_lamp_indices(lamp_world_xzs, MAX_CHUNK_OMNI_LIGHTS)
	for li: int in range(chosen_lamp_indices.size()):
		var l_idx: int = chosen_lamp_indices[li]
		var l_xf: Transform3D = lamp_xforms[l_idx]
		var omni: OmniLight3D = OmniLight3D.new()
		omni.name = "StreetlampPoolLight_%d" % li
		omni.position = l_xf.origin + l_xf.basis.z * 0.85 + Vector3(0.0, 4.85, 0.0)
		omni.shadow_enabled = false
		omni.distance_fade_enabled = true
		omni.distance_fade_begin = 50.0
		omni.distance_fade_length = 20.0
		omni.omni_range = 20.0
		omni.light_energy = 1.35
		omni.light_color = Color(1.0, 0.82, 0.52)
		root.add_child(omni)

	# --------------------------------------------------------------------------
	# Emit Dual-Sided Wayfinding Kiosk Label3D Children at y = 2.05
	# --------------------------------------------------------------------------
	for ki: int in range(kiosk_label_specs.size()):
		var kspec: Dictionary = kiosk_label_specs[ki]
		var k_origin: Vector3 = kspec["emit_origin"] as Vector3
		var k_basis: Basis = kspec["basis"] as Basis
		var k_text: String = _sanitize_display_text(String(kspec["text"]))

		var lbl_front: Label3D = _create_kiosk_label("WayfindingLabel_%d_Front" % ki, k_text)
		lbl_front.transform = Transform3D(
			k_basis,
			Vector3(k_origin.x, float(kspec.get("ground_y", 0.0)) + 2.05, k_origin.z) + k_basis.z * 0.38
		)
		root.add_child(lbl_front)

		var lbl_back: Label3D = _create_kiosk_label("WayfindingLabel_%d_Back" % ki, k_text)
		var back_basis: Basis = (k_basis * Basis(Vector3.UP, PI)).orthonormalized()
		lbl_back.transform = Transform3D(
			back_basis,
			Vector3(k_origin.x, float(kspec.get("ground_y", 0.0)) + 2.05, k_origin.z) - k_basis.z * 0.38
		)
		root.add_child(lbl_back)

	# --------------------------------------------------------------------------
	# Layer 9: Consolidated Chunk StaticBody3D ("StreetPropsStaticBody")
	# --------------------------------------------------------------------------
	if not colliders.is_empty():
		var static_body: StaticBody3D = StaticBody3D.new()
		static_body.name = "StreetPropsStaticBody"
		static_body.position = Vector3.ZERO
		static_body.scale = Vector3.ONE
		PhysicsLayersScript.configure_static(static_body)
		var col_count: int = colliders.size()
		for ci: int in range(col_count):
			var c_entry: Dictionary = colliders[ci]
			var c_shape: Shape3D = c_entry["shape"] as Shape3D
			var c_xf: Transform3D = c_entry["xform"] as Transform3D
			var rot: Basis = c_xf.basis.orthonormalized()
			if rot.determinant() < 0.0:
				rot = Basis(-rot.x, rot.y, rot.z).orthonormalized()
			var col_node: CollisionShape3D = CollisionShape3D.new()
			col_node.name = "Col_%d" % ci
			col_node.shape = c_shape
			col_node.transform = Transform3D(rot, c_xf.origin)
			col_node.scale = Vector3.ONE
			static_body.add_child(col_node)
		root.add_child(static_body)

	return root


static func _attach_multimesh(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	xforms: Array[Transform3D],
	colors: Array[Color] = []
) -> MultiMeshInstance3D:
	if xforms.is_empty() or mesh == null:
		return null
	var count: int = xforms.size()
	var use_col: bool = (not colors.is_empty()) and (colors.size() == count)
	var stride: int = 16 if use_col else 12
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(count * stride)

	for i: int in range(count):
		var xf: Transform3D = xforms[i]
		var bx: Vector3 = xf.basis.x
		var by: Vector3 = xf.basis.y
		var bz: Vector3 = xf.basis.z
		var orig: Vector3 = xf.origin
		var o: int = i * stride
		buf[o + 0] = bx.x
		buf[o + 1] = by.x
		buf[o + 2] = bz.x
		buf[o + 3] = orig.x
		buf[o + 4] = bx.y
		buf[o + 5] = by.y
		buf[o + 6] = bz.y
		buf[o + 7] = orig.y
		buf[o + 8] = bx.z
		buf[o + 9] = by.z
		buf[o + 10] = bz.z
		buf[o + 11] = orig.z
		if use_col:
			var col: Color = colors[i]
			buf[o + 12] = col.r
			buf[o + 13] = col.g
			buf[o + 14] = col.b
			buf[o + 15] = col.a

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_col
	mm.use_custom_data = false
	mm.mesh = mesh
	mm.instance_count = count
	mm.buffer = buf

	var xforms_copy: Array[Transform3D] = xforms.duplicate()
	mm.set_meta(&"instance_transforms", xforms_copy)

	var mmi: MultiMeshInstance3D = MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.position = Vector3.ZERO
	mmi.scale = Vector3.ONE
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.multimesh = mm
	mmi.set_meta(&"instance_transforms", xforms_copy)
	parent.add_child(mmi)
	return mmi


static func _select_distributed_lamp_indices(lamp_xzs: Array[Vector2], max_lights: int) -> Array[int]:
	var chosen: Array[int] = []
	var total: int = lamp_xzs.size()
	if total <= 0 or max_lights <= 0:
		return chosen
	if total <= max_lights:
		for i: int in range(total):
			chosen.append(i)
		return chosen

	chosen.append(0)
	while chosen.size() < max_lights:
		var best_idx: int = -1
		var best_min_dist_sq: float = -1.0
		for i: int in range(total):
			if chosen.has(i):
				continue
			var min_sq: float = INF
			for c_idx: int in chosen:
				var d_sq: float = lamp_xzs[i].distance_squared_to(lamp_xzs[c_idx])
				if d_sq < min_sq:
					min_sq = d_sq
			if min_sq > best_min_dist_sq:
				best_min_dist_sq = min_sq
				best_idx = i
		if best_idx < 0:
			break
		chosen.append(best_idx)
	return chosen


static func _format_building_short_label(bldg: Dictionary) -> String:
	var code: String = _sanitize_display_text(String(bldg.get("short_code", "")))
	if not code.is_empty():
		return code
	var raw_name: String = _sanitize_display_text(String(bldg.get("name", "")))
	var paren_idx: int = raw_name.find("(")
	if paren_idx > 0:
		raw_name = raw_name.substr(0, paren_idx).strip_edges()
	if raw_name.length() > 14:
		raw_name = raw_name.substr(0, 14).strip_edges()
	if raw_name.is_empty():
		return "CAMPUS"
	return raw_name.to_upper()


static func _format_kiosk_wayfinding_text(kiosk_xz: Vector2, nearest: Array[Dictionary]) -> String:
	if nearest.is_empty():
		return _sanitize_display_text("← PURDUE CAMPUS · BELL TOWER →")

	var b0: Dictionary = nearest[0]
	var lbl0: String = _format_building_short_label(b0)
	var c0_var: Variant = b0.get("center_vec2", kiosk_xz)
	var c0: Vector2 = c0_var as Vector2 if c0_var is Vector2 else kiosk_xz
	var d0: int = maxi(5, int(roundf(kiosk_xz.distance_to(c0))))

	if nearest.size() >= 2:
		var b1: Dictionary = nearest[1]
		var lbl1: String = _format_building_short_label(b1)
		var c1_var: Variant = b1.get("center_vec2", kiosk_xz)
		var c1: Vector2 = c1_var as Vector2 if c1_var is Vector2 else kiosk_xz
		var d1: int = maxi(5, int(roundf(kiosk_xz.distance_to(c1))))
		return _sanitize_display_text("← %s %dm · %s %dm →" % [lbl0, d0, lbl1, d1])

	return _sanitize_display_text("← %s %dm · BELL TOWER %dm →" % [lbl0, d0, maxi(5, int(roundf(kiosk_xz.length())))])


static func _create_kiosk_label(node_name: String, text_val: String) -> Label3D:
	var lbl: Label3D = Label3D.new()
	lbl.name = node_name
	lbl.text = _sanitize_display_text(text_val)
	lbl.modulate = Color(0.98, 0.84, 0.45, 1.0)
	lbl.outline_modulate = Color(0.05, 0.04, 0.03, 0.92)
	lbl.pixel_size = 0.0022
	lbl.font_size = 38
	lbl.outline_size = 8
	lbl.shaded = false
	lbl.double_sided = false
	lbl.visibility_range_end = 85.0
	lbl.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return lbl


# ==============================================================================
# 5. 18 Curated Open-World AURELIUS Outposts & Chunk Patrol Spawning
# ==============================================================================

static func _ensure_safe_outdoor_xz(
	raw_xz: Vector2,
	bldg_margin_m: float = 2.6,
	safe_origin_xz: Vector2 = PLAYER_SAFE_ORIGIN_XZ,
	safe_radius_m: float = 82.0,
	existing_xzs: Array[Vector2] = [],
	min_peer_dist_m: float = 0.0
) -> Vector2:
	OsmCampusLoaderScript.ensure_loaded()
	var eff_margin: float = maxf(1.6, bldg_margin_m)
	var peer_sq: float = min_peer_dist_m * min_peer_dist_m

	var r: float = 0.0
	while r <= 140.0:
		var ang_steps: int = 1 if r <= 0.01 else 24
		for ai: int in range(ang_steps):
			var ang: float = (TAU * float(ai)) / float(ang_steps) + 0.17
			var cand: Vector2 = raw_xz if r <= 0.01 else (raw_xz + Vector2(cos(ang), sin(ang)) * r)
			if cand.distance_to(safe_origin_xz) < safe_radius_m:
				continue
			if OsmCampusLoaderScript.is_point_inside_any_building(cand, eff_margin):
				continue
			var peer_ok: bool = true
			if min_peer_dist_m > 0.0:
				for ex: Vector2 in existing_xzs:
					if cand.distance_squared_to(ex) < peer_sq:
						peer_ok = false
						break
			if peer_ok:
				return cand
		r += 2.0

	# Fallback radial push away from safe_origin_xz if every local ring was dense
	var push_dir: Vector2 = (raw_xz - safe_origin_xz).normalized()
	if push_dir.length_squared() < 0.5:
		push_dir = Vector2(1.0, 0.0)
	var fallback_d: float = maxf(safe_radius_m + 10.0, raw_xz.distance_to(safe_origin_xz))
	while fallback_d <= 900.0:
		var f_cand: Vector2 = safe_origin_xz + push_dir * fallback_d
		if not OsmCampusLoaderScript.is_point_inside_any_building(f_cand, eff_margin):
			return f_cand
		fallback_d += 4.0
	return safe_origin_xz + push_dir * (safe_radius_m + 20.0)


static func _clone_outpost_specs(src: Array[Dictionary]) -> Array[Dictionary]:
	var cloned_list: Array[Dictionary] = []
	for spec: Dictionary in src:
		var cloned_units: Array[Dictionary] = []
		var raw_units_var: Variant = spec.get("units", [])
		if raw_units_var is Array:
			for u_var: Variant in (raw_units_var as Array):
				if u_var is Dictionary:
					var u_src: Dictionary = u_var as Dictionary
					cloned_units.append({
						"enemy_id": u_src.get("enemy_id", &"") as StringName,
						"spawn_pos": u_src.get("spawn_pos", Vector3.ZERO) as Vector3,
						"offset": u_src.get("offset", Vector3.ZERO) as Vector3,
					})
		var cloned_wps: Array[Vector3] = []
		var raw_wps_var: Variant = spec.get("patrol_waypoints", [])
		if raw_wps_var is Array:
			for wp_var: Variant in (raw_wps_var as Array):
				if wp_var is Vector3:
					cloned_wps.append(wp_var as Vector3)
		cloned_list.append({
			"outpost_id": spec.get("outpost_id", &"") as StringName,
			"title": String(spec.get("title", "")),
			"center": spec.get("center", Vector3.ZERO) as Vector3,
			"owner_chunk": spec.get("owner_chunk", Vector2i.ZERO) as Vector2i,
			"units": cloned_units,
			"patrol_waypoints": cloned_wps,
		})
	return cloned_list


static func get_outpost_specs() -> Array[Dictionary]:
	return _clone_outpost_specs(_ensure_outpost_specs_cached())


static func _ensure_outpost_specs_cached() -> Array[Dictionary]:
	if not _outpost_specs_cache.is_empty():
		return _outpost_specs_cache

	OsmCampusLoaderScript.ensure_loaded()

	var e_stalker: StringName = SchemasScript.ENEMY_STAR_STALKER
	var e_drone: StringName = SchemasScript.ENEMY_VALKYRIE_DRONE
	var e_hound: StringName = SchemasScript.ENEMY_BOILER_HOUND
	var e_mortar: StringName = SchemasScript.ENEMY_HOTBOX_MORTAR

	# 18 curated outposts across the 1.4 km 1:1 Purdue campus (6 x 4 bots + 12 x 3 bots = 60 bots).
	var raw_defs: Array[Dictionary] = [
		{
			"id": &"outpost_01_bhee_north",
			"title": "BHEE North Substation",
			"xz": Vector2(135.0, -185.0),
			"roster": [e_stalker, e_hound, e_drone, e_mortar],
		},
		{
			"id": &"outpost_02_msee_plaza",
			"title": "MSEE Atrium Plaza",
			"xz": Vector2(195.0, -110.0),
			"roster": [e_stalker, e_stalker, e_drone],
		},
		{
			"id": &"outpost_03_nw_stadium",
			"title": "Northwestern and Stadium Gate",
			"xz": Vector2(145.0, -340.0),
			"roster": [e_hound, e_stalker, e_mortar, e_drone],
		},
		{
			"id": &"outpost_04_ross_ade_south",
			"title": "Ross-Ade South Approach",
			"xz": Vector2(-185.0, -680.0),
			"roster": [e_stalker, e_hound, e_drone],
		},
		{
			"id": &"outpost_05_lambert_concourse",
			"title": "Lambert Fieldhouse Concourse",
			"xz": Vector2(-220.0, -430.0),
			"roster": [e_stalker, e_mortar, e_drone],
		},
		{
			"id": &"outpost_06_corec_west",
			"title": "CoRec West Boulevard",
			"xz": Vector2(-630.0, -130.0),
			"roster": [e_hound, e_stalker, e_stalker, e_drone],
		},
		{
			"id": &"outpost_07_lawson_commons",
			"title": "Lawson Hall Commons",
			"xz": Vector2(-255.0, -95.0),
			"roster": [e_stalker, e_hound, e_mortar, e_drone],
		},
		{
			"id": &"outpost_08_university_spine",
			"title": "University Street Spine",
			"xz": Vector2(-225.0, 95.0),
			"roster": [e_stalker, e_stalker, e_hound],
		},
		{
			"id": &"outpost_09_eng_fountain",
			"title": "Engineering Fountain Quad",
			"xz": Vector2(38.0, -148.0),
			"roster": [e_stalker, e_drone, e_mortar],
		},
		{
			"id": &"outpost_10_elliott_lawn",
			"title": "Hovde and Elliott North Lawn",
			"xz": Vector2(-105.0, -125.0),
			"roster": [e_stalker, e_hound, e_drone],
		},
		{
			"id": &"outpost_11_dudley_east",
			"title": "Dudley and Grant Corridor",
			"xz": Vector2(295.0, 35.0),
			"roster": [e_stalker, e_mortar, e_drone],
		},
		{
			"id": &"outpost_12_grant_transit",
			"title": "Grant Street Transit Hub",
			"xz": Vector2(275.0, 175.0),
			"roster": [e_hound, e_stalker, e_drone],
		},
		{
			"id": &"outpost_13_pmu_terrace",
			"title": "Purdue Memorial Union Terrace",
			"xz": Vector2(125.0, 275.0),
			"roster": [e_stalker, e_hound, e_mortar, e_drone],
		},
		{
			"id": &"outpost_14_memorial_south",
			"title": "Memorial Mall South",
			"xz": Vector2(-55.0, 245.0),
			"roster": [e_stalker, e_stalker, e_drone],
		},
		{
			"id": &"outpost_15_agad_south",
			"title": "Agricultural Mall South",
			"xz": Vector2(-95.0, 430.0),
			"roster": [e_hound, e_mortar, e_stalker],
		},
		{
			"id": &"outpost_16_founders_west",
			"title": "Founders Park West",
			"xz": Vector2(-430.0, 145.0),
			"roster": [e_stalker, e_drone, e_hound],
		},
		{
			"id": &"outpost_17_discovery_park",
			"title": "Discovery Park Nanotech Plaza",
			"xz": Vector2(-740.0, 465.0),
			"roster": [e_hound, e_stalker, e_mortar, e_drone],
		},
		{
			"id": &"outpost_18_state_west",
			"title": "State Street West Perimeter",
			"xz": Vector2(-830.0, 175.0),
			"roster": [e_stalker, e_hound, e_mortar],
		},
	]

	var built_specs: Array[Dictionary] = []
	var empty_peers: Array[Vector2] = []

	for idx: int in range(raw_defs.size()):
		var rdef: Dictionary = raw_defs[idx]
		var outpost_id: StringName = rdef["id"] as StringName
		var title: String = _sanitize_display_text(String(rdef["title"]))
		var raw_center_xz: Vector2 = rdef["xz"] as Vector2
		var roster: Array = rdef["roster"] as Array

		var safe_center_xz: Vector2 = _ensure_safe_outdoor_xz(
			raw_center_xz,
			3.2,
			PLAYER_SAFE_ORIGIN_XZ,
			86.0,
			empty_peers,
			0.0
		)
		var center_pos: Vector3 = Vector3(safe_center_xz.x, _terrain_h(safe_center_xz), safe_center_xz.y)
		var owner_chunk: Vector2i = OsmCampusLoaderScript.world3_to_chunk(center_pos)

		var unit_count: int = roster.size()
		var placed_unit_xzs: Array[Vector2] = []
		var units_out: Array[Dictionary] = []
		for ui: int in range(unit_count):
			var enemy_id: StringName = roster[ui] as StringName
			var u_ang: float = (TAU * float(ui)) / float(maxi(1, unit_count)) + 0.35 + float(idx) * 0.11
			var raw_unit_xz: Vector2 = safe_center_xz + Vector2(cos(u_ang), sin(u_ang)) * 4.8
			var safe_unit_xz: Vector2 = _ensure_safe_outdoor_xz(
				raw_unit_xz,
				2.6,
				PLAYER_SAFE_ORIGIN_XZ,
				84.0,
				placed_unit_xzs,
				3.4
			)
			placed_unit_xzs.append(safe_unit_xz)
			var spawn_y: float = DRONE_HOVER_Y if enemy_id == SchemasScript.ENEMY_VALKYRIE_DRONE else GROUND_BOT_SPAWN_Y
			var spawn_pos: Vector3 = Vector3(safe_unit_xz.x, spawn_y + _terrain_h(safe_unit_xz), safe_unit_xz.y)
			var rel_offset: Vector3 = spawn_pos - center_pos
			units_out.append({
				"enemy_id": enemy_id,
				"spawn_pos": spawn_pos,
				"offset": rel_offset,
			})

		var waypoints_out: Array[Vector3] = []
		var placed_wp_xzs: Array[Vector2] = []
		for wi: int in range(4):
			var wp_ang: float = float(wi) * (PI * 0.5) + 0.22 + float(idx) * 0.07
			var raw_wp_xz: Vector2 = safe_center_xz + Vector2(cos(wp_ang), sin(wp_ang)) * 12.5
			var safe_wp_xz: Vector2 = _ensure_safe_outdoor_xz(
				raw_wp_xz,
				2.6,
				PLAYER_SAFE_ORIGIN_XZ,
				84.0,
				placed_wp_xzs,
				4.5
			)
			placed_wp_xzs.append(safe_wp_xz)
			waypoints_out.append(Vector3(safe_wp_xz.x, GROUND_BOT_SPAWN_Y + _terrain_h(safe_wp_xz), safe_wp_xz.y))

		built_specs.append({
			"outpost_id": outpost_id,
			"title": title,
			"center": center_pos,
			"owner_chunk": owner_chunk,
			"units": units_out,
			"patrol_waypoints": waypoints_out,
		})

	_outpost_specs_cache = built_specs
	return _outpost_specs_cache


static func _get_enemy_scene(enemy_id: StringName) -> PackedScene:
	if _enemy_scene_cache.has(enemy_id):
		var cached_var: Variant = _enemy_scene_cache[enemy_id]
		if cached_var is PackedScene:
			return cached_var as PackedScene

	var scene_path: String = String(SchemasScript.ENEMY_SCENE_PATHS.get(enemy_id, ""))
	if scene_path.is_empty() or not ResourceLoader.exists(scene_path):
		return null
	var res: Resource = ResourceLoader.load(scene_path)
	if res is PackedScene:
		_enemy_scene_cache[enemy_id] = res
		return res as PackedScene
	return null


static func spawn_chunk_patrols(
	chunk: Vector2i,
	enemies_parent: Node3D,
	tracker_node: Node = null,
	safe_origin: Vector3 = PLAYER_SAFE_ORIGIN,
	safe_radius_m: float = 75.0
) -> Array[Node3D]:
	var spawned: Array[Node3D] = []
	# PvE-LAN (ARCHITECTURE §3): enemy spawning is owned by Enemies/Match and must go through
	# Net.spawn_entity on the host. Map's legacy ambient chunk patrols added CharacterBody3Ds
	# straight into World/Enemies, which broke MultiplayerSpawner sync (see
	# docs/pve/requests/net_to_map_enemies_realworld_errors.md). Disabled unless explicitly re-enabled
	# for offline legacy tooling.
	if not LEGACY_CHUNK_PATROLS_ENABLED:
		return spawned
	if not (is_instance_valid(enemies_parent) and enemies_parent is Node3D):
		return spawned

	var safe_origin_xz: Vector2 = Vector2(safe_origin.x, safe_origin.z)
	var specs: Array[Dictionary] = _ensure_outpost_specs_cached()

	for spec: Dictionary in specs:
		var owner_chunk_var: Variant = spec.get("owner_chunk", Vector2i.ZERO)
		if not (owner_chunk_var is Vector2i) or (owner_chunk_var as Vector2i) != chunk:
			continue

		var outpost_id: StringName = spec.get("outpost_id", &"") as StringName
		var title: String = _sanitize_display_text(String(spec.get("title", String(outpost_id))))

		if is_instance_valid(tracker_node):
			if tracker_node.has_method(&"is_outpost_liberated") and bool(tracker_node.call(&"is_outpost_liberated", outpost_id)):
				continue
			var lib_dict_var: Variant = tracker_node.get("liberated_outposts")
			if lib_dict_var is Dictionary and bool((lib_dict_var as Dictionary).get(outpost_id, false)):
				continue

		var base_wps: Array[Vector3] = []
		var raw_wps_var: Variant = spec.get("patrol_waypoints", [])
		if raw_wps_var is Array:
			for wp_var: Variant in (raw_wps_var as Array):
				if wp_var is Vector3:
					base_wps.append(wp_var as Vector3)

		var wave_units: Array[Node3D] = []
		var raw_units_var: Variant = spec.get("units", [])
		if raw_units_var is Array:
			for u_var: Variant in (raw_units_var as Array):
				if not (u_var is Dictionary):
					continue
				var u_dict: Dictionary = u_var as Dictionary
				var enemy_id: StringName = u_dict.get("enemy_id", &"") as StringName
				var spawn_pos: Vector3 = u_dict.get("spawn_pos", Vector3.ZERO) as Vector3
				var spawn_xz: Vector2 = Vector2(spawn_pos.x, spawn_pos.z)

				if spawn_pos.distance_to(safe_origin) < safe_radius_m or spawn_xz.distance_to(safe_origin_xz) < safe_radius_m:
					continue

				var scene: PackedScene = _get_enemy_scene(enemy_id)
				if scene == null:
					continue

				var inst: Node = scene.instantiate()
				if not (is_instance_valid(inst) and inst is Node3D):
					if is_instance_valid(inst):
						inst.free()
					continue

				var unit: Node3D = inst as Node3D
				var wp_y: float = DRONE_HOVER_Y if enemy_id == SchemasScript.ENEMY_VALKYRIE_DRONE else spawn_pos.y
				var unit_wps: Array[Vector3] = []
				for bwp: Vector3 in base_wps:
					unit_wps.append(Vector3(bwp.x, wp_y, bwp.z))

				# Set position, metadata & waypoints BEFORE add_child so _ready() captures exact anchor & waypoints!
				unit.position = spawn_pos
				unit.set_meta(&"osm_outpost_id", outpost_id)
				unit.set_meta(&"osm_chunk", chunk)
				unit.set_meta(&"patrol_waypoints", unit_wps)
				if &"patrol_waypoints" in unit:
					var cur_wp: Variant = unit.get(&"patrol_waypoints")
					if cur_wp is PackedVector3Array:
						unit.set(&"patrol_waypoints", PackedVector3Array(unit_wps))
					else:
						unit.set(&"patrol_waypoints", unit_wps)

				enemies_parent.add_child(unit)
				wave_units.append(unit)
				spawned.append(unit)

		if not wave_units.is_empty() and is_instance_valid(tracker_node) and tracker_node.has_method(&"register_outpost_wave"):
			tracker_node.call(&"register_outpost_wave", outpost_id, title, wave_units)

	return spawned


# ------------------------------------------------------------------------------------------------ MAP ground helpers
const GREENSPACE_PATH: String = "res://procgen/terrain/GreenspaceBuilder.gd"
const PROP_TREE_CLEAR_M: float = 1.5
const TREE_GRID_M: float = 4.0
static var _tree_grid: Dictionary = {}
static var _tree_grid_loaded: bool = false
const ROAD_NETWORK_PATH: String = "res://procgen/roads/RoadNetworkBuilder.gd"
const ROAD_GRID_M: float = 16.0
static var _road_grid: Dictionary = {}
static var _road_grid_loaded: bool = false
## no-prop zones (water surfaces + footbridge decks) from the paths bake, 64 m tiles: Vector2i -> true (whole tile) or
## Array of [outer: PackedVector2Array, holes: Array] (world xz). Read-only after _ensure_noprop().
const NOPROP_PATH: String = "res://data/purdue/paths/noprop_xz.json"
static var _noprop_tiles: Dictionary = {}
static var _noprop_tile_m: float = 64.0
static var _noprop_loaded: bool = false


## Rest-stop keep-out quads (patio / sign sight line / bus shelter) from gameplay/reststops/RestStopSystem.gd
## (docs/pve/requests/reststops_to_world_patio_keepout.md). Null-safe: empty if the script or method is missing.
## Each entry is [polygon: PackedVector2Array, aabb: Rect2] in world xz. Filled once; read-only afterwards.
const RESTSTOP_SYSTEM_PATH: String = "res://gameplay/reststops/RestStopSystem.gd"
const LANDMARK_REGISTRY_PATH: String = "res://procgen/CampusLandmarkRegistry.gd"
static var _keepout: Array = []
static var _keepout_loaded: bool = false


static func _ensure_keepout() -> void:
	if _keepout_loaded:
		return
	var out: Array = []
	if ResourceLoader.exists(RESTSTOP_SYSTEM_PATH):
		var scr: Variant = load(RESTSTOP_SYSTEM_PATH)
		if scr is Script and (scr as Script).can_instantiate():
			var rects: Variant = null
			for m: Dictionary in (scr as Script).get_script_method_list():
				if String(m.get("name", "")) == "get_keepout_rects":
					rects = (scr as Script).call("get_keepout_rects")
					break
			if rects is Array:
				for r: Variant in (rects as Array):
					if not (r is Dictionary):
						continue
					var poly_v: Variant = (r as Dictionary).get("polygon", null)
					if not (poly_v is PackedVector2Array) or (poly_v as PackedVector2Array).size() < 3:
						continue
					var poly: PackedVector2Array = poly_v
					var bb: Rect2 = Rect2(poly[0], Vector2.ZERO)
					for p: Vector2 in poly:
						bb = bb.expand(p)
					out.append([poly, bb])
	# landmark discs (fountain basins, statues, the P, the arch): landmarks_to_walkways_tree_keepout.md
	if ResourceLoader.exists(LANDMARK_REGISTRY_PATH):
		var reg: Variant = load(LANDMARK_REGISTRY_PATH)
		if reg is Script and (reg as Script).can_instantiate():
			var circles: Variant = null
			for m: Dictionary in (reg as Script).get_script_method_list():
				if String(m.get("name", "")) == "get_tree_keepout_circles":
					circles = (reg as Script).call("get_tree_keepout_circles")
					break
			if circles is Array:
				for c_v: Variant in (circles as Array):
					if not (c_v is Vector3) or (c_v as Vector3).z <= 0.0:
						continue
					var c: Vector3 = c_v
					var cpoly: PackedVector2Array = PackedVector2Array()
					for k: int in 20:
						var a: float = TAU * float(k) / 20.0
						# circumscribed 20-gon so the polygon fully covers the disc
						cpoly.append(Vector2(c.x, c.y) + Vector2(cos(a), sin(a)) * c.z / cos(PI / 20.0))
					out.append([cpoly, Rect2(c.x - c.z * 1.02, c.y - c.z * 1.02, c.z * 2.04, c.z * 2.04)])
	_keepout = out
	_keepout_loaded = true


## Read-only: _keepout is filled on the main thread (prewarm_threaded_plan / build_chunk_street_life); no lazy init here.
static func _in_keepout(xz: Vector2) -> bool:
	for e_v: Variant in _keepout:
		var e: Array = e_v
		if (e[1] as Rect2).has_point(xz) and Geometry2D.is_point_in_polygon(xz, e[0] as PackedVector2Array):
			return true
	return false


## Terrain height (TerrainData.height_at, same surface the terrain mesh renders); 0.0 if TerrainData is unavailable.
static func _terrain_h(xz: Vector2) -> float:
	if not _terrain_checked:
		_terrain_checked = true
		if ResourceLoader.exists(TERRAIN_DATA_PATH):
			var scr: Script = load(TERRAIN_DATA_PATH) as Script
			if scr != null and bool(scr.call(&"ensure_loaded")):
				_terrain_script = scr
	if _terrain_script == null:
		return 0.0
	return float(_terrain_script.call(&"height_at", xz.x, xz.y))


static func _ensure_plazas() -> void:
	if _plazas_loaded:
		return
	_plazas_loaded = true
	if not FileAccess.file_exists(PATH_SURFACES_PATH):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH_SURFACES_PATH))
	if not (d is Dictionary):
		return
	var arr: Array = (d as Dictionary).get("plazas", [])
	for item: Variant in arr:
		if not (item is Dictionary):
			continue
		var outer: Array = (item as Dictionary).get("outer", [])
		if outer.size() < 3:
			continue
		var poly: PackedVector2Array = PackedVector2Array()
		for p: Variant in outer:
			var pa: Array = p as Array
			poly.append(Vector2(float(pa[0]), float(pa[1])))
		var r: Rect2 = Rect2(poly[0], Vector2.ZERO)
		for v: Vector2 in poly:
			r = r.expand(v)
		_plaza_polys.append(poly)
		_plaza_rects.append(r)


static func _is_on_plaza(xz: Vector2) -> bool:
	_ensure_plazas()
	for i: int in range(_plaza_polys.size()):
		if _plaza_rects[i].has_point(xz) and Geometry2D.is_point_in_polygon(xz, _plaza_polys[i]):
			return true
	return false


static func _near_removed(xz: Vector2, removed: PackedVector2Array, r: float) -> bool:
	var r2: float = r * r
	for p: Vector2 in removed:
		if p.distance_squared_to(xz) < r2:
			return true
	return false


## Filters props by category and grounds the survivors on the terrain. xforms are in chunk-local emit space
## (world = origin.xz + local_origin_xz). Dropped world positions are appended to `removed` (colliders / labels).
static func _ground_props(
	xforms: Array[Transform3D], local_origin_xz: Vector2, cat: int, removed: PackedVector2Array
) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for xf: Transform3D in xforms:
		var w: Vector2 = Vector2(xf.origin.x, xf.origin.z) + local_origin_xz
		var drop: bool = not PROP_LIVE_RECT.has_point(w)
		if not drop:
			match cat:
				PropCat.FURNITURE:
					drop = _on_carriageway(w, 0.6) or OsmCampusLoaderScript.is_point_on_any_road(w, 0.0)
				PropCat.VEHICLE:
					drop = w.distance_to(BELL_TOWER_XZ) < BELL_TOWER_CLEAR_M or _is_on_plaza(w)
				PropCat.BARRIER:
					drop = w.distance_to(BELL_TOWER_XZ) < BELL_TOWER_CLEAR_M + 15.0 or _is_on_plaza(w)
				_:
					drop = false
		# keep >= 1.5 m from every Greenspace tree trunk (kiosks / lamps / benches were clipping trunks)
		if not drop and cat != PropCat.FREE and _near_tree(w, PROP_TREE_CLEAR_M):
			drop = true
		# never in a pond / the Wabash or on a footbridge deck (lamps stood in the river along the Myers bridge)
		if not drop and cat != PropCat.FREE and _in_noprop(w):
			drop = true
		# rest-stop patios / sign sight lines / bus shelters stay clear (reststops_to_world_patio_keepout.md)
		if not drop and cat != PropCat.FREE and _in_keepout(w):
			drop = true
		if drop:
			removed.append(w)
			continue
		var g: Transform3D = xf
		g.origin.y += _ground_h(w)
		out.append(g)
	return out


## Base height for a prop footprint: the LOWEST terrain sample under a ~0.8 m footprint, so a post on a slope never
## shows a gap on its downhill side (the uphill side sinks a few cm into the ground / walkway, which reads correctly).
static func _ground_h(xz: Vector2) -> float:
	var h: float = _terrain_h(xz)
	for o: Vector2 in [Vector2(0.4, 0.0), Vector2(-0.4, 0.0), Vector2(0.0, 0.4), Vector2(0.0, -0.4)]:
		h = minf(h, _terrain_h(xz + o))
	return h


## True if xz lies on a rendered carriageway of the roads bake (RoadNetworkBuilder graph: chain centrelines with
## their asphalt width, plus junction polygons), within `margin` metres. Bridges / elevated layers are ignored.
static func _on_carriageway(xz: Vector2, margin: float) -> bool:
	_ensure_road_grid()
	var c: Vector2i = Vector2i(floori(xz.x / ROAD_GRID_M), floori(xz.y / ROAD_GRID_M))
	if not _road_grid.has(c):
		return false
	for e: Variant in (_road_grid[c] as Array):
		var it: Array = e as Array
		if int(it[0]) == 0:
			var a: Vector2 = it[1]
			var b: Vector2 = it[2]
			var hw: float = float(it[3]) + margin
			var q: Vector2 = Geometry2D.get_closest_point_to_segment(xz, a, b)
			if q.distance_squared_to(xz) < hw * hw:
				return true
		else:
			var poly: PackedVector2Array = it[1]
			if Geometry2D.is_point_in_polygon(xz, poly):
				return true
			if margin > 0.0:
				for k: int in poly.size():
					var q2: Vector2 = Geometry2D.get_closest_point_to_segment(xz, poly[k], poly[(k + 1) % poly.size()])
					if q2.distance_squared_to(xz) < margin * margin:
						return true
	return false


static func _road_grid_add(lo: Vector2, hi: Vector2, item: Array) -> void:
	for gz: int in range(floori(lo.y / ROAD_GRID_M), floori(hi.y / ROAD_GRID_M) + 1):
		for gx: int in range(floori(lo.x / ROAD_GRID_M), floori(hi.x / ROAD_GRID_M) + 1):
			var c: Vector2i = Vector2i(gx, gz)
			if not _road_grid.has(c):
				_road_grid[c] = []
			(_road_grid[c] as Array).append(item)


static func _ensure_road_grid() -> void:
	if _road_grid_loaded:
		return
	_road_grid_loaded = true
	if not ResourceLoader.exists(ROAD_NETWORK_PATH):
		return
	var rnb: Script = load(ROAD_NETWORK_PATH) as Script
	if rnb == null:
		return
	var g: Variant = rnb.call(&"get_graph")
	if not (g is Dictionary):
		return
	var pad: float = 1.0
	for ch_v: Variant in ((g as Dictionary).get("chains", []) as Array):
		var ch: Dictionary = ch_v as Dictionary
		if bool(ch.get("bridge", false)) or int(ch.get("layer", 0)) > 0:
			continue
		var hw: float = float(ch.get("width", 6.0)) * 0.5
		var pts: Array = ch.get("pts", [])
		for i: int in range(pts.size() - 1):
			var p0: Array = pts[i]
			var p1: Array = pts[i + 1]
			var a: Vector2 = Vector2(float(p0[0]), float(p0[2]))
			var b: Vector2 = Vector2(float(p1[0]), float(p1[2]))
			var r: float = hw + pad
			_road_grid_add(Vector2(minf(a.x, b.x) - r, minf(a.y, b.y) - r), Vector2(maxf(a.x, b.x) + r, maxf(a.y, b.y) + r),
				[0, a, b, hw])
	for j_v: Variant in ((g as Dictionary).get("junctions", []) as Array):
		var j: Dictionary = j_v as Dictionary
		if int(j.get("layer", 0)) > 0:
			continue
		var poly: PackedVector2Array = PackedVector2Array()
		for q: Variant in (j.get("poly", []) as Array):
			poly.append(Vector2(float((q as Array)[0]), float((q as Array)[1])))
		if poly.size() < 3:
			continue
		var lo: Vector2 = poly[0]
		var hi: Vector2 = poly[0]
		for v: Vector2 in poly:
			lo = Vector2(minf(lo.x, v.x), minf(lo.y, v.y))
			hi = Vector2(maxf(hi.x, v.x), maxf(hi.y, v.y))
		_road_grid_add(lo - Vector2(pad, pad), hi + Vector2(pad, pad), [1, poly])


static func _ensure_tree_grid() -> void:
	if _tree_grid_loaded:
		return
	_tree_grid_loaded = true
	if not ResourceLoader.exists(GREENSPACE_PATH):
		return
	var gsb: Script = load(GREENSPACE_PATH) as Script
	if gsb == null:
		return
	var data: PackedFloat32Array = gsb.call(&"get_tree_data")
	for i: int in range(0, data.size() - 5, 6):
		var c: Vector2i = Vector2i(floori(data[i] / TREE_GRID_M), floori(data[i + 2] / TREE_GRID_M))
		if not _tree_grid.has(c):
			_tree_grid[c] = PackedVector2Array()
		var arr: PackedVector2Array = _tree_grid[c]
		arr.append(Vector2(data[i], data[i + 2]))
		_tree_grid[c] = arr


static func _ensure_noprop() -> void:
	if _noprop_loaded:
		return
	_noprop_loaded = true
	if not FileAccess.file_exists(NOPROP_PATH):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(NOPROP_PATH))
	if not (d is Dictionary):
		return
	_noprop_tile_m = float((d as Dictionary).get("tile_m", 64.0))
	var tiles: Variant = (d as Dictionary).get("tiles", {})
	if not (tiles is Dictionary):
		return
	for key_v: Variant in (tiles as Dictionary).keys():
		var parts: PackedStringArray = String(key_v).split(",")
		if parts.size() != 2:
			continue
		var c: Vector2i = Vector2i(int(parts[0]), int(parts[1]))
		var val: Variant = (tiles as Dictionary)[key_v]
		if val is String:
			_noprop_tiles[c] = true
			continue
		if not (val is Array):
			continue
		var rings: Array = []
		for r_v: Variant in (val as Array):
			if not (r_v is Dictionary):
				continue
			var outer: PackedVector2Array = _np_ring((r_v as Dictionary).get("outer", []))
			if outer.size() < 3:
				continue
			var holes: Array = []
			for h_v: Variant in ((r_v as Dictionary).get("holes", []) as Array):
				var hr: PackedVector2Array = _np_ring(h_v)
				if hr.size() >= 3:
					holes.append(hr)
			rings.append([outer, holes])
		if not rings.is_empty():
			_noprop_tiles[c] = rings


static func _np_ring(v: Variant) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	if v is Array:
		for p: Variant in (v as Array):
			var pa: Array = p as Array
			out.append(Vector2(float(pa[0]), float(pa[1])))
	return out


## True if xz lies on a water surface or a footbridge deck (+1.5 m) of the paths bake.
static func _in_noprop(xz: Vector2) -> bool:
	_ensure_noprop()
	if _noprop_tiles.is_empty():
		return false
	var c: Vector2i = Vector2i(floori(xz.x / _noprop_tile_m), floori(xz.y / _noprop_tile_m))
	if not _noprop_tiles.has(c):
		return false
	var val: Variant = _noprop_tiles[c]
	if val is bool:
		return true
	for r_v: Variant in (val as Array):
		var r: Array = r_v as Array
		if not Geometry2D.is_point_in_polygon(xz, r[0] as PackedVector2Array):
			continue
		var in_hole: bool = false
		for h_v: Variant in (r[1] as Array):
			if Geometry2D.is_point_in_polygon(xz, h_v as PackedVector2Array):
				in_hole = true
				break
		if not in_hole:
			return true
	return false


static func _near_tree(xz: Vector2, r: float) -> bool:
	_ensure_tree_grid()
	if _tree_grid.is_empty():
		return false
	var r2: float = r * r
	var c0: Vector2i = Vector2i(floori(xz.x / TREE_GRID_M), floori(xz.y / TREE_GRID_M))
	for dz: int in range(-1, 2):
		for dx: int in range(-1, 2):
			var c: Vector2i = c0 + Vector2i(dx, dz)
			if not _tree_grid.has(c):
				continue
			for t: Vector2 in (_tree_grid[c] as PackedVector2Array):
				if t.distance_squared_to(xz) < r2:
					return true
	return false


## Purdue lamp-post banner pair: Old Gold (#CEB888) cloth with a black band and a small gold "P" field, on two short
## iron arms. Origin = pole axis at the lower arm; banners hang +-X of the pole (matches the legacy banner transform).
static func _get_campus_banner_mesh() -> Mesh:
	var key: StringName = &"map:campus_banner"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh
	var am: ArrayMesh = ArrayMesh.new()
	var iron: StandardMaterial3D = StandardMaterial3D.new()
	iron.albedo_color = Color(0.035, 0.035, 0.04)
	iron.roughness = 0.55
	iron.metallic = 0.6
	var gold: StandardMaterial3D = StandardMaterial3D.new()
	gold.albedo_color = Color(0.81, 0.72, 0.53)
	gold.roughness = 0.85
	gold.cull_mode = BaseMaterial3D.CULL_DISABLED
	var black: StandardMaterial3D = StandardMaterial3D.new()
	black.albedo_color = Color(0.03, 0.03, 0.03)
	black.roughness = 0.9
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st: SurfaceTool = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(1.30, 0.035, 0.035), Vector3(0.0, 0.0, 0.0))
	_append_box(st, Vector3(1.30, 0.035, 0.035), Vector3(0.0, 1.20, 0.0))
	_append_cylinder(st, 0.09, 0.09, 0.10, 8, Vector3(0.0, 0.0, 0.0))
	_append_cylinder(st, 0.09, 0.09, 0.10, 8, Vector3(0.0, 1.20, 0.0))
	_commit_st_surface(st, iron, am)
	for col_i: int in 2:
		var st2: SurfaceTool = SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		for side: float in [-1.0, 1.0]:
			var cx: float = side * 0.40
			if col_i == 0:
				# gold cloth: upper field 1.18 -> 0.42 m and swallow-tail-free bottom 0.12 -> 0.0
				_append_box(st2, Vector3(0.46, 0.76, 0.012), Vector3(cx, 0.80, 0.0))
				_append_box(st2, Vector3(0.46, 0.10, 0.012), Vector3(cx, 0.07, 0.0))
			else:
				# black band across the lower third + thin black top hem
				_append_box(st2, Vector3(0.462, 0.30, 0.013), Vector3(cx, 0.27, 0.0))
				_append_box(st2, Vector3(0.462, 0.03, 0.013), Vector3(cx, 1.165, 0.0))
		_commit_st_surface(st2, gold if col_i == 0 else black, am)
	_mesh_cache[key] = am
	return am
