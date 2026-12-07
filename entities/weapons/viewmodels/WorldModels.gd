extends RefCounted
## WorldModels: static builders for thrown / deployed weapon props (third-person, world layer 1, shadows ON).
## Owner: weapons worker H3. No class_name. Use it via:
##   const WorldModels := preload("res://entities/weapons/viewmodels/WorldModels.gd")
##   var bot: Node3D = WorldModels.build_pete_bot()
## Every builder returns a fresh Node3D (no collision; callers add their own bodies/shapes).
## Real-world scale in metres. Forward = -Z, up = +Y.
## Origins:
##   ground props (orange barrel, detour sign) -> origin at the ground contact point (base centre).
##   flying / thrown props (pete bot, P, textbook, puck, drum shell, briquette) -> origin at the visual centre.
## Named children for animation (see animate_prop() which drives all of them for you):
##   pete bot: "Rotor0".."Rotor3" (spin around local Y), "Hammer" (pivot; rotate X for the swing emote),
##             "Muzzle" (Marker3D, turret tip), "Eye" (emissive visor LED), "Head" (pivot, can bob/look).
##   orange barrel: "Lamp" (emissive amber lens MeshInstance3D with an OmniLight3D child "Light"; toggle .visible to blink).
##   emp puck: "Strobe" (emissive blue dome MeshInstance3D with OmniLight3D child "Light"; toggle .visible to blink).
##   briquette: "Glow" (emissive core; scale/energy can fade as it burns out).

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")

const COL_SKIN := Color(0.96, 0.77, 0.62)
const COL_MUSTACHE := Color(0.20, 0.11, 0.06)
const COL_TRAFFIC_ORANGE := Color(1.0, 0.36, 0.02)
const COL_REFLECT_WHITE := Color(0.96, 0.96, 0.94)
const COL_AMBER := Color(1.0, 0.62, 0.05)
const COL_SIGN_ORANGE := Color(1.0, 0.48, 0.0)
const COL_BOOK_NAVY := Color(0.07, 0.12, 0.30)
const COL_PAGES := Color(0.95, 0.93, 0.86)
const COL_CALLBOX_BLUE := Color(0.10, 0.32, 0.95)
const COL_CHAR := Color(0.06, 0.055, 0.05)
const COL_EMBER := Color(1.0, 0.38, 0.06)

const KINDS: Array[StringName] = [&"pete_bot", &"orange_barrel", &"detour_sign", &"boomerang_p", &"textbook", &"emp_puck", &"drum_shell", &"briquette"]


## Dispatcher: build by kind name (see KINDS). Returns null for an unknown kind.
static func build(kind: StringName) -> Node3D:
	match kind:
		&"pete_bot":
			return build_pete_bot()
		&"orange_barrel":
			return build_orange_barrel()
		&"detour_sign":
			return build_detour_sign()
		&"boomerang_p":
			return build_boomerang_p()
		&"textbook":
			return build_textbook()
		&"emp_puck":
			return build_emp_puck()
		&"drum_shell":
			return build_drum_shell()
		&"briquette":
			return build_briquette()
	push_warning("WorldModels.build: unknown kind %s" % kind)
	return null


# ---------------------------------------------------------------------------
# Pete-Bot sidekick drone (~0.62 m rotor tip to tip, ~0.45 m tall)
# ---------------------------------------------------------------------------
static func build_pete_bot(with_lights: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "PeteBot"
	var m := Kit.std_materials()
	var skin := Kit.mat(COL_SKIN, 0.0, 0.62)
	var stache := Kit.mat(COL_MUSTACHE, 0.0, 0.85)
	var white := Kit.mat(Color(0.97, 0.97, 0.97), 0.0, 0.4)
	var hat := Kit.mat(Kit.COL_RUSH_GOLD, 0.55, 0.32)
	var blade := Kit.mat(Color(0.12, 0.12, 0.13), 0.1, 0.5)
	var led := Kit.emissive(Kit.COL_RUSH_GOLD, 2.6)

	# Chassis: chamfered gunmetal pod with a gold belly band
	Kit.bevel_box(root, "Chassis", Vector3(0.20, 0.075, 0.22), Vector3(0, 0, 0), m["gunmetal"], 0.018)
	Kit.bevel_box(root, "Belly", Vector3(0.16, 0.04, 0.17), Vector3(0, -0.05, 0), m["black"], 0.012)
	Kit.box(root, "BellyBand", Vector3(0.205, 0.014, 0.225), Vector3(0, 0.0, 0), m["gold"])
	# X-frame arms + motor pods + rotor guards
	var arm_pts := [Vector3(0.21, 0, -0.21), Vector3(-0.21, 0, -0.21), Vector3(0.21, 0, 0.21), Vector3(-0.21, 0, 0.21)]
	for i in 4:
		var p: Vector3 = arm_pts[i]
		var yaw := rad_to_deg(atan2(p.x, p.z))
		Kit.bevel_box(root, "Arm%d" % i, Vector3(0.032, 0.022, 0.27), p * 0.5 + Vector3(0, 0.005, 0), m["obsidian"], 0.006, Vector3(0, yaw, 0))
		Kit.cyl(root, "Motor%d" % i, 0.026, 0.045, p + Vector3(0, 0.02, 0), m["gunmetal"], "y")
		Kit.cyl(root, "MotorCap%d" % i, 0.016, 0.012, p + Vector3(0, 0.047, 0), m["gold"], "y")
		Kit.torus(root, "Guard%d" % i, 0.128, 0.142, p + Vector3(0, 0.05, 0), m["black"], "y", 28)
		var rotor := Kit.pivot(root, "Rotor%d" % i, p + Vector3(0, 0.056, 0))
		Kit.box(rotor, "BladeA", Vector3(0.24, 0.004, 0.026), Vector3.ZERO, blade, Vector3(0, 0, 4))
		Kit.box(rotor, "BladeB", Vector3(0.026, 0.004, 0.24), Vector3.ZERO, blade, Vector3(4, 0, 0))
		Kit.sphere(rotor, "Hub", 0.014, Vector3(0, 0.004, 0), m["gold"], Vector3(1, 0.6, 1))
	# Landing skids
	for sx: float in [-1.0, 1.0]:
		Kit.cyl(root, "Skid", 0.008, 0.22, Vector3(sx * 0.07, -0.1, 0), m["black"], "z")
		Kit.cyl(root, "Strut", 0.006, 0.05, Vector3(sx * 0.07, -0.077, -0.06), m["black"], "y")
		Kit.cyl(root, "Strut", 0.006, 0.05, Vector3(sx * 0.07, -0.077, 0.06), m["black"], "y")
	# Turret (front-bottom) + muzzle
	Kit.sphere(root, "TurretBall", 0.03, Vector3(0, -0.06, -0.08), m["gunmetal"])
	Kit.cyl(root, "TurretBarrel", 0.011, 0.11, Vector3(0, -0.062, -0.14), m["steel"], "z")
	Kit.cyl(root, "TurretTip", 0.015, 0.02, Vector3(0, -0.062, -0.195), m["gold"], "z")
	Kit.marker(root, "Muzzle", Vector3(0, -0.062, -0.21))
	Kit.box(root, "Eye", Vector3(0.06, 0.012, 0.004), Vector3(0, 0.012, -0.112), led)

	# Pete head (big friendly cartoon head riding on top of the chassis)
	var head := Kit.pivot(root, "Head", Vector3(0, 0.15, 0))
	Kit.sphere(head, "Skull", 0.115, Vector3(0, 0, 0), skin, Vector3(1.0, 1.05, 0.95))
	Kit.sphere(head, "Chin", 0.075, Vector3(0, -0.055, -0.04), skin, Vector3(1.15, 0.8, 1.0))
	Kit.sphere(head, "Nose", 0.03, Vector3(0, -0.005, -0.112), skin, Vector3(1.1, 0.9, 1.0))
	for sx: float in [-1.0, 1.0]:
		Kit.sphere(head, "Ear", 0.028, Vector3(sx * 0.112, 0.0, 0.0), skin, Vector3(0.5, 1.0, 0.8))
		Kit.sphere(head, "EyeWhite", 0.024, Vector3(sx * 0.04, 0.035, -0.098), white, Vector3(1.0, 1.15, 0.6))
		Kit.sphere(head, "Pupil", 0.011, Vector3(sx * 0.038, 0.033, -0.113), m["black"])
		Kit.bevel_box(head, "Brow", Vector3(0.05, 0.014, 0.018), Vector3(sx * 0.042, 0.072, -0.096), stache, 0.004, Vector3(0, 0, -sx * 12.0))
		# Handlebar mustache halves, curling up at the ends
		Kit.capsule(head, "Mustache", 0.016, 0.075, Vector3(sx * 0.034, -0.035, -0.113), stache, Vector3(0, 0, 90.0 + sx * 18.0))
		Kit.sphere(head, "MustacheCurl", 0.013, Vector3(sx * 0.07, -0.02, -0.103), stache)
	Kit.box(head, "Grin", Vector3(0.05, 0.008, 0.01), Vector3(0, -0.07, -0.108), m["black"])
	# Gold hard hat with brim, ridge and a block P
	Kit.sphere(head, "HatDome", 0.122, Vector3(0, 0.07, 0.0), hat, Vector3(1.0, 0.62, 1.05))
	Kit.cyl(head, "HatBrim", 0.15, 0.012, Vector3(0, 0.068, -0.012), hat, "y", 28)
	Kit.box(head, "HatRidge", Vector3(0.022, 0.03, 0.2), Vector3(0, 0.135, 0.0), hat)
	# Sits proud of the dome curve (lower half used to sink in, reading as "D").
	Kit.label(head, "HatP", "P", Vector3(0, 0.103, -0.125), m["black"], 0.0016, 0.004, Vector3(-30, 180, 0), 40)

	# Hammer (swing emote): pivot at the right side of the chassis, handle up, head on top
	var hammer := Kit.pivot(root, "Hammer", Vector3(0.13, 0.0, -0.02))
	Kit.cyl(hammer, "Handle", 0.009, 0.17, Vector3(0, 0.085, 0), m["wood"], "y")
	Kit.bevel_box(hammer, "HammerHead", Vector3(0.035, 0.04, 0.085), Vector3(0, 0.175, 0), m["steel"], 0.006)
	Kit.box(hammer, "HammerBand", Vector3(0.037, 0.042, 0.012), Vector3(0, 0.175, 0), m["gold"])
	Kit.cyl(root, "HammerMount", 0.014, 0.03, Vector3(0.115, 0, -0.02), m["gold"], "x")

	if with_lights:
		var l := OmniLight3D.new()
		l.name = "EyeLight"
		l.light_color = Kit.COL_RUSH_GOLD
		l.light_energy = 0.6
		l.omni_range = 1.2
		l.position = Vector3(0, 0.0, -0.16)
		l.shadow_enabled = false
		root.add_child(l)
	stamp_world(root)
	return root


# ---------------------------------------------------------------------------
# Orange traffic drum (~1.0 m tall incl. lamp; base at y = 0)
# ---------------------------------------------------------------------------
static func build_orange_barrel(with_lights: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "OrangeBarrel"
	var orange := Kit.mat(COL_TRAFFIC_ORANGE, 0.0, 0.5)
	var white := Kit.mat(COL_REFLECT_WHITE, 0.15, 0.3)
	white.emission_enabled = true
	white.emission = COL_REFLECT_WHITE
	white.emission_energy_multiplier = 0.12   # retroreflective sheen
	var rubber := Kit.mat(Kit.COL_RUBBER, 0.0, 0.92)
	var dark := Kit.mat(Kit.COL_GUNMETAL, 0.3, 0.5)
	# Black rubber base ring
	Kit.cyl(root, "Base", 0.37, 0.07, Vector3(0, 0.035, 0), rubber, "y", 24, 0.34)
	# Drum body: two tapered sections with a rib between bands
	Kit.cyl(root, "Body", 0.285, 0.84, Vector3(0, 0.49, 0), orange, "y", 24, 0.255)
	# Reflective bands (top-down: white, orange, white, orange, ...)
	var band_y := [0.80, 0.62, 0.44, 0.27]
	for i in band_y.size():
		var y: float = band_y[i]
		var r := lerpf(0.287, 0.257, (y - 0.07) / 0.84)
		var is_white := (i % 2) == 0
		Kit.cyl(root, "Band%d" % i, r + 0.004, 0.11, Vector3(0, y, 0), white if is_white else orange, "y", 24, r + 0.001)
		Kit.torus(root, "Rib%d" % i, r - 0.004, r + 0.012, Vector3(0, y + 0.075, 0), orange, "y", 24)
	# Top cap + handle slot
	Kit.cyl(root, "Cap", 0.24, 0.05, Vector3(0, 0.935, 0), orange, "y", 24, 0.2)
	Kit.bevel_box(root, "Handle", Vector3(0.16, 0.035, 0.05), Vector3(0, 0.975, 0), orange, 0.01)
	# Amber warning lamp on a bracket
	Kit.box(root, "LampBracket", Vector3(0.025, 0.09, 0.02), Vector3(0, 1.0, 0.0), dark)
	Kit.cyl(root, "LampHousing", 0.06, 0.035, Vector3(0, 1.06, 0), Kit.mat(Color(0.95, 0.85, 0.2), 0.1, 0.5), "z", 20)
	var lamp := Kit.cyl(root, "Lamp", 0.05, 0.04, Vector3(0, 1.06, 0), Kit.emissive(COL_AMBER, 4.0, 0.6), "z", 20)
	if with_lights:
		var l := OmniLight3D.new()
		l.name = "Light"
		l.light_color = COL_AMBER
		l.light_energy = 1.4
		l.omni_range = 3.0
		l.shadow_enabled = false
		# the lamp mesh is rotated (axis z); keep light at its centre
		lamp.add_child(l)
	stamp_world(root)
	return root


# ---------------------------------------------------------------------------
# "ROAD WORK AHEAD" diamond sign on a folding stand (~1.7 m tall; base at y = 0). Readable from both sides.
# ---------------------------------------------------------------------------
static func build_detour_sign() -> Node3D:
	var root := Node3D.new()
	root.name = "DetourSign"
	var face := Kit.mat(COL_SIGN_ORANGE, 0.0, 0.45)
	face.emission_enabled = true
	face.emission = COL_SIGN_ORANGE
	face.emission_energy_multiplier = 0.15
	var black := Kit.mat(Kit.COL_BOILER_BLACK, 0.0, 0.7)
	var metal := Kit.mat(Kit.COL_STEEL, 0.85, 0.35)
	var rubber := Kit.mat(Kit.COL_RUBBER, 0.0, 0.92)
	# Folding stand: two splayed legs (front/back) + cross bar + sandbag feet
	for sz: float in [-1.0, 1.0]:
		Kit.box(root, "Leg", Vector3(0.035, 1.0, 0.025), Vector3(0, 0.48, sz * 0.14), metal, Vector3(sz * -16.0, 0, 0))
		Kit.bevel_box(root, "Sandbag", Vector3(0.28, 0.07, 0.14), Vector3(0, 0.035, sz * 0.27), Kit.mat(Color(0.30, 0.27, 0.18), 0.0, 0.95), 0.02)
	Kit.box(root, "Crossbar", Vector3(0.025, 0.03, 0.33), Vector3(0, 0.42, 0), metal)
	Kit.cyl(root, "Hinge", 0.025, 0.06, Vector3(0, 0.95, 0), metal, "x")
	# Diamond panel (0.75 m square rotated 45 deg) with a black border inset
	var panel := Kit.pivot(root, "Panel", Vector3(0, 1.22, 0))
	Kit.box(panel, "Border", Vector3(0.76, 0.76, 0.018), Vector3.ZERO, black, Vector3(0, 0, 45))
	Kit.box(panel, "Face", Vector3(0.70, 0.70, 0.024), Vector3.ZERO, face, Vector3(0, 0, 45))
	for side: int in 2:
		var z := 0.0135 if side == 0 else -0.0135
		var ry := 0.0 if side == 0 else 180.0
		Kit.label(panel, "TextRoad%d" % side, "ROAD", Vector3(0, 0.13, z), black, 0.0028, 0.002, Vector3(0, ry, 0), 48)
		Kit.label(panel, "TextWork%d" % side, "WORK", Vector3(0, 0.0, z), black, 0.0028, 0.002, Vector3(0, ry, 0), 48)
		Kit.label(panel, "TextAhead%d" % side, "AHEAD", Vector3(0, -0.13, z), black, 0.0028, 0.002, Vector3(0, ry, 0), 48)
	# Two little orange flags on top
	for sx: float in [-1.0, 1.0]:
		Kit.cyl(panel, "FlagStaff", 0.006, 0.28, Vector3(sx * 0.06, 0.62, 0), metal, "y")
		Kit.box(panel, "Flag", Vector3(0.14, 0.11, 0.004), Vector3(sx * 0.13, 0.7, 0), face, Vector3(0, 0, sx * -8.0))
	Kit.box(root, "Foot", Vector3(0.05, 0.02, 0.6), Vector3(0, 0.01, 0), rubber)
	stamp_world(root)
	return root


# ---------------------------------------------------------------------------
# Unfinished-P boomerang: italic block "P" (0.36 m tall), limestone faces, gold rim. Centred on origin,
# letter in the XY plane facing +Z. For a flat frisbee spin rotate it -90 deg about X and spin about Y.
# ---------------------------------------------------------------------------
static func build_boomerang_p(gold_glow: float = 0.6) -> Node3D:
	var root := Node3D.new()
	root.name = "BoomerangP"
	var stone := Kit.mat(Kit.COL_LIMESTONE, 0.0, 0.78)
	var gold := Kit.mat(Kit.COL_OLD_GOLD, 0.9, 0.22)
	if gold_glow > 0.0:
		gold.emission_enabled = true
		gold.emission = Kit.COL_RUSH_GOLD
		gold.emission_energy_multiplier = gold_glow
	var italic := Node3D.new()
	italic.name = "Italic"
	italic.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0.22, 1, 0), Vector3(0, 0, 1)), Vector3(-0.01, 0, 0))
	root.add_child(italic)
	_add_p_blocks(italic, stone, gold, 0.05, 0.034, 0.012)
	stamp_world(root)
	return root


## Adds the P letterform (stem + bowl) under `parent`: stone face blocks of depth `d` and slightly larger gold
## backing blocks of depth `gd` so a gold rim (`rim` m wide) shows around every edge.
static func _add_p_blocks(parent: Node3D, stone: Material, gold: Material, d: float, gd: float, rim: float) -> void:
	# name, size(x,y), centre(x,y)
	var blocks := [
		["Stem", Vector2(0.095, 0.36), Vector2(-0.0825, 0.0)],
		["BowlTop", Vector2(0.17, 0.065), Vector2(0.05, 0.1475)],
		["BowlRight", Vector2(0.075, 0.2), Vector2(0.0975, 0.08)],
		["BowlMid", Vector2(0.17, 0.06), Vector2(0.05, 0.0)],
	]
	for b: Array in blocks:
		var sz: Vector2 = b[1]
		var c: Vector2 = b[2]
		Kit.bevel_box(parent, String(b[0]), Vector3(sz.x, sz.y, d), Vector3(c.x, c.y, 0), stone, 0.008)
		Kit.bevel_box(parent, String(b[0]) + "Rim", Vector3(sz.x + rim * 2.0, sz.y + rim * 2.0, gd), Vector3(c.x, c.y, 0), gold, 0.004)


# ---------------------------------------------------------------------------
# MA 26100 Calculus textbook (0.26 x 0.21 x 0.065 m hardcover, lies flat; centred).
# ---------------------------------------------------------------------------
static func build_textbook() -> Node3D:
	var root := Node3D.new()
	root.name = "Textbook"
	_add_textbook_parts(root)
	stamp_world(root)
	return root


## Shared with the viewmodel. Book lies flat in XZ: spine along -X edge, cover on +Y.
static func _add_textbook_parts(root: Node3D) -> void:
	var cover := Kit.mat(COL_BOOK_NAVY, 0.05, 0.55)
	var pages := Kit.mat(COL_PAGES, 0.0, 0.9)
	var gold := Kit.mat(Kit.COL_RUSH_GOLD, 0.8, 0.3)
	var white := Kit.mat(Color(0.96, 0.96, 0.96), 0.0, 0.6)
	var w := 0.21   # along Z (height of the book)
	var l := 0.26   # along X (width)
	var t := 0.065  # thickness (Y)
	var ct := 0.006
	Kit.bevel_box(root, "CoverTop", Vector3(l, ct, w), Vector3(0, t * 0.5 - ct * 0.5, 0), cover, 0.002)
	Kit.bevel_box(root, "CoverBottom", Vector3(l, ct, w), Vector3(0, -t * 0.5 + ct * 0.5, 0), cover, 0.002)
	Kit.bevel_box(root, "Spine", Vector3(0.012, t, w), Vector3(-l * 0.5 + 0.004, 0, 0), cover, 0.004)
	Kit.box(root, "Pages", Vector3(l - 0.014, t - ct * 2.0, w - 0.01), Vector3(0.002, 0, 0), pages)
	# Cover art: gold title band + white integral swoosh + stamped text
	Kit.box(root, "TitleBand", Vector3(l - 0.03, 0.001, 0.05), Vector3(0.008, t * 0.5 + 0.0005, -0.06), gold)
	Kit.label(root, "CourseText", "MA 26100", Vector3(0.008, t * 0.5 + 0.0016, -0.06), Kit.mat(COL_BOOK_NAVY, 0.0, 0.6), 0.0011, 0.001, Vector3(-90, 0, 0), 32)
	Kit.label(root, "TitleText", "CALCULUS III", Vector3(0.008, t * 0.5 + 0.0012, 0.0), white, 0.0011, 0.001, Vector3(-90, 0, 0), 30)
	Kit.label(root, "FormulaText", "∫∫ f dA   ∇·F   Σ", Vector3(0.008, t * 0.5 + 0.0012, 0.055), gold, 0.0009, 0.001, Vector3(-90, 0, 0), 30)
	Kit.label(root, "SpineText", "MA 26100", Vector3(-l * 0.5 - 0.0025, 0, 0), gold, 0.0008, 0.001, Vector3(0, -90, 0), 30)
	# Sticky tabs poking out of the page edge (+X and +Z edges)
	var tab_cols := [Color(1.0, 0.85, 0.1), Color(1.0, 0.3, 0.55), Color(0.3, 0.85, 1.0), Color(0.5, 1.0, 0.3)]
	for i in 4:
		Kit.box(root, "Tab%d" % i, Vector3(0.022, 0.0012, 0.018), Vector3(l * 0.5 + 0.004, t * 0.5 - 0.015 - i * 0.009, -0.07 + i * 0.045), Kit.mat(tab_cols[i], 0.0, 0.6))
	for i in 2:
		Kit.box(root, "TopTab%d" % i, Vector3(0.018, 0.0012, 0.02), Vector3(0.03 + i * 0.06, t * 0.5 - 0.02 - i * 0.012, w * 0.5 + 0.006), Kit.mat(tab_cols[(i + 1) % 4], 0.0, 0.6))


# ---------------------------------------------------------------------------
# Blue-Light EMP puck: emergency-callbox styled (0.15 m wide). Centred; dome "Strobe" on +Y.
# ---------------------------------------------------------------------------
static func build_emp_puck(with_lights: bool = true) -> Node3D:
	var root := Node3D.new()
	root.name = "EmpPuck"
	_add_puck_parts(root, with_lights)
	stamp_world(root)
	return root


static func _add_puck_parts(root: Node3D, with_lights: bool) -> Node3D:
	var m := Kit.std_materials()
	var silver := Kit.mat(Color(0.78, 0.8, 0.84), 0.85, 0.3)
	var blue := Kit.mat(COL_CALLBOX_BLUE, 0.2, 0.4)
	var red := Kit.emissive(Color(1.0, 0.1, 0.08), 1.2, 0.8)
	var yellow := Kit.mat(Color(1.0, 0.85, 0.1), 0.0, 0.5)
	Kit.cyl(root, "Body", 0.075, 0.04, Vector3(0, -0.005, 0), silver, "y", 24, 0.068)
	Kit.cyl(root, "BlueBand", 0.0765, 0.016, Vector3(0, -0.008, 0), blue, "y", 24)
	Kit.cyl(root, "Foot", 0.07, 0.008, Vector3(0, -0.028, 0), m["rubber"], "y", 24)
	Kit.cyl(root, "TopRing", 0.062, 0.01, Vector3(0, 0.019, 0), m["black"], "y", 24)
	# Flat "EMERGENCY" plates (front/back) so the text sits on a real surface instead of floating off the curve
	for side: int in 2:
		var sz := -1.0 if side == 0 else 1.0
		var ry := 180.0 if side == 0 else 0.0
		Kit.box(root, "Plate%d" % side, Vector3(0.058, 0.014, 0.004), Vector3(0, -0.008, sz * 0.0755), blue)
		Kit.label(root, "Emergency%d" % side, "EMERGENCY", Vector3(0, -0.008, sz * 0.0778), yellow, 0.00034, 0.0006, Vector3(0, ry, 0), 32)
	Kit.cyl(root, "Button", 0.011, 0.01, Vector3(0.074, -0.006, 0), red, "x")
	Kit.torus(root, "ButtonRing", 0.010, 0.014, Vector3(0.0745, -0.006, 0), m["black"], "x", 16)
	# Contact studs around the dome
	for i in 6:
		var a := TAU * float(i) / 6.0
		Kit.cyl(root, "Stud%d" % i, 0.004, 0.006, Vector3(cos(a) * 0.056, 0.026, sin(a) * 0.056), m["gold"], "y", 8)
	var strobe := Kit.sphere(root, "Strobe", 0.042, Vector3(0, 0.024, 0), Kit.emissive(Kit.COL_EMP_BLUE, 5.0, 0.6), Vector3(1.0, 0.75, 1.0))
	Kit.sphere(root, "DomeGlass", 0.046, Vector3(0, 0.024, 0), Kit.glass(Color(0.5, 0.7, 1.0), 0.25), Vector3(1.0, 0.78, 1.0))
	if with_lights:
		var l := OmniLight3D.new()
		l.name = "Light"
		l.light_color = Kit.COL_EMP_BLUE
		l.light_energy = 1.6
		l.omni_range = 2.5
		l.shadow_enabled = false
		strobe.add_child(l)
	return strobe


# ---------------------------------------------------------------------------
# Mini bass-drum mortar shell (0.24 m diameter, 0.16 m deep). Drum axis along Z (flight direction). Centred.
# ---------------------------------------------------------------------------
static func build_drum_shell() -> Node3D:
	var root := Node3D.new()
	root.name = "DrumShell"
	var m := Kit.std_materials()
	var head := Kit.mat(Color(0.95, 0.94, 0.9), 0.0, 0.6)
	var shell := Kit.mat(Kit.COL_BOILER_BLACK, 0.4, 0.25)
	Kit.cyl(root, "Shell", 0.115, 0.15, Vector3.ZERO, shell, "z", 24)
	Kit.cyl(root, "GoldStripe", 0.1165, 0.03, Vector3.ZERO, m["rush"], "z", 24)
	for sz: float in [-1.0, 1.0]:
		Kit.cyl(root, "Head", 0.112, 0.004, Vector3(0, 0, sz * 0.076), head, "z", 24)
		Kit.torus(root, "Hoop", 0.11, 0.124, Vector3(0, 0, sz * 0.077), m["gold"], "z", 28)
	Kit.label(root, "HeadP", "P", Vector3(0, 0, -0.0785), Kit.mat(Kit.COL_RUSH_GOLD, 0.5, 0.4), 0.004, 0.002, Vector3(0, 180, 0), 32)
	Kit.label(root, "HeadPBack", "P", Vector3(0, 0, 0.0785), Kit.mat(Kit.COL_RUSH_GOLD, 0.5, 0.4), 0.004, 0.002, Vector3.ZERO, 32)
	for i in 8:
		var a := TAU * float(i) / 8.0
		Kit.box(root, "Lug%d" % i, Vector3(0.012, 0.012, 0.15), Vector3(cos(a) * 0.12, sin(a) * 0.12, 0), m["steel"], Vector3(0, 0, rad_to_deg(a)))
	stamp_world(root)
	return root


# ---------------------------------------------------------------------------
# Glowing charcoal briquette (~7 cm). Centred. "Glow" child = ember core.
# ---------------------------------------------------------------------------
static func build_briquette(with_light: bool = false) -> Node3D:
	var root := Node3D.new()
	root.name = "Briquette"
	var charm := Kit.mat(COL_CHAR, 0.0, 0.95)
	var ember := Kit.emissive(COL_EMBER, 3.5, 0.7)
	var ash := Kit.mat(Color(0.55, 0.53, 0.5), 0.0, 1.0)
	# Pillow-shaped coal with a glowing seam around its equator (classic briquette ridge)
	Kit.sphere(root, "Coal", 0.035, Vector3.ZERO, charm, Vector3(1.0, 0.5, 0.78))
	var glow := Kit.pivot(root, "Glow")
	var seam := Kit.torus(glow, "Seam", 0.0325, 0.0368, Vector3.ZERO, ember, "y", 24)
	seam.scale = Vector3(1.0, 0.6, 0.78)
	# Ember spots breaking through the top + grey ash flakes
	var spots := [Vector3(0.012, 0.0155, 0.004), Vector3(-0.014, 0.0145, -0.006), Vector3(0.002, 0.016, -0.012)]
	for i in spots.size():
		Kit.sphere(glow, "Ember%d" % i, 0.0055, spots[i], ember, Vector3(1.0, 0.45, 1.0))
	Kit.sphere(root, "Ash0", 0.009, Vector3(-0.004, 0.0165, 0.01), ash, Vector3(1.0, 0.25, 0.8))
	Kit.sphere(root, "Ash1", 0.007, Vector3(0.02, 0.012, -0.008), ash, Vector3(1.0, 0.25, 0.8))
	if with_light:
		var l := OmniLight3D.new()
		l.name = "Light"
		l.light_color = COL_EMBER
		l.light_energy = 0.8
		l.omni_range = 1.5
		l.shadow_enabled = false
		root.add_child(l)
	stamp_world(root)
	return root


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
## World layer 1, shadows on (except tiny glow/emissive parts, which stay on but are cheap).
static func stamp_world(root: Node) -> void:
	if root == null:
		return
	if root is VisualInstance3D:
		(root as VisualInstance3D).layers = 1
	if root is GeometryInstance3D:
		(root as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for c: Node in root.get_children():
		stamp_world(c)


## Drives every named animated child a prop has. Call each frame with the prop's age `t` (seconds).
## - Rotor0..3 spin (alternating direction), Lamp blinks at ~1.6 Hz, Strobe double-flashes at ~2 Hz,
##   Glow flickers. Safe on any node (missing children are skipped).
static func animate_prop(root: Node3D, t: float, delta: float = 0.016) -> void:
	if root == null:
		return
	for i in 4:
		var r := root.get_node_or_null("Rotor%d" % i) as Node3D
		if r != null:
			r.rotate_y((1.0 if i % 2 == 0 else -1.0) * 55.0 * delta)
	var lamp := root.get_node_or_null("Lamp") as Node3D
	if lamp != null:
		lamp.visible = fmod(t, 0.62) < 0.36
	var strobe := root.get_node_or_null("Strobe") as Node3D
	if strobe != null:
		var ph := fmod(t, 0.5)
		strobe.visible = ph < 0.08 or (ph > 0.14 and ph < 0.22)
	var glow := root.get_node_or_null("Glow") as Node3D
	if glow != null:
		var f := 0.92 + 0.08 * sin(t * 13.0) * sin(t * 7.3)
		glow.scale = Vector3.ONE * f


## Pete-Bot hammer swing emote: `u` in 0..1 (wind up back, smash forward, recover). Call each frame during the emote.
static func pose_pete_hammer(root: Node3D, u: float) -> void:
	if root == null:
		return
	var h := root.get_node_or_null("Hammer") as Node3D
	if h == null:
		return
	var a := 0.0
	if u <= 0.0 or u >= 1.0:
		a = 0.0
	elif u < 0.35:
		a = lerpf(0.0, 55.0, u / 0.35)            # wind back
	elif u < 0.5:
		a = lerpf(55.0, -110.0, (u - 0.35) / 0.15)  # smash forward/down
	else:
		a = lerpf(-110.0, 0.0, (u - 0.5) / 0.5)   # recover
	h.rotation_degrees.x = a
