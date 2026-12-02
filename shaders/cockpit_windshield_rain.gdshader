shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, unshaded;

// Protocol: Boilermaker — Canonical Dual-Mode Exterior Fresnel + Interior Cockpit Rain Windshield Shader
// Closed solid glass shells + cull_back => automatic single-pass exterior tinted glass (VP02) vs
// crystal-clear interior raindrop beads & speed-sheared wakes (VP05) with zero double-layer ghosting.
// Kept strictly outside MaterialLibrary.get_shader_paths() / validate_all_shaders() (7-shader E2E lock).

global uniform float global_rain_wetness;

uniform vec4 glass_tint : source_color = vec4(0.06, 0.09, 0.13, 0.085);
uniform vec3 exterior_glass_color : source_color = vec3(0.024, 0.032, 0.044);
uniform vec3 warm_glint_color : source_color = vec3(1.00, 0.78, 0.46);
uniform vec3 cool_glint_color : source_color = vec3(0.76, 0.88, 1.00);
uniform vec3 cabin_center_local = vec3(0.0, 1.88, -0.55);
uniform vec2 driver_sight_xy = vec2(0.48, 2.22);
uniform float rain_density : hint_range(0.0, 2.0) = 1.0;
uniform float trail_speed : hint_range(0.05, 2.0) = 0.42;
uniform float glint_intensity : hint_range(0.0, 2.5) = 1.15;
uniform float vehicle_speed_mps : hint_range(0.0, 60.0) = 0.0;
uniform float is_tinted_side_glass : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_local_pos;
varying vec3 v_local_normal;
varying float v_face_out;
varying vec3 v_world_normal;
varying vec3 v_world_pos;

const vec3 L_COOL = vec3(-0.3204, 0.7408, 0.5906);
const vec3 L_WARM = vec3(0.2797, -0.6793, 0.6793);

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len = length(v);
	return (len > 1e-5) ? (v / len) : fallback;
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3((p + vec2(17.13, 31.71)).xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

// Fast 1-pass analytical sliding-teardrop + wake streak (squared-distance, zero sqrt)
//   out_grad = 2D droplet optical normal gradient
//   returns vec3(head_mask, trail_mask, wake_clear_mask)
vec3 eval_sliding_layer(vec2 g_xy, vec2 grid_scale, float t, float speed_norm, out vec2 out_grad) {
	float side_sign = (g_xy.x >= 0.0) ? 1.0 : -1.0;
	vec2 sheared = vec2(g_xy.x - side_sign * speed_norm * 0.16 * g_xy.y, g_xy.y);
	vec2 st = sheared * grid_scale + vec2(1.3, 2.21);
	vec2 id = floor(st);
	vec2 gv = fract(st);
	vec2 h = hash22(id);
	float active_cell = step(0.18, h.x);

	// Smooth gravity slip at low speed transitioning to aerodynamic sweep at speed
	float rate = (0.24 + 0.18 * h.y) * (1.0 + speed_norm * 1.15);
	float ph = t * rate + h.x * 6.28318;
	float dir_flow = mix(1.0, -0.35, smoothstep(0.55, 1.0, speed_norm));
	float drop_y = fract(0.5 - fract(ph * 0.34 + h.y) * dir_flow);

	float wiggle = sin(g_xy.y * 12.5 + h.y * 14.0) * 0.062;
	float drop_x = 0.5 + (h.x - 0.5) * 0.54 + wiggle;

	// Asymmetric teardrop head using squared distance (no sqrt!)
	vec2 d_raw = gv - vec2(drop_x, drop_y);
	float y_stretch = (d_raw.y > 0.0) ? 1.55 : 2.35;
	vec2 d_head = vec2(d_raw.x, d_raw.y * y_stretch);
	float dist_sq = dot(d_head, d_head);
	float head_r = 0.145 + 0.048 * h.y;
	float r_out_sq = head_r * head_r;
	float r_in_sq = r_out_sq * 0.22;
	float head = (1.0 - smoothstep(r_in_sq, max(r_out_sq, r_in_sq + 1e-4), dist_sq)) * active_cell;

	// Trailing wet wake behind the sliding teardrop
	float trail_coord = (dir_flow >= 0.0) ? (gv.y - drop_y) : (drop_y - gv.y);
	float behind = smoothstep(-0.015, 0.045, trail_coord);
	float wake_len = clamp(1.0 - trail_coord * 1.35, 0.0, 1.0);
	float wake_w = (0.092 + 0.024 * h.y) * (0.45 + 0.55 * wake_len);
	float wake_clear = (1.0 - smoothstep(wake_w * 0.38, max(wake_w, wake_w * 0.38 + 1e-4), abs(d_raw.x))) * behind * wake_len * active_cell;

	// Cheap periodic micro-bead modulation inside the wake (zero sqrt!)
	float bead_pulse = 0.45 + 0.55 * smoothstep(0.35, 0.85, fract(gv.y * 6.0 + h.x * 3.0));
	float trail = wake_clear * (0.38 + 0.44 * bead_pulse);

	out_grad = d_head * (head * 4.5) + vec2(d_raw.x * 4.2, -0.25) * (wake_clear * 0.42);
	return vec3(head, trail, wake_clear);
}

// Fast 1-pass analytical static mist micro-beads wiped cleanly by sliding wakes (zero sqrt)
float eval_static_beads(vec2 g_xy, float scale_m, float wake_clear, out vec2 out_grad) {
	vec2 st = g_xy * scale_m + vec2(3.7, 8.51);
	vec2 id = floor(st);
	vec2 gv = fract(st) - 0.5;
	vec2 h = hash22(id);
	vec2 d = gv - (h - 0.5) * 0.56;
	float dist_sq = dot(d, d);
	float rad = 0.145 + 0.145 * h.y;
	float r_out_sq = rad * rad;
	float r_in_sq = r_out_sq * 0.24;
	float m = (1.0 - smoothstep(r_in_sq, max(r_out_sq, r_in_sq + 1e-4), dist_sq)) * step(0.30, h.x);
	m *= (1.0 - wake_clear * 0.84);
	out_grad = d * (m * 3.4);
	return m;
}

void vertex() {
	vec3 ln = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));
	v_local_pos = VERTEX;
	v_local_normal = ln;
	v_face_out = dot(VERTEX - cabin_center_local, ln);
	v_world_normal = safe_normalize(MODEL_NORMAL_MATRIX * NORMAL, vec3(0.0, 0.0, 1.0));
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 n_view = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));
	vec3 v_view = safe_normalize(VIEW, vec3(0.0, 0.0, 1.0));
	vec2 g_xy = (abs(v_local_normal.z) >= abs(v_local_normal.x)) ? v_local_pos.xy : vec2(v_local_pos.z, v_local_pos.y);

	// Fast Schlick Fresnel via repeated squaring (zero pow SFU stalls, IOR 1.52 -> F0 = 0.043)
	float ndotv = clamp(abs(dot(n_view, v_view)), 0.0, 1.0);
	float f1 = 1.0 - ndotv;
	float f2 = f1 * f1;
	float fres = 0.043 + 0.957 * (f2 * f2);

	float wet = clamp(global_rain_wetness, 0.0, 1.0) * clamp(rain_density, 0.0, 2.0);
	float frag_depth = max(-VERTEX.z, 0.0);

	// Coherent warp branch: interior cockpit (VP05) skips 100% of exterior reflection ALU,
	// exterior glass (VP02) skips 100% of interior multi-layer droplet ALU!
	if (v_face_out <= 0.0) {
		// --- Branch A: Interior Cockpit Glass (VP05: crisp rain beads & sliding streaks, ultra-fast ALU!) ---
		vec2 grad_a = vec2(0.0);
		vec2 grad_s = vec2(0.0);
		float head_mask = 0.0;
		float trail_mask = 0.0;
		float static_mask = 0.0;

		if (wet > 0.01) {
			float speed_norm = clamp(vehicle_speed_mps / 28.0, 0.0, 1.0);
			float t = TIME * trail_speed;
			vec3 la = eval_sliding_layer(g_xy, vec2(6.4, 2.15), t, speed_norm, grad_a);

			// Gentle driver sightline clarity zone (wiper-swept arc ahead of eye, richer beads near frame)
			vec2 sight_d = (g_xy - driver_sight_xy) * vec2(1.15, 2.15);
			float sight_atten = 1.0 - 0.34 / (1.0 + dot(sight_d, sight_d));

			static_mask = eval_static_beads(g_xy, 26.0, la.z, grad_s) * sight_atten;
			head_mask = la.x;
			trail_mask = la.y;
		}

		vec2 drop_grad = grad_a + grad_s * 0.90;
		float grad_sq = dot(drop_grad, drop_grad);
		float drop_body = clamp(head_mask + static_mask * 0.88, 0.0, 1.0);
		float drop_rim = smoothstep(0.025, 0.30, grad_sq) * (1.0 - smoothstep(0.55, 0.92, drop_body));

		// Single inversqrt normal + repeated-square dual-light meniscus glints (zero pow!)
		float inv_n = inversesqrt(grad_sq + 1.0);
		vec3 n_drop = vec3(drop_grad.x * inv_n, drop_grad.y * inv_n, inv_n);
		float dc = clamp(dot(n_drop, L_COOL), 0.0, 1.0);
		float dc2 = dc * dc;
		float dc4 = dc2 * dc2;
		float dc8 = dc4 * dc4;
		float spec_cool = (dc8 * dc8 * dc4) * (drop_body + trail_mask * 0.30);

		float dw = clamp(dot(n_drop, L_WARM), 0.0, 1.0);
		float dw2 = dw * dw;
		float dw4 = dw2 * dw2;
		float dw8 = dw4 * dw4;
		float spec_warm = (dw8 * dw8) * (drop_body + trail_mask * 0.26);

		vec3 lens_tint = mix(vec3(0.05, 0.07, 0.11), vec3(0.20, 0.18, 0.15), clamp(-drop_grad.y * 0.5 + 0.5, 0.0, 1.0));
		vec3 int_col = mix(glass_tint.rgb, lens_tint, drop_body * 0.56);
		int_col *= (1.0 - drop_rim * 0.42);
		int_col += cool_glint_color * (spec_cool * glint_intensity * 0.82)
		         + warm_glint_color * (spec_warm * glint_intensity * 0.72)
		         + vec3(0.09, 0.12, 0.16) * (fres * 0.45);
		float int_base_a = mix(glass_tint.a, 0.13, is_tinted_side_glass);
		float int_alpha = clamp(
			int_base_a + fres * 0.085
			+ (head_mask * 0.34 + static_mask * 0.22 + trail_mask * 0.12 + drop_rim * 0.14 + (spec_cool + spec_warm) * 0.44) * wet,
			0.0,
			0.68
		);

		ALBEDO = clamp(int_col, vec3(0.0), vec3(1.15));
		ALPHA = int_alpha;
	} else {
		// --- Branch B: Exterior Automotive Tinted Glass (VP02: dark glossy Fresnel reflecting night sky & lamps!) ---
		vec3 wn = safe_normalize(v_world_normal, vec3(0.0, 0.0, 1.0));
		float drop_dist_fade = 1.0 - smoothstep(12.0, 26.0, frag_depth);
		vec2 ext_grad = vec2(0.0);
		float ext_bead = 0.0;
		if (wet > 0.01 && drop_dist_fade > 0.01) {
			ext_bead = eval_static_beads(g_xy, 22.0, 0.0, ext_grad) * drop_dist_fade;
			ext_grad *= drop_dist_fade;
		}
		vec3 view_world = safe_normalize(CAMERA_POSITION_WORLD - v_world_pos, vec3(0.0, 0.0, 1.0));
		vec3 wn_pert = safe_normalize(wn + vec3(ext_grad.x, ext_grad.y, 0.0) * (0.14 * wet), wn);
		vec3 refl_w = reflect(-view_world, wn_pert);
		float refl_up = clamp(refl_w.y, 0.0, 1.0);
		vec3 sky_refl = mix(vec3(0.115, 0.145, 0.190), vec3(0.042, 0.058, 0.092), sqrt(max(refl_up, 1e-5)));
		float lb_y = (refl_w.y - 0.16) * 7.2;
		float lamp_band = (1.0 / (1.0 + lb_y * lb_y)) * (0.45 + 0.55 * clamp(abs(refl_w.x), 0.0, 1.0));
		vec3 ext_refl = sky_refl + warm_glint_color * (lamp_band * 0.24)
		              + (cool_glint_color * 0.20 + warm_glint_color * 0.16) * (ext_bead * wet);
		vec3 ext_col = mix(exterior_glass_color, ext_refl, clamp(fres * 0.92 + 0.08, 0.0, 0.94));
		float ext_min_a = mix(0.46, 0.76, is_tinted_side_glass);
		float ext_max_a = mix(0.86, 0.96, is_tinted_side_glass);
		float ext_alpha = clamp(mix(ext_min_a, ext_max_a, fres) + ext_bead * 0.08 * wet, ext_min_a, 0.96);

		ALBEDO = clamp(ext_col, vec3(0.0), vec3(1.15));
		ALPHA = ext_alpha;
	}
}
