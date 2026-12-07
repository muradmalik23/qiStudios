extends SceneTree
## Monte Carlo gate for the economy tuning (gameplay/match/EconomySim.gd, ECONOMY_TUNING.md).
## Full Semester, 200 seeds per player count: p50 earned at end of sector A and at mid-boss start within ±15% of
## 1,800 / 4,000; total p50 within 6,500–7,500. Also checks spending-power sanity and that
## Economy.EXPECTED_CHECKPOINTS (what Match's integration test reads) still matches the sim (±3%).
## Prints the full table (Full / Short / Dead).

const Economy := preload("res://gameplay/match/Economy.gd")
const EconomySim := preload("res://gameplay/match/EconomySim.gd")
const SEEDS := 200
## 2 Rare weapons (900 × 2.0 each) + 3 mods (~550 avg) + consumables/perks (~1,000). GDD §6.
const SINK_PACKAGE := 2 * 900 * 2 + 1650 + 1000

var _fails := 0


func _check(cond: bool, name: String, detail := "") -> void:
	if cond:
		print("PASS: ", name, ("  " + detail) if detail != "" else "")
	else:
		_fails += 1
		print("FAIL: ", name, ("  " + detail) if detail != "" else "")


func _init() -> void:
	var t0 := Time.get_ticks_msec()
	var sim = EconomySim.new()
	var tgt: Dictionary = Economy.TARGETS[&"full"]
	var tol: float = Economy.TARGET_TOLERANCE
	var expected_dump := {}
	for mode in [&"full", &"short", &"dead"]:
		expected_dump[mode] = {}
		for pl in range(1, 6):
			var r: Dictionary = sim.run_mode(mode, pl, SEEDS)
			var c: Dictionary = r[&"checkpoints"]
			var a := roundi(c[&"sector_a"][&"p50"]) if c.has(&"sector_a") else 0
			var m := roundi(c[&"pre_mid"][&"p50"]) if c.has(&"pre_mid") else 0
			var tot := roundi(c[&"total"][&"p50"]) if c.has(&"total") else 0
			expected_dump[mode][pl] = {&"sector_a": a, &"pre_mid": m, &"total": tot}
			if mode == &"full":
				_check(absf(a / float(tgt[&"sector_a"]) - 1.0) <= tol, "full %dp sector A p50" % pl, "%d vs %d ±15%%" % [a, tgt[&"sector_a"]])
				_check(absf(m / float(tgt[&"pre_mid"]) - 1.0) <= tol, "full %dp pre-mid p50" % pl, "%d vs %d ±15%%" % [m, tgt[&"pre_mid"]])
				_check(tot >= int(tgt[&"total_min"]) and tot <= int(tgt[&"total_max"]), "full %dp total p50" % pl,
					"%d in [%d, %d]" % [tot, tgt[&"total_min"], tgt[&"total_max"]])
				_check(tot >= SINK_PACKAGE, "full %dp total covers 2 Rare + 3 mods + consumables" % pl, "%d >= %d" % [tot, SINK_PACKAGE])
				_check(float(r[&"kill_share_p50"]) >= 0.12 and float(r[&"kill_share_p50"]) <= 0.5, "full %dp kill share sane" % pl,
					"%d%%" % roundi(r[&"kill_share_p50"] * 100.0))
			elif mode == &"short":
				_check(tot >= 3000 and tot <= 5500, "short %dp total p50 sane" % pl, "%d" % tot)
			else:
				_check(tot >= int(tgt[&"total_max"]), "dead %dp total p50 above full" % pl, "%d" % tot)
			# Stale-constant guard: Match's integration test reads Economy.expected_checkpoints().
			var exp: Dictionary = Economy.expected_checkpoints(mode, pl)
			if Economy.EXPECTED_CHECKPOINTS.has(mode):
				var ok := true
				for k in [&"sector_a", &"pre_mid", &"total"]:
					var sv: int = expected_dump[mode][pl][k]
					if sv > 0 and absf(float(exp.get(k, 0)) / float(sv) - 1.0) > 0.03:
						ok = false
				_check(ok, "%s %dp EXPECTED_CHECKPOINTS matches sim (±3%%)" % [mode, pl], "const %s sim %s" % [exp, expected_dump[mode][pl]])
	print("")
	print("Economy.PAYOUTS = ", Economy.PAYOUTS, "  KILL_BB_MULT = ", Economy.KILL_BB_MULT, "  STARTING_BB = ", Economy.STARTING_BB)
	print(sim.format_table([&"full", &"short", &"dead"], SEEDS))
	print("EXPECTED: ", expected_dump)
	print("sim ms=%d" % (Time.get_ticks_msec() - t0))
	print("economy sim tests: %s" % ("ALL PASS" if _fails == 0 else "%d FAILED" % _fails))
	quit(0 if _fails == 0 else 1)
