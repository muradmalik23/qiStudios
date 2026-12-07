shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// building_siding — West Lafayette houses & apartments: clapboard, vinyl Dutch lap, board-and-batten, shakes.
// UV: metric wall coordinates. COLOR.b idx: 0 painted wood clapboard, 1 vinyl lap, 2 board & batten,
//   3 cedar shake; tint picks one of 12 typical house colours.

#include "res://shaders/building_common.gdshaderinc"

uniform float bump_strength = 1.0;

varying vec3 v_world;
varying vec3 v_wn;

const vec3 HOUSE_PAL[12] = vec3[12](
	vec3(0.92, 0.91, 0.88),
	vec3(0.90, 0.85, 0.72),
	vec3(0.91, 0.84, 0.60),
	vec3(0.74, 0.75, 0.74),
	vec3(0.55, 0.62, 0.68),
	vec3(0.62, 0.67, 0.55),
	vec3(0.76, 0.68, 0.55),
	vec3(0.36, 0.45, 0.55),
	vec3(0.55, 0.21, 0.17),
	vec3(0.26, 0.36, 0.29),
	vec3(0.30, 0.31, 0.32),
	vec3(0.80, 0.75, 0.66)
);

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	int idx;
	float tint;
	bh_decode(COLOR.b, idx, tint);
	idx = clamp(idx, 0, 3);
	vec2 uv = UV;
	if (abs(v_wn.y) > 0.7) {
		uv = v_world.xz;
	}
	int ci = int(floor(tint * 11.99));
	vec3 base = HOUSE_PAL[ci];
	if (idx == 3) {
		base = mix(base, vec3(0.50, 0.38, 0.27), 0.55);
	}
	vec2 fw = max(fwidth(uv), vec2(1e-5));
	float shade = 1.0;
	float h = 0.0;
	float rough = 0.7;
	if (idx == 0 || idx == 1) {
		float expo = idx == 0 ? 0.115 : 0.1016;
		float f = fract(uv.y / expo);
		// lap: thick bottom edge casts a thin shadow line, board tapers toward the top
		shade = mix(0.72, 1.0, smoothstep(0.0, 0.10 + fw.y / expo, f)) * (0.97 + 0.05 * f);
		if (idx == 1) {
			shade *= mix(0.9, 1.0, smoothstep(0.45, 0.55, f)); // Dutch lap notch
			rough = 0.55;
		}
		float aa = bh_aa_fade(uv, expo);
		shade = mix(shade, 0.93, aa);
		h = f * 0.012;
		if (idx == 0) {
			float grain = bh_vnoise(vec2(uv.x * 3.0, floor(uv.y / expo) * 7.1));
			shade *= 0.95 + 0.07 * grain;
		}
	} else if (idx == 2) {
		float pitch = 0.40;
		float f = fract(uv.x / pitch);
		float b = 1.0 - smoothstep(0.05, 0.05 + fw.x / pitch, min(f, 1.0 - f));
		shade = mix(1.0, 1.12, b) * (0.95 + 0.06 * bh_vnoise(vec2(floor(uv.x / pitch) * 3.3, uv.y * 0.8)));
		shade = mix(shade, 1.0, bh_aa_fade(uv, pitch));
		h = b * 0.02;
		rough = 0.8;
	} else {
		vec2 tile = vec2(0.20, 0.18);
		float row = floor(uv.y / tile.y);
		float x = uv.x + bh_hash12(vec2(row, 5.0)) * tile.x;
		float w = tile.x * (0.7 + 0.6 * bh_hash12(vec2(floor(x / tile.x), row)));
		vec2 cell = vec2(floor(x / tile.x), row);
		float hc = bh_hash12(cell);
		float fy = fract(uv.y / tile.y);
		float fx = fract(x / tile.x);
		shade = (0.78 + 0.34 * hc) * mix(0.7, 1.0, smoothstep(0.0, 0.12, fy)) * smoothstep(0.0, 0.04 + fw.x / tile.x, fx);
		shade = mix(shade, 0.9, bh_aa_fade(uv, tile.y));
		h = fy * 0.01;
		rough = 0.9;
	}
	vec3 col = base * shade;
	col *= 0.93 + 0.1 * bh_fbm(uv * 0.7 + vec2(tint * 13.0));
	// mildew / soil splash near the foundation
	col *= mix(0.82, 1.0, smoothstep(0.0, 0.6, uv.y));
	col *= mix(0.55, 1.0, COLOR.r);
	vec3 lin = pow(clamp(col, vec3(0.0), vec3(1.0)), vec3(2.2));
	bh_wet(lin, rough, 0.3, 0.8);
	ALBEDO = lin;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = 0.4;
	float dist = length(VERTEX);
	float detail = 1.0 - smoothstep(15.0, 80.0, dist);
	NORMAL = bh_bump(NORMAL, VERTEX, h, bump_strength * detail);
}
