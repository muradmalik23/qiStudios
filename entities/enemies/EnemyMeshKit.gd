extends RefCounted
## EnemyMeshKit: shared, cached mesh + PBR material kit for enemies/bosses.
## preload("res://entities/enemies/EnemyMeshKit.gd") and call statics. No class_name.
##
## Conventions: meshes are centred at origin; cylinders run along +Y; decals/labels
## face +Z (rotate them, e.g. rot_deg=Vector3(0,180,0) to face -Z = Godot forward).
## Everything returned is CACHED + SHARED: never mutate a returned mesh/material
## (duplicate() first if you must tint per-instance).
##
## ── MESHES (ArrayMesh, cached by params) ──────────────────────────────────────
##   bevel_box(size: Vector3, bevel := 0.03) -> ArrayMesh      chamfered, flat-shaded edges
##   bevel_cyl(r, h, segs := 16, bevel := 0.02) -> ArrayMesh   smooth side, chamfered rims
##   bevel_boxes(parts: Array, key := "") -> ArrayMesh          merged boxes, ONE draw call
##        parts = [[size: Vector3, offset: Vector3, bevel: float], ...]
##   trim_box(size, bevel, body_mat, trim_mat, bands := 2, axis := 1, width := 0.02)
##        -> ArrayMesh with 2 surfaces: body + proud trim/panel-line bands around `axis`
##        (use mat_groove() for panel seams, mat_emissive() for neon trim). Materials baked in.
## ── NODE HELPERS (return the created node, already added to parent) ───────────
##   mi(parent, mesh, mat, pos := ZERO, rot_deg := ZERO, name := "") -> MeshInstance3D
##   box(parent, size, mat, pos := ZERO, bevel := 0.03, rot_deg := ZERO) -> MeshInstance3D
##   cyl(parent, r, h, mat, pos := ZERO, rot_deg := ZERO, segs := 16, bevel := 0.015)
##   decal(parent, pattern, size: Vector2, pos, rot_deg := ZERO) -> MeshInstance3D (quad)
##   decal_text(parent, text, pos, rot_deg := ZERO, font_px := 48, color := stencil white,
##              pixel_size := 0.0022) -> Label3D (no billboard, fixed font size)
##   add_eyes(parent, positions: Array[Vector3], color, radius := 0.05,
##            forward := Vector3(0,0,-1), light := true, bezel := true) -> Array (lens nodes)
##        ONE soft OmniLight per call (unit), shadows off.
## ── MATERIALS (StandardMaterial3D, cached) ─────────────────────────────────────
##   mat_paint(color, rough := 0.45, metal := 0.3, clearcoat := false)  noise albedo/rough var.
##   mat_metal(color, rough := 0.32)   metal 0.9 + noise
##   mat_gunmetal() / mat_steel() / mat_brass()   presets (also consts GUNMETAL/STEEL/BRASS)
##   mat_rubber(color := near-black)
##   mat_emissive(color, energy := 3.0)   neon trim/eyes (reads with glow)
##   mat_glass_visor(tint := dark blue-black, glow := Color.BLACK)
##   mat_groove()                         near-black matte for panel lines/vents
##   apply_variation(mat, uv_scale := 0.9)  add the shared noise variation to YOUR OWN material
##   mat_decal(pattern)  pattern in: "hazard", "chevron", "vent", "barcode", "stripe",
##        "warning", "grid". Procedural ImageTexture, alpha-scissor. For text use decal_text().
## ── DAMAGE RIG ────────────────────────────────────────────────────────────────
##   add_damage_rig(parent, height, spread := 0.3) -> Node3D "DamageRig"
##        (hidden pre-built "Smoke" + "Sparks" GPUParticles3D, world-space)
##   set_damage_level(rig, level: int)    0 = off, 1 = light smoke, 2 = dark smoke + sparks
##        (idempotent; cheap to call every frame)
##   damage_level_for_ratio(hp_ratio) -> int   >0.6 -> 0, >0.3 -> 1, else 2
##   Visual only: drive on every peer from replicated hp.

const GUNMETAL := Color(0.15, 0.16, 0.18)
const STEEL := Color(0.62, 0.63, 0.66)
const BRASS := Color(0.80, 0.60, 0.27)
const STENCIL_WHITE := Color(0.92, 0.92, 0.88)

static var _mesh_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}


# ════════════════════════════════════════════════════════════════════ MESHES ══

static func bevel_box(size: Vector3, bevel: float = 0.03) -> ArrayMesh:
	var key := "bb|%.3f|%.3f|%.3f|%.4f" % [size.x, size.y, size.z, bevel]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_emit_bevel_box(st, size * 0.5, bevel, Vector3.ZERO)
	var m := st.commit()
	_mesh_cache[key] = m
	return m


static func bevel_boxes(parts: Array, key: String = "") -> ArrayMesh:
	var k := "bbs|" + (key if key != "" else str(parts))
	if _mesh_cache.has(k):
		return _mesh_cache[k]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in parts:
		var sz: Vector3 = p[0]
		var off: Vector3 = p[1] if p.size() > 1 else Vector3.ZERO
		var bv: float = p[2] if p.size() > 2 else 0.03
		_emit_bevel_box(st, sz * 0.5, bv, off)
	var m := st.commit()
	_mesh_cache[k] = m
	return m


static func bevel_cyl(r: float, h: float, segs: int = 16, bevel: float = 0.02) -> ArrayMesh:
	var key := "bc|%.3f|%.3f|%d|%.4f" % [r, h, segs, bevel]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_emit_cyl(st, r, h, maxi(segs, 3), bevel, Vector3.ZERO)
	var m := st.commit()
	_mesh_cache[key] = m
	return m


static func trim_box(size: Vector3, bevel: float, body_mat: Material, trim_mat: Material,
		bands: int = 2, axis: int = 1, width: float = 0.02) -> ArrayMesh:
	var key := "tb|%.3f|%.3f|%.3f|%.4f|%d|%d|%.3f|%d|%d" % [size.x, size.y, size.z, bevel,
			bands, axis, width, body_mat.get_instance_id() if body_mat else 0,
			trim_mat.get_instance_id() if trim_mat else 0]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var h := size * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_emit_bevel_box(st, h, bevel, Vector3.ZERO)
	var m := st.commit()
	m.surface_set_material(0, body_mat)
	if bands > 0:
		var st2 := SurfaceTool.new()
		st2.begin(Mesh.PRIMITIVE_TRIANGLES)
		var a := clampi(axis, 0, 2)
		var b := (a + 1) % 3
		var c := (a + 2) % 3
		var bv := clampf(bevel, 0.0, minf(h.x, minf(h.y, h.z)) * 0.95)
		var e := 0.004
		var hb := h[b] + e
		var hc := h[c] + e
		var span := h[a] - bv
		# octagonal cross-section (follows chamfer), CCW in (b, c)
		var oct: Array[Vector2] = [
			Vector2(hb, -(hc - bv)), Vector2(hb, hc - bv), Vector2(hb - bv, hc),
			Vector2(-(hb - bv), hc), Vector2(-hb, hc - bv), Vector2(-hb, -(hc - bv)),
			Vector2(-(hb - bv), -hc), Vector2(hb - bv, -hc)]
		for i in bands:
			var t := -span + 2.0 * span * (float(i) + 1.0) / (float(bands) + 1.0)
			for j in 8:
				var p0: Vector2 = oct[j]
				var p1: Vector2 = oct[(j + 1) % 8]
				if p0.distance_to(p1) < 0.0005:
					continue
				var mid := (p0 + p1) * 0.5
				var n := Vector3.ZERO
				n[b] = mid.x
				n[c] = mid.y
				var edge := p1 - p0
				var n2 := Vector2(edge.y, -edge.x).normalized()
				if n2.dot(mid) < 0.0:
					n2 = -n2
				n = Vector3.ZERO
				n[b] = n2.x
				n[c] = n2.y
				var q: Array[Vector3] = []
				for pair in [[p0, -1.0], [p1, -1.0], [p1, 1.0], [p0, 1.0]]:
					var pp: Vector2 = pair[0]
					var v := Vector3.ZERO
					v[a] = t + float(pair[1]) * width * 0.5
					v[b] = pp.x
					v[c] = pp.y
					q.append(v)
				_quad(st2, q[0], q[1], q[2], q[3], n)
		st2.commit(m)
		m.surface_set_material(1, trim_mat)
	_mesh_cache[key] = m
	return m


# ═══════════════════════════════════════════════════════════════ NODE HELPERS ══

static func mi(parent: Node, mesh: Mesh, mat: Material = null, pos: Vector3 = Vector3.ZERO,
		rot_deg: Vector3 = Vector3.ZERO, node_name: String = "") -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	if mat != null:
		m.material_override = mat
	m.position = pos
	m.rotation_degrees = rot_deg
	if node_name != "":
		m.name = node_name
	if parent != null:
		parent.add_child(m)
	return m


static func box(parent: Node, size: Vector3, mat: Material, pos: Vector3 = Vector3.ZERO,
		bevel: float = 0.03, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return mi(parent, bevel_box(size, bevel), mat, pos, rot_deg)


static func cyl(parent: Node, r: float, h: float, mat: Material, pos: Vector3 = Vector3.ZERO,
		rot_deg: Vector3 = Vector3.ZERO, segs: int = 16, bevel: float = 0.015) -> MeshInstance3D:
	return mi(parent, bevel_cyl(r, h, segs, bevel), mat, pos, rot_deg)


static func decal(parent: Node, pattern: String, size: Vector2, pos: Vector3,
		rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var key := "quad|%.3f|%.3f" % [size.x, size.y]
	var q: QuadMesh = _mesh_cache.get(key)
	if q == null:
		q = QuadMesh.new()
		q.size = size
		_mesh_cache[key] = q
	var m := mi(parent, q, mat_decal(pattern), pos, rot_deg, "Decal_" + pattern)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return m


static func decal_text(parent: Node, text: String, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO,
		font_px: int = 48, color: Color = STENCIL_WHITE, pixel_size: float = 0.0022) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = font_px
	l.pixel_size = pixel_size
	l.modulate = color
	l.outline_size = 0
	l.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	l.fixed_size = false
	l.double_sided = false
	l.shaded = true
	l.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	l.uppercase = true
	l.position = pos
	l.rotation_degrees = rot_deg
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	l.name = "Stencil"
	if parent != null:
		parent.add_child(l)
	return l


static func add_eyes(parent: Node3D, positions: Array, color: Color, radius: float = 0.05,
		forward: Vector3 = Vector3(0, 0, -1), light: bool = true, bezel: bool = true) -> Array:
	var out: Array = []
	if parent == null or positions.is_empty():
		return out
	var lens_key := "eye|%.3f" % radius
	var lens: SphereMesh = _mesh_cache.get(lens_key)
	if lens == null:
		lens = SphereMesh.new()
		lens.radius = radius
		lens.height = radius * 2.0
		lens.radial_segments = 12
		lens.rings = 6
		_mesh_cache[lens_key] = lens
	var fwd := forward.normalized() if forward.length() > 0.001 else Vector3(0, 0, -1)
	var q := Quaternion(Vector3.UP, fwd) if absf(fwd.dot(Vector3.UP)) < 0.999 else Quaternion()
	var basis := Basis(q)
	var emat := mat_emissive(color, 3.5)
	var bmat := mat_gunmetal()
	var centre := Vector3.ZERO
	for p in positions:
		var pos: Vector3 = p
		centre += pos
		if bezel:
			var bz := MeshInstance3D.new()
			bz.mesh = bevel_cyl(radius * 1.4, radius * 0.7, 14, radius * 0.15)
			bz.material_override = bmat
			bz.transform = Transform3D(basis, pos - fwd * radius * 0.25)
			bz.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bz.name = "EyeBezel"
			parent.add_child(bz)
		var e := MeshInstance3D.new()
		e.mesh = lens
		e.material_override = emat
		# flatten the lens along the forward axis
		e.transform = Transform3D(basis.scaled_local(Vector3(1.0, 0.55, 1.0)), pos)
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		e.name = "EyeLens"
		parent.add_child(e)
		out.append(e)
	if light:
		var ol := OmniLight3D.new()
		ol.name = "EyeLight"
		ol.light_color = color
		ol.light_energy = 0.7
		ol.omni_range = 2.2
		ol.omni_attenuation = 1.6
		ol.shadow_enabled = false
		ol.light_specular = 0.4
		ol.position = centre / float(positions.size()) + fwd * 0.15
		parent.add_child(ol)
	return out


# ═════════════════════════════════════════════════════════════════ MATERIALS ══

static func mat_paint(color: Color, rough: float = 0.45, metal: float = 0.3,
		clearcoat: bool = false) -> StandardMaterial3D:
	var key := "paint|%s|%.2f|%.2f|%s" % [color.to_html(), rough, metal, clearcoat]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := _base_mat(color, rough, metal)
	if clearcoat:
		m.clearcoat_enabled = true
		m.clearcoat = 0.6
		m.clearcoat_roughness = 0.12
	_mat_cache[key] = m
	return m


static func mat_metal(color: Color, rough: float = 0.32) -> StandardMaterial3D:
	var key := "metal|%s|%.2f" % [color.to_html(), rough]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := _base_mat(color, rough, 0.9)
	_mat_cache[key] = m
	return m


static func mat_gunmetal() -> StandardMaterial3D:
	return mat_metal(GUNMETAL, 0.38)


static func mat_steel() -> StandardMaterial3D:
	return mat_metal(STEEL, 0.28)


static func mat_brass() -> StandardMaterial3D:
	return mat_metal(BRASS, 0.25)


static func mat_rubber(color: Color = Color(0.045, 0.045, 0.05)) -> StandardMaterial3D:
	var key := "rubber|%s" % color.to_html()
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := _base_mat(color, 0.92, 0.0)
	_mat_cache[key] = m
	return m


static func mat_groove() -> StandardMaterial3D:
	var key := "groove"
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.025, 0.025, 0.03)
	m.roughness = 0.75
	m.metallic = 0.2
	_mat_cache[key] = m
	return m


static func mat_emissive(color: Color, energy: float = 3.0) -> StandardMaterial3D:
	var key := "emis|%s|%.2f" % [color.to_html(), energy]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.roughness = 0.25
	m.metallic = 0.0
	_mat_cache[key] = m
	return m


static func mat_glass_visor(tint: Color = Color(0.04, 0.07, 0.11, 0.8),
		glow: Color = Color.BLACK) -> StandardMaterial3D:
	var key := "visor|%s|%s" % [tint.to_html(), glow.to_html()]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if tint.a < 0.999 else BaseMaterial3D.TRANSPARENCY_DISABLED
	m.metallic = 0.6
	m.roughness = 0.04
	m.metallic_specular = 0.8
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.03
	if glow.get_luminance() > 0.001:
		m.emission_enabled = true
		m.emission = glow
		m.emission_energy_multiplier = 1.2
	_mat_cache[key] = m
	return m


static func mat_decal(pattern: String) -> StandardMaterial3D:
	var key := "decal|" + pattern
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _decal_tex(pattern)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.roughness = 0.55
	m.metallic = 0.1
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat_cache[key] = m
	return m


## Adds the shared albedo/roughness noise variation (triplanar) to an existing material in place.
static func apply_variation(m: StandardMaterial3D, uv_scale: float = 0.9) -> void:
	if m == null:
		return
	m.albedo_texture = _noise_tex("albedo")
	m.roughness_texture = _noise_tex("rough")
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * uv_scale


static func _base_mat(color: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	apply_variation(m)
	return m


static func _noise_tex(kind: String) -> NoiseTexture2D:
	var key := "noise|" + kind
	if _tex_cache.has(key):
		return _tex_cache[key]
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.seed = 7 if kind == "albedo" else 23
	fn.frequency = 0.03 if kind == "albedo" else 0.06
	fn.fractal_octaves = 3
	var t := NoiseTexture2D.new()
	t.width = 128
	t.height = 128
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = fn
	var g := Gradient.new()
	if kind == "albedo":
		g.set_color(0, Color(0.84, 0.84, 0.84))
	else:
		g.set_color(0, Color(0.62, 0.62, 0.62))
	g.set_color(1, Color(1, 1, 1))
	t.color_ramp = g
	_tex_cache[key] = t
	return t


static func _decal_tex(pattern: String) -> Texture2D:
	var key := "decal|" + pattern
	if _tex_cache.has(key):
		return _tex_cache[key]
	var w := 64
	var h := 64
	var clear := Color(0, 0, 0, 0)
	var yellow := Color(0.98, 0.76, 0.06)
	var black := Color(0.05, 0.05, 0.05)
	var white := STENCIL_WHITE
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(clear)
	for y in h:
		for x in w:
			var c := clear
			match pattern:
				"hazard":
					c = yellow if ((x + y) / 8) % 2 == 0 else black
				"chevron":
					var d := (y + absi(x - w / 2)) % 24
					c = white if d < 9 else clear
				"vent":
					c = black if (y % 8) < 5 else Color(0.2, 0.2, 0.22)
					if x < 2 or x >= w - 2:
						c = Color(0.2, 0.2, 0.22)
				"barcode":
					var bar := ((x * 7919) / 3 + (x * x) / 5) % 5
					c = black if (bar < 2 and y > 6 and y < h - 12) else white
					if y >= h - 10 and y < h - 4 and (x % 6) < 3:
						c = black
				"stripe":
					c = white if (y > 20 and y < 44) else clear
				"warning":
					var cx := absf(float(x) - 31.5)
					var inside := float(y) > 6.0 and cx < (float(y) - 6.0) * 0.6
					if inside:
						var inner := float(y) > 14.0 and cx < (float(y) - 14.0) * 0.6 - 2.0
						c = black if not inner else yellow
						if inner and cx < 2.5 and ((y > 26 and y < 46) or (y > 50 and y < 55)):
							c = black
				"grid":
					c = black if (x % 16 < 2 or y % 16 < 2) else Color(0.16, 0.17, 0.19)
				_:
					c = white
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


# ═══════════════════════════════════════════════════════════════ DAMAGE RIG ══

static func add_damage_rig(parent: Node3D, height: float, spread: float = 0.3) -> Node3D:
	var rig := Node3D.new()
	rig.name = "DamageRig"
	rig.position = Vector3(0, height, 0)
	rig.set_meta("damage_level", 0)
	rig.set_meta("spread", spread)

	var smoke := GPUParticles3D.new()
	smoke.name = "Smoke"
	smoke.amount = 14
	smoke.lifetime = 1.8
	smoke.randomness = 0.3
	smoke.local_coords = false
	smoke.emitting = false
	smoke.visible = false
	smoke.process_material = _smoke_pm(false, spread)
	smoke.draw_pass_1 = _smoke_mesh()
	smoke.visibility_aabb = AABB(Vector3(-2, -1, -2), Vector3(4, 6, 4))
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(smoke)

	var sparks := GPUParticles3D.new()
	sparks.name = "Sparks"
	sparks.amount = 18
	sparks.lifetime = 0.5
	sparks.explosiveness = 0.7
	sparks.randomness = 0.6
	sparks.local_coords = false
	sparks.emitting = false
	sparks.visible = false
	sparks.process_material = _sparks_pm(spread)
	sparks.draw_pass_1 = _spark_mesh()
	sparks.visibility_aabb = AABB(Vector3(-2, -2, -2), Vector3(4, 4, 4))
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(sparks)

	if parent != null:
		parent.add_child(rig)
	return rig


## Animation gate for cosmetic idle motion: false when the node is off-screen or farther than max_dist from the
## active camera. No allocations. Call it at about 4 Hz and cache the bool. Returns true when no camera exists
## (headless/tests).
static func should_animate(n: Node3D, max_dist: float = 60.0) -> bool:
	if n == null or not n.is_inside_tree():
		return false
	var vp: Viewport = n.get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		return true
	var p: Vector3 = n.global_position
	if cam.global_position.distance_squared_to(p) > max_dist * max_dist:
		return false
	return cam.is_position_in_frustum(p)


static func damage_level_for_ratio(hp_ratio: float) -> int:
	if hp_ratio > 0.6:
		return 0
	if hp_ratio > 0.3:
		return 1
	return 2


static func set_damage_level(rig: Node3D, level: int) -> void:
	if rig == null or not is_instance_valid(rig):
		return
	var lvl := clampi(level, 0, 2)
	if int(rig.get_meta("damage_level", -1)) == lvl:
		return
	rig.set_meta("damage_level", lvl)
	var spread := float(rig.get_meta("spread", 0.3))
	var smoke := rig.get_node_or_null("Smoke") as GPUParticles3D
	if smoke != null:
		smoke.visible = lvl >= 1
		smoke.emitting = lvl >= 1
		if lvl >= 1:
			smoke.process_material = _smoke_pm(lvl >= 2, spread)
			smoke.amount_ratio = 0.55 if lvl == 1 else 1.0
	var sparks := rig.get_node_or_null("Sparks") as GPUParticles3D
	if sparks != null:
		sparks.visible = lvl >= 2
		sparks.emitting = lvl >= 2


static func _smoke_pm(dark: bool, spread: float) -> ParticleProcessMaterial:
	var key := "smokepm|%s|%.2f" % [dark, spread]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = spread
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 20.0
	pm.initial_velocity_min = 0.5
	pm.initial_velocity_max = 1.1
	pm.gravity = Vector3(0, 0.35, 0)
	pm.damping_min = 0.3
	pm.damping_max = 0.6
	pm.scale_min = 0.6
	pm.scale_max = 1.0
	var sc := Curve.new()
	sc.add_point(Vector2(0, 0.35))
	sc.add_point(Vector2(1, 1.6))
	var sct := CurveTexture.new()
	sct.curve = sc
	pm.scale_curve = sct
	var g := Gradient.new()
	var base := Color(0.08, 0.08, 0.08) if dark else Color(0.42, 0.42, 0.42)
	g.set_color(0, Color(base, 0.0))
	g.set_color(1, Color(base, 0.0))
	g.add_point(0.15, Color(base, 0.65 if dark else 0.4))
	g.add_point(0.6, Color(base.lightened(0.1), 0.3))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	_mat_cache[key] = pm
	return pm


static func _sparks_pm(spread: float) -> ParticleProcessMaterial:
	var key := "sparkpm|%.2f" % spread
	if _mat_cache.has(key):
		return _mat_cache[key]
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = spread * 0.8
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 75.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 4.5
	pm.gravity = Vector3(0, -9.8, 0)
	pm.scale_min = 0.5
	pm.scale_max = 1.0
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.95, 0.7, 1.0))
	g.set_color(1, Color(0.9, 0.2, 0.02, 0.0))
	g.add_point(0.4, Color(1.0, 0.6, 0.12, 1.0))
	var gt := GradientTexture1D.new()
	gt.gradient = g
	pm.color_ramp = gt
	_mat_cache[key] = pm
	return pm


static func _smoke_mesh() -> QuadMesh:
	var key := "smokequad"
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var q := QuadMesh.new()
	q.size = Vector2(0.55, 0.55)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _soft_dot()
	m.disable_receive_shadows = true
	q.material = m
	_mesh_cache[key] = q
	return q


static func _spark_mesh() -> QuadMesh:
	var key := "sparkquad"
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(4.0, 2.4, 0.8)
	m.albedo_texture = _soft_dot()
	q.material = m
	_mesh_cache[key] = q
	return q


static func _soft_dot() -> Texture2D:
	var key := "softdot"
	if _tex_cache.has(key):
		return _tex_cache[key]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	_tex_cache[key] = t
	return t


# ═════════════════════════════════════════════════════════════ GEOMETRY CORE ══

static func _emit_bevel_box(st: SurfaceTool, h: Vector3, bevel: float, off: Vector3) -> void:
	var bv := clampf(bevel, 0.0, minf(h.x, minf(h.y, h.z)) * 0.95)
	var hi := h - Vector3.ONE * bv
	var signs: Array[float] = [-1.0, 1.0]
	# 6 faces
	for a in 3:
		var b := (a + 1) % 3
		var c := (a + 2) % 3
		for s in signs:
			var n := Vector3.ZERO
			n[a] = s
			var q: Array[Vector3] = []
			for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var cv: Vector2 = corner
				var p := Vector3.ZERO
				p[a] = s * h[a]
				p[b] = cv.x * hi[b]
				p[c] = cv.y * hi[c]
				q.append(p + off)
			_quad(st, q[0], q[1], q[2], q[3], n)
	if bv <= 0.0001:
		return
	# 12 edge chamfers
	for c in 3:
		var a := (c + 1) % 3
		var b := (c + 2) % 3
		for sa in signs:
			for sb in signs:
				var n := Vector3.ZERO
				n[a] = sa
				n[b] = sb
				n = n.normalized()
				var p1 := Vector3.ZERO
				p1[a] = sa * h[a]
				p1[b] = sb * hi[b]
				var p2 := Vector3.ZERO
				p2[a] = sa * hi[a]
				p2[b] = sb * h[b]
				var p1a := p1
				p1a[c] = -hi[c]
				var p1b := p1
				p1b[c] = hi[c]
				var p2a := p2
				p2a[c] = -hi[c]
				var p2b := p2
				p2b[c] = hi[c]
				_quad(st, p1a + off, p1b + off, p2b + off, p2a + off, n)
	# 8 corner triangles
	for sx in signs:
		for sy in signs:
			for sz in signs:
				var n := Vector3(sx, sy, sz).normalized()
				var pa := Vector3(sx * h.x, sy * hi.y, sz * hi.z)
				var pb := Vector3(sx * hi.x, sy * h.y, sz * hi.z)
				var pc := Vector3(sx * hi.x, sy * hi.y, sz * h.z)
				_tri(st, pa + off, pb + off, pc + off, n)


static func _emit_cyl(st: SurfaceTool, r: float, h: float, segs: int, bevel: float, off: Vector3) -> void:
	var hh := h * 0.5
	var bv := clampf(bevel, 0.0, minf(r, hh) * 0.9)
	var ylo := -hh + bv
	var yhi := hh - bv
	var rin := r - bv
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		# side
		_quad_n(st, [d0 * r + Vector3(0, ylo, 0) + off, d1 * r + Vector3(0, ylo, 0) + off,
				d1 * r + Vector3(0, yhi, 0) + off, d0 * r + Vector3(0, yhi, 0) + off],
				[d0, d1, d1, d0])
		if bv > 0.0001:
			var nt0 := (d0 + Vector3.UP).normalized()
			var nt1 := (d1 + Vector3.UP).normalized()
			_quad_n(st, [d0 * r + Vector3(0, yhi, 0) + off, d1 * r + Vector3(0, yhi, 0) + off,
					d1 * rin + Vector3(0, hh, 0) + off, d0 * rin + Vector3(0, hh, 0) + off],
					[nt0, nt1, nt1, nt0])
			var nb0 := (d0 + Vector3.DOWN).normalized()
			var nb1 := (d1 + Vector3.DOWN).normalized()
			_quad_n(st, [d0 * r + Vector3(0, ylo, 0) + off, d1 * r + Vector3(0, ylo, 0) + off,
					d1 * rin + Vector3(0, -hh, 0) + off, d0 * rin + Vector3(0, -hh, 0) + off],
					[nb0, nb1, nb1, nb0])
		# caps
		_tri(st, Vector3(0, hh, 0) + off, d0 * rin + Vector3(0, hh, 0) + off,
				d1 * rin + Vector3(0, hh, 0) + off, Vector3.UP)
		_tri(st, Vector3(0, -hh, 0) + off, d0 * rin + Vector3(0, -hh, 0) + off,
				d1 * rin + Vector3(0, -hh, 0) + off, Vector3.DOWN)


static func _uv(p: Vector3, n: Vector3) -> Vector2:
	var an := n.abs()
	if an.x >= an.y and an.x >= an.z:
		return Vector2(p.z, -p.y)
	if an.y >= an.z:
		return Vector2(p.x, p.z)
	return Vector2(p.x, -p.y)


## Godot front faces are clockwise; flip any triangle whose winding disagrees with n.
static func _tri_n(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3,
		na: Vector3, nb: Vector3, nc: Vector3) -> void:
	var avg := na + nb + nc
	if (b - a).cross(c - a).dot(avg) > 0.0:
		var t := b
		b = c
		c = t
		var tn := nb
		nb = nc
		nc = tn
	st.set_normal(na)
	st.set_uv(_uv(a, na))
	st.add_vertex(a)
	st.set_normal(nb)
	st.set_uv(_uv(b, nb))
	st.add_vertex(b)
	st.set_normal(nc)
	st.set_uv(_uv(c, nc))
	st.add_vertex(c)


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	_tri_n(st, a, b, c, n, n, n)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	_tri_n(st, a, b, c, n, n, n)
	_tri_n(st, a, c, d, n, n, n)


static func _quad_n(st: SurfaceTool, p: Array, n: Array) -> void:
	_tri_n(st, p[0], p[1], p[2], n[0], n[1], n[2])
	_tri_n(st, p[0], p[2], p[3], n[0], n[2], n[3])
