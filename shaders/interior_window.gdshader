shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Protocol: Boilermaker — AAA Parallax 3D Interior Mapping Window Shader
// Godot 4.6 Forward+ (Spider-Man / GTA V / Cyberpunk 2077 single-step ray-box + 4x4 room atlas)
// Kept strictly outside MaterialLibrary.get_shader_paths() / validate_all_shaders() (7-shader E2E lock).

global uniform float global_rain_wetness;

uniform sampler2D room_atlas : source_color, filter_linear_mipmap, repeat_disable;
uniform bool use_atlas = true;
uniform bool use_world_grid = false;

// Room dimensions in meters: (width, height, depth) and front-opening centering offset (u_off, v_off)
uniform vec3 room_size_m = vec3(3.95, 3.55, 3.25);
uniform vec2 room_offset_m = vec2(0.55, 0.16);

// Occupancy & realistic Kelvin lighting (strictly grounded per 15:28:10Z realism — ZERO cartoon neon)
uniform float lit_probability : hint_range(0.0, 1.0) = 0.44;
uniform float dim_probability : hint_range(0.0, 1.0) = 0.15;
uniform float cool_lab_bias : hint_range(0.0, 1.0) = 0.12;
uniform float emission_scale : hint_range(0.0, 2.5) = 0.88;

// Blinds / curtains & optional procedural mullions (0.0 on buildings with 3D mullions, 0.85 on dark/skyline)
uniform float blinds_probability : hint_range(0.0, 1.0) = 0.42;
uniform float sub_mullion_strength : hint_range(0.0, 1.0) = 0.0;
uniform vec2 sub_mullion_grid = vec2(2.0, 3.0);

// Exterior glass optics (plate glass F0 = 0.04, dark midnight sky reflection)
uniform float glass_roughness : hint_range(0.02, 0.40) = 0.065;
uniform float glass_reflection_boost : hint_range(0.0, 1.5) = 0.72;
uniform float rain_streak_strength : hint_range(0.0, 1.0) = 0.65;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying vec4 v_vert_color;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len = length(v);
	return (len > 1e-5) ? (v / len) : fallback;
}

vec4 hash43(vec3 p) {
	vec4 p4 = fract(vec4(p.xyzx) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
	p4 += dot(p4, p4.wzxy + 33.33);
	return fract((p4.xxyz + p4.yzzw) * p4.zywx);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3((p + vec2(17.13, 31.71)).xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Analytical 3D room fallback (used ONLY if room_atlas texture is unavailable/unimported)
vec4 eval_procedural_room_fallback(vec3 hit_pos, vec4 h4) {
	float ax = abs(hit_pos.x);
	float ay = abs(hit_pos.y);
	float z = hit_pos.z;
	float edge_xy = 1.0 - smoothstep(0.72, 1.0, max(ax, ay));
	float edge_z = 1.0 - smoothstep(0.70, 1.0, z) * 0.35;
	float corner_ao = mix(0.45, 1.0, edge_xy) * edge_z;

	bool is_ceil = (ay >= ax) && (ay > 0.96) && (hit_pos.y > 0.0);
	bool is_floor = (ay >= ax) && (ay > 0.96) && (hit_pos.y < 0.0);
	bool is_back = (z > 0.96);

	vec3 col = vec3(0.54, 0.46, 0.36);
	float em_w = 0.40;
	if (is_ceil) {
		float d_lamp = max(abs(hit_pos.x), abs(z - 0.52) * 1.6);
		float lamp = 1.0 - smoothstep(0.18, 0.30, d_lamp);
		col = mix(vec3(0.62, 0.56, 0.48), vec3(1.00, 0.94, 0.82), lamp);
		em_w = mix(0.42, 1.00, lamp);
	} else if (is_floor) {
		col = vec3(0.22, 0.17, 0.13);
		em_w = 0.16;
	} else if (is_back) {
		float wainscot = 1.0 - smoothstep(-0.32, -0.26, hit_pos.y);
		float frame_d = max(abs(hit_pos.x - (h4.w - 0.5) * 0.4), abs(hit_pos.y - 0.18) * 1.3);
		float frame = 1.0 - smoothstep(0.22, 0.28, frame_d);
		col = mix(vec3(0.58, 0.50, 0.40), vec3(0.20, 0.14, 0.10), wainscot);
		col = mix(col, vec3(0.32, 0.28, 0.24), frame * 0.65);
		float lamp_pool = exp(-dot(hit_pos.xy - vec2(0.0, 0.65), hit_pos.xy - vec2(0.0, 0.65)) * 1.8);
		col *= (0.65 + 0.55 * lamp_pool);
		em_w = mix(0.28, 0.62, lamp_pool);
	} else {
		float up_grad = clamp(hit_pos.y * 0.5 + 0.5, 0.0, 1.0);
		col = mix(vec3(0.24, 0.19, 0.15), vec3(0.52, 0.45, 0.36), up_grad);
		em_w = mix(0.18, 0.46, up_grad);
	}
	return vec4(col * corner_ao, em_w);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = safe_normalize(MODEL_NORMAL_MATRIX * NORMAL, vec3(0.0, 0.0, 1.0));
	float is_default_white = step(0.995, min(min(COLOR.r, COLOR.g), min(COLOR.b, COLOR.a)));
	v_vert_color = mix(COLOR, vec4(0.95, 0.04, 0.0, 0.35), is_default_white);
}

void fragment() {
	vec3 N_w = safe_normalize(v_world_normal, vec3(0.0, 0.0, 1.0));
	// Orthonormal world-space facade basis: +T_w = right when facing window from outside, +B_w = up
	vec3 up_ref = (abs(N_w.y) < 0.95) ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0);
	vec3 T_w = safe_normalize(cross(up_ref, N_w), vec3(1.0, 0.0, 0.0));
	vec3 B_w = safe_normalize(cross(N_w, T_w), vec3(0.0, 1.0, 0.0));

	// View direction from camera INTO the window surface (zero INV_VIEW_MATRIX in fragment!)
	vec3 cam_to_frag = v_world_pos - CAMERA_POSITION_WORLD;
	vec3 V_dir = safe_normalize(cam_to_frag, -N_w);

	// Unconditional screen-space derivatives (strictly outside branches for SPIR-V / GPU quad safety)
	vec3 fw_wp = fwidth(v_world_pos);
	float fw_p = max(max(fw_wp.x, fw_wp.y), fw_wp.z);

	// Horizontal face guard (window box top/bottom thickness edges & WALC reading lamp tops)
	float is_horiz = smoothstep(0.55, 0.78, abs(N_w.y));
	// Fingerprint for WALC's 8 interior banker's lamp shades (WalcBuilder.gd:912: r=1.0, g=0.0, a=0.85)
	float is_walc_lamp = step(0.99, v_vert_color.r) * (1.0 - step(0.01, v_vert_color.g)) * step(0.80, v_vert_color.a);

	// Safe physical room dimensions
	vec3 r_size = max(room_size_m, vec3(1.0, 1.0, 0.8));

	// Coordinate selection: per-window metric UV (zero split windows!) vs pure world-space grid (skyline)
	vec2 coord_m;
	vec3 window_key_3d;
	if (use_world_grid) {
		coord_m = vec2(dot(v_world_pos, T_w), v_world_pos.y);
		vec2 grid_id = floor((coord_m + room_offset_m) / r_size.xy);
		vec3 wall_plane_id = floor(dot(v_world_pos, N_w) * 0.5 + 0.5) * floor(N_w * 3.0 + 0.5);
		window_key_3d = vec3(grid_id, dot(wall_plane_id, vec3(1.0, 3.0, 7.0)));
	} else {
		coord_m = UV;
		// Exact world-space bottom-left corner of THIS window quad (constant across all pixels of the pane!)
		vec3 win_origin_w = v_world_pos - UV.x * T_w - UV.y * B_w;
		// Only subdivide oversized multi-story windows (> 4.2m: Elliott 8.0m, PMU Great Hall 9.0x6.6m, Armory 28m)
		vec2 multi_bay = floor(max(UV, vec2(0.0)) / vec2(4.20, 4.20));
		window_key_3d = floor(win_origin_w * 2.0 + 0.5)
			+ floor(N_w * 3.0 + 0.5) * 7.0
			+ vec3(multi_bay.x * 13.0, multi_bay.y * 29.0, 0.0);
	}

	// Deterministic 4-channel per-window hash
	vec4 h4 = hash43(window_key_3d);
	vec4 h4_b = hash43(window_key_3d + vec3(19.3, 47.1, 11.7));

	// Room-local entry coordinate on glass plane z = 0: x,y in [-1, +1]
	vec2 local_m = mod(coord_m + room_offset_m, r_size.xy);
	vec2 uv_room = local_m / r_size.xy;
	vec2 p_xy = uv_room * 2.0 - 1.0;

	// Transform world view ray into normalized box space [-1,+1] x [-1,+1] x [0,+1]
	float dx_m = dot(V_dir, T_w);
	float dy_m = dot(V_dir, B_w);
	float dz_m = dot(V_dir, -N_w);
	vec3 rd = vec3((2.0 * dx_m) / r_size.x, (2.0 * dy_m) / r_size.y, dz_m / r_size.z);

	// Grazing-angle & axis-aligned NaN/Inf safe denominator guard
	vec3 rd_safe = vec3(
		(abs(rd.x) > 1e-4) ? rd.x : (rd.x >= 0.0 ? 1e-4 : -1e-4),
		(abs(rd.y) > 1e-4) ? rd.y : (rd.y >= 0.0 ? 1e-4 : -1e-4),
		max(rd.z, 1e-4)
	);

	// Single-step analytical ray-box slab intersection (left/right, floor/ceiling, back wall)
	vec2 wall_sign = vec2(rd_safe.x >= 0.0 ? 1.0 : -1.0, rd_safe.y >= 0.0 ? 1.0 : -1.0);
	vec2 t_xy = (wall_sign - p_xy) / rd_safe.xy;
	float t_z = 1.0 / rd_safe.z;
	float t_hit = max(min(min(t_xy.x, t_xy.y), t_z), 0.0);

	vec3 hit_pos = vec3(p_xy, 0.0) + rd_safe * t_hit;
	hit_pos.xy = clamp(hit_pos.xy, vec2(-1.0), vec2(1.0));
	hit_pos.z = clamp(hit_pos.z, 0.0, 1.0);

	// Continuous 1-point perspective projection (zero wall-corner mipmap seams!)
	// Mirror X on 50% of rooms to double 16 atlas tiles -> 32 distinct interiors
	float mirror_x = (h4_b.x > 0.5) ? -1.0 : 1.0;
	vec2 proj = vec2(hit_pos.x * mirror_x, hit_pos.y) / (1.0 + hit_pos.z);
	vec2 tile_uv = vec2(proj.x * 0.5 + 0.5, 0.5 - proj.y * 0.5);

	// Unconditional mip gradients strictly inside a single 4x4 cell (zero cross-tile atlas bleed!)
	vec2 grad_x = clamp(dFdx(tile_uv) * 0.241, vec2(-0.042), vec2(0.042));
	vec2 grad_y = clamp(dFdy(tile_uv) * 0.241, vec2(-0.042), vec2(0.042));

	// Select room tile from 4x4 atlas: rows 0..2 warm academic/offices/library/stair, row 3 engineering/CS labs
	float is_cool_room = step(1.0 - clamp(cool_lab_bias, 0.0, 1.0), h4.w);
	float tile_idx_f = (is_cool_room > 0.5)
		? (12.0 + floor(h4.y * 3.999))
		: floor(h4.y * 11.999);
	float tile_col = mod(tile_idx_f, 4.0);
	float tile_row = floor(tile_idx_f * 0.25);

	vec2 pad_uv = mix(vec2(0.018), vec2(0.982), clamp(tile_uv, vec2(0.0), vec2(1.0)));
	vec2 atlas_uv = (vec2(tile_col, tile_row) + pad_uv) * 0.25;

	vec4 room_tex = use_atlas
		? textureGrad(room_atlas, atlas_uv, grad_x, grad_y)
		: eval_procedural_room_fallback(hit_pos, h4);
	vec3 room_rgb = max(room_tex.rgb, vec3(0.0));
	float fixture_em = clamp(room_tex.a, 0.0, 1.0);

	// Occupancy mix: lit (~44%), dim evening desk-lamp (~15%), dark reflective night (~41%)
	float lit_p = clamp(lit_probability, 0.0, 1.0);
	float dim_p = clamp(dim_probability, 0.0, max(1.0 - lit_p, 0.0));
	float is_lit = step(h4.x, lit_p);
	float is_dim = (1.0 - is_lit) * step(h4.x, lit_p + dim_p);

	// Natural Kelvin color grading (2650K tungsten -> 3250K warm-white; 4500K-4900K muted lab white — ZERO neon!)
	vec3 k_warm_lo = vec3(1.00, 0.72, 0.42);
	vec3 k_warm_hi = vec3(0.99, 0.85, 0.64);
	vec3 k_cool_lab = vec3(0.84, 0.90, 0.96);
	vec3 warm_tint = mix(k_warm_lo, k_warm_hi, h4.z);
	vec3 room_tint = mix(warm_tint, k_cool_lab, is_cool_room);

	// Subtle per-room luminance variation so neighboring lit windows never look uniform
	float room_var = mix(0.68, 1.18, h4_b.y);
	float lit_energy = (0.50 + 0.95 * fixture_em) * room_var;
	float dim_energy = (0.12 + 0.34 * fixture_em) * mix(0.75, 1.10, h4_b.y);
	float standby_led = smoothstep(0.86, 0.98, fixture_em) * step(0.72, h4_b.z) * 0.14;
	vec3 dark_interior = room_rgb * vec3(0.032, 0.042, 0.058) + vec3(0.18, 0.24, 0.28) * standby_led;

	vec3 interior_col = mix(dark_interior, room_rgb * room_tint * dim_energy, is_dim);
	interior_col = mix(interior_col, room_rgb * room_tint * lit_energy, is_lit);

	// --- Layer 1: Recessed Parallax Venetian Blinds & Side Curtain Drapes (z = 0.09m, fwidth-AA) ---
	vec2 blind_shift = vec2(dx_m, dy_m) * (0.09 / max(dz_m, 0.18));
	vec2 blind_m = coord_m + blind_shift;
	float fw_by = fwidth(coord_m.y);
	float slat_aa = 1.0 - smoothstep(0.012, 0.042, fw_by);

	float has_blinds = step(1.0 - clamp(blinds_probability, 0.0, 1.0), h4_b.w);
	float blind_drop_v = mix(0.38, 0.78, fract(h4_b.w * 5.17));
	float in_blind_zone = smoothstep(blind_drop_v - 0.025, blind_drop_v + 0.015, uv_room.y) * has_blinds;
	float slat_wave = 0.5 + 0.5 * sin(blind_m.y * 138.0 + h4.z * 6.28318);
	float slat_closed = smoothstep(0.28, 0.72, slat_wave);
	float blind_occ = in_blind_zone * mix(0.54, slat_closed * 0.82, slat_aa);
	vec3 blind_lit_col = mix(vec3(0.04, 0.045, 0.055), room_tint * 0.42, clamp(is_lit + is_dim * 0.45, 0.0, 1.0));
	interior_col = mix(interior_col, blind_lit_col, blind_occ * 0.78);

	// Subtle recessed interior window-jamb AO near edges of room opening
	vec2 edge_d = min(uv_room, 1.0 - uv_room);
	float jamb_ao = smoothstep(0.0, 0.075, min(edge_d.x, edge_d.y));
	interior_col *= mix(0.68, 1.0, jamb_ao);

	// --- Layer 2: Optional fwidth()-Filtered Sub-Mullions (for Bell Tower dark lancets / skyline) ---
	vec2 m_grid = max(sub_mullion_grid, vec2(1.0));
	vec2 m_uv = uv_room * m_grid;
	vec2 fw_m = fwidth(m_uv);
	float mullion_mask = 0.0;
	if (sub_mullion_strength > 0.01) {
		vec2 m_frac = abs(fract(m_uv) - 0.5);
		vec2 m_edge = 0.5 - m_frac;
		float bar_half = 0.035;
		float aa_mx = max(fw_m.x * 0.85, 0.002);
		float aa_my = max(fw_m.y * 0.85, 0.002);
		float mx = 1.0 - smoothstep(max(bar_half - aa_mx, 0.0), bar_half + aa_mx, m_edge.x);
		float my = 1.0 - smoothstep(max(bar_half - aa_my, 0.0), bar_half + aa_my, m_edge.y);
		float m_fade = 1.0 - smoothstep(0.18, 0.55, max(fw_m.x, fw_m.y));
		mullion_mask = clamp(max(mx, my) * m_fade * clamp(sub_mullion_strength, 0.0, 1.0), 0.0, 1.0);
	}

	// --- Layer 3: Exterior Wet Glass Rain Rivulets (distance-gated < ~25m) & Fresnel Optics ---
	float rain_w = clamp(global_rain_wetness, 0.0, 1.0);
	float rain_fade = (1.0 - smoothstep(0.008, 0.038, fw_p)) * rain_w * clamp(rain_streak_strength, 0.0, 1.0);
	vec2 rain_tilt = vec2(0.0);
	float rain_streak = 0.0;
	if (rain_fade > 0.01) {
		vec2 rp = vec2(coord_m.x * 13.5, coord_m.y * 1.85 + TIME * 1.45);
		float r0 = value_noise2(rp);
		float rx = value_noise2(rp + vec2(0.12, 0.0));
		float ry = value_noise2(rp + vec2(0.0, 0.12));
		rain_streak = smoothstep(0.56, 0.88, r0) * rain_fade;
		rain_tilt = vec2(r0 - rx, r0 - ry) * (0.32 * rain_fade);
	}

	// Perturb exterior glass normal gently with rain streaks (view-space NORMAL for PBR + world glass_n_w for Fresnel)
	vec3 glass_n_w = safe_normalize(N_w + T_w * rain_tilt.x + B_w * rain_tilt.y, N_w);
	vec3 base_view_n = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));
	vec3 T_v = safe_normalize((VIEW_MATRIX * vec4(T_w, 0.0)).xyz, vec3(1.0, 0.0, 0.0));
	vec3 B_v = safe_normalize((VIEW_MATRIX * vec4(B_w, 0.0)).xyz, vec3(0.0, 1.0, 0.0));
	NORMAL = safe_normalize(base_view_n + T_v * rain_tilt.x + B_v * rain_tilt.y, base_view_n);

	// Physically grounded Schlick Fresnel (architectural plate glass IOR 1.52 -> F0 = 0.04)
	float ndotv = clamp(dot(glass_n_w, -V_dir), 0.0, 1.0);
	float fresnel = 0.04 + 0.96 * pow(max(1.0 - ndotv, 1e-5), 5.0);

	// Grounded nocturnal storm-sky reflection fallback (matches storm_sky.gdshader palette!)
	vec3 R_w = reflect(V_dir, glass_n_w);
	float r_up = clamp(R_w.y, 0.0, 1.0);
	vec3 sky_refl = mix(
		vec3(0.105, 0.128, 0.165),
		vec3(0.032, 0.044, 0.072),
		pow(max(r_up, 1e-5), 0.55)
	);
	sky_refl += vec3(0.32, 0.24, 0.16) * exp(-abs(R_w.y) * 8.5) * 0.24;
	sky_refl *= (1.0 + rain_streak * 0.45);

	// Physical Fresnel transmission: interior dims naturally at steep grazing angles as exterior sky dominates
	float interior_trans = 1.0 - fresnel * 0.72;
	vec3 glass_emission = interior_col * interior_trans * max(emission_scale, 0.0);
	float refl_mask = mix(1.0, 0.45, is_lit);
	glass_emission += sky_refl * fresnel * max(glass_reflection_boost, 0.0) * refl_mask;

	// Apply optional sub-mullions (dark anodized frame occludes interior & lowers gloss)
	glass_emission *= (1.0 - mullion_mask);

	// Horizontal face / WALC interior banker's lamp fallback (smooth, warm frosted glass, zero singularity)
	float flat_fallback = clamp(max(is_horiz, is_walc_lamp), 0.0, 1.0);
	vec3 warm_frosted = vec3(0.92, 0.72, 0.42) * max(emission_scale, 0.0) * 0.72;
	glass_emission = mix(glass_emission, warm_frosted, flat_fallback);

	// Final physically-grounded PBR outputs (dark dielectric glass so SSR / ReflectionProbes read cleanly!)
	vec3 glass_albedo = mix(vec3(0.018, 0.024, 0.032), vec3(0.055, 0.058, 0.064), mullion_mask);
	ALBEDO = mix(glass_albedo, vec3(0.24, 0.19, 0.13), flat_fallback);
	METALLIC = mix(0.0, 0.65, mullion_mask);
	float wet_rough = clamp(glass_roughness * mix(1.0, 0.68, rain_w) - rain_streak * 0.025, 0.03, 0.40);
	ROUGHNESS = mix(mix(wet_rough, 0.36, mullion_mask), 0.24, flat_fallback);
	SPECULAR = mix(0.56, 0.45, mullion_mask);
	AO = mix(0.85, 1.0, clamp(v_vert_color.r, 0.0, 1.0));
	AO_LIGHT_AFFECT = 0.25;
	EMISSION = clamp(glass_emission, vec3(0.0), vec3(2.1));
}
