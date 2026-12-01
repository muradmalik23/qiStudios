shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 holo_primary : source_color = vec4(1.00, 0.74, 0.14, 0.85);
uniform vec4 holo_secondary : source_color = vec4(0.15, 0.88, 1.00, 0.85);
uniform float fresnel_power : hint_range(0.5, 8.0) = 2.6;
uniform float scanline_density : hint_range(10.0, 240.0) = 85.0;
uniform float glitch_rate : hint_range(0.0, 1.0) = 0.25;
uniform float contact_glow_width : hint_range(0.05, 2.0) = 0.45;
uniform float hdr_boost : hint_range(1.0, 10.0) = 3.6;

varying vec3 v_world_pos;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

void vertex() {
	float safe_glitch = clamp(glitch_rate, 0.0, 1.0);
	if (safe_glitch > 0.001) {
		float tick = floor(TIME * 18.0);
		float band = floor(VERTEX.y * 9.0 + tick * 0.37);
		float burst = step(1.0 - safe_glitch * 0.18, hash11(tick * 13.7)) * step(0.72, hash11(band + tick));
		float jitter = (hash11(band * 3.1 + tick) - 0.5) * 0.16 * burst;
		VERTEX.x += jitter;
	}
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float n_len = length(NORMAL);
	vec3 n_dir = n_len > 1e-5 ? NORMAL / n_len : vec3(0.0, 0.0, 1.0);
	float v_len = length(VIEW);
	vec3 v_dir = v_len > 1e-5 ? VIEW / v_len : vec3(0.0, 0.0, 1.0);

	// Backface-safe Schlick Fresnel rim (cull_disabled)
	float ndotv = clamp(abs(dot(n_dir, v_dir)), 0.0, 1.0);
	float fresnel_base = clamp(1.0 - ndotv, 0.0, 1.0);
	float safe_fresnel_pow = max(fresnel_power, 0.05);
	float fresnel = fresnel_base > 1e-5 ? pow(fresnel_base, safe_fresnel_pow) : 0.0;

	// Fine & rolling CRT horizontal scanlines in world space
	float safe_scan_density = max(scanline_density, 0.0);
	float scan_fine = 0.65 + 0.35 * sin(v_world_pos.y * safe_scan_density - TIME * 14.0);
	float scan_bar = smoothstep(0.82, 1.0, sin(v_world_pos.y * 2.8 - TIME * 2.4));

	// Godot 4.6 Vulkan Reverse-Z linear depth soft-intersection contact glow
	float intersection = 0.0;
	if (contact_glow_width > 0.001) {
		float raw_depth = texture(depth_texture, SCREEN_UV).r;
		if (raw_depth > 1e-5) {
			vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
			vec4 view_scene = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
			if (abs(view_scene.w) > 1e-6) {
				view_scene.xyz /= view_scene.w;
				float scene_depth = -view_scene.z;
				float frag_depth = max(-VERTEX.z, 0.0);
				float depth_diff = max(scene_depth - frag_depth, 0.0);
				float raw_inter = 1.0 - clamp(depth_diff / max(contact_glow_width, 0.001), 0.0, 1.0);
				intersection = raw_inter > 1e-5 ? pow(raw_inter, 2.2) : 0.0;
			}
		}
	}

	float blend_t = clamp(scan_bar * 0.55 + intersection * 0.45, 0.0, 1.0);
	vec3 primary_rgb = max(holo_primary.rgb, vec3(0.0));
	vec3 secondary_rgb = max(holo_secondary.rgb, vec3(0.0));
	vec3 col = mix(primary_rgb, secondary_rgb, blend_t);

	float primary_a = clamp(holo_primary.a, 0.0, 1.0);
	float alpha = clamp((fresnel * 0.85 + 0.14 + scan_bar * 0.30 + intersection * 0.95) * scan_fine * primary_a, 0.0, 1.0);
	float safe_hdr = max(hdr_boost, 0.0);

	// Godot 4.6 Forward+ blend_add uses (SRC_ALPHA, ONE) => dst += ALBEDO * ALPHA
	ALBEDO = col * safe_hdr;
	ALPHA = alpha;
}
