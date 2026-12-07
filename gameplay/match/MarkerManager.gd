extends Node
## Cosmetic world-marker manager (every peer; created by Match under World/Systems/Match/Markers).
## No class_name: `const MarkerManager := preload("res://gameplay/match/MarkerManager.gd")`.
##
## build_marker_list(match_node) -> Array[{id:StringName, kind:StringName, pos:Vector3, label:String,
##     color:Color, progress:float(optional), active:bool}]   (static; Match.get_markers() returns this for the
##     HUD compass/minimap). Kinds: objective | rest_stop | boss | extract | raid | hub | squirrel.
## sync_markers(list) diffs against the live MatchMarker3D children (create / update / remove).
## The manager rebuilds from Match state REFRESH_SEC times a second and hides every marker while Match.state
## is "intro" (cutscene), "lobby", "results" or "failed".
##
## Sources (all guarded; see SectorMapData header for the duck-typed Match accessors):
##   active objective  -> objective.get_marker_points() (Vector3 or {pos,label,kind,sub_id}); kind objective,
##                        squirrel_rescue points become small "squirrel" markers. Label rule: one
##                        floating label per objective - none if obj.has_world_label() (its prop sign),
##                        else only point 0 with a 1-line title (+ "N m"); dict "label" always wins.
##   boss arena        -> state "boss": match.get_boss_arena_info() or the current route step (kind boss)
##   extraction zone   -> state "extract": match.get_extraction_pos() / extraction_controller
##   hub               -> phase "breather": MatchRoute.HUB (Bell Tower plaza)
##   raided stops      -> RestStop.state == "raided" (plus EventBus.rest_stop_state_changed cache)
##   captured stops    -> RestStop.state == "open", only while no objective is active

const MatchUtil := preload("res://gameplay/match/MatchUtil.gd")
const MatchRoute := preload("res://gameplay/match/MatchRoute.gd")
const MatchMarker3D := preload("res://gameplay/match/MatchMarker3D.gd")

const REFRESH_SEC: float = 0.25
const HIDDEN_STATES: Array[StringName] = [&"intro", &"lobby", &"results", &"failed"]

var match_node: Node = null
var auto_refresh: bool = true
var _markers: Dictionary = {}          # id -> MatchMarker3D
var _accum: float = 0.0
var _hidden: bool = false
static var _raided_cache: Dictionary = {}   # stop_id -> true (EventBus mirror, helps before RestStop nodes sync)


func _ready() -> void:
	if match_node == null:
		match_node = MatchUtil.get_autoload("Match")
	MatchUtil.connect_bus(&"rest_stop_state_changed", _on_rest_stop_state_changed)
	MatchUtil.connect_bus(&"match_state_changed", _on_match_state_changed)


func _process(delta: float) -> void:
	if not auto_refresh:
		return
	_accum += delta
	if _accum < REFRESH_SEC:
		return
	_accum = 0.0
	refresh()


func refresh() -> void:
	var st: StringName = _state_of(match_node)
	set_hidden(st in HIDDEN_STATES)
	if _hidden:
		return
	sync_markers(build_marker_list(match_node))


func set_hidden(h: bool) -> void:
	if h == _hidden:
		return
	_hidden = h
	for m: Variant in _markers.values():
		if is_instance_valid(m):
			(m as Node3D).visible = not h


func is_hidden() -> bool:
	return _hidden


func get_marker(id: StringName) -> Node3D:
	var m: Variant = _markers.get(StringName(id), null)
	return m if (m != null and is_instance_valid(m)) else null


func get_marker_ids() -> Array:
	return _markers.keys()


func marker_count() -> int:
	return _markers.size()


## Diff `list` against existing markers. Returns {created, updated, removed} counts (for tests/logs).
func sync_markers(list: Array) -> Dictionary:
	var seen: Dictionary = {}
	var created: int = 0
	var updated: int = 0
	var removed: int = 0
	for e: Variant in list:
		if not (e is Dictionary):
			continue
		var d: Dictionary = e
		var id := StringName(str(d.get("id", "")))
		if id == &"" or seen.has(id):
			continue
		seen[id] = true
		var kind := StringName(str(d.get("kind", "objective")))
		var pos: Vector3 = d.get("pos", Vector3.ZERO) if d.get("pos") is Vector3 else Vector3.ZERO
		var label: String = str(d.get("label", ""))
		var m: Node3D = get_marker(id)
		if m == null:
			m = MatchMarker3D.new()
			m.name = "M_" + String(id).validate_node_name()
			add_child(m)
			m.call(&"configure", id, kind, pos, label)
			_markers[id] = m
			created += 1
		else:
			var changed: bool = false
			if StringName(m.get("kind")) != kind:
				m.call(&"configure", id, kind, pos, label)
				changed = true
			else:
				var cur: Vector3 = m.global_position if m.is_inside_tree() else m.position
				if cur.distance_squared_to(pos) > 0.0025:
					m.call(&"set_world_position", pos)
					changed = true
				if str(m.get("label_text")) != label:
					m.call(&"set_label", label)
					changed = true
			if changed:
				updated += 1
		var prog: float = float(d.get("progress", 0.0)) if (d.get("progress") is float or d.get("progress") is int) else 0.0
		m.call(&"set_progress", prog)
		m.call(&"set_active", bool(d.get("active", true)))
		m.visible = not _hidden
	for id: Variant in _markers.keys():
		if not seen.has(id):
			var old: Variant = _markers[id]
			if is_instance_valid(old):
				(old as Node).queue_free()
			_markers.erase(id)
			removed += 1
	return {"created": created, "updated": updated, "removed": removed}


func clear_markers() -> void:
	sync_markers([])


# ---- list building (static: Match.get_markers() can call it without a manager) ------------------
static func build_marker_list(match_node: Object) -> Array:
	var out: Array = []
	if match_node == null or not is_instance_valid(match_node):
		return out
	var st: StringName = _state_of(match_node)
	if st in HIDDEN_STATES:
		return out
	var phase: StringName = StringName(str(match_node.get("phase"))) if match_node.get("phase") != null else &""

	# 1. active objective marker points
	var obj: Object = _active_objective(match_node)
	var has_obj: bool = obj != null
	if has_obj:
		_append_objective_points(out, obj)

	# 2. boss arena
	if st == &"boss":
		var bi: Dictionary = _boss_info(match_node)
		if not bi.is_empty():
			out.append({"id": StringName("boss_" + str(bi.get("boss_id", "arena"))), "kind": &"boss",
				"pos": bi["pos"], "label": str(bi.get("label", "Boss")), "color": MatchMarker3D.kind_color(&"boss"),
				"active": true})

	# 3. extraction
	if st == &"extract":
		var ep: Variant = _extraction_pos(match_node)
		if ep is Vector3:
			out.append({"id": &"extract", "kind": &"extract", "pos": ep, "label": "Extraction: Boilermaker Special",
				"color": MatchMarker3D.kind_color(&"extract"), "active": true})

	# 4. hub during breather
	if phase == &"breather":
		var hub: Vector3 = MatchRoute.HUB
		var w: Variant = match_node.get("world")
		if w is Node:
			hub = MatchUtil.snap_to_ground(w as Node, hub)
		out.append({"id": &"hub", "kind": &"hub", "pos": hub, "label": "Bell Tower Hub",
			"color": MatchMarker3D.kind_color(&"hub"), "active": true})

	# 5. rest stops: raided always, captured only when no objective is active
	var rss: Node = _rest_stop_system(match_node)
	if rss != null:
		var stops: Array = []
		if rss.has_method(&"get_stops"):
			var sv: Variant = rss.call(&"get_stops")
			if sv is Array:
				stops = sv
		for s: Variant in stops:
			if not (s is Node) or not is_instance_valid(s):
				continue
			var sn: Node = s
			var sid := StringName(str(sn.get("stop_id"))) if sn.get("stop_id") != null else StringName(sn.name)
			var sstate := StringName(str(sn.get("state"))) if sn.get("state") != null else &""
			var raided: bool = sstate == &"raided"
			var spos: Vector3 = MatchUtil.pos_of(sn)
			var sname: String = _stop_name(rss, sn, sid)
			if raided:
				out.append({"id": StringName("raid_" + String(sid)), "kind": &"raid", "pos": spos,
					"label": "RAID: " + sname, "color": MatchMarker3D.kind_color(&"raid"), "active": true,
					"progress": clampf(float(sn.get("hunger")) if sn.get("hunger") != null else 0.0, 0.0, 1.0)})
			elif sstate == &"open" and not has_obj:
				out.append({"id": StringName("stop_" + String(sid)), "kind": &"rest_stop", "pos": spos,
					"label": sname, "color": MatchMarker3D.kind_color(&"rest_stop"), "active": true})
		# raided stops known from the bus but missing from get_stops()
		if rss.has_method(&"get_stop"):
			for rid: Variant in _raided_cache.keys():
				var mid := StringName("raid_" + String(rid))
				var already: bool = false
				for e: Dictionary in out:
					if e["id"] == mid:
						already = true
						break
				if already:
					continue
				var node: Variant = rss.call(&"get_stop", rid)
				if node is Node and is_instance_valid(node):
					var ns := StringName(str((node as Node).get("state"))) if (node as Node).get("state") != null else &"raided"
					if ns == &"raided":
						out.append({"id": mid, "kind": &"raid", "pos": MatchUtil.pos_of(node), "label": "RAID: " + _stop_name(rss, node, rid),
							"color": MatchMarker3D.kind_color(&"raid"), "active": true})
	return out


static func _append_objective_points(out: Array, obj: Object) -> void:
	var pts: Array = []
	if obj.has_method(&"get_marker_points"):
		var v: Variant = obj.call(&"get_marker_points")
		if v is Array:
			pts = v
	var oid: String = str(obj.get("objective_id")) if obj.get("objective_id") != null else "objective"
	var otype := StringName(str(obj.get("objective_type"))) if obj.get("objective_type") != null else &""
	var text: String = str(obj.call(&"get_display_text")) if obj.has_method(&"get_display_text") else "Objective"
	var prog: float = float(obj.get("progress")) if (obj.get("progress") is float) else 0.0
	var default_kind: StringName = &"squirrel" if otype == &"squirrel_rescue" else &"objective"
	# One floating label per objective, max 2 lines: objectives that carry their own world
	# sign (has_world_label) get beam-only markers; otherwise only the first point is
	# labelled, with a 1-line title (the marker adds "N m" as line 2).
	var world_labeled: bool = obj.has_method(&"has_world_label") and bool(obj.call(&"has_world_label"))
	var title: String = "" if world_labeled else _marker_title(obj, text)
	for i: int in pts.size():
		var p: Variant = pts[i]
		var pos: Vector3
		var kind: StringName = default_kind
		var label: String = title if i == 0 else ""
		var sub: String = str(i)
		if p is Vector3:
			pos = p
		elif p is Dictionary:
			var pd: Dictionary = p
			if not (pd.get("pos") is Vector3):
				continue
			pos = pd["pos"]
			if pd.has("kind"):
				kind = StringName(str(pd["kind"]))
			if pd.has("label"):
				label = str(pd["label"])
			if pd.has("sub_id"):
				sub = str(pd["sub_id"])
		else:
			continue
		if default_kind == &"squirrel" and not world_labeled and not (p is Dictionary and (p as Dictionary).has("label")):
			label = "Squirrel core"
		var e: Dictionary = {"id": StringName("obj_%s_%s" % [oid, sub]), "kind": kind, "pos": pos, "label": label,
			"color": MatchMarker3D.kind_color(kind), "active": true}
		if kind == &"objective" and i == 0:
			e["progress"] = prog
		out.append(e)


## 1-line marker title: get_hud_title() if the objective has one, else the first line of
## the display text with any trailing " (...)" detail stripped, capped at 32 chars.
static func _marker_title(obj: Object, text: String) -> String:
	var t: String = ""
	if obj.has_method(&"get_hud_title"):
		t = str(obj.call(&"get_hud_title"))
	if t.is_empty():
		t = text.get_slice("\n", 0)
		var paren: int = t.rfind(" (")
		if paren > 0 and t.ends_with(")"):
			t = t.substr(0, paren)
	t = t.strip_edges()
	return t if t.length() <= 32 else t.substr(0, 31) + "."


static func _state_of(match_node: Object) -> StringName:
	if match_node == null or not is_instance_valid(match_node):
		return &""
	var v: Variant = match_node.get("state")
	return StringName(str(v)) if v != null else &""


static func _active_objective(match_node: Object) -> Object:
	var v: Variant = null
	if match_node.has_method(&"get_active_objective"):
		v = match_node.call(&"get_active_objective")
	else:
		v = match_node.get("active_objective")
	if v is Object and is_instance_valid(v):
		var o: Object = v
		if o.has_method(&"is_active") and not bool(o.call(&"is_active")):
			return null
		return o
	return null


static func _boss_info(match_node: Object) -> Dictionary:
	if match_node.has_method(&"get_boss_arena_info"):
		var v: Variant = match_node.call(&"get_boss_arena_info")
		if v is Dictionary and (v as Dictionary).get("pos") is Vector3:
			return v
	var step: Dictionary = _current_step(match_node)
	if StringName(str(step.get("kind", ""))) == &"boss":
		var bid := StringName(str(step.get("id", "")))
		var pos: Vector3 = step.get("arena", MatchRoute.arena_of(bid)) if step.get("arena") is Vector3 else MatchRoute.arena_of(bid)
		var w: Variant = match_node.get("world")
		if w is Node:
			pos = MatchUtil.snap_to_ground(w as Node, pos)
		return {"pos": pos, "boss_id": bid, "label": MatchRoute.boss_name(bid)}
	return {}


static func _current_step(match_node: Object) -> Dictionary:
	if match_node.has_method(&"get_current_step"):
		var v: Variant = match_node.call(&"get_current_step")
		if v is Dictionary:
			return v
	var r: Variant = match_node.get("route")
	var idx: Variant = match_node.get("step_index")
	if r is Dictionary and (idx is int):
		var steps: Array = (r as Dictionary).get("steps", [])
		if int(idx) >= 0 and int(idx) < steps.size() and steps[int(idx)] is Dictionary:
			return steps[int(idx)]
	return {}


static func _extraction_pos(match_node: Object) -> Variant:
	if match_node.has_method(&"get_extraction_pos"):
		var v: Variant = match_node.call(&"get_extraction_pos")
		if v is Vector3 and (v as Vector3).is_finite():
			return v
	var ec: Variant = match_node.get("extraction_controller")
	if ec is Object and is_instance_valid(ec):
		for m: StringName in [&"get_zone_pos", &"get_extraction_pos", &"get_zone_center"]:
			if (ec as Object).has_method(m):
				var p: Variant = (ec as Object).call(m)
				if p is Vector3:
					return p
		if ec is Node3D and (ec as Node3D).is_inside_tree():
			return (ec as Node3D).global_position
	var r: Variant = match_node.get("route")
	if r is Dictionary:
		var fb := StringName(str((r as Dictionary).get("final_boss", "carillon_overlord")))
		return MatchRoute.arena_of(fb)
	return null


static func _rest_stop_system(match_node: Object) -> Node:
	if match_node.has_method(&"get_rest_stop_system"):
		var v: Variant = match_node.call(&"get_rest_stop_system")
		if v is Node and is_instance_valid(v):
			return v
	var w: Variant = match_node.get("world")
	if w is Node and is_instance_valid(w):
		var n: Node = (w as Node).get_node_or_null("Systems/RestStops")
		if n != null:
			return n
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		var g: Node = (loop as SceneTree).get_first_node_in_group(&"rest_stop_system")
		if g != null:
			return g
	return null


static func _stop_name(rss: Node, stop: Node, sid: StringName) -> String:
	var d: Variant = stop.get("data")
	if d is Dictionary and (d as Dictionary).has("name"):
		return str((d as Dictionary)["name"])
	if rss.has_method(&"get_stop_data"):
		var sd: Variant = rss.call(&"get_stop_data", sid)
		if sd is Dictionary and (sd as Dictionary).has("name"):
			return str((sd as Dictionary)["name"])
	return String(sid).capitalize()


func _on_rest_stop_state_changed(stop_id: StringName, state: StringName) -> void:
	if state == &"raided":
		_raided_cache[stop_id] = true
	else:
		_raided_cache.erase(stop_id)
	if is_inside_tree():
		_accum = REFRESH_SEC  # refresh next frame


func _on_match_state_changed(state: StringName) -> void:
	set_hidden(state in HIDDEN_STATES)
	_accum = REFRESH_SEC
