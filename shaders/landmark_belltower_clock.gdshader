shader_type spatial;
// Purdue Bell Tower clock dial (landmarks-a). UV in [0,1]^2 over the dial disc, centre (0.5,0.5), +v down.
// White dial, black chapter ring + minute track, black Roman numerals (IIII style) set radially, black hands.
// Faint backlight emission so the dials read at night.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec3 dial_col : source_color = vec3(0.93, 0.92, 0.88);
uniform vec3 ink_col : source_color = vec3(0.03, 0.03, 0.035);
uniform float glow = 0.35;
uniform vec3 glow_col : source_color = vec3(1.0, 0.93, 0.78);
uniform float hours_offset = 10.13; // clock time at TIME = 0
uniform float time_scale = 1.0;     // 1 = real time

float seg(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h);
}

// glyph code: 1 = I, 2 = V, 3 = X
int glyph_at(int hour, int idx) {
	// hour 1..12 -> I II III IIII V VI VII VIII IX X XI XII
	if (hour == 1) { return idx == 0 ? 1 : 0; }
	if (hour == 2) { return idx < 2 ? 1 : 0; }
	if (hour == 3) { return idx < 3 ? 1 : 0; }
	if (hour == 4) { return idx < 4 ? 1 : 0; }
	if (hour == 5) { return idx == 0 ? 2 : 0; }
	if (hour == 6) { return idx == 0 ? 2 : (idx == 1 ? 1 : 0); }
	if (hour == 7) { return idx == 0 ? 2 : (idx < 3 ? 1 : 0); }
	if (hour == 8) { return idx == 0 ? 2 : (idx < 4 ? 1 : 0); }
	if (hour == 9) { return idx == 0 ? 1 : (idx == 1 ? 3 : 0); }
	if (hour == 10) { return idx == 0 ? 3 : 0; }
	if (hour == 11) { return idx == 0 ? 3 : (idx == 1 ? 1 : 0); }
	return idx == 0 ? 3 : (idx < 3 ? 1 : 0);
}

float glyph_w(int g) {
	return g == 1 ? 0.30 : (g == 0 ? 0.0 : 0.70);
}

// distance to the glyph strokes; p in glyph units (height 1, x from 0 to width)
float glyph_d(int g, vec2 p) {
	if (g == 1) {
		return seg(p, vec2(0.15, 0.0), vec2(0.15, 1.0));
	} else if (g == 2) {
		return min(seg(p, vec2(0.0, 1.0), vec2(0.35, 0.0)), seg(p, vec2(0.35, 0.0), vec2(0.70, 1.0)) * 1.6);
	} else if (g == 3) {
		return min(seg(p, vec2(0.0, 1.0), vec2(0.70, 0.0)), seg(p, vec2(0.0, 0.0), vec2(0.70, 1.0)) * 1.6);
	}
	return 1e3;
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0; // -1..1, +y down
	p.y = -p.y;               // +y up
	float r = length(p);
	float aa = fwidth(r) * 1.2 + 0.002;
	float ink = 0.0;
	// chapter rings
	ink = max(ink, 1.0 - smoothstep(0.0, aa, abs(r - 0.955) - 0.045));
	ink = max(ink, 1.0 - smoothstep(0.0, aa, abs(r - 0.835) - 0.008));
	ink = max(ink, 1.0 - smoothstep(0.0, aa, abs(r - 0.555) - 0.007));
	// minute track ticks between 0.835 and 0.905
	float ang = atan(p.x, p.y); // 0 at 12 o'clock, clockwise positive
	if (ang < 0.0) { ang += TAU; }
	float mt = ang / TAU * 60.0;
	float md = abs(fract(mt + 0.5) - 0.5) * TAU / 60.0 * r; // arc distance to nearest tick
	float tick_w = (abs(fract(mt / 5.0 + 0.1) - 0.1) < 0.02) ? 0.018 : 0.008;
	if (r > 0.835 && r < 0.905) {
		ink = max(ink, 1.0 - smoothstep(0.0, aa, md - tick_w));
	}
	// Roman numerals: nearest hour sector only
	int hr = int(floor(ang / (TAU / 12.0) + 0.5));
	if (hr == 0) { hr = 12; }
	float a_h = float(hr % 12) * TAU / 12.0;
	vec2 up = vec2(sin(a_h), cos(a_h));       // radial outward
	vec2 rt = vec2(up.y, -up.x);              // tangent (clockwise)
	float gh = 0.20;                          // numeral height
	vec2 c = up * 0.695;                      // numeral centre radius
	vec2 q = vec2(dot(p - c, rt), dot(p - c, up)) / gh + vec2(0.0, 0.5);
	int g0 = glyph_at(hr, 0);
	int g1 = glyph_at(hr, 1);
	int g2 = glyph_at(hr, 2);
	int g3 = glyph_at(hr, 3);
	float gap = 0.06;
	float tw = glyph_w(g0) + glyph_w(g1) + glyph_w(g2) + glyph_w(g3);
	float n_glyph = float(int(g0 > 0) + int(g1 > 0) + int(g2 > 0) + int(g3 > 0));
	tw += gap * max(n_glyph - 1.0, 0.0);
	float x = q.x + tw * 0.5;
	float d = 1e3;
	float cx = 0.0;
	d = min(d, glyph_d(g0, vec2(x - cx, q.y))); cx += glyph_w(g0) + gap;
	d = min(d, glyph_d(g1, vec2(x - cx, q.y))); cx += glyph_w(g1) + gap;
	d = min(d, glyph_d(g2, vec2(x - cx, q.y))); cx += glyph_w(g2) + gap;
	d = min(d, glyph_d(g3, vec2(x - cx, q.y)));
	// serif bars across top and bottom of the numeral
	if (abs(x - tw * 0.5) < tw * 0.5 + 0.06) {
		d = min(d, abs(q.y - 1.0));
		d = min(d, abs(q.y));
		d = min(d, 1e3);
	}
	float stroke = 0.075;
	float aa_g = fwidth(q.y) * 1.2 + 0.01;
	ink = max(ink, 1.0 - smoothstep(stroke - aa_g, stroke + aa_g, d));
	// hands
	float hours = hours_offset + TIME * time_scale / 3600.0;
	float a_hr = mod(hours, 12.0) / 12.0 * TAU;
	float a_mn = fract(hours) * TAU;
	vec2 dh = vec2(sin(a_hr), cos(a_hr));
	vec2 dm = vec2(sin(a_mn), cos(a_mn));
	float hand = 1e3;
	hand = min(hand, seg(p, -dh * 0.12, dh * 0.50) - 0.032);
	hand = min(hand, seg(p, -dm * 0.16, dm * 0.78) - 0.020);
	hand = min(hand, r - 0.05);
	ink = max(ink, 1.0 - smoothstep(-aa, aa, hand));
	vec3 col = mix(dial_col, ink_col, ink);
	ALBEDO = col;
	ROUGHNESS = mix(0.45, 0.6, ink);
	SPECULAR = 0.45;
	EMISSION = glow_col * glow * (1.0 - ink) * smoothstep(1.0, 0.9, r);
}
