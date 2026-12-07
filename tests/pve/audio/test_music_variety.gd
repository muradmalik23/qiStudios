extends SceneTree
## Procedural score variety: per state, over 5 minutes of bars (and two seeds):
##  - no window of 4 consecutive bar signatures repeats within 90 s (no literal loop);
##  - >= 3 distinct keys and >= 3 distinct section types;
##  - phrases change at least every 8 bars (evolving patterns);
##  - explore has silence gaps of 20-60 s between pieces;
##  - boss quotes the Hail Purdue motif in some (not all) bars; the Carillon variant also exists.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/audio/test_music_variety.gd

const Composer := preload("res://audio/music/ProceduralComposer.gd")

const STATES := [&"menu", &"explore", &"combat", &"boss", &"rest_stop", &"boss_carillon"]
const SEEDS := [1912, 77031]
const SPAN_SEC := 300.0
const NO_REPEAT_SEC := 90.0

var fails := 0
var report: PackedStringArray = []


func check(cond: bool, msg: String) -> void:
	var line := ("PASS: " if cond else "FAIL: ") + msg
	print(line)
	report.append(line)
	if not cond:
		fails += 1


func _init() -> void:
	var t_all := Time.get_ticks_msec()
	for seed in SEEDS:
		for st in STATES:
			_check_state(st, seed)
	# determinism: same seed -> same signatures after a cache flush
	var a: Array = []
	for b in range(40):
		a.append(Composer.bar_signature(&"combat", b, 5))
	Composer.clear_cache()
	var same := true
	for b in range(40):
		if Composer.bar_signature(&"combat", b, 5) != a[b]:
			same = false
	check(same, "bar_signature is deterministic for a given (state, bar, seed) across cache flushes")
	var diff := 0
	for b in range(40):
		if Composer.bar_signature(&"combat", b, 6) != a[b]:
			diff += 1
	check(diff >= 30, "a different seed gives a different score (%d/40 bars differ)" % diff)
	var summary := "music_variety: %s (%d failures, rerolls=%d, %.1f s)" % ["OK" if fails == 0 else "FAILED", fails, Composer.reroll_count, (Time.get_ticks_msec() - t_all) / 1000.0]
	print(summary)
	report.append(summary)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://build/logs/audio"))
	var f := FileAccess.open("res://build/logs/audio/music_variety.log", FileAccess.WRITE)
	if f:
		f.store_string("\n".join(report) + "\n")
		f.close()
	quit(1 if fails > 0 else 0)


func _check_state(st: StringName, seed: int) -> void:
	var tsec := 0.0
	var b := 0
	var sigs: Array = []
	var times: Array = []
	var infos: Array = []
	while tsec < SPAN_SEC:
		var inf: Dictionary = Composer.bar_info(st, b, seed)
		sigs.append(Composer.bar_signature(st, b, seed))
		times.append(tsec)
		infos.append(inf)
		tsec += float(inf["bar_sec"])
		b += 1
	var n := sigs.size()
	var tag := "%s/seed %d" % [st, seed]
	# ---- 4-bar windows
	var seen: Dictionary = {}
	var min_gap := INF
	var windows := 0
	var violations := 0
	for i in range(n - 3):
		if int(sigs[i]) == 0 or int(sigs[i + 1]) == 0 or int(sigs[i + 2]) == 0 or int(sigs[i + 3]) == 0:
			continue   # windows touching silence (explore gaps) are not "content"
		windows += 1
		var h := "%d,%d,%d,%d" % [sigs[i], sigs[i + 1], sigs[i + 2], sigs[i + 3]]
		if seen.has(h):
			var gap: float = float(times[i]) - float(seen[h])
			min_gap = minf(min_gap, gap)
			if gap < NO_REPEAT_SEC:
				violations += 1
		seen[h] = times[i]
	var unique_bars := {}
	for s in sigs:
		if int(s) != 0:
			unique_bars[s] = true
	check(violations == 0 and windows > 20, "%s: %d bars / %d windows over %.0f s, no 4-bar window repeats within %.0f s (closest repeat: %s, distinct bars %d)" % [tag, n, windows, SPAN_SEC, NO_REPEAT_SEC, ("none" if min_gap == INF else "%.0f s" % min_gap), unique_bars.size()])
	# ---- stricter: notes-only signature (onset, instrument, pitch; ignores velocity/duration), so humanized
	# dynamics alone cannot make a looped bar count as "new"
	var nsigs: Array = []
	for i in range(n):
		var flat: Array = []
		for e in Composer.get_bar(st, i, seed)["events"]:
			if int(e[3]) >= 1000:
				continue   # ignore the near-silent uniqueness nudge
			flat.append(int(round(float(e[0]) * 8.0)) * 100000 + int(e[2]) * 1000 + int(e[3]))
		flat.sort()
		nsigs.append(0 if flat.is_empty() else hash(flat))
	var nseen: Dictionary = {}
	var nviol := 0
	var nmin := INF
	for i in range(n - 3):
		if int(nsigs[i]) == 0 or int(nsigs[i + 1]) == 0 or int(nsigs[i + 2]) == 0 or int(nsigs[i + 3]) == 0:
			continue
		var h2 := "%d,%d,%d,%d" % [nsigs[i], nsigs[i + 1], nsigs[i + 2], nsigs[i + 3]]
		if nseen.has(h2):
			var g2: float = float(times[i]) - float(nseen[h2])
			nmin = minf(nmin, g2)
			if g2 < NO_REPEAT_SEC:
				nviol += 1
		nseen[h2] = times[i]
	var ndistinct := {}
	for s in nsigs:
		if int(s) != 0:
			ndistinct[s] = true
	check(nviol == 0, "%s: notes-only check: no 4-bar note-pattern repeat within %.0f s (closest: %s, distinct note-bars %d/%d)" % [tag, NO_REPEAT_SEC, ("none" if nmin == INF else "%.0f s" % nmin), ndistinct.size(), unique_bars.size()])
	# ---- keys / sections
	var keys := {}
	var sections := {}
	for inf in infos:
		if not bool(inf.get("silent", false)):
			keys[str(inf["key"])] = true
			sections[inf["section"]] = true
	check(keys.size() >= 3 and sections.size() >= 3, "%s: %d keys %s, %d section types %s" % [tag, keys.size(), str(keys.keys()), sections.size(), str(sections.keys())])
	# ---- phrase evolution (patterns re-rolled at least every 8 bars)
	var run := 0
	var max_run := 0
	var prev := ""
	for inf in infos:
		var k := "%s|%s|%s" % [inf.get("piece", -1), inf.get("section_idx", -1), inf.get("phrase", -1)]
		if bool(inf.get("silent", false)):
			k = "gap"
		run = run + 1 if k == prev else 1
		prev = k
		if k != "gap":
			max_run = maxi(max_run, run)
	check(max_run <= 8, "%s: longest unchanged phrase = %d bars (<= 8)" % [tag, max_run])
	# ---- explore silence gaps
	if st == &"explore":
		var gaps: Array = []
		var cur := 0.0
		for i in range(n):
			if bool(infos[i].get("silent", false)):
				cur += float(infos[i]["bar_sec"])
			elif cur > 0.0:
				gaps.append(cur)
				cur = 0.0
		if cur > 0.0:
			gaps.append(cur)   # trailing gap may be cut by the window
		var ok := gaps.size() >= 1
		var bar_max: float = 240.0 / 60.0
		for gi in range(gaps.size()):
			var g: float = gaps[gi]
			var truncated: bool = gi == gaps.size() - 1 and bool(infos[n - 1].get("silent", false))
			if g < 20.0 - 0.01 and not truncated:
				ok = false
			if g > 60.0 + bar_max:
				ok = false
		var gs: PackedStringArray = []
		for g in gaps:
			gs.append("%.1f" % g)
		check(ok, "%s: silence gaps between pieces (s): [%s] (each 20-60 s)" % [tag, ", ".join(gs)])
	# ---- boss motif
	if st == &"boss" or st == &"boss_carillon":
		var m := 0
		for inf in infos:
			if bool(inf.get("motif", false)):
				m += 1
		check(m > 0 and m < n, "%s: Hail Purdue motif quoted in %d of %d bars" % [tag, m, n])
