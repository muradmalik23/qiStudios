extends Node3D
## Third-person body + nameplate other players see (BOILER DOWN co-op).
##
## Fully procedural: primitive meshes + StandardMaterial3D, original art. Root origin is at the
## player's feet, body ~1.8 m tall, facing -Z. Render layer 1 only, no collision, no sound.
## PlayerController calls set_pose()/set_vitals() every frame; both are allocation-free in the
## steady state (strings are only rebuilt when the displayed number changes).

const LIFE_ALIVE := 0
const LIFE_DOWNED := 1
const LIFE_DEAD := 2

const PALETTE := [
	Color(207.0 / 255.0, 185.0 / 255.0, 145.0 / 255.0),  # 0 Purdue old gold #CFB991
	Color(0.18, 0.90, 1.0),      # 1 cyan
	Color(1.0, 0.24, 0.82),      # 2 magenta
	Color(0.61, 1.0, 0.18),      # 3 lime
	Color(1.0, 0.54, 0.12),      # 4 orange
]

const HIP_H := 0.95
const THIGH_LEN := 0.44
const SHIN_LEN := 0.44
const DOWN_TILT := 1.0          # torso lean-back while downed (rad)
const DEAD_HIDE_DELAY := 1.6    # seconds lying collapsed before the body disappears
const TRIM_ENERGY := 2.4
const VISOR_ENERGY := 4.0
const NAMEPLATE_RANGE := 160.0
const DETAIL_RANGE := 30.0           # hp/shield bars only within this distance
const BAR_W := 84
const BAR_H := 6
const PX := 0.0011              # nameplate pixel size (fixed_size => ~screen pixels at 1 m)
const DOWNED_RED := Color(1.0, 0.16, 0.12)
const REVIVE_GREEN := Color(0.25, 1.0, 0.45)

# ---- shared (per process) resources ----
static var _shared_ready := false
static var _mat_armor: StandardMaterial3D
static var _mat_armor_light: StandardMaterial3D
static var _mat_suit: StandardMaterial3D
static var _mat_gun: StandardMaterial3D
static var _mat_glove: StandardMaterial3D
static var _bar_tex: ImageTexture
static var _mesh_cache := {}
static var _factory: Script
static var _factory_world_args := 0
const WEAPON_FACTORY_PATH := "res://entities/weapons/viewmodels/ViewmodelFactory.gd"

var display_name := ""
var color := Color(0.812, 0.725, 0.569)

var _built := false
var _is_local := false
var _mat_trim: StandardMaterial3D
var _mat_visor: StandardMaterial3D
var _meshes: Array[MeshInstance3D] = []

var _body: Node3D
var _hips: Node3D
var _torso: Node3D
var _head: Node3D
var _aim: Node3D
var _arm_l_aim: Node3D
var _arm_l_prop: Node3D
var _rifle: Node3D
var _hand_socket: Node3D
var _hand_model: Node3D
var _weapon_id: StringName = &""
var _weapon_tier := 0
var _weapon_skin: StringName = &""
var _leg_l: Node3D
var _leg_r: Node3D
var _knee_l: Node3D
var _knee_r: Node3D
var _foot_l: Node3D
var _foot_r: Node3D

var _plate: Node3D
var _plate_detail: Node3D
var _name_label: Label3D
var _status_label: Label3D
var _revive_label: Label3D
var _bar_bg: Sprite3D
var _bar_hp: Sprite3D
var _bar_shield: Sprite3D
var _bar_revive_bg: Sprite3D
var _bar_revive: Sprite3D

# pose state (current, smoothed)
var _state := -1
var _state_t := 0.0
var _phase := 0.0
## Remote-player footsteps (audio_to_combat_remote_footsteps). The controller enables them only for
## non-local copies and passes the synced ground state; the local player keeps its own 2D steps.
var footsteps_enabled := false
var footsteps_grounded := true
var _last_step_half: int = 0

## Seated pose (life_to_combat_vehicle_seats follow-up). The seat origin is the occupant's FEET (cabin
## floor). Profile = preset StringName (&"upright" / &"low" / &"straddle") or a Dictionary of overrides:
## hip_h, recline, thigh, head_max, head_pitch, splay, arms (&"wheel" | &"weapon").
const SEAT_PRESETS := {
	&"upright": {"hip_h": 0.48, "recline": 0.12, "thigh": 1.45, "head_max": 1.5, "head_pitch": -0.05, "splay": 0.06},
	&"low": {"hip_h": 0.28, "recline": 0.35, "thigh": 1.45, "head_max": 1.10, "head_pitch": -0.15, "splay": 0.08},
	&"straddle": {"hip_h": 0.62, "recline": -0.08, "thigh": 1.2, "head_max": 1.8, "head_pitch": 0.0, "splay": 0.22},
}
## Helmet height model (measured on the posed meshes): the torso pivot sits 0.04 m above the hips, the head
## pivot 0.68 m up the (reclined) torso, and the head counter-rotates near upright, so the helmet top is
## ~0.29 m above the head pivot in world-up.
const TORSO_TO_HEAD := 0.68
const HEAD_TO_TOP := 0.29
const FOOT_DROP := 0.07
var seated := false
var _seat := {}          # resolved profile: hip_h, recline, thigh, knee, head_pitch, splay


func set_seated(p_seated: bool, seat_profile: Variant = &"upright") -> void:
	seated = p_seated
	if not p_seated:
		return
	_seat = resolve_seat_profile(seat_profile)


## Resolves a preset/Dictionary into concrete joint targets. Recline is increased as needed so the
## helmet top stays <= head_max; knee bend is solved so the feet reach the seat origin (floor).
static func resolve_seat_profile(seat_profile: Variant) -> Dictionary:
	var base: Dictionary = (SEAT_PRESETS[&"upright"] as Dictionary).duplicate()
	if seat_profile is StringName or seat_profile is String:
		var key := StringName(seat_profile)
		if SEAT_PRESETS.has(key):
			base = (SEAT_PRESETS[key] as Dictionary).duplicate()
	elif seat_profile is Dictionary:
		var d: Dictionary = seat_profile
		if d.has("preset") and SEAT_PRESETS.has(StringName(d["preset"])):
			base = (SEAT_PRESETS[StringName(d["preset"])] as Dictionary).duplicate()
		for k: Variant in d:
			base[String(k)] = d[k]
	var hip_h := clampf(float(base.get("hip_h", 0.48)), 0.12, 1.0)
	var recline := clampf(float(base.get("recline", 0.12)), -0.5, 1.2)
	var head_max := float(base.get("head_max", 1.5))
	var room := head_max - hip_h - 0.04 - HEAD_TO_TOP
	if room < TORSO_TO_HEAD * cos(recline):
		recline = clampf(acos(clampf(room / TORSO_TO_HEAD, 0.0, 1.0)), recline, 1.2)
	var thigh := clampf(float(base.get("thigh", 1.45)), 0.3, 1.75)
	# Feet on the floor: hip - 0.02 - L*cos(thigh) - L*cos(thigh+knee) - FOOT_DROP = 0.
	var c := (hip_h - 0.02 - FOOT_DROP) / SHIN_LEN - cos(thigh) * (THIGH_LEN / SHIN_LEN)
	var shin_abs := acos(clampf(c, -1.0, 1.0))
	var knee := clampf(shin_abs - thigh, -2.3, -0.15)
	return {
		"hip_h": hip_h,
		"recline": recline,
		"thigh": thigh,
		"knee": knee,
		"head_pitch": float(base.get("head_pitch", 0.0)),
		"splay": float(base.get("splay", 0.06)),
		"arms": StringName(base.get("arms", &"weapon")),
	}


## Expected helmet-top height above the avatar origin for a resolved profile (tests/debug).
static func seated_head_top(resolved: Dictionary) -> float:
	return float(resolved["hip_h"]) + 0.04 + TORSO_TO_HEAD * cos(float(resolved["recline"])) + HEAD_TO_TOP


func set_footstep_context(enabled: bool, grounded: bool) -> void:
	footsteps_enabled = enabled
	footsteps_grounded = grounded


func _maybe_footstep(horiz_speed: float) -> void:
	var half := int(floor(_phase / PI))
	if half == _last_step_half:
		return
	_last_step_half = half
	if not footsteps_enabled or not footsteps_grounded or horiz_speed <= 0.6 or not is_inside_tree():
		return
	var ad := get_node_or_null(^"/root/AudioDirector")
	if ad != null and ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", &"sfx_player_footstep", global_position,
			{"volume_db": -4.0 if _crouch > 0.5 else 0.0})
var _amp := 0.0
var _crouch := 0.0
var _t := 0.0
var _c_hips := HIP_H
var _c_torso_x := 0.0
var _c_torso_y := 0.0
var _c_torso_z := 0.0
var _c_aim_x := 0.0
var _c_aim_z := 0.0
var _c_head_x := 0.0
var _c_thigh_l := 0.0
var _c_thigh_r := 0.0
var _c_knee_l := 0.0
var _c_knee_r := 0.0
var _c_splay := 0.0
var _c_plate_y := 2.08
var _body_hidden := false

# vitals cache (to avoid string churn)
var _v_hp_px := -1
var _v_sh_px := -1
var _v_bleed_s := -1
var _v_rev_pct := -1
var _v_state := -1


static func palette_color(index: int) -> Color:
	if index < 0:
		index = 0
	return PALETTE[index % PALETTE.size()]


func _ready() -> void:
	if not _built:
		_build()


func setup(p_display_name: String, p_color: Color) -> void:
	display_name = p_display_name
	color = p_color
	if not _built:
		_build()
	_apply_colors()
	_name_label.text = display_name
	_name_label.modulate = color.lerp(Color.WHITE, 0.45)


func set_local(is_local: bool) -> void:
	_is_local = is_local
	if not _built:
		_build()
	# Local player: body is not drawn (first-person) but still casts a shadow; nameplate hidden.
	var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if is_local else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for mi in _meshes:
		mi.cast_shadow = mode
	_plate.visible = not is_local and not _body_hidden
	if _hand_model != null and is_instance_valid(_hand_model):
		_hand_model.visible = not is_local


## Third-person weapon in the right hand (grip at the hand socket, barrel along -Z).
## Builds ViewmodelFactory.build_world_model(id, tier, 1.0, skin) (rarity glow + equipped skin). Same
## id+tier+skin = no-op. &"" (or a failed build) falls back to the built-in procedural rifle.
func set_weapon(weapon_id: StringName, tier: int = 0, skin_id: StringName = &"") -> void:
	if not _built:
		_build()
	if weapon_id == _weapon_id and tier == _weapon_tier and skin_id == _weapon_skin:
		return
	_weapon_id = weapon_id
	_weapon_tier = tier
	_weapon_skin = skin_id
	if _hand_model != null and is_instance_valid(_hand_model):
		_hand_model.queue_free()
		_hand_model.get_parent().remove_child(_hand_model)
	_hand_model = null
	if weapon_id != &"":
		var factory := _weapon_factory()
		if factory != null:
			var m: Variant = null
			if skin_id != &"" and _factory_world_args >= 4:
				m = factory.call(&"build_world_model", weapon_id, tier, 1.0, skin_id)
			else:
				m = factory.call(&"build_world_model", weapon_id, tier)
			if m is Node3D:
				_hand_model = m
				_hand_model.name = "HandModel"
				_hand_model.set_meta(&"weapon_tier", tier)
				_hand_model.set_meta(&"weapon_skin", skin_id)
				_hand_socket.add_child(_hand_model)
				_hand_model.visible = not _is_local
	_rifle.visible = _hand_model == null


func get_weapon_id() -> StringName:
	return _weapon_id


func get_weapon_tier() -> int:
	return _weapon_tier


func get_weapon_skin() -> StringName:
	return _weapon_skin


static func _weapon_factory() -> Script:
	if _factory != null:
		return _factory
	if not ResourceLoader.exists(WEAPON_FACTORY_PATH):
		return null
	var scr := load(WEAPON_FACTORY_PATH) as Script
	if scr == null or not scr.can_instantiate():
		return null
	for md in scr.get_script_method_list():
		if StringName(md.get("name", "")) == &"build_world_model":
			_factory = scr
			_factory_world_args = (md.get("args", []) as Array).size()
			break
	return _factory


func set_pose(life_state: int, horiz_speed: float, crouching: bool, pitch_rad: float, delta: float) -> void:
	if not _built:
		_build()
	if delta <= 0.0:
		delta = 0.0001
	delta = minf(delta, 0.1)
	_t += delta
	if life_state != _state:
		_enter_state(life_state)
	_state_t += delta

	var t_hips := HIP_H
	var t_torso_x := 0.0
	var t_torso_y := 0.0
	var t_torso_z := 0.0
	var t_aim_z := 0.0
	var t_thigh_l := 0.0
	var t_thigh_r := 0.0
	var t_knee_l := 0.0
	var t_knee_r := 0.0
	var t_splay := 0.0
	var t_plate := 2.08
	var world_pitch := clampf(pitch_rad, -1.2, 1.2)

	match life_state:
		LIFE_DOWNED:
			var crawl := clampf(horiz_speed / 1.5, 0.0, 1.0) if horiz_speed > 0.1 else 0.0
			_phase += delta * (1.0 + 5.0 * crawl)
			var s := sin(_phase) * crawl
			t_hips = 0.2 + 0.02 * absf(s)
			t_torso_x = DOWN_TILT + 0.06 * sin(_t * 1.7)
			t_torso_z = 0.14 + 0.08 * s
			t_torso_y = 0.12 * s
			t_thigh_l = 1.32 + 0.35 * s
			t_thigh_r = 1.32 - 0.35 * s
			t_knee_l = -0.35 - 0.55 * maxf(0.0, s)
			t_knee_r = -0.35 - 0.55 * maxf(0.0, -s)
			t_splay = 0.16
			t_plate = 1.05
			world_pitch = clampf(world_pitch, -0.4, 0.5)
			var pulse := 0.5 + 0.5 * sin(_t * 6.0)
			_mat_trim.emission = color.lerp(DOWNED_RED, 0.55 + 0.45 * pulse)
			_mat_trim.emission_energy_multiplier = 1.4 + 2.6 * pulse
			_mat_visor.emission_energy_multiplier = 2.0 + 3.0 * pulse
		LIFE_DEAD:
			_phase = 0.0
			_last_step_half = 0
			t_hips = 0.13
			t_torso_x = 1.52
			t_torso_z = 0.35
			t_thigh_l = 1.5
			t_thigh_r = 1.38
			t_knee_l = -0.12
			t_knee_r = -0.5
			t_splay = 0.3
			t_plate = 0.8
			world_pitch = -0.5
			var fade := clampf(1.0 - _state_t / 0.8, 0.0, 1.0)
			_mat_trim.emission_energy_multiplier = TRIM_ENERGY * 0.5 * fade
			_mat_visor.emission_energy_multiplier = VISOR_ENERGY * fade * fade
			if not _body_hidden and _state_t >= DEAD_HIDE_DELAY:
				_body_hidden = true
				_body.visible = false
				_plate.visible = false
		_:
			var c_target := 1.0 if crouching else 0.0
			_crouch = lerpf(_crouch, c_target, 1.0 - exp(-12.0 * delta))
			var amp_target := clampf(horiz_speed / 6.0, 0.0, 1.0) * (0.85 - 0.35 * _crouch)
			_amp = lerpf(_amp, amp_target, 1.0 - exp(-10.0 * delta))
			_phase += delta * (horiz_speed * (1.9 - 0.5 * _crouch))
			if _phase > TAU * 64.0:
				_phase -= TAU * 64.0
				_last_step_half = int(floor(_phase / PI))
			_maybe_footstep(horiz_speed)
			var s := sin(_phase)
			var c := cos(_phase)
			var run := clampf((horiz_speed - 3.5) / 3.5, 0.0, 1.0)
			var base_thigh := 1.1 * _crouch
			var base_knee := -1.9 * _crouch
			t_thigh_l = base_thigh + s * _amp
			t_thigh_r = base_thigh - s * _amp
			t_knee_l = base_knee - maxf(0.0, c) * _amp * (1.2 + 0.6 * run) - 0.08 * _amp
			t_knee_r = base_knee - maxf(0.0, -c) * _amp * (1.2 + 0.6 * run) - 0.08 * _amp
			t_hips = HIP_H - 0.37 * _crouch - absf(s) * 0.05 * _amp - 0.06 * run
			t_torso_x = -0.28 * _crouch - 0.10 * _amp - 0.12 * run
			t_torso_y = 0.10 * s * _amp
			t_aim_z = 0.04 * s * _amp
			t_plate = 2.08 - 0.4 * _crouch

	var t_head_bias := 0.0
	if seated and life_state == LIFE_ALIVE and not _seat.is_empty():
		# Seated: hips at the seat, thighs forward, shins solved to the floor, torso reclined to clear the roof.
		t_hips = float(_seat["hip_h"])
		t_torso_x = float(_seat["recline"])
		t_torso_y = 0.0
		t_torso_z = 0.0
		t_aim_z = 0.0
		t_thigh_l = float(_seat["thigh"])
		t_thigh_r = t_thigh_l
		t_knee_l = float(_seat["knee"])
		t_knee_r = t_knee_l
		t_splay = float(_seat["splay"])
		t_head_bias = float(_seat["head_pitch"])
		t_plate = seated_head_top(_seat) + 0.55
		if _seat.get("arms", &"weapon") == &"wheel":
			world_pitch = clampf(world_pitch, -0.35, 0.15) - 0.25

	# Smooth toward the targets: quick for gait, slower right after a state change (collapse).
	var k := 22.0
	if _state_t < 0.9:
		k = lerpf(5.0, 22.0, _state_t / 0.9)
	var a := 1.0 - exp(-k * delta)
	_c_hips = lerpf(_c_hips, t_hips, a)
	_c_torso_x = lerpf(_c_torso_x, t_torso_x, a)
	_c_torso_y = lerpf(_c_torso_y, t_torso_y, a)
	_c_torso_z = lerpf(_c_torso_z, t_torso_z, a)
	_c_aim_z = lerpf(_c_aim_z, t_aim_z, a)
	_c_thigh_l = lerpf(_c_thigh_l, t_thigh_l, a)
	_c_thigh_r = lerpf(_c_thigh_r, t_thigh_r, a)
	_c_knee_l = lerpf(_c_knee_l, t_knee_l, a)
	_c_knee_r = lerpf(_c_knee_r, t_knee_r, a)
	_c_splay = lerpf(_c_splay, t_splay, a)
	_c_plate_y = lerpf(_c_plate_y, t_plate, a)
	# Gun/head follow the world aim pitch, compensating the torso lean.
	_c_aim_x = lerpf(_c_aim_x, world_pitch - _c_torso_x, minf(1.0, a * 1.5))
	_c_head_x = lerpf(_c_head_x, world_pitch * 0.75 - _c_torso_x * 0.85 + t_head_bias, minf(1.0, a * 1.5))

	_hips.position.y = _c_hips
	_torso.rotation = Vector3(_c_torso_x, _c_torso_y, _c_torso_z)
	_aim.rotation = Vector3(_c_aim_x, 0.0, _c_aim_z)
	_head.rotation.x = _c_head_x
	_leg_l.rotation = Vector3(_c_thigh_l, 0.0, -_c_splay)
	_leg_r.rotation = Vector3(_c_thigh_r, 0.0, _c_splay)
	_knee_l.rotation.x = _c_knee_l
	_knee_r.rotation.x = _c_knee_r
	_foot_l.rotation.x = -(_c_thigh_l + _c_knee_l) * 0.85
	_foot_r.rotation.x = -(_c_thigh_r + _c_knee_r) * 0.85
	_plate.position.y = _c_plate_y
	_update_plate_detail()


func set_vitals(hp_frac: float, shield_frac: float, bleed_left: float, revive_progress: float) -> void:
	if not _built:
		_build()
	var hp_px := int(roundf(clampf(hp_frac, 0.0, 1.0) * BAR_W))
	var sh_px := int(roundf(clampf(shield_frac, 0.0, 1.0) * BAR_W))
	if hp_px != _v_hp_px:
		_v_hp_px = hp_px
		_bar_hp.visible = hp_px > 0
		_bar_hp.region_rect = Rect2(0, 0, maxi(hp_px, 1), BAR_H)
		_bar_hp.modulate = Color(1.0, 0.3, 0.25) if hp_frac < 0.3 else Color(0.92, 0.96, 0.95)
	if sh_px != _v_sh_px:
		_v_sh_px = sh_px
		_bar_shield.visible = sh_px > 0
		_bar_shield.region_rect = Rect2(0, 0, maxi(sh_px, 1), BAR_H - 2)
	var downed := _state == LIFE_DOWNED
	var dead := _state == LIFE_DEAD
	if _state != _v_state:
		_v_state = _state
		_v_bleed_s = -2
		_v_rev_pct = -2
		_status_label.visible = downed or dead
		if dead:
			_status_label.text = "K.I.A."
			_status_label.modulate = Color(0.7, 0.7, 0.72)
		else:
			_status_label.modulate = DOWNED_RED
	if downed:
		var secs := int(ceilf(maxf(bleed_left, 0.0)))
		if secs != _v_bleed_s:
			_v_bleed_s = secs
			_status_label.text = ("DOWNED  %ds" % secs) if secs > 0 else "DOWNED"
		var pct := int(floorf(clampf(revive_progress, 0.0, 1.0) * 100.0))
		if pct != _v_rev_pct:
			_v_rev_pct = pct
			var vis := pct > 0
			_revive_label.visible = vis
			_bar_revive.visible = vis
			_bar_revive_bg.visible = vis
			if vis:
				_revive_label.text = "REVIVING %d%%" % pct
				_bar_revive.region_rect = Rect2(0, 0, maxi(1, int(roundf(pct * 0.01 * BAR_W))), BAR_H)
	elif _v_rev_pct != -3:
		_v_rev_pct = -3
		_revive_label.visible = false
		_bar_revive.visible = false
		_bar_revive_bg.visible = false


# --------------------------------------------------------------------------------------------
# internals
# --------------------------------------------------------------------------------------------

func _enter_state(s: int) -> void:
	_state = s
	_state_t = 0.0
	_arm_l_aim.visible = s == LIFE_ALIVE
	_arm_l_prop.visible = s != LIFE_ALIVE
	if s != LIFE_DEAD and _body_hidden:
		_body_hidden = false
		_body.visible = true
	_plate.visible = not _is_local and not _body_hidden
	if s == LIFE_ALIVE:
		_apply_colors()


func _apply_colors() -> void:
	if _mat_trim == null:
		return
	_mat_trim.albedo_color = color
	_mat_trim.emission = color
	_mat_trim.emission_energy_multiplier = TRIM_ENERGY
	_mat_visor.albedo_color = color.lerp(Color.WHITE, 0.35)
	_mat_visor.emission = color.lerp(Color.WHITE, 0.3)
	_mat_visor.emission_energy_multiplier = VISOR_ENERGY


static func _ensure_shared() -> void:
	if _shared_ready:
		return
	_shared_ready = true
	_mat_armor = StandardMaterial3D.new()
	_mat_armor.albedo_color = Color(0.25, 0.27, 0.31)
	_mat_armor.metallic = 0.55
	_mat_armor.roughness = 0.38
	_mat_armor_light = StandardMaterial3D.new()
	_mat_armor_light.albedo_color = Color(0.5, 0.52, 0.55)
	_mat_armor_light.metallic = 0.5
	_mat_armor_light.roughness = 0.42
	_mat_suit = StandardMaterial3D.new()
	_mat_suit.albedo_color = Color(0.09, 0.095, 0.11)
	_mat_suit.roughness = 0.85
	_mat_gun = StandardMaterial3D.new()
	_mat_gun.albedo_color = Color(0.07, 0.07, 0.075)
	_mat_gun.metallic = 0.7
	_mat_gun.roughness = 0.35
	_mat_glove = StandardMaterial3D.new()
	_mat_glove.albedo_color = Color(0.16, 0.14, 0.12)
	_mat_glove.roughness = 0.7
	var img := Image.create(128, 8, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	_bar_tex = ImageTexture.create_from_image(img)


static func _box(size: Vector3) -> BoxMesh:
	var key := "b%s" % size
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var m := BoxMesh.new()
	m.size = size
	_mesh_cache[key] = m
	return m


static func _capsule(radius: float, height: float) -> CapsuleMesh:
	height = maxf(height, radius * 2.0 + 0.001)
	var key := "c%.3f_%.3f" % [radius, height]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var m := CapsuleMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 12
	m.rings = 4
	_mesh_cache[key] = m
	return m


static func _sphere(radius: float, height: float) -> SphereMesh:
	var key := "s%.3f_%.3f" % [radius, height]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var m := SphereMesh.new()
	m.radius = radius
	m.height = height
	m.radial_segments = 16
	m.rings = 8
	_mesh_cache[key] = m
	return m


static func _cyl(top: float, bottom: float, height: float, segs: int = 10) -> CylinderMesh:
	var key := "y%.3f_%.3f_%.3f_%d" % [top, bottom, height, segs]
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var m := CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bottom
	m.height = height
	m.radial_segments = segs
	m.rings = 1
	_mesh_cache[key] = m
	return m


func _node(parent: Node3D, n: String, pos: Vector3) -> Node3D:
	var nd := Node3D.new()
	nd.name = n
	nd.position = pos
	parent.add_child(nd)
	return nd


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.layers = 1
	parent.add_child(mi)
	_meshes.append(mi)
	return mi


## Capsule spanning a -> b (in parent space).
func _segment(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> MeshInstance3D:
	var d := b - a
	var length := d.length()
	var mi := _part(parent, _capsule(radius, length + radius * 1.2), mat, (a + b) * 0.5)
	var y := d / maxf(length, 0.0001)
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.05:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y)
	mi.basis = Basis(x, y, z)
	return mi


## Box oriented along a -> b (box local -Z points from a to b).
func _beam(parent: Node3D, a: Vector3, b: Vector3, w: float, h: float, mat: Material) -> MeshInstance3D:
	var d := b - a
	var length := d.length()
	var mi := _part(parent, _box(Vector3(w, h, length)), mat, (a + b) * 0.5)
	mi.basis = Basis.looking_at(d.normalized(), Vector3.UP if absf(d.normalized().y) < 0.95 else Vector3.BACK)
	return mi


static func _elbow(s: Vector3, h: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var sh := h - s
	var dist := clampf(sh.length(), 0.01, l1 + l2 - 0.001)
	var dir := sh.normalized()
	var along := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var up := sqrt(maxf(0.0, l1 * l1 - along * along))
	var p := (pole - dir * pole.dot(dir)).normalized()
	return s + dir * along + p * up


func _build() -> void:
	if _built:
		return
	_built = true
	_ensure_shared()
	_mat_trim = StandardMaterial3D.new()
	_mat_trim.emission_enabled = true
	_mat_trim.roughness = 0.4
	_mat_visor = StandardMaterial3D.new()
	_mat_visor.emission_enabled = true
	_mat_visor.metallic = 0.2
	_mat_visor.roughness = 0.1
	_apply_colors()

	var armor := _mat_armor
	var light := _mat_armor_light
	var suit := _mat_suit
	var trim := _mat_trim

	_body = _node(self, "Body", Vector3.ZERO)
	_hips = _node(_body, "Hips", Vector3(0, HIP_H, 0))

	# ---- pelvis / belt ----
	_part(_hips, _box(Vector3(0.36, 0.17, 0.24)), suit, Vector3(0, -0.02, 0))
	_part(_hips, _box(Vector3(0.39, 0.06, 0.27)), armor, Vector3(0, 0.05, 0))
	_part(_hips, _box(Vector3(0.10, 0.07, 0.04)), light, Vector3(0, 0.04, -0.14))   # buckle
	_part(_hips, _box(Vector3(0.08, 0.10, 0.07)), armor, Vector3(-0.17, -0.02, -0.06)) # pouch
	_part(_hips, _box(Vector3(0.08, 0.10, 0.07)), armor, Vector3(0.17, -0.02, -0.06))
	_part(_hips, _box(Vector3(0.05, 0.22, 0.12)), armor, Vector3(-0.2, -0.12, 0.0))  # hip plates
	_part(_hips, _box(Vector3(0.05, 0.22, 0.12)), armor, Vector3(0.2, -0.12, 0.0))

	# ---- legs ----
	var legs: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		var leg := _node(_hips, "Leg", Vector3(0.11 * side, -0.02, 0))
		_part(leg, _capsule(0.085, THIGH_LEN + 0.1), suit, Vector3(0, -THIGH_LEN * 0.5, 0))
		_part(leg, _box(Vector3(0.15, 0.26, 0.07)), armor, Vector3(0, -0.2, -0.065), Vector3(0.05, 0, 0))  # thigh plate
		_part(leg, _box(Vector3(0.02, 0.2, 0.02)), trim, Vector3(0.075 * side, -0.2, -0.05))               # thigh stripe
		var knee := _node(leg, "Knee", Vector3(0, -THIGH_LEN, 0))
		_part(knee, _capsule(0.072, SHIN_LEN + 0.08), suit, Vector3(0, -SHIN_LEN * 0.5, 0))
		_part(knee, _box(Vector3(0.13, 0.30, 0.06)), armor, Vector3(0, -0.22, -0.06), Vector3(-0.04, 0, 0))   # shin guard
		_part(knee, _box(Vector3(0.14, 0.11, 0.1)), light, Vector3(0, -0.01, -0.07))                          # knee pad
		_part(knee, _box(Vector3(0.06, 0.03, 0.02)), trim, Vector3(0, -0.01, -0.125))                          # knee light
		var foot := _node(knee, "Foot", Vector3(0, -SHIN_LEN, 0))
		_part(foot, _box(Vector3(0.13, 0.1, 0.27)), armor, Vector3(0, -0.01, -0.05))
		_part(foot, _box(Vector3(0.135, 0.035, 0.28)), suit, Vector3(0, -0.06, -0.05))  # sole
		legs.append(leg)
		if side < 0.0:
			_knee_l = knee
			_foot_l = foot
		else:
			_knee_r = knee
			_foot_r = foot
	_leg_l = legs[0]
	_leg_r = legs[1]

	# ---- torso ----
	_torso = _node(_hips, "Torso", Vector3(0, 0.04, 0))
	_part(_torso, _capsule(0.15, 0.36), suit, Vector3(0, 0.2, 0.0), Vector3(0, 0, PI * 0.5))       # abdomen
	_part(_torso, _box(Vector3(0.30, 0.16, 0.2)), suit, Vector3(0, 0.17, 0))
	_part(_torso, _box(Vector3(0.26, 0.05, 0.03)), armor, Vector3(0, 0.13, -0.11))                   # ab plates
	_part(_torso, _box(Vector3(0.24, 0.05, 0.03)), armor, Vector3(0, 0.19, -0.11))
	_part(_torso, _box(Vector3(0.46, 0.30, 0.27)), armor, Vector3(0, 0.42, 0))                        # chest rig
	_part(_torso, _box(Vector3(0.40, 0.22, 0.05)), light, Vector3(0, 0.45, -0.145), Vector3(-0.08, 0, 0))  # chest plate
	_part(_torso, _box(Vector3(0.30, 0.025, 0.02)), trim, Vector3(0, 0.33, -0.15))                    # chest trim bar
	_part(_torso, _box(Vector3(0.025, 0.14, 0.02)), trim, Vector3(-0.15, 0.45, -0.17), Vector3(-0.08, 0, 0))
	_part(_torso, _box(Vector3(0.025, 0.14, 0.02)), trim, Vector3(0.15, 0.45, -0.17), Vector3(-0.08, 0, 0))
	_part(_torso, _box(Vector3(0.07, 0.07, 0.02)), trim, Vector3(0, 0.49, -0.175), Vector3(-0.08, 0, PI * 0.25))  # core emblem
	_part(_torso, _box(Vector3(0.09, 0.08, 0.05)), armor, Vector3(-0.11, 0.27, -0.15))                # mag pouches
	_part(_torso, _box(Vector3(0.09, 0.08, 0.05)), armor, Vector3(0.0, 0.27, -0.15))
	_part(_torso, _box(Vector3(0.09, 0.08, 0.05)), armor, Vector3(0.11, 0.27, -0.15))
	_part(_torso, _box(Vector3(0.24, 0.07, 0.24)), armor, Vector3(0, 0.6, 0.02))                      # collar
	_part(_torso, _cyl(0.06, 0.07, 0.1), suit, Vector3(0, 0.64, 0))                                  # neck
	# shoulder pauldrons (on torso so they stay put while the arms aim)
	for side in [-1.0, 1.0]:
		_part(_torso, _box(Vector3(0.17, 0.09, 0.22)), armor, Vector3(0.27 * side, 0.55, 0.0), Vector3(0, 0, -0.35 * side))
		_part(_torso, _box(Vector3(0.15, 0.05, 0.2)), light, Vector3(0.29 * side, 0.6, 0.0), Vector3(0, 0, -0.35 * side))
		_part(_torso, _box(Vector3(0.025, 0.03, 0.21)), trim, Vector3(0.355 * side, 0.535, 0.0), Vector3(0, 0, -0.35 * side))
	# backpack
	_part(_torso, _box(Vector3(0.36, 0.42, 0.17)), armor, Vector3(0, 0.38, 0.215))
	_part(_torso, _box(Vector3(0.30, 0.34, 0.06)), light, Vector3(0, 0.39, 0.31))
	_part(_torso, _box(Vector3(0.04, 0.26, 0.02)), trim, Vector3(-0.1, 0.39, 0.345))
	_part(_torso, _box(Vector3(0.04, 0.26, 0.02)), trim, Vector3(0.1, 0.39, 0.345))
	_part(_torso, _cyl(0.05, 0.05, 0.32, 10), suit, Vector3(0, 0.18, 0.26), Vector3(0, 0, PI * 0.5))  # bedroll/canister
	_part(_torso, _cyl(0.008, 0.012, 0.42, 6), suit, Vector3(0.13, 0.78, 0.25))                      # antenna
	_part(_torso, _sphere(0.02, 0.04), trim, Vector3(0.13, 0.99, 0.25))

	# ---- head ----
	_head = _node(_torso, "Head", Vector3(0, 0.68, 0))
	_part(_head, _sphere(0.135, 0.29), armor, Vector3(0, 0.11, 0.01))                                # helmet shell
	_part(_head, _box(Vector3(0.22, 0.12, 0.2)), suit, Vector3(0, 0.03, -0.02))                       # face/jaw
	_part(_head, _box(Vector3(0.24, 0.06, 0.06)), _mat_visor, Vector3(0, 0.1, -0.115))               # visor band
	_part(_head, _box(Vector3(0.2, 0.05, 0.05)), armor, Vector3(0, 0.0, -0.12))                       # rebreather
	_part(_head, _box(Vector3(0.05, 0.05, 0.06)), light, Vector3(0, -0.01, -0.15))
	_part(_head, _box(Vector3(0.04, 0.06, 0.26)), light, Vector3(0, 0.24, 0.0))                       # crest
	_part(_head, _box(Vector3(0.02, 0.015, 0.2)), trim, Vector3(0, 0.275, 0.0))
	_part(_head, _box(Vector3(0.04, 0.09, 0.1)), armor, Vector3(-0.14, 0.08, 0.0))                     # ear units
	_part(_head, _box(Vector3(0.04, 0.09, 0.1)), armor, Vector3(0.14, 0.08, 0.0))
	_part(_head, _box(Vector3(0.012, 0.04, 0.05)), trim, Vector3(0.163, 0.08, 0.0))

	# ---- aim rig: arms + rifle (pitches with the view) ----
	_aim = _node(_torso, "Aim", Vector3(0, 0.5, 0))
	var sh_l := Vector3(-0.23, 0.03, 0.01)
	var sh_r := Vector3(0.23, 0.03, 0.01)
	var grip := Vector3(0.1, -0.15, -0.24)
	var fore := Vector3(0.07, -0.07, -0.47)
	# rifle (original design: bullpup-ish carbine)
	var gun := _node(_aim, "Rifle", Vector3(0.09, -0.06, 0.0))
	_rifle = gun
	# right-hand socket: grip point, barrel along -Z (world models from ViewmodelFactory go here)
	_hand_socket = _node(_aim, "HandR", grip + Vector3(-0.01, 0.03, 0.0))
	_part(gun, _box(Vector3(0.07, 0.12, 0.46)), _mat_gun, Vector3(0, 0, -0.27))                       # receiver
	_part(gun, _box(Vector3(0.065, 0.09, 0.2)), _mat_gun, Vector3(0, -0.01, 0.02))                    # stock
	_part(gun, _box(Vector3(0.06, 0.08, 0.24)), armor, Vector3(0, 0.0, -0.58))                        # handguard
	_part(gun, _cyl(0.014, 0.014, 0.22, 8), _mat_gun, Vector3(0, 0.01, -0.8), Vector3(PI * 0.5, 0, 0)) # barrel
	_part(gun, _box(Vector3(0.05, 0.16, 0.07)), _mat_gun, Vector3(0, -0.12, -0.33), Vector3(0.25, 0, 0)) # magazine
	_part(gun, _box(Vector3(0.04, 0.1, 0.04)), _mat_gun, Vector3(0.0, -0.09, -0.2), Vector3(0.3, 0, 0))  # grip
	_part(gun, _box(Vector3(0.05, 0.05, 0.12)), _mat_gun, Vector3(0, 0.085, -0.3))                     # optic
	_part(gun, _box(Vector3(0.035, 0.03, 0.01)), trim, Vector3(0, 0.09, -0.365))                       # optic lens glow
	_part(gun, _box(Vector3(0.075, 0.02, 0.3)), trim, Vector3(0, 0.03, -0.3)).scale = Vector3(1.01, 0.5, 1.0)  # side rail glow
	# right arm
	var el_r := _elbow(sh_r, grip, 0.29, 0.28, Vector3(1.0, -1.2, 0.4))
	_segment(_aim, sh_r, el_r, 0.06, suit)
	_segment(_aim, el_r, grip, 0.055, suit)
	_beam(_aim, el_r.lerp(grip, 0.2), el_r.lerp(grip, 0.85), 0.1, 0.1, armor)   # forearm guard
	_part(_aim, _box(Vector3(0.08, 0.09, 0.1)), _mat_glove, grip)
	# left arm (aiming variant)
	_arm_l_aim = _node(_aim, "ArmLAim", Vector3.ZERO)
	var el_l := _elbow(sh_l, fore, 0.31, 0.3, Vector3(-1.0, -1.3, 0.2))
	_segment(_arm_l_aim, sh_l, el_l, 0.06, suit)
	_segment(_arm_l_aim, el_l, fore, 0.055, suit)
	_beam(_arm_l_aim, el_l.lerp(fore, 0.2), el_l.lerp(fore, 0.85), 0.1, 0.1, armor)
	_part(_arm_l_aim, _box(Vector3(0.08, 0.09, 0.1)), _mat_glove, fore)
	# left arm (propped-on-elbow variant for downed/dead), built in torso space for the DOWN_TILT lean
	_arm_l_prop = _node(_torso, "ArmLProp", Vector3.ZERO)
	var to_torso := Basis(Vector3.RIGHT, -DOWN_TILT)
	var p_sh := Vector3(-0.23, 0.53, 0.01)
	var p_el := p_sh + to_torso * Vector3(-0.07, -0.34, 0.1)
	var p_hand := p_el + to_torso * Vector3(-0.04, -0.02, -0.3)
	_segment(_arm_l_prop, p_sh, p_el, 0.06, suit)
	_segment(_arm_l_prop, p_el, p_hand, 0.055, suit)
	_part(_arm_l_prop, _box(Vector3(0.08, 0.08, 0.1)), _mat_glove, p_hand)
	_arm_l_prop.visible = false

	_build_nameplate()
	_built = true


func _make_bar(parent: Node3D, n: String, y_px: float, h: int, col: Color, prio: int) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.name = n
	sp.texture = _bar_tex
	sp.region_enabled = true
	sp.region_rect = Rect2(0, 0, BAR_W, h)
	sp.centered = false
	sp.offset = Vector2(-BAR_W * 0.5, y_px)
	sp.pixel_size = PX
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.no_depth_test = true
	sp.fixed_size = true
	sp.shaded = false
	sp.double_sided = true
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sp.modulate = col
	sp.render_priority = prio
	sp.layers = 1
	sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sp.visibility_range_end = NAMEPLATE_RANGE
	parent.add_child(sp)
	return sp


func _make_label(parent: Node3D, n: String, y_px: float, font_size: int, col: Color) -> Label3D:
	var lb := Label3D.new()
	lb.name = n
	lb.pixel_size = PX
	lb.font_size = font_size
	lb.outline_size = 8
	lb.outline_modulate = Color(0, 0, 0, 0.85)
	lb.modulate = col
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.fixed_size = true
	lb.shaded = false
	lb.double_sided = true
	lb.offset = Vector2(0, y_px)
	lb.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	lb.render_priority = 6
	lb.outline_render_priority = 5
	lb.layers = 1
	lb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lb.visibility_range_end = NAMEPLATE_RANGE
	parent.add_child(lb)
	return lb


func _build_nameplate() -> void:
	_plate = _node(self, "Nameplate", Vector3(0, _c_plate_y, 0))
	_name_label = _make_label(_plate, "Name", 9.0, 26, Color.WHITE)
	_name_label.text = display_name
	_status_label = _make_label(_plate, "Status", 36.0, 24, DOWNED_RED)
	_status_label.visible = false
	# Detail group (bars + revive readout) is hidden at range to keep distant plates clean.
	_plate_detail = _node(_plate, "Bars", Vector3.ZERO)
	_revive_label = _make_label(_plate_detail, "Revive", -34.0, 20, REVIVE_GREEN)
	_revive_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_revive_label.visible = false
	_bar_bg = _make_bar(_plate_detail, "BarBg", -12.0, 13, Color(0, 0, 0, 0.6), 1)
	_bar_bg.region_rect = Rect2(0, 0, BAR_W + 4, 13)
	_bar_bg.offset = Vector2(-(BAR_W + 4) * 0.5, -13.0)
	_bar_hp = _make_bar(_plate_detail, "BarHp", -7.0, BAR_H, Color(0.92, 0.96, 0.95), 2)
	_bar_shield = _make_bar(_plate_detail, "BarShield", -12.0, BAR_H - 2, Color(0.3, 0.75, 1.0), 2)
	_bar_revive_bg = _make_bar(_plate_detail, "ReviveBg", -21.0, BAR_H + 2, Color(0, 0, 0, 0.6), 1)
	_bar_revive_bg.region_rect = Rect2(0, 0, BAR_W + 4, BAR_H + 2)
	_bar_revive_bg.offset = Vector2(-(BAR_W + 4) * 0.5, -21.0)
	_bar_revive_bg.visible = false
	_bar_revive = _make_bar(_plate_detail, "ReviveBar", -20.0, BAR_H, REVIVE_GREEN, 2)
	_bar_revive.visible = false


## Hide hp/shield/revive detail beyond DETAIL_RANGE from the active camera (name + status stay).
func _update_plate_detail() -> void:
	if not _plate.visible or not is_inside_tree():
		return
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		return
	var near := cam.global_position.distance_squared_to(_plate.global_position) < DETAIL_RANGE * DETAIL_RANGE
	if near != _plate_detail.visible:
		_plate_detail.visible = near
