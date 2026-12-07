extends RefCounted
## BOILER DOWN enemy registry: type table + GDD §3/§8 scaling. Pure data, no class_name.
## Usage: const EnemyRegistry = preload("res://entities/enemies/EnemyRegistry.gd")
## Ids match docs/pve/requests/match_to_enemies_spawn_api.md (canonical GDD roster).

const TIER_FODDER: StringName = &"fodder"
const TIER_ELITE: StringName = &"elite"
const TIER_BOSS: StringName = &"boss"

## path: .tscn or .gd (a .gd is instanced with .new()). cost/cap per GDD §3. bounty = raw BB (Match applies multipliers).
const TYPES: Dictionary = {
	&"scooter": {"path": "res://entities/enemies/types/ScooterSwarmer.gd", "name": "Scooter Swarmer", "cost": 1, "cap": 0, "tier": TIER_FODDER, "bounty": 4, "pool": &"robot_scooter", "legacy": &"delivery_bot"},
	&"delivery_bot": {"path": "res://entities/enemies/StarshipEnforcer.tscn", "name": "Rogue Delivery Bot", "cost": 2, "cap": 0, "tier": TIER_FODDER, "bounty": 10, "pool": &"robot_delivery", "legacy": &""},
	&"spotlight_drone": {"path": "res://entities/enemies/PanopticonDrone.tscn", "name": "Spotlight Drone", "cost": 3, "cap": 0, "tier": TIER_FODDER, "bounty": 15, "pool": &"robot_drone", "legacy": &""},
	&"groundskeeper": {"path": "res://entities/enemies/types/LeafBlowerGroundskeeper.gd", "name": "Leaf-Blower Groundskeeper", "cost": 4, "cap": 0, "tier": TIER_FODDER, "bounty": 30, "pool": &"robot_groundskeeper", "legacy": &"delivery_bot"},
	&"ta_bot": {"path": "res://entities/enemies/types/TABotProctor.gd", "name": "TA-Bot Proctor", "cost": 5, "cap": 0, "tier": TIER_FODDER, "bounty": 45, "pool": &"robot_ta", "legacy": &"spotlight_drone"},
	&"sniper": {"path": "res://entities/enemies/types/PowerPointSniper.gd", "name": "PowerPoint Sniper", "cost": 5, "cap": 3, "tier": TIER_FODDER, "bounty": 40, "pool": &"robot_sniper", "legacy": &"spotlight_drone"},
	&"boiler_hound": {"path": "res://entities/enemies/HeavyQuadMech.tscn", "name": "Boiler-Hound", "cost": 6, "cap": 0, "tier": TIER_ELITE, "bounty": 35, "pool": &"robot_hound", "legacy": &""},
	&"sentry": {"path": "res://entities/enemies/types/TurnstileSentry.gd", "name": "Turnstile Sentry", "cost": 6, "cap": 0, "tier": TIER_ELITE, "bounty": 50, "pool": &"robot_sentry", "legacy": &"hotbox_mortar"},
	&"hotbox_mortar": {"path": "res://entities/enemies/HotBoxMortar.tscn", "name": "Hot-Box Mortar", "cost": 8, "cap": 3, "tier": TIER_ELITE, "bounty": 75, "pool": &"robot_mortar", "legacy": &""},
	&"detour_dozer": {"path": "res://entities/enemies/types/DetourDozer.gd", "name": "Detour Dozer", "cost": 10, "cap": 2, "tier": TIER_ELITE, "bounty": 90, "pool": &"robot_dozer", "legacy": &"boiler_hound"},
}

const BOSSES: Dictionary = {
	&"hydra_pump": {"path": "res://entities/bosses/HydraPump.gd", "name": "HYDRA PUMP", "landmark": "Engineering Fountain", "order": 1},
	&"apollo_mech": {"path": "res://entities/bosses/ApolloMech.gd", "name": "APOLLO MECH", "landmark": "Neil Armstrong Hall of Engineering", "order": 2},
	&"gridiron_juggernaut": {"path": "res://entities/bosses/GridironJuggernaut.gd", "name": "GRIDIRON JUGGERNAUT", "landmark": "Ross-Ade Stadium", "order": 3},
	&"phantom_elliott": {"path": "res://entities/bosses/PhantomOfElliott.gd", "name": "PHANTOM OF ELLIOTT", "landmark": "Elliott Hall of Music", "order": 4},
	&"union_mainframe": {"path": "res://entities/bosses/UnionMainframe.gd", "name": "UNION MAINFRAME", "landmark": "Purdue Memorial Union", "order": 5},
	&"carillon_overlord": {"path": "res://entities/bosses/CarillonOverlord.gd", "name": "CARILLON OVERLORD", "landmark": "Purdue Bell Tower", "order": 6},
}

## Old ids still used by legacy code / Match fallbacks.
const ALIASES: Dictionary = {
	&"drone": &"spotlight_drone", &"valkyrie_drone": &"spotlight_drone", &"enemy_valkyrie_drone": &"spotlight_drone",
	&"star_stalker": &"delivery_bot", &"enemy_star_stalker": &"delivery_bot", &"delivery": &"delivery_bot",
	&"hound": &"boiler_hound", &"enemy_boiler_hound": &"boiler_hound",
	&"mortar": &"hotbox_mortar", &"enemy_hotbox_mortar": &"hotbox_mortar",
	&"dozer": &"detour_dozer", &"pete_omega": &"gridiron_juggernaut", &"boss_pete_omega": &"gridiron_juggernaut",
}

## Boss arenas (world XZ, Bell Tower origin, 1 u = 1 m, +X east, -Z north). y is resolved by
## EnemyService.ground_at at spawn time.
## Keys (read by EnemyService.get_arena, capture_world.gd and tests; Match reads none of them directly):
##   arena_center  explicit open-ground fight centre (wins over poi.json landmark points, which sit INSIDE
##                 building footprints -> roof / in-wall spawns). Picked from data/purdue/campus_osm.json
##                 footprints: in front of the landmark's entrance facade, ~0.75 x radius or more clear of
##                 any building (see docs/pve/requests/enemies_to_map_arena_placement.md).
##   spawn         where the boss stands, if not arena_center (Carillon: beside the real tower).
##   yaw           boss spawn yaw (rotation.y; 0 = facing -Z/north); faces away from the landmark so the
##                 landmark frames the boss for approaching players.
##   radius        arena radius (m).
##   poi           poi.json landmark ids (landmark reference only; used as the centre only if no arena_center).
##   center        legacy landmark-ish fallback when neither arena_center nor poi.json is available.
## A poi.json entry with id "<boss_id>_arena" (or "<boss_id>") is treated as Map-canonical and wins over all.
const ARENA_FALLBACK: Dictionary = {
	&"hydra_pump": {"arena_center": Vector3(23.41, 0.0, -151.45), "radius": 36.0, "yaw": 0.0,
		"center": Vector3(23.4, 0.0, -151.4), "poi": ["engineering_fountain", "fountain"]},
	# Open triangle lawn N of Armstrong across Stadium Ave (no trees within ~19 m, roads >= 18 m); faces N, Armstrong behind.
	&"apollo_mech": {"arena_center": Vector3(-69.0, 0.0, -495.0), "radius": 36.0, "yaw": 0.0,
		"center": Vector3(-95.0, 0.0, -345.0), "poi": ["armstrong_hall", "neil_armstrong_hall", "armstrong"]},
	# Rohrman Field centre (procgen/RossAdeBuilder.gd FIELD_C); yaw = along the field axis (FIELD_D), facing north.
	&"gridiron_juggernaut": {"arena_center": Vector3(-368.3, 0.0, -793.5), "radius": 40.0, "yaw": 0.2615,
		"center": Vector3(-358.0, 0.0, -780.0), "poi": ["ross_ade_stadium", "ross_ade", "stadium"]},
	# Lawn in front of Elliott's SE entrance facade (OSM entrance normal (0.63, 0.78)).
	&"phantom_elliott": {"arena_center": Vector3(-41.0, 0.0, -21.0), "radius": 32.0, "yaw": -2.459,
		"center": Vector3(-58.0, 0.0, -19.0), "poi": ["elliott_hall", "elliott_hall_of_music", "elliott"]},
	# Academy Park lawn NW of the PMU (the west/entrance side is boxed in by Stewart Center).
	&"union_mainframe": {"arena_center": Vector3(184.0, 0.0, 166.0), "radius": 36.0, "yaw": 0.527,
		"center": Vector3(237.0, 0.0, 186.0), "poi": ["pmu", "purdue_memorial_union", "memorial_union"]},
	# Centre stays ON the tower (CarillonOverlord steers around arena_center). spawn = ABSOLUTE world XZ: open lawn
	# 22 m W of the tower (nearest tree ~26 m, outside CarillonOverlord's 16 m re-snap); yaw faces away from the tower.
	&"carillon_overlord": {"arena_center": Vector3(0.0, 0.0, 0.0), "spawn": Vector3(-22.0, 0.0, 0.0), "radius": 40.0, "yaw": PI * 0.5,
		"center": Vector3(0.0, 0.0, 0.0), "poi": ["bell_tower", "purdue_bell_tower", "belltower"]},
}

# ---- GDD §8 scaling, index = players - 1 (1..5) ----
const SPAWN_BUDGET_FACTOR: Array[float] = [1.0, 1.6, 2.1, 2.6, 3.0]
const ELITE_HP: Array[float] = [1.0, 1.15, 1.3, 1.45, 1.6]
const FODDER_HP: Array[float] = [1.0, 1.0, 1.05, 1.1, 1.15]
const BOSS_HP: Array[float] = [1.0, 1.7, 2.35, 2.95, 3.5]
const BOSS_ADDS: Array[float] = [1.0, 1.3, 1.6, 1.9, 2.2]
const MAX_ALIVE: Array[int] = [25, 35, 45, 55, 60]
const CAPTURE_WAVE: Array[int] = [8, 14, 20, 26, 32]
const BB_MULT: Array[float] = [1.25, 1.0, 1.0, 0.95, 0.9]
const BUDGET_BASE: float = 40.0
const BUDGET_PER_MIN: float = 12.0


static func canonical(type_id: StringName) -> StringName:
	if TYPES.has(type_id) or BOSSES.has(type_id):
		return type_id
	return ALIASES.get(type_id, type_id)


static func is_boss(type_id: StringName) -> bool:
	return BOSSES.has(canonical(type_id))


static func get_entry(type_id: StringName) -> Dictionary:
	var id: StringName = canonical(type_id)
	if TYPES.has(id):
		return TYPES[id]
	if BOSSES.has(id):
		return BOSSES[id]
	return {}


static func scene_path_of(type_id: StringName) -> String:
	return String(get_entry(type_id).get("path", ""))


static func exists(type_id: StringName) -> bool:
	var p: String = scene_path_of(type_id)
	return not p.is_empty() and ResourceLoader.exists(p)


## Resolve to a type that actually exists (falls back along "legacy" chain), or &"" if none.
static func resolve_available(type_id: StringName) -> StringName:
	var id: StringName = canonical(type_id)
	for _i in 4:
		if exists(id):
			return id
		var e: Dictionary = get_entry(id)
		var nxt: StringName = StringName(e.get("legacy", &""))
		if nxt == &"" or nxt == id:
			break
		id = nxt
	return &""


static func get_cost(type_id: StringName) -> int:
	return int(get_entry(type_id).get("cost", 0))


static func get_cap(type_id: StringName) -> int:
	return int(get_entry(type_id).get("cap", 0))


static func get_tier(type_id: StringName) -> StringName:
	if is_boss(type_id):
		return TIER_BOSS
	return StringName(get_entry(type_id).get("tier", TIER_FODDER))


static func get_bounty(type_id: StringName) -> int:
	return int(get_entry(type_id).get("bounty", 0))


static func get_display_name(type_id: StringName) -> String:
	return String(get_entry(type_id).get("name", String(type_id)))


static func get_taunt_pool(type_id: StringName) -> StringName:
	return StringName(get_entry(type_id).get("pool", &"robot_generic"))


static func _idx(players: int) -> int:
	return clampi(players, 1, 5) - 1


static func hp_mult(type_id: StringName, players: int) -> float:
	var i: int = _idx(players)
	match get_tier(type_id):
		TIER_BOSS:
			return BOSS_HP[i]
		TIER_ELITE:
			return ELITE_HP[i]
		_:
			return FODDER_HP[i]


static func boss_adds_mult(players: int) -> float:
	return BOSS_ADDS[_idx(players)]


static func max_alive(players: int) -> int:
	return MAX_ALIVE[_idx(players)]


static func capture_wave_size(players: int) -> int:
	return CAPTURE_WAVE[_idx(players)]


static func spawn_budget(minutes: float, players: int) -> float:
	return (BUDGET_BASE + BUDGET_PER_MIN * maxf(0.0, minutes)) * SPAWN_BUDGET_FACTOR[_idx(players)]


static func scaling(players: int) -> Dictionary:
	var i: int = _idx(players)
	return {
		"players": i + 1,
		"spawn_budget_factor": SPAWN_BUDGET_FACTOR[i],
		"elite_hp": ELITE_HP[i],
		"fodder_hp": FODDER_HP[i],
		"boss_hp": BOSS_HP[i],
		"boss_adds": BOSS_ADDS[i],
		"max_alive": MAX_ALIVE[i],
		"capture_wave": CAPTURE_WAVE[i],
		"bb_mult": BB_MULT[i],
	}


static func regular_types() -> Array[StringName]:
	var out: Array[StringName] = []
	for k in TYPES.keys():
		out.append(StringName(k))
	return out


static func boss_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for k in BOSSES.keys():
		out.append(StringName(k))
	out.sort_custom(func(a: StringName, b: StringName) -> bool: return int(BOSSES[a]["order"]) < int(BOSSES[b]["order"]))
	return out


## Instance a type locally (used by Net factory Callable and offline fallback). Returns null if missing.
static func instantiate(type_id: StringName) -> Node:
	var p: String = scene_path_of(type_id)
	if p.is_empty() or not ResourceLoader.exists(p):
		return null
	var res: Resource = load(p)
	if res is PackedScene:
		return (res as PackedScene).instantiate()
	if res is GDScript:
		var obj: Variant = (res as GDScript).new()
		return obj as Node
	return null
