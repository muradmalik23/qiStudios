extends Node
## Hybrid .glb Override & Zero-Orphan Procedural AssetRegistry (Autoload #4).
## Preserves 100% of Wave 1 stub API while adding strict path-traversal hardening,
## .glb-first PackedScene override loading, multi-part ArrayMesh caching,
## zero-orphan PackedScene template instancing, non-persistent group restoration,
## mutable-metadata deep-copy isolation, and recursive Socket_* discovery.
## IMPORTANT: Must NOT declare `class_name` (collides with [autoload] AssetRegistry).

const MODELS_ROOT_DIR: String = "res://assets/models"
const MAX_ASSET_ID_LENGTH: int = 128
const MAX_CACHE_SUBPATH_LENGTH: int = 256
const MODEL_SUBDIRS: Array[String] = [
	"enemies",
	"vehicles",
	"landmarks",
	"characters",
	"props",
	"weapons",
]

var _mesh_cache: Dictionary = {}  # StringName -> Mesh (primary <asset_id> and <asset_id>::<rel_path>)
var _visual_cache: Dictionary = {}  # StringName -> Dictionary (PackedScene/blueprint template entry)
var _glb_scene_cache: Dictionary = {}  # String (res://assets/models/...glb) -> PackedScene

var _cache_hits: int = 0
var _cache_misses: int = 0
var _glb_hits: int = 0
var _procedural_hits: int = 0
var _fallback_builds: int = 0


# ==============================================================================
# 1. Strict Asset ID Validation & Path-Traversal Hardening
# ==============================================================================

static func is_valid_asset_id(asset_id: StringName) -> bool:
	var raw: String = String(asset_id)
	var length: int = raw.length()
	if length == 0 or length > MAX_ASSET_ID_LENGTH:
		return false
	for i: int in range(length):
		var code: int = raw.unicode_at(i)
		var is_allowed: bool = (
			(code >= 65 and code <= 90)
			or (code >= 97 and code <= 122)
			or (code >= 48 and code <= 57)
			or code == 95
			or code == 45
		)
		if not is_allowed:
			return false
	return true


static func _is_valid_cache_key(cache_key: StringName) -> bool:
	if is_valid_asset_id(cache_key):
		return true
	var raw: String = String(cache_key)
	var sep_idx: int = raw.find("::")
	if sep_idx <= 0:
		return false
	var base_id: String = raw.substr(0, sep_idx)
	if not is_valid_asset_id(StringName(base_id)):
		return false
	var rel_path: String = raw.substr(sep_idx + 2)
	var rel_len: int = rel_path.length()
	if rel_len == 0 or rel_len > MAX_CACHE_SUBPATH_LENGTH:
		return false
	if rel_path.begins_with("/") or rel_path.ends_with("/"):
		return false
	if rel_path.contains("//"):
		return false
	for i: int in range(rel_len):
		var code: int = rel_path.unicode_at(i)
		var is_allowed: bool = (
			(code >= 65 and code <= 90)
			or (code >= 97 and code <= 122)
			or (code >= 48 and code <= 57)
			or code == 95
			or code == 45
			or code == 64
			or code == 47
		)
		if not is_allowed:
			return false
	return true


func resolve_glb_path(asset_id: StringName) -> String:
	if not is_valid_asset_id(asset_id):
		return ""
	var id_str: String = String(asset_id)
	var primary: String = "%s/%s.glb" % [MODELS_ROOT_DIR, id_str]
	if ResourceLoader.exists(primary):
		return primary
	for subdir: String in MODEL_SUBDIRS:
		var sub_path: String = "%s/%s/%s.glb" % [MODELS_ROOT_DIR, subdir, id_str]
		if ResourceLoader.exists(sub_path):
			return sub_path
	return primary


func has_glb_override(asset_id: StringName) -> bool:
	return not _find_existing_glb_path(asset_id).is_empty()


func _find_existing_glb_path(asset_id: StringName) -> String:
	var resolved: String = resolve_glb_path(asset_id)
	if resolved.is_empty():
		return ""
	if ResourceLoader.exists(resolved):
		return resolved
	return ""


# ==============================================================================
# 2. Core Mesh & Hybrid Visual Instantiation API
# ==============================================================================

func get_mesh(asset_id: StringName, fallback_builder: Callable = Callable()) -> Mesh:
	var valid_key: bool = _is_valid_cache_key(asset_id)
	if valid_key and _mesh_cache.has(asset_id):
		var existing: Mesh = _mesh_cache[asset_id] as Mesh
		if existing != null:
			_cache_hits += 1
			_procedural_hits += 1
			return existing
	elif not valid_key and asset_id != &"":
		push_warning(
			"AssetRegistry: Rejected invalid mesh cache key '%s'; using uncached fallback_builder."
			% String(asset_id).c_escape()
		)
	_cache_misses += 1
	if fallback_builder.is_valid():
		_fallback_builds += 1
		var built: Variant = fallback_builder.call()
		if built is Mesh:
			var built_mesh: Mesh = built as Mesh
			if valid_key:
				_mesh_cache[asset_id] = built_mesh
			return built_mesh
		if built is Node:
			(built as Node).free()
	return null


func instantiate_visual(asset_id: StringName, fallback_builder: Callable = Callable()) -> Node3D:
	var valid_id: bool = is_valid_asset_id(asset_id)

	# Step 1: .glb override first (only for strictly validated asset_ids).
	if valid_id:
		var glb_path: String = _find_existing_glb_path(asset_id)
		if not glb_path.is_empty():
			var glb_inst: Node3D = _try_instantiate_glb(asset_id, glb_path)
			if glb_inst != null:
				_glb_hits += 1
				return glb_inst
	elif asset_id != &"":
		push_warning(
			"AssetRegistry: Rejected invalid asset_id '%s'; using uncached fallback_builder."
			% String(asset_id).c_escape()
		)

	# Step 2: Cached procedural visual template hit (reuses ArrayMesh refs, fresh Node3D/Socket_* tree).
	if valid_id and _visual_cache.has(asset_id):
		var entry: Dictionary = _visual_cache[asset_id] as Dictionary
		var cloned: Node3D = _instantiate_visual_entry(entry)
		if cloned != null:
			_cache_hits += 1
			_procedural_hits += 1
			return cloned
		_visual_cache.erase(asset_id)

	# Step 3: Pre-registered single mesh hit (e.g. register_procedural_mesh / register_cached_mesh).
	if valid_id and _mesh_cache.has(asset_id):
		var cached_mesh: Mesh = _mesh_cache[asset_id] as Mesh
		if cached_mesh != null:
			_cache_hits += 1
			_procedural_hits += 1
			return _wrap_mesh_in_node3d(asset_id, cached_mesh)

	# Step 4: Cache miss -> execute fallback_builder.
	_cache_misses += 1
	if fallback_builder.is_valid():
		_fallback_builds += 1
		var built: Variant = fallback_builder.call()

		if built is Node3D:
			var visual_root: Node3D = built as Node3D
			if valid_id:
				_index_meshes_from_hierarchy(asset_id, visual_root)
				_cache_visual_template(asset_id, visual_root)
			return visual_root

		if built is Mesh:
			var built_mesh: Mesh = built as Mesh
			var safe_name: StringName = asset_id if valid_id else &"ProceduralVisual"
			var wrapper: Node3D = _wrap_mesh_in_node3d(safe_name, built_mesh)
			if valid_id:
				_mesh_cache[asset_id] = built_mesh
				_cache_visual_template(asset_id, wrapper)
			return wrapper

		if built is Node:
			(built as Node).free()
		push_warning(
			"AssetRegistry: fallback_builder for '%s' returned unsupported type (%d); returning empty fallback Node3D."
			% [String(asset_id).c_escape(), typeof(built)]
		)
		return _make_empty_fallback(asset_id if valid_id else &"")

	# Step 5: No GLB, no cached visual/mesh, and invalid/empty fallback_builder.
	push_warning(
		"AssetRegistry: No GLB, cached visual, or valid fallback_builder for '%s'; returning empty fallback Node3D."
		% String(asset_id).c_escape()
	)
	return _make_empty_fallback(asset_id if valid_id else &"")


# ==============================================================================
# 3. Cache Registration, Inspection & Eviction API
# ==============================================================================

func register_procedural_mesh(asset_id: StringName, mesh: Mesh) -> void:
	if not _is_valid_cache_key(asset_id):
		if asset_id != &"":
			push_warning(
				"AssetRegistry: Rejected invalid cache key '%s' in register_procedural_mesh."
				% String(asset_id).c_escape()
			)
		return
	if mesh == null:
		return
	var id_str: String = String(asset_id)
	if not id_str.contains("::"):
		_erase_mesh_subkeys(id_str)
		if _visual_cache.has(asset_id):
			_visual_cache.erase(asset_id)
	_mesh_cache[asset_id] = mesh


func register_cached_mesh(cache_key: StringName, mesh: Mesh) -> void:
	register_procedural_mesh(cache_key, mesh)


func get_cached_mesh(cache_key: StringName) -> ArrayMesh:
	if cache_key == &"" or not _mesh_cache.has(cache_key):
		return null
	var mesh_var: Variant = _mesh_cache[cache_key]
	if mesh_var is ArrayMesh:
		return mesh_var as ArrayMesh
	return null


func unregister_mesh(asset_id: StringName) -> void:
	if asset_id == &"":
		return
	_mesh_cache.erase(asset_id)
	_erase_mesh_subkeys(String(asset_id))
	_visual_cache.erase(asset_id)
	if is_valid_asset_id(asset_id):
		var id_str: String = String(asset_id)
		_glb_scene_cache.erase("%s/%s.glb" % [MODELS_ROOT_DIR, id_str])
		for subdir: String in MODEL_SUBDIRS:
			_glb_scene_cache.erase("%s/%s/%s.glb" % [MODELS_ROOT_DIR, subdir, id_str])


func _erase_mesh_subkeys(prefix_id: String) -> void:
	var prefix: String = "%s::" % prefix_id
	var keys_to_remove: Array[StringName] = []
	for key_var: Variant in _mesh_cache.keys():
		var key_sn: StringName = key_var as StringName
		if String(key_sn).begins_with(prefix):
			keys_to_remove.append(key_sn)
	for key_sn: StringName in keys_to_remove:
		_mesh_cache.erase(key_sn)


func clear_cache() -> void:
	_mesh_cache.clear()
	_visual_cache.clear()
	_glb_scene_cache.clear()
	_cache_hits = 0
	_cache_misses = 0
	_glb_hits = 0
	_procedural_hits = 0
	_fallback_builds = 0


func get_registered_ids() -> Array[StringName]:
	var seen: Dictionary = {}
	var ids: Array[StringName] = []
	for key_var: Variant in _mesh_cache.keys():
		var key_sn: StringName = key_var as StringName
		if not seen.has(key_sn):
			seen[key_sn] = true
			ids.append(key_sn)
	for key_var: Variant in _visual_cache.keys():
		var key_sn: StringName = key_var as StringName
		if not seen.has(key_sn):
			seen[key_sn] = true
			ids.append(key_sn)
	return ids


func get_cache_stats() -> Dictionary:
	var unique_mesh_ids: Dictionary = {}
	for mesh_var: Variant in _mesh_cache.values():
		if mesh_var is Mesh:
			unique_mesh_ids[(mesh_var as Mesh).get_instance_id()] = true
	return {
		"hits": _cache_hits,
		"misses": _cache_misses,
		"glb_hits": _glb_hits,
		"procedural_hits": _procedural_hits,
		"fallback_builds": _fallback_builds,
		"cached_meshes": _mesh_cache.size(),
		"unique_meshes": unique_mesh_ids.size(),
		"cached_visuals": _visual_cache.size(),
		"cached_glb_scenes": _glb_scene_cache.size(),
		"orphan_prototypes": 0,
	}


# ==============================================================================
# 4. Socket Discovery Helpers
# ==============================================================================

func find_sockets(visual_root: Node3D) -> Dictionary:
	var sockets: Dictionary = {}
	if visual_root == null:
		return sockets
	_collect_sockets_recursive(visual_root, sockets)
	return sockets


func get_socket(visual_root: Node3D, socket_name: StringName) -> Marker3D:
	if visual_root == null or socket_name == &"":
		return null
	return _find_socket_recursive(visual_root, socket_name)


func _find_socket_recursive(node: Node, socket_name: StringName) -> Marker3D:
	if node is Marker3D and StringName(node.name) == socket_name:
		return node as Marker3D
	for child: Node in node.get_children():
		var found: Marker3D = _find_socket_recursive(child, socket_name)
		if found != null:
			return found
	return null


func _collect_sockets_recursive(node: Node, sockets: Dictionary) -> void:
	if node is Marker3D:
		var node_name: String = String(node.name)
		if node_name.begins_with("Socket_"):
			var socket_key: StringName = StringName(node_name)
			if not sockets.has(socket_key):
				sockets[socket_key] = node as Marker3D
	for child: Node in node.get_children():
		_collect_sockets_recursive(child, sockets)


# ==============================================================================
# 5. Internal .glb Instantiation, Indexing & Zero-Orphan Template Engine
# ==============================================================================

func _try_instantiate_glb(asset_id: StringName, glb_path: String) -> Node3D:
	var scene: PackedScene = null
	var from_cache: bool = _glb_scene_cache.has(glb_path)
	if from_cache:
		scene = _glb_scene_cache[glb_path] as PackedScene
	else:
		var loaded: Resource = ResourceLoader.load(glb_path)
		if loaded is PackedScene:
			scene = loaded as PackedScene
		else:
			push_warning(
				"AssetRegistry: GLB at '%s' for '%s' did not load as PackedScene; falling back to procedural builder."
				% [glb_path, String(asset_id)]
			)
			return null

	if scene == null or not scene.can_instantiate():
		_glb_scene_cache.erase(glb_path)
		push_warning(
			"AssetRegistry: GLB PackedScene at '%s' for '%s' is null or cannot be instantiated; falling back to procedural builder."
			% [glb_path, String(asset_id)]
		)
		return null

	var inst_node: Node = scene.instantiate()
	if not (inst_node is Node3D):
		if inst_node != null:
			inst_node.free()
		_glb_scene_cache.erase(glb_path)
		push_warning(
			"AssetRegistry: GLB '%s' for '%s' did not instantiate a Node3D; falling back to procedural builder."
			% [glb_path, String(asset_id)]
		)
		return null

	if not from_cache:
		_glb_scene_cache[glb_path] = scene
	var visual_root: Node3D = inst_node as Node3D
	if from_cache:
		_cache_hits += 1
	else:
		_cache_misses += 1
		_index_meshes_from_hierarchy(asset_id, visual_root)
	return visual_root


func _index_meshes_from_hierarchy(asset_id: StringName, root: Node3D) -> void:
	var state: Dictionary = {"primary_set": false}
	_index_meshes_recursive(asset_id, root, root, state)


func _index_meshes_recursive(
	asset_id: StringName,
	root: Node3D,
	node: Node,
	state: Dictionary
) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			if node == root:
				_mesh_cache[asset_id] = mi.mesh
				state["primary_set"] = true
			else:
				var rel_path: String = String(root.get_path_to(mi))
				var part_key: StringName = StringName("%s::%s" % [String(asset_id), rel_path])
				_mesh_cache[part_key] = mi.mesh
				if not (state["primary_set"] as bool):
					_mesh_cache[asset_id] = mi.mesh
					state["primary_set"] = true
	for child: Node in node.get_children():
		_index_meshes_recursive(asset_id, root, child, state)


func _cache_visual_template(asset_id: StringName, root: Node3D) -> void:
	var groups_map: Dictionary = {}
	_collect_node_groups(root, root, groups_map)
	var has_mutable_meta: bool = _has_mutable_metadata(root)

	var saved_owners: Array = []
	_prepare_pack_owners(root, root, saved_owners)

	var packed := PackedScene.new()
	var pack_err: Error = packed.pack(root)

	for i: int in range(saved_owners.size() - 1, -1, -1):
		var pair: Array = saved_owners[i] as Array
		var target_node: Node = pair[0] as Node
		var prev_owner: Node = pair[1] as Node
		if is_instance_valid(target_node):
			target_node.owner = prev_owner

	if pack_err == OK and packed.can_instantiate():
		if has_mutable_meta:
			_deep_copy_mutable_metadata(root)
		_visual_cache[asset_id] = {
			"kind": &"packed",
			"scene": packed,
			"groups": groups_map,
			"has_mutable_meta": has_mutable_meta,
		}
		return

	# Defensive zero-orphan fallback if PackedScene.pack() ever fails.
	_visual_cache[asset_id] = {
		"kind": &"blueprint",
		"tree": _capture_blueprint(root),
	}


func _instantiate_visual_entry(entry: Dictionary) -> Node3D:
	var kind: StringName = entry.get("kind", &"") as StringName
	if kind == &"packed":
		var scene: PackedScene = entry.get("scene") as PackedScene
		if scene == null or not scene.can_instantiate():
			push_warning("AssetRegistry: Cached visual PackedScene is null or cannot be instantiated.")
			return null
		var inst: Node = scene.instantiate()
		if not (inst is Node3D):
			if inst != null:
				inst.free()
			push_warning("AssetRegistry: Cached visual PackedScene did not instantiate a Node3D.")
			return null
		var inst_3d: Node3D = inst as Node3D
		var groups_map: Dictionary = entry.get("groups", {}) as Dictionary
		if not groups_map.is_empty():
			_apply_node_groups(inst_3d, groups_map)
		if entry.get("has_mutable_meta", false) as bool:
			_deep_copy_mutable_metadata(inst_3d)
		return inst_3d
	if kind == &"blueprint":
		var tree: Dictionary = entry.get("tree", {}) as Dictionary
		if tree.is_empty():
			return null
		return _instantiate_blueprint(tree)
	return null


func _prepare_pack_owners(node: Node, root: Node, saved_owners: Array) -> void:
	for child: Node in node.get_children():
		saved_owners.append([child, child.owner])
		child.owner = root
		if child.scene_file_path.is_empty():
			_prepare_pack_owners(child, root, saved_owners)


func _collect_node_groups(node: Node, root: Node, groups_map: Dictionary) -> void:
	var user_groups: Array[StringName] = []
	for grp: StringName in node.get_groups():
		if not String(grp).begins_with("_"):
			user_groups.append(grp)
	if not user_groups.is_empty():
		var rel_path: NodePath = NodePath(".") if node == root else root.get_path_to(node)
		groups_map[rel_path] = user_groups
	for child: Node in node.get_children():
		_collect_node_groups(child, root, groups_map)


func _apply_node_groups(root: Node3D, groups_map: Dictionary) -> void:
	for rel_path_var: Variant in groups_map.keys():
		var rel_path: NodePath = rel_path_var as NodePath
		var target: Node = root if rel_path == NodePath(".") else root.get_node_or_null(rel_path)
		if target == null:
			continue
		var grp_list: Array = groups_map[rel_path] as Array
		for grp_var: Variant in grp_list:
			var grp: StringName = grp_var as StringName
			if not target.is_in_group(grp):
				target.add_to_group(grp)


func _has_mutable_metadata(node: Node) -> bool:
	for meta_key: StringName in node.get_meta_list():
		var val: Variant = node.get_meta(meta_key)
		if val is Dictionary or val is Array:
			return true
	for child: Node in node.get_children():
		if _has_mutable_metadata(child):
			return true
	return false


func _deep_copy_mutable_metadata(node: Node) -> void:
	for meta_key: StringName in node.get_meta_list():
		var val: Variant = node.get_meta(meta_key)
		if val is Dictionary:
			node.set_meta(meta_key, (val as Dictionary).duplicate(true))
		elif val is Array:
			node.set_meta(meta_key, (val as Array).duplicate(true))
	for child: Node in node.get_children():
		_deep_copy_mutable_metadata(child)


func _capture_blueprint(node: Node3D) -> Dictionary:
	var meta_copy: Dictionary = {}
	for meta_key: StringName in node.get_meta_list():
		var val: Variant = node.get_meta(meta_key)
		if val is Dictionary:
			meta_copy[meta_key] = (val as Dictionary).duplicate(true)
		elif val is Array:
			meta_copy[meta_key] = (val as Array).duplicate(true)
		else:
			meta_copy[meta_key] = val

	var groups: Array[StringName] = []
	for grp: StringName in node.get_groups():
		if not String(grp).begins_with("_"):
			groups.append(grp)

	var kind: StringName = &"Node3D"
	var extra: Dictionary = {}
	if node is MeshInstance3D:
		kind = &"MeshInstance3D"
		var mi: MeshInstance3D = node as MeshInstance3D
		var surf_mats: Dictionary = {}
		if mi.mesh != null:
			for s: int in range(mi.mesh.get_surface_count()):
				var smat: Material = mi.get_surface_override_material(s)
				if smat != null:
					surf_mats[s] = smat
		extra = {
			"mesh": mi.mesh,
			"material_override": mi.material_override,
			"surface_overrides": surf_mats,
			"cast_shadow": mi.cast_shadow,
			"layers": mi.layers,
			"gi_mode": mi.gi_mode,
			"transparency": mi.transparency,
		}
	elif node is Marker3D:
		kind = &"Marker3D"
		extra = {"gizmo_extents": (node as Marker3D).gizmo_extents}
	elif node is SpotLight3D:
		kind = &"SpotLight3D"
		var sl: SpotLight3D = node as SpotLight3D
		extra = {
			"light_color": sl.light_color,
			"light_energy": sl.light_energy,
			"spot_range": sl.spot_range,
			"spot_angle": sl.spot_angle,
			"spot_attenuation": sl.spot_attenuation,
			"shadow_enabled": sl.shadow_enabled,
		}
	elif node is OmniLight3D:
		kind = &"OmniLight3D"
		var ol: OmniLight3D = node as OmniLight3D
		extra = {
			"light_color": ol.light_color,
			"light_energy": ol.light_energy,
			"omni_range": ol.omni_range,
			"omni_attenuation": ol.omni_attenuation,
			"shadow_enabled": ol.shadow_enabled,
		}

	var child_blueprints: Array = []
	for child: Node in node.get_children():
		if child is Node3D:
			child_blueprints.append(_capture_blueprint(child as Node3D))

	return {
		"kind": kind,
		"name": String(node.name),
		"transform": node.transform,
		"visible": node.visible,
		"meta": meta_copy,
		"groups": groups,
		"extra": extra,
		"children": child_blueprints,
	}


func _instantiate_blueprint(bp: Dictionary) -> Node3D:
	var kind: StringName = bp.get("kind", &"Node3D") as StringName
	var extra: Dictionary = bp.get("extra", {}) as Dictionary
	var node: Node3D = null

	if kind == &"MeshInstance3D":
		var mi := MeshInstance3D.new()
		mi.mesh = extra.get("mesh") as Mesh
		mi.material_override = extra.get("material_override") as Material
		var surf_mats: Dictionary = extra.get("surface_overrides", {}) as Dictionary
		for s_var: Variant in surf_mats.keys():
			mi.set_surface_override_material(int(s_var), surf_mats[s_var] as Material)
		mi.cast_shadow = extra.get("cast_shadow", GeometryInstance3D.SHADOW_CASTING_SETTING_ON) as GeometryInstance3D.ShadowCastingSetting
		mi.layers = int(extra.get("layers", 1))
		mi.gi_mode = extra.get("gi_mode", GeometryInstance3D.GI_MODE_STATIC) as GeometryInstance3D.GIMode
		mi.transparency = float(extra.get("transparency", 0.0))
		node = mi
	elif kind == &"Marker3D":
		var mk := Marker3D.new()
		mk.gizmo_extents = float(extra.get("gizmo_extents", 0.25))
		node = mk
	elif kind == &"SpotLight3D":
		var sl := SpotLight3D.new()
		sl.light_color = extra.get("light_color", Color.WHITE) as Color
		sl.light_energy = float(extra.get("light_energy", 1.0))
		sl.spot_range = float(extra.get("spot_range", 5.0))
		sl.spot_angle = float(extra.get("spot_angle", 45.0))
		sl.spot_attenuation = float(extra.get("spot_attenuation", 1.0))
		sl.shadow_enabled = bool(extra.get("shadow_enabled", false))
		node = sl
	elif kind == &"OmniLight3D":
		var ol := OmniLight3D.new()
		ol.light_color = extra.get("light_color", Color.WHITE) as Color
		ol.light_energy = float(extra.get("light_energy", 1.0))
		ol.omni_range = float(extra.get("omni_range", 5.0))
		ol.omni_attenuation = float(extra.get("omni_attenuation", 1.0))
		ol.shadow_enabled = bool(extra.get("shadow_enabled", false))
		node = ol
	else:
		node = Node3D.new()

	node.name = String(bp.get("name", "Node3D"))
	node.transform = bp.get("transform", Transform3D.IDENTITY) as Transform3D
	node.visible = bool(bp.get("visible", true))

	var meta_dict: Dictionary = bp.get("meta", {}) as Dictionary
	for meta_key_var: Variant in meta_dict.keys():
		var meta_key: StringName = meta_key_var as StringName
		var val: Variant = meta_dict[meta_key]
		if val is Dictionary:
			node.set_meta(meta_key, (val as Dictionary).duplicate(true))
		elif val is Array:
			node.set_meta(meta_key, (val as Array).duplicate(true))
		else:
			node.set_meta(meta_key, val)

	var groups: Array = bp.get("groups", []) as Array
	for grp_var: Variant in groups:
		node.add_to_group(grp_var as StringName)

	var children: Array = bp.get("children", []) as Array
	for child_var: Variant in children:
		var child_bp: Dictionary = child_var as Dictionary
		var child_node: Node3D = _instantiate_blueprint(child_bp)
		node.add_child(child_node)

	return node


func _wrap_mesh_in_node3d(root_name: StringName, mesh: Mesh) -> Node3D:
	var wrapper := Node3D.new()
	wrapper.name = String(root_name) if root_name != &"" else "ProceduralVisual"
	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "Mesh"
	mesh_inst.mesh = mesh
	wrapper.add_child(mesh_inst)
	return wrapper


func _make_empty_fallback(asset_id: StringName) -> Node3D:
	var fallback := Node3D.new()
	fallback.name = String(asset_id) if asset_id != &"" else "FallbackVisual"
	return fallback
