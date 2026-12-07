extends RefCounted
## Static visual builders shared by all enemies/bosses (cosmetic only, local to each peer).
## Owned by the Enemies VFX/mesh artist. Keep signatures stable: EnemyProjectiles.gd and enemy scripts call these.
## Every builder returns a Node3D NOT yet in the tree; animation is driven by the returned node's
## metadata + EnemyProjectiles._process (or by the caller).

static var _mat_cache: Dictionary = {}


## Unshaded additive-ish emissive material (cached per color + flags).
static func neon_material(color: Color, energy: float = 3.0, transparent: bool = false) -> StandardMaterial3D:
	var key: String = "%s|%.2f|%s" % [color.to_html(true), energy, transparent]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	if transparent:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.no_depth_test = false
	_mat_cache[key] = m
	return m


## Lit metal/paint material with optional emission.
static func hull_material(color: Color, metallic: float = 0.6, roughness: float = 0.4, emission: Color = Color.BLACK, emission_energy: float = 0.0) -> StandardMaterial3D:
	var key: String = "hull|%s|%.2f|%.2f|%s|%.2f" % [color.to_html(true), metallic, roughness, emission.to_html(false), emission_energy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emission_energy
	_mat_cache[key] = m
	return m


## Projectile visual. kind: &"bolt" (elongated plasma), &"shell" (glowing ball), &"rocket", &"slag", &"water".
static func make_projectile(kind: StringName, color: Color, size: float) -> Node3D:
	var root := Node3D.new()
	root.name = "EnemyShot"
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	match kind:
		&"bolt":
			var cap := CapsuleMesh.new()
			cap.radius = 0.06 * size
			cap.height = 0.7 * size
			cap.radial_segments = 8
			cap.rings = 2
			mi.mesh = cap
			mi.rotation.x = PI * 0.5  # capsule along -Z after look_at
		&"rocket":
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.05 * size
			cyl.bottom_radius = 0.09 * size
			cyl.height = 0.6 * size
			cyl.radial_segments = 8
			mi.mesh = cyl
			mi.rotation.x = PI * 0.5
		_:
			var sph := SphereMesh.new()
			sph.radius = 0.18 * size
			sph.height = 0.36 * size
			sph.radial_segments = 10
			sph.rings = 6
			mi.mesh = sph
	mi.material_override = neon_material(color, 4.0)
	root.add_child(mi)
	# Soft halo
	var halo := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.32 * size
	hs.height = 0.64 * size
	hs.radial_segments = 8
	hs.rings = 4
	halo.mesh = hs
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.material_override = neon_material(Color(color.r, color.g, color.b, 0.25), 2.0, true)
	root.add_child(halo)
	return root


## Ground danger circle: faint outer disk + bright rim + inner fill that grows to the rim over `duration`
## (fill reaching the rim == impact moment). Animated via meta "t0"/"dur" by EnemyProjectiles.
## Daylight-readable: dark contrast outline + hot rim + hazard stripes + a countdown arc (shader "Decal").
## Callers may either scale the "Fill" child (legacy) or call set_telegraph_progress(node, k) (preferred: arc sweep
## + filling disk + end-flash; hides the legacy Fill).
static func make_circle_telegraph(radius: float, color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "TelegraphCircle"
	var r: float = maxf(0.2, radius)
	var decal := MeshInstance3D.new()
	decal.name = "Decal"
	var pm := PlaneMesh.new()
	pm.size = Vector2(r * 2.0, r * 2.0)
	decal.mesh = pm
	decal.position = Vector3(0.0, 0.02, 0.0)
	decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = _get_shader(&"telegraph_circle")
	sm.set_shader_parameter(&"color", color)
	sm.set_shader_parameter(&"progress", -1.0)
	sm.set_shader_parameter(&"rim_frac", clampf(0.16 / r, 0.025, 0.2))
	sm.set_shader_parameter(&"stripe_density", maxf(2.0, r * 1.6))
	decal.material_override = sm
	root.add_child(decal)
	var fill := MeshInstance3D.new()
	fill.name = "Fill"
	var fm := CylinderMesh.new()
	fm.top_radius = r
	fm.bottom_radius = r
	fm.height = 0.03
	fm.radial_segments = 40
	fm.rings = 1
	fill.mesh = fm
	fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fill.material_override = neon_material(Color(color.r, color.g, color.b, 0.35), 2.5, true)
	fill.scale = Vector3(0.01, 1.0, 0.01)
	root.add_child(fill)
	root.set_meta(&"radius", r)
	return root


## Drive a circle telegraph built by make_circle_telegraph: k = 0..1 (1 == impact). Safe on any node.
static func set_telegraph_progress(telegraph: Node, k: float) -> void:
	if telegraph == null or not is_instance_valid(telegraph):
		return
	var kk: float = clampf(k, 0.0, 1.0)
	var decal: MeshInstance3D = telegraph.get_node_or_null(^"Decal") as MeshInstance3D
	if decal != null and decal.material_override is ShaderMaterial:
		(decal.material_override as ShaderMaterial).set_shader_parameter(&"progress", kk)
		var fill: Node3D = telegraph.get_node_or_null(^"Fill") as Node3D
		if fill != null:
			fill.visible = false
	else:
		var fill2: Node3D = telegraph.get_node_or_null(^"Fill") as Node3D
		if fill2 != null:
			fill2.scale = Vector3(maxf(0.01, kk), 1.0, maxf(0.01, kk))


## Thin glowing beam from origin along -Z, length 1 (caller scales Z by length). width in meters.
static func make_beam(color: Color, width: float) -> Node3D:
	var root := Node3D.new()
	root.name = "Beam"
	var mi := MeshInstance3D.new()
	mi.name = "Core"
	var bm := BoxMesh.new()
	bm.size = Vector3(width, width, 1.0)
	mi.mesh = bm
	mi.position = Vector3(0.0, 0.0, -0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.material_override = neon_material(color, 5.0)
	root.add_child(mi)
	var glow := MeshInstance3D.new()
	glow.name = "Glow"
	var gm := BoxMesh.new()
	gm.size = Vector3(width * 3.0, width * 3.0, 1.0)
	glow.mesh = gm
	glow.position = Vector3(0.0, 0.0, -0.5)
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.material_override = neon_material(Color(color.r, color.g, color.b, 0.22), 2.0, true)
	root.add_child(glow)
	return root


## Explosion: bright core + expanding shell. Animated by EnemyProjectiles (meta "t0","dur","radius").
static func make_explosion(radius: float, color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Explosion"
	var core := MeshInstance3D.new()
	core.name = "Core"
	var cm := SphereMesh.new()
	cm.radius = 1.0
	cm.height = 2.0
	cm.radial_segments = 16
	cm.rings = 8
	core.mesh = cm
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.material_override = neon_material(Color(1.0, 0.95, 0.8, 0.9), 6.0, true)
	core.scale = Vector3.ONE * radius * 0.25
	root.add_child(core)
	var shell := MeshInstance3D.new()
	shell.name = "Shell"
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 16
	sm.rings = 8
	shell.mesh = sm
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var smat := StandardMaterial3D.new()
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(color.r, color.g, color.b, 0.55)
	smat.emission_enabled = true
	smat.emission = color
	smat.emission_energy_multiplier = 3.0
	smat.cull_mode = BaseMaterial3D.CULL_DISABLED
	shell.material_override = smat
	shell.scale = Vector3.ONE * radius * 0.3
	root.add_child(shell)
	var light := OmniLight3D.new()
	light.name = "Flash"
	light.light_color = color
	light.light_energy = 6.0
	light.omni_range = radius * 2.5
	light.shadow_enabled = false
	root.add_child(light)
	# Impacts big enough to matter get a spark spray + a whiff of smoke (cheap one-shot particles).
	if radius >= 0.9:
		var sparks: GeometryInstance3D = make_spark_burst(int(clampf(10.0 * radius, 10.0, 40.0)), color.lerp(Color(1.0, 0.9, 0.6), 0.5), 5.0 * sqrt(radius))
		root.add_child(sparks)
		var smoke: GeometryInstance3D = make_smoke_puff(int(clampf(3.0 * radius, 3.0, 10.0)), radius * 0.8, 1.2)
		root.add_child(smoke)
	return root


## One piece of scrap debris (small dark metal chunk with a hot emissive edge).
static func make_scrap_piece(size: float, hot_color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(randf_range(0.6, 1.4), randf_range(0.3, 0.8), randf_range(0.6, 1.4)) * size * 0.22
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if randf() < 0.35:
		mi.material_override = neon_material(hot_color, 3.0)
	else:
		mi.material_override = hull_material(Color(0.16, 0.17, 0.19), 0.8, 0.45)
	return mi


## Translucent hex-ish shield bubble (TA-Bot, boss shields). Caller scales.
static func make_shield_bubble(radius: float, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 24
	sm.rings = 12
	mi.mesh = sm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_color = Color(color.r, color.g, color.b, 0.16)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 1.4
	m.rim_enabled = true
	m.rim = 1.0
	m.rim_tint = 0.2
	mi.material_override = m
	return mi


## Holographic barrier wall (boss arenas): translucent neon panel with scrolling-looking rim bars.
static func make_holo_wall(width: float, height: float, color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "HoloWall"
	var panel := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(width, height)
	panel.mesh = qm
	panel.position = Vector3(0.0, height * 0.5, 0.0)
	panel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	panel.material_override = neon_material(Color(color.r, color.g, color.b, 0.2), 1.6, true)
	root.add_child(panel)
	for i: int in range(3):
		var bar := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(width, 0.06, 0.06)
		bar.mesh = bm
		bar.position = Vector3(0.0, height * (0.05 + 0.45 * float(i)), 0.0)
		bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bar.material_override = neon_material(color, 5.0)
		root.add_child(bar)
	return root



# ==============================================================================
# v2 additions (VFX artist). Everything below is additive; existing signatures above are frozen.
# All builders are headless-safe (dummy RenderingServer): they only create resources/nodes.
# ==============================================================================

static var _tex_cache: Dictionary = {}
static var _shader_cache: Dictionary = {}
static var _misc_cache: Dictionary = {}

const HEAT_LEVELS: int = 8


## True when running without a real renderer (headless tests / dedicated server).
static func is_headless() -> bool:
	return DisplayServer.get_name() == "headless"


## Drop cached materials/shaders/textures (tests call this before quit to avoid RID-leak noise).
static func clear_caches() -> void:
	_mat_cache.clear()
	_tex_cache.clear()
	_shader_cache.clear()
	_misc_cache.clear()


## Compatibility renderer -> CPUParticles3D (GPU particles are slower / limited there).
static func use_cpu_particles() -> bool:
	if _misc_cache.has(&"cpu_particles"):
		return bool(_misc_cache[&"cpu_particles"])
	var cpu: bool = false
	if RenderingServer.has_method(&"get_current_rendering_method"):
		var m: String = String(RenderingServer.call(&"get_current_rendering_method"))
		cpu = m == "gl_compatibility"
	_misc_cache[&"cpu_particles"] = cpu
	return cpu


# ------------------------------------------------------------------ shared resources
static func _get_shader(id: StringName) -> Shader:
	if _shader_cache.has(id):
		return _shader_cache[id]
	var sh := Shader.new()
	sh.code = _shader_code(id)
	_shader_cache[id] = sh
	return sh


static func _shader_code(id: StringName) -> String:
	match id:
		&"telegraph_circle":
			return """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled, fog_disabled;
uniform vec4 color : source_color = vec4(1.0, 0.12, 0.08, 1.0);
uniform float progress = -1.0;
uniform float rim_frac = 0.06;
uniform float stripe_density = 3.0;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) { discard; }
	float aa = max(fwidth(r) * 1.5, 0.002);
	float has_prog = step(0.0, progress);
	float k = clamp(progress, 0.0, 1.0);
	float rim_in = 1.0 - rim_frac;
	float rim = smoothstep(rim_in - aa, rim_in, r);
	float ol_in = rim_in - rim_frac * 0.9;
	float outline = smoothstep(ol_in - aa, ol_in, r) * (1.0 - rim);
	float band_out = ol_in;
	float band_in = band_out - rim_frac * 1.4;
	float band = smoothstep(band_in - aa, band_in, r) * (1.0 - smoothstep(band_out - aa, band_out, r));
	float ang = fract(atan(p.x, p.y) / 6.2831853 + 0.5);
	float arc = band * step(ang, k) * has_prog;
	float track = band * (1.0 - step(ang, k)) * has_prog;
	float fr = k * band_in;
	float fill = (1.0 - smoothstep(fr - aa, fr, r)) * has_prog;
	float front = has_prog * smoothstep(fr - rim_frac * 0.9, fr, r) * (1.0 - smoothstep(fr, fr + aa, r));
	float stripes = step(0.5, fract((p.x + p.y) * stripe_density * 0.5 + TIME * 0.6));
	float pulse = 0.5 + 0.5 * sin(TIME * mix(6.0, 24.0, k));
	float flash = has_prog * step(0.85, k) * (0.5 + 0.5 * sin(TIME * 42.0));
	vec3 hot = color.rgb * (2.0 + 1.4 * pulse);
	vec3 col = color.rgb * 1.2;
	float a = mix(0.18, 0.34, stripes);
	col = mix(col, color.rgb * 1.5, fill); a = max(a, fill * 0.45);
	col = mix(col, hot, front); a = max(a, front * 0.95);
	col = mix(col, vec3(0.03, 0.0, 0.0), outline); a = max(a, outline * 0.85);
	col = mix(col, color.rgb * 0.35, track); a = max(a, track * 0.6);
	col = mix(col, hot, arc); a = max(a, arc);
	col = mix(col, hot * 1.3, rim); a = max(a, rim);
	col = mix(col, vec3(3.0, 2.8, 2.6), flash * max(rim, arc) * 0.7);
	ALBEDO = col;
	ALPHA = clamp(a + flash * 0.2, 0.0, 1.0);
}
"""
		&"shock_ring":
			return """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled, fog_disabled;
uniform vec4 color : source_color = vec4(1.0, 0.6, 0.2, 1.0);
uniform float intensity = 1.0;
uniform float thickness = 0.14;
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float peak = 1.0 - thickness * 0.35;
	float ring = smoothstep(1.0 - thickness, peak, r) * (1.0 - smoothstep(peak, 1.0, r));
	float haze = (1.0 - smoothstep(0.0, 1.0, r)) * 0.12 * step(r, 1.0);
	float v = (ring + haze) * intensity;
	ALBEDO = color.rgb * v * 3.0;
	ALPHA = clamp(v, 0.0, 1.0);
}
"""
		&"shield_hex":
			return """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled, fog_disabled;
uniform vec4 color : source_color = vec4(0.3, 0.8, 1.0, 1.0);
uniform float hex_scale = 10.0;
uniform float intensity = 1.0;
uniform float hit_flash = 0.0;
float hex_dist(vec2 p) { p = abs(p); return max(dot(p, normalize(vec2(1.0, 1.732))), p.x); }
vec4 hex_coords(vec2 uv) {
	vec2 rr = vec2(1.0, 1.732);
	vec2 h = rr * 0.5;
	vec2 a = mod(uv, rr) - h;
	vec2 b = mod(uv - h, rr) - h;
	vec2 gv = dot(a, a) < dot(b, b) ? a : b;
	return vec4(gv, uv - gv);
}
void fragment() {
	vec4 hc = hex_coords(UV * vec2(2.0, 1.0) * hex_scale);
	float d = hex_dist(hc.xy);
	float edge = smoothstep(0.40, 0.49, d);
	float fres = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 2.5);
	float shimmer = 0.5 + 0.5 * sin(TIME * 2.2 + hc.z * 1.7 + hc.w * 2.3);
	float a = (edge * (0.30 + 0.45 * shimmer) + fres * 0.9 + 0.04) * intensity + hit_flash * 0.7;
	ALBEDO = color.rgb * a * 2.0;
	ALPHA = clamp(a * color.a, 0.0, 1.0);
}
"""
		&"holo_panel":
			return """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled, fog_disabled;
uniform vec4 color : source_color = vec4(0.2, 0.9, 1.0, 1.0);
uniform float intensity = 1.0;
uniform vec2 aspect = vec2(1.0, 1.0);
void fragment() {
	vec2 uv = UV;
	vec2 e = vec2(0.035) / aspect;
	float edge = max(max(1.0 - smoothstep(0.0, e.x, uv.x), smoothstep(1.0 - e.x, 1.0, uv.x)),
		max(1.0 - smoothstep(0.0, e.y, uv.y), smoothstep(1.0 - e.y, 1.0, uv.y)));
	float scan = 0.65 + 0.35 * step(0.5, fract(uv.y * 70.0 * aspect.y - TIME * 2.0));
	float grid = max(step(0.965, fract(uv.x * 8.0 * aspect.x)), step(0.965, fract(uv.y * 8.0 * aspect.y)));
	float sweep_p = fract(TIME * 0.3);
	float sweep = smoothstep(0.08, 0.0, abs(uv.y - sweep_p));
	float flicker = 0.9 + 0.1 * sin(TIME * 37.0) * sin(TIME * 13.0);
	float a = (0.16 * scan + 0.22 * grid + 0.9 * edge + 0.35 * sweep) * flicker * intensity;
	ALBEDO = color.rgb * (1.2 + 1.8 * edge) * a;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""
		&"light_cone":
			return """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, shadows_disabled, fog_disabled;
uniform vec4 color : source_color = vec4(1.0, 0.95, 0.8, 1.0);
uniform float intensity = 1.0;
uniform float height = 1.0;
uniform float streaks = 0.0;
varying vec3 lp;
void vertex() { lp = VERTEX; }
void fragment() {
	float along = clamp(0.5 - lp.y / max(height, 0.001), 0.0, 1.0);
	float f = clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0);
	float soft = pow(f, 1.6);
	float fade = pow(1.0 - along, 1.3) * smoothstep(0.0, 0.06, along);
	float s = 1.0;
	if (streaks > 0.0) {
		float ang = atan(lp.x, lp.z);
		float lines = pow(0.5 + 0.5 * sin(ang * 9.0 + along * 5.0), 5.0);
		float sc = fract(along * 3.0 - TIME * 2.4);
		float band = smoothstep(0.0, 0.25, sc) * (1.0 - smoothstep(0.25, 1.0, sc));
		s = mix(1.0, 0.25 + 1.6 * lines * band, streaks);
	}
	float a = soft * fade * s * intensity * color.a;
	ALBEDO = color.rgb * a * 1.6;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""
		&"warning_stripes":
			return """shader_type spatial;
uniform vec4 color_a : source_color = vec4(1.0, 0.78, 0.05, 1.0);
uniform vec4 color_b : source_color = vec4(0.04, 0.04, 0.05, 1.0);
uniform float stripe_width = 0.25;
uniform float glow = 0.6;
uniform float scroll = 0.0;
varying vec3 opos;
void vertex() { opos = VERTEX; }
void fragment() {
	float s = step(0.5, fract((opos.x + opos.y + opos.z) / max(stripe_width * 2.0, 0.001) + TIME * scroll));
	ALBEDO = mix(color_b.rgb, color_a.rgb, s);
	ROUGHNESS = 0.55;
	METALLIC = 0.15;
	EMISSION = color_a.rgb * s * glow;
}
"""
	return "shader_type spatial;\nrender_mode unshaded;\nvoid fragment() { ALBEDO = vec3(1.0, 0.0, 1.0); }\n"


## Soft particle sprite textures (generated once, 64x64): &"puff" (noisy cloud), &"dot" (soft round).
static func particle_texture(kind: StringName = &"puff") -> Texture2D:
	if _tex_cache.has(kind):
		return _tex_cache[kind]
	var n: int = 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 4242
	noise.frequency = 0.08
	noise.fractal_octaves = 3
	for y: int in range(n):
		for x: int in range(n):
			var u: float = (float(x) + 0.5) / float(n) * 2.0 - 1.0
			var v: float = (float(y) + 0.5) / float(n) * 2.0 - 1.0
			var r: float = sqrt(u * u + v * v)
			var a: float = 0.0
			var lum: float = 1.0
			if kind == &"dot":
				a = clampf(1.0 - r, 0.0, 1.0)
				a = a * a
			else:
				var nz: float = noise.get_noise_2d(float(x), float(y)) * 0.5 + 0.5
				a = clampf(1.0 - r * (0.7 + 0.6 * nz), 0.0, 1.0)
				a = smoothstep(0.0, 0.75, a)
				lum = 0.7 + 0.3 * nz
			img.set_pixel(x, y, Color(lum, lum, lum, a))
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[kind] = tex
	return tex


static func _curve_tex(points: Array) -> CurveTexture:
	var c := Curve.new()
	c.max_value = 4.0
	for p: Vector2 in points:
		c.add_point(p)
	var ct := CurveTexture.new()
	ct.curve = c
	return ct


static func _grad_tex(offsets: PackedFloat32Array, colors: PackedColorArray) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = offsets
	g.colors = colors
	var gt := GradientTexture1D.new()
	gt.gradient = g
	gt.use_hdr = true
	return gt


static func _sprite_material(tex_kind: StringName, additive: bool, billboard: bool) -> StandardMaterial3D:
	var key: String = "sprite|%s|%s|%s" % [tex_kind, additive, billboard]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = particle_texture(tex_kind)
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.billboard_keep_scale = true
	_mat_cache[key] = m
	return m


## One-shot particle node (GPUParticles3D, or CPUParticles3D on the Compatibility renderer). Emits on enter.
static func make_particles(pname: String, amount: int, lifetime: float, pm: ParticleProcessMaterial, mesh: Mesh,
		extent: float = 6.0, explosiveness: float = 1.0) -> GeometryInstance3D:
	var gp := GPUParticles3D.new()
	gp.name = pname
	gp.amount = maxi(1, amount)
	gp.lifetime = maxf(0.05, lifetime)
	gp.one_shot = true
	gp.explosiveness = clampf(explosiveness, 0.0, 1.0)
	gp.randomness = 0.25
	gp.fixed_fps = 60
	gp.local_coords = false
	gp.process_material = pm
	gp.draw_pass_1 = mesh
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ex: float = maxf(1.0, extent)
	gp.visibility_aabb = AABB(Vector3.ONE * -ex, Vector3.ONE * ex * 2.0)
	gp.emitting = true
	if use_cpu_particles():
		var cp := CPUParticles3D.new()
		cp.convert_from_particles(gp)
		cp.name = pname
		cp.one_shot = true
		cp.local_coords = false
		cp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if gp.transform_align != GPUParticles3D.TRANSFORM_ALIGN_DISABLED:
			cp.particle_flag_align_y = true
		cp.emitting = true
		gp.free()
		return cp
	return gp


## Rolling fireball puffs (additive, HDR white->orange->deep red). k ~ blast radius in meters.
static func make_fireball(k: float, tint: Color = Color(1.0, 0.45, 0.1), amount: int = 18) -> GeometryInstance3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.3 * k
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 180.0
	pm.initial_velocity_min = 1.2 * k
	pm.initial_velocity_max = 4.2 * k
	pm.gravity = Vector3(0.0, 1.8 * k, 0.0)
	pm.damping_min = 4.0 * k
	pm.damping_max = 7.0 * k
	pm.scale_min = 0.9 * k
	pm.scale_max = 1.8 * k
	pm.scale_curve = _curve_tex([Vector2(0.0, 0.3), Vector2(0.18, 1.0), Vector2(1.0, 0.75)])
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -60.0
	pm.angular_velocity_max = 60.0
	pm.lifetime_randomness = 0.35
	var hot: Color = Color(1.0, 0.55, 0.15).lerp(tint, 0.35)
	pm.color_ramp = _grad_tex(
		PackedFloat32Array([0.0, 0.12, 0.35, 0.7, 1.0]),
		PackedColorArray([Color(4.0, 3.4, 2.4, 1.0), Color(hot.r * 3.2, hot.g * 2.2, hot.b * 1.2, 1.0),
			Color(hot.r * 1.6, hot.g * 0.6, hot.b * 0.25, 0.8), Color(0.45, 0.08, 0.02, 0.4), Color(0.1, 0.02, 0.0, 0.0)]))
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	q.material = _sprite_material(&"puff", true, true)
	return make_particles("Fireball", amount, 0.75, pm, q, 6.0 * k)


## Velocity-stretched hot sparks with gravity. speed = initial m/s.
static func make_spark_burst(count: int, color: Color = Color(1.0, 0.75, 0.35), speed: float = 9.0) -> GeometryInstance3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.15
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 100.0
	pm.initial_velocity_min = speed * 0.45
	pm.initial_velocity_max = speed * 1.3
	pm.gravity = Vector3(0.0, -14.0, 0.0)
	pm.damping_min = 0.5
	pm.damping_max = 2.0
	pm.scale_min = 0.6
	pm.scale_max = 1.3
	pm.scale_curve = _curve_tex([Vector2(0.0, 1.0), Vector2(1.0, 0.2)])
	pm.lifetime_randomness = 0.5
	pm.color_ramp = _grad_tex(
		PackedFloat32Array([0.0, 0.25, 0.7, 1.0]),
		PackedColorArray([Color(4.0, 3.6, 2.8, 1.0), Color(color.r * 3.5, color.g * 2.6, color.b * 1.5, 1.0),
			Color(color.r * 2.0, color.g * 0.8, color.b * 0.3, 0.8), Color(0.6, 0.1, 0.0, 0.0)]))
	var q := QuadMesh.new()
	q.size = Vector2(0.05, 0.45)
	q.material = _sprite_material(&"dot", true, false)
	var p: GeometryInstance3D = make_particles("Sparks", count, 0.9, pm, q, speed * 1.2)
	if p is GPUParticles3D:
		(p as GPUParticles3D).transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	return p


## Dark rising smoke puffs (mix-blended). k ~ size, life in seconds.
static func make_smoke_puff(count: int, k: float = 1.0, life: float = 2.2) -> GeometryInstance3D:
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.4 * k
	pm.direction = Vector3(0.0, 1.0, 0.0)
	pm.spread = 75.0
	pm.initial_velocity_min = 0.6 * k
	pm.initial_velocity_max = 2.2 * k
	pm.gravity = Vector3(0.0, 0.9, 0.0)
	pm.damping_min = 1.0
	pm.damping_max = 2.0
	pm.scale_min = 1.0 * k
	pm.scale_max = 2.0 * k
	pm.scale_curve = _curve_tex([Vector2(0.0, 0.4), Vector2(1.0, 1.5)])
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -25.0
	pm.angular_velocity_max = 25.0
	pm.lifetime_randomness = 0.3
	pm.color_ramp = _grad_tex(
		PackedFloat32Array([0.0, 0.1, 0.5, 1.0]),
		PackedColorArray([Color(0.06, 0.05, 0.045, 0.0), Color(0.07, 0.06, 0.055, 0.95),
			Color(0.14, 0.13, 0.13, 0.7), Color(0.26, 0.26, 0.27, 0.0)]))
	var q := QuadMesh.new()
	q.size = Vector2(1.0, 1.0)
	q.material = _sprite_material(&"puff", false, true)
	return make_particles("Smoke", count, life, pm, q, 8.0 * k, 0.85)


## Flat expanding ground shockwave ring (unit radius; scale it). Material is unique: set "intensity" to fade.
static func make_shock_ring(color: Color = Color(1.0, 0.65, 0.25), thickness: float = 0.14) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Shock"
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	mi.mesh = pm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = _get_shader(&"shock_ring")
	sm.set_shader_parameter(&"color", color)
	sm.set_shader_parameter(&"intensity", 1.0)
	sm.set_shader_parameter(&"thickness", thickness)
	mi.material_override = sm
	return mi


## Dark burn mark for the ground (unit radius). Unique material; fade albedo alpha yourself.
static func make_scorch_decal(radius: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = "Scorch"
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	mi.mesh = pm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.albedo_texture = particle_texture(&"puff")
	m.albedo_color = Color(0.02, 0.015, 0.01, 0.75)
	mi.material_override = m
	return mi


## AAA death explosion: white-hot core, fireball, sparks, smoke, ground shockwave, flash light.
## scale_k: 1.0 = regular enemy (~2 m fireball), 2.6 = boss. Animate with EnemyProjectiles (kind &"death_boom")
## or step it yourself via step_death_explosion(node, t). Returned node is NOT in the tree.
static func make_death_explosion(scale_k: float = 1.0, color: Color = Color(1.0, 0.45, 0.1), boss: bool = false) -> Node3D:
	var k: float = clampf(scale_k, 0.25, 6.0)
	var root := Node3D.new()
	root.name = "DeathExplosion"
	root.set_meta(&"radius", k)
	root.set_meta(&"dur", 3.2 if boss else 2.6)
	# Core flash
	var core := MeshInstance3D.new()
	core.name = "Core"
	var cm := SphereMesh.new()
	cm.radius = 1.0
	cm.height = 2.0
	cm.radial_segments = 16
	cm.rings = 8
	core.mesh = cm
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cmat := StandardMaterial3D.new()
	cmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	cmat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	cmat.albedo_color = Color(1.0, 0.92, 0.75, 1.0)
	cmat.emission_enabled = true
	cmat.emission = Color(1.0, 0.85, 0.6)
	cmat.emission_energy_multiplier = 8.0
	core.material_override = cmat
	core.scale = Vector3.ONE * 0.3 * k
	root.add_child(core)
	# Particles
	root.add_child(make_fireball(k, color, 26 if boss else 18))
	var sparks: GeometryInstance3D = make_spark_burst(70 if boss else 36, color.lerp(Color(1.0, 0.8, 0.4), 0.6), 11.0 * sqrt(k))
	root.add_child(sparks)
	root.add_child(make_smoke_puff(26 if boss else 16, k, 3.2 if boss else 2.6))
	if boss:
		var embers: GeometryInstance3D = make_spark_burst(40, Color(1.0, 0.5, 0.15), 6.0 * sqrt(k))
		embers.name = "Embers"
		root.add_child(embers)
	# Ground shockwave (callers place root ~0.6 m above the ground, EnemyBase convention)
	var shock: MeshInstance3D = make_shock_ring(color.lerp(Color(1.0, 0.8, 0.5), 0.4), 0.12 if boss else 0.16)
	shock.position = Vector3(0.0, -0.55, 0.0)
	shock.scale = Vector3.ONE * 0.3 * k
	root.add_child(shock)
	# Flash light
	var light := OmniLight3D.new()
	light.name = "Flash"
	light.light_color = Color(1.0, 0.7, 0.4).lerp(color, 0.3)
	light.light_energy = 10.0
	light.omni_range = 6.0 * k
	light.shadow_enabled = false
	root.add_child(light)
	return root


## Animate a make_death_explosion node at time t (s since spawn). Returns false when finished.
static func step_death_explosion(node: Node3D, t: float) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	var k: float = float(node.get_meta(&"radius", 1.0))
	var core: MeshInstance3D = node.get_node_or_null(^"Core") as MeshInstance3D
	if core != null:
		var s: float
		if t < 0.05:
			s = lerpf(0.3, 0.6, t / 0.05)
		else:
			s = lerpf(0.6, 0.0, clampf((t - 0.05) / 0.14, 0.0, 1.0))
		core.visible = s > 0.02
		core.scale = Vector3.ONE * maxf(0.01, s * k)
		if core.material_override is StandardMaterial3D:
			var cmat: StandardMaterial3D = core.material_override
			cmat.albedo_color.a = clampf(s * 1.2, 0.0, 0.7)
	var shock: MeshInstance3D = node.get_node_or_null(^"Shock") as MeshInstance3D
	if shock != null:
		var ks: float = clampf(t / 0.5, 0.0, 1.0)
		var e: float = 1.0 - pow(1.0 - ks, 3.0)
		shock.scale = Vector3.ONE * maxf(0.01, lerpf(0.3, 3.4, e) * k)
		shock.visible = ks < 1.0
		if shock.material_override is ShaderMaterial:
			(shock.material_override as ShaderMaterial).set_shader_parameter(&"intensity", pow(1.0 - ks, 1.5))
	var light: OmniLight3D = node.get_node_or_null(^"Flash") as OmniLight3D
	if light != null:
		light.light_energy = 10.0 * exp(-t * 8.0)
		light.visible = light.light_energy > 0.05
	return t < float(node.get_meta(&"dur", 2.6))


## Heat ramp material for hot scrap edges: level 0 = white-hot ... HEAT_LEVELS-1 = cold dark metal.
static func heat_material(hot_color: Color, level: int) -> StandardMaterial3D:
	var lv: int = clampi(level, 0, HEAT_LEVELS - 1)
	var t: float = float(lv) / float(HEAT_LEVELS - 1)
	if lv >= HEAT_LEVELS - 1:
		return hull_material(Color(0.12, 0.1, 0.09), 0.7, 0.6)
	var c: Color
	if t < 0.3:
		c = Color(1.0, 0.7, 0.3).lerp(hot_color, t / 0.3)
	else:
		c = hot_color.lerp(Color(0.45, 0.05, 0.02), (t - 0.3) / 0.7)
	return neon_material(Color(c.r, c.g, c.b, 1.0), lerpf(3.2, 0.5, t))


## Physics scrap chunk with glowing hot edges (RigidBody3D, collides with world/props only, layer 0).
## meta "edges": Array of MeshInstance3D to recolor with heat_material(meta "hot_color", level).
static func make_hot_scrap_body(size: float = 1.0, hot_color: Color = Color(1.0, 0.45, 0.1)) -> RigidBody3D:
	var s: float = clampf(size, 0.2, 4.0)
	var body := RigidBody3D.new()
	body.name = "HotScrap"
	body.collision_layer = 0
	body.collision_mask = 0x01 | 0x10  # WORLD_STATIC | DYNAMIC_PROPS
	body.mass = 0.4 * s
	body.linear_damp = 0.15
	body.angular_damp = 0.6
	body.continuous_cd = false
	body.can_sleep = true
	if not _misc_cache.has(&"scrap_phys"):
		var pmat := PhysicsMaterial.new()
		pmat.bounce = 0.25
		pmat.friction = 0.75
		_misc_cache[&"scrap_phys"] = pmat
	body.physics_material_override = _misc_cache[&"scrap_phys"]
	var dims := Vector3(randf_range(0.6, 1.4), randf_range(0.12, 0.4), randf_range(0.5, 1.2)) * s * 0.3
	var mi := MeshInstance3D.new()
	mi.name = "Chunk"
	var bm := BoxMesh.new()
	bm.size = dims
	mi.mesh = bm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var paint: float = randf()
	if paint < 0.25:
		mi.material_override = hull_material(Color(0.55, 0.3, 0.08), 0.5, 0.5)
	elif paint < 0.4:
		mi.material_override = hull_material(Color(0.75, 0.75, 0.78), 0.8, 0.35)
	else:
		mi.material_override = hull_material(Color(0.16, 0.17, 0.19), 0.8, 0.45)
	body.add_child(mi)
	var edges: Array = []
	var e1 := MeshInstance3D.new()
	e1.name = "HotEdge"
	var em := BoxMesh.new()
	em.size = Vector3(dims.x * 1.02, dims.y * 1.08, maxf(0.025, dims.z * 0.12))
	e1.mesh = em
	e1.position = Vector3(0.0, 0.0, dims.z * 0.5)
	e1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	e1.material_override = heat_material(hot_color, 0)
	body.add_child(e1)
	edges.append(e1)
	if randf() < 0.5:
		var e2 := MeshInstance3D.new()
		e2.name = "HotEdge2"
		var em2 := BoxMesh.new()
		em2.size = Vector3(maxf(0.025, dims.x * 0.12), dims.y * 1.08, dims.z * 1.02)
		e2.mesh = em2
		e2.position = Vector3(-dims.x * 0.5, 0.0, 0.0)
		e2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e2.material_override = heat_material(hot_color, 0)
		body.add_child(e2)
		edges.append(e2)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = dims
	cs.shape = bs
	body.add_child(cs)
	body.set_meta(&"edges", edges)
	body.set_meta(&"hot_color", hot_color)
	return body


## Pulsing laser telegraph line: from origin along -Z, unit length (caller scales Z). Children Core/Sheath/Glow.
## Dark sheath keeps it readable in daylight. EnemyProjectiles pulses it (kind &"line", duration >= 0.2).
static func make_laser_telegraph(color: Color, width: float = 0.05) -> Node3D:
	var root := Node3D.new()
	root.name = "LaserTelegraph"
	var w: float = maxf(0.01, width)
	var specs: Array = [
		["Sheath", w * 2.0, hull_material(Color(0.02, 0.0, 0.0), 0.0, 1.0)],
		["Core", w, neon_material(Color(1.0, 0.85, 0.8).lerp(color, 0.55), 6.0)],
		["Glow", w * 4.5, neon_material(Color(color.r, color.g, color.b, 0.28), 2.5, true)],
	]
	for sp: Array in specs:
		var mi := MeshInstance3D.new()
		mi.name = String(sp[0])
		var bm := BoxMesh.new()
		bm.size = Vector3(float(sp[1]), float(sp[1]), 1.0)
		mi.mesh = bm
		mi.position = Vector3(0.0, 0.0, -0.5)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.material_override = sp[2]
		root.add_child(mi)
	return root


## Pulse a laser telegraph / beam: k = 0..1 progress, t = seconds alive.
static func step_laser_telegraph(node: Node3D, k: float, t: float) -> void:
	if node == null or not is_instance_valid(node):
		return
	var freq: float = lerpf(8.0, 30.0, clampf(k, 0.0, 1.0))
	var pulse: float = 0.5 + 0.5 * sin(t * freq)
	var glow: Node3D = node.get_node_or_null(^"Glow") as Node3D
	if glow != null:
		var gw: float = (0.7 + 0.7 * pulse) * (1.0 + 0.6 * k)
		glow.scale = Vector3(gw, gw, 1.0)
	var core: Node3D = node.get_node_or_null(^"Core") as Node3D
	if core != null:
		var cw: float = 0.8 + 0.5 * k + 0.25 * pulse
		core.scale = Vector3(cw, cw, 1.0)
	var sheath: Node3D = node.get_node_or_null(^"Sheath") as Node3D
	if sheath != null:
		var sw: float = 0.9 + 0.5 * k
		sheath.scale = Vector3(sw, sw, 1.0)
	node.visible = k < 0.85 or fmod(t * 24.0, 2.0) < 1.3


# ------------------------------------------------------------------ dressing helpers for other workers
## Glowing neon sign text. size = letter height in meters. Label3D (unshaded, HDR modulate -> bloom, dark outline).
static func make_neon_sign(text: String, color: Color = Color(1.0, 0.2, 0.7), size: float = 0.5, billboard: bool = false) -> Label3D:
	var l := Label3D.new()
	l.name = "NeonSign"
	l.text = text
	l.font_size = 64
	l.outline_size = 14
	l.pixel_size = maxf(0.0005, size) / 64.0
	l.modulate = Color(color.r * 2.4, color.g * 2.4, color.b * 2.4, 1.0)
	l.outline_modulate = Color(color.r * 0.25, color.g * 0.25, color.b * 0.25, 0.9)
	l.shaded = false
	l.double_sided = true
	l.no_depth_test = false
	l.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED if billboard else BaseMaterial3D.BILLBOARD_DISABLED
	return l


## Holographic panel (scanlines, grid, bright frame, sweep). size in meters (w, h), centered, faces +Z.
static func make_holo_panel(size: Vector2 = Vector2(1.6, 0.9), color: Color = Color(0.2, 0.9, 1.0)) -> Node3D:
	var root := Node3D.new()
	root.name = "HoloPanel"
	var mi := MeshInstance3D.new()
	mi.name = "Panel"
	var qm := QuadMesh.new()
	qm.size = Vector2(maxf(0.05, size.x), maxf(0.05, size.y))
	mi.mesh = qm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = _get_shader(&"holo_panel")
	sm.set_shader_parameter(&"color", color)
	var mx: float = maxf(qm.size.x, qm.size.y)
	sm.set_shader_parameter(&"aspect", Vector2(qm.size.x / mx, qm.size.y / mx))
	mi.material_override = sm
	root.add_child(mi)
	return root


## Sagging cable between two points (local to the returned node, which sits at the origin). Dark jacket with
## a faint neon tint + glowing end plugs. sag < 0 -> auto (6% of span).
static func make_cable(from: Vector3, to: Vector3, color: Color = Color(0.2, 0.9, 1.0), thickness: float = 0.04, sag: float = -1.0) -> Node3D:
	var root := Node3D.new()
	root.name = "Cable"
	var span: float = from.distance_to(to)
	var sg: float = sag if sag >= 0.0 else span * 0.06
	var rad: float = maxf(0.005, thickness * 0.5)
	var segs: int = clampi(int(span * 3.0), 6, 32)
	var sides: int = 6
	var pts: PackedVector3Array = PackedVector3Array()
	for i: int in range(segs + 1):
		var t: float = float(i) / float(segs)
		pts.append(from.lerp(to, t) + Vector3.DOWN * sg * 4.0 * t * (1.0 - t))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	for i2: int in range(pts.size()):
		var tng: Vector3
		if i2 == 0:
			tng = pts[1] - pts[0]
		elif i2 == pts.size() - 1:
			tng = pts[i2] - pts[i2 - 1]
		else:
			tng = pts[i2 + 1] - pts[i2 - 1]
		if tng.length_squared() < 1e-8:
			tng = Vector3.FORWARD
		tng = tng.normalized()
		var ref: Vector3 = Vector3.UP if absf(tng.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
		var bx: Vector3 = tng.cross(ref).normalized()
		var by: Vector3 = bx.cross(tng).normalized()
		var ring: Array = []
		for j: int in range(sides):
			var a: float = TAU * float(j) / float(sides)
			var n: Vector3 = bx * cos(a) + by * sin(a)
			ring.append([pts[i2] + n * rad, n])
		rings.append(ring)
	for i3: int in range(rings.size() - 1):
		for j2: int in range(sides):
			var j3: int = (j2 + 1) % sides
			var a0: Array = rings[i3][j2]
			var a1: Array = rings[i3][j3]
			var b0: Array = rings[i3 + 1][j2]
			var b1: Array = rings[i3 + 1][j3]
			for v: Array in [a0, b0, a1, a1, b0, b1]:
				st.set_normal(v[1])
				st.add_vertex(v[0])
	var mi := MeshInstance3D.new()
	mi.name = "Jacket"
	mi.mesh = st.commit()
	mi.material_override = hull_material(Color(0.05, 0.05, 0.06), 0.2, 0.7, color, 0.35)
	root.add_child(mi)
	for p: Vector3 in [from, to]:
		var plug := MeshInstance3D.new()
		plug.name = "Plug"
		var sp := SphereMesh.new()
		sp.radius = rad * 1.8
		sp.height = rad * 3.6
		sp.radial_segments = 8
		sp.rings = 4
		plug.mesh = sp
		plug.position = p
		plug.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plug.material_override = neon_material(color, 3.0)
		root.add_child(plug)
	return root


## Hazard stripe material (lit, object-space diagonal stripes; color_a glows a bit). Cached per params.
static func make_warning_stripes_material(color_a: Color = Color(1.0, 0.78, 0.05), color_b: Color = Color(0.04, 0.04, 0.05),
		stripe_width: float = 0.25, glow: float = 0.6, scroll: float = 0.0) -> ShaderMaterial:
	var key: String = "stripes|%s|%s|%.3f|%.2f|%.2f" % [color_a.to_html(), color_b.to_html(), stripe_width, glow, scroll]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var sm := ShaderMaterial.new()
	sm.shader = _get_shader(&"warning_stripes")
	sm.set_shader_parameter(&"color_a", color_a)
	sm.set_shader_parameter(&"color_b", color_b)
	sm.set_shader_parameter(&"stripe_width", stripe_width)
	sm.set_shader_parameter(&"glow", glow)
	sm.set_shader_parameter(&"scroll", scroll)
	_mat_cache[key] = sm
	return sm


static func _cone_node(node_name: String, length: float, angle_deg: float, color: Color, streaks: float, intensity: float) -> Node3D:
	var root := Node3D.new()
	root.name = node_name
	var l: float = maxf(0.1, length)
	var mi := MeshInstance3D.new()
	mi.name = "Cone"
	var cm := CylinderMesh.new()
	cm.top_radius = 0.02 * l * 0.1 + 0.01
	cm.bottom_radius = l * tan(deg_to_rad(clampf(angle_deg, 1.0, 80.0)))
	cm.height = l
	cm.radial_segments = 24
	cm.rings = 4
	cm.cap_top = false
	cm.cap_bottom = false
	mi.mesh = cm
	mi.rotation.x = PI * 0.5  # tip at origin, opening toward -Z
	mi.position = Vector3(0.0, 0.0, -l * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = _get_shader(&"light_cone")
	sm.set_shader_parameter(&"color", color)
	sm.set_shader_parameter(&"height", l)
	sm.set_shader_parameter(&"streaks", streaks)
	sm.set_shader_parameter(&"intensity", intensity)
	mi.material_override = sm
	root.add_child(mi)
	return root


## Translucent wind/blower cone with scrolling streaks. Tip at origin, opens along -Z. angle = half-angle (deg).
static func make_wind_cone(length: float, angle: float, color: Color = Color(0.75, 0.95, 1.0, 0.7)) -> Node3D:
	return _cone_node("WindCone", length, angle, color, 1.0, 0.8)


## Volumetric-looking spotlight cone + real SpotLight3D (child "SpotLight", no shadows). Tip at origin, along -Z.
## angle = half-angle (deg), same convention as SpotLight3D.spot_angle.
static func make_spotlight_cone(length: float, angle: float, color: Color = Color(1.0, 0.95, 0.8)) -> Node3D:
	var root: Node3D = _cone_node("SpotlightCone", length, angle, color, 0.0, 0.55)
	var sl := SpotLight3D.new()
	sl.name = "SpotLight"
	sl.light_color = color
	sl.light_energy = 3.0
	sl.spot_range = maxf(0.1, length) * 1.1
	sl.spot_angle = clampf(angle, 1.0, 80.0)
	sl.shadow_enabled = false
	root.add_child(sl)
	return root


## Hex-grid energy shield material (additive, fresnel rim, shimmer). Unique instance: set "hit_flash" 0..1 and
## "intensity" per shield. Pair with make_shield_bubble(...).material_override = this.
static func make_shield_hex_material(color: Color = Color(0.3, 0.8, 1.0)) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = _get_shader(&"shield_hex")
	sm.set_shader_parameter(&"color", color)
	return sm
