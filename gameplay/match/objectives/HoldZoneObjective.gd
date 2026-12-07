extends "res://gameplay/match/objectives/ObjectiveBase.gd"
## HOLD ZONE: "Occupy the quad." Keep at least one living Boilermaker inside a
## radius-`params.radius` (default 10 m) circle for `params.duration` seconds (default 60; finales 75).
##  - progress fills only while >= 1 alive player is inside
##  - it is CONTESTED (paused) while enemies inside outnumber players inside by 4+ (1-2 player
##    squads) or 3+ (3+ player squads)
##  - it decays at 10% of the fill rate while nobody is inside (never below 0)
##  - wave pressure 1.4; the host also sends escalating squads at the zone every ~20 s
## Visuals (all peers): a gold ground ring, a progress arc that fills clockwise, a light
## pillar that shows from 100 m, and an in-world sign. One ArrayMesh is rebuilt per 2% step.

const DEFAULT_DURATION: float = 60.0
const DEFAULT_RADIUS: float = 10.0
const DECAY_FACTOR: float = 0.1
const CONTEST_MARGIN_SMALL: int = 4     ## 1-2 players
const CONTEST_MARGIN_LARGE: int = 3     ## 3+ players
const WAVE_PRESSURE: float = 1.4
const WAVE_FIRST_SEC: float = 4.0
const WAVE_INTERVAL_SEC: float = 20.0
const SQUAD_TAG: StringName = &"hold_zone"
const COL_GOLD := Color(0.81, 0.73, 0.57)
const COL_RED := Color(0.95, 0.25, 0.2)
const COL_DIM := Color(0.35, 0.33, 0.3)
const LABEL_Y: float = 2.6   ## world label height: ~1.2 m above the prop top (bottom-aligned)
const SIGN_FONT: int = 26
const SIGN_PIXEL_SIZE: float = 0.0015

var radius: float = DEFAULT_RADIUS
var duration: float = DEFAULT_DURATION
var players_inside: int = 0
var enemies_inside: int = 0
var contested: bool = false
var waves_sent: int = 0
var _wave_timer: float = WAVE_FIRST_SEC
var _arc_mesh: MeshInstance3D = null
var _ring: MeshInstance3D = null
var _pillar: MeshInstance3D = null
var _sign: Label3D = null
var _drawn_step: int = -1
var _drawn_mode: int = -1


func setup(p_id: StringName, p_type: StringName, p_sector: StringName, p_anchor: Vector3, p_params: Dictionary) -> void:
	super.setup(p_id, p_type, p_sector, p_anchor, p_params)
	radius = maxf(3.0, float(params.get("radius", DEFAULT_RADIUS)))
	duration = maxf(5.0, float(params.get("duration", DEFAULT_DURATION)))


func _label_text() -> String:
	return String(params.get("label", "the zone"))


func get_display_text() -> String:
	var secs_left: float = maxf(0.0, (1.0 - progress) * duration)
	if is_complete():
		return "%s secured. The quad is ours." % _label_text()
	var head: String = "Hold %s" % _label_text()
	if bool(params.get("finale", false)):
		head = "FINAL STAND: hold %s" % _label_text()
	# line 2 stays <= 40 chars
	if contested:
		return "%s\nCONTESTED! Clear the bots (%d vs %d)" % [head, enemies_inside, players_inside]
	if players_inside <= 0 and is_active():
		return "%s\nGet in the circle! %ds left" % [head, int(ceil(secs_left))]
	return "%s\nHolding - %ds left" % [head, int(ceil(secs_left))]


## The zone's own sign is the one floating label: marker beam only (label "").
func get_marker_points() -> Array:
	return [{"pos": anchor, "label": "", "sub_id": 0}]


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
	_wave_timer = WAVE_FIRST_SEC
	if is_host():
		announce(&"ann_objective_hold", "Hold %s. Sit on the grass. Yes, actually on it." % _label_text())
	_refresh_visuals(true)


func _host_tick(delta: float, players: Array) -> void:
	players_inside = players_within(players, anchor, radius).size()
	enemies_inside = _count_enemies_inside()
	contested = players_inside > 0 and (enemies_inside - players_inside) >= contest_margin(_squad_size(players))
	var rate: float = 1.0 / duration
	if players_inside > 0:
		if not contested:
			_set_p(progress + rate * delta)
	else:
		_set_p(maxf(0.0, progress - rate * DECAY_FACTOR * delta))
	_tick_waves(delta)
	_refresh_visuals(false)


static func contest_margin(squad: int) -> int:
	return CONTEST_MARGIN_SMALL if squad <= 2 else CONTEST_MARGIN_LARGE


func _squad_size(players: Array) -> int:
	if match_node != null and match_node.has_method(&"player_count"):
		return maxi(1, int(match_node.call(&"player_count")))
	return maxi(1, players.size())


func _tick_waves(delta: float) -> void:
	_wave_timer -= delta
	if _wave_timer > 0.0:
		return
	_wave_timer = WAVE_INTERVAL_SEC
	var wd: Object = get_wave_director()
	waves_sent += 1
	if wd == null or not wd.has_method(&"spawn_squad"):
		return
	var n: int = mini(waves_sent, 5)
	var comp: Dictionary = {&"scooter": 2 + n, &"delivery_bot": 1 + int(n / 2.0)}
	if waves_sent >= 2:
		comp[&"spotlight_drone"] = 1
	if waves_sent >= 3:
		comp[&"groundskeeper"] = 1
	if waves_sent >= 4:
		comp[&"ta_bot"] = 1
	wd.call(&"spawn_squad", comp, anchor, {"min_dist": radius + 22.0, "max_dist": radius + 55.0,
		"tag": SQUAD_TAG, "target_pos": anchor})


func _count_enemies_inside() -> int:
	if not is_inside_tree():
		return 0
	var seen: Dictionary = {}
	var c: int = 0
	var r2: float = radius * radius
	for g: StringName in [&"enemies", &"enemy"]:
		for e: Node in get_tree().get_nodes_in_group(g):
			if seen.has(e) or not (e is Node3D):
				continue
			seen[e] = true
			if not _enemy_alive(e):
				continue
			var p: Vector3 = (e as Node3D).global_position
			if Vector2(p.x - anchor.x, p.z - anchor.z).length_squared() <= r2:
				c += 1
	return c


static func _enemy_alive(e: Node) -> bool:
	if e == null or not is_instance_valid(e) or e.is_queued_for_deletion():
		return false
	if e.has_method(&"is_alive"):
		return bool(e.call(&"is_alive"))
	var d: Variant = e.get("is_dead")
	if d is bool and d:
		return false
	var f: Variant = e.get("faction")
	if f != null and StringName(str(f)) == &"player":
		return false
	return true


func _on_completed() -> void:
	contested = false
	if is_host():
		var wd: Object = get_wave_director()
		if wd != null and wd.has_method(&"despawn_tag"):
			wd.call(&"despawn_tag", SQUAD_TAG)
	_refresh_visuals(true)


func _on_reset() -> void:
	players_inside = 0
	enemies_inside = 0
	contested = false
	waves_sent = 0
	_wave_timer = WAVE_FIRST_SEC
	_refresh_visuals(true)


func _on_cleanup() -> void:
	if is_host():
		var wd: Object = get_wave_director()
		if wd != null and wd.has_method(&"despawn_tag"):
			wd.call(&"despawn_tag", SQUAD_TAG)


func _get_extra_net_state() -> Dictionary:
	return {"pi": players_inside, "ei": enemies_inside, "c": contested}


func _apply_extra_net_state(d: Dictionary) -> void:
	players_inside = int(d.get("pi", players_inside))
	enemies_inside = int(d.get("ei", enemies_inside))
	contested = bool(d.get("c", contested))
	_refresh_visuals(false)


# ---- visuals -----------------------------------------------------------------
func _build_visuals() -> void:
	_ring = MeshInstance3D.new()
	_ring.name = "Ring"
	var tor := TorusMesh.new()
	tor.inner_radius = radius - 0.25
	tor.outer_radius = radius + 0.25
	tor.rings = 48
	tor.ring_segments = 6
	_ring.mesh = tor
	_ring.scale = Vector3(1.0, 0.25, 1.0)
	_ring.position = Vector3(0, 0.08, 0)
	_ring.material_override = _mat(COL_GOLD, 1.6, 0.9)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ring)

	_arc_mesh = MeshInstance3D.new()
	_arc_mesh.name = "ProgressArc"
	_arc_mesh.position = Vector3(0, 0.12, 0)
	_arc_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_arc_mesh.material_override = _mat(COL_GOLD, 2.4, 0.55)
	add_child(_arc_mesh)

	_pillar = MeshInstance3D.new()
	_pillar.name = "Beacon"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.6
	cyl.height = 40.0
	cyl.radial_segments = 10
	cyl.rings = 1
	_pillar.mesh = cyl
	_pillar.position = Vector3(0, 20.0, 0)
	_pillar.material_override = _mat(COL_GOLD, 2.0, 0.22)
	_pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pillar)

	_sign = _label(_sign_title(), SIGN_FONT)
	_sign.position = Vector3(0, LABEL_Y, 0)
	add_child(_sign)
	_refresh_visuals(true)


func _process(_delta: float) -> void:
	_update_sign_fade()


## World label title: the slot label, upper-cased and capped so it stays one short line.
func _sign_title() -> String:
	var t: String = _label_text().to_upper()
	return t if t.length() <= 24 else t.substr(0, 23) + "."


func _refresh_visuals(force: bool) -> void:
	if _arc_mesh == null:
		return
	var step: int = int(floor(progress * 50.0))
	var mode: int = 2 if is_complete() else (1 if contested else 0)
	if not force and step == _drawn_step and mode == _drawn_mode:
		return
	_drawn_step = step
	_drawn_mode = mode
	var col: Color = COL_GOLD
	if mode == 1:
		col = COL_RED
	_arc_mesh.mesh = _build_arc(radius - 1.6, radius - 0.4, float(step) / 50.0)
	(_arc_mesh.material_override as StandardMaterial3D).albedo_color = Color(col.r, col.g, col.b, 0.55)
	(_arc_mesh.material_override as StandardMaterial3D).emission = col
	(_ring.material_override as StandardMaterial3D).emission = col if is_active() or is_complete() else COL_DIM
	_pillar.visible = not is_complete()
	if _sign != null:
		_sign.text = "%s\n%s" % [_sign_title(), get_sign_status()]
		_sign.modulate = col


## Status line of the world label. Says "HOLD" explicitly so it isn't confused with the
## HUD's sector-wide percentage.
func get_sign_status() -> String:
	if is_complete():
		return "SECURED"
	if contested:
		return "CONTESTED - HOLD %d%%" % int(progress * 100.0)
	return "HOLD %d%%" % int(progress * 100.0)


static func _build_arc(r_in: float, r_out: float, frac: float) -> ArrayMesh:
	var am := ArrayMesh.new()
	if frac <= 0.001:
		return am
	var segs: int = maxi(2, int(64.0 * frac))
	var verts := PackedVector3Array()
	var idx := PackedInt32Array()
	for i: int in range(segs + 1):
		var a: float = -PI * 0.5 + TAU * frac * float(i) / float(segs)
		var d := Vector3(cos(a), 0.0, sin(a))
		verts.append(d * r_in)
		verts.append(d * r_out)
		if i < segs:
			var b: int = i * 2
			idx.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2])
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_INDEX] = idx
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return am


static func _mat(c: Color, energy: float, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if alpha < 0.999:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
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
