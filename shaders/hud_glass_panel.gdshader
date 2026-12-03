shader_type canvas_item;
render_mode blend_mix, unshaded;

// Editorial matte architectural frosted charcoal panel shader (pure analytic SDF, zero screen-copy passes).
// Bind via UIThemeFactory.apply_glass_panel() using a 1x1 white StyleBoxTexture so UV in [0, 1]^2.

uniform vec4 bg_top_color : source_color = vec4(0.067, 0.082, 0.106, 0.78);
uniform vec4 bg_bottom_color : source_color = vec4(0.055, 0.067, 0.086, 0.82);
uniform vec4 border_color : source_color = vec4(1.0, 1.0, 1.0, 0.12);
uniform vec4 accent_color : source_color = vec4(0.812, 0.655, 0.322, 1.0);
uniform vec2 panel_size = vec2(0.0, 0.0);

// Legacy uniform declarations preserved at 0.0 defaults for zero shader-parameter warnings.
uniform float chamfer_tl : hint_range(0.0, 32.0) = 0.0;
uniform float chamfer_tr : hint_range(0.0, 32.0) = 0.0;
uniform float chamfer_bl : hint_range(0.0, 32.0) = 0.0;
uniform float chamfer_br : hint_range(0.0, 32.0) = 0.0;

uniform float border_thickness : hint_range(0.5, 4.0) = 1.0;
uniform float bracket_length : hint_range(0.0, 32.0) = 0.0;
uniform float top_accent_width : hint_range(0.0, 1.0) = 0.0;
uniform float scanline_strength : hint_range(0.0, 0.15) = 0.0;
uniform float glow_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float pulse_speed : hint_range(0.0, 8.0) = 0.0;

// Editorial Minimalism geometry & accent uniforms.
uniform float corner_radius : hint_range(0.0, 16.0) = 2.0;
uniform float left_accent_width : hint_range(0.0, 6.0) = 0.0;

float rounded_box_sdf(vec2 pt, vec2 bmin, vec2 bmax, float radius) {
	vec2 center = 0.5 * (bmin + bmax);
	vec2 half_ext = 0.5 * (bmax - bmin);
	float r = clamp(radius, 0.0, min(half_ext.x, half_ext.y));
	vec2 q = abs(pt - center) - (half_ext - vec2(r));
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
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

	// Reserve 3.0 px outer margin inside quad bounds for a soft architectural elevation shadow.
	float shadow_pad = min(3.0, min(px_size.x, px_size.y) * 0.14);
	vec2 inner_min = vec2(shadow_pad);
	vec2 inner_max = max(px_size - vec2(shadow_pad), inner_min + vec2(4.0));
	vec2 inner_size = inner_max - inner_min;

	float rad = clamp(corner_radius, 0.0, min(inner_size.x, inner_size.y) * 0.45);
	float sdf = rounded_box_sdf(p, inner_min, inner_max, rad);
	float sdf_shadow = rounded_box_sdf(p - vec2(0.0, 1.5), inner_min, inner_max, rad);

	float fill_mask = 1.0 - smoothstep(-0.55, 0.55, sdf);
	float shadow_a = (1.0 - smoothstep(-0.25, max(shadow_pad, 1.5), sdf_shadow)) * (1.0 - fill_mask) * 0.30;

	// Smooth vertical matte charcoal fill + tiny static micro-dither (0.004) to prevent 8-bit banding.
	vec4 bg = mix(bg_top_color, bg_bottom_color, clamp(UV.y, 0.0, 1.0));
	float dither = (fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453) - 0.5) * 0.004;
	vec3 panel_rgb = max(bg.rgb + vec3(dither), vec3(0.0));
	float panel_alpha = clamp(bg.a, 0.0, 1.0);

	// Crisp 1 px hairline perimeter border strictly inside rounded rectangle silhouette.
	float bt = clamp(border_thickness, 0.5, 4.0);
	float border_band = smoothstep(-(bt + 0.55), -(bt - 0.45), sdf) * fill_mask;
	float border_mix = border_band * clamp(border_color.a, 0.0, 1.0);
	vec3 brd_rgb = max(border_color.rgb, vec3(0.0));
	panel_rgb = mix(panel_rgb, brd_rgb, border_mix);
	panel_alpha = max(panel_alpha, border_mix);

	// Optional crisp vertical left accent bar (e.g. 2 px matte Purdue Gold or muted Crimson).
	float left_w = clamp(left_accent_width, 0.0, 6.0);
	float left_bar_mask = 0.0;
	if (left_w > 0.1) {
		float dx_left = p.x - inner_min.x;
		left_bar_mask = step(0.0, dx_left) * (1.0 - smoothstep(left_w - 0.35, left_w + 0.45, dx_left)) * fill_mask;
	}

	// Optional crisp 2 px matte top hairline (drawn ONLY when explicitly opted in, never glowing).
	float top_bar_mask = 0.0;
	float top_frac = clamp(top_accent_width, 0.0, 1.0);
	if (top_frac > 0.01) {
		float tx0 = inner_min.x;
		float tx1 = inner_min.x + inner_size.x * top_frac;
		float in_tx = step(tx0, p.x) * (1.0 - smoothstep(tx1 - 0.5, tx1 + 0.5, p.x));
		float dy_top = p.y - inner_min.y;
		float in_ty = step(0.0, dy_top) * (1.0 - smoothstep(1.65, 2.35, dy_top));
		top_bar_mask = in_tx * in_ty * fill_mask;
	}

	vec3 acc_rgb = max(accent_color.rgb, vec3(0.0));
	float acc_mask = clamp(max(left_bar_mask, top_bar_mask), 0.0, 1.0) * clamp(accent_color.a, 0.0, 1.0);
	panel_rgb = mix(panel_rgb, acc_rgb, acc_mask);
	panel_alpha = max(panel_alpha, acc_mask);

	// Composite soft neutral outer drop shadow strictly outside fill_mask.
	vec3 final_rgb = mix(vec3(0.012, 0.015, 0.020), panel_rgb, fill_mask);
	float final_alpha = clamp(fill_mask * panel_alpha + shadow_a, 0.0, 1.0);
	COLOR = vec4(max(final_rgb, vec3(0.0)), clamp(final_alpha * base_alpha, 0.0, 1.0));
}
