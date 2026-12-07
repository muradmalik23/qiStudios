extends RefCounted
## Data layer for the shop UI (REST STOPS team, ui worker).
## Order of preference: gameplay/reststops/ShopCatalog.gd (economy) -> data/reststops/*.json -> built-in sample data,
## so the UI always renders even when other workers' files are missing or mid-edit.
## Weapon stats: data/weapons/weapon_db.gd (weapons team) if present, else built-in GDD §1 numbers.

const CATALOG_PATH := "res://gameplay/reststops/ShopCatalog.gd"
const WEAPON_DB_PATH := "res://data/weapons/weapon_db.gd"
const DATA_DIR := "res://data/reststops/"
const TIER_PRICE_MULT := [1.0, 1.4, 2.0, 3.0, 4.5]
const TIER_DMG_MULT := [1.0, 1.1, 1.22, 1.36, 1.5]
const TIER_MAG_MULT := [1.0, 1.1, 1.2, 1.3, 1.4]
const SLOT_ORDER := ["primary", "secondary", "heavy", "melee", "gadget"]

static var _cache: Dictionary = {}

# ------------------------------------------------------------------ copy (witty)
const FAIL_COPY := {
	"insufficient_funds": "Your Dining Dollars said no.",
	"closed": "Shutters are down. Even the apocalypse respects business hours.",
	"not_stocked": "Fresh out. A Roomba with a shopping bag got here first.",
	"dead": "The dead can't shop. Get revived, then go on a spree.",
	"cooldown": "Easy, tiger. The register needs a second to cool off.",
	"slot_full": "Pockets full. Use something before you hoard more.",
	"timeout": "The register timed out. Blame campus Wi-Fi.",
	"no_service": "Register offline. The robots unplugged it to charge a phone.",
	"already_owned": "You already have that. Greed is not a stat.",
	"not_available": "Can't do that here. Try the Circuit Workbench.",
	"limit": "One per match. The registrar was extremely clear about this.",
	"full": "You're already topped off. The tank is full, champ.",
	"no_weapon": "Nothing in that slot. You can't mod thin air.",
	"max_tier": "Grad Student is the ceiling. There is no PhD tier. Yet.",
	"no_target": "Nobody needs re-enrolling right now. Your squad is alive. Somehow.",
	"invalid": "That order doesn't compute. Even the Roomba is confused.",
	"not_host": "Only the host can ring up purchases. Tell them to hurry.",
	"too_far": "You have to be at the counter to order. This isn't DoorDash.",
	"use_citybus": "That's a CityBus ride, not a menu item. Try the CITYBUS tab.",
	"failed": "Transaction failed. Nothing was charged. The register apologizes.",
}
const SUCCESS_COPY := [
	"Ka-ching! Charged straight to your bursar account.",
	"Swiped. Your tuition finally bought something useful.",
	"Pleasure doing business. Go break something expensive.",
	"No receipt, no refunds, no regrets.",
	"Bagged it. Robots hate this one simple purchase.",
	"Transaction approved. Your financial aid officer just shivered.",
	"Paid in full. Boiler up.",
]
const BROKE_COPY := [
	"Need %s more BB. Go shake down some robots.",
	"Card declined. Short %s BB. The bursar sends regards.",
	"%s BB short. Maybe skip the latte. Kidding. Shoot robots.",
	"Insufficient funds by %s BB. Vending machines drop cash, just saying.",
]
const MOD_LINES := {
	"barrel": "Barrel", "core": "Core", "mag": "Mag", "charm": "Charm",
}


static func fail_text(reason: String) -> String:
	return FAIL_COPY.get(reason, "Transaction failed: %s. The register shrugs." % reason) if reason != "" else "Transaction failed. The register shrugs."


static func success_text(rng_seed: int = -1) -> String:
	if rng_seed < 0:
		return SUCCESS_COPY[randi() % SUCCESS_COPY.size()]
	return SUCCESS_COPY[rng_seed % SUCCESS_COPY.size()]


static func broke_text(short_by: int, pick: int = 0) -> String:
	return BROKE_COPY[absi(pick) % BROKE_COPY.size()] % _fmt(short_by)


static func _fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


# ------------------------------------------------------------------ built-in sample data (GDD §1/§2)
const WEAPONS := {
	"zucrow_carbine": {"name": "Zucrow Pulse Carbine", "nick": "", "slot": "primary", "type": "plasma", "dmg": 24.0, "rpm": 630.0, "mag": 36, "reload": 1.65, "range": 60.0, "price": 0,
		"flavor": "Standard issue. Like the Purdue Air Link, but it connects.", "special": "1.5x vs shields. Every 12th shot in a burst is a tracer that pings the target for the whole team."},
	"coil_nailer_2k1": {"name": "2k1 Coil-Nailer", "nick": "", "slot": "primary", "type": "kinetic", "dmg": 34.0, "rpm": 330.0, "mag": 18, "reload": 1.25, "range": 45.0, "price": 600,
		"flavor": "Built in ECE 20001. Passed with a C-minus, which is engineering for 'works.'", "special": "Alt fire Arc-Pin: 2 nails, 45 dmg, chains to 3 targets within 10 m. 3x vs frozen."},
	"cryo_scatter_12": {"name": "Cryo-12 LN2 Scattergun", "nick": "", "slot": "primary", "type": "cryo", "dmg": 112.0, "rpm": 96.0, "mag": 8, "reload": 2.1, "range": 15.0, "price": 900,
		"flavor": "Liquid nitrogen: you used to make ice cream with it. Now you make scrap.", "special": "+1 cryo stack per pellet. At 2 stacks the target turns BRITTLE (3x shatter)."},
	"tesla_arc_rifle": {"name": "Tesla-Coil Arc Rifle", "nick": "Tesla Coil-umbus", "slot": "primary", "type": "emp", "dmg": 9.0, "rpm": 1200.0, "mag": 100, "reload": 1.0, "range": 15.0, "price": 1400,
		"flavor": "Nikola would be proud. Or sue. Possibly both.", "special": "Beam chains to 2 extra targets at 60%. Hold 3 s on one target to stun it. Rain adds +2 chains."},
	"slide_rule_sidearm": {"name": "Slide-Rule Sidearm", "nick": "", "slot": "secondary", "type": "kinetic", "dmg": 42.0, "rpm": 300.0, "mag": 12, "reload": 1.1, "range": 40.0, "price": 0,
		"flavor": "No batteries, no Wi-Fi, no excuses.", "special": "Headshots refund 1 round. Infinite reserve."},
	"grade_curve_revolver": {"name": "Grade-Curve Revolver", "nick": "", "slot": "secondary", "type": "kinetic", "dmg": 85.0, "rpm": 120.0, "mag": 6, "reload": 2.0, "range": 50.0, "price": 1100,
		"flavor": "Five shots of hope, one shot of grace.", "special": "The 6th chamber always crits (x2.5): the curve. Curve kills refund 2 rounds."},
	"train_whistle_cannon": {"name": "Train-Whistle Sonic Cannon", "nick": "", "slot": "heavy", "type": "kinetic", "dmg": 160.0, "rpm": 15.0, "mag": 3, "reload": 4.0, "range": 18.0, "price": 2200,
		"flavor": "Robots stopped at the crossing. Permanently.", "special": "Full charge plays the Boilermaker Special whistle, staggers anything under 1,000 HP and rips shields off."},
	"lorentz_railgun": {"name": "Lorentz Lab Railgun", "nick": "railGun_final_FINAL_v4.sv", "slot": "heavy", "type": "railgun", "dmg": 260.0, "rpm": 45.0, "mag": 5, "reload": 2.4, "range": 120.0, "price": 2600,
		"flavor": "Version 4. Final. FINAL. Do not touch.", "special": "Pierces 3. Overcharge (hold 1.5 s) for x1.8 dmg and wall pierce up to 0.5 m."},
	"tailgate_grill": {"name": "Tailgate Grill Flamethrower", "nick": "The Smokin' Boilermaker", "slot": "heavy", "type": "thermite", "dmg": 14.0, "rpm": 900.0, "mag": 200, "reload": 3.0, "range": 8.0, "price": 1900,
		"flavor": "Tailgate rules: no robots allowed in the lot.", "special": "Leaves burning briquettes. Allies in the cookout smoke regen 3 HP/s. Melts cryo stacks."},
	"drum_mortar": {"name": "World's Largest Drum Mortar", "nick": "", "slot": "heavy", "type": "thermite", "dmg": 180.0, "rpm": 60.0, "mag": 4, "reload": 2.8, "range": 60.0, "price": 2000,
		"flavor": "The World's Largest Drum. Weaponized. The band director has questions.", "special": "5 m AoE. Every BOOM reveals robots within 20 m for 4 s. x2.5 on Hot-Box hatches."},
	"boilermaker_sledge": {"name": "Boilermaker Sledge", "nick": "", "slot": "melee", "type": "kinetic", "dmg": 95.0, "rpm": 75.0, "mag": 0, "reload": 0.0, "range": 2.5, "price": 0,
		"flavor": "Boilermaker: noun. Someone who hits hot metal until it listens.", "special": "Charged slam: 220 + 6 m shockwave, staggers 1.2 s, x3 vs BRITTLE. Frozen hits pay a +10 BB rivet bonus."},
	"unfinished_p_boomerang": {"name": "Unfinished-P Boomerang", "nick": "", "slot": "melee", "type": "kinetic", "dmg": 70.0, "rpm": 50.0, "mag": 0, "reload": 0.0, "range": 25.0, "price": 1300,
		"flavor": "Like the Unfinished P, it'll get done eventually. In the robot's face.", "special": "Hits 4 targets each way. Perfect catch = instant re-throw at +50% dmg."},
	"pete_bot_drone": {"name": "Pete-Bot Sidekick Drone", "nick": "", "slot": "gadget", "type": "kinetic", "dmg": 12.0, "rpm": 400.0, "mag": 0, "reload": 0.0, "range": 30.0, "price": 1500,
		"flavor": "He's got a hammer and zero chill.", "special": "Follows you, taunts robots within 10 m. 45 s or 300 HP, 75 s cooldown."},
	"textbook_grenade": {"name": "MA 26100 Textbook Grenade", "nick": "Calculus", "slot": "gadget", "type": "kinetic", "dmg": 120.0, "rpm": 0.0, "mag": 3, "reload": 0.0, "range": 6.0, "price": 400,
		"flavor": "Gaussian blur? Gaussian BLAST.", "special": "Overwhelmed: +25% dmg taken, -30% speed for 6 s. Carry 3."},
	"bluelight_emp": {"name": "Blue-Light EMP Charge", "nick": "", "slot": "gadget", "type": "emp", "dmg": 95.0, "rpm": 0.0, "mag": 2, "reload": 0.0, "range": 12.0, "price": 500,
		"flavor": "Campus Safety recommends calling for help. We recommend throwing it.", "special": "8 s stun. Opens Hot-Box hatches. Drops drones. Carry 2."},
	"detour_wall": {"name": "Orange-Barrel Detour Wall", "nick": "", "slot": "gadget", "type": "kinetic", "dmg": 0.0, "rpm": 0.0, "mag": 2, "reload": 0.0, "range": 6.0, "price": 450,
		"flavor": "If it slows down 40,000 students every semester, it'll slow a robot.", "special": "1,200 HP wall for 40 s. Robots that touch it get DETOURED (1.5 s confusion)."},
}

const SAMPLE_ITEMS := [
	{"id": "ammo_refill", "name": "Ammo Refill", "category": "ammo", "price": 150, "icon_color": "#CFB991", "flavor": "Every mag, topped off. Smells like brass and victory."},
	{"id": "heavy_ammo", "name": "Heavy Ammo Crate", "category": "ammo", "price": 250, "icon_color": "#FF8A3D", "flavor": "For when 'overkill' is the minimum."},
	{"id": "armor_refill", "name": "Shield Battery Refill", "category": "armor", "price": 200, "icon_color": "#46A8FF", "flavor": "Full shields. Recharge your confidence, too."},
	{"id": "medkit", "name": "Med-Kit", "category": "consumable", "price": 250, "icon_color": "#5BE38A", "flavor": "Band-aids, gauze, and a stern note from the Health Center."},
	{"id": "dining_dollar", "name": "Dining Dollar (Self-Revive)", "category": "consumable", "price": 1200, "icon_color": "#FFC53D", "flavor": "One per match. Swipe it and stand back up."},
	{"id": "respawn_teammate", "name": "Teammate Respawn", "category": "service", "price": 750, "icon_color": "#B966FF", "flavor": "Bring a friend back. They owe you lunch."},
	{"id": "waffle_fry_grenades", "name": "Waffle Fry Grenades", "category": "gadget", "price": 400, "icon_color": "#FFB547", "flavor": "Textbook grenades, but crinkle-cut. Cosmetic, crispy, lethal."},
	{"id": "sauce_cooler", "name": "Sauce Cooler Ammo Pack", "category": "ammo", "price": 175, "icon_color": "#E51636", "flavor": "Ammo packed with signature sauce. Do not dip."},
]

const SAMPLE_PERKS := [
	{"id": "ford_fast_lane", "name": "Ford Fast-Lane", "kind": "meal", "price": 150, "duration_sec": 300, "effects": {"revive_time": -0.4, "sprint": 0.1}, "flavor": "Revive time -40%, sprint +10%. In, out, alive."},
	{"id": "wiley_variety", "name": "Wiley Variety", "kind": "meal", "price": 200, "duration_sec": 360, "effects": {}, "flavor": "Rolls 1 of 4 buffs. Chef's choice. The chef is a Roomba."},
	{"id": "flight_plan", "name": "Flight Plan", "kind": "meal", "price": 175, "duration_sec": 300, "effects": {"jump": 0.4, "fall_dmg": -0.5}, "flavor": "Jump +40%, mid-air dash, half fall damage."},
	{"id": "long_walk_home", "name": "Long Walk Home", "kind": "meal", "price": 175, "duration_sec": 360, "effects": {"armor": 0.2, "knockback": -0.25}, "flavor": "+20% armor, -25% knockback. Character: built."},
	{"id": "windsor_cozy", "name": "Windsor Cozy", "kind": "meal", "price": 200, "duration_sec": 300, "effects": {"dmg": 0.1}, "flavor": "Allies within 12 m deal +10% dmg. Study buddies."},
	{"id": "chicken_armor", "name": "Chicken Armor", "kind": "to_go", "price": 250, "duration_sec": 30, "effects": {"armor": 75}, "flavor": "+75 overcharge shield. Breaded, battle-tested."},
	{"id": "venti_overclock", "name": "Venti Overclock", "kind": "to_go", "price": 225, "duration_sec": 90, "effects": {"fire_rate": 0.25, "move_speed": 0.15}, "flavor": "+25% fire rate, +15% speed. Then the crash."},
	{"id": "snack_stack", "name": "Snack Stack", "kind": "to_go", "price": 120, "duration_sec": 2, "effects": {}, "flavor": "Two pocket snacks, 60 HP each. No stop needed."},
	{"id": "za_party", "name": "Za Party", "kind": "to_go", "price": 300, "duration_sec": 0, "effects": {}, "flavor": "Drop a whole pizza. 4 x 35 HP for the squad."},
	{"id": "balanced_bowl", "name": "Balanced Bowl", "kind": "to_go", "price": 200, "duration_sec": 45, "effects": {}, "flavor": "Immune to slow, burn and stun for 45 s. Inner peace."},
]

const SAMPLE_MODS := [
	{"id": "overclocked_coil", "name": "Overclocked Coil", "category": "barrel", "price": 600, "flavor": "+12% dmg, +10% spread."},
	{"id": "long_bore", "name": "Long Bore", "category": "barrel", "price": 450, "flavor": "+30% range."},
	{"id": "library_mode", "name": "Suppressor \"Library Mode\"", "category": "barrel", "price": 400, "flavor": "-50% aggro radius. Shhh."},
	{"id": "cryo_core", "name": "Cryo Core", "category": "core", "price": 700, "flavor": "Shots add 0.3 cryo stacks."},
	{"id": "emp_core", "name": "EMP Core", "category": "core", "price": 650, "flavor": "5% chance of a 1 s stun."},
	{"id": "plasma_core", "name": "Plasma Core", "category": "core", "price": 550, "flavor": "+25% vs shield, -10% vs hull."},
	{"id": "extended_mag", "name": "Extended Mag", "category": "mag", "price": 500, "flavor": "+35% magazine."},
	{"id": "speed_loader", "name": "Speed Loader", "category": "mag", "price": 550, "flavor": "-30% reload time."},
	{"id": "recycler", "name": "Recycler", "category": "mag", "price": 800, "flavor": "8% chance not to consume ammo."},
	{"id": "squirrels_foot", "name": "Squirrel's Foot", "category": "charm", "price": 300, "flavor": "+5% crit. Squirrels follow you."},
	{"id": "lucky_gold_rivet", "name": "Lucky Gold Rivet", "category": "charm", "price": 750, "flavor": "+15% BB from kills."},
	{"id": "hail_purdue_keychain", "name": "Hail Purdue Keychain", "category": "charm", "price": 400, "flavor": "Kills during a revive heal the reviver 5 HP."},
]

const SAMPLE_STOPS := [
	{"id": "chickfila_frieda_parker", "display_name": "Chick-fil-A @ Frieda Parker", "short_name": "Chick-fil-A", "kind": "brand",
		"lat": 40.4249, "lon": -86.9216, "perk_id": "chicken_armor", "closed_sundays": true, "mobile_order_bb": 50,
		"shop": {"specialty": "Waffle Fry Grenades & Sauce Cooler ammo", "discount": {}, "stock": ["waffle_fry_grenades", "sauce_cooler", "ammo_refill", "armor_refill", "medkit"],
			"weapons": ["textbook_grenade", "grade_curve_revolver", "coil_nailer_2k1", "cryo_scatter_12", "bluelight_emp"]},
		"signage": {"title": "Chick-fil-A", "subtitle": "Frieda Parker Hall", "colors": {"primary": "#E51636", "secondary": "#FFFFFF", "accent": "#DD0031", "neon": "#FF4D6D"}, "style": "chickfila"},
		"barks": ["My pleasure!", "Welcome to Chick-fil-A, the line is only forty robots deep.", "Mobile order? Smart. Very smart.",
			"Sorry, we're closed Sundays. Even the apocalypse respects that.", "Chicken Armor: breaded, battle-tested.", "Would you like sauce with your shield?",
			"The line wraps around the PMU twice, but it moves, I promise.", "My pleasure! ...The robots? Not my pleasure."]},
	{"id": "ford", "display_name": "Ford Dining Court", "short_name": "Ford", "kind": "dining_court",
		"lat": 40.4320, "lon": -86.9196, "perk_id": "ford_fast_lane", "closed_sundays": false,
		"shop": {"specialty": "Medical: Med-Kits and the Dining Dollar self-revive", "discount": {"consumable": 0.15}, "stock": ["medkit", "dining_dollar", "ammo_refill", "armor_refill", "respawn_teammate"],
			"weapons": ["coil_nailer_2k1", "cryo_scatter_12", "tesla_arc_rifle", "grade_curve_revolver", "unfinished_p_boomerang", "pete_bot_drone", "lorentz_railgun"]},
		"signage": {"title": "FORD", "subtitle": "Dining Court", "colors": {"primary": "#1E3A5F", "secondary": "#F2A900", "accent": "#F2A900", "neon": "#FFD166"}, "style": "ford"},
		"barks": ["Welcome to Ford, where the line moves faster than your GPA drops.", "Grab a tray, grab a med-kit, grab your dignity.",
			"Yes, the robots tried the pasta bar. No, they didn't get it.", "Health's full. Go. People are waiting. Robots are waiting.",
			"Best dining court on campus, says the sign I made.", "You're bleeding on my floor. Here, take this.", "Your swipe's good. Mostly.",
			"Quick in, quick out. That's the Ford way."]},
	{"id": "wiley", "display_name": "Wiley Dining Court", "short_name": "Wiley", "kind": "dining_court", "lat": 40.4285, "lon": -86.9208, "perk_id": "wiley_variety",
		"shop": {"specialty": "Chef's Choice", "weapons": ["tesla_arc_rifle", "grade_curve_revolver"], "stock": ["ammo_refill", "armor_refill"]},
		"signage": {"title": "WILEY", "subtitle": "Dining Court", "colors": {"primary": "#2F6B4F", "accent": "#9BE564"}},
		"barks": ["Variety is the spice of survival."]},
	{"id": "windsor", "display_name": "Windsor Dining Court", "short_name": "Windsor", "kind": "dining_court", "lat": 40.4264, "lon": -86.9208, "perk_id": "windsor_cozy",
		"shop": {"specialty": "Support", "weapons": ["pete_bot_drone"], "stock": ["ammo_refill"]},
		"signage": {"title": "WINDSOR", "subtitle": "Dining Court", "colors": {"primary": "#6B2F2F", "accent": "#E8A87C"}},
		"barks": ["Shh, it's cozy in here. Shoot quietly."]},
	{"id": "hillenbrand", "display_name": "Hillenbrand Dining Court", "short_name": "Hillenbrand", "kind": "dining_court", "lat": 40.4268, "lon": -86.9268, "perk_id": "long_walk_home",
		"shop": {"specialty": "Heavy ammo", "discount": {"heavy": 0.2}, "weapons": ["drum_mortar"], "stock": ["heavy_ammo", "ammo_refill"]},
		"signage": {"title": "HILLENBRAND", "subtitle": "Dining Court", "colors": {"primary": "#3D3D6B", "accent": "#A0A0FF"}},
		"barks": ["You made it to Hillenbrand! Honestly, the robots usually give up on the walk."]},
]


# ------------------------------------------------------------------ loaders
static func clear_cache() -> void:
	_cache.clear()


static func load_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var txt := f.get_as_text()
	var j := JSON.new()
	if j.parse(txt) != OK:
		push_warning("[ShopData] bad JSON %s: %s" % [path, j.get_error_message()])
		return null
	return j.data


## Normalises {version, <key>:[...]}, [...] or {id:{...}} into an Array of dicts with "id".
static func _as_list(v: Variant, key: String) -> Array:
	var out: Array = []
	if v is Array:
		for e in v:
			if e is Dictionary:
				out.append(e)
	elif v is Dictionary:
		if v.has(key) and (v[key] is Array or v[key] is Dictionary):
			return _as_list(v[key], key)
		for k in v.keys():
			if v[k] is Dictionary:
				var d: Dictionary = (v[k] as Dictionary).duplicate()
				if not d.has("id"):
					d["id"] = str(k)
				out.append(d)
	return out


static func catalog() -> Script:
	if _cache.has("catalog"):
		return _cache["catalog"]
	var s: Script = null
	if ResourceLoader.exists(CATALOG_PATH):
		s = load(CATALOG_PATH) as Script
	_cache["catalog"] = s
	return s


static func weapon_db() -> Script:
	if _cache.has("wdb"):
		return _cache["wdb"]
	var s: Script = null
	if ResourceLoader.exists(WEAPON_DB_PATH):
		s = load(WEAPON_DB_PATH) as Script
	_cache["wdb"] = s
	return s


## Calls a static method on the economy catalog if it exists. Returns `fallback` otherwise.
static func cat_call(method: String, args: Array = [], fallback: Variant = null) -> Variant:
	var c := catalog()
	if c == null:
		return fallback
	if not _script_has_method(c, method):
		return fallback
	return c.callv(method, args)


static func _script_has_method(s: Script, method: String) -> bool:
	if s == null:
		return false
	for m in s.get_script_method_list():
		if str(m.get("name", "")) == method:
			return true
	return false


static func _list_from(key: String, file: String, cat_methods: Array, fallback: Array) -> Array:
	if _cache.has(key):
		return _cache[key]
	var out: Array = []
	for m in cat_methods:
		var v: Variant = cat_call(m, [])
		if v != null:
			out = _as_list(v, key)
			if not out.is_empty():
				break
	if out.is_empty():
		out = _as_list(load_json(DATA_DIR + file), key)
	if out.is_empty():
		out = fallback.duplicate(true)
	_cache[key] = out
	return out


static func stops() -> Array:
	return _list_from("stops", "stops.json", ["get_stops", "all_stops", "stops"], SAMPLE_STOPS)


static func items() -> Array:
	var base := _list_from("items", "items.json", ["get_items", "all_items", "items"], [])
	if base.is_empty():
		if not _cache.has("items_fallback"):
			var fb: Array = []
			for wid in WEAPONS.keys():
				var w: Dictionary = WEAPONS[wid]
				fb.append({"id": wid, "name": w.name, "category": "weapon", "weapon_id": wid, "slot": w.slot, "price": w.price, "tier": 0, "flavor": w.flavor})
			fb.append_array(SAMPLE_ITEMS.duplicate(true))
			_cache["items_fallback"] = fb
		return _cache["items_fallback"]
	return base


static func perks() -> Array:
	return _list_from("perks", "perks.json", ["get_perks", "all_perks", "perks"], SAMPLE_PERKS)


static func mods() -> Array:
	return _list_from("mods", "mods.json", ["get_mods", "all_mods", "mods"], SAMPLE_MODS)


static func find_by_id(list: Array, id: Variant) -> Dictionary:
	var sid := str(id)
	for e in list:
		if str(e.get("id", "")) == sid:
			return e
	return {}


static func stop_by_id(id: Variant) -> Dictionary:
	var d: Variant = cat_call("get_stop_data", [str(id)])
	if d is Dictionary and not (d as Dictionary).is_empty() and not bool(d.get("_fallback", false)):
		return d
	d = cat_call("get_stop", [StringName(str(id))])
	if d is Dictionary and not (d as Dictionary).is_empty():
		return d
	var s := find_by_id(stops(), id)
	if s.is_empty():
		# fuzzy (e.g. "chickfila" -> "chickfila_frieda_parker")
		for e in stops():
			if str(e.get("id", "")).begins_with(str(id)) or str(id).begins_with(str(e.get("id", "_none_"))):
				return e
	return s


static func item_by_id(id: Variant) -> Dictionary:
	var d: Variant = cat_call("get_item", [StringName(str(id))])
	if d is Dictionary and not (d as Dictionary).is_empty():
		return d
	var it := find_by_id(items(), id)
	if it.is_empty():
		it = find_by_id(perks(), id)
	if it.is_empty():
		it = find_by_id(mods(), id)
	return it


# ------------------------------------------------------------------ weapons
static func is_weapon_item(it: Dictionary) -> bool:
	var c := str(it.get("category", ""))
	return c == "weapon" or c == "weapons" or (it.has("weapon_id") and c in ["", "gadget", "gadget_weapon"])


## True when the economy catalog (ShopCatalog.gd) is present and exposes the pricing API.
static func has_catalog() -> bool:
	return _script_has_method(catalog(), "compute_price")


## Item id to send to ShopService for a mod (catalog uses "mod_<id>").
static func mod_purchase_id(mod_id: String) -> String:
	if has_catalog() and not mod_id.begins_with("mod_"):
		return "mod_" + mod_id
	return mod_id


static func upgrade_price(from_tier: int) -> int:
	if has_catalog():
		var r: Variant = cat_call("upgrade_rule", [from_tier], {})
		if r is Dictionary and not (r as Dictionary).is_empty():
			return int(r.get("price", 0))
		return 0
	return 1500 if from_tier == 2 else (3000 if from_tier == 3 else 0)


static func reroll_price() -> int:
	var v: Variant = cat_call("reroll_price", [], 150)
	return int(v) if v != null else 150


static func weapon_id_of(it: Dictionary) -> String:
	return str(it.get("weapon_id", it.get("id", "")))


static func weapon_def(wid: String) -> Dictionary:
	var d: Dictionary = WEAPONS.get(wid, {}).duplicate()
	var db := weapon_db()
	if db != null and _script_has_method(db, "get_def"):
		var ext: Variant = db.call("get_def", StringName(wid))
		if ext is Dictionary and not (ext as Dictionary).is_empty():
			if ext.has("name"):
				d["name"] = ext["name"]
			if ext.has("nickname") and str(ext["nickname"]) != "":
				d["nick"] = ext["nickname"]
			if ext.has("slot"):
				d["slot"] = str(ext["slot"])
			if ext.has("flavor"):
				d["flavor"] = ext["flavor"]
			if ext.has("special") and ext["special"] is String:
				d["special"] = ext["special"]
	if d.is_empty():
		d = {"name": wid.capitalize(), "nick": "", "slot": "primary", "type": "kinetic", "dmg": 0.0, "rpm": 0.0, "mag": 0, "reload": 0.0, "range": 0.0, "price": 0, "flavor": "", "special": ""}
	if has_catalog():
		var it: Variant = cat_call("get_item", [wid], {})
		if it is Dictionary and not (it as Dictionary).is_empty():
			for k in ["name", "flavor", "special"]:
				if it.has(k) and str(it[k]) != "":
					d[k] = str(it[k])
	return d


## Returns {damage, rpm, mag, reload, range} for a weapon at tier (ShopCatalog / weapon_db when available).
static func weapon_stats(wid: String, tier: int = 0) -> Dictionary:
	tier = clampi(tier, 0, 4)
	if has_catalog():
		var cs: Variant = cat_call("weapon_stats", [wid, tier], {})
		if cs is Dictionary and not (cs as Dictionary).is_empty() and cs.has("damage"):
			var dmg := float(cs.get("damage", 0.0))
			var pel := int(cs.get("pellets", 1))
			if pel > 1:
				dmg *= float(pel)
			return {"damage": dmg, "rpm": float(cs.get("rpm", 0.0)), "mag": float(cs.get("mag", 0)),
				"reload": float(cs.get("reload", 0.0)), "range": float(cs.get("range_m", cs.get("range", 0.0)))}
	var db := weapon_db()
	if db != null and _script_has_method(db, "compute_stats"):
		var st: Variant = db.call("compute_stats", StringName(wid), tier, [])
		if st is Dictionary and not (st as Dictionary).is_empty():
			var pellets := maxf(1.0, float(st.get("pellets", 1)))
			var params: Dictionary = st.get("params", {}) if st.get("params", {}) is Dictionary else {}
			var rpm := float(st.get("rpm", 0.0))
			if rpm <= 0.0 and params.has("tick_hz"):
				rpm = float(params["tick_hz"]) * 60.0
			return {"damage": float(st.get("damage", 0.0)) * pellets, "rpm": rpm, "mag": float(st.get("mag", 0)),
				"reload": float(st.get("reload_sec", 0.0)), "range": float(st.get("range_m", 0.0))}
	var w: Dictionary = WEAPONS.get(wid, {})
	if w.is_empty():
		return {"damage": 0.0, "rpm": 0.0, "mag": 0.0, "reload": 0.0, "range": 0.0}
	return {"damage": float(w.dmg) * TIER_DMG_MULT[tier], "rpm": float(w.rpm), "mag": roundf(float(w.mag) * TIER_MAG_MULT[tier]),
		"reload": float(w.reload), "range": float(w.range)}


static func norm_slot(slot: String) -> String:
	if slot.begins_with("gadget"):
		return "gadget"
	return slot


static func weapons_for_stop(stop: Dictionary) -> Array:
	var shop: Dictionary = stop.get("shop", {}) if stop.get("shop", {}) is Dictionary else {}
	var wanted: Array = (shop.get("weapons", []) if shop.get("weapons", []) is Array else []).duplicate()
	var all_items := items()
	# gadgets / throwables from the stock list ride on the weapon rack too
	for sid in (shop.get("stock", []) if shop.get("stock", []) is Array else []):
		var si := find_by_id(all_items, sid)
		if not si.is_empty() and is_weapon_item(si):
			wanted.append(str(sid))
	var out: Array = []
	var seen := {}
	var by_wid := {}
	for it in all_items:
		if is_weapon_item(it):
			by_wid[weapon_id_of(it)] = it
	if wanted.is_empty():
		for it in all_items:
			if is_weapon_item(it) and int(it.get("price", 0)) > 0:
				out.append(_weapon_entry(it))
	else:
		for wid in wanted:
			var key := str(wid)
			if seen.has(key):
				continue
			seen[key] = true
			var it: Dictionary = find_by_id(all_items, key)
			if it.is_empty():
				it = by_wid.get(key, {})
			if it.is_empty():
				var w := weapon_def(key)
				it = {"id": key, "name": w.get("name", key), "category": "weapon", "weapon_id": key, "slot": w.get("slot", "primary"), "price": w.get("price", 0), "tier": 0}
			out.append(_weapon_entry(it))
	var house_ids := {}
	for h in (shop.get("house_weapons", []) if shop.get("house_weapons", []) is Array else []):
		house_ids[str(h)] = true
	for e in out:
		e["house"] = house_ids.has(str(e.get("item_id", ""))) or house_ids.has(str(e.get("weapon_id", "")))
	out.sort_custom(func(a, b):
		if bool(a.get("house", false)) != bool(b.get("house", false)):
			return bool(a.get("house", false))
		var sa := SLOT_ORDER.find(norm_slot(a.slot))
		var sb := SLOT_ORDER.find(norm_slot(b.slot))
		if sa != sb:
			return sa < sb
		return int(a.base_price) < int(b.base_price))
	return out


static func _weapon_entry(it: Dictionary) -> Dictionary:
	var wid := weapon_id_of(it)
	var w := weapon_def(wid)
	var tier := int(it.get("tier", 0))
	var price := int(it.get("price", w.get("price", 0)))
	if price <= 0 and it.has("shop_base"):
		price = int(it.get("shop_base", 0))
	var st: Dictionary = it.get("stats", {}) if it.get("stats", {}) is Dictionary else {}
	var slot := str(it.get("slot", w.get("slot", "primary")))
	var tierable: bool = bool(it.get("tierable", str(it.get("category", "weapon")) == "weapon"))
	return {
		"item_id": str(it.get("id", wid)), "weapon_id": wid, "name": str(it.get("name", w.get("name", wid))),
		"nick": str(w.get("nick", "")), "slot": slot, "tier": tier, "tierable": tierable,
		"base_price": price, "category": str(it.get("category", "weapon")), "flavor": str(it.get("flavor", w.get("flavor", ""))),
		"special": str(it.get("special", w.get("special", ""))), "type": str(st.get("dmg_type", w.get("type", "kinetic"))),
		"heavy": slot == "heavy", "starter": bool(it.get("starter", false)), "qty": int(it.get("qty", 1)),
	}


static func supplies_for_stop(stop: Dictionary) -> Array:
	var shop: Dictionary = stop.get("shop", {}) if stop.get("shop", {}) is Dictionary else {}
	var stock: Array = shop.get("stock", []) if shop.get("stock", []) is Array else []
	var out: Array = []
	var seen := {}
	var global_ids: Array = ["ammo_refill", "armor_refill"]
	var skip_ids := ["citybus_fare", "upgrade_tier", "mod_reroll", "chef_choice", "tier_upgrade"]
	if has_catalog():
		global_ids = []
		for it in items():
			if bool(it.get("global", false)):
				global_ids.append(str(it.get("id", "")))
	for id in stock + global_ids:
		if seen.has(str(id)) or str(id) in skip_ids:
			continue
		seen[str(id)] = true
		var it := find_by_id(items(), id)
		if it.is_empty() and has_catalog():
			var ci: Variant = cat_call("get_item", [str(id)], {})
			if ci is Dictionary:
				it = ci
			if not it.is_empty() and seen.has(str(it.get("id", ""))) and str(it.get("id", "")) != str(id):
				continue
			seen[str(it.get("id", id))] = true
		if it.is_empty() and not has_catalog():
			it = find_by_id(SAMPLE_ITEMS, id)
		if it.is_empty() or is_weapon_item(it):
			continue
		var cat := str(it.get("category", ""))
		if cat in ["perk", "meal", "to_go", "mod"]:
			continue
		out.append(it)
	return out


static func perks_for_stop(stop: Dictionary) -> Array:
	var pid := str(stop.get("perk_id", ""))
	var out: Array = []
	var p := find_by_id(perks(), pid)
	if p.is_empty():
		p = find_by_id(perks(), "perk_" + str(stop.get("id", "")))
	if p.is_empty() and stop.get("perk", null) is Dictionary and not (stop.perk as Dictionary).is_empty():
		p = (stop.perk as Dictionary).duplicate()
		if not p.has("id"):
			p["id"] = pid if pid != "" else "perk_" + str(stop.get("id", ""))
	if p.is_empty():
		p = find_by_id(SAMPLE_PERKS, pid)
	if not p.is_empty():
		pid = str(p.get("id", pid))
		out.append(p)
	# extra to-go from stock (e.g. snack stack sold at several places)
	var shop: Dictionary = stop.get("shop", {}) if stop.get("shop", {}) is Dictionary else {}
	for id in (shop.get("stock", []) if shop.get("stock", []) is Array else []):
		var q := find_by_id(perks(), id)
		if not q.is_empty() and str(q.get("id")) != pid:
			out.append(q)
	return out


## Discount fraction 0..1 for an item at a stop. stops.json: shop.discount {category|slot|"heavy"|item_id: pct}.
static func discount_for(stop: Dictionary, it: Dictionary) -> float:
	var shop: Dictionary = stop.get("shop", {}) if stop.get("shop", {}) is Dictionary else {}
	var disc: Dictionary = shop.get("discount", {}) if shop.get("discount", {}) is Dictionary else {}
	var best := 0.0
	var keys := [str(it.get("id", it.get("item_id", ""))), str(it.get("category", "")), str(it.get("slot", "")), str(it.get("weapon_id", ""))]
	if it.get("heavy", false) or str(it.get("slot", "")) == "heavy":
		keys.append("heavy")
	if str(it.get("category", "")) in ["mod", "mods"]:
		keys.append("mods")
	for k in keys:
		if k != "" and disc.has(k):
			var v := float(disc[k])
			if v > 1.0:
				v /= 100.0
			best = maxf(best, clampf(v, 0.0, 0.9))
	return best


## Local price estimate (the server is authoritative). Returns {price, base, discount}.
## Uses ShopCatalog.base_price/compute_price when present (same math the host runs).
static func price_info(stop: Dictionary, it: Dictionary, tier: int = -1, extra_opts: Dictionary = {}) -> Dictionary:
	var t := int(it.get("tier", 0)) if tier < 0 else tier
	if has_catalog():
		var id := str(it.get("item_id", it.get("id", "")))
		var o := extra_opts.duplicate()
		o["tier"] = t
		var b: Variant = cat_call("base_price", [id, t, o], -1)
		var p: Variant = cat_call("compute_price", [str(stop.get("id", "")), id, o, {"stop_data": stop}], -1)
		if b != null and p != null and int(b) >= 0 and int(p) >= 0:
			var bi := int(b)
			var pi := int(p)
			if pi == 0:
				# Stop-level override (e.g. mobile_order_bb = 0): it's simply free, not a "-100% deal".
				return {"price": 0, "base": 0, "discount": 0.0, "free": true}
			return {"price": pi, "base": maxi(bi, pi), "discount": (1.0 - float(pi) / float(bi)) if bi > 0 and pi < bi else 0.0}
	var base := int(it.get("base_price", it.get("price", 0)))
	if is_weapon_item(it) or str(it.get("category", "")) == "weapon":
		base = int(roundf(float(base) * TIER_PRICE_MULT[clampi(t, 0, 4)] / TIER_PRICE_MULT[clampi(int(it.get("tier", 0)), 0, 4)]))
	var d := discount_for(stop, it)
	var p := int(roundf(float(base) * (1.0 - d)))
	return {"price": p, "base": base, "discount": d}


## lat/lon -> world XZ (CONTRACT §1).
static func latlon_to_xz(lat: float, lon: float) -> Vector2:
	return Vector2((lon - (-86.9140682)) * 84740.0827, -(lat - 40.4272802) * 111132.0)


static func stop_xz(stop: Dictionary) -> Vector2:
	var e: Variant = stop.get("entrance_xz", null)
	if e is Array and (e as Array).size() >= 2:
		return Vector2(float(e[0]), float(e[1]))
	if stop.has("lat") and stop.has("lon"):
		return latlon_to_xz(float(stop.lat), float(stop.lon))
	return Vector2.ZERO


static func stop_title(stop: Dictionary) -> String:
	var sg: Dictionary = stop.get("signage", {}) if stop.get("signage", {}) is Dictionary else {}
	var t := str(sg.get("title", ""))
	if t == "":
		t = str(stop.get("display_name", stop.get("short_name", stop.get("id", "Rest Stop"))))
	return t


static func stop_subtitle(stop: Dictionary) -> String:
	var sg: Dictionary = stop.get("signage", {}) if stop.get("signage", {}) is Dictionary else {}
	var s := str(sg.get("subtitle", ""))
	var dn := str(stop.get("display_name", ""))
	if s == "" and dn != "" and dn != stop_title(stop):
		s = dn
	return s


static func stop_colors(stop: Dictionary) -> Dictionary:
	var sg: Dictionary = stop.get("signage", {}) if stop.get("signage", {}) is Dictionary else {}
	var c: Dictionary = sg.get("colors", {}) if sg.get("colors", {}) is Dictionary else {}
	return c
