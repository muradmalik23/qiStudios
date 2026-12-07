extends "res://gameplay/match/objectives/ObjectiveBase.gd"
## FIX CONSTRUCTION: "Road Work Ahead (forever)."
## Five orange-barrel spawner clusters stand 10-30 m around the anchor. Each is a damageable
## StaticBody3D on DYNAMIC_PROPS|INTERACT_HACK with apply_damage(amount, dmg_type, source, hit_pos).
## Each has 400 HP x (1 + 0.35 per extra player). While one is standing, it coughs out a
## scooter / delivery_bot pack every ~18 s (staggered), out of sight on a 10-18 m ring around the
## cluster (visible spawns only as a fallback). Progress = destroyed / 5.
## Placement is deterministic from the objective id, so every peer builds identical props.

const SPAWNER_COUNT: int = 5
const BASE_HP: float = 400.0
const HP_PER_EXTRA_PLAYER: float = 0.35
const MIN_DIST: float = 10.0
const MAX_DIST: float = 30.0
const SPAWN_INTERVAL: float = 18.0
const RING_MIN: float = 10.0
const RING_MAX: float = 18.0
const SPAWN_STAGGER: float = 2.4
const WAVE_PRESSURE: float = 1.1
const SQUAD_TAG: StringName = &"fix_construction"
const COL_ORANGE := Color(1.0, 0.42, 0.05)
const COL_AMBER := Color(1.0, 0.68, 0.1)
const COL_WHITE := Color(0.95, 0.95, 0.92)
const COL_GOLD := Color(0.81, 0.73, 0.57)
const LABEL_Y: float = 2.6   ## world label height: ~1.2 m above the prop top (bottom-aligned)
const SIGN_FONT: int = 26
const SIGN_PIXEL_SIZE: float = 0.0015


class BarrelSpawner extends StaticBody3D:
	var owner_obj: Node = null
	var index: int = 0

	func apply_damage(amount: float, dmg_type: Variant = null, source: Variant = null, hit_pos: Variant = null) -> void:
		if owner_obj != null and is_instance_valid(owner_obj):
			owner_obj.call(&"damage_spawner", index, amount, dmg_type, source, hit_pos)


var offsets: Array = []                  ## Vector3 local offsets (xz) per spawner
var hp: Array = []                       ## current HP per spawner (host authoritative)
var max_hp: float = BASE_HP
var destroyed: int = 0
var packs_spawned: int = 0
var _timers: Array = []
var _bodies: Array = []                  ## BarrelSpawner per index
var _lamps: Array = []                   ## StandardMaterial3D per index
var _hp_bars: Array = []                 ## Node3D mesh HP bar per index (child "Fill")
var _blink_t: float = 0.0
var _sign: Label3D = null


func setup(p_id: StringName, p_type: StringName, p_sector: StringName, p_anchor: Vector3, p_params: Dictionary) -> void:
	super.setup(p_id, p_type, p_sector, p_anchor, p_params)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s|%s|barrels" % [String(p_sector), String(p_id)])
	offsets.clear()
	var a0: float = rng.randf() * TAU
	for i: int in range(SPAWNER_COUNT):
		var a: float = a0 + TAU * float(i) / float(SPAWNER_COUNT) + rng.randf_range(-0.35, 0.35)
		var d: float = rng.randf_range(MIN_DIST, MAX_DIST)
		offsets.append(Vector3(cos(a) * d, 0.0, sin(a) * d))
	_reset_hp(BASE_HP)


func _reset_hp(mhp: float) -> void:
	max_hp = mhp
	hp.clear()
	_timers.clear()
	for i: int in range(SPAWNER_COUNT):
		hp.append(max_hp)
		_timers.append(3.0 + SPAWN_STAGGER * float(i))
	destroyed = 0


func _label_text() -> String:
	return String(params.get("label", "the construction zone"))


func get_display_text() -> String:
	if is_complete():
		return "Construction zone cleared. Detour signs removed (for once)."
	return "Shut down the road work at %s\nBarrel spawners down %d/%d" % [_label_text(), destroyed, SPAWNER_COUNT]


func get_spawner_world_pos(i: int) -> Vector3:
	if i >= 0 and i < _bodies.size() and _bodies[i] != null and is_instance_valid(_bodies[i]) and (_bodies[i] as Node3D).is_inside_tree():
		return (_bodies[i] as Node3D).global_position
	return anchor + (offsets[i] as Vector3)


## One beam per live spawner, no marker text (the zone sign is the one floating label).
## sub_id = spawner index so marker ids stay stable as spawners go down.
func get_marker_points() -> Array:
	var out: Array = []
	for i: int in range(SPAWNER_COUNT):
		if float(hp[i]) > 0.0:
			out.append({"pos": get_spawner_world_pos(i), "label": "", "sub_id": i})
	if out.is_empty():
		out.append({"pos": anchor, "label": "", "sub_id": "zone"})
	return out


func has_world_label() -> bool:
	return true


func get_interact_points() -> Array:
	return []


func get_wave_pressure() -> float:
	return WAVE_PRESSURE


func get_spawn_focus() -> Vector3:
	return anchor


func is_spawner_alive(i: int) -> bool:
	return i >= 0 and i < hp.size() and float(hp[i]) > 0.0


# ---- host logic --------------------------------------------------------------
func _player_count() -> int:
	if match_node != null and match_node.has_method(&"player_count"):
		return maxi(1, int(match_node.call(&"player_count")))
	if is_inside_tree():
		return maxi(1, get_tree().get_nodes_in_group(&"player").size())
	return 1


## Host-side init happens here (not in _on_activated, which also runs on clients via net state).
func activate() -> void:
	if obj_state == ObjState.PENDING and is_host():
		_reset_hp(BASE_HP * (1.0 + HP_PER_EXTRA_PLAYER * float(_player_count() - 1)))
		announce(&"ann_objective_construction", "Five barrels. Infinite detours. Kick them over.")
	super.activate()


func _on_activated() -> void:
	_refresh_all()


## Host: damage barrel spawner i. Also called by BarrelSpawner.apply_damage.
func damage_spawner(i: int, amount: float, _dmg_type: Variant = null, _source: Variant = null, _hit_pos: Variant = null) -> void:
	if not is_host() or not is_active():
		return
	if not is_spawner_alive(i):
		return
	var mult: float = 1.0
	if _dmg_type != null and StringName(str(_dmg_type)) == &"explosive":
		mult = 1.5
	hp[i] = maxf(0.0, float(hp[i]) - maxf(0.0, amount) * mult)
	if float(hp[i]) <= 0.0:
		destroyed += 1
		_play_sfx(&"explosion_small", get_spawner_world_pos(i))   # SoundRegistry id (no dedicated barrel sfx)
	_refresh_one(i)
	_set_p(float(destroyed) / float(SPAWNER_COUNT))


func _host_tick(delta: float, _players: Array) -> void:
	var wd: Object = get_wave_director()
	for i: int in range(SPAWNER_COUNT):
		if not is_spawner_alive(i):
			continue
		_timers[i] = float(_timers[i]) - delta
		if float(_timers[i]) > 0.0:
			continue
		_timers[i] = SPAWN_INTERVAL
		packs_spawned += 1
		if wd != null and wd.has_method(&"spawn_squad"):
			var comp: Dictionary = {&"scooter": 2} if (packs_spawned % 2) == 0 else {&"delivery_bot": 1, &"scooter": 1}
			var near: Vector3 = get_spawner_world_pos(i)
			var opts: Dictionary = {"min_dist": RING_MIN, "max_dist": RING_MAX,
				"tag": SQUAD_TAG, "visible_ok": false, "target_pos": anchor}
			var got: Variant = wd.call(&"spawn_squad", comp, near, opts)
			if not (got is Array) or (got as Array).is_empty():
				# nothing hidden in the ring: fall back to visible spawns
				var opts2: Dictionary = opts.duplicate()
				opts2["visible_ok"] = true
				wd.call(&"spawn_squad", comp, near, opts2)


func _on_completed() -> void:
	_refresh_all()


func _on_reset() -> void:
	if is_host():
		_reset_hp(max_hp)
	packs_spawned = 0
	_refresh_all()


func _on_cleanup() -> void:
	if is_host():
		var wd: Object = get_wave_director()
		if wd != null and wd.has_method(&"despawn_tag"):
			wd.call(&"despawn_tag", SQUAD_TAG)


func _get_extra_net_state() -> Dictionary:
	var fr: Array = []
	for i: int in range(SPAWNER_COUNT):
		fr.append(snappedf(float(hp[i]) / maxf(1.0, max_hp), 0.001))
	return {"hp": fr, "mh": max_hp}


func _apply_extra_net_state(d: Dictionary) -> void:
	max_hp = float(d.get("mh", max_hp))
	var fr: Variant = d.get("hp", null)
	if fr is Array and (fr as Array).size() == SPAWNER_COUNT:
		var dc: int = 0
		for i: int in range(SPAWNER_COUNT):
			hp[i] = float((fr as Array)[i]) * max_hp
			if float(hp[i]) <= 0.0:
				dc += 1
		destroyed = dc
	_refresh_all()


func _play_sfx(id: StringName, pos: Vector3) -> void:
	var ad: Node = MatchUtil.get_autoload("AudioDirector")
	if ad != null and ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", id, pos)


# ---- visuals -----------------------------------------------------------------
func _build_visuals() -> void:
	_bodies.clear()
	_lamps.clear()
	_hp_bars.clear()
	var barrel_mat := _mat(COL_ORANGE, 0.25, false)
	var stripe_mat := _mat(COL_WHITE, 0.6, false)
	for i: int in range(SPAWNER_COUNT):
		var off: Vector3 = offsets[i]
		var gy: float = MatchUtil.ground_y(world, Vector2(anchor.x + off.x, anchor.z + off.z), anchor.y) - anchor.y
		var b := BarrelSpawner.new()
		b.name = "BarrelSpawner%d" % i
		b.owner_obj = self
		b.index = i
		b.collision_layer = 16 | 128   # DYNAMIC_PROPS | INTERACT_HACK
		b.collision_mask = 0
		b.position = Vector3(off.x, gy, off.z)
		b.add_to_group(&"objective_props")
		var cs := CollisionShape3D.new()
		var cyl_shape := CylinderShape3D.new()
		cyl_shape.radius = 1.4
		cyl_shape.height = 1.4
		cs.shape = cyl_shape
		cs.position = Vector3(0, 0.7, 0)
		b.add_child(cs)
		# cluster of three barrels + sawhorse sign + amber lamp
		var cluster := Node3D.new()
		cluster.name = "Visual"
		b.add_child(cluster)
		for k: int in range(3):
			var bp := Vector3(cos(TAU * k / 3.0) * 0.7, 0.0, sin(TAU * k / 3.0) * 0.7)
			_add_cyl(cluster, 0.38, 0.42, 1.05, bp + Vector3(0, 0.525, 0), barrel_mat)
			_add_cyl(cluster, 0.43, 0.43, 0.12, bp + Vector3(0, 0.35, 0), stripe_mat)
			_add_cyl(cluster, 0.41, 0.41, 0.12, bp + Vector3(0, 0.75, 0), stripe_mat)
		_add_box(cluster, Vector3(1.8, 0.35, 0.06), Vector3(0, 1.45, -0.9), _mat(COL_ORANGE, 0.5, false))
		_add_box(cluster, Vector3(0.08, 1.3, 0.08), Vector3(-0.8, 0.65, -0.9), stripe_mat)
		_add_box(cluster, Vector3(0.08, 1.3, 0.08), Vector3(0.8, 0.65, -0.9), stripe_mat)
		var lamp := _mat(COL_AMBER, 4.0, true)
		_add_sphere(cluster, 0.16, Vector3(0, 1.75, -0.9), lamp)
		_lamps.append(lamp)
		var rw_sign := _label("ROAD WORK AHEAD", 44)
		rw_sign.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		rw_sign.fixed_size = false        # painted prop text: world-sized, depth-tested
		rw_sign.no_depth_test = false
		rw_sign.pixel_size = 0.012
		rw_sign.render_priority = 0
		rw_sign.position = Vector3(0, 1.45, -0.94)
		rw_sign.rotation = Vector3(0, PI, 0)
		rw_sign.modulate = Color(0.08, 0.06, 0.02)
		rw_sign.outline_size = 0
		cluster.add_child(rw_sign)
		# HP bar: a cheap mesh bar (not a label) so each barrel carries only its painted sign
		var bar := Node3D.new()
		bar.name = "HpBar"
		bar.position = Vector3(0, 2.4, 0)
		_add_box(bar, Vector3(1.7, 0.16, 0.16), Vector3.ZERO, _mat(Color(0.08, 0.06, 0.04), 0.0, true))
		var fill := _add_box(bar, Vector3(1.6, 0.18, 0.18), Vector3.ZERO, _mat(COL_AMBER, 2.0, true))
		fill.name = "Fill"
		b.add_child(bar)
		_hp_bars.append(bar)
		add_child(b)
		_bodies.append(b)
	_sign = _label(_sign_text(), SIGN_FONT)
	_sign.position = Vector3(0, LABEL_Y, 0)
	_sign.modulate = COL_AMBER
	add_child(_sign)
	_refresh_all()


func _sign_text() -> String:
	if is_complete():
		return "ROAD WORK ZONE\nCLEARED"
	return "ROAD WORK ZONE\nBARRELS DOWN %d/%d" % [destroyed, SPAWNER_COUNT]


func _process(delta: float) -> void:
	_update_sign_fade()
	if _lamps.is_empty():
		return
	_blink_t += delta
	var on: bool = fmod(_blink_t, 0.9) < 0.45
	for i: int in range(_lamps.size()):
		var alive: bool = is_spawner_alive(i) and not is_complete()
		var m: StandardMaterial3D = _lamps[i]
		m.emission_energy_multiplier = 4.0 if (alive and on) else 0.0
		m.albedo_color = COL_AMBER if (alive and on) else Color(0.25, 0.18, 0.05)


func _refresh_all() -> void:
	for i: int in range(_bodies.size()):
		_refresh_one(i)
	if _sign != null:
		_sign.text = _sign_text()


func _refresh_one(i: int) -> void:
	if i < 0 or i >= _bodies.size():
		return
	var b: BarrelSpawner = _bodies[i]
	if b == null or not is_instance_valid(b):
		return
	var alive: bool = is_spawner_alive(i)
	b.collision_layer = (16 | 128) if alive else 0
	var vis: Node3D = b.get_node_or_null(^"Visual") as Node3D
	if vis != null:
		# knocked over when destroyed
		vis.rotation = Vector3.ZERO if alive else Vector3(deg_to_rad(80.0), float(i), 0.0)
		vis.position = Vector3.ZERO if alive else Vector3(0, 0.3, 0)
	var bar: Node3D = _hp_bars[i]
	if bar != null:
		var frac: float = clampf(float(hp[i]) / maxf(1.0, max_hp), 0.0, 1.0)
		bar.visible = alive and is_active()
		var fill: Node3D = bar.get_node_or_null(^"Fill") as Node3D
		if fill != null:
			fill.scale = Vector3(maxf(0.001, frac), 1.0, 1.0)
			fill.position = Vector3(-0.8 * (1.0 - frac), 0.0, 0.0)
	if _sign != null and i == _bodies.size() - 1:
		_sign.text = _sign_text()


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


static func _add_sphere(parent: Node3D, r: float, pos: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = 10
	sm.rings = 5
	mi.mesh = sm
	mi.position = pos
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func _mat(c: Color, energy: float, unshaded: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	else:
		m.roughness = 0.6
	if energy > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = energy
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
