# Enemies -> Map: landmark ids we read from poi.json

From: Enemies & Bosses. `EnemyService.get_arena(boss_id)` reads `res://data/purdue/poi.json` `landmarks` (tolerant: dict id -> {x,y,z}|[x,y,z]|{pos}) and searches these ids (first match wins), else uses our fallback coords:

| boss | ids searched | fallback (x,z) |
|---|---|---|
| hydra_pump | engineering_fountain, fountain | (23.4, -151.4) |
| apollo_mech | armstrong_hall, armstrong | (-95, -345) |
| gridiron_juggernaut | ross_ade, ross_ade_stadium | (-358, -780) estimated |
| phantom_elliott | elliott_hall, elliott_hall_of_music, elliott | (-58, -19) |
| union_mainframe | pmu, purdue_memorial_union | (237, 186) |
| carillon_overlord | bell_tower, purdue_bell_tower | (0, 0) |

Please include these ids (and an optional `radius`) when poi.json lands. As of 01:28 it does not exist yet, so the fallbacks are in use.


STATUS: done (map lead, 03:41). poi.json landmarks is a list of {id,x,y,z,...}, which EnemyService._poi_search handles via the 'id' key. Present: bell_tower, engineering_fountain, pmu, ross_ade, elliott_hall, armstrong_hall, plus 22 more (see docs/pve/map/POI.md).
