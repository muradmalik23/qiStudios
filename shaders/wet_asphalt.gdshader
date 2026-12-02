shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float global_rain_wetness;

uniform vec3 asphalt_base : source_color = vec3(0.285, 0.295, 0.315);
uniform vec3 yellow_paint : source_color = vec3(0.920, 0.660, 0.095);
uniform vec3 white_paint : source_color = vec3(0.860, 0.875, 0.890);
uniform float puddle_coverage : hint_range(0.0, 1.0) = 0.58;
uniform bool enable_lane_markings = true;
uniform float road_lanes : hint_range(1.0, 4.0) = 2.0;

varying vec3 v_world_pos;
varying vec3 v_view_up;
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

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

// ALU-light ridged hairline tar-seam fractures (early-gated to occasional weathered patches)
float weathered_tar_seams(vec2 p) {
	float patch_gate = smoothstep(0.58, 0.80, noise2d(p * 0.16 + vec2(11.3, 5.7)));
	if (patch_gate <= 0.01) {
		return 0.0;
	}
	vec2 q = vec2(noise2d(p * 0.65 + vec2(3.1, 7.4)), noise2d(p * 0.65 + vec2(17.9, 2.3))) - 0.5;
	float n = noise2d(p * 0.95 + q * 0.75);
	float ridge = 1.0 - abs(n * 2.0 - 1.0);
	float r2 = ridge * ridge;
	return r2 * r2 * patch_gate;
}

// Fast 2x2 centered seamless concentric raindrop ripple perturbation (world XZ)
vec2 raindrop_ripples(vec2 wp, float t) {
	vec2 p = wp * 2.15;
	vec2 shifted = p - vec2(0.5);
	vec2 base_cell = floor(shifted);
	vec2 base_frac = fract(shifted);
	vec2 accum = vec2(0.0);
	for (int j = 0; j <= 1; j++) {
		for (int i = 0; i <= 1; i++) {
			vec2 offset = vec2(float(i), float(j));
			vec2 rnd = hash22(base_cell + offset);
			float phase = fract(t * 0.92 + rnd.x);
			vec2 drop_pos = offset + 0.18 + rnd * 0.64;
			vec2 delta = base_frac - drop_pos;
			float dist = length(delta);
			float radius = phase * 0.46;
			float band = 1.0 - smoothstep(0.0, 0.14, abs(dist - radius));
			float decay = (1.0 - phase) * (1.0 - phase);
			float wave = sin((dist - radius) * 56.0) * exp(-dist * 5.8) * decay * band;
			vec2 dir = (dist > 1e-4) ? (delta / dist) : vec2(0.0);
			accum += dir * wave;
		}
	}
	return accum;
}

vec3 perturb_normal_mikkelsen(vec3 base_n, vec3 dpdx, vec3 dpdy, float dhdx, float dhdy, float scale_m, float max_slope) {
	vec3 r1 = cross(dpdy, base_n);
	vec3 r2 = cross(base_n, dpdx);
	float det = dot(dpdx, r1);
	float abs_det = abs(det);
	float area_bound = length(dpdx) * length(dpdy);
	if (abs_det > 1e-12 && abs_det > 1e-4 * area_bound) {
		vec3 surf_grad = (dhdx * r1 + dhdy * r2) / det;
		vec3 perturb = surf_grad * scale_m;
		float p_len = length(perturb);
		if (p_len > max_slope) {
			perturb *= (max_slope / p_len);
		}
		return safe_normalize(base_n - perturb, base_n);
	}
	return base_n;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_view_up = safe_normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
	v_vert_color = COLOR;
}

void fragment() {
	vec2 wp = v_world_pos.xz;

	// Unconditional world-space footprint for derivative-safe gravel, crack & ripple AA
	vec2 fw_wp = fwidth(wp);
	float fw_w = max(fw_wp.x, fw_wp.y);
	float g_med_fade = 1.0 - smoothstep(0.008, 0.045, fw_w);
	float g_hi_fade = 1.0 - smoothstep(0.003, 0.018, fw_w);

	// Band-limited bitumen mineral aggregate, macro asphalt wear & tar repair patches (distance-gated ALU)
	float macro_a = noise2d(wp * 0.32 + vec2(3.7, 9.1));
	float macro_wear = macro_a * 0.62 + noise2d(wp * 1.15 + vec2(17.2, 5.4)) * 0.38;
	float gravel_med = (g_med_fade > 0.01) ? mix(0.5, noise2d(wp * 28.0), g_med_fade) : 0.5;
	float gravel_hi = (g_hi_fade > 0.01) ? mix(0.5, noise2d(wp * 85.0) * 0.65 + noise2d(wp * 195.0) * 0.35, g_hi_fade) : 0.5;
	float gravel = gravel_med * 0.45 + gravel_hi * 0.55;
	float tar_patch = smoothstep(0.60, 0.68, noise2d(wp * 0.22 + vec2(8.1, 2.3)));
	vec3 albedo = asphalt_base * (0.76 + 0.36 * gravel + 0.16 * (macro_wear - 0.5)) * mix(1.0, 0.74, tar_patch);

	// Sparse weathered hairline tar-sealant seams (realistic Indiana asphalt, zero Voronoi tile grid)
	float crack_fade = 1.0 - smoothstep(0.014, 0.055, fw_w);
	float seam_raw = (crack_fade > 0.01) ? weathered_tar_seams(wp * 0.55) : 0.0;
	float crack = smoothstep(0.72, 0.96, seam_raw) * crack_fade;
	albedo = mix(albedo, albedo * 0.56, crack * 0.52);

	// Unconditional screen-space derivatives for AA lane markings (meter-scaled UV.y)
	const float DASH_CYCLE_M = 8.5;
	float fw_x = clamp(fwidth(UV.x), 0.0005, 0.015);
	float dash_u = UV.y / DASH_CYCLE_M;
	float dash_fw = clamp(fwidth(dash_u), 0.002, 0.25);

	// Procedural traffic lane markings along UV.x (road width) & meter-scaled UV.y (road spline)
	float paint_mask = 0.0;
	float tire_track = 0.0;
	if (enable_lane_markings) {
		float in_road = step(0.0, UV.x) * step(UV.x, 1.0);
		float line_half = 0.0055;

		float dash_phase = fract(dash_u);
		float dash = smoothstep(0.05 - dash_fw, 0.05 + dash_fw, dash_phase)
		           * (1.0 - smoothstep(0.45 - dash_fw, 0.45 + dash_fw, dash_phase));

		// Solid white shoulders at UV.x = 0.04 & 0.96
		float edge_d = min(abs(UV.x - 0.04), abs(UV.x - 0.96));
		float shoulder_raw = (1.0 - smoothstep(line_half - fw_x, line_half + fw_x, edge_d)) * in_road;

		float lanes = clamp(road_lanes, 1.0, 4.0);
		float dbl_yellow_raw = 0.0;
		float lane_line_raw = 0.0;
		if (lanes >= 1.5 && lanes < 2.5) {
			float cy_d = abs(abs(UV.x - 0.50) - 0.012);
			dbl_yellow_raw = (1.0 - smoothstep(line_half - fw_x, line_half + fw_x, cy_d)) * in_road;
		} else if (lanes >= 2.5 && lanes < 3.5) {
			float cy_d = abs(abs(UV.x - 0.347) - 0.012);
			dbl_yellow_raw = (1.0 - smoothstep(line_half - fw_x, line_half + fw_x, cy_d)) * in_road;
			float lw_d = abs(UV.x - 0.653);
			lane_line_raw = (1.0 - smoothstep(line_half - fw_x, line_half + fw_x, lw_d)) * dash * in_road;
		} else if (lanes >= 3.5) {
			float cy_d = abs(abs(UV.x - 0.50) - 0.012);
			dbl_yellow_raw = (1.0 - smoothstep(line_half - fw_x, line_half + fw_x, cy_d)) * in_road;
			float lw_d = min(abs(UV.x - 0.27), abs(UV.x - 0.73));
			lane_line_raw = (1.0 - smoothstep(line_half - fw_x, line_half + fw_x, lw_d)) * dash * in_road;
		}

		// Evaluate paint wear noise strictly on pixels inside painted lane markings (~3% of road!)
		float raw_any = dbl_yellow_raw + lane_line_raw + shoulder_raw;
		if (raw_any > 0.005) {
			float wear_macro = mix(0.38, 1.0, smoothstep(0.24, 0.72, noise2d(wp * 4.8)));
			float wear_chip = mix(0.65, 1.0, smoothstep(0.18, 0.55, noise2d(wp * 17.0)));
			float wear = wear_macro * wear_chip * (1.0 - crack * 0.85);
			float dbl_yellow = dbl_yellow_raw * wear;
			float white_m = clamp((lane_line_raw + shoulder_raw) * wear, 0.0, 1.0);
			albedo = mix(albedo, yellow_paint, dbl_yellow);
			albedo = mix(albedo, white_paint, white_m);
			paint_mask = clamp(dbl_yellow + white_m, 0.0, 1.0);
		}

		// Subtle polished wet wheel-track sheen along traffic lanes (UV.x)
		float lane_u = fract(UV.x * lanes);
		float tire_d = min(abs(lane_u - 0.28), abs(lane_u - 0.72));
		tire_track = (1.0 - smoothstep(0.04, 0.16, tire_d)) * in_road * (1.0 - paint_mask);
		albedo *= mix(1.0, 0.90, tire_track);
	}

	// Organic domain-warped puddles calibrated to ~42-48% liquid-mirror coverage + wet shoreline halo
	float wet = clamp(global_rain_wetness, 0.0, 1.0);
	float cov = clamp(puddle_coverage, 0.0, 1.0);
	vec2 p_warp = vec2(macro_a - 0.5, noise2d(wp * 0.10 + vec2(19.7, 8.3)) - 0.5) * 3.8;
	float puddle_field = noise2d((wp + p_warp) * 0.11) * 0.62
	                   + noise2d((wp + p_warp * 0.5) * 0.31) * 0.28
	                   + macro_wear * 0.10
	                   + crack * 0.08
	                   + tire_track * 0.045;
	float threshold = mix(1.04, 0.74 - cov * 0.42, wet);
	float rain_gate = smoothstep(0.0, 0.05, wet) * smoothstep(0.0, 0.04, cov);
	float puddle = smoothstep(threshold - 0.042, threshold + 0.032, puddle_field) * rain_gate;
	float puddle_rim = smoothstep(threshold - 0.14, threshold - 0.02, puddle_field) * (1.0 - puddle) * rain_gate;
	float damp = clamp(wet * 0.84 + puddle_rim * 0.14 + puddle * 0.26, 0.0, 1.0);

	// Physically grounded wet dark-slate bitumen darkening with crisp micro-aggregate contrast
	albedo = pow(max(albedo, vec3(0.001)), vec3(1.0 + 0.12 * damp));

	// Scale-invariant Mikkelsen road micro-bump flattened inside standing water + puddle ripples
	float height = gravel * 0.40 - crack * 0.35 + paint_mask * 0.20;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhdx = dFdx(height);
	float dhdy = dFdy(height);
	vec3 base_n = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));
	vec3 road_n = perturb_normal_mikkelsen(base_n, dpdx, dpdy, dhdx, dhdy, 0.014, 3.0);

	float rip_fade = 1.0 - smoothstep(0.008, 0.030, fw_w);
	vec2 rip = (puddle > 0.04 && wet > 0.02 && rip_fade > 0.01)
		? (raindrop_ripples(wp, TIME) * wet * rip_fade * 0.042)
		: vec2(0.0);
	vec3 world_water_n = safe_normalize(vec3(rip.x, 1.0, rip.y), vec3(0.0, 1.0, 0.0));
	vec3 water_n = safe_normalize((VIEW_MATRIX * vec4(world_water_n, 0.0)).xyz, v_view_up);
	NORMAL = safe_normalize(mix(road_n, water_n, clamp(puddle * 0.98 + puddle_rim * 0.22, 0.0, 1.0)), base_n);

	// Subtle quartz mineral aggregate micro-glint outside puddles
	float glint_fade = 1.0 - smoothstep(0.0025, 0.018, fw_w);
	float quartz_glint = (glint_fade > 0.01 && puddle < 0.85)
		? (smoothstep(0.92, 0.995, noise2d(wp * 135.0)) * glint_fade * (1.0 - puddle) * (1.0 - paint_mask))
		: 0.0;

	// High-contrast PBR separation: textured damp bitumen (~0.44-0.52) vs crisp wet SSR puddles (0.025)
	float dry_rough = mix(0.88, 0.56, paint_mask);
	float damp_rough = mix(dry_rough, mix(0.46, 0.34, paint_mask), wet);
	damp_rough = clamp(damp_rough + (gravel - 0.5) * 0.14 - tar_patch * 0.08 - crack * 0.18 - tire_track * (0.06 + 0.08 * wet), 0.20, 0.94);
	float damp_with_rim = mix(damp_rough, 0.20, puddle_rim);

	ALBEDO = albedo;
	ROUGHNESS = mix(damp_with_rim, 0.025, puddle);
	SPECULAR = clamp(mix(0.48, 0.72, clamp(puddle + puddle_rim * 0.45, 0.0, 1.0)) + quartz_glint * 0.18 * (1.0 - puddle) + crack * 0.06 * (1.0 - puddle), 0.0, 1.0);
	METALLIC = 0.0;
	AO = mix(0.58, 1.0, clamp(v_vert_color.r, 0.0, 1.0)) * (1.0 - crack * 0.16);
	AO_LIGHT_AFFECT = 0.45;
}
