extends Node3D
## Third-person operator body: UAL-skeleton mesh + code-built AnimationTree + procedural upper body
## (aim distribution, weapon pivot, two-bone arm IK onto the weapon, finger grip, recoil/hit/land
## springs, reload/switch gestures) + seated/slide/downed handling. Cosmetic only.
## Root at the feet, faces -Z. See docs/pve/characters/CONTRACT.md for the API.

const Lib := preload("res://entities/characters/OperatorAnimLibrary.gd")
const Poser := preload("res://entities/characters/OperatorPoser.gd")
const WP := preload("res://entities/characters/OperatorWeaponProfile.gd")

const LIFE_ALIVE := 0
const LIFE_DOWNED := 1
const LIFE_DEAD := 2
const VARIANT_COUNT := 5
const PALETTE: Array[Color] = [Color("#CFB991"), Color(0.18, 0.9, 1.0), Color(1.0, 0.24, 0.82),
	Color(0.61, 1.0, 0.18), Color(1.0, 0.54, 0.12)]
const SEAT_PRESETS := {
	&"upright": {"hip_h": 0.48, "recline": 0.12, "thigh": 1.45, "head_max": 1.5, "head_pitch": -0.05, "splay": 0.06},
	&"low": {"hip_h": 0.28, "recline": 0.35, "thigh": 1.45, "head_max": 1.10, "head_pitch": -0.15, "splay": 0.08},
	&"straddle": {"hip_h": 0.62, "recline": -0.08, "thigh": 1.2, "head_max": 1.8, "head_pitch": 0.0, "splay": 0.22},
}
const HEAD_TO_TOP := 0.29     # helmet top above the head bone (world up), like PlayerAvatar
const FULL_RATE_DIST := 20.0
const HALF_RATE_DIST := 45.0
const IK_DIST := 25.0          # beyond: plain AnimationTree (no poser / IK), weapon parented to the hand
const SLOW_DIST := 60.0        # beyond: update every 3rd frame
const P_FAR := &"parameters/far/blend_amount"

const MODE_LOCO := 0
const MODE_SIT := 1
const MODE_DRIVE := 2
const MODE_REVIVE := 3
const MODE_DOWNED := 4
const MODE_DEATH := 5
const MODE_POSE := 6
const MODE_NAMES := ["loco", "sit", "drive", "revive", "downed", "death", "pose"]

const P_MODE := &"parameters/mode/transition_request"
const P_WALK := &"parameters/walk/seek_request"
const P_JOG := &"parameters/jog/seek_request"
const P_SPR := &"parameters/spr/seek_request"
const P_CFWD := &"parameters/cfwd/seek_request"
const P_DCRAWL := &"parameters/dcrawl/seek_request"
const P_WJ := &"parameters/wj/blend_amount"
const P_JS := &"parameters/js/blend_amount"
const P_STAND := &"parameters/stand/blend_amount"
const P_CROUCHM := &"parameters/crouchm/blend_amount"
const P_LOCO := &"parameters/loco/blend_amount"
const P_AIR := &"parameters/ground_air/blend_amount"
const P_DOWNED := &"parameters/downed/blend_amount"

const POSE_CLIPS := {&"idle": &"Idle", &"look_up": &"Idle", &"draw_weapon": &"Idle", &"lobby_idle": &"Idle",
	&"lobby_ready": &"Idle", &"lobby_inspect": &"Idle"}

# --- build state
var _built := false
var _variant := -1
var _accent := Color.WHITE
var _cosmetics := {}
var _body: Node3D
var _rig: Node3D
var _skel: Skeleton3D
var _tree: AnimationTree
var _pose_node: AnimationNodeAnimation
var _poser: Poser
var _meshes: Array[MeshInstance3D] = []
var _is_fallback := true
var _scale := 1.0
var _c2s := Transform3D.IDENTITY
var _s2c := Transform3D.IDENTITY
var _c2s_rot := Quaternion.IDENTITY
var _s2c_rot := Quaternion.IDENTITY
var _hand_r: BoneAttachment3D
var _hand_l: BoneAttachment3D
var _pivot: Node3D
var _notifier: VisibleOnScreenNotifier3D
var _head_top_sock: Node3D
var _head_top_off := Vector3(0.0, 0.29, 0.0)   # head-bone-local offset to the helmet top (skeleton units)
var _reach_l := 0.55                            # left arm reach (skeleton units)
var _grip_l_eff := Vector3.INF                  # left palm target actually used (character space)
var _w_twist_chest := PackedFloat32Array([0.28, 0.33, 0.39, 0.0, 0.0])
const BLADE := -0.36   # long-gun bladed stance: chest yaw (rad) bringing the support shoulder forward
var _finger_idx_r := PackedInt32Array()
var _finger_idx_l := PackedInt32Array()
var _fq_relaxed: Array[Quaternion] = []
var _fq_grip_r: Array[Quaternion] = []
var _fq_grip_l: Array[Quaternion] = []
var _fq_fist_l: Array[Quaternion] = []
var _foot_rest_l := Quaternion.IDENTITY
var _foot_rest_r := Quaternion.IDENTITY
var _gait_w := Vector3.ZERO
var _gait_j := Vector3.ZERO
var _gait_s := Vector3.ZERO
var _gait_c := Vector3.ZERO
var _gait_d := Vector3.ZERO

# --- weapon
var _weapon: Node3D
var _weapon_id := &""
var _prof := {}
var _cls := &""
var _muzzle: Node3D
var _pending_set := false
var _pending_model: Node3D
var _pending_id := &""
var _weapon_shown := false

# --- inputs
var _vel := Vector3.ZERO
var _grounded := true
var _sprint := false
var _crouch := false
var _slide := false
var _pitch := 0.0
var _yaw_off := 0.0
var _life := LIFE_ALIVE
var _reviving := false
var _seated := false
var _seat_src: Variant = null
var _seat := {}
var _pose := &""
var _pose_t := 0.0

# --- animation state
var _mode := -1
var _t := 0.0
var _phase := 0.0
var _dphase := 0.0
var _back := false
var _yaw_lower := 0.0
var _w_move := 0.0
var _w_crouch := 0.0
var _w_air := 0.0
var _air_t := 0.0
var _w_crawl := 0.0
var _w_seat := 0.0
var _w_slide := 0.0
var _w_ik_r := 0.0
var _w_ik_l := 0.0
var _w_aim := 1.0
var _w_low := 0.0
var _w_tuck := 0.0
var _w_finger_r := -1.0
var _w_finger_l := -1.0
var _finger_l_fist := false
var _death_t := 0.0
var _rec_x := 0.0
var _rec_v := 0.0
var _hit := Vector2.ZERO
var _hit_v := Vector2.ZERO
var _sq_x := 0.0
var _sq_v := 0.0
var _reload_t := -1.0
var _reload_dur := 2.0
var _switch_t := -1.0
var _seat_extra := 0.0

# --- lod / processing
var _auto := true
var _lod_bias := 1.0
var _shadow_on := true
var _shadow_applied := -1
var _accum := 0.0
var _frames := 0
var _onscreen := true
var _procedural := true
var _far := false              # far LOD active (weapon on the hand attachment, no procedural layer)
var _far_forced := false
var _shadow_only := false
var _last_fire_t := -1.0
var _cam_dist := 0.0
## Last frame's measured CPU cost of advance() in microseconds (perf diagnostics).
var last_cost_usec := 0
var _w_twist := PackedFloat32Array([0.22, 0.26, 0.3, 0.12, 0.1])
var _w_spine3 := PackedFloat32Array([0.3, 0.35, 0.35, 0.0, 0.0])
var _w_neck46 := PackedFloat32Array([0.4, 0.6])
var _w_neck55 := PackedFloat32Array([0.5, 0.5])
var _neck_head := PackedInt32Array()


func _ready() -> void:
	set_process(_auto)


# =============================================================================================
# Build / cosmetics
# =============================================================================================
static func get_variant_count() -> int:
	return VARIANT_COUNT


func build(variant: int, accent: Color, cosmetics: Dictionary = {}) -> void:
	variant = clampi(variant, 0, VARIANT_COUNT - 1)
	if _built and variant == _variant:
		_accent = accent
		set_cosmetics(cosmetics)
		return
	_teardown()
	_variant = variant
	_accent = accent
	var ps := Lib.operator_scene(variant)
	_is_fallback = ps == null
	if ps == null:
		ps = Lib.ual_scene()
	_body = ps.instantiate() as Node3D
	_body.name = "Body"
	_body.rotation = Vector3(0.0, PI, 0.0)  # authored facing +Z
	add_child(_body)
	_rig = _body.get_node_or_null(^"Rig") as Node3D
	_skel = _body.find_child("Skeleton3D", true, false) as Skeleton3D
	if _skel == null:
		push_error("OperatorCharacter: body has no Skeleton3D")
		return
	if _rig == null:
		_rig = _skel.get_parent() as Node3D
	var ap := _body.find_child("AnimationPlayer", true, false)
	if ap != null:
		ap.get_parent().remove_child(ap)
		ap.free()
	_scale = _rig.scale.y if _rig != null else 1.0
	# Skeleton space -> character space: walk the node chain (keeps the Rig node's uniform scale).
	var s2c_x := Transform3D.IDENTITY
	var cur: Node = _skel
	while cur != null and cur != self:
		if cur is Node3D:
			s2c_x = (cur as Node3D).transform * s2c_x
		cur = cur.get_parent()
	_scale = s2c_x.basis.get_scale().y
	_s2c = s2c_x
	_c2s = s2c_x.affine_inverse()
	_s2c_rot = s2c_x.basis.get_rotation_quaternion()
	_c2s_rot = _s2c_rot.inverse()
	_poser = Poser.new()
	if not _poser.setup(_skel):
		push_error("OperatorCharacter: skeleton is not the UAL DEF rig")
	_neck_head = PackedInt32Array([_poser.neck, _poser.head])
	_meshes.clear()
	for m in _body.find_children("*", "MeshInstance3D", true, false):
		_meshes.append(m as MeshInstance3D)
	_head_top_sock = _body.find_child("sock_head_top", true, false) as Node3D
	_head_top_off = Vector3(0.0, HEAD_TO_TOP, 0.0)
	if _head_top_sock != null and _head_top_sock.get_parent() is BoneAttachment3D \
			and (_head_top_sock.get_parent() as BoneAttachment3D).bone_name == "DEF-head":
		_head_top_off = _head_top_sock.position
	var lu := _poser.lpos[_poser.fa_l].length()
	var lf := _poser.lpos[_poser.ha_l].length()
	_reach_l = (lu + lf) * 0.985
	_setup_fingers()
	_foot_rest_l = _skel.get_bone_global_rest(_poser.ft_l).basis.get_rotation_quaternion()
	_foot_rest_r = _skel.get_bone_global_rest(_poser.ft_r).basis.get_rotation_quaternion()
	_gait_w = Lib.GAIT[&"Walk"]
	_gait_j = Lib.GAIT[&"Jog_Fwd"]
	_gait_s = Lib.GAIT[&"Sprint"]
	_gait_c = Lib.GAIT[&"Crouch_Fwd"]
	_gait_d = Lib.GAIT[&"Downed_Crawl"]
	# Hands.
	_hand_r = BoneAttachment3D.new()
	_hand_r.name = "HandR"
	_hand_r.bone_name = "DEF-hand.R"
	_skel.add_child(_hand_r)
	_hand_l = BoneAttachment3D.new()
	_hand_l.name = "HandL"
	_hand_l.bone_name = "DEF-hand.L"
	_skel.add_child(_hand_l)
	# Animation tree (manual processing).
	_tree = AnimationTree.new()
	_tree.name = "AnimTree"
	_body.add_child(_tree)
	_tree.root_node = NodePath("..")
	_tree.add_animation_library(&"", Lib.library())
	var root_graph := Lib.tree_root()
	_pose_node = root_graph.get_node(&"pose") as AnimationNodeAnimation
	_tree.tree_root = root_graph
	_tree.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_tree.active = true
	_mode = -1
	# Weapon pivot + visibility notifier.
	_pivot = Node3D.new()
	_pivot.name = "WeaponPivot"
	add_child(_pivot)
	if _notifier == null:
		_notifier = VisibleOnScreenNotifier3D.new()
		_notifier.name = "OnScreen"
		_notifier.aabb = AABB(Vector3(-0.8, 0.0, -0.8), Vector3(1.6, 2.1, 1.6))
		_notifier.screen_entered.connect(func() -> void: _onscreen = true)
		_notifier.screen_exited.connect(func() -> void: _onscreen = false)
		add_child(_notifier)
	_built = true
	_apply_materials()
	set_cosmetics(cosmetics)
	_shadow_applied = -1
	_apply_shadow(true)
	if _weapon != null:
		var w := _weapon
		var wid := _weapon_id
		_weapon = null
		_attach_weapon(w, wid)
	_w_finger_r = -1.0
	_w_finger_l = -1.0
	advance(0.0)


func _teardown() -> void:
	if _weapon != null and _weapon.get_parent() != null and (_weapon.get_parent() == _pivot or _weapon.get_parent() == _hand_r):
		_weapon.get_parent().remove_child(_weapon)
	if _body != null:
		_body.queue_free()
		remove_child(_body)
	if _pivot != null:
		_pivot.queue_free()
		remove_child(_pivot)
	_body = null
	_pivot = null
	_skel = null
	_tree = null
	_built = false


func _setup_fingers() -> void:
	_finger_idx_r = _poser.fingers_r
	_finger_idx_l = _poser.fingers_l
	_fq_relaxed.clear()
	_fq_grip_r.clear()
	_fq_grip_l.clear()
	_fq_fist_l.clear()
	for i in _finger_idx_r:
		var bn := _skel.get_bone_name(i)
		var rest := _skel.get_bone_rest(i).basis.get_rotation_quaternion()
		_fq_relaxed.append(Lib.fingers_relaxed.get(bn, rest))
		_fq_grip_r.append(Lib.fingers_grip_r.get(bn, rest))
	for i in _finger_idx_l:
		var bn := _skel.get_bone_name(i)
		var rest := _skel.get_bone_rest(i).basis.get_rotation_quaternion()
		_fq_relaxed.append(Lib.fingers_relaxed.get(bn, rest))
		_fq_grip_l.append(Lib.fingers_support_l.get(bn, rest))
		_fq_fist_l.append(Lib.fingers_fist_l.get(bn, rest))


func set_cosmetics(cosmetics: Dictionary) -> void:
	_cosmetics = cosmetics.duplicate()
	if not _built:
		return
	# Cosmetic mesh toggles: cos_<slot>_<name>; <name>=="default" when nothing chosen.
	var slots := {}
	for m in _meshes:
		var n := String(m.name)
		if not n.begins_with("cos_"):
			continue
		var rest := n.substr(4)
		var us := rest.find("_")
		if us < 0:
			continue
		var slot := rest.substr(0, us)
		if not slots.has(slot):
			slots[slot] = []
		(slots[slot] as Array).append([m, rest.substr(us + 1)])
	for slot: String in slots:
		var want := String(_cosmetics.get(slot, _cosmetics.get(StringName(slot), &"default")))
		var found := false
		for e: Array in slots[slot]:
			if e[1] == want:
				found = true
		if not found and want != "none":
			want = "default"
		for e: Array in slots[slot]:
			(e[0] as MeshInstance3D).visible = e[1] == want
	_apply_materials()


func _apply_materials() -> void:
	var visor: Color = _cosmetics.get("visor", _cosmetics.get(&"visor", _accent))
	var tint_v: Variant = _cosmetics.get("body_tint", _cosmetics.get(&"body_tint", null))
	for m in _meshes:
		if m.mesh == null:
			continue
		for si in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(si)
			if src == null:
				continue
			var nm := String(src.resource_name)
			var mat: StandardMaterial3D = null
			if _is_fallback:
				mat = StandardMaterial3D.new()
				if nm.begins_with("M_Joints"):
					mat.albedo_color = _accent.darkened(0.15)
					mat.metallic = 0.35
					mat.roughness = 0.38
					mat.emission_enabled = true
					mat.emission = _accent
					mat.emission_energy_multiplier = 0.12
				else:
					var base := Color(0.115, 0.115, 0.13).lerp(_accent, 0.1)
					if tint_v is Color:
						base = base.lerp(tint_v as Color, 0.5)
					mat.albedo_color = base
					mat.roughness = 0.62
					mat.metallic = 0.08
			elif nm.begins_with("M_Accent") and src is StandardMaterial3D:
				mat = (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				mat.albedo_color = _accent
				mat.emission_enabled = true
				mat.emission = _accent
			elif nm.begins_with("M_Visor") and src is StandardMaterial3D:
				mat = (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				mat.albedo_color = Color(visor.r * 0.25, visor.g * 0.25, visor.b * 0.25, mat.albedo_color.a)
				mat.metallic = 0.7
				mat.roughness = 0.08
				mat.emission_enabled = true
				mat.emission = visor
				mat.emission_energy_multiplier = 0.35
			elif tint_v is Color and nm.begins_with("M_Body") and src is StandardMaterial3D:
				mat = (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				mat.albedo_color = mat.albedo_color * (tint_v as Color)
			if mat != null:
				m.set_surface_override_material(si, mat)


# =============================================================================================
# Inputs
# =============================================================================================
func set_motion(local_velocity: Vector3, grounded: bool, sprint: bool, crouch: bool, slide: bool) -> void:
	_vel = local_velocity
	_grounded = grounded
	_sprint = sprint
	_crouch = crouch
	_slide = slide
	if _pose != &"" and Vector2(local_velocity.x, local_velocity.z).length_squared() > 0.25:
		_pose = &""


func set_aim(pitch_rad: float, yaw_offset_rad: float = 0.0) -> void:
	_pitch = clampf(pitch_rad, -1.4, 1.4)
	_yaw_off = clampf(yaw_offset_rad, -1.3, 1.3)


func set_life(state: int) -> void:
	if state == _life:
		return
	_life = state
	_death_t = 0.0
	if state != LIFE_ALIVE:
		_reload_t = -1.0


func set_reviving(on: bool) -> void:
	_reviving = on


func set_seated(on: bool, profile: Variant = &"upright") -> void:
	if on == _seated and (not on or (typeof(profile) == typeof(_seat_src) and profile == _seat_src)):
		return
	_seated = on
	_seat_src = profile
	if on:
		_seat = resolve_seat_profile(profile)


static func resolve_seat_profile(profile: Variant) -> Dictionary:
	var base: Dictionary = (SEAT_PRESETS[&"upright"] as Dictionary).duplicate()
	if profile is StringName or profile is String:
		var k := StringName(profile)
		if SEAT_PRESETS.has(k):
			base = (SEAT_PRESETS[k] as Dictionary).duplicate()
	elif profile is Dictionary:
		var d: Dictionary = profile
		if d.has("preset") and SEAT_PRESETS.has(StringName(d["preset"])):
			base = (SEAT_PRESETS[StringName(d["preset"])] as Dictionary).duplicate()
		for k: Variant in d:
			base[String(k)] = d[k]
	var hip_h := clampf(float(base.get("hip_h", 0.48)), 0.12, 1.0)
	var recline := clampf(float(base.get("recline", 0.12)), -0.5, 1.2)
	var head_max := float(base.get("head_max", 1.5))
	var room := head_max - hip_h - 0.04 - HEAD_TO_TOP
	if room < 0.68 * cos(recline):
		recline = clampf(acos(clampf(room / 0.68, 0.0, 1.0)), recline, 1.2)
	return {
		"hip_h": hip_h, "recline": recline, "head_max": head_max,
		"thigh": clampf(float(base.get("thigh", 1.45)), 0.3, 1.75),
		"head_pitch": float(base.get("head_pitch", 0.0)),
		"splay": float(base.get("splay", 0.06)),
		"arms": StringName(base.get("arms", &"weapon")),
	}


# =============================================================================================
# Weapon
# =============================================================================================
func set_weapon_model(model: Node3D, weapon_id: StringName = &"") -> void:
	if model == _weapon and model != null:
		return
	if _switch_t >= 0.0 and _switch_t < 0.5:
		if _pending_set and _pending_model != null and _pending_model != model and _pending_model != _weapon:
			_pending_model.queue_free()
		_pending_set = true
		_pending_model = model
		_pending_id = weapon_id
		return
	_attach_weapon(model, weapon_id)


func _attach_weapon(model: Node3D, weapon_id: StringName) -> void:
	if _weapon != null and _weapon != model:
		if _weapon.get_parent() != null:
			_weapon.get_parent().remove_child(_weapon)
		_weapon.queue_free()
	_weapon = model
	_weapon_id = weapon_id
	_muzzle = null
	if model == null:
		_prof = {}
		_cls = &""
		return
	if model.get_parent() != null:
		model.get_parent().remove_child(model)
	if _pivot != null:
		_pivot.add_child(model)
	_prof = WP.build(model, weapon_id)
	_cls = _prof["cls"]
	_muzzle = _prof["muzzle"]
	_park_weapon()
	_set_weapon_shadow(model, _shadow_applied != 0)
	_w_finger_r = -1.0
	_w_finger_l = -1.0


## One shot. Safe to call every frame (full-auto): impulses closer than 40 ms coalesce and the
## recoil spring is clamped, so repeated calls never blow up.
func play_fire(strength: float = 1.0) -> void:
	if _t - _last_fire_t < 0.04 and _last_fire_t >= 0.0:
		return
	_last_fire_t = _t
	var k := float(_prof.get("recoil", 1.0)) if not _prof.is_empty() else 0.5
	_rec_v = minf(_rec_v + 9.0 * clampf(strength, 0.0, 3.0) * k, 14.0)


## Starts the reload gesture; calls while one is already running are ignored (idempotent).
func play_reload(duration: float = 2.0) -> void:
	if _cls == &"melee1h" or _cls == &"melee2h" or _weapon == null:
		return
	if _reload_t >= 0.0:
		return
	_reload_dur = maxf(0.4, duration)
	_reload_t = 0.0


## Idempotent while a switch gesture is in progress.
func play_switch() -> void:
	if _switch_t >= 0.0 and _switch_t < 0.5:
		return
	_switch_t = 0.0
	_reload_t = -1.0


func play_hit(from_dir: Vector3 = Vector3.ZERO) -> void:
	var d := Vector3(0, 0, -1)
	if from_dir.length_squared() > 1e-4:
		d = (global_transform.basis.inverse() * from_dir)
		d.y = 0.0
		d = d.normalized() if d.length_squared() > 1e-6 else Vector3(0, 0, -1)
	# Torso snaps away from the source: source in front (-Z) -> pitch back.
	_hit_v += Vector2(d.z * 7.0, -d.x * 6.0)


func play_jump() -> void:
	_air_t = 1.0
	_sq_v += 0.5


func play_land(impact: float) -> void:
	_air_t = 0.0
	_sq_v -= clampf(impact, 0.0, 2.0) * 1.5


func play_pose(pose_name: StringName) -> void:
	if not POSE_CLIPS.has(pose_name):
		_pose = &""
		return
	_pose = pose_name
	_pose_t = 0.0
	if _pose_node != null:
		_pose_node.animation = POSE_CLIPS[pose_name]
	if pose_name == &"draw_weapon":
		_switch_t = 0.5
		_w_low = 0.0


# =============================================================================================
# Queries
# =============================================================================================
func get_head_position() -> Vector3:
	if not _built:
		return global_position + Vector3(0, 1.65, 0)
	var hp := _s2c * (_poser.gpos[_poser.head] + _poser.grot[_poser.head] * Vector3(0, 0.1, 0.0))
	return global_transform * hp


func get_head_top_height() -> float:
	if not _built:
		return 1.83
	return (_s2c * (_poser.gpos[_poser.head] + _poser.grot[_poser.head] * _head_top_off)).y


func get_muzzle_world_position() -> Vector3:
	if _muzzle != null and _weapon_shown and _muzzle.is_inside_tree():
		return _muzzle.global_position
	if _weapon != null and _weapon_shown and _weapon.is_inside_tree() and not _prof.is_empty():
		return _weapon.global_transform * (_prof["muzzle_local"] as Vector3)
	return get_head_position() + global_transform.basis * Vector3(0, -0.05, -0.6)


func get_hand_node(right: bool = true) -> Node3D:
	return _hand_r if right else _hand_l


func get_skeleton() -> Skeleton3D:
	return _skel


func get_weapon_pivot() -> Node3D:
	return _pivot


## Character-space positions of a bone from the procedural FK (valid after advance()).
func get_bone_position_local(bone_name: String) -> Vector3:
	var i := _skel.find_bone(bone_name) if _skel != null else -1
	if i < 0:
		return Vector3.ZERO
	return _s2c * _bone_global_skel(i)


func _bone_global_skel(i: int) -> Vector3:
	var pos := Vector3.ZERO
	var rot := Quaternion.IDENTITY
	var chain: Array[int] = []
	var b := i
	while b >= 0:
		chain.push_front(b)
		b = _skel.get_bone_parent(b)
	for c in chain:
		pos = pos + rot * _skel.get_bone_pose_position(c)
		rot = rot * _skel.get_bone_pose_rotation(c)
	return pos


## Palm contact point (global) computed from the current skeleton pose (tests).
func get_palm_world(right: bool = true) -> Vector3:
	var i := _poser.ha_r if right else _poser.ha_l
	var pos := Vector3.ZERO
	var rot := Quaternion.IDENTITY
	var chain: Array[int] = []
	var b := i
	while b >= 0:
		chain.push_front(b)
		b = _skel.get_bone_parent(b)
	for c in chain:
		pos = pos + rot * _skel.get_bone_pose_position(c)
		rot = rot * _skel.get_bone_pose_rotation(c)
	var palm := WP.PALM_R if right else WP.PALM_L
	return global_transform * (_s2c * (pos + rot * palm))


## Grip marker (palm target) in global space, or Vector3.INF when that hand is not on the weapon.
func get_grip_target_world(right: bool = true) -> Vector3:
	if _weapon == null or _prof.is_empty() or not _weapon_shown:
		return Vector3.INF
	if not right and not bool(_prof["two_hand"]):
		return Vector3.INF
	if not right and _mode == MODE_DOWNED:
		return Vector3.INF
	if not right and _grip_l_eff != Vector3.INF:
		return global_transform * _grip_l_eff
	var pl: Vector3 = _prof["palm_r"] if right else _prof["palm_l"]
	return global_transform * (_pivot.transform * _weapon.transform * pl)


func get_mode() -> int:
	return _mode


func get_weapon_class() -> StringName:
	return _cls


# =============================================================================================
# LOD / processing
# =============================================================================================
func set_lod_bias(b: float) -> void:
	_lod_bias = maxf(0.1, b)
	for m in _meshes:
		m.lod_bias = _lod_bias


func set_shadow(on: bool) -> void:
	_shadow_on = on
	_shadow_applied = -1
	_apply_shadow(_cam_dist < FULL_RATE_DIST)


## First-person owner: every mesh (body, cosmetics, weapon) only casts shadows, never renders.
func set_shadow_only(on: bool) -> void:
	_shadow_only = on
	_shadow_applied = -1
	_apply_shadow(_cam_dist < FULL_RATE_DIST)


func _shadow_mode(on: bool) -> GeometryInstance3D.ShadowCastingSetting:
	if _shadow_only:
		return GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	return GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _apply_shadow(near: bool) -> void:
	var want := 2 if _shadow_only else (1 if (_shadow_on and near) else 0)
	if want == _shadow_applied:
		return
	_shadow_applied = want
	var mode := _shadow_mode(want == 1)
	for m in _meshes:
		m.cast_shadow = mode
	if _weapon != null:
		_set_weapon_shadow(_weapon, want == 1)


func _set_weapon_shadow(n: Node, on: bool) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).cast_shadow = _shadow_mode(on)
	for c in n.get_children():
		_set_weapon_shadow(c, on)


func set_auto_advance(on: bool) -> void:
	_auto = on
	set_process(on)


## Manual drivers (auto_advance off): force the far LOD (plain AnimationTree, weapon on the hand).
func set_far_lod(on: bool) -> void:
	_far_forced = on
	_set_far(on)


func _set_far(on: bool) -> void:
	_procedural = not on
	if on == _far:
		return
	_far = on
	if _tree != null:
		_tree.set(P_FAR, 0.0)
	_park_weapon()


## Parents the weapon to the pivot (near: procedural hold) or the right-hand attachment (far LOD).
func _park_weapon() -> void:
	if _weapon == null or _pivot == null or _hand_r == null:
		return
	var want: Node3D = _hand_r if _far else _pivot
	if _weapon.get_parent() != want:
		if _weapon.get_parent() != null:
			_weapon.get_parent().remove_child(_weapon)
		want.add_child(_weapon)
	if _far and not _prof.is_empty():
		_weapon.transform = (_prof["grip_r"] as Transform3D).affine_inverse()
	else:
		_weapon.transform = Transform3D.IDENTITY


func _process(delta: float) -> void:
	if not _built:
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	_cam_dist = cam.global_position.distance_to(global_position) if cam != null else 0.0
	var d := _cam_dist / _lod_bias
	var interval := 1
	if d > SLOW_DIST:
		interval = 3
	elif d > FULL_RATE_DIST:
		interval = 2
	if not _onscreen:
		interval = 6
	_apply_shadow(d < FULL_RATE_DIST)
	_accum += delta
	_frames += 1
	if _frames < interval:
		return
	_set_far(_far_forced or not _onscreen or d > IK_DIST)
	advance(_accum)
	_accum = 0.0
	_frames = 0


# =============================================================================================
# Per-frame update
# =============================================================================================
func advance(delta: float) -> void:
	if not _built or _tree == null:
		return
	var t0 := Time.get_ticks_usec()
	delta = clampf(delta, 0.0, 0.25)
	_t += delta
	_update_state(delta)
	if _far:
		# Far LOD: plain AnimationTree; the weapon rides the right-hand attachment.
		var carry := _weapon_shown and (_mode == MODE_LOCO or _mode == MODE_POSE)
		_tree.set(P_FAR, 1.0 if carry else 0.0)
		_tree.advance(delta)
		last_cost_usec = Time.get_ticks_usec() - t0
		return
	_tree.advance(delta)
	if _poser.ok:
		_poser.read()
		if _procedural:
			_apply_procedural(delta)
		else:
			_place_weapon(_poser.gpos[_poser.sp3], 0.0)
		_poser.write()
		if _procedural and _cam_dist < HALF_RATE_DIST:
			_update_fingers()
	last_cost_usec = Time.get_ticks_usec() - t0


static func _damp(cur: float, target: float, rate: float, dt: float) -> float:
	return lerpf(cur, target, 1.0 - exp(-rate * dt))


func _update_state(dt: float) -> void:
	var spd := Vector2(_vel.x, _vel.z).length()
	# --- mode
	var m := MODE_LOCO
	if _life == LIFE_DEAD:
		m = MODE_DEATH
	elif _life == LIFE_DOWNED:
		m = MODE_DOWNED
	elif _seated:
		m = MODE_DRIVE if _seat.get("arms", &"weapon") == &"wheel" else MODE_SIT
	elif _reviving:
		m = MODE_REVIVE
	elif _slide:
		m = MODE_SIT
	elif _pose != &"":
		m = MODE_POSE
	if m != _mode:
		_mode = m
		_tree.set(P_MODE, MODE_NAMES[m])
	if _life == LIFE_DEAD:
		_death_t += dt
	_pose_t += dt
	# --- springs
	_rec_v += (-260.0 * _rec_x - 2.0 * 0.62 * sqrt(260.0) * _rec_v) * dt
	_rec_x += _rec_v * dt
	_hit_v += (-150.0 * _hit - 2.0 * 0.4 * sqrt(150.0) * _hit_v) * dt
	_hit += _hit_v * dt
	_sq_v += (-170.0 * _sq_x - 2.0 * 0.55 * sqrt(170.0) * _sq_v) * dt
	_sq_x += _sq_v * dt
	if _reload_t >= 0.0:
		_reload_t += dt / _reload_dur
		if _reload_t >= 1.0:
			_reload_t = -1.0
	if _switch_t >= 0.0:
		var prev := _switch_t
		_switch_t += dt / 0.6
		if prev < 0.5 and _switch_t >= 0.5 and _pending_set:
			_pending_set = false
			_attach_weapon(_pending_model, _pending_id)
			_pending_model = null
		if _switch_t >= 1.0:
			_switch_t = -1.0
	# --- locomotion blend
	var theta := atan2(-_vel.x, -_vel.z)
	if spd > 0.4:
		if _back:
			if absf(theta) < deg_to_rad(80.0):
				_back = false
		elif absf(theta) > deg_to_rad(108.0):
			_back = true
	var target_yaw := 0.0
	if spd > 0.4 and _mode == MODE_LOCO:
		target_yaw = wrapf(theta - PI, -PI, PI) if _back else theta
		target_yaw = clampf(target_yaw, -1.15, 1.15)
	_yaw_lower = _damp(_yaw_lower, target_yaw, 9.0, dt)
	_w_crouch = _damp(_w_crouch, 1.0 if _crouch else 0.0, 10.0, dt)
	if _grounded:
		_air_t = maxf(0.0, _air_t - dt * 4.0) if _air_t < 0.9 else 0.85
	else:
		_air_t = minf(1.0, _air_t + dt * 6.0)
	_w_air = _damp(_w_air, 1.0 if (not _grounded and _air_t > 0.5) else 0.0, 12.0, dt)
	var W := _gait_w.z
	var J := _gait_j.z
	var S := _gait_s.z
	var wj := 0.0
	var js := 0.0
	var stand := 0.0
	if spd < W:
		stand = spd / W
	elif spd < J:
		stand = 1.0
		wj = (spd - W) / (J - W)
	else:
		stand = 1.0
		wj = 1.0
		js = clampf((spd - J) / (S - J), 0.0, 1.0)
	if not _sprint:
		js = minf(js, 0.3)
	var nat := lerpf(lerpf(W, J, wj), S, js)
	var length := lerpf(lerpf(_gait_w.x, _gait_j.x, wj), _gait_s.x, js)
	var rate_s := clampf(spd / nat, 0.5, 1.65)
	var cm := clampf(spd / 0.5, 0.0, 1.0)
	var rate_c := clampf(spd / _gait_c.z, 0.5, 3.0)
	_w_move = _damp(_w_move, stand, 14.0, dt)
	var prate := lerpf(rate_s / length, rate_c / _gait_c.x, _w_crouch)
	_phase = fposmod(_phase + dt * prate * (-1.0 if _back else 1.0), 1.0)
	_tree.set(P_WALK, fposmod(_phase + _gait_w.y, 1.0) * _gait_w.x)
	_tree.set(P_JOG, fposmod(_phase + _gait_j.y, 1.0) * _gait_j.x)
	_tree.set(P_SPR, fposmod(_phase + _gait_s.y, 1.0) * _gait_s.x)
	_tree.set(P_CFWD, fposmod(_phase + _gait_c.y, 1.0) * _gait_c.x)
	_tree.set(P_WJ, wj)
	_tree.set(P_JS, js)
	_tree.set(P_STAND, _w_move)
	_tree.set(P_CROUCHM, cm)
	_tree.set(P_LOCO, _w_crouch)
	_tree.set(P_AIR, _w_air)
	# --- downed crawl
	_w_crawl = _damp(_w_crawl, clampf(spd / 0.5, 0.0, 1.0), 8.0, dt)
	var crawl_back := _vel.z > 0.3
	_dphase = fposmod(_dphase + dt * (spd / _gait_d.z) / _gait_d.x * (-1.0 if crawl_back else 1.0), 1.0)
	_tree.set(P_DCRAWL, _dphase * _gait_d.x)
	_tree.set(P_DOWNED, _w_crawl)
	# --- procedural weights
	_w_seat = _damp(_w_seat, 1.0 if (_seated and _mode != MODE_DOWNED and _mode != MODE_DEATH) else 0.0, 9.0, dt)
	_w_slide = _damp(_w_slide, 1.0 if (_mode == MODE_SIT and not _seated) else 0.0, 12.0, dt)
	var show := _weapon != null
	if _mode == MODE_DEATH and _death_t > 0.2:
		show = false
	if _mode == MODE_REVIVE or _mode == MODE_DRIVE:
		show = false
	if _mode == MODE_DOWNED and _cls != &"pistol":
		show = false
	if _seated and _seat.get("arms", &"weapon") == &"wheel":
		show = false
	if show != _weapon_shown:
		_weapon_shown = show
		if _weapon != null:
			_weapon.visible = show
	var ik_r := 1.0 if show and _mode != MODE_DEATH else 0.0
	var ik_l := ik_r if (show and bool(_prof.get("two_hand", false)) and _mode != MODE_DOWNED) else 0.0
	_w_ik_r = _damp(_w_ik_r, ik_r, 14.0, dt)
	_w_ik_l = _damp(_w_ik_l, ik_l, 14.0, dt)
	var aim_w := 1.0
	match _mode:
		MODE_DEATH:
			aim_w = 0.0
		MODE_REVIVE:
			aim_w = 0.25
		MODE_DRIVE:
			aim_w = 0.5
	_w_aim = _damp(_w_aim, aim_w, 8.0, dt)
	var low := 0.0
	if _mode == MODE_LOCO and _sprint and spd > J * 0.8 and _grounded:
		low = 1.0
	if _mode == MODE_POSE and (_pose == &"idle" or _pose == &"lobby_idle" or _pose == &"look_up"):
		low = 0.85
	_w_low = _damp(_w_low, low, 8.0, dt)
	_w_tuck = _damp(_w_tuck, 1.0 if (_mode == MODE_LOCO and _crouch and spd > 0.6) else 0.0, 8.0, dt)


# =============================================================================================
# Procedural layer
# =============================================================================================
func _apply_procedural(dt: float) -> void:
	var p := _poser
	var up := Vector3.UP
	var yaw_aim := _yaw_off
	var pitch := _pitch
	if _mode == MODE_POSE:
		yaw_aim = 0.0
		pitch = 0.62 if _pose == &"look_up" else (-0.32 if _pose == &"lobby_inspect" else 0.0)
	var aim_q_c := Quaternion(up, yaw_aim)
	var right_c := aim_q_c * Vector3.RIGHT
	var axis_pitch := _c2s_rot * right_c                    # +angle pitches up
	var axis_fwd := _c2s_rot * (aim_q_c * Vector3.FORWARD)  # roll axis
	var loco := _mode == MODE_LOCO
	# ---------------- hips stage
	var squash := clampf(-_sq_x, -0.03, 0.16) if (loco and _grounded) else 0.0
	var keep_feet := absf(squash) > 0.004
	var foot_l := p.gpos[p.ft_l]
	var foot_r := p.gpos[p.ft_r]
	var foot_ql := p.grot[p.ft_l]
	var foot_qr := p.grot[p.ft_r]
	var hips_moved := false
	if loco and absf(_yaw_lower) > 0.001:
		p.fk_bone(p.hips)
		p.rotate_global(p.hips, Quaternion(up, _yaw_lower))
		hips_moved = true
	if keep_feet:
		p.set_global_pos(p.hips, p.gpos[p.hips] - Vector3(0, squash / _scale, 0))
		hips_moved = true
	var seat_w := _w_seat
	var slide_w := _w_slide * (1.0 - _w_seat)
	if seat_w > 0.001 or slide_w > 0.001:
		_stage_seat_hips(seat_w, slide_w)
		hips_moved = true
	if hips_moved:
		p.fk_list(p.spine_up)
	# ---------------- spine: counter-twist + aim (+ bladed long-gun stance, chest stabilised in loco)
	var blade := 0.0
	if _weapon_shown and (_cls == &"rifle" or _cls == &"heavy") and (loco or _mode == MODE_POSE):
		blade = BLADE * (1.0 - _w_low) * _w_ik_l
	if loco:
		if not hips_moved:
			p.fk_list(p.spine_up)
		var cf := p.grot[p.sp3] * Vector3(0, 0, 1)
		var cur_yaw := atan2(cf.x, cf.z)
		var stab := lerpf(1.0, 0.45, _w_low) * maxf(_w_aim, 0.5)
		var twist := wrapf(yaw_aim + blade - cur_yaw, -PI, PI) * stab
		p.rotate_chain(p.spine_up, _w_twist_chest, up, twist)
	else:
		var twist := yaw_aim + blade
		if absf(twist) > 0.0005:
			p.rotate_chain(p.spine_up, _w_twist, up, twist * maxf(_w_aim, 0.5))
	p.fk_list(p.spine_up)
	if loco or absf(blade) > 0.001:
		# Head faces the aim direction regardless of the chest blade / clip sway.
		var hf := p.grot[p.head] * Vector3(0, 0, 1)
		var hy := wrapf(yaw_aim - atan2(hf.x, hf.z), -PI, PI) * maxf(_w_aim, 0.5)
		p.rotate_chain(_neck_head, _w_neck46, up, hy)
	var comp := 1.0
	var k_sp := 0.55
	if _mode != MODE_LOCO and _mode != MODE_POSE:
		comp = 0.0
		k_sp = 0.3
	comp *= 1.0 - 0.8 * _w_low
	if _weapon == null or not _weapon_shown:
		k_sp *= 0.5
	var chest_f := p.grot[p.sp3] * Vector3(0, 0, 1)
	var chest_pitch := asin(clampf(chest_f.y, -1.0, 1.0))
	var sp_delta := (pitch * k_sp - chest_pitch * comp * 0.7) * _w_aim
	sp_delta += (_rec_x * 0.035 - _hit.x * 0.09) * _w_aim
	p.rotate_chain(p.spine_up, _w_spine3, axis_pitch, sp_delta)
	if absf(_hit.y) > 0.001:
		p.rotate_chain(p.spine_up, _w_spine3, axis_fwd, _hit.y * 0.08)
	p.fk_list(p.spine_up)
	var head_f := p.grot[p.head] * Vector3(0, 0, 1)
	var head_pitch := asin(clampf(head_f.y, -1.0, 1.0))
	var head_target := pitch
	if seat_w > 0.001:
		head_target += float(_seat.get("head_pitch", 0.0)) * seat_w
	p.rotate_chain(_neck_head, _w_neck46, axis_pitch,
		(head_target - head_pitch) * _w_aim * 0.85)
	p.fk_list(_neck_head)
	if seat_w > 0.001:
		_stage_seat_headroom(seat_w)
	p.fk_list(p.arms)
	# ---------------- legs
	if seat_w > 0.001 or slide_w > 0.001:
		p.fk_list(p.legs)
		_stage_seat_legs(seat_w, slide_w)
	elif keep_feet:
		p.fk_list(p.legs)
		p.solve_two_bone(p.th_l, p.shin_l, p.ft_l, Poser.CHAIN_LEG_L, foot_l, foot_ql, _c2s_rot * Vector3(0, 0.3, -1), 1.0)
		p.solve_two_bone(p.th_r, p.shin_r, p.ft_r, Poser.CHAIN_LEG_R, foot_r, foot_qr, _c2s_rot * Vector3(0, 0.3, -1), 1.0)
	# ---------------- weapon + arms
	_place_weapon(p.gpos[p.sp3], dt)
	if _weapon != null and (_w_ik_r > 0.001 or _w_ik_l > 0.001):
		_stage_arms()


func _stage_seat_hips(seat_w: float, slide_w: float) -> void:
	var p := _poser
	var hip_h := float(_seat.get("hip_h", 0.48)) if seat_w > 0.0 else 0.36
	var recline := float(_seat.get("recline", 0.12)) if seat_w > 0.0 else 0.42
	var w := maxf(seat_w, slide_w)
	if slide_w > seat_w:
		hip_h = 0.36
		recline = 0.42
	var target := _c2s * Vector3(0.0, hip_h, 0.03)
	p.fk_bone(p.hips)
	var cur := p.gpos[p.hips]
	p.set_global_pos(p.hips, cur.lerp(target, w))
	# Torso recline measured hips->neck in character space (+ = leaning back).
	p.fk_list(p.spine_up)
	var v := _s2c_rot * (p.gpos[p.neck] - p.gpos[p.hips])
	var rc := atan2(v.z, v.y)
	var delta := (recline - rc) * w
	p.rotate_global(p.hips, Quaternion(_c2s_rot * Vector3.RIGHT, delta))


func _stage_seat_headroom(w: float) -> void:
	var p := _poser
	var head_max := float(_seat.get("head_max", 1.5)) - 0.015
	var top := (_s2c * (p.gpos[p.head] + p.grot[p.head] * _head_top_off)).y
	if top <= head_max:
		return
	var pivot := _s2c * p.gpos[p.sp1]
	var hc := _s2c * p.gpos[p.head]
	var dy := hc.y - pivot.y
	var dz := hc.z - pivot.z
	var r := sqrt(dy * dy + dz * dz)
	if r < 0.05:
		return
	var a := atan2(dz, dy)
	var want_dy := clampf(dy - (top - head_max), -r, r)
	var a2 := acos(clampf(want_dy / r, -1.0, 1.0))
	var delta := (a2 - a) * w
	p.rotate_global(p.sp1, Quaternion(_c2s_rot * Vector3.RIGHT, delta))
	p.fk_list(p.spine_up)
	# Keep the eyes level-ish after leaning back.
	p.rotate_chain(_neck_head, _w_neck55, _c2s_rot * Vector3.RIGHT, -delta * 0.7)
	p.fk_list(_neck_head)


func _stage_seat_legs(seat_w: float, slide_w: float) -> void:
	var p := _poser
	var s := _scale
	if slide_w > seat_w:
		var w := slide_w
		var fl := _c2s * Vector3(-0.12, 0.09, -0.86)
		var fr := _c2s * Vector3(0.17, 0.07, -0.30)
		var toe_up := Poser.basis_from_xy(Vector3(1, 0, 0), Vector3(0, 0.55, 0.84))
		p.solve_two_bone(p.th_l, p.shin_l, p.ft_l, Poser.CHAIN_LEG_L, fl, toe_up, Vector3(0, 1, 0.3), w)
		p.solve_two_bone(p.th_r, p.shin_r, p.ft_r, Poser.CHAIN_LEG_R, fr, _foot_rest_r, Vector3(-0.6, 1, 0.5), w)
		return
	var thigh := float(_seat.get("thigh", 1.45))
	var splay := float(_seat.get("splay", 0.06))
	var l1 := p.lpos[p.shin_l].length() * s
	var l2 := p.lpos[p.ft_l].length() * s
	var foot_y := 0.085 * s
	for side in 2:
		var sx := -1.0 if side == 0 else 1.0  # char space: left leg at -X
		var th := p.th_l if side == 0 else p.th_r
		var sn := p.shin_l if side == 0 else p.shin_r
		var ft := p.ft_l if side == 0 else p.ft_r
		var hip_c := _s2c * p.gpos[th]
		var th_a := thigh
		var need := (hip_c.y - foot_y - 0.97 * l2) / l1   # high seat: drop the knee so the foot reaches the floor
		if need > cos(th_a):
			th_a = acos(clampf(need, -1.0, 1.0))
		var dir_t := Vector3(sx * sin(splay * 2.0), -cos(th_a), -sin(th_a)).normalized()
		var knee := hip_c + dir_t * l1
		var dy := knee.y - foot_y
		var dir_s := Vector3(0, -1, 0)
		if dy < l2 and dy > -l2:
			dir_s = Vector3(sx * 0.05, -dy, -sqrt(maxf(0.0, l2 * l2 - dy * dy))).normalized()
		var fq := _foot_rest_l if side == 0 else _foot_rest_r
		p.set_chain_dirs(th, sn, ft, Poser.CHAIN_LEG_L + side, _c2s_rot * dir_t, _c2s_rot * dir_s, fq, seat_w)


## Weapon frame in character space from the chest position + aim, with gestures layered on.
func _place_weapon(chest_skel: Vector3, dt: float) -> void:
	if _pivot == null:
		return
	var chest := _s2c * chest_skel
	var yaw := _yaw_off
	var pitch := clampf(_pitch, -1.25, 1.3)
	if _mode == MODE_POSE:
		yaw = 0.0
		pitch = 0.0
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var hold: Vector3 = _prof.get("hold", Vector3(0.11, 0.1, -0.3)) if not _prof.is_empty() else Vector3(0.11, 0.1, -0.3)
	var down := 0.85 * _w_low + 0.22 * _w_tuck
	var yaw_in := 0.55 * _w_low + 0.1 * _w_tuck
	var roll := 0.0
	var off := Vector3(-0.03 * _w_low, -0.05 * _w_low, 0.06 * _w_low)
	if _switch_t >= 0.0:
		var e := sin(clampf(_switch_t, 0.0, 1.0) * PI)
		down += 1.05 * e
		yaw_in += 0.3 * e
		off += Vector3(0.0, -0.12 * e, 0.08 * e)
	if _reload_t >= 0.0:
		var u := _reload_t
		var e := smoothstep(0.0, 0.12, u) * (1.0 - smoothstep(0.82, 1.0, u))
		roll -= 0.5 * e
		down += 0.28 * e
		yaw_in += 0.12 * e
		off += Vector3(-0.02 * e, -0.03 * e, 0.07 * e)
	if _mode == MODE_POSE and _pose == &"lobby_inspect":
		var ph := _pose_t * 0.9
		roll += 0.85 * sin(ph)
		yaw_in += 0.55 + 0.15 * sin(ph * 0.5)
		down -= 0.25
		off += Vector3(-0.06, 0.04, 0.14)
	if _mode == MODE_POSE and _pose == &"lobby_ready":
		down += 0.18
	if _mode == MODE_DOWNED:
		hold = Vector3(0.05, 0.1, -0.36)
	# Recoil: kick back + muzzle climb.
	var rk := _rec_x
	off += Vector3(0.0, 0.01 * rk, 0.045 * rk)
	var wb := b * Basis(Vector3.UP, yaw_in) * Basis(Vector3.RIGHT, -down + 0.11 * rk) * Basis(Vector3.FORWARD, roll)
	var pos := chest + wb * (hold * _scale) + b * off
	_pivot.transform = Transform3D(wb, pos)


func _stage_arms() -> void:
	var p := _poser
	var wx := _pivot.transform * _weapon.transform
	var gr: Transform3D = _prof["grip_r"]
	var gl: Transform3D = _prof["grip_l"]
	var tr := _c2s * (wx * gr)
	var two := bool(_prof["two_hand"])
	var pistol := _cls == &"pistol"
	var pole_r := Vector3(0.55, -0.8, 0.15) if pistol else Vector3(0.8, -0.55, 0.25)
	var pole_l := Vector3(-0.5, -0.85, 0.1) if pistol else Vector3(-0.6, -0.8, 0.0)
	p.solve_two_bone(p.ua_r, p.fa_r, p.ha_r, Poser.CHAIN_ARM_R, tr.origin, tr.basis.get_rotation_quaternion(),
		_c2s_rot * pole_r, _w_ik_r)
	_grip_l_eff = Vector3.INF
	if _w_ik_l > 0.001 or (_reload_t >= 0.0 and two):
		var tl := wx * gl
		var wl := _w_ik_l
		if _reload_t >= 0.0:
			tl = _reload_hand(wx, tl)
			wl = maxf(wl, _w_ik_r)
		elif not pistol:
			# Out of reach: slide the support hand back along the barrel (never behind the magwell).
			var sh := _s2c * (p.gpos[p.parent[p.ua_l]] + p.grot[p.parent[p.ua_l]] * p.lpos[p.ua_l])
			var axis := wx.basis.z.normalized()      # weapon +Z = towards the stock
			var reach := _reach_l * _scale
			var rel := tl.origin - sh
			if rel.length() > reach:
				var bq := rel.dot(axis)
				var disc := bq * bq - (rel.length_squared() - reach * reach)
				var s := -bq - sqrt(disc) if disc > 0.0 else -bq
				var smax := maxf(0.0, ((_prof["palm_r"] as Vector3).z - 0.11) - (_prof["palm_l"] as Vector3).z)
				s = clampf(s, 0.0, smax)
				tl.origin += axis * s
			_grip_l_eff = tl.origin + tl.basis * WP.PALM_L
		var tls := _c2s * tl
		p.solve_two_bone(p.ua_l, p.fa_l, p.ha_l, Poser.CHAIN_ARM_L, tls.origin, tls.basis.get_rotation_quaternion(),
			_c2s_rot * pole_l, wl)


## Left-hand reload path (character space): grip -> magwell -> belt pouch -> magwell -> grip.
func _reload_hand(wx: Transform3D, grip: Transform3D) -> Transform3D:
	var u := _reload_t
	var mw: Vector3 = _prof["magwell"]
	var palm_in := Poser.basis_from_xy(Vector3(0.9, 0.2, 0.1), Vector3(0.1, -0.35, -0.93))
	var mag := Transform3D(Basis(palm_in), wx * mw - Basis(palm_in) * WP.PALM_L)
	var pouch_rot := Poser.basis_from_xy(Vector3(0.7, 0.0, -0.7), Vector3(0.0, -1.0, 0.05))
	var pouch := Transform3D(Basis(pouch_rot), Vector3(-0.16, 1.0, -0.13) * _scale - Basis(pouch_rot) * WP.PALM_L)
	var a := grip
	var b := mag
	var k := 0.0
	if u < 0.14:
		k = u / 0.14
	elif u < 0.32:
		a = mag
		b = pouch
		k = (u - 0.14) / 0.18
	elif u < 0.46:
		a = pouch
		b = pouch
	elif u < 0.66:
		a = pouch
		b = mag
		k = (u - 0.46) / 0.2
	elif u < 0.82:
		a = mag
		b = mag
	else:
		a = mag
		b = grip
		k = (u - 0.82) / 0.18
	k = smoothstep(0.0, 1.0, k)
	return a.interpolate_with(b, k)


func _update_fingers() -> void:
	var p := _poser
	var wr := 1.0 if (_w_ik_r > 0.5) else 0.0
	var wl := 1.0 if (_w_ik_l > 0.5 or (_reload_t >= 0.0 and _w_ik_r > 0.5)) else 0.0
	var fist := _cls == &"melee2h" or (_cls != &"pistol" and _reload_t < 0.0)
	if wr != _w_finger_r:
		_w_finger_r = wr
		for k in _finger_idx_r.size():
			_skel.set_bone_pose_rotation(_finger_idx_r[k], _fq_grip_r[k] if wr > 0.5 else _fq_relaxed[k])
	if wl != _w_finger_l or fist != _finger_l_fist:
		_w_finger_l = wl
		_finger_l_fist = fist
		var off := _finger_idx_r.size()
		for k in _finger_idx_l.size():
			var q: Quaternion = _fq_relaxed[off + k]
			if wl > 0.5:
				q = _fq_fist_l[k] if fist else _fq_grip_l[k]
			_skel.set_bone_pose_rotation(_finger_idx_l[k], q)
	if p == null:
		return
