extends RefCounted
## Viewmodel 14: Textbook Grenade (gadget, throw). Owner: weapons worker H3.
## A gloved right hand gripping the fore-edge of a thick navy MA 26100 "CALCULUS III" hardcover: gold title band,
## formulas on the cover, neon sticky tabs poking out of the pages and a rarity-coloured bookmark ribbon.
## fire_t drives a cock-back -> overhand throw -> hand drops -> new book comes up.
## Children: "Body" (animated pivot) > "Book" (hidden while thrown), "GloveClosed", "GloveOpen"; "Muzzle" = book centre.

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")
const WorldModels := preload("res://entities/weapons/viewmodels/WorldModels.gd")

const BODY_ROT := Vector3(-14.0, -24.0, -6.0)
const BOOK_SCALE := 0.82
const BACK_POS := Vector3(0.03, 0.06, 0.07)
const BACK_ROT := Vector3(28.0, 6.0, 14.0)
const FWD_POS := Vector3(-0.05, 0.03, -0.16)
const FWD_ROT := Vector3(-48.0, -6.0, -10.0)
const DOWN_POS := Vector3(0.02, -0.3, 0.02)


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "vm_textbook_grenade"
	var body := Kit.pivot(root, "Body")
	body.rotation_degrees = BODY_ROT
	# Book: flat helper rotated +90 about X so the cover faces the camera (+Z) with the title at the top.
	# Its fore-edge (sticky tabs) sits at the grip (origin), the spine out to the left.
	var book := Kit.pivot(body, "Book", Vector3(-0.13 * BOOK_SCALE, 0.0, 0.0))
	var art := Kit.pivot(book, "Art")
	art.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	art.scale = Vector3.ONE * BOOK_SCALE
	WorldModels._add_textbook_parts(art)
	# Rarity: bookmark ribbon tucked into the top edge with a short flat tail out of the bottom, plus a spine stripe at tier 3+
	# (flat 16 mm ribbon, short tail: a long thin tail read as a rod piercing the book at hip)
	var ribbon_x := 0.03
	Kit.rarity_strip(book, tier, Vector3(0.016, 0.018, 0.002), Vector3(ribbon_x, 0.21 * BOOK_SCALE * 0.5 + 0.007, 0.0))
	Kit.rarity_strip(book, tier, Vector3(0.016, 0.03, 0.002), Vector3(ribbon_x + 0.003, -0.21 * BOOK_SCALE * 0.5 - 0.013, 0.002), Vector3(0, 0, -8.0))
	if tier >= 3:
		Kit.rarity_strip(book, tier, Vector3(0.004, 0.17, 0.055 * BOOK_SCALE), Vector3(-0.26 * BOOK_SCALE * 0.5 - 0.002, 0.0, 0.0))
		Kit.rarity_strip(book, tier, Vector3(0.2 * BOOK_SCALE, 0.004, 0.002), Vector3(0.0, 0.075, 0.033 * BOOK_SCALE + 0.001))
	Kit.marker(book, "Muzzle", Vector3.ZERO)
	# Hand on the fore-edge: thumb on the cover, fingers behind the back cover
	var r := 0.065 * BOOK_SCALE * 0.5
	var closed := Kit.glove(body, Vector3(0.004, -0.01, 0.0), Vector3(0, 0, -4.0), r, 1.0)
	closed.name = "GloveClosed"
	var opened := Kit.glove(body, Vector3(0.004, -0.01, 0.0), Vector3(-10.0, 0, -4.0), r, 0.0)
	opened.name = "GloveOpen"
	opened.visible = false
	root.set_meta(&"t", 0.0)
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.23, -0.17, -0.43),
		"ads": Vector3(0.16, -0.2, -0.36),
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
	var th := _throw(float(s.get("fire_t", 1.0)))
	var bob := Vector3(0.0, sin(t * 1.7) * 0.003, 0.0)
	body.position = (th[0] as Vector3) + bob
	body.rotation_degrees = BODY_ROT + (th[1] as Vector3)
	var book := body.get_node_or_null("Book") as Node3D
	if book != null:
		book.visible = bool(th[2])
	var gc := body.get_node_or_null("GloveClosed") as Node3D
	var go := body.get_node_or_null("GloveOpen") as Node3D
	if gc != null:
		gc.visible = not bool(th[3])
	if go != null:
		go.visible = bool(th[3])
