extends RefCounted
## ViewmodelFactory: single entry point for weapon viewmodels and third-person world models.
## No class_name. Use it via:
##   const VMFactory := preload("res://entities/weapons/viewmodels/ViewmodelFactory.gd")
##   var model: Node3D = VMFactory.build(&"zucrow_carbine", tier)
##   var p: Dictionary = VMFactory.pose(&"zucrow_carbine")
##   VMFactory.animate(&"zucrow_carbine", model, anim_state, delta)    # every frame (local viewmodel only)
##   var tp: Node3D = VMFactory.build_world_model(&"zucrow_carbine", tier)   # remote players / pickups
##
## Auto-discovery: build(id) loads res://entities/weapons/viewmodels/vm_<id>.gd when it exists
## (static build(tier) / pose() / animate(model, s, delta)), so H2/H3 never need to edit this file.
## A missing or broken vm script falls back to a clean, slot-coloured placeholder (never crashes).
## Every model returned by build() is guaranteed to have a Marker3D child named "Muzzle".

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")
const Skins := preload("res://entities/weapons/viewmodels/WeaponSkins.gd")

const VM_DIR: String = "res://entities/weapons/viewmodels/"

## GDD order (contract §1).
const ALL_IDS: Array[StringName] = [
	&"zucrow_carbine", &"coil_nailer_2k1", &"cryo_scatter_12", &"tesla_arc_rifle",
	&"slide_rule_sidearm", &"grade_curve_revolver", &"train_whistle_cannon", &"lorentz_railgun",
	&"tailgate_grill", &"drum_mortar", &"boilermaker_sledge", &"unfinished_p_boomerang",
	&"pete_bot_drone", &"textbook_grenade", &"bluelight_emp", &"detour_wall",
]

const SLOT_OF: Dictionary = {
	&"zucrow_carbine": &"primary", &"coil_nailer_2k1": &"primary", &"cryo_scatter_12": &"primary",
	&"tesla_arc_rifle": &"primary", &"slide_rule_sidearm": &"secondary", &"grade_curve_revolver": &"secondary",
	&"train_whistle_cannon": &"heavy", &"lorentz_railgun": &"heavy", &"tailgate_grill": &"heavy",
	&"drum_mortar": &"heavy", &"boilermaker_sledge": &"melee", &"unfinished_p_boomerang": &"melee",
	&"pete_bot_drone": &"gadget", &"textbook_grenade": &"gadget", &"bluelight_emp": &"gadget",
	&"detour_wall": &"gadget",
}

## Default pose (camera space, metres / degrees). vm scripts override any subset of keys.
##   rest: model origin (grip) position at hip.  ads: position while aiming (sights on screen centre).
##   ads_fov: world-camera FOV delta while aiming (viewmodel camera gets 25% of it, like FirstPersonCamera3D).
##   sprint_rot: extra rotation (deg) at full sprint.  sprint_pos: extra offset at full sprint.
const DEFAULT_POSE: Dictionary = {
	"rest": Vector3(0.22, -0.20, -0.44),
	"ads": Vector3(0.0, -0.13, -0.36),
	"ads_fov": -12.0,
	"sprint_rot": Vector3(-12.0, 38.0, 10.0),
	"sprint_pos": Vector3(-0.04, -0.05, 0.03),
}

const SLOT_POSE: Dictionary = {
	&"secondary": {"rest": Vector3(0.19, -0.19, -0.38), "ads": Vector3(0.0, -0.105, -0.33), "ads_fov": -8.0},
	&"heavy": {"rest": Vector3(0.25, -0.24, -0.50), "ads": Vector3(0.0, -0.15, -0.42), "ads_fov": -10.0},
	&"melee": {"rest": Vector3(0.26, -0.26, -0.42), "ads": Vector3(0.20, -0.22, -0.40), "ads_fov": 0.0},
	&"gadget": {"rest": Vector3(0.24, -0.24, -0.40), "ads": Vector3(0.20, -0.20, -0.38), "ads_fov": 0.0},
}

## Cache: id -> {"script": Script or null, "methods": Dictionary(name -> true)}
static var _cache: Dictionary = {}


# --- Discovery -------------------------------------------------------------------
static func vm_path(id: StringName) -> String:
	return VM_DIR + "vm_%s.gd" % String(id)


## Returns the vm script for `id`, or null if missing / failed to load. Cached.
static func get_vm_script(id: StringName) -> Script:
	return _entry(id).get("script", null) as Script


## True when a dedicated vm_<id>.gd exists and defines a static build().
static func has_custom(id: StringName) -> bool:
	return _has(id, &"build")


static func all_ids() -> Array[StringName]:
	return ALL_IDS.duplicate()


static func slot_of(id: StringName) -> StringName:
	return SLOT_OF.get(id, &"primary")


## Drop the cache (e.g. after hot-reloading vm scripts in the editor/tests).
static func clear_cache() -> void:
	_cache.clear()


static func _entry(id: StringName) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var e: Dictionary = {"script": null, "methods": {}}
	var path: String = vm_path(id)
	if String(id) != "" and ResourceLoader.exists(path):
		var s: Script = load(path) as Script
		if s != null and s.can_instantiate():
			e["script"] = s
			for m: Dictionary in s.get_script_method_list():
				(e["methods"] as Dictionary)[StringName(m.get("name", ""))] = true
		elif s != null:
			push_warning("ViewmodelFactory: %s failed to compile; using placeholder" % path)
	_cache[id] = e
	return e


static func _has(id: StringName, method: StringName) -> bool:
	var e: Dictionary = _entry(id)
	return e.get("script", null) != null and (e["methods"] as Dictionary).has(method)


# --- Public API ------------------------------------------------------------------
## Builds the first-person viewmodel. Root faces -Z, origin ~ grip. Always has a "Muzzle" Marker3D.
## Meshes are NOT stamped onto layer 20 here (the rig calls Kit.stamp_viewmodel); see build_viewmodel().
static func build(id: StringName, tier: int = 0, skin_id: StringName = &"") -> Node3D:
	var model: Node3D = null
	if _has(id, &"build"):
		var s: Script = get_vm_script(id)
		var r: Variant = s.call(&"build", tier)
		if r is Node3D:
			model = r as Node3D
		else:
			push_warning("ViewmodelFactory: vm_%s.build() did not return a Node3D; using placeholder" % String(id))
			if r is Node:
				(r as Node).free()
	if model == null:
		model = build_placeholder(id, tier)
	if model.name == "" or String(model.name).begins_with("@"):
		model.name = "VM_%s" % String(id)
	model.set_meta(&"weapon_id", id)
	model.set_meta(&"tier", tier)
	_ensure_muzzle(model)
	if skin_id != &"" and not bool(model.get_meta(&"vm_placeholder", false)):
		Skins.apply(model, id, skin_id)   # unknown skins are ignored
	return model


## Skin the owner player has equipped for `id` (player meta weapon_skins: weapon_id -> skin_id), or &"".
## Rig usage: VMFactory.build_viewmodel(id, tier, VMFactory.skin_for_owner(owner_player, id)).
## Optional `slot` = fallback key (ShopService currently keys by slot name).
static func skin_for_owner(owner: Object, id: StringName, slot: StringName = &"") -> StringName:
	return Skins.skin_for_owner(owner, id, slot)


## build_viewmodel() with the owner's equipped skin.
static func build_viewmodel_for(id: StringName, tier: int, owner: Object) -> Node3D:
	return build_viewmodel(id, tier, skin_for_owner(owner, id))


## build_world_model() with the owner's equipped skin.
static func build_world_model_for(id: StringName, tier: int, owner: Object, scale: float = 1.0) -> Node3D:
	return build_world_model(id, tier, scale, skin_for_owner(owner, id))


## build() + stamp onto viewmodel layer 20, shadows off. Convenience for the rig and capture harness.
static func build_viewmodel(id: StringName, tier: int = 0, skin_id: StringName = &"") -> Node3D:
	var m: Node3D = build(id, tier, skin_id)
	Kit.stamp_viewmodel(m)
	return m


## Pose dictionary with every key present (defaults merged under the vm script's pose()).
static func pose(id: StringName) -> Dictionary:
	var p: Dictionary = DEFAULT_POSE.duplicate()
	var sp: Dictionary = SLOT_POSE.get(slot_of(id), {})
	for k: String in sp:
		p[k] = sp[k]
	if _has(id, &"pose"):
		var r: Variant = get_vm_script(id).call(&"pose")
		if r is Dictionary:
			for k2: Variant in (r as Dictionary):
				p[k2] = (r as Dictionary)[k2]
	return p


## Per-frame animation hook. `s` keys (all optional): fire_t, reload_t, charge, heat, energy, equip_t, firing, ads.
static func animate(id: StringName, model: Node3D, s: Dictionary, delta: float) -> void:
	if model == null or not is_instance_valid(model):
		return
	if _has(id, &"animate") and not bool(model.get_meta(&"vm_placeholder", false)):
		get_vm_script(id).call(&"animate", model, s, delta)
	else:
		_animate_placeholder(model, s, delta)


## Third-person / pickup model: same geometry at world scale, render layer 1, casts shadows.
## Barrel along -Z, grip at origin. Attach to the avatar's hand (contract §8).
static func build_world_model(id: StringName, tier: int = 0, scale: float = 1.0, skin_id: StringName = &"") -> Node3D:
	var m: Node3D = build(id, tier, skin_id)
	m.name = "WM_%s" % String(id)
	m.scale = Vector3.ONE * scale
	m.set_meta(&"world_model", true)
	_strip_gloves(m)
	_stamp_world(m)
	return m


## First-person gloved hands (nodes named "Glove*") don't belong on the third-person/pickup model.
static func _strip_gloves(n: Node) -> void:
	for c: Node in n.get_children():
		if String(c.name).begins_with("Glove"):
			n.remove_child(c)
			c.free()
		else:
			_strip_gloves(c)


static func _stamp_world(n: Node) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = 1
	if n is GeometryInstance3D:
		var gi := n as GeometryInstance3D
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		# Tiny text stamps / thin glow strips don't need shadows (cheap + avoids acne).
		if n is MeshInstance3D and (n as MeshInstance3D).mesh is TextMesh:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if n is Light3D:
		(n as Light3D).light_cull_mask = 0xFFFFF
	for c: Node in n.get_children():
		_stamp_world(c)


static func _ensure_muzzle(model: Node3D) -> void:
	if model.get_node_or_null(^"Muzzle") is Marker3D:
		return
	var deep: Node = model.find_child("Muzzle", true, false)
	if deep is Marker3D:
		return
	push_warning("ViewmodelFactory: %s has no Muzzle marker; adding one" % String(model.name))
	var aabb: AABB = model_aabb(model)
	var z: float = aabb.position.z if aabb.size != Vector3.ZERO else -0.5
	Kit.marker(model, "Muzzle", Vector3(0.0, aabb.get_center().y if aabb.size != Vector3.ZERO else 0.05, z))


## Local-space AABB of all meshes under `root` (relative to root). Used by the capture harness and fallbacks.
static func model_aabb(root: Node3D) -> AABB:
	var acc: Array = [AABB(), false]
	_aabb_rec(root, Transform3D.IDENTITY, acc, true)
	return acc[0]


static func _aabb_rec(n: Node, xf: Transform3D, acc: Array, is_root: bool) -> void:
	var t: Transform3D = xf
	if not is_root and n is Node3D:
		t = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null and (n as Node3D).visible:
		var b: AABB = t * (n as MeshInstance3D).mesh.get_aabb()
		if not acc[1]:
			acc[0] = b
			acc[1] = true
		else:
			acc[0] = (acc[0] as AABB).merge(b)
	for c: Node in n.get_children():
		_aabb_rec(c, t, acc, false)


# --- Placeholder -------------------------------------------------------------------
## Clean generic stand-in used until a dedicated vm_<id>.gd lands. Slot-shaped, labelled, rarity strip.
static func build_placeholder(id: StringName, tier: int = 0) -> Node3D:
	var root := Node3D.new()
	root.name = "VM_%s" % String(id)
	root.set_meta(&"vm_placeholder", true)
	var M: Dictionary = Kit.std_materials()
	var slot: StringName = slot_of(id)
	var acc: StandardMaterial3D = Kit.emissive(Kit.COL_RUSH_GOLD, 1.2)
	var kick := Kit.pivot(root, "Kick")
	match slot:
		&"melee":
			Kit.cyl(kick, "Handle", 0.016, 0.42, Vector3(0, 0.12, 0), M["wood"], "y", 10)
			Kit.bevel_box(kick, "Head", Vector3(0.07, 0.07, 0.16), Vector3(0, 0.34, -0.02), M["gunmetal"], 0.008)
			Kit.rarity_strip(kick, tier, Vector3(0.072, 0.012, 0.12), Vector3(0, 0.34, -0.02))
			Kit.marker(kick, "Muzzle", Vector3(0, 0.34, -0.1))
		&"gadget":
			Kit.bevel_box(kick, "Body", Vector3(0.09, 0.06, 0.09), Vector3(0, 0.03, -0.04), M["obsidian"], 0.01)
			Kit.box(kick, "Lamp", Vector3(0.05, 0.012, 0.05), Vector3(0, 0.066, -0.04), acc)
			Kit.rarity_strip(kick, tier, Vector3(0.092, 0.01, 0.092), Vector3(0, 0.0, -0.04))
			Kit.marker(kick, "Muzzle", Vector3(0, 0.03, -0.1))
		_:
			var scale: float = 0.7 if slot == &"secondary" else (1.25 if slot == &"heavy" else 1.0)
			var L: float = 0.46 * scale
			Kit.bevel_box(kick, "Receiver", Vector3(0.05, 0.075, L * 0.55), Vector3(0, 0.05, -L * 0.2), M["gunmetal"], 0.008)
			Kit.cyl(kick, "Barrel", 0.014, L * 0.55, Vector3(0, 0.06, -L * 0.7), M["steel"], "z", 12)
			Kit.bevel_box(kick, "Grip", Vector3(0.035, 0.11, 0.045), Vector3(0, -0.03, 0.02), M["rubber"], 0.006, Vector3(-14, 0, 0))
			if slot != &"secondary":
				Kit.bevel_box(kick, "Stock", Vector3(0.04, 0.07, 0.16), Vector3(0, 0.03, 0.14), M["obsidian"], 0.008)
			Kit.rarity_strip(kick, tier, Vector3(0.052, 0.008, L * 0.4), Vector3(0, 0.09, -L * 0.2))
			Kit.box(kick, "SightPost", Vector3(0.006, 0.02, 0.006), Vector3(0, 0.098, -L * 0.42), acc)
			Kit.label(kick, "Tag", String(id).to_upper(), Vector3(0.0262, 0.05, -L * 0.2), acc, 0.0005, 0.0005, Vector3(0, 90, 0), 24)
			Kit.marker(kick, "Muzzle", Vector3(0, 0.06, -L * 0.98))
			Kit.marker(kick, "Optic", Vector3(0, 0.1, -L * 0.1))
	return root


static func _animate_placeholder(model: Node3D, s: Dictionary, _delta: float) -> void:
	var kick: Node3D = model.get_node_or_null(^"Kick") as Node3D
	if kick == null:
		return
	var ft: float = clampf(float(s.get("fire_t", 1.0)), 0.0, 1.0)
	var k: float = (1.0 - ft) * (1.0 - ft)
	kick.position = Vector3(0.0, 0.0, 0.02 * k)
	kick.rotation_degrees = Vector3(4.0 * k, 0.0, 0.0)
