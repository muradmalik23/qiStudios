shader_type sky;

// Protocol: Boilermaker — Rainy Blue-Hour Overcast Dusk HDRI & Procedural Storm Sky
// Exact frozen cross-specialist uniform contract (SCOPE.md §3.3).

global uniform float global_rain_wetness;

uniform vec3 zenith_color : source_color = vec3(0.105, 0.155, 0.255);
uniform vec3 horizon_color : source_color = vec3(0.285, 0.345, 0.435);
uniform vec3 city_glow_color : source_color = vec3(0.68, 0.50, 0.34);
uniform vec3 cloud_dark_color : source_color = vec3(0.145, 0.185, 0.255);
uniform vec3 cloud_lit_color : source_color = vec3(0.38, 0.45, 0.56);
uniform vec3 moon_dir = vec3(-0.42, 0.61, 0.67);
uniform vec3 moon_color : source_color = vec3(0.80, 0.87, 0.96);
uniform float cloud_coverage : hint_range(0.0, 1.0) = 0.78;
uniform float cloud_speed : hint_range(0.0, 0.2) = 0.016;
uniform float city_glow_intensity : hint_range(0.0, 2.5) = 0.28;
uniform float lightning_flash : hint_range(0.0, 2.0) = 0.0;
uniform float heat_crimson_tint : hint_range(0.0, 1.0) = 0.0;
uniform float sky_energy : hint_range(0.1, 3.0) = 1.05;

// Linear 360-degree equirectangular overcast dusk HDRI (NO : source_color — linear .hdr!)
uniform sampler2D hdri_tex : filter_linear_mipmap, repeat_enable;
uniform bool use_hdri = false;
uniform float hdri_exposure : hint_range(0.05, 4.0) = 0.56;
uniform float hdri_rotation : hint_range(-3.14159, 3.14159) = 0.35;
uniform vec3 hdri_tint : source_color = vec3(0.76, 0.87, 1.04);
uniform float hdri_ibl_boost : hint_range(0.2, 3.0) = 1.35;
uniform float cloud_drift_overlay : hint_range(0.0, 1.0) = 0.22;
// 0 in daylight, 1 at night (driven by WeatherTimeController; MAP terrain worker)
uniform float star_visibility : hint_range(0.0, 1.0) = 1.0;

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

// max of an 8-tap ring 6 texels out (the panorama has no mips): a pixel brighter than every ring tap is an
// isolated point (baked star); cloud gradients/edges always have a ring tap at least as bright, so they survive
vec3 _sample_hdri_neighbours(vec3 dir, float rot_rad, float exposure, vec3 tint) {
	float ca = cos(rot_rad);
	float sa = sin(rot_rad);
	vec3 rdir = vec3(dir.x * ca - dir.z * sa, dir.y, dir.x * sa + dir.z * ca);
	vec2 r_xz = vec2(rdir.x, -rdir.z);
	float u = dot(r_xz, r_xz) > 1e-10 ? fract(atan(rdir.x, -rdir.z) / (2.0 * PI) + 0.5) : 0.0;
	float v = clamp(acos(clamp(rdir.y, -1.0, 1.0)) / PI, 0.002, 0.998);
	vec2 ts = max(vec2(textureSize(hdri_tex, 0)), vec2(1.0));
	// keep the ring ~round in angle: widen u by 1/sin(theta) away from the horizon
	vec2 o = vec2(6.0 / ts.x / max(sin(v * PI), 0.25), 6.0 / ts.y);
	vec3 m = vec3(0.0);
	for (int k = 0; k < 8; k++) {
		float a = float(k) * (PI * 0.25);
		vec2 uv = vec2(u + cos(a) * o.x, clamp(v + sin(a) * o.y, 0.002, 0.998));
		m = max(m, textureLod(hdri_tex, uv, 0.0).rgb);
	}
	return clamp(m, vec3(0.0), vec3(64.0)) * exposure * tint;
}

vec3 _sample_hdri_sky(vec3 dir, float rot_rad, float lod_lvl, float exposure, vec3 tint) {
	float ca = cos(rot_rad);
	float sa = sin(rot_rad);
	vec3 rdir = vec3(dir.x * ca - dir.z * sa, dir.y, dir.x * sa + dir.z * ca);
	vec2 r_xz = vec2(rdir.x, -rdir.z);
	float u = dot(r_xz, r_xz) > 1e-10 ? fract(atan(rdir.x, -rdir.z) / (2.0 * PI) + 0.5) : 0.0;
	float v = clamp(acos(clamp(rdir.y, -1.0, 1.0)) / PI, 0.002, 0.998);
	vec3 raw_rad = clamp(textureLod(hdri_tex, vec2(u, v), lod_lvl).rgb, vec3(0.0), vec3(64.0));
	return raw_rad * exposure * tint;
}

vec3 _apply_far_skyline(vec3 sky_col, float elev, vec2 az_dir, vec3 safe_horizon, vec3 safe_city, float safe_city_int, vec3 heat_glow, float blend_strength) {
	// MAP team: the campus now has real far terrain to the horizon, so instead of box "city" silhouettes this
	// paints a very low, soft, distant tree-line + ground-haze band (no hard edges), plus a faint urban glow.
	float safe_elev = max(elev, 0.0);
	float az = atan(az_dir.y, az_dir.x);
	// seamless azimuth noise (sample on a circle so there is no seam at +-PI)
	vec2 ring = vec2(cos(az), sin(az));
	float crowns = _vnoise2(ring * 38.0 + vec2(5.3, 1.1)) * 0.6 + _vnoise2(ring * 97.0 + vec2(2.7, 8.9)) * 0.4;
	float woods = smoothstep(0.30, 0.75, _vnoise2(ring * 6.0 + vec2(11.0, 3.0)));
	float line_h = 0.0025 + 0.0045 * woods * (0.55 + 0.45 * crowns);
	float ridge_mask = 1.0 - smoothstep(line_h - 0.0025, line_h + 0.0035, safe_elev);
	// tree line colour: slightly darker than the horizon haze, fades into it (aerial perspective)
	vec3 far_sil = mix(safe_horizon * 0.80, safe_horizon, 0.35) + heat_glow * 0.12;
	vec3 col = mix(sky_col, far_sil, ridge_mask * blend_strength * 0.55);
	// soft haze band just above the horizon + faint warm urban glow (subtle at night, never a hard band)
	float haze = exp(-safe_elev * 38.0);
	col = mix(col, safe_horizon, haze * 0.18 * blend_strength);
	col += safe_city * safe_city_int * 0.10 * exp(-safe_elev * 60.0) * (0.6 + 0.4 * woods);
	return col;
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
	float safe_rain = clamp(global_rain_wetness, 0.0, 1.0);
	float safe_hdri_exp = clamp(hdri_exposure, 0.05, 4.0);
	vec3 safe_hdri_tint = max(hdri_tint, vec3(0.0));
	float safe_ibl_boost = clamp(hdri_ibl_boost, 0.2, 3.0);
	float safe_drift = clamp(cloud_drift_overlay, 0.0, 1.0);

	float elev = dir.y;
	float up = clamp(elev, 0.0, 1.0);
	float down = clamp(-elev, 0.0, 1.0);

	// Lifted rainy blue-hour dusk vertical dome gradient
	float grad_mid = pow(max(up, 1e-5), 0.42);
	float grad_high = pow(max(up, 1e-5), 1.05);
	vec3 sky_base = mix(safe_horizon * 0.88, safe_zenith * 1.25, grad_mid);
	sky_base = mix(sky_base, safe_zenith * 0.85, grad_high);

	// Tight, tasteful West Lafayette warm 2900K urban glow hugging ONLY the very low horizon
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
	float moon_halo_wide = pow(max(moon_dot, 1e-5), 7.0) * 0.16;
	float moon_halo_mid = pow(max(moon_dot, 1e-5), 32.0) * 0.26;

	// Lifted wet-slate lower hemisphere ground bounce (prevents HDRI ground clutter in puddles & lifts underside IBL)
	float down_t = smoothstep(0.0, 0.38, down);
	vec3 ibl_ground = mix(vec3(0.16, 0.19, 0.24), vec3(0.085, 0.095, 0.118), down_t);
	ibl_ground += city_glow * 0.18 + heat_glow * 0.30;
	ibl_ground += vec3(0.28, 0.36, 0.52) * safe_flash * (1.0 - down * 0.65) * 0.24;

	if (AT_CUBEMAP_PASS) {
		// Lifted Rainy Blue-Hour Overcast IBL Dome for SDFGI, AMBIENT_SOURCE_SKY, and ReflectionProbes.
		// Pre-filtered HDRI (mip 2.5, clamped <= 3.0 against fireflies) smoothly crossfaded across
		// elev in [-0.04, 0.04] into soft wet-slate ground hemisphere.
		vec3 ibl_col = ibl_ground;
		if (elev > -0.04) {
			vec3 upper_ibl;
			if (use_hdri) {
				vec3 sample_dir = normalize(vec3(dir.x, max(dir.y, 0.015), dir.z));
				upper_ibl = _sample_hdri_sky(sample_dir, hdri_rotation, 2.5, safe_hdri_exp, safe_hdri_tint) * safe_ibl_boost;
				upper_ibl = min(upper_ibl, vec3(3.0));
				upper_ibl += city_glow * 0.22 + safe_moon * (0.14 * moon_halo_wide) + heat_glow * 0.40;
				upper_ibl += vec3(0.68, 0.78, 1.00) * safe_flash * (0.26 + 0.20 * (1.0 - up));
			} else {
				float ibl_grad = pow(max(up, 1e-5), 0.55);
				upper_ibl = mix(vec3(0.30, 0.37, 0.48), vec3(0.18, 0.25, 0.38), ibl_grad) * 1.15;
				upper_ibl += city_glow * 0.22 + safe_moon * (0.18 * moon_halo_wide) + heat_glow * 0.40;
				upper_ibl += vec3(0.68, 0.78, 1.00) * safe_flash * (0.26 + 0.20 * (1.0 - up));
			}
			float hemi_t = smoothstep(-0.04, 0.04, elev);
			ibl_col = mix(ibl_ground, upper_ibl, hemi_t);
		}
		COLOR = clamp(ibl_col * safe_energy, vec3(0.0), vec3(64.0));
	} else if (elev <= -0.02) {
		// Below-horizon wet-slate campus ground hemisphere (zero HDRI ground leakage into reflections)
		vec3 ground_horizon = mix(safe_horizon * 0.72, vec3(0.16, 0.19, 0.24), 0.38) + city_glow * 0.36 + heat_glow * 0.30;
		vec3 ground_nadir = mix(safe_zenith * 0.42, vec3(0.085, 0.095, 0.118), 0.52) + safe_city * safe_city_int * 0.015;
		vec3 ground_col = mix(ground_horizon, ground_nadir, smoothstep(0.0, 0.42, down));
		ground_col += vec3(0.28, 0.36, 0.52) * safe_flash * (1.0 - down * 0.7) * 0.24;
		COLOR = clamp(ground_col * safe_energy, vec3(0.0), vec3(64.0));
	} else if (use_hdri) {
		// =========================================================================
		// Main Visual Pass (HDRI): 4K Overcast Blue-Hour Dusk Panorama + Live Storm FX
		// =========================================================================
		vec3 sky_sample_dir = normalize(vec3(dir.x, max(dir.y, 0.004), dir.z));
		vec3 sky_col = _sample_hdri_sky(sky_sample_dir, hdri_rotation, 0.0, safe_hdri_exp, safe_hdri_tint);
		// the blue-hour panorama has baked-in stars: in daylight clamp point highlights to the brightest ring tap
		// (stars are 1-5 texel peaks; cloud structure always has a ring tap as bright). star_visibility is driven by WTC.
		float hdri_day = 1.0 - clamp(star_visibility, 0.0, 1.0);
		if (hdri_day > 0.001) {
			vec3 sky_nb = _sample_hdri_neighbours(sky_sample_dir, hdri_rotation, safe_hdri_exp, safe_hdri_tint);
			sky_col = mix(sky_col, min(sky_col, sky_nb * 1.02), hdri_day);
		}

		// Subtle animated drifting rain clouds modulated by cloud_coverage & global_rain_wetness
		float drift_strength = safe_drift * (0.45 + 0.55 * safe_cov) * (0.65 + 0.35 * safe_rain);
		float billow_light_h = 0.48;
		if (drift_strength > 0.001 && elev > 0.0) {
			float dome_denom = max(elev, 0.0) + 0.24;
			vec2 dome_uv = dir.xz / dome_denom;
			float horizon_mask = smoothstep(0.0, 0.18, elev);
			float detail_fade = smoothstep(0.03, 0.34, elev);
			vec2 wind_dir = vec2(0.84, 0.54);
			float t_drift = TIME * safe_speed;

			float cloud_n = _sample_thunderhead(dome_uv * 0.82, wind_dir * t_drift, detail_fade);
			float c_thresh = mix(0.68, 0.30, safe_cov);
			float c_density = smoothstep(c_thresh, max(c_thresh + 0.04, min(c_thresh + 0.34, 0.99)), cloud_n);
			billow_light_h = clamp(0.36 + 0.46 * smoothstep(0.24, 0.80, cloud_n) + 0.20 * moon_dot, 0.0, 1.0);

			vec3 drift_col = mix(safe_cloud_dark, safe_cloud_lit, billow_light_h);
			drift_col = mix(drift_col, sky_col * 0.74 + safe_cloud_dark * 0.32, 0.36);
			float drift_alpha = clamp(c_density * horizon_mask * drift_strength, 0.0, 0.65);
			sky_col = mix(sky_col, drift_col, drift_alpha);
		}

		// West Lafayette low-horizon 2900K urban glow + 5-star heat crimson escalation
		sky_col += city_glow * 0.92 + heat_glow;

		// Gated distant intra-cloud sheet lightning + Wabash storm double-strike flashes
		float amb_cycle = fract(TIME * 0.095);
		float amb_d1 = (amb_cycle - 0.82) * 34.0;
		float amb_d2 = (amb_cycle - 0.855) * 46.0;
		float amb_burst = exp(-(amb_d1 * amb_d1)) * 0.42 + exp(-(amb_d2 * amb_d2)) * 0.24;
		float sheet_pulse = 0.0;
		if (amb_burst > 0.005 && elev > 0.02) {
			vec2 dome_uv_l = dir.xz / (max(elev, 0.0) + 0.24);
			float cell_anchor = smoothstep(0.55, 0.92, _vnoise2(dome_uv_l * 0.42 + vec2(1.7, -3.1))) * smoothstep(0.08, 0.35, up);
			sheet_pulse = amb_burst * cell_anchor * (0.45 + 0.55 * safe_cov) * 0.34;
		}
		vec3 lightning_col = vec3(0.76, 0.88, 1.00);
		sky_col += lightning_col * (sheet_pulse + safe_flash * (0.28 + 0.34 * billow_light_h + 0.20 * exp(-up * 2.4)));

		// Far-horizon West Lafayette / Wabash ridge silhouette + faint town glow (elev < 0.085)
		if (elev < 0.085) {
			sky_col = _apply_far_skyline(sky_col, elev, az_dir, safe_horizon, safe_city, safe_city_int, heat_glow, 0.65);
		}

		// Seamless blue-hour far-horizon mist + smooth wet-slate ground crossfade for elev < 0.02
		vec3 horizon_mist = mix(safe_horizon * 0.84, sky_col, 0.32) + city_glow * 0.35 + heat_glow * 0.72;
		float mist_blend = (1.0 - smoothstep(0.0, 0.085, max(elev, 0.0))) * 0.76;
		sky_col = mix(sky_col, horizon_mist, mist_blend);

		vec3 ground_horizon = mix(safe_horizon * 0.72, vec3(0.16, 0.19, 0.24), 0.38) + city_glow * 0.36 + heat_glow * 0.30;
		vec3 ground_nadir = mix(safe_zenith * 0.42, vec3(0.085, 0.095, 0.118), 0.52) + safe_city * safe_city_int * 0.015;
		vec3 ground_col = mix(ground_horizon, ground_nadir, smoothstep(0.0, 0.42, down));
		ground_col += vec3(0.28, 0.36, 0.52) * safe_flash * (1.0 - down * 0.7) * 0.24;
		sky_col = mix(ground_col, sky_col, smoothstep(-0.02, 0.02, elev));

		COLOR = clamp(sky_col * safe_energy, vec3(0.0), vec3(64.0));
	} else {
		// =========================================================================
		// Main Visual Pass (Procedural Fallback): Rainy Blue-Hour Overcast Storm Sky
		// =========================================================================
		vec3 sky_col = sky_base + city_glow + heat_glow;
		sky_col += safe_moon * (moon_halo_wide + moon_halo_mid);

		// Softened lunar disc + maria visible through high cloud breaks
		float moon_disc = smoothstep(0.9987, 0.99945, moon_dot);
		float moon_corona = pow(max(moon_dot, 1e-5), 260.0) * 0.65;
		if (moon_disc > 0.001) {
			vec3 m_up = abs(m_dir.y) < 0.98 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
			vec3 m_right = normalize(cross(m_up, m_dir));
			vec3 m_ortho_up = cross(m_dir, m_right);
			vec2 m_local = vec2(dot(dir, m_right), dot(dir, m_ortho_up)) * 38.0;
			float maria = 0.80 + 0.20 * _vnoise2(m_local * 1.9 + vec2(2.4, 5.1));
			sky_col += safe_moon * (1.9 * maria * moon_disc);
		}
		sky_col += safe_moon * moon_corona;

		// Faint dusk stars strictly in clear high-altitude zenith breaks
		float star_vis_elev = smoothstep(0.24, 0.62, up) * (1.0 - clamp(moon_halo_mid * 2.2, 0.0, 0.95)) * clamp(star_visibility, 0.0, 1.0);
		float star_field = 0.0;
		vec3 star_tint = vec3(0.82, 0.90, 1.0);
		if (star_vis_elev > 0.001) {
			vec3 cell_p = floor(dir * 380.0);
			float h_star = _hash13(cell_p);
			if (h_star > 0.9965) {
				vec3 cell_center = normalize(cell_p + vec3(0.5));
				float angular_d = length(dir - cell_center) * 380.0;
				float sparkle = exp(-angular_d * angular_d * 54.0);
				float twinkle = 0.78 + 0.22 * sin(TIME * (1.4 + fract(h_star * 91.7) * 2.0) + h_star * 412.0);
				float mag = smoothstep(0.9965, 0.9997, h_star);
				star_field = sparkle * twinkle * (0.20 + 0.62 * mag) * star_vis_elev;
				star_tint = mix(vec3(0.76, 0.88, 1.0), vec3(1.0, 0.92, 0.78), fract(h_star * 37.3));
			}
		}

		// Smooth curved dome cloud projection (zero horizon pinching/aliasing)
		float safe_elev = max(elev, 0.0);
		float dome_denom = safe_elev + 0.22;
		vec2 dome_uv = dir.xz / dome_denom;
		float horizon_mask = smoothstep(0.0, 0.20, safe_elev);
		float detail_fade = smoothstep(0.03, 0.36, safe_elev);

		// Prevailing Indiana storm wind (SW -> NE)
		vec2 wind_dir = vec2(0.84, 0.54);
		float t_drift = TIME * safe_speed;

		// Deck 1: High atmospheric overcast haze / wispy cirrus veil (single-tap ALU-light)
		vec2 cirrus_uv = dome_uv * vec2(0.62, 0.78) + wind_dir * (t_drift * 0.38);
		float cirrus_n = _vnoise2(cirrus_uv * 1.65 + vec2(4.1, -2.8));
		float cirrus_thresh = mix(0.72, 0.34, safe_cov);
		float cirrus_alpha = smoothstep(cirrus_thresh, cirrus_thresh + 0.36, cirrus_n) * 0.38 * horizon_mask;
		vec3 cirrus_col = mix(safe_cloud_dark * 1.25, safe_cloud_lit * 0.96 + safe_moon * 0.14, 0.35 + 0.65 * moon_dot);

		// Deck 2: Broad, soft overcast blue-hour rain clouds (ZERO contour ribbons!)
		vec2 low_uv = dome_uv * 0.86;
		vec2 low_wind = wind_dir * t_drift;
		float cloud_n = _sample_thunderhead(low_uv, low_wind, detail_fade);

		float low_thresh = mix(0.80, 0.26, safe_cov);
		float low_soft = mix(0.36, 0.28, detail_fade);
		float low_density = smoothstep(low_thresh, max(low_thresh + 0.04, min(low_thresh + low_soft, 0.99)), cloud_n);
		float low_alpha = clamp(low_density * horizon_mask * 0.92, 0.0, 0.94);

		// Fast single-tap optical thickness toward twilight key for soft silver-blue billows
		vec2 moon_xz = m_dir.xz;
		float moon_xz_len = length(moon_xz);
		vec2 moon_step = (moon_xz_len > 1e-5 ? (moon_xz / moon_xz_len) : vec2(-0.53, 0.85)) * 0.22;
		float cloud_toward_moon = _vnoise2((low_uv + low_wind + moon_step) * 1.12);
		float opt_depth = max(cloud_toward_moon - low_thresh + 0.08, 0.0) * 2.2;
		float moon_trans = exp(-opt_depth * 1.65);

		float billow_light = clamp((cloud_n - cloud_toward_moon) * 2.2 + 0.42, 0.0, 1.0) * moon_trans;
		float moon_scatter = pow(max(moon_dot, 1e-5), 4.0) * (1.0 - low_density * 0.55) * moon_trans;
		float core_darkness = smoothstep(0.18, 0.85, low_density);

		vec3 cloud_shadow = mix(safe_cloud_dark * 1.12, safe_cloud_dark * 0.82, core_darkness);
		vec3 cloud_silver = safe_cloud_lit * (0.76 + 0.44 * moon_dot) + safe_moon * (0.24 * moon_scatter);
		vec3 thunder_col = mix(cloud_shadow, cloud_silver, clamp(billow_light * 0.78 + moon_scatter * 0.32, 0.0, 1.0));
		thunder_col += safe_moon * pow(max(moon_dot, 1e-5), 14.0) * (1.0 - low_density * 0.45) * 0.32 * moon_trans;

		// Subtle warm urban underglow STRICTLY on the lowest horizon cloud bellies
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

		// Composite stars (strictly behind clouds), high cirrus veil, then overcast rain clouds
		float total_cloud_occ = clamp(low_alpha + cirrus_alpha * (1.0 - low_alpha), 0.0, 1.0);
		float clear_sky = clamp(1.0 - total_cloud_occ, 0.0, 1.0);
		sky_col += star_tint * star_field * (clear_sky * clear_sky * clear_sky);
		sky_col = mix(sky_col, cirrus_col, cirrus_alpha);
		sky_col = mix(sky_col, thunder_col, low_alpha);

		// Reactive lightning sky scatter outside cloud banks
		sky_col += lightning_col * safe_flash * (0.18 + 0.22 * exp(-up * 2.4));

		// Layer 3b: Infinite far-horizon West Lafayette / Wabash ridge silhouette + faint town glow
		if (elev < 0.085) {
			sky_col = _apply_far_skyline(sky_col, elev, az_dir, safe_horizon, safe_city, safe_city_int, heat_glow, 0.72);
		}

		// Seamless rainy blue-hour horizon mist + smooth wet-slate ground crossfade for elev < 0.02
		vec3 horizon_mist = safe_horizon * 0.84 + city_glow * 0.35 + heat_glow * 0.80;
		float mist_blend = (1.0 - smoothstep(0.0, 0.085, safe_elev)) * 0.80;
		sky_col = mix(sky_col, horizon_mist, mist_blend);

		vec3 ground_horizon = mix(safe_horizon * 0.72, vec3(0.16, 0.19, 0.24), 0.38) + city_glow * 0.36 + heat_glow * 0.30;
		vec3 ground_nadir = mix(safe_zenith * 0.42, vec3(0.085, 0.095, 0.118), 0.52) + safe_city * safe_city_int * 0.015;
		vec3 ground_col = mix(ground_horizon, ground_nadir, smoothstep(0.0, 0.42, down));
		ground_col += vec3(0.28, 0.36, 0.52) * safe_flash * (1.0 - down * 0.7) * 0.24;
		sky_col = mix(ground_col, sky_col, smoothstep(-0.02, 0.02, elev));

		COLOR = clamp(sky_col * safe_energy, vec3(0.0), vec3(64.0));
	}
}
