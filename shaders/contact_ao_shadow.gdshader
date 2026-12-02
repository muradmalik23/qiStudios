shader_type spatial;
render_mode blend_mul, depth_draw_never, cull_back, unshaded, fog_disabled;

// Protocol: Boilermaker — Zero-Texture Analytic Contact AO Grounding Shadow Shader
// blend_mul + fog_disabled fading smoothly to vec3(1.0) identity at quad edges & distance.
// Kept strictly outside MaterialLibrary.get_shader_paths() / validate_all_shaders() (7-shader E2E lock).

// Fallback used by single-mesh vehicle underbody quads (when INSTANCE_CUSTOM == vec4(0.0));
// MultiMeshInstance3D props override via use_custom_data = true (INSTANCE_CUSTOM.r > 0.001).
uniform vec4 default_ao = vec4(0.86, 0.14, 0.68, 0.0);

varying vec4 v_custom;

void vertex() {
	// INSTANCE_CUSTOM: R = opacity strength [0..1], G = roundness (0=rounded rect, 1=ellipse), B = core tightness [0.2..0.8]
	v_custom = INSTANCE_CUSTOM;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0; // [-1, +1]^2
	bool has_inst = (v_custom.r > 0.001);
	float strength = clamp(has_inst ? v_custom.r : default_ao.r, 0.0, 0.92);
	float roundness = clamp(has_inst ? v_custom.g : default_ao.g, 0.0, 1.0);
	float core_tight = clamp(has_inst ? v_custom.b : default_ao.b, 0.15, 0.85);

	// Smoothly interpolates between tight chassis rounded-rectangle SDF (cars/benches/planters) and circular ellipse SDF (poles/peds/trees)
	float r_corner = mix(0.28, 0.98, roundness);
	vec2 b = vec2(1.0 - r_corner);
	vec2 q = abs(p) - b;
	float sd_box = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r_corner;
	float sd_circ = length(p) - 1.0;
	float sd = mix(sd_box, sd_circ, roundness); // <= 0 inside footprint, 0 at quad edge

	// Dual-stage contact AO: dark inner contact core + soft ambient penumbra tapering smoothly to 0 before quad edge
	float penumbra = 1.0 - smoothstep(-0.72, -0.02, sd);
	float core = 1.0 - smoothstep(-0.92, -0.24, sd);
	float mask = clamp(penumbra * 0.58 + core * core_tight * 0.62, 0.0, 1.0);
	mask *= mask;

	// Analytical distance fade -> exact vec3(1.0) identity in mid/far fog (zero distant dark rectangles!)
	float view_d = max(-VERTEX.z, 0.0);
	float dist_fade = 1.0 - smoothstep(68.0, 128.0, view_d);

	vec3 shadow_tint = vec3(0.08, 0.10, 0.14); // Cool wet midnight AO (never crushed pure black)
	ALBEDO = mix(vec3(1.0), shadow_tint, mask * strength * dist_fade);
}
