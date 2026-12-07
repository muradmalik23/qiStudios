// Worn road paint (lane lines, stop bars, crosswalk bars) for the baked road
// network. UV = (s along stroke [m], lateral [m]) for line strokes, world xz for
// crosswalk / stop bars. UV2.y = edge fade (1 visible).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float global_rain_wetness;

uniform float draped_layer = 4.0;
uniform float depth_bias_per_layer : hint_range(0.0, 0.002) = 0.0003;
uniform float fade_start_m = 450.0;
uniform float fade_end_m = 600.0;
uniform vec3 paint_color : source_color = vec3(0.86, 0.87, 0.86);
uniform vec3 asphalt_under : source_color = vec3(0.22, 0.225, 0.23);
uniform float wear_amount : hint_range(0.0, 1.0) = 0.45;
// Retro-reflective glass beads: slight sheen.
uniform float bead_specular : hint_range(0.0, 1.0) = 0.65;

varying vec3 v_world;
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
	vec4 view = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	view.xyz *= (1.0 - clamp(draped_layer * depth_bias_per_layer, 0.0, 0.05));
	POSITION = PROJECTION_MATRIX * view;
	v_dist = length(view.xyz);
	v_fade = (1.0 - smoothstep(fade_start_m, fade_end_m, v_dist)) * clamp(UV2.y, 0.0, 1.0);
}

void fragment() {
	if (v_fade < 0.999 && v_fade <= bayer4(FRAGCOORD.xy)) {
		discard;
	}
	vec2 wp = v_world.xz;
	// Worn paint: blotchy loss, stronger in patches, with fine chipping up close.
	float big = noise2d(wp * 0.6);
	float fine = noise2d(wp * 14.0);
	float near = 1.0 - smoothstep(20.0, 60.0, v_dist);
	float loss = smoothstep(0.55, 0.95, big * 0.75 + mix(0.5, fine, near) * 0.35) * wear_amount;
	vec3 col = mix(paint_color, asphalt_under, loss * 0.8);
	col *= 0.95 + 0.1 * noise2d(wp * 3.0);
	float wet = clamp(global_rain_wetness, 0.0, 1.0);
	col *= 1.0 - wet * 0.18;
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.62, 0.85, loss), 0.3, wet);
	SPECULAR = mix(0.5, bead_specular, 1.0 - loss);
}
