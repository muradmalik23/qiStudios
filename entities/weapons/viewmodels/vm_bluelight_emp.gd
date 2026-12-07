extends RefCounted
## Viewmodel 15: Blue-Light EMP (gadget, throw). Owner: weapons worker H3.
## A gloved right hand pinching the rim of a campus emergency-callbox puck: silver body, callbox-blue band,
## "EMERGENCY" plate, red call button on top and a big blue strobe dome that blinks (faster as it is wound up).
## fire_t drives a cock-back -> throw -> hand drops -> new puck comes up.
## Children: "Body" (animated pivot) > "Puck" (hidden while thrown) > "Tilt" > "Spin" > puck parts incl. "Strobe",
## "GloveClosed", "GloveOpen"; "Muzzle" = puck centre.

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")
const WorldModels := preload("res://entities/weapons/viewmodels/WorldModels.gd")

const BODY_ROT := Vector3(-8.0, -20.0, -4.0)
const BACK_POS := Vector3(0.03, 0.06, 0.07)
const BACK_ROT := Vector3(28.0, 6.0, 14.0)
const FWD_POS := Vector3(-0.05, 0.03, -0.16)
const FWD_ROT := Vector3(-48.0, -6.0, -10.0)
const DOWN_POS := Vector3(0.02, -0.3, 0.02)
const PUCK_R := 0.075
const TILT_DEG := 32.0   # dome toward the camera, but shallow enough that the EMERGENCY side plate shows
const STROBE_ON := 9.0
const STROBE_OFF := 1.0


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "vm_bluelight_emp"
	var body := Kit.pivot(root, "Body")
	body.rotation_degrees = BODY_ROT
	# Puck stands nearly on edge, dome toward the camera; its right rim is in the hand.
	var puck := Kit.pivot(body, "Puck", Vector3(-PUCK_R + 0.006, 0.0, 0.0))
	var tilt := Kit.pivot(puck, "Tilt")
	tilt.rotation_degrees = Vector3(TILT_DEG, 0.0, 0.0)
	var spin := Kit.pivot(tilt, "Spin")
	# Spin 0: the "EMERGENCY" plate (+Z) faces the camera at hip; the red call button sits under the thumb (+X).
	spin.rotation_degrees = Vector3.ZERO
	var strobe := WorldModels._add_puck_parts(spin, false)
	strobe.set_meta(&"base_scale", strobe.scale)
	# Additive flare shell around the dome: only visible on a strobe blink, so the pulse reads without bloom.
	var flare_mat := StandardMaterial3D.new()
	flare_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flare_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flare_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flare_mat.albedo_color = Color(Kit.COL_EMP_BLUE.r, Kit.COL_EMP_BLUE.g, Kit.COL_EMP_BLUE.b, 0.55)
	flare_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var flare := Kit.sphere(spin, "Flare", 0.058, Vector3(0, 0.026, 0), flare_mat, Vector3(1.0, 0.8, 1.0))
	flare.visible = false
	# Rarity: ring around the dome seat (+ a second band on the body at tier 3+)
	Kit.torus(spin, "RarityRing", 0.0625, 0.0675, Vector3(0, 0.025, 0), Kit.rarity_material(tier), "y", 28)
	if tier >= 3:
		Kit.torus(spin, "RarityBand", 0.0745, 0.0785, Vector3(0, -0.02, 0), Kit.rarity_material(tier), "y", 28)
	Kit.marker(puck, "Muzzle", Vector3.ZERO)
	# Hand pinching the right rim: thumb on the dome side, fingers behind the rubber foot
	var closed := Kit.glove(body, Vector3(0.0, -0.012, -0.004), Vector3(0, 0, -6.0), 0.022, 1.0)
	closed.name = "GloveClosed"
	var opened := Kit.glove(body, Vector3(0.0, -0.012, -0.004), Vector3(-10.0, 0, -6.0), 0.022, 0.0)
	opened.name = "GloveOpen"
	opened.visible = false
	root.set_meta(&"t", 0.0)
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.23, -0.17, -0.42),
		"ads": Vector3(0.15, -0.19, -0.35),
		"ads_fov": 0.0,
		"sprint_rot": Vector3(-18.0, 22.0, 8.0),
	}


## Shared throw curve: returns [pos_offset, rot_offset_deg, item_held, hand_open].
static func _throw(fire_t: float) -> Array:
	var f := clampf(fire_t, 0.0, 1.0)
	if f >= 1.0:
		return [Vector3.ZERO, Vector3.ZERO, true, false]
	if f < 0.15:
		var a := smoothstep(0.0, 1.0, f / 0.15)
		return [BACK_POS * a, BACK_ROT * a, true, false]
	if f < 0.32:
		var a := (f - 0.15) / 0.17
		var e := a * a
		return [BACK_POS.lerp(FWD_POS, e), BACK_ROT.lerp(FWD_ROT, e), a < 0.65, a >= 0.65]
	if f < 0.6:
		var a := smoothstep(0.0, 1.0, (f - 0.32) / 0.28)
		return [FWD_POS.lerp(DOWN_POS, a), FWD_ROT.lerp(Vector3(10.0, 0, 0), a), false, true]
	var a := (f - 0.6) / 0.4
	var e := 1.0 - (1.0 - a) * (1.0 - a)
	return [DOWN_POS.lerp(Vector3.ZERO, e), Vector3(10.0, 0, 0).lerp(Vector3.ZERO, e), true, false]


static func animate(model: Node3D, s: Dictionary, delta: float) -> void:
	if model == null:
		return
	var body := model.get_node_or_null("Body") as Node3D
	if body == null:
		return
	var t: float = float(model.get_meta(&"t", 0.0)) + delta
	model.set_meta(&"t", t)
	var fire_t: float = float(s.get("fire_t", 1.0))
	var th := _throw(fire_t)
	var bob := Vector3(0.0, sin(t * 1.7) * 0.003, 0.0)
	body.position = (th[0] as Vector3) + bob
	body.rotation_degrees = BODY_ROT + (th[1] as Vector3)
	var puck := body.get_node_or_null("Puck") as Node3D
	if puck != null:
		puck.visible = bool(th[2])
	var gc := body.get_node_or_null("GloveClosed") as Node3D
	var go := body.get_node_or_null("GloveOpen") as Node3D
	if gc != null:
		gc.visible = not bool(th[3])
	if go != null:
		go.visible = bool(th[3])
	# Strobe: double-flash police pattern; armed (charge / wind-up) flashes faster and brighter
	var strobe := body.get_node_or_null("Puck/Tilt/Spin/Strobe") as MeshInstance3D
	if strobe != null:
		var armed := clampf(float(s.get("charge", 0.0)), 0.0, 1.0)
		if fire_t < 0.32:
			armed = 1.0
		var rate := lerpf(1.4, 4.0, armed)
		var ph := fposmod(t * rate, 1.0)
		var on := ph < 0.12 or (ph > 0.22 and ph < 0.34)
		var mm := strobe.material_override as StandardMaterial3D
		if mm != null:
			mm.emission_energy_multiplier = (STROBE_ON + 3.0 * armed) if on else STROBE_OFF
		var bs: Vector3 = strobe.get_meta(&"base_scale", Vector3.ONE)
		strobe.scale = bs * (1.06 if on else 1.0)
		var flare := body.get_node_or_null("Puck/Tilt/Spin/Flare") as Node3D
		if flare != null:
			flare.visible = on
