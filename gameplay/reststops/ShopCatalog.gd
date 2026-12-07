extends RefCounted
## ShopCatalog — static loader/cache + server-side price computation for the Rest Stop shop.
## Owner: reststops/economy. No class_name: use `const ShopCatalog := preload("res://gameplay/reststops/ShopCatalog.gd")`.
##
## Data: res://data/reststops/{items,perks,mods}.json (economy) + stops.json (data worker; tolerated missing).
## Optional: res://data/weapons/defs/<weapon_id>.json (Weapons team) — preferred for weapon stats shown in the UI.
##
## Price model (all integer BB, rounded to the nearest 5):
##   weapon  = (price or shop_base for starters) * rarity.price_mult[tier]
##   perk    = perks.json price;  mod = mods.json price;  upgrade_tier = mods.json upgrade rule for the weapon's tier
##   then the stop discount (largest single matching discount tag, never stacked), then Wiley Chef's Choice -25%.

const ITEMS_PATH := "res://data/reststops/items.json"
const PERKS_PATH := "res://data/reststops/perks.json"
const MODS_PATH := "res://data/reststops/mods.json"
const STOPS_PATH := "res://data/reststops/stops.json"
const WEAPON_DEFS_DIR := "res://data/weapons/defs/"
const WEAPON_MODS_PATH := "res://data/weapons/mods.json"
const WEAPONS_CATALOG_PATH := "res://data/weapons/catalog.gd"

const MOD_ITEM_PREFIX := "mod_"
const CHEF_CHOICE_ID := "chef_choice"
const CHEF_CHOICE_DISCOUNT := 0.25
const GADGET_SLOTS := ["gadget1", "gadget2"]

## Item-id aliases (Weapons-team weapon ids and short names -> shop item ids).
const ALIASES := {
	"tailgate_grill": "tailgate_grill_flamethrower",
	"bluelight_emp": "bluelight_emp_charge",
	"blue_light_emp": "bluelight_emp_charge",
	"grenade_emp": "bluelight_emp_charge",
	"railgun": "lorentz_railgun",
	"carbine": "zucrow_carbine",
	"respawn": "respawn_teammate",
	"citybus": "citybus_fare",
	"ammo_refill": "ammo_all",
	"shield_refill": "armor_refill",
}

## Built-in discounts used only when a stop has no shop.discount in stops.json (GDD §2).
const DEFAULT_DISCOUNTS := {
	"lawson_on_the_go": {"ammo": 15, "grenade": 15},
	"starbucks_pmu": {"mod": 10},
	"starbucks_msee": {"mod": 10},
	"hillenbrand": {"heavy_ammo": 20},
}

## Built-in stock used only when stops.json is missing or a stop has no shop block (GDD §2 specialties).
const DEFAULT_STOCK := {
	"ford": {"specialty": "medical", "stock": ["med_kit", "dining_dollar", "ammo_primary", "ammo_secondary"], "weapons": ["coil_nailer_2k1"]},
	"wiley": {"specialty": "chef_choice", "stock": ["med_kit", "ammo_primary", "ammo_secondary"], "weapons": ["cryo_scatter_12", "grade_curve_revolver"]},
	"earhart": {"specialty": "mobility", "stock": ["detour_wall", "jetpack_tray", "ammo_primary"], "weapons": ["unfinished_p_boomerang"]},
	"hillenbrand": {"specialty": "heavy", "stock": ["ammo_heavy", "ammo_primary"], "weapons": ["drum_mortar", "train_whistle_cannon"]},
	"windsor": {"specialty": "support", "stock": ["pete_bot_drone", "med_kit", "ammo_secondary"], "weapons": []},
	"chickfila_frieda_parker": {"specialty": "sauce", "stock": ["waffle_fry_grenade", "sauce_cooler"], "weapons": []},
	"starbucks_pmu": {"specialty": "mods", "stock": ["ammo_secondary"], "weapons": ["tesla_arc_rifle"]},
	"starbucks_msee": {"specialty": "mods", "stock": ["ammo_secondary"], "weapons": ["tesla_arc_rifle"]},
	"lawson_on_the_go": {"specialty": "cheap_ammo", "stock": ["ammo_primary", "ammo_secondary", "ammo_heavy", "textbook_grenade", "bluelight_emp_charge", "med_kit"], "weapons": []},
	"petes_za": {"specialty": "grill", "stock": ["pizza_box"], "weapons": ["tailgate_grill_flamethrower", "boilermaker_sledge"]},
	"onebowl": {"specialty": "rerolls", "stock": ["mod_reroll", "med_kit"], "weapons": []},
	"sushi_boss_south": {"specialty": "precision", "stock": ["bluelight_emp_charge", "ammo_primary"], "weapons": ["coil_nailer_2k1"]},
	"pmu_food_hall": {"specialty": "variety", "stock": ["ammo_primary", "ammo_secondary", "ammo_heavy", "med_kit", "textbook_grenade", "pizza_box"], "weapons": ["zucrow_carbine", "grade_curve_revolver", "lorentz_railgun"]},
	"panera_meredith": {"specialty": "comfort", "stock": ["med_kit", "ammo_secondary"], "weapons": ["slide_rule_sidearm"]},
	"qdoba_meredith": {"specialty": "spice", "stock": ["ammo_heavy", "textbook_grenade"], "weapons": ["cryo_scatter_12"]},
	"au_bon_pain_walc": {"specialty": "study", "stock": ["bluelight_emp_charge", "textbook_grenade"], "weapons": ["lorentz_railgun"]},
	"the_burrow": {"specialty": "fortify", "stock": ["ammo_heavy", "detour_wall"], "weapons": ["train_whistle_cannon"]},
	"famous_franks": {"specialty": "comfort", "stock": ["med_kit", "pizza_box"], "weapons": ["grade_curve_revolver"]},
	"harrison_grill": {"specialty": "late_night", "stock": ["ammo_primary", "sauce_cooler"], "weapons": ["zucrow_carbine"]},
}

const REASON_TEXT := {
	"ok": "Thanks for your purchase. Boiler up!",
	"insufficient_funds": "Card declined. Your Boiler Bucks are as empty as Hillenbrand on a Friday.",
	"closed": "Shop's closed. Take it up with the robots (or the shutters).",
	"not_stocked": "We don't carry that here. Try another stop.",
	"dead": "The dead don't shop. Get revived first.",
	"cooldown": "Easy there. Give it a second.",
	"slot_full": "Your pockets are full. Use something first.",
	"limit": "One per match. The registrar was very clear.",
	"full": "You're already topped off.",
	"no_weapon": "You need a weapon in that slot first.",
	"max_tier": "That weapon can't be upgraded here.",
	"no_target": "Nobody needs re-enrolling right now.",
	"invalid": "That order doesn't compute.",
	"not_host": "Purchases are handled by the host.",
	"failed": "Transaction failed. Nothing was charged.",
	"too_far": "Step up to the counter. We don't do curbside for robots.",
	"use_citybus": "Fares are paid at the CityBus stop. Wave your card at the driver, not at me.",
}

static var _items: Dictionary = {}
static var _items_order: Array = []
static var _rarity: Dictionary = {}
static var _rarity_order: Array = []
static var _perks: Dictionary = {}
static var _perk_ids: Array = []
static var _mods: Dictionary = {}
static var _mod_ids: Array = []
static var _mods_meta: Dictionary = {}
static var _stops: Dictionary = {}
static var _stops_order: Array = []
static var _stops_loaded_ok: bool = false
static var _weapon_defs: Dictionary = {}
static var _weapon_mod_map: Dictionary = {}
static var _loaded: bool = false
# Weapons catalog prices are copied into plain tables (no static reference to the Script is kept).
static var _wprice: Dictionary = {}     # "weapon_id|tier" -> int
static var _mprice: Dictionary = {}     # weapons mod id -> int
static var _wcat_ready: bool = false
## Set false to ignore data/weapons/catalog.gd prices (tests that pin our own JSON prices).
static var use_weapons_prices: bool = true


# ---------------------------------------------------------------- loading
static func ensure_loaded() -> void:
	if not _loaded:
		reload()


## Drop every cached table (call on shutdown / tests). Next access lazily reloads.
static func clear_cache() -> void:
	_loaded = false
	_items = {}
	_items_order = []
	_rarity = {}
	_rarity_order = []
	_perks = {}
	_perk_ids = []
	_mods = {}
	_mod_ids = []
	_mods_meta = {}
	_stops = {}
	_stops_order = []
	_stops_loaded_ok = false
	_weapon_defs = {}
	_weapon_mod_map = {}
	_wprice = {}
	_mprice = {}
	_wcat_ready = false


static func reload() -> void:
	_loaded = true
	_wcat_ready = false
	_wprice = {}
	_mprice = {}
	_items = {}
	_items_order = []
	_rarity = {}
	_rarity_order = []
	_perks = {}
	_perk_ids = []
	_mods = {}
	_mod_ids = []
	_mods_meta = {}
	_weapon_defs = {}
	_weapon_mod_map = {}
	var items_doc: Variant = _read_json(ITEMS_PATH)
	if items_doc is Dictionary:
		var rar: Variant = items_doc.get("rarity", {})
		if rar is Dictionary:
			_rarity = rar
			var order: Variant = rar.get("_order", [])
			if order is Array:
				_rarity_order = order
		var arr: Variant = items_doc.get("items", [])
		if arr is Array:
			for it in arr:
				if it is Dictionary and it.has("id"):
					_items[String(it["id"])] = it
					_items_order.append(String(it["id"]))
	if _rarity_order.is_empty():
		_rarity_order = ["freshman", "sophomore", "junior", "senior", "grad"]
	var perks_doc: Variant = _read_json(PERKS_PATH)
	if perks_doc is Dictionary:
		for k in perks_doc.keys():
			var v: Variant = perks_doc[k]
			if String(k).begins_with("perk_") and v is Dictionary:
				_perks[String(k)] = v
		var ids: Variant = perks_doc.get("_ids", [])
		if ids is Array and not ids.is_empty():
			for i in ids:
				if _perks.has(String(i)):
					_perk_ids.append(String(i))
		else:
			_perk_ids = _perks.keys()
	var mods_doc: Variant = _read_json(MODS_PATH)
	if mods_doc is Dictionary:
		_mods_meta = mods_doc
		var m: Variant = mods_doc.get("mods", {})
		if m is Dictionary:
			_mods = m
		var mids: Variant = mods_doc.get("_ids", [])
		if mids is Array and not mids.is_empty():
			for i in mids:
				if _mods.has(String(i)):
					_mod_ids.append(String(i))
		else:
			_mod_ids = _mods.keys()
	_load_weapon_mod_map()
	reload_stops()


static func reload_stops() -> void:
	_stops = {}
	_stops_order = []
	_stops_loaded_ok = false
	var doc: Variant = _read_json(STOPS_PATH)
	var arr: Variant = null
	if doc is Dictionary:
		arr = doc.get("stops", [])
	elif doc is Array:
		arr = doc
	if arr is Array:
		for s in arr:
			if s is Dictionary and s.has("id"):
				_stops[String(s["id"])] = s
				_stops_order.append(String(s["id"]))
		_stops_loaded_ok = not _stops.is_empty()


static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var txt := FileAccess.get_file_as_string(path)
	if txt.is_empty():
		return null
	if txt.unicode_at(0) == 0xFEFF:
		txt = txt.substr(1)
	var j := JSON.new()
	if j.parse(txt) != OK:
		push_warning("ShopCatalog: JSON parse error in %s line %d: %s" % [path, j.get_error_line(), j.get_error_message()])
		return null
	return j.data


static func _load_weapon_mod_map() -> void:
	# Map our mod ids to the Weapons team's mod ids (by id or by display name) if their mods.json exists.
	var doc: Variant = _read_json(WEAPON_MODS_PATH)
	if doc == null:
		return
	var entries: Array = []
	var src: Variant = doc
	if doc is Dictionary and doc.has("mods"):
		src = doc["mods"]
	if src is Dictionary:
		for k in src.keys():
			var e: Variant = src[k]
			if e is Dictionary:
				var d: Dictionary = e.duplicate()
				if not d.has("id"):
					d["id"] = String(k)
				entries.append(d)
	elif src is Array:
		for e in src:
			if e is Dictionary:
				entries.append(e)
	for mid in _mods.keys():
		var mine: Dictionary = _mods[mid]
		var my_name := _norm(String(mine.get("name", mid)))
		for e in entries:
			var eid := String(e.get("id", ""))
			if eid == mid or _norm(String(e.get("name", ""))) == my_name or _norm(eid) == _norm(mid):
				_weapon_mod_map[mid] = eid
				break


static func _norm(s: String) -> String:
	var out := ""
	for c in s.to_lower():
		if (c >= "a" and c <= "z") or (c >= "0" and c <= "9"):
			out += c
	return out


# ---------------------------------------------------------------- queries
static func item_ids() -> Array:
	ensure_loaded()
	return _items_order.duplicate()


static func resolve_id(item_id) -> String:
	ensure_loaded()
	var s := String(item_id)
	if _items.has(s) or _perks.has(s) or s == CHEF_CHOICE_ID:
		return s
	if ALIASES.has(s):
		return String(ALIASES[s])
	if s.begins_with(MOD_ITEM_PREFIX) and _mods.has(s.substr(MOD_ITEM_PREFIX.length())):
		return s
	if _mods.has(s):
		return MOD_ITEM_PREFIX + s
	# weapon_id -> item id (e.g. Weapons ids)
	for id in _items_order:
		if String(_items[id].get("weapon_id", "")) == s and String(_items[id].get("skin", "")) == "":
			return id
	return s


## Returns a read-only view of any purchasable id: shop item, perk ("perk_*"), or mod ("mod_<id>").
## Perks/mods are wrapped as items: {id, name, category: perk|mod, price, flavor, ...}.
static func get_item(item_id) -> Dictionary:
	ensure_loaded()
	var id := resolve_id(item_id)
	if _items.has(id):
		return _items[id]
	if _perks.has(id):
		var p: Dictionary = _perks[id]
		return {"id": id, "name": p.get("name", id), "category": "perk", "price": int(p.get("price", 0)),
			"flavor": p.get("flavor", ""), "summary": p.get("summary", ""), "kind": p.get("kind", "meal"),
			"icon_color": p.get("icon_color", "#FFFFFF"), "discount_tags": ["perk", String(p.get("kind", "meal"))],
			"effect": {"type": "perk", "perk_id": id}}
	if id.begins_with(MOD_ITEM_PREFIX):
		var mid := id.substr(MOD_ITEM_PREFIX.length())
		if _mods.has(mid):
			var m: Dictionary = _mods[mid]
			return {"id": id, "name": m.get("name", mid), "category": "mod", "price": int(m.get("price", 0)),
				"flavor": m.get("flavor", ""), "summary": m.get("summary", ""), "mod_category": m.get("category", ""),
				"icon_color": _mod_cat_color(String(m.get("category", ""))), "discount_tags": ["mod"],
				"global": true, "effect": {"type": "mod", "mod_id": mid}}
	return {}


static func _mod_cat_color(cat: String) -> String:
	var cats: Variant = _mods_meta.get("categories", {})
	if cats is Dictionary and cats.has(cat):
		return String(cats[cat].get("color", "#FFFFFF"))
	return "#FFFFFF"


static func has_item(item_id) -> bool:
	return not get_item(item_id).is_empty()


static func get_perk(perk_id) -> Dictionary:
	ensure_loaded()
	return _perks.get(String(perk_id), {})


static func perk_ids() -> Array:
	ensure_loaded()
	return _perk_ids.duplicate()


static func get_mod(mod_id) -> Dictionary:
	ensure_loaded()
	var s := String(mod_id)
	if s.begins_with(MOD_ITEM_PREFIX) and not _mods.has(s):
		s = s.substr(MOD_ITEM_PREFIX.length())
	return _mods.get(s, {})


static func mod_ids() -> Array:
	ensure_loaded()
	return _mod_ids.duplicate()


static func weapons_mod_id(mod_id) -> String:
	## Mod id to pass to WeaponRig.apply_mod (Weapons team id if mapped, else ours).
	ensure_loaded()
	return String(_weapon_mod_map.get(String(mod_id), String(mod_id)))


static func mod_value(mod_id, stat: String, roll: float) -> float:
	var m := get_mod(mod_id)
	var eff: Variant = m.get("effects", {})
	if not (eff is Dictionary) or not eff.has(stat):
		return 0.0
	var v: Variant = eff[stat]
	if v is Dictionary:
		return lerpf(float(v.get("min", 0.0)), float(v.get("max", 0.0)), clampf(roll, 0.0, 1.0))
	return float(v)


static func mod_effects(mod_id, roll: float) -> Dictionary:
	var out := {}
	var m := get_mod(mod_id)
	var eff: Variant = m.get("effects", {})
	if eff is Dictionary:
		for k in eff.keys():
			out[String(k)] = mod_value(mod_id, String(k), roll)
	return out


static func upgrade_rule(from_tier: int) -> Dictionary:
	ensure_loaded()
	var up: Variant = _mods_meta.get("upgrade", {})
	if up is Dictionary:
		var rules: Variant = up.get("rules", [])
		if rules is Array:
			for r in rules:
				if r is Dictionary and int(r.get("from_tier", -1)) == from_tier:
					return r
	if from_tier == 2:
		return {"from_tier": 2, "to_tier": 3, "price": 1500}
	if from_tier == 3:
		return {"from_tier": 3, "to_tier": 4, "price": 3000}
	return {}


static func reroll_price() -> int:
	ensure_loaded()
	var rr: Variant = _mods_meta.get("reroll", {})
	if rr is Dictionary:
		return int(rr.get("price", 150))
	return 150


# ---------------------------------------------------------------- rarity
static func tier_count() -> int:
	ensure_loaded()
	return _rarity_order.size()


static func rarity(tier: int) -> Dictionary:
	ensure_loaded()
	var t := clampi(tier, 0, _rarity_order.size() - 1)
	var key := String(_rarity_order[t])
	var r: Variant = _rarity.get(key, {})
	if r is Dictionary and not r.is_empty():
		return r
	var defaults := [
		{"tier": 0, "name": "Freshman", "alias": "Common", "color": "#F2F2F2", "dmg_mult": 1.0, "mag_mult": 1.0, "mod_slots": 1, "price_mult": 1.0},
		{"tier": 1, "name": "Sophomore", "alias": "Uncommon", "color": "#4FD66B", "dmg_mult": 1.1, "mag_mult": 1.1, "mod_slots": 1, "price_mult": 1.4},
		{"tier": 2, "name": "Junior", "alias": "Rare", "color": "#3D8BFF", "dmg_mult": 1.22, "mag_mult": 1.2, "mod_slots": 2, "price_mult": 2.0},
		{"tier": 3, "name": "Senior", "alias": "Epic", "color": "#A64DFF", "dmg_mult": 1.36, "mag_mult": 1.3, "mod_slots": 2, "price_mult": 3.0},
		{"tier": 4, "name": "Grad Student", "alias": "Legendary", "color": "#FFC629", "dmg_mult": 1.5, "mag_mult": 1.4, "mod_slots": 3, "price_mult": 4.5},
	]
	return defaults[t]


static func rarity_name(tier: int) -> String:
	return String(rarity(tier).get("name", "Freshman"))


static func rarity_color(tier: int) -> Color:
	return Color.from_string(String(rarity(tier).get("color", "#FFFFFF")), Color.WHITE)


static func mod_slots_for_tier(tier: int) -> int:
	return int(rarity(tier).get("mod_slots", 1))


# ---------------------------------------------------------------- weapon stats (UI compare)
static func weapon_def(weapon_id) -> Dictionary:
	## Weapons-team def (data/weapons/defs/<id>.json) if present; cached; {} otherwise.
	ensure_loaded()
	var wid := String(weapon_id)
	if _weapon_defs.has(wid):
		return _weapon_defs[wid]
	var d: Variant = _read_json(WEAPON_DEFS_DIR + wid + ".json")
	var out: Dictionary = d if d is Dictionary else {}
	_weapon_defs[wid] = out
	return out


static func weapon_stats(item_id, tier: int = 0) -> Dictionary:
	## {damage, rpm, mag, reload, range_m, dmg_type, pellets?, reserve?, tier, tier_name, tier_color, mod_slots}
	var it := get_item(item_id)
	if it.is_empty():
		return {}
	var base: Dictionary = (it.get("stats", {}) as Dictionary).duplicate()
	var def := weapon_def(it.get("weapon_id", it.get("id", "")))
	if not def.is_empty():
		var mapping := {"damage": "damage", "rpm": "rpm", "mag": "mag", "reload_sec": "reload", "range_m": "range_m",
			"damage_type": "dmg_type", "pellets": "pellets", "reserve": "reserve"}
		for k in mapping.keys():
			if def.has(k) and def[k] != null:
				base[mapping[k]] = def[k]
		base["source"] = "weapons_def"
	else:
		base["source"] = "shop_catalog"
	var r := rarity(tier) if bool(it.get("tierable", false)) else rarity(0)
	if base.has("damage"):
		base["damage"] = snappedf(float(base["damage"]) * float(r.get("dmg_mult", 1.0)), 0.1)
	if base.has("mag") and int(base["mag"]) > 0:
		base["mag"] = int(round(float(base["mag"]) * float(r.get("mag_mult", 1.0))))
	base["tier"] = int(r.get("tier", 0))
	base["tier_name"] = String(r.get("name", ""))
	base["tier_color"] = String(r.get("color", "#FFFFFF"))
	base["mod_slots"] = int(r.get("mod_slots", 1))
	return base


## Weapons team price authority (res://data/weapons/catalog.gd: weapon_price(id, tier), mod_price(mod_id)).
## Returns the script (null if absent/broken) WITHOUT caching it in a static var; prices are copied once into
## plain Dictionaries by _build_wcat_tables(), so no Script reference outlives the scene (exit-time safety).
static func weapons_catalog() -> Object:
	if not ResourceLoader.exists(WEAPONS_CATALOG_PATH):
		return null
	var s: Variant = load(WEAPONS_CATALOG_PATH)
	if s is Script and (s as Script).can_instantiate():
		for m in (s as Script).get_script_method_list():
			if String(m.get("name", "")) == "weapon_price":
				return s
	return null


static func _build_wcat_tables() -> void:
	_wcat_ready = true
	_wprice = {}
	_mprice = {}
	var wc := weapons_catalog()
	if wc == null:
		return
	var has_mod_price := false
	for m in (wc as Script).get_script_method_list():
		if String(m.get("name", "")) == "mod_price":
			has_mod_price = true
	ensure_loaded()
	for id in _items_order:
		var it: Dictionary = _items[id]
		var cat := String(it.get("category", ""))
		if cat != "weapon" and cat != "gadget":
			continue
		var wid := String(it.get("weapon_id", it.get("id", "")))
		var tiers := tier_count() if bool(it.get("tierable", false)) else 1
		for t in range(tiers):
			var v: Variant = wc.callv("weapon_price", [StringName(wid), t])
			if v is int or v is float:
				_wprice["%s|%d" % [wid, t]] = int(v)
	if has_mod_price:
		for mid in _mod_ids:
			var wm := weapons_mod_id(String(mid))
			var v2: Variant = wc.callv("mod_price", [StringName(wm)])
			if v2 is int or v2 is float:
				_mprice[wm] = int(v2)
	wc = null


static func _wcat_price(method: String, args: Array) -> int:
	if not _wcat_ready:
		_build_wcat_tables()
	if method == "weapon_price" and args.size() >= 2:
		return int(_wprice.get("%s|%d" % [String(args[0]), int(args[1])], -1))
	if method == "mod_price" and args.size() >= 1:
		return int(_mprice.get(String(args[0]), -1))
	return -1


## Highest weapon tier a client may order at this stop (Chef's Choice keeps its rolled tier).
## stops.json shop.max_tier wins; else dining courts / food hall -> Senior (3), everything else -> Junior (2).
static func max_tier_for_stop(stop_id, stop_data: Dictionary = {}) -> int:
	var sd := stop_data if not stop_data.is_empty() else get_stop_data(stop_id)
	var shop: Variant = sd.get("shop", {})
	if shop is Dictionary and shop.has("max_tier"):
		return clampi(int(shop["max_tier"]), 0, tier_count() - 1)
	var kind := String(sd.get("kind", ""))
	if kind == "":
		kind = "dining_court" if String(sd.get("id", stop_id)) in ["ford", "wiley", "earhart", "hillenbrand", "windsor"] \
			else ("food_hall" if String(sd.get("id", stop_id)) == "pmu_food_hall" else "")
	if kind == "dining_court" or kind == "food_hall":
		return mini(3, tier_count() - 1)
	return mini(2, tier_count() - 1)


# ---------------------------------------------------------------- stops / stock
static func stops_available() -> bool:
	ensure_loaded()
	if not _stops_loaded_ok:
		reload_stops()
	return _stops_loaded_ok


static func get_stop_data(stop_id) -> Dictionary:
	ensure_loaded()
	var sid := String(stop_id)
	if not _stops.has(sid) and not _stops_loaded_ok:
		reload_stops()
	if _stops.has(sid):
		return _stops[sid]
	if DEFAULT_STOCK.has(sid):
		return {"id": sid, "perk_id": "perk_" + sid, "shop": DEFAULT_STOCK[sid].duplicate(true), "_fallback": true}
	return {}


static func stop_ids() -> Array:
	ensure_loaded()
	if not _stops_order.is_empty():
		return _stops_order.duplicate()
	return DEFAULT_STOCK.keys()


static func _shop_block(stop_id, stop_data: Dictionary) -> Dictionary:
	var shop: Variant = stop_data.get("shop", null)
	if shop is Dictionary and (shop.has("stock") or shop.has("weapons")):
		return shop
	var sid := String(stop_data.get("id", stop_id))
	if DEFAULT_STOCK.has(sid):
		var d: Dictionary = DEFAULT_STOCK[sid].duplicate(true)
		if shop is Dictionary and shop.has("discount"):
			d["discount"] = shop["discount"]
		return d
	return shop if shop is Dictionary else {}


static func stop_perk_id(stop_id, stop_data: Dictionary = {}) -> String:
	var sd := stop_data if not stop_data.is_empty() else get_stop_data(stop_id)
	var pid := String(sd.get("perk_id", ""))
	if pid == "":
		pid = "perk_" + String(sd.get("id", stop_id))
	return pid


static func is_chef_stop(stop_id, stop_data: Dictionary = {}) -> bool:
	var sd := stop_data if not stop_data.is_empty() else get_stop_data(stop_id)
	var shop := _shop_block(stop_id, sd)
	return String(stop_id) == "wiley" or shop.get("chefs_choice", null) is Dictionary \
		or String(shop.get("specialty", "")) in ["chef_choice", "chefs_choice", "random_weapon"]


## stops.json shop.chefs_choice {count, min_tier, discount_pct, reroll} with GDD defaults (1, Junior, 25%, per_visit).
static func chef_config(stop_id, stop_data: Dictionary = {}) -> Dictionary:
	var sd := stop_data if not stop_data.is_empty() else get_stop_data(stop_id)
	var shop := _shop_block(stop_id, sd)
	var cfg := {"count": 1, "min_tier": 2, "discount_pct": CHEF_CHOICE_DISCOUNT, "reroll": "per_visit"}
	var raw: Variant = shop.get("chefs_choice", null)
	if raw is Dictionary:
		for k in raw.keys():
			cfg[String(k)] = raw[k]
	var d := float(cfg["discount_pct"])
	if d > 1.0:
		d /= 100.0
	cfg["discount_pct"] = clampf(d, 0.0, 0.9)
	cfg["min_tier"] = clampi(int(cfg["min_tier"]), 0, 4)
	return cfg


## True if item can be bought at this stop: global items (services/mods), the stop's perk, its stock list
## and weapons list, or the Chef's Choice at Wiley-type stops.
static func is_stocked(stop_id, item_id, stop_data: Dictionary = {}) -> bool:
	var sd := stop_data if not stop_data.is_empty() else get_stop_data(stop_id)
	var id := resolve_id(item_id)
	if id == CHEF_CHOICE_ID:
		return is_chef_stop(stop_id, sd)
	var it := get_item(id)
	if it.is_empty():
		return false
	if String(it.get("category", "")) == "perk":
		return stop_perk_id(stop_id, sd) == id
	if bool(it.get("global", false)):
		return true
	var shop := _shop_block(stop_id, sd)
	for key in ["stock", "weapons"]:
		var lst: Variant = shop.get(key, [])
		if lst is Array:
			for x in lst:
				if resolve_id(x) == id:
					return true
	return false


## Every purchasable id at a stop (UI listing). Mods only included when include_mods (workbench tab).
static func stock_for_stop(stop_id, include_mods: bool = true) -> Array:
	var sd := get_stop_data(stop_id)
	var out: Array = []
	var shop := _shop_block(stop_id, sd)
	if is_chef_stop(stop_id, sd):
		out.append(CHEF_CHOICE_ID)
	for key in ["weapons", "stock"]:
		var lst: Variant = shop.get(key, [])
		if lst is Array:
			for x in lst:
				var id := resolve_id(x)
				if has_item(id) and not out.has(id):
					out.append(id)
	var pid := stop_perk_id(stop_id, sd)
	if _perks.has(pid) and not out.has(pid):
		out.append(pid)
	for id in _items_order:
		if bool(_items[id].get("global", false)) and bool(_items[id].get("listed", true)) and not out.has(id):
			out.append(id)
	if include_mods:
		for mid in _mod_ids:
			out.append(MOD_ITEM_PREFIX + String(mid))
	return out


# ---------------------------------------------------------------- pricing
static func round_price(p: float) -> int:
	return int(round(p / 5.0)) * 5


static func discount_pct(stop_id, item_id, stop_data: Dictionary = {}) -> float:
	## 0..1, the largest stop discount that matches any of the item's discount_tags / category.
	var sd := stop_data if not stop_data.is_empty() else get_stop_data(stop_id)
	var it := get_item(item_id)
	if it.is_empty():
		return 0.0
	var disc: Variant = null
	var shop: Variant = sd.get("shop", {})
	if shop is Dictionary and shop.get("discount", null) is Dictionary:
		disc = shop["discount"]
	if disc == null:
		disc = DEFAULT_DISCOUNTS.get(String(sd.get("id", stop_id)), {})
	if not (disc is Dictionary) or disc.is_empty():
		return 0.0
	var tags: Array = []
	var dt: Variant = it.get("discount_tags", [])
	if dt is Array:
		tags = dt.duplicate()
	tags.append(String(it.get("category", "")))
	tags.append(String(it.get("id", "")))
	if it.has("slot"):
		tags.append(String(it["slot"]))
	var best := 0.0
	for k in disc.keys():
		if tags.has(String(k)):
			var v := float(disc[k])
			if v > 1.0:
				v /= 100.0
			best = maxf(best, clampf(v, 0.0, 0.9))
	return best


static func base_price(item_id, tier: int = 0, opts: Dictionary = {}) -> int:
	## Price before stop discounts. -1 if unknown/unpriceable.
	var it := get_item(item_id)
	if it.is_empty():
		return -1
	var cat := String(it.get("category", ""))
	var p := float(it.get("price", 0))
	if (cat == "weapon" or cat == "gadget") and use_weapons_prices:
		# Weapons catalog is the price authority for weapons/gadget packs (identical bases; starters 0 at Freshman).
		var wp := _wcat_price("weapon_price", [StringName(String(it.get("weapon_id", it.get("id", "")))),
			tier if bool(it.get("tierable", false)) else 0])
		if wp >= 0:
			return round_price(float(wp))
	elif cat == "mod" and use_weapons_prices:
		var mp := _wcat_price("mod_price", [StringName(weapons_mod_id(String(it.get("id", "")).substr(MOD_ITEM_PREFIX.length())))])
		if mp >= 0:
			return round_price(float(mp))
	if (cat == "weapon" or cat == "gadget") and bool(it.get("tierable", false)):
		if p <= 0.0:
			p = float(it.get("shop_base", 300))
		p *= float(rarity(tier).get("price_mult", 1.0))
	elif String(it.get("id", "")) == "upgrade_tier":
		var from_tier := int(opts.get("from_tier", 2))
		var rule := upgrade_rule(from_tier)
		if rule.is_empty():
			return -1
		p = float(rule.get("price", 1500))
	elif String(it.get("id", "")) == "mod_reroll":
		p = float(reroll_price())
	return round_price(p)


## Full server-side price. ctx: {chef_choice:{item_id, tier}, stop_data:{...}} (ShopService passes the peer's Wiley roll
## and the live RestStopSystem stop entry). opts: {tier, from_tier (upgrades)}. Returns -1 if the item is unknown.
static func compute_price(stop_id, item_id, opts: Dictionary = {}, ctx: Dictionary = {}) -> int:
	var sd: Dictionary = ctx.get("stop_data", {})
	if sd.is_empty():
		sd = get_stop_data(stop_id)
	var id := resolve_id(item_id)
	var tier := int(opts.get("tier", 0))
	var chef: Dictionary = ctx.get("chef_choice", {})
	if id == CHEF_CHOICE_ID:
		if chef.is_empty():
			return -1
		id = String(chef.get("item_id", ""))
		tier = int(chef.get("tier", 2))
	var it := get_item(id)
	if it.is_empty():
		return -1
	var p := float(base_price(id, tier, opts))
	if p < 0.0:
		return -1
	p *= 1.0 - discount_pct(stop_id, id, sd)
	if not chef.is_empty() and String(chef.get("item_id", "")) == id and int(chef.get("tier", -1)) == tier:
		p *= 1.0 - float(chef_config(stop_id, sd).get("discount_pct", CHEF_CHOICE_DISCOUNT))
	return maxi(0, round_price(p))


## Wiley Chef's Choice: 1 Rare+ (Junior..Grad) weapon from the purchasable weapon pool.
static func roll_chef_choice(rng: RandomNumberGenerator, stop_id = "wiley") -> Dictionary:
	ensure_loaded()
	var pool: Array = []
	for id in _items_order:
		var it: Dictionary = _items[id]
		if String(it.get("category", "")) == "weapon" and bool(it.get("tierable", false)) and not bool(it.get("starter", false)):
			pool.append(id)
	if pool.is_empty():
		return {}
	var item_id := String(pool[rng.randi_range(0, pool.size() - 1)])
	var r := rng.randf()
	var tier := 2
	if r < 0.05:
		tier = 4
	elif r < 0.30:
		tier = 3
	tier = maxi(tier, int(chef_config(stop_id).get("min_tier", 2)))
	return {"item_id": item_id, "weapon_id": String(_items[item_id].get("weapon_id", item_id)), "tier": tier,
		"stop_id": String(stop_id)}


static func reason_text(reason: String) -> String:
	return String(REASON_TEXT.get(reason, reason))
