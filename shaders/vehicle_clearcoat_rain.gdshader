shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Protocol: Boilermaker — Material-True Automotive Metallic Flake, Clearcoat & Scrolling Rain Beads
// Zero texture taps (0.0 MB VRAM), vehicle-local metric space (zero driving swim, zero TANGENT dependency).
// Kept strictly outside MaterialLibrary.get_shader_paths() / validate_all_shaders() (7-shader E2E lock).

global uniform float global_rain_wetness;

uniform vec3 base_albedo : source_color = vec3(0.036, 0.042, 0.054);
uniform vec3 flake_tint : source_color = vec3(0.42, 0.48, 0.58);
uniform float base_metallic : hint_range(0.0, 1.0) = 0.62;
uniform float base_roughness : hint_range(0.04, 0.90) = 0.24;
uniform float clearcoat_strength : hint_range(0.0, 1.0) = 0.92;
uniform float clearcoat_rough : hint_range(0.02, 0.40) = 0.05;
uniform float flake_strength : hint_range(0.0, 1.0) = 0.34;
uniform float rain_bead_strength : hint_range(0.0, 2.0) = 1.0;
uniform float rocker_y_min : hint_range(-1.0, 2.0) = 0.20;
uniform float rocker_y_max : hint_range(0.0, 3.0) = 0.62;
uniform float rocker_grime_strength : hint_range(0.0, 1.0) = 0.58;
uniform float cockpit_ssr_damp : hint_range(0.0, 1.0) = 0.0;
uniform bool use_instance_color_tint = false;

varying vec3 v_local_pos;
varying vec3 v_local_normal;
varying vec3 v_world_normal;
varying vec4 v_vert_color;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len = length(v);
	return (len > 1e-5) ? (v / len) : fallback;
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3((p + vec2(17.13, 31.71)).xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3((p + vec2(17.13, 31.71)).xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

vec3 hash33(vec3 p) {
	vec3 p3 = fract((p + vec3(13.7, 29.3, 47.1)) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yxx) * p3.zyx);
}

float value_noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

// Fast 1-pass analytical hood/roof raindrop domes (squared-distance, zero sqrt)
vec3 eval_flat_rain_beads(vec2 uv_m, float t) {
	vec2 p = uv_m * 16.5;
	vec2 id = floor(p);
	vec2 gv = fract(p) - 0.5;
	vec2 h = hash22(id);
	vec2 d = gv - (h - 0.5) * 0.52;
	float dist_sq = dot(d, d);
	float pulse = 0.86 + 0.14 * sin(t * 2.0 + h.x * 24.0);
	float rad = (0.15 + 0.17 * h.y) * pulse;
	float r_out_sq = rad * rad;
	float r_in_sq = r_out_sq * 0.28;
	float mask = (1.0 - smoothstep(r_in_sq, max(r_out_sq, r_in_sq + 1e-4), dist_sq)) * step(0.26, h.x);
	return vec3(d * (mask * 4.4), mask);
}

// Fast 1-pass analytical downward-scrolling side-panel gravity rivulets (squared-distance, zero sqrt)
vec3 eval_vertical_rivulets(vec2 uv_m, float t) {
	vec2 st = uv_m * vec2(11.5, 3.6);
	vec2 id = floor(st);
	vec2 gv = fract(st);
	vec2 h = hash22(id);
	float active = step(0.24, h.x);

	float speed = 0.24 + 0.22 * h.y;
	float phase = t * speed + h.x * 6.28318;
	float drop_y = fract(1.0 - fract(phase * 0.35 + h.y));
	float wig = sin(uv_m.y * 15.0 + h.x * 18.0) * 0.072;
	float drop_x = 0.5 + (h.x - 0.5) * 0.52 + wig;

	vec2 dh = (gv - vec2(drop_x, drop_y)) * vec2(1.0, 2.2);
	float head = (1.0 - smoothstep(0.008, 0.042, dot(dh, dh))) * active;

	float above = smoothstep(drop_y - 0.02, drop_y + 0.05, gv.y);
	float tail_fade = clamp(1.0 - (gv.y - drop_y) * 1.45, 0.0, 1.0);
	float dx_trail = gv.x - drop_x;
	float trail_w = 0.070 * (0.45 + 0.55 * tail_fade);
	float trail = (1.0 - smoothstep(trail_w * 0.35, max(trail_w, trail_w * 0.35 + 1e-4), abs(dx_trail))) * above * tail_fade * active;

	vec2 grad = dh * (head * 3.8) + vec2(dx_trail * 5.0, -0.32) * (trail * 0.65);
	return vec3(grad, clamp(head + trail * 0.78, 0.0, 1.0));
}

void vertex() {
	v_local_pos = VERTEX;
	v_local_normal = safe_normalize(NORMAL, vec3(0.0, 1.0, 0.0));
	v_world_normal = safe_normalize(MODEL_NORMAL_MATRIX * NORMAL, vec3(0.0, 1.0, 0.0));
	v_vert_color = COLOR;
}

void fragment() {
	// Unconditional derivative evaluation (100% SPIR-V derivative-safe!)
	float fw_local = length(fwidth(v_local_pos));
	float bead_fade = 1.0 - smoothstep(0.018, 0.058, fw_local);
	float flake_fade = 1.0 - smoothstep(0.006, 0.028, fw_local);

	vec3 ln = safe_normalize(v_local_normal, vec3(0.0, 1.0, 0.0));
	vec3 wn = safe_normalize(v_world_normal, vec3(0.0, 1.0, 0.0));
	vec3 base_n = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));
	vec3 v_dir = safe_normalize(VIEW, vec3(0.0, 0.0, 1.0));

	float wet = clamp(global_rain_wetness, 0.0, 1.0);
	float rain_expose = smoothstep(-0.20, 0.16, wn.y);

	// 1. Wet Lower-Rocker Road-Spray Grime Gradient (local Y height + organic splash noise)
	float y_span = max(rocker_y_max - rocker_y_min, 0.05);
	float h_norm = clamp((v_local_pos.y - rocker_y_min) / y_span, 0.0, 1.0);
	float grime = 0.0;
	if (h_norm < 0.99 && rocker_grime_strength > 0.01 && cockpit_ssr_damp < 0.99) {
		float splash_n = value_noise2(vec2(v_local_pos.z * 2.4 + v_local_pos.x * 1.6, v_local_pos.y * 5.2));
		float grime_raw = 1.0 - smoothstep(0.0, 0.88, h_norm + (splash_n - 0.5) * 0.34);
		grime = clamp(grime_raw * rocker_grime_strength * mix(0.45, 1.0, wet) * (1.0 - cockpit_ssr_damp), 0.0, 1.0);
	}

	// 2. Fast Dominant-Axis Slope-Aware Local Rain Beads & Scrolling Rivulets (1-2 passes max!)
	float bead_mask = 0.0;
	if (bead_fade > 0.01 && wet > 0.02 && rain_expose > 0.01 && rain_bead_strength > 0.01 && cockpit_ssr_damp < 0.5) {
		float flat_slope = smoothstep(0.48, 0.82, abs(wn.y));
		vec3 local_perturb = vec3(0.0);
		if (flat_slope > 0.02) {
			vec3 ry = eval_flat_rain_beads(v_local_pos.xz, TIME);
			local_perturb += vec3(ry.x, 0.0, ry.y) * flat_slope;
			bead_mask += ry.z * flat_slope;
		}
		float side_w = 1.0 - flat_slope;
		if (side_w > 0.02) {
			bool use_x = (abs(ln.x) >= abs(ln.z));
			vec2 side_uv = use_x ? vec2(v_local_pos.z, v_local_pos.y) : vec2(v_local_pos.x, v_local_pos.y);
			vec3 rs = eval_vertical_rivulets(side_uv, TIME);
			vec3 sp = use_x ? vec3(0.0, rs.y, rs.x) : vec3(rs.x, rs.y, 0.0);
			local_perturb += sp * side_w;
			bead_mask += rs.z * side_w;
		}
		bead_mask = clamp(bead_mask * wet * rain_expose * bead_fade * (1.0 - grime * 0.72), 0.0, 1.0);
		float n_scale = 0.24 * wet * rain_expose * bead_fade * rain_bead_strength * (1.0 - grime * 0.72);
		vec3 tang_local = local_perturb - ln * dot(local_perturb, ln);
		vec3 view_p = (VIEW_MATRIX * vec4(MODEL_NORMAL_MATRIX * tang_local, 0.0)).xyz;
		NORMAL = safe_normalize(base_n - view_p * n_scale, base_n);
	}

	// 3. Fast Single-Pass Automotive Metallic Flake + Pearlescent View-Angle Flop (zero pow!)
	float ndotv = clamp(dot(NORMAL, v_dir), 0.0, 1.0);
	vec3 paint_rgb = base_albedo;
	if (use_instance_color_tint) {
		paint_rgb *= max(v_vert_color.rgb, vec3(0.02));
	}
	vec3 flop_albedo = mix(paint_rgb * 0.76, paint_rgb * 1.08, sqrt(max(ndotv, 1e-5)));

	float flake_sparkle = 0.0;
	if (flake_strength > 0.001 && flake_fade > 0.01 && cockpit_ssr_damp < 0.5) {
		vec3 fh = hash33(floor(v_local_pos * 120.0));
		vec3 fn_v = safe_normalize(base_n + (fh - 0.5) * 0.42, base_n);
		float a = clamp(dot(fn_v, v_dir), 0.0, 1.0);
		float a2 = a * a;
		float a4 = a2 * a2;
		float a8 = a4 * a4;
		float spark = smoothstep(0.70, 0.97, fh.z) * a8 * flake_fade;
		flake_sparkle = clamp(spark * flake_strength * (1.0 - grime * 0.85), 0.0, 0.65);
	}

	// Wet dark porosity/film sheen + lower rocker road-spray grime blending
	vec3 wet_paint = flop_albedo * mix(1.0, 0.86, wet * rain_expose) + flake_tint * (flake_sparkle * 0.24);
	vec3 road_grime_col = vec3(0.032, 0.035, 0.040);
	ALBEDO = mix(wet_paint, road_grime_col, grime * 0.62);

	// 4. Dual-Lobe PBR Roughness + Optical Clearcoat + Cockpit SSR Safety Clamp
	float paint_rough = clamp(
		base_roughness * mix(1.0, 0.72, wet * rain_expose) - bead_mask * 0.12 - flake_sparkle * 0.06,
		0.08,
		0.85
	);
	float final_rough = mix(paint_rough, 0.58, grime);
	float final_metal = base_metallic * (1.0 - grime * 0.65);
	float final_coat = clamp(mix(clearcoat_strength * 0.78, clearcoat_strength, wet) * (1.0 - grime * 0.70), 0.0, 1.0);
	float final_coat_r = clamp(mix(clearcoat_rough * 1.85, clearcoat_rough, wet) * (1.0 - bead_mask * 0.45) + grime * 0.26, 0.02, 0.65);

	// Cockpit interior SSR hygiene hook (LocomotiveCab A-pillars in VP05 stay 100% SSR-shimmer-free!)
	if (cockpit_ssr_damp > 0.01) {
		final_rough = mix(final_rough, max(final_rough, 0.76), cockpit_ssr_damp);
		final_metal = mix(final_metal, min(final_metal, 0.35), cockpit_ssr_damp);
		final_coat = mix(final_coat, final_coat * 0.20, cockpit_ssr_damp);
		final_coat_r = mix(final_coat_r, max(final_coat_r, 0.38), cockpit_ssr_damp);
	}

	ROUGHNESS = final_rough;
	METALLIC = final_metal;
	SPECULAR = clamp(mix(0.55, 0.72, wet * rain_expose) * (1.0 - grime * 0.35), 0.25, 0.85);
	CLEARCOAT = final_coat;
	CLEARCOAT_ROUGHNESS = final_coat_r;

	// Preserve baked .glb linear cavity AO (COLOR_0) when not using MultiMesh tint
	float ao_val = use_instance_color_tint ? 1.0 : clamp(v_vert_color.r, 0.45, 1.0);
	AO = mix(0.52, 1.0, ao_val);
	AO_LIGHT_AFFECT = 0.58;
}
