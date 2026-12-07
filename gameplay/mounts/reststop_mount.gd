extends RefCounted
## reststop_mount — builds World/Systems/RestStops (CONTRACT §2) on host AND clients with deterministic names.
##   var sys := preload("res://gameplay/mounts/reststop_mount.gd").mount(world)
## Idempotent (returns the existing system if already mounted). Reads data/reststops/stops.json
## ({stops:[...]} or a bare array); falls back to a built-in list of the 5 dining courts + Chick-fil-A.
## Placement: entrance_xz + facing_deg (yaw of the outward normal, 0° = +Z south, 90° = +X east) if given,
## else lat/lon snapped to the nearest OSM entrance of the named building; y from RestStopGeo.ground_y.

const RestStopGeo := preload("res://gameplay/reststops/RestStopGeo.gd")
const SystemScript := preload("res://gameplay/reststops/RestStopSystem.gd")
const RestStopScript := preload("res://gameplay/reststops/RestStop.gd")
const HungerScript := preload("res://gameplay/reststops/HungerDirector.gd")
const CityBusScript := preload("res://gameplay/reststops/CityBus.gd")

const STOPS_JSON: String = "res://data/reststops/stops.json"
const SHOP_SERVICE_PATH: String = "res://gameplay/reststops/ShopService.gd"
const PERK_SERVICE_PATH: String = "res://gameplay/reststops/PerkService.gd"
const CALLBOX_SCENE: String = "res://entities/interactables/BlueLightCallbox.tscn"
const TRAFFIC_EXCLUSION_RADIUS: float = 28.0

## Blue-Light respawn callboxes we always place (RS_Callbox_<index>): building name hints.
const CALLBOX_BUILDINGS: Array = [
	"Wilmeth Active Learning Center", "Purdue Memorial Union", "Stewart Center", "Tarkington",
	"Windsor Halls", "Meredith Hall", "Wiley Dining Court", "Frieda Parker Hall",
]

const FALLBACK_STOPS: Array = [
	{"id": "ford", "display_name": "Ford Dining Court", "short_name": "Ford", "kind": "dining_court",
		"lat": 40.432082, "lon": -86.919644, "building": "Ford Dining Court",
		"heal": {"style": "fast", "seconds": 3.0}, "signage": {"style": "ford", "colors": {"primary": "#B5272D", "secondary": "#F2E6D0"}},
		"barks": ["Welcome to Ford! Fastest line on campus.", "Grab a tray, grab a gun.", "Ford never closes. Ford never surrenders."]},
	{"id": "wiley", "display_name": "Wiley Dining Court", "short_name": "Wiley", "kind": "dining_court",
		"lat": 40.428705, "lon": -86.920867, "building": "Wiley Dining Court",
		"heal": {"style": "hot", "rate": 25.0, "overheal": 25.0}, "signage": {"style": "wiley", "colors": {"primary": "#2E6B3F", "secondary": "#E9DFC5"}},
		"barks": ["Wiley's warm. The robots are not.", "Seconds are free. Respawns are not.", "Stay a while, heal a while."]},
	{"id": "earhart", "display_name": "Earhart Dining Court", "short_name": "Earhart", "kind": "dining_court",
		"lat": 40.425797, "lon": -86.924944, "building": "Earhart Hall",
		"heal": {"style": "fast", "seconds": 6.0}, "signage": {"style": "earhart", "colors": {"primary": "#1F4E8C", "secondary": "#F0C24B"}},
		"barks": ["Earhart: fly in, fuel up.", "Pancakes are a weapon if you throw them hard enough.", "Clear skies, full plates."]},
	{"id": "hillenbrand", "display_name": "Hillenbrand Dining Court", "short_name": "Hillenbrand", "kind": "dining_court",
		"lat": 40.426647, "lon": -86.926792, "building": "Hillenbrand Hall",
		"heal": {"style": "slow_shield", "seconds": 8.0}, "signage": {"style": "hillenbrand", "colors": {"primary": "#5A3E8C", "secondary": "#E8E0F0"}},
		"barks": ["Hillenbrand: slow food, thick armor.", "Sit. Eat. Shield up.", "Worth the walk. Always."]},
	{"id": "windsor", "display_name": "Windsor Dining Court", "short_name": "Windsor", "kind": "dining_court",
		"lat": 40.4271, "lon": -86.920744, "building": "Windsor Halls",
		"heal": {"style": "group", "radius": 15.0, "rate": 40.0, "seconds": 5.0, "cooldown": 120.0}, "signage": {"style": "windsor", "colors": {"primary": "#7A1F3D", "secondary": "#F3E3C3"}},
		"barks": ["Windsor feeds the whole squad.", "Family style. Bring your family. Bring guns.", "Huddle up, heal up."]},
	{"id": "chickfila", "display_name": "Chick-fil-A (Frieda Parker Hall)", "short_name": "Chick-fil-A", "kind": "brand",
		"lat": 40.4284904, "lon": -86.9193458, "building": "Frieda Parker Hall", "closed_sundays": true,
		"queue_sec": 1.5, "mobile_order_bb": 50, "heal": {"style": "instant", "amount": 50.0},
		"signage": {"style": "chickfila", "colors": {"primary": "#E51636", "secondary": "#FFFFFF"}},
		"barks": ["My pleasure!", "Two-lane drive-thru, zero-lane robots.", "We're closed on Sundays. Even the apocalypse respects that."]},
]


static func mount(world: Node) -> Node:
	if world == null or not is_instance_valid(world):
		push_warning("reststop_mount: no world")
		return null
	if OS.get_cmdline_user_args().has("--no_reststops"):
		print("[RestStops] skipped (--no_reststops)")
		return null
	var systems: Node = world.get_node_or_null("Systems")
	if systems == null:
		systems = Node3D.new()
		systems.name = "Systems"
		world.add_child(systems)
	var existing: Node = systems.get_node_or_null("RestStops")
	if existing != null:
		return existing

	var sys := Node3D.new()
	sys.set_script(SystemScript)
	sys.name = "RestStops"
	sys.set("world", world)
	systems.add_child(sys)

	_add_script_node(sys, "ShopService", SHOP_SERVICE_PATH)
	_add_script_node(sys, "PerkService", PERK_SERVICE_PATH)
	var hunger := Node.new()
	hunger.set_script(HungerScript)
	hunger.name = "HungerDirector"
	hunger.set("system", sys)
	sys.add_child(hunger)
	var bus := Node.new()
	bus.set_script(CityBusScript)
	bus.name = "CityBus"
	bus.set("system", sys)
	sys.add_child(bus)

	var stops_root := Node3D.new()
	stops_root.name = "Stops"
	sys.add_child(stops_root)

	var used: Dictionary = {}
	var built: int = 0
	for d: Variant in load_stop_list():
		if not (d is Dictionary):
			continue
		var data: Dictionary = d
		var sid: String = str(data.get("id", "")).strip_edges()
		if sid.is_empty() or sid.validate_node_name() != sid or stops_root.has_node(NodePath(sid)):
			push_warning("reststop_mount: skipping stop with bad/duplicate id '%s'" % sid)
			continue
		var place: Dictionary = compute_placement(data, used)
		var stop := Node3D.new()
		stop.set_script(RestStopScript)
		stop.name = sid
		stop.call(&"setup", sys, data)
		stops_root.add_child(stop)
		var xz: Vector2 = place["pos"]
		var y: float = RestStopGeo.ground_y(world, xz)
		var xf := Transform3D(RestStopGeo.basis_from_normal(place["normal"]), Vector3(xz.x, y, xz.y))
		if stop.is_inside_tree():
			stop.global_transform = xf
		else:
			stop.transform = xf
		stop.set_meta(&"placement", place.get("method", ""))
		sys.call(&"register_stop", stop)
		stop.call(&"build_parts")
		built += 1

	# Clerks react to purchases (ShopService.purchase_result) now that services exist.
	for s: Node in sys.call(&"get_stops"):
		var clerk: Node = s.get_node_or_null("Clerk")
		if clerk != null and clerk.has_method(&"_connect_purchase_signal"):
			clerk.call(&"_connect_purchase_signal")
	# Blue-Light respawn callboxes (#11): always placed synchronously from data with deterministic names
	# (RS_Callbox_<hint index>) so node paths match on host and every client regardless of world callboxes.
	var ncb: int = place_callboxes(sys, world)
	print("[RestStops] mounted %d rest stops, %d callboxes under %s" % [built, ncb, sys.get_path()])
	# Traffic exclusions + OSM cache release, instance-bound so it never runs on a freed system.
	sys.call_deferred(&"run_post_mount")
	return sys


static func _add_script_node(parent: Node, nm: String, path: String) -> Node:
	if not ResourceLoader.exists(path):
		return null
	var scr: Variant = load(path)
	if not (scr is Script) or not (scr as Script).can_instantiate():
		push_warning("reststop_mount: %s failed to load" % path)
		return null
	var n := Node.new()
	n.set_script(scr)
	n.name = nm
	parent.add_child(n)
	return n


## stops.json entries (or FALLBACK_STOPS).
static func load_stop_list() -> Array:
	if FileAccess.file_exists(STOPS_JSON):
		var txt: String = FileAccess.get_file_as_string(STOPS_JSON)
		var parsed: Variant = JSON.parse_string(txt)
		var arr: Variant = null
		if parsed is Dictionary:
			arr = (parsed as Dictionary).get("stops", null)
		elif parsed is Array:
			arr = parsed
		if arr is Array and not (arr as Array).is_empty():
			return arr
		push_warning("reststop_mount: %s unreadable, using built-in fallback stops" % STOPS_JSON)
	return FALLBACK_STOPS.duplicate(true)


## Returns {pos:Vector2 (world xz), normal:Vector2 (outward), method:String, push:float}.
## Safety net: if the building footprint protrudes in front of the origin anywhere across ±10 m of the
## storefront width, the origin is pushed out along the facing by the largest protrusion (cap 8 m).
static func compute_placement(data: Dictionary, used: Dictionary) -> Dictionary:
	var place: Dictionary = _compute_placement_raw(data, used)
	var push: float = RestStopGeo.facade_push(place["pos"], place["normal"])
	place["push"] = push
	if push > 0.0:
		place["pos"] = (place["pos"] as Vector2) + (place["normal"] as Vector2).normalized() * push
		place["method"] = "%s+push%.2f" % [place["method"], push]
	return place


static func _compute_placement_raw(data: Dictionary, used: Dictionary) -> Dictionary:
	var ent: Variant = data.get("entrance_xz", null)
	var has_face: bool = data.has("facing_deg") and (data["facing_deg"] is float or data["facing_deg"] is int)
	if ent is Array and (ent as Array).size() >= 2:
		var pos := Vector2(float(ent[0]), float(ent[1]))
		var n := Vector2(0, 1)
		var method: String = "entrance_xz"
		if has_face:
			n = RestStopGeo.facing_deg_to_normal(float(data["facing_deg"]))
		else:
			var snap: Dictionary = RestStopGeo.snap_to_entrance(pos, str(data.get("building", "")), {}, 12.0)
			if not snap.is_empty() and (snap["pos"] as Vector2).distance_to(pos) < 6.0:
				n = snap["normal"]
				method = "entrance_xz+osm_normal"
		return {"pos": pos, "normal": n, "method": method}
	var xz: Vector2 = RestStopGeo.latlon_to_world(float(data.get("lat", 40.4272802)), float(data.get("lon", -86.9140682)))
	var s: Dictionary = RestStopGeo.snap_to_entrance(xz, str(data.get("building", "")), used)
	if not s.is_empty():
		used[str(s["id"])] = true
		var nn: Vector2 = s["normal"]
		if has_face:
			nn = RestStopGeo.facing_deg_to_normal(float(data["facing_deg"]))
		return {"pos": s["pos"], "normal": nn, "method": "osm_entrance:" + str(s["building"])}
	var nf: Vector2 = RestStopGeo.facing_deg_to_normal(float(data["facing_deg"])) if has_face else Vector2(0, 1)
	return {"pos": xz, "normal": nf, "method": "latlon"}


static func place_callboxes(sys: Node, world: Node) -> int:
	if sys == null or sys.has_node("Callboxes") or not ResourceLoader.exists(CALLBOX_SCENE):
		return 0
	var scene: Variant = load(CALLBOX_SCENE)
	if not (scene is PackedScene):
		return 0
	var root := Node3D.new()
	root.name = "Callboxes"
	sys.add_child(root)
	var used: Dictionary = {}
	var placed: int = 0
	for i: int in CALLBOX_BUILDINGS.size():
		var hint: String = CALLBOX_BUILDINGS[i]
		var b: Dictionary = _find_building(hint)
		if b.is_empty():
			continue
		var s: Dictionary = RestStopGeo.snap_to_entrance(b["center"], hint, used, 250.0)
		if s.is_empty():
			continue
		used[str(s["id"])] = true
		var n: Vector2 = s["normal"]
		var p: Vector2 = (s["pos"] as Vector2) + n * 6.0 + Vector2(-n.y, n.x) * 3.0
		var cb: Node3D = (scene as PackedScene).instantiate() as Node3D
		if cb == null:
			continue
		cb.name = "RS_Callbox_%02d" % i
		if "callbox_id" in cb:
			cb.set("callbox_id", StringName("RS_CALLBOX_%02d" % i))
		root.add_child(cb)
		var xf := Transform3D(RestStopGeo.basis_from_normal(n), Vector3(p.x, RestStopGeo.ground_y(world, p), p.y))
		if cb.is_inside_tree():
			cb.global_transform = xf
		else:
			cb.transform = xf
		placed += 1
	return placed


static func _find_building(hint: String) -> Dictionary:
	for b: Dictionary in RestStopGeo.osm_buildings():
		if RestStopGeo._name_matches(str(b["name"]), hint):
			return b
	return {}
