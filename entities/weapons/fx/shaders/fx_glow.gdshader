// WeaponFX billboard glow sprite (owner: weapons worker G).
// Unit quad (QuadMesh 1x1) that always faces the camera, keeps node/particle scale.
// shape: 0 = soft orb with white-hot core, 1 = 4-spike star flare, 2 = noisy flame/plasma blob, 3 = thin ring.
// Works on plain MeshInstance3D and on CPUParticles3D (COLOR = particle colour ramp, INSTANCE_CUSTOM.x = angle).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform vec4 tint : source_color = vec4(1.0, 0.76, 0.18, 1.0);
instance uniform float fade = 1.0;
instance uniform float intensity = 2.0;
instance uniform float shape = 0.0;
instance uniform float spin = 0.0;
instance uniform float seed = 0.0;
instance uniform float hot = 0.6;
// >0: stretch along the particle's Y axis (use with particle_flag_align_y) by 1 + stretch.
instance uniform float stretch = 0.0;

float h21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = h21(i);
	float b = h21(i + vec2(1.0, 0.0));
	float c = h21(i + vec2(0.0, 1.0));
	float d = h21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	mat4 m = mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	float sx = length(MODEL_MATRIX[0].xyz);
	float sy = length(MODEL_MATRIX[1].xyz);
	vec3 ydir = MODEL_MATRIX[1].xyz;
	vec3 fwd = INV_VIEW_MATRIX[2].xyz;
	vec3 up = ydir - fwd * dot(ydir, fwd);
	if (stretch > 0.001 && length(up) > 1e-4 * max(length(ydir), 1e-6)) {
		// velocity-stretched billboard: long axis = particle Y (align_y -> velocity) projected on screen
		up = normalize(up);
		vec3 right = normalize(cross(up, fwd));
		float k = 1.0 + stretch * (1.0 - abs(dot(normalize(ydir), fwd)));
		m = mat4(vec4(right * sx, 0.0), vec4(up * sy * k, 0.0), vec4(fwd, 0.0), MODEL_MATRIX[3]);
	} else {
		float ang = spin + INSTANCE_CUSTOM.x;
		float c = cos(ang);
		float s = sin(ang);
		m = m * mat4(vec4(c * sx, s * sx, 0.0, 0.0), vec4(-s * sy, c * sy, 0.0, 0.0), vec4(0.0, 0.0, 1.0, 0.0), vec4(0.0, 0.0, 0.0, 1.0));
	}
	MODELVIEW_MATRIX = VIEW_MATRIX * m;
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float b = 0.0;
	float core_w = 0.0;
	if (shape < 0.5) {
		float soft = clamp(1.0 - r, 0.0, 1.0);
		b = soft * soft;
		core_w = 1.0 - smoothstep(0.0, 0.32, r);
		b += core_w * 0.8;
	} else if (shape < 1.5) {
		float sx = max(0.0, 1.0 - abs(d.y) * 9.0) * max(0.0, 1.0 - abs(d.x));
		float sy = max(0.0, 1.0 - abs(d.x) * 9.0) * max(0.0, 1.0 - abs(d.y));
		float diag = max(0.0, 1.0 - abs(d.x - d.y) * 6.0) * max(0.0, 1.0 - r * 1.25) + max(0.0, 1.0 - abs(d.x + d.y) * 6.0) * max(0.0, 1.0 - r * 1.25);
		float orb = clamp(1.0 - r * 1.6, 0.0, 1.0);
		b = sx * sx + sy * sy + diag * 0.35 + orb * orb * 1.2;
		core_w = 1.0 - smoothstep(0.0, 0.22, r);
		b += core_w;
	} else if (shape < 2.5) {
		vec2 q = d * 2.2 + vec2(seed * 17.0, seed * 31.0);
		float n = vnoise(q + vec2(0.0, -TIME * 3.0)) * 0.6 + vnoise(q * 2.1 + vec2(TIME * 1.7, -TIME * 4.0)) * 0.4;
		float edge = clamp(1.0 - r * (0.85 + n * 0.6), 0.0, 1.0);
		b = smoothstep(0.0, 0.6, edge) * (0.55 + 0.45 * n);
		core_w = smoothstep(0.35, 0.9, edge);
		b += core_w * 0.5;
	} else {
		float band = 1.0 - smoothstep(0.0, 0.12, abs(r - 0.82));
		b = band;
		core_w = 1.0 - smoothstep(0.0, 0.04, abs(r - 0.82));
	}
	vec3 col = mix(tint.rgb * COLOR.rgb, vec3(1.0), clamp(core_w * hot, 0.0, 1.0));
	ALBEDO = col * b * fade * COLOR.a * intensity;
	ALPHA = 1.0;
}
