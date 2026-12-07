shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// building_curtain — unitised curtain wall / storefront / greenhouse glazing.
// UV: metric (u along wall, v up from the building floor). Horizontal faces (skylights) use world XZ.
// COLOR.g storey height: sh = 2.6 + g * 3.0 m.   COLOR.a mullion module: ms = 0.9 + a * 1.8 m.
// COLOR.b idx: 0 blue-green reflective, 1 dark grey low-e, 2 greenhouse clear (white glazing bars, plants),
//   3 bronze / warm, 4 silver-blue, 5 spandrel-free storefront; tint = lit fraction.

#include "res://shaders/building_common.gdshaderinc"

uniform float emission_energy = 1.8;
// 0 = day, 1 = night. Set by BuildingMaterials.set_night_factor() (driven by WeatherTimeController).
uniform float night_factor : hint_range(0.0, 1.0) = 1.0;
uniform vec3 office_light : source_color = vec3(0.92, 0.95, 1.0);

varying vec3 v_world;
varying vec3 v_wn;

float lmask(float x, float period, float half_w, float fwx) {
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
	kind = clamp(kind, 0, 5);
	float sh = 2.6 + COLOR.g * 3.0;
	float ms = 0.9 + COLOR.a * 1.8;
	vec2 uv = UV;
	bool horiz = abs(v_wn.y) > 0.7;
	if (horiz) {
		uv = v_world.xz;
	}
	vec2 fw = max(fwidth(uv), vec2(1e-4));
	float far_fade = smoothstep(80.0, 300.0, length(VERTEX));
	vec2 cell = vec2(floor(uv.x / ms), floor(uv.y / sh));
	float ly = fract(uv.y / sh) * sh;
	float rnd = bh_hash12(cell + vec2(17.0, 3.0));
	float rnd_floor = bh_hash12(vec2(cell.y, 91.0) + floor(v_world.xz / 40.0));

	vec3 glass;
	vec3 mull_c = vec3(0.16, 0.17, 0.18);
	float mull_metal = 0.7;
	if (kind == 0) {
		glass = vec3(0.10, 0.17, 0.18);
	} else if (kind == 1) {
		glass = vec3(0.06, 0.065, 0.07);
	} else if (kind == 2) {
		glass = vec3(0.55, 0.60, 0.56);
		mull_c = vec3(0.86, 0.87, 0.85);
		mull_metal = 0.1;
	} else if (kind == 3) {
		glass = vec3(0.16, 0.12, 0.08);
		mull_c = vec3(0.20, 0.17, 0.13);
	} else if (kind == 4) {
		glass = vec3(0.16, 0.19, 0.24);
		mull_c = vec3(0.62, 0.63, 0.65);
	} else {
		glass = vec3(0.08, 0.09, 0.09);
	}
	float mull;
	float spandrel = 0.0;
	if (kind == 2) {
		float bars = max(lmask(uv.x, 0.61, 0.018, fw.x), lmask(uv.y, 0.75, 0.014, fw.y));
		mull = bars;
	} else {
		float mv = lmask(uv.x, ms, 0.035, fw.x);
		float mh = lmask(uv.y, sh, 0.05, fw.y);
		float sp_top = kind == 5 ? 0.0 : 0.95;
		float th = 1.0 - smoothstep(0.02 - fw.y, 0.02 + fw.y, abs(ly - sp_top));
		mull = max(max(mv, mh), th * float(kind != 5));
		spandrel = step(ly, sp_top) * float(!horiz);
	}
	mull *= 1.0 - far_fade * 0.6;

	// interior: per-module lit offices, floor-plate shadow line, ceiling glow, occasional blinds
	bool lit = fract(rnd * 31.7 + rnd_floor * 0.37) < lit_frac * mix(0.7, 1.0, night_factor);
	float ceil_glow = smoothstep(sh * 0.45, sh * 0.95, ly);
	float blinds = step(0.72, fract(rnd * 7.9)) * step(sh * (0.55 + 0.3 * fract(rnd * 3.1)), ly);
	vec3 interior = vec3(0.55, 0.56, 0.58) * (0.4 + 0.6 * ceil_glow);
	interior = mix(interior, vec3(0.80, 0.80, 0.77), blinds);
	float ndv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float fres = pow(1.0 - ndv, 4.0);
	vec3 emit = vec3(0.0);
	if (kind == 2) {
		// greenhouse: benches and foliage silhouettes behind white-washed glass
		float leaf = smoothstep(0.45, 0.7, bh_fbm(uv * vec2(1.8, 2.4)));
		float plants = step(ly, 2.2 + 0.6 * bh_vnoise(uv * 0.7)) * leaf;
		glass = mix(glass, vec3(0.20, 0.36, 0.18), plants * 0.8 * (1.0 - fres));
		if (lit) {
			emit = vec3(1.0, 0.55, 0.85) * 0.25 * (1.0 - fres); // grow lights
		}
	} else if (lit && spandrel < 0.5) {
		emit = interior * office_light * (1.0 - 0.7 * fres);
	}
	vec3 gcol = glass + (lit ? vec3(0.0) : interior * 0.03 * (1.0 - fres));
	if (spandrel > 0.5) {
		gcol = glass * 0.8 + vec3(0.02);
	}
	vec3 albedo = mix(gcol, mull_c, mull);
	float rough = mix(kind == 2 ? 0.25 : 0.05, 0.4, mull);
	rough = mix(rough, rough * 0.7, clamp(global_rain_wetness, 0.0, 1.0));
	ALBEDO = pow(clamp(albedo, vec3(0.0), vec3(1.0)), vec3(2.2)) * mix(0.6, 1.0, COLOR.r);
	ROUGHNESS = rough;
	METALLIC = mix(kind == 0 || kind == 4 ? 0.25 : 0.1, mull_metal, mull);
	SPECULAR = 0.6;
	EMISSION = pow(clamp(emit, vec3(0.0), vec3(1.0)), vec3(2.2)) * emission_energy * mix(0.035, 1.0, night_factor * night_factor) * (1.0 - mull);
}
