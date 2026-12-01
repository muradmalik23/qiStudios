class_name AtmosphereFXBuilder
extends RefCounted
## Reusable AAA Cyberpunk Noir Atmosphere, GPU Particle & Cryo-Fog Builder (M_GFX-3).
## Builds zero-external-texture GPU rain streaks, puddle splash ripples, billowing
## -196C Engineering Fountain LN2 plumes, 5 surface + 1 subterranean Steam Tunnel
## grate plumes, curated noir lighting rigs, and replaces the Engineering Fountain's
## flat CryoFogVolume FogMaterial with a turbulent 3D-noise shader_type fog shader
## while strictly preserving the frozen 110x6.4x110m (55m radius) T1_F09_01 contract.
##
## NAMING GUARD: Zero nodes contain "pylon", "regulator", or "coupler".
## MEMORY GUARD: All Shader/Material/Mesh resources are RefCounted; zero orphan nodes.

const PRESET_RTX_ULTRA: int = 0
const PRESET_HIGH: int = 1
const PRESET_LAPTOP: int = 2

const FOUNTAIN_CENTER: Vector3 = Vector3(35.0, 0.0, -175.0)
const SUBTERRANEAN_RAIN_CUTOFF_Y: float = -5.0

const RAIN_STREAK_BASE_AMOUNT: int = 960
const PUDDLE_SPLASH_BASE_AMOUNT: int = 240
const CRYO_BILLOW_BASE_AMOUNT: int = 136
const CRYO_JET_BASE_AMOUNT: int = 92
const CRYO_DRIFT_BASE_AMOUNT: int = 84
const STEAM_GRATE_BASE_AMOUNT: int = 44

const _STEAM_HATCH_POSITIONS: Dictionary = {
	&"HATCH_BHEE": Vector3(135.0, 0.0, -145.0),
	&"HATCH_STEW": Vector3(80.0, 0.0, 205.0),
	&"HATCH_KNOY": Vector3(215.0, 0.0, -135.0),
	&"HATCH_WALC": Vector3(95.0, 0.025, 70.0),
	&"HATCH_LWSN": Vector3(-225.0, 0.0, -40.0),
	&"HATCH_ANVIL": Vector3(-45.0, -12.0, 45.0),
}

const _RAIN_STREAK_SHADER_CODE: String = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec3 cool_tint : source_color = vec3(0.62, 0.80, 1.00);
uniform vec3 warm_tint : source_color = vec3(1.00, 0.78, 0.42);
uniform float streak_energy : hint_range(0.1, 4.0) = 1.35;
uniform float streak_opacity : hint_range(0.01, 1.0) = 0.34;

varying vec3 v_world_origin;
varying float v_seed;

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	v_world_origin = origin;
	v_seed = INSTANCE_CUSTOM.x;

	// Cylindrical billboard around particle velocity-aligned Y axis so rain slants cleanly
	vec3 axis_y_raw = MODEL_MATRIX[1].xyz;
	float len_y = length(axis_y_raw);
	vec3 axis_y = len_y > 1e-5 ? (axis_y_raw / len_y) : vec3(0.0, 1.0, 0.0);
	float scale_x = max(length(MODEL_MATRIX[0].xyz), 1e-4);

	vec3 to_cam = INV_VIEW_MATRIX[3].xyz - origin;
	vec3 side_raw = cross(axis_y, to_cam);
	float side_len = length(side_raw);
	vec3 axis_x = side_len > 1e-5 ? (side_raw / side_len) : vec3(1.0, 0.0, 0.0);
	vec3 axis_z = normalize(cross(axis_x, axis_y));

	mat4 world_m = mat4(
		vec4(axis_x * scale_x, 0.0),
		vec4(axis_y * max(len_y, 1e-4), 0.0),
		vec4(axis_z, 0.0),
		vec4(origin, 1.0)
	);
	MODELVIEW_MATRIX = VIEW_MATRIX * world_m;
}

void fragment() {
	// Sleek needle-thin Gaussian rain filament with brighter lower droplet head
	float dx = (UV.x - 0.5) * 2.0;
	float core = exp(-(dx * dx) * 14.0);
	float head_fade = smoothstep(0.0, 0.22, UV.y) * (1.0 - smoothstep(0.14, 1.0, UV.y));
	float tip_glint = smoothstep(0.55, 0.92, 1.0 - UV.y) * 0.55 + 0.45;

	// Near-camera and distance fade so rain never flashes over lens
	float frag_depth = max(-VERTEX.z, 0.0);
	float cam_fade = smoothstep(2.4, 4.8, frag_depth) * (1.0 - smoothstep(26.0, 44.0, frag_depth));

	// Catch warm Old Gold streetlamp glints near lower elevations vs cool silver moonlight aloft
	float warm_catch = clamp(
		(1.0 - smoothstep(0.0, 10.0, v_world_origin.y)) * (0.35 + 0.65 * fract(sin(dot(v_world_origin.xz, vec2(12.9898, 78.233)) + v_seed) * 43758.5453)),
		0.0,
		1.0
	);
	vec3 tint = mix(max(cool_tint, vec3(0.0)), max(warm_tint, vec3(0.0)), warm_catch * 0.55);

	float alpha = clamp(core * head_fade * tip_glint * cam_fade * streak_opacity * COLOR.a, 0.0, 1.0);
	ALBEDO = tint * max(streak_energy, 0.0);
	ALPHA = alpha;
}
"""

const _SPLASH_RIPPLE_SHADER_CODE: String = """shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform vec3 ripple_cool : source_color = vec3(0.68, 0.84, 1.00);
uniform vec3 ripple_warm : source_color = vec3(1.00, 0.80, 0.48);
uniform float ripple_energy : hint_range(0.1, 4.0) = 1.25;
uniform float ripple_opacity : hint_range(0.01, 1.0) = 0.44;

varying float v_age;
varying float v_tint_mix;

void vertex() {
	v_age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
	vec3 wp = MODEL_MATRIX[3].xyz;
	v_tint_mix = fract(sin(dot(wp.xz, vec2(27.13, 91.77))) * 43758.5453);
}

void fragment() {
	vec2 p = (UV - vec2(0.5)) * 2.0;
	float r = length(p);
	float age = clamp(v_age, 0.0, 1.0);

	// Expanding delicate liquid impact ring + subtle secondary wave + micro-crown
	float r1 = mix(0.06, 0.86, age);
	float w1 = mix(0.065, 0.035, age);
	float d1 = (r - r1) / max(w1, 0.01);
	float ring1 = exp(-(d1 * d1) * 4.4);

	float age2 = clamp((age - 0.16) / 0.84, 0.0, 1.0);
	float r2 = mix(0.04, 0.58, age2);
	float d2 = (r - r2) / 0.052;
	float ring2 = exp(-(d2 * d2) * 4.2) * smoothstep(0.0, 0.14, age2) * 0.44;

	float crown = exp(-(r * r) * 36.0) * (1.0 - smoothstep(0.0, 0.24, age)) * 0.65;

	float edge_mask = 1.0 - smoothstep(0.82, 0.98, r);
	float life_fade = smoothstep(0.0, 0.09, age) * (1.0 - age) * (1.0 - age * 0.72);

	float frag_depth = max(-VERTEX.z, 0.0);
	float dist_fade = smoothstep(1.4, 3.2, frag_depth) * (1.0 - smoothstep(16.0, 28.0, frag_depth));

	vec3 col = mix(max(ripple_cool, vec3(0.0)), max(ripple_warm, vec3(0.0)), v_tint_mix * 0.42);
	float shape = clamp((ring1 + ring2 + crown) * edge_mask, 0.0, 1.0);
	float alpha = clamp(shape * life_fade * dist_fade * ripple_opacity * COLOR.a, 0.0, 1.0);

	ALBEDO = col * max(ripple_energy, 0.0);
	ALPHA = alpha;
}
"""

const _SOFT_VAPOR_PUFF_SHADER_CODE: String = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 core_color : source_color = vec3(0.18, 0.44, 0.58);
uniform vec3 rim_color : source_color = vec3(0.68, 0.94, 1.00);
uniform float vapor_opacity : hint_range(0.01, 1.0) = 0.42;
uniform float vapor_energy : hint_range(0.1, 3.0) = 1.10;
uniform float soft_depth_fade : hint_range(0.1, 4.0) = 1.15;
uniform float swirl_speed : hint_range(0.0, 2.0) = 0.32;

varying float v_seed;
varying float v_age;

float _h12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float _vn2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(_h12(i), _h12(i + vec2(1.0, 0.0)), u.x),
		mix(_h12(i + vec2(0.0, 1.0)), _h12(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

float _puff_fbm(vec2 p) {
	float v = 0.65 * _vn2(p);
	v += 0.35 * _vn2(p * 2.13 + vec2(5.3, 11.7));
	return clamp(v, 0.0, 1.0);
}

void vertex() {
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	float sx = max(length(MODEL_MATRIX[0].xyz), 1e-4);
	float sy = max(length(MODEL_MATRIX[1].xyz), 1e-4);
	float ang = INSTANCE_CUSTOM.x;
	float ca = cos(ang);
	float sa = sin(ang);

	// Exact view-aligned rotated particle billboard preserving per-particle scale
	vec4 view_origin = VIEW_MATRIX * vec4(world_origin, 1.0);
	MODELVIEW_MATRIX = mat4(
		vec4(ca * sx, sa * sx, 0.0, 0.0),
		vec4(-sa * sy, ca * sy, 0.0, 0.0),
		vec4(0.0, 0.0, 1.0, 0.0),
		view_origin
	);

	v_seed = fract(sin(dot(world_origin.xz + vec2(ang * 3.1, INSTANCE_CUSTOM.z * 7.3), vec2(12.9898, 78.233))) * 43758.5453) * 19.0;
	v_age = clamp(INSTANCE_CUSTOM.y, 0.0, 1.0);
}

void fragment() {
	vec2 centered = (UV - vec2(0.5)) * 2.0;
	float r = length(centered);

	// Strict zero-before-border radial envelope eliminates any visible quad edges
	float radial = 1.0 - smoothstep(0.12, 0.95, r);
	float radial_sq = radial * radial;

	vec2 flow_uv = centered * 1.95 + vec2(v_seed, -TIME * swirl_speed + v_seed * 0.61);
	float fbm = _puff_fbm(flow_uv);
	float wisps = smoothstep(0.20, 0.84, fbm * 0.82 + radial * 0.38);

	// Reverse-Z soft scene-depth feathering (Godot 4.6 Vulkan Reverse-Z safe)
	float frag_depth = max(-VERTEX.z, 0.0);
	float cam_fade = smoothstep(0.75, 2.6, frag_depth);
	float depth_fade = 1.0;
	if (soft_depth_fade > 0.01) {
		float raw_depth = texture(depth_texture, SCREEN_UV).r;
		if (raw_depth > 1e-5) {
			vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
			vec4 view_scene = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
			if (abs(view_scene.w) > 1e-6) {
				view_scene.xyz /= view_scene.w;
				float scene_depth = -view_scene.z;
				depth_fade = clamp((scene_depth - frag_depth) / max(soft_depth_fade, 0.05), 0.0, 1.0);
			}
		}
	}

	// Soft top-and-rim volumetric scattering gradient
	float rim_factor = clamp((1.0 - UV.y) * 0.55 + (1.0 - radial) * 0.45 + fbm * 0.28, 0.0, 1.0);
	vec3 col = mix(max(core_color, vec3(0.0)), max(rim_color, vec3(0.0)), rim_factor);

	float alpha = clamp(radial_sq * wisps * cam_fade * depth_fade * vapor_opacity * COLOR.a, 0.0, 0.92);
	ALBEDO = col * max(vapor_energy, 0.0);
	ALPHA = alpha;
}
"""

const _CRYO_FOG_VOLUME_SHADER_CODE: String = """shader_type fog;

// Protocol: Boilermaker — Turbulent -196C LN2 Cryo-Fog Volumetric Shader
// Preserves exact 110x6.4x110m (55m radius) FogVolume bounds (T1_F09_01) while
// concentrating lush billowing cryo-vapor over the Engineering Fountain basin
// (r <= 20m) and tapering to wispy clear air (< 0.002) by r = 45..55m with an
// organic noise-warped top profile and strictly basin-confined icy cyan emission.

uniform float core_density : hint_range(0.01, 0.25) = 0.072;
uniform float terrace_density : hint_range(0.0, 0.12) = 0.022;
uniform float outer_whisper_density : hint_range(0.0, 0.01) = 0.0014;
uniform float core_radius_m : hint_range(8.0, 30.0) = 20.0;
uniform float outer_radius_m : hint_range(35.0, 60.0) = 54.0;
uniform float billow_speed : hint_range(0.0, 1.5) = 0.26;
uniform vec3 albedo_core : source_color = vec3(0.76, 0.93, 1.00);
uniform vec3 albedo_outer : source_color = vec3(0.56, 0.76, 0.90);
uniform vec3 emission_core : source_color = vec3(0.038, 0.21, 0.34);

float _hash13_f(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float _vnoise3_f(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	vec3 u = f * f * (3.0 - 2.0 * f);

	float n000 = _hash13_f(i + vec3(0.0, 0.0, 0.0));
	float n100 = _hash13_f(i + vec3(1.0, 0.0, 0.0));
	float n010 = _hash13_f(i + vec3(0.0, 1.0, 0.0));
	float n110 = _hash13_f(i + vec3(1.0, 1.0, 0.0));
	float n001 = _hash13_f(i + vec3(0.0, 0.0, 1.0));
	float n101 = _hash13_f(i + vec3(1.0, 0.0, 1.0));
	float n011 = _hash13_f(i + vec3(0.0, 1.0, 1.0));
	float n111 = _hash13_f(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, u.x);
	float nx10 = mix(n010, n110, u.x);
	float nx01 = mix(n001, n101, u.x);
	float nx11 = mix(n011, n111, u.x);
	float nxy0 = mix(nx00, nx10, u.y);
	float nxy1 = mix(nx01, nx11, u.y);
	return mix(nxy0, nxy1, u.z);
}

void fog() {
	// Horizontal radial distance in meters from FogVolume center (exact 55m cylinder)
	vec2 rel_xz = (UVW.xz - vec2(0.5)) * SIZE.xz;
	float r_m = length(rel_xz);
	float y_norm = clamp(UVW.y, 0.0, 1.0);
	float y_m = y_norm * SIZE.y;

	// Fast Froxel early-out strictly outside the outer cylinder or roof cap
	if (r_m >= outer_radius_m || y_m >= 5.85) {
		DENSITY = 0.0;
		ALBEDO = albedo_outer;
		EMISSION = vec3(0.0);
	} else {
		// Animated 3D billowing turbulence (ALU-light 1-octave 3D noise + harmonic detail for 128^3 froxels)
		vec3 drift_a = vec3(TIME * billow_speed * 0.92, -TIME * billow_speed * 0.45, TIME * billow_speed * 0.68);
		float n_billow = _vnoise3_f(WORLD_POSITION * 0.13 + drift_a);
		float n_detail = 0.5 + 0.5 * sin(WORLD_POSITION.x * 0.44 + TIME * billow_speed * 1.4) * cos(WORLD_POSITION.z * 0.41 - TIME * billow_speed * 1.1);
		float n_combined = clamp(n_billow * 0.72 + n_detail * 0.28, 0.0, 1.0);

		// Organic noise-warped top ceiling (Y = 0..5.2m near basin, lower outward -> ZERO flat cutoff line!)
		float base_ceiling_m = mix(4.75, 1.55, smoothstep(12.0, 38.0, r_m));
		float warped_ceiling_m = clamp(base_ceiling_m + (n_billow - 0.5) * 2.15 + (n_detail - 0.5) * 0.75, 0.45, 5.35);
		float vertical_fade = 1.0 - smoothstep(warped_ceiling_m * 0.32, warped_ceiling_m, y_m);
		float roof_guard = 1.0 - smoothstep(4.2, 5.75, y_m);
		float vertical_mask = clamp(vertical_fade * roof_guard, 0.0, 1.0);

		float r_warped = r_m + (n_billow - 0.5) * 5.2 + (n_detail - 0.5) * 2.4;
		float core_mask = 1.0 - smoothstep(core_radius_m * 0.42, core_radius_m + 3.0, r_warped);
		float terrace_mask = 1.0 - smoothstep(core_radius_m * 0.75, 36.0, r_warped);
		float outer_edge_fade = 1.0 - smoothstep(outer_radius_m - 11.0, outer_radius_m, r_m);
		float outer_whisper_mask = (1.0 - smoothstep(32.0, outer_radius_m, r_m)) * (0.30 + 0.70 * n_combined);

		float billow_sculpt = 0.48 + 0.96 * n_combined;
		float d_core = core_mask * max(core_density, 0.0) * billow_sculpt;
		float d_terrace = terrace_mask * max(terrace_density, 0.0) * (0.45 + 0.85 * n_billow);
		float d_outer = outer_whisper_mask * max(outer_whisper_density, 0.0);

		float final_density = clamp((d_core + d_terrace + d_outer) * vertical_mask * outer_edge_fade, 0.0, 0.18);

		// Subtle icy cyan emission STRICTLY inside dense basin heart (r < 17m, Y < 3.0m)
		float emit_radial = 1.0 - smoothstep(4.5, 16.5, r_m + (n_billow - 0.5) * 2.6);
		float emit_vertical = 1.0 - smoothstep(0.35, 2.95, y_m);
		float emit_density_gate = smoothstep(0.008, 0.048, final_density);
		vec3 final_emission = max(emission_core, vec3(0.0))
			* emit_radial
			* emit_vertical
			* emit_density_gate
			* (0.55 + 0.45 * n_detail);

		DENSITY = final_density;
		ALBEDO = mix(max(albedo_outer, vec3(0.0)), max(albedo_core, vec3(0.0)), clamp(core_mask, 0.0, 1.0));
		EMISSION = clamp(final_emission, vec3(0.0), vec3(2.0));
	}
}
"""


static func get_steam_hatch_positions() -> Dictionary:
	return _STEAM_HATCH_POSITIONS.duplicate(true)


static func build_atmosphere_fx(
	parent: Node = null,
	preset: int = 0,
	include_directional_lights: bool = true
) -> Node3D:
	var root := Node3D.new()
	root.name = "AtmosphereFXRoot"
	root.set_meta("atmosphere_preset", _sanitize_preset(preset))
	root.set_meta("rain_suppressed_underground", false)

	# Build shared RefCounted Shaders once per atmosphere root (zero static retention)
	var rain_shader := Shader.new()
	rain_shader.code = _RAIN_STREAK_SHADER_CODE
	var splash_shader := Shader.new()
	splash_shader.code = _SPLASH_RIPPLE_SHADER_CODE
	var vapor_shader := Shader.new()
	vapor_shader.code = _SOFT_VAPOR_PUFF_SHADER_CODE

	# 1. Noir Lighting Rig (optional HeroMoonLight + CityWarmHorizonRim + curated Accent Pools)
	var lighting_rig: Node3D = _build_lighting_rig(include_directional_lights)
	root.add_child(lighting_rig)

	# 2. Movable Rain Rig (SlantingRainStreaks + PuddleSplashRipples)
	var rain_rig: Node3D = _build_rain_rig(rain_shader, splash_shader)
	root.add_child(rain_rig)

	# 3. Engineering Fountain -196C LN2 Cryo Atmosphere (3 layered GPU plumes)
	var fountain_fx: Node3D = _build_fountain_cryo_fx(vapor_shader)
	root.add_child(fountain_fx)

	# 4. Steam Tunnel Grate Plumes (5 surface hatches + 1 subterranean HATCH_ANVIL at Y=-12m)
	var steam_fx: Node3D = _build_steam_tunnel_grate_fx(vapor_shader)
	root.add_child(steam_fx)

	apply_graphics_preset(root, preset)

	if parent != null and is_instance_valid(parent):
		parent.add_child(root)

	return root


static func upgrade_fountain_cryo_fog_volume(scene_root: Node) -> int:
	if scene_root == null or not is_instance_valid(scene_root):
		return 0

	var cryo_shader := Shader.new()
	cryo_shader.code = _CRYO_FOG_VOLUME_SHADER_CODE

	var upgraded_count: int = 0
	var stack: Array[Node] = [scene_root]

	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current == null or not is_instance_valid(current):
			continue

		if current is FogVolume and current.name == "CryoFogVolume":
			var fv: FogVolume = current as FogVolume
			# STRICT T1_F09_01 CONTRACT: Preserve exact size (110, 6.4, 110), position, and shape!
			var fog_mat := ShaderMaterial.new()
			fog_mat.shader = cryo_shader
			fog_mat.set_shader_parameter(&"core_density", 0.072)
			fog_mat.set_shader_parameter(&"terrace_density", 0.022)
			fog_mat.set_shader_parameter(&"outer_whisper_density", 0.0014)
			fog_mat.set_shader_parameter(&"core_radius_m", 20.0)
			fog_mat.set_shader_parameter(&"outer_radius_m", 54.0)
			fog_mat.set_shader_parameter(&"billow_speed", 0.26)
			fog_mat.set_shader_parameter(&"albedo_core", Color(0.76, 0.93, 1.00, 1.0))
			fog_mat.set_shader_parameter(&"albedo_outer", Color(0.56, 0.76, 0.90, 1.0))
			fog_mat.set_shader_parameter(&"emission_core", Color(0.038, 0.21, 0.34, 1.0))
			fv.material = fog_mat
			upgraded_count += 1
		elif current is OmniLight3D and current.name == "CryoBasinUplight":
			# Mildly tame harsh basin uplight spill without deleting or renaming any node
			var uplight: OmniLight3D = current as OmniLight3D
			if uplight.light_energy > 3.6:
				uplight.light_energy = 3.2
				uplight.light_volumetric_fog_energy = 1.6
				uplight.omni_range = 19.0
				uplight.omni_attenuation = 1.65

		var child_count: int = current.get_child_count()
		for i: int in range(child_count):
			stack.append(current.get_child(i))

	return upgraded_count


static func set_rain_anchor(atmo_root: Node, world_pos: Vector3) -> void:
	if atmo_root == null or not is_instance_valid(atmo_root):
		return
	if not world_pos.is_finite():
		return

	var rain_rig: Node3D = atmo_root.get_node_or_null("RainRig") as Node3D
	if rain_rig == null or not is_instance_valid(rain_rig):
		return

	var underground: bool = world_pos.y < SUBTERRANEAN_RAIN_CUTOFF_Y
	atmo_root.set_meta("rain_suppressed_underground", underground)

	var ground_anchor := Vector3(world_pos.x, 0.0, world_pos.z)
	if rain_rig.is_inside_tree():
		rain_rig.global_position = ground_anchor
	else:
		rain_rig.position = ground_anchor

	var streaks: GPUParticles3D = rain_rig.get_node_or_null("SlantingRainStreaks") as GPUParticles3D
	if streaks != null and is_instance_valid(streaks):
		streaks.position = Vector3(0.0, maxf(world_pos.y, 0.0), 0.0)
		streaks.emitting = (not underground) and streaks.amount_ratio > 0.01

	var splashes: GPUParticles3D = rain_rig.get_node_or_null("PuddleSplashRipples") as GPUParticles3D
	if splashes != null and is_instance_valid(splashes):
		splashes.position = Vector3(0.0, 0.04, 0.0)
		splashes.emitting = (not underground) and splashes.amount_ratio > 0.01


static func apply_graphics_preset(atmo_root: Node, preset: int) -> void:
	if atmo_root == null or not is_instance_valid(atmo_root):
		return

	var p: int = _sanitize_preset(preset)
	atmo_root.set_meta("atmosphere_preset", p)
	var underground: bool = bool(atmo_root.get_meta("rain_suppressed_underground", false))

	var rain_ratio: float = 1.0
	var splash_ratio: float = 1.0
	var vapor_ratio: float = 1.0
	var vol_fog_scale: float = 1.0
	var accent_energy_scale: float = 1.0

	match p:
		PRESET_RTX_ULTRA:
			rain_ratio = 1.0
			splash_ratio = 1.0
			vapor_ratio = 1.0
			vol_fog_scale = 1.0
			accent_energy_scale = 1.0
		PRESET_HIGH:
			rain_ratio = 560.0 / float(RAIN_STREAK_BASE_AMOUNT)
			splash_ratio = 140.0 / float(PUDDLE_SPLASH_BASE_AMOUNT)
			vapor_ratio = 0.65
			vol_fog_scale = 0.78
			accent_energy_scale = 0.90
		PRESET_LAPTOP:
			rain_ratio = 260.0 / float(RAIN_STREAK_BASE_AMOUNT)
			splash_ratio = 72.0 / float(PUDDLE_SPLASH_BASE_AMOUNT)
			vapor_ratio = 0.35
			vol_fog_scale = 0.0
			accent_energy_scale = 0.78

	# Scale RainRig particles
	var rain_rig: Node3D = atmo_root.get_node_or_null("RainRig") as Node3D
	if rain_rig != null and is_instance_valid(rain_rig):
		var streaks: GPUParticles3D = rain_rig.get_node_or_null("SlantingRainStreaks") as GPUParticles3D
		if streaks != null and is_instance_valid(streaks):
			streaks.amount_ratio = rain_ratio
			streaks.emitting = (not underground) and rain_ratio > 0.01
		var splashes: GPUParticles3D = rain_rig.get_node_or_null("PuddleSplashRipples") as GPUParticles3D
		if splashes != null and is_instance_valid(splashes):
			splashes.amount_ratio = splash_ratio
			splashes.emitting = (not underground) and splash_ratio > 0.01

	# Scale FountainCryoFX particles
	var fountain_fx: Node3D = atmo_root.get_node_or_null("FountainCryoFX") as Node3D
	if fountain_fx != null and is_instance_valid(fountain_fx):
		for child: Node in fountain_fx.get_children():
			if child is GPUParticles3D:
				var gp: GPUParticles3D = child as GPUParticles3D
				gp.amount_ratio = vapor_ratio
				gp.emitting = vapor_ratio > 0.01

	# Scale SteamTunnelGrateFX particles
	var steam_fx: Node3D = atmo_root.get_node_or_null("SteamTunnelGrateFX") as Node3D
	if steam_fx != null and is_instance_valid(steam_fx):
		for child: Node in steam_fx.get_children():
			if child is GPUParticles3D:
				var gp: GPUParticles3D = child as GPUParticles3D
				gp.amount_ratio = vapor_ratio
				gp.emitting = vapor_ratio > 0.01

	# Scale LightingRig directional shadows & volumetric light energies
	var lighting_rig: Node3D = atmo_root.get_node_or_null("LightingRig") as Node3D
	if lighting_rig != null and is_instance_valid(lighting_rig):
		var moon_light: DirectionalLight3D = lighting_rig.get_node_or_null("HeroMoonLight") as DirectionalLight3D
		if moon_light != null and is_instance_valid(moon_light):
			_apply_moon_light_preset(moon_light, p)

		var city_rim: DirectionalLight3D = lighting_rig.get_node_or_null("CityWarmHorizonRim") as DirectionalLight3D
		if city_rim != null and is_instance_valid(city_rim):
			var base_rim_vf: float = float(city_rim.get_meta("base_vol_fog_energy", 0.18))
			city_rim.light_volumetric_fog_energy = base_rim_vf * vol_fog_scale

		var accents: Node3D = lighting_rig.get_node_or_null("NoirAccentLights") as Node3D
		if accents != null and is_instance_valid(accents):
			for child: Node in accents.get_children():
				if child is OmniLight3D:
					var omni: OmniLight3D = child as OmniLight3D
					var base_e: float = float(omni.get_meta("base_light_energy", omni.light_energy))
					var base_vf: float = float(omni.get_meta("base_vol_fog_energy", omni.light_volumetric_fog_energy))
					omni.light_energy = base_e * accent_energy_scale
					omni.light_volumetric_fog_energy = base_vf * vol_fog_scale


# ==============================================================================
# Internal Builders
# ==============================================================================

static func _sanitize_preset(preset: int) -> int:
	if preset == PRESET_RTX_ULTRA or preset == PRESET_HIGH or preset == PRESET_LAPTOP:
		return preset
	return PRESET_RTX_ULTRA


static func _build_lighting_rig(include_directional_lights: bool) -> Node3D:
	var rig := Node3D.new()
	rig.name = "LightingRig"

	if include_directional_lights:
		# Sole shadow-casting silver-indigo moonlight aligned with storm_sky moon_dir
		# Tamed volumetric_fog_energy (0.42) prevents forward-Mie blue fog washout when looking South
		var moon := DirectionalLight3D.new()
		moon.name = "HeroMoonLight"
		moon.rotation_degrees = Vector3(-38.0, -32.0, 0.0)
		moon.light_color = Color(0.56, 0.72, 1.00, 1.0)
		moon.light_energy = 0.86
		moon.light_volumetric_fog_energy = 0.42
		moon.shadow_enabled = true
		moon.shadow_bias = 0.06
		moon.shadow_normal_bias = 1.5
		moon.set_meta("base_vol_fog_energy", 0.42)
		_apply_moon_light_preset(moon, PRESET_RTX_ULTRA)
		rig.add_child(moon)

		# Opposing non-shadow warm Old Gold / sodium amber urban horizon rim bounce
		var city_rim := DirectionalLight3D.new()
		city_rim.name = "CityWarmHorizonRim"
		city_rim.rotation_degrees = Vector3(-12.0, 148.0, 0.0)
		city_rim.light_color = Color(1.00, 0.68, 0.30, 1.0)
		city_rim.light_energy = 0.26
		city_rim.light_volumetric_fog_energy = 0.18
		city_rim.shadow_enabled = false
		city_rim.set_meta("base_vol_fog_energy", 0.18)
		rig.add_child(city_rim)

	# Curated non-shadow noir accent pools (Old Gold streetlamps + Hovde portico + localized Fountain rim)
	var accents := Node3D.new()
	accents.name = "NoirAccentLights"

	var gold_lamp := Color(1.00, 0.74, 0.28, 1.0)
	var amber_warm := Color(1.00, 0.78, 0.42, 1.0)
	var cryo_cyan := Color(0.14, 0.88, 1.00, 1.0)

	# Bell Tower Boss Plaza warm gold corner streetlamp pools
	_add_noir_accent_light(accents, "BossPlazaGold_NW", Vector3(-34.0, 5.4, -34.0), gold_lamp, 2.6, 3.2, 28.0, 1.45)
	_add_noir_accent_light(accents, "BossPlazaGold_NE", Vector3(34.0, 5.4, -34.0), gold_lamp, 2.6, 3.2, 28.0, 1.45)
	_add_noir_accent_light(accents, "BossPlazaGold_SW", Vector3(-34.0, 5.4, 34.0), gold_lamp, 2.6, 3.2, 28.0, 1.45)
	_add_noir_accent_light(accents, "BossPlazaGold_SE", Vector3(34.0, 5.4, 34.0), gold_lamp, 2.6, 3.2, 28.0, 1.45)

	# State St wet asphalt SSR reflection corridor pools
	_add_noir_accent_light(accents, "StateStGold_W", Vector3(-18.0, 5.4, 276.0), gold_lamp, 3.0, 3.5, 30.0, 1.40)
	_add_noir_accent_light(accents, "StateStGold_C1", Vector3(12.0, 5.4, 294.0), gold_lamp, 3.0, 3.5, 30.0, 1.40)
	_add_noir_accent_light(accents, "StateStGold_C2", Vector3(42.0, 5.4, 276.0), gold_lamp, 3.0, 3.5, 30.0, 1.40)
	_add_noir_accent_light(accents, "StateStGold_E", Vector3(72.0, 5.4, 294.0), gold_lamp, 3.0, 3.5, 30.0, 1.40)

	# Hovde Hall limestone portico architectural uplight + Engineering Mall warm framing lamp
	_add_noir_accent_light(accents, "HovdePorticoWarmWash", Vector3(-8.0, 5.8, -135.0), amber_warm, 2.5, 2.8, 24.0, 1.50)
	_add_noir_accent_light(accents, "EngMallWarmApproach", Vector3(20.0, 5.4, -128.0), gold_lamp, 2.4, 2.9, 25.0, 1.48)

	# Soft localized cyan rim glow strictly confined inside Engineering Fountain basin
	_add_noir_accent_light(accents, "FountainBasinCyanRim", FOUNTAIN_CENTER + Vector3(0.0, 1.9, 0.0), cryo_cyan, 2.5, 3.0, 15.5, 1.85)

	rig.add_child(accents)
	return rig


static func _add_noir_accent_light(
	parent: Node3D,
	light_name: String,
	pos: Vector3,
	col: Color,
	energy: float,
	vol_fog_energy: float,
	radius_m: float,
	attenuation: float
) -> void:
	var omni := OmniLight3D.new()
	omni.name = light_name
	omni.position = pos
	omni.light_color = col
	omni.light_energy = energy
	omni.light_volumetric_fog_energy = vol_fog_energy
	omni.omni_range = radius_m
	omni.omni_attenuation = attenuation
	omni.shadow_enabled = false
	omni.distance_fade_enabled = true
	omni.distance_fade_begin = 95.0
	omni.distance_fade_length = 40.0
	omni.set_meta("base_light_energy", energy)
	omni.set_meta("base_vol_fog_energy", vol_fog_energy)
	parent.add_child(omni)


static func _apply_moon_light_preset(moon: DirectionalLight3D, preset: int) -> void:
	moon.shadow_enabled = true
	var base_vf: float = float(moon.get_meta("base_vol_fog_energy", 0.42))
	match preset:
		PRESET_RTX_ULTRA:
			moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			moon.directional_shadow_max_distance = 320.0
			moon.directional_shadow_blend_splits = true
			moon.directional_shadow_fade_start = 0.85
			moon.directional_shadow_split_1 = 0.08
			moon.directional_shadow_split_2 = 0.22
			moon.directional_shadow_split_3 = 0.52
			moon.shadow_blur = 1.25
			moon.light_volumetric_fog_energy = base_vf
		PRESET_HIGH:
			moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			moon.directional_shadow_max_distance = 220.0
			moon.directional_shadow_blend_splits = true
			moon.directional_shadow_fade_start = 0.80
			moon.directional_shadow_split_1 = 0.10
			moon.directional_shadow_split_2 = 0.25
			moon.directional_shadow_split_3 = 0.55
			moon.shadow_blur = 1.0
			moon.light_volumetric_fog_energy = base_vf * 0.78
		PRESET_LAPTOP:
			moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			moon.directional_shadow_max_distance = 140.0
			moon.directional_shadow_blend_splits = false
			moon.directional_shadow_fade_start = 0.75
			moon.directional_shadow_split_1 = 0.25
			moon.shadow_blur = 0.8
			moon.light_volumetric_fog_energy = 0.0


static func _build_rain_rig(rain_shader: Shader, splash_shader: Shader) -> Node3D:
	var rig := Node3D.new()
	rig.name = "RainRig"

	# 1. SlantingRainStreaks (960 Ultra / 560 High / 260 Laptop, preprocess=1.2s for instant Frame 1 density)
	var streaks := GPUParticles3D.new()
	streaks.name = "SlantingRainStreaks"
	streaks.amount = RAIN_STREAK_BASE_AMOUNT
	streaks.lifetime = 0.85
	streaks.preprocess = 1.2
	streaks.fixed_fps = 30
	streaks.local_coords = false
	streaks.emitting = true
	streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	streaks.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	streaks.visibility_aabb = AABB(Vector3(-35.0, -5.0, -35.0), Vector3(70.0, 35.0, 70.0))

	var streak_proc := ParticleProcessMaterial.new()
	streak_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	streak_proc.emission_box_extents = Vector3(28.0, 1.5, 28.0)
	streak_proc.emission_shape_offset = Vector3(0.0, 22.0, 0.0)
	streak_proc.direction = Vector3(0.14, -1.0, 0.07)
	streak_proc.spread = 3.5
	streak_proc.initial_velocity_min = 24.0
	streak_proc.initial_velocity_max = 31.0
	streak_proc.gravity = Vector3(1.8, -11.0, 0.9)
	streak_proc.particle_flag_align_y = true
	streak_proc.scale_min = 0.85
	streak_proc.scale_max = 1.35
	streak_proc.color = Color(1.0, 1.0, 1.0, 1.0)
	streak_proc.color_ramp = _make_alpha_ramp(0.0, 1.0, 0.85, 0.0, 0.08, 0.82)
	streaks.process_material = streak_proc

	var streak_mat := ShaderMaterial.new()
	streak_mat.shader = rain_shader
	streak_mat.set_shader_parameter(&"cool_tint", Color(0.62, 0.80, 1.00, 1.0))
	streak_mat.set_shader_parameter(&"warm_tint", Color(1.00, 0.78, 0.42, 1.0))
	streak_mat.set_shader_parameter(&"streak_energy", 1.38)
	streak_mat.set_shader_parameter(&"streak_opacity", 0.40)

	var streak_quad := QuadMesh.new()
	streak_quad.size = Vector2(0.028, 1.15)
	streak_quad.material = streak_mat
	streaks.draw_pass_1 = streak_quad
	rig.add_child(streaks)

	# 2. PuddleSplashRipples (240 Ultra / 140 High / 72 Laptop, ground plane Y = +0.04m)
	var splashes := GPUParticles3D.new()
	splashes.name = "PuddleSplashRipples"
	splashes.position = Vector3(0.0, 0.04, 0.0)
	splashes.amount = PUDDLE_SPLASH_BASE_AMOUNT
	splashes.lifetime = 0.55
	splashes.preprocess = 0.8
	splashes.fixed_fps = 30
	splashes.local_coords = false
	splashes.emitting = true
	splashes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	splashes.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	splashes.visibility_aabb = AABB(Vector3(-30.0, -2.0, -30.0), Vector3(60.0, 5.0, 60.0))

	var splash_proc := ParticleProcessMaterial.new()
	splash_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	splash_proc.emission_box_extents = Vector3(24.0, 0.01, 24.0)
	splash_proc.gravity = Vector3.ZERO
	splash_proc.initial_velocity_min = 0.0
	splash_proc.initial_velocity_max = 0.0
	splash_proc.scale_min = 0.75
	splash_proc.scale_max = 1.45
	splash_proc.color = Color(1.0, 1.0, 1.0, 1.0)
	splashes.process_material = splash_proc

	var splash_mat := ShaderMaterial.new()
	splash_mat.shader = splash_shader
	splash_mat.set_shader_parameter(&"ripple_cool", Color(0.68, 0.84, 1.00, 1.0))
	splash_mat.set_shader_parameter(&"ripple_warm", Color(1.00, 0.80, 0.48, 1.0))
	splash_mat.set_shader_parameter(&"ripple_energy", 1.05)
	splash_mat.set_shader_parameter(&"ripple_opacity", 0.24)

	var splash_plane := PlaneMesh.new()
	splash_plane.size = Vector2(0.42, 0.42)
	splash_plane.material = splash_mat
	splashes.draw_pass_1 = splash_plane
	rig.add_child(splashes)

	return rig


static func _build_fountain_cryo_fx(vapor_shader: Shader) -> Node3D:
	var fx := Node3D.new()
	fx.name = "FountainCryoFX"
	fx.position = FOUNTAIN_CENTER

	# 1. CryoBillowPlumes (136 Ultra, preprocess=3.0s, r=2..16m, Y=0.4..5.5m)
	var billow := GPUParticles3D.new()
	billow.name = "CryoBillowPlumes"
	billow.position = Vector3(0.0, 0.85, 0.0)
	billow.amount = CRYO_BILLOW_BASE_AMOUNT
	billow.lifetime = 5.2
	billow.preprocess = 3.0
	billow.fixed_fps = 30
	billow.local_coords = true
	billow.emitting = true
	billow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	billow.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	billow.visibility_aabb = AABB(Vector3(-22.0, -1.5, -22.0), Vector3(44.0, 10.0, 44.0))

	var billow_proc := ParticleProcessMaterial.new()
	billow_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	billow_proc.emission_ring_radius = 13.5
	billow_proc.emission_ring_inner_radius = 2.5
	billow_proc.emission_ring_height = 0.85
	billow_proc.emission_ring_axis = Vector3(0.0, 1.0, 0.0)
	billow_proc.direction = Vector3(0.0, 1.0, 0.0)
	billow_proc.spread = 38.0
	billow_proc.initial_velocity_min = 0.55
	billow_proc.initial_velocity_max = 1.35
	billow_proc.radial_velocity_min = 0.35
	billow_proc.radial_velocity_max = 0.95
	billow_proc.gravity = Vector3(0.14, -0.18, 0.08)
	billow_proc.angle_min = -180.0
	billow_proc.angle_max = 180.0
	billow_proc.angular_velocity_min = -16.0
	billow_proc.angular_velocity_max = 16.0
	billow_proc.scale_min = 1.05
	billow_proc.scale_max = 1.65
	billow_proc.scale_curve = _make_grow_curve(0.38, 0.88, 1.0)
	billow_proc.color_ramp = _make_alpha_ramp(0.0, 0.92, 0.68, 0.0, 0.22, 0.68)
	billow.process_material = billow_proc

	var billow_quad := QuadMesh.new()
	billow_quad.size = Vector2(3.6, 3.6)
	billow_quad.material = _make_vapor_material(
		vapor_shader,
		Color(0.14, 0.42, 0.58, 1.0),
		Color(0.70, 0.95, 1.00, 1.0),
		0.40,
		1.08,
		1.25,
		0.28
	)
	billow.draw_pass_1 = billow_quad
	fx.add_child(billow)

	# 2. CryoJetVapor (92 Ultra, preprocess=2.0s, central 10m geyser mist Y=2.8..11.5m)
	var jet := GPUParticles3D.new()
	jet.name = "CryoJetVapor"
	jet.position = Vector3(0.0, 2.85, 0.0)
	jet.amount = CRYO_JET_BASE_AMOUNT
	jet.lifetime = 2.6
	jet.preprocess = 2.0
	jet.fixed_fps = 30
	jet.local_coords = true
	jet.emitting = true
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	jet.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	jet.visibility_aabb = AABB(Vector3(-7.0, -0.5, -7.0), Vector3(14.0, 12.5, 14.0))

	var jet_proc := ParticleProcessMaterial.new()
	jet_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	jet_proc.emission_sphere_radius = 0.65
	jet_proc.direction = Vector3(0.0, 1.0, 0.0)
	jet_proc.spread = 14.0
	jet_proc.initial_velocity_min = 3.6
	jet_proc.initial_velocity_max = 5.2
	jet_proc.damping_min = 0.35
	jet_proc.damping_max = 0.75
	jet_proc.gravity = Vector3(0.18, -1.55, 0.10)
	jet_proc.angle_min = -180.0
	jet_proc.angle_max = 180.0
	jet_proc.angular_velocity_min = -24.0
	jet_proc.angular_velocity_max = 24.0
	jet_proc.scale_min = 0.90
	jet_proc.scale_max = 1.50
	jet_proc.scale_curve = _make_grow_curve(0.28, 0.80, 1.0)
	jet_proc.color_ramp = _make_alpha_ramp(0.0, 0.95, 0.65, 0.0, 0.16, 0.72)
	jet.process_material = jet_proc

	var jet_quad := QuadMesh.new()
	jet_quad.size = Vector2(2.3, 2.3)
	jet_quad.material = _make_vapor_material(
		vapor_shader,
		Color(0.26, 0.62, 0.78, 1.0),
		Color(0.84, 0.98, 1.00, 1.0),
		0.46,
		1.20,
		0.90,
		0.45
	)
	jet.draw_pass_1 = jet_quad
	fx.add_child(jet)

	# 3. GroundCryoDrift (84 Ultra, preprocess=2.5s, low terrace tendrils Y=0.25..1.6m, r=11..23m)
	var drift := GPUParticles3D.new()
	drift.name = "GroundCryoDrift"
	drift.position = Vector3(0.0, 0.62, 0.0)
	drift.amount = CRYO_DRIFT_BASE_AMOUNT
	drift.lifetime = 6.5
	drift.preprocess = 2.5
	drift.fixed_fps = 30
	drift.local_coords = true
	drift.emitting = true
	drift.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	drift.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	drift.visibility_aabb = AABB(Vector3(-28.0, -1.0, -28.0), Vector3(56.0, 4.5, 56.0))

	var drift_proc := ParticleProcessMaterial.new()
	drift_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	drift_proc.emission_ring_radius = 17.5
	drift_proc.emission_ring_inner_radius = 11.0
	drift_proc.emission_ring_height = 0.42
	drift_proc.emission_ring_axis = Vector3(0.0, 1.0, 0.0)
	drift_proc.direction = Vector3(0.0, 0.25, 0.0)
	drift_proc.spread = 28.0
	drift_proc.initial_velocity_min = 0.15
	drift_proc.initial_velocity_max = 0.40
	drift_proc.radial_velocity_min = 0.50
	drift_proc.radial_velocity_max = 1.10
	drift_proc.tangential_accel_min = 0.14
	drift_proc.tangential_accel_max = 0.34
	drift_proc.gravity = Vector3(0.18, -0.07, 0.10)
	drift_proc.angle_min = -180.0
	drift_proc.angle_max = 180.0
	drift_proc.angular_velocity_min = -10.0
	drift_proc.angular_velocity_max = 10.0
	drift_proc.scale_min = 1.0
	drift_proc.scale_max = 1.55
	drift_proc.scale_curve = _make_grow_curve(0.45, 0.90, 1.0)
	drift_proc.color_ramp = _make_alpha_ramp(0.0, 0.78, 0.56, 0.0, 0.24, 0.68)
	drift.process_material = drift_proc

	var drift_quad := QuadMesh.new()
	drift_quad.size = Vector2(4.4, 2.4)
	drift_quad.material = _make_vapor_material(
		vapor_shader,
		Color(0.16, 0.38, 0.52, 1.0),
		Color(0.60, 0.88, 0.98, 1.0),
		0.28,
		1.00,
		1.35,
		0.22
	)
	drift.draw_pass_1 = drift_quad
	fx.add_child(drift)

	return fx


static func _build_steam_tunnel_grate_fx(vapor_shader: Shader) -> Node3D:
	var fx := Node3D.new()
	fx.name = "SteamTunnelGrateFX"

	var surface_mat: ShaderMaterial = _make_vapor_material(
		vapor_shader,
		Color(0.44, 0.48, 0.56, 1.0),
		Color(1.00, 0.84, 0.56, 1.0),
		0.36,
		1.12,
		0.95,
		0.34
	)
	var tunnel_mat: ShaderMaterial = _make_vapor_material(
		vapor_shader,
		Color(0.36, 0.46, 0.54, 1.0),
		Color(0.76, 0.88, 0.96, 1.0),
		0.34,
		1.02,
		0.85,
		0.28
	)

	var surface_quad := QuadMesh.new()
	surface_quad.size = Vector2(2.0, 2.0)
	surface_quad.material = surface_mat

	var tunnel_quad := QuadMesh.new()
	tunnel_quad.size = Vector2(1.85, 1.85)
	tunnel_quad.material = tunnel_mat

	var hatch_keys: Array = _STEAM_HATCH_POSITIONS.keys()
	for key_var: Variant in hatch_keys:
		var hatch_id: StringName = key_var as StringName
		var pos: Vector3 = _STEAM_HATCH_POSITIONS[hatch_id]
		var is_subterranean: bool = pos.y < SUBTERRANEAN_RAIN_CUTOFF_Y

		var plume := GPUParticles3D.new()
		plume.name = ("SteamTunnelPlume_" if is_subterranean else "SteamGratePlume_") + String(hatch_id)
		plume.position = pos + Vector3(0.0, 0.14, 0.0)
		plume.amount = STEAM_GRATE_BASE_AMOUNT
		plume.lifetime = 3.8 if is_subterranean else 4.2
		plume.preprocess = 2.5
		plume.fixed_fps = 30
		plume.local_coords = true
		plume.emitting = true
		plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plume.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		plume.visibility_aabb = AABB(Vector3(-4.5, -0.5, -4.5), Vector3(9.0, 9.0, 9.0))

		var proc := ParticleProcessMaterial.new()
		proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		proc.emission_box_extents = Vector3(0.65, 0.08, 0.65)
		proc.direction = Vector3(0.12, 1.0, 0.08) if not is_subterranean else Vector3(0.04, 1.0, 0.02)
		proc.spread = 22.0
		proc.initial_velocity_min = 0.85 if is_subterranean else 1.15
		proc.initial_velocity_max = 1.45 if is_subterranean else 1.95
		proc.damping_min = 0.18
		proc.damping_max = 0.36
		proc.gravity = Vector3(0.28, 0.08, 0.16) if not is_subterranean else Vector3(0.06, 0.04, 0.04)
		proc.angle_min = -180.0
		proc.angle_max = 180.0
		proc.angular_velocity_min = -18.0
		proc.angular_velocity_max = 18.0
		proc.scale_min = 0.85
		proc.scale_max = 1.45
		proc.scale_curve = _make_grow_curve(0.32, 0.82, 1.0)
		proc.color_ramp = _make_alpha_ramp(0.0, 0.90, 0.60, 0.0, 0.18, 0.66)
		plume.process_material = proc

		plume.draw_pass_1 = tunnel_quad if is_subterranean else surface_quad
		fx.add_child(plume)

	return fx


static func _make_vapor_material(
	vapor_shader: Shader,
	core_col: Color,
	rim_col: Color,
	opacity: float,
	energy: float,
	depth_fade: float,
	swirl: float
) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = vapor_shader
	mat.set_shader_parameter(&"core_color", core_col)
	mat.set_shader_parameter(&"rim_color", rim_col)
	mat.set_shader_parameter(&"vapor_opacity", opacity)
	mat.set_shader_parameter(&"vapor_energy", energy)
	mat.set_shader_parameter(&"soft_depth_fade", depth_fade)
	mat.set_shader_parameter(&"swirl_speed", swirl)
	return mat


static func _make_grow_curve(start_v: float, mid_v: float, end_v: float) -> CurveTexture:
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, clampf(start_v, 0.0, 1.0)))
	curve.add_point(Vector2(0.55, clampf(mid_v, 0.0, 1.0)))
	curve.add_point(Vector2(1.0, clampf(end_v, 0.0, 1.0)))
	var tex := CurveTexture.new()
	tex.width = 64
	tex.curve = curve
	return tex


static func _make_alpha_ramp(
	a0: float,
	a1: float,
	a2: float,
	a3: float,
	t1: float,
	t2: float
) -> GradientTexture1D:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, t1, t2, 1.0])
	grad.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, clampf(a0, 0.0, 1.0)),
		Color(1.0, 1.0, 1.0, clampf(a1, 0.0, 1.0)),
		Color(1.0, 1.0, 1.0, clampf(a2, 0.0, 1.0)),
		Color(1.0, 1.0, 1.0, clampf(a3, 0.0, 1.0)),
	])
	var tex := GradientTexture1D.new()
	tex.width = 64
	tex.gradient = grad
	return tex
