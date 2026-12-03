shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float global_rain_wetness;

uniform vec3 asphalt_base : source_color = vec3(0.285, 0.295, 0.315);
uniform vec3 yellow_paint : source_color = vec3(0.920, 0.660, 0.095);
uniform vec3 white_paint : source_color = vec3(0.860, 0.875, 0.890);
uniform float puddle_coverage : hint_range(0.0, 1.0) = 0.58;
uniform bool enable_lane_markings = true;
uniform float road_lanes : hint_range(1.0, 4.0) = 2.0;

// CC0 Photogrammetry PBR extension (default use_photogrammetry=false preserves procedural fallback)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform bool use_photogrammetry = false;
uniform float tex_tile_m : hint_range(0.5, 8.0) = 3.60;
uniform float tex_lod_bias : hint_range(-1.0, 3.0) = 0.0;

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

// Jagged directional rubberized tar-sealed fatigue cracks (no smooth topographic loops, no tile grid)
float jagged_tar_seams(vec2 p, float fw_w) {
	float patch_gate = smoothstep(0.56, 0.78, noise2d(p * 0.14 + vec2(11.3, 5.7)));
	if (patch_gate <= 0.01) {
		return 0.0;
	}
	// Multi-scale angular jagged jitter breaks smooth value-noise contours into crisp pavement cracks
	float j_coarse = (noise2d(p * 1.15 + vec2(3.1, 7.4)) - 0.5) * 0.34;
	float j_fine = (noise2d(p * 4.35 + vec2(17.9, 2.3)) - 0.5) * 0.11;
	float j_ortho = (noise2d(p * 2.10 + vec2(29.4, 13.8)) - 0.5) * 0.24;

	// Sparse longitudinal & transverse thermal fracture families (irregular ~5.5m / ~7.2m spacing)
	float s_long = abs(fract((p.x * 0.19 + j_coarse + j_fine)) - 0.5) * 2.0;
	float s_tran = abs(fract((p.y * 0.15 + j_ortho + j_fine * 0.8)) - 0.5) * 2.0;
	float ridge_long = 1.0 - s_long;
	float ridge_tran = (1.0 - s_tran) * smoothstep(0.42, 0.72, noise2d(p * 0.35 + vec2(6.2, 19.1)));
	float ridge = max(ridge_long, ridge_tran);

	// Band-limited hairline width (1.5-3cm real tar seam, strictly e0 < e1 for SPIR-V)
	float w_lo = clamp(0.955 - fw_w * 0.95, 0.84, 0.955);
	float w_hi = min(w_lo + 0.038, 0.998);
	return smoothstep(w_lo, w_hi, ridge) * patch_gate;
}

// Seamless 2x2 concentric capillary raindrop ripples (lower-frequency 34 rad/cell -> zero TAA shimmer)
vec2 raindrop_ripple_layer(vec2 wp, float scale, float speed, float t, vec2 seed_off) {
	vec2 p = wp * scale + seed_off;
	vec2 shifted = p - vec2(0.5);
	vec2 base_cell = floor(shifted);
	vec2 base_frac = fract(shifted);
	vec2 accum = vec2(0.0);
	for (int j = 0; j <= 1; j++) {
		for (int i = 0; i <= 1; i++) {
			vec2 offset = vec2(float(i), float(j));
			vec2 rnd = hash22(base_cell + offset);
			float phase = fract(t * speed + rnd.x);
			vec2 drop_pos = offset + 0.18 + rnd * 0.64;
			vec2 delta = base_frac - drop_pos;
			float dist = length(delta);
			float radius = phase * 0.45;
			float center_mask = smoothstep(0.0, 0.055, dist);
			float band = 1.0 - smoothstep(0.0, 0.175, abs(dist - radius));
			float fade_in = smoothstep(0.0, 0.10, phase);
			float inv_p = max(1.0 - phase, 0.0);
			float decay = (inv_p * inv_p) * fade_in;
			float wave = sin((dist - radius) * 34.0) * (1.0 / (1.0 + dist * dist * 16.0)) * decay * band * center_mask;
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

	// Unconditional world-space footprint & derivatives (uniform control flow — SPIR-V safe)
	vec2 dpdx_xz = dFdx(wp);
	vec2 dpdy_xz = dFdy(wp);
	vec2 fw_wp = abs(dpdx_xz) + abs(dpdy_xz);
	float fw_w = max(fw_wp.x, fw_wp.y);
	float g_med_fade = 1.0 - smoothstep(0.008, 0.042, fw_w);
	float g_hi_fade = 1.0 - smoothstep(0.0025, 0.015, fw_w);
	vec3 base_n = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));

	// Synchronized macro noise (MUST stay bit-identical to road_markings_decal.gdshader:61-67!)
	float macro_a = noise2d(wp * 0.24 + vec2(3.7, 9.1));
	float macro_b = noise2d(wp * 0.09 + vec2(19.7, 8.3));
	float macro_wear = macro_a * 0.58 + noise2d(wp * 0.85 + vec2(17.2, 5.4)) * 0.42;
	float tar_patch = smoothstep(0.62, 0.72, noise2d(wp * 0.18 + vec2(8.1, 2.3)));

	vec3 albedo = asphalt_base;
	float gravel = 0.5;
	vec2 scan_nxy = vec2(0.0);
	float scan_nz = 1.0;
	vec3 scan_arm = vec3(1.0, 0.458, 0.0);

	if (use_photogrammetry) {
		// Planar world-space CC0 Asphalt026C photogrammetry (3 L2-cached textureGrad taps total)
		float inv_tile = 1.0 / max(tex_tile_m, 0.5);
		float lod_scale = exp2(clamp(tex_lod_bias, -1.0, 3.0));
		float grad_scale = inv_tile * lod_scale;
		vec2 uv_p = wp * inv_tile;
		vec2 ddx_p = dpdx_xz * grad_scale;
		vec2 ddy_p = dpdy_xz * grad_scale;

		vec3 scan_alb = textureGrad(albedo_tex, uv_p, ddx_p, ddy_p).rgb;
		scan_nxy = textureGrad(normal_tex, uv_p, ddx_p, ddy_p).rg * 2.0 - 1.0;
		scan_nz = sqrt(max(1.0 - clamp(dot(scan_nxy, scan_nxy), 0.0, 0.999), 1e-4));
		scan_arm = textureGrad(arm_tex, uv_p, ddx_p, ddy_p).rgb;

		// Calibrate Asphalt026C linear reflectance (~0.031) against asphalt_base (~0.071) so Lagarde
		// wet darkening lands naturally in [0.015, 0.032] linear without crushing aggregate detail
		float base_lum = dot(asphalt_base, vec3(0.2126, 0.7152, 0.0722));
		vec3 base_chroma = asphalt_base / max(base_lum, 1e-4);
		vec3 asphalt_cal = mix(vec3(1.0), clamp(base_chroma, vec3(0.75), vec3(1.25)), 0.55)
		                 * clamp(base_lum / 0.034, 0.65, 2.45);
		albedo = scan_alb * asphalt_cal * (0.90 + 0.20 * (macro_wear - 0.5)) * mix(1.0, 0.74, tar_patch);

		// Real scanned aggregate/crack AO drives puddle shoreline pebble poke-through
		gravel = clamp((scan_arm.r - 0.72) / 0.26, 0.0, 1.0);
	} else {
		// 3-scale procedural spatial breakup fallback: macro wear + meso tar patch + band-limited aggregate
		float gravel_med = (g_med_fade > 0.01) ? mix(0.5, noise2d(wp * 24.0), g_med_fade) : 0.5;
		float gravel_hi = (g_hi_fade > 0.01)
			? mix(0.5, noise2d(wp * 72.0) * 0.68 + noise2d(wp * 155.0) * 0.32, g_hi_fade)
			: 0.5;
		gravel = gravel_med * 0.55 + gravel_hi * 0.45;
		albedo = asphalt_base * (0.78 + 0.34 * gravel + 0.18 * (macro_wear - 0.5)) * mix(1.0, 0.70, tar_patch);
	}

	// Jagged rubberized tar-sealed cracks (procedural FBM only on fallback; 4K scan already has scanned cracks in ARM.r!)
	float crack = 0.0;
	if (use_photogrammetry) {
		crack = clamp((0.68 - scan_arm.r) * 1.85, 0.0, 1.0);
	} else {
		float crack_fade = 1.0 - smoothstep(0.010, 0.042, fw_w);
		crack = (crack_fade > 0.01) ? (jagged_tar_seams(wp, fw_w) * crack_fade) : 0.0;
	}
	albedo = mix(albedo, albedo * 0.36, crack * 0.82);

	// Unconditional screen-space derivatives for AA spline-aligned lane markings (meter-scaled UV.y)
	const float DASH_CYCLE_M = 8.5;
	float fw_x = clamp(fwidth(UV.x), 0.0005, 0.015);
	float dash_u = UV.y / DASH_CYCLE_M;
	float dash_fw = clamp(fwidth(dash_u), 0.002, 0.25);

	// Road ribbon geometry (UV.x in [0,1] on all 7 campus roads when enable_lane_markings == true)
	float in_road = enable_lane_markings ? (step(0.0, UV.x) * step(UV.x, 1.0)) : 0.0;
	float curb_dist = min(UV.x, 1.0 - UV.x);
	float crown_dryness = in_road * (1.0 - smoothstep(0.04, 0.38, abs(UV.x - 0.50)));
	float gutter_zone = in_road * (1.0 - smoothstep(0.012, 0.135, curb_dist));
	float curb_crevice_ao = mix(1.0, mix(0.46, 1.0, smoothstep(0.0, 0.055, curb_dist)), in_road);

	float paint_mask = 0.0;
	float tire_track = 0.0;
	if (enable_lane_markings) {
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

		// Thermoplastic paint wear evaluated strictly on painted pixels (~3% of road area)
		float raw_any = dbl_yellow_raw + lane_line_raw + shoulder_raw;
		if (raw_any > 0.005) {
			float wear_macro = mix(0.42, 1.0, smoothstep(0.22, 0.72, noise2d(wp * 4.6)));
			float wear_chip = mix(0.68, 1.0, smoothstep(0.18, 0.54, noise2d(wp * 16.5)));
			float scan_crack_chip = use_photogrammetry ? smoothstep(0.60, 0.80, scan_arm.r) : 1.0;
			float wear = wear_macro * wear_chip * mix(0.55, 1.0, scan_crack_chip) * (1.0 - crack * 0.88);
			float dbl_yellow = dbl_yellow_raw * wear;
			float white_m = clamp((lane_line_raw + shoulder_raw) * wear, 0.0, 1.0);
			albedo = mix(albedo, yellow_paint, dbl_yellow);
			albedo = mix(albedo, white_paint, white_m);
			paint_mask = clamp(dbl_yellow + white_m, 0.0, 1.0);
		}

		// Longitudinal worn wheel-rut sheen along traffic lanes (modulated along UV.y to break uniformity)
		float lane_u = fract(UV.x * lanes);
		float tire_d = min(abs(lane_u - 0.28), abs(lane_u - 0.72));
		float rut_mod = mix(0.68, 1.0, macro_a);
		tire_track = (1.0 - smoothstep(0.035, 0.165, tire_d)) * in_road * (1.0 - paint_mask) * rut_mod;
		albedo *= mix(1.0, 0.85, tire_track);
	}

	// Height-masked standing puddles + curb gutter pooling + aggregate pebble poke-through shorelines
	// Synchronized EXACTLY with shaders/road_markings_decal.gdshader:61-67!
	float wet = clamp(global_rain_wetness, 0.0, 1.0);
	float cov = clamp(puddle_coverage, 0.0, 1.0);
	vec2 p_warp = vec2(macro_a - 0.5, macro_b - 0.5) * 3.6;
	float macro_dep = noise2d((wp + p_warp) * 0.11) * 0.58
	                + noise2d((wp + p_warp * 0.5) * 0.29) * 0.28
	                + macro_wear * 0.14;
	// Curb gutters collect runoff streams; crowned lane centers drain slightly drier; tire ruts trap water
	float gutter_pool = gutter_zone * mix(0.62, 1.0, macro_b) * 0.24;
	float puddle_field = macro_dep
	                   + gutter_pool
	                   - crown_dryness * 0.09
	                   + tire_track * 0.075
	                   + crack * 0.06
	                   - (gravel - 0.5) * (0.14 * g_med_fade);

	float threshold = mix(1.06, 0.74 - cov * 0.40, wet);
	float rain_gate = smoothstep(0.0, 0.05, wet) * smoothstep(0.0, 0.04, cov);
	float edge_soft = mix(0.034, 0.052, g_med_fade);
	float puddle = smoothstep(threshold - edge_soft, threshold + edge_soft, puddle_field) * rain_gate;
	// Soft capillary damp shoreline halo (no hard dark ring outline!)
	float puddle_rim = smoothstep(threshold - 0.22, threshold + 0.02, puddle_field) * (1.0 - puddle * 0.90) * rain_gate;
	float puddle_ssr_rim = smoothstep(threshold - 0.055, threshold + 0.015, puddle_field) * (1.0 - puddle * 0.90) * rain_gate;
	float damp = clamp(wet * (0.86 - crown_dryness * 0.14) + gutter_zone * wet * 0.14 + puddle_rim * 0.16 + puddle * 0.24, 0.0, 1.0);

	// Porosity-driven diffuse darkening (Lagarde 2012 internal water-film scattering):
	// Porous asphalt darkens to 0.23-0.34x linear; non-porous thermoplastic paint stays ~0.82-0.88x.
	float porosity = mix(0.92 - tar_patch * 0.20, 0.18, paint_mask);
	float porosity_wet = clamp(damp * porosity, 0.0, 1.0);
	float wet_albedo_scale = mix(1.0, mix(0.23, 0.34, crown_dryness), porosity_wet);
	albedo = pow(max(albedo * wet_albedo_scale, vec3(0.001)), vec3(1.0 + 0.08 * porosity_wet));

	vec3 road_n = base_n;
	if (use_photogrammetry) {
		// World-space OpenGL +Y normal basis T=(1,0,0), B=(0,0,-1), N=(0,1,0) -> ZERO INV_VIEW_MATRIX
		float n_amp = mix(0.92, 0.48, wet * clamp(0.55 + tire_track * 0.45 + puddle_rim * 0.35, 0.0, 1.0)) * (1.0 - paint_mask * 0.45);
		vec3 world_road_n = safe_normalize(vec3(scan_nxy.x * n_amp, scan_nz, -scan_nxy.y * n_amp), vec3(0.0, 1.0, 0.0));
		road_n = safe_normalize((VIEW_MATRIX * vec4(world_road_n, 0.0)).xyz, base_n);
	} else {
		// Realistic 2.4-4.8mm Mikkelsen micro-aggregate bump (kills chalky VP02 sandpaper glare!)
		float height = gravel * mix(0.38, 0.24, wet) - crack * 0.28 + paint_mask * 0.14;
		vec3 dpdx = dFdx(VERTEX);
		vec3 dpdy = dFdy(VERTEX);
		float dhdx = dFdx(height);
		float dhdy = dFdy(height);
		float bump_m = mix(0.0048, 0.0024, wet * clamp(0.55 + tire_track * 0.45 + puddle_rim * 0.35, 0.0, 1.0));
		road_n = perturb_normal_mikkelsen(base_n, dpdx, dpdy, dhdx, dhdy, bump_m, 0.52);
	}

	// Crisp fwidth-safe concentric raindrop splash ripples strictly inside standing water
	float rip_fade = 1.0 - smoothstep(0.005, 0.024, fw_w);
	float puddle_depth = smoothstep(0.15, 0.65, puddle);
	vec2 rip = vec2(0.0);
	if (puddle_depth > 0.02 && wet > 0.02 && rip_fade > 0.01) {
		rip = raindrop_ripple_layer(wp, 2.05, 1.12, TIME, vec2(0.0, 0.0));
		rip *= wet * rip_fade * puddle_depth * 0.068;
	}
	vec3 world_water_n = safe_normalize(vec3(rip.x, 1.0, rip.y), vec3(0.0, 1.0, 0.0));
	vec3 water_n = safe_normalize((VIEW_MATRIX * vec4(world_water_n, 0.0)).xyz, v_view_up);
	NORMAL = safe_normalize(mix(road_n, water_n, clamp(puddle * 0.985 + puddle_rim * 0.18, 0.0, 1.0)), base_n);

	// PBR roughness: rough porous aggregate base (>= 0.57 SSR early-exit + glossy CLEARCOAT grazing sheen)
	// vs glossy puddle rims & standing mirror water (0.018 full-res 96-step SSR!)
	float damp_rough = 0.62;
	if (use_photogrammetry) {
		// Calibrate Asphalt026C ARM.g (mean 0.4585, [0.259, 0.761]) into matte dry vs damp aggregate
		float scan_r_dev = clamp((scan_arm.g - 0.458) * 1.40, -0.14, 0.18);
		float dry_rough = mix(clamp(0.84 + scan_r_dev * 0.40, 0.68, 0.94), 0.62, paint_mask);
		float damp_base_rough = mix(dry_rough, mix(clamp(0.64 + scan_r_dev * 0.36, 0.57, 0.78), 0.58, paint_mask), wet);
		damp_rough = clamp(
			damp_base_rough
			+ crown_dryness * 0.06 * wet
			- tar_patch * 0.05
			- crack * 0.06
			- tire_track * (0.04 + 0.05 * wet),
			0.57, 0.94
		);
	} else {
		float dry_rough = mix(0.88, 0.62, paint_mask);
		float damp_base_rough = mix(dry_rough, mix(0.64, 0.58, paint_mask), wet);
		damp_rough = clamp(
			damp_base_rough
			+ (gravel - 0.5) * 0.10
			+ crown_dryness * 0.06 * wet
			- tar_patch * 0.05
			- crack * 0.06
			- tire_track * (0.04 + 0.05 * wet),
			0.57, 0.94
		);
	}
	float damp_with_rim = mix(damp_rough, 0.24, puddle_ssr_rim * 0.72);

	// Exact physical Water IOR 1.333 specular (F0 = 0.0204 -> SPECULAR ~ 0.26-0.28) + Dual-Lobe Wet Film Clearcoat
	// Damp asphalt uses rough aggregate base + sleek water-film CLEARCOAT for long silky grazing ribbons;
	// deep standing water crossfades CLEARCOAT -> 0.0 and uses base lobe (ROUGHNESS=0.018, SPECULAR=0.275).
	float dry_spec = mix(0.42, 0.48, paint_mask);
	float wet_spec = mix(0.32, 0.275, clamp(puddle + puddle_rim * 0.45, 0.0, 1.0));
	float clearcoat_film = clamp(
		wet * (0.42 + 0.28 * tire_track + 0.24 * puddle_rim + 0.18 * gutter_zone) * (1.0 - puddle) * (1.0 - paint_mask * 0.30),
		0.0, 0.72
	);
	float clearcoat_rough = clamp(
		mix(0.24, 0.085, clamp(puddle_rim * 0.75 + tire_track * 0.50 + tar_patch * 0.35 + crack * 0.50, 0.0, 1.0)),
		0.04, 0.40
	);

	ALBEDO = clamp(albedo, vec3(0.0), vec3(1.0));
	ROUGHNESS = clamp(mix(damp_with_rim, 0.018, puddle), 0.015, 0.95);
	SPECULAR = clamp(mix(dry_spec, wet_spec, wet) + crack * 0.08 * (1.0 - puddle), 0.0, 1.0);
	CLEARCOAT = clearcoat_film;
	CLEARCOAT_ROUGHNESS = clearcoat_rough;
	METALLIC = 0.0;
	float scan_ao = use_photogrammetry ? mix(0.45, 1.0, scan_arm.r) : 1.0;
	AO = clamp(mix(0.56, 1.0, clamp(v_vert_color.r, 0.0, 1.0)) * curb_crevice_ao * scan_ao * (1.0 - crack * 0.22), 0.22, 1.0);
	AO_LIGHT_AFFECT = 0.48;
}
