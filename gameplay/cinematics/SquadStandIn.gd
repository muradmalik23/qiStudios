extends Node3D
## Cutscene stand-in for a BOILER DOWN player: tactical hoodie, light chest rig, cargo pants,
## backpack and a slung compact carbine. Local cosmetic node (never networked).
## Usage: var s: Node3D = load("res://gameplay/cinematics/SquadStandIn.gd").new(); add_child(s); s.build(i)
## Poses: play_pose(&"idle" | &"look_up" | &"draw_weapon"). Driven by _process or advance(delta).

signal pose_finished(pose: StringName)

const POSES: Array[StringName] = [&"idle", &"look_up", &"draw_weapon"]
# Matches ui/hud/HudStyle.gd PLAYER_COLORS so stand-ins read as the same squad colours.
const ACCENTS: Array[Color] = [Color("#4FFFD0"), Color("#FFB020"), Color("#FF5FA2"), Color("#7FA8FF"), Color("#B6FF4F")]
const HOODIE_BASE: Array[Color] = [Color(0.10, 0.27, 0.26), Color(0.36, 0.25, 0.10), Color(0.33, 0.12, 0.21), Color(0.15, 0.20, 0.34), Color(0.23, 0.30, 0.12)]
const SKIN: Array[Color] = [Color(0.86, 0.68, 0.56), Color(0.55, 0.38, 0.27), Color(0.93, 0.77, 0.66), Color(0.68, 0.48, 0.34), Color(0.38, 0.25, 0.18)]
const HAIR: Array[Color] = [Color(0.12, 0.09, 0.07), Color(0.05, 0.04, 0.04), Color(0.55, 0.36, 0.18), Color(0.20, 0.13, 0.08), Color(0.07, 0.06, 0.05)]
const C_PANTS := Color(0.17, 0.18, 0.17)
const C_RIG := Color(0.09, 0.10, 0.09)
const C_BOOT := Color(0.08, 0.07, 0.06)
const C_GLOVE := Color(0.06, 0.06, 0.07)
const C_POLY := Color(0.11, 0.11, 0.12)

var color_idx := 0
var _built := false
var _auto_advance := true
var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _arm := {}   # "l"/"r" -> {shoulder, elbow}
var _leg := {}   # "l"/"r" -> {hip, knee}
var _gun: Node3D
var _gun_slung := Transform3D()
var _gun_ready := Transform3D()
var _pose: StringName = &"idle"
var _pose_t := 0.0
var _time := 0.0
var _phase := 0.0
var _cur := {}  # channel -> Vector3 (deg), smoothed


func build(idx: int = 0) -> void:
	if _built:
		return
	_built = true
	color_idx = posmod(idx, ACCENTS.size())
	_phase = float(color_idx) * 1.37
	var vis := Node3D.new()
	vis.name = "Visual"
	add_child(vis)
	_build_body(vis)
	_apply(0.0)


func is_built() -> bool:
	return _built


func set_auto_advance(on: bool) -> void:
	_auto_advance = on


func advance(delta: float) -> void:
	if _built and is_finite(delta) and delta > 0.0:
		_step(minf(delta, 0.1))


func play_pose(p: StringName) -> void:
	if not POSES.has(p):
		push_warning("SquadStandIn: unknown pose %s" % p)
		p = &"idle"
	_pose = p
	_pose_t = 0.0


func get_pose() -> StringName:
	return _pose


func get_head_position() -> Vector3:
	if _head != null and _head.is_inside_tree():
		return _head.global_position + global_basis * Vector3(0, 0.12, 0)
	return position + Vector3(0, 1.65, 0)


func get_weapon() -> Node3D:
	return _gun


func get_accent_color() -> Color:
	return ACCENTS[color_idx]


func _ready() -> void:
	# Deferred so `add_child(s); s.build(i)` (the documented usage) wins over the default colour.
	if not _built:
		call_deferred("build", color_idx)


func _process(delta: float) -> void:
	if _auto_advance:
		advance(delta)


func _step(dt: float) -> void:
	_time += dt
	var prev_t := _pose_t
	_pose_t += dt
	if _pose == &"draw_weapon" and prev_t < 0.9 and _pose_t >= 0.9:
		pose_finished.emit(_pose)
	elif _pose == &"look_up" and prev_t < 0.8 and _pose_t >= 0.8:
		pose_finished.emit(_pose)
	_apply(dt)


# ------------------------------------------------------------------------------ pose

func _target() -> Dictionary:
	var b: float = sin(_time * TAU * 0.25 + _phase)
	var shift: float = sin(_time * 0.31 + _phase)
	var t := {
		"tor": Vector3(1.0 * b, 2.0 * shift, 0.0),
		"hd": Vector3(0.0, 3.0 * sin(_time * 0.21 + _phase), 0.0),
		"hips": Vector3(0.0, 0.0, 1.6 * shift),
		"sh_r": Vector3(5.0 + 1.5 * b, 0.0, 6.0), "el_r": Vector3(20.0 + 2.0 * b, 0.0, 0.0),
		"sh_l": Vector3(4.0 + 1.5 * b, 0.0, -6.0), "el_l": Vector3(22.0 + 2.0 * b, 0.0, 0.0),
		"hip_r": Vector3(0.0, 0.0, 1.5 + 1.2 * shift), "kn_r": Vector3(-2.0 - 2.0 * maxf(0.0, -shift), 0.0, 0.0),
		"hip_l": Vector3(0.0, 0.0, -1.5 + 1.2 * shift), "kn_l": Vector3(-2.0 - 2.0 * maxf(0.0, shift), 0.0, 0.0),
		"gun": 0.0,
	}
	match _pose:
		&"look_up":
			t["hd"] = Vector3(32.0, 6.0 * sin(_time * 0.5 + _phase), 0.0)
			t["tor"] = Vector3(7.0, 0.0, 0.0)
			# left hand shades the eyes against the dawn sky, right hand loose
			t["sh_l"] = Vector3(118.0, -38.0, -8.0)
			t["el_l"] = Vector3(105.0, 0.0, 0.0)
		&"draw_weapon":
			var k: float = smoothstep(0.0, 0.35, _pose_t)
			var r: float = smoothstep(0.3, 0.85, _pose_t)
			# reach over the shoulder for the sling, then come to low ready
			var reach_sh := Vector3(150.0, 10.0, 25.0)
			var reach_el := Vector3(110.0, 0.0, 0.0)
			var ready_sh_r := Vector3(32.0, 18.0, 12.0)
			var ready_el_r := Vector3(78.0, 0.0, 0.0)
			t["sh_r"] = (t["sh_r"] as Vector3).lerp(reach_sh, k).lerp(ready_sh_r, r)
			t["el_r"] = (t["el_r"] as Vector3).lerp(reach_el, k).lerp(ready_el_r, r)
			t["sh_l"] = (t["sh_l"] as Vector3).lerp(Vector3(52.0, -30.0, -6.0), r)
			t["el_l"] = (t["el_l"] as Vector3).lerp(Vector3(62.0, 0.0, 0.0), r)
			t["tor"] = Vector3(-4.0 * r, -12.0 * r, 0.0) + (t["tor"] as Vector3) * (1.0 - r)
			t["hd"] = Vector3(-4.0 * r, 10.0 * r, 0.0)
			t["hip_r"] = Vector3(-6.0 * r, 0.0, 4.0 * r)
			t["hip_l"] = Vector3(10.0 * r, 0.0, -4.0 * r)
			t["kn_r"] = Vector3(-14.0 * r, 0.0, 0.0)
			t["kn_l"] = Vector3(-10.0 * r, 0.0, 0.0)
			t["gun"] = r
	return t


func _apply(dt: float) -> void:
	if _torso == null:
		return
	var tgt := _target()
	var w: float = 1.0 if dt <= 0.0 else clampf(dt * 9.0, 0.0, 1.0)
	for ch: String in tgt:
		if ch == "gun":
			continue
		var cur: Vector3 = _cur.get(ch, tgt[ch])
		_cur[ch] = cur.lerp(tgt[ch], w)
	var gk: float = lerpf(float(_cur.get("gun_k", 0.0)), float(tgt["gun"]), 1.0 if dt <= 0.0 else clampf(dt * 12.0, 0.0, 1.0))
	_cur["gun_k"] = gk
	_rot(_torso, _cur["tor"])
	_rot(_head, _cur["hd"])
	_rot(_hips, _cur["hips"])
	for s: String in ["l", "r"]:
		_rot(_arm[s]["shoulder"], _cur["sh_" + s])
		_rot(_arm[s]["elbow"], _cur["el_" + s])
		_rot(_leg[s]["hip"], _cur["hip_" + s])
		_rot(_leg[s]["knee"], _cur["kn_" + s])
	if _gun != null:
		# Ready pose is solved each frame so the pistol grip sits in the right glove.
		var sh: Node3D = _arm["r"]["shoulder"]
		var el: Node3D = _arm["r"]["elbow"]
		var glove_t: Vector3 = sh.transform * (el.transform * Vector3(0.0, -0.33, -0.01))
		var rb: Basis = _gun_ready.basis
		var ready := Transform3D(rb, glove_t - rb * Vector3(0.0, -0.075, 0.09))
		_gun.transform = _gun_slung.interpolate_with(ready, gk)
	# breathing lift
	_torso.position.y = float(_torso.get_meta("rest_y", _torso.position.y)) + 0.005 * sin(_time * TAU * 0.25 + _phase)


func _rot(n: Node3D, deg: Vector3) -> void:
	# Channel values are authored per side (left-side yaw/roll already mirrored in _target()).
	if n == null:
		return
	n.rotation = Vector3(deg_to_rad(deg.x), deg_to_rad(deg.y), deg_to_rad(deg.z))


# ------------------------------------------------------------------------------ build

func _build_body(vis: Node3D) -> void:
	var accent: Color = ACCENTS[color_idx]
	var hoodie := _mat(HOODIE_BASE[color_idx], 0.92)
	var hoodie_dk := _mat(HOODIE_BASE[color_idx].darkened(0.35), 0.95)
	var skin := _mat(SKIN[color_idx], 0.6)
	var pants := _mat(C_PANTS, 0.9)
	var rig := _mat(C_RIG, 0.8)
	var boot := _mat(C_BOOT, 0.55)
	var glove := _mat(C_GLOVE, 0.7)
	var glow := _mat(accent, 0.4)
	glow.emission_enabled = true
	glow.emission = accent
	glow.emission_energy_multiplier = 1.4
	var hood_up: bool = color_idx % 2 == 0

	_hips = Node3D.new()
	_hips.name = "Hips"
	_hips.position = Vector3(0, 0.94, 0)
	vis.add_child(_hips)
	_hips.add_child(_mi("Pelvis", _capsule(0.15, 0.36, true), pants, Vector3(0, -0.02, 0), Vector3(1.0, 0.55, 0.72)))
	_hips.add_child(_mi("Belt", _box(Vector3(0.34, 0.045, 0.22)), rig, Vector3(0, 0.05, 0)))
	_hips.add_child(_mi("BeltBuckle", _box(Vector3(0.05, 0.035, 0.01)), _mat(Color(0.5, 0.5, 0.5), 0.3, 0.9), Vector3(0, 0.05, -0.112)))
	for s: String in ["l", "r"]:
		var sx: float = -1.0 if s == "l" else 1.0
		var hip := Node3D.new()
		hip.name = "Hip_" + s
		hip.position = Vector3(0.095 * sx, -0.04, 0)
		_hips.add_child(hip)
		hip.add_child(_mi("Thigh", _capsule(0.078, 0.48), pants, Vector3(0, -0.22, 0)))
		hip.add_child(_mi("CargoPocket", _box(Vector3(0.03, 0.12, 0.1)), _mat(C_PANTS.darkened(0.15), 0.9), Vector3(0.075 * sx, -0.25, 0)))
		var knee := Node3D.new()
		knee.name = "Knee"
		knee.position = Vector3(0, -0.44, 0)
		hip.add_child(knee)
		knee.add_child(_mi("Shin", _capsule(0.066, 0.46), pants, Vector3(0, -0.21, 0)))
		knee.add_child(_mi("KneePad", _box(Vector3(0.1, 0.11, 0.04)), rig, Vector3(0, -0.02, -0.065)))
		knee.add_child(_mi("Boot", _box(Vector3(0.11, 0.12, 0.27)), boot, Vector3(0, -0.44, -0.04)))
		knee.add_child(_mi("Sole", _box(Vector3(0.115, 0.03, 0.28)), _mat(Color(0.03, 0.03, 0.03), 0.9), Vector3(0, -0.495, -0.04)))
		if s == "l":
			hip.set_meta("left", true)
			knee.set_meta("left", true)
		_leg[s] = {"hip": hip, "knee": knee}

	_torso = Node3D.new()
	_torso.name = "Torso"
	_torso.position = Vector3(0, 0.07, 0)
	_torso.set_meta("rest_y", 0.07)
	_hips.add_child(_torso)
	_torso.add_child(_mi("Hoodie", _capsule(0.2, 0.66), hoodie, Vector3(0, 0.28, 0), Vector3(1.0, 1.0, 0.66)))
	_torso.add_child(_mi("HemBand", _cyl(0.19, 0.19, 0.06), hoodie_dk, Vector3(0, 0.02, 0), Vector3(1.0, 1.0, 0.68)))
	_torso.add_child(_mi("KangarooPocket", _box(Vector3(0.24, 0.12, 0.03)), hoodie_dk, Vector3(0, 0.14, -0.13)))
	# light chest rig: plate + three mag pouches + accent ID strip
	_torso.add_child(_mi("ChestRig", _box(Vector3(0.3, 0.22, 0.05)), rig, Vector3(0, 0.39, -0.125)))
	for i in 3:
		_torso.add_child(_mi("Pouch", _box(Vector3(0.07, 0.09, 0.04)), _mat(C_RIG.lightened(0.08), 0.85), Vector3(-0.085 + 0.085 * i, 0.33, -0.165)))
	_torso.add_child(_mi("IDStrip", _box(Vector3(0.12, 0.02, 0.006)), glow, Vector3(0, 0.47, -0.153)))
	for sx: float in [-0.1, 0.1]:
		_torso.add_child(_mi("RigStrap", _box(Vector3(0.045, 0.2, 0.03)), rig, Vector3(sx, 0.55, -0.09)))
		# drawstrings with aglets
		_torso.add_child(_mi("Drawstring", _cyl(0.004, 0.004, 0.16), _mat(Color(0.92, 0.92, 0.9), 0.8), Vector3(sx * 0.35, 0.5, -0.155)))
	_torso.add_child(_mi("ShoulderPatch", _box(Vector3(0.012, 0.06, 0.06)), glow, Vector3(-0.215, 0.5, 0)))
	# backpack
	var pack := Node3D.new()
	pack.name = "Backpack"
	pack.position = Vector3(0, 0.33, 0.17)
	_torso.add_child(pack)
	var pack_c := _mat(Color(0.14, 0.15, 0.14).lerp(HOODIE_BASE[(color_idx + 2) % 5], 0.35), 0.85)
	pack.add_child(_mi("Main", _box(Vector3(0.3, 0.4, 0.15)), pack_c, Vector3.ZERO))
	pack.add_child(_mi("FrontPocket", _box(Vector3(0.24, 0.18, 0.06)), _mat(C_RIG, 0.85), Vector3(0, -0.08, 0.1)))
	var roll := _mi("TopRoll", _cyl(0.06, 0.06, 0.3), _mat(C_RIG.lightened(0.1), 0.9), Vector3(0, 0.23, 0.0))
	roll.rotation = Vector3(0, 0, PI * 0.5)
	pack.add_child(roll)
	pack.add_child(_mi("ReflectStrip", _box(Vector3(0.2, 0.018, 0.005)), glow, Vector3(0, 0.03, 0.078)))
	pack.add_child(_mi("Antenna", _cyl(0.003, 0.004, 0.22), rig, Vector3(0.12, 0.3, -0.02)))
	for sx: float in [-0.11, 0.11]:
		_torso.add_child(_mi("PackStrap", _box(Vector3(0.05, 0.36, 0.025)), rig, Vector3(sx, 0.42, -0.07)))

	# head + hood
	_head = Node3D.new()
	_head.name = "Head"
	_head.position = Vector3(0, 0.63, 0)
	_torso.add_child(_head)
	_head.add_child(_mi("Neck", _cyl(0.05, 0.055, 0.1), skin, Vector3(0, 0.02, 0)))
	_head.add_child(_mi("Skull", _sphere(0.105), skin, Vector3(0, 0.13, 0), Vector3(0.88, 1.05, 0.95)))
	_head.add_child(_mi("Nose", _box(Vector3(0.02, 0.03, 0.022)), skin, Vector3(0, 0.12, -0.093)))
	_head.add_child(_mi("Jaw", _sphere(0.08), skin, Vector3(0, 0.075, -0.005), Vector3(0.9, 0.75, 0.88)))
	if hood_up:
		_head.add_child(_mi("Hood", _sphere(0.135), hoodie, Vector3(0, 0.15, 0.035), Vector3(0.95, 1.05, 1.0)))
		var rim := TorusMesh.new()
		rim.inner_radius = 0.085
		rim.outer_radius = 0.115
		rim.rings = 20
		rim.ring_segments = 8
		var rm := _mi("HoodRim", rim, hoodie_dk, Vector3(0, 0.125, -0.065), Vector3(0.85, 1.0, 1.15))
		rm.rotation = Vector3(PI * 0.5 - 0.15, 0, 0)
		_head.add_child(rm)
	else:
		_head.add_child(_mi("Hair", _sphere(0.11), _mat(HAIR[color_idx], 0.8), Vector3(0, 0.17, 0.01), Vector3(0.9, 0.8, 0.98)))
		_torso.add_child(_mi("HoodDown", _sphere(0.13), hoodie_dk, Vector3(0, 0.62, 0.11), Vector3(1.2, 0.6, 0.8)))
	# tactical visor glasses with accent glow
	_head.add_child(_mi("Visor", _box(Vector3(0.15, 0.035, 0.02)), _mat(Color(0.05, 0.06, 0.07), 0.15, 0.6), Vector3(0, 0.145, -0.095)))
	_head.add_child(_mi("VisorGlow", _box(Vector3(0.12, 0.006, 0.004)), glow, Vector3(0, 0.145, -0.106)))

	# arms
	for s: String in ["l", "r"]:
		var sx: float = -1.0 if s == "l" else 1.0
		var sh := Node3D.new()
		sh.name = "Shoulder_" + s
		sh.position = Vector3(0.235 * sx, 0.52, 0)
		_torso.add_child(sh)
		# tapered sleeves: shoulder cap -> upper sleeve narrowing to the elbow -> forearm narrowing to the cuff
		sh.add_child(_mi("Deltoid", _sphere(0.07), hoodie, Vector3(0.006 * sx, -0.015, 0), Vector3(1.0, 0.9, 0.95)))
		sh.add_child(_mi("UpperSleeve", _cyl(0.066, 0.05, 0.28), hoodie, Vector3(0, -0.15, 0), Vector3(1.0, 1.0, 0.92)))
		sh.add_child(_mi("SleeveFold", _cyl(0.058, 0.056, 0.02), hoodie_dk, Vector3(0, -0.2, 0.004), Vector3(1.0, 1.0, 0.9)))
		var el := Node3D.new()
		el.name = "Elbow"
		el.position = Vector3(0, -0.3, 0)
		sh.add_child(el)
		el.add_child(_mi("ElbowJoint", _sphere(0.05), hoodie, Vector3.ZERO, Vector3(1.0, 1.0, 1.05)))
		el.add_child(_mi("ForeSleeve", _cyl(0.05, 0.04, 0.24), hoodie, Vector3(0, -0.13, 0), Vector3(1.0, 1.0, 0.9)))
		el.add_child(_mi("Cuff", _cyl(0.045, 0.043, 0.045), hoodie_dk, Vector3(0, -0.265, 0)))
		el.add_child(_mi("Glove", _box(Vector3(0.07, 0.11, 0.085)), glove, Vector3(0, -0.33, -0.01)))
		if s == "l":
			sh.set_meta("left", true)
			el.set_meta("left", true)
		_arm[s] = {"shoulder": sh, "elbow": el}

	# compact carbine: slung across the back, comes to low ready on draw
	_gun = _build_carbine(glow)
	_torso.add_child(_gun)
	# barrel up over the left shoulder, stock down by the right hip, flat against the pack
	var sling_b: Basis = Basis(Vector3(0, 0, 1), deg_to_rad(-40.0)) * Basis(Vector3.UP, PI * 0.5)
	_gun_slung = Transform3D(sling_b, Vector3(0.0, 0.34, 0.3))
	_gun_ready = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-6.0), deg_to_rad(10.0), 0.0)), Vector3(0.1, 0.27, -0.36))
	_gun.transform = _gun_slung


func _build_carbine(glow: Material) -> Node3D:
	var g := Node3D.new()
	g.name = "Carbine"
	var poly := _mat(C_POLY, 0.6)
	var metal := _mat(Color(0.2, 0.21, 0.23), 0.35, 0.8)
	g.add_child(_mi("Receiver", _box(Vector3(0.05, 0.075, 0.34)), poly, Vector3(0, 0, 0)))
	g.add_child(_mi("Handguard", _box(Vector3(0.048, 0.055, 0.22)), metal, Vector3(0, 0.005, -0.27)))
	var bar := _mi("Barrel", _cyl(0.011, 0.011, 0.1), metal, Vector3(0, 0.01, -0.42))
	bar.rotation = Vector3(PI * 0.5, 0, 0)
	g.add_child(bar)
	g.add_child(_mi("Mag", _box(Vector3(0.035, 0.13, 0.06)), poly, Vector3(0, -0.09, -0.04)))
	g.add_child(_mi("Grip", _box(Vector3(0.035, 0.1, 0.045)), poly, Vector3(0, -0.075, 0.09)))
	g.add_child(_mi("Stock", _box(Vector3(0.04, 0.09, 0.18)), poly, Vector3(0, -0.01, 0.26)))
	g.add_child(_mi("Optic", _box(Vector3(0.035, 0.045, 0.09)), metal, Vector3(0, 0.06, -0.03)))
	g.add_child(_mi("OpticGlow", _box(Vector3(0.025, 0.025, 0.004)), glow, Vector3(0, 0.062, -0.077)))
	g.add_child(_mi("AccentRail", _box(Vector3(0.052, 0.008, 0.16)), glow, Vector3(0, -0.03, -0.27)))
	return g


# ------------------------------------------------------------------------------ helpers

func _mat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _mi(n: String, mesh: Mesh, mat: Material, pos: Vector3, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	return mi


func _box(s: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = s
	return b


func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 16
	return c


func _sphere(r: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 20
	s.rings = 12
	return s


func _capsule(r: float, h: float, horizontal := false) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = maxf(h, r * 2.0 + 0.001)
	c.radial_segments = 16
	c.rings = 6
	if horizontal:
		pass  # caller scales the instance instead
	return c
