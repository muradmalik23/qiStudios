extends Node3D
## Prof. Witt cutscene actor for the BOILER DOWN intro (local cosmetic node, never networked).
## Usage: var witt: Node3D = load("res://gameplay/cinematics/WittActor.gd").new(); add_child(witt); witt.build()
##
## Visual: res://assets/models/npc_professor_witt.glb (static meshes on TorsoPivot/HeadPivot/ArmL/ArmR
## pivots, no skeleton) when importable, else a procedural fallback with the same pivot layout
## (salvaged from the old ProfessorWittNPC builder). Either way a face rig is fitted to the head
## mesh: a hinged jaw/chin plate + dark mouth cavity (lip flap reads on close-ups) and brow pivots.
## Gestures are procedural keyframe tracks layered over idle breathing, head look and talk beats.
## Props: chalk bag, vintage 103.5 radio, Slide-Rule sidearm (get_prop / release_prop).
##
## Driven by _process, or manually via advance(delta) (call set_auto_advance(false) first) for
## deterministic headless stepping.

signal gesture_finished(gesture: StringName)
signal line_finished(line_id: StringName)

const MODEL_GLB_PATH := "res://assets/models/npc_professor_witt.glb"
const ENV_HZ := 30.0
const GESTURES: Array[StringName] = [&"idle", &"dust_hands", &"point", &"tap_holo", &"look_up",
		&"hand_over", &"back_away", &"wave"]

const BREATH_FREQ_HZ := 0.27
const HEAD_MAX_YAW := deg_to_rad(55.0)
const HEAD_MAX_PITCH_UP := deg_to_rad(34.0)
const HEAD_MAX_PITCH_DOWN := deg_to_rad(-22.0)
const TORSO_YAW_SHARE := 0.3
const JAW_MAX_DEG := 15.0
const JAW_BS_DEG := 8.0      # GLB blend-shape jaw rotation at mouth_open = 1
const BROW_BS_UP := 0.0045   # GLB blend-shape brow lift (m) at brow = +1

# Idle arm pose (deg, Euler XYZ on pivots; +X pitch = arm forward / head up / torso lean back,
# +Y yaw on the right arm = forearm inward, +Z roll on the right arm = abduct outward).
const IDLE_AR := Vector3(5.5, 2.5, 3.0)
const IDLE_AL := Vector3(3.5, -1.8, -3.0)

const C_SKIN := Color(0.80, 0.60, 0.50)
const C_LIP := Color(0.55, 0.30, 0.28)
const C_MOUTH := Color(0.12, 0.035, 0.04)
const C_TEETH := Color(0.86, 0.83, 0.76)
const C_BROW := Color(0.62, 0.60, 0.58)
const C_BRASS := Color(0.78, 0.60, 0.28)
const C_WOOD := Color(0.42, 0.25, 0.13)
const C_WOOD_LIGHT := Color(0.71, 0.55, 0.36)
const C_IVORY := Color(0.90, 0.86, 0.74)

var use_glb := true
var is_glb := false

var _built := false
var _auto_advance := true
var _visual: Node3D
var _torso: Node3D
var _head: Node3D
var _arm_l: Node3D
var _arm_r: Node3D
var _rest := {}  # pivot -> {pos, rot}
var _hand_r: Marker3D
var _hand_l: Marker3D

# face rig
var _jaw_pivot: Node3D
var _mouth_cavity: MeshInstance3D
var _teeth: MeshInstance3D
var _brow_l: Node3D
var _brow_r: Node3D
var _face := {}  # fitted face metrics in head-pivot space
var _skin_color := C_SKIN
var _face_mesh: MeshInstance3D  # GLB head with jaw_open / brow_up blend shapes

# props
var _props := {}  # StringName -> Node3D
var _holster_slot: Node3D
var _prop_in_hand: StringName = &""

# animation state
var _time := 0.0
var _breath_phase := 0.0
var _gesture: StringName = &"idle"
var _gesture_t := 0.0
var _gesture_track: Array = []
var _gesture_len := 0.0
var _gesture_events: Array = []
var _gesture_persist_pos := false
var _root_offset := Vector3.ZERO  # persistent offset (back_away)
var _base_position := Vector3.ZERO
var _base_position_set := false
var _pose_blend := {}  # channel -> Vector3 (smoothed gesture offsets)

var _look_target := Vector3.ZERO
var _has_look_target := false
var _look_yaw := 0.0
var _look_pitch := 0.0

var _mouth_target := 0.0
var _mouth := 0.0
var _brow_target := 0.0
var _brow := 0.0
var _talking := false
var _line_id: StringName = &""
var _line_t := 0.0
var _line_dur := 0.0
var _line_env := PackedFloat32Array()
var _talk_energy := 0.0


# ============================================================================== public API

func build() -> void:
	if _built:
		return
	_built = true
	name = "WittActor" if name.is_empty() or name.begins_with("@") else name
	var model: Node3D = null
	if use_glb and _glb_ready():
		var res: Resource = load(MODEL_GLB_PATH)
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			if inst is Node3D:
				model = inst as Node3D
			elif inst != null:
				inst.free()
	if model != null:
		is_glb = true
	else:
		model = _build_procedural_fallback()
		is_glb = false
	model.name = "WittModel"
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	_visual.add_child(model)
	_discover_pivots(model)
	if _torso == null or _head == null or _arm_l == null or _arm_r == null:
		# GLB without the expected pivot layout: fall back to the procedural Witt.
		model.queue_free()
		model = _build_procedural_fallback()
		model.name = "WittModel"
		_visual.add_child(model)
		is_glb = false
		_discover_pivots(model)
	for p: Node3D in [_torso, _head, _arm_l, _arm_r]:
		_rest[p] = {"pos": p.position, "rot": p.rotation}
	_make_hands()
	_build_face_rig()
	_build_props()
	_apply_pose(0.0)


func is_built() -> bool:
	return _built


func set_auto_advance(on: bool) -> void:
	_auto_advance = on


func advance(delta: float) -> void:
	if not _built or not is_finite(delta) or delta <= 0.0:
		return
	_step(minf(delta, 0.1))


func set_mouth_open(x: float) -> void:
	_mouth_target = clampf(x if is_finite(x) else 0.0, 0.0, 1.0)


func get_mouth_open() -> float:
	return _mouth


func set_brow(x: float) -> void:  # -1 furrow (grim) .. +1 raised (wry)
	_brow_target = clampf(x if is_finite(x) else 0.0, -1.0, 1.0)


func play_line(line: Dictionary) -> void:
	_line_id = StringName(String(line.get("id", "")))
	_line_env = PackedFloat32Array()
	var env: Variant = line.get("env", PackedFloat32Array())
	if env is PackedFloat32Array:
		_line_env = env
	elif env is Array:
		_line_env = PackedFloat32Array(env)
	var text: String = String(line.get("text", ""))
	_line_dur = float(line.get("dur", 0.0))
	if _line_dur <= 0.0:
		_line_dur = maxf(1.0, text.split(" ", false).size() / 2.8)
	if _line_env.is_empty():
		_line_env = text_to_envelope(text, _line_dur)
	_line_t = clampf(float(line.get("start_offset", 0.0)), 0.0, _line_dur)
	_talking = true
	if String(_line_id).contains("landmarks"):
		_brow_target = -0.7
	elif text.contains("?") or text.contains("anyway") or text.contains("2009"):
		_brow_target = 0.6
	else:
		_brow_target = 0.15


func stop_talking() -> void:
	var was := _talking
	_talking = false
	_mouth_target = 0.0
	_brow_target = 0.0
	_line_env = PackedFloat32Array()
	if was:
		line_finished.emit(_line_id)


func is_talking() -> bool:
	return _talking


func play_gesture(g: StringName) -> void:
	if not GESTURES.has(g):
		push_warning("WittActor: unknown gesture %s" % g)
		g = &"idle"
	_finish_persist()
	_gesture = g
	_gesture_t = 0.0
	_gesture_events = []
	_gesture_persist_pos = false
	var def: Dictionary = _gesture_def(g)
	_gesture_track = def.get("keys", [])
	_gesture_len = float(def.get("len", 0.0))
	_gesture_events = (def.get("events", []) as Array).duplicate(true)
	_gesture_persist_pos = bool(def.get("persist_pos", false))


func get_current_gesture() -> StringName:
	return _gesture


func get_gesture_duration(g: StringName) -> float:
	return float(_gesture_def(g).get("len", 0.0))


func set_look_target(world_pos: Vector3) -> void:
	if not world_pos.is_finite():
		return
	_look_target = world_pos
	_has_look_target = true


func clear_look_target() -> void:
	_has_look_target = false


func get_head_position() -> Vector3:
	if _head != null and _head.is_inside_tree():
		return _head.to_global(Vector3(0.0, float(_face.get("eye_y", 0.13)), float(_face.get("front_z", -0.1)) * 0.5))
	if is_inside_tree():
		return global_transform * Vector3(0.0, 1.66, 0.0)
	return position + Vector3(0.0, 1.66, 0.0)


func get_mouth_position() -> Vector3:
	if _head != null and _head.is_inside_tree():
		return _head.to_global(Vector3(0.0, float(_face.get("mouth_y", 0.05)), float(_face.get("mouth_z", -0.1))))
	return get_head_position() + Vector3(0.0, -0.08, 0.0)


func get_hand_position(right := true) -> Vector3:
	var h: Marker3D = _hand_r if right else _hand_l
	if h != null and h.is_inside_tree():
		return h.global_position
	return get_head_position() + Vector3(0.3 if right else -0.3, -0.75, 0.0)


func get_prop(prop_name: StringName) -> Node3D:
	var p: Variant = _props.get(prop_name)
	if p is Node3D and is_instance_valid(p):
		return p
	return null


## Detaches a prop (e.g. &"slide_rule" after hand_over) keeping its world transform, reparented to
## `new_parent` (or this actor's parent). Returns the prop or null.
func release_prop(prop_name: StringName, new_parent: Node = null) -> Node3D:
	var p: Node3D = get_prop(prop_name)
	if p == null:
		return null
	var parent: Node = new_parent if new_parent != null else get_parent()
	if parent == null:
		return p
	var xf: Transform3D = p.global_transform if p.is_inside_tree() else p.transform
	p.get_parent().remove_child(p)
	parent.add_child(p)
	if p.is_inside_tree():
		p.global_transform = xf
	_props.erase(prop_name)
	if _prop_in_hand == prop_name:
		_prop_in_hand = &""
	return p


func attach_prop_to_hand(prop_name: StringName, right := true) -> void:
	var p: Node3D = get_prop(prop_name)
	var h: Marker3D = _hand_r if right else _hand_l
	if p == null or h == null:
		return
	if p.get_parent() != null:
		p.get_parent().remove_child(p)
	h.add_child(p)
	if prop_name == &"slide_rule":
		# held by the grip, barrel pointing forward and slightly up, offered handle-first
		p.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-75.0), deg_to_rad(180.0), 0.0)),
				Vector3(0.0, -0.02, -0.03))
	else:
		p.transform = Transform3D.IDENTITY
	_prop_in_hand = prop_name


func get_face_metrics() -> Dictionary:
	return _face.duplicate()


## Pseudo mouth envelope from text (fallback when no baked envelope exists).
static func text_to_envelope(text: String, dur: float) -> PackedFloat32Array:
	var n: int = maxi(1, int(ceil(dur * ENV_HZ)))
	var out := PackedFloat32Array()
	out.resize(n)
	var clean := text.strip_edges()
	if clean.is_empty():
		return out
	# units: vowel groups -> open pulses, punctuation -> rests
	var units: Array = []
	var prev_vowel := false
	for ch: String in clean.to_lower():
		var is_v: bool = "aeiouy".contains(ch)
		if is_v and not prev_vowel:
			units.append(1.0)
		elif ch in [",", ";", "…"]:
			units.append(-1.0)
		elif ch in [".", "?", "!"]:
			units.append(-2.0)
		prev_vowel = is_v
	var weight := 0.0
	for u: float in units:
		weight += 1.0 if u > 0.0 else (1.6 if u > -1.5 else 2.6)
	var frames_per := float(n) / maxf(1.0, weight)
	var f := 0.0
	var k := 0
	for u: float in units:
		var len_f: float = frames_per * (1.0 if u > 0.0 else (1.6 if u > -1.5 else 2.6))
		var a := int(f)
		var b := mini(n, int(f + len_f))
		if u > 0.0:
			var amp: float = 0.55 + 0.4 * absf(sin(float(k) * 2.3))
			for i in range(a, b):
				var x: float = float(i - a) / maxf(1.0, float(b - a))
				out[i] = amp * sin(PI * x)
			k += 1
		f += len_f
	return out


# ============================================================================== process

func _ready() -> void:
	if not _built:
		build()


func _process(delta: float) -> void:
	if _auto_advance:
		advance(delta)


func _step(dt: float) -> void:
	_time += dt
	_breath_phase = fmod(_breath_phase + dt * TAU * BREATH_FREQ_HZ, TAU)
	# talking
	if _talking:
		_line_t += dt
		var idx := int(_line_t * ENV_HZ)
		if _line_t >= _line_dur or idx >= _line_env.size():
			stop_talking()
		else:
			var fi: float = _line_t * ENV_HZ - float(idx)
			var a: float = _line_env[idx]
			var b: float = _line_env[mini(idx + 1, _line_env.size() - 1)]
			_mouth_target = lerpf(a, b, fi)
	_talk_energy = lerpf(_talk_energy, _mouth_target if _talking else 0.0, clampf(dt * 3.0, 0.0, 1.0))
	_mouth = lerpf(_mouth, _mouth_target, clampf(dt * 22.0, 0.0, 1.0))
	_brow = lerpf(_brow, _brow_target + (0.25 * maxf(0.0, _mouth_target - 0.7) if _talking else 0.0), clampf(dt * 6.0, 0.0, 1.0))
	# gesture clock
	if _gesture != &"idle":
		_gesture_t += dt
		while not _gesture_events.is_empty() and _gesture_t >= float(_gesture_events[0][0]):
			var ev: Array = _gesture_events.pop_front()
			_run_event(StringName(ev[1]))
		if _gesture_t >= _gesture_len:
			var g := _gesture
			_finish_persist()
			_gesture = &"idle"
			_gesture_track = []
			gesture_finished.emit(g)
	_apply_pose(dt)


func _finish_persist() -> void:
	if _gesture_persist_pos and not _gesture_track.is_empty():
		var last: Dictionary = _gesture_track[_gesture_track.size() - 1][1]
		_root_offset += last.get("pos", Vector3.ZERO)
		_pose_blend["pos"] = Vector3.ZERO
	_gesture_persist_pos = false


# ============================================================================== pose

func _sample_track(t: float) -> Dictionary:
	var out := {}
	if _gesture_track.is_empty():
		return out
	var keys: Array = _gesture_track
	if t <= float(keys[0][0]):
		return keys[0][1]
	for i in range(keys.size() - 1):
		var t0: float = keys[i][0]
		var t1: float = keys[i + 1][0]
		if t <= t1:
			var w: float = smoothstep(0.0, 1.0, (t - t0) / maxf(0.0001, t1 - t0))
			var a: Dictionary = keys[i][1]
			var b: Dictionary = keys[i + 1][1]
			for ch: String in ["ar", "al", "tor", "hd", "pos"]:
				var va: Vector3 = a.get(ch, Vector3.ZERO)
				var vb: Vector3 = b.get(ch, Vector3.ZERO)
				out[ch] = va.lerp(vb, w)
			return out
	return keys[keys.size() - 1][1]


func _apply_pose(dt: float) -> void:
	if _torso == null:
		return
	var g: Dictionary = _sample_track(_gesture_t) if _gesture != &"idle" else {}
	var bw: float = 1.0 if dt <= 0.0 else clampf(dt * 14.0, 0.0, 1.0)
	for ch: String in ["ar", "al", "tor", "hd", "pos"]:
		var cur: Vector3 = _pose_blend.get(ch, Vector3.ZERO)
		_pose_blend[ch] = cur.lerp(g.get(ch, Vector3.ZERO), bw)
	var breath: float = 0.5 + 0.5 * sin(_breath_phase)
	var sway: float = sin(_breath_phase - 0.4)
	# talk beats: small head nods / right-hand emphasis when no big gesture is active
	var beat: float = _talk_energy
	var free_hands: float = 1.0 if _gesture == &"idle" else 0.25
	var nod: float = -4.0 * beat * sin(_time * 5.1) * 0.5 + 2.5 * beat
	var ar: Vector3 = IDLE_AR + Vector3(1.4 * sway, 0.8 * cos(_breath_phase * 0.5), 0.5 * sin(_breath_phase))
	ar += free_hands * Vector3(14.0 * beat + 5.0 * beat * sin(_time * 2.3), 6.0 * beat, 2.0 * beat)
	var al: Vector3 = IDLE_AL + Vector3(1.2 * sin(_breath_phase + 0.55), 0.6 * sin(_breath_phase * 0.5 + 1.1), -0.4 * sin(_breath_phase + 0.3))
	al += free_hands * Vector3(6.0 * beat * (0.6 + 0.4 * sin(_time * 1.7 + 1.0)), -3.0 * beat, 0.0)
	var tor := Vector3(1.2 * breath, 0.0, 0.0)
	var hd := Vector3(nod, 0.0, 1.2 * sin(_time * 0.37))
	ar += _pose_blend["ar"]
	al += _pose_blend["al"]
	tor += _pose_blend["tor"]
	hd += _pose_blend["hd"]
	# head look (yaw/pitch in actor space), split across torso + head
	var ty := 0.0
	var tp := 0.0
	if _has_look_target and is_inside_tree() and _head.is_inside_tree():
		var eye: Vector3 = _head.global_position + global_basis * Vector3(0.0, 0.13, 0.0)
		var rel: Vector3 = global_basis.inverse() * (_look_target - eye)
		var horiz: float = Vector2(rel.x, rel.z).length()
		if horiz > 0.05:
			ty = clampf(atan2(-rel.x, -rel.z), -HEAD_MAX_YAW - deg_to_rad(20.0), HEAD_MAX_YAW + deg_to_rad(20.0))
			tp = clampf(atan2(rel.y, horiz), HEAD_MAX_PITCH_DOWN, HEAD_MAX_PITCH_UP)
	var lw: float = 1.0 if dt <= 0.0 else clampf(dt * 4.5, 0.0, 1.0)
	_look_yaw = lerp_angle(_look_yaw, ty, lw)
	_look_pitch = lerpf(_look_pitch, tp, lw)
	var torso_yaw: float = rad_to_deg(_look_yaw) * TORSO_YAW_SHARE
	tor.y += torso_yaw
	hd.y += clampf(rad_to_deg(_look_yaw) - torso_yaw, -rad_to_deg(HEAD_MAX_YAW), rad_to_deg(HEAD_MAX_YAW))
	hd.x += rad_to_deg(_look_pitch) * 0.85
	hd.x = clampf(hd.x, rad_to_deg(HEAD_MAX_PITCH_DOWN) - 8.0, rad_to_deg(HEAD_MAX_PITCH_UP) + 4.0)
	_set_pivot(_torso, tor, Vector3(0.0, 0.006 * breath, 0.0))
	_set_pivot(_head, hd, Vector3.ZERO)
	_set_pivot(_arm_r, ar, Vector3.ZERO)
	_set_pivot(_arm_l, al, Vector3.ZERO)
	# root offset (back_away) applied to the visual so the director keeps owning our transform
	var pos_off: Vector3 = _root_offset + _pose_blend["pos"]
	if _visual != null:
		_visual.position = pos_off
	_apply_face()


func _set_pivot(p: Node3D, euler_deg: Vector3, pos_off: Vector3) -> void:
	if p == null or not _rest.has(p):
		return
	var r: Dictionary = _rest[p]
	var e := Vector3(deg_to_rad(euler_deg.x), deg_to_rad(euler_deg.y), deg_to_rad(euler_deg.z))
	if e.is_finite():
		p.rotation = (r["rot"] as Vector3) + e
	p.position = (r["pos"] as Vector3) + pos_off


func _apply_face() -> void:
	var m: float = _mouth
	if _face_mesh != null:
		_face_mesh.set_blend_shape_value(0, m)
		_face_mesh.set_blend_shape_value(1, clampf(_brow, -0.8, 1.0))
		var my: float = _face["mouth_y"]
		var mz: float = _face["mouth_z"]
		var hinge := Vector3(0.0, float(_face["eye_y"]) - 0.03, 0.005)
		var gap: float = deg_to_rad(JAW_BS_DEG) * m * hinge.distance_to(Vector3(0.0, my, mz)) * 0.9
		if _mouth_cavity != null:
			_mouth_cavity.visible = m > 0.03
			# narrower at mid openings (lips stay pursed), widens as the jaw drops
			var cw: float = lerpf(0.026, 0.037, smoothstep(0.15, 0.95, m))
			_mouth_cavity.position = Vector3(0.0, my - gap * 0.5, mz + 0.0115)
			_mouth_cavity.scale = Vector3(cw, gap * 1.12 + 0.0012, 0.026)
		if _teeth != null:
			_teeth.visible = m > 0.35
			var th: float = minf(0.0025, gap * 0.2)
			_teeth.position = Vector3(0.0, my - th * 0.5 - 0.0008, mz + 0.0005)
			_teeth.scale = Vector3(0.02, th, 0.002)
		return
	if _jaw_pivot != null:
		_jaw_pivot.rotation = Vector3(deg_to_rad(JAW_MAX_DEG * m), 0.0, 0.0)
	if _mouth_cavity != null:
		var w: float = float(_face.get("mouth_w", 0.05))
		_mouth_cavity.scale = Vector3(w * (0.92 - 0.12 * m), 0.003 + 0.030 * m, 0.012)
		_mouth_cavity.visible = m > 0.02
	if _teeth != null:
		_teeth.visible = m > 0.25
	var by: float = 0.006 * maxf(0.0, _brow) - 0.003 * maxf(0.0, -_brow)
	var tilt: float = deg_to_rad(14.0) * minf(0.0, _brow)  # inner ends down when furrowed
	if _brow_l != null:
		_brow_l.position = _face.get("brow_l", Vector3.ZERO) + Vector3(0.0, by, 0.0)
		_brow_l.rotation = Vector3(0.0, 0.0, tilt)
	if _brow_r != null:
		_brow_r.position = _face.get("brow_r", Vector3.ZERO) + Vector3(0.0, by, 0.0)
		_brow_r.rotation = Vector3(0.0, 0.0, -tilt)


# ============================================================================== gestures

func _gesture_def(g: StringName) -> Dictionary:
	match g:
		&"dust_hands":
			return {"len": 2.0, "keys": [
				[0.0, {}],
				[0.35, {"ar": Vector3(38, 26, -2), "al": Vector3(38, -26, 2), "hd": Vector3(-12, 0, 0)}],
				[0.5, {"ar": Vector3(44, 30, -2), "al": Vector3(34, -20, 2), "hd": Vector3(-12, 0, 0)}],
				[0.65, {"ar": Vector3(34, 22, -2), "al": Vector3(44, -30, 2), "hd": Vector3(-12, 0, 0)}],
				[0.8, {"ar": Vector3(44, 30, -2), "al": Vector3(34, -20, 2), "hd": Vector3(-11, 0, 0)}],
				[0.95, {"ar": Vector3(34, 22, -2), "al": Vector3(44, -30, 2), "hd": Vector3(-10, 0, 0)}],
				[1.25, {"ar": Vector3(28, -8, 20), "al": Vector3(28, 8, -20), "hd": Vector3(-4, 0, 0)}],
				[2.0, {}],
			], "events": [[0.45, "chalk_puff"], [0.95, "chalk_puff"], [1.25, "chalk_puff"]]}
		&"point":
			return {"len": 2.4, "keys": [
				[0.0, {}],
				[0.35, {"ar": Vector3(84, 6, 6), "tor": Vector3(-3, -8, 0), "hd": Vector3(0, -4, 0)}],
				[0.8, {"ar": Vector3(88, 6, 6), "tor": Vector3(-4, -8, 0), "hd": Vector3(-2, -4, 0)}],
				[1.2, {"ar": Vector3(82, 6, 6), "tor": Vector3(-3, -8, 0), "hd": Vector3(0, -4, 0)}],
				[1.9, {"ar": Vector3(80, 4, 6), "tor": Vector3(-2, -6, 0)}],
				[2.4, {}],
			]}
		&"tap_holo":
			return {"len": 2.6, "keys": [
				[0.0, {}],
				[0.4, {"ar": Vector3(58, 14, 4), "hd": Vector3(-12, 8, 0), "tor": Vector3(-3, 6, 0)}],
				[0.58, {"ar": Vector3(68, 14, 4), "hd": Vector3(-12, 8, 0), "tor": Vector3(-4, 6, 0)}],
				[0.74, {"ar": Vector3(58, 14, 4), "hd": Vector3(-12, 8, 0), "tor": Vector3(-3, 6, 0)}],
				[0.92, {"ar": Vector3(68, 14, 4), "hd": Vector3(-12, 8, 0), "tor": Vector3(-4, 6, 0)}],
				[1.1, {"ar": Vector3(60, 14, 4), "hd": Vector3(-10, 8, 0), "tor": Vector3(-3, 6, 0)}],
				[1.8, {"ar": Vector3(62, 30, 2), "hd": Vector3(-8, 14, 0), "tor": Vector3(-3, 10, 0)}],
				[2.6, {}],
			]}
		&"look_up":
			return {"len": 3.0, "keys": [
				[0.0, {}],
				[0.7, {"hd": Vector3(30, 0, 0), "tor": Vector3(6, 0, 0), "ar": Vector3(-2, 0, 4), "al": Vector3(-2, 0, -4)}],
				[2.4, {"hd": Vector3(32, 2, 0), "tor": Vector3(7, 0, 0), "ar": Vector3(-2, 0, 5), "al": Vector3(-2, 0, -5)}],
				[3.0, {}],
			]}
		&"hand_over":
			return {"len": 2.8, "keys": [
				[0.0, {}],
				[0.3, {"ar": Vector3(-14, 0, 12), "tor": Vector3(0, 10, 0), "hd": Vector3(-10, 10, 0)}],
				[0.45, {"ar": Vector3(-10, 0, 10), "tor": Vector3(0, 8, 0), "hd": Vector3(-8, 6, 0)}],
				[1.0, {"ar": Vector3(70, 8, 2), "tor": Vector3(-7, -4, 0), "hd": Vector3(-6, 0, 0)}],
				[2.1, {"ar": Vector3(72, 8, 2), "tor": Vector3(-7, -4, 0), "hd": Vector3(-5, 0, 0)}],
				[2.8, {"ar": Vector3(20, 6, 2)}],
			], "events": [[0.38, "draw_slide_rule"]]}
		&"back_away":
			return {"len": 2.2, "persist_pos": true, "keys": [
				[0.0, {}],
				[0.35, {"ar": Vector3(34, -6, 14), "al": Vector3(34, 6, -14), "pos": Vector3(0, 0.02, 0.15), "tor": Vector3(4, 0, 0)}],
				[0.75, {"ar": Vector3(36, -6, 16), "al": Vector3(36, 6, -16), "pos": Vector3(0, 0.0, 0.45), "tor": Vector3(4, 0, 0)}],
				[1.15, {"ar": Vector3(34, -6, 14), "al": Vector3(34, 6, -14), "pos": Vector3(0, 0.02, 0.75), "tor": Vector3(5, 0, 0)}],
				[1.6, {"ar": Vector3(30, -4, 12), "al": Vector3(30, 4, -12), "pos": Vector3(0, 0.0, 1.05), "tor": Vector3(4, 0, 0)}],
				[2.2, {"pos": Vector3(0, 0.0, 1.2)}],
			]}
		&"wave":
			return {"len": 2.2, "keys": [
				[0.0, {}],
				[0.4, {"ar": Vector3(12, 0, 148), "hd": Vector3(4, 0, 6)}],
				[0.65, {"ar": Vector3(12, 0, 128), "hd": Vector3(4, 0, 6)}],
				[0.9, {"ar": Vector3(12, 0, 150), "hd": Vector3(4, 0, 6)}],
				[1.15, {"ar": Vector3(12, 0, 128), "hd": Vector3(4, 0, 6)}],
				[1.4, {"ar": Vector3(12, 0, 148), "hd": Vector3(4, 0, 6)}],
				[2.2, {}],
			]}
	return {"len": 0.0, "keys": []}


func _run_event(ev: StringName) -> void:
	match ev:
		&"draw_slide_rule":
			if get_prop(&"slide_rule") != null:
				attach_prop_to_hand(&"slide_rule", true)
		&"chalk_puff":
			_spawn_chalk_puff()


func _spawn_chalk_puff() -> void:
	if not is_inside_tree() or _hand_r == null:
		return
	var p := CPUParticles3D.new()
	p.name = "ChalkPuff"
	p.one_shot = true
	p.amount = 26
	p.lifetime = 1.1
	p.explosiveness = 0.85
	p.direction = Vector3(0, 0.3, -1)
	p.spread = 70.0
	p.initial_velocity_min = 0.15
	p.initial_velocity_max = 0.55
	p.gravity = Vector3(0, -0.15, 0)
	p.damping_min = 0.6
	p.damping_max = 1.2
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	var q := QuadMesh.new()
	q.size = Vector2(0.035, 0.035)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.97, 0.97, 0.95, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	q.material = mat
	p.mesh = q
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.8))
	grad.set_color(1, Color(1, 1, 1, 0.0))
	p.color_ramp = grad
	add_child(p)
	p.global_position = (_hand_r.global_position + (_hand_l.global_position if _hand_l else _hand_r.global_position)) * 0.5
	p.emitting = true
	var tm := get_tree().create_timer(1.6, false)
	tm.timeout.connect(p.queue_free)


# ============================================================================== model setup

func _glb_ready() -> bool:
	if not ResourceLoader.exists(MODEL_GLB_PATH):
		return false
	if not OS.has_feature("template") and not FileAccess.file_exists(MODEL_GLB_PATH + ".import"):
		return false
	return true


func _discover_pivots(root: Node) -> void:
	_torso = root.find_child("TorsoPivot", true, false) as Node3D
	_head = root.find_child("HeadPivot", true, false) as Node3D
	_arm_l = root.find_child("ArmLPivot", true, false) as Node3D
	_arm_r = root.find_child("ArmRPivot", true, false) as Node3D


func _make_hands() -> void:
	for right: bool in [true, false]:
		var arm: Node3D = _arm_r if right else _arm_l
		var bb: AABB = _local_aabb(arm, arm, [])
		var hand := Marker3D.new()
		hand.name = "HandR" if right else "HandL"
		if bb.size.y > 0.2:
			hand.position = Vector3(bb.get_center().x, bb.position.y + 0.07, bb.get_center().z)
		else:
			hand.position = Vector3(0.0, -0.6, -0.01)
		arm.add_child(hand)
		if right:
			_hand_r = hand
		else:
			_hand_l = hand


## AABB of all MeshInstance3D under `node` expressed in `ref` local space, skipping `exclude` subtrees.
func _local_aabb(node: Node, ref: Node3D, exclude: Array) -> AABB:
	var acc := AABB()
	var first := true
	var stack: Array[Node] = [node]
	var ref_inv: Transform3D = _xf_to_root(ref).affine_inverse()
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if exclude.has(n):
			continue
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var bb: AABB = (ref_inv * _xf_to_root(n as Node3D)) * (n as MeshInstance3D).mesh.get_aabb()
			acc = bb if first else acc.merge(bb)
			first = false
		for c: Node in n.get_children():
			stack.append(c)
	return acc


func _xf_to_root(n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != self:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


# ============================================================================== face rig

func _fit_face() -> void:
	# Defaults (procedural fallback proportions, head-pivot space, -Z forward).
	var eye := _head.find_child("Socket_Eye", true, false) as Node3D
	var top := _head.find_child("Socket_Head", true, false) as Node3D
	var eye_y: float = eye.position.y if eye else 0.15
	var crown_y: float = top.position.y if top else 0.26
	var d: float = maxf(0.08, crown_y - eye_y)
	# GLB: stomion measured from a calibrated close-up (eye 0.130, lip line ~0.062 in head space).
	var mouth_y: float = eye_y - (0.485 if is_glb else 0.62) * d
	var chin_y: float = eye_y - 1.0 * d
	# Scan head mesh vertices for the face surface depth at mouth / chin / brow heights.
	var best_mouth := 1e9
	var best_chin := 1e9
	var best_brow := 1e9
	var face_half_w := 0.0
	var mouth_uv := Vector2(-1, -1)
	var mouth_mat: Material = null
	var ref_inv: Transform3D = _xf_to_root(_head).affine_inverse()
	var stack: Array[Node] = [_head]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c: Node in n.get_children():
			stack.append(c)
		if not (n is MeshInstance3D) or (n as MeshInstance3D).mesh == null:
			continue
		var mi := n as MeshInstance3D
		var xf: Transform3D = ref_inv * _xf_to_root(mi)
		for s in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
				continue
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var uvs: Variant = arr[Mesh.ARRAY_TEX_UV]
			for vi in verts.size():
				var v: Vector3 = xf * verts[vi]
				if absf(v.y - mouth_y) < 0.012:
					face_half_w = maxf(face_half_w, absf(v.x)) if v.z < 0.0 else face_half_w
					if absf(v.x) < 0.015 and v.z < best_mouth:
						best_mouth = v.z
						if uvs is PackedVector2Array and vi < (uvs as PackedVector2Array).size():
							mouth_uv = (uvs as PackedVector2Array)[vi]
							mouth_mat = mi.get_active_material(s)
				if absf(v.y - chin_y) < 0.015 and absf(v.x) < 0.02 and v.z < best_chin:
					best_chin = v.z
				if absf(v.y - (eye_y + 0.03)) < 0.01 and absf(v.x - 0.035) < 0.015 and v.z < best_brow:
					best_brow = v.z
	var mouth_z: float = best_mouth if best_mouth < 1e8 else -0.095
	var chin_z: float = best_chin if best_chin < 1e8 else mouth_z + 0.01
	var brow_z: float = best_brow if best_brow < 1e8 else mouth_z + 0.005
	_face = {
		"eye_y": eye_y, "crown_y": crown_y, "mouth_y": mouth_y, "chin_y": chin_y,
		"mouth_z": mouth_z, "chin_z": chin_z, "brow_z": brow_z, "front_z": minf(mouth_z, brow_z),
		"mouth_w": clampf(face_half_w * 0.62, 0.035, 0.06) if face_half_w > 0.0 else 0.048,
		"brow_l": Vector3(-0.034, eye_y + 0.032, brow_z - 0.004),
		"brow_r": Vector3(0.034, eye_y + 0.032, brow_z - 0.004),
	}
	_skin_color = _sample_skin(mouth_mat, mouth_uv)


func _sample_skin(mat: Material, uv: Vector2) -> Color:
	if mat is StandardMaterial3D:
		var sm := mat as StandardMaterial3D
		var col: Color = sm.albedo_color
		if sm.albedo_texture != null and uv.x >= 0.0:
			var img: Image = sm.albedo_texture.get_image()
			if img != null:
				if img.is_compressed():
					img = img.duplicate() as Image
					if img.decompress() != OK:
						return col * C_SKIN
				var px := Vector2i(clampi(int(uv.x * img.get_width()), 0, img.get_width() - 1),
						clampi(int(uv.y * img.get_height()), 0, img.get_height() - 1))
				# average a small neighbourhood (texture may have lip paint right at the centre)
				var acc := Color(0, 0, 0, 0)
				var cnt := 0
				for dy in range(-6, 7, 3):
					for dx in range(-6, 7, 3):
						var p := Vector2i(clampi(px.x + dx, 0, img.get_width() - 1), clampi(px.y + dy, 0, img.get_height() - 1))
						acc += img.get_pixelv(p)
						cnt += 1
				var c: Color = acc / float(maxi(1, cnt))
				return Color(c.r * col.r, c.g * col.g, c.b * col.b, 1.0)
		return col if col != Color.WHITE else C_SKIN
	return C_SKIN


## GLB path: bake two blend shapes into a private copy of the head mesh so the real textured
## chin/lower lip drop (jaw_open) and the eyebrow cards + brow skin lift (brow_up). A thin dark
## mouth cavity sits just behind the lip line and is revealed as the jaw drops.
func _build_blendshape_face() -> bool:
	var hm := _head.find_child("HeadMesh", true, false) as MeshInstance3D
	if hm == null or not (hm.mesh is ArrayMesh):
		return false
	var src := hm.mesh as ArrayMesh
	if src.get_blend_shape_count() > 0:
		return false
	var to_head: Transform3D = _xf_to_root(_head).affine_inverse() * _xf_to_root(hm)
	var to_mesh: Transform3D = to_head.affine_inverse()
	var eye_y: float = _face["eye_y"]
	var mouth_y: float = _face["mouth_y"]
	var hinge := Vector3(0.0, eye_y - 0.03, 0.005)  # ~temporomandibular joint
	var jaw_b := Basis(Vector3.RIGHT, deg_to_rad(-JAW_BS_DEG))
	var dst := ArrayMesh.new()
	dst.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_NORMALIZED
	dst.add_blend_shape(&"jaw_open")
	dst.add_blend_shape(&"brow_up")
	for s in src.get_surface_count():
		var arr: Array = src.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var has_n: bool = arr[Mesh.ARRAY_NORMAL] != null
		var has_t: bool = arr[Mesh.ARRAY_TANGENT] != null
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if has_n else PackedVector3Array()
		var tans: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT] if has_t else PackedFloat32Array()
		var mat: Material = src.surface_get_material(s)
		var sname: String = (mat.resource_name if mat else "") + " " + src.surface_get_name(s)
		var is_brow_card: bool = sname.to_lower().contains("eyebrow")
		var jv := verts.duplicate()
		var jn := norms.duplicate()
		var jt := tans.duplicate()
		var bv := verts.duplicate()
		for i in verts.size():
			var v: Vector3 = to_head * verts[i]
			# --- jaw weight: below the lip line (line descends beyond the mouth corners), face front, above neck
			var ax: float = absf(v.x)
			var lat: float = maxf(0.0, ax - 0.024)
			var yt: float = mouth_y - lat * 1.2
			var soft: float = 0.006 + lat * 0.6
			var wj: float = (1.0 - smoothstep(yt - soft, yt + 0.0005, v.y)) \
					* (1.0 - smoothstep(-0.01, 0.04, v.z)) * smoothstep(-0.02, 0.012, v.y)
			if wj > 0.0:
				var vj: Vector3 = v.lerp(hinge + jaw_b * (v - hinge), wj)
				jv[i] = to_mesh * vj
				if has_n:
					var nh: Vector3 = to_head.basis * norms[i]
					jn[i] = (to_mesh.basis * nh.lerp(jaw_b * nh, wj)).normalized()
				if has_t:
					var th: Vector3 = to_head.basis * Vector3(tans[i * 4], tans[i * 4 + 1], tans[i * 4 + 2])
					var tt: Vector3 = (to_mesh.basis * th.lerp(jaw_b * th, wj)).normalized()
					jt[i * 4] = tt.x
					jt[i * 4 + 1] = tt.y
					jt[i * 4 + 2] = tt.z
			# --- brow weight: eyebrow cards fully, brow/forehead skin with falloff
			var wb: float = 1.0 if is_brow_card else \
					smoothstep(eye_y + 0.006, eye_y + 0.016, v.y) * (1.0 - smoothstep(eye_y + 0.035, eye_y + 0.07, v.y)) \
					* (1.0 - smoothstep(-0.075, -0.05, v.z)) * (1.0 - smoothstep(0.05, 0.075, ax))
			if wb > 0.0:
				bv[i] = to_mesh * (v + Vector3(0.0, BROW_BS_UP * wb, 0.0))
		var bs_j: Array = []
		bs_j.resize(Mesh.ARRAY_MAX)
		bs_j[Mesh.ARRAY_VERTEX] = jv
		var bs_b: Array = []
		bs_b.resize(Mesh.ARRAY_MAX)
		bs_b[Mesh.ARRAY_VERTEX] = bv
		if has_n:
			bs_j[Mesh.ARRAY_NORMAL] = jn
			bs_b[Mesh.ARRAY_NORMAL] = norms
		if has_t:
			bs_j[Mesh.ARRAY_TANGENT] = jt
			bs_b[Mesh.ARRAY_TANGENT] = tans
		dst.add_surface_from_arrays(src.surface_get_primitive_type(s), arr, [bs_j, bs_b])
		dst.surface_set_material(dst.get_surface_count() - 1, mat)
		dst.surface_set_name(dst.get_surface_count() - 1, src.surface_get_name(s))
	if dst.get_surface_count() != src.get_surface_count():
		return false
	hm.mesh = dst
	_face_mesh = hm
	# mouth cavity + teeth hint (revealed by the jaw drop)
	var rig := Node3D.new()
	rig.name = "FaceRig"
	_head.add_child(rig)
	var cav_mesh := SphereMesh.new()
	cav_mesh.radius = 0.5
	cav_mesh.height = 1.0
	cav_mesh.radial_segments = 20
	cav_mesh.rings = 10
	_mouth_cavity = _mi("MouthCavity", cav_mesh, _mouth_cavity_material(), Vector3.ZERO)
	_mouth_cavity.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(_mouth_cavity)
	var teeth_mesh := BoxMesh.new()
	teeth_mesh.size = Vector3(1, 1, 1)
	_teeth = _mi("UpperTeeth", teeth_mesh, _mat(C_TEETH.darkened(0.5), 0.6), Vector3.ZERO)
	rig.add_child(_teeth)
	_mouth_cavity.visible = false
	_teeth.visible = false
	return true


func _build_face_rig() -> void:
	_fit_face()
	if is_glb and _build_blendshape_face():
		return
	var rig := Node3D.new()
	rig.name = "FaceRig"
	_head.add_child(rig)
	var mouth_y: float = _face["mouth_y"]
	var mouth_z: float = _face["mouth_z"]
	var chin_y: float = _face["chin_y"]
	var w: float = _face["mouth_w"]
	# Mouth cavity: dark ellipsoid just proud of the face surface; scaled open by the envelope.
	var cav_mesh := SphereMesh.new()
	cav_mesh.radius = 0.5
	cav_mesh.height = 1.0
	cav_mesh.radial_segments = 16
	cav_mesh.rings = 8
	_mouth_cavity = _mi("MouthCavity", cav_mesh, _mat(C_MOUTH, 0.9), Vector3(0.0, mouth_y - 0.004, mouth_z - 0.002))
	rig.add_child(_mouth_cavity)
	var teeth_mesh := BoxMesh.new()
	teeth_mesh.size = Vector3(w * 0.7, 0.006, 0.004)
	_teeth = _mi("UpperTeeth", teeth_mesh, _mat(C_TEETH, 0.5), Vector3(0.0, mouth_y + 0.004, mouth_z - 0.006))
	rig.add_child(_teeth)
	# Jaw: hinge sits inside the head behind the mouth; the chin plate + lower lip swing down.
	_jaw_pivot = Node3D.new()
	_jaw_pivot.name = "JawPivot"
	_jaw_pivot.position = Vector3(0.0, mouth_y + 0.012, mouth_z + 0.075)
	rig.add_child(_jaw_pivot)
	var lip_mesh := CapsuleMesh.new()
	lip_mesh.radius = 0.0075
	lip_mesh.height = w * 1.05
	lip_mesh.radial_segments = 12
	lip_mesh.rings = 4
	var lip := _mi("LowerLip", lip_mesh, _mat(_skin_color.lerp(C_LIP, 0.45), 0.55),
			Vector3(0.0, mouth_y - 0.009, mouth_z - 0.001) - _jaw_pivot.position)
	lip.rotation = Vector3(0.0, 0.0, PI * 0.5)
	_jaw_pivot.add_child(lip)
	var chin_mesh := SphereMesh.new()
	chin_mesh.radius = 0.5
	chin_mesh.height = 1.0
	chin_mesh.radial_segments = 18
	chin_mesh.rings = 10
	var chin_h: float = maxf(0.02, (mouth_y - 0.012) - chin_y)
	var chin := _mi("ChinPlate", chin_mesh, _mat(_skin_color, 0.62),
			Vector3(0.0, chin_y + chin_h * 0.45, (float(_face["chin_z"]) + mouth_z) * 0.5 + 0.012) - _jaw_pivot.position)
	chin.scale = Vector3(w * 1.25, chin_h * 1.2, 0.035)
	_jaw_pivot.add_child(chin)
	# Upper lip line (static) so the opening has a top edge.
	var ulip := _mi("UpperLip", lip_mesh, _mat(_skin_color.lerp(C_LIP, 0.35), 0.55),
			Vector3(0.0, mouth_y + 0.006, mouth_z - 0.0015))
	ulip.rotation = Vector3(0.0, 0.0, PI * 0.5)
	ulip.scale = Vector3(0.8, 1.0, 0.8)
	rig.add_child(ulip)
	# Brows: pivots so they can raise / furrow.
	for right: bool in [false, true]:
		var piv := Node3D.new()
		piv.name = "BrowR" if right else "BrowL"
		piv.position = _face["brow_r"] if right else _face["brow_l"]
		rig.add_child(piv)
		var bm := CapsuleMesh.new()
		bm.radius = 0.0045
		bm.height = 0.034
		bm.radial_segments = 8
		bm.rings = 2
		var brow := _mi("Brow", bm, _mat(C_BROW, 0.9), Vector3.ZERO)
		brow.rotation = Vector3(0.0, (-1.0 if right else 1.0) * deg_to_rad(12.0), PI * 0.5 + (-1.0 if right else 1.0) * deg_to_rad(6.0))
		piv.add_child(brow)
		if right:
			_brow_r = piv
		else:
			_brow_l = piv


func _head_to_rig(p: Vector3) -> Vector3:
	return p  # rig has identity transform under the head pivot


# ============================================================================== props

func _build_props() -> void:
	var tb: AABB = _local_aabb(_torso, _torso, [_head, _arm_l, _arm_r])
	if tb.size.x < 0.1:
		tb = AABB(Vector3(-0.21, -0.05, -0.12), Vector3(0.42, 0.6, 0.24))
	var hip_y: float = tb.position.y + 0.07
	var half_w: float = tb.size.x * 0.5 - 0.02
	var front_z: float = tb.position.z
	var back_z: float = tb.end.z
	var cx: float = tb.get_center().x
	# Chalk bag clipped at the back of the belt (climber style).
	var bag := _build_chalk_bag()
	bag.position = Vector3(cx + 0.06, hip_y - 0.02, back_z + 0.045)
	_torso.add_child(bag)
	_props[&"chalk_bag"] = bag
	# Radio on a leather shoulder strap at the left hip.
	var strap := _build_strap(tb)
	_torso.add_child(strap)
	var radio := _build_radio()
	radio.position = Vector3(cx - half_w - 0.04, hip_y + 0.02, tb.get_center().z - 0.02)
	radio.rotation = Vector3(0.0, deg_to_rad(90.0), deg_to_rad(-4.0))
	_torso.add_child(radio)
	_props[&"radio"] = radio
	# Slide-Rule sidearm in a holster on the right hip.
	_holster_slot = Node3D.new()
	_holster_slot.name = "HolsterR"
	_holster_slot.position = Vector3(cx + half_w + 0.035, hip_y - 0.03, tb.get_center().z - 0.01)
	_torso.add_child(_holster_slot)
	var holster := _mi("Holster", _box(Vector3(0.05, 0.16, 0.11)), _mat(Color(0.30, 0.18, 0.10), 0.7), Vector3(0.0, -0.04, 0.0))
	_holster_slot.add_child(holster)
	var sr := build_slide_rule_sidearm()
	sr.rotation = Vector3(deg_to_rad(-90.0), 0.0, 0.0)  # barrel down in the holster
	sr.position = Vector3(0.0, 0.0, 0.0)
	_holster_slot.add_child(sr)
	_props[&"slide_rule"] = sr


func _build_chalk_bag() -> Node3D:
	var root := Node3D.new()
	root.name = "ChalkBag"
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.052
	cyl.bottom_radius = 0.058
	cyl.height = 0.12
	cyl.radial_segments = 18
	root.add_child(_mi("Bag", cyl, _mat(Color(0.20, 0.36, 0.30), 0.95), Vector3.ZERO))
	var rim := TorusMesh.new()
	rim.inner_radius = 0.046
	rim.outer_radius = 0.06
	rim.rings = 18
	rim.ring_segments = 8
	root.add_child(_mi("Rim", rim, _mat(Color(0.93, 0.93, 0.90), 0.9), Vector3(0, 0.06, 0)))
	var chalk := SphereMesh.new()
	chalk.radius = 0.045
	chalk.height = 0.03
	root.add_child(_mi("ChalkTop", chalk, _mat(Color(0.97, 0.97, 0.95), 1.0), Vector3(0, 0.058, 0)))
	for i in 3:
		var dust := SphereMesh.new()
		dust.radius = 0.018
		dust.height = 0.006
		var dm := _mi("Dust%d" % i, dust, _mat(Color(0.95, 0.95, 0.93), 1.0), Vector3(-0.03 + 0.03 * i, 0.02 - 0.03 * i, 0.054))
		dm.rotation = Vector3(PI * 0.5, 0, 0)
		root.add_child(dm)
	var cord := _mi("Drawcord", _box(Vector3(0.006, 0.05, 0.006)), _mat(Color(0.75, 0.12, 0.10), 0.8), Vector3(0.035, 0.04, -0.05))
	root.add_child(cord)
	var tag := Label3D.new()
	tag.text = "ΔCHALK"
	tag.font_size = 22
	tag.pixel_size = 0.0009
	tag.modulate = Color(0.95, 0.92, 0.80)
	tag.outline_size = 0
	tag.position = Vector3(0, -0.01, 0.059)
	tag.shaded = true
	root.add_child(tag)
	return root


func _mouth_cavity_material() -> ShaderMaterial:
	# Soft mouth interior: near-black throat in the middle, warm inner-lip tone toward the rim,
	# alpha feathered at the silhouette so the opening blends into the stretched lip skin.
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, specular_schlick_ggx;
uniform vec3 throat : source_color = vec3(0.035, 0.012, 0.012);
uniform vec3 inner_lip : source_color = vec3(0.42, 0.17, 0.16);
void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float core = smoothstep(0.25, 0.85, facing);
	ALBEDO = mix(inner_lip, throat, core);
	ROUGHNESS = mix(0.45, 0.95, core);
	SPECULAR = 0.3;
	ALPHA = smoothstep(0.02, 0.4, facing);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


func _build_strap(tb: AABB) -> Node3D:
	var root := Node3D.new()
	root.name = "RadioStrap"
	var a := Vector3(tb.end.x - 0.07, tb.end.y - 0.05, tb.position.z)  # shoulder front (below the collar)
	var b := Vector3(tb.position.x + 0.01, tb.position.y + 0.12, tb.position.z)  # opposite hip front
	# Sample the chest surface so the strap lies on the body instead of floating as a plank.
	var pts: PackedVector3Array = _torso_front_points()
	var n_seg := 16
	var path: Array[Vector3] = []
	var dir2 := Vector2(b.x - a.x, b.y - a.y)
	var perp := Vector2(-dir2.y, dir2.x).normalized()
	for i in n_seg + 1:
		var t: float = float(i) / float(n_seg)
		var p := a.lerp(b, t)
		var bow: float = 0.025 * sin(PI * t)  # gentle sag across the chest
		p.x += perp.x * bow
		p.y += perp.y * bow
		var z: float = _surface_z(pts, p.x, p.y, tb.position.z)
		p.z = z - 0.004
		path.append(p)
	# light smoothing of the sampled z so the strap curves rather than kinks
	for _k in 2:
		for i in range(1, path.size() - 1):
			var zs: float = (path[i - 1].z + path[i].z * 2.0 + path[i + 1].z) * 0.25
			path[i] = Vector3(path[i].x, path[i].y, minf(zs, path[i].z + 0.002))
	# tuck the top end back over the shoulder (into the shirt) so it never floats in front of the collar
	var wrap: Array[Vector3] = []
	for f: float in [0.35, 0.7, 1.0]:
		wrap.push_front(Vector3(path[0].x, path[0].y + 0.018 * sqrt(f), path[0].z + 0.075 * f))
	var n_wrap: int = wrap.size()
	path = wrap + path
	n_seg = path.size() - 1
	var leather := _mat(Color(0.17, 0.095, 0.05), 0.55)
	var edge := _mat(Color(0.11, 0.06, 0.03), 0.6)
	for i in n_seg:
		var p0: Vector3 = path[i]
		var p1: Vector3 = path[i + 1]
		var y: Vector3 = (p1 - p0).normalized()
		var ref := Vector3(0, 0, 1) if absf(y.z) < 0.7 else Vector3(0, 1, 0)
		var x: Vector3 = y.cross(ref).normalized()
		var z: Vector3 = x.cross(y).normalized()
		var seg_len: float = p0.distance_to(p1) + 0.003
		var seg := _mi("Strap%d" % i, _box(Vector3(0.024, seg_len, 0.0035)), leather, (p0 + p1) * 0.5)
		seg.basis = Basis(x, y, z)
		root.add_child(seg)
		# stitched edges read as a real strap on close-ups
		for sx: float in [-0.0115, 0.0115]:
			var st := _mi("StrapEdge%d" % i, _box(Vector3(0.0018, seg_len, 0.0038)), edge, (p0 + p1) * 0.5 + x * sx)
			st.basis = Basis(x, y, z)
			root.add_child(st)
	# small brass buckle about a third of the way down
	var bi: int = n_wrap + int(16 * 0.32)
	var q0: Vector3 = path[bi]
	var q1: Vector3 = path[bi + 1]
	var by: Vector3 = (q1 - q0).normalized()
	var bx: Vector3 = by.cross(Vector3(0, 0, 1)).normalized()
	var bz: Vector3 = bx.cross(by).normalized()
	var brass := _mat(Color(0.72, 0.56, 0.26), 0.3, 0.9)
	var buckle := Node3D.new()
	buckle.name = "Buckle"
	buckle.transform = Transform3D(Basis(bx, by, bz), (q0 + q1) * 0.5 - bz * 0.0)
	root.add_child(buckle)
	for sy: float in [-0.011, 0.011]:
		buckle.add_child(_mi("BuckleBar", _box(Vector3(0.032, 0.003, 0.004)), brass, Vector3(0, sy, -0.003)))
	for sx: float in [-0.0145, 0.0145]:
		buckle.add_child(_mi("BuckleSide", _box(Vector3(0.003, 0.025, 0.004)), brass, Vector3(sx, 0, -0.003)))
	buckle.add_child(_mi("BuckleTongue", _box(Vector3(0.0025, 0.013, 0.003)), brass, Vector3(0, 0.004, -0.0045)))
	buckle.add_child(_mi("StrapKeeper", _box(Vector3(0.028, 0.006, 0.0045)), leather, Vector3(0, -0.02, -0.002)))
	return root


func _torso_front_points() -> PackedVector3Array:
	var out := PackedVector3Array()
	if _torso == null:
		return out
	var ref_inv: Transform3D = _xf_to_root(_torso).affine_inverse()
	var exclude: Array = [_head, _arm_l, _arm_r]
	var stack: Array[Node] = [_torso]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if exclude.has(n):
			continue
		for c: Node in n.get_children():
			stack.append(c)
		if not (n is MeshInstance3D) or (n as MeshInstance3D).mesh == null:
			continue
		var mi := n as MeshInstance3D
		if not (mi.mesh is ArrayMesh):
			continue
		var xf: Transform3D = ref_inv * _xf_to_root(mi)
		for s in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(s)
			if arr.is_empty() or arr[Mesh.ARRAY_VERTEX] == null:
				continue
			for v: Vector3 in (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array):
				out.append(xf * v)
	return out


func _surface_top_y(pts: PackedVector3Array, x: float, z: float, fallback: float) -> float:
	var best := -1e9
	for p: Vector3 in pts:
		if absf(p.x - x) < 0.015 and absf(p.z - z) < 0.015 and p.y > best:
			best = p.y
	return best if best > -1e8 else fallback


func _surface_z(pts: PackedVector3Array, x: float, y: float, fallback: float) -> float:
	var best := 1e9
	for r: float in [0.015, 0.03]:
		for p: Vector3 in pts:
			if absf(p.x - x) < r and absf(p.y - y) < r and p.z < best:
				best = p.z
		if best < 1e8:
			return best
	return fallback


func _build_radio() -> Node3D:
	return build_radio_1035()


## Witt's vintage 103.5 radio (oxblood body, ivory face, chrome grille, dial, antenna). Static so the
## CutsceneDirector reuses it for the table radio. Local space: face toward -Z, +Y up, centred on the body.
static func build_radio_1035() -> Node3D:
	var root := Node3D.new()
	root.name = "Radio1035"
	var body_c := Color(0.45, 0.12, 0.10)  # oxblood leatherette
	root.add_child(_smi("Body", _sbox(Vector3(0.22, 0.14, 0.075)), _smat(body_c, 0.75), Vector3.ZERO))
	root.add_child(_smi("FacePlate", _sbox(Vector3(0.205, 0.12, 0.006)), _smat(C_IVORY, 0.45), Vector3(0, 0, -0.039)))
	root.add_child(_smi("GrilleCloth", _sbox(Vector3(0.11, 0.095, 0.004)), _smat(Color(0.25, 0.22, 0.18), 0.95), Vector3(-0.042, 0, -0.0425)))
	for i in 7:
		root.add_child(_smi("GrilleBar%d" % i, _sbox(Vector3(0.112, 0.004, 0.004)), _smat(Color(0.82, 0.82, 0.80), 0.25, 0.9),
				Vector3(-0.042, -0.042 + i * 0.014, -0.0455)))
	var dial := CylinderMesh.new()
	dial.top_radius = 0.034
	dial.bottom_radius = 0.034
	dial.height = 0.006
	dial.radial_segments = 24
	var dm := _smi("Dial", dial, _smat(Color(0.95, 0.78, 0.40), 0.4), Vector3(0.058, 0.01, -0.043))
	dm.rotation = Vector3(PI * 0.5, 0, 0)
	var dmat := dm.material_override as StandardMaterial3D
	dmat.emission_enabled = true
	dmat.emission = Color(1.0, 0.65, 0.25)
	dmat.emission_energy_multiplier = 0.35
	root.add_child(dm)
	var needle := _smi("Needle", _sbox(Vector3(0.002, 0.05, 0.002)), _smat(Color(0.8, 0.1, 0.05), 0.5), Vector3(0.062, 0.012, -0.0475))
	needle.rotation = Vector3(0, 0, deg_to_rad(-25.0))
	root.add_child(needle)
	var lbl := Label3D.new()
	lbl.name = "FreqLabel"
	lbl.text = "103.5"
	lbl.font_size = 40
	lbl.pixel_size = 0.0007
	lbl.outline_size = 0
	lbl.modulate = Color(0.15, 0.08, 0.04)
	lbl.position = Vector3(0.058, -0.04, -0.0428)
	lbl.rotation = Vector3(0, PI, 0)
	lbl.shaded = true
	root.add_child(lbl)
	var fm := Label3D.new()
	fm.text = "FM"
	fm.font_size = 24
	fm.pixel_size = 0.0007
	fm.outline_size = 0
	fm.modulate = Color(0.45, 0.12, 0.08)
	fm.position = Vector3(0.058, 0.032, -0.0428)
	fm.rotation = Vector3(0, PI, 0)
	fm.shaded = true
	root.add_child(fm)
	for i in 2:
		var knob := CylinderMesh.new()
		knob.top_radius = 0.012
		knob.bottom_radius = 0.014
		knob.height = 0.016
		knob.radial_segments = 14
		var km := _smi("Knob%d" % i, knob, _smat(Color(0.12, 0.10, 0.09), 0.4), Vector3(0.112, 0.03 - i * 0.055, -0.01))
		km.rotation = Vector3(0, 0, PI * 0.5)
		root.add_child(km)
	# carry handle
	for sx: float in [-0.08, 0.08]:
		root.add_child(_smi("HandlePost", _sbox(Vector3(0.012, 0.03, 0.02)), _smat(Color(0.8, 0.8, 0.78), 0.25, 0.9), Vector3(sx, 0.083, 0)))
	root.add_child(_smi("Handle", _sbox(Vector3(0.18, 0.014, 0.024)), _smat(Color(0.20, 0.12, 0.08), 0.6), Vector3(0, 0.1, 0)))
	var ant := CylinderMesh.new()
	ant.top_radius = 0.0018
	ant.bottom_radius = 0.003
	ant.height = 0.34
	ant.radial_segments = 6
	var am := _smi("Antenna", ant, _smat(Color(0.85, 0.85, 0.83), 0.2, 1.0), Vector3(0.095, 0.23, 0.02))
	am.rotation = Vector3(0, 0, deg_to_rad(-18.0))
	root.add_child(am)
	var tip := SphereMesh.new()
	tip.radius = 0.006
	tip.height = 0.012
	root.add_child(_smi("AntennaTip", tip, _smat(Color(0.85, 0.85, 0.83), 0.2, 1.0), Vector3(0.148, 0.392, 0.02)))
	return root


## Slide-Rule sidearm: chunky brass + hardwood pistol built around a working slide rule. Local
## space: -Z = muzzle, +Y up, grip hangs down at the rear (origin at the grip top).
static func build_slide_rule_sidearm() -> Node3D:
	var root := Node3D.new()
	root.name = "SlideRuleSidearm"
	var s := 1.25  # chunky, readable silhouette
	var wood := _smat(C_WOOD, 0.55)
	var wood_l := _smat(C_WOOD_LIGHT, 0.5)
	var brass := _smat(C_BRASS, 0.32, 0.9)
	var ink := _smat(Color(0.1, 0.08, 0.06), 0.8)
	var len_z := 0.27 * s
	var zc := -len_z * 0.5 + 0.03 * s
	# rule body: stator / slide / stator
	root.add_child(_smi("StatorTop", _sbox(Vector3(0.032, 0.014, len_z) * Vector3(s, s, 1)), wood_l, Vector3(0, 0.03 * s, zc)))
	root.add_child(_smi("Slide", _sbox(Vector3(0.03, 0.012, len_z * 1.06) * Vector3(s, s, 1)), _smat(C_IVORY, 0.45), Vector3(0, 0.017 * s, zc - 0.01 * s)))
	root.add_child(_smi("StatorBot", _sbox(Vector3(0.032, 0.014, len_z) * Vector3(s, s, 1)), wood_l, Vector3(0, 0.004 * s, zc)))
	# engraved scales (both sides)
	for side: float in [-1.0, 1.0]:
		for i in 22:
			var z: float = zc - len_z * 0.45 + float(i) * len_z * 0.9 / 21.0
			var tall: bool = i % 5 == 0
			root.add_child(_smi("Tick", _sbox(Vector3(0.001, (0.009 if tall else 0.005) * s, 0.0016)), ink,
					Vector3(side * 0.0165 * s, 0.032 * s, z)))
			root.add_child(_smi("TickS", _sbox(Vector3(0.001, (0.007 if tall else 0.004) * s, 0.0016)), ink,
					Vector3(side * 0.0155 * s, 0.017 * s, z + 0.004)))
	# brass end brackets
	for z2: float in [zc - len_z * 0.5, zc + len_z * 0.5]:
		root.add_child(_smi("Bracket", _sbox(Vector3(0.04, 0.046, 0.012) * s), brass, Vector3(0, 0.017 * s, z2)))
	# cursor (glass + red hairline)
	var glass := _smat(Color(0.85, 0.95, 1.0, 0.35), 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	root.add_child(_smi("Cursor", _sbox(Vector3(0.042, 0.05, 0.022) * s), glass, Vector3(0, 0.017 * s, zc - 0.03 * s)))
	root.add_child(_smi("Hairline", _sbox(Vector3(0.0425 * s, 0.05 * s, 0.0012)), _smat(Color(0.85, 0.05, 0.05), 0.5), Vector3(0, 0.017 * s, zc - 0.03 * s)))
	root.add_child(_smi("CursorFrame", _sbox(Vector3(0.044, 0.008, 0.024) * s), brass, Vector3(0, 0.044 * s, zc - 0.03 * s)))
	# muzzle: brass tube with flared crown under the rule
	var barrel := CylinderMesh.new()
	barrel.top_radius = 0.011 * s
	barrel.bottom_radius = 0.011 * s
	barrel.height = len_z * 0.9
	barrel.radial_segments = 14
	var bm := _smi("Barrel", barrel, brass, Vector3(0, -0.012 * s, zc - 0.01 * s))
	bm.rotation = Vector3(PI * 0.5, 0, 0)
	root.add_child(bm)
	var crown := CylinderMesh.new()
	crown.top_radius = 0.014 * s
	crown.bottom_radius = 0.018 * s
	crown.height = 0.022 * s
	crown.radial_segments = 14
	var cm := _smi("Crown", crown, brass, Vector3(0, -0.012 * s, zc - len_z * 0.47))
	cm.rotation = Vector3(-PI * 0.5, 0, 0)
	root.add_child(cm)
	# side gear dial (calculator wheel)
	var gear := CylinderMesh.new()
	gear.top_radius = 0.02 * s
	gear.bottom_radius = 0.02 * s
	gear.height = 0.008 * s
	gear.radial_segments = 12
	var gm := _smi("GearDial", gear, brass, Vector3(0.022 * s, 0.0, zc + len_z * 0.3))
	gm.rotation = Vector3(0, 0, PI * 0.5)
	root.add_child(gm)
	# grip (hardwood, raked back) + brass pommel
	var grip := _smi("Grip", _sbox(Vector3(0.03, 0.11, 0.045) * s), wood, Vector3(0, -0.055 * s, zc + len_z * 0.36))
	grip.rotation = Vector3(deg_to_rad(-16.0), 0, 0)
	root.add_child(grip)
	var pommel := _smi("Pommel", _sbox(Vector3(0.034, 0.012, 0.05) * s), brass, Vector3(0, -0.11 * s, zc + len_z * 0.36 + 0.016 * s))
	pommel.rotation = Vector3(deg_to_rad(-16.0), 0, 0)
	root.add_child(pommel)
	# trigger guard + trigger
	var guard := TorusMesh.new()
	guard.inner_radius = 0.017 * s
	guard.outer_radius = 0.022 * s
	guard.rings = 16
	guard.ring_segments = 6
	var gdm := _smi("TriggerGuard", guard, brass, Vector3(0, -0.032 * s, zc + len_z * 0.2))
	gdm.rotation = Vector3(0, 0, PI * 0.5)
	root.add_child(gdm)
	root.add_child(_smi("Trigger", _sbox(Vector3(0.006, 0.022, 0.006) * s), brass, Vector3(0, -0.03 * s, zc + len_z * 0.19)))
	return root


# ============================================================================== procedural fallback

## Salvaged + upgraded from the old ProfessorWittNPC builder: same pivot layout as the GLB
## (TorsoPivot / HeadPivot / ArmLPivot / ArmRPivot, Socket_Eye / Socket_Head), -Z forward, feet at Y=0.
func _build_procedural_fallback() -> Node3D:
	var root := Node3D.new()
	root.name = "WittProceduralFallback"
	var mat_skin := _mat(Color(0.77, 0.58, 0.50), 0.62)
	var mat_hair := _mat(Color(0.78, 0.77, 0.74), 0.7)  # silver
	var mat_coat := _mat(Color(0.36, 0.27, 0.19), 0.85)  # tweed brown
	var mat_shirt := _mat(Color(0.82, 0.84, 0.86), 0.8)
	var mat_tie := _mat(Color(0.55, 0.42, 0.12), 0.6)
	var mat_slacks := _mat(Color(0.20, 0.21, 0.24), 0.84)
	var mat_shoes := _mat(Color(0.14, 0.09, 0.07), 0.4)
	var mat_patch := _mat(Color(0.30, 0.20, 0.14), 0.9)
	var mat_glass := _mat(Color(0.75, 0.62, 0.30), 0.3, 0.9)
	var legs := Node3D.new()
	legs.name = "LegsMesh"
	root.add_child(legs)
	for sx: float in [-0.105, 0.105]:
		var leg := CylinderMesh.new()
		leg.top_radius = 0.085
		leg.bottom_radius = 0.066
		leg.height = 0.9
		leg.radial_segments = 14
		legs.add_child(_mi("Leg", leg, mat_slacks, Vector3(sx, 0.52, 0.0)))
		legs.add_child(_mi("Shoe", _box(Vector3(0.11, 0.085, 0.27)), mat_shoes, Vector3(sx, 0.0425, -0.04)))
	legs.add_child(_mi("Pelvis", _box(Vector3(0.35, 0.16, 0.21)), mat_slacks, Vector3(0.0, 0.92, 0.0)))
	var torso := Node3D.new()
	torso.name = "TorsoPivot"
	torso.position = Vector3(0.0, 0.96, 0.0)
	root.add_child(torso)
	torso.add_child(_mi("Belt", _box(Vector3(0.365, 0.042, 0.225)), _mat(Color(0.15, 0.12, 0.11), 0.5), Vector3(0, 0.02, 0)))
	torso.add_child(_mi("Shirt", _box(Vector3(0.36, 0.48, 0.2)), mat_shirt, Vector3(0, 0.27, 0.005)))
	torso.add_child(_mi("Tie", _box(Vector3(0.06, 0.36, 0.02)), mat_tie, Vector3(0, 0.29, -0.105)))
	for sx: float in [-0.12, 0.12]:  # open tweed jacket panels
		torso.add_child(_mi("CoatPanel", _box(Vector3(0.15, 0.6, 0.24)), mat_coat, Vector3(sx, 0.24, 0.01)))
	torso.add_child(_mi("CoatBack", _box(Vector3(0.42, 0.6, 0.05)), mat_coat, Vector3(0, 0.24, 0.11)))
	var collar := CylinderMesh.new()
	collar.top_radius = 0.085
	collar.bottom_radius = 0.1
	collar.height = 0.065
	torso.add_child(_mi("Collar", collar, mat_shirt, Vector3(0, 0.52, 0)))
	var head := Node3D.new()
	head.name = "HeadPivot"
	head.position = Vector3(0.0, 0.56, 0.0)
	torso.add_child(head)
	var neck := CylinderMesh.new()
	neck.top_radius = 0.055
	neck.bottom_radius = 0.062
	neck.height = 0.11
	head.add_child(_mi("Neck", neck, mat_skin, Vector3(0, 0.01, 0)))
	var cran := SphereMesh.new()
	cran.radius = 0.105
	cran.height = 0.235
	cran.radial_segments = 22
	cran.rings = 14
	var cm := _mi("Cranium", cran, mat_skin, Vector3(0, 0.145, -0.006))
	cm.scale = Vector3(0.78, 1.0, 0.95)
	head.add_child(cm)
	var nose := _mi("Nose", _box(Vector3(0.022, 0.04, 0.03)), mat_skin, Vector3(0, 0.12, -0.105))
	head.add_child(nose)
	var hair := SphereMesh.new()
	hair.radius = 0.108
	hair.height = 0.17
	var hm := _mi("Hair", hair, mat_hair, Vector3(0, 0.18, 0.015))
	hm.scale = Vector3(0.8, 0.9, 0.95)
	head.add_child(hm)
	for sx: float in [-0.035, 0.035]:  # round brass spectacles
		var rim := TorusMesh.new()
		rim.inner_radius = 0.016
		rim.outer_radius = 0.019
		var rm := _mi("Spectacle", rim, mat_glass, Vector3(sx, 0.152, -0.098))
		rm.rotation = Vector3(PI * 0.5, 0, 0)
		head.add_child(rm)
	var eye := Marker3D.new()
	eye.name = "Socket_Eye"
	eye.position = Vector3(0.0, 0.151, -0.095)
	head.add_child(eye)
	var top := Marker3D.new()
	top.name = "Socket_Head"
	top.position = Vector3(0.0, 0.26, 0.0)
	head.add_child(top)
	for right: bool in [false, true]:
		var arm := Node3D.new()
		arm.name = "ArmRPivot" if right else "ArmLPivot"
		arm.position = Vector3(0.225 if right else -0.225, 0.485, 0.005)
		torso.add_child(arm)
		var sleeve := CylinderMesh.new()
		sleeve.top_radius = 0.058
		sleeve.bottom_radius = 0.046
		sleeve.height = 0.56
		arm.add_child(_mi("Sleeve", sleeve, mat_coat, Vector3(0, -0.28, 0)))
		arm.add_child(_mi("ElbowPatch", _box(Vector3(0.05, 0.08, 0.02)), mat_patch, Vector3(0, -0.3, 0.05)))
		arm.add_child(_mi("Hand", _box(Vector3(0.065, 0.12, 0.085)), mat_skin, Vector3(0, -0.61, -0.01)))
	return root


# ============================================================================== mesh helpers

func _mat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	return _smat(c, rough, metal)


func _mi(n: String, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	return _smi(n, mesh, mat, pos)


func _box(size: Vector3) -> BoxMesh:
	return _sbox(size)


static func _smat(c: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


static func _smi(n: String, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	return mi


static func _sbox(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b
