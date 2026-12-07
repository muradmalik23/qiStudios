// WeaponFX pressure ripple (owner: weapons worker G): refractive translucent cone/disc with travelling wavefronts.
// Mesh contract: UV.y = 0 at the origin/apex -> 1 at the far end. NORMAL = surface normal.
// Silhouette edges (grazing view angle), the far end and fragments close to the camera fade to 0 so the
// cone never reads as hard geometry - only the refracting wavefronts remain.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;

instance uniform vec4 tint : source_color = vec4(0.9, 0.85, 0.7, 1.0);
instance uniform float fade = 1.0;
instance uniform float front = 0.5;
instance uniform float front_w = 0.08;
instance uniform float strength = 0.03;
instance uniform float glow = 0.6;

void fragment() {
	float x = UV.y;
	float f0 = exp(-pow((x - front) / front_w, 2.0));
	float f1 = exp(-pow((x - (front - 0.2)) / (front_w * 1.3), 2.0)) * 0.5;
	float f2 = exp(-pow((x - (front - 0.38)) / (front_w * 1.6), 2.0)) * 0.25;
	float wave = (f0 + f1 + f2) * step(x, front + front_w * 3.0);
	// facing = 1 when looking straight through the surface, 0 at the silhouette.
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge = smoothstep(0.08, 0.55, facing);
	// distance fades: far end of the cone, and anything within ~2.5 m of the camera.
	float far_f = 1.0 - smoothstep(0.7, 1.0, x);
	float near_f = smoothstep(0.6, 2.6, length(VERTEX));
	float vis = edge * far_f * near_f * fade;
	float body = 0.05 * smoothstep(front + front_w * 2.0, front - 0.3, x) * smoothstep(0.0, 0.1, x);
	vec2 off = NORMAL.xy * strength * (wave + body) * vis;
	vec3 scr = textureLod(screen_tex, SCREEN_UV + off, 1.5 * wave * vis).rgb;
	vec3 col = scr + tint.rgb * (wave * glow * 0.3 + body * 0.2);
	ALBEDO = col;
	ALPHA = clamp((wave * 0.7 + body) * vis, 0.0, 1.0);
}
