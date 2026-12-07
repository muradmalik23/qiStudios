// WeaponFX reveal marker: billboard diamond drawn through walls (owner: weapons worker G).
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform vec4 tint : source_color = vec4(1.0, 0.3, 0.2, 1.0);
instance uniform float fade = 1.0;
instance uniform float pulse = 0.0;

void vertex() {
	mat4 m = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float sx = length(MODEL_MATRIX[0].xyz);
	// keep a minimum on-screen size: grow with distance a little
	float dist = length((VIEW_MATRIX * vec4(MODEL_MATRIX[3].xyz, 1.0)).xyz);
	float k = sx * (1.0 + dist * 0.035);
	m = m * mat4(vec4(k, 0.0, 0.0, 0.0), vec4(0.0, k, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	d.y *= 1.0;
	float m = abs(d.x) + abs(d.y) * 0.8;
	float outer = 1.0 - smoothstep(0.62, 0.66, m);
	float outline = outer * smoothstep(0.48, 0.52, m);
	float inner = 1.0 - smoothstep(0.26, 0.30, m);
	float halo_r = 0.70 + pulse * 0.28;
	float halo = (1.0 - smoothstep(0.0, 0.05, abs(m - halo_r))) * (1.0 - pulse);
	vec3 dark = vec3(0.03, 0.03, 0.04);
	vec3 col = mix(dark, tint.rgb * 1.6, max(outline, inner));
	float a = max(max(outline, inner), outer * 0.55);
	col = mix(col, tint.rgb * 1.4, halo);
	a = max(a, halo * 0.8);
	ALBEDO = col;
	ALPHA = clamp(a * fade, 0.0, 1.0);
}
