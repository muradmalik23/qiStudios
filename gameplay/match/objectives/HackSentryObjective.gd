extends "res://gameplay/match/objectives/ObjectiveBase.gd"
## HACK SENTRY: "Approve the Duo push."
## A BoilerKey-themed Turnstile Sentry guards the slot. The host spawns one real `sentry`
## enemy next to the terminal (if a WaveDirector exists) plus guard squads every 15 s.
##
## RULE (documented for design):
##  - Hold interact within 3 m of the terminal ("Approve Duo push...").
##  - Hack time is 14 s while the sentry is healthy, and 7 s once it is SOFTENED:
##    the real sentry is below 50% HP, EMP-stunned, or dead. With no real sentry,
##    the terminal prop itself counts (shoot it below 50%).
##  - Each extra holder adds +50% speed (capped at 2x). Releasing loses 8% per second.
##  - On success the sentry flips to the player side for 30 s (set_faction / IFF quickhack,
##    guarded). The terminal also turns gold and zaps the nearest bot every 0.6 s for 30 s.
##    The sign reads "PUSH SENT TO YOUR DEVICE" (Match announces completion centrally).
##  - A disconnecting peer's hold is dropped via on_peer_left().
## Expected time: ~60-90 s including guard waves.

const HOLD_RADIUS: float = 3.0
const HACK_SEC_HEALTHY: float = 14.0
const HACK_SEC_SOFT: float = 7.0
const DECAY_PER_SEC: float = 0.08
const SOFT_HP_RATIO: float = 0.5
const FRIENDLY_SEC: float = 30.0
const ZAP_INTERVAL: float = 0.6
const ZAP_RANGE: float = 25.0
const ZAP_DAMAGE: float = 30.0
const GUARD_FIRST_SEC: float = 2.0
const GUARD_INTERVAL_SEC: float = 15.0
const PROP_BASE_HP: float = 400.0
const WAVE_PRESSURE: float = 1.2
const SQUAD_TAG: StringName = &"hack_sentry"
const SENTRY_OFFSET := Vector3(5.0, 0.0, 3.0)
const COL_GOLD := Color(0.81, 0.73, 0.57)
const COL_RED := Color(1.0, 0.18, 0.15)
const COL_DUO := Color(0.42, 0.85, 0.35)
const COL_STEEL := Color(0.22, 0.24, 0.27)
const LABEL_Y: float = 3.9   ## world label height: ~1.2 m above the prop top (bottom-aligned)
const SIGN_FONT: int = 26
const SIGN_PIXEL_SIZE: float = 0.0015


class TerminalBody extends StaticBody3D:
	var owner_obj: Node = null

	func apply_damage(amount: float, dmg_type: Variant = null, source: Variant = null, hit_pos: Variant = null) -> void:
		if owner_obj != null and is_instance_valid(owner_obj):
			owner_obj.call(&"_on_prop_damaged", amount, dmg_type, source, hit_pos)


var holders: Dictionary = {}            ## peer_id -> true while holding (host)
var active_holders: int = 0
var softened: bool = false
var prop_max_hp: float = PROP_BASE_HP
var prop_hp: float = PROP_BASE_HP
var friendly_left: float = 0.0
var guard_waves: int = 0
var sentry_node: Node = null
var _guard_timer: float = GUARD_FIRST_SEC
var _zap_timer: float = 0.0
var _body: TerminalBody = null
var _head: Node3D = null
var _arms: Node3D = null
var _eye_mat: StandardMaterial3D = null
var _screen_mat: StandardMaterial3D = null
var _sign: Label3D = null
var _zap_line: MeshInstance3D = null
var _zap_fade: float = 0.0


func _label_text() -> String:
	return String(params.get("label", "the Turnstile Sentry"))


func required_time() -> float:
	return HACK_SEC_SOFT if softened else HACK_SEC_HEALTHY


func get_display_text() -> String:
	if is_complete():
		if friendly_left > 0.0:
			return "Sentry approved - it's on our side for %ds" % int(ceil(friendly_left))
		return "Sentry hacked. Push accepted."
	var t: float = progress * required_time()
	var base: String = "Hack the Turnstile Sentry at %s (%.0f/%.0f s)" % [_label_text(), t, required_time()]
	# line 2 stays <= 40 chars
	if not softened:
		base += "\nTip: shoot it <50%% or EMP: %.0f s hack" % HACK_SEC_SOFT
	elif active_holders <= 0:
		base += "\nShields down - hold [E] at the terminal"
	return base


## The prop's own sign is the one floating label: marker beam only (label "").
func get_marker_points() -> Array:
	return [{"pos": anchor, "label": "", "sub_id": 0}]


func has_world_label() -> bool:
	return true


func get_interact_points() -> Array:
	if is_complete():
		return []
	return [{"sub_id": 0, "pos": anchor + Vector3(0, 1.2, 0), "radius": HOLD_RADIUS,
		"prompt": "Hold [E] Approve Duo push", "hold": true}]


func on_interact_hold(peer_id: int, sub_id: int, holding: bool) -> void:
	if sub_id != 0:
		return
	if holding:
		holders[peer_id] = true
	else:
		holders.erase(peer_id)


## Match calls this when a peer disconnects: drop their hold.
func on_peer_left(peer_id: int) -> void:
	holders.erase(peer_id)


func get_wave_pressure() -> float:
	return WAVE_PRESSURE


func get_spawn_focus() -> Vector3:
	return anchor


# ---- host logic --------------------------------------------------------------
func _scaled_prop_hp() -> float:
	var mult: float = 1.0
	if match_node != null and match_node.has_method(&"get_scaling"):
		var v: Variant = match_node.call(&"get_scaling", &"elite_hp")
		if v is float or v is int:
			mult = maxf(0.25, float(v))
	return PROP_BASE_HP * mult


## Host-side init happens here (not in _on_activated, which also runs on clients via net state).
func activate() -> void:
	if obj_state == ObjState.PENDING and is_host():
		prop_max_hp = _scaled_prop_hp()
		prop_hp = prop_max_hp
		_guard_timer = GUARD_FIRST_SEC
		var wd: Object = get_wave_director()
		if wd != null and wd.has_method(&"spawn_at"):
			var n: Variant = wd.call(&"spawn_at", &"sentry", anchor + SENTRY_OFFSET, {"tag": SQUAD_TAG, "force": true})
			if n is Node:
				sentry_node = n
		announce(&"ann_objective_hack", "A Turnstile Sentry wants two-factor. Give it two factors of lead.")
	super.activate()


func _on_activated() -> void:
	_refresh_visuals()


func _host_tick(delta: float, players: Array) -> void:
	softened = _compute_softened()
	# validate holders: alive, within radius
	var valid: int = 0
	for p: Node in players_within(players, anchor, HOLD_RADIUS + 0.5):
		if holders.has(MatchUtil.peer_of(p)):
			valid += 1
	active_holders = valid
	if valid > 0:
		var mult: float = minf(2.0, 1.0 + 0.5 * float(valid - 1))
		_set_p(progress + delta * mult / required_time())
	else:
		_set_p(maxf(0.0, progress - DECAY_PER_SEC * delta))
	_tick_guards(delta)
	_refresh_visuals()


func _compute_softened() -> bool:
	if sentry_node != null:
		if not is_instance_valid(sentry_node) or sentry_node.is_queued_for_deletion():
			return true
		if sentry_node.has_method(&"is_alive") and not bool(sentry_node.call(&"is_alive")):
			return true
		if sentry_node.has_method(&"is_emp_stunned") and bool(sentry_node.call(&"is_emp_stunned")):
			return true
		if sentry_node.has_method(&"get_hp_ratio"):
			return float(sentry_node.call(&"get_hp_ratio")) < SOFT_HP_RATIO
		return false
	return prop_hp < prop_max_hp * SOFT_HP_RATIO


func _tick_guards(delta: float) -> void:
	_guard_timer -= delta
	if _guard_timer > 0.0:
		return
	_guard_timer = GUARD_INTERVAL_SEC
	guard_waves += 1
	var wd: Object = get_wave_director()
	if wd == null or not wd.has_method(&"spawn_squad"):
		return
	var comp: Dictionary = {&"delivery_bot": 2, &"scooter": 2}
	if guard_waves >= 2:
		comp[&"ta_bot"] = 1
	if guard_waves >= 3:
		comp[&"spotlight_drone"] = 1
	wd.call(&"spawn_squad", comp, anchor, {"min_dist": 18.0, "max_dist": 45.0, "tag": SQUAD_TAG, "target_pos": anchor})


func _on_prop_damaged(amount: float, _dmg_type: Variant, _source: Variant, _hit_pos: Variant) -> void:
	if not is_host() or is_complete():
		return
	var mult: float = 1.0
	if _dmg_type != null and StringName(str(_dmg_type)) == &"emp":
		mult = 2.5
	prop_hp = maxf(0.0, prop_hp - maxf(0.0, amount) * mult)


func _on_completed() -> void:
	softened = true
	friendly_left = FRIENDLY_SEC
	holders.clear()
	active_holders = 0
	if is_host():
		_flip_sentry()
		_play_sfx(&"hack_execute")   # SoundRegistry id
	_refresh_visuals()


func _flip_sentry() -> void:
	if sentry_node == null or not is_instance_valid(sentry_node):
		return
	if sentry_node.has_method(&"set_faction"):
		sentry_node.call(&"set_faction", &"player", FRIENDLY_SEC)
	elif sentry_node.has_method(&"apply_quickhack"):
		sentry_node.call(&"apply_quickhack", &"hack_iff_frenzy", null, {"duration_sec": FRIENDLY_SEC})


func _physics_process(delta: float) -> void:
	if _zap_fade > 0.0:
		_zap_fade -= delta
		if _zap_line != null:
			_zap_line.visible = _zap_fade > 0.0
	if friendly_left <= 0.0:
		return
	friendly_left = maxf(0.0, friendly_left - delta)
	if friendly_left <= 0.0:
		_refresh_visuals()
	if not is_host() or not is_inside_tree():
		return
	_zap_timer -= delta
	if _zap_timer > 0.0:
		return
	_zap_timer = ZAP_INTERVAL
	var target: Node3D = _nearest_enemy(ZAP_RANGE)
	if target == null:
		return
	if target.has_method(&"apply_damage"):
		target.call(&"apply_damage", ZAP_DAMAGE, &"energy", self, target.global_position)
	_show_zap(target.global_position)


func _nearest_enemy(rng: float) -> Node3D:
	var best: Node3D = null
	var best_d: float = rng * rng
	var src: Vector3 = anchor + Vector3(0, 2.2, 0)
	for g: StringName in [&"enemies", &"enemy"]:
		for e: Node in get_tree().get_nodes_in_group(g):
			if e == sentry_node or not (e is Node3D) or not _enemy_alive(e):
				continue
			var d: float = (e as Node3D).global_position.distance_squared_to(src)
			if d < best_d:
				best_d = d
				best = e
	return best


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


func _on_reset() -> void:
	holders.clear()
	active_holders = 0
	_guard_timer = GUARD_FIRST_SEC
	if is_host():
		prop_hp = prop_max_hp
	softened = _compute_softened() if is_host() else softened
	_refresh_visuals()


func _on_cleanup() -> void:
	if is_host():
		var wd: Object = get_wave_director()
		if wd != null and wd.has_method(&"despawn_tag"):
			wd.call(&"despawn_tag", SQUAD_TAG)


func _get_extra_net_state() -> Dictionary:
	return {"sh": softened, "ph": prop_hp / maxf(1.0, prop_max_hp), "fr": friendly_left, "ah": active_holders}


func _apply_extra_net_state(d: Dictionary) -> void:
	softened = bool(d.get("sh", softened))
	prop_hp = float(d.get("ph", 1.0)) * prop_max_hp
	friendly_left = float(d.get("fr", friendly_left))
	active_holders = int(d.get("ah", active_holders))
	_refresh_visuals()


func _play_sfx(id: StringName) -> void:
	var ad: Node = MatchUtil.get_autoload("AudioDirector")
	if ad != null and ad.has_method(&"play_sfx"):
		var pos: Vector3 = global_position if is_inside_tree() else anchor
		ad.call(&"play_sfx", id, pos)


# ---- visuals -----------------------------------------------------------------
func _build_visuals() -> void:
	_body = TerminalBody.new()
	_body.name = "DuoTerminal"
	_body.owner_obj = self
	_body.collision_layer = 16 | 128   # DYNAMIC_PROPS | INTERACT_HACK
	_body.collision_mask = 0
	_body.add_to_group(&"objective_props")
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.6, 2.6, 1.6)
	cs.shape = bs
	cs.position = Vector3(0, 1.3, 0)
	_body.add_child(cs)
	add_child(_body)

	# plinth + turnstile column
	_add_box(_body, Vector3(2.2, 0.3, 2.2), Vector3(0, 0.15, 0), _mat(COL_STEEL, 0.0, 1.0, false))
	_add_cyl(_body, 0.35, 0.45, 1.6, Vector3(0, 1.1, 0), _mat(Color(0.55, 0.57, 0.6), 0.0, 1.0, false))
	_arms = Node3D.new()
	_arms.position = Vector3(0, 1.2, 0)
	_body.add_child(_arms)
	for i: int in range(3):
		var arm := Node3D.new()
		arm.rotation = Vector3(0, TAU * float(i) / 3.0, deg_to_rad(-20.0))
		_arms.add_child(arm)
		_add_box(arm, Vector3(1.4, 0.09, 0.09), Vector3(0.7, 0, 0), _mat(Color(0.75, 0.77, 0.8), 0.0, 1.0, false))
	# turret head with glowing eye
	_head = Node3D.new()
	_head.position = Vector3(0, 2.25, 0)
	_body.add_child(_head)
	var sph := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.55
	sm.height = 0.9
	sm.radial_segments = 16
	sm.rings = 8
	sph.mesh = sm
	sph.material_override = _mat(COL_STEEL, 0.0, 1.0, false)
	_head.add_child(sph)
	_add_box(_head, Vector3(0.18, 0.18, 1.1), Vector3(0, 0, -0.6), _mat(Color(0.1, 0.1, 0.1), 0.0, 1.0, false))
	_eye_mat = _mat(COL_RED, 3.0, 1.0, true)
	_add_box(_head, Vector3(0.5, 0.12, 0.05), Vector3(0, 0.08, -0.5), _eye_mat)
	# Duo screen: an emissive panel (colour = state); text lives only in the one world label
	_screen_mat = _mat(COL_DUO, 2.5, 1.0, true)
	_add_box(_body, Vector3(0.5, 0.32, 0.03), Vector3(0, 1.45, 0.47), _screen_mat)
	_sign = _label("TURNSTILE SENTRY\nHOLD [E] 0%", SIGN_FONT)
	_sign.position = Vector3(0, LABEL_Y, 0)
	add_child(_sign)
	# zap tracer
	_zap_line = MeshInstance3D.new()
	_zap_line.visible = false
	_zap_line.material_override = _mat(COL_GOLD, 4.0, 0.9, true)
	_zap_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_zap_line)
	_refresh_visuals()


func _process(delta: float) -> void:
	_update_sign_fade()
	if _head == null:
		return
	if is_complete() and friendly_left <= 0.0:
		return
	var spin: float = 0.6 if not is_complete() else 2.2
	_head.rotate_y(delta * spin)
	if active_holders > 0:
		_arms.rotate_y(delta * 3.0)


func _refresh_visuals() -> void:
	if _eye_mat == null:
		return
	var col: Color = COL_RED
	var screen_col: Color = COL_DUO
	if is_complete():
		col = COL_GOLD if friendly_left > 0.0 else Color(0.4, 0.4, 0.4)
		screen_col = COL_GOLD
	elif active_holders > 0:
		col = COL_DUO
	elif softened:
		col = Color(1.0, 0.6, 0.15)
		screen_col = col
	_eye_mat.emission = col
	_eye_mat.albedo_color = col
	if _screen_mat != null:
		_screen_mat.emission = screen_col
		_screen_mat.albedo_color = screen_col
	if _sign != null:
		var title: String = "SENTRY APPROVED" if is_complete() else "TURNSTILE SENTRY"
		_sign.text = "%s\n%s" % [title, get_sign_status()]
		_sign.modulate = COL_GOLD if (is_complete() or not softened) else col


## One short status line under the world label title (<= ~24 chars).
func get_sign_status() -> String:
	if is_complete():
		return "ON OUR SIDE %ds" % int(ceil(friendly_left)) if friendly_left > 0.0 else "PUSH ACCEPTED"
	var pct: int = int(progress * 100.0)
	if active_holders > 0:
		return "APPROVING... %d%%" % pct
	if softened:
		return "SHIELDS DOWN - HOLD [E] %d%%" % pct
	return "HOLD [E] %d%%" % pct


func _show_zap(to: Vector3) -> void:
	if _zap_line == null:
		return
	var from_l := Vector3(0, 2.25, 0)
	var to_l: Vector3 = to_local(to) if is_inside_tree() else to - anchor
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINES)
	im.surface_add_vertex(from_l)
	im.surface_add_vertex(to_l + Vector3(0, 1.0, 0))
	im.surface_end()
	_zap_line.mesh = im
	_zap_line.visible = true
	_zap_fade = 0.15


static func _add_box(parent: Node3D, size: Vector3, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = m
	parent.add_child(mi)
	return mi


static func _add_cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = 12
	cm.rings = 1
	mi.mesh = cm
	mi.position = pos
	mi.material_override = m
	parent.add_child(mi)
	return mi


static func _mat(c: Color, energy: float, alpha: float, unshaded: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.metallic = 0.6
		m.roughness = 0.4
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy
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
