class_name PurdueInteriorBuilder
extends RefCounted
## Unified Campus Interior Registry & Dynamic Parallel-Safe Builder (Milestone M4B).
## Dynamically resolves all 8 Purdue campus interior scripts at runtime via
## `ResourceLoader.exists()` + `ResourceLoader.load()` (zero compile-time sibling preloads)
## with deterministic `InteriorKit` fallback shells, canonical metadata/portal normalization,
## strict Tier 0/1/2 light & reflection-probe enforcement, and static cache teardown.

const InteriorKitScript = preload("res://procgen/InteriorKit.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")

const CANONICAL_BUILDING_ORDER: Array[StringName] = [
	&"bhee",
	&"msee_knoy",
	&"walc",
	&"lawson",
	&"hovde",
	&"elliott",
	&"pmu",
	&"bell_tower_anvil",
]

const BUILDING_SPECS: Dictionary = {
	&"bhee": {
		"building_id": &"bhee",
		"script_path": "res://procgen/interiors/InteriorBHEE.gd",
		"canonical_world_pos": Vector3(145.0, 0.0, -155.0),
		"canonical_yaw_deg": 0.0,
		"display_name": "BHEE · Max W & Maileen Brown Family Hall",
		"has_basement": true,
		"interior_bounds_local": AABB(Vector3(-32.0, -6.0, -24.0), Vector3(64.0, 18.0, 48.0)),
		"portals": [
			{
				"portal_id": &"Portal_Main",
				"local_pos": Vector3(0.0, 0.0, 20.0),
				"local_normal": Vector3(0.0, 0.0, 1.0),
				"width": 3.2,
				"height": 3.2,
			},
		],
		"aliases": ["bhee_ee", "bhee_faraday", "interior_bhee", "ee"],
	},
	&"msee_knoy": {
		"building_id": &"msee_knoy",
		"script_path": "res://procgen/interiors/InteriorMSEEKnoy.gd",
		"canonical_world_pos": Vector3(225.0, 0.0, -140.0),
		"canonical_yaw_deg": 0.0,
		"display_name": "MSEE · Knoy · BIDC Innovation Wing",
		"has_basement": false,
		"interior_bounds_local": AABB(Vector3(-36.0, -1.0, -26.0), Vector3(72.0, 16.0, 52.0)),
		"portals": [
			{
				"portal_id": &"Portal_Main",
				"local_pos": Vector3(-18.0, 0.0, 22.0),
				"local_normal": Vector3(0.0, 0.0, 1.0),
				"width": 3.2,
				"height": 3.2,
			},
		],
		"aliases": ["msee", "knoy", "bidc", "msee_knoy_bidc", "interior_msee_knoy"],
	},
	&"walc": {
		"building_id": &"walc",
		"script_path": "res://procgen/interiors/InteriorWALC.gd",
		"canonical_world_pos": Vector3(105.0, 0.0, 55.0),
		"canonical_yaw_deg": 0.0,
		"display_name": "WALC · Wilmeth Active Learning Center",
		"has_basement": true,
		"interior_bounds_local": AABB(Vector3(-34.0, -6.0, -26.0), Vector3(68.0, 20.0, 52.0)),
		"portals": [
			{
				"portal_id": &"Portal_Main",
				"local_pos": Vector3(-28.0, 0.0, 0.0),
				"local_normal": Vector3(-1.0, 0.0, 0.0),
				"width": 3.4,
				"height": 3.4,
			},
		],
		"aliases": ["wilmeth", "interior_walc"],
	},
	&"lawson": {
		"building_id": &"lawson",
		"script_path": "res://procgen/interiors/InteriorLawson.gd",
		"canonical_world_pos": Vector3(-245.0, 0.0, -45.0),
		"canonical_yaw_deg": 0.0,
		"display_name": "Lawson · Computer Science Commons",
		"has_basement": true,
		"interior_bounds_local": AABB(Vector3(-28.0, -6.0, -32.0), Vector3(56.0, 16.0, 64.0)),
		"portals": [
			{
				"portal_id": &"Portal_Main",
				"local_pos": Vector3(22.0, 0.0, 0.0),
				"local_normal": Vector3(1.0, 0.0, 0.0),
				"width": 3.2,
				"height": 3.2,
			},
		],
		"aliases": ["lwsn", "lawson_cs", "interior_lawson"],
	},
	&"hovde": {
		"building_id": &"hovde",
		"script_path": "res://procgen/interiors/InteriorHovde.gd",
		"canonical_world_pos": Vector3(-25.0, 0.0, -135.0),
		"canonical_yaw_deg": 0.0,
		"display_name": "Hovde Hall · Executive Rotunda",
		"has_basement": false,
		"interior_bounds_local": AABB(Vector3(-28.0, -1.0, -20.0), Vector3(56.0, 16.0, 40.0)),
		"portals": [
			{
				"portal_id": &"Portal_Main",
				"local_pos": Vector3(0.0, 0.0, 18.0),
				"local_normal": Vector3(0.0, 0.0, 1.0),
				"width": 3.2,
				"height": 3.2,
			},
		],
		"aliases": ["hovde_hall", "interior_hovde"],
	},
	&"elliott": {
		"building_id": &"elliott",
		"script_path": "res://procgen/interiors/InteriorElliott.gd",
		"canonical_world_pos": Vector3(-135.0, 0.0, -55.0),
		"canonical_yaw_deg": 0.0,
		"display_name": "Elliott Hall of Music · Grand Foyer & Auditorium",
		"has_basement": false,
		"interior_bounds_local": AABB(Vector3(-36.0, -2.0, -34.0), Vector3(72.0, 20.0, 68.0)),
		"portals": [
			{
				"portal_id": &"Portal_Main",
				"local_pos": Vector3(30.0, 0.0, 0.0),
				"local_normal": Vector3(1.0, 0.0, 0.0),
				"width": 3.6,
				"height": 3.4,
			},
		],
		"aliases": ["elliott_hall", "elliott_hall_of_music", "interior_elliott"],
	},
	&"pmu": {
		"building_id": &"pmu",
		"script_path": "res://procgen/interiors/InteriorPMU.gd",
		"canonical_world_pos": Vector3(205.0, 0.0, 235.0),
		"canonical_yaw_deg": 0.0,
		"display_name": "Purdue Memorial Union · Great Hall & Union Rack & Roll",
		"has_basement": true,
		"interior_bounds_local": AABB(Vector3(-42.0, -6.5, -26.0), Vector3(84.0, 18.0, 52.0)),
		"portals": [
			{
				"portal_id": &"Portal_Main",
				"local_pos": Vector3(0.0, 0.0, -22.0),
				"local_normal": Vector3(0.0, 0.0, -1.0),
				"width": 3.4,
				"height": 3.4,
			},
		],
		"aliases": ["purdue_memorial_union", "pmu_stewart", "union", "interior_pmu"],
	},
	&"bell_tower_anvil": {
		"building_id": &"bell_tower_anvil",
		"script_path": "res://procgen/interiors/InteriorBellTowerAnvil.gd",
		"canonical_world_pos": Vector3(0.0, 0.0, 0.0),
		"canonical_yaw_deg": 0.0,
		"display_name": "Bell Tower · Anvil-X Singularity Cryo-Cavern",
		"has_basement": true,
		"interior_bounds_local": AABB(Vector3(-23.0, -31.5, -31.5), Vector3(46.0, 37.0, 54.5)),
		"surface_bounds_local": AABB(Vector3(-5.8, -0.5, -31.0), Vector3(11.6, 5.8, 37.0)),
		"indoor_volumes_local": [
			AABB(Vector3(-2.50, -0.40, 5.70), Vector3(5.00, 3.60, 2.40)),
			AABB(Vector3(-5.95, -0.40, -5.25), Vector3(11.90, 5.20, 11.10)),
			AABB(Vector3(-2.20, -0.40, -16.65), Vector3(4.40, 4.40, 11.45)),
			AABB(Vector3(-4.95, -0.40, -20.60), Vector3(7.15, 4.40, 4.00)),
			AABB(Vector3(-5.00, -28.60, -30.50), Vector3(10.00, 33.40, 10.05)),
			AABB(Vector3(-16.10, -12.50, -20.60), Vector3(20.20, 5.70, 29.70)),
			AABB(Vector3(-22.40, -30.60, -21.00), Vector3(44.80, 18.20, 43.40)),
		],
		"portals": [
			{
				"portal_id": &"Portal_Surface_TowerBase",
				"local_pos": Vector3(0.0, 0.0, 6.0),
				"local_normal": Vector3(0.0, 0.0, 1.0),
				"width": 2.8,
				"height": 3.0,
			},
			{
				"portal_id": &"Portal_SubVault_Tunnel",
				"local_pos": Vector3(-14.0, -12.0, 0.0),
				"local_normal": Vector3(-1.0, 0.0, 0.0),
				"width": 3.2,
				"height": 3.2,
			},
		],
		"aliases": ["bell_tower", "anvil_x", "anvil", "bell_tower_nexus", "interior_bell_tower_anvil"],
	},
}

static var _script_cache: Dictionary = {}
static var _failed_script_mtimes: Dictionary = {}


# ==============================================================================
# 1. Public Registry, Normalization & Metadata Queries
# ==============================================================================

static func get_all_building_ids() -> Array[StringName]:
	var result: Array[StringName] = []
	for bid: StringName in CANONICAL_BUILDING_ORDER:
		result.append(bid)
	return result


static func normalize_building_id(raw_id: Variant) -> StringName:
	if raw_id == null:
		return &""
	var cleaned: String = str(raw_id).strip_edges().to_lower()
	if cleaned.is_empty():
		return &""
	cleaned = cleaned.replace("-", "_").replace(" ", "_")
	while cleaned.contains("__"):
		cleaned = cleaned.replace("__", "_")

	var direct_sn: StringName = StringName(cleaned)
	if BUILDING_SPECS.has(direct_sn):
		return direct_sn

	for bid: StringName in CANONICAL_BUILDING_ORDER:
		var spec: Dictionary = BUILDING_SPECS[bid] as Dictionary
		var aliases_raw: Variant = spec.get("aliases", [])
		if aliases_raw is Array:
			for alias_var: Variant in (aliases_raw as Array):
				if str(alias_var).strip_edges().to_lower() == cleaned:
					return bid

	if cleaned.begins_with("building_"):
		var stripped: String = cleaned.trim_prefix("building_")
		var stripped_sn: StringName = StringName(stripped)
		if BUILDING_SPECS.has(stripped_sn):
			return stripped_sn
		for bid: StringName in CANONICAL_BUILDING_ORDER:
			var spec: Dictionary = BUILDING_SPECS[bid] as Dictionary
			var aliases_raw: Variant = spec.get("aliases", [])
			if aliases_raw is Array:
				for alias_var: Variant in (aliases_raw as Array):
					if str(alias_var).strip_edges().to_lower() == stripped:
						return bid

	return &""


static func get_building_metadata(building_id: Variant) -> Dictionary:
	var norm_id: StringName = normalize_building_id(building_id)
	if norm_id == &"":
		return {}

	var base_spec: Dictionary = BUILDING_SPECS[norm_id] as Dictionary
	var canonical_pos: Vector3 = base_spec["canonical_world_pos"] as Vector3
	var canonical_yaw: float = float(base_spec["canonical_yaw_deg"])
	var canonical_bounds: AABB = base_spec["interior_bounds_local"] as AABB
	var canonical_display: String = str(base_spec["display_name"]).replace("//", " · ")
	var canonical_script_path: String = str(base_spec["script_path"])
	var canonical_has_basement: bool = bool(base_spec["has_basement"])

	var aliases_copy: Array[String] = []
	var base_aliases: Array = base_spec.get("aliases", []) as Array
	for a_var: Variant in base_aliases:
		aliases_copy.append(str(a_var))

	var merged: Dictionary = {
		"building_id": norm_id,
		"display_name": canonical_display,
		"script_path": canonical_script_path,
		"canonical_world_pos": canonical_pos,
		"canonical_yaw_deg": canonical_yaw,
		"interior_bounds_local": canonical_bounds,
		"has_basement": canonical_has_basement,
		"aliases": aliases_copy,
	}

	if base_spec.has("surface_bounds_local") and base_spec["surface_bounds_local"] is AABB:
		merged["surface_bounds_local"] = base_spec["surface_bounds_local"] as AABB

	if base_spec.has("indoor_volumes_local") and base_spec["indoor_volumes_local"] is Array:
		var vols: Array[AABB] = []
		for v_var: Variant in (base_spec["indoor_volumes_local"] as Array):
			if v_var is AABB:
				vols.append((v_var as AABB).abs())
		if not vols.is_empty():
			merged["indoor_volumes_local"] = vols

	var raw_portals: Array = base_spec.get("portals", []) as Array
	var scr: Script = _get_or_load_building_script(norm_id)
	if scr != null and _script_has_method(scr, &"get_building_metadata"):
		var ext_var: Variant = _call_script_zero_or_optional(scr, &"get_building_metadata")
		if ext_var is Dictionary:
			var ext: Dictionary = ext_var as Dictionary
			for k_var: Variant in ext.keys():
				var key_str: String = str(k_var)
				if key_str in [
					"building_id",
					"script_path",
					"display_name",
					"canonical_world_pos",
					"canonical_yaw_deg",
					"interior_bounds_local",
					"surface_bounds_local",
					"indoor_volumes_local",
					"has_basement",
					"portals",
					"aliases",
				]:
					continue
				merged[key_str] = ext[k_var]

			var ext_disp: String = str(ext.get("display_name", "")).strip_edges()
			if not ext_disp.is_empty():
				merged["display_name"] = ext_disp.replace("//", " · ")

			if ext.has("canonical_world_pos") and ext["canonical_world_pos"] is Vector3:
				var ext_pos: Vector3 = ext["canonical_world_pos"] as Vector3
				if ext_pos.is_finite() and (norm_id == &"bell_tower_anvil" or ext_pos.length_squared() > 0.01):
					merged["canonical_world_pos"] = ext_pos

			if ext.has("canonical_yaw_deg") and (ext["canonical_yaw_deg"] is float or ext["canonical_yaw_deg"] is int):
				var ext_yaw: float = float(ext["canonical_yaw_deg"])
				if is_finite(ext_yaw):
					merged["canonical_yaw_deg"] = ext_yaw

			var bounds_candidate: Variant = ext.get(
				"interior_bounds_local",
				ext.get("bounds_local", ext.get("aabb_local", null))
			)
			if bounds_candidate is AABB:
				var b_abs: AABB = (bounds_candidate as AABB).abs()
				if b_abs.position.is_finite() and b_abs.size.is_finite() and b_abs.size.x > 0.5 and b_abs.size.y > 0.5 and b_abs.size.z > 0.5:
					merged["interior_bounds_local"] = b_abs

			if ext.has("surface_bounds_local") and ext["surface_bounds_local"] is AABB:
				var sb_abs: AABB = (ext["surface_bounds_local"] as AABB).abs()
				if sb_abs.position.is_finite() and sb_abs.size.is_finite() and sb_abs.size.x > 0.5 and sb_abs.size.y > 0.5 and sb_abs.size.z > 0.5:
					merged["surface_bounds_local"] = sb_abs

			if ext.has("indoor_volumes_local") and ext["indoor_volumes_local"] is Array:
				var ext_vols: Array[AABB] = []
				for ev_var: Variant in (ext["indoor_volumes_local"] as Array):
					if ev_var is AABB:
						var ev_abs: AABB = (ev_var as AABB).abs()
						if ev_abs.position.is_finite() and ev_abs.size.is_finite() and ev_abs.size.x > 0.5 and ev_abs.size.y > 0.5 and ev_abs.size.z > 0.5:
							ext_vols.append(ev_abs)
				if not ext_vols.is_empty():
					merged["indoor_volumes_local"] = ext_vols

			if ext.has("has_basement"):
				merged["has_basement"] = bool(ext["has_basement"])

			if ext.has("portals") and ext["portals"] is Array and not (ext["portals"] as Array).is_empty():
				raw_portals = ext["portals"] as Array

	var world_pos_final: Vector3 = merged["canonical_world_pos"] as Vector3
	var yaw_final: float = float(merged["canonical_yaw_deg"])
	merged["portals"] = _normalize_portal_array(raw_portals, base_spec["portals"] as Array, world_pos_final, yaw_final, false)
	merged["script_loaded"] = (scr != null)
	return merged


static func get_portal_specs(building_id: Variant, in_world_space: bool = false) -> Array[Dictionary]:
	var norm_id: StringName = normalize_building_id(building_id)
	if norm_id == &"":
		var empty_specs: Array[Dictionary] = []
		return empty_specs

	var meta: Dictionary = get_building_metadata(norm_id)
	var base_spec: Dictionary = BUILDING_SPECS[norm_id] as Dictionary
	var world_pos: Vector3 = meta["canonical_world_pos"] as Vector3
	var yaw_deg: float = float(meta["canonical_yaw_deg"])

	var raw_portals: Array = meta.get("portals", []) as Array
	var scr: Script = _get_or_load_building_script(norm_id)
	if scr != null and _script_has_method(scr, &"get_portal_specs"):
		var req_args: int = _get_method_required_arg_count(scr, &"get_portal_specs")
		var ext_p_var: Variant = null
		if req_args <= 0:
			ext_p_var = scr.call(&"get_portal_specs")
		elif req_args == 1:
			ext_p_var = scr.call(&"get_portal_specs", false)
		if ext_p_var is Array and not (ext_p_var as Array).is_empty():
			raw_portals = ext_p_var as Array

	return _normalize_portal_array(
		raw_portals,
		base_spec["portals"] as Array,
		world_pos,
		yaw_deg,
		in_world_space
	)


# ==============================================================================
# 2. Dynamic Building Interior Construction, Sanitization & Interactable Mounting
# ==============================================================================

static func build_interior(
	building_id: StringName,
	tier: int = 2,
	mode: StringName = &"open_world"
) -> Node3D:
	var norm_id: StringName = normalize_building_id(building_id)
	if norm_id == &"":
		return null

	var clamped_tier: int = clampi(tier, 0, 2)
	var safe_mode: StringName = mode if mode != &"" else &"open_world"
	var meta: Dictionary = get_building_metadata(norm_id)
	var canonical_pos: Vector3 = meta["canonical_world_pos"] as Vector3
	var canonical_yaw: float = float(meta["canonical_yaw_deg"])
	var bounds_local: AABB = meta["interior_bounds_local"] as AABB

	var node: Node3D = null
	var scr: Script = _get_or_load_building_script(norm_id)
	if scr != null:
		if _script_has_method(scr, &"build_interior"):
			node = _invoke_builder_method(scr, &"build_interior", clamped_tier, safe_mode)
		if node == null and _script_has_method(scr, &"build"):
			node = _invoke_builder_method(scr, &"build", clamped_tier, safe_mode)

	if node == null or not is_instance_valid(node):
		node = _build_fallback_interior(norm_id, meta, clamped_tier)

	# Sanitize node names (no forbidden tokens, no "//") and normalize Tier 2 Light3D fade
	InteriorKitScript.sanitize_interior_hierarchy(node)
	_sanitize_display_and_node_names(node)

	# Enforce strict tier light & reflection probe budgets
	if clamped_tier <= 1:
		_strip_all_lights_immediate(node)
		if clamped_tier == 0:
			_strip_all_probes_immediate(node)
		elif clamped_tier == 1 and _count_reflection_probes(node) <= 0:
			var probe_box: AABB = bounds_local
			if meta.has("surface_bounds_local") and meta["surface_bounds_local"] is AABB:
				probe_box = meta["surface_bounds_local"] as AABB
			var p_center: Vector3 = Vector3(
				probe_box.position.x + probe_box.size.x * 0.5,
				maxf(probe_box.position.y, 0.0) + 2.6,
				probe_box.position.z + probe_box.size.z * 0.5
			)
			var p_size: Vector3 = Vector3(
				clampf(probe_box.size.x, 8.0, 48.0),
				clampf(probe_box.size.y, 4.5, 14.0),
				clampf(probe_box.size.z, 8.0, 48.0)
			)
			InteriorKitScript.add_interior_reflection_probe(
				node,
				"Tier1LobbyReflectionProbe",
				p_center,
				p_size
			)
	else:
		_enforce_tier2_light_contracts(node)

	# Apply canonical transform per mode
	if safe_mode == &"open_world":
		node.position = canonical_pos
		node.rotation_degrees = Vector3(0.0, canonical_yaw, 0.0)
	elif safe_mode == &"campaign" or safe_mode == &"standalone" or safe_mode == &"local":
		node.position = Vector3.ZERO
		node.rotation_degrees = Vector3.ZERO
	else:
		node.position = Vector3.ZERO
		node.rotation_degrees = Vector3.ZERO

	# Stamp canonical metadata onto root Node3D
	var portals_for_mode: Array[Dictionary] = get_portal_specs(norm_id, safe_mode == &"open_world")
	node.set_meta(&"building_id", norm_id)
	node.set_meta(&"display_name", str(meta["display_name"]))
	node.set_meta(&"tier", clamped_tier)
	node.set_meta(&"mode", safe_mode)
	node.set_meta(&"canonical_world_pos", canonical_pos)
	node.set_meta(&"canonical_yaw_deg", canonical_yaw)
	node.set_meta(&"has_basement", bool(meta["has_basement"]))
	node.set_meta(&"interior_bounds_local", bounds_local)
	node.set_meta(&"portal_specs", portals_for_mode)
	if meta.has("surface_bounds_local") and meta["surface_bounds_local"] is AABB:
		node.set_meta(&"surface_bounds_local", meta["surface_bounds_local"] as AABB)
	if meta.has("indoor_volumes_local") and meta["indoor_volumes_local"] is Array:
		node.set_meta(&"indoor_volumes_local", meta["indoor_volumes_local"])

	return node


static func mount_interactables(building_id: Variant, interior_root: Node3D) -> Array[Node3D]:
	var mounted: Array[Node3D] = []
	var norm_id: StringName = normalize_building_id(building_id)
	if norm_id == &"" or not (is_instance_valid(interior_root) and interior_root is Node3D):
		return mounted

	var scr: Script = _get_or_load_building_script(norm_id)
	if scr != null and _script_has_method(scr, &"mount_interactables"):
		var res_var: Variant = scr.call(&"mount_interactables", interior_root)
		if res_var is Array:
			for item_var: Variant in (res_var as Array):
				if is_instance_valid(item_var) and item_var is Node3D:
					mounted.append(item_var as Node3D)

	InteriorKitScript.sanitize_interior_hierarchy(interior_root)
	_sanitize_display_and_node_names(interior_root)
	var cur_tier: int = int(interior_root.get_meta(&"tier", 2))
	if cur_tier <= 1:
		_strip_all_lights_immediate(interior_root)
		if cur_tier == 0:
			_strip_all_probes_immediate(interior_root)
	else:
		_enforce_tier2_light_contracts(interior_root)

	var alive_mounted: Array[Node3D] = []
	for m_node: Node3D in mounted:
		if is_instance_valid(m_node) and m_node is Node3D:
			alive_mounted.append(m_node)
	return alive_mounted


static func clear_cache() -> void:
	for key_var: Variant in _script_cache.keys():
		var scr_var: Variant = _script_cache[key_var]
		if scr_var is Script:
			var scr: Script = scr_var as Script
			if _script_has_method(scr, &"clear_cache"):
				scr.call(&"clear_cache")
	_script_cache.clear()
	_failed_script_mtimes.clear()
	InteriorKitScript.clear_cache()


# ==============================================================================
# 3. Internal Dynamic Script Loader, Portal Normalization & Fallback Shell
# ==============================================================================

static func _get_or_load_building_script(norm_id: StringName) -> Script:
	if not BUILDING_SPECS.has(norm_id):
		return null
	if _script_cache.has(norm_id):
		var cached_var: Variant = _script_cache[norm_id]
		if cached_var is Script:
			return cached_var as Script
		_script_cache.erase(norm_id)

	var spec: Dictionary = BUILDING_SPECS[norm_id] as Dictionary
	var path: String = str(spec.get("script_path", ""))
	if path.is_empty() or not ResourceLoader.exists(path):
		# Intentionally do NOT cache missing scripts so parallel sibling creation is picked up live!
		return null

	var mtime: int = int(FileAccess.get_modified_time(path))
	if _failed_script_mtimes.has(norm_id) and int(_failed_script_mtimes[norm_id]) == mtime and mtime > 0:
		return null

	var loaded_res: Resource = ResourceLoader.load(path)
	if loaded_res is Script:
		var scr: Script = loaded_res as Script
		if scr.can_instantiate() or not scr.get_script_method_list().is_empty():
			_failed_script_mtimes.erase(norm_id)
			_script_cache[norm_id] = scr
			return scr

	if mtime > 0:
		_failed_script_mtimes[norm_id] = mtime
	return null


static func _script_has_method(scr: Script, method_name: StringName) -> bool:
	if scr == null:
		return false
	if scr.has_method(method_name):
		return true
	var methods: Array[Dictionary] = scr.get_script_method_list()
	var target: String = String(method_name)
	for entry: Dictionary in methods:
		if str(entry.get("name", "")) == target:
			return true
	return false


static func _get_method_arg_counts(scr: Script, method_name: StringName) -> Vector2i:
	if scr == null:
		return Vector2i(0, 0)
	var target: String = String(method_name)
	var methods: Array[Dictionary] = scr.get_script_method_list()
	for entry: Dictionary in methods:
		if str(entry.get("name", "")) == target:
			var args_arr: Array = entry.get("args", []) as Array
			var defaults_arr: Array = entry.get("default_args", []) as Array
			var total_args: int = args_arr.size()
			var min_args: int = maxi(0, total_args - defaults_arr.size())
			return Vector2i(min_args, total_args)
	return Vector2i(0, 2)


static func _get_method_required_arg_count(scr: Script, method_name: StringName) -> int:
	return _get_method_arg_counts(scr, method_name).x


static func _call_script_zero_or_optional(scr: Script, method_name: StringName) -> Variant:
	if _get_method_required_arg_count(scr, method_name) <= 0:
		return scr.call(method_name)
	return null


static func _invoke_builder_method(
	scr: Script,
	method_name: StringName,
	tier: int,
	mode: StringName
) -> Node3D:
	var counts: Vector2i = _get_method_arg_counts(scr, method_name)
	var max_args: int = counts.y
	var res_var: Variant = null
	if max_args >= 2:
		res_var = scr.call(method_name, tier, mode)
	elif max_args == 1:
		res_var = scr.call(method_name, tier)
	else:
		res_var = scr.call(method_name)

	if is_instance_valid(res_var) and res_var is Node3D:
		return res_var as Node3D
	return null


static func _normalize_portal_array(
	raw_portals: Array,
	fallback_portals: Array,
	canonical_world_pos: Vector3,
	canonical_yaw_deg: float,
	in_world_space: bool
) -> Array[Dictionary]:
	var source: Array = raw_portals if not raw_portals.is_empty() else fallback_portals
	var world_xform := Transform3D(
		Basis.from_euler(Vector3(0.0, deg_to_rad(canonical_yaw_deg), 0.0)),
		canonical_world_pos
	)
	var normalized_list: Array[Dictionary] = []
	var idx: int = 0

	for p_var: Variant in source:
		if not (p_var is Dictionary):
			continue
		var p: Dictionary = p_var as Dictionary
		var raw_pid: String = str(p.get("portal_id", p.get("id", p.get("name", "")))).strip_edges()
		if raw_pid.is_empty():
			raw_pid = "Portal_%d" % idx
		raw_pid = raw_pid.replace("//", "_")
		var pid: StringName = StringName(raw_pid)

		var lpos: Vector3 = Vector3.ZERO
		var has_explicit_local: bool = p.has("local_pos")
		var lpos_var: Variant = p.get("local_pos", p.get("position", p.get("pos", Vector3.ZERO)))
		if lpos_var is Vector3 and (lpos_var as Vector3).is_finite():
			lpos = lpos_var as Vector3
			if (not has_explicit_local) and canonical_world_pos.length_squared() > 100.0:
				if lpos.length() > 80.0 and lpos.distance_to(canonical_world_pos) < 65.0:
					lpos = world_xform.affine_inverse() * lpos

		var lnorm: Vector3 = Vector3.BACK
		var resolved_norm: bool = false
		var lnorm_var: Variant = p.get(
			"local_normal",
			p.get(
				"outward_normal",
				p.get("facing", p.get("normal", p.get("dir", null)))
			)
		)
		if lnorm_var is Vector3:
			var nv: Vector3 = lnorm_var as Vector3
			if nv.is_finite() and nv.length_squared() > 1e-6:
				lnorm = nv.normalized()
				resolved_norm = true
		if not resolved_norm and p.has("inward_normal") and p["inward_normal"] is Vector3:
			var inv_v: Vector3 = -(p["inward_normal"] as Vector3)
			if inv_v.is_finite() and inv_v.length_squared() > 1e-6:
				lnorm = inv_v.normalized()

		var w_raw: float = float(p.get("width", InteriorKitScript.MIN_DOOR_WIDTH))
		var h_raw: float = float(p.get("height", InteriorKitScript.MIN_DOOR_HEIGHT))
		var w_val: float = maxf(w_raw if is_finite(w_raw) else InteriorKitScript.MIN_DOOR_WIDTH, InteriorKitScript.MIN_DOOR_WIDTH)
		var h_val: float = maxf(h_raw if is_finite(h_raw) else InteriorKitScript.MIN_DOOR_HEIGHT, InteriorKitScript.MIN_DOOR_HEIGHT)

		var wpos: Vector3 = world_xform * lpos
		var wnorm: Vector3 = (world_xform.basis * lnorm).normalized()

		var entry: Dictionary = {
			"portal_id": pid,
			"local_pos": lpos,
			"local_normal": lnorm,
			"outward_normal": wnorm if in_world_space else lnorm,
			"world_pos": wpos,
			"world_normal": wnorm,
			"position": wpos if in_world_space else lpos,
			"normal": wnorm if in_world_space else lnorm,
			"width": w_val,
			"height": h_val,
		}
		normalized_list.append(entry)
		idx += 1

	if normalized_list.is_empty() and source != fallback_portals and not fallback_portals.is_empty():
		return _normalize_portal_array(fallback_portals, fallback_portals, canonical_world_pos, canonical_yaw_deg, in_world_space)

	return normalized_list


static func _build_fallback_interior(
	norm_id: StringName,
	meta: Dictionary,
	tier: int
) -> Node3D:
	var root := Node3D.new()
	root.name = "Interior_%s" % String(norm_id)

	var geom_root := Node3D.new()
	geom_root.name = "Geometry"
	root.add_child(geom_root)

	var col_root := Node3D.new()
	col_root.name = "Collision"
	root.add_child(col_root)

	var sockets_root := Node3D.new()
	sockets_root.name = "Sockets"
	root.add_child(sockets_root)

	var buckets := InteriorKitScript.create_bucket_set()
	var bounds: AABB = meta["interior_bounds_local"] as AABB
	if meta.has("surface_bounds_local") and meta["surface_bounds_local"] is AABB:
		bounds = meta["surface_bounds_local"] as AABB

	var portals: Array = meta.get("portals", []) as Array
	var primary_portal: Dictionary = portals[0] as Dictionary if not portals.is_empty() else {
		"portal_id": &"Portal_Main",
		"local_pos": Vector3(0.0, 0.0, 12.0),
		"local_normal": Vector3(0.0, 0.0, 1.0),
		"width": 3.2,
		"height": 3.2,
	}

	var p_pos: Vector3 = primary_portal["local_pos"] as Vector3
	var p_norm: Vector3 = primary_portal["local_normal"] as Vector3
	var p_w: float = float(primary_portal["width"])
	var p_h: float = float(primary_portal["height"])
	var p_id: StringName = primary_portal["portal_id"] as StringName

	var room_x0: float = maxf(bounds.position.x + 0.6, p_pos.x - 14.0)
	var room_x1: float = minf(bounds.end.x - 0.6, p_pos.x + 14.0)
	var room_z0: float = maxf(bounds.position.z + 0.6, p_pos.z - 14.0)
	var room_z1: float = minf(bounds.end.z - 0.6, p_pos.z + 14.0)

	var wall_id: String = "south"
	var u_coord: float = p_pos.x
	if absf(p_norm.z) >= absf(p_norm.x):
		if p_norm.z >= 0.0:
			wall_id = "south"
			room_z1 = p_pos.z
			room_z0 = minf(room_z0, room_z1 - 10.0)
		else:
			wall_id = "north"
			room_z0 = p_pos.z
			room_z1 = maxf(room_z1, room_z0 + 10.0)
		u_coord = p_pos.x
	else:
		if p_norm.x >= 0.0:
			wall_id = "east"
			room_x1 = p_pos.x
			room_x0 = minf(room_x0, room_x1 - 10.0)
		else:
			wall_id = "west"
			room_x0 = p_pos.x
			room_x1 = maxf(room_x1, room_x0 + 10.0)
		u_coord = p_pos.z

	if room_x1 - room_x0 < 6.0:
		room_x0 = p_pos.x - 4.5
		room_x1 = p_pos.x + 4.5
	if room_z1 - room_z0 < 6.0:
		room_z0 = p_pos.z - 4.5
		room_z1 = p_pos.z + 4.5

	var lobby_h: float = 5.0
	var lobby_aabb := AABB(
		Vector3(room_x0, 0.0, room_z0),
		Vector3(room_x1 - room_x0, lobby_h, room_z1 - room_z0)
	)

	if tier == 0:
		# Tier 0 lightweight portal reveal & threshold apron (0 lights, single merged mesh)
		InteriorKitScript.add_portal_frame_and_reveals(
			buckets,
			col_root,
			sockets_root,
			p_pos,
			-p_norm,
			p_w,
			p_h,
			0.45,
			false,
			p_id
		)
		buckets.commit_to_single_multimaterial_mesh(geom_root, "FallbackShellT0")
		return root

	var openings: Array = [
		{
			"wall": wall_id,
			"center": u_coord,
			"relative": false,
			"width": p_w,
			"height": p_h,
			"portal_id": p_id,
			"sockets_parent": sockets_root,
		},
	]

	var room_opts: Dictionary = {
		"sockets_parent": sockets_root,
		"baseboards": (tier >= 2),
	}

	var has_basement: bool = bool(meta.get("has_basement", false))
	if tier >= 2 and has_basement:
		var void_cx: float = lobby_aabb.position.x + lobby_aabb.size.x * 0.5
		var void_cz: float = lobby_aabb.position.z + lobby_aabb.size.z * 0.5
		var stair_void := Rect2(void_cx - 1.6, void_cz - 3.6, 3.2, 7.2)
		room_opts["floor_voids"] = [stair_void]

		var base_aabb := AABB(
			Vector3(void_cx - 6.0, -4.2, void_cz - 6.0),
			Vector3(12.0, 3.85, 12.0)
		)
		InteriorKitScript.add_room_box_inward(
			buckets,
			col_root,
			"FallbackLowerLevel",
			base_aabb,
			{},
			[],
			{"ceiling_voids": [stair_void], "baseboards": false}
		)
		InteriorKitScript.add_static_convex_ramp_collider(
			col_root,
			"FallbackBasementStairRamp",
			Vector3(void_cx, -4.2, void_cz - 3.4),
			Vector3(0.0, 0.0, 1.0),
			2.8,
			7.6,
			4.2
		)

	InteriorKitScript.add_room_box_inward(
		buckets,
		col_root,
		"FallbackLobby",
		lobby_aabb,
		{},
		openings,
		room_opts
	)
	buckets.commit_buckets(geom_root, "FallbackInterior")

	var probe_center := Vector3(
		lobby_aabb.position.x + lobby_aabb.size.x * 0.5,
		2.5,
		lobby_aabb.position.z + lobby_aabb.size.z * 0.5
	)
	InteriorKitScript.add_interior_reflection_probe(
		root,
		"FallbackLobbyProbe",
		probe_center,
		lobby_aabb.size
	)

	if tier >= 2:
		var lights_root := Node3D.new()
		lights_root.name = "Lights"
		root.add_child(lights_root)
		InteriorKitScript.add_interior_light(
			lights_root,
			"FallbackLobbyWarmA",
			probe_center + Vector3(0.0, 1.8, 0.0),
			Color(1.0, 0.93, 0.82),
			1.35,
			14.0
		)
		if has_basement:
			InteriorKitScript.add_interior_light(
				lights_root,
				"FallbackBasementWarmB",
				Vector3(probe_center.x, -1.2, probe_center.z),
				Color(0.92, 0.95, 1.0),
				1.15,
				12.0
			)

	return root


static func _strip_all_lights_immediate(root: Node) -> void:
	if not (is_instance_valid(root) and root is Node):
		return
	var lights_to_free: Array[Light3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		for ch: Node in cur.get_children():
			stack.append(ch)
		if cur is Light3D and cur != root:
			lights_to_free.append(cur as Light3D)

	for light: Light3D in lights_to_free:
		if is_instance_valid(light):
			var p: Node = light.get_parent()
			if p != null:
				p.remove_child(light)
			light.free()


static func _strip_all_probes_immediate(root: Node) -> void:
	if not (is_instance_valid(root) and root is Node):
		return
	var probes_to_free: Array[ReflectionProbe] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		for ch: Node in cur.get_children():
			stack.append(ch)
		if is_instance_valid(cur) and cur is ReflectionProbe and cur != root:
			probes_to_free.append(cur as ReflectionProbe)

	for probe: ReflectionProbe in probes_to_free:
		if is_instance_valid(probe):
			var p: Node = probe.get_parent()
			if p != null:
				p.remove_child(probe)
			probe.free()


static func _count_reflection_probes(root: Node) -> int:
	if not (is_instance_valid(root) and root is Node):
		return 0
	var count: int = 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if is_instance_valid(cur) and cur is ReflectionProbe:
			var probe: ReflectionProbe = cur as ReflectionProbe
			probe.interior = true
			probe.box_projection = true
			probe.update_mode = ReflectionProbe.UPDATE_ONCE
			count += 1
		for ch: Node in cur.get_children():
			stack.append(ch)
	return count


static func _is_inside_interactable_entity(n: Node, root: Node) -> bool:
	var cur: Node = n
	while is_instance_valid(cur) and cur != root:
		var scr: Script = cur.get_script() as Script
		if scr != null and scr.resource_path.begins_with("res://entities/"):
			return true
		if not cur.scene_file_path.is_empty():
			return true
		cur = cur.get_parent()
	return false


static func _enforce_tier2_light_contracts(root: Node) -> void:
	if not (is_instance_valid(root) and root is Node):
		return
	var decorative_lights: Array[Light3D] = []
	var entity_lights: Array[Light3D] = []
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		if is_instance_valid(cur) and cur is Light3D:
			var light: Light3D = cur as Light3D
			light.shadow_enabled = false
			light.distance_fade_enabled = true
			light.distance_fade_begin = 24.0
			light.distance_fade_length = 8.0
			if _is_inside_interactable_entity(light, root):
				entity_lights.append(light)
			else:
				decorative_lights.append(light)
		elif is_instance_valid(cur) and cur is ReflectionProbe:
			var probe: ReflectionProbe = cur as ReflectionProbe
			probe.interior = true
			probe.box_projection = true
			probe.update_mode = ReflectionProbe.UPDATE_ONCE
		for ch: Node in cur.get_children():
			stack.append(ch)

	var total_lights: int = decorative_lights.size() + entity_lights.size()
	if total_lights <= 12:
		return

	decorative_lights.sort_custom(
		func(a: Light3D, b: Light3D) -> bool:
			return a.light_energy < b.light_energy
	)
	entity_lights.sort_custom(
		func(a: Light3D, b: Light3D) -> bool:
			return a.light_energy < b.light_energy
	)

	var cull_order: Array[Light3D] = []
	for dl: Light3D in decorative_lights:
		cull_order.append(dl)
	for el: Light3D in entity_lights:
		cull_order.append(el)

	var excess: int = total_lights - 12
	var removed: int = 0
	for cand: Light3D in cull_order:
		if removed >= excess:
			break
		if is_instance_valid(cand) and cand != root:
			var p: Node = cand.get_parent()
			if p != null:
				p.remove_child(cand)
			cand.free()
			removed += 1


static func _sanitize_display_and_node_names(root: Node) -> void:
	if not (is_instance_valid(root) and root is Node):
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not is_instance_valid(cur):
			continue
		var cname: String = String(cur.name)
		if cname.contains("//"):
			cur.name = cname.replace("//", "_")
		for ch: Node in cur.get_children():
			stack.append(ch)
