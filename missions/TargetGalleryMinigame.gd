class_name TargetGalleryMinigame
extends Node3D
## Minigame 3 — Knoy/BIDC Railgun Target Gallery (Milestone M_CONTENT_NPCS).
## Mounted at Vector3(296.0, 0.0, -141.0) under MainWorld/InteractablesRoot as
## RailgunTargetRange (14m x 34m concrete apron, firing North -Z).
##
## Features:
## - 30s 3-wave pop-up Starship & sliding Valkyrie targets + 2 gold bonus sprints
##   strictly on PhysicsLayers.DYNAMIC_PROPS (0x10), NEVER in &"enemies".
## - 2x BullseyeWeakpoint (&"weakpoint", damage_owner), WORLD_STATIC (0x01) backstop
##   halting lorentz_railgun pierce cleanly.
## - Streak multipliers (1.0x..2.0x), Gold/Silver/Bronze (2400/1500/800) + Grit.
## - Lazy CanvasLayer HUD spawned ONLY while active, 0 active targets & 0 idle cost
##   when inactive, unconditional CampusDirector heat-suppression teardown.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")

const MINIGAME_ID: StringName = &"target_gallery"
const CANONICAL_POSITION: Vector3 = Vector3(296.0, 0.0, -141.0)
const FIRING_DECK_LOCAL: Vector3 = Vector3(0.0, 0.05, 15.0)
const CONSOLE_LOCAL: Vector3 = Vector3(-3.5, 0.0, 14.5)
const BACKSTOP_LOCAL: Vector3 = Vector3(0.0, 2.3, -16.6)

const DEFAULT_DURATION_SEC: float = 30.0
const STREAK_WINDOW_SEC: float = 3.2
const WALK_AWAY_CANCEL_DIST_M: float = 28.0
const VISIBILITY_RANGE_END_M: float = 195.0

const SCORE_GOLD: int = 2400
const SCORE_SILVER: int = 1500
const SCORE_BRONZE: int = 800

const GRIT_GOLD: int = 450
const GRIT_SILVER: int = 275
const GRIT_BRONZE: int = 150
const GRIT_COMPLETED: int = 50

const RAIL_Z_NEAR: float = 5.0
const RAIL_Z_MID: float = -3.0
const RAIL_Z_FAR: float = -11.0
const LANE_X_MIN: float = -5.2
const LANE_X_MAX: float = 5.2

signal session_started(duration_sec: float)
signal target_hit(points_awarded: int, is_bullseye: bool, streak: int, total_score: int)
signal session_finished(score: int, medal: String, grit_payout: int)
signal session_cancelled()

static var _cached_static_mesh: ArrayMesh = null
static var _cached_console_mesh: ArrayMesh = null
static var _cached_starship_mesh: ArrayMesh = null
static var _cached_valkyrie_mesh: ArrayMesh = null
static var _cached_gold_valkyrie_mesh: ArrayMesh = null
static var _cached_bullseye_mesh: SphereMesh = null


static func clear_cache() -> void:
	_cached_static_mesh = null
	_cached_console_mesh = null
	_cached_starship_mesh = null
	_cached_valkyrie_mesh = null
	_cached_gold_valkyrie_mesh = null
	_cached_bullseye_mesh = null

var _static_visuals: MeshInstance3D = null
var _backstop_body: StaticBody3D = null
var _start_console: _RangeConsoleBody = null
var _console_screen_mat: StandardMaterial3D = null
var _active_targets_root: Node3D = null

var _hud_layer: CanvasLayer = null
var _hud_timer_lbl: Label = null
var _hud_score_lbl: Label = null
var _hud_streak_lbl: Label = null
var _hud_medal_lbl: Label = null

var _session_active: bool = false
var _duration_sec: float = DEFAULT_DURATION_SEC
var _time_remaining: float = 0.0
var _elapsed_sec: float = 0.0
var _score: int = 0
var _streak: int = 0
var _best_streak: int = 0
var _hits: int = 0
var _bullseyes: int = 0
var _wave_index: int = 1
var _time_since_last_hit: float = 0.0
var _spawn_cooldown: float = 0.0
var _target_seq: int = 0
var _gold_sprint_1_spawned: bool = false
var _gold_sprint_2_spawned: bool = false
var _dual_pierce_spawned: bool = false
var _active_actor: Node3D = null
var _actor_was_on_deck: bool = false

var _rng := RandomNumberGenerator.new()


# ==============================================================================
# Inner Helper Classes (Console Interactable & Dynamic Range Target)
# ==============================================================================

class _RangeConsoleBody extends StaticBody3D:
	var owner_range: TargetGalleryMinigame = null

	func can_interact(_actor: Variant = null) -> bool:
		return owner_range != null and is_instance_valid(owner_range)

	func get_interaction_key_hint() -> String:
		return "[E]"

	func get_interaction_prompt() -> String:
		if owner_range != null and is_instance_valid(owner_range) and owner_range.is_session_active():
			return "Cancel Railgun Target Range"
		return "Start Railgun Target Range (30s)"

	## Mandatory CyberDeck friendly immunity: prevents quickhack fallback to interact().
	func apply_quickhack(
		_hack_id: StringName,
		_source: Variant = null,
		_params: Dictionary = {}
	) -> bool:
		return false

	func interact(actor: Node = null) -> bool:
		if owner_range == null or not is_instance_valid(owner_range):
			return false
		if owner_range.is_session_active():
			owner_range.cancel_session()
			return true
		return owner_range.start_session(actor, false, DEFAULT_DURATION_SEC)


class _RangeTargetNode extends Node3D:
	signal target_scored(
		target_node: Node3D,
		is_weakpoint: bool,
		base_points: int,
		hit_pos: Vector3,
		damage_type: StringName
	)
	signal target_expired(target_node: Node3D)

	var archetype: StringName = &"starship_popup"
	var base_points: int = 100
	var max_lifetime: float = 4.5
	var elapsed: float = 0.0
	var slide_speed: float = 0.0
	var slide_dir: float = 1.0
	var base_y: float = 1.15
	var hinge_duration: float = 0.22
	var _destroyed: bool = false
	var _expired: bool = false

	func is_destroyed() -> bool:
		return _destroyed

	func step_target(dt: float) -> void:
		if _destroyed or _expired or not is_finite(dt) or dt <= 0.0:
			return
		elapsed += dt
		if archetype == &"starship_popup":
			var rise_t: float = clampf(elapsed / maxf(0.05, hinge_duration), 0.0, 1.0)
			var smooth_t: float = rise_t * rise_t * (3.0 - 2.0 * rise_t)
			rotation.x = lerpf(-PI * 0.5, 0.0, smooth_t)
		else:
			position.x += slide_speed * slide_dir * dt
			if position.x >= LANE_X_MAX:
				position.x = LANE_X_MAX
				slide_dir = -1.0
			elif position.x <= LANE_X_MIN:
				position.x = LANE_X_MIN
				slide_dir = 1.0
			var hover_amp: float = 0.09 if archetype == &"gold_valkyrie_sprint" else 0.06
			position.y = base_y + sin(elapsed * 4.5) * hover_amp

		if elapsed >= max_lifetime:
			_expired = true
			target_expired.emit(self)

	func apply_weakpoint_damage(
		base_damage: float,
		_weakpoint: Node = null,
		hit_pos: Vector3 = Vector3.ZERO,
		source: Node = null,
		damage_type: StringName = &"kinetic"
	) -> float:
		return apply_damage(base_damage, hit_pos, source, damage_type, true)

	func apply_damage(
		amount: float,
		hit_pos: Vector3 = Vector3.ZERO,
		_source: Node = null,
		damage_type: StringName = &"kinetic",
		is_weakpoint: bool = false
	) -> float:
		if _destroyed or _expired or not is_finite(amount) or amount <= 0.0:
			return 0.0
		_destroyed = true
		target_scored.emit(self, is_weakpoint, base_points, hit_pos, damage_type)
		return amount * (2.0 if is_weakpoint else 1.0)


# ==============================================================================
# Lifecycle
# ==============================================================================

func _ready() -> void:
	for grp: StringName in [&"target_gallery_minigame", &"activity_hub_marker"]:
		if not is_in_group(grp):
			add_to_group(grp)

	_rng.randomize()
	_build_static_range_structure()
	_refresh_hub_metadata()

	# Zero idle cost when inactive
	set_process(false)
	set_physics_process(false)


func _exit_tree() -> void:
	_teardown_session(false)
	_set_campus_heat_suppressed(false)


func _process(delta: float) -> void:
	if not _session_active:
		set_process(false)
		return
	if not is_finite(delta) or delta <= 0.0:
		return

	var dt: float = minf(delta, 0.1)
	_elapsed_sec += dt
	_time_remaining = maxf(0.0, _time_remaining - dt)

	if _streak > 0:
		_time_since_last_hit += dt
		if _time_since_last_hit > STREAK_WINDOW_SEC:
			_streak = 0
			_time_since_last_hit = 0.0

	if _check_walk_away_cancel():
		cancel_session()
		return

	_update_wave_spawner(dt)
	_step_active_targets(dt)
	_update_hud_labels()

	if _time_remaining <= 0.0:
		_finish_session()


# ==============================================================================
# Public API (Frozen Cross-Worker Contract)
# ==============================================================================

func start_session(
	actor: Node = null,
	reposition_player: bool = false,
	duration_sec: float = DEFAULT_DURATION_SEC
) -> bool:
	if _session_active:
		_teardown_session(false)

	var safe_dur: float = DEFAULT_DURATION_SEC
	if is_finite(duration_sec) and duration_sec > 0.0:
		safe_dur = clampf(duration_sec, 3.0, 180.0)

	_active_actor = _resolve_player_actor(actor)
	if reposition_player and _active_actor != null and is_instance_valid(_active_actor):
		_reposition_actor_to_firing_deck(_active_actor)

	_actor_was_on_deck = false
	if _active_actor != null and is_instance_valid(_active_actor) and _active_actor.is_inside_tree():
		var deck_pos: Vector3 = get_firing_deck_position()
		var d: float = _active_actor.global_position.distance_to(deck_pos)
		if is_finite(d) and d <= WALK_AWAY_CANCEL_DIST_M:
			_actor_was_on_deck = true

	_session_active = true
	_duration_sec = safe_dur
	_time_remaining = safe_dur
	_elapsed_sec = 0.0
	_score = 0
	_streak = 0
	_best_streak = 0
	_hits = 0
	_bullseyes = 0
	_wave_index = 1
	_time_since_last_hit = 0.0
	_spawn_cooldown = 0.45
	_gold_sprint_1_spawned = false
	_gold_sprint_2_spawned = false
	_dual_pierce_spawned = false

	_clear_active_targets()
	_set_campus_heat_suppressed(true)
	_set_console_screen_active(true)
	_spawn_hud_overlay()

	# Spawn opening Wave 1 pair immediately so targets are live on frame 1
	_spawn_target(&"starship_popup", RAIL_Z_NEAR, -2.6, 0.0)
	_spawn_target(&"starship_popup", RAIL_Z_MID, 2.4, 0.0)

	set_process(true)
	set_physics_process(false)

	_play_sfx(&"sfx_mission_start", -3.0, 1.0)
	_broadcast_range_line(
		"RAILGUN RANGE LIVE (%ds) — HIT BULLSEYES FOR 2X & CHAIN STREAKS!" % int(roundf(safe_dur)),
		4.0
	)
	_update_hud_labels()
	session_started.emit(safe_dur)
	return true


func cancel_session() -> void:
	if not _session_active:
		_set_campus_heat_suppressed(false)
		return
	_teardown_session(false)
	_play_sfx(&"hack_error", -4.0, 0.95)
	_broadcast_range_line("RAILGUN RANGE SESSION CANCELLED.", 3.0)
	session_cancelled.emit()


func is_session_active() -> bool:
	return _session_active


func get_session_state() -> Dictionary:
	var active_count: int = 0
	if _active_targets_root != null and is_instance_valid(_active_targets_root):
		for child: Node in _active_targets_root.get_children():
			if is_instance_valid(child) and not child.is_queued_for_deletion():
				active_count += 1
	return {
		"active": _session_active,
		"time_remaining": _time_remaining,
		"elapsed": _elapsed_sec,
		"score": _score,
		"streak": _streak,
		"best_streak": _best_streak,
		"multiplier": _compute_streak_multiplier(_streak),
		"hits": _hits,
		"bullseyes": _bullseyes,
		"active_target_count": active_count,
		"wave_index": _wave_index,
	}


func evaluate_medal(score: int) -> Dictionary:
	if score >= SCORE_GOLD:
		return {"medal": "gold", "grit_payout": GRIT_GOLD}
	if score >= SCORE_SILVER:
		return {"medal": "silver", "grit_payout": GRIT_SILVER}
	if score >= SCORE_BRONZE:
		return {"medal": "bronze", "grit_payout": GRIT_BRONZE}
	return {"medal": "completed", "grit_payout": GRIT_COMPLETED}


func get_firing_deck_position() -> Vector3:
	if is_inside_tree():
		return to_global(FIRING_DECK_LOCAL)
	return position + FIRING_DECK_LOCAL


func get_hub_id() -> String:
	return "target_gallery"


func get_hub_label() -> String:
	return "Railgun Target Range"


func get_minimap_world_position() -> Vector3:
	return get_firing_deck_position()


func get_active_targets() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if _active_targets_root != null and is_instance_valid(_active_targets_root):
		for ch: Node in _active_targets_root.get_children():
			if ch is Node3D and is_instance_valid(ch) and not ch.is_queued_for_deletion():
				out.append(ch as Node3D)
	return out


# ==============================================================================
# Wave Spawning, Target Physics & Scoring
# ==============================================================================

func _compute_streak_multiplier(streak_val: int) -> float:
	if streak_val >= 8:
		return 2.0
	if streak_val >= 5:
		return 1.5
	if streak_val >= 3:
		return 1.25
	return 1.0


func _update_wave_spawner(dt: float) -> void:
	if _elapsed_sec >= 20.0:
		_wave_index = 3
	elif _elapsed_sec >= 10.0:
		_wave_index = 2
	else:
		_wave_index = 1

	# Wave 3 guaranteed bonus sprints & dual-lane aligned railgun pierce pair
	if _wave_index == 3:
		if not _dual_pierce_spawned and _elapsed_sec >= 20.4:
			_dual_pierce_spawned = true
			var align_x: float = _rng.randf_range(-2.2, 2.2)
			var dir_sign: float = 1.0 if _rng.randf() >= 0.5 else -1.0
			_spawn_target(&"valkyrie_slider", RAIL_Z_MID, align_x, 3.8 * dir_sign)
			_spawn_target(&"valkyrie_slider", RAIL_Z_FAR, align_x, 3.8 * dir_sign)
		if not _gold_sprint_1_spawned and _elapsed_sec >= 21.5:
			_gold_sprint_1_spawned = true
			_spawn_target(&"gold_valkyrie_sprint", RAIL_Z_FAR, LANE_X_MIN + 0.3, 6.2)
		if not _gold_sprint_2_spawned and _elapsed_sec >= 25.5:
			_gold_sprint_2_spawned = true
			_spawn_target(&"gold_valkyrie_sprint", RAIL_Z_FAR, LANE_X_MAX - 0.3, -6.2)

	var desired_count: int = 3 if _wave_index == 1 else (4 if _wave_index == 2 else 5)
	var cur_count: int = get_active_targets().size()
	_spawn_cooldown -= dt
	if cur_count < desired_count and _spawn_cooldown <= 0.0:
		_spawn_wave_target(_wave_index)
		_spawn_cooldown = 0.65 if _wave_index == 1 else (0.50 if _wave_index == 2 else 0.38)


func _spawn_wave_target(wave: int) -> void:
	var chosen_x: float = _pick_open_lane_x()
	if wave == 1:
		var z_lane: float = RAIL_Z_NEAR if _rng.randf() < 0.55 else RAIL_Z_MID
		_spawn_target(&"starship_popup", z_lane, chosen_x, 0.0)
	elif wave == 2:
		if _rng.randf() < 0.62:
			var z_lane: float = RAIL_Z_MID if _rng.randf() < 0.5 else RAIL_Z_FAR
			var spd: float = _rng.randf_range(3.4, 4.6) * (1.0 if _rng.randf() >= 0.5 else -1.0)
			_spawn_target(&"valkyrie_slider", z_lane, chosen_x, spd)
		else:
			var z_lane_p: float = RAIL_Z_NEAR if _rng.randf() < 0.5 else RAIL_Z_MID
			_spawn_target(&"starship_popup", z_lane_p, chosen_x, 0.0)
	else:
		if _rng.randf() < 0.58:
			var z_lane_w3: float = RAIL_Z_MID if _rng.randf() < 0.5 else RAIL_Z_FAR
			var spd3: float = _rng.randf_range(4.0, 5.0) * (1.0 if _rng.randf() >= 0.5 else -1.0)
			_spawn_target(&"valkyrie_slider", z_lane_w3, chosen_x, spd3)
		else:
			var z_lane_p3: float = RAIL_Z_NEAR if _rng.randf() < 0.4 else RAIL_Z_MID
			_spawn_target(&"starship_popup", z_lane_p3, chosen_x, 0.0)


func _pick_open_lane_x() -> float:
	var active: Array[Node3D] = get_active_targets()
	var best_x: float = _rng.randf_range(-4.6, 4.6)
	var best_sep: float = -1.0
	for _attempt: int in range(6):
		var cand: float = _rng.randf_range(-4.6, 4.6)
		var min_sep: float = 999.0
		for t: Node3D in active:
			min_sep = minf(min_sep, absf(cand - t.position.x))
		if min_sep > best_sep:
			best_sep = min_sep
			best_x = cand
	return best_x


func _spawn_target(
	archetype: StringName,
	local_z: float,
	local_x: float,
	signed_speed: float
) -> Node3D:
	if _active_targets_root == null or not is_instance_valid(_active_targets_root):
		return null

	_target_seq += 1
	var target := _RangeTargetNode.new()
	target.name = "RangeTarget_%d" % _target_seq
	target.add_to_group(&"target_gallery_targets")
	target.archetype = archetype

	var body_size := Vector3(0.95, 1.15, 0.24)
	var bullseye_r: float = 0.28
	var bullseye_y: float = 0.16
	var visual_mesh: ArrayMesh = null

	if archetype == &"starship_popup":
		target.base_points = 100
		target.max_lifetime = 4.5
		target.base_y = 1.15
		target.slide_speed = 0.0
		body_size = Vector3(0.95, 1.15, 0.24)
		bullseye_r = 0.28
		bullseye_y = 0.16
		visual_mesh = _get_or_build_starship_target_mesh()
		target.rotation.x = -PI * 0.5
	elif archetype == &"gold_valkyrie_sprint":
		target.base_points = 250
		target.max_lifetime = 3.6
		target.base_y = 2.65
		target.slide_speed = absf(signed_speed) if absf(signed_speed) > 0.1 else 6.2
		target.slide_dir = -1.0 if signed_speed < 0.0 else 1.0
		body_size = Vector3(1.15, 0.78, 0.26)
		bullseye_r = 0.24
		bullseye_y = 0.0
		visual_mesh = _get_or_build_gold_valkyrie_target_mesh()
	else:
		target.base_points = 150
		target.max_lifetime = 6.0
		target.base_y = 2.35
		target.slide_speed = absf(signed_speed) if absf(signed_speed) > 0.1 else 4.0
		target.slide_dir = -1.0 if signed_speed < 0.0 else 1.0
		body_size = Vector3(1.25, 0.85, 0.26)
		bullseye_r = 0.24
		bullseye_y = 0.0
		visual_mesh = _get_or_build_valkyrie_target_mesh()

	target.position = Vector3(clampf(local_x, LANE_X_MIN, LANE_X_MAX), target.base_y, local_z)

	# Visual silhouette mesh (cast_shadow = OFF, GI disabled)
	var vis_mi := MeshInstance3D.new()
	vis_mi.name = "TargetVisualMesh"
	vis_mi.mesh = visual_mesh
	vis_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	vis_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	target.add_child(vis_mi)

	# Body collider strictly on DYNAMIC_PROPS (0x10), mask 0x00
	var body := AnimatableBody3D.new()
	body.name = "BodyCollider"
	body.sync_to_physics = false
	body.collision_layer = PhysicsLayersScript.DYNAMIC_PROPS
	body.collision_mask = 0
	body.set_meta(&"damage_owner", target)
	var body_shape_node := CollisionShape3D.new()
	body_shape_node.name = "BodyShape"
	var body_box := BoxShape3D.new()
	body_box.size = body_size
	body_shape_node.shape = body_box
	body.add_child(body_shape_node)
	target.add_child(body)

	# BullseyeWeakpoint sitting +0.14m proud toward firing deck (+Z local)
	var wp := Area3D.new()
	wp.name = "BullseyeWeakpoint"
	wp.position = Vector3(0.0, bullseye_y, 0.14)
	wp.collision_layer = PhysicsLayersScript.DYNAMIC_PROPS
	wp.collision_mask = 0
	wp.monitoring = false
	wp.monitorable = true
	wp.add_to_group(&"weakpoint")
	wp.set_meta(&"is_weakpoint", true)
	wp.set_meta(&"weakpoint_multiplier", 2.0)
	wp.set_meta(&"damage_owner", target)
	var wp_shape_node := CollisionShape3D.new()
	wp_shape_node.name = "BullseyeShape"
	var wp_sphere := SphereShape3D.new()
	wp_sphere.radius = bullseye_r
	wp_shape_node.shape = wp_sphere
	wp.add_child(wp_shape_node)

	var wp_vis := MeshInstance3D.new()
	wp_vis.name = "BullseyeVisualMesh"
	wp_vis.mesh = _get_or_build_bullseye_mesh()
	wp_vis.scale = Vector3(bullseye_r / 0.24, bullseye_r / 0.24, 0.35)
	wp_vis.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wp_vis.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	wp.add_child(wp_vis)
	target.add_child(wp)

	target.target_scored.connect(_on_target_scored)
	target.target_expired.connect(_on_target_expired)
	_active_targets_root.add_child(target)
	return target


func _step_active_targets(dt: float) -> void:
	if _active_targets_root == null or not is_instance_valid(_active_targets_root):
		return
	var children: Array[Node] = _active_targets_root.get_children()
	for ch: Node in children:
		if ch is _RangeTargetNode and is_instance_valid(ch) and not ch.is_queued_for_deletion():
			(ch as _RangeTargetNode).step_target(dt)


func _retire_target_node(target_node: Node3D) -> void:
	if target_node == null or not is_instance_valid(target_node):
		return
	target_node.visible = false
	var stack: Array[Node] = [target_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Area3D:
			var area: Area3D = cur as Area3D
			area.monitoring = false
			area.monitorable = false
			area.collision_layer = 0
			area.collision_mask = 0
		elif cur is CollisionObject3D:
			var co: CollisionObject3D = cur as CollisionObject3D
			co.collision_layer = 0
			co.collision_mask = 0
		elif cur is CollisionShape3D:
			(cur as CollisionShape3D).disabled = true
		for ch: Node in cur.get_children():
			stack.append(ch)
	target_node.queue_free()


func _on_target_scored(
	target_node: Node3D,
	is_weakpoint: bool,
	base_points: int,
	_hit_pos: Vector3,
	_damage_type: StringName
) -> void:
	if not _session_active:
		_retire_target_node(target_node)
		return

	_hits += 1
	if is_weakpoint:
		_bullseyes += 1

	_streak += 1
	_best_streak = maxi(_best_streak, _streak)
	_time_since_last_hit = 0.0

	var mult: float = _compute_streak_multiplier(_streak)
	var wp_mult: float = 2.0 if is_weakpoint else 1.0
	var awarded: int = int(roundf(float(base_points) * wp_mult * mult))
	_score += awarded

	if is_weakpoint:
		_play_sfx(&"weakpoint_crit", -2.5, clampf(1.0 + float(_streak) * 0.03, 1.0, 1.35))
	else:
		_play_sfx(&"enemy_death", -5.0, clampf(1.05 + float(_streak) * 0.025, 1.05, 1.32))

	_retire_target_node(target_node)

	_update_hud_labels()
	target_hit.emit(awarded, is_weakpoint, _streak, _score)


func _on_target_expired(target_node: Node3D) -> void:
	if _session_active:
		_streak = 0
		_time_since_last_hit = 0.0
	_retire_target_node(target_node)
	if _session_active:
		_update_hud_labels()


func _finish_session() -> void:
	var final_score: int = _score
	var final_streak: int = _best_streak
	var final_hits: int = _hits
	var final_bullseyes: int = _bullseyes

	var eval: Dictionary = evaluate_medal(final_score)
	var medal: String = String(eval.get("medal", "completed"))
	var grit: int = int(eval.get("grit_payout", GRIT_COMPLETED))

	_teardown_session(false)
	_commit_results(final_score, medal, grit, final_streak, final_hits, final_bullseyes)

	_play_sfx(&"sfx_mission_complete", -2.0, 1.0)
	_broadcast_range_line(
		"RAILGUN GALLERY — %d PTS [%s] | +%d GRIT!" % [final_score, medal.to_upper(), grit],
		5.0
	)
	session_finished.emit(final_score, medal, grit)


func _commit_results(
	final_score: int,
	medal: String,
	grit: int,
	best_streak: int,
	total_hits: int,
	total_bullseyes: int
) -> void:
	var gs: Node = _get_autoload(&"GameState")
	if gs != null:
		if gs.has_method(&"record_minigame_result"):
			gs.call(
				&"record_minigame_result",
				MINIGAME_ID,
				final_score,
				medal,
				final_score >= SCORE_BRONZE,
				best_streak,
				{
					"total_hits": total_hits,
					"total_bullseyes": total_bullseyes,
				}
			)
		elif "side_activity_records" in gs:
			var rec_var: Variant = gs.get("side_activity_records")
			if rec_var is Dictionary:
				var records: Dictionary = rec_var as Dictionary
				var key: String = "minigame_target_gallery"
				var prev: Dictionary = records.get(key, {}) as Dictionary
				var prev_best: int = int(prev.get("best_score", 0))
				var prev_medal: String = String(prev.get("best_medal", ""))
				records[key] = {
					"plays": int(prev.get("plays", 0)) + 1,
					"best_score": maxi(prev_best, final_score),
					"best_medal": _higher_medal(prev_medal, medal),
					"best_streak": maxi(int(prev.get("best_streak", 0)), best_streak),
					"total_hits": int(prev.get("total_hits", 0)) + total_hits,
					"total_bullseyes": int(prev.get("total_bullseyes", 0)) + total_bullseyes,
				}
		if grit > 0 and gs.has_method(&"add_grit_tokens"):
			gs.call(&"add_grit_tokens", grit)

	var bus: Node = _get_autoload(&"EventBus")
	if bus != null and bus.has_signal(&"minigame_completed"):
		bus.emit_signal(&"minigame_completed", MINIGAME_ID, final_score, medal, grit)


func _higher_medal(a: String, b: String) -> String:
	var rank: Dictionary = {"": 0, "completed": 1, "bronze": 2, "silver": 3, "gold": 4}
	return b if int(rank.get(b.to_lower(), 0)) >= int(rank.get(a.to_lower(), 0)) else a


func _teardown_session(keep_heat_flag: bool = false) -> void:
	_session_active = false
	_time_remaining = 0.0
	_active_actor = null
	_actor_was_on_deck = false

	_clear_active_targets()
	_free_hud_overlay()
	_set_console_screen_active(false)
	if not keep_heat_flag:
		_set_campus_heat_suppressed(false)

	set_process(false)
	set_physics_process(false)


func _clear_active_targets() -> void:
	if _active_targets_root == null or not is_instance_valid(_active_targets_root):
		return
	for child: Node in _active_targets_root.get_children():
		if not is_instance_valid(child) or child.is_queued_for_deletion():
			continue
		_active_targets_root.remove_child(child)
		child.free()


func _check_walk_away_cancel() -> bool:
	var p: Node3D = _resolve_player_actor(_active_actor)
	if p == null or not is_instance_valid(p) or not p.is_inside_tree():
		return false
	if not p.global_position.is_finite():
		return false
	var dist: float = p.global_position.distance_to(get_firing_deck_position())
	if not is_finite(dist):
		return false
	if dist <= WALK_AWAY_CANCEL_DIST_M:
		_actor_was_on_deck = true
		return false
	return _actor_was_on_deck and dist > WALK_AWAY_CANCEL_DIST_M


func _reposition_actor_to_firing_deck(actor: Node3D) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	var seated: bool = false
	if actor.has_method(&"is_in_vehicle") and bool(actor.call(&"is_in_vehicle")):
		seated = true
	elif "_in_vehicle_seat" in actor and bool(actor.get("_in_vehicle_seat")):
		seated = true
	if seated:
		if actor.has_method(&"exit_vehicle"):
			actor.call(&"exit_vehicle")
		elif actor.has_method(&"try_exit_vehicle"):
			actor.call(&"try_exit_vehicle")
	var deck_pos: Vector3 = get_firing_deck_position()
	var target_pos := Vector3(deck_pos.x, deck_pos.y + 0.10, deck_pos.z)
	if actor.is_inside_tree():
		if actor.has_method(&"_teleport_jolt_kinematic"):
			actor.call(&"_teleport_jolt_kinematic", target_pos, rotation.y)
		else:
			actor.global_position = target_pos
			actor.global_rotation = Vector3(0.0, rotation.y, 0.0)
	else:
		actor.position = target_pos
		actor.rotation = Vector3(0.0, rotation.y, 0.0)
	if actor is CharacterBody3D:
		(actor as CharacterBody3D).velocity = Vector3.ZERO


func _set_campus_heat_suppressed(suppressed: bool) -> void:
	var cd: Node = _get_autoload(&"CampusDirector")
	if cd == null:
		return
	if cd.has_method(&"set_weapon_discharge_heat_suppressed"):
		cd.call(&"set_weapon_discharge_heat_suppressed", suppressed)
	elif "weapon_discharge_heat_suppressed" in cd:
		cd.set("weapon_discharge_heat_suppressed", suppressed)


# ==============================================================================
# Lazy HUD Overlay (Mounted ONLY While Session Active)
# ==============================================================================

func _spawn_hud_overlay() -> void:
	_free_hud_overlay()
	if not is_inside_tree():
		return

	_hud_layer = CanvasLayer.new()
	_hud_layer.name = "RangeHudLayer"
	_hud_layer.layer = 11

	var panel := PanelContainer.new()
	panel.name = "RangeHudPanel"
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.0
	panel.anchor_bottom = 0.0
	panel.offset_left = -230.0
	panel.offset_right = 230.0
	panel.offset_top = 78.0
	panel.offset_bottom = 146.0
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var tf: GDScript = _load_theme_factory()
	var col_gold := Color(0.847, 0.710, 0.416, 1.0)
	var col_gold_bright := Color(0.941, 0.769, 0.318, 1.0)
	var col_cyan := Color(0.306, 0.886, 1.0, 1.0)
	var col_text := Color(0.957, 0.949, 0.925, 1.0)

	if tf != null and tf.has_method(&"apply_glass_panel"):
		tf.call(&"apply_glass_panel", panel, col_gold, {"pad_h": 14.0, "pad_v": 8.0})
	else:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.03, 0.05, 0.08, 0.88)
		sb.border_color = col_gold
		sb.set_border_width_all(2)
		sb.content_margin_left = 14.0
		sb.content_margin_right = 14.0
		sb.content_margin_top = 8.0
		sb.content_margin_bottom = 8.0
		panel.add_theme_stylebox_override(&"panel", sb)

	var vbox := VBoxContainer.new()
	vbox.name = "RangeHudBox"
	vbox.add_theme_constant_override(&"separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(vbox)

	var top_row := HBoxContainer.new()
	top_row.name = "TopRow"
	top_row.add_theme_constant_override(&"separation", 18)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(top_row)

	_hud_timer_lbl = Label.new()
	_hud_timer_lbl.name = "RangeTimerLabel"
	_hud_timer_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_timer_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(_hud_timer_lbl)

	_hud_score_lbl = Label.new()
	_hud_score_lbl.name = "RangeScoreLabel"
	_hud_score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud_score_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_score_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(_hud_score_lbl)

	var bot_row := HBoxContainer.new()
	bot_row.name = "BottomRow"
	bot_row.add_theme_constant_override(&"separation", 18)
	bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(bot_row)

	_hud_streak_lbl = Label.new()
	_hud_streak_lbl.name = "RangeStreakLabel"
	_hud_streak_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_streak_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_row.add_child(_hud_streak_lbl)

	_hud_medal_lbl = Label.new()
	_hud_medal_lbl.name = "RangeMedalLabel"
	_hud_medal_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud_medal_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_medal_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_row.add_child(_hud_medal_lbl)

	if tf != null and tf.has_method(&"style_label"):
		tf.call(&"style_label", _hud_timer_lbl, &"mono_bold", 18, col_cyan, true)
		tf.call(&"style_label", _hud_score_lbl, &"display_bold", 18, col_gold_bright, true)
		tf.call(&"style_label", _hud_streak_lbl, &"mono_regular", 13, col_text, true)
		tf.call(&"style_label", _hud_medal_lbl, &"mono_regular", 13, col_gold, true)

	_hud_layer.add_child(panel)
	add_child(_hud_layer)


func _update_hud_labels() -> void:
	if _hud_layer == null or not is_instance_valid(_hud_layer):
		return
	if _hud_timer_lbl != null:
		_hud_timer_lbl.text = "WAVE %d  |  %04.1fs" % [_wave_index, _time_remaining]
	if _hud_score_lbl != null:
		_hud_score_lbl.text = "SCORE %d" % _score
	if _hud_streak_lbl != null:
		var mult: float = _compute_streak_multiplier(_streak)
		_hud_streak_lbl.text = "STREAK %d (%.2fx)  |  BULLSEYES %d" % [_streak, mult, _bullseyes]
	if _hud_medal_lbl != null:
		if _score >= SCORE_GOLD:
			_hud_medal_lbl.text = "GOLD LOCKED!"
		elif _score >= SCORE_SILVER:
			_hud_medal_lbl.text = "NEXT: GOLD (%d)" % SCORE_GOLD
		elif _score >= SCORE_BRONZE:
			_hud_medal_lbl.text = "NEXT: SILVER (%d)" % SCORE_SILVER
		else:
			_hud_medal_lbl.text = "NEXT: BRONZE (%d)" % SCORE_BRONZE


func _free_hud_overlay() -> void:
	if _hud_layer != null and is_instance_valid(_hud_layer):
		var parent_n: Node = _hud_layer.get_parent()
		if parent_n != null:
			parent_n.remove_child(_hud_layer)
		_hud_layer.free()
	_hud_layer = null
	_hud_timer_lbl = null
	_hud_score_lbl = null
	_hud_streak_lbl = null
	_hud_medal_lbl = null


# ==============================================================================
# Static Range Construction & Procedural Cached Meshes (0 Lights, Shadow OFF)
# ==============================================================================

func _build_static_range_structure() -> void:
	if get_node_or_null("RangeStaticVisuals") != null:
		_static_visuals = get_node_or_null("RangeStaticVisuals") as MeshInstance3D
		_backstop_body = get_node_or_null("BackstopStaticBody") as StaticBody3D
		_start_console = get_node_or_null("RangeStartConsole") as _RangeConsoleBody
		_active_targets_root = get_node_or_null("ActiveTargetsRoot") as Node3D
		return

	# 1. RangeStaticVisuals (single cached multi-surface ArrayMesh, cast_shadow = OFF, 0 lights)
	_static_visuals = MeshInstance3D.new()
	_static_visuals.name = "RangeStaticVisuals"
	_static_visuals.mesh = _get_or_build_static_range_mesh()
	_static_visuals.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_static_visuals.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	_static_visuals.visibility_range_end = VISIBILITY_RANGE_END_M
	_static_visuals.visibility_range_end_margin = 16.0
	add_child(_static_visuals)

	# 2. BackstopStaticBody (WORLD_STATIC 0x01 / 0x00, scale == ONE -> stops lorentz_railgun pierce!)
	_backstop_body = StaticBody3D.new()
	_backstop_body.name = "BackstopStaticBody"
	PhysicsLayersScript.configure_static(_backstop_body)
	var bs_shape_node := CollisionShape3D.new()
	bs_shape_node.name = "BackstopShape"
	bs_shape_node.position = BACKSTOP_LOCAL
	bs_shape_node.scale = Vector3.ONE
	var bs_box := BoxShape3D.new()
	bs_box.size = Vector3(14.0, 4.6, 0.8)
	bs_shape_node.shape = bs_box
	_backstop_body.add_child(bs_shape_node)
	add_child(_backstop_body)

	# 3. RangeStartConsole at local (-3.5, 0.0, +14.5) -> world (292.5, 0.0, -126.5)
	_start_console = _RangeConsoleBody.new()
	_start_console.name = "RangeStartConsole"
	_start_console.owner_range = self
	_start_console.position = CONSOLE_LOCAL
	_start_console.add_to_group(&"interactable")
	PhysicsLayersScript.apply(
		_start_console,
		PhysicsLayersScript.WORLD_STATIC | PhysicsLayersScript.INTERACT_HACK,
		PhysicsLayersScript.MASK_WORLD_STATIC
	)
	_start_console.set_meta(&"interaction_label", "Start Railgun Target Range (30s)")

	var con_col := CollisionShape3D.new()
	con_col.name = "ConsoleShape"
	con_col.position = Vector3(0.0, 0.68, 0.0)
	var con_box := BoxShape3D.new()
	con_box.size = Vector3(0.84, 1.36, 0.68)
	con_col.shape = con_box
	_start_console.add_child(con_col)

	var ped_mi := MeshInstance3D.new()
	ped_mi.name = "ConsolePedestalMesh"
	ped_mi.mesh = _get_or_build_console_mesh()
	ped_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ped_mi.gi_mode = GeometryInstance3D.GI_MODE_STATIC
	ped_mi.visibility_range_end = VISIBILITY_RANGE_END_M
	_start_console.add_child(ped_mi)

	var scr_mi := MeshInstance3D.new()
	scr_mi.name = "ConsoleScreenMesh"
	var scr_quad := BoxMesh.new()
	scr_quad.size = Vector3(0.54, 0.34, 0.02)
	scr_mi.mesh = scr_quad
	scr_mi.position = Vector3(0.0, 1.24, 0.16)
	scr_mi.rotation = Vector3(deg_to_rad(-22.0), 0.0, 0.0)
	scr_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scr_mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_console_screen_mat = StandardMaterial3D.new()
	_console_screen_mat.roughness = 0.25
	_console_screen_mat.emission_enabled = true
	_console_screen_mat.emission_energy_multiplier = 1.35
	_console_screen_mat.vertex_color_use_as_albedo = false
	scr_mi.material_override = _console_screen_mat
	_start_console.add_child(scr_mi)
	_set_console_screen_active(false)

	var inter_area := Area3D.new()
	inter_area.name = "InteractArea"
	inter_area.add_to_group(&"interactable")
	PhysicsLayersScript.configure_interactable(inter_area)
	inter_area.monitoring = true
	inter_area.monitorable = true
	var inter_shape := CollisionShape3D.new()
	inter_shape.name = "InteractShape"
	inter_shape.position = Vector3(0.0, 1.1, 0.0)
	var inter_box := BoxShape3D.new()
	inter_box.size = Vector3(2.8, 2.2, 2.8)
	inter_shape.shape = inter_box
	inter_area.add_child(inter_shape)
	_start_console.add_child(inter_area)
	add_child(_start_console)

	# 4. ActiveTargetsRoot (strictly 0 children when inactive!)
	_active_targets_root = Node3D.new()
	_active_targets_root.name = "ActiveTargetsRoot"
	add_child(_active_targets_root)


func _set_console_screen_active(active: bool) -> void:
	if _console_screen_mat == null:
		return
	if active:
		_console_screen_mat.albedo_color = Color(0.24, 0.86, 1.0, 1.0)
		_console_screen_mat.emission = Color(0.28, 0.88, 1.0, 1.0)
	else:
		_console_screen_mat.albedo_color = Color(0.92, 0.74, 0.32, 1.0)
		_console_screen_mat.emission = Color(0.94, 0.76, 0.32, 1.0)


func _refresh_hub_metadata() -> void:
	var deck_pos: Vector3 = get_firing_deck_position()
	set_meta(&"label", "Railgun Target Range")
	set_meta(&"id", "target_gallery")
	set_meta(&"minigame_id", MINIGAME_ID)
	set_meta(&"activity_hub", {
		"label": "Railgun Target Range",
		"id": "target_gallery",
		"minigame_id": MINIGAME_ID,
		"world_pos": deck_pos,
	})


static func _get_or_build_static_range_mesh() -> ArrayMesh:
	if _cached_static_mesh != null and _cached_static_mesh.get_surface_count() > 0:
		return _cached_static_mesh

	var st_conc := SurfaceTool.new()
	st_conc.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_gold := SurfaceTool.new()
	st_gold.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_emissive := SurfaceTool.new()
	st_emissive.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Firing deck concrete pad: X[-6.5, +6.5], Z[+13.0, +17.0], H = 0.05m
	_add_box(st_conc, Vector3(0.0, 0.025, 15.0), Vector3(13.0, 0.05, 4.0))
	# Side safety curbs along range perimeter
	_add_box(st_conc, Vector3(-6.8, 0.125, -1.6), Vector3(0.40, 0.25, 29.2))
	_add_box(st_conc, Vector3(6.8, 0.125, -1.6), Vector3(0.40, 0.25, 29.2))

	# Waist-high firing counter at Z=+12.8 with center 3.0m open lane + twin gantry posts
	_add_box(st_steel, Vector3(-4.0, 0.50, 12.8), Vector3(5.0, 1.00, 0.55))
	_add_box(st_steel, Vector3(4.0, 0.50, 12.8), Vector3(5.0, 1.00, 0.55))
	_add_box(st_gold, Vector3(-4.0, 1.02, 12.8), Vector3(5.06, 0.05, 0.60))
	_add_box(st_gold, Vector3(4.0, 1.02, 12.8), Vector3(5.06, 0.05, 0.60))
	# Twin stanchions & overhead fascia beam
	_add_box(st_steel, Vector3(-6.35, 1.60, 12.8), Vector3(0.28, 3.20, 0.28))
	_add_box(st_steel, Vector3(6.35, 1.60, 12.8), Vector3(0.28, 3.20, 0.28))
	_add_box(st_steel, Vector3(0.0, 3.12, 12.8), Vector3(13.0, 0.42, 0.34))
	_add_box(st_gold, Vector3(0.0, 3.12, 12.99), Vector3(11.6, 0.24, 0.04))

	# 3 lateral brushed-steel target rail tracks (10m Near, 18m Mid, 26m Far)
	for rz: float in [RAIL_Z_NEAR, RAIL_Z_MID, RAIL_Z_FAR]:
		_add_box(st_steel, Vector3(0.0, 0.04, rz), Vector3(11.6, 0.08, 0.26))
		_add_box(st_gold, Vector3(-5.85, 0.14, rz), Vector3(0.18, 0.28, 0.36))
		_add_box(st_gold, Vector3(5.85, 0.14, rz), Vector3(0.18, 0.28, 0.36))

	# Armored ballistic backstop wall at Z=-16.6 (14.0m W x 4.6m H x 0.8m D)
	_add_box(st_steel, BACKSTOP_LOCAL, Vector3(14.0, 4.6, 0.8))
	for px: float in [-6.5, -2.2, 2.2, 6.5]:
		_add_box(st_steel, Vector3(px, 2.3, -16.12), Vector3(0.32, 4.55, 0.22))
	# Old Gold chevron stripe across upper backstop
	_add_box(st_gold, Vector3(0.0, 4.22, -16.18), Vector3(13.6, 0.36, 0.08))
	_add_box(st_gold, Vector3(0.0, 0.38, -16.18), Vector3(13.6, 0.22, 0.08))

	# Subtle unshaded Old Gold range boundary pips (0 lights!)
	_add_box(st_emissive, Vector3(-6.35, 3.36, 12.8), Vector3(0.24, 0.08, 0.24))
	_add_box(st_emissive, Vector3(6.35, 3.36, 12.8), Vector3(0.24, 0.08, 0.24))
	_add_box(st_emissive, Vector3(0.0, 4.46, -16.16), Vector3(12.8, 0.08, 0.06))

	var mat_em := StandardMaterial3D.new()
	mat_em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_em.albedo_color = Color(0.95, 0.78, 0.34, 1.0)
	mat_em.emission_enabled = true
	mat_em.emission = Color(0.95, 0.78, 0.34, 1.0)
	mat_em.emission_energy_multiplier = 1.6
	mat_em.vertex_color_use_as_albedo = false

	var mesh := ArrayMesh.new()
	_commit_surface(mesh, st_conc, MaterialLibraryScript.get_sidewalk_concrete())
	_commit_surface(mesh, st_steel, MaterialLibraryScript.get_dark_metal())
	_commit_surface(mesh, st_gold, MaterialLibraryScript.get_bronze_gold_metal())
	_commit_surface(mesh, st_emissive, mat_em)

	_cached_static_mesh = mesh
	return mesh


static func _get_or_build_console_mesh() -> ArrayMesh:
	if _cached_console_mesh != null and _cached_console_mesh.get_surface_count() > 0:
		return _cached_console_mesh

	var st_steel := SurfaceTool.new()
	st_steel.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_gold := SurfaceTool.new()
	st_gold.begin(Mesh.PRIMITIVE_TRIANGLES)

	_add_box(st_steel, Vector3(0.0, 0.05, 0.0), Vector3(0.76, 0.10, 0.62))
	_add_box(st_steel, Vector3(0.0, 0.62, -0.02), Vector3(0.46, 1.06, 0.36))
	_add_box(st_steel, Vector3(0.0, 1.22, 0.04), Vector3(0.68, 0.44, 0.28))
	_add_box(st_gold, Vector3(0.0, 1.45, 0.04), Vector3(0.70, 0.04, 0.30))
	_add_box(st_gold, Vector3(0.0, 0.98, 0.17), Vector3(0.48, 0.04, 0.04))

	var mesh := ArrayMesh.new()
	_commit_surface(mesh, st_steel, MaterialLibraryScript.get_dark_metal())
	_commit_surface(mesh, st_gold, MaterialLibraryScript.get_bronze_gold_metal())
	_cached_console_mesh = mesh
	return mesh


static func _get_or_build_starship_target_mesh() -> ArrayMesh:
	if _cached_starship_mesh != null and _cached_starship_mesh.get_surface_count() > 0:
		return _cached_starship_mesh

	var st_body := SurfaceTool.new()
	st_body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_trim := SurfaceTool.new()
	st_trim.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Armored pop-up Starship silhouette (0.95 x 1.15m)
	_add_box(st_body, Vector3(0.0, -0.08, 0.0), Vector3(0.88, 0.72, 0.14))
	_add_box(st_body, Vector3(0.0, 0.38, 0.0), Vector3(0.56, 0.34, 0.14))
	_add_box(st_trim, Vector3(0.0, -0.50, 0.0), Vector3(0.92, 0.12, 0.18))
	_add_box(st_trim, Vector3(0.0, 0.56, 0.0), Vector3(0.62, 0.06, 0.16))

	var mat_body := StandardMaterial3D.new()
	mat_body.albedo_color = Color(0.14, 0.16, 0.20, 1.0)
	mat_body.roughness = 0.48
	mat_body.metallic = 0.65
	mat_body.vertex_color_use_as_albedo = false

	var mesh := ArrayMesh.new()
	_commit_surface(mesh, st_body, mat_body)
	_commit_surface(mesh, st_trim, MaterialLibraryScript.get_bronze_gold_metal())
	_cached_starship_mesh = mesh
	return mesh


static func _get_or_build_valkyrie_target_mesh() -> ArrayMesh:
	if _cached_valkyrie_mesh != null and _cached_valkyrie_mesh.get_surface_count() > 0:
		return _cached_valkyrie_mesh

	var st_body := SurfaceTool.new()
	st_body.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_accent := SurfaceTool.new()
	st_accent.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Twin-rotor Valkyrie drone sled silhouette (1.25 x 0.85m)
	_add_box(st_body, Vector3(0.0, 0.0, 0.0), Vector3(0.66, 0.54, 0.16))
	_add_box(st_body, Vector3(-0.48, 0.18, 0.0), Vector3(0.34, 0.16, 0.14))
	_add_box(st_body, Vector3(0.48, 0.18, 0.0), Vector3(0.34, 0.16, 0.14))
	_add_box(st_accent, Vector3(-0.50, 0.32, 0.0), Vector3(0.38, 0.05, 0.18))
	_add_box(st_accent, Vector3(0.50, 0.32, 0.0), Vector3(0.38, 0.05, 0.18))
	_add_box(st_accent, Vector3(0.0, -0.34, 0.0), Vector3(0.42, 0.08, 0.16))

	var mat_body := StandardMaterial3D.new()
	mat_body.albedo_color = Color(0.12, 0.15, 0.22, 1.0)
	mat_body.roughness = 0.40
	mat_body.metallic = 0.72
	mat_body.vertex_color_use_as_albedo = false

	var mat_cyan := StandardMaterial3D.new()
	mat_cyan.albedo_color = Color(0.24, 0.82, 0.96, 1.0)
	mat_cyan.emission_enabled = true
	mat_cyan.emission = Color(0.24, 0.82, 0.96, 1.0)
	mat_cyan.emission_energy_multiplier = 1.4
	mat_cyan.vertex_color_use_as_albedo = false

	var mesh := ArrayMesh.new()
	_commit_surface(mesh, st_body, mat_body)
	_commit_surface(mesh, st_accent, mat_cyan)
	_cached_valkyrie_mesh = mesh
	return mesh


static func _get_or_build_gold_valkyrie_target_mesh() -> ArrayMesh:
	if _cached_gold_valkyrie_mesh != null and _cached_gold_valkyrie_mesh.get_surface_count() > 0:
		return _cached_gold_valkyrie_mesh

	var st_gold := SurfaceTool.new()
	st_gold.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_glow := SurfaceTool.new()
	st_glow.begin(Mesh.PRIMITIVE_TRIANGLES)

	_add_box(st_gold, Vector3(0.0, 0.0, 0.0), Vector3(0.64, 0.50, 0.16))
	_add_box(st_gold, Vector3(-0.46, 0.14, 0.0), Vector3(0.32, 0.14, 0.14))
	_add_box(st_gold, Vector3(0.46, 0.14, 0.0), Vector3(0.32, 0.14, 0.14))
	_add_box(st_glow, Vector3(0.0, 0.30, 0.0), Vector3(0.86, 0.06, 0.16))
	_add_box(st_glow, Vector3(0.0, -0.30, 0.0), Vector3(0.56, 0.06, 0.16))

	var mat_glow := StandardMaterial3D.new()
	mat_glow.albedo_color = Color(0.98, 0.82, 0.32, 1.0)
	mat_glow.emission_enabled = true
	mat_glow.emission = Color(0.98, 0.82, 0.32, 1.0)
	mat_glow.emission_energy_multiplier = 1.85
	mat_glow.vertex_color_use_as_albedo = false

	var mesh := ArrayMesh.new()
	_commit_surface(mesh, st_gold, MaterialLibraryScript.get_bronze_gold_metal())
	_commit_surface(mesh, st_glow, mat_glow)
	_cached_gold_valkyrie_mesh = mesh
	return mesh


static func _get_or_build_bullseye_mesh() -> SphereMesh:
	if _cached_bullseye_mesh != null:
		return _cached_bullseye_mesh
	var sph := SphereMesh.new()
	sph.radius = 0.24
	sph.height = 0.48
	sph.radial_segments = 16
	sph.rings = 10
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.24, 0.26, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.28, 0.24, 1.0)
	mat.emission_energy_multiplier = 1.75
	mat.roughness = 0.25
	mat.vertex_color_use_as_albedo = false
	sph.material = mat
	_cached_bullseye_mesh = sph
	return sph


static func _commit_surface(mesh: ArrayMesh, st: SurfaceTool, mat: Material) -> void:
	st.generate_normals()
	var idx: int = mesh.get_surface_count()
	st.set_material(mat)
	st.commit(mesh)
	if mesh.get_surface_count() > idx:
		mesh.surface_set_material(idx, mat)


static func _add_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var h: Vector3 = size * 0.5
	var x0: float = center.x - h.x
	var x1: float = center.x + h.x
	var y0: float = center.y - h.y
	var y1: float = center.y + h.y
	var z0: float = center.z - h.z
	var z1: float = center.z + h.z

	var p000 := Vector3(x0, y0, z0)
	var p100 := Vector3(x1, y0, z0)
	var p110 := Vector3(x1, y1, z0)
	var p010 := Vector3(x0, y1, z0)
	var p001 := Vector3(x0, y0, z1)
	var p101 := Vector3(x1, y0, z1)
	var p111 := Vector3(x1, y1, z1)
	var p011 := Vector3(x0, y1, z1)

	_add_quad(st, p010, p110, p111, p011, Vector3.UP)
	_add_quad(st, p001, p101, p100, p000, Vector3.DOWN)
	_add_quad(st, p000, p100, p110, p010, Vector3.FORWARD)
	_add_quad(st, p101, p001, p011, p111, Vector3.BACK)
	_add_quad(st, p001, p000, p010, p011, Vector3.LEFT)
	_add_quad(st, p100, p101, p111, p110, Vector3.RIGHT)


static func _add_quad(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	normal: Vector3
) -> void:
	var n: Vector3 = normal.normalized()
	var c0: Vector3 = (p2 - p0).cross(p1 - p0)
	if c0.dot(n) >= 0.0:
		st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p1)
		st.set_normal(n); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p3)
	else:
		st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p2)
		st.set_normal(n); st.set_uv(Vector2(1.0, 0.0)); st.add_vertex(p1)
		st.set_normal(n); st.set_uv(Vector2(0.0, 0.0)); st.add_vertex(p0)
		st.set_normal(n); st.set_uv(Vector2(0.0, 1.0)); st.add_vertex(p3)
		st.set_normal(n); st.set_uv(Vector2(1.0, 1.0)); st.add_vertex(p2)


# ==============================================================================
# Internal Helpers
# ==============================================================================

func _resolve_player_actor(actor: Node) -> Node3D:
	if actor is Node3D and is_instance_valid(actor):
		return actor as Node3D
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var p: Node = tree.get_first_node_in_group(&"player")
	return p as Node3D if (p is Node3D and is_instance_valid(p)) else null


func _load_theme_factory() -> GDScript:
	var path: String = "res://ui/UIThemeFactory.gd"
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is GDScript:
			return res as GDScript
	return null


func _broadcast_range_line(line_text: String, duration_sec: float = 4.5) -> void:
	var bus: Node = _get_autoload(&"EventBus")
	if bus != null and bus.has_signal(&"aurelius_broadcast"):
		bus.emit_signal(&"aurelius_broadcast", "TORQUE // RANGE", line_text, 2, duration_sec)


func _play_sfx(patch_id: StringName, volume_db: float = -4.0, pitch: float = 1.0) -> void:
	var synth: Node = _get_autoload(&"AudioSynthesizer")
	if synth != null and synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id, volume_db, pitch)


func _get_autoload(node_name: StringName) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + String(node_name))
