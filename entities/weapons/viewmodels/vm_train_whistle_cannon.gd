extends RefCounted
## Viewmodel #7: Train-Whistle Sonic Cannon. The Boilermaker Special turned into a shoulder cannon: a black boiler
## with old-gold bands, a brass locomotive horn bell at the muzzle, a steam whistle dome, a headlamp, a little
## cowcatcher, a PSI gauge whose needle follows the charge, and 3 charge lamps.
## Contract §8: static build/pose/animate, root faces -Z, origin at the grip, child Marker3D "Muzzle" (+ "Optic").

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")

const BY := 0.10        # boiler axis height above the grip
const BR := 0.072       # boiler radius
const SIGHT_Y := 0.262  # iron-sight line height
const SONIC_COL := Color(1.0, 0.80, 0.35)


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "TrainWhistleCannon"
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
	var livery: StandardMaterial3D = Kit.emissive(Kit.COL_RUSH_GOLD, 0.55, 0.9)
	var fire_mat: StandardMaterial3D = Kit.emissive(Kit.COL_THERMITE, 1.2, 0.6)

	# --- Boiler + smokebox + firebox ------------------------------------------
	Kit.cyl(body, "Boiler", BR, 0.46, Vector3(0, BY, -0.25), enamel, "z", 28)
	Kit.cyl(body, "Smokebox", BR + 0.008, 0.07, Vector3(0, BY, -0.49), m.gunmetal, "z", 28)
	Kit.cyl(body, "SmokeboxDoor", BR - 0.004, 0.012, Vector3(0, BY, -0.53), m.black, "z", 28)
	for i: int in 4:
		Kit.torus(body, "Band%d" % i, BR - 0.002, BR + 0.009, Vector3(0, BY, -0.06 - 0.125 * float(i)), m.gold, "z", 28)
	Kit.bevel_box(body, "Firebox", Vector3(0.12, 0.125, 0.11), Vector3(0, BY - 0.03, 0.03), enamel, 0.014)
	Kit.bevel_box(body, "FireboxTrim", Vector3(0.124, 0.012, 0.114), Vector3(0, BY + 0.03, 0.03), m.gold, 0.004)
	Kit.bevel_box(body, "FireDoor", Vector3(0.06, 0.045, 0.01), Vector3(0, BY - 0.035, 0.088), m.gunmetal, 0.004)
	Kit.box(body, "FireGlow", Vector3(0.04, 0.008, 0.002), Vector3(0, BY - 0.035, 0.0935), fire_mat)
	Kit.rarity_strip(body, tier, Vector3(0.126, 0.006, 0.006), Vector3(0, BY + 0.03, 0.088))
	# Shoulder stock (rubber pad on a gunmetal yoke)
	Kit.bevel_box(body, "StockYoke", Vector3(0.045, 0.045, 0.10), Vector3(0, BY - 0.055, 0.13), m.obsidian, 0.008)
	Kit.bevel_box(body, "ButtPad", Vector3(0.07, 0.12, 0.04), Vector3(0, BY - 0.065, 0.195), m.rubber, 0.012)

	# --- Livery: name plate + rarity accents ----------------------------------
	Kit.label(body, "LiveryText", "BOILERMAKER SPECIAL", Vector3(-(BR + 0.006), BY + 0.012, -0.275), livery, 0.00085, 0.0015, Vector3(0, -90, 0), 32)
	Kit.rarity_strip(body, tier, Vector3(0.006, 0.010, 0.34), Vector3(-(BR + 0.001), BY - 0.03, -0.25))
	Kit.rarity_strip(body, tier, Vector3(0.006, 0.010, 0.34), Vector3(BR + 0.001, BY - 0.03, -0.25))
	Kit.label(body, "LiveryTextR", "BOILERMAKER SPECIAL", Vector3(BR + 0.006, BY + 0.012, -0.275), livery, 0.00085, 0.0015, Vector3(0, 90, 0), 32)
	Kit.label(body, "NumberPlate", "1869", Vector3(-0.0615, BY - 0.03, 0.03), livery, 0.0009, 0.0015, Vector3(0, -90, 0), 32)

	# --- Horn bell (muzzle) -----------------------------------------------------
	var bell: Node3D = Kit.pivot(body, "Bell", Vector3(0, BY, -0.53))
	# Flared horn: three stacked cones approximate an exponential bell.
	Kit.cyl(bell, "HornNeck", 0.042, 0.09, Vector3(0, 0, -0.045), m.brass, "z", 24, 0.05)
	Kit.torus(bell, "RarityRing", 0.046, 0.056, Vector3(0, 0, -0.02), rar, "z", 24)
	Kit.cyl(bell, "HornMid", 0.05, 0.08, Vector3(0, 0, -0.13), m.brass, "z", 32, 0.075)
	Kit.cyl(bell, "HornFlare", 0.075, 0.042, Vector3(0, 0, -0.191), m.brass, "z", 32, 0.13)
	Kit.torus(bell, "BellRim", 0.124, 0.142, Vector3(0, 0, -0.212), m.gold, "z", 32)
	Kit.cyl(bell, "BellThroat", 0.118, 0.004, Vector3(0, 0, -0.213), m.black, "z", 32)
	var sonic_mat: StandardMaterial3D = Kit.emissive(SONIC_COL, 0.3, 0.4)
	var core: MeshInstance3D = Kit.cyl(bell, "SonicCore", 0.05, 0.004, Vector3(0, 0, -0.216), sonic_mat, "z", 24)
	Kit.torus(bell, "SonicRing", 0.07, 0.078, Vector3(0, 0, -0.216), sonic_mat, "z", 24)

	# --- Cowcatcher, headlamp, steam dome + whistle ----------------------------
	var cow: MeshInstance3D = Kit.prism(body, "Cowcatcher", Vector3(0.10, 0.06, 0.13), Vector3(0, BY - BR - 0.022, -0.52), m.rush, Vector3(0, 90, 0))
	(cow.mesh as PrismMesh).left_to_right = 0.0
	for i: int in 3:
		Kit.box(body, "CowSlat%d" % i, Vector3(0.006, 0.006, 0.105), Vector3(-0.045 + 0.045 * float(i), BY - BR - 0.025, -0.535), m.black, Vector3(-30, 0, 0))
	Kit.cyl(body, "Headlamp", 0.022, 0.05, Vector3(0, BY + BR + 0.018, -0.44), m.gunmetal, "z", 20)
	var lamp_lens: StandardMaterial3D = Kit.emissive(Color(1.0, 0.92, 0.70), 2.2, 0.6)
	Kit.cyl(body, "HeadlampLens", 0.017, 0.004, Vector3(0, BY + BR + 0.018, -0.466), lamp_lens, "z", 20)
	# Steam dome + whistle sit right of the sight line so ADS stays clear.
	var wx: float = 0.042
	Kit.cyl(body, "SteamDome", 0.024, 0.045, Vector3(wx, BY + BR - 0.002, -0.28), m.gold, "y", 20)
	Kit.sphere(body, "SteamDomeCap", 0.024, Vector3(wx, BY + BR + 0.02, -0.28), m.gold, Vector3(1, 0.5, 1))
	Kit.cyl(body, "Whistle", 0.010, 0.05, Vector3(wx, BY + BR + 0.045, -0.28), m.brass, "y", 16)
	Kit.cyl(body, "WhistleBell", 0.015, 0.02, Vector3(wx, BY + BR + 0.075, -0.28), m.brass, "y", 16, 0.008)
	Kit.box(body, "WhistleLever", Vector3(0.004, 0.004, 0.05), Vector3(wx, BY + BR + 0.055, -0.255), m.steel)
	Kit.cyl(body, "PullCord", 0.0025, 0.06, Vector3(wx, BY + BR + 0.025, -0.23), m.orange, "y", 6)

	# --- PSI gauge on the left flank (needle follows charge) + 3 charge lamps --
	var gauge: Node3D = Kit.pivot(body, "Gauge", Vector3(-BR - 0.012, BY + 0.03, -0.068))
	gauge.rotation_degrees = Vector3(-30, -70, 0)
	Kit.cyl(body, "GaugeStem", 0.006, 0.02, Vector3(-BR - 0.002, BY + 0.025, -0.068), m.brass, "x", 8)
	Kit.cyl(gauge, "GaugeBody", 0.034, 0.016, Vector3(0, 0, -0.004), m.brass, "z", 24)
	Kit.torus(gauge, "GaugeRim", 0.029, 0.037, Vector3(0, 0, 0.004), m.gold, "z", 24)
	Kit.cyl(gauge, "GaugeFace", 0.030, 0.002, Vector3(0, 0, 0.0045), m.limestone, "z", 24)
	Kit.box(gauge, "RedZone", Vector3(0.016, 0.004, 0.001), Vector3(0.014, 0.016, 0.006), Kit.mat(Kit.COL_INK_RED, 0.0, 0.6), Vector3(0, 0, -40))
	var needle: Node3D = Kit.pivot(gauge, "Needle", Vector3(0, 0, 0.0065))
	Kit.box(needle, "NeedleBar", Vector3(0.003, 0.025, 0.0015), Vector3(0, 0.011, 0), Kit.mat(Kit.COL_INK_RED, 0.1, 0.5))
	Kit.cyl(needle, "NeedleHub", 0.004, 0.003, Vector3.ZERO, m.black, "z", 8)
	var lamp_on: StandardMaterial3D = Kit.emissive(Color(1.0, 0.55, 0.10), 3.2, 0.6)
	var lamp_off: StandardMaterial3D = Kit.mat(Color(0.18, 0.10, 0.04), 0.3, 0.35)
	var lamps: Array[MeshInstance3D] = []
	for i: int in 3:
		var z: float = -0.075 - 0.045 * float(i)
		Kit.cyl(body, "LampBase%d" % i, 0.012, 0.012, Vector3(-0.036, BY + BR - 0.006, z), m.gold, "y", 12)
		lamps.append(Kit.sphere(body, "ChargeLamp%d" % i, 0.0105, Vector3(-0.036, BY + BR + 0.004, z), lamp_on))

	# --- Iron sights -----------------------------------------------------------
	Kit.box(body, "RearSightPost", Vector3(0.008, SIGHT_Y - BY - 0.07, 0.008), Vector3(0, (SIGHT_Y + BY + 0.07) * 0.5 - 0.012, -0.015), m.gunmetal)
	Kit.torus(body, "RearSightRing", 0.011, 0.0155, Vector3(0, SIGHT_Y, -0.015), m.gold, "z", 20)
	Kit.box(body, "FrontSightPost", Vector3(0.004, 0.03, 0.004), Vector3(0, SIGHT_Y - 0.014, -0.735), m.gunmetal)
	Kit.sphere(body, "FrontBead", 0.0035, Vector3(0, SIGHT_Y + 0.002, -0.735), Kit.emissive(Kit.COL_RUSH_GOLD, 1.5, 0.7))

	# --- Grips -----------------------------------------------------------------
	Kit.bevel_box(body, "Grip", Vector3(0.036, 0.12, 0.05), Vector3(0, -0.045, 0.012), m.rubber, 0.01, Vector3(-16, 0, 0))
	Kit.bevel_box(body, "GripCap", Vector3(0.04, 0.012, 0.054), Vector3(0, -0.103, 0.03), m.gold, 0.004, Vector3(-16, 0, 0))
	Kit.bevel_box(body, "TriggerGuard", Vector3(0.012, 0.008, 0.07), Vector3(0, -0.012, -0.045), m.gunmetal, 0.003)
	Kit.box(body, "Trigger", Vector3(0.006, 0.03, 0.008), Vector3(0, 0.003, -0.035), m.gold, Vector3(-12, 0, 0))
	Kit.cyl(body, "ForegripCollar", BR + 0.004, 0.03, Vector3(0, BY, -0.37), m.gunmetal, "z", 24)
	Kit.cyl(body, "Foregrip", 0.019, 0.11, Vector3(0, BY - BR - 0.06, -0.37), m.wood, "y", 14)
	Kit.cyl(body, "ForegripCap", 0.022, 0.012, Vector3(0, BY - BR - 0.118, -0.37), m.gold, "y", 14)

	# --- Markers ---------------------------------------------------------------
	# --- Gloved hands: right hand on the grip, mirrored left hand on the foregrip (Kit.glove) ---
	var sleeve_mat: StandardMaterial3D = _paint(Color(0.27, 0.26, 0.25), 0.0, 0.8)
	_hand(body, "Glove", Vector3(0, -0.045, 0.012), Vector3(0, 0.961, -0.276), Vector3(0.12, -0.42, 0.40), 0.022, false, sleeve_mat, m.rush)
	_hand(body, "GloveL", Vector3(0, BY - BR - 0.06, -0.37), Vector3.UP, Vector3(-0.45, -0.40, 0.15), 0.019, true, sleeve_mat, m.rush)

	Kit.marker(root, "Muzzle", Vector3(0, BY, -0.75))
	Kit.marker(root, "Optic", Vector3(0, SIGHT_Y, -0.015))

	root.set_meta(&"vm", {
		"t": 0.0, "body": body, "bell": bell, "needle": needle, "core": core,
		"sonic_mat": sonic_mat, "fire_mat": fire_mat, "lamps": lamps, "lamp_on": lamp_on, "lamp_off": lamp_off,
	})
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.28, -0.31, -0.60),
		"ads": Vector3(0.0, -SIGHT_Y, -0.34),
		"ads_fov": -8.0,
		"sprint_rot": Vector3(-14.0, 38.0, 12.0),
	}


static func animate(model: Node3D, s: Dictionary, delta: float) -> void:
	if model == null or not model.has_meta(&"vm"):
		return
	var p: Dictionary = model.get_meta(&"vm")
	var t: float = float(p["t"]) + delta
	p["t"] = t
	var charge: float = clampf(float(s.get("charge", 0.0)), 0.0, 1.0)
	var fire_t: float = clampf(float(s.get("fire_t", 1.0)), 0.0, 1.0)
	var kick: float = clampf(1.0 - fire_t / 0.4, 0.0, 1.0)
	kick = kick * kick

	# Charging: the whole boiler rattles harder as pressure builds; the shot kicks it back into the shoulder.
	var vib: float = charge * charge * 0.0032
	var body: Node3D = p["body"]
	body.position = Vector3(sin(t * 97.0) * vib, sin(t * 131.0 + 1.3) * vib, kick * 0.07)
	body.rotation = Vector3(kick * 0.09, 0.0, sin(t * 83.0) * vib * 2.0)

	# Horn bell flares on the blast.
	var bell: Node3D = p["bell"]
	var flare: float = 1.0 + kick * 0.18 + charge * 0.03
	bell.scale = Vector3(flare, flare, 1.0 - kick * 0.08)

	# Sonic core glow ramps with charge and flashes on fire.
	var sm: StandardMaterial3D = p["sonic_mat"]
	sm.emission_energy_multiplier = 0.3 + charge * 4.5 + kick * 8.0
	var fm: StandardMaterial3D = p["fire_mat"]
	fm.emission_energy_multiplier = 0.8 + charge * 5.0 + kick * 6.0
	var core: Node3D = p["core"]
	var cs: float = 0.6 + charge * 1.2 + kick * 0.6
	core.scale = Vector3(cs, 1.0, cs)

	# PSI needle: 130 deg (empty) -> -130 deg (full), with a nervous flutter near the red zone.
	var needle: Node3D = p["needle"]
	var flutter: float = sin(t * 47.0) * 0.06 * charge * charge
	needle.rotation.z = deg_to_rad(lerpf(130.0, -130.0, charge)) + flutter

	# Charge lamps follow s.charges (count). Default to all lit if the rig doesn't send it.
	var charges: float = float(s.get("charges", 3.0))
	var lamps: Array = p["lamps"]
	var on_mat: Material = p["lamp_on"]
	var off_mat: Material = p["lamp_off"]
	for i: int in lamps.size():
		var lamp: MeshInstance3D = lamps[i]
		var lit: bool = charges >= float(i) + 0.999
		var want: Material = on_mat if lit else off_mat
		if lamp.material_override != want:
			lamp.material_override = want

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
