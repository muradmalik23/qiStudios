extends RefCounted
## Viewmodel 11: Boilermaker Sledge (melee, melee_charge). Owner: weapons worker H3.
## A forge sledgehammer: riveted boiler-steel head whose striking faces and vents glow forge-orange,
## hotter as the slam charges; a boiler pressure gauge on the back face (facing you) redlines at full charge.
## Origin = right-hand grip on the handle. Children: "Swing" (animated pivot) > everything; "Muzzle" at the front face.

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")

const BASE_ROT := Vector3.ZERO   # extra euler (deg) on top of _base_basis()
const FORGE := Color(1.0, 0.42, 0.08)


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "vm_boilermaker_sledge"
	var m := Kit.std_materials()
	var swing := Kit.pivot(root, "Swing")
	swing.basis = _base_basis()
	var head_steel := Kit.mat(Color(0.20, 0.205, 0.22), 0.85, 0.38)
	var leather := Kit.mat(Color(0.12, 0.08, 0.06), 0.0, 0.8)
	var forge := Kit.emissive(FORGE, 1.2, 0.55)
	var forge_vent := Kit.emissive(FORGE, 1.6, 0.4)

	# --- Handle -------------------------------------------------------------
	Kit.cyl(swing, "Handle", 0.017, 0.78, Vector3(0, 0.03, 0), m["wood"], "y", 12)
	Kit.cyl(swing, "Grip", 0.0215, 0.26, Vector3(0, -0.005, 0), leather, "y", 12)
	for i in 6:
		Kit.torus(swing, "Wrap%d" % i, 0.019, 0.0245, Vector3(0, -0.11 + i * 0.043, 0), m["gold"] if i % 2 == 0 else leather, "y", 14).rotation_degrees = Vector3(14, 0, 8)
	Kit.cyl(swing, "Pommel", 0.027, 0.035, Vector3(0, -0.375, 0), m["gold"], "y", 14)
	Kit.cyl(swing, "PommelCap", 0.02, 0.012, Vector3(0, -0.398, 0), m["gunmetal"], "y", 14)
	Kit.cyl(swing, "Collar", 0.025, 0.07, Vector3(0, 0.405, 0), m["steel"], "y", 12)
	Kit.cyl(swing, "CollarBand", 0.028, 0.014, Vector3(0, 0.375, 0), m["gold"], "y", 12)
	var ring := Kit.torus(swing, "RarityRing", 0.0175, 0.025, Vector3(0, 0.31, 0), Kit.rarity_material(tier), "y", 16)
	ring.name = "RarityRing"

	# --- Head (long axis Z; front face = -Z) ---------------------------------
	var head := Kit.pivot(swing, "Head", Vector3(0, 0.495, 0))
	head.scale = Vector3.ONE * 0.9   # lead polish: head ~10% smaller
	Kit.bevel_box(head, "Block", Vector3(0.105, 0.115, 0.23), Vector3.ZERO, head_steel, 0.014)
	for sz: float in [-1.0, 1.0]:
		Kit.bevel_box(head, "FacePlate", Vector3(0.122, 0.132, 0.03), Vector3(0, 0, sz * 0.122), m["gunmetal"], 0.01)
		Kit.box(head, "Band", Vector3(0.112, 0.122, 0.018), Vector3(0, 0, sz * 0.068), m["gold"])
	# Glowing front striking face (the business end) + rear face ring behind the gauge
	Kit.box(head, "ForgeFace", Vector3(0.086, 0.096, 0.006), Vector3(0, 0, -0.1385), forge)
	# Side vents (3 slots each side) glowing like an open firebox
	for sx: float in [-1.0, 1.0]:
		for i in 3:
			Kit.box(head, "Vent", Vector3(0.004, 0.012, 0.075), Vector3(sx * 0.0535, 0.028 - i * 0.026, 0.0), forge_vent)
		for cy: float in [-1.0, 1.0]:
			for cz: float in [-1.0, 1.0]:
				Kit.sphere(head, "Rivet", 0.0075, Vector3(sx * 0.0535, cy * 0.045, cz * 0.048), m["brass"])
	Kit.label(head, "Stamp", "BOILER", Vector3(0.0545, -0.047, 0.0), m["black"], 0.0006, 0.0008, Vector3(0, 90, 0), 28)
	# Boiler pressure gauge on the rear face (it faces the player)
	Kit.cyl(head, "Gauge", 0.034, 0.016, Vector3(0, 0.0, 0.145), m["brass"], "z", 20)
	Kit.cyl(head, "GaugeDial", 0.028, 0.004, Vector3(0, 0.0, 0.1545), Kit.mat(Color(0.95, 0.93, 0.85), 0.0, 0.5), "z", 20)
	Kit.box(head, "Redline", Vector3(0.012, 0.007, 0.002), Vector3(0.017, 0.016, 0.1572), Kit.emissive(Color(1, 0.1, 0.05), 1.5, 0.8), Vector3(0, 0, -45))
	var needle := Kit.pivot(head, "Needle", Vector3(0, 0, 0.158))
	Kit.box(needle, "NeedleBar", Vector3(0.0035, 0.024, 0.0015), Vector3(0, 0.011, 0), m["black"])
	Kit.sphere(head, "NeedleHub", 0.004, Vector3(0, 0, 0.1585), m["gold"])
	Kit.cyl(head, "Valve", 0.008, 0.025, Vector3(0, 0.068, 0.07), m["brass"], "y", 10)
	Kit.cyl(head, "ValveCap", 0.013, 0.006, Vector3(0, 0.083, 0.07), m["gold"], "y", 10)
	# Rarity: strip along the top ridge (+ along the bottom for Senior/Grad)
	Kit.rarity_strip(head, tier, Vector3(0.012, 0.004, 0.19), Vector3(0, 0.0585, 0))
	if tier >= 3:
		Kit.rarity_strip(head, tier, Vector3(0.012, 0.004, 0.19), Vector3(0, -0.0585, 0))
		Kit.torus(head, "GradHalo", 0.06, 0.066, Vector3(0, 0, -0.142), Kit.rarity_material(tier), "z", 24)
	Kit.marker(head, "Muzzle", Vector3(0, 0, -0.15))
	# --- Hand ----------------------------------------------------------------
	Kit.glove(swing, Vector3(0, 0.0, 0), Vector3(0, -8, 0), 0.0215, 1.0)
	# Forge-glow materials to drive from animate()
	root.set_meta(&"forge_mats", [forge, forge_vent])
	root.set_meta(&"t", 0.0)
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.21, -0.25, -0.42),
		"ads": Vector3(0.17, -0.23, -0.42),
		"ads_fov": 0.0,
		"sprint_rot": Vector3(-18.0, 20.0, 22.0),
	}


static func animate(model: Node3D, s: Dictionary, delta: float) -> void:
	if model == null:
		return
	var swing := model.get_node_or_null("Swing") as Node3D
	if swing == null:
		return
	var t: float = float(model.get_meta(&"t", 0.0)) + delta
	model.set_meta(&"t", t)
	var charge: float = clampf(float(s.get("charge", 0.0)), 0.0, 1.0)
	var fire_t: float = clampf(float(s.get("fire_t", 1.0)), 0.0, 1.0)
	var rot := BASE_ROT
	var pos := Vector3.ZERO
	# Wind-up while charging the slam: haul it back over the shoulder, shaking when maxed
	if charge > 0.0:
		var e := 1.0 - pow(1.0 - charge, 2.0)
		rot += Vector3(32.0, 0.0, -10.0) * e
		pos += Vector3(0.02, 0.05, 0.04) * e
		if charge >= 0.98:
			rot += Vector3(sin(t * 61.0), sin(t * 47.0), sin(t * 53.0)) * 1.4
	# Swing (tap) / slam release: quick cock back, chop forward-down across the screen, recover
	if fire_t < 1.0:
		var a := Vector3.ZERO
		if fire_t < 0.1:
			a = Vector3(22.0, 0, 0) * (fire_t / 0.1)
		elif fire_t < 0.32:
			var u := (fire_t - 0.1) / 0.22
			u = u * u * (3.0 - 2.0 * u)
			a = Vector3(22.0, 0, 0).lerp(Vector3(-92.0, 18.0, 34.0), u)
		else:
			var u2 := (fire_t - 0.32) / 0.68
			u2 = u2 * u2 * (3.0 - 2.0 * u2)
			a = Vector3(-92.0, 18.0, 34.0).lerp(Vector3.ZERO, u2)
		rot += a
		pos += Vector3(-0.05, -0.04, -0.08) * clampf(-a.x / 92.0, 0.0, 1.0)
	swing.basis = _base_basis() * Basis.from_euler(rot * (PI / 180.0))
	swing.position = pos
	# Forge glow + pressure needle
	var heat := charge
	if fire_t < 0.35:
		heat = maxf(heat, 0.35 * (1.0 - fire_t / 0.35))
	var mats: Array = model.get_meta(&"forge_mats", [])
	var flicker := 1.0 + 0.08 * sin(t * 17.0) * sin(t * 6.1)
	for i in mats.size():
		var mm := mats[i] as StandardMaterial3D
		if mm != null:
			mm.emission_energy_multiplier = (1.2 + 6.5 * heat) * flicker * (1.0 if i == 0 else 1.3)
			mm.emission = FORGE.lerp(Color(1.0, 0.85, 0.45), heat * 0.6)
	var needle := swing.get_node_or_null("Head/Needle") as Node3D
	if needle != null:
		var ang := lerpf(110.0, -50.0, heat)
		if charge >= 0.98:
			ang += sin(t * 40.0) * 4.0
		needle.rotation_degrees = Vector3(0, 0, ang)


## Rest orientation: handle (local +Y) stands up and leans away from the camera; the striking face (local -Z)
## points forward-left so you see the glowing side vents and the pressure gauge on the back face.
static func _base_basis() -> Basis:
	var y := Vector3(0.1, 1.0, -0.42).normalized()
	var f := Vector3(-0.62, 0.0, -0.78)
	f = (f - y * f.dot(y)).normalized()
	var z := -f
	var x := y.cross(z).normalized()
	return Basis(x, y, z)