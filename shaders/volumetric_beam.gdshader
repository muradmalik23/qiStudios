shader_type spatial;
render_mode blend_add, depth_draw_never, cull_back, unshaded;

uniform sampler2D depth_texture : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 beam_color : source_color = vec4(0.96, 0.24, 0.26, 0.22);
uniform float beam_energy : hint_range(0.5, 12.0) = 1.85;
uniform float edge_softness : hint_range(1.0, 6.0) = 3.0;
uniform float near_camera_fade : hint_range(0.5, 8.0) = 2.5;
uniform float soft_depth_fade : hint_range(0.2, 5.0) = 1.6;

varying vec3 v_world_pos;
varying float v_axial_t; // UV.y = 0 at apex, 1 at far cone base

float hash13_b(vec3 p) {
	vec3 p3 = fract(p * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise3_b(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);

	float n000 = hash13_b(i + vec3(0.0, 0.0, 0.0));
	float n100 = hash13_b(i + vec3(1.0, 0.0, 0.0));
	float n010 = hash13_b(i + vec3(0.0, 1.0, 0.0));
	float n110 = hash13_b(i + vec3(1.0, 1.0, 0.0));
	float n001 = hash13_b(i + vec3(0.0, 0.0, 1.0));
	float n101 = hash13_b(i + vec3(1.0, 0.0, 1.0));
	float n011 = hash13_b(i + vec3(0.0, 1.0, 1.0));
	float n111 = hash13_b(i + vec3(1.0, 1.0, 1.0));

	float nx00 = mix(n000, n100, f.x);
	float nx10 = mix(n010, n110, f.x);
	float nx01 = mix(n001, n101, f.x);
	float nx11 = mix(n011, n111, f.x);

	float nxy0 = mix(nx00, nx10, f.y);
	float nxy1 = mix(nx01, nx11, f.y);
	return mix(nxy0, nxy1, f.z);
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

	// Double-feathered volumetric scatter: gossamer atmospheric rain-mist halo + soft axial core
	float ndotv = clamp(abs(dot(n_dir, v_dir)), 0.0, 1.0);
	float safe_edge_soft = max(edge_softness, 0.001);
	float outer_feather = smoothstep(0.18, 0.98, ndotv);
	float edge = outer_feather > 1e-5 ? pow(outer_feather, safe_edge_soft * 1.65) : 0.0;
	float hot_core = ndotv > 1e-5 ? pow(ndotv, safe_edge_soft * 2.8 + 1.6) : 0.0;

	// Soft apex onset and smooth inverse-square-like axial falloff from apex (UV.y = 0) to far base (UV.y = 1)
	float axial_t = clamp(v_axial_t, 0.0, 1.0);
	float inv_axial = clamp(1.0 - axial_t, 0.0, 1.0);
	float apex_fade = smoothstep(0.0, 0.11, axial_t);
	float axial = (inv_axial > 1e-5 ? pow(max(inv_axial, 1e-5), 1.95) : 0.0) * apex_fade;
	float core_axial = (inv_axial > 1e-5 ? pow(max(inv_axial, 1e-5), 2.35) : 0.0) * smoothstep(0.0, 0.14, axial_t);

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

	// Isotropic world-space 3D drifting storm mist (zero UV seam, zero longitudinal stripe banding)
	vec3 mist_p = v_world_pos * 0.048 + vec3(TIME * 0.16, -TIME * 0.05, TIME * 0.11);
	float mist_a = noise3_b(mist_p);
	float mist_b = noise3_b(mist_p * 2.15 + vec3(11.3, 4.7, -8.2) + vec3(TIME * 0.24, -TIME * 0.08, TIME * 0.15));
	float mist_fbm = mist_a * 0.65 + mist_b * 0.35;
	float mist_mod = 0.80 + 0.28 * mist_fbm;

	// Delicate slanted falling rain shimmer & distance-faded illuminated rain motes
	vec3 rain_p = vec3(
		v_world_pos.x * 1.15 + v_world_pos.y * 0.18,
		v_world_pos.y * 0.28 + TIME * 5.2,
		v_world_pos.z * 1.15 - v_world_pos.y * 0.12
	);
	float rain_sheet = noise3_b(rain_p);
	float near_mote_fade = 1.0 - smoothstep(18.0, 80.0, frag_depth);
	float rain_motes = 0.0;
	if (near_mote_fade > 0.005) {
		vec3 mote_p = vec3(
			v_world_pos.x * 2.6 + v_world_pos.y * 0.35,
			v_world_pos.y * 0.95 + TIME * 7.5,
			v_world_pos.z * 2.6
		);
		float mote_n = noise3_b(mote_p);
		rain_motes = smoothstep(0.76, 0.96, mote_n) * near_mote_fade * (0.35 + 0.65 * hot_core);
	}
	float rain_shimmer = 0.92 + 0.10 * rain_sheet;

	float safe_alpha = clamp(beam_color.a, 0.0, 1.0);
	float safe_energy = max(beam_energy, 0.0);
	vec3 safe_rgb = max(beam_color.rgb, vec3(0.0));

	// Subtle atmospheric desaturation + warm white shift inside the concentrated axial beam heart
	float beam_luma = dot(safe_rgb, vec3(0.2126, 0.7152, 0.0722));
	vec3 calmed_rgb = mix(safe_rgb, vec3(beam_luma), 0.16);
	vec3 beam_tint = mix(calmed_rgb, vec3(1.0, 0.96, 0.90), clamp(hot_core * 0.40 + rain_motes * 0.20, 0.0, 0.60));

	float volumetric_shape = clamp((edge * 0.28 * axial + hot_core * 0.38 * core_axial) * mist_mod + rain_motes * 0.14 * axial, 0.0, 1.0);
	float intensity = clamp(volumetric_shape * safe_alpha * 0.52 * rain_shimmer * depth_fade * cam_fade, 0.0, 0.36);

	// Godot 4.6 Forward+ blend_add uses (SRC_ALPHA, ONE) => dst += ALBEDO * ALPHA
	ALBEDO = beam_tint * (min(safe_energy, 1.95) * 0.56);
	ALPHA = intensity;
}
