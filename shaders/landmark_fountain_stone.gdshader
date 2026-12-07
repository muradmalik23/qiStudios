shader_type spatial;
// Fountain / monument stone (landmarks-a): buff precast concrete (Engineering Fountain), limestone (Loeb,
// John Purdue), red granite pavers, grey granite. UV = metres in face plane.
// COLOR.rgb multiplies albedo; COLOR.a < 0.5 enables the incised diagonal lattice relief of the
// Engineering Fountain fins. Lower faces darken where wet (wet_line_y in world Y).
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float global_rain_wetness;

uniform vec3 base_col : source_color = vec3(0.80, 0.77, 0.70);
uniform vec3 base_col2 : source_color = vec3(0.72, 0.69, 0.62);
uniform float speckle = 0.25;
uniform vec2 block_size = vec2(0.0, 0.0); // 0 = monolithic (form-tie lines only)
uniform float joint_w = 0.008;
uniform vec3 joint_col : source_color = vec3(0.45, 0.43, 0.40);
uniform float lattice_period = 0.55;
uniform float roughness_base = 0.82;
uniform float wet_line_y = -1000.0;
uniform float wet_band = 0.35;

varying vec3 v_wpos;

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
		p = p * 2.07 + vec2(5.1, 13.7);
		a *= 0.5;
	}
	return s;
}

float lattice_h(vec2 uv) {
	// diagonal grid of incised grooves + small square pockets at some intersections
	vec2 r = vec2(uv.x + uv.y, uv.x - uv.y) * 0.70710678 / lattice_period;
	vec2 f = abs(fract(r) - 0.5);
	float groove = min(f.x, f.y);
	float g = smoothstep(0.02, 0.07, groove);
	vec2 cell = floor(r);
	float pocket = step(0.72, hash12(cell)) * (1.0 - step(0.30, max(f.x, f.y))) ;
	return g * (1.0 - pocket * 0.8);
}

float joints_h(vec2 uv) {
	if (block_size.x <= 0.0) {
		return 1.0;
	}
	vec2 p = uv / block_size;
	p.x += mod(floor(p.y), 2.0) * 0.5;
	vec2 l = fract(p);
	vec2 d = min(l, 1.0 - l) * block_size / joint_w;
	return smoothstep(0.4, 1.3, min(d.x, d.y));
}

float height_fn(vec2 uv, float relief) {
	float h = joints_h(uv);
	if (relief > 0.5) {
		h *= lattice_h(uv);
	}
	return h * 0.9 + vnoise(uv * 35.0) * 0.1;
}

void vertex() {
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = UV;
	float px = max(fwidth(uv).x, fwidth(uv).y);
	float relief = 1.0 - step(0.5, COLOR.a);
	float detail = 1.0 - smoothstep(0.015, 0.08, px);
	vec3 col = mix(base_col, base_col2, fbm(uv * 1.3));
	col *= 1.0 + (vnoise(uv * 90.0) - 0.5) * speckle * detail;
	vec2 cell = block_size.x > 0.0 ? floor(uv / max(block_size, vec2(0.01))) : vec2(0.0);
	col *= 0.94 + 0.12 * hash12(cell + 2.7);
	float h = height_fn(uv, relief);
	// lattice grooves are a subtle relief (photos: light incised pattern), not dark cut-outs
	col = mix(col, mix(joint_col, col * 0.86, relief), (1.0 - h) * detail);
	// weathering streaks on vertical faces
	float st = fbm(vec2(uv.x * 2.2, uv.y * 0.25));
	col *= mix(1.0, 0.88, smoothstep(0.55, 0.9, st) * 0.7);
	// wet band near water line
	float wet = 1.0 - smoothstep(wet_line_y, wet_line_y + wet_band, v_wpos.y);
	wet = max(wet, clamp(global_rain_wetness, 0.0, 1.0) * 0.5);
	col *= COLOR.rgb;
	col *= mix(1.0, 0.66, wet);
	ALBEDO = col;
	ROUGHNESS = mix(roughness_base, 0.28, wet);
	SPECULAR = 0.5;
	float e = 0.005;
	float hc = height_fn(uv, relief);
	float hx = height_fn(uv + vec2(e, 0.0), relief);
	float hy = height_fn(uv + vec2(0.0, e), relief);
	vec2 g = vec2(hx - hc, hy - hc) * detail * (relief > 0.5 ? 1.4 : 0.8);
	NORMAL_MAP = normalize(vec3(-g.x, g.y, 1.0)) * 0.5 + 0.5;
	AO = mix(0.6, 1.0, h);
	AO_LIGHT_AFFECT = 0.5;
}
