extends SceneTree
## Dev probe: split a warm vehicle spawn into instantiate / apply_spawn_data / add_child (incl. _ready),
## then each staged build stage (with marks), plus damage-signature lookup costs.

const VC_PATH := "res://entities/vehicles/VehicleController.gd"


func _initialize() -> void:
	_run.call_deferred()


func _ml(vc: GDScript) -> String:
	var marks: Dictionary = vc.get(&"perf_marks")
	var ml: String = ""
	for key2: Variant in marks.keys():
		ml += "%s=%.2f " % [str(key2), float((marks[key2] as Array)[0]) / 1000.0]
	marks.clear()
	return ml


func _run() -> void:
	var vc: GDScript = load(VC_PATH) as GDScript
	vc.set(&"perf_debug", true)
	var setup: Script = load("res://entities/vehicles/net/VehicleSpawnerSetup.gd") as Script
	var holder := Node3D.new()
	root.add_child(holder)
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(400, 1, 400)
	cs.shape = bs
	ground.add_child(cs)
	ground.position = Vector3(0, -0.5, 0)
	holder.add_child(ground)
	for t: StringName in [&"veh_spin_scooter", &"veh_turbo_gator", &"veh_pupd_interceptor", &"veh_boilermaker_special"]:
		var ps: PackedScene = load(String(setup.call(&"scene_path_for", t))) as PackedScene
		for k: int in range(3):
			await process_frame
			var t0: int = Time.get_ticks_usec()
			var n: Node = ps.instantiate()
			var t1: int = Time.get_ticks_usec()
			n.call(&"apply_spawn_data", {"t": String(t), "p": Vector3(20.0 * k, 1.0, 0.0), "yaw": 0.0, "id": 5000 + k})
			var t2: int = Time.get_ticks_usec()
			(vc.get(&"perf_marks") as Dictionary).clear()
			holder.add_child(n)
			var t3: int = Time.get_ticks_usec()
			print("PROBE %s #%d inst=%.2f apply=%.2f add_child=%.2f | %s" % [t, k,
				float(t1 - t0) / 1000.0, float(t2 - t1) / 1000.0, float(t3 - t2) / 1000.0, _ml(vc)])
			# Remove from the global pump queue's reach: run stages here, timed.
			for s: int in range(4):
				var ts: int = Time.get_ticks_usec()
				n.call(&"_run_build_stage")
				print("PROBE   stage%d=%.2f | %s" % [s, float(Time.get_ticks_usec() - ts) / 1000.0, _ml(vc)])
			if k == 0:
				var a: int = Time.get_ticks_usec()
				var c1: int = n.get_method_list().size()
				var b: int = Time.get_ticks_usec()
				var c2: int = (n.get_script() as Script).get_script_method_list().size()
				var c: int = Time.get_ticks_usec()
				var ac: int = n.get_method_argument_count(&"apply_damage")
				var d: int = Time.get_ticks_usec()
				print("PROBE   sig: get_method_list=%.2f (%d) get_script_method_list=%.2f (%d) get_method_argument_count=%.3f (%d)" % [
					float(b - a) / 1000.0, c1, float(c - b) / 1000.0, c2, float(d - c) / 1000.0, ac])
			await process_frame
			n.queue_free()
			await process_frame
	quit(0)
