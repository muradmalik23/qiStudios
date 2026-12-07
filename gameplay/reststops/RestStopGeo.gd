extends RefCounted
## RestStopGeo — static geo / placement / player helpers for the REST STOPS team (CONTRACT §1).
## No class_name: use `const RestStopGeo := preload("res://gameplay/reststops/RestStopGeo.gd")`.
## Leaf script (no preloads of other rest stop scripts) so everything can depend on it safely.

const ORIGIN_LAT: float = 40.4272802
const ORIGIN_LON: float = -86.9140682
const M_PER_DEG_LON: float = 84740.0827
const M_PER_DEG_LAT: float = 111132.0
const OSM_JSON_PATH: String = "res://world/osm/purdue_osm_1to1.json"
const OSM_LOADER_PATH: String = "res://world/osm/OsmCampusLoader.gd"
const LIFE_ALIVE: int = 0
const LIFE_DOWNED: int = 1
const LIFE_DEAD: int = 2

static var _osm_buildings: Array = []
static var _osm_loaded: bool = false


# ------------------------------------------------------------------------------------------------
# Coordinates
# ------------------------------------------------------------------------------------------------
static func latlon_to_world(lat: float, lon: float) -> Vector2:
	return Vector2((lon - ORIGIN_LON) * M_PER_DEG_LON, -(lat - ORIGIN_LAT) * M_PER_DEG_LAT)


## facing_deg convention (stops.json): yaw of the OUTWARD direction (local +Z) about +Y.
## 0 = outward faces +Z (south), 90 = +X (east), 180 = -Z (north), 270 = -X (west).
static func facing_deg_to_normal(deg: float) -> Vector2:
	var r: float = deg_to_rad(deg)
	return Vector2(sin(r), cos(r))


static func normal_to_facing_deg(n: Vector2) -> float:
	return fposmod(rad_to_deg(atan2(n.x, n.y)), 360.0)


## Basis whose local +Z points along the (xz) normal, +Y up.
static func basis_from_normal(n: Vector2) -> Basis:
	var z := Vector3(n.x, 0.0, n.y)
	if z.length_squared() < 1e-6:
		z = Vector3(0, 0, 1)
	z = z.normalized()
	var x: Vector3 = Vector3.UP.cross(z).normalized()
	return Basis(x, Vector3.UP, z)


## Ground height at xz. Tries world terrain APIs, a /root/Terrain node, then a physics ray down on
## layer 1 from y=400 (excluding `exclude` RIDs), else 0.0.
static func ground_y(world: Node, xz: Vector2, exclude: Array = []) -> float:
	# Map team DEM terrain (map_to_all_ground_height_and_poi.md): OsmCampusLoader.get_ground_height(Vector2).
	if ResourceLoader.exists(OSM_LOADER_PATH):
		var loader: Variant = load(OSM_LOADER_PATH)
		if loader is GDScript and _script_has_method(loader as GDScript, "get_ground_height"):
			var gh: Variant = (loader as GDScript).call(&"get_ground_height", xz)
			if (gh is float or gh is int) and is_finite(float(gh)):
				return float(gh)
	if world != null and is_instance_valid(world):
		for m: StringName in [&"get_terrain_height", &"get_ground_height", &"sample_height", &"get_height_at"]:
			if world.has_method(m):
				var v: Variant = world.call(m, xz)
				if v is float or v is int:
					return float(v)
		var terr: Node = world.get_node_or_null("/root/Terrain") if world.is_inside_tree() else null
		if terr != null:
			for m2: StringName in [&"get_terrain_height", &"get_height_at", &"sample_height"]:
				if terr.has_method(m2):
					var v2: Variant = terr.call(m2, xz)
					if v2 is float or v2 is int:
						return float(v2)
		if world is Node3D and world.is_inside_tree():
			var w3d: World3D = (world as Node3D).get_world_3d()
			if w3d != null:
				var space: PhysicsDirectSpaceState3D = w3d.direct_space_state
				if space != null:
					var q := PhysicsRayQueryParameters3D.create(Vector3(xz.x, 400.0, xz.y), Vector3(xz.x, -200.0, xz.y), 1)
					q.collide_with_areas = false
					var ex: Array[RID] = []
					for r: Variant in exclude:
						if r is RID:
							ex.append(r)
					q.exclude = ex
					var hit: Dictionary = space.intersect_ray(q)
					if not hit.is_empty():
						return float((hit["position"] as Vector3).y)
	return 0.0


# ------------------------------------------------------------------------------------------------
# OSM entrances
# ------------------------------------------------------------------------------------------------
## Buildings with entrances: Array of {name, short_code, center:Vector2, entrances:[{pos:Vector2, normal:Vector2, id}]}.
static func osm_buildings() -> Array:
	if _osm_loaded:
		return _osm_buildings
	_osm_loaded = true
	_osm_buildings = []
	if not FileAccess.file_exists(OSM_JSON_PATH):
		return _osm_buildings
	var txt: String = FileAccess.get_file_as_string(OSM_JSON_PATH)
	var root: Variant = JSON.parse_string(txt)
	if not (root is Dictionary):
		return _osm_buildings
	var blds: Variant = (root as Dictionary).get("buildings", [])
	if not (blds is Array):
		return _osm_buildings
	for b: Variant in blds:
		if not (b is Dictionary):
			continue
		var ents: Variant = b.get("entrances", [])
		if not (ents is Array) or (ents as Array).is_empty():
			continue
		var out_ents: Array = []
		for e: Variant in ents:
			if not (e is Dictionary):
				continue
			var p: Vector2 = _v2(e.get("pos_xz", null))
			var n: Vector2 = _v2(e.get("normal_xz", null))
			if n.length_squared() < 1e-6:
				continue
			out_ents.append({"pos": p, "normal": n.normalized(), "id": str(e.get("id", ""))})
		if out_ents.is_empty():
			continue
		_osm_buildings.append({
			"name": str(b.get("name", "")),
			"short_code": str(b.get("short_code", "")),
			"center": _v2(b.get("center_xz", null)),
			"entrances": out_ents,
		})
	return _osm_buildings


static func _v2(v: Variant) -> Vector2:
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	if v is Vector2:
		return v
	return Vector2.ZERO


static func _name_matches(bname: String, hint: String) -> bool:
	if hint.is_empty() or bname.is_empty():
		return false
	var a: String = bname.to_lower()
	var h: String = hint.to_lower()
	if a.contains(h) or h.contains(a):
		return true
	# first significant word match ("Wiley Dining Court (WDCT)" vs "Wiley Dining Court")
	var hw: PackedStringArray = h.replace("(", " ").replace(")", " ").split(" ", false)
	var matched: int = 0
	var significant: int = 0
	for w: String in hw:
		if w.length() < 3 or w in ["hall", "the", "and", "court", "halls"]:
			continue
		significant += 1
		if a.contains(w):
			matched += 1
	return significant > 0 and matched == significant


## Snap a lat/lon-derived point to the best OSM entrance.
## Prefers a building whose name matches `building_hint` within 250 m, else the nearest building with
## entrances whose center is within `max_radius` m. Entrances already in `used` (id -> true) are skipped
## when another one is free. Returns {pos:Vector2, normal:Vector2, building:String, id:String} or {}.
static func snap_to_entrance(xz: Vector2, building_hint: String = "", used: Dictionary = {}, max_radius: float = 90.0) -> Dictionary:
	var blds: Array = osm_buildings()
	if blds.is_empty():
		return {}
	var best_b: Dictionary = {}
	var best_d: float = INF
	if not building_hint.is_empty():
		for b: Dictionary in blds:
			if _name_matches(str(b["name"]), building_hint):
				var d: float = _nearest_entrance_dist(b, xz)
				if d < best_d and d < 250.0:
					best_d = d
					best_b = b
	if best_b.is_empty():
		for b2: Dictionary in blds:
			var d2: float = minf((b2["center"] as Vector2).distance_to(xz), _nearest_entrance_dist(b2, xz))
			if d2 < best_d and d2 < max_radius:
				best_d = d2
				best_b = b2
	if best_b.is_empty():
		return {}
	var ents: Array = (best_b["entrances"] as Array).duplicate()
	ents.sort_custom(func(a: Dictionary, c: Dictionary) -> bool:
		return (a["pos"] as Vector2).distance_squared_to(xz) < (c["pos"] as Vector2).distance_squared_to(xz))
	var pick: Dictionary = ents[0]
	for e: Dictionary in ents:
		if not used.has(str(e["id"])):
			pick = e
			break
	return {"pos": pick["pos"], "normal": pick["normal"], "building": best_b["name"], "id": str(pick["id"])}


static func _nearest_entrance_dist(b: Dictionary, xz: Vector2) -> float:
	var best: float = INF
	for e: Dictionary in b["entrances"]:
		best = minf(best, (e["pos"] as Vector2).distance_to(xz))
	return best


# ------------------------------------------------------------------------------------------------
# Players (ARCHITECTURE §4 / combat_to_all_player_api.md), all guarded
# ------------------------------------------------------------------------------------------------
static func players(any_node: Node) -> Array:
	var out: Array = []
	if any_node == null or not any_node.is_inside_tree():
		return out
	for p: Node in any_node.get_tree().get_nodes_in_group(&"player"):
		if p is Node3D and is_instance_valid(p):
			out.append(p)
	return out


static func player_count(any_node: Node) -> int:
	return maxi(1, players(any_node).size())


static func peer_of(p: Node) -> int:
	if p == null:
		return 0
	if "peer_id" in p:
		var v: int = int(p.get("peer_id"))
		if v > 0:
			return v
	var n: int = str(p.name).to_int()
	if n > 0:
		return n
	if p.is_inside_tree():
		return p.multiplayer.get_unique_id()
	return 1


static func life_state(p: Node) -> int:
	if p == null:
		return LIFE_DEAD
	if p.has_method(&"get_life_state"):
		return int(p.call(&"get_life_state"))
	if "life_state" in p:
		return int(p.get("life_state"))
	if "hp" in p and float(p.get("hp")) <= 0.0:
		return LIFE_DOWNED
	return LIFE_ALIVE


static func is_alive(p: Node) -> bool:
	if p == null or not is_instance_valid(p):
		return false
	if p.has_method(&"is_alive"):
		return bool(p.call(&"is_alive"))
	return life_state(p) == LIFE_ALIVE


static func is_dead(p: Node) -> bool:
	if p == null or not is_instance_valid(p):
		return false
	if p.has_method(&"is_dead"):
		return bool(p.call(&"is_dead"))
	return life_state(p) == LIFE_DEAD


static func find_player(any_node: Node, peer_id: int) -> Node:
	if any_node == null or not any_node.is_inside_tree():
		return null
	for p: Node in players(any_node):
		if peer_of(p) == peer_id:
			return p
	return null


static func local_peer_id(any_node: Node) -> int:
	if any_node == null or not any_node.is_inside_tree():
		return 1
	var net: Node = any_node.get_node_or_null("/root/Net")
	if net != null and net.has_method(&"local_peer_id"):
		var v: int = int(net.call(&"local_peer_id"))
		if v > 0:
			return v
	return any_node.multiplayer.get_unique_id()


static func is_local_player(p: Node) -> bool:
	if p == null or not is_instance_valid(p):
		return false
	if p.has_method(&"is_local"):
		return bool(p.call(&"is_local"))
	return peer_of(p) == local_peer_id(p)


static func local_player(any_node: Node) -> Node:
	var ps: Array = players(any_node)
	for p: Node in ps:
		if is_local_player(p):
			return p
	return null   # #31: never guess (a lone remote player on a dedicated host is not "local")


static func get_hp(p: Node) -> float:
	return float(p.get("hp")) if p != null and "hp" in p else 0.0


static func get_max_hp(p: Node) -> float:
	return float(p.get("max_hp")) if p != null and "max_hp" in p else 100.0


## Host-side heal with fallback (CONTRACT §4 heal station).
static func heal_player(p: Node, amount: float, overheal: float = 0.0) -> void:
	if p == null or amount <= 0.0:
		return
	if p.has_method(&"heal"):
		p.call(&"heal", amount, overheal)
	elif "hp" in p:
		var cap: float = get_max_hp(p) + overheal
		var hp: float = get_hp(p)
		if hp < cap:
			p.set("hp", minf(cap, hp + amount))


static func shield_player(p: Node, amount: float) -> void:
	if p == null or amount <= 0.0:
		return
	if p.has_method(&"add_shield"):
		p.call(&"add_shield", amount)
	elif "shield" in p:
		var mx: float = float(p.get("max_shield")) if "max_shield" in p else 100.0
		p.set("shield", minf(mx, float(p.get("shield")) + amount))


static func refill_ammo(p: Node) -> bool:
	if p == null:
		return false
	var rig: Node = null
	if p.has_method(&"get_weapon_rig"):
		rig = p.call(&"get_weapon_rig") as Node
	if rig == null:
		rig = p.get_node_or_null("WeaponRig")
	if rig == null:
		rig = p.find_child("WeaponRig", true, false)
	for target: Node in [rig, p]:
		if target == null:
			continue
		if target.has_method(&"refill_all_ammo"):
			target.call(&"refill_all_ammo")
			return true
		if target.has_method(&"refill_ammo"):
			target.call(&"refill_ammo", 1.0)
			return true
	return false


static func get_bb(p: Node) -> int:
	return int(p.get("boiler_bucks")) if p != null and "boiler_bucks" in p else 0


## Direct BB mutation fallback (used only when ShopService / Match are absent).
static func add_bb(p: Node, delta: int) -> void:
	if p == null or delta == 0:
		return
	if p.has_method(&"add_boiler_bucks"):
		p.call(&"add_boiler_bucks", delta)
	elif "boiler_bucks" in p:
		p.set("boiler_bucks", int(p.get("boiler_bucks")) + delta)


static func event_bus(any_node: Node) -> Node:
	if any_node == null or not any_node.is_inside_tree():
		return null
	return any_node.get_node_or_null("/root/EventBus")


static func emit_bus(any_node: Node, sig: StringName, args: Array) -> void:
	var bus: Node = event_bus(any_node)
	if bus != null and bus.has_signal(sig):
		bus.callv(&"emit_signal", [sig] + args)


static func audio(any_node: Node) -> Node:
	if any_node == null or not any_node.is_inside_tree() or bisect("noaudio"):
		return null
	return any_node.get_node_or_null("/root/AudioDirector")


static func play_sfx(any_node: Node, id: StringName, pos: Variant = null) -> void:
	var ad: Node = audio(any_node)
	if ad != null and ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", id, pos, {})


static func color_of(v: Variant, fallback: Color) -> Color:
	if v is Color:
		return v
	if v is String and not (v as String).is_empty():
		var s: String = v
		if Color.html_is_valid(s):
			return Color.html(s)
		return Color.from_string(s, fallback)
	return fallback


static func make_mat(c: Color, emission: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.75
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emission
	return m


static func add_box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, nm: String = "") -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	if not nm.is_empty():
		mi.name = nm
	parent.add_child(mi)
	return mi


static var _method_cache: Dictionary = {}


## Debug bisect toggles (env RESTSTOPS_BISECT=comma list, e.g. noaudio,nobus,nofront).
static func bisect(flag: String) -> bool:
	return OS.get_environment("RESTSTOPS_BISECT").split(",").has(flag)


## Drops static caches (called from RestStopSystem._exit_tree and after the mount).
static func clear_caches(osm_too: bool = true) -> void:
	if osm_too:
		_osm_buildings = []
		_osm_loaded = false
	_method_cache = {}
	_workbench_mat = null


# ------------------------------------------------------------------------------------------------
# Workbench screen: procedural circuit-board texture (grid, traces, chips, "MODS" header, scanlines).
# Generated once, cached statically (cleared by clear_caches), no SubViewport.
# ------------------------------------------------------------------------------------------------
static var _workbench_mat: StandardMaterial3D = null
const _GLYPHS: Dictionary = {
	"M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
	"O": ["01110", "10001", "10001", "10001", "10001", "10001", "01110"],
	"D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
	"S": ["01111", "10000", "10000", "01110", "00001", "00001", "11110"],
}


static func _fill_rect(img: Image, r: Rect2i, c: Color) -> void:
	var rr: Rect2i = r.intersection(Rect2i(0, 0, img.get_width(), img.get_height()))
	if rr.size.x > 0 and rr.size.y > 0:
		img.fill_rect(rr, c)


static func workbench_screen_image(w: int = 256, h: int = 128) -> Image:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var bg := Color(0.01, 0.07, 0.07)
	var grid := Color(0.03, 0.2, 0.19)
	var trace := Color(0.15, 0.95, 0.85)
	var pad := Color(0.95, 0.85, 0.45)
	img.fill(bg)
	for x: int in range(0, w, 16):
		_fill_rect(img, Rect2i(x, 28, 1, h - 28), grid)
	for y: int in range(28, h, 16):
		_fill_rect(img, Rect2i(0, y, w, 1), grid)
	# Header bar + "MODS" in a 5x7 bitmap font at 3x.
	_fill_rect(img, Rect2i(0, 0, w, 26), Color(0.04, 0.32, 0.3))
	_fill_rect(img, Rect2i(0, 26, w, 2), trace)
	var gx: int = 10
	for ch: String in ["M", "O", "D", "S"]:
		var rows: Array = _GLYPHS[ch]
		for ry: int in range(7):
			var row: String = rows[ry]
			for rx: int in range(5):
				if row[rx] == "1":
					_fill_rect(img, Rect2i(gx + rx * 3, 3 + ry * 3, 3, 3), Color(0.85, 1.0, 0.95))
		gx += 19
	# Status pips on the header's right.
	for i: int in range(5):
		_fill_rect(img, Rect2i(w - 70 + i * 12, 9, 8, 8), trace if i < 3 else Color(0.9, 0.3, 0.2))
	# Chips (dark packages with pins).
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var chips: Array = [Rect2i(36, 52, 40, 26), Rect2i(150, 44, 52, 34), Rect2i(96, 92, 34, 22), Rect2i(200, 94, 30, 20)]
	for r: Rect2i in chips:
		for px: int in range(r.position.x + 3, r.end.x - 2, 5):
			_fill_rect(img, Rect2i(px, r.position.y - 4, 2, 4), pad)
			_fill_rect(img, Rect2i(px, r.end.y, 2, 4), pad)
		_fill_rect(img, r, Color(0.05, 0.06, 0.07))
		_fill_rect(img, Rect2i(r.position.x + 3, r.position.y + 3, 4, 4), Color(0.2, 0.25, 0.25))
	# Traces: deterministic Manhattan walks on the 8 px lattice, ending in solder pads.
	for _t: int in range(22):
		var p := Vector2i(rng.randi_range(1, int(w / 8.0) - 2) * 8, rng.randi_range(5, int(h / 8.0) - 2) * 8)
		var horiz: bool = rng.randf() < 0.5
		for _s: int in range(rng.randi_range(2, 5)):
			var len_px: int = rng.randi_range(2, 7) * 8 * (1 if rng.randf() < 0.5 else -1)
			var q: Vector2i = p + (Vector2i(len_px, 0) if horiz else Vector2i(0, len_px))
			q = Vector2i(clampi(q.x, 4, w - 6), clampi(q.y, 34, h - 6))
			var a := Vector2i(mini(p.x, q.x), mini(p.y, q.y))
			var b := Vector2i(maxi(p.x, q.x), maxi(p.y, q.y))
			_fill_rect(img, Rect2i(a.x, a.y, b.x - a.x + 2, b.y - a.y + 2), trace)
			p = q
			horiz = not horiz
		_fill_rect(img, Rect2i(p.x - 2, p.y - 2, 6, 6), pad)
		_fill_rect(img, Rect2i(p.x, p.y, 2, 2), bg)
	# Scanlines.
	for y: int in range(0, h, 2):
		for x: int in range(w):
			img.set_pixel(x, y, img.get_pixel(x, y) * Color(0.78, 0.78, 0.78, 1.0))
	return img


static func workbench_screen_material() -> StandardMaterial3D:
	if _workbench_mat != null:
		return _workbench_mat
	var tex := ImageTexture.create_from_image(workbench_screen_image())
	var m := StandardMaterial3D.new()
	# Unshaded screen: the texture shows at its authored brightness (an emission texture at
	# energy 1.6 plus world glow blew it out to pure white).
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	m.albedo_color = Color(0.92, 0.92, 0.92)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_workbench_mat = m
	return m


## First stop-local XZ candidate whose world position (plus a 0.7 m cross) is outside every ground-level
## building footprint. Deterministic from OSM data; returns 0 when nothing is clear or no data is loaded.
static func first_clear_local(stop_xf: Transform3D, cands: Array, fps: Array) -> int:
	if fps.is_empty():
		return 0
	for i: int in range(cands.size()):
		var c: Vector2 = cands[i]
		var ok: bool = true
		for off: Vector2 in [Vector2.ZERO, Vector2(0.7, 0), Vector2(-0.7, 0), Vector2(0, 0.7), Vector2(0, -0.7)]:
			var wp: Vector3 = stop_xf * Vector3(c.x + off.x, 0.0, c.y + off.y)
			if _in_footprints(fps, Vector2(wp.x, wp.z)):
				ok = false
				break
		if ok:
			return i
	return 0


static func footprints_near(xz: Vector2, radius: float) -> Array:
	return _ground_footprints(_loader(), xz, radius)

## True if `scr` (or its bases) declares `method` (cached per script path).
static func _script_has_method(scr: GDScript, method: String) -> bool:
	var key: String = scr.resource_path + "::" + method
	if _method_cache.has(key):
		return bool(_method_cache[key])
	var found: bool = false
	for m: Dictionary in scr.get_script_method_list():
		if str(m.get("name", "")) == method:
			found = true
			break
	_method_cache[key] = found
	return found



# ------------------------------------------------------------------------------------------------
# Placement safety nets (footprint/road data from OsmCampusLoader; deterministic on every peer)
# ------------------------------------------------------------------------------------------------
const FACADE_LATS: Array = [-10.0, -8.0, -6.0, -4.0, -2.0, 0.0, 2.0, 4.0, 6.0, 8.0, 10.0]
const FACADE_PUSH_CAP: float = 8.0
const BUS_SNAP_RADIUS: float = 25.0
const BUS_CURB_OFFSET: float = 2.5
const NON_CARRIAGEWAY: Array = ["footway", "path", "cycleway", "pedestrian", "steps", "corridor", "bridleway", "track"]


static func _loader() -> GDScript:
	if not ResourceLoader.exists(OSM_LOADER_PATH):
		return null
	var s: Variant = load(OSM_LOADER_PATH)
	return s as GDScript if s is GDScript else null


static func _inside_building(loader: GDScript, p: Vector2, margin: float = 0.0) -> bool:
	if loader == null or not _script_has_method(loader, "is_point_inside_any_building"):
		return false
	return bool(loader.call(&"is_point_inside_any_building", p, margin))


static func _road_clearance(loader: GDScript, p: Vector2) -> float:
	if loader == null or not _script_has_method(loader, "distance_to_nearest_road_edge"):
		return INF
	var v: Variant = loader.call(&"distance_to_nearest_road_edge", p, 30.0)
	return float(v) if (v is float or v is int) else INF


## Ground-level footprints (min_height_m < 2.5: skybridges/canopies are walkable underneath) near xz.
static func _ground_footprints(loader: GDScript, xz: Vector2, radius: float) -> Array:
	var out: Array = []
	if loader == null or not _script_has_method(loader, "get_chunks_in_radius") or not _script_has_method(loader, "get_chunk_data"):
		return out
	var seen: Dictionary = {}
	var area := Rect2(xz - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	for ch: Variant in loader.call(&"get_chunks_in_radius", xz, radius):
		var cd: Variant = loader.call(&"get_chunk_data", ch)
		if not (cd is Dictionary):
			continue
		for key: String in ["buildings", "nearby_buildings"]:
			var arr: Variant = (cd as Dictionary).get(key, [])
			if not (arr is Array):
				continue
			for b: Variant in arr:
				if not (b is Dictionary):
					continue
				var bd: Dictionary = b
				var bid: String = str(bd.get("id", ""))
				if seen.has(bid):
					continue
				seen[bid] = true
				if float(bd.get("min_height_m", 0.0)) >= 2.5:
					continue
				var ring: Variant = bd.get("outer_ring", null)
				if not (ring is PackedVector2Array) or (ring as PackedVector2Array).size() < 3:
					continue
				var bb: Variant = bd.get("aabb_xz", null)
				if bb is Rect2 and not (bb as Rect2).intersects(area):
					continue
				out.append(bd)
	return out


static func _in_footprints(fps: Array, p: Vector2) -> bool:
	for bd: Dictionary in fps:
		var bb: Variant = bd.get("aabb_xz", null)
		if bb is Rect2 and not (bb as Rect2).has_point(p):
			continue
		if Geometry2D.is_point_in_polygon(p, bd["outer_ring"]):
			var in_hole: bool = false
			var holes: Variant = bd.get("hole_rings", [])
			if holes is Array:
				for h: Variant in holes:
					if h is PackedVector2Array and (h as PackedVector2Array).size() >= 3 and Geometry2D.is_point_in_polygon(p, h):
						in_hole = true
						break
			if not in_hole:
				return true
	return false


## Largest wall protrusion (m) in front of a storefront origin: for lateral offsets ±10 m, march out
## along the outward normal while the point is inside a ground-level building footprint. 0 if nothing is buried.
static func facade_push(pos: Vector2, n: Vector2) -> float:
	var loader: GDScript = _loader()
	var fps: Array = _ground_footprints(loader, pos, 24.0)
	if fps.is_empty():
		return 0.0
	var nn: Vector2 = n.normalized() if n.length_squared() > 1e-6 else Vector2(0, 1)
	var lat: Vector2 = Vector2(-nn.y, nn.x)
	var push: float = 0.0
	for l: float in FACADE_LATS:
		var d: float = 0.25
		var last: float = -1.0
		while d <= FACADE_PUSH_CAP + 0.25:
			if _in_footprints(fps, pos + lat * l + nn * d):
				last = d
				d += 0.25
			else:
				break
		if last > 0.0:
			push = maxf(push, last + 0.5)
	return minf(push, FACADE_PUSH_CAP)


## Bus stop placement: nearest carriageway edge within 25 m of the default anchor, offset 2.5 m off the
## curb toward the stop; never on a carriageway or inside a footprint. Else local (±8,0,12) on a clear
## side. Returns {pos:Vector2 (world xz), toward_road:Vector2 (unit, bus parks along the curb), on_road:bool, method}.
static func snap_bus(stop_pos: Vector2, n: Vector2, default_local: Vector2) -> Dictionary:
	var nn: Vector2 = n.normalized() if n.length_squared() > 1e-6 else Vector2(0, 1)
	var lat: Vector2 = Vector2(-nn.y, nn.x)
	var to_world := func(l: Vector2) -> Vector2: return stop_pos + lat * l.x + nn * l.y
	var anchor: Vector2 = to_world.call(default_local)
	var loader: GDScript = _loader()
	if loader != null and _script_has_method(loader, "get_all_roads"):
		var roads: Variant = loader.call(&"get_all_roads")
		var cands: Array = []
		if roads is Array:
			for r: Variant in roads:
				if not (r is Dictionary):
					continue
				var rd: Dictionary = r
				if NON_CARRIAGEWAY.has(str(rd.get("highway", ""))) or int(rd.get("layer", 0)) != 0 \
						or bool(rd.get("bridge", false)) or not str(rd.get("tunnel", "")).is_empty():
					continue
				var bb: Variant = rd.get("aabb_xz", null)
				if bb is Rect2 and not (bb as Rect2).grow(BUS_SNAP_RADIUS + 10.0).has_point(anchor):
					continue
				var pts: Variant = rd.get("points", null)
				if not (pts is PackedVector2Array) or (pts as PackedVector2Array).size() < 2:
					continue
				var pa: PackedVector2Array = pts
				var half_w: float = 0.5 * float(rd.get("width_m", 6.0))
				for i: int in pa.size() - 1:
					var q: Vector2 = Geometry2D.get_closest_point_to_segment(anchor, pa[i], pa[i + 1])
					var edge_d: float = q.distance_to(anchor) - half_w
					if edge_d <= BUS_SNAP_RADIUS:
						var t: Vector2 = (pa[i + 1] - pa[i]).normalized()
						cands.append({"d": edge_d, "q": q, "t": t, "hw": half_w})
		cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["d"]) < float(b["d"]))
		for c: Dictionary in cands:
			var t2: Vector2 = c["t"]
			var s: Vector2 = Vector2(-t2.y, t2.x)
			if s.dot(stop_pos - (c["q"] as Vector2)) < 0.0:
				s = -s
			var p: Vector2 = (c["q"] as Vector2) + s * (float(c["hw"]) + BUS_CURB_OFFSET)
			var local_z: float = (p - stop_pos).dot(nn)
			if local_z < 4.0 or p.distance_to(stop_pos) > 40.0:
				continue
			if _road_clearance(loader, p) < 1.5 or _inside_building(loader, p, 1.0):
				continue
			return {"pos": p, "toward_road": -s, "on_road": true, "method": "road_snap"}
	for side: float in [signf(default_local.x) if default_local.x != 0.0 else 1.0, -signf(default_local.x) if default_local.x != 0.0 else -1.0]:
		var p2: Vector2 = to_world.call(Vector2(8.0 * side, default_local.y))
		if _road_clearance(loader, p2) >= 1.5 and not _inside_building(loader, p2, 1.0):
			return {"pos": p2, "toward_road": nn, "on_road": false, "method": "side_%+d" % int(side)}
	return {"pos": anchor, "toward_road": nn, "on_road": false, "method": "default"}
