extends SceneTree
## A-data: rarity scaling, perks, mods, category/slot limits, catalog pricing + drop weights.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_data_scaling.gd

const WeaponDB := preload("res://data/weapons/weapon_db.gd")
const Catalog := preload("res://data/weapons/catalog.gd")

var _fails := 0
var _checks := 0


func _ck(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		print("FAIL: ", msg)


func _near(a, b, eps := 0.001) -> bool:
	return absf(float(a) - float(b)) < eps


func _initialize() -> void:
	WeaponDB.reload()
	var dmg := [1.0, 1.1, 1.22, 1.36, 1.5]
	var magm := [1.0, 1.1, 1.2, 1.3, 1.4]
	var slots := [1, 1, 2, 2, 3]
	var names := ["Freshman", "Sophomore", "Junior", "Senior", "Grad Student"]
	# --- tier multipliers on every weapon
	for id in WeaponDB.all_ids():
		var base := WeaponDB.get_def(id)
		for t in 5:
			var s := WeaponDB.compute_stats(id, t)
			_ck(_near(s["damage"], float(base["damage"]) * dmg[t]), "%s t%d damage %s" % [id, t, s["damage"]])
			var mmul: float = 1.0 if base["slot"] == &"gadget" else magm[t]
			if int(base["mag"]) > 0:
				_ck(int(s["mag"]) == maxi(1, roundi(int(base["mag"]) * mmul)), "%s t%d mag %s" % [id, t, s["mag"]])
			_ck(int(s["reserve"]) == roundi(int(base["reserve"]) * mmul), "%s t%d reserve %s" % [id, t, s["reserve"]])
			_ck(int(s["mod_slots"]) == slots[t], "%s t%d mod slots" % [id, t])
			_ck(s["tier"] == t and s["tier_name"] == names[t] and s["tier_color"] is Color, "%s t%d tier fields" % [id, t])
			var rpm := float(base["rpm"])
			_ck(_near(s["fire_interval"], 60.0 / rpm if rpm > 0.0 else 0.0), "%s fire_interval" % id)
			var ap: Array = s["active_perks"]
			var want_n := 0 if t < 3 else (1 if t == 3 else 2)
			_ck(ap.size() == want_n, "%s t%d active perks %s" % [id, t, ap])
			if t >= 3:
				_ck(ap[0] == StringName(base["perks"]["senior"]["id"]), "%s senior perk id" % id)
			if t == 4:
				_ck(ap[1] == StringName(base["perks"]["grad"]["id"]), "%s grad perk id" % id)
	# spot numbers
	var c4 := WeaponDB.compute_stats(&"zucrow_carbine", 4)
	_ck(_near(c4["damage"], 36.0) and int(c4["mag"]) == 50 and int(c4["reserve"]) == 302, "carbine grad 36 dmg / 50 mag / 302 reserve, got %s/%s/%s" % [c4["damage"], c4["mag"], c4["reserve"]])
	var n2 := WeaponDB.compute_stats(&"coil_nailer_2k1", 2)
	_ck(_near(n2["params"]["alt_damage"], 45 * 1.22), "nailer junior alt_damage scales")
	_ck(_near(n2["params"]["alt_chain_radius"], 10), "non-damage params untouched")
	var sl := WeaponDB.compute_stats(&"boilermaker_sledge", 3)
	_ck(_near(sl["params"]["slam_damage"], 220 * 1.36) and _near(sl["params"]["slam_hold_sec"], 0.45) and _near(sl["charge_sec"], 0.45), "sledge senior: slam dmg scaled + Strike While Hot override")
	var so := WeaponDB.compute_stats(&"train_whistle_cannon", 4)
	_ck(_near(so["params"]["charges"], 4) and _near(so["charge_sec"], 0.4), "sonic grad charges 3*1.4=4, charge 0.4 (got %s, %s)" % [so["params"]["charges"], so["charge_sec"]])
	var te := WeaponDB.compute_stats(&"tesla_arc_rifle", 4)
	_ck(_near(te["params"]["battery"], 140) and _near(te["params"]["chains"], 4) and _near(te["params"]["stun_hold_sec"], 1.5), "tesla grad battery 140, chains 4, stun hold 1.5")
	var gr := WeaponDB.compute_stats(&"tailgate_grill", 1)
	_ck(_near(gr["params"]["briquette_dps"], 27.5) and int(gr["mag"]) == 220, "grill soph briquette_dps 27.5, fuel mag 220")
	var tb := WeaponDB.compute_stats(&"textbook_grenade", 4)
	_ck(int(tb["mag"]) == 3 and _near(tb["params"]["carry"], 3), "textbook grad carry stays 3 (gadgets not rarity-scaled)")
	for t in 5:
		var pb := WeaponDB.compute_stats(&"pete_bot_drone", t)
		var want_hp := 450.0 if t >= 3 else 300.0
		var want_life := 60.0 if t >= 3 else 45.0
		_ck(_near(pb["params"]["hp"], want_hp) and _near(pb["params"]["life_sec"], want_life) and _near(pb["params"]["cooldown"], 75.0) and int(pb["mag"]) == 1, "pete-bot t%d hp %s life %s cd %s (GDD exact)" % [t, pb["params"]["hp"], pb["params"]["life_sec"], pb["params"]["cooldown"]])
		var dw := WeaponDB.compute_stats(&"detour_wall", t)
		_ck(_near(dw["params"]["hp"], 1200.0) and _near(dw["params"]["life_sec"], 80.0 if t == 4 else 40.0) and int(dw["mag"]) == 2 and _near(dw["params"]["carry"], 2), "detour wall t%d hp %s (GDD 1200), life, carry 2" % [t, dw["params"]["hp"]])
		var em2 := WeaponDB.compute_stats(&"bluelight_emp", t)
		_ck(int(em2["mag"]) == 2 and _near(em2["params"]["carry"], 2), "emp t%d carry 2" % t)
	var bm := WeaponDB.compute_stats(&"unfinished_p_boomerang", 3)
	_ck(_near(bm["params"]["range_m"], 25) and _near(bm["params"]["max_hits_each_way"], 6), "boomerang Scope Creep overrides")
	var rg := WeaponDB.compute_stats(&"lorentz_railgun", 4)
	_ck(rg["active_perks"].has(&"thesis_defense") and _near(rg["params"]["overcharge_sec"], 1.0), "railgun grad perks")
	var gp := WeaponDB.compute_stats(&"tailgate_grill", 4)
	_ck(_near(gp["perks"]["grad"]["params"]["burst_damage"], 40.0), "perk params are NOT tier-scaled (GDD brat burst 40 at T4)")
	_ck(typeof(so["params"]["charges"]) == TYPE_INT, "count params are ints after rounding")
	# --- mods
	var oc := WeaponDB.compute_stats(&"zucrow_carbine", 0, [&"overclocked_coil"])
	_ck(_near(oc["damage"], 24 * 1.12) and _near(oc["spread_deg"], 1.6 * 1.1), "overclocked coil +12% dmg +10% spread")
	var lb := WeaponDB.compute_stats(&"lorentz_railgun", 0, [&"long_bore"])
	_ck(_near(lb["range_m"], 220 * 1.3), "long bore +30% range")
	var em := WeaponDB.compute_stats(&"zucrow_carbine", 0, [&"extended_mag"])
	_ck(int(em["mag"]) == roundi(36 * 1.35) and int(em["reserve"]) == 216, "extended mag +35%% mag only (got %s)" % em["mag"])
	var sp := WeaponDB.compute_stats(&"grade_curve_revolver", 0, [&"speed_loader"])
	_ck(_near(sp["reload_sec"], 2.1 * 0.7) and _near(sp["params"]["reload_per_round"], 0.35 * 0.7), "speed loader -30% reload incl per-round")
	var tm := WeaponDB.compute_stats(&"tesla_arc_rifle", 0, [&"extended_mag"])
	_ck(_near(tm["params"]["battery"], 135), "extended mag scales tesla battery (got %s)" % tm["params"]["battery"])
	var sq := WeaponDB.compute_stats(&"zucrow_carbine", 0, [&"squirrels_foot"])
	_ck(_near(sq["crit_chance"], 0.05), "squirrel's foot +5% crit")
	var mix := WeaponDB.compute_stats(&"zucrow_carbine", 4, [&"plasma_core", &"recycler", &"lucky_gold_rivet"])
	var ef: Dictionary = mix["mod_effects"]
	_ck(_near(ef.get("shield_dmg_mult", 0), 1.25) and _near(ef.get("hull_dmg_mult", 0), 0.9) and _near(ef.get("ammo_save_chance", 0), 0.08) and _near(ef.get("bb_per_kill", 0), 3), "mod_effects aggregated: %s" % ef)
	_ck(mix["mods"].size() == 3, "3 mods at grad")
	_ck(WeaponDB.compute_stats(&"zucrow_carbine", 0, [&"cryo_core", &"emp_core"])["mods"].size() == 1, "duplicate category: 2nd core ignored by compute_stats")
	_ck(WeaponDB.compute_stats(&"zucrow_carbine", 0, [&"long_bore", &"recycler"])["mods"].size() == 1, "tier 0 has only 1 mod slot")
	var ce := WeaponDB.compute_stats(&"zucrow_carbine", 2, [&"cryo_core", &"emp_core", &"long_bore"])
	_ck(_near(ce["mod_effects"].get("cryo_on_hit", 0), 0.3) and not ce["mod_effects"].has("emp_proc_chance"), "first core wins")
	# validate_mods
	_ck(WeaponDB.validate_mods(&"zucrow_carbine", 0, [&"long_bore"]) == "", "valid single mod")
	_ck(WeaponDB.validate_mods(&"zucrow_carbine", 0, [&"long_bore", &"recycler"]) == "too_many_mods", "slot limit at tier 0")
	_ck(WeaponDB.validate_mods(&"zucrow_carbine", 2, [&"long_bore", &"overclocked_coil"]) == "duplicate_category", "dup category")
	_ck(WeaponDB.validate_mods(&"zucrow_carbine", 4, [&"long_bore", &"long_bore"]) == "duplicate_mod", "dup mod")
	_ck(WeaponDB.validate_mods(&"zucrow_carbine", 4, [&"nope"]) == "unknown_mod", "unknown mod")
	_ck(WeaponDB.validate_mods(&"boilermaker_sledge", 4, [&"extended_mag"]) == "mod_does_not_fit", "no mag mod on sledge")
	_ck(WeaponDB.validate_mods(&"textbook_grenade", 4, [&"long_bore"]) == "mod_does_not_fit", "no barrel on gadget")
	_ck(WeaponDB.validate_mods(&"textbook_grenade", 4, [&"squirrels_foot"]) == "", "charm fits gadget")
	_ck(WeaponDB.validate_mods(&"zucrow_carbine", 4, [&"long_bore", &"cryo_core", &"extended_mag"]) == "", "3 categories at grad")
	_ck(WeaponDB.validate_mods(&"zucrow_carbine", 4, [&"long_bore", &"cryo_core", &"extended_mag", &"squirrels_foot"]) == "too_many_mods", "max 3 mods")
	# mods.json content
	var mids := WeaponDB.mod_ids()
	_ck(mids.size() == 12, "12 GDD mods, got %d" % mids.size())
	var cat_count := {}
	for m in mids:
		var md := WeaponDB.get_mod(m)
		_ck(int(md["price"]) >= 300 and int(md["price"]) <= 800, "%s price in 300..800" % m)
		cat_count[md["category"]] = int(cat_count.get(md["category"], 0)) + 1
		_ck(Catalog.mod_price(m) == int(md["price"]), "catalog mod_price %s" % m)
	_ck(cat_count.get(&"barrel") == 3 and cat_count.get(&"core") == 3 and cat_count.get(&"mag") == 3 and cat_count.get(&"charm") == 3, "3 mods per category: %s" % cat_count)
	for want in ["overclocked_coil", "long_bore", "library_mode", "cryo_core", "emp_core", "plasma_core", "extended_mag", "speed_loader", "recycler", "squirrels_foot", "lucky_gold_rivet", "hail_purdue_keychain"]:
		_ck(mids.has(StringName(want)), "mod id %s" % want)
	# --- catalog
	_ck(Catalog.weapon_price(&"lorentz_railgun", 0) == 2600 and Catalog.weapon_price(&"lorentz_railgun", 4) == 8840, "railgun price x3.4")
	_ck(Catalog.weapon_price(&"coil_nailer_2k1", 1) == 840 and Catalog.weapon_price(&"coil_nailer_2k1", 2) == 1200 and Catalog.weapon_price(&"coil_nailer_2k1", 3) == 1560, "nailer 600 x1.4/2/2.6")
	_ck(Catalog.weapon_price(&"zucrow_carbine", 0) == 0 and Catalog.weapon_price(&"zucrow_carbine", 2) == 1000, "starter free at tier 0, tiered base 500")
	_ck(Catalog.weapon_price(&"textbook_grenade", 0) == 400 and Catalog.pack_size(&"textbook_grenade") == 3, "textbook 400 per 3")
	_ck(Catalog.weapon_price(&"bluelight_emp", 0) == 500 and Catalog.pack_size(&"bluelight_emp") == 2, "emp 500 per 2")
	_ck(Catalog.weapon_price(&"detour_wall", 0) == 450 and Catalog.pack_size(&"detour_wall") == 2, "detour 450 per 2")
	_ck(Catalog.weapon_price(&"nope", 0) == -1, "unknown price -1")
	_ck(Catalog.upgrade_price(&"zucrow_carbine", 2) == 1000 and Catalog.upgrade_price(&"zucrow_carbine", 3) == 2000, "bench upgrades floor 1000/2000")
	_ck(Catalog.upgrade_price(&"lorentz_railgun", 2) == 1560 and Catalog.upgrade_price(&"lorentz_railgun", 3) == 3120, "railgun bench upgrades 0.6x/1.2x of 2600")
	_ck(Catalog.upgrade_price(&"zucrow_carbine", 0) == -1 and Catalog.upgrade_price(&"zucrow_carbine", 1) == -1 and Catalog.upgrade_price(&"zucrow_carbine", 4) == -1, "non-bench upgrades -1")
	_ck(Catalog.ammo_price(&"zucrow_carbine", 1.0) + Catalog.ammo_price(&"grade_curve_revolver", 1.0) + Catalog.ammo_price(&"lorentz_railgun", 1.0) == 150, "full ammo refill = 150")
	_ck(Catalog.ammo_price(&"slide_rule_sidearm", 1.0) == 0 and Catalog.ammo_price(&"boilermaker_sledge", 1.0) == 0, "infinite/melee ammo free")
	_ck(Catalog.ammo_price(&"lorentz_railgun", 0.5) == 38, "half heavy = ceil(37.5)")
	_ck(Catalog.gadget_refill_price(&"textbook_grenade") == 400 and Catalog.gadget_refill_price(&"pete_bot_drone") == 0, "gadget refill")
	var tiers: Array = Catalog.TIERS
	var wsum := 0.0
	var pm := [1.0, 1.4, 2.0, 2.6, 3.4]
	var dw := [50.0, 28.0, 15.0, 6.0, 1.0]
	for i in 5:
		_ck(_near(tiers[i]["price_mult"], pm[i]) and _near(tiers[i]["drop_weight"], dw[i]) and tiers[i]["name"] == names[i], "TIERS[%d]" % i)
		wsum += float(tiers[i]["drop_weight"])
	_ck(_near(wsum, 100.0), "drop weights sum 100")
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var counts := [0, 0, 0, 0, 0]
	var n := 20000
	for i in n:
		counts[Catalog.roll_tier(rng)] += 1
	for i in 5:
		var frac := float(counts[i]) / n
		_ck(absf(frac - dw[i] / 100.0) < 0.015, "roll_tier tier %d frac %.3f vs %.2f" % [i, frac, dw[i] / 100.0])
	var boss_ok := true
	var boss_grad := 0
	for i in 5000:
		var t := Catalog.roll_tier(rng, true)
		if t < 3:
			boss_ok = false
		if t == 4:
			boss_grad += 1
	_ck(boss_ok, "boss rolls always Epic+")
	_ck(absf(boss_grad / 5000.0 - 1.0 / 7.0) < 0.03, "boss grad share ~1/7 (got %.3f)" % (boss_grad / 5000.0))
	var all0 := Catalog.shop_entries()
	_ck(all0.size() == 13, "tier-0 shop excludes 3 free starter weapons, keeps starter gadget packs (got %d)" % all0.size())
	var all0s := Catalog.shop_entries({"include_starters": true})
	_ck(all0s.size() == 16, "include_starters -> 16")
	var heavies := Catalog.shop_entries({"slot": "heavy", "tier": 2})
	_ck(heavies.size() == 4 and heavies[0]["tier"] == 2 and heavies[0]["price"] == Catalog.weapon_price(heavies[0]["id"], 2), "heavy junior entries")
	var e0: Dictionary = heavies[0]
	for k in ["id", "name", "nickname", "slot", "tier", "price", "flavor", "color"]:
		_ck(e0.has(k), "shop entry key %s" % k)
	_ck(Catalog.shop_entries({"tiers": [0, 1], "ids": ["drum_mortar"]}).size() == 2, "tiers + ids filter")
	_ck(Catalog.shop_entries({"max_price": 1000}).size() == 5, "max_price 1000 -> nailer, cryo, textbook, emp, detour (got %d)" % Catalog.shop_entries({"max_price": 1000}).size())
	if _fails == 0:
		print("PASS: test_data_scaling (%d checks)" % _checks)
		quit(0)
	else:
		print("FAIL: test_data_scaling %d/%d checks failed" % [_fails, _checks])
		quit(1)
