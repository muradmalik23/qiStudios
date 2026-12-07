shader_type spatial;
// Fountain spray droplets / mist (landmarks-a): camera-facing particle quads with a soft round falloff.
// Used as the draw-pass material of GPUParticles3D (particle COLOR.a drives fade over lifetime).
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, shadows_disabled;

uniform vec3 drop_col : source_color = vec3(0.88, 0.94, 1.0);
uniform float opacity = 0.55;
uniform float softness = 0.9;
uniform vec3 uplight_col : source_color = vec3(0.80, 0.90, 1.0);
uniform float uplight_strength = 0.35;

void vertex() {
	// billboard keeping particle scale
	mat4 mv = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = mv * mat4(vec4(s, 0.0, 0.0, 0.0), vec4(0.0, s, 0.0, 0.0), vec4(0.0, 0.0, s, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = 1.0 - smoothstep(1.0 - softness, 1.0, r);
	ALBEDO = drop_col * COLOR.rgb;
	ROUGHNESS = 0.3;
	BACKLIGHT = vec3(0.5);
	EMISSION = uplight_col * uplight_strength;
	ALPHA = a * opacity * COLOR.a;
}
