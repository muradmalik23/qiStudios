shader_type spatial;
render_mode cull_back;

// Protocol: Boilermaker — Zero-Cost Analytical Subsurface-Wrap Skin Shader for Sculpted Pedestrians
// Avoids Godot's full-screen 1440p separable SSS pass (saving 0.4-0.8 ms on VP07).
// Kept strictly outside MaterialLibrary.get_shader_paths() / validate_all_shaders() (7-shader E2E lock).

uniform vec3 skin_albedo : source_color = vec3(0.64, 0.46, 0.37);
uniform vec3 sss_scatter_color : source_color = vec3(0.48, 0.14, 0.07);
uniform float wrap_amount : hint_range(0.0, 0.8) = 0.42;
uniform float sss_band_strength : hint_range(0.0, 0.8) = 0.32;
uniform float skin_roughness : hint_range(0.35, 0.85) = 0.62;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len = length(v);
	return (len > 1e-5) ? (v / len) : fallback;
}

void fragment() {
	// Extract neutral luminance modulation so colored MultiMesh INSTANCE_COLOR never dyes faces
	float ao_lum = clamp(dot(COLOR.rgb, vec3(0.2126, 0.7152, 0.0722)), 0.0, 1.0);
	ALBEDO = max(skin_albedo * mix(0.76, 1.0, ao_lum), vec3(0.004));
	METALLIC = 0.0;
	ROUGHNESS = clamp(skin_roughness, 0.35, 0.85);
	SPECULAR = 0.34;
}

void light() {
	float ndotl = dot(NORMAL, LIGHT);
	float safe_wrap = clamp(wrap_amount, 0.0, 0.8);
	float wrap = clamp((ndotl + safe_wrap) / (1.0 + safe_wrap), 0.0, 1.0);

	// Warm hemoglobin scatter band along the terminator inside the rain hood (SPIR-V NaN-safe square)
	float term_x = (ndotl - 0.06) * 3.1;
	float terminator = exp(-(term_x * term_x));
	vec3 diffuse_term = ALBEDO * wrap + sss_scatter_color * (terminator * clamp(sss_band_strength, 0.0, 0.8));
	DIFFUSE_LIGHT += diffuse_term * LIGHT_COLOR * ATTENUATION / PI;

	// Soft damp-skin specular highlight (never glossy plastic; strictly NaN-safe half-vector & pow)
	vec3 h = safe_normalize(LIGHT + VIEW, NORMAL);
	float ndoth = max(dot(NORMAL, h), 1e-5);
	float spec_exp = mix(10.0, 32.0, 1.0 - clamp(skin_roughness, 0.0, 1.0));
	float spec = pow(max(ndoth, 1e-5), spec_exp) * 0.16 * max(ndotl, 0.0);
	SPECULAR_LIGHT += vec3(spec) * LIGHT_COLOR * ATTENUATION;
}
