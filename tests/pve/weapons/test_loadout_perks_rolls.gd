extends SceneTree
## A-data: (a) Loadout effective mag (mag_size perk multiplier) on fill/clamp/refill/sync; (b) mod roll scaling in
## WeaponDB.compute_stats via entry.state.mod_rolls.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_loadout_perks_rolls.gd

const Loadout := preload("res://entities/weapons/Loadout.gd")
const WeaponDB := preload("res://data/weapons/weapon_db.gd")

var _fails := 0
var _checks := 0
var _src_val: Variant = 1.0


func _ck(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		print("FAIL: ", msg)


func _near(a, b, eps := 0.0005) -> bool:
	return absf(float(a) - float(b)) <= eps


func _src() -> Variant:
	return _src_val


func _initialize() -> void:
	_rolls()
	_mag()
	if _fails == 0:
		print("PASS: test_loadout_perks_rolls (%d checks)" % _checks)
		quit(0)
	else:
		print("FAIL: test_loadout_perks_rolls %d/%d checks failed" % [_fails, _checks])
		quit(1)


func _rolls() -> void:
	var oc := [&"overclocked_coil"]
	var fixed := WeaponDB.compute_stats(&"zucrow_carbine", 0, oc)
	_ck(_near(fixed["damage"], 24 * 1.12) and _near(fixed["spread_deg"], 1.6 * 1.1), "no roll = fixed mods.json value")
	_ck((fixed["mod_rolls"] as Dictionary).is_empty(), "no roll -> stats.mod_rolls empty")
	var mid := WeaponDB.compute_stats(&"zucrow_carbine", 0, oc, {"overclocked_coil": 0.5})
	_ck(_near(mid["damage"], fixed["damage"]) and _near(mid["spread_deg"], fixed["spread_deg"]), "roll 0.5 = fixed value")
	var hi := WeaponDB.compute_stats(&"zucrow_carbine", 0, oc, {"overclocked_coil": 1.0})
	_ck(_near(hi["damage"], 24 * (1.0 + 0.12 * 1.2)) and _near(hi["spread_deg"], 1.6 * (1.0 + 0.1 * 1.2)), "roll 1 = 120%% magnitude (%s)" % hi["damage"])
	_ck(_near(hi["mod_rolls"].get("overclocked_coil", -1), 1.0), "stats.mod_rolls reports applied roll")
	var lo := WeaponDB.compute_stats(&"zucrow_carbine", 0, oc, {&"overclocked_coil": 0.0})
	_ck(_near(lo["damage"], 24 * (1.0 + 0.12 * 0.8)), "roll 0 = 80%% magnitude, StringName key ok (%s)" % lo["damage"])
	var cl := WeaponDB.compute_stats(&"zucrow_carbine", 0, oc, {"overclocked_coil": 7.0})
	_ck(_near(cl["damage"], hi["damage"]), "roll clamped to 1")
	for junk in ["x", NAN, INF, null, [1]]:
		var j := WeaponDB.compute_stats(&"zucrow_carbine", 0, oc, {"overclocked_coil": junk})
		_ck(_near(j["damage"], fixed["damage"]), "junk roll %s -> fixed" % str(junk))
	_ck(_near(WeaponDB.mod_roll_factor({}, -1.0), 1.0) and _near(WeaponDB.mod_roll_factor({"roll_spread": 0.5}, 1.0), 1.5), "roll_factor + per-mod roll_spread")
	# additive effect (rivet bb_per_kill 3) and below-1 mult (library_mode aggro 0.5) and stat mult (extended mag)
	var rv1 := WeaponDB.compute_stats(&"zucrow_carbine", 0, [&"lucky_gold_rivet"], {"lucky_gold_rivet": 1.0})
	var rv0 := WeaponDB.compute_stats(&"zucrow_carbine", 0, [&"lucky_gold_rivet"], {"lucky_gold_rivet": 0.0})
	_ck(_near(rv1["mod_effects"]["bb_per_kill"], 3.0) and _near(rv0["mod_effects"]["bb_per_kill"], 3.0), "rivet roll_spread 0 -> flat 3 at any roll")
	var lm := WeaponDB.compute_stats(&"zucrow_carbine", 0, [&"library_mode"], {"library_mode": 1.0})
	_ck(_near(lm["mod_effects"]["aggro_radius_mult"], 1.0 - 0.5 * 1.2), "library mode roll 1 -> aggro x0.4")
	var em := WeaponDB.compute_stats(&"zucrow_carbine", 0, [&"extended_mag"], {"extended_mag": 1.0})
	_ck(int(em["mag"]) == roundi(36 * (1.0 + 0.35 * 1.2)), "extended mag roll 1 -> %s" % em["mag"])
	# Loadout reads entry.state.mod_rolls
	var l = Loadout.starter()
	_ck(l.apply_mod(&"primary", &"overclocked_coil"), "apply coil")
	_ck(_near(l.stats(&"primary")["damage"], fixed["damage"]), "loadout no roll")
	l.get_entry(&"primary")["state"]["mod_rolls"] = {"overclocked_coil": 1.0}
	l.invalidate(&"primary")
	_ck(_near(l.stats(&"primary")["damage"], hi["damage"]), "loadout picks up state.mod_rolls after invalidate")
	var n = Loadout.new()
	n.from_net(l.to_net())
	_ck(_near(n.stats(&"primary")["damage"], hi["damage"]), "mod_rolls survive to_net/from_net")


func _mag() -> void:
	var l = Loadout.starter()
	_ck(_near(l.effective_max_mag(&"primary"), 36) and _near(l.mag_mult(), 1.0), "default mult 1")
	l.perk_mag_mult = 1.25
	_ck(_near(l.effective_max_mag(&"primary"), 45), "perk 1.25 -> 45")
	_ck(_near(l.effective_max_mag(&"gadget1"), 3), "gadgets not perk-scaled")
	l.refill(1.0)
	_ck(_near(l.get_entry(&"primary")["mag"], 45), "refill fills to effective mag")
	l.apply_mod(&"secondary", &"long_bore")   # triggers _clamp_entry on secondary only
	l.get_entry(&"primary")["mag"] = 45.0
	l._clamp_entry(&"primary")
	_ck(_near(l.get_entry(&"primary")["mag"], 45), "clamp keeps perked mag")
	l.get_entry(&"primary")["mag"] = 999.0
	l._clamp_entry(&"primary")
	_ck(_near(l.get_entry(&"primary")["mag"], 45), "clamp caps at effective mag")
	# sync: source set before from_net keeps perked mag; without it clamps to base
	var net: Dictionary = l.to_net()
	var c = Loadout.new()
	c.mag_mult_source = _src
	_src_val = 1.25
	c.from_net(net)
	_ck(_near(c.get_entry(&"primary")["mag"], 45), "from_net with source keeps 45")
	var c2 = Loadout.new()
	c2.from_net(net)
	_ck(_near(c2.get_entry(&"primary")["mag"], 36), "from_net without perk clamps to 36")
	# refresh_mag_mult tops full mags up / clamps down
	var r = Loadout.starter()
	r.mag_mult_source = _src
	_src_val = 1.5
	r.refresh_mag_mult()
	_ck(_near(r.get_entry(&"primary")["mag"], 54), "refresh: full mag topped to 54")
	_ck(_near(r.get_entry(&"gadget1")["mag"], 3), "refresh: gadget untouched")
	r.get_entry(&"primary")["mag"] = 20.0
	_src_val = 2.0
	r.refresh_mag_mult()
	_ck(_near(r.get_entry(&"primary")["mag"], 20), "refresh: partial mag not topped")
	_src_val = 1.0
	r.refresh_mag_mult()
	_ck(_near(r.get_entry(&"primary")["mag"], 20), "refresh down: 20 <= 36 kept")
	r.get_entry(&"primary")["mag"] = 72.0
	r.refresh_mag_mult()
	r._clamp_entry(&"primary")
	_ck(_near(r.get_entry(&"primary")["mag"], 36), "back to 1.0 clamps to 36")
	for junk in ["x", NAN, -2.0, null]:
		_src_val = junk
		_ck(_near(r.mag_mult(), 1.0), "junk source %s -> 1.0" % str(junk))
	_src_val = 99.0
	_ck(_near(r.mag_mult(), 10.0), "source clamped to 10")
	# base stats unchanged (rig applies perk on top of loadout.stats)
	_ck(int(r.stats(&"primary")["mag"]) == 36, "stats() stays base mag")
	# B's report: fresh Loadout + from_net at mult 1.5, then a decrease must still clamp (no pre-refresh workaround)
	var f = Loadout.new()
	f.mag_mult_source = _src
	_src_val = 1.5
	var src_lo = Loadout.starter()
	src_lo.perk_mag_mult = 1.5
	src_lo.refill(1.0)
	f.from_net(src_lo.to_net())
	_ck(_near(f.get_entry(&"primary")["mag"], 54), "fresh from_net at 1.5 keeps 54")
	_src_val = 1.0
	f.refresh_mag_mult()
	_ck(_near(f.get_entry(&"primary")["mag"], 36), "decrease after fresh from_net clamps to 36")
	# no spurious changed signals when nothing moves (rig calls refresh every tick)
	var hits := [0]
	f.changed.connect(func(_s): hits[0] += 1)
	f.refresh_mag_mult()
	f.refresh_mag_mult()
	_ck(hits[0] == 0, "steady-state refresh emits nothing (got %d)" % hits[0])
