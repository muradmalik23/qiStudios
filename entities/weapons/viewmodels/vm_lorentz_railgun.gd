extends RefCounted
## Viewmodel #8: Lorentz Lab Railgun ("railGun_final_FINAL_v4.sv"). A grad-lab prototype: twin copper-faced rails,
## a capacitor bank of glass tubes that glows with charge (white-hot on overcharge), a holo sight, a giant 9-volt
## battery pack that ejects on reload, and a yellow sticky note that says DO NOT DELETE.
## Contract §8: static build/pose/animate, root faces -Z, origin at the grip, child Marker3D "Muzzle" (+ "Optic").

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")

const RY := 0.078          # rail centre height
const SIGHT_Y := 0.186
const RAIL_COL := Color(0.25, 0.72, 1.0)
const BATTERY_REST := Vector3(0, -0.035, -0.10)


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "LorentzRailgun"
	var m: Dictionary = Kit.std_materials()
	# Polish pass: charcoal enamel w/ rim light instead of near-black, and real gold.
	m["black"] = _paint(Color(0.165, 0.165, 0.19), 0.3, 0.35)
	m["gunmetal"] = _paint(Color(0.24, 0.25, 0.28), 0.65, 0.35)
	m["obsidian"] = _paint(Color(0.20, 0.20, 0.23), 0.3, 0.38)
	m["rubber"] = _paint(Color(0.15, 0.15, 0.16), 0.0, 0.8)
	m["gold"] = Kit.mat(Kit.tier_color(4), 0.85, 0.3)  # Kit Grad gold (single source of truth)
	m["rush"] = Kit.mat(Kit.COL_RUSH_GOLD, 0.85, 0.3)
	var body: Node3D = Kit.pivot(root, "Body")

	# --- Receiver + skeleton stock ---------------------------------------------
	Kit.bevel_box(body, "Receiver", Vector3(0.072, 0.10, 0.32), Vector3(0, 0.06, -0.06), m.gunmetal, 0.012)
	Kit.bevel_box(body, "TopCover", Vector3(0.06, 0.02, 0.26), Vector3(0, 0.118, -0.07), m.obsidian, 0.006)
	Kit.cyl(body, "StockTubeTop", 0.010, 0.11, Vector3(0, 0.06, 0.145), m.black, "z", 12)
	Kit.cyl(body, "StockTubeLow", 0.010, 0.11, Vector3(0, 0.0, 0.145), m.black, "z", 12)
	Kit.bevel_box(body, "ButtPad", Vector3(0.05, 0.10, 0.03), Vector3(0, 0.03, 0.205), m.rubber, 0.01)
	Kit.bevel_box(body, "ButtStripe", Vector3(0.052, 0.016, 0.032), Vector3(0, 0.03, 0.205), m.rush, 0.004)

	# --- Twin rails (copper inner faces) with clamps ---------------------------
	for sx: float in [-1.0, 1.0]:
		Kit.bevel_box(body, "Rail", Vector3(0.018, 0.046, 0.62), Vector3(sx * 0.031, RY, -0.52), m.gunmetal, 0.005)
		Kit.box(body, "RailCopper", Vector3(0.003, 0.034, 0.60), Vector3(sx * 0.0205, RY, -0.52), m.copper)
		Kit.rarity_strip(body, tier, Vector3(0.007, 0.004, 0.52), Vector3(sx * 0.031, RY + 0.024, -0.52))
		Kit.prism(body, "RailTip", Vector3(0.018, 0.03, 0.046), Vector3(sx * 0.031, RY, -0.845), m.gunmetal, Vector3(-90, 0, 0))
	for i: int in 3:
		var z: float = -0.30 - 0.20 * float(i)
		Kit.bevel_box(body, "Clamp%d" % i, Vector3(0.094, 0.064, 0.026), Vector3(0, RY - 0.004, z), m.black, 0.006)
		Kit.box(body, "ClampBolt%d" % i, Vector3(0.098, 0.008, 0.008), Vector3(0, RY + 0.018, z), m.steel)
	var plasma_mat: StandardMaterial3D = Kit.glass(RAIL_COL, 0.55, 2.0)
	var plasma: MeshInstance3D = Kit.box(body, "PlasmaChannel", Vector3(0.034, 0.02, 0.58), Vector3(0, RY, -0.52), plasma_mat)
	var filename_mat: StandardMaterial3D = Kit.emissive(Kit.COL_OLD_GOLD, 0.5, 0.8)
	Kit.label(body, "FileName", "railGun_final_FINAL_v4.sv", Vector3(-0.0405, RY, -0.55), filename_mat, 0.00042, 0.0008, Vector3(0, -90, 0), 32)

	# --- Capacitor bank: three glass tubes under the rails ---------------------
	var cap_mat: StandardMaterial3D = Kit.emissive(RAIL_COL, 0.6, 0.5)
	var tube_glass: StandardMaterial3D = Kit.glass(Color(0.75, 0.9, 1.0), 0.28)
	Kit.bevel_box(body, "CapCradle", Vector3(0.09, 0.012, 0.26), Vector3(0, 0.002, -0.36), m.black, 0.004)
	for i: int in 3:
		var x: float = -0.028 + 0.028 * float(i)
		Kit.cyl(body, "CapGlass%d" % i, 0.0135, 0.24, Vector3(x, 0.024, -0.36), tube_glass, "z", 16)
		Kit.cyl(body, "CapCore%d" % i, 0.0075, 0.235, Vector3(x, 0.024, -0.36), cap_mat, "z", 10)
		Kit.cyl(body, "CapEndF%d" % i, 0.0145, 0.012, Vector3(x, 0.024, -0.485), m.gold, "z", 16)
		Kit.cyl(body, "CapEndR%d" % i, 0.0145, 0.012, Vector3(x, 0.024, -0.235), m.gold, "z", 16)
	Kit.box(body, "BusBar", Vector3(0.07, 0.006, 0.012), Vector3(0, 0.04, -0.23), m.copper)
	Kit.cyl(body, "Cable", 0.004, 0.10, Vector3(-0.03, 0.045, -0.19), Kit.mat(Kit.COL_INK_RED, 0.0, 0.6), "z", 6)
	Kit.box(body, "ZipTie", Vector3(0.078, 0.004, 0.006), Vector3(0, 0.0, -0.30), m.limestone)

	# --- Sticky note (the most important part of the weapon) ------------------
	var note: Node3D = Kit.pivot(body, "StickyNote", Vector3(-0.0375, 0.062, -0.085))
	note.rotation_degrees = Vector3(7, 0, 0)
	Kit.box(note, "NotePaper", Vector3(0.002, 0.07, 0.07), Vector3.ZERO, Kit.mat(Color(1.0, 0.92, 0.28), 0.0, 0.85))
	Kit.label(note, "NoteText", "DO NOT\nDELETE", Vector3(-0.0012, 0.004, 0.0), Kit.mat(Color(0.08, 0.08, 0.12), 0.0, 0.9), 0.00048, 0.0004, Vector3(0, -90, 0), 32)
	Kit.box(note, "NoteUnderline", Vector3(0.0004, 0.0025, 0.045), Vector3(-0.0012, -0.021, 0.0), Kit.mat(Kit.COL_INK_RED, 0.0, 0.8))

	# Second sticky note on the far (+X) side, for world / third-person views.
	var note_r: Node3D = Kit.pivot(body, "StickyNoteR", Vector3(0.0375, 0.062, -0.10))
	note_r.rotation_degrees = Vector3(-6, 0, 0)
	Kit.box(note_r, "NoteRPaper", Vector3(0.002, 0.07, 0.07), Vector3.ZERO, Kit.mat(Color(1.0, 0.55, 0.75), 0.0, 0.85))
	Kit.label(note_r, "NoteRText", "ASK\nADVISOR", Vector3(0.0012, 0.004, 0.0), Kit.mat(Color(0.08, 0.08, 0.12), 0.0, 0.9), 0.00044, 0.0004, Vector3(0, 90, 0), 32)

	# --- Holo sight ------------------------------------------------------------
	Kit.bevel_box(body, "SightBase", Vector3(0.05, 0.034, 0.06), Vector3(0, 0.145, -0.03), m.black, 0.003)
	Kit.box(body, "SightPostL", Vector3(0.006, 0.062, 0.008), Vector3(-0.045, SIGHT_Y, -0.05), m.black)
	Kit.box(body, "SightPostR", Vector3(0.006, 0.062, 0.008), Vector3(0.045, SIGHT_Y, -0.05), m.black)
	Kit.box(body, "SightTop", Vector3(0.096, 0.006, 0.008), Vector3(0, SIGHT_Y + 0.028, -0.05), m.black)
	Kit.box(body, "SightBottom", Vector3(0.096, 0.006, 0.008), Vector3(0, SIGHT_Y - 0.028, -0.05), m.black)
	Kit.box(body, "SightGlass", Vector3(0.084, 0.05, 0.0015), Vector3(0, SIGHT_Y, -0.05), Kit.glass(RAIL_COL, 0.10))
	var reticle_mat: StandardMaterial3D = Kit.emissive(Color(1.0, 0.18, 0.15), 5.0, 0.8)
	Kit.sphere(body, "Reticle", 0.0022, Vector3(0, SIGHT_Y, -0.051), reticle_mat)
	Kit.rarity_strip(body, tier, Vector3(0.044, 0.003, 0.004), Vector3(0, 0.1395, -0.002))

	# --- 9-volt battery pack (ejects on reload) --------------------------------
	var battery: Node3D = Kit.pivot(body, "Battery", BATTERY_REST)
	Kit.bevel_box(battery, "BatLow", Vector3(0.05, 0.045, 0.075), Vector3(0, -0.02, 0), m.black, 0.006)
	Kit.bevel_box(battery, "BatTop", Vector3(0.05, 0.03, 0.075), Vector3(0, 0.017, 0), m.rush, 0.006)
	Kit.label(battery, "BatLabel", "9V", Vector3(-0.026, -0.02, 0.0), m.limestone, 0.0011, 0.001, Vector3(0, -90, 0), 32)
	var led_mat: StandardMaterial3D = Kit.emissive(Color(0.3, 1.0, 0.4), 2.0, 0.6)
	Kit.box(battery, "BatLED", Vector3(0.002, 0.006, 0.02), Vector3(-0.026, 0.017, 0.0), led_mat)

	# --- Grips -----------------------------------------------------------------
	Kit.bevel_box(body, "Grip", Vector3(0.034, 0.115, 0.048), Vector3(0, -0.042, 0.035), m.rubber, 0.01, Vector3(-16, 0, 0))
	Kit.bevel_box(body, "TriggerGuard", Vector3(0.012, 0.008, 0.06), Vector3(0, -0.006, -0.012), m.gunmetal, 0.003)
	Kit.box(body, "Trigger", Vector3(0.006, 0.026, 0.008), Vector3(0, 0.006, 0.0), m.gold, Vector3(-12, 0, 0))
	Kit.bevel_box(body, "Foregrip", Vector3(0.03, 0.10, 0.04), Vector3(0, -0.05, -0.43), m.rubber, 0.01, Vector3(10, 0, 0))

	# --- Gloved hands: right hand on the grip, mirrored left hand on the foregrip (Kit.glove) ---
	var sleeve_mat: StandardMaterial3D = _paint(Color(0.27, 0.26, 0.25), 0.0, 0.8)
	_hand(body, "Glove", Vector3(0, -0.042, 0.035), Vector3(0, 0.961, -0.276), Vector3(0.12, -0.42, 0.40), 0.021, false, sleeve_mat, m.rush)
	_hand(body, "GloveL", Vector3(0, -0.05, -0.43), Vector3(0, 0.985, 0.174), Vector3(-0.45, -0.40, 0.15), 0.018, true, sleeve_mat, m.rush)

	Kit.marker(root, "Muzzle", Vector3(0, RY, -0.86))
	Kit.marker(root, "Optic", Vector3(0, SIGHT_Y, -0.05))

	root.set_meta(&"vm", {
		"t": 0.0, "body": body, "battery": battery, "plasma": plasma, "plasma_mat": plasma_mat,
		"cap_mat": cap_mat, "led_mat": led_mat,
	})
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.25, -0.25, -0.54),
		"ads": Vector3(0.0, -SIGHT_Y, -0.30),
		"ads_fov": -14.0,
		"sprint_rot": Vector3(-12.0, 35.0, 10.0),
	}


static func animate(model: Node3D, s: Dictionary, delta: float) -> void:
	if model == null or not model.has_meta(&"vm"):
		return
	var p: Dictionary = model.get_meta(&"vm")
	var t: float = float(p["t"]) + delta
	p["t"] = t
	var charge: float = clampf(float(s.get("charge", 0.0)), 0.0, 1.0)
	var oc: float = clampf(float(s.get("overcharge", 0.0)), 0.0, 1.0)
	var fire_t: float = clampf(float(s.get("fire_t", 1.0)), 0.0, 1.0)
	var kick: float = clampf(1.0 - fire_t / 0.35, 0.0, 1.0)
	kick = kick * kick

	# Capacitors: idle trickle -> charged blue -> overcharged white-hot.
	var hot: Color = RAIL_COL.lerp(Color(1.0, 0.97, 0.92), oc)
	var cap_mat: StandardMaterial3D = p["cap_mat"]
	cap_mat.emission = hot
	cap_mat.emission_energy_multiplier = 0.5 + charge * 4.0 + oc * 6.0 + sin(t * 9.0) * 0.15
	var plasma: MeshInstance3D = p["plasma"]
	var pm: StandardMaterial3D = p["plasma_mat"]
	var lit: float = maxf(charge, kick)
	plasma.visible = lit > 0.03
	plasma.scale = Vector3(0.4 + 0.6 * lit, 0.5 + 0.5 * lit + sin(t * 61.0) * 0.08 * lit, 1.0)
	pm.emission = hot
	pm.emission_energy_multiplier = 1.0 + charge * 3.0 + oc * 6.0 + kick * 8.0

	# Body: high-frequency hum while overcharged, hard kick on fire.
	var buzz: float = oc * 0.0018 + charge * 0.0005
	var body: Node3D = p["body"]
	body.position = Vector3(sin(t * 113.0) * buzz, sin(t * 149.0 + 0.7) * buzz, kick * 0.08)
	body.rotation = Vector3(kick * 0.12, 0.0, 0.0)

	# Battery: drops out of the well, gone, then slams back in.
	var battery: Node3D = p["battery"]
	var rt: float = float(s.get("reload_t", -1.0))
	var led: StandardMaterial3D = p["led_mat"]
	if rt < 0.0 or rt >= 1.0:
		battery.position = BATTERY_REST
		battery.rotation = Vector3.ZERO
		battery.visible = true
		led.emission_energy_multiplier = 2.0
	elif rt < 0.28:
		var k: float = rt / 0.28
		battery.visible = true
		battery.position = BATTERY_REST + Vector3(-0.03 * k, -0.30 * k * k, 0.05 * k)
		battery.rotation = Vector3(0.6 * k, 0.0, 0.9 * k)
		led.emission_energy_multiplier = 0.0
	elif rt < 0.55:
		battery.visible = false
	else:
		var k2: float = clampf((rt - 0.55) / 0.30, 0.0, 1.0)
		var e: float = 1.0 - (1.0 - k2) * (1.0 - k2)
		battery.visible = true
		battery.position = BATTERY_REST + Vector3(0.0, -0.22 * (1.0 - e), 0.0)
		battery.rotation = Vector3(0.0, 0.0, 0.25 * (1.0 - e))
		led.emission_energy_multiplier = 2.0 * k2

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
