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

void fragment() {
	float trauma = clamp(damage_trauma, 0.0, 1.0);
	float hack = clamp(hack_mode_blend, 0.0, 1.0);
	bool emp_active = (emp_progress > 0.001 && emp_progress < 1.0);

	// Exact 1-tap identity pass-through when all effects are inactive
	if (damage_trauma <= 0.001 && hack_mode_blend <= 0.001 && !emp_active) {
		COLOR = vec4(texture(screen_tex, SCREEN_UV).rgb, 1.0);
	} else {
		vec2 uv = SCREEN_UV;
		float aspect_x = max(SCREEN_PIXEL_SIZE.y / max(SCREEN_PIXEL_SIZE.x, 1e-6), 1e-6);
		vec2 aspect = vec2(aspect_x, 1.0);
		vec2 centered = (uv - 0.5) * aspect;
		float radial_r2 = dot(centered, centered);

		// 1. Expanding Gaussian EMP Refractive Shockwave Ring (isotropic & UB-free)
		float emp_ring = 0.0;
		if (emp_active) {
			vec2 d_vec = (uv - emp_screen_uv) * aspect;
			float d = length(d_vec);
			float ring_w = 0.065;
			float diff = (d - emp_progress) / ring_w;
			emp_ring = exp(-(diff * diff)) * (1.0 - emp_progress);
			vec2 dir = d > 1e-5 ? d_vec / d : vec2(0.0);
			uv = clamp(uv + (dir / aspect) * emp_ring * 0.028, vec2(0.0), vec2(1.0));
		}

		// 2. Radial Chromatic Aberration (Damage + EMP fringe + subtle Hack lens)
		float ca_amount = (trauma * 0.016 + emp_ring * 0.022 + hack * 0.003) * (0.25 + radial_r2 * 1.8);
		vec3 col;
		if (ca_amount > 1e-5) {
			vec2 ca_dir = (uv - 0.5) * ca_amount;
			float r = texture(screen_tex, clamp(uv + ca_dir, vec2(0.0), vec2(1.0))).r;
			float g = texture(screen_tex, uv).g;
			float b = texture(screen_tex, clamp(uv - ca_dir, vec2(0.0), vec2(1.0))).b;
			col = vec3(r, g, b);
		} else {
			col = texture(screen_tex, uv).rgb;
		}

		vec3 safe_gold = max(hack_tint_gold, vec3(0.0));
		vec3 safe_cyan = max(hack_tint_cyan, vec3(0.0));

		// 3. Cyber-Deck Hack Mode: 3x3 Sobel Wireframe + Gold/Cyan Grading (zero overhead when off)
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
			float edge = smoothstep(0.14, 0.55, sqrt(gx * gx + gy * gy));

			float lum = luma(col);
			float warm_target = smoothstep(0.45, 0.92, col.r - col.b * 0.35);
			vec3 desat = mix(vec3(lum * 0.45), col, 0.35) * vec3(0.70, 0.88, 1.08);
			vec3 wire_col = mix(safe_cyan, safe_gold, warm_target);
			vec3 hacked = desat + wire_col * edge * 0.85 + safe_gold * warm_target * 0.35;

			float scan = 0.94 + 0.06 * sin(FRAGCOORD.y * 1.6 - TIME * 16.0);
			col = mix(col, hacked * scan, hack);
		}

		// 4. EMP Cyan-Gold Ring Flash & Damage Crimson Vignette
		if (emp_ring > 0.0) {
			col += mix(safe_cyan, safe_gold, 0.4) * emp_ring * 0.55;
		}
		if (damage_trauma > 0.001) {
			float vig = smoothstep(0.18, 0.78, radial_r2);
			col = mix(col, vec3(0.85, 0.05, 0.12), vig * trauma * 0.55);
		}

		COLOR = vec4(max(col, vec3(0.0)), 1.0);
	}
}
