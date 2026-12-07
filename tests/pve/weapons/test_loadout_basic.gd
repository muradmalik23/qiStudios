extends SceneTree
## A-data: Loadout give / duplicate upgrade cap / mods / upgrade / refill / net roundtrip / lobby dict.
## Run: .tools\godot\Godot_v4.6.3-stable_win64_console.exe --headless --audio-driver Dummy --path . -s res://tests/pve/weapons/test_loadout_basic.gd

const Loadout := preload("res://entities/weapons/Loadout.gd")
const WeaponDB := preload("res://data/weapons/weapon_db.gd")

var _fails := 0
var _checks := 0


func _ck(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_fails += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	var lo = Loadout.starter()
	_ck(lo.get_entry(&"primary").get("id") == &"zucrow_carbine", "starter primary")
	_ck(lo.get_entry(&"secondary").get("id") == &"slide_rule_sidearm", "starter secondary")
	_ck(lo.get_entry(&"melee").get("id") == &"boilermaker_sledge", "starter melee")
	_ck(lo.get_entry(&"gadget1").get("id") == &"textbook_grenade", "starter gadget1")
	_ck(lo.get_entry(&"gadget2").get("id") == &"bluelight_emp", "starter gadget2")
	_ck(not lo.has_slot(&"heavy"), "starter heavy empty")
	_ck(int(lo.get_entry(&"primary")["mag"]) == 36 and int(lo.get_entry(&"primary")["reserve"]) == 216, "carbine full ammo")
	_ck(int(lo.get_entry(&"gadget1")["mag"]) == 3 and int(lo.get_entry(&"gadget2")["mag"]) == 2, "gadget carry")
	var e: Dictionary = lo.get_entry(&"primary")
	for k in ["id", "tier", "mods", "mag", "reserve", "energy", "charges", "cooldown", "state"]:
		_ck(e.has(k), "entry key %s" % k)
	# invalid gives
	_ck(not lo.give(&"primary", &"lorentz_railgun", 0), "railgun can't go in primary")
	_ck(not lo.give(&"primary", &"nope", 0), "unknown id rejected")
	_ck(not lo.give(&"bogus", &"zucrow_carbine", 0), "unknown slot rejected")
	# give heavy
	_ck(lo.give(&"heavy", &"lorentz_railgun", 0), "give railgun")
	_ck(lo.slot_for_id(&"lorentz_railgun") == &"heavy", "slot_for_id")
	_ck(int(lo.stats(&"heavy")["mag"]) == 5, "railgun stats cached")
	# duplicate upgrade cap Junior
	lo.get_entry(&"heavy")["mag"] = 1.0
	_ck(lo.give(&"heavy", &"lorentz_railgun", 0) and int(lo.get_entry(&"heavy")["tier"]) == 1, "dup -> Sophomore")
	_ck(int(lo.get_entry(&"heavy")["mag"]) == roundi(5 * 1.1), "dup refills + new mag (got %s)" % lo.get_entry(&"heavy")["mag"])
	lo.give(&"heavy", &"lorentz_railgun", 0)
	_ck(int(lo.get_entry(&"heavy")["tier"]) == 2, "dup -> Junior")
	lo.give(&"heavy", &"lorentz_railgun", 0)
	_ck(int(lo.get_entry(&"heavy")["tier"]) == 2, "dup capped at Junior")
	_ck(abs(float(lo.stats(&"heavy")["damage"]) - 260 * 1.22) < 0.01, "stats invalidated on tier change")
	lo.give(&"heavy", &"lorentz_railgun", 4)
	_ck(int(lo.get_entry(&"heavy")["tier"]) == 4, "dup of a higher-tier copy takes the higher tier")
	# gadget dup across gadget slots: textbook sits in gadget1; giving it to gadget2 upgrades gadget1
	lo.give(&"gadget2", &"textbook_grenade", 0)
	_ck(int(lo.get_entry(&"gadget1")["tier"]) == 1 and lo.get_entry(&"gadget2")["id"] == &"bluelight_emp", "gadget dup upgrades the held one")
	# replacing a slot
	_ck(lo.give(&"primary", &"coil_nailer_2k1", 0) and lo.get_entry(&"primary")["id"] == &"coil_nailer_2k1", "replace primary")
	# mods
	_ck(lo.apply_mod(&"primary", &"long_bore"), "apply long bore")
	_ck(not lo.apply_mod(&"primary", &"recycler"), "tier0 = 1 mod slot")
	lo.upgrade(&"primary")
	lo.upgrade(&"primary")
	_ck(int(lo.get_entry(&"primary")["tier"]) == 2, "bench upgrade to Junior")
	_ck(not lo.apply_mod(&"primary", &"overclocked_coil"), "duplicate category rejected")
	_ck(lo.apply_mod(&"primary", &"extended_mag"), "2nd mod at Junior")
	_ck(not lo.apply_mod(&"primary", &"squirrels_foot"), "Junior has 2 slots")
	_ck(int(lo.stats(&"primary")["mag"]) == roundi(18 * 1.2 * 1.35), "mods + tier in stats (mag %s)" % lo.stats(&"primary")["mag"])
	_ck(not lo.apply_mod(&"melee", &"extended_mag"), "mag mod doesn't fit sledge")
	_ck(lo.upgrade(&"primary") and lo.upgrade(&"primary") and not lo.upgrade(&"primary"), "upgrade caps at Grad")
	_ck(lo.apply_mod(&"primary", &"squirrels_foot"), "3rd mod at Grad")
	_ck(lo.remove_mod(&"primary", &"squirrels_foot") and lo.get_entry(&"primary")["mods"].size() == 2, "remove_mod")
	# refill
	var pr: Dictionary = lo.get_entry(&"primary")
	var maxm := int(lo.stats(&"primary")["mag"])
	var maxr := int(lo.stats(&"primary")["reserve"])
	pr["mag"] = 0.0
	pr["reserve"] = 0.0
	lo.get_entry(&"gadget1")["mag"] = 0.0
	lo.get_entry(&"secondary")["mag"] = 0.0
	lo.refill(0.5)
	_ck(int(pr["reserve"]) == ceili(maxr * 0.5) and int(pr["mag"]) == 0, "half refill -> reserve only (%s/%s)" % [pr["mag"], pr["reserve"]])
	_ck(int(lo.get_entry(&"secondary")["mag"]) == 12, "infinite reserve sidearm mag refilled")
	_ck(int(lo.get_entry(&"gadget1")["mag"]) == ceili(int(lo.stats(&"gadget1")["mag"]) * 0.5), "gadget partial refill")
	lo.refill(1.0)
	_ck(int(pr["reserve"]) == maxr and int(pr["mag"]) == maxm, "full refill")
	_ck(int(lo.get_entry(&"gadget1")["mag"]) == int(lo.stats(&"gadget1")["mag"]), "gadget full refill")
	# energy / charges
	lo.give(&"heavy", &"train_whistle_cannon", 0)
	lo.give(&"primary", &"tesla_arc_rifle", 0)
	_ck(float(lo.get_entry(&"heavy")["charges"]) == 3.0 and float(lo.get_entry(&"heavy")["reserve"]) == 24.0, "sonic charges 3 + reserve 24")
	_ck(float(lo.get_entry(&"primary")["energy"]) == 100.0, "tesla battery 100")
	lo.get_entry(&"primary")["energy"] = 10.0
	lo.get_entry(&"primary")["state"]["hold"] = 1.5
	lo.get_entry(&"heavy")["cooldown"] = 2.0
	# net roundtrip
	var net: Dictionary = lo.to_net()
	_ck(_plain(net), "to_net contains only plain types")
	var lo2 = Loadout.new()
	lo2.from_net(net)
	_ck(lo2.to_net() == net, "to_net/from_net roundtrip identical")
	_ck(lo2.get_entry(&"primary")["id"] == &"tesla_arc_rifle" and float(lo2.get_entry(&"primary")["energy"]) == 10.0, "energy preserved")
	_ck(float(lo2.get_entry(&"primary")["state"]["hold"]) == 1.5 and float(lo2.get_entry(&"heavy")["cooldown"]) == 2.0, "state + cooldown preserved")
	# lobby dict
	var lobby := {"primary": {"id": "zucrow_carbine", "tier": 0, "mods": []}, "secondary": {"id": "slide_rule_sidearm", "tier": 0, "mods": []},
		"melee": {"id": "boilermaker_sledge", "tier": 0, "mods": []}, "gadget1": {"id": "detour_wall", "tier": 0, "mods": []}}
	var lo3 = Loadout.from_dict(lobby)
	_ck(lo3.get_entry(&"gadget1")["id"] == &"detour_wall" and int(lo3.get_entry(&"gadget1")["mag"]) == 2, "lobby gadget1 detour full carry")
	_ck(lo3.get_entry(&"gadget2")["id"] == &"bluelight_emp", "gadget2 defaults to EMP")
	_ck(not lo3.has_slot(&"heavy"), "lobby heavy empty")
	var lo4 = Loadout.from_dict({"gadget1": {"id": "bluelight_emp", "tier": 0, "mods": []}})
	_ck(lo4.get_entry(&"gadget2")["id"] == &"textbook_grenade" and lo4.get_entry(&"primary")["id"] == &"zucrow_carbine", "missing slots -> starter, gadget2 -> textbook when gadget1 is EMP")
	var lo5 = Loadout.from_dict({"primary": {"id": "lorentz_railgun"}, "heavy": {"id": "drum_mortar", "tier": 9, "mods": ["nope"]}})
	_ck(lo5.get_entry(&"primary")["id"] == &"zucrow_carbine" and int(lo5.get_entry(&"heavy")["tier"]) == 4 and lo5.get_entry(&"heavy")["mods"].is_empty(), "invalid lobby data sanitized")
	_ck(lo5.to_summary().get("heavy", {}).get("id") == "drum_mortar", "to_summary")
	lo5.remove(&"heavy")
	_ck(not lo5.has_slot(&"heavy") and lo5.stats(&"heavy").is_empty(), "remove")
	if _fails == 0:
		print("PASS: test_loadout_basic (%d checks)" % _checks)
		quit(0)
	else:
		print("FAIL: test_loadout_basic %d/%d checks failed" % [_fails, _checks])
		quit(1)


func _plain(v) -> bool:
	match typeof(v):
		TYPE_DICTIONARY:
			for k in v:
				if typeof(k) != TYPE_STRING or not _plain(v[k]):
					return false
			return true
		TYPE_ARRAY:
			for x in v:
				if not _plain(x):
					return false
			return true
		TYPE_STRING, TYPE_INT, TYPE_FLOAT, TYPE_BOOL, TYPE_NIL:
			return true
	return false
