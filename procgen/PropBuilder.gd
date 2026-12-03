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
const PropDensityPopulatorScript = preload("res://procgen/PropDensityPopulator.gd")

# Strictly Resource/ArrayMesh/Material/Texture caches (never Nodes).
static var _mesh_cache: Dictionary = {}
static var _prop_tex_cache: Dictionary = {}
static var _prop_mat_cache: Dictionary = {}
static var _cached_infill_rects: Array[Rect2] = []
static var _infill_rects_loaded: bool = false

# Exported deterministic coordinate handoffs for AtmosphereFXBuilder.gd
static var _cached_hero_lantern_positions: Array[Vector3] = []
static var _cached_all_lantern_positions: Array[Vector3] = []
static var _cached_storm_drain_steam_positions: Array[Vector3] = []

# Locked sister milestone M_WITT_NPC surface hub exclusion center (r = 8.0m + prop_radius)
const WITT_HUB_EXCLUSION_POS: Vector2 = Vector2(141.0, -149.2)

# Exact 8 hero curb storm-drain steam grate coordinates synchronized 1-to-1 with AtmosphereFXBuilder.gd
const HERO_STORM_DRAIN_STEAM_POSITIONS: Array[Vector3] = [
	Vector3(-16.0, 0.04, 276.35),  # VP02 State St NW curb under warm lamp
	Vector3(14.0, 0.04, 293.65),   # VP02 State St SE curb
	Vector3(44.0, 0.04, 276.35),   # VP02 State St East mid-distance depth
	Vector3(-44.6, 0.04, 18.0),    # VP01 Bell Tower Plaza West rim
	Vector3(44.6, 0.04, -18.0),    # VP01/VP04/VP07 Bell Tower Plaza East outer rim
	Vector3(-8.5, 0.04, -138.0),   # VP03 Engineering Mall West beside Hovde (outside X[-6,+48]!)
	Vector3(-22.0, 0.04, 54.6),    # VP05 Hello Walk West curb (outside |X|<15!)
	Vector3(58.5, 0.04, 62.0),     # WALC / Centennial hub approach
]

# Canonical intersection coordinates (4 major Purdue arterial intersections).
const INTERSECTION_STATE_UNIV: Vector3 = Vector3(-185.0, 0.0, 285.0)
const INTERSECTION_STATE_GRANT: Vector3 = Vector3(265.0, 0.0, 285.0)
const INTERSECTION_STADIUM_UNIV: Vector3 = Vector3(-185.0, 0.0, -340.0)
# Exact algebraic intersection of Stadium Ave (Z=-340) with diagonal Northwestern Ave
# line (+160, -390) -> (+360, +120): x = 160 + 200 * (50 / 510) = 179.607843m.
const INTERSECTION_STADIUM_NW: Vector3 = Vector3(179.60784, 0.0, -340.0)

const NW_LINE_A: Vector2 = Vector2(160.0, -390.0)
const NW_LINE_B: Vector2 = Vector2(360.0, 120.0)

# Stratum 2A Streetlamp Mie Cone Shader (zero depth_texture, ALPHA <= 0.14, HG Mie g=0.52, SPIR-V safe)
const _LAMP_MIE_CONE_SHADER_CODE: String = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded;

global uniform float global_rain_wetness;
uniform vec3 cone_color : source_color = vec3(1.00, 0.74, 0.40);
uniform float cone_energy : hint_range(0.1, 1.5) = 0.54;
uniform float peak_alpha : hint_range(0.01, 0.22) = 0.14;

varying vec3 v_world_pos;
varying vec3 v_apex_world;

void vertex() {
	vec3 origin_w = MODEL_MATRIX[3].xyz;
	vec4 origin_vp = VIEW_MATRIX * vec4(origin_w, 1.0);
	float cull_vis = step(-origin_vp.z, 52.0);
	VERTEX *= cull_vis;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_apex_world = origin_w + vec3(0.0, 5.10, 0.0);
}

void fragment() {
	float nl = length(NORMAL);
	vec3 n_dir = nl > 1e-5 ? (NORMAL / nl) : vec3(0.0, 0.0, 1.0);
	float vl = length(VIEW);
	vec3 v_dir = vl > 1e-5 ? (VIEW / vl) : vec3(0.0, 0.0, 1.0);
	float ndotv = clamp(abs(dot(n_dir, v_dir)), 0.0, 1.0);
	float rad_mask = smoothstep(0.18, 0.96, ndotv);
	float edge = pow(max(rad_mask, 1e-5), 2.5) * step(1e-4, rad_mask);

	float t = clamp(UV.y, 0.0, 1.0);
	float inv_t = clamp(1.0 - t, 0.0, 1.0);
	float apex_fade = smoothstep(0.0, 0.14, t);
	float floor_fade = smoothstep(0.0, 0.24, inv_t);
	float axial = pow(max(inv_t, 1e-5), 2.2) * step(1e-4, inv_t) * apex_fade * floor_fade;

	vec3 ray_l_raw = v_world_pos - v_apex_world;
	float rl = length(ray_l_raw);
	vec3 ray_l = rl > 1e-5 ? (ray_l_raw / rl) : vec3(0.0, -1.0, 0.0);
	vec3 to_cam_raw = CAMERA_POSITION_WORLD - v_world_pos;
	float cl = length(to_cam_raw);
	vec3 to_cam = cl > 1e-5 ? (to_cam_raw / cl) : vec3(0.0, 0.0, 1.0);
	float cos_th = clamp(dot(ray_l, to_cam), -1.0, 1.0);
	const float g = 0.52;
	float hg_denom = max(1.0 + g * g - 2.0 * g * cos_th, 0.08);
	float hg = (1.0 - g * g) / (hg_denom * sqrt(hg_denom));
	float mie_mod = clamp(0.74 + 0.16 * hg, 0.74, 1.24);

	float shimmer = 0.90 + 0.10 * sin(v_world_pos.y * 2.6 + TIME * 6.4 + v_world_pos.x * 0.9);
	float frag_d = max(-VERTEX.z, 0.0);
	float cam_fade = smoothstep(2.0, 5.2, frag_d) * (1.0 - smoothstep(34.0, 48.0, frag_d));
	float rain_mod = mix(0.42, 1.00, clamp(global_rain_wetness, 0.0, 1.0));

	ALBEDO = max(cone_color, vec3(0.0)) * clamp(cone_energy, 0.0, 1.5);
	ALPHA = clamp(edge * axial * mie_mod * shimmer * cam_fade * rain_mod * 0.28, 0.0, peak_alpha);
}
"""

# Stratum 2A Streetlamp Lantern Aureole Billboard Shader (ALPHA <= 0.20, 0 depth_texture)
const _LAMP_HALO_SHADER_CODE: String = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

global uniform float global_rain_wetness;
uniform vec3 halo_color : source_color = vec3(1.00, 0.75, 0.42);
uniform float halo_energy : hint_range(0.1, 1.5) = 0.62;
uniform float peak_alpha : hint_range(0.02, 0.25) = 0.20;

void vertex() {
	vec3 wp = MODEL_MATRIX[3].xyz;
	float sx = max(length(MODEL_MATRIX[0].xyz), 1e-4);
	float sy = max(length(MODEL_MATRIX[1].xyz), 1e-4);
	vec4 vp = VIEW_MATRIX * vec4(wp, 1.0);
	float cull_vis = step(-vp.z, 112.0);
	sx *= cull_vis;
	sy *= cull_vis;
	MODELVIEW_MATRIX = mat4(
		vec4(sx, 0.0, 0.0, 0.0),
		vec4(0.0, sy, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0),
		vp
	);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float core = exp(-(r * r) * 15.0) * 0.38;
	float halo = exp(-(r * r) * 3.2) * 0.18;
	float border = 1.0 - smoothstep(0.60, 0.98, r);
	float frag_d = max(-VERTEX.z, 0.0);
	float cam_fade = smoothstep(1.8, 4.4, frag_d) * (1.0 - smoothstep(82.0, 108.0, frag_d));
	float rain_mod = mix(0.60, 1.00, clamp(global_rain_wetness, 0.0, 1.0));
	ALBEDO = max(halo_color, vec3(0.0)) * clamp(halo_energy, 0.0, 1.5);
	ALPHA = clamp((core + halo) * border * cam_fade * rain_mod, 0.0, peak_alpha);
}
"""

# Stratum 2A Streetlamp Warm Ground Pool Shader (ALPHA <= 0.11, 0 extra lights)
const _LAMP_POOL_SHADER_CODE: String = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded;

global uniform float global_rain_wetness;
uniform vec3 pool_color : source_color = vec3(1.00, 0.72, 0.36);
uniform float pool_energy : hint_range(0.1, 1.0) = 0.42;
uniform float peak_alpha : hint_range(0.01, 0.16) = 0.11;

void vertex() {
	vec3 wp = MODEL_MATRIX[3].xyz;
	vec4 vp = VIEW_MATRIX * vec4(wp, 1.0);
	float cull_vis = step(-vp.z, 76.0);
	VERTEX *= cull_vis;
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float radial = exp(-(r * r) * 4.5) * (1.0 - smoothstep(0.56, 0.98, r));
	float nl = length(NORMAL);
	vec3 n_dir = nl > 1e-5 ? (NORMAL / nl) : vec3(0.0, 1.0, 0.0);
	float vl = length(VIEW);
	vec3 v_dir = vl > 1e-5 ? (VIEW / vl) : vec3(0.0, 0.0, 1.0);
	float ndotv = clamp(abs(dot(n_dir, v_dir)), 0.0, 1.0);
	float graze_boost = mix(1.20, 0.78, ndotv);
	float frag_d = max(-VERTEX.z, 0.0);
	float cam_fade = 1.0 - smoothstep(48.0, 72.0, frag_d);
	float rain_mod = mix(0.55, 1.00, clamp(global_rain_wetness, 0.0, 1.0));
	ALBEDO = max(pool_color, vec3(0.0)) * clamp(pool_energy, 0.0, 1.0);
	ALPHA = clamp(radial * graze_boost * cam_fade * rain_mod * 0.24, 0.0, peak_alpha);
}
"""

# Fallback analytic SDF Contact AO Shadow shader (used only if MaterialLibrary.get_contact_ao_shadow() is absent)
const _CONTACT_AO_FALLBACK_SHADER_CODE: String = """shader_type spatial;
render_mode blend_mul, depth_draw_never, cull_back, unshaded, fog_disabled;

uniform vec4 default_ao = vec4(0.86, 0.14, 0.68, 0.0);

varying vec4 v_custom;

void vertex() {
	v_custom = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	bool has_inst = (v_custom.r > 0.001);
	float strength = clamp(has_inst ? v_custom.r : default_ao.r, 0.0, 0.92);
	float roundness = clamp(has_inst ? v_custom.g : default_ao.g, 0.0, 1.0);
	float core_tight = clamp(has_inst ? v_custom.b : default_ao.b, 0.15, 0.85);

	float r_corner = mix(0.28, 0.98, roundness);
	vec2 b = vec2(1.0 - r_corner);
	vec2 q = abs(p) - b;
	float sd_box = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r_corner;
	float sd_circ = length(p) - 1.0;
	float sd = mix(sd_box, sd_circ, roundness);

	float penumbra = 1.0 - smoothstep(-0.72, -0.02, sd);
	float core = 1.0 - smoothstep(-0.92, -0.24, sd);
	float mask = clamp(penumbra * 0.58 + core * core_tight * 0.62, 0.0, 1.0);
	mask *= mask;

	float view_d = max(-VERTEX.z, 0.0);
	float dist_fade = 1.0 - smoothstep(48.0, 76.0, view_d);

	vec3 shadow_tint = vec3(0.08, 0.10, 0.14);
	ALBEDO = mix(vec3(1.0), shadow_tint, mask * strength * dist_fade);
}
"""


# ==============================================================================
# 1. Public API (Frozen M2B-4 Contract + E2E Tier 1 & Tier 2 Compatibility)
# ==============================================================================

static func clear_cache() -> void:
	_mesh_cache.clear()
	_prop_tex_cache.clear()
	_prop_mat_cache.clear()
	_cached_infill_rects.clear()
	_infill_rects_loaded = false
	_cached_hero_lantern_positions.clear()
	_cached_all_lantern_positions.clear()
	_cached_storm_drain_steam_positions.clear()
	PropDensityPopulatorScript.clear_cache()


static func get_hero_lantern_positions() -> Array[Vector3]:
	return _cached_hero_lantern_positions.duplicate()


static func get_all_lantern_positions() -> Array[Vector3]:
	return _cached_all_lantern_positions.duplicate()


static func get_storm_drain_steam_positions() -> Array[Vector3]:
	var src: Array[Vector3] = (
		HERO_STORM_DRAIN_STEAM_POSITIONS
		if _cached_storm_drain_steam_positions.is_empty()
		else _cached_storm_drain_steam_positions
	)
	var filtered: Array[Vector3] = []
	for pos: Vector3 in src:
		if Vector2(pos.x, pos.z).distance_to(WITT_HUB_EXCLUSION_POS) >= 18.0:
			filtered.append(pos)
	return filtered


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
	var mi := _create_prop_mesh_instance("BikeRackMesh", _get_bike_rack_mesh(), Vector3.ZERO, root)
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
	var mi := _create_prop_mesh_instance("BenchMesh", _get_bench_mesh(), Vector3.ZERO, root)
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
		if is_instance_valid(inst_var) and inst_var is Node3D:
			var inst_3d: Node3D = inst_var as Node3D
			if _subtree_has_mesh(inst_3d):
				return inst_3d
			inst_3d.free()
		elif is_instance_valid(inst_var) and inst_var is Node:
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
	if reg != null and reg.has_method(&"get_glb_primary_mesh"):
		var prim_var: Variant = reg.call(&"get_glb_primary_mesh", asset_id)
		if prim_var is Mesh and (prim_var as Mesh).get_surface_count() > 0:
			return prim_var as Mesh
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
	for tree_id: StringName in [&"prop_oak_tree_lush", &"prop_purdue_tree"]:
		if _is_glb_available(tree_id):
			var glb_key: StringName = StringName("prop:campus_tree:%s" % String(tree_id))
			if _mesh_cache.has(glb_key):
				return _mesh_cache[glb_key] as Mesh
			var glb_mesh: Mesh = _extract_glb_single_mesh(tree_id)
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


static func _get_bike_rack_mesh() -> Mesh:
	# Upgraded to GLB-first prop_bike_rack.glb (with parked bikes) + clean procedural fallback.
	return PropDensityPopulatorScript.get_bike_rack_mesh()


static func _get_bench_mesh() -> Mesh:
	if _is_glb_available(&"prop_campus_bench"):
		var glb_key: StringName = &"prop:campus_bench:glb"
		if _mesh_cache.has(glb_key):
			return _mesh_cache[glb_key] as Mesh
		var glb_mesh: Mesh = _extract_glb_single_mesh(&"prop_campus_bench")
		if glb_mesh != null:
			_mesh_cache[glb_key] = glb_mesh
			return glb_mesh

	var key: StringName = &"prop:bench"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh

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
	# Tamed photorealistic LED signal lens intensities (6.0/5.0/5.5 -> 2.1/1.9/1.8)
	ArchPrimitivesScript.commit_surface(st_red, MaterialLibraryScript.get_emissive_accent(Color(0.95, 0.16, 0.14), 2.1), mesh, false)
	ArchPrimitivesScript.commit_surface(st_amber, MaterialLibraryScript.get_emissive_accent(Color(0.98, 0.68, 0.14), 1.9), mesh, false)
	ArchPrimitivesScript.commit_surface(st_green, MaterialLibraryScript.get_emissive_accent(Color(0.18, 0.88, 0.36), 1.8), mesh, false)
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


static func _is_texture_import_ready(tex_path: String) -> bool:
	if tex_path.is_empty():
		return false
	if not OS.has_feature("standalone") and not FileAccess.file_exists(tex_path + ".import"):
		return false
	return ResourceLoader.exists(tex_path)


static func _load_prop_texture_safe(tex_path: String) -> Texture2D:
	if _prop_tex_cache.has(tex_path):
		return _prop_tex_cache[tex_path] as Texture2D
	if _is_texture_import_ready(tex_path):
		var res: Resource = ResourceLoader.load(tex_path)
		if res is Texture2D:
			_prop_tex_cache[tex_path] = res
			return res as Texture2D
	return null


static func _build_fallback_wayfinding_texture(use_cyan: bool) -> ImageTexture:
	var cache_key: String = "fallback:signage_cyan" if use_cyan else "fallback:signage_gold"
	if _prop_tex_cache.has(cache_key):
		return _prop_tex_cache[cache_key] as ImageTexture
	var w: int = 128
	var h: int = 192
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color(0.063, 0.090, 0.125, 1.0) if use_cyan else Color(0.071, 0.086, 0.118, 1.0)
	var accent := Color(0.369, 0.620, 0.690, 1.0) if use_cyan else Color(0.769, 0.635, 0.349, 1.0)
	var ivory := Color(0.86, 0.85, 0.80, 1.0)
	img.fill(bg)
	for x: int in range(w):
		for y: int in range(h):
			if x < 4 or x >= w - 4 or y < 4 or y >= h - 4:
				img.set_pixel(x, y, accent)
			elif y >= 10 and y < 34 and x >= 10 and x < w - 10:
				img.set_pixel(x, y, accent if y < 14 or y >= 31 else bg.lightened(0.08))
			elif y >= 48 and y < 136 and x >= 16 and x < w - 16:
				var row_y: int = (y - 48) % 22
				if row_y >= 5 and row_y <= 9:
					if x < 24:
						img.set_pixel(x, y, accent)
					elif x >= 30 and x < w - 24 and ((x / 5) % 2 == 0 or row_y == 7):
						img.set_pixel(x, y, ivory)
				elif row_y == 19:
					img.set_pixel(x, y, accent.darkened(0.45))
			elif y >= 146 and y < 178 and x >= 16 and x < w - 16:
				if (x % 14 == 0) or (y % 10 == 0):
					img.set_pixel(x, y, accent.darkened(0.35))
				elif abs(x - 64) <= 3 and abs(y - 162) <= 3:
					img.set_pixel(x, y, accent)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_prop_tex_cache[cache_key] = tex
	return tex


static func _add_quad_explicit_uv(
	st: SurfaceTool,
	p0: Vector3,
	uv0: Vector2,
	p1: Vector3,
	uv1: Vector2,
	p2: Vector3,
	uv2: Vector2,
	p3: Vector3,
	uv3: Vector2,
	desired_normal: Vector3,
	vc: Color
) -> void:
	var n: Vector3 = desired_normal.normalized()
	var c0: Vector3 = (p2 - p0).cross(p1 - p0)
	if c0.length_squared() > 1e-10:
		if c0.dot(n) >= 0.0:
			st.set_normal(n); st.set_uv(uv0); st.set_color(vc); st.add_vertex(p0)
			st.set_normal(n); st.set_uv(uv1); st.set_color(vc); st.add_vertex(p1)
			st.set_normal(n); st.set_uv(uv2); st.set_color(vc); st.add_vertex(p2)
		else:
			st.set_normal(n); st.set_uv(uv0); st.set_color(vc); st.add_vertex(p0)
			st.set_normal(n); st.set_uv(uv2); st.set_color(vc); st.add_vertex(p2)
			st.set_normal(n); st.set_uv(uv1); st.set_color(vc); st.add_vertex(p1)
	var c1: Vector3 = (p3 - p0).cross(p2 - p0)
	if c1.length_squared() > 1e-10:
		if c1.dot(n) >= 0.0:
			st.set_normal(n); st.set_uv(uv0); st.set_color(vc); st.add_vertex(p0)
			st.set_normal(n); st.set_uv(uv2); st.set_color(vc); st.add_vertex(p2)
			st.set_normal(n); st.set_uv(uv3); st.set_color(vc); st.add_vertex(p3)
		else:
			st.set_normal(n); st.set_uv(uv0); st.set_color(vc); st.add_vertex(p0)
			st.set_normal(n); st.set_uv(uv3); st.set_color(vc); st.add_vertex(p3)
			st.set_normal(n); st.set_uv(uv2); st.set_color(vc); st.add_vertex(p2)


static func _get_signage_holo_mesh(use_cyan: bool) -> ArrayMesh:
	var key: StringName = &"prop:signage_holo_cyan" if use_cyan else &"prop:signage_holo_gold"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh

	# 2-surface UV-mapped backlit architectural Purdue wayfinding cabinet (NEVER touches hologram_ui.gdshader!)
	var st_frame: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_face: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Surface 0: Dark anodized perimeter cabinet bezel framing X in [0.19, 1.71], Y in [2.40, 4.72], Z in [-0.035, +0.035]
	var vc_f0: Color = _vc(0.62, 0.24, 0.0, 0.35)
	var vc_f1: Color = _vc(0.92, 0.10, 0.0, 0.35)
	ArchPrimitivesScript.add_box(st_frame, Vector3(0.95, 4.70, 0.0), Vector3(1.52, 0.06, 0.072), vc_f0, vc_f1)
	ArchPrimitivesScript.add_box(st_frame, Vector3(0.95, 2.42, 0.0), Vector3(1.52, 0.06, 0.072), vc_f0, vc_f1)
	ArchPrimitivesScript.add_box(st_frame, Vector3(0.21, 3.56, 0.0), Vector3(0.06, 2.22, 0.072), vc_f0, vc_f1)
	ArchPrimitivesScript.add_box(st_frame, Vector3(1.69, 3.56, 0.0), Vector3(0.06, 2.22, 0.072), vc_f0, vc_f1)
	# Internal backing core between faces (Z in [-0.030, +0.030]) so grazing views never see hollow gap
	ArchPrimitivesScript.add_box(st_frame, Vector3(0.95, 3.56, 0.0), Vector3(1.44, 2.22, 0.056), vc_f0, vc_f1)

	# Surface 1: Explicit upright left-to-right UV quads on front (+Z) and back (-Z) faces
	var x0: float = 0.23
	var x1: float = 1.67
	var y0: float = 2.45
	var y1: float = 4.67
	var zf: float = 0.036
	var vc_face := Color(1.0, 1.0, 1.0, 1.0)
	# Front face (+Z): viewed from +Z, x0 is left (u=0), x1 is right (u=1), y1 is top (v=0), y0 is bottom (v=1)
	_add_quad_explicit_uv(
		st_face,
		Vector3(x0, y0, zf), Vector2(0.0, 1.0),
		Vector3(x1, y0, zf), Vector2(1.0, 1.0),
		Vector3(x1, y1, zf), Vector2(1.0, 0.0),
		Vector3(x0, y1, zf), Vector2(0.0, 0.0),
		Vector3.BACK,
		vc_face
	)
	# Back face (-Z): viewed from -Z, x1 is left (u=0), x0 is right (u=1), y1 is top (v=0), y0 is bottom (v=1)
	_add_quad_explicit_uv(
		st_face,
		Vector3(x1, y0, -zf), Vector2(0.0, 1.0),
		Vector3(x0, y0, -zf), Vector2(1.0, 1.0),
		Vector3(x0, y1, -zf), Vector2(1.0, 0.0),
		Vector3(x1, y1, -zf), Vector2(0.0, 0.0),
		Vector3.FORWARD,
		vc_face
	)

	var tex_path: String = (
		"res://assets/textures/props/purdue_campus_signage_cyan.png"
		if use_cyan
		else "res://assets/textures/props/purdue_campus_signage_gold.png"
	)
	var sign_tex: Texture2D = _load_prop_texture_safe(tex_path)
	if sign_tex == null:
		sign_tex = _build_fallback_wayfinding_texture(use_cyan)

	var face_mat := StandardMaterial3D.new()
	face_mat.albedo_texture = sign_tex
	face_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	face_mat.emission_enabled = true
	face_mat.emission = Color(1.0, 1.0, 1.0, 1.0)
	face_mat.emission_texture = sign_tex
	face_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	face_mat.emission_energy_multiplier = 0.65
	face_mat.roughness = 0.22
	face_mat.metallic = 0.05
	face_mat.metallic_specular = 0.50
	face_mat.vertex_color_use_as_albedo = false

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_frame, MaterialLibraryScript.get_dark_metal(), mesh, false)
	ArchPrimitivesScript.commit_surface(st_face, face_mat, mesh, false)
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
		Rect2(-60.0, -152.0, 68.4, 38.0),    # HovdeHall (East wall X=+8.0; allows X[9.2,11.6] low plinth!)
	]


static func _get_infill_exclusion_rects() -> Array[Rect2]:
	if _infill_rects_loaded:
		return _cached_infill_rects
	_infill_rects_loaded = true
	_cached_infill_rects.clear()
	var infill_path: String = "res://procgen/CampusInfillBuilder.gd"
	if ResourceLoader.exists(infill_path):
		var s: Resource = load(infill_path)
		if s != null:
			var has_fn: bool = s.has_method(&"get_infill_exclusion_rects")
			if not has_fn and s is Script:
				has_fn = _script_has_method(s as Script, &"get_infill_exclusion_rects")
			if has_fn:
				var raw: Variant = s.call(&"get_infill_exclusion_rects")
				if raw is Array:
					for item: Variant in (raw as Array):
						if item is Rect2:
							_cached_infill_rects.append(item as Rect2)
	return _cached_infill_rects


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


static func _sample_surface_y(p2: Vector2) -> float:
	# Exact CampusLayoutGenerator elevation stack lookup so raised +0.120m sidewalks,
	# +0.025m Boss Plaza, +0.020m Malls, and +0.015m Roads never bury props.
	# 1. Raised Sidewalks (Y = +0.120m)
	if (
		(p2.x >= -390.0 and p2.x <= 390.0 and ((p2.y >= 273.0 and p2.y <= 275.75) or (p2.y >= 294.25 and p2.y <= 297.0)))
		or (p2.x >= -390.0 and p2.x <= 340.0 and ((p2.y >= -351.0 and p2.y <= -348.25) or (p2.y >= -331.75 and p2.y <= -329.0)))
		or (p2.y >= -329.0 and p2.y <= 273.0 and ((p2.x >= -195.0 and p2.x <= -192.25) or (p2.x >= -177.75 and p2.x <= -175.0)))
		or (p2.y >= -260.0 and p2.y <= 380.0 and ((p2.x >= 255.5 and p2.x <= 258.25) or (p2.x >= 271.75 and p2.x <= 274.5)))
		or (p2.x >= -380.0 and p2.x <= 120.0 and ((p2.y >= 346.0 and p2.y <= 348.75) or (p2.y >= 361.25 and p2.y <= 364.0)))
		or (p2.x >= -360.0 and p2.x <= -195.0 and ((p2.y >= -33.5 and p2.y <= -30.75) or (p2.y >= -19.25 and p2.y <= -16.5)))
	):
		return 0.120
	# Diagonal Northwestern Ave sidewalks (|d_perp| in [8.25, 11.0]) & roadbed (|d_perp| < 8.0)
	var nw_d: Vector2 = NW_LINE_B - NW_LINE_A
	var nw_l: float = nw_d.length()
	var nw_t: Vector2 = nw_d / nw_l
	var nw_n := Vector2(-nw_t.y, nw_t.x)
	var nw_rel: Vector2 = p2 - NW_LINE_A
	var nw_s: float = nw_rel.dot(nw_t)
	if nw_s >= 0.0 and nw_s <= nw_l:
		var dp: float = absf(nw_rel.dot(nw_n))
		if dp >= 8.25 and dp <= 11.0:
			return 0.120
		if dp < 8.0:
			return 0.022
	# 2. Bell Tower 90x90m Boss Plaza (Y = +0.025m)
	if absf(p2.x) <= 45.0 and absf(p2.y) <= 45.0:
		return 0.025
	# 2.5 Raised Curbed Campus Grass Quads (12 quads at Y = +0.060m, synchronized with CampusLayoutGenerator)
	if (
		(p2.x >= -56.0 and p2.x <= -15.0 and p2.y >= -238.0 and p2.y <= -158.0)
		or (p2.x >= -54.0 and p2.x <= -15.0 and p2.y >= -94.0 and p2.y <= -54.0)
		or (p2.x >= -96.0 and p2.x <= -58.0 and p2.y >= -46.0 and p2.y <= 38.0)
		or (p2.x >= 144.0 and p2.x <= 160.0 and p2.y >= 16.0 and p2.y <= 98.0)
		or (p2.x >= 80.0 and p2.x <= 158.0 and p2.y >= 106.0 and p2.y <= 182.0)
		or (p2.x >= -292.0 and p2.x <= -206.0 and p2.y >= 226.0 and p2.y <= 264.0)
		or (p2.x >= -294.0 and p2.x <= -246.0 and p2.y >= -320.0 and p2.y <= -252.0)
		or (p2.x >= -52.0 and p2.x <= 42.0 and p2.y >= -324.0 and p2.y <= -302.0)
		or (p2.x >= 68.0 and p2.x <= 152.0 and p2.y >= -324.0 and p2.y <= -302.0)
		or (p2.x >= -166.0 and p2.x <= -90.0 and p2.y >= 84.0 and p2.y <= 110.0)
		or (p2.x >= -166.0 and p2.x <= -90.0 and p2.y >= 178.0 and p2.y <= 218.0)
		or (p2.x >= 170.0 and p2.x <= 248.0 and p2.y >= -32.0 and p2.y <= 16.0)
	):
		return 0.060
	# 3. Memorial Mall Grass (Y = +0.030m)
	if p2.x >= -80.0 and p2.x <= 45.0 and p2.y >= 55.0 and p2.y <= 185.0:
		return 0.030
	# 4. Malls, Memorial Border Walks & Flush Brick Courtyard Plazas (Y = +0.020m)
	if (
		(p2.x >= -10.0 and p2.x <= 85.0 and p2.y >= -240.0 and p2.y <= -110.0)
		or (p2.x >= 59.0 and p2.x <= 71.0 and p2.y >= -110.0 and p2.y <= 180.0)
		or (p2.x >= -80.0 and p2.x <= 75.5 and p2.y >= 45.0 and p2.y <= 55.0)
		or (p2.x >= -84.0 and p2.x <= 49.0 and p2.y >= 55.0 and p2.y <= 189.0)
		or (p2.x >= -164.0 and p2.x <= -104.0 and p2.y >= -26.0 and p2.y <= 14.0)
		or (p2.x >= 86.0 and p2.x <= 162.0 and p2.y >= -139.0 and p2.y <= -74.0)
		or (p2.x >= 162.0 and p2.x <= 180.0 and p2.y >= -174.0 and p2.y <= -86.0)
		or (p2.x >= 76.0 and p2.x <= 246.0 and p2.y >= 188.0 and p2.y <= 210.0)
		or (p2.x >= -12.0 and p2.x <= 14.0 and p2.y >= 189.0 and p2.y <= 272.0)
	):
		return 0.020
	# 5. L1 Axis-Aligned Roads (Y = +0.015m)
	if _is_on_any_road(p2, 0.0):
		return 0.015
	# 6. L0 Ground Apron (Y = 0.000m)
	return 0.000


static func _resolve_contact_shadow_y(p2: Vector2) -> float:
	return _sample_surface_y(p2) + 0.008


static func _is_prop_spot_clear(
	p: Vector2,
	prop_radius: float,
	is_tall_visual: bool = false,
	allow_plaza_rim: bool = false,
	allow_outer_plaza: bool = false
) -> bool:
	if not p.is_finite():
		return false
	if absf(p.x) > 388.0 or absf(p.y) > 388.0:
		return false

	# 1. All 9 road/mall asphalt corridors & intersections
	if _is_on_any_road(p, prop_radius):
		return false

	# 2. Bell Tower 90x90m Boss Plaza: strict inner 22m PETE-OMEGA combat ring,
	#    4 cardinal avenues (|X|<13.5 or |Z|<13.5), 4 couplers (+-28,+-28 r=6m),
	#    Socket_BossSpawn (0,34 r=7.5m), VP07 cam-to-boss lane & SW VP01 sightline!
	if absf(p.x) < 44.5 and absf(p.y) < 44.5:
		if not allow_outer_plaza:
			return false
		if p.length() < (22.0 + prop_radius):
			return false
		if absf(p.x) < (13.5 + prop_radius) or absf(p.y) < (13.5 + prop_radius):
			return false
		for cx_c: float in [-28.0, 28.0]:
			for cz_c: float in [-28.0, 28.0]:
				if p.distance_to(Vector2(cx_c, cz_c)) < (6.0 + prop_radius):
					return false
		if p.distance_to(Vector2(0.0, 34.0)) < (7.5 + prop_radius):
			return false
		if absf(p.x) < (14.0 + prop_radius) and p.y >= 0.0 and p.y <= 36.0:
			return false
		# Keep SW VP01 sightline around (-19.5,+36.5) 100% open
		if p.x >= -29.0 and p.x <= -10.0 and p.y >= 28.0 and p.y <= 45.0:
			return false
		# Clear Bell Tower Plaza perimeter waist walls (|w| = 44.7m)
		if absf(p.x) > (43.8 - minf(prop_radius, 1.4)) or absf(p.y) > (43.8 - minf(prop_radius, 1.4)):
			return false
	if not allow_plaza_rim and not allow_outer_plaza and absf(p.x) < 46.0 and absf(p.y) < 46.0:
		return false
	if (absf(p.x) < 12.0 and absf(p.y) < 52.0) or (absf(p.y) < 12.0 and absf(p.x) < 52.0):
		return false

	# 3. Engineering Fountain basin & Cryo-Regulator Pylons (r=25.5m @ (35,-175))
	if p.distance_to(Vector2(35.0, -175.0)) < (25.5 + prop_radius):
		return false

	# 4. Canonical Memorial Mall open grass quad (CampusLayoutGenerator.MEMORIAL_MALL_BOUNDS: [-80,+45] x [+55,+185])
	if p.x > (-80.0 - prop_radius) and p.x < (45.0 + prop_radius) and p.y > (55.0 - prop_radius) and p.y < (185.0 + prop_radius):
		return false

	# 5. All 12 synchronized landmark footprints + Knoy Garage Bay (r=16m) + dynamic M_DENSITY infill sync
	if p.distance_to(Vector2(250.0, -140.0)) < (16.0 + prop_radius):
		return false
	for rect: Rect2 in _get_landmark_exclusion_rects():
		if rect.grow(prop_radius).has_point(p):
			return false
	# CampusInfillBuilder rects are already pre-padded (+2.5m buildings / +1.0m walls); add compact prop margin.
	var infill_pad: float = minf(prop_radius, 0.85)
	for infill_rect: Rect2 in _get_infill_exclusion_rects():
		if infill_rect.grow(infill_pad).has_point(p):
			return false

	# 6. All 16 Blue-Light Callboxes (>= 5.0m) & all 6 Steam Tunnel Hatches (>= 4.5m)
	for cb: Vector3 in SchemasScript.CALLBOX_POSITIONS:
		if p.distance_to(Vector2(cb.x, cb.z)) < (5.0 + prop_radius):
			return false
	for h_val: Variant in SchemasScript.STEAM_HATCH_POSITIONS.values():
		var hp: Vector3 = h_val as Vector3
		if p.distance_to(Vector2(hp.x, hp.z)) < (4.5 + prop_radius):
			return false

	# 7. Mission Coronas, 4 Vehicle Spawns (r>=5.5m), 6 Dynamic Props (r>=4.0m), BHEE Door & M01 Corona
	var vehicle_spawns: Array[Vector2] = [
		Vector2(145.0, -138.0),   # Vehicle_SpinScooter
		Vector2(238.0, -96.0),    # Vehicle_TurboGator
		Vector2(-304.0, 289.0),   # Vehicle_InterceptorEV
		Vector2(160.0, 204.0),    # Vehicle_BoilermakerSpecial
	]
	for vs: Vector2 in vehicle_spawns:
		if p.distance_to(vs) < (5.5 + prop_radius):
			return false

	var dynamic_props: Array[Vector2] = [
		Vector2(155.0, -142.0),
		Vector2(71.0, -60.0),
		Vector2(71.0, 20.0),
		Vector2(80.0, -145.0),
		Vector2(-193.0, 240.0),
		Vector2(242.0, -122.0),
	]
	for dp: Vector2 in dynamic_props:
		if p.distance_to(dp) < (4.0 + prop_radius):
			return false

	if p.distance_to(Vector2(145.0, -143.0)) < (4.5 + prop_radius):  # SecurityDoor_BHEE_007B
		return false
	if p.distance_to(Vector2(145.0, -155.0)) < (5.0 + prop_radius):  # M01 Corona
		return false
	if p.distance_to(Vector2(135.0, -145.0)) < (4.5 + prop_radius):  # HATCH_BHEE
		return false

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

	# 8. VP01-VP15 Hero Visual Showcase Sightlines, Free-Roam Spawn, Stunt Jumps & Target Gallery
	# Free-Roam Spawn (0, 82) & VP05 (0, 72) clear approach
	if p.distance_to(Vector2(0.0, 82.0)) < (6.5 + prop_radius):
		return false
	# VP09 camera (252.28, -130.86) & Torque (249.6, -129.0); VP10/VP15 camera (28, 48)
	if p.distance_to(Vector2(252.28, -130.86)) < (5.5 + prop_radius):
		return false
	if p.distance_to(Vector2(249.6, -129.0)) < (5.5 + prop_radius):
		return false
	if p.distance_to(Vector2(28.0, 48.0)) < (5.5 + prop_radius):
		return false
	# Target Gallery (296, -141) & 6 Stunt Jump ramps
	if Rect2(280.0, -166.0, 34.0, 50.0).grow(prop_radius).has_point(p):
		return false
	var stunt_jumps: Array[Vector2] = [
		Vector2(138.0, 355.0),
		Vector2(260.0, -310.0),
		Vector2(-155.0, -252.0),
		Vector2(-55.0, 217.5),
		Vector2(-320.0, 130.0),
		Vector2(334.0, -128.0),
	]
	for sj: Vector2 in stunt_jumps:
		if p.distance_to(sj) < (8.0 + prop_radius):
			return false
	# VP01 camera (-34, 6.8, 52) -> (0, 26, 0)
	if p.distance_to(Vector2(-34.0, 52.0)) < (8.0 + prop_radius):
		return false
	if is_tall_visual and p.x >= -38.0 and p.x <= 10.0 and p.y >= 42.0 and p.y <= 60.0:
		return false
	# VP02 camera (-42, 1.35, 285) -> Interceptor (-27.5, 282.8) -> (55, 283)
	if p.distance_to(Vector2(-42.0, 285.0)) < (7.5 + prop_radius):
		return false
	if p.x >= -48.0 and p.x <= -14.0 and p.y >= 272.0 and p.y <= 298.0:
		# Preserve canonical VP02 left-sidewalk warm reflection HeroLamp at (-18.0, 274.2) only
		if not (allow_plaza_rim and p.distance_to(Vector2(-18.0, 274.2)) < 0.75):
			return false
	# VP03 camera (22, 3.8, -114) -> Hovde & Fountain (14, 7.2, -164)
	# Reconciled narrow Hovde<->Fountain corridor X[+13,+33], Z[-152,-120] leaves Hovde East plinth
	# X[+9.2,+11.6] and East Mall islands X[+48,+76] open for low props while blocking tall visuals across X[8,46].
	if p.distance_to(Vector2(22.0, -114.0)) < (7.5 + prop_radius):
		return false
	if p.x >= 13.0 and p.x <= 33.0 and p.y >= -152.0 and p.y <= -120.0:
		return false
	if is_tall_visual and p.x >= 8.0 and p.x <= 46.0 and p.y >= -178.0 and p.y <= -106.0:
		return false
	# VP04 player FP (36, 42) & VP06 (28, 36)
	if p.distance_to(Vector2(36.0, 42.0)) < (7.5 + prop_radius):
		return false
	if p.distance_to(Vector2(28.0, 36.0)) < (7.0 + prop_radius):
		return false
	# VP08 Expanded Professor Witt BHEE Hub Bubble: r >= 8.0m + prop_radius around (141.0, -149.2)
	if p.distance_to(WITT_HUB_EXCLUSION_POS) < (8.0 + prop_radius):
		return false
	# VP08 Witt -> Bell Tower Sightline Corridor for tall visuals (perp dist < 11.0m for t in [0.08, 0.82])
	if is_tall_visual:
		var seg_a: Vector2 = WITT_HUB_EXCLUSION_POS
		var seg_ab: Vector2 = Vector2.ZERO - seg_a
		var ab_len_sq: float = seg_ab.length_squared()
		if ab_len_sq > 1e-4:
			var t_proj: float = (p - seg_a).dot(seg_ab) / ab_len_sq
			if t_proj >= 0.08 and t_proj <= 0.82:
				var closest_pt: Vector2 = seg_a + seg_ab * t_proj
				if p.distance_to(closest_pt) < 11.0:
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
	# Refresh dynamic infill exclusion sync once per campus prop build.
	_infill_rects_loaded = false

	var root := Node3D.new()
	root.name = "CampusProps"
	root.position = Vector3.ZERO

	# Collect per-category validated transforms
	var lamp_xforms: Array[Transform3D] = []
	var hero_light_specs: Array[Dictionary] = []
	var lamp_banner_xforms: Array[Transform3D] = []
	var tree_xforms: Array[Transform3D] = []
	var tree_col_pos: Array[Vector3] = []
	var bike_xforms: Array[Transform3D] = []
	var bench_xforms: Array[Transform3D] = []
	var gantry_xforms: Array[Transform3D] = []
	var barricade_xforms: Array[Transform3D] = []
	var signage_stanchion_xforms: Array[Transform3D] = []
	var signage_gold_xforms: Array[Transform3D] = []
	var signage_cyan_xforms: Array[Transform3D] = []

	# Grounded campus storytelling & M_DENSITY world-fill prop arrays
	var planter_xforms: Array[Transform3D] = []
	var seating_wall_xforms: Array[Transform3D] = []
	var hedge_xforms: Array[Transform3D] = []
	var kiosk_xforms: Array[Transform3D] = []
	var railing_xforms: Array[Transform3D] = []
	var sedan_xforms: Array[Transform3D] = []
	var sedan_colors: Array[Color] = []
	var sedan_light_xforms: Array[Transform3D] = []
	var signal_xforms: Array[Transform3D] = []
	var shelter_xforms: Array[Transform3D] = []
	var bin_xforms: Array[Transform3D] = []
	var bollard_xforms: Array[Transform3D] = []
	var hydrant_xforms: Array[Transform3D] = []
	var cabinet_xforms: Array[Transform3D] = []
	var newsbox_xforms: Array[Transform3D] = []
	var cone_xforms: Array[Transform3D] = []
	var storm_grate_xforms: Array[Transform3D] = []
	var leaf_xforms: Array[Transform3D] = []
	var checkpoint_xforms: Array[Transform3D] = []
	var archway_xforms: Array[Transform3D] = []
	var scooter_xforms: Array[Transform3D] = []

	var is_clear_fn := Callable(PropBuilder, &"_is_prop_spot_clear")
	var sample_y_fn := Callable(PropBuilder, &"_sample_surface_y")

	# 1. Streetlamps (22-28m cadence) + 76 distance-faded non-shadow OmniLight3Ds + Twin Lamp Banners
	_populate_streetlamps_and_hero_lights(lamp_xforms, hero_light_specs)
	PropDensityPopulatorScript.populate_density_lamps(lamp_xforms, is_clear_fn, sample_y_fn)
	PropDensityPopulatorScript.populate_lamp_banners(lamp_banner_xforms, lamp_xforms)

	# 1B. 6 AURELIUS Checkpoints, 5 Campus District Archways & 48 Parked Spin Scooters (8 corrals)
	PropDensityPopulatorScript.populate_checkpoints(checkpoint_xforms, barricade_xforms, cone_xforms, sample_y_fn)
	PropDensityPopulatorScript.populate_district_archways(archway_xforms)
	PropDensityPopulatorScript.populate_scooter_corrals(scooter_xforms, sample_y_fn)

	# 2. Hero VP01 / VP03 / VP08 Plaza Framing Islands FIRST so general trees wrap cleanly around them
	PropDensityPopulatorScript.populate_plaza_framing_islands(
		seating_wall_xforms,
		planter_xforms,
		hedge_xforms,
		bench_xforms,
		railing_xforms,
		bin_xforms,
		leaf_xforms,
		lamp_xforms,
		tree_xforms,
		is_clear_fn,
		sample_y_fn
	)

	# 3. Mature Botanical Oaks (~2.8x -> ~440-470, capped <= 14 in VP05 center frustum, 24m State St cadence)
	_populate_campus_trees(tree_xforms, tree_col_pos, lamp_xforms, planter_xforms, seating_wall_xforms, bench_xforms)

	# 4. Transit Shelters, Traffic Signals, Gantries, Barricades & Signage
	_populate_bus_shelters(shelter_xforms, lamp_xforms, tree_xforms)
	_populate_traffic_signals(signal_xforms, lamp_xforms)
	_populate_traffic_gantries(gantry_xforms)
	_populate_cyber_barricades(barricade_xforms, lamp_xforms)
	_populate_holo_signage(signage_stanchion_xforms, signage_gold_xforms, signage_cyan_xforms, lamp_xforms, tree_xforms)

	# 5. Bike Racks (w/ bikes, VP03 foreground strictly banned!), Benches & Warm Backlit Campus Kiosks
	_populate_bike_racks_and_benches(bike_xforms, bench_xforms, lamp_xforms, tree_xforms, planter_xforms, seating_wall_xforms)
	PropDensityPopulatorScript.populate_campus_kiosks(
		kiosk_xforms,
		lamp_xforms,
		tree_xforms,
		shelter_xforms,
		planter_xforms,
		bench_xforms,
		is_clear_fn,
		sample_y_fn
	)

	# 6. Double-Curb Parked Sedans (~84, .srgb_to_linear() palette) + Subtle Parking Lights (~38%)
	_populate_parked_sedans(sedan_xforms, sedan_colors, lamp_xforms, tree_xforms, shelter_xforms)
	PropDensityPopulatorScript.populate_parked_sedan_lights(sedan_light_xforms, sedan_xforms)

	# 7. Remaining Planters, Seating Walls, Hedges, Railings, Bins, Bollards, Cones, Street Clutter, Grates & Leaves
	_populate_planter_beds(planter_xforms, lamp_xforms, tree_xforms, bench_xforms, bike_xforms, shelter_xforms, signage_stanchion_xforms)
	PropDensityPopulatorScript.populate_seating_walls_and_hedges(
		seating_wall_xforms,
		hedge_xforms,
		planter_xforms,
		bench_xforms,
		lamp_xforms,
		tree_xforms,
		shelter_xforms,
		is_clear_fn,
		sample_y_fn
	)
	_populate_wrought_railings(railing_xforms, lamp_xforms, tree_xforms, bench_xforms, planter_xforms)
	_populate_trash_bins(bin_xforms, lamp_xforms, bench_xforms, shelter_xforms, planter_xforms, kiosk_xforms)
	_populate_bollards(bollard_xforms, lamp_xforms, planter_xforms, railing_xforms)
	_populate_caution_cones(cone_xforms, barricade_xforms, lamp_xforms)
	PropDensityPopulatorScript.populate_street_edge_clutter(
		hydrant_xforms,
		cabinet_xforms,
		newsbox_xforms,
		lamp_xforms,
		tree_xforms,
		shelter_xforms,
		signal_xforms,
		sedan_xforms,
		planter_xforms,
		bench_xforms,
		kiosk_xforms,
		is_clear_fn,
		sample_y_fn
	)
	_populate_storm_drain_grates(storm_grate_xforms)
	_populate_wet_autumn_leaves(leaf_xforms, tree_xforms, storm_grate_xforms, planter_xforms, hedge_xforms)

	# Populate exported deterministic lantern & storm-drain steam coordinate caches
	_cached_all_lantern_positions.clear()
	for l_xf: Transform3D in lamp_xforms:
		_cached_all_lantern_positions.append(l_xf * Vector3(0.0, 5.10, 0.95))
	_cached_hero_lantern_positions.clear()
	for h_spec: Dictionary in hero_light_specs:
		_cached_hero_lantern_positions.append(h_spec["pos"] as Vector3)
	_cached_storm_drain_steam_positions = HERO_STORM_DRAIN_STEAM_POSITIONS.duplicate()

	# 1. Streetlamps (8x8 grid, 100m cells -> half-diag 70.7m; vis=175m -> >=104m guaranteed!) + Twin Banners + 76 Non-Shadow Lights + Mie Cones/Halos/Pools
	_create_grid_8x8_mmi(root, "StreetlampsMMI", _get_streetlamp_mesh(), lamp_xforms, false, false, 175.0, 16.0)
	_create_grid_8x8_mmi(root, "LampBannersMMI", PropDensityPopulatorScript.get_lamp_banner_mesh(), lamp_banner_xforms, false, false, 150.0, 14.0)
	_create_hero_omni_lights(root, hero_light_specs)
	_build_streetlamp_atmosphere_mmis(root, lamp_xforms)

	# 2. Botanical Campus Trees MultiMesh (8x8 spatial grid, vis=165m -> >=94m guaranteed, cast_shadow=OFF, GI_DISABLED)
	_create_grid_8x8_mmi(root, "CampusTreesMMI", _get_tree_mesh(), tree_xforms, false, false, 165.0, 16.0)

	# 3. Bike Racks w/ Bikes, Scrolled Campus Benches & 48 Parked Spin Scooters (8x8 grids, >=74m guaranteed)
	_create_grid_8x8_mmi(root, "BikeRacksMMI", _get_bike_rack_mesh(), bike_xforms, false, false, 145.0, 14.0)
	_create_grid_8x8_mmi(root, "CampusBenchesMMI", _get_bench_mesh(), bench_xforms, false, false, 145.0, 14.0)
	_create_grid_8x8_mmi(root, "ParkedScootersMMI", PropDensityPopulatorScript.get_parked_scooter_mesh(), scooter_xforms, false, false, 145.0, 14.0)

	# 4. Traffic Signal Gantries, Hooded Traffic Signals, 6 AURELIUS Checkpoints & 5 District Archways (8x8 grids, >=114m..134m guaranteed)
	_create_grid_8x8_mmi(root, "TrafficGantriesMMI", _get_traffic_gantry_mesh(), gantry_xforms, false, false, 195.0, 16.0)
	_create_grid_8x8_mmi(root, "TrafficSignalsMMI", _get_traffic_signal_mesh(), signal_xforms, false, false, 185.0, 16.0)
	_create_grid_8x8_mmi(root, "CheckpointGatesMMI", PropDensityPopulatorScript.get_checkpoint_gate_mesh(), checkpoint_xforms, false, false, 205.0, 18.0)
	_create_grid_8x8_mmi(root, "DistrictArchwaysMMI", PropDensityPopulatorScript.get_district_archway_mesh(), archway_xforms, false, false, 205.0, 18.0)

	# 5. Cyber-Corrupted Roadblock Barricades (8x8, GI_DISABLED, >=84m guaranteed)
	_create_grid_8x8_mmi(root, "CyberBarricadesMMI", _get_barricade_mesh(), barricade_xforms, false, false, 155.0, 14.0)

	# 6. 6 Physical Iron Steam Tunnel Grates (exact Schemas.STEAM_HATCH_POSITIONS)
	_build_all_steam_grates(root)

	# 7. Backlit Architectural Purdue Wayfinding Signage (8x8 grid, >=114m guaranteed)
	_create_grid_8x8_mmi(root, "SignageStanchionsMMI", _get_signage_stanchion_mesh(), signage_stanchion_xforms, false, false, 185.0, 16.0)
	_create_grid_8x8_mmi(root, "SignageHoloGoldMMI", _get_signage_holo_mesh(false), signage_gold_xforms, false, false, 185.0, 16.0)
	_create_grid_8x8_mmi(root, "SignageHoloCyanMMI", _get_signage_holo_mesh(true), signage_cyan_xforms, false, false, 185.0, 16.0)

	# 8. Grounded 8x8 Spatial-Grid Campus Density & Storytelling Props (ALL cast_shadow = OFF, zero AABB pop-in)
	_create_grid_8x8_mmi(root, "PlanterBedsMMI", _get_planter_bed_mesh(), planter_xforms, false, false, 155.0, 14.0)
	_create_grid_8x8_mmi(root, "HedgeClustersMMI", PropDensityPopulatorScript.get_hedge_cluster_mesh(), hedge_xforms, false, false, 145.0, 14.0)
	_create_grid_8x8_mmi(root, "SeatingWallsMMI", PropDensityPopulatorScript.get_seating_wall_mesh(), seating_wall_xforms, false, false, 155.0, 14.0)
	_create_grid_8x8_mmi(root, "CampusKiosksMMI", PropDensityPopulatorScript.get_campus_kiosk_mesh(), kiosk_xforms, false, false, 160.0, 14.0)
	_create_grid_8x8_mmi(root, "ParkedSedansMMI", _get_parked_sedan_mesh(), sedan_xforms, false, false, 160.0, 14.0, true, sedan_colors)
	_create_grid_8x8_mmi(root, "ParkedSedanLightsMMI", PropDensityPopulatorScript.get_parked_sedan_lights_mesh(), sedan_light_xforms, false, false, 160.0, 14.0)
	_create_grid_8x8_mmi(root, "BusSheltersMMI", _get_bus_shelter_mesh(), shelter_xforms, false, false, 185.0, 16.0)
	_create_grid_8x8_mmi(root, "WroughtRailingsMMI", _get_wrought_railing_mesh(), railing_xforms, false, false, 145.0, 14.0)
	_create_grid_8x8_mmi(root, "TrashBinsMMI", _get_trash_bin_mesh(), bin_xforms, false, false, 145.0, 14.0)
	_create_grid_8x8_mmi(root, "BollardsMMI", _get_bollard_mesh(), bollard_xforms, false, false, 145.0, 14.0)
	_create_grid_8x8_mmi(root, "FireHydrantsMMI", PropDensityPopulatorScript.get_fire_hydrant_mesh(), hydrant_xforms, false, false, 140.0, 14.0)
	_create_grid_8x8_mmi(root, "UtilityCabinetsMMI", PropDensityPopulatorScript.get_utility_cabinet_mesh(), cabinet_xforms, false, false, 175.0, 16.0)
	_create_grid_8x8_mmi(root, "NewspaperBoxesMMI", PropDensityPopulatorScript.get_newspaper_box_mesh(), newsbox_xforms, false, false, 140.0, 14.0)
	_create_grid_8x8_mmi(root, "CautionConesMMI", _get_caution_cone_mesh(), cone_xforms, false, false, 130.0, 14.0)
	_create_grid_8x8_mmi(root, "StormDrainGratesMMI", _get_storm_grate_mesh(), storm_grate_xforms, false, false, 135.0, 14.0)
	_create_grid_8x8_mmi(root, "WetAutumnLeavesMMI", _get_wet_leaves_mesh(), leaf_xforms, false, false, 120.0, 12.0)

	# 9. Grounded Urban Contact AO Shadows (8x8 grid, vis = 150m, full static prop + scooter + callbox + coupler coverage)
	_build_contact_shadows_mmi(
		root,
		sedan_xforms,
		bench_xforms,
		planter_xforms,
		shelter_xforms,
		bike_xforms,
		barricade_xforms,
		bin_xforms,
		bollard_xforms,
		lamp_xforms,
		signal_xforms,
		signage_stanchion_xforms,
		tree_xforms,
		seating_wall_xforms,
		hedge_xforms,
		kiosk_xforms,
		hydrant_xforms,
		cabinet_xforms,
		newsbox_xforms,
		scooter_xforms
	)

	# 10. Compound Jolt WORLD_STATIC (0x01 / 0x00) StaticBody3D Colliders (all CollisionShape3D.scale == ONE)
	_build_compound_colliders(
		root,
		lamp_xforms,
		tree_col_pos,
		bike_xforms,
		bench_xforms,
		gantry_xforms,
		barricade_xforms,
		signage_stanchion_xforms,
		planter_xforms,
		shelter_xforms,
		railing_xforms,
		sedan_xforms,
		signal_xforms,
		seating_wall_xforms,
		kiosk_xforms,
		cabinet_xforms,
		newsbox_xforms,
		hydrant_xforms,
		checkpoint_xforms,
		archway_xforms,
		scooter_xforms
	)

	# Mirror deterministic coordinate handoffs onto CampusProps root metadata
	root.set_meta(&"hero_lantern_positions", _cached_hero_lantern_positions.duplicate())
	root.set_meta(&"all_lantern_positions", _cached_all_lantern_positions.duplicate())
	root.set_meta(&"storm_drain_steam_positions", _cached_storm_drain_steam_positions.duplicate())

	return root


static func _create_mmi(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	xforms: Array[Transform3D],
	cast_shadows: bool,
	use_static_gi: bool,
	vis_range_end: float = 0.0,
	vis_margin: float = 18.0,
	use_colors: bool = false,
	colors: Array[Color] = [],
	use_custom_data: bool = false,
	custom_data: Array[Color] = []
) -> MultiMeshInstance3D:
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.layers = 2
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
	if vis_range_end > 0.0:
		mmi.visibility_range_end = vis_range_end
		mmi.visibility_range_end_margin = vis_margin
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = use_colors
	mm.use_custom_data = use_custom_data
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i: int in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
		if use_colors and i < colors.size():
			mm.set_instance_color(i, colors[i])
		if use_custom_data and i < custom_data.size():
			mm.set_instance_custom_data(i, custom_data[i])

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
	vis_range_end: float = 260.0,
	vis_margin: float = 20.0,
	use_colors: bool = false,
	colors: Array[Color] = []
) -> Node3D:
	var group := Node3D.new()
	group.name = node_name
	parent.add_child(group)

	var q_xforms: Array[Array] = [[], [], [], []]
	var q_colors: Array[Array] = [[], [], [], []]
	const Q_NAMES: Array[String] = ["NW", "NE", "SW", "SE"]
	for i: int in range(xforms.size()):
		var xf: Transform3D = xforms[i]
		var qi: int = (0 if xf.origin.x < 0.0 else 1) if xf.origin.z < 0.0 else (2 if xf.origin.x < 0.0 else 3)
		(q_xforms[qi] as Array).append(xf)
		if use_colors and i < colors.size():
			(q_colors[qi] as Array).append(colors[i])

	for qi: int in range(4):
		var raw_x: Array = q_xforms[qi] as Array
		if raw_x.is_empty():
			continue
		var typed_x: Array[Transform3D] = []
		typed_x.assign(raw_x)
		var typed_c: Array[Color] = []
		if use_colors:
			typed_c.assign(q_colors[qi] as Array)
		_create_mmi(
			group,
			"%s_%s" % [node_name, Q_NAMES[qi]],
			mesh,
			typed_x,
			cast_shadows,
			use_static_gi,
			vis_range_end,
			vis_margin,
			use_colors,
			typed_c
		)
	return group


static func _create_grid_2x2_mmi(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	xforms: Array[Transform3D],
	cast_shadows: bool,
	use_static_gi: bool,
	vis_range_end: float = 130.0,
	vis_margin: float = 14.0,
	use_colors: bool = false,
	colors: Array[Color] = [],
	use_custom_data: bool = false,
	custom_data: Array[Color] = []
) -> Node3D:
	var group := Node3D.new()
	group.name = node_name
	parent.add_child(group)

	var cell_x: Array[Array] = [[], [], [], []]
	var cell_c: Array[Array] = [[], [], [], []]
	var cell_u: Array[Array] = [[], [], [], []]

	for i: int in range(xforms.size()):
		var xf: Transform3D = xforms[i]
		var cx: int = 0 if xf.origin.x < 0.0 else 1
		var cz: int = 0 if xf.origin.z < 0.0 else 1
		var idx: int = cz * 2 + cx
		(cell_x[idx] as Array).append(xf)
		if use_colors and i < colors.size():
			(cell_c[idx] as Array).append(colors[i])
		if use_custom_data and i < custom_data.size():
			(cell_u[idx] as Array).append(custom_data[i])

	for cz: int in range(2):
		for cx: int in range(2):
			var idx: int = cz * 2 + cx
			var raw_x: Array = cell_x[idx] as Array
			if raw_x.is_empty():
				continue
			var typed_x: Array[Transform3D] = []
			typed_x.assign(raw_x)
			var typed_c: Array[Color] = []
			if use_colors:
				typed_c.assign(cell_c[idx] as Array)
			var typed_u: Array[Color] = []
			if use_custom_data:
				typed_u.assign(cell_u[idx] as Array)
			_create_mmi(
				group,
				"%s_q%d_%d" % [node_name, cx, cz],
				mesh,
				typed_x,
				cast_shadows,
				use_static_gi,
				vis_range_end,
				vis_margin,
				use_colors,
				typed_c,
				use_custom_data,
				typed_u
			)
	return group


static func _create_grid_4x4_mmi(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	xforms: Array[Transform3D],
	cast_shadows: bool,
	use_static_gi: bool,
	vis_range_end: float = 160.0,
	vis_margin: float = 18.0,
	use_colors: bool = false,
	colors: Array[Color] = [],
	use_custom_data: bool = false,
	custom_data: Array[Color] = []
) -> Node3D:
	var group := Node3D.new()
	group.name = node_name
	parent.add_child(group)

	var cell_x: Array[Array] = []
	var cell_c: Array[Array] = []
	var cell_u: Array[Array] = []
	cell_x.resize(16)
	cell_c.resize(16)
	cell_u.resize(16)
	for ci: int in range(16):
		cell_x[ci] = []
		cell_c[ci] = []
		cell_u[ci] = []

	for i: int in range(xforms.size()):
		var xf: Transform3D = xforms[i]
		var cx: int = clampi(int(floor((xf.origin.x + 400.0) / 200.0)), 0, 3)
		var cz: int = clampi(int(floor((xf.origin.z + 400.0) / 200.0)), 0, 3)
		var idx: int = cz * 4 + cx
		(cell_x[idx] as Array).append(xf)
		if use_colors and i < colors.size():
			(cell_c[idx] as Array).append(colors[i])
		if use_custom_data and i < custom_data.size():
			(cell_u[idx] as Array).append(custom_data[i])

	for cz: int in range(4):
		for cx: int in range(4):
			var idx: int = cz * 4 + cx
			var raw_x: Array = cell_x[idx] as Array
			if raw_x.is_empty():
				continue
			var typed_x: Array[Transform3D] = []
			typed_x.assign(raw_x)
			var typed_c: Array[Color] = []
			if use_colors:
				typed_c.assign(cell_c[idx] as Array)
			var typed_u: Array[Color] = []
			if use_custom_data:
				typed_u.assign(cell_u[idx] as Array)
			_create_mmi(
				group,
				"%s_c%d_%d" % [node_name, cx, cz],
				mesh,
				typed_x,
				cast_shadows,
				use_static_gi,
				vis_range_end,
				vis_margin,
				use_colors,
				typed_c,
				use_custom_data,
				typed_u
			)
	return group


static func _create_grid_8x8_mmi(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	xforms: Array[Transform3D],
	cast_shadows: bool,
	use_static_gi: bool,
	vis_range_end: float = 200.0,
	vis_margin: float = 18.0,
	use_colors: bool = false,
	colors: Array[Color] = [],
	use_custom_data: bool = false,
	custom_data: Array[Color] = []
) -> Node3D:
	var group := Node3D.new()
	group.name = node_name
	parent.add_child(group)

	if mesh == null or xforms.is_empty():
		return group

	var cell_x: Array[Array] = []
	var cell_c: Array[Array] = []
	var cell_u: Array[Array] = []
	cell_x.resize(64)
	cell_c.resize(64)
	cell_u.resize(64)
	for ci: int in range(64):
		cell_x[ci] = []
		cell_c[ci] = []
		cell_u[ci] = []

	for i: int in range(xforms.size()):
		var xf: Transform3D = xforms[i]
		var cx: int = clampi(int(floor((xf.origin.x + 400.0) / 100.0)), 0, 7)
		var cz: int = clampi(int(floor((xf.origin.z + 400.0) / 100.0)), 0, 7)
		var idx: int = cz * 8 + cx
		(cell_x[idx] as Array).append(xf)
		if use_colors and i < colors.size():
			(cell_c[idx] as Array).append(colors[i])
		if use_custom_data and i < custom_data.size():
			(cell_u[idx] as Array).append(custom_data[i])

	for cz: int in range(8):
		for cx: int in range(8):
			var idx: int = cz * 8 + cx
			var raw_x: Array = cell_x[idx] as Array
			if raw_x.is_empty():
				continue
			var typed_x: Array[Transform3D] = []
			typed_x.assign(raw_x)
			var typed_c: Array[Color] = []
			if use_colors:
				typed_c.assign(cell_c[idx] as Array)
			var typed_u: Array[Color] = []
			if use_custom_data:
				typed_u.assign(cell_u[idx] as Array)
			_create_mmi(
				group,
				"%s_c%d_%d" % [node_name, cx, cz],
				mesh,
				typed_x,
				cast_shadows,
				use_static_gi,
				vis_range_end,
				vis_margin,
				use_colors,
				typed_c,
				use_custom_data,
				typed_u
			)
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
	var sy: float = _sample_surface_y(p2)
	lamps.append(_xf_yaw(Vector3(p2.x, sy, p2.y), yaw_rad))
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
		[Vector2(-45.5, 16.0), PI * 0.5, 2.55, 17.5, warm_tungsten, 1.60, 0.65],
		[Vector2(45.5, 16.0), -PI * 0.5, 2.55, 17.5, warm_tungsten, 1.60, 0.65],
		[Vector2(-34.0, -45.5), 0.0, 2.55, 17.5, warm_tungsten, 1.60, 0.65],
		[Vector2(34.0, -45.5), 0.0, 2.55, 17.5, warm_tungsten, 1.60, 0.65],
		[Vector2(-45.5, 34.0), PI * 0.5, 2.55, 17.5, warm_tungsten, 1.60, 0.65],
		[Vector2(-45.5, -34.0), PI * 0.5, 2.55, 17.5, warm_tungsten, 1.60, 0.65],
		[Vector2(45.5, 34.0), -PI * 0.5, 2.55, 17.5, warm_tungsten, 1.60, 0.65],
		[Vector2(45.5, -34.0), -PI * 0.5, 2.55, 17.5, warm_tungsten, 1.60, 0.65],
		[Vector2(-22.0, 44.6), PI, 2.55, 20.0, warm_tungsten, 1.60, 0.65],
		[Vector2(22.0, 44.6), PI, 2.55, 20.0, warm_tungsten, 1.60, 0.65],
		# State St Wet-Asphalt SSR Showcase Strip (N=16.0m < 16.15m SN infill; S=15.0m < 15.15m SS infill -> 0.00m facade overlap!)
		[Vector2(-18.0, 274.2), 0.0, 3.10, 16.0, warm_sodium, 1.45, 0.65],
		[Vector2(12.0, 295.8), PI, 3.10, 15.0, warm_sodium, 1.45, 0.65],
		[Vector2(42.0, 274.2), 0.0, 3.10, 16.0, warm_sodium, 1.45, 0.65],
		[Vector2(72.0, 295.8), PI, 3.10, 15.0, warm_sodium, 1.45, 0.65],
		# Engineering Mall & Hovde Approach (4 lights -> VP03 Hovde + Cryo-Fog backlight; (78,-140) clears DynamicProp (80,-145) >= 5.3m!)
		[Vector2(-6.0, -110.5), 0.0, 2.50, 20.0, warm_tungsten, 1.60, 0.65],
		[Vector2(78.0, -140.0), -PI * 0.5, 2.50, 20.0, warm_tungsten, 1.60, 0.65],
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
		[Vector2(55.5, 37.0), PI * 0.5, 2.45, 16.5, warm_tungsten, 1.60, 0.65, 52.0, 16.0],
		[Vector2(74.5, -5.0), -PI * 0.5, 2.45, 20.0, warm_tungsten, 1.60, 0.65],
		[Vector2(55.5, 16.0), PI * 0.5, 2.45, 16.5, warm_tungsten, 1.60, 0.65, 52.0, 16.0],
		# VP08 BHEE Mid-Ground Warm Walkway Pools (max 2 non-shadow OmniLight3Ds, fade 48-60m -> 100% culled at VP05!)
		[Vector2(118.0, -124.0), PI * 0.25, 2.30, 19.0, warm_tungsten, 1.60, 0.55, 48.0, 12.0],
		[Vector2(96.0, -86.0), -PI * 0.25, 2.30, 19.0, warm_tungsten, 1.60, 0.55, 48.0, 12.0],
		# --- 46 Expanded Distance-Faded Non-Shadow Pools (total 76; fade_begin=44m, fade_len=18m, vol_fog=0.0 -> zero froxel bloat, 100% warm surface pools!) ---
		# BHEE Courtyard & Knoy / MSEE (6 pools)
		[Vector2(132.0, -135.0), 0.0, 2.35, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		[Vector2(158.0, -130.0), PI, 2.35, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		[Vector2(174.0, -110.0), -PI * 0.5, 2.35, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		[Vector2(108.0, -102.0), PI * 0.25, 2.35, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		[Vector2(146.0, -86.0), PI, 2.35, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		[Vector2(174.0, -162.0), -PI * 0.5, 2.35, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		# Memorial Mall Perimeter & South Promenade (8 pools)
		[Vector2(47.5, 146.0), -PI * 0.5, 2.40, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		[Vector2(47.5, 178.0), -PI * 0.5, 2.40, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		[Vector2(-74.0, 187.5), PI, 2.40, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		[Vector2(-82.5, 178.0), PI * 0.5, 2.40, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		[Vector2(-48.0, 187.5), PI, 2.40, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		[Vector2(14.0, 187.5), PI, 2.40, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		[Vector2(-10.5, 220.0), PI * 0.5, 2.45, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		[Vector2(12.5, 248.0), -PI * 0.5, 2.45, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		# All 6 AURELIUS Checkpoints (6 pools)
		[Vector2(256.4, 236.0), PI * 0.5, 2.55, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(-175.8, 240.0), -PI * 0.5, 2.55, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(-230.0, -330.0), PI, 2.55, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(20.0, -238.0), 0.0, 2.55, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(55.5, 188.0), PI * 0.5, 2.55, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(-175.8, -66.0), -PI * 0.5, 2.55, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		# Bus Shelters & Transit Hubs (6 pools)
		[Vector2(122.0, 274.2), 0.0, 2.65, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(-114.0, 274.2), 0.0, 2.65, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(206.0, 295.8), PI, 2.65, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(-175.8, 44.0), -PI * 0.5, 2.55, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(256.4, 118.0), PI * 0.5, 2.55, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(110.0, 295.8), PI, 2.65, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		# State Street Full Corridor (6 pools)
		[Vector2(-222.0, 274.2), 0.0, 2.70, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(-146.0, 295.8), PI, 2.70, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(-72.0, 274.2), 0.0, 2.70, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(164.0, 274.2), 0.0, 2.70, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(234.0, 274.2), 0.0, 2.70, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		[Vector2(304.0, 295.8), PI, 2.70, 18.0, warm_sodium, 1.50, 0.0, 44.0, 18.0],
		# University St & Lawson CS Corridor (6 pools)
		[Vector2(-175.8, -222.0), -PI * 0.5, 2.45, 18.0, warm_tungsten, 1.55, 0.0, 44.0, 18.0],
		[Vector2(-194.2, -138.0), PI * 0.5, 2.45, 18.0, warm_tungsten, 1.55, 0.0, 44.0, 18.0],
		[Vector2(-202.0, -56.0), PI * 0.5, 2.45, 18.0, warm_tungsten, 1.55, 0.0, 44.0, 18.0],
		[Vector2(-175.8, 12.0), -PI * 0.5, 2.45, 18.0, warm_tungsten, 1.55, 0.0, 44.0, 18.0],
		[Vector2(-194.2, 126.0), PI * 0.5, 2.45, 18.0, warm_tungsten, 1.55, 0.0, 44.0, 18.0],
		[Vector2(-175.8, 198.0), -PI * 0.5, 2.45, 18.0, warm_tungsten, 1.55, 0.0, 44.0, 18.0],
		# Grant St & East Campus (4 pools)
		[Vector2(256.4, -188.0), PI * 0.5, 2.45, 18.0, warm_sodium, 1.55, 0.0, 44.0, 18.0],
		[Vector2(273.6, -24.0), -PI * 0.5, 2.45, 18.0, warm_sodium, 1.55, 0.0, 44.0, 18.0],
		[Vector2(256.4, 48.0), PI * 0.5, 2.45, 18.0, warm_sodium, 1.55, 0.0, 44.0, 18.0],
		[Vector2(273.6, 178.0), -PI * 0.5, 2.45, 18.0, warm_sodium, 1.55, 0.0, 44.0, 18.0],
		# WALC South, Stadium Ave & Third St / West Residence (4 pools)
		[Vector2(112.0, 184.0), 0.0, 2.40, 18.0, warm_tungsten, 1.60, 0.0, 44.0, 18.0],
		[Vector2(-108.0, -330.0), PI, 2.50, 18.0, warm_sodium, 1.55, 0.0, 44.0, 18.0],
		[Vector2(34.0, -330.0), PI, 2.50, 18.0, warm_sodium, 1.55, 0.0, 44.0, 18.0],
		[Vector2(-292.0, -16.8), PI, 2.45, 18.0, warm_tungsten, 1.55, 0.0, 44.0, 18.0],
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
		var fade_begin: float = float(h[7]) if h.size() > 7 else 78.0
		var fade_len: float = float(h[8]) if h.size() > 8 else 28.0
		if _try_add_lamp(lamps, p2, yaw, 2.0, true):
			var arm_off := Vector3(sin(yaw) * 0.95, 5.10, cos(yaw) * 0.95)
			var sy_h: float = _sample_surface_y(p2)
			hero_specs.append({
				"pos": Vector3(p2.x, sy_h, p2.y) + arm_off,
				"energy": energy,
				"range": l_range,
				"color": l_color,
				"atten": l_atten,
				"vol_fog": l_vol_fog,
				"fade_begin": fade_begin,
				"fade_len": fade_len,
			})

	# B. State Street E-W Boulevard (Z = 274.2 & 295.8, X in [-360, +340] tightened 42m -> 26m)
	for x_i: int in range(-360, 345, 26):
		var xf: float = float(x_i)
		_try_add_lamp(lamps, Vector2(xf, 274.2), 0.0, 12.0)
		_try_add_lamp(lamps, Vector2(xf + 13.0, 295.8), PI, 12.0)

	# C. Stadium Ave E-W Northern Arterial (Z = -350.0 & -330.0, tightened 46m -> 28m)
	for x_i: int in range(-350, 315, 28):
		var xf: float = float(x_i)
		_try_add_lamp(lamps, Vector2(xf, -350.0), 0.0, 13.0)
		_try_add_lamp(lamps, Vector2(xf + 14.0, -330.0), PI, 13.0)

	# D. N. University St N-S Spine (X = -194.2 & -175.8, tightened 44m -> 28m)
	for z_i: int in range(-320, 265, 28):
		var zf: float = float(z_i)
		_try_add_lamp(lamps, Vector2(-194.2, zf), PI * 0.5, 13.0)
		_try_add_lamp(lamps, Vector2(-175.8, zf + 14.0), -PI * 0.5, 13.0)

	# E. N. Grant St N-S East Spine (X = 256.4 & 273.6, tightened 46m -> 28m)
	for z_i: int in range(-240, 365, 28):
		var zf: float = float(z_i)
		_try_add_lamp(lamps, Vector2(256.4, zf), PI * 0.5, 13.0)
		_try_add_lamp(lamps, Vector2(273.6, zf + 14.0), -PI * 0.5, 13.0)

	# F. Diagonal Northwestern Ave (s in [35, 515], tightened 46m -> 28m, d_perp = +-10.0m)
	var nw_delta: Vector2 = NW_LINE_B - NW_LINE_A
	var nw_len: float = nw_delta.length()
	var nw_t: Vector2 = nw_delta / nw_len
	var nw_n := Vector2(-nw_t.y, nw_t.x)
	var nw_yaw_pos: float = atan2(-nw_n.x, -nw_n.y)
	var nw_yaw_neg: float = atan2(nw_n.x, nw_n.y)
	var s_cur: float = 35.0
	while s_cur <= 515.0:
		var base_p: Vector2 = NW_LINE_A + nw_t * s_cur
		_try_add_lamp(lamps, base_p + nw_n * 10.0, nw_yaw_pos, 13.0)
		_try_add_lamp(lamps, base_p - nw_n * 10.0, nw_yaw_neg, 13.0)
		s_cur += 28.0

	# G. Centennial Mall (24m), Memorial Mall Border (26m), Third St & Mitch Daniels (28m)
	for z_i: int in range(-110, 175, 24):
		var zf: float = float(z_i)
		_try_add_lamp(lamps, Vector2(55.5, zf), PI * 0.5, 11.0)
		_try_add_lamp(lamps, Vector2(74.5, zf + 12.0), -PI * 0.5, 11.0)
	for z_i: int in range(65, 185, 26):
		var zf: float = float(z_i)
		_try_add_lamp(lamps, Vector2(-82.5, zf), PI * 0.5, 12.0)
		_try_add_lamp(lamps, Vector2(47.5, zf), -PI * 0.5, 12.0)
	for x_i: int in range(-355, -200, 28):
		_try_add_lamp(lamps, Vector2(float(x_i), -16.8), PI, 13.0)
	for x_i: int in range(-360, 110, 28):
		_try_add_lamp(lamps, Vector2(float(x_i), 363.0), PI, 13.0)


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
		omni.distance_fade_begin = float(spec.get("fade_begin", 78.0))
		omni.distance_fade_length = float(spec.get("fade_len", 28.0))
		lights_root.add_child(omni)


static func _populate_campus_trees(
	trees: Array[Transform3D],
	tree_cols: Array[Vector3],
	lamps: Array[Transform3D],
	planters: Array[Transform3D] = [],
	seating_walls: Array[Transform3D] = [],
	benches: Array[Transform3D] = []
) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 18690506  # Purdue founding date deterministic seed
	var vp05_center_count: int = 0
	const VP05_CENTER_OAK_CAP: int = 14

	# 0. 4 Outer Corner Specimen Oaks inside Bell Tower Plaza corners (r = 47.8-54.4m >> 22m combat ring!
	#    NE oak at (+41.0, -24.5) clears Witt->BellTower +-11m sightline (+12.97m); SE oak at (+41.5, +28.5) clears VP04/VP06!)
	var corner_oaks: Array[Vector2] = [
		Vector2(-38.5, -38.5),
		Vector2(41.0, -24.5),
		Vector2(-38.5, 38.5),
		Vector2(41.5, 28.5),
	]
	for cp: Vector2 in corner_oaks:
		if _is_prop_spot_clear(cp, 2.35, true, true, true):
			var cyaw: float = rng.randf_range(0.0, TAU)
			var csc: float = rng.randf_range(1.02, 1.18)
			var csy: float = _sample_surface_y(cp)
			trees.append(_xf_yaw(Vector3(cp.x, csy, cp.y), cyaw, csc))
			tree_cols.append(Vector3(cp.x, csy + 1.60, cp.y))
			vp05_center_count += 1

	# Each candidate entry: [Vector2 pos, float jitter_x, float jitter_z]
	var candidates: Array = []

	# 1. State Street Boulevard Tree-Lined Avenue (VP02 — 24m cadence synced to 26m streetlamps,
	#    Z=266.0 N & Z=304.8 S with tight Z jitter +-0.45m matching W1 infill Z<=259 / Z>=310 & walls!)
	for x_i: int in range(-344, 344, 24):
		candidates.append([Vector2(float(x_i), 266.0), 1.6, 0.45])
		candidates.append([Vector2(float(x_i + 12), 304.8), 1.6, 0.45])

	# 2. VP08 BHEE Mid-Ground & Centennial Groves (clearing Witt r=8m, +-11m Bell Tower sightline & EQ_01!)
	for x_i: int in range(78, 136, 16):
		for z_i: int in range(-142, -70, 16):
			candidates.append([Vector2(float(x_i), float(z_i)), 1.8, 1.8])
	for z_i: int in range(-68, -22, 16):
		candidates.append([Vector2(84.0, float(z_i)), 1.5, 1.8])
		candidates.append([Vector2(92.0, float(z_i)), 1.5, 1.8])
	for z_i: int in range(-96, 185, 16):
		candidates.append([Vector2(150.0, float(z_i)), 1.8, 1.8])
		candidates.append([Vector2(178.0, float(z_i)), 1.8, 1.8])
		candidates.append([Vector2(208.0, float(z_i)), 1.8, 1.8])
		candidates.append([Vector2(238.0, float(z_i)), 1.8, 1.8])

	# 3. VP03 Engineering Mall East & North-of-Fountain Backdrop (dense canopy frame behind Hovde & Fountain!)
	for z_i: int in range(-256, -110, 16):
		candidates.append([Vector2(82.0, float(z_i)), 1.4, 1.8])
		candidates.append([Vector2(96.0, float(z_i)), 1.8, 1.8])
		candidates.append([Vector2(112.0, float(z_i)), 1.8, 1.8])
		candidates.append([Vector2(-68.0, float(z_i)), 1.8, 1.8])
		candidates.append([Vector2(-86.0, float(z_i)), 1.8, 1.8])
		candidates.append([Vector2(-104.0, float(z_i)), 1.8, 1.8])
	for x_i: int in range(-64, 118, 16):
		candidates.append([Vector2(float(x_i), -208.0), 1.8, 1.4])
		candidates.append([Vector2(float(x_i), -226.0), 1.8, 1.4])
		candidates.append([Vector2(float(x_i), -246.0), 1.8, 1.4])
		candidates.append([Vector2(float(x_i), -306.0), 1.8, 1.6])

	# 4. VP01 Outer Flanks & Selective North-of-Plaza Belt (capped <= 14 total inside VP05 center frustum!)
	for z_i: int in range(-98, 40, 18):
		candidates.append([Vector2(-56.0, float(z_i)), 1.6, 1.8])
		candidates.append([Vector2(-72.0, float(z_i)), 1.8, 1.8])
		candidates.append([Vector2(52.0, float(z_i)), 1.4, 1.8])
	for x_n: float in [-46.0, -28.0, 28.0, 46.0]:
		candidates.append([Vector2(x_n, -56.0), 1.6, 1.6])
		candidates.append([Vector2(x_n, -76.0), 1.6, 1.6])
		candidates.append([Vector2(x_n, -96.0), 1.6, 1.6])

	# 5. Memorial Mall Outer Perimeter Walkways (strictly outside MEMORIAL_MALL_BOUNDS [-80,+45]x[+55,+185]!)
	for z_i: int in range(62, 188, 13):
		candidates.append([Vector2(-85.0, float(z_i)), 1.2, 1.6])
		candidates.append([Vector2(50.0, float(z_i)), 1.2, 1.6])
	for x_i: int in range(-78, 46, 14):
		candidates.append([Vector2(float(x_i), 191.0), 1.6, 1.0])
		candidates.append([Vector2(float(x_i), 206.0), 1.6, 1.4])

	# 6. University St, Grant St, Stadium Ave, Diagonal Northwestern Ave & West/South Campus Parkways (18-20m)
	for z_i: int in range(-316, 260, 18):
		candidates.append([Vector2(-203.0, float(z_i)), 1.4, 1.8])
		candidates.append([Vector2(-167.0, float(z_i)), 1.4, 1.8])
	for z_i: int in range(-236, 368, 18):
		candidates.append([Vector2(247.0, float(z_i)), 1.4, 1.8])
		candidates.append([Vector2(283.0, float(z_i)), 1.4, 1.8])
	for x_i: int in range(-352, 304, 18):
		candidates.append([Vector2(float(x_i), -358.0), 1.8, 1.2])
		candidates.append([Vector2(float(x_i), -322.0), 1.8, 1.2])
	var nw_delta: Vector2 = NW_LINE_B - NW_LINE_A
	var nw_len: float = nw_delta.length()
	var nw_t: Vector2 = nw_delta / nw_len
	var nw_n := Vector2(-nw_t.y, nw_t.x)
	var nw_s: float = 40.0
	while nw_s <= nw_len - 30.0:
		var nwp: Vector2 = NW_LINE_A + nw_t * nw_s
		candidates.append([nwp + nw_n * 16.5, 1.6, 1.6])
		candidates.append([nwp - nw_n * 16.5, 1.6, 1.6])
		nw_s += 20.0
	for z_i: int in range(-120, 180, 18):
		candidates.append([Vector2(-98.0, float(z_i)), 1.8, 1.8])
		candidates.append([Vector2(-134.0, float(z_i)), 1.8, 1.8])
		candidates.append([Vector2(-156.0, float(z_i)), 1.8, 1.8])
	for x_i: int in range(-360, 120, 18):
		candidates.append([Vector2(float(x_i), 372.0), 1.8, 1.4])
	for z_i: int in range(-280, 260, 20):
		candidates.append([Vector2(-305.0, float(z_i)), 1.8, 1.8])
		candidates.append([Vector2(-335.0, float(z_i)), 1.8, 1.8])
		candidates.append([Vector2(-362.0, float(z_i)), 1.8, 1.8])
	for z_i: int in range(-180, 200, 20):
		candidates.append([Vector2(315.0, float(z_i)), 1.8, 1.8])
		candidates.append([Vector2(352.0, float(z_i)), 1.8, 1.8])
	# 7. New Curbed Campus Grass Quads & Outer Residence / Annex Groves (Hovde N/S, WALC South, East Park, Lawson South, Armory, West Residence)
	for x_ws: int in range(88, 154, 16):
		for z_ws: int in range(114, 178, 16):
			candidates.append([Vector2(float(x_ws), float(z_ws)), 1.8, 1.8])
	for x_hn: int in range(-50, -20, 15):
		for z_hn: int in range(-230, -164, 18):
			candidates.append([Vector2(float(x_hn), float(z_hn)), 1.6, 1.8])
	for x_ep: int in range(178, 244, 16):
		for z_ep: int in range(-24, 12, 16):
			candidates.append([Vector2(float(x_ep), float(z_ep)), 1.6, 1.6])
	for x_ls: int in range(-284, -212, 18):
		candidates.append([Vector2(float(x_ls), 236.0), 1.8, 1.6])
		candidates.append([Vector2(float(x_ls), 254.0), 1.8, 1.6])
	for z_ad: int in range(-312, -258, 18):
		candidates.append([Vector2(-284.0, float(z_ad)), 1.6, 1.6])
		candidates.append([Vector2(-258.0, float(z_ad)), 1.6, 1.6])
	for z_wr: int in range(-290, 240, 24):
		candidates.append([Vector2(-296.0, float(z_wr)), 1.6, 1.8])
	for x_mn: int in range(-158, -96, 18):
		candidates.append([Vector2(float(x_mn), 96.0), 1.6, 1.4])
		candidates.append([Vector2(float(x_mn), 196.0), 1.6, 1.6])

	for cand_var: Variant in candidates:
		if trees.size() >= 620:
			break
		var cand: Array = cand_var as Array
		var raw_p: Vector2 = cand[0] as Vector2
		var jx: float = float(cand[1])
		var jz: float = float(cand[2])
		var p2: Vector2 = raw_p + Vector2(rng.randf_range(-jx, jx), rng.randf_range(-jz, jz))
		var in_vp05_center: bool = (absf(p2.x) < 55.0 and p2.y >= -105.0 and p2.y <= 75.0)
		if in_vp05_center and vp05_center_count >= VP05_CENTER_OAK_CAP:
			continue
		if not _is_prop_spot_clear(p2, 2.35, true, false, false):
			continue
		if not _far_enough_from_list(p2, lamps, 4.0):
			continue
		if not _far_enough_from_list(p2, trees, 7.8):
			continue
		if not planters.is_empty() and not _far_enough_from_list(p2, planters, 3.4):
			continue
		if not seating_walls.is_empty() and not _far_enough_from_list(p2, seating_walls, 3.4):
			continue
		if not benches.is_empty() and not _far_enough_from_list(p2, benches, 3.2):
			continue
		var yaw: float = rng.randf_range(0.0, TAU)
		var sc: float = rng.randf_range(0.84, 1.18)
		var sy: float = _sample_surface_y(p2)
		trees.append(_xf_yaw(Vector3(p2.x, sy, p2.y), yaw, sc))
		tree_cols.append(Vector3(p2.x, sy + 1.60, p2.y))
		if in_vp05_center:
			vp05_center_count += 1


static func _populate_bike_racks_and_benches(
	bikes: Array[Transform3D],
	benches: Array[Transform3D],
	lamps: Array[Transform3D],
	trees: Array[Transform3D],
	planters: Array[Transform3D] = [],
	seating_walls: Array[Transform3D] = []
) -> void:
	# Bike Racks w/ parked commuter bikes (29 -> ~56, strictly ZERO inside VP03 foreground X[-10,+50],Z[-165,-104]!)
	var bike_candidates: Array = [
		# WALC West, East & South plaza edges
		[Vector2(66.0, 28.0), PI * 0.5], [Vector2(66.0, 35.0), PI * 0.5],
		[Vector2(66.0, 74.0), PI * 0.5], [Vector2(66.0, 81.0), PI * 0.5],
		[Vector2(146.0, 35.0), PI * 0.5], [Vector2(146.0, 72.0), PI * 0.5],
		[Vector2(92.0, 102.0), 0.0], [Vector2(118.0, 102.0), 0.0],
		# Bell Tower Outer Perimeter Corners (VP01 framing, outside inner plaza!)
		[Vector2(-47.0, -32.0), PI * 0.5], [Vector2(47.0, -32.0), -PI * 0.5],
		[Vector2(-47.0, 28.0), PI * 0.5], [Vector2(47.0, 28.0), -PI * 0.5],
		# Hovde South-West & Engineering Mall East promenade (strictly outside VP03 foreground X[-10,+50]!)
		[Vector2(-52.0, -106.0), 0.0], [Vector2(-42.0, -106.0), 0.0],
		[Vector2(80.0, -125.0), -PI * 0.5], [Vector2(80.0, -135.0), -PI * 0.5],
		[Vector2(80.0, -172.0), -PI * 0.5], [Vector2(80.0, -196.0), -PI * 0.5],
		# VP08 BHEE & Knoy / MSEE walkway edges (clear of Witt r=8m, HATCH_BHEE, SpinScooter & EQ_01!)
		[Vector2(118.0, -154.0), PI * 0.5], [Vector2(116.0, -165.0), PI * 0.5],
		[Vector2(124.0, -128.0), 0.0], [Vector2(110.0, -128.0), 0.0],
		[Vector2(84.0, -70.0), PI * 0.5], [Vector2(130.0, -96.0), -PI * 0.5],
		[Vector2(176.0, -118.0), PI * 0.5], [Vector2(176.0, -126.0), PI * 0.5],
		[Vector2(195.0, -98.0), 0.0], [Vector2(205.0, -98.0), 0.0],
		# State Street Promenade & Academic Storefront Entries (VP02!)
		[Vector2(-8.0, 273.5), 0.0], [Vector2(34.0, 296.5), PI],
		[Vector2(82.0, 273.5), 0.0], [Vector2(134.0, 296.5), PI],
		[Vector2(192.0, 273.5), 0.0], [Vector2(-62.0, 273.5), 0.0],
		[Vector2(-108.0, 296.5), PI], [Vector2(288.0, 273.5), 0.0],
		# PMU & Stewart North & South plazas
		[Vector2(105.0, 206.0), 0.0], [Vector2(118.0, 206.0), 0.0],
		[Vector2(148.0, 206.0), 0.0], [Vector2(162.0, 206.0), 0.0],
		[Vector2(180.0, 206.0), 0.0], [Vector2(215.0, 206.0), 0.0],
		[Vector2(115.0, 269.0), 0.0], [Vector2(145.0, 269.0), 0.0],
		[Vector2(215.0, 269.0), 0.0], [Vector2(230.0, 269.0), 0.0],
		# Memorial Mall Border Walks, Lawson CS, Elliott, MATH, Grant, Univ & Armory
		[Vector2(-82.5, 96.0), PI * 0.5], [Vector2(-82.5, 138.0), PI * 0.5],
		[Vector2(-82.5, 152.0), PI * 0.5], [Vector2(47.5, 98.0), -PI * 0.5],
		[Vector2(47.5, 156.0), -PI * 0.5], [Vector2(-202.0, -68.0), PI * 0.5],
		[Vector2(-202.0, -76.0), PI * 0.5], [Vector2(-255.0, -96.0), 0.0],
		[Vector2(-240.0, -96.0), 0.0], [Vector2(-98.0, -52.0), PI * 0.5],
		[Vector2(-98.0, -60.0), PI * 0.5], [Vector2(-202.0, -252.0), 0.0],
		[Vector2(-216.0, -252.0), 0.0], [Vector2(256.0, 82.0), PI * 0.5],
		[Vector2(256.0, 146.0), PI * 0.5], [Vector2(-175.8, 112.0), -PI * 0.5],
		[Vector2(-175.8, 168.0), -PI * 0.5], [Vector2(-175.8, -148.0), -PI * 0.5],
		[Vector2(-194.2, 68.0), PI * 0.5], [Vector2(-194.2, -196.0), PI * 0.5],
		[Vector2(273.8, 62.0), -PI * 0.5], [Vector2(273.8, 198.0), -PI * 0.5],
		[Vector2(273.8, -42.0), -PI * 0.5], [Vector2(-68.0, -329.5), PI],
		[Vector2(28.0, -329.5), PI], [Vector2(96.0, -329.5), PI],
		[Vector2(-148.0, 346.5), 0.0], [Vector2(-64.0, 346.5), 0.0],
		[Vector2(22.0, 346.5), 0.0], [Vector2(82.0, 346.5), 0.0],
		[Vector2(-264.0, -17.0), PI], [Vector2(-312.0, -17.0), PI],
		# Expanded walking corridor bike racks: BHEE/Knoy, WALC South, Memorial South, Elliott, Lawson, West Residence
		[Vector2(152.0, -124.0), PI], [Vector2(158.0, -110.0), -PI * 0.5],
		[Vector2(174.0, -166.0), -PI * 0.5], [Vector2(142.0, -82.0), PI],
		[Vector2(-10.5, 208.0), PI * 0.5], [Vector2(12.5, 238.0), -PI * 0.5],
		[Vector2(98.0, 184.0), 0.0], [Vector2(138.0, 184.0), 0.0],
		[Vector2(-120.0, -18.0), 0.0], [Vector2(-148.0, 10.0), PI],
		[Vector2(-296.0, -60.0), PI * 0.5], [Vector2(-296.0, 24.0), PI * 0.5],
		[Vector2(-296.0, 196.0), PI * 0.5], [Vector2(-296.0, -196.0), PI * 0.5],
		[Vector2(154.0, -224.0), 0.0], [Vector2(280.0, -206.0), -PI * 0.5],
		[Vector2(280.0, -284.0), -PI * 0.5], [Vector2(188.0, -12.0), 0.0],
		[Vector2(-132.0, -172.0), 0.0], [Vector2(-204.0, -138.0), PI * 0.5],
		[Vector2(-204.0, -210.0), PI * 0.5], [Vector2(-48.0, -188.0), PI * 0.5],
		[Vector2(-48.0, -76.0), PI * 0.5], [Vector2(-92.0, 106.0), 0.0],
		[Vector2(-142.0, 198.0), 0.0], [Vector2(304.0, 273.5), 0.0],
	]
	for bc_var: Variant in bike_candidates:
		if bikes.size() >= 84:
			break
		var bc: Array = bc_var as Array
		var p2: Vector2 = bc[0] as Vector2
		var yaw: float = float(bc[1])
		# HARD GUARD: Strictly ZERO bike racks inside VP03 foreground (X in [-10,+50], Z in [-165,-104])!
		if PropDensityPopulatorScript.is_in_vp03_bike_ban(p2):
			continue
		if not _is_prop_spot_clear(p2, 1.45, false, true, false):
			continue
		if not _far_enough_from_list(p2, lamps, 2.4):
			continue
		if not _far_enough_from_list(p2, trees, 3.0):
			continue
		if not planters.is_empty() and not _far_enough_from_list(p2, planters, 2.4):
			continue
		if not seating_walls.is_empty() and not _far_enough_from_list(p2, seating_walls, 2.6):
			continue
		if not _far_enough_from_list(p2, bikes, 3.8):
			continue
		bikes.append(_xf_yaw(Vector3(p2.x, _sample_surface_y(p2), p2.y), yaw))

	# Campus Benches (53 -> ~100, appending onto hero island benches across State St, Malls, Plaza, WALC, PMU, Grant/Univ)
	var bench_candidates: Array = []
	for x_s: int in range(-4, 240, 24):
		bench_candidates.append([Vector2(float(x_s), 273.6), 0.0])
		bench_candidates.append([Vector2(float(x_s + 12), 296.4), PI])
	for x_sw: int in range(-156, -54, 28):
		bench_candidates.append([Vector2(float(x_sw), 273.6), 0.0])
		bench_candidates.append([Vector2(float(x_sw + 14), 296.4), PI])
	for z_i: int in range(64, 184, 16):
		bench_candidates.append([Vector2(-82.5, float(z_i)), PI * 0.5])
		bench_candidates.append([Vector2(47.5, float(z_i)), -PI * 0.5])
	for x_i: int in range(-70, 40, 18):
		bench_candidates.append([Vector2(float(x_i), 187.5), PI])
	# Bell Tower Plaza outer rim seating (keeping Hello Walk Z[45,55] unobstructed!)
	for s: float in [-38.0, -26.0, -16.0, 16.0, 26.0, 38.0]:
		bench_candidates.append([Vector2(s, -47.0), 0.0])
		bench_candidates.append([Vector2(-47.0, s), PI * 0.5])
		bench_candidates.append([Vector2(47.0, s), -PI * 0.5])
	# Engineering Mall East/West, Centennial Mall, WALC, PMU, BHEE, Grant & Univ
	for z_i: int in range(-220, -110, 22):
		bench_candidates.append([Vector2(82.0, float(z_i)), -PI * 0.5])
		bench_candidates.append([Vector2(-12.0, float(z_i)), PI * 0.5])
	for z_i: int in range(-96, 168, 24):
		bench_candidates.append([Vector2(53.0, float(z_i)), PI * 0.5])
		bench_candidates.append([Vector2(76.5, float(z_i + 12)), -PI * 0.5])
	for x_i: int in range(92, 232, 20):
		bench_candidates.append([Vector2(float(x_i), 208.5), 0.0])
		bench_candidates.append([Vector2(float(x_i), 268.0), PI])
	for z_g: int in range(-80, 230, 38):
		bench_candidates.append([Vector2(256.2, float(z_g)), PI * 0.5])
		bench_candidates.append([Vector2(-175.8, float(z_g)), -PI * 0.5])
	# Expanded benches: BHEE Courtyard, Memorial South Promenade, WALC South, Elliott, Lawson, West Residence & North Campus
	for b_ex: Array in [
		[Vector2(128.0, -128.0), 0.0], [Vector2(152.0, -126.0), PI],
		[Vector2(138.0, -96.0), 0.0], [Vector2(154.0, -86.0), PI],
		[Vector2(174.0, -122.0), -PI * 0.5], [Vector2(174.0, -158.0), -PI * 0.5],
		[Vector2(-10.5, 200.0), PI * 0.5], [Vector2(12.5, 200.0), -PI * 0.5],
		[Vector2(-10.5, 228.0), PI * 0.5], [Vector2(12.5, 228.0), -PI * 0.5],
		[Vector2(-10.5, 254.0), PI * 0.5], [Vector2(12.5, 254.0), -PI * 0.5],
		[Vector2(88.0, 108.0), 0.0], [Vector2(118.0, 108.0), 0.0], [Vector2(148.0, 108.0), 0.0],
		[Vector2(88.0, 180.0), PI], [Vector2(122.0, 180.0), PI], [Vector2(150.0, 180.0), PI],
		[Vector2(-152.0, -16.0), 0.0], [Vector2(-128.0, -16.0), 0.0],
		[Vector2(-152.0, 8.0), PI], [Vector2(-128.0, 8.0), PI],
		[Vector2(-202.0, -48.0), PI * 0.5], [Vector2(-202.0, -70.0), PI * 0.5],
		[Vector2(-194.2, -148.0), PI * 0.5], [Vector2(-194.2, -210.0), PI * 0.5],
		[Vector2(-194.2, 56.0), PI * 0.5], [Vector2(-194.2, 148.0), PI * 0.5],
		[Vector2(-296.0, -210.0), PI * 0.5], [Vector2(-296.0, -110.0), PI * 0.5],
		[Vector2(-296.0, 36.0), PI * 0.5], [Vector2(-296.0, 198.0), PI * 0.5],
		[Vector2(182.0, -24.0), 0.0], [Vector2(220.0, -24.0), 0.0],
		[Vector2(182.0, 10.0), PI], [Vector2(220.0, 10.0), PI],
		[Vector2(-46.0, -200.0), PI * 0.5], [Vector2(-46.0, -172.0), PI * 0.5],
		[Vector2(-46.0, -76.0), PI * 0.5], [Vector2(-90.0, -20.0), PI * 0.5],
		[Vector2(-90.0, 16.0), PI * 0.5], [Vector2(-132.0, 96.0), 0.0],
		[Vector2(-132.0, 198.0), PI], [Vector2(273.8, -42.0), -PI * 0.5],
		[Vector2(273.8, 72.0), -PI * 0.5], [Vector2(273.8, 178.0), -PI * 0.5],
		[Vector2(-248.0, 236.0), 0.0], [Vector2(-248.0, 256.0), PI],
	]:
		bench_candidates.append(b_ex)

	for bn_var: Variant in bench_candidates:
		var bn: Array = bn_var as Array
		var p2: Vector2 = bn[0] as Vector2
		var yaw: float = float(bn[1])
		if benches.size() >= 150:
			break
		if not _is_prop_spot_clear(p2, 1.25, false, true, false):
			continue
		if not _far_enough_from_list(p2, lamps, 2.4):
			continue
		if not _far_enough_from_list(p2, trees, 3.0):
			continue
		if not _far_enough_from_list(p2, bikes, 3.0):
			continue
		if not planters.is_empty() and not _far_enough_from_list(p2, planters, 2.2):
			continue
		if not seating_walls.is_empty() and not _far_enough_from_list(p2, seating_walls, 2.4):
			continue
		if not _far_enough_from_list(p2, benches, 4.4):
			continue
		benches.append(_xf_yaw(Vector3(p2.x, _sample_surface_y(p2), p2.y), yaw))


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
		barricades.append(_xf_yaw(Vector3(p2.x, _sample_surface_y(p2), p2.y), yaw))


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
		var xf: Transform3D = _xf_yaw(Vector3(p2.x, _sample_surface_y(p2), p2.y), yaw)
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
		var xf: Transform3D = _xf_yaw(Vector3(p2.x, _sample_surface_y(p2), p2.y), yaw)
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
	signage_xforms: Array[Transform3D],
	planter_xforms: Array[Transform3D] = [],
	shelter_xforms: Array[Transform3D] = [],
	railing_xforms: Array[Transform3D] = [],
	sedan_xforms: Array[Transform3D] = [],
	signal_xforms: Array[Transform3D] = [],
	seating_wall_xforms: Array[Transform3D] = [],
	kiosk_xforms: Array[Transform3D] = [],
	cabinet_xforms: Array[Transform3D] = [],
	newsbox_xforms: Array[Transform3D] = [],
	hydrant_xforms: Array[Transform3D] = [],
	checkpoint_xforms: Array[Transform3D] = [],
	archway_xforms: Array[Transform3D] = [],
	scooter_xforms: Array[Transform3D] = []
) -> void:
	# 1. StreetlampColliders (shared CylinderShape3D r=0.22, h=5.30)
	var b_lamps: StaticBody3D = _new_compound_body(parent, "StreetlampColliders")
	var sh_lamp := CylinderShape3D.new()
	sh_lamp.radius = 0.22
	sh_lamp.height = 5.30
	for i: int in range(lamp_xforms.size()):
		var o: Vector3 = lamp_xforms[i].origin
		_add_shape_to_body(b_lamps, sh_lamp, Transform3D(Basis.IDENTITY, Vector3(o.x, o.y + 2.65, o.z)), i)

	# 2. TreeTrunkColliders (shared CylinderShape3D r=0.30, h=3.20; unscaled!)
	var b_trees: StaticBody3D = _new_compound_body(parent, "TreeTrunkColliders")
	var sh_tree := CylinderShape3D.new()
	sh_tree.radius = 0.30
	sh_tree.height = 3.20
	for i: int in range(tree_col_pos.size()):
		_add_shape_to_body(b_trees, sh_tree, Transform3D(Basis.IDENTITY, tree_col_pos[i]), i)

	# 3. FurnitureColliders (shared BoxShape3D for bikes, benches, planters, shelters, seating walls, kiosks, cabinets & newsboxes)
	var b_furn: StaticBody3D = _new_compound_body(parent, "FurnitureColliders")
	var sh_bike := BoxShape3D.new()
	sh_bike.size = Vector3(2.40, 0.85, 0.70)
	var sh_bench := BoxShape3D.new()
	sh_bench.size = Vector3(1.90, 0.85, 0.62)
	var sh_planter := BoxShape3D.new()
	sh_planter.size = Vector3(2.60, 0.85, 1.10)
	var sh_shelter := BoxShape3D.new()
	sh_shelter.size = Vector3(3.80, 2.50, 1.65)
	var sh_seat_wall := BoxShape3D.new()
	sh_seat_wall.size = Vector3(3.20, 0.52, 0.68)
	var sh_kiosk := BoxShape3D.new()
	sh_kiosk.size = Vector3(1.36, 2.58, 0.72)
	var sh_cabinet := BoxShape3D.new()
	sh_cabinet.size = Vector3(1.12, 1.56, 0.68)
	var sh_newsbox := BoxShape3D.new()
	sh_newsbox.size = Vector3(0.58, 1.24, 0.50)
	var sh_hydrant := CylinderShape3D.new()
	sh_hydrant.radius = 0.21
	sh_hydrant.height = 0.84
	var fi: int = 0
	for xf: Transform3D in bike_xforms:
		var rot: Basis = xf.basis.orthonormalized()
		_add_shape_to_body(b_furn, sh_bike, Transform3D(rot, xf.origin + Vector3(0.0, 0.425, 0.0)), fi)
		fi += 1
	for xf: Transform3D in bench_xforms:
		var rot: Basis = xf.basis.orthonormalized()
		_add_shape_to_body(b_furn, sh_bench, Transform3D(rot, xf.origin + Vector3(0.0, 0.425, 0.0)), fi)
		fi += 1
	for xf: Transform3D in planter_xforms:
		var rot: Basis = xf.basis.orthonormalized()
		_add_shape_to_body(b_furn, sh_planter, Transform3D(rot, xf.origin + Vector3(0.0, 0.425, 0.0)), fi)
		fi += 1
	for xf: Transform3D in shelter_xforms:
		var rot: Basis = xf.basis.orthonormalized()
		_add_shape_to_body(b_furn, sh_shelter, Transform3D(rot, xf.origin + Vector3(0.0, 1.25, 0.0)), fi)
		fi += 1
	for xf: Transform3D in seating_wall_xforms:
		var rot: Basis = xf.basis.orthonormalized()
		_add_shape_to_body(b_furn, sh_seat_wall, Transform3D(rot, xf.origin + Vector3(0.0, 0.26, 0.0)), fi)
		fi += 1
	for xf: Transform3D in kiosk_xforms:
		var rot: Basis = xf.basis.orthonormalized()
		_add_shape_to_body(b_furn, sh_kiosk, Transform3D(rot, xf.origin + Vector3(0.0, 1.29, 0.0)), fi)
		fi += 1
	for xf: Transform3D in cabinet_xforms:
		var rot: Basis = xf.basis.orthonormalized()
		_add_shape_to_body(b_furn, sh_cabinet, Transform3D(rot, xf.origin + Vector3(0.0, 0.78, 0.0)), fi)
		fi += 1
	for xf: Transform3D in newsbox_xforms:
		var rot: Basis = xf.basis.orthonormalized()
		_add_shape_to_body(b_furn, sh_newsbox, Transform3D(rot, xf.origin + Vector3(0.0, 0.62, 0.0)), fi)
		fi += 1
	for xf: Transform3D in hydrant_xforms:
		_add_shape_to_body(b_furn, sh_hydrant, Transform3D(Basis.IDENTITY, xf.origin + Vector3(0.0, 0.42, 0.0)), fi)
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

	# 7. RailingColliders (shared BoxShape3D 2.80 x 1.05 x 0.14)
	if not railing_xforms.is_empty():
		var b_rail: StaticBody3D = _new_compound_body(parent, "RailingColliders")
		var sh_rail := BoxShape3D.new()
		sh_rail.size = Vector3(2.80, 1.05, 0.14)
		for i: int in range(railing_xforms.size()):
			var xf: Transform3D = railing_xforms[i]
			var rot: Basis = xf.basis.orthonormalized()
			_add_shape_to_body(b_rail, sh_rail, Transform3D(rot, xf.origin + Vector3(0.0, 0.525, 0.0)), i)

	# 8. ParkedSedanColliders (shared BoxShape3D 1.86 x 1.44 x 4.48)
	if not sedan_xforms.is_empty():
		var b_sedan: StaticBody3D = _new_compound_body(parent, "ParkedSedanColliders")
		var sh_sedan := BoxShape3D.new()
		sh_sedan.size = Vector3(1.86, 1.44, 4.48)
		for i: int in range(sedan_xforms.size()):
			var xf: Transform3D = sedan_xforms[i]
			var rot: Basis = xf.basis.orthonormalized()
			_add_shape_to_body(b_sedan, sh_sedan, Transform3D(rot, xf.origin + Vector3(0.0, 0.72, 0.0)), i)

	# 9. TrafficSignalColliders (shared CylinderShape3D r=0.18, h=5.50 at sidewalk pole base)
	if not signal_xforms.is_empty():
		var b_sig: StaticBody3D = _new_compound_body(parent, "TrafficSignalColliders")
		var sh_sig := CylinderShape3D.new()
		sh_sig.radius = 0.18
		sh_sig.height = 5.50
		for i: int in range(signal_xforms.size()):
			var o: Vector3 = signal_xforms[i].origin
			_add_shape_to_body(b_sig, sh_sig, Transform3D(Basis.IDENTITY, Vector3(o.x, o.y + 2.75, o.z)), i)

	# 10. CheckpointGateColliders (2 guardhouses + overhead bridge beam; keeps 21.2m x 6.47m center portal 100% open!)
	if not checkpoint_xforms.is_empty():
		var b_chk: StaticBody3D = _new_compound_body(parent, "CheckpointGateColliders")
		var sh_gh := BoxShape3D.new()
		sh_gh.size = Vector3(11.2, 12.0, 6.2)
		var sh_bridge := BoxShape3D.new()
		sh_bridge.size = Vector3(5.0, 5.4, 33.4)
		var ci: int = 0
		for xf: Transform3D in checkpoint_xforms:
			var rot: Basis = xf.basis.orthonormalized()
			_add_shape_to_body(b_chk, sh_gh, Transform3D(rot, xf.origin + rot * Vector3(0.0, 6.0, -13.7)), ci)
			ci += 1
			_add_shape_to_body(b_chk, sh_gh, Transform3D(rot, xf.origin + rot * Vector3(0.0, 6.0, 13.7)), ci)
			ci += 1
			_add_shape_to_body(b_chk, sh_bridge, Transform3D(rot, xf.origin + rot * Vector3(0.0, 9.2, 0.0)), ci)
			ci += 1

	# 11. DistrictArchwayColliders (left/right piers + top lintel; keeps 5.64m x 5.20m walk-through portal 100% open!)
	if not archway_xforms.is_empty():
		var b_arch: StaticBody3D = _new_compound_body(parent, "DistrictArchwayColliders")
		var sh_apier := BoxShape3D.new()
		sh_apier.size = Vector3(2.1, 7.2, 2.2)
		var sh_alintel := BoxShape3D.new()
		sh_alintel.size = Vector3(10.0, 2.2, 2.3)
		var ai: int = 0
		for xf: Transform3D in archway_xforms:
			var rot: Basis = xf.basis.orthonormalized()
			_add_shape_to_body(b_arch, sh_apier, Transform3D(rot, xf.origin + rot * Vector3(-3.9, 3.6, 0.0)), ai)
			ai += 1
			_add_shape_to_body(b_arch, sh_apier, Transform3D(rot, xf.origin + rot * Vector3(3.9, 3.6, 0.0)), ai)
			ai += 1
			_add_shape_to_body(b_arch, sh_alintel, Transform3D(rot, xf.origin + rot * Vector3(0.0, 6.35, 0.0)), ai)
			ai += 1

	# 12. ParkedScooterColliders (compact BoxShape3D 0.76 x 1.10 x 1.35)
	if not scooter_xforms.is_empty():
		var b_scoot: StaticBody3D = _new_compound_body(parent, "ParkedScooterColliders")
		var sh_scoot := BoxShape3D.new()
		sh_scoot.size = Vector3(0.76, 1.10, 1.35)
		for i: int in range(scooter_xforms.size()):
			var xf: Transform3D = scooter_xforms[i]
			var rot: Basis = xf.basis.orthonormalized()
			_add_shape_to_body(b_scoot, sh_scoot, Transform3D(rot, xf.origin + Vector3(0.0, 0.55, 0.0)), i)


# ==============================================================================
# 6. AAA Stratum 2A Streetlamp Mie Cones, Halos, Pools & Contact Shadows
# ==============================================================================

static func _script_has_method(script_res: Script, method_name: StringName) -> bool:
	if script_res == null:
		return false
	var target: String = String(method_name)
	for info: Dictionary in script_res.get_script_method_list():
		if str(info.get("name", "")) == target:
			return true
	return false


static func _get_streetlamp_cone_mesh() -> ArrayMesh:
	var key: StringName = &"prop:streetlamp_mie_cone"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh

	# Open-ended 12-sided frustum (24 tris): top r=0.24 at Y=4.92 (UV.y=0), bot r=2.60 at Y=0.14 (UV.y=1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs: int = 12
	var y_top: float = 4.92
	var y_bot: float = 0.14
	var r_top: float = 0.24
	var r_bot: float = 2.60
	var slope_y: float = (r_bot - r_top) / maxf(y_top - y_bot, 0.1)

	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float((i + 1) % segs) / float(segs)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)
		var u0: float = float(i) / float(segs)
		var u1: float = float(i + 1) / float(segs)

		var t0 := Vector3(c0 * r_top, y_top, s0 * r_top)
		var t1 := Vector3(c1 * r_top, y_top, s1 * r_top)
		var b0 := Vector3(c0 * r_bot, y_bot, s0 * r_bot)
		var b1 := Vector3(c1 * r_bot, y_bot, s1 * r_bot)
		var n0 := Vector3(c0, slope_y, s0).normalized()
		var n1 := Vector3(c1, slope_y, s1).normalized()
		var n_mid: Vector3 = (n0 + n1).normalized()

		# Verify Godot 4 CW outward winding: (v2 - v0).cross(v1 - v0) aligns with n_mid
		var tri_n: Vector3 = (b1 - t0).cross(t1 - t0)
		if tri_n.dot(n_mid) >= 0.0:
			st.set_normal(n0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(t0)
			st.set_normal(n1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(t1)
			st.set_normal(n1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)

			st.set_normal(n0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(t0)
			st.set_normal(n1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
			st.set_normal(n0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(b0)
		else:
			st.set_normal(n0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(t0)
			st.set_normal(n1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
			st.set_normal(n1); st.set_uv(Vector2(u1, 0.0)); st.add_vertex(t1)

			st.set_normal(n0); st.set_uv(Vector2(u0, 0.0)); st.add_vertex(t0)
			st.set_normal(n0); st.set_uv(Vector2(u0, 1.0)); st.add_vertex(b0)
			st.set_normal(n1); st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)

	var mat: ShaderMaterial = _prop_mat_cache.get(&"lamp_mie_cone", null) as ShaderMaterial
	if mat == null:
		var sh := Shader.new()
		sh.code = _LAMP_MIE_CONE_SHADER_CODE
		mat = ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter(&"cone_color", Color(1.00, 0.74, 0.40, 1.0))
		mat.set_shader_parameter(&"cone_energy", 0.54)
		mat.set_shader_parameter(&"peak_alpha", 0.14)
		_prop_mat_cache[&"lamp_mie_cone"] = mat

	st.set_material(mat)
	var mesh: ArrayMesh = st.commit()
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, mat)
	_mesh_cache[key] = mesh
	return mesh


static func _get_streetlamp_halo_mesh() -> QuadMesh:
	var key: StringName = &"prop:streetlamp_halo_quad"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as QuadMesh
	var mat: ShaderMaterial = _prop_mat_cache.get(&"lamp_halo", null) as ShaderMaterial
	if mat == null:
		var sh := Shader.new()
		sh.code = _LAMP_HALO_SHADER_CODE
		mat = ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter(&"halo_color", Color(1.00, 0.75, 0.42, 1.0))
		mat.set_shader_parameter(&"halo_energy", 0.62)
		mat.set_shader_parameter(&"peak_alpha", 0.20)
		_prop_mat_cache[&"lamp_halo"] = mat
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	q.material = mat
	_mesh_cache[key] = q
	return q


static func _get_streetlamp_pool_mesh() -> PlaneMesh:
	var key: StringName = &"prop:streetlamp_pool_plane"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as PlaneMesh
	var mat: ShaderMaterial = _prop_mat_cache.get(&"lamp_pool", null) as ShaderMaterial
	if mat == null:
		var sh := Shader.new()
		sh.code = _LAMP_POOL_SHADER_CODE
		mat = ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter(&"pool_color", Color(1.00, 0.72, 0.36, 1.0))
		mat.set_shader_parameter(&"pool_energy", 0.42)
		mat.set_shader_parameter(&"peak_alpha", 0.11)
		_prop_mat_cache[&"lamp_pool"] = mat
	var pm := PlaneMesh.new()
	pm.size = Vector2(6.6, 6.6)
	pm.material = mat
	_mesh_cache[key] = pm
	return pm


static func _build_streetlamp_atmosphere_mmis(parent: Node3D, lamp_xforms: Array[Transform3D]) -> void:
	if lamp_xforms.is_empty():
		return
	var cone_xforms: Array[Transform3D] = []
	var halo_xforms: Array[Transform3D] = []
	var pool_xforms: Array[Transform3D] = []

	for xf: Transform3D in lamp_xforms:
		var lp: Vector3 = xf * Vector3(0.0, 5.10, 0.95)
		cone_xforms.append(Transform3D(Basis.IDENTITY, Vector3(lp.x, xf.origin.y, lp.z)))
		halo_xforms.append(Transform3D(Basis.IDENTITY, lp))
		var pool_y: float = maxf(0.036, _resolve_contact_shadow_y(Vector2(lp.x, lp.z)) + 0.004)
		pool_xforms.append(Transform3D(Basis.IDENTITY, Vector3(lp.x, pool_y, lp.z)))

	_create_grid_8x8_mmi(parent, "StreetlampConesMMI", _get_streetlamp_cone_mesh(), cone_xforms, false, false, 112.0, 12.0)
	_create_grid_8x8_mmi(parent, "StreetlampHalosMMI", _get_streetlamp_halo_mesh(), halo_xforms, false, false, 175.0, 16.0)
	_create_grid_8x8_mmi(parent, "StreetlampPoolsMMI", _get_streetlamp_pool_mesh(), pool_xforms, false, false, 120.0, 12.0)


static func _get_contact_ao_material() -> Material:
	var lib_script: Script = MaterialLibraryScript
	if _script_has_method(lib_script, &"get_contact_ao_shadow"):
		var mat_var: Variant = lib_script.call(&"get_contact_ao_shadow")
		if mat_var is Material:
			return mat_var as Material
	var cached: ShaderMaterial = _prop_mat_cache.get(&"contact_ao_fallback", null) as ShaderMaterial
	if cached != null:
		return cached
	var sh := Shader.new()
	sh.code = _CONTACT_AO_FALLBACK_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter(&"default_ao", Color(0.86, 0.14, 0.68, 0.0))
	_prop_mat_cache[&"contact_ao_fallback"] = mat
	return mat


static func _get_contact_shadow_quad_mesh() -> PlaneMesh:
	var key: StringName = &"prop:contact_shadow_quad"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as PlaneMesh
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.0, 1.0)
	pm.material = _get_contact_ao_material()
	_mesh_cache[key] = pm
	return pm


static func _append_contact_shadow(
	cs_xforms: Array[Transform3D],
	cs_customs: Array[Color],
	pos2: Vector2,
	yaw_rad: float,
	width_m: float,
	depth_m: float,
	strength: float,
	roundness: float,
	core_tight: float,
	override_y: float = -999.0
) -> void:
	var sy: float = override_y if override_y > -100.0 else _resolve_contact_shadow_y(pos2)
	var b: Basis = Basis(Vector3.UP, yaw_rad).scaled(Vector3(maxf(width_m, 0.2), 1.0, maxf(depth_m, 0.2)))
	cs_xforms.append(Transform3D(b, Vector3(pos2.x, sy, pos2.y)))
	cs_customs.append(Color(clampf(strength, 0.05, 0.92), clampf(roundness, 0.0, 1.0), clampf(core_tight, 0.15, 0.85), 0.0))


static func _extract_yaw(xf: Transform3D) -> float:
	var fwd: Vector3 = xf.basis.z
	return atan2(fwd.x, fwd.z)


static func _build_contact_shadows_mmi(
	parent: Node3D,
	sedan_xforms: Array[Transform3D],
	bench_xforms: Array[Transform3D],
	planter_xforms: Array[Transform3D],
	shelter_xforms: Array[Transform3D],
	bike_xforms: Array[Transform3D],
	barricade_xforms: Array[Transform3D],
	bin_xforms: Array[Transform3D],
	bollard_xforms: Array[Transform3D],
	lamp_xforms: Array[Transform3D],
	signal_xforms: Array[Transform3D],
	signage_xforms: Array[Transform3D],
	tree_xforms: Array[Transform3D],
	seating_wall_xforms: Array[Transform3D] = [],
	hedge_xforms: Array[Transform3D] = [],
	kiosk_xforms: Array[Transform3D] = [],
	hydrant_xforms: Array[Transform3D] = [],
	cabinet_xforms: Array[Transform3D] = [],
	newsbox_xforms: Array[Transform3D] = [],
	scooter_xforms: Array[Transform3D] = []
) -> void:
	var cs_xforms: Array[Transform3D] = []
	var cs_customs: Array[Color] = []

	for xf: Transform3D in sedan_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), _extract_yaw(xf), 2.35, 5.15, 0.86, 0.14, 0.68)
	for xf: Transform3D in bench_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), _extract_yaw(xf), 2.25, 0.95, 0.68, 0.24, 0.52)
	for xf: Transform3D in planter_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), _extract_yaw(xf), 3.00, 1.50, 0.74, 0.12, 0.62)
	for xf: Transform3D in seating_wall_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), _extract_yaw(xf), 3.55, 1.05, 0.72, 0.10, 0.60)
	for xf: Transform3D in hedge_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), _extract_yaw(xf), 2.45, 1.48, 0.66, 0.45, 0.48)
	for xf: Transform3D in kiosk_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), _extract_yaw(xf), 1.80, 1.15, 0.74, 0.15, 0.60)
	for xf: Transform3D in shelter_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), _extract_yaw(xf), 4.20, 2.00, 0.74, 0.14, 0.60)
	for xf: Transform3D in bike_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), _extract_yaw(xf), 2.75, 1.55, 0.58, 0.20, 0.46)
	for xf: Transform3D in barricade_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), _extract_yaw(xf), 2.95, 1.15, 0.74, 0.15, 0.60)
	for xf: Transform3D in bin_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), _extract_yaw(xf), 1.30, 0.85, 0.62, 0.55, 0.54)
	for xf: Transform3D in bollard_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), 0.0, 0.65, 0.65, 0.62, 0.90, 0.54)
	for xf: Transform3D in hydrant_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), 0.0, 0.75, 0.75, 0.64, 0.90, 0.54)
	for xf: Transform3D in cabinet_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), _extract_yaw(xf), 1.48, 1.02, 0.72, 0.14, 0.58)
	for xf: Transform3D in newsbox_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), _extract_yaw(xf), 0.92, 0.82, 0.64, 0.18, 0.54)
	for xf: Transform3D in scooter_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), _extract_yaw(xf), 0.95, 1.55, 0.66, 0.25, 0.54)
	for xf: Transform3D in lamp_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), 0.0, 1.05, 1.05, 0.62, 0.90, 0.54)
	for xf: Transform3D in signal_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), 0.0, 1.05, 1.05, 0.62, 0.90, 0.54)
	for xf: Transform3D in signage_xforms:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), _extract_yaw(xf), 1.15, 0.95, 0.62, 0.55, 0.54)
	for xf: Transform3D in tree_xforms:
		var t_sc: float = clampf(xf.basis.x.length(), 0.75, 1.35)
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(xf.origin.x, xf.origin.z), 0.0, 3.60 * t_sc, 3.60 * t_sc, 0.48, 1.00, 0.26)
	# All 16 Blue-Light Emergency Callboxes
	for cb: Vector3 in SchemasScript.CALLBOX_POSITIONS:
		_append_contact_shadow(cs_xforms, cs_customs, Vector2(cb.x, cb.z), 0.0, 1.25, 1.25, 0.70, 0.75, 0.56)
	# All 4 Bell Tower Plaza Ceramic Resonance Couplers (+-28, +-28 at Boss Plaza Y = +0.033m)
	var plaza_corner_coords: Array[Vector2] = [
		Vector2(-28.0, -28.0),
		Vector2(28.0, -28.0),
		Vector2(-28.0, 28.0),
		Vector2(28.0, 28.0),
	]
	for pc: Vector2 in plaza_corner_coords:
		_append_contact_shadow(cs_xforms, cs_customs, pc, 0.0, 2.90, 2.90, 0.76, 0.25, 0.60, 0.033)

	_create_grid_8x8_mmi(
		parent,
		"ContactShadowsMMI",
		_get_contact_shadow_quad_mesh(),
		cs_xforms,
		false,
		false,
		118.0,
		12.0,
		false,
		[],
		true,
		cs_customs
	)


# ==============================================================================
# 7. AAA 12-Category Grounded Campus Storytelling Prop Meshes (GLB-First + Procedural Fallback)
# ==============================================================================

static func _get_planter_bed_mesh() -> Mesh:
	if _is_glb_available(&"prop_planter_bed"):
		var gk: StringName = &"prop:planter_bed:glb"
		if _mesh_cache.has(gk):
			return _mesh_cache[gk] as Mesh
		var gm: Mesh = _extract_glb_single_mesh(&"prop_planter_bed")
		if gm != null:
			_mesh_cache[gk] = gm
			return gm
	var key: StringName = &"prop:planter_bed"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh
	var st_stone: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_shrub: SurfaceTool = ArchPrimitivesScript.begin_surface()
	# Brick/limestone planter base (2.60 x 0.68 x 1.10m) + beveled coping cap
	ArchPrimitivesScript.add_box(st_stone, Vector3(0.0, 0.30, 0.0), Vector3(2.50, 0.60, 1.00), _vc(0.60, 0.36, 0.0, 0.05), _vc(0.88, 0.18, 0.0, 0.05))
	ArchPrimitivesScript.add_box(st_stone, Vector3(0.0, 0.66, 0.0), Vector3(2.60, 0.12, 1.10), _vc(0.74, 0.22, 0.0, 0.20), _vc(0.96, 0.08, 0.0, 0.20))
	# 3 sculpted wet boxwood/holly shrub mounds
	for sx: float in [-0.72, 0.0, 0.72]:
		var sr: float = 0.48 if absf(sx) < 0.1 else 0.42
		ArchPrimitivesScript.add_cylinder(st_shrub, Vector3(sx, 0.64, 0.0), sr, sr * 0.78, 0.24, 8, true, true, _vc(0.54, 0.28, 0.0, 0.20), _vc(0.84, 0.12, 0.0, 0.20))
		ArchPrimitivesScript.add_cylinder(st_shrub, Vector3(sx, 0.86, 0.0), sr * 0.76, sr * 0.22, 0.20, 8, true, true, _vc(0.68, 0.18, 0.0, 0.20), _vc(0.95, 0.06, 0.0, 0.20))
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_stone, MaterialLibraryScript.get_indiana_limestone(&"trim"), mesh, false)
	ArchPrimitivesScript.commit_surface(st_shrub, MaterialLibraryScript.get_foliage(), mesh, true, 48.0)
	_mesh_cache[key] = mesh
	return mesh


static func _get_parked_sedan_mesh() -> Mesh:
	if _is_glb_available(&"prop_parked_sedan"):
		var gk: StringName = &"prop:parked_sedan:glb"
		if _mesh_cache.has(gk):
			return _mesh_cache[gk] as Mesh
		var gm: Mesh = _extract_glb_single_mesh(&"prop_parked_sedan")
		if gm != null:
			_mesh_cache[gk] = gm
			return gm
	var key: StringName = &"prop:parked_sedan"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh
	var st_body: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_trim: SurfaceTool = ArchPrimitivesScript.begin_surface()
	# Surface 0: White-base clearcoat bodywork (tinted per instance by MultiMesh use_colors=true!)
	var cb_lo := Color(0.76, 0.76, 0.76, 1.0)
	var cb_hi := Color(0.98, 0.98, 0.98, 1.0)
	ArchPrimitivesScript.add_box(st_body, Vector3(0.0, 0.56, 0.0), Vector3(1.80, 0.56, 4.42), cb_lo, cb_hi)
	ArchPrimitivesScript.add_tapered_prism(st_body, Vector3(0.0, 0.84, -0.10), Vector2(1.66, 2.38), Vector2(1.36, 1.62), 0.56, cb_lo, cb_hi)
	# Surface 1: Dark wet glass greenhouse strip, bumpers & 4 grounded wheels (Y=0.0..0.64m)
	var ct_lo: Color = _vc(0.45, 0.35, 0.0, 0.30)
	var ct_hi: Color = _vc(0.80, 0.15, 0.0, 0.30)
	ArchPrimitivesScript.add_box(st_trim, Vector3(0.0, 0.36, 2.22), Vector3(1.76, 0.28, 0.12), ct_lo, ct_hi)
	ArchPrimitivesScript.add_box(st_trim, Vector3(0.0, 0.36, -2.22), Vector3(1.76, 0.28, 0.12), ct_lo, ct_hi)
	ArchPrimitivesScript.add_box(st_trim, Vector3(0.0, 1.08, -0.10), Vector3(1.52, 0.38, 1.92), ct_lo, ct_hi)
	var wheel_basis := Basis(Vector3.FORWARD, PI * 0.5)
	for wx: float in [-0.84, 0.84]:
		for wz: float in [-1.36, 1.36]:
			ArchPrimitivesScript.add_cylinder(st_trim, Vector3(wx - 0.12, 0.32, wz), 0.32, 0.32, 0.24, 10, true, true, ct_lo, ct_hi, wheel_basis)
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	body_mat.metallic = 0.55
	body_mat.roughness = 0.24
	body_mat.clearcoat_enabled = true
	body_mat.clearcoat = 0.88
	body_mat.clearcoat_roughness = 0.06
	body_mat.vertex_color_use_as_albedo = true
	body_mat.vertex_color_is_srgb = false
	var trim_mat := StandardMaterial3D.new()
	trim_mat.albedo_color = Color(0.06, 0.07, 0.09, 1.0)
	trim_mat.metallic = 0.25
	trim_mat.roughness = 0.28
	trim_mat.vertex_color_use_as_albedo = false
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_body, body_mat, mesh, false)
	ArchPrimitivesScript.commit_surface(st_trim, trim_mat, mesh, true, 38.0)
	_mesh_cache[key] = mesh
	return mesh


static func _get_traffic_signal_mesh() -> Mesh:
	if _is_glb_available(&"prop_traffic_signal"):
		var gk: StringName = &"prop:traffic_signal:glb"
		if _mesh_cache.has(gk):
			return _mesh_cache[gk] as Mesh
		var gm: Mesh = _extract_glb_single_mesh(&"prop_traffic_signal")
		if gm != null:
			_mesh_cache[gk] = gm
			return gm
	var key: StringName = &"prop:traffic_signal"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_lens: SurfaceTool = ArchPrimitivesScript.begin_surface()
	# Fluted cast-iron mast (H=5.55m) + cantilever arm reaching +Z over roadway + hooded signal box
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 0.0, 0.0), 0.22, 0.16, 0.42, 8, true, true, _vc(0.58, 0.34, 0.0, 0.30), _vc(0.86, 0.16, 0.0, 0.30))
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 0.42, 0.0), 0.14, 0.10, 5.13, 8, true, true, _vc(0.64, 0.24, 0.0, 0.35), _vc(0.95, 0.08, 0.0, 0.35))
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 5.38, 1.55), Vector3(0.14, 0.14, 3.10), _vc(0.68, 0.18, 0.0, 0.35), _vc(0.95, 0.08, 0.0, 0.35))
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 4.92, 2.75), Vector3(0.36, 0.92, 0.34), _vc(0.62, 0.22, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 1.35, 0.14), Vector3(0.18, 0.28, 0.14), _vc(0.64, 0.22, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
	# Muted LED lenses (red/amber/green faces)
	for sx: float in [-0.195, 0.195]:
		ArchPrimitivesScript.add_box(st_lens, Vector3(sx, 5.18, 2.75), Vector3(0.04, 0.19, 0.19), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
		ArchPrimitivesScript.add_box(st_lens, Vector3(sx, 4.92, 2.75), Vector3(0.04, 0.19, 0.19), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
		ArchPrimitivesScript.add_box(st_lens, Vector3(sx, 4.66, 2.75), Vector3(0.04, 0.19, 0.19), _vc(0.95, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), mesh, true, 38.0)
	ArchPrimitivesScript.commit_surface(st_lens, MaterialLibraryScript.get_emissive_accent(Color(0.98, 0.56, 0.16), 1.9), mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func _build_fallback_bus_map_texture() -> ImageTexture:
	var cache_key: String = "fallback:bus_shelter_map"
	if _prop_tex_cache.has(cache_key):
		return _prop_tex_cache[cache_key] as ImageTexture
	var w: int = 64
	var h: int = 96
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color(0.075, 0.095, 0.125, 1.0)
	var gold := Color(0.80, 0.66, 0.34, 1.0)
	var steel := Color(0.36, 0.64, 0.80, 1.0)
	img.fill(bg)
	for x: int in range(w):
		for y: int in range(h):
			if x < 3 or x >= w - 3 or y < 3 or y >= h - 3:
				img.set_pixel(x, y, gold)
			elif y >= 6 and y < 18 and x >= 6 and x < w - 6:
				img.set_pixel(x, y, gold.darkened(0.25))
			elif (y == 44 or y == 66) and x >= 10 and x < w - 10:
				img.set_pixel(x, y, gold)
			elif (x == 22 or x == 44) and y >= 24 and y < 84:
				img.set_pixel(x, y, steel)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_prop_tex_cache[cache_key] = tex
	return tex


static func _get_bus_shelter_mesh() -> Mesh:
	if _is_glb_available(&"prop_bus_shelter"):
		var gk: StringName = &"prop:bus_shelter:glb"
		if _mesh_cache.has(gk):
			return _mesh_cache[gk] as Mesh
		var gm: Mesh = _extract_glb_single_mesh(&"prop_bus_shelter")
		if gm != null:
			var map_tex_glb: Texture2D = _load_prop_texture_safe("res://assets/textures/props/bus_shelter_map.png")
			if map_tex_glb != null and gm.get_surface_count() > 1:
				var s1_mat: Material = gm.surface_get_material(1)
				if s1_mat is StandardMaterial3D and (s1_mat as StandardMaterial3D).albedo_texture == null:
					gm = gm.duplicate(false) as Mesh
					var dup_mat: StandardMaterial3D = (s1_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					dup_mat.albedo_texture = map_tex_glb
					dup_mat.emission_enabled = true
					dup_mat.emission_texture = map_tex_glb
					dup_mat.emission = Color(1.0, 1.0, 1.0, 1.0)
					dup_mat.emission_energy_multiplier = 0.55
					gm.surface_set_material(1, dup_mat)
			_mesh_cache[gk] = gm
			return gm
	var key: StringName = &"prop:bus_shelter"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh
	var map_tex: Texture2D = _load_prop_texture_safe("res://assets/textures/props/bus_shelter_map.png")
	var st_frame: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_map: SurfaceTool = ArchPrimitivesScript.begin_surface()
	# Dark steel frame, cantilevered rain roof, internal bench & back frame (3.80 x 2.55 x 1.65m)
	var cf0: Color = _vc(0.58, 0.30, 0.0, 0.35)
	var cf1: Color = _vc(0.92, 0.10, 0.0, 0.35)
	for px: float in [-1.80, 0.0, 1.80]:
		ArchPrimitivesScript.add_box(st_frame, Vector3(px, 1.24, -0.74), Vector3(0.10, 2.48, 0.10), cf0, cf1)
	for fx: float in [-1.80, 1.80]:
		ArchPrimitivesScript.add_box(st_frame, Vector3(fx, 1.24, 0.62), Vector3(0.09, 2.48, 0.09), cf0, cf1)
	ArchPrimitivesScript.add_box(st_frame, Vector3(0.0, 2.48, -0.02), Vector3(3.80, 0.14, 1.65), cf0, cf1)
	ArchPrimitivesScript.add_box(st_frame, Vector3(0.0, 1.22, -0.76), Vector3(3.56, 2.10, 0.05), cf0, cf1)
	ArchPrimitivesScript.add_box(st_frame, Vector3(-0.35, 0.46, -0.42), Vector3(2.10, 0.08, 0.46), cf0, cf1)
	ArchPrimitivesScript.add_box(st_frame, Vector3(1.36, 1.24, -0.06), Vector3(0.14, 2.12, 1.26), cf0, cf1)
	# Surface 1: Backlit CityBus transit route map display on right end panel
	var vc_w := Color(1.0, 1.0, 1.0, 1.0)
	_add_quad_explicit_uv(
		st_map,
		Vector3(1.28, 0.42, 0.48), Vector2(0.0, 1.0),
		Vector3(1.28, 0.42, -0.60), Vector2(1.0, 1.0),
		Vector3(1.28, 2.04, -0.60), Vector2(1.0, 0.0),
		Vector3(1.28, 2.04, 0.48), Vector2(0.0, 0.0),
		Vector3.LEFT,
		vc_w
	)
	_add_quad_explicit_uv(
		st_map,
		Vector3(1.44, 0.42, -0.60), Vector2(0.0, 1.0),
		Vector3(1.44, 0.42, 0.48), Vector2(1.0, 1.0),
		Vector3(1.44, 2.04, 0.48), Vector2(1.0, 0.0),
		Vector3(1.44, 2.04, -0.60), Vector2(0.0, 0.0),
		Vector3.RIGHT,
		vc_w
	)
	if map_tex == null:
		map_tex = _build_fallback_bus_map_texture()
	var map_mat := StandardMaterial3D.new()
	map_mat.albedo_texture = map_tex
	map_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	map_mat.emission_enabled = true
	map_mat.emission = Color(1.0, 1.0, 1.0, 1.0)
	map_mat.emission_texture = map_tex
	map_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	map_mat.emission_energy_multiplier = 0.55
	map_mat.roughness = 0.24
	map_mat.vertex_color_use_as_albedo = false
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_frame, MaterialLibraryScript.get_dark_metal(), mesh, false)
	ArchPrimitivesScript.commit_surface(st_map, map_mat, mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func _get_wrought_railing_mesh() -> Mesh:
	if _is_glb_available(&"prop_wrought_railing"):
		var gk: StringName = &"prop:wrought_railing:glb"
		if _mesh_cache.has(gk):
			return _mesh_cache[gk] as Mesh
		var gm: Mesh = _extract_glb_single_mesh(&"prop_wrought_railing")
		if gm != null:
			_mesh_cache[gk] = gm
			return gm
	var key: StringName = &"prop:wrought_railing"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh
	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var c0: Color = _vc(0.58, 0.30, 0.0, 0.35)
	var c1: Color = _vc(0.94, 0.08, 0.0, 0.35)
	# Twin end posts + top & bottom rails + 11 vertical pickets (2.80 x 1.05 x 0.10m)
	for px: float in [-1.36, 1.36]:
		ArchPrimitivesScript.add_box(st, Vector3(px, 0.525, 0.0), Vector3(0.08, 1.05, 0.08), c0, c1)
	ArchPrimitivesScript.add_box(st, Vector3(0.0, 0.96, 0.0), Vector3(2.74, 0.06, 0.07), c0, c1)
	ArchPrimitivesScript.add_box(st, Vector3(0.0, 0.16, 0.0), Vector3(2.74, 0.05, 0.06), c0, c1)
	for bi: int in range(11):
		var bx: float = -1.10 + float(bi) * 0.22
		ArchPrimitivesScript.add_box(st, Vector3(bx, 0.56, 0.0), Vector3(0.032, 0.76, 0.032), c0, c1)
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st, MaterialLibraryScript.get_dark_metal(), mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func _get_trash_bin_mesh() -> Mesh:
	if _is_glb_available(&"prop_trash_bin"):
		var gk: StringName = &"prop:trash_bin:glb"
		if _mesh_cache.has(gk):
			return _mesh_cache[gk] as Mesh
		var gm: Mesh = _extract_glb_single_mesh(&"prop_trash_bin")
		if gm != null:
			_mesh_cache[gk] = gm
			return gm
	var key: StringName = &"prop:trash_bin"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh
	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var c0: Color = _vc(0.56, 0.32, 0.0, 0.35)
	var c1: Color = _vc(0.90, 0.12, 0.0, 0.35)
	# Paired waste + recycling bins (1.05 x 0.96 x 0.54m)
	for ox: float in [-0.27, 0.27]:
		ArchPrimitivesScript.add_cylinder(st, Vector3(ox, 0.0, 0.0), 0.24, 0.25, 0.78, 8, true, true, c0, c1)
		ArchPrimitivesScript.add_cylinder(st, Vector3(ox, 0.78, 0.0), 0.26, 0.18, 0.18, 8, true, true, c0, c1)
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st, MaterialLibraryScript.get_dark_metal(), mesh, true, 38.0)
	_mesh_cache[key] = mesh
	return mesh


static func _get_bollard_mesh() -> Mesh:
	if _is_glb_available(&"prop_bollard"):
		var gk: StringName = &"prop:bollard:glb"
		if _mesh_cache.has(gk):
			return _mesh_cache[gk] as Mesh
		var gm: Mesh = _extract_glb_single_mesh(&"prop_bollard")
		if gm != null:
			_mesh_cache[gk] = gm
			return gm
	var key: StringName = &"prop:bollard"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh
	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var c0: Color = _vc(0.58, 0.32, 0.0, 0.35)
	var c1: Color = _vc(0.95, 0.08, 0.0, 0.35)
	ArchPrimitivesScript.add_cylinder(st, Vector3(0.0, 0.0, 0.0), 0.11, 0.105, 0.80, 8, true, true, c0, c1)
	ArchPrimitivesScript.add_cylinder(st, Vector3(0.0, 0.80, 0.0), 0.105, 0.04, 0.08, 8, true, true, c0, c1)
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st, MaterialLibraryScript.get_dark_metal(), mesh, true, 38.0)
	_mesh_cache[key] = mesh
	return mesh


static func _get_caution_cone_mesh() -> Mesh:
	if _is_glb_available(&"prop_caution_cone"):
		var gk: StringName = &"prop:caution_cone:glb"
		if _mesh_cache.has(gk):
			return _mesh_cache[gk] as Mesh
		var gm: Mesh = _extract_glb_single_mesh(&"prop_caution_cone")
		if gm != null:
			_mesh_cache[gk] = gm
			return gm
	var key: StringName = &"prop:caution_cone"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh
	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_box(st, Vector3(0.0, 0.03, 0.0), Vector3(0.36, 0.06, 0.36), _vc(0.45, 0.35, 0.0, 0.0), _vc(0.65, 0.25, 0.0, 0.0))
	ArchPrimitivesScript.add_cylinder(st, Vector3(0.0, 0.06, 0.0), 0.13, 0.035, 0.64, 8, true, true, _vc(0.75, 0.15, 0.0, 0.0), _vc(0.98, 0.05, 0.0, 0.0))
	var cone_mat := StandardMaterial3D.new()
	cone_mat.albedo_color = Color(0.62, 0.24, 0.07, 1.0)
	cone_mat.roughness = 0.42
	cone_mat.metallic = 0.0
	cone_mat.vertex_color_use_as_albedo = false
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st, cone_mat, mesh, true, 38.0)
	_mesh_cache[key] = mesh
	return mesh


static func _get_storm_grate_mesh() -> Mesh:
	if _is_glb_available(&"prop_storm_grate"):
		var gk: StringName = &"prop:storm_grate:glb"
		if _mesh_cache.has(gk):
			return _mesh_cache[gk] as Mesh
		var gm: Mesh = _extract_glb_single_mesh(&"prop_storm_grate")
		if gm != null:
			_mesh_cache[gk] = gm
			return gm
	var key: StringName = &"prop:storm_grate"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh
	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var c0: Color = _vc(0.55, 0.35, 0.0, 0.30)
	var c1: Color = _vc(0.90, 0.15, 0.0, 0.30)
	# Flush wet cast-iron slotted curb storm-drain grate (0.90 x 0.04 x 0.55m, zero "hatch" naming)
	ArchPrimitivesScript.add_box(st, Vector3(0.0, 0.014, -0.245), Vector3(0.90, 0.028, 0.06), c0, c1)
	ArchPrimitivesScript.add_box(st, Vector3(0.0, 0.014, 0.245), Vector3(0.90, 0.028, 0.06), c0, c1)
	ArchPrimitivesScript.add_box(st, Vector3(-0.42, 0.014, 0.0), Vector3(0.06, 0.028, 0.43), c0, c1)
	ArchPrimitivesScript.add_box(st, Vector3(0.42, 0.014, 0.0), Vector3(0.06, 0.028, 0.43), c0, c1)
	ArchPrimitivesScript.add_box(st, Vector3(0.0, 0.005, 0.0), Vector3(0.78, 0.010, 0.43), _vc(0.20, 0.50, 0.0, 0.30), _vc(0.28, 0.45, 0.0, 0.30))
	for si: int in range(7):
		var sx: float = -0.33 + float(si) * 0.11
		ArchPrimitivesScript.add_box(st, Vector3(sx, 0.018, 0.0), Vector3(0.045, 0.020, 0.43), c0, c1)
	var grate_mat := StandardMaterial3D.new()
	grate_mat.albedo_color = Color(0.12, 0.13, 0.145, 1.0)
	grate_mat.metallic = 0.78
	grate_mat.roughness = 0.27
	grate_mat.vertex_color_use_as_albedo = false
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st, grate_mat, mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func _build_fallback_wet_leaves_texture() -> ImageTexture:
	var cache_key: String = "fallback:wet_autumn_leaves"
	if _prop_tex_cache.has(cache_key):
		return _prop_tex_cache[cache_key] as ImageTexture
	var sz: int = 128
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.28, 0.18, 0.10, 0.0))
	var palette: Array[Color] = [
		Color(0.43, 0.27, 0.13, 1.0),
		Color(0.26, 0.16, 0.09, 1.0),
		Color(0.35, 0.18, 0.12, 1.0),
		Color(0.42, 0.35, 0.16, 1.0),
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 18691031
	for li: int in range(22):
		var cx: float = rng.randf_range(18.0, 110.0)
		var cy: float = rng.randf_range(18.0, 110.0)
		var rx: float = rng.randf_range(7.0, 13.0)
		var ry: float = rng.randf_range(4.5, 8.5)
		var ang: float = rng.randf_range(0.0, TAU)
		var ca: float = cos(ang)
		var sa: float = sin(ang)
		var col: Color = palette[li % palette.size()]
		var ix0: int = maxi(0, int(floor(cx - 15.0)))
		var ix1: int = mini(sz - 1, int(ceil(cx + 15.0)))
		var iy0: int = maxi(0, int(floor(cy - 15.0)))
		var iy1: int = mini(sz - 1, int(ceil(cy + 15.0)))
		for y: int in range(iy0, iy1 + 1):
			for x: int in range(ix0, ix1 + 1):
				var dx: float = float(x) - cx
				var dy: float = float(y) - cy
				var lx: float = (dx * ca + dy * sa) / rx
				var ly: float = (-dx * sa + dy * ca) / ry
				var d2: float = lx * lx + ly * ly
				if d2 <= 1.0:
					img.set_pixel(x, y, col)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_prop_tex_cache[cache_key] = tex
	return tex


static func _get_wet_leaves_mesh() -> ArrayMesh:
	var key: StringName = &"prop:wet_autumn_leaves"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vc := Color(1.0, 1.0, 1.0, 1.0)
	# 4 gently arched ground-hugging overlapping leaf-cluster quads (1.40 x 0.04 x 1.40m)
	var patches: Array = [
		[Vector3(0.0, 0.008, 0.0), 0.70, 0.0, 0.0],
		[Vector3(0.24, 0.015, -0.18), 0.46, 0.9, 0.03],
		[Vector3(-0.26, 0.013, 0.20), 0.48, 2.1, -0.03],
		[Vector3(0.14, 0.017, 0.26), 0.42, 3.7, 0.025],
	]
	for pv: Variant in patches:
		var pa: Array = pv as Array
		var ctr: Vector3 = pa[0] as Vector3
		var hs: float = float(pa[1])
		var rot_y: float = float(pa[2])
		var tilt: float = float(pa[3])
		var b: Basis = Basis(Vector3.UP, rot_y) * Basis(Vector3.RIGHT, tilt)
		var n: Vector3 = (b * Vector3.UP).normalized()
		var p0: Vector3 = ctr + b * Vector3(-hs, 0.0, -hs)
		var p1: Vector3 = ctr + b * Vector3(hs, 0.0, -hs)
		var p2: Vector3 = ctr + b * Vector3(hs, 0.0, hs)
		var p3: Vector3 = ctr + b * Vector3(-hs, 0.0, hs)
		_add_quad_explicit_uv(st, p0, Vector2(0.0, 0.0), p1, Vector2(1.0, 0.0), p2, Vector2(1.0, 1.0), p3, Vector2(0.0, 1.0), n, vc)

	var leaf_tex: Texture2D = _load_prop_texture_safe("res://assets/textures/props/wet_autumn_leaves_rgba.png")
	if leaf_tex == null:
		leaf_tex = _build_fallback_wet_leaves_texture()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = leaf_tex
	mat.albedo_color = Color(0.92, 0.90, 0.88, 1.0)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	mat.alpha_scissor_threshold = 0.48
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.54
	mat.metallic = 0.0
	mat.metallic_specular = 0.52
	mat.vertex_color_use_as_albedo = false
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st, mat, mesh, false)
	_mesh_cache[key] = mesh
	return mesh


# ==============================================================================
# 8. AAA 12-Category Grounded Campus Storytelling Prop Populators
# ==============================================================================

static func _is_curb_bay_clear(p2: Vector2, prop_radius: float) -> bool:
	# Dedicated validator for curb-pocket & parallel-layby parked sedans (skips _is_on_any_road while enforcing
	# ALL landmarks, dynamic infill buildings/walls, callboxes, steam tunnel entries, vehicle spawns,
	# dynamic props, VP02 foreground cone, and expanded r=8.0m Witt hub!).
	if not p2.is_finite() or absf(p2.x) > 380.0 or absf(p2.y) > 380.0:
		return false
	if absf(p2.x) < 46.0 and absf(p2.y) < 46.0:
		return false
	if p2.x >= -48.0 and p2.x <= -14.0 and p2.y >= 270.0 and p2.y <= 300.0:
		return false
	if p2.distance_to(WITT_HUB_EXCLUSION_POS) < (8.0 + prop_radius):
		return false
	var vehicle_spawns: Array[Vector2] = [
		Vector2(145.0, -138.0),
		Vector2(238.0, -96.0),
		Vector2(-304.0, 289.0),
		Vector2(160.0, 204.0),
	]
	for vs: Vector2 in vehicle_spawns:
		if p2.distance_to(vs) < (5.5 + prop_radius):
			return false
	var dynamic_props: Array[Vector2] = [
		Vector2(155.0, -142.0),
		Vector2(71.0, -60.0),
		Vector2(71.0, 20.0),
		Vector2(80.0, -145.0),
		Vector2(-193.0, 240.0),
		Vector2(242.0, -122.0),
	]
	for dp: Vector2 in dynamic_props:
		if p2.distance_to(dp) < (4.0 + prop_radius):
			return false
	if p2.distance_to(Vector2(145.0, -143.0)) < (4.5 + prop_radius):
		return false
	if p2.distance_to(Vector2(145.0, -155.0)) < (5.0 + prop_radius):
		return false
	for rect: Rect2 in _get_landmark_exclusion_rects():
		if rect.grow(prop_radius).has_point(p2):
			return false
	var infill_pad: float = minf(prop_radius, 1.0)
	for infill_rect: Rect2 in _get_infill_exclusion_rects():
		if infill_rect.grow(infill_pad).has_point(p2):
			return false
	for cb: Vector3 in SchemasScript.CALLBOX_POSITIONS:
		if p2.distance_to(Vector2(cb.x, cb.z)) < (5.0 + prop_radius):
			return false
	for h_val: Variant in SchemasScript.STEAM_HATCH_POSITIONS.values():
		var hp: Vector3 = h_val as Vector3
		if p2.distance_to(Vector2(hp.x, hp.z)) < (4.5 + prop_radius):
			return false
	return true


static func _populate_parked_sedans(
	sedans: Array[Transform3D],
	colors: Array[Color],
	lamps: Array[Transform3D],
	trees: Array[Transform3D],
	shelters: Array[Transform3D]
) -> void:
	# 7 realistic wet-night automotive sRGB paints converted via .srgb_to_linear() (matches vehicle_clearcoat_rain!)
	var paint_palette: Array[Color] = [
		Color(0.20, 0.22, 0.25, 1.0).srgb_to_linear(),  # Charcoal
		Color(0.16, 0.24, 0.40, 1.0).srgb_to_linear(),  # Midnight navy
		Color(0.62, 0.65, 0.70, 1.0).srgb_to_linear(),  # Metallic silver
		Color(0.46, 0.14, 0.16, 1.0).srgb_to_linear(),  # Dark burgundy
		Color(0.84, 0.86, 0.88, 1.0).srgb_to_linear(),  # Pearl off-white
		Color(0.16, 0.28, 0.24, 1.0).srgb_to_linear(),  # Dark forest slate
		Color(0.32, 0.38, 0.46, 1.0).srgb_to_linear(),  # Steel blue-gray
	]
	# Reconciled zero-lane-overlap double-curb bays (28 -> ~84 sedans):
	var bays: Array = []
	# 1. State St South curb pocket Z=293.05 starting X=-6 (+0.46m clear of EB pulled-over bus 291.68;
	#    explicitly skips VP02 foreground X[-48,-14], crosswalks X=+6,+52,+120,+188 & shelters!)
	for sx: float in [
		-6.0, 14.0, 24.0, 32.0, 40.0, 62.0, 70.0, 78.0, 94.0, 102.0,
		132.0, 144.0, 154.0, 172.0, 180.0, 198.0, 222.0, 234.0,
		292.0, 306.0, 320.0, -68.0, -82.0, -96.0, -118.0, -142.0, -214.0, -236.0
	]:
		bays.append([Vector2(sx, 293.05), PI * 0.5, 0.015])
	# 2. State St North flush parallel layby Z=271.0 (100% north of Z=273.0 sidewalk & 100% clear of WB traffic Z=278.6!)
	for sx: float in [
		-4.0, 14.0, 26.0, 36.0, 44.0, 68.0, 76.0, 94.0, 104.0,
		138.0, 148.0, 168.0, 178.0, 196.0, 214.0,
		294.0, 308.0, -66.0, -84.0, -104.0, -138.0, -214.0, -238.0
	]:
		bays.append([Vector2(sx, 271.0), -PI * 0.5, -1.0])
	# 3. State St South apron bays Z=299.2 (south of StateS sidewalk 297.0)
	for sx: float in [32.0, 46.0, 84.0, 98.0, 152.0, 166.0, 200.0, -74.0, -108.0]:
		bays.append([Vector2(sx, 299.2), PI * 0.5, -1.0])
	# 4. Grant St off-sidewalk bays (X=253.2 & X=276.8)
	for gz: float in [-180.0, -152.0, -72.0, -16.0, 18.0, 56.0, 92.0, 138.0, 172.0, 208.0, 236.0]:
		bays.append([Vector2(253.2, gz), PI, -1.0])
	for gz: float in [-166.0, -64.0, -12.0, 52.0, 88.0, 128.0, 164.0, 204.0, 240.0]:
		bays.append([Vector2(276.8, gz), 0.0, -1.0])
	# 5. University St off-sidewalk bays (X=-197.2 & X=-172.8)
	for uz: float in [-236.0, -196.0, -156.0, -92.0, 24.0, 62.0, 104.0, 156.0, 198.0, 226.0]:
		bays.append([Vector2(-197.2, uz), PI, -1.0])
	for uz: float in [-220.0, -176.0, -136.0, -86.0, 14.0, 72.0, 126.0, 176.0, 214.0]:
		bays.append([Vector2(-172.8, uz), 0.0, -1.0])
	# 6. Stadium Ave, Mitch Daniels Blvd & Third St off-sidewalk bays
	for sx: float in [-290.0, -246.0, -124.0, -86.0, 16.0, 92.0, 238.0]:
		bays.append([Vector2(sx, -354.0), -PI * 0.5, -1.0])
		bays.append([Vector2(sx + 18.0, -326.0), PI * 0.5, -1.0])
	for sx: float in [-210.0, -148.0, -88.0, -24.0, 36.0, 88.0]:
		bays.append([Vector2(sx, 343.2), -PI * 0.5, -1.0])
		bays.append([Vector2(sx + 14.0, 366.8), PI * 0.5, -1.0])
	for sx: float in [-322.0, -284.0, -238.0]:
		bays.append([Vector2(sx, -36.5), -PI * 0.5, -1.0])
		bays.append([Vector2(sx + 12.0, -14.2), PI * 0.5, -1.0])
	# 7. Expanded outer residence, State St West, Stadium East & Grant/Univ perimeter bays
	for sx: float in [-342.0, -278.0, -252.0, -162.0, -126.0, 244.0, 336.0]:
		bays.append([Vector2(sx, 271.0), -PI * 0.5, -1.0])
		bays.append([Vector2(sx + 10.0, 299.2), PI * 0.5, -1.0])
	for sx: float in [-354.0, -318.0, -162.0, -48.0, 52.0, 128.0, 212.0, 274.0]:
		bays.append([Vector2(sx, -354.0), -PI * 0.5, -1.0])
		bays.append([Vector2(sx + 12.0, -326.0), PI * 0.5, -1.0])
	for uz: float in [-278.0, -118.0, -4.0, 42.0, 84.0, 134.0, 178.0, 242.0]:
		bays.append([Vector2(-197.2, uz), PI, -1.0])
		bays.append([Vector2(-172.8, uz + 10.0), 0.0, -1.0])
	for gz: float in [-226.0, -198.0, -124.0, -36.0, 34.0, 74.0, 114.0, 152.0, 192.0, 314.0, 342.0]:
		bays.append([Vector2(253.2, gz), PI, -1.0])
		bays.append([Vector2(276.8, gz + 10.0), 0.0, -1.0])

	for i: int in range(bays.size()):
		if sedans.size() >= 116:
			break
		var entry: Array = bays[i] as Array
		var p2: Vector2 = entry[0] as Vector2
		var yaw: float = float(entry[1])
		var y_override: float = float(entry[2])
		if not _is_curb_bay_clear(p2, 2.3):
			continue
		if not _far_enough_from_list(p2, lamps, 2.2):
			continue
		if not _far_enough_from_list(p2, trees, 3.0):
			continue
		if not _far_enough_from_list(p2, shelters, 4.2):
			continue
		if not _far_enough_from_list(p2, sedans, 5.6):
			continue
		var sy: float = y_override if y_override >= 0.0 else _sample_surface_y(p2)
		sedans.append(_xf_yaw(Vector3(p2.x, sy, p2.y), yaw))
		colors.append(paint_palette[(i * 5 + 1) % paint_palette.size()])


static func _populate_traffic_signals(
	signals: Array[Transform3D],
	lamps: Array[Transform3D]
) -> void:
	# 22 hooded cantilever traffic signals: State St hero mid-block crossings X=+6, +52, +120, +188 + all arterial corners
	var spots: Array = [
		# State St hero mid-block crossings (visible in VP02!)
		[Vector2(6.0, 274.6), 0.0],
		[Vector2(6.0, 295.4), PI],
		[Vector2(52.0, 274.6), 0.0],
		[Vector2(52.0, 295.4), PI],
		[Vector2(120.0, 274.6), 0.0],
		[Vector2(120.0, 295.4), PI],
		[Vector2(188.0, 274.6), 0.0],
		[Vector2(188.0, 295.4), PI],
		# State St x N. University St corners
		[Vector2(-173.2, 274.4), 0.0],
		[Vector2(-175.0, 295.6), PI],
		[Vector2(-194.5, 274.4), 0.0],
		[Vector2(-194.5, 295.6), PI],
		# State St x N. Grant St corners
		[Vector2(256.0, 274.4), 0.0],
		[Vector2(256.0, 295.6), PI],
		[Vector2(274.0, 274.4), 0.0],
		[Vector2(274.0, 295.6), PI],
		# Stadium x Univ, Stadium x NW, Grant x NW & Third x Univ corners
		[Vector2(-175.0, -330.0), PI],
		[Vector2(-194.5, -350.0), 0.0],
		[Vector2(164.0, -330.0), PI],
		[Vector2(194.0, -350.0), 0.0],
		[Vector2(255.8, -104.0), PI * 0.5],
		[Vector2(274.2, -140.0), -PI * 0.5],
		[Vector2(-175.0, -17.5), -PI * 0.5],
	]
	for sv: Variant in spots:
		if signals.size() >= 22:
			break
		var s: Array = sv as Array
		var p2: Vector2 = s[0] as Vector2
		var yaw: float = float(s[1])
		if not _far_enough_from_list(p2, lamps, 1.4):
			continue
		if not _far_enough_from_list(p2, signals, 4.0):
			continue
		signals.append(_xf_yaw(Vector3(p2.x, _sample_surface_y(p2), p2.y), yaw))


static func _populate_bus_shelters(
	shelters: Array[Transform3D],
	lamps: Array[Transform3D],
	trees: Array[Transform3D]
) -> void:
	# 12 Purdue CityBus illuminated transit shelters (6 -> 12, strictly clear of curbs & VP02 foreground!)
	var spots: Array = [
		[Vector2(18.0, 296.4), PI],         # Hero VP02 right midground State St S
		[Vector2(126.0, 273.3), 0.0],       # State St N PMU
		[Vector2(-118.0, 273.3), 0.0],      # State St N West
		[Vector2(210.0, 296.4), PI],        # State St S East
		[Vector2(-175.4, 40.0), -PI * 0.5], # Univ St E
		[Vector2(256.2, 115.0), PI * 0.5],  # Grant St W
		[Vector2(58.0, 273.3), 0.0],        # State St N Centennial Gateway (VP02!)
		[Vector2(112.0, 296.4), PI],        # State St S Mid-East (VP02!)
		[Vector2(273.8, 30.0), -PI * 0.5],  # Grant St E North
		[Vector2(256.2, -32.0), PI * 0.5],  # Grant St W Mid-North
		[Vector2(-194.6, -120.0), PI * 0.5],# Univ St W North
		[Vector2(-40.0, -329.6), PI],       # Stadium Ave S
		[Vector2(116.0, -329.6), PI],       # Stadium Ave S East
		[Vector2(-194.6, 134.0), PI * 0.5], # Univ St W South
		[Vector2(273.8, 196.0), -PI * 0.5], # Grant St E South
		[Vector2(-248.0, 273.3), 0.0],      # State St N Far West
		[Vector2(304.0, 273.3), 0.0],       # State St N Chauncey East
		[Vector2(-175.4, -142.0), -PI * 0.5], # Univ St E North (Lawson/Elliott)
		[Vector2(-296.0, -16.8), PI],       # Third St West Residence
		[Vector2(-132.0, 346.6), 0.0],      # Mitch Daniels Blvd
		[Vector2(38.0, 346.6), 0.0],        # Mitch Daniels Blvd East
	]
	for shv: Variant in spots:
		if shelters.size() >= 18:
			break
		var sh: Array = shv as Array
		var p2: Vector2 = sh[0] as Vector2
		var yaw: float = float(sh[1])
		if not _is_prop_spot_clear(p2, 0.90, true, false, false):
			continue
		if not _far_enough_from_list(p2, lamps, 2.0):
			continue
		if not _far_enough_from_list(p2, trees, 2.8):
			continue
		if not _far_enough_from_list(p2, shelters, 18.0):
			continue
		shelters.append(_xf_yaw(Vector3(p2.x, _sample_surface_y(p2), p2.y), yaw))


static func _populate_planter_beds(
	planters: Array[Transform3D],
	lamps: Array[Transform3D],
	trees: Array[Transform3D],
	benches: Array[Transform3D],
	bikes: Array[Transform3D],
	shelters: Array[Transform3D],
	stanchions: Array[Transform3D]
) -> void:
	var candidates: Array = []
	# 1. Bell Tower Plaza outer rim corners (+-46.6m, clear of cardinal openings & VP01 cam)
	for s: float in [-42.0, -32.0, -18.0, 18.0, 32.0, 42.0]:
		candidates.append([Vector2(s, -46.6), 0.0])
		candidates.append([Vector2(-46.6, s), PI * 0.5])
		candidates.append([Vector2(46.6, s), -PI * 0.5])
	for s_south: float in [20.0, 34.0]:
		candidates.append([Vector2(s_south, 45.8), PI])
	# 2. State St sidewalks (tightened 28m -> 18m cadence, both sides!)
	for x_i: int in range(-4, 244, 18):
		candidates.append([Vector2(float(x_i), 273.5), 0.0])
		candidates.append([Vector2(float(x_i + 9), 296.5), PI])
	for x_sw: int in range(-158, -56, 22):
		candidates.append([Vector2(float(x_sw), 273.5), 0.0])
		candidates.append([Vector2(float(x_sw + 11), 296.5), PI])
	for x_se: int in range(286, 344, 20):
		candidates.append([Vector2(float(x_se), 273.5), 0.0])
		candidates.append([Vector2(float(x_se + 10), 296.5), PI])
	# 3. Hovde outer flanks & Engineering Mall East margins
	for z_i: int in range(-224, -110, 18):
		candidates.append([Vector2(-12.5, float(z_i)), PI * 0.5])
		candidates.append([Vector2(80.0, float(z_i)), -PI * 0.5])
	# 4. PMU forecourt, WALC west rim, Centennial Mall, Memorial Mall border walks, Grant & Univ
	for x_i: int in range(94, 230, 18):
		candidates.append([Vector2(float(x_i), 209.5), 0.0])
	for z_i: int in range(62, 182, 18):
		candidates.append([Vector2(-82.8, float(z_i)), PI * 0.5])
		candidates.append([Vector2(47.8, float(z_i)), -PI * 0.5])
	for z_c: int in range(-96, 168, 22):
		candidates.append([Vector2(54.0, float(z_c)), PI * 0.5])
		candidates.append([Vector2(76.0, float(z_c + 11)), -PI * 0.5])
	for z_g: int in range(-80, 230, 32):
		candidates.append([Vector2(256.2, float(z_g)), PI * 0.5])
		candidates.append([Vector2(-175.8, float(z_g)), -PI * 0.5])
	# 5. Expanded BHEE Courtyard, Memorial South Promenade, WALC South, Elliott, Lawson & West Residence planters
	for x_ex: float in [94.0, 118.0, 144.0, 158.0]:
		candidates.append([Vector2(x_ex, -78.0), 0.0])
		candidates.append([Vector2(x_ex, -132.0), PI])
	for z_mp: float in [198.0, 216.0, 234.0, 252.0, 264.0]:
		candidates.append([Vector2(-10.5, z_mp), PI * 0.5])
		candidates.append([Vector2(12.5, z_mp), -PI * 0.5])
	for x_ws: int in range(86, 156, 18):
		candidates.append([Vector2(float(x_ws), 104.0), 0.0])
		candidates.append([Vector2(float(x_ws), 184.0), PI])
	for x_el: int in range(-158, -106, 16):
		candidates.append([Vector2(float(x_el), -22.0), 0.0])
		candidates.append([Vector2(float(x_el), 12.0), PI])
	for z_lw: int in range(-84, -40, 14):
		candidates.append([Vector2(-202.0, float(z_lw)), PI * 0.5])
	for z_wr: int in range(-220, 220, 32):
		candidates.append([Vector2(-296.0, float(z_wr)), PI * 0.5])
	for x_ep: int in range(176, 244, 22):
		candidates.append([Vector2(float(x_ep), -26.0), 0.0])
		candidates.append([Vector2(float(x_ep), 14.0), PI])

	for pv: Variant in candidates:
		if planters.size() >= 140:
			break
		var pa: Array = pv as Array
		var p2: Vector2 = pa[0] as Vector2
		var yaw: float = float(pa[1])
		if not _is_prop_spot_clear(p2, 1.35, false, true, false):
			continue
		if not _far_enough_from_list(p2, lamps, 2.2):
			continue
		if not _far_enough_from_list(p2, trees, 2.8):
			continue
		if not _far_enough_from_list(p2, benches, 2.6):
			continue
		if not _far_enough_from_list(p2, bikes, 2.8):
			continue
		if not _far_enough_from_list(p2, shelters, 3.8):
			continue
		if not _far_enough_from_list(p2, stanchions, 2.6):
			continue
		if not _far_enough_from_list(p2, planters, 4.2):
			continue
		planters.append(_xf_yaw(Vector3(p2.x, _sample_surface_y(p2), p2.y), yaw))


static func _populate_wrought_railings(
	railings: Array[Transform3D],
	lamps: Array[Transform3D],
	trees: Array[Transform3D],
	benches: Array[Transform3D],
	planters: Array[Transform3D]
) -> void:
	var candidates: Array = []
	# 1. Bell Tower Plaza outer rim segments (leaving 24m cardinal openings clear!)
	for s: float in [-40.0, -35.0, -29.0, -23.0, -16.0, 16.0, 23.0, 29.0, 35.0, 40.0]:
		candidates.append([Vector2(s, -46.2), 0.0])
		candidates.append([Vector2(-46.2, s), PI * 0.5])
		candidates.append([Vector2(46.2, s), PI * 0.5])
	for s_s: float in [18.0, 24.0, 30.0, 38.0]:
		candidates.append([Vector2(s_s, 45.2), 0.0])
	# 2. Memorial Mall lawn perimeter border guards
	for z_i: int in range(62, 182, 12):
		candidates.append([Vector2(-80.6, float(z_i)), PI * 0.5])
		candidates.append([Vector2(45.6, float(z_i)), PI * 0.5])
	for x_i: int in range(-74, 42, 12):
		candidates.append([Vector2(float(x_i), 185.6), 0.0])
	# 3. State St sidewalk guards, VP03 East lawn borders, VP08 BHEE terrace curbs & PMU/WALC margins
	for x_i: int in range(-8, 236, 24):
		candidates.append([Vector2(float(x_i), 273.1), 0.0])
		candidates.append([Vector2(float(x_i + 12), 296.9), 0.0])
	for x_sw: int in range(-152, -56, 26):
		candidates.append([Vector2(float(x_sw), 273.1), 0.0])
		candidates.append([Vector2(float(x_sw + 13), 296.9), 0.0])
	for z_i: int in range(-218, -116, 14):
		candidates.append([Vector2(-11.4, float(z_i)), PI * 0.5])
		candidates.append([Vector2(84.4, float(z_i)), PI * 0.5])
	# VP08 BHEE walkway terrace borders (clear of Witt r=8m, SW/SE walls & EQ_01!)
	for x_b: float in [94.0, 100.0, 106.0, 112.0, 118.0]:
		candidates.append([Vector2(x_b, -130.5), 0.0])
	for z_b: float in [-106.0, -98.0, -90.0, -76.0, -68.0, -56.0]:
		candidates.append([Vector2(83.5, z_b), PI * 0.5])
	for x_p: int in range(96, 224, 18):
		candidates.append([Vector2(float(x_p), 211.8), 0.0])
	# Additional WALC, Hovde West, Grant, University & Stadium terrace borders (~100 total)
	for z_w: int in range(22, 92, 12):
		candidates.append([Vector2(72.6, float(z_w)), PI * 0.5])
	for z_g: int in range(-60, 240, 22):
		candidates.append([Vector2(255.8, float(z_g)), PI * 0.5])
		candidates.append([Vector2(274.2, float(z_g + 11)), PI * 0.5])
	for z_u: int in range(-220, 240, 26):
		candidates.append([Vector2(-194.6, float(z_u)), PI * 0.5])
		candidates.append([Vector2(-175.4, float(z_u + 13)), PI * 0.5])
	for x_st: int in range(-120, 120, 24):
		candidates.append([Vector2(float(x_st), -329.2), 0.0])
	# Expanded quad lawn & courtyard borders (WALC South, Memorial South, Elliott, East Park, BHEE Courtyard)
	for x_ws: int in range(84, 156, 12):
		candidates.append([Vector2(float(x_ws), 105.0), 0.0])
		candidates.append([Vector2(float(x_ws), 183.0), 0.0])
	for z_mp: int in range(196, 268, 12):
		candidates.append([Vector2(-11.4, float(z_mp)), PI * 0.5])
		candidates.append([Vector2(13.4, float(z_mp)), PI * 0.5])
	for x_el: int in range(-158, -106, 14):
		candidates.append([Vector2(float(x_el), -25.4), 0.0])
		candidates.append([Vector2(float(x_el), 13.4), 0.0])
	for x_ep: int in range(174, 244, 14):
		candidates.append([Vector2(float(x_ep), -31.2), 0.0])
		candidates.append([Vector2(float(x_ep), 15.2), 0.0])

	for rv: Variant in candidates:
		if railings.size() >= 145:
			break
		var ra: Array = rv as Array
		var p2: Vector2 = ra[0] as Vector2
		var yaw: float = float(ra[1])
		if not _is_prop_spot_clear(p2, 0.55, false, true, false):
			continue
		if not _far_enough_from_list(p2, lamps, 1.8):
			continue
		if not _far_enough_from_list(p2, trees, 2.4):
			continue
		if not _far_enough_from_list(p2, benches, 1.9):
			continue
		if not _far_enough_from_list(p2, planters, 2.2):
			continue
		if not _far_enough_from_list(p2, railings, 3.0):
			continue
		railings.append(_xf_yaw(Vector3(p2.x, _sample_surface_y(p2), p2.y), yaw))


static func _populate_trash_bins(
	bins: Array[Transform3D],
	lamps: Array[Transform3D],
	benches: Array[Transform3D],
	shelters: Array[Transform3D],
	planters: Array[Transform3D],
	kiosks: Array[Transform3D] = []
) -> void:
	var candidates: Array = []
	# Paired cleanly beside all 12 bus shelters & all campus kiosks
	for xf: Transform3D in shelters:
		var side_p: Vector3 = xf.origin + xf.basis.x * 2.55
		candidates.append([Vector2(side_p.x, side_p.z), _extract_yaw(xf)])
	for kxf: Transform3D in kiosks:
		var side_k: Vector3 = kxf.origin + kxf.basis.x * 1.45
		candidates.append([Vector2(side_k.x, side_k.z), _extract_yaw(kxf)])
	for x_i: int in range(-4, 240, 24):
		candidates.append([Vector2(float(x_i), 273.5), 0.0])
		candidates.append([Vector2(float(x_i + 12), 296.5), PI])
	for x_sw: int in range(-152, -56, 32):
		candidates.append([Vector2(float(x_sw), 273.5), 0.0])
		candidates.append([Vector2(float(x_sw + 16), 296.5), PI])
	for s: float in [-34.0, -17.0, 17.0, 34.0]:
		candidates.append([Vector2(s, -46.8), 0.0])
		candidates.append([Vector2(-46.8, s), PI * 0.5])
		candidates.append([Vector2(46.8, s), -PI * 0.5])
	for z_i: int in range(-96, 176, 26):
		candidates.append([Vector2(54.2, float(z_i)), PI * 0.5])
		candidates.append([Vector2(74.8, float(z_i + 13)), -PI * 0.5])
	for x_i: int in range(96, 228, 24):
		candidates.append([Vector2(float(x_i), 208.0), 0.0])
	for z_e: int in range(-212, -118, 28):
		candidates.append([Vector2(79.0, float(z_e)), -PI * 0.5])
	for b_pt: Vector2 in [
		Vector2(114.0, -132.0), Vector2(102.0, -108.0), Vector2(126.0, -92.0), Vector2(86.0, -72.0),
		Vector2(-175.8, -196.0), Vector2(-175.8, -96.0), Vector2(-175.8, 12.0), Vector2(-175.8, 146.0),
		Vector2(-194.2, -136.0), Vector2(-194.2, 68.0), Vector2(-194.2, 198.0),
		Vector2(256.2, -168.0), Vector2(256.2, -48.0), Vector2(256.2, 42.0), Vector2(256.2, 178.0),
		Vector2(273.8, -68.0), Vector2(273.8, 76.0), Vector2(273.8, 212.0),
		Vector2(-88.0, -329.5), Vector2(12.0, -329.5), Vector2(104.0, -329.5),
		Vector2(-128.0, 346.5), Vector2(-28.0, 346.5), Vector2(68.0, 346.5),
		# Expanded walking corridor bins: Memorial South, WALC South, Elliott, Lawson, BHEE NE, West Residence
		Vector2(-10.5, 206.0), Vector2(12.5, 224.0), Vector2(-10.5, 246.0), Vector2(12.5, 260.0),
		Vector2(92.0, 184.0), Vector2(132.0, 184.0), Vector2(152.0, 106.0),
		Vector2(-148.0, -18.0), Vector2(-118.0, 10.0), Vector2(-202.0, -54.0), Vector2(-202.0, -76.0),
		Vector2(156.0, -124.0), Vector2(174.0, -138.0), Vector2(142.0, -82.0),
		Vector2(-296.0, -140.0), Vector2(-296.0, 32.0), Vector2(-296.0, 188.0),
		Vector2(186.0, -24.0), Vector2(228.0, 10.0), Vector2(-46.0, -190.0), Vector2(-46.0, -74.0),
		Vector2(-132.0, 104.0), Vector2(-132.0, 204.0), Vector2(-248.0, 248.0),
	]:
		candidates.append([b_pt, 0.0])

	for bv: Variant in candidates:
		if bins.size() >= 115:
			break
		var ba: Array = bv as Array
		var p2: Vector2 = ba[0] as Vector2
		var yaw: float = float(ba[1])
		if not _is_prop_spot_clear(p2, 0.65, false, true, false):
			continue
		if not _far_enough_from_list(p2, lamps, 1.6):
			continue
		if not _far_enough_from_list(p2, benches, 1.6):
			continue
		if not _far_enough_from_list(p2, planters, 1.9):
			continue
		if not _far_enough_from_list(p2, bins, 5.2):
			continue
		bins.append(_xf_yaw(Vector3(p2.x, _sample_surface_y(p2), p2.y), yaw))


static func _populate_bollards(
	bollards: Array[Transform3D],
	lamps: Array[Transform3D],
	planters: Array[Transform3D],
	railings: Array[Transform3D]
) -> void:
	var candidates: Array[Vector2] = []
	# Trios flanking Bell Tower Plaza cardinal entry edges (clear of |X|<12 / |Z|<12 & VP05 |X|<15!)
	for b_off: float in [12.8, 14.3, 15.8]:
		candidates.append(Vector2(-b_off, -45.8))
		candidates.append(Vector2(b_off, -45.8))
		candidates.append(Vector2(-45.8, -b_off))
		candidates.append(Vector2(-45.8, b_off))
		candidates.append(Vector2(45.8, -b_off))
		candidates.append(Vector2(45.8, b_off))
	for b_s: float in [16.0, 17.5, 19.0]:
		candidates.append(Vector2(b_s, 45.6))
		candidates.append(Vector2(-b_s, 45.6))
	# State St crosswalk refuge bollards (X = -8, +6, +52, +120, +188, +248, -168)
	for cx: float in [-10.8, -5.2, 3.2, 8.8, 49.2, 54.8, 117.2, 122.8, 185.2, 190.8, 245.5, 250.5, -170.5, -165.5]:
		candidates.append(Vector2(cx, 275.4))
		candidates.append(Vector2(cx, 294.6))
	# PMU drop-off apron, WALC plaza entry edges & VP08 BHEE walkway gates
	for px: float in [144.0, 146.0, 148.0, 150.0, 170.0, 172.0, 174.0, 176.0]:
		candidates.append(Vector2(px, 268.8))
	for wz: float in [38.0, 40.0, 42.0, 68.0, 70.0, 72.0]:
		candidates.append(Vector2(73.2, wz))
	for b_pt: Vector2 in [
		Vector2(126.0, -138.0), Vector2(126.0, -136.2), Vector2(126.0, -134.4),
		Vector2(114.0, -114.0), Vector2(114.0, -112.2), Vector2(114.0, -110.4),
		Vector2(82.0, -104.0), Vector2(82.0, -102.2), Vector2(82.0, -100.4),
		Vector2(76.0, -112.0), Vector2(78.0, -112.0),
		Vector2(54.0, -106.0), Vector2(54.0, -104.2),
		Vector2(45.8, -36.0), Vector2(-45.8, -36.0),
		Vector2(45.8, 36.0), Vector2(-45.8, 36.0),
		# Additional crosswalk/walkway refuge bollards along State St, Centennial, Hovde, Grant, Univ & PMU
		Vector2(-74.0, 275.4), Vector2(-72.2, 275.4), Vector2(-74.0, 294.6), Vector2(-72.2, 294.6),
		Vector2(-132.0, 275.4), Vector2(-130.2, 275.4), Vector2(-132.0, 294.6), Vector2(-130.2, 294.6),
		Vector2(296.0, 275.4), Vector2(297.8, 275.4), Vector2(296.0, 294.6), Vector2(297.8, 294.6),
		Vector2(57.2, 178.0), Vector2(57.2, 179.8), Vector2(72.8, 178.0), Vector2(72.8, 179.8),
		Vector2(57.2, -102.0), Vector2(57.2, -100.2), Vector2(72.8, -102.0), Vector2(72.8, -100.2),
		Vector2(-52.0, -112.0), Vector2(-50.2, -112.0), Vector2(-48.4, -112.0),
		Vector2(102.0, 209.5), Vector2(103.8, 209.5), Vector2(218.0, 209.5), Vector2(219.8, 209.5),
		Vector2(257.6, 128.0), Vector2(257.6, 129.8), Vector2(272.4, 128.0), Vector2(272.4, 129.8),
		Vector2(257.6, 46.0), Vector2(257.6, 47.8), Vector2(272.4, 46.0), Vector2(272.4, 47.8),
		Vector2(-192.6, 96.0), Vector2(-192.6, 97.8), Vector2(-177.4, 96.0), Vector2(-177.4, 97.8),
		Vector2(-192.6, -156.0), Vector2(-192.6, -154.2), Vector2(-177.4, -156.0), Vector2(-177.4, -154.2),
		Vector2(-46.0, -331.4), Vector2(-44.2, -331.4), Vector2(46.0, -331.4), Vector2(47.8, -331.4),
		# Expanded walking corridor refuge bollards: Memorial South, Elliott, Lawson, BHEE Courtyard, WALC South
		Vector2(-10.5, 194.0), Vector2(-10.5, 195.8), Vector2(12.5, 194.0), Vector2(12.5, 195.8),
		Vector2(-10.5, 266.0), Vector2(-10.5, 267.8), Vector2(12.5, 266.0), Vector2(12.5, 267.8),
		Vector2(88.0, 186.0), Vector2(89.8, 186.0), Vector2(150.0, 186.0), Vector2(151.8, 186.0),
		Vector2(-156.0, -20.0), Vector2(-154.2, -20.0), Vector2(-112.0, 10.0), Vector2(-110.2, 10.0),
		Vector2(-202.0, -46.0), Vector2(-202.0, -47.8), Vector2(-202.0, -78.0), Vector2(-202.0, -79.8),
		Vector2(156.0, -134.0), Vector2(157.8, -134.0), Vector2(174.0, -118.0), Vector2(174.0, -119.8),
		Vector2(142.0, -76.0), Vector2(143.8, -76.0), Vector2(174.0, -162.0), Vector2(174.0, -163.8),
		Vector2(-296.0, -18.0), Vector2(-294.2, -18.0), Vector2(-296.0, 16.0), Vector2(-294.2, 16.0),
		Vector2(182.0, -28.0), Vector2(183.8, -28.0), Vector2(236.0, 12.0), Vector2(237.8, 12.0),
	]:
		candidates.append(b_pt)

	for p2: Vector2 in candidates:
		if bollards.size() >= 130:
			break
		if not _is_prop_spot_clear(p2, 0.25, false, true, false):
			continue
		if not _far_enough_from_list(p2, lamps, 1.3):
			continue
		if not _far_enough_from_list(p2, planters, 1.6):
			continue
		if not _far_enough_from_list(p2, railings, 1.1):
			continue
		if not _far_enough_from_list(p2, bollards, 1.15):
			continue
		bollards.append(_xf_yaw(Vector3(p2.x, _sample_surface_y(p2), p2.y), 0.0))


static func _populate_caution_cones(
	cones: Array[Transform3D],
	barricades: Array[Transform3D],
	lamps: Array[Transform3D]
) -> void:
	var candidates: Array[Vector2] = [
		# Clusters beside State St utility storm grates & work corners (clear of VP02 foreground)
		Vector2(36.0, 275.3), Vector2(37.4, 275.4), Vector2(38.8, 275.3),
		Vector2(14.8, 294.7), Vector2(16.2, 294.8),
		Vector2(45.2, 275.3), Vector2(46.6, 275.4),
		# Grant / Univ / Stadium maintenance corners & Knoy outer apron (> 18m from Witt!)
		Vector2(256.8, 266.0), Vector2(257.6, 264.6), Vector2(256.8, 263.2),
		Vector2(-176.2, 266.0), Vector2(-176.8, 264.6),
		Vector2(-193.5, -36.0), Vector2(-193.5, -37.5),
		Vector2(226.0, -104.0), Vector2(227.5, -104.0), Vector2(229.0, -104.2),
	]
	# Add cones flanking cyber barricades
	for bi: int in range(mini(12, barricades.size())):
		var b_xf: Transform3D = barricades[bi]
		var off_p: Vector3 = b_xf.origin + b_xf.basis.x * 1.65
		candidates.append(Vector2(off_p.x, off_p.z))

	for p2: Vector2 in candidates:
		if cones.size() >= 84:
			break
		if not _is_prop_spot_clear(p2, 0.25, false, false, false):
			continue
		if not _far_enough_from_list(p2, lamps, 1.0):
			continue
		if not _far_enough_from_list(p2, cones, 1.0):
			continue
		cones.append(_xf_yaw(Vector3(p2.x, _sample_surface_y(p2), p2.y), 0.0))


static func _populate_storm_drain_grates(grates: Array[Transform3D]) -> void:
	# 1. Place physical cast-iron grates at ALL 8 exact hero steam-emitting coordinates first
	#    (1-to-1 alignment with AtmosphereFXBuilder.StormDrainSteamFX; ZERO "hatch" names!)
	var hero_yaws: Array[float] = [0.0, 0.0, 0.0, PI * 0.5, PI * 0.5, PI * 0.5, 0.0, PI * 0.5]
	for hi: int in range(HERO_STORM_DRAIN_STEAM_POSITIONS.size()):
		var hp: Vector3 = HERO_STORM_DRAIN_STEAM_POSITIONS[hi]
		var gy: float = maxf(0.018, _sample_surface_y(Vector2(hp.x, hp.z)) + 0.003)
		grates.append(_xf_yaw(Vector3(hp.x, gy, hp.z), hero_yaws[hi]))

	# 2. Additional 40 flush non-steam curbside storm-drain grates (36 -> 48 total, keeping 8 hero steam positions untouched!)
	var extra_grates: Array = [
		[Vector2(-24.0, 276.35), 0.0], [Vector2(-10.0, 293.65), 0.0],
		[Vector2(24.0, 276.35), 0.0], [Vector2(66.0, 293.65), 0.0],
		[Vector2(92.0, 276.35), 0.0], [Vector2(138.0, 293.65), 0.0],
		[Vector2(174.0, 276.35), 0.0], [Vector2(214.0, 293.65), 0.0],
		[Vector2(-86.0, 276.35), 0.0], [Vector2(-128.0, 293.65), 0.0],
		[Vector2(-240.0, 276.35), 0.0], [Vector2(305.0, 293.65), 0.0],
		# New M_DENSITY State St, BHEE walkway, Centennial, Grant, Univ & Stadium non-steam flush grates
		[Vector2(0.0, 276.35), 0.0], [Vector2(38.0, 293.65), 0.0],
		[Vector2(80.0, 276.35), 0.0], [Vector2(106.0, 293.65), 0.0],
		[Vector2(158.0, 276.35), 0.0], [Vector2(236.0, 276.35), 0.0],
		[Vector2(288.0, 276.35), 0.0], [Vector2(-56.0, 293.65), 0.0],
		[Vector2(114.0, -118.0), 0.0], [Vector2(92.0, -90.0), PI * 0.5],
		[Vector2(69.5, -42.0), PI * 0.5], [Vector2(60.5, 96.0), PI * 0.5],
		# Bell Tower Plaza outer corners
		[Vector2(-30.0, -44.7), 0.0], [Vector2(30.0, -44.7), 0.0],
		[Vector2(-44.7, -18.0), PI * 0.5], [Vector2(44.7, 18.0), PI * 0.5],
		# Engineering Mall outer gutter & Memorial Mall curb corners
		[Vector2(76.5, -158.0), PI * 0.5], [Vector2(-9.2, -195.0), PI * 0.5],
		[Vector2(22.0, 54.6), 0.0], [Vector2(-80.2, 118.0), PI * 0.5],
		[Vector2(45.2, 118.0), PI * 0.5], [Vector2(-22.0, 185.2), 0.0],
		# Univ St, Grant St & Stadium Ave gutters
		[Vector2(-191.6, 120.0), PI * 0.5], [Vector2(-178.4, -80.0), PI * 0.5],
		[Vector2(258.9, 90.0), PI * 0.5], [Vector2(271.1, 180.0), PI * 0.5],
		[Vector2(-80.0, -332.35), 0.0], [Vector2(60.0, -347.65), 0.0],
	]
	for gv: Variant in extra_grates:
		if grates.size() >= 48:
			break
		var g: Array = gv as Array
		var p2: Vector2 = g[0] as Vector2
		var yaw: float = float(g[1])
		if not _far_enough_from_list(p2, grates, 4.0):
			continue
		var gy: float = maxf(0.018, _sample_surface_y(p2) + 0.003)
		grates.append(_xf_yaw(Vector3(p2.x, gy, p2.y), yaw))


static func _populate_wet_autumn_leaves(
	leaves: Array[Transform3D],
	trees: Array[Transform3D],
	grates: Array[Transform3D],
	planters: Array[Transform3D] = [],
	hedges: Array[Transform3D] = []
) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 18691104
	var candidates: Array[Vector2] = []

	# 1. State St curb gutters & sidewalks (X >= -12, clear of VP02 foreground Interceptor)
	for x_i: int in range(-12, 240, 10):
		candidates.append(Vector2(float(x_i) + rng.randf_range(-1.8, 1.8), 275.4))
		candidates.append(Vector2(float(x_i) + rng.randf_range(-1.8, 1.8), 294.6))
	for x_sw: int in range(-148, -54, 16):
		candidates.append(Vector2(float(x_sw), 275.4))
		candidates.append(Vector2(float(x_sw + 8), 294.6))
	# 2. Bell Tower Plaza perimeter curbs (strictly outside |X|<44.5 & cardinal gaps)
	for s: float in [-42.0, -34.0, -24.0, -16.0, 16.0, 24.0, 34.0, 42.0]:
		candidates.append(Vector2(s, -45.6))
		candidates.append(Vector2(-45.6, s))
		candidates.append(Vector2(45.6, s))
	for s_s: float in [18.0, 28.0, 38.0]:
		candidates.append(Vector2(s_s, 45.6))
	# 3. Memorial Mall border walks & Engineering Mall East/West gutters
	for z_i: int in range(62, 184, 12):
		candidates.append(Vector2(-81.6, float(z_i)))
		candidates.append(Vector2(46.6, float(z_i)))
	for z_i: int in range(-220, -114, 14):
		candidates.append(Vector2(-10.8, float(z_i)))
		candidates.append(Vector2(78.5, float(z_i)))
	# 4. Storm-drain edges, planter/hedge bases & mature oak trunk rings (~360 total)
	for g_xf: Transform3D in grates:
		var gp := Vector2(g_xf.origin.x + rng.randf_range(-1.2, 1.2), g_xf.origin.z + rng.randf_range(-0.9, 0.9))
		candidates.append(gp)
	for p_xf: Transform3D in planters:
		var po: Vector3 = p_xf.origin
		var ang_p: float = rng.randf_range(0.0, TAU)
		candidates.append(Vector2(po.x + cos(ang_p) * 1.65, po.z + sin(ang_p) * 1.65))
	for h_xf: Transform3D in hedges:
		var ho: Vector3 = h_xf.origin
		var ang_h: float = rng.randf_range(0.0, TAU)
		candidates.append(Vector2(ho.x + cos(ang_h) * 1.35, ho.z + sin(ang_h) * 1.35))
	for ti: int in range(mini(180, trees.size())):
		var to: Vector3 = trees[ti].origin
		var ang: float = rng.randf_range(0.0, TAU)
		var rad: float = rng.randf_range(1.25, 2.35)
		candidates.append(Vector2(to.x + cos(ang) * rad, to.z + sin(ang) * rad))

	for p2: Vector2 in candidates:
		if leaves.size() >= 480:
			break
		if not _is_prop_spot_clear(p2, 0.25, false, true, false):
			continue
		if not _far_enough_from_list(p2, leaves, 2.0):
			continue
		var sy: float = _sample_surface_y(p2) + 0.012
		var yaw: float = rng.randf_range(0.0, TAU)
		var sc: float = rng.randf_range(0.80, 1.25)
		leaves.append(_xf_yaw(Vector3(p2.x, sy, p2.y), yaw, sc))
