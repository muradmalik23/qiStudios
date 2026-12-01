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
varying vec3 v_world_normal;

float hash11(float p) {
	p = fract(p * 0.1031);
	p *= p + 33.33;
	p *= p + p;
	return fract(p);
}

vec3 safe_normalize_h(vec3 v, vec3 fallback) {
	float len = length(v);
	return len > 1e-5 ? (v / len) : fallback;
}

// Band-limited holographic micro-hex & center dot interference lattice
float hex_dot_matrix(vec2 p) {
	vec2 fw = fwidth(p);
	float fw_max = max(fw.x, fw.y);
	float fade = 1.0 - smoothstep(0.20, 0.65, fw_max);
	if (fade <= 0.001) {
		return 0.0;
	}
	vec2 r = vec2(1.0, 1.7320508);
	vec2 h = r * 0.5;
	vec2 a = mod(p, r) - h;
	vec2 b = mod(p - h, r) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	vec2 ag = abs(gv);
	float hex_edge = max(dot(ag, vec2(0.5, 0.8660254)), ag.x);
	float aa = clamp(fw_max * 0.75, 0.015, 0.14);
	float rim = smoothstep(max(0.42 - aa, 0.0), 0.47 + aa, hex_edge);
	float center_dot = 1.0 - smoothstep(0.07, 0.15 + aa, length(gv));
	return clamp(rim * 0.65 + center_dot * 0.35, 0.0, 1.0) * fade;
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
	v_world_normal = safe_normalize_h(MODEL_NORMAL_MATRIX * NORMAL, vec3(0.0, 1.0, 0.0));
}

void fragment() {
	vec3 n_dir = safe_normalize_h(NORMAL, vec3(0.0, 0.0, 1.0));
	vec3 v_dir = safe_normalize_h(VIEW, vec3(0.0, 0.0, 1.0));

	// Backface-safe Schlick Fresnel rim + sharp grazing chromatic crest (cull_disabled)
	float ndotv = clamp(abs(dot(n_dir, v_dir)), 0.0, 1.0);
	float fresnel_base = clamp(1.0 - ndotv, 0.0, 1.0);
	float safe_fresnel_pow = max(fresnel_power, 0.05);
	float fresnel = fresnel_base > 1e-5 ? pow(fresnel_base, safe_fresnel_pow) : 0.0;
	float fresnel_crest = fresnel_base > 1e-5 ? pow(fresnel_base, safe_fresnel_pow * 2.2 + 1.4) : 0.0;

	// Band-limited horizontal scanlines via fwidth(v_world_pos.y) (zero distance aliasing)
	float safe_scan_density = max(scanline_density, 0.0);
	float scan_fw = fwidth(v_world_pos.y) * safe_scan_density;
	float scan_aa = 1.0 - smoothstep(1.2, 3.8, scan_fw);
	float scan_wave = sin(v_world_pos.y * safe_scan_density - TIME * 14.0);
	float scan_fine = 0.72 + 0.28 * scan_wave * scan_aa;

	// Rolling holographic refresh pulse + crisp leading crest
	float bar_wave = sin(v_world_pos.y * 2.6 - TIME * 2.4);
	float scan_bar = smoothstep(0.84, 1.0, bar_wave);
	float scan_crest = smoothstep(0.955, 1.0, bar_wave);

	// Delicate triplanar micro-hex / dot holographic lattice (distortion-free on curves & planes)
	vec3 wn = safe_normalize_h(v_world_normal, vec3(0.0, 1.0, 0.0));
	vec3 w_pow = wn * wn;
	w_pow = w_pow * w_pow;
	vec3 tri_w = w_pow / max(w_pow.x + w_pow.y + w_pow.z, 1e-5);
	float hex_x = hex_dot_matrix(v_world_pos.zy * 16.0);
	float hex_y = hex_dot_matrix(v_world_pos.xz * 16.0);
	float hex_z = hex_dot_matrix(v_world_pos.xy * 16.0);
	float hex_mat = clamp(hex_x * tri_w.x + hex_y * tri_w.y + hex_z * tri_w.z, 0.0, 1.0);

	// Crisp horizontal digital glitch micro-bands gated by glitch_rate
	float safe_glitch = clamp(glitch_rate, 0.0, 1.0);
	float glitch_band = 0.0;
	if (safe_glitch > 0.001) {
		float g_tick = floor(TIME * 16.0);
		float g_row = floor(v_world_pos.y * 22.0 + g_tick * 0.73);
		glitch_band = step(1.0 - safe_glitch * 0.22, hash11(g_tick * 19.3)) * step(0.84, hash11(g_row * 5.7 + g_tick));
	}

	// Godot 4.6 Vulkan Reverse-Z linear depth soft-intersection ground contact glow
	float intersection = 0.0;
	float contact_line = 0.0;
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
				intersection = raw_inter > 1e-5 ? pow(raw_inter, 2.6) : 0.0;
				contact_line = raw_inter > 1e-5 ? pow(raw_inter, 7.5) : 0.0;
			}
		}
	}

	// Chromatic Fresnel edge rim: holo_primary core -> holo_secondary grazing glint + white-hot crest
	vec3 primary_rgb = max(holo_primary.rgb, vec3(0.0));
	vec3 secondary_rgb = max(holo_secondary.rgb, vec3(0.0));
	float rim_shift = clamp(fresnel * 0.62 + scan_bar * 0.45 + intersection * 0.50 + glitch_band * 0.45, 0.0, 1.0);
	vec3 col = mix(primary_rgb, secondary_rgb, rim_shift);
	float hot_crest = clamp(fresnel_crest * 0.42 + contact_line * 0.58 + scan_crest * 0.28 + glitch_band * 0.25, 0.0, 0.72);
	col = mix(col, vec3(1.0, 0.98, 0.94), hot_crest);

	float primary_a = clamp(holo_primary.a, 0.0, 1.0);
	float body_energy = fresnel * 0.85 + 0.12 + hex_mat * 0.20 + scan_bar * 0.28 + intersection * 0.92 + contact_line * 0.55 + glitch_band * 0.30;
	float alpha = clamp(body_energy * scan_fine * primary_a, 0.0, 1.0);
	float safe_hdr = max(hdr_boost, 0.0);

	// Godot 4.6 Forward+ blend_add uses (SRC_ALPHA, ONE) => dst += ALBEDO * ALPHA
	ALBEDO = col * safe_hdr;
	ALPHA = alpha;
}
