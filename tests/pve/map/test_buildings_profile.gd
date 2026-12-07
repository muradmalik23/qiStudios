extends SceneTree
## Profiling helper for OsmBuildingExtruder: top slow chunks, and per-building breakdown of the worst ones.
const Loader := preload("res://world/osm/OsmCampusLoader.gd")
const Extruder := preload("res://procgen/OsmBuildingExtruder.gd")


func _init() -> void:
	Loader.ensure_loaded()
	var all_b: Array[Dictionary] = Loader.get_all_buildings()
	var chunks: Dictionary = {}
	for b: Dictionary in all_b:
		var c: Vector2 = b.get("center_vec2", Vector2.ZERO) as Vector2
		chunks[Vector2i(floori(c.x / 160.0), floori(c.y / 160.0))] = true
	# warm caches
	var w: Node3D = Extruder.build_chunk_buildings(Vector2i(0, 0), {})
	w.free()
	var rows: Array = []
	for ck: Vector2i in chunks.keys():
		var r: Node3D = Extruder.build_chunk_buildings(ck, {})
		var s: Dictionary = Extruder.last_build_stats.duplicate()
		s["ck"] = ck
		rows.append(s)
		r.free()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["ms"]) > float(b["ms"]))
	var tot: float = 0.0
	for s: Dictionary in rows:
		tot += float(s["ms"])
	print("PROF total %.0f ms over %d chunks" % [tot, rows.size()])
	for i: int in range(mini(12, rows.size())):
		print("PROF chunk ", rows[i])
	for i: int in range(mini(4, rows.size())):
		var ck2: Vector2i = rows[i]["ck"]
		var lst: Array[Dictionary] = []
		for b: Dictionary in Loader.get_chunk_data(ck2).get("buildings", []):
			lst.append(b)
		for b: Dictionary in lst:
			var one: Array[Dictionary] = [b]
			var r2: Node3D = Extruder.build_buildings_list(one, "P", Vector2.ZERO, {})
			var s2: Dictionary = Extruder.last_build_stats
			if float(s2["ms"]) > 3.0:
				print("PROF   %s %s '%s' style=%s area=%.0f h=%.1f ms=%.1f tris=%d lm=%d legacy=%d" % [ck2, str(b.get("id", "")), str(b.get("name", "")), Extruder.get_building_style(b), float(b.get("area_m2", 0.0)), float(b.get("height_m", 0.0)), float(s2["ms"]), int(s2["tris"]), int(s2["landmarks"]), int(s2["legacy"])])
			r2.free()
	quit(0)
