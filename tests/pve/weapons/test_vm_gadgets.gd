extends SceneTree
## Headless test for the H3-owned melee/gadget viewmodels + WorldModels props.
## Viewmodels (sledge, boomerang, drone, textbook, EMP, detour) at tiers 0..4: build, pose() keys, Muzzle Marker3D,
## mesh count 15..90, gloves present, animate() across idle/fire/charge/in_flight/cooldown states, plus behaviour:
## boomerang hides the P while in_flight, drone hides the hologram while recharging, thrown gadgets hide the item
## mid-throw, EMP flare follows the strobe. WorldModels: every kind builds, required children, layer 1, shadows on,
## animate_prop / pose_pete_hammer run, unknown kind -> null. Prints PASS/FAIL and quits with exit code 0/1. Run:
##   .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_vm_gadgets.gd

const WM := preload("res://entities/weapons/viewmodels/WorldModels.gd")

const IDS: Array[String] = ["boilermaker_sledge", "unfinished_p_boomerang", "pete_bot_drone", "textbook_grenade", "bluelight_emp", "detour_wall"]
const THROWN: Array[String] = ["textbook_grenade", "bluelight_emp", "detour_wall"]
const STATES: Array[Dictionary] = [
	{},
	{"fire_t": 0.05, "firing": true, "charge": 0.5},
	{"fire_t": 0.25, "charge": 1.0, "heat": 0.6},
	{"fire_t": 0.45, "in_flight": true, "cooldown_frac": 0.6},
	{"fire_t": 0.8, "in_flight": false, "cooldown_frac": 0.0, "reload_t": 0.5, "equip_t": 0.3, "ads": 1.0},
]

var _fails: int = 0
var _checks: int = 0


func _check(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		print("FAIL: ", msg)


func _meshes(n: Node) -> int:
	var c: int = 1 if n is MeshInstance3D else 0
	for k: Node in n.get_children():
		c += _meshes(k)
	return c


func _visible_in_tree(n: Node3D) -> bool:
	return n != null and n.is_visible_in_tree()


func _initialize() -> void:
	_test_viewmodels()
	_test_worldmodels()
	if _fails == 0:
		print("PASS: test_vm_gadgets (%d checks)" % _checks)
		quit(0)
	else:
		print("FAIL: test_vm_gadgets (%d of %d checks failed)" % [_fails, _checks])
		quit(1)


func _test_viewmodels() -> void:
	for id: String in IDS:
		var scr: Script = load("res://entities/weapons/viewmodels/vm_%s.gd" % id)
		_check(scr != null, "%s script loads" % id)
		if scr == null:
			continue
		var p: Dictionary = scr.pose()
		for k: String in ["rest", "ads", "ads_fov", "sprint_rot"]:
			_check(p.has(k), "%s pose has %s" % [id, k])
		for tier: int in 5:
			var m: Node3D = scr.build(tier)
			_check(m != null, "%s t%d builds" % [id, tier])
			if m == null:
				continue
			root.add_child(m)
			var muz: Node = m.find_child("Muzzle", true, false)
			_check(muz is Marker3D, "%s t%d has Muzzle Marker3D" % [id, tier])
			var parts: int = _meshes(m)
			_check(parts >= 15 and parts <= 90, "%s t%d mesh count %d in 15..90" % [id, tier, parts])
			_check(m.find_child("Glove*", true, false) != null, "%s t%d has a glove" % [id, tier])
			for st: Dictionary in STATES:
				for i: int in 6:
					scr.animate(m, st, 0.016)
			_check_behaviour(id, scr, m)
			if tier == 4:
				print("  ok: %s parts=%d" % [id, parts])
			m.free()


func _check_behaviour(id: String, scr: Script, m: Node3D) -> void:
	match id:
		"unfinished_p_boomerang":
			var p := m.get_node_or_null("Arm/P") as Node3D
			scr.animate(m, {"in_flight": true}, 0.016)
			_check(p != null and not p.visible, "boomerang P hidden while in_flight")
			_check(_visible_in_tree(m.get_node_or_null("Arm/GloveOpen") as Node3D), "boomerang open hand while in_flight")
			for i: int in 40:
				scr.animate(m, {"in_flight": false}, 0.016)
			_check(p != null and p.visible, "boomerang P back after catch")
		"pete_bot_drone":
			var mini := m.find_child("MiniBot", true, false) as Node3D
			scr.animate(m, {"cooldown_frac": 0.6}, 0.016)
			_check(mini != null and not mini.visible, "drone hologram hidden while recharging")
			scr.animate(m, {"cooldown_frac": 0.0}, 0.016)
			_check(mini != null and mini.visible, "drone hologram shown when ready")
		"bluelight_emp":
			var strobe := m.find_child("Strobe", true, false) as MeshInstance3D
			var flare := m.find_child("Flare", true, false) as Node3D
			var saw_on: bool = false
			var saw_off: bool = false
			for i: int in 120:
				scr.animate(m, {"charge": 1.0}, 0.016)
				var e: float = (strobe.material_override as StandardMaterial3D).emission_energy_multiplier
				if e >= 8.0:
					saw_on = true
					_check(flare.visible, "emp flare visible on blink")
				elif e <= 1.0:
					saw_off = true
			_check(saw_on and saw_off, "emp strobe pulses (on>=8, off<=1)")
	if THROWN.has(id):
		scr.animate(m, {"fire_t": 0.45}, 0.016)
		var held: Node3D = null
		for n: String in ["Body/Book", "Body/Puck", "Body/Drum"]:
			if m.get_node_or_null(n) != null:
				held = m.get_node(n) as Node3D
		_check(held != null, "%s has held item pivot" % id)
		if held != null:
			_check(not held.visible, "%s item hidden mid-throw" % id)
		scr.animate(m, {"fire_t": 1.0}, 0.016)
		if held != null:
			_check(held.visible, "%s item back after throw" % id)


func _test_worldmodels() -> void:
	var req: Dictionary = {
		&"pete_bot": ["Rotor0", "Rotor1", "Rotor2", "Rotor3", "Hammer", "Muzzle", "Head"],
		&"orange_barrel": ["Lamp"],
		&"detour_sign": ["Panel"],
		&"boomerang_p": [],
		&"textbook": [],
		&"emp_puck": ["Strobe"],
		&"drum_shell": [],
		&"briquette": ["Glow"],
	}
	for kind: StringName in WM.KINDS:
		var n: Node3D = WM.build(kind)
		_check(n != null, "world %s builds" % kind)
		if n == null:
			continue
		var meshes: int = 0
		var bad_layer: int = 0
		var no_shadow: int = 0
		var stack: Array[Node] = [n]
		while not stack.is_empty():
			var c: Node = stack.pop_back()
			if c is MeshInstance3D:
				meshes += 1
				if (c as MeshInstance3D).layers != 1:
					bad_layer += 1
				if (c as MeshInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
					no_shadow += 1
			for k: Node in c.get_children():
				stack.push_back(k)
		_check(meshes >= 5 and meshes <= 80, "world %s mesh count %d in 5..80" % [kind, meshes])
		_check(bad_layer == 0, "world %s all meshes on layer 1" % kind)
		_check(no_shadow == 0, "world %s all meshes cast shadows" % kind)
		if req.has(kind):
			for child: String in req[kind]:
				_check(n.get_node_or_null(child) != null, "world %s has child %s" % [kind, child])
		root.add_child(n)
		for i: int in 10:
			WM.animate_prop(n, i * 0.1, 0.1)
		if kind == &"pete_bot":
			WM.pose_pete_hammer(n, 0.45)
			_check(absf((n.get_node("Hammer") as Node3D).rotation_degrees.x) > 1.0, "pete hammer emote rotates")
			_check(n.get_node("Muzzle") is Marker3D, "pete Muzzle is Marker3D")
		print("  ok: world %s meshes=%d" % [kind, meshes])
		n.free()
	_check(WM.build(&"nope") == null, "unknown world kind -> null")
