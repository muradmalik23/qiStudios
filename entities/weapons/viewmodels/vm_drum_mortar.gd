extends RefCounted
## Viewmodel #10: World's Largest Drum Mortar. Purdue's Big Bass Drum shrunk into a shoulder launcher: black shell,
## old-gold hoops and tension rods, "WORLD'S LARGEST" on the flank, a launcher tube through the front head, mallets
## for grips (felt heads and all), and a side rack of mini drum shells whose count follows the magazine.
## Contract §8: static build/pose/animate, root faces -Z, origin at the grip, child Marker3D "Muzzle" (+ "Optic").

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")

const DY := 0.13       # drum axis height
const DR := 0.115      # drum shell radius
const DZ := -0.24      # drum centre (z)
const DL := 0.40       # drum length
const SIGHT_Y := 0.39
const SIGHT_X := -0.08  # sight sits on a left-offset bracket so the big drum head clears ADS
const RACK := 4


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "DrumMortar"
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
	var shell_mat: StandardMaterial3D = _paint(Color(0.165, 0.165, 0.19), 0.4, 0.35)
	var skin_mat: StandardMaterial3D = Kit.mat(Color(0.93, 0.91, 0.84), 0.0, 0.75)
	var livery: StandardMaterial3D = Kit.emissive(Kit.COL_RUSH_GOLD, 0.6, 0.9)

	# --- The drum (squash-able pivot) ------------------------------------------------
	var drum: Node3D = Kit.pivot(body, "Drum", Vector3(0, DY, DZ))
	Kit.cyl(drum, "Shell", DR, DL, Vector3.ZERO, shell_mat, "z", 32)
	for e: float in [-1.0, 1.0]:
		Kit.torus(drum, "Hoop", DR - 0.004, DR + 0.016, Vector3(0, 0, e * DL * 0.5), m.rush, "z", 32)
	# Tension rods + lugs (two of them carry the rarity glow).
	for i: int in 8:
		var a: float = TAU * (float(i) + 0.5) / 8.0
		var off := Vector3(cos(a), sin(a), 0.0) * (DR + 0.008)
		var rod_mat: Material = rar if (i == 2 or i == 5) else m.gold
		Kit.cyl(drum, "Rod%d" % i, 0.0038, DL - 0.02, off, rod_mat, "z", 6)
		Kit.bevel_box(drum, "Lug%d" % i, Vector3(0.013, 0.013, 0.05), off * 1.01, m.steel, 0.003)
	# Heads: the rear one faces the player with a block P.
	Kit.cyl(drum, "RearHead", DR - 0.003, 0.006, Vector3(0, 0, DL * 0.5 - 0.004), skin_mat, "z", 32)
	Kit.torus(drum, "RearHeadRing", DR * 0.62, DR * 0.70, Vector3(0, 0, DL * 0.5 - 0.0005), shell_mat, "z", 32)
	Kit.label(drum, "RearP", "P", Vector3(0, -0.004, DL * 0.5 + 0.0005), livery, 0.0042, 0.003, Vector3.ZERO, 32)
	Kit.cyl(drum, "FrontHead", DR - 0.003, 0.006, Vector3(0, 0, -DL * 0.5 + 0.004), skin_mat, "z", 32)
	# Flank text.
	Kit.label(drum, "Livery", "WORLD'S LARGEST", Vector3(-(DR + 0.004), 0.045, 0.0), livery, 0.00105, 0.0015, Vector3(0, -90, 0), 32)
	Kit.label(drum, "Livery2", "DRUM", Vector3(-(DR + 0.004), -0.05, 0.0), livery, 0.00105, 0.0015, Vector3(0, -90, 0), 32)
	Kit.label(drum, "LiveryR", "WORLD'S LARGEST", Vector3(DR + 0.004, 0.045, 0.0), livery, 0.00105, 0.0015, Vector3(0, 90, 0), 32)
	Kit.label(drum, "LiveryR2", "DRUM", Vector3(DR + 0.004, -0.05, 0.0), livery, 0.00105, 0.0015, Vector3(0, 90, 0), 32)

	# --- Launcher tube through the front head ----------------------------------------
	Kit.cyl(body, "Tube", 0.058, 0.13, Vector3(0, DY, DZ - DL * 0.5 - 0.045), m.gunmetal, "z", 24)
	Kit.torus(body, "TubeRarity", 0.056, 0.066, Vector3(0, DY, DZ - DL * 0.5 - 0.02), rar, "z", 24)
	Kit.torus(body, "TubeLip", 0.05, 0.064, Vector3(0, DY, DZ - DL * 0.5 - 0.11), m.rush, "z", 24)
	Kit.cyl(body, "Bore", 0.051, 0.004, Vector3(0, DY, DZ - DL * 0.5 - 0.108), m.black, "z", 24)

	# --- Mini drum-shell rack (count follows mag) --------------------------------------
	Kit.bevel_box(body, "RackRail", Vector3(0.012, 0.012, 0.30), Vector3(-DR - 0.02, DY - 0.075, DZ), m.gunmetal, 0.003)
	Kit.bevel_box(body, "RackStrut", Vector3(0.03, 0.01, 0.012), Vector3(-DR + 0.0, DY - 0.075, DZ), m.gunmetal, 0.003)
	var shells: Array[Node3D] = []
	var shell_skin: StandardMaterial3D = Kit.mat(Color(0.95, 0.93, 0.86), 0.0, 0.7)
	for i: int in RACK:
		var sp: Node3D = Kit.pivot(body, "RackShell%d" % i, Vector3(-DR - 0.04, DY - 0.075, DZ + 0.105 - 0.07 * float(i)))
		Kit.cyl(sp, "MiniShell", 0.024, 0.032, Vector3.ZERO, m.rush, "x", 16)
		Kit.cyl(sp, "MiniSkin", 0.021, 0.034, Vector3.ZERO, shell_skin, "x", 16)
		Kit.box(sp, "MiniFuse", Vector3(0.004, 0.012, 0.004), Vector3(0, 0.03, 0), Kit.mat(Kit.COL_INK_RED, 0.0, 0.6))
		shells.append(sp)

	# --- Sights (leaf ladder sight + front post) ----------------------------------------
	Kit.bevel_box(body, "RearSightRiser", Vector3(0.012, SIGHT_Y - 0.03 - DY - 0.08, 0.016), Vector3(SIGHT_X, (SIGHT_Y - 0.03 + DY + 0.08) * 0.5, -0.07), m.gunmetal, 0.003)
	Kit.box(body, "RearLeafL", Vector3(0.004, 0.036, 0.004), Vector3(SIGHT_X - 0.011, SIGHT_Y - 0.012, -0.07), m.black)
	Kit.box(body, "RearLeafR", Vector3(0.004, 0.036, 0.004), Vector3(SIGHT_X + 0.011, SIGHT_Y - 0.012, -0.07), m.black)
	Kit.box(body, "RearLeafBar", Vector3(0.026, 0.003, 0.004), Vector3(SIGHT_X, SIGHT_Y - 0.022, -0.07), m.gold)
	Kit.box(body, "FrontPost", Vector3(0.005, SIGHT_Y - DY - 0.084, 0.005), Vector3(SIGHT_X, (SIGHT_Y + DY + 0.08) * 0.5 - 0.002, -0.40), m.black)
	Kit.sphere(body, "FrontBead", 0.0038, Vector3(SIGHT_X, SIGHT_Y - 0.003, -0.40), Kit.emissive(Kit.COL_RUSH_GOLD, 1.6, 0.7))

	# --- Mallet grips + shoulder pad --------------------------------------------------
	var felt: StandardMaterial3D = Kit.mat(Color(0.95, 0.94, 0.90), 0.0, 1.0)
	Kit.bevel_box(body, "GripMount", Vector3(0.05, 0.035, 0.08), Vector3(0, 0.01, -0.02), m.gunmetal, 0.006)
	Kit.cyl(body, "MalletGrip", 0.016, 0.13, Vector3(0, -0.055, 0.012), m.wood, "y", 12)
	Kit.sphere(body, "MalletHead", 0.03, Vector3(0, -0.13, 0.012), felt, Vector3(1, 0.9, 1))
	Kit.box(body, "Trigger", Vector3(0.006, 0.026, 0.008), Vector3(0, -0.012, -0.03), m.gold, Vector3(-12, 0, 0))
	Kit.bevel_box(body, "TriggerGuard", Vector3(0.012, 0.008, 0.055), Vector3(0, -0.028, -0.04), m.gunmetal, 0.003)
	Kit.cyl(body, "FrontMallet", 0.014, 0.12, Vector3(0, DY - DR - 0.06, -0.37), m.wood, "y", 12)
	Kit.sphere(body, "FrontMalletHead", 0.026, Vector3(0, DY - DR - 0.125, -0.37), felt, Vector3(1, 0.9, 1))
	Kit.bevel_box(body, "ShoulderYoke", Vector3(0.04, 0.04, 0.09), Vector3(0, DY - 0.05, 0.0), m.gunmetal, 0.006)
	Kit.bevel_box(body, "ShoulderPad", Vector3(0.07, 0.12, 0.04), Vector3(0, DY - 0.06, 0.06), m.rubber, 0.012)

	# --- Gloved hands: right hand on the grip, mirrored left hand on the foregrip (Kit.glove) ---
	var sleeve_mat: StandardMaterial3D = _paint(Color(0.27, 0.26, 0.25), 0.0, 0.8)
	_hand(body, "Glove", Vector3(0, -0.055, 0.012), Vector3.UP, Vector3(0.12, -0.42, 0.40), 0.016, false, sleeve_mat, m.rush)
	_hand(body, "GloveL", Vector3(0, DY - DR - 0.06, -0.37), Vector3.UP, Vector3(-0.45, -0.40, 0.15), 0.014, true, sleeve_mat, m.rush)

	Kit.marker(root, "Muzzle", Vector3(0, DY, DZ - DL * 0.5 - 0.115))
	Kit.marker(root, "Optic", Vector3(SIGHT_X, SIGHT_Y, -0.07))

	root.set_meta(&"vm", {"t": 0.0, "body": body, "drum": drum, "shells": shells})
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.29, -0.34, -0.58),
		"ads": Vector3(-SIGHT_X, -SIGHT_Y, -0.38),
		"ads_fov": -6.0,
		"sprint_rot": Vector3(-14.0, 38.0, 12.0),
	}


static func animate(model: Node3D, s: Dictionary, delta: float) -> void:
	if model == null or not model.has_meta(&"vm"):
		return
	var p: Dictionary = model.get_meta(&"vm")
	var t: float = float(p["t"]) + delta
	p["t"] = t
	var fire_t: float = clampf(float(s.get("fire_t", 1.0)), 0.0, 1.0)
	var k: float = clampf(1.0 - fire_t / 0.45, 0.0, 1.0)
	var kick: float = k * k

	# Recoil THUMP: kick back + muzzle rise, the drum squashes along its axis and wobbles back out.
	var body: Node3D = p["body"]
	body.position = Vector3(0.0, kick * 0.01, kick * 0.09)
	body.rotation = Vector3(kick * 0.20, 0.0, 0.0)
	var drum: Node3D = p["drum"]
	var wob: float = sin((1.0 - k) * 18.0) * k * 0.05
	drum.scale = Vector3(1.0 + kick * 0.05 + wob, 1.0 + kick * 0.05 + wob, 1.0 - kick * 0.10 - wob)

	# Rack shows the magazine: mag rounds visible. While reloading, shells pop in one by one.
	var mag_size: int = maxi(1, int(s.get("mag_size", RACK)))
	var mag: float = float(s.get("mag", float(mag_size)))
	var rt: float = float(s.get("reload_t", -1.0))
	var shells: Array = p["shells"]
	var shown: int = clampi(int(roundf(mag * float(RACK) / float(mag_size))), 0, RACK)
	if rt >= 0.0 and rt < 1.0:
		shown = maxi(shown, clampi(int(floorf(rt * float(RACK + 1))), 0, RACK))
	for i: int in shells.size():
		var sp: Node3D = shells[i]
		var vis: bool = i < shown
		if sp.visible != vis:
			sp.visible = vis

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
