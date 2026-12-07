shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// building_stone — Indiana limestone / concrete / painted trim / precast / granite / wood decking.
// UV: metric wall coordinates (horizontal faces use world XZ).
// COLOR.b idx: 0 Indiana limestone ashlar, 1 light concrete, 2 aged dark concrete, 3 white painted trim,
//   4 warm precast panel, 5 dark granite, 6 garage concrete (stains), 7 wood decking; tint = per-building jitter.

#include "res://shaders/building_common.gdshaderinc"

uniform float bump_strength = 1.0;
uniform float detail_fade_end = 120.0;

varying vec3 v_world;
varying vec3 v_wn;

const vec3 STONE_PAL[8] = vec3[8](
	vec3(0.80, 0.750, 0.640),
	vec3(0.70, 0.690, 0.660),
	vec3(0.52, 0.510, 0.490),
	vec3(0.90, 0.895, 0.875),
	vec3(0.78, 0.730, 0.650),
	vec3(0.17, 0.170, 0.180),
	vec3(0.63, 0.620, 0.590),
	vec3(0.46, 0.340, 0.230)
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
	bool horiz = abs(v_wn.y) > 0.7;
	if (horiz) {
		uv = v_world.xz;
	}
	vec3 base = STONE_PAL[idx] * (1.0 + (tint - 0.5) * 0.12);
	vec2 block = vec2(1.20, 0.60);
	float joint = 0.006;
	float rough = 0.88;
	float spec = 0.4;
	float porosity = 0.55;
	if (idx == 1 || idx == 2 || idx == 6) {
		block = vec2(2.40, 1.20);
		joint = 0.012;
		rough = 0.92;
	} else if (idx == 3) {
		block = vec2(40.0, 40.0);
		joint = 0.0;
		rough = 0.55;
		porosity = 0.15;
	} else if (idx == 4) {
		block = vec2(3.0, 1.5);
		joint = 0.016;
	} else if (idx == 5) {
		block = vec2(0.9, 0.6);
		joint = 0.003;
		rough = 0.30;
		spec = 0.55;
		porosity = 0.1;
	} else if (idx == 7) {
		block = vec2(2.4, 0.14);
		joint = 0.006;
		rough = 0.8;
	}
	float row = floor(uv.y / block.y);
	float x = uv.x + mod(row, 2.0) * 0.5 * block.x;
	vec2 cell = vec2(floor(x / block.x), row);
	vec2 loc = vec2(fract(x / block.x) * block.x, fract(uv.y / block.y) * block.y);
	vec2 fw = max(fwidth(uv), vec2(1e-5));
	float jm = 1.0;
	if (joint > 0.0) {
		jm = smoothstep(joint - fw.x, joint + fw.x, loc.x) * smoothstep(joint - fw.y, joint + fw.y, loc.y);
		float far_aa = bh_aa_fade(uv, block.y);
		jm = mix(jm, 0.97, far_aa);
	}
	// distance AA: per-block jitter, fine grain and fossil speckle converge to their means as fwidth grows
	float fwm = max(fw.x, fw.y);
	float baa = bh_aa_fade(uv, block.y);
	float hc = mix(bh_hash12(cell + vec2(float(idx * 7), 1.0)), 0.5, baa);
	vec3 col = base * (0.93 + 0.12 * hc);
	float n1 = bh_fbm(uv * 3.1);
	float gfade = 1.0 - smoothstep(0.006, 0.02, fwm);
	float n2 = mix(0.5, bh_vnoise(uv * 55.0), gfade);
	col *= 0.90 + 0.14 * n1 + 0.06 * n2;
	if (idx == 0) {
		// fossil speckle + warm/grey bed variation typical of Bedford limestone
		float spfade = 1.0 - smoothstep(0.002, 0.007, fwm);
		float sp = mix(0.07, step(0.93, bh_hash12(floor(uv * 160.0))), spfade);
		col *= 1.0 - 0.10 * sp;
		col = mix(col, col * vec3(0.94, 0.96, 1.02), smoothstep(0.4, 0.8, bh_vnoise(cell * 0.7)));
	} else if (idx == 6) {
		float stain = smoothstep(0.62, 0.9, bh_fbm(uv * 0.6 + 4.0));
		col *= 1.0 - 0.25 * stain;
		col = mix(col, vec3(0.45, 0.33, 0.24), 0.18 * smoothstep(0.7, 0.95, bh_vnoise(vec2(uv.x * 1.7, uv.y * 0.25))));
	} else if (idx == 7) {
		col *= 0.85 + 0.3 * bh_vnoise(vec2(uv.x * 2.0, cell.y * 3.1));
	}
	col *= mix(vec3(0.62), vec3(1.0), jm);
	// rain streaking down vertical faces
	if (!horiz) {
		float st = bh_vnoise(vec2(uv.x * 3.5, uv.y * 0.12 + hc));
		col *= 1.0 - 0.12 * smoothstep(0.6, 0.95, st) * (1.0 - float(idx == 3));
	}
	col *= mix(0.55, 1.0, COLOR.r);
	vec3 lin = pow(clamp(col, vec3(0.0), vec3(1.0)), vec3(2.2));
	bh_wet(lin, rough, porosity, clamp(v_wn.y * 0.5 + 0.75, 0.0, 1.0));
	ALBEDO = lin;
	ROUGHNESS = rough;
	METALLIC = 0.0;
	SPECULAR = spec;
	float dist = length(VERTEX);
	float detail = 1.0 - smoothstep(20.0, detail_fade_end, dist);
	float h = (1.0 - jm) * -0.004 + n2 * 0.0012 * gfade + n1 * 0.002;
	NORMAL = bh_bump(NORMAL, VERTEX, h, bump_strength * detail);
}
