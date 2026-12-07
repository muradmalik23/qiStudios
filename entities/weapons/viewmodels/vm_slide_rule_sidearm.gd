extends RefCounted
## Slide-Rule Sidearm (GDD §1 #5): a dry clack, with brass slide-rule markings on the slide.
## "No batteries, no Wi-Fi, no excuses."  The slide carries a real log10 C-scale; the frame carries the D-scale,
## so every shot literally slides the rule. The rear sight is an analog needle gauge ("never needs batteries").
## Root faces -Z, origin at the grip. ~0.21 m long.

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")

const SLIDE_Y: float = 0.070
const SLIDE_Z: float = -0.058
const SLIDE_LEN: float = 0.20
const SIGHT_Y: float = 0.1005
const SCALE_LEN: float = 0.15


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "VM_slide_rule_sidearm"
	var M: Dictionary = Kit.std_materials()
	var brass: StandardMaterial3D = Kit.mat(Kit.COL_BRASS, 0.9, 0.3)
	var ink: StandardMaterial3D = Kit.mat(Color(0.05, 0.04, 0.03), 0.2, 0.6)
	var ivory: StandardMaterial3D = Kit.mat(Color(0.93, 0.90, 0.80), 0.0, 0.5)
	var frame_mat: StandardMaterial3D = Kit.mat(Color(0.13, 0.14, 0.16), 0.3, 0.55)
	var rare: StandardMaterial3D = Kit.rarity_material(tier)

	# --- Frame (fixed): dark polymer with an ivory D-scale insert on the left (camera-facing) side.
	Kit.bevel_box(root, "Frame", Vector3(0.030, 0.026, 0.185), Vector3(0, 0.040, -0.058), frame_mat, 0.006)
	Kit.bevel_box(root, "DustCover", Vector3(0.026, 0.016, 0.06), Vector3(0, 0.024, -0.12), frame_mat, 0.005)
	Kit.bevel_box(root, "DScaleBed", Vector3(0.0025, 0.014, SCALE_LEN + 0.012), Vector3(-0.0155, 0.042, -0.058), ivory, 0.0008)
	_scale(root, "D", Vector3(-0.0168, 0.042, -0.058 + SCALE_LEN * 0.5), ink, true)
	Kit.rarity_strip(root, tier, Vector3(0.0032, 0.003, 0.15), Vector3(-0.0152, 0.031, -0.058))
	Kit.rarity_strip(root, tier, Vector3(0.0032, 0.003, 0.15), Vector3(0.0152, 0.031, -0.058))

	# --- Slide (moves back on fire): gunmetal with a brass C-scale panel on its left face and on top.
	var slide := Kit.pivot(root, "Slide", Vector3(0, SLIDE_Y, SLIDE_Z))
	Kit.bevel_box(slide, "SlideBody", Vector3(0.032, 0.034, SLIDE_LEN), Vector3.ZERO, M["gunmetal"], 0.006)
	Kit.bevel_box(slide, "CScalePanel", Vector3(0.0025, 0.020, SCALE_LEN + 0.016), Vector3(-0.0165, 0.001, 0.0), brass, 0.0008)
	_scale(slide, "C", Vector3(-0.0179, 0.001, SCALE_LEN * 0.5), ink, false)
	Kit.label(slide, "Model", "LOG LOG DUPLEX DECITRIG", Vector3(0.0167, 0.004, 0.0), ink, 0.00028, 0.0003, Vector3(0, 90, 0), 32)
	Kit.bevel_box(slide, "TopBrass", Vector3(0.012, 0.003, SLIDE_LEN - 0.03), Vector3(0, 0.0175, 0.005), brass, 0.001)
	for g: int in 6:
		Kit.box(slide, "Serration", Vector3(0.0335, 0.022, 0.0025), Vector3(0, 0.0, 0.072 + g * 0.0045), M["black"])
	# Ejection port.
	Kit.box(slide, "Port", Vector3(0.012, 0.0015, 0.032), Vector3(0.006, 0.0172, -0.02), M["black"])
	# Cursor: glass window with a red hairline (the slide-rule "cursor"), riding on the slide.
	Kit.box(slide, "Cursor", Vector3(0.0035, 0.026, 0.016), Vector3(-0.0185, 0.0, -0.025), Kit.glass(Color(0.9, 0.95, 1.0), 0.22))
	Kit.box(slide, "Hairline", Vector3(0.0008, 0.026, 0.0008), Vector3(-0.0204, 0.0, -0.025), Kit.emissive(Kit.COL_INK_RED, 2.5))
	# Front sight post (brass, gold bead).
	Kit.box(slide, "FrontPost", Vector3(0.0035, 0.0135, 0.006), Vector3(0, 0.0235, -SLIDE_LEN * 0.5 + 0.008), brass)
	Kit.sphere(slide, "FrontBead", 0.0022, Vector3(0, SIGHT_Y - SLIDE_Y - 0.001, -SLIDE_LEN * 0.5 + 0.008), Kit.emissive(Kit.COL_RUSH_GOLD, 2.0))
	# Analog rear sight: brass bezel gauge on the back of the slide (ivory face, ink ticks, red needle), sitting just
	# BELOW the sight line so it never covers the target; a black U-notch on top of it is the actual rear sight.
	var gz: float = SLIDE_LEN * 0.5 + 0.004
	var gy: float = SIGHT_Y - SLIDE_Y - 0.0175
	Kit.cyl(slide, "GaugeBezel", 0.0125, 0.008, Vector3(0, gy, gz), brass, "z", 20)
	Kit.cyl(slide, "GaugeFace", 0.0105, 0.0084, Vector3(0, gy, gz), ivory, "z", 20)
	for t: int in 7:
		var a: float = deg_to_rad(-150.0 + t * 50.0) + PI * 0.5
		Kit.box(slide, "GaugeTick", Vector3(0.0009, 0.0026, 0.001), Vector3(cos(a) * 0.0088, gy + sin(a) * 0.0088, gz + 0.0043), ink).rotation = Vector3(0, 0, a - PI * 0.5)
	var needle := Kit.pivot(slide, "Needle", Vector3(0, gy, gz + 0.0046))
	Kit.box(needle, "NeedleBar", Vector3(0.0011, 0.0085, 0.0008), Vector3(0, 0.0042, 0), Kit.emissive(Kit.COL_INK_RED, 1.8))
	Kit.label(slide, "GaugeTxt", "NO BATT.", Vector3(0, gy - 0.0048, gz + 0.0044), ink, 0.0001, 0.0002, Vector3.ZERO, 32)
	# U-notch: bridge + two ears straddling the sight line (front bead sits in the gap).
	Kit.box(slide, "NotchBridge", Vector3(0.0145, 0.004, 0.006), Vector3(0, SIGHT_Y - SLIDE_Y - 0.006, gz - 0.001), M["black"])
	for sx: float in [-1.0, 1.0]:
		Kit.box(slide, "NotchEar", Vector3(0.0045, 0.0075, 0.006), Vector3(sx * 0.0047, SIGHT_Y - SLIDE_Y - 0.0005, gz - 0.001), M["black"])
	Kit.marker(root, "Optic", Vector3(0, SIGHT_Y, SLIDE_Z + gz))
	# --- Barrel tip, guide rod, muzzle.
	Kit.cyl(root, "BarrelTip", 0.0075, 0.012, Vector3(0, SLIDE_Y + 0.004, SLIDE_Z - SLIDE_LEN * 0.5 - 0.002), M["steel"], "z", 14)
	Kit.cyl(root, "Bore", 0.0045, 0.013, Vector3(0, SLIDE_Y + 0.004, SLIDE_Z - SLIDE_LEN * 0.5 - 0.002), M["black"], "z", 10)
	Kit.cyl(root, "GuideRod", 0.004, 0.01, Vector3(0, 0.038, -0.152), M["steel"], "z", 8)
	Kit.marker(root, "Muzzle", Vector3(0, SLIDE_Y + 0.004, SLIDE_Z - SLIDE_LEN * 0.5 - 0.012))

	# --- Grip with walnut panels, brass medallion, trigger + guard, magazine base.
	Kit.bevel_box(root, "Grip", Vector3(0.030, 0.105, 0.045), Vector3(0, -0.025, 0.018), frame_mat, 0.008, Vector3(-17, 0, 0))
	for sx2: float in [-1.0, 1.0]:
		Kit.bevel_box(root, "GripPanel", Vector3(0.003, 0.080, 0.036), Vector3(sx2 * 0.0158, -0.022, 0.017), M["wood"], 0.0012, Vector3(-17, 0, 0))
		Kit.cyl(root, "Medallion", 0.006, 0.0015, Vector3(sx2 * 0.0177, -0.012, 0.013), brass, "x", 14)
	Kit.bevel_box(root, "MagBase", Vector3(0.032, 0.010, 0.050), Vector3(0, -0.077, 0.034), brass, 0.002, Vector3(-17, 0, 0))
	Kit.box(root, "Trigger", Vector3(0.006, 0.020, 0.006), Vector3(0, 0.012, -0.018), brass, Vector3(-12, 0, 0))
	Kit.bevel_box(root, "TriggerGuard", Vector3(0.012, 0.007, 0.055), Vector3(0, -0.006, -0.03), frame_mat, 0.002)
	Kit.box(root, "GuardFront", Vector3(0.012, 0.03, 0.007), Vector3(0, 0.008, -0.056), frame_mat)
	# Rarity accent at the back of the slide (beaver-tail), faces the player.
	Kit.box(root, "Beavertail", Vector3(0.020, 0.0025, 0.012), Vector3(0, 0.0545, 0.040), rare)
	# Draw-call diet: the ~170 scale ticks/numbers and static slide/frame detail collapse to a handful of meshes.
	Kit.merge_meshes(slide.get_node(^"CScale") as Node3D, "Ink", true)
	Kit.merge_meshes(root.get_node(^"DScale") as Node3D, "Ink", true)
	Kit.merge_meshes(slide, "SlideMerged")
	Kit.merge_meshes(root, "FrameMerged")
	# --- Gloved trigger hand (one-handed sidearm).
	Kit.glove_on(root, "GloveR", Vector3(0, -0.02, 0.019), Vector3(0, 0.956, -0.292), Vector3(0.35, -0.3, 1.0), 0.018)
	return root


## Builds a log10 scale (ticks + numbers) laid along -Z from `origin` (which marks the "1" end, at +Z).
static func _scale(parent: Node3D, scale_name: String, origin: Vector3, ink: Material, numbers_below: bool) -> void:
	var holder := Kit.pivot(parent, scale_name + "Scale", origin)
	for n: int in range(10, 101):
		var v: float = float(n) / 10.0
		var x: float = log(v) / log(10.0) * SCALE_LEN
		var major: bool = n % 10 == 0
		var mid: bool = n % 5 == 0
		if not major and not mid and n > 50 and n % 2 == 1:
			continue
		var h: float = 0.0085 if major else (0.0058 if mid else 0.0035)
		var y: float = (0.0055 - h * 0.5) if numbers_below else (-0.0055 + h * 0.5)
		Kit.box(holder, "T", Vector3(0.0006, h, 0.00055), Vector3(0, y, -x), ink)
		if major:
			var label_y: float = -0.0045 if numbers_below else 0.0045
			Kit.label(holder, "N", str(n / 10), Vector3(-0.0003, label_y, -x), ink, 0.00011, 0.0002, Vector3(0, -90, 0), 32)


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.175, -0.175, -0.335),
		"ads": Vector3(0.0, -SIGHT_Y, -0.255),
		"ads_fov": -8.0,
		"sprint_rot": Vector3(-25.0, 25.0, 10.0),
	}


static func animate(model: Node3D, s: Dictionary, _delta: float) -> void:
	var ft: float = clampf(float(s.get("fire_t", 1.0)), 0.0, 1.0)
	var slide: Node3D = model.get_node_or_null(^"Slide") as Node3D
	# Fast blowback, slower return: the C-scale visibly slides against the D-scale.
	var back: float = 0.0
	if ft < 0.18:
		back = ft / 0.18
	elif ft < 0.6:
		back = 1.0 - (ft - 0.18) / 0.42
	var rt: float = float(s.get("reload_t", -1.0))
	if rt >= 0.0 and rt <= 1.0 and rt > 0.75:
		back = maxf(back, sin((rt - 0.75) / 0.25 * PI))  # rack the slide at the end of the reload
	if slide != null:
		slide.position.z = SLIDE_Z + 0.032 * back
	# Analog needle: reads `energy` (ammo fraction if the rig supplies it), wobbles on each shot.
	var needle: Node3D = model.get_node_or_null(^"Slide/Needle") as Node3D
	if needle != null:
		var e: float = clampf(float(s.get("energy", 1.0)), 0.0, 1.0)
		var wob: float = (1.0 - ft) * (1.0 - ft) * 0.6
		needle.rotation.z = deg_to_rad(120.0 - 240.0 * e) + wob
