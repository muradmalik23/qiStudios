shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 beam_color : source_color = vec4(1.0, 0.14, 0.22, 0.42);
uniform float beam_energy : hint_range(0.5, 12.0) = 3.2;
uniform float edge_softness : hint_range(1.0, 6.0) = 2.6;
uniform float near_camera_fade : hint_range(0.5, 8.0) = 2.5;
uniform float soft_depth_fade : hint_range(0.2, 5.0) = 1.6;

varying vec3 v_world_pos;
varying float v_axial_t; // UV.y = 0 at apex, 1 at far cone base

float hash12_b(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise2_b(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash12_b(i), hash12_b(i + vec2(1.0, 0.0)), f.x),
		mix(hash12_b(i + vec2(0.0, 1.0)), hash12_b(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

float noise2_periodic_x(vec2 p, float period_x) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float ix0 = mod(i.x, period_x);
	float ix1 = mod(i.x + 1.0, period_x);
	return mix(
		mix(hash12_b(vec2(ix0, i.y)), hash12_b(vec2(ix1, i.y)), f.x),
		mix(hash12_b(vec2(ix0, i.y + 1.0)), hash12_b(vec2(ix1, i.y + 1.0)), f.x),
		f.y
	);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_axial_t = clamp(UV.y, 0.0, 1.0);
}

void fragment() {
	float n_len = length(NORMAL);
	vec3 n_dir = n_len > 1e-5 ? NORMAL / n_len : vec3(0.0, 0.0, 1.0);
	float v_len = length(VIEW);
	vec3 v_dir = v_len > 1e-5 ? VIEW / v_len : vec3(0.0, 0.0, 1.0);

	// Grazing silhouette attenuation
	float ndotv = clamp(abs(dot(n_dir, v_dir)), 0.0, 1.0);
	float safe_edge_soft = max(edge_softness, 0.001);
	float edge = ndotv > 1e-5 ? pow(ndotv, safe_edge_soft) : 0.0;

	// Axial distance falloff from apex (UV.y = 0) to base (UV.y = 1)
	float axial_t = clamp(v_axial_t, 0.0, 1.0);
	float inv_axial = clamp(1.0 - axial_t, 0.0, 1.0);
	float axial = (inv_axial > 1e-5 ? pow(inv_axial, 1.75) : 0.0) * smoothstep(0.0, 0.06, axial_t);

	// Near-camera smooth fade (UB-safe for any near_camera_fade)
	float frag_depth = max(-VERTEX.z, 0.0);
	float cam_fade = 1.0;
	if (near_camera_fade > 0.001) {
		float fade_start = min(0.35, near_camera_fade * 0.5);
		cam_fade = smoothstep(fade_start, max(near_camera_fade, fade_start + 0.001), frag_depth);
	}

	// Soft occlusion against campus buildings & streets (Godot 4.6 Vulkan Reverse-Z)
	float depth_fade = 1.0;
	if (soft_depth_fade > 0.001) {
		float raw_depth = texture(depth_texture, SCREEN_UV).r;
		if (raw_depth > 1e-5) {
			vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, raw_depth);
			vec4 view_scene = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
			if (abs(view_scene.w) > 1e-6) {
				view_scene.xyz /= view_scene.w;
				float scene_depth = -view_scene.z;
				depth_fade = clamp((scene_depth - frag_depth) / max(soft_depth_fade, 0.001), 0.0, 1.0);
			}
		}
	}

	// Seamless azimuthally periodic scrolling volumetric dust shafts & falling rain streaks
	float shaft = 0.65 + 0.35 * noise2_periodic_x(vec2(UV.x * 18.0, axial_t * 6.0 - TIME * 0.85), 18.0);
	float rain_streak = 0.80 + 0.20 * noise2_b(vec2((v_world_pos.x + v_world_pos.z) * 5.0, v_world_pos.y * 1.4 + TIME * 6.5));

	float safe_alpha = clamp(beam_color.a, 0.0, 1.0);
	float safe_energy = max(beam_energy, 0.0);
	vec3 safe_rgb = max(beam_color.rgb, vec3(0.0));

	float intensity = clamp(edge * axial * cam_fade * depth_fade * shaft * rain_streak * safe_alpha, 0.0, 1.0);

	// Godot 4.6 Forward+ blend_add uses (SRC_ALPHA, ONE) => dst += ALBEDO * ALPHA
	ALBEDO = safe_rgb * safe_energy;
	ALPHA = intensity;
}
