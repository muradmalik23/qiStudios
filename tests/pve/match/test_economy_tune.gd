extends SceneTree
## Tuning helper (not a gate). Grid-searches payout values with EconomySim.tune() and prints sim tables.
## Run: godot --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_economy_tune.gd -- [args]
## Args: seeds=60  grid=1|0  table=1|0  k=0.4,0.5  mid=1500  fin=0  (grid filters)
##       eval=obj,sector,stop,raid,nodown,mid,fin,k  -> prints the Full/Short/Dead table for that explicit table

const Economy := preload("res://gameplay/match/Economy.gd")
const EconomySim := preload("res://gameplay/match/EconomySim.gd")


func _floats(s: String) -> Array:
	var out := []
	for x in s.split(","):
		out.append(float(x))
	return out


func _round25(v: float) -> int:
	return roundi(v / 25.0) * 25


func _init() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var seeds := int(args.get("seeds", "60"))
	var sim = EconomySim.new()
	var t0 := Time.get_ticks_msec()
	if args.has("eval"):
		var v := _floats(args["eval"])
		var pay := {&"objective": int(v[0]), &"sector": int(v[1]), &"rest_stop": int(v[2]), &"raid": int(v[3]),
			&"no_down": int(v[4]), &"boss": int(v[5]), &"final_boss": int(v[6]), &"squirrel_core": 25}
		print("EVAL ", pay, " k=", v[7])
		print(sim.format_table([&"full", &"short", &"dead"], seeds, pay, float(v[7])))
		quit(0)
		return
	if args.get("grid", "1") == "1":
		var opts := {}
		if args.has("k"):
			opts[&"k"] = _floats(args["k"])
		if args.has("mid"):
			opts[&"mid"] = _floats(args["mid"])
		if args.has("fin"):
			opts[&"fin"] = _floats(args["fin"])
		var best: Array = sim.tune(seeds, 8, opts)
		print("TUNE top candidates (mean-based, Full Semester, seeds=%d, opts=%s):" % [seeds, opts])
		for b in best:
			print("  err=%.4f worst=%.3f k=%.2f s=%.2f (obj %d sector %d stop %d nodown %d) r=%.2f (raid %d) mid=%d final=%d" % [
				b.err, b.worst, b.k, b.s, roundi(250 * b.s), roundi(600 * b.s), roundi(300 * b.s), roundi(250 * b.s),
				b.r, roundi(200 * b.r), b.mid, b.final])
		if not best.is_empty():
			var b: Dictionary = best[0]
			var pay := {&"objective": _round25(250 * b.s), &"sector": _round25(600 * b.s), &"rest_stop": _round25(300 * b.s),
				&"no_down": _round25(250 * b.s), &"raid": _round25(200 * b.r), &"boss": int(b.mid), &"final_boss": int(b.final),
				&"squirrel_core": 25}
			print("BEST (rounded) ", pay, " k=", b.k)
			print(sim.format_table([&"full"], seeds, pay, b.k))
		print("tune ms=%d" % (Time.get_ticks_msec() - t0))
	if args.get("table", "1") == "1":
		print("CURRENT Economy.PAYOUTS ", Economy.PAYOUTS, " k=", Economy.KILL_BB_MULT)
		print(sim.format_table([&"full", &"short", &"dead"], seeds))
	print("total ms=%d" % (Time.get_ticks_msec() - t0))
	quit(0)
