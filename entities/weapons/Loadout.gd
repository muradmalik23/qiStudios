extends RefCounted
## Per-player loadout state (WEAPONS_CONTRACT.md §2). Host authoritative; the owner client keeps a predicted mirror.
## const Loadout := preload("res://entities/weapons/Loadout.gd")
## entries: slot(StringName) -> {id:StringName, tier:int, mods:Array[StringName], mag:float, reserve:float,
##                               energy:float, charges:float, cooldown:float, state:Dictionary}
##  - mag/reserve: rounds (gadgets: mag = carried count, reserve 0).
##  - energy: battery (params.battery, e.g. Tesla), else 0.
##  - charges: params.charges (e.g. Sonic Cannon), else 0.
##  - cooldown: seconds remaining (Pete-Bot redeploy, boomerang...), behaviors tick it.
##  - state: free per-behavior scratch (plain types only; it is sent by to_net()).

const WeaponDB := preload("res://data/weapons/weapon_db.gd")
const SELF_PATH := "res://entities/weapons/Loadout.gd"

const SLOTS: Array[StringName] = [&"primary", &"secondary", &"heavy", &"melee", &"gadget1", &"gadget2"]
const DUPLICATE_TIER_CAP := 2
const COOLDOWN_CAP := 120.0   # max seconds of entry.cooldown accepted from the net for weapons without params.cooldown
const STARTER := {
	&"primary": &"zucrow_carbine",
	&"secondary": &"slide_rule_sidearm",
	&"melee": &"boilermaker_sledge",
	&"gadget1": &"textbook_grenade",
	&"gadget2": &"bluelight_emp",
}
## If a lobby loadout sets gadget1 but not gadget2, gadget2 = first of these that differs from gadget1.
const GADGET2_DEFAULT_ORDER: Array[StringName] = [&"bluelight_emp", &"textbook_grenade"]

signal changed(slot: StringName)

var entries: Dictionary = {}
var _stats_cache: Dictionary = {}
## Effective-mag hook (lead ruling on B's mag_size perk report). stats() stays the BASE (def x tier x mods); the rig adds
## the perk on top in _stats(). Clamp/fill/refill/sync use effective_max_mag() = maxi(1, roundi(base_mag * mult)) for
## non-gadget slots with mag > 0 (same formula as WeaponRig._stats). mult = mag_mult_source.call() if valid, else
## perk_mag_mult. Rig: `loadout.mag_mult_source = perk_mult.bind(&"mag_size")` BEFORE from_net(), and call
## refresh_mag_mult() when perks change.
var mag_mult_source: Callable = Callable()
var perk_mag_mult: float = 1.0
var _last_mag_mult: float = 1.0


# ---------------------------------------------------------------- construction
static func starter() -> RefCounted:
	var lo = load(SELF_PATH).new()
	for slot in STARTER:
		lo.give(slot, STARTER[slot], 0)
	return lo


## Build from a lobby/Net loadout dict {slot: {id, tier, mods}} (also accepts full to_net() data).
## Missing primary/secondary/melee -> starter; gadget1 missing -> textbook; gadget2 missing -> GADGET2_DEFAULT_ORDER; heavy stays empty unless given.
static func from_dict(d: Dictionary) -> RefCounted:
	var lo = load(SELF_PATH).new()
	lo.from_net(d)
	for slot in [&"primary", &"secondary", &"melee", &"gadget1"]:
		if not lo.has_slot(slot):
			lo.give(slot, STARTER[slot], 0)
	if not lo.has_slot(&"gadget2"):
		var g1: StringName = lo.get_entry(&"gadget1").get("id", &"")
		for gid in GADGET2_DEFAULT_ORDER:
			if gid != g1:
				lo.give(&"gadget2", gid, 0)
				break
	return lo


## HOST-SIDE lobby sanitizer (adversarial review P0-3). Use it for any loadout a CLIENT chose (Net._host_set_loadout ->
## WeaponRig) in place of from_dict(). It keeps ONLY ids: each slot's id must be on the data/weapons/starters.json
## allowlist for that slot. gadget2 may be any starter gadget other than gadget1. heavy is never client-chosen.
## Tier is forced to 0 and mods to []. Client mag/reserve/energy/charges/cooldown/state are ignored.
## Every entry is filled from defs via _fill_entry (from_dict -> from_net). Returns a Loadout.
static func sanitize_lobby(d) -> RefCounted:
	return from_dict(sanitize_lobby_dict(d))


## Same allowlist, but returns the clean {slot: {id, tier:0, mods:[]}} dict (e.g. to store in Net.players[..].loadout).
static func sanitize_lobby_dict(d) -> Dictionary:
	var out := {}
	if not (d is Dictionary):
		return out
	var allow := _starter_allowlist()
	for k in d:
		var s := StringName(str(k))
		var v: Variant = d[k]
		if not allow.has(s):
			continue
		var raw: Variant = v.get("id", "") if v is Dictionary else v
		if not (raw is String or raw is StringName):
			continue
		var sid := StringName(str(raw))
		if not (allow[s] as Array).has(sid) or not WeaponDB.has(sid) or not WeaponDB.fits_slot(sid, s):
			continue
		out[String(s)] = {"id": String(sid), "tier": 0, "mods": []}
	if out.has("gadget1") and out.has("gadget2") and out["gadget1"]["id"] == out["gadget2"]["id"]:
		out.erase("gadget2")
	return out


## slot -> Array[StringName] of lobby-pickable ids (starters.json; gadget2 shares the gadget1 list).
static func _starter_allowlist() -> Dictionary:
	var sj: Dictionary = WeaponDB.starters()
	var allow := {}
	for slot in [&"primary", &"secondary", &"melee", &"gadget1"]:
		var ids: Array = []
		var lst: Variant = sj.get(String(slot), [])
		if lst is Array:
			for o in lst:
				if o is Dictionary and o.has("id"):
					ids.append(StringName(str(o["id"])))
		if ids.is_empty() and STARTER.has(slot):
			ids.append(STARTER[slot])
		allow[slot] = ids
	allow[&"gadget2"] = (allow[&"gadget1"] as Array).duplicate()
	for gid in GADGET2_DEFAULT_ORDER:
		if not (allow[&"gadget2"] as Array).has(gid):
			(allow[&"gadget2"] as Array).append(gid)
	return allow


# ---------------------------------------------------------------- queries
func has_slot(slot) -> bool:
	return entries.has(StringName(str(slot)))


func get_entry(slot) -> Dictionary:
	return entries.get(StringName(str(slot)), {})


func slot_for_id(id) -> StringName:
	var sid := StringName(str(id))
	for slot in SLOTS:
		if entries.has(slot) and entries[slot]["id"] == sid:
			return slot
	return &""


## Cached WeaponDB.compute_stats for the slot ({} if empty).
func stats(slot) -> Dictionary:
	var s := StringName(str(slot))
	if not entries.has(s):
		return {}
	if not _stats_cache.has(s):
		var e: Dictionary = entries[s]
		var stt: Variant = e.get("state", {})
		var rolls: Variant = (stt as Dictionary).get("mod_rolls", {}) if stt is Dictionary else {}
		_stats_cache[s] = WeaponDB.compute_stats(e["id"], int(e["tier"]), e["mods"], rolls if rolls is Dictionary else {})
	return _stats_cache[s]


## Current mag_size multiplier (source callable > perk_mag_mult). Junk/NaN -> 1.0, clamped to [0.1, 10].
func mag_mult() -> float:
	var v: Variant = perk_mag_mult
	if mag_mult_source.is_valid():
		v = mag_mult_source.call()
	if not (v is float or v is int):
		return 1.0
	var f := float(v)
	if is_nan(f) or is_inf(f) or f <= 0.0:
		return 1.0
	return clampf(f, 0.1, 10.0)


## Effective max mag for the slot (base stats mag x mag_mult for guns; gadgets/0-mag weapons unchanged).
func effective_max_mag(slot) -> float:
	var s := StringName(str(slot))
	return _eff_mag(s, stats(s), mag_mult())


func _eff_mag(s: StringName, st: Dictionary, m: float) -> float:
	var base := int(st.get("mag", 0))
	if base <= 0 or s == &"gadget1" or s == &"gadget2" or m == 1.0:
		return float(base)
	return float(maxi(1, roundi(base * m)))


## Call after the mag_size perk changes (cheap enough to call every tick): if the multiplier grew, guns whose mag was
## full at the old multiplier are topped to the new max; mags are always clamped to the current effective max (so a
## decrease is never missed, even on a fresh Loadout). Emits changed only for slots whose mag actually changed.
func refresh_mag_mult() -> void:
	var nm := mag_mult()
	var om := _last_mag_mult
	_last_mag_mult = nm
	var grew := nm > om and not is_equal_approx(nm, om)
	for slot in SLOTS:
		if not entries.has(slot):
			continue
		var e: Dictionary = entries[slot]
		var st := stats(slot)
		var before := float(e["mag"])
		var cap := _eff_mag(slot, st, nm)
		var m := before
		if grew and before >= _eff_mag(slot, st, om):
			m = cap
		m = minf(m, cap)
		if m != before:
			e["mag"] = m
			changed.emit(slot)


func invalidate(slot = null) -> void:
	if slot == null:
		_stats_cache.clear()
	else:
		_stats_cache.erase(StringName(str(slot)))


# ---------------------------------------------------------------- mutation
## Put weapon `id` in `slot` at `tier`. If the player already holds `id` (in any slot), that weapon is upgraded instead:
## new tier = max(min(cur+1, Junior), tier) and it is refilled. Returns true if anything changed.
func give(slot, id, tier: int = 0) -> bool:
	var s := StringName(str(slot))
	var sid := StringName(str(id))
	if not SLOTS.has(s) or not WeaponDB.has(sid) or not WeaponDB.fits_slot(sid, s):
		return false
	tier = clampi(tier, 0, WeaponDB.MAX_TIER)
	var held := slot_for_id(sid)
	if held != &"":
		var e: Dictionary = entries[held]
		var cur := int(e["tier"])
		var nt := maxi(mini(cur + 1, DUPLICATE_TIER_CAP), tier)
		nt = maxi(nt, cur)
		e["tier"] = nt
		invalidate(held)
		_fill_entry(held, true)   # a duplicate pickup always refills that weapon, even at the Junior cap
		changed.emit(held)
		return true
	entries[s] = {"id": sid, "tier": tier, "mods": [], "mag": 0.0, "reserve": 0.0, "energy": 0.0, "charges": 0.0, "cooldown": 0.0, "state": {}}
	invalidate(s)
	_fill_entry(s, true)
	changed.emit(s)
	return true


func remove(slot) -> void:
	var s := StringName(str(slot))
	if entries.erase(s):
		invalidate(s)
		changed.emit(s)


## Adds a mod after checking tier slot count, duplicate category, duplicates and fit. Returns true on success.
func apply_mod(slot, mod_id) -> bool:
	var s := StringName(str(slot))
	if not entries.has(s):
		return false
	var e: Dictionary = entries[s]
	var mid := StringName(str(mod_id))
	var trial: Array = (e["mods"] as Array).duplicate()
	trial.append(mid)
	if WeaponDB.validate_mods(e["id"], int(e["tier"]), trial) != "":
		return false
	e["mods"] = trial
	invalidate(s)
	_clamp_entry(s)
	changed.emit(s)
	return true


func remove_mod(slot, mod_id) -> bool:
	var s := StringName(str(slot))
	if not entries.has(s):
		return false
	var mods: Array = entries[s]["mods"]
	var mid := StringName(str(mod_id))
	if not mods.has(mid):
		return false
	mods.erase(mid)
	invalidate(s)
	_clamp_entry(s)
	changed.emit(s)
	return true


## Bench upgrade: tier+1 up to Grad (pricing/validation is the shop's job). Returns false at max tier / empty slot.
func upgrade(slot) -> bool:
	var s := StringName(str(slot))
	if not entries.has(s):
		return false
	var e: Dictionary = entries[s]
	if int(e["tier"]) >= WeaponDB.MAX_TIER:
		return false
	e["tier"] = int(e["tier"]) + 1
	invalidate(s)
	_fill_entry(s, false)
	changed.emit(s)
	return true


## Ammo crate / rest stop refill. Adds fraction*max to reserve (gadgets: to carried count); fraction>=1 also fills mag,
## battery and charges. Infinite-reserve weapons get a full mag.
func refill(fraction: float = 1.0) -> void:
	fraction = clampf(fraction, 0.0, 1.0)
	for slot in SLOTS:
		if not entries.has(slot):
			continue
		var e: Dictionary = entries[slot]
		var st := stats(slot)
		var max_mag := _eff_mag(slot, st, mag_mult())
		var max_res := float(st.get("reserve", 0))
		var p: Dictionary = st.get("params", {})
		if bool(st.get("infinite_reserve", false)):
			e["mag"] = max_mag
		elif max_res > 0.0:
			e["reserve"] = minf(max_res, float(e["reserve"]) + ceilf(max_res * fraction))
			if fraction >= 1.0:
				e["mag"] = max_mag
		elif max_mag > 0.0:
			e["mag"] = minf(max_mag, float(e["mag"]) + ceilf(max_mag * fraction))
		if fraction >= 1.0:
			e["energy"] = float(p.get("battery", 0.0))
			e["charges"] = float(p.get("charges", 0.0))
		changed.emit(slot)


# ---------------------------------------------------------------- net
## Plain types only (String ids, int tier, Array[String] mods, floats, state dict).
func to_net() -> Dictionary:
	var out := {}
	for slot in SLOTS:
		if not entries.has(slot):
			continue
		var e: Dictionary = entries[slot]
		var mods: Array = []
		for m in e["mods"]:
			mods.append(String(m))
		out[String(slot)] = {
			"id": String(e["id"]), "tier": int(e["tier"]), "mods": mods,
			"mag": float(e["mag"]), "reserve": float(e["reserve"]), "energy": float(e["energy"]),
			"charges": float(e["charges"]), "cooldown": float(e["cooldown"]), "state": (e["state"] as Dictionary).duplicate(true),
		}
	return out


## Replace all entries from to_net() data or a lobby dict {slot:{id,tier,mods}} (missing ammo fields -> full).
## Invalid ids/slots and invalid mod lists are dropped.
func from_net(d: Dictionary) -> void:
	entries.clear()
	_last_mag_mult = mag_mult()   # entries below are filled/clamped at the current multiplier
	_stats_cache.clear()
	for k in d:
		var s := StringName(str(k))
		var v: Variant = d[k]
		if not SLOTS.has(s) or not (v is Dictionary):
			continue
		var sid := StringName(str(v.get("id", "")))
		if not WeaponDB.has(sid) or not WeaponDB.fits_slot(sid, s):
			continue
		var tier := clampi(int(_safe_num(v.get("tier", 0))), 0, WeaponDB.MAX_TIER)
		var mods: Array = []
		var raw_mods: Variant = v.get("mods", [])
		if raw_mods is Array:
			for m in raw_mods:
				mods.append(StringName(str(m)))
		if WeaponDB.validate_mods(sid, tier, mods) != "":
			mods = []
		var st: Variant = v.get("state", {})
		entries[s] = {"id": sid, "tier": tier, "mods": mods, "mag": 0.0, "reserve": 0.0, "energy": 0.0, "charges": 0.0,
			"cooldown": _safe_num(v.get("cooldown", 0.0)), "state": (st as Dictionary).duplicate(true) if st is Dictionary else {}}
		_fill_entry(s, true)
		for f in ["mag", "reserve", "energy", "charges"]:
			if v.has(f):
				entries[s][f] = _safe_num(v[f])
		_clamp_entry(s)   # P0-3: never trust incoming counts above the def/tier/mod maxima
	changed.emit(&"")


## Non-numeric / NaN / inf -> 0; negatives -> 0.
static func _safe_num(x) -> float:
	if not (x is float or x is int):
		return 0.0
	var f := float(x)
	if is_nan(f) or is_inf(f):
		return 0.0
	return maxf(f, 0.0)


## Compact {slot: {id, tier, mods}} for Player.loadout / Net.players[...].loadout.
func to_summary() -> Dictionary:
	var out := {}
	for slot in SLOTS:
		if entries.has(slot):
			var e: Dictionary = entries[slot]
			var mods: Array = []
			for m in e["mods"]:
				mods.append(String(m))
			out[String(slot)] = {"id": String(e["id"]), "tier": int(e["tier"]), "mods": mods}
	return out


# ---------------------------------------------------------------- internals
## full=true: set mag/reserve/energy/charges to max. full=false: only clamp to new max and top up mag-type maxima increases.
func _fill_entry(slot: StringName, full: bool) -> void:
	var e: Dictionary = entries[slot]
	var st := stats(slot)
	var p: Dictionary = st.get("params", {})
	if full:
		e["mag"] = _eff_mag(slot, st, mag_mult())
		e["reserve"] = float(st.get("reserve", 0))
		e["energy"] = float(p.get("battery", 0.0))
		e["charges"] = float(p.get("charges", 0.0))
	else:
		_clamp_entry(slot)


func _clamp_entry(slot: StringName) -> void:
	var e: Dictionary = entries[slot]
	var st := stats(slot)
	var p: Dictionary = st.get("params", {})
	e["mag"] = minf(float(e["mag"]), _eff_mag(slot, st, mag_mult()))
	e["reserve"] = minf(float(e["reserve"]), float(st.get("reserve", 0)))
	e["energy"] = minf(float(e["energy"]), float(p.get("battery", 0.0)))
	e["charges"] = minf(float(e["charges"]), float(p.get("charges", 0.0)))
	e["mag"] = maxf(e["mag"], 0.0)
	e["reserve"] = maxf(e["reserve"], 0.0)
	e["energy"] = maxf(e["energy"], 0.0)
	e["charges"] = maxf(e["charges"], 0.0)
	# Cooldown: never negative, never longer than the weapon's own cooldown param (or COOLDOWN_CAP if it has none).
	var cd_max := float(p.get("cooldown", COOLDOWN_CAP))
	e["cooldown"] = clampf(float(e.get("cooldown", 0.0)), 0.0, cd_max if cd_max > 0.0 else COOLDOWN_CAP)
