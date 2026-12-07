extends RefCounted
## GDD §8 scaling table (1–5 players). Static; preload this file.

const TABLE: Dictionary = {
	&"spawn_budget": [1.0, 1.6, 2.1, 2.6, 3.0],
	&"elite_hp": [1.0, 1.15, 1.3, 1.45, 1.6],       # Hound, Mortar, Dozer, Sentry
	&"fodder_hp": [1.0, 1.0, 1.05, 1.1, 1.15],
	&"boss_hp": [1.0, 1.7, 2.35, 2.95, 3.5],
	&"boss_adds": [1.0, 1.3, 1.6, 1.9, 2.2],
	&"max_enemies": [25.0, 35.0, 45.0, 55.0, 60.0],
	&"capture_wave": [8.0, 14.0, 20.0, 26.0, 32.0],
	&"raid_interval_sec": [240.0, 240.0, 210.0, 180.0, 180.0],
	&"bb_per_kill": [1.25, 1.0, 1.0, 0.95, 0.9],
}

const ELITE_TYPES: Array[StringName] = [&"boiler_hound", &"hotbox_mortar", &"detour_dozer", &"sentry"]


static func get_value(key: StringName, players: int) -> float:
	var row: Array = TABLE.get(key, [])
	if row.is_empty():
		return 1.0
	var i: int = clampi(players, 1, 5) - 1
	return float(row[i])


static func hp_mult_for(type: StringName, players: int) -> float:
	if type in ELITE_TYPES:
		return get_value(&"elite_hp", players)
	return get_value(&"fodder_hp", players)
