extends SceneTree
## A-data: all 16 defs load, have every required key, and match GDD §1 numbers.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_data_defs.gd

const WeaponDB := preload("res://data/weapons/weapon_db.gd")

var _fails := 0
var _checks := 0

# id: [slot, kind, fire_mode, damage_type, damage, pellets, rpm, mag, reload_sec, price, starter]
# mag 0 = energy/charges/melee weapons (battery/charges live in params). rpm for beam/stream = tick_hz*60.
const GDD := {
	&"zucrow_carbine": ["primary", "hitscan", "auto", "plasma", 24, 1, 630, 36, 1.65, 0, true],
	&"coil_nailer_2k1": ["primary", "projectile", "semi", "kinetic", 42, 1, 330, 18, 1.25, 600, false],
	&"cryo_scatter_12": ["primary", "pellets", "pump", "cryo", 14, 8, 96, 8, 2.1, 900, false],
	&"tesla_arc_rifle": ["primary", "beam", "hold", "emp", 9, 1, 1200, 0, 0.0, 1400, false],
	&"slide_rule_sidearm": ["secondary", "hitscan", "semi", "kinetic", 42, 1, 300, 12, 1.1, 0, true],
	&"grade_curve_revolver": ["secondary", "hitscan", "semi", "kinetic", 95, 1, 120, 6, 2.1, 1100, false],
	&"train_whistle_cannon": ["heavy", "cone", "charge", "sonic", 160, 1, 75, 0, 0.0, 2200, false],
	&"lorentz_railgun": ["heavy", "rail", "charge", "railgun", 260, 1, 45, 5, 2.4, 2600, false],
	&"tailgate_grill": ["heavy", "stream", "hold", "thermite", 14, 1, 900, 200, 3.0, 1900, false],
	&"drum_mortar": ["heavy", "lob", "semi", "thermite", 180, 1, 60, 4, 2.8, 2000, false],
	&"boilermaker_sledge": ["melee", "melee", "melee_charge", "kinetic", 95, 1, 75, 0, 0.0, 0, true],
	&"unfinished_p_boomerang": ["melee", "boomerang", "throw", "kinetic", 90, 1, 50, 0, 0.0, 1300, false],
	&"pete_bot_drone": ["gadget", "deploy_drone", "deploy", "kinetic", 12, 1, 400, 1, 0.0, 1500, false],
	&"textbook_grenade": ["gadget", "throwable", "throw", "kinetic", 120, 1, 60, 3, 0.0, 400, true],
	&"bluelight_emp": ["gadget", "throwable", "throw", "emp", 95, 1, 60, 2, 0.0, 500, true],
	&"detour_wall": ["gadget", "deploy_wall", "deploy", "kinetic", 0, 0, 60, 2, 0.0, 450, true],
}

# Mechanic params from WEAPONS_CONTRACT §2 / GDD §1 (every listed key must match exactly).
const PARAMS := {
	&"zucrow_carbine": {"tracer_every": 12, "ping_sec": 5},
	&"coil_nailer_2k1": {"alt_damage": 45, "alt_cost": 2, "alt_chains": 3, "alt_chain_radius": 10, "alt_stun": 1.5, "alt_cooldown": 0.45, "nail_stick_sec": 10},
	&"cryo_scatter_12": {"cryo_per_pellet": 0.5, "brittle_stacks": 2},
	&"tesla_arc_rifle": {"tick_hz": 20, "battery": 100, "drain_per_sec": 12, "recharge_per_sec": 25, "recharge_delay": 1.0, "chains": 2, "chain_radius": 6, "chain_falloff": 0.6, "stun_hold_sec": 3.0, "stun_sec": 0.75, "wet_bonus_chains": 2},
	&"slide_rule_sidearm": {"headshot_refund": 1},
	&"grade_curve_revolver": {"curve_chamber": 6, "curve_crit": 2.5, "curve_kill_refund": 2, "single_load_sec": 0.35, "reload_per_round": 0.35},
	&"train_whistle_cannon": {"cone_deg": 40, "knockback_m": 12, "charges": 3, "charge_regen_sec": 3, "stagger_hp_cap": 1000, "full_shield_mult": 2.0, "stagger_sec": 1.0, "grad_line_range": 30},
	&"lorentz_railgun": {"pierce": 3, "overcharge_sec": 1.5, "overcharge_mult": 1.55, "wall_pierce_m": 0.5},
	&"tailgate_grill": {"tick_hz": 15, "fuel": 200, "fuel_per_sec": 15, "briquette_dps": 25, "briquette_sec": 4, "briquette_every_ticks": 5, "smoke_heal_per_sec": 3, "smoke_radius": 3.5, "smoke_sec": 5},
	&"drum_mortar": {"aoe_radius": 5, "reveal_radius": 20, "reveal_sec": 4, "hatch_mult": 2.5, "shell_speed": 28, "gravity": 14},
	&"boilermaker_sledge": {"swing_sec": 0.8, "slam_hold_sec": 0.7, "slam_damage": 220, "slam_radius": 6, "slam_stagger": 1.2, "brittle_mult": 3.0, "rivet_bb": 10, "reach_m": 2.6},
	&"unfinished_p_boomerang": {"range_m": 25, "back_damage": 90, "max_hits_each_way": 4, "cooldown": 1.2, "catch_window": 0.25, "catch_bonus": 0.5, "speed": 24, "grad_split": 3},
	&"pete_bot_drone": {"turret_damage": 12, "turret_rpm": 400, "life_sec": 45, "hp": 300, "cooldown": 75, "follow_m": 3, "taunt_radius": 10, "taunt_sec": 3, "taunt_every": 15, "range_m": 30},
	&"textbook_grenade": {"radius": 6, "fuse": 1.0, "carry": 3, "overwhelmed_mult": 1.25, "overwhelmed_slow": 0.30, "overwhelmed_sec": 6, "boss_mult": 1.10, "boss_sec": 3},
	&"bluelight_emp": {"radius": 12, "stun_sec": 8, "carry": 2},
	&"detour_wall": {"width_m": 6, "barrels": 5, "hp": 1200, "life_sec": 40, "carry": 2, "detour_stun": 1.5},
}

const FLAVOR := {
	&"zucrow_carbine": "Standard issue. Like the Purdue Air Link, but it connects.",
	&"coil_nailer_2k1": "Built in ECE 20001. Passed with a C-minus, which is engineering for 'works.'",
	&"cryo_scatter_12": "Liquid nitrogen: you used to make ice cream with it. Now you make scrap.",
	&"tesla_arc_rifle": "Nikola would be proud. Or sue. Possibly both.",
	&"slide_rule_sidearm": "No batteries, no Wi-Fi, no excuses.",
	&"grade_curve_revolver": "Five shots of hope, one shot of grace.",
	&"train_whistle_cannon": "Robots stopped at the crossing. Permanently.",
	&"lorentz_railgun": "Version 4. Final. FINAL. Do not touch.",
	&"tailgate_grill": "Tailgate rules: no robots allowed in the lot.",
	&"drum_mortar": "The World's Largest Drum. Weaponized. The band director has questions.",
	&"boilermaker_sledge": "Boilermaker: noun. Someone who hits hot metal until it listens.",
	&"unfinished_p_boomerang": "Like the Unfinished P, it'll get done eventually. In the robot's face.",
	&"pete_bot_drone": "He's got a hammer and zero chill.",
	&"textbook_grenade": "Gaussian blur? Gaussian BLAST.",
	&"bluelight_emp": "Campus Safety recommends calling for help. We recommend throwing it.",
	&"detour_wall": "If it slows down 40,000 students every semester, it'll slow a robot.",
}

const SIGNATURES := {
	&"zucrow_carbine": ["deans_list", "Dean's List", "Every 5th kill gives an ally 25 HP."],
	&"lorentz_railgun": ["thesis_defense", "Thesis Defense", "Killing with a shot refunds that round. Your committee has no further questions."],
	&"train_whistle_cannon": ["freight_priority", "Freight Priority", "The cone becomes a 30 m x 3 m line that blows through everything in it. Freight has right-of-way; you are not freight."],
	&"unfinished_p_boomerang": ["finished_p", "Finished P", "Each throw splits into 3 boomerangs that all come back. After 140 years, someone finally finished the P."],
}

const RESERVE := {&"zucrow_carbine": 216, &"coil_nailer_2k1": 108, &"lorentz_railgun": 20, &"train_whistle_cannon": 24, &"drum_mortar": 16}


func _ck(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		print("FAIL: ", msg)


func _near(a, b) -> bool:
	return absf(float(a) - float(b)) < 0.0001


func _initialize() -> void:
	WeaponDB.reload()
	_ck(WeaponDB.load_errors().is_empty(), "load errors: %s" % [WeaponDB.load_errors()])
	var ids := WeaponDB.all_ids()
	_ck(ids.size() == 16, "expected 16 weapons, got %d" % ids.size())
	_ck(ids == WeaponDB.IDS, "all_ids order != GDD order")
	var sfx_ids := {}
	var perk_ids := {}
	for id in GDD:
		_ck(WeaponDB.has(id), "missing def %s" % id)
		var d := WeaponDB.get_def(id)
		if d.is_empty():
			continue
		for k in WeaponDB.REQUIRED_KEYS:
			_ck(d.has(k), "%s missing required key %s" % [id, k])
		var g: Array = GDD[id]
		_ck(String(d["slot"]) == g[0], "%s slot %s != %s" % [id, d["slot"], g[0]])
		_ck(String(d["kind"]) == g[1], "%s kind %s != %s" % [id, d["kind"], g[1]])
		_ck(String(d["fire_mode"]) == g[2], "%s fire_mode %s != %s" % [id, d["fire_mode"], g[2]])
		_ck(String(d["damage_type"]) == g[3], "%s damage_type %s != %s" % [id, d["damage_type"], g[3]])
		_ck(_near(d["damage"], g[4]), "%s damage %s != %s" % [id, d["damage"], g[4]])
		_ck(int(d["pellets"]) == g[5], "%s pellets %s != %s" % [id, d["pellets"], g[5]])
		_ck(_near(d["rpm"], g[6]), "%s rpm %s != %s" % [id, d["rpm"], g[6]])
		_ck(int(d["mag"]) == g[7], "%s mag %s != %s" % [id, d["mag"], g[7]])
		_ck(_near(d["reload_sec"], g[8]), "%s reload %s != %s" % [id, d["reload_sec"], g[8]])
		_ck(int(d["price"]) == g[9], "%s price %s != %s" % [id, d["price"], g[9]])
		_ck(typeof(d["mag"]) == TYPE_INT and typeof(d["price"]) == TYPE_INT, "%s mag/price must be int" % id)
		_ck(d["id"] == id and typeof(d["id"]) == TYPE_STRING_NAME, "%s id must be StringName" % id)
		_ck(String(d["flavor"]) == FLAVOR[id], "%s flavor not verbatim GDD: %s" % [id, d["flavor"]])
		_ck(String(d["feel"]).length() > 10, "%s feel empty" % id)
		_ck(Color.html_is_valid(String(d["color"])) and Color.html_is_valid(String(d["color2"])), "%s bad colors" % id)
		var rc: Dictionary = d["recoil"]
		for rk in ["kick", "pitch", "yaw", "trauma"]:
			_ck(rc.has(rk), "%s recoil missing %s" % [id, rk])
		var sfx: Dictionary = d["sfx"]
		for sk in ["fire", "fire_alt", "charge", "reload", "dry", "equip", "impact"]:
			_ck(sfx.has(sk), "%s sfx missing key %s" % [id, sk])
		_ck(String(sfx.get("fire", "")).begins_with("wpn_"), "%s sfx.fire must be a wpn_ id" % id)
		for sk in sfx:
			var sv := String(sfx[sk])
			if sv != "":
				_ck(sv.begins_with("wpn_"), "%s sfx %s=%s not wpn_*" % [id, sk, sv])
				sfx_ids[sv] = true
		var p: Dictionary = d["params"]
		var want: Dictionary = PARAMS[id]
		for pk in want:
			_ck(p.has(pk) and _near(p[pk], want[pk]), "%s params.%s = %s, want %s" % [id, pk, p.get(pk), want[pk]])
		var perks: Dictionary = d["perks"]
		for tier_key in ["senior", "grad"]:
			_ck(perks.get(tier_key) is Dictionary, "%s missing perk %s" % [id, tier_key])
			if perks.get(tier_key) is Dictionary:
				var pk: Dictionary = perks[tier_key]
				for f in ["id", "name", "desc"]:
					_ck(String(pk.get(f, "")).length() > 0, "%s perk %s missing %s" % [id, tier_key, f])
				_ck(pk.get("params") is Dictionary, "%s perk %s params not a dict" % [id, tier_key])
				_ck(not perk_ids.has(pk.get("id")), "duplicate perk id %s" % pk.get("id"))
				perk_ids[pk.get("id")] = true
		if SIGNATURES.has(id):
			var sg: Array = SIGNATURES[id]
			var gp: Dictionary = perks.get("grad", {})
			_ck(gp.get("id") == sg[0] and gp.get("name") == sg[1] and gp.get("desc") == sg[2], "%s legendary signature not verbatim: %s" % [id, gp])
		_ck(bool(d["starter"]) == g[10], "%s starter flag" % id)
	for id in RESERVE:
		_ck(int(WeaponDB.get_def(id)["reserve"]) == RESERVE[id], "%s reserve != %s" % [id, RESERVE[id]])
	_ck(bool(WeaponDB.get_def(&"slide_rule_sidearm")["infinite_reserve"]), "slide-rule must have infinite reserve")
	_ck(String(WeaponDB.get_def(&"grade_curve_revolver")["params"].get("reload_mode", "")) == "single", "revolver reload_mode single")
	_ck(float(WeaponDB.get_def(&"train_whistle_cannon")["charge_sec"]) == 0.6, "sonic charge 0.6")
	_ck(float(WeaponDB.get_def(&"lorentz_railgun")["charge_sec"]) == 0.35, "railgun charge 0.35")
	_ck(float(WeaponDB.get_def(&"tesla_arc_rifle")["range_m"]) == 15.0, "tesla range 15")
	_ck(float(WeaponDB.get_def(&"tailgate_grill")["range_m"]) == 8.0, "grill range 8")
	_ck(float(WeaponDB.get_def(&"train_whistle_cannon")["range_m"]) == 18.0, "sonic range 18")
	# get_def must be a copy
	var c := WeaponDB.get_def(&"zucrow_carbine")
	c["damage"] = 9999.0
	c["params"]["tracer_every"] = 1
	_ck(_near(WeaponDB.get_def(&"zucrow_carbine")["damage"], 24) and _near(WeaponDB.get_def(&"zucrow_carbine")["params"]["tracer_every"], 12), "get_def must return a deep copy")
	# slot queries
	_ck(WeaponDB.ids_for_slot(&"primary").size() == 4, "4 primaries")
	_ck(WeaponDB.ids_for_slot(&"secondary").size() == 2, "2 secondaries")
	_ck(WeaponDB.ids_for_slot(&"heavy").size() == 4, "4 heavies")
	_ck(WeaponDB.ids_for_slot(&"melee").size() == 2, "2 melee")
	_ck(WeaponDB.ids_for_slot(&"gadget2").size() == 4, "4 gadgets (gadget2 alias)")
	_ck(not WeaponDB.has(&"nope") and WeaponDB.get_def(&"nope").is_empty() and WeaponDB.compute_stats(&"nope").is_empty(), "unknown id handled")
	# contract §7 sfx ids we promised are referenced
	for must in ["wpn_carbine_fire", "wpn_carbine_tail", "wpn_nailer_fire", "wpn_nailer_arcpin", "wpn_cryo_fire", "wpn_cryo_pump", "wpn_tesla_loop", "wpn_sonic_charge", "wpn_sonic_whistle_full", "wpn_rail_charge", "wpn_rail_fire", "wpn_grill_loop", "wpn_drum_launch", "wpn_drum_boom", "wpn_sledge_swing", "wpn_sledge_slam", "wpn_boomerang_whistle", "wpn_boomerang_catch_perfect", "wpn_petebot_deploy", "wpn_textbook_pages", "wpn_emp_strobe", "wpn_detour_thunk", "wpn_dry_fire", "wpn_equip_generic", "wpn_hit_body"]:
		_ck(sfx_ids.has(must), "contract sfx id %s not referenced by any def" % must)
	# starters.json
	var st := WeaponDB.starters()
	_ck(st.get("gadget1") is Array and (st["gadget1"] as Array).size() == 3, "starters gadget1 has 3 options")
	for slot in ["primary", "secondary", "melee", "gadget1"]:
		for o in st.get(slot, []):
			_ck(WeaponDB.has(o.get("id", "")) and WeaponDB.fits_slot(o["id"], slot), "starter %s %s invalid" % [slot, o])
			_ck(String(o.get("name", "")) != "" and String(o.get("blurb", "")) != "", "starter entry needs name+blurb")
	print("sfx ids referenced: ", sfx_ids.size())
	if _fails == 0:
		print("PASS: test_data_defs (%d checks)" % _checks)
		quit(0)
	else:
		print("FAIL: test_data_defs %d/%d checks failed" % [_fails, _checks])
		quit(1)
