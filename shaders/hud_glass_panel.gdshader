shader_type canvas_item;
render_mode blend_mix, unshaded;

// Diegetic smoked-glass HUD panel shader (pure analytic SDF, zero screen-copy passes).
// Bind via UIThemeFactory.apply_glass_panel() using a 1x1 white StyleBoxTexture so UV in [0, 1]^2.

uniform vec4 bg_top_color : source_color = vec4(0.039, 0.063, 0.094, 0.84);
uniform vec4 bg_bottom_color : source_color = vec4(0.020, 0.031, 0.051, 0.90);
uniform vec4 border_color : source_color = vec4(0.847, 0.710, 0.416, 0.78);
uniform vec4 accent_color : source_color = vec4(0.941, 0.769, 0.318, 1.00);
uniform vec2 panel_size = vec2(0.0, 0.0);

uniform float chamfer_tl : hint_range(0.0, 32.0) = 12.0;
uniform float chamfer_tr : hint_range(0.0, 32.0) = 4.0;
uniform float chamfer_bl : hint_range(0.0, 32.0) = 4.0;
uniform float chamfer_br : hint_range(0.0, 32.0) = 12.0;

uniform float border_thickness : hint_range(0.5, 4.0) = 1.25;
uniform float bracket_length : hint_range(0.0, 32.0) = 14.0;
uniform float top_accent_width : hint_range(0.0, 1.0) = 0.28;
uniform float scanline_strength : hint_range(0.0, 0.15) = 0.032;
uniform float glow_intensity : hint_range(0.0, 1.0) = 0.22;
uniform float pulse_speed : hint_range(0.0, 8.0) = 0.0;

float chamfered_box_sdf(vec2 pt, vec2 bmin, vec2 bmax, float tl, float tr, float bl, float br) {
	vec2 center = 0.5 * (bmin + bmax);
	vec2 half_ext = 0.5 * (bmax - bmin);
	vec2 d_xy = abs(pt - center) - half_ext;
	float d_box = length(max(d_xy, vec2(0.0))) + min(max(d_xy.x, d_xy.y), 0.0);
	float d_tl = (tl - ((pt.x - bmin.x) + (pt.y - bmin.y))) * 0.70710678;
	float d_tr = (tr - ((bmax.x - pt.x) + (pt.y - bmin.y))) * 0.70710678;
	float d_bl = (bl - ((pt.x - bmin.x) + (bmax.y - pt.y))) * 0.70710678;
	float d_br = (br - ((bmax.x - pt.x) + (bmax.y - pt.y))) * 0.70710678;
	return max(d_box, max(max(d_tl, d_tr), max(d_bl, d_br)));
}

void fragment() {
	// Capture input modulate alpha so fade-in/fade-out tweens scale opacity cleanly to 0.0.
	// Evaluate screen-space UV derivatives in unconditional uniform control flow (SPIR-V UB-free).
	float base_alpha = clamp(COLOR.a, 0.0, 1.0);
	vec2 deriv = vec2(abs(dFdx(UV.x)), abs(dFdy(UV.y)));
	bool has_explicit_size = (panel_size.x > 1.0 && panel_size.y > 1.0 && panel_size.x <= 8192.0 && panel_size.y <= 8192.0);
	vec2 px_size = has_explicit_size
		? panel_size
		: clamp(1.0 / max(deriv, vec2(1e-6)), vec2(16.0), vec2(4096.0));
	vec2 p = UV * px_size;

	// Reserve 3.0 px outer margin inside quad bounds for a soft analytic drop shadow.
	float shadow_pad = min(3.0, min(px_size.x, px_size.y) * 0.14);
	vec2 inner_min = vec2(shadow_pad);
	vec2 inner_max = max(px_size - vec2(shadow_pad), inner_min + vec2(4.0));
	vec2 inner_size = inner_max - inner_min;

	float max_c = min(inner_size.x, inner_size.y) * 0.44;
	float c_tl = clamp(chamfer_tl, 0.0, max_c);
	float c_tr = clamp(chamfer_tr, 0.0, max_c);
	float c_bl = clamp(chamfer_bl, 0.0, max_c);
	float c_br = clamp(chamfer_br, 0.0, max_c);

	float sdf = chamfered_box_sdf(p, inner_min, inner_max, c_tl, c_tr, c_bl, c_br);
	float sdf_shadow = chamfered_box_sdf(p - vec2(0.0, 0.8), inner_min, inner_max, c_tl, c_tr, c_bl, c_br);

	float fill_mask = 1.0 - smoothstep(-0.6, 0.6, sdf);
	float shadow_a = (1.0 - smoothstep(-0.25, max(shadow_pad, 1.5), sdf_shadow)) * (1.0 - fill_mask) * 0.44;

	// Smoked dark-glass vertical gradient + diagonal specular sheen + recessed inner vignette.
	vec4 bg = mix(bg_top_color, bg_bottom_color, clamp(UV.y, 0.0, 1.0));
	float diag = UV.x * 0.40 + UV.y * 0.90;
	float sheen = (1.0 - smoothstep(0.0, 0.50, diag)) * 0.052 + (1.0 - smoothstep(0.0, 0.16, abs(diag - 0.23))) * 0.022;
	float inner_dist = max(-sdf, 0.0);
	float edge_vig = mix(0.87, 1.0, smoothstep(0.0, 16.0, inner_dist));
	float scan = 1.0 - clamp(scanline_strength, 0.0, 0.15) * (0.5 + 0.5 * sin(p.y * 1.85));

	float safe_pulse = max(pulse_speed, 0.0);
	float pulse = (safe_pulse > 0.001) ? (0.5 + 0.5 * sin(TIME * safe_pulse * 3.14159265)) : 0.0;
	float safe_glow = clamp(glow_intensity, 0.0, 1.0);
	float rim_glow = exp(-inner_dist * 0.18) * (safe_glow + pulse * 0.24);
	float left_accent_bias = (1.0 - smoothstep(0.0, 46.0, p.x - inner_min.x)) * 0.52 + 0.48;

	vec3 acc_rgb = max(accent_color.rgb, vec3(0.0));
	vec3 brd_rgb = max(border_color.rgb, vec3(0.0));
	vec3 panel_rgb = (bg.rgb * edge_vig + vec3(0.76, 0.87, 1.0) * sheen) * scan
		+ acc_rgb * (rim_glow * left_accent_bias * 0.24);
	float panel_alpha = clamp(bg.a + rim_glow * 0.06, 0.0, 1.0);

	// Crisp hairline perimeter border strictly inside chamfer silhouette.
	float bt = clamp(border_thickness, 0.5, 4.0);
	float border_band = smoothstep(-(bt + 0.65), -(bt - 0.35), sdf) * fill_mask;
	float border_mix = border_band * clamp(border_color.a, 0.0, 1.0);
	panel_rgb = mix(panel_rgb, brd_rgb, border_mix);
	panel_alpha = max(panel_alpha, border_mix);

	// Precision 2 px corner L-brackets + chamfer edge highlights.
	float blen = clamp(bracket_length, 0.0, min(inner_size.x, inner_size.y) * 0.45);
	float bracket_mask = 0.0;
	if (blen > 0.5) {
		float thick_band = smoothstep(-(bt + 1.45), -(bt + 0.25), sdf) * fill_mask;
		float tl_x = 1.0 - smoothstep(c_tl + blen - 0.75, c_tl + blen + 0.75, p.x - inner_min.x);
		float tl_y = 1.0 - smoothstep(c_tl + blen - 0.75, c_tl + blen + 0.75, p.y - inner_min.y);
		float br_x = 1.0 - smoothstep(c_br + blen - 0.75, c_br + blen + 0.75, inner_max.x - p.x);
		float br_y = 1.0 - smoothstep(c_br + blen - 0.75, c_br + blen + 0.75, inner_max.y - p.y);
		float sec_len = blen * 0.60;
		float tr_x = 1.0 - smoothstep(c_tr + sec_len - 0.75, c_tr + sec_len + 0.75, inner_max.x - p.x);
		float tr_y = 1.0 - smoothstep(c_tr + sec_len - 0.75, c_tr + sec_len + 0.75, p.y - inner_min.y);
		float bl_x = 1.0 - smoothstep(c_bl + sec_len - 0.75, c_bl + sec_len + 0.75, p.x - inner_min.x);
		float bl_y = 1.0 - smoothstep(c_bl + sec_len - 0.75, c_bl + sec_len + 0.75, inner_max.y - p.y);
		float primary_corners = max(tl_x * tl_y, br_x * br_y);
		float secondary_corners = max(tr_x * tr_y, bl_x * bl_y) * 0.75;
		bracket_mask = thick_band * max(primary_corners, secondary_corners);
	}

	// Glowing top micro-accent rail right past the top-left chamfer.
	float top_rail_mask = 0.0;
	float top_rail_glow = 0.0;
	float rail_frac = clamp(top_accent_width, 0.0, 1.0);
	if (rail_frac > 0.01) {
		float rx0 = inner_min.x + c_tl + 2.0;
		float rx1 = rx0 + max(0.0, (inner_size.x - c_tl - c_tr - 4.0) * rail_frac);
		float in_rx = smoothstep(rx0 - 0.75, rx0 + 0.75, p.x) * (1.0 - smoothstep(rx1 - 0.75, rx1 + 0.75, p.x));
		float dy_top = p.y - inner_min.y;
		float in_ry = (1.0 - smoothstep(1.8, 2.8, dy_top)) * step(0.0, dy_top);
		top_rail_mask = in_rx * in_ry * fill_mask;
		top_rail_glow = in_rx * exp(-max(dy_top, 0.0) * 0.28) * fill_mask * (0.20 + safe_glow * 0.25);
	}

	float acc_energy = clamp(max(bracket_mask, top_rail_mask), 0.0, 1.0);
	vec3 acc_lit = acc_rgb * (1.0 + pulse * 0.30);
	panel_rgb += acc_lit * top_rail_glow;
	panel_rgb = mix(panel_rgb, acc_lit, acc_energy * 0.94);
	panel_alpha = max(panel_alpha, acc_energy * 0.96);

	// Composite outer soft shadow strictly outside fill_mask.
	vec3 final_rgb = mix(vec3(0.008, 0.014, 0.024), panel_rgb, fill_mask);
	float final_alpha = clamp(fill_mask * panel_alpha + shadow_a, 0.0, 1.0);
	COLOR = vec4(max(final_rgb, vec3(0.0)), clamp(final_alpha * base_alpha, 0.0, 1.0));
}
