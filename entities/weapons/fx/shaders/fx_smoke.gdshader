// WeaponFX smoke / fog puff billboard (owner: weapons worker G). Alpha blended, soft against geometry.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D depth_tex : hint_depth_texture, filter_linear;

instance uniform vec4 tint : source_color = vec4(0.5, 0.5, 0.5, 1.0);
instance uniform float fade = 1.0;
instance uniform float density = 0.7;
instance uniform float seed = 0.0;
instance uniform float spin = 0.0;
instance uniform float glow = 0.0;

float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x), mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}

varying float v_depth;

void vertex() {
	mat4 m = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float sx = length(MODEL_MATRIX[0].xyz);
	float ang = spin + INSTANCE_CUSTOM.x;
	float c = cos(ang);
	float s = sin(ang);
	m = m * mat4(vec4(c * sx, s * sx, 0.0, 0.0), vec4(-s * sx, c * sx, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	vec2 q = d * 1.7 + vec2(seed * 13.1, seed * 7.7);
	float n = vnoise(q * 1.3 + vec2(TIME * 0.15, -TIME * 0.25)) * 0.55 + vnoise(q * 3.1 - vec2(TIME * 0.2, 0.0)) * 0.3 + vnoise(q * 6.3) * 0.15;
	float mask = clamp(1.0 - r * (0.75 + n * 0.55), 0.0, 1.0);
	mask = smoothstep(0.0, 0.7, mask);
	// soft particles
	float scene_d = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, scene_d, 1.0);
	float scene_lin = -vp.z / vp.w;
	float self_lin = -VERTEX.z;
	float soft = clamp((scene_lin - self_lin) / 0.6, 0.0, 1.0);
	// fake top light: brighter where noise is high and towards the top of the sprite
	float shade = 0.72 + 0.28 * (n + (-d.y) * 0.35);
	vec3 col = tint.rgb * shade * COLOR.rgb + tint.rgb * glow * (1.0 - r);
	ALBEDO = col;
	ALPHA = clamp(mask * density * fade * soft * COLOR.a, 0.0, 1.0);
}
