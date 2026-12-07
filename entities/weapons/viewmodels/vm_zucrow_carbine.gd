extends RefCounted
## Zucrow Pulse Carbine (GDD §1 #1): gold-and-black plasma carbine with a ROTATING vent ring on the receiver.
## "Standard issue. Like the Purdue Air Link, but it connects."  (antenna with a CONNECTED LED on the left side)
## Root faces -Z, origin at the grip. ~0.84 m long.

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")

const RING_Z: float = -0.255
const IDLE_SPIN: float = 1.6      # rad/s
const FIRE_SPIN: float = 22.0     # rad/s while firing


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "VM_zucrow_carbine"
	var M: Dictionary = Kit.std_materials()
	var black: StandardMaterial3D = Kit.mat(Kit.COL_BOILER_BLACK.lightened(0.06), 0.35, 0.42)
	var gold: StandardMaterial3D = M["rush"]
	var oldgold: StandardMaterial3D = M["gold"]
	var plasma: StandardMaterial3D = Kit.emissive(Kit.COL_PLASMA, 2.4, 0.6)
	var plasma_soft: StandardMaterial3D = Kit.glass(Kit.COL_PLASMA, 0.55, 1.6)
	var rare: StandardMaterial3D = Kit.rarity_material(tier)

	# Receiver: black chamfered block with a gold top rail and side panels.
	Kit.bevel_box(root, "Receiver", Vector3(0.056, 0.084, 0.29), Vector3(0, 0.052, -0.085), black, 0.009)
	Kit.bevel_box(root, "ReceiverLower", Vector3(0.050, 0.030, 0.20), Vector3(0, 0.002, -0.07), M["obsidian"], 0.006)
	Kit.bevel_box(root, "TopRail", Vector3(0.034, 0.012, 0.25), Vector3(0, 0.099, -0.08), oldgold, 0.003)
	for i: int in 9:
		Kit.box(root, "RailTooth", Vector3(0.036, 0.005, 0.010), Vector3(0, 0.1075, -0.19 + i * 0.026), gold)
	for sx: float in [-1.0, 1.0]:
		Kit.bevel_box(root, "SidePanel", Vector3(0.006, 0.040, 0.14), Vector3(sx * 0.029, 0.058, -0.11), gold, 0.002)
		# Cooling slots cut into the panel (dark inserts).
		for k: int in 4:
			Kit.box(root, "Slot", Vector3(0.002, 0.026, 0.012), Vector3(sx * 0.0325, 0.058, -0.165 + k * 0.03), M["black"])
	Kit.label(root, "Stamp", "ZUCROW LABS  //  PULSE-C", Vector3(-0.0326, 0.030, -0.07), oldgold, 0.00045, 0.0004, Vector3(0, -90, 0), 32)
	# Rarity strips along the top edges (visible from first person) and on the stock.
	Kit.rarity_strip(root, tier, Vector3(0.004, 0.006, 0.22), Vector3(-0.026, 0.090, -0.085))
	Kit.rarity_strip(root, tier, Vector3(0.004, 0.006, 0.22), Vector3(0.026, 0.090, -0.085))

	# Charging handle (slides back on fire).
	var bolt := Kit.pivot(root, "Bolt", Vector3(-0.031, 0.072, -0.02))
	Kit.bevel_box(bolt, "Handle", Vector3(0.014, 0.014, 0.03), Vector3(-0.006, 0, 0), gold, 0.003)

	# Vent ring: spins around the barrel axis; faster when firing.
	var ring := Kit.pivot(root, "VentRing", Vector3(0, 0.052, RING_Z))
	Kit.torus(ring, "Ring", 0.044, 0.062, Vector3.ZERO, gold, "z", 28)
	for f: int in 8:
		var a: float = TAU * float(f) / 8.0
		var fin := Kit.bevel_box(ring, "Fin", Vector3(0.012, 0.026, 0.026), Vector3(cos(a) * 0.066, sin(a) * 0.066, 0), black, 0.003)
		fin.rotation = Vector3(0, 0, a + PI * 0.5)
		Kit.box(ring, "FinGlow", Vector3(0.004, 0.012, 0.028), Vector3(cos(a) * 0.072, sin(a) * 0.072, 0), plasma).rotation = Vector3(0, 0, a + PI * 0.5)
	Kit.torus(root, "RingSeat", 0.030, 0.040, Vector3(0, 0.052, RING_Z), rare, "z", 24)
	Kit.cyl(root, "PlasmaCore", 0.026, 0.05, Vector3(0, 0.052, RING_Z), plasma_soft, "z", 18)

	# Hexagonal handguard / shroud with gold bands, then the barrel and a gold muzzle brake.
	var shroud := Kit.cyl(root, "Shroud", 0.034, 0.19, Vector3(0, 0.050, -0.375), black, "z", 6)
	shroud.rotation_degrees.z = 30.0
	for b: int in 3:
		Kit.cyl(root, "Band", 0.0355, 0.010, Vector3(0, 0.050, -0.305 - b * 0.06), gold, "z", 6).rotation_degrees.z = 30.0
	Kit.box(root, "ShroudGlow", Vector3(0.006, 0.004, 0.15), Vector3(0, 0.083, -0.375), plasma)
	Kit.cyl(root, "Barrel", 0.012, 0.10, Vector3(0, 0.050, -0.515), M["steel"], "z", 14)
	Kit.cyl(root, "BarrelCore", 0.006, 0.105, Vector3(0, 0.050, -0.515), plasma, "z", 8)
	var brake := Kit.bevel_box(root, "MuzzleBrake", Vector3(0.036, 0.030, 0.05), Vector3(0, 0.050, -0.585), gold, 0.006)
	brake.name = "MuzzleBrake"
	for v: int in 2:
		Kit.box(root, "BrakePort", Vector3(0.038, 0.010, 0.008), Vector3(0, 0.050, -0.572 - v * 0.018), M["black"])
	Kit.marker(root, "Muzzle", Vector3(0, 0.050, -0.615))

	# Foregrip stub under the shroud.
	Kit.bevel_box(root, "Foregrip", Vector3(0.028, 0.055, 0.03), Vector3(0, 0.0, -0.36), M["rubber"], 0.006, Vector3(8, 0, 0))

	# Plasma cell magazine (angled, with a glowing window that dims as the mag empties).
	var mag := Kit.pivot(root, "Mag", Vector3(0, -0.012, -0.135))
	mag.rotation_degrees.x = 8.0
	Kit.bevel_box(mag, "Cell", Vector3(0.036, 0.11, 0.052), Vector3(0, -0.05, 0), black, 0.007)
	Kit.box(mag, "CellWindow", Vector3(0.038, 0.07, 0.018), Vector3(0, -0.05, 0.0), plasma_soft)
	Kit.bevel_box(mag, "CellCap", Vector3(0.04, 0.012, 0.056), Vector3(0, -0.108, 0), gold, 0.003)

	# Grip, trigger, trigger guard.
	Kit.bevel_box(root, "Grip", Vector3(0.032, 0.105, 0.046), Vector3(0, -0.042, 0.022), M["rubber"], 0.008, Vector3(-16, 0, 0))
	Kit.box(root, "GripStripe", Vector3(0.0335, 0.07, 0.008), Vector3(0, -0.045, 0.002), gold, Vector3(-16, 0, 0))
	Kit.box(root, "Trigger", Vector3(0.006, 0.024, 0.008), Vector3(0, -0.018, -0.022), M["steel"], Vector3(-10, 0, 0))
	Kit.box(root, "TriggerGuard", Vector3(0.010, 0.006, 0.06), Vector3(0, -0.034, -0.03), black)

	# Skeletal stock.
	Kit.bevel_box(root, "StockTop", Vector3(0.030, 0.024, 0.20), Vector3(0, 0.068, 0.16), black, 0.006)
	Kit.bevel_box(root, "StockBrace", Vector3(0.026, 0.020, 0.20), Vector3(0, 0.012, 0.165), black, 0.006, Vector3(-17, 0, 0))
	# Butt sits low, so at hip it stays below the bottom edge of the screen (it used to clip at the bottom-right).
	Kit.bevel_box(root, "ButtPad", Vector3(0.040, 0.10, 0.028), Vector3(0, 0.012, 0.27), M["rubber"], 0.008)
	Kit.box(root, "ButtGold", Vector3(0.042, 0.014, 0.03), Vector3(0, -0.040, 0.27), gold)
	for sx3: float in [-1.0, 1.0]:
		Kit.rarity_strip(root, tier, Vector3(0.004, 0.006, 0.14), Vector3(sx3 * 0.0158, 0.068, 0.16))

	# Reflex sight: gold frame, faint gold glass, emissive dot. Optic marker at the dot.
	Kit.bevel_box(root, "SightBase", Vector3(0.034, 0.012, 0.05), Vector3(0, 0.112, -0.035), black, 0.003)
	for sx2: float in [-1.0, 1.0]:
		Kit.box(root, "SightPost", Vector3(0.004, 0.04, 0.01), Vector3(sx2 * 0.017, 0.136, -0.045), gold)
	Kit.box(root, "SightHood", Vector3(0.038, 0.005, 0.014), Vector3(0, 0.158, -0.045), gold)
	Kit.box(root, "SightGlass", Vector3(0.030, 0.036, 0.002), Vector3(0, 0.137, -0.045), Kit.glass(Kit.COL_PLASMA, 0.12, 0.15))
	Kit.box(root, "SightDot", Vector3(0.0022, 0.0022, 0.001), Vector3(0, 0.137, -0.0465), Kit.emissive(Kit.COL_INK_RED, 6.0))
	Kit.marker(root, "Optic", Vector3(0, 0.137, -0.045))

	# Air Link antenna joke: whip antenna on the left side with a status LED. Angled out-left and back toward the
	# shooter so it stays in the left periphery when aiming instead of crossing the sight picture.
	Kit.cyl(root, "AntennaBase", 0.006, 0.014, Vector3(-0.034, 0.080, 0.045), black, "x", 10)
	var wdir := Vector3(-0.75, 0.45, 0.48).normalized()
	var wbase := Vector3(-0.040, 0.085, 0.050)
	var whip := Kit.cyl(root, "Antenna", 0.0018, 0.075, wbase + wdir * 0.0375, M["steel"], "y", 6)
	whip.basis = Basis(Quaternion(Vector3.UP, wdir))
	Kit.sphere(root, "AntennaTip", 0.0035, wbase + wdir * 0.077, Kit.emissive(Color(0.3, 1.0, 0.45), 3.0))
	Kit.label(root, "AirLink", "AIR LINK: CONNECTED", Vector3(-0.0326, 0.072, 0.02), Kit.emissive(Color(0.3, 1.0, 0.45), 1.5), 0.00035, 0.0003, Vector3(0, -90, 0), 32)
	# Draw-call diet: static parts merge per material; animated nodes are pivots or skipped by name.
	Kit.merge_meshes(root, "BodyMerged", false, PackedStringArray(["BarrelCore", "AntennaTip"]))
	var vring := root.get_node_or_null(^"VentRing") as Node3D
	if vring != null:
		Kit.merge_meshes(vring, "RingMerged")

	root.set_meta(&"vm_spin", IDLE_SPIN)
	# --- Gloved hands (trigger hand on the grip, support hand on the foregrip).
	Kit.glove_on(root, "GloveR", Vector3(0, -0.05, 0.024), Vector3(0, 0.961, -0.276), Vector3(0.35, -0.3, 1.0), 0.02)
	Kit.glove_on(root, "GloveL", Vector3(0, -0.008, -0.36), Vector3(0, 0.99, 0.139), Vector3(-0.63, -0.05, 0.78), 0.016, 0.9, true, 0.45)
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.19, -0.20, -0.43),
		"ads": Vector3(0.0, -0.137, -0.29),
		"ads_fov": -14.0,
		"sprint_rot": Vector3(-12.0, 40.0, 12.0),
	}


static func animate(model: Node3D, s: Dictionary, delta: float) -> void:
	var ring: Node3D = model.get_node_or_null(^"VentRing") as Node3D
	var firing: bool = bool(s.get("firing", false))
	var ft: float = clampf(float(s.get("fire_t", 1.0)), 0.0, 1.0)
	var target: float = FIRE_SPIN if (firing or ft < 0.25) else IDLE_SPIN
	var spin: float = float(model.get_meta(&"vm_spin", IDLE_SPIN))
	var rate: float = 9.0 if target > spin else 1.6   # spins up fast, coasts down slowly
	spin = lerpf(spin, target, 1.0 - exp(-rate * delta))
	model.set_meta(&"vm_spin", spin)
	if ring != null:
		ring.rotation.z = wrapf(ring.rotation.z + spin * delta, 0.0, TAU)
	var kick: float = (1.0 - ft) * (1.0 - ft)
	var bolt: Node3D = model.get_node_or_null(^"Bolt") as Node3D
	if bolt != null:
		bolt.position.z = -0.02 + 0.035 * kick
	# Plasma glow surges with fire/heat.
	var core: MeshInstance3D = model.get_node_or_null(^"BarrelCore") as MeshInstance3D
	if core != null and core.material_override is StandardMaterial3D:
		(core.material_override as StandardMaterial3D).emission_energy_multiplier = 2.4 + 5.0 * kick + 2.0 * clampf(float(s.get("heat", 0.0)), 0.0, 1.0)
	# Reload: the cell drops out and comes back.
	var mag: Node3D = model.get_node_or_null(^"Mag") as Node3D
	if mag != null:
		var rt: float = float(s.get("reload_t", -1.0))
		var drop: float = 0.0
		if rt >= 0.0 and rt <= 1.0:
			drop = sin(clampf(rt, 0.0, 1.0) * PI)
		mag.position = Vector3(0, -0.012 - 0.12 * drop, -0.135 + 0.02 * drop)
		mag.rotation_degrees.x = 8.0 + 25.0 * drop
	# Air Link LED blinks (it connects!).
	var tip: Node3D = model.get_node_or_null(^"AntennaTip") as Node3D
	if tip != null:
		var t: float = float(model.get_meta(&"vm_t", 0.0)) + delta
		model.set_meta(&"vm_t", t)
		tip.visible = fmod(t, 1.2) < 0.9
