extends RefCounted
## BOILER DOWN weapon database (WEAPONS_CONTRACT.md §2). Static, cached JSON load.
## Usage: const WeaponDB := preload("res://data/weapons/weapon_db.gd"); WeaponDB.compute_stats(&"zucrow_carbine", 2, [&"extended_mag"])
## Data lives in res://data/weapons/defs/<id>.json and res://data/weapons/mods.json (plain FileAccess reads, so it works
## headless and in exported builds AS LONG AS the export preset's non-resource filter includes "*.json"
## (see docs/pve/requests/weapons_to_foundation_export_json.md). Ids are a const list, so no DirAccess listing is needed.
## Number conventions: top-level mag/reserve/pellets/price are int; everything in params is float (JSON) -> cast with int().

const DEFS_DIR := "res://data/weapons/defs/"
const MODS_PATH := "res://data/weapons/mods.json"
const STARTERS_PATH := "res://data/weapons/starters.json"

## GDD order. Keep in sync with defs/*.json (tests assert this).
const IDS: Array[StringName] = [
	&"zucrow_carbine", &"coil_nailer_2k1", &"cryo_scatter_12", &"tesla_arc_rifle",
	&"slide_rule_sidearm", &"grade_curve_revolver", &"train_whistle_cannon", &"lorentz_railgun",
	&"tailgate_grill", &"drum_mortar", &"boilermaker_sledge", &"unfinished_p_boomerang",
	&"pete_bot_drone", &"textbook_grenade", &"bluelight_emp", &"detour_wall",
]

const SLOTS: Array[StringName] = [&"primary", &"secondary", &"heavy", &"melee", &"gadget1", &"gadget2"]

## Rarity (GDD §1 "Rarity"). Index = tier.
const TIER_NAMES: Array[String] = ["Freshman", "Sophomore", "Junior", "Senior", "Grad Student"]
const TIER_RARITY: Array[String] = ["Common", "Uncommon", "Rare", "Epic", "Legendary"]
const TIER_COLOR_HEX: Array[String] = ["#F2F2F2", "#3CCB5A", "#3D8BFF", "#A35CFF", "#FFC72C"]
const TIER_DMG_MULT: Array[float] = [1.0, 1.1, 1.22, 1.36, 1.5]
const TIER_MAG_MULT: Array[float] = [1.0, 1.1, 1.2, 1.3, 1.4]
const MOD_ROLL_SPREAD := 0.2   # default +-20% mod magnitude across roll 0..1 (mods.json roll_spread overrides per mod)
const TIER_MOD_SLOTS: Array[int] = [1, 1, 2, 2, 3]
const MAX_TIER := 4
const SENIOR_TIER := 3
const GRAD_TIER := 4

const REQUIRED_KEYS: Array[String] = [
	"id", "name", "nickname", "slot", "kind", "fire_mode", "damage_type",
	"damage", "pellets", "rpm", "mag", "reserve", "infinite_reserve", "reload_sec", "ammo_per_shot", "range_m",
	"spread_deg", "ads_spread_mult", "crit_mult", "shield_mult", "frozen_mult", "muzzle_speed", "charge_sec",
	"recoil", "price", "starter", "flavor", "feel", "color", "color2", "sfx", "params", "perks",
]
const INT_KEYS: Array[String] = ["pellets", "mag", "reserve", "price"]
const NAME_KEYS: Array[String] = ["id", "slot", "kind", "fire_mode", "damage_type"]
## params scaled by the rarity DAMAGE multiplier (substring match), and by the MAG/CHARGES multiplier (exact keys).
const DMG_PARAM_TOKENS: Array[String] = ["damage", "dps"]
const MAG_PARAM_KEYS: Array[String] = ["charges", "battery", "fuel"]
## Discrete counts among MAG_PARAM_KEYS: returned as int by compute_stats (see rounding rule there).
const COUNT_PARAM_KEYS: Array[String] = ["charges"]
## Of those, which a mag-category mod (Extended Mag) also scales.
const MAG_MOD_PARAM_KEYS: Array[String] = ["charges", "battery", "fuel"]
const RELOAD_PARAM_KEYS: Array[String] = ["reload_per_round", "single_load_sec", "charge_regen_sec"]

static var _defs: Dictionary = {}      # StringName -> Dictionary
static var _mods: Dictionary = {}      # StringName -> Dictionary
static var _starters: Dictionary = {}
static var _loaded := false
static var _errors: PackedStringArray = PackedStringArray()


# ---------------------------------------------------------------- loading
static func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		_errors.append("missing " + path)
		push_error("[WeaponDB] missing data file: %s (export filter must include *.json)" % path)
		return null
	var txt := FileAccess.get_file_as_string(path)
	var j := JSON.new()
	var err := j.parse(txt)
	if err != OK:
		_errors.append("%s: line %d %s" % [path, j.get_error_line(), j.get_error_message()])
		push_error("[WeaponDB] JSON parse error in %s line %d: %s" % [path, j.get_error_line(), j.get_error_message()])
		return null
	return j.data


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	_defs.clear()
	_mods.clear()
	for id in IDS:
		var raw: Variant = _read_json(DEFS_DIR + String(id) + ".json")
		if raw is Dictionary:
			_defs[id] = _normalize_def(raw, id)
	var m: Variant = _read_json(MODS_PATH)
	if m is Dictionary and m.get("mods") is Dictionary:
		for k in m["mods"]:
			var md: Dictionary = (m["mods"][k] as Dictionary).duplicate(true)
			md["id"] = StringName(str(md.get("id", k)))
			md["category"] = StringName(str(md.get("category", "")))
			md["price"] = int(md.get("price", 0))
			if not (md.get("stats") is Dictionary):
				md["stats"] = {}
			if not (md.get("effects") is Dictionary):
				md["effects"] = {}
			if not (md.get("slots") is Array):
				md["slots"] = []
			_mods[md["id"]] = md
	var s: Variant = _read_json(STARTERS_PATH)
	if s is Dictionary:
		_starters = s


static func _normalize_def(raw: Dictionary, id: StringName) -> Dictionary:
	var d: Dictionary = raw.duplicate(true)
	for k in REQUIRED_KEYS:
		if not d.has(k):
			_errors.append("%s missing key %s" % [id, k])
			push_warning("[WeaponDB] %s missing key '%s'" % [id, k])
			match k:
				"recoil": d[k] = {"kick": 0.0, "pitch": 0.0, "yaw": 0.0, "trauma": 0.0}
				"sfx", "params", "perks": d[k] = {}
				"starter", "infinite_reserve": d[k] = false
				"id", "name", "nickname", "slot", "kind", "fire_mode", "damage_type", "flavor", "feel", "color", "color2": d[k] = ""
				_: d[k] = 0
	for k in INT_KEYS:
		d[k] = int(d.get(k, 0))
	for k in NAME_KEYS:
		d[k] = StringName(str(d.get(k, "")))
	if d["id"] != id:
		_errors.append("%s: id field is %s" % [id, d["id"]])
		d["id"] = id
	d["starter"] = bool(d.get("starter", false))
	d["infinite_reserve"] = bool(d.get("infinite_reserve", false))
	for k in ["damage", "rpm", "reload_sec", "ammo_per_shot", "range_m", "spread_deg", "ads_spread_mult", "crit_mult", "shield_mult", "frozen_mult", "muzzle_speed", "charge_sec"]:
		d[k] = float(d.get(k, 0.0))
	return d


## Force a reload from disk (tests / hot reload).
static func reload() -> void:
	_loaded = false
	_errors = PackedStringArray()
	_ensure_loaded()


static func load_errors() -> PackedStringArray:
	_ensure_loaded()
	return _errors


# ---------------------------------------------------------------- queries
static func has(id) -> bool:
	_ensure_loaded()
	return _defs.has(StringName(str(id)))


static func get_def(id) -> Dictionary:
	_ensure_loaded()
	var sid := StringName(str(id))
	if not _defs.has(sid):
		return {}
	return (_defs[sid] as Dictionary).duplicate(true)


static func all_ids() -> Array[StringName]:
	_ensure_loaded()
	var out: Array[StringName] = []
	for id in IDS:
		if _defs.has(id):
			out.append(id)
	return out


## slot: primary|secondary|heavy|melee|gadget|gadget1|gadget2
static func ids_for_slot(slot) -> Array[StringName]:
	_ensure_loaded()
	var s := def_slot_for(StringName(str(slot)))
	var out: Array[StringName] = []
	for id in IDS:
		if _defs.has(id) and _defs[id]["slot"] == s:
			out.append(id)
	return out


## Loadout slot -> def slot (gadget1/gadget2 -> gadget).
static func def_slot_for(loadout_slot: StringName) -> StringName:
	if loadout_slot == &"gadget1" or loadout_slot == &"gadget2":
		return &"gadget"
	return loadout_slot


## True if weapon `id` may sit in loadout slot `slot`.
static func fits_slot(id, slot) -> bool:
	var d := get_def(id)
	if d.is_empty():
		return false
	return d["slot"] == def_slot_for(StringName(str(slot)))


static func tier_name(tier: int) -> String:
	return TIER_NAMES[clampi(tier, 0, MAX_TIER)]


static func tier_color(tier: int) -> Color:
	return Color.html(TIER_COLOR_HEX[clampi(tier, 0, MAX_TIER)])


static func tier_mod_slots(tier: int) -> int:
	return TIER_MOD_SLOTS[clampi(tier, 0, MAX_TIER)]


# ---------------------------------------------------------------- mods
static func mod_ids() -> Array[StringName]:
	_ensure_loaded()
	var out: Array[StringName] = []
	for k in _mods:
		out.append(k)
	return out


static func get_mod(mod_id) -> Dictionary:
	_ensure_loaded()
	var sid := StringName(str(mod_id))
	if not _mods.has(sid):
		return {}
	return (_mods[sid] as Dictionary).duplicate(true)


static func _uses_mag(d: Dictionary) -> bool:
	if int(d.get("mag", 0)) > 0:
		return true
	var p: Dictionary = d.get("params", {})
	return float(p.get("battery", 0.0)) > 0.0 or float(p.get("fuel", 0.0)) > 0.0 or float(p.get("charges", 0.0)) > 0.0


## Can this mod go on this weapon at all (ignores slot count / category conflicts)?
static func mod_fits(weapon_id, mod_id) -> bool:
	var d := get_def(weapon_id)
	var m := get_mod(mod_id)
	if d.is_empty() or m.is_empty():
		return false
	var slots: Array = m.get("slots", [])
	if not slots.has(String(d["slot"])):
		return false
	if str(m.get("requires", "")) == "mag" and not _uses_mag(d):
		return false
	return true


## Validate a whole mod list for (weapon, tier). Returns "" if OK, else a reason.
static func validate_mods(weapon_id, tier: int, mods: Array) -> String:
	if mods.size() > tier_mod_slots(tier):
		return "too_many_mods"
	var cats := {}
	var seen := {}
	for mid in mods:
		var m := get_mod(mid)
		if m.is_empty():
			return "unknown_mod"
		if seen.has(m["id"]):
			return "duplicate_mod"
		seen[m["id"]] = true
		if cats.has(m["category"]):
			return "duplicate_category"
		cats[m["category"]] = true
		if not mod_fits(weapon_id, mid):
			return "mod_does_not_fit"
	return ""


# ---------------------------------------------------------------- starters (lobby picker)
## {primary:[{id,name,blurb}], secondary:[...], melee:[...], gadget1:[...], gadget2_default:{...}}
static func starters() -> Dictionary:
	_ensure_loaded()
	return _starters.duplicate(true)


# ---------------------------------------------------------------- stats
static func _apply_overrides(d: Dictionary, overrides: Dictionary) -> void:
	var p: Dictionary = d["params"]
	for k in overrides:
		if p.has(k):
			p[k] = overrides[k]
		elif d.has(k) and k != "params" and k != "perks":
			d[k] = overrides[k]
		else:
			p[k] = overrides[k]


static func _is_dmg_param(key: String) -> bool:
	for t in DMG_PARAM_TOKENS:
		if key.find(t) != -1:
			return true
	return false


static func _scale_dmg_params(p: Dictionary, mult: float) -> void:
	for k in p.keys():
		var v: Variant = p[k]
		if (typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT) and _is_dmg_param(str(k)):
			p[k] = float(v) * mult


## Returns the def plus scaled fields (contract §2). Unknown id -> {}.
## Added keys: tier, tier_name, tier_color (Color), tier_color_hex, mod_slots, active_perks (Array[StringName]),
## mods (Array[StringName], only valid ones), mod_effects (Dictionary, see mods.json effects), crit_chance,
## fire_interval (= 60/rpm, 0 if rpm 0), dmg_mult (total rarity*mod damage multiplier), mag_mult, mod_rolls (applied rolls).
## mod_rolls (optional): {mod_id(String|StringName): roll 0..1} (Loadout entry.state.mod_rolls, set by WeaponRig.apply_mod/
## set_mod_roll). ROLL RULE: each mod's magnitude (stats + effects) is scaled by roll_factor = 1 + spread*(2*roll - 1),
## where spread = mod.roll_spread (mods.json, optional) or MOD_ROLL_SPREAD (0.2), so roll 0 = 80%, 0.5 = exactly the
## mods.json value, 1 = 120%. Magnitude = the deviation from neutral: x_mult -> 1 + (x - 1)*f; additive keys -> x*f.
## No roll / junk roll (non-number, NaN) -> the fixed mods.json value. Rolls are clamped to [0, 1].
static func compute_stats(id, tier: int = 0, mods: Array = [], mod_rolls: Dictionary = {}) -> Dictionary:
	var d := get_def(id)
	if d.is_empty():
		return {}
	tier = clampi(tier, 0, MAX_TIER)
	var p: Dictionary = d["params"]
	var perks: Dictionary = d.get("perks", {})
	var active: Array[StringName] = []
	if tier >= SENIOR_TIER and perks.get("senior") is Dictionary:
		var sp: Dictionary = perks["senior"]
		active.append(StringName(str(sp.get("id", ""))))
		if sp.get("overrides") is Dictionary:
			_apply_overrides(d, sp["overrides"])
	if tier >= GRAD_TIER and perks.get("grad") is Dictionary:
		var gp: Dictionary = perks["grad"]
		active.append(StringName(str(gp.get("id", ""))))
		if gp.get("overrides") is Dictionary:
			_apply_overrides(d, gp["overrides"])

	# --- mods (unknown, misfit and duplicate-category entries are skipped; Loadout validates before adding)
	var dmg_m := 1.0
	var spread_m := 1.0
	var range_m := 1.0
	var mag_m := 1.0
	var reload_m := 1.0
	var crit_add := 0.0
	var effects := {}
	var applied: Array[StringName] = []
	var applied_rolls := {}
	var cats := {}
	for mid in mods:
		var m := get_mod(mid)
		if m.is_empty() or cats.has(m["category"]) or applied.has(m["id"]) or not mod_fits(id, mid):
			continue
		if applied.size() >= tier_mod_slots(tier):
			break
		cats[m["category"]] = true
		applied.append(m["id"])
		var roll := mod_roll_of(m["id"], mod_rolls)
		var rf := mod_roll_factor(m, roll)
		if roll >= 0.0:
			applied_rolls[String(m["id"])] = roll
		var st: Dictionary = m["stats"]
		dmg_m *= _rolled_mult(st.get("damage_mult", 1.0), rf)
		spread_m *= _rolled_mult(st.get("spread_mult", 1.0), rf)
		range_m *= _rolled_mult(st.get("range_mult", 1.0), rf)
		mag_m *= _rolled_mult(st.get("mag_mult", 1.0), rf)
		reload_m *= _rolled_mult(st.get("reload_mult", 1.0), rf)
		crit_add += float(st.get("crit_chance_add", 0.0)) * rf
		var ef: Dictionary = m["effects"]
		for k in ef:
			var ks := str(k)
			if ks.ends_with("_mult"):
				effects[k] = float(effects.get(k, 1.0)) * _rolled_mult(ef[k], rf)
			else:
				effects[k] = float(effects.get(k, 0.0)) + float(ef[k]) * rf

	# --- damage (lead ruling: rarity scales BASE weapon stats only; perk params stay exact GDD numbers)
	var dm: float = TIER_DMG_MULT[tier] * dmg_m
	d["damage"] = float(d["damage"]) * dm
	_scale_dmg_params(p, dm)

	# --- mag / charges
	# ROUNDING RULE (documented, lead ruling): every scaled count is rounded half away from zero
	# (roundi) AFTER all multipliers, with a floor of 1 when the base value is > 0. Discrete counts
	# (mag, reserve, COUNT_PARAM_KEYS: charges, carry) are stored as int; pools (battery, fuel, hp)
	# are rounded the same way but kept as float. E.g. sonic 3 charges x1.4 = 4.2 -> 4.
	# Lead ruling 2: gadgets/deployables (slot "gadget") are NOT mag-scaled at all. Their mag (= carry),
	# carry, hp, life_sec and cooldown come out as exact GDD numbers; only perk overrides change them
	# (e.g. Pete-Bot 300 -> 450 HP at Senior, wall 1200 HP at every tier).
	var mm: float = TIER_MAG_MULT[tier] if d["slot"] != &"gadget" else 1.0
	var base_mag := int(d["mag"])
	if base_mag > 0 and d["slot"] != &"gadget":
		d["mag"] = maxi(1, roundi(base_mag * mm * mag_m))
	d["reserve"] = roundi(int(d["reserve"]) * mm)
	for k in MAG_PARAM_KEYS:
		if p.has(k) and (typeof(p[k]) == TYPE_FLOAT or typeof(p[k]) == TYPE_INT):
			var f: float = float(p[k]) * mm
			if MAG_MOD_PARAM_KEYS.has(k):
				f *= mag_m
			var r: int = maxi(1, roundi(f)) if float(p[k]) > 0.0 else 0
			p[k] = r if COUNT_PARAM_KEYS.has(k) else float(r)

	# --- reload, spread, range
	d["reload_sec"] = float(d["reload_sec"]) * reload_m
	for k in RELOAD_PARAM_KEYS:
		if p.has(k) and (typeof(p[k]) == TYPE_FLOAT or typeof(p[k]) == TYPE_INT):
			p[k] = float(p[k]) * reload_m
	d["spread_deg"] = float(d["spread_deg"]) * spread_m
	d["range_m"] = float(d["range_m"]) * range_m
	if p.has("range_m"):
		p["range_m"] = float(p["range_m"]) * range_m

	d["crit_chance"] = float(d.get("crit_chance", 0.0)) + crit_add
	var rpm := float(d["rpm"])
	d["fire_interval"] = 60.0 / rpm if rpm > 0.0 else 0.0
	d["tier"] = tier
	d["tier_name"] = TIER_NAMES[tier]
	d["tier_rarity"] = TIER_RARITY[tier]
	d["tier_color_hex"] = TIER_COLOR_HEX[tier]
	d["tier_color"] = Color.html(TIER_COLOR_HEX[tier])
	d["mod_slots"] = TIER_MOD_SLOTS[tier]
	d["active_perks"] = active
	d["mods"] = applied
	d["mod_effects"] = effects
	d["dmg_mult"] = dm
	d["mag_mult"] = mm * mag_m
	d["mod_rolls"] = applied_rolls
	return d


## Roll for mod_id in rolls (String or StringName key) clamped to [0,1]; -1.0 if absent or junk.
static func mod_roll_of(mod_id, rolls: Dictionary) -> float:
	if rolls.is_empty():
		return -1.0
	var v: Variant = rolls.get(String(mod_id), rolls.get(StringName(str(mod_id)), null))
	if not (v is float or v is int):
		return -1.0
	var f := float(v)
	if is_nan(f) or is_inf(f):
		return -1.0
	return clampf(f, 0.0, 1.0)


## Magnitude factor for a mod at roll (see ROLL RULE above compute_stats). roll < 0 -> 1.0 (fixed value).
static func mod_roll_factor(m: Dictionary, roll: float) -> float:
	if roll < 0.0:
		return 1.0
	var spread := clampf(float(m.get("roll_spread", MOD_ROLL_SPREAD)), 0.0, 1.0)
	return 1.0 + spread * (2.0 * roll - 1.0)


static func _rolled_mult(v, rf: float) -> float:
	return 1.0 + (float(v) - 1.0) * rf


## Expected per-hit damage for HUD/tests (no enemy multipliers). pellets>1 -> total for all pellets.
static func expected_damage(id, tier: int = 0, mods: Array = []) -> float:
	var s := compute_stats(id, tier, mods)
	if s.is_empty():
		return 0.0
	return float(s["damage"]) * maxf(1.0, float(s["pellets"]))
