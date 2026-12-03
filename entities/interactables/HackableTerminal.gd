class_name HackableTerminal
extends Node3D
## Multi-purpose Hackable Campus Terminal (M4B-2) for Protocol: Boilermaker.
## Supports 6 canonical terminal_types with distinct multi-surface ArchPrimitives
## silhouettes, dual interact/quickhack protocol bridges, damageable M05 Cryo-Transformers
## & M03 WALC Acoustic Relays, repeatable M04 Engineering Fountain LN2 Geyser Valves,
## interactive M06 Anvil-X Dual Ending Console ([LMB]/[RMB]), and Junction 4B Safehouse.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")
const MaterialLibraryScript = preload("res://materials/MaterialLibrary.gd")
const ArchPrimitivesScript = preload("res://procgen/ArchPrimitives.gd")

const VALID_TERMINAL_TYPES: Array[StringName] = [
	&"relay",
	&"transformer",
	&"ln2_valve",
	&"acoustic_box",
	&"anvil_nexus",
	&"safehouse",
]

const VALID_ENDINGS: Array[StringName] = [
	SchemasScript.ENDING_A_HARD_RESET,
	SchemasScript.ENDING_B_ROOT_ACCESS,
]

const ANVIL_DISARM_DISTANCE_M: float = 6.5
const TRANSFORMER_SHUNT_REPAIR_HP: float = 125.0
const TRANSFORMER_HACK_REPAIR_HP: float = 75.0
const PLUME_VFX_DURATION_SEC: float = 2.4

static var _mesh_cache: Dictionary = {}

# ==============================================================================
# Signals
# ==============================================================================
signal terminal_hacked(terminal_id: StringName, terminal_type: StringName, hack_id: StringName)
signal terminal_interacted(terminal_id: StringName, terminal_type: StringName, actor: Node)
signal ln2_vented(terminal_id: StringName, world_pos: Vector3, frozen_count: int)
signal ln2_vent_triggered(terminal_id: StringName, world_pos: Vector3, frozen_count: int)
signal transformer_damaged(terminal_id: StringName, current_hp: float, max_hp: float)
signal transformer_destroyed(terminal_id: StringName)
signal transformer_repaired(terminal_id: StringName, current_hp: float, max_hp: float)
signal acoustic_box_neutralized(terminal_id: StringName, stealth: bool)
signal ending_selected(ending_id: StringName)

# ==============================================================================
# Exported & Public State
# ==============================================================================
@export var terminal_id: StringName = &"term_default"

var _terminal_type: StringName = &"relay"
@export var terminal_type: StringName = &"relay":
	get:
		return _terminal_type
	set(value):
		if not is_valid_terminal_type(value):
			return
		var changed: bool = _terminal_type != value
		if changed and ending_choice_armed and value != &"anvil_nexus":
			_disarm_anvil_choice(false)
		_terminal_type = value
		if is_node_ready() and changed:
			_apply_type_config(true)

@export var display_name: String = ""
@export var custom_prompt: String = ""
@export var is_hacked: bool = false
@export var max_hp: float = 500.0
@export var current_hp: float = 500.0
@export var is_damageable: bool = false
@export var ln2_cooldown_sec: float = 8.0
@export var ln2_freeze_radius_m: float = 24.0
@export var ln2_freeze_duration_sec: float = 6.0
@export var ln2_cryo_stacks: float = 3.0
@export var grit_reward_on_hack: int = 0

var hp: float:
	get:
		return current_hp
	set(value):
		if not is_finite(value):
			return
		current_hp = clampf(value, 0.0, maxf(0.0, max_hp))

var is_destroyed: bool = false
var is_dead: bool:
	get:
		return is_destroyed

var cooldown_remaining: float = 0.0
var is_shunt_attached: bool = false
var is_shunted: bool:
	get:
		return is_shunt_attached
	set(value):
		is_shunt_attached = value

var is_disabled: bool = false
var was_stealth_hacked: bool = false
var stealth_neutralized: bool:
	get:
		return was_stealth_hacked
	set(value):
		was_stealth_hacked = value

var ending_choice_armed: bool = false
var chosen_ending: StringName = &""
var chosen_ending_id: StringName:
	get:
		return chosen_ending
	set(value):
		chosen_ending = value

# ==============================================================================
# Internal Node References & Runtime State
# ==============================================================================
@onready var _visual_root: Node3D = get_node_or_null("VisualRoot") as Node3D
@onready var _body_mesh: MeshInstance3D = get_node_or_null("VisualRoot/BodyMesh") as MeshInstance3D
@onready var _holo_mesh: MeshInstance3D = get_node_or_null("VisualRoot/HoloDisplayMesh") as MeshInstance3D
@onready var _plume_vfx: MeshInstance3D = get_node_or_null("VisualRoot/PlumeVFX") as MeshInstance3D
@onready var _status_light: OmniLight3D = get_node_or_null("VisualRoot/StatusLight") as OmniLight3D
@onready var _body_collider: StaticBody3D = get_node_or_null("BodyCollider") as StaticBody3D
@onready var _body_shape: CollisionShape3D = get_node_or_null("BodyCollider/BodyShape") as CollisionShape3D
@onready var _interact_area: Area3D = get_node_or_null("InteractArea") as Area3D
@onready var _interact_shape: CollisionShape3D = get_node_or_null("InteractArea/InteractShape") as CollisionShape3D
@onready var _socket_interact: Marker3D = get_node_or_null("Socket_Interact") as Marker3D

var _reward_granted: bool = false
var _armed_actor: Node3D = null
var _has_armed_actor: bool = false
var _suspended_weapon_rig: Node = null
var _plume_timer: float = 0.0
var _holo_anim_time: float = 0.0
var _emp_flicker_timer: float = 0.0
var _player_inside_area: bool = false
var _glb_override_root: Node3D = null
var _glb_holo_slots: Array[Dictionary] = []
var _holo_base_pos: Vector3 = Vector3(0.0, 1.48, 0.24)
var _type_configured_before_ready: bool = false
var _terminal_state_epoch: int = 0


# ==============================================================================
# Static Utilities & Cache
# ==============================================================================

static func is_valid_terminal_type(p_type: StringName) -> bool:
	return VALID_TERMINAL_TYPES.has(p_type)


static func clear_cache() -> void:
	_mesh_cache.clear()


static func _vc(ao: float, weather: float, corruption: float, sub_id: float) -> Color:
	return ArchPrimitivesScript.encode_vcolor(ao, weather, corruption, sub_id)


# ==============================================================================
# Lifecycle
# ==============================================================================

func _ready() -> void:
	if not is_in_group(&"interactable"):
		add_to_group(&"interactable")
	if not is_in_group(&"hackable"):
		add_to_group(&"hackable")
	if not is_in_group(&"terminals"):
		add_to_group(&"terminals")

	if _body_collider != null:
		PhysicsLayersScript.configure_static(_body_collider)
		if not _body_collider.is_in_group(&"interactable"):
			_body_collider.add_to_group(&"interactable")

	if _interact_area != null:
		PhysicsLayersScript.configure_interactable(_interact_area)
		_interact_area.monitoring = true
		_interact_area.monitorable = true
		if not _interact_area.is_in_group(&"interactable"):
			_interact_area.add_to_group(&"interactable")
		if not _interact_area.body_entered.is_connected(_on_interact_area_body_entered):
			_interact_area.body_entered.connect(_on_interact_area_body_entered)
		if not _interact_area.body_exited.is_connected(_on_interact_area_body_exited):
			_interact_area.body_exited.connect(_on_interact_area_body_exited)

	if _holo_mesh != null:
		_holo_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_holo_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED

	if _plume_vfx != null:
		_plume_vfx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_plume_vfx.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_plume_vfx.visible = false

	if _status_light != null:
		_status_light.shadow_enabled = false
		_status_light.distance_fade_enabled = true

	_apply_type_config(not _type_configured_before_ready)
	_type_configured_before_ready = false


func _exit_tree() -> void:
	_disarm_anvil_choice(false)


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	if cooldown_remaining > 0.0:
		var was_cooling: bool = true
		cooldown_remaining = maxf(0.0, cooldown_remaining - delta)
		if was_cooling and cooldown_remaining <= 0.0:
			_refresh_visual_state()
			_sync_interaction_label(true)

	if _plume_timer > 0.0:
		_plume_timer = maxf(0.0, _plume_timer - delta)
		_update_plume_vfx()

	if _emp_flicker_timer > 0.0:
		_emp_flicker_timer = maxf(0.0, _emp_flicker_timer - delta)
		if _emp_flicker_timer <= 0.0:
			_refresh_visual_state()

	_holo_anim_time += delta
	_animate_holo_display(delta)

	if _terminal_type == &"anvil_nexus" and ending_choice_armed:
		if _has_armed_actor or _armed_actor != null:
			if not is_instance_valid(_armed_actor):
				_disarm_anvil_choice(true)
			elif _armed_actor.is_inside_tree() and is_inside_tree():
				if _armed_actor.global_position.distance_to(global_position) > ANVIL_DISARM_DISTANCE_M:
					_disarm_anvil_choice(true)


func _input(event: InputEvent) -> void:
	if _terminal_type != &"anvil_nexus" or not ending_choice_armed or chosen_ending != &"":
		return
	if event == null:
		return
	if event.is_action_pressed(&"fire_primary"):
		if choose_ending(SchemasScript.ENDING_A_HARD_RESET):
			var vp: Viewport = get_viewport()
			if vp != null:
				vp.set_input_as_handled()
	elif event.is_action_pressed(&"fire_secondary"):
		if choose_ending(SchemasScript.ENDING_B_ROOT_ACCESS):
			var vp: Viewport = get_viewport()
			if vp != null:
				vp.set_input_as_handled()


# ==============================================================================
# Configuration & Reset API
# ==============================================================================

func configure(p_terminal_id: StringName, p_terminal_type: StringName, p_prompt: String = "") -> bool:
	if not is_valid_terminal_type(p_terminal_type):
		return false
	if ending_choice_armed and p_terminal_type != &"anvil_nexus":
		_disarm_anvil_choice(false)
	if p_terminal_id != &"":
		terminal_id = p_terminal_id
	_terminal_type = p_terminal_type
	if p_prompt == String(p_terminal_id) and not p_prompt.is_empty():
		custom_prompt = ""
		display_name = p_prompt
	else:
		custom_prompt = p_prompt
		if not p_prompt.is_empty():
			display_name = p_prompt
	if is_node_ready():
		_apply_type_config(true)
	else:
		_apply_type_stat_defaults()
		_type_configured_before_ready = true
		_sync_interaction_label(false)
	return true


func set_terminal_type(p_type: StringName) -> bool:
	if not is_valid_terminal_type(p_type):
		return false
	if ending_choice_armed and p_type != &"anvil_nexus":
		_disarm_anvil_choice(false)
	_terminal_type = p_type
	if is_node_ready():
		_apply_type_config(true)
	else:
		_apply_type_stat_defaults()
		_type_configured_before_ready = true
		_sync_interaction_label(false)
	return true


func reset_terminal() -> void:
	_terminal_state_epoch += 1
	_disarm_anvil_choice(false)
	is_hacked = false
	is_destroyed = false
	is_shunt_attached = false
	is_disabled = false
	was_stealth_hacked = false
	chosen_ending = &""
	cooldown_remaining = 0.0
	_reward_granted = false
	_plume_timer = 0.0
	_emp_flicker_timer = 0.0
	_apply_type_stat_defaults()
	if _plume_vfx != null:
		_plume_vfx.visible = false
	if is_node_ready():
		_refresh_visual_state()
		_sync_interaction_label(false)


# ==============================================================================
# Unified Interaction Protocol (SCOPE.md + PlayerController Bridge)
# ==============================================================================

func _is_active_m02_sable_repeater() -> bool:
	if _terminal_type != &"relay" or terminal_id != &"Terminal_PMU_SableRepeater":
		return false
	var mm: Node = _mission_manager()
	if mm == null or not is_instance_valid(mm):
		return false
	if not mm.has_method(&"get_current_mission_id") or not mm.has_method(&"get_current_objective_index"):
		return false
	return (
		StringName(str(mm.call(&"get_current_mission_id"))) == SchemasScript.MISSION_M02
		and int(mm.call(&"get_current_objective_index")) == 0
	)


func can_interact(_actor: Variant = null) -> bool:
	if is_destroyed:
		return false
	match _terminal_type:
		&"relay":
			if _is_active_m02_sable_repeater():
				return true
			return not is_hacked
		&"transformer":
			if not is_shunt_attached:
				return true
			return current_hp < max_hp
		&"ln2_valve":
			return cooldown_remaining <= 0.0
		&"acoustic_box":
			return not is_disabled and not is_hacked
		&"anvil_nexus":
			if chosen_ending != &"":
				return false
			var gs: Node = _game_state()
			if gs != null and StringName(gs.get(&"ending_choice")) != &"":
				return false
			return true
		&"safehouse":
			return true
		_:
			return not is_hacked


func get_key_hint() -> String:
	if _terminal_type == &"anvil_nexus" and ending_choice_armed and chosen_ending == &"":
		return "[LMB]/[RMB]"
	return "[E]"


func get_prompt_text() -> String:
	var has_custom: bool = not custom_prompt.is_empty()

	match _terminal_type:
		&"relay":
			if _is_active_m02_sable_repeater():
				return "Splice 99.9 FM Sable LoRa Repeater"
			if is_hacked:
				return "Relay Breached"
			return custom_prompt if has_custom else "Hack Campus Relay Terminal"
		&"transformer":
			if is_destroyed:
				return "Cryo-Transformer Destroyed"
			if not is_shunt_attached:
				return custom_prompt if has_custom else "Attach Surge-Shunt (13.8 kV Transformer)"
			if current_hp < max_hp:
				return "Field-Repair Cryo-Transformer (%d%%)" % int(roundf(get_hp_ratio() * 100.0))
			return "Cryo-Transformer Shunted (100%)"
		&"ln2_valve":
			if cooldown_remaining > 0.0:
				if has_custom:
					return "%s (Recharging %.1fs)" % [custom_prompt, cooldown_remaining]
				return "LN2 Geyser Valve Recharging (%.1fs)" % cooldown_remaining
			return custom_prompt if has_custom else "Vent -196C LN2 Geyser & Refill Cryo-Cells"
		&"acoustic_box":
			if is_destroyed:
				return "Acoustic Relay Destroyed"
			if is_disabled or is_hacked:
				return "Acoustic Relay Neutralized"
			return custom_prompt if has_custom else "Override WALC Acoustic Relay"
		&"anvil_nexus":
			if chosen_ending == SchemasScript.ENDING_A_HARD_RESET:
				return "Anvil-X Core: Hard Reset Initiated"
			if chosen_ending == SchemasScript.ENDING_B_ROOT_ACCESS:
				return "Anvil-X Core: Root Access Granted"
			if ending_choice_armed:
				return "[LMB] Insert Thermite Shunt (Hard Reset) | [RMB] Slot Root Dongle (New Sovereign)"
			return custom_prompt if has_custom else "Access Anvil-X Singularity Core Console"
		&"safehouse":
			return custom_prompt if has_custom else "Junction 4B Safehouse: Recharge Vitals, RAM & Arsenal"
		_:
			return custom_prompt if has_custom else "Hack Terminal"


func get_interaction_prompt() -> String:
	var prompt: String = get_prompt_text()
	set_meta(&"interaction_label", prompt)
	return prompt


func interact(actor: Variant = null) -> bool:
	var actor_node: Node = _extract_actor_node(actor)

	match _terminal_type:
		&"ln2_valve":
			return trigger_ln2_vent(actor)
		&"relay":
			if not can_interact(actor):
				_play_sfx(&"hack_error")
				return false
			is_hacked = true
			_grant_hack_reward_once()
			_refresh_visual_state()
			_sync_interaction_label(true)
			_play_sfx(&"hack_execute")
			terminal_hacked.emit(terminal_id, _terminal_type, &"interact")
			terminal_interacted.emit(terminal_id, _terminal_type, actor_node)
			_notify_mission_manager(&"terminal_hacked", {
				"terminal_id": terminal_id,
				"terminal_type": _terminal_type,
				"hack_id": &"interact",
			})
			return true
		&"transformer":
			if is_destroyed:
				_play_sfx(&"hack_error")
				return false
			if not is_shunt_attached:
				is_shunt_attached = true
				is_hacked = true
				_grant_hack_reward_once()
				_refresh_visual_state()
				_sync_interaction_label(true)
				_play_sfx(&"hack_execute")
				terminal_hacked.emit(terminal_id, _terminal_type, &"attach_shunt")
				terminal_interacted.emit(terminal_id, _terminal_type, actor_node)
				_notify_mission_manager(&"transformer_shunted", {
					"terminal_id": terminal_id,
					"terminal_type": _terminal_type,
				})
				return true
			if current_hp < max_hp:
				var repaired: bool = repair(TRANSFORMER_SHUNT_REPAIR_HP)
				if repaired:
					terminal_interacted.emit(terminal_id, _terminal_type, actor_node)
				return repaired
			_play_sfx(&"hack_error")
			return false
		&"acoustic_box":
			if not can_interact(actor):
				_play_sfx(&"hack_error")
				return false
			is_hacked = true
			is_disabled = true
			was_stealth_hacked = true
			_grant_hack_reward_once()
			_refresh_visual_state()
			_sync_interaction_label(true)
			_play_sfx(&"hack_execute")
			acoustic_box_neutralized.emit(terminal_id, true)
			terminal_hacked.emit(terminal_id, _terminal_type, &"interact")
			terminal_interacted.emit(terminal_id, _terminal_type, actor_node)
			_notify_mission_manager(&"acoustic_box_neutralized", {
				"terminal_id": terminal_id,
				"terminal_type": _terminal_type,
				"stealth": true,
			})
			return true
		&"anvil_nexus":
			if not can_interact(actor):
				_play_sfx(&"hack_error")
				return false
			_arm_anvil_choice(actor_node)
			_refresh_visual_state()
			_sync_interaction_label(true)
			_play_sfx(&"sfx_ui_click")
			terminal_interacted.emit(terminal_id, _terminal_type, actor_node)
			return true
		&"safehouse":
			var ok: bool = _execute_safehouse_recharge(actor_node)
			if ok:
				terminal_interacted.emit(terminal_id, _terminal_type, actor_node)
			return ok
		_:
			return false


# ==============================================================================
# Quickhack Protocol (Dual Bridge + Anti-Double-Emit)
# ==============================================================================

func apply_quickhack(hack_id: StringName, source: Node = null, params: Dictionary = {}) -> bool:
	if not SchemasScript.ALL_QUICKHACK_IDS.has(hack_id):
		_play_sfx(&"hack_error")
		return false

	# CyberDeckAbility passes a non-empty params Dictionary and emits EventBus.hack_executed itself.
	var should_emit_bus: bool = params.is_empty()

	match _terminal_type:
		&"relay":
			if is_hacked and not _is_active_m02_sable_repeater():
				_play_sfx(&"hack_error")
				return false
			is_hacked = true
			_grant_hack_reward_once()
			_refresh_visual_state()
			_sync_interaction_label(true)
			_play_sfx(&"hack_execute")
			terminal_hacked.emit(terminal_id, _terminal_type, hack_id)
			if should_emit_bus:
				_emit_eventbus_hack_executed(hack_id)
			_notify_mission_manager(&"terminal_hacked", {
				"terminal_id": terminal_id,
				"terminal_type": _terminal_type,
				"hack_id": hack_id,
			})
			return true

		&"transformer":
			if is_destroyed:
				_play_sfx(&"hack_error")
				return false
			if hack_id != SchemasScript.HACK_SHORT_CIRCUIT \
					and hack_id != SchemasScript.HACK_OPTIC_BLIND \
					and hack_id != SchemasScript.HACK_CAN_HIJACK:
				_play_sfx(&"hack_error")
				return false
			if not is_shunt_attached:
				is_shunt_attached = true
				is_hacked = true
				_grant_hack_reward_once()
				_refresh_visual_state()
				_sync_interaction_label(true)
				_play_sfx(&"hack_execute")
				terminal_hacked.emit(terminal_id, _terminal_type, hack_id)
				if should_emit_bus:
					_emit_eventbus_hack_executed(hack_id)
				_notify_mission_manager(&"transformer_shunted", {
					"terminal_id": terminal_id,
					"terminal_type": _terminal_type,
					"hack_id": hack_id,
				})
				return true
			if current_hp < max_hp:
				var rep_ok: bool = repair(TRANSFORMER_HACK_REPAIR_HP)
				if rep_ok:
					terminal_hacked.emit(terminal_id, _terminal_type, hack_id)
					if should_emit_bus:
						_emit_eventbus_hack_executed(hack_id)
				return rep_ok
			_play_sfx(&"hack_error")
			return false

		&"ln2_valve":
			if hack_id != SchemasScript.HACK_SHORT_CIRCUIT \
					and hack_id != SchemasScript.HACK_OPTIC_BLIND \
					and hack_id != SchemasScript.HACK_CAN_HIJACK:
				_play_sfx(&"hack_error")
				return false
			var vented: bool = trigger_ln2_vent(source)
			if vented and should_emit_bus:
				_emit_eventbus_hack_executed(hack_id)
			return vented

		&"acoustic_box":
			if is_destroyed or is_disabled or is_hacked:
				_play_sfx(&"hack_error")
				return false
			if hack_id != SchemasScript.HACK_OPTIC_BLIND \
					and hack_id != SchemasScript.HACK_SHORT_CIRCUIT \
					and hack_id != SchemasScript.HACK_IFF_FRENZY:
				_play_sfx(&"hack_error")
				return false
			var is_stealth_hack: bool = (hack_id == SchemasScript.HACK_OPTIC_BLIND)
			is_hacked = true
			is_disabled = true
			was_stealth_hacked = is_stealth_hack
			_grant_hack_reward_once()
			_refresh_visual_state()
			_sync_interaction_label(true)
			_play_sfx(&"hack_execute")
			acoustic_box_neutralized.emit(terminal_id, is_stealth_hack)
			terminal_hacked.emit(terminal_id, _terminal_type, hack_id)
			if should_emit_bus:
				_emit_eventbus_hack_executed(hack_id)
			_notify_mission_manager(&"acoustic_box_neutralized", {
				"terminal_id": terminal_id,
				"terminal_type": _terminal_type,
				"hack_id": hack_id,
				"stealth": is_stealth_hack,
			})
			return true

		&"anvil_nexus":
			if not can_interact(source):
				_play_sfx(&"hack_error")
				return false
			is_hacked = true
			_arm_anvil_choice(source)
			_refresh_visual_state()
			_sync_interaction_label(true)
			_play_sfx(&"hack_execute")
			terminal_hacked.emit(terminal_id, _terminal_type, hack_id)
			if should_emit_bus:
				_emit_eventbus_hack_executed(hack_id)
			return true

		&"safehouse":
			if hack_id != SchemasScript.HACK_OPTIC_BLIND and hack_id != SchemasScript.HACK_SHORT_CIRCUIT:
				_play_sfx(&"hack_error")
				return false
			var recharged: bool = _execute_safehouse_recharge(source)
			if recharged:
				terminal_hacked.emit(terminal_id, _terminal_type, hack_id)
				if should_emit_bus:
					_emit_eventbus_hack_executed(hack_id)
			return recharged

		_:
			return false


func receive_quickhack(hack_id: StringName, source: Node = null, params: Dictionary = {}) -> bool:
	return apply_quickhack(hack_id, source, params)


func on_hacked(hack_id: StringName = SchemasScript.HACK_SHORT_CIRCUIT, source: Node = null) -> bool:
	return apply_quickhack(hack_id, source, {})


func hack(hack_id: StringName = SchemasScript.HACK_SHORT_CIRCUIT, source: Node = null) -> bool:
	return apply_quickhack(hack_id, source, {})


# ==============================================================================
# Secondary [H] Deep Breach (BoilerKey 2FA Minigame) Integration (M_CONTENT_NPCS)
# ==============================================================================

func can_launch_breach_minigame() -> bool:
	if is_hacked or is_destroyed or is_disabled:
		return false
	if _terminal_type == &"anvil_nexus":
		if ending_choice_armed or chosen_ending != &"":
			return false
		var gs: Node = _game_state()
		if gs != null and StringName(gs.get(&"ending_choice")) != &"":
			return false
		return true
	return (
		_terminal_type == &"relay"
		or _terminal_type == &"transformer"
		or _terminal_type == &"acoustic_box"
	)


func get_breach_tier() -> int:
	match _terminal_type:
		&"transformer":
			return 2
		&"anvil_nexus":
			return 3
		_:
			return 1


func get_secondary_prompt_text() -> String:
	if can_launch_breach_minigame():
		return "[H] Deep Breach (2FA)"
	return ""


func complete_breach_minigame(success: bool, score: int) -> void:
	if not success or is_destroyed or is_hacked:
		return
	var safe_score: int = maxi(0, score)
	match _terminal_type:
		&"relay":
			is_hacked = true
			_grant_hack_reward_once()
			_refresh_visual_state()
			_sync_interaction_label(true)
			_play_sfx(&"hack_execute")
			terminal_hacked.emit(terminal_id, _terminal_type, &"boilerkey_breach")
			_emit_eventbus_hack_executed(&"boilerkey_breach")
			_notify_mission_manager(&"terminal_hacked", {
				"terminal_id": terminal_id,
				"terminal_type": _terminal_type,
				"hack_id": &"boilerkey_breach",
				"breach_score": safe_score,
			})
		&"transformer":
			if not is_shunt_attached:
				is_shunt_attached = true
				is_hacked = true
				_grant_hack_reward_once()
				_refresh_visual_state()
				_sync_interaction_label(true)
				_play_sfx(&"hack_execute")
				terminal_hacked.emit(terminal_id, _terminal_type, &"boilerkey_breach")
				_emit_eventbus_hack_executed(&"boilerkey_breach")
				_notify_mission_manager(&"transformer_shunted", {
					"terminal_id": terminal_id,
					"terminal_type": _terminal_type,
					"hack_id": &"boilerkey_breach",
					"breach_score": safe_score,
				})
		&"acoustic_box":
			if is_disabled:
				return
			is_hacked = true
			is_disabled = true
			was_stealth_hacked = true
			_grant_hack_reward_once()
			_refresh_visual_state()
			_sync_interaction_label(true)
			_play_sfx(&"hack_execute")
			acoustic_box_neutralized.emit(terminal_id, true)
			terminal_hacked.emit(terminal_id, _terminal_type, &"boilerkey_breach")
			_emit_eventbus_hack_executed(&"boilerkey_breach")
			_notify_mission_manager(&"acoustic_box_neutralized", {
				"terminal_id": terminal_id,
				"terminal_type": _terminal_type,
				"hack_id": &"boilerkey_breach",
				"stealth": true,
				"breach_score": safe_score,
			})
		&"anvil_nexus":
			if not can_interact():
				return
			var live_player: Node = null
			if is_inside_tree() and get_tree() != null:
				live_player = get_tree().get_first_node_in_group(&"player")
			is_hacked = true
			_arm_anvil_choice(live_player)
			_refresh_visual_state()
			_sync_interaction_label(true)
			_play_sfx(&"hack_execute")
			terminal_hacked.emit(terminal_id, _terminal_type, &"boilerkey_breach")
			_emit_eventbus_hack_executed(&"boilerkey_breach")


# ==============================================================================
# LN2 Cryo Geyser Valve API (M04 Engineering Fountain — F09)
# ==============================================================================

func get_cooldown_remaining() -> float:
	return maxf(0.0, cooldown_remaining)


func is_on_cooldown() -> bool:
	return cooldown_remaining > 0.0


func advance_cooldown(delta_sec: float) -> void:
	if not is_finite(delta_sec) or delta_sec <= 0.0:
		return
	if cooldown_remaining > 0.0:
		cooldown_remaining = maxf(0.0, cooldown_remaining - delta_sec)
		if cooldown_remaining <= 0.0:
			_refresh_visual_state()
			_sync_interaction_label(true)


func trigger_ln2_vent(actor: Variant = null) -> bool:
	if cooldown_remaining > 0.0:
		_play_sfx(&"hack_error")
		return false

	var safe_cd: float = ln2_cooldown_sec if (is_finite(ln2_cooldown_sec) and ln2_cooldown_sec > 0.0) else 8.0
	cooldown_remaining = safe_cd
	is_hacked = true
	_plume_timer = PLUME_VFX_DURATION_SEC
	if _plume_vfx != null:
		_plume_vfx.visible = true
		_update_plume_vfx()

	var frozen_count: int = _apply_ln2_geyser_freeze(actor)
	_refill_cryo_scatter_cells(actor)

	_refresh_visual_state()
	_sync_interaction_label(true)
	_play_sfx(&"cryo_scatter_12")

	var world_pos: Vector3 = _safe_world_pos()
	var actor_node: Node = _extract_actor_node(actor)
	ln2_vented.emit(terminal_id, world_pos, frozen_count)
	ln2_vent_triggered.emit(terminal_id, world_pos, frozen_count)
	terminal_hacked.emit(terminal_id, _terminal_type, &"ln2_vent")
	terminal_interacted.emit(terminal_id, _terminal_type, actor_node)
	_notify_mission_manager(&"ln2_vented", {
		"terminal_id": terminal_id,
		"frozen_count": frozen_count,
		"world_pos": world_pos,
	})
	return true


func trigger_ln2_geyser(actor: Variant = null) -> bool:
	return trigger_ln2_vent(actor)


func activate_ln2_valve(actor: Variant = null) -> bool:
	return trigger_ln2_vent(actor)


func activate_valve(actor: Variant = null) -> bool:
	return trigger_ln2_vent(actor)


func trigger_geyser(actor: Variant = null) -> bool:
	return trigger_ln2_vent(actor)


func trigger_valve(actor: Variant = null) -> bool:
	return trigger_ln2_vent(actor)


func vent_ln2(actor: Variant = null) -> bool:
	return trigger_ln2_vent(actor)


func open_valve(actor: Variant = null) -> bool:
	return trigger_ln2_vent(actor)


func activate(actor: Variant = null) -> bool:
	if _terminal_type == &"ln2_valve":
		return trigger_ln2_vent(actor)
	return interact(actor)


func use(actor: Variant = null) -> bool:
	if _terminal_type == &"ln2_valve":
		return trigger_ln2_vent(actor)
	return interact(actor)


func refill_cryo_ammo(actor: Variant = null) -> bool:
	return trigger_ln2_vent(actor)


func refill_cryo_cells(actor: Variant = null) -> bool:
	return trigger_ln2_vent(actor)


func refill_player_cryo(actor: Variant = null) -> bool:
	return trigger_ln2_vent(actor)


# ==============================================================================
# Damage, EMP & Repair API (M05 Transformer & M03 WALC Acoustic Box)
# ==============================================================================

func is_alive() -> bool:
	return not is_destroyed


func get_hp() -> float:
	return current_hp


func get_hp_ratio() -> float:
	if not is_finite(max_hp) or max_hp <= 0.0:
		return 0.0
	return clampf(current_hp / max_hp, 0.0, 1.0)


func take_damage(
	amount: float,
	_hit_pos: Vector3 = Vector3.ZERO,
	_impulse: Vector3 = Vector3.ZERO,
	_damage_type: StringName = &"kinetic"
) -> bool:
	if not is_damageable or is_destroyed:
		return false
	if is_nan(amount) or is_inf(amount) or amount <= 0.0:
		return false

	var pre_epoch: int = _terminal_state_epoch
	var safe_amount: float = minf(amount, maxf(max_hp, 1.0) * 100.0)
	current_hp = clampf(current_hp - safe_amount, 0.0, maxf(0.0, max_hp))
	var became_destroyed: bool = (current_hp <= 0.0) and not is_destroyed
	if became_destroyed:
		current_hp = 0.0
		is_destroyed = true

	if _terminal_type == &"transformer":
		transformer_damaged.emit(terminal_id, current_hp, max_hp)

	if became_destroyed and is_destroyed and _terminal_state_epoch == pre_epoch:
		_on_terminal_destroyed()
	elif not became_destroyed and not is_destroyed:
		_refresh_visual_state()
		_sync_interaction_label(true)
	return true


func apply_damage(
	amount: float,
	hit_pos: Vector3 = Vector3.ZERO,
	_source: Node = null,
	damage_type: StringName = &"kinetic",
	is_weakpoint: bool = false
) -> float:
	if not is_damageable or is_destroyed:
		return 0.0
	if is_nan(amount) or is_inf(amount) or amount <= 0.0:
		return 0.0
	var prev_hp: float = current_hp
	var capped_amount: float = minf(amount, maxf(max_hp, 1.0) * 100.0)
	var eff_amount: float = capped_amount * (1.25 if is_weakpoint else 1.0)
	if not take_damage(eff_amount, hit_pos, Vector3.ZERO, damage_type):
		return 0.0
	return maxf(0.0, prev_hp - current_hp)


func apply_emp(duration_sec: float = 3.5, damage: float = 0.0, source: Node = null) -> void:
	if not is_finite(duration_sec) or duration_sec <= 0.0:
		return
	if not is_finite(damage) or damage < 0.0:
		return

	var safe_dur: float = clampf(duration_sec, 0.0, 60.0)
	_emp_flicker_timer = minf(maxf(_emp_flicker_timer, safe_dur), 60.0)
	_play_sfx(&"emp_blast")

	if _terminal_type == &"acoustic_box" and not is_destroyed and not is_disabled:
		if damage == 0.0:
			is_hacked = true
			is_disabled = true
			was_stealth_hacked = true
			_refresh_visual_state()
			_sync_interaction_label(true)
			acoustic_box_neutralized.emit(terminal_id, true)
			_notify_mission_manager(&"acoustic_box_neutralized", {
				"terminal_id": terminal_id,
				"terminal_type": _terminal_type,
				"stealth": true,
			})
			return

	if is_damageable and not is_destroyed and damage > 0.0:
		apply_damage(damage, _safe_world_pos(), source, &"emp", false)


func repair(amount: float) -> bool:
	if _terminal_type != &"transformer" or is_destroyed:
		return false
	if is_nan(amount) or is_inf(amount) or amount <= 0.0:
		return false
	if current_hp >= max_hp:
		return false
	current_hp = clampf(current_hp + amount, 0.0, maxf(0.0, max_hp))
	_refresh_visual_state()
	_sync_interaction_label(true)
	_play_sfx(&"sfx_ui_click")
	transformer_repaired.emit(terminal_id, current_hp, max_hp)
	return true


func repair_full() -> void:
	if _terminal_type != &"transformer" or is_destroyed:
		return
	current_hp = maxf(0.0, max_hp)
	_refresh_visual_state()
	_sync_interaction_label(true)
	transformer_repaired.emit(terminal_id, current_hp, max_hp)


# ==============================================================================
# Anvil-X Finale Console Dual Ending API (M06)
# ==============================================================================

func choose_ending(ending_id: StringName) -> bool:
	if not VALID_ENDINGS.has(ending_id):
		_play_sfx(&"hack_error")
		return false

	# Strict mutual exclusivity (both local terminal and global GameState).
	if chosen_ending != &"":
		_play_sfx(&"hack_error")
		return false
	var gs: Node = _game_state()
	if gs != null:
		var existing_choice: StringName = StringName(gs.get(&"ending_choice"))
		if existing_choice != &"":
			_play_sfx(&"hack_error")
			return false

	_disarm_anvil_choice(false)
	chosen_ending = ending_id
	is_hacked = true

	# Route ONCE through MissionManager.trigger_ending; fall back ONLY if GameState was not updated
	# so EventBus.ending_triggered is NEVER double-emitted.
	var mm: Node = _mission_manager()
	var triggered_via_mm: bool = false
	if mm != null and mm.has_method(&"trigger_ending"):
		triggered_via_mm = bool(mm.call(&"trigger_ending", ending_id))

	var gs_updated: bool = false
	if gs != null:
		gs_updated = (StringName(gs.get(&"ending_choice")) == ending_id)

	if not gs_updated:
		if gs != null and gs.has_method(&"set_ending_choice"):
			gs.call(&"set_ending_choice", ending_id)
		elif not triggered_via_mm:
			var bus: Node = _event_bus()
			if bus != null and bus.has_signal(&"ending_triggered"):
				bus.emit_signal(&"ending_triggered", ending_id)

	_refresh_visual_state()
	_sync_interaction_label(true)
	if ending_id == SchemasScript.ENDING_A_HARD_RESET:
		_play_sfx(&"thermite_blast")
	else:
		_play_sfx(&"sfx_mission_complete")

	ending_selected.emit(ending_id)
	return true


func select_ending(ending_id: StringName) -> bool:
	return choose_ending(ending_id)


func trigger_ending(ending_id: StringName) -> bool:
	return choose_ending(ending_id)


# ==============================================================================
# Internal Gameplay Helpers
# ==============================================================================

func _on_terminal_destroyed() -> void:
	_refresh_visual_state()
	_sync_interaction_label(true)

	if _terminal_type == &"transformer":
		_play_sfx(&"thermite_blast")
		transformer_destroyed.emit(terminal_id)
		_notify_transformer_destroyed()
	elif _terminal_type == &"acoustic_box":
		var already_neutralized: bool = is_disabled or is_hacked
		is_hacked = true
		is_disabled = true
		_play_sfx(&"emp_blast")
		if not already_neutralized:
			was_stealth_hacked = false
			acoustic_box_neutralized.emit(terminal_id, false)
			_notify_mission_manager(&"acoustic_box_neutralized", {
				"terminal_id": terminal_id,
				"terminal_type": _terminal_type,
				"stealth": false,
			})


func _notify_transformer_destroyed() -> void:
	var mm: Node = _mission_manager()
	if mm != null:
		if mm.has_method(&"on_transformer_destroyed"):
			mm.call(&"on_transformer_destroyed", terminal_id)
		elif mm.has_method(&"destroy_transformer"):
			mm.call(&"destroy_transformer", terminal_id)
	if is_inside_tree():
		for grp: StringName in [&"m05_controller", &"mission_m05", &"missions"]:
			for node: Node in get_tree().get_nodes_in_group(grp):
				if node == null or not is_instance_valid(node):
					continue
				if node.has_method(&"on_transformer_destroyed"):
					node.call(&"on_transformer_destroyed", terminal_id)
				elif node.has_method(&"destroy_transformer"):
					node.call(&"destroy_transformer", terminal_id)
	_notify_mission_manager(&"transformer_destroyed", {
		"terminal_id": terminal_id,
		"terminal_type": _terminal_type,
		"world_pos": _safe_world_pos(),
	})


func _arm_anvil_choice(actor_node: Node) -> void:
	ending_choice_armed = true
	if is_instance_valid(actor_node) and actor_node is Node3D:
		_armed_actor = actor_node as Node3D
		_has_armed_actor = true
	else:
		_armed_actor = null
		_has_armed_actor = false

	if _suspended_weapon_rig == null and actor_node != null and is_instance_valid(actor_node):
		if actor_node.has_method(&"get_weapon_rig"):
			var rig_var: Variant = actor_node.call(&"get_weapon_rig")
			if is_instance_valid(rig_var) and rig_var is Node:
				var rig: Node = rig_var as Node
				if rig.has_method(&"set_combat_enabled"):
					rig.call(&"set_combat_enabled", false)
					_suspended_weapon_rig = rig

	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"interaction_prompt_changed"):
		bus.emit_signal(&"interaction_prompt_changed", true, get_key_hint(), get_prompt_text())


func _disarm_anvil_choice(emit_prompt_update: bool) -> void:
	var was_armed: bool = ending_choice_armed
	ending_choice_armed = false
	_armed_actor = null
	_has_armed_actor = false
	if _suspended_weapon_rig != null and is_instance_valid(_suspended_weapon_rig):
		if _suspended_weapon_rig.has_method(&"set_combat_enabled"):
			_suspended_weapon_rig.call(&"set_combat_enabled", true)
	_suspended_weapon_rig = null

	if emit_prompt_update:
		_sync_interaction_label(true)
	if was_armed and not _player_inside_area and is_inside_tree():
		var bus: Node = _event_bus()
		if bus != null and bus.has_signal(&"interaction_prompt_changed"):
			bus.emit_signal(&"interaction_prompt_changed", false, "", "")


func _execute_safehouse_recharge(actor_node: Node) -> bool:
	var gs: Node = _game_state()
	if gs != null:
		if gs.has_method(&"heal_player"):
			gs.call(&"heal_player", 9999.0, 9999.0)
		if gs.has_method(&"restore_cyber_ram"):
			gs.call(&"restore_cyber_ram", 9999.0)
		var max_gren_var: Variant = gs.get(&"max_grenade_count")
		if typeof(max_gren_var) == TYPE_INT:
			gs.set(&"grenade_count", int(max_gren_var))
		var specs: Dictionary = SchemasScript.get_default_weapon_specs()
		var unlocked_var: Variant = gs.get(&"unlocked_weapons")
		if unlocked_var is Array and gs.has_method(&"set_weapon_ammo"):
			for wid_var: Variant in (unlocked_var as Array):
				var wid: StringName = StringName(wid_var)
				if specs.has(wid):
					var spec: SchemasScript.WeaponSpec = specs[wid] as SchemasScript.WeaponSpec
					if spec != null:
						gs.call(&"set_weapon_ammo", wid, spec.mag_size, spec.max_reserve)

		# Clear low Heat (1-2 stars) cleanly; high Heat (3-5 stars) persists.
		var cd: Node = _campus_director()
		if cd != null and cd.has_method(&"get_heat_stars") and cd.has_method(&"clear_heat"):
			var stars: int = int(cd.call(&"get_heat_stars"))
			if stars >= 1 and stars <= 2:
				cd.call(&"clear_heat")
		else:
			var gs_stars: int = int(gs.get(&"heat_stars"))
			if gs_stars >= 1 and gs_stars <= 2 and gs.has_method(&"set_heat_score"):
				gs.call(&"set_heat_score", 0.0)

	# Sync fallback ammo on actor's WeaponRig if present
	if actor_node != null and is_instance_valid(actor_node):
		if actor_node.has_method(&"heal"):
			actor_node.call(&"heal", 9999.0)

	is_hacked = true
	_refresh_visual_state()
	_sync_interaction_label(true)
	_play_sfx(&"sfx_brightspace_chime")
	return true


func _apply_ln2_geyser_freeze(actor: Variant) -> int:
	var origin: Vector3 = _safe_world_pos()
	var radius: float = ln2_freeze_radius_m if (is_finite(ln2_freeze_radius_m) and ln2_freeze_radius_m > 0.0) else 24.0
	var radius_sq: float = radius * radius
	var freeze_dur: float = ln2_freeze_duration_sec if (is_finite(ln2_freeze_duration_sec) and ln2_freeze_duration_sec > 0.0) else 6.0
	var stacks: float = ln2_cryo_stacks if (is_finite(ln2_cryo_stacks) and ln2_cryo_stacks > 0.0) else 3.0

	var extra_origin: Vector3 = origin
	var has_extra_origin: bool = false
	if typeof(actor) == TYPE_VECTOR3:
		var actor_pos: Vector3 = actor as Vector3
		if actor_pos.is_finite() and actor_pos.distance_squared_to(origin) <= radius_sq * 2.25:
			extra_origin = actor_pos
			has_extra_origin = true

	var seen_ids: Dictionary = {}
	var candidates: Array[Node] = []

	# 1. Jolt Physics 3D SphereShape3D query on ENEMIES_NPCS (0x08)
	if is_inside_tree():
		var w3d: World3D = get_world_3d()
		if w3d != null and w3d.direct_space_state != null:
			var sphere := SphereShape3D.new()
			sphere.radius = radius
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = sphere
			query.transform = Transform3D(Basis.IDENTITY, origin)
			query.collision_mask = PhysicsLayersScript.ENEMIES_NPCS
			query.collide_with_bodies = true
			query.collide_with_areas = false
			var hits: Array[Dictionary] = w3d.direct_space_state.intersect_shape(query, 32)
			for hit: Dictionary in hits:
				var col_var: Variant = hit.get("collider", null)
				if col_var is Node:
					var resolved: Node = _resolve_cryo_enemy_owner(col_var as Node)
					if resolved != null:
						var rid: int = resolved.get_instance_id()
						if not seen_ids.has(rid):
							seen_ids[rid] = true
							candidates.append(resolved)

	# 2. SceneTree group fallback (&"enemies", &"boss") so enemies without active broadphase ticks also freeze
	if is_inside_tree():
		for grp: StringName in [&"enemies", &"boss"]:
			for node: Node in get_tree().get_nodes_in_group(grp):
				if node == null or not is_instance_valid(node) or not (node is Node3D):
					continue
				var resolved: Node = _resolve_cryo_enemy_owner(node)
				if resolved == null:
					continue
				var rid: int = resolved.get_instance_id()
				if seen_ids.has(rid):
					continue
				var n3: Node3D = resolved as Node3D
				var pos: Vector3 = n3.global_position if n3.is_inside_tree() else n3.position
				if not pos.is_finite():
					continue
				var in_range: bool = _is_within_ln2_range(pos, origin, radius_sq)
				if not in_range and has_extra_origin:
					in_range = _is_within_ln2_range(pos, extra_origin, radius_sq)
				if in_range:
					seen_ids[rid] = true
					candidates.append(resolved)

	var frozen_count: int = 0
	for target: Node in candidates:
		if _apply_freeze_to_target(target, freeze_dur, stacks):
			frozen_count += 1
	return frozen_count


func _is_within_ln2_range(target_pos: Vector3, ref_pos: Vector3, radius_sq: float) -> bool:
	if not target_pos.is_finite() or not ref_pos.is_finite():
		return false
	if absf(target_pos.y - ref_pos.y) > 14.0:
		return false
	var dx: float = target_pos.x - ref_pos.x
	var dz: float = target_pos.z - ref_pos.z
	return (dx * dx + dz * dz) <= radius_sq


func _resolve_cryo_enemy_owner(node: Node) -> Node:
	if node == null or not is_instance_valid(node) or node == self:
		return null
	var cur: Node = node
	for _hop: int in range(5):
		if cur == null:
			break
		if cur == self or cur.is_in_group(&"player") or cur.is_in_group(&"vehicles") or cur is VehicleBody3D:
			return null
		if cur.has_method(&"apply_brittle_frozen") \
				or cur.has_method(&"apply_cryo") \
				or cur.has_method(&"apply_cryo_freeze") \
				or cur.has_method(&"set_brittle_frozen"):
			# Confirm no ancestor is player/vehicle
			var anc: Node = cur.get_parent()
			for _p: int in range(3):
				if anc == null:
					break
				if anc.is_in_group(&"player") or anc.is_in_group(&"vehicles") or anc is VehicleBody3D:
					return null
				anc = anc.get_parent()
			return cur
		cur = cur.get_parent()
	return null


func _apply_freeze_to_target(target: Node, duration_sec: float, cryo_stacks: float) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	if target.has_method(&"apply_brittle_frozen"):
		var argc: int = _get_method_arg_count(target, &"apply_brittle_frozen")
		if argc >= 2:
			target.call(&"apply_brittle_frozen", duration_sec, self)
		elif argc == 1:
			target.call(&"apply_brittle_frozen", duration_sec)
		else:
			target.call(&"apply_brittle_frozen")
		return true
	if target.has_method(&"apply_cryo"):
		var argc: int = _get_method_arg_count(target, &"apply_cryo")
		if argc >= 2:
			target.call(&"apply_cryo", cryo_stacks, self)
		elif argc == 1:
			target.call(&"apply_cryo", cryo_stacks)
		else:
			target.call(&"apply_cryo")
		return true
	if target.has_method(&"apply_cryo_freeze"):
		var argc: int = _get_method_arg_count(target, &"apply_cryo_freeze")
		if argc >= 1:
			target.call(&"apply_cryo_freeze", duration_sec)
		else:
			target.call(&"apply_cryo_freeze")
		return true
	if target.has_method(&"set_brittle_frozen"):
		var argc: int = _get_method_arg_count(target, &"set_brittle_frozen")
		if argc >= 2:
			target.call(&"set_brittle_frozen", true, duration_sec)
		else:
			target.call(&"set_brittle_frozen", true)
		return true
	return false


func _refill_cryo_scatter_cells(actor: Variant) -> void:
	var max_mag: int = 8
	var max_res: int = 48
	var specs: Dictionary = SchemasScript.get_default_weapon_specs()
	if specs.has(SchemasScript.WEAPON_CRYO_SCATTER):
		var cryo_spec: SchemasScript.WeaponSpec = specs[SchemasScript.WEAPON_CRYO_SCATTER] as SchemasScript.WeaponSpec
		if cryo_spec != null:
			max_mag = cryo_spec.mag_size
			max_res = cryo_spec.max_reserve

	var final_mag: int = max_mag
	var gs: Node = _game_state()
	if gs != null and gs.has_method(&"get_weapon_ammo") and gs.has_method(&"set_weapon_ammo"):
		var cur_raw: Variant = gs.call(&"get_weapon_ammo", SchemasScript.WEAPON_CRYO_SCATTER)
		var cur_mag: int = 0
		if cur_raw is Dictionary:
			cur_mag = int((cur_raw as Dictionary).get("mag", 0))
		final_mag = clampi(cur_mag, 0, max_mag)
		gs.call(&"set_weapon_ammo", SchemasScript.WEAPON_CRYO_SCATTER, final_mag, max_res)

	var actor_node: Node = _extract_actor_node(actor)
	if actor_node != null and is_instance_valid(actor_node):
		var rig: Node = null
		if actor_node.has_method(&"get_weapon_rig"):
			var rig_var: Variant = actor_node.call(&"get_weapon_rig")
			if is_instance_valid(rig_var) and rig_var is Node:
				rig = rig_var as Node
		if rig != null:
			var fb_var: Variant = rig.get(&"_fallback_ammo")
			if fb_var is Dictionary:
				var fb: Dictionary = fb_var as Dictionary
				fb[SchemasScript.WEAPON_CRYO_SCATTER] = {"mag": final_mag, "reserve": max_res}
		elif actor_node.has_method(&"set_reserve_ammo"):
			actor_node.call(&"set_reserve_ammo", SchemasScript.WEAPON_CRYO_SCATTER, max_res)
		elif actor_node.has_method(&"set_weapon_ammo"):
			actor_node.call(&"set_weapon_ammo", SchemasScript.WEAPON_CRYO_SCATTER, final_mag, max_res)


func _grant_hack_reward_once() -> void:
	if _reward_granted or grit_reward_on_hack <= 0:
		return
	_reward_granted = true
	var gs: Node = _game_state()
	if gs != null and gs.has_method(&"add_grit_tokens"):
		gs.call(&"add_grit_tokens", grit_reward_on_hack)


func _emit_eventbus_hack_executed(hack_id: StringName) -> void:
	var bus: Node = _event_bus()
	if bus != null and bus.has_signal(&"hack_executed"):
		# Exact frozen 2-arg EventBus signature (autoload/EventBus.gd:16): (target_node: Node3D, hack_action: StringName)
		bus.emit_signal(&"hack_executed", self, hack_id)


func _notify_mission_manager(event_name: StringName, payload: Dictionary) -> void:
	var mm: Node = _mission_manager()
	if mm == null or not mm.has_method(&"advance_objective"):
		return
	# Inspect first parameter type so we NEVER pass a Dictionary to the M1 stub's `step_index: int`!
	var first_arg_type: int = _get_first_arg_type(mm, &"advance_objective")
	if first_arg_type == TYPE_NIL or first_arg_type == TYPE_DICTIONARY:
		var ev: Dictionary = payload.duplicate()
		ev["event"] = event_name
		mm.call(&"advance_objective", ev)


func _sync_interaction_label(emit_if_player_near: bool) -> void:
	var prompt: String = get_prompt_text()
	set_meta(&"interaction_label", prompt)
	if emit_if_player_near and (_player_inside_area or ending_choice_armed):
		var bus: Node = _event_bus()
		if bus != null and bus.has_signal(&"interaction_prompt_changed"):
			bus.emit_signal(&"interaction_prompt_changed", can_interact() or ending_choice_armed, get_key_hint(), prompt)


func _on_interact_area_body_entered(body: Node) -> void:
	if body != null and is_instance_valid(body) and body.is_in_group(&"player"):
		_player_inside_area = true
		_sync_interaction_label(true)


func _on_interact_area_body_exited(body: Node) -> void:
	if body != null and is_instance_valid(body) and body.is_in_group(&"player"):
		_player_inside_area = false
		if _terminal_type == &"anvil_nexus" and ending_choice_armed:
			if _armed_actor != null and is_instance_valid(_armed_actor):
				return
			_disarm_anvil_choice(false)
			return
		var bus: Node = _event_bus()
		if bus != null and bus.has_signal(&"interaction_prompt_changed"):
			bus.emit_signal(&"interaction_prompt_changed", false, "", "")


# ==============================================================================
# Type Config, Collider Bounds, Optional Guarded .glb Override & Visuals
# ==============================================================================

func _apply_type_stat_defaults() -> void:
	match _terminal_type:
		&"transformer":
			max_hp = 500.0
			current_hp = 500.0
			is_damageable = true
		&"acoustic_box":
			max_hp = 100.0
			current_hp = 100.0
			is_damageable = true
		_:
			is_damageable = false
			max_hp = 500.0
			current_hp = 500.0


func _apply_type_config(reset_defaults: bool) -> void:
	if reset_defaults:
		_apply_type_stat_defaults()

	_update_damage_owner_meta()
	_configure_colliders_for_type()
	_rebuild_visuals_for_type()
	_refresh_visual_state()
	_sync_interaction_label(false)


func _update_damage_owner_meta() -> void:
	if _body_collider != null:
		if is_damageable:
			_body_collider.set_meta(&"damage_owner", self)
		elif _body_collider.has_meta(&"damage_owner"):
			_body_collider.remove_meta(&"damage_owner")
	if _interact_area != null:
		if is_damageable:
			_interact_area.set_meta(&"damage_owner", self)
		elif _interact_area.has_meta(&"damage_owner"):
			_interact_area.remove_meta(&"damage_owner")


func _configure_colliders_for_type() -> void:
	var body_size: Vector3 = Vector3(0.90, 1.85, 0.70)
	var interact_size: Vector3 = Vector3(1.18, 2.00, 0.98)
	var socket_pos: Vector3 = Vector3(0.0, 1.25, 0.42)

	match _terminal_type:
		&"relay":
			body_size = Vector3(0.90, 1.85, 0.70)
			interact_size = Vector3(1.18, 2.00, 0.98)
			socket_pos = Vector3(0.0, 1.25, 0.42)
		&"transformer":
			body_size = Vector3(1.60, 2.40, 1.30)
			interact_size = Vector3(1.90, 2.55, 1.60)
			socket_pos = Vector3(0.0, 1.30, 0.78)
		&"ln2_valve":
			body_size = Vector3(0.86, 1.40, 0.86)
			interact_size = Vector3(1.14, 1.62, 1.14)
			socket_pos = Vector3(0.0, 1.05, 0.50)
		&"acoustic_box":
			body_size = Vector3(0.95, 0.95, 0.65)
			interact_size = Vector3(1.25, 1.25, 0.95)
			socket_pos = Vector3(0.0, 0.55, 0.44)
		&"anvil_nexus":
			body_size = Vector3(1.50, 1.50, 1.30)
			interact_size = Vector3(1.88, 2.10, 1.68)
			socket_pos = Vector3(0.0, 1.35, 0.78)
		&"safehouse":
			body_size = Vector3(1.60, 1.45, 0.85)
			interact_size = Vector3(1.88, 1.70, 1.14)
			socket_pos = Vector3(0.0, 1.15, 0.54)

	if _body_shape != null:
		var box := BoxShape3D.new()
		box.size = body_size
		_body_shape.shape = box
		_body_shape.position = Vector3(0.0, body_size.y * 0.5, 0.0)

	if _interact_shape != null:
		var ibox := BoxShape3D.new()
		ibox.size = interact_size
		_interact_shape.shape = ibox
		_interact_shape.position = Vector3(0.0, interact_size.y * 0.5, 0.0)

	if _socket_interact != null:
		_socket_interact.position = socket_pos


func _rebuild_visuals_for_type() -> void:
	_clear_glb_override()

	if _body_mesh != null:
		_body_mesh.mesh = _get_body_mesh(_terminal_type)
		_body_mesh.visible = true

	if _holo_mesh != null:
		_holo_mesh.mesh = _get_holo_mesh(_terminal_type)
		_holo_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_holo_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_holo_mesh.rotation = Vector3.ZERO
		match _terminal_type:
			&"relay":
				_holo_base_pos = Vector3(0.0, 1.44, 0.24)
			&"transformer":
				_holo_base_pos = Vector3(0.0, 1.72, 0.70)
			&"ln2_valve":
				_holo_base_pos = Vector3(0.0, 1.34, 0.34)
			&"acoustic_box":
				_holo_base_pos = Vector3(0.0, 0.52, 0.36)
			&"anvil_nexus":
				_holo_base_pos = Vector3(0.0, 2.05, 0.0)
			&"safehouse":
				_holo_base_pos = Vector3(0.0, 1.24, 0.16)
		_holo_mesh.position = _holo_base_pos

	if _plume_vfx != null:
		_plume_vfx.mesh = _get_ln2_plume_mesh()
		_plume_vfx.position = Vector3(0.0, 1.28, 0.0)
		_plume_vfx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_plume_vfx.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		_plume_vfx.visible = (_terminal_type == &"ln2_valve" and _plume_timer > 0.0)

	# Optional guarded .glb override (ONLY when .glb.import sidecar exists so 0 B stderr before M5 import!)
	if _terminal_type == &"relay":
		_try_mount_imported_glb(&"prop_holo_terminal")


func _is_glb_import_ready(glb_path: String) -> bool:
	if glb_path.is_empty():
		return false
	if not OS.has_feature("standalone") and not FileAccess.file_exists(glb_path + ".import"):
		return false
	return ResourceLoader.exists(glb_path)


func _instantiate_terminal_glb(asset_id: StringName) -> Node3D:
	var reg: Node = get_node_or_null("/root/AssetRegistry") if is_inside_tree() else null
	var reg_has_glb: bool = (
		reg != null
		and reg.has_method(&"has_glb_override")
		and bool(reg.call(&"has_glb_override", asset_id))
	)
	if reg_has_glb and reg.has_method(&"instantiate_visual"):
		var inst_var: Variant = reg.call(&"instantiate_visual", asset_id, Callable())
		if is_instance_valid(inst_var) and inst_var is Node3D:
			var inst_3d: Node3D = inst_var as Node3D
			if _subtree_has_mesh(inst_3d):
				return inst_3d
			inst_3d.free()
		elif is_instance_valid(inst_var) and inst_var is Node:
			(inst_var as Node).free()

	var glb_path: String = "res://assets/models/%s.glb" % String(asset_id)
	if reg != null and reg.has_method(&"resolve_glb_path"):
		var resolved: String = str(reg.call(&"resolve_glb_path", asset_id))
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


func _cache_glb_holo_slots(root_node: Node) -> void:
	_glb_holo_slots.clear()
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mi.visibility_range_end = 130.0
			mi.visibility_range_end_margin = 14.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			if mi.mesh != null:
				var is_named_holo: bool = (String(mi.name) == "Terminal_HoloScreen")
				var matched_any: bool = false
				for s: int in range(mi.mesh.get_surface_count()):
					var surf_mat: Material = mi.mesh.surface_get_material(s)
					if surf_mat == null:
						surf_mat = mi.get_active_material(s)
					var is_holo_mat: bool = (surf_mat != null and surf_mat.resource_name == "HoloScreen")
					if is_holo_mat or is_named_holo:
						_glb_holo_slots.append({"mesh_instance": mi, "surface": s})
						matched_any = true
				if matched_any:
					mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		for ch: Node in cur.get_children():
			stack.append(ch)


func _try_mount_imported_glb(asset_id: StringName) -> void:
	if _visual_root == null:
		return
	var inst: Node3D = _instantiate_terminal_glb(asset_id)
	if inst == null:
		return
	inst.name = "GlbOverride"
	inst.position = Vector3.ZERO
	inst.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	inst.scale = Vector3.ONE
	_cache_glb_holo_slots(inst)
	_visual_root.add_child(inst)
	_glb_override_root = inst
	if _body_mesh != null:
		_body_mesh.visible = false
	if _holo_mesh != null:
		_holo_mesh.visible = false


func _clear_glb_override() -> void:
	_glb_holo_slots.clear()
	if _glb_override_root != null and is_instance_valid(_glb_override_root):
		var prev_parent: Node = _glb_override_root.get_parent()
		if prev_parent != null:
			prev_parent.remove_child(_glb_override_root)
		_glb_override_root.queue_free()
	_glb_override_root = null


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


func _refresh_visual_state() -> void:
	# Never mutate MaterialLibrary singleton materials in place — swap cached material references only!
	var holo_mat: Material = MaterialLibraryScript.get_hologram_gold()
	var holo_vis: bool = not is_destroyed
	var light_col: Color = Color(1.0, 0.78, 0.25, 1.0)
	var light_energy: float = 1.6
	var light_pos: Vector3 = Vector3(0.0, 1.85, 0.35)

	match _terminal_type:
		&"relay":
			if is_hacked:
				holo_mat = MaterialLibraryScript.get_hologram_cyan()
				light_col = Color(0.14, 0.88, 1.0, 1.0)
				light_energy = 1.9
			else:
				holo_mat = MaterialLibraryScript.get_hologram_gold()
				light_col = Color(1.0, 0.76, 0.20, 1.0)
				light_energy = 1.6
			light_pos = Vector3(0.0, 1.80, 0.35)

		&"transformer":
			light_pos = Vector3(0.0, 2.25, 0.65)
			if is_destroyed:
				holo_vis = false
				light_col = Color(0.95, 0.15, 0.15, 1.0)
				light_energy = 0.2
			elif is_shunt_attached and get_hp_ratio() > 0.35:
				holo_mat = MaterialLibraryScript.get_hologram_cyan()
				light_col = Color(0.15, 0.88, 1.0, 1.0)
				light_energy = 2.0
			elif get_hp_ratio() <= 0.35:
				holo_mat = MaterialLibraryScript.get_hologram_crimson()
				light_col = Color(1.0, 0.14, 0.20, 1.0)
				light_energy = 2.2
			else:
				holo_mat = MaterialLibraryScript.get_hologram_gold()
				light_col = Color(1.0, 0.72, 0.18, 1.0)
				light_energy = 1.7

		&"ln2_valve":
			light_pos = Vector3(0.0, 1.48, 0.36)
			if cooldown_remaining > 0.0:
				holo_mat = MaterialLibraryScript.get_hologram_gold()
				light_col = Color(0.95, 0.72, 0.22, 1.0)
				light_energy = 1.1
			else:
				holo_mat = MaterialLibraryScript.get_hologram_cyan()
				light_col = Color(0.16, 0.90, 1.0, 1.0)
				light_energy = 2.1

		&"acoustic_box":
			light_pos = Vector3(0.0, 0.65, 0.42)
			if is_destroyed:
				holo_vis = false
				light_energy = 0.0
			elif is_disabled or is_hacked:
				holo_mat = MaterialLibraryScript.get_hologram_cyan()
				light_col = Color(0.15, 0.78, 0.95, 1.0)
				light_energy = 0.7
			else:
				holo_mat = MaterialLibraryScript.get_hologram_crimson()
				light_col = Color(1.0, 0.12, 0.22, 1.0)
				light_energy = 2.0

		&"anvil_nexus":
			light_pos = Vector3(0.0, 2.25, 0.45)
			if chosen_ending == SchemasScript.ENDING_A_HARD_RESET:
				holo_mat = MaterialLibraryScript.get_hologram_crimson()
				light_col = Color(1.0, 0.22, 0.14, 1.0)
				light_energy = 2.6
			elif chosen_ending == SchemasScript.ENDING_B_ROOT_ACCESS:
				holo_mat = MaterialLibraryScript.get_hologram_cyan()
				light_col = Color(0.12, 0.92, 1.0, 1.0)
				light_energy = 2.6
			else:
				holo_mat = MaterialLibraryScript.get_hologram_gold()
				light_col = Color(1.0, 0.78, 0.24, 1.0)
				light_energy = 2.4 if ending_choice_armed else 1.9

		&"safehouse":
			light_pos = Vector3(0.0, 1.55, 0.35)
			holo_mat = MaterialLibraryScript.get_hologram_cyan()
			light_col = Color(0.24, 0.88, 0.96, 1.0)
			light_energy = 1.7

	var has_glb_override: bool = (_glb_override_root != null and is_instance_valid(_glb_override_root))
	if _holo_mesh != null:
		_holo_mesh.visible = holo_vis and not has_glb_override
		_holo_mesh.material_override = holo_mat

	if has_glb_override and not _glb_holo_slots.is_empty():
		for slot: Dictionary in _glb_holo_slots:
			var mi_var: Variant = slot.get("mesh_instance", null)
			if is_instance_valid(mi_var) and mi_var is MeshInstance3D:
				var mi: MeshInstance3D = mi_var as MeshInstance3D
				var surf_idx: int = int(slot.get("surface", 0))
				mi.visible = holo_vis
				mi.set_surface_override_material(surf_idx, holo_mat)

	if _status_light != null:
		_status_light.shadow_enabled = false
		_status_light.position = light_pos
		_status_light.light_color = light_col
		_status_light.light_energy = light_energy
		_status_light.visible = light_energy > 0.01


func _animate_holo_display(delta: float) -> void:
	if _emp_flicker_timer > 0.0 and _status_light != null:
		var pulse: float = 0.2 + 0.8 * absf(sin(_holo_anim_time * 28.0))
		_status_light.light_energy = 1.8 * pulse

	if _holo_mesh == null or not _holo_mesh.visible:
		return
	var bob: float = sin(_holo_anim_time * 2.4) * 0.025
	_holo_mesh.position = _holo_base_pos + Vector3(0.0, bob, 0.0)
	if _terminal_type == &"anvil_nexus":
		var spin_speed: float = 1.4 if ending_choice_armed else 0.55
		_holo_mesh.rotate_y(spin_speed * delta)
	elif _terminal_type == &"acoustic_box" and not is_disabled:
		_holo_mesh.rotate_z(0.85 * delta)


func _update_plume_vfx() -> void:
	if _plume_vfx == null:
		return
	if _plume_timer <= 0.0:
		_plume_vfx.visible = false
		return
	_plume_vfx.visible = true
	var t: float = 1.0 - clampf(_plume_timer / PLUME_VFX_DURATION_SEC, 0.0, 1.0)
	var expand_xz: float = lerpf(0.55, 2.25, t)
	var expand_y: float = lerpf(0.35, 1.45, sin(minf(t * 1.4, 1.0) * PI * 0.5))
	_plume_vfx.scale = Vector3(expand_xz, expand_y, expand_xz)
	_plume_vfx.rotation.y = t * TAU * 0.65


# ==============================================================================
# Multi-Surface Procedural Mesh Builders (Cached Strictly as ArrayMesh)
# ==============================================================================

static func _get_body_mesh(t_type: StringName) -> ArrayMesh:
	var key: StringName = StringName("term_body:" + String(t_type))
	if _mesh_cache.has(key):
		var cached: Variant = _mesh_cache[key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var mesh: ArrayMesh = null
	match t_type:
		&"transformer":
			mesh = _build_transformer_mesh()
		&"ln2_valve":
			mesh = _build_ln2_valve_mesh()
		&"acoustic_box":
			mesh = _build_acoustic_box_mesh()
		&"anvil_nexus":
			mesh = _build_anvil_nexus_mesh()
		&"safehouse":
			mesh = _build_safehouse_mesh()
		_:
			mesh = _build_relay_mesh()

	_mesh_cache[key] = mesh
	return mesh


static func _get_holo_mesh(t_type: StringName) -> ArrayMesh:
	var key: StringName = StringName("term_holo:" + String(t_type))
	if _mesh_cache.has(key):
		var cached: Variant = _mesh_cache[key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var st: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc_b: Color = _vc(0.92, 0.0, 0.85, 0.50)
	var vc_t: Color = _vc(1.0, 0.0, 0.95, 0.50)

	match t_type:
		&"anvil_nexus":
			# Concentric astrolabe rings around Anvil-X core
			ArchPrimitivesScript.add_cylinder(st, Vector3(0.0, -0.05, 0.0), 0.72, 0.72, 0.08, 24, false, false, vc_b, vc_t)
			ArchPrimitivesScript.add_cylinder(
				st, Vector3(0.0, -0.03, 0.0), 0.52, 0.52, 0.06, 20, false, false, vc_b, vc_t,
				Basis(Vector3.RIGHT, deg_to_rad(34.0))
			)
			ArchPrimitivesScript.add_cylinder(
				st, Vector3(0.0, -0.03, 0.0), 0.36, 0.36, 0.06, 16, false, false, vc_b, vc_t,
				Basis(Vector3.FORWARD, deg_to_rad(-42.0))
			)
		&"acoustic_box":
			ArchPrimitivesScript.add_cylinder(
				st, Vector3(0.0, 0.0, -0.02), 0.34, 0.34, 0.05, 18, false, false, vc_b, vc_t,
				Basis(Vector3.RIGHT, deg_to_rad(90.0))
			)
		&"ln2_valve":
			ArchPrimitivesScript.add_cylinder(
				st, Vector3(0.0, 0.0, -0.02), 0.24, 0.24, 0.04, 16, true, true, vc_b, vc_t,
				Basis(Vector3.RIGHT, deg_to_rad(72.0))
			)
		&"transformer":
			ArchPrimitivesScript.add_box(st, Vector3.ZERO, Vector3(0.82, 0.34, 0.03), vc_b, vc_t)
		&"safehouse":
			ArchPrimitivesScript.add_box(st, Vector3(0.0, 0.0, 0.0), Vector3(0.56, 0.34, 0.03), vc_b, vc_t, 1.0, Basis(Vector3.RIGHT, deg_to_rad(-16.0)))
			ArchPrimitivesScript.add_box(st, Vector3(-0.48, -0.02, 0.08), Vector3(0.36, 0.28, 0.03), vc_b, vc_t, 1.0, Basis(Vector3.UP, deg_to_rad(24.0)) * Basis(Vector3.RIGHT, deg_to_rad(-16.0)))
			ArchPrimitivesScript.add_box(st, Vector3(0.48, -0.02, 0.08), Vector3(0.36, 0.28, 0.03), vc_b, vc_t, 1.0, Basis(Vector3.UP, deg_to_rad(-24.0)) * Basis(Vector3.RIGHT, deg_to_rad(-16.0)))
		_:
			ArchPrimitivesScript.add_box(st, Vector3.ZERO, Vector3(0.64, 0.44, 0.03), vc_b, vc_t, 1.0, Basis(Vector3.RIGHT, deg_to_rad(-14.0)))

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st, MaterialLibraryScript.get_hologram_gold(), null, true, 45.0)
	_mesh_cache[key] = mesh
	return mesh


static func _get_ln2_plume_mesh() -> ArrayMesh:
	var key: StringName = &"term_plume:ln2"
	if _mesh_cache.has(key):
		var cached: Variant = _mesh_cache[key]
		if cached is ArrayMesh:
			return cached as ArrayMesh

	var st_outer: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_core: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var vc_b: Color = _vc(0.95, 0.0, 0.70, 0.50)
	var vc_t: Color = _vc(1.0, 0.0, 0.90, 0.50)

	# Concentric expanding cryogenic geyser plumes
	ArchPrimitivesScript.add_cylinder(st_outer, Vector3(0.0, 0.0, 0.0), 0.18, 1.35, 3.60, 16, false, false, vc_b, vc_t)
	ArchPrimitivesScript.add_cylinder(st_outer, Vector3(0.0, 0.20, 0.0), 0.30, 1.75, 2.20, 14, false, false, vc_b, vc_t)
	ArchPrimitivesScript.add_cylinder(st_core, Vector3(0.0, 0.0, 0.0), 0.10, 0.55, 3.90, 12, false, false, vc_b, vc_t)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_outer, MaterialLibraryScript.get_hologram_cyan(), null, true, 45.0)
	mesh = ArchPrimitivesScript.commit_surface(st_core, MaterialLibraryScript.get_cryo_ice(), mesh, true, 45.0)
	_mesh_cache[key] = mesh
	return mesh


static func _build_relay_mesh() -> ArrayMesh:
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_gold: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cyber: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Stepped armored base & angled cyber-kiosk pedestal
	ArchPrimitivesScript.add_tapered_prism(st_metal, Vector3(0.0, 0.0, 0.0), Vector2(0.92, 0.74), Vector2(0.76, 0.60), 0.24, _vc(0.55, 0.35, 0.0, 0.30), _vc(0.84, 0.16, 0.0, 0.30))
	ArchPrimitivesScript.add_tapered_prism(st_metal, Vector3(0.0, 0.24, -0.02), Vector2(0.70, 0.52), Vector2(0.64, 0.42), 1.06, _vc(0.62, 0.24, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
	# Keyboard/interface lectern shelf + upper canopy hood
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 1.02, 0.24), Vector3(0.66, 0.08, 0.28), _vc(0.70, 0.18, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35), 1.0, Basis(Vector3.RIGHT, deg_to_rad(18.0)))
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 1.78, -0.04), Vector3(0.76, 0.12, 0.48), _vc(0.72, 0.14, 0.0, 0.35), _vc(0.96, 0.06, 0.0, 0.35))
	# Side heatsink cooling ribs
	for sx: float in [-0.36, 0.36]:
		for ry: int in range(4):
			ArchPrimitivesScript.add_box(st_metal, Vector3(sx, 0.46 + float(ry) * 0.20, -0.02), Vector3(0.06, 0.08, 0.36), _vc(0.66, 0.20, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
	# Dual RF dipole antennas atop canopy
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(-0.24, 1.84, -0.14), 0.024, 0.012, 0.62, 8, true, true)
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.24, 1.84, -0.14), 0.020, 0.010, 0.46, 8, true, true)

	# Purdue Bronze-Gold trim rails & antenna collar
	for sx: float in [-0.35, 0.35]:
		ArchPrimitivesScript.add_box(st_gold, Vector3(sx, 1.42, 0.16), Vector3(0.055, 0.68, 0.07), _vc(0.76, 0.12, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
	ArchPrimitivesScript.add_box(st_gold, Vector3(0.0, 1.72, 0.18), Vector3(0.74, 0.055, 0.07), _vc(0.80, 0.10, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
	ArchPrimitivesScript.add_cylinder(st_gold, Vector3(-0.24, 2.40, -0.14), 0.045, 0.015, 0.09, 8, true, true)

	# Cyber-corrupted front core panel
	ArchPrimitivesScript.add_box(st_cyber, Vector3(0.0, 0.68, 0.21), Vector3(0.46, 0.56, 0.05), _vc(0.75, 0.10, 0.86, 0.45), _vc(0.98, 0.04, 0.94, 0.45))

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), null, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_gold, MaterialLibraryScript.get_bronze_gold_metal(), mesh, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_cyber, MaterialLibraryScript.get_cyber_corruption(0.75, 6.0), mesh, false)
	return mesh


static func _build_transformer_mesh() -> ArrayMesh:
	var st_conc: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_bronze: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cyber: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cryo: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Concrete substation pad
	ArchPrimitivesScript.add_tapered_prism(st_conc, Vector3(0.0, 0.0, 0.0), Vector2(1.74, 1.44), Vector2(1.62, 1.32), 0.28, _vc(0.58, 0.36, 0.0, 0.15), _vc(0.86, 0.18, 0.0, 0.15))

	# Main 13.8 kV armored steel tank + 8 side radiator fins
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 1.12, 0.0), Vector3(1.32, 1.68, 1.04), _vc(0.60, 0.26, 0.0, 0.35), _vc(0.92, 0.10, 0.0, 0.35))
	for sx: float in [-0.74, 0.74]:
		for fi: int in range(4):
			var fz: float = -0.36 + float(fi) * 0.24
			ArchPrimitivesScript.add_box(st_metal, Vector3(sx, 1.12, fz), Vector3(0.16, 1.38, 0.07), _vc(0.64, 0.22, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))
	# Front shunt junction housing
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 1.05, 0.58), Vector3(0.68, 0.74, 0.18), _vc(0.66, 0.20, 0.0, 0.35), _vc(0.95, 0.08, 0.0, 0.35))

	# 3 HV ribbed bronze/ceramic insulator bushings on roof (Y=1.96..2.52)
	for bx: float in [-0.42, 0.0, 0.42]:
		ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(bx, 1.96, -0.10), 0.11, 0.07, 0.54, 10, true, true)
		for sy: float in [2.06, 2.22, 2.38]:
			ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(bx, sy, -0.10), 0.15, 0.12, 0.06, 10, true, true)

	# Cyber-corrupted HV containment coils
	ArchPrimitivesScript.add_box(st_cyber, Vector3(0.0, 1.12, -0.54), Vector3(1.06, 1.24, 0.08), _vc(0.76, 0.12, 0.88, 0.45), _vc(1.0, 0.04, 0.96, 0.45))
	ArchPrimitivesScript.add_box(st_cyber, Vector3(0.0, 1.60, 0.54), Vector3(0.96, 0.22, 0.08), _vc(0.76, 0.12, 0.88, 0.45), _vc(1.0, 0.04, 0.96, 0.45))

	# Cryo-shunt cooling busbar along front face
	ArchPrimitivesScript.add_cylinder(st_cryo, Vector3(-0.46, 0.34, 0.56), 0.07, 0.07, 1.42, 10, true, true)
	ArchPrimitivesScript.add_cylinder(st_cryo, Vector3(0.46, 0.34, 0.56), 0.07, 0.07, 1.42, 10, true, true)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_conc, MaterialLibraryScript.get_sidewalk_concrete(), null, false)
	mesh = ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), mesh, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_bronze, MaterialLibraryScript.get_bronze_gold_metal(), mesh, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_cyber, MaterialLibraryScript.get_cyber_corruption(0.80, 6.5), mesh, false)
	mesh = ArchPrimitivesScript.commit_surface(st_cryo, MaterialLibraryScript.get_cryo_ice(), mesh, true, 42.0)
	return mesh


static func _build_ln2_valve_mesh() -> ArrayMesh:
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_brass: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cryo: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Bolted octagonal base flange & cryogenic manifold trunk
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 0.0, 0.0), 0.42, 0.36, 0.20, 10, true, true, _vc(0.58, 0.32, 0.0, 0.30), _vc(0.86, 0.14, 0.0, 0.30))
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 0.20, 0.0), 0.24, 0.22, 0.88, 12, true, true, _vc(0.64, 0.22, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))
	# Upper geyser nozzle crown
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 1.08, 0.0), 0.26, 0.18, 0.26, 12, true, true)

	# Arched brass feed pipe + spoked handwheel on +Z face
	ArchPrimitivesScript.add_cylinder(st_brass, Vector3(-0.24, 0.16, 0.0), 0.07, 0.07, 0.92, 10, true, true)
	ArchPrimitivesScript.add_cylinder(st_brass, Vector3(0.24, 0.16, 0.0), 0.07, 0.07, 0.92, 10, true, true)
	ArchPrimitivesScript.add_box(st_brass, Vector3(0.0, 1.06, 0.0), Vector3(0.56, 0.11, 0.12), _vc(0.78, 0.12, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
	# Valve stem & 6-spoke handwheel centered at (0, 0.88, 0.34)
	var wheel_basis := Basis(Vector3.RIGHT, deg_to_rad(90.0))
	ArchPrimitivesScript.add_cylinder(st_brass, Vector3(0.0, 0.88, 0.18), 0.05, 0.05, 0.22, 10, true, true, _vc(0.80, 0.10, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40), wheel_basis)
	ArchPrimitivesScript.add_cylinder(st_brass, Vector3(0.0, 0.88, 0.35), 0.24, 0.24, 0.05, 14, false, false, _vc(0.82, 0.10, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40), wheel_basis)
	for si: int in range(3):
		var rot_z := Basis(Vector3.FORWARD, float(si) * (PI / 3.0))
		ArchPrimitivesScript.add_box(st_brass, Vector3(0.0, 0.88, 0.37), Vector3(0.44, 0.045, 0.04), _vc(0.82, 0.10, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40), 1.0, rot_z)

	# Frosted -196C LN2 jacket & pressure cylinder
	ArchPrimitivesScript.add_cylinder(st_cryo, Vector3(0.0, 0.28, -0.24), 0.16, 0.16, 0.78, 12, true, true)
	ArchPrimitivesScript.add_cylinder(st_cryo, Vector3(0.0, 1.24, 0.0), 0.15, 0.22, 0.16, 12, true, true)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), null, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_brass, MaterialLibraryScript.get_bronze_gold_metal(), mesh, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_cryo, MaterialLibraryScript.get_cryo_ice(), mesh, true, 42.0)
	return mesh


static func _build_acoustic_box_mesh() -> ArrayMesh:
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_bronze: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cyber: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Chamfered WALC acoustic junction box housing + mounting flanges
	ArchPrimitivesScript.add_tapered_prism(st_metal, Vector3(0.0, 0.0, 0.0), Vector2(0.92, 0.62), Vector2(0.82, 0.54), 0.88, _vc(0.60, 0.25, 0.0, 0.35), _vc(0.92, 0.08, 0.0, 0.35))
	for sx: float in [-0.48, 0.48]:
		ArchPrimitivesScript.add_box(st_metal, Vector3(sx, 0.44, -0.20), Vector3(0.10, 0.76, 0.12), _vc(0.66, 0.20, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))

	# Dual flared bronze acoustic waveguide horns
	var horn_basis := Basis(Vector3.RIGHT, deg_to_rad(90.0))
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(-0.22, 0.54, 0.24), 0.08, 0.17, 0.22, 12, true, true, _vc(0.78, 0.12, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40), horn_basis)
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.22, 0.54, 0.24), 0.08, 0.17, 0.22, 12, true, true, _vc(0.78, 0.12, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40), horn_basis)

	# Cyber-corrupted ultrasonic louvers
	for ly: float in [0.16, 0.28, 0.76]:
		ArchPrimitivesScript.add_box(st_cyber, Vector3(0.0, ly, 0.29), Vector3(0.68, 0.07, 0.06), _vc(0.78, 0.10, 0.90, 0.45), _vc(1.0, 0.04, 0.96, 0.45))

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), null, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_bronze, MaterialLibraryScript.get_bronze_gold_metal(), mesh, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_cyber, MaterialLibraryScript.get_cyber_corruption(0.85, 7.0), mesh, false)
	return mesh


static func _build_anvil_nexus_mesh() -> ArrayMesh:
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cryo: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_bronze: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cyber: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_red: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cyan: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Monumental octagonal Anvil-X cryo-altar base
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 0.0, 0.0), 1.05, 0.88, 0.34, 8, true, true, _vc(0.56, 0.32, 0.0, 0.35), _vc(0.86, 0.14, 0.0, 0.35))
	ArchPrimitivesScript.add_cylinder(st_metal, Vector3(0.0, 0.34, 0.0), 0.76, 0.62, 0.86, 8, true, true, _vc(0.64, 0.20, 0.0, 0.35), _vc(0.95, 0.06, 0.0, 0.35))
	# Superconducting frosted cryo-collar & lectern slab
	ArchPrimitivesScript.add_cylinder(st_cryo, Vector3(0.0, 0.46, 0.0), 0.80, 0.74, 0.32, 8, true, true)
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 1.24, 0.26), Vector3(1.26, 0.14, 0.62), _vc(0.70, 0.14, 0.0, 0.35), _vc(0.96, 0.04, 0.0, 0.35), 1.0, Basis(Vector3.RIGHT, deg_to_rad(14.0)))

	# Central superconducting cyber-corruption core shaft
	ArchPrimitivesScript.add_cylinder(st_cyber, Vector3(0.0, 1.20, -0.06), 0.32, 0.26, 0.64, 12, true, true, _vc(0.84, 0.06, 0.90, 0.45), _vc(1.0, 0.02, 0.98, 0.45))

	# Dual bronze Ending Choice slot cradles: Left (Vance Shunt) & Right (Sable Dongle)
	ArchPrimitivesScript.add_box(st_bronze, Vector3(-0.42, 1.36, 0.32), Vector3(0.28, 0.18, 0.26), _vc(0.78, 0.10, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
	ArchPrimitivesScript.add_box(st_bronze, Vector3(0.42, 1.36, 0.32), Vector3(0.28, 0.18, 0.26), _vc(0.78, 0.10, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
	ArchPrimitivesScript.add_box(st_red, Vector3(-0.42, 1.48, 0.34), Vector3(0.16, 0.08, 0.14), _vc(0.95, 0.0, 0.0, 0.50), _vc(1.0, 0.0, 0.0, 0.50))
	ArchPrimitivesScript.add_box(st_cyan, Vector3(0.42, 1.48, 0.34), Vector3(0.16, 0.08, 0.14), _vc(0.95, 0.0, 0.0, 0.50), _vc(1.0, 0.0, 0.0, 0.50))

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), null, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_cryo, MaterialLibraryScript.get_cryo_ice(), mesh, true, 42.0)
	mesh = ArchPrimitivesScript.commit_surface(st_bronze, MaterialLibraryScript.get_bronze_gold_metal(), mesh, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_cyber, MaterialLibraryScript.get_cyber_corruption(0.90, 8.0), mesh, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_red, MaterialLibraryScript.get_emissive_accent(Color(1.0, 0.16, 0.16), 5.5), mesh, false)
	mesh = ArchPrimitivesScript.commit_surface(st_cyan, MaterialLibraryScript.get_emissive_accent(Color(0.12, 0.90, 1.0), 5.5), mesh, false)
	return mesh


static func _build_safehouse_mesh() -> ArrayMesh:
	var st_metal: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_bronze: SurfaceTool = ArchPrimitivesScript.begin_surface()
	var st_cryo: SurfaceTool = ArchPrimitivesScript.begin_surface()

	# Industrial Junction 4B steel workbench legs + tabletop + CRT oscilloscope hood
	for sx: float in [-0.70, 0.70]:
		for sz: float in [-0.30, 0.30]:
			ArchPrimitivesScript.add_box(st_metal, Vector3(sx, 0.42, sz), Vector3(0.10, 0.84, 0.10), _vc(0.58, 0.30, 0.0, 0.35), _vc(0.88, 0.14, 0.0, 0.35))
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 0.88, 0.0), Vector3(1.62, 0.10, 0.82), _vc(0.64, 0.22, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))
	ArchPrimitivesScript.add_box(st_metal, Vector3(0.0, 1.18, -0.14), Vector3(0.76, 0.50, 0.42), _vc(0.66, 0.18, 0.0, 0.35), _vc(0.94, 0.08, 0.0, 0.35))

	# Copper/bronze Faraday shielding rails & grounding coil
	ArchPrimitivesScript.add_box(st_bronze, Vector3(0.0, 1.46, -0.14), Vector3(1.56, 0.06, 0.06), _vc(0.80, 0.12, 0.0, 0.40), _vc(1.0, 0.04, 0.0, 0.40))
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(-0.62, 0.93, -0.22), 0.09, 0.09, 0.52, 10, true, true)
	ArchPrimitivesScript.add_cylinder(st_bronze, Vector3(0.62, 0.93, -0.22), 0.09, 0.09, 0.52, 10, true, true)

	# Twin cryo-cell recharging docks on bench wings
	ArchPrimitivesScript.add_cylinder(st_cryo, Vector3(-0.56, 0.93, 0.18), 0.10, 0.09, 0.28, 10, true, true)
	ArchPrimitivesScript.add_cylinder(st_cryo, Vector3(0.56, 0.93, 0.18), 0.10, 0.09, 0.28, 10, true, true)

	var mesh: ArrayMesh = ArchPrimitivesScript.commit_surface(st_metal, MaterialLibraryScript.get_dark_metal(), null, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_bronze, MaterialLibraryScript.get_bronze_gold_metal(), mesh, true, 38.0)
	mesh = ArchPrimitivesScript.commit_surface(st_cryo, MaterialLibraryScript.get_cryo_ice(), mesh, true, 42.0)
	return mesh


# ==============================================================================
# Autoload & Reflection Helpers (100% Dynamic — Zero Cross-Track Preloads)
# ==============================================================================

func _event_bus() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus")


func _game_state() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState")


func _mission_manager() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/MissionManager")


func _campus_director() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/CampusDirector")


func _audio_synth() -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/AudioSynthesizer")


func _play_sfx(patch_id: StringName) -> void:
	var synth: Node = _audio_synth()
	if synth == null:
		return
	var pos: Vector3 = _safe_world_pos()
	if synth.has_method(&"play_sfx_3d"):
		synth.call(&"play_sfx_3d", patch_id, pos, 0.0, 1.0)
	elif synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id, pos)


func _safe_world_pos() -> Vector3:
	var p: Vector3 = global_position if is_inside_tree() else position
	return p if p.is_finite() else Vector3.ZERO


static func _extract_actor_node(actor: Variant) -> Node:
	if typeof(actor) == TYPE_OBJECT and is_instance_valid(actor) and actor is Node:
		return actor as Node
	return null


static func _get_method_arg_count(obj: Object, method_name: StringName) -> int:
	var target_str: String = String(method_name)
	for m: Dictionary in obj.get_method_list():
		if str(m.get("name", "")) == target_str:
			var args_var: Variant = m.get("args", [])
			if args_var is Array:
				return (args_var as Array).size()
	return 0


static func _get_first_arg_type(obj: Object, method_name: StringName) -> int:
	var target_str: String = String(method_name)
	for m: Dictionary in obj.get_method_list():
		if str(m.get("name", "")) == target_str:
			var args_var: Variant = m.get("args", [])
			if args_var is Array and not (args_var as Array).is_empty():
				var first_var: Variant = (args_var as Array)[0]
				if first_var is Dictionary:
					return int((first_var as Dictionary).get("type", TYPE_INT))
	return TYPE_INT
