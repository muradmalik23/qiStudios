// WeaponFX flat shockwave ring (owner: weapons worker G).
// Drawn on a PlaneMesh of size 2x2 (radius 1 in local XZ); node scale = world radius.
// radius_frac (0..1) is the band centre, band is its half-width (fraction of radius).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

instance uniform vec4 tint : source_color = vec4(1.0, 0.76, 0.18, 1.0);
instance uniform float fade = 1.0;
instance uniform float intensity = 2.0;
instance uniform float radius_frac = 0.8;
instance uniform float band = 0.08;
instance uniform float fill = 0.12;
instance uniform float spokes = 0.0;

void fragment() {
	vec2 d = UV * 2.0 - 1.0;
	float r = length(d);
	float x = (r - radius_frac) / max(band, 0.001);
	float ring = exp(-x * x * 2.2);
	float edge = 1.0 - smoothstep(0.0, 0.25, abs(x)) ;
	float inner = fill * smoothstep(radius_frac + band, 0.0, r) * step(r, radius_frac);
	float sp = 1.0;
	if (spokes > 0.5) {
		float ang = atan(d.y, d.x);
		sp = 0.55 + 0.45 * step(0.0, sin(ang * spokes));
	}
	float b = (ring * sp + inner) * (1.0 - smoothstep(0.96, 1.0, r));
	vec3 col = mix(tint.rgb, vec3(1.0), edge * 0.5);
	ALBEDO = col * b * fade * intensity;
	ALPHA = 1.0;
}
