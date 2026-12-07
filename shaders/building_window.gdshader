shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// building_window — procedural punched window: frame, mullions/muntins, reflective glass, interior-mapped room
// (back wall, floor, ceiling, side walls, desk/shelf silhouettes), blinds/curtains and deterministic lit rooms
// that read at night. No textures.
// UV  : metres inside the window; UV.x increases along cross(UP, outward_normal), UV.y up.
// UV2 : window size (w, h) in metres.
// COLOR.r ao, COLOR.g per-window random seed,
// COLOR.b idx (kind): 0 office cool, 1 residential warm, 2 dorm mixed, 3 storefront, 4 house (white trim),
//   5 gothic (stone mullions, leaded), 6 industrial steel sash, 7 dark tinted;  tint = lit fraction.
// Geometry: the window quad lies (almost) flush with the wall; the reveal/recess is faked by parallax.
// COLOR.a pattern: floor(a*7+0.5): 0 fixed, 1 double-hung, 2 2x2, 3 colonial 6/6, 4 casement split,
//   5 ribbon (mullion every ~1.5 m + transom), 6 industrial grid, 7 lancet (narrow lights + high transom).

#include "res://shaders/building_common.gdshaderinc"

uniform float emission_energy = 2.2;
uniform float night_boost = 1.0;
// 0 = day, 1 = night. Set by BuildingMaterials.set_night_factor() (driven by WeatherTimeController).
uniform float night_factor : hint_range(0.0, 1.0) = 1.0;
uniform vec3 warm_light : source_color = vec3(1.0, 0.80, 0.55);
uniform vec3 cool_light : source_color = vec3(0.86, 0.92, 1.0);

varying vec3 v_world;
varying vec3 v_wn;

float line_mask(float x, float period, float half_w, float fwx) {
	if (period <= 0.0) {
		return 0.0;
	}
	float d = abs(fract(x / period + 0.5) - 0.5) * period;
	return 1.0 - smoothstep(half_w - fwx, half_w + fwx, d);
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	int kind;
	float lit_frac;
	bh_decode(COLOR.b, kind, lit_frac);
	kind = clamp(kind, 0, 7);
	int pat = int(floor(COLOR.a * 7.0 + 0.5));
	vec2 sz = max(UV2, vec2(0.25));
	vec2 p = clamp(UV, vec2(0.0), sz);
	float rnd = COLOR.g;
	vec2 fw = max(fwidth(UV), vec2(1e-4));

	// ---------------- parallax reveal: the quad is flush with the wall, the glass sits `recess` behind it ----
	vec3 wn = normalize(v_wn);
	vec3 t = normalize(cross(vec3(0.0, 1.0, 0.0), wn));
	vec3 rd = normalize(v_world - CAMERA_POSITION_WORLD);
	vec3 r = vec3(dot(rd, t), rd.y, max(dot(rd, -wn), 0.05));
	float recess = kind == 3 ? 0.07 : (kind == 5 ? 0.24 : (kind == 4 ? 0.10 : 0.16));
	vec2 pg = UV + r.xy / r.z * recess;
	float rev = 0.0;
	float rev_shade = 1.0;
	if (pg.x < 0.0 || pg.x > sz.x) {
		rev = 1.0;
		rev_shade = 0.55 + 0.25 * clamp(dot(wn, vec3(0.3, 0.8, 0.2)), 0.0, 1.0);
	}
	if (pg.y < 0.0) {
		rev = 1.0;
		rev_shade = 0.9;
	} else if (pg.y > sz.y) {
		rev = 1.0;
		rev_shade = 0.36;
	}
	p = clamp(pg, vec2(0.0), sz);

	// ---------------- frame + mullions ----------------
	float frame_w = 0.055;
	float mull_w = 0.022;
	vec3 frame_col = vec3(0.20, 0.17, 0.13);
	float frame_metal = 0.6;
	if (kind == 4 || kind == 1) {
		frame_col = vec3(0.90, 0.90, 0.87);
		frame_metal = 0.0;
		frame_w = 0.07;
	} else if (kind == 5) {
		frame_col = vec3(0.78, 0.73, 0.62);
		frame_metal = 0.0;
		frame_w = 0.09;
		mull_w = 0.05;
	} else if (kind == 6) {
		frame_col = vec3(0.12, 0.13, 0.13);
		mull_w = 0.016;
	} else if (kind == 0 || kind == 7) {
		frame_col = mix(vec3(0.20, 0.17, 0.13), vec3(0.70, 0.71, 0.72), step(0.6, fract(rnd * 3.7)) * 0.0);
	}
	float edge_d = min(min(p.x, sz.x - p.x), min(p.y, sz.y - p.y));
	float frame = 1.0 - smoothstep(frame_w - fw.x, frame_w + fw.x, edge_d);
	float mull = 0.0;
	if (pat == 1) {
		mull = max(mull, line_mask(p.y - sz.y * 0.5, sz.y * 4.0, 0.035, fw.y));
	} else if (pat == 2) {
		mull = max(line_mask(p.x - sz.x * 0.5, sz.x * 4.0, mull_w, fw.x), line_mask(p.y - sz.y * 0.5, sz.y * 4.0, mull_w, fw.y));
	} else if (pat == 3) {
		float lower = step(p.y, sz.y * 0.5);
		float py = p.y - (lower > 0.5 ? 0.0 : sz.y * 0.5);
		mull = max(line_mask(p.x, sz.x / 3.0, mull_w * 0.7, fw.x), line_mask(py, sz.y / 4.0, mull_w * 0.7, fw.y));
		mull = max(mull, line_mask(p.y - sz.y * 0.5, sz.y * 4.0, 0.035, fw.y));
	} else if (pat == 4) {
		mull = line_mask(p.x - sz.x * 0.5, sz.x * 4.0, 0.03, fw.x);
	} else if (pat == 5) {
		float n = max(1.0, floor(sz.x / 1.5 + 0.5));
		mull = line_mask(p.x, sz.x / n, 0.03, fw.x);
		mull = max(mull, line_mask(p.y - sz.y * 0.78, sz.y * 4.0, 0.025, fw.y));
	} else if (pat == 6) {
		float nx = max(2.0, floor(sz.x / 0.45 + 0.5));
		float ny = max(2.0, floor(sz.y / 0.40 + 0.5));
		mull = max(line_mask(p.x, sz.x / nx, mull_w, fw.x), line_mask(p.y, sz.y / ny, mull_w, fw.y));
	} else if (pat == 7) {
		float n = max(2.0, floor(sz.x / 0.55 + 0.5));
		mull = line_mask(p.x, sz.x / n, mull_w, fw.x);
		mull = max(mull, line_mask(p.y - sz.y * 0.72, sz.y * 4.0, mull_w, fw.y));
		// leaded quarries
		vec2 q = vec2(p.x + p.y, p.x - p.y) / 0.22;
		float lead = max(line_mask(q.x, 1.0, 0.04, fw.x * 6.0), line_mask(q.y, 1.0, 0.04, fw.y * 6.0));
		mull = max(mull, lead * 0.5);
	}
	float far_fade = smoothstep(60.0, 220.0, length(VERTEX));
	float solid = max(frame, mull * (1.0 - far_fade * 0.7));

	// ---------------- room interior mapping ----------------
	float room_w = sz.x + 1.2 + rnd * 1.5;
	float sill = kind == 3 ? 0.15 : 0.85;
	float ceil_y = sz.y + (kind == 3 ? 0.6 : 0.35);
	float depth = 3.5 + fract(rnd * 7.13) * 3.0;
	vec3 s0 = vec3(p.x - sz.x * 0.5, p.y, 0.0);
	float tx = ((r.x > 0.0 ? room_w * 0.5 : -room_w * 0.5) - s0.x) / (abs(r.x) > 1e-4 ? r.x : 1e-4);
	float ty = ((r.y > 0.0 ? ceil_y : -sill) - s0.y) / (abs(r.y) > 1e-4 ? r.y : 1e-4);
	float tz = depth / r.z;
	tx = tx < 0.0 ? 1e4 : tx;
	ty = ty < 0.0 ? 1e4 : ty;
	float th = min(tz, min(tx, ty));
	vec3 hp = s0 + r * th;
	vec3 wall_c = mix(vec3(0.78, 0.76, 0.70), vec3(0.70, 0.74, 0.78), fract(rnd * 13.1));
	if (kind == 1 || kind == 2 || kind == 4) {
		wall_c = mix(vec3(0.80, 0.70, 0.58), vec3(0.62, 0.66, 0.70), fract(rnd * 5.3));
	}
	vec3 room;
	float lamp = 0.0;
	if (th == tz) {
		room = wall_c * 0.85;
		// furniture silhouettes on the back wall (desk / shelf / bed / poster)
		float fx = hp.x / room_w + 0.5;
		float desk = step(-sill, hp.y) * step(hp.y, -sill + 0.75) * step(0.15, fract(fx + rnd)) * step(fract(fx + rnd), 0.65);
		float shelf = step(0.2, hp.y) * step(hp.y, ceil_y - 0.3) * step(0.72, fract(fx * 1.3 + rnd * 3.0)) * step(fract(fx * 1.3 + rnd * 3.0), 0.92);
		float poster = step(0.6, hp.y) * step(hp.y, 1.3) * step(0.25, fract(fx * 2.0 + rnd * 9.0)) * step(fract(fx * 2.0 + rnd * 9.0), 0.4);
		room = mix(room, vec3(0.22, 0.16, 0.11), desk * 0.9);
		room = mix(room, vec3(0.30, 0.22, 0.16) * (0.7 + 0.4 * line_mask(hp.y, 0.35, 0.02, 0.01)), shelf);
		room = mix(room, vec3(0.6, 0.25, 0.2) * fract(rnd * 31.0) + vec3(0.1, 0.2, 0.35), poster * step(0.5, fract(rnd * 17.0)));
		lamp = 0.65;
	} else if (th == ty) {
		if (r.y > 0.0) {
			room = vec3(0.86);
			// ceiling light panels / fixtures
			float pnl = line_mask(hp.z, 2.4, 0.3, 0.02) * line_mask(hp.x, 1.8, 0.6, 0.02);
			room += pnl * 0.6;
			lamp = 1.0 + pnl * 2.0;
		} else {
			room = kind == 0 ? vec3(0.32, 0.33, 0.36) : vec3(0.42, 0.30, 0.20);
			lamp = 0.45;
		}
	} else {
		room = wall_c * 0.75;
		lamp = 0.55;
	}
	// depth falloff
	room *= mix(1.0, 0.6, clamp(hp.z / 7.0, 0.0, 1.0));

	// blinds / curtains
	float blind_frac = fract(rnd * 23.7);
	blind_frac = blind_frac < 0.35 ? 0.0 : (blind_frac - 0.35) * 1.2;
	float blind = step(sz.y * (1.0 - blind_frac), p.y);
	vec3 blind_c = (kind == 1 || kind == 2 || kind == 4) ? mix(vec3(0.75, 0.68, 0.55), vec3(0.45, 0.50, 0.62), fract(rnd * 41.0)) : vec3(0.80, 0.80, 0.76);
	blind_c *= 0.9 + 0.1 * line_mask(p.y, 0.05, 0.01, fw.y);

	// by day fewer rooms read as lit and those that do are faint against the sunlit facade
	float day_k = mix(0.035, 1.0, night_factor * night_factor);
	bool lit = fract(rnd * 97.31 + 0.137) < lit_frac * mix(0.6, 1.0, night_factor);
	vec3 light_c = (kind == 0 || kind == 3 || kind == 7) ? cool_light : warm_light;
	if (kind == 2) {
		light_c = mix(warm_light, cool_light, step(0.6, fract(rnd * 5.9)));
		if (fract(rnd * 11.3) > 0.9) {
			light_c = vec3(0.55, 0.45, 1.0); // dorm LED strips
		}
	}
	vec3 interior = mix(room, blind_c, blind);
	float inten = lit ? (0.55 + 0.45 * fract(rnd * 3.3)) : 0.0;
	if (kind == 3) {
		inten = lit ? 1.0 : 0.15;
	}

	// glass: dark, glossy -> sky / sun reflections from the engine; interior shows through more at grazing-in.
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 4.0);
	vec3 tint_g = kind == 7 ? vec3(0.25, 0.28, 0.30) : vec3(0.55, 0.62, 0.62);
	vec3 glass_albedo = interior * tint_g * (lit ? 0.35 : 0.12) * (1.0 - fres);
	vec3 glass_emit = interior * light_c * inten * lamp * (1.0 - 0.7 * fres) * (kind == 7 ? 0.35 : 1.0);
	glass_emit *= mix(1.0, 0.75, blind);

	vec3 fc = pow(frame_col, vec3(2.2)) * mix(0.6, 1.0, COLOR.r);
	vec3 rev_col = (kind == 4 || kind == 1) ? vec3(0.86, 0.85, 0.82) : (kind == 5 ? vec3(0.76, 0.71, 0.60) : vec3(0.56, 0.52, 0.47));
	rev_col = pow(rev_col, vec3(2.2)) * rev_shade * mix(0.6, 1.0, COLOR.r);
	// lit rooms spill a little light onto the reveal at night
	vec3 spill = lit ? pow(light_c, vec3(2.2)) * 0.05 * inten : vec3(0.0);
	ALBEDO = mix(mix(pow(clamp(glass_albedo, vec3(0.0), vec3(1.0)), vec3(2.2)) + vec3(0.004), fc, solid), rev_col, rev);
	ROUGHNESS = mix(mix(0.04 + 0.04 * clamp(global_rain_wetness, 0.0, 1.0), 0.45, solid), 0.85, rev);
	METALLIC = mix(mix(0.0, frame_metal, solid), 0.0, rev);
	SPECULAR = mix(mix(0.55, 0.4, solid), 0.35, rev);
	EMISSION = pow(clamp(glass_emit, vec3(0.0), vec3(1.0)), vec3(2.2)) * emission_energy * night_boost * day_k * (1.0 - solid) * (1.0 - rev)
		+ spill * emission_energy * night_factor * rev;
}
