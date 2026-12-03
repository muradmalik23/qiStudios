shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;

uniform float damage_trauma : hint_range(0.0, 1.0) = 0.0;
uniform float hack_mode_blend : hint_range(0.0, 1.0) = 0.0;
uniform vec2 emp_screen_uv = vec2(0.5, 0.5);
uniform float emp_progress : hint_range(0.0, 1.5) = 0.0;
uniform vec3 hack_tint_gold : source_color = vec3(1.0, 0.74, 0.16);
uniform vec3 hack_tint_cyan : source_color = vec3(0.12, 0.88, 0.96);

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Subtle visor optical finish harmonized with always-on 33^3 blue-hour 3D LUT + FilmicLensOverlay (zero double-grading)
// Gentle optical corner vignette (<= 1.5% additive darkening) + subtle micro-split-tone (1.8%)
vec3 apply_noir_visor_grade(vec3 col, float radial_r2) {
	vec3 safe_col = max(col, vec3(0.0));
	float lum = luma(safe_col);
	float shadow_w = 1.0 - smoothstep(0.04, 0.36, lum);
	float hi_w = smoothstep(0.42, 1.10, lum);

	vec3 graded = mix(safe_col, safe_col * vec3(0.94, 0.99, 1.08), shadow_w * 0.018);
	graded = mix(graded, graded * vec3(1.06, 1.02, 0.94), hi_w * 0.018);
	graded = mix(graded, graded * (0.98 + 0.06 * smoothstep(0.08, 0.85, lum)), 0.02);

	float vig_t = smoothstep(0.28, 1.08, radial_r2);
	float vig = 1.0 - vig_t * 0.015;
	return max(graded * vig, vec3(0.0));
}

void fragment() {
	float trauma = clamp(damage_trauma, 0.0, 1.0);
	float hack = clamp(hack_mode_blend, 0.0, 1.0);
	bool emp_active = (emp_progress > 0.001 && emp_progress < 1.0);

	float aspect_x = max(SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 1e-6), 1e-6);
	vec2 aspect = vec2(aspect_x, 1.0);
	vec2 centered = (SCREEN_UV - 0.5) * aspect;
	float radial_r2 = dot(centered, centered);

	// Strictly 1-tap cinematic noir polish when active combat/hack/EMP effects are idle
	if (damage_trauma <= 0.001 && hack_mode_blend <= 0.001 && !emp_active) {
		vec3 base_col = texture(screen_tex, SCREEN_UV).rgb;
		COLOR = vec4(apply_noir_visor_grade(base_col, radial_r2), 1.0);
	} else {
		vec2 uv = SCREEN_UV;

		// 1. Expanding Refractive Gaussian EMP Shockwave Ring + Leading Harmonic Crest
		float emp_ring = 0.0;
		float emp_crest = 0.0;
		vec2 emp_dir = vec2(0.0);
		if (emp_active) {
			vec2 d_vec = (uv - emp_screen_uv) * aspect;
			float d = length(d_vec);
			float ring_w = 0.058;
			float diff = (d - emp_progress) / ring_w;
			float fade_out = 1.0 - emp_progress;
			emp_ring = exp(-(diff * diff)) * fade_out;
			float crest_diff = (d - (emp_progress + 0.014)) / 0.022;
			emp_crest = exp(-(crest_diff * crest_diff)) * fade_out;
			emp_dir = d > 1e-5 ? d_vec / d : vec2(0.0);
			float refract_shift = emp_ring * 0.030 - emp_crest * 0.012;
			uv = clamp(uv + (emp_dir / aspect) * refract_shift, vec2(0.0), vec2(1.0));
		}

		// 2. Radial & Refractive Chromatic Aberration (Damage + EMP prism ring + subtle Hack lens)
		float emp_ca = (emp_ring * 0.018 + emp_crest * 0.014);
		float radial_ca = (trauma * 0.0038 + hack * 0.0020) * (0.25 + radial_r2 * 1.8);
		vec2 ca_vec = (uv - 0.5) * radial_ca + (emp_dir / aspect) * emp_ca;
		vec3 col;
		if (dot(ca_vec, ca_vec) > 1e-10) {
			float r = texture(screen_tex, clamp(uv + ca_vec, vec2(0.0), vec2(1.0))).r;
			float g = texture(screen_tex, clamp(uv, vec2(0.0), vec2(1.0))).g;
			float b = texture(screen_tex, clamp(uv - ca_vec, vec2(0.0), vec2(1.0))).b;
			col = vec3(r, g, b);
		} else {
			col = texture(screen_tex, clamp(uv, vec2(0.0), vec2(1.0))).rgb;
		}
		col = apply_noir_visor_grade(col, radial_r2);

		vec3 safe_gold = max(hack_tint_gold, vec3(0.0));
		vec3 safe_cyan = max(hack_tint_cyan, vec3(0.0));

		// 3. Cyber-Deck Hack Mode: 3x3 Sobel Dual-Tone Wireframe + Telemetry Grid (zero overhead when off)
		if (hack_mode_blend > 0.001) {
			vec2 px = SCREEN_PIXEL_SIZE * 1.25;
			float tl = luma(texture(screen_tex, clamp(uv + vec2(-px.x, -px.y), vec2(0.0), vec2(1.0))).rgb);
			float tc = luma(texture(screen_tex, clamp(uv + vec2( 0.0,  -px.y), vec2(0.0), vec2(1.0))).rgb);
			float tr = luma(texture(screen_tex, clamp(uv + vec2( px.x, -px.y), vec2(0.0), vec2(1.0))).rgb);
			float ml = luma(texture(screen_tex, clamp(uv + vec2(-px.x,  0.0 ), vec2(0.0), vec2(1.0))).rgb);
			float mr = luma(texture(screen_tex, clamp(uv + vec2( px.x,  0.0 ), vec2(0.0), vec2(1.0))).rgb);
			float bl = luma(texture(screen_tex, clamp(uv + vec2(-px.x,  px.y), vec2(0.0), vec2(1.0))).rgb);
			float bc = luma(texture(screen_tex, clamp(uv + vec2( 0.0,   px.y), vec2(0.0), vec2(1.0))).rgb);
			float br = luma(texture(screen_tex, clamp(uv + vec2( px.x,  px.y), vec2(0.0), vec2(1.0))).rgb);

			float gx = -tl - 2.0 * ml - bl + tr + 2.0 * mr + br;
			float gy = -tl - 2.0 * tc - tr + bl + 2.0 * bc + br;
			float mag = sqrt(gx * gx + gy * gy);
			float edge_fine = smoothstep(0.11, 0.42, mag);
			float edge_hot = smoothstep(0.32, 0.72, mag);

			float lum = luma(col);
			float warm_target = smoothstep(0.42, 0.88, col.r - col.b * 0.35);
			vec3 desat = mix(vec3(lum * 0.42), col, 0.34) * vec3(0.68, 0.88, 1.10);
			vec3 wire_base = mix(safe_cyan, safe_gold, warm_target);
			vec3 wire_col = mix(wire_base, vec3(1.0, 0.97, 0.88), edge_hot * 0.38);

			// Delicate peripheral tactical telemetry micro-grid (clear unobstructed center reticle)
			vec2 grid_px = mod(FRAGCOORD.xy, vec2(44.0));
			float grid_x = 1.0 - smoothstep(0.0, 1.35, min(grid_px.x, 44.0 - grid_px.x));
			float grid_y = 1.0 - smoothstep(0.0, 1.35, min(grid_px.y, 44.0 - grid_px.y));
			float telem_grid = max(grid_x, grid_y) * smoothstep(0.12, 0.85, radial_r2) * 0.14;

			vec3 hacked = desat
				+ wire_col * (edge_fine * 0.78 + edge_hot * 0.34)
				+ safe_gold * warm_target * 0.36
				+ safe_cyan * telem_grid;

			float scan = 0.945 + 0.055 * sin(FRAGCOORD.y * 1.55 - TIME * 15.0);
			col = mix(col, hacked * scan, hack);
		}

		// 4. EMP Cyan-Gold Ring Flash, Arc Crest & Damage Crimson Vignette
		if (emp_ring > 0.0 || emp_crest > 0.0) {
			vec3 emp_body = mix(safe_cyan, safe_gold, 0.35) * emp_ring * 0.52;
			vec3 emp_flash = mix(safe_cyan, vec3(1.0, 0.98, 0.92), 0.55) * emp_crest * 0.65;
			float scan_buzz = 0.92 + 0.08 * sin(FRAGCOORD.y * 3.2 + TIME * 42.0);
			col += (emp_body + emp_flash) * scan_buzz;
		}
		if (damage_trauma > 0.001) {
			float vig = smoothstep(0.18, 0.78, radial_r2);
			col = mix(col, vec3(0.85, 0.05, 0.12), vig * trauma * 0.55);
		}

		COLOR = vec4(max(col, vec3(0.0)), 1.0);
	}
}
