extends RefCounted
## Process-wide cache for the operator bodies: PackedScenes, the shared AnimationLibrary (UAL clips
## with finger tracks stripped + baked procedural clips), the shared BlendTree and grip calibration.
## Everything is built once on first use; every OperatorCharacter shares the same resources.

const Poser := preload("res://entities/characters/OperatorPoser.gd")

const UAL_PATH := "res://assets/models/characters/ual/AnimationLibrary_Godot_Standard.gltf"
const OPERATOR_PATH_FMT := "res://assets/models/characters/operator_%d.glb"
const SKEL_PATH := "Rig/Skeleton3D:"

## UAL clips used by the runtime (finger tracks removed: fingers are procedural).
const CLIPS := [&"Idle", &"Walk", &"Jog_Fwd", &"Sprint", &"Crouch_Idle", &"Crouch_Fwd", &"Jump",
	&"Death01", &"Sitting_Idle", &"Driving", &"Idle_Talking", &"Pistol_Idle", &"Pistol_Aim_Neutral"]
const LOOPED := [&"Idle", &"Walk", &"Jog_Fwd", &"Sprint", &"Crouch_Idle", &"Crouch_Fwd", &"Jump",
	&"Sitting_Idle", &"Driving", &"Idle_Talking", &"Pistol_Idle", &"Pistol_Aim_Neutral"]
## Bones driven by the far-LOD "carry" overlay (arms in a two-hand aim pose, weapon on the hand).
const FAR_BONES := ["DEF-shoulder.L", "DEF-upper_arm.L", "DEF-forearm.L", "DEF-hand.L",
	"DEF-shoulder.R", "DEF-upper_arm.R", "DEF-forearm.R", "DEF-hand.R"]

## Gait data: clip length (s), phase offset so phase 0 = left foot fully forward, natural ground
## speed at playback rate 1 (m/s, measured from stance-foot travel, then tuned by eye).
const GAIT := {
	&"Walk": Vector3(1.3333, 0.0, 1.25),
	&"Jog_Fwd": Vector3(0.9167, 0.97, 3.8),
	&"Sprint": Vector3(0.6667, 0.84, 6.3),
	&"Crouch_Fwd": Vector3(2.0, 0.0, 1.0),
	&"Downed_Crawl": Vector3(0.6, 0.0, 1.15),
}

static var _ual: PackedScene
static var _ops := {}
static var _lib: AnimationLibrary
## Calibration (bone name -> local Quaternion).
static var fingers_relaxed := {}
static var fingers_grip_r := {}
static var fingers_support_l := {}
static var fingers_fist_l := {}
## Right-hand (hand bone) orientation for a pistol-style grip, character space (-Z fwd, +X right).
static var grip_hand_r := Quaternion.IDENTITY
## Left hand relative to the right hand for a cup (pistol support) grip, character space.
static var support_rel := Transform3D.IDENTITY


static func ual_scene() -> PackedScene:
	if _ual == null:
		_ual = load(UAL_PATH) as PackedScene
	return _ual


## PackedScene for operator variant v, or null if that GLB has not been delivered yet.
static func operator_scene(v: int) -> PackedScene:
	if _ops.has(v):
		return _ops[v]
	var path := OPERATOR_PATH_FMT % v
	var ps: PackedScene = null
	if ResourceLoader.exists(path):
		ps = load(path) as PackedScene
	_ops[v] = ps
	return ps


static func library() -> AnimationLibrary:
	if _lib == null:
		_build()
	return _lib


## A fresh graph per character (the "pose" node's clip is swapped per instance).
static func tree_root() -> AnimationNodeBlendTree:
	return _build_tree()


static func _is_finger(bone: String) -> bool:
	return bone.begins_with("DEF-f_") or bone.begins_with("DEF-thumb")


static func _apply(sk: Skeleton3D, an: Animation, t: float) -> void:
	for tr in an.get_track_count():
		var bi := sk.find_bone(String(an.track_get_path(tr)).get_slice(":", 1))
		if bi < 0:
			continue
		match an.track_get_type(tr):
			Animation.TYPE_POSITION_3D:
				sk.set_bone_pose_position(bi, an.position_track_interpolate(tr, t))
			Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(bi, an.rotation_track_interpolate(tr, t))


static func _strip_fingers(src: Animation) -> Animation:
	var an := src.duplicate(true) as Animation
	for tr in range(an.get_track_count() - 1, -1, -1):
		var bone := String(an.track_get_path(tr)).get_slice(":", 1)
		if _is_finger(bone):
			an.remove_track(tr)
	return an


static func _resample(src: Animation, t0: float, t1: float, fps: float) -> Animation:
	var an := Animation.new()
	an.length = t1 - t0
	var n := maxi(2, int(ceil((t1 - t0) * fps)) + 1)
	for tr in src.get_track_count():
		var ty := src.track_get_type(tr)
		if ty != Animation.TYPE_POSITION_3D and ty != Animation.TYPE_ROTATION_3D:
			continue
		var nt := an.add_track(ty)
		an.track_set_path(nt, src.track_get_path(tr))
		for k in n:
			var tt := lerpf(t0, t1, float(k) / float(n - 1))
			if ty == Animation.TYPE_POSITION_3D:
				an.position_track_insert_key(nt, tt - t0, src.position_track_interpolate(tr, tt))
			else:
				an.rotation_track_insert_key(nt, tt - t0, src.rotation_track_interpolate(tr, tt))
	return an


static func _finger_snapshot(sk: Skeleton3D, side: String) -> Dictionary:
	var d := {}
	for i in sk.get_bone_count():
		var bn := sk.get_bone_name(i)
		if _is_finger(bn) and bn.ends_with(side):
			d[bn] = sk.get_bone_pose_rotation(i)
	return d


static func _build() -> void:
	var lib := AnimationLibrary.new()
	var inst := ual_scene().instantiate()
	var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var sk := inst.find_child("Skeleton3D", true, false) as Skeleton3D
	for c: StringName in CLIPS:
		var an := _strip_fingers(ap.get_animation(c))
		an.loop_mode = Animation.LOOP_LINEAR if LOOPED.has(c) else Animation.LOOP_NONE
		lib.add_animation(c, an)
	# --- Revive loop: the stable kneeling section of Fixing_Kneeling, ping-ponged.
	var fk := ap.get_animation(&"Fixing_Kneeling")
	var hip_tr := fk.find_track(NodePath(SKEL_PATH + "DEF-hips"), Animation.TYPE_POSITION_3D)
	var t0 := 0.0
	var t1 := fk.length
	if hip_tr >= 0:
		var ymin := 9.0
		var steps := 120
		for k in steps + 1:
			ymin = minf(ymin, fk.position_track_interpolate(hip_tr, fk.length * k / steps).z)
		var first := -1.0
		var last := -1.0
		for k in steps + 1:
			var tt := fk.length * k / steps
			if fk.position_track_interpolate(hip_tr, tt).z < ymin + 0.05:
				if first < 0.0:
					first = tt
				last = tt
		if last - first > 0.5:
			t0 = first
			t1 = last
	var rv := _resample(_strip_fingers(fk), t0, t1, 30.0)
	rv.loop_mode = Animation.LOOP_PINGPONG
	lib.add_animation(&"Revive_Loop", rv)
	# --- Calibration from authored poses.
	var poser := Poser.new()
	poser.setup(sk)
	_apply(sk, ap.get_animation(&"Idle"), 0.0)
	fingers_relaxed = _finger_snapshot(sk, ".R")
	fingers_relaxed.merge(_finger_snapshot(sk, ".L"))
	_apply(sk, ap.get_animation(&"Pistol_Aim_Neutral"), 0.05)
	fingers_grip_r = _finger_snapshot(sk, ".R")
	fingers_support_l = _finger_snapshot(sk, ".L")
	_apply(sk, ap.get_animation(&"Sword_Idle"), 0.2)
	fingers_fist_l = _finger_snapshot(sk, ".L")
	_apply(sk, ap.get_animation(&"Pistol_Aim_Neutral"), 0.05)
	poser.read()
	var flip := Basis(Vector3.UP, PI).get_rotation_quaternion()  # model (+Z fwd) -> character (-Z fwd)
	var hr := Transform3D(Basis(poser.grot[poser.ha_r]), poser.gpos[poser.ha_r])
	var hl := Transform3D(Basis(poser.grot[poser.ha_l]), poser.gpos[poser.ha_l])
	grip_hand_r = (flip * poser.grot[poser.ha_r]).normalized()
	support_rel = hr.affine_inverse() * hl
	# --- Baked procedural clips (downed idle + crawl), keyed for every non-finger bone.
	var base := ap.get_animation(&"Sitting_Idle")
	lib.add_animation(&"Downed_Idle", _bake_downed(sk, poser, base, 3.0, 13, 0.0))
	lib.add_animation(&"Downed_Crawl", _bake_downed(sk, poser, base, float(GAIT[&"Downed_Crawl"].x), 17, 1.0))
	inst.free()
	_lib = lib


static func _bake_downed(sk: Skeleton3D, poser: Poser, base: Animation, length: float, keys: int, crawl: float) -> Animation:
	var an := Animation.new()
	an.length = length
	an.loop_mode = Animation.LOOP_LINEAR
	var rot_tracks := PackedInt32Array()
	for i in poser.core:
		var t := an.add_track(Animation.TYPE_ROTATION_3D)
		an.track_set_path(t, NodePath(SKEL_PATH + sk.get_bone_name(i)))
		rot_tracks.append(t)
	var hp := an.add_track(Animation.TYPE_POSITION_3D)
	an.track_set_path(hp, NodePath(SKEL_PATH + sk.get_bone_name(poser.hips)))
	for k in keys:
		var u := float(k) / float(keys - 1)
		_apply(sk, base, 0.0)
		poser.read()
		poser.pose_downed(fposmod(u, 1.0), crawl, sin(u * TAU))
		for j in poser.core.size():
			an.rotation_track_insert_key(rot_tracks[j], u * length, poser.lrot[poser.core[j]])
		an.position_track_insert_key(hp, u * length, poser.lpos[poser.hips])
	return an


static func _anim(bt: AnimationNodeBlendTree, node_name: StringName, clip: StringName, pos: Vector2) -> void:
	var a := AnimationNodeAnimation.new()
	a.animation = clip
	bt.add_node(node_name, a, pos)


static func _seek(bt: AnimationNodeBlendTree, node_name: StringName, clip: StringName, pos: Vector2) -> void:
	_anim(bt, StringName(String(node_name) + "_clip"), clip, pos)
	var s := AnimationNodeTimeSeek.new()
	s.explicit_elapse = false
	bt.add_node(node_name, s, pos + Vector2(200, 0))
	bt.connect_node(node_name, 0, StringName(String(node_name) + "_clip"))


static func _blend(bt: AnimationNodeBlendTree, node_name: StringName, a: StringName, b: StringName, pos: Vector2) -> void:
	bt.add_node(node_name, AnimationNodeBlend2.new(), pos)
	bt.connect_node(node_name, 0, a)
	bt.connect_node(node_name, 1, b)


## Shared graph: locomotion (phase-locked TimeSeeks) -> crouch -> air, then a Transition over modes.
static func _build_tree() -> AnimationNodeBlendTree:
	var bt := AnimationNodeBlendTree.new()
	_anim(bt, &"idle", &"Idle", Vector2(0, 0))
	_seek(bt, &"walk", &"Walk", Vector2(0, 100))
	_seek(bt, &"jog", &"Jog_Fwd", Vector2(0, 200))
	_seek(bt, &"spr", &"Sprint", Vector2(0, 300))
	_blend(bt, &"wj", &"walk", &"jog", Vector2(400, 150))
	_blend(bt, &"js", &"wj", &"spr", Vector2(600, 200))
	_blend(bt, &"stand", &"idle", &"js", Vector2(800, 100))
	_anim(bt, &"cidle", &"Crouch_Idle", Vector2(0, 400))
	_seek(bt, &"cfwd", &"Crouch_Fwd", Vector2(0, 500))
	_blend(bt, &"crouchm", &"cidle", &"cfwd", Vector2(400, 450))
	_blend(bt, &"loco", &"stand", &"crouchm", Vector2(1000, 200))
	_anim(bt, &"air", &"Jump", Vector2(800, 400))
	_blend(bt, &"ground_air", &"loco", &"air", Vector2(1200, 250))
	_anim(bt, &"sit", &"Sitting_Idle", Vector2(1000, 600))
	_anim(bt, &"drive", &"Driving", Vector2(1000, 700))
	_anim(bt, &"revive", &"Revive_Loop", Vector2(1000, 800))
	_anim(bt, &"didle", &"Downed_Idle", Vector2(600, 900))
	_seek(bt, &"dcrawl", &"Downed_Crawl", Vector2(600, 1000))
	_blend(bt, &"downed", &"didle", &"dcrawl", Vector2(1000, 950))
	_anim(bt, &"death", &"Death01", Vector2(1000, 1100))
	_anim(bt, &"pose", &"Idle", Vector2(1000, 1200))
	var tr := AnimationNodeTransition.new()
	tr.xfade_time = 0.22
	var inputs := [&"ground_air", &"sit", &"drive", &"revive", &"downed", &"death", &"pose"]
	var names := ["loco", "sit", "drive", "revive", "downed", "death", "pose"]
	tr.input_count = inputs.size()
	for i in inputs.size():
		tr.set_input_name(i, names[i])
	tr.set_input_reset(5, true)
	bt.add_node(&"mode", tr, Vector2(1500, 500))
	for i in inputs.size():
		bt.connect_node(&"mode", i, inputs[i])
	# Far LOD: arms overlay (filtered Blend2) so the weapon parented to the right hand reads as held.
	_anim(bt, &"carry", &"Pistol_Aim_Neutral", Vector2(1500, 800))
	var far := AnimationNodeBlend2.new()
	far.filter_enabled = true
	for b: String in FAR_BONES:
		far.set_filter_path(NodePath(SKEL_PATH + b), true)
	bt.add_node(&"far", far, Vector2(1800, 600))
	bt.connect_node(&"far", 0, &"mode")
	bt.connect_node(&"far", 1, &"carry")
	bt.connect_node(&"output", 0, &"far")
	return bt
