class_name CampusLayoutGenerator
extends RefCounted
## Procedural 800m x 800m Purdue West Lafayette Campus Layout, 9 Road/Mall Corridors,
## Memorial Mall Grass Zone, 16 Canonical Blue-Light Callbox Sockets, and the -12.0m
## Vaulted Underground Steam Tunnel Network (18 Chambers, 19 Corridors, 6 Physical Hatches).
##
## Elevation Stack (0.0000 m^2 Coplanar Overlap):
##   L0   Y =  0.000m : GroundApron (800x800m, single continuous WORLD_STATIC collider)
##   L1   Y = +0.015m : 6 Axis-Aligned Roads + 4 Flush Unmarked Intersection Pads
##   L2   Y = +0.020m : Engineering Mall (r=18.5m Fountain cutout), Centennial Mall,
##                      Hello Walk (split at Centennial, clear of WALC & Bell Tower),
##                      Memorial Mall Concrete Border Walkways
##   L2.5 Y = +0.022m : Road_NorthwesternAve (single MeshInstance3D, 2 surfaces, continuous UV.y)
##   [Reserve +0.025m : [-45,+45]^2 kept 100% clear for BellTowerBuilder 90x90m Boss Plaza]
##   L3   Y = +0.030m : Memorial Mall Grass Quad ([-80,+45] x [+55,+185]) + Area3D Zone
##   L4   Y in [-0.020, +0.080m] : Engineering Mall Limestone Border Trim
##   L5   Y in [-0.020, +0.120m] : Raised Concrete Sidewalks (2.75m)
##        Y in [-0.020, +0.140m] : Adjacent Indiana Limestone Curbs (0.25m)
##   L6   Y in [-0.020, +1.580m] : +-400m Perimeter Quarantine Barriers + 8m WORLD_STATIC Walls
##   -12m Y = -12.000m           : Vaulted Brick Steam Tunnels, Junction 4B & 6 Vertical Shafts

const _ArchPrimitives := preload("res://procgen/ArchPrimitives.gd")
const _MaterialLibrary := preload("res://materials/MaterialLibrary.gd")
const _MathGeo := preload("res://core/MathGeo.gd")
const _PhysicsLayers := preload("res://core/PhysicsLayers.gd")
const _Schemas := preload("res://core/Schemas.gd")
const CampusInfillScript = preload("res://procgen/CampusInfillBuilder.gd")

# ==============================================================================
# 1. Frozen Constants & Canonical Campus Metadata
# ==============================================================================

const CAMPUS_HALF_EXTENT: float = 400.0
const STEAM_TUNNEL_Y: float = -12.0
const JUNCTION_4B_POS: Vector3 = Vector3(0.0, -12.0, 185.0)
const MEMORIAL_MALL_BOUNDS: Rect2 = Rect2(-80.0, 55.0, 125.0, 130.0)
const ENGINEERING_MALL_BOUNDS: Rect2 = Rect2(-10.0, -240.0, 95.0, 130.0)

## Exact 16 canonical Blue-Light Emergency Callbox positions matching Schemas.CALLBOX_POSITIONS.
## Must remain Array[Vector3] (not PackedVector3Array) for strict `is Array` E2E checks.
const CALLBOX_POSITIONS: Array[Vector3] = [
	Vector3(175.0, 0.0, -145.0),
	Vector3(45.0, 0.0, 95.0),
	Vector3(75.0, 0.0, -115.0),
	Vector3(-175.0, 0.0, -35.0),
	Vector3(185.0, 0.0, 210.0),
	Vector3(-180.0, 0.0, -250.0),
	Vector3(-25.0, 0.0, -100.0),
	Vector3(245.0, 0.0, -175.0),
	Vector3(140.0, 0.0, 55.0),
	Vector3(-95.0, 0.0, 115.0),
	Vector3(-125.0, 0.0, -90.0),
	Vector3(-295.0, 0.0, -25.0),
	Vector3(-260.0, 0.0, 270.0),
	Vector3(5.0, 0.0, 270.0),
	Vector3(320.0, 0.0, 270.0),
	Vector3(55.0, 0.0, -320.0),
]

## Canonical 6 Steam Tunnel Hatches matching Schemas.STEAM_HATCH_POSITIONS.
const STEAM_HATCHES: Dictionary = {
	&"HATCH_BHEE": {
		"id": &"HATCH_BHEE",
		"short_name": "BHEE",
		"label": "BHEE Courtyard Steam Hatch",
		"position": Vector3(135.0, 0.0, -145.0),
		"surface_pos": Vector3(135.0, 0.0, -145.0),
		"tunnel_pos": Vector3(135.0, -12.0, -145.0),
		"shaft_size": Vector2(2.4, 2.4),
		"clearance_m": Vector2(2.4, 2.4),
		"unlocked_by_default": true,
		"locked_by_default": false,
		"unlock_flag": "",
		"is_subterranean_blast_door": false,
	},
	&"HATCH_STEW": {
		"id": &"HATCH_STEW",
		"short_name": "STEW",
		"label": "Stewart Center West Steam Hatch",
		"position": Vector3(80.0, 0.0, 205.0),
		"surface_pos": Vector3(80.0, 0.0, 205.0),
		"tunnel_pos": Vector3(80.0, -12.0, 205.0),
		"shaft_size": Vector2(2.4, 2.4),
		"clearance_m": Vector2(2.4, 2.4),
		"unlocked_by_default": true,
		"locked_by_default": false,
		"unlock_flag": "",
		"is_subterranean_blast_door": false,
	},
	&"HATCH_KNOY": {
		"id": &"HATCH_KNOY",
		"short_name": "KNOY",
		"label": "Knoy Motor Pool Steam Hatch",
		"position": Vector3(215.0, 0.0, -135.0),
		"surface_pos": Vector3(215.0, 0.0, -135.0),
		"tunnel_pos": Vector3(215.0, -12.0, -135.0),
		"shaft_size": Vector2(2.4, 2.4),
		"clearance_m": Vector2(2.4, 2.4),
		"unlocked_by_default": true,
		"locked_by_default": false,
		"unlock_flag": "",
		"is_subterranean_blast_door": false,
	},
	&"HATCH_WALC": {
		"id": &"HATCH_WALC",
		"short_name": "WALC",
		"label": "WALC South Plaza Steam Hatch",
		"position": Vector3(95.0, 0.0, 70.0),
		"surface_pos": Vector3(95.0, 0.0, 70.0),
		"tunnel_pos": Vector3(95.0, -12.0, 70.0),
		"shaft_size": Vector2(2.4, 2.4),
		"clearance_m": Vector2(2.4, 2.4),
		"unlocked_by_default": true,
		"locked_by_default": false,
		"unlock_flag": "",
		"is_subterranean_blast_door": false,
	},
	&"HATCH_LWSN": {
		"id": &"HATCH_LWSN",
		"short_name": "LWSN",
		"label": "Lawson CS South Steam Hatch",
		"position": Vector3(-225.0, 0.0, -40.0),
		"surface_pos": Vector3(-225.0, 0.0, -40.0),
		"tunnel_pos": Vector3(-225.0, -12.0, -40.0),
		"shaft_size": Vector2(2.4, 2.4),
		"clearance_m": Vector2(2.4, 2.4),
		"unlocked_by_default": false,
		"locked_by_default": true,
		"unlock_flag": "hatch_lwsn_unlocked",
		"is_subterranean_blast_door": false,
	},
	&"HATCH_ANVIL": {
		"id": &"HATCH_ANVIL",
		"short_name": "ANVIL",
		"label": "Anvil-X Subterranean Blast Door",
		"position": Vector3(-45.0, -12.0, 45.0),
		"surface_pos": Vector3(-45.0, 0.0, 45.0),
		"tunnel_pos": Vector3(-45.0, -12.0, 45.0),
		"shaft_size": Vector2(2.4, 2.4),
		"clearance_m": Vector2(2.4, 2.4),
		"unlocked_by_default": false,
		"locked_by_default": true,
		"unlock_flag": "hatch_anvil_unlocked",
		"is_subterranean_blast_door": true,
	},
}

# ==============================================================================
# 2. Internal Elevation, Road, Box-Face & Steam Tunnel Graph Specifications
# ==============================================================================

const _Y_APRON: float = 0.000
const _Y_ROADS: float = 0.015
const _Y_MANHOLE_L1: float = 0.017
const _Y_CROSSWALK_L1: float = 0.019
const _Y_MALLS: float = 0.020
const _Y_NW_AVE: float = 0.022
const _Y_MANHOLE_NW: float = 0.024
const _Y_CROSSWALK_NW: float = 0.025
const _Y_GRASS: float = 0.030
const _Y_MEMORIAL_DIAG: float = 0.036
const _Y_MEMORIAL_VISTA: float = 0.038
const _Y_MEMORIAL_COMPASS: float = 0.040
const _Y_QUAD_LAWN: float = 0.060
const _Y_QUAD_CURB_TOP: float = 0.095
const _Y_BOX_BOTTOM: float = -0.020

# 12 Verified raised curbed campus grass quads (turf Y=+0.060m, limestone border curb Y=+0.095m).
# Strictly zero overlap with roads, landmarks, all 42 infill buildings, callboxes, hatches, and spawns.
const _CAMPUS_LAWN_QUADS: Array[Dictionary] = [
	{"name": "QuadLawn_HovdeNorth", "x0": -56.0, "x1": -15.0, "z0": -238.0, "z1": -158.0},
	{"name": "QuadLawn_HovdeSouth", "x0": -54.0, "x1": -15.0, "z0": -94.0, "z1": -54.0},
	{"name": "QuadLawn_BellTowerWest", "x0": -96.0, "x1": -58.0, "z0": -46.0, "z1": 38.0},
	{"name": "QuadLawn_WALCEast", "x0": 144.0, "x1": 160.0, "z0": 16.0, "z1": 98.0},
	{"name": "QuadLawn_WALCSouth", "x0": 80.0, "x1": 158.0, "z0": 106.0, "z1": 182.0},
	{"name": "QuadLawn_LawsonSouthGreen", "x0": -292.0, "x1": -206.0, "z0": 226.0, "z1": 264.0},
	{"name": "QuadLawn_ArmoryDrillField", "x0": -294.0, "x1": -246.0, "z0": -320.0, "z1": -252.0},
	{"name": "QuadLawn_EngNorthWest", "x0": -52.0, "x1": 42.0, "z0": -324.0, "z1": -302.0},
	{"name": "QuadLawn_EngNorthEast", "x0": 68.0, "x1": 152.0, "z0": -324.0, "z1": -302.0},
	{"name": "QuadLawn_MathNorth", "x0": -166.0, "x1": -90.0, "z0": 84.0, "z1": 110.0},
	{"name": "QuadLawn_MathSouth", "x0": -166.0, "x1": -90.0, "z0": 178.0, "z1": 218.0},
	{"name": "QuadLawn_EastCampusPark", "x0": 170.0, "x1": 248.0, "z0": -32.0, "z1": 16.0},
]

# 4 Verified flush Purdue brick courtyard plazas (Y=+0.020m, flush limestone trim Y=+0.022m, 100% drivable).
const _CAMPUS_BRICK_PLAZAS: Array[Dictionary] = [
	{"name": "Plaza_ElliottCourtyard", "x0": -164.0, "x1": -104.0, "z0": -26.0, "z1": 14.0},
	{"name": "Plaza_BHEEKnoyCourtyard", "x0": 86.0, "x1": 162.0, "z0": -139.0, "z1": -74.0},
	{"name": "Plaza_BHEEKnoyLink", "x0": 162.0, "x1": 180.0, "z0": -174.0, "z1": -86.0},
	{"name": "Plaza_PMUForecourt", "x0": 76.0, "x1": 246.0, "z0": 188.0, "z1": 210.0},
	{"name": "Plaza_MemorialSouthPromenade", "x0": -12.0, "x1": 14.0, "z0": 189.0, "z1": 272.0},
]
const _Y_TRIM_TOP: float = 0.080
const _Y_SIDEWALK_TOP: float = 0.120
const _Y_CURB_TOP: float = 0.140
const _Y_WALL_TOP: float = 1.580

# Strictly RefCounted Resource caches (never Nodes); cleared via clear_cache().
static var _skyline_aerial_mat: ShaderMaterial = null
static var _skyline_lamp_mat: ShaderMaterial = null
static var _skyline_meshes: Dictionary = {}
static var _manhole_mesh: ArrayMesh = null
static var _fallback_road_markings_mat: Material = null

# Analytical height-exponential aerial-perspective skyline shader (solves 220m Froxel cutoff).
const _SKYLINE_AERIAL_SHADER_CODE: String = """shader_type spatial;
render_mode unshaded, cull_back;

uniform vec3 base_silhouette_color : source_color = vec3(0.036, 0.044, 0.062);
uniform vec3 rim_moon_color : source_color = vec3(0.105, 0.132, 0.175);
uniform vec3 haze_slate_color : source_color = vec3(0.088, 0.104, 0.132);
uniform vec3 urban_glow_color : source_color = vec3(0.28, 0.21, 0.15);
uniform vec3 window_warm_color : source_color = vec3(0.95, 0.72, 0.38);
uniform float heat_crimson_tint : hint_range(0.0, 1.0) = 0.0;
uniform float lightning_flash : hint_range(0.0, 2.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_n;

float _h12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 raw_n = MODEL_NORMAL_MATRIX * NORMAL;
	float n_len = length(raw_n);
	v_world_n = (n_len > 1e-5) ? (raw_n / n_len) : vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float nl = length(v_world_n);
	vec3 wn = (nl > 1e-5) ? (v_world_n / nl) : vec3(0.0, 1.0, 0.0);
	float dist = length(v_world_pos - CAMERA_POSITION_WORLD);

	// 1. Dark wet-night architectural massing with cool lunar top/rim catch + grounded base shadow
	float h_grad = smoothstep(0.0, 36.0, v_world_pos.y);
	float moon_dot = clamp(dot(wn, normalize(vec3(-0.42, 0.61, 0.67))), 0.0, 1.0);
	vec3 bldg_col = mix(base_silhouette_color * 0.72, base_silhouette_color * 1.15, h_grad);
	bldg_col += rim_moon_color * (moon_dot * 0.34 + smoothstep(0.65, 0.98, wn.y) * 0.18);

	// 2. Sparse procedural warm 2700K distant window specks (zero extra draw calls!)
	float is_wall = 1.0 - smoothstep(0.35, 0.70, abs(wn.y));
	float win_zone = smoothstep(4.5, 6.5, v_world_pos.y) * is_wall;
	if (win_zone > 0.01) {
		float horiz_coord = abs(wn.x) > abs(wn.z) ? v_world_pos.z : v_world_pos.x;
		vec2 cell = vec2(floor(horiz_coord * 0.32), floor(v_world_pos.y * 0.28));
		vec2 fuv = vec2(fract(horiz_coord * 0.32), fract(v_world_pos.y * 0.28));
		float pane = smoothstep(0.22, 0.30, fuv.x) * (1.0 - smoothstep(0.70, 0.78, fuv.x))
		           * smoothstep(0.24, 0.34, fuv.y) * (1.0 - smoothstep(0.66, 0.76, fuv.y));
		float occ_h = _h12(cell + vec2(13.7, 5.1));
		float lit = smoothstep(0.84, 0.96, occ_h);
		float warm_var = _h12(cell * 1.7 + vec2(3.1, 9.4));
		vec3 w_tint = mix(window_warm_color, vec3(0.76, 0.84, 0.92), smoothstep(0.86, 0.98, warm_var) * 0.45);
		float win_atten = exp(-max(dist - 360.0, 0.0) * 0.0022);
		bldg_col += w_tint * pane * lit * win_zone * win_atten * 0.42;
	}

	// 3. Height-exponential blue-slate aerial perspective (matches storm_sky horizon mist seamlessly!)
	float safe_heat = clamp(heat_crimson_tint, 0.0, 1.0);
	float safe_flash = clamp(lightning_flash, 0.0, 2.0);
	float h_exp = exp(-max(v_world_pos.y, 0.0) * 0.028);
	float fog_t = clamp(1.0 - exp(-max(dist - 170.0, 0.0) * 0.0023 * (0.52 + 0.48 * h_exp)), 0.0, 0.86);

	vec3 horizon_col = haze_slate_color + urban_glow_color * (0.28 * h_exp);
	horizon_col += vec3(0.58, 0.070, 0.095) * safe_heat * (0.32 + 0.16 * h_exp);
	horizon_col += vec3(0.68, 0.80, 1.00) * safe_flash * 0.24;

	ALBEDO = clamp(mix(bldg_col, horizon_col, fog_t), vec3(0.0), vec3(8.0));
}
"""

# Soft warm 2700K distant West Lafayette streetlight speck billboard shader (0 depth_texture).
const _SKYLINE_LAMP_SHADER_CODE: String = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec3 lamp_color : source_color = vec3(1.00, 0.72, 0.36);
uniform float lamp_energy : hint_range(0.1, 2.0) = 0.70;
uniform float peak_alpha : hint_range(0.05, 0.60) = 0.35;

varying vec3 v_world_origin;

void vertex() {
	vec3 wp = MODEL_MATRIX[3].xyz;
	v_world_origin = wp;
	float sx = max(length(MODEL_MATRIX[0].xyz), 1e-4);
	float sy = max(length(MODEL_MATRIX[1].xyz), 1e-4);
	vec4 vp = VIEW_MATRIX * vec4(wp, 1.0);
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
	float glow = exp(-(r * r) * 6.5) * (1.0 - smoothstep(0.52, 0.98, r));
	float dist = length(v_world_origin - CAMERA_POSITION_WORLD);
	float atten = exp(-max(dist - 360.0, 0.0) * 0.0020);
	float near_fade = smoothstep(140.0, 240.0, dist);
	ALBEDO = max(lamp_color, vec3(0.0)) * clamp(lamp_energy, 0.0, 2.0);
	ALPHA = clamp(glow * atten * near_fade * peak_alpha, 0.0, peak_alpha);
}
"""

const _TUNNEL_CORRIDOR_WIDTH: float = 3.6
const _TUNNEL_WALL_HEIGHT: float = 2.0
const _TUNNEL_ARCH_RISE: float = 1.4
const _TUNNEL_PORTAL_HEIGHT: float = 3.4
const _TUNNEL_ARCH_SEGMENTS: int = 10
const _SHAFT_HALF: float = 1.2
const _SHAFT_TOP_Y: float = -0.5

const _OMIT_NONE: int = 0
const _OMIT_POS_X: int = 1
const _OMIT_NEG_X: int = 2
const _OMIT_POS_Z: int = 4
const _OMIT_NEG_Z: int = 8
const _OMIT_POS_Y: int = 16
const _OMIT_NEG_Y: int = 32

## Single source of truth for all 18 orthogonal Steam Tunnel chambers (Y = -12.0m).
## Open portals use cardinal codes: "N" (-Z), "S" (+Z), "E" (+X), "W" (-X).
const _TUNNEL_CHAMBERS: Array[Dictionary] = [
	{
		"name": "Junction4B_Safehouse",
		"center": Vector3(0.0, -12.0, 185.0),
		"size": Vector3(14.0, 4.5, 14.0),
		"portals": ["N", "E", "W"],
		"has_shaft": false,
		"is_junction4b": true,
		"is_core": false,
		"lit": true,
	},
	{
		"name": "Chamber_StewElbow",
		"center": Vector3(80.0, -12.0, 185.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["W", "S", "N"],
		"has_shaft": false,
		"is_junction4b": false,
		"is_core": false,
		"lit": false,
	},
	{
		"name": "Chamber_HATCH_STEW",
		"center": Vector3(80.0, -12.0, 205.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["N"],
		"has_shaft": true,
		"is_junction4b": false,
		"is_core": false,
		"lit": true,
	},
	{
		"name": "Chamber_WalcTee",
		"center": Vector3(80.0, -12.0, 70.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["S", "E", "N", "W"],
		"has_shaft": false,
		"is_junction4b": false,
		"is_core": false,
		"lit": true,
	},
	{
		"name": "Chamber_HATCH_WALC",
		"center": Vector3(95.0, -12.0, 70.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["W"],
		"has_shaft": true,
		"is_junction4b": false,
		"is_core": false,
		"lit": false,
	},
	{
		"name": "Chamber_BheeElbow",
		"center": Vector3(80.0, -12.0, -145.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["S", "E"],
		"has_shaft": false,
		"is_junction4b": false,
		"is_core": false,
		"lit": false,
	},
	{
		"name": "Chamber_HATCH_BHEE",
		"center": Vector3(135.0, -12.0, -145.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["W", "E"],
		"has_shaft": true,
		"is_junction4b": false,
		"is_core": false,
		"lit": true,
	},
	{
		"name": "Chamber_KnoyElbow",
		"center": Vector3(215.0, -12.0, -145.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["W", "S"],
		"has_shaft": false,
		"is_junction4b": false,
		"is_core": false,
		"lit": false,
	},
	{
		"name": "Chamber_HATCH_KNOY",
		"center": Vector3(215.0, -12.0, -135.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["N"],
		"has_shaft": true,
		"is_junction4b": false,
		"is_core": false,
		"lit": false,
	},
	{
		"name": "Chamber_SpineMid",
		"center": Vector3(0.0, -12.0, 70.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["S", "E", "N"],
		"has_shaft": false,
		"is_junction4b": false,
		"is_core": false,
		"lit": true,
	},
	{
		"name": "Chamber_BellTowerCore",
		"center": Vector3(0.0, -12.0, 0.0),
		"size": Vector3(10.0, 4.2, 10.0),
		"portals": ["S", "W"],
		"has_shaft": false,
		"is_junction4b": false,
		"is_core": true,
		"lit": true,
	},
	{
		"name": "Chamber_AnvilNorth",
		"center": Vector3(-45.0, -12.0, 0.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["E", "S", "W"],
		"has_shaft": false,
		"is_junction4b": false,
		"is_core": false,
		"lit": false,
	},
	{
		"name": "Chamber_HATCH_ANVIL",
		"center": Vector3(-45.0, -12.0, 45.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["N", "S"],
		"has_shaft": true,
		"is_junction4b": false,
		"is_core": false,
		"lit": true,
	},
	{
		"name": "Chamber_MathElbow",
		"center": Vector3(-45.0, -12.0, 185.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["N", "E", "W"],
		"has_shaft": false,
		"is_junction4b": false,
		"is_core": false,
		"lit": false,
	},
	{
		"name": "Chamber_MathSubVault",
		"center": Vector3(-105.0, -12.0, 185.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["E", "N"],
		"has_shaft": false,
		"is_junction4b": false,
		"is_core": false,
		"lit": false,
	},
	{
		"name": "Chamber_MathLog",
		"center": Vector3(-105.0, -12.0, 145.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["S"],
		"has_shaft": false,
		"is_junction4b": false,
		"is_core": false,
		"lit": true,
	},
	{
		"name": "Chamber_LwsnElbow",
		"center": Vector3(-225.0, -12.0, 0.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["E", "N"],
		"has_shaft": false,
		"is_junction4b": false,
		"is_core": false,
		"lit": false,
	},
	{
		"name": "Chamber_HATCH_LWSN",
		"center": Vector3(-225.0, -12.0, -40.0),
		"size": Vector3(6.0, 3.8, 6.0),
		"portals": ["S"],
		"has_shaft": true,
		"is_junction4b": false,
		"is_core": false,
		"lit": true,
	},
]

## Single source of truth for all 19 vaulted corridors connecting the 18 chambers flush at portals.
const _TUNNEL_CORRIDORS: Array[Dictionary] = [
	{"id": "C01_J4B_StewElbow", "start": Vector3(7.0, -12.0, 185.0), "end": Vector3(77.0, -12.0, 185.0)},
	{"id": "C02_StewElbow_HatchStew", "start": Vector3(80.0, -12.0, 188.0), "end": Vector3(80.0, -12.0, 202.0)},
	{"id": "C03_StewElbow_WalcTee", "start": Vector3(80.0, -12.0, 182.0), "end": Vector3(80.0, -12.0, 73.0)},
	{"id": "C04_WalcTee_HatchWalc", "start": Vector3(83.0, -12.0, 70.0), "end": Vector3(92.0, -12.0, 70.0)},
	{"id": "C05_WalcTee_BheeElbow", "start": Vector3(80.0, -12.0, 67.0), "end": Vector3(80.0, -12.0, -142.0)},
	{"id": "C06_BheeElbow_HatchBhee", "start": Vector3(83.0, -12.0, -145.0), "end": Vector3(132.0, -12.0, -145.0)},
	{"id": "C07_HatchBhee_KnoyElbow", "start": Vector3(138.0, -12.0, -145.0), "end": Vector3(212.0, -12.0, -145.0)},
	{"id": "C08_KnoyElbow_HatchKnoy", "start": Vector3(215.0, -12.0, -142.0), "end": Vector3(215.0, -12.0, -138.0)},
	{"id": "C09_J4B_SpineMid", "start": Vector3(0.0, -12.0, 178.0), "end": Vector3(0.0, -12.0, 73.0)},
	{"id": "C10_SpineMid_WalcTee", "start": Vector3(3.0, -12.0, 70.0), "end": Vector3(77.0, -12.0, 70.0)},
	{"id": "C11_SpineMid_BellTowerCore", "start": Vector3(0.0, -12.0, 67.0), "end": Vector3(0.0, -12.0, 5.0)},
	{"id": "C12_BellTowerCore_AnvilNorth", "start": Vector3(-5.0, -12.0, 0.0), "end": Vector3(-42.0, -12.0, 0.0)},
	{"id": "C13_AnvilNorth_HatchAnvil", "start": Vector3(-45.0, -12.0, 3.0), "end": Vector3(-45.0, -12.0, 42.0)},
	{"id": "C14_HatchAnvil_MathElbow", "start": Vector3(-45.0, -12.0, 48.0), "end": Vector3(-45.0, -12.0, 182.0)},
	{"id": "C15_MathElbow_J4B", "start": Vector3(-42.0, -12.0, 185.0), "end": Vector3(-7.0, -12.0, 185.0)},
	{"id": "C16_MathElbow_MathSubVault", "start": Vector3(-48.0, -12.0, 185.0), "end": Vector3(-102.0, -12.0, 185.0)},
	{"id": "C17_MathSubVault_MathLog", "start": Vector3(-105.0, -12.0, 182.0), "end": Vector3(-105.0, -12.0, 148.0)},
	{"id": "C18_AnvilNorth_LwsnElbow", "start": Vector3(-48.0, -12.0, 0.0), "end": Vector3(-222.0, -12.0, 0.0)},
	{"id": "C19_LwsnElbow_HatchLwsn", "start": Vector3(-225.0, -12.0, -3.0), "end": Vector3(-225.0, -12.0, -37.0)},
]


# ==============================================================================
# 3. Public Static API (SCOPE.md + E2E Compatible)
# ==============================================================================

static func clear_cache() -> void:
	_skyline_aerial_mat = null
	_skyline_lamp_mat = null
	_skyline_meshes.clear()
	_manhole_mesh = null
	_fallback_road_markings_mat = null
	CampusInfillScript.clear_cache()


static func get_skyline_aerial_material() -> ShaderMaterial:
	if _skyline_aerial_mat != null:
		return _skyline_aerial_mat
	var sh := Shader.new()
	sh.code = _SKYLINE_AERIAL_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter(&"base_silhouette_color", Color(0.036, 0.044, 0.062, 1.0))
	mat.set_shader_parameter(&"rim_moon_color", Color(0.105, 0.132, 0.175, 1.0))
	mat.set_shader_parameter(&"haze_slate_color", Color(0.088, 0.104, 0.132, 1.0))
	mat.set_shader_parameter(&"urban_glow_color", Color(0.28, 0.21, 0.15, 1.0))
	mat.set_shader_parameter(&"window_warm_color", Color(0.95, 0.72, 0.38, 1.0))
	mat.set_shader_parameter(&"heat_crimson_tint", 0.0)
	mat.set_shader_parameter(&"lightning_flash", 0.0)
	_skyline_aerial_mat = mat
	return _skyline_aerial_mat


static func build_campus_layout() -> Node3D:
	var root := Node3D.new()
	root.name = "CampusLayout"
	root.position = Vector3.ZERO

	root.add_child(_build_ground_apron())
	root.add_child(_build_roads())
	root.add_child(_build_malls())
	root.add_child(_build_memorial_mall())
	root.add_child(_build_campus_quads_and_plazas())
	_build_sidewalks_and_curbs(root)
	root.add_child(_build_perimeter_boundaries())
	root.add_child(_build_distant_skyline_ring())
	root.add_child(_build_callbox_sockets())
	root.add_child(build_steam_tunnels())
	root.add_child(CampusInfillScript.build_campus_infill())

	return root


static func build() -> Node3D:
	return build_campus_layout()


static func build_campus() -> Node3D:
	return build_campus_layout()


static func build_steam_tunnels() -> Node3D:
	var tunnels_root := Node3D.new()
	tunnels_root.name = "SteamTunnels"
	tunnels_root.position = Vector3.ZERO

	var brick_tunnel_mat: Material = _MaterialLibrary.get_purdue_brick(&"tunnel")
	var dark_metal_mat: Material = _MaterialLibrary.get_dark_metal()
	var amber_conduit_mat: Material = _MaterialLibrary.get_emissive_accent(Color(1.0, 0.72, 0.24, 1.0), 4.5)
	var core_glow_mat: Material = _MaterialLibrary.get_emissive_accent(Color(0.22, 0.85, 1.0, 1.0), 4.0)

	# 1. Mount Junction4B_Safehouse FIRST so pre-order name searches always find (0, -12, +185) first.
	var j4b_spec: Dictionary = _TUNNEL_CHAMBERS[0]
	var j4b_node: Node3D = _build_junction_4b_safehouse(j4b_spec, brick_tunnel_mat, dark_metal_mat, amber_conduit_mat)
	tunnels_root.add_child(j4b_node)

	# 2. Build the remaining 17 chambers under TunnelChambers (intentionally no "Junction" token).
	var chambers_root := Node3D.new()
	chambers_root.name = "TunnelChambers"
	tunnels_root.add_child(chambers_root)

	var st_chambers_brick: SurfaceTool = _ArchPrimitives.begin_surface()
	var st_chambers_metal: SurfaceTool = _ArchPrimitives.begin_surface()
	var st_chambers_amber: SurfaceTool = _ArchPrimitives.begin_surface()
	var st_core_glow: SurfaceTool = _ArchPrimitives.begin_surface()

	for idx: int in range(1, _TUNNEL_CHAMBERS.size()):
		var spec: Dictionary = _TUNNEL_CHAMBERS[idx]
		var cname: String = String(spec["name"])
		var center: Vector3 = spec["center"] as Vector3
		var size: Vector3 = spec["size"] as Vector3
		var portals: Array = spec["portals"] as Array
		var has_shaft: bool = bool(spec["has_shaft"])
		var is_core: bool = bool(spec["is_core"])
		var lit: bool = bool(spec["lit"])

		var c_node := Node3D.new()
		c_node.name = cname
		c_node.position = center
		chambers_root.add_child(c_node)

		_emit_chamber_geometry_and_colliders(
			st_chambers_brick,
			center,
			size,
			portals,
			has_shaft,
			c_node,
			Vector3.ZERO
		)

		if is_core:
			# Superconducting conduit ring around the Bell Tower Core Vault ceiling perimeter.
			var hw_c: float = size.x * 0.5
			var hd_c: float = size.z * 0.5
			var y_beam_lo: float = center.y + size.y - 0.24
			var y_beam_hi: float = center.y + size.y - 0.04
			_add_box_ex(
				st_chambers_metal,
				Vector3(center.x, (y_beam_lo + y_beam_hi) * 0.5, center.z - 2.6),
				Vector3(size.x - 0.16, y_beam_hi - y_beam_lo, 0.24),
				_ArchPrimitives.encode_vcolor(0.70, 0.25, 0.0, 0.3),
				_ArchPrimitives.encode_vcolor(0.90, 0.15, 0.0, 0.3),
				1.0,
				Basis.IDENTITY,
				_OMIT_NONE
			)
			_add_box_ex(
				st_chambers_metal,
				Vector3(center.x, (y_beam_lo + y_beam_hi) * 0.5, center.z + 2.6),
				Vector3(size.x - 0.16, y_beam_hi - y_beam_lo, 0.24),
				_ArchPrimitives.encode_vcolor(0.70, 0.25, 0.0, 0.3),
				_ArchPrimitives.encode_vcolor(0.90, 0.15, 0.0, 0.3),
				1.0,
				Basis.IDENTITY,
				_OMIT_NONE
			)
			_add_box_ex(
				st_core_glow,
				Vector3(center.x + hw_c - 0.16, center.y + 3.62, center.z),
				Vector3(0.08, 0.12, hd_c * 1.4),
				_ArchPrimitives.encode_vcolor(1.0, 0.0, 0.0, 0.0),
				_ArchPrimitives.encode_vcolor(1.0, 0.0, 0.0, 0.0),
				1.0,
				Basis.IDENTITY,
				_OMIT_NONE
			)
			_ArchPrimitives.add_socket(c_node, "Socket_BellTowerCoreVault", Vector3.ZERO)
		elif not has_shaft:
			# Overhead amber conduit lamp bar centered cleanly below ceiling (no overlap).
			var y_bar: float = center.y + size.y - 0.14
			_add_box_ex(
				st_chambers_amber,
				Vector3(center.x, y_bar, center.z),
				Vector3(1.6, 0.06, 0.14),
				_ArchPrimitives.encode_vcolor(1.0, 0.0, 0.0, 0.0),
				_ArchPrimitives.encode_vcolor(1.0, 0.0, 0.0, 0.0),
				1.0,
				Basis.IDENTITY,
				_OMIT_NONE
			)

		if lit:
			var light := OmniLight3D.new()
			light.name = "%s_Light" % cname
			light.position = Vector3(0.0, size.y - 0.45, 0.0)
			light.light_color = Color(0.50, 0.85, 1.0, 1.0) if is_core else Color(1.0, 0.74, 0.38, 1.0)
			light.light_energy = 2.4 if is_core else 1.85
			light.omni_range = 15.0 if is_core else 11.5
			light.omni_attenuation = 1.4
			light.shadow_enabled = false
			c_node.add_child(light)

	var chambers_brick_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_chambers_brick, brick_tunnel_mat, null, false)
	_ArchPrimitives.create_mesh_instance("TunnelChambers_BrickMesh", chambers_brick_mesh, Vector3.ZERO, chambers_root)
	var chambers_metal_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_chambers_metal, dark_metal_mat, null, false)
	if chambers_metal_mesh.get_surface_count() > 0:
		_ArchPrimitives.create_mesh_instance("TunnelChambers_MetalMesh", chambers_metal_mesh, Vector3.ZERO, chambers_root)
	var chambers_amber_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_chambers_amber, amber_conduit_mat, null, false)
	if chambers_amber_mesh.get_surface_count() > 0:
		_ArchPrimitives.create_mesh_instance("TunnelChambers_ConduitMesh", chambers_amber_mesh, Vector3.ZERO, chambers_root)
	var core_glow_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_core_glow, core_glow_mat, null, false)
	if core_glow_mesh.get_surface_count() > 0:
		_ArchPrimitives.create_mesh_instance("TunnelChambers_CoreGlowMesh", core_glow_mesh, Vector3.ZERO, chambers_root)

	# 3. Build all 19 vaulted brick corridors + overhead conduit strips + trimesh + backup sub-floor colliders.
	tunnels_root.add_child(_build_tunnel_corridors(brick_tunnel_mat, amber_conduit_mat))

	# 4. Build all 6 physical Hatch Shafts with vertical shafts, collars/blast door, colliders, and child sockets.
	tunnels_root.add_child(_build_hatch_shafts(brick_tunnel_mat, dark_metal_mat, amber_conduit_mat))

	return tunnels_root


static func get_road_splines() -> Dictionary:
	var defs: Array[Dictionary] = [
		{
			"id": &"state_street",
			"display_name": "State Street",
			"start": Vector3(-390.0, _Y_ROADS, 285.0),
			"end": Vector3(390.0, _Y_ROADS, 285.0),
			"width": 18.0,
			"lanes": 4,
			"drivable": true,
			"is_pedestrian_mall": false,
			"elevation_y": _Y_ROADS,
		},
		{
			"id": &"stadium_ave",
			"display_name": "Stadium Avenue",
			"start": Vector3(-390.0, _Y_ROADS, -340.0),
			"end": Vector3(340.0, _Y_ROADS, -340.0),
			"width": 16.0,
			"lanes": 4,
			"drivable": true,
			"is_pedestrian_mall": false,
			"elevation_y": _Y_ROADS,
		},
		{
			"id": &"northwestern_ave",
			"display_name": "Northwestern Avenue",
			"start": Vector3(160.0, _Y_NW_AVE, -390.0),
			"end": Vector3(360.0, _Y_NW_AVE, 120.0),
			"width": 16.0,
			"lanes": 4,
			"drivable": true,
			"is_pedestrian_mall": false,
			"elevation_y": _Y_NW_AVE,
		},
		{
			"id": &"grant_street",
			"display_name": "N. Grant Street",
			"start": Vector3(265.0, _Y_ROADS, -260.0),
			"end": Vector3(265.0, _Y_ROADS, 380.0),
			"width": 13.0,
			"lanes": 2,
			"drivable": true,
			"is_pedestrian_mall": false,
			"elevation_y": _Y_ROADS,
		},
		{
			"id": &"university_street",
			"display_name": "N. University Street",
			"start": Vector3(-185.0, _Y_ROADS, -340.0),
			"end": Vector3(-185.0, _Y_ROADS, 285.0),
			"width": 14.0,
			"lanes": 3,
			"drivable": true,
			"is_pedestrian_mall": false,
			"elevation_y": _Y_ROADS,
		},
		{
			"id": &"mitch_daniels_blvd",
			"display_name": "Mitch Daniels Boulevard",
			"start": Vector3(-380.0, _Y_ROADS, 355.0),
			"end": Vector3(120.0, _Y_ROADS, 355.0),
			"width": 12.0,
			"lanes": 2,
			"drivable": true,
			"is_pedestrian_mall": false,
			"elevation_y": _Y_ROADS,
		},
		{
			"id": &"third_street",
			"display_name": "Third Street Starship Strip",
			"start": Vector3(-360.0, _Y_ROADS, -25.0),
			"end": Vector3(-192.0, _Y_ROADS, -25.0),
			"width": 11.0,
			"lanes": 2,
			"drivable": true,
			"is_pedestrian_mall": false,
			"elevation_y": _Y_ROADS,
		},
		{
			"id": &"centennial_mall",
			"display_name": "Centennial Mall",
			"start": Vector3(65.0, _Y_MALLS, -110.0),
			"end": Vector3(65.0, _Y_MALLS, 180.0),
			"width": 12.0,
			"lanes": 0,
			"drivable": false,
			"is_pedestrian_mall": true,
			"elevation_y": _Y_MALLS,
		},
		{
			"id": &"hello_walk",
			"display_name": "Hello Walk",
			"start": Vector3(-80.0, _Y_MALLS, 50.0),
			"end": Vector3(75.5, _Y_MALLS, 50.0),
			"width": 10.0,
			"lanes": 0,
			"drivable": false,
			"is_pedestrian_mall": true,
			"elevation_y": _Y_MALLS,
		},
	]

	var result: Dictionary = {}
	for d: Dictionary in defs:
		var id_key: StringName = d["id"] as StringName
		var p_start: Vector3 = d["start"] as Vector3
		var p_end: Vector3 = d["end"] as Vector3
		var seg_len: float = p_start.distance_to(p_end)
		var pts: PackedVector3Array = _sample_line_points(p_start, p_end, 20.0)
		result[id_key] = {
			"id": id_key,
			"display_name": String(d["display_name"]),
			"points": pts,
			"start": p_start,
			"end": p_end,
			"width": float(d["width"]),
			"lanes": int(d["lanes"]),
			"drivable": bool(d["drivable"]),
			"is_pedestrian_mall": bool(d["is_pedestrian_mall"]),
			"elevation_y": float(d["elevation_y"]),
			"length_m": seg_len,
		}
	return result


static func get_callbox_positions() -> PackedVector3Array:
	return PackedVector3Array(CALLBOX_POSITIONS)


static func is_in_memorial_mall_grass(world_pos: Vector3) -> bool:
	if not world_pos.is_finite():
		return false
	if world_pos.y < -2.0 or world_pos.y > 4.0:
		return false
	return (
		world_pos.x >= MEMORIAL_MALL_BOUNDS.position.x
		and world_pos.x <= MEMORIAL_MALL_BOUNDS.position.x + MEMORIAL_MALL_BOUNDS.size.x
		and world_pos.z >= MEMORIAL_MALL_BOUNDS.position.y
		and world_pos.z <= MEMORIAL_MALL_BOUNDS.position.y + MEMORIAL_MALL_BOUNDS.size.y
	)


static func is_in_steam_tunnels(world_pos: Vector3) -> bool:
	if not world_pos.is_finite():
		return false
	if world_pos.y > -6.0 or world_pos.y < -15.5:
		return false

	var px: float = world_pos.x
	var pz: float = world_pos.z
	var chamber_pad: float = 0.5
	for ch: Dictionary in _TUNNEL_CHAMBERS:
		var c: Vector3 = ch["center"] as Vector3
		var sz: Vector3 = ch["size"] as Vector3
		var hx: float = sz.x * 0.5 + chamber_pad
		var hz: float = sz.z * 0.5 + chamber_pad
		if absf(px - c.x) <= hx and absf(pz - c.z) <= hz:
			return true

	var corr_half_margin: float = _TUNNEL_CORRIDOR_WIDTH * 0.5 + 0.5  # 2.3m
	var corr_end_pad: float = 0.5
	for corr: Dictionary in _TUNNEL_CORRIDORS:
		var p0: Vector3 = corr["start"] as Vector3
		var p1: Vector3 = corr["end"] as Vector3
		var min_x: float = minf(p0.x, p1.x)
		var max_x: float = maxf(p0.x, p1.x)
		var min_z: float = minf(p0.z, p1.z)
		var max_z: float = maxf(p0.z, p1.z)
		if absf(p1.x - p0.x) > absf(p1.z - p0.z):
			# East-West corridor
			if px >= min_x - corr_end_pad and px <= max_x + corr_end_pad and absf(pz - p0.z) <= corr_half_margin:
				return true
		else:
			# North-South corridor
			if pz >= min_z - corr_end_pad and pz <= max_z + corr_end_pad and absf(px - p0.x) <= corr_half_margin:
				return true

	return false


# ==============================================================================
# 4. L0 — Campus Ground Apron (800m x 800m, Y = 0.000m)
# ==============================================================================

static func _build_ground_apron() -> Node3D:
	var apron_node := Node3D.new()
	apron_node.name = "GroundApron"

	var st: SurfaceTool = _ArchPrimitives.begin_surface()
	var vc: Color = _ArchPrimitives.encode_vcolor(0.76, 0.24, 0.0, 0.0)
	_emit_subdivided_xz_plane(
		st,
		-CAMPUS_HALF_EXTENT,
		CAMPUS_HALF_EXTENT,
		-CAMPUS_HALF_EXTENT,
		CAMPUS_HALF_EXTENT,
		_Y_APRON,
		16,
		16,
		vc,
		1.0
	)
	var mat: Material = _MaterialLibrary.get_wet_asphalt(false, 2.0, 0.35)
	var mesh: ArrayMesh = _ArchPrimitives.commit_surface(st, mat, null, false)
	_ArchPrimitives.create_mesh_instance("GroundApron_Mesh", mesh, Vector3.ZERO, apron_node)

	# Single continuous WORLD_STATIC 800x1x800m slab (top Y = 0.000m, bottom Y = -1.000m).
	_ArchPrimitives.create_static_box_collider(
		"GroundApron_Collider",
		Vector3(0.0, -0.5, 0.0),
		Vector3(CAMPUS_HALF_EXTENT * 2.0, 1.0, CAMPUS_HALF_EXTENT * 2.0),
		apron_node
	)
	return apron_node


# ==============================================================================
# 5. L1 (Y = +0.015m) & L2.5 (Y = +0.022m) — All 7 Roads + 4 Flush Intersections
# ==============================================================================

static func _build_roads() -> Node3D:
	var roads_root := Node3D.new()
	roads_root.name = "Roads"

	var asphalt_4lane: Material = _MaterialLibrary.get_wet_asphalt(true, 4.0, 0.58)
	var asphalt_3lane: Material = _MaterialLibrary.get_wet_asphalt(true, 3.0, 0.58)
	var asphalt_2lane: Material = _MaterialLibrary.get_wet_asphalt(true, 2.0, 0.58)
	var asphalt_intersection: Material = _MaterialLibrary.get_wet_asphalt(false, 2.0, 0.60)
	var asphalt_nw_crossing: Material = _MaterialLibrary.get_wet_asphalt(false, 4.0, 0.60)

	# 1. State Street (Z = +285, W = 18m, 4-lane, split cleanly around University St & Grant St)
	var state_mesh: ArrayMesh = _build_segmented_straight_road_mesh(
		Vector3(-390.0, _Y_ROADS, 285.0),
		Vector3(390.0, _Y_ROADS, 285.0),
		18.0,
		[Vector2(0.0, 198.0), Vector2(212.0, 648.5), Vector2(661.5, 780.0)],
		asphalt_4lane,
		4
	)
	_ArchPrimitives.create_mesh_instance("Road_StateStreet", state_mesh, Vector3.ZERO, roads_root)

	# 2. Stadium Avenue (Z = -340, W = 16m, 4-lane, split cleanly around University St)
	var stadium_mesh: ArrayMesh = _build_segmented_straight_road_mesh(
		Vector3(-390.0, _Y_ROADS, -340.0),
		Vector3(340.0, _Y_ROADS, -340.0),
		16.0,
		[Vector2(0.0, 198.0), Vector2(212.0, 730.0)],
		asphalt_4lane,
		4
	)
	_ArchPrimitives.create_mesh_instance("Road_StadiumAve", stadium_mesh, Vector3.ZERO, roads_root)

	# 3. N. Grant Street (X = +265, W = 13m, 2-lane, split cleanly around State St)
	var grant_mesh: ArrayMesh = _build_segmented_straight_road_mesh(
		Vector3(265.0, _Y_ROADS, -260.0),
		Vector3(265.0, _Y_ROADS, 380.0),
		13.0,
		[Vector2(0.0, 536.0), Vector2(554.0, 640.0)],
		asphalt_2lane,
		4
	)
	_ArchPrimitives.create_mesh_instance("Road_GrantStreet", grant_mesh, Vector3.ZERO, roads_root)

	# 4. N. University Street (X = -185, W = 14m, 3-lane, split cleanly at Stadium, Third St, State St)
	var univ_mesh: ArrayMesh = _build_segmented_straight_road_mesh(
		Vector3(-185.0, _Y_ROADS, -340.0),
		Vector3(-185.0, _Y_ROADS, 285.0),
		14.0,
		[Vector2(8.0, 309.5), Vector2(320.5, 616.0)],
		asphalt_3lane,
		4
	)
	_ArchPrimitives.create_mesh_instance("Road_UniversityStreet", univ_mesh, Vector3.ZERO, roads_root)

	# 5. Mitch Daniels Blvd (Z = +355, W = 12m, 2-lane, continuous X in [-380, +120])
	var mitch_mesh: ArrayMesh = _build_segmented_straight_road_mesh(
		Vector3(-380.0, _Y_ROADS, 355.0),
		Vector3(120.0, _Y_ROADS, 355.0),
		12.0,
		[Vector2(0.0, 500.0)],
		asphalt_2lane,
		4
	)
	_ArchPrimitives.create_mesh_instance("Road_MitchDanielsBlvd", mitch_mesh, Vector3.ZERO, roads_root)

	# 6. Third Street Starship Strip (Z = -25, W = 11m, 2-lane, stops flush at University St west edge -192)
	var third_mesh: ArrayMesh = _build_segmented_straight_road_mesh(
		Vector3(-360.0, _Y_ROADS, -25.0),
		Vector3(-192.0, _Y_ROADS, -25.0),
		11.0,
		[Vector2(0.0, 168.0)],
		asphalt_2lane,
		4
	)
	_ArchPrimitives.create_mesh_instance("Road_ThirdStreet", third_mesh, Vector3.ZERO, roads_root)

	# 7. Four Exact Flush Unmarked Intersection Pads at Y = +0.015m (0.0000 m^2 overlap with L1 roads)
	var st_inter: SurfaceTool = _ArchPrimitives.begin_surface()
	var vc_inter: Color = _ArchPrimitives.encode_vcolor(0.92, 0.08, 0.0, 0.0)
	_emit_subdivided_xz_plane(st_inter, -192.0, -178.0, 276.0, 294.0, _Y_ROADS, 2, 2, vc_inter, 1.0)
	_emit_subdivided_xz_plane(st_inter, 258.5, 271.5, 276.0, 294.0, _Y_ROADS, 2, 2, vc_inter, 1.0)
	_emit_subdivided_xz_plane(st_inter, -192.0, -178.0, -348.0, -332.0, _Y_ROADS, 2, 2, vc_inter, 1.0)
	_emit_subdivided_xz_plane(st_inter, -192.0, -178.0, -30.5, -19.5, _Y_ROADS, 2, 2, vc_inter, 1.0)
	var inter_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_inter, asphalt_intersection, null, false)
	_ArchPrimitives.create_mesh_instance("Road_Intersections", inter_mesh, Vector3.ZERO, roads_root)

	# 8. L2.5 Diagonal Northwestern Avenue (SINGLE MeshInstance3D, 2 surfaces, Y = +0.022m)
	#    Full diagonal (+160, 0.022, -390) -> (+360, 0.022, +120), W = 16.0m, L = 547.8138m.
	#    Surface 0: 4-lane marked stretches [0,40], [68,248], [327,L]
	#    Surface 1: unmarked crossing pads over Stadium Ave [40,68] & Grant St [248,327]
	var nw_start := Vector3(160.0, _Y_NW_AVE, -390.0)
	var nw_end := Vector3(360.0, _Y_NW_AVE, 120.0)
	var nw_len: float = nw_start.distance_to(nw_end)
	var nw_mesh := ArrayMesh.new()
	nw_mesh = _build_segmented_straight_road_mesh(
		nw_start,
		nw_end,
		16.0,
		[Vector2(0.0, 40.0), Vector2(68.0, 248.0), Vector2(327.0, nw_len)],
		asphalt_4lane,
		4,
		nw_mesh
	)
	nw_mesh = _build_segmented_straight_road_mesh(
		nw_start,
		nw_end,
		16.0,
		[Vector2(40.0, 68.0), Vector2(248.0, 327.0)],
		asphalt_nw_crossing,
		4,
		nw_mesh
	)
	_ArchPrimitives.create_mesh_instance("Road_NorthwesternAve", nw_mesh, Vector3.ZERO, roads_root)

	# 9. Weathered Pedestrian Crosswalks & Stop Bars (single batched MeshInstance3D strictly inside [-390, +390])
	roads_root.add_child(_build_crosswalks())

	# 10. Cast-Iron Utility Manhole Covers (4x4 spatial grid MultiMeshInstance3D, zero "hatch" names)
	roads_root.add_child(_build_road_manholes())

	return roads_root


# ==============================================================================
# 6. L2 (Y = +0.020m) & L4 (Trim) — Pedestrian Malls & Memorial Border Walkways
# ==============================================================================

static func _build_malls() -> Node3D:
	var malls_root := Node3D.new()
	malls_root.name = "Malls"

	var concrete_mat: Material = _MaterialLibrary.get_sidewalk_concrete()
	var brick_mall_mat: Material = _MaterialLibrary.get_purdue_brick(&"weathered")
	var limestone_trim_mat: Material = _MaterialLibrary.get_indiana_limestone(&"trim")

	# 1. Engineering Mall Concrete Plaza ([-10,+85] x [-240,-110]) with 16-gon r=18.5m Fountain cutout around (+35,-175)
	var st_eng: SurfaceTool = _ArchPrimitives.begin_surface()
	var vc_concrete: Color = _ArchPrimitives.encode_vcolor(0.90, 0.14, 0.0, 0.0)
	_emit_engineering_mall_with_cutout(st_eng, _Y_MALLS, vc_concrete)
	var eng_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_eng, concrete_mat, null, false)
	_ArchPrimitives.create_mesh_instance("Mall_Engineering", eng_mesh, Vector3.ZERO, malls_root)

	# 2. L4 Engineering Mall Outer Limestone Border Trim (0.8m wide, Y in [-0.020, +0.080m], strictly outside [-10,+85]x[-240,-110])
	#    Broken cleanly at Centennial Mall (X in [+59,+71] south edge) & Hovde Hall + Col_TurretPedestalR (Z in [-151,-115.5] west edge).
	var st_trim: SurfaceTool = _ArchPrimitives.begin_surface()
	var trim_bot: Color = _ArchPrimitives.encode_vcolor(0.62, 0.34, 0.0, 0.2)
	var trim_top: Color = _ArchPrimitives.encode_vcolor(0.92, 0.14, 0.0, 0.2)
	var trim_specs: Array[Dictionary] = [
		# North edge (includes NW & NE corners)
		{"name": "EngTrim_North", "x0": -10.8, "x1": 85.8, "z0": -240.8, "z1": -240.0, "omit": _OMIT_NONE},
		# East edge (starts flush at Z=-240.0, includes SE corner)
		{"name": "EngTrim_East", "x0": 85.0, "x1": 85.8, "z0": -240.0, "z1": -109.2, "omit": _OMIT_NEG_Z},
		# South-West stretch (includes SW corner, stops at Centennial west X=+59.0)
		{"name": "EngTrim_SouthWest", "x0": -10.8, "x1": 59.0, "z0": -110.0, "z1": -109.2, "omit": _OMIT_NONE},
		# South-East stretch (starts at Centennial east X=+71.0, butts flush against East edge X=+85.0)
		{"name": "EngTrim_SouthEast", "x0": 71.0, "x1": 85.0, "z0": -110.0, "z1": -109.2, "omit": _OMIT_POS_X},
		# West-North stretch (butts flush at North edge Z=-240.0, stops at Hovde north Z=-151.0)
		{"name": "EngTrim_WestNorth", "x0": -10.8, "x1": -10.0, "z0": -240.0, "z1": -151.0, "omit": _OMIT_NEG_Z},
		# West-South stretch (starts 0.50m south of Hovde Col_TurretPedestalR Z=-116.0, butts flush at South-West edge Z=-110.0)
		{"name": "EngTrim_WestSouth", "x0": -10.8, "x1": -10.0, "z0": -115.5, "z1": -110.0, "omit": _OMIT_POS_Z},
	]
	var trim_h: float = _Y_TRIM_TOP - _Y_BOX_BOTTOM
	var trim_cy: float = (_Y_TRIM_TOP + _Y_BOX_BOTTOM) * 0.5
	for ts: Dictionary in trim_specs:
		var x0: float = float(ts["x0"])
		var x1: float = float(ts["x1"])
		var z0: float = float(ts["z0"])
		var z1: float = float(ts["z1"])
		var center := Vector3((x0 + x1) * 0.5, trim_cy, (z0 + z1) * 0.5)
		var size := Vector3(x1 - x0, trim_h, z1 - z0)
		_add_box_ex(st_trim, center, size, trim_bot, trim_top, 1.0, Basis.IDENTITY, int(ts["omit"]))
		_ArchPrimitives.create_static_box_collider(String(ts["name"]) + "_Col", center, size, malls_root)
	var trim_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_trim, limestone_trim_mat, null, false)
	_ArchPrimitives.create_mesh_instance("Mall_EngineeringTrim", trim_mesh, Vector3.ZERO, malls_root)

	# 3. Centennial Mall Brick Promenade (X in [+59,+71], Z in [-110,+180], Y = +0.020m, COLOR.a = 0.1)
	var st_cent: SurfaceTool = _ArchPrimitives.begin_surface()
	var vc_brick_mall: Color = _ArchPrimitives.encode_vcolor(0.88, 0.18, 0.0, 0.1)
	_emit_subdivided_xz_plane(st_cent, 59.0, 71.0, -110.0, 180.0, _Y_MALLS, 2, 24, vc_brick_mall, 1.0)
	var cent_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_cent, brick_mall_mat, null, false)
	_ArchPrimitives.create_mesh_instance("Mall_Centennial", cent_mesh, Vector3.ZERO, malls_root)

	# 4. Hello Walk Brick Promenade (Z in [+45,+55], split strictly around Centennial Mall, stops 0.5m clear of WALC +76)
	var st_hello: SurfaceTool = _ArchPrimitives.begin_surface()
	_emit_subdivided_xz_plane(st_hello, -80.0, 59.0, 45.0, 55.0, _Y_MALLS, 14, 2, vc_brick_mall, 1.0)
	_emit_subdivided_xz_plane(st_hello, 71.0, 75.5, 45.0, 55.0, _Y_MALLS, 1, 2, vc_brick_mall, 1.0)
	var hello_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_hello, brick_mall_mat, null, false)
	_ArchPrimitives.create_mesh_instance("Mall_HelloWalk", hello_mesh, Vector3.ZERO, malls_root)

	# 5. Memorial Mall Concrete Border Walkways (4.0m wide framing West, East, and South at Y = +0.020m, strictly disjoint)
	var st_border: SurfaceTool = _ArchPrimitives.begin_surface()
	_emit_subdivided_xz_plane(st_border, -84.0, -80.0, 55.0, 185.0, _Y_MALLS, 1, 12, vc_concrete, 1.0)
	_emit_subdivided_xz_plane(st_border, 45.0, 49.0, 55.0, 185.0, _Y_MALLS, 1, 12, vc_concrete, 1.0)
	_emit_subdivided_xz_plane(st_border, -84.0, 49.0, 185.0, 189.0, _Y_MALLS, 12, 1, vc_concrete, 1.0)
	var border_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_border, concrete_mat, null, false)
	_ArchPrimitives.create_mesh_instance("Mall_MemorialBorderWalks", border_mesh, Vector3.ZERO, malls_root)

	return malls_root


static func _emit_engineering_mall_with_cutout(st: SurfaceTool, y_plane: float, vcolor: Color) -> void:
	# Outer bounds: X in [-10, +85], Z in [-240, -110].
	# Inner square housing 16-gon cutout (r = 18.5m around C = (+35, -175)): X in [+15, +55], Z in [-195, -155].
	# 4 strictly disjoint outer rectangles:
	_emit_subdivided_xz_plane(st, -10.0, 85.0, -240.0, -195.0, y_plane, 8, 4, vcolor, 1.0)
	_emit_subdivided_xz_plane(st, -10.0, 85.0, -155.0, -110.0, y_plane, 8, 4, vcolor, 1.0)
	_emit_subdivided_xz_plane(st, -10.0, 15.0, -195.0, -155.0, y_plane, 2, 4, vcolor, 1.0)
	_emit_subdivided_xz_plane(st, 55.0, 85.0, -195.0, -155.0, y_plane, 3, 4, vcolor, 1.0)

	# 16 strictly convex trapezoids bridging r = 18.5m circle to the 40x40m square boundary (half = 20.0m).
	var cx: float = 35.0
	var cz: float = -175.0
	var r_in: float = 18.5
	var sq_half: float = 20.0
	var segs: int = 16
	for k: int in range(segs):
		var th0: float = TAU * float(k) / float(segs)
		var th1: float = TAU * float((k + 1) % segs) / float(segs)
		var d0x: float = cos(th0)
		var d0z: float = sin(th0)
		var d1x: float = cos(th1)
		var d1z: float = sin(th1)

		var t0_sq: float = sq_half / maxf(absf(d0x), absf(d0z))
		var t1_sq: float = sq_half / maxf(absf(d1x), absf(d1z))

		var pin0 := Vector3(cx + d0x * r_in, y_plane, cz + d0z * r_in)
		var pout0 := Vector3(cx + d0x * t0_sq, y_plane, cz + d0z * t0_sq)
		var pout1 := Vector3(cx + d1x * t1_sq, y_plane, cz + d1z * t1_sq)
		var pin1 := Vector3(cx + d1x * r_in, y_plane, cz + d1z * r_in)

		_add_quad_oriented(
			st,
			pin0, Vector2(pin0.x, pin0.z), vcolor,
			pout0, Vector2(pout0.x, pout0.z), vcolor,
			pout1, Vector2(pout1.x, pout1.z), vcolor,
			pin1, Vector2(pin1.x, pin1.z), vcolor,
			Vector3.UP
		)


# ==============================================================================
# 7. L3 (Y = +0.030m) — Memorial Mall Grass Quad, Socket & Area3D Zone
# ==============================================================================

static func _build_memorial_mall() -> Node3D:
	var mem_root := Node3D.new()
	mem_root.name = "MemorialMall"

	var st: SurfaceTool = _ArchPrimitives.begin_surface()
	var vc_grass: Color = _ArchPrimitives.encode_vcolor(0.92, 0.12, 0.0, 0.0)
	_emit_subdivided_xz_plane(st, -80.0, 45.0, 55.0, 185.0, _Y_GRASS, 12, 12, vc_grass, 0.25)
	var grass_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st, _MaterialLibrary.get_grass_turf(), null, false)
	_ArchPrimitives.create_mesh_instance("Mall_MemorialGrass", grass_mesh, Vector3.ZERO, mem_root)

	# Upgraded Memorial Mall Architecture: crossed brick Purdue diagonal desire-paths,
	# Bell Tower N-S Vista Brick Promenade under Free-Roam Spawn (0, 82), and Central Stone Compass Plaza at (-17.5, 120).
	var brick_mat: Material = _MaterialLibrary.get_purdue_brick(&"weathered")
	var limestone_mat: Material = _MaterialLibrary.get_indiana_limestone(&"trim")
	var brass_mat: Material = _MaterialLibrary.get_bronze_gold_metal()

	var st_diag_brick: SurfaceTool = _ArchPrimitives.begin_surface()
	var st_vista_brick: SurfaceTool = _ArchPrimitives.begin_surface()
	var st_stone: SurfaceTool = _ArchPrimitives.begin_surface()
	var st_brass: SurfaceTool = _ArchPrimitives.begin_surface()

	var vc_brick: Color = _ArchPrimitives.encode_vcolor(0.90, 0.16, 0.0, 0.10)
	var vc_stone_bot: Color = _ArchPrimitives.encode_vcolor(0.68, 0.28, 0.0, 0.20)
	var vc_stone_top: Color = _ArchPrimitives.encode_vcolor(0.95, 0.10, 0.0, 0.20)
	var vc_brass: Color = _ArchPrimitives.encode_vcolor(0.96, 0.08, 0.0, 0.40)

	var compass_c := Vector2(-17.5, 120.0)
	var compass_r: float = 12.0
	var diag_w: float = 4.4
	var edge_w: float = 0.28

	# 1. Crossed Purdue Brick Diagonal Desire-Paths (4 radial arms stopping cleanly at r = 12.0m compass rim)
	var corners: Array[Vector2] = [
		Vector2(-78.0, 57.0),
		Vector2(43.0, 183.0),
		Vector2(43.0, 57.0),
		Vector2(-78.0, 183.0),
	]
	for corner: Vector2 in corners:
		var delta: Vector2 = corner - compass_c
		var total_len: float = delta.length()
		var dir2: Vector2 = delta / total_len
		var right2 := Vector2(-dir2.y, dir2.x)
		var arm_start: Vector2 = compass_c + dir2 * (compass_r - 0.15)
		var arm_end: Vector2 = corner
		var arm_len: float = arm_start.distance_to(arm_end)
		var segs: int = maxi(4, int(ceil(arm_len / 12.0)))
		var hw: float = diag_w * 0.5
		for si: int in range(segs):
			var s0: float = arm_len * float(si) / float(segs)
			var s1: float = arm_len * float(si + 1) / float(segs)
			var p0: Vector2 = arm_start + dir2 * s0
			var p1: Vector2 = arm_start + dir2 * s1
			var v00 := Vector3(p0.x - right2.x * hw, _Y_MEMORIAL_DIAG, p0.y - right2.y * hw)
			var v10 := Vector3(p0.x + right2.x * hw, _Y_MEMORIAL_DIAG, p0.y + right2.y * hw)
			var v11 := Vector3(p1.x + right2.x * hw, _Y_MEMORIAL_DIAG, p1.y + right2.y * hw)
			var v01 := Vector3(p1.x - right2.x * hw, _Y_MEMORIAL_DIAG, p1.y - right2.y * hw)
			_add_quad_oriented(
				st_diag_brick,
				v00, Vector2(0.0, s0), vc_brick,
				v10, Vector2(diag_w, s0), vc_brick,
				v11, Vector2(diag_w, s1), vc_brick,
				v01, Vector2(0.0, s1), vc_brick,
				Vector3.UP
			)
		# Flanking 0.28m Indiana limestone border edgers along each diagonal arm
		var fwd3 := Vector3(dir2.x, 0.0, dir2.y).normalized()
		var arm_basis: Basis = _MathGeo.compute_up_stabilized_frame(fwd3, Vector3.UP)
		var arm_mid2: Vector2 = (arm_start + arm_end) * 0.5
		for side_s: float in [-1.0, 1.0]:
			var ep2: Vector2 = arm_mid2 + right2 * (side_s * (hw + edge_w * 0.5))
			_add_box_ex(
				st_stone,
				Vector3(ep2.x, 0.034, ep2.y),
				Vector3(edge_w, 0.020, arm_len),
				vc_stone_bot, vc_stone_top, 1.0, arm_basis, _OMIT_NEG_Y
			)

	# 2. North-South Bell Tower Vista Brick Promenade (X in [-3.5, +3.5], Z in [55, 185], Y = +0.038m)
	#    Runs directly beneath Free-Roam Spawn (0, 82) with a crystal-clear sightline straight to Bell Tower (0, 0).
	_emit_subdivided_xz_plane(st_vista_brick, -3.5, 3.5, 55.0, 185.0, _Y_MEMORIAL_VISTA, 2, 16, vc_brick, 1.0)
	# Limestone edging strips broken cleanly across the two diagonal crossings (Z in [96, 108] & [132, 144])
	var vista_spans: Array[Vector2] = [
		Vector2(55.0, 96.0),
		Vector2(108.0, 132.0),
		Vector2(144.0, 185.0),
	]
	for vs: Vector2 in vista_spans:
		var v_len: float = vs.y - vs.x
		var v_mid: float = (vs.x + vs.y) * 0.5
		for ex: float in [-3.64, 3.64]:
			_add_box_ex(
				st_stone,
				Vector3(ex, 0.035, v_mid),
				Vector3(edge_w, 0.022, v_len),
				vc_stone_bot, vc_stone_top, 1.0, Basis.IDENTITY, _OMIT_NEG_Y
			)

	# 3. Central Stone Compass Plaza at (-17.5, 120.0): 16-gon limestone disc (r=12.0m), brick ring, gold compass star
	var c_segs: int = 16
	var c_center_top := Vector3(compass_c.x, _Y_MEMORIAL_COMPASS, compass_c.y)
	for k: int in range(c_segs):
		var a0: float = TAU * float(k) / float(c_segs)
		var a1: float = TAU * float((k + 1) % c_segs) / float(c_segs)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)
		var p0 := Vector3(compass_c.x + c0 * compass_r, _Y_MEMORIAL_COMPASS, compass_c.y + s0 * compass_r)
		var p1 := Vector3(compass_c.x + c1 * compass_r, _Y_MEMORIAL_COMPASS, compass_c.y + s1 * compass_r)
		_add_tri_oriented(
			st_stone,
			c_center_top, Vector2(compass_c.x, compass_c.y), vc_stone_top,
			p0, Vector2(p0.x, p0.z), vc_stone_top,
			p1, Vector2(p1.x, p1.z), vc_stone_top,
			Vector3.UP
		)
		# Outer stone rim bevel (Y in [0.022, 0.040m])
		var b0 := Vector3(p0.x, 0.022, p0.z)
		var b1 := Vector3(p1.x, 0.022, p1.z)
		var out_n := Vector3((c0 + c1) * 0.5, 0.0, (s0 + s1) * 0.5).normalized()
		_add_quad_oriented(
			st_stone,
			b0, Vector2(float(k), 0.0), vc_stone_bot,
			b1, Vector2(float(k + 1), 0.0), vc_stone_bot,
			p1, Vector2(float(k + 1), 0.1), vc_stone_top,
			p0, Vector2(float(k), 0.1), vc_stone_top,
			out_n
		)
		# Decorative inlaid weathered-brick annulus (r in [8.4, 10.6m], Y = +0.043m)
		var ri0 := Vector3(compass_c.x + c0 * 8.4, _Y_MEMORIAL_COMPASS + 0.003, compass_c.y + s0 * 8.4)
		var ri1 := Vector3(compass_c.x + c1 * 8.4, _Y_MEMORIAL_COMPASS + 0.003, compass_c.y + s1 * 8.4)
		var ro0 := Vector3(compass_c.x + c0 * 10.6, _Y_MEMORIAL_COMPASS + 0.003, compass_c.y + s0 * 10.6)
		var ro1 := Vector3(compass_c.x + c1 * 10.6, _Y_MEMORIAL_COMPASS + 0.003, compass_c.y + s1 * 10.6)
		_add_quad_oriented(
			st_vista_brick,
			ri0, Vector2(ri0.x, ri0.z), vc_brick,
			ro0, Vector2(ro0.x, ro0.z), vc_brick,
			ro1, Vector2(ro1.x, ro1.z), vc_brick,
			ri1, Vector2(ri1.x, ri1.z), vc_brick,
			Vector3.UP
		)

	# 8-point Old-Gold bronze-brass inlaid compass rose medallion (r = 4.6m, Y = +0.046m)
	var brass_y: float = _Y_MEMORIAL_COMPASS + 0.006
	var star_center := Vector3(compass_c.x, brass_y, compass_c.y)
	for pt: int in range(8):
		var a_tip: float = TAU * float(pt) / 8.0
		var a_l: float = a_tip - TAU / 16.0
		var a_r: float = a_tip + TAU / 16.0
		var r_tip: float = 4.6 if (pt % 2) == 0 else 3.3
		var r_in: float = 1.25
		var v_tip := Vector3(compass_c.x + cos(a_tip) * r_tip, brass_y, compass_c.y + sin(a_tip) * r_tip)
		var v_l := Vector3(compass_c.x + cos(a_l) * r_in, brass_y, compass_c.y + sin(a_l) * r_in)
		var v_r := Vector3(compass_c.x + cos(a_r) * r_in, brass_y, compass_c.y + sin(a_r) * r_in)
		_add_tri_oriented(st_brass, star_center, Vector2(0.5, 0.5), vc_brass, v_l, Vector2(0.0, 0.0), vc_brass, v_tip, Vector2(0.5, 1.0), vc_brass, Vector3.UP)
		_add_tri_oriented(st_brass, star_center, Vector2(0.5, 0.5), vc_brass, v_tip, Vector2(0.5, 1.0), vc_brass, v_r, Vector2(1.0, 0.0), vc_brass, Vector3.UP)

	# 4 Low Indiana limestone rim bench-curbs at cardinal arcs (N/S/E/W, leaving all 4 diagonal approaches open)
	var cardinal_angles: Array[float] = [0.0, PI * 0.5, PI, -PI * 0.5]
	for ci: int in range(cardinal_angles.size()):
		var ang: float = cardinal_angles[ci]
		var radial := Vector3(cos(ang), 0.0, sin(ang))
		var curb_pos := Vector3(compass_c.x + radial.x * 11.4, 0.25, compass_c.y + radial.z * 11.4)
		var curb_basis: Basis = _MathGeo.compute_up_stabilized_frame(radial, Vector3.UP)
		var curb_size := Vector3(4.8, 0.46, 0.72)
		_add_box_ex(st_stone, curb_pos, curb_size, vc_stone_bot, vc_stone_top, 1.0, curb_basis, _OMIT_NEG_Y)
		_ArchPrimitives.create_static_box_collider("MemorialCompassCurbCol_%d" % ci, curb_pos, curb_size, mem_root, curb_basis)

	var diag_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_diag_brick, brick_mat, null, false)
	var diag_mi: MeshInstance3D = _ArchPrimitives.create_mesh_instance("Mall_MemorialDiagonalWalks", diag_mesh, Vector3.ZERO, mem_root)
	diag_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var vista_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_vista_brick, brick_mat, null, false)
	var vista_mi: MeshInstance3D = _ArchPrimitives.create_mesh_instance("Mall_MemorialVistaWalk", vista_mesh, Vector3.ZERO, mem_root)
	vista_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var stone_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_stone, limestone_mat, null, false)
	var stone_mi: MeshInstance3D = _ArchPrimitives.create_mesh_instance("Mall_MemorialCompassPlaza", stone_mesh, Vector3.ZERO, mem_root)
	stone_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var brass_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_brass, brass_mat, null, false)
	var brass_mi: MeshInstance3D = _ArchPrimitives.create_mesh_instance("Mall_MemorialCompassRose", brass_mesh, Vector3.ZERO, mem_root)
	brass_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	_ArchPrimitives.add_socket(mem_root, "Socket_MemorialMallCenter", Vector3(-17.5, _Y_MEMORIAL_COMPASS, 120.0))

	# Area3D trigger zone for Memorial Mall grass violation (layer INTERACT_HACK 0x80, mask 0x06)
	var zone := Area3D.new()
	zone.name = "MemorialMallGrassZone"
	zone.position = Vector3(-17.5, 2.0, 120.0)
	_PhysicsLayers.configure_interactable(zone)
	zone.monitoring = true
	zone.monitorable = true
	zone.set_meta(&"zone_id", &"memorial_mall_grass")

	var col := CollisionShape3D.new()
	col.name = "CollisionShape"
	var box := BoxShape3D.new()
	box.size = Vector3(125.0, 4.0, 130.0)
	col.shape = box
	zone.add_child(col)
	mem_root.add_child(zone)

	return mem_root


# ==============================================================================
# 7B. Campus Curbed Grass Quads (12) & Flush Brick Courtyard Plazas (5)
# ==============================================================================

static func get_campus_lawn_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for q: Dictionary in _CAMPUS_LAWN_QUADS:
		var x0: float = float(q["x0"])
		var x1: float = float(q["x1"])
		var z0: float = float(q["z0"])
		var z1: float = float(q["z1"])
		out.append(Rect2(x0, z0, x1 - x0, z1 - z0))
	return out


static func get_campus_plaza_rects() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for p: Dictionary in _CAMPUS_BRICK_PLAZAS:
		var x0: float = float(p["x0"])
		var x1: float = float(p["x1"])
		var z0: float = float(p["z0"])
		var z1: float = float(p["z1"])
		out.append(Rect2(x0, z0, x1 - x0, z1 - z0))
	return out


static func _build_campus_quads_and_plazas() -> Node3D:
	var qp_root := Node3D.new()
	qp_root.name = "CampusQuadsAndPlazas"

	var st_lawn: SurfaceTool = _ArchPrimitives.begin_surface()
	var st_curb: SurfaceTool = _ArchPrimitives.begin_surface()
	var st_plaza_brick: SurfaceTool = _ArchPrimitives.begin_surface()
	var st_plaza_trim: SurfaceTool = _ArchPrimitives.begin_surface()

	var vc_grass: Color = _ArchPrimitives.encode_vcolor(0.90, 0.14, 0.0, 0.0)
	var vc_curb_bot: Color = _ArchPrimitives.encode_vcolor(0.62, 0.34, 0.0, 0.20)
	var vc_curb_top: Color = _ArchPrimitives.encode_vcolor(0.93, 0.12, 0.0, 0.20)
	var vc_brick: Color = _ArchPrimitives.encode_vcolor(0.88, 0.18, 0.0, 0.10)
	var vc_trim: Color = _ArchPrimitives.encode_vcolor(0.92, 0.14, 0.0, 0.20)

	var curb_w: float = 0.35
	var curb_h: float = _Y_QUAD_CURB_TOP - _Y_BOX_BOTTOM
	var curb_cy: float = (_Y_QUAD_CURB_TOP + _Y_BOX_BOTTOM) * 0.5

	# 1. 12 Raised Curbed Campus Grass Quads (turf Y = +0.060m, limestone border curb Y = +0.095m)
	for q: Dictionary in _CAMPUS_LAWN_QUADS:
		var x0: float = float(q["x0"])
		var x1: float = float(q["x1"])
		var z0: float = float(q["z0"])
		var z1: float = float(q["z1"])
		var sx: int = clampi(int(ceil((x1 - x0) / 14.0)), 2, 10)
		var sz: int = clampi(int(ceil((z1 - z0) / 14.0)), 2, 10)
		_emit_subdivided_xz_plane(st_lawn, x0, x1, z0, z1, _Y_QUAD_LAWN, sx, sz, vc_grass, 0.25)

		# Perimeter Indiana limestone curbs strictly outside [x0, x1] x [z0, z1] (0.000 m^2 corner overlap)
		var span_x: float = (x1 - x0) + 2.0 * curb_w
		var span_z: float = z1 - z0
		var mid_x: float = 0.5 * (x0 + x1)
		var mid_z: float = 0.5 * (z0 + z1)
		_add_box_ex(st_curb, Vector3(mid_x, curb_cy, z0 - 0.5 * curb_w), Vector3(span_x, curb_h, curb_w), vc_curb_bot, vc_curb_top, 1.0, Basis.IDENTITY, _OMIT_NEG_Y)
		_add_box_ex(st_curb, Vector3(mid_x, curb_cy, z1 + 0.5 * curb_w), Vector3(span_x, curb_h, curb_w), vc_curb_bot, vc_curb_top, 1.0, Basis.IDENTITY, _OMIT_NEG_Y)
		_add_box_ex(st_curb, Vector3(x0 - 0.5 * curb_w, curb_cy, mid_z), Vector3(curb_w, curb_h, span_z), vc_curb_bot, vc_curb_top, 1.0, Basis.IDENTITY, _OMIT_NEG_Y | _OMIT_POS_Z | _OMIT_NEG_Z)
		_add_box_ex(st_curb, Vector3(x1 + 0.5 * curb_w, curb_cy, mid_z), Vector3(curb_w, curb_h, span_z), vc_curb_bot, vc_curb_top, 1.0, Basis.IDENTITY, _OMIT_NEG_Y | _OMIT_POS_Z | _OMIT_NEG_Z)

	# 2. 5 Flush Purdue Brick Courtyard Plazas (Y = +0.020m + flush 0.40m limestone border band Y = +0.022m)
	var trim_w: float = 0.40
	var y_trim: float = _Y_MALLS + 0.002
	for p: Dictionary in _CAMPUS_BRICK_PLAZAS:
		var x0: float = float(p["x0"])
		var x1: float = float(p["x1"])
		var z0: float = float(p["z0"])
		var z1: float = float(p["z1"])
		var sx: int = clampi(int(ceil((x1 - x0) / 14.0)), 2, 12)
		var sz: int = clampi(int(ceil((z1 - z0) / 14.0)), 2, 12)
		_emit_subdivided_xz_plane(st_plaza_brick, x0, x1, z0, z1, _Y_MALLS, sx, sz, vc_brick, 1.0)
		# Flush limestone perimeter inlay strips around each brick courtyard
		_emit_subdivided_xz_plane(st_plaza_trim, x0, x1, z0, z0 + trim_w, y_trim, sx, 1, vc_trim, 1.0)
		_emit_subdivided_xz_plane(st_plaza_trim, x0, x1, z1 - trim_w, z1, y_trim, sx, 1, vc_trim, 1.0)
		_emit_subdivided_xz_plane(st_plaza_trim, x0, x0 + trim_w, z0 + trim_w, z1 - trim_w, y_trim, 1, sz, vc_trim, 1.0)
		_emit_subdivided_xz_plane(st_plaza_trim, x1 - trim_w, x1, z0 + trim_w, z1 - trim_w, y_trim, 1, sz, vc_trim, 1.0)

	var lawn_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_lawn, _MaterialLibrary.get_grass_turf(), null, false)
	var lawn_mi: MeshInstance3D = _ArchPrimitives.create_mesh_instance("CampusLawnQuads_Mesh", lawn_mesh, Vector3.ZERO, qp_root)
	lawn_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var curb_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_curb, _MaterialLibrary.get_indiana_limestone(&"trim"), null, false)
	var curb_mi: MeshInstance3D = _ArchPrimitives.create_mesh_instance("CampusLawnCurbs_Mesh", curb_mesh, Vector3.ZERO, qp_root)
	curb_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var plaza_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_plaza_brick, _MaterialLibrary.get_purdue_brick(&"weathered"), null, false)
	var plaza_mi: MeshInstance3D = _ArchPrimitives.create_mesh_instance("CampusBrickPlazas_Mesh", plaza_mesh, Vector3.ZERO, qp_root)
	plaza_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var ptrim_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_plaza_trim, _MaterialLibrary.get_indiana_limestone(&"trim"), null, false)
	var ptrim_mi: MeshInstance3D = _ArchPrimitives.create_mesh_instance("CampusBrickPlazaTrim_Mesh", ptrim_mesh, Vector3.ZERO, qp_root)
	ptrim_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	return qp_root


# ==============================================================================
# 8. L5 — Segmented Raised Sidewalks (2.75m, Y=+0.12m) & Limestone Curbs (0.25m, Y=+0.14m)
# ==============================================================================

static func _build_sidewalks_and_curbs(parent_root: Node3D) -> void:
	var sidewalks_root := Node3D.new()
	sidewalks_root.name = "Sidewalks"
	parent_root.add_child(sidewalks_root)

	var curbs_root := Node3D.new()
	curbs_root.name = "Curbs"
	parent_root.add_child(curbs_root)

	var st_sw: SurfaceTool = _ArchPrimitives.begin_surface()
	var st_curb: SurfaceTool = _ArchPrimitives.begin_surface()
	var sw_bot: Color = _ArchPrimitives.encode_vcolor(0.72, 0.26, 0.0, 0.0)
	var sw_top: Color = _ArchPrimitives.encode_vcolor(0.95, 0.10, 0.0, 0.0)
	var curb_bot: Color = _ArchPrimitives.encode_vcolor(0.60, 0.36, 0.0, 0.2)
	var curb_top: Color = _ArchPrimitives.encode_vcolor(0.92, 0.14, 0.0, 0.2)

	var sw_h: float = _Y_SIDEWALK_TOP - _Y_BOX_BOTTOM
	var sw_cy: float = (_Y_SIDEWALK_TOP + _Y_BOX_BOTTOM) * 0.5
	var curb_h: float = _Y_CURB_TOP - _Y_BOX_BOTTOM
	var curb_cy: float = (_Y_CURB_TOP + _Y_BOX_BOTTOM) * 0.5
	var seg_idx: int = 0

	# --- Axis-Aligned Sidewalk + Adjacent Curb Definitions ---
	# Each entry defines an X-run (axis="x") or Z-run (axis="z") with exact intervals clearing
	# all intersections and all 7 landmark footprints (Hovde, WALC, Lawson, Knoy, Birck, Armory,
	# State St W Checkpoint, Wabash Barricade).
	var aa_runs: Array[Dictionary] = [
		# 1. State Street (Z=+285, road Z in [276,294]): breaks at Checkpoint [-334,-306], Univ [-195,-175], Grant [255.5,274.5], Wabash [356,374]
		{
			"tag": "StateN", "axis": "x", "curb_min": 275.75, "curb_max": 276.00, "sw_min": 273.00, "sw_max": 275.75,
			"sw_omit": _OMIT_POS_Z,
			"spans": [Vector2(-390.0, -334.0), Vector2(-306.0, -195.0), Vector2(-175.0, 255.5), Vector2(274.5, 356.0), Vector2(374.0, 390.0)],
		},
		{
			"tag": "StateS", "axis": "x", "curb_min": 294.00, "curb_max": 294.25, "sw_min": 294.25, "sw_max": 297.00,
			"sw_omit": _OMIT_NEG_Z,
			"spans": [Vector2(-390.0, -334.0), Vector2(-306.0, -195.0), Vector2(-175.0, 255.5), Vector2(274.5, 356.0), Vector2(374.0, 390.0)],
		},
		# 2. Stadium Ave (Z=-340, road Z in [-348,-332]): breaks at NW Ave [+160,+199] and Univ [-195,-175] on South
		{
			"tag": "StadiumN", "axis": "x", "curb_min": -348.25, "curb_max": -348.00, "sw_min": -351.00, "sw_max": -348.25,
			"sw_omit": _OMIT_POS_Z,
			"spans": [Vector2(-390.0, 160.0), Vector2(199.0, 340.0)],
		},
		{
			"tag": "StadiumS", "axis": "x", "curb_min": -332.00, "curb_max": -331.75, "sw_min": -331.75, "sw_max": -329.00,
			"sw_omit": _OMIT_NEG_Z,
			"spans": [Vector2(-390.0, -195.0), Vector2(-175.0, 160.0), Vector2(199.0, 340.0)],
		},
		# 3. N. University Street (X=-185, road X in [-192,-178]): breaks at Armory [-308,-262] and Third St [-33.5,-16.5] on West
		{
			"tag": "UnivW", "axis": "z", "curb_min": -192.25, "curb_max": -192.00, "sw_min": -195.00, "sw_max": -192.25,
			"sw_omit": _OMIT_POS_X,
			"spans": [Vector2(-329.0, -308.0), Vector2(-262.0, -33.5), Vector2(-16.5, 273.0)],
		},
		{
			"tag": "UnivE", "axis": "z", "curb_min": -178.00, "curb_max": -177.75, "sw_min": -177.75, "sw_max": -175.00,
			"sw_omit": _OMIT_NEG_X,
			"spans": [Vector2(-329.0, -308.0), Vector2(-262.0, 273.0)],
		},
		# 4. N. Grant Street (X=+265, road X in [258.5,271.5]): breaks at Knoy/NW Ave (W:[-180,-104], E:[-138,-64]) & State St [273,297]
		{
			"tag": "GrantW", "axis": "z", "curb_min": 258.25, "curb_max": 258.50, "sw_min": 255.50, "sw_max": 258.25,
			"sw_omit": _OMIT_POS_X,
			"spans": [Vector2(-260.0, -180.0), Vector2(-104.0, 273.0), Vector2(297.0, 380.0)],
		},
		{
			"tag": "GrantE", "axis": "z", "curb_min": 271.50, "curb_max": 271.75, "sw_min": 271.75, "sw_max": 274.50,
			"sw_omit": _OMIT_NEG_X,
			"spans": [Vector2(-260.0, -138.0), Vector2(-64.0, 273.0), Vector2(297.0, 380.0)],
		},
		# 5. Mitch Daniels Blvd (Z=+355, road Z in [349,361]): North break at Birck Nanotech [-312,-238]
		{
			"tag": "MitchN", "axis": "x", "curb_min": 348.75, "curb_max": 349.00, "sw_min": 346.00, "sw_max": 348.75,
			"sw_omit": _OMIT_POS_Z,
			"spans": [Vector2(-380.0, -312.0), Vector2(-238.0, 120.0)],
		},
		{
			"tag": "MitchS", "axis": "x", "curb_min": 361.00, "curb_max": 361.25, "sw_min": 361.25, "sw_max": 364.00,
			"sw_omit": _OMIT_NEG_Z,
			"spans": [Vector2(-380.0, 120.0)],
		},
		# 6. Third Street (Z=-25, road Z in [-30.5,-19.5]): breaks at Lawson CS [-278,-217], stops flush at Univ West -195
		{
			"tag": "ThirdN", "axis": "x", "curb_min": -30.75, "curb_max": -30.50, "sw_min": -33.50, "sw_max": -30.75,
			"sw_omit": _OMIT_POS_Z,
			"spans": [Vector2(-360.0, -278.0), Vector2(-217.0, -195.0)],
		},
		{
			"tag": "ThirdS", "axis": "x", "curb_min": -19.50, "curb_max": -19.25, "sw_min": -19.25, "sw_max": -16.50,
			"sw_omit": _OMIT_NEG_Z,
			"spans": [Vector2(-360.0, -278.0), Vector2(-217.0, -195.0)],
		},
	]

	for run: Dictionary in aa_runs:
		var tag: String = String(run["tag"])
		var is_x: bool = String(run["axis"]) == "x"
		var c_min: float = float(run["curb_min"])
		var c_max: float = float(run["curb_max"])
		var s_min: float = float(run["sw_min"])
		var s_max: float = float(run["sw_max"])
		var sw_omit: int = int(run["sw_omit"])
		var spans: Array = run["spans"] as Array

		for sp_var: Variant in spans:
			var sp: Vector2 = sp_var as Vector2
			var a0: float = sp.x
			var a1: float = sp.y
			var alen: float = a1 - a0
			if alen <= 0.1:
				continue

			var c_center: Vector3
			var c_size: Vector3
			var s_center: Vector3
			var s_size: Vector3
			if is_x:
				c_center = Vector3((a0 + a1) * 0.5, curb_cy, (c_min + c_max) * 0.5)
				c_size = Vector3(alen, curb_h, c_max - c_min)
				s_center = Vector3((a0 + a1) * 0.5, sw_cy, (s_min + s_max) * 0.5)
				s_size = Vector3(alen, sw_h, s_max - s_min)
			else:
				c_center = Vector3((c_min + c_max) * 0.5, curb_cy, (a0 + a1) * 0.5)
				c_size = Vector3(c_max - c_min, curb_h, alen)
				s_center = Vector3((s_min + s_max) * 0.5, sw_cy, (a0 + a1) * 0.5)
				s_size = Vector3(s_max - s_min, sw_h, alen)

			_add_box_ex(st_curb, c_center, c_size, curb_bot, curb_top, 1.0, Basis.IDENTITY, _OMIT_NEG_Y)
			_ArchPrimitives.create_static_box_collider("Curb_%s_%02d" % [tag, seg_idx], c_center, c_size, curbs_root)

			_add_box_ex(st_sw, s_center, s_size, sw_bot, sw_top, 1.0, Basis.IDENTITY, sw_omit | _OMIT_NEG_Y)
			_ArchPrimitives.create_static_box_collider("Sidewalk_%s_%02d" % [tag, seg_idx], s_center, s_size, sidewalks_root)
			seg_idx += 1

	# --- 7. Diagonal Northwestern Ave Sidewalks & Curbs (orthonormal road Basis, det = +1) ---
	# Gaps at Stadium Ave s in [36, 72] and Knoy Garage / Grant St s in [200, 344].
	var nw_p0 := Vector3(160.0, 0.0, -390.0)
	var nw_p1 := Vector3(360.0, 0.0, 120.0)
	var nw_delta: Vector3 = nw_p1 - nw_p0
	var nw_len: float = nw_delta.length()
	var nw_fwd: Vector3 = nw_delta / nw_len
	var nw_basis: Basis = _MathGeo.compute_up_stabilized_frame(nw_fwd, Vector3.UP)
	# nw_basis.x = right = (-0.9310, 0, +0.3651), nw_basis.y = +Y, -nw_basis.z = nw_fwd
	var nw_right: Vector3 = nw_basis.x
	var nw_spans: Array[Vector2] = [
		Vector2(0.0, 36.0),
		Vector2(72.0, 200.0),
		Vector2(344.0, nw_len),
	]

	for side_i: int in range(2):
		var side_sign: float = 1.0 if side_i == 0 else -1.0  # +1 = SW (+right), -1 = NE (-right)
		var side_tag: String = "NWSW" if side_i == 0 else "NWNE"
		var sw_omit_nw: int = (_OMIT_NEG_X if side_i == 0 else _OMIT_POS_X) | _OMIT_NEG_Y
		for sp_nw: Vector2 in nw_spans:
			var s_mid: float = (sp_nw.x + sp_nw.y) * 0.5
			var s_len: float = sp_nw.y - sp_nw.x
			var base_pt: Vector3 = nw_p0 + nw_fwd * s_mid

			# Continuous span colliders (no Jolt micro-seams)
			var c_col_pos: Vector3 = base_pt + nw_right * (side_sign * 8.125) + Vector3(0.0, curb_cy, 0.0)
			var c_col_sz := Vector3(0.25, curb_h, s_len)
			_ArchPrimitives.create_static_box_collider("Curb_%s_%02d" % [side_tag, seg_idx], c_col_pos, c_col_sz, curbs_root, nw_basis)

			var s_col_pos: Vector3 = base_pt + nw_right * (side_sign * 9.625) + Vector3(0.0, sw_cy, 0.0)
			var s_col_sz := Vector3(2.75, sw_h, s_len)
			_ArchPrimitives.create_static_box_collider("Sidewalk_%s_%02d" % [side_tag, seg_idx], s_col_pos, s_col_sz, sidewalks_root, nw_basis)

			# Visual sidewalk: single continuous span per gap-free interval (4mm expansion seam from limestone curb)
			var s_vpos: Vector3 = base_pt + nw_right * (side_sign * 9.627) + Vector3(0.0, sw_cy, 0.0)
			_add_box_ex(st_sw, s_vpos, Vector3(2.746, sw_h, s_len), sw_bot, sw_top, 1.0, nw_basis, sw_omit_nw)

			# Subdivide narrow 0.25m diagonal curb pours into <= 12m seamless blocks (omitting interior abutting
			# end-caps) to keep clean triangle aspect ratios in float32 and exact 0.0000 m^2 overlap.
			var sub_blocks: int = maxi(1, int(ceil(s_len / 12.0)))
			var sub_step: float = s_len / float(sub_blocks)
			for bi: int in range(sub_blocks):
				var b0: float = sp_nw.x + float(bi) * sub_step
				var b1: float = sp_nw.y if bi == sub_blocks - 1 else (sp_nw.x + float(bi + 1) * sub_step)
				var blen: float = b1 - b0
				if blen <= 0.05:
					continue
				# nw_basis.z = -nw_fwd, so local +Z abuts (bi - 1) and local -Z abuts (bi + 1).
				var end_omit: int = _OMIT_NONE
				if bi > 0:
					end_omit |= _OMIT_POS_Z
				if bi < sub_blocks - 1:
					end_omit |= _OMIT_NEG_Z
				var bpt: Vector3 = nw_p0 + nw_fwd * ((b0 + b1) * 0.5)
				# Curb: w in [8.000, 8.250] * side_sign
				var c_vpos: Vector3 = bpt + nw_right * (side_sign * 8.125) + Vector3(0.0, curb_cy, 0.0)
				_add_box_ex(st_curb, c_vpos, Vector3(0.25, curb_h, blen), curb_bot, curb_top, 1.0, nw_basis, _OMIT_NEG_Y | end_omit)
			seg_idx += 1

	var sw_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_sw, _MaterialLibrary.get_sidewalk_concrete(), null, false)
	_ArchPrimitives.create_mesh_instance("Sidewalks_Mesh", sw_mesh, Vector3.ZERO, sidewalks_root)

	var curb_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_curb, _MaterialLibrary.get_indiana_limestone(&"trim"), null, false)
	_ArchPrimitives.create_mesh_instance("Curbs_Mesh", curb_mesh, Vector3.ZERO, curbs_root)


# ==============================================================================
# 9. L6 — +-400m Campus Perimeter Quarantine Barriers & 8m WORLD_STATIC Walls
# ==============================================================================

static func _build_perimeter_boundaries() -> Node3D:
	var perim_root := Node3D.new()
	perim_root.name = "PerimeterBoundaries"

	var st_wall: SurfaceTool = _ArchPrimitives.begin_surface()
	var st_chev: SurfaceTool = _ArchPrimitives.begin_surface()
	var w_bot: Color = _ArchPrimitives.encode_vcolor(0.58, 0.35, 0.0, 0.0)
	var w_top: Color = _ArchPrimitives.encode_vcolor(0.88, 0.14, 0.0, 0.0)
	var c_em: Color = _ArchPrimitives.encode_vcolor(1.0, 0.0, 0.0, 0.0)

	var wall_t: float = 0.80
	var wall_h: float = _Y_WALL_TOP - _Y_BOX_BOTTOM
	var wall_cy: float = (_Y_WALL_TOP + _Y_BOX_BOTTOM) * 0.5
	var inner_lim: float = CAMPUS_HALF_EXTENT - wall_t  # 399.2m

	# North & South walls span full X in [-400, +400]
	_add_box_ex(
		st_wall,
		Vector3(0.0, wall_cy, -CAMPUS_HALF_EXTENT + wall_t * 0.5),
		Vector3(CAMPUS_HALF_EXTENT * 2.0, wall_h, wall_t),
		w_bot, w_top, 0.5, Basis.IDENTITY, _OMIT_NONE
	)
	_add_box_ex(
		st_wall,
		Vector3(0.0, wall_cy, CAMPUS_HALF_EXTENT - wall_t * 0.5),
		Vector3(CAMPUS_HALF_EXTENT * 2.0, wall_h, wall_t),
		w_bot, w_top, 0.5, Basis.IDENTITY, _OMIT_NONE
	)
	# East & West walls trim cleanly at Z = +-399.2 (omit abutting +-Z corner caps -> 0.0000 m^2 overlap)
	_add_box_ex(
		st_wall,
		Vector3(CAMPUS_HALF_EXTENT - wall_t * 0.5, wall_cy, 0.0),
		Vector3(wall_t, wall_h, inner_lim * 2.0),
		w_bot, w_top, 0.5, Basis.IDENTITY, _OMIT_POS_Z | _OMIT_NEG_Z
	)
	_add_box_ex(
		st_wall,
		Vector3(-CAMPUS_HALF_EXTENT + wall_t * 0.5, wall_cy, 0.0),
		Vector3(wall_t, wall_h, inner_lim * 2.0),
		w_bot, w_top, 0.5, Basis.IDENTITY, _OMIT_POS_Z | _OMIT_NEG_Z
	)

	# Glowing amber quarantine chevron strips mounted 0.04m proud on inner faces (back face omitted -> 0 coplanar overlap)
	var chev_t: float = 0.04
	var chev_h: float = 0.20
	var chev_cy: float = 1.20
	var chev_span: float = (inner_lim - 0.10) * 2.0
	_add_box_ex(st_chev, Vector3(0.0, chev_cy, -inner_lim + chev_t * 0.5), Vector3(chev_span, chev_h, chev_t), c_em, c_em, 1.0, Basis.IDENTITY, _OMIT_NEG_Z)
	_add_box_ex(st_chev, Vector3(0.0, chev_cy, inner_lim - chev_t * 0.5), Vector3(chev_span, chev_h, chev_t), c_em, c_em, 1.0, Basis.IDENTITY, _OMIT_POS_Z)
	_add_box_ex(st_chev, Vector3(inner_lim - chev_t * 0.5, chev_cy, 0.0), Vector3(chev_t, chev_h, chev_span), c_em, c_em, 1.0, Basis.IDENTITY, _OMIT_POS_X)
	_add_box_ex(st_chev, Vector3(-inner_lim + chev_t * 0.5, chev_cy, 0.0), Vector3(chev_t, chev_h, chev_span), c_em, c_em, 1.0, Basis.IDENTITY, _OMIT_NEG_X)

	var wall_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_wall, _MaterialLibrary.get_sidewalk_concrete(), null, false)
	_ArchPrimitives.create_mesh_instance("PerimeterWalls_Mesh", wall_mesh, Vector3.ZERO, perim_root)

	var chev_mesh: ArrayMesh = _ArchPrimitives.commit_surface(
		st_chev,
		_MaterialLibrary.get_emissive_accent(Color(0.58, 0.42, 0.16, 1.0), 0.45),
		null,
		false
	)
	var chev_mi: MeshInstance3D = _ArchPrimitives.create_mesh_instance("PerimeterChevron_Mesh", chev_mesh, Vector3.ZERO, perim_root)
	# Spans 800x800m perimeter with AABB center at (0,0); disable visibility_range_end so walls never pop invisible at edge.
	chev_mi.visibility_range_end = 0.0
	chev_mi.visibility_range_end_margin = 0.0

	# 4 WORLD_STATIC (0x01 / 0x00) containment walls flush with +-399.20m concrete barrier inner faces (corners overlapped to +-401.0m, Y in [0, 8m])
	_ArchPrimitives.create_static_box_collider("PerimeterBoundary_East", Vector3(400.1, 4.0, 0.0), Vector3(1.8, 8.0, 802.0), perim_root)
	_ArchPrimitives.create_static_box_collider("PerimeterBoundary_West", Vector3(-400.1, 4.0, 0.0), Vector3(1.8, 8.0, 802.0), perim_root)
	_ArchPrimitives.create_static_box_collider("PerimeterBoundary_South", Vector3(0.0, 4.0, 400.1), Vector3(802.0, 8.0, 1.8), perim_root)
	_ArchPrimitives.create_static_box_collider("PerimeterBoundary_North", Vector3(0.0, 4.0, -400.1), Vector3(802.0, 8.0, 1.8), perim_root)

	return perim_root


# ==============================================================================
# 10. Canonical 16 Blue-Light Emergency Callbox Sockets
# ==============================================================================

static func _build_callbox_sockets() -> Node3D:
	var sockets_root := Node3D.new()
	sockets_root.name = "CallboxSockets"
	for i: int in range(CALLBOX_POSITIONS.size()):
		_ArchPrimitives.add_socket(sockets_root, "Socket_Callbox_%02d" % i, CALLBOX_POSITIONS[i])
	return sockets_root


# ==============================================================================
# 11. -12.0m Steam Tunnel Builders: Junction 4B, 17 Chambers, 19 Corridors, 6 Shafts
# ==============================================================================

static func _build_junction_4b_safehouse(
	spec: Dictionary,
	brick_mat: Material,
	metal_mat: Material,
	amber_mat: Material
) -> Node3D:
	var j4b := Node3D.new()
	j4b.name = "Junction4B_Safehouse"
	j4b.position = JUNCTION_4B_POS  # Exact (0.0, -12.0, +185.0)

	var size: Vector3 = spec["size"] as Vector3  # 14 x 4.5 x 14
	var portals: Array = spec["portals"] as Array  # ["N", "E", "W"]

	var st_brick: SurfaceTool = _ArchPrimitives.begin_surface()
	_emit_chamber_geometry_and_colliders(
		st_brick,
		Vector3.ZERO,
		size,
		portals,
		false,
		j4b,
		Vector3.ZERO
	)
	var brick_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_brick, brick_mat, null, false)
	_ArchPrimitives.create_mesh_instance("Junction4B_BrickMesh", brick_mesh, Vector3.ZERO, j4b)

	# Structural dark-metal ceiling I-beams & overhead wall steam pipes (inset >= 40mm from walls/ceiling -> 0 overlap)
	var st_metal: SurfaceTool = _ArchPrimitives.begin_surface()
	var m_bot: Color = _ArchPrimitives.encode_vcolor(0.68, 0.28, 0.0, 0.3)
	var m_top: Color = _ArchPrimitives.encode_vcolor(0.90, 0.14, 0.0, 0.3)
	var beam_z_list: Array[float] = [-4.6, -2.6, 2.6, 4.6]
	for bz: float in beam_z_list:
		_add_box_ex(
			st_metal,
			Vector3(0.0, 4.34, bz),
			Vector3(13.92, 0.22, 0.24),
			m_bot, m_top, 1.0, Basis.IDENTITY, _OMIT_NONE
		)
	# Overhead side wall steam pipes along South (+Z) and upper North/East/West coves (clear of 3.4m portals)
	_add_box_ex(st_metal, Vector3(0.0, 3.92, 6.62), Vector3(13.2, 0.20, 0.20), m_bot, m_top, 1.0, Basis.IDENTITY, _OMIT_NONE)
	_add_box_ex(st_metal, Vector3(0.0, 3.92, -6.62), Vector3(13.2, 0.20, 0.20), m_bot, m_top, 1.0, Basis.IDENTITY, _OMIT_NONE)
	_add_box_ex(st_metal, Vector3(-6.62, 3.92, 0.0), Vector3(0.20, 0.20, 12.6), m_bot, m_top, 1.0, Basis.IDENTITY, _OMIT_NONE)
	_add_box_ex(st_metal, Vector3(6.62, 3.92, 0.0), Vector3(0.20, 0.20, 12.6), m_bot, m_top, 1.0, Basis.IDENTITY, _OMIT_NONE)
	var metal_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_metal, metal_mat, null, false)
	_ArchPrimitives.create_mesh_instance("Junction4B_SteelWork", metal_mesh, Vector3.ZERO, j4b)

	# Warm amber overhead emissive conduit strips (100mm below ceiling, clear of steel beams)
	var st_amber: SurfaceTool = _ArchPrimitives.begin_surface()
	var c_em: Color = _ArchPrimitives.encode_vcolor(1.0, 0.0, 0.0, 0.0)
	_add_box_ex(st_amber, Vector3(-3.8, 4.14, 0.0), Vector3(0.14, 0.08, 11.4), c_em, c_em, 1.0, Basis.IDENTITY, _OMIT_NONE)
	_add_box_ex(st_amber, Vector3(3.8, 4.14, 0.0), Vector3(0.14, 0.08, 11.4), c_em, c_em, 1.0, Basis.IDENTITY, _OMIT_NONE)
	var amber_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_amber, amber_mat, null, false)
	_ArchPrimitives.create_mesh_instance("Junction4B_ConduitLights", amber_mesh, Vector3.ZERO, j4b)

	# Two non-shadow warm OmniLight3D fixtures
	for lx_idx: int in range(2):
		var light := OmniLight3D.new()
		light.name = "Junction4B_Light_%d" % lx_idx
		light.position = Vector3(-3.6 if lx_idx == 0 else 3.6, 3.75, 0.0)
		light.light_color = Color(1.0, 0.76, 0.42, 1.0)
		light.light_energy = 2.6
		light.omni_range = 16.0
		light.omni_attenuation = 1.3
		light.shadow_enabled = false
		j4b.add_child(light)

	# Four mandatory Safehouse sockets in local space
	_ArchPrimitives.add_socket(j4b, "Socket_Junction4B_M03Corona", Vector3(0.0, 0.0, 0.0))
	_ArchPrimitives.add_socket(j4b, "Socket_Junction4B_Terminal", Vector3(-4.8, 0.0, 4.5))
	_ArchPrimitives.add_socket(j4b, "Socket_Junction4B_Bench", Vector3(4.8, 0.0, 4.5))
	_ArchPrimitives.add_socket(j4b, "Socket_Junction4B_Recharge", Vector3(0.0, 0.0, 5.4))

	return j4b


static func _emit_chamber_geometry_and_colliders(
	st_brick: SurfaceTool,
	geom_origin: Vector3,
	size: Vector3,
	portals: Array,
	has_shaft: bool,
	collider_parent: Node3D,
	col_origin: Vector3
) -> void:
	var hw: float = size.x * 0.5
	var hh: float = size.y
	var hd: float = size.z * 0.5
	var wall_t: float = 0.50

	var vc_floor: Color = _ArchPrimitives.encode_vcolor(0.58, 0.40, 0.0, 0.0)
	var vc_wall_bot: Color = _ArchPrimitives.encode_vcolor(0.62, 0.38, 0.0, 0.05)
	var vc_wall_top: Color = _ArchPrimitives.encode_vcolor(0.84, 0.24, 0.0, 0.05)
	var vc_ceil: Color = _ArchPrimitives.encode_vcolor(0.80, 0.28, 0.0, 0.1)

	# 1. Floor (inward +Y at geom_origin.y) + 1.0m thick floor box collider (top at col_origin.y)
	_emit_subdivided_xz_plane(
		st_brick,
		geom_origin.x - hw, geom_origin.x + hw,
		geom_origin.z - hd, geom_origin.z + hd,
		geom_origin.y,
		2, 2, vc_floor, 1.0
	)
	_ArchPrimitives.create_static_box_collider(
		"Floor_Col",
		col_origin + Vector3(0.0, -0.5, 0.0),
		Vector3(size.x + wall_t * 2.0, 1.0, size.z + wall_t * 2.0),
		collider_parent
	)

	# 2. Ceiling (inward -Y at geom_origin.y + hh): solid or 4 strictly disjoint strips framing 2.4x2.4m shaft opening
	var ceil_y_g: float = geom_origin.y + hh
	var ceil_y_c: float = col_origin.y + hh + wall_t * 0.5
	if not has_shaft:
		_add_quad_oriented(
			st_brick,
			Vector3(geom_origin.x - hw, ceil_y_g, geom_origin.z - hd), Vector2(0.0, 0.0), vc_ceil,
			Vector3(geom_origin.x + hw, ceil_y_g, geom_origin.z - hd), Vector2(size.x, 0.0), vc_ceil,
			Vector3(geom_origin.x + hw, ceil_y_g, geom_origin.z + hd), Vector2(size.x, size.z), vc_ceil,
			Vector3(geom_origin.x - hw, ceil_y_g, geom_origin.z + hd), Vector2(0.0, size.z), vc_ceil,
			Vector3.DOWN
		)
		_ArchPrimitives.create_static_box_collider(
			"Ceiling_Col",
			Vector3(col_origin.x, ceil_y_c, col_origin.z),
			Vector3(size.x + wall_t * 2.0, wall_t, size.z + wall_t * 2.0),
			collider_parent
		)
	else:
		var sh: float = _SHAFT_HALF  # 1.2m
		# 4 disjoint strips around [-sh, +sh]^2: North, South, West, East
		var strips: Array[Array] = [
			["CeilN", -hw, hw, -hd, -sh],
			["CeilS", -hw, hw, sh, hd],
			["CeilW", -hw, -sh, -sh, sh],
			["CeilE", sh, hw, -sh, sh],
		]
		for s_arr: Array in strips:
			var s_tag: String = String(s_arr[0])
			var sx0: float = float(s_arr[1])
			var sx1: float = float(s_arr[2])
			var sz0: float = float(s_arr[3])
			var sz1: float = float(s_arr[4])
			_add_quad_oriented(
				st_brick,
				Vector3(geom_origin.x + sx0, ceil_y_g, geom_origin.z + sz0), Vector2(sx0 + hw, sz0 + hd), vc_ceil,
				Vector3(geom_origin.x + sx1, ceil_y_g, geom_origin.z + sz0), Vector2(sx1 + hw, sz0 + hd), vc_ceil,
				Vector3(geom_origin.x + sx1, ceil_y_g, geom_origin.z + sz1), Vector2(sx1 + hw, sz1 + hd), vc_ceil,
				Vector3(geom_origin.x + sx0, ceil_y_g, geom_origin.z + sz1), Vector2(sx0 + hw, sz1 + hd), vc_ceil,
				Vector3.DOWN
			)
			_ArchPrimitives.create_static_box_collider(
				s_tag + "_Col",
				Vector3(col_origin.x + (sx0 + sx1) * 0.5, ceil_y_c, col_origin.z + (sz0 + sz1) * 0.5),
				Vector3(sx1 - sx0, wall_t, sz1 - sz0),
				collider_parent
			)

	# 3. Four Walls: N (-Z, inward +Z), S (+Z, inward -Z), E (+X, inward -X), W (-X, inward +X)
	var wall_defs: Array[Dictionary] = [
		{"dir": "N", "u_axis": Vector3.RIGHT, "n_in": Vector3.BACK, "span": size.x, "offset_vec": Vector3(0.0, 0.0, -hd)},
		{"dir": "S", "u_axis": Vector3.LEFT, "n_in": Vector3.FORWARD, "span": size.x, "offset_vec": Vector3(0.0, 0.0, hd)},
		{"dir": "E", "u_axis": Vector3.BACK, "n_in": Vector3.LEFT, "span": size.z, "offset_vec": Vector3(hw, 0.0, 0.0)},
		{"dir": "W", "u_axis": Vector3.FORWARD, "n_in": Vector3.RIGHT, "span": size.z, "offset_vec": Vector3(-hw, 0.0, 0.0)},
	]

	for wd: Dictionary in wall_defs:
		var dcode: String = String(wd["dir"])
		var u_ax: Vector3 = wd["u_axis"] as Vector3
		var n_in: Vector3 = wd["n_in"] as Vector3
		var w_span: float = float(wd["span"])
		var w_half: float = w_span * 0.5
		var off_v: Vector3 = wd["offset_vec"] as Vector3
		var face_base_g: Vector3 = geom_origin + off_v
		var face_base_c: Vector3 = col_origin + off_v - n_in * (wall_t * 0.5)
		var is_open: bool = portals.has(dcode)

		if not is_open:
			_emit_wall_quad(st_brick, face_base_g, u_ax, n_in, -w_half, w_half, 0.0, hh, vc_wall_bot, vc_wall_top)
			_add_wall_box_collider(collider_parent, "Wall_%s_Col" % dcode, face_base_c, u_ax, -w_half - wall_t, w_half + wall_t, 0.0, hh, wall_t)
		else:
			var phw: float = _TUNNEL_CORRIDOR_WIDTH * 0.5  # 1.8m
			var ph: float = _TUNNEL_PORTAL_HEIGHT          # 3.4m
			# Left jamb [-w_half, -1.8] x [0, hh]
			if w_half > phw + 0.01:
				_emit_wall_quad(st_brick, face_base_g, u_ax, n_in, -w_half, -phw, 0.0, hh, vc_wall_bot, vc_wall_top)
				_add_wall_box_collider(collider_parent, "Wall_%s_JambL_Col" % dcode, face_base_c, u_ax, -w_half - wall_t, -phw, 0.0, hh, wall_t)
				# Right jamb [+1.8, +w_half] x [0, hh]
				_emit_wall_quad(st_brick, face_base_g, u_ax, n_in, phw, w_half, 0.0, hh, vc_wall_bot, vc_wall_top)
				_add_wall_box_collider(collider_parent, "Wall_%s_JambR_Col" % dcode, face_base_c, u_ax, phw, w_half + wall_t, 0.0, hh, wall_t)
			# Top transom [-1.8, +1.8] x [3.4, hh]
			if hh > ph + 0.01:
				var vc_trans_bot: Color = vc_wall_bot.lerp(vc_wall_top, clampf(ph / hh, 0.0, 1.0))
				_emit_wall_quad(st_brick, face_base_g, u_ax, n_in, -phw, phw, ph, hh, vc_trans_bot, vc_wall_top)
				_add_wall_box_collider(collider_parent, "Wall_%s_Transom_Col" % dcode, face_base_c, u_ax, -phw, phw, ph, hh, wall_t)

			# Watertight elliptical arch-spandrel fills bridging curved 10-seg vault to (+-1.8, 3.4) corners
			_emit_portal_arch_spandrels(st_brick, face_base_g, u_ax, n_in, hh, vc_wall_bot, vc_wall_top)


static func _emit_portal_arch_spandrels(
	st: SurfaceTool,
	face_base: Vector3,
	u_ax: Vector3,
	n_in: Vector3,
	wall_h_total: float,
	vc_bot: Color,
	vc_top: Color
) -> void:
	var phw: float = _TUNNEL_CORRIDOR_WIDTH * 0.5  # 1.8m
	var wh: float = _TUNNEL_WALL_HEIGHT            # 2.0m
	var ar: float = _TUNNEL_ARCH_RISE              # 1.4m
	var ph: float = wh + ar                        # 3.4m
	var segs: int = _TUNNEL_ARCH_SEGMENTS          # 10 (even -> exact apex at i = 5)
	var half_segs: int = 5

	var arch_u := PackedFloat32Array()
	var arch_y := PackedFloat32Array()
	arch_u.resize(segs + 1)
	arch_y.resize(segs + 1)
	for i: int in range(segs + 1):
		var th: float = PI * float(i) / float(segs)
		var au: float = phw * cos(th)
		var ay: float = wh + ar * sin(th)
		if i == 0:
			au = phw
			ay = wh
		elif i == half_segs:
			au = 0.0
			ay = ph
		elif i == segs:
			au = -phw
			ay = wh
		arch_u[i] = au
		arch_y[i] = ay

	var c_corner: Color = vc_bot.lerp(vc_top, clampf(ph / wall_h_total, 0.0, 1.0))

	# Right spandrel: fan from (+phw, ph) to arch_i (i = 0..4)
	var cr_pos: Vector3 = face_base + u_ax * phw + Vector3(0.0, ph, 0.0)
	var cr_uv := Vector2(phw, ph)
	for i: int in range(half_segs):
		var p0: Vector3 = face_base + u_ax * arch_u[i] + Vector3(0.0, arch_y[i], 0.0)
		var p1: Vector3 = face_base + u_ax * arch_u[i + 1] + Vector3(0.0, arch_y[i + 1], 0.0)
		var c0: Color = vc_bot.lerp(vc_top, clampf(arch_y[i] / wall_h_total, 0.0, 1.0))
		var c1: Color = vc_bot.lerp(vc_top, clampf(arch_y[i + 1] / wall_h_total, 0.0, 1.0))
		_add_tri_oriented(st, cr_pos, cr_uv, c_corner, p0, Vector2(arch_u[i], arch_y[i]), c0, p1, Vector2(arch_u[i + 1], arch_y[i + 1]), c1, n_in)

	# Left spandrel: fan from (-phw, ph) to arch_i (i = 5..9)
	var cl_pos: Vector3 = face_base - u_ax * phw + Vector3(0.0, ph, 0.0)
	var cl_uv := Vector2(-phw, ph)
	for i: int in range(half_segs, segs):
		var p0: Vector3 = face_base + u_ax * arch_u[i] + Vector3(0.0, arch_y[i], 0.0)
		var p1: Vector3 = face_base + u_ax * arch_u[i + 1] + Vector3(0.0, arch_y[i + 1], 0.0)
		var c0: Color = vc_bot.lerp(vc_top, clampf(arch_y[i] / wall_h_total, 0.0, 1.0))
		var c1: Color = vc_bot.lerp(vc_top, clampf(arch_y[i + 1] / wall_h_total, 0.0, 1.0))
		_add_tri_oriented(st, cl_pos, cl_uv, c_corner, p0, Vector2(arch_u[i], arch_y[i]), c0, p1, Vector2(arch_u[i + 1], arch_y[i + 1]), c1, n_in)


static func _emit_wall_quad(
	st: SurfaceTool,
	face_base: Vector3,
	u_ax: Vector3,
	n_in: Vector3,
	u0: float,
	u1: float,
	y0: float,
	y1: float,
	c_bot: Color,
	c_top: Color
) -> void:
	var p0: Vector3 = face_base + u_ax * u0 + Vector3(0.0, y0, 0.0)
	var p1: Vector3 = face_base + u_ax * u1 + Vector3(0.0, y0, 0.0)
	var p2: Vector3 = face_base + u_ax * u1 + Vector3(0.0, y1, 0.0)
	var p3: Vector3 = face_base + u_ax * u0 + Vector3(0.0, y1, 0.0)
	_add_quad_oriented(
		st,
		p0, Vector2(u0, y0), c_bot,
		p1, Vector2(u1, y0), c_bot,
		p2, Vector2(u1, y1), c_top,
		p3, Vector2(u0, y1), c_top,
		n_in
	)


static func _add_wall_box_collider(
	parent: Node3D,
	col_name: String,
	face_mid_center: Vector3,
	u_ax: Vector3,
	u0: float,
	u1: float,
	y0: float,
	y1: float,
	thickness: float
) -> void:
	var u_mid: float = (u0 + u1) * 0.5
	var u_len: float = absf(u1 - u0)
	var y_mid: float = (y0 + y1) * 0.5
	var y_len: float = absf(y1 - y0)
	var center: Vector3 = face_mid_center + u_ax * u_mid + Vector3(0.0, y_mid, 0.0)
	var sx: float = u_len if absf(u_ax.x) > 0.5 else thickness
	var sz: float = u_len if absf(u_ax.z) > 0.5 else thickness
	_ArchPrimitives.create_static_box_collider(col_name, center, Vector3(sx, y_len, sz), parent)


static func _build_tunnel_corridors(brick_mat: Material, amber_mat: Material) -> Node3D:
	var corr_root := Node3D.new()
	corr_root.name = "SteamTunnels_Corridors"

	var st_corr: SurfaceTool = _ArchPrimitives.begin_surface()
	var st_cond: SurfaceTool = _ArchPrimitives.begin_surface()
	var vc_floor: Color = _ArchPrimitives.encode_vcolor(0.58, 0.40, 0.0, 0.0)
	var vc_vault: Color = _ArchPrimitives.encode_vcolor(0.82, 0.28, 0.0, 0.1)
	var c_em: Color = _ArchPrimitives.encode_vcolor(1.0, 0.0, 0.0, 0.0)

	var subfloor_root := Node3D.new()
	subfloor_root.name = "CorridorSubFloors"
	corr_root.add_child(subfloor_root)

	for corr: Dictionary in _TUNNEL_CORRIDORS:
		var cid: String = String(corr["id"])
		var p_start: Vector3 = corr["start"] as Vector3
		var p_end: Vector3 = corr["end"] as Vector3
		_ArchPrimitives.add_vaulted_tunnel_segment(
			st_corr,
			p_start,
			p_end,
			_TUNNEL_CORRIDOR_WIDTH,
			_TUNNEL_WALL_HEIGHT,
			_TUNNEL_ARCH_RISE,
			_TUNNEL_ARCH_SEGMENTS,
			vc_floor,
			vc_vault
		)

		var delta: Vector3 = p_end - p_start
		var seg_len: float = delta.length()
		var mid: Vector3 = (p_start + p_end) * 0.5
		var is_ew: bool = absf(delta.x) > absf(delta.z)

		# Backup solid sub-floor slab (top Y = -12.020m, 20mm below -12.000m trimesh floor)
		var sf_size: Vector3 = Vector3(seg_len + 0.4, 1.0, _TUNNEL_CORRIDOR_WIDTH + 0.4) if is_ew else Vector3(_TUNNEL_CORRIDOR_WIDTH + 0.4, 1.0, seg_len + 0.4)
		_ArchPrimitives.create_static_box_collider(
			cid + "_SubFloor",
			Vector3(mid.x, STEAM_TUNNEL_Y - 0.52, mid.z),
			sf_size,
			subfloor_root
		)

		# Overhead amber conduit strips inset cleanly inside crown (Y = -8.74m, 140mm below -8.60m apex)
		if seg_len >= 4.0:
			var strip_len: float = minf(seg_len - 2.0, 6.0)
			var step_m: float = 18.0
			var num_strips: int = maxi(1, int(floor((seg_len - 2.0) / step_m)))
			var dir_n: Vector3 = delta / seg_len
			for k: int in range(num_strips):
				var frac: float = (float(k) + 0.5) / float(num_strips)
				var sp_center: Vector3 = p_start + dir_n * (1.0 + frac * (seg_len - 2.0))
				sp_center.y = STEAM_TUNNEL_Y + _TUNNEL_PORTAL_HEIGHT - 0.14
				var sp_size: Vector3 = Vector3(strip_len, 0.06, 0.12) if is_ew else Vector3(0.12, 0.06, strip_len)
				_add_box_ex(st_cond, sp_center, sp_size, c_em, c_em, 1.0, Basis.IDENTITY, _OMIT_NONE)

	var corr_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_corr, brick_mat, null, true, 42.0)
	_ArchPrimitives.create_mesh_instance("SteamTunnels_Corridors_Mesh", corr_mesh, Vector3.ZERO, corr_root)
	_ArchPrimitives.create_static_trimesh_collider("SteamTunnels_Corridors_Trimesh", corr_mesh, Vector3.ZERO, corr_root)

	var cond_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_cond, amber_mat, null, false)
	if cond_mesh.get_surface_count() > 0:
		_ArchPrimitives.create_mesh_instance("SteamTunnels_Conduits_Mesh", cond_mesh, Vector3.ZERO, corr_root)

	return corr_root


static func _build_hatch_shafts(
	brick_mat: Material,
	metal_mat: Material,
	amber_mat: Material
) -> Node3D:
	var shafts_root := Node3D.new()
	shafts_root.name = "HatchShafts"

	var crimson_mat: Material = _MaterialLibrary.get_emissive_accent(Color(1.0, 0.16, 0.18, 1.0), 4.0)
	var hatch_order: Array[StringName] = [
		&"HATCH_BHEE",
		&"HATCH_STEW",
		&"HATCH_KNOY",
		&"HATCH_WALC",
		&"HATCH_LWSN",
		&"HATCH_ANVIL",
	]

	var vc_brick_bot: Color = _ArchPrimitives.encode_vcolor(0.60, 0.40, 0.0, 0.05)
	var vc_brick_top: Color = _ArchPrimitives.encode_vcolor(0.84, 0.24, 0.0, 0.05)
	var vc_metal_bot: Color = _ArchPrimitives.encode_vcolor(0.65, 0.28, 0.0, 0.3)
	var vc_metal_top: Color = _ArchPrimitives.encode_vcolor(0.92, 0.14, 0.0, 0.3)
	var vc_em: Color = _ArchPrimitives.encode_vcolor(1.0, 0.0, 0.0, 0.0)

	for hatch_id: StringName in hatch_order:
		var info: Dictionary = STEAM_HATCHES[hatch_id] as Dictionary
		var short_name: String = String(info["short_name"])
		var root_pos: Vector3 = info["position"] as Vector3
		var surf_pos: Vector3 = info["surface_pos"] as Vector3
		var tun_pos: Vector3 = info["tunnel_pos"] as Vector3
		var is_blast_door: bool = bool(info["is_subterranean_blast_door"])
		var is_locked: bool = bool(info["locked_by_default"])

		var shaft_node := Node3D.new()
		shaft_node.name = "Shaft_%s" % String(hatch_id)
		shaft_node.position = root_pos
		shaft_node.set_meta(&"hatch_id", hatch_id)
		shaft_node.set_meta(&"locked_by_default", is_locked)
		shaft_node.set_meta(&"unlocked_by_default", not is_locked)
		shaft_node.set_meta(&"unlock_flag", String(info["unlock_flag"]))
		shaft_node.set_meta(&"surface_pos", surf_pos)
		shaft_node.set_meta(&"tunnel_pos", tun_pos)
		shafts_root.add_child(shaft_node)

		var st_shaft_brick: SurfaceTool = _ArchPrimitives.begin_surface()
		var st_shaft_metal: SurfaceTool = _ArchPrimitives.begin_surface()
		var st_shaft_em: SurfaceTool = _ArchPrimitives.begin_surface()

		# Local Y coordinates of vertical shaft (world Y in [-8.2, -0.5]) relative to root_pos.y
		var y_bot: float = -8.2 - root_pos.y
		var y_top: float = _SHAFT_TOP_Y - root_pos.y
		var shaft_h: float = y_top - y_bot
		var shaft_cy: float = (y_bot + y_top) * 0.5
		var sh: float = _SHAFT_HALF  # 1.2m
		var wall_t: float = 0.40

		# 1. 4 inward-facing brick shaft walls (2.4m x 2.4m, flush with chamber ceiling opening at world Y=-8.2m)
		_emit_wall_quad(st_shaft_brick, Vector3(0.0, 0.0, -sh), Vector3.RIGHT, Vector3.BACK, -sh, sh, y_bot, y_top, vc_brick_bot, vc_brick_top)
		_emit_wall_quad(st_shaft_brick, Vector3(0.0, 0.0, sh), Vector3.LEFT, Vector3.FORWARD, -sh, sh, y_bot, y_top, vc_brick_bot, vc_brick_top)
		_emit_wall_quad(st_shaft_brick, Vector3(sh, 0.0, 0.0), Vector3.BACK, Vector3.LEFT, -sh, sh, y_bot, y_top, vc_brick_bot, vc_brick_top)
		_emit_wall_quad(st_shaft_brick, Vector3(-sh, 0.0, 0.0), Vector3.FORWARD, Vector3.RIGHT, -sh, sh, y_bot, y_top, vc_brick_bot, vc_brick_top)

		# 2. 4 WORLD_STATIC (0x01 / 0x00) shaft wall colliders strictly outside [-1.2, +1.2]^2
		_ArchPrimitives.create_static_box_collider("ShaftWall_N_Col", Vector3(0.0, shaft_cy, -sh - wall_t * 0.5), Vector3(sh * 2.0 + wall_t * 2.0, shaft_h, wall_t), shaft_node)
		_ArchPrimitives.create_static_box_collider("ShaftWall_S_Col", Vector3(0.0, shaft_cy, sh + wall_t * 0.5), Vector3(sh * 2.0 + wall_t * 2.0, shaft_h, wall_t), shaft_node)
		_ArchPrimitives.create_static_box_collider("ShaftWall_E_Col", Vector3(sh + wall_t * 0.5, shaft_cy, 0.0), Vector3(wall_t, shaft_h, sh * 2.0), shaft_node)
		_ArchPrimitives.create_static_box_collider("ShaftWall_W_Col", Vector3(-sh - wall_t * 0.5, shaft_cy, 0.0), Vector3(wall_t, shaft_h, sh * 2.0), shaft_node)

		# 3. Underside steel grate cap at world Y = -0.5m (inward -Y normal)
		_add_quad_oriented(
			st_shaft_metal,
			Vector3(-sh, y_top, -sh), Vector2(0.0, 0.0), vc_metal_top,
			Vector3(sh, y_top, -sh), Vector2(2.4, 0.0), vc_metal_top,
			Vector3(sh, y_top, sh), Vector2(2.4, 2.4), vc_metal_top,
			Vector3(-sh, y_top, sh), Vector2(0.0, 2.4), vc_metal_top,
			Vector3.DOWN
		)

		# 4. Metallic vertical ladder inside shaft (world Y in [-8.10, -0.80m], clear of chamber drive space)
		var lad_x: float = sh - 0.12  # +1.08m (clear of +1.20m brick wall)
		var lad_y0: float = -8.10 - root_pos.y
		var lad_y1: float = -0.80 - root_pos.y
		var lad_h: float = lad_y1 - lad_y0
		var lad_cy: float = (lad_y0 + lad_y1) * 0.5
		_add_box_ex(st_shaft_metal, Vector3(lad_x, lad_cy, -0.30), Vector3(0.06, lad_h, 0.06), vc_metal_bot, vc_metal_top, 1.0, Basis.IDENTITY, _OMIT_NONE)
		_add_box_ex(st_shaft_metal, Vector3(lad_x, lad_cy, 0.30), Vector3(0.06, lad_h, 0.06), vc_metal_bot, vc_metal_top, 1.0, Basis.IDENTITY, _OMIT_NONE)
		var rung_count: int = int(floor(lad_h / 0.40))
		for r_i: int in range(rung_count):
			var ry: float = lad_y0 + 0.25 + float(r_i) * 0.40
			if ry < lad_y1 - 0.10:
				_add_box_ex(st_shaft_metal, Vector3(lad_x, ry, 0.0), Vector3(0.05, 0.05, 0.54), vc_metal_bot, vc_metal_top, 1.0, Basis.IDENTITY, _OMIT_POS_Z | _OMIT_NEG_Z)

		# 5. Vertical safety guide light strip on West shaft wall (inset 60mm from -1.20m wall)
		var em_y0: float = -8.05 - root_pos.y
		var em_y1: float = -0.75 - root_pos.y
		_add_box_ex(st_shaft_em, Vector3(-sh + 0.08, (em_y0 + em_y1) * 0.5, 0.0), Vector3(0.06, em_y1 - em_y0, 0.10), vc_em, vc_em, 1.0, Basis.IDENTITY, _OMIT_NONE)

		# 6. Subterranean Anvil-X blast-door arch surround (surface hatch iron grates & rims are exclusively built by PropBuilder/SteamGrate_*)
		if is_blast_door:
			# Subterranean Anvil-X Heavy Steel Blast Door Surround at Y = -12.0m (framing N & S portals cleanly outside +-1.85m)
			for z_sign: int in [-1, 1]:
				var pz: float = float(z_sign) * 2.84  # 160mm inset from +-3.0m brick walls -> 0 overlap
				# Left & right blast-door pilasters
				_add_box_ex(st_shaft_metal, Vector3(-2.12, 1.72, pz), Vector3(0.44, 3.36, 0.24), vc_metal_bot, vc_metal_top, 1.0, Basis.IDENTITY, _OMIT_NONE)
				_add_box_ex(st_shaft_metal, Vector3(2.12, 1.72, pz), Vector3(0.44, 3.36, 0.24), vc_metal_bot, vc_metal_top, 1.0, Basis.IDENTITY, _OMIT_NONE)
				# Overhead armored lintel strictly above 3.40m portal clearance
				_add_box_ex(st_shaft_metal, Vector3(0.0, 3.58, pz), Vector3(4.68, 0.30, 0.24), vc_metal_bot, vc_metal_top, 1.0, Basis.IDENTITY, _OMIT_NONE)
				# Crimson warning strip mounted proud on inner face of lintel
				var strip_z: float = pz - float(z_sign) * 0.14
				var strip_omit: int = _OMIT_POS_Z if z_sign == 1 else _OMIT_NEG_Z
				_add_box_ex(st_shaft_em, Vector3(0.0, 3.58, strip_z), Vector3(3.20, 0.08, 0.04), vc_em, vc_em, 1.0, Basis.IDENTITY, strip_omit)

		var b_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_shaft_brick, brick_mat, null, false)
		_ArchPrimitives.create_mesh_instance("Shaft_%s_Brick" % short_name, b_mesh, Vector3.ZERO, shaft_node)
		var m_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_shaft_metal, metal_mat, null, false)
		_ArchPrimitives.create_mesh_instance("Shaft_%s_Metal" % short_name, m_mesh, Vector3.ZERO, shaft_node)
		var em_mat_use: Material = crimson_mat if is_locked else amber_mat
		var e_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st_shaft_em, em_mat_use, null, false)
		_ArchPrimitives.create_mesh_instance("Shaft_%s_Beacon" % short_name, e_mesh, Vector3.ZERO, shaft_node)

		# Child sockets (pre-order DFS visits Shaft_HATCH_* BEFORE child sockets -> always resolves physical node first!)
		_ArchPrimitives.add_socket(shaft_node, "Socket_Hatch_%s_Surface" % short_name, surf_pos - root_pos)
		_ArchPrimitives.add_socket(shaft_node, "Socket_Hatch_%s_Tunnel" % short_name, tun_pos - root_pos)

	return shafts_root


# ==============================================================================
# 12. Low-Level Road Ribbon, Oriented Quad/Tri & Selective-Face Box Helpers
# ==============================================================================

static func _sample_line_points(p_start: Vector3, p_end: Vector3, max_step_m: float) -> PackedVector3Array:
	var pts := PackedVector3Array()
	var total_len: float = p_start.distance_to(p_end)
	if total_len <= 1e-4:
		pts.append(p_start)
		pts.append(p_end)
		return pts
	var steps: int = maxi(1, int(ceil(total_len / maxf(max_step_m, 1.0))))
	pts.resize(steps + 1)
	for i: int in range(steps + 1):
		var t: float = float(i) / float(steps)
		pts[i] = p_start.lerp(p_end, t)
	return pts


static func _build_segmented_straight_road_mesh(
	line_start: Vector3,
	line_end: Vector3,
	width: float,
	spans: Array[Vector2],
	material: Material,
	subdivisions_across: int = 4,
	existing_mesh: ArrayMesh = null
) -> ArrayMesh:
	var target_mesh: ArrayMesh = existing_mesh if existing_mesh != null else ArrayMesh.new()
	var delta: Vector3 = line_end - line_start
	var total_len: float = delta.length()
	if total_len <= 1e-4 or spans.is_empty():
		return target_mesh

	var dir: Vector3 = delta / total_len
	var all_verts := PackedVector3Array()
	var all_norms := PackedVector3Array()
	var all_uvs := PackedVector2Array()
	var all_cols := PackedColorArray()
	var all_indices := PackedInt32Array()

	for sp: Vector2 in spans:
		var s0: float = clampf(sp.x, 0.0, total_len)
		var s1: float = clampf(sp.y, 0.0, total_len)
		if s1 - s0 <= 1e-3:
			continue
		var p0: Vector3 = line_start + dir * s0
		var p1: Vector3 = line_start + dir * s1
		var pts: PackedVector3Array = _sample_line_points(p0, p1, 20.0)
		var ribbon: Dictionary = _MathGeo.generate_road_ribbon(
			pts,
			width,
			0.0,
			1.0,
			subdivisions_across,
			Color(1.0, 0.0, 0.0, 0.0),
			0.72,
			Vector3.UP
		)
		var r_verts: PackedVector3Array = ribbon["vertices"] as PackedVector3Array
		var r_norms: PackedVector3Array = ribbon["normals"] as PackedVector3Array
		var r_uvs: PackedVector2Array = ribbon["uvs"] as PackedVector2Array
		var r_cols: PackedColorArray = ribbon["colors"] as PackedColorArray
		var r_idx: PackedInt32Array = ribbon["indices"] as PackedInt32Array
		if r_verts.is_empty() or r_idx.is_empty():
			continue

		var base_v: int = all_verts.size()
		for i: int in range(r_verts.size()):
			all_verts.append(r_verts[i])
			all_norms.append(r_norms[i])
			# Shift UV.y by s0 so meter-scaled lane dashes stay globally phase-continuous across junctions!
			all_uvs.append(Vector2(r_uvs[i].x, r_uvs[i].y + s0))
			all_cols.append(r_cols[i])
		for idx_val: int in r_idx:
			all_indices.append(base_v + idx_val)

	if all_verts.is_empty() or all_indices.is_empty():
		return target_mesh

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = all_verts
	arrays[Mesh.ARRAY_NORMAL] = all_norms
	arrays[Mesh.ARRAY_TEX_UV] = all_uvs
	arrays[Mesh.ARRAY_COLOR] = all_cols
	arrays[Mesh.ARRAY_INDEX] = all_indices

	var st := SurfaceTool.new()
	st.create_from_arrays(arrays, Mesh.PRIMITIVE_TRIANGLES)
	st.generate_tangents()
	var surf_idx: int = target_mesh.get_surface_count()
	if material != null:
		st.set_material(material)
	var result: ArrayMesh = st.commit(target_mesh)
	if material != null and result.get_surface_count() > surf_idx:
		result.surface_set_material(surf_idx, material)
	return result


static func _emit_subdivided_xz_plane(
	st: SurfaceTool,
	x0: float,
	x1: float,
	z0: float,
	z1: float,
	y_plane: float,
	nx: int,
	nz: int,
	vcolor: Color,
	uv_scale: float = 1.0
) -> void:
	var sx: int = maxi(nx, 1)
	var sz: int = maxi(nz, 1)
	var dx: float = (x1 - x0) / float(sx)
	var dz: float = (z1 - z0) / float(sz)
	for ix: int in range(sx):
		var xa: float = x0 + float(ix) * dx
		var xb: float = x1 if ix == sx - 1 else (x0 + float(ix + 1) * dx)
		for iz: int in range(sz):
			var za: float = z0 + float(iz) * dz
			var zb: float = z1 if iz == sz - 1 else (z0 + float(iz + 1) * dz)
			_add_quad_oriented(
				st,
				Vector3(xa, y_plane, za), Vector2(xa * uv_scale, za * uv_scale), vcolor,
				Vector3(xb, y_plane, za), Vector2(xb * uv_scale, za * uv_scale), vcolor,
				Vector3(xb, y_plane, zb), Vector2(xb * uv_scale, zb * uv_scale), vcolor,
				Vector3(xa, y_plane, zb), Vector2(xa * uv_scale, zb * uv_scale), vcolor,
				Vector3.UP
			)


static func _add_tri_oriented(
	st: SurfaceTool,
	p0: Vector3,
	uv0: Vector2,
	c0: Color,
	p1: Vector3,
	uv1: Vector2,
	c1: Color,
	p2: Vector3,
	uv2: Vector2,
	c2: Color,
	desired_normal: Vector3
) -> void:
	# Godot 4 CW outward normal for (v0, v1, v2) is (v2 - v0).cross(v1 - v0).
	var cross_v: Vector3 = (p2 - p0).cross(p1 - p0)
	if cross_v.length_squared() <= _MathGeo.AREA_EPSILON:
		return
	var flip: bool = cross_v.dot(desired_normal) < 0.0
	var n: Vector3 = desired_normal.normalized()
	if not flip:
		st.set_normal(n)
		st.set_uv(uv0)
		st.set_color(c0)
		st.add_vertex(p0)
		st.set_normal(n)
		st.set_uv(uv1)
		st.set_color(c1)
		st.add_vertex(p1)
		st.set_normal(n)
		st.set_uv(uv2)
		st.set_color(c2)
		st.add_vertex(p2)
	else:
		st.set_normal(n)
		st.set_uv(uv0)
		st.set_color(c0)
		st.add_vertex(p0)
		st.set_normal(n)
		st.set_uv(uv2)
		st.set_color(c2)
		st.add_vertex(p2)
		st.set_normal(n)
		st.set_uv(uv1)
		st.set_color(c1)
		st.add_vertex(p1)


static func _add_quad_oriented(
	st: SurfaceTool,
	p0: Vector3,
	uv0: Vector2,
	c0: Color,
	p1: Vector3,
	uv1: Vector2,
	c1: Color,
	p2: Vector3,
	uv2: Vector2,
	c2: Color,
	p3: Vector3,
	uv3: Vector2,
	c3: Color,
	desired_normal: Vector3
) -> void:
	_add_tri_oriented(st, p0, uv0, c0, p1, uv1, c1, p2, uv2, c2, desired_normal)
	_add_tri_oriented(st, p0, uv0, c0, p2, uv2, c2, p3, uv3, c3, desired_normal)


static func _add_box_ex(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	vcolor_bottom: Color,
	vcolor_top: Color,
	uv_scale: float = 1.0,
	basis: Basis = Basis.IDENTITY,
	omit_mask: int = _OMIT_NONE
) -> void:
	if size.x <= 1e-4 or size.y <= 1e-4 or size.z <= 1e-4:
		return
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var wx: float = size.x * uv_scale
	var wy: float = size.y * uv_scale
	var wz: float = size.z * uv_scale

	var b_nn: Vector3 = center + basis * Vector3(-hx, -hy, -hz)
	var b_pn: Vector3 = center + basis * Vector3(hx, -hy, -hz)
	var b_pp: Vector3 = center + basis * Vector3(hx, -hy, hz)
	var b_np: Vector3 = center + basis * Vector3(-hx, -hy, hz)

	var t_nn: Vector3 = center + basis * Vector3(-hx, hy, -hz)
	var t_pn: Vector3 = center + basis * Vector3(hx, hy, -hz)
	var t_pp: Vector3 = center + basis * Vector3(hx, hy, hz)
	var t_np: Vector3 = center + basis * Vector3(-hx, hy, hz)

	var nx_pos: Vector3 = (basis * Vector3.RIGHT).normalized()
	var ny_pos: Vector3 = (basis * Vector3.UP).normalized()
	var nz_pos: Vector3 = (basis * Vector3.BACK).normalized()

	if (omit_mask & _OMIT_POS_Z) == 0:
		_add_quad_oriented(st, b_np, Vector2(0.0, 0.0), vcolor_bottom, b_pp, Vector2(wx, 0.0), vcolor_bottom, t_pp, Vector2(wx, wy), vcolor_top, t_np, Vector2(0.0, wy), vcolor_top, nz_pos)
	if (omit_mask & _OMIT_NEG_Z) == 0:
		_add_quad_oriented(st, b_pn, Vector2(0.0, 0.0), vcolor_bottom, b_nn, Vector2(wx, 0.0), vcolor_bottom, t_nn, Vector2(wx, wy), vcolor_top, t_pn, Vector2(0.0, wy), vcolor_top, -nz_pos)
	if (omit_mask & _OMIT_POS_X) == 0:
		_add_quad_oriented(st, b_pp, Vector2(0.0, 0.0), vcolor_bottom, b_pn, Vector2(wz, 0.0), vcolor_bottom, t_pn, Vector2(wz, wy), vcolor_top, t_pp, Vector2(0.0, wy), vcolor_top, nx_pos)
	if (omit_mask & _OMIT_NEG_X) == 0:
		_add_quad_oriented(st, b_nn, Vector2(0.0, 0.0), vcolor_bottom, b_np, Vector2(wz, 0.0), vcolor_bottom, t_np, Vector2(wz, wy), vcolor_top, t_nn, Vector2(0.0, wy), vcolor_top, -nx_pos)
	if (omit_mask & _OMIT_POS_Y) == 0:
		_add_quad_oriented(st, t_np, Vector2(0.0, 0.0), vcolor_top, t_pp, Vector2(wx, 0.0), vcolor_top, t_pn, Vector2(wx, wz), vcolor_top, t_nn, Vector2(0.0, wz), vcolor_top, ny_pos)
	if (omit_mask & _OMIT_NEG_Y) == 0:
		_add_quad_oriented(st, b_nn, Vector2(0.0, 0.0), vcolor_bottom, b_pn, Vector2(wx, 0.0), vcolor_bottom, b_pp, Vector2(wx, wz), vcolor_bottom, b_np, Vector2(0.0, wz), vcolor_bottom, -ny_pos)


# ==============================================================================
# 13. AAA Distant 360 Skyline Ring (MultiMesh-Only), Crosswalks & Manholes
# ==============================================================================

static func _script_has_method(script_res: Script, method_name: StringName) -> bool:
	if script_res == null:
		return false
	var target: String = String(method_name)
	for info: Dictionary in script_res.get_script_method_list():
		if str(info.get("name", "")) == target:
			return true
	return false


static func _get_road_markings_material() -> Material:
	var lib_script: Script = _MaterialLibrary
	if _script_has_method(lib_script, &"get_road_markings_decal"):
		var mat_var: Variant = lib_script.call(&"get_road_markings_decal")
		if mat_var is Material:
			return mat_var as Material
	if _fallback_road_markings_mat != null:
		return _fallback_road_markings_mat
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.76, 0.74, 0.69, 1.0)
	mat.roughness = 0.38
	mat.metallic = 0.0
	mat.metallic_specular = 0.36
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = false
	_fallback_road_markings_mat = mat
	return mat


static func _compute_wheel_rut_wear(u_road: float, lanes: float) -> float:
	var u: float = clampf(u_road, 0.0, 1.0)
	var lane_u: float = fposmod(u * maxf(lanes, 1.0), 1.0)
	var tire_d: float = minf(absf(lane_u - 0.28), absf(lane_u - 0.72))
	if tire_d < 0.14:
		return lerpf(0.55, 0.95, clampf(tire_d / 0.14, 0.0, 1.0))
	return 0.95


static func _emit_oriented_stripe_quad(
	st: SurfaceTool,
	center: Vector3,
	dir_len: Vector3,
	dir_wid: Vector3,
	length_m: float,
	width_m: float,
	wear_r: float
) -> void:
	var hl: Vector3 = dir_len * (length_m * 0.5)
	var hw: Vector3 = dir_wid * (width_m * 0.5)
	var c := Color(clampf(wear_r, 0.25, 1.0), 0.18, 0.0, 1.0)
	var p0: Vector3 = center - hl - hw
	var p1: Vector3 = center + hl - hw
	var p2: Vector3 = center + hl + hw
	var p3: Vector3 = center - hl + hw
	_add_quad_oriented(
		st,
		p0, Vector2(0.0, 0.0), c,
		p1, Vector2(1.0, 0.0), c,
		p2, Vector2(1.0, 1.0), c,
		p3, Vector2(0.0, 1.0), c,
		Vector3.UP
	)


static func _emit_crosswalk_leg(
	st: SurfaceTool,
	center: Vector3,
	travel_dir: Vector3,
	across_dir: Vector3,
	road_width: float,
	lanes: float,
	stop_neg_travel: bool,
	stop_pos_travel: bool
) -> void:
	# Continental zebra bars: 0.60m wide across road x 3.20m long along travel, 1.20m pitch, 0.90m curb inset.
	var half_w: float = road_width * 0.5
	var usable_half: float = half_w - 0.90
	if usable_half <= 0.40:
		return
	var bar_w: float = 0.60
	var bar_len: float = 3.20
	var pitch: float = 1.20
	var span: float = usable_half * 2.0
	var bar_count: int = maxi(2, int(floor((span - bar_w) / pitch)) + 1)
	var actual_span: float = float(bar_count - 1) * pitch
	var start_off: float = -actual_span * 0.5

	for bi: int in range(bar_count):
		var lat: float = start_off + float(bi) * pitch
		var u_road: float = (lat + half_w) / road_width
		var wear_r: float = _compute_wheel_rut_wear(u_road, lanes)
		var b_center: Vector3 = center + across_dir * lat
		_emit_oriented_stripe_quad(st, b_center, travel_dir, across_dir, bar_len, bar_w, wear_r)

	# Upstream stop bars (0.50m thick, 1.60m clear upstream of crosswalk -> offset 3.45m from crosswalk center),
	# strictly on right-hand approaching half-roadway stopping 0.35m clear of centerline.
	var stop_w: float = 0.50
	var stop_offset: float = bar_len * 0.5 + 1.60 + stop_w * 0.5
	var sub_segs: int = 6
	if stop_neg_travel:
		# Traffic traveling +travel_dir approaches from -travel_dir on the RIGHT side (+across_dir).
		var r0: float = 0.35
		var r1: float = usable_half
		var seg_step: float = (r1 - r0) / float(sub_segs)
		for si: int in range(sub_segs):
			var la: float = r0 + float(si) * seg_step
			var lb: float = la + seg_step
			var lmid: float = (la + lb) * 0.5
			var u_s: float = (lmid + half_w) / road_width
			var wear_s: float = _compute_wheel_rut_wear(u_s, lanes)
			var sc: Vector3 = center - travel_dir * stop_offset + across_dir * lmid
			_emit_oriented_stripe_quad(st, sc, travel_dir, across_dir, stop_w, seg_step, wear_s)
	if stop_pos_travel:
		# Traffic traveling -travel_dir approaches from +travel_dir on the LEFT side (-across_dir).
		var l0: float = -usable_half
		var l1: float = -0.35
		var seg_step2: float = (l1 - l0) / float(sub_segs)
		for si: int in range(sub_segs):
			var la: float = l0 + float(si) * seg_step2
			var lb: float = la + seg_step2
			var lmid: float = (la + lb) * 0.5
			var u_s: float = (lmid + half_w) / road_width
			var wear_s: float = _compute_wheel_rut_wear(u_s, lanes)
			var sc: Vector3 = center + travel_dir * stop_offset + across_dir * lmid
			_emit_oriented_stripe_quad(st, sc, travel_dir, across_dir, stop_w, seg_step2, wear_s)


static func _build_crosswalks() -> MeshInstance3D:
	var st: SurfaceTool = _ArchPrimitives.begin_surface()
	# Right-hand drive conventions:
	#   E-W road: travel = +X (Vector3.RIGHT), across (right of +X) = +Z (Vector3.BACK)
	#   N-S road: travel = +Z (Vector3.BACK),  across (right of +Z) = -X (Vector3.LEFT)
	var ew_travel := Vector3.RIGHT
	var ew_across := Vector3.BACK
	var ns_travel := Vector3.BACK
	var ns_across := Vector3.LEFT

	# 1. State St (Z=285, W=18, 4-lane) x N. University St (X=-185, W=14, 3-lane)
	_emit_crosswalk_leg(st, Vector3(-194.2, _Y_CROSSWALK_L1, 285.0), ew_travel, ew_across, 18.0, 4.0, true, false)
	_emit_crosswalk_leg(st, Vector3(-175.8, _Y_CROSSWALK_L1, 285.0), ew_travel, ew_across, 18.0, 4.0, false, true)
	_emit_crosswalk_leg(st, Vector3(-185.0, _Y_CROSSWALK_L1, 273.8), ns_travel, ns_across, 14.0, 3.0, true, false)

	# 2. State St (Z=285, W=18, 4-lane) x N. Grant St (X=+265, W=13, 2-lane)
	_emit_crosswalk_leg(st, Vector3(256.3, _Y_CROSSWALK_L1, 285.0), ew_travel, ew_across, 18.0, 4.0, true, false)
	_emit_crosswalk_leg(st, Vector3(273.7, _Y_CROSSWALK_L1, 285.0), ew_travel, ew_across, 18.0, 4.0, false, true)
	_emit_crosswalk_leg(st, Vector3(265.0, _Y_CROSSWALK_L1, 273.8), ns_travel, ns_across, 13.0, 2.0, true, false)
	_emit_crosswalk_leg(st, Vector3(265.0, _Y_CROSSWALK_L1, 296.2), ns_travel, ns_across, 13.0, 2.0, false, true)

	# 3. State St Hero Mid-Block Crossings (X = +6.0, +52.0, +120.0; aligned w/ traffic signals & VP02!)
	_emit_crosswalk_leg(st, Vector3(6.0, _Y_CROSSWALK_L1, 285.0), ew_travel, ew_across, 18.0, 4.0, true, true)
	_emit_crosswalk_leg(st, Vector3(52.0, _Y_CROSSWALK_L1, 285.0), ew_travel, ew_across, 18.0, 4.0, true, true)
	_emit_crosswalk_leg(st, Vector3(120.0, _Y_CROSSWALK_L1, 285.0), ew_travel, ew_across, 18.0, 4.0, true, true)

	# 4. Stadium Ave (Z=-340, W=16, 4-lane) x N. University St (X=-185, W=14, 3-lane)
	_emit_crosswalk_leg(st, Vector3(-194.2, _Y_CROSSWALK_L1, -340.0), ew_travel, ew_across, 16.0, 4.0, true, false)
	_emit_crosswalk_leg(st, Vector3(-175.8, _Y_CROSSWALK_L1, -340.0), ew_travel, ew_across, 16.0, 4.0, false, true)
	_emit_crosswalk_leg(st, Vector3(-185.0, _Y_CROSSWALK_L1, -329.8), ns_travel, ns_across, 14.0, 3.0, false, true)

	# 5. Third St (Z=-25, W=11, 2-lane) x N. University St (X=-185, W=14, 3-lane)
	_emit_crosswalk_leg(st, Vector3(-194.2, _Y_CROSSWALK_L1, -25.0), ew_travel, ew_across, 11.0, 2.0, true, false)
	_emit_crosswalk_leg(st, Vector3(-185.0, _Y_CROSSWALK_L1, -32.7), ns_travel, ns_across, 14.0, 3.0, true, false)
	_emit_crosswalk_leg(st, Vector3(-185.0, _Y_CROSSWALK_L1, -17.3), ns_travel, ns_across, 14.0, 3.0, false, true)

	# 6. Stadium Ave x Northwestern Ave (179.61, -340) & Grant St x Northwestern Ave (265, -122.25)
	_emit_crosswalk_leg(st, Vector3(162.0, _Y_CROSSWALK_L1, -340.0), ew_travel, ew_across, 16.0, 4.0, true, false)
	_emit_crosswalk_leg(st, Vector3(197.0, _Y_CROSSWALK_L1, -340.0), ew_travel, ew_across, 16.0, 4.0, false, true)
	_emit_crosswalk_leg(st, Vector3(265.0, _Y_CROSSWALK_L1, -176.0), ns_travel, ns_across, 13.0, 2.0, true, false)
	_emit_crosswalk_leg(st, Vector3(265.0, _Y_CROSSWALK_L1, -68.0), ns_travel, ns_across, 13.0, 2.0, false, true)

	var nw_p0 := Vector3(160.0, _Y_CROSSWALK_NW, -390.0)
	var nw_p1 := Vector3(360.0, _Y_CROSSWALK_NW, 120.0)
	var nw_fwd: Vector3 = (nw_p1 - nw_p0).normalized()
	var nw_right: Vector3 = nw_fwd.cross(Vector3.UP).normalized()
	_emit_crosswalk_leg(st, nw_p0 + nw_fwd * 37.0, nw_fwd, nw_right, 16.0, 4.0, true, false)
	_emit_crosswalk_leg(st, nw_p0 + nw_fwd * 71.0, nw_fwd, nw_right, 16.0, 4.0, false, true)
	_emit_crosswalk_leg(st, nw_p0 + nw_fwd * 245.0, nw_fwd, nw_right, 16.0, 4.0, true, false)
	_emit_crosswalk_leg(st, nw_p0 + nw_fwd * 330.0, nw_fwd, nw_right, 16.0, 4.0, false, true)

	var cw_mesh: ArrayMesh = _ArchPrimitives.commit_surface(st, _get_road_markings_material(), null, false)
	var mi := MeshInstance3D.new()
	mi.name = "Road_Crosswalks"
	mi.mesh = cw_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	return mi


static func _get_manhole_cover_mesh() -> ArrayMesh:
	if _manhole_mesh != null:
		return _manhole_mesh

	var st: SurfaceTool = _ArchPrimitives.begin_surface()
	var c_rim: Color = _ArchPrimitives.encode_vcolor(0.72, 0.25, 0.0, 0.30)
	var c_top: Color = _ArchPrimitives.encode_vcolor(0.92, 0.14, 0.0, 0.30)
	var segs: int = 12
	var r_outer: float = 0.41
	var r_inner: float = 0.34
	var y_base: float = 0.0
	var y_rim: float = 0.008
	var y_crown: float = 0.012
	var center_top := Vector3(0.0, y_crown, 0.0)

	for i: int in range(segs):
		var a0: float = TAU * float(i) / float(segs)
		var a1: float = TAU * float((i + 1) % segs) / float(segs)
		var c0: float = cos(a0)
		var s0: float = sin(a0)
		var c1: float = cos(a1)
		var s1: float = sin(a1)

		var o0_b := Vector3(c0 * r_outer, y_base, s0 * r_outer)
		var o1_b := Vector3(c1 * r_outer, y_base, s1 * r_outer)
		var o0_t := Vector3(c0 * r_outer, y_rim, s0 * r_outer)
		var o1_t := Vector3(c1 * r_outer, y_rim, s1 * r_outer)
		var i0_t := Vector3(c0 * r_inner, y_rim + 0.002, s0 * r_inner)
		var i1_t := Vector3(c1 * r_inner, y_rim + 0.002, s1 * r_inner)

		var side_n := Vector3((c0 + c1) * 0.5, 0.15, (s0 + s1) * 0.5).normalized()
		_add_quad_oriented(
			st,
			o0_b, Vector2(float(i) / float(segs), 0.0), c_rim,
			o1_b, Vector2(float(i + 1) / float(segs), 0.0), c_rim,
			o1_t, Vector2(float(i + 1) / float(segs), 0.15), c_top,
			o0_t, Vector2(float(i) / float(segs), 0.15), c_top,
			side_n
		)
		_add_quad_oriented(
			st,
			o0_t, Vector2(c0 * 0.5 + 0.5, s0 * 0.5 + 0.5), c_rim,
			o1_t, Vector2(c1 * 0.5 + 0.5, s1 * 0.5 + 0.5), c_rim,
			i1_t, Vector2(c1 * 0.4 + 0.5, s1 * 0.4 + 0.5), c_top,
			i0_t, Vector2(c0 * 0.4 + 0.5, s0 * 0.4 + 0.5), c_top,
			Vector3.UP
		)
		_add_tri_oriented(
			st,
			center_top, Vector2(0.5, 0.5), c_top,
			i0_t, Vector2(c0 * 0.4 + 0.5, s0 * 0.4 + 0.5), c_rim,
			i1_t, Vector2(c1 * 0.4 + 0.5, s1 * 0.4 + 0.5), c_rim,
			Vector3.UP
		)

	var iron_mat := StandardMaterial3D.new()
	iron_mat.albedo_color = Color(0.11, 0.12, 0.135, 1.0)
	iron_mat.metallic = 0.74
	iron_mat.roughness = 0.28
	iron_mat.metallic_specular = 0.55
	iron_mat.vertex_color_use_as_albedo = false

	_manhole_mesh = _ArchPrimitives.commit_surface(st, iron_mat, null, false)
	return _manhole_mesh


static func _build_road_manholes() -> Node3D:
	var group := Node3D.new()
	group.name = "RoadManholeCoversMMI"

	var positions: Array[Vector3] = [
		# VP02 Hero foreground & midground State St covers (offset cleanly off centerlines)
		Vector3(-33.5, _Y_MANHOLE_L1, 288.2),
		Vector3(-14.0, _Y_MANHOLE_L1, 281.2),
		Vector3(22.0, _Y_MANHOLE_L1, 288.6),
		# Additional State St covers along EB/WB quarter-lanes
		Vector3(-325.0, _Y_MANHOLE_L1, 281.4),
		Vector3(-255.0, _Y_MANHOLE_L1, 288.5),
		Vector3(-140.0, _Y_MANHOLE_L1, 281.5),
		Vector3(-84.0, _Y_MANHOLE_L1, 288.4),
		Vector3(64.0, _Y_MANHOLE_L1, 281.4),
		Vector3(106.0, _Y_MANHOLE_L1, 288.6),
		Vector3(154.0, _Y_MANHOLE_L1, 281.4),
		Vector3(204.0, _Y_MANHOLE_L1, 288.5),
		Vector3(312.0, _Y_MANHOLE_L1, 281.5),
		Vector3(362.0, _Y_MANHOLE_L1, 288.4),
		# Stadium Ave covers
		Vector3(-310.0, _Y_MANHOLE_L1, -336.5),
		Vector3(-235.0, _Y_MANHOLE_L1, -343.5),
		Vector3(-125.0, _Y_MANHOLE_L1, -336.5),
		Vector3(-50.0, _Y_MANHOLE_L1, -343.5),
		Vector3(35.0, _Y_MANHOLE_L1, -336.5),
		Vector3(115.0, _Y_MANHOLE_L1, -343.5),
		Vector3(240.0, _Y_MANHOLE_L1, -336.5),
		Vector3(305.0, _Y_MANHOLE_L1, -343.5),
		# N. University St covers
		Vector3(-188.2, _Y_MANHOLE_L1, -270.0),
		Vector3(-181.8, _Y_MANHOLE_L1, -190.0),
		Vector3(-188.2, _Y_MANHOLE_L1, -110.0),
		Vector3(-181.8, _Y_MANHOLE_L1, 30.0),
		Vector3(-188.2, _Y_MANHOLE_L1, 110.0),
		Vector3(-181.8, _Y_MANHOLE_L1, 195.0),
		Vector3(-188.2, _Y_MANHOLE_L1, 250.0),
		# N. Grant St covers
		Vector3(262.0, _Y_MANHOLE_L1, -215.0),
		Vector3(268.0, _Y_MANHOLE_L1, -35.0),
		Vector3(262.0, _Y_MANHOLE_L1, 45.0),
		Vector3(268.0, _Y_MANHOLE_L1, 125.0),
		Vector3(262.0, _Y_MANHOLE_L1, 210.0),
		Vector3(268.0, _Y_MANHOLE_L1, 335.0),
		# Mitch Daniels Blvd & Third St covers
		Vector3(-320.0, _Y_MANHOLE_L1, 357.8),
		Vector3(-220.0, _Y_MANHOLE_L1, 352.2),
		Vector3(-120.0, _Y_MANHOLE_L1, 357.8),
		Vector3(-15.0, _Y_MANHOLE_L1, 352.2),
		Vector3(75.0, _Y_MANHOLE_L1, 357.8),
		Vector3(-325.0, _Y_MANHOLE_L1, -22.5),
		Vector3(-255.0, _Y_MANHOLE_L1, -27.5),
	]

	# Diagonal Northwestern Ave covers (5 covers along quarter-lanes at Y = _Y_MANHOLE_NW)
	var nw_p0 := Vector3(160.0, _Y_MANHOLE_NW, -390.0)
	var nw_p1 := Vector3(360.0, _Y_MANHOLE_NW, 120.0)
	var nw_fwd: Vector3 = (nw_p1 - nw_p0).normalized()
	var nw_right: Vector3 = nw_fwd.cross(Vector3.UP).normalized()
	var nw_s_list: Array[float] = [105.0, 175.0, 225.0, 365.0, 455.0]
	for ni: int in range(nw_s_list.size()):
		var side_sign: float = 1.0 if (ni % 2 == 0) else -1.0
		positions.append(nw_p0 + nw_fwd * nw_s_list[ni] + nw_right * (side_sign * 3.4))

	# Partition into 8x8 spatial cells (100m x 100m, half-diag 70.7m) across [-400, +400] with vis=155m.
	var cells: Array[Array] = []
	cells.resize(64)
	for ci: int in range(64):
		cells[ci] = []
	for p: Vector3 in positions:
		var cx: int = clampi(int(floor((p.x + CAMPUS_HALF_EXTENT) / 100.0)), 0, 7)
		var cz: int = clampi(int(floor((p.z + CAMPUS_HALF_EXTENT) / 100.0)), 0, 7)
		(cells[cz * 8 + cx] as Array).append(p)

	var mh_mesh: ArrayMesh = _get_manhole_cover_mesh()
	for cz: int in range(8):
		for cx: int in range(8):
			var bucket: Array = cells[cz * 8 + cx] as Array
			if bucket.is_empty():
				continue
			var mmi := MultiMeshInstance3D.new()
			mmi.name = "RoadManholeCoversMMI_c%d_%d" % [cx, cz]
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mmi.visibility_range_end = 155.0
			mmi.visibility_range_end_margin = 16.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED

			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = mh_mesh
			mm.instance_count = bucket.size()
			for i: int in range(bucket.size()):
				var pos: Vector3 = bucket[i] as Vector3
				var yaw: float = float((cx * 7 + cz * 13 + i * 5) % 12) * (TAU / 12.0)
				mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), pos))
			mmi.multimesh = mm
			group.add_child(mmi)

	return group


static func _get_skyline_lamp_material() -> ShaderMaterial:
	if _skyline_lamp_mat != null:
		return _skyline_lamp_mat
	var sh := Shader.new()
	sh.code = _SKYLINE_LAMP_SHADER_CODE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.set_shader_parameter(&"lamp_color", Color(1.00, 0.72, 0.36, 1.0))
	mat.set_shader_parameter(&"lamp_energy", 0.70)
	mat.set_shader_parameter(&"peak_alpha", 0.35)
	_skyline_lamp_mat = mat
	return _skyline_lamp_mat


static func _get_skyline_block_mesh() -> ArrayMesh:
	var key: StringName = &"skyline_stepped_block"
	if _skyline_meshes.has(key):
		return _skyline_meshes[key] as ArrayMesh
	# Stepped collegiate skyline archetype: main rectangular mass (Y in [0.0, 0.84]) +
	# setback upper mechanical/parapet crown (Y in [0.84, 1.00]) + minor side stair penthouse.
	# Bottom faces omitted -> 15 quads = 30 tris (within 24-36 tri target!).
	var st: SurfaceTool = _ArchPrimitives.begin_surface()
	var c_bot := Color(0.70, 0.25, 0.0, 0.0)
	var c_top := Color(0.95, 0.08, 0.0, 0.0)
	_add_box_ex(st, Vector3(0.0, 0.42, 0.0), Vector3(1.00, 0.84, 1.00), c_bot, c_top, 1.0, Basis.IDENTITY, _OMIT_NEG_Y)
	_add_box_ex(st, Vector3(0.0, 0.92, 0.0), Vector3(0.68, 0.16, 0.68), c_bot, c_top, 1.0, Basis.IDENTITY, _OMIT_NEG_Y)
	_add_box_ex(st, Vector3(0.18, 0.95, -0.14), Vector3(0.24, 0.10, 0.24), c_bot, c_top, 1.0, Basis.IDENTITY, _OMIT_NEG_Y)
	var mesh: ArrayMesh = _ArchPrimitives.commit_surface(st, get_skyline_aerial_material(), null, false)
	_skyline_meshes[key] = mesh
	return mesh


static func _get_skyline_skirt_mesh() -> ArrayMesh:
	var key: StringName = &"skyline_horizon_skirt"
	if _skyline_meshes.has(key):
		return _skyline_meshes[key] as ArrayMesh
	var st: SurfaceTool = _ArchPrimitives.begin_surface()
	var c_bot := Color(0.60, 0.30, 0.0, 0.0)
	var c_top := Color(0.82, 0.18, 0.0, 0.0)
	_add_box_ex(st, Vector3(0.0, 0.50, 0.0), Vector3(1.0, 1.0, 1.0), c_bot, c_top, 1.0, Basis.IDENTITY, _OMIT_NEG_Y)
	var mesh: ArrayMesh = _ArchPrimitives.commit_surface(st, get_skyline_aerial_material(), null, false)
	_skyline_meshes[key] = mesh
	return mesh


static func _get_skyline_lamp_mesh() -> QuadMesh:
	var key: StringName = &"skyline_lamp_quad"
	if _skyline_meshes.has(key):
		return _skyline_meshes[key] as QuadMesh
	var q := QuadMesh.new()
	q.size = Vector2(0.85, 0.85)
	q.material = _get_skyline_lamp_material()
	_skyline_meshes[key] = q
	return q


static func _compass_sector_index(x: float, z: float) -> int:
	# Partition 360 deg into 8 sectors: 0=E, 1=SE, 2=S, 3=SW, 4=W, 5=NW, 6=N, 7=NE
	var ang: float = atan2(z, x)
	var norm: float = fposmod(ang + PI * 0.125, TAU)
	return clampi(int(floor(norm / (TAU / 8.0))), 0, 7)


static func _build_distant_skyline_ring() -> Node3D:
	# CRITICAL T1_F05_01 / T2_F05_01 LOCK:
	# Every distant skyline visual beyond +-440m MUST be MultiMeshInstance3D (ZERO MeshInstance3D!),
	# cast_shadow = OFF, gi_mode = DISABLED, and zero colliders.
	var skyline_root := Node3D.new()
	skyline_root.name = "DistantSkylineRing"

	const SECTOR_NAMES: Array[String] = ["E", "SE", "S", "SW", "W", "NW", "N", "NE"]
	var block_buckets: Array[Array] = []
	var skirt_buckets: Array[Array] = []
	var lamp_buckets: Array[Array] = []
	for _s: int in range(8):
		block_buckets.append([])
		skirt_buckets.append([])
		lamp_buckets.append([])

	var rng := RandomNumberGenerator.new()
	rng.seed = 18690510

	# 1. Inner Mid-Distant Ring (Tier 1: |x| or |z| in [438m, 512m], ~108 academic halls & Chauncey Village)
	#    4 perimeter sides stepped cleanly with organic lateral & depth stagger.
	var tier1_step: float = 34.0
	for side: int in range(4):
		var along: float = -460.0
		while along <= 460.0:
			var jitter_a: float = rng.randf_range(-5.5, 5.5)
			var band_d: float = rng.randf_range(442.0, 506.0)
			var wx: float = 0.0
			var wz: float = 0.0
			var yaw: float = rng.randf_range(-0.14, 0.14)
			match side:
				0: # North (-Z)
					wx = along + jitter_a
					wz = -band_d
				1: # South (+Z)
					wx = along + jitter_a
					wz = band_d
				2: # East (+X, Chauncey / State St extension)
					wx = band_d
					wz = along + jitter_a
					yaw += PI * 0.5
				_: # West (-X)
					wx = -band_d
					wz = along + jitter_a
					yaw += PI * 0.5

			var bw: float = rng.randf_range(20.0, 38.0)
			var bd: float = rng.randf_range(16.0, 28.0)
			var bh: float = rng.randf_range(14.0, 32.0)
			if side == 2 and wz > 120.0:
				# Chauncey Village mid-rises visible on VP02 right horizon
				bh = rng.randf_range(20.0, 34.0)
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(bw, bh, bd)), Vector3(wx, -0.5, wz))
			(block_buckets[_compass_sector_index(wx, wz)] as Array).append(xf)
			along += tier1_step

	# 2. Outer Far Skyline Ring (Tier 2: |x| or |z| in [526m, 620m], ~104 taller West Lafayette / Lafayette silhouettes)
	#    Max diagonal from VP02 (-42, 285) to Z=-620 is ~906m (< 1200m camera far plane!).
	var tier2_step: float = 44.0
	for side: int in range(4):
		var along: float = -560.0
		while along <= 560.0:
			var jitter_a: float = rng.randf_range(-7.0, 7.0)
			var band_d: float = rng.randf_range(532.0, 616.0)
			var wx: float = 0.0
			var wz: float = 0.0
			var yaw: float = rng.randf_range(-0.18, 0.18)
			match side:
				0: # North (-Z, fills VP01/VP03/VP05/VP07 north gaps)
					wx = along + jitter_a
					wz = -band_d
				1: # South (+Z)
					wx = along + jitter_a
					wz = band_d
				2: # East (+X, fills VP02 wide right horizon x=52..100%)
					wx = band_d
					wz = along + jitter_a
					yaw += PI * 0.5
				_: # West (-X)
					wx = -band_d
					wz = along + jitter_a
					yaw += PI * 0.5

			var bw: float = rng.randf_range(22.0, 44.0)
			var bd: float = rng.randf_range(18.0, 32.0)
			var bh: float = rng.randf_range(22.0, 44.0)
			if (side == 2 and wz > 40.0) or (side == 1 and wx > 120.0):
				# Taller Chauncey / Wabash high-rises framing East/SE
				bh = rng.randf_range(28.0, 48.0)
			var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(bw, bh, bd)), Vector3(wx, -0.5, wz))
			(block_buckets[_compass_sector_index(wx, wz)] as Array).append(xf)
			along += tier2_step

	# 3. 8-Sector Dark Wet Horizon Skirt (422-438m, Y = -2.5..+4.7m — deeply anchored with wide overlap sealing 360 deg!)
	var skirt_seg_len: float = 44.0
	for side: int in range(4):
		var along: float = -418.0
		while along <= 418.0:
			var s_depth: float = 12.0
			var s_height: float = rng.randf_range(6.6, 7.4)
			var wx: float = 0.0
			var wz: float = 0.0
			var yaw: float = 0.0
			match side:
				0:
					wx = along
					wz = -430.0
				1:
					wx = along
					wz = 430.0
				2:
					wx = 430.0
					wz = along
					yaw = PI * 0.5
				_:
					wx = -430.0
					wz = along
					yaw = PI * 0.5
			var s_xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(skirt_seg_len + 6.0, s_height, s_depth)), Vector3(wx, -2.5, wz))
			(skirt_buckets[_compass_sector_index(wx, wz)] as Array).append(s_xf)
			along += skirt_seg_len

	# 4. 8-Sector Distant Amber Horizon Streetlight Specks (~144 inst at R = 428..540m, Y = 5.5..7.2m)
	var lamp_step: float = 24.0
	for side: int in range(4):
		var along: float = -420.0
		while along <= 420.0:
			var band_d: float = rng.randf_range(430.0, 536.0)
			var ly: float = rng.randf_range(5.5, 7.2)
			var wx: float = 0.0
			var wz: float = 0.0
			match side:
				0:
					wx = along + rng.randf_range(-4.0, 4.0)
					wz = -band_d
				1:
					wx = along + rng.randf_range(-4.0, 4.0)
					wz = band_d
				2:
					wx = band_d
					wz = along + rng.randf_range(-4.0, 4.0)
				_:
					wx = -band_d
					wz = along + rng.randf_range(-4.0, 4.0)
			var l_xf := Transform3D(Basis.IDENTITY, Vector3(wx, ly, wz))
			(lamp_buckets[_compass_sector_index(wx, wz)] as Array).append(l_xf)
			along += lamp_step

	var block_mesh: ArrayMesh = _get_skyline_block_mesh()
	var skirt_mesh: ArrayMesh = _get_skyline_skirt_mesh()
	var lamp_mesh: QuadMesh = _get_skyline_lamp_mesh()

	for si: int in range(8):
		var sname: String = SECTOR_NAMES[si]
		_emit_skyline_sector_mmi(skyline_root, "SkylineBlocks_%s" % sname, block_mesh, block_buckets[si] as Array)
		_emit_skyline_sector_mmi(skyline_root, "SkylineSkirt_%s" % sname, skirt_mesh, skirt_buckets[si] as Array)
		_emit_skyline_sector_mmi(skyline_root, "SkylineLamps_%s" % sname, lamp_mesh, lamp_buckets[si] as Array)

	return skyline_root


static func _emit_skyline_sector_mmi(
	parent: Node3D,
	node_name: String,
	mesh: Mesh,
	xforms: Array
) -> void:
	if xforms.is_empty() or mesh == null:
		return
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i: int in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i] as Transform3D)
	mmi.multimesh = mm
	parent.add_child(mmi)
