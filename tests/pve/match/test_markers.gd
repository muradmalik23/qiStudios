extends SceneTree
## Markers / map-data / interactor / Eye tests. Run:
## Godot --headless --audio-driver Dummy --path . -s res://tests/pve/match/test_markers.gd

const MatchMarker3D := preload("res://gameplay/match/MatchMarker3D.gd")
const MarkerManager := preload("res://gameplay/match/MarkerManager.gd")
const SectorMapData := preload("res://gameplay/match/SectorMapData.gd")
const ObjectiveInteractor := preload("res://gameplay/match/ObjectiveInteractor.gd")
const BeaconScript := preload("res://world/WaypointBeacon3D.gd")
const EyeScript := preload("res://world/PanopticonEyeController.gd")

var _fails: int = 0
var _passes: int = 0


class FakeObjective extends Node:
	var objective_id: StringName = &"obj_a"
	var objective_type: StringName = &"hold_zone"
	var progress: float = 0.25
	var points: Array = []
	var interact: Array = []
	func get_marker_points() -> Array:
		return points
	func get_interact_points() -> Array:
		return interact
	func get_display_text() -> String:
		return "Hold the Engineering Fountain"
	func is_active() -> bool:
		return true


class FakeStop extends Node3D:
	var stop_id: StringName = &""
	var state: StringName = &"open"
	var hunger: float = 0.0
	var data: Dictionary = {}


class FakeRSS extends Node:
	var stops: Array = []
	func get_stops() -> Array:
		return stops
	func get_stop(id: StringName) -> Node:
		for s: Node in stops:
			if s.get("stop_id") == id:
				return s
		return null


class FakeMatch extends Node:
	var state: StringName = &"sector"
	var phase: StringName = &"objective"
	var route: Dictionary = {}
	var step_index: int = 0
	var objective: Object = null
	var rss: Node = null
	var sector_states: Dictionary = {}
	var current_sector: StringName = &""
	var threat: float = 0.0
	var holds: Array = []
	func get_active_objective() -> Object:
		return objective
	func get_rest_stop_system() -> Node:
		return rss
	func get_sector_state(id: StringName) -> StringName:
		return sector_states.get(id, &"locked")
	func get_current_sector_id() -> StringName:
		return current_sector
	func get_threat_level() -> float:
		return threat
	func get_boss_arena_info() -> Dictionary:
		return {"pos": Vector3(100, 0, 100), "boss_id": &"hydra_pump", "label": "Hydra Pump"}
	func get_extraction_pos() -> Vector3:
		return Vector3(-50, 0, 20)
	func request_hold(oid: StringName, sub: int, holding: bool) -> void:
		holds.append([oid, sub, holding])


class FakePlayer extends Node3D:
	var peer_id: int = 1
	var life_state: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		_passes += 1
		print("PASS: ", msg)
	else:
		_fails += 1
		print("FAIL: ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _frames(n: int) -> void:
	for i: int in n:
		await process_frame


func _run() -> void:
	await process_frame
	var scene := Node3D.new()
	scene.name = "MarkersTest"
	root.add_child(scene)
	await _test_marker_kinds(scene)
	await _test_manager_diff(scene)
	await _test_build_list(scene)
	_test_sector_map()
	await _test_beacon(scene)
	await _test_eye(scene)
	await _test_interactor(scene)
	print("RESULT: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


func _test_marker_kinds(scene: Node3D) -> void:
	var heights: Dictionary = {}
	for k: StringName in [&"objective", &"rest_stop", &"boss", &"extract", &"raid", &"hub", &"squirrel"]:
		var m := MatchMarker3D.new()
		scene.add_child(m)
		m.configure(StringName("t_" + String(k)), k, Vector3(10, 0, 5), "Label " + String(k))
		heights[k] = m.get_beam_height()
		_check(m.get("kind") == k, "marker kind %s configured" % k)
		_check(m.get_color().is_equal_approx(MatchMarker3D.kind_color(k)), "marker %s colour matches kind" % k)
		_check(m.global_position.is_equal_approx(Vector3(10, 0, 5)), "marker %s positioned" % k)
		m.set_progress(0.6)
		_check(is_equal_approx(float(m.get("progress")), 0.6), "marker %s set_progress" % k)
		m.set_progress(7.0)
		_check(is_equal_approx(float(m.get("progress")), 1.0), "marker %s progress clamped" % k)
		m.set_active(false)
		_check(m.get("active") == false, "marker %s set_active(false)" % k)
		m.queue_free()
	var gold := Color(0.8118, 0.7255, 0.5686)
	_check(MatchMarker3D.kind_color(&"objective").is_equal_approx(gold), "objective is Purdue gold #CFB991")
	_check(float(heights[&"extract"]) > float(heights[&"objective"]), "extract beam is tall")
	_check(float(heights[&"squirrel"]) < 10.0, "squirrel beam is short")
	_check(MatchMarker3D.KINDS[&"boss"]["pulse"] > MatchMarker3D.KINDS[&"objective"]["pulse"], "boss pulses faster")
	_check(MatchMarker3D.KINDS[&"raid"]["flash"] > 0.0, "raid flashes")
	var unk := MatchMarker3D.new()
	scene.add_child(unk)
	unk.configure(&"u", &"nonsense", Vector3.ZERO, "")
	_check(unk.get("kind") == &"objective", "unknown kind falls back to objective")
	_check(not unk.get_label_node().visible, "empty label hides Label3D")
	unk.queue_free()

	# proximity fade + distance label via the reference node
	var m2 := MatchMarker3D.new()
	scene.add_child(m2)
	m2.configure(&"prox", &"objective", Vector3(0, 0, 0), "Prox")
	var cam := Node3D.new()
	scene.add_child(cam)
	m2.set_reference_node(cam)
	cam.global_position = Vector3(0, 1.7, 1.0)
	await _frames(4)
	_check(m2.get_proximity_alpha() < 0.05, "marker fades out when standing on it (%.2f)" % m2.get_proximity_alpha())
	cam.global_position = Vector3(0, 1.7, 40.0)
	await _frames(12)
	_check(m2.get_proximity_alpha() > 0.95, "marker fully visible at 40 m (%.2f)" % m2.get_proximity_alpha())
	var lt: String = m2.get_label_node().text
	_check(lt.begins_with("Prox") and lt.ends_with(" m"), "label shows distance in metres: %s" % lt.replace("\n", " | "))
	_check(m2.get_label_node().no_depth_test and m2.get_label_node().fixed_size, "label is no-depth-test, fixed size")
	m2.queue_free()
	cam.queue_free()
	# shared materials per kind
	var a := MatchMarker3D.new()
	var b := MatchMarker3D.new()
	scene.add_child(a)
	scene.add_child(b)
	a.configure(&"a", &"boss", Vector3.ZERO, "")
	b.configure(&"b", &"boss", Vector3(5, 0, 0), "")
	_check((a.get_node("Beam") as MeshInstance3D).material_override == (b.get_node("Beam") as MeshInstance3D).material_override, "beam material shared per kind")
	a.queue_free()
	b.queue_free()
	await process_frame


func _test_manager_diff(scene: Node3D) -> void:
	var mm := MarkerManager.new()
	mm.set("auto_refresh", false)
	var orphan := FakeMatch.new()
	mm.set("match_node", orphan)  # never refreshed (auto_refresh off)
	scene.add_child(mm)
	var r: Dictionary = mm.sync_markers([
		{"id": &"a", "kind": &"objective", "pos": Vector3(1, 0, 1), "label": "A"},
		{"id": &"b", "kind": &"raid", "pos": Vector3(2, 0, 2), "label": "B"},
		{"id": &"c", "kind": &"hub", "pos": Vector3(3, 0, 3), "label": "C", "progress": 0.5},
	])
	_check(r["created"] == 3 and r["updated"] == 0 and r["removed"] == 0, "sync create 3: %s" % str(r))
	_check(mm.marker_count() == 3, "manager has 3 markers")
	_check(is_equal_approx(float(mm.get_marker(&"c").get("progress")), 0.5), "progress applied on create")
	var r2: Dictionary = mm.sync_markers([
		{"id": &"a", "kind": &"objective", "pos": Vector3(1, 0, 1), "label": "A"},
		{"id": &"b", "kind": &"raid", "pos": Vector3(9, 0, 9), "label": "B2"},
		{"id": &"c", "kind": &"boss", "pos": Vector3(3, 0, 3), "label": "C"},
	])
	_check(r2["created"] == 0 and r2["updated"] == 2 and r2["removed"] == 0, "sync update 2 (pos+label, kind): %s" % str(r2))
	_check(mm.get_marker(&"b").global_position.is_equal_approx(Vector3(9, 0, 9)), "marker b moved")
	_check(str(mm.get_marker(&"b").get("label_text")) == "B2", "marker b relabelled")
	_check(mm.get_marker(&"c").get("kind") == &"boss", "marker c re-kinded")
	var old_a: Node = mm.get_marker(&"a")
	var r3: Dictionary = mm.sync_markers([
		{"id": &"a", "kind": &"objective", "pos": Vector3(1, 0, 1), "label": "A"},
		{"id": &"c", "kind": &"boss", "pos": Vector3(3, 0, 3), "label": "C"},
	])
	_check(r3["removed"] == 1 and mm.marker_count() == 2 and mm.get_marker(&"b") == null, "sync remove 1: %s" % str(r3))
	_check(mm.get_marker(&"a") == old_a, "unchanged marker instance is reused")
	mm.set_hidden(true)
	_check(not mm.get_marker(&"a").visible, "set_hidden hides markers")
	mm.set_hidden(false)
	mm.clear_markers()
	orphan.free()
	_check(mm.marker_count() == 0, "clear_markers")
	mm.queue_free()
	await process_frame


func _make_fake_match(scene: Node3D) -> FakeMatch:
	var fm := FakeMatch.new()
	scene.add_child(fm)
	var obj := FakeObjective.new()
	obj.points = [Vector3(10, 0, 10), {"pos": Vector3(12, 0, 10), "label": "Valve B", "sub_id": 7}]
	fm.add_child(obj)
	fm.objective = obj
	var rss := FakeRSS.new()
	fm.add_child(rss)
	var s1 := FakeStop.new()
	s1.stop_id = &"ford"
	s1.state = &"raided"
	s1.hunger = 0.8
	s1.data = {"name": "Ford Dining Court"}
	var s2 := FakeStop.new()
	s2.stop_id = &"wiley"
	s2.state = &"open"
	s2.data = {"name": "Wiley Dining Court"}
	rss.add_child(s1)
	rss.add_child(s2)
	s1.global_position = Vector3(-30, 0, 40)
	s2.global_position = Vector3(30, 0, -40)
	rss.stops = [s1, s2]
	fm.rss = rss
	return fm


func _ids(list: Array) -> Array:
	var out: Array = []
	for e: Dictionary in list:
		out.append(String(e["id"]))
	return out


func _test_build_list(scene: Node3D) -> void:
	var fm := _make_fake_match(scene)
	var list: Array = MarkerManager.build_marker_list(fm)
	var ids: Array = _ids(list)
	_check(ids.has("obj_obj_a_0") and ids.has("obj_obj_a_7"), "objective points -> markers %s" % str(ids))
	_check(ids.has("raid_ford"), "raided stop -> raid marker")
	_check(not ids.has("stop_wiley"), "open stop hidden while an objective is active")
	for e: Dictionary in list:
		if String(e["id"]) == "raid_ford":
			_check(e["kind"] == &"raid" and String(e["label"]).contains("Ford"), "raid marker kind/label")
	fm.objective = null
	ids = _ids(MarkerManager.build_marker_list(fm))
	_check(ids.has("stop_wiley"), "open stop shown when no objective active")
	fm.phase = &"breather"
	ids = _ids(MarkerManager.build_marker_list(fm))
	_check(ids.has("hub"), "hub marker during breather")
	fm.phase = &"objective"
	fm.state = &"boss"
	ids = _ids(MarkerManager.build_marker_list(fm))
	_check(ids.has("boss_hydra_pump"), "boss arena marker in boss state %s" % str(ids))
	fm.state = &"extract"
	ids = _ids(MarkerManager.build_marker_list(fm))
	_check(ids.has("extract"), "extraction marker in extract state")
	fm.state = &"intro"
	_check(MarkerManager.build_marker_list(fm).is_empty(), "no markers during intro")
	# squirrel objective
	fm.state = &"sector"
	var sq := FakeObjective.new()
	sq.objective_id = &"sq"
	sq.objective_type = &"squirrel_rescue"
	sq.points = [Vector3(1, 0, 1), Vector3(2, 0, 2)]
	fm.add_child(sq)
	fm.objective = sq
	var sl: Array = MarkerManager.build_marker_list(fm)
	var sq_ok: bool = sl.size() >= 2
	for e: Dictionary in sl:
		if String(e["id"]).begins_with("obj_sq_") and e["kind"] != &"squirrel":
			sq_ok = false
	_check(sq_ok, "squirrel_rescue points use the squirrel kind")
	# manager refresh + intro hide
	var mm := MarkerManager.new()
	mm.set("auto_refresh", false)
	mm.set("match_node", fm)
	scene.add_child(mm)
	mm.refresh()
	_check(mm.marker_count() >= 2 and not mm.is_hidden(), "manager refresh builds markers from match (%d)" % mm.marker_count())
	fm.state = &"intro"
	mm.refresh()
	_check(mm.is_hidden(), "manager hidden during intro")
	var any_visible: bool = false
	for id: Variant in mm.get_marker_ids():
		if mm.get_marker(id).visible:
			any_visible = true
	_check(not any_visible, "all markers invisible during intro")
	mm.queue_free()
	fm.queue_free()
	await process_frame


func _test_sector_map() -> void:
	var fm := FakeMatch.new()
	fm.sector_states = {&"S1": &"liberated", &"S3": &"contested"}
	fm.current_sector = &"S3"
	fm.route = {"sectors": [&"S1", &"S3", &"S4"], "final_boss": &"carillon_overlord"}
	var data: Array = SectorMapData.build(fm)
	_check(data.size() == 7, "7 sector entries")
	var by_id: Dictionary = {}
	for e: Dictionary in data:
		by_id[e["id"]] = e
		_check((e["polygon"] as PackedVector2Array).size() >= 3, "sector %s has a polygon (%d pts)" % [e["id"], (e["polygon"] as PackedVector2Array).size()])
	_check(is_equal_approx((by_id[&"S1"]["color"] as Color).a, 0.45), "liberated alpha 0.45")
	_check((by_id[&"S1"]["color"] as Color).is_equal_approx(Color(0.8118, 0.7255, 0.5686, 0.45)), "liberated = Purdue gold")
	_check(is_equal_approx((by_id[&"S5"]["color"] as Color).a, 0.35), "locked alpha 0.35")
	_check(by_id[&"S3"]["state"] == &"contested" and by_id[&"S3"]["is_current"], "S3 contested and current")
	_check(by_id[&"S2"]["on_route"] and by_id[&"S4"]["route_index"] == 2, "route marked (S2 final arena, S4 index 2)")
	_check(not by_id[&"S6"]["on_route"], "S6 not on route")
	_check(is_equal_approx(float(by_id[&"S1"]["progress"]), 1.0), "liberated progress defaults to 1")
	var c0: Color = SectorMapData.state_color(&"contested", &"none", 0.0)
	var c1: Color = SectorMapData.state_color(&"contested", &"none", 0.4)
	_check(not is_equal_approx(c0.a, c1.a), "contested pulses")
	for mode: StringName in [&"protan", &"deutan", &"tritan"]:
		var v: Color = SectorMapData.colorblind_variant(SectorMapData.COLOR_LOCKED, mode)
		_check(not v.is_equal_approx(SectorMapData.COLOR_LOCKED) and is_equal_approx(v.a, 0.35), "colorblind %s changes locked colour, keeps alpha" % mode)
	_check(SectorMapData.colorblind_variant(Color.RED, &"none") == Color.RED, "colorblind none is identity")
	var px: Vector2 = SectorMapData.world_to_minimap(Vector2(110, 50), Vector2(100, 50), 2.0, 0.0)
	_check(px.is_equal_approx(Vector2(20, 0)), "world_to_minimap scale/offset %s" % str(px))
	var pr: Vector2 = SectorMapData.world_to_minimap(Vector2(10, 0), Vector2.ZERO, 1.0, PI * 0.5)
	_check(pr.is_equal_approx(Vector2(0, 10)), "world_to_minimap rotation %s" % str(pr))
	var sq := PackedVector2Array([Vector2(0, 0), Vector2(4, 0), Vector2(4, 4), Vector2(0, 4)])
	_check(SectorMapData.centroid(sq).is_equal_approx(Vector2(2, 2)), "centroid")
	_check(SectorMapData.build(null).size() == 7, "build(null) still returns 7 sectors")
	fm.free()


func _test_beacon(scene: Node3D) -> void:
	var b := BeaconScript.new()
	scene.add_child(b)
	b.setup(scene, null)
	await process_frame
	_check(b.get_marker() != null, "WaypointBeacon3D hosts a marker")
	b.set_target(Vector3(5, 0, 5), Color(1, 0, 0), "Go here")
	await process_frame
	_check(b.visible and b.get_marker().global_position.is_equal_approx(Vector3(5, 0, 5)), "beacon set_target shows marker at pos")
	var info: Dictionary = b.get_target_info()
	_check(info is Dictionary, "beacon get_target_info returns dictionary")
	b.set_suppressed(true)
	_check(b.is_suppressed() and not b.visible, "beacon suppressed hides")
	b.set_suppressed(false)
	_check(b.is_routed_to_hatch() == false, "beacon is_routed_to_hatch false")
	b.refresh_target(true)
	b.clear()
	await process_frame
	_check(not b.visible, "beacon clear hides")
	b.queue_free()
	await process_frame


func _test_eye(scene: Node3D) -> void:
	var fm := FakeMatch.new()
	scene.add_child(fm)
	var eye := EyeScript.new()
	eye.set_match_override(fm)
	scene.add_child(eye)
	eye.position = Vector3(0, 50, 0)
	await process_frame
	_check(eye.get_node_or_null("EyePivot/BeamPivot/PanopticonSpotLight") != null, "Eye rig has PanopticonSpotLight")
	_check(eye.get_node_or_null("EyePivot/BeamPivot/VolumetricBeamCone") != null, "Eye rig has VolumetricBeamCone")
	_check(eye.is_in_group(&"panopticon_eye"), "Eye in panopticon_eye group")
	fm.threat = 0.0
	for i: int in 60:
		eye.step_simulation(0.1)
	var calm: Dictionary = eye.get_threat_visual()
	_check(calm["mode"] == &"calm", "Eye calm at threat 0")
	var a0: float = eye.get_sweep_angle_deg()
	eye.step_simulation(0.5)
	_check(not is_equal_approx(a0, eye.get_sweep_angle_deg()), "Eye sweeps")
	fm.threat = 1.0
	for i: int in 80:
		eye.step_simulation(0.1)
	var hot: Dictionary = eye.get_threat_visual()
	_check(hot["mode"] == &"alert", "Eye alert at threat 1")
	_check((hot["color"] as Color).g < (calm["color"] as Color).g and (hot["color"] as Color).r >= 0.95, "Eye goes red with threat")
	_check(float(hot["sweep_speed_deg"]) > float(calm["sweep_speed_deg"]), "Eye sweeps faster with threat")
	fm.state = &"boss"
	var bus: Node = root.get_node_or_null("EventBus")
	_check(bus != null, "EventBus autoload present")
	if bus != null:
		bus.emit_signal(&"boss_spawned", &"hydra_pump", "Hydra Pump")
		for i: int in 20:
			eye.step_simulation(0.1)
		_check(eye.get_mode() == &"boss", "Eye boss alert after boss_spawned in boss state")
		_check(float(eye.get_threat_visual()["sweep_speed_deg"]) > 60.0, "Eye fast sweep in boss alert")
		bus.emit_signal(&"boss_defeated", &"hydra_pump")
		eye.step_simulation(0.1)
		_check(eye.get_mode() != &"boss", "boss alert clears on boss_defeated")
		bus.emit_signal(&"boss_defeated", &"carillon_overlord")
		for i: int in 40:
			eye.step_simulation(0.1)
		_check(eye.get_mode() == &"victory", "Eye victory after final boss")
		var vc: Color = eye.get_threat_visual()["color"]
		_check(vc.is_equal_approx(EyeScript.COLOR_VICTORY), "Eye golden on victory")
	# legacy stubs
	eye.set_target_player(null)
	eye.bind_bell_tower(null)
	eye.notify_coupler_destroyed(0)
	_check(eye.get_lock_progress() == 0.0 and not eye.is_tracking_player() and not eye.is_stunned(), "legacy lock/stun stubs harmless")
	_check(eye.get_remaining_couplers() == 0 and not eye.is_curse_active(), "legacy coupler/curse stubs harmless")
	eye.sweep_angle_deg = 90.0
	_check(is_equal_approx(eye.get_sweep_angle_deg(), 90.0), "legacy sweep_angle_deg setter")
	eye.queue_free()
	fm.queue_free()
	await process_frame


func _test_interactor(scene: Node3D) -> void:
	var fm := FakeMatch.new()
	scene.add_child(fm)
	var obj := FakeObjective.new()
	obj.objective_id = &"valves"
	obj.interact = [
		{"sub_id": 0, "pos": Vector3(0, 0, 0), "radius": 2.5, "prompt": "Close valve A"},
		{"sub_id": 1, "pos": Vector3(20, 0, 0), "radius": 2.5, "prompt": "Close valve B"},
	]
	fm.add_child(obj)
	fm.objective = obj
	var player := FakePlayer.new()
	player.add_to_group(&"player")
	scene.add_child(player)
	player.global_position = Vector3(50, 0, 0)
	var prompts: Array = []
	var bus: Node = root.get_node_or_null("EventBus")
	var rec := func(vis: bool, key: String, label: String) -> void: prompts.append([vis, key, label])
	if bus != null:
		bus.connect(&"interaction_prompt_changed", rec)
	var oi := ObjectiveInteractor.new()
	oi.set("match_node", fm)
	oi.set_process(false)
	scene.add_child(oi)
	oi.force_pressed = 0
	oi.tick()
	_check(prompts.is_empty() and not oi.get_hold_info()["in_range"], "no prompt out of range")
	player.global_position = Vector3(1, 0, 0)
	oi.tick()
	oi.tick()
	_check(prompts.size() == 1 and prompts[0][0] == true and prompts[0][1] == "[E]" and prompts[0][2] == "Close valve A", "prompt shown once on enter: %s" % str(prompts))
	_check(oi.get_hold_info()["prompt"] == "Close valve A", "hold info prompt")
	oi.force_pressed = 1
	oi.tick()
	oi.tick()
	_check(fm.holds.size() == 1 and fm.holds[0] == [&"valves", 0, true], "hold true sent once on press: %s" % str(fm.holds))
	var hi: Dictionary = oi.get_hold_info()
	_check(hi["active"] and hi["objective_id"] == &"valves" and hi["sub_id"] == 0, "hold info active")
	oi.force_pressed = 0
	oi.tick()
	_check(fm.holds.size() == 2 and fm.holds[1] == [&"valves", 0, false], "hold false on release")
	oi.force_pressed = 1
	oi.tick()
	player.global_position = Vector3(40, 0, 0)
	oi.tick()
	_check(fm.holds.size() == 4 and fm.holds[3] == [&"valves", 0, false], "hold false when leaving range: %s" % str(fm.holds))
	_check(prompts.size() >= 2 and prompts[prompts.size() - 1][0] == false, "prompt cleared on leave")
	var n_before: int = prompts.size()
	oi.tick()
	_check(prompts.size() == n_before, "no repeated hide emits")
	# switching sub-points releases the old hold
	player.global_position = Vector3(1, 0, 0)
	oi.tick()
	player.global_position = Vector3(20, 0, 1)
	oi.tick()
	var last: Array = fm.holds[fm.holds.size() - 1]
	_check(last == [&"valves", 1, true] and fm.holds[fm.holds.size() - 2] == [&"valves", 0, false], "switching point releases old hold, holds new: %s" % str(fm.holds.slice(-3)))
	# foreign prompt: back off
	oi.force_pressed = 0
	oi.tick()
	var n_f: int = prompts.size()
	if bus != null:
		bus.emit_signal(&"interaction_prompt_changed", true, "[F]", "Enter vehicle")
	oi.tick()
	oi.tick()
	_check(not oi.owns_prompt() and prompts.size() == n_f + 1, "does not override a foreign prompt")
	# group-based local player discovery (offline peer id 1)
	oi.set("local_player_override", null)
	_check(oi.call(&"_find_local_player") == player, "finds local player via group + peer id")
	# dead player: no prompt / hold
	player.life_state = 2
	oi.force_pressed = 1
	var nh: int = fm.holds.size()
	oi.tick()
	_check(fm.holds.size() == nh, "dead player cannot hold")
	if bus != null and bus.is_connected(&"interaction_prompt_changed", rec):
		bus.disconnect(&"interaction_prompt_changed", rec)
	oi.queue_free()
	player.queue_free()
	fm.queue_free()
	await process_frame
