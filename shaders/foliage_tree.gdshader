shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// BOILER DOWN — procedural campus trees, near / mid LOD (MAP walkways & greenspace worker).
// Mesh (procgen/terrain/GreenspaceBuilder.gd): COLOR.rgb = baked bark / leaf colour incl. AO, COLOR.a = wind sway
// weight (0 at the trunk base .. 1 at the canopy tips), UV2.x = 1 on canopy (leaf) geometry.
// INSTANCE_CUSTOM = (hue shift 0..1, brightness 0..1, seed 0..1, kind/4).
// LOD selection is per INSTANCE, by distance from the MAIN camera to the tree origin, with a complementary ordered
// dither across [lod_in_start, lod_in_end] / [lod_out_start, lod_out_end] so LODs cross-fade without popping and
// without alpha blending. Instances that are fully out of their band collapse to a point in vertex().

global uniform float global_rain_wetness;

uniform float lod_in_start = -2.0;
uniform float lod_in_end = -1.0;
uniform float lod_out_start = 110.0;
uniform float lod_out_end = 135.0;
uniform float wind_strength = 1.0;
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float leaf_breakup : hint_range(0.0, 1.0) = 1.0; // ragged leafy silhouette (near LOD)
uniform float clump_scale = 1.6;

varying vec3 v_obj;
varying float v_canopy;
varying float v_fade_in;
varying float v_fade_out;
varying vec4 v_inst;

float hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise3(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = mix(hash13(i), hash13(i + vec3(1, 0, 0)), f.x);
	float b = mix(hash13(i + vec3(0, 1, 0)), hash13(i + vec3(1, 1, 0)), f.x);
	float c = mix(hash13(i + vec3(0, 0, 1)), hash13(i + vec3(1, 0, 1)), f.x);
	float d = mix(hash13(i + vec3(0, 1, 1)), hash13(i + vec3(1, 1, 1)), f.x);
	return mix(mix(a, b, f.y), mix(c, d, f.y), f.z);
}

float bayer4(vec2 frag) {
	ivec2 q = ivec2(mod(frag, 4.0));
	int idx = q.x + q.y * 4;
	float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

void vertex() {
	vec3 origin = MODEL_MATRIX[3].xyz;
	vec3 cam = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	float d = distance(origin, cam);
	v_fade_in = smoothstep(lod_in_start, lod_in_end, d);
	v_fade_out = 1.0 - smoothstep(lod_out_start, lod_out_end, d);
	v_inst = INSTANCE_CUSTOM;
	v_obj = VERTEX;
	v_canopy = UV2.x;
	if (v_fade_in <= 0.0 || v_fade_out <= 0.0) {
		VERTEX = vec3(0.0);
	} else {
		float w = COLOR.a;
		float ph = dot(origin.xz, vec2(0.131, 0.173)) + v_inst.b * 6.283;
		float t = TIME;
		float gust = 0.55 + 0.45 * sin(t * 0.31 + ph * 0.21);
		float s = sin(t * 1.05 + ph) * 0.6 + sin(t * 2.31 + ph * 1.7) * 0.25;
		vec3 sway_w = vec3(wind_dir.x, 0.0, wind_dir.y) * s * gust * wind_strength * 0.22 * w * w;
		// leaf flutter on canopy vertices
		float fl = sin(t * 6.3 + dot(VERTEX, vec3(3.1, 2.3, 1.7)) + ph) * 0.04 * v_canopy * wind_strength;
		sway_w += vec3(fl, fl * 0.6, -fl * 0.7);
		mat3 m3 = mat3(MODEL_MATRIX);
		float s2 = max(dot(m3[0], m3[0]), 1e-4);
		VERTEX += (transpose(m3) * sway_w) / s2;
	}
}

void fragment() {
	float th = bayer4(FRAGCOORD.xy);
	if (v_fade_out <= th || th < 1.0 - v_fade_in) {
		discard;
	}
	vec3 col = COLOR.rgb;
	// per-instance variation: hue towards yellow-green / blue-green and brightness
	vec3 hue = mix(vec3(0.92, 1.0, 1.08), vec3(1.10, 1.02, 0.80), v_inst.r);
	float rough = 0.85;
	vec3 n = NORMAL;
	if (!FRONT_FACING) {
		n = -n;
	}
	if (v_canopy > 0.5) {
		col *= hue * (0.84 + 0.32 * v_inst.g);
		float c1 = vnoise3(v_obj * clump_scale + v_inst.b * 17.0);
		float c2 = vnoise3(v_obj * clump_scale * 3.7 + 5.0);
		col *= 0.66 + 0.46 * c1 + 0.16 * (c2 - 0.5);
		// ragged leafy silhouette: holes only where the surface turns away from the viewer
		if (leaf_breakup > 0.0) {
			float rim = 1.0 - abs(dot(normalize(n), VIEW));
			float leaf = vnoise3(v_obj * 3.4 + v_inst.b * 9.0) * 0.7 + c2 * 0.3;
			float lb = leaf_breakup * step(v_inst.a, 0.7); // conifers (kind 3): solid sprays, no holes
			if (rim > 0.42 && leaf < (rim - 0.42) * 1.9 * lb) {
				discard;
			}
		}
		// canopy underside sits in its own shade (sky ambient made it read pale / glassy from below)
		float wy = (INV_VIEW_MATRIX * vec4(n, 0.0)).y;
		col *= mix(0.5, 1.0, smoothstep(-0.7, 0.25, wy));
		BACKLIGHT = col * 0.55;
		rough = 0.72;
	} else {
		float b = vnoise3(v_obj * vec3(9.0, 1.4, 9.0));
		col *= 0.8 + 0.35 * b;
	}
	float wet = clamp(global_rain_wetness, 0.0, 1.0);
	col *= 1.0 - 0.25 * wet;
	ALBEDO = col;
	NORMAL = n;
	ROUGHNESS = mix(rough, 0.35, wet);
	SPECULAR = v_canopy > 0.5 ? 0.12 : 0.3;
}
