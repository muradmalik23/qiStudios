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
	vec2 fw_wp = fwidth(wp);
	float fw_w = max(fw_wp.x, fw_wp.y);

	// 3 unconditional hardware-mipmapped taps across macro (31m), meso (4.2m), micro (0.21m) scales
	vec4 n_macro = texture(noise_lut, wp * 0.032);
	vec4 n_meso  = texture(noise_lut, wp * 0.24 + n_macro.rg * 0.18);
	vec4 n_micro = texture(noise_lut, wp * 4.80);

	// Soft organic Purdue groundskeeper mowing bands broken up by macro swale topography
	float mow_raw = 0.5 + 0.5 * sin((wp.x + (n_macro.g - 0.5) * 2.2) * 0.70);
	float mow_band = mix(0.5, mow_raw, 0.40 + 0.60 * n_macro.r);

	// Strictly fwidth()-attenuated micro grass-blade tuft detail (zero distance shimmer)
	float blade_fade = 1.0 - smoothstep(0.008, 0.065, fw_w);
	float blade = mix(0.5, n_micro.a * 0.65 + n_micro.b * 0.35, blade_fade);

	float ao_v = clamp(v_vert_color.r, 0.0, 1.0);
	float weather_v = clamp(v_vert_color.g, 0.0, 1.0);
	float rain_w = clamp(global_rain_wetness, 0.0, 1.0);

	// Damp drainage swales & worn muddy walkway edges
	float swale_wet = smoothstep(0.38, 0.76, n_macro.r * 0.62 + n_meso.g * 0.38);
	float edge_mud = clamp(((1.0 - ao_v) * 0.85 + weather_v * 0.45) * (0.55 + 0.75 * n_meso.g), 0.0, 0.72);
	float clover_patch = smoothstep(0.52, 0.82, n_meso.r);

	float turf_mix = clamp(0.32 + 0.34 * mow_band + 0.22 * (n_meso.r - 0.5) + 0.18 * (blade - 0.5) + 0.14 * clover_patch, 0.0, 1.0);
	vec3 albedo = mix(turf_base, turf_lush, turf_mix);
	albedo *= (0.86 + 0.26 * n_macro.r);
	albedo = mix(albedo, mud_color * (0.85 + 0.30 * blade), edge_mud);

	float wet = clamp(rain_w * (0.58 + 0.42 * swale_wet) + edge_mud * 0.22 * rain_w, 0.0, 1.0);
	albedo = pow(max(albedo, vec3(0.001)), vec3(1.0 + 0.18 * wet));

	// Scale-invariant Mikkelsen grass-tuft normal perturbation
	float h = (blade - 0.5) * 0.62 * blade_fade + (n_meso.b - 0.5) * 0.22;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhdx = dFdx(h);
	float dhdy = dFdy(h);
	vec3 base_n = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));
	float bump_m = max(normal_strength, 0.0) * 0.016 * (1.0 - edge_mud * 0.45);
	NORMAL = perturb_normal_mikkelsen(base_n, dpdx, dpdy, dhdx, dhdy, bump_m, 2.4);

	// Wet dew roughness (0.84 dry -> 0.46 wet) + subtle wet grass-blade grazing sheen
	vec3 v_dir = safe_normalize(VIEW, vec3(0.0, 0.0, 1.0));
	float ndotv = clamp(dot(NORMAL, v_dir), 0.0, 1.0);
	float blade_grazing = pow(max(1.0 - ndotv, 1e-5), 3.0) * wet * (1.0 - edge_mud * 0.65);

	float dry_r = clamp(0.84 + (blade - 0.5) * 0.14 - edge_mud * 0.06, 0.68, 0.94);
	float wet_r = clamp(0.46 - swale_wet * 0.10 + (blade - 0.5) * 0.16 - edge_mud * 0.08, 0.28, 0.72);
	float roughness = clamp(mix(dry_r, wet_r, wet) - blade_grazing * 0.08, 0.26, 0.94);

	ALBEDO = max(albedo, vec3(0.004));
	ROUGHNESS = roughness;
	SPECULAR = clamp(mix(0.24, 0.48, wet) + blade_grazing * 0.18, 0.0, 0.78);
	METALLIC = 0.0;
	AO = clamp(mix(0.54, 1.0, ao_v) * (0.84 + 0.16 * blade), 0.24, 1.0);
	AO_LIGHT_AFFECT = 0.46;
}
