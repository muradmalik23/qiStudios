extends SceneTree
## A-data: adversarial review P0-3. Host-side lobby sanitizer (Loadout.sanitize_lobby) + from_net clamping.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_loadout_sanitize.gd

const Loadout := preload("res://entities/weapons/Loadout.gd")
const WeaponDB := preload("res://data/weapons/weapon_db.gd")

var _fails := 0
var _checks := 0


func _ck(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		print("FAIL: ", msg)


## Every entry must equal a fresh tier-0, no-mod, full fill of the same id.
func _clean_default(lo, label: String) -> void:
	var ref = Loadout.starter()
	for slot in Loadout.SLOTS:
		if not lo.has_slot(slot):
			continue
		var e: Dictionary = lo.get_entry(slot)
		_ck(int(e["tier"]) == 0, "%s %s tier 0 (got %s)" % [label, slot, e["tier"]])
		_ck((e["mods"] as Array).is_empty(), "%s %s no mods" % [label, slot])
		var st: Dictionary = WeaponDB.compute_stats(e["id"], 0, [])
		var p: Dictionary = st.get("params", {})
		_ck(is_equal_approx(float(e["mag"]), float(st.get("mag", 0))), "%s %s mag full %s" % [label, slot, e["mag"]])
		_ck(is_equal_approx(float(e["reserve"]), float(st.get("reserve", 0))), "%s %s reserve %s" % [label, slot, e["reserve"]])
		_ck(is_equal_approx(float(e["energy"]), float(p.get("battery", 0.0))), "%s %s energy %s" % [label, slot, e["energy"]])
		_ck(is_equal_approx(float(e["charges"]), float(p.get("charges", 0.0))), "%s %s charges %s" % [label, slot, e["charges"]])
		_ck(float(e["cooldown"]) == 0.0 and (e["state"] as Dictionary).is_empty(), "%s %s cooldown/state reset" % [label, slot])
	ref = null


func _initialize() -> void:
	# ---- 1. hostile lobby dict: Grad railgun with 1e9 reserve, Grad Tesla with 1e6 energy, Pete-Bot with 50 charges
	var evil := {
		"heavy": {"id": "lorentz_railgun", "tier": 4, "mods": ["long_bore"], "mag": 1e9, "reserve": 1e9},
		"primary": {"id": "tesla_arc_rifle", "tier": 4, "mods": [], "energy": 1e6},
		"secondary": {"id": "slide_rule_sidearm", "tier": 4, "mods": ["extended_mag"], "mag": 1e9, "reserve": 1e9, "cooldown": -5, "state": {"x": 1}},
		"melee": {"id": "boilermaker_sledge", "tier": 3, "mods": [], "cooldown": 1e9},
		"gadget1": {"id": "pete_bot_drone", "tier": 4, "charges": 50, "mag": 50, "cooldown": 1e9},
		"gadget2": {"id": "detour_wall", "tier": 4, "mag": 99},
		"bogus_slot": {"id": "zucrow_carbine"},
	}
	var lo = Loadout.sanitize_lobby(evil)
	_ck(not lo.has_slot(&"heavy"), "heavy is never lobby-pickable")
	_ck(lo.get_entry(&"primary")["id"] == &"zucrow_carbine", "tesla not on primary allowlist -> carbine")
	_ck(lo.get_entry(&"secondary")["id"] == &"slide_rule_sidearm", "slide rule kept")
	_ck(lo.get_entry(&"melee")["id"] == &"boilermaker_sledge", "sledge kept")
	_ck(lo.get_entry(&"gadget1")["id"] == &"textbook_grenade", "pete-bot not lobby-pickable -> textbook")
	_ck(lo.get_entry(&"gadget2")["id"] == &"detour_wall", "detour_wall allowed in gadget2")
	_ck(not lo.has_slot(&"bogus_slot"), "bogus slot dropped")
	_clean_default(lo, "evil")
	var dd: Dictionary = Loadout.sanitize_lobby_dict(evil)
	_ck(not dd.has("heavy") and not dd.has("primary") and not dd.has("gadget1"), "dict drops disallowed ids: %s" % dd)
	_ck(dd.get("secondary", {}) == {"id": "slide_rule_sidearm", "tier": 0, "mods": []}, "dict entry = {id, tier 0, mods []}: %s" % dd.get("secondary"))
	for k in dd:
		_ck(typeof(k) == TYPE_STRING and (dd[k] as Dictionary).size() == 3, "dict %s plain 3-key" % k)

	# ---- 2. legit picks + gadget2 rules
	var lo2 = Loadout.sanitize_lobby({"gadget1": {"id": "detour_wall", "tier": 0, "mods": []}})
	_ck(lo2.get_entry(&"gadget1")["id"] == &"detour_wall" and lo2.get_entry(&"gadget2")["id"] == &"bluelight_emp", "detour pick -> gadget2 EMP default")
	_ck(int(lo2.get_entry(&"gadget1")["mag"]) == 2, "detour carry 2")
	var lo3 = Loadout.sanitize_lobby({"gadget1": {"id": "bluelight_emp"}, "gadget2": {"id": "bluelight_emp"}})
	_ck(lo3.get_entry(&"gadget1")["id"] == &"bluelight_emp" and lo3.get_entry(&"gadget2")["id"] == &"textbook_grenade", "duplicate gadget2 dropped -> textbook default")
	var lo4 = Loadout.sanitize_lobby({"gadget1": "detour_wall", "primary": 12345, "secondary": {"id": ["x"]}})
	_ck(lo4.get_entry(&"gadget1")["id"] == &"detour_wall", "bare-string id accepted when allowlisted")
	_ck(lo4.get_entry(&"primary")["id"] == &"zucrow_carbine" and lo4.get_entry(&"secondary")["id"] == &"slide_rule_sidearm", "junk ids -> starters")
	_clean_default(lo4, "junk")
	for junk in [null, 5, "x", [1, 2], {}]:
		var lj = Loadout.sanitize_lobby(junk)
		_ck(lj.get_entry(&"primary")["id"] == &"zucrow_carbine" and lj.get_entry(&"gadget2")["id"] == &"bluelight_emp" and not lj.has_slot(&"heavy"), "junk %s -> starter loadout" % str(junk))
		_clean_default(lj, "junk:%s" % str(junk))

	# ---- 3. from_net clamps counts to def/tier/mod maxima (tier itself may be legit mid-match host sync)
	var n = Loadout.new()
	n.from_net({
		"heavy": {"id": "lorentz_railgun", "tier": 4, "mods": [], "mag": 1e9, "reserve": 1e9},
		"primary": {"id": "tesla_arc_rifle", "tier": 4, "mods": [], "energy": 1e6, "mag": 1e9, "reserve": 1e9},
		"gadget1": {"id": "pete_bot_drone", "tier": 4, "mods": [], "charges": 50, "mag": 50, "cooldown": 1e9},
		"gadget2": {"id": "textbook_grenade", "tier": 9, "mag": NAN, "cooldown": -3},
		"secondary": {"id": "slide_rule_sidearm", "tier": "abc", "mag": "lots", "reserve": INF},
	})
	var rs: Dictionary = n.stats(&"heavy")
	var rg: Dictionary = n.get_entry(&"heavy")
	_ck(float(rg["reserve"]) == float(rs["reserve"]) and float(rg["mag"]) == float(rs["mag"]), "grad railgun 1e9 -> mag %s/%s reserve %s/%s" % [rg["mag"], rs["mag"], rg["reserve"], rs["reserve"]])
	_ck(float(rg["reserve"]) < 1000.0, "railgun reserve sane")
	var ts: Dictionary = n.stats(&"primary")
	var te: Dictionary = n.get_entry(&"primary")
	_ck(is_equal_approx(float(te["energy"]), float(ts["params"]["battery"])) and float(te["energy"]) < 1000.0, "tesla 1e6 energy -> battery %s" % te["energy"])
	_ck(float(te["mag"]) == 0.0 and float(te["reserve"]) == 0.0, "tesla has no mag/reserve")
	var pb: Dictionary = n.get_entry(&"gadget1")
	var ps: Dictionary = n.stats(&"gadget1")
	_ck(float(pb["charges"]) == 0.0, "pete-bot charges 50 -> 0 (got %s)" % pb["charges"])
	_ck(float(pb["mag"]) == float(ps["mag"]) and float(pb["mag"]) <= 1.0, "pete-bot carry 50 -> %s" % pb["mag"])
	_ck(float(pb["cooldown"]) <= float(ps["params"]["cooldown"]) and float(pb["cooldown"]) >= 0.0, "pete-bot cooldown 1e9 -> %s" % pb["cooldown"])
	var tb: Dictionary = n.get_entry(&"gadget2")
	_ck(int(tb["tier"]) == WeaponDB.MAX_TIER, "tier 9 clamped to MAX_TIER")
	_ck(float(tb["mag"]) == 0.0 and float(tb["cooldown"]) == 0.0, "NaN mag / negative cooldown -> 0 (got %s/%s)" % [tb["mag"], tb["cooldown"]])
	var sr: Dictionary = n.get_entry(&"secondary")
	_ck(int(sr["tier"]) == 0 and float(sr["mag"]) == 0.0 and is_finite(float(sr["reserve"])), "string tier/mag, INF reserve sanitized (%s/%s/%s)" % [sr["tier"], sr["mag"], sr["reserve"]])
	# legit net data is preserved
	var ok = Loadout.new()
	ok.from_net({"primary": {"id": "zucrow_carbine", "tier": 2, "mods": [], "mag": 7, "reserve": 100, "cooldown": 0}})
	_ck(int(ok.get_entry(&"primary")["mag"]) == 7 and int(ok.get_entry(&"primary")["reserve"]) == 100 and int(ok.get_entry(&"primary")["tier"]) == 2, "legit partial ammo kept")

	if _fails == 0:
		print("PASS: test_loadout_sanitize (%d checks)" % _checks)
		quit(0)
	else:
		print("FAIL: test_loadout_sanitize %d/%d checks failed" % [_fails, _checks])
		quit(1)
