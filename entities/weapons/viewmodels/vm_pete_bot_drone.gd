extends RefCounted
## Viewmodel 13: Pete-Bot Sidekick Drone (gadget, deploy). Owner: weapons worker H3.
## A chunky gold-and-black RC controller. While Pete-Bot is docked/ready, a tiny Pete-Bot hovers in a hologram cone
## above the screen (rotors spinning, hard hat and all). After deploying, the screen shows a charging bar
## driven by s.cooldown_frac (1 = just deployed .. 0 = ready) and the hologram goes dark.
## Children: "Body" (animated pivot) > controller parts, "Holo" > "MiniBot", "Screen/CooldownBar"; "Muzzle" = antenna tip.

const Kit := preload("res://entities/weapons/viewmodels/ViewmodelKit.gd")
const WorldModels := preload("res://entities/weapons/viewmodels/WorldModels.gd")

const BODY_ROT := Vector3(-38.0, -14.0, 4.0)
const BAR_W := 0.062
const HOLO_SCALE := 0.1
const HOLO_Y := 0.07
const HOLO_YAW := 180.0


static func build(tier: int) -> Node3D:
	var root := Node3D.new()
	root.name = "vm_pete_bot_drone"
	var m := Kit.std_materials()
	var body := Kit.pivot(root, "Body")
	body.rotation_degrees = BODY_ROT
	var shell := Kit.mat(Color(0.09, 0.09, 0.1), 0.3, 0.45)
	var face := Kit.mat(Kit.COL_OLD_GOLD, 0.75, 0.3)
	# Controller shell: centre slab + two hand grips (controller lies in XY, face toward +Z)
	var c := Kit.pivot(body, "Controller", Vector3(-0.07, 0.035, 0.0))
	Kit.bevel_box(c, "Shell", Vector3(0.175, 0.1, 0.034), Vector3.ZERO, shell, 0.012)
	Kit.bevel_box(c, "FacePlate", Vector3(0.15, 0.078, 0.004), Vector3(0, 0.002, 0.0175), face, 0.003)
	for sx: float in [-1.0, 1.0]:
		Kit.capsule(c, "Grip", 0.021, 0.09, Vector3(sx * 0.07, -0.055, -0.004), shell, Vector3(0, 0, sx * -18.0))
		# Thumb sticks
		Kit.cyl(c, "StickBase", 0.013, 0.006, Vector3(sx * 0.05, -0.015, 0.021), m["black"], "z", 14)
		Kit.cyl(c, "Stick", 0.004, 0.016, Vector3(sx * 0.05, -0.015, 0.03), m["steel"], "z", 8)
		Kit.cyl(c, "StickCap", 0.0085, 0.006, Vector3(sx * 0.05, -0.015, 0.039), m["rubber"], "z", 14)
		Kit.box(c, "Shoulder", Vector3(0.04, 0.01, 0.022), Vector3(sx * 0.06, 0.054, -0.004), m["gunmetal"])
	# Buttons: big red DEPLOY + two gold ones
	Kit.cyl(c, "DeployBtn", 0.008, 0.006, Vector3(0.0, -0.028, 0.021), Kit.emissive(Color(1, 0.15, 0.1), 1.0, 0.8), "z", 14)
	Kit.label(c, "DeployText", "DEPLOY", Vector3(0.0, -0.041, 0.0197), m["black"], 0.00028, 0.0004, Vector3.ZERO, 28)
	# Screen
	var screen := Kit.pivot(c, "Screen", Vector3(0.0, 0.017, 0.0198))
	Kit.box(screen, "Bezel", Vector3(0.078, 0.042, 0.002), Vector3.ZERO, m["black"])
	Kit.box(screen, "Glass", Vector3(0.072, 0.036, 0.001), Vector3(0, 0, 0.0012), Kit.emissive(Color(0.05, 0.25, 0.3), 0.6, 0.6))
	Kit.box(screen, "BarBack", Vector3(BAR_W + 0.004, 0.009, 0.0006), Vector3(0, -0.009, 0.0018), Kit.mat(Color(0.02, 0.05, 0.06), 0.0, 0.6))
	var bar := Kit.box(screen, "CooldownBar", Vector3(BAR_W, 0.006, 0.0008), Vector3(0, -0.009, 0.0022), Kit.emissive(Color(0.3, 1.0, 0.4), 2.0, 0.6))
	bar.set_meta(&"base_x", 0.0)
	var status := Kit.label(screen, "Status", "PETE READY", Vector3(0, 0.007, 0.0022), Kit.emissive(Color(0.4, 1.0, 0.9), 1.6, 0.7), 0.00032, 0.0003, Vector3.ZERO, 28)
	status.set_meta(&"state", "ready")
	# Antenna (top-right) with a gold ball, which is the deploy origin
	Kit.cyl(c, "AntennaBase", 0.006, 0.014, Vector3(0.07, 0.056, -0.006), m["gunmetal"], "y", 10)
	Kit.cyl(c, "Antenna", 0.0022, 0.12, Vector3(0.07, 0.12, -0.006), m["steel"], "y", 8)
	Kit.sphere(c, "AntennaTip", 0.007, Vector3(0.07, 0.182, -0.006), Kit.emissive(Kit.COL_RUSH_GOLD, 2.0, 0.6))
	Kit.marker(c, "Muzzle", Vector3(0.07, 0.19, -0.006))
	# Rarity: strip along the top edge and the grips' inner edges
	Kit.rarity_strip(c, tier, Vector3(0.12, 0.004, 0.006), Vector3(0, 0.051, 0.012))
	if tier >= 3:
		for sx: float in [-1.0, 1.0]:
			Kit.rarity_strip(c, tier, Vector3(0.004, 0.05, 0.004), Vector3(sx * 0.082, -0.01, 0.016))
	# Hologram: emitter + translucent cone + a tiny live Pete-Bot hovering in it
	# Projected up off the top edge so it never covers the screen; the bot is rendered as a cyan hologram.
	var holo := Kit.pivot(c, "Holo", Vector3(-0.02, 0.054, 0.004))
	Kit.cyl(holo, "Emitter", 0.008, 0.006, Vector3.ZERO, Kit.emissive(Color(0.3, 0.9, 1.0), 3.0), "y", 12)
	Kit.cyl(holo, "Cone", 0.005, 0.07, Vector3(0, 0.038, 0), Kit.glass(Color(0.35, 0.9, 1.0), 0.12, 1.2), "y", 16, 0.034)
	var mini := WorldModels.build_pete_bot(false)
	mini.name = "MiniBot"
	mini.scale = Vector3.ONE * HOLO_SCALE
	mini.position = Vector3(0, HOLO_Y, 0)
	mini.rotation_degrees = Vector3(0, HOLO_YAW, 0)
	holo.add_child(mini)
	_holo_material(mini, Kit.glass(Color(0.4, 0.95, 1.0), 0.55, 2.2))
	# One shared material -> merge the static parts (rotors etc. stay separate so they still animate)
	var keep := PackedStringArray(["Rotor0", "Rotor1", "Rotor2", "Rotor3", "Lamp", "Strobe", "Glow", "Hammer"])
	Kit.merge_meshes(mini, "Merged", true, keep)
	for ch: Node in mini.get_children():
		if ch is Node3D and ch.get_child_count() > 0:
			Kit.merge_meshes(ch as Node3D, "Merged", true)
	# Hand on the right grip, thumb over the right stick
	Kit.glove(body, Vector3(0.0, -0.02, -0.006), Vector3(0, 0, -18.0), 0.021, 1.0)
	root.set_meta(&"t", 0.0)
	return root


static func pose() -> Dictionary:
	return {
		"rest": Vector3(0.2, -0.22, -0.38),
		"ads": Vector3(0.12, -0.19, -0.34),
		"ads_fov": 0.0,
		"sprint_rot": Vector3(-20.0, 24.0, 10.0),
	}


static func animate(model: Node3D, s: Dictionary, delta: float) -> void:
	if model == null:
		return
	var body := model.get_node_or_null("Body") as Node3D
	if body == null:
		return
	var t: float = float(model.get_meta(&"t", 0.0)) + delta
	model.set_meta(&"t", t)
	var cd: float = clampf(float(s.get("cooldown_frac", 0.0)), 0.0, 1.0)
	var ready := cd <= 0.001
	# Deploy press: controller jabs forward + antenna whips
	var fire_t: float = clampf(float(s.get("fire_t", 1.0)), 0.0, 1.0)
	var jab := 0.0
	if fire_t < 1.0:
		jab = sin(clampf(fire_t / 0.4, 0.0, 1.0) * PI)
	body.rotation_degrees = BODY_ROT + Vector3(-14.0 * jab, 0, 0)
	body.position = Vector3(0, 0.01 * jab, -0.05 * jab)
	var c := body.get_node_or_null("Controller") as Node3D
	if c == null:
		return
	# Hologram bot: bob + slow turn when ready, hidden while on cooldown
	var mini := c.get_node_or_null("Holo/MiniBot") as Node3D
	var cone := c.get_node_or_null("Holo/Cone") as Node3D
	if mini != null:
		mini.visible = ready
		if ready:
			mini.position = Vector3(0, HOLO_Y + sin(t * 2.6) * 0.004, 0)
			mini.rotation_degrees = Vector3(0, HOLO_YAW + sin(t * 0.9) * 35.0, 0)
			WorldModels.animate_prop(mini, t, delta)
	if cone != null:
		cone.visible = ready
	# Screen: charging bar fills as the cooldown runs out; colour red -> amber -> green
	var bar := c.get_node_or_null("Screen/CooldownBar") as MeshInstance3D
	if bar != null:
		var fill := 1.0 - cd
		bar.scale = Vector3(maxf(fill, 0.02), 1, 1)
		bar.position.x = -BAR_W * 0.5 * (1.0 - maxf(fill, 0.02))
		var col := Color(1.0, 0.2, 0.1).lerp(Color(1.0, 0.75, 0.1), clampf(fill * 2.0, 0.0, 1.0))
		if fill > 0.5:
			col = Color(1.0, 0.75, 0.1).lerp(Color(0.3, 1.0, 0.4), (fill - 0.5) * 2.0)
		if ready:
			col = Color(0.3, 1.0, 0.4) * (0.75 + 0.25 * sin(t * 6.0))
		var mm := bar.material_override as StandardMaterial3D
		if mm != null:
			mm.emission = col
			mm.albedo_color = col.darkened(0.4)
	var status := c.get_node_or_null("Screen/Status") as MeshInstance3D
	if status != null:
		var want := "ready" if ready else "charging"
		if String(status.get_meta(&"state", "")) != want:
			status.set_meta(&"state", want)
			var tm := status.mesh as TextMesh
			if tm != null:
				tm.text = "PETE READY" if ready else "RECHARGING"


static func _holo_material(n: Node, m: Material) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_override = m
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch: Node in n.get_children():
		_holo_material(ch, m)