shader_type sky;

// Protocol: Boilermaker — Procedural Cyberpunk Midnight Storm-Cloud Sky
// Exact frozen cross-specialist uniform contract (SCOPE.md §3).

uniform vec3 zenith_color : source_color = vec3(0.032, 0.044, 0.068);
uniform vec3 horizon_color : source_color = vec3(0.115, 0.132, 0.162);
uniform vec3 city_glow_color : source_color = vec3(0.56, 0.44, 0.34);
uniform vec3 cloud_dark_color : source_color = vec3(0.052, 0.064, 0.088);
uniform vec3 cloud_lit_color : source_color = vec3(0.19, 0.24, 0.31);
uniform vec3 moon_dir = vec3(-0.42, 0.61, 0.67);
uniform vec3 moon_color : source_color = vec3(0.76, 0.83, 0.92);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.72;
uniform float cloud_speed : hint_range(0.0, 0.2) = 0.016;
uniform float city_glow_intensity : hint_range(0.0, 2.5) = 0.24;
uniform float lightning_flash : hint_range(0.0, 2.0) = 0.0;
uniform float heat_crimson_tint : hint_range(0.0, 1.0) = 0.0;
uniform float sky_energy : hint_range(0.1, 3.0) = 1.00;

const mat2 _FBM_ROT = mat2(vec2(0.80, -0.60), vec2(0.60, 0.80));

float _hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float _hash13(vec3 p3) {
	p3 = fract(p3 * 0.1031);
	p3 += dot(p3, p3.zyx + 31.32);
	return fract((p3.x + p3.y) * p3.z);
}

float _vnoise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = _hash12(i);
	float b = _hash12(i + vec2(1.0, 0.0));
	float c = _hash12(i + vec2(0.0, 1.0));
	float d = _hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float _fbm_storm(vec2 p, float detail_weight) {
	float v = 0.56 * _vnoise2(p);
	p = _FBM_ROT * p * 2.05 + vec2(17.3, 9.2);
	v += 0.29 * _vnoise2(p);
	p = _FBM_ROT * p * 2.07 + vec2(31.7, 13.4);
	v += 0.15 * (0.45 + 0.55 * detail_weight) * _vnoise2(p);
	return clamp(v, 0.0, 1.0);
}

float _sample_thunderhead(vec2 uv, vec2 wind_offset, float detail_weight) {
	vec2 q = uv + wind_offset;
	float w0 = _vnoise2(q * 0.62 + vec2(3.2, 1.7)) - 0.5;
	vec2 warped_p = q * 1.12 + vec2(w0, -w0 * 0.82) * 0.88;
	return _fbm_storm(warped_p, detail_weight);
}

void sky() {
	float dir_len = length(EYEDIR);
	vec3 dir = dir_len > 1e-5 ? (EYEDIR / dir_len) : vec3(0.0, 1.0, 0.0);

	float m_len = length(moon_dir);
	vec3 m_dir = m_len > 1e-5 ? (moon_dir / m_len) : normalize(vec3(-0.42, 0.61, 0.67));

	vec3 safe_zenith = max(zenith_color, vec3(0.0));
	vec3 safe_horizon = max(horizon_color, vec3(0.0));
	vec3 safe_city = max(city_glow_color, vec3(0.0));
	vec3 safe_cloud_dark = max(cloud_dark_color, vec3(0.0));
	vec3 safe_cloud_lit = max(cloud_lit_color, vec3(0.0));
	vec3 safe_moon = max(moon_color, vec3(0.0));

	float safe_cov = clamp(cloud_coverage, 0.0, 1.0);
	float safe_speed = clamp(cloud_speed, 0.0, 0.2);
	float safe_city_int = clamp(city_glow_intensity, 0.0, 2.5);
	float safe_flash = clamp(lightning_flash, 0.0, 2.0);
	float safe_heat = clamp(heat_crimson_tint, 0.0, 1.0);
	float safe_energy = clamp(sky_energy, 0.1, 3.0);

	float elev = dir.y;
	float up = clamp(elev, 0.0, 1.0);
	float down = clamp(-elev, 0.0, 1.0);

	// Midnight vertical dome gradient with rich deep-indigo zenith
	float grad_mid = pow(max(up, 1e-5), 0.38);
	float grad_high = pow(max(up, 1e-5), 1.05);
	vec3 sky_base = mix(safe_horizon * 0.82, safe_zenith * 1.35, grad_mid);
	sky_base = mix(sky_base, safe_zenith * 0.72, grad_high);

	// Tight, tasteful West Lafayette Old Gold urban glow hugging ONLY the very low horizon
	vec2 horiz_dir = dir.xz;
	float horiz_len = length(horiz_dir);
	vec2 az_dir = horiz_len > 1e-5 ? (horiz_dir / horiz_len) : vec2(1.0, 0.0);
	float urban_az = 0.68
		+ 0.20 * clamp(dot(az_dir, normalize(vec2(0.76, 0.65))), -1.0, 1.0)
		+ 0.12 * clamp(dot(az_dir, normalize(vec2(-0.35, 0.94))), -1.0, 1.0);
	urban_az = clamp(urban_az, 0.45, 1.12);

	float city_band_tight = exp(-up * 9.5);
	float city_band_broad = exp(-up * 4.0);
	vec3 city_glow = safe_city * safe_city_int * urban_az * (city_band_tight * 0.26 + city_band_broad * 0.10);

	// Academic Probation 4*/5* Panopticon crimson-amber sky escalation (brooding Midwest storm restraint)
	vec3 heat_crimson = vec3(0.58, 0.070, 0.095);
	float heat_pulse = 0.92 + 0.08 * sin(TIME * 2.1);
	vec3 heat_glow = heat_crimson * safe_heat * heat_pulse * (exp(-up * 4.4) * 0.44 + 0.06);

	// Moon angular proximity & subtle atmospheric Mie scatter
	float moon_dot = clamp(dot(dir, m_dir), 0.0, 1.0);
	float moon_halo_wide = pow(max(moon_dot, 1e-5), 7.0) * 0.18;
	float moon_halo_mid = pow(max(moon_dot, 1e-5), 32.0) * 0.32;

	if (AT_CUBEMAP_PASS) {
		// Smooth cool overcast IBL dome (~0.12-0.22 linear upper hemisphere radiance) for
		// SDFGI sky light, AMBIENT_SOURCE_SKY, and ReflectionProbes without over-brightening visible sky.
		vec3 ibl_col;
		if (elev >= 0.0) {
			float ibl_grad = pow(max(up, 1e-5), 0.55);
			ibl_col = mix(vec3(0.12, 0.145, 0.195), vec3(0.075, 0.098, 0.145), ibl_grad) * 1.12;
			ibl_col += city_glow * 0.22 + safe_moon * (0.18 * moon_halo_wide) + heat_glow * 0.40;
			ibl_col += vec3(0.68, 0.78, 1.00) * safe_flash * (0.26 + 0.20 * (1.0 - up));
		} else {
			vec3 ibl_ground_horizon = vec3(0.095, 0.110, 0.140) + city_glow * 0.18 + heat_glow * 0.30;
			vec3 ibl_ground_nadir = vec3(0.032, 0.034, 0.042);
			ibl_col = mix(ibl_ground_horizon, ibl_ground_nadir, smoothstep(0.0, 0.35, down));
			ibl_col += vec3(0.26, 0.34, 0.48) * safe_flash * (1.0 - down * 0.7) * 0.22;
		}
		COLOR = clamp(ibl_col * safe_energy, vec3(0.0), vec3(64.0));
	} else if (elev < 0.0) {
		// Below-horizon hemisphere (smooth dark wet-slate fallback beneath campus terrain)
		vec3 ground_horizon = sky_base * 0.65 + city_glow * 0.38 + heat_glow * 0.30;
		vec3 ground_nadir = safe_zenith * 0.28 + safe_city * safe_city_int * 0.015;
		vec3 ground_col = mix(ground_horizon, ground_nadir, smoothstep(0.0, 0.42, down));
		ground_col += vec3(0.26, 0.34, 0.48) * safe_flash * (1.0 - down * 0.7) * 0.22;
		COLOR = clamp(ground_col * safe_energy, vec3(0.0), vec3(64.0));
	} else {
		// =========================================================================
		// Main Pass: Volumetric-Style Midnight Storm Clouds + Moon + Subtle Stars
		// =========================================================================
		vec3 sky_col = sky_base + city_glow + heat_glow;
		sky_col += safe_moon * (moon_halo_wide + moon_halo_mid);

		// Crisp lunar disc + subtle lunar maria visible in clear breaks
		float moon_disc = smoothstep(0.9987, 0.99945, moon_dot);
		float moon_corona = pow(max(moon_dot, 1e-5), 260.0) * 0.78;
		if (moon_disc > 0.001) {
			vec3 m_up = abs(m_dir.y) < 0.98 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
			vec3 m_right = normalize(cross(m_up, m_dir));
			vec3 m_ortho_up = cross(m_dir, m_right);
			vec2 m_local = vec2(dot(dir, m_right), dot(dir, m_ortho_up)) * 38.0;
			float maria = 0.80 + 0.20 * _vnoise2(m_local * 1.9 + vec2(2.4, 5.1));
			sky_col += safe_moon * (2.2 * maria * moon_disc);
		}
		sky_col += safe_moon * moon_corona;

		// Subtle pinpoint night stars strictly in clear high-altitude dark zenith rifts
		float star_vis_elev = smoothstep(0.18, 0.55, up) * (1.0 - clamp(moon_halo_mid * 2.2, 0.0, 0.95));
		float star_field = 0.0;
		vec3 star_tint = vec3(0.82, 0.90, 1.0);
		if (star_vis_elev > 0.001) {
			vec3 cell_p = floor(dir * 380.0);
			float h_star = _hash13(cell_p);
			if (h_star > 0.9962) {
				vec3 cell_center = normalize(cell_p + vec3(0.5));
				float angular_d = length(dir - cell_center) * 380.0;
				float sparkle = exp(-angular_d * angular_d * 54.0);
				float twinkle = 0.78 + 0.22 * sin(TIME * (1.4 + fract(h_star * 91.7) * 2.0) + h_star * 412.0);
				float mag = smoothstep(0.9962, 0.9997, h_star);
				star_field = sparkle * twinkle * (0.28 + 0.85 * mag) * star_vis_elev;
				star_tint = mix(vec3(0.76, 0.88, 1.0), vec3(1.0, 0.92, 0.78), fract(h_star * 37.3));
			}
		}

		// Smooth curved dome cloud projection (zero horizon pinching/aliasing)
		float dome_denom = max(elev, 0.0) + 0.22;
		vec2 dome_uv = dir.xz / dome_denom;
		float horizon_mask = smoothstep(0.0, 0.20, elev);
		float detail_fade = smoothstep(0.03, 0.36, elev);

		// Prevailing Indiana storm wind (SW -> NE)
		vec2 wind_dir = vec2(0.84, 0.54);
		float t_drift = TIME * safe_speed;

		// Deck 1: High atmospheric storm haze / wispy cirrus streaks (single-tap ALU-light)
		vec2 cirrus_uv = dome_uv * vec2(0.62, 0.78) + wind_dir * (t_drift * 0.38);
		float cirrus_n = _vnoise2(cirrus_uv * 1.65 + vec2(4.1, -2.8));
		float cirrus_thresh = mix(0.72, 0.34, safe_cov);
		float cirrus_alpha = smoothstep(cirrus_thresh, cirrus_thresh + 0.36, cirrus_n) * 0.38 * horizon_mask;
		vec3 cirrus_col = mix(safe_cloud_dark * 1.35, safe_cloud_lit * 0.92 + safe_moon * 0.16, 0.35 + 0.65 * moon_dot);

		// Deck 2: Broad, soft, photorealistic brooding midnight thunderheads (ZERO contour ribbons!)
		vec2 low_uv = dome_uv * 0.86;
		vec2 low_wind = wind_dir * t_drift;
		float cloud_n = _sample_thunderhead(low_uv, low_wind, detail_fade);

		// Wide soft smoothstep creates lush billowing cloud puffs instead of hard outline contours
		float low_thresh = mix(0.80, 0.26, safe_cov);
		float low_soft = mix(0.36, 0.28, detail_fade);
		float low_density = smoothstep(low_thresh, max(low_thresh + 0.04, min(low_thresh + low_soft, 0.99)), cloud_n);
		float low_alpha = clamp(low_density * horizon_mask * 0.92, 0.0, 0.94);

		// Fast single-tap optical thickness toward moon for broad soft silver-indigo billow illumination
		vec2 moon_xz = m_dir.xz;
		float moon_xz_len = length(moon_xz);
		vec2 moon_step = (moon_xz_len > 1e-5 ? (moon_xz / moon_xz_len) : vec2(-0.53, 0.85)) * 0.22;
		float cloud_toward_moon = _vnoise2((low_uv + low_wind + moon_step) * 1.12);
		float opt_depth = max(cloud_toward_moon - low_thresh + 0.08, 0.0) * 2.2;
		float moon_trans = exp(-opt_depth * 1.65);

		// Soft volumetric shading: dark stormy slate belly -> broad moonlit silver-slate upper billows
		float billow_light = clamp((cloud_n - cloud_toward_moon) * 2.2 + 0.42, 0.0, 1.0) * moon_trans;
		float moon_scatter = pow(max(moon_dot, 1e-5), 4.0) * (1.0 - low_density * 0.55) * moon_trans;
		float core_darkness = smoothstep(0.18, 0.85, low_density);

		vec3 cloud_shadow = mix(safe_cloud_dark * 1.12, safe_cloud_dark * 0.78, core_darkness);
		vec3 cloud_silver = safe_cloud_lit * (0.72 + 0.52 * moon_dot) + safe_moon * (0.28 * moon_scatter);
		vec3 thunder_col = mix(cloud_shadow, cloud_silver, clamp(billow_light * 0.78 + moon_scatter * 0.32, 0.0, 1.0));
		thunder_col += safe_moon * pow(max(moon_dot, 1e-5), 14.0) * (1.0 - low_density * 0.45) * 0.36 * moon_trans;

		// Subtle warm-gray urban underglow STRICTLY on the lowest horizon cloud bellies
		float low_belly = pow(max(1.0 - up, 1e-5), 4.2) * (0.35 + 0.65 * core_darkness) * urban_az;
		vec3 urban_cloud_bounce = safe_city * safe_city_int * low_belly * 0.14;
		vec3 heat_cloud_bounce = heat_crimson * safe_heat * heat_pulse * (0.16 + 0.24 * (1.0 - up)) * (0.45 + 0.55 * core_darkness);
		thunder_col += urban_cloud_bounce + heat_cloud_bounce;

		// Subtle distant intra-cloud sheet-lightning pocket (gated so zero noise runs between flashes!)
		float amb_cycle = fract(TIME * 0.095);
		float amb_d1 = (amb_cycle - 0.82) * 34.0;
		float amb_d2 = (amb_cycle - 0.855) * 46.0;
		float amb_burst = exp(-(amb_d1 * amb_d1)) * 0.50 + exp(-(amb_d2 * amb_d2)) * 0.28;
		float sheet_pulse = 0.0;
		if (amb_burst > 0.005) {
			float cell_anchor = smoothstep(0.55, 0.92, _vnoise2(dome_uv * 0.42 + vec2(1.7, -3.1))) * smoothstep(0.08, 0.35, up);
			sheet_pulse = amb_burst * cell_anchor * smoothstep(0.25, 0.75, low_density) * 0.38;
		}
		vec3 lightning_col = vec3(0.76, 0.88, 1.00);
		thunder_col += lightning_col * (sheet_pulse + safe_flash * (0.50 + 0.45 * billow_light));

		// Composite stars (strictly behind clouds), high cirrus veil, then brooding thunderheads
		float total_cloud_occ = clamp(low_alpha + cirrus_alpha * (1.0 - low_alpha), 0.0, 1.0);
		float clear_sky = clamp(1.0 - total_cloud_occ, 0.0, 1.0);
		sky_col += star_tint * star_field * (clear_sky * clear_sky * clear_sky);
		sky_col = mix(sky_col, cirrus_col, cirrus_alpha);
		sky_col = mix(sky_col, thunder_col, low_alpha);

		// Reactive lightning sky scatter outside cloud banks
		sky_col += lightning_col * safe_flash * (0.18 + 0.22 * exp(-up * 2.4));

		// Layer 3b: Infinite far-horizon West Lafayette / Wabash ridge silhouette + faint town glow
		// Strictly gated to low horizon band (elev < 0.085 rad) -> zero ALU overhead on upper sky.
		if (elev < 0.085) {
			float az = atan(az_dir.y, az_dir.x);
			float u_far = az * 14.3239;
			float b_id = floor(u_far);
			float b_f = fract(u_far);
			float h_bldg = 0.012 + 0.040 * _hash12(vec2(b_id, 7.3)) * step(0.18, _hash12(vec2(b_id, 19.1)));
			float h_crown = 0.008 + 0.026 * _hash12(vec2(floor(u_far * 2.0), 31.7));
			float skyline_h = max(h_bldg, h_crown * smoothstep(0.15, 0.30, b_f) * (1.0 - smoothstep(0.70, 0.85, b_f)));
			float ridge_mask = 1.0 - smoothstep(max(skyline_h - 0.004, 0.001), skyline_h + 0.004, elev);

			vec3 far_sil = (safe_horizon * 0.42 + heat_glow * 0.32) * (0.78 + 0.22 * smoothstep(0.0, 0.055, elev));
			float dot_cell = floor(az * 76.0);
			float dot_f = fract(az * 76.0);
			float dot_occ = smoothstep(0.72, 0.96, _hash12(vec2(dot_cell, 43.9)));
			float dot_dy = (elev - 0.009) * 140.0;
			float dot_dx = (dot_f - 0.5) * 7.5;
			float dot_y = exp(-(dot_dy * dot_dy));
			float dot_x = exp(-(dot_dx * dot_dx));
			far_sil += safe_city * safe_city_int * dot_occ * dot_x * dot_y * 0.85;

			sky_col = mix(sky_col, far_sil, ridge_mask * 0.72);
		}

		// Seamless moody wet-slate horizon mist blend
		vec3 horizon_mist = safe_horizon * 0.80 + city_glow * 0.35 + heat_glow * 0.80;
		float mist_blend = (1.0 - smoothstep(0.0, 0.09, elev)) * 0.82;
		sky_col = mix(sky_col, horizon_mist, mist_blend);

		COLOR = clamp(sky_col * safe_energy, vec3(0.0), vec3(64.0));
	}
}
