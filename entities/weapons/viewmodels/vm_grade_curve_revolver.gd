extends RefCounted
## Grade-Curve Revolver (GDD §1 #6): heavy boom; the curve shot stamps a red-ink "A+".
## Heavy six-gun: the cylinder indexes 60° per shot, the 6th chamber is ringed in red and marked "A+",
## red-ink accents (grading-pen front sight, red-pen strokes on the grip). Cylinder swings out on reload.
## "Five shots of hope, one shot of grace."
## Root faces -Z, origin at the grip. ~0.33 m long.

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")

const AXIS_Y: float = 0.052        # cylinder axis
const BORE_Y: float = 0.072        # top chamber / barrel axis
const CHAMBER_R: float = BORE_Y - AXIS_Y
const SIGHT_Y: float = 0.103
const CYL_Z: float = -0.045
const CRANE_POS := Vector3(-0.004, 0.030, CYL_Z)


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "VM_grade_curve_revolver"
	var M: Dictionary = Kit.std_materials()
	var blued: StandardMaterial3D = Kit.mat(Color(0.16, 0.17, 0.20), 0.85, 0.3)
	var steel: StandardMaterial3D = Kit.mat(Color(0.62, 0.64, 0.67), 0.92, 0.22)
	var ink: StandardMaterial3D = Kit.emissive(Kit.COL_INK_RED, 1.2, 0.8)
	var ink_flat: StandardMaterial3D = Kit.mat(Kit.COL_INK_RED, 0.1, 0.45)
	var rare: StandardMaterial3D = Kit.rarity_material(tier)

	# --- Frame: heavy blued steel, top strap, recoil shield.
	Kit.bevel_box(root, "Frame", Vector3(0.034, 0.050, 0.075), Vector3(0, 0.045, -0.040), blued, 0.007)
	Kit.bevel_box(root, "TopStrap", Vector3(0.026, 0.012, 0.085), Vector3(0, 0.093, -0.045), blued, 0.004)
	Kit.bevel_box(root, "RecoilShield", Vector3(0.034, 0.058, 0.016), Vector3(0, 0.060, -0.003), blued, 0.005)
	Kit.bevel_box(root, "FrameFront", Vector3(0.030, 0.030, 0.02), Vector3(0, 0.040, -0.086), blued, 0.004)
	Kit.label(root, "Stamp", "GRADE-CURVE  .A+", Vector3(-0.0171, 0.037, -0.04), Kit.mat(Kit.COL_STEEL, 0.8, 0.3), 0.00026, 0.0003, Vector3(0, -90, 0), 32)

	# --- Cylinder on a crane (swings out to the left on reload). Spins 60° per shot.
	var crane := Kit.pivot(root, "Crane", CRANE_POS)
	var cyl := Kit.pivot(crane, "Cylinder", Vector3(0, AXIS_Y, CYL_Z) - CRANE_POS)
	Kit.cyl(cyl, "Body", 0.0285, 0.052, Vector3.ZERO, steel, "z", 24)
	Kit.cyl(cyl, "Ratchet", 0.012, 0.056, Vector3.ZERO, blued, "z", 12)
	for i: int in 6:
		# Chamber i sits at angle 90° + i*60° (chamber 0 starts at the top, under the barrel).
		var a: float = PI * 0.5 + TAU * float(i) / 6.0
		var cp := Vector3(cos(a) * CHAMBER_R, sin(a) * CHAMBER_R, 0)
		Kit.cyl(cyl, "Chamber%d" % i, 0.0072, 0.054, cp, M["black"], "z", 12)
		# Flutes between chambers.
		var fa: float = a + TAU / 12.0
		var flute := Kit.box(cyl, "Flute", Vector3(0.006, 0.004, 0.036), Vector3(cos(fa) * 0.0275, sin(fa) * 0.0275, -0.002), blued)
		flute.rotation = Vector3(0, 0, fa + PI * 0.5)
		if i == 5:
			# The curve chamber: red ink ring front + back, "A+" on the outside.
			Kit.torus(cyl, "CurveRingRear", 0.0072, 0.0095, cp + Vector3(0, 0, 0.0265), ink, "z", 16)
			Kit.torus(cyl, "CurveRingFront", 0.0072, 0.0095, cp + Vector3(0, 0, -0.0265), ink, "z", 16)
			var la := a
			var lbl := Kit.label(cyl, "APlus", "A+", Vector3(cos(la) * 0.0287, sin(la) * 0.0287, 0.004), ink_flat, 0.00042, 0.0006, Vector3.ZERO, 40)
			# Face outward from the axis: TextMesh faces +Z; rotate so +Z points radially outward.
			lbl.basis = Basis.looking_at(Vector3(-cos(la), -sin(la), 0), Vector3(-sin(la), cos(la), 0))  # baseline along the barrel axis
		else:
			var lbl2 := Kit.label(cyl, "ChamberNo%d" % i, str(i + 1), Vector3(cos(a) * 0.0287, sin(a) * 0.0287, 0.006), Kit.mat(Color(0.2, 0.2, 0.22), 0.6, 0.4), 0.0003, 0.0004, Vector3.ZERO, 32)
			lbl2.basis = Basis.looking_at(Vector3(-cos(a), -sin(a), 0), Vector3(-sin(a), cos(a), 0))
	Kit.torus(cyl, "RarityRing", 0.026, 0.029, Vector3(0, 0, -0.027), rare, "z", 24)

	# --- Barrel: full-length underlug, round barrel, vent rib with red ink stripe, red grading-pen front sight.
	Kit.bevel_box(root, "Underlug", Vector3(0.022, 0.026, 0.14), Vector3(0, 0.054, -0.165), blued, 0.006)
	Kit.cyl(root, "Barrel", 0.0125, 0.15, Vector3(0, BORE_Y, -0.17), blued, "z", 18)
	Kit.bevel_box(root, "VentRib", Vector3(0.012, 0.010, 0.15), Vector3(0, BORE_Y + 0.0145, -0.17), blued, 0.002)
	for v: int in 5:
		Kit.box(root, "RibPort", Vector3(0.0125, 0.004, 0.008), Vector3(0, BORE_Y + 0.0195, -0.115 - v * 0.025), M["black"])
	Kit.box(root, "InkStripe", Vector3(0.0028, 0.0012, 0.14), Vector3(0, BORE_Y + 0.0198, -0.17), ink)
	for sx: float in [-1.0, 1.0]:
		Kit.rarity_strip(root, tier, Vector3(0.002, 0.004, 0.12), Vector3(sx * 0.0112, 0.054, -0.165))
	Kit.cyl(root, "Crown", 0.0135, 0.01, Vector3(0, BORE_Y, -0.245), steel, "z", 18)
	Kit.cyl(root, "Bore", 0.0062, 0.012, Vector3(0, BORE_Y, -0.246), M["black"], "z", 12)
	Kit.label(root, "Barrel", "5 SHOTS OF HOPE  //  1 OF GRACE", Vector3(-0.0112, 0.054, -0.165), Kit.mat(Kit.COL_STEEL, 0.8, 0.3), 0.00019, 0.0002, Vector3(0, -90, 0), 32)
	# Front sight: a red grading pen cap with a white clip.
	Kit.cyl(root, "PenCap", 0.0032, 0.018, Vector3(0, SIGHT_Y - 0.009, -0.232), ink_flat, "y", 10)
	Kit.sphere(root, "PenTip", 0.0032, Vector3(0, SIGHT_Y, -0.232), ink)
	Kit.box(root, "PenClip", Vector3(0.0012, 0.014, 0.003), Vector3(0, SIGHT_Y - 0.009, -0.228), Kit.mat(Color(0.9, 0.9, 0.9), 0.8, 0.3))
	Kit.marker(root, "Muzzle", Vector3(0, BORE_Y, -0.255))

	# --- Rear sight notch in the top strap + hammer.
	for sx2: float in [-1.0, 1.0]:
		Kit.box(root, "Notch", Vector3(0.007, 0.008, 0.008), Vector3(sx2 * 0.0065, SIGHT_Y - 0.004, -0.008), blued)
	Kit.marker(root, "Optic", Vector3(0, SIGHT_Y, -0.008))
	var hammer := Kit.pivot(root, "Hammer", Vector3(0, 0.075, 0.006))
	Kit.bevel_box(hammer, "HammerBody", Vector3(0.008, 0.026, 0.012), Vector3(0, 0.008, 0.004), steel, 0.002, Vector3(-20, 0, 0))
	Kit.box(hammer, "Spur", Vector3(0.012, 0.004, 0.014), Vector3(0, 0.02, 0.012), steel, Vector3(-30, 0, 0))

	# --- Trigger + guard.
	Kit.box(root, "Trigger", Vector3(0.006, 0.02, 0.007), Vector3(0, 0.012, -0.03), steel, Vector3(-14, 0, 0))
	Kit.bevel_box(root, "TriggerGuard", Vector3(0.010, 0.006, 0.05), Vector3(0, -0.006, -0.03), blued, 0.002)
	Kit.box(root, "GuardFront", Vector3(0.010, 0.026, 0.006), Vector3(0, 0.008, -0.054), blued)

	# --- Grip: walnut, red-pen strokes ("graded"), brass escutcheon, flared butt.
	Kit.bevel_box(root, "GripCore", Vector3(0.026, 0.10, 0.040), Vector3(0, -0.012, 0.022), blued, 0.006, Vector3(-22, 0, 0))
	for sx3: float in [-1.0, 1.0]:
		Kit.bevel_box(root, "GripPanel", Vector3(0.006, 0.092, 0.044), Vector3(sx3 * 0.0145, -0.014, 0.024), M["wood"], 0.002, Vector3(-22, 0, 0))
		Kit.cyl(root, "Escutcheon", 0.004, 0.002, Vector3(sx3 * 0.0178, -0.012, 0.022), M["brass"], "x", 12)
	Kit.box(root, "RedStroke1", Vector3(0.0012, 0.016, 0.0028), Vector3(-0.0179, -0.0284, 0.0134), ink_flat, Vector3(-35, 0, 0))  # red-pen check mark
	Kit.box(root, "RedStroke2", Vector3(0.0012, 0.034, 0.0028), Vector3(-0.0179, -0.0203, 0.0265), ink_flat, Vector3(30, 0, 0))
	Kit.bevel_box(root, "Butt", Vector3(0.028, 0.014, 0.05), Vector3(0, -0.062, 0.044), blued, 0.004, Vector3(-22, 0, 0))
	Kit.box(root, "ButtRarity", Vector3(0.029, 0.004, 0.04), Vector3(0, -0.055, 0.042), rare, Vector3(-22, 0, 0))
	# Draw-call diet: merge static parts per material (Cylinder/Crane/Hammer pivots keep their own meshes).
	Kit.merge_meshes(cyl, "CylMerged")
	Kit.merge_meshes(root, "BodyMerged")
	root.set_meta(&"vm_cyl_angle", 0.0)
	root.set_meta(&"vm_shots", 0)
	root.set_meta(&"vm_last_ft", 1.0)
	# --- Gloved trigger hand (one-handed revolver).
	Kit.glove_on(root, "GloveR", Vector3(0, -0.018, 0.024), Vector3(0, 0.927, -0.375), Vector3(0.35, -0.3, 1.0), 0.019)
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.175, -0.18, -0.36),
		"ads": Vector3(0.0, -SIGHT_Y, -0.30),
		"ads_fov": -10.0,
		"sprint_rot": Vector3(-28.0, 22.0, 12.0),
	}


## s.chamber (optional, 0..5 = index of the NEXT chamber to fire) wins; otherwise shots are counted from fire_t resets.
static func animate(model: Node3D, s: Dictionary, delta: float) -> void:
	var ft: float = clampf(float(s.get("fire_t", 1.0)), 0.0, 1.0)
	var last_ft: float = float(model.get_meta(&"vm_last_ft", 1.0))
	var shots: int = int(model.get_meta(&"vm_shots", 0))
	var rt: float = float(s.get("reload_t", -1.0))
	if ft < last_ft - 0.2:
		shots += 1
	if rt >= 0.0 and rt <= 1.0 and rt > 0.5:
		shots = 0
	model.set_meta(&"vm_last_ft", ft)
	model.set_meta(&"vm_shots", shots)
	var idx: int = shots % 6
	# Prefer rig state: the chamber is rounds fired from the cylinder (mag_size - mag), so it resets on reload and
	# stays right with single-round reloads. Otherwise fall back to the rig's shot counter, then to the fire_t-reset count.
	if s.has("chamber"):
		idx = int(s["chamber"]) % 6
	elif s.has("mag") and s.has("mag_size"):
		idx = posmod(int(s["mag_size"]) - int(s["mag"]), 6)
	elif s.has("shots"):
		idx = posmod(int(s["shots"]), 6)
	# Chamber idx must end up at the top: rotate by -idx*60° (chamber i sits at 90°+i*60°).
	var target: float = -TAU * float(idx) / 6.0
	var ang: float = float(model.get_meta(&"vm_cyl_angle", 0.0))
	ang = lerp_angle(ang, target, 1.0 - exp(-22.0 * delta))
	model.set_meta(&"vm_cyl_angle", ang)
	var cyl: Node3D = model.get_node_or_null(^"Crane/Cylinder") as Node3D
	if cyl != null:
		cyl.rotation.z = ang
	# Hammer: snaps forward on fire, re-cocks.
	var hammer: Node3D = model.get_node_or_null(^"Hammer") as Node3D
	if hammer != null:
		var cock: float = clampf((ft - 0.1) / 0.5, 0.0, 1.0)
		hammer.rotation.x = deg_to_rad(-28.0 * cock)
	# Reload: crane swings the cylinder out to the left, then back.
	var crane: Node3D = model.get_node_or_null(^"Crane") as Node3D
	if crane != null:
		var swing: float = 0.0
		if rt >= 0.0 and rt <= 1.0:
			swing = clampf(minf(rt / 0.15, (1.0 - rt) / 0.15), 0.0, 1.0)
		crane.rotation.z = deg_to_rad(75.0 * swing)
