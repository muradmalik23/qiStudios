extends RefCounted
## WeaponSkins (owner: weapons worker H1). Cosmetic weapon skins applied after a viewmodel/world model is built.
## No class_name. Rest Stops sells skins by writing player meta `weapon_skins` (Dictionary weapon_id -> skin_id).
##   ViewmodelFactory.build(id, tier, skin_id) / build_viewmodel / build_world_model take an optional skin_id;
##   ViewmodelFactory.skin_for_owner(owner_player, id) reads the meta (unknown or missing -> &"", no skin).
## Unknown skins are ignored (the model is left untouched). Skins only restyle existing parts by name, so they work
## on any model containing those parts (viewmodel, third-person model, thrown WorldModels.build_textbook()).

const SKINS: Dictionary = {
	&"textbook_grenade": [&"waffle_fry"],
}

const FRY_GOLD := Color(0.93, 0.68, 0.22)
const FRY_CRUST := Color(0.62, 0.36, 0.09)
const KETCHUP := Color(0.78, 0.08, 0.05)
const FRY_TITLE := Color(0.24, 0.11, 0.03)   # dark fried brown: high contrast on the gold lattice

static var _waffle_mat: StandardMaterial3D = null
static var _crust_mat: StandardMaterial3D = null
static var _ketchup_mat: StandardMaterial3D = null
static var _title_mat: StandardMaterial3D = null


static func has_skin(weapon_id: StringName, skin_id: StringName) -> bool:
	return skin_id != &"" and (SKINS.get(weapon_id, []) as Array).has(skin_id)


static func skins_for(weapon_id: StringName) -> Array:
	return (SKINS.get(weapon_id, []) as Array).duplicate()


## Skin the owner has equipped for weapon_id, or &"" (missing meta, wrong types, unknown skin).
## Optional `slot`: fallback key (ShopService._write_skin currently keys weapon_skins by slot name).
## Validated against weapon_id either way, so a slot entry for another weapon is ignored.
static func skin_for_owner(owner: Object, weapon_id: StringName, slot: StringName = &"") -> StringName:
	if owner == null or not is_instance_valid(owner) or not owner.has_method(&"get_meta"):
		return &""
	if not owner.has_meta(&"weapon_skins"):
		return &""
	var d: Variant = owner.get_meta(&"weapon_skins")
	if not (d is Dictionary):
		return &""
	var dd: Dictionary = d
	for key: StringName in [weapon_id, slot]:
		if key == &"":
			continue
		var raw: Variant = dd.get(key, dd.get(String(key), null))
		if not (raw is String or raw is StringName):
			continue
		var sid := StringName(raw)
		if has_skin(weapon_id, sid):
			return sid
	return &""


## Applies skin_id to model. Returns false (model untouched) for unknown skins.
static func apply(model: Node3D, weapon_id: StringName, skin_id: StringName) -> bool:
	if model == null or not is_instance_valid(model) or not has_skin(weapon_id, skin_id):
		return false
	var ok := false
	match skin_id:
		&"waffle_fry":
			ok = _apply_waffle_fry(model)
	if ok:
		model.set_meta(&"skin_id", skin_id)
	return ok


# --- waffle_fry: golden waffle-fry lattice book, ketchup title band, "WAFFLE FRIES" title -----------------------
# Cheap: one shared 32x32 procedural texture + 3 shared materials (triplanar, so no UV dependence).
static func _apply_waffle_fry(model: Node3D) -> bool:
	var hit := 0
	for part: String in ["CoverTop", "CoverBottom"]:
		hit += _override(model, part, _waffle())
	hit += _override(model, "Spine", _crust())
	hit += _override(model, "TitleBand", _ketchup())
	for n: Node in model.find_children("TitleText", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh is TextMesh:
			var tm := (mi.mesh as TextMesh).duplicate() as TextMesh
			tm.text = "WAFFLE FRIES"
			mi.mesh = tm
			mi.material_override = _title()
	for n2: Node in model.find_children("FormulaText", "MeshInstance3D", true, false):
		var mi2 := n2 as MeshInstance3D
		if mi2.mesh is TextMesh:
			var tm2 := (mi2.mesh as TextMesh).duplicate() as TextMesh
			tm2.text = "+ SALT   + KETCHUP"
			mi2.mesh = tm2
			mi2.material_override = _crust()
	return hit > 0


static func _override(model: Node, part: String, m: Material) -> int:
	var c := 0
	for n: Node in model.find_children(part, "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_override = m
		c += 1
	return c


static func _waffle() -> StandardMaterial3D:
	if _waffle_mat != null:
		return _waffle_mat
	var img := Image.create(32, 32, true, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			# Diagonal lattice: ridges where either diagonal coordinate is near a cell edge, dark pockets in between.
			var u := float((x + y) % 16) / 16.0
			var v := float((x - y + 64) % 16) / 16.0
			var du := minf(u, 1.0 - u)
			var dv := minf(v, 1.0 - v)
			var ridge := 1.0 - smoothstep(0.08, 0.2, minf(du, dv))
			var pocket := smoothstep(0.22, 0.45, minf(du, dv))
			var c := FRY_GOLD.lerp(FRY_GOLD.lightened(0.18), ridge).lerp(FRY_CRUST, pocket * 0.75)
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 16.0
	m.metallic = 0.35
	m.roughness = 0.42
	m.metallic_specular = 0.7
	_waffle_mat = m
	return m


static func _crust() -> StandardMaterial3D:
	if _crust_mat == null:
		_crust_mat = StandardMaterial3D.new()
		_crust_mat.albedo_color = FRY_CRUST
		_crust_mat.metallic = 0.3
		_crust_mat.roughness = 0.5
	return _crust_mat


static func _ketchup() -> StandardMaterial3D:
	if _ketchup_mat == null:
		_ketchup_mat = StandardMaterial3D.new()
		_ketchup_mat.albedo_color = KETCHUP
		_ketchup_mat.metallic = 0.0
		_ketchup_mat.roughness = 0.25
	return _ketchup_mat


static func _title() -> StandardMaterial3D:
	if _title_mat == null:
		_title_mat = StandardMaterial3D.new()
		_title_mat.albedo_color = FRY_TITLE
		_title_mat.metallic = 0.0
		_title_mat.roughness = 0.6
	return _title_mat
