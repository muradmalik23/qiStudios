// Shared draped-surface shader (PLAN §4).
// Any flat ground overlay (roads, walkways, plazas, parking, decals) that is
// draped on the terrain uses this (or copies its vertex()) so that layering is
// done with a small physical lift (baked into Y) PLUS a clip-space depth bias
// that grows with view distance. The bias pulls the vertex towards the camera
// along the view ray by a fraction of its distance, so it never shifts on
// screen (no swimming) and wins the depth test against the terrain even where
// the terrain uses coarser LOD grids than the 2 m grid the overlay was baked on.
//
// Layer convention (higher draws on top):
//   0 terrain | 1 grass/landuse decals | 2 walkways/plazas | 3 asphalt
//   4 markings/crosswalks | 5 small decals (manholes, stains)
//
// Fades (opaque + ordered dither only, never alpha blending):
//   * camera distance: fully visible until fade_start_m, gone at fade_end_m
//   * UV2.y: authoring fade 0..1 (1 = visible) e.g. map edge fade-out
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float global_rain_wetness;

uniform float draped_layer : hint_range(0.0, 8.0) = 2.0;
// Fraction of view distance per layer. 3.0e-4 * layer 3 -> 0.9 m at 1 km.
uniform float depth_bias_per_layer : hint_range(0.0, 0.002) = 0.0003;
uniform float fade_start_m = 900.0;
uniform float fade_end_m = 1200.0;
uniform bool use_uv2_fade = true;

uniform vec3 albedo_color : source_color = vec3(0.55, 0.55, 0.53);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable, hint_default_white;
uniform bool use_albedo_tex = false;
uniform float uv_scale = 0.25; // texture repeats per metre of UV
uniform float roughness_base : hint_range(0.0, 1.0) = 0.85;
uniform float noise_strength : hint_range(0.0, 1.0) = 0.12;
uniform float wet_darkening : hint_range(0.0, 1.0) = 0.35;

varying vec3 v_world;
varying float v_fade;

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
	float k = clamp(draped_layer * depth_bias_per_layer, 0.0, 0.05);
	view.xyz *= (1.0 - k);
	POSITION = PROJECTION_MATRIX * view;
	float d = length(view.xyz);
	float cam_fade = 1.0 - smoothstep(fade_start_m, fade_end_m, d);
	v_fade = cam_fade * (use_uv2_fade ? clamp(UV2.y, 0.0, 1.0) : 1.0);
}

void fragment() {
	if (v_fade < 0.999 && v_fade <= bayer4(FRAGCOORD.xy)) {
		discard;
	}
	vec3 col = albedo_color;
	if (use_albedo_tex) {
		col *= texture(albedo_tex, UV * uv_scale).rgb;
	}
	float n = noise2d(v_world.xz * 0.7) * 0.6 + noise2d(v_world.xz * 3.1) * 0.4;
	col *= 1.0 + (n - 0.5) * 2.0 * noise_strength;
	float wet = clamp(global_rain_wetness, 0.0, 1.0);
	ALBEDO = col * (1.0 - wet * wet_darkening);
	ROUGHNESS = mix(roughness_base, 0.25, wet);
	SPECULAR = 0.5;
}
