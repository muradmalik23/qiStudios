extends RefCounted
## 2k1 Coil-Nailer (GDD §1 #2): sharp "TCHK", copper sparks. Copper coil windings, a side-loaded nail strip,
## capacitor cans that double as the rear sight, an LED charge bar and an "ECE 20001" stamp with a C-minus sticker.
## "Built in ECE 20001. Passed with a C-minus, which is engineering for 'works.'"
## Root faces -Z, origin at the grip. ~0.62 m long (cordless-tool silhouette with a battery pack under the grip).

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")

const BORE_Y: float = 0.062
const SIGHT_Y: float = 0.128
const COILS: int = 5
const LEDS: int = 8


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "VM_coil_nailer_2k1"
	var M: Dictionary = Kit.std_materials()
	var copper: StandardMaterial3D = Kit.mat(Kit.COL_COPPER, 0.95, 0.25)
	var copper_dark: StandardMaterial3D = Kit.mat(Kit.COL_COPPER.darkened(0.35), 0.9, 0.35)
	var body: StandardMaterial3D = Kit.mat(Color(0.12, 0.125, 0.14), 0.35, 0.5)
	var orange: StandardMaterial3D = M["orange"]
	var cap_blue: StandardMaterial3D = Kit.mat(Color(0.10, 0.16, 0.42), 0.2, 0.45)
	var rare: StandardMaterial3D = Kit.rarity_material(tier)

	# --- Receiver / motor housing.
	Kit.bevel_box(root, "Housing", Vector3(0.058, 0.092, 0.23), Vector3(0, 0.058, -0.075), body, 0.012)
	Kit.bevel_box(root, "HousingTop", Vector3(0.046, 0.016, 0.20), Vector3(0, 0.108, -0.08), M["gunmetal"], 0.004)
	for v: int in 5:
		Kit.box(root, "Vent", Vector3(0.0605, 0.006, 0.026), Vector3(0, 0.022 + v * 0.011, 0.012), M["black"])
	Kit.bevel_box(root, "OrangeBand", Vector3(0.060, 0.022, 0.04), Vector3(0, 0.020, -0.17), orange, 0.004)
	# Stamp + grade sticker on the camera-facing (left) side.
	Kit.label(root, "Stamp", "ECE 20001", Vector3(-0.0296, 0.074, -0.085), Kit.mat(Kit.COL_LIMESTONE, 0.0, 0.6), 0.0006, 0.0004, Vector3(0, -90, 0), 32)
	Kit.label(root, "Lab", "LAB SECTION 0042  //  2k1", Vector3(-0.0296, 0.058, -0.085), Kit.mat(Kit.COL_STEEL, 0.6, 0.4), 0.00026, 0.0003, Vector3(0, -90, 0), 32)
	Kit.cyl(root, "Sticker", 0.012, 0.0012, Vector3(-0.0298, 0.088, -0.02), Kit.mat(Color(0.95, 0.93, 0.85), 0.0, 0.6), "x", 18)
	Kit.label(root, "Grade", "C-", Vector3(-0.0308, 0.088, -0.02), Kit.mat(Kit.COL_INK_RED, 0.0, 0.5), 0.00045, 0.0004, Vector3(0, -90, 0), 32)

	# --- LED charge bar (top-left bevel, faces the player). Lit count = energy; flares on fire.
	var leds := Kit.pivot(root, "LEDs", Vector3(-0.022, 0.1175, -0.03))
	for i: int in LEDS:
		var c: Color = Color(0.25, 1.0, 0.35).lerp(Color(1.0, 0.25, 0.1), float(i) / float(LEDS - 1))
		var led := Kit.box(leds, "LED%d" % i, Vector3(0.006, 0.003, 0.007), Vector3(0, 0, -0.01 * i), Kit.emissive(c, 2.5))
		led.set_meta(&"led_color", c)
	Kit.box(root, "LEDBezel", Vector3(0.010, 0.002, 0.084), Vector3(-0.022, 0.1158, -0.065), M["black"])

	# --- Capacitor cans: two electrolytic caps lying along the top = rear sight wings.
	for sx: float in [-1.0, 1.0]:
		var cz: float = 0.0
		Kit.cyl(root, "Cap", 0.0105, 0.06, Vector3(sx * 0.0165, 0.127, cz), cap_blue, "z", 16)
		Kit.cyl(root, "CapTop", 0.0095, 0.004, Vector3(sx * 0.0165, 0.127, cz - 0.031), M["steel"], "z", 16)
		Kit.box(root, "CapStripe", Vector3(0.004, 0.0035, 0.056), Vector3(sx * 0.0165 + sx * 0.0066, 0.1325, cz), Kit.mat(Color(0.85, 0.85, 0.9), 0.0, 0.5))
	Kit.label(root, "CapTxt", "470µF 450V", Vector3(-0.0272, 0.127, 0.0), Kit.mat(Color(0.85, 0.85, 0.9), 0.0, 0.5), 0.00018, 0.0002, Vector3(0, -90, 0), 32)
	Kit.marker(root, "Optic", Vector3(0, SIGHT_Y, 0.0))

	# --- Coil gun barrel: steel bore with 5 copper winding packs between black flanges, held by two side rails.
	var coil_root := Kit.pivot(root, "Coils", Vector3(0, BORE_Y, 0))
	Kit.cyl(root, "Bore", 0.010, 0.29, Vector3(0, BORE_Y, -0.335), M["steel"], "z", 14)
	for k: int in COILS:
		var z: float = -0.215 - k * 0.052
		Kit.cyl(coil_root, "Pack%d" % k, 0.025, 0.036, Vector3(0, 0, z), copper, "z", 20)
		for w: int in 3:
			Kit.torus(coil_root, "Wind", 0.022, 0.0262, Vector3(0, 0, z - 0.012 + w * 0.012), copper_dark, "z", 20)
		Kit.cyl(coil_root, "Flange", 0.030, 0.006, Vector3(0, 0, z - 0.021), M["black"], "z", 16)
		var glow := Kit.torus(coil_root, "CoilGlow%d" % k, 0.011, 0.014, Vector3(0, 0, z + 0.019), Kit.emissive(Color(1.0, 0.55, 0.2), 0.0), "z", 16)
		glow.set_meta(&"coil_index", k)
	Kit.cyl(coil_root, "FlangeEnd", 0.030, 0.006, Vector3(0, 0, -0.215 - (COILS - 1) * 0.052 - 0.024), M["black"], "z", 16)
	for sx2: float in [-1.0, 1.0]:
		Kit.bevel_box(root, "Rail", Vector3(0.007, 0.012, 0.29), Vector3(sx2 * 0.034, BORE_Y + 0.02, -0.33), M["gunmetal"], 0.002)
		Kit.bevel_box(root, "RailLow", Vector3(0.007, 0.010, 0.29), Vector3(sx2 * 0.034, BORE_Y - 0.024, -0.33), M["gunmetal"], 0.002)
	Kit.rarity_strip(root, tier, Vector3(0.0035, 0.004, 0.27), Vector3(-0.0378, BORE_Y + 0.02, -0.33))
	Kit.rarity_strip(root, tier, Vector3(0.0035, 0.004, 0.27), Vector3(0.0378, BORE_Y + 0.02, -0.33))
	# Front bridge + front sight post, contact-trip nose (nail gun safety tip) and muzzle.
	Kit.bevel_box(root, "FrontBridge", Vector3(0.076, 0.07, 0.022), Vector3(0, BORE_Y, -0.485), body, 0.008)
	Kit.box(root, "FrontPost", Vector3(0.004, 0.034, 0.006), Vector3(0, SIGHT_Y - 0.017, -0.485), orange)
	Kit.box(root, "FrontPostTip", Vector3(0.004, 0.004, 0.006), Vector3(0, SIGHT_Y - 0.002, -0.4855), Kit.emissive(Kit.COL_SAFETY_ORANGE, 2.5))
	Kit.bevel_box(root, "Nose", Vector3(0.024, 0.024, 0.05), Vector3(0, BORE_Y, -0.52), M["steel"], 0.004)
	for p: int in 2:
		Kit.box(root, "ContactTrip", Vector3(0.004, 0.004, 0.04), Vector3(-0.009 + p * 0.018, BORE_Y - 0.016, -0.528), M["steel"])
	Kit.marker(root, "Muzzle", Vector3(0, BORE_Y, -0.55))

	# --- Nail strip: collated nails loaded from the left side, heads visible from first person.
	var strip := Kit.pivot(root, "NailStrip", Vector3(-0.043, 0.045, -0.2))
	Kit.bevel_box(strip, "Channel", Vector3(0.014, 0.05, 0.25), Vector3(0, 0, 0.04), M["gunmetal"], 0.003)
	Kit.box(strip, "Collation", Vector3(0.0045, 0.012, 0.23), Vector3(-0.0085, 0.0, 0.04), orange)
	for n: int in 15:
		Kit.cyl(strip, "NailHead", 0.0042, 0.0018, Vector3(-0.0098, 0.014, -0.06 + n * 0.0145), M["steel"], "x", 10)
		Kit.cyl(strip, "NailShank", 0.0014, 0.035, Vector3(-0.009, -0.006, -0.06 + n * 0.0145), M["steel"], "y", 6)
	Kit.box(strip, "Follower", Vector3(0.016, 0.054, 0.012), Vector3(0, 0, 0.16), orange)

	# --- Grip + trigger + cordless battery pack.
	Kit.bevel_box(root, "Grip", Vector3(0.034, 0.10, 0.048), Vector3(0, -0.035, 0.022), M["rubber"], 0.009, Vector3(-14, 0, 0))
	Kit.box(root, "GripInsert", Vector3(0.0355, 0.06, 0.02), Vector3(0, -0.035, 0.034), orange, Vector3(-14, 0, 0))
	Kit.box(root, "Trigger", Vector3(0.008, 0.026, 0.01), Vector3(0, -0.006, -0.018), orange, Vector3(-8, 0, 0))
	Kit.bevel_box(root, "TriggerGuard", Vector3(0.012, 0.008, 0.07), Vector3(0, -0.03, -0.03), body, 0.003)
	Kit.bevel_box(root, "Battery", Vector3(0.056, 0.042, 0.10), Vector3(0, -0.098, 0.03), body, 0.009)
	Kit.bevel_box(root, "BatteryBand", Vector3(0.058, 0.012, 0.102), Vector3(0, -0.084, 0.03), M["rush"], 0.003)
	Kit.label(root, "BattTxt", "20001 mAh", Vector3(-0.0285, -0.102, 0.03), Kit.mat(Kit.COL_LIMESTONE, 0.0, 0.6), 0.00028, 0.0003, Vector3(0, -90, 0), 32)
	Kit.box(root, "BattRarity", Vector3(0.0575, 0.004, 0.02), Vector3(0, -0.098, 0.0805), rare)
	# Draw-call diet: static coil packs, nails and housing detail merge per material (glows/LEDs stay separate).
	Kit.merge_meshes(coil_root, "CoilMerged")
	Kit.merge_meshes(strip, "StripMerged")
	Kit.merge_meshes(root, "BodyMerged")
	# --- Gloved hands (trigger hand on the grip, support hand under the front of the motor housing).
	Kit.glove_on(root, "GloveR", Vector3(0, -0.042, 0.024), Vector3(0, 0.970, -0.242), Vector3(0.35, -0.3, 1.0), 0.021)
	Kit.glove_on(root, "GloveL", Vector3(0, 0.03, -0.17), Vector3(0, 0, 1), Vector3(-0.6, -1.0, 0.4), 0.03, 0.9, true, 0.3)
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.20, -0.215, -0.42),
		"ads": Vector3(0.0, -SIGHT_Y, -0.30),
		"ads_fov": -12.0,
		"sprint_rot": Vector3(-14.0, 38.0, 12.0),
	}


static func animate(model: Node3D, s: Dictionary, _delta: float) -> void:
	var ft: float = clampf(float(s.get("fire_t", 1.0)), 0.0, 1.0)
	var energy: float = clampf(float(s.get("energy", 1.0)), 0.0, 1.0)
	var flare: float = (1.0 - ft) * (1.0 - ft)
	# Coils fire in sequence rear -> front ("TCHK" travels down the barrel).
	var coils: Node3D = model.get_node_or_null(^"Coils") as Node3D
	if coils != null:
		for c: Node in coils.get_children():
			if c.has_meta(&"coil_index"):
				var k: int = int(c.get_meta(&"coil_index"))
				var phase: float = ft * 6.0 - float(k) * 0.35
				var g: float = 0.0
				if ft < 0.9:
					g = clampf(1.0 - absf(phase - 0.3) * 2.2, 0.0, 1.0)
				var mi := c as MeshInstance3D
				if mi != null and mi.material_override is StandardMaterial3D:
					(mi.material_override as StandardMaterial3D).emission_energy_multiplier = 0.25 + 7.0 * g
	# LED bar: lit count follows energy (ammo fraction); all flare white-hot right after a shot.
	var leds: Node3D = model.get_node_or_null(^"LEDs") as Node3D
	if leds != null:
		var lit: int = int(ceil(energy * float(LEDS)))
		var i: int = 0
		for l: Node in leds.get_children():
			var mi2 := l as MeshInstance3D
			if mi2 != null and mi2.material_override is StandardMaterial3D:
				var m := mi2.material_override as StandardMaterial3D
				var on: bool = i < lit
				m.emission_energy_multiplier = (2.2 if on else 0.05) + 6.0 * flare
			i += 1
	# Nail strip nudges forward on each shot (feed), and drops during reload.
	var strip: Node3D = model.get_node_or_null(^"NailStrip") as Node3D
	if strip != null:
		var rt: float = float(s.get("reload_t", -1.0))
		var drop: float = sin(clampf(rt, 0.0, 1.0) * PI) if rt >= 0.0 else 0.0
		strip.position = Vector3(-0.043 - 0.05 * drop, 0.045 - 0.04 * drop, -0.2 - 0.004 * flare)
