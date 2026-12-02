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
const STRINGNAME_EXTRA_KEYS: Dictionary = {
	"weakpoint_id": true,
	"steer_axis": true,
}
const WEAPON_ASSET_IDS: Dictionary = {
	"lorentz_railgun": true,
	"coil_nailer_2k1": true,
	"cryo_scatter_12": true,
	"zucrow_carbine": true,
	"cyberdeck_boilerbreaker": true,
}
const CANONICAL_GLB_OVERRIDES: Dictionary = {
	&"npc_professor_witt": "res://assets/models/npc_professor_witt.glb",
	&"npc_elena_vance": "res://assets/models/npc_elena_vance.glb",
	&"npc_torque_kowski": "res://assets/models/npc_torque_kowski.glb",
	&"npc_sable_dj": "res://assets/models/npc_sable_dj.glb",
	&"npc_bhee_ta": "res://assets/models/npc_bhee_ta.glb",
	&"npc_walc_scout": "res://assets/models/npc_walc_scout.glb",
	&"prop_bike_rack": "res://assets/models/prop_bike_rack.glb",
	&"prop_lamp_banner": "res://assets/models/prop_lamp_banner.glb",
	&"prop_campus_kiosk": "res://assets/models/prop_campus_kiosk.glb",
	&"prop_seating_wall": "res://assets/models/prop_seating_wall.glb",
	&"prop_hedge_cluster": "res://assets/models/prop_hedge_cluster.glb",
	&"prop_fire_hydrant": "res://assets/models/prop_fire_hydrant.glb",
	&"prop_utility_cabinet": "res://assets/models/prop_utility_cabinet.glb",
	&"prop_newspaper_box": "res://assets/models/prop_newspaper_box.glb",
}
const FOLIAGE_ASSET_IDS: Dictionary = {
	"prop_purdue_tree": true,
	"prop_oak_tree_lush": true,
	"prop_planter_bed": true,
	"prop_hedge_cluster": true,
}
const PBR_DETAIL_EXCLUDED_MATERIALS: Dictionary = {
	"Mat_cockpit_glass": true,
	"Mat_tinted_canopy": true,
	"Mat_lantern_glass": true,
	"Mat_cryo_frost": true,
	"Mat_oled_display": true,
	"Mat_holo_screen": true,
	"HoloScreen": true,
	"Mat_railgun_reticle_gold": true,
	"Mat_railgun_cap_gold": true,
	"Mat_masc_teeth_ivory": true,
	"Mat_masc_hair_dark": true,
	"Mat_foliage_outer": true,
	"Mat_foliage_inner": true,
	"Mat_foliage_autumn_gold": true,
	"Mat_lamp_banner": true,
	"Mat_kiosk_panel": true,
}
const PBR_DETAIL_DIR: String = "res://assets/textures/pbr_detail"
const FOLIAGE_TEX_DIR: String = "res://assets/textures/foliage"
const SHADER_FOLIAGE_CANOPY_PATH: String = "res://shaders/foliage_canopy.gdshader"
const MATERIAL_LIBRARY_PATH: String = "res://materials/MaterialLibrary.gd"

var _mesh_cache: Dictionary = {}  # StringName -> Mesh (primary <asset_id> and <asset_id>::<rel_path>)
var _glb_mesh_keys: Dictionary = {}  # StringName -> bool (tracks .glb-extracted entries in _mesh_cache)
var _visual_cache: Dictionary = {}  # StringName -> Dictionary (PackedScene/blueprint template entry)
var _glb_scene_cache: Dictionary = {}  # String (res://assets/models/...glb) -> PackedScene
var _pbr_tex_cache: Dictionary = {}  # String -> Texture2D (or null if pre-import/absent)
var _foliage_tex_cache: Dictionary = {}  # String -> Texture2D (or null if pre-import/absent)
var _foliage_shader_mat_tree: ShaderMaterial = null
var _foliage_shader_mat_shrub: ShaderMaterial = null
var _parked_sedan_clearcoat_mat: StandardMaterial3D = null
var _material_library_script: Script = null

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


func _glb_file_available(path: String) -> bool:
	return ResourceLoader.exists(path) or FileAccess.file_exists(path)


func resolve_glb_path(asset_id: StringName) -> String:
	if not is_valid_asset_id(asset_id):
		return ""
	if CANONICAL_GLB_OVERRIDES.has(asset_id):
		var override_path: String = String(CANONICAL_GLB_OVERRIDES[asset_id])
		if _glb_file_available(override_path):
			return override_path
		return override_path
	var id_str: String = String(asset_id)
	var primary: String = "%s/%s.glb" % [MODELS_ROOT_DIR, id_str]
	if _glb_file_available(primary):
		return primary
	for subdir: String in MODEL_SUBDIRS:
		var sub_path: String = "%s/%s/%s.glb" % [MODELS_ROOT_DIR, subdir, id_str]
		if _glb_file_available(sub_path):
			return sub_path
	return primary


func has_glb_override(asset_id: StringName) -> bool:
	return not _find_existing_glb_path(asset_id).is_empty()


func _find_existing_glb_path(asset_id: StringName) -> String:
	var resolved: String = resolve_glb_path(asset_id)
	if resolved.is_empty():
		return ""
	if _glb_file_available(resolved):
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
			if _glb_mesh_keys.has(asset_id):
				_glb_hits += 1
			else:
				_procedural_hits += 1
			return existing
	elif not valid_key and asset_id != &"":
		push_warning(
			"AssetRegistry: Rejected invalid mesh cache key '%s'; using uncached fallback_builder."
			% String(asset_id).c_escape()
		)

	# Try extracting primary Mesh from a drop-in .glb override before procedural fallback.
	if is_valid_asset_id(asset_id):
		var glb_path: String = _find_existing_glb_path(asset_id)
		if not glb_path.is_empty():
			var glb_inst: Node3D = _try_instantiate_glb(asset_id, glb_path)
			if glb_inst != null:
				if not _mesh_cache.has(asset_id):
					_index_meshes_from_hierarchy(asset_id, glb_inst)
				glb_inst.free()
				if _mesh_cache.has(asset_id):
					var glb_mesh: Mesh = _mesh_cache[asset_id] as Mesh
					if glb_mesh != null:
						_glb_mesh_keys[asset_id] = true
						_glb_hits += 1
						return glb_mesh

	_cache_misses += 1
	if fallback_builder.is_valid():
		_fallback_builds += 1
		var built: Variant = fallback_builder.call()
		if built is Mesh:
			var built_mesh: Mesh = built as Mesh
			if valid_key:
				_mesh_cache[asset_id] = built_mesh
				_glb_mesh_keys.erase(asset_id)
			return built_mesh
		if built is Node:
			(built as Node).free()
	return null


func get_glb_primary_mesh(asset_id: StringName) -> Mesh:
	if not is_valid_asset_id(asset_id):
		return null
	if _mesh_cache.has(asset_id) and _glb_mesh_keys.has(asset_id):
		var cached: Mesh = _mesh_cache[asset_id] as Mesh
		if cached != null:
			_cache_hits += 1
			_glb_hits += 1
			return cached
	var glb_path: String = _find_existing_glb_path(asset_id)
	if glb_path.is_empty():
		return null
	var glb_inst: Node3D = _try_instantiate_glb(asset_id, glb_path)
	if glb_inst == null:
		return null
	if not _mesh_cache.has(asset_id):
		_index_meshes_from_hierarchy(asset_id, glb_inst)
	glb_inst.free()
	if _mesh_cache.has(asset_id):
		var glb_mesh: Mesh = _mesh_cache[asset_id] as Mesh
		if glb_mesh != null:
			_glb_mesh_keys[asset_id] = true
			_glb_hits += 1
			return glb_mesh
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
	_glb_mesh_keys.erase(asset_id)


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
	_glb_mesh_keys.erase(asset_id)
	_erase_mesh_subkeys(String(asset_id))
	_visual_cache.erase(asset_id)
	if is_valid_asset_id(asset_id):
		if CANONICAL_GLB_OVERRIDES.has(asset_id):
			_glb_scene_cache.erase(String(CANONICAL_GLB_OVERRIDES[asset_id]))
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
		_glb_mesh_keys.erase(key_sn)


func clear_cache() -> void:
	_mesh_cache.clear()
	_glb_mesh_keys.clear()
	_visual_cache.clear()
	_glb_scene_cache.clear()
	_pbr_tex_cache.clear()
	_foliage_tex_cache.clear()
	_foliage_shader_mat_tree = null
	_foliage_shader_mat_shrub = null
	_parked_sedan_clearcoat_mat = null
	_material_library_script = null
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

func _load_glb_packed_scene(glb_path: String) -> PackedScene:
	# Path A: Post---import / exported .pck fast path via ResourceLoader.
	if ResourceLoader.exists(glb_path):
		var loaded: Resource = ResourceLoader.load(glb_path)
		if loaded is PackedScene:
			return loaded as PackedScene

	# Path B: Pre---import runtime fallback via GLTFDocument (works on disk and in .pck).
	if not FileAccess.file_exists(glb_path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(glb_path)
	if bytes.is_empty():
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_buffer(bytes, glb_path.get_base_dir(), state) != OK:
		return null
	var gen_node: Node = doc.generate_scene(state)
	if not (gen_node is Node3D):
		if gen_node != null:
			gen_node.free()
		return null
	# GLTFDocument.generate_scene() leaves descendant owner == null; set owners
	# before PackedScene.pack() so child nodes are preserved with zero orphan leaks.
	var saved_owners: Array = []
	_prepare_pack_owners(gen_node, gen_node, saved_owners)
	var packed := PackedScene.new()
	var pack_err: Error = packed.pack(gen_node)
	gen_node.free()
	if pack_err != OK or not packed.can_instantiate():
		return null
	return packed


func _normalize_glb_hierarchy(root: Node3D) -> void:
	_normalize_glb_node(root)


func _normalize_glb_node(node: Node) -> void:
	# 1. Unpack glTF `extras` across EVERY node and isolate mutable metadata per instance.
	if node.has_meta(&"extras"):
		var raw_extras: Variant = node.get_meta(&"extras")
		if raw_extras is Dictionary:
			var extras_copy: Dictionary = (raw_extras as Dictionary).duplicate(true)
			node.set_meta(&"extras", extras_copy)
			for k_var: Variant in extras_copy.keys():
				var k_str: String = String(k_var)
				if k_str.is_empty() or k_str == "extras":
					continue
				var val: Variant = extras_copy[k_var]
				if STRINGNAME_EXTRA_KEYS.has(k_str) and (val is String or val is StringName):
					val = StringName(String(val))
				elif val is Dictionary:
					val = (val as Dictionary).duplicate(true)
				elif val is Array:
					val = (val as Array).duplicate(true)
				node.set_meta(StringName(k_str), val)

	# 2. Auto-promote pure Node3D named `Socket_*` to Marker3D (never MeshInstance3D).
	var active_node: Node = node
	var parent: Node = node.get_parent()
	if (
		parent != null
		and node.get_class() == "Node3D"
		and String(node.name).begins_with("Socket_")
	):
		var old_3d: Node3D = node as Node3D
		var marker := Marker3D.new()
		marker.transform = old_3d.transform
		marker.visible = old_3d.visible
		for grp: StringName in old_3d.get_groups():
			if not String(grp).begins_with("_"):
				marker.add_to_group(grp)
		for meta_key: StringName in old_3d.get_meta_list():
			var mval: Variant = old_3d.get_meta(meta_key)
			if mval is Dictionary:
				marker.set_meta(meta_key, (mval as Dictionary).duplicate(true))
			elif mval is Array:
				marker.set_meta(meta_key, (mval as Array).duplicate(true))
			else:
				marker.set_meta(meta_key, mval)

		var orig_name: StringName = old_3d.name
		var orig_idx: int = old_3d.get_index()
		var orig_owner: Node = old_3d.owner
		var nested_children: Array[Node] = old_3d.get_children()
		for ch: Node in nested_children:
			old_3d.remove_child(ch)
			marker.add_child(ch)
		# Remove old_3d BEFORE setting marker.name and add_child to prevent Socket_*2 rename.
		parent.remove_child(old_3d)
		marker.name = orig_name
		parent.add_child(marker)
		parent.move_child(marker, orig_idx)
		if orig_owner != null and orig_owner != old_3d and is_instance_valid(orig_owner):
			marker.owner = orig_owner
		old_3d.free()
		active_node = marker

	# 3. Recurse over a child snapshot so in-place node replacement stays safe.
	var children_snapshot: Array[Node] = active_node.get_children()
	for child: Node in children_snapshot:
		_normalize_glb_node(child)


func _try_instantiate_glb(asset_id: StringName, glb_path: String) -> Node3D:
	var scene: PackedScene = null
	var from_cache: bool = _glb_scene_cache.has(glb_path)
	if from_cache:
		scene = _glb_scene_cache[glb_path] as PackedScene
	else:
		scene = _load_glb_packed_scene(glb_path)
		if scene == null:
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
	_normalize_glb_hierarchy(visual_root)
	_calibrate_glb_materials(asset_id, visual_root)
	if from_cache:
		_cache_hits += 1
	else:
		_cache_misses += 1
	if not from_cache or not _mesh_cache.has(asset_id):
		_index_meshes_from_hierarchy(asset_id, visual_root)
		if _mesh_cache.has(asset_id):
			_glb_mesh_keys[asset_id] = true
	return visual_root


func _calibrate_glb_materials(asset_id: StringName, root: Node3D) -> void:
	if root == null:
		return
	var id_str: String = String(asset_id)
	# Locked sub_orch_witt_npc guard — NEVER mutate photo-textured NPC materials.
	if id_str.begins_with("npc_"):
		return
	var is_foliage: bool = FOLIAGE_ASSET_IDS.has(id_str)
	var is_weapon: bool = WEAPON_ASSET_IDS.has(id_str)
	var is_vehicle: bool = id_str.begins_with("veh_")
	var is_coupler: bool = (asset_id == &"hero_resonance_coupler")
	var is_lamp: bool = (asset_id == &"prop_streetlamp" or asset_id == &"hero_purdue_archway")
	var is_enemy_boss: bool = (id_str.begins_with("boss_") or id_str.begins_with("enemy_"))
	_calibrate_glb_materials_recursive(
		root,
		id_str,
		is_foliage,
		is_weapon,
		is_vehicle,
		is_coupler,
		is_lamp,
		is_enemy_boss
	)


func _calibrate_glb_materials_recursive(
	node: Node,
	id_str: String,
	is_foliage: bool,
	is_weapon: bool,
	is_vehicle: bool,
	is_coupler: bool,
	is_lamp: bool,
	is_enemy_boss: bool
) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		var mesh_node_name: String = String(mi.name)
		if mi.material_override is StandardMaterial3D:
			_calibrate_single_glb_material(
				mi.material_override as StandardMaterial3D,
				id_str,
				is_weapon,
				is_vehicle,
				is_coupler,
				is_lamp,
				is_enemy_boss
			)
		if mi.mesh != null:
			var surf_count: int = mi.mesh.get_surface_count()
			for s: int in range(surf_count):
				if is_foliage and _calibrate_foliage_surface(mi, s, id_str):
					continue
				if id_str == "prop_parked_sedan" and _calibrate_parked_sedan_surface(mi, s, mi.mesh.surface_get_material(s)):
					continue
				if is_vehicle and mesh_node_name == "SteeringWheelMesh":
					if _upgrade_steering_wheel_leather_surface(mi, s):
						continue
				var ov_mat: Material = mi.get_surface_override_material(s)
				if ov_mat is StandardMaterial3D:
					_calibrate_single_glb_material(
						ov_mat as StandardMaterial3D,
						id_str,
						is_weapon,
						is_vehicle,
						is_coupler,
						is_lamp,
						is_enemy_boss
					)
				var surf_mat: Material = mi.mesh.surface_get_material(s)
				if surf_mat is StandardMaterial3D:
					_calibrate_single_glb_material(
						surf_mat as StandardMaterial3D,
						id_str,
						is_weapon,
						is_vehicle,
						is_coupler,
						is_lamp,
						is_enemy_boss
					)
	for child: Node in node.get_children():
		_calibrate_glb_materials_recursive(
			child,
			id_str,
			is_foliage,
			is_weapon,
			is_vehicle,
			is_coupler,
			is_lamp,
			is_enemy_boss
		)


func _get_material_library_script() -> Script:
	if _material_library_script != null:
		return _material_library_script
	if ResourceLoader.exists(MATERIAL_LIBRARY_PATH):
		var res: Resource = ResourceLoader.load(MATERIAL_LIBRARY_PATH)
		if res is Script:
			_material_library_script = res as Script
	return _material_library_script


func _load_texture_safe(path: String, cache: Dictionary) -> Texture2D:
	if cache.has(path):
		return cache[path] as Texture2D
	var tex: Texture2D = null
	if ResourceLoader.exists(path) and (OS.has_feature("standalone") or FileAccess.file_exists(path + ".import")):
		var loaded: Resource = ResourceLoader.load(path)
		if loaded is Texture2D:
			tex = loaded as Texture2D
	cache[path] = tex
	return tex


func _get_or_create_foliage_canopy_material(is_shrub: bool) -> ShaderMaterial:
	if is_shrub and _foliage_shader_mat_shrub != null:
		return _foliage_shader_mat_shrub
	if not is_shrub and _foliage_shader_mat_tree != null:
		return _foliage_shader_mat_tree

	var ml: Script = _get_material_library_script()
	if ml != null and ml.has_method(&"get_foliage_canopy"):
		var mat_var: Variant = ml.call(&"get_foliage_canopy", is_shrub)
		if mat_var is ShaderMaterial:
			# Shallow-duplicate so MaterialLibrary's shared canopy material stays unmutated while
			# keeping wet foliage roughness >= 0.50 (0% 96-step Hi-Z SSR across canopies at 0 MB VRAM).
			var fmat: ShaderMaterial = (mat_var as ShaderMaterial).duplicate(false) as ShaderMaterial
			fmat.set_shader_parameter(&"dry_roughness_scale", 1.38)
			fmat.set_shader_parameter(&"wet_roughness_min", 0.58)
			fmat.set_meta(&"m_aaa_foliage_bound", true)
			if is_shrub:
				_foliage_shader_mat_shrub = fmat
			else:
				_foliage_shader_mat_tree = fmat
			return fmat

	if not ResourceLoader.exists(SHADER_FOLIAGE_CANOPY_PATH):
		return null
	var leaf_alb: Texture2D = _load_texture_safe(FOLIAGE_TEX_DIR + "/oak_leaf_atlas_albedo.png", _foliage_tex_cache)
	if leaf_alb == null:
		return null
	var sh_res: Resource = ResourceLoader.load(SHADER_FOLIAGE_CANOPY_PATH)
	if not (sh_res is Shader):
		return null
	var fallback_mat := ShaderMaterial.new()
	fallback_mat.shader = sh_res as Shader
	fallback_mat.set_shader_parameter(&"leaf_albedo_tex", leaf_alb)
	var leaf_norm: Texture2D = _load_texture_safe(FOLIAGE_TEX_DIR + "/oak_leaf_atlas_normal.png", _foliage_tex_cache)
	if leaf_norm != null:
		fallback_mat.set_shader_parameter(&"leaf_normal_tex", leaf_norm)
	var leaf_rough: Texture2D = _load_texture_safe(FOLIAGE_TEX_DIR + "/oak_leaf_atlas_roughness.png", _foliage_tex_cache)
	if leaf_rough != null:
		fallback_mat.set_shader_parameter(&"leaf_roughness_tex", leaf_rough)
	fallback_mat.set_shader_parameter(&"dry_roughness_scale", 1.38)
	fallback_mat.set_shader_parameter(&"wet_roughness_min", 0.58)
	if is_shrub:
		fallback_mat.set_shader_parameter(&"wind_strength", 0.010)
		fallback_mat.set_shader_parameter(&"sway_height_start", 0.50)
		fallback_mat.set_shader_parameter(&"sway_height_end", 1.25)
		fallback_mat.set_shader_parameter(&"alpha_scissor", 0.44)
	fallback_mat.set_meta(&"m_aaa_foliage_bound", true)
	if is_shrub:
		_foliage_shader_mat_shrub = fallback_mat
	else:
		_foliage_shader_mat_tree = fallback_mat
	return fallback_mat


func _calibrate_foliage_surface(mi: MeshInstance3D, surface_idx: int, id_str: String) -> bool:
	var surf_mat: Material = mi.mesh.surface_get_material(surface_idx)
	if surf_mat is ShaderMaterial and surf_mat.has_meta(&"m_aaa_foliage_bound"):
		return true
	if not (surf_mat is StandardMaterial3D):
		return false
	var sm: StandardMaterial3D = surf_mat as StandardMaterial3D
	if sm.resource_name.begins_with("Mat_witt_") or sm.albedo_texture != null:
		sm.set_meta(&"m_lighting_calibrated", true)
		return true

	var rname: String = sm.resource_name
	if rname == "Mat_foliage_outer":
		var is_shrub: bool = (id_str == "prop_planter_bed" or id_str == "prop_hedge_cluster")
		var foliage_mat: ShaderMaterial = _get_or_create_foliage_canopy_material(is_shrub)
		if foliage_mat != null:
			# Bind directly on Mesh surface (NOT surface_override) so get_mesh() & MultiMesh retain it after glb_inst.free().
			mi.mesh.surface_set_material(surface_idx, foliage_mat)
			return true
		return false

	if rname == "Mat_foliage_inner":
		if not sm.has_meta(&"m_lighting_calibrated"):
			sm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			sm.cull_mode = BaseMaterial3D.CULL_BACK
			sm.albedo_color = Color(0.085, 0.145, 0.095, 1.0)
			sm.roughness = 0.82
			sm.metallic_specular = 0.25
			sm.vertex_color_use_as_albedo = true
			sm.vertex_color_is_srgb = false
			var inner_norm: Texture2D = _load_texture_safe(
				FOLIAGE_TEX_DIR + "/oak_leaf_atlas_normal.png",
				_foliage_tex_cache
			)
			if inner_norm != null:
				sm.uv1_triplanar = true
				sm.uv1_world_triplanar = false
				sm.uv1_triplanar_sharpness = 4.0
				sm.uv1_scale = Vector3(1.8, 1.8, 1.8)
				sm.normal_enabled = true
				sm.normal_texture = inner_norm
				sm.normal_scale = 0.55
			sm.set_meta(&"m_lighting_calibrated", true)
		return true

	if rname == "Mat_bark_wood":
		if not sm.has_meta(&"m_lighting_calibrated"):
			var bark_alb: Texture2D = _load_texture_safe(FOLIAGE_TEX_DIR + "/oak_bark_albedo.png", _foliage_tex_cache)
			var bark_norm: Texture2D = _load_texture_safe(FOLIAGE_TEX_DIR + "/oak_bark_normal.png", _foliage_tex_cache)
			var bark_rough: Texture2D = _load_texture_safe(FOLIAGE_TEX_DIR + "/oak_bark_roughness.png", _foliage_tex_cache)
			if bark_alb != null or bark_norm != null or bark_rough != null:
				sm.uv1_triplanar = true
				sm.uv1_world_triplanar = false
				sm.uv1_triplanar_sharpness = 4.0
				sm.uv1_scale = Vector3(1.6, 1.6, 1.6)
				if bark_alb != null:
					sm.albedo_texture = bark_alb
					sm.albedo_color = Color(0.95, 0.92, 0.88, 1.0)
				if bark_norm != null:
					sm.normal_enabled = true
					sm.normal_texture = bark_norm
					sm.normal_scale = 0.85
				if bark_rough != null:
					sm.roughness_texture = bark_rough
					sm.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
					sm.roughness = 0.92
			sm.set_meta(&"m_lighting_calibrated", true)
		return true

	return false


func _get_or_create_parked_sedan_clearcoat_material() -> StandardMaterial3D:
	if _parked_sedan_clearcoat_mat != null:
		return _parked_sedan_clearcoat_mat
	var coat_mat := StandardMaterial3D.new()
	coat_mat.resource_name = "Mat_parked_car_body"
	coat_mat.albedo_color = Color(0.92, 0.92, 0.92, 1.0)
	coat_mat.metallic = 0.60
	coat_mat.roughness = 0.22
	coat_mat.metallic_specular = 0.65
	coat_mat.clearcoat_enabled = true
	coat_mat.clearcoat = 0.90
	coat_mat.clearcoat_roughness = 0.055
	coat_mat.vertex_color_use_as_albedo = true
	coat_mat.vertex_color_is_srgb = false
	coat_mat.cull_mode = BaseMaterial3D.CULL_BACK
	coat_mat.set_meta(&"m_density_sedan_clearcoat", true)
	coat_mat.set_meta(&"m_lighting_calibrated", true)
	_parked_sedan_clearcoat_mat = coat_mat
	return coat_mat


func _calibrate_parked_sedan_surface(mi: MeshInstance3D, surface_idx: int, sm: Material) -> bool:
	if mi == null or mi.mesh == null:
		return false
	if sm != null and sm.has_meta(&"m_density_sedan_clearcoat"):
		return true
	var rname: String = sm.resource_name if sm != null else ""
	if sm is StandardMaterial3D:
		var std_check: StandardMaterial3D = sm as StandardMaterial3D
		if rname.begins_with("Mat_witt_") or std_check.albedo_texture != null:
			std_check.set_meta(&"m_lighting_calibrated", true)
			return true
	if rname == "Mat_parked_car_body" or (surface_idx == 0 and rname != "Mat_sedan_trim_glass"):
		if sm is ShaderMaterial:
			return true
		var clearcoat_mat: StandardMaterial3D = _get_or_create_parked_sedan_clearcoat_material()
		if clearcoat_mat != null:
			# Bind directly on Mesh surface (NOT surface_override) so get_mesh() & MultiMesh retain it after glb_inst.free().
			mi.mesh.surface_set_material(surface_idx, clearcoat_mat)
			if mi.get_surface_override_material(surface_idx) != null:
				mi.set_surface_override_material(surface_idx, null)
			return true
		return false
	if rname == "Mat_sedan_trim_glass" or surface_idx == 1:
		var ov_trim: Material = mi.get_surface_override_material(surface_idx)
		if ov_trim is BaseMaterial3D:
			(ov_trim as BaseMaterial3D).vertex_color_use_as_albedo = false
		if sm is BaseMaterial3D:
			var trim_mat: BaseMaterial3D = sm as BaseMaterial3D
			# Prevent MultiMesh.use_colors=true from tinting dark glass, bumpers, and rubber tires.
			trim_mat.vertex_color_use_as_albedo = false
			trim_mat.set_meta(&"m_lighting_calibrated", true)
			return true
	return false


func _upgrade_steering_wheel_leather_surface(mi: MeshInstance3D, surface_idx: int) -> bool:
	var surf_mat: Material = mi.mesh.surface_get_material(surface_idx)
	if not (surf_mat is StandardMaterial3D):
		return false
	var sm: StandardMaterial3D = surf_mat as StandardMaterial3D
	if sm.has_meta(&"m_aaa_steering_leather"):
		return true
	if sm.resource_name != "Mat_rubber_tire":
		return false
	if sm.albedo_texture != null and not sm.has_meta(&"m_lighting_calibrated"):
		return false
	var leather_mat := StandardMaterial3D.new()
	leather_mat.resource_name = "Mat_stitched_leather"
	leather_mat.albedo_color = Color(0.090, 0.085, 0.080, sm.albedo_color.a)
	leather_mat.metallic = 0.04
	leather_mat.roughness = 0.68
	leather_mat.cull_mode = sm.cull_mode
	leather_mat.vertex_color_use_as_albedo = sm.vertex_color_use_as_albedo
	leather_mat.vertex_color_is_srgb = sm.vertex_color_is_srgb
	_bind_triplanar_pbr_family(
		leather_mat,
		PBR_DETAIL_DIR,
		"stitched_leather",
		_pbr_tex_cache,
		6.0,
		0.75,
		0.90,
		true
	)
	leather_mat.set_meta(&"m_lighting_calibrated", true)
	leather_mat.set_meta(&"m_aaa_steering_leather", true)
	mi.mesh.surface_set_material(surface_idx, leather_mat)
	return true


func _bind_triplanar_pbr_family(
	mat: StandardMaterial3D,
	tex_dir: String,
	family: String,
	cache: Dictionary,
	uv_scale: float,
	normal_scale: float,
	tex_mean_rough: float,
	apply_albedo: bool = true
) -> void:
	var alb_tex: Texture2D = _load_texture_safe("%s/%s_albedo.png" % [tex_dir, family], cache) if apply_albedo else null
	var norm_tex: Texture2D = _load_texture_safe("%s/%s_normal.png" % [tex_dir, family], cache)
	var rough_tex: Texture2D = _load_texture_safe("%s/%s_roughness.png" % [tex_dir, family], cache)
	if alb_tex == null and norm_tex == null and rough_tex == null:
		return
	var calibrated_rough: float = mat.roughness
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = false
	mat.uv1_triplanar_sharpness = 4.0
	mat.uv1_scale = Vector3(uv_scale, uv_scale, uv_scale)
	if apply_albedo and alb_tex != null:
		mat.albedo_texture = alb_tex
	if norm_tex != null:
		mat.normal_enabled = true
		mat.normal_texture = norm_tex
		mat.normal_scale = normal_scale
	if rough_tex != null:
		mat.roughness_texture = rough_tex
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
		mat.roughness = clampf(calibrated_rough / maxf(tex_mean_rough, 0.25), 0.06, 1.0)


func _apply_pbr_detail_maps(
	mat: StandardMaterial3D,
	is_weapon: bool,
	is_vehicle: bool,
	is_enemy_boss: bool
) -> void:
	if mat == null or mat.albedo_texture != null:
		return
	if mat.emission_enabled or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return
	if mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		return
	var mat_name: String = mat.resource_name
	if (
		PBR_DETAIL_EXCLUDED_MATERIALS.has(mat_name)
		or mat_name.begins_with("Mat_emissive_")
		or mat_name.begins_with("Mat_siren_")
		or mat_name.begins_with("Mat_tail_")
		or mat_name.begins_with("Mat_headlight_")
		or mat_name.begins_with("Mat_boost_")
		or mat_name.begins_with("Mat_reactor_")
		or mat_name.begins_with("Mat_witt_")
	):
		return

	match mat_name:
		"Mat_gunmetal", "Mat_rail_copper_steel", "Mat_matte_armor", "Mat_cast_iron", "Mat_scorched_iron", "Mat_obsidian_carbon":
			var uv_g: float = 7.5 if is_weapon else (3.2 if is_vehicle else 2.4)
			var ns_g: float = 0.55 if is_weapon else (0.45 if is_vehicle else (0.52 if is_enemy_boss else 0.50))
			_bind_triplanar_pbr_family(mat, PBR_DETAIL_DIR, "brushed_gunmetal", _pbr_tex_cache, uv_g, ns_g, 0.86, true)
		"Mat_spin_orange", "Mat_pupd_white", "Mat_cryo_tank_cyan", "Mat_pcb_teal", "Mat_turf_green":
			var uv_c: float = 7.5 if is_weapon else (2.6 if is_enemy_boss else 2.4)
			var ns_c: float = 0.36 if is_weapon else (0.34 if is_enemy_boss else 0.28)
			_bind_triplanar_pbr_family(mat, PBR_DETAIL_DIR, "brushed_gunmetal", _pbr_tex_cache, uv_c, ns_c, 0.86, true)
		"Mat_masc_resin_skin":
			# Subtle battle-scuffed fiberglass satin grain without darkening Pete's iconic resin skin tone.
			_bind_triplanar_pbr_family(mat, PBR_DETAIL_DIR, "brushed_gunmetal", _pbr_tex_cache, 4.0, 0.14, 0.86, false)
		"Mat_polished_brass", "Mat_brass_ornate":
			# Sleek machined brushed antique brass — linear fine brushed grain, zero Voronoi cellular scales.
			var uv_pb: float = 10.0 if is_weapon else (8.0 if is_vehicle else 6.0)
			var ns_pb: float = 0.20 if is_weapon else (0.22 if is_vehicle else 0.20)
			_bind_triplanar_pbr_family(mat, PBR_DETAIL_DIR, "brushed_gunmetal", _pbr_tex_cache, uv_pb, ns_pb, 0.86, true)
		"Mat_bronze_aged", "Mat_copper_coil", "Mat_weathered_copper":
			var uv_b: float = 14.0 if is_weapon else (13.0 if is_vehicle else 6.5)
			var ns_b: float = 0.18 if is_weapon else (0.17 if is_vehicle else 0.20)
			_bind_triplanar_pbr_family(mat, PBR_DETAIL_DIR, "hammered_brass", _pbr_tex_cache, uv_b, ns_b, 0.88, true)
		"Mat_stitched_leather":
			var uv_l: float = 6.0 if is_vehicle else 5.5
			var ns_l: float = 0.75 if is_vehicle else 0.70
			_bind_triplanar_pbr_family(mat, PBR_DETAIL_DIR, "stitched_leather", _pbr_tex_cache, uv_l, ns_l, 0.90, true)
		"Mat_kapton_amber":
			_bind_triplanar_pbr_family(mat, PBR_DETAIL_DIR, "stitched_leather", _pbr_tex_cache, 9.0, 0.32, 0.90, true)
		"Mat_old_gold", "Mat_brushed_titanium", "Mat_steel_chrome", "Mat_hardhat_gold", "Mat_hydraulic_yellow":
			var uv_t: float = 6.5 if is_weapon else (1.7 if is_enemy_boss else 2.2)
			var ns_t: float = 0.42 if is_weapon else (0.65 if is_enemy_boss else 0.45)
			_bind_triplanar_pbr_family(mat, PBR_DETAIL_DIR, "battle_titanium", _pbr_tex_cache, uv_t, ns_t, 0.85, true)
		"Mat_rubber_tire":
			var uv_r: float = 12.0 if is_weapon else 3.2
			var ns_r: float = 0.78 if is_weapon else 0.55
			_bind_triplanar_pbr_family(mat, PBR_DETAIL_DIR, "matte_rubber", _pbr_tex_cache, uv_r, ns_r, 0.92, true)
		"Mat_bark_wood":
			_bind_triplanar_pbr_family(mat, FOLIAGE_TEX_DIR, "oak_bark", _foliage_tex_cache, 1.8, 0.80, 0.76, true)
		"Mat_fire_hydrant", "Mat_newspaper_box":
			# Preserve base painted albedo tint while adding wet brushed-metal micro-normal/roughness.
			_bind_triplanar_pbr_family(mat, PBR_DETAIL_DIR, "brushed_gunmetal", _pbr_tex_cache, 3.0, 0.34, 0.86, false)
		_:
			if (
				mat_name == "Mat_concrete"
				or mat_name.begins_with("Mat_limestone")
				or mat_name.begins_with("Mat_campus_brick")
			):
				_bind_triplanar_pbr_family(mat, PBR_DETAIL_DIR, "matte_rubber", _pbr_tex_cache, 1.6, 0.24, 0.92, false)


func _calibrate_single_glb_material(
	mat: StandardMaterial3D,
	id_str: String,
	is_weapon: bool,
	is_vehicle: bool,
	is_coupler: bool,
	is_lamp: bool,
	is_enemy_boss: bool
) -> void:
	if mat == null or mat.has_meta(&"m_lighting_calibrated"):
		return
	# Locked sub_orch_witt_npc guard — NEVER overwrite photo-projected or pre-textured materials.
	if mat.resource_name.begins_with("Mat_witt_") or mat.albedo_texture != null:
		mat.set_meta(&"m_lighting_calibrated", true)
		return

	var mat_name: String = mat.resource_name
	var emissive_handled: bool = true

	match mat_name:
		"Mat_emissive_headlight":
			if id_str == "veh_pupd_interceptor" or id_str == "veh_spin_scooter":
				mat.emission_energy_multiplier = 2.65
				mat.emission = Color(0.92, 0.96, 1.00, 1.0)
			else:
				mat.emission_energy_multiplier = 2.60
				mat.emission = Color(1.00, 0.89, 0.68, 1.0)
		"Mat_emissive_gold_bright":
			if is_lamp:
				mat.emission_energy_multiplier = 2.20
				mat.emission = Color(1.00, 0.78, 0.42, 1.0)
			elif is_coupler:
				mat.emission_energy_multiplier = 1.65
				mat.emission = Color(1.00, 0.76, 0.32, 1.0)
			elif is_vehicle:
				mat.emission_energy_multiplier = 1.25
				mat.emission = Color(0.96, 0.74, 0.30, 1.0)
			elif is_enemy_boss:
				mat.emission_energy_multiplier = 1.90
			else:
				mat.emission_energy_multiplier = 1.75
		"Mat_railgun_cap_gold":
			mat.emission_energy_multiplier = 1.20
			mat.emission = Color(0.98, 0.75, 0.28, 1.0)
		"Mat_railgun_reticle_gold":
			mat.emission_energy_multiplier = 1.15
		"Mat_emissive_amber":
			if is_vehicle:
				mat.emission_energy_multiplier = 1.10
				mat.emission = Color(0.96, 0.58, 0.22, 1.0)
			elif is_weapon:
				mat.emission_energy_multiplier = 1.25
			elif is_coupler:
				mat.emission_energy_multiplier = 1.35
			elif is_enemy_boss:
				mat.emission_energy_multiplier = 1.45
			else:
				mat.emission_energy_multiplier = 1.30
		"Mat_emissive_cyan":
			if is_vehicle:
				mat.emission_energy_multiplier = 1.05
				mat.emission = Color(0.28, 0.80, 0.90, 1.0)
			elif is_weapon:
				mat.emission_energy_multiplier = 1.20
				mat.emission = Color(0.26, 0.84, 0.96, 1.0)
			elif is_enemy_boss:
				mat.emission_energy_multiplier = 1.60
			else:
				mat.emission_energy_multiplier = 1.35
		"Mat_emissive_crimson":
			if is_vehicle:
				mat.emission_energy_multiplier = 1.15
				mat.emission = Color(0.94, 0.20, 0.22, 1.0)
			elif is_lamp:
				mat.emission_energy_multiplier = 1.40
			elif is_enemy_boss:
				mat.emission_energy_multiplier = 1.95
			else:
				mat.emission_energy_multiplier = 1.85
		"Mat_emissive_gold":
			if is_vehicle:
				mat.emission_energy_multiplier = 1.15
				mat.emission = Color(0.96, 0.74, 0.30, 1.0)
			elif is_enemy_boss:
				mat.emission_energy_multiplier = 1.55
			else:
				mat.emission_energy_multiplier = 1.40
		"Mat_emissive_blue":
			mat.emission_energy_multiplier = 1.15 if is_vehicle else 1.95
		"Mat_emissive_orange_hot":
			mat.emission_energy_multiplier = 1.80
		"Mat_emissive_plasma_blue":
			mat.emission_energy_multiplier = 1.35
		"Mat_emissive_white_led":
			mat.emission_energy_multiplier = 1.85
		"Mat_oled_display":
			mat.emission_energy_multiplier = 1.15
		"HoloScreen", "Mat_holo_screen":
			mat.emission_energy_multiplier = 1.05 if is_weapon else 0.95
		"Mat_lantern_glass":
			mat.emission_energy_multiplier = 0.95
			mat.emission = Color(1.00, 0.76, 0.44, 1.0)
			if is_lamp:
				mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
				mat.albedo_color.a = 1.0
		"Mat_cryo_frost":
			mat.emission_energy_multiplier = 0.55
		"Mat_kiosk_panel":
			# Preserve warm muted backlit campus kiosk map/notices (<= 0.85, zero neon!).
			if mat.emission_enabled:
				mat.emission_energy_multiplier = clampf(mat.emission_energy_multiplier, 0.0, 0.85)
		_:
			emissive_handled = false

	if not emissive_handled and mat.emission_enabled and mat.emission_energy_multiplier > 1.5:
		var raw_e: float = mat.emission_energy_multiplier
		mat.emission_energy_multiplier = clampf(0.85 + 0.45 * sqrt(maxf(0.0, raw_e - 1.0)), 0.85, 2.20)

	var alpha: float = mat.albedo_color.a
	match mat_name:
		"Mat_obsidian_carbon":
			if is_weapon or is_vehicle:
				mat.albedo_color = Color(0.160, 0.174, 0.204, alpha)
			else:
				mat.albedo_color = Color(0.145, 0.158, 0.185, alpha)
			mat.metallic = minf(mat.metallic, 0.44)
			mat.roughness = clampf(mat.roughness, 0.34, 0.46)
			mat.clearcoat = minf(mat.clearcoat, 0.25)
		"Mat_matte_armor":
			mat.albedo_color = Color(0.195, 0.210, 0.238, alpha)
			mat.metallic = minf(mat.metallic, 0.28)
			mat.roughness = clampf(mat.roughness, 0.44, 0.56)
		"Mat_cast_iron":
			mat.albedo_color = Color(0.220, 0.236, 0.264, alpha)
			mat.metallic = minf(mat.metallic, 0.78)
			if id_str.begins_with("prop_"):
				mat.roughness = clampf(maxf(mat.roughness, 0.58), 0.58, 0.66)
			else:
				mat.roughness = clampf(mat.roughness, 0.38, 0.48)
		"Mat_gunmetal":
			mat.albedo_color = Color(0.275, 0.296, 0.332, alpha)
			mat.metallic = minf(mat.metallic, 0.80)
			mat.roughness = clampf(mat.roughness, 0.34, 0.42)
		"Mat_brushed_titanium":
			mat.albedo_color = Color(0.325, 0.354, 0.402, alpha)
			mat.metallic = minf(mat.metallic, 0.84)
			mat.roughness = clampf(mat.roughness, 0.28, 0.36)
		"Mat_scorched_iron":
			mat.albedo_color = Color(0.240, 0.195, 0.185, alpha)
			mat.metallic = minf(mat.metallic, 0.80)
			mat.roughness = maxf(mat.roughness, 0.38)
		"Mat_rubber_tire":
			mat.albedo_color = Color(0.145, 0.152, 0.165, alpha)
			mat.metallic = 0.0
			mat.roughness = 0.82
		"Mat_stitched_leather":
			mat.albedo_color = Color(0.090, 0.085, 0.080, alpha)
			mat.metallic = minf(mat.metallic, 0.04)
			mat.roughness = clampf(mat.roughness, 0.64, 0.74)
		"Mat_polished_brass", "Mat_brass_ornate":
			# Hand-burnished antique Purdue Old Gold bronze-brass (no lacquer clearcoat dual-lobe overdraw in VP05)
			mat.albedo_color = Color(0.62, 0.53, 0.37, alpha)
			mat.metallic = minf(mat.metallic, 0.86)
			mat.roughness = clampf(maxf(mat.roughness, 0.32), 0.32, 0.44)
			mat.clearcoat_enabled = false
			mat.clearcoat = 0.0

	if is_lamp and mat.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		mat.albedo_color.a = 1.0

	_apply_pbr_detail_maps(mat, is_weapon, is_vehicle, is_enemy_boss)
	mat.set_meta(&"m_lighting_calibrated", true)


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


func _script_has_static_method(script_res: Script, method_name: StringName) -> bool:
	if script_res == null:
		return false
	var target: String = String(method_name)
	for info: Dictionary in script_res.get_script_method_list():
		if str(info.get("name", "")) == target:
			return true
	return false


func _exit_tree() -> void:
	_mesh_cache.clear()
	_glb_mesh_keys.clear()
	_visual_cache.clear()
	_glb_scene_cache.clear()
	_pbr_tex_cache.clear()
	_foliage_tex_cache.clear()
	_foliage_shader_mat_tree = null
	_foliage_shader_mat_shrub = null
	_parked_sedan_clearcoat_mat = null
	_material_library_script = null
	for cache_spec: Array in [
		["res://materials/MaterialLibrary.gd", &"clear_cache"],
		["res://procgen/PropBuilder.gd", &"clear_cache"],
		["res://procgen/LandmarkBuilders.gd", &"clear_cache"],
		["res://procgen/HovdeHallBuilder.gd", &"clear_mesh_cache"],
		["res://procgen/WalcBuilder.gd", &"clear_mesh_cache"],
		["res://procgen/RobotMeshBuilder.gd", &"clear_mesh_cache"],
		["res://procgen/VehicleMeshBuilder.gd", &"clear_cache"],
		["res://procgen/CampusLayoutGenerator.gd", &"clear_cache"],
		["res://procgen/CampusInfillBuilder.gd", &"clear_cache"],
		["res://procgen/PropDensityPopulator.gd", &"clear_cache"],
		["res://world/TrafficManager.gd", &"clear_cache"],
		["res://world/PedestrianCrowdManager.gd", &"clear_cache"],
		["res://ui/UIThemeFactory.gd", &"clear_cache"],
		["res://audio/SFXPatches.gd", &"clear_cache"],
		["res://entities/interactables/DestructibleProp.gd", &"clear_cache"],
		["res://entities/interactables/HackableTerminal.gd", &"clear_cache"],
		["res://entities/interactables/CircuitWorkbench.gd", &"clear_cache"],
		["res://missions/StuntJumpManager.gd", &"clear_cache"],
		["res://missions/TargetGalleryMinigame.gd", &"clear_cache"],
	]:
		var spath: String = str(cache_spec[0])
		var mname: StringName = cache_spec[1] as StringName
		if ResourceLoader.has_cached(spath):
			var sres: Resource = ResourceLoader.load(spath)
			if sres is Script and _script_has_static_method(sres as Script, mname):
				(sres as Script).call(mname)
			elif sres != null and sres.has_method(mname):
				sres.call(mname)


func _make_empty_fallback(asset_id: StringName) -> Node3D:
	var fallback := Node3D.new()
	fallback.name = String(asset_id) if asset_id != &"" else "FallbackVisual"
	return fallback
