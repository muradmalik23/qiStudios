extends Node3D
## One campus sector during a match: Node3D named "Sector_<id>" under Match.
##   const Sector := preload("res://gameplay/match/Sector.gd")
##   var s := Sector.new(); s.match_node = match; s.world = world
##   s.setup(SectorDefs.get_def(&"S4"), hash([match_seed, &"S4"])); add_child(s); s.start()
##   host: s.host_tick(delta, players) every physics frame while contested
##
## state: &"locked" -> &"contested" (start) -> &"liberated" (all 3 objectives done).
## The 3 objectives come from SectorDefs.pick_from_def(def, seed, 3). They are children named
## "<id>_obj<n>" and are activated ONE AT A TIME (next starts when the previous completes).
## progress = completed/3 + active.progress/3.
## Host emits objective_completed(objective) and sector_liberated(sector). Clients follow through
## apply_net_state(), which rebuilds identical objectives from the same picks and only emits
## state_changed / text_changed (Match mirrors EventBus.sector_state_changed itself).
## Boundary: one ArrayMesh of gold dashed wall strips along the polygon, Y-snapped per vertex
## with MatchUtil.ground_y, visible only while contested.

const MatchUtil := preload("res://gameplay/match/MatchUtil.gd")
const SectorDefs := preload("res://gameplay/match/SectorDefs.gd")
const ObjectiveFactory := preload("res://gameplay/match/ObjectiveFactory.gd")

signal objective_completed(objective: Node)
signal objective_activated(sector: Node, objective: Node, index: int)
signal sector_liberated(sector: Node)
signal state_changed(sector: Node, state: StringName, progress: float)
signal text_changed(sector: Node, text: String)

const OBJECTIVE_COUNT: int = 3
const DASH_LEN: float = 6.0
const GAP_LEN: float = 4.0
const STRIP_H: float = 2.5
const STRIP_LIFT: float = 0.05
const BOUNDARY_COLOR := Color(0.95, 0.78, 0.33)
const PROGRESS_EMIT_STEP: float = 0.01
const LABEL_STAGGER_DIST: float = 10.0   ## objectives closer than this get staggered world labels

var sector_id: StringName = &""
var def: Dictionary = {}
var rng_seed: int = 0
var state: StringName = &"locked"
var picks: Array = []
var objectives: Array = []
var active_index: int = -1
var completed_count: int = 0
var match_node: Node = null
var world: Node3D = null
var objective_text: String = ""
var _boundary: MeshInstance3D = null
var _boundary_built: bool = false
var _applying_net: bool = false
var _last_emit_progress: float = -1.0
var _pk_sent: bool = false
var _net_calls: int = 0
const PK_RESEND_EVERY: int = 50


func setup(p_def: Dictionary, p_seed: int) -> void:
	def = p_def.duplicate(true)
	sector_id = StringName(str(def.get("id", "")))
	# fill gaps from the built-in table if the caller passed a partial def
	if not def.has("objective_slots") or not def.has("polygon"):
		var full: Dictionary = SectorDefs.get_def(sector_id)
		for k: Variant in full.keys():
			if not def.has(k):
				def[k] = full[k]
	rng_seed = p_seed
	name = "Sector_%s" % String(sector_id)
	picks = SectorDefs.pick_from_def(def, rng_seed, OBJECTIVE_COUNT)
	_pk_sent = false


func _ready() -> void:
	if match_node == null:
		var p: Node = get_parent()
		while p != null:
			if p.name == &"Match" or p.has_method(&"add_bb"):
				match_node = p
				break
			p = p.get_parent()
		if match_node == null:
			match_node = MatchUtil.get_autoload("Match")
	if world == null and match_node != null:
		var w: Variant = match_node.get("world")
		if w is Node3D:
			world = w


# ---- queries -----------------------------------------------------------------
func get_state() -> StringName:
	return state


func is_contested() -> bool:
	return state == &"contested"


func is_liberated() -> bool:
	return state == &"liberated"


func get_def() -> Dictionary:
	return def


func get_picks() -> Array:
	return picks


func get_objectives() -> Array:
	return objectives


func get_active_index() -> int:
	return active_index


func get_active_objective() -> Node:
	if active_index >= 0 and active_index < objectives.size():
		var o: Node = objectives[active_index]
		if o != null and is_instance_valid(o):
			return o
	return null


func get_polygon() -> PackedVector2Array:
	return def.get("polygon", PackedVector2Array()) as PackedVector2Array


func contains_xz(xz: Vector2) -> bool:
	return MatchUtil.point_in_polygon(xz, get_polygon())


func contains_point(p: Vector3) -> bool:
	return contains_xz(Vector2(p.x, p.z))


func get_progress() -> float:
	if state == &"liberated":
		return 1.0
	if state == &"locked" or objectives.is_empty():
		return 0.0
	var n: float = float(maxi(1, objectives.size()))
	var p: float = float(completed_count)
	var a: Node = get_active_objective()
	if a != null and not bool(a.call(&"is_complete")):
		p += clampf(float(a.get("progress")), 0.0, 1.0)
	return clampf(p / n, 0.0, 1.0)


## HUD line, e.g. "Objective 2/3: Hold Meredith courtyard defense  (41s left)".
func get_objective_text() -> String:
	match state:
		&"locked":
			return "%s - locked" % String(def.get("name", sector_id))
		&"liberated":
			return "%s liberated. Requesting a full audit." % String(def.get("name", sector_id))
	var a: Node = get_active_objective()
	if a == null:
		return "%s - contested" % String(def.get("name", sector_id))
	return "Objective %d/%d: %s" % [active_index + 1, objectives.size(), String(a.call(&"get_display_text"))]


func get_wave_pressure() -> float:
	var a: Node = get_active_objective()
	return float(a.call(&"get_wave_pressure")) if a != null else 1.0


func get_spawn_focus() -> Vector3:
	var a: Node = get_active_objective()
	if a != null:
		return a.call(&"get_spawn_focus")
	return def.get("center", Vector3.ZERO)


func get_interact_points() -> Array:
	var a: Node = get_active_objective()
	return a.call(&"get_interact_points") if a != null else []


func get_marker_points() -> Array:
	var a: Node = get_active_objective()
	return a.call(&"get_marker_points") if a != null else []


# ---- lifecycle ---------------------------------------------------------------
func start() -> void:
	if state != &"locked":
		return
	if objectives.is_empty():
		_build_objectives()
	_set_state(&"contested")
	_activate(0)


func host_tick(delta: float, players: Array) -> void:
	if state != &"contested":
		return
	var a: Node = get_active_objective()
	if a != null:
		a.call(&"host_tick", delta, players)
	_maybe_emit_progress()


## Squad wipe: only the active objective loses its progress; completed ones stay done.
func reset_for_wipe() -> void:
	var a: Node = get_active_objective()
	if a != null:
		a.call(&"reset_progress")
	_emit_text()
	_maybe_emit_progress(true)


## Host: forward an interact hold to the active objective.
func on_interact_hold(peer_id: int, sub_id: int, holding: bool) -> void:
	var a: Node = get_active_objective()
	if a != null:
		a.call(&"on_interact_hold", peer_id, sub_id, holding)


## Despawn helpers of every objective (call before freeing the sector).
func cleanup() -> void:
	for o: Node in objectives:
		if o != null and is_instance_valid(o):
			o.call(&"cleanup")


## Debug/dev: force-complete the active objective (host).
func debug_complete_active() -> void:
	var a: Node = get_active_objective()
	if a != null:
		a.call(&"complete")


func _build_objectives() -> void:
	for o: Node in objectives:
		if o != null and is_instance_valid(o):
			o.queue_free()
	objectives.clear()
	for i: int in range(picks.size()):
		var pk: Dictionary = picks[i]
		var oid := StringName("%s_obj%d" % [String(sector_id), i + 1])
		var obj: Node = ObjectiveFactory.create(StringName(str(pk.get("type", "hold_zone"))), oid, sector_id,
			pk.get("pos", Vector3.ZERO), pk.get("params", {}))
		obj.set("match_node", match_node)
		obj.set("world", world)
		# stagger world labels of objectives whose anchors are close together
		var stag: int = 0
		var here: Vector3 = pk.get("pos", Vector3.ZERO)
		for j: int in range(i):
			var other: Vector3 = (picks[j] as Dictionary).get("pos", Vector3.ZERO)
			if Vector2(here.x - other.x, here.z - other.z).length() < LABEL_STAGGER_DIST:
				stag += 1
		obj.set("sign_stagger", stag)
		add_child(obj)
		obj.connect(&"completed", _on_objective_completed)
		obj.connect(&"text_changed", _on_objective_text)
		objectives.append(obj)


func _activate(i: int) -> void:
	active_index = i
	var a: Node = get_active_objective()
	if a == null:
		return
	if not _applying_net:
		a.call(&"activate")
	objective_activated.emit(self, a, i)
	_emit_text()
	_maybe_emit_progress(true)


func _on_objective_completed(obj: Node) -> void:
	if _applying_net:
		return
	if state != &"contested":
		return
	var idx: int = objectives.find(obj)
	if idx < 0 or idx != active_index:
		return
	completed_count += 1
	objective_completed.emit(obj)
	if completed_count >= objectives.size():
		_liberate()
	else:
		_activate(active_index + 1)


func _liberate() -> void:
	active_index = -1
	for o: Node in objectives:
		if o != null and is_instance_valid(o):
			o.call(&"cleanup")
	_set_state(&"liberated")
	_emit_text()
	sector_liberated.emit(self)


func _on_objective_text(_obj: Node, _t: String) -> void:
	_emit_text()


func _set_state(s: StringName) -> void:
	if s == state:
		return
	state = s
	_update_boundary()
	_last_emit_progress = get_progress()
	state_changed.emit(self, state, _last_emit_progress)


func _maybe_emit_progress(force: bool = false) -> void:
	var p: float = get_progress()
	if force or absf(p - _last_emit_progress) >= PROGRESS_EMIT_STEP:
		_last_emit_progress = p
		state_changed.emit(self, state, p)


func _emit_text() -> void:
	var t: String = get_objective_text()
	if t != objective_text:
		objective_text = t
		text_changed.emit(self, t)


# ---- net -----------------------------------------------------------------------
## full=true (snapshot / late join) always carries the picks ("pk"). Plain 5 Hz ticks carry only the
## seed ("sd"): pk goes out on the first send after the picks are (re)built and every
## PK_RESEND_EVERY-th call as a safety net. Clients rebuild identical picks from sd otherwise.
func get_net_state(full: bool = false) -> Dictionary:
	var os: Array = []
	for o: Node in objectives:
		os.append(o.call(&"get_net_state") if (o != null and is_instance_valid(o)) else {})
	var d: Dictionary = {"id": String(sector_id), "st": String(state), "ai": active_index, "cc": completed_count,
		"sd": rng_seed, "o": os}
	_net_calls += 1
	if full or not _pk_sent or (_net_calls % PK_RESEND_EVERY) == 0:
		d["pk"] = picks
		_pk_sent = true
	return d


## Match calls this on disconnect: drop that peer's holds in every objective.
func on_peer_left(peer_id: int) -> void:
	for o: Node in objectives:
		if o != null and is_instance_valid(o) and o.has_method(&"on_peer_left"):
			o.call(&"on_peer_left", peer_id)


func apply_net_state(d: Dictionary) -> void:
	_applying_net = true
	var pk: Variant = d.get("pk", null)
	if pk is Array and not (pk as Array).is_empty() and objectives.is_empty():
		picks = (pk as Array).duplicate(true)
		if d.has("sd"):
			rng_seed = int(d["sd"])
	elif objectives.is_empty() and d.has("sd") and (int(d["sd"]) != rng_seed or picks.is_empty()):
		# no picks in this packet: rebuild them deterministically from the host's seed
		rng_seed = int(d["sd"])
		picks = SectorDefs.pick_from_def(def, rng_seed, OBJECTIVE_COUNT)
	var new_state := StringName(str(d.get("st", state)))
	if new_state != &"locked" and objectives.is_empty():
		_build_objectives()
	var os: Variant = d.get("o", [])
	if os is Array:
		for i: int in range(mini((os as Array).size(), objectives.size())):
			var od: Variant = (os as Array)[i]
			if od is Dictionary and not (od as Dictionary).is_empty():
				objectives[i].call(&"apply_net_state", od)
	completed_count = int(d.get("cc", completed_count))
	var ai: int = int(d.get("ai", active_index))
	if ai != active_index:
		active_index = ai
		var a: Node = get_active_objective()
		if a != null:
			objective_activated.emit(self, a, ai)
	_set_state(new_state)
	_applying_net = false
	_emit_text()
	_maybe_emit_progress()




# ---- boundary visual -------------------------------------------------------------
## Sector edge, shown only while contested and distance-faded (solid within ~75 m of
## the camera, gone by 100 m). Two layers along the polygon, both dashed in step:
##  * edge band: a bright, emissive gold stripe at ground level (0.05-0.5 m) - the
##    readable "line on the ground";
##  * curtain: a subtle 2.5 m vertical gradient above it (alpha 0.32 -> 0) that marks
##    the wall from a distance without hiding the street behind it.
const BOUNDARY_FADE_NEAR: float = 75.0     # fully visible inside this distance
const BOUNDARY_FADE_FAR: float = 100.0     # fully faded beyond this distance
const BOUNDARY_EMISSION: float = 3.0       # edge band glow
const BOUNDARY_CURTAIN_EMISSION: float = 1.2
const BAND_H: float = 0.45
const BAND_COLOR := Color(1.0, 0.76, 0.18)
const BAND_ALPHA: float = 0.95
const CURTAIN_ALPHA_BOTTOM: float = 0.32
const CURTAIN_ALPHA_TOP: float = 0.0
const GROUND_MISS: float = -1.0e6
const BOUNDARY_MAX_RETRIES: int = 6
var _boundary_retries: int = 0
var _boundary_miss_ratio: float = 0.0
var _band_mat: StandardMaterial3D = null


func _update_boundary() -> void:
	var want: bool = state == &"contested"
	if want and not _boundary_built:
		_build_boundary()
	if _boundary != null:
		_boundary.visible = want


func _boundary_y(w: Node, p: Vector2, last: Array) -> float:
	# last = [last_valid_y, misses, samples]
	var y: float = MatchUtil.ground_y(w, p, GROUND_MISS)
	last[2] += 1
	if y <= GROUND_MISS * 0.5 or is_nan(y):
		last[1] += 1
		return last[0]
	last[0] = y
	return y


static func _quad(verts: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array,
		p0: Vector2, p1: Vector2, y0: float, y1: float, lo: float, hi: float, c_lo: Color, c_hi: Color) -> void:
	var base: int = verts.size()
	verts.append(Vector3(p0.x, y0 + lo, p0.y))
	verts.append(Vector3(p1.x, y1 + lo, p1.y))
	verts.append(Vector3(p1.x, y1 + hi, p1.y))
	verts.append(Vector3(p0.x, y0 + hi, p0.y))
	cols.append_array([c_lo, c_lo, c_hi, c_hi])
	idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])


static func _boundary_material(emission: Color, energy: float, unshaded: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.roughness = 1.0
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.emission_enabled = true
	m.emission = emission
	m.emission_energy_multiplier = energy
	m.albedo_color = Color(1, 1, 1, 1)
	# max < min => fades OUT with distance (visible near the camera only).
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = BOUNDARY_FADE_FAR
	m.distance_fade_max_distance = BOUNDARY_FADE_NEAR
	return m


func _build_boundary() -> void:
	_boundary_built = true
	var poly: PackedVector2Array = get_polygon()
	if poly.size() < 3:
		return
	var bv := PackedVector3Array()        # edge band
	var bc := PackedColorArray()
	var bi := PackedInt32Array()
	var cv := PackedVector3Array()        # curtain
	var cc := PackedColorArray()
	var ci := PackedInt32Array()
	var phase: float = 0.0          # distance into the current dash+gap cycle
	var cycle: float = DASH_LEN + GAP_LEN
	var w: Node = world if world != null else self
	var track: Array = [0.0, 0, 0]  # last valid y, misses, samples
	var band_c := Color(BAND_COLOR.r, BAND_COLOR.g, BAND_COLOR.b, BAND_ALPHA)
	var cur_lo := Color(BOUNDARY_COLOR.r, BOUNDARY_COLOR.g, BOUNDARY_COLOR.b, CURTAIN_ALPHA_BOTTOM)
	var cur_hi := Color(BOUNDARY_COLOR.r, BOUNDARY_COLOR.g, BOUNDARY_COLOR.b, CURTAIN_ALPHA_TOP)
	for e: int in range(poly.size()):
		var a: Vector2 = poly[e]
		var b: Vector2 = poly[(e + 1) % poly.size()]
		var seg_len: float = a.distance_to(b)
		if seg_len < 0.01:
			continue
		var dir: Vector2 = (b - a) / seg_len
		var t: float = 0.0
		while t < seg_len:
			var in_dash: bool = phase < DASH_LEN
			var left: float = (DASH_LEN - phase) if in_dash else (cycle - phase)
			var step: float = minf(left, seg_len - t)
			if in_dash and step > 0.05:
				var p0: Vector2 = a + dir * t
				var p1: Vector2 = a + dir * (t + step)
				var y0: float = _boundary_y(w, p0, track) + STRIP_LIFT
				var y1: float = _boundary_y(w, p1, track) + STRIP_LIFT
				_quad(bv, bc, bi, p0, p1, y0, y1, 0.0, BAND_H, band_c, band_c)
				_quad(cv, cc, ci, p0, p1, y0, y1, BAND_H, STRIP_H, cur_lo, cur_hi)
			t += step
			phase = fmod(phase + step, cycle)
	_boundary_miss_ratio = float(track[1]) / maxf(1.0, float(track[2]))
	if bv.is_empty():
		return
	var am := ArrayMesh.new()
	for layer: Array in [[bv, bc, bi], [cv, cc, ci]]:
		var arr: Array = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = layer[0]
		arr[Mesh.ARRAY_COLOR] = layer[1]
		arr[Mesh.ARRAY_INDEX] = layer[2]
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_band_mat = _boundary_material(BAND_COLOR, BOUNDARY_EMISSION, false)
	var curtain_mat := _boundary_material(BOUNDARY_COLOR, BOUNDARY_CURTAIN_EMISSION, true)
	am.surface_set_material(0, _band_mat)
	am.surface_set_material(1, curtain_mat)
	_boundary = MeshInstance3D.new()
	_boundary.name = "Boundary"
	_boundary.mesh = am
	_boundary.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_boundary.top_level = true
	_boundary.transform = Transform3D.IDENTITY
	add_child(_boundary)
	_boundary.visible = state == &"contested"
	# Terrain chunks may not be streamed in yet: if many samples missed the ground,
	# rebuild a little later so the strips sit on the real surface.
	if _boundary_miss_ratio > 0.1 and _boundary_retries < BOUNDARY_MAX_RETRIES and is_inside_tree():
		_boundary_retries += 1
		get_tree().create_timer(4.0).timeout.connect(_rebuild_boundary, CONNECT_ONE_SHOT)


func _rebuild_boundary() -> void:
	if not is_inside_tree() or state != &"contested":
		return
	if _boundary != null:
		_boundary.queue_free()
		_boundary = null
	_boundary_built = false
	_update_boundary()


## Total vertices across both layers (band + curtain).
func get_boundary_vertex_count() -> int:
	if _boundary == null or _boundary.mesh == null:
		return 0
	var am := _boundary.mesh as ArrayMesh
	var n: int = 0
	for s: int in range(am.get_surface_count()):
		n += am.surface_get_array_len(s)
	return n


## The edge-band material (the bright ground-level layer).
func get_boundary_material() -> StandardMaterial3D:
	return _band_mat if _boundary != null else null


func get_boundary_surface_count() -> int:
	if _boundary == null or _boundary.mesh == null:
		return 0
	return _boundary.mesh.get_surface_count()
