extends Node3D
## The Boilermaker Special: Purdue's truck-chassis steam-locomotive replica, built procedurally.
## No class_name: `const BoilermakerSpecial := preload("res://gameplay/match/BoilermakerSpecial.gd")`.
##
## Movement is a pure function of `distance_along` on a polyline path (set_path), so clients only need
## `distance_along`, `hp` and `state` (get_net_state/apply_net_state) to reproduce the exact transform.
## Model forward = -Z, ~9 m long, origin at ground level under the middle of the chassis.
## The train uses global coordinates (top_level) so it can be parented anywhere.

const MatchUtil := preload("res://gameplay/match/MatchUtil.gd")

signal damaged(amount: float, hp: float)
signal stalled_out()
signal repaired()
signal state_changed(state: StringName)

const LENGTH_M: float = 9.0
const RESAMPLE_STEP_M: float = 4.0
const HEADING_LOOK_M: float = 3.0
const CAB_LOCAL: Vector3 = Vector3(0.0, 1.0, 2.2)        ## interact point (rear of loco, at the cab steps)
const FRONT_LOCAL: Vector3 = Vector3(0.0, 1.5, -4.6)
const DRIVE_WHEEL_R: float = 0.78
const FRONT_WHEEL_R: float = 0.55
const HIT_LAYER: int = 0x04 | 0x10                        ## VEHICLES | DYNAMIC_PROPS
const WHISTLE_COOLDOWN: float = 8.0

const COL_BLACK := Color(0.025, 0.025, 0.03)
const COL_GOLD := Color(0.81, 0.66, 0.33)                 ## Boilermaker gold
const COL_OLD_GOLD := Color(0.81, 0.73, 0.57)             ## old gold trim
const COL_RED := Color(0.72, 0.06, 0.04)
const COL_LAMP := Color(1.0, 0.86, 0.55)

## Host-side hit proxy: weapons find apply_damage on the collider and we forward it to the train.
class TrainHitBody extends AnimatableBody3D:
	var train: Node = null

	func apply_damage(amount: float, dmg_type: StringName = &"kinetic", source: Node = null, hit_pos: Vector3 = Vector3.ZERO) -> void:
		if train != null and is_instance_valid(train):
			train.apply_damage(amount, dmg_type, source, hit_pos)

	func is_alive() -> bool:
		return train != null and is_instance_valid(train) and float(train.get("hp")) > 0.0


var world: Node = null
var max_hp: float = 1500.0
var hp: float = 1500.0
var invulnerable: bool = false
var distance_along: float = 0.0
var speed: float = 0.0                                     ## m/s (host sets; clients estimate)
var state: StringName = &"idle"                            ## idle|moving|waiting|blocked|stalled|arriving|boarding|departing|done

var _pts: PackedVector3Array = PackedVector3Array()
var _cum: PackedFloat32Array = PackedFloat32Array()
var _length: float = 0.0
var _net_target: float = -1.0                              ## client interpolation target (-1 = none yet)
var _t: float = 0.0
var _wheel_angle: float = 0.0
var _whistle_cd: float = 0.0
var _started_once: bool = false

var _model: Node3D = null
var _wheels: Array[Node3D] = []
var _wheel_radii: Array[float] = []
var _rods: Array[Node3D] = []
var _bell: Node3D = null
var _steam: Node3D = null
var _body: TrainHitBody = null
var _lamp_mat: StandardMaterial3D = null
var _mats: Dictionary = {}


func _init() -> void:
	top_level = true
	name = "BoilermakerSpecial"


func _ready() -> void:
	add_to_group(&"escort_target")
	add_to_group(&"boilermaker_special")
	_build_model()
	_build_body()
	_apply_transform()


# ---- path ---------------------------------------------------------------------------------
## Points are resampled every ~4 m and Y-snapped via MatchUtil.ground_y (deterministic per peer).
func set_path(points: Array, p_world: Node = null) -> void:
	if p_world != null:
		world = p_world
	var raw: Array[Vector3] = []
	for p: Variant in points:
		var v: Variant = _to_v3(p)
		if v is Vector3:
			if raw.is_empty() or (raw[raw.size() - 1] as Vector3).distance_to(v) > 0.05:
				raw.append(v)
	if raw.size() == 1:
		raw.append(raw[0] + Vector3(0, 0, -1.0))
	_pts = PackedVector3Array()
	if raw.size() >= 2:
		for i in range(raw.size() - 1):
			var a: Vector3 = raw[i]
			var b: Vector3 = raw[i + 1]
			var seg: float = Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
			var n: int = maxi(1, int(ceil(seg / RESAMPLE_STEP_M)))
			for k in range(n):
				_pts.append(_snap(a.lerp(b, float(k) / float(n))))
		_pts.append(_snap(raw[raw.size() - 1]))
	_cum = PackedFloat32Array()
	_length = 0.0
	for i in range(_pts.size()):
		if i > 0:
			_length += _pts[i - 1].distance_to(_pts[i])
		_cum.append(_length)
	distance_along = clampf(distance_along, 0.0, _length)
	_apply_transform()


func get_length() -> float:
	return _length


func get_path_points() -> PackedVector3Array:
	return _pts


func get_progress() -> float:
	return 0.0 if _length <= 0.001 else clampf(distance_along / _length, 0.0, 1.0)


## Host / snap: sets the distance and transform immediately.
func set_distance(d: float) -> void:
	distance_along = clampf(d, 0.0, _length)
	_net_target = distance_along
	_apply_transform()


## Advances along the path (host). Returns the metres actually moved.
func advance(meters: float) -> float:
	var before: float = distance_along
	set_distance(distance_along + meters)
	return distance_along - before


func sample_position(d: float) -> Vector3:
	if _pts.size() == 0:
		return global_position if is_inside_tree() else position
	if _pts.size() == 1 or d <= 0.0:
		return _pts[0]
	if d >= _length:
		return _pts[_pts.size() - 1]
	var lo: int = 0
	var hi: int = _cum.size() - 1
	while hi - lo > 1:
		var mid: int = (lo + hi) >> 1
		if _cum[mid] <= d:
			lo = mid
		else:
			hi = mid
	var seg: float = _cum[hi] - _cum[lo]
	var f: float = 0.0 if seg <= 0.0001 else (d - _cum[lo]) / seg
	return _pts[lo].lerp(_pts[hi], f)


## Point beyond the path end is extrapolated along the last segment (used for spawn focus/ambush).
func sample_position_ext(d: float) -> Vector3:
	if d <= _length or _pts.size() < 2:
		return sample_position(d)
	var last: Vector3 = _pts[_pts.size() - 1]
	var dir: Vector3 = (last - _pts[_pts.size() - 2]).normalized()
	return last + dir * (d - _length)


func sample_transform(d: float) -> Transform3D:
	var pos: Vector3 = sample_position(d)
	var a: Vector3 = sample_position(d - HEADING_LOOK_M)
	var b: Vector3 = sample_position(d + HEADING_LOOK_M)
	var dir: Vector3 = b - a
	if dir.length_squared() < 0.0001 and _pts.size() >= 2:
		dir = _pts[_pts.size() - 1] - _pts[_pts.size() - 2]
	if dir.length_squared() < 0.0001:
		dir = Vector3(0, 0, -1)
	var flat := Vector3(dir.x, 0.0, dir.z)
	var horiz: float = maxf(flat.length(), 0.001)
	var pitch: float = clampf(atan2(dir.y, horiz), -0.25, 0.25)
	var basis := Basis.looking_at(flat.normalized(), Vector3.UP)
	basis = basis * Basis(Vector3.RIGHT, pitch)
	return Transform3D(basis, pos)


func get_cab_position() -> Vector3:
	return _current_xform() * CAB_LOCAL


func get_front_position() -> Vector3:
	return _current_xform() * FRONT_LOCAL


func get_center() -> Vector3:
	return _current_xform().origin


func _current_xform() -> Transform3D:
	return global_transform if is_inside_tree() else transform


func _apply_transform() -> void:
	var xf: Transform3D = sample_transform(distance_along)
	if is_inside_tree():
		global_transform = xf
	else:
		transform = xf


# ---- health -------------------------------------------------------------------------------
func apply_damage(amount: float, _dmg_type: StringName = &"kinetic", source: Node = null, _hit_pos: Vector3 = Vector3.ZERO) -> void:
	if not MatchUtil.is_server_now() or invulnerable or hp <= 0.0:
		return
	if not is_finite(amount) or amount <= 0.0:
		return
	if source != null and is_instance_valid(source) and _is_friendly(source):
		return
	hp = maxf(0.0, hp - amount)
	damaged.emit(amount, hp)
	if hp <= 0.0:
		set_state(&"stalled")
		stalled_out.emit()


func _is_friendly(src: Node) -> bool:
	if src.is_in_group(&"player"):
		return true
	var owner_v: Variant = src.get("shooter")
	if owner_v is Node and is_instance_valid(owner_v) and (owner_v as Node).is_in_group(&"player"):
		return true
	var fac: Variant = src.get("is_player_faction")
	return fac is bool and bool(fac)


func repair_to(frac: float) -> void:
	hp = maxf(hp, max_hp * clampf(frac, 0.0, 1.0))
	if state == &"stalled":
		set_state(&"waiting")
	repaired.emit()


func is_stalled() -> bool:
	return hp <= 0.0 or state == &"stalled"


func is_alive() -> bool:
	return hp > 0.0


# ---- state & sounds -----------------------------------------------------------------------
func set_state(s: StringName) -> void:
	if s == state:
		return
	var prev: StringName = state
	state = s
	_on_state_sound(prev, s)
	state_changed.emit(s)


## Real SoundRegistry ids (audio/director/SoundRegistry.gd): train_horn (max 1 instance, 2 s cooldown)
## and bell_toll. There's no dedicated whistle, so the whistle is a pitched-up train_horn
## (one call per event; a second horn within 2 s would be dropped by the cooldown anyway).
## See docs/pve/requests/match_to_audio_train_sfx.md.
const SFX_HORN: StringName = &"train_horn"
const SFX_BELL: StringName = &"bell_toll"
const WHISTLE_OPTS: Dictionary = {"pitch": 1.45, "volume_db": -2.0}


func _on_state_sound(prev: StringName, s: StringName) -> void:
	var pos: Vector3 = get_front_position()
	match s:
		&"moving", &"arriving":
			if not _started_once:
				_started_once = true
				_sfx(SFX_HORN, pos)
				_whistle_cd = WHISTLE_COOLDOWN
			elif _whistle_cd <= 0.0 and prev != &"moving":
				_sfx(SFX_HORN, pos, WHISTLE_OPTS)
				_whistle_cd = WHISTLE_COOLDOWN
		&"stalled":
			_sfx(SFX_HORN, pos, {"pitch": 0.8})
		&"done", &"departing":
			_sfx(SFX_HORN, pos)
		&"boarding":
			_sfx(SFX_BELL, pos, {"pitch": 1.3, "volume_db": -4.0})


func whistle() -> void:
	_sfx(SFX_HORN, get_front_position(), WHISTLE_OPTS)


func _sfx(id: StringName, pos: Vector3, opts: Dictionary = {}) -> void:
	var ad: Node = MatchUtil.get_autoload("AudioDirector")
	if ad != null and ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", id, pos, opts)


## True when AudioDirector's script constant `const_name` (MUSIC_STATES / STINGERS) contains `id`.
static func audio_const_has(ad: Object, const_name: String, id: StringName) -> bool:
	if ad == null:
		return false
	var scr: Variant = ad.get_script()
	if not (scr is Script):
		return false
	var arr: Variant = (scr as Script).get_script_constant_map().get(const_name, null)
	return (arr is Array) and ((arr as Array).has(id) or (arr as Array).has(String(id)))


## Requests music without tripping AudioDirector's "unknown id" warnings. For each id in order it
## tries play_music(id) (if Audio ever adds it), then set_music_state(id) if it's a known music
## state, then play_stinger(id) if it's a known stinger. Returns the id that was used, or &"".
static func audio_request_music(ids: Array) -> StringName:
	var ml: MainLoop = Engine.get_main_loop()
	var ad: Node = null
	if ml is SceneTree:
		ad = (ml as SceneTree).root.get_node_or_null(^"AudioDirector")
	if ad == null:
		return &""
	for raw: Variant in ids:
		var id := StringName(str(raw))
		if ad.has_method(&"play_music"):
			var r: Variant = ad.call(&"play_music", id)
			if r == null or (r is bool and bool(r)):
				return id
		if ad.has_method(&"set_music_state") and audio_const_has(ad, "MUSIC_STATES", id):
			ad.call(&"set_music_state", id)
			return id
		if ad.has_method(&"play_stinger") and audio_const_has(ad, "STINGERS", id):
			ad.call(&"play_stinger", id)
			return id
	return &""


# ---- net ----------------------------------------------------------------------------------
func get_net_state() -> Dictionary:
	return {"d": distance_along, "hp": hp, "mhp": max_hp, "st": String(state), "v": speed}


## Clients: interpolate toward the host distance (first state snaps). `snap` forces it.
func apply_net_state(d: Dictionary, snap: bool = false) -> void:
	max_hp = float(d.get("mhp", max_hp))
	hp = float(d.get("hp", hp))
	speed = float(d.get("v", speed))
	var nd: float = clampf(float(d.get("d", distance_along)), 0.0, _length)
	if snap or _net_target < 0.0 or absf(nd - distance_along) > 25.0:
		set_distance(nd)
	_net_target = nd
	set_state(StringName(String(d.get("st", String(state)))))


# ---- per-frame visuals --------------------------------------------------------------------
func _process(delta: float) -> void:
	_t += delta
	_whistle_cd = maxf(0.0, _whistle_cd - delta)
	var prev_d: float = distance_along
	if not MatchUtil.is_server_now() and _net_target >= 0.0 and not is_equal_approx(_net_target, distance_along):
		var diff: float = _net_target - distance_along
		var rate: float = maxf(absf(speed) * 1.25, absf(diff) * 3.0) + 0.5
		distance_along = move_toward(distance_along, _net_target, rate * delta)
		_apply_transform()
	var moved: float = distance_along - prev_d
	_animate(delta, moved)


func _animate(delta: float, moved_client: float) -> void:
	if _model == null:
		return
	var moving: bool = speed > 0.05 or absf(moved_client) > 0.0005
	var v: float = speed if speed > 0.05 else (absf(moved_client) / maxf(delta, 0.0001))
	# wheel rotation: angle = distance / radius
	_wheel_angle += (v * delta)
	for i in range(_wheels.size()):
		var w: Node3D = _wheels[i]
		if is_instance_valid(w):
			w.rotation.x = -_wheel_angle / _wheel_radii[i]
	# side rods follow the crank pin on the drive wheels
	var crank: float = -_wheel_angle / DRIVE_WHEEL_R
	for r: Node3D in _rods:
		if is_instance_valid(r):
			var base: Vector3 = r.get_meta(&"base", r.position)
			r.position = base + Vector3(0.0, sin(crank) * 0.32, cos(crank) * 0.32)
	# slight bob/roll
	var amp: float = 0.03 if moving else 0.008
	_model.position.y = sin(_t * (7.0 if moving else 2.0)) * amp
	_model.rotation.z = sin(_t * 3.1) * (0.01 if moving else 0.002)
	if _bell != null:
		_bell.rotation.x = sin(_t * 4.0) * (0.35 if moving else 0.05)
	if _steam != null:
		_steam.set(&"speed_scale", 1.6 if moving else 0.6)
	if _lamp_mat != null:
		_lamp_mat.emission_energy_multiplier = 5.0 + sin(_t * 9.0) * 0.25


# ---- model --------------------------------------------------------------------------------
func _mat(key: StringName) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	match key:
		&"black":
			m.albedo_color = COL_BLACK
			m.metallic = 0.55
			m.roughness = 0.28
			m.clearcoat_enabled = true
			m.clearcoat = 0.6
		&"matte":
			m.albedo_color = Color(0.06, 0.06, 0.065)
			m.roughness = 0.8
		&"gold":
			m.albedo_color = COL_GOLD
			m.metallic = 0.95
			m.roughness = 0.22
		&"old_gold":
			m.albedo_color = COL_OLD_GOLD
			m.metallic = 0.7
			m.roughness = 0.35
		&"red":
			m.albedo_color = COL_RED
			m.metallic = 0.35
			m.roughness = 0.35
			m.clearcoat_enabled = true
		&"window":
			m.albedo_color = Color(0.1, 0.08, 0.05)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.7, 0.35)
			m.emission_energy_multiplier = 0.6
			m.roughness = 0.1
		&"lamp":
			m.albedo_color = COL_LAMP
			m.emission_enabled = true
			m.emission = COL_LAMP
			m.emission_energy_multiplier = 5.0
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			_lamp_mat = m
		&"steam":
			m.albedo_color = Color(0.95, 0.95, 0.97, 0.55)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.vertex_color_use_as_albedo = true
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mats[key] = m
	return m


func _part(parent: Node3D, mesh: Mesh, mat_key: StringName, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(mat_key)
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, mat_key: StringName, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _part(parent, b, mat_key, pos, rot)


func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float, mat_key: StringName, pos: Vector3, rot: Vector3 = Vector3.ZERO, segs: int = 24) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r_top
	c.bottom_radius = r_bot
	c.height = h
	c.radial_segments = segs
	c.rings = 1
	return _part(parent, c, mat_key, pos, rot)


func _torus(parent: Node3D, r_in: float, r_out: float, mat_key: StringName, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = r_in
	t.outer_radius = r_out
	t.rings = 32
	t.ring_segments = 8
	return _part(parent, t, mat_key, pos, rot)


func _sphere(parent: Node3D, r: float, mat_key: StringName, pos: Vector3, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 20
	s.rings = 10
	return _part(parent, s, mat_key, pos, Vector3.ZERO, scl)


func _build_model() -> void:
	if _model != null:
		return
	_model = Node3D.new()
	_model.name = "Model"
	add_child(_model)
	var m: Node3D = _model
	var along_z := Vector3(PI * 0.5, 0.0, 0.0)          # cylinder axis Y -> Z
	var axle := Vector3(0.0, 0.0, PI * 0.5)             # cylinder axis Y -> X

	# chassis & running boards
	_box(m, Vector3(1.9, 0.38, 8.4), &"black", Vector3(0, 0.95, 0.1))
	_box(m, Vector3(2.0, 0.06, 8.5), &"gold", Vector3(0, 1.16, 0.1))
	for sx: float in [-1.0, 1.0]:
		_box(m, Vector3(0.36, 0.06, 5.2), &"black", Vector3(sx * 1.18, 1.32, -1.3))   # running board
		_box(m, Vector3(0.04, 0.05, 5.2), &"old_gold", Vector3(sx * 1.37, 1.32, -1.3))
		# lettered skirt under the boiler
		_box(m, Vector3(0.05, 0.5, 5.0), &"black", Vector3(sx * 1.0, 1.6, -1.3))
		var lbl := Label3D.new()
		lbl.text = "BOILERMAKER SPECIAL"
		lbl.font_size = 72
		lbl.pixel_size = 0.0052
		lbl.outline_size = 10
		lbl.modulate = COL_GOLD
		lbl.outline_modulate = Color(0.12, 0.08, 0.02)
		lbl.double_sided = false
		lbl.position = Vector3(sx * 1.04, 1.6, -1.3)
		lbl.rotation = Vector3(0.0, sx * PI * 0.5, 0.0)
		m.add_child(lbl)

	# boiler, bands, smokebox
	_cyl(m, 0.82, 0.82, 4.6, &"black", Vector3(0, 2.05, -1.55), along_z, 32)
	for bz: float in [-3.55, -2.4, -1.25, -0.1]:
		_torus(m, 0.8, 0.88, &"gold", Vector3(0, 2.05, bz), along_z)
	_cyl(m, 0.88, 0.88, 0.6, &"matte", Vector3(0, 2.05, -4.05), along_z, 32)
	_cyl(m, 0.7, 0.7, 0.04, &"black", Vector3(0, 2.05, -4.37), along_z, 32)
	_torus(m, 0.66, 0.74, &"gold", Vector3(0, 2.05, -4.39), along_z)
	var front := Label3D.new()
	front.text = "PURDUE"
	front.font_size = 48
	front.pixel_size = 0.005
	front.outline_size = 8
	front.modulate = COL_GOLD
	front.double_sided = false
	front.position = Vector3(0, 1.85, -4.41)
	front.rotation = Vector3(0, PI, 0)
	m.add_child(front)

	# headlamp: housing, gold rim, emissive lens, real spot light
	_cyl(m, 0.3, 0.34, 0.55, &"black", Vector3(0, 3.1, -3.85), along_z)
	_torus(m, 0.27, 0.35, &"gold", Vector3(0, 3.1, -4.13), along_z)
	_sphere(m, 0.27, &"lamp", Vector3(0, 3.1, -4.1), Vector3(1, 1, 0.45))
	_box(m, Vector3(0.12, 0.35, 0.12), &"black", Vector3(0, 2.85, -3.85))
	var spot := SpotLight3D.new()
	spot.light_color = COL_LAMP
	spot.light_energy = 6.0
	spot.spot_range = 45.0
	spot.spot_angle = 24.0
	spot.shadow_enabled = false
	spot.position = Vector3(0, 3.1, -4.25)
	spot.rotation = Vector3(-0.08, 0, 0)
	m.add_child(spot)
	var glow := OmniLight3D.new()
	glow.light_color = COL_LAMP
	glow.light_energy = 1.2
	glow.omni_range = 4.0
	glow.position = Vector3(0, 3.1, -4.5)
	m.add_child(glow)

	# smokestack (flared), dome, sand dome, bell, whistle
	_cyl(m, 0.44, 0.26, 1.25, &"black", Vector3(0, 3.35, -3.0))
	_torus(m, 0.4, 0.48, &"gold", Vector3(0, 3.97, -3.0))
	_sphere(m, 0.4, &"gold", Vector3(0, 2.82, -1.0), Vector3(1, 0.75, 1))
	_cyl(m, 0.3, 0.36, 0.25, &"gold", Vector3(0, 2.86, -1.0))
	_sphere(m, 0.3, &"black", Vector3(0, 2.8, -0.1), Vector3(1, 0.7, 1))
	_box(m, Vector3(0.7, 0.08, 0.08), &"gold", Vector3(0, 3.05, -2.05))
	_box(m, Vector3(0.06, 0.38, 0.08), &"gold", Vector3(-0.32, 2.88, -2.05))
	_box(m, Vector3(0.06, 0.38, 0.08), &"gold", Vector3(0.32, 2.88, -2.05))
	_bell = Node3D.new()
	_bell.position = Vector3(0, 3.02, -2.05)
	m.add_child(_bell)
	_cyl(_bell, 0.1, 0.24, 0.36, &"gold", Vector3(0, -0.2, 0))
	_sphere(_bell, 0.06, &"gold", Vector3(0, -0.4, 0))
	_cyl(m, 0.05, 0.07, 0.4, &"gold", Vector3(0.25, 3.05, 0.55))

	# cowcatcher (red slats) & front buffer beam
	_box(m, Vector3(2.0, 0.3, 0.25), &"red", Vector3(0, 1.0, -4.35))
	_box(m, Vector3(2.04, 0.06, 0.28), &"gold", Vector3(0, 1.17, -4.35))
	for i in range(7):
		var x: float = -0.84 + float(i) * 0.28
		_box(m, Vector3(0.09, 0.85, 0.06), &"red", Vector3(x, 0.55, -4.7), Vector3(-0.75, 0, 0))

	# cab
	_box(m, Vector3(2.25, 2.0, 2.3), &"black", Vector3(0, 2.3, 2.0))
	_box(m, Vector3(2.6, 0.16, 2.8), &"black", Vector3(0, 3.38, 2.0))
	_box(m, Vector3(2.64, 0.06, 2.84), &"gold", Vector3(0, 3.28, 2.0))
	_box(m, Vector3(0.7, 0.55, 0.04), &"window", Vector3(-0.55, 2.75, 0.84))
	_box(m, Vector3(0.7, 0.55, 0.04), &"window", Vector3(0.55, 2.75, 0.84))
	for sx: float in [-1.0, 1.0]:
		_box(m, Vector3(0.04, 0.6, 0.9), &"window", Vector3(sx * 1.13, 2.75, 1.65))
		_box(m, Vector3(0.04, 0.08, 2.3), &"gold", Vector3(sx * 1.14, 2.35, 2.0))
		_box(m, Vector3(0.04, 0.08, 2.3), &"gold", Vector3(sx * 1.14, 1.45, 2.0))
		var num := Label3D.new()
		num.text = "1"
		num.font_size = 96
		num.pixel_size = 0.005
		num.outline_size = 10
		num.modulate = COL_GOLD
		num.double_sided = false
		num.position = Vector3(sx * 1.15, 1.9, 2.55)
		num.rotation = Vector3(0, sx * PI * 0.5, 0)
		m.add_child(num)
		# grab rails at the cab steps (the interact point)
		_cyl(m, 0.025, 0.025, 1.2, &"gold", Vector3(sx * 1.16, 2.0, 0.95))
		_box(m, Vector3(0.4, 0.05, 0.3), &"black", Vector3(sx * 1.15, 0.75, 1.1))
	# rear bunker/tender
	_box(m, Vector3(2.05, 1.0, 1.4), &"black", Vector3(0, 1.75, 3.65))
	_box(m, Vector3(2.09, 0.06, 1.44), &"gold", Vector3(0, 2.25, 3.65))
	_box(m, Vector3(2.0, 0.3, 0.25), &"red", Vector3(0, 1.0, 4.35))

	# wheels: front pony truck + two big red drive wheels per side, gold hubs and spokes
	var wheel_specs: Array = [[-2.85, FRONT_WHEEL_R], [0.85, DRIVE_WHEEL_R], [2.75, DRIVE_WHEEL_R]]
	for spec: Array in wheel_specs:
		var wz: float = float(spec[0])
		var wr: float = float(spec[1])
		for sx: float in [-1.0, 1.0]:
			var pivot := Node3D.new()
			pivot.position = Vector3(sx * 1.08, wr, wz)
			m.add_child(pivot)
			_cyl(pivot, wr, wr, 0.24, &"red", Vector3.ZERO, axle, 28)
			_torus(pivot, wr - 0.05, wr + 0.02, &"black", Vector3(0, 0, 0), axle)
			_cyl(pivot, 0.16, 0.16, 0.3, &"gold", Vector3.ZERO, axle, 16)
			for k in range(4):
				_box(pivot, Vector3(0.06, wr * 1.75, 0.07), &"gold", Vector3(sx * 0.13, 0, 0), Vector3(float(k) * PI * 0.25, 0, 0))
			_wheels.append(pivot)
			_wheel_radii.append(wr)
	for sx: float in [-1.0, 1.0]:
		var rod := _box(m, Vector3(0.06, 0.1, 1.95), &"gold", Vector3(sx * 1.24, DRIVE_WHEEL_R, 1.8))
		rod.set_meta(&"base", rod.position)
		_rods.append(rod)

	_build_steam(m)


func _build_steam(m: Node3D) -> void:
	var headless: bool = DisplayServer.get_name() == "headless"
	var mesh := SphereMesh.new()
	mesh.radius = 0.35
	mesh.height = 0.7
	mesh.radial_segments = 8
	mesh.rings = 4
	mesh.material = _mat(&"steam")
	var grad := Gradient.new()
	grad.set_color(0, Color(1, 1, 1, 0.7))
	grad.set_color(1, Color(0.85, 0.85, 0.9, 0.0))
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.4))
	curve.add_point(Vector2(1.0, 2.6))
	if headless:
		var cp := CPUParticles3D.new()
		cp.amount = 24
		cp.lifetime = 2.4
		cp.mesh = mesh
		cp.direction = Vector3.UP
		cp.spread = 14.0
		cp.initial_velocity_min = 2.0
		cp.initial_velocity_max = 3.4
		cp.gravity = Vector3(0, 0.5, 1.2)
		cp.scale_amount_curve = curve
		cp.color_ramp = grad
		_steam = cp
	else:
		var gp := GPUParticles3D.new()
		gp.amount = 40
		gp.lifetime = 2.4
		gp.draw_pass_1 = mesh
		var pm := ParticleProcessMaterial.new()
		pm.direction = Vector3.UP
		pm.spread = 14.0
		pm.initial_velocity_min = 2.0
		pm.initial_velocity_max = 3.4
		pm.gravity = Vector3(0, 0.5, 1.2)
		var ct := CurveTexture.new()
		ct.curve = curve
		pm.scale_curve = ct
		var gt := GradientTexture1D.new()
		gt.gradient = grad
		pm.color_ramp = gt
		gp.process_material = pm
		gp.visibility_aabb = AABB(Vector3(-6, -2, -6), Vector3(12, 14, 12))
		_steam = gp
	_steam.name = "Steam"
	_steam.position = Vector3(0, 4.05, -3.0)
	m.add_child(_steam)
	_steam.set(&"emitting", true)


func _build_body() -> void:
	if _body != null:
		return
	_body = TrainHitBody.new()
	_body.name = "HitBody"
	_body.train = self
	_body.sync_to_physics = false
	_body.collision_layer = HIT_LAYER
	_body.collision_mask = 0
	_body.add_to_group(&"escort_target_body")
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.3, 2.9, 8.9)
	cs.shape = shape
	cs.position = Vector3(0, 1.95, 0.0)
	_body.add_child(cs)
	add_child(_body)


func get_hit_body() -> Node:
	return _body


# ---- helpers ------------------------------------------------------------------------------
func _snap(p: Vector3) -> Vector3:
	if world == null or not is_instance_valid(world):
		return p
	return Vector3(p.x, MatchUtil.ground_y(world, Vector2(p.x, p.z), p.y), p.z)


static func _to_v3(p: Variant) -> Variant:
	if p is Vector3:
		return p
	if p is Vector2:
		return Vector3((p as Vector2).x, 0.0, (p as Vector2).y)
	if p is Array:
		var a: Array = p
		if a.size() >= 3:
			return Vector3(float(a[0]), float(a[1]), float(a[2]))
		if a.size() == 2:
			return Vector3(float(a[0]), 0.0, float(a[1]))
	if p is Dictionary:
		var d: Dictionary = p
		return Vector3(float(d.get("x", 0.0)), float(d.get("y", 0.0)), float(d.get("z", 0.0)))
	return null
