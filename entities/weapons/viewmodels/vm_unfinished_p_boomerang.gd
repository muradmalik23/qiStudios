extends RefCounted
## Viewmodel 12: Unfinished-P Boomerang (melee/throw). Owner: weapons worker H3.
## The limestone block "P" (gold rim) held by its stem. Hidden while in flight (s.in_flight), with an open hand
## waiting for the catch; pops back with a springy scale-in on the catch.
## Children: "Arm" (animated pivot) > "P" (the letter), "GloveClosed", "GloveOpen"; "Muzzle" at the letter centre.

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")
const WorldModels := preload("res://entities/weapons/viewmodels/WorldModels.gd")

const P_SCALE := 0.62
const P_BASE_POS := Vector3(0.082 * P_SCALE, 0.11 * P_SCALE, 0.0)
const P_BASE_ROT := Vector3(4.0, -28.0, 8.0)


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "vm_unfinished_p_boomerang"
	var arm := Kit.pivot(root, "Arm")
	var p := Kit.pivot(arm, "P")
	# The letter is built around its own centre; offset it so the stem sits in the fist at the origin.
	var letter := Kit.pivot(p, "Letter", P_BASE_POS)
	letter.scale = Vector3.ONE * P_SCALE
	var stone := Kit.mat(Kit.COL_LIMESTONE, 0.0, 0.78)
	stone.emission_enabled = true   # keep the pale limestone readable when the face is turned away from the sun
	stone.emission = Kit.COL_LIMESTONE
	stone.emission_energy_multiplier = 0.18
	var gold := Kit.mat(Kit.COL_OLD_GOLD, 0.9, 0.22)
	gold.emission_enabled = true
	gold.emission = Kit.COL_RUSH_GOLD
	gold.emission_energy_multiplier = 0.5
	var italic := Node3D.new()
	italic.name = "Italic"
	italic.transform = Transform3D(Basis(Vector3(1, 0, 0), Vector3(0.22, 1, 0), Vector3(0, 0, 1)), Vector3.ZERO)
	letter.add_child(italic)
	WorldModels._add_p_blocks(italic, stone, gold, 0.05, 0.034, 0.012)
	# Chisel marks / "unfinished" scaffold detail: a little construction tag hanging off the bowl
	Kit.box(italic, "TagString", Vector3(0.002, 0.04, 0.002), Vector3(0.125, 0.03, 0.02), Kit.mat(Color(0.9, 0.9, 0.85), 0.0, 0.8))
	Kit.bevel_box(italic, "Tag", Vector3(0.04, 0.026, 0.003), Vector3(0.125, 0.0, 0.022), Kit.mat(Kit.COL_SAFETY_ORANGE, 0.0, 0.5), 0.003)
	Kit.label(italic, "TagText", "WIP", Vector3(0.125, 0.0, 0.0245), Kit.mat(Kit.COL_BOILER_BLACK, 0.0, 0.7), 0.0005, 0.0005, Vector3.ZERO, 28)
	# Rarity: glowing inlay down the stem face + along the bowl top
	Kit.rarity_strip(italic, tier, Vector3(0.012, 0.3, 0.004), Vector3(-0.0825, 0.0, 0.026))
	Kit.rarity_strip(italic, tier, Vector3(0.12, 0.01, 0.004), Vector3(0.05, 0.1475, 0.026))
	if tier >= 3:
		Kit.rarity_strip(italic, tier, Vector3(0.012, 0.16, 0.004), Vector3(0.0975, 0.08, 0.026))
	Kit.marker(letter, "Muzzle", Vector3(0.0, 0.03, 0.0))
	p.rotation_degrees = P_BASE_ROT
	# Hands: closed fist on the stem, and an open "ready to catch" hand shown while the P is out
	Kit.glove(arm, Vector3(0, 0, 0), Vector3(0, -28.0, 8.0), 0.036 * P_SCALE, 1.0).name = "GloveClosed"
	var open := Kit.glove(arm, Vector3(0, 0, 0), Vector3(-10.0, -10.0, 4.0), 0.036 * P_SCALE, 0.15)
	open.name = "GloveOpen"
	open.visible = false
	root.set_meta(&"flight", false)
	root.set_meta(&"catch_t", 9.0)
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.25, -0.25, -0.44),
		"ads": Vector3(0.18, -0.24, -0.4),
		"ads_fov": 0.0,
		"sprint_rot": Vector3(-14.0, 26.0, 14.0),
	}


static func animate(model: Node3D, s: Dictionary, delta: float) -> void:
	if model == null:
		return
	var arm := model.get_node_or_null("Arm") as Node3D
	var p := model.get_node_or_null("Arm/P") as Node3D
	if arm == null or p == null:
		return
	var in_flight: bool = bool(s.get("in_flight", false))
	var was: bool = bool(model.get_meta(&"flight", false))
	var catch_t: float = float(model.get_meta(&"catch_t", 9.0)) + delta
	if was and not in_flight:
		catch_t = 0.0
	model.set_meta(&"flight", in_flight)
	model.set_meta(&"catch_t", catch_t)
	p.visible = not in_flight
	var gc := arm.get_node_or_null("GloveClosed") as Node3D
	var go := arm.get_node_or_null("GloveOpen") as Node3D
	if gc != null:
		gc.visible = not in_flight
	if go != null:
		go.visible = in_flight
	# Catch pop: springy overshoot scale-in
	var sc := 1.0
	if catch_t < 0.45:
		var u := catch_t / 0.45
		sc = 1.0 + 0.45 * sin(u * PI * 2.5) * exp(-u * 4.0) - 0.5 * exp(-u * 18.0)
	p.scale = Vector3.ONE * maxf(sc, 0.05)
	# Throw: cock back, then fling forward/left
	var fire_t: float = clampf(float(s.get("fire_t", 1.0)), 0.0, 1.0)
	var rot := Vector3.ZERO
	var pos := Vector3.ZERO
	if fire_t < 1.0 and not in_flight:
		if fire_t < 0.15:
			var k := fire_t / 0.15
			rot = Vector3(10.0, 40.0, -10.0) * k
			pos = Vector3(0.05, 0.03, 0.06) * k
		elif fire_t < 0.35:
			var k2 := (fire_t - 0.15) / 0.2
			rot = Vector3(10.0, 40.0, -10.0).lerp(Vector3(-15.0, -55.0, 20.0), k2)
			pos = Vector3(0.05, 0.03, 0.06).lerp(Vector3(-0.08, 0.0, -0.14), k2)
		else:
			var k3 := (fire_t - 0.35) / 0.65
			k3 = k3 * k3 * (3.0 - 2.0 * k3)
			rot = Vector3(-15.0, -55.0, 20.0).lerp(Vector3.ZERO, k3)
			pos = Vector3(-0.08, 0.0, -0.14).lerp(Vector3.ZERO, k3)
	elif in_flight:
		# open hand drifts up a touch, fingers ready
		var t: float = float(model.get_meta(&"t", 0.0)) + delta
		model.set_meta(&"t", t)
		pos = Vector3(0, 0.02 + sin(t * 3.0) * 0.004, 0)
	arm.rotation_degrees = rot
	arm.position = pos
	# Idle: the P sways like it's itching to fly
	p.rotation_degrees = P_BASE_ROT + Vector3(0, 0, sin(float(Time.get_ticks_msec()) * 0.002) * 1.5)
