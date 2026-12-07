extends RefCounted
## BOILER DOWN shop catalog (WEAPONS_CONTRACT.md §2). Static; read by Rest Stops shop / Circuit Workbench.
## const Catalog := preload("res://data/weapons/catalog.gd")
## Pricing (GDD §1 + §6):
##  - weapon_price = base * TIERS[tier].price_mult, snapped to 10 BB. Gadget base price is per PACK (textbook 400/3, EMP 500/2, detour 450/2, Pete-Bot 1500/1).
##  - Starters cost 0 at Freshman; tiered copies of starters use def.tiered_base_price (carbine 500, slide-rule 400, sledge 450) - A-data choice.
##  - upgrade_price (balance pass): bench-only Junior->Senior max(1000, 0.6*base), Senior->Grad max(2000, 1.2*base), snapped to 10; base = Freshman price (tiered_base_price for starters). Lower tiers come from duplicates (-1 = not bench-upgradable).
##  - ammo: full refill of all guns = 150 BB (GDD §6 "ammo refill outside the free one 150") split primary 50 / secondary 25 / heavy 75.

const WeaponDB := preload("res://data/weapons/weapon_db.gd")

const TIERS: Array[Dictionary] = [
	{"tier": 0, "name": "Freshman", "rarity": "Common", "color_hex": "#F2F2F2", "color": Color(0.949, 0.949, 0.949), "price_mult": 1.0, "drop_weight": 50.0},
	{"tier": 1, "name": "Sophomore", "rarity": "Uncommon", "color_hex": "#3CCB5A", "color": Color(0.235, 0.796, 0.353), "price_mult": 1.4, "drop_weight": 28.0},
	{"tier": 2, "name": "Junior", "rarity": "Rare", "color_hex": "#3D8BFF", "color": Color(0.239, 0.545, 1.0), "price_mult": 2.0, "drop_weight": 15.0},
	{"tier": 3, "name": "Senior", "rarity": "Epic", "color_hex": "#A35CFF", "color": Color(0.639, 0.361, 1.0), "price_mult": 2.6, "drop_weight": 6.0},
	{"tier": 4, "name": "Grad Student", "rarity": "Legendary", "color_hex": "#FFC72C", "color": Color(1.0, 0.78, 0.173), "price_mult": 3.4, "drop_weight": 1.0},
]
const BOSS_MIN_TIER := 3              # "bosses guarantee 1 Epic+"
const DUPLICATE_TIER_CAP := 2         # duplicates upgrade up to Junior
const UPGRADE_PRICES := {2: [1000, 0.6], 3: [2000, 1.2]}   # from_tier -> [floor BB, x base] (bench only)
const AMMO_FULL_PRICE := {&"primary": 50, &"secondary": 25, &"heavy": 75, &"melee": 0}
const FULL_AMMO_REFILL_PRICE := 150
const PRICE_SNAP := 10


static func _snap(x: float) -> int:
	return int(roundf(x / PRICE_SNAP)) * PRICE_SNAP


static func tier_info(tier: int) -> Dictionary:
	return (TIERS[clampi(tier, 0, TIERS.size() - 1)] as Dictionary).duplicate()


## Base (Freshman) price; for starters this is 0 at tier 0 and tiered_base_price above.
static func base_price(id, tier: int = 0) -> int:
	var d := WeaponDB.get_def(id)
	if d.is_empty():
		return -1
	var p := int(d.get("price", 0))
	if bool(d.get("starter", false)) and p <= 0:
		p = 0 if tier <= 0 else int(d.get("tiered_base_price", 0))
	return p


## -1 for unknown ids.
static func weapon_price(id, tier: int = 0) -> int:
	var bp := base_price(id, tier)
	if bp < 0:
		return -1
	return _snap(bp * float(tier_info(tier)["price_mult"]))


static func pack_size(id) -> int:
	var d := WeaponDB.get_def(id)
	return int(d.get("pack_size", 1)) if not d.is_empty() else 0


static func mod_ids() -> Array[StringName]:
	return WeaponDB.mod_ids()


static func get_mod(mod_id) -> Dictionary:
	return WeaponDB.get_mod(mod_id)


static func mod_price(mod_id) -> int:
	var m := WeaponDB.get_mod(mod_id)
	return int(m.get("price", -1)) if not m.is_empty() else -1


## Bench upgrade cost from `from_tier` to from_tier+1. -1 if not bench-upgradable (or unknown id).
static func upgrade_price(id, from_tier: int) -> int:
	if not WeaponDB.has(id):
		return -1
	if not UPGRADE_PRICES.has(from_tier):
		return -1
	var rule: Array = UPGRADE_PRICES[from_tier]
	var bp := maxi(base_price(id, 1), 0)
	return maxi(int(rule[0]), _snap(bp * float(rule[1])))


## Price to refill `fraction` (0..1) of this weapon's ammo. 0 for infinite-reserve/melee/cooldown gadgets.
static func ammo_price(id, fraction: float = 1.0) -> int:
	var d := WeaponDB.get_def(id)
	if d.is_empty():
		return -1
	fraction = clampf(fraction, 0.0, 1.0)
	if d["slot"] == &"gadget":
		return int(ceilf(gadget_refill_price(id) * fraction))
	if bool(d.get("infinite_reserve", false)):
		return 0
	return int(ceilf(float(AMMO_FULL_PRICE.get(d["slot"], 0)) * fraction))


## Refill a gadget to full carry = one pack. Pete-Bot is cooldown-based -> 0.
static func gadget_refill_price(id) -> int:
	var d := WeaponDB.get_def(id)
	if d.is_empty() or d["slot"] != &"gadget":
		return -1
	if float(d.get("ammo_per_shot", 1.0)) <= 0.0:
		return 0
	return int(d.get("price", 0))


## Shop listing. filter keys (all optional):
##  slot (primary|secondary|heavy|melee|gadget|gadget1|gadget2), ids:Array, tier:int (default 0), tiers:Array[int],
##  max_price:int, include_starters:bool (default: false at tier 0 since everyone already owns them, true above).
## Returns Array[Dictionary] {id, name, nickname, slot, kind, tier, tier_name, tier_color, tier_color_hex, price, pack_size, flavor, color, starter}
static func shop_entries(filter: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var tiers: Array = filter.get("tiers", [int(filter.get("tier", 0))])
	var ids: Array = WeaponDB.all_ids()
	if filter.get("ids") is Array:
		ids = []
		for i in filter["ids"]:
			if WeaponDB.has(i):
				ids.append(StringName(str(i)))
	var slot_filter: StringName = &""
	if filter.has("slot"):
		slot_filter = WeaponDB.def_slot_for(StringName(str(filter["slot"])))
	for t in tiers:
		var tier := clampi(int(t), 0, WeaponDB.MAX_TIER)
		var inc_starters := bool(filter.get("include_starters", tier > 0))
		for id in ids:
			var d := WeaponDB.get_def(id)
			if slot_filter != &"" and d["slot"] != slot_filter:
				continue
			var price := weapon_price(id, tier)
			# Free starter weapons (carbine/slide rule/sledge at tier 0) are hidden; starter gadgets stay
			# purchasable because they are sold as packs.
			if bool(d["starter"]) and not inc_starters and price == 0:
				continue
			if filter.has("max_price") and price > int(filter["max_price"]):
				continue
			var ti := tier_info(tier)
			out.append({
				"id": d["id"], "name": d["name"], "nickname": d["nickname"], "slot": d["slot"], "kind": d["kind"],
				"tier": tier, "tier_name": ti["name"], "tier_color": ti["color"], "tier_color_hex": ti["color_hex"],
				"price": price, "pack_size": int(d.get("pack_size", 1)), "flavor": d["flavor"], "color": d["color"],
				"starter": d["starter"],
			})
	return out


## Drop/roll rarity using GDD drop weights (50/28/15/6/1). boss=true guarantees Epic+ (Senior 6 : Grad 1).
static func roll_tier(rng: RandomNumberGenerator = null, boss: bool = false) -> int:
	if rng == null:
		rng = RandomNumberGenerator.new()
		rng.randomize()
	var lo := BOSS_MIN_TIER if boss else 0
	var total := 0.0
	for i in range(lo, TIERS.size()):
		total += float(TIERS[i]["drop_weight"])
	var r := rng.randf() * total
	for i in range(lo, TIERS.size()):
		r -= float(TIERS[i]["drop_weight"])
		if r < 0.0:
			return i
	return TIERS.size() - 1


## Lobby picker data (same as res://data/weapons/starters.json).
static func starters() -> Dictionary:
	return WeaponDB.starters()
