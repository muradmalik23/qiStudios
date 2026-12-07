extends Node3D
## RestStop — one dining-hall / brand rest stop (CONTRACT §2/§4). Node3D at the building entrance on the
## ground; local +Z = outward from the building (street/patio), facade on z=0, interior −Z.
## Children: Storefront, OccupationNode, SafeZone, HealStation, Clerk, Workbench, BusStop, Respawn, MapIcon
## (+ Shutters for Chick-fil-A Sundays). States: occupied → capturing → open ⇄ raided → occupied (lost);
## closed = captured Chick-fil-A on an in-game Sunday. Host-authoritative; synced by RestStopSystem RPCs.

const RestStopGeo := preload("res://gameplay/reststops/RestStopGeo.gd")
const RestStopInteractable := preload("res://gameplay/reststops/RestStopInteractable.gd")
const SafeZoneScript := preload("res://gameplay/reststops/SafeZone.gd")
const HealStationScript := preload("res://gameplay/reststops/HealStation.gd")
const ClerkScript := preload("res://gameplay/reststops/ClerkNPC.gd")
const OccupationScript := preload("res://gameplay/reststops/OccupationNode.gd")
const REGISTRY_PATH: String = "res://gameplay/reststops/storefronts/StorefrontRegistry.gd"
const BUS_PROP_PATH: String = "res://gameplay/reststops/storefronts/BusStopProp.gd"
const BUS_CURB_PARK_Z: float = 4.0
const CITYBUS_SCENE: String = "res://entities/vehicles/CityBus.tscn"
const SHOP_MENU_PATH: String = "res://ui/shop/ShopMenu.gd"

const HACK_TIME: float = 6.0
const RECAPTURE_HACK_TIME: float = 3.0
const DEFEND_TIME: float = 75.0
const DEFEND_TIME_SOLO: float = 60.0
const CAPTURE_ABANDON_RADIUS: float = 40.0
const CAPTURE_ABANDON_SEC: float = 12.0
const SAFE_RADIUS: float = 20.0
const STOREFRONT_CULL_DIST: float = 300.0
const WAVE_SIZES: Array = [8, 14, 20, 26, 32]
const RESPAWN_COST: int = 750
## Sign keep-out cone (polish round): none of our props stands in stop-local |x|<=6, 0<=z<=10, in
## front of the main sign / menu board. Capture terminal and respawn kiosk go to the patio edges.
const SIGN_CONE_HALF_X: float = 6.0
const SIGN_CONE_Z_MAX: float = 10.0
const SIGN_CONE_CLEAR_X: float = 6.6
const EDGE_PROP_X: float = 9.5
const EDGE_PROP_Z: float = 8.0
const EDGE_FACE_TARGET := Vector2(0.0, 16.0)   # edge props turn toward the walkway in front of the patio
const PURDUE_GOLD := Color(0.812, 0.725, 0.569)
const MOBILE_ORDER_DEFAULT: int = 50

signal state_changed(stop_id: StringName, state: StringName)

var stop_id: StringName = &""
var data: Dictionary = {}
var state: StringName = &"occupied"
var capture_progress: float = 0.0
var hunger: float = 0.0
var system: Node = null
var display_name: String = "Rest Stop"
var short_name: String = "Stop"
var anchors: Dictionary = {}
var icon_height: float = 8.0
var recapture: bool = false          # true after a lost raid → 3 s hack, no defend wave
var defend_duration: float = 0.0
var defend_elapsed: float = 0.0
var raid_time_left: float = 0.0       # mirrored for HUD/prompt (HungerDirector authoritative on host)

var storefront: Node3D = null
var occupation: Node3D = null
var safe_zone: Area3D = null
var heal_station: Node3D = null
var clerk: Node3D = null
var workbench: Node3D = null
var bus_stop: Node3D = null
var respawn: Marker3D = null
var map_icon: Label3D = null
var shutters: Node3D = null
var city_bus: Node3D = null

var _abandon: float = 0.0
var _sync_acc: float = 0.0
var _raid_sync_acc: float = 0.0
var _sunday_acc: float = 0.0
var _cull_acc: float = 0.0
var _ground_checks: Array = [1.0, 3.0, 8.0, 20.0]
var _age: float = 0.0
var _last_synced_progress: float = -1.0
var _culled: bool = false


func setup(p_system: Node, p_data: Dictionary) -> void:
	system = p_system
	data = p_data
	stop_id = StringName(str(p_data.get("id", name)))
	display_name = str(p_data.get("display_name", p_data.get("name", str(stop_id))))
	short_name = str(p_data.get("short_name", display_name))
	var init_state: String = str(p_data.get("initial_state", "occupied"))
	state = StringName(init_state) if init_state in ["occupied", "open"] else &"occupied"


func _ready() -> void:
	add_to_group(&"rest_stop")
	add_to_group(&"map_marker")
	_update_marker_meta()


# ------------------------------------------------------------------------------------------------
# Build (called by the mount after the node is in the tree and positioned)
# ------------------------------------------------------------------------------------------------
func build_parts() -> void:
	storefront = Node3D.new()
	storefront.name = "Storefront"
	add_child(storefront)
	anchors = _build_storefront()
	icon_height = float(anchors.get("icon_height", 8.0))

	occupation = Node3D.new()
	occupation.set_script(OccupationScript)
	occupation.name = "OccupationNode"
	occupation.set("stop", self)
	add_child(occupation)
	occupation.transform = _anchor(&"terminal", Transform3D(Basis(), Vector3(-5.5, 0, 8.0)))

	safe_zone = Area3D.new()
	safe_zone.set_script(SafeZoneScript)
	safe_zone.name = "SafeZone"
	safe_zone.set("stop", self)
	add_child(safe_zone)
	safe_zone.position = Vector3(0, 0, 6.0)

	heal_station = Node3D.new()
	heal_station.set_script(HealStationScript)
	heal_station.name = "HealStation"
	var heal_cfg: Dictionary = data.get("heal", {}) if data.get("heal", {}) is Dictionary else {}
	heal_station.call(&"configure", self, heal_cfg)
	add_child(heal_station)
	heal_station.transform = _anchor(&"heal", Transform3D(Basis(), Vector3(3.5, 0, 5.0)))

	clerk = Node3D.new()
	clerk.set_script(ClerkScript)
	clerk.name = "Clerk"
	clerk.call(&"configure", self, data)
	add_child(clerk)
	clerk.transform = _anchor(&"clerk", Transform3D(Basis(), Vector3(0, 0, 3.0)))

	workbench = Node3D.new()
	workbench.set_script(RestStopInteractable)
	workbench.name = "Workbench"
	workbench.call(&"setup", self, &"workbench", "Circuit Workbench (mods)", Vector3(2.0, 2.0, 2.2), Vector3(0, 1.0, 0.4))
	add_child(workbench)
	workbench.transform = _anchor(&"workbench", Transform3D(Basis(), Vector3(-3.5, 0, 5.0)))
	_build_workbench_visual(workbench)

	bus_stop = Node3D.new()
	bus_stop.set_script(RestStopInteractable)
	bus_stop.name = "BusStop"
	bus_stop.call(&"setup", self, &"bus", "CityBus", Vector3(2.0, 2.6, 2.0), Vector3(0, 1.3, 0))
	add_child(bus_stop)
	bus_stop.transform = _anchor(&"bus", Transform3D(Basis(), Vector3(7.0, 0, 12.0)))
	var bus_on_road: bool = _snap_bus_stop()
	_build_bus_visual(bus_stop)
	if city_bus != null and bus_on_road:
		# Snapped: the shelter is 2.5 m off the curb; park the bus against the curb on the carriageway.
		city_bus.position = Vector3(0, 0, BUS_CURB_PARK_Z)

	respawn = Marker3D.new()
	respawn.name = "Respawn"
	respawn.add_to_group(&"respawn_point")
	respawn.set_meta(&"stop_id", stop_id)
	add_child(respawn)
	respawn.transform = _anchor(&"respawn", Transform3D(Basis(), Vector3(0, 0, 10.0)))
	var rk := Node3D.new()
	rk.set_script(RestStopInteractable)
	rk.name = "RespawnKiosk"
	rk.call(&"setup", self, &"respawn", "Respawn beacon", Vector3(1.4, 2.4, 1.4), Vector3(0, 1.2, 0))
	respawn.add_child(rk)
	_build_respawn_visual(rk)
	_layout_props(bus_on_road)

	if bool(data.get("closed_sundays", false)):
		_build_shutters()

	map_icon = Label3D.new()
	map_icon.name = "MapIcon"
	map_icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	map_icon.no_depth_test = true
	map_icon.fixed_size = false
	map_icon.pixel_size = 0.02
	map_icon.font_size = 64
	map_icon.outline_size = 16
	map_icon.visibility_range_end = 900.0
	# Long-range wayfinding marker only: fades out inside ~35 m so it never sits on top of the facade
	# (the near-field status lives on the capture terminal's small label).
	map_icon.visibility_range_begin = 35.0
	map_icon.visibility_range_begin_margin = 8.0
	map_icon.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	map_icon.position = Vector3(0, icon_height + 2.5, 2.0)
	add_child(map_icon)
	apply_state(state, capture_progress, false)


func _anchor(key: StringName, fallback: Transform3D) -> Transform3D:
	var v: Variant = anchors.get(key, anchors.get(str(key), null))
	if v is Transform3D:
		return v
	if v is Vector3:
		return Transform3D(Basis(), v)
	return fallback


## Mount-time bus stop snap (RestStopGeo.snap_bus, deterministic from OSM data on every peer).
## Returns true when snapped beside a road (the bus stop's local +Z then points at the carriageway).
## Polish round: enforce the sign keep-out cone. Terminal → patio edge at −X, respawn kiosk → +X (both
## turned toward the walkway); heal / workbench / unsnapped bus stop are pushed sideways out of the cone.
## Every move is checked against ground-level OSM footprints (deterministic on every peer).
func _layout_props(bus_on_road: bool) -> void:
	var stop_xf: Transform3D = global_transform if is_inside_tree() else transform
	var fps: Array = RestStopGeo.footprints_near(Vector2(stop_xf.origin.x, stop_xf.origin.z), 32.0)
	var rk: Node3D = respawn.get_node_or_null(^"RespawnKiosk") as Node3D if respawn != null else null
	var t_slot: Vector2 = _edge_slot(-1.0, stop_xf, fps)
	var k_slot: Vector2 = _edge_slot(1.0, stop_xf, fps)
	if occupation != null:
		occupation.transform = Transform3D(_face_walkway(t_slot), Vector3(t_slot.x, 0.0, t_slot.y))
	if rk != null:
		rk.transform = respawn.transform.affine_inverse() * Transform3D(_face_walkway(k_slot), Vector3(k_slot.x, 0.0, k_slot.y))
	for pair: Array in [[heal_station, -1.0], [workbench, 1.0], [bus_stop if not bus_on_road else null, 1.0]]:
		var n: Node3D = pair[0]
		if n == null or not _in_sign_cone(Vector2(n.position.x, n.position.z)):
			continue
		var side: float = signf(n.position.x) if absf(n.position.x) > 0.05 else float(pair[1])
		# z >= 7: dining-court signature decor (smoker / wheel / kiosk / phone box) sits at about (±6.5, 0, 2.8)
		var z: float = maxf(n.position.z, 7.0)
		var cands: Array = [Vector2(side * SIGN_CONE_CLEAR_X, z), Vector2(side * SIGN_CONE_CLEAR_X, z + 2.5),
			Vector2(-side * SIGN_CONE_CLEAR_X, z)]
		var c: Vector2 = cands[RestStopGeo.first_clear_local(stop_xf, cands, fps)]
		n.position = Vector3(c.x, n.position.y, c.y)


func _in_sign_cone(p: Vector2) -> bool:
	return absf(p.x) < SIGN_CONE_HALF_X and p.y >= 0.0 and p.y <= SIGN_CONE_Z_MAX


func _edge_slot(side: float, stop_xf: Transform3D, fps: Array) -> Vector2:
	var cands: Array = [Vector2(side * EDGE_PROP_X, EDGE_PROP_Z), Vector2(side * EDGE_PROP_X, EDGE_PROP_Z + 3.0),
		Vector2(side * 7.5, 12.0), Vector2(side * EDGE_PROP_X, EDGE_PROP_Z - 2.5), Vector2(side * 7.0, 13.5)]
	return cands[RestStopGeo.first_clear_local(stop_xf, cands, fps)]


func _face_walkway(p: Vector2) -> Basis:
	var d: Vector2 = EDGE_FACE_TARGET - p
	return Basis(Vector3.UP, atan2(d.x, d.y))


func _snap_bus_stop() -> bool:
	if bus_stop == null:
		return false
	var stop_xf: Transform3D = global_transform if is_inside_tree() else transform
	var fwd3: Vector3 = stop_xf.basis.z
	var n := Vector2(fwd3.x, fwd3.z)
	var o := Vector2(stop_xf.origin.x, stop_xf.origin.z)
	var dl := Vector2(bus_stop.transform.origin.x, bus_stop.transform.origin.z)
	var res: Dictionary = RestStopGeo.snap_bus(o, n, dl)
	var p: Vector2 = res["pos"]
	var world: Node = system.get("world") if system != null and "world" in system else null
	var y: float = RestStopGeo.ground_y(world, p)
	if absf(y - stop_xf.origin.y) > 6.0:
		y = stop_xf.origin.y
	var face: Vector2 = res["toward_road"]
	var b: Basis = RestStopGeo.basis_from_normal(face) if bool(res.get("on_road", false)) else stop_xf.basis
	var wxf := Transform3D(b, Vector3(p.x, y, p.y))
	bus_stop.transform = stop_xf.affine_inverse() * wxf
	bus_stop.set_meta(&"bus_snap", str(res.get("method", "")))
	return bool(res.get("on_road", false))

func _build_storefront() -> Dictionary:
	if ResourceLoader.exists(REGISTRY_PATH) and not RestStopGeo.bisect("nofront"):
		var reg: Variant = load(REGISTRY_PATH)
		if reg is GDScript and (reg as GDScript).can_instantiate():
			var res: Variant = (reg as GDScript).call(&"build_for", storefront, data)
			if res is Dictionary:
				_bisect_strip(storefront)
				return res
	_build_placeholder_storefront()
	return {}


## Debug-only (RESTSTOPS_BISECT env): strip classes of storefront nodes to isolate exit crashes.
func _bisect_strip(n: Node) -> void:
	for c: Node in n.get_children():
		var kill: bool = (c is Label3D and RestStopGeo.bisect("nolabel")) \
			or (c is MultiMeshInstance3D and RestStopGeo.bisect("nomm")) \
			or (c is Light3D and RestStopGeo.bisect("nolight")) \
			or (c is CollisionObject3D and RestStopGeo.bisect("nocol"))
		if kill:
			n.remove_child(c)
			c.free()
		else:
			_bisect_strip(c)


func _build_placeholder_storefront() -> void:
	var signage: Dictionary = data.get("signage", {}) if data.get("signage", {}) is Dictionary else {}
	var cols: Dictionary = signage.get("colors", {}) if signage.get("colors", {}) is Dictionary else {}
	var primary: Color = RestStopGeo.color_of(cols.get("primary", ""), Color(0.81, 0.73, 0.57))
	var accent: Color = RestStopGeo.color_of(cols.get("accent", ""), Color(1, 1, 1))
	RestStopGeo.add_box(storefront, Vector3(8.0, 0.8, 0.3), Vector3(0, 4.2, 0.2), RestStopGeo.make_mat(primary, 0.6), "SignBoard")
	RestStopGeo.add_box(storefront, Vector3(3.0, 1.0, 0.8), Vector3(0, 0.5, 4.0), RestStopGeo.make_mat(primary.darkened(0.3)), "Counter")
	var lbl := Label3D.new()
	lbl.name = "Title"
	lbl.text = str(signage.get("title", display_name))
	lbl.pixel_size = 0.012
	lbl.font_size = 64
	lbl.modulate = accent
	lbl.outline_size = 8
	lbl.position = Vector3(0, 4.2, 0.4)
	storefront.add_child(lbl)


func _build_workbench_visual(parent: Node3D) -> void:
	var v := Node3D.new()
	v.name = "Visual"
	parent.add_child(v)
	RestStopGeo.add_box(v, Vector3(1.6, 0.08, 0.8), Vector3(0, 0.95, 0), RestStopGeo.make_mat(Color(0.35, 0.3, 0.25)), "Top")
	RestStopGeo.add_box(v, Vector3(1.5, 0.9, 0.7), Vector3(0, 0.45, 0), RestStopGeo.make_mat(Color(0.2, 0.2, 0.23)), "Base")
	RestStopGeo.add_box(v, Vector3(1.3, 0.7, 0.06), Vector3(0, 1.4, -0.33), RestStopGeo.make_mat(Color(0.08, 0.09, 0.1)), "Bezel")
	var scr := MeshInstance3D.new()
	scr.name = "CircuitPanel"
	var qm := QuadMesh.new()
	qm.size = Vector2(1.2, 0.6)
	scr.mesh = qm
	scr.material_override = RestStopGeo.workbench_screen_material()
	scr.position = Vector3(0, 1.4, -0.296)
	v.add_child(scr)
	var l := Label3D.new()
	l.text = "CIRCUIT WORKBENCH"
	l.pixel_size = 0.004
	l.font_size = 48
	l.outline_size = 8
	l.modulate = Color(0.4, 1.0, 0.9)
	l.position = Vector3(0, 1.85, -0.3)
	v.add_child(l)


func _build_bus_visual(parent: Node3D) -> void:
	var built: bool = false
	if ResourceLoader.exists(BUS_PROP_PATH):
		var bp: Variant = load(BUS_PROP_PATH)
		if bp is GDScript and (bp as GDScript).can_instantiate():
			var r: Variant = (bp as GDScript).call(&"build", parent, data)
			built = r is Node
	if not built:
		var v := Node3D.new()
		v.name = "Visual"
		parent.add_child(v)
		RestStopGeo.add_box(v, Vector3(0.1, 2.8, 0.1), Vector3(0, 1.4, 0), RestStopGeo.make_mat(Color(0.6, 0.6, 0.62)), "Pole")
		RestStopGeo.add_box(v, Vector3(0.7, 0.5, 0.04), Vector3(0, 2.6, 0), RestStopGeo.make_mat(Color(0.95, 0.75, 0.1), 0.8), "Sign")
		var l := Label3D.new()
		l.text = "CITYBUS"
		l.pixel_size = 0.004
		l.font_size = 40
		l.modulate = Color(0.05, 0.05, 0.05)
		l.position = Vector3(0, 2.6, 0.03)
		v.add_child(l)
	if ResourceLoader.exists(CITYBUS_SCENE) and not RestStopGeo.bisect("nobus"):
		var ps: Variant = load(CITYBUS_SCENE)
		if ps is PackedScene:
			var inst: Node = (ps as PackedScene).instantiate()
			if inst is Node3D:
				city_bus = inst
				city_bus.name = "ParkedBus"
				var col: Node = city_bus.get_node_or_null("Collision")
				if col != null:
					col.free()
				parent.add_child(city_bus)
				# Parked along the curb, length along local X, 3.5 m further out toward the street.
				city_bus.transform = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0, 0, 3.5))
				city_bus.visible = false
			elif inst != null:
				inst.free()


func _build_respawn_visual(parent: Node3D) -> void:
	var v := Node3D.new()
	v.name = "Visual"
	parent.add_child(v)
	# Respawn kiosk (polish round): navy plinth + slim pillar carrying a gold-framed sign with a glowing
	# cyan cross on both faces, a cyan beacon on top and a cyan base ring — distinct from the hack terminal.
	var navy := RestStopGeo.make_mat(Color(0.06, 0.09, 0.18))
	var gold := RestStopGeo.make_mat(PURDUE_GOLD)
	gold.metallic = 0.7
	gold.roughness = 0.35
	var cyan := RestStopGeo.make_mat(Color(0.2, 0.95, 1.0), 3.0)
	RestStopGeo.add_box(v, Vector3(0.8, 0.1, 0.8), Vector3(0, 0.05, 0), navy, "Plinth")
	RestStopGeo.add_box(v, Vector3(0.24, 1.3, 0.24), Vector3(0, 0.75, 0), navy, "Post")
	RestStopGeo.add_box(v, Vector3(0.3, 0.05, 0.3), Vector3(0, 0.4, 0), gold, "Trim")
	var sign_root := Node3D.new()
	sign_root.name = "Sign"
	sign_root.position = Vector3(0, 1.75, 0)
	v.add_child(sign_root)
	RestStopGeo.add_box(sign_root, Vector3(0.82, 0.82, 0.08), Vector3.ZERO, RestStopGeo.make_mat(Color(0.03, 0.05, 0.1)), "Panel")
	for f: Array in [[Vector3(0.96, 0.07, 0.12), Vector3(0, 0.445, 0)], [Vector3(0.96, 0.07, 0.12), Vector3(0, -0.445, 0)],
			[Vector3(0.07, 0.96, 0.12), Vector3(0.445, 0, 0)], [Vector3(0.07, 0.96, 0.12), Vector3(-0.445, 0, 0)]]:
		RestStopGeo.add_box(sign_root, f[0], f[1], gold, "Frame")
	for zf: float in [0.045, -0.045]:
		RestStopGeo.add_box(sign_root, Vector3(0.56, 0.16, 0.02), Vector3(0, 0, zf), cyan, "CrossH")
		RestStopGeo.add_box(sign_root, Vector3(0.16, 0.56, 0.02), Vector3(0, 0, zf), cyan, "CrossV")
	RestStopGeo.add_box(v, Vector3(0.2, 0.2, 0.2), Vector3(0, 2.32, 0), cyan, "Beacon")
	var ring := MeshInstance3D.new()
	ring.name = "BaseRing"
	var tm := TorusMesh.new()
	tm.inner_radius = 0.5
	tm.outer_radius = 0.58
	tm.rings = 24
	tm.ring_segments = 6
	ring.mesh = tm
	ring.material_override = cyan
	ring.position = Vector3(0, 0.025, 0)
	ring.scale = Vector3(1, 0.35, 1)
	v.add_child(ring)


func _build_shutters() -> void:
	shutters = Node3D.new()
	shutters.name = "Shutters"
	add_child(shutters)
	var m := RestStopGeo.make_mat(Color(0.55, 0.57, 0.6))
	m.metallic = 0.6
	for i: int in range(8):
		RestStopGeo.add_box(shutters, Vector3(9.0, 0.4, 0.06), Vector3(0, 0.2 + i * 0.42, 0.7), m, "Slat%d" % i)
	# Counter-side shutter in front of the clerk
	var cpos: Vector3 = _anchor(&"counter", Transform3D(Basis(), Vector3(0, 0, 4.0))).origin
	for j: int in range(3):
		RestStopGeo.add_box(shutters, Vector3(3.6, 0.4, 0.06), cpos + Vector3(0, 1.1 + j * 0.42, 0.55), m, "CounterSlat%d" % j)
	var sign := Label3D.new()
	sign.text = "CLOSED SUNDAYS"
	sign.pixel_size = 0.008
	sign.font_size = 64
	sign.outline_size = 10
	sign.modulate = Color(1, 0.9, 0.85)
	sign.position = Vector3(0, 2.0, 0.76)
	shutters.add_child(sign)
	shutters.visible = false


# ------------------------------------------------------------------------------------------------
# Queries (CONTRACT §4)
# ------------------------------------------------------------------------------------------------
func is_open() -> bool:
	return state == &"open" or state == &"raided"


func is_captured() -> bool:
	return state == &"open" or state == &"raided" or state == &"closed"


func is_shop_available() -> bool:
	return state == &"open" or state == &"raided"


## Safe while open or closed (captured). NOT while raided: robots are actively retaking it.
func is_point_safe(pos: Vector3) -> bool:
	if not (state == &"open" or state == &"closed"):
		return false
	var c: Vector3 = safe_zone.global_position if safe_zone != null else global_position
	return Vector2(pos.x - c.x, pos.z - c.z).length() <= SAFE_RADIUS


func get_respawn_transform() -> Transform3D:
	var t: Transform3D = respawn.global_transform if respawn != null and respawn.is_inside_tree() else global_transform
	# Player forward is −Z; face outward toward the street.
	var out_dir: Vector3 = global_transform.basis.z
	out_dir.y = 0.0
	if out_dir.length_squared() < 1e-6:
		out_dir = Vector3(0, 0, 1)
	var b := Basis.looking_at(out_dir.normalized(), Vector3.UP)
	return Transform3D(b, t.origin + Vector3(0, 0.1, 0))


func get_bus_transform() -> Transform3D:
	var t: Transform3D = bus_stop.global_transform if bus_stop != null and bus_stop.is_inside_tree() else global_transform
	var out_dir: Vector3 = global_transform.basis.z
	out_dir.y = 0.0
	var b := Basis.looking_at(out_dir.normalized() if out_dir.length_squared() > 1e-6 else Vector3(0, 0, 1), Vector3.UP)
	return Transform3D(b, t.origin + global_transform.basis.x * 1.5 + Vector3(0, 0.1, 0))


func hack_time() -> float:
	return RECAPTURE_HACK_TIME if recapture else HACK_TIME


func get_queue_sec() -> float:
	return float(data.get("queue_sec", 0.0))


func get_mobile_order_bb() -> int:
	return int(data.get("mobile_order_bb", MOBILE_ORDER_DEFAULT))


func get_color() -> Color:
	var signage: Dictionary = data.get("signage", {}) if data.get("signage", {}) is Dictionary else {}
	var cols: Dictionary = signage.get("colors", {}) if signage.get("colors", {}) is Dictionary else {}
	return RestStopGeo.color_of(cols.get("primary", ""), Color(0.81, 0.73, 0.57))


func get_safe_center() -> Vector3:
	return safe_zone.global_position if safe_zone != null and safe_zone.is_inside_tree() else global_position


# ------------------------------------------------------------------------------------------------
# State (host mutates; all peers apply)
# ------------------------------------------------------------------------------------------------
func host_set_state(new_state: StringName, progress: float = 0.0) -> void:
	if not multiplayer.is_server():
		return
	if new_state == &"open" or new_state == &"occupied":
		progress = 0.0
	apply_state(new_state, progress, true)
	if system != null and system.has_method(&"host_broadcast_state") and not RestStopGeo.bisect("nobcast"):
		system.call(&"host_broadcast_state", self)


## All peers. `announce_local` = play cosmetic transition reactions (barks, sfx).
func apply_state(new_state: StringName, progress: float, announce_local: bool = true) -> void:
	var old: StringName = state
	state = new_state
	capture_progress = progress
	if old != new_state:
		if occupation != null and occupation.has_method(&"host_cancel_all") and new_state != &"occupied":
			occupation.call(&"host_cancel_all")
		if new_state == &"open" or new_state == &"occupied":
			hunger = 0.0 if new_state == &"occupied" or old != &"raided" else hunger
		if announce_local and clerk != null and not RestStopGeo.bisect("noclerk"):
			if new_state == &"open" and (old == &"capturing" or old == &"occupied"):
				clerk.call(&"reset_bark_cooldown")
				clerk.call(&"wave")
				clerk.call(&"bark", &"captured")
			elif new_state == &"raided":
				clerk.call(&"reset_bark_cooldown")
				clerk.call(&"bark", &"raid")
			elif new_state == &"closed":
				clerk.call(&"reset_bark_cooldown")
				clerk.call(&"bark", &"idle")
		if announce_local:
			RestStopGeo.play_sfx(self, StringName("reststop_" + str(new_state)), global_position)
		state_changed.emit(stop_id, new_state)
		if system != null and system.has_method(&"_on_stop_state_applied"):
			system.call(&"_on_stop_state_applied", self, old, new_state)
	if not RestStopGeo.bisect("novis"):
		_refresh_visuals()


func _refresh_visuals() -> void:
	if shutters != null:
		shutters.visible = state == &"closed"
	if city_bus != null:
		city_bus.visible = is_open() and not _culled
		if city_bus.visible and city_bus.has_method(&"set_doors_open"):
			city_bus.call(&"set_doors_open", true)
		if city_bus.has_method(&"set_destination_sign"):
			city_bus.call(&"set_destination_sign", short_name.to_upper())
	if map_icon != null:
		map_icon.text = "%s\n%s" % [short_name.to_upper(), _state_label()]
		map_icon.modulate = _state_color()
	_update_marker_meta()


func _state_label() -> String:
	match state:
		&"occupied": return "[OCCUPIED]"
		&"capturing": return "[CAPTURING %d%%]" % int(capture_progress * 100.0)
		&"raided": return "[RAID!]"
		&"closed": return "[CLOSED SUNDAY]"
	return "[OPEN]"


func _state_color() -> Color:
	match state:
		&"occupied": return Color(1.0, 0.25, 0.2)
		&"capturing": return Color(1.0, 0.8, 0.2)
		&"raided": return Color(1.0, 0.5, 0.1)
		&"closed": return Color(0.55, 0.75, 1.0)
	return Color(0.3, 1.0, 0.5)


func _update_marker_meta() -> void:
	set_meta(&"map_marker", {
		"kind": "rest_stop", "stop_id": str(stop_id), "label": short_name, "display_name": display_name,
		"color": get_color() if not data.is_empty() else Color(0.81, 0.73, 0.57),
		"state": str(state), "hunger": hunger, "progress": capture_progress,
	})
	set_meta(&"kind", "rest_stop")
	set_meta(&"stop_id", str(stop_id))
	set_meta(&"label", short_name)
	set_meta(&"color", get_color() if not data.is_empty() else Color(0.81, 0.73, 0.57))
	set_meta(&"state", str(state))


# ------------------------------------------------------------------------------------------------
# Host simulation
# ------------------------------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	_age += delta
	if not _ground_checks.is_empty() and _age >= float(_ground_checks[0]):
		_ground_checks.pop_front()
		_regrouond()
	_cull_acc += delta
	if _cull_acc >= 0.33:
		_cull_acc = 0.0
		_update_cull()
	if multiplayer.is_server():
		host_tick(delta)


func host_tick(delta: float) -> void:
	if state == &"capturing":
		defend_elapsed += delta
		capture_progress = clampf(defend_elapsed / maxf(1.0, defend_duration), 0.0, 1.0)
		if _any_alive_player_within(CAPTURE_ABANDON_RADIUS):
			_abandon = 0.0
		else:
			_abandon += delta
		if defend_elapsed >= defend_duration:
			host_complete_capture()
		elif _abandon >= CAPTURE_ABANDON_SEC:
			host_fail_capture()
	elif state == &"occupied" and occupation != null:
		var p: float = float(occupation.call(&"get_channel_progress")) / maxf(0.1, hack_time())
		capture_progress = clampf(p, 0.0, 1.0)
	_sunday_acc += delta
	if _sunday_acc >= 1.0:
		_sunday_acc = 0.0
		_check_sunday()
	_sync_acc += delta
	_raid_sync_acc += delta
	if raid_time_left > 0.0 and _raid_sync_acc >= 1.0:
		# #17: keep clients' raid countdown moving (1 Hz) while raided.
		_raid_sync_acc = 0.0
		if system != null and system.has_method(&"host_broadcast_progress"):
			system.call(&"host_broadcast_progress", self)
	if _sync_acc >= 0.25:
		_sync_acc = 0.0
		if absf(capture_progress - _last_synced_progress) > 0.004 or (state == &"open" and hunger > 0.0):
			_last_synced_progress = capture_progress
			if system != null and system.has_method(&"host_broadcast_progress"):
				system.call(&"host_broadcast_progress", self)
			if map_icon != null and state == &"capturing":
				map_icon.text = "%s\n%s" % [short_name.to_upper(), _state_label()]


func _check_sunday() -> void:
	if not bool(data.get("closed_sundays", false)) or system == null or not system.has_method(&"is_sunday"):
		return
	var sunday: bool = bool(system.call(&"is_sunday"))
	if sunday and state == &"open":
		host_set_state(&"closed")
	elif not sunday and state == &"closed":
		host_set_state(&"open")


func _any_alive_player_within(r: float) -> bool:
	var c: Vector3 = get_safe_center()
	for p: Node in RestStopGeo.players(self):
		if RestStopGeo.is_alive(p) and (p as Node3D).global_position.distance_to(c) <= r:
			return true
	return false


func players_within(r: float, alive_only: bool = true) -> Array:
	var out: Array = []
	var c: Vector3 = get_safe_center()
	for p: Node in RestStopGeo.players(self):
		if alive_only and not RestStopGeo.is_alive(p):
			continue
		if (p as Node3D).global_position.distance_to(c) <= r:
			out.append(p)
	return out


func on_channel_started(_peer: int) -> void:
	RestStopGeo.play_sfx(self, &"hack_start", occupation.global_position if occupation != null else global_position)


## Host: Occupation Node hack finished.
func host_on_hack_complete(peer: int) -> void:
	if not multiplayer.is_server() or state != &"occupied":
		return
	if recapture:
		recapture = false
		_announce(&"reststop_recaptured", "%s recaptured." % display_name)
		host_set_state(&"open")
		_after_captured(peer, false)
		return
	var n: int = RestStopGeo.player_count(self)
	defend_duration = DEFEND_TIME_SOLO if n <= 1 else DEFEND_TIME
	defend_elapsed = 0.0
	_abandon = 0.0
	host_set_state(&"capturing", 0.0)
	_announce(&"reststop_contested", "Occupation of %s contested." % display_name)
	var budget: int = int(WAVE_SIZES[clampi(n - 1, 0, WAVE_SIZES.size() - 1)])
	if system != null and system.has_signal(&"capture_wave_requested"):
		system.emit_signal(&"capture_wave_requested", stop_id, get_safe_center(), defend_duration, budget)


func host_complete_capture() -> void:
	if not multiplayer.is_server() or state != &"capturing":
		return
	_announce(&"reststop_captured", "%s liberated. Shop's open!" % display_name)
	host_set_state(&"open")
	_after_captured(0, true)
	_check_sunday()


func _after_captured(_peer: int, payout: bool) -> void:
	hunger = 0.0
	if system != null and system.has_method(&"_on_stop_captured"):
		system.call(&"_on_stop_captured", self, payout)


func host_fail_capture() -> void:
	if not multiplayer.is_server() or state != &"capturing":
		return
	_announce(&"reststop_capture_failed", "Capture of %s failed. The robots kept the fryer." % display_name)
	host_set_state(&"occupied")


## Host: Hunger raid lost → occupied; recapture is a 3 s hack.
func host_lose(play_line: bool = true) -> void:
	if not multiplayer.is_server():
		return
	recapture = true
	if play_line:
		_announce(&"reststop_lost", "%s has fallen. Shop's closed until you take it back." % display_name)
	host_set_state(&"occupied")


func _announce(line_id: StringName, text: String) -> void:
	if system != null and system.has_method(&"host_announce"):
		system.call(&"host_announce", line_id, text)


# ------------------------------------------------------------------------------------------------
# Visual culling + grounding (all peers, cosmetic)
# ------------------------------------------------------------------------------------------------
func _update_cull() -> void:
	if not is_inside_tree():
		return
	var cam: Camera3D = get_viewport().get_camera_3d()
	if cam == null:
		return
	var far: bool = cam.global_position.distance_to(global_position) > STOREFRONT_CULL_DIST
	if far == _culled:
		return
	_culled = far
	for n: Node in [storefront, clerk, workbench.get_node_or_null("Visual") if workbench != null else null,
			bus_stop.get_node_or_null("Visual") if bus_stop != null else null, heal_station.get_node_or_null("Kiosk") if heal_station != null else null]:
		if n is Node3D:
			(n as Node3D).visible = not far
	if clerk != null:
		clerk.process_mode = Node.PROCESS_MODE_DISABLED if far else Node.PROCESS_MODE_INHERIT
	if city_bus != null:
		city_bus.visible = is_open() and not far


func is_culled() -> bool:
	return _culled


func _regrouond() -> void:
	if system == null or not is_inside_tree():
		return
	var world: Node = system.get("world") if "world" in system else null
	if world == null:
		return
	var ex: Array = []
	_collect_rids(self, ex)
	var y: float = RestStopGeo.ground_y(world, Vector2(global_position.x, global_position.z), ex)
	if absf(y - global_position.y) > 0.05 and absf(y - global_position.y) < 60.0:
		global_position.y = y
	# DEM terrain is not flat: parts far from the entrance (bus stop, parked bus, respawn) follow the ground.
	var rk: Node3D = respawn.get_node_or_null(^"RespawnKiosk") as Node3D if respawn != null else null
	for part: Node3D in [bus_stop, city_bus, respawn, rk, occupation]:
		if part == null or not part.is_inside_tree():
			continue
		var py: float = RestStopGeo.ground_y(world, Vector2(part.global_position.x, part.global_position.z), ex)
		if absf(py - global_position.y) < 6.0:
			part.global_position.y = py + (0.1 if part == respawn else 0.0)


func _collect_rids(n: Node, out: Array) -> void:
	if n is CollisionObject3D:
		out.append((n as CollisionObject3D).get_rid())
	for c: Node in n.get_children():
		_collect_rids(c, out)


# ------------------------------------------------------------------------------------------------
# Interaction routing (called by parts on whichever peer the PlayerController runs interact())
# ------------------------------------------------------------------------------------------------
func on_part_interact(kind: StringName, actor: Node) -> void:
	var peer: int = RestStopGeo.peer_of(actor) if actor != null else RestStopGeo.local_peer_id(self)
	var is_local: bool = actor == null or RestStopGeo.is_local_player(actor)
	match kind:
		&"shop", &"workbench", &"bus":
			if is_local:
				local_open_ui(kind, actor)
			elif multiplayer.is_server() and system != null:
				system.call(&"host_send_open_ui", peer, stop_id, kind)
		_:
			if multiplayer.is_server():
				var res: Dictionary = host_handle_interact(kind, peer)
				if is_local:
					on_result(kind, res)
				elif system != null:
					system.call(&"host_send_result", peer, stop_id, kind, res)
			elif system != null:
				system.call(&"client_request_interact", stop_id, kind)


func on_part_hold(kind: StringName, actor: Node, delta: float) -> void:
	if kind == &"capture" and occupation != null:
		occupation.call(&"interact_hold", actor, delta)
		return
	if not has_meta(&"_held_ms") or Time.get_ticks_msec() - int(get_meta(&"_held_ms")) > 400:
		on_part_interact(kind, actor)
	set_meta(&"_held_ms", Time.get_ticks_msec())


## Host: gameplay interactions. Returns {ok, text, ...}. Every kind except capture (which the
## Occupation Node range-checks itself) is gated here (#3): the player must exist, be alive and be near
## the relevant part — any_peer RPCs (RestStopSystem.request_interact) land here too.
const PART_RANGE: float = 6.0
const SHOP_RANGE: float = 25.0


func host_interact_gate(kind: StringName, peer: int) -> Dictionary:
	var p: Node = RestStopGeo.find_player(self, peer)
	if p == null and system != null and system.has_method(&"get_player_node"):
		p = system.call(&"get_player_node", peer)
	if p == null or not (p is Node3D):
		return {"ok": false, "text": "Who's there?", "reason": "invalid"}
	if not RestStopGeo.is_alive(p):
		return {"ok": false, "text": "You're in no state for that.", "reason": "dead"}
	var pos: Vector3 = (p as Node3D).global_position
	var near_part: Node3D = null
	match kind:
		&"heal":
			near_part = heal_station
		&"respawn":
			near_part = respawn.get_node_or_null(^"RespawnKiosk") as Node3D if respawn != null else null
			if near_part == null:
				near_part = respawn
	if near_part != null and near_part.is_inside_tree():
		if pos.distance_to(near_part.global_position) <= PART_RANGE:
			return {}
		return {"ok": false, "text": "Get closer.", "reason": "too_far"}
	# mobile_order / unknown kinds: inside the patio or at the counter.
	if pos.distance_to(get_safe_center()) <= SHOP_RANGE:
		return {}
	if clerk != null and clerk.is_inside_tree() and pos.distance_to(clerk.global_position) <= PART_RANGE:
		return {}
	return {"ok": false, "text": "Get closer to the counter.", "reason": "too_far"}


func host_handle_interact(kind: StringName, peer: int) -> Dictionary:
	if kind == &"capture":
		var ok: bool = occupation != null and bool(occupation.call(&"host_start_channel", peer))
		return {"ok": ok, "text": "" if ok else "Get closer to the Occupation Node."}
	var gate: Dictionary = host_interact_gate(kind, peer)
	if not gate.is_empty():
		return gate
	match kind:
		&"heal":
			if heal_station == null:
				return {"ok": false, "text": "No heal station."}
			return heal_station.call(&"host_use", peer)
		&"respawn":
			return host_respawn_first_dead(peer)
		&"mobile_order":
			return _host_mobile_order_gated(peer)
	return {"ok": false, "text": "Unknown action.", "reason": "invalid"}


func host_respawn_first_dead(payer_peer: int) -> Dictionary:
	if system == null:
		return {"ok": false, "text": "No system."}
	for p: Node in RestStopGeo.players(self):
		if RestStopGeo.peer_of(p) != payer_peer and RestStopGeo.is_dead(p):
			return system.call(&"host_respawn_teammate", payer_peer, RestStopGeo.peer_of(p), stop_id, true)
	return {"ok": false, "text": "Nobody needs a respawn. Everyone's (mostly) alive.", "reason": "invalid"}


## Host: THE mobile-order path (skip the cosmetic queue for +BB). Alive + distance gated (#6/#10).
## The queue itself is client-side cosmetic (see CONTRACT.md): paying is the only server-side shortcut.
func host_mobile_order(peer: int) -> Dictionary:
	var gate: Dictionary = host_interact_gate(&"mobile_order", peer)
	if not gate.is_empty():
		return gate
	return _host_mobile_order_gated(peer)


func _host_mobile_order_gated(peer: int) -> Dictionary:
	if not is_shop_available():
		return {"ok": false, "text": "Closed.", "reason": "closed"}
	var cost: int = get_mobile_order_bb()
	if system != null and bool(system.call(&"host_spend", peer, cost, "mobile_order")):
		return {"ok": true, "text": "Mobile order! Smart. Very smart."}
	return {"ok": false, "text": "Mobile order needs %d BB." % cost, "reason": "insufficient_funds"}


## Local peer: host replied to our request.
func on_result(kind: StringName, res: Dictionary) -> void:
	var reason: String = str(res.get("reason", ""))
	if not bool(res.get("ok", false)) and (reason == "too_far" or reason == "dead"):
		var eb: Node = get_node_or_null(^"/root/EventBus")
		if eb != null and eb.has_signal(&"toast"):
			eb.emit_signal(&"toast", str(res.get("text", "")), &"warning")
	match kind:
		&"heal":
			if heal_station != null:
				heal_station.call(&"show_result", res)
		&"mobile_order":
			if bool(res.get("ok", false)):
				if clerk != null:
					clerk.call(&"cancel_queue")
				open_shop(&"weapons")
			elif clerk != null:
				clerk.call(&"_show_subtitle", str(res.get("text", "")))
		_:
			var txt: String = str(res.get("text", ""))
			if not txt.is_empty() and clerk != null and kind != &"capture":
				clerk.call(&"_show_subtitle", txt)


func local_open_ui(kind: StringName, actor: Node) -> void:
	match kind:
		&"shop":
			if not is_shop_available():
				if clerk != null:
					if state == &"closed":
						clerk.call(&"reset_bark_cooldown")
						clerk.call(&"bark", &"idle")
					else:
						clerk.call(&"_show_subtitle", "Shop's closed — liberate %s first!" % display_name if not is_captured() else "Closed.")
				return
			var q: float = get_queue_sec()
			if q > 0.0 and clerk != null:
				if bool(clerk.call(&"is_queueing")):
					# Second press while in line = mobile order (+BB, host-validated).
					if multiplayer.is_server():
						on_result(&"mobile_order", host_mobile_order(RestStopGeo.peer_of(actor) if actor != null else 1))
					elif system != null:
						system.call(&"client_request_interact", stop_id, &"mobile_order")
					return
				clerk.call(&"start_queue", actor, q)
				return
			open_shop(&"weapons")
		&"workbench":
			if not is_shop_available():
				if clerk != null:
					clerk.call(&"_show_subtitle", "Workbench is locked until %s is liberated." % display_name)
				return
			open_shop(&"mods")
		&"bus":
			if not is_open():
				if clerk != null:
					clerk.call(&"_show_subtitle", "CityBus only stops at liberated rest stops.")
				return
			if not open_shop(&"citybus"):
				# No shop UI yet: ride to the next open stop.
				var nxt: Node = system.call(&"next_open_stop", self) if system != null else null
				if nxt != null and system != null:
					system.call(&"client_request_travel", stop_id, nxt.get("stop_id"))
				elif clerk != null:
					clerk.call(&"_show_subtitle", "No other liberated stops to ride to.")


func on_queue_done(_actor: Node) -> void:
	if is_shop_available():
		open_shop(&"weapons")


## Local: opens res://ui/shop/ShopMenu.gd open_for(stop, tab) if the UI exists. Returns true if opened.
func open_shop(tab: StringName) -> bool:
	if not ResourceLoader.exists(SHOP_MENU_PATH):
		push_warning("RestStop %s: ShopMenu missing (%s)" % [stop_id, SHOP_MENU_PATH])
		return false
	var scr: Variant = load(SHOP_MENU_PATH)
	if not (scr is GDScript):
		return false
	var has_open: bool = false
	for m: Dictionary in (scr as GDScript).get_script_method_list():
		if str(m.get("name", "")) == "open_for":
			has_open = true
			break
	if not has_open:
		return false
	(scr as GDScript).call(&"open_for", self, tab)
	return true


func get_part_prompt(kind: StringName) -> String:
	match kind:
		&"shop":
			match state:
				&"occupied": return "Shop closed (robots run it now)"
				&"capturing": return "Shop opens after the capture"
				&"closed": return "Closed Sundays — chat with the clerk"
			if get_queue_sec() > 0.0:
				if clerk != null and bool(clerk.call(&"is_queueing")):
					return "In line... press again: Mobile Order (+%d BB)" % get_mobile_order_bb()
				return "Order at %s (queue %.1fs)" % [display_name, get_queue_sec()]
			return "Shop — %s" % display_name
		&"workbench":
			return "Circuit Workbench (mods)" if is_shop_available() else "Workbench locked (capture the stop)"
		&"bus":
			return "CityBus — fast travel (100 BB)" if is_open() else "CityBus (capture this stop first)"
		&"respawn":
			if not is_captured():
				return "Respawn beacon offline"
			var dead: Node = _first_dead_teammate()
			if dead != null:
				var nm: String = str(dead.get("display_name")) if "display_name" in dead else "teammate"
				return "Respawn %s (%d BB)" % [nm, RESPAWN_COST]
			return "Respawn beacon (nobody needs it)"
	return "Interact"


func _first_dead_teammate() -> Node:
	var me: int = RestStopGeo.local_peer_id(self)
	for p: Node in RestStopGeo.players(self):
		if RestStopGeo.peer_of(p) != me and RestStopGeo.is_dead(p):
			return p
	return null
