shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float global_rain_wetness;

uniform vec3 limestone_light : source_color = vec3(0.845, 0.818, 0.758);
uniform vec3 limestone_warm : source_color = vec3(0.765, 0.728, 0.655);
uniform vec3 grime_color : source_color = vec3(0.190, 0.182, 0.168);
uniform vec2 block_size = vec2(0.86, 0.42);
uniform float joint_width : hint_range(0.002, 0.015) = 0.005;
uniform float bump_scale : hint_range(0.1, 3.0) = 1.15;

// CC0 Photogrammetry PBR extension (default use_photogrammetry=false preserves procedural fallback)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform bool use_photogrammetry = false;
uniform float tex_tile_m : hint_range(0.5, 8.0) = 3.50;
uniform float tex_lod_bias : hint_range(-1.0, 3.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_vert_color;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len = length(v);
	return (len > 1e-5) ? (v / len) : fallback;
}

vec3 triplanar_weights(vec3 world_n) {
	vec3 n2 = world_n * world_n;
	vec3 n4 = n2 * n2;
	vec3 w = n4 * n4;
	return w / max(w.x + w.y + w.z, 1e-5);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3((p + vec2(17.13, 31.71)).xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float fbm2_stone(vec2 p) {
	return noise2(p) * 0.65 + noise2(p * 2.09 + vec2(13.7, 29.1)) * 0.35;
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

// Returns vec4(albedo.rgb, height) and outputs analytical anti-moire ashlar seam [0=joint, 1=block face],
// chamfered block bevel lip mask, distance detail_fade, per-block roughness, and oolite micro-roughness.
vec4 eval_ashlar(
	vec2 uv,
	vec2 fw_uv,
	out float out_seam,
	out float out_bevel,
	out float out_detail_fade,
	out float out_blk_rough,
	out float out_micro_rough
) {
	vec2 safe_block = max(block_size, vec2(0.05));
	float row = floor(uv.y / safe_block.y);
	float stagger = mod(row, 2.0) * 0.5;
	float col = floor((uv.x / safe_block.x) + stagger);
	vec2 local = vec2(fract((uv.x / safe_block.x) + stagger), fract(uv.y / safe_block.y)) * safe_block;
	vec2 block_id = vec2(col, row);
	float block_rnd = hash12(block_id);
	float block_rnd2 = hash12(block_id + vec2(37.1, 91.7));

	vec2 edge = min(local, safe_block - local);
	float d = min(edge.x, edge.y);
	float fw_max = max(fw_uv.x, fw_uv.y);
	float safe_jw = max(joint_width, 0.0005);
	float aa_w = max(safe_jw * 1.6, fw_max * 0.85);
	float e0 = max(safe_jw * 0.35 - fw_max * 0.20, 0.0);
	float e1 = max(safe_jw * 0.5 + aa_w, e0 + 1e-4);
	float seam_raw = smoothstep(e0, e1, d);
	float detail_fade = 1.0 - smoothstep(safe_block.y * 0.18, safe_block.y * 0.78, fw_max);
	float joint_area = clamp((safe_jw * 2.2 / safe_block.x) + (safe_jw * 2.2 / safe_block.y), 0.0, 0.18);
	float seam = mix(1.0 - joint_area, seam_raw, detail_fade);
	out_seam = seam;
	out_detail_fade = detail_fade;

	// Chamfered block-edge wear highlight + arris catchlight
	float bevel_w = max(safe_jw * 3.8, fw_max * 0.9);
	float bevel_d = smoothstep(e0, max(e1 + bevel_w, e0 + 1e-4), d);
	float bevel_lip = seam_raw * (1.0 - smoothstep(e1, max(e1 + bevel_w * 1.4, e1 + 1e-4), d)) * detail_fade;
	out_bevel = bevel_lip;

	// MESO (0.5-3m): Per-block tilted Bedford sedimentary strata + calcite/stylolite mineral veins
	float macro_mineral = fbm2_stone(uv * 1.15 + vec2(4.3, 11.7));
	float strata_y = uv.y * 12.5 + (block_rnd - 0.5) * uv.x * 1.4 + block_rnd * 7.3;
	float strata_macro = fbm2_stone(vec2(uv.x * 2.0, strata_y));
	float bedding_fine = (detail_fade > 0.002)
		? mix(0.5, noise2(vec2(uv.x * 4.5, uv.y * 30.0 + block_rnd * 11.0)), detail_fade)
		: 0.5;
	float stylolite = 0.0;
	if (detail_fade > 0.002) {
		float vein_warp = noise2(uv * 2.4 + vec2(block_rnd * 5.0, 2.7)) * 1.65;
		float vein_n = noise2(vec2(uv.x * 3.1 + block_rnd * 13.0, uv.y * 9.2 + vein_warp));
		stylolite = (1.0 - smoothstep(0.0, 0.13, abs(vein_n - 0.5))) * detail_fade * seam_raw;
	}

	// MICRO (2-15cm): Strictly fwidth()-attenuated oolitic fossil grain -> albedo + normal + roughness
	float oolite_fade = 1.0 - smoothstep(0.0025, 0.018, fw_max);
	float oolite = (oolite_fade > 0.002)
		? mix(0.5, noise2(uv * 92.0) * 0.60 + noise2(uv * 210.0) * 0.40, oolite_fade)
		: 0.5;

	float tone_avg = clamp(0.45 + 0.25 * (macro_mineral - 0.5) + 0.22 * (strata_macro - 0.5), 0.0, 1.0);
	float tone_blk = clamp(0.12 + 0.64 * block_rnd + 0.24 * strata_macro + 0.14 * (bedding_fine - 0.5), 0.0, 1.0);
	vec3 col_stone = mix(limestone_warm, limestone_light, mix(tone_avg, tone_blk, detail_fade));
	float block_var = mix(0.95 + 0.10 * macro_mineral, 0.82 + 0.34 * block_rnd2, detail_fade);
	col_stone *= block_var * (0.91 + 0.16 * oolite) * (1.0 - stylolite * 0.15);
	col_stone = mix(col_stone * 0.42, col_stone, seam);
	col_stone *= (1.0 + bevel_lip * 0.08);

	out_blk_rough = (block_rnd2 - 0.5) * 0.18 * detail_fade;
	out_micro_rough = (oolite - 0.5) * 0.24 * oolite_fade;

	float h = (bevel_d * (0.82 + 0.18 * block_rnd2)
		+ seam_raw * (0.14 * strata_macro + 0.08 * bedding_fine + 0.11 * (oolite - 0.5) * oolite_fade - stylolite * 0.06)
		- (1.0 - seam_raw) * 0.44) * detail_fade;
	return vec4(col_stone, h);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = safe_normalize(MODEL_NORMAL_MATRIX * NORMAL, vec3(0.0, 1.0, 0.0));
	float is_default_white = step(0.995, min(min(COLOR.r, COLOR.g), min(COLOR.b, COLOR.a)));
	v_vert_color = mix(COLOR, vec4(1.0, 0.0, 0.0, 0.0), is_default_white);
}

void fragment() {
	vec3 world_n = safe_normalize(v_world_normal, vec3(0.0, 1.0, 0.0));
	vec3 w = triplanar_weights(world_n);

	// Unconditional world-space derivatives for derivative-safe axis-gated triplanar textureGrad() & AA
	vec3 dpdx_w = dFdx(v_world_pos);
	vec3 dpdy_w = dFdy(v_world_pos);
	vec3 fw_wp = abs(dpdx_w) + abs(dpdy_w);
	float fw_p = max(max(fw_wp.x, fw_wp.y), fw_wp.z);
	vec3 base_n = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));

	vec4 s = vec4(0.0);
	float seam_tri = 0.0;
	float bevel_tri = 0.0;
	float detail_fade_tri = 0.0;
	float blk_rough_tri = 0.0;
	float micro_rough_tri = 0.0;
	float grime_noise = 0.0;
	float ws_tri = 0.0;
	float streak_hi_fade = 1.0 - smoothstep(0.015, 0.075, fw_p);

	vec3 scan_arm = vec3(1.0, 0.928, 0.0);
	vec3 world_ntan_accum = vec3(0.0);
	float nz_accum = 0.0;

	if (use_photogrammetry) {
		// World-space axis-gated n^8 triplanar CC0 photogrammetry (stone_tile_wall, OpenGL +Y RNM)
		float inv_tile = 1.0 / max(tex_tile_m, 0.5);
		float lod_scale = exp2(clamp(tex_lod_bias, -1.0, 3.0));
		float grad_scale = inv_tile * lod_scale;
		vec3 scan_alb_accum = vec3(0.0);
		vec3 scan_arm_accum = vec3(0.0);

		if (w.x > 0.01) {
			vec2 uv_x = vec2(v_world_pos.z, -v_world_pos.y) * inv_tile;
			vec2 ddx_x = vec2(dpdx_w.z, -dpdx_w.y) * grad_scale;
			vec2 ddy_x = vec2(dpdy_w.z, -dpdy_w.y) * grad_scale;
			scan_alb_accum += textureGrad(albedo_tex, uv_x, ddx_x, ddy_x).rgb * w.x;
			vec2 nxy_x = textureGrad(normal_tex, uv_x, ddx_x, ddy_x).rg * 2.0 - 1.0;
			float nz_x = sqrt(max(1.0 - clamp(dot(nxy_x, nxy_x), 0.0, 0.999), 1e-4));
			scan_arm_accum += textureGrad(arm_tex, uv_x, ddx_x, ddy_x).rgb * w.x;
			float sx = (world_n.x >= 0.0) ? 1.0 : -1.0;
			world_ntan_accum += vec3(0.0, nxy_x.y, sx * nxy_x.x) * w.x;
			nz_accum += nz_x * w.x;
			grime_noise += noise2(vec2(v_world_pos.z * 3.8, v_world_pos.y * 0.42)) * w.x;
		}
		if (w.y > 0.01) {
			vec2 uv_y = v_world_pos.xz * inv_tile;
			vec2 ddx_y = dpdx_w.xz * grad_scale;
			vec2 ddy_y = dpdy_w.xz * grad_scale;
			scan_alb_accum += textureGrad(albedo_tex, uv_y, ddx_y, ddy_y).rgb * w.y;
			vec2 nxy_y = textureGrad(normal_tex, uv_y, ddx_y, ddy_y).rg * 2.0 - 1.0;
			float nz_y = sqrt(max(1.0 - clamp(dot(nxy_y, nxy_y), 0.0, 0.999), 1e-4));
			scan_arm_accum += textureGrad(arm_tex, uv_y, ddx_y, ddy_y).rgb * w.y;
			float sy = (world_n.y >= 0.0) ? 1.0 : -1.0;
			world_ntan_accum += vec3(nxy_y.x, 0.0, -sy * nxy_y.y) * w.y;
			nz_accum += nz_y * w.y;
			grime_noise += noise2(v_world_pos.xz * 2.8) * w.y;
		}
		if (w.z > 0.01) {
			vec2 uv_z = vec2(v_world_pos.x, -v_world_pos.y) * inv_tile;
			vec2 ddx_z = vec2(dpdx_w.x, -dpdx_w.y) * grad_scale;
			vec2 ddy_z = vec2(dpdy_w.x, -dpdy_w.y) * grad_scale;
			scan_alb_accum += textureGrad(albedo_tex, uv_z, ddx_z, ddy_z).rgb * w.z;
			vec2 nxy_z = textureGrad(normal_tex, uv_z, ddx_z, ddy_z).rg * 2.0 - 1.0;
			float nz_z = sqrt(max(1.0 - clamp(dot(nxy_z, nxy_z), 0.0, 0.999), 1e-4));
			scan_arm_accum += textureGrad(arm_tex, uv_z, ddx_z, ddy_z).rgb * w.z;
			float sz = (world_n.z >= 0.0) ? 1.0 : -1.0;
			world_ntan_accum += vec3(sz * nxy_z.x, nxy_z.y, 0.0) * w.z;
			nz_accum += nz_z * w.z;
			grime_noise += noise2(vec2(v_world_pos.x * 3.8, v_world_pos.y * 0.42)) * w.z;
		}
		ws_tri = grime_noise;

		// Preserve variant tint modulation normalized around default linear limestone_light (sRGB 0.845, 0.818, 0.758)
		const vec3 REF_STONE_LIN = vec3(0.6820, 0.6350, 0.5350);
		vec3 raw_ratio = clamp(limestone_light / REF_STONE_LIN, vec3(0.55), vec3(1.45));
		vec3 variant_tint = clamp(mix(vec3(1.0), raw_ratio, 0.78) * vec3(1.03, 1.00, 0.95), vec3(0.60), vec3(1.38));

		scan_arm = scan_arm_accum;
		s = vec4(scan_alb_accum * variant_tint, 0.0);
		// Ashlar joint mask derived from scanned ARM.r micro-AO (ao_mean=0.9631)
		float joint_mask = clamp((0.95 - scan_arm.r) / 0.30, 0.0, 1.0);
		seam_tri = 1.0 - joint_mask;
		detail_fade_tri = 1.0 - smoothstep(0.02, 0.12, fw_p);
	} else {
		if (w.x > 0.01) {
			float seam_x = 1.0;
			float bev_x = 0.0;
			float df_x = 1.0;
			float br_x = 0.0;
			float mr_x = 0.0;
			s += eval_ashlar(v_world_pos.zy, fw_wp.zy, seam_x, bev_x, df_x, br_x, mr_x) * w.x;
			seam_tri += seam_x * w.x;
			bevel_tri += bev_x * w.x;
			detail_fade_tri += df_x * w.x;
			blk_rough_tri += br_x * w.x;
			micro_rough_tri += mr_x * w.x;
			grime_noise += fbm2_stone(vec2(v_world_pos.z * 3.8, v_world_pos.y * 0.42)) * w.x;
			float ws_x = noise2(vec2(v_world_pos.z * 6.5, v_world_pos.y * 0.75)) * 0.60
			           + mix(0.5, noise2(vec2(v_world_pos.z * 14.0 + 3.1, v_world_pos.y * 1.4 + TIME * 1.1)), streak_hi_fade) * 0.40;
			ws_tri += ws_x * w.x;
		}
		if (w.y > 0.01) {
			float seam_y = 1.0;
			float bev_y = 0.0;
			float df_y = 1.0;
			float br_y = 0.0;
			float mr_y = 0.0;
			s += eval_ashlar(v_world_pos.xz, fw_wp.xz, seam_y, bev_y, df_y, br_y, mr_y) * w.y;
			seam_tri += seam_y * w.y;
			bevel_tri += bev_y * w.y;
			detail_fade_tri += df_y * w.y;
			blk_rough_tri += br_y * w.y;
			micro_rough_tri += mr_y * w.y;
			grime_noise += fbm2_stone(v_world_pos.xz * 2.8) * w.y;
			ws_tri += noise2(v_world_pos.xz * 4.5 + vec2(0.0, TIME * 0.35)) * w.y;
		}
		if (w.z > 0.01) {
			float seam_z = 1.0;
			float bev_z = 0.0;
			float df_z = 1.0;
			float br_z = 0.0;
			float mr_z = 0.0;
			s += eval_ashlar(v_world_pos.xy, fw_wp.xy, seam_z, bev_z, df_z, br_z, mr_z) * w.z;
			seam_tri += seam_z * w.z;
			bevel_tri += bev_z * w.z;
			detail_fade_tri += df_z * w.z;
			blk_rough_tri += br_z * w.z;
			micro_rough_tri += mr_z * w.z;
			grime_noise += fbm2_stone(vec2(v_world_pos.x * 3.8, v_world_pos.y * 0.42)) * w.z;
			float ws_z = noise2(vec2(v_world_pos.x * 6.5, v_world_pos.y * 0.75)) * 0.60
			           + mix(0.5, noise2(vec2(v_world_pos.x * 14.0 + 3.1, v_world_pos.y * 1.4 + TIME * 1.1)), streak_hi_fade) * 0.40;
			ws_tri += ws_z * w.z;
		}
	}

	// --- MACRO SCALE (10-30m world-space, evaluated ONCE per fragment) ---
	vec2 macro_p = vec2(v_world_pos.x + v_world_pos.z * 0.67, v_world_pos.y * 0.58) * 0.052;
	float macro_damp = use_photogrammetry
		? noise2(macro_p)
		: (noise2(macro_p) * 0.62 + noise2(macro_p * 2.17 + vec2(9.3, 14.1)) * 0.38);
	float damp_blotch = smoothstep(0.34, 0.74, macro_damp);
	float macro_tone = use_photogrammetry ? mix(macro_damp, grime_noise, 0.35) : noise2(macro_p * 0.58 + vec2(17.9, 5.3));

	// Rising ground splash-zone capillary wicking (0.0-1.42m) + State St curb road-spray (Y <= 0.26m)
	float is_tunnel = step(v_world_pos.y, -4.0);
	float ground_y = mix(0.0, -12.0, is_tunnel);
	float h_ground = max(v_world_pos.y - ground_y, 0.0);
	float vert_mask = 1.0 - smoothstep(0.55, 0.92, abs(world_n.y));
	float wick_noise = (grime_noise - 0.5) * 0.50 + (macro_damp - 0.5) * 0.45;
	float splash_h = max(h_ground + wick_noise * 0.42, 0.0);
	float ground_splash = (1.0 - smoothstep(0.04, 1.42, splash_h)) * vert_mask;
	float contact_wick = (1.0 - smoothstep(0.0, 0.36, h_ground)) * vert_mask;
	float curb_spray = (1.0 - smoothstep(0.04, 0.26, h_ground)) * (1.0 - vert_mask) * smoothstep(0.28, 0.78, grime_noise);

	// Vertical cornice / belt-course / window-sill rain-runoff grime + underside drip
	float under_drip = clamp(-world_n.y, 0.0, 1.0) * 0.48;
	float ao_v = clamp(v_vert_color.r, 0.0, 1.0);
	float weather_v = clamp(v_vert_color.g, 0.0, 1.0);
	float streak_aa = 1.0 - smoothstep(0.04, 0.24, fw_p);
	float vertical_stain = vert_mask * smoothstep(0.42, 0.82, grime_noise) * (0.35 + 0.65 * streak_aa)
	                     * (0.24 + 0.58 * (1.0 - ao_v) + 0.48 * weather_v);
	float grime = clamp(
		((1.0 - ao_v) * 0.62 + weather_v * 0.52 + under_drip) * (0.55 + 0.75 * grime_noise)
		+ vertical_stain * 0.52
		+ contact_wick * 0.38
		+ curb_spray * 0.32,
		0.0, 0.62
	);

	vec3 albedo = mix(s.rgb, grime_color, grime);
	if (use_photogrammetry) {
		albedo *= mix(0.92, 1.07, macro_tone);
	}

	// Dynamic rain wetness + rising capillary base wicking + animated runoff streaks + underside cornice drip
	float rain_w = clamp(global_rain_wetness, 0.0, 1.0);
	float wet_streak = smoothstep(0.52, 0.84, ws_tri) * (0.35 + 0.65 * vert_mask);
	float wet = clamp(
		rain_w * (0.34 + 0.48 * max(world_n.y, 0.0) + 0.24 * damp_blotch + 0.38 * wet_streak + 0.22 * under_drip)
		+ ground_splash * (0.38 + 0.44 * rain_w)
		+ contact_wick * 0.32
		+ curb_spray * 0.26 * rain_w,
		0.0, 1.0
	);

	// Porous Bedford limestone moisture absorption (dramatic wet plinth grounding in VP03 & VP07!)
	albedo *= mix(1.0, 0.76, damp_blotch * (0.28 + 0.72 * rain_w));
	albedo *= mix(1.0, 0.54, ground_splash * (0.45 + 0.55 * rain_w)) * mix(1.0, 0.72, contact_wick);
	albedo *= mix(1.0, 0.78, curb_spray);
	albedo = pow(max(albedo, vec3(0.001)), vec3(1.0 + 0.14 * wet));

	float roughness = 0.82;
	if (use_photogrammetry) {
		// Calibrate Poly Haven stone_tile_wall roughness into realistic porous wet limestone (>= 0.57 SSR early-exit)
		float scan_r_var = clamp((scan_arm.g - 0.928) * 3.5, -0.08, 0.08);
		float dry_rough = clamp(scan_arm.g + scan_r_var * 0.35 + (macro_damp - 0.5) * 0.06, 0.82, 0.96);
		float wet_face_r = clamp(0.62 + scan_r_var * 0.55 - damp_blotch * 0.04 - ground_splash * 0.04 - curb_spray * 0.03 - under_drip * 0.03, 0.57, 0.78);
		float wet_joint_r = mix(0.78, 0.68, ground_splash);
		float damp_rough = mix(dry_rough, mix(wet_joint_r, wet_face_r, seam_tri), wet);
		roughness = mix(damp_rough, 0.57, clamp(wet_streak * rain_w * 0.75 + ground_splash * rain_w * 0.35 + curb_spray * rain_w * 0.30, 0.0, 1.0) * seam_tri);
		roughness = clamp(roughness, 0.57, 0.96);

		// Explicit world-space RNM transformed once into view space (ZERO INV_VIEW_MATRIX)
		float n_amp = clamp(bump_scale / 1.15, 0.4, 2.0) * 1.15 * (1.0 - 0.24 * wet);
		vec3 world_n_final = safe_normalize(world_n * max(nz_accum, 1e-4) + world_ntan_accum * n_amp, world_n);
		NORMAL = safe_normalize((VIEW_MATRIX * vec4(world_n_final, 0.0)).xyz, base_n);
	} else {
		// Scale-invariant Mikkelsen screen-space derivative normal perturbation
		vec3 dpdx = dFdx(VERTEX);
		vec3 dpdy = dFdy(VERTEX);
		float dhdx = dFdx(s.a);
		float dhdy = dFdy(s.a);
		float bump_m = max(bump_scale, 0.0) * 0.026 * clamp(detail_fade_tri * 0.5 + 0.5, 0.0, 1.0) * (1.0 - 0.30 * wet);
		NORMAL = perturb_normal_mikkelsen(base_n, dpdx, dpdy, dhdx, dhdy, bump_m, 3.8);

		float dry_rough = mix(0.88, clamp(0.78 + blk_rough_tri, 0.64, 0.90), seam_tri);
		float wet_face_r = clamp(0.62 + blk_rough_tri * 0.45 - damp_blotch * 0.04 - ground_splash * 0.04, 0.57, 0.78);
		float wet_joint_r = 0.76;
		float damp_rough = mix(dry_rough, mix(wet_joint_r, wet_face_r, seam_tri), wet);
		roughness = mix(damp_rough, 0.57, clamp(wet_streak * rain_w + ground_splash * rain_w * 0.35, 0.0, 1.0) * seam_tri);
		roughness = clamp(roughness + micro_rough_tri * (1.0 - wet_streak * 0.6) - bevel_tri * 0.04, 0.57, 0.94);
	}

	ALBEDO = max(albedo, vec3(0.004));
	ROUGHNESS = roughness;
	SPECULAR = clamp(mix(0.46, 0.78, clamp(wet * 0.78 + wet_streak * rain_w * 0.42, 0.0, 1.0)) + bevel_tri * 0.09, 0.0, 1.0);
	float stone_ao = use_photogrammetry ? mix(0.42, 1.0, scan_arm.r) : mix(0.62, 1.0, seam_tri);
	AO = clamp(mix(0.54, 1.0, ao_v) * stone_ao * (1.0 - contact_wick * 0.16), 0.22, 1.0);
	AO_LIGHT_AFFECT = 0.46;
}
