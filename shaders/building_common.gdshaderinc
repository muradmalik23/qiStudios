// building_common.gdshaderinc — shared helpers for the procedural Purdue building shaders
// (building_brick / stone / roof / metal / window / curtain / siding). Owned by the MAP buildings worker.
//
// Vertex-colour contract for every building_* surface (written by procgen/OsmBuildingExtruder.gd):
//   COLOR.r  ambient occlusion / grime baked per vertex (1 = clean, 0 = dark)
//   COLOR.g  per-element random or weather (windows: per-window random seed)
//   COLOR.b  style code  = (idx * 32 + tint31) / 255   -> idx 0..7 (palette / variant), tint 0..1 (per-building)
//   COLOR.a  extra parameter (shader specific; see each shader)
// No textures are used anywhere: everything is procedural so no import step is required.

global uniform float global_rain_wetness;

float bh_hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 bh_hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float bh_vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = bh_hash12(i);
	float b = bh_hash12(i + vec2(1.0, 0.0));
	float c = bh_hash12(i + vec2(0.0, 1.0));
	float d = bh_hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float bh_fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int k = 0; k < 4; k++) {
		s += a * bh_vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.7);
		a *= 0.5;
	}
	return s;
}

// Decode COLOR.b style code.
void bh_decode(float b, out int idx, out float tint) {
	float q = floor(b * 255.0 + 0.5);
	idx = int(floor(q / 32.0));
	tint = mod(q, 32.0) / 31.0;
}

// Derivative-based bump (Mikkelsen 2010, "Bump Mapping Unparametrized Surfaces on the GPU").
// h is a scalar height in metres; works in view space without tangents.
vec3 bh_bump(vec3 n, vec3 pos_view, float h, float strength) {
	vec3 dpdx = dFdx(pos_view);
	vec3 dpdy = dFdy(pos_view);
	float dhdx = dFdx(h) * strength;
	float dhdy = dFdy(h) * strength;
	vec3 r1 = cross(dpdy, n);
	vec3 r2 = cross(n, dpdx);
	float det = dot(dpdx, r1);
	vec3 grad = sign(det) * (dhdx * r1 + dhdy * r2);
	return normalize(abs(det) * n - grad);
}

// Pattern anti-aliasing helper: 0 when the pattern cell (metres) is well resolved, 1 when sub-pixel.
float bh_aa_fade(vec2 uv, float cell_m) {
	vec2 fw = fwidth(uv);
	float w = max(fw.x, fw.y);
	return smoothstep(cell_m * 0.18, cell_m * 0.55, w);
}

// Wet surface response (darkening + glossier), shared look with the rest of the campus.
void bh_wet(inout vec3 albedo, inout float rough, float porosity, float exposure) {
	float w = clamp(global_rain_wetness, 0.0, 1.0) * clamp(exposure, 0.0, 1.0);
	albedo *= mix(1.0, 1.0 - 0.38 * porosity, w);
	rough = mix(rough, max(0.12, rough * 0.45), w);
}
