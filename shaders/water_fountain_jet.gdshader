shader_type spatial;
// Fountain water jets / spray sheets (landmarks-a). Meshes supply UV: u around (or across) the stream, v along
// the stream (0 = nozzle, 1 = end). Scrolling aerated streaks, soft view-dependent edges, end fades,
// lit by the scene plus an uplight emission term so jets glow at night.
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_schlick_ggx, shadows_disabled;

uniform vec3 water_col : source_color = vec3(0.86, 0.93, 0.97);
uniform float opacity = 0.75;
uniform float speed = 1.6;
uniform float streak_freq = 9.0;
uniform float along_freq = 3.0;
uniform float fade_start = 0.0;
uniform float fade_in = 0.06;
uniform float fade_out = 0.25;
uniform float core = 0.55;          // density bias in the middle of the stream
uniform vec3 uplight_col : source_color = vec3(0.80, 0.90, 1.0);
uniform float uplight_strength = 0.6;
uniform float uplight_falloff = 1.4; // emission decreases along v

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
	vec2 q = vec2(UV.x * streak_freq, v * along_freq * 4.0 - t * 4.0);
	float n1 = vnoise_wrap(q, streak_freq);
	float n2 = vnoise_wrap(vec2(UV.x * streak_freq * 2.0, v * along_freq * 9.0 - t * 7.0) + 13.1, streak_freq * 2.0);
	float streak = clamp(n1 * 0.65 + n2 * 0.5, 0.0, 1.0);
	float facing = abs(dot(NORMAL, VIEW));
	float body = mix(1.0, pow(facing, 0.6), core);
	float ends = smoothstep(fade_start, fade_start + fade_in, v) * (1.0 - smoothstep(1.0 - fade_out, 1.0, v));
	float a = clamp((0.35 + 0.85 * streak) * body * ends * opacity, 0.0, 1.0);
	ALBEDO = water_col * (0.85 + 0.25 * streak);
	ROUGHNESS = 0.25;
	SPECULAR = 0.6;
	BACKLIGHT = vec3(0.45);
	EMISSION = uplight_col * uplight_strength * exp(-v * uplight_falloff) * (0.5 + 0.5 * streak);
	ALPHA = a;
}
