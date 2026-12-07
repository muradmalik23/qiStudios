extends RefCounted
## Procedural pose layer for the UAL / Rigify "DEF-" skeleton used by every operator body.
##
## Works purely on bone-local poses + its own quaternion FK (skeleton space, model faces +Z, unscaled),
## so it never depends on Skeleton3D's deferred global-pose cache. Allocation-free per frame: all
## state lives in preallocated typed arrays; Quaternion/Vector3 locals stay inside the Variant.
## Typical frame: read() -> hips/spine edits -> fk_*() -> two-bone IK -> write().

const CHAIN_ARM_L := 0
const CHAIN_ARM_R := 1
const CHAIN_LEG_L := 2
const CHAIN_LEG_R := 3

var sk: Skeleton3D
var bone_count := 0
var parent := PackedInt32Array()
var lrot: Array[Quaternion] = []
var lpos: Array[Vector3] = []
var grot: Array[Quaternion] = []
var gpos: Array[Vector3] = []
var dirty := PackedByteArray()      # bit 1 = rotation, bit 2 = position
var bend_sign := PackedFloat32Array([1.0, 1.0, 1.0, 1.0])

var root := -1
var hips := -1
var sp1 := -1
var sp2 := -1
var sp3 := -1
var neck := -1
var head := -1
var sh_l := -1
var ua_l := -1
var fa_l := -1
var ha_l := -1
var sh_r := -1
var ua_r := -1
var fa_r := -1
var ha_r := -1
var th_l := -1
var shin_l := -1
var ft_l := -1
var toe_l := -1
var th_r := -1
var shin_r := -1
var ft_r := -1
var toe_r := -1

var core := PackedInt32Array()      # parent-first list of every bone this layer touches
var spine_up := PackedInt32Array()  # sp1..head
var arms := PackedInt32Array()      # shoulders..hands
var legs := PackedInt32Array()      # thighs..toes
var fingers_l := PackedInt32Array()
var fingers_r := PackedInt32Array()
var ok := false


func setup(skeleton: Skeleton3D) -> bool:
	sk = skeleton
	bone_count = sk.get_bone_count()
	parent.resize(bone_count)
	lrot.resize(bone_count)
	lpos.resize(bone_count)
	grot.resize(bone_count)
	gpos.resize(bone_count)
	dirty.resize(bone_count)
	for i in bone_count:
		parent[i] = sk.get_bone_parent(i)
		var r := sk.get_bone_rest(i)
		lrot[i] = r.basis.get_rotation_quaternion()
		lpos[i] = r.origin
		grot[i] = Quaternion.IDENTITY
		gpos[i] = Vector3.ZERO
	root = sk.find_bone("root")
	hips = sk.find_bone("DEF-hips")
	sp1 = sk.find_bone("DEF-spine.001")
	sp2 = sk.find_bone("DEF-spine.002")
	sp3 = sk.find_bone("DEF-spine.003")
	neck = sk.find_bone("DEF-neck")
	head = sk.find_bone("DEF-head")
	sh_l = sk.find_bone("DEF-shoulder.L")
	ua_l = sk.find_bone("DEF-upper_arm.L")
	fa_l = sk.find_bone("DEF-forearm.L")
	ha_l = sk.find_bone("DEF-hand.L")
	sh_r = sk.find_bone("DEF-shoulder.R")
	ua_r = sk.find_bone("DEF-upper_arm.R")
	fa_r = sk.find_bone("DEF-forearm.R")
	ha_r = sk.find_bone("DEF-hand.R")
	th_l = sk.find_bone("DEF-thigh.L")
	shin_l = sk.find_bone("DEF-shin.L")
	ft_l = sk.find_bone("DEF-foot.L")
	toe_l = sk.find_bone("DEF-toe.L")
	th_r = sk.find_bone("DEF-thigh.R")
	shin_r = sk.find_bone("DEF-shin.R")
	ft_r = sk.find_bone("DEF-foot.R")
	toe_r = sk.find_bone("DEF-toe.R")
	var all := [root, hips, sp1, sp2, sp3, neck, head, sh_l, ua_l, fa_l, ha_l, sh_r, ua_r, fa_r, ha_r,
		th_l, shin_l, ft_l, toe_l, th_r, shin_r, ft_r, toe_r]
	for b: int in all:
		if b < 0:
			ok = false
			return false
	core = PackedInt32Array(all)
	spine_up = PackedInt32Array([sp1, sp2, sp3, neck, head])
	arms = PackedInt32Array([sh_l, ua_l, fa_l, ha_l, sh_r, ua_r, fa_r, ha_r])
	legs = PackedInt32Array([th_l, shin_l, ft_l, toe_l, th_r, shin_r, ft_r, toe_r])
	fingers_l = PackedInt32Array()
	fingers_r = PackedInt32Array()
	for i in bone_count:
		var p := parent[i]
		if p < 0:
			continue
		var pp := parent[p]
		var ppp := parent[pp] if pp >= 0 else -1
		if p == ha_l or pp == ha_l or ppp == ha_l:
			fingers_l.append(i)
		elif p == ha_r or pp == ha_r or ppp == ha_r:
			fingers_r.append(i)
	ok = true
	return true


## Pull the current (animated) local pose of every core bone and run FK.
func read() -> void:
	for i in core:
		lrot[i] = sk.get_bone_pose_rotation(i)
		lpos[i] = sk.get_bone_pose_position(i)
		dirty[i] = 0
	fk_list(core)


## Write every bone touched since read().
func write() -> void:
	for i in core:
		var d := dirty[i]
		if d == 0:
			continue
		if d & 1:
			sk.set_bone_pose_rotation(i, lrot[i])
		if d & 2:
			sk.set_bone_pose_position(i, lpos[i])


func fk_bone(i: int) -> void:
	var p := parent[i]
	if p < 0:
		grot[i] = lrot[i]
		gpos[i] = lpos[i]
	else:
		var pr := grot[p]
		grot[i] = pr * lrot[i]
		gpos[i] = gpos[p] + pr * lpos[i]


func fk_list(list: PackedInt32Array) -> void:
	for i in list:
		var p := parent[i]
		if p < 0:
			grot[i] = lrot[i]
			gpos[i] = lpos[i]
		else:
			var pr := grot[p]
			grot[i] = pr * lrot[i]
			gpos[i] = gpos[p] + pr * lpos[i]


## Rotate bone i about its own origin by a skeleton-space rotation d (children are NOT refreshed).
func rotate_global(i: int, d: Quaternion) -> void:
	var g := (d * grot[i]).normalized()
	grot[i] = g
	var p := parent[i]
	lrot[i] = (grot[p].inverse() * g).normalized() if p >= 0 else g
	dirty[i] |= 1


## Set bone i's skeleton-space rotation (parent global must be current).
func set_global_rot(i: int, g: Quaternion) -> void:
	grot[i] = g
	var p := parent[i]
	lrot[i] = (grot[p].inverse() * g).normalized() if p >= 0 else g
	dirty[i] |= 1


## Set bone i's skeleton-space position (parent global must be current).
func set_global_pos(i: int, pos: Vector3) -> void:
	gpos[i] = pos
	var p := parent[i]
	lpos[i] = grot[p].inverse() * (pos - gpos[p]) if p >= 0 else pos
	dirty[i] |= 2


## Distribute a skeleton-space rotation about `axis` over a chain (each bone rotated about its own
## origin, child FK refreshed as we go). `weights` must sum to ~1.
func rotate_chain(list: PackedInt32Array, weights: PackedFloat32Array, axis: Vector3, angle: float) -> void:
	if absf(angle) < 1e-5:
		return
	for k in list.size():
		var i := list[k]
		fk_bone(i)
		var w := weights[k]
		if w != 0.0:
			rotate_global(i, Quaternion(axis, angle * w))


## Forward-pointing axis of a bone (Rigify bones run along +Y; "front" of the torso is +Z).
func bone_axis(i: int, local_axis: Vector3) -> Vector3:
	return grot[i] * local_axis


## Analytic two-bone IK. a = upper bone, b = middle, c = end. Parent of `a` must have a current
## global. Target is skeleton space. `w` blends against the current pose. Twist is split 50/50
## between the middle bone and the end bone so wrists/ankles do not candy-wrap.
func solve_two_bone(a: int, b: int, c: int, chain: int, target_pos: Vector3, target_rot: Quaternion,
		pole: Vector3, w: float, keep_end_rot: bool = false) -> void:
	if w <= 0.001:
		return
	var pa := parent[a]
	var pr := grot[pa]
	var s := gpos[pa] + pr * lpos[a]
	# Calibrate the hinge sign from the animated pose when the joint is clearly bent.
	fk_bone(a)
	fk_bone(b)
	fk_bone(c)
	var yu0 := grot[a] * Vector3.UP
	var yf0 := grot[b] * Vector3.UP
	var c0 := yu0.cross(yf0)
	if c0.length_squared() > 0.04:
		bend_sign[chain] = 1.0 if c0.dot(grot[b] * Vector3.RIGHT) >= 0.0 else -1.0
	var end_rot := grot[c] if keep_end_rot else target_rot
	var l1 := lpos[b].length()
	var l2 := lpos[c].length()
	var to := target_pos - s
	var dist := to.length()
	var dir := to / dist if dist > 1e-5 else Vector3.DOWN
	var d := clampf(dist, absf(l1 - l2) + 0.002, (l1 + l2) * 0.9995)
	var ca := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var sa := sqrt(maxf(0.0, 1.0 - ca * ca))
	var p := pole - dir * dir.dot(pole)
	if p.length_squared() < 1e-8:
		p = dir.cross(Vector3.RIGHT)
		if p.length_squared() < 1e-8:
			p = dir.cross(Vector3.FORWARD)
	p = p.normalized()
	var yu := dir * ca + p * sa
	var e := s + yu * l1
	var yf := (s + dir * d - e).normalized()
	var nx := (p.cross(dir)).normalized() * bend_sign[chain]
	var hx := end_rot * Vector3.RIGHT
	var hxp := hx - yf * yf.dot(hx)
	var fx := nx
	if hxp.length_squared() > 1e-6:
		fx = nx.rotated(yf, nx.signed_angle_to(hxp.normalized(), yf) * 0.5)
	var qu := Basis(nx, yu, nx.cross(yu)).get_rotation_quaternion()
	var qf := Basis(fx, yf, fx.cross(yf)).get_rotation_quaternion()
	var lu := (pr.inverse() * qu).normalized()
	var lf := (qu.inverse() * qf).normalized()
	var lh := (qf.inverse() * end_rot).normalized()
	if w < 0.999:
		lu = lrot[a].slerp(lu, w)
		lf = lrot[b].slerp(lf, w)
		lh = lrot[c].slerp(lh, w)
	lrot[a] = lu
	lrot[b] = lf
	lrot[c] = lh
	dirty[a] |= 1
	dirty[b] |= 1
	dirty[c] |= 1
	fk_bone(a)
	fk_bone(b)
	fk_bone(c)


## Pose a two-bone chain from explicit directions (used for seated/slide legs).
func set_chain_dirs(a: int, b: int, c: int, chain: int, yu: Vector3, yf: Vector3, end_rot: Quaternion, w: float) -> void:
	if w <= 0.001:
		return
	var pa := parent[a]
	var pr := grot[pa]
	fk_bone(a)
	fk_bone(b)
	var c0 := (grot[a] * Vector3.UP).cross(grot[b] * Vector3.UP)
	if c0.length_squared() > 0.04:
		bend_sign[chain] = 1.0 if c0.dot(grot[b] * Vector3.RIGHT) >= 0.0 else -1.0
	var n := yu.cross(yf)
	if n.length_squared() < 1e-6:
		n = grot[b] * Vector3.RIGHT
		n = (n - yu * yu.dot(n)).normalized()
	else:
		n = n.normalized() * bend_sign[chain]
	var qu := Basis(n, yu, n.cross(yu)).get_rotation_quaternion()
	var qf := Basis(n, yf, n.cross(yf)).get_rotation_quaternion()
	var lu := (pr.inverse() * qu).normalized()
	var lf := (qu.inverse() * qf).normalized()
	var lh := (qf.inverse() * end_rot).normalized()
	if w < 0.999:
		lu = lrot[a].slerp(lu, w)
		lf = lrot[b].slerp(lf, w)
		lh = lrot[c].slerp(lh, w)
	lrot[a] = lu
	lrot[b] = lf
	lrot[c] = lh
	dirty[a] |= 1
	dirty[b] |= 1
	dirty[c] |= 1
	fk_bone(a)
	fk_bone(b)
	fk_bone(c)


static func basis_from_xy(x: Vector3, y: Vector3) -> Quaternion:
	var yn := y.normalized()
	var xn := (x - yn * yn.dot(x)).normalized()
	return Basis(xn, yn, xn.cross(yn)).get_rotation_quaternion()


# ---------------------------------------------------------------------------------------------
# Downed pose (baked into Downed_Idle / Downed_Crawl clips by OperatorAnimLibrary, model space).
# Sitting on the ground, leaning back onto the left hand, right hand clutching the belly (runtime
# IK swaps it for a raised sidearm), legs scooting. phase 0..1, crawl 0..1.
# ---------------------------------------------------------------------------------------------
func pose_downed(phase: float, crawl: float, breath: float) -> void:
	var tau := TAU
	var rock := sin(phase * tau) * crawl
	var bob := 0.018 * (0.5 - 0.5 * cos(phase * tau * 2.0)) * crawl
	# Hips: on the ground, leaning back and onto the left (+X) hip.
	var hp := Vector3(0.05 + 0.02 * rock, 0.15 + bob + 0.004 * breath, -0.04)
	var up := Vector3.UP
	var hq := Quaternion(Vector3(1, 0, 0), -0.55 + 0.03 * breath) * Quaternion(Vector3(0, 0, 1), -0.16 + 0.07 * rock)
	hq = Quaternion(up, 0.08 * rock) * hq
	# Use rest-relative hips orientation: rest hips global rot has the spine tilted slightly forward.
	var rest_hips := sk.get_bone_global_rest(hips).basis.get_rotation_quaternion()
	fk_bone(root)
	set_global_rot(hips, hq * rest_hips)
	set_global_pos(hips, hp)
	fk_list(spine_up)
	# Spine curls forward so the chest comes back over the hips, twisting a touch to the right.
	var right_axis := Vector3(1, 0, 0)  # rotation about +X by + angle pitches forward (+Y toward +Z)
	rotate_chain(spine_up, PackedFloat32Array([0.3, 0.35, 0.35, 0.0, 0.0]), right_axis, 0.42 + 0.03 * breath)
	rotate_chain(spine_up, PackedFloat32Array([0.3, 0.35, 0.35, 0.0, 0.0]), Vector3(0, 0, 1), 0.12 - 0.05 * rock)
	rotate_chain(spine_up, PackedFloat32Array([0.3, 0.3, 0.4, 0.0, 0.0]), up, -0.12 - 0.06 * rock)
	fk_list(spine_up)
	# Level the head: look straight ahead and slightly down at the threat.
	var fwd := grot[head] * Vector3(0, 0, 1)
	var pitch_now := asin(clampf(fwd.y, -1.0, 1.0))
	rotate_chain(PackedInt32Array([neck, head]), PackedFloat32Array([0.45, 0.55]), right_axis, pitch_now + 0.05)
	fk_list(PackedInt32Array([neck, head]))
	var side := grot[head] * Vector3(1, 0, 0)
	rotate_chain(PackedInt32Array([neck, head]), PackedFloat32Array([0.5, 0.5]), Vector3(0, 0, 1), -asin(clampf(side.y, -1.0, 1.0)) * 0.8)
	fk_list(arms)
	# Left hand propped on the ground behind-left, palm down, pushing during the crawl.
	var push := fposmod(phase + 0.25, 1.0)
	var hz := -0.20 - 0.14 * crawl * (push / 0.6 if push < 0.6 else (1.0 - push) / 0.4)
	var hy := 0.035 + (0.06 * sin((push - 0.6) / 0.4 * PI) * crawl if push >= 0.6 else 0.0)
	var lt := Vector3(0.34, hy, hz)
	var lrot_t := basis_from_xy(Vector3(0, -1, 0), Vector3(0.55, 0.0, -0.83))
	solve_two_bone(ua_l, fa_l, ha_l, CHAIN_ARM_L, lt, lrot_t, Vector3(0.5, 0.2, -0.8), 1.0)
	# Right hand clutches the belly.
	var rt := Vector3(-0.02, 0.36 + 0.01 * breath, 0.17)
	var rrot_t := basis_from_xy(Vector3(-0.3, -0.2, 0.93), Vector3(0.95, -0.1, 0.3))
	solve_two_bone(ua_r, fa_r, ha_r, CHAIN_ARM_R, rt, rrot_t, Vector3(-0.8, -0.5, 0.2), 1.0)
	# Legs: the right leg stretched out, the left knee up; crawling alternates heel plants.
	fk_list(legs)
	_downed_leg(th_l, shin_l, ft_l, CHAIN_LEG_L, 0.15, phase, crawl, 0.40, 1.0)
	_downed_leg(th_r, shin_r, ft_r, CHAIN_LEG_R, -0.13, fposmod(phase + 0.5, 1.0), crawl, 0.62, -1.0)
	fk_list(legs)


func _downed_leg(th: int, sn: int, ft: int, chain: int, x: float, ph: float, crawl: float, idle_z: float, knee_out: float) -> void:
	var z := idle_z
	var y := 0.075
	var flat := 1.0 if idle_z < 0.5 else 0.0
	if crawl > 0.0:
		var zc := 0.0
		var yc := 0.075
		if ph < 0.55:
			zc = lerpf(0.66, 0.30, ph / 0.55)  # planted heel dragging the body forward
		else:
			var u := (ph - 0.55) / 0.45
			zc = lerpf(0.30, 0.66, u)
			yc += 0.07 * sin(u * PI)
		z = lerpf(z, zc, crawl)
		y = lerpf(y, yc, crawl)
		flat = lerpf(flat, clampf(1.4 - z * 2.0, 0.0, 1.0), crawl)
	var foot_y := Vector3(0, -0.51, 0.86).lerp(Vector3(0, 0.45, 0.89), 1.0 - flat).normalized()
	var fq := basis_from_xy(Vector3(1, 0, 0), foot_y)
	solve_two_bone(th, sn, ft, chain, Vector3(x, y, z), fq, Vector3(0.35 * knee_out, 1.0, 0.6), 1.0)
