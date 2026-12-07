extends Node3D
## Procedural animation driver for a near-LOD student built by StudentAppearance.build_student().
## Root of the student. Feet at y=0, faces -Z.
## API (contract §1): set_anim(state, speed_mps), tick(delta), auto_tick.
## Extras (non-breaking): get_mount_kind(), get_ride_state(), get_profile(), STATES.
## Bones are posed every tick on one Skeleton3D (one skinned mesh = one draw call per student).

const B_HIPS := 0
const B_SPINE := 1
const B_CHEST := 2
const B_HEAD := 3
const B_UA_L := 4
const B_FA_L := 5
const B_UA_R := 6
const B_FA_R := 7
const B_TH_L := 8
const B_SH_L := 9
const B_TH_R := 10
const B_SH_R := 11
const B_PHONE := 12
const BONE_COUNT := 13
const BONE_NAMES := ["hips", "spine", "chest", "head", "upperarm_l", "forearm_l", "upperarm_r", "forearm_r",
	"thigh_l", "shin_l", "thigh_r", "shin_r", "phone"]
const BONE_PARENTS := [-1, 0, 1, 2, 2, 4, 2, 6, 0, 8, 0, 10, 7]

const STATES: Array[StringName] = [&"idle", &"walk", &"run", &"cower", &"cheer", &"wave", &"phone",
	&"ride_bike", &"ride_scooter", &"ride_board", &"sit_bench", &"sit_ground", &"chat", &"lie_lawn"]
const BLEND_TIME := 0.25
## Sitting / lying placement: the hip joint sits straight above the root origin (local x=z=0).
## sit_bench: put the root on the ground directly under the seat centre, facing away from the backrest
## (feet end up ~0.4 m in front, toward -Z). Expected seat surface height = SIT_BENCH_SEAT_Y;
## the hip joint rides SIT_HIP_ABOVE_SEAT*s above it (s = height/1.75).
const SIT_BENCH_SEAT_Y := 0.45
const SIT_HIP_ABOVE_SEAT := 0.165  # pelvis underside sits ~0.16*s below the hip joint
## sit_ground / lie_lawn: root on the lawn surface; hips rest on the ground (values x s).
const SIT_GROUND_HIP_Y := 0.175
const LIE_HIP_Y := 0.12

var auto_tick := false
var profile: Dictionary = {}
var dims: Dictionary = {}
var state: StringName = &"idle"
var speed_mps := 0.0

var _skel: Skeleton3D = null
var _mount: Node3D = null
var _wheels: Array = []        # [Node3D, radius]
var _crank: Node3D = null
var _phase := 0.0
var _t := 0.0
var _crank_a := 0.0
var _blend := 1.0
var _from_pose: Dictionary = {}
var _cur_pose: Dictionary = {}
var _seed_f := 0.0
## Animation LOD (see set_anim_lod): 0 full, 1 reduced-rate, 2 frozen.
var anim_lod := 0
var _lod_acc := 0.0
var _auto_lod := true
var _on_screen := true
var _lod_check := 0.0
var _notifier: VisibleOnScreenNotifier3D = null
var _pose_buf: Dictionary = {}
var _blend_buf: Dictionary = {}

## Tier-1 pose update interval (s) and the self-managed (auto_tick) LOD distances (m).
const ANIM_LOD_STEP := 0.1
const AUTO_LOD_NEAR := 30.0
const AUTO_LOD_FAR := 60.0


func _ready() -> void:
	_update_processing()


func _process(delta: float) -> void:
	if not auto_tick:
		set_process(false)
		return
	if _auto_lod:
		_lod_check -= delta
		if _lod_check <= 0.0:
			_lod_check = 0.25
			_auto_lod_update()
	tick(delta)


## Called by StudentAppearance.build_student.
func setup_rig(skel: Skeleton3D, d: Dictionary, p: Dictionary, mount_node: Node3D, wheels: Array, crank: Node3D) -> void:
	_skel = skel
	dims = d
	profile = p
	_mount = mount_node
	_wheels = wheels
	_crank = crank
	_seed_f = float(int(p.get("seed", 0)) % 1000) * 0.6180339
	_phase = fposmod(_seed_f * 7.0, TAU)
	_t = _seed_f * 3.0
	_lod_acc = fposmod(_seed_f, ANIM_LOD_STEP)
	_pose_buf = new_pose()
	_blend_buf = new_pose()
	state = &"idle"
	_update_mount_visibility()
	tick(0.0)


func set_auto_tick(on: bool) -> void:
	auto_tick = on
	if on and _auto_lod and _notifier == null:
		# self-managed rigs (no crowd manager): cull animation when off-screen / far from the camera
		_notifier = VisibleOnScreenNotifier3D.new()
		_notifier.aabb = AABB(Vector3(-0.6, 0.0, -0.9), Vector3(1.2, 2.1, 1.8))
		add_child(_notifier)
		_notifier.screen_entered.connect(_on_screen_changed.bind(true))
		_notifier.screen_exited.connect(_on_screen_changed.bind(false))
		_on_screen = true  # assume visible until the notifier reports otherwise
	_update_processing()


## Animation LOD, normally driven by the crowd manager (calling this turns off the rig's own
## camera-distance auto LOD). 0 = full pose update every tick; 1 = reduced-rate pose update
## (~10 Hz, staggered per rig, so tick() stays cheap to call every frame); 2 = frozen: tick()
## returns at once and the rig keeps its last pose (hide it yourself if wanted).
func set_anim_lod(tier: int) -> void:
	_auto_lod = false
	_apply_lod(tier)
	_update_processing()


func get_anim_lod() -> int:
	return anim_lod


func _apply_lod(tier: int) -> void:
	tier = clampi(tier, 0, 2)
	if tier == anim_lod:
		return
	if anim_lod == 2:
		_lod_acc = ANIM_LOD_STEP  # refresh the pose on the first tick after unfreezing
	anim_lod = tier


func _update_processing() -> void:
	var run := auto_tick
	if run and _auto_lod:
		run = _on_screen
	elif run:
		run = anim_lod < 2
	set_process(run)


func _on_screen_changed(vis: bool) -> void:
	_on_screen = vis
	if not vis:
		_apply_lod(2)
	else:
		_lod_check = 0.0
	_update_processing()


func _auto_lod_update() -> void:
	var vp := get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		_apply_lod(0)
		return
	var dist := cam.global_position.distance_to(global_position)
	_apply_lod(0 if dist < AUTO_LOD_NEAR else (1 if dist < AUTO_LOD_FAR else 2))


func get_profile() -> Dictionary:
	return profile


## "none" | "bike" | "scooter" | "skateboard"
func get_mount_kind() -> String:
	return String(profile.get("mount", "none"))


## The ride state matching this student's mount (&"walk" if none).
func get_ride_state() -> StringName:
	match get_mount_kind():
		"bike":
			return &"ride_bike"
		"scooter":
			return &"ride_scooter"
		"skateboard":
			return &"ride_board"
	return &"walk"


func set_anim(new_state: StringName, new_speed_mps: float = 0.0) -> void:
	var s := StringName(new_state)
	if not STATES.has(s):
		s = &"idle"
	if s != state:
		_from_pose = _copy_pose(_cur_pose) if not _cur_pose.is_empty() else {}
		_blend = 0.0 if not _from_pose.is_empty() else 1.0
		state = s
		_update_mount_visibility()
	speed_mps = maxf(0.0, new_speed_mps)


func tick(delta: float) -> void:
	if _skel == null or dims.is_empty():
		return
	if anim_lod == 2:
		return
	if anim_lod == 1:
		_lod_acc += maxf(delta, 0.0)
		if _lod_acc < ANIM_LOD_STEP:
			return
		delta = minf(_lod_acc, 0.3)
		_lod_acc = 0.0
	else:
		delta = clampf(delta, 0.0, 0.1)
		# calm states (sitting / lying) only breathe and look around: re-solve their IK at ~15 Hz
		const CALM_STEP := 1.0 / 15.0
		if _blend >= 1.0 and (state == &"sit_bench" or state == &"sit_ground" or state == &"lie_lawn"):
			_lod_acc += delta
			if _lod_acc < CALM_STEP:
				return
			delta = minf(_lod_acc, 0.2)
			_lod_acc = 0.0
	_t += delta
	var spd := speed_mps
	var s: float = dims.get("s", 1.0)
	match state:
		&"walk", &"phone":
			if state == &"walk" and spd < 0.05:
				spd = 1.3
			_phase += delta * TAU * spd / (1.45 * s)
		&"run":
			if spd < 0.05:
				spd = 3.6
			_phase += delta * TAU * spd / (2.3 * s)
		&"ride_bike":
			if spd < 0.05:
				spd = 4.5
			_crank_a -= delta * spd * 1.55
		&"ride_scooter", &"ride_board":
			if spd < 0.05:
				spd = 3.5
		_:
			pass
	_phase = fposmod(_phase, TAU)
	if _pose_buf.is_empty():
		_pose_buf = new_pose()
		_blend_buf = new_pose()
	var target := pose_for(state, _phase, _t, spd, dims, profile, _crank_a, _pose_buf)
	var pose := target
	if _blend < 1.0 and not _from_pose.is_empty():
		_blend = minf(1.0, _blend + (delta / BLEND_TIME if delta > 0.0 else 0.0))
		pose = blend_poses(_from_pose, target, smoothstep(0.0, 1.0, _blend), _blend_buf)
	_apply_pose(pose)
	_cur_pose = pose
	# Mount wheels / crank.
	if _mount != null and _mount.visible:
		var ride_spd := spd if state.begins_with("ride_") else 0.0
		for w in _wheels:
			var wn: Node3D = w[0]
			if is_instance_valid(wn):
				wn.rotation.x -= delta * ride_spd / maxf(0.01, float(w[1]))
		if _crank != null:
			_crank.rotation.x = _crank_a


func _update_mount_visibility() -> void:
	if _mount == null:
		return
	var k := get_mount_kind()
	_mount.visible = (k == "bike" and state == &"ride_bike") or (k == "scooter" and state == &"ride_scooter") \
		or (k == "skateboard" and state == &"ride_board")


func _apply_pose(pose: Dictionary) -> void:
	var J: PackedVector3Array = dims["joints"]
	var q: Array = pose["q"]
	for i in BONE_COUNT:
		_skel.set_bone_pose_rotation(i, q[i])
	_skel.set_bone_pose_position(B_HIPS, J[0] + (pose["off"] as Vector3))
	var ps := maxf(0.001, float(pose["phone"]))
	_skel.set_bone_pose_scale(B_PHONE, Vector3(ps, ps, ps))


# ---------------------------------------------------------------------------------------------
# Static pose math (also used by StudentAppearance to bake LOD flipbook frames)
# ---------------------------------------------------------------------------------------------

static func new_pose() -> Dictionary:
	var q: Array = []
	q.resize(BONE_COUNT)
	for i in BONE_COUNT:
		q[i] = Quaternion.IDENTITY
	return {"q": q, "off": Vector3.ZERO, "phone": 0.0}


## Resets a pose dictionary in place (keeps its arrays / scratch buffers): no allocation.
static func reset_pose(p: Dictionary) -> Dictionary:
	var q: Array = p["q"]
	for i in BONE_COUNT:
		q[i] = Quaternion.IDENTITY
	p["off"] = Vector3.ZERO
	p["phone"] = 0.0
	return p


## Per-pose scratch array, cached inside the pose dict (so it is per rig and thread-safe).
static func _scratch(p: Dictionary, key: String) -> Array:
	var b: Variant = p.get(key)
	if b == null:
		var a: Array = []
		a.resize(BONE_COUNT)
		p[key] = a
		return a
	return b


static func _copy_pose(p: Dictionary) -> Dictionary:
	return {"q": (p["q"] as Array).duplicate(), "off": p["off"], "phone": p["phone"]}


static func blend_poses(a: Dictionary, b: Dictionary, w: float, into: Dictionary = {}) -> Dictionary:
	var out := reset_pose(into) if not into.is_empty() else new_pose()
	var qa: Array = a["q"]
	var qb: Array = b["q"]
	var qo: Array = out["q"]
	for i in BONE_COUNT:
		qo[i] = (qa[i] as Quaternion).slerp(qb[i] as Quaternion, w)
	out["off"] = (a["off"] as Vector3).lerp(b["off"], w)
	out["phone"] = lerpf(float(a["phone"]), float(b["phone"]), w)
	return out


static func qx(a: float) -> Quaternion:
	return Quaternion(Vector3.RIGHT, a)


static func qy(a: float) -> Quaternion:
	return Quaternion(Vector3.UP, a)


static func qz(a: float) -> Quaternion:
	return Quaternion(Vector3.BACK, a)


## Forward kinematics: global (model-space) bone transforms for a pose.
## Pass `out` (a BONE_COUNT-sized array) to fill it in place instead of allocating.
static func fk(pose: Dictionary, d: Dictionary, out: Array = []) -> Array:
	var J: PackedVector3Array = d["joints"]
	var q: Array = pose["q"]
	var g: Array = out
	if g.size() != BONE_COUNT:
		g = []
		g.resize(BONE_COUNT)
	for i in BONE_COUNT:
		var par: int = BONE_PARENTS[i]
		var lo: Vector3 = J[i] - (J[par] if par >= 0 else Vector3.ZERO)
		if i == B_HIPS:
			lo += pose["off"]
		var t := Transform3D(Basis(q[i] as Quaternion), lo)
		g[i] = t if par < 0 else (g[par] as Transform3D) * t
	return g


## Two-bone planar IK for a limb whose rest direction is -Y. t = target relative to the root joint,
## expressed in the parent bone's frame. Returns [upper_q, lower_q].
## bend_fwd=true -> middle joint bends forward (knee); false -> backward (elbow).
static func solve_two_bone(t: Vector3, l1: float, l2: float, bend_fwd: bool, twist: float = 0.0) -> Array:
	var abd := atan2(t.x, -t.y)
	var dd := sqrt(t.x * t.x + t.y * t.y)
	var f := -t.z
	var alpha := atan2(f, dd)
	var dist := clampf(t.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.002)
	var cb := clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0)
	var cg := clampf((l1 * l1 + l2 * l2 - dist * dist) / (2.0 * l1 * l2), -1.0, 1.0)
	var beta := acos(cb)
	var gamma := acos(cg)
	var upper: Quaternion
	var lower: Quaternion
	if bend_fwd:
		upper = qz(abd) * qx(alpha + beta)
		lower = qx(-(PI - gamma))
	else:
		upper = qz(abd) * qx(alpha - beta)
		lower = qx(PI - gamma)
	if absf(twist) > 0.0001 and t.length() > 0.001:
		upper = Quaternion(t.normalized(), twist) * upper
	return [upper, lower]


## Places the ankle of leg (side -1 = left, +1 = right) at a model-space target. Needs pose hips set.
static func leg_ik(pose: Dictionary, d: Dictionary, side: int, ankle_target: Vector3, twist: float = 0.0) -> void:
	var J: PackedVector3Array = d["joints"]
	var th := B_TH_L if side < 0 else B_TH_R
	var g := fk(pose, d, _scratch(pose, "_gi"))
	var hips: Transform3D = g[B_HIPS]
	var hip_joint := hips * (J[th] - J[B_HIPS])
	var tl := hips.basis.inverse() * (ankle_target - hip_joint)
	var l1: float = J[th].y - J[th + 1].y
	var l2: float = J[th + 1].y - float(d["ankle_y"])
	var r := solve_two_bone(tl, l1, l2, true, twist * float(side))
	var q: Array = pose["q"]
	q[th] = r[0]
	q[th + 1] = r[1]


## Places the wrist of arm (side -1 = left, +1 = right) at a model-space target. Needs hips..chest set.
static func arm_ik(pose: Dictionary, d: Dictionary, side: int, wrist_target: Vector3, elbow_out: float = 0.35) -> void:
	var J: PackedVector3Array = d["joints"]
	var ua := B_UA_L if side < 0 else B_UA_R
	var g := fk(pose, d, _scratch(pose, "_gi"))
	var chest: Transform3D = g[B_CHEST]
	var sh := chest * (J[ua] - J[B_CHEST])
	var tl := chest.basis.inverse() * (wrist_target - sh)
	var l1: float = J[ua].y - J[ua + 1].y
	var l2: float = J[ua + 1].y - float(d["wrist_y"])
	var r := solve_two_bone(tl, l1, l2, false, -elbow_out * float(side))
	var q: Array = pose["q"]
	q[ua] = r[0]
	q[ua + 1] = r[1]


## Mount geometry shared by the pose code and the mesh builder (model space, root at ground).
static func mount_layout(kind: String, d: Dictionary) -> Dictionary:
	var s: float = d.get("s", 1.0)
	var J: PackedVector3Array = d["joints"]
	var ankle_y: float = d["ankle_y"]
	var leg: float = J[B_TH_L].y - ankle_y
	match kind:
		"bike":
			var sb := clampf(s, 0.93, 1.07)
			var bb := Vector3(0.0, 0.29, 0.0)
			var crank_r := 0.17
			var saddle_z := 0.21 * sb
			var ankle_low := bb + Vector3(0.0, -crank_r + 0.06, 0.0)
			var hips_y := ankle_low.y + sqrt(maxf(0.04, pow(0.93 * leg, 2.0) - saddle_z * saddle_z))
			var saddle_top := hips_y - 0.085 * s
			return {
				"kind": kind, "wheel_r": 0.34, "axle_f": Vector3(0, 0.34, -0.56 * sb), "axle_r": Vector3(0, 0.34, 0.50 * sb),
				"bb": bb, "crank_r": crank_r, "pedal_dx": 0.105, "saddle": Vector3(0, saddle_top, saddle_z + 0.02),
				"hips": Vector3(0, hips_y, saddle_z), "head_tube": Vector3(0, saddle_top - 0.04, -0.43 * sb),
				"grip_l": Vector3(-0.27, saddle_top + 0.09, -0.41 * sb), "grip_r": Vector3(0.27, saddle_top + 0.09, -0.41 * sb),
			}
		"scooter":
			var deck := 0.12
			var bar_y := clampf(0.585 * float(d["height"]), 0.92, 1.12)
			return {
				"kind": kind, "wheel_r": 0.1, "axle_f": Vector3(0, 0.1, -0.44), "axle_r": Vector3(0, 0.1, 0.40), "deck": deck,
				"bar_y": bar_y, "stem_base": Vector3(0, 0.15, -0.44), "stem_top": Vector3(0, bar_y, -0.47),
				"grip_l": Vector3(-0.22, bar_y, -0.47), "grip_r": Vector3(0.22, bar_y, -0.47),
				"foot_l": Vector3(-0.04, deck + ankle_y, -0.10), "foot_r": Vector3(0.06, deck + ankle_y, 0.17),
				"hips": Vector3(0, J[B_HIPS].y + deck - 0.035 * s, 0.05),
			}
		"skateboard":
			var deck_b := 0.105
			return {
				"kind": kind, "wheel_r": 0.028, "deck": deck_b, "truck_z": 0.27,
				"foot_l": Vector3(0.025, deck_b + ankle_y - 0.01, -0.23), "foot_r": Vector3(0.025, deck_b + ankle_y - 0.01, 0.21),
				"hips": Vector3(0, J[B_HIPS].y + deck_b - 0.085 * s, 0.0),
			}
	return {"kind": "none"}


static func _idle_style(prof: Dictionary) -> int:
	var sd := int(prof.get("seed", 0))
	var style := absi(sd * 7 + 3) % 5  # 0 relaxed, 1 pockets, 2 crossed, 3 straps, 4 hand-on-hip
	if style == 1 and String(prof.get("top", "")) != "hoodie":
		style = 0
	if style == 3 and not bool(prof.get("backpack", false)):
		style = 2
	return style


## Builds a full target pose for a state. ph = cycle phase (rad), t = time (s), crank = bike crank angle.
static func pose_for(st: StringName, ph: float, t: float, spd: float, d: Dictionary, prof: Dictionary, crank: float = 0.0, into: Dictionary = {}) -> Dictionary:
	var p := reset_pose(into) if not into.is_empty() else new_pose()
	var q: Array = p["q"]
	var s: float = d.get("s", 1.0)
	var J: PackedVector3Array = d["joints"]
	var seed_f := float(int(prof.get("seed", 0)) % 997) * 0.37
	var has_phone := String(prof.get("accessory", "")) == "phone"
	match st:
		&"walk":
			_walk(p, d, ph, 1.0, minf(spd / 1.4, 1.4))
			if has_phone:
				p["phone"] = 1.0
		&"run":
			_run(p, d, ph, clampf(spd / 3.6, 0.7, 1.4))
		&"phone":
			if spd > 0.2:
				_walk(p, d, ph, 0.8, 0.8)
			else:
				_idle_legs(p, d, t, seed_f)
			q[B_CHEST] = qx(-0.06)
			q[B_HEAD] = qx(-0.5) * qy(0.05 * sin(t * 0.7 + seed_f))
			var g := fk(p, d, _scratch(p, "_gp"))
			var head: Transform3D = g[B_HEAD]
			var face := head * Vector3(0.0, 0.10 * s, 0.0)
			var tgt := Vector3(0.05 * s, face.y - 0.30 * s, face.z - 0.26 * s)
			arm_ik(p, d, 1, tgt, 0.25)
			arm_ik(p, d, -1, tgt + Vector3(-0.07 * s, -0.035 * s, 0.03 * s), 0.25)
			p["phone"] = 1.0
		&"cower":
			var tremble := 0.006 * sin(t * 37.0 + seed_f)
			p["off"] = Vector3(tremble, -0.44 * s, 0.06 * s)
			q[B_HIPS] = qx(0.15)
			q[B_SPINE] = qx(-0.55)
			q[B_CHEST] = qx(-0.35)
			q[B_HEAD] = qx(-0.45)
			var ay: float = d["ankle_y"]
			# crouched on the balls of the feet: heels lifted so the (shin-skinned) toes stay on the ground
			leg_ik(p, d, -1, Vector3(-0.16 * s, ay + 0.1 * s, -0.06 * s), 0.25)
			leg_ik(p, d, 1, Vector3(0.16 * s, ay + 0.1 * s, 0.0), 0.25)
			var gc := fk(p, d, _scratch(p, "_gp"))
			var hc: Transform3D = gc[B_HEAD]
			arm_ik(p, d, -1, hc * Vector3(-0.07 * s, 0.17 * s, -0.10 * s), 0.6)
			arm_ik(p, d, 1, hc * Vector3(0.07 * s, 0.17 * s, -0.10 * s), 0.6)
		&"cheer":
			var j := absf(sin(t * 4.6 + seed_f))
			p["off"] = Vector3(0, 0.11 * j * s - 0.05 * s, 0)
			var bend := 1.0 - j
			q[B_TH_L] = qx(0.35 * bend) * qz(-0.05)
			q[B_TH_R] = qx(0.35 * bend) * qz(0.05)
			q[B_SH_L] = qx(-0.75 * bend)
			q[B_SH_R] = qx(-0.75 * bend)
			q[B_CHEST] = qx(0.06)
			q[B_HEAD] = qx(0.28)
			var pump := 0.18 * sin(t * 9.2 + seed_f)
			q[B_UA_L] = qz(-2.75 + pump) * qx(0.2)
			q[B_UA_R] = qz(2.75 + pump) * qx(0.2)
			q[B_FA_L] = qx(0.35 + 0.3 * j)
			q[B_FA_R] = qx(0.35 + 0.3 * j)
		&"wave":
			_idle_legs(p, d, t, seed_f)
			q[B_HEAD] = qy(-0.12) * qx(0.06)
			q[B_UA_L] = qz(-0.1) * qx(0.02)
			q[B_FA_L] = qx(0.18)
			q[B_UA_R] = qz(2.25) * qx(0.25)
			q[B_FA_R] = qz(0.55 + 0.42 * sin(t * 9.0)) * qx(0.25)
		&"ride_bike":
			var L := mount_layout("bike", d)
			p["off"] = (L["hips"] as Vector3) - J[B_HIPS]
			q[B_SPINE] = qx(-0.42)
			q[B_CHEST] = qx(-0.2)
			q[B_HEAD] = qx(0.5)
			var bb: Vector3 = L["bb"]
			var cr: float = L["crank_r"]
			var dx: float = L["pedal_dx"]
			var up := Vector3(0.0, 0.06, 0.02)
			var pl := bb + Vector3(-dx, cr * sin(crank), -cr * cos(crank)) + up
			var pr := bb + Vector3(dx, -cr * sin(crank), cr * cos(crank)) + up
			leg_ik(p, d, -1, pl, 0.04)
			leg_ik(p, d, 1, pr, 0.04)
			arm_ik(p, d, -1, L["grip_l"], 0.35)
			arm_ik(p, d, 1, L["grip_r"], 0.35)
		&"ride_scooter":
			var Ls := mount_layout("scooter", d)
			var sway := 0.01 * sin(t * 1.7 + seed_f)
			p["off"] = (Ls["hips"] as Vector3) - J[B_HIPS] + Vector3(sway, 0, 0)
			q[B_HIPS] = qy(0.12)
			q[B_SPINE] = qx(-0.08) * qy(-0.08)
			q[B_CHEST] = qx(-0.08) * qy(-0.04)
			q[B_HEAD] = qx(0.12)
			leg_ik(p, d, -1, Ls["foot_l"], 0.1)
			leg_ik(p, d, 1, Ls["foot_r"], 0.15)
			arm_ik(p, d, -1, Ls["grip_l"], 0.4)
			arm_ik(p, d, 1, Ls["grip_r"], 0.4)
		&"ride_board":
			var Lb := mount_layout("skateboard", d)
			var sw := sin(t * 1.3 + seed_f)
			p["off"] = (Lb["hips"] as Vector3) - J[B_HIPS] + Vector3(0.015 * sw, 0, 0)
			q[B_HIPS] = qy(-1.35)
			q[B_SPINE] = qy(0.25) * qx(-0.12)
			q[B_CHEST] = qy(0.35) * qx(-0.06)
			q[B_HEAD] = qy(0.55 + 0.05 * sw)
			leg_ik(p, d, -1, Lb["foot_l"], 0.35)
			leg_ik(p, d, 1, Lb["foot_r"], 0.35)
			q[B_UA_L] = qz(-0.55 - 0.08 * sw) * qx(0.25)
			q[B_UA_R] = qz(0.6 + 0.08 * sw) * qx(-0.15)
			q[B_FA_L] = qx(0.45)
			q[B_FA_R] = qx(0.35)
		&"sit_bench":
			_sit_bench(p, d, t, seed_f, has_phone)
		&"sit_ground":
			_sit_ground(p, d, t, seed_f)
		&"chat":
			_chat(p, d, t, seed_f, prof)
		&"lie_lawn":
			_lie_lawn(p, d, t, seed_f, prof)
		_:  # idle
			_idle_legs(p, d, t, seed_f)
			_idle_arms(p, d, t, seed_f, _idle_style(prof))
			if has_phone and _idle_style(prof) == 0:
				p["phone"] = 1.0
	return p


static func _idle_legs(p: Dictionary, d: Dictionary, t: float, seed_f: float) -> void:
	var q: Array = p["q"]
	var s: float = d.get("s", 1.0)
	var shift := sin(t * 0.35 + seed_f)
	var w := 0.5 + 0.5 * shift
	p["off"] = Vector3(0.018 * s * shift, -0.008 * s, 0)
	q[B_HIPS] = qz(0.035 * shift) * qy(0.05 * sin(seed_f))
	# weight-bearing leg straight, the other relaxed (knee bent, foot turned out)
	q[B_TH_L] = qz(-0.035 * shift - 0.02) * qx(0.06 * w)
	q[B_SH_L] = qx(-0.16 * w)
	q[B_TH_R] = qz(-0.035 * shift + 0.02) * qx(0.06 * (1.0 - w))
	q[B_SH_R] = qx(-0.16 * (1.0 - w))
	var breathe := sin(t * 1.6 + seed_f)
	q[B_SPINE] = qz(-0.025 * shift)
	q[B_CHEST] = qx(0.015 * breathe)
	q[B_HEAD] = qy(0.32 * sin(t * 0.27 + seed_f * 1.7)) * qx(-0.04 + 0.03 * sin(t * 0.2 + seed_f))


static func _idle_arms(p: Dictionary, d: Dictionary, t: float, seed_f: float, style: int) -> void:
	var q: Array = p["q"]
	var s: float = d.get("s", 1.0)
	var breathe := sin(t * 1.6 + seed_f)
	match style:
		1:  # hands in hoodie pocket
			arm_ik(p, d, -1, Vector3(-0.07 * s, 1.08 * s, -0.17 * s), 0.55)
			arm_ik(p, d, 1, Vector3(0.07 * s, 1.08 * s, -0.17 * s), 0.55)
		2:  # hands in front jeans pockets
			arm_ik(p, d, -1, Vector3(-0.135 * s, 0.97 * s, -0.085 * s), 0.5)
			arm_ik(p, d, 1, Vector3(0.135 * s, 0.97 * s, -0.085 * s), 0.5)
		3:  # thumbs on backpack straps
			arm_ik(p, d, -1, Vector3(-0.11 * s, 1.30 * s, -0.17 * s), 0.6)
			arm_ik(p, d, 1, Vector3(0.11 * s, 1.30 * s, -0.17 * s), 0.6)
		4:  # one hand on hip
			arm_ik(p, d, 1, Vector3(0.19 * s, 1.0 * s, -0.02 * s), 1.1)
			q[B_UA_L] = qz(-0.09) * qx(0.04 * breathe)
			q[B_FA_L] = qx(0.2)
		_:
			q[B_UA_L] = qz(-0.09 - 0.01 * breathe) * qx(0.04)
			q[B_UA_R] = qz(0.09 + 0.01 * breathe) * qx(0.06)
			q[B_FA_L] = qx(0.22)
			q[B_FA_R] = qx(0.28)


static func _walk(p: Dictionary, d: Dictionary, ph: float, arm_amt: float, amp: float) -> void:
	var q: Array = p["q"]
	var s: float = d.get("s", 1.0)
	var J: PackedVector3Array = d["joints"]
	amp = clampf(amp, 0.4, 1.4)
	var sn := sin(ph)
	var cs := cos(ph)
	var a_th := 0.40 * amp
	q[B_TH_L] = qx(a_th * sn) * qz(-0.02)
	q[B_TH_R] = qx(-a_th * sn) * qz(0.02)
	q[B_SH_L] = qx(-(0.07 + 0.95 * amp * pow(maxf(0.0, cs), 1.4)))
	q[B_SH_R] = qx(-(0.07 + 0.95 * amp * pow(maxf(0.0, -cs), 1.4)))
	var leg: float = J[B_TH_L].y - float(d["ankle_y"])
	var drop := leg * (1.0 - cos(a_th * absf(sn))) * 0.9
	p["off"] = Vector3(0.012 * s * sn, -drop + 0.012 * s * (absf(cs) - 0.5), 0)
	q[B_HIPS] = qy(-0.09 * amp * sn) * qz(0.03 * amp * sn)
	q[B_SPINE] = qy(0.04 * amp * sn) * qx(-0.02)
	q[B_CHEST] = qy(0.08 * amp * sn) * qx(0.02)
	q[B_HEAD] = qy(-0.03 * sn)
	var aa := 0.36 * amp * arm_amt
	q[B_UA_L] = qz(-0.08) * qx(-aa * sn)
	q[B_UA_R] = qz(0.08) * qx(aa * sn)
	q[B_FA_L] = qx(0.25 + 0.25 * amp * maxf(0.0, -sn))
	q[B_FA_R] = qx(0.25 + 0.25 * amp * maxf(0.0, sn))


static func _run(p: Dictionary, d: Dictionary, ph: float, amp: float) -> void:
	var q: Array = p["q"]
	var s: float = d.get("s", 1.0)
	var sn := sin(ph)
	var cs := cos(ph)
	var a_th := 0.62 * amp
	q[B_TH_L] = qx(0.18 + a_th * sn) * qz(-0.03)
	q[B_TH_R] = qx(0.18 - a_th * sn) * qz(0.03)
	q[B_SH_L] = qx(-(0.35 + 1.25 * amp * pow(maxf(0.0, cs), 1.2)))
	q[B_SH_R] = qx(-(0.35 + 1.25 * amp * pow(maxf(0.0, -cs), 1.2)))
	p["off"] = Vector3(0, s * (-0.07 + 0.05 * absf(cs)), 0)
	q[B_HIPS] = qy(-0.12 * sn)
	q[B_SPINE] = qx(-0.2) * qy(0.05 * sn)
	q[B_CHEST] = qx(-0.08) * qy(0.12 * sn)
	q[B_HEAD] = qx(0.22) * qy(-0.05 * sn)
	var aa := 0.75 * amp
	q[B_UA_L] = qz(-0.12) * qx(-aa * sn + 0.1)
	q[B_UA_R] = qz(0.12) * qx(aa * sn + 0.1)
	q[B_FA_L] = qx(1.45)
	q[B_FA_R] = qx(1.45)



# ---------------------------------------------------------------------------------------------
# Sitting / social / lying states
# ---------------------------------------------------------------------------------------------

## Style index 0..n-1 derived from the profile seed (stable per student).
static func _pick_style(seed_f: float, salt: int, n: int) -> int:
	return absi(int(floor(seed_f * 13.0)) * 31 + salt * 17) % n


static func _sit_bench(p: Dictionary, d: Dictionary, t: float, seed_f: float, has_phone: bool) -> void:
	var q: Array = p["q"]
	var s: float = d.get("s", 1.0)
	var J: PackedVector3Array = d["joints"]
	var ay: float = d["ankle_y"]
	var hx: float = float(d["hx"]) * s
	var l1: float = J[B_TH_L].y - J[B_SH_L].y
	var breathe := sin(t * 1.6 + seed_f)
	var look := sin(t * 0.23 + seed_f * 1.3)
	p["off"] = Vector3(0, SIT_BENCH_SEAT_Y + SIT_HIP_ABOVE_SEAT * s, 0) - J[B_HIPS]
	var style := _pick_style(seed_f, 1, 4)
	if style == 3 and not has_phone:
		style = 0
	match style:
		1:  # leaning back, legs stretched out, crossed at the ankles
			q[B_HIPS] = qx(0.2)
			q[B_SPINE] = qx(0.04)
			q[B_CHEST] = qx(-0.02 + 0.012 * breathe)
			q[B_HEAD] = qy(0.35 * look) * qx(-0.18)
			leg_ik(p, d, -1, Vector3(0.035 * s, ay + 0.005, -l1 * 1.5), 0.0)
			leg_ik(p, d, 1, Vector3(-0.04 * s, ay + 0.075 * s, -l1 * 1.46), 0.0)
			arm_ik(p, d, -1, Vector3(-0.21 * s, 0.53 * s + SIT_BENCH_SEAT_Y - 0.45, 0.02 * s), 0.25)
			arm_ik(p, d, 1, Vector3(0.21 * s, 0.53 * s + SIT_BENCH_SEAT_Y - 0.45, 0.02 * s), 0.25)
		2:  # leaning forward, forearms on knees
			q[B_HIPS] = qx(-0.08)
			q[B_SPINE] = qx(-0.28)
			q[B_CHEST] = qx(-0.16 + 0.012 * breathe)
			q[B_HEAD] = qy(0.3 * look) * qx(0.32)
			leg_ik(p, d, -1, Vector3(-(hx + 0.06 * s), ay, -l1 * 0.92), 0.15)
			leg_ik(p, d, 1, Vector3(hx + 0.06 * s, ay, -l1 * 0.92), 0.15)
			var g := fk(p, d, _scratch(p, "_gp"))
			var kl: Vector3 = (g[B_SH_L] as Transform3D).origin
			var kr: Vector3 = (g[B_SH_R] as Transform3D).origin
			var mid := (kl + kr) * 0.5 + Vector3(0, 0.05 * s, -0.1 * s)
			arm_ik(p, d, -1, mid + Vector3(-0.05 * s, 0, 0), 0.6)
			arm_ik(p, d, 1, mid + Vector3(0.05 * s, 0.015 * s, 0), 0.6)
		3:  # upright, looking at phone
			q[B_HIPS] = qx(0.04)
			q[B_SPINE] = qx(-0.06)
			q[B_CHEST] = qx(-0.06 + 0.01 * breathe)
			q[B_HEAD] = qx(-0.5) * qy(0.05 * look)
			leg_ik(p, d, -1, Vector3(-(hx + 0.03 * s), ay, -l1 * 1.02), 0.1)
			leg_ik(p, d, 1, Vector3(hx + 0.05 * s, ay, -l1 * 1.12), 0.1)
			var gp := fk(p, d, _scratch(p, "_gp"))
			var head: Transform3D = gp[B_HEAD]
			var face := head * Vector3(0.0, 0.10 * s, 0.0)
			var tgt := Vector3(0.05 * s, face.y - 0.30 * s, face.z - 0.24 * s)
			arm_ik(p, d, 1, tgt, 0.3)
			arm_ik(p, d, -1, tgt + Vector3(-0.07 * s, -0.035 * s, 0.03 * s), 0.3)
			p["phone"] = 1.0
		_:  # upright, feet flat, hands resting on thighs
			q[B_HIPS] = qx(0.07)
			q[B_SPINE] = qx(-0.02) * qz(0.015 * breathe)
			q[B_CHEST] = qx(0.012 * breathe)
			q[B_HEAD] = qy(0.4 * look) * qx(-0.06 + 0.03 * sin(t * 0.2 + seed_f))
			leg_ik(p, d, -1, Vector3(-(hx + 0.04 * s), ay, -l1 * 1.05), 0.12)
			leg_ik(p, d, 1, Vector3(hx + 0.04 * s, ay, -l1 * 1.0), 0.12)
			var hy: float = float(p["off"].y) + J[B_HIPS].y
			arm_ik(p, d, -1, Vector3(-0.13 * s, hy + 0.06 * s, -0.25 * s), 0.35)
			arm_ik(p, d, 1, Vector3(0.13 * s, hy + 0.06 * s, -0.27 * s), 0.35)


static func _sit_ground(p: Dictionary, d: Dictionary, t: float, seed_f: float) -> void:
	var q: Array = p["q"]
	var s: float = d.get("s", 1.0)
	var J: PackedVector3Array = d["joints"]
	var ay: float = d["ankle_y"]
	var breathe := sin(t * 1.6 + seed_f)
	var look := sin(t * 0.21 + seed_f * 1.7)
	p["off"] = Vector3(0, SIT_GROUND_HIP_Y * s, 0) - J[B_HIPS]
	var style := _pick_style(seed_f, 2, 2)
	if style == 1:
		# cross-legged, hands on knees
		q[B_HIPS] = qx(-0.04)
		q[B_SPINE] = qx(-0.1)
		q[B_CHEST] = qx(-0.05 + 0.012 * breathe)
		q[B_HEAD] = qy(0.4 * look) * qx(0.05)
		leg_ik_knee(p, d, -1, Vector3(0.1 * s, ay * 0.8 + 0.03 * s, -0.3 * s), Vector3(-1.0, 0.3, -0.35))
		leg_ik_knee(p, d, 1, Vector3(-0.1 * s, ay * 0.8 + 0.08 * s, -0.26 * s), Vector3(1.0, 0.3, -0.35))
		# shoes are skinned to the shin: roll each shin so the toes point up/forward, not into the lawn
		_toe_toward(p, d, -1, Vector3(-0.3, 1.0, -0.5))
		_toe_toward(p, d, 1, Vector3(0.3, 1.0, -0.5))
		var g := fk(p, d, _scratch(p, "_gp"))
		var kl: Vector3 = (g[B_SH_L] as Transform3D).origin
		var kr: Vector3 = (g[B_SH_R] as Transform3D).origin
		arm_ik(p, d, -1, kl + Vector3(0.03 * s, 0.08 * s, 0.0), 0.5)
		arm_ik(p, d, 1, kr + Vector3(-0.03 * s, 0.08 * s, 0.0), 0.5)
	else:
		# leaning back on both hands, knees up
		q[B_HIPS] = qx(0.42)
		q[B_SPINE] = qx(0.04)
		q[B_CHEST] = qx(0.012 * breathe)
		q[B_HEAD] = qy(0.35 * look) * qx(-0.32)
		var kx := 0.14 * s
		leg_ik(p, d, -1, Vector3(-kx, ay, -0.52 * s), 0.12)
		leg_ik(p, d, 1, Vector3(kx + 0.03 * s, ay, -0.6 * s), 0.12)
		arm_ik(p, d, -1, Vector3(-0.22 * s, 0.1 * s, 0.3 * s), 0.15)
		arm_ik(p, d, 1, Vector3(0.22 * s, 0.1 * s, 0.3 * s), 0.15)


static func _chat(p: Dictionary, d: Dictionary, t: float, seed_f: float, prof: Dictionary) -> void:
	var q: Array = p["q"]
	var s: float = d.get("s", 1.0)
	_idle_legs(p, d, t * 0.8, seed_f)
	var breathe := sin(t * 1.6 + seed_f)
	# occasional laugh: ~1.4 s every 8 s (offset per student)
	var lp := fposmod(t + seed_f * 5.0, 8.0)
	var laugh := sin(lp / 1.4 * PI) if lp < 1.4 else 0.0
	var talk := 0.5 + 0.5 * sin(t * 0.8 + seed_f * 2.0)
	var shake := sin(t * 15.0) * laugh
	q[B_SPINE] = (q[B_SPINE] as Quaternion) * qx(0.04 * laugh)
	q[B_CHEST] = qx(0.015 * breathe + 0.08 * laugh + 0.025 * shake)
	q[B_HEAD] = qy(0.5 * sin(t * 0.31 + seed_f) + 0.15 * sin(t * 0.83 + seed_f * 3.0)) \
		* qx(0.03 + 0.05 * sin(t * 2.1 + seed_f) * talk + 0.28 * laugh)
	var st := _idle_style(prof)
	_idle_arms(p, d, t, seed_f, st)
	var side := -1 if st == 4 else 1
	var sx := float(side)
	var rest := Vector3(0.2 * s * sx, 0.9 * s, -0.04 * s)
	var gest := Vector3((0.15 + 0.05 * sin(t * 2.1 + seed_f)) * s * sx, (1.1 + 0.06 * sin(t * 3.3 + seed_f)) * s,
		(-0.27 - 0.03 * sin(t * 1.7 + seed_f)) * s)
	var w := smoothstep(0.35, 0.85, talk) * (1.0 - laugh * 0.6)
	arm_ik(p, d, side, rest.lerp(gest, w), 0.45)


static func _lie_lawn(p: Dictionary, d: Dictionary, t: float, seed_f: float, prof: Dictionary = {}) -> void:
	var q: Array = p["q"]
	var s: float = d.get("s", 1.0)
	var J: PackedVector3Array = d["joints"]
	var breathe := sin(t * 1.2 + seed_f)
	# on the back: torso points toward +Z (head at +Z), face up, feet toward -Z.
	# A backpack stays on and props the upper back up like a pillow (torso inclined, hips on the lawn).
	var pack := bool(prof.get("backpack", false))
	var thick := maxf(0.0, float(prof.get("girth", 1.0)) - 1.0) * 0.14  # heavier builds have a deeper back
	p["off"] = Vector3(0, (LIE_HIP_Y + (0.06 if pack else 0.0)) * s + thick, 0) - J[B_HIPS]
	q[B_HIPS] = qx(PI * 0.5 - (0.56 if pack else 0.03))
	q[B_SPINE] = qx(-0.02)
	q[B_CHEST] = qx(0.015 * breathe)
	q[B_HEAD] = qx(-0.22 + (0.3 if pack else 0.0)) * qy(0.25 * sin(t * 0.15 + seed_f))
	var ay: float = d["ankle_y"] + 0.03 * s
	var hx: float = float(d["hx"]) * s
	var knee_up := _pick_style(seed_f, 3, 2) == 1
	leg_ik(p, d, -1, Vector3(-(hx + 0.03 * s), ay, -0.84 * s), 0.1)
	if knee_up:
		leg_ik(p, d, 1, Vector3(hx + 0.05 * s, ay, -0.5 * s), 0.1)
	else:
		leg_ik(p, d, 1, Vector3(hx + 0.07 * s, ay, -0.83 * s), 0.1)
	var style := _pick_style(seed_f, 4, 3)
	var g := fk(p, d, _scratch(p, "_gp"))
	var head: Transform3D = g[B_HEAD]
	match style:
		1:  # arms resting by the sides
			q[B_UA_L] = qz(-0.25)
			q[B_UA_R] = qz(0.25)
			q[B_FA_L] = qx(0.15)
			q[B_FA_R] = qx(0.25)
		2:  # holding the phone up over the face
			var tgt := head * Vector3(0.0, 0.14 * s, -0.36 * s)
			arm_ik(p, d, 1, tgt + Vector3(0.03 * s, 0, 0), 0.4)
			arm_ik(p, d, -1, tgt + Vector3(-0.05 * s, 0, 0), 0.4)
			p["phone"] = 1.0
		_:  # hands behind the head
			arm_ik(p, d, -1, head * Vector3(-0.06 * s, 0.13 * s, 0.11 * s), 1.4)
			arm_ik(p, d, 1, head * Vector3(0.06 * s, 0.13 * s, 0.11 * s), 1.4)



## Rolls a shin about its own long axis so the shoe toe (shin-local -Z) points as close as possible
## to the model-space direction `want`. Shoes have no bone of their own; this keeps them out of the
## ground in folded-leg poses.
static func _toe_toward(p: Dictionary, d: Dictionary, side: int, want: Vector3) -> void:
	var sh := B_SH_L if side < 0 else B_SH_R
	var g := fk(p, d, _scratch(p, "_gp"))
	var b: Basis = (g[sh] as Transform3D).basis
	var l := b.inverse() * want.normalized()
	if Vector2(l.x, l.z).length() < 0.05:
		return
	var q: Array = p["q"]
	q[sh] = (q[sh] as Quaternion) * qy(atan2(-l.x, -l.z))


## leg_ik variant that swings the knee (around the hip->ankle axis) toward the model-space direction
## `knee_dir`. Used for folded legs (cross-legged) where the default forward-bend knee is ambiguous.
static func leg_ik_knee(p: Dictionary, d: Dictionary, side: int, ankle_target: Vector3, knee_dir: Vector3) -> void:
	leg_ik(p, d, side, ankle_target, 0.0)
	var th := B_TH_L if side < 0 else B_TH_R
	var g := fk(p, d, _scratch(p, "_gp"))
	var hip_joint: Vector3 = (g[th] as Transform3D).origin
	var knee: Vector3 = (g[th + 1] as Transform3D).origin
	var axis := ankle_target - hip_joint
	if axis.length() < 0.01:
		return
	axis = axis.normalized()
	var a := knee - hip_joint
	a -= axis * a.dot(axis)
	var b := knee_dir - axis * knee_dir.dot(axis)
	if a.length() < 0.001 or b.length() < 0.001:
		return
	leg_ik(p, d, side, ankle_target, a.signed_angle_to(b, axis) * float(side))
