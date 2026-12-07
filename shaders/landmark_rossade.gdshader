shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Landmark material atlas for the landmarks-c builders (Ross-Ade / Mackey / WALC).
// Material is chosen per-vertex: COLOR.a = id / 15.0, COLOR.rgb = sRGB tint.
//  0 brick (running bond, world-space)     1 limestone blocks     2 precast concrete panels
//  3 glass curtain wall (mullion grid)     4 standing-seam metal (seams along UV.x, metres)
//  5 plain paint (tint)                    6 stadium seat treads (UV.x = m along row, UV.y 0..1 across, <0 = riser)
//  7 football turf (UV = field metres: x lateral from axis, y longitudinal from midfield, +y = south)
//  8 video board (UV 0..1)                 9 dark painted steel      10 paving / concrete flat (world xz)
// 11 punched window (glass + frame, UV 0..1 over the opening)  12 LED ribbon (UV.x metres, UV.y 0..1)
// 13 sign letters panel (UV 0..1, COLOR.r selects string)      14 emissive warm interior glow

uniform float brick_scale = 1.0;
uniform vec3 glass_tint : source_color = vec3(0.16, 0.22, 0.26);
uniform vec3 mullion_color : source_color = vec3(0.10, 0.10, 0.11);
uniform float mullion_u = 1.5;
uniform float mullion_v = 1.5;
uniform float transom_v = 4.4;
uniform vec3 gold : source_color = vec3(0.81, 0.73, 0.57);
uniform vec3 seat_gold : source_color = vec3(0.80, 0.66, 0.36);
uniform float screen_energy = 2.2;
uniform int board_string = 0;

varying vec3 v_wp;
varying vec3 v_wn;

const int FONT[238] = int[](
	14,17,19,21,25,17,14,  4,12,4,4,4,4,14,  14,17,1,2,4,8,31,  31,2,4,2,1,17,14,  2,6,10,18,31,2,2,
	31,16,30,1,1,17,14,  6,8,16,30,17,17,14,  31,1,2,4,8,8,8,  14,17,17,14,17,17,14,  14,17,17,15,1,2,12,
	14,17,17,31,17,17,17,  30,17,17,30,17,17,30,  14,17,16,16,16,17,14,  28,18,17,17,17,18,28,  31,16,16,30,16,16,31,
	31,16,16,30,16,16,16,  14,17,16,23,17,17,15,  17,17,17,31,17,17,17,  14,4,4,4,4,4,14,  17,18,20,24,20,18,17,
	16,16,16,16,16,16,31,  17,27,21,21,17,17,17,  17,17,25,21,19,17,17,  14,17,17,17,17,17,14,  30,17,17,30,16,16,16,
	30,17,17,30,20,18,17,  15,16,16,14,1,1,30,  31,4,4,4,4,4,4,  17,17,17,17,17,17,14,  17,17,17,17,17,10,4,
	17,17,10,4,4,4,4,  17,17,17,21,21,21,10,  0,0,0,31,0,0,0,  0,0,0,0,0,0,0
);
// strings (glyph indices): 0 PURDUE, 1 BOILERMAKERS, 2 ROSS-ADE STADIUM, 3 MACKEY, 4 BOILER UP, 5 PURDUE UNIVERSITY, 6 WALC, 7 MACKEY ARENA
// sign COLOR = (string / 7, style / 3, 0): style 0 gold on black, 1 white lit, 2 black on light, 3 vertical stacked letters
const int STR_PURDUE[6] = int[](24,28,25,13,28,14);
const int STR_BOILERMAKERS[12] = int[](11,23,18,20,14,25,21,10,19,14,25,26);
const int STR_ROSSADE[16] = int[](25,23,26,26,32,10,13,14,33,26,27,10,13,18,28,21);
const int STR_MACKEY[6] = int[](21,10,12,19,14,30);
const int STR_BOILERUP[9] = int[](11,23,18,20,14,25,33,28,24);
const int STR_PU[17] = int[](24,28,25,13,28,14,33,28,22,18,29,14,25,26,18,27,30);
const int STR_WALC[4] = int[](31,10,20,12);
const int STR_MACKEYARENA[12] = int[](21,10,12,19,14,30,33,10,25,14,22,10);

int str_len(int s) {
	if (s == 0) return 6;
	if (s == 1) return 12;
	if (s == 2) return 16;
	if (s == 3) return 6;
	if (s == 4) return 9;
	if (s == 5) return 17;
	if (s == 7) return 12;
	return 4;
}

int str_char(int s, int i) {
	if (s == 0) return STR_PURDUE[clamp(i, 0, 5)];
	if (s == 1) return STR_BOILERMAKERS[clamp(i, 0, 11)];
	if (s == 2) return STR_ROSSADE[clamp(i, 0, 15)];
	if (s == 3) return STR_MACKEY[clamp(i, 0, 5)];
	if (s == 4) return STR_BOILERUP[clamp(i, 0, 8)];
	if (s == 5) return STR_PU[clamp(i, 0, 16)];
	if (s == 7) return STR_MACKEYARENA[clamp(i, 0, 11)];
	return STR_WALC[clamp(i, 0, 3)];
}

// glyph pixel test; c = column 0..4, r = row 0..6 (0 = top)
float glyph_px(int g, int c, int r) {
	if (c < 0 || c > 4 || r < 0 || r > 6) return 0.0;
	int bits = FONT[g * 7 + r];
	return float((bits >> (4 - c)) & 1);
}

// Soft glyph sample at continuous coords p (x 0..5, y 0..7, y down). Rounded pixels.
float glyph_soft(int g, vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p) - 0.5;
	float on = glyph_px(g, int(cell.x), int(cell.y));
	float aa = max(fwidth(p.x), fwidth(p.y)) * 0.8 + 0.02;
	float box = 1.0 - smoothstep(0.5 - aa, 0.5 + aa, max(abs(f.x), abs(f.y)));
	// fill gaps to neighbours so strokes are continuous
	float right = glyph_px(g, int(cell.x) + (f.x > 0.0 ? 1 : -1), int(cell.y));
	float down = glyph_px(g, int(cell.x), int(cell.y) + (f.y > 0.0 ? 1 : -1));
	float m = on * box;
	m = max(m, on * right * (1.0 - smoothstep(0.5 - aa, 0.5 + aa, abs(f.y))));
	m = max(m, on * down * (1.0 - smoothstep(0.5 - aa, 0.5 + aa, abs(f.x))));
	return clamp(m, 0.0, 1.0);
}

// Text mask; p in glyph units: x 0..len*6, y 0..7 (y down)
float text_mask(int s, vec2 p) {
	if (p.y < 0.0 || p.y > 7.0 || p.x < 0.0) return 0.0;
	int n = str_len(s);
	int ci = int(floor(p.x / 6.0));
	if (ci >= n) return 0.0;
	vec2 q = vec2(p.x - float(ci) * 6.0, p.y);
	if (q.x > 5.0) return 0.0;
	return glyph_soft(str_char(s, ci), q);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.5 + vnoise(p * 2.03 + 7.1) * 0.3 + vnoise(p * 4.1 + 3.7) * 0.2;
}

vec3 srgb_to_lin(vec3 c) {
	return pow(max(c, vec3(0.0)), vec3(2.2));
}

// anti-aliased line mask: 1 inside |x| < hw
float aline(float x, float hw) {
	float w = fwidth(x) * 0.75 + 1e-4;
	return 1.0 - smoothstep(hw - w, hw + w, abs(x));
}

// periodic grid line mask with period p and half width hw
float gridline(float x, float p, float hw) {
	float d = abs(fract(x / p + 0.5) - 0.5) * p;
	float w = fwidth(x) * 0.75 + 1e-4;
	return 1.0 - smoothstep(hw - w, hw + w, d);
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	int id = int(round(COLOR.a * 15.0));
	vec3 tint = srgb_to_lin(COLOR.rgb);
	vec3 n = normalize(v_wn);
	vec2 wuv;
	if (abs(n.y) < 0.75) {
		vec3 t = normalize(vec3(-n.z, 0.0, n.x));
		wuv = vec2(dot(v_wp, t), v_wp.y);
	} else {
		wuv = v_wp.xz;
	}
	vec3 alb = tint;
	float rough = 0.8;
	float metal = 0.0;
	float spec = 0.5;
	vec3 emis = vec3(0.0);
	float grime = fbm(wuv * 0.35);

	if (id == 0) {
		// ---- brick, modular US brick 203x57 + 10 mm joints
		vec2 bs = vec2(0.2135, 0.0675) * brick_scale;
		float row = floor(wuv.y / bs.y);
		float uu = wuv.x / bs.x + 0.5 * mod(row, 2.0);
		vec2 cell = vec2(floor(uu), row);
		vec2 f = vec2(fract(uu), fract(wuv.y / bs.y));
		float mj = 0.010 / bs.x;
		float mjv = 0.010 / bs.y;
		float fw = max(fwidth(uu), fwidth(wuv.y / bs.y));
		float mortar = max(1.0 - smoothstep(mj - fw, mj + fw, min(f.x, 1.0 - f.x)),
			1.0 - smoothstep(mjv - fw, mjv + fw, min(f.y, 1.0 - f.y)));
		float h = hash12(cell);
		vec3 bc = tint * (0.80 + 0.36 * h) * mix(vec3(1.0), vec3(1.05, 0.92, 0.88), step(0.86, h));
		vec3 mortar_c = vec3(0.50, 0.47, 0.42);
		vec3 detail = mix(bc, mortar_c, mortar);
		vec3 avg = mix(tint * 0.98, mortar_c, 0.13);
		float lod = clamp(1.0 - (fw - 0.25) * 2.5, 0.0, 1.0);
		alb = mix(avg, detail, lod);
		alb *= 0.88 + 0.2 * grime;
		rough = 0.88;
	} else if (id == 1) {
		// ---- Indiana limestone ashlar
		vec2 bs = vec2(1.22, 0.61);
		float row = floor(wuv.y / bs.y);
		float uu = wuv.x / bs.x + 0.37 * mod(row, 3.0);
		vec2 cell = vec2(floor(uu), row);
		float h = hash12(cell + 11.0);
		float j = max(gridline(uu, 1.0, 0.004), gridline(wuv.y / bs.y, 1.0, 0.008));
		alb = tint * (0.93 + 0.1 * h) * (0.92 + 0.12 * fbm(wuv * 1.7));
		alb = mix(alb, alb * 0.72, j * 0.8);
		rough = 0.82;
	} else if (id == 2) {
		// ---- precast concrete panels with reveals
		float j = max(gridline(wuv.x, 3.05, 0.012), gridline(wuv.y, 1.52, 0.012));
		alb = tint * (0.9 + 0.14 * fbm(wuv * 0.9)) * (0.94 + 0.08 * hash12(floor(wuv / vec2(3.05, 1.52))));
		alb = mix(alb, alb * 0.6, j);
		alb *= 0.85 + 0.15 * smoothstep(0.2, 0.8, grime);
		rough = 0.9;
	} else if (id == 3) {
		// ---- glass curtain wall
		float mu = gridline(wuv.x, mullion_u, 0.035);
		float mv = gridline(wuv.y, mullion_v, 0.03);
		float tr = gridline(wuv.y, transom_v, 0.12);
		float frame = max(max(mu, mv), tr);
		float pane = hash12(floor(vec2(wuv.x / mullion_u, wuv.y / mullion_v)));
		vec3 g = glass_tint * tint * (0.85 + 0.3 * pane);
		alb = mix(g, mullion_color, frame);
		rough = mix(0.04, 0.5, frame);
		metal = mix(0.15, 0.6, frame);
		spec = mix(0.9, 0.5, frame);
		emis = g * 0.05 * (1.0 - frame);
	} else if (id == 4) {
		// ---- standing seam metal roof; seams along UV.x
		float seam = gridline(UV.x, 0.55, 0.025);
		float streak = vnoise(vec2(UV.x * 1.8, UV.y * 0.08));
		alb = tint * (0.86 + 0.18 * streak);
		alb = mix(alb, alb * 1.3, seam);
		rough = 0.38 + 0.12 * streak;
		metal = 0.75;
	} else if (id == 5) {
		alb = tint * (0.95 + 0.08 * grime);
		rough = 0.6;
	} else if (id == 6) {
		// ---- stadium seating tread / riser
		vec3 conc = vec3(0.50, 0.49, 0.47) * (0.9 + 0.15 * grime);
		if (UV.y < -0.5) {
			alb = conc * 0.82;
			rough = 0.9;
		} else {
			float sec_len = 9.6;
			float su = mod(UV.x, sec_len);
			float aisle = step(su, 1.25);
			float bench = smoothstep(0.30, 0.34, UV.y) * (1.0 - smoothstep(0.86, 0.90, UV.y));
			float gap = gridline(UV.x, 0.52, 0.035);
			vec3 seat = tint * (0.92 + 0.1 * hash12(vec2(floor(UV.x / 0.52), floor(UV.y))));
			seat = mix(seat, seat * 0.35, gap * bench);
			alb = mix(conc, seat, bench * (1.0 - aisle));
			// aisle nosing (gold strip)
			float nose = smoothstep(0.93, 0.96, UV.y) * aisle;
			alb = mix(alb, vec3(0.75, 0.62, 0.20), nose);
			rough = mix(0.9, 0.45, bench * (1.0 - aisle));
			metal = 0.25 * bench * (1.0 - aisle);
		}
	} else if (id == 7) {
		// ---- football field turf (Rohrman Field)
		vec2 p = UV; // x lateral (m), y longitudinal from midfield (m), +y south
		float ax = abs(p.x);
		float ay = abs(p.y);
		float stripe = step(0.5, fract(p.y / 9.144));
		vec3 g1 = vec3(0.13, 0.33, 0.09);
		vec3 g2 = vec3(0.17, 0.40, 0.11);
		vec3 turf = mix(g1, g2, stripe) * (0.9 + 0.15 * fbm(p * 2.3));
		alb = turf;
		float white = 0.0;
		bool in_field = ax <= 24.384 && ay <= 54.864;
		// border (6 ft white)
		if (ax <= 26.21 && ay <= 56.69 && !in_field) white = 1.0;
		if (in_field) {
			if (ay <= 45.72) {
				white = max(white, gridline(p.y, 4.572, 0.051));
				// hash marks every yard at sidelines & college hashes (60 ft in)
				float yardl = gridline(p.y, 0.9144, 0.051);
				float side_h = step(23.77, ax) * step(ax, 24.38);
				float mid_h = step(5.80, ax) * step(ax, 6.40);
				white = max(white, yardl * max(side_h, mid_h));
				// numbers every 10 yd, 1.83 m tall, top 8.23 m from sideline
				float k = round(p.y / 9.144);
				if (abs(k) <= 4.0 && abs(k) >= 0.0 && abs(p.y - k * 9.144) < 3.0) {
					int num = 50 - int(abs(k)) * 10;
					int d1 = num / 10;
					int d2 = num - d1 * 10;
					if (num > 0) {
						float side = sign(p.x);
						// number baseline toward sideline; glyphs read from the sideline
						float lx = (24.384 - 8.23 - ax);  // 0 at top of number (toward sideline) .. 1.83 bottom
						float ly = (p.y - k * 9.144) * side; // along line
						vec2 gp = vec2((ly + 1.75) / 0.26, (lx) / 0.2615);
						float m1 = glyph_soft(d1, gp);
						float m2 = glyph_soft(d2, gp - vec2(7.6, 0.0));
						if (d2 == 0) m2 = glyph_soft(0, gp - vec2(7.6, 0.0));
						white = max(white, max(m1, m2));
					}
				}
			} else {
				// end zones: goal line + Purdue lettering
				white = max(white, aline(ay - 45.72, 0.10));
				float ez = ay - 45.72; // 0..9.144
				int s = p.y < 0.0 ? 0 : 1;
				float len = float(str_len(s)) * 6.0 - 1.0;
				float sc = (s == 0) ? 7.0 : 3.55; // metres of field width per glyph unit row
				float gw = 44.0 / len;
				float gh = min(gw * 1.25, 1.05);
				// letters read from the end line toward midfield
				float lx = (p.y < 0.0 ? -p.x : p.x) + len * gw * 0.5;
				float ly = (9.144 - ez) - (9.144 - gh * 7.0) * 0.5;
				vec2 gp = vec2(lx / gw, ly / gh);
				float m = text_mask(s, gp);
				float sh = text_mask(s, gp + vec2(-0.18, -0.18));
				vec3 black = vec3(0.02);
				alb = mix(alb, black, clamp(sh - m, 0.0, 1.0) * 0.95);
				alb = mix(alb, srgb_to_lin(gold) * 0.9, m);
			}
			// midfield block P
			if (ay < 6.0 && ax < 6.0) {
				vec2 gp = vec2((p.x + 2.9) / 1.16, (p.y + 4.1) / 1.16);
				float m = glyph_soft(24, gp);
				float o = max(max(glyph_soft(24, gp + vec2(0.25, 0.0)), glyph_soft(24, gp - vec2(0.25, 0.0))),
					max(glyph_soft(24, gp + vec2(0.0, 0.25)), glyph_soft(24, gp - vec2(0.0, 0.25))));
				alb = mix(alb, vec3(0.015), clamp(o - m, 0.0, 1.0));
				alb = mix(alb, srgb_to_lin(gold) * 0.9, m);
			}
		}
		alb = mix(alb, vec3(0.86, 0.87, 0.86), white);
		rough = 0.92;
		spec = 0.3;
	} else if (id == 8) {
		// ---- video board: black frame + content
		vec2 p = UV;
		float border = step(p.x, 0.02) + step(0.98, p.x) + step(p.y, 0.04) + step(0.96, p.y);
		vec3 c = vec3(0.01);
		if (border < 0.5) {
			// content: big gold wordmark band at top, replay image tones below
			vec2 q = vec2((p.x - 0.12) / 0.76 * 35.0, (p.y - 0.10) / 0.28 * 7.0);
			float m = text_mask(board_string, q);
			vec3 img = mix(vec3(0.05, 0.16, 0.05), vec3(0.20, 0.45, 0.15), vnoise(p * vec2(9.0, 4.0)));
			img = mix(img, vec3(0.65, 0.55, 0.32), smoothstep(0.75, 0.8, vnoise(p * 23.0)) * 0.6);
			c = (p.y < 0.42) ? mix(vec3(0.02), srgb_to_lin(gold), m) : img;
			// scoreboard panel bottom right
			if (p.y > 0.45 && p.x > 0.66) c = vec3(0.015) + srgb_to_lin(gold) * 0.6 * gridline(p.y, 0.1, 0.004);
		}
		alb = vec3(0.01);
		emis = c * screen_energy;
		rough = 0.3;
	} else if (id == 9) {
		alb = tint * (0.9 + 0.1 * grime);
		rough = 0.5;
		metal = 0.6;
	} else if (id == 10) {
		float j = max(gridline(v_wp.x, 2.4, 0.01), gridline(v_wp.z, 2.4, 0.01));
		alb = tint * (0.88 + 0.16 * fbm(v_wp.xz * 0.6));
		alb = mix(alb, alb * 0.7, j);
		rough = 0.9;
	} else if (id == 11) {
		// ---- punched window: frame + mullion + glass
		vec2 p = UV;
		float fr = max(step(p.x, 0.06) + step(0.94, p.x), step(p.y, 0.04) + step(0.96, p.y));
		float mul = aline(p.x - 0.5, 0.025) + aline(p.y - 0.62, 0.02);
		float frame = clamp(fr + mul, 0.0, 1.0);
		vec3 g = glass_tint * (0.75 + 0.3 * hash12(floor(v_wp.xz * 0.37) + floor(v_wp.y * 0.25)));
		alb = mix(g, mullion_color * tint, frame);
		rough = mix(0.05, 0.5, frame);
		metal = mix(0.1, 0.5, frame);
		spec = mix(0.9, 0.5, frame);
		// a few lit interiors
		float lit = step(0.82, hash12(floor(v_wp.xz * 0.5) + vec2(floor(v_wp.y * 0.25))));
		emis = vec3(0.9, 0.75, 0.5) * 0.18 * lit * (1.0 - frame);
	} else if (id == 12) {
		// ---- LED ribbon board
		float cell = floor(UV.x / 40.0);
		float lx = mod(UV.x, 40.0);
		int s = int(mod(cell, 3.0)) == 0 ? 4 : (int(mod(cell, 3.0)) == 1 ? 0 : 1);
		float len = float(str_len(s)) * 6.0;
		float gh = 0.75 / 7.0 * 1.0;
		vec2 q = vec2((lx - (40.0 - len * 0.11) * 0.5) / 0.11, (1.0 - UV.y - 0.12) / 0.76 * 7.0);
		float m = text_mask(s, q);
		vec3 bg = vec3(0.004);
		alb = vec3(0.01);
		emis = mix(bg, srgb_to_lin(gold), m) * screen_energy;
		emis += vec3(0.6, 0.5, 0.25) * 0.25 * (aline(UV.y - 0.06, 0.02) + aline(UV.y - 0.94, 0.02)) * screen_energy;
		rough = 0.35;
	} else if (id == 13) {
		// ---- sign panel: string chosen by COLOR.r*7 ; letters gold or white on dark
		int s = int(round(COLOR.r * 7.0));
		int style = int(round(COLOR.g * 3.0)); // 0 gold on black, 1 white on dark metal, 2 black on transparent (light) panel
		float len = float(str_len(s)) * 6.0 - 1.0;
		vec2 q = vec2(UV.x * (len + 2.0) - 1.0, (UV.y * 9.0) - 1.0);
		float m = text_mask(s, q);
		if (style == 3) {
			// vertical blade sign: letters stacked top -> bottom, gold on black
			int nch = str_len(s);
			float yy = UV.y * (float(nch) * 9.0 + 1.0) - 1.0;
			int ci = int(floor(yy / 9.0));
			vec2 qv = vec2(UV.x * 7.0 - 1.0, yy - float(ci) * 9.0);
			m = (ci >= 0 && ci < nch) ? glyph_soft(str_char(s, ci), qv) : 0.0;
			style = 0;
		}
		vec3 bg = style == 2 ? vec3(0.75, 0.73, 0.70) : vec3(0.015);
		vec3 fg = style == 0 ? srgb_to_lin(gold) : (style == 1 ? vec3(0.85) : vec3(0.02));
		alb = mix(bg, fg, m);
		metal = style == 0 ? 0.6 * m : 0.0;
		rough = 0.4;
		if (style == 1) emis = fg * m * 0.6;
	} else if (id == 14) {
		alb = tint * 0.2;
		emis = tint * 0.9;
		rough = 0.6;
	}
	ALBEDO = alb;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	EMISSION = emis;
}
