extends "res://gameplay/match/objectives/ObjectiveBase.gd"
## SQUIRREL RESCUE: "Free the robo-squirrels."
## Six robo-squirrel cores are scattered on the lawns within 8-40 m of the anchor. They glow
## and bob, and a thin light column marks each one. Walk within 2 m to scoop one up (host
## proximity check). Each pickup pays the picker 25 BB through match_node.add_bb(peer, 25, &"squirrel").
## Cores are skittish: while a player is within 8 m, a core scurries away at 3.5 m/s (the last
## two cores are extra skittish at 4.5 m/s), but never goes more than 45 m from the anchor.
## Groundskeeper / drone squads guard the lawn every ~18 s. Progress = collected / 6.
## (Carry-back was considered and skipped: not cheap enough.) Wipe reset: the cores respawn at their start spots,
## and BB already paid is kept (no refunds, this is Purdue).

const CORE_COUNT: int = 6
const MIN_DIST: float = 8.0
const MAX_DIST: float = 40.0
const LEASH: float = 45.0
const PICKUP_RADIUS: float = 2.0
const FLEE_RADIUS: float = 8.0
const FLEE_SPEED: float = 3.5
const FLEE_SPEED_SKITTISH: float = 4.5
const SKITTISH_COUNT: int = 2
const BB_PER_CORE: int = 25
const GUARD_FIRST_SEC: float = 3.0
const GUARD_INTERVAL_SEC: float = 18.0
const WAVE_PRESSURE: float = 1.0
const SQUAD_TAG: StringName = &"squirrel_rescue"
const COL_GOLD := Color(0.81, 0.73, 0.57)
const COL_CORE := Color(0.35, 0.95, 1.0)
const COL_FUR := Color(0.42, 0.36, 0.3)
const LABEL_Y: float = 2.6   ## world label height: ~1.2 m above the prop top (bottom-aligned)
const SIGN_FONT: int = 26
const SIGN_PIXEL_SIZE: float = 0.0015

var start_xz: Array = []              ## Vector2 local start offsets
var core_xz: Array = []               ## Vector2 current local offsets (host authoritative)
var collected: Array = []             ## bool per core
var collected_by: Array = []          ## peer id per core (0 = not collected)
var collected_count: int = 0
var guard_waves: int = 0
var flee_enabled: bool = true
var _guard_timer: float = GUARD_FIRST_SEC
var _core_nodes: Array = []           ## Node3D per core
var _core_ground: Array = []          ## float local ground y per core
var _core_ground_xz: Array = []       ## Vector2 where ground was last sampled
var _t: float = 0.0
var _sign: Label3D = null
var _core_tags: Array = []            ## Label3D "SQUIRREL" per core
const CORE_TAG_FADE: float = 19.0
const CORE_TAG_FAR: float = 25.0


func setup(p_id: StringName, p_type: StringName, p_sector: StringName, p_anchor: Vector3, p_params: Dictionary) -> void:
	super.setup(p_id, p_type, p_sector, p_anchor, p_params)
	flee_enabled = bool(params.get("flee", true))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|%s|squirrels" % [String(p_sector), String(p_id)])
	start_xz.clear()
	var a0: float = rng.randf() * TAU
	for i: int in range(CORE_COUNT):
		var a: float = a0 + TAU * float(i) / float(CORE_COUNT) + rng.randf_range(-0.4, 0.4)
		var d: float = rng.randf_range(MIN_DIST, MAX_DIST)
		start_xz.append(Vector2(cos(a) * d, sin(a) * d))
	_reset_cores()


func _reset_cores() -> void:
	core_xz = start_xz.duplicate()
	collected.clear()
	collected_by.clear()
	for i: int in range(CORE_COUNT):
		collected.append(false)
		collected_by.append(0)
	collected_count = 0


func _label_text() -> String:
	return String(params.get("label", "the lawn"))


func get_display_text() -> String:
	if is_complete():
		return "All robo-squirrels rescued. They're already plotting against the robots."
	return "Rescue the robo-squirrels on %s\nCores %d/%d (+%d BB each)" % [_label_text(), collected_count, CORE_COUNT, BB_PER_CORE]


func core_world_pos(i: int) -> Vector3:
	var o: Vector2 = core_xz[i]
	var gy: float = anchor.y
	if i < _core_ground.size():
		gy = anchor.y + float(_core_ground[i])
	return Vector3(anchor.x + o.x, gy + 0.9, anchor.z + o.y)


## One small beam per loose core, no marker text (the lawn sign is the one floating label).
## sub_id = core index so marker ids stay stable as cores are collected.
func get_marker_points() -> Array:
	var out: Array = []
	for i: int in range(CORE_COUNT):
		if not bool(collected[i]):
			out.append({"pos": core_world_pos(i), "label": "", "sub_id": i})
	if out.is_empty():
		out.append({"pos": anchor, "label": "", "sub_id": "lawn"})
	return out


func has_world_label() -> bool:
	return true


func get_interact_points() -> Array:
	return []


func get_wave_pressure() -> float:
	return WAVE_PRESSURE


func get_spawn_focus() -> Vector3:
	return anchor


# ---- host logic --------------------------------------------------------------
func _on_activated() -> void:
	_guard_timer = GUARD_FIRST_SEC
	if is_host():
		announce(&"ann_objective_squirrel", "Robo-squirrels loose on %s. Grab the cores. Mind the teeth." % _label_text())
	_refresh_visuals()


func _host_tick(delta: float, players: Array) -> void:
	var alive: Array = []
	for p: Node in players:
		if MatchUtil.is_alive(p):
			alive.append(p)
	for i: int in range(CORE_COUNT):
		if bool(collected[i]):
			continue
		var cw: Vector3 = core_world_pos(i)
		var nearest: Node = null
		var nd2: float = INF
		for p: Node in alive:
			var pp: Vector3 = MatchUtil.pos_of(p)
			var d2: float = Vector2(pp.x - cw.x, pp.z - cw.z).length_squared()
			if d2 < nd2:
				nd2 = d2
				nearest = p
		if nearest == null:
			continue
		if nd2 <= PICKUP_RADIUS * PICKUP_RADIUS:
			_collect(i, MatchUtil.peer_of(nearest))
			continue
		if flee_enabled and nd2 <= FLEE_RADIUS * FLEE_RADIUS:
			var pp2: Vector3 = MatchUtil.pos_of(nearest)
			var away := Vector2(cw.x - pp2.x, cw.z - pp2.z)
			if away.length_squared() < 0.0001:
				away = Vector2(1, 0)
			var np: Vector2 = (core_xz[i] as Vector2) + away.normalized() * flee_speed_for(i) * delta
			if np.length() > LEASH:
				np = np.normalized() * LEASH
			core_xz[i] = np
	_tick_guards(delta)
	_refresh_visuals()
	_set_p(float(collected_count) / float(CORE_COUNT))


func _collect(i: int, peer: int) -> void:
	if bool(collected[i]):
		return
	collected[i] = true
	collected_by[i] = peer
	collected_count += 1
	if match_node != null and match_node.has_method(&"add_bb"):
		match_node.call(&"add_bb", peer, BB_PER_CORE, &"squirrel")
	_play_sfx(&"pickup_bb", core_world_pos(i))   # SoundRegistry id (pays BB, so the BB chime fits)


## The last SKITTISH_COUNT cores bolt faster.
static func flee_speed_for(i: int) -> float:
	return FLEE_SPEED_SKITTISH if i >= CORE_COUNT - SKITTISH_COUNT else FLEE_SPEED


func on_peer_left(_peer_id: int) -> void:
	pass  # no per-peer state (pickups are proximity-based)


func _tick_guards(delta: float) -> void:
	_guard_timer -= delta
	if _guard_timer > 0.0:
		return
	_guard_timer = GUARD_INTERVAL_SEC
	guard_waves += 1
	var wd: Object = get_wave_director()
	if wd == null or not wd.has_method(&"spawn_squad"):
		return
	var comp: Dictionary = {&"groundskeeper": 1, &"scooter": 2}
	if guard_waves >= 2:
		comp[&"spotlight_drone"] = 1
	if guard_waves >= 3:
		comp[&"groundskeeper"] = 2
	wd.call(&"spawn_squad", comp, anchor, {"min_dist": 20.0, "max_dist": 55.0, "tag": SQUAD_TAG, "target_pos": anchor})


func _on_completed() -> void:
	_refresh_visuals()


func _on_reset() -> void:
	if is_host():
		_reset_cores()
	guard_waves = 0
	_guard_timer = GUARD_FIRST_SEC
	_refresh_visuals()


func _on_cleanup() -> void:
	if is_host():
		var wd: Object = get_wave_director()
		if wd != null and wd.has_method(&"despawn_tag"):
			wd.call(&"despawn_tag", SQUAD_TAG)


func _get_extra_net_state() -> Dictionary:
	var c: Array = []
	var xz: Array = []
	for i: int in range(CORE_COUNT):
		c.append(1 if bool(collected[i]) else 0)
		var v: Vector2 = core_xz[i]
		xz.append(snappedf(v.x, 0.01))
		xz.append(snappedf(v.y, 0.01))
	return {"cc": c, "xz": xz}


func _apply_extra_net_state(d: Dictionary) -> void:
	var c: Variant = d.get("cc", null)
	if c is Array and (c as Array).size() == CORE_COUNT:
		var n: int = 0
		for i: int in range(CORE_COUNT):
			collected[i] = int((c as Array)[i]) != 0
			if bool(collected[i]):
				n += 1
		collected_count = n
	var xz: Variant = d.get("xz", null)
	if xz is Array and (xz as Array).size() == CORE_COUNT * 2:
		for i: int in range(CORE_COUNT):
			core_xz[i] = Vector2(float((xz as Array)[i * 2]), float((xz as Array)[i * 2 + 1]))
	_refresh_visuals()


func _play_sfx(id: StringName, pos: Vector3) -> void:
	var ad: Node = MatchUtil.get_autoload("AudioDirector")
	if ad != null and ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", id, pos)


# ---- visuals -----------------------------------------------------------------
func _build_visuals() -> void:
	_core_nodes.clear()
	_core_tags.clear()
	_core_ground.clear()
	_core_ground_xz.clear()
	var fur := _mat(COL_FUR, 0.0, 1.0, false)
	var core_m := _mat(COL_CORE, 3.5, 1.0, true)
	var beam_m := _mat(COL_CORE, 1.5, 0.18, true)
	for i: int in range(CORE_COUNT):
		_core_ground.append(_sample_ground(core_xz[i]))
		_core_ground_xz.append(core_xz[i])
		var n := Node3D.new()
		n.name = "SquirrelCore%d" % i
		var so: Vector2 = core_xz[i]
		n.position = Vector3(so.x, float(_core_ground[i]) + 0.75, so.y)
		add_child(n)
		var body := Node3D.new()
		body.name = "Body"
		n.add_child(body)
		_add_sphere(body, 0.32, Vector3(0, 0, 0), Vector3(1.0, 0.8, 1.3), fur)            # torso
		_add_sphere(body, 0.2, Vector3(0, 0.2, -0.38), Vector3.ONE, fur)                  # head
		_add_sphere(body, 0.07, Vector3(0.1, 0.42, -0.4), Vector3(0.6, 1.4, 0.6), fur)    # ear
		_add_sphere(body, 0.07, Vector3(-0.1, 0.42, -0.4), Vector3(0.6, 1.4, 0.6), fur)   # ear
		_add_sphere(body, 0.3, Vector3(0, 0.45, 0.42), Vector3(0.8, 1.6, 0.7), fur)       # bushy tail
		_add_sphere(body, 0.14, Vector3(0, 0.05, -0.02), Vector3.ONE, core_m)             # glowing core
		var beam := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.06
		cm.bottom_radius = 0.12
		cm.height = 9.0
		cm.radial_segments = 6
		cm.rings = 1
		beam.mesh = cm
		beam.position = Vector3(0, 4.5, 0)
		beam.material_override = beam_m
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.add_child(beam)
		# tiny per-core tag (fixed-size, only within CORE_TAG_FAR m while active)
		var tag := Label3D.new()
		tag.name = "CoreTag"
		tag.text = "SQUIRREL"
		tag.font_size = 18
		tag.fixed_size = true
		tag.pixel_size = 0.001
		tag.outline_size = 6
		tag.outline_modulate = Color(0, 0, 0, 0.85)
		tag.modulate = COL_CORE
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.render_priority = 8
		tag.outline_render_priority = 7
		tag.position = Vector3(0, 0.9, 0)
		tag.visible = false
		n.add_child(tag)
		_core_tags.append(tag)
		_core_nodes.append(n)
	_sign = _label(_sign_text(), SIGN_FONT)
	_sign.position = Vector3(0, LABEL_Y, 0)
	add_child(_sign)
	_refresh_visuals()


func _sign_text() -> String:
	if is_complete():
		return "ROBO-SQUIRRELS\nALL %d RESCUED" % CORE_COUNT
	return "ROBO-SQUIRRELS\nRESCUED %d/%d" % [collected_count, CORE_COUNT]


func _sample_ground(o: Vector2) -> float:
	return MatchUtil.ground_y(world, Vector2(anchor.x + o.x, anchor.z + o.y), anchor.y) - anchor.y


func _process(delta: float) -> void:
	_update_sign_fade()
	_update_core_tags()
	if _core_nodes.is_empty():
		return
	_t += delta
	for i: int in range(_core_nodes.size()):
		var n: Node3D = _core_nodes[i]
		if not n.visible:
			continue
		var target: Vector2 = core_xz[i]
		var cur := Vector2(n.position.x, n.position.z)
		var moved: Vector2 = cur.lerp(target, clampf(delta * 6.0, 0.0, 1.0))
		if (target - (_core_ground_xz[i] as Vector2)).length_squared() > 1.0:
			_core_ground[i] = _sample_ground(target)
			_core_ground_xz[i] = target
		var bob: float = sin(_t * 2.6 + float(i) * 1.3) * 0.18
		n.position = Vector3(moved.x, float(_core_ground[i]) + 0.75 + bob, moved.y)
		var body: Node3D = n.get_node_or_null(^"Body") as Node3D
		if body != null:
			body.rotation.y = _t * 1.2 + float(i)


func _update_core_tags() -> void:
	if _core_tags.is_empty():
		return
	var on: bool = not is_complete() and sign_gate_alpha() > 0.0
	var cam: Camera3D = get_viewport().get_camera_3d() if (on and is_inside_tree()) else null
	for t: Variant in _core_tags:
		var tag: Label3D = t
		if not is_instance_valid(tag):
			continue
		var a: float = 0.0
		if cam != null and tag.is_inside_tree():
			var dp: Vector3 = cam.global_position - tag.global_position
			a = core_tag_alpha(Vector2(dp.x, dp.z).length())
		tag.visible = a > 0.01
		if tag.visible:
			tag.modulate = Color(COL_CORE.r, COL_CORE.g, COL_CORE.b, a)
			tag.outline_modulate = Color(0, 0, 0, 0.85 * a)


static func core_tag_alpha(d: float) -> float:
	return clampf((CORE_TAG_FAR - d) / (CORE_TAG_FAR - CORE_TAG_FADE), 0.0, 1.0)


func _refresh_visuals() -> void:
	for i: int in range(_core_nodes.size()):
		var n: Node3D = _core_nodes[i]
		n.visible = not bool(collected[i])
		if not is_inside_tree() or not n.is_inside_tree():
			var o: Vector2 = core_xz[i]
			n.position = Vector3(o.x, float(_core_ground[i]) + 0.75, o.y)
	if _sign != null:
		_sign.text = _sign_text()


static func _add_sphere(parent: Node3D, r: float, pos: Vector3, scl: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 10
	sm.rings = 6
	mi.mesh = sm
	mi.position = pos
	mi.scale = scl
	mi.material_override = m
	parent.add_child(mi)
	return mi


static func _mat(c: Color, energy: float, alpha: float, unshaded: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.roughness = 0.8
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy
	if alpha < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _label(text: String, font_size: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = font_size
	l.fixed_size = true          # constant on-screen size: readable far away, never screen-filling
	l.pixel_size = SIGN_PIXEL_SIZE
	l.outline_size = 8
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.no_depth_test = true
	l.render_priority = 10
	l.outline_render_priority = 9
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = COL_GOLD
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM   # grows upward, away from the HUD marker
	l.line_spacing = 4.0
	return l


## Works around ObjectiveBase.set_progress's is_equal_approx early-out: float accumulation can stall
## at 0.99999x and never complete, so finish explicitly near 1.
func _set_p(p: float) -> void:
	if p >= 0.9999 and is_active():
		set_progress(1.0)
		if is_active():
			complete()
	else:
		set_progress(p)

## World label visibility (one floating label per objective, never a pile-up):
##  * gate: shown only while this objective is active AND its sector is contested; on
##    completion the done text flashes for SIGN_DONE_FLASH s (last second fades), then hides;
##  * distance (horizontal, camera -> label): hidden < 3 m, fades in 3-5 m, full to 14 m,
##    fades out 14-20 m, hidden beyond 20 m (HUD + markers cover long range);
##  * sign_stagger (set by Sector when objective anchors are close) lifts the label so two
##    labels sharing a spot never overlap.
const SIGN_HIDE_NEAR: float = 3.0
const SIGN_FADE_NEAR: float = 5.0
const SIGN_FADE_FAR: float = 14.0
const SIGN_HIDE_FAR: float = 20.0
const SIGN_DONE_FLASH: float = 4.0
const SIGN_STAGGER_M: float = 0.9
var sign_stagger: int = 0
var _sign_done_ms: int = -1


func _update_sign_fade() -> void:
	if _sign == null or not _sign.is_inside_tree():
		return
	_sign.position.y = LABEL_Y + SIGN_STAGGER_M * float(sign_stagger)
	var a: float = sign_gate_alpha()
	if a > 0.0:
		var cam: Camera3D = _sign.get_viewport().get_camera_3d()
		if cam != null:
			var dp: Vector3 = cam.global_position - _sign.global_position
			a *= sign_alpha_for_distance(Vector2(dp.x, dp.z).length())
	_sign.visible = a > 0.01
	if not _sign.visible:
		return
	var m: Color = _sign.modulate
	_sign.modulate = Color(m.r, m.g, m.b, a)
	_sign.outline_modulate = Color(0, 0, 0, 0.9 * a)


## 0..1 gate from objective/sector state (distance not included).
func sign_gate_alpha() -> float:
	if is_complete():
		var now: int = Time.get_ticks_msec()
		if _sign_done_ms == -1:
			_sign_done_ms = now
		var t: float = float(now - _sign_done_ms) / 1000.0
		return clampf(SIGN_DONE_FLASH - t, 0.0, 1.0)
	_sign_done_ms = -1
	if not is_active():
		return 0.0
	var sec: Node = get_parent()
	if sec != null and sec.has_method(&"is_contested") and not bool(sec.call(&"is_contested")):
		return 0.0
	return 1.0


static func sign_alpha_for_distance(d: float) -> float:
	var near_a: float = clampf((d - SIGN_HIDE_NEAR) / (SIGN_FADE_NEAR - SIGN_HIDE_NEAR), 0.0, 1.0)
	var far_a: float = clampf((SIGN_HIDE_FAR - d) / (SIGN_HIDE_FAR - SIGN_FADE_FAR), 0.0, 1.0)
	return near_a * far_a
