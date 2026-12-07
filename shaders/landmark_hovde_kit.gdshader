shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Landmark material kit (landmarks-b: Hovde / PMU / Elliott / Armstrong).
// Pure procedural, world-space (builders emit geometry in WORLD coordinates), no textures.
// mode: 0 brick (running bond)  1 limestone ashlar  2 clay barrel-tile roof  3 slate roof
//       4 glass                  5 standing-seam / panel metal  6 plain   7 bronze
//       8 header-bond brick band (dark)   9 smooth stone (columns, carved trim)
// Vertex colour multiplies albedo (lets builders tint courses / panels without extra materials).

uniform int mode = 0;
uniform vec3 albedo : source_color = vec3(0.56, 0.24, 0.17);
uniform vec3 albedo2 : source_color = vec3(0.42, 0.16, 0.11);
uniform vec3 joint_color : source_color = vec3(0.70, 0.67, 0.62);
uniform float roughness_base : hint_range(0.0, 1.0) = 0.85;
uniform float metallic_base : hint_range(0.0, 1.0) = 0.0;
uniform float bump_strength : hint_range(0.0, 4.0) = 1.0;
uniform vec2 unit_size = vec2(0.225, 0.075);   // brick (len, course) / block size / tile size
uniform float joint_width = 0.012;
uniform float variation : hint_range(0.0, 1.0) = 0.35;
uniform float grime : hint_range(0.0, 1.0) = 0.25;
uniform float emission_night : hint_range(0.0, 4.0) = 0.0;

varying vec3 v_wp;
varying vec3 v_wn;
varying vec4 v_col;

float h21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.03 + 7.1) * 0.3 + vnoise(p * 4.1 + 3.7) * 0.15;
}

void vertex() {
	v_wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_col = COLOR;
}

// Surface frame: t = horizontal along the face, b = "up the face" (vertical for walls, up-slope for roofs).
void face_frame(vec3 n, out vec3 t, out vec3 b) {
	vec3 up = vec3(0.0, 1.0, 0.0);
	if (abs(n.y) > 0.985) {
		t = vec3(1.0, 0.0, 0.0);
		b = vec3(0.0, 0.0, 1.0);
	} else {
		t = normalize(cross(up, n));
		b = normalize(cross(n, t));
	}
}

// Returns height (0 = joint, 1 = unit face) and writes per-unit id.
float bond(vec2 p, vec2 size, float jw, float offset_rows, float fw, out vec2 id) {
	float row = floor(p.y / size.y);
	float shift = mod(row, 2.0) * offset_rows;
	float col = floor(p.x / size.x + shift);
	id = vec2(col, row);
	vec2 f = vec2(fract(p.x / size.x + shift) * size.x, fract(p.y / size.y) * size.y);
	vec2 e = min(f, size - f);
	float m = min(e.x, e.y);
	return smoothstep(jw * 0.5 - fw * 0.5, jw * 1.4 + fw, m);
}

float pattern_height(vec2 p, float fw, out vec2 id, out float aux) {
	aux = 0.0;
	if (mode == 0 || mode == 8) {
		return bond(p, unit_size, joint_width, 0.5, fw, id);
	} else if (mode == 1) {
		return bond(p, unit_size, joint_width, 0.37, fw, id);
	} else if (mode == 2) {
		// Barrel clay tiles: columns of round tiles running up-slope, courses overlap.
		float colw = unit_size.x;
		float u = p.x / colw;
		id = vec2(floor(u), floor(p.y / unit_size.y));
		float s = abs(fract(u) - 0.5) * 2.0;
		float barrel = sqrt(max(1.0 - s * s, 0.0));
		float course = fract(p.y / unit_size.y);
		aux = course;
		return barrel * 0.8 + 0.2 * smoothstep(0.0, 0.85, course);
	} else if (mode == 3) {
		float hgt = bond(p, unit_size, joint_width, 0.5, fw, id);
		float course = fract(p.y / unit_size.y);
		return hgt * (0.6 + 0.4 * course);
	} else if (mode == 5) {
		// Panels with seams.
		vec2 f = fract(p / unit_size);
		id = floor(p / unit_size);
		vec2 e = min(f, 1.0 - f) * unit_size;
		return smoothstep(0.0, joint_width * 2.0, min(e.x, e.y));
	}
	id = floor(p / max(unit_size, vec2(0.01)));
	return 1.0;
}

void fragment() {
	vec3 n = normalize(v_wn);
	vec3 t;
	vec3 b;
	face_frame(n, t, b);
	vec2 p = vec2(dot(v_wp, t), dot(v_wp, b));
	if (abs(n.y) < 0.985 && mode != 2 && mode != 3) {
		p.y = v_wp.y;
	}
	vec2 id;
	float aux;
	vec2 dp = fwidth(p);
	float fw = max(max(dp.x, dp.y), 1e-5);
	float hgt = pattern_height(p, fw, id, aux);
	float e = 0.004;
	vec2 id2;
	float aux2;
	float hx = pattern_height(p + vec2(e, 0.0), fw, id2, aux2);
	float hy = pattern_height(p + vec2(0.0, e), fw, id2, aux2);
	vec2 grad = vec2(hx - hgt, hy - hgt) / e;
	// Fade high-frequency bump with distance to avoid shimmer.
	float dist = length(v_wp - CAMERA_POSITION_WORLD);
	float fade = 1.0 - smoothstep(25.0, 90.0, dist);
	float bstr = bump_strength * 0.012 * fade;

	float rnd = h21(id * 1.37 + 0.71);
	float n_lo = fbm(v_wp.xz * 0.07 + v_wp.y * 0.05);
	float n_hi = fbm(p * 3.1);
	vec3 col = albedo;
	float rough = roughness_base;
	float metal = metallic_base;
	float spec = 0.5;

	if (mode == 0 || mode == 8) {
		vec3 bc = mix(albedo, albedo2, smoothstep(0.15, 0.95, rnd));
		float fl = h21(id + 9.1);
		bc *= 0.88 + 0.24 * fl * variation + 0.1 * (n_hi - 0.5);
		if (fl > 0.93) { bc = mix(bc, albedo2 * 0.6, 0.6); }
		bc = mix(joint_color * (0.9 + 0.1 * n_hi), bc, hgt);
		col = bc;
		rough = mix(0.95, roughness_base, hgt);
	} else if (mode == 1 || mode == 9) {
		vec3 sc = albedo * (0.94 + 0.08 * (rnd - 0.5) * variation * 2.0);
		sc *= 0.92 + 0.12 * n_hi;
		sc = mix(sc, albedo2, smoothstep(0.55, 0.95, fbm(p * 0.6 + rnd * 3.0)) * 0.35);
		if (mode == 1) { sc = mix(joint_color, sc, mix(0.55, 1.0, hgt)); }
		col = sc;
	} else if (mode == 2) {
		vec3 tc = mix(albedo, albedo2, rnd * variation * 1.6);
		tc *= 0.55 + 0.45 * hgt;
		tc *= 0.92 + 0.15 * n_hi;
		col = tc;
	} else if (mode == 3) {
		vec3 sc = mix(albedo, albedo2, rnd);
		sc *= 0.75 + 0.25 * hgt;
		col = sc;
	} else if (mode == 4) {
		// Glass: dark, reflective. Faint interior variation per pane via world cell hash.
		vec2 cell = floor(vec2(dot(v_wp, t), v_wp.y) / vec2(1.6, 3.6));
		float lit = h21(cell + 3.3);
		col = albedo * (0.75 + 0.5 * lit);
		rough = roughness_base;
		metal = metallic_base;
		spec = 0.9;
		EMISSION = albedo2 * step(0.82, lit) * emission_night;
	} else if (mode == 5) {
		vec3 mc = mix(albedo, albedo2, rnd * variation);
		mc *= 0.9 + 0.12 * n_hi;
		col = mc;
	} else if (mode == 7) {
		col = mix(albedo, albedo2, smoothstep(0.35, 0.8, n_hi));
	}
	// Pixel-footprint anti-aliasing: when a course/unit covers only a few pixels, converge to the mean colour.
	float lod = smoothstep(0.22, 0.85, fw / max(min(unit_size.x, unit_size.y), 0.01));
	float cov = (1.0 - min(joint_width / max(unit_size.x, 0.01), 1.0)) * (1.0 - min(joint_width / max(unit_size.y, 0.01), 1.0));
	vec3 avg = col;
	if (mode == 0 || mode == 8) { avg = mix(joint_color, mix(albedo, albedo2, 0.5) * 0.97, cov); }
	else if (mode == 1) { avg = mix(joint_color, albedo * 0.97, mix(0.55, 1.0, cov)); }
	else if (mode == 2) { avg = mix(albedo, albedo2, 0.5 * variation * 1.6) * 0.82; }
	else if (mode == 3) { avg = mix(albedo, albedo2, 0.5) * 0.88; }
	else if (mode == 5) { avg = mix(albedo, albedo2, 0.5 * variation); }
	col = mix(col, avg * (0.94 + 0.12 * n_lo), lod);
	// Large-scale weathering / grime
	float g = grime * (0.6 * n_lo + 0.4 * smoothstep(0.6, 1.0, n.y));
	col *= 1.0 - g * 0.35;
	col *= v_col.rgb;

	vec3 pn = normalize(n - (grad.x * t + grad.y * b) * bstr);
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;
	NORMAL = normalize((VIEW_MATRIX * vec4(pn, 0.0)).xyz);
}
