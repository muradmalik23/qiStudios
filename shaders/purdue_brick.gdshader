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

float fbm2(vec2 p) {
	float v = 0.0;
	float amp = 0.5;
	for (int i = 0; i < 4; i++) {
		v += amp * value_noise(p);
		p *= 2.03;
		amp *= 0.5;
	}
	return v;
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

// Returns vec4(albedo.rgb, height) and outputs mortar mask [0=brick, 1=mortar]
vec4 eval_brick_plane(vec2 uv, out float out_mortar_mask) {
	vec2 safe_size = max(brick_size, vec2(0.02));
	float row = floor(uv.y / safe_size.y);
	float stagger = mod(row, 2.0) * 0.5;
	float col = floor((uv.x / safe_size.x) + stagger);
	vec2 local = vec2(fract((uv.x / safe_size.x) + stagger), fract(uv.y / safe_size.y)) * safe_size;

	vec3 h = hash32(vec2(col, row));
	vec2 edge_dist = min(local, safe_size - local);
	float d = min(edge_dist.x, edge_dist.y);

	vec2 fw_uv = fwidth(uv);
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

	float grain = (detail_fade > 0.002) ? mix(0.5, fbm2(uv * 38.0 + h.xy * 11.0), detail_fade) : 0.5;
	vec3 b_col_avg = mix(mix(brick_color_a, brick_color_b, 0.5), clinker_color, 0.055);
	vec3 b_col = mix(brick_color_a, brick_color_b, h.x);
	b_col = mix(b_col, clinker_color, step(0.945, h.y));
	b_col = mix(b_col_avg, b_col, detail_fade) * (0.88 + 0.24 * grain);

	float m_noise = (detail_fade > 0.002) ? mix(0.5, value_noise(uv * 95.0), detail_fade) : 0.5;
	vec3 m_col = mortar_color * (0.85 + 0.30 * m_noise);
	vec3 col_final = mix(m_col, b_col, mortar);

	float brick_relief = (mortar * (0.75 + 0.25 * h.z) + grain * 0.12 * mortar - (1.0 - mortar) * 0.35) * detail_fade;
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

	float m_x = 0.0;
	float m_y = 0.0;
	float m_z = 0.0;
	vec4 bx = eval_brick_plane(v_world_pos.zy, m_x);
	vec4 by = eval_brick_plane(v_world_pos.xz, m_y);
	vec4 bz = eval_brick_plane(v_world_pos.xy, m_z);

	vec4 sample_tri = bx * w.x + by * w.y + bz * w.z;
	float mortar_mask = m_x * w.x + m_y * w.y + m_z * w.z;

	// Ground splashback + triplanar weathering + vertex soot (COLOR.g) in linear space
	float splash = exp(-max(v_world_pos.y, 0.0) * 0.85) * 0.55;
	float drip_x = fbm2(vec2(v_world_pos.z, v_world_pos.y * 0.25) * 2.5);
	float drip_y = fbm2(v_world_pos.xz * 2.5);
	float drip_z = fbm2(vec2(v_world_pos.x, v_world_pos.y * 0.25) * 2.5);
	float drip = drip_x * w.x + drip_y * w.y + drip_z * w.z;
	float safe_soot = clamp(soot_intensity, 0.0, 1.0);
	float soot = clamp((splash + clamp(v_vert_color.g, 0.0, 1.0) * 0.65) * safe_soot * (0.6 + 0.8 * drip), 0.0, 0.82);
	vec3 albedo = mix(sample_tri.rgb, vec3(0.014, 0.013, 0.012), soot);

	// Dynamic rain wetness & downward-flowing triplanar rain rivulets
	float rain_w = clamp(global_rain_wetness, 0.0, 1.0);
	float up_facing = clamp(world_n.y * 0.5 + 0.5, 0.25, 1.0);
	float riv_x = value_noise(vec2(v_world_pos.z * 14.0, v_world_pos.y * 1.8 + TIME * 1.6));
	float riv_y = value_noise(v_world_pos.xz * 8.0 + vec2(0.0, TIME * 0.4));
	float riv_z = value_noise(vec2(v_world_pos.x * 14.0, v_world_pos.y * 1.8 + TIME * 1.6));
	float rivulet = riv_x * w.x + riv_y * w.y + riv_z * w.z;
	float wetness = clamp(rain_w * up_facing * (0.72 + 0.28 * rivulet), 0.0, 1.0);

	albedo = pow(max(albedo, vec3(0.001)), vec3(1.0 + 0.42 * wetness));
	float base_rough = mix(0.84, 0.94, mortar_mask);
	float roughness = mix(base_rough, 0.16, wetness * (1.0 - mortar_mask * 0.45));

	// Scale-invariant Mikkelsen screen-space derivative normal perturbation
	float h = sample_tri.a;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhdx = dFdx(h);
	float dhdy = dFdy(h);
	vec3 base_n = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));
	float bump_m = max(normal_strength, 0.0) * 0.018 * (1.0 - 0.55 * wetness);
	NORMAL = perturb_normal_mikkelsen(base_n, dpdx, dpdy, dhdx, dhdy, bump_m, 4.0);

	// Subtle Bell Tower mortar corruption veins driven by vertex COLOR.b
	float corrupt = clamp(v_vert_color.b, 0.0, 1.0);
	vec3 vein_emission = vec3(0.0);
	if (corrupt > 0.01) {
		float vn_x = value_noise(vec2(v_world_pos.z, v_world_pos.y * 0.7) * 1.8);
		float vn_y = value_noise(v_world_pos.xz * 1.8);
		float vn_z = value_noise(vec2(v_world_pos.x, v_world_pos.y * 0.7) * 1.8);
		float vn = vn_x * w.x + vn_y * w.y + vn_z * w.z;
		float pulse = 0.65 + 0.35 * sin(TIME * 2.6 - v_world_pos.y * 0.55 + vn * 4.0);
		float vein_mask = clamp(mortar_mask * smoothstep(0.30, 0.76, vn) * corrupt, 0.0, 1.0);
		vec3 vein_col = mix(vec3(1.0, 0.48, 0.015), vec3(1.0, 0.015, 0.035), clamp(corrupt * 0.85, 0.0, 1.0));
		vein_emission = vein_col * vein_mask * pulse * 3.8;
	}

	ALBEDO = albedo;
	ROUGHNESS = roughness;
	SPECULAR = mix(0.45, 0.72, wetness);
	AO = mix(0.35, 1.0, clamp(v_vert_color.r, 0.0, 1.0)) * (1.0 - mortar_mask * 0.28);
	AO_LIGHT_AFFECT = 0.65;
	EMISSION = vein_emission;
}
