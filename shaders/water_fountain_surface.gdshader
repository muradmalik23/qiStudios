shader_type spatial;
// Fountain basin water (landmarks-a). Screen-space refraction + depth tint, animated multi-octave ripples,
// concentric impact rings from jet landing zones, Fresnel reflection. At night the underwater lights give an
// emissive caustic glow (uplight_strength) so the water stays readable.
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

uniform vec3 shallow_col : source_color = vec3(0.30, 0.52, 0.52);
uniform vec3 deep_col : source_color = vec3(0.04, 0.16, 0.19);
uniform float depth_fade = 0.9;
uniform float ripple_scale = 1.0;
uniform float ripple_strength = 0.55;
uniform float flow_speed = 0.35;
uniform vec4 impact_a = vec4(0.0, 0.0, 1.4, 1.0); // xz world offset from node origin, radius, strength
uniform vec4 impact_b = vec4(0.0, 0.0, 0.0, 0.0);
uniform float ring_speed = 1.1;
uniform float refraction = 0.035;
uniform vec3 uplight_col : source_color = vec3(0.55, 0.80, 1.0);
uniform float uplight_strength = 0.35;
uniform float foam_amount = 0.6;

varying vec3 v_lpos;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float wave_h(vec2 p, float t) {
	float h = 0.0;
	h += vnoise(p * 1.7 * ripple_scale + vec2(t * 0.9, t * 0.4)) * 0.5;
	h += vnoise(p * 3.9 * ripple_scale + vec2(-t * 1.3, t * 1.1)) * 0.3;
	h += vnoise(p * 9.0 * ripple_scale + vec2(t * 2.1, -t * 1.7)) * 0.2;
	return h;
}

float rings(vec2 p, vec4 imp, float t) {
	if (imp.w <= 0.0) {
		return 0.0;
	}
	float d = length(p - imp.xy);
	float fall = exp(-max(d - imp.z, 0.0) * 0.9) * imp.w;
	return sin(d * 9.0 - t * ring_speed * 9.0) * fall * 0.5
		+ (vnoise(p * 6.0 + t * 3.0) - 0.5) * fall * step(d, imp.z * 1.3);
}

float total_h(vec2 p, float t) {
	return wave_h(p, t) * ripple_strength + rings(p, impact_a, t) * 0.6 + rings(p, impact_b, t) * 0.6;
}

void vertex() {
	v_lpos = VERTEX;
}

void fragment() {
	float t = TIME * flow_speed;
	vec2 p = v_lpos.xz;
	float e = 0.03;
	float h0 = total_h(p, t);
	float hx = total_h(p + vec2(e, 0.0), t);
	float hz = total_h(p + vec2(0.0, e), t);
	vec2 grad = vec2(hx - h0, hz - h0) / e;
	vec3 n_local = normalize(vec3(-grad.x * 0.12, 1.0, -grad.y * 0.12));
	vec3 n_view = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n_local, 0.0)).xyz);
	NORMAL = n_view;

	// depth of water below surface (view-space)
	vec2 suv = SCREEN_UV + n_local.xz * refraction;
	float d_raw = texture(depth_tex, suv).r;
	vec4 ndc = vec4(suv * 2.0 - 1.0, d_raw, 1.0);
	vec4 vp = INV_PROJECTION_MATRIX * ndc;
	vp.xyz /= vp.w;
	float floor_dist = -vp.z;
	float surf_dist = -VERTEX.z;
	float thick = floor_dist - surf_dist;
	if (thick < 0.0) {
		// sample in front of water: fall back to undistorted
		suv = SCREEN_UV;
		d_raw = texture(depth_tex, suv).r;
		ndc = vec4(suv * 2.0 - 1.0, d_raw, 1.0);
		vp = INV_PROJECTION_MATRIX * ndc;
		vp.xyz /= vp.w;
		thick = max(-vp.z - surf_dist, 0.0);
	}
	float absorb = 1.0 - exp(-thick / max(depth_fade, 0.05));
	vec3 bg = textureLod(screen_tex, suv, 0.0).rgb;
	vec3 under = mix(bg * shallow_col * 1.6, deep_col, absorb);

	float fres = pow(1.0 - clamp(dot(n_view, VIEW), 0.0, 1.0), 5.0);
	fres = 0.02 + 0.98 * fres;

	// impact foam
	float foam = 0.0;
	if (impact_a.w > 0.0) {
		float d = length(p - impact_a.xy);
		foam += (1.0 - smoothstep(impact_a.z * 0.6, impact_a.z * 1.25, d)) * impact_a.w;
	}
	if (impact_b.w > 0.0) {
		float d2 = length(p - impact_b.xy);
		foam += (1.0 - smoothstep(impact_b.z * 0.6, impact_b.z * 1.25, d2)) * impact_b.w;
	}
	foam *= smoothstep(0.35, 0.75, vnoise(p * 7.0 + vec2(TIME * 1.7, -TIME * 1.3))) * foam_amount;
	foam = clamp(foam, 0.0, 1.0);

	// caustic-like uplight glow (night readability)
	float c1 = vnoise(p * 2.6 + vec2(TIME * 0.35, TIME * 0.2));
	float c2 = vnoise(p * 2.6 * 1.7 - vec2(TIME * 0.27, TIME * 0.31));
	float caustic = pow(1.0 - abs(c1 - c2), 6.0);

	ALBEDO = mix(vec3(0.0), vec3(0.9), foam);
	EMISSION = under * (1.0 - fres) * (1.0 - foam)
		+ uplight_col * uplight_strength * (0.35 + 0.65 * caustic) * (1.0 - absorb * 0.5);
	ROUGHNESS = mix(0.04, 0.5, foam);
	METALLIC = 0.0;
	SPECULAR = 0.65;
	ALPHA = 1.0;
}
