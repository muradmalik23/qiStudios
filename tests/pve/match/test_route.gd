extends SceneTree
## Route generation: run with
##   Godot --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_route.gd

const MatchRoute := preload("res://gameplay/match/MatchRoute.gd")

var _fails: int = 0
var _passes: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", msg)


func _init() -> void:
	var defs_sets: Array = [{"label": "builtin", "defs": {}}]
	if ResourceLoader.exists("res://gameplay/match/SectorDefs.gd"):
		var sd: Script = load("res://gameplay/match/SectorDefs.gd")
		if sd != null and sd.can_instantiate():
			var rd: Variant = sd.call(&"get_route_defs")
			if rd is Dictionary:
				defs_sets.append({"label": "SectorDefs", "defs": rd})
	print("route defs sets: ", defs_sets.map(func(d: Dictionary) -> String: return d["label"]))
	for ds: Dictionary in defs_sets:
		_run_set(str(ds["label"]), ds["defs"])
	print("route tests: %d checks passed, %d failed" % [_passes, _fails])
	if _fails == 0:
		print("PASS: test_route")
	quit(1 if _fails > 0 else 0)


func _run_set(label: String, defs: Dictionary) -> void:
	for m: StringName in [&"short", &"full", &"dead"]:
		var distinct: Dictionary = {}
		var mids: Dictionary = {}
		var firsts: Dictionary = {}
		for seed_v: int in range(0, 400):
			var r: Dictionary = MatchRoute.build(m, seed_v, defs)
			var r2: Dictionary = MatchRoute.build(m, seed_v, defs)
			var tag: String = "%s/%s/seed %d" % [label, m, seed_v]
			_check(var_to_str(r) == var_to_str(r2), "%s: not deterministic" % tag)
			var errs: Array = MatchRoute.validate(r)
			_check(errs.is_empty(), "%s: validate() -> %s" % [tag, str(errs)])
			var secs: Array = r.get("sectors", [])
			var want_n: int = {&"short": 2, &"full": 3, &"dead": 4}[m]
			_check(secs.size() == want_n, "%s: %d sectors (want %d)" % [tag, secs.size(), want_n])
			var uniq: Dictionary = {}
			var has_res: bool = false
			for s: Variant in secs:
				var sid := StringName(str(s))
				uniq[sid] = true
				_check(sid in MatchRoute.POOL, "%s: %s not in pool" % [tag, sid])
				if sid == &"S4" or sid == &"S5":
					has_res = true
			_check(uniq.size() == secs.size(), "%s: duplicate sectors %s" % [tag, str(secs)])
			_check(has_res, "%s: no S4/S5 in %s" % [tag, str(secs)])
			_check(secs.is_empty() or StringName(str(secs[0])) != &"S6", "%s: S6 first %s" % [tag, str(secs)])
			# Nearest-neighbour: the first sector is the closest one to the hub (unless that one is S6).
			if secs.size() > 1:
				var hub: Vector3 = MatchRoute.HUB
				var best: StringName = &""
				var best_d: float = INF
				for s: Variant in secs:
					var sid2 := StringName(str(s))
					if sid2 == &"S6":
						continue
					var c: Vector3 = MatchRoute.center_of(sid2, defs)
					var d: float = Vector2(c.x - hub.x, c.z - hub.z).length()
					if d < best_d:
						best_d = d
						best = sid2
				_check(StringName(str(secs[0])) == best, "%s: first %s is not nearest-to-hub %s" % [tag, secs[0], best])
			var steps: Array = r.get("steps", [])
			var final_boss: StringName = StringName(str(r.get("final_boss", "")))
			var mid: StringName = StringName(str(r.get("mid_boss", "")))
			if m == &"short":
				_check(final_boss == &"union_mainframe", "%s: final %s" % [tag, final_boss])
				_check(mid == &"", "%s: unexpected mid boss %s" % [tag, mid])
				_check(steps.size() == 3, "%s: %d steps (want 3)" % [tag, steps.size()])
			else:
				_check(final_boss == &"carillon_overlord", "%s: final %s" % [tag, final_boss])
				_check(mid in MatchRoute.MID_BOSS_ALLOWED and mid != final_boss, "%s: bad mid boss %s" % [tag, mid])
				var want_steps: int = want_n + (3 if m == &"dead" else 2)
				_check(steps.size() == want_steps, "%s: %d steps (want %d)" % [tag, steps.size(), want_steps])
				var mid2: StringName = StringName(str(r.get("mid_boss_2", "")))
				if m == &"dead":
					_check(mid2 in MatchRoute.MID_BOSS_ALLOWED and mid2 != mid and mid2 != final_boss,
						"%s: bad 2nd mid boss %s (mid %s)" % [tag, mid2, mid])
					if steps.size() > 4:
						var s4: Dictionary = steps[4]
						_check(StringName(str(s4.get("kind", ""))) == &"boss" and StringName(str(s4.get("id", ""))) == mid2
							and not bool(s4.get("final", false)) and StringName(str((steps[3] as Dictionary).get("kind", ""))) == &"sector",
							"%s: step 4 is not the 2nd mid boss after sector 3: %s" % [tag, str(s4)])
					mids["2:" + String(mid2)] = true
				else:
					_check(mid2 == &"", "%s: unexpected 2nd mid boss %s" % [tag, mid2])
				if steps.size() > 2:
					var s2: Dictionary = steps[2]
					_check(StringName(str(s2.get("kind", ""))) == &"boss" and StringName(str(s2.get("id", ""))) == mid,
						"%s: step 2 is not the mid boss: %s" % [tag, str(s2)])
				# Mid boss borders the route when any route sector lists bosses.
				var bordering: Array = []
				for s: Variant in secs:
					for b: Variant in MatchRoute.bosses_of(StringName(str(s)), defs):
						var bid := StringName(str(b))
						if bid != final_boss and bid in MatchRoute.MID_BOSS_ALLOWED:
							bordering.append(bid)
				if not bordering.is_empty():
					_check(mid in bordering, "%s: mid %s not bordering %s" % [tag, mid, str(bordering)])
				mids[mid] = true
			if not steps.is_empty():
				var last: Dictionary = steps[steps.size() - 1]
				_check(StringName(str(last.get("kind", ""))) == &"boss" and bool(last.get("final", false))
					and StringName(str(last.get("id", ""))) == final_boss, "%s: last step not final boss: %s" % [tag, str(last)])
				for i: int in steps.size():
					_check(int((steps[i] as Dictionary).get("index", -1)) == i, "%s: step %d index mismatch" % [tag, i])
					_check((steps[i] as Dictionary).get("arena") is Vector3, "%s: step %d arena not Vector3" % [tag, i])
			distinct[str(secs)] = true
			if not secs.is_empty():
				firsts[str(secs[0])] = true
		print("%s %s: %d distinct routes over 400 seeds; first sectors %s; mid bosses %s" % [label, m, distinct.size(), str(firsts.keys()), str(mids.keys())])
		_check(distinct.size() >= 3, "%s/%s: only %d distinct routes" % [label, m, distinct.size()])
