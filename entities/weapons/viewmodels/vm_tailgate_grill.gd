extends RefCounted
## Viewmodel #9: Tailgate Grill Flamethrower ("The Smokin' Boilermaker"). A black barrel-grill body with a glowing
## coal grate, lid thermometer, chimney and wooden lid handle; a propane tank slung underneath (its gauge follows
## s.energy = fuel), a steel nozzle with a flickering blue/orange pilot flame, and a spatula bayonet.
## Contract §8: static build/pose/animate, root faces -Z, origin at the grip, child Marker3D "Muzzle" (+ "Optic").

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")

const GY := 0.10     # grill barrel axis height
const GR := 0.085    # grill barrel radius
const SIGHT_Y := 0.285


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "TailgateGrill"
	var m: Dictionary = Kit.std_materials()
	# Polish pass: charcoal enamel w/ rim light instead of near-black, and real gold.
	m["black"] = _paint(Color(0.165, 0.165, 0.19), 0.3, 0.35)
	m["gunmetal"] = _paint(Color(0.24, 0.25, 0.28), 0.65, 0.35)
	m["obsidian"] = _paint(Color(0.20, 0.20, 0.23), 0.3, 0.38)
	m["rubber"] = _paint(Color(0.15, 0.15, 0.16), 0.0, 0.8)
	m["gold"] = Kit.mat(Kit.tier_color(4), 0.85, 0.3)  # Kit Grad gold (single source of truth)
	m["rush"] = Kit.mat(Kit.COL_RUSH_GOLD, 0.85, 0.3)
	var rar: StandardMaterial3D = Kit.rarity_material(tier)
	var body: Node3D = Kit.pivot(root, "Body")
	var enamel: StandardMaterial3D = _paint(Color(0.165, 0.165, 0.19), 0.4, 0.35)

	# --- Barrel grill body -------------------------------------------------------
	Kit.cyl(body, "Barrel", GR, 0.40, Vector3(0, GY, -0.20), enamel, "z", 28)
	Kit.cyl(body, "EndCapRear", GR + 0.005, 0.016, Vector3(0, GY, 0.0), m.gunmetal, "z", 28)
	Kit.cyl(body, "EndCapFront", GR + 0.005, 0.016, Vector3(0, GY, -0.40), m.gunmetal, "z", 28)
	# Lid seam (rarity glow on the camera side, gold on the far side) + hinges
	Kit.rarity_strip(body, tier, Vector3(0.006, 0.007, 0.38), Vector3(-GR - 0.001, GY + 0.008, -0.20))
	Kit.box(body, "LidSeamR", Vector3(0.006, 0.007, 0.38), Vector3(GR + 0.001, GY + 0.008, -0.20), m.rush)
	for i: int in 2:
		Kit.cyl(body, "Hinge%d" % i, 0.008, 0.03, Vector3(GR + 0.004, GY + 0.008, -0.08 - 0.24 * float(i)), m.steel, "z", 10)
	# Coal grate window on the left flank: glowing coals behind steel bars.
	var coal_mat: StandardMaterial3D = Kit.emissive(Color(1.0, 0.36, 0.06), 2.2, 0.5)
	Kit.box(body, "CoalBed", Vector3(0.006, 0.045, 0.27), Vector3(-0.079, GY - 0.03, -0.20), coal_mat)
	for i: int in 4:
		Kit.cyl(body, "GrateBar%d" % i, 0.0028, 0.28, Vector3(-0.0835, GY - 0.048 + 0.012 * float(i), -0.20), m.steel, "z", 6)
	Kit.box(body, "GrateFrameT", Vector3(0.006, 0.005, 0.29), Vector3(-0.082, GY - 0.006, -0.20), m.gunmetal)
	Kit.box(body, "GrateFrameB", Vector3(0.006, 0.005, 0.29), Vector3(-0.078, GY - 0.055, -0.20), m.gunmetal)
	# Name on the lid, tilted to follow the curve.
	Kit.label(body, "LidText", "THE SMOKIN'\nBOILERMAKER", Vector3(-(GR * 0.82 + 0.004), GY + GR * 0.57, -0.20), m.rush, 0.0007, 0.0012, Vector3(-35, -90, 0), 32)

	Kit.label(body, "LidTextR", "THE SMOKIN'\nBOILERMAKER", Vector3(GR * 0.82 + 0.004, GY + GR * 0.57, -0.20), m.rush, 0.0007, 0.0012, Vector3(-35, 90, 0), 32)

	# --- Lid furniture: wooden handle, thermometer, chimney ----------------------
	for i: int in 2:
		Kit.cyl(body, "HandlePost%d" % i, 0.0045, 0.04, Vector3(0.056, GY + 0.072, -0.13 - 0.14 * float(i)), m.steel, "y", 8)
	Kit.cyl(body, "LidHandle", 0.011, 0.18, Vector3(0.056, GY + 0.093, -0.20), m.wood, "z", 12)
	var thermo: Node3D = Kit.pivot(body, "Thermo", Vector3(-0.05, GY + GR - 0.012, -0.075))
	thermo.rotation_degrees = Vector3(-55, -35, 0)
	Kit.cyl(thermo, "ThermoBody", 0.022, 0.012, Vector3(0, 0, -0.003), m.steel, "z", 20)
	Kit.cyl(thermo, "ThermoFace", 0.019, 0.002, Vector3(0, 0, 0.0035), m.limestone, "z", 20)
	Kit.box(thermo, "ThermoHot", Vector3(0.012, 0.003, 0.001), Vector3(0.009, 0.009, 0.005), Kit.mat(Kit.COL_INK_RED, 0.0, 0.6), Vector3(0, 0, -45))
	var thermo_needle: Node3D = Kit.pivot(thermo, "ThermoNeedle", Vector3(0, 0, 0.005))
	Kit.box(thermo_needle, "ThermoNeedleBar", Vector3(0.002, 0.016, 0.001), Vector3(0, 0.007, 0), m.black)
	Kit.cyl(body, "Chimney", 0.014, 0.075, Vector3(0.062, GY + 0.05, -0.035), enamel, "y", 14)
	Kit.cyl(body, "ChimneyCap", 0.022, 0.006, Vector3(0.062, GY + 0.09, -0.035), m.gunmetal, "y", 14)

	# --- Nozzle + pilot flame -----------------------------------------------------
	Kit.cyl(body, "Reducer", 0.04, 0.05, Vector3(0, GY, -0.433), m.gunmetal, "z", 20, 0.018)
	Kit.cyl(body, "NozzlePipe", 0.014, 0.13, Vector3(0, GY, -0.52), m.steel, "z", 14)
	Kit.torus(body, "NozzleRarityRing", 0.0145, 0.022, Vector3(0, GY, -0.50), rar, "z", 16)
	Kit.cyl(body, "NozzleTip", 0.017, 0.035, Vector3(0, GY, -0.60), m.brass, "z", 16, 0.021)
	Kit.cyl(body, "NozzleBore", 0.013, 0.002, Vector3(0, GY, -0.6185), m.black, "z", 12)
	Kit.cyl(body, "PilotTube", 0.0035, 0.15, Vector3(0, GY - 0.022, -0.53), m.copper, "z", 6)
	var pilot: Node3D = Kit.pivot(body, "Pilot", Vector3(0, GY - 0.022, -0.61))
	var pilot_outer: StandardMaterial3D = Kit.emissive(Color(1.0, 0.55, 0.12), 3.0, 0.8)
	var pilot_inner: StandardMaterial3D = Kit.emissive(Color(0.35, 0.55, 1.0), 3.5, 0.8)
	pilot_outer.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pilot_outer.albedo_color.a = 0.85
	Kit.sphere(pilot, "PilotOuter", 0.009, Vector3(0, 0.004, -0.004), pilot_outer, Vector3(0.8, 1.5, 0.8))
	Kit.sphere(pilot, "PilotInner", 0.0055, Vector3(0, 0.0, -0.002), pilot_inner, Vector3(0.8, 1.2, 0.8))

	# --- Spatula bayonet ------------------------------------------------------------
	Kit.box(body, "SpatulaClamp", Vector3(0.03, 0.012, 0.016), Vector3(0, GY - 0.035, -0.47), m.gunmetal)
	Kit.cyl(body, "SpatulaShaft", 0.004, 0.07, Vector3(0, GY - 0.045, -0.50), m.steel, "z", 6)
	Kit.bevel_box(body, "SpatulaBlade", Vector3(0.05, 0.003, 0.065), Vector3(0, GY - 0.05, -0.565), m.steel, 0.001)
	for i: int in 3:
		Kit.box(body, "SpatulaSlot%d" % i, Vector3(0.004, 0.0035, 0.04), Vector3(-0.012 + 0.012 * float(i), GY - 0.05, -0.565), m.black)

	# --- Propane tank (fuel; gauge follows s.energy) -------------------------------
	var tank_mat: StandardMaterial3D = Kit.mat(Kit.COL_LIMESTONE, 0.15, 0.4)
	Kit.capsule(body, "PropaneTank", 0.045, 0.21, Vector3(0, -0.032, -0.235), tank_mat, Vector3(90, 0, 0))
	Kit.cyl(body, "TankBand", 0.0465, 0.03, Vector3(0, -0.032, -0.235), m.rush, "z", 20)
	Kit.cyl(body, "TankStrapF", 0.047, 0.008, Vector3(0, -0.032, -0.30), m.black, "z", 20)
	Kit.cyl(body, "TankStrapR", 0.047, 0.008, Vector3(0, -0.032, -0.17), m.black, "z", 20)
	Kit.cyl(body, "TankValve", 0.011, 0.03, Vector3(0, -0.032, -0.118), m.brass, "z", 10)
	Kit.torus(body, "ValveWheel", 0.014, 0.019, Vector3(0, -0.032, -0.104), Kit.mat(Kit.COL_INK_RED, 0.3, 0.5), "z", 14)
	var fuel: Node3D = Kit.pivot(body, "FuelGauge", Vector3(-0.047, -0.01, -0.235))
	fuel.rotation_degrees = Vector3(-20, -90, 0)
	Kit.cyl(fuel, "FuelBody", 0.019, 0.01, Vector3(0, 0, -0.002), m.brass, "z", 18)
	Kit.cyl(fuel, "FuelFace", 0.016, 0.002, Vector3(0, 0, 0.0035), m.limestone, "z", 18)
	Kit.box(fuel, "FuelEmpty", Vector3(0.008, 0.003, 0.001), Vector3(-0.007, 0.007, 0.005), Kit.mat(Kit.COL_INK_RED, 0.0, 0.6), Vector3(0, 0, 45))
	var fuel_needle: Node3D = Kit.pivot(fuel, "FuelNeedle", Vector3(0, 0, 0.005))
	Kit.box(fuel_needle, "FuelNeedleBar", Vector3(0.002, 0.014, 0.001), Vector3(0, 0.006, 0), m.black)
	Kit.cyl(body, "FuelHose", 0.004, 0.32, Vector3(0.03, 0.03, -0.27), m.rubber, "z", 6)

	# --- Grips + stock + sights -----------------------------------------------------
	Kit.bevel_box(body, "Grip", Vector3(0.035, 0.115, 0.048), Vector3(0, -0.04, 0.035), m.wood, 0.01, Vector3(-16, 0, 0))
	Kit.bevel_box(body, "GripMount", Vector3(0.05, 0.03, 0.07), Vector3(0, 0.015, 0.03), m.gunmetal, 0.006)
	Kit.box(body, "Trigger", Vector3(0.006, 0.026, 0.008), Vector3(0, -0.004, 0.0), m.gold, Vector3(-12, 0, 0))
	Kit.bevel_box(body, "TriggerGuard", Vector3(0.012, 0.008, 0.055), Vector3(0, -0.018, -0.008), m.gunmetal, 0.003)
	Kit.bevel_box(body, "Stock", Vector3(0.045, 0.05, 0.12), Vector3(0, GY - 0.03, 0.07), m.wood, 0.01)
	Kit.bevel_box(body, "ButtPad", Vector3(0.06, 0.11, 0.035), Vector3(0, GY - 0.045, 0.14), m.rubber, 0.01)
	Kit.cyl(body, "Foregrip", 0.017, 0.10, Vector3(0, GY - GR - 0.04, -0.36), m.wood, "y", 12)
	Kit.cyl(body, "ForegripCap", 0.02, 0.01, Vector3(0, GY - GR - 0.092, -0.36), m.rush, "y", 12)
	Kit.box(body, "RearSight", Vector3(0.026, 0.016, 0.006), Vector3(0, SIGHT_Y - 0.008, -0.06), m.black)
	Kit.box(body, "RearSightNotch", Vector3(0.007, 0.009, 0.007), Vector3(0, SIGHT_Y - 0.001, -0.06), enamel)
	Kit.box(body, "RearSightPost", Vector3(0.008, SIGHT_Y - GY - GR, 0.008), Vector3(0, (SIGHT_Y + GY + GR) * 0.5 - 0.008, -0.06), m.gunmetal)
	Kit.box(body, "FrontPost", Vector3(0.005, SIGHT_Y - GY - GR, 0.005), Vector3(0, (SIGHT_Y + GY + GR) * 0.5 - 0.003, -0.385), m.black)
	Kit.sphere(body, "FrontBead", 0.004, Vector3(0, SIGHT_Y - 0.003, -0.385), Kit.emissive(Color(1.0, 0.5, 0.1), 1.8, 0.7))

	# --- Gloved hands: right hand on the grip, mirrored left hand on the foregrip (Kit.glove) ---
	var sleeve_mat: StandardMaterial3D = _paint(Color(0.27, 0.26, 0.25), 0.0, 0.8)
	_hand(body, "Glove", Vector3(0, -0.04, 0.035), Vector3(0, 0.961, -0.276), Vector3(0.12, -0.42, 0.40), 0.021, false, sleeve_mat, m.rush)
	_hand(body, "GloveL", Vector3(0, GY - GR - 0.04, -0.36), Vector3.UP, Vector3(-0.45, -0.40, 0.15), 0.017, true, sleeve_mat, m.rush)

	Kit.marker(root, "Muzzle", Vector3(0, GY, -0.62))
	Kit.marker(root, "Optic", Vector3(0, SIGHT_Y, -0.06))

	root.set_meta(&"vm", {
		"t": 0.0, "heat_s": 0.0, "body": body, "pilot": pilot, "coal_mat": coal_mat,
		"pilot_outer": pilot_outer, "thermo_needle": thermo_needle, "fuel_needle": fuel_needle,
	})
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.27, -0.30, -0.54),
		"ads": Vector3(0.0, -SIGHT_Y, -0.40),
		"ads_fov": -6.0,
		"sprint_rot": Vector3(-14.0, 38.0, 12.0),
	}


static func animate(model: Node3D, s: Dictionary, delta: float) -> void:
	if model == null or not model.has_meta(&"vm"):
		return
	var p: Dictionary = model.get_meta(&"vm")
	var t: float = float(p["t"]) + delta
	p["t"] = t
	var firing: bool = bool(s.get("firing", false))
	var heat_in: float = maxf(clampf(float(s.get("heat", 0.0)), 0.0, 1.0), 1.0 if firing else 0.0)
	var heat_s: float = float(p["heat_s"])
	heat_s = lerpf(heat_s, heat_in, 1.0 - exp(-(4.0 if heat_in > heat_s else 0.8) * delta))
	p["heat_s"] = heat_s

	# Pilot flame: always flickering, roars bigger while the stream is on.
	var flick: float = 0.85 + 0.12 * sin(t * 31.0) * sin(t * 17.3 + 0.4) + 0.05 * sin(t * 73.0)
	var pilot: Node3D = p["pilot"]
	var grow: float = 1.0 + (0.7 if firing else 0.0)
	pilot.scale = Vector3(flick * grow, (flick + 0.1 * sin(t * 23.0)) * grow, flick * grow)
	var po: StandardMaterial3D = p["pilot_outer"]
	po.emission_energy_multiplier = 2.5 + flick * 1.5 + (3.0 if firing else 0.0)

	# Coals glow with heat; thermometer follows.
	var coal: StandardMaterial3D = p["coal_mat"]
	coal.emission_energy_multiplier = 1.8 + heat_s * 4.0 + 0.25 * sin(t * 5.0) * sin(t * 3.1)
	var tn: Node3D = p["thermo_needle"]
	tn.rotation.z = deg_to_rad(lerpf(120.0, -110.0, heat_s)) + sin(t * 40.0) * 0.03 * heat_s

	# Propane gauge follows fuel (s.energy 0..1).
	var energy: float = clampf(float(s.get("energy", 1.0)), 0.0, 1.0)
	var fnd: Node3D = p["fuel_needle"]
	fnd.rotation.z = deg_to_rad(lerpf(110.0, -110.0, energy))

	# Body: a low rumble while firing.
	var rumble: float = (0.0016 if firing else 0.0) + heat_s * 0.0004
	var body: Node3D = p["body"]
	body.position = Vector3(sin(t * 71.0) * rumble, sin(t * 89.0 + 0.9) * rumble, (0.006 if firing else 0.0))

## Charcoal-enamel style material with a soft rim so silhouettes read against dark ground.
static func _paint(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var mt: StandardMaterial3D = Kit.mat(c, metal, rough)
	mt.rim_enabled = true
	mt.rim = 0.35
	mt.rim_tint = 0.4
	return mt


## Gloved hand (Kit.glove) aimed so its forearm runs from the grip to `exit` (a point off the bottom screen edge),
## with the glove's short stock sleeve replaced by a long jacket sleeve + gold cuff stripe (no visible cut end).
static func _hand(body: Node3D, hand_name: String, pos: Vector3, axis: Vector3, exit: Vector3, r: float, left: bool, sleeve_mat: Material, stripe_mat: Material) -> Node3D:
	var g: Node3D = Kit.glove(body, pos, Vector3.ZERO, r, 1.0)
	g.name = hand_name
	var y: Vector3 = axis.normalized()
	var arm: Vector3 = exit - pos
	var z: Vector3 = (arm - y * arm.dot(y)).normalized()
	var x: Vector3 = y.cross(z)
	g.basis = Basis(-x if left else x, y, z)
	for n: String in ["Sleeve", "SleeveStripe"]:
		var s: Node = g.get_node_or_null(NodePath(n))
		if s != null:
			g.remove_child(s)
			s.free()
	var bx: float = r + 0.018
	var cuff: Vector3 = g.transform * (g.get_meta(&"cuff_local") as Vector3)  # H3: tracks Kit.GLOVE_SCALE
	exit = Kit.forearm_exit(cuff, exit - pos)   # H3 arm fix: short sleeve clipped by the bottom edge, no pipe
	Kit.capsule_between(body, hand_name + "Sleeve", cuff, exit, 0.036, sleeve_mat)
	var d: Vector3 = (exit - cuff).normalized()
	var stripe: MeshInstance3D = Kit.cyl(body, hand_name + "SleeveStripe", 0.0375, 0.018, cuff + d * 0.05, stripe_mat, "y", 16)
	stripe.basis = Basis(Quaternion(Vector3.UP, d))
	var fingers: Node3D = g.get_node_or_null(^"Fingers") as Node3D
	if fingers != null:
		Kit.merge_meshes(fingers, "FingersMerged")
	Kit.merge_meshes(g, "GloveMerged")
	return g
