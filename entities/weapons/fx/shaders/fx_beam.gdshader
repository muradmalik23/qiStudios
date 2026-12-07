// WeaponFX ribbon / streak shader (owner: weapons worker G).
// Camera-facing ribbon expanded in the vertex shader around a centerline.
// Mesh contract: VERTEX = centerline point, NORMAL = centerline tangent (any length),
// UV.x = 0..1 along the line (tail -> head), UV.y = 0 / 1 for the two sides.
// COLOR.rgb tints, COLOR.a scales brightness and (partly) width (particle colour ramps fade it).
// Used for tracers, lightning arcs, rail ion trails and velocity-aligned spark particles.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, skip_vertex_transform, shadows_disabled, fog_disabled;

instance uniform vec4 tint : source_color = vec4(1.0, 0.76, 0.18, 1.0);
instance uniform float fade = 1.0;
instance uniform float width = 0.03;
instance uniform float intensity = 2.5;
// Moving window along UV.x: visible from (head - seg_len) to head. seg_len >= 1.5 disables the window.
instance uniform float head = 1.0;
instance uniform float seg_len = 2.0;
// Brightness of the line outside the window (lingering trail).
instance uniform float trail = 0.0;
// Width multiplier at the tail end (UV.x = 0), 1.0 at the head.
instance uniform float taper = 0.7;
// Core sharpness: fraction of half-width that is white-hot.
instance uniform float core = 0.3;
// Minimum angular half-width in radians (0 disables).
instance uniform float min_ang = 0.0;

void vertex() {
	vec3 p = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 t = (MODELVIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	vec3 s = cross(t, p);
	float sl = length(s);
	s = sl > 1e-7 ? s / sl : vec3(0.0, 1.0, 0.0);
	float sc = length(MODEL_MATRIX[0].xyz);
	float w = width * sc * mix(taper, 1.0, UV.x) * (0.35 + 0.65 * COLOR.a);
	// keep distant tracers at least ~min_ang radians wide so they never vanish into sub-pixel aliasing
	w = max(w, -p.z * min_ang * (0.35 + 0.65 * COLOR.a));
	p += s * (UV.y * 2.0 - 1.0) * w;
	VERTEX = p;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float a = abs(UV.y * 2.0 - 1.0);
	float halo = (1.0 - a);
	halo = halo * halo;
	float hot = 1.0 - smoothstep(0.0, max(core, 0.01), a);
	float win = 1.0;
	if (seg_len < 1.5) {
		float tail = head - seg_len;
		float inside = smoothstep(tail, head, UV.x) * (1.0 - smoothstep(head, head + 0.02, UV.x));
		win = max(inside, trail);
	}
	float b = (halo * 0.75 + hot) * win * fade * COLOR.a;
	vec3 col = mix(tint.rgb * COLOR.rgb, vec3(1.0), hot * 0.65);
	ALBEDO = col * b * intensity;
	ALPHA = 1.0;
}
