extends RefCounted
## Tesla-Coil Arc Rifle, "Tesla Coil-umbus" (GDD §1 #4): crackling violet bolt, 60 Hz hum.
## Bakelite + brass Edwardian lab rifle: a violet tesla coil + toroid on top, a ceramic insulator barrel ending in
## spark-gap prongs, two Leyden jars as the fore-grip, and a glass battery gauge that tracks s.energy.
## "Nikola would be proud. Or sue. Possibly both."
## Root faces -Z, origin at the grip. ~0.86 m long.

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")

const BORE_Y: float = 0.058
const SIGHT_Y: float = 0.172
const TOROID_Y: float = 0.140
const COIL_Z: float = -0.165


const JAR_PATHS: Array[NodePath] = [^"JarCore0", ^"JarCore1"]


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "VM_tesla_arc_rifle"
	var M: Dictionary = Kit.std_materials()
	var bakelite: StandardMaterial3D = Kit.mat(Color(0.16, 0.085, 0.06), 0.1, 0.38)
	var brass: StandardMaterial3D = Kit.mat(Kit.COL_BRASS, 0.95, 0.26)
	var copper: StandardMaterial3D = Kit.mat(Kit.COL_COPPER, 0.95, 0.22)
	var ceramic: StandardMaterial3D = Kit.mat(Color(0.93, 0.92, 0.88), 0.0, 0.25)
	var violet: StandardMaterial3D = Kit.emissive(Kit.COL_TESLA, 2.2, 0.55)
	var toroid_mat: StandardMaterial3D = Kit.mat(Color(0.62, 0.52, 0.85), 0.95, 0.18)
	toroid_mat.emission_enabled = true
	toroid_mat.emission = Kit.COL_TESLA
	toroid_mat.emission_energy_multiplier = 0.4
	var rare: StandardMaterial3D = Kit.rarity_material(tier)

	# --- Receiver: bakelite body with brass trim and riveted plates.
	Kit.bevel_box(root, "Receiver", Vector3(0.060, 0.086, 0.28), Vector3(0, 0.050, -0.08), bakelite, 0.012)
	Kit.bevel_box(root, "TrimTop", Vector3(0.050, 0.008, 0.26), Vector3(0, 0.096, -0.08), brass, 0.003)
	Kit.bevel_box(root, "TrimLow", Vector3(0.062, 0.008, 0.24), Vector3(0, 0.012, -0.08), brass, 0.003)
	for sx: float in [-1.0, 1.0]:
		for rv: int in 5:
			Kit.sphere(root, "Rivet", 0.0028, Vector3(sx * 0.0302, 0.085, -0.19 + rv * 0.055), brass)
	Kit.label(root, "Name", "COIL-UMBUS  Mk.II", Vector3(-0.0306, 0.064, -0.10), brass, 0.00048, 0.0004, Vector3(0, -90, 0), 32)
	Kit.label(root, "Hz", "60 Hz   ~  DANGER  ~   HIGH VOLTAGE", Vector3(-0.0306, 0.022, -0.08), Kit.mat(Color(0.95, 0.8, 0.3), 0.3, 0.4), 0.00022, 0.0003, Vector3(0, -90, 0), 32)
	Kit.rarity_strip(root, tier, Vector3(0.004, 0.005, 0.24), Vector3(-0.026, 0.1015, -0.08))
	Kit.rarity_strip(root, tier, Vector3(0.004, 0.005, 0.24), Vector3(0.026, 0.1015, -0.08))

	# --- Battery gauge (left side, faces the player): glass tube, violet fill scaled by energy, brass end caps.
	Kit.cyl(root, "GaugeTube", 0.0085, 0.13, Vector3(-0.036, 0.046, -0.06), Kit.glass(Color(0.85, 0.85, 1.0), 0.25), "z", 14)
	var fill := Kit.pivot(root, "GaugeFill", Vector3(-0.036, 0.046, 0.002))
	Kit.cyl(fill, "Fill", 0.0062, 0.12, Vector3(0, 0, -0.06), Kit.emissive(Kit.COL_TESLA, 3.5, 0.6), "z", 10)
	for e: int in 2:
		Kit.cyl(root, "GaugeCap", 0.010, 0.010, Vector3(-0.036, 0.046, 0.008 - e * 0.136), brass, "z", 14)
	for t: int in 5:
		Kit.box(root, "GaugeTick", Vector3(0.0012, 0.006, 0.0012), Vector3(-0.0448, 0.054, -0.004 - t * 0.028), brass)
	Kit.label(root, "Charge", "CHARGE", Vector3(-0.0451, 0.034, -0.06), brass, 0.00022, 0.0002, Vector3(0, -90, 0), 32)

	# --- Tesla coil on top: brass base, copper secondary winding, violet toroid (glows when firing).
	var coil := Kit.pivot(root, "Coil", Vector3(0, 0.100, COIL_Z))
	Kit.cyl(coil, "Base", 0.022, 0.010, Vector3(0, 0.005, 0), brass, "y", 18)
	Kit.cyl(coil, "Secondary", 0.0115, 0.026, Vector3(0, 0.022, 0), copper, "y", 16)
	for w: int in 5:
		Kit.torus(coil, "Winding", 0.0108, 0.0128, Vector3(0, 0.012 + w * 0.0048, 0), Kit.mat(Kit.COL_COPPER.darkened(0.3), 0.9, 0.3), "y", 16)
	Kit.cyl(coil, "Neck", 0.004, 0.008, Vector3(0, 0.038, 0), brass, "y", 8)
	Kit.torus(coil, "Toroid", 0.010, 0.030, Vector3(0, TOROID_Y - 0.100, 0), toroid_mat, "y", 28)
	Kit.torus(coil, "ToroidGlow", 0.026, 0.0315, Vector3(0, TOROID_Y - 0.100, 0), violet, "y", 28)
	Kit.sphere(coil, "Spark", 0.004, Vector3(0, TOROID_Y - 0.094, 0), Kit.emissive(Color(0.9, 0.8, 1.0), 6.0))
	# Primary coil copper ring on the receiver top.
	Kit.torus(root, "Primary", 0.024, 0.029, Vector3(0, 0.101, COIL_Z), copper, "y", 24)

	# --- Raised sight rail above the coil: brass peep (Optic) at the rear, brass post at the front.
	for zz: float in [0.03, -0.31]:
		Kit.bevel_box(root, "SightRiser", Vector3(0.010, SIGHT_Y - 0.102, 0.012), Vector3(0, (SIGHT_Y + 0.098) * 0.5 - 0.004, zz), brass, 0.002)
	Kit.torus(root, "Peep", 0.0045, 0.0085, Vector3(0, SIGHT_Y, 0.03), brass, "z", 18)
	Kit.box(root, "FrontPost", Vector3(0.0035, 0.012, 0.004), Vector3(0, SIGHT_Y - 0.002, -0.31), brass)
	Kit.sphere(root, "FrontBead", 0.0024, Vector3(0, SIGHT_Y + 0.004, -0.31), Kit.emissive(Kit.COL_TESLA, 3.0))
	Kit.marker(root, "Optic", Vector3(0, SIGHT_Y, 0.03))

	# --- Barrel: copper rod through stacked ceramic insulator sheds, brass collars, spark-gap prongs.
	Kit.cyl(root, "Rod", 0.009, 0.30, Vector3(0, BORE_Y, -0.36), copper, "z", 12)
	for k: int in 7:
		var z: float = -0.245 - k * 0.032
		Kit.cyl(root, "Shed", 0.027 - (k % 2) * 0.004, 0.010, Vector3(0, BORE_Y, z), ceramic, "z", 20)
		Kit.cyl(root, "ShedCore", 0.017, 0.022, Vector3(0, BORE_Y, z - 0.016), ceramic, "z", 16)
	Kit.cyl(root, "CollarRear", 0.03, 0.014, Vector3(0, BORE_Y, -0.225), brass, "z", 20)
	Kit.cyl(root, "CollarFront", 0.026, 0.012, Vector3(0, BORE_Y, -0.475), brass, "z", 20)
	var gap := Kit.pivot(root, "SparkGap", Vector3(0, BORE_Y, -0.48))
	for p: int in 2:
		var sy: float = 1.0 if p == 0 else -1.0
		var prong := Kit.cyl(gap, "Prong", 0.0035, 0.06, Vector3(0, sy * 0.014, -0.028), copper, "z", 8)
		prong.rotation_degrees = Vector3(90.0 + sy * 18.0, 0, 0)
		Kit.sphere(gap, "ProngBall", 0.0055, Vector3(0, sy * 0.006, -0.058), brass)
	var arc := Kit.box(gap, "Arc", Vector3(0.0025, 0.012, 0.0025), Vector3(0, 0, -0.058), Kit.emissive(Color(0.85, 0.75, 1.0), 8.0))
	arc.visible = false
	Kit.marker(root, "Muzzle", Vector3(0, BORE_Y, -0.545))

	# --- Leyden jar fore-grip pair under the barrel (glass jars with copper foil, glow with charge).
	for j: int in 2:
		var jz: float = -0.25 - j * 0.05
		Kit.cyl(root, "JarGlass", 0.016, 0.06, Vector3(0, 0.0, jz), Kit.glass(Color(0.8, 0.85, 1.0), 0.3), "y", 16)
		Kit.cyl(root, "JarFoil", 0.0165, 0.032, Vector3(0, -0.012, jz), copper, "y", 16)
		Kit.cyl(root, "JarCore%d" % j, 0.008, 0.04, Vector3(0, 0.002, jz), Kit.emissive(Kit.COL_TESLA, 1.5, 0.5), "y", 10)
		Kit.cyl(root, "JarCap", 0.017, 0.006, Vector3(0, 0.032, jz), brass, "y", 16)
	Kit.bevel_box(root, "JarMount", Vector3(0.03, 0.012, 0.12), Vector3(0, 0.035, -0.275), bakelite, 0.004)

	# --- Walnut grip + stock with brass butt plate.
	Kit.bevel_box(root, "Grip", Vector3(0.034, 0.105, 0.05), Vector3(0, -0.038, 0.03), M["wood"], 0.01, Vector3(-18, 0, 0))
	Kit.box(root, "Trigger", Vector3(0.006, 0.024, 0.008), Vector3(0, -0.006, -0.012), brass, Vector3(-12, 0, 0))
	Kit.bevel_box(root, "TriggerGuard", Vector3(0.012, 0.008, 0.07), Vector3(0, -0.026, -0.022), brass, 0.003)
	Kit.bevel_box(root, "Stock", Vector3(0.042, 0.075, 0.23), Vector3(0, 0.03, 0.17), M["wood"], 0.014, Vector3(5, 0, 0))
	Kit.bevel_box(root, "ButtPlate", Vector3(0.046, 0.09, 0.012), Vector3(0, 0.022, 0.288), brass, 0.004, Vector3(5, 0, 0))
	Kit.box(root, "StockInlay", Vector3(0.0425, 0.006, 0.14), Vector3(0, 0.03, 0.17), rare, Vector3(5, 0, 0))
	# Draw-call diet: static parts merge per material; animated nodes are skipped by name.
	var keep := PackedStringArray(["JarCore0", "JarCore1", "GaugeFill", "Toroid", "ToroidGlow", "Spark", "Arc"])
	Kit.merge_meshes(gap, "GapMerged", false, keep)
	Kit.merge_meshes(coil, "CoilMerged", false, keep)
	Kit.merge_meshes(root, "BodyMerged", false, keep)
	# --- Gloved hands (trigger hand on the grip, support hand on the front Leyden jar).
	Kit.glove_on(root, "GloveR", Vector3(0, -0.042, 0.031), Vector3(0, 0.951, -0.309), Vector3(0.35, -0.3, 1.0), 0.021)
	Kit.glove_on(root, "GloveL", Vector3(0, -0.004, -0.30), Vector3(0, 1, 0), Vector3(-0.6, -0.05, 0.8), 0.017, 0.9, true, 0.45)
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.20, -0.22, -0.43),
		"ads": Vector3(0.0, -SIGHT_Y, -0.22),
		"ads_fov": -12.0,
		"sprint_rot": Vector3(-12.0, 40.0, 12.0),
	}


static func animate(model: Node3D, s: Dictionary, delta: float) -> void:
	var firing: bool = bool(s.get("firing", false))
	var ft: float = clampf(float(s.get("fire_t", 1.0)), 0.0, 1.0)
	var e: float = clampf(float(s.get("energy", 1.0)), 0.0, 1.0)
	var t: float = float(model.get_meta(&"vm_t", 0.0)) + delta
	model.set_meta(&"vm_t", t)
	var hot: float = 1.0 if firing else (1.0 - ft) * (1.0 - ft)
	# Crackle: cheap deterministic flicker (no RNG allocations).
	var crackle: float = 0.5 + 0.5 * sin(t * 97.0) * sin(t * 61.0 + 1.3)
	var hum: float = 0.5 + 0.5 * sin(t * TAU * 2.0)
	# Discharge flare: sharp pop right after each shot (fire_t 0→1), on top of the sustained 'hot' glow.
	var pop: float = (1.0 - ft) * (1.0 - ft) * (1.0 - ft)
	var flare: float = maxf(pop, 0.6 * hot)
	var glow: MeshInstance3D = model.get_node_or_null(^"Coil/ToroidGlow") as MeshInstance3D
	if glow != null:
		glow.scale = Vector3.ONE * (1.0 + 0.35 * flare)
		if glow.material_override is StandardMaterial3D:
			(glow.material_override as StandardMaterial3D).emission_energy_multiplier = 1.2 + 0.6 * hum * e + hot * (4.0 + 6.0 * crackle) + 10.0 * pop
	var toroid: MeshInstance3D = model.get_node_or_null(^"Coil/Toroid") as MeshInstance3D
	if toroid != null:
		toroid.scale = Vector3.ONE * (1.0 + 0.18 * flare)
		if toroid.material_override is StandardMaterial3D:
			(toroid.material_override as StandardMaterial3D).emission_energy_multiplier = 0.3 + hot * 2.5 * crackle + 6.0 * pop
	var spark: Node3D = model.get_node_or_null(^"Coil/Spark") as Node3D
	if spark != null:
		spark.visible = pop > 0.05 or (hot > 0.2 and crackle > 0.35)
		spark.scale = Vector3.ONE * (1.0 + 1.5 * crackle * hot + 4.0 * pop)
	var arc: Node3D = model.get_node_or_null(^"SparkGap/Arc") as Node3D
	if arc != null:
		arc.visible = hot > 0.15 and crackle > 0.25
		arc.rotation.z = sin(t * 53.0) * 0.6
	# Battery gauge fill tracks energy.
	var fill: Node3D = model.get_node_or_null(^"GaugeFill") as Node3D
	if fill != null:
		fill.scale = Vector3(1.0, 1.0, maxf(0.02, e))
	for j: int in 2:
		var jar: MeshInstance3D = model.get_node_or_null(JAR_PATHS[j]) as MeshInstance3D
		if jar != null and jar.material_override is StandardMaterial3D:
			(jar.material_override as StandardMaterial3D).emission_energy_multiplier = 0.4 + 2.0 * e + hot * 3.0 * crackle
