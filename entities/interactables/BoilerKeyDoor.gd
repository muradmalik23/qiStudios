extends Node3D
## BoilerKey 2FA Security Door & -12m Underground Steam Tunnel Hatch (M4B-1).
## Supports:
##   1. Standard 2FA BoilerKey security doors (starts locked; unauthorized [E] or failed hack
##      keeps door locked + solid collider and triggers VO_PA_AUR_07 alarm; [Q] hack_optic_blind
##      spoofs Duo unlock with 0 Heat and 0 alarm, sliding the bulkhead leaf open).
##   2. All 6 canonical -12m Underground Steam Tunnel Hatches (HATCH_BHEE, HATCH_STEW, HATCH_KNOY,
##      HATCH_WALC unlocked by default; HATCH_LWSN & HATCH_ANVIL campaign-gated via GameState flags
##      and immune to Optic Blind spoof until unlocked). Bidirectional Jolt-safe traversal landing
##      at Y=-11.65m underground and Y=+0.35m on surface (clearing PropBuilder's +0.075m grate rim).

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")
const MATERIAL_LIBRARY_PATH: String = "res://materials/MaterialLibrary.gd"
const ARCH_PRIMITIVES_PATH: String = "res://procgen/ArchPrimitives.gd"

const VO_PA_AUR_07_SPEAKER: String = "AURELIUS"
const VO_PA_AUR_07_LINE: String = "BoilerKey Authentication Timeout! Security starts with Duo!"
const OPTIONAL_HATCH_GLB_ID: StringName = &"prop_steam_hatch"
const OPTIONAL_HATCH_GLB_PATH: String = "res://assets/models/prop_steam_hatch.glb"
const SPAWN_Y_CLEARANCE_M: float = 0.35

const COLOR_LOCKED_CRIMSON: Color = Color(1.0, 0.14, 0.22, 1.0)
const COLOR_CAMPAIGN_GOLD: Color = Color(1.0, 0.721569, 0.109804, 1.0)
const COLOR_UNLOCKED_CYAN: Color = Color(0.149020, 0.878431, 1.0, 1.0)

const CANONICAL_HATCH_SPECS: Dictionary = {
	&"HATCH_BHEE": {
		"label": "BHEE Courtyard Steam Hatch",
		"surface_pos": Vector3(135.0, 0.0, -145.0),
		"tunnel_pos": Vector3(135.0, -12.0, -145.0),
		"destination_pos": Vector3(135.0, -12.0, -145.0),
		"locked_by_default": false,
		"unlock_flag": &"",
	},
	&"HATCH_STEW": {
		"label": "Stewart Center West Steam Hatch",
		"surface_pos": Vector3(80.0, 0.0, 205.0),
		"tunnel_pos": Vector3(80.0, -12.0, 205.0),
		"destination_pos": Vector3(80.0, -12.0, 205.0),
		"locked_by_default": false,
		"unlock_flag": &"",
	},
	&"HATCH_KNOY": {
		"label": "Knoy Motor Pool Steam Hatch",
		"surface_pos": Vector3(215.0, 0.0, -135.0),
		"tunnel_pos": Vector3(215.0, -12.0, -135.0),
		"destination_pos": Vector3(215.0, -12.0, -135.0),
		"locked_by_default": false,
		"unlock_flag": &"",
	},
	&"HATCH_WALC": {
		"label": "WALC South Plaza Steam Hatch",
		"surface_pos": Vector3(95.0, 0.0, 70.0),
		"tunnel_pos": Vector3(95.0, -12.0, 70.0),
		"destination_pos": Vector3(95.0, -12.0, 70.0),
		"locked_by_default": false,
		"unlock_flag": &"",
	},
	&"HATCH_LWSN": {
		"label": "Lawson CS South Steam Hatch",
		"surface_pos": Vector3(-225.0, 0.0, -40.0),
		"tunnel_pos": Vector3(-225.0, -12.0, -40.0),
		"destination_pos": Vector3(-225.0, -12.0, -40.0),
		"locked_by_default": true,
		"unlock_flag": &"hatch_lwsn_unlocked",
	},
	&"HATCH_ANVIL": {
		"label": "Anvil-X Subterranean Blast Door",
		"surface_pos": Vector3(-45.0, 0.0, 46.8),
		"tunnel_pos": Vector3(-45.0, -12.0, 45.0),
		"destination_pos": Vector3(0.0, -12.0, 0.0),
		"locked_by_default": true,
		"unlock_flag": &"hatch_anvil_unlocked",
	},
}

signal door_unlocked(door_id: StringName, source: StringName)
signal door_state_changed(door_id: StringName, is_open: bool)
signal access_denied(door_id: StringName)
signal hatch_traversed(door_id: StringName, actor: Node3D, destination: Vector3, entering_tunnels: bool)

@export var door_id: StringName = &"DOOR_BOILERKEY_01":
	set(value):
		var prev_id: StringName = door_id
		door_id = value
		if String(door_id).to_upper().begins_with("HATCH_"):
			is_tunnel_hatch = true
			set_meta(&"hatch_id", door_id)
			if is_inside_tree() and not is_in_group(&"steam_hatches"):
				add_to_group(&"steam_hatches")
		if _initialized:
			var id_changed: bool = (prev_id != door_id)
			_apply_canonical_hatch_defaults_if_needed(id_changed)
			_sync_lock_from_game_state()
			_apply_mode_layout()
			_update_visual_and_collision_state()
			_refresh_prompt_meta()
			if is_tunnel_hatch and is_inside_tree():
				_try_mount_imported_hatch_glb()

@export var is_tunnel_hatch: bool = false:
	set(value):
		is_tunnel_hatch = value
		if is_tunnel_hatch:
			set_meta(&"hatch_id", door_id)
			if is_inside_tree() and not is_in_group(&"steam_hatches"):
				add_to_group(&"steam_hatches")
		if _initialized:
			_apply_mode_layout()
			_update_visual_and_collision_state()
			_refresh_prompt_meta()

@export var is_locked: bool = true:
	set(value):
		is_locked = value
		if _constructed and not _applying_defaults:
			_user_set_lock = true
		if is_locked:
			is_open = false
		if _initialized:
			_update_visual_and_collision_state()
			_refresh_prompt_meta()

@export var required_unlock_flag: StringName = &"":
	set(value):
		required_unlock_flag = value
		if _initialized:
			_sync_lock_from_game_state()
			_update_visual_and_collision_state()
			_refresh_prompt_meta()

@export var destination_pos: Vector3 = Vector3.ZERO:
	set(value):
		destination_pos = value
		if _constructed and not _applying_defaults:
			_has_custom_destination = (value != Vector3.ZERO and value.is_finite())

@export var surface_pos: Vector3 = Vector3.ZERO

@export var tunnel_pos: Vector3 = Vector3.ZERO:
	set(value):
		tunnel_pos = value
		if _constructed and not _applying_defaults and value != Vector3.ZERO and value.is_finite():
			_has_custom_destination = false

@export var door_label: String = ""
@export var open_slide_distance: float = 2.05
@export var open_speed: float = 5.5
@export var allow_quickhack_unlock: bool = true

var hatch_id: StringName:
	get:
		return door_id
	set(value):
		door_id = value

var locked: bool:
	get:
		return is_locked
	set(value):
		is_locked = value

var is_open: bool = false
var alarm_triggered: bool = false
var is_alarmed: bool = false

@onready var _door_visual_root: Node3D = get_node_or_null("DoorVisualRoot") as Node3D
@onready var _frame_mesh: MeshInstance3D = get_node_or_null("DoorVisualRoot/FrameMesh") as MeshInstance3D
@onready var _door_leaf_pivot: Node3D = get_node_or_null("DoorVisualRoot/DoorLeafPivot") as Node3D
@onready var _door_leaf_mesh: MeshInstance3D = get_node_or_null("DoorVisualRoot/DoorLeafPivot/DoorLeafMesh") as MeshInstance3D
@onready var _door_blocker_body: StaticBody3D = get_node_or_null("DoorVisualRoot/DoorLeafPivot/DoorBlockerBody") as StaticBody3D
@onready var _door_blocker_shape: CollisionShape3D = get_node_or_null("DoorVisualRoot/DoorLeafPivot/DoorBlockerBody/DoorBlockerShape") as CollisionShape3D
@onready var _status_strip_mesh: MeshInstance3D = get_node_or_null("DoorVisualRoot/StatusStripMesh") as MeshInstance3D

@onready var _hatch_visual_root: Node3D = get_node_or_null("HatchVisualRoot") as Node3D
@onready var _hatch_collar_mesh: MeshInstance3D = get_node_or_null("HatchVisualRoot/HatchCollarMesh") as MeshInstance3D
@onready var _hatch_lid_pivot: Node3D = get_node_or_null("HatchVisualRoot/HatchLidPivot") as Node3D
@onready var _hatch_lid_mesh: MeshInstance3D = get_node_or_null("HatchVisualRoot/HatchLidPivot/HatchLidMesh") as MeshInstance3D
@onready var _hatch_status_ring_mesh: MeshInstance3D = get_node_or_null("HatchVisualRoot/HatchStatusRingMesh") as MeshInstance3D

@onready var _status_light: OmniLight3D = get_node_or_null("StatusLight") as OmniLight3D
@onready var _interact_area: Area3D = get_node_or_null("InteractArea") as Area3D
@onready var _interact_shape: CollisionShape3D = get_node_or_null("InteractArea/InteractShape") as CollisionShape3D

var _status_mat: StandardMaterial3D = null
var _glb_hatch_visual: Node3D = null
var _glb_hatch_led_mesh: MeshInstance3D = null
var _constructed: bool = false
var _initialized: bool = false
var _applying_defaults: bool = false
var _user_set_lock: bool = false
var _applied_canonical_id: StringName = &""
var _has_custom_destination: bool = false
var _reject_flash_timer: float = 0.0
var _player_in_range: bool = false
var _prompt_owned: bool = false
var _last_prompt_emitted: String = ""
var _last_in_tunnels: bool = false
var _last_faraday_bypass_active: bool = false


func _init() -> void:
	_constructed = true


func _ready() -> void:
	for grp: StringName in [&"interactable", &"hackable", &"boilerkey_doors"]:
		if not is_in_group(grp):
			add_to_group(grp)

	if _door_blocker_body != null:
		PhysicsLayersScript.configure_static(_door_blocker_body)
		if not _door_blocker_body.is_in_group(&"interactable"):
			_door_blocker_body.add_to_group(&"interactable")

	if _interact_area != null:
		PhysicsLayersScript.configure_interactable(_interact_area)
		if not _interact_area.is_in_group(&"interactable"):
			_interact_area.add_to_group(&"interactable")
		if not _interact_area.body_entered.is_connected(_on_interact_body_entered):
			_interact_area.body_entered.connect(_on_interact_body_entered)
		if not _interact_area.body_exited.is_connected(_on_interact_body_exited):
			_interact_area.body_exited.connect(_on_interact_body_exited)

	if _status_light != null:
		_status_light.shadow_enabled = false
		_status_light.distance_fade_enabled = true

	_setup_instance_status_material()
	_build_procedural_meshes()

	if String(door_id).to_upper().begins_with("HATCH_"):
		is_tunnel_hatch = true

	if is_tunnel_hatch:
		set_meta(&"hatch_id", door_id)
		if not is_in_group(&"steam_hatches"):
			add_to_group(&"steam_hatches")
		_apply_canonical_hatch_defaults_if_needed(false)
		_try_mount_imported_hatch_glb()

	_sync_lock_from_game_state()
	_initialized = true
	_apply_mode_layout()
	_update_visual_and_collision_state()
	_refresh_prompt_meta()


func _exit_tree() -> void:
	_clear_owned_prompt()


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.25)

	if required_unlock_flag != &"":
		var before_lock: bool = is_locked
		_sync_lock_from_game_state()
		if before_lock != is_locked:
			_update_visual_and_collision_state()
			_refresh_prompt_meta()
			if _player_in_range:
				_push_owned_prompt()

	if is_tunnel_hatch:
		var gs_tun: Node = _get_autoload(&"GameState")
		var now_in_tunnels: bool = (gs_tun != null and bool(gs_tun.get(&"is_in_steam_tunnels")))
		if now_in_tunnels != _last_in_tunnels:
			_last_in_tunnels = now_in_tunnels
			_refresh_prompt_meta()
			if _player_in_range:
				_push_owned_prompt()
	elif is_locked and door_id == &"SecurityDoor_BHEE_007B":
		var now_bypass: bool = _is_m01_bhee_faraday_bypass_active()
		if now_bypass != _last_faraday_bypass_active:
			_last_faraday_bypass_active = now_bypass
			_refresh_prompt_meta()
			if _player_in_range:
				_push_owned_prompt()

	if _reject_flash_timer > 0.0:
		_reject_flash_timer = maxf(0.0, _reject_flash_timer - dt)
		_update_status_led()

	# Smoothly slide standard 2FA door leaf (or HATCH_ANVIL blast door) open/closed
	if _door_leaf_pivot != null:
		var target_x: float = open_slide_distance if (is_open and not is_locked) else 0.0
		_door_leaf_pivot.position.x = move_toward(_door_leaf_pivot.position.x, target_x, maxf(open_speed, 0.5) * dt)

	# Slightly tilt unlocked surface hatch lid for clear visual affordance
	if _hatch_lid_pivot != null and is_tunnel_hatch:
		var target_rot_x: float = -0.18 if not is_locked else 0.0
		_hatch_lid_pivot.rotation.x = move_toward(_hatch_lid_pivot.rotation.x, target_rot_x, 2.2 * dt)


# ==============================================================================
# Configuration Helpers (Flexible for MainWorld / Missions / Tests)
# ==============================================================================

func configure_door(
	id: StringName,
	locked_default: bool = true,
	unlock_flag: StringName = &"",
	label: String = ""
) -> void:
	door_id = id
	is_tunnel_hatch = false
	_applied_canonical_id = &""
	_has_custom_destination = false
	required_unlock_flag = unlock_flag
	door_label = label
	is_locked = locked_default
	is_open = not is_locked
	alarm_triggered = false
	is_alarmed = false
	_user_set_lock = true
	_sync_lock_from_game_state()
	_apply_mode_layout()
	_update_visual_and_collision_state()
	_refresh_prompt_meta()


func configure_hatch(
	id: StringName,
	surf_or_bottom: Variant = Vector3.ZERO,
	tun_pos: Vector3 = Vector3.ZERO,
	locked_default: Variant = null,
	unlock_flag: StringName = &"",
	label: String = ""
) -> void:
	door_id = id
	is_tunnel_hatch = true
	set_meta(&"hatch_id", id)
	if not is_in_group(&"steam_hatches"):
		add_to_group(&"steam_hatches")

	var at_tunnel_bottom: bool = false
	var explicit_surf: Vector3 = Vector3.ZERO
	if typeof(surf_or_bottom) == TYPE_BOOL:
		at_tunnel_bottom = bool(surf_or_bottom)
	elif surf_or_bottom is Vector3:
		explicit_surf = surf_or_bottom as Vector3

	var spec: Dictionary = _get_canonical_hatch_spec(id)
	var prev_applying: bool = _applying_defaults
	_applying_defaults = true

	if explicit_surf != Vector3.ZERO and explicit_surf.is_finite():
		surface_pos = explicit_surf
	elif spec.has("surface_pos"):
		surface_pos = spec["surface_pos"] as Vector3

	if tun_pos != Vector3.ZERO and tun_pos.is_finite():
		tunnel_pos = tun_pos
	elif spec.has("tunnel_pos"):
		tunnel_pos = spec["tunnel_pos"] as Vector3
	elif surface_pos != Vector3.ZERO:
		tunnel_pos = Vector3(surface_pos.x, SchemasScript.STEAM_TUNNEL_Y, surface_pos.z)

	if at_tunnel_bottom and surface_pos != Vector3.ZERO:
		destination_pos = surface_pos
	elif spec.has("destination_pos"):
		destination_pos = spec["destination_pos"] as Vector3
	else:
		destination_pos = tunnel_pos
	_has_custom_destination = false

	if unlock_flag != &"":
		required_unlock_flag = unlock_flag
	elif spec.has("unlock_flag"):
		required_unlock_flag = spec["unlock_flag"] as StringName
	else:
		required_unlock_flag = &""

	if not label.strip_edges().is_empty():
		door_label = label
	elif spec.has("label"):
		door_label = str(spec["label"])

	if typeof(locked_default) == TYPE_BOOL:
		is_locked = bool(locked_default)
		_user_set_lock = true
	elif spec.has("locked_by_default"):
		is_locked = bool(spec["locked_by_default"])
		_user_set_lock = false
	else:
		is_locked = false
		_user_set_lock = false

	_applied_canonical_id = id if not spec.is_empty() else &""
	_applying_defaults = prev_applying

	alarm_triggered = false
	is_alarmed = false
	_sync_lock_from_game_state()
	_apply_mode_layout()
	_update_visual_and_collision_state()
	_refresh_prompt_meta()
	if is_inside_tree():
		_try_mount_imported_hatch_glb()


# ==============================================================================
# Lock State, Unlock, Open & Alarm API
# ==============================================================================

func is_effectively_locked() -> bool:
	_sync_lock_from_game_state()
	return is_locked


func is_door_locked() -> bool:
	return is_effectively_locked()


func get_is_locked() -> bool:
	return is_effectively_locked()


func get_is_open() -> bool:
	return is_open


func set_open(open_flag: bool) -> void:
	if is_effectively_locked() and open_flag:
		return
	var changed: bool = (is_open != open_flag)
	is_open = open_flag
	_update_visual_and_collision_state()
	_refresh_prompt_meta()
	if changed:
		door_state_changed.emit(door_id, is_open)


func lock() -> void:
	is_locked = true
	is_open = false
	_user_set_lock = true
	_update_visual_and_collision_state()
	_refresh_prompt_meta()
	door_state_changed.emit(door_id, false)


func unlock(source: StringName = &"") -> bool:
	var was_locked: bool = is_effectively_locked()

	if required_unlock_flag != &"":
		var gs: Node = _get_autoload(&"GameState")
		if gs != null and gs.has_method(&"set_mission_flag"):
			gs.call(&"set_mission_flag", String(required_unlock_flag), true)

	alarm_triggered = false
	is_alarmed = false
	is_locked = false
	_user_set_lock = true

	if not is_tunnel_hatch or _is_anvil_blast_door():
		is_open = true

	_update_visual_and_collision_state()
	_refresh_prompt_meta()
	if _player_in_range:
		_push_owned_prompt()

	if was_locked:
		_play_sfx_3d(&"sfx_brightspace_chime", -2.0)
		door_unlocked.emit(door_id, source)
		door_state_changed.emit(door_id, is_open)
	return true


func fail_hack(actor: Variant = null) -> void:
	on_hack_failed(actor)


func on_hack_failed(_actor: Variant = null) -> void:
	is_locked = true
	is_open = false
	alarm_triggered = true
	is_alarmed = true
	_reject_flash_timer = 1.25

	_update_visual_and_collision_state()
	_refresh_prompt_meta()
	_play_sfx_3d(&"hack_error", 0.0)

	var bus: Node = _get_autoload(&"EventBus")
	if bus != null:
		if bus.has_signal(&"aurelius_broadcast"):
			bus.emit_signal(&"aurelius_broadcast", VO_PA_AUR_07_SPEAKER, VO_PA_AUR_07_LINE, 2, 5.5)
		if _player_in_range and bus.has_signal(&"interaction_prompt_changed"):
			bus.emit_signal(&"interaction_prompt_changed", true, "[LOCKED]", get_prompt_text())
			_prompt_owned = true
			_last_prompt_emitted = get_prompt_text()

	access_denied.emit(door_id)


# ==============================================================================
# Interaction & Quickhack API (Zero Heat on Valid Optic Blind!)
# ==============================================================================

func get_key_hint() -> String:
	return "[E]"


func _is_m01_bhee_faraday_bypass_active() -> bool:
	if is_tunnel_hatch or door_id != &"SecurityDoor_BHEE_007B":
		return false
	var mm: Node = _get_autoload(&"MissionManager")
	if mm == null or not is_instance_valid(mm):
		return false
	if not mm.has_method(&"get_current_mission_id") or not mm.has_method(&"get_current_objective_index"):
		return false
	var mid: StringName = StringName(str(mm.call(&"get_current_mission_id")))
	if mid != SchemasScript.MISSION_M01:
		return false
	return int(mm.call(&"get_current_objective_index")) == 1


func get_prompt_text() -> String:
	var label_name: String = _resolve_display_label()
	var text: String = ""
	if is_effectively_locked():
		if _is_m01_bhee_faraday_bypass_active():
			text = "%s — [Tab]+[Q] Optic Blind OR [E] Faraday Override" % label_name
		elif is_tunnel_hatch and required_unlock_flag != &"":
			text = "%s — Locked (Campaign Clearance Required)" % label_name
		else:
			text = "%s — BoilerKey 2FA Locked (Use [Q] Optic Blind)" % label_name
	elif is_tunnel_hatch:
		var gs: Node = _get_autoload(&"GameState")
		var in_tunnels: bool = (gs != null and bool(gs.get(&"is_in_steam_tunnels")))
		_last_in_tunnels = in_tunnels
		if _is_anvil_blast_door():
			text = "Enter Bell Tower Nexus via %s" % label_name
		elif in_tunnels:
			text = "Ascend to Surface via %s" % label_name
		else:
			text = "Descend into Steam Tunnels via %s" % label_name
	elif is_open:
		text = "%s — Unlocked" % label_name
	else:
		text = "Open %s" % label_name
	set_meta(&"interaction_label", text)
	return text


func get_interaction_prompt() -> String:
	return get_prompt_text()


func can_interact(_actor: Variant = null) -> bool:
	if typeof(_actor) != TYPE_NIL and (not is_instance_valid(_actor) or not (_actor is Node)):
		return false
	if is_effectively_locked():
		return _is_m01_bhee_faraday_bypass_active()
	return true


func try_open(actor: Variant = null) -> bool:
	return interact(actor)


func interact(actor: Variant = null) -> bool:
	if is_effectively_locked():
		if _is_m01_bhee_faraday_bypass_active():
			unlock(&"faraday_override")
			var bus_ov: Node = _get_autoload(&"EventBus")
			if bus_ov != null and bus_ov.has_signal(&"hack_executed"):
				bus_ov.emit_signal(&"hack_executed", self, SchemasScript.HACK_OPTIC_BLIND)
			var mm_ov: Node = _get_autoload(&"MissionManager")
			if (
				mm_ov != null
				and is_instance_valid(mm_ov)
				and mm_ov.has_method(&"get_current_mission_id")
				and mm_ov.has_method(&"get_current_objective_index")
				and mm_ov.has_method(&"advance_objective")
			):
				if (
					StringName(str(mm_ov.call(&"get_current_mission_id"))) == SchemasScript.MISSION_M01
					and int(mm_ov.call(&"get_current_objective_index")) == 1
				):
					mm_ov.call(&"advance_objective", {"event": &"faraday_override", "door_id": door_id})
			return true
		on_hack_failed(actor)
		return false

	if is_tunnel_hatch:
		var target_actor: Node3D = _resolve_traversal_actor(actor)
		if target_actor == null:
			return false
		return traverse_hatch(target_actor)

	if typeof(actor) != TYPE_NIL and (not is_instance_valid(actor) or not (actor is Node)):
		return false

	set_open(true)
	_play_sfx_3d(&"sfx_ui_click", -2.0)
	return true


func apply_quickhack(
	hack_id: StringName = &"hack_optic_blind",
	source: Variant = null,
	_params: Dictionary = {}
) -> bool:
	# CyberDeckAbility emits EventBus.hack_executed on true return -> emit_bus = false
	return _handle_quickhack(hack_id, source, false)


func receive_quickhack(hack_id: StringName = &"hack_optic_blind", source: Variant = null) -> bool:
	return _handle_quickhack(hack_id, source, true)


func apply_hack(hack_id: StringName = &"hack_optic_blind", source: Variant = null) -> bool:
	return _handle_quickhack(hack_id, source, true)


func on_hacked(hack_id: StringName = &"hack_optic_blind", source: Variant = null) -> bool:
	return _handle_quickhack(hack_id, source, true)


func spoof_unlock(hack_id: StringName = &"hack_optic_blind") -> bool:
	return _handle_quickhack(hack_id, null, true)


func _handle_quickhack(hack_id: StringName, source: Variant, emit_bus: bool) -> bool:
	if not is_effectively_locked():
		return false

	var resolved_id: StringName = hack_id if hack_id != &"" else SchemasScript.HACK_OPTIC_BLIND
	var valid_spoof: bool = (
		resolved_id == SchemasScript.HACK_OPTIC_BLIND
		or resolved_id == &"duo_spoof"
	)
	if not valid_spoof:
		on_hack_failed(source)
		return false

	if not allow_quickhack_unlock:
		on_hack_failed(source)
		return false

	# Campaign-gated Steam Tunnel hatches (HATCH_LWSN, HATCH_ANVIL) cannot be bypassed by Optic Blind
	if is_tunnel_hatch and required_unlock_flag != &"":
		on_hack_failed(source)
		return false

	# Clean Duo Spoof unlock: 0 Heat, 0 alarm, disables blocker collider, slides leaf open!
	unlock(resolved_id)
	if emit_bus:
		var bus: Node = _get_autoload(&"EventBus")
		if bus != null and bus.has_signal(&"hack_executed"):
			bus.emit_signal(&"hack_executed", self, resolved_id)
	return true


# ==============================================================================
# Bidirectional Jolt-Safe Steam Tunnel Traversal
# ==============================================================================

func traverse_hatch(actor: Variant = null) -> bool:
	if not is_tunnel_hatch:
		return false
	if is_effectively_locked():
		on_hack_failed(actor)
		return false
	if not _is_traversable_actor(actor):
		return false

	var actor_3d: Node3D = actor as Node3D
	if not actor_3d.global_position.is_finite():
		return false

	var coords: Dictionary = _resolve_hatch_endpoints()
	var spos: Vector3 = coords["surface"] as Vector3
	var tpos: Vector3 = coords["tunnel"] as Vector3

	var actor_y: float = actor_3d.global_position.y
	var dest_raw: Vector3
	var entering_tunnels: bool

	if _is_anvil_blast_door():
		if actor_y > -6.0:
			dest_raw = tpos
			entering_tunnels = true
		elif destination_pos != Vector3.ZERO and destination_pos.is_finite() and actor_3d.global_position.distance_to(destination_pos) > 4.0:
			dest_raw = destination_pos
			entering_tunnels = (dest_raw.y <= -6.0)
		else:
			dest_raw = tpos
			entering_tunnels = true
	else:
		if actor_y > -6.0:
			dest_raw = tpos
			entering_tunnels = true
		else:
			dest_raw = spos
			entering_tunnels = false

	return _teleport_actor_jolt_safe(actor_3d, dest_raw, entering_tunnels)


func exit_tunnel(actor: Variant = null) -> bool:
	if not is_tunnel_hatch:
		return false
	if is_effectively_locked():
		return false
	var target_actor: Node3D = _resolve_traversal_actor(actor)
	if not _is_traversable_actor(target_actor):
		return false

	var coords: Dictionary = _resolve_hatch_endpoints()
	var spos: Vector3 = coords["surface"] as Vector3
	return _teleport_actor_jolt_safe(target_actor, spos, false)


func return_to_surface(actor: Variant = null) -> bool:
	return exit_tunnel(actor)


func _teleport_actor_jolt_safe(actor: Node3D, raw_dest: Vector3, entering_tunnels: bool) -> bool:
	if not raw_dest.is_finite():
		return false

	var safe_dest: Vector3 = Vector3(raw_dest.x, raw_dest.y + SPAWN_Y_CLEARANCE_M, raw_dest.z)
	if actor is CharacterBody3D:
		var body: CharacterBody3D = actor as CharacterBody3D
		body.velocity = Vector3.ZERO
		var rid: RID = body.get_rid()
		if rid.is_valid():
			PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_STATIC)
		body.global_position = safe_dest
		body.force_update_transform()
		if rid.is_valid():
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, body.global_transform)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
			PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_KINEMATIC)
		body.reset_physics_interpolation()
	else:
		actor.global_position = safe_dest

	is_open = true
	var gs: Node = _get_autoload(&"GameState")
	if gs != null:
		gs.set(&"is_in_steam_tunnels", entering_tunnels)
		gs.set(&"player_position", safe_dest)
		if entering_tunnels:
			gs.set(&"panopticon_lock_progress", 0.0)

	var director: Node = _get_autoload(&"CampusDirector")
	if director != null:
		if entering_tunnels and director.has_method(&"set_panopticon_lock"):
			director.call(&"set_panopticon_lock", false, 0.0)
		if director.has_method(&"set_in_steam_tunnel"):
			director.call(&"set_in_steam_tunnel", entering_tunnels)
		if director.has_method(&"set_player_position"):
			director.call(&"set_player_position", safe_dest)

	_play_sfx_3d(&"sfx_vehicle_enter", -2.0)
	hatch_traversed.emit(door_id, actor, safe_dest, entering_tunnels)
	var mm_hatch: Node = _get_autoload(&"MissionManager")
	if (
		mm_hatch != null
		and is_instance_valid(mm_hatch)
		and mm_hatch.has_method(&"is_mission_active")
		and bool(mm_hatch.call(&"is_mission_active"))
		and mm_hatch.has_method(&"advance_objective")
	):
		mm_hatch.call(&"advance_objective", {
			"event": &"tunnel_traversed",
			"hatch_id": door_id,
			"destination": safe_dest,
			"entering_tunnels": entering_tunnels,
		})
	_refresh_prompt_meta()
	return true


func _resolve_hatch_endpoints() -> Dictionary:
	var base_pos: Vector3 = global_position if is_inside_tree() else Vector3.ZERO
	var spec: Dictionary = _get_canonical_hatch_spec(door_id)

	var spos: Vector3 = surface_pos
	if spos == Vector3.ZERO or not spos.is_finite():
		if spec.has("surface_pos"):
			spos = spec["surface_pos"] as Vector3
		elif SchemasScript.STEAM_HATCH_POSITIONS.has(door_id):
			var p: Vector3 = SchemasScript.STEAM_HATCH_POSITIONS[door_id] as Vector3
			spos = Vector3(p.x, 0.0, p.z)
		elif destination_pos != Vector3.ZERO and destination_pos.is_finite() and destination_pos.y > -6.0:
			spos = destination_pos
		else:
			spos = Vector3(base_pos.x, 0.0, base_pos.z)

	var tpos: Vector3 = tunnel_pos
	if tpos == Vector3.ZERO or not tpos.is_finite():
		if spec.has("tunnel_pos"):
			tpos = spec["tunnel_pos"] as Vector3
		elif not destination_pos.is_finite():
			tpos = destination_pos
		elif destination_pos != Vector3.ZERO and destination_pos.y <= -6.0:
			tpos = destination_pos
		else:
			tpos = Vector3(spos.x, SchemasScript.STEAM_TUNNEL_Y, spos.z)

	if _has_custom_destination and destination_pos != Vector3.ZERO and destination_pos.is_finite():
		if destination_pos.y <= -6.0:
			tpos = destination_pos
		else:
			spos = destination_pos

	return {"surface": spos, "tunnel": tpos}


func _is_traversable_actor(actor: Variant) -> bool:
	if typeof(actor) != TYPE_OBJECT or not is_instance_valid(actor) or not (actor is Node3D):
		return false
	var actor_3d: Node3D = actor as Node3D
	if not actor_3d.is_inside_tree() or actor_3d.is_queued_for_deletion():
		return false
	if actor_3d is VehicleBody3D or actor_3d.is_in_group(&"vehicles"):
		return false
	if actor_3d.has_method(&"is_in_vehicle") and bool(actor_3d.call(&"is_in_vehicle")):
		return false
	return true


func _resolve_traversal_actor(actor: Variant) -> Node3D:
	if typeof(actor) != TYPE_NIL:
		if is_instance_valid(actor) and actor is Node3D:
			var actor_3d: Node3D = actor as Node3D
			if actor_3d.is_inside_tree() and not actor_3d.is_queued_for_deletion():
				return actor_3d
		return null
	if is_inside_tree():
		var players: Array[Node] = get_tree().get_nodes_in_group(&"player")
		for p: Node in players:
			if is_instance_valid(p) and p is Node3D and p.is_inside_tree() and not p.is_queued_for_deletion():
				return p as Node3D
	return null


# ==============================================================================
# State Sync, Procedural Meshes & Visual Helpers
# ==============================================================================

func _apply_canonical_hatch_defaults_if_needed(force_refresh: bool = false) -> void:
	var spec: Dictionary = _get_canonical_hatch_spec(door_id)
	if spec.is_empty():
		if force_refresh and _applied_canonical_id != &"":
			var prev_spec: Dictionary = _get_canonical_hatch_spec(_applied_canonical_id)
			if prev_spec.has("unlock_flag") and required_unlock_flag == (prev_spec["unlock_flag"] as StringName):
				required_unlock_flag = &""
			_applied_canonical_id = &""
		return

	var switching_canonical: bool = force_refresh and (_applied_canonical_id != door_id)
	var prev_applying: bool = _applying_defaults
	_applying_defaults = true

	if (switching_canonical or surface_pos == Vector3.ZERO) and spec.has("surface_pos"):
		surface_pos = spec["surface_pos"] as Vector3
	if (switching_canonical or tunnel_pos == Vector3.ZERO) and spec.has("tunnel_pos"):
		tunnel_pos = spec["tunnel_pos"] as Vector3
	if (switching_canonical or destination_pos == Vector3.ZERO) and spec.has("destination_pos"):
		destination_pos = spec["destination_pos"] as Vector3
		if switching_canonical:
			_has_custom_destination = false
	if switching_canonical or required_unlock_flag == &"":
		required_unlock_flag = (spec["unlock_flag"] as StringName) if spec.has("unlock_flag") else &""
	if (switching_canonical or door_label.strip_edges().is_empty()) and spec.has("label"):
		door_label = str(spec["label"])
	if not _user_set_lock and spec.has("locked_by_default"):
		is_locked = bool(spec["locked_by_default"])

	_applied_canonical_id = door_id
	_applying_defaults = prev_applying


func _sync_lock_from_game_state() -> void:
	if required_unlock_flag == &"":
		return
	var gs: Node = _get_autoload(&"GameState")
	if gs == null:
		return
	var unlocked_by_freeroam: bool = bool(gs.get(&"is_freeroam"))
	var unlocked_by_flag: bool = false
	if gs.has_method(&"get_mission_flag"):
		unlocked_by_flag = bool(gs.call(&"get_mission_flag", String(required_unlock_flag), false))
	var should_be_locked: bool = not (unlocked_by_freeroam or unlocked_by_flag)
	if is_locked != should_be_locked:
		var prev_applying: bool = _applying_defaults
		_applying_defaults = true
		is_locked = should_be_locked
		_applying_defaults = prev_applying
		if not is_locked and (not is_tunnel_hatch or _is_anvil_blast_door()):
			is_open = true
		_update_visual_and_collision_state()


func _is_anvil_blast_door() -> bool:
	return door_id == &"HATCH_ANVIL"


func _get_canonical_hatch_spec(id: StringName) -> Dictionary:
	if CANONICAL_HATCH_SPECS.has(id):
		return CANONICAL_HATCH_SPECS[id] as Dictionary
	var upper: StringName = StringName(String(id).to_upper())
	if CANONICAL_HATCH_SPECS.has(upper):
		return CANONICAL_HATCH_SPECS[upper] as Dictionary
	return {}


func _setup_instance_status_material() -> void:
	_status_mat = StandardMaterial3D.new()
	_status_mat.albedo_color = COLOR_LOCKED_CRIMSON
	_status_mat.metallic = 0.12
	_status_mat.roughness = 0.22
	_status_mat.emission_enabled = true
	_status_mat.emission = COLOR_LOCKED_CRIMSON
	_status_mat.emission_energy_multiplier = 4.0
	_status_mat.vertex_color_use_as_albedo = false

	if _status_strip_mesh != null:
		_status_strip_mesh.material_override = _status_mat
	if _hatch_status_ring_mesh != null:
		_hatch_status_ring_mesh.material_override = _status_mat


func _build_procedural_meshes() -> void:
	if not ResourceLoader.exists(ARCH_PRIMITIVES_PATH):
		return
	var arch_res: Resource = ResourceLoader.load(ARCH_PRIMITIVES_PATH)
	if not (arch_res is Script):
		return
	var arch_scr: Script = arch_res as Script

	var dark_steel: StandardMaterial3D = _load_library_material(&"get_dark_metal", [], Color(0.11, 0.12, 0.145, 1.0), 0.86, 0.36)
	var gold_trim: StandardMaterial3D = _load_library_material(&"get_bronze_gold_metal", [], Color(0.808, 0.722, 0.533, 1.0), 0.90, 0.24)
	var glass_mat: StandardMaterial3D = _load_library_material(&"get_glass_atrium", [false], Color(0.08, 0.13, 0.19, 0.62), 0.15, 0.06)

	var bulkhead_mat := StandardMaterial3D.new()
	bulkhead_mat.albedo_color = Color(0.165, 0.185, 0.22, 1.0)
	bulkhead_mat.metallic = 0.84
	bulkhead_mat.roughness = 0.28
	bulkhead_mat.vertex_color_use_as_albedo = false

	var vc_bot: Color = arch_scr.call(&"encode_vcolor", 0.70, 0.25, 0.0, 0.0) as Color
	var vc_top: Color = arch_scr.call(&"encode_vcolor", 1.0, 0.08, 0.0, 0.0) as Color

	# 1. Armored Door Frame + BoilerKey Duo Wall Reader Pad
	if _frame_mesh != null:
		var fmesh := ArrayMesh.new()
		var st_frame: SurfaceTool = arch_scr.call(&"begin_surface") as SurfaceTool
		# Left/right pilasters + heavy header lintel (centered at FrameMesh y=1.5)
		arch_scr.call(&"add_box", st_frame, Vector3(-1.26, 0.0, 0.0), Vector3(0.28, 3.0, 0.34), vc_bot, vc_top)
		arch_scr.call(&"add_box", st_frame, Vector3(1.26, 0.0, 0.0), Vector3(0.28, 3.0, 0.34), vc_bot, vc_top)
		arch_scr.call(&"add_box", st_frame, Vector3(0.0, 1.42, 0.0), Vector3(2.80, 0.34, 0.38), vc_bot, vc_top)
		# BoilerKey wall reader pad on right pilaster
		arch_scr.call(&"add_box", st_frame, Vector3(1.30, -0.18, 0.20), Vector3(0.22, 0.36, 0.08), vc_bot, vc_top)
		fmesh = arch_scr.call(&"commit_surface", st_frame, dark_steel, fmesh, false, 35.0) as ArrayMesh

		var st_gold: SurfaceTool = arch_scr.call(&"begin_surface") as SurfaceTool
		arch_scr.call(&"add_box", st_gold, Vector3(1.30, -0.18, 0.245), Vector3(0.18, 0.28, 0.02), vc_bot, vc_top)
		arch_scr.call(&"add_box", st_gold, Vector3(0.0, 1.24, 0.195), Vector3(2.36, 0.05, 0.02), vc_bot, vc_top)
		fmesh = arch_scr.call(&"commit_surface", st_gold, gold_trim, fmesh, false, 35.0) as ArrayMesh
		if fmesh.get_surface_count() > 0:
			_frame_mesh.material_override = null
			_frame_mesh.mesh = fmesh

	# 2. Reinforced Bulkhead Sliding Leaf + Viewport Slit
	if _door_leaf_mesh != null:
		var lmesh := ArrayMesh.new()
		var st_leaf: SurfaceTool = arch_scr.call(&"begin_surface") as SurfaceTool
		arch_scr.call(&"add_box", st_leaf, Vector3(0.0, 0.0, 0.0), Vector3(2.20, 2.76, 0.16), vc_bot, vc_top)
		# Horizontal armored reinforcement ribs
		for ry: float in [-0.92, -0.22, 0.96]:
			arch_scr.call(&"add_box", st_leaf, Vector3(0.0, ry, 0.0), Vector3(2.12, 0.14, 0.22), vc_bot, vc_top)
		lmesh = arch_scr.call(&"commit_surface", st_leaf, bulkhead_mat, lmesh, false, 35.0) as ArrayMesh

		var st_glass: SurfaceTool = arch_scr.call(&"begin_surface") as SurfaceTool
		arch_scr.call(&"add_box", st_glass, Vector3(0.0, 0.42, 0.0), Vector3(1.48, 0.48, 0.19), vc_bot, vc_top)
		lmesh = arch_scr.call(&"commit_surface", st_glass, glass_mat, lmesh, false, 35.0) as ArrayMesh

		var st_handle: SurfaceTool = arch_scr.call(&"begin_surface") as SurfaceTool
		arch_scr.call(&"add_box", st_handle, Vector3(0.84, -0.14, 0.12), Vector3(0.08, 0.44, 0.05), vc_bot, vc_top)
		arch_scr.call(&"add_box", st_handle, Vector3(0.84, -0.14, -0.12), Vector3(0.08, 0.44, 0.05), vc_bot, vc_top)
		lmesh = arch_scr.call(&"commit_surface", st_handle, gold_trim, lmesh, false, 35.0) as ArrayMesh
		if lmesh.get_surface_count() > 0:
			_door_leaf_mesh.material_override = null
			_door_leaf_mesh.mesh = lmesh

	# 3. Steam Tunnel Hatch Collar + Eye-Level BoilerKey Access Pedestal
	if _hatch_collar_mesh != null:
		var hmesh := ArrayMesh.new()
		var st_collar: SurfaceTool = arch_scr.call(&"begin_surface") as SurfaceTool
		# Raised cast-iron perimeter curb (clears PropBuilder's +0.075m grate cleanly)
		arch_scr.call(&"add_box", st_collar, Vector3(0.0, 0.0, 1.24), Vector3(2.64, 0.14, 0.16), vc_bot, vc_top)
		arch_scr.call(&"add_box", st_collar, Vector3(0.0, 0.0, -1.24), Vector3(2.64, 0.14, 0.16), vc_bot, vc_top)
		arch_scr.call(&"add_box", st_collar, Vector3(1.24, 0.0, 0.0), Vector3(0.16, 0.14, 2.32), vc_bot, vc_top)
		arch_scr.call(&"add_box", st_collar, Vector3(-1.24, 0.0, 0.0), Vector3(0.16, 0.14, 2.32), vc_bot, vc_top)
		# BoilerKey Hatch Access Pedestal (at X=+1.38m, height 1.20m)
		arch_scr.call(&"add_box", st_collar, Vector3(1.38, 0.54, 0.0), Vector3(0.28, 1.16, 0.24), vc_bot, vc_top)
		hmesh = arch_scr.call(&"commit_surface", st_collar, dark_steel, hmesh, false, 35.0) as ArrayMesh

		var st_hgold: SurfaceTool = arch_scr.call(&"begin_surface") as SurfaceTool
		arch_scr.call(&"add_box", st_hgold, Vector3(1.38, 1.13, 0.0), Vector3(0.32, 0.05, 0.28), vc_bot, vc_top)
		hmesh = arch_scr.call(&"commit_surface", st_hgold, gold_trim, hmesh, false, 35.0) as ArrayMesh
		if hmesh.get_surface_count() > 0:
			_hatch_collar_mesh.material_override = null
			_hatch_collar_mesh.mesh = hmesh

	# 4. Steam Tunnel Hatch Hinged Steel Cover + Bronze Lock Wheel
	if _hatch_lid_mesh != null:
		var lid_mesh := ArrayMesh.new()
		var st_lid: SurfaceTool = arch_scr.call(&"begin_surface") as SurfaceTool
		arch_scr.call(&"add_box", st_lid, Vector3(0.0, 0.0, 0.0), Vector3(2.26, 0.08, 2.26), vc_bot, vc_top)
		for gx: float in [-0.72, 0.0, 0.72]:
			arch_scr.call(&"add_box", st_lid, Vector3(gx, 0.05, 0.0), Vector3(0.08, 0.03, 2.16), vc_bot, vc_top)
		lid_mesh = arch_scr.call(&"commit_surface", st_lid, bulkhead_mat, lid_mesh, false, 35.0) as ArrayMesh

		var st_wheel: SurfaceTool = arch_scr.call(&"begin_surface") as SurfaceTool
		arch_scr.call(&"add_cylinder", st_wheel, Vector3(0.0, 0.04, 0.0), 0.26, 0.26, 0.06, 16, true, true, vc_bot, vc_top)
		lid_mesh = arch_scr.call(&"commit_surface", st_wheel, gold_trim, lid_mesh, true, 35.0) as ArrayMesh
		if lid_mesh.get_surface_count() > 0:
			_hatch_lid_mesh.material_override = null
			_hatch_lid_mesh.mesh = lid_mesh


func _load_library_material(
	method_name: StringName,
	args: Array,
	fallback_albedo: Color,
	fallback_metallic: float,
	fallback_roughness: float
) -> StandardMaterial3D:
	if ResourceLoader.exists(MATERIAL_LIBRARY_PATH):
		var lib_res: Resource = ResourceLoader.load(MATERIAL_LIBRARY_PATH)
		if lib_res is Script:
			var mat_var: Variant = (lib_res as Script).callv(method_name, args)
			if mat_var is StandardMaterial3D:
				return mat_var as StandardMaterial3D
	var fallback := StandardMaterial3D.new()
	fallback.albedo_color = fallback_albedo
	fallback.metallic = fallback_metallic
	fallback.roughness = fallback_roughness
	fallback.vertex_color_use_as_albedo = false
	return fallback


func _is_glb_import_ready(glb_path: String) -> bool:
	if glb_path.is_empty():
		return false
	if not OS.has_feature("standalone") and not FileAccess.file_exists(glb_path + ".import"):
		return false
	return ResourceLoader.exists(glb_path)


func _subtree_has_mesh(root_node: Node) -> bool:
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.mesh.get_surface_count() > 0:
				return true
		for ch: Node in cur.get_children():
			stack.append(ch)
	return false


func _instantiate_hatch_glb() -> Node3D:
	var registry: Node = _get_autoload(&"AssetRegistry")
	var reg_has_glb: bool = (
		registry != null
		and registry.has_method(&"has_glb_override")
		and bool(registry.call(&"has_glb_override", OPTIONAL_HATCH_GLB_ID))
	)
	if reg_has_glb and registry.has_method(&"instantiate_visual"):
		var glb_var: Variant = registry.call(&"instantiate_visual", OPTIONAL_HATCH_GLB_ID, Callable())
		if is_instance_valid(glb_var) and glb_var is Node3D:
			var glb_3d: Node3D = glb_var as Node3D
			if _subtree_has_mesh(glb_3d):
				return glb_3d
			glb_3d.free()
		elif is_instance_valid(glb_var) and glb_var is Node:
			(glb_var as Node).free()

	var glb_path: String = OPTIONAL_HATCH_GLB_PATH
	if registry != null and registry.has_method(&"resolve_glb_path"):
		var resolved: String = str(registry.call(&"resolve_glb_path", OPTIONAL_HATCH_GLB_ID))
		if not resolved.is_empty():
			glb_path = resolved
	if not _is_glb_import_ready(glb_path):
		return null
	var res: Resource = ResourceLoader.load(glb_path)
	if res is PackedScene:
		var raw: Node = (res as PackedScene).instantiate()
		if raw is Node3D:
			var raw_3d: Node3D = raw as Node3D
			if _subtree_has_mesh(raw_3d):
				return raw_3d
			raw_3d.free()
		elif raw != null:
			raw.free()
	return null


func _bind_hatch_glb_status_trim(root_node: Node) -> void:
	_glb_hatch_led_mesh = null
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D and String(cur.name) == "SecurityPerimeterLEDTrim":
			var mi: MeshInstance3D = cur as MeshInstance3D
			_glb_hatch_led_mesh = mi
			if _status_mat != null:
				mi.material_override = _status_mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			return
		for child: Node in cur.get_children():
			stack.append(child)


func _sanitize_hatch_descendant_names(root_node: Node) -> void:
	var stack: Array[Node] = [root_node]
	var counter: int = 0
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if String(cur.name).to_lower().contains("hatch"):
			cur.name = "GratePart_%d" % counter
			counter += 1
		for child: Node in cur.get_children():
			stack.append(child)


func _try_mount_imported_hatch_glb() -> void:
	if _hatch_visual_root == null or _hatch_visual_root.get_node_or_null("HeroGrateVisual") != null:
		return
	var glb_node: Node3D = _instantiate_hatch_glb()
	if glb_node == null:
		return
	glb_node.name = "HeroGrateVisual"
	glb_node.position = Vector3(0.0, 0.032, 0.0)
	glb_node.rotation_degrees = Vector3.ZERO
	glb_node.scale = Vector3.ONE
	_bind_hatch_glb_status_trim(glb_node)
	_sanitize_hatch_descendant_names(glb_node)
	var grate_stack: Array[Node] = [glb_node]
	while not grate_stack.is_empty():
		var gcur: Node = grate_stack.pop_back()
		if gcur is MeshInstance3D:
			var gmi: MeshInstance3D = gcur as MeshInstance3D
			gmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gmi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			gmi.visibility_range_end = 115.0
			gmi.visibility_range_end_margin = 12.0
			gmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		for gch: Node in gcur.get_children():
			grate_stack.append(gch)
	_hatch_visual_root.add_child(glb_node)
	_glb_hatch_visual = glb_node
	if _hatch_collar_mesh != null:
		_hatch_collar_mesh.visible = false
	if _hatch_lid_mesh != null:
		_hatch_lid_mesh.visible = false
	if _hatch_status_ring_mesh != null:
		_hatch_status_ring_mesh.visible = false
	if _status_light != null and is_tunnel_hatch and not _is_anvil_blast_door():
		_status_light.position = Vector3(0.0, 0.45, -1.05)


func _apply_mode_layout() -> void:
	var show_door: bool = (not is_tunnel_hatch) or _is_anvil_blast_door()
	var show_hatch: bool = is_tunnel_hatch

	if _door_visual_root != null:
		_door_visual_root.visible = show_door
	if _hatch_visual_root != null:
		_hatch_visual_root.visible = show_hatch
	if _status_light != null:
		if is_tunnel_hatch and not _is_anvil_blast_door():
			if _glb_hatch_visual != null and is_instance_valid(_glb_hatch_visual):
				_status_light.position = Vector3(0.0, 0.45, -1.05)
			else:
				_status_light.position = Vector3(1.38, 1.32, 0.22)
		else:
			_status_light.position = Vector3(0.0, 2.6, 0.35)
	if _interact_shape != null and _interact_shape.shape is BoxShape3D:
		var bshape: BoxShape3D = (_interact_shape.shape as BoxShape3D).duplicate() as BoxShape3D
		if is_tunnel_hatch and not _is_anvil_blast_door():
			bshape.size = Vector3(3.0, 2.4, 3.0)
			_interact_shape.position = Vector3(0.0, 1.2, 0.0)
		else:
			bshape.size = Vector3(2.8, 2.8, 2.4)
			_interact_shape.position = Vector3(0.0, 1.4, 0.0)
		_interact_shape.shape = bshape


func _update_visual_and_collision_state() -> void:
	if _door_blocker_shape != null:
		var should_block: bool = false
		if not is_tunnel_hatch:
			should_block = is_locked or not is_open
		elif _is_anvil_blast_door():
			should_block = is_locked
		_door_blocker_shape.disabled = not should_block
	_update_status_led()


func _update_status_led() -> void:
	var col: Color = COLOR_UNLOCKED_CYAN
	var energy: float = 1.6
	var emissive: float = 3.8

	if _reject_flash_timer > 0.0:
		col = COLOR_LOCKED_CRIMSON
		energy = 2.8
		emissive = 6.2
	elif is_locked:
		if is_tunnel_hatch and required_unlock_flag != &"":
			col = COLOR_CAMPAIGN_GOLD
		else:
			col = COLOR_LOCKED_CRIMSON
		energy = 1.6
		emissive = 4.2
	else:
		col = COLOR_UNLOCKED_CYAN
		energy = 1.5
		emissive = 3.6

	if _status_mat != null:
		_status_mat.albedo_color = col
		_status_mat.emission = col
		_status_mat.emission_energy_multiplier = emissive
	if _status_light != null:
		_status_light.light_color = col
		_status_light.light_energy = energy


# ==============================================================================
# Proximity, Audio & Prompt Helpers
# ==============================================================================

func _on_interact_body_entered(body: Node3D) -> void:
	if _is_player_body(body):
		_player_in_range = true
		_push_owned_prompt()


func _on_interact_body_exited(body: Node3D) -> void:
	if _is_player_body(body):
		_player_in_range = false
		_clear_owned_prompt()


func _is_player_body(body: Variant) -> bool:
	if typeof(body) != TYPE_OBJECT or not is_instance_valid(body) or not (body is Node):
		return false
	var node: Node = body as Node
	if node.is_in_group(&"player"):
		return true
	return node is CharacterBody3D and PhysicsLayersScript.is_in_layer(node as CollisionObject3D, PhysicsLayersScript.PLAYER_BODY)


func _resolve_display_label() -> String:
	if not door_label.strip_edges().is_empty():
		return door_label.strip_edges()
	var spec: Dictionary = _get_canonical_hatch_spec(door_id)
	if spec.has("label"):
		return str(spec["label"])
	var raw: String = String(door_id)
	if raw.is_empty():
		return "BoilerKey Door"
	return raw.replace("_", " ")


func _play_sfx_3d(patch_id: StringName, volume_db: float = 0.0) -> void:
	var synth: Node = _get_autoload(&"AudioSynthesizer")
	if synth == null:
		return
	var pos: Vector3 = global_position if is_inside_tree() else Vector3.ZERO
	if synth.has_method(&"play_sfx_3d"):
		synth.call(&"play_sfx_3d", patch_id, pos, volume_db, 1.0)
	elif synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id, volume_db, 1.0)


func _refresh_prompt_meta() -> void:
	set_meta(&"interaction_label", get_prompt_text())


func _push_owned_prompt() -> void:
	var text: String = get_prompt_text()
	_refresh_prompt_meta()
	if _prompt_owned and text == _last_prompt_emitted:
		return
	_last_prompt_emitted = text
	var bus: Node = _get_autoload(&"EventBus")
	if bus != null and bus.has_signal(&"interaction_prompt_changed"):
		var hint: String = get_key_hint()
		if is_effectively_locked():
			hint = "[E]/[Q]" if _is_m01_bhee_faraday_bypass_active() else "[LOCKED]"
		bus.emit_signal(&"interaction_prompt_changed", true, hint, text)
		_prompt_owned = true


func _clear_owned_prompt() -> void:
	if not _prompt_owned:
		return
	_prompt_owned = false
	_last_prompt_emitted = ""
	var bus: Node = _get_autoload(&"EventBus")
	if bus != null and bus.has_signal(&"interaction_prompt_changed"):
		bus.emit_signal(&"interaction_prompt_changed", false, "", "")


func _get_autoload(node_name: StringName) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + String(node_name))
