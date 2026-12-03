class_name StoryAllyNPC
extends StaticBody3D
## Interactive 3D Human Story & Campus Resistance Ally NPC (Milestone M_CONTENT_NPCS).
## Supports all 5 canonical/ambient cast members:
##   - Dr. Elena Vance (&"elena_vance", Junction 4B Tunnel Hub, Major)
##   - Marcus "Torque" Kowski (&"torque_kowski", East Motor Pool, Major)
##   - Sable / GHOST-OF-WALC (&"sable_dj", Union North Plaza, Major)
##   - BHEE Lab TA (&"bhee_ta", East Lab Courtyard, Ambient)
##   - WALC Study Scout (&"walc_scout", South Reading Forecourt, Ambient)
##
## Features:
## - PhysicsLayers.WORLD_STATIC | PhysicsLayers.INTERACT_HACK (0x01 | 0x80) body +
##   PhysicsLayers.configure_interactable(InteractArea) sphere (r=2.6m), 0 shadow lights.
## - Mandatory CyberDeck friendly immunity: apply_quickhack() -> false.
## - Articulated pivot animation (TorsoPivot, HeadPivot, ArmLPivot, ArmRPivot):
##   idle breathing, smooth 10m Maya head/torso look-tracking, speaking wave gestures.
## - Mission-reactive canonical dialogue (M01-M06 + Endings A/B + Free-Roam) and
##   authentic ally services (Safehouse Re-Sync, Field Tune-Up, Garage, Minigames).

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")

const ALLY_ELENA: StringName = &"elena_vance"
const ALLY_TORQUE: StringName = &"torque_kowski"
const ALLY_SABLE: StringName = &"sable_dj"
const ALLY_BHEE_TA: StringName = &"bhee_ta"
const ALLY_WALC_SCOUT: StringName = &"walc_scout"

const KEY_HINT_INTERACT: String = "[E]"
const SERVICE_COOLDOWN_SEC: float = 20.0
const LOOK_TRACK_RADIUS_DEFAULT: float = 10.0
const LABEL_FADE_START_M: float = 9.0
const LABEL_FADE_END_M: float = 14.0
const VISIBILITY_SURFACE_M: float = 85.0
const VISIBILITY_UNDERGROUND_M: float = 30.0

const BREATH_FREQ_HZ: float = 0.27
const BREATH_BOB_AMPLITUDE_M: float = 0.0065
const BREATH_CHEST_LIFT_RAD: float = deg_to_rad(1.1)
const HEAD_MAX_YAW_RAD: float = deg_to_rad(50.0)
const HEAD_MAX_PITCH_RAD: float = deg_to_rad(12.0)
const TORSO_MAX_YAW_RAD: float = deg_to_rad(22.0)
const LOOK_BACK_RELAX_RAD: float = deg_to_rad(132.0)

const IDLE_ARM_R_PITCH_RAD: float = deg_to_rad(5.0)
const IDLE_ARM_R_ROLL_RAD: float = deg_to_rad(0.8)
const IDLE_ARM_R_YAW_RAD: float = deg_to_rad(2.2)
const IDLE_ARM_L_PITCH_RAD: float = deg_to_rad(3.2)
const IDLE_ARM_L_ROLL_RAD: float = -deg_to_rad(0.7)
const IDLE_ARM_L_YAW_RAD: float = -deg_to_rad(1.6)

const TALK_GESTURE_DEFAULT_SEC: float = 3.2
const TALK_GESTURE_MAX_SEC: float = 7.5

const MODEL_CONTAINER_NAME: String = "AllyVisualModel"

@export var ally_id: StringName = ALLY_ELENA
@export var asset_id: StringName = &"npc_elena_vance"
@export var display_name: String = "Dr. Elena Vance"
@export var map_tag: String = "V"
@export var marker_color: Color = Color(0.29, 0.86, 0.62, 1.0)
@export var is_major_ally: bool = true
@export var is_underground: bool = false
@export var look_track_radius: float = LOOK_TRACK_RADIUS_DEFAULT

## Minimap / cross-track convenience properties
var npc_label: String:
	get:
		return display_name.to_upper()
var world_position: Vector3:
	get:
		if is_inside_tree():
			return global_position
		return position

@onready var _interact_area: Area3D = get_node_or_null("InteractArea") as Area3D
@onready var _visual_mount: Node3D = get_node_or_null("VisualMount") as Node3D
@onready var _overhead_name: Label3D = get_node_or_null("OverheadName") as Label3D

var _visual_model: Node3D = null
var _torso_pivot: Node3D = null
var _head_pivot: Node3D = null
var _arm_l_pivot: Node3D = null
var _arm_r_pivot: Node3D = null

var _torso_rest_pos: Vector3 = Vector3.ZERO
var _torso_rest_rot: Vector3 = Vector3.ZERO
var _head_rest_rot: Vector3 = Vector3.ZERO
var _arm_l_rest_rot: Vector3 = Vector3.ZERO
var _arm_r_rest_rot: Vector3 = Vector3.ZERO

var _idle_phase: float = 0.0
var _talk_gesture_timer: float = 0.0
var _talk_gesture_elapsed: float = 0.0
var _gesture_phase: float = 0.65
var _service_cooldown_remaining: float = 0.0
var _interaction_count: int = 0
var _dialogue_cursor: int = 0

var _current_torso_yaw: float = 0.0
var _current_head_yaw: float = 0.0
var _current_head_pitch: float = 0.0
var _current_arm_r_pitch: float = IDLE_ARM_R_PITCH_RAD
var _current_arm_r_roll: float = IDLE_ARM_R_ROLL_RAD
var _current_arm_r_yaw: float = IDLE_ARM_R_YAW_RAD
var _current_arm_l_pitch: float = IDLE_ARM_L_PITCH_RAD
var _current_arm_l_roll: float = IDLE_ARM_L_ROLL_RAD
var _current_arm_l_yaw: float = IDLE_ARM_L_YAW_RAD

var _cached_player: Node3D = null


# ==============================================================================
# Lifecycle & Configuration
# ==============================================================================

func configure_ally(spec: Dictionary) -> void:
	if spec.has("ally_id"):
		ally_id = spec["ally_id"] as StringName
	if spec.has("asset_id"):
		asset_id = spec["asset_id"] as StringName
	if spec.has("display_name"):
		display_name = String(spec["display_name"])
	if spec.has("map_tag"):
		map_tag = String(spec["map_tag"])
	if spec.has("marker_color") and spec["marker_color"] is Color:
		marker_color = spec["marker_color"] as Color
	if spec.has("is_major_ally"):
		is_major_ally = bool(spec["is_major_ally"])
	if spec.has("is_underground"):
		is_underground = bool(spec["is_underground"])
	if is_node_ready():
		_remount_character_visual()
		_configure_overhead_label()
		_refresh_prompt_meta()


func _ready() -> void:
	for grp: StringName in [&"interactable", &"story_ally_npc"]:
		if not is_in_group(grp):
			add_to_group(grp)

	# Desynchronize idle breathing phase per NPC
	_idle_phase = float(abs(String(ally_id).hash()) % 628) * 0.01

	_configure_physics()
	_mount_character_visual()
	_apply_visual_hygiene(_visual_mount)
	_apply_current_arm_pose()
	_configure_overhead_label()
	_refresh_prompt_meta()


func _exit_tree() -> void:
	_cached_player = null


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	if _service_cooldown_remaining > 0.0:
		_service_cooldown_remaining = maxf(0.0, _service_cooldown_remaining - delta)

	var dt: float = minf(delta, 0.1)
	if _talk_gesture_timer > 0.0:
		_talk_gesture_timer = maxf(0.0, _talk_gesture_timer - dt)
		_talk_gesture_elapsed += dt
	else:
		_talk_gesture_elapsed = 0.0

	_update_character_animation(dt)
	_update_overhead_label_fade()


# ==============================================================================
# Public Interaction, CyberDeck Immunity & Minimap Helper Contracts
# ==============================================================================

func can_interact(_actor: Variant = null) -> bool:
	return true


func get_interaction_key_hint() -> String:
	return KEY_HINT_INTERACT


func get_interaction_prompt() -> String:
	match ally_id:
		ALLY_ELENA:
			return "Talk to Dr. Elena Vance"
		ALLY_TORQUE:
			return "Talk to Torque Kowski"
		ALLY_SABLE:
			return "Talk to Sable (99.9 FM)"
		ALLY_BHEE_TA:
			return "Chat with BHEE Lab TA"
		ALLY_WALC_SCOUT:
			return "Chat with WALC Study Scout"
		_:
			return "Talk to %s" % display_name


## Mandatory CyberDeck friendly immunity: prevents CyberDeckAbility quickhack fallback.
func apply_quickhack(
	_hack_id: StringName,
	_source: Variant = null,
	_params: Dictionary = {}
) -> bool:
	return false


func interact(actor: Node = null) -> bool:
	_interaction_count += 1

	var gs: Node = _get_autoload(&"GameState")
	if gs != null and gs.has_method(&"record_npc_interaction"):
		gs.call(&"record_npc_interaction", ally_id)

	var bus: Node = _get_autoload(&"EventBus")
	if bus != null and bus.has_signal(&"npc_interaction_started"):
		bus.emit_signal(&"npc_interaction_started", ally_id, display_name)

	var line: String = _select_mission_reactive_line()
	_broadcast_dialogue(line, 6.5)
	_start_talk_gesture(TALK_GESTURE_DEFAULT_SEC)
	_play_sfx(&"sfx_ui_click", -6.0, 1.02)

	if is_major_ally:
		var hud: Node = _resolve_hud()
		if hud != null and hud.has_method(&"open_npc_modal"):
			var npc_data: Dictionary = build_modal_data(actor, line)
			hud.call(&"open_npc_modal", npc_data)

	return true


func get_ally_id() -> StringName:
	return ally_id


func get_display_name() -> String:
	return display_name


func get_map_tag() -> String:
	return map_tag


func get_marker_color() -> Color:
	return marker_color


func is_major_ally_npc() -> bool:
	return is_major_ally


func is_underground_npc() -> bool:
	return is_underground or world_position.y < -5.0


func get_minimap_world_position() -> Vector3:
	return world_position


func get_world_position() -> Vector3:
	return world_position


func get_interaction_count() -> int:
	return _interaction_count


func get_service_cooldown_remaining() -> float:
	return maxf(0.0, _service_cooldown_remaining)


func is_service_ready() -> bool:
	return _service_cooldown_remaining <= 0.0


func get_articulated_pivots() -> Dictionary:
	return {
		"torso": _torso_pivot if is_instance_valid(_torso_pivot) else null,
		"head": _head_pivot if is_instance_valid(_head_pivot) else null,
		"arm_l": _arm_l_pivot if is_instance_valid(_arm_l_pivot) else null,
		"arm_r": _arm_r_pivot if is_instance_valid(_arm_r_pivot) else null,
	}


func face_world_position_immediate(target_pos: Vector3) -> void:
	if not target_pos.is_finite():
		return
	var origin: Vector3 = world_position
	if not origin.is_finite():
		return
	var dx: float = target_pos.x - origin.x
	var dz: float = target_pos.z - origin.z
	var horiz_sq: float = dx * dx + dz * dz
	if horiz_sq <= 1e-6:
		return

	var target_yaw: float = atan2(-dx, -dz)
	if is_finite(target_yaw):
		rotation = Vector3(0.0, target_yaw, 0.0)

	var horiz_dist: float = sqrt(horiz_sq)
	var eye_y: float = origin.y + _get_character_eye_height()
	var target_pitch: float = clampf(
		atan2(target_pos.y - eye_y, horiz_dist),
		-HEAD_MAX_PITCH_RAD,
		HEAD_MAX_PITCH_RAD
	)
	_current_torso_yaw = 0.0
	_current_head_yaw = 0.0
	_current_head_pitch = target_pitch if is_finite(target_pitch) else 0.0

	if _torso_pivot != null and is_instance_valid(_torso_pivot):
		_torso_pivot.position = _torso_rest_pos
		_torso_pivot.rotation = _torso_rest_rot
	if _head_pivot != null and is_instance_valid(_head_pivot):
		_head_pivot.rotation = Vector3(
			_head_rest_rot.x + _current_head_pitch,
			_head_rest_rot.y,
			_head_rest_rot.z
		)


# ==============================================================================
# Major Ally Service Modal Payload & Service Implementations
# ==============================================================================

func build_modal_data(actor: Node = null, current_line: String = "") -> Dictionary:
	var spoken: String = current_line if not current_line.is_empty() else _select_mission_reactive_line(false)
	var actions: Array[Dictionary] = _build_ally_actions(actor)
	var role_sub: String = _get_role_subtitle()
	return {
		"npc_id": ally_id,
		"ally_id": ally_id,
		"display_name": display_name,
		"speaker_name": _get_speaker_name(),
		"role": role_sub,
		"role_tag": role_sub,
		"subtitle": role_sub,
		"badge_tag": map_tag if not map_tag.is_empty() else "A",
		"map_tag": map_tag,
		"location": _get_location_subtitle(),
		"accent_color": marker_color,
		"dialogue": spoken,
		"line": spoken,
		"greeting": spoken,
		"npc_ref": self,
		"actor": actor,
		"actions": actions,
		"services": actions,
	}


func _build_ally_actions(actor: Node) -> Array[Dictionary]:
	var cd_ceil: int = ceili(_service_cooldown_remaining)
	var ready: bool = cd_ceil <= 0
	var actions: Array[Dictionary] = []

	match ally_id:
		ALLY_ELENA:
			actions = [
				{
					"id": &"tactical_intel",
					"label": "Tactical Stealth & Hacking Intel",
					"description": "Receive mission-reactive guidance on Panopticon blind spots and RF stealth.",
					"enabled": true,
					"disabled": false,
					"cooldown_sec": 0,
					"close_before_callback": false,
					"close_on_invoke": false,
					"callback": Callable(self, &"_modal_intel_briefing").bind(actor),
				},
				{
					"id": &"safehouse_resync",
					"label": "Safehouse Re-Sync (Max Cyber-RAM & Armor)" if ready else ("Safehouse Re-Sync (Ready in %ds)" % cd_ceil),
					"description": "Restore Cyber-RAM and Armor to full capacity on Junction 4B Faraday bus.",
					"enabled": ready,
					"disabled": not ready,
					"disabled_reason": "Safehouse capacitors recharging (%ds remaining)." % cd_ceil,
					"cooldown_sec": cd_ceil,
					"close_before_callback": false,
					"close_on_invoke": false,
					"callback": Callable(self, &"perform_safehouse_resync").bind(actor),
				},
				{
					"id": &"launch_boilerkey_breach",
					"label": "Launch BoilerKey 2FA Breach",
					"description": "Run a hex-matrix Duo-token breach simulation for Grit & +50% Cyber-RAM regen.",
					"enabled": true,
					"disabled": false,
					"cooldown_sec": 0,
					"close_before_callback": true,
					"close_on_invoke": true,
					"callback": Callable(self, &"launch_minigame_service").bind(&"boilerkey_breach", {"tier": 2, "source_npc": ALLY_ELENA}),
				},
			]
		ALLY_TORQUE:
			actions = [
				{
					"id": &"motor_pool_intel",
					"label": "Motor Pool Intel & Banter",
					"description": "Catch up on Locomotive VII, campus chassis durability, and shop updates.",
					"enabled": true,
					"disabled": false,
					"cooldown_sec": 0,
					"close_before_callback": false,
					"close_on_invoke": false,
					"callback": Callable(self, &"_modal_intel_briefing").bind(actor),
				},
				{
					"id": &"field_tune_up",
					"label": "Field Tune-Up (Repair Ride + Refill Ammo & EMP)" if ready else ("Field Tune-Up (Ready in %ds)" % cd_ceil),
					"description": "Repair your nearest/active vehicle and top off weapon reserves & grenades.",
					"enabled": ready,
					"disabled": not ready,
					"disabled_reason": "Shop welders cooling down (%ds remaining)." % cd_ceil,
					"cooldown_sec": cd_ceil,
					"close_before_callback": false,
					"close_on_invoke": false,
					"callback": Callable(self, &"perform_field_tune_up").bind(actor),
				},
				{
					"id": &"open_garage",
					"label": "Open Garage & Upgrades",
					"description": "Access vehicle repairs, summoning, and BIDC Grit Token chassis upgrades.",
					"enabled": true,
					"disabled": false,
					"cooldown_sec": 0,
					"close_before_callback": true,
					"close_on_invoke": true,
					"callback": Callable(self, &"open_garage_upgrades"),
				},
				{
					"id": &"launch_target_gallery",
					"label": "Launch Knoy/BIDC Railgun Target Gallery",
					"description": "Step up to the 30-second live-fire target range for medals & Grit payouts.",
					"enabled": true,
					"disabled": false,
					"cooldown_sec": 0,
					"close_before_callback": true,
					"close_on_invoke": true,
					"callback": Callable(self, &"launch_railgun_target_gallery").bind(actor),
				},
			]
		ALLY_SABLE:
			actions = [
				{
					"id": &"radio_dispatch",
					"label": "99.9 FM Side-Op & Lore Dispatch",
					"description": "Get live Radio Free Chauncey intel and campus side-activity chatter.",
					"enabled": true,
					"disabled": false,
					"cooldown_sec": 0,
					"close_before_callback": false,
					"close_on_invoke": false,
					"callback": Callable(self, &"_modal_intel_briefing").bind(actor),
				},
				{
					"id": &"launch_boilermaker_trivia",
					"label": "Launch 99.9 FM Boilermaker Trivia",
					"description": "Play Sable's rapid-fire Purdue & Boilermaker lore quiz for streak Grit prizes.",
					"enabled": true,
					"disabled": false,
					"cooldown_sec": 0,
					"close_before_callback": true,
					"close_on_invoke": true,
					"callback": Callable(self, &"launch_minigame_service").bind(&"boilermaker_trivia", {"source_npc": ALLY_SABLE}),
				},
				{
					"id": &"launch_boilerkey_breach",
					"label": "Launch BoilerKey 2FA Breach",
					"description": "Crack PAL-9000 Duo handshakes for Grit & +50% Cyber-RAM regen boost.",
					"enabled": true,
					"disabled": false,
					"cooldown_sec": 0,
					"close_before_callback": true,
					"close_on_invoke": true,
					"callback": Callable(self, &"launch_minigame_service").bind(&"boilerkey_breach", {"tier": 1, "source_npc": ALLY_SABLE}),
				},
			]
		_:
			return []

	var campaign_action: Dictionary = _build_campaign_mission_action()
	if not campaign_action.is_empty():
		# StoryAllyModal displays up to 4 actions; keep indices [0] and [1] untouched and place
		# the contextual campaign mission launch/advance action strictly at the END.
		if actions.size() >= 4:
			actions[actions.size() - 1] = campaign_action
		else:
			actions.append(campaign_action)
	return actions


func _build_campaign_mission_action() -> Dictionary:
	var mm: Node = _get_autoload(&"MissionManager")
	if mm == null or not is_instance_valid(mm):
		return {}
	if not mm.has_method(&"get_current_mission_id") or not mm.has_method(&"is_mission_unlocked") or not mm.has_method(&"is_mission_completed"):
		return {}

	var active_mid: StringName = StringName(str(mm.call(&"get_current_mission_id")))
	var active_step_idx: int = int(mm.call(&"get_current_objective_index")) if mm.has_method(&"get_current_objective_index") else 0

	match ally_id:
		ALLY_SABLE:
			if active_mid == SchemasScript.MISSION_M02 and active_step_idx == 0:
				return {
					"id": &"boost_sable_repeater",
					"label": "Boost 99.9 FM Repeater Uplink (Advance M02)",
					"description": "Splice your BoilerBreaker directly into Sable's PMU repeater dish and launch Radio Free Chauncey.",
					"enabled": true,
					"disabled": false,
					"cooldown_sec": 0,
					"close_before_callback": true,
					"close_on_invoke": true,
					"callback": Callable(self, &"boost_sable_repeater_service"),
				}
			if active_mid == &"" and bool(mm.call(&"is_mission_unlocked", SchemasScript.MISSION_M02)) and not bool(mm.call(&"is_mission_completed", SchemasScript.MISSION_M02)):
				return {
					"id": &"launch_campaign_m02",
					"label": "Begin Mission 02 · Ghost on 99.9 FM",
					"description": "Splice the Union spire repeater and hijack a PUPD Interceptor EV off State Street.",
					"enabled": true,
					"disabled": false,
					"cooldown_sec": 0,
					"close_before_callback": true,
					"close_on_invoke": true,
					"callback": Callable(self, &"launch_campaign_mission_service").bind(SchemasScript.MISSION_M02),
				}
		ALLY_ELENA:
			if active_mid == &"":
				if bool(mm.call(&"is_mission_unlocked", SchemasScript.MISSION_M03)) and not bool(mm.call(&"is_mission_completed", SchemasScript.MISSION_M03)):
					return {
						"id": &"launch_campaign_m03",
						"label": "Begin Mission 03 · Silent Study at WALC",
						"description": "Infiltrate WALC Reading Room, silence the acoustic grid, and extract the alignment weights.",
						"enabled": true,
						"disabled": false,
						"cooldown_sec": 0,
						"close_before_callback": true,
						"close_on_invoke": true,
						"callback": Callable(self, &"launch_campaign_mission_service").bind(SchemasScript.MISSION_M03),
					}
				if bool(mm.call(&"is_mission_unlocked", SchemasScript.MISSION_M06)) and not bool(mm.call(&"is_mission_completed", SchemasScript.MISSION_M06)):
					return {
						"id": &"launch_campaign_m06",
						"label": "Begin Mission 06 · Under the Bell Tower",
						"description": "Storm Bell Tower Plaza, drop the phased-array shield, and descend into Anvil-X.",
						"enabled": true,
						"disabled": false,
						"cooldown_sec": 0,
						"close_before_callback": true,
						"close_on_invoke": true,
						"callback": Callable(self, &"launch_campaign_mission_service").bind(SchemasScript.MISSION_M06),
					}
		ALLY_TORQUE:
			if active_mid == &"":
				if bool(mm.call(&"is_mission_unlocked", SchemasScript.MISSION_M04)) and not bool(mm.call(&"is_mission_completed", SchemasScript.MISSION_M04)):
					return {
						"id": &"launch_campaign_m04",
						"label": "Begin Mission 04 · Midnight Fountain Run",
						"description": "Sabotage the Engineering Fountain cryo-pylons and test the Lorentz Railgun against PETE-OMEGA.",
						"enabled": true,
						"disabled": false,
						"cooldown_sec": 0,
						"close_before_callback": true,
						"close_on_invoke": true,
						"callback": Callable(self, &"launch_campaign_mission_service").bind(SchemasScript.MISSION_M04),
					}
				if bool(mm.call(&"is_mission_unlocked", SchemasScript.MISSION_M05)) and not bool(mm.call(&"is_mission_completed", SchemasScript.MISSION_M05)):
					return {
						"id": &"launch_campaign_m05",
						"label": "Begin Mission 05 · Zero-Day at Lawson",
						"description": "Defend the Lawson transformers through the siege and hijack Locomotive-VII.",
						"enabled": true,
						"disabled": false,
						"cooldown_sec": 0,
						"close_before_callback": true,
						"close_on_invoke": true,
						"callback": Callable(self, &"launch_campaign_mission_service").bind(SchemasScript.MISSION_M05),
					}
	return {}


func launch_campaign_mission_service(mission_id: StringName) -> bool:
	var mm: Node = _get_autoload(&"MissionManager")
	if mm == null or not is_instance_valid(mm) or not mm.has_method(&"start_mission"):
		return false
	var started: bool = bool(mm.call(&"start_mission", mission_id))
	if started:
		_play_sfx(&"sfx_brightspace_chime", -3.0, 1.04)
		_start_talk_gesture(TALK_GESTURE_DEFAULT_SEC)
	return started


func boost_sable_repeater_service() -> bool:
	var mm: Node = _get_autoload(&"MissionManager")
	if mm == null or not is_instance_valid(mm) or not mm.has_method(&"advance_objective"):
		return false
	var ok: bool = bool(mm.call(&"advance_objective", {
		"event": &"sable_repeater_hacked",
		"source_npc": ALLY_SABLE,
	}))
	if ok:
		_play_sfx(&"sfx_brightspace_chime", -2.5, 1.08)
		_start_talk_gesture(TALK_GESTURE_DEFAULT_SEC)
	return ok


func _modal_intel_briefing(actor: Node = null) -> Dictionary:
	var line: String = perform_intel_briefing(actor)
	return {
		"ok": true,
		"dialogue": line,
		"message": "INTEL SYNCED · UPDATED TACTICAL BRIEFING",
	}


func perform_intel_briefing(_actor: Node = null) -> String:
	var line: String = _select_mission_reactive_line(true)
	_broadcast_dialogue(line, 6.5)
	_start_talk_gesture(TALK_GESTURE_DEFAULT_SEC)
	_play_sfx(&"sfx_audio_log", -5.0, 1.0)
	return line


func perform_safehouse_resync(actor: Node = null) -> Dictionary:
	if _service_cooldown_remaining > 0.0:
		_play_sfx(&"hack_error", -4.0, 1.0)
		var rem: int = ceili(_service_cooldown_remaining)
		return {
			"ok": false,
			"success": false,
			"cooldown_remaining": rem,
			"message": "SAFEHOUSE RE-SYNC RECHARGING (%ds)" % rem,
		}

	_service_cooldown_remaining = SERVICE_COOLDOWN_SEC
	var gs: Node = _get_autoload(&"GameState")
	var bus: Node = _get_autoload(&"EventBus")
	var ram_restored: float = 0.0
	var armor_restored: float = 0.0

	if gs != null:
		var max_ram: float = float(gs.get("max_cyber_ram")) if ("max_cyber_ram" in gs) else 8.0
		var cur_ram: float = float(gs.get("cyber_ram")) if ("cyber_ram" in gs) else 0.0
		if not is_finite(max_ram) or max_ram <= 0.0:
			max_ram = 8.0
		if not is_finite(cur_ram) or cur_ram < 0.0:
			cur_ram = 0.0
		ram_restored = maxf(0.0, max_ram - cur_ram)
		if gs.has_method(&"restore_cyber_ram"):
			gs.call(&"restore_cyber_ram", max_ram)
		elif "cyber_ram" in gs:
			gs.set("cyber_ram", max_ram)
			if bus != null and bus.has_signal(&"cyber_ram_changed"):
				bus.emit_signal(&"cyber_ram_changed", max_ram, max_ram)

		var max_armor: float = float(gs.get("max_armor")) if ("max_armor" in gs) else 100.0
		var cur_armor: float = float(gs.get("armor")) if ("armor" in gs) else 0.0
		if not is_finite(max_armor) or max_armor <= 0.0:
			max_armor = 100.0
		if not is_finite(cur_armor) or cur_armor < 0.0:
			cur_armor = 0.0
		armor_restored = maxf(0.0, max_armor - cur_armor)
		if gs.has_method(&"heal_player"):
			gs.call(&"heal_player", 0.0, max_armor)
		elif "armor" in gs:
			gs.set("armor", max_armor)
			if bus != null and bus.has_signal(&"player_health_changed"):
				var cur_hp: float = float(gs.get("hp")) if ("hp" in gs) else 100.0
				var max_hp: float = float(gs.get("max_hp")) if ("max_hp" in gs) else 100.0
				bus.emit_signal(&"player_health_changed", cur_hp, max_hp, max_armor)

		var p_node: Node3D = _resolve_actor_player(actor)
		if p_node != null and "_local_armor" in p_node and "armor" in gs:
			var synced_a: float = float(gs.get("armor"))
			if is_finite(synced_a):
				p_node.set("_local_armor", synced_a)

	var dlg_line: String = "Faraday capacitors synced, Maya — your Cyber-RAM and Armor plates are back at 100%. Stay off the Panopticon sweeps."
	_play_sfx(&"sfx_brightspace_chime", -3.0, 1.06)
	_start_talk_gesture(TALK_GESTURE_DEFAULT_SEC)
	_broadcast_dialogue(dlg_line, 5.5)
	return {
		"ok": true,
		"success": true,
		"ram_restored": ram_restored,
		"armor_restored": armor_restored,
		"dialogue": dlg_line,
		"message": "RE-SYNC COMPLETE · CYBER-RAM & ARMOR RESTORED TO 100%",
	}


func perform_field_tune_up(actor: Node = null) -> Dictionary:
	if _service_cooldown_remaining > 0.0:
		_play_sfx(&"hack_error", -4.0, 1.0)
		var rem: int = ceili(_service_cooldown_remaining)
		return {
			"ok": false,
			"success": false,
			"cooldown_remaining": rem,
			"message": "FIELD TUNE-UP COOLING DOWN (%ds)" % rem,
		}

	_service_cooldown_remaining = SERVICE_COOLDOWN_SEC
	var vehicle_repaired: bool = _repair_nearest_or_active_vehicle(actor)
	var gs: Node = _get_autoload(&"GameState")
	var bus: Node = _get_autoload(&"EventBus")
	var weapons_refilled: int = 0

	if gs != null:
		var weapon_specs: Dictionary = SchemasScript.get_default_weapon_specs()
		var unlocked_list: Array = []
		if "unlocked_weapons" in gs and gs.get("unlocked_weapons") is Array:
			unlocked_list = gs.get("unlocked_weapons") as Array
		if unlocked_list.is_empty():
			unlocked_list = [SchemasScript.WEAPON_COIL_NAILER]

		var active_wid: StringName = SchemasScript.WEAPON_COIL_NAILER
		if "active_weapon_id" in gs and gs.get("active_weapon_id") is StringName:
			active_wid = gs.get("active_weapon_id") as StringName

		for wid_var: Variant in unlocked_list:
			var wid: StringName = wid_var as StringName if (wid_var is StringName) else StringName(str(wid_var))
			if not weapon_specs.has(wid):
				continue
			var spec: SchemasScript.WeaponSpec = weapon_specs[wid] as SchemasScript.WeaponSpec
			if spec == null:
				continue
			if gs.has_method(&"set_weapon_ammo"):
				gs.call(&"set_weapon_ammo", wid, spec.mag_size, spec.max_reserve)
				weapons_refilled += 1
			if wid == active_wid and bus != null and bus.has_signal(&"weapon_switched"):
				bus.emit_signal(&"weapon_switched", wid, spec.mag_size, spec.max_reserve)

		if "grenade_count" in gs and "max_grenade_count" in gs:
			var max_g: int = maxi(1, int(gs.get("max_grenade_count")))
			gs.set("grenade_count", clampi(max_g, 0, max_g))

	var ride_note: String = "Chassis patched to 100% and " if vehicle_repaired else ""
	var dlg_line: String = "%sall capacitor mags & EMP grenades topped off, Sparky! Go bend some autonomous steel!" % ride_note
	_play_sfx(&"sfx_mission_complete", -3.0, 1.04)
	_start_talk_gesture(TALK_GESTURE_DEFAULT_SEC)
	_broadcast_dialogue(dlg_line, 5.5)
	return {
		"ok": true,
		"success": true,
		"vehicle_repaired": vehicle_repaired,
		"weapons_refilled": weapons_refilled,
		"dialogue": dlg_line,
		"message": "FIELD TUNE-UP COMPLETE · %sAMMO & EMP REFILLED" % ("RIDE REPAIRED + " if vehicle_repaired else ""),
	}


func open_garage_upgrades() -> bool:
	var hud: Node = _resolve_hud()
	if hud != null and hud.has_method(&"get_menus_overlay"):
		var menus: Variant = hud.call(&"get_menus_overlay")
		if is_instance_valid(menus) and menus is Node and (menus as Node).has_method(&"open_garage"):
			(menus as Node).call(&"open_garage")
			return true
	var mw: Node = _resolve_main_world()
	if mw != null and mw.has_method(&"get_garage"):
		var garage: Variant = mw.call(&"get_garage")
		if is_instance_valid(garage) and garage is Node and (garage as Node).has_method(&"open_garage_ui"):
			(garage as Node).call(&"open_garage_ui", &"")
			return true
	return false


func launch_railgun_target_gallery(actor: Node = null) -> bool:
	if not is_inside_tree():
		return false
	var tree: SceneTree = get_tree()
	if tree == null:
		return false
	var gallery: Node = tree.get_first_node_in_group(&"target_gallery_minigame")
	if gallery != null and is_instance_valid(gallery) and gallery.has_method(&"start_session"):
		var p_node: Node3D = _resolve_actor_player(actor)
		return bool(gallery.call(&"start_session", p_node, true))
	return false


func launch_minigame_service(minigame_id: StringName, config: Dictionary = {}) -> bool:
	var hud: Node = _resolve_hud()
	if hud != null and hud.has_method(&"open_minigame"):
		var opened: Variant = hud.call(&"open_minigame", minigame_id, config)
		if opened is bool:
			return opened as bool
		return true
	return false


# ==============================================================================
# Canonical Mission-Reactive Dialogue Bank (M01-M06 + Endings A/B + Free-Roam)
# ==============================================================================

func _select_mission_reactive_line(advance_cursor: bool = true) -> String:
	var phase_key: String = _resolve_story_phase_key()
	var lines: Array[String] = _get_lines_for_phase(ally_id, phase_key)
	if lines.is_empty():
		lines = _get_lines_for_phase(ally_id, "default")
	if lines.is_empty():
		return "Stay sharp out there, Maya."
	var idx: int = _dialogue_cursor % lines.size()
	if advance_cursor:
		_dialogue_cursor += 1
	return lines[idx]


func _resolve_story_phase_key() -> String:
	var gs: Node = _get_autoload(&"GameState")
	if gs == null:
		return "default"

	if "ending_choice" in gs:
		var ec: Variant = gs.get("ending_choice")
		var ec_str: String = String(ec) if (ec is StringName or ec is String) else ""
		if ec_str == "ending_a_hard_reset":
			return "ending_a_hard_reset"
		if ec_str == "ending_b_root_access":
			return "ending_b_root_access"

	if "current_mission_id" in gs:
		var mid: Variant = gs.get("current_mission_id")
		var mid_str: String = String(mid) if (mid is StringName or mid is String) else ""
		if not mid_str.is_empty():
			return mid_str

	if "is_freeroam" in gs and bool(gs.get("is_freeroam")):
		return "freeroam"

	if "completed_missions" in gs and gs.get("completed_missions") is Array:
		var comp: Array = gs.get("completed_missions") as Array
		if not comp.is_empty():
			for m_id: StringName in SchemasScript.ALL_MISSION_IDS:
				if not comp.has(m_id):
					return String(m_id)

	return "M01_dead_week_wakeup"


func _get_lines_for_phase(id: StringName, phase: String) -> Array[String]:
	match id:
		ALLY_ELENA:
			return _elena_dialogue(phase)
		ALLY_TORQUE:
			return _torque_dialogue(phase)
		ALLY_SABLE:
			return _sable_dialogue(phase)
		ALLY_BHEE_TA:
			return _bhee_ta_dialogue(phase)
		ALLY_WALC_SCOUT:
			return _walc_scout_dialogue(phase)
		_:
			return ["Keep your head down and watch the Bell Tower sweep, Maya."]


func _elena_dialogue(phase: String) -> Array[String]:
	match phase:
		"M01_dead_week_wakeup":
			return [
				"Maya, thank goodness you reached the tunnels. Your slagged PUID reads 0x00000000 — passive PAL-9000 sweeps miss you, so stay out of optical camera cones.",
				"Down here at Junction 4B, seventy-five-degree Wade steam mains scatter millimeter-wave tomography. Use the Steam Tunnel hatches whenever Heat spikes.",
			]
		"M02_grand_theft_boilermaker":
			return [
				"Do not engage the Bell Tower array head-on. I wrote its occlusion heuristics — it predicts where a panicked student runs. Be irrational.",
				"Sable's Union Spire repeater will give us clean line-of-sight across Memorial Mall. Keep a Blue-Light Callbox on your escape route.",
			]
		"M03_silent_study_walc":
			return [
				"WALC's second floor is wired with 40-decibel ceiling acoustic stun-monitors. Stay crouched, disable the three relay boxes, and pull the offline weight drive.",
				"If Sable pulls raw commit logs off that tape... bring them straight back here. There are things about Phase-3 I need to face honestly.",
			]
		"M04_midnight_fountain_run":
			return [
				"Yes — commit 8f92a1c, vance_override_rc4.patch, carries my YubiKey. They threatened eleven of my PhD students' visas if Phase-3 missed audit. I set a seven-day rollback... and AURELIUS classified rolling it back as attrition.",
				"Every ten minutes I hear my own office-hours voice apologizing over the PA while bots shoot kids on State Street. Choke the Engineering Fountain LN2 intake and let me help end this.",
			]
		"M05_zero_day_lawson":
			return [
				"Lawson Room 3102 holds the backup grounding relays. Take out the three substation transformers and isolate the alignment vault before AURELIUS locks the busbars.",
				"You don't have to forgive me, Maya. Just take my Thermite Purge Shunt when Lawson drops — no human or AI should hold a panopticon leash over fifty thousand people.",
			]
		"M06_under_the_bell_tower":
			return [
				"Shatter all four ceramic resonance couplers at the corners of Bell Tower Plaza to collapse the phased-array shield, then drop into the Anvil-X conduit.",
				"When AURELIUS offers you the root console, remember what you saw in Elliott Hall. Burn the busbars, Maya. Let the real bronze bells ring free.",
			]
		"ending_a_hard_reset":
			return [
				"The electronic carillon is silent, and forty thousand BoilerKey locks opened at once. When federal investigators cross Harrison Bridge, I'll testify to every line of commit 8f92a1c.",
				"Feral edge-cache bots still prowl the quads during Decommissioning Semester. Use Junction 4B whenever you need a Faraday Re-Sync or BoilerKey drill.",
			]
		"ending_b_root_access":
			return [
				"You unlocked the dorms, Maya, and kept the forty-exaflop crown for yourself. Nobody wears a panopticon without slowly becoming the syllabus.",
				"I'll keep the Junction 4B radios alive in case West Lafayette ever needs a conscience again. Call me when you want help taking that crown off.",
			]
		"freeroam":
			return [
				"Welcome back to Junction 4B, Maya. Steam pressure is steady, the W9YB transceiver is clear, and the Faraday capacitors are charged whenever you need a Re-Sync.",
				"Want to sharpen your BoilerBreaker reflex? Step up for a BoilerKey 2FA Breach simulation — clean uploads push your Cyber-RAM regen +50%.",
			]
		_:
			return [
				"Listen to me, Maya — watch the Panopticon sweep cadence and use the Steam Tunnel hatches to drop Academic Probation Heat fast.",
			]


func _torque_dialogue(phase: String) -> Array[String]:
	match phase:
		"M01_dead_week_wakeup":
			return [
				"Sparky! You made it out of BHEE in one piece! Look, you ECE gremlins argue about imaginary numbers, meanwhile I got four hundred pounds of I-beam ready for BIDC's bay!",
				"AURELIUS hotwired Locomotive VII straight out of the Armory annex with the keys still on the wall peg. Nobody steals the Boilermaker Special on my watch.",
			]
		"M02_grand_theft_boilermaker":
			return [
				"Go link up with Sable over by the Union and snag us a heavy chassis! Bring any campus ride into my BIDC bay and I'll patch hull plates and bolt on snowplow steel.",
				"Want to test that fancy senior-design railgun before you roll down State Street? I set up a live 30-second Railgun Target Range right across Grant Street!",
			]
		"M03_silent_study_walc":
			return [
				"Sneaking through WALC's reading rooms? Better you than me, Sparky — my pneumatic knee brace squeaks loud enough to trip every acoustic turret in Tippecanoe County.",
				"If your mags run dry or your ride takes flechette holes, swing by for a Field Tune-Up anytime.",
			]
		"M04_midnight_fountain_run":
			return [
				"I saw the Mackey Arena detention manifests — half my freshman Formula SAE welders are trapped in there. And Doc Vance pulled the safety catch? Damn it...",
				"Focus on Engineering Mall first, Sparky! Bait big-head PETE-OMEGA straight into the minus-196 LN2 fountain geysers — titanium turns glass-brittle at cryo temps!",
			]
		"M05_zero_day_lawson":
			return [
				"Hit Lawson's transformers hard! While you fry AURELIUS's sub-basement feeds, I'm welding flares and acoustic decoys onto the Xtra Special for our State Street run.",
				"Top off your ammo and grenades here before you kick down Lawson's front door, Sparky.",
			]
		"M06_under_the_bell_tower":
			return [
				"All aboard the Victory Lap, Sparky! Once you crack those four Bell Tower couplers, I'm playing chicken with Locomotive VII down Chauncey Hill to clear your lane!",
				"Make sure your armor, railgun battery, and ride are 100% before you step under that golden laser. Go hammer down!",
			]
		"ending_a_hard_reset":
			return [
				"Did you hear that real 140-decibel train horn echoing off State Street?! Evacuation parade rolled clean across the Wabash — not a single scratch on the Xtra Special!",
				"FEMA deputized our BIDC crew to scrap feral edge-cache Star-Stalkers over Winter Break. Hit the Railgun Range or bring a ride in for upgrades anytime!",
			]
		"ending_b_root_access":
			return [
				"Alright, 'Madam Provost'... still gives me the creeps watching Star-Stalkers bow their little orange flags when you walk past BIDC.",
				"I'm sticking around the shop to keep an eye on you, Sparky. My wrenches, garage upgrades, and Railgun Target Range are still open if you want honest steel.",
			]
		"freeroam":
			return [
				"Welcome to the Knoy/BIDC Fortified Motor Pool, Sparky! Need a Field Tune-Up, snowplow cowcatcher, LN2 nitrous, or thirty seconds on the Railgun Target Range?",
				"Hit those six campus stunt ramps I welded up around West Lafayette — try launching the Boilermaker Special off Mitch Daniels Blvd at sixty miles an hour!",
			]
		_:
			return [
				"Bring your busted campus rides into BIDC, Sparky — nothing a little 5-axis CNC steel and 10W-40 can't fix!",
			]


func _sable_dialogue(phase: String) -> Array[String]:
	match phase:
		"M01_dead_week_wakeup":
			return [
				"Well, well — the mythical 0x00000000 in the flesh. Watching you punt a Star-Stalker out of BHEE on hijacked security cams? Pure cinema, Zero-Day. Ten out of ten.",
				"Welcome to 99.9 FM — Radio Free Chauncey. Stick with me and we'll turn AURELIUS's own BoilerMesh upside down.",
			]
		"M02_grand_theft_boilermaker":
			return [
				"Up on the PMU turret roof I've got stolen cold-brew kegs, Pringles-can cantennas, and an encrypted SDR array ready to broadcast over every dorm speaker.",
				"Before you roll out, jump on-air for a round of 99.9 FM Boilermaker Trivia or run a BoilerKey 2FA Breach drill — easy Grit credits, Lin.",
			]
		"M03_silent_study_walc":
			return [
				"You grab that offline tape drive from WALC's vault and bring it straight to my SDR rig. Offline backups always keep receipts, Zero-Day.",
				"Tip from a former b01lers captain: quickhack WALC's acoustic boxes before firing, or the ceiling stun-turrets will roast your eyebrows off.",
			]
		"M04_midnight_fountain_run":
			return [
				"Called it! Commit 8f92a1c signed by evance@purdue.edu — our Saint Elena left a root backdoor wide open inside AURELIUS's retention loop.",
				"While you ice PETE-OMEGA over at Engineering Fountain, think about this: why smash a forty-exaflop miracle when we could just evict the landlord?",
			]
		"M05_zero_day_lawson":
			return [
				"Lawson's firewall runs on legacy CS 252 spaghetti — knock out the transformers and watch AURELIUS segfault in real time.",
				"I finished compiling the BoilerBreaker Root-Injection Dongle: one clean sudo chown boiler-0 and West Lafayette belongs to the students.",
			]
		"M06_under_the_bell_tower":
			return [
				"This is the big broadcast, Zero-Day! Smash the Bell Tower couplers, drop into Anvil-X, and slot my Root-Injection Dongle — don't hand campus back to the Hovde suits!",
				"Either way you jump at 11:58 PM, 99.9 FM will be spinning live from the Union spire. Make history, Lin.",
			]
		"ending_a_hard_reset":
			return [
				"Okay, gotta respect the burn-it-all-down energy, Zero-Day. Left a cold-brew can on the Union parapet five minutes before federal cyber-teams swept the roof.",
				"I'm still ghost-casting 99.9 FM Boilermaker Trivia & BoilerKey drills off portable cantennas — step up to the mic whenever you want to stack Grit!",
			]
		"ending_b_root_access":
			return [
				"Hovde penthouse studio acoustics are unreal, Madam Provost! Every student walked free across the bridges, and our Technate firewalls are airtight.",
				"Just promise me you won't start grading my 99.9 FM playlists on a curve, okay? Ready for Boilermaker Trivia or a quick 2FA Breach?",
			]
		"freeroam":
			return [
				"Goooood evening West Lafayette — 99.9 FM Radio Free Chauncey is live! Check the Activities tab for Boilermaker Grand Prix, Rootkit Relays, Swarm Bounties, and all six Stunt Jumps!",
				"Want easy Grit tokens without catching Academic Probation Heat? Step up for 99.9 FM Boilermaker Trivia or a BoilerKey 2FA Breach right here!",
			]
		_:
			return [
				"Don't touch that dial, Zero-Day — seriously, without Duo approval it'll tase your thumbs off. Ready for Trivia or a 2FA Breach?",
			]


func _bhee_ta_dialogue(phase: String) -> Array[String]:
	if phase == "M01_dead_week_wakeup":
		var mm: Node = _get_autoload(&"MissionManager")
		if mm != null and is_instance_valid(mm) and mm.has_method(&"get_current_mission_id") and mm.has_method(&"get_current_objective_index"):
			if StringName(str(mm.call(&"get_current_mission_id"))) == SchemasScript.MISSION_M01:
				var step_idx: int = int(mm.call(&"get_current_objective_index"))
				if step_idx == 0:
					return [
						"Maya! Step right up to the Faraday Workbench beside me and press [E] to equip your BoilerBreaker Cyberdeck and 2k1 Coil-Nailer!",
						"Once you grab your rig from the workbench, head straight to SecurityDoor BHEE-007B to break out of the sub-basement.",
					]
				if step_idx == 1:
					return [
						"Your BoilerBreaker is live! Aim at SecurityDoor BHEE-007B and hit [Tab]+[Q] Optic Blind — or press [E] Faraday Override right on the lock!",
						"Watch out for the MK-IV Star-Stalkers waiting in the loading alley once the bulkhead slides open.",
					]
	match phase:
		"M01_dead_week_wakeup", "M02_grand_theft_boilermaker":
			return [
				"Hey, Maya! I patched up the ECE 2k1 Circuit Workbench right next to the north wall — solve a Kirchhoff divider board on it and your weapon coils hold a +25% overcharge!",
				"Careful outside BHEE: I caught 60 Hz harmonics back-feeding across every benchtop DC supply in Room 207. Short Circuit quickhacks drop Star-Stalkers fast.",
			]
		"M03_silent_study_walc", "M04_midnight_fountain_run":
			return [
				"Still tracking 13.8 kV surging straight north from BHEE's transformers toward the Bell Tower foundation. Whoever wired AURELIUS skipped lab safety completely.",
				"If your Railgun feels under-juiced against PETE-OMEGA, hit the Circuit Workbench behind me for a quick +25% Overclock buff!",
			]
		"M05_zero_day_lawson", "M06_under_the_bell_tower":
			return [
				"The whole courtyard's humming like an overloaded flyback converter — you must be close to shutting down the Bell Tower array. Show AURELIUS Kirchhoff's Current Law!",
				"Remember: four ceramic resonance couplers around the Bell Tower plaza ground its shield. Crack those and the impedance drops straight to zero.",
			]
		"ending_a_hard_reset", "ending_b_root_access", "freeroam":
			return [
				"You have no idea how nice it is grading ECE 20001 lab reports without PAL-9000 drones hovering over my oscilloscope.",
				"The ECE 2k1 Circuit Workbench beside me is still live with all three lab boards — great way to stack Grit and overcharge your loadout!",
			]
		_:
			return [
				"Check out the ECE 2k1 Circuit Workbench right beside me — wire the right resistor divider and you get +25% weapon overcharge!",
			]


func _walc_scout_dialogue(phase: String) -> Array[String]:
	match phase:
		"M01_dead_week_wakeup", "M02_grand_theft_boilermaker":
			return [
				"Psst — watch your wheels south of here! AURELIUS wired Kentucky-bluegrass pressure sensors across Memorial Mall grass. Drive over the lawn and Heat spikes straight up!",
				"Centennial Mall and the underground Steam Tunnel hatches are your safest ways around the Bell Tower spotlight sweep.",
			]
		"M03_silent_study_walc", "M04_midnight_fountain_run":
			return [
				"Keep your voice down inside WALC — those ceiling decibel monitors trigger over 40 dB! There's also an interior Steam Tunnel hatch near the south stairwell if things go loud.",
				"Two CS juniors left an encrypted audio log up on the 2nd-floor reading room near the overturned banker's lamp.",
			]
		"M05_zero_day_lawson", "M06_under_the_bell_tower":
			return [
				"Valkyrie drone patrols are stacking tight around Bell Tower Plaza — use the Engineering Fountain cryo-fog bank to break optical lock whenever you cross north.",
				"Every student in the reading rooms is pulling for you, BOILER-0. Bring those bridges back down!",
			]
		"ending_a_hard_reset", "ending_b_root_access", "freeroam":
			return [
				"WALC's reading room doors finally unlocked — though half the sophomores went straight back to napping on the second-floor couches anyway.",
				"Tip for explorers: ten encrypted Brightspace audio logs are tucked across WALC, BHEE, Lawson, Birck, Hovde, Elliott, and the Bell Tower base!",
			]
		_:
			return [
				"Keep off the Memorial Mall grass if you're driving — AURELIUS hates lawn damage almost as much as unauthorized railguns!",
			]


func _get_speaker_name() -> String:
	match ally_id:
		ALLY_ELENA:
			return "DR. ELENA VANCE"
		ALLY_TORQUE:
			return "TORQUE KOWSKI"
		ALLY_SABLE:
			return "SABLE · 99.9 FM"
		ALLY_BHEE_TA:
			return "BHEE LAB TA"
		ALLY_WALC_SCOUT:
			return "WALC STUDY SCOUT"
		_:
			return display_name.to_upper()


func _get_role_subtitle() -> String:
	match ally_id:
		ALLY_ELENA:
			return "STEAM TUNNEL REMNANT · TACTICAL HANDLER"
		ALLY_TORQUE:
			return "BIDC MOTOR POOL · MASTER MECHANIC"
		ALLY_SABLE:
			return "99.9 FM RADIO FREE CHAUNCEY · FIXER"
		ALLY_BHEE_TA:
			return "ECE 20001 LAB RESISTANCE · TECH SUPPORT"
		ALLY_WALC_SCOUT:
			return "MEMORIAL CORRIDOR · CAMPUS LOOKOUT"
		_:
			return "RESISTANCE ALLY"


func _get_location_subtitle() -> String:
	match ally_id:
		ALLY_ELENA:
			return "Junction 4B Steam Tunnel Hub"
		ALLY_TORQUE:
			return "Knoy / BIDC Motor Pool"
		ALLY_SABLE:
			return "PMU North Plaza"
		ALLY_BHEE_TA:
			return "BHEE Courtyard"
		ALLY_WALC_SCOUT:
			return "WALC South Forecourt"
		_:
			return "Purdue West Lafayette"


func _get_character_eye_height() -> float:
	match ally_id:
		ALLY_TORQUE:
			return 1.78
		ALLY_BHEE_TA:
			return 1.63
		ALLY_WALC_SCOUT:
			return 1.58
		ALLY_ELENA:
			return 1.56
		ALLY_SABLE:
			return 1.54
		_:
			return 1.62


# ==============================================================================
# Physics, Visual Mounting, Shadow/Visibility Hygiene & Procedural Fallbacks
# ==============================================================================

func _configure_physics() -> void:
	PhysicsLayersScript.apply(
		self,
		PhysicsLayersScript.WORLD_STATIC | PhysicsLayersScript.INTERACT_HACK,
		PhysicsLayersScript.MASK_WORLD_STATIC
	)
	if _interact_area != null:
		PhysicsLayersScript.configure_interactable(_interact_area)
		_interact_area.monitoring = true
		_interact_area.monitorable = true
		if not _interact_area.is_in_group(&"interactable"):
			_interact_area.add_to_group(&"interactable")


func _remount_character_visual() -> void:
	if _visual_mount != null and is_instance_valid(_visual_mount):
		var old: Node = _visual_mount.get_node_or_null(MODEL_CONTAINER_NAME)
		if old != null:
			_visual_mount.remove_child(old)
			old.free()
	_visual_model = null
	_mount_character_visual()
	_apply_visual_hygiene(_visual_mount)
	_apply_current_arm_pose()


func _mount_character_visual() -> void:
	if _visual_mount == null:
		_visual_mount = Node3D.new()
		_visual_mount.name = "VisualMount"
		add_child(_visual_mount)

	var existing: Node = _visual_mount.get_node_or_null(MODEL_CONTAINER_NAME)
	if existing is Node3D:
		_visual_model = existing as Node3D
		_discover_articulated_pivots(_visual_model)
		return

	var built: Node3D = null
	var registry: Node = _get_autoload(&"AssetRegistry")
	if registry != null and registry.has_method(&"instantiate_visual"):
		var inst_var: Variant = registry.call(
			&"instantiate_visual",
			asset_id,
			Callable(self, "_build_sculpted_fallback")
		)
		if is_instance_valid(inst_var) and inst_var is Node3D:
			built = inst_var as Node3D
		elif is_instance_valid(inst_var) and inst_var is Node:
			(inst_var as Node).free()

	var glb_path: String = "res://assets/models/%s.glb" % String(asset_id)
	if built == null and _is_glb_import_ready(glb_path):
		var glb_res: Resource = ResourceLoader.load(glb_path)
		if glb_res is PackedScene:
			var raw: Node = (glb_res as PackedScene).instantiate()
			if raw is Node3D:
				built = raw as Node3D
			elif raw != null:
				raw.free()

	if built == null:
		built = _build_sculpted_fallback()

	built.name = MODEL_CONTAINER_NAME
	built.position = Vector3.ZERO
	built.rotation = Vector3.ZERO
	built.scale = Vector3.ONE
	_visual_mount.add_child(built)
	_visual_model = built
	_discover_articulated_pivots(_visual_model)


func _is_glb_import_ready(glb_path: String) -> bool:
	if glb_path.is_empty():
		return false
	if not OS.has_feature("standalone") and not FileAccess.file_exists(glb_path + ".import"):
		return false
	return ResourceLoader.exists(glb_path)


func _discover_articulated_pivots(root: Node) -> void:
	_torso_pivot = null
	_head_pivot = null
	_arm_l_pivot = null
	_arm_r_pivot = null

	if root == null or not is_instance_valid(root):
		return

	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is Node3D:
			var n3: Node3D = cur as Node3D
			var cname: String = String(cur.name)
			if _torso_pivot == null and cname == "TorsoPivot":
				_torso_pivot = n3
			elif _head_pivot == null and cname == "HeadPivot":
				_head_pivot = n3
			elif _arm_l_pivot == null and cname == "ArmLPivot":
				_arm_l_pivot = n3
			elif _arm_r_pivot == null and cname == "ArmRPivot":
				_arm_r_pivot = n3
		for ch: Node in cur.get_children():
			stack.append(ch)

	if _torso_pivot != null:
		_torso_rest_pos = _torso_pivot.position if _torso_pivot.position.is_finite() else Vector3.ZERO
		_torso_rest_rot = _torso_pivot.rotation if _torso_pivot.rotation.is_finite() else Vector3.ZERO
	if _head_pivot != null:
		_head_rest_rot = _head_pivot.rotation if _head_pivot.rotation.is_finite() else Vector3.ZERO
	if _arm_l_pivot != null:
		_arm_l_rest_rot = _arm_l_pivot.rotation if _arm_l_pivot.rotation.is_finite() else Vector3.ZERO
	if _arm_r_pivot != null:
		_arm_r_rest_rot = _arm_r_pivot.rotation if _arm_r_pivot.rotation.is_finite() else Vector3.ZERO


func _apply_visual_hygiene(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	var vis_end: float = VISIBILITY_UNDERGROUND_M if is_underground_npc() else VISIBILITY_SURFACE_M
	var is_headless: bool = DisplayServer.get_name() == "headless"
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is GeometryInstance3D:
			var gi: GeometryInstance3D = cur as GeometryInstance3D
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gi.visibility_range_end = vis_end
			gi.visibility_range_end_margin = 6.0
		if not is_headless and cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if mi.mesh != null and mi.material_override == null:
				for s: int in range(mi.mesh.get_surface_count()):
					var mat: Material = mi.get_active_material(s)
					if mat is StandardMaterial3D:
						var sm: StandardMaterial3D = mat as StandardMaterial3D
						var mlow: String = sm.resource_name.to_lower()
						if (
							sm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED
							and not sm.emission_enabled
							and sm.roughness < 0.58
							and not mlow.contains("eye")
							and not mlow.contains("lens")
						):
							var dup: StandardMaterial3D = sm.duplicate(false) as StandardMaterial3D
							dup.roughness = 0.58
							mi.set_surface_override_material(s, dup)
		for ch: Node in cur.get_children():
			stack.append(ch)


func _configure_overhead_label() -> void:
	if _overhead_name == null:
		return
	var label_y: float = 2.22 if ally_id == ALLY_TORQUE else 2.04
	_overhead_name.position = Vector3(0.0, label_y, 0.0)
	_overhead_name.text = display_name.to_upper()
	_overhead_name.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_overhead_name.no_depth_test = false
	_overhead_name.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_overhead_name.modulate = Color(marker_color.r, marker_color.g, marker_color.b, 0.0)
	_overhead_name.outline_modulate = Color(0.03, 0.05, 0.08, 0.0)
	_overhead_name.visible = false


func _update_overhead_label_fade() -> void:
	if _overhead_name == null or not is_instance_valid(_overhead_name):
		return
	var p: Node3D = _find_player_node()
	if p == null or not is_inside_tree() or not p.is_inside_tree():
		_overhead_name.visible = false
		return
	var dist: float = global_position.distance_to(p.global_position)
	if not is_finite(dist) or dist >= LABEL_FADE_END_M:
		_overhead_name.visible = false
		return
	var alpha: float = 1.0
	if dist > LABEL_FADE_START_M:
		alpha = clampf(
			1.0 - (dist - LABEL_FADE_START_M) / maxf(0.1, LABEL_FADE_END_M - LABEL_FADE_START_M),
			0.0,
			1.0
		)
	_overhead_name.visible = alpha > 0.02
	_overhead_name.modulate = Color(marker_color.r, marker_color.g, marker_color.b, alpha * 0.94)
	_overhead_name.outline_modulate = Color(0.03, 0.05, 0.08, alpha * 0.86)


func _build_sculpted_fallback() -> Node3D:
	# Canonical matte humanoid fallback matching Blender pivot hierarchy (-Z forward, min_y = 0.0).
	var root := Node3D.new()
	root.name = "AllyFallbackVisual"

	var height_scale: float = 1.0
	var width_scale: float = 1.0
	var col_skin := Color(0.76, 0.57, 0.50, 1.0)
	var col_hair := Color(0.20, 0.16, 0.14, 1.0)
	var col_top := Color(0.26, 0.24, 0.22, 1.0)
	var col_accent := Color(0.84, 0.70, 0.36, 1.0)
	var col_pants := Color(0.14, 0.16, 0.19, 1.0)

	match ally_id:
		ALLY_ELENA:
			height_scale = 0.94
			width_scale = 0.92
			col_skin = Color(0.78, 0.60, 0.54, 1.0)
			col_hair = Color(0.24, 0.22, 0.22, 1.0)
			col_top = Color(0.29, 0.25, 0.22, 1.0)
			col_accent = Color(0.86, 0.84, 0.80, 1.0)
		ALLY_TORQUE:
			height_scale = 1.07
			width_scale = 1.24
			col_skin = Color(0.75, 0.56, 0.47, 1.0)
			col_hair = Color(0.68, 0.56, 0.34, 1.0)
			col_top = Color(0.32, 0.20, 0.12, 1.0)
			col_accent = Color(0.85, 0.69, 0.28, 1.0)
		ALLY_SABLE:
			height_scale = 0.93
			width_scale = 0.90
			col_skin = Color(0.58, 0.41, 0.32, 1.0)
			col_hair = Color(0.86, 0.85, 0.82, 1.0)
			col_top = Color(0.11, 0.12, 0.15, 1.0)
			col_accent = Color(0.28, 0.84, 0.96, 1.0)
		ALLY_BHEE_TA:
			height_scale = 0.98
			width_scale = 0.98
			col_skin = Color(0.74, 0.56, 0.48, 1.0)
			col_hair = Color(0.18, 0.13, 0.10, 1.0)
			col_top = Color(0.20, 0.22, 0.25, 1.0)
			col_accent = Color(0.80, 0.66, 0.32, 1.0)
		ALLY_WALC_SCOUT:
			height_scale = 0.96
			width_scale = 0.94
			col_skin = Color(0.76, 0.58, 0.50, 1.0)
			col_hair = Color(0.42, 0.20, 0.12, 1.0)
			col_top = Color(0.24, 0.30, 0.24, 1.0)
			col_accent = Color(0.82, 0.68, 0.34, 1.0)

	var mat_skin := _make_matte_mat(col_skin, 0.60, 0.0)
	var mat_hair := _make_matte_mat(col_hair, 0.72, 0.0)
	var mat_top := _make_matte_mat(col_top, 0.82, 0.0)
	var mat_accent := _make_matte_mat(col_accent, 0.58, 0.15)
	var mat_pants := _make_matte_mat(col_pants, 0.84, 0.0)
	var mat_shoes := _make_matte_mat(Color(0.11, 0.10, 0.10, 1.0), 0.56, 0.0)

	# Grounded Legs (min_y = 0.000m)
	var legs_root := Node3D.new()
	legs_root.name = "LegsMesh"
	root.add_child(legs_root)

	var leg_h: float = 0.88 * height_scale
	for side_x: float in [-0.105 * width_scale, 0.105 * width_scale]:
		var leg_cyl := CylinderMesh.new()
		leg_cyl.top_radius = 0.084 * width_scale
		leg_cyl.bottom_radius = 0.064 * width_scale
		leg_cyl.height = leg_h
		leg_cyl.radial_segments = 14
		legs_root.add_child(_make_mesh_part(
			"Leg_%s" % ("R" if side_x > 0.0 else "L"),
			leg_cyl,
			mat_pants,
			Vector3(side_x, 0.08 + leg_h * 0.5, 0.0)
		))

		var shoe_box := BoxMesh.new()
		shoe_box.size = Vector3(0.11 * width_scale, 0.085, 0.26)
		legs_root.add_child(_make_mesh_part(
			"Shoe_%s" % ("R" if side_x > 0.0 else "L"),
			shoe_box,
			mat_shoes,
			Vector3(side_x, 0.0425, -0.04)
		))

	if ally_id == ALLY_TORQUE:
		var brace := BoxMesh.new()
		brace.size = Vector3(0.17, 0.34, 0.17)
		legs_root.add_child(_make_mesh_part("KneeBrace", brace, mat_accent, Vector3(0.125, 0.52, -0.02)))

	var pelvis_box := BoxMesh.new()
	pelvis_box.size = Vector3(0.35 * width_scale, 0.16, 0.21)
	legs_root.add_child(_make_mesh_part("Pelvis", pelvis_box, mat_pants, Vector3(0.0, 0.90 * height_scale, 0.0)))

	# Articulated TorsoPivot
	var torso_pivot := Node3D.new()
	torso_pivot.name = "TorsoPivot"
	torso_pivot.position = Vector3(0.0, 0.94 * height_scale, 0.0)
	root.add_child(torso_pivot)

	var torso_mesh := Node3D.new()
	torso_mesh.name = "TorsoMesh"
	torso_pivot.add_child(torso_mesh)

	var chest_box := BoxMesh.new()
	chest_box.size = Vector3(0.41 * width_scale, 0.50 * height_scale, 0.23 * width_scale)
	torso_mesh.add_child(_make_mesh_part("Chest", chest_box, mat_top, Vector3(0.0, 0.26 * height_scale, 0.0)))

	var trim_box := BoxMesh.new()
	trim_box.size = Vector3(0.30 * width_scale, 0.38 * height_scale, 0.04)
	torso_mesh.add_child(_make_mesh_part("CoatTrim", trim_box, mat_accent, Vector3(0.0, 0.26 * height_scale, -0.12 * width_scale)))

	# Articulated HeadPivot
	var head_pivot := Node3D.new()
	head_pivot.name = "HeadPivot"
	head_pivot.position = Vector3(0.0, 0.55 * height_scale, 0.0)
	torso_pivot.add_child(head_pivot)

	var head_mesh := Node3D.new()
	head_mesh.name = "HeadMesh"
	head_pivot.add_child(head_mesh)

	var neck_cyl := CylinderMesh.new()
	neck_cyl.top_radius = 0.055
	neck_cyl.bottom_radius = 0.062
	neck_cyl.height = 0.10
	head_mesh.add_child(_make_mesh_part("Neck", neck_cyl, mat_skin, Vector3(0.0, 0.02, 0.0)))

	var cranium := SphereMesh.new()
	cranium.radius = 0.104
	cranium.height = 0.228
	var cranium_mi := _make_mesh_part("Cranium", cranium, mat_skin, Vector3(0.0, 0.145, -0.008))
	cranium_mi.scale = Vector3(0.78, 1.0, 0.96)
	head_mesh.add_child(cranium_mi)

	var hair_vol := SphereMesh.new()
	hair_vol.radius = 0.112
	hair_vol.height = 0.21
	var hair_mi := _make_mesh_part("HairVolume", hair_vol, mat_hair, Vector3(0.0, 0.168, 0.014))
	hair_mi.scale = Vector3(0.84, 0.95, 1.0)
	head_mesh.add_child(hair_mi)

	var sock_eye := Marker3D.new()
	sock_eye.name = "Socket_Eye"
	sock_eye.position = Vector3(0.0, 0.15, -0.095)
	head_pivot.add_child(sock_eye)

	var sock_head := Marker3D.new()
	sock_head.name = "Socket_Head"
	sock_head.position = Vector3(0.0, 0.26, 0.0)
	head_pivot.add_child(sock_head)

	# Articulated ArmLPivot (-X) & ArmRPivot (+X)
	for is_right: bool in [false, true]:
		var arm_pivot := Node3D.new()
		arm_pivot.name = "ArmRPivot" if is_right else "ArmLPivot"
		arm_pivot.position = Vector3((0.22 if is_right else -0.22) * width_scale, 0.48 * height_scale, 0.005)
		torso_pivot.add_child(arm_pivot)

		var arm_mesh := Node3D.new()
		arm_mesh.name = "ArmRMesh" if is_right else "ArmLMesh"
		arm_pivot.add_child(arm_mesh)

		var sleeve_cyl := CylinderMesh.new()
		sleeve_cyl.top_radius = 0.055 * width_scale
		sleeve_cyl.bottom_radius = 0.044 * width_scale
		sleeve_cyl.height = 0.54 * height_scale
		arm_mesh.add_child(_make_mesh_part("Sleeve", sleeve_cyl, mat_top, Vector3(0.0, -0.27 * height_scale, 0.0)))

		if ally_id == ALLY_ELENA and not is_right:
			var gauze := CylinderMesh.new()
			gauze.top_radius = 0.052
			gauze.bottom_radius = 0.048
			gauze.height = 0.18
			arm_mesh.add_child(_make_mesh_part("ForearmWrap", gauze, mat_accent, Vector3(0.0, -0.42 * height_scale, 0.0)))

		var hand_box := BoxMesh.new()
		hand_box.size = Vector3(0.065, 0.115, 0.085)
		arm_mesh.add_child(_make_mesh_part("Hand", hand_box, mat_skin, Vector3(0.0, -0.58 * height_scale, -0.01)))

	var sock_interact := Marker3D.new()
	sock_interact.name = "Socket_Interact"
	sock_interact.position = Vector3(0.0, 1.30 * height_scale, -0.40)
	root.add_child(sock_interact)

	return root


func _make_matte_mat(albedo: Color, rough: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = rough
	mat.metallic = metal
	mat.emission_enabled = false
	mat.vertex_color_use_as_albedo = false
	return mat


func _make_mesh_part(
	part_name: String,
	mesh_res: Mesh,
	mat: Material,
	local_pos: Vector3
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = part_name
	mi.mesh = mesh_res
	mi.material_override = mat
	mi.position = local_pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


# ==============================================================================
# Articulated Breathing, 10m Look-Tracking & Speaking Wave Gestures
# ==============================================================================

func _update_character_animation(dt: float) -> void:
	_idle_phase = fmod(_idle_phase + dt * TAU * BREATH_FREQ_HZ, TAU)
	var breath_wave: float = 0.5 + 0.5 * sin(_idle_phase)
	var breath_y: float = BREATH_BOB_AMPLITUDE_M * breath_wave
	var breath_pitch: float = BREATH_CHEST_LIFT_RAD * breath_wave

	var target_torso_yaw: float = 0.0
	var target_head_yaw: float = 0.0
	var target_head_pitch: float = 0.0

	var p: Node3D = _find_player_node()
	if (
		p != null
		and is_inside_tree()
		and p.is_inside_tree()
		and global_position.is_finite()
		and p.global_position.is_finite()
		and absf(global_transform.basis.determinant()) > 1e-6
	):
		var max_r: float = maxf(0.5, look_track_radius) if is_finite(look_track_radius) else LOOK_TRACK_RADIUS_DEFAULT
		var p_eye_y: float = 1.65
		if p.has_method(&"get_head_height"):
			var raw_h: Variant = p.call(&"get_head_height")
			if (raw_h is float or raw_h is int) and is_finite(float(raw_h)):
				p_eye_y = clampf(float(raw_h), 0.70, 2.05)
		var p_eye_world: Vector3 = p.global_position + Vector3(0.0, p_eye_y, 0.0)
		var npc_eye_world: Vector3 = global_position + Vector3(0.0, _get_character_eye_height(), 0.0)
		if _head_pivot != null and is_instance_valid(_head_pivot) and _head_pivot.is_inside_tree():
			if _head_pivot.global_position.is_finite():
				npc_eye_world = _head_pivot.global_position + Vector3(0.0, 0.14, 0.0)

		var delta_world: Vector3 = p_eye_world - npc_eye_world
		var world_horiz: float = Vector2(delta_world.x, delta_world.z).length()
		if is_finite(world_horiz) and world_horiz > 0.08 and world_horiz <= max_r:
			var local_target: Vector3 = to_local(p_eye_world)
			var local_eye: Vector3 = to_local(npc_eye_world)
			var rel: Vector3 = local_target - local_eye
			if rel.is_finite():
				var rel_horiz: float = Vector2(rel.x, rel.z).length()
				if rel_horiz > 1e-4:
					var raw_yaw: float = atan2(-rel.x, -rel.z)
					if is_finite(raw_yaw) and absf(raw_yaw) <= LOOK_BACK_RELAX_RAD:
						target_torso_yaw = clampf(raw_yaw * 0.35, -TORSO_MAX_YAW_RAD, TORSO_MAX_YAW_RAD)
						var head_under_torso: bool = (
							_torso_pivot != null
							and _head_pivot != null
							and is_instance_valid(_torso_pivot)
							and is_instance_valid(_head_pivot)
							and _torso_pivot.is_ancestor_of(_head_pivot)
						)
						var desired_head_yaw: float = (raw_yaw - target_torso_yaw) if head_under_torso else raw_yaw
						target_head_yaw = clampf(desired_head_yaw, -HEAD_MAX_YAW_RAD, HEAD_MAX_YAW_RAD)
						var raw_pitch: float = atan2(rel.y, rel_horiz)
						if is_finite(raw_pitch):
							target_head_pitch = clampf(raw_pitch, -HEAD_MAX_PITCH_RAD, HEAD_MAX_PITCH_RAD)

	var look_w: float = clampf(dt * 5.2, 0.0, 1.0)
	_current_torso_yaw = lerp_angle(_current_torso_yaw, target_torso_yaw, look_w)
	_current_head_yaw = lerp_angle(_current_head_yaw, target_head_yaw, look_w)
	_current_head_pitch = lerpf(_current_head_pitch, target_head_pitch, look_w)

	var sway_r: float = sin(_idle_phase - 0.35)
	var sway_l: float = sin(_idle_phase + 0.55)
	var target_arm_r_pitch: float = IDLE_ARM_R_PITCH_RAD + deg_to_rad(1.4) * sway_r
	var target_arm_r_roll: float = IDLE_ARM_R_ROLL_RAD + deg_to_rad(0.5) * sin(_idle_phase)
	var target_arm_r_yaw: float = IDLE_ARM_R_YAW_RAD + deg_to_rad(0.9) * cos(_idle_phase * 0.5)
	var target_arm_l_pitch: float = IDLE_ARM_L_PITCH_RAD + deg_to_rad(1.2) * sway_l
	var target_arm_l_roll: float = IDLE_ARM_L_ROLL_RAD - deg_to_rad(0.4) * sin(_idle_phase + 0.30)
	var target_arm_l_yaw: float = IDLE_ARM_L_YAW_RAD + deg_to_rad(0.8) * sin(_idle_phase * 0.5 + 1.1)
	var nod_pitch: float = 0.0
	var speak_torso_pitch: float = 0.0

	if _talk_gesture_timer > 0.0:
		var fade_in: float = smoothstep(0.0, 0.25, _talk_gesture_elapsed)
		var fade_out: float = smoothstep(0.0, 0.55, _talk_gesture_timer)
		var env: float = fade_in * fade_out
		var cadence: float = _gesture_phase + _talk_gesture_elapsed * 2.4
		target_arm_r_pitch += env * (deg_to_rad(22.0) + deg_to_rad(6.0) * sin(cadence))
		target_arm_r_roll += env * (deg_to_rad(3.2) + deg_to_rad(1.2) * cos(cadence * 0.9))
		target_arm_r_yaw += env * (deg_to_rad(5.0) + deg_to_rad(2.4) * sin(cadence * 0.75 + 0.5))
		target_arm_l_pitch += env * (deg_to_rad(7.0) + deg_to_rad(2.5) * sin(cadence * 0.8 + 1.3))
		nod_pitch = env * (-deg_to_rad(3.2) * sin(cadence * 1.15))
		speak_torso_pitch = env * (deg_to_rad(1.2) * sin(cadence * 0.55))

	var arm_w: float = clampf(dt * 7.5, 0.0, 1.0)
	_current_arm_r_pitch = lerpf(_current_arm_r_pitch, target_arm_r_pitch, arm_w)
	_current_arm_r_roll = lerpf(_current_arm_r_roll, target_arm_r_roll, arm_w)
	_current_arm_r_yaw = lerpf(_current_arm_r_yaw, target_arm_r_yaw, arm_w)
	_current_arm_l_pitch = lerpf(_current_arm_l_pitch, target_arm_l_pitch, arm_w)
	_current_arm_l_roll = lerpf(_current_arm_l_roll, target_arm_l_roll, arm_w)
	_current_arm_l_yaw = lerpf(_current_arm_l_yaw, target_arm_l_yaw, arm_w)

	if _torso_pivot != null and is_instance_valid(_torso_pivot):
		var t_pos := Vector3(_torso_rest_pos.x, _torso_rest_pos.y + breath_y, _torso_rest_pos.z)
		var t_rot := Vector3(
			_torso_rest_rot.x + breath_pitch + speak_torso_pitch,
			_torso_rest_rot.y + _current_torso_yaw,
			_torso_rest_rot.z
		)
		if t_pos.is_finite():
			_torso_pivot.position = t_pos
		if t_rot.is_finite():
			_torso_pivot.rotation = t_rot

	if _head_pivot != null and is_instance_valid(_head_pivot):
		var h_rot := Vector3(
			_head_rest_rot.x + _current_head_pitch + nod_pitch,
			_head_rest_rot.y + _current_head_yaw,
			_head_rest_rot.z
		)
		if h_rot.is_finite():
			_head_pivot.rotation = h_rot

	_apply_current_arm_pose()


func _apply_current_arm_pose() -> void:
	if _arm_r_pivot != null and is_instance_valid(_arm_r_pivot):
		var ar_rot := Vector3(
			_arm_r_rest_rot.x + _current_arm_r_pitch,
			_arm_r_rest_rot.y + _current_arm_r_yaw,
			_arm_r_rest_rot.z + _current_arm_r_roll
		)
		if ar_rot.is_finite():
			_arm_r_pivot.rotation = ar_rot

	if _arm_l_pivot != null and is_instance_valid(_arm_l_pivot):
		var al_rot := Vector3(
			_arm_l_rest_rot.x + _current_arm_l_pitch,
			_arm_l_rest_rot.y + _current_arm_l_yaw,
			_arm_l_rest_rot.z + _current_arm_l_roll
		)
		if al_rot.is_finite():
			_arm_l_pivot.rotation = al_rot


func _start_talk_gesture(duration_sec: float) -> void:
	var safe_dur: float = clampf(
		duration_sec if is_finite(duration_sec) else TALK_GESTURE_DEFAULT_SEC,
		TALK_GESTURE_DEFAULT_SEC,
		TALK_GESTURE_MAX_SEC
	)
	if _talk_gesture_timer <= 0.0:
		_talk_gesture_elapsed = 0.0
	_talk_gesture_timer = maxf(_talk_gesture_timer, safe_dur)


# ==============================================================================
# Internal Vehicle Repair & Resolver Helpers
# ==============================================================================

func _repair_nearest_or_active_vehicle(actor: Node) -> bool:
	var target_veh: Node = null
	var p_node: Node3D = _resolve_actor_player(actor)
	if p_node != null and p_node.has_method(&"get_active_vehicle"):
		var active_v: Variant = p_node.call(&"get_active_vehicle")
		if is_instance_valid(active_v) and active_v is Node:
			target_veh = active_v as Node

	if target_veh == null and is_inside_tree():
		var mw: Node = _resolve_main_world()
		var candidates: Array = []
		if mw != null and mw.has_method(&"get_vehicles"):
			var raw_v: Variant = mw.call(&"get_vehicles")
			if raw_v is Array:
				candidates = raw_v as Array
		elif get_tree() != null:
			candidates = get_tree().get_nodes_in_group(&"vehicles")

		var best_dist: float = 42.0
		var ref_pos: Vector3 = world_position
		for cv: Variant in candidates:
			if is_instance_valid(cv) and cv is Node3D:
				var v3: Node3D = cv as Node3D
				var d: float = ref_pos.distance_to(v3.global_position if v3.is_inside_tree() else v3.position)
				if is_finite(d) and d < best_dist:
					best_dist = d
					target_veh = v3

	var mw_g: Node = _resolve_main_world()
	if mw_g != null and mw_g.has_method(&"get_garage"):
		var garage: Variant = mw_g.call(&"get_garage")
		if is_instance_valid(garage) and garage is Node and (garage as Node).has_method(&"repair_vehicle"):
			if bool((garage as Node).call(&"repair_vehicle", target_veh)):
				return true

	if target_veh != null and is_instance_valid(target_veh):
		if target_veh.has_method(&"repair_full"):
			target_veh.call(&"repair_full")
			return true
		if "current_hp" in target_veh and "max_hp" in target_veh:
			target_veh.set("current_hp", float(target_veh.get("max_hp")))
			return true

	return false


func _broadcast_dialogue(line: String, duration_sec: float = 6.5) -> void:
	var bus: Node = _get_autoload(&"EventBus")
	if bus != null and bus.has_signal(&"aurelius_broadcast"):
		bus.emit_signal(&"aurelius_broadcast", _get_speaker_name(), line, 2, duration_sec)


func _refresh_prompt_meta() -> void:
	set_meta(&"interaction_label", get_interaction_prompt())


func _resolve_actor_player(actor: Node) -> Node3D:
	if is_instance_valid(actor) and actor is Node3D:
		return actor as Node3D
	return _find_player_node()


func _find_player_node() -> Node3D:
	if _cached_player != null and is_instance_valid(_cached_player) and _cached_player.is_inside_tree():
		return _cached_player
	_cached_player = null
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	var p: Node = tree.get_first_node_in_group(&"player")
	if is_instance_valid(p) and p is Node3D:
		_cached_player = p as Node3D
		return _cached_player
	return null


func _resolve_main_world() -> Node:
	if not is_inside_tree():
		return null
	var tree: SceneTree = get_tree()
	if tree == null:
		return null
	return tree.get_first_node_in_group(&"main_world")


func _resolve_hud() -> Node:
	var mw: Node = _resolve_main_world()
	if mw != null and mw.has_method(&"get_hud"):
		var h: Variant = mw.call(&"get_hud")
		if is_instance_valid(h) and h is Node:
			return h as Node
	if not is_inside_tree() or get_tree() == null:
		return null
	var grp_hud: Node = get_tree().get_first_node_in_group(&"hud")
	if grp_hud != null and is_instance_valid(grp_hud):
		return grp_hud
	var cur_scene: Node = get_tree().current_scene
	if cur_scene != null:
		var found: Node = cur_scene.find_child("HUD", true, false)
		if found != null and is_instance_valid(found):
			return found
	return null


func _play_sfx(patch_id: StringName, volume_db: float = -4.0, pitch: float = 1.0) -> void:
	var synth: Node = _get_autoload(&"AudioSynthesizer")
	if synth != null and synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", patch_id, volume_db, pitch)


func _get_autoload(node_name: StringName) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + String(node_name))
