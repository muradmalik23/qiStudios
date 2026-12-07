// Road asphalt for the baked road network (procgen/roads/RoadNetworkBuilder.gd).
// Vertex layout from tools/map/bake_roads.py:
//   UV  = chain pieces: (s along chain [m], lateral offset from centreline [m, + = right])
//         junction / fill pieces: world (x, z)
//   UV2 = (half width [m] of the chain at that point, 0 for junction/fill;  edge fade 0..1)
// Draped-surface layering: physical lift baked + view-distance depth bias (layer 3).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float global_rain_wetness;

uniform float draped_layer = 3.0;
uniform float depth_bias_per_layer : hint_range(0.0, 0.002) = 0.0003;
uniform float fade_start_m = 1000.0;
uniform float fade_end_m = 1200.0;

uniform vec3 asphalt_base : source_color = vec3(0.235, 0.238, 0.245);
uniform vec3 asphalt_fresh : source_color = vec3(0.115, 0.118, 0.125);
uniform vec3 aggregate_tint : source_color = vec3(0.62, 0.60, 0.57);
uniform float patch_amount : hint_range(0.0, 1.0) = 0.55;
uniform float wear_amount : hint_range(0.0, 1.0) = 0.6;
uniform float lane_width_m = 3.4;
uniform float puddle_coverage : hint_range(0.0, 1.0) = 0.5;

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

float fbm(vec2 p) {
	float a = 0.5;
	float s = 0.0;
	for (int i = 0; i < 4; i++) {
		s += a * noise2d(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return s;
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
	// Large-scale tone variation + rectangular patch repairs (world space so
	// chain/junction pieces share the same field without seams).
	float tone = fbm(wp * 0.035);
	vec3 col = mix(asphalt_base, asphalt_base * 1.12, tone);
	// Patch repairs: lane-aligned (chain UV: x along, y across), only on chain
	// ribbons, rare, slightly irregular edges, subtle tone shift.
	float patch_mask = 0.0;
	if (UV2.x > 0.5) {
		float lane = floor(UV.y / 3.4);
		float seg = floor(UV.x / 13.0 + hash12(vec2(lane, 1.3)) * 3.0);
		float has_patch = step(1.0 - patch_amount * 0.12, hash12(vec2(seg, lane) + 3.7));
		float fu = fract(UV.x / 13.0 + hash12(vec2(lane, 1.3)) * 3.0);
		float fv = fract(UV.y / 3.4);
		float edge_n = (fbm(wp * 0.9) - 0.5) * 0.08;
		float len = 0.35 + 0.5 * hash12(vec2(seg, lane) + 9.1);
		float inner = step(0.08 + edge_n, fu) * step(fu, 0.08 + len + edge_n)
			* step(0.12 + edge_n, fv) * step(fv, 0.88 - edge_n);
		patch_mask = has_patch * inner;
	}
	col = mix(col, asphalt_fresh, patch_mask * 0.45);
	// Wheel-track wear on chain pieces: polished lighter bands at ~0.9 m either
	// side of each lane centre.
	float halfw = UV2.x;
	float wear = 0.0;
	if (halfw > 0.5) {
		float lat = abs(UV.y);
		float lane_pos = mod(lat, lane_width_m) / lane_width_m; // 0..1 across a lane
		float t1 = exp(-pow((lane_pos - 0.24) / 0.07, 2.0));
		float t2 = exp(-pow((lane_pos - 0.76) / 0.07, 2.0));
		wear = (t1 + t2) * wear_amount * (0.7 + 0.3 * noise2d(vec2(UV.x * 0.2, lat)));
		// Darker oil drip line in the lane centre.
		float oil = exp(-pow((lane_pos - 0.5) / 0.08, 2.0)) * 0.12;
		col *= 1.0 - oil * (1.0 - patch_mask);
		// Edges slightly lighter/dustier near the curb.
		float edge = smoothstep(halfw - 0.9, halfw, lat);
		col = mix(col, col * 1.18 + vec3(0.02), edge * 0.6);
	}
	col = mix(col, col * 1.22, wear * (1.0 - patch_mask));
	// Exposed aggregate speckle: subtle, and faded out (by distance and by
	// screen-space grain size) before the 2 cm grains go sub-pixel and shimmer.
	vec2 gfw = fwidth(wp * 55.0);
	float speck_fade = (1.0 - smoothstep(6.0, 20.0, v_dist)) * (1.0 - smoothstep(0.25, 0.7, max(gfw.x, gfw.y)));
	float speck = step(0.92, hash12(floor(wp * 55.0)));
	col = mix(col, aggregate_tint * (0.55 + 0.45 * tone), speck * 0.16 * speck_fade);
	float micro = noise2d(wp * 9.0);
	col *= 0.95 + 0.10 * mix(0.5, micro, 1.0 - smoothstep(15.0, 50.0, v_dist));
	// Cracks: sparse, thin, low-contrast sealant lines. Width is held at ~1 cm-ish in
	// noise space but never thinner than ~0.7 px (fwidth), and the whole layer fades
	// out with distance and when the line would go sub-pixel, so it never reads as a
	// dense dark tiled squiggle.
	float crack_n = abs(fbm(wp * 0.32 + vec2(31.0, 7.0)) - 0.5);
	float cfw = max(fwidth(crack_n), 1e-5);
	float cw = 0.0035;
	float crack = 1.0 - smoothstep(cw, cw + cfw * 1.2, crack_n);
	// sparse patches only (~20 % of the area), soft-edged so lines taper out
	float crack_gate = smoothstep(0.66, 0.74, noise2d(wp * 0.05 + vec2(11.0, 3.0)));
	float crack_fade = (1.0 - smoothstep(12.0, 45.0, v_dist)) * (1.0 - smoothstep(0.004, 0.012, cfw));
	col = mix(col, col * 0.78, crack * crack_gate * crack_fade * 0.55);

	// Wetness: darker albedo, low roughness; puddles in low-frequency hollows
	// and in wheel ruts become mirror-like.
	float wet = clamp(global_rain_wetness, 0.0, 1.0);
	float hollow = fbm(wp * 0.11 + vec2(4.0, 2.0)) + wear * 0.15;
	float puddle = smoothstep(1.0 - puddle_coverage * 0.6, 1.0 - puddle_coverage * 0.6 + 0.08, hollow) * smoothstep(0.35, 0.9, wet);
	float rough = mix(0.88, 0.80, wear) - patch_mask * 0.04;
	rough = mix(rough, 0.32, wet);
	rough = mix(rough, 0.04, puddle);
	col *= 1.0 - wet * 0.45;
	col = mix(col, col * 0.6, puddle);
	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = mix(0.45, 0.6, wet);
	METALLIC = 0.0;
}
