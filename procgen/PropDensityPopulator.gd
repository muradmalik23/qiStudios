class_name PropDensityPopulator
extends RefCounted
## Modular M_DENSITY helper providing GLB-first + procedural fallback meshes
## for the 8 new campus street-furniture props and decoupled parked-sedan
## parking lights, plus reconciled VP01/VP03/VP08 framing island, lamp banner,
## campus kiosk, and street-edge clutter populators.
##
## All Mesh/Texture/Material caches are strictly static Resources (never Nodes)
## and are torn down cleanly via clear_cache() forwarded from PropBuilder.clear_cache().

const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")

static var _mesh_cache: Dictionary = {}
static var _tex_cache: Dictionary = {}
static var _mat_cache: Dictionary = {}


# ==============================================================================
# 1. Cache Lifecycle & Autoload-Safe GLB-First Helpers
# ==============================================================================

static func clear_cache() -> void:
	_mesh_cache.clear()
	_tex_cache.clear()
	_mat_cache.clear()


static func _vc(ao: float, weather: float, corruption: float = 0.0, sub_id: float = 0.0) -> Color:
	return ArchPrimitivesScript.encode_vcolor(ao, weather, corruption, clampf(sub_id, 0.0, 0.50))


static func _get_asset_registry() -> Node:
	var ml: MainLoop = Engine.get_main_loop()
	if ml is SceneTree:
		var root_vp: Window = (ml as SceneTree).root
		if root_vp != null:
			return root_vp.get_node_or_null("AssetRegistry")
	return null


static func _is_glb_import_ready(glb_path: String) -> bool:
	if glb_path.is_empty():
		return false
	if not OS.has_feature("standalone") and not FileAccess.file_exists(glb_path + ".import"):
		return false
	return ResourceLoader.exists(glb_path)


static func _is_texture_import_ready(tex_path: String) -> bool:
	if tex_path.is_empty():
		return false
	if not OS.has_feature("standalone") and not FileAccess.file_exists(tex_path + ".import"):
		return false
	return ResourceLoader.exists(tex_path)


static func _load_texture_safe(tex_path: String) -> Texture2D:
	if _tex_cache.has(tex_path):
		return _tex_cache[tex_path] as Texture2D
	if _is_texture_import_ready(tex_path):
		var res: Resource = ResourceLoader.load(tex_path)
		if res is Texture2D:
			_tex_cache[tex_path] = res
			return res as Texture2D
	return null


static func _try_get_glb_primary_mesh(asset_id: StringName) -> Mesh:
	var reg: Node = _get_asset_registry()
	if reg != null and reg.has_method(&"get_glb_primary_mesh"):
		var prim: Variant = reg.call(&"get_glb_primary_mesh", asset_id)
		if prim is Mesh and (prim as Mesh).get_surface_count() > 0:
			return prim as Mesh
	var glb_path: String = "res://assets/models/%s.glb" % String(asset_id)
	if not _is_glb_import_ready(glb_path):
		return null
	var res: Resource = ResourceLoader.load(glb_path)
	if not (res is PackedScene):
		return null
	var inst: Node = (res as PackedScene).instantiate()
	if inst == null:
		return null
	var extracted: Mesh = null
	var stack: Array[Node] = [inst]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				extracted = mi.mesh
				break
		for ch: Node in cur.get_children():
			stack.append(ch)
	inst.free()
	return extracted


static func _collect_glb_meshes_recursive(
	node: Node,
	parent_xf: Transform3D,
	out_entries: Array[Dictionary]
) -> void:
	var cur_xf: Transform3D = parent_xf
	if is_instance_valid(node) and node is Node3D:
		cur_xf = parent_xf * (node as Node3D).transform
	if is_instance_valid(node) and node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null and mi.mesh.get_surface_count() > 0:
			out_entries.append({"mesh": mi.mesh, "xform": cur_xf, "mi": mi})
	for child: Node in node.get_children():
		_collect_glb_meshes_recursive(child, cur_xf, out_entries)


static func _merge_entries_into_array_mesh(entries: Array[Dictionary], root_offset: Transform3D = Transform3D.IDENTITY) -> ArrayMesh:
	var tools_by_key: Dictionary = {}
	var mats_by_key: Dictionary = {}
	var key_order: Array[String] = []
	for entry: Dictionary in entries:
		var m: Mesh = entry["mesh"] as Mesh
		var xf: Transform3D = root_offset * (entry["xform"] as Transform3D)
		var mi: MeshInstance3D = entry.get("mi", null) as MeshInstance3D
		for si: int in range(m.get_surface_count()):
			var mat: Material = mi.get_surface_override_material(si) if mi != null else null
			if mat == null:
				mat = m.surface_get_material(si)
			var mat_id: int = mat.get_instance_id() if mat != null else 0
			var fmt_id: int = m.surface_get_format(si)
			var bkey: String = "%d_%d" % [mat_id, fmt_id]
			var st: SurfaceTool = tools_by_key.get(bkey, null) as SurfaceTool
			if st == null:
				st = SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				if mat != null:
					st.set_material(mat)
				tools_by_key[bkey] = st
				mats_by_key[bkey] = mat
				key_order.append(bkey)
			st.append_from(m, si, xf)

	var merged := ArrayMesh.new()
	for bkey: String in key_order:
		var st: SurfaceTool = tools_by_key[bkey] as SurfaceTool
		var mat: Material = mats_by_key[bkey] as Material
		var surf_idx: int = merged.get_surface_count()
		merged = st.commit(merged)
		if mat != null and merged.get_surface_count() > surf_idx:
			merged.surface_set_material(surf_idx, mat)
	return merged


static func _extract_glb_merged_mesh(asset_id: StringName, root_offset: Transform3D = Transform3D.IDENTITY) -> ArrayMesh:
	var glb_path: String = "res://assets/models/%s.glb" % String(asset_id)
	if not _is_glb_import_ready(glb_path):
		return null
	var res: Resource = ResourceLoader.load(glb_path)
	if not (res is PackedScene):
		return null
	var inst: Node = (res as PackedScene).instantiate()
	if inst == null:
		return null

	var entries: Array[Dictionary] = []
	for child: Node in inst.get_children():
		_collect_glb_meshes_recursive(child, Transform3D.IDENTITY, entries)
	if entries.is_empty() and is_instance_valid(inst) and inst is MeshInstance3D:
		var root_mi: MeshInstance3D = inst as MeshInstance3D
		if root_mi.mesh != null and root_mi.mesh.get_surface_count() > 0:
			entries.append({"mesh": root_mi.mesh, "xform": Transform3D.IDENTITY, "mi": root_mi})

	var merged: ArrayMesh = _merge_entries_into_array_mesh(entries, root_offset)
	inst.free()
	return merged if merged.get_surface_count() > 0 else null


static func get_checkpoint_gate_mesh() -> Mesh:
	var gk: StringName = &"density:checkpoint_gate:glb"
	if _mesh_cache.has(gk):
		return _mesh_cache[gk] as Mesh
	var gm: ArrayMesh = _extract_glb_merged_mesh(&"hero_checkpoint_gate")
	if gm != null:
		_mesh_cache[gk] = gm
		return gm

	var key: StringName = &"density:checkpoint_gate:fb"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_glow: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var cm_lo: Color = _vc(0.56, 0.30, 0.0, 0.30)
	var cm_hi: Color = _vc(0.88, 0.12, 0.0, 0.30)
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 4.2, -13.7), Vector3(5.4, 8.4, 5.8), cm_lo, cm_hi)
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 4.2, 13.7), Vector3(5.4, 8.4, 5.8), cm_lo, cm_hi)
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 8.2, 0.0), Vector3(4.2, 2.4, 31.0), cm_lo, cm_hi)
	ArchPrimitivesScript.add_box(st_glow, Vector3(0.0, 7.1, 0.0), Vector3(4.3, 0.25, 22.0), _vc(1.0, 0.0, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), mesh, false)
	ArchPrimitivesScript.commit_surface(st_glow, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.30, 0.20), 2.2), mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func get_district_archway_mesh() -> Mesh:
	var gk: StringName = &"density:district_archway:glb"
	if _mesh_cache.has(gk):
		return _mesh_cache[gk] as Mesh
	var gm: ArrayMesh = _extract_glb_merged_mesh(&"hero_purdue_archway")
	if gm != null:
		_mesh_cache[gk] = gm
		return gm

	var key: StringName = &"density:district_archway:fb"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh
	var st_brick: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_stone: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_box(st_brick, Vector3(-3.8, 3.2, 0.0), Vector3(1.8, 6.4, 1.8), _vc(0.58, 0.36, 0.0, 0.05), _vc(0.90, 0.14, 0.0, 0.05))
	ArchPrimitivesScript.add_box(st_brick, Vector3(3.8, 3.2, 0.0), Vector3(1.8, 6.4, 1.8), _vc(0.58, 0.36, 0.0, 0.05), _vc(0.90, 0.14, 0.0, 0.05))
	ArchPrimitivesScript.add_box(st_stone, Vector3(0.0, 6.4, 0.0), Vector3(9.8, 1.6, 2.0), _vc(0.72, 0.24, 0.0, 0.20), _vc(0.96, 0.08, 0.0, 0.20))
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_brick, MaterialLibraryScript.get_purdue_brick(&"default"), mesh, false)
	ArchPrimitivesScript.commit_surface(st_stone, MaterialLibraryScript.get_indiana_limestone(&"trim"), mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func get_parked_scooter_mesh() -> Mesh:
	var gk: StringName = &"density:parked_scooter:glb"
	if _mesh_cache.has(gk):
		return _mesh_cache[gk] as Mesh

	var body_path: String = "res://assets/models/veh_spin_scooter.glb"
	var wheel_path: String = "res://assets/models/veh_spin_scooter_wheel.glb"
	if _is_glb_import_ready(body_path):
		var body_res: Resource = ResourceLoader.load(body_path)
		if body_res is PackedScene:
			var body_inst: Node = (body_res as PackedScene).instantiate()
			if body_inst != null:
				var entries: Array[Dictionary] = []
				for child: Node in body_inst.get_children():
					_collect_glb_meshes_recursive(child, Transform3D.IDENTITY, entries)

				var wheel_inst: Node = null
				if _is_glb_import_ready(wheel_path):
					var wheel_res: Resource = ResourceLoader.load(wheel_path)
					if wheel_res is PackedScene:
						wheel_inst = (wheel_res as PackedScene).instantiate()
				if wheel_inst != null:
					var wheel_base: Array[Dictionary] = []
					for wchild: Node in wheel_inst.get_children():
						_collect_glb_meshes_recursive(wchild, Transform3D.IDENTITY, wheel_base)
					if wheel_base.is_empty() and is_instance_valid(wheel_inst) and wheel_inst is MeshInstance3D:
						var wmi: MeshInstance3D = wheel_inst as MeshInstance3D
						if wmi.mesh != null and wmi.mesh.get_surface_count() > 0:
							wheel_base.append({"mesh": wmi.mesh, "xform": Transform3D.IDENTITY, "mi": wmi})
					var wheel_sockets: Array[Vector3] = [
						Vector3(-0.30, 0.28, -0.46),
						Vector3(0.30, 0.28, -0.46),
						Vector3(-0.30, 0.28, 0.46),
						Vector3(0.30, 0.28, 0.46),
					]
					for ws: Vector3 in wheel_sockets:
						var wxf := Transform3D(Basis.IDENTITY, ws)
						for we: Dictionary in wheel_base:
							entries.append({
								"mesh": we["mesh"],
								"xform": wxf * (we["xform"] as Transform3D),
								"mi": we["mi"],
							})

				# Wheel sockets sit at Y=0.28 with wheel radius 0.18 => shift -0.10m so tires rest flush at Y=0.00m.
				var merged: ArrayMesh = _merge_entries_into_array_mesh(entries, Transform3D(Basis.IDENTITY, Vector3(0.0, -0.10, 0.0)))
				if wheel_inst != null:
					wheel_inst.free()
				body_inst.free()
				if merged.get_surface_count() > 0:
					_mesh_cache[gk] = merged
					return merged

	var key: StringName = &"density:parked_scooter:fb"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh
	var st_deck: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_accent: SurfaceTool = ArchPrimitivesScript.begin_surface()
	ArchPrimitivesScript.add_box(st_deck, Vector3(0.0, 0.20, 0.0), Vector3(0.36, 0.10, 1.12), _vc(0.60, 0.25, 0.0, 0.30), _vc(0.90, 0.10, 0.0, 0.30))
	ArchPrimitivesScript.add_box(st_deck, Vector3(0.0, 0.68, -0.42), Vector3(0.08, 0.96, 0.08), _vc(0.65, 0.20, 0.0, 0.30), _vc(0.92, 0.10, 0.0, 0.30))
	ArchPrimitivesScript.add_box(st_accent, Vector3(0.0, 1.14, -0.42), Vector3(0.56, 0.07, 0.08), _vc(0.95, 0.05, 0.0, 0.45), _vc(1.0, 0.0, 0.0, 0.45))
	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_deck, MaterialLibraryScript.get_dark_metal(), mesh, false)
	ArchPrimitivesScript.commit_surface(st_accent, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.42, 0.12), 1.4), mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func _add_quad_uv(
	st: SurfaceTool,
	p0: Vector3,
	uv0: Vector2,
	p1: Vector3,
	uv1: Vector2,
	p2: Vector3,
	uv2: Vector2,
	p3: Vector3,
	uv3: Vector2,
	desired_normal: Vector3,
	vc: Color
) -> void:
	var n: Vector3 = desired_normal.normalized()
	var c0: Vector3 = (p2 - p0).cross(p1 - p0)
	if c0.length_squared() > 1e-10:
		if c0.dot(n) >= 0.0:
			st.set_normal(n); st.set_uv(uv0); st.set_color(vc); st.add_vertex(p0)
			st.set_normal(n); st.set_uv(uv1); st.set_color(vc); st.add_vertex(p1)
			st.set_normal(n); st.set_uv(uv2); st.set_color(vc); st.add_vertex(p2)
		else:
			st.set_normal(n); st.set_uv(uv0); st.set_color(vc); st.add_vertex(p0)
			st.set_normal(n); st.set_uv(uv2); st.set_color(vc); st.add_vertex(p2)
			st.set_normal(n); st.set_uv(uv1); st.set_color(vc); st.add_vertex(p1)
	var c1: Vector3 = (p3 - p0).cross(p2 - p0)
	if c1.length_squared() > 1e-10:
		if c1.dot(n) >= 0.0:
			st.set_normal(n); st.set_uv(uv0); st.set_color(vc); st.add_vertex(p0)
			st.set_normal(n); st.set_uv(uv2); st.set_color(vc); st.add_vertex(p2)
			st.set_normal(n); st.set_uv(uv3); st.set_color(vc); st.add_vertex(p3)
		else:
			st.set_normal(n); st.set_uv(uv0); st.set_color(vc); st.add_vertex(p0)
			st.set_normal(n); st.set_uv(uv3); st.set_color(vc); st.add_vertex(p3)
			st.set_normal(n); st.set_uv(uv2); st.set_color(vc); st.add_vertex(p2)


static func _bind_surface_texture_if_missing(
	mesh: Mesh,
	mat_name_token: String,
	fallback_surface_idx: int,
	tex: Texture2D,
	emissive: bool,
	emissive_color: Color,
	emissive_energy: float,
	roughness_val: float,
	double_sided: bool
) -> Mesh:
	if mesh == null or tex == null:
		return mesh
	var surf_count: int = mesh.get_surface_count()
	var target_s: int = -1
	for s: int in range(surf_count):
		var m: Material = mesh.surface_get_material(s)
		if m is StandardMaterial3D:
			var sm: StandardMaterial3D = m as StandardMaterial3D
			if sm.resource_name == mat_name_token:
				target_s = s
				break
	if target_s < 0 and fallback_surface_idx >= 0 and fallback_surface_idx < surf_count:
		target_s = fallback_surface_idx
	if target_s < 0:
		return mesh
	var existing_mat: Material = mesh.surface_get_material(target_s)
	if existing_mat is StandardMaterial3D and (existing_mat as StandardMaterial3D).albedo_texture != null:
		return mesh
	var dup_mesh: Mesh = mesh.duplicate(false) as Mesh
	var mat: StandardMaterial3D = (
		(existing_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
		if existing_mat is StandardMaterial3D
		else StandardMaterial3D.new()
	)
	mat.albedo_texture = tex
	mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mat.roughness = roughness_val
	mat.metallic = 0.04
	mat.vertex_color_use_as_albedo = false
	if double_sided:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if emissive:
		mat.emission_enabled = true
		mat.emission = emissive_color
		mat.emission_texture = tex
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		mat.emission_energy_multiplier = emissive_energy
	dup_mesh.surface_set_material(target_s, mat)
	return dup_mesh


# ==============================================================================
# 2. Procedural Fallback Textures (Used Only When PNGs Are Pre-Import)
# ==============================================================================

static func _build_fallback_banner_texture() -> ImageTexture:
	var key: String = "fallback:lamp_banner"
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture
	var w: int = 64
	var h: int = 128
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var black_bg := Color(0.075, 0.080, 0.095, 1.0)
	var old_gold := Color(0.765, 0.625, 0.335, 1.0)
	var deep_gold := Color(0.560, 0.440, 0.215, 1.0)
	var ivory := Color(0.88, 0.86, 0.80, 1.0)
	img.fill(black_bg)
	for y: int in range(h):
		for x: int in range(w):
			if x < 4 or x >= w - 4 or y < 6 or y >= h - 6:
				img.set_pixel(x, y, old_gold)
			elif y >= 14 and y < 22 and x >= 8 and x < w - 8:
				img.set_pixel(x, y, deep_gold)
			elif y >= h - 24 and y < h - 14 and x >= 8 and x < w - 8:
				img.set_pixel(x, y, deep_gold)
			else:
				# Stylized central block-P crest & gold diagonal stripes
				var dx: int = x - 32
				var dy: int = y - 58
				var in_p_stem: bool = (dx >= -13 and dx <= -6 and dy >= -20 and dy <= 20)
				var in_p_top: bool = (dx >= -13 and dx <= 11 and dy >= -20 and dy <= -12)
				var in_p_mid: bool = (dx >= -13 and dx <= 11 and dy >= -3 and dy <= 4)
				var in_p_right: bool = (dx >= 4 and dx <= 11 and dy >= -20 and dy <= 4)
				if in_p_stem or in_p_top or in_p_mid or in_p_right:
					img.set_pixel(x, y, old_gold)
				elif y >= 86 and y <= 92 and x >= 14 and x < w - 14 and ((x / 4) % 2 == 0):
					img.set_pixel(x, y, ivory)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


static func _build_fallback_kiosk_texture() -> ImageTexture:
	var key: String = "fallback:campus_kiosk_panel"
	if _tex_cache.has(key):
		return _tex_cache[key] as ImageTexture
	var w: int = 128
	var h: int = 128
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color(0.11, 0.125, 0.15, 1.0)
	var header := Color(0.76, 0.62, 0.34, 1.0)
	var paper := Color(0.84, 0.80, 0.72, 1.0)
	var warm_map := Color(0.20, 0.24, 0.28, 1.0)
	var road_gold := Color(0.72, 0.58, 0.32, 1.0)
	img.fill(bg)
	for y: int in range(h):
		for x: int in range(w):
			if x < 4 or x >= w - 4 or y < 4 or y >= h - 4:
				img.set_pixel(x, y, header)
			elif y >= 6 and y < 22 and x >= 6 and x < w - 6:
				img.set_pixel(x, y, header if y < 10 else bg.lightened(0.08))
			elif y >= 28 and y < 86 and x >= 10 and x < 78:
				var is_grid: bool = ((x - 10) % 14 == 0) or ((y - 28) % 14 == 0)
				img.set_pixel(x, y, road_gold if is_grid else warm_map)
			elif y >= 28 and y < 54 and x >= 84 and x < 118:
				img.set_pixel(x, y, paper)
			elif y >= 60 and y < 86 and x >= 84 and x < 118:
				img.set_pixel(x, y, paper.darkened(0.12))
			elif y >= 94 and y < 118 and x >= 10 and x < 118:
				var line_m: int = (y - 94) % 8
				if line_m >= 2 and line_m <= 4 and x >= 14 and x < 112 and ((x / 5) % 2 == 0 or line_m == 3):
					img.set_pixel(x, y, paper)
	var tex: ImageTexture = ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex


# ==============================================================================
# 3. 8 New Prop Meshes (GLB-First + Clean Procedural Fallbacks) + Sedan Lights
# ==============================================================================

static func get_bike_rack_mesh() -> Mesh:
	var glb_key: StringName = &"density:bike_rack:glb"
	if _mesh_cache.has(glb_key):
		return _mesh_cache[glb_key] as Mesh
	var glb_mesh: Mesh = _try_get_glb_primary_mesh(&"prop_bike_rack")
	if glb_mesh != null:
		_mesh_cache[glb_key] = glb_mesh
		return glb_mesh

	var key: StringName = &"density:bike_rack:proc"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh

	var st_rack: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_frame: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_tire: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Galvanized steel base rails & 5 inverted-U loops (2.42 x 0.85 x 0.70m, min_y = 0.0)
	var cr0: Color = _vc(0.62, 0.24, 0.0, 0.35)
	var cr1: Color = _vc(0.94, 0.08, 0.0, 0.35)
	ArchPrimitivesScript.add_box(st_rack, Vector3(0.0, 0.04, -0.30), Vector3(2.40, 0.08, 0.10), cr0, cr1)
	ArchPrimitivesScript.add_box(st_rack, Vector3(0.0, 0.04, 0.30), Vector3(2.40, 0.08, 0.10), cr0, cr1)
	for hi: int in range(5):
		var hx: float = -1.00 + float(hi) * 0.50
		ArchPrimitivesScript.add_box(st_rack, Vector3(hx, 0.43, -0.28), Vector3(0.065, 0.70, 0.065), cr0, cr1)
		ArchPrimitivesScript.add_box(st_rack, Vector3(hx, 0.43, 0.28), Vector3(0.065, 0.70, 0.065), cr0, cr1)
		ArchPrimitivesScript.add_box(st_rack, Vector3(hx, 0.815, 0.0), Vector3(0.065, 0.065, 0.62), cr0, cr1)

	# 2 sculpted parked commuter bicycles docked in bays (-0.52m and +0.52m)
	var cf0: Color = _vc(0.64, 0.22, 0.0, 0.40)
	var cf1: Color = _vc(0.95, 0.08, 0.0, 0.40)
	var ct0: Color = _vc(0.45, 0.35, 0.0, 0.30)
	var ct1: Color = _vc(0.78, 0.18, 0.0, 0.30)
	var wheel_b := Basis(Vector3.FORWARD, PI * 0.5)
	for bi: int in range(2):
		var bx: float = -0.52 if bi == 0 else 0.52
		var dir_z: float = 1.0 if bi == 0 else -1.0
		var lean_x: float = 0.04 if bi == 0 else -0.04
		# Front & rear wheels resting cleanly at Y=0.0 (r=0.31m -> center Y=0.31m)
		ArchPrimitivesScript.add_cylinder(st_tire, Vector3(bx - 0.04, 0.31, dir_z * 0.42), 0.31, 0.31, 0.08, 10, true, true, ct0, ct1, wheel_b)
		ArchPrimitivesScript.add_cylinder(st_tire, Vector3(bx - 0.04, 0.31, -dir_z * 0.46), 0.31, 0.31, 0.08, 10, true, true, ct0, ct1, wheel_b)
		# Diamond bicycle frame, fork, handlebars & saddle
		ArchPrimitivesScript.add_box(st_frame, Vector3(bx + lean_x, 0.68, -dir_z * 0.04), Vector3(0.045, 0.045, 0.72), cf0, cf1)
		ArchPrimitivesScript.add_box(st_frame, Vector3(bx + lean_x, 0.52, -dir_z * 0.24), Vector3(0.045, 0.56, 0.045), cf0, cf1)
		ArchPrimitivesScript.add_box(st_frame, Vector3(bx + lean_x, 0.54, dir_z * 0.36), Vector3(0.055, 0.62, 0.055), cf0, cf1)
		ArchPrimitivesScript.add_box(st_frame, Vector3(bx + lean_x, 0.89, dir_z * 0.34), Vector3(0.46, 0.04, 0.04), cf0, cf1)
		ArchPrimitivesScript.add_box(st_tire, Vector3(bx + lean_x, 0.84, -dir_z * 0.26), Vector3(0.14, 0.055, 0.24), ct0, ct1)

	var tire_mat := _mat_cache.get(&"density_rubber_tire", null) as StandardMaterial3D
	if tire_mat == null:
		tire_mat = StandardMaterial3D.new()
		tire_mat.albedo_color = Color(0.09, 0.095, 0.105, 1.0)
		tire_mat.roughness = 0.68
		tire_mat.metallic = 0.05
		tire_mat.vertex_color_use_as_albedo = false
		_mat_cache[&"density_rubber_tire"] = tire_mat

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_rack, MaterialLibraryScript.get_dark_metal(), mesh, false)
	ArchPrimitivesScript.commit_surface(st_frame, MaterialLibraryScript.get_bronze_gold_metal(), mesh, false)
	ArchPrimitivesScript.commit_surface(st_tire, tire_mat, mesh, true, 38.0)
	_mesh_cache[key] = mesh
	return mesh


static func get_lamp_banner_mesh() -> Mesh:
	var glb_key: StringName = &"density:lamp_banner:glb"
	if _mesh_cache.has(glb_key):
		return _mesh_cache[glb_key] as Mesh
	var banner_tex: Texture2D = _load_texture_safe("res://assets/textures/props/purdue_lamp_banner.png")
	if banner_tex == null:
		banner_tex = _build_fallback_banner_texture()
	var glb_mesh: Mesh = _try_get_glb_primary_mesh(&"prop_lamp_banner")
	if glb_mesh != null:
		glb_mesh = _bind_surface_texture_if_missing(
			glb_mesh,
			"Mat_lamp_banner",
			1,
			banner_tex,
			false,
			Color.BLACK,
			0.0,
			0.58,
			true
		)
		_mesh_cache[glb_key] = glb_mesh
		return glb_mesh

	var key: StringName = &"density:lamp_banner:proc"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh

	var st_iron: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cloth: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var c0: Color = _vc(0.60, 0.26, 0.0, 0.35)
	var c1: Color = _vc(0.94, 0.08, 0.0, 0.35)

	# Pole collar clamp + upper & lower horizontal cantilever arms (1.16 x 1.32 x 0.14m, min_y = 0.0)
	ArchPrimitivesScript.add_cylinder(st_iron, Vector3(0.0, 0.0, 0.0), 0.115, 0.115, 0.14, 8, true, true, c0, c1)
	ArchPrimitivesScript.add_cylinder(st_iron, Vector3(0.0, 1.18, 0.0), 0.115, 0.115, 0.14, 8, true, true, c0, c1)
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 0.07, 0.0), Vector3(1.14, 0.04, 0.04), c0, c1)
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 1.25, 0.0), Vector3(1.14, 0.04, 0.04), c0, c1)

	# Twin vertical Old Gold & Black banners (-X and +X of pole) with explicit upright UVs
	var vc_w := Color(1.0, 1.0, 1.0, 1.0)
	for side: float in [-1.0, 1.0]:
		var x_in: float = side * 0.16
		var x_out: float = side * 0.54
		var xa: float = minf(x_in, x_out)
		var xb: float = maxf(x_in, x_out)
		var z_bow: float = 0.025 * side
		_add_quad_uv(
			st_cloth,
			Vector3(xa, 0.09, 0.015), Vector2(0.0, 1.0),
			Vector3(xb, 0.09, 0.015 + z_bow), Vector2(1.0, 1.0),
			Vector3(xb, 1.23, 0.015 + z_bow), Vector2(1.0, 0.0),
			Vector3(xa, 1.23, 0.015), Vector2(0.0, 0.0),
			Vector3.BACK,
			vc_w
		)
		_add_quad_uv(
			st_cloth,
			Vector3(xb, 0.09, -0.015 + z_bow), Vector2(0.0, 1.0),
			Vector3(xa, 0.09, -0.015), Vector2(1.0, 1.0),
			Vector3(xa, 1.23, -0.015), Vector2(1.0, 0.0),
			Vector3(xb, 1.23, -0.015 + z_bow), Vector2(0.0, 0.0),
			Vector3.FORWARD,
			vc_w
		)

	var cloth_mat := StandardMaterial3D.new()
	cloth_mat.albedo_texture = banner_tex
	cloth_mat.albedo_color = Color(0.92, 0.90, 0.86, 1.0)
	cloth_mat.roughness = 0.58
	cloth_mat.metallic = 0.02
	cloth_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth_mat.vertex_color_use_as_albedo = false

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_iron, MaterialLibraryScript.get_dark_metal(), mesh, true, 38.0)
	ArchPrimitivesScript.commit_surface(st_cloth, cloth_mat, mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func get_campus_kiosk_mesh() -> Mesh:
	var glb_key: StringName = &"density:campus_kiosk:glb"
	if _mesh_cache.has(glb_key):
		return _mesh_cache[glb_key] as Mesh
	var panel_tex: Texture2D = _load_texture_safe("res://assets/textures/props/campus_kiosk_panel.png")
	if panel_tex == null:
		panel_tex = _build_fallback_kiosk_texture()
	var glb_mesh: Mesh = _try_get_glb_primary_mesh(&"prop_campus_kiosk")
	if glb_mesh != null:
		glb_mesh = _bind_surface_texture_if_missing(
			glb_mesh,
			"Mat_kiosk_panel",
			2,
			panel_tex,
			true,
			Color(1.0, 0.94, 0.84, 1.0),
			0.72,
			0.24,
			false
		)
		_mesh_cache[glb_key] = glb_mesh
		return glb_mesh

	var key: StringName = &"density:campus_kiosk:proc"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh

	var st_stone: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_iron: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_panel: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var cs0: Color = _vc(0.60, 0.34, 0.0, 0.20)
	var cs1: Color = _vc(0.94, 0.10, 0.0, 0.20)
	var ci0: Color = _vc(0.58, 0.28, 0.0, 0.35)
	var ci1: Color = _vc(0.94, 0.08, 0.0, 0.35)

	# Indiana limestone plinth (1.32 x 0.48 x 0.68m, min_y = 0.0)
	ArchPrimitivesScript.add_box(st_stone, Vector3(0.0, 0.24, 0.0), Vector3(1.28, 0.48, 0.64), cs0, cs1)
	ArchPrimitivesScript.add_box(st_stone, Vector3(0.0, 0.51, 0.0), Vector3(1.34, 0.08, 0.70), cs0, cs1)

	# Dark cast-iron side posts, display housing & pitched hip roof cap (H = 2.58m)
	for sx: float in [-0.58, 0.58]:
		ArchPrimitivesScript.add_box(st_iron, Vector3(sx, 1.40, 0.0), Vector3(0.11, 1.72, 0.24), ci0, ci1)
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 1.42, 0.0), Vector3(1.06, 1.38, 0.16), ci0, ci1)
	ArchPrimitivesScript.add_box(st_iron, Vector3(0.0, 2.26, 0.0), Vector3(1.36, 0.10, 0.72), ci0, ci1)
	ArchPrimitivesScript.add_tapered_prism(st_iron, Vector3(0.0, 2.31, 0.0), Vector2(1.36, 0.72), Vector2(0.42, 0.14), 0.27, ci0, ci1)

	# Front (+Z) and Back (-Z) backlit display quads (0 extra shadow lights!)
	var vc_w := Color(1.0, 1.0, 1.0, 1.0)
	_add_quad_uv(
		st_panel,
		Vector3(-0.48, 0.80, 0.095), Vector2(0.0, 1.0),
		Vector3(0.48, 0.80, 0.095), Vector2(1.0, 1.0),
		Vector3(0.48, 2.04, 0.095), Vector2(1.0, 0.0),
		Vector3(-0.48, 2.04, 0.095), Vector2(0.0, 0.0),
		Vector3.BACK,
		vc_w
	)
	_add_quad_uv(
		st_panel,
		Vector3(0.48, 0.80, -0.095), Vector2(0.0, 1.0),
		Vector3(-0.48, 0.80, -0.095), Vector2(1.0, 1.0),
		Vector3(-0.48, 2.04, -0.095), Vector2(1.0, 0.0),
		Vector3(0.48, 2.04, -0.095), Vector2(0.0, 0.0),
		Vector3.FORWARD,
		vc_w
	)

	var panel_mat := StandardMaterial3D.new()
	panel_mat.albedo_texture = panel_tex
	panel_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	panel_mat.emission_enabled = true
	panel_mat.emission = Color(1.0, 0.94, 0.84, 1.0)
	panel_mat.emission_texture = panel_tex
	panel_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	panel_mat.emission_energy_multiplier = 0.72
	panel_mat.roughness = 0.24
	panel_mat.metallic = 0.04
	panel_mat.vertex_color_use_as_albedo = false

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_stone, MaterialLibraryScript.get_indiana_limestone(&"trim"), mesh, false)
	ArchPrimitivesScript.commit_surface(st_iron, MaterialLibraryScript.get_dark_metal(), mesh, false)
	ArchPrimitivesScript.commit_surface(st_panel, panel_mat, mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func get_seating_wall_mesh() -> Mesh:
	var glb_key: StringName = &"density:seating_wall:glb"
	if _mesh_cache.has(glb_key):
		return _mesh_cache[glb_key] as Mesh
	var glb_mesh: Mesh = _try_get_glb_primary_mesh(&"prop_seating_wall")
	if glb_mesh != null:
		_mesh_cache[glb_key] = glb_mesh
		return glb_mesh

	var key: StringName = &"density:seating_wall:proc"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh

	var st_brick: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_stone: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_bronze: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Recessed Purdue brick masonry wall (3.08 x 0.40 x 0.56m, min_y = 0.0)
	ArchPrimitivesScript.add_box(
		st_brick,
		Vector3(0.0, 0.20, 0.0),
		Vector3(3.08, 0.40, 0.56),
		_vc(0.58, 0.36, 0.0, 0.05),
		_vc(0.88, 0.16, 0.0, 0.05)
	)
	# Overhanging bullnose Indiana limestone bench cap (3.20 x 0.12 x 0.68m, Y in [0.40, 0.52])
	ArchPrimitivesScript.add_box(
		st_stone,
		Vector3(0.0, 0.46, 0.0),
		Vector3(3.20, 0.12, 0.68),
		_vc(0.72, 0.20, 0.0, 0.20),
		_vc(0.96, 0.08, 0.0, 0.20)
	)
	# Anti-skate bronze nub tabs along front coping edge
	for nx: float in [-1.15, -0.38, 0.38, 1.15]:
		ArchPrimitivesScript.add_box(
			st_bronze,
			Vector3(nx, 0.528, 0.26),
			Vector3(0.06, 0.018, 0.06),
			_vc(0.75, 0.15, 0.0, 0.40),
			_vc(0.98, 0.06, 0.0, 0.40)
		)

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_brick, MaterialLibraryScript.get_purdue_brick(), mesh, false)
	ArchPrimitivesScript.commit_surface(st_stone, MaterialLibraryScript.get_indiana_limestone(&"trim"), mesh, false)
	ArchPrimitivesScript.commit_surface(st_bronze, MaterialLibraryScript.get_bronze_gold_metal(), mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func get_hedge_cluster_mesh() -> Mesh:
	var glb_key: StringName = &"density:hedge_cluster:glb"
	if _mesh_cache.has(glb_key):
		return _mesh_cache[glb_key] as Mesh
	var glb_mesh: Mesh = _try_get_glb_primary_mesh(&"prop_hedge_cluster")
	if glb_mesh != null:
		_mesh_cache[glb_key] = glb_mesh
		return glb_mesh

	var key: StringName = &"density:hedge_cluster:proc"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh

	var st_leaf: SurfaceTool = ArchPrimitivesScript.begin_surface()
	# Dense multi-mound wet boxwood/holly cluster (2.15 x 0.92 x 1.18m, min_y = 0.0)
	var mounds: Array = [
		[Vector3(-0.62, 0.0, -0.06), 0.54, 0.44, 0.78],
		[Vector3(0.0, 0.0, 0.04), 0.62, 0.50, 0.92],
		[Vector3(0.64, 0.0, -0.04), 0.52, 0.42, 0.74],
		[Vector3(-0.30, 0.0, 0.24), 0.44, 0.34, 0.64],
		[Vector3(0.32, 0.0, -0.22), 0.44, 0.34, 0.66],
	]
	for mv: Variant in mounds:
		var m: Array = mv as Array
		var base_p: Vector3 = m[0] as Vector3
		var r_lo: float = float(m[1])
		var r_mid: float = float(m[2])
		var h_tot: float = float(m[3])
		ArchPrimitivesScript.add_cylinder(
			st_leaf, base_p, r_lo * 0.86, r_lo, h_tot * 0.42, 9, true, true,
			_vc(0.50, 0.30, 0.0, 0.20), _vc(0.76, 0.16, 0.0, 0.20)
		)
		ArchPrimitivesScript.add_cylinder(
			st_leaf, base_p + Vector3(0.0, h_tot * 0.40, 0.0), r_lo, r_mid, h_tot * 0.36, 9, true, true,
			_vc(0.64, 0.20, 0.0, 0.20), _vc(0.88, 0.10, 0.0, 0.20)
		)
		ArchPrimitivesScript.add_cylinder(
			st_leaf, base_p + Vector3(0.0, h_tot * 0.74, 0.0), r_mid, r_mid * 0.30, h_tot * 0.26, 8, true, true,
			_vc(0.76, 0.14, 0.0, 0.20), _vc(0.96, 0.06, 0.0, 0.20)
		)

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_leaf, MaterialLibraryScript.get_foliage(), mesh, true, 52.0)
	_mesh_cache[key] = mesh
	return mesh


static func get_fire_hydrant_mesh() -> Mesh:
	var glb_key: StringName = &"density:fire_hydrant:glb"
	if _mesh_cache.has(glb_key):
		return _mesh_cache[glb_key] as Mesh
	var glb_mesh: Mesh = _try_get_glb_primary_mesh(&"prop_fire_hydrant")
	if glb_mesh != null:
		_mesh_cache[glb_key] = glb_mesh
		return glb_mesh

	var key: StringName = &"density:fire_hydrant:proc"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh

	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var c0: Color = _vc(0.56, 0.34, 0.0, 0.30)
	var c1: Color = _vc(0.94, 0.10, 0.0, 0.30)
	# Flanged base, fluted barrel, twin side nozzles, front steamer cap, domed bonnet & nut (0.42 x 0.84 x 0.42m)
	ArchPrimitivesScript.add_cylinder(st, Vector3(0.0, 0.0, 0.0), 0.19, 0.17, 0.09, 10, true, true, c0, c1)
	ArchPrimitivesScript.add_cylinder(st, Vector3(0.0, 0.09, 0.0), 0.135, 0.125, 0.56, 10, true, true, c0, c1)
	ArchPrimitivesScript.add_cylinder(st, Vector3(0.0, 0.65, 0.0), 0.155, 0.135, 0.06, 10, true, true, c0, c1)
	ArchPrimitivesScript.add_cylinder(st, Vector3(0.0, 0.71, 0.0), 0.13, 0.055, 0.09, 10, true, true, c0, c1)
	ArchPrimitivesScript.add_cylinder(st, Vector3(0.0, 0.80, 0.0), 0.042, 0.038, 0.04, 6, true, true, c0, c1)
	var side_b := Basis(Vector3.FORWARD, PI * 0.5)
	ArchPrimitivesScript.add_cylinder(st, Vector3(-0.20, 0.48, 0.0), 0.052, 0.052, 0.40, 8, true, true, c0, c1, side_b)
	var front_b := Basis(Vector3.RIGHT, PI * 0.5)
	ArchPrimitivesScript.add_cylinder(st, Vector3(0.0, 0.45, 0.04), 0.068, 0.068, 0.16, 8, true, true, c0, c1, front_b)

	var mat := _mat_cache.get(&"density_fire_hydrant", null) as StandardMaterial3D
	if mat == null:
		mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.38, 0.065, 0.055, 1.0)
		mat.metallic = 0.22
		mat.roughness = 0.38
		mat.clearcoat_enabled = true
		mat.clearcoat = 0.35
		mat.clearcoat_roughness = 0.18
		mat.vertex_color_use_as_albedo = false
		_mat_cache[&"density_fire_hydrant"] = mat

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st, mat, mesh, true, 42.0)
	_mesh_cache[key] = mesh
	return mesh


static func get_utility_cabinet_mesh() -> Mesh:
	var glb_key: StringName = &"density:utility_cabinet:glb"
	if _mesh_cache.has(glb_key):
		return _mesh_cache[glb_key] as Mesh
	var glb_mesh: Mesh = _try_get_glb_primary_mesh(&"prop_utility_cabinet")
	if glb_mesh != null:
		_mesh_cache[glb_key] = glb_mesh
		return glb_mesh

	var key: StringName = &"density:utility_cabinet:proc"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh

	var st_conc: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_steel: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var c0: Color = _vc(0.58, 0.32, 0.0, 0.35)
	var c1: Color = _vc(0.92, 0.10, 0.0, 0.35)

	# Concrete mounting pad (1.12 x 0.14 x 0.68m, min_y = 0.0)
	ArchPrimitivesScript.add_box(st_conc, Vector3(0.0, 0.07, 0.0), Vector3(1.12, 0.14, 0.68), _vc(0.56, 0.38, 0.0, 0.15), _vc(0.86, 0.18, 0.0, 0.15))
	# NEMA dark anodized steel enclosure + double door relief + sloped rain hood (H = 1.56m)
	ArchPrimitivesScript.add_box(st_steel, Vector3(0.0, 0.81, 0.0), Vector3(1.00, 1.34, 0.56), c0, c1)
	ArchPrimitivesScript.add_box(st_steel, Vector3(-0.24, 0.80, 0.29), Vector3(0.42, 1.18, 0.03), c0, c1)
	ArchPrimitivesScript.add_box(st_steel, Vector3(0.24, 0.80, 0.29), Vector3(0.42, 1.18, 0.03), c0, c1)
	ArchPrimitivesScript.add_box(st_steel, Vector3(0.06, 0.84, 0.315), Vector3(0.05, 0.18, 0.035), c0, c1)
	ArchPrimitivesScript.add_tapered_prism(st_steel, Vector3(0.0, 1.48, 0.0), Vector2(1.08, 0.64), Vector2(0.96, 0.52), 0.08, c0, c1)

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_conc, MaterialLibraryScript.get_sidewalk_concrete(), mesh, false)
	ArchPrimitivesScript.commit_surface(st_steel, MaterialLibraryScript.get_dark_metal(), mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func get_newspaper_box_mesh() -> Mesh:
	var glb_key: StringName = &"density:newspaper_box:glb"
	if _mesh_cache.has(glb_key):
		return _mesh_cache[glb_key] as Mesh
	var glb_mesh: Mesh = _try_get_glb_primary_mesh(&"prop_newspaper_box")
	if glb_mesh != null:
		_mesh_cache[glb_key] = glb_mesh
		return glb_mesh

	var key: StringName = &"density:newspaper_box:proc"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as Mesh

	var st_body: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_glass: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var c0: Color = _vc(0.58, 0.30, 0.0, 0.35)
	var c1: Color = _vc(0.94, 0.08, 0.0, 0.35)

	# Weighted pedestal base + dispenser body + coin/latch hood (0.58 x 1.24 x 0.50m, min_y = 0.0)
	ArchPrimitivesScript.add_box(st_body, Vector3(0.0, 0.04, 0.0), Vector3(0.56, 0.08, 0.48), c0, c1)
	ArchPrimitivesScript.add_box(st_body, Vector3(0.0, 0.24, 0.0), Vector3(0.28, 0.32, 0.26), c0, c1)
	ArchPrimitivesScript.add_box(st_body, Vector3(0.0, 0.72, 0.0), Vector3(0.54, 0.64, 0.46), c0, c1)
	ArchPrimitivesScript.add_tapered_prism(st_body, Vector3(0.0, 1.04, 0.0), Vector2(0.56, 0.48), Vector2(0.46, 0.38), 0.20, c0, c1)
	# Dark tinted glazed front display window (opaque clearcoat glass)
	ArchPrimitivesScript.add_box(st_glass, Vector3(0.0, 0.74, 0.24), Vector3(0.40, 0.44, 0.03), c0, c1)

	var body_mat := _mat_cache.get(&"density_newspaper_box", null) as StandardMaterial3D
	if body_mat == null:
		body_mat = StandardMaterial3D.new()
		body_mat.albedo_color = Color(0.11, 0.13, 0.17, 1.0)
		body_mat.metallic = 0.48
		body_mat.roughness = 0.34
		body_mat.vertex_color_use_as_albedo = false
		_mat_cache[&"density_newspaper_box"] = body_mat

	var glass_mat := _mat_cache.get(&"density_opaque_glass", null) as StandardMaterial3D
	if glass_mat == null:
		glass_mat = StandardMaterial3D.new()
		glass_mat.albedo_color = Color(0.035, 0.045, 0.06, 1.0)
		glass_mat.metallic = 0.14
		glass_mat.roughness = 0.06
		glass_mat.clearcoat_enabled = true
		glass_mat.clearcoat = 0.95
		glass_mat.clearcoat_roughness = 0.04
		glass_mat.vertex_color_use_as_albedo = false
		_mat_cache[&"density_opaque_glass"] = glass_mat

	var mesh := ArrayMesh.new()
	ArchPrimitivesScript.commit_surface(st_body, body_mat, mesh, false)
	ArchPrimitivesScript.commit_surface(st_glass, glass_mat, mesh, false)
	_mesh_cache[key] = mesh
	return mesh


static func get_parked_sedan_lights_mesh() -> ArrayMesh:
	var key: StringName = &"density:parked_sedan_lights"
	if _mesh_cache.has(key):
		return _mesh_cache[key] as ArrayMesh

	# 16-tri, 2-surface parking-light strips aligned to prop_parked_sedan.glb (+Z front):
	# S0: 4 quads (8 tris) muted amber front markers + side wraps (emission_energy = 1.15)
	# S1: 4 quads (8 tris) muted crimson rear tail strips + side wraps (emission_energy = 1.20)
	var st_front := SurfaceTool.new()
	st_front.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_rear := SurfaceTool.new()
	st_rear.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vc_w := Color(1.0, 1.0, 1.0, 1.0)

	for sign_f: float in [-1.0, 1.0]:
		# Front Headlamp Housing: center (sign*0.62, 0.64, 2.12), rot_y = sign * -16 deg
		var f_rot := Basis(Vector3.UP, deg_to_rad(sign_f * -16.0))
		var f_ctr: Vector3 = Vector3(sign_f * 0.62, 0.64, 2.12) + f_rot * Vector3(0.0, 0.0, 0.075)
		var fx: Vector3 = f_rot * Vector3(0.12, 0.0, 0.0)
		var fy: Vector3 = Vector3(0.0, 0.030, 0.0)
		var fn: Vector3 = (f_rot * Vector3.BACK).normalized()
		_add_quad_uv(
			st_front,
			f_ctr - fx - fy, Vector2(0.0, 1.0),
			f_ctr + fx - fy, Vector2(1.0, 1.0),
			f_ctr + fx + fy, Vector2(1.0, 0.0),
			f_ctr - fx + fy, Vector2(0.0, 0.0),
			fn,
			vc_w
		)
		# Front amber corner side wrap marker (visible from grazing VP02 angle)
		var fs_rot := Basis(Vector3.UP, deg_to_rad(sign_f * 74.0))
		var fs_ctr := Vector3(sign_f * 0.805, 0.62, 2.02)
		var fsx: Vector3 = fs_rot * Vector3(0.045, 0.0, 0.0)
		var fsy := Vector3(0.0, 0.025, 0.0)
		var fsn: Vector3 = (fs_rot * Vector3.BACK).normalized()
		_add_quad_uv(
			st_front,
			fs_ctr - fsx - fsy, Vector2(0.0, 1.0),
			fs_ctr + fsx - fsy, Vector2(1.0, 1.0),
			fs_ctr + fsx + fsy, Vector2(1.0, 0.0),
			fs_ctr - fsx + fsy, Vector2(0.0, 0.0),
			fsn,
			vc_w
		)

		# Rear Taillamp Housing: center (sign*0.58, 0.78, -2.18), rot_y = sign * +10 deg
		var r_rot := Basis(Vector3.UP, deg_to_rad(sign_f * 10.0))
		var r_ctr: Vector3 = Vector3(sign_f * 0.58, 0.78, -2.18) + r_rot * Vector3(0.0, 0.0, -0.055)
		var rx: Vector3 = r_rot * Vector3(0.15, 0.0, 0.0)
		var ry := Vector3(0.0, 0.034, 0.0)
		var rn: Vector3 = (r_rot * Vector3.FORWARD).normalized()
		_add_quad_uv(
			st_rear,
			r_ctr + rx - ry, Vector2(0.0, 1.0),
			r_ctr - rx - ry, Vector2(1.0, 1.0),
			r_ctr - rx + ry, Vector2(1.0, 0.0),
			r_ctr + rx + ry, Vector2(0.0, 0.0),
			rn,
			vc_w
		)
		# Rear crimson corner wrap marker
		var rs_rot := Basis(Vector3.UP, deg_to_rad(sign_f * 102.0))
		var rs_ctr := Vector3(sign_f * 0.825, 0.78, -2.08)
		var rsx: Vector3 = rs_rot * Vector3(0.05, 0.0, 0.0)
		var rsy := Vector3(0.0, 0.030, 0.0)
		var rsn: Vector3 = (rs_rot * Vector3.BACK).normalized()
		_add_quad_uv(
			st_rear,
			rs_ctr - rsx - rsy, Vector2(0.0, 1.0),
			rs_ctr + rsx - rsy, Vector2(1.0, 1.0),
			rs_ctr + rsx + rsy, Vector2(1.0, 0.0),
			rs_ctr - rsx + rsy, Vector2(0.0, 0.0),
			rsn,
			vc_w
		)

	var amber_mat := _mat_cache.get(&"sedan_park_amber", null) as StandardMaterial3D
	if amber_mat == null:
		amber_mat = StandardMaterial3D.new()
		amber_mat.albedo_color = Color(0.95, 0.65, 0.22, 1.0)
		amber_mat.emission_enabled = true
		amber_mat.emission = Color(1.0, 0.68, 0.24, 1.0)
		amber_mat.emission_energy_multiplier = 1.15
		amber_mat.roughness = 0.18
		amber_mat.metallic = 0.0
		amber_mat.vertex_color_use_as_albedo = false
		_mat_cache[&"sedan_park_amber"] = amber_mat

	var crimson_mat := _mat_cache.get(&"sedan_park_crimson", null) as StandardMaterial3D
	if crimson_mat == null:
		crimson_mat = StandardMaterial3D.new()
		crimson_mat.albedo_color = Color(0.75, 0.10, 0.08, 1.0)
		crimson_mat.emission_enabled = true
		crimson_mat.emission = Color(0.92, 0.14, 0.10, 1.0)
		crimson_mat.emission_energy_multiplier = 1.20
		crimson_mat.roughness = 0.18
		crimson_mat.metallic = 0.0
		crimson_mat.vertex_color_use_as_albedo = false
		_mat_cache[&"sedan_park_crimson"] = crimson_mat

	var mesh := ArrayMesh.new()
	st_front.set_material(amber_mat)
	st_front.commit(mesh)
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, amber_mat)
	st_rear.set_material(crimson_mat)
	st_rear.commit(mesh)
	if mesh.get_surface_count() > 1:
		mesh.surface_set_material(1, crimson_mat)
	_mesh_cache[key] = mesh
	return mesh


# ==============================================================================
# 4. Internal Placement Helpers
# ==============================================================================

static func _xf_yaw(pos: Vector3, yaw_rad: float, uniform_scale: float = 1.0) -> Transform3D:
	var b := Basis(Vector3.UP, yaw_rad)
	if not is_equal_approx(uniform_scale, 1.0):
		var s: float = maxf(uniform_scale, 0.25)
		b = b.scaled(Vector3(s, s, s))
	return Transform3D(b, pos)


static func _far_enough(p: Vector2, existing: Array[Transform3D], min_dist: float) -> bool:
	var min_sq: float = min_dist * min_dist
	for xf: Transform3D in existing:
		var o: Vector3 = xf.origin
		var dx: float = p.x - o.x
		var dz: float = p.y - o.z
		if (dx * dx + dz * dz) < min_sq:
			return false
	return true


static func _extract_yaw(xf: Transform3D) -> float:
	var fwd: Vector3 = xf.basis.z
	return atan2(fwd.x, fwd.z)


static func is_in_vp03_bike_ban(p2: Vector2) -> bool:
	return p2.x >= -10.0 and p2.x <= 50.0 and p2.y >= -165.0 and p2.y <= -104.0


# ==============================================================================
# 5. Reconciled M_DENSITY World Populators
# ==============================================================================

static func populate_density_lamps(
	lamps: Array[Transform3D],
	is_clear_fn: Callable,
	sample_y_fn: Callable
) -> void:
	# Reconciled VP08 BHEE mid-ground walkways, Hovde East plinth, Eng Mall East/North,
	# and outer Bell Tower plaza framing accent lamps (0 extra shadow lights!).
	var spots: Array = [
		# VP08 BHEE Mid-Ground & Centennial Connector (clear of Witt r=8m, EQ_01_MidLeft, SW/SE walls!)
		[Vector2(124.0, -138.0), -PI * 0.75, 10.0, false, false],
		[Vector2(102.0, -132.0), PI * 0.25, 10.0, false, false],
		[Vector2(88.0, -116.0), PI * 0.5, 10.0, false, false],
		[Vector2(124.0, -104.0), -PI * 0.5, 10.0, false, false],
		[Vector2(102.0, -98.0), PI * 0.25, 10.0, false, false],
		[Vector2(84.0, -82.0), PI * 0.5, 10.0, false, false],
		[Vector2(124.0, -76.0), -PI * 0.5, 10.0, false, false],
		[Vector2(86.0, -58.0), PI * 0.5, 10.0, false, false],
		[Vector2(86.0, -34.0), PI * 0.5, 10.0, false, false],
		[Vector2(114.0, -108.0), PI * 0.5, 10.0, false, false],
		[Vector2(138.0, -96.0), -PI * 0.5, 10.0, false, false],
		[Vector2(108.0, -138.0), PI * 0.25, 10.0, false, false],
		# VP03 Hovde East Plinth (X in [9.2, 11.6], Z in [-148, -118], low-glare framing) & Eng Mall East/North
		[Vector2(10.9, -147.6), PI * 0.5, 10.0, true, false],
		[Vector2(10.9, -118.4), PI * 0.5, 10.0, true, false],
		[Vector2(54.0, -132.0), -PI * 0.5, 10.0, false, false],
		[Vector2(76.0, -124.0), -PI * 0.5, 10.0, false, false],
		[Vector2(76.0, -168.0), -PI * 0.5, 10.0, false, false],
		[Vector2(76.0, -190.0), -PI * 0.5, 10.0, false, false],
		[Vector2(76.0, -228.0), -PI * 0.5, 10.0, false, false],
		[Vector2(12.0, -212.0), 0.0, 10.0, false, false],
		[Vector2(36.0, -212.0), 0.0, 10.0, false, false],
		[Vector2(60.0, -212.0), 0.0, 10.0, false, false],
		# North-of-Plaza framing walkways (VP01 / VP07 / VP08 transition)
		[Vector2(-32.0, -64.0), PI * 0.5, 12.0, false, false],
		[Vector2(-32.0, -90.0), PI * 0.5, 12.0, false, false],
		[Vector2(38.0, -64.0), -PI * 0.5, 12.0, false, false],
		[Vector2(44.0, -88.0), -PI * 0.5, 12.0, false, false],
		# Bell Tower Outer Plaza quarter-island accent lamps (r > 39m, clear of couplers & cameras)
		[Vector2(-37.0, -22.5), PI * 0.5, 10.0, true, true],
		[Vector2(37.0, -22.5), -PI * 0.5, 10.0, true, true],
		[Vector2(-37.0, 22.5), PI * 0.5, 10.0, true, true],
		[Vector2(37.0, 22.5), -PI * 0.5, 10.0, true, true],
		# Expanded walking corridor lamps: Memorial Mall South Promenade, WALC South/East, Elliott, Lawson, West Residence & NE Annex
		[Vector2(-10.5, 212.0), PI * 0.5, 12.0, false, false],
		[Vector2(12.5, 212.0), -PI * 0.5, 12.0, false, false],
		[Vector2(-10.5, 248.0), PI * 0.5, 12.0, false, false],
		[Vector2(12.5, 248.0), -PI * 0.5, 12.0, false, false],
		[Vector2(108.0, 186.0), 0.0, 12.0, false, false],
		[Vector2(154.0, 186.0), 0.0, 12.0, false, false],
		[Vector2(212.0, 186.0), 0.0, 12.0, false, false],
		[Vector2(142.0, 26.0), -PI * 0.5, 12.0, false, false],
		[Vector2(142.0, 82.0), -PI * 0.5, 12.0, false, false],
		[Vector2(168.0, -14.0), PI * 0.5, 12.0, false, false],
		[Vector2(228.0, -14.0), -PI * 0.5, 12.0, false, false],
		[Vector2(-118.0, -18.0), 0.0, 12.0, false, false],
		[Vector2(-148.0, -18.0), 0.0, 12.0, false, false],
		[Vector2(-118.0, 12.0), PI, 12.0, false, false],
		[Vector2(-148.0, 12.0), PI, 12.0, false, false],
		[Vector2(-202.0, -48.0), PI * 0.5, 12.0, false, false],
		[Vector2(-202.0, -78.0), PI * 0.5, 12.0, false, false],
		[Vector2(-296.0, -200.0), PI * 0.5, 14.0, false, false],
		[Vector2(-296.0, -110.0), PI * 0.5, 14.0, false, false],
		[Vector2(-296.0, 40.0), PI * 0.5, 14.0, false, false],
		[Vector2(-296.0, 200.0), PI * 0.5, 14.0, false, false],
		[Vector2(158.0, -224.0), 0.0, 14.0, false, false],
		[Vector2(174.0, -158.0), -PI * 0.5, 12.0, false, false],
		[Vector2(174.0, -108.0), -PI * 0.5, 12.0, false, false],
		[Vector2(-48.0, -196.0), PI * 0.5, 14.0, false, false],
		[Vector2(-48.0, -76.0), PI * 0.5, 14.0, false, false],
	]
	for sv: Variant in spots:
		if lamps.size() >= 340:
			break
		var s: Array = sv as Array
		var p2: Vector2 = s[0] as Vector2
		var yaw: float = float(s[1])
		var min_sp: float = float(s[2])
		var allow_rim: bool = bool(s[3])
		var allow_outer: bool = bool(s[4])
		if not bool(is_clear_fn.call(p2, 0.35, false, allow_rim, allow_outer)):
			continue
		if not _far_enough(p2, lamps, min_sp):
			continue
		var sy: float = float(sample_y_fn.call(p2))
		lamps.append(_xf_yaw(Vector3(p2.x, sy, p2.y), yaw))


static func populate_lamp_banners(
	banners: Array[Transform3D],
	lamps: Array[Transform3D]
) -> void:
	# Mount twin Purdue Old Gold & Black vertical banners at Y=3.25m on every 2nd pole (~165 total, 0 colliders).
	for i: int in range(lamps.size()):
		if banners.size() >= 170:
			break
		if i % 2 != 0:
			continue
		var lxf: Transform3D = lamps[i]
		# Keep banners facing perpendicular to the lamppost cantilever arm (+Z arm -> banner spans +/-X)
		var mount_xf: Transform3D = lxf * Transform3D(Basis.IDENTITY, Vector3(0.0, 3.25, 0.0))
		banners.append(mount_xf)


static func populate_checkpoints(
	checkpoints: Array[Transform3D],
	barricades: Array[Transform3D],
	cones: Array[Transform3D],
	sample_y_fn: Callable
) -> void:
	# 6 AURELIUS campus security checkpoints (open 21.2m wide x 6.47m tall central drive-through lane!).
	# yaw=0.0 spans an E-W road (guardhouses at +-Z=10.6..16.8); yaw=PI*0.5 spans a N-S road (guardhouses at +-X=10.6..16.8).
	var specs: Array = [
		[Vector2(265.0, 248.0), PI * 0.5, 0.0],    # 1. Grant & State North Approach
		[Vector2(-185.0, 252.0), PI * 0.5, 0.0],   # 2. Univ & State North Approach
		[Vector2(-218.0, -340.0), 0.0, 0.0],       # 3. Stadium & Univ West Approach
		[Vector2(35.0, -247.5), PI * 0.5, 0.0],    # 4. Eng Mall North Gateway
		[Vector2(65.0, 195.0), PI * 0.5, 0.02],    # 5. Centennial South Entry
		[Vector2(-185.0, -56.0), PI * 0.5, 0.0],   # 6. Lawson Entry (Univ St)
	]
	for spv: Variant in specs:
		var sp: Array = spv as Array
		var p2: Vector2 = sp[0] as Vector2
		var yaw: float = float(sp[1])
		var y_base: float = float(sp[2])
		var xf: Transform3D = _xf_yaw(Vector3(p2.x, y_base, p2.y), yaw)
		checkpoints.append(xf)

		# Flank outer shoulders beside each guardhouse (local Z = +-8.8m, strictly outside drivable lanes!)
		for side_z: float in [-8.8, 8.8]:
			for off_x: float in [-5.8, 5.8]:
				var bp: Vector3 = xf * Vector3(off_x, 0.0, side_z)
				var bp2 := Vector2(bp.x, bp.z)
				if _far_enough(bp2, barricades, 3.0):
					var byaw: float = yaw + (0.20 if off_x * side_z > 0.0 else -0.20)
					barricades.append(_xf_yaw(Vector3(bp.x, float(sample_y_fn.call(bp2)), bp.z), byaw))
			for cx_off: float in [-7.8, -3.2, 3.2, 7.8]:
				var cp: Vector3 = xf * Vector3(cx_off, 0.0, side_z * 0.86)
				var cp2 := Vector2(cp.x, cp.z)
				if _far_enough(cp2, cones, 1.2):
					cones.append(_xf_yaw(Vector3(cp.x, float(sample_y_fn.call(cp2)), cp.z), yaw))


static func populate_district_archways(archways: Array[Transform3D]) -> void:
	# 5 Campus district gateways (distinct from LandmarkBuilders' 4 archways; open 5.64m x 5.20m walk-through portal).
	var specs: Array = [
		[Vector2(35.0, -105.0), 0.0, 0.02],       # 1. Engineering Mall South Gateway
		[Vector2(65.0, 10.0), 0.0, 0.02],         # 2. Centennial Mid / WALC Gateway
		[Vector2(160.0, 267.5), 0.0, 0.02],       # 3. State St / PMU Forecourt Gateway
		[Vector2(-82.5, 92.0), PI * 0.5, 0.02],   # 4. Memorial West Gateway
		[Vector2(-200.5, -58.0), PI * 0.5, 0.02], # 5. Lawson East Plaza Gateway
	]
	for spv: Variant in specs:
		var sp: Array = spv as Array
		var p2: Vector2 = sp[0] as Vector2
		var yaw: float = float(sp[1])
		var y_base: float = float(sp[2])
		archways.append(_xf_yaw(Vector3(p2.x, y_base, p2.y), yaw))


static func populate_scooter_corrals(
	scooters: Array[Transform3D],
	sample_y_fn: Callable
) -> void:
	# 8 campus Spin Scooter hubs x 6 parked scooters each = 48 total GPU-instanced scooters (0 extra VRAM!).
	# Each entry: [start_pos2, step_vec2, yaw_rad, count]
	var hubs: Array = [
		[Vector2(55.0, 56.5), Vector2(0.0, 1.05), PI * 0.5, 6],      # 1. WALC West / Centennial
		[Vector2(134.0, 207.5), Vector2(1.05, 0.0), PI, 6],          # 2. PMU North Forecourt
		[Vector2(47.2, -25.0), Vector2(0.0, 1.05), -PI * 0.5, 6],    # 3. Bell Tower East Rim
		[Vector2(28.0, 273.6), Vector2(1.05, 0.0), 0.0, 6],          # 4. State St North Sidewalk
		[Vector2(122.0, -133.5), Vector2(1.05, 0.0), PI, 6],         # 5. BHEE Courtyard SW
		[Vector2(-203.0, -78.0), Vector2(0.0, 1.05), PI * 0.5, 6],   # 6. Lawson CS East
		[Vector2(-46.0, -109.5), Vector2(1.05, 0.0), 0.0, 6],        # 7. Hovde South
		[Vector2(47.5, 76.0), Vector2(0.0, 1.05), -PI * 0.5, 6],     # 8. Memorial Mall East (near Free-Roam Spawn)
	]
	for hi: int in range(hubs.size()):
		var hub: Array = hubs[hi] as Array
		var start2: Vector2 = hub[0] as Vector2
		var step2: Vector2 = hub[1] as Vector2
		var base_yaw: float = float(hub[2])
		var cnt: int = int(hub[3])
		for si: int in range(cnt):
			var p2: Vector2 = start2 + step2 * float(si)
			# Subtle deterministic parking angle variation (+-6 deg) for natural campus realism
			var jitter_yaw: float = float(((hi * 7 + si * 5) % 5) - 2) * 0.045
			var sy: float = float(sample_y_fn.call(p2))
			scooters.append(_xf_yaw(Vector3(p2.x, sy, p2.y), base_yaw + jitter_yaw))


static func _try_append_island_piece(
	dest: Array[Transform3D],
	p2: Vector2,
	yaw: float,
	prop_radius: float,
	min_self_dist: float,
	allow_rim: bool,
	allow_outer: bool,
	is_clear_fn: Callable,
	sample_y_fn: Callable,
	lamps: Array[Transform3D],
	trees: Array[Transform3D],
	lamp_clear: float = 1.6,
	tree_clear: float = 2.0,
	y_offset: float = 0.0
) -> bool:
	if not bool(is_clear_fn.call(p2, prop_radius, false, allow_rim, allow_outer)):
		return false
	if not _far_enough(p2, lamps, lamp_clear):
		return false
	if not _far_enough(p2, trees, tree_clear):
		return false
	if not _far_enough(p2, dest, min_self_dist):
		return false
	var sy: float = float(sample_y_fn.call(p2)) + y_offset
	dest.append(_xf_yaw(Vector3(p2.x, sy, p2.y), yaw))
	return true


static func populate_plaza_framing_islands(
	seating_walls: Array[Transform3D],
	planters: Array[Transform3D],
	hedges: Array[Transform3D],
	benches: Array[Transform3D],
	railings: Array[Transform3D],
	bins: Array[Transform3D],
	leaves: Array[Transform3D],
	lamps: Array[Transform3D],
	trees: Array[Transform3D],
	is_clear_fn: Callable,
	sample_y_fn: Callable
) -> void:
	# --------------------------------------------------------------------------
	# A. VP01 Bell Tower Outer Plaza Framing Islands (outside inner 22m combat ring,
	#    |X|>=13.5 & |Z|>=13.5, >=6m from couplers (+-28,+-28), SW (-19.5,+36.5) OPEN!)
	# --------------------------------------------------------------------------
	var vp01_quarters: Array = [
		[Vector2(-35.5, -19.5), PI * 0.5],
		[Vector2(35.5, -19.5), -PI * 0.5],
		[Vector2(-35.5, 19.5), PI * 0.5],
		[Vector2(35.5, 19.5), -PI * 0.5],
	]
	for qv: Variant in vp01_quarters:
		var q: Array = qv as Array
		var ctr: Vector2 = q[0] as Vector2
		var inward_yaw: float = float(q[1])
		var inward_x: float = 1.0 if ctr.x < 0.0 else -1.0
		# Central planter flanked N/S by 2 seating walls, backed by 2 hedges, faced by bench + bin + leaves
		_try_append_island_piece(planters, ctr, inward_yaw, 1.25, 3.2, true, true, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(seating_walls, ctr + Vector2(0.0, -3.1), inward_yaw, 1.20, 2.8, true, true, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(seating_walls, ctr + Vector2(0.0, 3.1), inward_yaw, 1.20, 2.8, true, true, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(hedges, ctr + Vector2(-inward_x * 1.45, -1.6), inward_yaw, 0.85, 1.8, true, true, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(hedges, ctr + Vector2(-inward_x * 1.45, 1.6), inward_yaw, 0.85, 1.8, true, true, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(benches, ctr + Vector2(inward_x * 1.65, 0.0), inward_yaw, 1.05, 2.8, true, true, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(bins, ctr + Vector2(inward_x * 1.45, -3.6), inward_yaw, 0.55, 3.5, true, true, is_clear_fn, sample_y_fn, lamps, trees)
		for lo: Vector2 in [Vector2(inward_x * 2.2, 2.2), Vector2(-inward_x * 1.9, -2.8), Vector2(inward_x * 1.2, -2.4)]:
			_try_append_island_piece(leaves, ctr + lo, inward_yaw + 0.7, 0.25, 1.6, true, true, is_clear_fn, sample_y_fn, lamps, trees, 0.8, 1.0, 0.012)

	# 3 Outer Flank Seating Terraces (SW (-19.5,+36.5) strictly omitted for VP01 sightline;
	# SE centered at (+19.0,+37.2) near (+20.5,+36.5) so every sub-piece clears VP06 (28,36) >= 8.2m!)
	var vp01_flanks: Array = [
		[Vector2(-19.5, -36.5), 0.0, 1.0],
		[Vector2(19.5, -36.5), 0.0, 1.0],
		[Vector2(19.0, 37.2), PI, -1.0],
	]
	for fv: Variant in vp01_flanks:
		var f: Array = fv as Array
		var ctr: Vector2 = f[0] as Vector2
		var inward_yaw: float = float(f[1])
		var inward_z: float = float(f[2])
		_try_append_island_piece(planters, ctr, inward_yaw, 1.25, 3.2, true, true, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(seating_walls, ctr + Vector2(-3.1, 0.0), inward_yaw, 1.15, 2.8, true, true, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(seating_walls, ctr + Vector2(3.1, 0.0), inward_yaw, 1.15, 2.8, true, true, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(hedges, ctr + Vector2(-1.6, -inward_z * 1.45), inward_yaw, 0.85, 1.8, true, true, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(hedges, ctr + Vector2(1.6, -inward_z * 1.45), inward_yaw, 0.85, 1.8, true, true, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(benches, ctr + Vector2(0.0, inward_z * 1.60), inward_yaw, 1.05, 2.8, true, true, is_clear_fn, sample_y_fn, lamps, trees)
		for lo: Vector2 in [Vector2(-2.2, inward_z * 1.9), Vector2(2.1, -inward_z * 1.8)]:
			_try_append_island_piece(leaves, ctr + lo, inward_yaw + 1.1, 0.25, 1.6, true, true, is_clear_fn, sample_y_fn, lamps, trees, 0.8, 1.0, 0.012)

	# --------------------------------------------------------------------------
	# B. VP03 Engineering Mall — RECONCILED Hovde East Plinth (X in [9.2, 11.6],
	#    Z in [-148.0, -118.0]; Hovde East wall = +8.0; ZERO bike racks!)
	# --------------------------------------------------------------------------
	for pz: float in [-144.2, -134.2, -124.2]:
		_try_append_island_piece(planters, Vector2(10.3, pz), PI * 0.5, 0.70, 3.5, true, false, is_clear_fn, sample_y_fn, lamps, trees, 1.4, 1.8)
	for hz: float in [-141.0, -131.0]:
		_try_append_island_piece(hedges, Vector2(10.4, hz), PI * 0.5, 0.65, 2.0, true, false, is_clear_fn, sample_y_fn, lamps, trees, 1.2, 1.6)
	for bz: float in [-137.7, -127.7, -120.8]:
		_try_append_island_piece(benches, Vector2(9.7, bz), PI * 0.5, 0.55, 3.0, true, false, is_clear_fn, sample_y_fn, lamps, trees, 1.2, 1.6)
	_try_append_island_piece(bins, Vector2(11.1, -136.6), PI * 0.5, 0.50, 3.0, true, false, is_clear_fn, sample_y_fn, lamps, trees, 1.0, 1.4)
	for lz: float in [-146.2, -142.0, -136.8, -133.0, -128.4, -123.6, -119.6]:
		_try_append_island_piece(leaves, Vector2(11.1, lz), lz * 0.37, 0.25, 1.6, true, false, is_clear_fn, sample_y_fn, lamps, trees, 0.6, 1.0, 0.012)

	# VP03 Engineering Mall East Framing Islands (X in [48, 76], clear of Fountain, VP03 cam & M04 Corona!)
	var vp03_east_islands: Array = [
		[Vector2(52.0, -124.0), -PI * 0.5],
		[Vector2(68.0, -156.0), -PI * 0.5],
		[Vector2(68.0, -184.0), -PI * 0.5],
	]
	for eiv: Variant in vp03_east_islands:
		var ei: Array = eiv as Array
		var ctr: Vector2 = ei[0] as Vector2
		var yaw: float = float(ei[1])
		_try_append_island_piece(planters, ctr, yaw, 1.25, 3.2, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(seating_walls, ctr + Vector2(0.0, -3.1), yaw, 1.15, 2.8, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(seating_walls, ctr + Vector2(0.0, 3.1), yaw, 1.15, 2.8, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(hedges, ctr + Vector2(1.45, -1.5), yaw, 0.85, 1.8, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(hedges, ctr + Vector2(1.45, 1.5), yaw, 0.85, 1.8, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(benches, ctr + Vector2(-1.60, 0.0), yaw, 1.05, 2.8, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(bins, ctr + Vector2(-1.45, 3.6), yaw, 0.55, 3.5, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		for lo: Vector2 in [Vector2(-1.9, -2.3), Vector2(1.9, 2.5)]:
			_try_append_island_piece(leaves, ctr + lo, yaw + 0.5, 0.25, 1.6, true, false, is_clear_fn, sample_y_fn, lamps, trees, 0.8, 1.0, 0.012)

	# VP03 North-of-Fountain Backdrop (Z = -208, X = 12, 35, 58 — r >= 33m > 25.5m from Fountain!)
	for nx: float in [12.0, 35.0, 58.0]:
		var nctr := Vector2(nx, -208.0)
		_try_append_island_piece(seating_walls, nctr, 0.0, 1.15, 2.8, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(hedges, nctr + Vector2(-1.8, -1.3), 0.0, 0.85, 1.8, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(hedges, nctr + Vector2(1.8, -1.3), 0.0, 0.85, 1.8, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(planters, nctr + Vector2(0.0, -2.5), 0.0, 1.25, 3.5, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(benches, nctr + Vector2(0.0, 1.6), 0.0, 1.05, 3.0, true, false, is_clear_fn, sample_y_fn, lamps, trees)

	# --------------------------------------------------------------------------
	# C. VP08 BHEE Mid-Ground Walkway Islands (RECONCILED 100% clear of W1
	#    EQ_01_MidLeft X[98..144],Z[-68..-34] & SW/SE/Centennial terrace walls!)
	# --------------------------------------------------------------------------
	var vp08_islands: Array = [
		[Vector2(120.0, -136.0), 0.0, true],      # E-W orientation
		[Vector2(106.0, -116.0), 0.0, true],      # E-W orientation (4.7m S of SW wall Z=-122!)
		[Vector2(94.0, -102.0), PI * 0.25, true], # Angled walkway island
		[Vector2(122.0, -84.0), 0.0, true],       # E-W orientation (13.5m N of EQ_01_MidLeft!)
		[Vector2(88.0, -82.0), PI * 0.5, false],  # N-S orientation (between Centennial wall & EQ_01)
		[Vector2(90.0, -62.0), PI * 0.5, false],  # N-S orientation (west of EQ_01_MidLeft X=98!)
	]
	for v8v: Variant in vp08_islands:
		var v8: Array = v8v as Array
		var ctr: Vector2 = v8[0] as Vector2
		var yaw: float = float(v8[1])
		var is_ew: bool = bool(v8[2])
		var tangent := Vector2(1.0, 0.0) if is_ew else Vector2(0.0, 1.0)
		var normal := Vector2(0.0, 1.0) if is_ew else Vector2(1.0, 0.0)
		_try_append_island_piece(planters, ctr, yaw, 1.25, 3.2, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(seating_walls, ctr - tangent * 3.0, yaw, 1.10, 2.8, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(seating_walls, ctr + tangent * 3.0, yaw, 1.10, 2.8, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(hedges, ctr - tangent * 1.4 - normal * 1.35, yaw, 0.80, 1.8, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(hedges, ctr + tangent * 1.4 - normal * 1.35, yaw, 0.80, 1.8, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(benches, ctr + normal * 1.55, yaw, 1.00, 2.8, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		_try_append_island_piece(bins, ctr + tangent * 3.5 + normal * 1.1, yaw, 0.55, 3.5, true, false, is_clear_fn, sample_y_fn, lamps, trees)
		for lo: Vector2 in [tangent * 2.2 + normal * 1.8, -tangent * 2.1 - normal * 1.7, tangent * 0.8 - normal * 2.0]:
			_try_append_island_piece(leaves, ctr + lo, yaw + 0.9, 0.25, 1.6, true, false, is_clear_fn, sample_y_fn, lamps, trees, 0.8, 1.0, 0.012)


static func populate_seating_walls_and_hedges(
	seating_walls: Array[Transform3D],
	hedges: Array[Transform3D],
	planters: Array[Transform3D],
	benches: Array[Transform3D],
	lamps: Array[Transform3D],
	trees: Array[Transform3D],
	shelters: Array[Transform3D],
	is_clear_fn: Callable,
	sample_y_fn: Callable
) -> void:
	# Additional Seating Walls (~58 total) along State St terraces, Bell Tower outer rim, WALC, PMU & Memorial Mall
	var sw_candidates: Array = []
	for x_i: int in range(-4, 232, 32):
		sw_candidates.append([Vector2(float(x_i), 272.1), 0.0])
		sw_candidates.append([Vector2(float(x_i + 16), 297.8), PI])
	for s: float in [-36.0, -24.0, 24.0, 36.0]:
		sw_candidates.append([Vector2(s, -48.2), 0.0])
		sw_candidates.append([Vector2(-48.2, s), PI * 0.5])
		sw_candidates.append([Vector2(48.2, s), -PI * 0.5])
	for x_p: int in range(96, 224, 24):
		sw_candidates.append([Vector2(float(x_p), 211.2), 0.0])
	for z_w: int in range(24, 88, 20):
		sw_candidates.append([Vector2(52.5, float(z_w)), PI * 0.5])
	for x_m: int in range(-72, 40, 22):
		sw_candidates.append([Vector2(float(x_m), 189.2), PI])
	# North-of-Plaza framing seating terraces (VP01 / VP07 / VP08 mid-distance)
	for x_n: float in [-38.0, -22.0, 22.0, 38.0]:
		sw_candidates.append([Vector2(x_n, -58.0), 0.0])
		sw_candidates.append([Vector2(x_n, -78.0), 0.0])
	# Expanded corridor seating walls: WALC South, Memorial Promenade, Elliott Courtyard, Lawson, BHEE Courtyard, Univ & Grant
	for x_ws: float in [88.0, 108.0, 128.0, 148.0]:
		sw_candidates.append([Vector2(x_ws, 102.5), 0.0])
		sw_candidates.append([Vector2(x_ws, 185.5), PI])
	for z_mp: float in [204.0, 222.0, 240.0, 256.0]:
		sw_candidates.append([Vector2(-10.2, z_mp), PI * 0.5])
		sw_candidates.append([Vector2(12.2, z_mp), -PI * 0.5])
	for x_el: float in [-152.0, -132.0, -114.0]:
		sw_candidates.append([Vector2(x_el, -24.0), 0.0])
		sw_candidates.append([Vector2(x_el, 12.0), PI])
	for z_lw: float in [-84.0, -68.0, -48.0, 24.0, 66.0, 136.0, 188.0]:
		sw_candidates.append([Vector2(-174.5, z_lw), -PI * 0.5])
		sw_candidates.append([Vector2(-195.5, z_lw + 12.0), PI * 0.5])
	for z_gr: float in [-52.0, 4.0, 62.0, 122.0, 182.0]:
		sw_candidates.append([Vector2(254.5, z_gr), PI * 0.5])
	for x_bh: float in [94.0, 114.0, 136.0, 152.0]:
		sw_candidates.append([Vector2(x_bh, -75.5), PI])

	for swv: Variant in sw_candidates:
		if seating_walls.size() >= 96:
			break
		var sw: Array = swv as Array
		var p2: Vector2 = sw[0] as Vector2
		var yaw: float = float(sw[1])
		if not bool(is_clear_fn.call(p2, 1.15, false, true, false)):
			continue
		if not _far_enough(p2, lamps, 2.2):
			continue
		if not _far_enough(p2, trees, 2.6):
			continue
		if not _far_enough(p2, shelters, 4.0):
			continue
		if not _far_enough(p2, planters, 2.4):
			continue
		if not _far_enough(p2, benches, 2.2):
			continue
		if not _far_enough(p2, seating_walls, 3.8):
			continue
		var sy: float = float(sample_y_fn.call(p2))
		seating_walls.append(_xf_yaw(Vector3(p2.x, sy, p2.y), yaw))

	# Additional Lush Hedge Clusters (~120 total) pairing planters, State St borders, Plaza rim, WALC, PMU, Eng Mall & BHEE
	var hedge_candidates: Array = []
	for p_xf: Transform3D in planters:
		var pyaw: float = _extract_yaw(p_xf)
		var right_v: Vector3 = p_xf.basis.x.normalized()
		for sgn: float in [-1.0, 1.0]:
			var hp: Vector3 = p_xf.origin + right_v * (sgn * 2.25)
			hedge_candidates.append([Vector2(hp.x, hp.z), pyaw])
	for x_i: int in range(-36, 240, 22):
		hedge_candidates.append([Vector2(float(x_i), 272.2), 0.0])
		hedge_candidates.append([Vector2(float(x_i + 11), 297.8), PI])
	for z_m: int in range(62, 184, 18):
		hedge_candidates.append([Vector2(-83.4, float(z_m)), PI * 0.5])
		hedge_candidates.append([Vector2(48.4, float(z_m)), -PI * 0.5])
	for z_e: int in range(-218, -112, 18):
		hedge_candidates.append([Vector2(81.5, float(z_e)), -PI * 0.5])
		hedge_candidates.append([Vector2(-13.0, float(z_e)), PI * 0.5])
	for x_n: float in [-42.0, -26.0, 26.0, 42.0]:
		hedge_candidates.append([Vector2(x_n, -55.0), 0.0])
		hedge_candidates.append([Vector2(x_n, -82.0), 0.0])
	# BHEE mid-ground lush hedge pockets + expanded quad lawn perimeter hedges
	for b_pt: Vector2 in [
		Vector2(114.0, -130.0), Vector2(98.0, -128.0), Vector2(126.0, -124.0),
		Vector2(112.0, -104.0), Vector2(84.0, -108.0), Vector2(102.0, -88.0),
		Vector2(114.0, -80.0), Vector2(86.0, -72.0), Vector2(88.0, -48.0),
		Vector2(86.0, 112.0), Vector2(110.0, 112.0), Vector2(134.0, 112.0), Vector2(152.0, 112.0),
		Vector2(86.0, 178.0), Vector2(116.0, 178.0), Vector2(146.0, 178.0),
		Vector2(-156.0, -20.0), Vector2(-132.0, -20.0), Vector2(-112.0, -20.0),
		Vector2(-156.0, 10.0), Vector2(-132.0, 10.0), Vector2(-112.0, 10.0),
		Vector2(-92.0, -34.0), Vector2(-92.0, -10.0), Vector2(-92.0, 14.0), Vector2(-92.0, 32.0),
		Vector2(-202.0, -82.0), Vector2(-202.0, -64.0), Vector2(-202.0, -44.0),
		Vector2(-10.5, 200.0), Vector2(12.5, 200.0), Vector2(-10.5, 232.0), Vector2(12.5, 232.0),
		Vector2(174.0, -26.0), Vector2(204.0, -26.0), Vector2(236.0, -26.0),
		Vector2(174.0, 12.0), Vector2(204.0, 12.0), Vector2(236.0, 12.0),
		Vector2(-284.0, 234.0), Vector2(-248.0, 234.0), Vector2(-214.0, 234.0),
	]:
		hedge_candidates.append([b_pt, 0.0])

	for hv: Variant in hedge_candidates:
		if hedges.size() >= 185:
			break
		var h: Array = hv as Array
		var p2: Vector2 = h[0] as Vector2
		var yaw: float = float(h[1])
		if not bool(is_clear_fn.call(p2, 0.85, false, true, false)):
			continue
		if not _far_enough(p2, lamps, 1.8):
			continue
		if not _far_enough(p2, trees, 2.2):
			continue
		if not _far_enough(p2, shelters, 3.6):
			continue
		if not _far_enough(p2, planters, 1.9):
			continue
		if not _far_enough(p2, benches, 1.8):
			continue
		if not _far_enough(p2, hedges, 2.6):
			continue
		var sy: float = float(sample_y_fn.call(p2))
		hedges.append(_xf_yaw(Vector3(p2.x, sy, p2.y), yaw))


static func populate_campus_kiosks(
	kiosks: Array[Transform3D],
	lamps: Array[Transform3D],
	trees: Array[Transform3D],
	shelters: Array[Transform3D],
	planters: Array[Transform3D],
	benches: Array[Transform3D],
	is_clear_fn: Callable,
	sample_y_fn: Callable
) -> void:
	# 14-18 warm backlit Purdue bulletin/wayfinding kiosks (0 extra shadow lights!)
	var candidates: Array = [
		# Bell Tower Outer Rim (VP01 / VP04 framing)
		[Vector2(-46.0, -18.0), PI * 0.5, true],
		[Vector2(46.0, 22.0), -PI * 0.5, true],
		# VP03 Engineering Mall East (strictly right edge, clear of Hovde<->Fountain!)
		[Vector2(54.0, -118.0), -PI * 0.5, false],
		[Vector2(79.5, -186.0), -PI * 0.5, false],
		# VP08 BHEE Mid-Ground Flanks (reconciled |d_perp| >= 14.7m outside +-11m Witt->BellTower sightline!)
		[Vector2(128.0, -114.0), -PI * 0.75, false],
		[Vector2(88.0, -118.0), PI * 0.25, false],
		# State Street Promenade (VP02 warm mid-distance depth!)
		[Vector2(14.0, 273.3), 0.0, false],
		[Vector2(80.0, 296.5), PI, false],
		[Vector2(166.0, 273.3), 0.0, false],
		[Vector2(-64.0, 296.5), PI, false],
		# WALC / Centennial Mall
		[Vector2(54.2, 40.0), PI * 0.5, false],
		[Vector2(75.6, 88.0), -PI * 0.5, false],
		# PMU / Stewart North Plaza
		[Vector2(124.0, 207.2), 0.0, false],
		[Vector2(186.0, 207.2), 0.0, false],
		# Memorial Mall Border Walks
		[Vector2(-82.5, 126.0), PI * 0.5, false],
		[Vector2(47.5, 134.0), -PI * 0.5, false],
		# Lawson CS, Grant St, University St, Stadium Ave & Elliott / MATH plazas
		[Vector2(-202.0, -40.0), PI * 0.5, false],
		[Vector2(256.0, 62.0), PI * 0.5, false],
		[Vector2(-175.5, 92.0), -PI * 0.5, false],
		[Vector2(-175.5, -148.0), -PI * 0.5, false],
		[Vector2(274.0, 118.0), -PI * 0.5, false],
		[Vector2(274.0, -32.0), -PI * 0.5, false],
		[Vector2(-52.0, -106.0), 0.0, false],
		[Vector2(-98.0, 64.0), PI * 0.5, false],
		[Vector2(36.0, -329.5), PI, false],
		[Vector2(-116.0, -329.5), PI, false],
		# Expanded walking corridor kiosks: Memorial South, WALC South, Elliott, BHEE NE, West Residence, State St West
		[Vector2(-10.5, 218.0), PI * 0.5, false],
		[Vector2(12.5, 250.0), -PI * 0.5, false],
		[Vector2(108.0, 184.5), 0.0, false],
		[Vector2(154.0, 102.5), PI, false],
		[Vector2(-132.0, -14.0), 0.0, false],
		[Vector2(174.0, -132.0), -PI * 0.5, false],
		[Vector2(-296.0, -12.0), PI * 0.5, false],
		[Vector2(-296.0, 140.0), PI * 0.5, false],
		[Vector2(-214.0, 273.3), 0.0, false],
		[Vector2(304.0, 273.3), 0.0, false],
		[Vector2(-50.0, -196.0), PI * 0.5, false],
		[Vector2(210.0, -16.0), 0.0, false],
	]
	for kv: Variant in candidates:
		if kiosks.size() >= 30:
			break
		var k: Array = kv as Array
		var p2: Vector2 = k[0] as Vector2
		var yaw: float = float(k[1])
		var allow_rim: bool = bool(k[2])
		if not bool(is_clear_fn.call(p2, 0.90, true, allow_rim, false)):
			continue
		if not _far_enough(p2, lamps, 2.2):
			continue
		if not _far_enough(p2, trees, 2.8):
			continue
		if not _far_enough(p2, shelters, 4.2):
			continue
		if not _far_enough(p2, planters, 2.0):
			continue
		if not _far_enough(p2, benches, 2.0):
			continue
		if not _far_enough(p2, kiosks, 16.0):
			continue
		var sy: float = float(sample_y_fn.call(p2))
		kiosks.append(_xf_yaw(Vector3(p2.x, sy, p2.y), yaw))


static func populate_street_edge_clutter(
	hydrants: Array[Transform3D],
	cabinets: Array[Transform3D],
	newsboxes: Array[Transform3D],
	lamps: Array[Transform3D],
	trees: Array[Transform3D],
	shelters: Array[Transform3D],
	signals: Array[Transform3D],
	sedans: Array[Transform3D],
	planters: Array[Transform3D],
	benches: Array[Transform3D],
	kiosks: Array[Transform3D],
	is_clear_fn: Callable,
	sample_y_fn: Callable
) -> void:
	# 1. Fire Hydrants (~44, curbside every ~60-75m, clear of crosswalks & parked-car doors)
	var hyd_candidates: Array = []
	for x_s: float in [-312.0, -248.0, -148.0, -88.0, -4.0, 34.0, 88.0, 148.0, 206.0, 296.0, 336.0]:
		hyd_candidates.append([Vector2(x_s, 275.2), 0.0])
		hyd_candidates.append([Vector2(x_s + 26.0, 294.8), PI])
	for z_u: float in [-290.0, -210.0, -130.0, -60.0, 20.0, 100.0, 180.0, 240.0]:
		hyd_candidates.append([Vector2(-192.8, z_u), PI * 0.5])
		hyd_candidates.append([Vector2(-177.2, z_u + 35.0), -PI * 0.5])
	for z_g: float in [-210.0, -148.0, -56.0, 20.0, 96.0, 176.0, 240.0, 326.0]:
		hyd_candidates.append([Vector2(257.6, z_g), PI * 0.5])
		hyd_candidates.append([Vector2(272.4, z_g + 32.0), -PI * 0.5])
	for x_st: float in [-280.0, -130.0, -20.0, 88.0, 228.0]:
		hyd_candidates.append([Vector2(x_st, -348.8), 0.0])
		hyd_candidates.append([Vector2(x_st + 35.0, -331.2), PI])
	for x_md: float in [-260.0, -140.0, -20.0, 76.0]:
		hyd_candidates.append([Vector2(x_md, 348.2), 0.0])
	for extra_h: Array in [
		[Vector2(114.0, -144.0), PI * 0.5],
		[Vector2(76.2, -132.0), -PI * 0.5],
		[Vector2(74.8, 34.0), -PI * 0.5],
		[Vector2(142.0, 209.0), 0.0],
	]:
		hyd_candidates.append(extra_h)

	for hv: Variant in hyd_candidates:
		if hydrants.size() >= 45:
			break
		var h: Array = hv as Array
		var p2: Vector2 = h[0] as Vector2
		var yaw: float = float(h[1])
		if not bool(is_clear_fn.call(p2, 0.35, false, false, false)):
			continue
		if not _far_enough(p2, lamps, 2.0):
			continue
		if not _far_enough(p2, trees, 2.2):
			continue
		if not _far_enough(p2, shelters, 3.6):
			continue
		if not _far_enough(p2, signals, 2.2):
			continue
		if not _far_enough(p2, sedans, 2.6):
			continue
		if not _far_enough(p2, hydrants, 34.0):
			continue
		var sy: float = float(sample_y_fn.call(p2))
		hydrants.append(_xf_yaw(Vector3(p2.x, sy, p2.y), yaw))

	# 2. Municipal Utility Control Cabinets (~24, near traffic signal corners & building aprons)
	var cab_candidates: Array = [
		[Vector2(55.5, 273.2), 0.0],
		[Vector2(124.0, 296.8), PI],
		[Vector2(-10.5, 296.8), PI],
		[Vector2(192.0, 273.2), 0.0],
		[Vector2(254.0, 271.5), PI * 0.5],
		[Vector2(275.8, 298.5), -PI * 0.5],
		[Vector2(-196.2, 271.5), PI * 0.5],
		[Vector2(-173.8, 298.5), -PI * 0.5],
		[Vector2(-173.8, -327.0), -PI * 0.5],
		[Vector2(-196.2, -352.0), PI * 0.5],
		[Vector2(162.0, -327.5), PI],
		[Vector2(254.2, -100.0), PI * 0.5],
		[Vector2(-173.8, -14.5), -PI * 0.5],
		[Vector2(-282.0, 297.2), 0.0],
		[Vector2(302.0, 272.6), 0.0],
		[Vector2(124.0, -142.0), PI],
		[Vector2(174.0, -106.0), PI * 0.5],
		[Vector2(76.2, 12.0), -PI * 0.5],
		[Vector2(138.0, 98.0), 0.0],
		[Vector2(86.0, 208.0), 0.0],
		[Vector2(236.0, 208.0), 0.0],
		[Vector2(-62.5, -132.0), -PI * 0.5],
		[Vector2(-204.0, -86.0), PI * 0.5],
		[Vector2(-102.0, -38.0), PI * 0.5],
		[Vector2(-86.0, 174.0), PI * 0.5],
		[Vector2(275.5, 134.0), -PI * 0.5],
	]
	for cv: Variant in cab_candidates:
		if cabinets.size() >= 25:
			break
		var c: Array = cv as Array
		var p2: Vector2 = c[0] as Vector2
		var yaw: float = float(c[1])
		if not bool(is_clear_fn.call(p2, 0.75, false, false, false)):
			continue
		if not _far_enough(p2, lamps, 2.0):
			continue
		if not _far_enough(p2, trees, 2.6):
			continue
		if not _far_enough(p2, shelters, 4.0):
			continue
		if not _far_enough(p2, planters, 2.0):
			continue
		if not _far_enough(p2, kiosks, 3.0):
			continue
		if not _far_enough(p2, sedans, 2.8):
			continue
		if not _far_enough(p2, cabinets, 14.0):
			continue
		var sy: float = float(sample_y_fn.call(p2))
		cabinets.append(_xf_yaw(Vector3(p2.x, sy, p2.y), yaw))

	# 3. Purdue Exponent Newspaper Distribution Boxes (~26, beside shelters, crosswalks, PMU/WALC & BHEE)
	var nb_candidates: Array = []
	for sh_xf: Transform3D in shelters:
		var syaw: float = _extract_yaw(sh_xf)
		var side_p: Vector3 = sh_xf.origin - sh_xf.basis.x * 2.55
		nb_candidates.append([Vector2(side_p.x, side_p.z), syaw])
	for extra_nb: Array in [
		[Vector2(2.0, 273.5), 0.0],
		[Vector2(9.5, 296.5), PI],
		[Vector2(48.0, 273.5), 0.0],
		[Vector2(56.0, 296.5), PI],
		[Vector2(116.0, 273.5), 0.0],
		[Vector2(124.0, 296.5), PI],
		[Vector2(184.0, 273.5), 0.0],
		[Vector2(192.0, 296.5), PI],
		[Vector2(-68.0, 273.5), 0.0],
		[Vector2(292.0, 296.5), PI],
		[Vector2(54.2, 54.0), PI * 0.5],
		[Vector2(74.8, 72.0), -PI * 0.5],
		[Vector2(114.0, 208.5), 0.0],
		[Vector2(174.0, 208.5), 0.0],
		[Vector2(114.0, -138.0), 0.0],
		[Vector2(90.0, -110.0), PI * 0.5],
		[Vector2(78.5, -130.0), -PI * 0.5],
		[Vector2(-48.0, -108.0), 0.0],
		[Vector2(-82.5, 98.0), PI * 0.5],
		[Vector2(47.5, 86.0), -PI * 0.5],
		[Vector2(-128.0, 296.5), PI],
		[Vector2(-162.0, 273.5), 0.0],
		[Vector2(236.0, 296.5), PI],
		[Vector2(314.0, 273.5), 0.0],
		[Vector2(256.2, 68.0), PI * 0.5],
		[Vector2(273.8, 146.0), -PI * 0.5],
		[Vector2(-175.8, 128.0), -PI * 0.5],
		[Vector2(-194.2, -168.0), PI * 0.5],
		[Vector2(-20.0, -329.5), PI],
		[Vector2(88.0, -329.5), PI],
	]:
		nb_candidates.append(extra_nb)

	for nv: Variant in nb_candidates:
		if newsboxes.size() >= 27:
			break
		var n: Array = nv as Array
		var p2: Vector2 = n[0] as Vector2
		var yaw: float = float(n[1])
		if not bool(is_clear_fn.call(p2, 0.45, false, false, false)):
			continue
		if not _far_enough(p2, lamps, 1.6):
			continue
		if not _far_enough(p2, trees, 2.2):
			continue
		if not _far_enough(p2, planters, 1.8):
			continue
		if not _far_enough(p2, benches, 1.8):
			continue
		if not _far_enough(p2, kiosks, 2.4):
			continue
		if not _far_enough(p2, cabinets, 2.2):
			continue
		if not _far_enough(p2, newsboxes, 8.0):
			continue
		var sy: float = float(sample_y_fn.call(p2))
		newsboxes.append(_xf_yaw(Vector3(p2.x, sy, p2.y), yaw))


static func populate_parked_sedan_lights(
	light_xforms: Array[Transform3D],
	sedan_xforms: Array[Transform3D]
) -> void:
	# ~37.5% of curb-parked sedans display subtle muted amber/crimson parking lights (0 extra lights).
	for i: int in range(sedan_xforms.size()):
		var rem: int = i % 8
		if rem == 0 or rem == 3 or rem == 5:
			light_xforms.append(sedan_xforms[i])
