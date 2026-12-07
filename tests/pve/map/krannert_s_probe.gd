extends "res://tools/map/capture_tour.gd"
## landmarks-c frustum probe for bld_c_krannert_s oddities (orange sky ribbon + near-black lawn shadow).
## Run: capture.ps1-style launch with -s res://tests/pve/map/krannert_s_probe.gd -- --views=bld_c_krannert_s --tag=kprobe
## After the normal capture it casts rays through screen pixels and reports GeometryInstance3D AABB hits
## (differential vs control pixels) + occluders between dark-lawn points and the audit sun.

const RIBBON_PX: Array = [Vector2(880, 46), Vector2(960, 84), Vector2(1020, 76), Vector2(1045, 40), Vector2(1080, 18), Vector2(860, 10)]
const SKY_CTRL_PX: Array = [Vector2(300, 120), Vector2(600, 200), Vector2(1400, 120), Vector2(1300, 60)]
const DARK_PX: Array = [Vector2(800, 820), Vector2(500, 870), Vector2(1100, 760), Vector2(1400, 860), Vector2(950, 650)]
const LIT_PX: Array = [Vector2(150, 720), Vector2(300, 640), Vector2(600, 640)]

var _geoms: Array = []


func _capture_view(v: Dictionary, out_dir: String) -> void:
	await super._capture_view(v, out_dir)
	await _bisect_all()


func _owner_script(n: Node) -> String:
	var c: Node = n
	while c != null:
		var s: Script = c.get_script() as Script
		if s != null and s.resource_path != "":
			return "%s (on %s)" % [s.resource_path, c.name]
		c = c.get_parent()
	return "<none>"


func _desc(g: GeometryInstance3D) -> String:
	var mat: String = ""
	if g is MeshInstance3D and (g as MeshInstance3D).mesh != null:
		var m: Mesh = (g as MeshInstance3D).mesh
		var sm: Material = (g as MeshInstance3D).get_active_material(0)
		mat = " mesh=%s surf=%d mat0=%s" % [m.get_class(), m.get_surface_count(), (sm.resource_path if sm != null and sm.resource_path != "" else (sm.get_class() if sm != null else "null"))]
		if sm is ShaderMaterial and (sm as ShaderMaterial).shader != null:
			mat += " shader=" + (sm as ShaderMaterial).shader.resource_path
		elif sm is StandardMaterial3D:
			mat += " albedo=%s" % (sm as StandardMaterial3D).albedo_color
	var ab: AABB = g.global_transform * g.get_aabb()
	return "%s [%s] cast=%d aabb=%s%s script=%s" % [g.get_path(), g.get_class(), g.cast_shadow, ab, mat, _owner_script(g)]


func _collect() -> void:
	_geoms.clear()
	for n in root.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.is_visible_in_tree():
			_geoms.append(g)


func _hits(from: Vector3, dir: Vector3, length: float) -> Dictionary:
	var out: Dictionary = {}
	var to: Vector3 = from + dir * length
	for g: GeometryInstance3D in _geoms:
		if not is_instance_valid(g):
			continue
		var inv: Transform3D = g.global_transform.affine_inverse()
		var lf: Vector3 = inv * from
		var lt: Vector3 = inv * to
		var ab: AABB = g.get_aabb()
		if ab.size == Vector3.ZERO:
			continue
		var hp: Variant = ab.grow(0.05).intersects_segment(lf, lt)
		if hp != null or ab.has_point(lf):
			out[g] = (g.global_transform * (hp as Vector3)).distance_to(from) if hp != null else 0.0
	return out


func _phys(from: Vector3, to: Vector3) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = _cam.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_areas = false
	return space.intersect_ray(q)


func _px(p: Vector2) -> Vector2:
	var vs: Vector2 = root.get_viewport().get_visible_rect().size
	return Vector2(p.x / 1600.0 * vs.x, p.y / 900.0 * vs.y)


func _probe() -> void:
	_collect()
	_log("[probe] geoms=%d cam=%s sun_dir(travel)=%s" % [_geoms.size(), _cam.global_position, -_sun.global_transform.basis.z])
	# ---- environment / GI context
	if _env != null:
		_log("[probe] env ambient_source=%d ambient_energy=%.2f ambient_color=%s sky_contrib=%.2f ssao=%s ssil=%s sdfgi=%s tonemap=%d" % [
			_env.ambient_light_source, _env.ambient_light_energy, _env.ambient_light_color, _env.ambient_light_sky_contribution,
			_env.ssao_enabled, _env.ssil_enabled, _env.sdfgi_enabled, _env.tonemap_mode])
	for cls in ["ReflectionProbe", "VoxelGI", "LightmapGI", "DirectionalLight3D"]:
		for n in root.find_children("*", cls, true, false):
			var n3 := n as Node3D
			if n3.global_position.distance_to(_cam.global_position) < 800.0 or cls == "DirectionalLight3D":
				_log("[probe] %s %s vis=%s pos=%s" % [cls, n3.get_path(), n3.is_visible_in_tree(), n3.global_position])
	# ---- ribbon: differential sky rays
	var ctrl: Dictionary = {}
	for p: Vector2 in SKY_CTRL_PX:
		var sp: Vector2 = _px(p)
		for g in _hits(_cam.project_ray_origin(sp), _cam.project_ray_normal(sp), 9000.0):
			ctrl[g] = true
	var rib: Dictionary = {}
	for p: Vector2 in RIBBON_PX:
		var sp: Vector2 = _px(p)
		var o: Vector3 = _cam.project_ray_origin(sp)
		var d: Vector3 = _cam.project_ray_normal(sp)
		var ph: Dictionary = _phys(o, o + d * 9000.0)
		if not ph.is_empty():
			_log("[probe] ribbon px %s phys hit %s at %s" % [p, (ph.collider as Node).get_path(), ph.position])
		var h: Dictionary = _hits(o, d, 9000.0)
		for g in h:
			if not ctrl.has(g):
				rib[g] = int(rib.get(g, 0)) + 1
	_log("[probe] ribbon candidates (not in sky control): %d" % rib.size())
	var rk: Array = rib.keys()
	rk.sort_custom(func(a, b): return int(rib[a]) > int(rib[b]))
	for g in rk.slice(0, 25):
		_log("[probe]   RIB n=%d %s" % [rib[g], _desc(g)])
	# ---- shadow: ground points + occluders toward sun
	var to_sun: Vector3 = _sun.global_transform.basis.z.normalized()
	var lit_occ: Dictionary = {}
	for p: Vector2 in LIT_PX:
		var sp: Vector2 = _px(p)
		var o: Vector3 = _cam.project_ray_origin(sp)
		var ph: Dictionary = _phys(o, o + _cam.project_ray_normal(sp) * 2000.0)
		if ph.is_empty():
			continue
		var gp: Vector3 = ph.position + Vector3.UP * 0.05
		for g in _hits(gp, to_sun, 1500.0):
			lit_occ[g] = true
	var dark_occ: Dictionary = {}
	for p: Vector2 in DARK_PX:
		var sp: Vector2 = _px(p)
		var o: Vector3 = _cam.project_ray_origin(sp)
		var ph: Dictionary = _phys(o, o + _cam.project_ray_normal(sp) * 2000.0)
		if ph.is_empty():
			_log("[probe] dark px %s: no ground phys hit" % p)
			continue
		var gp: Vector3 = ph.position + Vector3.UP * 0.05
		_log("[probe] dark px %s ground=%s collider=%s" % [p, ph.position, (ph.collider as Node).get_path()])
		var sh: Dictionary = _phys(gp, gp + to_sun * 1500.0)
		if not sh.is_empty():
			_log("[probe]   phys occluder %s at %s script=%s" % [(sh.collider as Node).get_path(), sh.position, _owner_script(sh.collider)])
		# geometry covering the ground point itself (overlay decals / dark planes)
		for g: GeometryInstance3D in _geoms:
			var ab: AABB = g.global_transform * g.get_aabb()
			if ab.size.y < 3.0 and ab.grow(0.3).has_point(ph.position) and ab.size.x < 400.0:
				_log("[probe]   covers ground: %s" % _desc(g))
		for g in _hits(gp, to_sun, 1500.0):
			if not lit_occ.has(g):
				dark_occ[g] = int(dark_occ.get(g, 0)) + 1
	_log("[probe] shadow occluder candidates (not over lit pts): %d" % dark_occ.size())
	var dk: Array = dark_occ.keys()
	dk.sort_custom(func(a, b): return int(dark_occ[a]) > int(dark_occ[b]))
	for g in dk.slice(0, 25):
		_log("[probe]   OCC n=%d %s" % [dark_occ[g], _desc(g)])


# ---------------------------------------------------------------- visibility bisection
# Hide groups of Node3D units, re-render, sample pixels; binary-search the unit whose hiding removes the artifact.

func _sample(p: Vector2) -> Color:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	var sx: float = img.get_width() / 1600.0
	var sy: float = img.get_height() / 900.0
	var acc := Color(0, 0, 0, 0)
	var n: int = 0
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			acc += img.get_pixel(clampi(int(p.x * sx) + dx, 0, img.get_width() - 1), clampi(int(p.y * sy) + dy, 0, img.get_height() - 1))
			n += 1
	return acc / float(n)


var _mode: String = "ribbon"
var _rib_px: Vector2 = Vector2(990, 82)


func _find_ribbon_px() -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	var sx: float = img.get_width() / 1600.0
	var sy: float = img.get_height() / 900.0
	var best: int = 0
	for y in range(4, 120, 2):
		for x in range(800, 1150, 2):
			var c: Color = img.get_pixel(int(x * sx), int(y * sy))
			if c.r > c.b + 0.2 and c.r > 0.45:
				var n: int = 0
				for dx in range(-3, 4):
					for dy in range(-3, 4):
						var d: Color = img.get_pixel(clampi(int(x * sx) + dx, 0, img.get_width() - 1), clampi(int(y * sy) + dy, 0, img.get_height() - 1))
						if d.r > d.b + 0.2:
							n += 1
				if n > best:
					best = n
					_rib_px = Vector2(x, y)
	_log("[bisect] ribbon pixel %s (score %d)" % [_rib_px, best])


func _env_tests() -> void:
	_mode = "shadow"
	var base: Color = await _sample(Vector2(800, 820))
	var ref: Color = await _sample(Vector2(1450, 700))
	_log("[envtest] base dark=%s treeshadow_ref=%s" % [base, ref])
	if _env != null:
		_env.sdfgi_enabled = false
		await _frames(30)
		_log("[envtest] sdfgi OFF dark=%s ref=%s" % [await _sample(Vector2(800, 820)), await _sample(Vector2(1450, 700))])
		_env.sdfgi_enabled = true
		_env.ssao_enabled = false
		await _frames(30)
		_log("[envtest] ssao OFF dark=%s ref=%s" % [await _sample(Vector2(800, 820)), await _sample(Vector2(1450, 700))])
		_env.ssao_enabled = true
		await _frames(30)
	_sun.shadow_enabled = false
	await _frames(4)
	_log("[envtest] sun shadow OFF dark=%s ref=%s" % [await _sample(Vector2(800, 820)), await _sample(Vector2(1450, 700))])
	_sun.shadow_enabled = true
	await _frames(4)
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://build/captures/map/kprobe3/after_env.png"))


func _artifact_present() -> bool:
	await _frames(3)
	if _mode == "ribbon":
		var c: Color = await _sample(_rib_px)
		return c.r > c.b + 0.08
	var a: Color = await _sample(Vector2(800, 820))
	var lum: float = a.r * 0.3 + a.g * 0.59 + a.b * 0.11
	return not (lum > 0.15 and a.g > a.b)


func _units(parent: Node) -> Array:
	var out: Array = []
	for c in parent.get_children():
		if c == _cam or c == _sun or c == _focus:
			continue
		if c is Node3D:
			if (c as Node3D).visible:
				out.append(c)
		elif not (c is CanvasItem) and c.get_child_count() > 0:
			out.append_array(_units(c))
	return out


func _set_vis(list: Array, v: bool) -> void:
	for n in list:
		if is_instance_valid(n):
			(n as Node3D).visible = v


func _search(list: Array) -> Node3D:
	if list.is_empty():
		return null
	_set_vis(list, false)
	var present: bool = await _artifact_present()
	_set_vis(list, true)
	if present:
		return null
	if list.size() == 1:
		return list[0]
	var h: int = list.size() / 2
	var r: Node3D = await _search(list.slice(0, h))
	if r == null:
		r = await _search(list.slice(h))
	if r == null:
		_log("[bisect] artifact removed only by combined set of %d units (first=%s)" % [list.size(), (list[0] as Node).get_path()])
	return r


func _bisect(mode: String) -> void:
	_mode = mode
	var base: bool = await _artifact_present()
	_log("[bisect] %s present at baseline: %s" % [mode, base])
	if not base:
		return
	var node: Node = _world
	for depth in 12:
		var hit: Node3D = await _search(_units(node))
		if hit == null:
			break
		node = hit
		_log("[bisect] %s depth %d -> %s [%s] script=%s" % [mode, depth, hit.get_path(), hit.get_class(), _owner_script(hit)])
	if node is GeometryInstance3D:
		_log("[bisect] %s LEAF %s" % [mode, _desc(node as GeometryInstance3D)])
	else:
		for g in node.find_children("*", "GeometryInstance3D", true, false):
			if (g as GeometryInstance3D).is_visible_in_tree():
				_log("[bisect] %s   child geom %s" % [mode, _desc(g as GeometryInstance3D)])
				break


func _bisect_all() -> void:
	_collect()
	var c1: Color = await _sample(Vector2(990, 82))
	var c2: Color = await _sample(Vector2(800, 820))
	_log("[bisect] px ribbon=%s shadow=%s eye=%s ground_td=%.2f" % [c1, c2, _cam.global_position, _ground(282, 470)])
	await _find_ribbon_px()
	_ribbon_tri()
	await _sdfgi_probe()
	return
	# sun-ray occluders for the dark lawn using the terrain height (no physics needed)
	var to_sun: Vector3 = _sun.global_transform.basis.z.normalized()
	for gx: float in [285.0, 290.0, 278.0]:
		for gz: float in [462.0, 455.0]:
			var gp := Vector3(gx, _ground(gx, gz) + 0.1, gz)
			var h: Dictionary = _hits(gp, to_sun, 800.0)
			var names: PackedStringArray = []
			for g in h:
				var ab: AABB = (g as GeometryInstance3D).global_transform * (g as GeometryInstance3D).get_aabb()
				if ab.size.length() < 600.0 and (g as GeometryInstance3D).cast_shadow != 0:
					names.append("%s@%.0fm" % [(g as Node).get_path(), float(h[g])])
			_log("[sunray] from %s: %s" % [gp, ", ".join(names)])


func _ribbon_tri() -> void:
	var mi := _world.get_node_or_null("CampusRoot/ChunkStreamer3D/Chunk_1_3/ChunkBuildings_1_3/BuildingsMesh") as MeshInstance3D
	if mi == null:
		_log("[ribtri] mesh missing")
		return
	for px: Vector2 in [_rib_px, _rib_px + Vector2(-2, 1), Vector2(1045, 40), Vector2(960, 84), Vector2(880, 46)]:
		var sp: Vector2 = _px(px)
		var inv: Transform3D = mi.global_transform.affine_inverse()
		var o: Vector3 = inv * _cam.project_ray_origin(sp)
		var d: Vector3 = (inv.basis * _cam.project_ray_normal(sp)).normalized()
		var best: float = INF
		var info: String = "none"
		for si in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var cols: Variant = arr[Mesh.ARRAY_COLOR]
			var n: int = idx.size() if idx.size() > 0 else v.size()
			for t in range(0, n - 2, 3):
				var a: int = idx[t] if idx.size() > 0 else t
				var b: int = idx[t + 1] if idx.size() > 0 else t + 1
				var c: int = idx[t + 2] if idx.size() > 0 else t + 2
				var h: Variant = Geometry3D.ray_intersects_triangle(o, d, v[a], v[b], v[c])
				if h == null:
					h = Geometry3D.ray_intersects_triangle(o, d, v[a], v[c], v[b])
				if h != null:
					var dist: float = o.distance_to(h)
					if dist < best:
						best = dist
						var mat: Material = mi.get_active_material(si)
						var col: String = "-"
						if cols != null and (cols as PackedColorArray).size() > a:
							col = str((cols as PackedColorArray)[a])
						var mname: String = str(mat)
						if mat is ShaderMaterial:
							mname = (mat as ShaderMaterial).shader.resource_path
						info = "surf=%d mat=%s tri=%d v=%s %s %s col=%s hit=%s" % [si, mname, t / 3, mi.global_transform * v[a], mi.global_transform * v[b], mi.global_transform * v[c], col, mi.global_transform * (h as Vector3)]
		_log("[ribtri] px %s dist=%.1f %s" % [px, best, info])


func _sdfgi_reset() -> void:
	_env.sdfgi_enabled = false
	await _frames(2)
	_env.sdfgi_enabled = true
	await _frames(45)


func _dark_lum() -> float:
	var a: Color = await _sample(Vector2(800, 820))
	return a.r * 0.3 + a.g * 0.59 + a.b * 0.11


func _sdfgi_probe() -> void:
	if _env == null:
		return
	_log("[sdfgi] cascades=%d min_cell=%.2f y_scale=%d occlusion=%s read_sky=%s energy=%.2f bounce=%.2f normal_bias=%.2f probe_bias=%.2f cascade0_dist=%.1f" % [
		_env.sdfgi_cascades, _env.sdfgi_min_cell_size, _env.sdfgi_y_scale, _env.sdfgi_use_occlusion, _env.sdfgi_read_sky_light,
		_env.sdfgi_energy, _env.sdfgi_bounce_feedback, _env.sdfgi_normal_bias, _env.sdfgi_probe_bias, _env.sdfgi_cascade0_distance])
	await _sdfgi_reset()
	_log("[sdfgi] after reset dark lum=%.3f" % await _dark_lum())
	var eye0: Vector3 = _cam.global_position
	for dy: float in [3.0, 12.0, 40.0]:
		_cam.global_position = eye0 + Vector3(0, dy, 0)
		await _frames(45)
		var up_img: Image = root.get_viewport().get_texture().get_image()
		up_img.save_png(ProjectSettings.globalize_path("res://build/captures/map/%s/up_%d.png" % [_tag, int(dy)]))
		_cam.global_position = eye0
		await _frames(3)
		_log("[sdfgi] after cam visit +%.0fm, back at eye: dark lum=%.3f" % [dy, await _dark_lum()])
	_env.sdfgi_use_occlusion = not _env.sdfgi_use_occlusion
	await _sdfgi_reset()
	_log("[sdfgi] use_occlusion=%s dark lum=%.3f" % [_env.sdfgi_use_occlusion, await _dark_lum()])
	_env.sdfgi_use_occlusion = not _env.sdfgi_use_occlusion
	var gis: Array = []
	for g: GeometryInstance3D in _geoms:
		if is_instance_valid(g) and g.gi_mode != GeometryInstance3D.GI_MODE_DISABLED:
			gis.append(g)
	_log("[sdfgi] GI contributors=%d" % gis.size())
	var found: Array = await _gi_search(gis)
	for g in found:
		_log("[sdfgi] CULPRIT %s gi_mode=%d" % [_desc(g), (g as GeometryInstance3D).gi_mode])


func _set_gi(list: Array, mode: int) -> void:
	for g in list:
		if is_instance_valid(g):
			(g as GeometryInstance3D).gi_mode = mode


func _gi_ok_without(list: Array) -> bool:
	var saved: Array = []
	for g in list:
		saved.append((g as GeometryInstance3D).gi_mode)
	_set_gi(list, GeometryInstance3D.GI_MODE_DISABLED)
	await _sdfgi_reset()
	var lum: float = await _dark_lum()
	for i in list.size():
		if is_instance_valid(list[i]):
			(list[i] as GeometryInstance3D).gi_mode = saved[i]
	return lum > 0.09


func _gi_search(list: Array) -> Array:
	if list.is_empty():
		return []
	if not await _gi_ok_without(list):
		_log("[sdfgi] disabling GI on %d instances does NOT fix it" % list.size())
		return []
	if list.size() == 1:
		return list
	var h: int = list.size() / 2
	var a: Array = list.slice(0, h)
	if await _gi_ok_without(a):
		return await _gi_search(a)
	var b: Array = list.slice(h)
	if await _gi_ok_without(b):
		return await _gi_search(b)
	_log("[sdfgi] needs both halves (%d + %d); first of each: %s | %s" % [a.size(), b.size(), (a[0] as Node).get_path(), (b[0] as Node).get_path()])
	return []
