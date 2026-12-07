shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

// BOILER DOWN — ponds, the Wabash River and small fountain pools (MAP walkways & greenspace worker).
// Flat surfaces at the water level baked in data/purdue/paths/water_*.bin. CUSTOM0.g = 1 for the river (flowing).
// Depth-based tint / opacity against the carved terrain bed (TerrainData), wind ripples, rain rings.

global uniform float global_rain_wetness;

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 shallow_color : source_color = vec3(0.30, 0.36, 0.30);
uniform vec3 deep_color : source_color = vec3(0.06, 0.11, 0.10);
uniform vec3 river_color : source_color = vec3(0.33, 0.31, 0.22); // silty Wabash
uniform float clarity = 1.6;           // metres to reach deep colour
uniform vec2 flow_dir = vec2(0.35, 0.94); // Wabash flows roughly SSW in the world frame (+z south)
uniform float ripple_strength = 0.35;
uniform float fade_end_m = 2400.0;
// map-edge fade: water is baked over the whole near-terrain grid in 160 m chunks (x -3200..1920, z -2400..2560,
// data/purdue/paths), where the bed is carved, so it would end in a hard line there. Fade over a wide (~380 m)
// band from the inner rect (alpha 1) to just inside the bake edge (outer rect, alpha 0), broken up by noise so
// the fade front never reads as a straight line. xz min, xz max (world metres).
uniform vec4 edge_inner = vec4(-2800.0, -2000.0, 1520.0, 2165.0);
uniform vec4 edge_outer = vec4(-3180.0, -2380.0, 1900.0, 2545.0);

varying vec3 v_world;
varying float v_river;
varying float v_small;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x), mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}

float waves(vec2 p, float t, float river) {
	vec2 fl = river > 0.5 ? flow_dir * t * 0.9 : vec2(t * 0.11, t * 0.07);
	float h = vnoise(p * 0.45 - fl * 0.45) * 0.55;
	h += vnoise(p * 1.3 + vec2(-t * 0.21, t * 0.17) - fl * 1.1) * 0.3;
	h += vnoise(p * 3.7 + vec2(t * 0.43, -t * 0.31)) * 0.15;
	return h;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_river = CUSTOM0.g;
	v_small = CUSTOM0.b;
}

void fragment() {
	vec2 p = v_world.xz;
	float t = TIME;
	float e = 0.15;
	float h0 = waves(p, t, v_river);
	float hx = waves(p + vec2(e, 0.0), t, v_river);
	float hz = waves(p + vec2(0.0, e), t, v_river);
	vec3 nw = normalize(vec3(-(hx - h0) / e * ripple_strength, 1.0, -(hz - h0) / e * ripple_strength));
	// rain rings
	float wet = clamp(global_rain_wetness, 0.0, 1.0);
	if (wet > 0.01) {
		vec2 cell = floor(p * 1.5);
		vec2 f = fract(p * 1.5) - 0.5;
		float rnd = hash12(cell);
		float ph = fract(t * 0.9 + rnd);
		float ring = sin((length(f - (vec2(hash12(cell + 3.1), hash12(cell + 7.7)) - 0.5) * 0.5) - ph * 0.5) * 40.0);
		float amp = (1.0 - ph) * step(rnd, wet) * 0.25;
		nw = normalize(nw + vec3(ring * amp, 0.0, ring * amp * 0.7));
	}
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);

	float zd = texture(depth_tex, SCREEN_UV).r;
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, zd, 1.0);
	vec4 vp = INV_PROJECTION_MATRIX * ndc;
	vp.xyz /= vp.w;
	float thick = max(VERTEX.z - vp.z, 0.0);
	// small landscaped pools (CUSTOM0.b): clear teal-green, you see the stony bed
	float k = clamp(thick / (v_small > 0.5 ? 3.0 : clarity), 0.0, 1.0);
	vec3 deep = v_river > 0.5 ? river_color * 0.55 : (v_small > 0.5 ? vec3(0.10, 0.19, 0.17) : deep_color);
	vec3 shallow = v_river > 0.5 ? river_color : (v_small > 0.5 ? vec3(0.32, 0.42, 0.36) : shallow_color);
	ALBEDO = mix(shallow, deep, k);
	float dist = length(VERTEX);
	ALPHA = clamp(0.45 + thick * 0.9, 0.0, 0.94) * (1.0 - smoothstep(fade_end_m * 0.85, fade_end_m, dist));
	vec2 t_lo = (edge_inner.xy - v_world.xz) / max(edge_inner.xy - edge_outer.xy, vec2(1.0));
	vec2 t_hi = (v_world.xz - edge_inner.zw) / max(edge_outer.zw - edge_inner.zw, vec2(1.0));
	float t_edge = max(max(t_lo.x, t_lo.y), max(t_hi.x, t_hi.y));
	t_edge = clamp(t_edge + (vnoise(v_world.xz * 0.012) - 0.5) * 0.35 * clamp(t_edge * 4.0, 0.0, 1.0) * clamp((1.0 - t_edge) * 4.0, 0.0, 1.0), 0.0, 1.0);
	ALPHA *= 1.0 - smoothstep(0.0, 1.0, t_edge);
	// soft shoreline
	ALPHA *= smoothstep(0.0, 0.12, thick);
	ROUGHNESS = mix(0.06, 0.03, wet);
	METALLIC = 0.0;
	SPECULAR = 0.55;
}
