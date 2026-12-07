shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// building_roof — slate / clay tile / asphalt shingle / membrane / gravel ballast / standing seam / copper / concrete.
// Mapping is world-space and slope-aware (UVs are ignored): u runs along the eave, v runs up the slope,
// so every roof (procedural gable, hip, mansard, multi-wing) gets correctly oriented courses.
// COLOR.b idx: 0 slate, 1 clay tile, 2 asphalt shingle, 3 membrane (TPO/EPDM), 4 gravel ballast,
//   5 standing-seam metal, 6 copper patina, 7 concrete deck; tint selects colourway / jitter.

#include "res://shaders/building_common.gdshaderinc"

uniform float bump_strength = 1.0;

varying vec3 v_world;
varying vec3 v_wn;

const vec3 SHINGLE_PAL[6] = vec3[6](
	vec3(0.22, 0.22, 0.23),
	vec3(0.40, 0.39, 0.37),
	vec3(0.33, 0.25, 0.19),
	vec3(0.20, 0.26, 0.22),
	vec3(0.12, 0.12, 0.13),
	vec3(0.45, 0.30, 0.26)
);
const vec3 SEAM_PAL[6] = vec3[6](
	vec3(0.17, 0.30, 0.22),
	vec3(0.24, 0.25, 0.27),
	vec3(0.48, 0.16, 0.13),
	vec3(0.62, 0.64, 0.65),
	vec3(0.26, 0.20, 0.15),
	vec3(0.30, 0.36, 0.44)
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
	vec3 wn = normalize(v_wn);
	vec2 uv;
	bool flat_r = wn.y > 0.985;
	if (flat_r) {
		uv = v_world.xz;
	} else {
		vec3 t = normalize(cross(vec3(0.0, 1.0, 0.0), wn));
		vec3 s = normalize(cross(wn, t));
		uv = vec2(dot(v_world, t), dot(v_world, s));
	}
	vec3 col = vec3(0.5);
	float rough = 0.85;
	float metal = 0.0;
	float h = 0.0;
	float porosity = 0.4;
	vec2 fw = max(fwidth(uv), vec2(1e-5));
	if (idx == 0 || idx == 2) {
		// slate (0.30 x 0.18 exposure) / 3-tab asphalt (0.333 x 0.142)
		vec2 tile = idx == 0 ? vec2(0.30, 0.18) : vec2(0.333, 0.142);
		float row = floor(uv.y / tile.y);
		float x = uv.x + (idx == 0 ? mod(row, 2.0) * 0.5 : bh_hash12(vec2(row, 3.0))) * tile.x;
		vec2 cell = vec2(floor(x / tile.x), row);
		vec2 loc = vec2(fract(x / tile.x), fract(uv.y / tile.y));
		// Distance AA: per-tile colour jitter and course lines are sub-pixel at range and alias into
		// black/white speckle, so everything high-frequency converges to its mean as fwidth grows.
		float aa = bh_aa_fade(uv, tile.y);
		float hc = mix(bh_hash12(cell), 0.5, aa);
		float gap = smoothstep(0.0, 0.02 + fw.x / tile.x, loc.x);
		float edge = smoothstep(0.0, 0.18 + fw.y / tile.y, loc.y); // shadow at the butt of each course
		if (idx == 0) {
			vec3 slate = mix(vec3(0.19, 0.20, 0.22), vec3(0.25, 0.235, 0.24), tint);
			col = slate * (0.84 + 0.28 * hc);
			col = mix(col, col * vec3(1.05, 0.98, 0.90), smoothstep(0.88, 0.92, hc) * 0.5 * (1.0 - aa));
			rough = 0.80;
		} else {
			int ci = int(floor(tint * 5.99));
			col = SHINGLE_PAL[ci] * (0.88 + 0.20 * hc);
			// granules (~2.5 cm): faded out once a pixel covers more than ~half a granule
			float gfade = 1.0 - smoothstep(0.008, 0.025, max(fw.x, fw.y));
			col *= mix(1.0, 0.88 + 0.24 * bh_vnoise(uv * 40.0), gfade);
			rough = 0.95;
			porosity = 0.6;
		}
		float m = mix(gap * mix(0.55, 1.0, edge), 0.85, aa);
		col *= m;
		h = (edge * 0.006 + hc * 0.002) * (1.0 - aa);
	} else if (idx == 1) {
		// clay barrel tile: 0.24 wide channels, 0.33 exposure
		vec2 tile = vec2(0.24, 0.33);
		float row = floor(uv.y / tile.y);
		vec2 loc = vec2(fract(uv.x / tile.x), fract(uv.y / tile.y));
		vec2 cell = vec2(floor(uv.x / tile.x), row);
		float barrel = sin(loc.x * 3.14159);
		float hc = bh_hash12(cell);
		vec3 clay = mix(vec3(0.54, 0.26, 0.16), vec3(0.44, 0.21, 0.14), tint);
		col = clay * (0.82 + 0.24 * hc) * mix(0.62, 1.0, barrel);
		col *= mix(0.7, 1.0, smoothstep(0.0, 0.12, loc.y));
		float aa = bh_aa_fade(uv, tile.x);
		col = mix(col, clay * 0.80, aa);
		rough = 0.78;
		h = barrel * 0.03 * (1.0 - aa);
	} else if (idx == 3) {
		// single-ply membrane: white TPO or (tint > 0.75) black EPDM, 3 m seams, ponding stains
		vec3 mem = tint > 0.75 ? vec3(0.14, 0.14, 0.15) : mix(vec3(0.68, 0.68, 0.66), vec3(0.47, 0.48, 0.47), tint / 0.75);
		float seam = 1.0 - smoothstep(0.0, 0.03 + fw.x, abs(fract(uv.x / 3.0) - 0.5) * 3.0 - 1.45);
		float dirt = bh_fbm(uv * 0.35 + vec2(tint * 10.0));
		col = mem * (0.84 + 0.22 * dirt);
		col *= 1.0 - 0.25 * smoothstep(0.62, 0.85, bh_fbm(uv * 0.12));
		col *= mix(1.0, 0.9, seam);
		rough = 0.75;
		h = seam * 0.003;
	} else if (idx == 4) {
		// gravel ballast: stones (~5 cm) fade to their mean once sub-pixel (main speckle source at range)
		float fwm = max(fw.x, fw.y);
		float f1 = 1.0 - smoothstep(0.012, 0.04, fwm);
		float f2 = 1.0 - smoothstep(0.03, 0.10, fwm);
		float g1 = mix(0.5, bh_hash12(floor(uv * 20.0)), f1);
		float g2 = mix(0.5, bh_vnoise(uv * 6.0), f2);
		col = mix(vec3(0.42, 0.41, 0.39), vec3(0.58, 0.56, 0.53), g1 * 0.6 + g2 * 0.4);
		col *= 0.85 + 0.25 * bh_fbm(uv * 0.3);
		rough = 0.98;
		porosity = 0.7;
		h = (g1 - 0.5) * 0.006 * f1;
	} else if (idx == 5 || idx == 6) {
		float pitch = idx == 5 ? 0.45 : 0.50;
		float lx = fract(uv.x / pitch);
		float saa = bh_aa_fade(uv, pitch);
		float seam = (1.0 - smoothstep(0.0, 0.035 + fw.x / pitch, min(lx, 1.0 - lx))) * (1.0 - saa) + 0.08 * saa;
		if (idx == 5) {
			int ci = int(floor(tint * 5.99));
			col = SEAM_PAL[ci];
			metal = 0.55;
			rough = 0.42;
		} else {
			vec3 verd = vec3(0.36, 0.60, 0.52);
			vec3 brown = vec3(0.45, 0.28, 0.17);
			float pat = smoothstep(0.3, 0.75, bh_fbm(uv * vec2(0.8, 0.25)) + tint * 0.3);
			col = mix(brown, verd, pat);
			metal = mix(0.6, 0.05, pat);
			rough = mix(0.45, 0.8, pat);
		}
		col *= 0.98 + (1.0 - saa) * (0.12 * bh_vnoise(vec2(floor(uv.x / pitch), uv.y * 0.2)) - 0.06);
		col *= mix(1.0, 0.8, seam);
		h = seam * 0.01;
		porosity = 0.05;
	} else {
		float n = bh_fbm(uv * 0.8);
		col = vec3(0.60, 0.59, 0.56) * (0.85 + 0.25 * n);
		col *= 1.0 - 0.22 * smoothstep(0.6, 0.85, bh_fbm(uv * 0.25 + 7.0));
		// painted parking stripes every 2.75 m (only on garage roof decks, flat)
		if (flat_r) {
			float sx = abs(fract(uv.x / 2.75) - 0.5) * 2.75;
			col = mix(col, vec3(0.85, 0.84, 0.78), (1.0 - smoothstep(0.05, 0.05 + fw.x, sx)) * 0.85 * step(0.5, fract(uv.y / 11.0)));
		}
		rough = 0.92;
		porosity = 0.6;
	}
	col *= mix(0.55, 1.0, COLOR.r);
	vec3 lin = pow(clamp(col, vec3(0.0), vec3(1.0)), vec3(2.2));
	bh_wet(lin, rough, porosity, 1.0);
	ALBEDO = lin;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.32;
	float dist = length(VERTEX);
	float detail = 1.0 - smoothstep(25.0, 140.0, dist);
	NORMAL = bh_bump(NORMAL, VERTEX, h, bump_strength * detail);
}
