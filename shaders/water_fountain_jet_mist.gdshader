shader_type spatial;
// Additive misty water column / aerated veil (landmarks-a). Same UV convention as water_fountain_jet:
// u around the stream, v along it (0 = nozzle, 1 = end). Additive so it never reads as an opaque tube;
// lit by the scene plus a faint uplight emission so it glows at night.
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, shadows_disabled;

uniform vec3 mist_col : source_color = vec3(0.78, 0.86, 0.92);
uniform float intensity = 0.35;
uniform float speed = 1.6;
uniform float streak_freq = 11.0;
uniform float fade_in = 0.05;
uniform float fade_out = 0.2;
uniform float edge_soft = 1.6;      // higher = thinner-looking silhouette edges
uniform vec3 uplight_col : source_color = vec3(0.70, 0.85, 1.0);
uniform float uplight_strength = 0.35;
uniform float uplight_falloff = 1.2;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise_wrap(vec2 p, float period) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 i1 = i + vec2(1.0, 0.0);
	i.x = mod(i.x, period);
	i1.x = mod(i1.x, period);
	return mix(mix(hash12(i), hash12(i1), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i1 + vec2(0.0, 1.0)), u.x), u.y);
}

void fragment() {
	float v = UV.y;
	float t = TIME * speed;
	float n1 = vnoise_wrap(vec2(UV.x * streak_freq, v * 10.0 - t * 4.0), streak_freq);
	float n2 = vnoise_wrap(vec2(UV.x * streak_freq * 2.0, v * 25.0 - t * 7.0) + 7.3, streak_freq * 2.0);
	float streak = clamp(n1 * 0.6 + n2 * 0.55, 0.0, 1.0);
	float facing = abs(dot(NORMAL, VIEW));
	float body = pow(facing, edge_soft);
	float ends = smoothstep(0.0, fade_in, v) * (1.0 - smoothstep(1.0 - fade_out, 1.0, v));
	float k = (0.25 + 0.95 * streak) * body * ends;
	vec3 light_term = mist_col * intensity + uplight_col * uplight_strength * exp(-v * uplight_falloff);
	ALBEDO = light_term * k;
}
