shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float global_rain_wetness;

uniform vec3 asphalt_base : source_color = vec3(0.115, 0.120, 0.132);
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
		mix(hash22(i).x, hash22(i + vec2(1.0, 0.0)).x, f.x),
		mix(hash22(i + vec2(0.0, 1.0)).x, hash22(i + vec2(1.0, 1.0)).x, f.x),
		f.y
	);
}

// Voronoi F2 - F1 distance for freeze-thaw asphalt fissures
float voronoi_cracks(vec2 p) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float f1 = 8.0;
	float f2 = 8.0;
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 o = hash22(n + g);
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < f1) {
				f2 = f1;
				f1 = d;
			} else if (d < f2) {
				f2 = d;
			}
		}
	}
	return sqrt(max(f2, 0.0)) - sqrt(max(f1, 0.0));
}

// 3x3 neighbor-seamless concentric raindrop ripple perturbation (world XZ)
vec2 raindrop_ripples(vec2 p, float t) {
	vec2 base_cell = floor(p);
	vec2 base_frac = fract(p);
	vec2 accum = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 offset = vec2(float(i), float(j));
			vec2 rnd = hash22(base_cell + offset);
			float phase = fract(t * 0.85 + rnd.x);
			vec2 drop_pos = offset + 0.15 + rnd * 0.70;
			vec2 delta = base_frac - drop_pos;
			float dist = length(delta);
			float radius = phase * 0.65;
			float band = 1.0 - smoothstep(0.0, 0.18, abs(dist - radius));
			float wave = sin((dist - radius) * 54.0) * exp(-dist * 5.5) * (1.0 - phase) * band;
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

	// Aggregate bitumen gravel & tar patches
	float gravel = noise2d(wp * 85.0) * 0.65 + noise2d(wp * 210.0) * 0.35;
	float tar_patch = smoothstep(0.58, 0.64, noise2d(wp * 0.22));
	vec3 albedo = asphalt_base * (0.78 + 0.45 * gravel) * mix(1.0, 0.68, tar_patch);

	// Domain-warped Voronoi freeze-thaw cracks (darkened in linear space)
	vec2 warp = vec2(noise2d(wp * 1.7), noise2d(wp * 1.7 + 19.3)) * 0.45;
	float crack_d = voronoi_cracks(wp * 0.85 + warp);
	float crack = 1.0 - smoothstep(0.008, 0.032, crack_d);
	albedo = mix(albedo, albedo * 0.22, crack * 0.85);

	// Unconditional screen-space derivatives for AA lane markings (meter-scaled UV.y)
	const float DASH_CYCLE_M = 8.5;
	float fw_x = clamp(fwidth(UV.x), 0.0005, 0.015);
	float dash_u = UV.y / DASH_CYCLE_M;
	float dash_fw = clamp(fwidth(dash_u), 0.002, 0.25);

	// Procedural traffic lane markings along UV.x (road width) & meter-scaled UV.y (road spline)
	float paint_mask = 0.0;
	if (enable_lane_markings) {
		float in_road = step(0.0, UV.x) * step(UV.x, 1.0);
		float line_half = 0.0055;

		float dash_phase = fract(dash_u);
		float dash = smoothstep(0.05 - dash_fw, 0.05 + dash_fw, dash_phase)
		           * (1.0 - smoothstep(0.45 - dash_fw, 0.45 + dash_fw, dash_phase));

		float wear_macro = mix(0.38, 1.0, smoothstep(0.24, 0.72, noise2d(wp * 4.8)));
		float wear_chip = mix(0.65, 1.0, smoothstep(0.18, 0.55, noise2d(wp * 17.0)));
		float wear = wear_macro * wear_chip * (1.0 - crack * 0.85) * in_road;

		// Solid white shoulders at UV.x = 0.04 & 0.96
		float edge_d = min(abs(UV.x - 0.04), abs(UV.x - 0.96));
		float shoulder = (1.0 - smoothstep(line_half - fw_x, line_half + fw_x, edge_d)) * wear;

		float lanes = clamp(road_lanes, 1.0, 4.0);
		float dbl_yellow = 0.0;
		float lane_line = 0.0;
		if (lanes >= 1.5 && lanes < 2.5) {
			float cy_d = abs(abs(UV.x - 0.50) - 0.012);
			dbl_yellow = (1.0 - smoothstep(line_half - fw_x, line_half + fw_x, cy_d)) * wear;
		} else if (lanes >= 2.5 && lanes < 3.5) {
			float cy_d = abs(abs(UV.x - 0.347) - 0.012);
			dbl_yellow = (1.0 - smoothstep(line_half - fw_x, line_half + fw_x, cy_d)) * wear;
			float lw_d = abs(UV.x - 0.653);
			lane_line = (1.0 - smoothstep(line_half - fw_x, line_half + fw_x, lw_d)) * dash * wear;
		} else if (lanes >= 3.5) {
			float cy_d = abs(abs(UV.x - 0.50) - 0.012);
			dbl_yellow = (1.0 - smoothstep(line_half - fw_x, line_half + fw_x, cy_d)) * wear;
			float lw_d = min(abs(UV.x - 0.27), abs(UV.x - 0.73));
			lane_line = (1.0 - smoothstep(line_half - fw_x, line_half + fw_x, lw_d)) * dash * wear;
		}

		albedo = mix(albedo, yellow_paint, dbl_yellow);
		albedo = mix(albedo, white_paint, clamp(lane_line + shoulder, 0.0, 1.0));
		paint_mask = clamp(dbl_yellow + lane_line + shoulder, 0.0, 1.0);
	}

	// Zero-leak puddle field gated by global_rain_wetness & puddle_coverage
	float wet = clamp(global_rain_wetness, 0.0, 1.0);
	float cov = clamp(puddle_coverage, 0.0, 1.0);
	float puddle_field = noise2d(wp * 0.16) * 0.65 + noise2d(wp * 0.48) * 0.35 + crack * 0.12;
	float threshold = mix(1.08, 0.85 - cov * 0.95, wet);
	float puddle = smoothstep(threshold - 0.06, threshold + 0.05, puddle_field)
	             * smoothstep(0.0, 0.05, wet)
	             * smoothstep(0.0, 0.04, cov);
	float damp = clamp(wet * 0.85 + puddle, 0.0, 1.0);

	albedo = pow(max(albedo, vec3(0.001)), vec3(1.0 + 0.48 * damp));

	// Scale-invariant Mikkelsen road micro-bump flattened inside standing water + ripples
	float height = gravel * 0.35 - crack * 0.9 + paint_mask * 0.25;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhdx = dFdx(height);
	float dhdy = dFdy(height);
	vec3 base_n = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));
	vec3 road_n = perturb_normal_mikkelsen(base_n, dpdx, dpdy, dhdx, dhdy, 0.012, 3.0);

	vec2 rip = (puddle > 0.01 && wet > 0.02) ? (raindrop_ripples(wp * 2.2, TIME) * wet * 0.045) : vec2(0.0);
	vec3 world_water_n = safe_normalize(vec3(rip.x, 1.0, rip.y), vec3(0.0, 1.0, 0.0));
	vec3 water_n = safe_normalize((VIEW_MATRIX * vec4(world_water_n, 0.0)).xyz, v_view_up);
	NORMAL = safe_normalize(mix(road_n, water_n, puddle * 0.95), base_n);

	float dry_rough = mix(0.86, 0.55, paint_mask);
	float damp_rough = mix(dry_rough, 0.24, wet);

	ALBEDO = albedo;
	ROUGHNESS = mix(damp_rough, 0.035, puddle);
	SPECULAR = mix(0.45, 0.85, puddle);
	METALLIC = 0.0;
	AO = mix(0.45, 1.0, clamp(v_vert_color.r, 0.0, 1.0)) * (1.0 - crack * 0.35);
	AO_LIGHT_AFFECT = 0.65;
}
