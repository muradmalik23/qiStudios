// WeaponFX flat additive geometry (owner: weapons worker G): muzzle-flash fins, cone cores, misc meshes.
// Vertex COLOR.a = heat (1 = white-hot centre, 0 = tint-coloured tips), COLOR.rgb multiplies.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform vec4 tint : source_color = vec4(1.0, 0.76, 0.18, 1.0);
instance uniform float fade = 1.0;
instance uniform float intensity = 2.5;

void fragment() {
	float heat = COLOR.a;
	vec3 col = mix(tint.rgb, vec3(1.0, 0.97, 0.9), heat * 0.85) * COLOR.rgb;
	ALBEDO = col * (0.35 + 0.65 * heat) * fade * intensity;
	ALPHA = 1.0;
}
