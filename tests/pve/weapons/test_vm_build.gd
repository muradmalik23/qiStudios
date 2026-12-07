extends SceneTree
## Headless: builds all 16 weapon ids via ViewmodelFactory (missing vm files -> placeholder) at tiers 0..4 and checks:
## Muzzle marker, rarity accent meshes, pose() keys/types, ADS centring of the Optic marker (H1-owned ids strictly),
## animate() runs across idle/fire/reload/charge/low-energy states, world model is layer 1 + shadows on,
## nodes free cleanly (no orphans). Run:
##   .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_vm_build.gd

const VMFactory := preload("res://entities/weapons/viewmodels/ViewmodelFactory.gd")
const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")

const H1_IDS: Array[StringName] = [&"zucrow_carbine", &"coil_nailer_2k1", &"cryo_scatter_12", &"tesla_arc_rifle", &"slide_rule_sidearm", &"grade_curve_revolver"]
const MAX_MESHES: int = 220

var _fails: int = 0
var _checks: int = 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	for id: StringName in VMFactory.all_ids():
		var custom: bool = VMFactory.has_custom(id)
		var mesh_count: int = 0
		for tier: int in 5:
			var m: Node3D = VMFactory.build(id, tier)
			_check(m != null, "%s t%d build returned null" % [id, tier])
			if m == null:
				continue
			var muzzle: Node = m.get_node_or_null(^"Muzzle")
			if muzzle == null:
				muzzle = m.find_child("Muzzle", true, false)
			_check(muzzle is Marker3D, "%s t%d has Muzzle Marker3D" % [id, tier])
			var stats: Dictionary = {"meshes": 0, "rarity": 0, "bad_layer": 0}
			_scan(m, stats)
			mesh_count = int(stats["meshes"])
			_check(int(stats["rarity"]) > 0, "%s t%d has rarity accent geometry" % [id, tier])
			_check(mesh_count >= (20 if custom else 3), "%s t%d detail: %d meshes" % [id, tier, mesh_count])
			_check(mesh_count <= MAX_MESHES, "%s t%d too many meshes: %d" % [id, tier, mesh_count])
			# Style consistency: every viewmodel shows gloved hands (Kit.glove / Kit.glove_on -> nodes named "Glove*").
			if tier == 0:
				_check(m.find_children("Glove*", "", true, false).size() >= 1, "%s has >=1 gloved hand node (Glove*)" % id)
			# Rarity material colour matches tier.
			var acc: MeshInstance3D = _first_rarity(m)
			if acc != null and acc.material_override is StandardMaterial3D:
				var em: Color = (acc.material_override as StandardMaterial3D).emission
				_check(em.is_equal_approx(Kit.tier_color(tier)), "%s t%d rarity colour %s" % [id, tier, em])
			# animate across states (60 frames each), must not crash / leave invalid nodes.
			var states: Array[Dictionary] = [
				{"fire_t": 1.0, "reload_t": -1.0, "energy": 1.0, "firing": false},
				{"fire_t": 0.0, "firing": true, "energy": 0.7, "heat": 0.5, "charge": 1.0},
				{"fire_t": 1.0, "reload_t": 0.5, "energy": 0.0},
				{"fire_t": 0.5, "reload_t": -1.0, "energy": 0.2, "ads": 1.0, "equip_t": 0.3},
				{},
			]
			for s: Dictionary in states:
				for f: int in 60:
					var s2: Dictionary = s.duplicate()
					if s2.has("fire_t") and bool(s2.get("firing", false)):
						s2["fire_t"] = fmod(float(f) / 12.0, 1.0)
					VMFactory.animate(id, m, s2, 1.0 / 60.0)
			_check(is_instance_valid(m), "%s t%d valid after animate" % [id, tier])
			if tier == 0:
				_check_pose(id, m)
			m.free()
			_check(not is_instance_valid(m), "%s t%d freed" % [id, tier])
		# World model.
		var wm: Node3D = VMFactory.build_world_model(id, 2)
		var ws: Dictionary = {"meshes": 0, "rarity": 0, "bad_layer": 0, "no_shadow": 0}
		_scan_world(wm, ws)
		_check(int(ws["bad_layer"]) == 0, "%s world model all meshes on layer 1 (%d bad)" % [id, int(ws["bad_layer"])])
		_check(int(ws["shadow"]) > 0, "%s world model casts shadows" % id)
		_check(wm.find_children("Glove*", "", true, false).is_empty(), "%s world model has no first-person gloves" % id)
		wm.free()
		# Viewmodel stamping.
		var vm: Node3D = VMFactory.build_viewmodel(id, 1)
		var vs: Dictionary = {"bad": 0}
		_scan_vm(vm, vs)
		_check(int(vs["bad"]) == 0, "%s viewmodel stamped to layer 20 / no shadows" % id)
		vm.free()
		print("  %-24s custom=%s meshes=%d" % [String(id), str(custom), mesh_count])
	for id2: StringName in H1_IDS:
		_check(VMFactory.has_custom(id2), "H1 id %s has a dedicated vm script" % id2)
	# Unknown id -> placeholder, still has muzzle.
	var unk: Node3D = VMFactory.build(&"does_not_exist", 0)
	_check(unk != null and unk.get_node_or_null(^"Kick/Muzzle") != null, "unknown id -> placeholder with Muzzle")
	if unk != null:
		unk.free()
	_check_skins()
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_check(orphans_after <= orphans_before, "no orphan nodes leaked (%d -> %d)" % [orphans_before, orphans_after])
	if _fails == 0:
		print("PASS: test_vm_build (%d checks)" % _checks)
		quit(0)
	else:
		print("FAIL: test_vm_build %d/%d checks failed" % [_fails, _checks])
		quit(1)


func _check_skins() -> void:
	# Cosmetic skins (Rest Stops: player meta weapon_skins weapon_id -> skin_id).
	var owner := Node3D.new()
	_check(VMFactory.skin_for_owner(owner, &"textbook_grenade") == &"", "no weapon_skins meta -> no skin")
	owner.set_meta(&"weapon_skins", {"textbook_grenade": "waffle_fry", &"zucrow_carbine": &"bogus_skin"})
	_check(VMFactory.skin_for_owner(owner, &"textbook_grenade") == &"waffle_fry", "owner meta -> waffle_fry")
	_check(VMFactory.skin_for_owner(owner, &"zucrow_carbine") == &"", "unknown skin id ignored")
	owner.set_meta(&"weapon_skins", {"gadget1": "waffle_fry"})
	_check(VMFactory.skin_for_owner(owner, &"textbook_grenade") == &"", "slot-keyed skin ignored without slot arg")
	_check(VMFactory.skin_for_owner(owner, &"textbook_grenade", &"gadget1") == &"waffle_fry", "slot-keyed skin (ShopService format) via slot fallback")
	_check(VMFactory.skin_for_owner(owner, &"zucrow_carbine", &"gadget1") == &"", "slot fallback validated against weapon id")
	owner.set_meta(&"weapon_skins", "garbage")
	_check(VMFactory.skin_for_owner(owner, &"textbook_grenade") == &"", "non-dictionary meta ignored")
	owner.free()
	var plain: Node3D = VMFactory.build(&"textbook_grenade", 0)
	var sk: Node3D = VMFactory.build_viewmodel(&"textbook_grenade", 0, &"waffle_fry")
	_check(sk.get_meta(&"skin_id", &"") == &"waffle_fry", "waffle_fry applied (skin_id meta)")
	var cov: MeshInstance3D = sk.find_child("CoverTop", true, false) as MeshInstance3D
	_check(cov != null and cov.material_override is StandardMaterial3D and (cov.material_override as StandardMaterial3D).albedo_texture != null, "waffle_fry cover has waffle texture")
	var pc: MeshInstance3D = plain.find_child("CoverTop", true, false) as MeshInstance3D
	_check(pc != null and not (pc.material_override is StandardMaterial3D and (pc.material_override as StandardMaterial3D).albedo_texture != null), "unskinned book keeps its own cover material")
	_check(not plain.has_meta(&"skin_id"), "unskinned build has no skin_id")
	var unk: Node3D = VMFactory.build(&"zucrow_carbine", 0, &"bogus_skin")
	_check(not unk.has_meta(&"skin_id"), "unknown skin on carbine ignored")
	var wm: Node3D = VMFactory.build_world_model(&"textbook_grenade", 1, 1.0, &"waffle_fry")
	_check(wm.get_meta(&"skin_id", &"") == &"waffle_fry", "world model gets waffle_fry")
	for n: Node in [plain, sk, unk, wm]:
		n.free()


func _check_pose(id: StringName, m: Node3D) -> void:
	var p: Dictionary = VMFactory.pose(id)
	for k: String in ["rest", "ads", "ads_fov", "sprint_rot"]:
		_check(p.has(k), "%s pose has %s" % [id, k])
	_check(p.get("rest") is Vector3 and p.get("ads") is Vector3 and p.get("sprint_rot") is Vector3, "%s pose vectors typed" % id)
	_check(typeof(p.get("ads_fov")) == TYPE_FLOAT or typeof(p.get("ads_fov")) == TYPE_INT, "%s ads_fov numeric" % id)
	_check(float(p.get("ads_fov", 0.0)) <= 0.0, "%s ads_fov is <= 0 (zoom in)" % id)
	var rest: Vector3 = p.get("rest", Vector3.ZERO)
	_check(rest.x > 0.05 and rest.y < -0.05 and rest.z < -0.2, "%s rest sits lower-right in front (%s)" % [id, rest])
	var optic: Node3D = m.get_node_or_null(^"Optic") as Node3D
	if optic != null and H1_IDS.has(id):
		var ads: Vector3 = p.get("ads", Vector3.ZERO)
		var c: Vector3 = ads + optic.position
		_check(absf(c.x) < 0.004 and absf(c.y) < 0.004, "%s ADS centres the Optic marker on screen (%s)" % [id, c])
		_check(c.z < -0.12 and c.z > -0.6, "%s ADS optic eye distance sane (%.3f)" % [id, c.z])
	if H1_IDS.has(id):
		var mz: Node3D = m.get_node_or_null(^"Muzzle") as Node3D
		_check(mz != null and mz.position.z < -0.15, "%s Muzzle is forward of the grip" % id)


func _scan(n: Node, st: Dictionary) -> void:
	if n is MeshInstance3D:
		st["meshes"] = int(st["meshes"]) + 1
		if n.has_meta(&"rarity_accent"):
			st["rarity"] = int(st["rarity"]) + 1
	for c: Node in n.get_children():
		_scan(c, st)


func _first_rarity(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D and n.has_meta(&"rarity_accent"):
		return n as MeshInstance3D
	for c: Node in n.get_children():
		var r: MeshInstance3D = _first_rarity(c)
		if r != null:
			return r
	return null


func _scan_world(n: Node, st: Dictionary) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.layers != 1:
			st["bad_layer"] = int(st["bad_layer"]) + 1
		if mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			st["shadow"] = int(st.get("shadow", 0)) + 1
	for c: Node in n.get_children():
		_scan_world(c, st)


func _scan_vm(n: Node, st: Dictionary) -> void:
	if n is GeometryInstance3D:
		var gi := n as GeometryInstance3D
		if gi.layers != Kit.VIEWMODEL_LAYER_MASK or gi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			st["bad"] = int(st["bad"]) + 1
	for c: Node in n.get_children():
		_scan_vm(c, st)
