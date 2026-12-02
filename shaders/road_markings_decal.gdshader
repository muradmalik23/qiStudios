shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Protocol: Boilermaker — Weathered Thermoplastic Road Markings & Crosswalk Decal Shader
// Synchronizes rain darkening, wheel-rut scuffing, and standing puddles with wet_asphalt.gdshader.
// Kept strictly outside MaterialLibrary.get_shader_paths() / validate_all_shaders() (7-shader E2E lock).

global uniform float global_rain_wetness;

uniform vec3 paint_color : source_color = vec3(0.84, 0.85, 0.86);
uniform float puddle_coverage : hint_range(0.0, 1.0) = 0.58;

varying vec3 v_world_pos;
varying vec3 v_view_up;
varying vec4 v_vert_color;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len = length(v);
	return (len > 1e-5) ? (v / len) : fallback;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3((p + vec2(17.13, 31.71)).xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_view_up = safe_normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
	v_vert_color = COLOR;
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	float wet = clamp(global_rain_wetness, 0.0, 1.0);
	float cov = clamp(puddle_coverage, 0.0, 1.0);

	// Thermoplastic edge bevel + tire-rut wear scuffing (v_vert_color.r lower inside wheel tracks)
	float edge_u = min(UV.x, 1.0 - UV.x);
	float edge_v = min(UV.y, 1.0 - UV.y);
	float edge_chip = smoothstep(0.01, 0.08, min(edge_u, edge_v));
	float wear_n = noise2d(wp * 3.8) * 0.65 + noise2d(wp * 14.0) * 0.35;
	float tire_wear = clamp(v_vert_color.r, 0.25, 1.0);
	float intact = smoothstep(0.28, 0.62, wear_n * tire_wear + edge_chip * 0.22);
	if (intact < 0.08) {
		discard;
	}

	// Synchronized macro puddle field matching wet_asphalt.gdshader so puddles flow seamlessly across stripes
	float macro_a = noise2d(wp * 0.24 + vec2(3.7, 9.1));
	float macro_b = noise2d(wp * 0.09 + vec2(19.7, 8.3));
	vec2 p_warp = vec2(macro_a - 0.5, macro_b - 0.5) * 3.6;
	float p_field = noise2d((wp + p_warp) * 0.11) * 0.58 + noise2d((wp + p_warp * 0.5) * 0.29) * 0.28 + macro_a * 0.14;
	float threshold = mix(1.06, 0.74 - cov * 0.40, wet);
	float puddle = smoothstep(threshold - 0.04, threshold + 0.04, p_field) * smoothstep(0.0, 0.05, wet);

	// Low-porosity weathered thermoplastic paint with damp darkening & grime in tire ruts
	float grime = mix(0.68, 1.0, tire_wear) * mix(0.86, 1.0, wear_n);
	vec3 col = paint_color * grime * mix(1.0, 0.76, wet * 0.7 + puddle * 0.3);
	col = pow(max(col, vec3(0.001)), vec3(1.0 + 0.06 * wet));

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(mix(mix(0.60, 0.26, wet), 0.020, puddle), 0.018, 0.85);
	SPECULAR = mix(0.46, 0.28, puddle);
	CLEARCOAT = wet * 0.55 * (1.0 - puddle);
	CLEARCOAT_ROUGHNESS = 0.09;
	METALLIC = 0.0;
	ALPHA = clamp(intact * 0.94, 0.0, 1.0);
	ALPHA_SCISSOR_THRESHOLD = 0.22;
	NORMAL = safe_normalize(mix(NORMAL, v_view_up, puddle * 0.95), v_view_up);
}
