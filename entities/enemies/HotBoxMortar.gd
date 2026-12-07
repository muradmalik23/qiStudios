extends "res://entities/enemies/EnemyBase.gd"
## Hot-Box Mortar (registry id &"hotbox_mortar") — GDD §3 stationary thermite artillery.
## 600 HP / 150 shield, never moves. Lobs gravity thermite shells (AoE 5.5 m, 70 dmg) at 10-55 m; each shell
## paints a red landing circle for its 1.6 s flight. The dorsal hatch opens ONLY to fire (or when EMP'd), and
## the 2.5x hot-core weakpoint is valid only while the hatch is open. Global cap of 3 lives in EnemyRegistry.
## Network: host runs the fire cycle in _ai_tick; hatch/emp/state bits ride net_aux so clients swing the hatch
## and glow the core in _client_visual_tick (ENEMY_NET_CONTRACT §1).

const RobotMeshBuilderScript = preload("res://procgen/RobotMeshBuilder.gd")
const EnemyFXScript = preload("res://entities/enemies/EnemyFX.gd")

enum SiegeState {
	IDLE,
	AIMING,
	VENTING,
	CLOSING,
	COOLDOWN,
}

const WEAKPOINT_RADIUS: float = 0.42
const WEAKPOINT_MULTIPLIER: float = 2.5

const HATCH_CLOSED_RAD: float = 0.0
const HATCH_OPEN_RAD: float = deg_to_rad(75.0)
const HATCH_WEAKPOINT_THRESHOLD_RAD: float = deg_to_rad(52.0)
const HATCH_SWING_SPEED_RAD: float = 6.0

const AIM_TELEGRAPH_SEC: float = 0.6
const VENT_OPEN_DURATION_SEC: float = 1.45
const FIRE_CYCLE_COOLDOWN_SEC: float = 2.0
const INITIAL_COOLDOWN_SEC: float = 1.0
const TURN_SPEED: float = 1.8

const SHELL_GRAVITY: float = 18.0
const SHELL_FLIGHT_SEC: float = 1.6
const SHELL_DAMAGE: float = 70.0
const SHELL_AOE_RADIUS: float = 5.5
const SHELL_SIZE: float = 2.5
const SHELL_LEAD_SEC: float = 0.45
const COLOR_SHELL: Color = Color(1.0, 0.32, 0.06)

const MIN_RANGE_M: float = 10.0
const MAX_RANGE_M: float = 55.0

const FALLBACK_SOCKET_WEAKPOINT: Vector3 = Vector3(0.0, 1.14, 0.04)
const FALLBACK_SOCKET_MUZZLE: Vector3 = Vector3(0.0, 1.38, 0.04)
const FALLBACK_SOCKET_EYE: Vector3 = Vector3(0.0, 0.80, -0.82)
const FALLBACK_SOCKET_EXHAUST: Vector3 = Vector3(0.0, 1.34, 0.76)

const AUX_HATCH_BIT: int = 1
const AUX_EMP_OPEN_BIT: int = 1 << 1
const AUX_STATE_SHIFT: int = 2
const AUX_STATE_MASK: int = 0x7

const COLOR_CORE: Color = Color(1.0, 0.5, 0.08)
const COLOR_HULL_STRIP: Color = Color(1.0, 0.72, 0.12)
const COLOR_EYE: Color = Color(1.0, 0.1, 0.06)
const COLOR_CORE_HOT: Color = Color(1.0, 0.88, 0.62)
const COLOR_BEACON: Color = Color(1.0, 0.62, 0.05)
## Elite presence: the whole visual (and its sockets / weakpoint) is scaled; the .tscn hull + hatch
## collision boxes are authored at the same 1.35x.
const VISUAL_SCALE: float = 1.35
const CORE_LIGHT_MAX_ENERGY: float = 5.0
const BEACON_BLINK_HZ: float = 1.25

@export var mortar_damage: float = SHELL_DAMAGE
@export var mortar_aoe_radius: float = SHELL_AOE_RADIUS
@export var min_siege_range: float = MIN_RANGE_M
@export var max_siege_range: float = MAX_RANGE_M

# Public read-only telemetry (tests / mission scripting)
var shots_fired_count: int = 0
var last_fire_hatch_open: bool = false
var last_launch_origin: Vector3 = Vector3.ZERO
var last_launch_velocity: Vector3 = Vector3.ZERO
var last_flight_time_sec: float = 0.0
var last_target_position: Vector3 = Vector3.ZERO

# Host fire cycle
var _state: int = SiegeState.IDLE
var _state_timer: float = 0.0
var _cooldown: float = INITIAL_COOLDOWN_SEC
var _locked_target_pos: Vector3 = Vector3.ZERO
var _shot_fired_this_cycle: bool = false
var _emp_open_timer: float = 0.0

# Shared (host-authoritative angle on host; clients step it from net_aux)
var _hatch_angle_rad: float = HATCH_CLOSED_RAD

# Weakpoint, armor collider & visual handles (null-safe for .glb overrides)
var _hatch_weakpoint: Area3D = null
var _hatch_armor_shape: CollisionShape3D = null
var _hatch_pivot: Node3D = null
var _hatch_rest_rot_x: float = 0.0
var _stab_l: Node3D = null
var _stab_r: Node3D = null
var _core_mat: StandardMaterial3D = null
var _strip_mat: StandardMaterial3D = null
var _eye_mat: StandardMaterial3D = null
var _core_node: Node3D = null
var _core_hot_mat: StandardMaterial3D = null
var _core_hot_node: Node3D = null
var _core_hot_base: Vector3 = Vector3.ZERO
var _core_light: OmniLight3D = null
var _core_sparks: GeometryInstance3D = null
var _beacon_mat: StandardMaterial3D = null
var _beacon_light: OmniLight3D = null
var _kit_whip_pivot: Node3D = null
var _kit_anim_ok: bool = true
var _kit_anim_t: float = 0.0
var _glow_t: float = 0.0
var _emp_twitch_phase: float = 0.0
var _showcase_lock: bool = false


func _init() -> void:
	enemy_type = &"hotbox_mortar"
	enemy_display_name = "Hot-Box Mortar"
	max_hp = 600.0
	hp = 600.0
	max_shield = 150.0
	shield = 150.0
	move_speed = 0.0
	preferred_range = 30.0
	detection_range = 60.0
	default_weakpoint_multiplier = WEAKPOINT_MULTIPLIER
	bounty_credits = 75
	taunt_pool = &"robot_mortar"
	taunt_cooldown_sec = 16.0


func _physics_process(delta: float) -> void:
	if not is_net_authority():
		super._physics_process(delta)  # client interpolation + _client_visual_tick
		return
	super._physics_process(delta)
	if is_dead or is_queued_for_deletion() or not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.1)
	# Runs even while EMP/stagger/freeze suppress _ai_tick so an EMP'd hatch still swings open.
	velocity.x = 0.0
	velocity.z = 0.0
	_emp_open_timer = maxf(0.0, _emp_open_timer - dt)
	var frozen_locked: bool = is_brittle_frozen() and brittle_frozen_speed_scale <= 0.0
	if not frozen_locked and not _showcase_lock:
		var goal: float = HATCH_OPEN_RAD if _hatch_target_open() else HATCH_CLOSED_RAD
		_hatch_angle_rad = move_toward(_hatch_angle_rad, goal, HATCH_SWING_SPEED_RAD * dt)
	_sync_hatch_weakpoint_state()
	_publish_aux()
	_animate(dt)


func _client_visual_tick(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	if not is_dead and not _vis_flag(FLAG_FROZEN):
		var goal: float = HATCH_OPEN_RAD if (net_aux & AUX_HATCH_BIT) != 0 else HATCH_CLOSED_RAD
		_hatch_angle_rad = move_toward(_hatch_angle_rad, goal, HATCH_SWING_SPEED_RAD * minf(delta, 0.1))
	_sync_hatch_weakpoint_state()
	_animate(delta)


func knockback_scale() -> float:
	return 0.15


func _death_scrap_color() -> Color:
	return COLOR_CORE


func _hatch_target_open() -> bool:
	if _emp_open_timer > 0.0:
		return true
	return _state == SiegeState.AIMING or _state == SiegeState.VENTING


# ==============================================================================
# Visual, sockets & hatch-gated 2.5x weakpoint
# ==============================================================================

func _build_visual_fallback() -> Node3D:
	return RobotMeshBuilderScript.build_hotbox_mortar()


func _setup_archetype_visual_and_weakpoints() -> void:
	# No super call: avoids a duplicate default weakpoint.
	_hatch_armor_shape = get_node_or_null("HatchArmorCollision") as CollisionShape3D
	if visual_root != null and is_instance_valid(visual_root):
		visual_root.scale = Vector3.ONE * VISUAL_SCALE
	var socket_parent: Node3D = visual_root if (visual_root != null and is_instance_valid(visual_root)) else self
	var socket_defs: Dictionary = {
		"Socket_Weakpoint": FALLBACK_SOCKET_WEAKPOINT,
		"Socket_Muzzle": FALLBACK_SOCKET_MUZZLE,
		"Socket_Eye": FALLBACK_SOCKET_EYE,
		"Socket_Exhaust": FALLBACK_SOCKET_EXHAUST,
	}
	for sname: String in socket_defs.keys():
		if get_socket(StringName(sname)) == null:
			var m := Marker3D.new()
			m.name = sname
			m.position = socket_defs[sname] as Vector3
			socket_parent.add_child(m)

	_cache_optional_visual_parts()
	if _hatch_weakpoint == null or not is_instance_valid(_hatch_weakpoint):
		_hatch_weakpoint = register_weakpoint_area(
			&"Socket_Weakpoint", WEAKPOINT_RADIUS, WEAKPOINT_MULTIPLIER, "Weakpoint_HotCoreHatch"
		)
	_build_glow_parts()

	# Closed-hatch invariant on spawn: hatch 0, weakpoint OFF, armor ON.
	_state = SiegeState.IDLE
	_state_timer = 0.0
	_hatch_angle_rad = HATCH_CLOSED_RAD
	_shot_fired_this_cycle = false
	_sync_hatch_weakpoint_state()
	_apply_visual_articulation()


func _cache_optional_visual_parts() -> void:
	_hatch_pivot = null
	_hatch_rest_rot_x = 0.0
	_stab_l = null
	_stab_r = null
	if visual_root == null or not is_instance_valid(visual_root):
		return
	var found_hatch: Node = visual_root.find_child("MortarHatchPivot", true, false)
	if found_hatch is Node3D:
		_hatch_pivot = found_hatch as Node3D
		_hatch_rest_rot_x = _hatch_pivot.rotation.x if is_finite(_hatch_pivot.rotation.x) else 0.0
	var found_sl: Node = visual_root.find_child("Stabilizer_L", true, false)
	if found_sl is Node3D:
		_stab_l = found_sl as Node3D
	var found_sr: Node = visual_root.find_child("Stabilizer_R", true, false)
	if found_sr is Node3D:
		_stab_r = found_sr as Node3D
	# Stationary emplacement: outriggers are always braced (deployed pose).
	if _stab_l != null:
		_stab_l.position += Vector3(-0.08, -0.04, 0.0)
	if _stab_r != null:
		_stab_r.position += Vector3(0.08, -0.04, 0.0)


## Hot thermite core under the hatch (weakpoint), amber hazard strips on the hull, red rangefinder eye.
func _build_glow_parts() -> void:
	if visual_root == null or not is_instance_valid(visual_root):
		return
	if visual_root.get_node_or_null("MortarGlow") != null:
		return
	var glow_root := Node3D.new()
	glow_root.name = "MortarGlow"
	visual_root.add_child(glow_root)

	_core_mat = EnemyFXScript.neon_material(COLOR_CORE, 1.0)
	_strip_mat = EnemyFXScript.neon_material(COLOR_HULL_STRIP, 2.2)
	_eye_mat = EnemyFXScript.neon_material(COLOR_EYE, 5.0)

	var wp_pos: Vector3 = FALLBACK_SOCKET_WEAKPOINT
	var wp_sock: Node3D = get_socket(&"Socket_Weakpoint")
	if wp_sock != null and wp_sock.get_parent() == visual_root:
		wp_pos = wp_sock.position
	var core := MeshInstance3D.new()
	core.name = "HotCoreGlow"
	var sm := SphereMesh.new()
	sm.radius = 0.34
	sm.height = 0.42
	core.mesh = sm
	core.material_override = _core_mat
	core.position = wp_pos + Vector3(0.0, -0.04, 0.0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow_root.add_child(core)
	_core_node = core
	# White-hot thermite heart inside the orange shell (reads orange-white once the lid swings).
	_core_hot_mat = EnemyFXScript.neon_material(COLOR_CORE_HOT, 1.0)
	var hot := MeshInstance3D.new()
	hot.name = "HotCoreHeart"
	var hm := SphereMesh.new()
	hm.radius = 0.2
	hm.height = 0.36
	hot.mesh = hm
	hot.material_override = _core_hot_mat
	hot.position = wp_pos + Vector3(0.0, -0.05, 0.0)
	_core_hot_base = hot.position
	hot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow_root.add_child(hot)
	_core_hot_node = hot
	_core_light = OmniLight3D.new()
	_core_light.name = "HotCoreLight"
	_core_light.light_color = Color(1.0, 0.55, 0.18)
	_core_light.omni_range = 5.5
	_core_light.omni_attenuation = 1.4
	_core_light.light_energy = 0.0
	_core_light.shadow_enabled = false
	_core_light.position = wp_pos + Vector3(0.0, 0.7, 0.0)
	_core_light.visible = false
	glow_root.add_child(_core_light)
	# Rising thermite sparks while the hatch is open (cheap looping emitter; skipped headless).
	if not EnemyFXScript.is_headless():
		_core_sparks = EnemyFXScript.make_spark_burst(14, Color(1.0, 0.6, 0.2), 3.2)
		if _core_sparks != null:
			_core_sparks.name = "HotCoreSparks"
			_core_sparks.set(&"one_shot", false)
			_core_sparks.set(&"explosiveness", 0.0)
			_core_sparks.set(&"emitting", false)
			_core_sparks.position = wp_pos + Vector3(0.0, 0.25, 0.0)
			glow_root.add_child(_core_sparks)
	var ring := MeshInstance3D.new()
	ring.name = "HotCoreRing"
	var tor := TorusMesh.new()
	tor.inner_radius = 0.3
	tor.outer_radius = 0.36
	ring.mesh = tor
	ring.material_override = _core_mat
	ring.position = wp_pos + Vector3(0.0, 0.08, 0.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow_root.add_child(ring)

	for side: float in [-1.0, 1.0]:
		var strip := MeshInstance3D.new()
		strip.name = "HazardStrip_%s" % ("L" if side < 0.0 else "R")
		var bm := BoxMesh.new()
		bm.size = Vector3(0.035, 0.07, 1.3)
		strip.mesh = bm
		strip.material_override = _strip_mat
		strip.position = Vector3(0.645 * side, 0.82, 0.0)
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		glow_root.add_child(strip)
	var front := MeshInstance3D.new()
	front.name = "HazardStrip_F"
	var fm := BoxMesh.new()
	fm.size = Vector3(1.1, 0.06, 0.035)
	front.mesh = fm
	front.material_override = _strip_mat
	front.position = Vector3(0.0, 0.62, -0.785)
	front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow_root.add_child(front)

	var eye_pos: Vector3 = FALLBACK_SOCKET_EYE
	var eye_sock: Node3D = get_socket(&"Socket_Eye")
	if eye_sock != null and eye_sock.get_parent() == visual_root:
		eye_pos = eye_sock.position
	var K = preload("res://entities/enemies/EnemyMeshKit.gd")
	var lenses: Array = K.add_eyes(glow_root, [eye_pos + Vector3(0.0, 0.0, -0.02)], COLOR_EYE, 0.07)
	if not lenses.is_empty() and lenses[0] is MeshInstance3D:
		(lenses[0] as MeshInstance3D).material_override = _eye_mat

	_build_exhaust_stack(glow_root)
	_kit_dress(glow_root)


## Kit detail pass (visual only): PBR repaint, beveled strips/stack, decals, stencils, antenna sway pivot, damage rig.
func _kit_dress(glow_root: Node3D) -> void:
	var K = preload("res://entities/enemies/EnemyMeshKit.gd")
	var hull: MeshInstance3D = visual_root.find_child("HullMesh", true, false) as MeshInstance3D
	if hull != null and hull.mesh != null and hull.mesh.get_surface_count() >= 4:
		hull.set_surface_override_material(0, K.mat_paint(Color(0.42, 0.43, 0.45), 0.4, 0.45, true))
		hull.set_surface_override_material(1, K.mat_paint(Color(0.3, 0.32, 0.35), 0.36, 0.6))
		hull.set_surface_override_material(3, K.mat_paint(Color(1.0, 0.72, 0.08), 0.42, 0.12, true))
	for sn: String in ["HazardStrip_L", "HazardStrip_R"]:
		var s: MeshInstance3D = glow_root.get_node_or_null(sn) as MeshInstance3D
		if s != null:
			s.mesh = K.bevel_box(Vector3(0.035, 0.07, 1.3), 0.01)
	var sf: MeshInstance3D = glow_root.get_node_or_null("HazardStrip_F") as MeshInstance3D
	if sf != null:
		sf.mesh = K.bevel_box(Vector3(1.1, 0.06, 0.035), 0.01)
	var stack: Node3D = glow_root.get_node_or_null("ExhaustStack") as Node3D
	if stack != null:
		var gm: StandardMaterial3D = K.mat_gunmetal()
		var pipe: MeshInstance3D = stack.get_node_or_null("StackPipe") as MeshInstance3D
		if pipe != null:
			pipe.mesh = K.bevel_cyl(0.115, 1.6, 14, 0.02)
			pipe.material_override = gm
		for i: int in 2:
			var band: MeshInstance3D = stack.get_node_or_null("StackBand_%d" % i) as MeshInstance3D
			if band != null:
				band.mesh = K.bevel_cyl(0.135, 0.07, 14, 0.012)
		var cap: MeshInstance3D = stack.get_node_or_null("StackCap") as MeshInstance3D
		if cap != null:
			cap.mesh = K.bevel_cyl(0.155, 0.1, 14, 0.02)
			cap.material_override = K.mat_metal(Color(0.12, 0.1, 0.09), 0.6)
		# Re-hang the whip on a base pivot so it can sway (idle micro-motion in _animate).
		var whip: MeshInstance3D = stack.get_node_or_null("AntennaWhip") as MeshInstance3D
		if whip != null:
			_kit_whip_pivot = Node3D.new()
			_kit_whip_pivot.name = "AntennaPivot"
			_kit_whip_pivot.position = Vector3(0.0, 2.65, 0.0)
			stack.add_child(_kit_whip_pivot)
			whip.reparent(_kit_whip_pivot, false)
			whip.mesh = K.bevel_cyl(0.016, 0.7, 6, 0.004)
			whip.material_override = K.mat_steel()
			whip.position = Vector3(0.0, 0.35, 0.0)
	# Decals: front hazard plate, side vent grilles, stencils.
	K.decal(glow_root, "hazard", Vector2(0.9, 0.08), Vector3(0.0, 0.5, -0.856), Vector3(0, 180, 0))
	for side: float in [-1.0, 1.0]:
		K.decal(glow_root, "vent", Vector2(0.36, 0.16), Vector3(0.656 * side, 0.98, 0.3), Vector3(0, 90.0 * side, 0))
		K.decal_text(glow_root, "HOT BOX MK-VI\nCAUTION: CONTENTS HOT", Vector3(0.656 * side, 0.66, -0.15),
				Vector3(0, 90.0 * side, 0), 36, Color(0.95, 0.93, 0.85), 0.0022)
	K.add_damage_rig(visual_root, 1.4, 0.5)


## Tall rear exhaust stack + whip antenna with a blinking amber beacon: long-range silhouette (50 m+).
func _build_exhaust_stack(glow_root: Node3D) -> void:
	var stack_root := Node3D.new()
	stack_root.name = "ExhaustStack"
	stack_root.position = Vector3(0.38, 0.0, 0.58)
	glow_root.add_child(stack_root)
	var metal: StandardMaterial3D = EnemyFXScript.hull_material(Color(0.08, 0.085, 0.1), 0.75, 0.4)
	var pipe := MeshInstance3D.new()
	pipe.name = "StackPipe"
	var pm := CylinderMesh.new()
	pm.top_radius = 0.1
	pm.bottom_radius = 0.13
	pm.height = 1.6
	pm.radial_segments = 14
	pipe.mesh = pm
	pipe.material_override = metal
	pipe.position = Vector3(0.0, 1.75, 0.0)
	stack_root.add_child(pipe)
	for i: int in 2:
		var band := MeshInstance3D.new()
		band.name = "StackBand_%d" % i
		var bm := CylinderMesh.new()
		bm.top_radius = 0.135
		bm.bottom_radius = 0.135
		bm.height = 0.07
		bm.radial_segments = 14
		band.mesh = bm
		band.material_override = _strip_mat
		band.position = Vector3(0.0, 1.35 + 0.55 * float(i), 0.0)
		band.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stack_root.add_child(band)
	var cap := MeshInstance3D.new()
	cap.name = "StackCap"
	var cm := CylinderMesh.new()
	cm.top_radius = 0.16
	cm.bottom_radius = 0.12
	cm.height = 0.1
	cm.radial_segments = 14
	cap.mesh = cm
	cap.material_override = metal
	cap.position = Vector3(0.0, 2.6, 0.0)
	stack_root.add_child(cap)
	var whip := MeshInstance3D.new()
	whip.name = "AntennaWhip"
	var wm := CylinderMesh.new()
	wm.top_radius = 0.012
	wm.bottom_radius = 0.025
	wm.height = 0.7
	wm.radial_segments = 6
	whip.mesh = wm
	whip.material_override = metal
	whip.position = Vector3(0.0, 3.0, 0.0)
	stack_root.add_child(whip)
	_beacon_mat = EnemyFXScript.neon_material(COLOR_BEACON, 6.0)
	var beacon := MeshInstance3D.new()
	beacon.name = "AmberBeacon"
	var sm := SphereMesh.new()
	sm.radius = 0.11
	sm.height = 0.22
	beacon.mesh = sm
	beacon.material_override = _beacon_mat
	beacon.position = Vector3(0.0, 2.72, 0.0)
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stack_root.add_child(beacon)
	_beacon_light = OmniLight3D.new()
	_beacon_light.name = "BeaconLight"
	_beacon_light.light_color = COLOR_BEACON
	_beacon_light.omni_range = 3.5
	_beacon_light.light_energy = 1.5
	_beacon_light.shadow_enabled = false
	_beacon_light.position = Vector3(0.0, 2.72, 0.0)
	stack_root.add_child(_beacon_light)


func _sync_hatch_weakpoint_state() -> void:
	var wp_should_be_active: bool = not is_dead and _hatch_angle_rad >= HATCH_WEAKPOINT_THRESHOLD_RAD
	if _hatch_weakpoint != null and is_instance_valid(_hatch_weakpoint):
		if _hatch_weakpoint.monitorable != wp_should_be_active:
			set_weakpoint_active(_hatch_weakpoint, wp_should_be_active)
	if _hatch_armor_shape != null and is_instance_valid(_hatch_armor_shape):
		_hatch_armor_shape.disabled = wp_should_be_active or is_dead


func apply_damage(
	amount: float,
	arg2: Variant = Vector3.ZERO,
	arg3: Variant = null,
	arg4: Variant = &"kinetic",
	is_weakpoint: bool = false
) -> float:
	# Weakpoint crits only count while the hatch is open.
	var allowed_wp: bool = is_weakpoint and is_weakpoint_exposed()
	return super.apply_damage(amount, arg2, arg3, arg4, allowed_wp)


func apply_weakpoint_damage(
	amount: float,
	weakpoint_area: Variant,
	hit_pos: Vector3 = Vector3.ZERO,
	source: Node = null,
	damage_type: StringName = &"kinetic"
) -> float:
	if not is_weakpoint_exposed():
		return super.apply_damage(amount, hit_pos, source, damage_type, false)
	return super.apply_weakpoint_damage(amount, weakpoint_area, hit_pos, source, damage_type)


func _apply_visual_articulation() -> void:
	var clamped_hatch: float = clampf(_hatch_angle_rad if is_finite(_hatch_angle_rad) else 0.0, HATCH_CLOSED_RAD, HATCH_OPEN_RAD)
	if _hatch_pivot != null and is_instance_valid(_hatch_pivot):
		_hatch_pivot.rotation.x = _hatch_rest_rot_x + clamped_hatch


# ==============================================================================
# Host fire cycle (IDLE -> AIMING -> fire -> VENTING -> CLOSING -> COOLDOWN)
# ==============================================================================

func _ai_tick(delta: float, target: Node3D) -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	_cooldown = maxf(0.0, _cooldown - delta)
	var has_target: bool = target != null and is_instance_valid(target)
	var target_pos: Vector3 = sanitize_vec3(target.global_position) if has_target else Vector3.ZERO
	var my_pos: Vector3 = sanitize_vec3(global_position)
	var flat_dist: float = Vector2(target_pos.x - my_pos.x, target_pos.z - my_pos.z).length() if has_target else INF
	if not is_finite(flat_dist):
		flat_dist = INF
	var lo: float = clampf(min_siege_range if is_finite(min_siege_range) else MIN_RANGE_M, 2.0, 40.0)
	var hi: float = clampf(max_siege_range if is_finite(max_siege_range) else MAX_RANGE_M, lo + 5.0, 120.0)
	var in_band: bool = has_target and flat_dist >= lo and flat_dist <= hi
	if has_target:
		safe_look_at_horizontal(target_pos, delta, TURN_SPEED)

	match _state:
		SiegeState.AIMING:
			_state_timer += delta
			if not in_band:
				_abort_shot()
				return
			_locked_target_pos = _lead_target(target, target_pos)
			if (
				not _shot_fired_this_cycle
				and _state_timer >= AIM_TELEGRAPH_SEC
				and _hatch_angle_rad >= HATCH_WEAKPOINT_THRESHOLD_RAD
			):
				_shot_fired_this_cycle = true
				fire_mortar_shell(_locked_target_pos)
				_set_state(SiegeState.VENTING)
		SiegeState.VENTING:
			_state_timer += delta
			if _state_timer >= VENT_OPEN_DURATION_SEC:
				_set_state(SiegeState.CLOSING)
		SiegeState.CLOSING:
			_state_timer += delta
			if _hatch_angle_rad <= HATCH_CLOSED_RAD + 1e-3:
				_cooldown = maxf(_cooldown, FIRE_CYCLE_COOLDOWN_SEC)
				_set_state(SiegeState.COOLDOWN)
		SiegeState.COOLDOWN:
			_state_timer += delta
			if _cooldown <= 0.0:
				_set_state(SiegeState.IDLE)
		_:
			if in_band and _cooldown <= 0.0:
				_locked_target_pos = target_pos
				_shot_fired_this_cycle = false
				_set_state(SiegeState.AIMING)
				net_sfx(&"sfx_mortar_hatch_open", get_muzzle_position(), -3.0)


func _set_state(s: int) -> void:
	_state = s
	_state_timer = 0.0
	match s:
		SiegeState.AIMING:
			set_ai_state(AIState.TELEGRAPH)
		SiegeState.VENTING:
			set_ai_state(AIState.ATTACK, 0.6)
		_:
			set_ai_state(AIState.CHASE)
	_publish_aux()


func _lead_target(target: Node3D, target_pos: Vector3) -> Vector3:
	var lead: Vector3 = Vector3.ZERO
	if target != null and is_instance_valid(target) and "velocity" in target:
		var v: Variant = target.get("velocity")
		if v is Vector3 and (v as Vector3).is_finite():
			lead = Vector3((v as Vector3).x, 0.0, (v as Vector3).z) * SHELL_LEAD_SEC
			if lead.length() > 4.0:
				lead = lead.normalized() * 4.0
	return sanitize_vec3(target_pos + lead)


## Host: lob one thermite shell at target_pos; EnemyProjectiles paints the 1.6 s red landing circle.
func fire_mortar_shell(target_pos: Vector3) -> void:
	if not is_net_authority():
		return
	var from: Vector3 = get_muzzle_position()
	var land: Vector3 = sanitize_vec3(target_pos)
	var vel: Vector3 = sanitize_vec3(EnemyProjectilesScript.ballistic_velocity(from, land, SHELL_GRAVITY, SHELL_FLIGHT_SEC))
	var dmg: float = maxf(0.0, mortar_damage if is_finite(mortar_damage) else SHELL_DAMAGE)
	var aoe: float = clampf(mortar_aoe_radius if is_finite(mortar_aoe_radius) else SHELL_AOE_RADIUS, 0.5, 30.0)
	shots_fired_count += 1
	last_fire_hatch_open = is_hatch_open()
	last_launch_origin = from
	last_launch_velocity = vel
	last_flight_time_sec = SHELL_FLIGHT_SEC
	last_target_position = land
	fire_projectile(from, vel, dmg, {
		"gravity": SHELL_GRAVITY,
		"radius": aoe,
		"life": SHELL_FLIGHT_SEC + 2.5,
		"color": COLOR_SHELL,
		"size": SHELL_SIZE,
		"kind": &"shell",
		"dmg_type": &"thermite",
		"falloff_min": 0.5,
		"push": 6.0,
		"telegraph": true,
	})
	net_sfx(&"sfx_mortar_thump", from, 0.0)
	try_taunt(&"attack", 0.4)


# ==============================================================================
# Status hooks (host)
# ==============================================================================

func _abort_shot() -> void:
	_shot_fired_this_cycle = false
	if _state == SiegeState.AIMING or _state == SiegeState.VENTING:
		_set_state(SiegeState.CLOSING)


## EMP blows the hatch: it stays open (exposing the 2.5x core) for the stun duration.
@warning_ignore("unused_parameter")
func _on_emp_stunned(duration_sec: float, source: Node) -> void:
	_abort_shot()
	_cooldown = maxf(_cooldown, FIRE_CYCLE_COOLDOWN_SEC)
	emp_open_hatch(duration_sec)


## Force the hatch open for sec seconds (EMP reward; also used by weapons tests).
func emp_open_hatch(sec: float) -> void:
	if is_dead or not is_finite(sec) or sec <= 0.0:
		return
	_emp_open_timer = maxf(_emp_open_timer, sec)
	_publish_aux()


func apply_stagger(duration_sec: float, bypass_immunity: bool = false) -> bool:
	var applied: bool = super.apply_stagger(duration_sec, bypass_immunity)
	if applied and _state == SiegeState.AIMING:
		_state_timer = 0.0
	return applied


func _on_brittle_frozen_entered() -> void:
	# Ice locks the hatch where it is: frozen open = 2.5x core x shatter combo.
	_shot_fired_this_cycle = false
	_state_timer = 0.0


@warning_ignore("unused_parameter")
func _on_blinded(duration_sec: float, source: Node) -> void:
	_abort_shot()


@warning_ignore("unused_parameter")
func _on_iff_frenzy_entered(duration_sec: float, source: Node) -> void:
	if _state == SiegeState.AIMING:
		_state_timer = 0.0


@warning_ignore("unused_parameter")
func _on_death(was_weakpoint_kill: bool, source: Node) -> void:
	_shot_fired_this_cycle = false
	_emp_open_timer = 0.0
	_showcase_lock = false
	_state = SiegeState.CLOSING
	_sync_hatch_weakpoint_state()
	net_aux = 0
	# Heat + beacon die with the hull (_animate stops ticking once dead).
	if _core_light != null and is_instance_valid(_core_light):
		_core_light.visible = false
	if _beacon_light != null and is_instance_valid(_beacon_light):
		_beacon_light.visible = false
	if _core_sparks != null and is_instance_valid(_core_sparks):
		_core_sparks.set(&"emitting", false)
	if _beacon_mat != null:
		_beacon_mat.emission_energy_multiplier = 0.0


func _dead_physics_tick(delta: float) -> void:
	if _hatch_angle_rad > HATCH_CLOSED_RAD:
		_hatch_angle_rad = move_toward(_hatch_angle_rad, HATCH_CLOSED_RAD, HATCH_SWING_SPEED_RAD * delta)
		_apply_visual_articulation()
	super._dead_physics_tick(delta)


# ==============================================================================
# Replicated visual state + shared animation (host & clients)
# ==============================================================================

func _publish_aux() -> void:
	var a: int = 0
	if _hatch_target_open() or _showcase_lock:
		a |= AUX_HATCH_BIT
	if _emp_open_timer > 0.0:
		a |= AUX_EMP_OPEN_BIT
	a |= (_state & AUX_STATE_MASK) << AUX_STATE_SHIFT
	net_aux = a


func _vis_flag(bit: int) -> bool:
	return (net_flags & bit) != 0


func _animate(dt: float) -> void:
	if not is_finite(dt) or dt <= 0.0:
		return
	_glow_t += dt
	_apply_visual_articulation()
	if visual_root == null or not is_instance_valid(visual_root) or is_dead:
		return
	var open_k: float = clampf(_hatch_angle_rad / HATCH_OPEN_RAD, 0.0, 1.0)
	var st: int = (net_aux >> AUX_STATE_SHIFT) & AUX_STATE_MASK
	var emp: bool = is_emp_stunned() or _vis_flag(FLAG_EMP)
	var core_e: float = lerpf(0.8, 9.0, open_k) + sin(_glow_t * 9.0) * 0.8 * open_k
	var strip_e: float = 2.2
	var eye_e: float = 5.0
	if st == SiegeState.AIMING:
		# Rangefinder strobes + strips pulse while the shell is being chambered.
		eye_e = 5.0 + absf(sin(_glow_t * 22.0)) * 6.0
		strip_e = 2.2 + absf(sin(_glow_t * 11.0)) * 2.5
	elif st == SiegeState.VENTING:
		strip_e = 3.5
	if emp:
		_emp_twitch_phase = fmod(_emp_twitch_phase + dt * 40.0, TAU)
		var tw: float = absf(sin(_emp_twitch_phase))
		eye_e = 0.4 + tw * 3.0
		strip_e = 0.3 + tw * 1.5
		core_e = maxf(core_e, 6.0 + tw * 6.0)
	if _core_mat != null:
		_core_mat.emission_energy_multiplier = core_e
	if _strip_mat != null:
		_strip_mat.emission_energy_multiplier = strip_e
	if _eye_mat != null:
		_eye_mat.emission_energy_multiplier = eye_e
	if _core_node != null and is_instance_valid(_core_node):
		var s: float = 0.85 + 0.25 * open_k + sin(_glow_t * 9.0) * 0.04 * open_k
		_core_node.scale = Vector3(s, s, s)
	_animate_heat_and_beacon(open_k, core_e, emp)
	_kit_anim_t -= dt
	if _kit_anim_t <= 0.0:
		_kit_anim_t = 0.25
		_kit_anim_ok = preload("res://entities/enemies/EnemyMeshKit.gd").should_animate(self)
	if _kit_whip_pivot != null and _kit_anim_ok:
		_kit_whip_pivot.rotation.z = sin(_glow_t * 2.3) * 0.07
		_kit_whip_pivot.rotation.x = sin(_glow_t * 1.7 + 0.8) * 0.05


## Hatch-driven heat (white-hot heart rises, core light, sparks) + 1.25 Hz amber beacon. Visual only.
func _animate_heat_and_beacon(open_k: float, core_e: float, emp: bool) -> void:
	if _core_hot_node != null and is_instance_valid(_core_hot_node):
		_core_hot_node.position = _core_hot_base + Vector3(0.0, lerpf(0.0, 0.3, open_k), 0.0)
		var hs: float = lerpf(0.7, 1.15, open_k)
		_core_hot_node.scale = Vector3(hs, hs, hs)
	if _core_hot_mat != null:
		_core_hot_mat.emission_energy_multiplier = lerpf(0.5, 14.0, open_k) + core_e * 0.15
	if _core_light != null and is_instance_valid(_core_light):
		var le: float = CORE_LIGHT_MAX_ENERGY * open_k * (0.9 + 0.1 * sin(_glow_t * 17.0))
		_core_light.light_energy = le
		_core_light.visible = le > 0.05
	if _core_sparks != null and is_instance_valid(_core_sparks):
		var want: bool = open_k > 0.5
		if _as_bool(_core_sparks.get(&"emitting")) != want:
			_core_sparks.set(&"emitting", want)
	if _beacon_mat != null:
		var on: bool = fmod(_glow_t * BEACON_BLINK_HZ, 1.0) < 0.5
		if emp:
			on = absf(sin(_emp_twitch_phase)) > 0.6
		_beacon_mat.emission_energy_multiplier = 9.0 if on else 0.4
		if _beacon_light != null and is_instance_valid(_beacon_light):
			_beacon_light.light_energy = 1.6 if on else 0.0


## Capture/QA pose: hatch fully open, hot core blazing, 30 s red impact telegraph downrange.
func debug_showcase() -> void:
	_showcase_lock = true
	_state = SiegeState.AIMING
	_state_timer = 0.0
	_cooldown = 999.0
	set_ai_state(AIState.TELEGRAPH)
	_hatch_angle_rad = HATCH_OPEN_RAD
	_sync_hatch_weakpoint_state()
	_publish_aux()
	_glow_t = 0.0
	_animate(0.1)
	if _core_mat != null:
		_core_mat.emission_energy_multiplier = 9.0
	# Side-on QA pose (faces world -X) so silhouette, glow and impact ring read in one frame.
	rotation.y = PI * 0.5
	var fwd: Vector3 = -global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length_squared() > 1e-6 else Vector3.FORWARD
	telegraph_circle(global_position + fwd * 8.0 + Vector3(0.0, 0.02, 0.0), SHELL_AOE_RADIUS, 30.0, Color(1.0, 0.12, 0.08))


# ==============================================================================
# Public read-only getters
# ==============================================================================

func get_siege_state() -> int:
	return _state


func get_siege_state_name() -> StringName:
	match _state:
		SiegeState.AIMING:
			return &"aiming"
		SiegeState.VENTING:
			return &"venting"
		SiegeState.CLOSING:
			return &"closing"
		SiegeState.COOLDOWN:
			return &"cooldown"
		_:
			return &"idle"


## Stationary emplacement: always braced.
func is_anchored() -> bool:
	return true


func is_hatch_open() -> bool:
	return _hatch_angle_rad >= HATCH_WEAKPOINT_THRESHOLD_RAD


func is_weakpoint_exposed() -> bool:
	return (
		not is_dead
		and _hatch_angle_rad >= HATCH_WEAKPOINT_THRESHOLD_RAD
		and _hatch_weakpoint != null
		and is_instance_valid(_hatch_weakpoint)
		and _hatch_weakpoint.monitorable
	)


func get_hatch_angle_rad() -> float:
	return _hatch_angle_rad


func get_hatch_weakpoint() -> Area3D:
	if _hatch_weakpoint != null and is_instance_valid(_hatch_weakpoint):
		return _hatch_weakpoint
	return null
