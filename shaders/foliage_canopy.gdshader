shader_type spatial;
// Opaque depth-prepass + hardware MSAA alpha_to_coverage + double-sided botanical cards.
// Zero transparent sorting overhead; 1.0x Early-Z color-pass overdraw; LAPTOP auto-falls back cleanly.
// Kept strictly outside MaterialLibrary.get_shader_paths() / validate_all_shaders() (7-shader E2E lock).
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx, alpha_to_coverage;

global uniform float global_rain_wetness;

uniform sampler2D leaf_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;
uniform sampler2D leaf_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_roughness_tex : filter_linear_mipmap_anisotropic, repeat_disable, hint_default_white;

uniform vec3 tint_color : source_color = vec3(0.92, 0.96, 0.90);
uniform float alpha_scissor : hint_range(0.10, 0.90) = 0.46;
uniform float alpha_aa_edge : hint_range(0.05, 0.80) = 0.24;
uniform float mip_alpha_boost : hint_range(0.0, 0.60) = 0.24;
uniform float normal_depth : hint_range(0.0, 1.5) = 0.38;

uniform vec3 backlight_tint : source_color = vec3(0.42, 0.50, 0.24);
uniform float backlight_strength : hint_range(0.0, 1.5) = 0.68;

uniform float dry_roughness_scale : hint_range(0.5, 1.4) = 1.08;
uniform float wet_roughness_min : hint_range(0.15, 0.75) = 0.50;
uniform float wet_darken : hint_range(0.50, 1.00) = 0.80;

uniform float wind_strength : hint_range(0.0, 0.06) = 0.026;
uniform float wind_speed : hint_range(0.2, 4.0) = 1.45;
uniform float sway_height_start : hint_range(0.0, 5.0) = 2.60;
uniform float sway_height_end : hint_range(0.5, 10.0) = 7.80;

varying vec3 v_sphere_normal_view;
varying vec3 v_world_up_view;
varying float v_ao;
varying float v_tree_var;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len = length(v);
	return (len > 1e-5) ? (v / len) : fallback;
}

float hash21(vec2 p) {
	vec3 p3 = fract(vec3((p + vec2(17.13, 31.71)).xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void vertex() {
	// Capture Blender-baked outward spherical normal BEFORE rasterizer gl_FrontFacing flip!
	vec3 world_n = safe_normalize(MODEL_NORMAL_MATRIX * NORMAL, vec3(0.0, 1.0, 0.0));
	v_sphere_normal_view = safe_normalize(mat3(VIEW_MATRIX) * world_n, vec3(0.0, 1.0, 0.0));
	v_world_up_view = safe_normalize(mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0), vec3(0.0, 1.0, 0.0));
	v_ao = clamp(COLOR.r, 0.45, 1.0);

	// Per-instance world origin drives independent wind phase & subtle multi-tree color variation
	vec3 tree_origin = MODEL_MATRIX[3].xyz;
	v_tree_var = hash21(floor(tree_origin.xz * 0.5 + 0.5));

	// Gentle TAA-safe wind sway (0.0 at trunk/roots, smooth quadratic flutter at outer leaf tips)
	float h_lo = sway_height_start;
	float h_hi = max(sway_height_end, h_lo + 0.1);
	float h_mask = smoothstep(h_lo, h_hi, VERTEX.y);
	float sway_a = clamp(COLOR.a, 0.0, 1.0);
	float sway_w = (sway_a * sway_a) * mix(0.35, 1.0, h_mask);

	if (wind_strength > 1e-5 && sway_w > 1e-4) {
		vec3 wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		float phase = dot(tree_origin.xz, vec2(0.17, 0.23));
		float gust = sin(TIME * wind_speed + phase + wpos.x * 0.20 + wpos.z * 0.16);
		float cross_gust = cos(TIME * (wind_speed * 0.83) + phase + wpos.z * 0.18);
		float flutter = sin(TIME * (wind_speed * 2.65) + dot(VERTEX, vec3(3.1, 2.3, 2.7)) + phase);
		vec3 disp = vec3(
			gust * 0.72 + flutter * 0.28,
			flutter * 0.22,
			cross_gust * 0.62 + flutter * 0.24
		) * (wind_strength * sway_w);
		VERTEX += disp;
	}
}

void fragment() {
	vec4 tex_albedo = texture(leaf_albedo_tex, UV);
	float tex_rough = texture(leaf_roughness_tex, UV).r;

	// Analytical screen-space mip LOD boost prevents distant oak crowns thinning into bare sticks
	vec2 tex_size = vec2(textureSize(leaf_albedo_tex, 0));
	vec2 tex_px = UV * tex_size;
	vec2 dx = dFdx(tex_px);
	vec2 dy = dFdy(tex_px);
	float rho_sq = max(dot(dx, dx), dot(dy, dy));
	float mip_lod = max(0.0, 0.5 * log2(max(rho_sq, 1e-6)));
	float cov_boost = 1.0 + clamp(mip_lod, 0.0, 4.0) * mip_alpha_boost;

	ALPHA = clamp(tex_albedo.a * cov_boost, 0.0, 1.0);
	float safe_scissor = clamp(alpha_scissor, 0.10, 0.90);
	ALPHA_SCISSOR_THRESHOLD = safe_scissor;
	// Strictly < ALPHA_SCISSOR_THRESHOLD per Godot 4 alpha_to_coverage contract!
	ALPHA_ANTIALIASING_EDGE = clamp(min(alpha_aa_edge, safe_scissor - 0.06), 0.02, 0.84);
	ALPHA_TEXTURE_COORDINATE = tex_px;

	// Restore un-flipped outward spherical normal on BOTH front & back faces of crossed cards
	vec3 n_sphere = safe_normalize(v_sphere_normal_view, vec3(0.0, 1.0, 0.0));
	NORMAL = n_sphere;
	vec3 t_proj = TANGENT - n_sphere * dot(TANGENT, n_sphere);
	vec3 fallback_up = (abs(n_sphere.y) < 0.9) ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
	TANGENT = safe_normalize(t_proj, safe_normalize(cross(fallback_up, n_sphere), vec3(1.0, 0.0, 0.0)));
	BINORMAL = safe_normalize(cross(n_sphere, TANGENT), vec3(0.0, 1.0, 0.0));
	NORMAL_MAP = texture(leaf_normal_tex, UV).rgb;
	NORMAL_MAP_DEPTH = normal_depth;

	// Nocturnal wet-oak albedo + subtle per-tree natural variation (breaks MultiMesh uniformity)
	float wet = clamp(global_rain_wetness, 0.0, 1.0);
	vec3 tree_shift = mix(vec3(0.92, 0.97, 0.94), vec3(1.07, 1.01, 0.90), v_tree_var);
	vec3 base_col = tex_albedo.rgb * tint_color * tree_shift;
	base_col *= mix(1.0, wet_darken, wet);
	ALBEDO = base_col;

	// Soft damp-leaf specular sheen (roughness >= 0.44, specular <= 0.28 kills spherical white hotspots in VP02!)
	float blade_mask = 1.0 - smoothstep(0.66, 0.84, tex_rough);
	float up_expose = smoothstep(-0.15, 0.72, dot(n_sphere, v_world_up_view));
	float dry_r = clamp(tex_rough * dry_roughness_scale, 0.46, 0.96);
	float wet_target = mix(dry_r * 0.86, max(wet_roughness_min, 0.44), up_expose * blade_mask);
	ROUGHNESS = clamp(mix(dry_r, wet_target, wet), 0.44, 0.96);
	METALLIC = 0.0;
	SPECULAR = mix(0.18, 0.28, wet * up_expose * blade_mask);

	// Soft warm 2900K streetlamp / headlight translucency through outer leaf silhouettes (zero neon!)
	float canopy_thinness = mix(0.32, 1.0, smoothstep(0.52, 0.94, v_ao)) * blade_mask;
	BACKLIGHT = base_col * backlight_tint * (backlight_strength * canopy_thinness);

	// Baked spherical canopy AO (strongest on ambient/SDFGI, lets direct backlight pass cleanly)
	AO = v_ao;
	AO_LIGHT_AFFECT = 0.35;
}
