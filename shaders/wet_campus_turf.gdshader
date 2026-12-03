shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Protocol: Boilermaker — 3-Frequency Non-Repeating Wet Campus Turf Shader
// Reuses MaterialLibrary's shared 256^2 RGBA8 noise LUT (0.0 MB extra VRAM).
// Kept strictly outside MaterialLibrary.get_shader_paths() / validate_all_shaders() (7-shader E2E lock).

global uniform float global_rain_wetness;

uniform sampler2D noise_lut : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 turf_base : source_color = vec3(0.092, 0.158, 0.084);
uniform vec3 turf_lush : source_color = vec3(0.136, 0.224, 0.108);
uniform vec3 mud_color : source_color = vec3(0.076, 0.062, 0.048);
uniform float normal_strength : hint_range(0.1, 3.0) = 1.05;

// CC0 Photogrammetry PBR extension (default use_photogrammetry=false preserves procedural fallback)
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform bool use_photogrammetry = false;
uniform float tex_tile_m : hint_range(0.5, 8.0) = 2.60;
uniform float tex_lod_bias : hint_range(-1.0, 3.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_vert_color;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len = length(v);
	return (len > 1e-5) ? (v / len) : fallback;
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
	v_world_normal = safe_normalize(MODEL_NORMAL_MATRIX * NORMAL, vec3(0.0, 1.0, 0.0));
	float is_default_white = step(0.995, min(min(COLOR.r, COLOR.g), min(COLOR.b, COLOR.a)));
	v_vert_color = mix(COLOR, vec4(1.0, 0.0, 0.0, 0.0), is_default_white);
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	vec2 dpdx_xz = dFdx(wp);
	vec2 dpdy_xz = dFdy(wp);
	vec2 fw_wp = abs(dpdx_xz) + abs(dpdy_xz);
	float fw_w = max(fw_wp.x, fw_wp.y);
	vec3 world_n = safe_normalize(v_world_normal, vec3(0.0, 1.0, 0.0));
	vec3 base_n = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));

	// Unconditional hardware-mipmapped noise_lut taps across macro (31m) & meso (4.2m) scales
	vec4 n_macro = textureGrad(noise_lut, wp * 0.032, dpdx_xz * 0.032, dpdy_xz * 0.032);
	vec4 n_meso  = textureGrad(noise_lut, wp * 0.24 + n_macro.rg * 0.18, dpdx_xz * 0.24, dpdy_xz * 0.24);

	// Soft organic Purdue groundskeeper mowing bands broken up by macro swale topography
	float mow_raw = 0.5 + 0.5 * sin((wp.x + (n_macro.g - 0.5) * 2.2) * 0.70);
	float mow_band = mix(0.5, mow_raw, 0.40 + 0.60 * n_macro.r);

	float ao_v = clamp(v_vert_color.r, 0.0, 1.0);
	float weather_v = clamp(v_vert_color.g, 0.0, 1.0);
	float rain_w = clamp(global_rain_wetness, 0.0, 1.0);

	// Damp drainage swales & worn muddy walkway edges
	float swale_wet = smoothstep(0.38, 0.76, n_macro.r * 0.62 + n_meso.g * 0.38);
	float edge_mud = clamp(((1.0 - ao_v) * 0.85 + weather_v * 0.45) * (0.55 + 0.75 * n_meso.g), 0.0, 0.72);
	float wet = clamp(rain_w * (0.58 + 0.42 * swale_wet) + edge_mud * 0.22 * rain_w, 0.0, 1.0);

	vec3 albedo = turf_base;
	float blade = 0.5;
	vec3 arm_s = vec3(1.0, 0.286, 0.0);

	if (use_photogrammetry) {
		// Planar world-space CC0 Grass003 photogrammetry + 1 rotated (37 deg) 0.23x macro breakup tap
		float inv_tile = 1.0 / max(tex_tile_m, 0.5);
		float lod_scale = exp2(clamp(tex_lod_bias, -1.0, 3.0));
		float grad_scale = inv_tile * lod_scale;
		vec2 uv_p = wp * inv_tile;
		vec2 ddx_p = dpdx_xz * grad_scale;
		vec2 ddy_p = dpdy_xz * grad_scale;

		vec3 alb_base = textureGrad(albedo_tex, uv_p, ddx_p, ddy_p).rgb;
		vec2 nxy_s = textureGrad(normal_tex, uv_p, ddx_p, ddy_p).rg * 2.0 - 1.0;
		float nz_s = sqrt(max(1.0 - clamp(dot(nxy_s, nxy_s), 0.0, 0.999), 1e-4));
		arm_s = textureGrad(arm_tex, uv_p, ddx_p, ddy_p).rgb;

		// Rotated (~37 deg) 0.23x macro albedo tap eliminates lawn tiling across Memorial Mall
		vec2 rot_wp = vec2(wp.x * 0.7986 - wp.y * 0.6018, wp.x * 0.6018 + wp.y * 0.7986);
		vec2 rot_ddx = vec2(dpdx_xz.x * 0.7986 - dpdx_xz.y * 0.6018, dpdx_xz.x * 0.6018 + dpdx_xz.y * 0.7986);
		vec2 rot_ddy = vec2(dpdy_xz.x * 0.7986 - dpdy_xz.y * 0.6018, dpdy_xz.x * 0.6018 + dpdy_xz.y * 0.7986);
		vec2 uv_mac = rot_wp * (inv_tile * 0.23) + vec2(0.37, 0.61);
		vec3 alb_macro = textureGrad(albedo_tex, uv_mac, rot_ddx * (grad_scale * 0.23), rot_ddy * (grad_scale * 0.23)).rgb;

		float macro_mix = clamp(0.24 + 0.30 * n_macro.r + smoothstep(0.015, 0.085, fw_w) * 0.24, 0.20, 0.62);
		vec3 scan_alb = mix(alb_base, alb_macro, macro_mix * 0.55);

		// Calibrate Grass003 to cool lush Midwest Purdue turf + groundskeeper mowing bands & muddy borders
		albedo = scan_alb * vec3(0.76, 0.88, 0.86) * mix(0.88, 1.14, mow_band) * (0.86 + 0.26 * n_macro.r);
		albedo = mix(albedo, mud_color * (0.82 + 0.36 * arm_s.r), edge_mud);
		albedo = pow(max(albedo, vec3(0.001)), vec3(1.0 + 0.18 * wet));

		// World-space OpenGL +Y normal basis (T along +X, B along -Z) -> ZERO INV_VIEW_MATRIX
		float sy = (world_n.y >= 0.0) ? 1.0 : -1.0;
		vec3 t_y = safe_normalize(vec3(1.0, 0.0, 0.0) - world_n * world_n.x, vec3(1.0, 0.0, 0.0));
		vec3 b_y = safe_normalize(cross(world_n, t_y) * sy, vec3(0.0, 0.0, -1.0));
		float n_amp = clamp(normal_strength / 1.05, 0.3, 1.8) * 0.78 * (1.0 - edge_mud * 0.50);
		vec3 world_turf_n = safe_normalize(t_y * (nxy_s.x * n_amp) + b_y * (nxy_s.y * n_amp) + world_n * nz_s, world_n);
		NORMAL = safe_normalize((VIEW_MATRIX * vec4(world_turf_n, 0.0)).xyz, base_n);
	} else {
		vec4 n_micro = textureGrad(noise_lut, wp * 4.80, dpdx_xz * 4.80, dpdy_xz * 4.80);

		// Strictly fwidth()-attenuated micro grass-blade tuft detail (zero distance shimmer)
		float blade_fade = 1.0 - smoothstep(0.008, 0.065, fw_w);
		blade = mix(0.5, n_micro.a * 0.65 + n_micro.b * 0.35, blade_fade);
		float clover_patch = smoothstep(0.52, 0.82, n_meso.r);

		float turf_mix = clamp(0.32 + 0.34 * mow_band + 0.22 * (n_meso.r - 0.5) + 0.18 * (blade - 0.5) + 0.14 * clover_patch, 0.0, 1.0);
		albedo = mix(turf_base, turf_lush, turf_mix);
		albedo *= (0.86 + 0.26 * n_macro.r);
		albedo = mix(albedo, mud_color * (0.85 + 0.30 * blade), edge_mud);
		albedo = pow(max(albedo, vec3(0.001)), vec3(1.0 + 0.18 * wet));

		// Scale-invariant Mikkelsen grass-tuft normal perturbation
		float h = (blade - 0.5) * 0.62 * blade_fade + (n_meso.b - 0.5) * 0.22;
		vec3 dpdx = dFdx(VERTEX);
		vec3 dpdy = dFdy(VERTEX);
		float dhdx = dFdx(h);
		float dhdy = dFdy(h);
		float bump_m = max(normal_strength, 0.0) * 0.016 * (1.0 - edge_mud * 0.45);
		NORMAL = perturb_normal_mikkelsen(base_n, dpdx, dpdy, dhdx, dhdy, bump_m, 2.4);
	}

	// Subtle wet grass-blade grazing sheen
	vec3 v_dir = safe_normalize(VIEW, vec3(0.0, 0.0, 1.0));
	float ndotv = clamp(dot(NORMAL, v_dir), 0.0, 1.0);
	float blade_grazing = pow(max(1.0 - ndotv, 1e-5), 3.0) * wet * (1.0 - edge_mud * 0.65);

	float roughness = 0.72;
	if (use_photogrammetry) {
		// Remap ambientCG Grass003 roughness into realistic damp porous turf (>= 0.58 SSR early-exit)
		float dry_r = mix(0.72, 0.94, clamp(arm_s.g * 1.45, 0.0, 1.0));
		float wet_r = mix(0.60, 0.78, clamp(arm_s.g * 1.35, 0.0, 1.0));
		roughness = clamp(mix(dry_r, wet_r, wet) - swale_wet * 0.03 * wet - edge_mud * 0.03 - blade_grazing * 0.04, 0.58, 0.94);
	} else {
		float dry_r = clamp(0.84 + (blade - 0.5) * 0.14 - edge_mud * 0.04, 0.70, 0.94);
		float wet_r = clamp(0.64 - swale_wet * 0.05 + (blade - 0.5) * 0.10 - edge_mud * 0.04, 0.58, 0.80);
		roughness = clamp(mix(dry_r, wet_r, wet) - blade_grazing * 0.04, 0.58, 0.94);
	}

	ALBEDO = max(albedo, vec3(0.004));
	ROUGHNESS = roughness;
	SPECULAR = clamp(mix(0.24, 0.48, wet) + blade_grazing * 0.18, 0.0, 0.78);
	METALLIC = 0.0;
	float turf_ao = use_photogrammetry ? mix(0.48, 1.0, arm_s.r) : (0.84 + 0.16 * blade);
	AO = clamp(mix(0.54, 1.0, ao_v) * turf_ao, 0.24, 1.0);
	AO_LIGHT_AFFECT = 0.46;
}
