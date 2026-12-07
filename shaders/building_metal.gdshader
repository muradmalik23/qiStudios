shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// building_metal — anodised frames, aluminium, corrugated / ribbed siding, HVAC equipment, steel.
// UV: metric (u along, v up); horizontal faces use world XZ.
// COLOR.b idx: 0 dark bronze anodised, 1 clear aluminium, 2 corrugated siding (tint -> colour), 3 black steel,
//   4 box-rib panel (tint -> colour), 5 galvanised HVAC grey, 6 white painted metal, 7 weathering steel.

#include "res://shaders/building_common.gdshaderinc"

uniform float bump_strength = 1.0;

varying vec3 v_world;
varying vec3 v_wn;

const vec3 SIDING_PAL[8] = vec3[8](
	vec3(0.62, 0.64, 0.65),
	vec3(0.72, 0.66, 0.54),
	vec3(0.86, 0.86, 0.84),
	vec3(0.44, 0.52, 0.60),
	vec3(0.30, 0.42, 0.33),
	vec3(0.52, 0.20, 0.16),
	vec3(0.33, 0.27, 0.22),
	vec3(0.55, 0.56, 0.52)
);

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	int idx;
	float tint;
	bh_decode(COLOR.b, idx, tint);
	idx = clamp(idx, 0, 7);
	vec2 uv = UV;
	if (abs(v_wn.y) > 0.7) {
		uv = v_world.xz;
	}
	vec3 col;
	float metal = 0.7;
	float rough = 0.45;
	float h = 0.0;
	vec2 fw = max(fwidth(uv), vec2(1e-5));
	if (idx == 0) {
		col = vec3(0.20, 0.17, 0.13);
	} else if (idx == 1) {
		col = vec3(0.70, 0.71, 0.72);
		metal = 0.9;
		rough = 0.35;
	} else if (idx == 2 || idx == 4) {
		int ci = int(floor(tint * 7.99));
		col = SIDING_PAL[ci];
		float pitch = idx == 2 ? 0.068 : 0.30;
		float ph = fract(uv.x / pitch);
		float rib = idx == 2 ? 0.5 + 0.5 * cos(ph * 6.28318) : smoothstep(0.0, 0.08, abs(ph - 0.5) - 0.36);
		float aa = bh_aa_fade(uv, pitch);
		rib = mix(rib, 0.5, aa);
		col *= 0.80 + 0.28 * rib;
		h = rib * (idx == 2 ? 0.012 : 0.02);
		metal = 0.45;
		rough = 0.5;
		// horizontal panel laps every 3 m and dirt bands near the ground
		col *= 1.0 - 0.08 * (1.0 - smoothstep(0.0, 0.02 + fw.y, abs(fract(uv.y / 3.0) - 0.5) * 3.0 - 1.47));
	} else if (idx == 3) {
		col = vec3(0.05, 0.05, 0.055);
		metal = 0.6;
		rough = 0.5;
	} else if (idx == 5) {
		col = vec3(0.56, 0.58, 0.59);
		float louv = fract(uv.y / 0.05);
		col *= 0.88 + 0.16 * smoothstep(0.2, 0.8, louv);
		metal = 0.75;
		rough = 0.5;
		h = louv * 0.002;
	} else if (idx == 6) {
		col = vec3(0.82, 0.82, 0.80);
		metal = 0.2;
		rough = 0.5;
	} else {
		col = mix(vec3(0.36, 0.18, 0.10), vec3(0.28, 0.14, 0.08), bh_fbm(uv * 1.5));
		metal = 0.25;
		rough = 0.85;
	}
	col *= 0.92 + 0.12 * bh_fbm(uv * 0.9 + vec2(tint * 7.0));
	float streak = bh_vnoise(vec2(uv.x * 4.0, uv.y * 0.2));
	col *= 1.0 - 0.10 * smoothstep(0.6, 0.95, streak);
	col *= mix(0.5, 1.0, COLOR.r);
	vec3 lin = pow(clamp(col, vec3(0.0), vec3(1.0)), vec3(2.2));
	bh_wet(lin, rough, 0.15, 1.0);
	ALBEDO = lin;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
	float dist = length(VERTEX);
	float detail = 1.0 - smoothstep(20.0, 110.0, dist);
	NORMAL = bh_bump(NORMAL, VERTEX, h, bump_strength * detail);
}
