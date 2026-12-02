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

	vec4 s = vec4(0.0);
	float joint_tri = 0.0;
	float puddle_tri = 0.0;
	float crack_tri = 0.0;
	float srough_tri = 0.0;
	float mrough_tri = 0.0;
	float glint_tri = 0.0;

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

	// Mikkelsen normal perturbation flattened smoothly inside standing water basins
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhdx = dFdx(s.a);
	float dhdy = dFdy(s.a);
	vec3 base_n = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));
	float bump_m = max(normal_strength, 0.0) * 0.018 * (1.0 - flat_puddle * 0.85);
	NORMAL = perturb_normal_mikkelsen(base_n, dpdx, dpdy, dhdx, dhdy, bump_m, 3.2);

	float dry_r = clamp(0.84 + srough_tri, 0.68, 0.94);
	float damp_r = clamp(mix(dry_r, 0.46 + srough_tri * 0.6, wet), 0.26, 0.86);
	damp_r = mix(damp_r, 0.18, crack_tri * 0.82);
	damp_r = mix(damp_r, mix(0.74, 0.24, wet * flat_puddle), joint_tri);
	float roughness = mix(damp_r + mrough_tri * (1.0 - flat_puddle), 0.075, flat_puddle);
	roughness = clamp(roughness, 0.06, 0.94);

	ALBEDO = max(albedo, vec3(0.004));
	ROUGHNESS = roughness;
	SPECULAR = clamp(mix(0.46, 0.78, clamp(wet * 0.55 + flat_puddle * 0.65, 0.0, 1.0)) + glint_tri * 0.14 + crack_tri * 0.08, 0.0, 1.0);
	AO = clamp(mix(0.52, 1.0, ao_v) * (1.0 - joint_tri * 0.42) * (1.0 - crack_tri * 0.20), 0.22, 1.0);
	AO_LIGHT_AFFECT = 0.48;
}
