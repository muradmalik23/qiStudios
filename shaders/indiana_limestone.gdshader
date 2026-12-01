shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float global_rain_wetness;

uniform vec3 limestone_light : source_color = vec3(0.845, 0.818, 0.758);
uniform vec3 limestone_warm : source_color = vec3(0.765, 0.728, 0.655);
uniform vec3 grime_color : source_color = vec3(0.190, 0.182, 0.168);
uniform vec2 block_size = vec2(0.86, 0.42);
uniform float joint_width : hint_range(0.002, 0.015) = 0.005;
uniform float bump_scale : hint_range(0.1, 3.0) = 1.15;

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

// Returns vec4(albedo.rgb, height) and outputs ashlar seam [0=joint, 1=block face]
vec4 eval_ashlar(vec2 uv, out float out_seam) {
	vec2 safe_block = max(block_size, vec2(0.05));
	float row = floor(uv.y / safe_block.y);
	float stagger = mod(row, 2.0) * 0.5;
	float col = floor((uv.x / safe_block.x) + stagger);
	vec2 local = vec2(fract((uv.x / safe_block.x) + stagger), fract(uv.y / safe_block.y)) * safe_block;
	float block_rnd = hash12(vec2(col, row));

	vec2 edge = min(local, safe_block - local);
	float safe_jw = max(joint_width, 0.0005);
	float e0 = safe_jw * 0.4;
	float e1 = max(safe_jw * 1.8, e0 + 1e-4);
	float seam = smoothstep(e0, e1, min(edge.x, edge.y));
	out_seam = seam;

	// Oolitic sedimentary bedding + fine fossil grain
	float bedding = noise2(vec2(uv.x * 3.5, uv.y * 26.0 + block_rnd * 9.0));
	float oolite = noise2(uv * 110.0) * 0.6 + noise2(uv * 260.0) * 0.4;

	vec3 col_stone = mix(limestone_warm, limestone_light, clamp(0.35 + 0.45 * block_rnd + 0.2 * bedding, 0.0, 1.0));
	col_stone *= (0.92 + 0.16 * oolite);
	col_stone = mix(col_stone * 0.62, col_stone, seam);

	float h = seam * (0.8 + 0.12 * bedding + 0.08 * oolite);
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

	float seam_x = 1.0;
	float seam_y = 1.0;
	float seam_z = 1.0;
	vec4 sx = eval_ashlar(v_world_pos.zy, seam_x);
	vec4 sy = eval_ashlar(v_world_pos.xz, seam_y);
	vec4 sz = eval_ashlar(v_world_pos.xy, seam_z);

	vec4 s = sx * w.x + sy * w.y + sz * w.z;
	float seam_tri = seam_x * w.x + seam_y * w.y + seam_z * w.z;

	// Downward-facing cornice grime + triplanar weathering + vertex AO/soot
	float under_drip = clamp(-world_n.y, 0.0, 1.0) * 0.45;
	float gn_x = noise2(vec2(v_world_pos.z, v_world_pos.y * 0.4) * 3.2);
	float gn_y = noise2(v_world_pos.xz * 3.2);
	float gn_z = noise2(vec2(v_world_pos.x, v_world_pos.y * 0.4) * 3.2);
	float grime_noise = gn_x * w.x + gn_y * w.y + gn_z * w.z;
	float ao_v = clamp(v_vert_color.r, 0.0, 1.0);
	float grime = clamp(((1.0 - ao_v) * 0.65 + clamp(v_vert_color.g, 0.0, 1.0) * 0.55 + under_drip) * grime_noise, 0.0, 0.78);

	vec3 albedo = mix(s.rgb, grime_color, grime);
	float rain_w = clamp(global_rain_wetness, 0.0, 1.0);
	float wet = clamp(rain_w * (0.4 + 0.6 * max(world_n.y, 0.0)), 0.0, 1.0);
	albedo = pow(max(albedo, vec3(0.001)), vec3(1.0 + 0.30 * wet));

	// Scale-invariant Mikkelsen screen-space derivative normal perturbation
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhdx = dFdx(s.a);
	float dhdy = dFdy(s.a);
	vec3 base_n = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));
	NORMAL = perturb_normal_mikkelsen(base_n, dpdx, dpdy, dhdx, dhdy, max(bump_scale, 0.0) * 0.014, 3.5);

	ALBEDO = albedo;
	ROUGHNESS = mix(0.76, 0.22, wet);
	SPECULAR = mix(0.48, 0.68, wet);
	AO = mix(0.4, 1.0, ao_v) * (0.85 + 0.15 * seam_tri);
	AO_LIGHT_AFFECT = 0.45;
}
