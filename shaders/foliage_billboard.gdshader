shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx, world_vertex_coords;

// BOILER DOWN â€” far tree impostor (MAP walkways & greenspace worker). One quad per tree, rotated about Y to face
// the main camera; canopy silhouette + fake spherical normal are procedural so lighting matches the 3D LODs.
// Mesh quad: VERTEX.x in [-0.5, 0.5], VERTEX.y in [0, 1], UV = (x+0.5, y).
// INSTANCE_CUSTOM = (hue shift, brightness, seed, kind/4). kind 0 oak, 1 maple, 2 honey locust, 3 conifer.

global uniform float global_rain_wetness;

uniform float lod_in_start = 380.0;
uniform float lod_in_end = 440.0;
uniform float lod_out_start = 1700.0;
uniform float lod_out_end = 1900.0;
// per kind: crown width (m), total height (m), crown bottom (fraction of height), crown centre (fraction)
uniform vec4 kind_dims[4];
uniform vec3 kind_col[4] : source_color;
uniform vec3 bark_col : source_color = vec3(0.26, 0.21, 0.17);

varying float v_fade_in;
varying float v_fade_out;
varying vec4 v_inst;
varying vec3 v_right;
varying vec3 v_up;
varying vec3 v_fwd;
varying flat int v_kind;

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

float bayer4(vec2 frag) {
	ivec2 q = ivec2(mod(frag, 4.0));
	int idx = q.x + q.y * 4;
	float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

void vertex() {
	// world_vertex_coords: MODEL_MATRIX (instance) is already applied to VERTEX; rebuild from the instance origin
	vec3 origin = MODEL_MATRIX[3].xyz;
	float sc = length(MODEL_MATRIX[0].xyz);
	vec3 cam = MAIN_CAM_INV_VIEW_MATRIX[3].xyz;
	float d = distance(origin, cam);
	v_fade_in = smoothstep(lod_in_start, lod_in_end, d);
	v_fade_out = 1.0 - smoothstep(lod_out_start, lod_out_end, d);
	v_inst = INSTANCE_CUSTOM;
	v_kind = clamp(int(INSTANCE_CUSTOM.a * 4.0 + 0.5), 0, 3);
	vec4 kd = kind_dims[v_kind];
	vec2 to_cam = cam.xz - origin.xz;
	vec2 f2 = length(to_cam) > 1e-3 ? normalize(to_cam) : vec2(0.0, 1.0);
	vec3 fwd = vec3(f2.x, 0.0, f2.y);
	vec3 right = vec3(fwd.z, 0.0, -fwd.x);
	// far range (aerials): grow the impostor slightly with distance so canopies stay >= ~2 px and do not alias away
	float boost = clamp(d / 1800.0, 1.0, 1.45);
	float lx = UV.x - 0.5;
	float ly = UV.y;
	if (v_fade_in <= 0.0 || v_fade_out <= 0.0) {
		VERTEX = origin;
	} else {
		VERTEX = origin + right * lx * kd.x * sc * boost + vec3(0.0, 1.0, 0.0) * ly * kd.y * sc * boost;
	}
	NORMAL = fwd;
	v_right = (VIEW_MATRIX * vec4(right, 0.0)).xyz;
	v_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	v_fwd = (VIEW_MATRIX * vec4(fwd, 0.0)).xyz;
}

void fragment() {
	float th = bayer4(FRAGCOORD.xy);
	if (v_fade_out <= th || th < 1.0 - v_fade_in) {
		discard;
	}
	vec4 kd = kind_dims[v_kind];
	vec2 uv = vec2(UV.x - 0.5, UV.y);
	float seed = v_inst.b * 37.0;
	vec3 col;
	vec3 nrm;
	bool canopy = false;
	if (v_kind == 3) {
		// conifer: tiered cone
		float y = (uv.y - kd.z) / (1.0 - kd.z);
		float tier = fract(y * 5.0);
		float half_w = 0.5 * (1.0 - y) * (0.8 + 0.25 * (1.0 - tier));
		half_w *= 0.9 + 0.2 * vnoise(vec2(uv.y * 30.0, seed));
		if (y >= 0.0 && y <= 1.0 && abs(uv.x) < half_w) {
			canopy = true;
			float r = abs(uv.x) / max(half_w, 1e-3);
			nrm = normalize(v_right * sign(uv.x) * r * 0.8 + v_up * 0.35 + v_fwd * sqrt(max(1.0 - r * r, 0.05)));
		}
	} else {
		vec2 c = vec2(0.0, kd.w);
		vec2 rad = vec2(0.5, (1.0 - kd.z) * 0.5);
		vec2 p = (uv - c) / rad;
		float ang = atan(p.y, p.x);
		float edge = 1.0 - 0.18 * vnoise(vec2(ang * 2.2 + seed, seed)) - 0.12 * vnoise(vec2(ang * 7.0, seed + 3.0));
		if (v_kind == 2) {
			edge -= 0.12 * step(0.62, vnoise(uv * 14.0 + seed)); // airy honey-locust crown
		}
		float r = length(p);
		if (r < edge) {
			canopy = true;
			vec2 q = p / edge;
			float z = sqrt(max(1.0 - dot(q, q), 0.04));
			nrm = normalize(v_right * q.x + v_up * q.y + v_fwd * z);
		}
	}
	if (canopy) {
		col = kind_col[v_kind];
		col *= mix(vec3(0.92, 1.0, 1.08), vec3(1.10, 1.02, 0.80), v_inst.r) * (0.84 + 0.32 * v_inst.g);
		col *= 0.7 + 0.45 * vnoise(uv * vec2(9.0, 12.0) + seed);
		BACKLIGHT = col * 0.5;
	} else {
		float trunk_top = kd.z + 0.04;
		if (abs(uv.x) < 0.035 && uv.y < trunk_top) {
			col = bark_col;
			nrm = normalize(v_fwd + v_right * (uv.x / 0.035) * 0.6);
		} else {
			discard;
		}
	}
	float wet = clamp(global_rain_wetness, 0.0, 1.0);
	ALBEDO = col * (1.0 - 0.25 * wet);
	NORMAL = nrm;
	ROUGHNESS = 0.8;
	SPECULAR = 0.25;
}
