class_name WeaponRig
extends Node3D
## First-Person Lab-Forged Arsenal & Toggleable Grenade Controller.
## Procedural multi-surface ArrayMesh viewmodels rendered at 1.0x natural scale on Layer 20
## via FirstPersonCamera3D's shared-World3D depth-cleared SubViewport, with world-space
## beams/blasts spawned into the main world on Layer 1.
## Zero parse-time dependencies on M2/M3A-2/M3B/M3C/M3D parallel tracks.

const SchemasScript = preload("res://core/Schemas.gd")
const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const MathGeoScript = preload("res://core/MathGeo.gd")

const VIEWMODEL_LAYER_MASK: int = 1 << 19  # 524288 — Layer 20
const WORLD_VFX_LAYER_MASK: int = 1        # Layer 1 — Main camera

# Official Purdue & Cyberpunk Palette
const COL_OBSIDIAN := Color(0.155, 0.168, 0.195, 1.0)
const COL_GUNMETAL := Color(0.265, 0.285, 0.320, 1.0)
const COL_STEEL_LIGHT := Color(0.360, 0.385, 0.430, 1.0)
const COL_OLD_GOLD := Color(0.812, 0.725, 0.569, 1.0)
const COL_GOLD_HDR := Color(1.000, 0.740, 0.140, 1.0)
const COL_COPPER := Color(0.722, 0.420, 0.208, 1.0)
const COL_CRYO_CYAN := Color(0.150, 0.880, 1.000, 1.0)
const COL_FROST_WHITE := Color(0.760, 0.940, 1.000, 1.0)
const COL_PLASMA_BLUE := Color(0.280, 0.580, 1.000, 1.0)
const COL_AMBER_LED := Color(1.000, 0.610, 0.100, 1.0)
const COL_THERMITE_ORANGE := Color(1.000, 0.360, 0.080, 1.0)

# Combat & Grenade Constants (docs/02 §5.1, sub_orch_m3/SCOPE.md)
const ARC_PIN_DAMAGE: float = 45.0
const ARC_PIN_STUN_SEC: float = 1.5
const ARC_PIN_CHAIN_RADIUS: float = 10.0
const ARC_PIN_MAX_CHAINS: int = 3
const ARC_PIN_COOLDOWN_SEC: float = 0.45
const ARC_PIN_AMMO_COST: int = 2
const ARC_PIN_RANGE_M: float = 120.0
const WET_THRESHOLD: float = 0.4

const GRENADE_THERMITE_DAMAGE: float = 220.0
const GRENADE_THERMITE_RADIUS: float = 8.0
const GRENADE_EMP_DAMAGE: float = 95.0
const GRENADE_EMP_RADIUS: float = 12.0
const GRENADE_EMP_STUN_SEC: float = 8.0
const GRENADE_THROW_SPEED: float = 18.0
const GRENADE_THROW_UP_SPEED: float = 4.5
const GRENADE_GRAVITY: float = 14.0
const GRENADE_FUSE_SEC: float = 1.0
const GRENADE_THROW_COOLDOWN_SEC: float = 0.6

const MAX_HITSCAN_RANGE: float = 180.0
const CRYO_FALLBACK_RANGE: float = 65.0
const FIRE_BUFFER_SEC: float = 0.14
const ADS_FOV_OFFSET_DEG: float = -12.0
const ADS_BLEND_SPEED: float = 14.0
const MUZZLE_FLASH_DURATION_SEC: float = 0.045
const RAY_PASSTHROUGH_MAX_STEPS: int = 24
const RAIL_TRAIL_DURATION_SEC: float = 0.35
const ARC_BEAM_DURATION_SEC: float = 0.22
const EMP_WAVE_DURATION_SEC: float = 0.65
const EMP_WAVE_MAX_RADIUS: float = 18.0
const THERMITE_FLASH_DURATION_SEC: float = 0.45

const WEAPON_REST_OFFSETS: Dictionary = {
	&"coil_nailer_2k1": Vector3(0.22, -0.20, -0.44),
	&"cryo_scatter_12": Vector3(0.24, -0.22, -0.48),
	&"zucrow_carbine": Vector3(0.23, -0.21, -0.46),
	&"lorentz_railgun": Vector3(0.25, -0.23, -0.52),
}

const WEAPON_ADS_OFFSETS: Dictionary = {
	&"cryo_scatter_12": Vector3(0.055, -0.155, -0.42),
	&"zucrow_carbine": Vector3(0.045, -0.145, -0.39),
	&"lorentz_railgun": Vector3(0.040, -0.155, -0.44),
}

@export var viewmodel_scale: float = 1.0
@export var combat_enabled: bool = true

var _owner_player: Node3D = null
var _aim_camera: Camera3D = null
var _cyberdeck: Node3D = null

var _specs: Dictionary = {}  # StringName -> SchemasScript.WeaponSpec
var _active_weapon_id: StringName = SchemasScript.WEAPON_COIL_NAILER
var _viewmodel_visible: bool = true

# Standalone fallback state when GameState autoload is absent
var _fallback_ammo: Dictionary = {}
var _fallback_grenade_id: StringName = SchemasScript.GRENADE_EMP
var _fallback_grenade_count: int = 4

# Firing, reload, charge & cooldown state
var _fire_cooldown: float = 0.0
var _fire_input_buffer: float = 0.0
var _secondary_cooldown: float = 0.0
var _grenade_cooldown: float = 0.0
var _is_reloading: bool = false
var _reload_remaining: float = 0.0
var _reload_total: float = 1.0
var _railgun_charging: bool = false
var _railgun_charge_sec: float = 0.0
var _railgun_charge_from_input: bool = false
var _is_aiming: bool = false
var _ads_blend: float = 0.0
var _ads_fov_applied: bool = false
var _spread_heat: float = 0.0
var _shot_seq_id: int = 0
var _cached_crosshair_phys_frame: int = -1
var _cached_crosshair_info: Dictionary = {}

# Viewmodel hierarchy & dynamic materials
var _scale_pivot: Node3D = null
var _pose_pivot: Node3D = null
var _muzzle_light: OmniLight3D = null
var _muzzle_flash_mesh: MeshInstance3D = null
var _muzzle_flash_mat: StandardMaterial3D = null
var _muzzle_flash_base_color: Color = COL_AMBER_LED
var _muzzle_flash_base_energy: float = 2.0
var _muzzle_flash_base_scale: float = 1.0
var _weapon_models: Dictionary = {}  # StringName -> Node3D
var _weapon_muzzles: Dictionary = {}  # StringName -> Marker3D
var _weapon_optics: Dictionary = {}  # StringName -> Marker3D

var _nailer_led_mat: StandardMaterial3D = null
var _cryo_glow_mat: StandardMaterial3D = null
var _cryo_pump_slide: Node3D = null
var _cryo_pump_base_pos: Vector3 = Vector3.ZERO
var _zucrow_core_mat: StandardMaterial3D = null
var _railgun_cap_mat: StandardMaterial3D = null
var _railgun_reticle_mat: StandardMaterial3D = null
var _railgun_battery_pack: Node3D = null
var _railgun_battery_base_pos: Vector3 = Vector3.ZERO

# Procedural viewmodel animation channels
var _sway_offset: Vector2 = Vector2.ZERO
var _recoil_z: float = 0.0
var _recoil_pitch: float = 0.0
var _raise_timer: float = 0.0
var _raise_duration: float = 0.18
var _pump_timer: float = 0.0
var _muzzle_flash_timer: float = 0.0
var _led_flare_timer: float = 0.0
var _loco_speed_norm: float = 0.0
var _loco_grounded: bool = true
var _loco_sliding: bool = false
var _loco_bob_phase: float = 0.0

# World-space VFX, EMP shader wave & fallback ballistic grenades
var _active_vfx: Array[Dictionary] = []
var _active_grenades: Array[Dictionary] = []
var _emp_wave_active: bool = false
var _emp_wave_origin: Vector3 = Vector3.ZERO
var _emp_wave_elapsed: float = 0.0


func _ready() -> void:
	_specs = SchemasScript.get_default_weapon_specs()
	_init_fallback_ammo()
	_build_all_viewmodels()

	var gs: Node = _game_state()
	if gs != null:
		var gs_wid: Variant = gs.get(&"active_weapon_id")
		if gs_wid is StringName and _specs.has(gs_wid):
			_active_weapon_id = gs_wid

	_update_railgun_charge_visuals(0.0)
	_update_dynamic_weapon_materials()
	_apply_active_weapon_visibility()
	_update_pose_immediate()


func _exit_tree() -> void:
	for entry: Dictionary in _active_vfx:
		var node_var: Variant = entry.get("node", null)
		if is_instance_valid(node_var) and node_var is Node:
			var vfx_node: Node = node_var as Node
			if not vfx_node.is_queued_for_deletion():
				vfx_node.queue_free()
	_active_vfx.clear()

	for g_entry: Dictionary in _active_grenades:
		var orb_var: Variant = g_entry.get("node", null)
		if is_instance_valid(orb_var) and orb_var is Node:
			var orb_node: Node = orb_var as Node
			if not orb_node.is_queued_for_deletion():
				orb_node.queue_free()
	_active_grenades.clear()

	if _emp_wave_active:
		_emp_wave_active = false
		_set_global_emp_wave(Vector4(0.0, 0.0, 0.0, -1.0))

	_fire_input_buffer = 0.0
	_is_aiming = false
	_ads_blend = 0.0
	if _ads_fov_applied:
		_ads_fov_applied = false
		if _aim_camera != null and is_instance_valid(_aim_camera) and _aim_camera.has_method(&"set_fov_modifier"):
			_aim_camera.call(&"set_fov_modifier", 0.0)
	_muzzle_flash_timer = 0.0
	if _muzzle_light != null and is_instance_valid(_muzzle_light):
		_muzzle_light.visible = false
	if _muzzle_flash_mesh != null and is_instance_valid(_muzzle_flash_mesh):
		_muzzle_flash_mesh.visible = false
	_cached_crosshair_phys_frame = -1
	_cached_crosshair_info.clear()


func setup(owner_player: Node3D, aim_camera: Camera3D, cyberdeck: Node3D = null) -> void:
	_owner_player = owner_player
	_aim_camera = aim_camera
	_cyberdeck = cyberdeck


func _game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _get_overcharge_multiplier() -> float:
	var gs: Node = _game_state()
	if gs != null and gs.has_method(&"get_weapon_damage_multiplier"):
		var m: float = float(gs.call(&"get_weapon_damage_multiplier"))
		if is_finite(m) and m > 1.0:
			return m
	return 1.0


func _event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")


func _audio_synth() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/AudioSynthesizer")


func _play_sfx_2d(patch_id: StringName) -> void:
	var audio: Node = _audio_synth()
	if audio != null and audio.has_method(&"play_sfx"):
		audio.call(&"play_sfx", patch_id)


func _play_sfx_3d(patch_id: StringName, world_pos: Vector3, volume_db: float = 0.0, pitch_scale: float = 1.0) -> void:
	var audio: Node = _audio_synth()
	if audio == null:
		return
	if audio.has_method(&"play_sfx_3d"):
		audio.call(&"play_sfx_3d", patch_id, world_pos, volume_db, pitch_scale)
	elif audio.has_method(&"play_sfx"):
		audio.call(&"play_sfx", patch_id)


func _init_fallback_ammo() -> void:
	_fallback_ammo.clear()
	for wid_var: Variant in _specs.keys():
		var wid: StringName = wid_var
		var spec: SchemasScript.WeaponSpec = _specs[wid]
		_fallback_ammo[wid] = {
			"mag": spec.mag_size,
			"reserve": spec.max_reserve,
		}


# ==============================================================================
# Public API (sub_orch_m3a/SCOPE.md & Explorer 2 Blueprint)
# ==============================================================================

static func compute_expected_damage(
	weapon_id: StringName,
	is_weakpoint: bool = false,
	is_frozen: bool = false,
	is_shielded: bool = false
) -> float:
	var specs: Dictionary = SchemasScript.get_default_weapon_specs()
	if not specs.has(weapon_id):
		return 0.0
	var spec: SchemasScript.WeaponSpec = specs[weapon_id]
	var total: float = spec.damage * float(spec.pellet_count)
	if is_weakpoint:
		total *= spec.crit_multiplier
	if is_shielded and spec.shield_multiplier > 1.0:
		total *= spec.shield_multiplier
	if is_frozen and (weapon_id == SchemasScript.WEAPON_COIL_NAILER or weapon_id == SchemasScript.WEAPON_LORENTZ_RAILGUN):
		total *= spec.frozen_multiplier
	return total


func set_combat_enabled(enabled: bool) -> void:
	combat_enabled = enabled
	if not combat_enabled:
		_cancel_transient_actions()


func set_controls_enabled(enabled: bool) -> void:
	set_combat_enabled(enabled)


func set_viewmodel_visible(visible_flag: bool) -> void:
	_viewmodel_visible = visible_flag
	if _scale_pivot != null:
		_scale_pivot.visible = visible_flag


func get_active_weapon_id() -> StringName:
	return _active_weapon_id


func get_ammo_state() -> Dictionary:
	var ammo: Dictionary = _read_ammo(_active_weapon_id)
	var spec: SchemasScript.WeaponSpec = _specs.get(_active_weapon_id, null)
	return {
		"weapon_id": _active_weapon_id,
		"mag": int(ammo.get("mag", 0)),
		"reserve": int(ammo.get("reserve", 0)),
		"mag_size": spec.mag_size if spec != null else 0,
		"is_reloading": _is_reloading,
		"reload_remaining": _reload_remaining,
		"grenade_type": get_active_grenade_type(),
		"grenade_count": get_grenade_count(),
	}


func is_reloading() -> bool:
	return _is_reloading


func is_aiming() -> bool:
	return _is_aiming


func get_ads_blend() -> float:
	return _ads_blend


func get_crosshair_target_info() -> Dictionary:
	var phys_frame: int = Engine.get_physics_frames()
	if phys_frame == _cached_crosshair_phys_frame and not _cached_crosshair_info.is_empty():
		return _cached_crosshair_info.duplicate()

	var info: Dictionary = {
		"kind": &"none",
		"name": "",
		"hp": 0.0,
		"max_hp": 0.0,
		"shield": 0.0,
		"max_shield": 0.0,
		"is_boss": false,
	}
	var aim: Dictionary = _get_aim_ray_basis()
	var origin: Vector3 = aim["origin"] as Vector3
	var dir: Vector3 = aim["dir"] as Vector3
	if origin.is_finite() and dir.is_finite() and dir.length_squared() > 1e-6:
		var hit: Dictionary = _cast_player_ray(origin, dir, MAX_HITSCAN_RANGE)
		if not hit.is_empty():
			var collider: Object = hit.get("collider", null)
			var enemy_node: Node = _find_crosshair_enemy_node(collider)
			if enemy_node != null and is_instance_valid(enemy_node):
				var is_alive_enemy: bool = true
				if enemy_node.has_method(&"is_alive"):
					is_alive_enemy = bool(enemy_node.call(&"is_alive"))
				elif "is_dead" in enemy_node:
					is_alive_enemy = not bool(enemy_node.get("is_dead"))
				if is_alive_enemy:
					info["kind"] = &"enemy"
					info["name"] = _resolve_entity_display_name(enemy_node, false)
					info["hp"] = maxf(0.0, float(enemy_node.get("hp"))) if "hp" in enemy_node else 0.0
					info["max_hp"] = maxf(0.0, float(enemy_node.get("max_hp"))) if "max_hp" in enemy_node else 0.0
					info["shield"] = maxf(0.0, float(enemy_node.get("shield"))) if "shield" in enemy_node else 0.0
					info["max_shield"] = maxf(0.0, float(enemy_node.get("max_shield"))) if "max_shield" in enemy_node else 0.0
					info["is_boss"] = (
						enemy_node.is_in_group(&"boss")
						or ("is_boss" in enemy_node and bool(enemy_node.get("is_boss")))
					)
			else:
				var ally_node: Node = _find_crosshair_ally_node(collider)
				if ally_node != null and is_instance_valid(ally_node):
					info["kind"] = &"ally"
					info["name"] = _resolve_entity_display_name(ally_node, true)

	_cached_crosshair_phys_frame = phys_frame
	_cached_crosshair_info = info
	return info.duplicate()


func get_charge_progress() -> float:
	if _active_weapon_id != SchemasScript.WEAPON_LORENTZ_RAILGUN:
		return 0.0
	var spec: SchemasScript.WeaponSpec = _specs[_active_weapon_id]
	if spec.charge_sec <= 1e-4:
		return 1.0
	return clampf(_railgun_charge_sec / spec.charge_sec, 0.0, 1.0)


func start_railgun_charge() -> bool:
	if not combat_enabled or _is_player_in_vehicle():
		_railgun_charging = false
		_railgun_charge_sec = 0.0
		_railgun_charge_from_input = false
		_update_railgun_charge_visuals(0.0)
		return false
	if _active_weapon_id != SchemasScript.WEAPON_LORENTZ_RAILGUN:
		return false
	if _is_reloading or _fire_cooldown > 0.0:
		return false
	var ammo: Dictionary = _read_ammo(_active_weapon_id)
	if int(ammo["mag"]) <= 0:
		_play_sfx_2d(&"sfx_weapon_dry_fire")
		if int(ammo["reserve"]) > 0:
			reload()
		return false
	if not _railgun_charging:
		_railgun_charging = true
		_railgun_charge_sec = 0.0
		_railgun_charge_from_input = false
		_play_sfx_2d(&"sfx_railgun_charge")
	return true


func update_railgun_charge(delta: float) -> bool:
	if not combat_enabled or _is_player_in_vehicle():
		_railgun_charging = false
		_railgun_charge_sec = 0.0
		_railgun_charge_from_input = false
		_update_railgun_charge_visuals(0.0)
		return false
	if not _railgun_charging or _active_weapon_id != SchemasScript.WEAPON_LORENTZ_RAILGUN:
		return false
	if not is_finite(delta) or delta <= 0.0:
		return false
	var spec: SchemasScript.WeaponSpec = _specs[_active_weapon_id]
	_railgun_charge_sec = minf(_railgun_charge_sec + delta, spec.charge_sec)
	_update_railgun_charge_visuals(get_charge_progress())
	if _railgun_charge_sec >= spec.charge_sec:
		_railgun_charging = false
		_railgun_charge_sec = 0.0
		_railgun_charge_from_input = false
		_update_railgun_charge_visuals(0.0)
		return _discharge_active_weapon()
	return false


func get_weapon_mesh_node(weapon_id: StringName) -> Node3D:
	return _weapon_models.get(weapon_id, null) as Node3D


func get_muzzle_world_position() -> Vector3:
	var muzzle: Marker3D = _weapon_muzzles.get(_active_weapon_id, null) as Marker3D
	if muzzle != null and muzzle.is_inside_tree():
		return muzzle.global_position
	var aim: Dictionary = _get_aim_ray_basis()
	return (aim["origin"] as Vector3) + (aim["dir"] as Vector3) * 0.45


func get_active_grenade_type() -> StringName:
	var gs: Node = _game_state()
	if gs != null:
		var gid: Variant = gs.get(&"active_grenade_id")
		if gid is StringName and SchemasScript.ALL_GRENADE_IDS.has(gid):
			return gid
	return _fallback_grenade_id


func get_grenade_count() -> int:
	var gs: Node = _game_state()
	if gs != null:
		return int(gs.get(&"grenade_count"))
	return _fallback_grenade_count


func get_active_vfx_count() -> int:
	return _active_vfx.size()


func get_active_rail_trail_count() -> int:
	var count: int = 0
	for entry: Dictionary in _active_vfx:
		if StringName(entry.get("kind", &"")) == &"rail_trail":
			count += 1
	return count


func apply_look_sway(delta_yaw: float, delta_pitch: float) -> void:
	if not is_finite(delta_yaw) or not is_finite(delta_pitch):
		return
	_sway_offset.x = clampf(_sway_offset.x - delta_yaw * 0.22, -0.045, 0.045)
	_sway_offset.y = clampf(_sway_offset.y - delta_pitch * 0.18, -0.035, 0.035)


func update_locomotion_state(speed_norm: float, is_grounded: bool, is_sliding: bool) -> void:
	_loco_speed_norm = clampf(speed_norm, 0.0, 1.5) if is_finite(speed_norm) else 0.0
	_loco_grounded = is_grounded
	_loco_sliding = is_sliding


func equip_weapon(weapon_id: StringName, bypass_unlock: bool = false) -> bool:
	if not SchemasScript.ALL_WEAPON_IDS.has(weapon_id) or not _specs.has(weapon_id):
		return false

	var gs: Node = _game_state()
	if gs != null:
		var unlocked: bool = bool(gs.call(&"has_weapon", weapon_id))
		if not unlocked and not bypass_unlock:
			return false
		_cancel_transient_actions()
		_active_weapon_id = weapon_id
		if unlocked:
			# GameState.set_active_weapon ALREADY emits EventBus.weapon_switched ONCE.
			gs.call(&"set_active_weapon", weapon_id)
		else:
			# Bypass unlock: ensure default ammo exists, update active_weapon_id, emit ONCE.
			var cur_ammo: Dictionary = gs.call(&"get_weapon_ammo", weapon_id)
			var spec: SchemasScript.WeaponSpec = _specs[weapon_id]
			if int(cur_ammo.get("mag", 0)) == 0 and int(cur_ammo.get("reserve", 0)) == 0:
				gs.call(&"set_weapon_ammo", weapon_id, spec.mag_size, spec.max_reserve)
				cur_ammo = {"mag": spec.mag_size, "reserve": spec.max_reserve}
			gs.set(&"active_weapon_id", weapon_id)
			var bus: Node = _event_bus()
			if bus != null:
				bus.emit_signal(
					&"weapon_switched",
					weapon_id,
					int(cur_ammo["mag"]),
					int(cur_ammo["reserve"])
				)
	else:
		_cancel_transient_actions()
		_active_weapon_id = weapon_id
		var ammo: Dictionary = _read_ammo(weapon_id)
		var bus_no_gs: Node = _event_bus()
		if bus_no_gs != null:
			bus_no_gs.emit_signal(
				&"weapon_switched",
				weapon_id,
				int(ammo["mag"]),
				int(ammo["reserve"])
			)

	_apply_active_weapon_visibility()
	_raise_timer = _raise_duration
	if _event_bus() == null:
		_play_sfx_2d(&"sfx_weapon_switch")
	return true


func cycle_weapon(step: int = 1) -> StringName:
	var unlocked: Array[StringName] = _get_unlocked_weapons()
	if unlocked.is_empty():
		return _active_weapon_id
	var cur_idx: int = unlocked.find(_active_weapon_id)
	if cur_idx < 0:
		cur_idx = 0
	var count: int = unlocked.size()
	var dir_step: int = 1 if step >= 0 else -1
	var next_idx: int = (cur_idx + dir_step + count) % count
	var target_id: StringName = unlocked[next_idx]
	if target_id != _active_weapon_id:
		equip_weapon(target_id, false)
	return _active_weapon_id


func fire_primary() -> bool:
	if not combat_enabled or _is_player_in_vehicle():
		return false
	if _is_reloading or _fire_cooldown > 0.0:
		return false
	_railgun_charging = false
	_railgun_charge_sec = 0.0
	_railgun_charge_from_input = false
	_update_railgun_charge_visuals(0.0)
	return _discharge_active_weapon()


func fire_secondary() -> bool:
	var aim: Dictionary = _get_aim_ray_basis()
	return _execute_secondary_arc_pin(aim["origin"] as Vector3, aim["dir"] as Vector3)


func fire_secondary_at(aim_world_pos: Vector3) -> bool:
	if not aim_world_pos.is_finite():
		return false
	var aim: Dictionary = _get_aim_ray_basis()
	var aim_origin: Vector3 = aim["origin"] as Vector3
	if not aim_origin.is_finite():
		return false
	var to_target: Vector3 = aim_world_pos - aim_origin
	if to_target.length_squared() <= 1e-8:
		return false
	return _execute_secondary_arc_pin(aim_origin, to_target.normalized())


func _execute_secondary_arc_pin(aim_origin: Vector3, aim_dir: Vector3) -> bool:
	if not combat_enabled or _is_player_in_vehicle():
		return false
	if _active_weapon_id != SchemasScript.WEAPON_COIL_NAILER:
		return false
	if _is_reloading or _secondary_cooldown > 0.0:
		return false
	if not aim_origin.is_finite() or not aim_dir.is_finite() or aim_dir.length_squared() <= 1e-8:
		return false
	var norm_dir: Vector3 = aim_dir.normalized()

	var ammo: Dictionary = _read_ammo(_active_weapon_id)
	var mag: int = int(ammo["mag"])
	var reserve: int = int(ammo["reserve"])
	if mag < ARC_PIN_AMMO_COST:
		_play_sfx_2d(&"sfx_weapon_dry_fire")
		if reserve > 0:
			reload()
		return false

	mag -= ARC_PIN_AMMO_COST
	_write_ammo(_active_weapon_id, mag, reserve)
	_secondary_cooldown = ARC_PIN_COOLDOWN_SEC
	_shot_seq_id += 1

	var muzzle_pos: Vector3 = get_muzzle_world_position()

	var hit: Dictionary = {}
	var hit_end: Vector3 = aim_origin + norm_dir * ARC_PIN_RANGE_M
	var space_state: PhysicsDirectSpaceState3D = _get_space_state()
	if space_state != null:
		var arc_exclude: Array[RID] = _get_owner_exclude_rids()
		for _arc_step: int in range(RAY_PASSTHROUGH_MAX_STEPS):
			var arc_q: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
				aim_origin,
				hit_end,
				PhysicsLayersScript.MASK_PROJ_PLAYER,
				arc_exclude,
				true,
				true
			)
			arc_q.hit_from_inside = true
			var arc_hit: Dictionary = space_state.intersect_ray(arc_q)
			if arc_hit.is_empty():
				break
			var arc_rid: Variant = arc_hit.get("rid", RID())
			var arc_col: Object = arc_hit.get("collider", null)
			if arc_col == null or not is_instance_valid(arc_col) or _is_non_combat_area(arc_col):
				if arc_rid is RID and (arc_rid as RID).is_valid() and not arc_exclude.has(arc_rid as RID):
					arc_exclude.append(arc_rid as RID)
					continue
				break
			if _is_same_or_related_to_owner(arc_col):
				if arc_rid is RID and (arc_rid as RID).is_valid() and not arc_exclude.has(arc_rid as RID):
					arc_exclude.append(arc_rid as RID)
					continue
				break
			hit = arc_hit
			break

	if not hit.is_empty():
		hit_end = hit.get("position", hit_end)
		var resolved: Dictionary = _resolve_hit_target(hit.get("collider", null))
		var target_owner: Node = resolved["owner"]
		var is_wp: bool = bool(resolved["is_weakpoint"])
		if target_owner != null and is_instance_valid(target_owner):
			var primary_id: int = target_owner.get_instance_id()
			var target_wet: bool = _is_target_wet(target_owner)
			if is_wp:
				_notify_weakpoint_hit(target_owner, hit_end)
			else:
				_clear_weakpoint_hit(target_owner)
			if target_owner.has_method(&"apply_damage"):
				var oc: float = _get_overcharge_multiplier()
				var arc_dmg: float = ARC_PIN_DAMAGE * oc if oc > 1.0 else ARC_PIN_DAMAGE
				target_owner.call(&"apply_damage", arc_dmg, hit_end, _owner_player, &"emp", is_wp)
			if is_instance_valid(target_owner) and target_owner.has_method(&"apply_emp"):
				target_owner.call(&"apply_emp", ARC_PIN_STUN_SEC, 0.0, _owner_player)
			if target_wet:
				_chain_arc_pin_shock(hit_end, primary_id)

	_spawn_beam_vfx(
		muzzle_pos,
		hit_end,
		0.018,
		COL_CRYO_CYAN.lerp(COL_GOLD_HDR, 0.35),
		3.6,
		ARC_BEAM_DURATION_SEC,
		&"arc_beam"
	)

	_trigger_weapon_kick(0.055, 0.032, 0.008, 0.16)
	_led_flare_timer = 0.25
	_flash_muzzle(COL_CRYO_CYAN, 2.6)

	var bus: Node = _event_bus()
	if bus != null:
		bus.emit_signal(&"weapon_fired", _active_weapon_id, muzzle_pos, mag, reserve)
	else:
		_play_sfx_3d(&"sfx_coil_arc_pin", muzzle_pos)
	return true


func reload() -> bool:
	if not combat_enabled or _is_player_in_vehicle() or _is_reloading:
		return false
	var spec: SchemasScript.WeaponSpec = _specs.get(_active_weapon_id, null)
	if spec == null:
		return false
	var ammo: Dictionary = _read_ammo(_active_weapon_id)
	var mag: int = int(ammo["mag"])
	var reserve: int = int(ammo["reserve"])
	if mag >= spec.mag_size or reserve <= 0:
		return false

	_railgun_charging = false
	_railgun_charge_sec = 0.0
	_railgun_charge_from_input = false
	_update_railgun_charge_visuals(0.0)
	_is_reloading = true
	_reload_total = maxf(0.1, spec.reload_sec)
	_reload_remaining = _reload_total
	_play_sfx_2d(&"sfx_weapon_reload")
	return true


func toggle_grenade_type() -> StringName:
	var gs: Node = _game_state()
	var new_id: StringName
	if gs != null and gs.has_method(&"toggle_grenade_type"):
		new_id = gs.call(&"toggle_grenade_type") as StringName
	else:
		if _fallback_grenade_id == SchemasScript.GRENADE_EMP:
			_fallback_grenade_id = SchemasScript.GRENADE_THERMITE
		else:
			_fallback_grenade_id = SchemasScript.GRENADE_EMP
		new_id = _fallback_grenade_id
	_play_sfx_2d(&"sfx_weapon_switch")
	return new_id


func throw_grenade() -> bool:
	if not combat_enabled or _is_player_in_vehicle() or _grenade_cooldown > 0.0:
		return false
	var count: int = get_grenade_count()
	if count <= 0:
		_play_sfx_2d(&"sfx_weapon_dry_fire")
		return false

	var gtype: StringName = get_active_grenade_type()
	var gs: Node = _game_state()
	if gs != null:
		gs.set(&"grenade_count", maxi(0, count - 1))
	else:
		_fallback_grenade_count = maxi(0, count - 1)
	_grenade_cooldown = GRENADE_THROW_COOLDOWN_SEC

	var aim: Dictionary = _get_aim_ray_basis()
	var origin: Vector3 = (aim["origin"] as Vector3) + (aim["dir"] as Vector3) * 0.65
	var velocity: Vector3 = (aim["dir"] as Vector3) * GRENADE_THROW_SPEED + Vector3.UP * GRENADE_THROW_UP_SPEED

	_play_sfx_3d(&"sfx_grenade_throw", origin)

	var pm: Node = _get_projectile_manager()
	if pm != null and pm.has_method(&"spawn_grenade"):
		pm.call(&"spawn_grenade", origin, velocity, gtype, _owner_player)
		return true

	# Standalone ballistic grenade with world-space Layer-1 visual orb
	var orb: MeshInstance3D = _spawn_grenade_orb(origin, gtype)
	_active_grenades.append({
		"pos": origin,
		"vel": velocity,
		"type": gtype,
		"fuse": GRENADE_FUSE_SEC,
		"node": orb,
	})
	return true


func detonate_grenade_at(world_pos: Vector3, grenade_type: StringName = &"") -> int:
	var fallback_pos: Vector3 = global_position if is_inside_tree() else position
	var safe_pos: Vector3 = world_pos if world_pos.is_finite() else fallback_pos
	var gtype: StringName = grenade_type if grenade_type != &"" else get_active_grenade_type()

	var pm: Node = _get_projectile_manager()
	if gtype == SchemasScript.GRENADE_EMP:
		var hit_count: int = 0
		if pm != null and pm.has_method(&"detonate_emp"):
			hit_count = int(pm.call(
				&"detonate_emp", safe_pos, GRENADE_EMP_RADIUS, GRENADE_EMP_STUN_SEC, GRENADE_EMP_DAMAGE, _owner_player
			))
		else:
			var targets: Array[Node3D] = _find_radius_targets(safe_pos, GRENADE_EMP_RADIUS, true)
			for target: Node3D in targets:
				if target.has_method(&"apply_emp"):
					target.call(&"apply_emp", GRENADE_EMP_STUN_SEC, GRENADE_EMP_DAMAGE, _owner_player)
					hit_count += 1
				elif target.has_method(&"apply_damage"):
					target.call(&"apply_damage", GRENADE_EMP_DAMAGE, safe_pos, _owner_player, &"emp", false)
					hit_count += 1
			_start_global_emp_wave(safe_pos)
			_spawn_blast_sphere_vfx(safe_pos, GRENADE_EMP_RADIUS * 0.45, COL_CRYO_CYAN, 3.4, EMP_WAVE_DURATION_SEC, &"emp_ring")
			var bus: Node = _event_bus()
			if bus != null:
				bus.emit_signal(&"emp_detonated", safe_pos, GRENADE_EMP_RADIUS)
			else:
				_play_sfx_3d(&"sfx_emp_blast", safe_pos)
		_add_proximity_trauma(safe_pos, 22.0, 0.45)
		return hit_count

	# Thermite blast
	var therm_hits: int = 0
	if pm != null and pm.has_method(&"detonate_thermite"):
		therm_hits = int(pm.call(
			&"detonate_thermite", safe_pos, GRENADE_THERMITE_RADIUS, GRENADE_THERMITE_DAMAGE, _owner_player
		))
	else:
		var targets_t: Array[Node3D] = _find_radius_targets(safe_pos, GRENADE_THERMITE_RADIUS, true)
		for target_t: Node3D in targets_t:
			if target_t.has_method(&"apply_damage"):
				target_t.call(&"apply_damage", GRENADE_THERMITE_DAMAGE, safe_pos, _owner_player, &"thermite", false)
				therm_hits += 1
		_spawn_blast_sphere_vfx(safe_pos, GRENADE_THERMITE_RADIUS * 0.35, COL_THERMITE_ORANGE, 4.2, THERMITE_FLASH_DURATION_SEC, &"thermite_flash")
		_play_sfx_3d(&"sfx_grenade_thermite", safe_pos)
	_add_proximity_trauma(safe_pos, 18.0, 0.50)
	return therm_hits


# ==============================================================================
# Input, Physics & Viewmodel Animation Loops
# ==============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if not combat_enabled or _is_player_in_vehicle():
		return

	if event.is_action_pressed(&"weapon_1"):
		equip_weapon(SchemasScript.WEAPON_COIL_NAILER, false)
	elif event.is_action_pressed(&"weapon_2"):
		equip_weapon(SchemasScript.WEAPON_CRYO_SCATTER, false)
	elif event.is_action_pressed(&"weapon_3"):
		equip_weapon(SchemasScript.WEAPON_ZUCROW_CARBINE, false)
	elif event.is_action_pressed(&"weapon_4"):
		equip_weapon(SchemasScript.WEAPON_LORENTZ_RAILGUN, false)
	elif event.is_action_pressed(&"weapon_next"):
		if not _is_cyberdeck_visor_active():
			cycle_weapon(1)
	elif event.is_action_pressed(&"weapon_prev"):
		if not _is_cyberdeck_visor_active():
			cycle_weapon(-1)
	elif event.is_action_pressed(&"reload"):
		reload()
	elif event.is_action_pressed(&"toggle_grenade"):
		toggle_grenade_type()
	elif event.is_action_pressed(&"throw_grenade"):
		throw_grenade()
	elif event.is_action_pressed(&"fire_primary"):
		if not (event is InputEventMouseButton) or _can_accept_interactive_mouse_fire():
			var spec_p: SchemasScript.WeaponSpec = _specs.get(_active_weapon_id, null)
			if spec_p != null and not spec_p.is_full_auto and _active_weapon_id != SchemasScript.WEAPON_LORENTZ_RAILGUN:
				_fire_input_buffer = FIRE_BUFFER_SEC
	elif event.is_action_pressed(&"fire_secondary"):
		if not (event is InputEventMouseButton) or _can_accept_interactive_mouse_fire():
			if _active_weapon_id == SchemasScript.WEAPON_COIL_NAILER:
				fire_secondary()


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	if _fire_cooldown > 0.0:
		_fire_cooldown = maxf(0.0, _fire_cooldown - delta)
	if _secondary_cooldown > 0.0:
		_secondary_cooldown = maxf(0.0, _secondary_cooldown - delta)
	if _grenade_cooldown > 0.0:
		_grenade_cooldown = maxf(0.0, _grenade_cooldown - delta)
	if _spread_heat > 0.0:
		_spread_heat = maxf(0.0, _spread_heat - 3.5 * delta)

	if _is_reloading:
		_reload_remaining -= delta
		if _reload_remaining <= 0.0:
			_complete_reload()

	# Interactive primary fire, semi-auto input buffer, ADS focus & railgun charge handling
	var can_mouse_fire: bool = _can_accept_interactive_mouse_fire()
	if combat_enabled and not _is_player_in_vehicle():
		_is_aiming = (
			not _is_reloading
			and _supports_aim_focus()
			and can_mouse_fire
			and Input.is_action_pressed(&"fire_secondary")
		)
		var spec: SchemasScript.WeaponSpec = _specs.get(_active_weapon_id, null)
		if spec != null:
			if _active_weapon_id == SchemasScript.WEAPON_LORENTZ_RAILGUN:
				_fire_input_buffer = 0.0
				if can_mouse_fire and Input.is_action_pressed(&"fire_primary") and not _is_reloading and _fire_cooldown <= 0.0:
					if not _railgun_charging:
						if start_railgun_charge():
							_railgun_charge_from_input = true
					else:
						update_railgun_charge(delta)
				elif _railgun_charging and _railgun_charge_from_input:
					_railgun_charging = false
					_railgun_charge_sec = 0.0
					_railgun_charge_from_input = false
					_update_railgun_charge_visuals(0.0)
			elif spec.is_full_auto:
				_fire_input_buffer = 0.0
				if can_mouse_fire and Input.is_action_pressed(&"fire_primary"):
					fire_primary()
			else:
				if can_mouse_fire and Input.is_action_just_pressed(&"fire_primary"):
					_fire_input_buffer = FIRE_BUFFER_SEC
				elif not can_mouse_fire:
					_fire_input_buffer = 0.0
				if _fire_input_buffer > 0.0 and not _is_reloading and _fire_cooldown <= 0.0:
					if fire_primary():
						_fire_input_buffer = 0.0
				if _fire_input_buffer > 0.0:
					_fire_input_buffer = maxf(0.0, _fire_input_buffer - delta)
	else:
		_is_aiming = false
		_fire_input_buffer = 0.0

	_step_active_grenades(delta)
	_step_global_emp_wave(delta)
	_step_active_vfx(delta)


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	var decay: float = 1.0 - exp(-12.0 * delta)
	_sway_offset = _sway_offset.lerp(Vector2.ZERO, decay)
	_recoil_z = lerpf(_recoil_z, 0.0, 1.0 - exp(-16.0 * delta))
	_recoil_pitch = lerpf(_recoil_pitch, 0.0, 1.0 - exp(-14.0 * delta))

	var ads_target: float = 1.0 if (_is_aiming and combat_enabled and not _is_player_in_vehicle() and not _is_reloading) else 0.0
	_ads_blend = lerpf(_ads_blend, ads_target, 1.0 - exp(-ADS_BLEND_SPEED * delta))
	if absf(_ads_blend - ads_target) < 0.001:
		_ads_blend = ads_target
	if _ads_blend > 0.0 or _ads_fov_applied:
		if _aim_camera != null and is_instance_valid(_aim_camera) and _aim_camera.has_method(&"set_fov_modifier"):
			_aim_camera.call(&"set_fov_modifier", ADS_FOV_OFFSET_DEG * _ads_blend)
		_ads_fov_applied = (_ads_blend > 0.0)

	if _raise_timer > 0.0:
		_raise_timer = maxf(0.0, _raise_timer - delta)
	if _pump_timer > 0.0:
		_pump_timer = maxf(0.0, _pump_timer - delta)
	if _led_flare_timer > 0.0:
		_led_flare_timer = maxf(0.0, _led_flare_timer - delta)
	if _muzzle_flash_timer > 0.0:
		_muzzle_flash_timer = maxf(0.0, _muzzle_flash_timer - delta)
		var flash_alive: bool = (_muzzle_flash_timer > 0.0)
		var flash_t: float = clampf(_muzzle_flash_timer / MUZZLE_FLASH_DURATION_SEC, 0.0, 1.0)
		if _muzzle_light != null:
			_muzzle_light.visible = flash_alive
			if flash_alive:
				_muzzle_light.light_energy = _muzzle_flash_base_energy * flash_t
		if _muzzle_flash_mesh != null:
			_muzzle_flash_mesh.visible = flash_alive
			if flash_alive:
				var s_cur: float = _muzzle_flash_base_scale * lerpf(0.45, 1.0, flash_t)
				_muzzle_flash_mesh.scale = Vector3.ONE * s_cur
				if _muzzle_flash_mat != null:
					var c_f: Color = _muzzle_flash_base_color
					c_f.a = 0.95 * flash_t
					_muzzle_flash_mat.albedo_color = c_f
					_muzzle_flash_mat.emission_energy_multiplier = _muzzle_flash_base_energy * 2.4 * flash_t
	else:
		if _muzzle_light != null and _muzzle_light.visible:
			_muzzle_light.visible = false
		if _muzzle_flash_mesh != null and _muzzle_flash_mesh.visible:
			_muzzle_flash_mesh.visible = false

	_update_dynamic_weapon_materials()
	_update_animated_parts()
	_update_pose_transform(delta)


# ==============================================================================
# Core Firing & Damage Resolution
# ==============================================================================

func _discharge_active_weapon() -> bool:
	var spec: SchemasScript.WeaponSpec = _specs.get(_active_weapon_id, null)
	if spec == null:
		return false

	var ammo: Dictionary = _read_ammo(_active_weapon_id)
	var mag: int = int(ammo["mag"])
	var reserve: int = int(ammo["reserve"])
	if mag <= 0:
		_play_sfx_2d(&"sfx_weapon_dry_fire")
		if reserve > 0:
			reload()
		return false

	mag -= 1
	_write_ammo(_active_weapon_id, mag, reserve)
	_fire_cooldown = 1.0 / maxf(0.1, spec.fire_rate_hz)
	_shot_seq_id += 1

	var aim: Dictionary = _get_aim_ray_basis()
	var aim_origin: Vector3 = aim["origin"]
	var aim_dir: Vector3 = aim["dir"]
	var muzzle_pos: Vector3 = get_muzzle_world_position()

	match _active_weapon_id:
		SchemasScript.WEAPON_COIL_NAILER:
			_fire_coil_nailer(spec, aim_origin, aim_dir, muzzle_pos)
			_trigger_weapon_kick(0.042, 0.018, 0.005, 0.08)
			_flash_muzzle(COL_AMBER_LED, 2.0)
		SchemasScript.WEAPON_CRYO_SCATTER:
			_fire_cryo_scatter(spec, aim_origin, aim_dir, muzzle_pos)
			_pump_timer = 0.42
			_led_flare_timer = 0.22
			_trigger_weapon_kick(0.085, 0.055, 0.012, 0.24)
			_flash_muzzle(COL_CRYO_CYAN, 2.4)
		SchemasScript.WEAPON_ZUCROW_CARBINE:
			_fire_zucrow_carbine(spec, aim_origin, aim_dir, muzzle_pos)
			_led_flare_timer = 0.12
			_trigger_weapon_kick(0.032, 0.014, 0.008, 0.06)
			_flash_muzzle(COL_PLASMA_BLUE, 1.9)
		SchemasScript.WEAPON_LORENTZ_RAILGUN:
			_fire_lorentz_railgun(spec, aim_origin, aim_dir, muzzle_pos)
			_led_flare_timer = 0.35
			_trigger_weapon_kick(0.115, 0.085, 0.010, 0.42)
			_flash_muzzle(COL_GOLD_HDR, 3.4)

	_spread_heat = clampf(_spread_heat + 0.28, 0.0, 1.0)

	var bus: Node = _event_bus()
	if bus != null:
		bus.emit_signal(&"weapon_fired", _active_weapon_id, muzzle_pos, mag, reserve)
	else:
		_play_sfx_3d(spec.sfx_patch_id, muzzle_pos)
	return true


func _resolve_projectile_launch(
	aim_origin: Vector3,
	aim_dir: Vector3,
	muzzle_pos: Vector3
) -> Dictionary:
	var aim_hit: Dictionary = _cast_player_ray(aim_origin, aim_dir, MAX_HITSCAN_RANGE)
	var aim_point: Vector3 = aim_origin + aim_dir * 100.0
	if not aim_hit.is_empty():
		var hp_var: Variant = aim_hit.get("position", aim_point)
		if hp_var is Vector3 and (hp_var as Vector3).is_finite():
			aim_point = hp_var as Vector3

	var spawn_origin: Vector3 = muzzle_pos
	var use_eye_origin: bool = (aim_origin.distance_to(aim_point) < 1.5)
	if not use_eye_origin:
		var eye_to_muzzle: Vector3 = muzzle_pos - aim_origin
		if eye_to_muzzle.length_squared() > 0.0004:
			var space_state: PhysicsDirectSpaceState3D = _get_space_state()
			if space_state != null:
				var ob_exclude: Array[RID] = _get_owner_exclude_rids()
				for _ob_step: int in range(RAY_PASSTHROUGH_MAX_STEPS):
					var ob_q: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
						aim_origin,
						muzzle_pos,
						PhysicsLayersScript.MASK_PROJ_PLAYER,
						ob_exclude,
						true,
						true
					)
					ob_q.hit_from_inside = true
					var ob_hit: Dictionary = space_state.intersect_ray(ob_q)
					if ob_hit.is_empty():
						break
					var ob_col: Object = ob_hit.get("collider", null)
					if ob_col == null or not is_instance_valid(ob_col) or _is_non_combat_area(ob_col):
						var ob_rid: Variant = ob_hit.get("rid", RID())
						if ob_rid is RID and (ob_rid as RID).is_valid():
							ob_exclude.append(ob_rid as RID)
							continue
						break
					use_eye_origin = true
					break
	if use_eye_origin:
		spawn_origin = aim_origin

	var to_aim: Vector3 = aim_point - spawn_origin
	var base_dir: Vector3 = to_aim.normalized() if to_aim.length_squared() > 1e-6 else aim_dir
	return {
		"origin": spawn_origin,
		"dir": base_dir,
	}


func _fire_coil_nailer(
	spec: SchemasScript.WeaponSpec,
	aim_origin: Vector3,
	aim_dir: Vector3,
	muzzle_pos: Vector3
) -> void:
	var oc: float = _get_overcharge_multiplier()
	var dmg: float = spec.damage * oc if oc > 1.0 else spec.damage
	var pm: Node = _get_projectile_manager()
	if pm != null and pm.has_method(&"spawn_projectile"):
		var launch: Dictionary = _resolve_projectile_launch(aim_origin, aim_dir, muzzle_pos)
		var spawn_origin: Vector3 = launch["origin"]
		var base_dir: Vector3 = launch["dir"]
		var pm_shot_dir: Vector3 = _apply_bloom_spread(base_dir, spec.spread_deg)
		pm.call(
			&"spawn_projectile",
			spawn_origin,
			pm_shot_dir,
			spec.muzzle_speed,
			dmg,
			_owner_player,
			true,
			&"kinetic",
			{"crit_multiplier": spec.crit_multiplier, "weapon_id": spec.id}
		)
		return

	var shot_dir: Vector3 = _apply_bloom_spread(aim_dir, spec.spread_deg)
	var hit: Dictionary = _cast_player_ray(aim_origin, shot_dir, MAX_HITSCAN_RANGE)
	if not hit.is_empty():
		_apply_hit_damage(hit, dmg, &"kinetic")


func _fire_cryo_scatter(
	spec: SchemasScript.WeaponSpec,
	aim_origin: Vector3,
	aim_dir: Vector3,
	muzzle_pos: Vector3
) -> void:
	var oc: float = _get_overcharge_multiplier()
	var dmg: float = spec.damage * oc if oc > 1.0 else spec.damage
	var pellet_count: int = maxi(1, spec.pellet_count)
	var pm: Node = _get_projectile_manager()
	if pm != null and pm.has_method(&"spawn_projectile"):
		var launch: Dictionary = _resolve_projectile_launch(aim_origin, aim_dir, muzzle_pos)
		var spawn_origin: Vector3 = launch["origin"]
		var base_dir: Vector3 = launch["dir"]
		var pm_pellet_dirs: Array[Vector3] = _build_scatter_directions(base_dir, pellet_count, spec.spread_deg)
		for p_dir: Vector3 in pm_pellet_dirs:
			pm.call(
				&"spawn_projectile",
				spawn_origin,
				p_dir,
				spec.muzzle_speed,
				dmg,
				_owner_player,
				true,
				&"cryo",
				{
					"applies_cryo": true,
					"cryo_stacks": 1.0,
					"cryo_shot_id": _shot_seq_id,
					"weapon_id": spec.id,
				}
			)
		return

	# Standalone Jolt fallback: every hitting pellet deals 14.0 cryo dmg,
	# and each unique enemy receives EXACTLY 1.0 cryo stack per shot (2 shots -> BRITTLE_FROZEN).
	var pellet_dirs: Array[Vector3] = _build_scatter_directions(aim_dir, pellet_count, spec.spread_deg)
	var cryo_applied_ids: Dictionary = {}
	var shot_wp_ids: Dictionary = {}
	for p_dir: Vector3 in pellet_dirs:
		var hit: Dictionary = _cast_player_ray(aim_origin, p_dir, CRYO_FALLBACK_RANGE)
		if hit.is_empty():
			continue
		var resolved: Dictionary = _resolve_hit_target(hit.get("collider", null))
		var target_owner: Node = resolved["owner"]
		var is_wp: bool = bool(resolved["is_weakpoint"])
		var hit_pos: Vector3 = hit.get("position", aim_origin + p_dir * 4.0)
		if target_owner == null or not is_instance_valid(target_owner):
			continue
		var oid: int = target_owner.get_instance_id()
		if is_wp:
			shot_wp_ids[oid] = true
			_notify_weakpoint_hit(target_owner, hit_pos)
		elif not shot_wp_ids.has(oid):
			_clear_weakpoint_hit(target_owner)
		if target_owner.has_method(&"apply_damage"):
			target_owner.call(&"apply_damage", dmg, hit_pos, _owner_player, &"cryo", is_wp)
		if is_instance_valid(target_owner) and target_owner.has_method(&"apply_cryo"):
			if not cryo_applied_ids.has(oid):
				cryo_applied_ids[oid] = true
				target_owner.call(&"apply_cryo", 1.0, _owner_player)


func _fire_zucrow_carbine(
	spec: SchemasScript.WeaponSpec,
	aim_origin: Vector3,
	aim_dir: Vector3,
	muzzle_pos: Vector3
) -> void:
	var oc: float = _get_overcharge_multiplier()
	var dmg: float = spec.damage * oc if oc > 1.0 else spec.damage
	var pm: Node = _get_projectile_manager()
	if pm != null and pm.has_method(&"spawn_projectile"):
		var launch: Dictionary = _resolve_projectile_launch(aim_origin, aim_dir, muzzle_pos)
		var spawn_origin: Vector3 = launch["origin"]
		var base_dir: Vector3 = launch["dir"]
		var pm_shot_dir: Vector3 = _apply_bloom_spread(base_dir, spec.spread_deg)
		pm.call(
			&"spawn_projectile",
			spawn_origin,
			pm_shot_dir,
			spec.muzzle_speed,
			dmg,
			_owner_player,
			true,
			&"plasma",
			{
				"shield_multiplier": spec.shield_multiplier,
				"crit_multiplier": spec.crit_multiplier,
				"weapon_id": spec.id,
			}
		)
		return

	var shot_dir: Vector3 = _apply_bloom_spread(aim_dir, spec.spread_deg)
	var hit: Dictionary = _cast_player_ray(aim_origin, shot_dir, MAX_HITSCAN_RANGE)
	if not hit.is_empty():
		_apply_hit_damage(hit, dmg, &"plasma")


func _fire_lorentz_railgun(
	spec: SchemasScript.WeaponSpec,
	aim_origin: Vector3,
	aim_dir: Vector3,
	muzzle_pos: Vector3
) -> void:
	var oc: float = _get_overcharge_multiplier()
	var dmg: float = spec.damage * oc if oc > 1.0 else spec.damage
	var beam_end: Vector3 = aim_origin + aim_dir * MAX_HITSCAN_RANGE
	var pm: Node = _get_projectile_manager()
	if pm != null and pm.has_method(&"fire_hitscan_rail"):
		var hits_var: Variant
		if _pm_rail_accepts_visual_origin(pm):
			hits_var = pm.call(
				&"fire_hitscan_rail",
				aim_origin,
				aim_dir,
				MAX_HITSCAN_RANGE,
				dmg,
				_owner_player,
				spec.pierce_count,
				true,
				&"railgun",
				muzzle_pos
			)
		else:
			hits_var = pm.call(
				&"fire_hitscan_rail",
				aim_origin,
				aim_dir,
				MAX_HITSCAN_RANGE,
				dmg,
				_owner_player,
				spec.pierce_count,
				true,
				&"railgun"
			)
		# ProjectileManager.fire_hitscan_rail already spawns its pooled gold rail trail;
		# only spawn WeaponRig's fallback beam if a minimal stub PM has no trail spawner.
		if not pm.has_method(&"_spawn_trail"):
			if hits_var is Array and not (hits_var as Array).is_empty():
				var last_hit: Variant = (hits_var as Array)[(hits_var as Array).size() - 1]
				if last_hit is Dictionary and last_hit.has("position"):
					var lp: Variant = last_hit["position"]
					if lp is Vector3 and (lp as Vector3).is_finite():
						beam_end = lp as Vector3
			_spawn_beam_vfx(muzzle_pos, beam_end, 0.028, COL_GOLD_HDR, 3.8, RAIL_TRAIL_DURATION_SEC, &"rail_trail")
		return

	# Standalone Jolt piercing loop: penetrates up to spec.pierce_count (3) unique damageable targets,
	# terminates immediately on solid non-damageable static wall geometry.
	var space_state: PhysicsDirectSpaceState3D = _get_space_state()
	if space_state != null:
		var exclude_rids: Array[RID] = _get_owner_exclude_rids()
		var damaged_owner_ids: Dictionary = {}
		var pierced_count: int = 0
		var ray_from: Vector3 = aim_origin
		var ray_end: Vector3 = aim_origin + aim_dir * MAX_HITSCAN_RANGE
		var max_pierce: int = maxi(1, spec.pierce_count)

		for _step: int in range(RAY_PASSTHROUGH_MAX_STEPS):
			if pierced_count >= max_pierce:
				break
			if ray_from.distance_squared_to(ray_end) <= 0.0025:
				break
			var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
				ray_from, ray_end, PhysicsLayersScript.MASK_PROJ_PLAYER, exclude_rids, true, true
			)
			var hit: Dictionary = space_state.intersect_ray(query)
			if hit.is_empty():
				break
			var hit_pos: Vector3 = hit.get("position", ray_end)
			var hit_rid: Variant = hit.get("rid", RID())
			if hit_rid is RID and (hit_rid as RID).is_valid():
				exclude_rids.append(hit_rid as RID)

			var collider: Object = hit.get("collider", null)
			if collider == null or not is_instance_valid(collider) or _is_non_combat_area(collider):
				continue
			var resolved: Dictionary = _resolve_hit_target(collider)
			var target_owner: Node = resolved["owner"]
			var is_wp: bool = bool(resolved["is_weakpoint"])

			if target_owner == null or not target_owner.has_method(&"apply_damage"):
				# Solid world static wall / obstacle halts the rail slug immediately.
				beam_end = hit_pos
				break

			var oid: int = target_owner.get_instance_id()
			if not damaged_owner_ids.has(oid):
				var use_hit_pos: Vector3 = hit_pos
				if not is_wp:
					# Targeted area-only probe along the same ray for a recessed weakpoint Area3D
					# sitting inside this enemy's body collider (preserves 1 pierce slot & 1 damage call).
					var wp_probe_from: Vector3 = hit_pos - aim_dir * 0.05
					var wp_probe_to: Vector3 = hit_pos + aim_dir * 1.50
					var wp_exclude: Array[RID] = _get_owner_exclude_rids()
					for _wp_step: int in range(12):
						var wp_q: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
							wp_probe_from,
							wp_probe_to,
							PhysicsLayersScript.MASK_PROJ_PLAYER,
							wp_exclude,
							true,
							false
						)
						wp_q.hit_from_inside = true
						var wp_hit: Dictionary = space_state.intersect_ray(wp_q)
						if wp_hit.is_empty():
							break
						var wp_rid: Variant = wp_hit.get("rid", RID())
						if wp_rid is RID and (wp_rid as RID).is_valid():
							wp_exclude.append(wp_rid as RID)
						var wp_collider: Object = wp_hit.get("collider", null)
						if wp_collider == null or not is_instance_valid(wp_collider) or _is_non_combat_area(wp_collider):
							continue
						var wp_res: Dictionary = _resolve_hit_target(wp_collider)
						var wp_owner: Node = wp_res["owner"]
						if bool(wp_res["is_weakpoint"]) and wp_owner != null and wp_owner.get_instance_id() == oid:
							is_wp = true
							var raw_wp_pos: Variant = wp_hit.get("position", hit_pos)
							if raw_wp_pos is Vector3 and (raw_wp_pos as Vector3).is_finite():
								use_hit_pos = raw_wp_pos as Vector3
							if wp_rid is RID and (wp_rid as RID).is_valid():
								exclude_rids.append(wp_rid as RID)
							break
						if wp_owner != null and wp_owner.get_instance_id() != oid:
							break

				damaged_owner_ids[oid] = true
				if is_wp:
					_notify_weakpoint_hit(target_owner, use_hit_pos)
				else:
					_clear_weakpoint_hit(target_owner)
				target_owner.call(&"apply_damage", dmg, use_hit_pos, _owner_player, &"railgun", is_wp)
				pierced_count += 1
				beam_end = use_hit_pos

			ray_from = hit_pos + aim_dir * 0.02

	_spawn_beam_vfx(muzzle_pos, beam_end, 0.028, COL_GOLD_HDR, 3.8, RAIL_TRAIL_DURATION_SEC, &"rail_trail")


func _apply_hit_damage(hit: Dictionary, base_damage: float, damage_type: StringName) -> void:
	var collider: Object = hit.get("collider", null)
	var hit_pos: Vector3 = hit.get("position", Vector3.ZERO)
	var resolved: Dictionary = _resolve_hit_target(collider)
	var target_owner: Node = resolved["owner"]
	var is_wp: bool = bool(resolved["is_weakpoint"])
	if target_owner == null or not target_owner.has_method(&"apply_damage"):
		return
	if is_wp:
		_notify_weakpoint_hit(target_owner, hit_pos)
	else:
		_clear_weakpoint_hit(target_owner)
	target_owner.call(&"apply_damage", base_damage, hit_pos, _owner_player, damage_type, is_wp)


func _resolve_hit_target(collider: Object) -> Dictionary:
	var result: Dictionary = {
		"owner": null,
		"is_weakpoint": false,
		"weakpoint_multiplier": 2.0,
	}
	if collider == null or not is_instance_valid(collider) or not (collider is Node) or _is_non_combat_area(collider):
		return result

	var node: Node = collider as Node
	var is_wp: bool = node.is_in_group(&"weakpoint") or (
		node.has_meta(&"is_weakpoint") and bool(node.get_meta(&"is_weakpoint"))
	)
	result["is_weakpoint"] = is_wp
	if node.has_meta(&"weakpoint_multiplier"):
		result["weakpoint_multiplier"] = float(node.get_meta(&"weakpoint_multiplier", 2.0))

	# 1. Explicit damage_owner metadata
	if node.has_meta(&"damage_owner"):
		var raw_owner: Variant = node.get_meta(&"damage_owner")
		if is_instance_valid(raw_owner) and raw_owner is Node:
			result["owner"] = raw_owner
			return result
		if raw_owner is NodePath:
			var resolved_path: Node = node.get_node_or_null(raw_owner as NodePath)
			if resolved_path != null:
				result["owner"] = resolved_path
				return result

	# 2. Walk up parents (max 4 hops) for first node implementing apply_damage
	var cur: Node = node
	for _hop: int in range(5):
		if cur == null:
			break
		if cur.has_method(&"apply_damage"):
			result["owner"] = cur
			return result
		cur = cur.get_parent()

	return result


func _notify_weakpoint_hit(target_owner: Node, hit_pos: Vector3) -> void:
	if _cyberdeck != null and _cyberdeck.has_method(&"register_weakpoint_hit"):
		_cyberdeck.call(&"register_weakpoint_hit", target_owner, hit_pos)


func _clear_weakpoint_hit(target_owner: Node) -> void:
	if _cyberdeck != null and _cyberdeck.has_method(&"clear_weakpoint_hit"):
		_cyberdeck.call(&"clear_weakpoint_hit", target_owner)


func _is_target_wet(target: Node) -> bool:
	if _get_effective_rain_wetness() > WET_THRESHOLD:
		return true
	if target == null:
		return false
	if target.has_method(&"is_wet") and bool(target.call(&"is_wet")):
		return true
	if target.has_meta(&"is_wet") and bool(target.get_meta(&"is_wet")):
		return true
	return false


func _chain_arc_pin_shock(origin_pos: Vector3, primary_id: int) -> void:
	var candidates: Array[Node3D] = _find_radius_targets(origin_pos, ARC_PIN_CHAIN_RADIUS, false)
	var filtered: Array[Node3D] = []
	for cand: Node3D in candidates:
		if not is_instance_valid(cand) or not cand.is_inside_tree():
			continue
		if cand.get_instance_id() == primary_id:
			continue
		var dead_var: Variant = cand.get(&"is_dead")
		if dead_var is bool and bool(dead_var):
			continue
		filtered.append(cand)

	filtered.sort_custom(func(a: Node3D, b: Node3D) -> bool:
		return a.global_position.distance_squared_to(origin_pos) < b.global_position.distance_squared_to(origin_pos)
	)

	var chained: int = 0
	var oc: float = _get_overcharge_multiplier()
	var chain_dmg: float = ARC_PIN_DAMAGE * oc if oc > 1.0 else ARC_PIN_DAMAGE
	for target: Node3D in filtered:
		if chained >= ARC_PIN_MAX_CHAINS:
			break
		if not is_instance_valid(target) or not target.is_inside_tree():
			continue
		var t_pos: Vector3 = target.global_position
		if target.has_method(&"apply_damage"):
			target.call(&"apply_damage", chain_dmg, t_pos, _owner_player, &"emp", false)
		if is_instance_valid(target) and target.has_method(&"apply_emp"):
			target.call(&"apply_emp", ARC_PIN_STUN_SEC, 0.0, _owner_player)
		_spawn_beam_vfx(
			origin_pos,
			t_pos + Vector3.UP * 0.6,
			0.014,
			COL_CRYO_CYAN,
			3.5,
			ARC_BEAM_DURATION_SEC,
			&"arc_beam"
		)
		chained += 1


func _find_radius_targets(center: Vector3, radius: float, include_props: bool) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var seen_ids: Dictionary = {}
	var player_id: int = _owner_player.get_instance_id() if _owner_player != null else -1

	# 1. Jolt SphereShape3D spatial query
	var space_state: PhysicsDirectSpaceState3D = _get_space_state()
	if space_state != null:
		var shape := SphereShape3D.new()
		shape.radius = radius
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(Basis.IDENTITY, center)
		var mask_bits: int = PhysicsLayersScript.ENEMIES_NPCS | PhysicsLayersScript.VEHICLES
		if include_props:
			mask_bits |= PhysicsLayersScript.DYNAMIC_PROPS
		query.collision_mask = mask_bits
		query.exclude = _get_owner_exclude_rids()
		query.collide_with_areas = false
		query.collide_with_bodies = true
		var hits: Array[Dictionary] = space_state.intersect_shape(query, 32)
		for h: Dictionary in hits:
			var resolved: Dictionary = _resolve_hit_target(h.get("collider", null))
			var target_node: Node = resolved["owner"]
			if is_instance_valid(target_node) and target_node is Node3D:
				var tid: int = target_node.get_instance_id()
				if tid != player_id and not seen_ids.has(tid):
					seen_ids[tid] = true
					out.append(target_node as Node3D)

	# 2. Group union (&"enemies" and &"vehicles") for reliable distance checks
	if is_inside_tree():
		var radius_sq: float = radius * radius
		for grp: StringName in [&"enemies", &"vehicles"]:
			for node: Node in get_tree().get_nodes_in_group(grp):
				if not is_instance_valid(node) or not (node is Node3D):
					continue
				var n3d: Node3D = node as Node3D
				var nid: int = n3d.get_instance_id()
				if nid == player_id or seen_ids.has(nid):
					continue
				if n3d.global_position.distance_squared_to(center) <= radius_sq:
					seen_ids[nid] = true
					out.append(n3d)

	return out


func _step_active_grenades(delta: float) -> void:
	if _active_grenades.is_empty():
		return
	var space_state: PhysicsDirectSpaceState3D = _get_space_state()
	var exclude_rids: Array[RID] = _get_owner_exclude_rids()

	for i: int in range(_active_grenades.size() - 1, -1, -1):
		var g: Dictionary = _active_grenades[i]
		var pos: Vector3 = g["pos"]
		var vel: Vector3 = g["vel"]
		var fuse: float = float(g["fuse"]) - delta
		vel.y -= GRENADE_GRAVITY * delta
		var next_pos: Vector3 = pos + vel * delta
		var detonate_now: bool = (fuse <= 0.0)
		var detonate_pos: Vector3 = next_pos

		if not detonate_now and space_state != null and pos.distance_squared_to(next_pos) > 1e-6:
			var mask_bits: int = (
				PhysicsLayersScript.WORLD_STATIC
				| PhysicsLayersScript.VEHICLES
				| PhysicsLayersScript.ENEMIES_NPCS
				| PhysicsLayersScript.DYNAMIC_PROPS
			)
			var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
				pos, next_pos, mask_bits, exclude_rids, false, true
			)
			var hit: Dictionary = space_state.intersect_ray(query)
			if not hit.is_empty():
				var hit_pos: Vector3 = hit.get("position", next_pos)
				var hit_normal: Vector3 = hit.get("normal", Vector3.UP)
				var collider: Object = hit.get("collider", null)
				var resolved: Dictionary = _resolve_hit_target(collider)
				if resolved["owner"] != null:
					detonate_now = true
					detonate_pos = hit_pos
				else:
					# Bounce off floor/wall with energy loss
					next_pos = hit_pos + hit_normal * 0.08
					vel = vel.bounce(hit_normal) * 0.45

		g["pos"] = next_pos
		g["vel"] = vel
		g["fuse"] = fuse
		var orb: Node3D = g.get("node", null) as Node3D
		if orb != null and is_instance_valid(orb):
			orb.global_position = next_pos

		if detonate_now:
			if orb != null and is_instance_valid(orb):
				orb.queue_free()
			var gtype: StringName = g["type"]
			_active_grenades.remove_at(i)
			detonate_grenade_at(detonate_pos, gtype)


# ==============================================================================
# Headless-Safe Shader Globals & World-Space Layer-1 VFX
# ==============================================================================

func _get_effective_rain_wetness() -> float:
	var gs: Node = _game_state()
	if gs != null:
		var val: Variant = gs.get(&"rain_wetness")
		if val is float and is_finite(val):
			return clampf(val as float, 0.0, 1.0)
	var raw: Variant = RenderingServer.global_shader_parameter_get(&"global_rain_wetness")
	if raw is float and is_finite(raw):
		return clampf(raw as float, 0.0, 1.0)
	return 0.65


func _set_global_emp_wave(val: Vector4) -> void:
	if not is_finite(val.x) or not is_finite(val.y) or not is_finite(val.z) or not is_finite(val.w):
		return
	# Guard against headless Dummy renderer where global_shader_parameter_get returns null.
	if RenderingServer.global_shader_parameter_get(&"global_emp_wave") != null:
		RenderingServer.global_shader_parameter_set(&"global_emp_wave", val)


func _start_global_emp_wave(origin: Vector3) -> void:
	if not is_inside_tree():
		return
	_emp_wave_active = true
	_emp_wave_origin = origin
	_emp_wave_elapsed = 0.0
	_set_global_emp_wave(Vector4(origin.x, origin.y, origin.z, 0.5))


func _step_global_emp_wave(delta: float) -> void:
	if not _emp_wave_active:
		return
	_emp_wave_elapsed += delta
	if _emp_wave_elapsed >= EMP_WAVE_DURATION_SEC:
		_emp_wave_active = false
		_set_global_emp_wave(Vector4(0.0, 0.0, 0.0, -1.0))
		return
	var t: float = clampf(_emp_wave_elapsed / EMP_WAVE_DURATION_SEC, 0.0, 1.0)
	var radius: float = lerpf(0.5, EMP_WAVE_MAX_RADIUS, t)
	_set_global_emp_wave(Vector4(_emp_wave_origin.x, _emp_wave_origin.y, _emp_wave_origin.z, radius))


func _get_world_vfx_parent() -> Node:
	if not is_inside_tree():
		return null
	if _owner_player != null and is_instance_valid(_owner_player):
		var p: Node = _owner_player.get_parent()
		if p != null and p.is_inside_tree():
			return p
	var cur_scene: Node = get_tree().current_scene
	if cur_scene != null:
		return cur_scene
	return get_tree().root


func _spawn_beam_vfx(
	from_pos: Vector3,
	to_pos: Vector3,
	radius: float,
	col: Color,
	emission_energy: float,
	duration_sec: float,
	kind: StringName
) -> void:
	var world_parent: Node = _get_world_vfx_parent()
	if world_parent == null:
		return
	if not from_pos.is_finite() or not to_pos.is_finite():
		return
	var delta_v: Vector3 = to_pos - from_pos
	var length: float = delta_v.length()
	if length < 0.02:
		return

	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = length
	cyl.radial_segments = 8
	cyl.rings = 1

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.95)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = emission_energy
	mat.vertex_color_use_as_albedo = false

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "VFX_" + String(kind)
	mesh_inst.mesh = cyl
	mesh_inst.material_override = mat
	mesh_inst.layers = WORLD_VFX_LAYER_MASK
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_parent.add_child(mesh_inst)

	var dir: Vector3 = delta_v / length
	var up_ref: Vector3 = Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var x_axis: Vector3 = up_ref.cross(dir).normalized()
	var z_axis: Vector3 = x_axis.cross(dir).normalized()
	mesh_inst.global_transform = Transform3D(Basis(x_axis, dir, z_axis), (from_pos + to_pos) * 0.5)

	_active_vfx.append({
		"node": mesh_inst,
		"mat": mat,
		"elapsed": 0.0,
		"duration": duration_sec,
		"base_energy": emission_energy,
		"kind": kind,
		"grow_scale": false,
	})


func _spawn_blast_sphere_vfx(
	world_pos: Vector3,
	max_radius: float,
	col: Color,
	emission_energy: float,
	duration_sec: float,
	kind: StringName
) -> void:
	var world_parent: Node = _get_world_vfx_parent()
	if world_parent == null or not world_pos.is_finite():
		return

	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 16
	sph.rings = 8

	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(col.r, col.g, col.b, 0.55)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = emission_energy
	mat.vertex_color_use_as_albedo = false

	var mesh_inst := MeshInstance3D.new()
	mesh_inst.name = "VFX_" + String(kind)
	mesh_inst.mesh = sph
	mesh_inst.material_override = mat
	mesh_inst.layers = WORLD_VFX_LAYER_MASK
	mesh_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_parent.add_child(mesh_inst)
	mesh_inst.global_position = world_pos
	mesh_inst.scale = Vector3.ONE * 0.25

	_active_vfx.append({
		"node": mesh_inst,
		"mat": mat,
		"elapsed": 0.0,
		"duration": duration_sec,
		"base_energy": emission_energy,
		"kind": kind,
		"grow_scale": true,
		"max_radius": max_radius,
	})


func _spawn_grenade_orb(origin: Vector3, gtype: StringName) -> MeshInstance3D:
	var world_parent: Node = _get_world_vfx_parent()
	if world_parent == null:
		return null
	var sph := SphereMesh.new()
	sph.radius = 0.08
	sph.height = 0.16
	var col: Color = COL_CRYO_CYAN if gtype == SchemasScript.GRENADE_EMP else COL_THERMITE_ORANGE
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COL_OBSIDIAN
	mat.metallic = 0.75
	mat.roughness = 0.30
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 2.2
	mat.vertex_color_use_as_albedo = false

	var orb := MeshInstance3D.new()
	orb.name = "GrenadeOrb"
	orb.mesh = sph
	orb.material_override = mat
	orb.layers = WORLD_VFX_LAYER_MASK
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world_parent.add_child(orb)
	orb.global_position = origin
	return orb


func _step_active_vfx(delta: float) -> void:
	for i: int in range(_active_vfx.size() - 1, -1, -1):
		var entry: Dictionary = _active_vfx[i]
		var elapsed: float = float(entry["elapsed"]) + delta
		var duration: float = maxf(0.01, float(entry["duration"]))
		entry["elapsed"] = elapsed
		var node: MeshInstance3D = entry["node"] as MeshInstance3D
		if elapsed >= duration or node == null or not is_instance_valid(node):
			if node != null and is_instance_valid(node):
				node.queue_free()
			_active_vfx.remove_at(i)
			continue

		var t: float = clampf(elapsed / duration, 0.0, 1.0)
		var inv_t: float = 1.0 - t
		var mat: StandardMaterial3D = entry["mat"] as StandardMaterial3D
		if mat != null:
			mat.albedo_color.a = inv_t * (0.55 if bool(entry["grow_scale"]) else 0.95)
			mat.emission_energy_multiplier = float(entry["base_energy"]) * inv_t

		if bool(entry["grow_scale"]):
			var rad: float = lerpf(0.25, float(entry["max_radius"]), t)
			node.scale = Vector3.ONE * rad
		else:
			var thin: float = maxf(0.15, inv_t)
			node.scale = Vector3(thin, 1.0, thin)


# ==============================================================================
# Internal Helpers (Ammo, Aim, Spread, Camera Kick, Reload)
# ==============================================================================

func _complete_reload() -> void:
	_is_reloading = false
	_reload_remaining = 0.0
	var spec: SchemasScript.WeaponSpec = _specs.get(_active_weapon_id, null)
	if spec == null:
		return
	var ammo: Dictionary = _read_ammo(_active_weapon_id)
	var mag: int = int(ammo["mag"])
	var reserve: int = int(ammo["reserve"])
	var needed: int = maxi(0, spec.mag_size - mag)
	var load_amount: int = mini(needed, reserve)
	_write_ammo(_active_weapon_id, mag + load_amount, reserve - load_amount)


func _cancel_transient_actions() -> void:
	_is_reloading = false
	_reload_remaining = 0.0
	_fire_cooldown = 0.0
	_fire_input_buffer = 0.0
	_secondary_cooldown = 0.0
	_spread_heat = 0.0
	_railgun_charging = false
	_railgun_charge_sec = 0.0
	_railgun_charge_from_input = false
	_is_aiming = false
	_ads_blend = 0.0
	if _ads_fov_applied:
		_ads_fov_applied = false
		if _aim_camera != null and is_instance_valid(_aim_camera) and _aim_camera.has_method(&"set_fov_modifier"):
			_aim_camera.call(&"set_fov_modifier", 0.0)
	_muzzle_flash_timer = 0.0
	if _muzzle_light != null and is_instance_valid(_muzzle_light):
		_muzzle_light.visible = false
	if _muzzle_flash_mesh != null and is_instance_valid(_muzzle_flash_mesh):
		_muzzle_flash_mesh.visible = false
	_update_railgun_charge_visuals(0.0)


func _read_ammo(weapon_id: StringName) -> Dictionary:
	var gs: Node = _game_state()
	if gs != null and gs.has_method(&"get_weapon_ammo"):
		return gs.call(&"get_weapon_ammo", weapon_id) as Dictionary
	return _fallback_ammo.get(weapon_id, {"mag": 0, "reserve": 0}) as Dictionary


func _write_ammo(weapon_id: StringName, mag: int, reserve: int) -> void:
	var safe_mag: int = maxi(0, mag)
	var safe_res: int = maxi(0, reserve)
	_fallback_ammo[weapon_id] = {"mag": safe_mag, "reserve": safe_res}
	var gs: Node = _game_state()
	if gs != null and gs.has_method(&"set_weapon_ammo"):
		gs.call(&"set_weapon_ammo", weapon_id, safe_mag, safe_res)


func _get_unlocked_weapons() -> Array[StringName]:
	var gs: Node = _game_state()
	if gs == null:
		var all_ids: Array[StringName] = []
		all_ids.assign(SchemasScript.ALL_WEAPON_IDS)
		return all_ids
	var result: Array[StringName] = []
	for wid: StringName in SchemasScript.ALL_WEAPON_IDS:
		if bool(gs.call(&"has_weapon", wid)):
			result.append(wid)
	return result


func _get_projectile_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_tree().get_first_node_in_group(&"projectile_manager")


func _is_cyberdeck_visor_active() -> bool:
	if _cyberdeck != null and _cyberdeck.has_method(&"is_visor_active"):
		return bool(_cyberdeck.call(&"is_visor_active"))
	return false


func _is_player_in_vehicle() -> bool:
	if _owner_player != null and _owner_player.has_method(&"is_in_vehicle"):
		return bool(_owner_player.call(&"is_in_vehicle"))
	var gs: Node = _game_state()
	if gs != null:
		return bool(gs.get(&"is_in_vehicle"))
	return false


func _get_aim_ray_basis() -> Dictionary:
	if _aim_camera != null and is_instance_valid(_aim_camera) and _aim_camera.is_inside_tree():
		var origin: Vector3 = _aim_camera.global_position
		var dir: Vector3 = -_aim_camera.global_transform.basis.z
		if _aim_camera.has_method(&"get_aim_direction"):
			var raw_dir: Variant = _aim_camera.call(&"get_aim_direction")
			if raw_dir is Vector3 and (raw_dir as Vector3).is_finite() and (raw_dir as Vector3).length_squared() > 1e-6:
				dir = (raw_dir as Vector3).normalized()
		elif dir.length_squared() > 1e-6:
			dir = dir.normalized()
		if dir.length_squared() > 1e-6:
			return {"origin": origin, "dir": dir}
	var in_tree: bool = is_inside_tree()
	var fallback_dir: Vector3 = -global_transform.basis.z if in_tree else -transform.basis.z
	if fallback_dir.length_squared() <= 1e-6:
		fallback_dir = Vector3.FORWARD
	var fallback_origin: Vector3 = global_position if in_tree else position
	return {"origin": fallback_origin, "dir": fallback_dir.normalized()}


func _can_accept_interactive_mouse_fire() -> bool:
	if DisplayServer.get_name() == "headless":
		return true
	if _aim_camera == null or not is_instance_valid(_aim_camera):
		return true
	if _aim_camera.has_method(&"is_mouse_captured"):
		if not bool(_aim_camera.call(&"is_mouse_captured")):
			return false
	if _aim_camera.has_method(&"is_recapture_click_guarded"):
		if bool(_aim_camera.call(&"is_recapture_click_guarded")):
			return false
	return true


func _supports_aim_focus() -> bool:
	return WEAPON_ADS_OFFSETS.has(_active_weapon_id)


func _pm_rail_accepts_visual_origin(pm: Node) -> bool:
	if pm == null or not is_instance_valid(pm):
		return false
	for m_dict: Dictionary in pm.get_method_list():
		if String(m_dict.get("name", "")) == "fire_hitscan_rail":
			var args_v: Variant = m_dict.get("args", [])
			if args_v is Array:
				return (args_v as Array).size() >= 9
			return false
	return false


func _is_same_or_related_to_owner(collider: Object) -> bool:
	if _owner_player == null or not is_instance_valid(_owner_player):
		return false
	if not is_instance_valid(collider) or not (collider is Node):
		return false
	var cnode: Node = collider as Node
	return cnode == _owner_player or _owner_player.is_ancestor_of(cnode)


func _find_crosshair_enemy_node(collider: Object) -> Node:
	if not is_instance_valid(collider) or not (collider is Node):
		return null
	var resolved: Dictionary = _resolve_hit_target(collider)
	var owner_n: Variant = resolved.get("owner", null)
	if is_instance_valid(owner_n) and owner_n is Node:
		var onode: Node = owner_n as Node
		if onode.is_in_group(&"enemies") or onode.is_in_group(&"boss"):
			return onode
	var cur: Node = collider as Node
	for _hop: int in range(6):
		if cur == null or not is_instance_valid(cur):
			break
		if cur.is_in_group(&"enemies") or cur.is_in_group(&"boss"):
			return cur
		cur = cur.get_parent()
	return null


func _find_crosshair_ally_node(collider: Object) -> Node:
	if not is_instance_valid(collider) or not (collider is Node):
		return null
	var cur: Node = collider as Node
	for _hop: int in range(6):
		if cur == null or not is_instance_valid(cur):
			break
		if (
			cur.is_in_group(&"mentor_npcs")
			or cur.is_in_group(&"professor_witt_npc")
			or cur.is_in_group(&"story_ally_npc")
			or cur.is_in_group(&"allies")
			or cur.is_in_group(&"friendly_npc")
		):
			return cur
		cur = cur.get_parent()
	return null


func _resolve_entity_display_name(node: Node, is_ally: bool) -> String:
	if node == null or not is_instance_valid(node):
		return ""
	if "boss_display_name" in node:
		var bname: String = String(node.get("boss_display_name")).strip_edges()
		if not bname.is_empty():
			return bname
	if "display_name" in node:
		var dname: String = String(node.get("display_name")).strip_edges()
		if not dname.is_empty():
			return dname
	if is_ally:
		if node.is_in_group(&"professor_witt_npc"):
			return "PROFESSOR WITT"
		return String(node.name).to_upper()
	if "enemy_type" in node:
		var etype: StringName = StringName(node.get("enemy_type"))
		match etype:
			&"enemy_panopticon_drone", &"panopticon_drone":
				return "PANOPTICON DRONE"
			&"enemy_star_stalker", &"starship_enforcer":
				return "MK-IV STAR-STALKER"
			&"enemy_hotbox_mortar", &"hotbox_mortar":
				return "HOTBOX MORTAR"
			&"enemy_boiler_hound", &"heavy_quad_mech":
				return "BOILER-HOUND ENFORCER"
			&"boss_pete_omega", &"pete_omega_boss":
				return "PETE-OMEGA"
			_:
				if etype != &"":
					return String(etype).replace("_", " ").to_upper()
	return String(node.name).to_upper()


func _get_space_state() -> PhysicsDirectSpaceState3D:
	if not is_inside_tree():
		return null
	var w3d: World3D = get_world_3d()
	if w3d == null:
		return null
	return w3d.direct_space_state


func _get_owner_exclude_rids() -> Array[RID]:
	var out: Array[RID] = []
	if is_instance_valid(_owner_player) and _owner_player is CollisionObject3D:
		out.append((_owner_player as CollisionObject3D).get_rid())
	return out


func _is_non_combat_area(collider: Object) -> bool:
	if collider == null or not is_instance_valid(collider) or not (collider is Area3D):
		return false
	var area_node: Node = collider as Node
	if area_node.is_in_group(&"weakpoint") or (
		area_node.has_meta(&"is_weakpoint") and bool(area_node.get_meta(&"is_weakpoint"))
	):
		return false
	# Skip all non-weakpoint Area3D triggers (coronas, callboxes, doors, NPCs, vehicle entry).
	return true


func _cast_player_ray(origin: Vector3, dir: Vector3, max_dist: float) -> Dictionary:
	var space_state: PhysicsDirectSpaceState3D = _get_space_state()
	if space_state == null:
		return {}
	var exclude_rids: Array[RID] = _get_owner_exclude_rids()
	var ray_end: Vector3 = origin + dir * max_dist
	for _step: int in range(RAY_PASSTHROUGH_MAX_STEPS):
		var query: PhysicsRayQueryParameters3D = PhysicsLayersScript.make_ray_query(
			origin,
			ray_end,
			PhysicsLayersScript.MASK_PROJ_PLAYER,
			exclude_rids,
			true,
			true
		)
		query.hit_from_inside = true
		var hit: Dictionary = space_state.intersect_ray(query)
		if hit.is_empty():
			return {}
		var collider: Object = hit.get("collider", null)
		if collider == null or not is_instance_valid(collider) or _is_non_combat_area(collider) or _is_same_or_related_to_owner(collider):
			var hit_rid: Variant = hit.get("rid", RID())
			if hit_rid is RID and (hit_rid as RID).is_valid() and not exclude_rids.has(hit_rid as RID):
				exclude_rids.append(hit_rid as RID)
				continue
			return {}
		return hit
	return {}


func _apply_bloom_spread(base_dir: Vector3, max_spread_deg: float) -> Vector3:
	# First aimed shot (zero bloom heat) is dead-center; sustained fire blooms up to max_spread_deg.
	if max_spread_deg <= 0.001 or _spread_heat <= 0.05:
		return base_dir
	var ads_tighten: float = lerpf(1.0, 0.45, _ads_blend)
	var spread_rad: float = deg_to_rad(max_spread_deg * _spread_heat * 0.65 * ads_tighten)
	var angle: float = fmod(float(_shot_seq_id) * 2.3999632, TAU)
	var basis_frame: Basis = MathGeoScript.compute_up_stabilized_frame(base_dir, Vector3.UP)
	var offset: Vector3 = (basis_frame.x * cos(angle) + basis_frame.y * sin(angle)) * tan(spread_rad)
	return (base_dir + offset).normalized()


func _build_scatter_directions(base_dir: Vector3, pellet_count: int, spread_deg: float) -> Array[Vector3]:
	var dirs: Array[Vector3] = [base_dir]
	if pellet_count <= 1:
		return dirs
	var frame: Basis = MathGeoScript.compute_up_stabilized_frame(base_dir, Vector3.UP)
	var ring_count: int = pellet_count - 1
	var max_rad: float = deg_to_rad(spread_deg)
	for i: int in range(ring_count):
		var angle: float = TAU * float(i) / float(ring_count)
		var ring_factor: float = 0.55 if (i % 2 == 0) else 0.90
		var tan_r: float = tan(max_rad * ring_factor)
		var d: Vector3 = (base_dir + (frame.x * cos(angle) + frame.y * sin(angle)) * tan_r).normalized()
		dirs.append(d)
	return dirs


func _trigger_weapon_kick(
	vm_kick_z: float,
	cam_pitch_rad: float,
	cam_yaw_mag: float,
	trauma: float
) -> void:
	_recoil_z = minf(_recoil_z + vm_kick_z, 0.14)
	_recoil_pitch = minf(_recoil_pitch + cam_pitch_rad * 2.2, 0.28)
	var yaw_sign: float = 1.0 if (_shot_seq_id % 2 == 0) else -1.0
	if _aim_camera != null and is_instance_valid(_aim_camera):
		if _aim_camera.has_method(&"add_recoil_kick"):
			_aim_camera.call(&"add_recoil_kick", cam_pitch_rad, yaw_sign * cam_yaw_mag)
		if _aim_camera.has_method(&"add_trauma"):
			_aim_camera.call(&"add_trauma", trauma)


func _flash_muzzle(col: Color, energy: float) -> void:
	_muzzle_flash_timer = MUZZLE_FLASH_DURATION_SEC
	_muzzle_flash_base_color = col
	_muzzle_flash_base_energy = energy
	match _active_weapon_id:
		SchemasScript.WEAPON_LORENTZ_RAILGUN:
			_muzzle_flash_base_scale = 1.45
		SchemasScript.WEAPON_CRYO_SCATTER:
			_muzzle_flash_base_scale = 1.25
		SchemasScript.WEAPON_ZUCROW_CARBINE:
			_muzzle_flash_base_scale = 1.05
		_:
			_muzzle_flash_base_scale = 0.95

	var muzzle_local: Vector3 = Vector3(0.0, 0.0, -0.45)
	var muzzle: Marker3D = _weapon_muzzles.get(_active_weapon_id, null) as Marker3D
	if muzzle != null:
		if muzzle.is_inside_tree() and _pose_pivot != null and _pose_pivot.is_inside_tree():
			muzzle_local = _pose_pivot.to_local(muzzle.global_position)
		else:
			muzzle_local = muzzle.position

	if _muzzle_light != null:
		_muzzle_light.light_color = col
		_muzzle_light.light_energy = energy
		_muzzle_light.position = muzzle_local
		_muzzle_light.visible = true

	if _muzzle_flash_mesh != null:
		_muzzle_flash_mesh.position = muzzle_local + Vector3(0.0, 0.0, -0.025)
		_muzzle_flash_mesh.rotation = Vector3(0.0, 0.0, randf_range(0.0, TAU))
		_muzzle_flash_mesh.scale = Vector3.ONE * _muzzle_flash_base_scale
		if _muzzle_flash_mat != null:
			_muzzle_flash_mat.albedo_color = Color(col.r, col.g, col.b, 0.95)
			_muzzle_flash_mat.emission = col
			_muzzle_flash_mat.emission_energy_multiplier = energy * 2.4
		_muzzle_flash_mesh.visible = true


func _add_proximity_trauma(blast_pos: Vector3, max_dist: float, max_trauma: float) -> void:
	if not is_inside_tree():
		return
	if _aim_camera == null or not is_instance_valid(_aim_camera) or not _aim_camera.is_inside_tree() or not _aim_camera.has_method(&"add_trauma"):
		return
	var dist: float = _aim_camera.global_position.distance_to(blast_pos)
	if dist < max_dist:
		var factor: float = 1.0 - (dist / max_dist)
		_aim_camera.call(&"add_trauma", max_trauma * factor)


# ==============================================================================
# Viewmodel Pose, Animation & Dynamic Emissive Materials
# ==============================================================================

func _apply_active_weapon_visibility() -> void:
	for wid_var: Variant in _weapon_models.keys():
		var wid: StringName = wid_var
		var model: Node3D = _weapon_models[wid] as Node3D
		if model != null:
			model.visible = (wid == _active_weapon_id)


func _update_pose_immediate() -> void:
	if _pose_pivot == null:
		return
	var rest_pos: Vector3 = WEAPON_REST_OFFSETS.get(_active_weapon_id, Vector3(0.22, -0.20, -0.44))
	_pose_pivot.position = rest_pos
	_pose_pivot.rotation = Vector3.ZERO


func _update_pose_transform(delta: float) -> void:
	if _pose_pivot == null:
		return
	var rest_pos: Vector3 = WEAPON_REST_OFFSETS.get(_active_weapon_id, Vector3(0.22, -0.20, -0.44))
	if _ads_blend > 0.0 and WEAPON_ADS_OFFSETS.has(_active_weapon_id):
		var ads_pos: Vector3 = WEAPON_ADS_OFFSETS[_active_weapon_id] as Vector3
		rest_pos = rest_pos.lerp(ads_pos, _ads_blend)

	var motion_damp: float = lerpf(1.0, 0.35, _ads_blend)

	# Locomotion weapon bob
	var bob_pos := Vector3.ZERO
	if _loco_grounded and not _loco_sliding and _loco_speed_norm > 0.05:
		_loco_bob_phase = fmod(_loco_bob_phase + delta * lerpf(8.5, 13.5, clampf(_loco_speed_norm, 0.0, 1.0)), TAU * 64.0)
		var amp: float = clampf(_loco_speed_norm, 0.0, 1.2) * motion_damp
		bob_pos.x = cos(_loco_bob_phase * 0.5) * 0.012 * amp
		bob_pos.y = absf(sin(_loco_bob_phase * 0.5)) * -0.014 * amp

	# Raise & reload dip offsets
	var raise_t: float = clampf(_raise_timer / maxf(0.01, _raise_duration), 0.0, 1.0)
	var reload_dip: float = 0.0
	if _is_reloading:
		var rel_prog: float = 1.0 - clampf(_reload_remaining / maxf(0.01, _reload_total), 0.0, 1.0)
		reload_dip = sin(rel_prog * PI)

	var slide_roll: float = (deg_to_rad(-9.0) if _loco_sliding else 0.0) * motion_damp
	var target_pos: Vector3 = rest_pos + bob_pos + Vector3(
		_sway_offset.x * motion_damp,
		_sway_offset.y * motion_damp - raise_t * 0.18 - reload_dip * 0.14,
		_recoil_z + raise_t * 0.08
	)
	var target_rot := Vector3(
		_recoil_pitch - raise_t * 0.55 - reload_dip * 0.42,
		_sway_offset.x * 1.4 * motion_damp,
		-_sway_offset.x * 2.2 * motion_damp + slide_roll + reload_dip * 0.25
	)

	var alpha: float = 1.0 - exp(-20.0 * delta)
	_pose_pivot.position = _pose_pivot.position.lerp(target_pos, alpha)
	_pose_pivot.rotation = _pose_pivot.rotation.lerp(target_rot, alpha)


func _update_animated_parts() -> void:
	if _cryo_pump_slide != null:
		var pump_offset_z: float = 0.0
		if _pump_timer > 0.0:
			var pt: float = clampf(1.0 - (_pump_timer / 0.42), 0.0, 1.0)
			pump_offset_z = sin(pt * PI) * 0.065
		_cryo_pump_slide.position.z = _cryo_pump_base_pos.z + pump_offset_z

	if _railgun_battery_pack != null:
		var eject_y: float = 0.0
		if _is_reloading and _active_weapon_id == SchemasScript.WEAPON_LORENTZ_RAILGUN:
			var rt: float = 1.0 - clampf(_reload_remaining / maxf(0.01, _reload_total), 0.0, 1.0)
			eject_y = -sin(rt * PI) * 0.09
		_railgun_battery_pack.position.y = _railgun_battery_base_pos.y + eject_y


func _update_dynamic_weapon_materials() -> void:
	if _nailer_led_mat != null:
		if _led_flare_timer > 0.0 and _active_weapon_id == SchemasScript.WEAPON_COIL_NAILER:
			_nailer_led_mat.emission = COL_CRYO_CYAN.lerp(COL_GOLD_HDR, 0.3)
			_nailer_led_mat.emission_energy_multiplier = 2.8
		else:
			_nailer_led_mat.emission = COL_AMBER_LED
			_nailer_led_mat.emission_energy_multiplier = 1.25

	if _cryo_glow_mat != null:
		var flare_c: float = 2.8 if (_led_flare_timer > 0.0 and _active_weapon_id == SchemasScript.WEAPON_CRYO_SCATTER) else 1.25
		_cryo_glow_mat.emission_energy_multiplier = flare_c

	if _zucrow_core_mat != null:
		var flare_z: float = 3.0 if (_led_flare_timer > 0.0 and _active_weapon_id == SchemasScript.WEAPON_ZUCROW_CARBINE) else 1.35
		_zucrow_core_mat.emission_energy_multiplier = flare_z


func _update_railgun_charge_visuals(charge_norm: float) -> void:
	var c: float = clampf(charge_norm, 0.0, 1.0)
	if _railgun_cap_mat != null:
		_railgun_cap_mat.emission_energy_multiplier = lerpf(1.15, 3.4, c)
	if _railgun_reticle_mat != null:
		_railgun_reticle_mat.emission_energy_multiplier = lerpf(1.15, 2.8, c)


# ==============================================================================
# Procedural Multi-Surface 3D Viewmodel Builders (ArrayMesh + ARRAY_COLOR)
# ==============================================================================

func _build_all_viewmodels() -> void:
	_scale_pivot = Node3D.new()
	_scale_pivot.name = "ViewmodelScalePivot"
	_scale_pivot.scale = Vector3.ONE * viewmodel_scale
	_scale_pivot.visible = _viewmodel_visible
	add_child(_scale_pivot)

	_pose_pivot = Node3D.new()
	_pose_pivot.name = "WeaponPosePivot"
	_scale_pivot.add_child(_pose_pivot)

	_muzzle_light = OmniLight3D.new()
	_muzzle_light.name = "MuzzleFlashLight"
	_muzzle_light.visible = false
	_muzzle_light.omni_range = 3.5
	_muzzle_light.shadow_enabled = false
	_muzzle_light.light_volumetric_fog_energy = 0.0
	_pose_pivot.add_child(_muzzle_light)

	_muzzle_flash_mat = StandardMaterial3D.new()
	_muzzle_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_muzzle_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_muzzle_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_muzzle_flash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_muzzle_flash_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_muzzle_flash_mat.albedo_color = Color(COL_AMBER_LED.r, COL_AMBER_LED.g, COL_AMBER_LED.b, 0.95)
	_muzzle_flash_mat.emission_enabled = true
	_muzzle_flash_mat.emission = COL_AMBER_LED
	_muzzle_flash_mat.emission_energy_multiplier = 4.5

	_muzzle_flash_mesh = MeshInstance3D.new()
	_muzzle_flash_mesh.name = "MuzzleFlashStar"
	_muzzle_flash_mesh.mesh = _build_muzzle_flash_mesh()
	_muzzle_flash_mesh.material_override = _muzzle_flash_mat
	_muzzle_flash_mesh.layers = VIEWMODEL_LAYER_MASK
	_muzzle_flash_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_muzzle_flash_mesh.visible = false
	_pose_pivot.add_child(_muzzle_flash_mesh)

	var weapon_fallbacks: Dictionary = {
		SchemasScript.WEAPON_COIL_NAILER: Callable(self, &"_build_coil_nailer_model"),
		SchemasScript.WEAPON_CRYO_SCATTER: Callable(self, &"_build_cryo_scatter_model"),
		SchemasScript.WEAPON_ZUCROW_CARBINE: Callable(self, &"_build_zucrow_carbine_model"),
		SchemasScript.WEAPON_LORENTZ_RAILGUN: Callable(self, &"_build_lorentz_railgun_model"),
	}
	var registry: Node = get_node_or_null("/root/AssetRegistry") if is_inside_tree() else null

	for wid_var: Variant in weapon_fallbacks.keys():
		var wid: StringName = wid_var as StringName
		var fallback_cb: Callable = weapon_fallbacks[wid] as Callable
		var model: Node3D = null
		if registry != null and registry.has_method(&"instantiate_visual"):
			model = registry.call(&"instantiate_visual", wid, fallback_cb) as Node3D
		if model == null:
			model = fallback_cb.call() as Node3D
		_weapon_models[wid] = model
		_pose_pivot.add_child(model)
		_stamp_viewmodel_subtree(model)
		_bind_weapon_parts(wid, model, registry)


func _build_muzzle_flash_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	# 3 longitudinal diamond fins spaced at 60 deg around the barrel axis (-Z forward).
	var fin_len: float = 0.24
	var fin_mid_z: float = -0.055
	var fin_half_w: float = 0.062
	for i: int in range(3):
		var ang: float = float(i) * (PI / 3.0)
		var axis: Vector3 = Vector3(cos(ang), sin(ang), 0.0) * fin_half_w
		var p_base := Vector3(0.0, 0.0, 0.015)
		var p_tip := Vector3(0.0, 0.0, -fin_len)
		var p_left: Vector3 = Vector3(0.0, 0.0, fin_mid_z) - axis
		var p_right: Vector3 = Vector3(0.0, 0.0, fin_mid_z) + axis
		st.add_vertex(p_base)
		st.add_vertex(p_right)
		st.add_vertex(p_tip)
		st.add_vertex(p_base)
		st.add_vertex(p_tip)
		st.add_vertex(p_left)

	# 4-pointed radial star in the XY plane near the muzzle tip for crisp FPS silhouette.
	var star_z: float = -0.025
	var star_r: float = 0.095
	var star_in: float = 0.022
	for j: int in range(4):
		var a0: float = float(j) * (PI * 0.5)
		var a_prev: float = a0 - PI * 0.25
		var a_next: float = a0 + PI * 0.25
		var p_center := Vector3(0.0, 0.0, star_z)
		var p_spike := Vector3(cos(a0) * star_r, sin(a0) * star_r, star_z)
		var p_side_a := Vector3(cos(a_prev) * star_in, sin(a_prev) * star_in, star_z)
		var p_side_b := Vector3(cos(a_next) * star_in, sin(a_next) * star_in, star_z)
		st.add_vertex(p_center)
		st.add_vertex(p_side_a)
		st.add_vertex(p_spike)
		st.add_vertex(p_center)
		st.add_vertex(p_spike)
		st.add_vertex(p_side_b)

	st.generate_normals()
	return st.commit()


func _find_weapon_socket(model: Node3D, socket_name: StringName, registry: Node) -> Marker3D:
	if model == null:
		return null
	if registry != null and registry.has_method(&"get_socket"):
		var found: Variant = registry.call(&"get_socket", model, socket_name)
		if found is Marker3D:
			return found as Marker3D
	return model.find_child(String(socket_name), true, false) as Marker3D


func _collect_mesh_instances_recursive(node: Node, out: Array[MeshInstance3D]) -> void:
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child: Node in node.get_children():
		_collect_mesh_instances_recursive(child, out)


func _bind_unique_emissive_override(
	root: Node,
	target_mat_names: Array[String],
	fallback_node_name: String = ""
) -> StandardMaterial3D:
	if root == null:
		return null
	var meshes: Array[MeshInstance3D] = []
	_collect_mesh_instances_recursive(root, meshes)

	var shared_dup: StandardMaterial3D = null
	for mi: MeshInstance3D in meshes:
		if mi.mesh == null:
			continue
		for s: int in range(mi.mesh.get_surface_count()):
			var src_mat: Material = mi.get_surface_override_material(s)
			if src_mat == null:
				src_mat = mi.mesh.surface_get_material(s)
			if src_mat is StandardMaterial3D and target_mat_names.has(src_mat.resource_name):
				if shared_dup == null:
					shared_dup = (src_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					shared_dup.emission_enabled = true
				mi.set_surface_override_material(s, shared_dup)

	if shared_dup == null and not fallback_node_name.is_empty():
		var fb_mi := root.find_child(fallback_node_name, true, false) as MeshInstance3D
		if fb_mi != null and fb_mi.mesh != null:
			for s: int in range(fb_mi.mesh.get_surface_count()):
				var fb_mat: Material = fb_mi.get_surface_override_material(s)
				if fb_mat == null:
					fb_mat = fb_mi.mesh.surface_get_material(s)
				if fb_mat is StandardMaterial3D and (fb_mat as StandardMaterial3D).emission_enabled:
					if shared_dup == null:
						shared_dup = (fb_mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					fb_mi.set_surface_override_material(s, shared_dup)

	return shared_dup


func _bind_weapon_parts(wid: StringName, model: Node3D, registry: Node) -> void:
	if model == null:
		return
	var muzzle: Marker3D = _find_weapon_socket(model, &"Socket_Muzzle", registry)
	if muzzle != null:
		_weapon_muzzles[wid] = muzzle

	var optic: Marker3D = _find_weapon_socket(model, &"Socket_Optic", registry)
	if optic == null:
		optic = _find_weapon_socket(model, &"Socket_Sight", registry)
	if optic != null:
		_weapon_optics[wid] = optic

	match wid:
		SchemasScript.WEAPON_COIL_NAILER:
			var led_override: StandardMaterial3D = _bind_unique_emissive_override(
				model,
				["Mat_emissive_amber"],
				"EmissiveChargeBar"
			)
			if led_override != null:
				_nailer_led_mat = led_override
		SchemasScript.WEAPON_CRYO_SCATTER:
			var pump_node := model.find_child("PumpSlide", true, false) as Node3D
			if pump_node != null:
				_cryo_pump_slide = pump_node
				_cryo_pump_base_pos = _cryo_pump_slide.position
			var cryo_override: StandardMaterial3D = _bind_unique_emissive_override(
				model,
				["Mat_emissive_cyan"]
			)
			if cryo_override != null:
				_cryo_glow_mat = cryo_override
		SchemasScript.WEAPON_ZUCROW_CARBINE:
			var zucrow_override: StandardMaterial3D = _bind_unique_emissive_override(
				model,
				["Mat_emissive_plasma_blue"]
			)
			if zucrow_override != null:
				_zucrow_core_mat = zucrow_override
		SchemasScript.WEAPON_LORENTZ_RAILGUN:
			var bat_node := model.find_child("BatteryPack", true, false) as Node3D
			if bat_node != null:
				_railgun_battery_pack = bat_node
				_railgun_battery_base_pos = _railgun_battery_pack.position
			var cap_override: StandardMaterial3D = _bind_unique_emissive_override(
				model,
				["Mat_railgun_cap_gold"]
			)
			if cap_override != null:
				_railgun_cap_mat = cap_override
			var ret_override: StandardMaterial3D = _bind_unique_emissive_override(
				model,
				["Mat_railgun_reticle_gold"]
			)
			if ret_override != null:
				_railgun_reticle_mat = ret_override


func _stamp_viewmodel_subtree(node: Node) -> void:
	if node is VisualInstance3D:
		(node as VisualInstance3D).layers = VIEWMODEL_LAYER_MASK
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child: Node in node.get_children():
		_stamp_viewmodel_subtree(child)


func _make_pbr_mat(
	albedo: Color,
	metallic: float,
	roughness: float,
	emission_col: Color = Color.BLACK,
	emission_energy: float = 0.0,
	alpha: float = 1.0,
	unshaded: bool = false
) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(albedo.r, albedo.g, albedo.b, alpha)
	mat.metallic = metallic
	mat.roughness = roughness
	mat.vertex_color_use_as_albedo = false
	if emission_energy > 0.0:
		mat.emission_enabled = true
		mat.emission = emission_col
		mat.emission_energy_multiplier = emission_energy
	if alpha < 0.999:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unshaded:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mat


func _build_coil_nailer_model() -> Node3D:
	var root := Node3D.new()
	root.name = "Model_coil_nailer_2k1"

	var mat_obsidian: StandardMaterial3D = _make_pbr_mat(COL_OBSIDIAN, 0.25, 0.62)
	var mat_gunmetal: StandardMaterial3D = _make_pbr_mat(COL_GUNMETAL, 0.78, 0.34)
	var mat_copper: StandardMaterial3D = _make_pbr_mat(COL_COPPER, 0.92, 0.24)
	var mat_gold: StandardMaterial3D = _make_pbr_mat(COL_OLD_GOLD, 0.85, 0.28)
	var mat_silver: StandardMaterial3D = _make_pbr_mat(COL_STEEL_LIGHT, 0.88, 0.25)
	_nailer_led_mat = _make_pbr_mat(COL_AMBER_LED, 0.10, 0.25, COL_AMBER_LED, 1.25)

	var v_obs: Color = MathGeoScript.pack_vertex_color(0.88, 0.08, 0.0, 0.0)
	var v_gun: Color = MathGeoScript.pack_vertex_color(0.92, 0.05, 0.0, 0.25)
	var v_cop: Color = MathGeoScript.pack_vertex_color(0.95, 0.04, 0.0, 0.50)
	var v_cap: Color = MathGeoScript.pack_vertex_color(0.90, 0.06, 0.0, 0.35)
	var v_gld: Color = MathGeoScript.pack_vertex_color(0.96, 0.02, 0.0, 0.75)
	var v_led: Color = MathGeoScript.pack_vertex_color(1.00, 0.00, 0.0, 1.00)

	var mesh := ArrayMesh.new()

	# Surface 0: Obsidian receiver, tilted grip, nail-strip magazine
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, 0.0, -0.04), Vector3(0.056, 0.072, 0.22), v_obs)
	_append_box(st, Vector3(0.0, -0.078, 0.032), Vector3(0.044, 0.115, 0.052), v_obs, Vector3(deg_to_rad(16.0), 0.0, 0.0))
	_append_box(st, Vector3(0.0, -0.072, -0.105), Vector3(0.032, 0.095, 0.046), v_obs, Vector3(deg_to_rad(-18.0), 0.0, 0.0))
	_commit_surface(st, mesh, mat_obsidian)

	# Surface 1: Twin magnetic gunmetal shroud rails + top breech plate
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, 0.048, -0.16), Vector3(0.038, 0.016, 0.26), v_gun)
	_append_box(st, Vector3(0.0, -0.020, -0.18), Vector3(0.034, 0.016, 0.24), v_gun)
	_append_cylinder(st, Vector3(0.0, 0.018, -0.20), 0.014, 0.014, 0.25, 10, Vector3.FORWARD, v_gun)
	_commit_surface(st, mesh, mat_gunmetal)

	# Surface 2: 6 electromagnetic copper coil windings along barrel
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i: int in range(6):
		var z_coil: float = -0.11 - float(i) * 0.032
		_append_cylinder(st, Vector3(0.0, 0.018, z_coil), 0.024, 0.024, 0.020, 12, Vector3.FORWARD, v_cop)
	_commit_surface(st, mesh, mat_copper)

	# Surface 3: Dual ECE 20001 electrolytic capacitor cans + silver top vents
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_cylinder(st, Vector3(-0.040, 0.012, -0.065), 0.015, 0.015, 0.066, 10, Vector3.UP, v_cap)
	_append_cylinder(st, Vector3(0.040, 0.012, -0.065), 0.015, 0.015, 0.066, 10, Vector3.UP, v_cap)
	_commit_surface(st, mesh, mat_silver)

	# Surface 4: Old Gold U-bracket iron sight + side busbars
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(-0.015, 0.064, -0.26), Vector3(0.005, 0.018, 0.012), v_gld)
	_append_box(st, Vector3(0.015, 0.064, -0.26), Vector3(0.005, 0.018, 0.012), v_gld)
	_append_box(st, Vector3(0.0, 0.056, -0.26), Vector3(0.034, 0.005, 0.012), v_gld)
	_append_box(st, Vector3(-0.031, 0.024, -0.04), Vector3(0.006, 0.010, 0.18), v_gld)
	_append_box(st, Vector3(0.031, 0.024, -0.04), Vector3(0.006, 0.010, 0.18), v_gld)
	_commit_surface(st, mesh, mat_gold)

	# Surface 5: 4-segment Amber LED capacitor bar + front sight bead
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: int in range(4):
		var z_seg: float = 0.025 - float(s) * 0.022
		_append_box(st, Vector3(0.0, 0.042, z_seg), Vector3(0.026, 0.008, 0.014), v_led)
	_append_box(st, Vector3(0.0, 0.063, -0.26), Vector3(0.005, 0.009, 0.006), v_led)
	_commit_surface(st, mesh, _nailer_led_mat)

	var body_inst := MeshInstance3D.new()
	body_inst.name = "CoilNailerMesh"
	body_inst.mesh = mesh
	root.add_child(body_inst)

	var muzzle := Marker3D.new()
	muzzle.name = "Socket_Muzzle"
	muzzle.position = Vector3(0.0, 0.018, -0.34)
	root.add_child(muzzle)
	_weapon_muzzles[SchemasScript.WEAPON_COIL_NAILER] = muzzle
	return root


func _build_cryo_scatter_model() -> Node3D:
	var root := Node3D.new()
	root.name = "Model_cryo_scatter_12"

	var mat_obsidian: StandardMaterial3D = _make_pbr_mat(COL_OBSIDIAN, 0.25, 0.60)
	var mat_gunmetal: StandardMaterial3D = _make_pbr_mat(COL_GUNMETAL, 0.80, 0.34)
	var mat_gold: StandardMaterial3D = _make_pbr_mat(COL_OLD_GOLD, 0.86, 0.28)
	var mat_frost: StandardMaterial3D = _make_pbr_mat(COL_FROST_WHITE, 0.35, 0.28, COL_CRYO_CYAN, 0.55)
	_cryo_glow_mat = _make_pbr_mat(COL_CRYO_CYAN, 0.15, 0.22, COL_CRYO_CYAN, 1.25)

	var v_obs: Color = MathGeoScript.pack_vertex_color(0.86, 0.12, 0.0, 0.0)
	var v_gun: Color = MathGeoScript.pack_vertex_color(0.92, 0.10, 0.0, 0.25)
	var v_frs: Color = MathGeoScript.pack_vertex_color(0.96, 0.25, 0.0, 0.50)
	var v_gld: Color = MathGeoScript.pack_vertex_color(0.95, 0.04, 0.0, 0.75)
	var v_cyn: Color = MathGeoScript.pack_vertex_color(1.00, 0.00, 0.0, 1.00)

	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()

	# Surface 0: Heavy shotgun receiver, stock stub & pistol grip
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, 0.008, -0.05), Vector3(0.072, 0.086, 0.28), v_obs)
	_append_box(st, Vector3(0.0, -0.015, 0.145), Vector3(0.056, 0.076, 0.14), v_obs)
	_append_box(st, Vector3(0.0, -0.082, 0.055), Vector3(0.044, 0.11, 0.052), v_obs, Vector3(deg_to_rad(18.0), 0.0, 0.0))
	_commit_surface(st, mesh, mat_obsidian)

	# Surface 1: Twin parallel barrels + wide flared choke muzzle
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_cylinder(st, Vector3(-0.022, 0.028, -0.31), 0.017, 0.017, 0.42, 12, Vector3.FORWARD, v_gun)
	_append_cylinder(st, Vector3(0.022, 0.028, -0.31), 0.017, 0.017, 0.42, 12, Vector3.FORWARD, v_gun)
	_append_box(st, Vector3(0.0, 0.028, -0.505), Vector3(0.088, 0.048, 0.058), v_gun)
	_commit_surface(st, mesh, mat_gunmetal)

	# Surface 2: Frosted LN2 Cryo tank canister under/left of receiver
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_cylinder(st, Vector3(-0.044, -0.036, -0.14), 0.028, 0.028, 0.24, 12, Vector3.FORWARD, v_frs)
	_commit_surface(st, mesh, mat_frost)

	# Surface 3: Old Gold pressure straps + top ghost-ring rail
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_cylinder(st, Vector3(-0.044, -0.036, -0.08), 0.031, 0.031, 0.018, 12, Vector3.FORWARD, v_gld)
	_append_cylinder(st, Vector3(-0.044, -0.036, -0.20), 0.031, 0.031, 0.018, 12, Vector3.FORWARD, v_gld)
	_append_box(st, Vector3(0.0, 0.056, -0.12), Vector3(0.024, 0.010, 0.24), v_gld)
	_commit_surface(st, mesh, mat_gold)

	# Surface 4: Twin bright Cyan coolant feed tubes + frost vent strips
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_cylinder(st, Vector3(-0.044, 0.002, -0.24), 0.007, 0.007, 0.24, 8, Vector3.FORWARD, v_cyn)
	_append_cylinder(st, Vector3(0.042, 0.014, -0.24), 0.006, 0.006, 0.22, 8, Vector3.FORWARD, v_cyn)
	_append_box(st, Vector3(-0.045, 0.028, -0.505), Vector3(0.006, 0.024, 0.038), v_cyn)
	_append_box(st, Vector3(0.045, 0.028, -0.505), Vector3(0.006, 0.024, 0.038), v_cyn)
	_commit_surface(st, mesh, _cryo_glow_mat)

	var body_inst := MeshInstance3D.new()
	body_inst.name = "CryoScatterMesh"
	body_inst.mesh = mesh
	root.add_child(body_inst)

	# Animated PumpSlide forend child node
	_cryo_pump_slide = Node3D.new()
	_cryo_pump_slide.name = "PumpSlide"
	root.add_child(_cryo_pump_slide)

	var pump_mesh := ArrayMesh.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, -0.018, -0.32), Vector3(0.070, 0.042, 0.16), v_gun)
	for r: int in range(4):
		var z_rib: float = -0.265 - float(r) * 0.034
		_append_box(st, Vector3(0.0, -0.022, z_rib), Vector3(0.076, 0.034, 0.012), v_obs)
	_commit_surface(st, pump_mesh, mat_gunmetal)

	var pump_inst := MeshInstance3D.new()
	pump_inst.name = "PumpSlideMesh"
	pump_inst.mesh = pump_mesh
	_cryo_pump_slide.add_child(pump_inst)

	var muzzle := Marker3D.new()
	muzzle.name = "Socket_Muzzle"
	muzzle.position = Vector3(0.0, 0.028, -0.54)
	root.add_child(muzzle)
	_weapon_muzzles[SchemasScript.WEAPON_CRYO_SCATTER] = muzzle
	return root


func _build_zucrow_carbine_model() -> Node3D:
	var root := Node3D.new()
	root.name = "Model_zucrow_carbine"

	var mat_obsidian: StandardMaterial3D = _make_pbr_mat(COL_OBSIDIAN, 0.28, 0.56)
	var mat_gunmetal: StandardMaterial3D = _make_pbr_mat(COL_GUNMETAL, 0.82, 0.30)
	var mat_gold: StandardMaterial3D = _make_pbr_mat(COL_OLD_GOLD, 0.88, 0.25)
	_zucrow_core_mat = _make_pbr_mat(COL_PLASMA_BLUE, 0.12, 0.18, COL_PLASMA_BLUE, 1.35)
	var mat_holo: StandardMaterial3D = _make_pbr_mat(COL_CRYO_CYAN, 0.0, 0.1, COL_CRYO_CYAN, 1.05, 0.42, true)

	var v_obs: Color = MathGeoScript.pack_vertex_color(0.88, 0.05, 0.0, 0.0)
	var v_gun: Color = MathGeoScript.pack_vertex_color(0.92, 0.05, 0.0, 0.25)
	var v_gld: Color = MathGeoScript.pack_vertex_color(0.96, 0.02, 0.0, 0.60)
	var v_pls: Color = MathGeoScript.pack_vertex_color(1.00, 0.00, 0.0, 1.00)

	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()

	# Surface 0: Aerospace Obsidian carbine body, rear battery mag & angled foregrip
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, 0.005, -0.08), Vector3(0.062, 0.080, 0.32), v_obs)
	_append_box(st, Vector3(0.0, -0.075, 0.05), Vector3(0.042, 0.105, 0.050), v_obs, Vector3(deg_to_rad(15.0), 0.0, 0.0))
	_append_box(st, Vector3(0.0, -0.078, -0.06), Vector3(0.036, 0.110, 0.056), v_obs, Vector3(deg_to_rad(-8.0), 0.0, 0.0))
	_append_box(st, Vector3(0.0, -0.052, -0.30), Vector3(0.034, 0.068, 0.036), v_obs, Vector3(deg_to_rad(-24.0), 0.0, 0.0))
	_commit_surface(st, mesh, mat_obsidian)

	# Surface 1: Gunmetal barrel shroud + 4 radial accelerator heat-sink fins
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, 0.038, -0.34), Vector3(0.046, 0.018, 0.28), v_gun)
	_append_box(st, Vector3(0.0, -0.018, -0.34), Vector3(0.042, 0.016, 0.26), v_gun)
	for f: int in range(4):
		var z_fin: float = -0.25 - float(f) * 0.052
		_append_box(st, Vector3(0.0, 0.012, z_fin), Vector3(0.064, 0.056, 0.010), v_gun)
	_commit_surface(st, mesh, mat_gunmetal)

	# Surface 2: Old Gold side rails + hooded top telemetry optic frame
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(-0.034, 0.022, -0.14), Vector3(0.008, 0.012, 0.36), v_gld)
	_append_box(st, Vector3(0.034, 0.022, -0.14), Vector3(0.008, 0.012, 0.36), v_gld)
	_append_box(st, Vector3(-0.022, 0.070, -0.08), Vector3(0.006, 0.038, 0.072), v_gld)
	_append_box(st, Vector3(0.022, 0.070, -0.08), Vector3(0.006, 0.038, 0.072), v_gld)
	_append_box(st, Vector3(0.0, 0.088, -0.08), Vector3(0.050, 0.006, 0.072), v_gld)
	_commit_surface(st, mesh, mat_gold)

	# Surface 3: Exposed glowing Plasma accelerator core cylinder
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_cylinder(st, Vector3(0.0, 0.012, -0.34), 0.016, 0.016, 0.30, 12, Vector3.FORWARD, v_pls)
	_commit_surface(st, mesh, _zucrow_core_mat)

	# Surface 4: Translucent holographic reticle lens
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, 0.068, -0.08), Vector3(0.038, 0.028, 0.004), v_pls)
	_commit_surface(st, mesh, mat_holo)

	var body_inst := MeshInstance3D.new()
	body_inst.name = "ZucrowCarbineMesh"
	body_inst.mesh = mesh
	root.add_child(body_inst)

	var muzzle := Marker3D.new()
	muzzle.name = "Socket_Muzzle"
	muzzle.position = Vector3(0.0, 0.014, -0.50)
	root.add_child(muzzle)
	_weapon_muzzles[SchemasScript.WEAPON_ZUCROW_CARBINE] = muzzle
	return root


func _build_lorentz_railgun_model() -> Node3D:
	var root := Node3D.new()
	root.name = "Model_lorentz_railgun"

	var mat_obsidian: StandardMaterial3D = _make_pbr_mat(COL_OBSIDIAN, 0.30, 0.54)
	var mat_copper_rail: StandardMaterial3D = _make_pbr_mat(COL_COPPER.lerp(COL_STEEL_LIGHT, 0.35), 0.94, 0.22)
	var mat_gold: StandardMaterial3D = _make_pbr_mat(COL_OLD_GOLD, 0.88, 0.24)
	_railgun_cap_mat = _make_pbr_mat(COL_GOLD_HDR, 0.25, 0.20, COL_GOLD_HDR, 1.15)
	_railgun_reticle_mat = _make_pbr_mat(COL_GOLD_HDR, 0.0, 0.15, COL_GOLD_HDR, 1.15, 0.55, true)
	var mat_battery_stripe: StandardMaterial3D = _make_pbr_mat(COL_AMBER_LED, 0.15, 0.35, COL_AMBER_LED, 1.20)

	var v_obs: Color = MathGeoScript.pack_vertex_color(0.86, 0.06, 0.0, 0.0)
	var v_ral: Color = MathGeoScript.pack_vertex_color(0.95, 0.04, 0.0, 0.35)
	var v_gld: Color = MathGeoScript.pack_vertex_color(0.96, 0.02, 0.0, 0.70)
	var v_cap: Color = MathGeoScript.pack_vertex_color(1.00, 0.00, 0.0, 1.00)

	var mesh := ArrayMesh.new()
	var st := SurfaceTool.new()

	# Surface 0: Heavy Obsidian receiver, rear stock frame & grip
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, 0.006, -0.02), Vector3(0.084, 0.098, 0.28), v_obs)
	_append_box(st, Vector3(0.0, -0.012, 0.175), Vector3(0.064, 0.086, 0.14), v_obs)
	_append_box(st, Vector3(0.0, -0.086, 0.055), Vector3(0.046, 0.115, 0.054), v_obs, Vector3(deg_to_rad(14.0), 0.0, 0.0))
	_commit_surface(st, mesh, mat_obsidian)

	# Surface 1: Exposed parallel twin upper & lower electromagnetic rails (len 0.58m)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, 0.032, -0.40), Vector3(0.028, 0.018, 0.58), v_ral)
	_append_box(st, Vector3(0.0, -0.018, -0.40), Vector3(0.028, 0.018, 0.58), v_ral)
	_commit_surface(st, mesh, mat_copper_rail)

	# Surface 2: 5 Old Gold #CFB991 structural yoke clamps + top dual-post sight frame
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y_idx: int in range(5):
		var z_yoke: float = -0.18 - float(y_idx) * 0.11
		_append_box(st, Vector3(-0.026, 0.007, z_yoke), Vector3(0.012, 0.072, 0.024), v_gld)
		_append_box(st, Vector3(0.026, 0.007, z_yoke), Vector3(0.012, 0.072, 0.024), v_gld)
		_append_box(st, Vector3(0.0, 0.044, z_yoke), Vector3(0.064, 0.008, 0.024), v_gld)
	_append_box(st, Vector3(-0.026, 0.080, -0.08), Vector3(0.007, 0.046, 0.056), v_gld)
	_append_box(st, Vector3(0.026, 0.080, -0.08), Vector3(0.007, 0.046, 0.056), v_gld)
	_commit_surface(st, mesh, mat_gold)

	# Surface 3: Left & right HDR Old Gold capacitor banks (ramps 1.8 -> 9.0 on charge)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(-0.048, 0.012, -0.22), Vector3(0.016, 0.042, 0.24), v_cap)
	_append_box(st, Vector3(0.048, 0.012, -0.22), Vector3(0.016, 0.042, 0.24), v_cap)
	_append_box(st, Vector3(0.0, 0.007, -0.40), Vector3(0.010, 0.012, 0.54), v_cap)
	_commit_surface(st, mesh, _railgun_cap_mat)

	# Surface 4: Holographic charge reticle optic
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(0.0, 0.080, -0.08), Vector3(0.044, 0.026, 0.004), v_cap)
	_commit_surface(st, mesh, _railgun_reticle_mat)

	var body_inst := MeshInstance3D.new()
	body_inst.name = "LorentzRailgunMesh"
	body_inst.mesh = mesh
	root.add_child(body_inst)

	# Animated 48V Spin E-Scooter BatteryPack on left-rear bay
	_railgun_battery_pack = Node3D.new()
	_railgun_battery_pack.name = "BatteryPack"
	root.add_child(_railgun_battery_pack)

	var bat_mesh := ArrayMesh.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(-0.062, -0.006, 0.02), Vector3(0.036, 0.068, 0.145), v_obs)
	_commit_surface(st, bat_mesh, mat_obsidian)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(st, Vector3(-0.082, 0.002, 0.02), Vector3(0.005, 0.022, 0.125), v_cap)
	_commit_surface(st, bat_mesh, mat_battery_stripe)

	var bat_inst := MeshInstance3D.new()
	bat_inst.name = "SpinBatteryMesh"
	bat_inst.mesh = bat_mesh
	_railgun_battery_pack.add_child(bat_inst)

	var muzzle := Marker3D.new()
	muzzle.name = "Socket_Muzzle"
	muzzle.position = Vector3(0.0, 0.008, -0.70)
	root.add_child(muzzle)
	_weapon_muzzles[SchemasScript.WEAPON_LORENTZ_RAILGUN] = muzzle
	return root


static func _commit_surface(st: SurfaceTool, mesh: ArrayMesh, mat: Material) -> void:
	st.index()
	var surf_idx: int = mesh.get_surface_count()
	st.commit(mesh)
	mesh.surface_set_material(surf_idx, mat)


static func _append_quad_cw(
	st: SurfaceTool,
	p0: Vector3,
	p1: Vector3,
	p2: Vector3,
	p3: Vector3,
	normal: Vector3,
	vcol: Color
) -> void:
	# Godot 4 CW outward winding when (p1 - p0).cross(p3 - p0) aligns with normal:
	# Tri 1: (p0, p3, p2), Tri 2: (p0, p2, p1).
	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 0.0))
	st.set_color(vcol)
	st.add_vertex(p0)

	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 1.0))
	st.set_color(vcol)
	st.add_vertex(p3)

	st.set_normal(normal)
	st.set_uv(Vector2(1.0, 1.0))
	st.set_color(vcol)
	st.add_vertex(p2)

	st.set_normal(normal)
	st.set_uv(Vector2(0.0, 0.0))
	st.set_color(vcol)
	st.add_vertex(p0)

	st.set_normal(normal)
	st.set_uv(Vector2(1.0, 1.0))
	st.set_color(vcol)
	st.add_vertex(p2)

	st.set_normal(normal)
	st.set_uv(Vector2(1.0, 0.0))
	st.set_color(vcol)
	st.add_vertex(p1)


static func _append_box(
	st: SurfaceTool,
	center: Vector3,
	size: Vector3,
	vcol: Color,
	rot_euler: Vector3 = Vector3.ZERO
) -> void:
	var h: Vector3 = size * 0.5
	var b: Basis = Basis.from_euler(rot_euler)
	var xf := Transform3D(b, center)

	var faces: Array = [
		[Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3.BACK],
		[Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3.FORWARD],
		[Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3.RIGHT],
		[Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, h.y, -h.z), Vector3.LEFT],
		[Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3.UP],
		[Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z), Vector3.DOWN],
	]
	for face: Array in faces:
		var p0: Vector3 = xf * (face[0] as Vector3)
		var p1: Vector3 = xf * (face[1] as Vector3)
		var p2: Vector3 = xf * (face[2] as Vector3)
		var p3: Vector3 = xf * (face[3] as Vector3)
		var n: Vector3 = (b * (face[4] as Vector3)).normalized()
		_append_quad_cw(st, p0, p1, p2, p3, n, vcol)


static func _append_cylinder(
	st: SurfaceTool,
	center: Vector3,
	radius_top: float,
	radius_bot: float,
	length: float,
	segments: int,
	axis: Vector3,
	vcol: Color
) -> void:
	var segs: int = maxi(6, segments)
	var a: Vector3 = axis.normalized()
	var ref: Vector3 = Vector3.UP if absf(a.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var r_vec: Vector3 = ref.cross(a).normalized()
	var f_vec: Vector3 = a.cross(r_vec).normalized()
	# Verify right-handed (r_vec x f_vec = +a)
	if r_vec.cross(f_vec).dot(a) < 0.0:
		f_vec = -f_vec

	var half_l: float = length * 0.5
	var bot_c: Vector3 = center - a * half_l
	var top_c: Vector3 = center + a * half_l

	for i: int in range(segs):
		var t0: float = TAU * float(i) / float(segs)
		var t1: float = TAU * float(i + 1) / float(segs)
		var d0: Vector3 = r_vec * cos(t0) + f_vec * sin(t0)
		var d1: Vector3 = r_vec * cos(t1) + f_vec * sin(t1)
		var n_side: Vector3 = (d0 + d1).normalized()

		var b0: Vector3 = bot_c + d0 * radius_bot
		var b1: Vector3 = bot_c + d1 * radius_bot
		var p1_top: Vector3 = top_c + d1 * radius_top
		var p0_top: Vector3 = top_c + d0 * radius_top
		_append_quad_cw(st, b0, b1, p1_top, p0_top, n_side, vcol)

		# Top cap (CW outward +a): (top_c, p1_top, p0_top)
		st.set_normal(a)
		st.set_uv(Vector2(0.5, 0.5))
		st.set_color(vcol)
		st.add_vertex(top_c)
		st.set_normal(a)
		st.set_uv(Vector2(0.5 + 0.5 * cos(t1), 0.5 + 0.5 * sin(t1)))
		st.set_color(vcol)
		st.add_vertex(p1_top)
		st.set_normal(a)
		st.set_uv(Vector2(0.5 + 0.5 * cos(t0), 0.5 + 0.5 * sin(t0)))
		st.set_color(vcol)
		st.add_vertex(p0_top)

		# Bottom cap (CW outward -a): (bot_c, b0, b1)
		st.set_normal(-a)
		st.set_uv(Vector2(0.5, 0.5))
		st.set_color(vcol)
		st.add_vertex(bot_c)
		st.set_normal(-a)
		st.set_uv(Vector2(0.5 + 0.5 * cos(t0), 0.5 + 0.5 * sin(t0)))
		st.set_color(vcol)
		st.add_vertex(b0)
		st.set_normal(-a)
		st.set_uv(Vector2(0.5 + 0.5 * cos(t1), 0.5 + 0.5 * sin(t1)))
		st.set_color(vcol)
		st.add_vertex(b1)
