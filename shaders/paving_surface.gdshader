shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// BOILER DOWN — draped pedestrian / parking / pitch surfaces (MAP walkways worker).
// Draped-layer convention (docs/pve/map/PLAN.md §4): vertices already carry terrain Y + layer lift; the vertex
// shader additionally pulls the vertex toward the camera by a tiny RELATIVE amount per layer (scale along the view
// ray, screen position unchanged), so layers never z-fight at distance and the bias stays ~mm up close.
// kind: 0 concrete slabs, 1 brick pavers, 2 asphalt path, 3 dirt/gravel trail, 4 steps (CUSTOM0.rg = step dir),
//       5 edging band (CUSTOM0.rgb = colour), 6 parking asphalt, 7 paint lines, 8 pitch/court (CUSTOM0.rgb)

global uniform float global_rain_wetness;

uniform int kind = 0;
// merged chunk meshes (PedestrianSurfaceBuilder): CUSTOM0.a * 255 = layer slot -> per-slot tables (colours linear)
uniform bool use_layer_tab = false;
uniform int kind_tab[10];
uniform vec3 base_tab[10];
uniform vec3 alt_tab[10];
uniform float fade_end_tab[10];
varying float v_slot;
// PLAN §4 layer index (1 decals/parking/pitch, 2 walkways/plazas, 3 asphalt, 4 markings) and the shared bias
uniform float draped_layer : hint_range(0.0, 8.0) = 2.0;
uniform float depth_bias_per_layer : hint_range(0.0, 0.002) = 0.0003;
uniform float fade_start_m = 700.0;   // ordered-dither distance fade (opaque, no blending)
uniform float fade_end_m = 900.0;
uniform vec3 base_color : source_color = vec3(0.74, 0.72, 0.68);
uniform vec3 alt_color : source_color = vec3(0.62, 0.60, 0.56);
uniform float slab_size = 1.5;
uniform float wet_strength : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_world;
varying vec4 v_custom;
varying float v_fade;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	float s = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = p * 2.03 + vec2(17.1, 9.7);
		a *= 0.5;
	}
	return s;
}

// anti-aliased grid line mask (1 on the joint), width in metres
float joint_mask(vec2 p, vec2 cell, float w) {
	vec2 q = p / cell;
	vec2 fw = max(fwidth(q), vec2(1e-5));
	vec2 d = abs(fract(q + 0.5) - 0.5) * cell;   // distance to nearest line in metres
	vec2 wm = vec2(w) ;
	vec2 m = 1.0 - smoothstep(wm - fw * cell, wm + fw * cell, d);
	// fade joints out when they get sub-pixel (avoid moire at distance)
	float fade = 1.0 - smoothstep(0.25, 0.6, max(fw.x, fw.y));
	return max(m.x, m.y) * fade;
}

void vertex() {
	v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_custom = CUSTOM0;
	v_slot = CUSTOM0.a * 255.0;
	vec4 vp = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// same pull as shaders/draped_surface.gdshader (roads worker)
	float k = clamp(draped_layer * depth_bias_per_layer, 0.0, 0.05);
	vp.xyz *= (1.0 - k);
	POSITION = PROJECTION_MATRIX * vp;
	float f_end = fade_end_m;
	float f_start = fade_start_m;
	if (use_layer_tab) {
		f_end = fade_end_tab[clamp(int(v_slot + 0.5), 0, 9)];
		f_start = f_end * 0.8;
	}
	v_fade = 1.0 - smoothstep(f_start, f_end, length(vp.xyz));
}

float bayer4(vec2 frag) {
	ivec2 q = ivec2(mod(frag, 4.0));
	int idx = q.x + q.y * 4;
	float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

void fragment() {
	if (v_fade < 0.999 && v_fade <= bayer4(FRAGCOORD.xy)) {
		discard;
	}
	int kd = kind;
	vec3 bcol = base_color;
	vec3 acol = alt_color;
	if (use_layer_tab) {
		int sl = clamp(int(v_slot + 0.5), 0, 9);
		kd = kind_tab[sl];
		bcol = base_tab[sl];
		acol = alt_tab[sl];
	}
	vec2 p = v_world.xz;
	vec3 col = bcol;
	float rough = 0.85;
	float spec = 0.4;
	float porosity = 1.0;          // how much rain darkens it
	float height_for_puddles = fbm(p * 0.35);
	float large = fbm(p * 0.07);
	float fine = fbm(p * 3.1);

	if (kd == 0) {
		// light campus concrete: 1.5 m slabs with tooled joints, per-slab tone shift, broom texture, grime
		vec2 cell = floor(p / slab_size);
		float slab = hash12(cell);
		col = mix(bcol, acol, slab * 0.55 + large * 0.35);
		col *= 0.94 + 0.10 * fine;
		float j = joint_mask(p, vec2(slab_size), 0.012);
		col = mix(col, col * 0.55, j * 0.8);
		rough = 0.88 - 0.05 * slab;
	} else if (kd == 1) {
		// brick pavers, herringbone 0.2 x 0.1 m, warm red-brown with per-brick variation
		vec2 q = p / 0.1;
		vec2 b = floor(q);
		float k = mod(b.x + b.y, 4.0);
		vec2 brick_id = (k < 2.0) ? vec2(floor((b.x - mod(b.y, 2.0)) / 2.0), b.y) : vec2(b.x, floor((b.y - mod(b.x, 2.0)) / 2.0));
		float h = hash12(brick_id + k * 31.0);
		col = mix(bcol, acol, h);
		col *= 0.9 + 0.18 * fine;
		vec2 f = fract(q);
		vec2 fw = max(fwidth(q), vec2(1e-4));
		float edge = 1.0 - smoothstep(0.0, 0.08 + fw.x, min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y)));
		float fade = 1.0 - smoothstep(0.2, 0.5, max(fw.x, fw.y));
		col = mix(col, vec3(0.32, 0.29, 0.26), edge * 0.6 * fade);
		rough = 0.82;
	} else if (kd == 2 || kd == 6) {
		// asphalt (paths / parking): dark aggregate, patching, oil stains in lots
		col = mix(bcol, acol, large);
		col *= 0.85 + 0.3 * fine;
		float spk = step(0.93, hash12(floor(p * 40.0)));
		col += spk * 0.05;
		if (kd == 6) {
			float stain = smoothstep(0.62, 0.8, fbm(p * 0.6 + 4.0));
			col *= 1.0 - 0.25 * stain;
		}
		rough = 0.9;
		porosity = 0.8;
	} else if (kd == 3) {
		col = mix(bcol, acol, fbm(p * 0.9));
		col *= 0.85 + 0.3 * fine;
		rough = 0.97;
		porosity = 1.2;
	} else if (kd == 4) {
		// steps: nosing stripes perpendicular to the step direction every 0.33 m
		vec2 dir = normalize(v_custom.rg * 2.0 - 1.0 + vec2(1e-4));
		float s = dot(p, dir) / 0.33;
		float fw = max(fwidth(s), 1e-4);
		float f = fract(s);
		float nose = 1.0 - smoothstep(0.0, 0.08 + fw, min(f, 1.0 - f));
		float fade = 1.0 - smoothstep(0.25, 0.6, fw);
		col = mix(bcol, acol, large) * (0.94 + 0.1 * fine);
		col = mix(col, col * 0.55, nose * fade * 0.9);
		rough = 0.85;
	} else if (kd == 5) {
		// edging band: limestone or brick blocks, 0.6 m joints
		col = v_custom.rgb;
		float blk = hash12(floor(p / 0.6));
		col *= 0.92 + 0.12 * blk;
		col *= 0.95 + 0.08 * fine;
		float j = joint_mask(p, vec2(0.6), 0.008);
		col = mix(col, col * 0.6, j * 0.7);
		rough = 0.8;
	} else if (kd == 7) {
		// paint: slightly worn white
		float wear = smoothstep(0.35, 0.75, fbm(p * 2.5));
		col = mix(bcol, acol, wear * 0.6);
		rough = 0.7;
		porosity = 0.5;
	} else if (kd == 8) {
		col = v_custom.rgb * (0.92 + 0.12 * fine) * (0.95 + 0.1 * large);
		rough = 0.85;
	}

	// rain: darken porous surfaces, lower roughness, puddles in low spots (never on steps / paint)
	float wet = clamp(global_rain_wetness * wet_strength, 0.0, 1.0);
	float puddle = 0.0;
	if (kd != 4 && kd != 7 && kd != 8) {
		puddle = smoothstep(0.62, 0.70, (1.0 - height_for_puddles) * wet + 0.1 * wet);
	}
	col *= mix(1.0, 0.62, wet * 0.75 * min(porosity, 1.0));
	col = mix(col, col * 0.75, puddle);
	rough = mix(rough, 0.32, wet * 0.65);
	rough = mix(rough, 0.04, puddle);
	spec = mix(spec, 0.6, wet);

	ALBEDO = col;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = 0.0;
}
