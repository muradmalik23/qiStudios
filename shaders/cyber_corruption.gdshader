shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float global_corruption_pulse;
global uniform vec4 global_emp_wave;

uniform vec3 chassis_albedo : source_color = vec3(0.11, 0.12, 0.14);
uniform vec3 gold_emission : source_color = vec3(0.95, 0.72, 0.34);
uniform vec3 crimson_emission : source_color = vec3(0.92, 0.22, 0.22);
uniform float corruption_level : hint_range(0.0, 1.0) = 0.75;
uniform float emission_energy : hint_range(1.0, 14.0) = 2.8;
uniform float vertex_pulse_amp : hint_range(0.0, 0.15) = 0.028;
uniform float circuit_scale : hint_range(1.0, 20.0) = 6.0;

varying vec3 v_world_pos;
varying vec3 v_world_normal;
varying float v_pulse;
varying vec4 v_vert_color;

vec3 safe_normalize(vec3 v, vec3 fallback) {
	float len = length(v);
	return (len > 1e-5) ? (v / len) : fallback;
}

vec3 triplanar_weights(vec3 world_n) {
	vec3 n2 = world_n * world_n;
	vec3 n4 = n2 * n2;
	vec3 w = n4 * n4;
	return w / max(w.x + w.y + w.z, 1e-5);
}

float hash21(vec2 p) {
	vec3 p3 = fract(vec3((p + vec2(17.13, 31.71)).xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float value_noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float sd_segment(vec2 p, vec2 a, vec2 b) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float denom = max(dot(ba, ba), 1e-6);
	float h = clamp(dot(pa, ba) / denom, 0.0, 1.0);
	return length(pa - ba * h);
}

vec3 perturb_normal_mikkelsen(vec3 base_n, vec3 dpdx, vec3 dpdy, float dhdx, float dhdy, float scale_m, float max_slope) {
	vec3 r1 = cross(dpdy, base_n);
	vec3 r2 = cross(base_n, dpdx);
	float det = dot(dpdx, r1);
	float abs_det = abs(det);
	float area_bound = length(dpdx) * length(dpdy);
	if (abs_det > 1e-12 && abs_det > 1e-4 * area_bound) {
		vec3 surf_grad = (dhdx * r1 + dhdy * r2) / det;
		vec3 perturb = surf_grad * scale_m;
		float p_len = length(perturb);
		if (p_len > max_slope) {
			perturb *= (max_slope / p_len);
		}
		return safe_normalize(base_n - perturb, base_n);
	}
	return base_n;
}

// Dual-layer edge-consistent Manhattan / 45-degree chamfered PCB bus traces + brushed titanium substrate
// out_circuit: x = centerline core, y = etched channel halo, z = recessed groove depth, w = cell seed
// out_metal:   x = brushed grain [0,1], y = metallic micro-flake [0,1], z = armor plate seam groove [0,1]
void eval_cyber_plane(vec2 uv, out vec4 out_circuit, out vec3 out_metal) {
	// --- Layer 1: Primary precision circuit buses (70% orthogonal / 30% 45-degree chamfered) ---
	vec2 uv1 = uv * 1.55;
	vec2 fw1 = fwidth(uv1);
	float fw1_max = max(fw1.x, fw1.y);
	float aa1 = clamp(fw1_max * 0.72, 0.0025, 0.10);
	float dist_fade1 = 1.0 - smoothstep(0.22, 0.80, fw1_max);

	vec2 uv2 = uv * 3.6 + vec2(4.7, 9.1);
	vec2 fw2 = fwidth(uv2);
	float fw2_max = max(fw2.x, fw2.y);
	float micro_fade = 1.0 - smoothstep(0.08, 0.34, fw2_max);

	vec2 fw_uv = fwidth(uv);
	float fw_uv_max = max(fw_uv.x, fw_uv.y);
	float grain_fade = 1.0 - smoothstep(0.025, 0.16, fw_uv_max);
	float flake_fade = 1.0 - smoothstep(0.012, 0.075, fw_uv_max);

	vec2 id1 = floor(uv1);
	vec2 gv1 = fract(uv1) - 0.5;
	float r1 = hash21(id1);
	float r1_via = hash21(id1 + vec2(11.3, 43.1));

	// Shared-edge hashes guarantee seamless bus continuity across cell borders
	bool has_l = hash21(id1 + vec2(3.1, 17.3)) > 0.44;
	bool has_r = hash21(id1 + vec2(4.1, 17.3)) > 0.44;
	bool has_b = hash21(id1 + vec2(29.7, 5.9)) > 0.44;
	bool has_t = hash21(id1 + vec2(29.7, 6.9)) > 0.44;
	int deg = (has_l ? 1 : 0) + (has_r ? 1 : 0) + (has_b ? 1 : 0) + (has_t ? 1 : 0);

	float d1 = 1.0;
	bool is_l_bend = (deg == 2) && (has_l != has_r) && (has_b != has_t);
	if (is_l_bend && r1 >= 0.70) {
		// 30% precision 45-degree chamfered corner miter
		float sx = has_r ? 1.0 : -1.0;
		float sy = has_t ? 1.0 : -1.0;
		float c = 0.24;
		d1 = min(d1, sd_segment(gv1, vec2(sx * 0.5, 0.0), vec2(sx * c, 0.0)));
		d1 = min(d1, sd_segment(gv1, vec2(sx * c, 0.0), vec2(0.0, sy * c)));
		d1 = min(d1, sd_segment(gv1, vec2(0.0, sy * c), vec2(0.0, sy * 0.5)));
	} else {
		// 70% crisp orthogonal Manhattan bus routing
		if (has_l) {
			d1 = min(d1, sd_segment(gv1, vec2(-0.5, 0.0), vec2(0.0, 0.0)));
		}
		if (has_r) {
			d1 = min(d1, sd_segment(gv1, vec2(0.0, 0.0), vec2(0.5, 0.0)));
		}
		if (has_b) {
			d1 = min(d1, sd_segment(gv1, vec2(0.0, -0.5), vec2(0.0, 0.0)));
		}
		if (has_t) {
			d1 = min(d1, sd_segment(gv1, vec2(0.0, 0.0), vec2(0.0, 0.5)));
		}
	}

	// Precision octagonal micro-via pads at endpoints and selected bus junctions
	bool has_via = (deg == 1) || (deg >= 3 && r1_via > 0.48);
	vec2 ag1 = abs(gv1);
	float oct_d = max(max(ag1.x, ag1.y), (ag1.x + ag1.y) * 0.70710678);
	float d_via_ring = abs(oct_d - 0.050);
	float d_trace = has_via ? min(d1, d_via_ring) : d1;

	float core1 = (1.0 - smoothstep(max(0.018 - aa1, 0.0), 0.018 + aa1, d_trace)) * mix(0.32, 1.0, dist_fade1);
	float halo1 = (1.0 - smoothstep(max(0.058 - aa1 * 1.35, 0.0), 0.058 + aa1 * 1.35, d_trace)) * mix(0.24, 1.0, dist_fade1);
	float groove1 = (1.0 - smoothstep(max(0.048 - aa1, 0.0), 0.074 + aa1, d_trace)) * dist_fade1;
	if (has_via) {
		float drill = smoothstep(0.020, 0.032 + aa1, oct_d);
		core1 *= drill;
		groove1 = max(groove1, (1.0 - smoothstep(max(0.068 - aa1, 0.0), 0.088 + aa1, oct_d)) * dist_fade1);
	}

	// --- Layer 2: Secondary fine PCB micro-traces (fwidth-faded at distance, zero shimmer) ---
	float core2 = 0.0;
	float halo2 = 0.0;
	float groove2 = 0.0;
	float keepout = smoothstep(0.082, 0.145, d1);
	if (micro_fade > 0.001 && keepout > 0.001) {
		float aa2 = clamp(fw2_max * 0.75, 0.004, 0.12);
		vec2 id2 = floor(uv2);
		vec2 gv2 = fract(uv2) - 0.5;
		float r2 = hash21(id2 + vec2(53.7, 19.1));

		bool m_l = hash21(id2 + vec2(7.3, 41.9)) > 0.52;
		bool m_r = hash21(id2 + vec2(8.3, 41.9)) > 0.52;
		bool m_b = hash21(id2 + vec2(61.1, 13.7)) > 0.52;
		bool m_t = hash21(id2 + vec2(61.1, 14.7)) > 0.52;
		int m_deg = (m_l ? 1 : 0) + (m_r ? 1 : 0) + (m_b ? 1 : 0) + (m_t ? 1 : 0);

		float d2 = 1.0;
		bool m_bend = (m_deg == 2) && (m_l != m_r) && (m_b != m_t);
		if (m_bend && r2 >= 0.70) {
			float sx2 = m_r ? 1.0 : -1.0;
			float sy2 = m_t ? 1.0 : -1.0;
			float c2 = 0.22;
			d2 = min(d2, sd_segment(gv2, vec2(sx2 * 0.5, 0.0), vec2(sx2 * c2, 0.0)));
			d2 = min(d2, sd_segment(gv2, vec2(sx2 * c2, 0.0), vec2(0.0, sy2 * c2)));
			d2 = min(d2, sd_segment(gv2, vec2(0.0, sy2 * c2), vec2(0.0, sy2 * 0.5)));
		} else {
			if (m_l) {
				d2 = min(d2, sd_segment(gv2, vec2(-0.5, 0.0), vec2(0.0, 0.0)));
			}
			if (m_r) {
				d2 = min(d2, sd_segment(gv2, vec2(0.0, 0.0), vec2(0.5, 0.0)));
			}
			if (m_b) {
				d2 = min(d2, sd_segment(gv2, vec2(0.0, -0.5), vec2(0.0, 0.0)));
			}
			if (m_t) {
				d2 = min(d2, sd_segment(gv2, vec2(0.0, 0.0), vec2(0.0, 0.5)));
			}
		}
		if (m_deg == 1) {
			vec2 ag2 = abs(gv2);
			float oct2 = max(max(ag2.x, ag2.y), (ag2.x + ag2.y) * 0.70710678);
			d2 = min(d2, abs(oct2 - 0.055));
		}

		float micro_weight = micro_fade * keepout;
		core2 = (1.0 - smoothstep(max(0.022 - aa2, 0.0), 0.022 + aa2, d2)) * micro_weight;
		halo2 = (1.0 - smoothstep(max(0.062 - aa2 * 1.25, 0.0), 0.062 + aa2 * 1.25, d2)) * micro_weight;
		groove2 = (1.0 - smoothstep(max(0.050 - aa2, 0.0), 0.075 + aa2, d2)) * micro_weight;
	}

	// --- Brushed Gunmetal Titanium Substrate, Micro-Flake & Machined Armor Seams ---
	float brush_coarse = value_noise2(vec2(uv.x * 16.0, uv.y * 2.4));
	float brush_fine = value_noise2(vec2(uv.x * 46.0, uv.y * 5.8) + vec2(7.3, 2.1));
	float grain = mix(0.5, brush_coarse * 0.62 + brush_fine * 0.38, grain_fade);

	float flake_raw = hash21(floor(uv * 34.0));
	float flake = smoothstep(0.86, 0.985, flake_raw) * flake_fade;

	vec2 plate_gv = abs(fract(uv * 0.42) - 0.5);
	float plate_edge = min(0.5 - plate_gv.x, 0.5 - plate_gv.y);
	float plate_aa = clamp(fw_uv_max * 0.42 * 0.85, 0.002, 0.05);
	float plate_seam = (1.0 - smoothstep(max(0.008 - plate_aa, 0.0), 0.018 + plate_aa, plate_edge)) * dist_fade1;

	float core_tot = clamp(core1 + core2 * 0.52, 0.0, 1.0);
	float halo_tot = clamp(halo1 + halo2 * 0.42, 0.0, 1.0);
	float groove_tot = clamp(max(groove1, groove2 * 0.55), 0.0, 1.0);

	out_circuit = vec4(core_tot, halo_tot, groove_tot, r1);
	out_metal = vec3(grain, flake, plate_seam);
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float pulse_boost = clamp(global_corruption_pulse, 0.0, 2.0);
	float s = max(0.0, sin(TIME * 3.2 - wp.y * 0.85 + pulse_boost * 3.14159));
	float s2 = s * s;
	float wave = s2 * s2;
	float cl = clamp(corruption_level, 0.0, 1.0);
	float b_mask = mix(0.35, 1.0, clamp(COLOR.b, 0.0, 1.0));
	float disp = wave * max(vertex_pulse_amp, 0.0) * cl * b_mask * (1.0 + 0.55 * pulse_boost);
	VERTEX += NORMAL * disp;

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = safe_normalize(MODEL_NORMAL_MATRIX * NORMAL, vec3(0.0, 1.0, 0.0));
	v_pulse = wave;
	v_vert_color = COLOR;
}

void fragment() {
	vec3 world_n = safe_normalize(v_world_normal, vec3(0.0, 1.0, 0.0));
	vec3 w = triplanar_weights(world_n);

	float safe_scale = max(circuit_scale, 0.1);
	vec4 cx;
	vec4 cy;
	vec4 cz;
	vec3 mx;
	vec3 my;
	vec3 mz;
	eval_cyber_plane(v_world_pos.zy * safe_scale, cx, mx);
	eval_cyber_plane(v_world_pos.xz * safe_scale, cy, my);
	eval_cyber_plane(v_world_pos.xy * safe_scale, cz, mz);

	float core = clamp(cx.x * w.x + cy.x * w.y + cz.x * w.z, 0.0, 1.0);
	float halo = clamp(cx.y * w.x + cy.y * w.y + cz.y * w.z, 0.0, 1.0);
	float groove = clamp(cx.z * w.x + cy.z * w.y + cz.z * w.z, 0.0, 1.0);
	float cell_id = cx.w * w.x + cy.w * w.y + cz.w * w.z;

	float brushed_grain = clamp(mx.x * w.x + my.x * w.y + mz.x * w.z, 0.0, 1.0);
	float micro_flake = clamp(mx.y * w.x + my.y * w.y + mz.y * w.z, 0.0, 1.0);
	float plate_seam = clamp(mx.z * w.x + my.z * w.y + mz.z * w.z, 0.0, 1.0);

	float trace = clamp(halo * 0.65 + core, 0.0, 1.0);

	// Traveling high-speed data packets along circuit buses modulated cleanly by global_corruption_pulse
	float cl = clamp(corruption_level, 0.0, 1.0);
	float pulse_boost = clamp(global_corruption_pulse, 0.0, 2.0);
	float p_phase = TIME * (7.5 + 3.2 * pulse_boost)
		+ v_world_pos.y * 4.2
		+ (v_world_pos.x + v_world_pos.z) * 1.4
		+ cell_id * 12.0
		+ pulse_boost * 2.5;
	float p_raw = clamp(0.5 + 0.5 * sin(p_phase), 0.0, 1.0);
	float p2 = p_raw * p_raw;
	float packet = mix(p2 * p2 * p2, 1.0, clamp(pulse_boost * 0.40, 0.0, 0.60));

	// Zero-leak active_vein (exact 0.0 at corruption_level == 0.0; 100% active at 1.0)
	float active_gate = smoothstep(1.0 - cl, 1.0 - cl + 0.22, cell_id * 0.999 + cl * 0.22) * smoothstep(0.0, 0.04, cl);
	float active_core = core * active_gate;
	float active_halo = halo * active_gate;
	float active_vein = clamp(active_halo * 0.55 + active_core, 0.0, 1.0);

	// Real-time EMP disruption ring: xyz = detonation center, w = ring radius in meters (>= 0.0 active, < 0.0 inactive)
	float emp_hit = 0.0;
	float emp_arc = 0.0;
	if (global_emp_wave.w >= 0.0) {
		float d_radial = distance(v_world_pos, global_emp_wave.xyz) - global_emp_wave.w;
		float d_emp = abs(d_radial);
		float ring = 1.0 - smoothstep(0.0, 4.2, d_emp);
		float leading_arc = 1.0 - smoothstep(0.0, 0.55, abs(d_radial - 0.15));
		float digi_band = step(0.32, hash21(vec2(floor(v_world_pos.y * 18.0), floor(TIME * 32.0))));
		float flicker = 0.76 + 0.24 * sin(TIME * 52.0 + v_world_pos.y * 16.0);
		emp_hit = ring * flicker * (0.82 + 0.18 * digi_band);
		emp_arc = leading_arc * (0.75 + 0.25 * digi_band);
	}

	// Restrained copper/gold/crimson micro-circuit centerline framed by subtle etched halo
	vec3 safe_gold = max(gold_emission, vec3(0.0));
	vec3 safe_crimson = max(crimson_emission, vec3(0.0));
	vec3 glow_col = mix(safe_gold, safe_crimson, clamp(cl * 0.58 + v_pulse * 0.30 + pulse_boost * 0.35, 0.0, 1.0));
	vec3 hdr_core_col = mix(glow_col, vec3(1.0, 0.94, 0.84), clamp(active_core * (0.28 + 0.42 * packet), 0.0, 0.72));

	float safe_energy = max(emission_energy, 0.0);
	float eff_energy = min(safe_energy, 1.5 + max(safe_energy - 1.5, 0.0) * 0.25);
	float halo_energy = active_halo * eff_energy * (0.08 + 0.14 * packet + 0.12 * v_pulse);
	float core_energy = active_core * eff_energy * (0.38 + 0.45 * packet + 0.22 * v_pulse);
	vec3 vein_emit = (glow_col * halo_energy + hdr_core_col * core_energy) * (1.0 + 0.30 * pulse_boost);

	// Crisp electric-cyan EMP shockwave + white-cyan leading arc flash
	vec3 emp_col = mix(vec3(0.18, 0.88, 1.00), vec3(0.84, 0.98, 1.00), clamp(emp_arc * 0.85, 0.0, 1.0));
	float emp_energy = (emp_hit * (0.38 + 1.10 * trace) + emp_arc * (0.85 + 1.00 * trace)) * eff_energy;
	vec3 emp_emit = emp_col * emp_energy;

	// Recessed laser-etched circuit groove + armor seam Mikkelsen normal perturbation
	float height_field = -groove * 0.85 - plate_seam * 0.45 + (brushed_grain - 0.5) * 0.10;
	vec3 dpdx = dFdx(VERTEX);
	vec3 dpdy = dFdy(VERTEX);
	float dhdx = dFdx(height_field);
	float dhdy = dFdy(height_field);
	vec3 base_n = safe_normalize(NORMAL, vec3(0.0, 0.0, 1.0));
	NORMAL = perturb_normal_mikkelsen(base_n, dpdx, dpdy, dhdx, dhdy, 0.022, 3.5);

	// Brushed dark gunmetal titanium substrate with micro-flake specular glints
	vec3 safe_chassis = max(chassis_albedo, vec3(0.0));
	float groove_dark = 1.0 - clamp(groove * 0.45 + plate_seam * 0.35, 0.0, 0.65);
	ALBEDO = safe_chassis * (0.86 + 0.26 * brushed_grain) * groove_dark;
	METALLIC = mix(clamp(0.88 + micro_flake * 0.08, 0.0, 0.96), 0.12, active_vein);
	ROUGHNESS = mix(clamp(0.24 + brushed_grain * 0.16 + plate_seam * 0.12 - micro_flake * 0.06, 0.18, 0.48), 0.18, active_vein);
	SPECULAR = clamp(0.58 + micro_flake * 0.28, 0.0, 0.95);
	AO = mix(0.55, 1.0, clamp(v_vert_color.r, 0.0, 1.0)) * (1.0 - clamp(groove * 0.22 + plate_seam * 0.20, 0.0, 0.38));
	AO_LIGHT_AFFECT = 0.42;
	EMISSION = clamp(vein_emit + emp_emit, vec3(0.0), vec3(4.5));
}
