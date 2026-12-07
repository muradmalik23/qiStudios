shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// BOILER DOWN — campus terrain (MAP terrain worker).
// * displace=true : CDLOD patch (unit grid, node scale = spacing). Each vertex texelFetch()es the exact 2 m
//   height sample -> border vertices of neighbouring patches are identical. VERTEX.y = -1 marks skirt vertices.
// * displace=false: far terrain / horizon apron (CPU heights).
// Shading: per-pixel normal from the height textures, splat (R grass, G asphalt, B concrete paving, A dirt/mulch)
// from data/purdue/ground_splat.bin, CC0 photogrammetry detail with anti-tiling + macro variation.

global uniform float global_rain_wetness;

uniform bool displace = true;
uniform sampler2D height_near : filter_linear, repeat_disable;
uniform vec2 near_origin = vec2(-3200.0, -2432.0);
uniform float near_spacing = 2.0;
uniform vec2 near_size = vec2(2561.0, 2561.0);
uniform sampler2D height_far : filter_linear, repeat_disable;
uniform vec2 far_origin = vec2(-7264.0, -4800.0);
uniform float far_spacing = 32.0;
uniform vec2 far_size = vec2(311.0, 312.0);
// conservative coarse-LOD heights (data/purdue/terrain_lod.bin, strides 2/4/8 near samples)
uniform bool has_lod = false;
uniform sampler2D height_lod1 : filter_nearest, repeat_disable;
uniform sampler2D height_lod2 : filter_nearest, repeat_disable;
uniform sampler2D height_lod3 : filter_nearest, repeat_disable;

uniform bool has_splat = false;
uniform sampler2D splat_map : filter_linear_mipmap, repeat_disable;
uniform vec2 splat_origin = vec2(-3200.0, -2432.0);
uniform vec2 splat_extent = vec2(5120.0, 5120.0);
uniform bool has_lines = false;
uniform sampler2D splat_lines : filter_linear, repeat_disable;

uniform bool has_textures = false;
uniform sampler2D grass_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D grass_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D paving_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D asphalt_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;

uniform vec3 grass_tint_lush : source_color = vec3(0.86, 0.98, 0.72);
uniform vec3 grass_tint_dry : source_color = vec3(1.06, 0.98, 0.74);
uniform vec3 fallback_grass : source_color = vec3(0.20, 0.27, 0.10);
uniform vec3 mulch_color : source_color = vec3(0.16, 0.10, 0.065);
uniform vec3 dirt_color : source_color = vec3(0.27, 0.21, 0.15);
uniform vec3 far_field_a : source_color = vec3(0.93, 1.0, 0.88);   // countryside tint: green crops / pasture
uniform vec3 far_field_b : source_color = vec3(1.08, 1.02, 0.84);   // countryside tint: stubble / dry hay
uniform vec3 bed_color : source_color = vec3(0.075, 0.07, 0.055);   // wet silt of river / pond beds
uniform float wetness_scale : hint_range(0.0, 1.0) = 0.6;

varying vec3 v_world;

#ifdef TERRAIN_HOLES
// Terrain holes (e.g. the Bell Tower stairwell): world-XZ polygon edges (a.xy -> b.xy), even-odd test.
// Only the patches overlapping hole_bounds use this variant (TerrainStreamer), so discard costs nothing elsewhere.
uniform int hole_edge_count = 0;
uniform vec4 hole_edges[32];
uniform vec4 hole_bounds = vec4(0.0);   // min x, min z, max x, max z
#endif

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
	mat2 r = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8));
	for (int i = 0; i < 4; i++) {
		s += a * vnoise(p);
		p = r * p * 2.03 + vec2(17.1, 9.7);
		a *= 0.5;
	}
	return s;
}

float terrain_h(vec2 xz) {
	vec2 g = (xz - near_origin) / near_spacing;
	if (g.x >= 0.0 && g.y >= 0.0 && g.x <= near_size.x - 1.0 && g.y <= near_size.y - 1.0) {
		return texture(height_near, (g + 0.5) / near_size).r;
	}
	vec2 f = clamp((xz - far_origin) / far_spacing, vec2(0.0), far_size - 1.0);
	return texture(height_far, (f + 0.5) / far_size).r;
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (displace) {
		float s = length(MODEL_MATRIX[0].xyz);
		ivec2 idx = ivec2(round((w.xz - near_origin) / near_spacing));
		idx = clamp(idx, ivec2(0), ivec2(near_size) - ivec2(1));
		float h = texelFetch(height_near, idx, 0).r;
		if (has_lod) {
			// LOD1..3: conservative (lowered) coarse heights so coarse triangles never cover draped roads
			float r = s / near_spacing;
			if (r > 1.5) {
				ivec2 li;
				if (r < 3.0) {
					li = clamp(ivec2(round(vec2(idx) / 2.0)), ivec2(0), textureSize(height_lod1, 0) - ivec2(1));
					h = texelFetch(height_lod1, li, 0).r;
				} else if (r < 6.0) {
					li = clamp(ivec2(round(vec2(idx) / 4.0)), ivec2(0), textureSize(height_lod2, 0) - ivec2(1));
					h = texelFetch(height_lod2, li, 0).r;
				} else {
					li = clamp(ivec2(round(vec2(idx) / 8.0)), ivec2(0), textureSize(height_lod3, 0) - ivec2(1));
					h = texelFetch(height_lod3, li, 0).r;
				}
			}
		}
		VERTEX.y += h / s;
		w.y += h;
	}
	v_world = w;
}

vec3 sample_rot(sampler2D t, vec2 p, float scale, float ang) {
	float c = cos(ang), s = sin(ang);
	return texture(t, mat2(vec2(c, s), vec2(-s, c)) * p / scale).rgb;
}

void fragment() {
	vec2 p = v_world.xz;
#ifdef TERRAIN_HOLES
	if (hole_edge_count > 2 && p.x >= hole_bounds.x && p.y >= hole_bounds.y && p.x <= hole_bounds.z && p.y <= hole_bounds.w) {
		bool inside = false;
		for (int k = 0; k < 32; k++) {
			if (k >= hole_edge_count) {
				break;
			}
			vec4 ed = hole_edges[k];
			if ((ed.y > p.y) != (ed.w > p.y) && p.x < (ed.z - ed.x) * (p.y - ed.y) / (ed.w - ed.y) + ed.x) {
				inside = !inside;
			}
		}
		if (inside) {
			discard;
		}
	}
#endif
	float dist = length(v_world - CAMERA_POSITION_WORLD);

	// ---- macro normal from the height field (independent of the patch LOD -> no lighting pops)
	float e = clamp(dist * 0.0025, 1.0, 24.0);
	float hl = terrain_h(p - vec2(e, 0.0));
	float hr = terrain_h(p + vec2(e, 0.0));
	float hd = terrain_h(p - vec2(0.0, e));
	float hu = terrain_h(p + vec2(0.0, e));
	vec3 n = normalize(vec3(hl - hr, 2.0 * e, hd - hu));
	float slope = 1.0 - n.y;

	// ---- splat weights
	vec4 wts = vec4(1.0, 0.0, 0.0, 0.0);
	float water = 0.0;
	if (has_splat) {
		vec2 suv = (p - splat_origin) / splat_extent;
		if (suv.x > 0.0 && suv.y > 0.0 && suv.x < 1.0 && suv.y < 1.0) {
			wts = texture(splat_map, suv);
			// river / pond bed is encoded as the weight deficit
			water = clamp(1.0 - (wts.r + wts.g + wts.b + wts.a), 0.0, 1.0);
			if (has_lines) {
				// under the vector road/walk meshes (which are drawn near the camera) grass is the ground:
				// move paved/dirt weight back to grass so the 2 m splat never bleeds grey bands beside them.
				// Meshes fade out at 400-650 m; the splat takes the roads over before that.
				float L = texture(splat_lines, suv).r * (1.0 - smoothstep(300.0, 420.0, dist));
				float k = 1.0 - smoothstep(0.0, 0.6, L);
				float moved = (wts.g + wts.b + wts.a) * (1.0 - k);
				wts.gba *= k;
				wts.r += moved;
			}
		}
	}
	// organic edges: perturb the soft splat boundary with small-scale noise, keep the weights normalised
	float edge_n = vnoise(p * 0.9) * 0.5 + vnoise(p * 3.1) * 0.25;
	vec4 sharp = clamp((wts - 0.5) * 2.2 + 0.5 + (edge_n - 0.37) * 0.6 * (1.0 - wts * wts * 0.5), 0.0, 1.0);
	sharp = mix(wts, sharp, clamp(1.0 - dist / 600.0, 0.0, 1.0));
	sharp.r += 0.0001;
	sharp /= (sharp.r + sharp.g + sharp.b + sharp.a);

	// ---- macro variation (no visible tiling from the air)
	float macro = fbm(p * 0.0035);
	float meso = fbm(p * 0.021 + vec2(31.0, 7.0));
	float micro = vnoise(p * 0.37);

	// ---- grass
	vec3 grass;
	if (has_textures) {
		vec3 g1 = sample_rot(grass_albedo, p, 3.3, 0.0);
		vec3 g2 = sample_rot(grass_albedo, p + vec2(13.7, 5.1), 8.9, 1.17);
		vec3 g3 = sample_rot(grass_albedo, p, 27.0, 2.4);
		grass = mix(mix(g1, g2, smoothstep(0.3, 0.7, meso)), g3, 0.25);
		// mipped-out average at distance looks olive; pull it toward a lawn green
		grass = mix(grass, grass * vec3(0.92, 1.0, 0.9), 0.5);
	} else {
		grass = fallback_grass * (0.85 + 0.3 * micro);
	}
	grass *= mix(grass_tint_lush, grass_tint_dry, smoothstep(0.35, 0.75, macro));
	grass *= 0.82 + 0.3 * meso;
	// subtle mowing stripes (10 m bands, axis-aligned like campus lawns), fade with distance
	float stripe = step(0.5, fract(dot(p, vec2(0.0707, 0.0707)) + 0.5 * (macro - 0.5)));
	grass *= 1.0 + 0.045 * (stripe - 0.5) * clamp(1.0 - dist / 400.0, 0.0, 1.0);
	// steep banks: thinner grass / exposed soil
	grass = mix(grass, dirt_color * (0.8 + 0.4 * micro), smoothstep(0.35, 0.65, slope) * 0.6);

	// ---- asphalt / concrete paving / dirt-mulch
	vec3 asphalt = has_textures ? sample_rot(asphalt_albedo, p, 7.0, 0.6) * 0.95 : vec3(0.11, 0.11, 0.115);
	asphalt *= 0.9 + 0.2 * meso;
	vec3 paving = has_textures ? sample_rot(paving_albedo, p, 3.0, 0.0) : vec3(0.48, 0.46, 0.43);
	paving *= 0.9 + 0.15 * meso;
	// woods floor / mulch beds: leaf litter with moss and grass tufts, low contrast (no leopard spots from the air)
	float litter_n = fbm(p * 0.11 + vec2(3.0, 11.0));
	vec3 litter = mix(mulch_color, dirt_color, smoothstep(0.25, 0.85, litter_n));
	vec3 moss = grass * vec3(0.66, 0.72, 0.55);
	vec3 dirt = mix(litter, moss, 0.4 + 0.4 * smoothstep(0.35, 0.8, fbm(p * 0.035 + vec2(7.0, 2.0))));
	dirt *= (0.88 + 0.24 * vnoise(p * 2.7)) * (0.92 + 0.16 * micro);
	// from afar woods read as a slightly darker, cooler green (canopy meshes are culled at distance); kept low
	// contrast with soft noisy variation so untreed woods polygons don't read as dark rectangles from the air
	float far_w = smoothstep(120.0, 600.0, dist);
	vec3 under = grass * mix(vec3(0.78, 0.85, 0.72), vec3(0.88, 0.93, 0.82), fbm(p * 0.006 + vec2(5.0, 1.0)));
	dirt = mix(dirt, under, far_w * 0.88);

	vec3 alb = grass * sharp.r + asphalt * sharp.g + paving * sharp.b + dirt * sharp.a;
	float rough = 0.92 * sharp.r + 0.78 * sharp.g + 0.72 * sharp.b + 0.95 * sharp.a;
	float spec = 0.35 * sharp.r + 0.5 * (sharp.g + sharp.b) + 0.3 * sharp.a;

	// ---- river / pond bed (the walkways worker draws the water surface on top)
	if (water > 0.0) {
		vec3 bed = bed_color * (0.85 + 0.3 * vnoise(p * 0.7)) * (0.9 + 0.2 * meso);
		float wb = smoothstep(0.05, 0.6, water);
		alb = mix(alb, bed, wb);
		rough = mix(rough, 0.35, wb);
		spec = mix(spec, 0.5, wb);
	}

	// ---- countryside: campus grass fades into a farmland patchwork with distance from the campus grid edge
	//      (smooth band, no hard boundary at the near rect; hue stays continuous with the lawn)
	vec2 nmin = near_origin;
	vec2 nmax = near_origin + (near_size - 1.0) * near_spacing;
	vec2 dd = max(nmin - p, p - nmax);
	float edge_d = max(dd.x, dd.y);   // < 0 inside the near grid
	float country = displace ? smoothstep(-260.0, 360.0, edge_d) : 1.0;
	if (country > 0.0) {
		// domain-warped, irregular field cells (no regular quilt), low tint contrast
		vec2 wp = p + (vec2(fbm(p * 0.0021 + vec2(4.0, 9.0)), fbm(p * 0.0021 + vec2(13.0, 1.0))) - 0.5) * 420.0;
		vec2 cell = floor(wp / vec2(430.0, 330.0));
		float f1 = hash12(cell * 1.7 + 0.31);
		float f2 = hash12(cell * 2.3 + 5.17);
		vec3 tint = mix(far_field_a, far_field_b, smoothstep(0.55, 0.95, f1));
		tint *= 0.95 + 0.08 * f2;
		// crop rows inside each field (fade with distance)
		float rows = 0.5 + 0.5 * sin(dot(p, (f2 > 0.5) ? vec2(0.0, 2.4) : vec2(2.4, 0.0)));
		tint *= 1.0 + 0.06 * (rows - 0.5) * clamp(1.0 - dist / 500.0, 0.0, 1.0);
		vec3 field = grass * tint * (0.9 + 0.2 * meso);
		// match the campus lawn exactly at the start of the band
		alb = mix(alb, field, country * (1.0 - sharp.g - sharp.b));
		rough = mix(rough, 0.95, country * 0.5);
	}

	// ---- detail normal (grass), fades out with distance
	vec3 nw = n;
	if (has_textures) {
		vec3 nm = texture(grass_normal, p / 3.3).xyz * 2.0 - 1.0;
		float fade = clamp(1.0 - dist / 120.0, 0.0, 1.0) * sharp.r;
		nw = normalize(n + vec3(nm.x, 0.0, -nm.y) * 0.45 * fade);
	}

	// ---- rain wetness: darker porous surfaces, glossier hard surfaces
	float wet = clamp(global_rain_wetness * wetness_scale, 0.0, 1.0);
	float hard = sharp.g + sharp.b;
	alb *= mix(1.0, 0.78, wet * (0.5 + 0.5 * sharp.r + 0.6 * sharp.a));
	rough = mix(rough, mix(rough, 0.32, hard), wet * smoothstep(0.35, 0.7, vnoise(p * 0.21) + 0.2));

	ALBEDO = clamp(alb, vec3(0.0), vec3(1.0));
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
}
