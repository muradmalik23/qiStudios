extends RefCounted
## Cryo-12 LN2 Scattergun (GDD §1 #3): white LN2 fog burst, ice-crack hits. Stainless pump shotgun with a frosty
## LN2 dewar on the left side (pressure gauge facing the player), copper feed line, frost-glow choke, pump animation.
## "Liquid nitrogen: you used to make ice cream with it. Now you make scrap."
## Root faces -Z, origin at the grip. ~0.92 m long.

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")

const BORE_Y: float = 0.072
const SIGHT_Y: float = 0.112
const PUMP_Z: float = -0.33
const PUMP_TRAVEL: float = 0.075


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "VM_cryo_scatter_12"
	var M: Dictionary = Kit.std_materials()
	var steel: StandardMaterial3D = Kit.mat(Color(0.70, 0.73, 0.76), 0.9, 0.28)
	var poly: StandardMaterial3D = Kit.mat(Color(0.11, 0.12, 0.14), 0.15, 0.6)
	var frost: StandardMaterial3D = Kit.mat(Color(0.86, 0.94, 1.0), 0.1, 0.75)
	frost.emission_enabled = true
	frost.emission = Kit.COL_CRYO
	frost.emission_energy_multiplier = 0.25
	frost.rim_enabled = true
	frost.rim = 0.6
	var cryo: StandardMaterial3D = Kit.emissive(Kit.COL_CRYO, 2.6, 0.6)
	var cryo_glass: StandardMaterial3D = Kit.glass(Kit.COL_CRYO, 0.45, 1.8)
	var rare: StandardMaterial3D = Kit.rarity_material(tier)

	# --- Receiver: stainless block with cryo-blue side insert + ejection port.
	Kit.bevel_box(root, "Receiver", Vector3(0.054, 0.078, 0.23), Vector3(0, 0.058, -0.065), steel, 0.009)
	Kit.bevel_box(root, "ReceiverInsert", Vector3(0.056, 0.026, 0.15), Vector3(0, 0.048, -0.075), poly, 0.004)
	Kit.box(root, "InsertGlow", Vector3(0.0575, 0.004, 0.13), Vector3(0, 0.048, -0.075), cryo)
	Kit.box(root, "Port", Vector3(0.002, 0.026, 0.06), Vector3(0.0275, 0.072, -0.06), M["black"])
	Kit.rarity_strip(root, tier, Vector3(0.004, 0.005, 0.19), Vector3(-0.0245, 0.094, -0.065))
	Kit.rarity_strip(root, tier, Vector3(0.004, 0.005, 0.19), Vector3(0.0245, 0.094, -0.065))
	Kit.bevel_box(root, "TopRib", Vector3(0.012, 0.006, 0.21), Vector3(0, 0.1, -0.065), poly, 0.002)

	# --- Barrel + magazine tube + frost choke.
	Kit.cyl(root, "Barrel", 0.0175, 0.44, Vector3(0, BORE_Y, -0.40), steel, "z", 18)
	Kit.cyl(root, "VentRib", 0.0035, 0.42, Vector3(0, BORE_Y + 0.021, -0.40), poly, "z", 6)
	Kit.cyl(root, "MagTube", 0.0135, 0.34, Vector3(0, BORE_Y - 0.034, -0.33), steel, "z", 16)
	Kit.cyl(root, "MagCap", 0.0145, 0.02, Vector3(0, BORE_Y - 0.034, -0.505), poly, "z", 16)
	Kit.cyl(root, "BarrelClamp", 0.02, 0.016, Vector3(0, BORE_Y - 0.017, -0.49), poly, "z", 12).scale = Vector3(1.0, 1.0, 1.9)
	var choke := Kit.pivot(root, "Choke", Vector3(0, BORE_Y, -0.635))
	Kit.cyl(choke, "ChokeBody", 0.022, 0.06, Vector3.ZERO, frost, "z", 18, 0.026)
	for r: int in 3:
		Kit.torus(choke, "FrostRing%d" % r, 0.021, 0.026, Vector3(0, 0, 0.018 - r * 0.018), cryo, "z", 20)
	Kit.cyl(choke, "ChokeBore", 0.013, 0.062, Vector3.ZERO, M["black"], "z", 14)
	Kit.box(root, "FrontBead", Vector3(0.004, 0.006, 0.004), Vector3(0, SIGHT_Y - 0.003, -0.6), Kit.emissive(Kit.COL_CRYO, 3.0))
	Kit.box(root, "FrontBeadPost", Vector3(0.003, 0.018, 0.004), Vector3(0, BORE_Y + 0.027, -0.6), poly)
	Kit.marker(root, "Muzzle", Vector3(0, BORE_Y, -0.67))

	# --- Pump fore-end (slides on pump): ribbed polymer with glowing cryo ribs.
	var pump := Kit.pivot(root, "Pump", Vector3(0, BORE_Y - 0.034, PUMP_Z))
	Kit.bevel_box(pump, "ForeEnd", Vector3(0.048, 0.044, 0.15), Vector3(0, -0.002, 0), poly, 0.01)
	for rb: int in 6:
		Kit.box(pump, "Rib", Vector3(0.0495, 0.034, 0.006), Vector3(0, -0.002, -0.055 + rb * 0.022), M["rubber"])
	Kit.box(pump, "PumpGlowL", Vector3(0.002, 0.008, 0.13), Vector3(-0.0248, 0.012, 0), cryo)
	Kit.box(pump, "PumpGlowR", Vector3(0.002, 0.008, 0.13), Vector3(0.0248, 0.012, 0), cryo)
	for sx: float in [-1.0, 1.0]:
		Kit.box(pump, "ActionBar", Vector3(0.003, 0.006, 0.22), Vector3(sx * 0.022, 0.012, 0.12), steel)

	# --- LN2 dewar on the left side, frosted, with a pressure gauge facing the player and a copper feed line.
	var tank := Kit.pivot(root, "Dewar", Vector3(-0.052, 0.050, -0.11))
	Kit.cyl(tank, "Shell", 0.026, 0.16, Vector3.ZERO, frost, "z", 20)
	Kit.sphere(tank, "CapFront", 0.026, Vector3(0, 0, -0.08), frost, Vector3(1, 1, 0.5))
	Kit.sphere(tank, "CapRear", 0.026, Vector3(0, 0, 0.08), frost, Vector3(1, 1, 0.5))
	for b: int in 3:
		Kit.torus(tank, "Band", 0.0255, 0.0295, Vector3(0, 0, -0.05 + b * 0.05), steel, "z", 20)
	Kit.box(tank, "Window", Vector3(0.006, 0.014, 0.09), Vector3(-0.024, 0.006, 0.0), cryo_glass)
	var level := Kit.pivot(tank, "Level", Vector3(-0.0255, 0.0, 0.045))
	Kit.box(level, "LevelBar", Vector3(0.004, 0.008, 0.09), Vector3(0, 0.006, -0.045), Kit.emissive(Kit.COL_CRYO, 4.0))
	Kit.label(tank, "LN2", "LN2  -196°C", Vector3(-0.0262, -0.012, 0.0), Kit.mat(Color(0.1, 0.2, 0.35), 0.0, 0.6), 0.00042, 0.0003, Vector3(0, -90, 0), 32)
	Kit.label(tank, "Lick", "DO NOT LICK", Vector3(-0.0262, -0.019, 0.0), Kit.mat(Kit.COL_INK_RED, 0.0, 0.5), 0.00026, 0.0003, Vector3(0, -90, 0), 32)
	# Pressure gauge on top-rear of the dewar.
	Kit.cyl(tank, "GaugeStem", 0.004, 0.02, Vector3(0, 0.03, 0.06), steel, "y", 8)
	Kit.cyl(tank, "Gauge", 0.0135, 0.008, Vector3(0, 0.043, 0.065), steel, "z", 18)
	Kit.cyl(tank, "GaugeFace", 0.0115, 0.0085, Vector3(0, 0.043, 0.065), Kit.mat(Color(0.95, 0.96, 0.98), 0.0, 0.5), "z", 18)
	var needle := Kit.pivot(tank, "GaugeNeedle", Vector3(0, 0.043, 0.0697))
	Kit.box(needle, "NeedleBar", Vector3(0.0012, 0.009, 0.0008), Vector3(0, 0.0045, 0), Kit.emissive(Kit.COL_INK_RED, 1.5))
	Kit.box(tank, "RedZone", Vector3(0.006, 0.003, 0.0006), Vector3(0.006, 0.05, 0.0695), Kit.mat(Kit.COL_INK_RED, 0.0, 0.5), Vector3(0, 0, -40))
	# Copper feed line from the dewar front to the barrel (three straight runs + a coupler).
	var cu: StandardMaterial3D = Kit.mat(Kit.COL_COPPER, 0.95, 0.25)
	Kit.cyl(root, "FeedA", 0.0035, 0.07, Vector3(-0.052, 0.050, -0.225), cu, "z", 8)
	Kit.cyl(root, "FeedB", 0.0035, 0.05, Vector3(-0.034, BORE_Y - 0.004, -0.262), cu, "x", 8).rotation_degrees = Vector3(0, 0, 70)
	Kit.cyl(root, "Coupler", 0.007, 0.012, Vector3(-0.019, BORE_Y + 0.004, -0.27), steel, "x", 10)
	# Frost vapour vents on the barrel shroud.
	for f: int in 4:
		Kit.box(root, "FrostVent%d" % f, Vector3(0.008, 0.003, 0.02), Vector3(-0.0135, BORE_Y + 0.012, -0.29 - f * 0.05), cryo, Vector3(0, 0, 40))

	# --- Ghost-ring rear sight (Optic) on the receiver top.
	Kit.bevel_box(root, "RearSightBase", Vector3(0.022, 0.008, 0.02), Vector3(0, 0.105, -0.01), poly, 0.002)
	Kit.torus(root, "GhostRing", 0.0055, 0.0085, Vector3(0, SIGHT_Y, -0.01), steel, "z", 18)
	for sx2: float in [-1.0, 1.0]:
		Kit.box(root, "RingEar", Vector3(0.003, 0.016, 0.01), Vector3(sx2 * 0.0115, 0.112, -0.01), poly)
	Kit.marker(root, "Optic", Vector3(0, SIGHT_Y, -0.01))

	# --- Pistol grip, trigger, stock.
	Kit.bevel_box(root, "Grip", Vector3(0.034, 0.105, 0.048), Vector3(0, -0.035, 0.03), poly, 0.009, Vector3(-18, 0, 0))
	Kit.box(root, "Trigger", Vector3(0.006, 0.022, 0.008), Vector3(0, 0.0, -0.012), steel, Vector3(-10, 0, 0))
	Kit.bevel_box(root, "TriggerGuard", Vector3(0.012, 0.008, 0.065), Vector3(0, -0.012, -0.02), poly, 0.003)
	Kit.bevel_box(root, "Stock", Vector3(0.040, 0.07, 0.22), Vector3(0, 0.035, 0.155), poly, 0.012, Vector3(4, 0, 0))
	Kit.bevel_box(root, "StockCheek", Vector3(0.042, 0.016, 0.12), Vector3(0, 0.075, 0.13), poly, 0.005)
	Kit.box(root, "StockBand", Vector3(0.0415, 0.012, 0.03), Vector3(0, 0.04, 0.10), cryo, Vector3(4, 0, 0))
	Kit.bevel_box(root, "ButtPad", Vector3(0.044, 0.09, 0.024), Vector3(0, 0.03, 0.272), M["rubber"], 0.008, Vector3(4, 0, 0))
	Kit.box(root, "StockRarity", Vector3(0.0415, 0.005, 0.15), Vector3(0, 0.002, 0.16), rare, Vector3(4, 0, 0))
	# Draw-call diet: static parts merge per material (Choke children animate individually, so it is left alone).
	Kit.merge_meshes(root, "BodyMerged")
	Kit.merge_meshes(pump, "PumpMerged")
	Kit.merge_meshes(tank, "DewarMerged")
	# --- Gloved hands (trigger hand on the grip, support hand rides the pump).
	Kit.glove_on(root, "GloveR", Vector3(0, -0.038, 0.031), Vector3(0, 0.951, -0.309), Vector3(0.35, -0.3, 1.0), 0.021)
	Kit.glove_on(pump, "GloveL", Vector3(0, -0.002, 0.0), Vector3(0, 0, 1), Vector3(-0.5, -1.0, 0.4), 0.025, 0.9, true, 0.35)
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.20, -0.215, -0.43),
		"ads": Vector3(0.0, -SIGHT_Y, -0.29),
		"ads_fov": -10.0,
		"sprint_rot": Vector3(-14.0, 40.0, 14.0),
	}


static func animate(model: Node3D, s: Dictionary, _delta: float) -> void:
	var ft: float = clampf(float(s.get("fire_t", 1.0)), 0.0, 1.0)
	# Pump cycle after each shot: rack back (0.25-0.5), forward (0.5-0.75). Also racks at the end of a reload.
	var pump_amt: float = 0.0
	if ft > 0.2 and ft < 0.8:
		pump_amt = sin((ft - 0.2) / 0.6 * PI)
	var rt: float = float(s.get("reload_t", -1.0))
	if rt > 0.82 and rt <= 1.0:
		pump_amt = maxf(pump_amt, sin((rt - 0.82) / 0.18 * PI))
	var pump: Node3D = model.get_node_or_null(^"Pump") as Node3D
	if pump != null:
		pump.position.z = PUMP_Z + PUMP_TRAVEL * pump_amt
	# Frost glow flares at the choke on each shot.
	var flare: float = (1.0 - ft) * (1.0 - ft) * (1.0 - ft)
	var choke: Node3D = model.get_node_or_null(^"Choke") as Node3D
	if choke != null:
		for c: Node in choke.get_children():
			var mi := c as MeshInstance3D
			if mi != null and String(mi.name).begins_with("FrostRing") and mi.material_override is StandardMaterial3D:
				(mi.material_override as StandardMaterial3D).emission_energy_multiplier = 2.6 + 9.0 * flare
	# Dewar level follows energy (ammo fraction), gauge needle jumps on fire.
	var e: float = clampf(float(s.get("energy", 1.0)), 0.0, 1.0)
	var level: Node3D = model.get_node_or_null(^"Dewar/Level") as Node3D
	if level != null:
		level.scale = Vector3(1.0, 1.0, maxf(0.02, e))
	var needle: Node3D = model.get_node_or_null(^"Dewar/GaugeNeedle") as Node3D
	if needle != null:
		needle.rotation.z = deg_to_rad(110.0 - 200.0 * e) - 0.5 * flare
