extends SceneTree
## Headless test: the Kit detail pass on delivery_bot / spotlight_drone / boiler_hound / hotbox_mortar.
## Each robot must keep <= 25 MeshInstance3D, carry a hidden "DamageRig" (Smoke+Sparks) that
## EnemyMeshKit.set_damage_level drives, and have at least one emissive eye lens.
## Pass "dump" after "--" to print each visual tree (dev aid).
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/enemies/test_kit_robots.gd

const MOUNT = preload("res://gameplay/mounts/enemy_mount.gd")
const Kit = preload("res://entities/enemies/EnemyMeshKit.gd")
const UNITS: Array[StringName] = [&"delivery_bot", &"spotlight_drone", &"boiler_hound", &"hotbox_mortar"]
const MAX_MI: int = 25

var _fails: int = 0
var _dump: bool = false


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	_dump = OS.get_cmdline_user_args().has("dump")
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _count(n: Node, acc: Dictionary) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).visible:
		acc["mi"] = int(acc["mi"]) + 1
	if n.name.begins_with("EyeLens"):
		acc["eyes"] = int(acc["eyes"]) + 1
	for c in n.get_children():
		_count(c, acc)


func _print_tree(n: Node, depth: int) -> void:
	var line := "  ".repeat(depth) + String(n.name) + " <" + n.get_class() + ">"
	if n is Node3D:
		line += " pos=%s" % str((n as Node3D).position)
	if n is MeshInstance3D:
		var m: Mesh = (n as MeshInstance3D).mesh
		if m != null:
			line += " mesh=%s aabb=%s surf=%d" % [m.get_class(), str(m.get_aabb()), m.get_surface_count()]
			for s in m.get_surface_count():
				var mat: Material = m.surface_get_material(s)
				if mat is StandardMaterial3D:
					line += " [%s]" % (mat as StandardMaterial3D).albedo_color.to_html(false)
		line += " vis=%s" % str((n as MeshInstance3D).visible)
	print(line)
	for c in n.get_children():
		_print_tree(c, depth + 1)


func _run() -> void:
	var world := Node3D.new()
	world.name = "World"
	root.add_child(world)
	var floor_body := StaticBody3D.new()
	var fcs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(400, 1, 400)
	fcs.shape = box
	fcs.position.y = -0.5
	floor_body.add_child(fcs)
	world.add_child(floor_body)
	MOUNT.mount(world)
	await _frames(2)
	var svc: Node = world.get_node_or_null("EnemyService")
	_check(svc != null, "EnemyService mounted")
	if svc == null:
		_finish()
		return
	var x: float = -30.0
	for id in UNITS:
		var e: Node = svc.call(&"spawn_enemy", id, Vector3(x, 0.5, -40), {})
		x += 20.0
		_check(e != null and is_instance_valid(e), "%s spawned" % id)
		if e == null:
			continue
		await _frames(3)
		var acc := {"mi": 0, "eyes": 0}
		_count(e, acc)
		if _dump:
			print("==== ", id)
			_print_tree(e, 0)
		print("INFO: %s mesh_instances=%d eyes=%d" % [id, acc["mi"], acc["eyes"]])
		_check(int(acc["mi"]) <= MAX_MI, "%s mesh instances %d <= %d" % [id, acc["mi"], MAX_MI])
		_check(int(acc["eyes"]) >= 1, "%s has emissive eye lens" % id)
		var rig := e.find_child("DamageRig", true, false) as Node3D
		_check(rig != null, "%s has DamageRig" % id)
		if rig != null:
			var smoke := rig.get_node_or_null("Smoke") as GPUParticles3D
			var sparks := rig.get_node_or_null("Sparks") as GPUParticles3D
			_check(smoke != null and sparks != null, "%s rig has Smoke+Sparks" % id)
			if smoke != null and sparks != null:
				Kit.set_damage_level(rig, 2)
				_check(smoke.emitting and sparks.emitting, "%s rig level 2 emits" % id)
				Kit.set_damage_level(rig, 0)
				_check(not smoke.emitting and not sparks.emitting, "%s rig level 0 off" % id)
	_finish()


func _finish() -> void:
	print("RESULT ", "PASS" if _fails == 0 else "FAIL")
	quit(0 if _fails == 0 else 1)
