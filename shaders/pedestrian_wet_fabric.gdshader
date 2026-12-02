shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Protocol: Boilermaker — Wet-Fabric Rain Sheen Shader for Sculpted Pedestrians
// Shares cleanly across Surface 0 (use_vertex_color = true, tinted coats/umbrellas)
// and Surface 1 (use_vertex_color = false, base_tint = dark charcoal trousers/boots/gear).
// Kept strictly outside MaterialLibrary.get_shader_paths() / validate_all_shaders() (7-shader E2E lock).

global uniform float global_rain_wetness;

uniform vec3 base_tint : source_color = vec3(1.0, 1.0, 1.0);
uniform bool use_vertex_color = true;
uniform float base_roughness : hint_range(0.2, 0.95) = 0.82;
uniform float wet_roughness : hint_range(0.12, 0.80) = 0.58;
uniform float clearcoat_strength : hint_range(0.0, 1.0) = 0.16;
uniform float fabric_grain_scale : hint_range(40.0, 300.0) = 165.0;

varying vec3 v_world_normal;
varying vec3 v_local_pos;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len = length(v);
	return (len > 1e-5) ? (v / len) : fallback;
}

float _hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	v_world_normal = safe_normalize(MODEL_NORMAL_MATRIX * NORMAL, vec3(0.0, 1.0, 0.0));
	v_local_pos = VERTEX;
}

void fragment() {
	vec3 wn = safe_normalize(v_world_normal, vec3(0.0, 1.0, 0.0));
	float wetness = clamp(global_rain_wetness, 0.0, 1.0);

	// Upward-facing rain exposure (hood crown, shoulders, umbrella canopy dome, boot toes)
	float rain_up = smoothstep(0.12, 0.82, wn.y) * wetness;

	// Subtle woven nylon/parka micro-grain breakup (zero flat plastic!)
	vec2 g_uv = (v_local_pos.xz + v_local_pos.xy) * fabric_grain_scale;
	float weave = 0.5 + 0.5 * sin(g_uv.x) * cos(g_uv.y);
	float micro_var = (_hash12(floor(g_uv * 0.35)) - 0.5) * 0.08 + (weave - 0.5) * 0.05;

	// Porous wet-fabric darkening + matte-wet roughness (~0.55-0.65) with subtle wet-shoulder sheen only
	vec3 base_col = use_vertex_color ? (base_tint * COLOR.rgb) : base_tint;
	ALBEDO = max(base_col * mix(1.0, 0.74, rain_up), vec3(0.004));
	METALLIC = 0.0;
	SPECULAR = mix(0.20, 0.30, rain_up);
	ROUGHNESS = clamp(mix(base_roughness, max(wet_roughness, 0.46), rain_up) + micro_var, 0.44, 0.94);
	CLEARCOAT = rain_up * min(clearcoat_strength, 0.22);
	CLEARCOAT_ROUGHNESS = clamp(0.38 + micro_var * 0.4, 0.32, 0.54);
}
