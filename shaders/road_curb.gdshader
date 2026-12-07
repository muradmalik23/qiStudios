// Concrete curbs / bridge parapets for the baked road network.
// Real geometry (not draped), so no depth bias; distance dither fade only.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float global_rain_wetness;

uniform vec3 concrete_color : source_color = vec3(0.62, 0.61, 0.58);
uniform float fade_start_m = 300.0;
uniform float fade_end_m = 400.0;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.5;

varying vec3 v_world;
varying vec3 v_wnormal;
varying float v_fade;
varying float v_dist;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

float bayer4(vec2 frag) {
	ivec2 p = ivec2(mod(frag, 4.0));
	int idx = p.x + p.y * 4;
	float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	v_dist = length((MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz);
	v_fade = (1.0 - smoothstep(fade_start_m, fade_end_m, v_dist)) * clamp(UV2.y, 0.0, 1.0);
}

void fragment() {
	if (v_fade < 0.999 && v_fade <= bayer4(FRAGCOORD.xy)) {
		discard;
	}
	// UV.x runs along the curb in metres: expansion joints every 3 m.
	float joint = 1.0 - smoothstep(0.0, 0.02, abs(fract(UV.x / 3.0 + 0.5) - 0.5) * 3.0);
	float n = noise2d(v_world.xz * 2.5 + v_world.y) * 0.6 + noise2d(v_world.xz * 11.0) * 0.4;
	vec3 col = concrete_color * (0.88 + 0.2 * n);
	// Road grime on vertical faces near the gutter.
	float face = 1.0 - abs(v_wnormal.y);
	col *= 1.0 - face * grime_amount * 0.25 * (0.6 + 0.4 * noise2d(v_world.xz * 0.8));
	col *= 1.0 - joint * 0.35;
	float wet = clamp(global_rain_wetness, 0.0, 1.0);
	col *= 1.0 - wet * 0.35;
	ALBEDO = col;
	ROUGHNESS = mix(0.9, 0.45, wet);
}
