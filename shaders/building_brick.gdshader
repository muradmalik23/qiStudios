shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// building_brick — procedural face brick for Purdue / West Lafayette buildings.
// UV: metric wall coordinates (x = metres along wall, y = metres up). Horizontal faces use world XZ.
// COLOR.b idx = brick palette (0 campus red, 1 deep red, 2 orange red, 3 brown, 4 dark plum-brown, 5 buff,
//   6 painted cream, 7 grey); tint = per-building colour/value jitter.
// COLOR.a  > 0.5 -> common bond (header course every 7th course, darker headers); else running bond.

#include "res://shaders/building_common.gdshaderinc"

uniform float bump_strength = 1.0;
uniform float detail_fade_start = 35.0;
uniform float detail_fade_end = 140.0;

varying vec3 v_world;
varying vec3 v_wn;

const vec3 BRICK_PAL[8] = vec3[8](
	vec3(0.56, 0.255, 0.185),
	vec3(0.45, 0.190, 0.150),
	vec3(0.58, 0.315, 0.225),
	vec3(0.47, 0.300, 0.215),
	vec3(0.34, 0.205, 0.175),
	vec3(0.74, 0.620, 0.460),
	vec3(0.84, 0.810, 0.750),
	vec3(0.56, 0.540, 0.510)
);

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	int idx;
	float tint;
	bh_decode(COLOR.b, idx, tint);
	vec2 uv = UV;
	if (abs(v_wn.y) > 0.7) {
		uv = v_world.xz;
	}
	float course = 0.0677;
	float blen = 0.2032;
	float mortar = 0.0098;
	float row = floor(uv.y / course);
	bool common_bond = COLOR.a > 0.5;
	bool header = common_bond && mod(row, 7.0) > 5.5;
	float len = header ? blen * 0.5 : blen;
	float off = header ? 0.25 * len : mod(row, 2.0) * 0.5 * len;
	float x = uv.x + off;
	vec2 cell = vec2(floor(x / len), row);
	vec2 loc = vec2(fract(x / len) * len, fract(uv.y / course) * course);

	// mortar mask with derivative AA
	vec2 fw = max(fwidth(uv), vec2(1e-5));
	float mx = smoothstep(mortar - fw.x, mortar + fw.x, loc.x) * (1.0 - smoothstep(len - fw.x * 0.5, len, loc.x + 0.0));
	float my = smoothstep(mortar - fw.y, mortar + fw.y, loc.y);
	float brick_m = clamp(mx * my, 0.0, 1.0);

	vec3 base = BRICK_PAL[clamp(idx, 0, 7)];
	// per-building tint: value +-10 %, slight hue swing toward orange/purple
	float tv = (tint - 0.5);
	base *= 1.0 + tv * 0.22;
	base.r *= 1.0 + tv * 0.06;
	base.b *= 1.0 - tv * 0.08;
	float hb = bh_hash12(cell + vec2(float(idx * 13), 7.0));
	float hb2 = bh_hash12(cell * 1.37 + vec2(3.1, 11.0));
	vec3 bc = base * (0.80 + 0.36 * hb);
	bc = mix(bc, bc * vec3(1.08, 0.94, 0.86), hb2 * 0.5);
	if (hb2 > 0.955) {
		bc *= 0.62; // clinker / overfired brick
	}
	if (header) {
		bc *= 0.72; // darker glazed headers
	}
	// sub-centimetre speckle / mortar grain: faded to their mean once a pixel spans a cell (distance shimmer)
	float fwm = max(fw.x, fw.y);
	float sfade = 1.0 - smoothstep(0.004, 0.012, fwm);
	float mfade = 1.0 - smoothstep(0.010, 0.030, fwm);
	float speck = mix(0.5, bh_vnoise(uv * vec2(90.0, 120.0)), sfade);
	bc *= 0.90 + 0.18 * speck;
	vec3 mortar_c = vec3(0.60, 0.585, 0.55) * (0.85 + 0.25 * mix(0.5, bh_vnoise(uv * 40.0), mfade));
	if (idx == 6) {
		mortar_c = vec3(0.80, 0.78, 0.74);
	}

	// far-field average to avoid moire
	float dist = length(VERTEX);
	float aa = max(bh_aa_fade(uv, course), smoothstep(detail_fade_start * 2.5, detail_fade_end * 3.0, dist));
	vec3 avg = mix(base * 0.97, mortar_c, 0.12);
	vec3 col = mix(mortar_c, bc, brick_m);
	col = mix(col, avg, aa);

	// weathering: soot / damp near ground, streaks below sills, large-scale mottling
	float mottle = bh_fbm(v_world.xz * 0.05 + vec2(v_world.y * 0.08, 0.0));
	col *= 0.88 + 0.22 * mottle;
	float streak = bh_vnoise(vec2(uv.x * 2.3, uv.y * 0.15));
	col *= 1.0 - 0.10 * smoothstep(0.55, 0.95, streak);
	col *= mix(0.55, 1.0, COLOR.r);

	vec3 srgb = clamp(col, vec3(0.0), vec3(1.0));
	vec3 lin = pow(srgb, vec3(2.2));
	float rough = mix(0.96, 0.84, brick_m);
	bh_wet(lin, rough, 0.75, clamp(v_wn.y * 0.5 + 0.75, 0.0, 1.0));
	ALBEDO = lin;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = 0.35;

	float detail = 1.0 - smoothstep(detail_fade_start, detail_fade_end, dist);
	float h = (brick_m * 0.008 + speck * 0.0012 * sfade) * (1.0 - aa);
	NORMAL = bh_bump(NORMAL, VERTEX, h, bump_strength * detail);
}
