shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Protocol: Boilermaker — 3-Frequency Wet Concrete Pavers & Sidewalks Shader
// Kept strictly outside MaterialLibrary.get_shader_paths() / validate_all_shaders() (7-shader E2E lock).

global uniform float global_rain_wetness;

uniform sampler2D noise_lut : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 concrete_light : source_color = vec3(0.325, 0.332, 0.348);
uniform vec3 concrete_dark : source_color = vec3(0.225, 0.232, 0.246);
uniform vec3 tar_crack_color : source_color = vec3(0.055, 0.058, 0.064);
uniform vec3 grime_color : source_color = vec3(0.072, 0.076, 0.068);
uniform float slab_size : hint_range(0.5, 4.0) = 1.80;
uniform float normal_strength : hint_range(0.1, 3.0) = 1.25;

// CC0 Photogrammetry PBR extension (default use_photogrammetry=false preserves procedural fallback)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform bool use_photogrammetry = false;
uniform float tex_tile_m : hint_range(0.5, 8.0) = 3.60;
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

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3((p + vec2(17.13, 31.71)).xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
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

// Evaluates 3-frequency concrete pavers/slabs on one axis with derivative-safe textureGrad()
vec4 eval_concrete_plane(
	vec2 uv,
	vec2 ddx_uv,
	vec2 ddy_uv,
	float rain_w,
	out float out_joint,
	out float out_puddle,
	out float out_crack,
	out float out_slab_rough,
	out float out_micro_rough,
	out float out_glint
) {
	float s_sz = max(slab_size, 0.4);
	vec2 fw_uv = abs(ddx_uv) + abs(ddy_uv);
	float fw_max = max(fw_uv.x, fw_uv.y);

	// 3 hardware-mipmapped L2-cached taps = 12 smooth noise channels
	vec4 n_macro = textureGrad(noise_lut, uv * 0.042, ddx_uv * 0.042, ddy_uv * 0.042);
	vec4 n_meso  = textureGrad(noise_lut, uv * 0.28 + n_macro.rg * 0.16, ddx_uv * 0.28, ddy_uv * 0.28);
	vec4 n_micro = textureGrad(noise_lut, uv * 3.60, ddx_uv * 3.60, ddy_uv * 3.60);

	// MESO (0.5-3m): Staggered architectural slabs + 0.5-slab saw-cut control joints (fwidth AA)
	float row = floor(uv.y / s_sz);
	float stagger = mod(row, 2.0) * 0.5;
	float col = floor((uv.x / s_sz) + stagger);
	vec2 local = vec2(fract((uv.x / s_sz) + stagger), fract(uv.y / s_sz)) * s_sz;
	vec2 sub_local = fract(local / (s_sz * 0.5)) * (s_sz * 0.5);

	vec2 e_maj = min(local, s_sz - local);
	vec2 e_min = min(sub_local, (s_sz * 0.5) - sub_local);
	float d_maj = min(e_maj.x, e_maj.y);
	float d_min = min(e_min.x, e_min.y);

	float detail_fade = 1.0 - smoothstep(s_sz * 0.16, s_sz * 0.65, fw_max);
	float aa_maj = max(0.011, fw_max * 0.85);
	float aa_min = max(0.007, fw_max * 0.85);
	float j_maj = (1.0 - smoothstep(0.004, max(0.004 + aa_maj, 0.005), d_maj)) * detail_fade;
	float j_min = (1.0 - smoothstep(0.002, max(0.002 + aa_min, 0.003), d_min)) * 0.42 * detail_fade;
	float joint = clamp(max(j_maj, j_min), 0.0, 1.0);
	out_joint = joint;

	// Capillary moisture-wicking halo flanking expansion joints (3-11cm band)
	float joint_wick = (1.0 - smoothstep(0.015, 0.11, d_maj)) * detail_fade * rain_w;

	// Non-repeating per-slab world hash (unique tone & warmth per architectural slab!)
	vec2 sh = hash22(vec2(col, row));
	float slab_tone = mix(0.5, sh.x, detail_fade);
	vec3 slab_col = mix(concrete_dark, concrete_light, clamp(slab_tone * 0.62 + n_macro.r * 0.24 + n_meso.g * 0.14, 0.0, 1.0));
	slab_col *= mix(vec3(0.97, 0.99, 1.03), vec3(1.03, 1.00, 0.96), mix(0.5, sh.y, detail_fade));

	// MACRO (10-30m): Uneven damp drainage basins holding thin glossy SSR water sheets
	float basin_field = n_macro.r * 0.58 + n_meso.g * 0.30 + (sh.x - 0.5) * 0.14 * detail_fade + joint * 0.10;
	float puddle_thresh = mix(1.06, 0.54, rain_w);
	float puddle = smoothstep(puddle_thresh - 0.08, puddle_thresh + 0.07, basin_field) * smoothstep(0.0, 0.08, rain_w);
	float damp_basin = smoothstep(0.32, 0.72, basin_field) * rain_w;
	out_puddle = puddle;

	// MESO: Sparse hairline tar-sealed cracks (~22% of slabs, fwidth-attenuated)
	float crack_fade = 1.0 - smoothstep(0.012, 0.050, fw_max);
	float crack_zone = smoothstep(0.56, 0.78, n_macro.g) * crack_fade;
	float ridge = 1.0 - abs(n_meso.b * 2.0 - 1.0);
	float r2 = ridge * ridge;
	float crack = smoothstep(0.84, 0.975, r2 * r2) * crack_zone * (1.0 - joint);
	out_crack = crack;

	// MICRO (2-15cm): fwidth()-attenuated concrete quartz/sand aggregate grit & micro-sparkle
	float micro_fade = 1.0 - smoothstep(0.0025, 0.018, fw_max);
	float grit = mix(0.5, n_micro.a, micro_fade);

	vec3 p_col = slab_col * (0.90 + 0.20 * grit);
	p_col *= mix(1.0, 0.78, damp_basin * 0.65 + joint_wick * 0.45);
	p_col *= mix(1.0, 0.64, puddle);
	p_col = mix(p_col, tar_crack_color, crack * 0.78);
	p_col *= mix(1.0, 0.44, joint);

	out_slab_rough = (sh.y - 0.5) * 0.14 * detail_fade - damp_basin * 0.12 - joint_wick * 0.08;
	out_micro_rough = (grit - 0.5) * 0.22 * micro_fade;
	out_glint = smoothstep(0.84, 0.96, n_micro.a) * micro_fade * (1.0 - puddle) * (1.0 - joint);

	float h = (1.0 - joint * 0.78 - crack * 0.34) * detail_fade
	        + (grit - 0.5) * 0.20 * (1.0 - puddle * 0.88) * micro_fade;
	return vec4(p_col, h);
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

	// Unconditional world-space derivatives for derivative-safe textureGrad inside axis branches
	vec3 dpdx_w = dFdx(v_world_pos);
	vec3 dpdy_w = dFdy(v_world_pos);
	float rain_w = clamp(global_rain_wetness, 0.0, 1.0);
	vec3 base_n = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));

	vec4 s = vec4(0.0);
	float joint_tri = 0.0;
	float puddle_tri = 0.0;
	float crack_tri = 0.0;
	float srough_tri = 0.0;
	float mrough_tri = 0.0;
	float glint_tri = 0.0;

	vec3 scan_arm = vec3(1.0, 0.785, 0.0);
	vec3 world_ntan_accum = vec3(0.0);
	float nz_accum = 0.0;
	float damp_basin_tri = 0.0;
	float macro_tone_tri = 0.0;

	if (use_photogrammetry) {
		// World-space axis-gated n^8 triplanar CC0 concrete_pavement_02 + noise_lut macro weathering
		float inv_tile = 1.0 / max(tex_tile_m, 0.5);
		float lod_scale = exp2(clamp(tex_lod_bias, -1.0, 3.0));
		float grad_scale = inv_tile * lod_scale;
		vec3 scan_alb_accum = vec3(0.0);
		vec3 scan_arm_accum = vec3(0.0);

		if (w.x > 0.01) {
			vec2 mp_x = v_world_pos.zy;
			vec2 uv_x = vec2(v_world_pos.z, -v_world_pos.y) * inv_tile;
			vec2 ddx_x = vec2(dpdx_w.z, -dpdx_w.y) * grad_scale;
			vec2 ddy_x = vec2(dpdy_w.z, -dpdy_w.y) * grad_scale;
			vec3 alb_x = textureGrad(albedo_tex, uv_x, ddx_x, ddy_x).rgb;
			vec2 nxy_x = textureGrad(normal_tex, uv_x, ddx_x, ddy_x).rg * 2.0 - 1.0;
			float nz_x = sqrt(max(1.0 - clamp(dot(nxy_x, nxy_x), 0.0, 0.999), 1e-4));
			vec3 arm_x = textureGrad(arm_tex, uv_x, ddx_x, ddy_x).rgb;

			float sx = (world_n.x >= 0.0) ? 1.0 : -1.0;
			vec3 b_x = safe_normalize(vec3(0.0, 1.0, 0.0) - world_n * world_n.y, vec3(0.0, 1.0, 0.0));
			vec3 t_x = safe_normalize(cross(world_n, b_x) * sx, vec3(0.0, 0.0, 1.0));
			world_ntan_accum += (t_x * nxy_x.x + b_x * nxy_x.y) * w.x;
			nz_accum += nz_x * w.x;

			vec2 fw_x = abs(dpdx_w.zy) + abs(dpdy_w.zy);
			float fwm_x = max(fw_x.x, fw_x.y);
			vec4 nm_x = textureGrad(noise_lut, mp_x * 0.042, dpdx_w.zy * 0.042, dpdy_w.zy * 0.042);
			vec4 ne_x = textureGrad(noise_lut, mp_x * 0.28 + nm_x.rg * 0.16, dpdx_w.zy * 0.28, dpdy_w.zy * 0.28);
			float j_x = clamp((0.91 - arm_x.r) / 0.24, 0.0, 1.0);
			float bf_x = nm_x.r * 0.58 + ne_x.g * 0.30 + j_x * 0.10;
			float p_th_x = mix(1.06, 0.54, rain_w);
			float pu_x = smoothstep(p_th_x - 0.08, p_th_x + 0.07, bf_x) * smoothstep(0.0, 0.08, rain_w);
			float db_x = smoothstep(0.32, 0.72, bf_x) * rain_w;
			float cf_x = 1.0 - smoothstep(0.012, 0.050, fwm_x);
			float rg_x = 1.0 - abs(ne_x.b * 2.0 - 1.0);
			float r2_x = rg_x * rg_x;
			float cr_x = smoothstep(0.84, 0.975, r2_x * r2_x) * smoothstep(0.56, 0.78, nm_x.g) * cf_x * (1.0 - j_x);

			scan_alb_accum += alb_x * w.x;
			scan_arm_accum += arm_x * w.x;
			joint_tri += j_x * w.x;
			puddle_tri += pu_x * w.x;
			damp_basin_tri += db_x * w.x;
			crack_tri += cr_x * w.x;
			macro_tone_tri += (nm_x.r * 0.65 + ne_x.g * 0.35 - 0.5) * w.x;
		}
		if (w.y > 0.01) {
			vec2 mp_y = v_world_pos.xz;
			vec2 uv_y = v_world_pos.xz * inv_tile;
			vec2 ddx_y = dpdx_w.xz * grad_scale;
			vec2 ddy_y = dpdy_w.xz * grad_scale;
			vec3 alb_y = textureGrad(albedo_tex, uv_y, ddx_y, ddy_y).rgb;
			vec2 nxy_y = textureGrad(normal_tex, uv_y, ddx_y, ddy_y).rg * 2.0 - 1.0;
			float nz_y = sqrt(max(1.0 - clamp(dot(nxy_y, nxy_y), 0.0, 0.999), 1e-4));
			vec3 arm_y = textureGrad(arm_tex, uv_y, ddx_y, ddy_y).rgb;

			float sy = (world_n.y >= 0.0) ? 1.0 : -1.0;
			vec3 t_y = safe_normalize(vec3(1.0, 0.0, 0.0) - world_n * world_n.x, vec3(1.0, 0.0, 0.0));
			vec3 b_y = safe_normalize(cross(world_n, t_y) * sy, vec3(0.0, 0.0, -1.0));
			world_ntan_accum += (t_y * nxy_y.x + b_y * nxy_y.y) * w.y;
			nz_accum += nz_y * w.y;

			vec2 fw_y = abs(dpdx_w.xz) + abs(dpdy_w.xz);
			float fwm_y = max(fw_y.x, fw_y.y);
			vec4 nm_y = textureGrad(noise_lut, mp_y * 0.042, dpdx_w.xz * 0.042, dpdy_w.xz * 0.042);
			vec4 ne_y = textureGrad(noise_lut, mp_y * 0.28 + nm_y.rg * 0.16, dpdx_w.xz * 0.28, dpdy_w.xz * 0.28);
			float j_y = clamp((0.91 - arm_y.r) / 0.24, 0.0, 1.0);
			float bf_y = nm_y.r * 0.58 + ne_y.g * 0.30 + j_y * 0.10;
			float p_th_y = mix(1.06, 0.54, rain_w);
			float pu_y = smoothstep(p_th_y - 0.08, p_th_y + 0.07, bf_y) * smoothstep(0.0, 0.08, rain_w);
			float db_y = smoothstep(0.32, 0.72, bf_y) * rain_w;
			float cf_y = 1.0 - smoothstep(0.012, 0.050, fwm_y);
			float rg_y = 1.0 - abs(ne_y.b * 2.0 - 1.0);
			float r2_y = rg_y * rg_y;
			float cr_y = smoothstep(0.84, 0.975, r2_y * r2_y) * smoothstep(0.56, 0.78, nm_y.g) * cf_y * (1.0 - j_y);

			scan_alb_accum += alb_y * w.y;
			scan_arm_accum += arm_y * w.y;
			joint_tri += j_y * w.y;
			puddle_tri += pu_y * w.y;
			damp_basin_tri += db_y * w.y;
			crack_tri += cr_y * w.y;
			macro_tone_tri += (nm_y.r * 0.65 + ne_y.g * 0.35 - 0.5) * w.y;
		}
		if (w.z > 0.01) {
			vec2 mp_z = v_world_pos.xy;
			vec2 uv_z = vec2(v_world_pos.x, -v_world_pos.y) * inv_tile;
			vec2 ddx_z = vec2(dpdx_w.x, -dpdx_w.y) * grad_scale;
			vec2 ddy_z = vec2(dpdy_w.x, -dpdy_w.y) * grad_scale;
			vec3 alb_z = textureGrad(albedo_tex, uv_z, ddx_z, ddy_z).rgb;
			vec2 nxy_z = textureGrad(normal_tex, uv_z, ddx_z, ddy_z).rg * 2.0 - 1.0;
			float nz_z = sqrt(max(1.0 - clamp(dot(nxy_z, nxy_z), 0.0, 0.999), 1e-4));
			vec3 arm_z = textureGrad(arm_tex, uv_z, ddx_z, ddy_z).rgb;

			float sz = (world_n.z >= 0.0) ? 1.0 : -1.0;
			vec3 b_z = safe_normalize(vec3(0.0, 1.0, 0.0) - world_n * world_n.y, vec3(0.0, 1.0, 0.0));
			vec3 t_z = safe_normalize(cross(b_z, world_n) * sz, vec3(1.0, 0.0, 0.0));
			world_ntan_accum += (t_z * nxy_z.x + b_z * nxy_z.y) * w.z;
			nz_accum += nz_z * w.z;

			vec2 fw_z = abs(dpdx_w.xy) + abs(dpdy_w.xy);
			float fwm_z = max(fw_z.x, fw_z.y);
			vec4 nm_z = textureGrad(noise_lut, mp_z * 0.042, dpdx_w.xy * 0.042, dpdy_w.xy * 0.042);
			vec4 ne_z = textureGrad(noise_lut, mp_z * 0.28 + nm_z.rg * 0.16, dpdx_w.xy * 0.28, dpdy_w.xy * 0.28);
			float j_z = clamp((0.91 - arm_z.r) / 0.24, 0.0, 1.0);
			float bf_z = nm_z.r * 0.58 + ne_z.g * 0.30 + j_z * 0.10;
			float p_th_z = mix(1.06, 0.54, rain_w);
			float pu_z = smoothstep(p_th_z - 0.08, p_th_z + 0.07, bf_z) * smoothstep(0.0, 0.08, rain_w);
			float db_z = smoothstep(0.32, 0.72, bf_z) * rain_w;
			float cf_z = 1.0 - smoothstep(0.012, 0.050, fwm_z);
			float rg_z = 1.0 - abs(ne_z.b * 2.0 - 1.0);
			float r2_z = rg_z * rg_z;
			float cr_z = smoothstep(0.84, 0.975, r2_z * r2_z) * smoothstep(0.56, 0.78, nm_z.g) * cf_z * (1.0 - j_z);

			scan_alb_accum += alb_z * w.z;
			scan_arm_accum += arm_z * w.z;
			joint_tri += j_z * w.z;
			puddle_tri += pu_z * w.z;
			damp_basin_tri += db_z * w.z;
			crack_tri += cr_z * w.z;
			macro_tone_tri += (nm_z.r * 0.65 + ne_z.g * 0.35 - 0.5) * w.z;
		}

		// Grounded architectural concrete calibration + macro anti-tiling breakup + damp basins + tar cracks
		vec3 p_col = scan_alb_accum * vec3(0.74, 0.78, 0.84) * (1.0 + macro_tone_tri * 0.26);
		p_col *= mix(1.0, 0.78, damp_basin_tri * 0.65);
		p_col *= mix(1.0, 0.66, puddle_tri);
		p_col = mix(p_col, tar_crack_color, crack_tri * 0.78);
		scan_arm = scan_arm_accum;
		s = vec4(p_col, 0.0);
	} else {
		if (w.x > 0.01) {
			float j, pu, cr, sr, mr, gl;
			s += eval_concrete_plane(v_world_pos.zy, dpdx_w.zy, dpdy_w.zy, rain_w, j, pu, cr, sr, mr, gl) * w.x;
			joint_tri += j * w.x;
			puddle_tri += pu * w.x;
			crack_tri += cr * w.x;
			srough_tri += sr * w.x;
			mrough_tri += mr * w.x;
			glint_tri += gl * w.x;
		}
		if (w.y > 0.01) {
			float j, pu, cr, sr, mr, gl;
			s += eval_concrete_plane(v_world_pos.xz, dpdx_w.xz, dpdy_w.xz, rain_w, j, pu, cr, sr, mr, gl) * w.y;
			joint_tri += j * w.y;
			puddle_tri += pu * w.y;
			crack_tri += cr * w.y;
			srough_tri += sr * w.y;
			mrough_tri += mr * w.y;
			glint_tri += gl * w.y;
		}
		if (w.z > 0.01) {
			float j, pu, cr, sr, mr, gl;
			s += eval_concrete_plane(v_world_pos.xy, dpdx_w.xy, dpdy_w.xy, rain_w, j, pu, cr, sr, mr, gl) * w.z;
			joint_tri += j * w.z;
			puddle_tri += pu * w.z;
			crack_tri += cr * w.z;
			srough_tri += sr * w.z;
			mrough_tri += mr * w.z;
			glint_tri += gl * w.z;
		}
	}

	// Curb-edge / wall-contact grime (uses ArchPrimitives baked R=AO, G=Weather!) + vertical splash
	float ao_v = clamp(v_vert_color.r, 0.0, 1.0);
	float weather_v = clamp(v_vert_color.g, 0.0, 1.0);
	float vert_mask = 1.0 - smoothstep(0.55, 0.92, abs(world_n.y));
	float h_ground = max(v_world_pos.y, 0.0);
	float ground_splash = (1.0 - smoothstep(0.04, 1.35, h_ground)) * vert_mask;
	float edge_grime = clamp((1.0 - ao_v) * 0.75 + weather_v * 0.55 + ground_splash * 0.50, 0.0, 0.62);

	// Standing puddles only pool on near-horizontal slabs/sidewalks
	float flat_puddle = puddle_tri * (1.0 - vert_mask);
	float wet = clamp(rain_w * (0.48 + 0.36 * (1.0 - vert_mask) + 0.25 * flat_puddle) + ground_splash * (0.36 + 0.40 * rain_w), 0.0, 1.0);

	vec3 albedo = mix(s.rgb, grime_color, edge_grime * 0.58);
	albedo = pow(max(albedo, vec3(0.001)), vec3(1.0 + 0.16 * wet));

	float roughness = 0.72;
	if (use_photogrammetry) {
		// Explicit world-space RNM flattened smoothly inside standing water sheets (ZERO INV_VIEW_MATRIX)
		float n_amp = clamp(normal_strength / 1.25, 0.3, 1.8) * (1.0 - flat_puddle * 0.90);
		vec3 world_n_final = safe_normalize(world_n * max(nz_accum, 1e-4) + world_ntan_accum * n_amp, world_n);
		NORMAL = safe_normalize((VIEW_MATRIX * vec4(world_n_final, 0.0)).xyz, base_n);

		// Calibrated concrete_pavement_02 roughness: porous damp stone >= 0.58 (SSR early-exit) vs 0.075 mirror puddles
		float dry_r = clamp(scan_arm.g + 0.05 + macro_tone_tri * 0.10, 0.68, 0.94);
		float damp_r = clamp(mix(dry_r, clamp(scan_arm.g * 0.80 - damp_basin_tri * 0.05, 0.58, 0.78), wet), 0.58, 0.88);
		damp_r = mix(damp_r, 0.56, crack_tri * 0.65);
		damp_r = mix(damp_r, mix(0.76, 0.24, wet * flat_puddle), joint_tri);
		roughness = clamp(mix(damp_r, 0.075, flat_puddle), 0.06, 0.94);
	} else {
		// Mikkelsen normal perturbation flattened smoothly inside standing water basins
		vec3 dpdx = dFdx(VERTEX);
		vec3 dpdy = dFdy(VERTEX);
		float dhdx = dFdx(s.a);
		float dhdy = dFdy(s.a);
		float bump_m = max(normal_strength, 0.0) * 0.018 * (1.0 - flat_puddle * 0.85);
		NORMAL = perturb_normal_mikkelsen(base_n, dpdx, dpdy, dhdx, dhdy, bump_m, 3.2);

		float dry_r = clamp(0.84 + srough_tri, 0.70, 0.94);
		float damp_r = clamp(mix(dry_r, 0.64 + srough_tri * 0.4, wet), 0.58, 0.88);
		damp_r = mix(damp_r, 0.56, crack_tri * 0.65);
		damp_r = mix(damp_r, mix(0.76, 0.24, wet * flat_puddle), joint_tri);
		roughness = mix(damp_r + mrough_tri * (1.0 - flat_puddle), 0.075, flat_puddle);
		roughness = clamp(roughness, 0.06, 0.94);
	}

	ALBEDO = max(albedo, vec3(0.004));
	ROUGHNESS = roughness;
	SPECULAR = clamp(mix(0.46, 0.78, clamp(wet * 0.55 + flat_puddle * 0.65, 0.0, 1.0)) + glint_tri * 0.14 + crack_tri * 0.08, 0.0, 1.0);
	float paver_ao = use_photogrammetry ? mix(0.42, 1.0, scan_arm.r) : (1.0 - joint_tri * 0.42);
	AO = clamp(mix(0.52, 1.0, ao_v) * paver_ao * (1.0 - crack_tri * 0.20), 0.22, 1.0);
	AO_LIGHT_AFFECT = 0.48;
}
