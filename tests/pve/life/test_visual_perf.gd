extends SceneTree
## Headless CPU micro-benchmark for StudentRig ticking (life team, NPC visuals).
## Prints PERF lines: microseconds per rig per tick for each anim state, and per LOD tier when
## set_anim_lod() exists. Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/life/test_visual_perf.gd

const SA := preload("res://entities/npcs/visual/StudentAppearance.gd")
const RIG := preload("res://entities/npcs/visual/StudentRig.gd")
const N_RIGS := 24
const FRAMES := 240
const DT := 1.0 / 60.0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var rigs: Array = []
	for i in N_RIGS:
		var p := SA.random_profile(3000 + i * 17)
		var st: Node3D = SA.build_student(p)
		root.add_child(st)
		rigs.append(st)
	var states := [&"idle", &"walk", &"run", &"phone", &"chat", &"sit_bench", &"sit_ground", &"lie_lawn", &"cower"]
	var total := 0.0
	for s in states:
		var us := _bench(rigs, s, -1)
		total += us
		print("PERF state %-10s %.2f us/rig/tick (tier 0)" % [s, us])
	print("PERF mean over states %.2f us/rig/tick; 24 rigs = %.3f ms/frame" % [total / states.size(), total / states.size() * N_RIGS / 1000.0])
	if (rigs[0] as Object).has_method("set_anim_lod"):
		for tier in [0, 1, 2]:
			var t_sum := 0.0
			for s in [&"walk", &"chat", &"sit_bench"]:
				t_sum += _bench(rigs, s, tier)
			print("PERF tier %d mean(walk,chat,sit_bench) %.2f us/rig/tick" % [tier, t_sum / 3.0])
		for r in rigs:
			r.set_anim_lod(0)
	# allocation proxy: static memory delta over two consecutive 600-frame windows (should stay ~flat)
	for w in 2:
		var m0 := OS.get_static_memory_usage()
		for f in 600:
			for r in rigs:
				(r as Node).tick(DT)
		print("PERF static mem delta window %d (600 frames x 24 rigs): %d bytes" % [w, OS.get_static_memory_usage() - m0])
	for r in rigs:
		(r as Node).queue_free()
	quit(0)


func _bench(rigs: Array, s: StringName, tier: int) -> float:
	for r in rigs:
		r.set_anim(s, 1.4)
		if tier >= 0:
			r.set_anim_lod(tier)
		r.tick(0.5)  # finish blend
		r.tick(0.5)
	var t0 := Time.get_ticks_usec()
	for f in FRAMES:
		for r in rigs:
			(r as Node).tick(DT)
	var el := float(Time.get_ticks_usec() - t0)
	return el / float(FRAMES * rigs.size())
