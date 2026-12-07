extends RefCounted
## Viewmodel 16: Detour Wall (gadget, deploy). Owner: weapons worker H3.
## A gloved right hand gripping a mini orange traffic drum (reflective bands, black base, amber lamp that blinks)
## with a "DETOUR" sticker facing the player. fire_t drives an underhand toss -> hand drops -> new drum comes up.
## Children: "Body" (animated pivot) > "Drum" (hidden while thrown) > "Barrel" (WorldModels drum) + "Sticker",
## "GloveClosed", "GloveOpen"; "Muzzle" = drum centre.

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")
const WorldModels := preload("res://entities/weapons/viewmodels/WorldModels.gd")

const BODY_ROT := Vector3(-10.0, -12.0, -5.0)
const DRUM_SCALE := 0.21
const BACK_POS := Vector3(0.02, -0.05, 0.08)
const BACK_ROT := Vector3(-22.0, 4.0, 6.0)
const FWD_POS := Vector3(-0.04, 0.06, -0.17)
const FWD_ROT := Vector3(30.0, -6.0, -8.0)
const DOWN_POS := Vector3(0.02, -0.3, 0.02)


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "vm_detour_wall"
	var body := Kit.pivot(root, "Body")
	body.rotation_degrees = BODY_ROT
	# Mini drum: ~0.22 m tall, ~0.06 m radius at the grip. The hand grips its waist from the right.
	var r_mid := 0.27 * DRUM_SCALE
	var drum := Kit.pivot(body, "Drum", Vector3(-(r_mid + 0.004), 0.0, 0.0))
	var barrel := WorldModels.build_orange_barrel(false)
	barrel.name = "Barrel"
	barrel.scale = Vector3.ONE * DRUM_SCALE
	barrel.position = Vector3(0, -0.5 * DRUM_SCALE, 0)
	drum.add_child(barrel)
	# Viewmodel layer for the WorldModels parts (stamp_world put them on the world layer)
	Kit.stamp_viewmodel(barrel)
	# "DETOUR" sticker on the camera side, on the white band (band index 1 = orange at y .62 -> use a plate)
	var sticker_y := (0.62 - 0.5) * DRUM_SCALE
	var sz := 0.272 * DRUM_SCALE + 0.002
	Kit.box(drum, "Sticker", Vector3(0.07, 0.017, 0.002), Vector3(0.004, sticker_y, sz), Kit.mat(Color(0.08, 0.08, 0.08), 0.0, 0.6))
	Kit.label(drum, "StickerText", "DETOUR", Vector3(-0.003, sticker_y, sz + 0.0013), Kit.mat(Color(1.0, 0.62, 0.08), 0.0, 0.5), 0.00038, 0.0006, Vector3.ZERO, 32)
	Kit.prism(drum, "StickerArrow", Vector3(0.008, 0.01, 0.001), Vector3(0.032, sticker_y, sz + 0.0012), Kit.mat(Color(1.0, 0.62, 0.08), 0.0, 0.5), Vector3(0, 0, -90))
	# Rarity: band around the drum shoulder (+ a base ring at tier 3+)
	var shoulder_y := (0.86 - 0.5) * DRUM_SCALE
	var r_sh := 0.262 * DRUM_SCALE
	Kit.torus(drum, "RarityBand", r_sh, r_sh + 0.005, Vector3(0, shoulder_y, 0), Kit.rarity_material(tier), "y", 28)
	if tier >= 3:
		var base_y := (0.075 - 0.5) * DRUM_SCALE
		Kit.torus(drum, "RarityBase", 0.34 * DRUM_SCALE, 0.34 * DRUM_SCALE + 0.005, Vector3(0, base_y, 0), Kit.rarity_material(tier), "y", 28)
	Kit.marker(drum, "Muzzle", Vector3.ZERO)
	# Hand around the drum's waist
	var closed := Kit.glove(body, Vector3(0.0, -0.005, 0.0), Vector3(0, 0, -3.0), r_mid * 0.55, 1.0)
	closed.name = "GloveClosed"
	var opened := Kit.glove(body, Vector3(0.0, -0.005, 0.0), Vector3(-10.0, 0, -3.0), r_mid * 0.55, 0.0)
	opened.name = "GloveOpen"
	opened.visible = false
	root.set_meta(&"t", 0.0)
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.24, -0.17, -0.44),
		"ads": Vector3(0.16, -0.18, -0.38),
		"ads_fov": 0.0,
		"sprint_rot": Vector3(-18.0, 22.0, 8.0),
	}


## Underhand toss curve: returns [pos_offset, rot_offset_deg, item_held, hand_open].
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
	var th := _throw(float(s.get("fire_t", 1.0)))
	var bob := Vector3(0.0, sin(t * 1.7) * 0.003, 0.0)
	body.position = (th[0] as Vector3) + bob
	body.rotation_degrees = BODY_ROT + (th[1] as Vector3)
	var drum := body.get_node_or_null("Drum") as Node3D
	if drum != null:
		drum.visible = bool(th[2])
	var gc := body.get_node_or_null("GloveClosed") as Node3D
	var go := body.get_node_or_null("GloveOpen") as Node3D
	if gc != null:
		gc.visible = not bool(th[3])
	if go != null:
		go.visible = bool(th[3])
	# Amber lamp: slow on/off blink like a real barricade light
	var lamp := body.get_node_or_null("Drum/Barrel/Lamp") as MeshInstance3D
	if lamp != null:
		var on := fposmod(t * 1.25, 1.0) < 0.5
		var mm := lamp.material_override as StandardMaterial3D
		if mm != null:
			mm.emission_energy_multiplier = 4.5 if on else 0.4
