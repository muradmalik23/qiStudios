shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float global_rain_wetness;

uniform vec3 brick_color_a : source_color = vec3(0.545, 0.180, 0.133);
uniform vec3 brick_color_b : source_color = vec3(0.412, 0.125, 0.094);
uniform vec3 clinker_color : source_color = vec3(0.195, 0.095, 0.082);
uniform vec3 mortar_color : source_color = vec3(0.680, 0.655, 0.605);
uniform vec2 brick_size = vec2(0.215, 0.068);
uniform float mortar_thickness : hint_range(0.004, 0.025) = 0.011;
uniform float bevel_width : hint_range(0.002, 0.020) = 0.008;
uniform float normal_strength : hint_range(0.1, 4.0) = 1.65;
uniform float soot_intensity : hint_range(0.0, 1.0) = 0.45;

// CC0 Photogrammetry PBR extension (default use_photogrammetry=false preserves procedural fallback)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform bool use_photogrammetry = false;
uniform float tex_tile_m : hint_range(0.5, 8.0) = 1.50;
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

vec3 hash32(vec2 p) {
	vec3 p3 = fract(vec3((p + vec2(17.13, 31.71)).xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yzz) * p3.zyx);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash32(i).x;
	float b = hash32(i + vec2(1.0, 0.0)).x;
	float c = hash32(i + vec2(0.0, 1.0)).x;
	float d = hash32(i + vec2(1.0, 1.0)).x;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm_oct2(vec2 p) {
	return value_noise(p) * 0.65 + value_noise(p * 2.07 + vec2(13.7, 29.3)) * 0.35;
}

float eval_fissure(vec2 p, float fw_p) {
	vec2 q = vec2(
		value_noise(p * 0.85 + vec2(5.2, 1.3)),
		value_noise(p * 0.85 + vec2(17.4, 9.8))
	) - 0.5;
	float fb = fbm_oct2(p + q * 0.55);
	float r = 1.0 - abs(fb * 2.0 - 1.0);
	float r2 = r * r;
	float ridge = r2 * r2;
	float lo = max(0.84, 0.88 - fw_p * 0.35);
	float vein_run = smoothstep(0.28, 0.72, value_noise(p * 0.48 + vec2(3.1, 8.9)));
	return smoothstep(lo, 0.985, ridge) * vein_run;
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

// Returns vec4(albedo.rgb, height) and outputs mortar mask [0=brick, 1=mortar],
// raw near-field mortar mask, analytical detail_fade, beveled brick rim mask,
// per-brick vitrified roughness variance, and fwidth-attenuated clay micro-roughness.
vec4 eval_brick_plane(
	vec2 uv,
	vec2 fw_uv,
	out float out_mortar_mask,
	out float out_mortar_raw_mask,
	out float out_detail_fade,
	out float out_bevel_rim,
	out float out_brick_rough_var,
	out float out_micro_rough
) {
	vec2 safe_size = max(brick_size, vec2(0.02));
	float row = floor(uv.y / safe_size.y);
	float stagger = mod(row, 2.0) * 0.5;
	float col = floor((uv.x / safe_size.x) + stagger);
	vec2 local = vec2(fract((uv.x / safe_size.x) + stagger), fract(uv.y / safe_size.y)) * safe_size;

	vec3 h = hash32(vec2(col, row));
	float course_var = hash32(vec2(row, 41.7)).x;
	vec2 edge_dist = min(local, safe_size - local);
	float d = min(edge_dist.x, edge_dist.y);

	float fw_max = max(fw_uv.x, fw_uv.y);
	float half_m = max(mortar_thickness * 0.5, 0.001);
	float safe_bevel = max(bevel_width, 0.001);
	float aa_w = max(safe_bevel, fw_max * 0.75);
	float e0 = max(half_m - 0.002 - fw_max * 0.25, 0.0);
	float e1 = max(half_m + aa_w, e0 + 1e-4);
	float mortar_raw = smoothstep(e0, e1, d);
	float detail_fade = 1.0 - smoothstep(safe_size.y * 0.22, safe_size.y * 0.85, fw_max);
	float mortar_area = clamp((mortar_thickness / safe_size.x) + (mortar_thickness / safe_size.y), 0.0, 0.45);
	float mortar = mix(1.0 - mortar_area, mortar_raw, detail_fade);
	out_mortar_mask = 1.0 - mortar;
	out_mortar_raw_mask = 1.0 - mortar_raw;
	out_detail_fade = detail_fade;

	// Beveled brick arris catchlight band
	float rim_outer = max(e1 + max(safe_bevel * 1.9, fw_max * 0.5), e1 + 1e-4);
	out_bevel_rim = mortar_raw * (1.0 - smoothstep(e1, rim_outer, d)) * detail_fade;

	// MESO (0.5-3m): Kiln-lot brick-batch clustering (burnt umber, dusty rose-ochre, ironspot, clinker)
	float batch_n = value_noise(uv * 0.55 + vec2(3.7, 11.3));
	float kiln_mod = mix(0.84, 1.13, clamp((batch_n - 0.16) / 0.68, 0.0, 1.0));

	vec3 warm_umber = brick_color_a * vec3(1.06, 0.98, 0.88);
	vec3 dusty_ochre = mix(brick_color_a, mortar_color, 0.15) * vec3(1.02, 0.92, 0.86);
	vec3 ironspot_dark = mix(brick_color_b, clinker_color, 0.58);

	float tone_mix = clamp(h.x * 0.56 + batch_n * 0.30 + (course_var - 0.5) * 0.24, 0.0, 1.0);
	vec3 b_col = mix(brick_color_b, warm_umber, tone_mix);
	float ochre_w = smoothstep(0.66, 0.90, h.z) * (1.0 - smoothstep(0.72, 0.92, h.y));
	b_col = mix(b_col, dusty_ochre, ochre_w * 0.48);
	float iron_w = smoothstep(0.76, 0.94, h.y);
	b_col = mix(b_col, ironspot_dark, iron_w * 0.72);
	float clink_w = smoothstep(0.92, 0.985, h.y);
	b_col = mix(b_col, clinker_color, clink_w);

	vec3 b_col_avg = mix(mix(brick_color_a, brick_color_b, 0.50), clinker_color, 0.09);

	// MICRO (2-15cm): Strictly fwidth()-attenuated fired-clay pitting & sand-struck grit
	float micro_fade = 1.0 - smoothstep(0.0025, 0.016, fw_max);
	float grain = (detail_fade > 0.002) ? mix(0.5, value_noise(uv * 34.0 + h.xy * 11.0), detail_fade) : 0.5;
	float clay_pit = (micro_fade > 0.002)
		? (value_noise(uv * 64.0 + h.xy * 19.0) * 0.60 + value_noise(uv * 145.0 + h.yz * 7.0) * 0.40)
		: 0.5;

	b_col = mix(b_col_avg, b_col, detail_fade) * kiln_mod * (0.87 + 0.22 * grain + (clay_pit - 0.5) * 0.14 * micro_fade);

	// Per-brick vitrified roughness variance (clinker/ironspot bricks glossier, sand-struck bricks rougher)
	float vitrified = clamp(iron_w * 0.45 + clink_w * 0.55, 0.0, 1.0);
	out_brick_rough_var = (mix(0.10, -0.18, vitrified) + (h.z - 0.5) * 0.14) * detail_fade;
	out_micro_rough = (clay_pit - 0.5) * 0.22 * micro_fade;

	float m_noise = (detail_fade > 0.002) ? mix(0.5, value_noise(uv * 88.0), detail_fade) : 0.5;
	vec3 m_col = mortar_color * (0.82 + 0.30 * m_noise) * mix(0.80, 0.94, detail_fade);
	vec3 col_final = mix(m_col, b_col, mortar);

	float bevel_ramp = smoothstep(e0, max(e1 + safe_bevel * 0.85, e0 + 1e-4), d);
	vec2 face_uv = (local / safe_size) * 2.0 - 1.0;
	float pillow = 1.0 - clamp(dot(face_uv, face_uv) * 0.07, 0.0, 0.12);
	float brick_relief = (bevel_ramp * (0.76 + 0.24 * h.z) * pillow
		+ (grain - 0.5) * 0.16 * mortar_raw
		+ (clay_pit - 0.5) * 0.16 * mortar_raw * micro_fade
		- (1.0 - mortar_raw) * 0.46) * detail_fade;
	return vec4(col_final, brick_relief);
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

	vec4 sample_tri = vec4(0.0);
	float mortar_mask = 0.0;
	float mortar_raw_mask = 0.0;
	float detail_fade_tri = 0.0;
	float bevel_rim = 0.0;
	float brick_rough_tri = 0.0;
	float micro_rough_tri = 0.0;
	float drip = 0.0;
	float rivulet = 0.0;
	float riv_hi_fade = 1.0 - smoothstep(0.012, 0.06, fw_p);

	vec3 scan_arm = vec3(1.0, 0.925, 0.0);
	vec3 world_ntan_accum = vec3(0.0);
	float nz_accum = 0.0;

	if (use_photogrammetry) {
		// World-space axis-gated n^8 triplanar CC0 photogrammetry (3 L2-cached taps on ~98% of walls)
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
			drip += value_noise(vec2(v_world_pos.z, v_world_pos.y * 0.25) * 2.5) * w.x;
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
			drip += value_noise(v_world_pos.xz * 2.5) * w.y;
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
			drip += value_noise(vec2(v_world_pos.x, v_world_pos.y * 0.25) * 2.5) * w.z;
		}
		rivulet = drip;

		// Preserve variant tint calibration normalized around default linear brick_color_a (sRGB 0.545, 0.180, 0.133)
		const vec3 REF_BRICK_LIN = vec3(0.2582, 0.0273, 0.0162);
		float lum_cur = dot(brick_color_a, vec3(0.2126, 0.7152, 0.0722));
		float lum_ref = dot(REF_BRICK_LIN, vec3(0.2126, 0.7152, 0.0722));
		float val_scale = clamp(sqrt(max(lum_cur / max(lum_ref, 1e-4), 0.05)), 0.52, 1.25);
		vec3 raw_ratio = clamp(brick_color_a / REF_BRICK_LIN, vec3(0.35), vec3(1.55));
		vec3 chroma_ratio = raw_ratio / max(dot(raw_ratio, vec3(0.2126, 0.7152, 0.0722)), 0.1);
		vec3 variant_tint = mix(vec3(1.0), clamp(chroma_ratio, vec3(0.72), vec3(1.28)), 0.38) * val_scale;

		scan_arm = scan_arm_accum;
		sample_tri = vec4(scan_alb_accum * variant_tint, 0.0);
		// Derive physical mortar-joint mask directly from scanned ARM.r micro-AO (ao_mean=0.929)
		mortar_mask = clamp((0.92 - scan_arm.r) / 0.34, 0.0, 1.0);
		mortar_raw_mask = mortar_mask;
		detail_fade_tri = 1.0 - smoothstep(0.015, 0.085, fw_p);
	} else {
		if (w.x > 0.01) {
			float m_x = 0.0;
			float mr_x = 0.0;
			float df_x = 0.0;
			float br_x = 0.0;
			float rv_x = 0.0;
			float mrv_x = 0.0;
			sample_tri += eval_brick_plane(v_world_pos.zy, fw_wp.zy, m_x, mr_x, df_x, br_x, rv_x, mrv_x) * w.x;
			mortar_mask += m_x * w.x;
			mortar_raw_mask += mr_x * w.x;
			detail_fade_tri += df_x * w.x;
			bevel_rim += br_x * w.x;
			brick_rough_tri += rv_x * w.x;
			micro_rough_tri += mrv_x * w.x;
			drip += fbm_oct2(vec2(v_world_pos.z, v_world_pos.y * 0.25) * 2.5) * w.x;
			float riv_x = value_noise(vec2(v_world_pos.z * 15.0, v_world_pos.y * 1.45 + TIME * 1.75)) * 0.65
			            + mix(0.5, value_noise(vec2(v_world_pos.z * 32.0 + 7.3, v_world_pos.y * 3.1 + TIME * 2.35)), riv_hi_fade) * 0.35;
			rivulet += riv_x * w.x;
		}
		if (w.y > 0.01) {
			float m_y = 0.0;
			float mr_y = 0.0;
			float df_y = 0.0;
			float br_y = 0.0;
			float rv_y = 0.0;
			float mrv_y = 0.0;
			sample_tri += eval_brick_plane(v_world_pos.xz, fw_wp.xz, m_y, mr_y, df_y, br_y, rv_y, mrv_y) * w.y;
			mortar_mask += m_y * w.y;
			mortar_raw_mask += mr_y * w.y;
			detail_fade_tri += df_y * w.y;
			bevel_rim += br_y * w.y;
			brick_rough_tri += rv_y * w.y;
			micro_rough_tri += mrv_y * w.y;
			drip += fbm_oct2(v_world_pos.xz * 2.5) * w.y;
			rivulet += value_noise(v_world_pos.xz * 8.5 + vec2(0.0, TIME * 0.45)) * w.y;
		}
		if (w.z > 0.01) {
			float m_z = 0.0;
			float mr_z = 0.0;
			float df_z = 0.0;
			float br_z = 0.0;
			float rv_z = 0.0;
			float mrv_z = 0.0;
			sample_tri += eval_brick_plane(v_world_pos.xy, fw_wp.xy, m_z, mr_z, df_z, br_z, rv_z, mrv_z) * w.z;
			mortar_mask += m_z * w.z;
			mortar_raw_mask += mr_z * w.z;
			detail_fade_tri += df_z * w.z;
			bevel_rim += br_z * w.z;
			brick_rough_tri += rv_z * w.z;
			micro_rough_tri += mrv_z * w.z;
			drip += fbm_oct2(vec2(v_world_pos.x, v_world_pos.y * 0.25) * 2.5) * w.z;
			float riv_z = value_noise(vec2(v_world_pos.x * 15.0, v_world_pos.y * 1.45 + TIME * 1.75)) * 0.65
			            + mix(0.5, value_noise(vec2(v_world_pos.x * 32.0 + 7.3, v_world_pos.y * 3.1 + TIME * 2.35)), riv_hi_fade) * 0.35;
			rivulet += riv_z * w.z;
		}
	}

	// --- MACRO SCALE (15-30m world-space, evaluated ONCE per fragment) ---
	// 1. Large low-frequency rainwater absorption blotches (~17m & ~8m) + 28m anti-tiling value breakup
	vec2 macro_p = vec2(v_world_pos.x + v_world_pos.z * 0.73, v_world_pos.y * 0.65) * 0.058;
	float macro_damp = use_photogrammetry
		? value_noise(macro_p)
		: (value_noise(macro_p) * 0.65 + value_noise(macro_p * 2.13 + vec2(11.4, 7.9)) * 0.35);
	float damp_patch = smoothstep(0.36, 0.74, macro_damp);
	float macro_val = use_photogrammetry ? mix(macro_damp, drip, 0.35) : value_noise(macro_p * 0.60 + vec2(23.1, 4.7));

	// 2. Tunnel-safe rising ground splash-zone capillary wicking (0.0-1.45m above actual floor)
	// Vertical-wall gated so flat horizontal Centennial Mall / Hello Walk pavers (Y=+0.02m) stay clean!
	float is_tunnel = step(v_world_pos.y, -4.0);
	float ground_y = mix(0.0, -12.0, is_tunnel);
	float h_ground = max(v_world_pos.y - ground_y, 0.0);
	float vert_mask = 1.0 - smoothstep(0.55, 0.92, abs(world_n.y));
	float wick_var = (drip - 0.5) * 0.55 + (macro_damp - 0.5) * 0.45;
	float splash_h = max(h_ground + wick_var * 0.45, 0.0);
	float ground_splash = (1.0 - smoothstep(0.05, 1.45, splash_h)) * vert_mask;
	float contact_wick = (1.0 - smoothstep(0.0, 0.38, h_ground)) * vert_mask;

	// 3. Vertical rainwater runoff streaks below eaves, cornices, belt courses & window sills
	float ao_v = clamp(v_vert_color.r, 0.0, 1.0);
	float weather_v = clamp(v_vert_color.g, 0.0, 1.0);
	float safe_soot = clamp(soot_intensity, 0.0, 1.0);
	float streak_aa = 1.0 - smoothstep(0.04, 0.22, fw_p);
	float ledge_drive = clamp(weather_v * 0.85 + (1.0 - ao_v) * 0.70, 0.0, 1.0);
	float runoff_col = smoothstep(0.46, 0.84, drip) * vert_mask * (0.35 + 0.65 * streak_aa);
	float runoff_stain = clamp(runoff_col * (0.28 + 0.72 * ledge_drive) * safe_soot, 0.0, 0.46);

	// Dynamic rain wetness (damped sky exposure inside -12m tunnels, boosted by splash & runoff)
	float rain_w = clamp(global_rain_wetness, 0.0, 1.0);
	float sky_rain = rain_w * mix(1.0, 0.35, is_tunnel);
	float up_facing = clamp(world_n.y * 0.5 + 0.5, 0.25, 1.0);
	float vert_wall = 1.0 - abs(world_n.y) * 0.55;
	float rivulet_streak = smoothstep(0.55, 0.85, rivulet) * vert_wall * mix(1.0, 0.30, is_tunnel);
	float wetness = clamp(
		sky_rain * up_facing * (0.58 + 0.26 * damp_patch + 0.30 * rivulet_streak + 0.16 * runoff_col)
		+ ground_splash * (0.36 + 0.42 * rain_w)
		+ contact_wick * 0.34,
		0.0, 1.0
	);

	// Physically grounded Lagarde porosity darkening + splash-zone grounding + damp mortar absorption
	vec3 albedo = sample_tri.rgb;
	if (use_photogrammetry) {
		albedo *= mix(0.91, 1.08, macro_val);
	}
	albedo = mix(albedo, albedo * vec3(0.42, 0.40, 0.39), runoff_stain);
	albedo *= mix(1.0, 0.80, damp_patch * (0.32 + 0.68 * sky_rain));
	albedo *= mix(1.0, 0.56, ground_splash * (0.45 + 0.55 * rain_w)) * mix(1.0, 0.70, contact_wick);
	// Damp urban grime/moss tint strictly in lowest 0-0.4m mortar crevices
	albedo = mix(albedo, vec3(0.052, 0.058, 0.050), contact_wick * mortar_mask * 0.55);
	// Lime-cement mortar absorbs rainwater darker than kiln-fired brick face
	albedo *= mix(1.0, mix(1.0, 0.66, wetness), mortar_mask);
	albedo = pow(max(albedo, vec3(0.001)), vec3(1.0 + 0.16 * wetness));

	float streak_mask = (rivulet_streak * sky_rain + ground_splash * rain_w * 0.45) * (1.0 - mortar_mask * 0.60);
	float roughness = 0.82;

	if (use_photogrammetry) {
		// Calibrated porous wet-masonry roughness (>= 0.57 for clean SSR early-exit while preserving direct/IBL wet sheen)
		float scan_r_var = clamp((scan_arm.g - 0.925) * 2.4, -0.10, 0.10);
		float dry_r = clamp(scan_arm.g + scan_r_var * 0.25 + (macro_val - 0.5) * 0.06, 0.78, 0.96);
		float wet_brick_r = clamp(0.62 + scan_r_var * 0.45 - damp_patch * 0.04, 0.57, 0.76);
		float wet_mortar_r = mix(0.76, 0.66, ground_splash);
		float damp_rough = mix(dry_r, mix(wet_brick_r, wet_mortar_r, mortar_mask), wetness);
		roughness = clamp(mix(damp_rough, 0.57, clamp(streak_mask, 0.0, 1.0) * 0.72), 0.57, 0.96);

		// Explicit world-space RNM transformed once into view space (ZERO INV_VIEW_MATRIX)
		float n_amp = clamp(normal_strength / 1.65, 0.35, 1.65) * (1.0 - 0.32 * wetness);
		vec3 world_n_final = safe_normalize(world_n * max(nz_accum, 1e-4) + world_ntan_accum * n_amp, world_n);
		NORMAL = safe_normalize((VIEW_MATRIX * vec4(world_n_final, 0.0)).xyz, base_n);
	} else {
		// High-contrast procedural wet masonry roughness + Mikkelsen normal perturbation
		float base_rough = mix(clamp(0.82 + brick_rough_tri, 0.60, 0.94), 0.94, mortar_mask);
		float wet_brick_r = clamp(0.60 + brick_rough_tri * 0.45 - damp_patch * 0.04, 0.57, 0.76);
		float wet_mortar_r = mix(0.78, 0.68, ground_splash);
		float damp_rough = mix(base_rough, mix(wet_brick_r, wet_mortar_r, mortar_mask), wetness);
		roughness = mix(damp_rough, 0.57, clamp(streak_mask, 0.0, 1.0));
		roughness = clamp(roughness + micro_rough_tri * (1.0 - clamp(streak_mask, 0.0, 0.8)) - bevel_rim * (0.04 + 0.03 * wetness), 0.57, 0.95);

		float h = sample_tri.a;
		vec3 dpdx = dFdx(VERTEX);
		vec3 dpdy = dFdy(VERTEX);
		float dhdx = dFdx(h);
		float dhdy = dFdy(h);
		float bump_m = max(normal_strength, 0.0) * 0.020 * (1.0 - 0.45 * wetness);
		NORMAL = perturb_normal_mikkelsen(base_n, dpdx, dpdy, dhdx, dhdy, bump_m, 4.0);
	}

	// Surgical ridged-FBM hairline corruption fissures driven by vertex COLOR.b
	// Locked to true mortar courses near-field via detail_fade; razor-thin fracture lines far-field
	float corrupt = clamp(v_vert_color.b, 0.0, 1.0);
	vec3 vein_emission = vec3(0.0);
	if (corrupt > 0.01) {
		float crack_line = 0.0;
		if (w.x > 0.01) {
			crack_line += eval_fissure(vec2(v_world_pos.z, v_world_pos.y * 0.65) * 1.15, fw_p) * w.x;
		}
		if (w.y > 0.01) {
			crack_line += eval_fissure(v_world_pos.xz * 1.15, fw_p) * w.y;
		}
		if (w.z > 0.01) {
			crack_line += eval_fissure(vec2(v_world_pos.x, v_world_pos.y * 0.65) * 1.15, fw_p) * w.z;
		}
		crack_line = clamp(crack_line, 0.0, 1.0);
		float far_damp = 1.0 - smoothstep(0.18, 0.48, fw_p);
		float near_mortar = clamp(mortar_raw_mask * 2.2, 0.0, 1.0);
		float fissure_lock = mix(crack_line * 0.45, near_mortar * crack_line, detail_fade_tri);
		float pulse = 0.68 + 0.32 * sin(TIME * 2.6 - v_world_pos.y * 0.55 + crack_line * 3.0);
		float vein_mask = clamp(fissure_lock * corrupt * far_damp, 0.0, 1.0);
		vec3 vein_col = mix(vec3(1.0, 0.46, 0.015), vec3(1.0, 0.025, 0.045), clamp(corrupt * 0.85, 0.0, 1.0));
		float core_hot = crack_line * crack_line * crack_line * 0.55;
		vein_col = mix(vein_col, vec3(1.0, 0.92, 0.72), core_hot);
		vein_emission = max(vein_col * vein_mask * pulse * 1.15, vec3(0.0));
	}

	ALBEDO = max(albedo, vec3(0.004));
	ROUGHNESS = roughness;
	SPECULAR = clamp(mix(0.46, 0.78, wetness) + clamp(streak_mask, 0.0, 1.0) * 0.12 + bevel_rim * (0.12 + 0.08 * wetness), 0.0, 1.0);
	float micro_ao = use_photogrammetry ? mix(0.45, 1.0, scan_arm.r) : (1.0 - mortar_mask * 0.44);
	AO = clamp(mix(0.50, 1.0, ao_v) * micro_ao * (1.0 - contact_wick * 0.18), 0.22, 1.0);
	AO_LIGHT_AFFECT = 0.52;
	EMISSION = vein_emission;
}
