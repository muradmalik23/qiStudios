extends SceneTree
## landmarks-c perf probe. Usage: godot --headless --path . -s res://tests/pve/map/landmark_preview_c_perf.gd -- [cold|prewarm]
## cold: sync first build + cached second build. prewarm: prewarm_async() all, wait, then mount builds.

const BUILDERS := {
	"ross": ["res://procgen/RossAdeBuilder.gd", {"id": "relation/8706157"}],
	"mackey": ["res://procgen/MackeyArenaBuilder.gd", {"id": "way/74144839"}],
	"walc": ["res://procgen/WalcBuilder.gd", {"id": "way/508846031"}],
}


func _init() -> void:
	var mode := "cold"
	for a in OS.get_cmdline_user_args():
		mode = a
	var tdata: Variant = load("res://procgen/terrain/TerrainData.gd")
	var t0 := Time.get_ticks_usec()
	if tdata != null:
		tdata.ensure_loaded()
	print("[perf_c] terrain load ms=%.1f" % ((Time.get_ticks_usec() - t0) / 1000.0))
	var scripts := {}
	for k in BUILDERS:
		scripts[k] = load(BUILDERS[k][0])
	if mode == "prewarm":
		var tp := Time.get_ticks_usec()
		for k in BUILDERS:
			scripts[k].prewarm_async()
		print("[perf_c] prewarm dispatch ms=%.1f" % ((Time.get_ticks_usec() - tp) / 1000.0))
		var all_done := false
		while not all_done:
			all_done = true
			for k in BUILDERS:
				if not scripts[k].is_prewarm_done():
					all_done = false
			OS.delay_msec(2)
		print("[perf_c] prewarm wall ms=%.1f" % ((Time.get_ticks_usec() - tp) / 1000.0))
	for k in BUILDERS:
		for pass_i in 2:
			var tb := Time.get_ticks_usec()
			var n: Node3D = scripts[k].build(BUILDERS[k][1].duplicate())
			var ms := (Time.get_ticks_usec() - tb) / 1000.0
			var metas := []
			for m in n.get_meta_list():
				if m != "osm_ids":
					metas.append("%s=%s" % [m, n.get_meta(m)])
			print("[perf_c] %s %s pass%d ms=%.2f children=%d %s" % [mode, k, pass_i, ms, n.get_child_count(), ", ".join(metas)])
			n.free()
	var ns: Node3D = scripts["walc"].build({"id": "way/508846031", "base_y": 0.0})
	print("[perf_c] walc shifted base_y=%s floor_y=%s portal=%s mesh_y=%s" % [ns.get_meta("base_y"), ns.get_meta("floor_y"),
		ns.get_meta("portal_west"), (ns.get_child(0) as Node3D).position.y])
	ns.free()
	quit(0)
