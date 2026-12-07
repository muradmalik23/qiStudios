extends SceneTree
## Placement safety-net report: facade push + bus snap per stop (pure data, no world).
## PASS if every stop's bus stop is off carriageways/footprints and pushes stay ≤ 8 m.

const Mount := preload("res://gameplay/mounts/reststop_mount.gd")
const RestStopGeo := preload("res://gameplay/reststops/RestStopGeo.gd")


func _initialize() -> void:
	var fails: int = 0
	var loader: GDScript = load("res://world/osm/OsmCampusLoader.gd") as GDScript
	for d: Variant in Mount.load_stop_list():
		var data: Dictionary = d
		var place: Dictionary = Mount.compute_placement(data, {})
		var pos: Vector2 = place["pos"]
		var n: Vector2 = (place["normal"] as Vector2).normalized()
		var bus: Dictionary = RestStopGeo.snap_bus(pos, n, Vector2(7, 12))
		var bp: Vector2 = bus["pos"]
		var clr: float = float(loader.call(&"distance_to_nearest_road_edge", bp, 30.0))
		var inside: bool = bool(loader.call(&"is_point_inside_any_building", bp, 0.5))
		var lat := Vector2(-n.y, n.x)
		var loc := Vector2((bp - pos).dot(lat), (bp - pos).dot(n))
		print("%-28s push=%.2f method=%s bus=%s local=(%.1f,%.1f) road_clear=%.1f in_bldg=%s" % [
			data.get("id", "?"), float(place["push"]), place["method"], bus["method"], loc.x, loc.y, clr, inside])
		if float(place["push"]) > 8.0 or clr < 1.0 or inside:
			fails += 1
			print("FAIL: ", data.get("id", "?"))
		if str(data.get("id", "")) == "ford":
			# Synthetic buried origin: 3 m back into the facade must be pushed back out (≈3-4 m).
			var sp: float = RestStopGeo.facade_push(pos - n * 3.0, n)
			print("ford buried-3m synthetic push=%.2f" % sp)
			if sp < 2.5 or sp > 5.0:
				fails += 1
				print("FAIL: synthetic facade push %.2f not in [2.5,5]" % sp)
	if fails == 0:
		print("PASS: placement safety nets")
	quit(1 if fails > 0 else 0)
