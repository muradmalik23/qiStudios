shader_type spatial;
// Purdue Bell Tower masonry (landmarks-a). UV = metres in the face plane (u along the face, v = -height),
// so brick courses stay aligned on the tower's rotated (~45 deg) faces where world triplanar would ghost.
// mode 0 = red face brick (running bond, US modular), 1 = jointed limestone / cast stone, 2 = smooth stone.
// COLOR.rgb multiplies albedo (baked AO / tint). Mild global wetness response.
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float global_rain_wetness;

uniform int mode = 0;
uniform vec3 brick_a : source_color = vec3(0.56, 0.21, 0.15);
uniform vec3 brick_b : source_color = vec3(0.45, 0.16, 0.12);
uniform vec3 brick_dark : source_color = vec3(0.28, 0.11, 0.09);
uniform vec3 mortar_col : source_color = vec3(0.70, 0.67, 0.62);
uniform vec2 brick_size = vec2(0.2032, 0.0677);
uniform float mortar_w = 0.0095;
uniform vec3 stone_col : source_color = vec3(0.88, 0.86, 0.81);
uniform vec3 stone_col2 : source_color = vec3(0.82, 0.79, 0.73);
uniform vec2 block_size = vec2(1.20, 0.60);
uniform float joint_w = 0.006;
uniform float bump_strength = 1.0;
uniform float wet_response = 0.55;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.2);
		a *= 0.5;
	}
	return s;
}

// Returns height (0 = joint bottom, 1 = unit face) and writes cell id.
float brick_height(vec2 uv, out vec2 cell, out vec2 local) {
	vec2 p = uv / brick_size;
	float row = floor(p.y);
	p.x += mod(row, 2.0) * 0.5;
	cell = floor(p);
	local = fract(p);
	vec2 mw = vec2(mortar_w) / brick_size;
	vec2 d = min(local, 1.0 - local) / mw;
	float e = min(d.x, d.y);
	return smoothstep(0.35, 1.25, e);
}

float stone_height(vec2 uv, out vec2 cell, out vec2 local) {
	vec2 p = uv / block_size;
	float row = floor(p.y);
	p.x += fract(row * 0.37) ;
	cell = floor(p);
	local = fract(p);
	vec2 jw = vec2(joint_w) / block_size;
	vec2 d = min(local, 1.0 - local) / jw;
	float e = min(d.x, d.y);
	return smoothstep(0.3, 1.4, e);
}

float surf_height(vec2 uv) {
	vec2 c;
	vec2 l;
	if (mode == 0) {
		return brick_height(uv, c, l) * 0.9 + vnoise(uv * 60.0) * 0.1;
	} else if (mode == 1) {
		return stone_height(uv, c, l) * 0.85 + fbm(uv * 9.0) * 0.15;
	}
	return fbm(uv * 7.0) * 0.4;
}

void fragment() {
	vec2 uv = UV;
	vec2 fw = fwidth(uv);
	float px = max(fw.x, fw.y);
	vec2 cell;
	vec2 local;
	vec3 alb;
	float rough;
	float h;
	float wet = clamp(global_rain_wetness, 0.0, 1.0) * wet_response;
	if (mode == 0) {
		h = brick_height(uv, cell, local);
		float r = hash12(cell * vec2(1.0, 3.7) + 3.1);
		float r2 = hash12(cell + 11.7);
		vec3 bc = mix(brick_a, brick_b, r);
		bc = mix(bc, brick_dark, step(0.86, r2) * 0.75);
		bc *= 0.88 + 0.24 * vnoise(uv * vec2(28.0, 40.0) + cell);
		// fade brick detail to average at distance (anti-alias)
		float detail = 1.0 - smoothstep(0.012, 0.05, px);
		vec3 avg = mix(mix(brick_a, brick_b, 0.5) * 0.97, mortar_col, 0.16);
		alb = mix(avg, mix(mortar_col, bc, h), detail);
		rough = mix(0.88, mix(0.93, 0.80, h), detail);
	} else if (mode == 1) {
		h = stone_height(uv, cell, local);
		float r = hash12(cell + 5.3);
		vec3 sc = mix(stone_col, stone_col2, r * 0.6 + fbm(uv * 3.0) * 0.4);
		float detail = 1.0 - smoothstep(0.02, 0.09, px);
		alb = mix(sc, sc * mix(0.72, 1.0, h), detail);
		rough = 0.78;
	} else {
		h = 1.0;
		alb = mix(stone_col, stone_col2, fbm(uv * 2.5));
		rough = 0.72;
	}
	// grime streaks below ledges (vertical faces), subtle
	float streak = fbm(vec2(uv.x * 3.0, uv.y * 0.35));
	alb *= mix(1.0, 0.86, smoothstep(0.55, 0.85, streak) * 0.6);
	alb *= COLOR.rgb;
	alb *= mix(1.0, 0.72, wet);
	ALBEDO = alb;
	ROUGHNESS = mix(rough, 0.35, wet * 0.8);
	SPECULAR = 0.5;
	// procedural normal map from height finite differences (in UV metres)
	float e = 0.004;
	float hc = surf_height(uv);
	float hx = surf_height(uv + vec2(e, 0.0));
	float hy = surf_height(uv + vec2(0.0, e));
	float fade = 1.0 - smoothstep(0.01, 0.06, px);
	vec2 g = vec2(hx - hc, hy - hc) * bump_strength * fade * 0.9;
	vec3 nm = normalize(vec3(-g.x, g.y, 1.0));
	NORMAL_MAP = nm * 0.5 + 0.5;
	AO = mix(0.55, 1.0, h);
	AO_LIGHT_AFFECT = 0.4;
}
