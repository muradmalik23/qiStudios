extends SceneTree
## MAP team test: full-campus OSM dataset + OsmCampusLoader API.
## Run: Godot --headless --audio-driver Dummy --path . -s res://tests/pve/map/test_osm_loader.gd

const Loader := preload("res://world/osm/OsmCampusLoader.gd")

const REQUIRED_HALLS: Array[String] = [
	"Cary Quadrangle Northeast", "Cary Quadrangle South", "Cary Quadrangle East", "Cary Quadrangle West",
	"Cary Quadrangle Northwest", "Earhart Hall", "Harrison Hall", "Hillenbrand Hall", "Hawkins Hall",
	"McCutcheon Hall", "Meredith Hall", "Meredith Hall South", "Owen", "Shreve Hall", "Tarkington", "Wiley",
	"Windsor Halls", "Shealy", "Duhme", "Honors College and Residences North", "Honors College And Residences South",
	"Winifred Parker Hall", "Frieda Parker Hall", "First Street Towers, West", "First Street Towers, Central",
	"First Street Towers, East", "Fowler Memorial House", "Aspire at Discovery Park", "South Hall",
	"3rd and West", "Hilltop Apartments",
]

var _fails: int = 0


func _check(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		print("FAIL: ", label)
		_fails += 1


func _init() -> void:
	Loader.clear_cache()
	var t0: int = Time.get_ticks_usec()
	var ok: bool = Loader.ensure_loaded()
	var ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	print("INFO: ensure_loaded %.1f ms (loader-reported %.1f ms) path=%s" % [ms, Loader.get_load_time_ms(), Loader.get_loaded_path()])
	_check(ok, "ensure_loaded()")
	_check(Loader.get_loaded_path() == "res://data/purdue/campus_osm.json", "loaded campus_osm.json (not legacy)")
	_check(ms < 4000.0, "load time < 4 s (%.0f ms)" % ms)

	var all_b: Array[Dictionary] = Loader.get_all_buildings()
	print("INFO: buildings=%d roads=%d walkways=%d plazas=%d areas=%d trees=%d water_lines=%d halls=%d" % [
		all_b.size(), Loader.get_all_roads().size(), Loader.get_all_walkways().size(),
		Loader.get_all_plazas_and_lawns().size(), Loader.get_areas().size(), Loader.get_trees().size(),
		Loader.get_water_lines().size(), Loader.get_residence_halls().size()])
	_check(all_b.size() >= 3500, ">= 3500 buildings (%d)" % all_b.size())
	_check(Loader.get_all_roads().size() > 1000, "roads > 1000")
	_check(Loader.get_all_walkways().size() > 3000, "walkways > 3000")
	_check(Loader.get_areas().size() > 1000, "areas > 1000")
	_check(Loader.get_trees().size() > 5000, "trees > 5000")
	_check(Loader.get_areas("water").size() > 10, "water areas present")

	# extended fields present and sane on every building
	var bad_fields: int = 0
	var bad_ring: int = 0
	var bad_base: int = 0
	for b: Dictionary in all_b:
		for k: String in ["base_y", "ground_min_y", "ground_max_y", "style", "is_residence_hall", "height_m", "levels", "tags_min"]:
			if not b.has(k):
				bad_fields += 1
		if String(b.get("style", "")).is_empty():
			bad_fields += 1
		var ring: PackedVector2Array = b["outer_ring"]
		if ring.size() < 3 or Loader.signed_area_xz(ring) <= 0.0:
			bad_ring += 1
		var by: float = float(b["base_y"])
		if by < float(b["ground_min_y"]) - 0.01 or by > float(b["ground_max_y"]) + 0.01 or absf(by) > 60.0:
			bad_base += 1
	_check(bad_fields == 0, "every building has extended fields + style (%d bad)" % bad_fields)
	_check(bad_ring == 0, "every footprint CCW with >=3 pts (%d bad)" % bad_ring)
	_check(bad_base == 0, "base_y within [ground_min_y, ground_max_y] (%d bad)" % bad_base)
	var style_vocab: Array[String] = ["academic_brick", "collegiate_gothic", "midcentury", "modern_glass", "dorm_tower",
		"dorm_lowrise", "house", "apartment", "garage", "athletic", "industrial", "hangar", "greenhouse", "church",
		"commercial", "utility", "shed"]
	var off_vocab: int = 0
	for b: Dictionary in all_b:
		if not style_vocab.has(String(b["style"])):
			off_vocab += 1
	_check(off_vocab == 0, "all styles in buildings-worker vocab (%d off)" % off_vocab)

	# residence halls by name
	var halls: Array[Dictionary] = Loader.get_residence_halls()
	_check(halls.size() >= 40, "residence hall buildings >= 40 (%d)" % halls.size())
	for want: String in REQUIRED_HALLS:
		var found: Dictionary = {}
		for h: Dictionary in halls:
			if String(h["name"]).to_lower().contains(want.to_lower()):
				found = h
				break
		var ok_h: bool = not found.is_empty() and (found["outer_ring"] as PackedVector2Array).size() >= 3 and float(found["height_m"]) > 3.0
		_check(ok_h, "residence hall '%s' present with footprint%s" % [want, ("" if found.is_empty() else " (%s, %d lv, %.1f m, base_y %.2f)" % [found["id"], found["levels"], found["height_m"], found["base_y"]])])

	# legacy APIs
	var bell: Dictionary = Loader.get_building_by_code("BELL")
	_check(not bell.is_empty(), "get_building_by_code(BELL)")
	_check(Loader.get_buildings_by_codes(["PMU", "WALC", "HOVD"]).size() == 3, "get_buildings_by_codes(PMU,WALC,HOVD)")
	var portals: Array[Dictionary] = Loader.get_flagship_portals()
	_check(portals.size() >= 8, "flagship portals >= 8 (%d)" % portals.size())
	var portal_y_ok: bool = true
	for p: Dictionary in portals:
		var b2: Dictionary = Loader.get_building_by_code(String(p["building_code"]))
		if absf((p["world_pos"] as Vector3).y - float(b2.get("base_y", 0.0))) > 0.01:
			portal_y_ok = false
	_check(portal_y_ok, "portal world_pos.y == building base_y")
	_check(not Loader.get_plaza_by_name("memorial mall").is_empty(), "get_plaza_by_name(memorial mall)")
	var bell_c: Vector2 = bell.get("center_vec2", Vector2.ZERO)
	_check(Loader.is_point_inside_any_building(bell_c), "is_point_inside_any_building(Bell Tower centre)")
	_check(not Loader.is_point_inside_any_building(Vector2(0, 42)), "Bell Tower plaza spawn (0,42) not inside a building")
	var near: Array[Dictionary] = Loader.get_nearest_buildings(Vector2(0, 0), 3)
	_check(near.size() == 3, "get_nearest_buildings returns 3")
	var ch: Vector2i = Loader.world_to_chunk(Vector2(0, 0))
	var cd: Dictionary = Loader.get_chunk_data(ch)
	_check(not cd.is_empty(), "get_chunk_data(origin chunk)")
	_check(Loader.get_all_non_empty_chunks().size() > 300, "non-empty chunks > 300 (%d)" % Loader.get_all_non_empty_chunks().size())
	var on_road: bool = false
	for r: Dictionary in Loader.get_roads_by_name("State Street"):
		var pts: PackedVector2Array = r["points"]
		if Loader.is_point_on_any_road(pts[0]):
			on_road = true
			break
	_check(on_road, "is_point_on_any_road(State Street vertex)")
	var g0: float = Loader.get_ground_height(Vector2(0, 0))
	var g1: float = Loader.get_ground_height(Vector2(-372, -819))
	print("INFO: ground y bell=%.2f ross-ade=%.2f" % [g0, g1])
	_check(absf(g0) < 2.0, "get_ground_height(Bell Tower) ~ 0")
	_check(absf(g1 - g0) > 0.5, "get_ground_height varies across campus (terrain wired)")
	_check(absf(Loader.get_building_base_y("BELL") - float(bell["base_y"])) < 0.001, "get_building_base_y(BELL)")

	print("RESULT: %s (%d failures)" % [("PASS" if _fails == 0 else "FAIL"), _fails])
	quit(0 if _fails == 0 else 1)
