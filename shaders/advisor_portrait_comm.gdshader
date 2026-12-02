shader_type canvas_item;
render_mode blend_mix, unshaded;

// Encrypted tactical comm-link portrait shader for Professor Witt (AdvisorPanel).
// Preserves the unmodified 1500x2000 Texture2D while replacing the ivory studio wall
// with a dark navy-slate encrypted comm backdrop, backlit halo, micro-dot matrix,
// subtle holo scanlines, soft shoulder vignette, and chamfered corner L-brackets.

uniform vec4 accent_color : source_color = vec4(0.847, 0.710, 0.416, 1.0);
uniform vec4 glass_bg_color : source_color = vec4(0.031, 0.047, 0.078, 1.0);
uniform float profile_mode : hint_range(0.0, 1.0) = 0.0;
uniform float scanline_intensity : hint_range(0.0, 0.15) = 0.030;
uniform float wall_replace_strength : hint_range(0.0, 1.0) = 0.94;
uniform float chamfer_px : hint_range(0.0, 28.0) = 10.0;

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Measured witt_*.jpg colorimetric wall likelihood:
// Studio wall is warm ivory (luma 0.50..0.95, low R-G < 0.065, positive G-B > 0.035, G-B > R-G),
// cleanly separating skin (R-G >> G-B), cool blue pinstriped shirt (G-B <= 0), and dark hair.
float eval_wall_likelihood(vec3 rgb) {
	float lum = luma(rgb);
	float rg = rgb.r - rgb.g;
	float gb = rgb.g - rgb.b;
	float rb = rgb.r - rgb.b;
	float wall_luma = smoothstep(0.45, 0.64, lum);
	float not_skin = 1.0 - smoothstep(0.052, 0.095, rg);
	float warm_wall = smoothstep(0.026, 0.058, gb) * smoothstep(0.036, 0.076, rb);
	float ivory_vs_skin = smoothstep(-0.010, 0.022, gb - rg);
	return wall_luma * not_skin * warm_wall * ivory_vs_skin;
}

float chamfered_frame_sdf(vec2 pt, vec2 sz, float c_tl, float c_tr, float c_bl, float c_br) {
	vec2 half_ext = sz * 0.5;
	vec2 d_xy = abs(pt - half_ext) - half_ext;
	float d_box = length(max(d_xy, vec2(0.0))) + min(max(d_xy.x, d_xy.y), 0.0);
	float d_tl = (c_tl - (pt.x + pt.y)) * 0.70710678;
	float d_tr = (c_tr - ((sz.x - pt.x) + pt.y)) * 0.70710678;
	float d_bl = (c_bl - (pt.x + (sz.y - pt.y))) * 0.70710678;
	float d_br = (c_br - ((sz.x - pt.x) + (sz.y - pt.y))) * 0.70710678;
	return max(d_box, max(max(d_tl, d_tr), max(d_bl, d_br)));
}

void fragment() {
	// Capture input modulate alpha so AdvisorPanel show/dismiss fade tweens scale cleanly to 0.0.
	// Evaluate UV derivatives and texture taps in unconditional uniform control flow (SPIR-V UB-free).
	float base_alpha = clamp(COLOR.a, 0.0, 1.0);
	vec2 deriv = vec2(abs(dFdx(UV.x)), abs(dFdy(UV.y)));
	vec2 px_size = clamp(1.0 / max(deriv, vec2(1e-6)), vec2(24.0), vec2(2048.0));
	vec2 p = UV * px_size;

	// 5-tap UV neighborhood (~1 rendered screen pixel, floored to resolve shirt stripes & tie weave).
	vec2 tap = clamp(max(deriv * 1.15, vec2(0.0060, 0.0045)), vec2(0.003), vec2(0.020));
	vec3 src = texture(TEXTURE, UV).rgb;
	vec3 s_l = texture(TEXTURE, clamp(UV - vec2(tap.x, 0.0), vec2(0.0), vec2(1.0))).rgb;
	vec3 s_r = texture(TEXTURE, clamp(UV + vec2(tap.x, 0.0), vec2(0.0), vec2(1.0))).rgb;
	vec3 s_u = texture(TEXTURE, clamp(UV - vec2(0.0, tap.y), vec2(0.0), vec2(1.0))).rgb;
	vec3 s_d = texture(TEXTURE, clamp(UV + vec2(0.0, tap.y), vec2(0.0), vec2(1.0))).rgb;

	// Local texture variance rejects woven geometric tie, pinstripes, and crisp hair detail.
	vec3 diff_h = abs(s_l - s_r);
	vec3 diff_v = abs(s_u - s_d);
	float local_var = (diff_h.r + diff_h.g + diff_h.b + diff_v.r + diff_v.g + diff_v.b) * (1.0 / 6.0);
	float smooth_wall = 1.0 - smoothstep(0.035, 0.088, local_var);

	float wl_c = eval_wall_likelihood(src);
	float wl_avg = (wl_c * 2.0
		+ eval_wall_likelihood(s_l)
		+ eval_wall_likelihood(s_r)
		+ eval_wall_likelihood(s_u)
		+ eval_wall_likelihood(s_d)) * (1.0 / 6.0);

	// Tight inner face core protection (strictly inside head so zero white halo leaks onto wall).
	float pm = clamp(profile_mode, 0.0, 1.0);
	vec2 face_center = vec2(0.50 + 0.02 * pm, 0.41);
	vec2 face_radii = mix(vec2(0.16, 0.21), vec2(0.20, 0.21), pm);
	float ell_d = length((UV - face_center) / face_radii);
	float outside_face = smoothstep(0.82, 1.08, ell_d);

	// Front photos fill lower y > 0.69 with shirt/shoulders; profile photos expose wall in lower corners.
	float above_shirt_front = 1.0 - smoothstep(0.66, 0.72, UV.y);
	float spatial_guard = outside_face * mix(above_shirt_front, 1.0, pm);

	float safe_wall_str = clamp(wall_replace_strength, 0.0, 1.0);
	float raw_wall = wl_avg * smooth_wall * spatial_guard;
	float wall_mask = clamp(smoothstep(0.08, 0.52, raw_wall) * safe_wall_str, 0.0, 1.0);
	// Gentle edge despill softens bright ivory fringe on stray hair wisps without touching woven tie.
	float fringe_spill = clamp(wl_c * smooth_wall * spatial_guard * (1.0 - wall_mask), 0.0, 1.0);

	// Dark encrypted comm backdrop + backlit silhouette halo + 12 px micro-dot grid (backdrop only).
	vec3 acc_rgb = max(accent_color.rgb, vec3(0.0));
	vec3 bg_rgb = max(glass_bg_color.rgb, vec3(0.0));
	vec2 halo_v = (UV - vec2(0.50, 0.44)) * vec2(1.4, 1.1);
	float halo = 0.16 * exp(-dot(halo_v, halo_v) * 3.2);

	vec2 cell_p = mod(p, vec2(12.0)) - vec2(6.0);
	float micro_dot = (1.0 - smoothstep(0.65, 1.35, length(cell_p))) * 0.075;
	vec3 comm_bg = bg_rgb + acc_rgb * (halo + micro_dot);

	vec3 src_clean = mix(src, comm_bg, fringe_spill * 0.52);
	vec3 col = mix(src_clean, comm_bg, wall_mask);

	// Subtle ~8% dark-room cool-slate harmonization on subject (keeps Witt's face 100% natural & sharp).
	float subj_mask = 1.0 - wall_mask;
	vec3 harmonized = col * vec3(0.96, 0.97, 1.02) * 0.93 + bg_rgb * 0.04;
	col = mix(col, harmonized, 0.08 * subj_mask);

	// Whisper-fine horizontal holo scanlines.
	float safe_scan = clamp(scanline_intensity, 0.0, 0.15);
	float scan = 1.0 - safe_scan * (0.5 + 0.5 * sin(UV.y * 220.0 - TIME * 4.0));
	col *= scan;

	// Soft bottom shoulder & outer edge vignette melting cleanly into glass_bg_color.
	float bot_fade = smoothstep(0.83, 1.0, UV.y) * 0.70;
	float side_fade = smoothstep(0.44, 0.50, abs(UV.x - 0.5)) * 0.42;
	float top_fade = (1.0 - smoothstep(0.0, 0.06, UV.y)) * 0.35;
	float vig = clamp(max(bot_fade, max(side_fade, top_fade)), 0.0, 0.82);
	col = mix(col, bg_rgb, vig);

	// Clean 45-degree chamfered corner clip (top-left & bottom-right) + hairline frame + 4-corner L-brackets.
	float max_c = min(px_size.x, px_size.y) * 0.35;
	float c_main = clamp(chamfer_px, 0.0, max_c);
	float c_sub = min(3.0, max_c);
	float sdf = chamfered_frame_sdf(p, px_size, c_main, c_sub, c_sub, c_main);
	float clip_alpha = 1.0 - smoothstep(-0.6, 0.6, sdf);

	float border_band = smoothstep(-1.8, -0.4, sdf) * clip_alpha;
	float blen = clamp(min(px_size.x, px_size.y) * 0.12, 8.0, 18.0);
	float thick_band = smoothstep(-2.6, -0.9, sdf) * clip_alpha;
	float tl = step(p.x, c_main + blen) * step(p.y, c_main + blen);
	float tr = step(px_size.x - p.x, c_sub + blen * 0.75) * step(p.y, c_sub + blen * 0.75);
	float bl = step(p.x, c_sub + blen * 0.75) * step(px_size.y - p.y, c_sub + blen * 0.75);
	float br = step(px_size.x - p.x, c_main + blen) * step(px_size.y - p.y, c_main + blen);
	float brackets = thick_band * max(max(tl, br), max(tr, bl));

	col = mix(col, acc_rgb, border_band * 0.52);
	col = mix(col, acc_rgb, brackets * 0.92);

	COLOR = vec4(max(col, vec3(0.0)), clamp(clip_alpha * base_alpha, 0.0, 1.0));
}
