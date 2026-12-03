shader_type canvas_item;
render_mode blend_mix, unshaded;

// Editorial studio 3D portrait framing shader for Professor Witt (AdvisorPanel).
// Designed for studio-lit 1500x2000 3D MPFB2 character busts on dark charcoal backdrops:
// preserves natural skin, hair, and fabric tones, applies a soft bottom-shoulder & perimeter
// vignette melting into glass_bg_color, clips cleanly to a 2 px rounded rectangle, and draws
// a crisp 1 px hairline frame. Zero scanlines, zero micro-dot grid, zero corner brackets.

uniform vec4 accent_color : source_color = vec4(0.812, 0.655, 0.322, 1.0);
uniform vec4 glass_bg_color : source_color = vec4(0.055, 0.067, 0.086, 1.0);
uniform float profile_mode : hint_range(0.0, 1.0) = 0.0;
uniform float scanline_intensity : hint_range(0.0, 0.15) = 0.0;
uniform float wall_replace_strength : hint_range(0.0, 1.0) = 0.0;
uniform float chamfer_px : hint_range(0.0, 28.0) = 2.0;

// Editorial Minimalism framing uniforms.
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.32;
uniform vec4 hairline_color : source_color = vec4(1.0, 1.0, 1.0, 0.14);

float rounded_frame_sdf(vec2 pt, vec2 sz, float radius) {
	vec2 half_ext = sz * 0.5;
	float r = clamp(radius, 0.0, min(half_ext.x, half_ext.y));
	vec2 q = abs(pt - half_ext) - (half_ext - vec2(r));
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	// Capture input modulate alpha so AdvisorPanel show/dismiss fade tweens scale cleanly to 0.0.
	// Evaluate UV derivatives and texture tap in unconditional uniform control flow (SPIR-V UB-free).
	float base_alpha = clamp(COLOR.a, 0.0, 1.0);
	vec2 deriv = vec2(abs(dFdx(UV.x)), abs(dFdy(UV.y)));
	vec2 px_size = clamp(1.0 / max(deriv, vec2(1e-6)), vec2(24.0), vec2(2048.0));
	vec2 p = UV * px_size;

	vec4 tex_sample = texture(TEXTURE, UV);
	vec3 src = tex_sample.rgb;
	vec3 bg_rgb = max(glass_bg_color.rgb, vec3(0.0));

	// Gentle editorial shadow/tone harmonization preserving natural skin, hair, and shirt fidelity.
	float luma = dot(src, vec3(0.2126, 0.7152, 0.0722));
	float shadow_lift = (1.0 - smoothstep(0.02, 0.22, luma)) * 0.04;
	vec3 col = mix(src, max(src, bg_rgb), shadow_lift);
	vec3 studio_grade = col * vec3(0.99, 0.99, 1.00);
	col = mix(col, studio_grade, 0.15);

	// Smooth soft matte bottom-shoulder and perimeter vignette melting cleanly into glass_bg_color.
	float vig_str = clamp(vignette_strength, 0.0, 1.0);
	float bot_fade = smoothstep(0.76, 1.0, UV.y) * clamp(vig_str * 1.90, 0.0, 0.78);
	float side_fade = smoothstep(0.41, 0.50, abs(UV.x - 0.5)) * (vig_str * 0.95);
	float top_fade = (1.0 - smoothstep(0.0, 0.09, UV.y)) * (vig_str * 0.75);
	vec2 rad_v = (UV - vec2(0.50, 0.44)) * vec2(1.12, 1.0);
	float radial_vig = smoothstep(0.38, 0.76, length(rad_v)) * (vig_str * 0.65);
	float vig = clamp(max(max(bot_fade, radial_vig), max(side_fade, top_fade)), 0.0, 0.82);
	col = mix(col, bg_rgb, vig);

	// Clean 2 px rounded-rectangle clip (zero 45-degree chamfers, zero corner L-brackets).
	float rad = clamp(chamfer_px, 0.0, min(min(px_size.x, px_size.y) * 0.25, 8.0));
	float sdf = rounded_frame_sdf(p, px_size, rad);
	float clip_alpha = 1.0 - smoothstep(-0.55, 0.55, sdf);

	// Crisp 1 px hairline perimeter frame strictly inside rounded clip.
	float border_band = smoothstep(-1.55, -0.45, sdf) * clip_alpha;
	vec3 frame_rgb = max(hairline_color.rgb, vec3(0.0));
	col = mix(col, frame_rgb, border_band * clamp(hairline_color.a, 0.0, 1.0));

	float final_alpha = clamp(clip_alpha * tex_sample.a * base_alpha, 0.0, 1.0);
	COLOR = vec4(max(col, vec3(0.0)), final_alpha);
}
