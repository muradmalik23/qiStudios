extends SceneTree
## HUD draw-cost bench (headless OK: GDScript _draw cost is what we're after, the dummy renderer makes the
## draw_* calls themselves ~free, so treat numbers as a lower bound of the real main-thread cost).
##   godot --headless --audio-driver Dummy --path . -s res://tests/pve/hud/draw_cost_bench.gd -- --scenario=calm
## Prints, per widget:  natural redraws/s in the scenario, and forced-redraw cost (median frame delta vs baseline).
const N := 160

var _counts: Dictionary = {}

func _initialize() -> void:
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _median_frame(n: int, force: CanvasItem) -> float:
	var ts := PackedFloat64Array()
	var last := Time.get_ticks_usec()
	for i in n:
		if force != null:
			force.queue_redraw()
		await process_frame
		var now := Time.get_ticks_usec()
		ts.append(float(now - last) / 1000.0)
		last = now
	var a := Array(ts)
	a.sort()
	return float(a[a.size() / 2])

func _run() -> void:
	var ps: PackedScene = load("res://tests/pve/hud/HudPreview.tscn")
	var pv := ps.instantiate()
	root.add_child(pv)
	await _frames(90)
	var hud: Node = root.find_children("*", "CanvasLayer", true, false).filter(func(n): return n.has_method("show_prompt")).front()
	var widgets: Array = []
	for n in hud.find_children("*", "Control", true, false):
		if n.has_method("apply_state") and n.has_method("on_settings_changed"):
			widgets.append(n)
			_counts[n] = 0
			n.draw.connect(func(): _counts[n] = int(_counts[n]) + 1)
	await _frames(30)
	for k in _counts:
		_counts[k] = 0
	var t0 := Time.get_ticks_usec()
	await _frames(240)
	var secs := float(Time.get_ticks_usec() - t0) / 1e6
	var base_a := await _median_frame(N, null)
	var rows: Array = []
	for w in widgets:
		var base := await _median_frame(N / 2, null)
		var forced := await _median_frame(N, w)
		rows.append([w.name, float(_counts[w]) / secs, forced - base, w.is_visible_in_tree()])
	rows.sort_custom(func(a, b): return a[2] > b[2])
	print("BENCH scenario=%s base_frame=%.3f ms (natural window %.2f s)" % [OS.get_cmdline_user_args(), base_a, secs])
	for r in rows:
		print("BENCH %-18s visible=%-5s redraws/s=%6.1f  forced_draw_cost=%7.3f ms" % [r[0], str(r[3]), r[1], r[2]])
	pv.queue_free()
	await _frames(5)
	quit(0)
