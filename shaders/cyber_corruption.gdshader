shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

global uniform float global_corruption_pulse;
global uniform vec4 global_emp_wave;

uniform vec3 chassis_albedo : source_color = vec3(0.055, 0.058, 0.068);
uniform vec3 gold_emission : source_color = vec3(1.00, 0.72, 0.11);
uniform vec3 crimson_emission : source_color = vec3(1.00, 0.07, 0.20);
uniform float corruption_level : hint_range(0.0, 1.0) = 0.75;
uniform float emission_energy : hint_range(1.0, 14.0) = 7.5;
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

// Procedural 90-degree / 45-degree PCB circuit trace + connected solder-via SDF
vec2 circuit_pattern(vec2 uv) {
	float aa = clamp(max(fwidth(uv.x), fwidth(uv.y)) * 0.75, 0.004, 0.15);
	vec2 id = floor(uv);
	vec2 gv = fract(uv) - 0.5;
	float rnd = hash21(id);

	if (rnd > 0.5) {
		gv.x = -gv.x;
	}
	float diag = abs(abs(gv.x + gv.y) - 0.5) * 0.70710678;
	float ortho = min(abs(gv.x), abs(gv.y));
	float is_ortho = step(0.65, rnd);
	float d = mix(diag, ortho, is_ortho);

	float trace = 1.0 - smoothstep(max(0.045 - aa, 0.0), 0.045 + aa, d);
	float via = 1.0 - smoothstep(max(0.11 - aa, 0.0), 0.11 + aa, length(gv));
	float node_pad = is_ortho * step(0.55, hash21(id + vec2(7.1, 3.7))) * via;

	return vec2(clamp(trace + node_pad, 0.0, 1.0), rnd);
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
	vec2 cx = circuit_pattern(v_world_pos.zy * safe_scale);
	vec2 cy = circuit_pattern(v_world_pos.xz * safe_scale);
	vec2 cz = circuit_pattern(v_world_pos.xy * safe_scale);
	float trace = cx.x * w.x + cy.x * w.y + cz.x * w.z;
	float cell_id = cx.y * w.x + cy.y * w.y + cz.y * w.z;

	// Traveling data packet along traces modulated cleanly by global_corruption_pulse
	float cl = clamp(corruption_level, 0.0, 1.0);
	float pulse_boost = clamp(global_corruption_pulse, 0.0, 2.0);
	float p_raw = clamp(0.5 + 0.5 * sin(TIME * (7.5 + 3.0 * pulse_boost) + v_world_pos.y * 4.0 + cell_id * 12.0 + pulse_boost * 2.5), 0.0, 1.0);
	float p2 = p_raw * p_raw;
	float packet = mix(p2 * p2 * p2, 1.0, clamp(pulse_boost * 0.40, 0.0, 0.60));

	// Zero-leak active_vein (exact 0.0 at corruption_level == 0.0; 100% active at 1.0)
	float active_vein = trace * smoothstep(1.0 - cl, 1.0 - cl + 0.22, cell_id * 0.999 + cl * 0.22) * smoothstep(0.0, 0.04, cl);

	// Real-time EMP disruption ring: xyz = detonation center, w = ring radius in meters (>= 0.0 active, < 0.0 inactive)
	float emp_hit = 0.0;
	if (global_emp_wave.w >= 0.0) {
		float d_emp = abs(distance(v_world_pos, global_emp_wave.xyz) - global_emp_wave.w);
		float ring = 1.0 - smoothstep(0.0, 4.5, d_emp);
		float flicker = 0.78 + 0.22 * sin(TIME * 48.0 + v_world_pos.y * 14.0);
		emp_hit = ring * flicker;
	}

	vec3 glow_col = mix(gold_emission, crimson_emission, clamp(cl * 0.65 + v_pulse * 0.30 + pulse_boost * 0.35, 0.0, 1.0));
	glow_col = mix(glow_col, vec3(0.20, 0.85, 1.00), clamp(emp_hit * 1.15, 0.0, 1.0));

	float safe_energy = max(emission_energy, 0.0);
	float vein_energy = active_vein * safe_energy * (0.45 + 0.85 * packet + 0.65 * v_pulse) * (1.0 + 0.45 * pulse_boost);
	float emp_energy = emp_hit * safe_energy * (0.35 + 1.45 * trace);

	ALBEDO = chassis_albedo;
	METALLIC = mix(0.88, 0.15, active_vein);
	ROUGHNESS = mix(0.32, 0.18, active_vein);
	AO = mix(0.45, 1.0, clamp(v_vert_color.r, 0.0, 1.0));
	AO_LIGHT_AFFECT = 0.5;
	EMISSION = glow_col * (vein_energy + emp_energy);
}
