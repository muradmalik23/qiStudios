class_name ProfessorWittNPC
extends Node3D
## Interactive In-World 3D Professor Witt Mentor NPC (Milestone M_WITT_NPC).
## Grounded at Purdue West Lafayette Campus Hub (BHEE Courtyard) and Underground
## Junction 4B Steam Tunnel Safehouse. Supports [E] walk-up interaction for
## context-aware XTTS v2 tactical advice and cooldown-gated Field Care Package
## support, smooth Maya look-tracking, idle breathing, speaking gestures,
## Minimap/Full-Map mentor group contracts, and CyberDeck quickhack immunity.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")

const MODEL_ASSET_ID: StringName = &"npc_professor_witt"
const MODEL_GLB_PATH: String = "res://assets/models/npc_professor_witt.glb"
const MODEL_CONTAINER_NAME: String = "ProfessorWittModel"

const HUB_BHEE_COURTYARD: StringName = &"bhee_courtyard"
const HUB_JUNCTION_4B: StringName = &"junction_4b"

const PROMPT_SUPPORT: String = "Talk to Prof. Witt (Support)"
const PROMPT_ADVICE: String = "Talk to Prof. Witt (Advice)"
const KEY_HINT_INTERACT: String = "[E]"

const CARE_HP_RESTORE: float = 40.0
const CARE_ARMOR_RESTORE: float = 35.0
const CARE_RAM_RESTORE: float = 6.0
const TALK_GESTURE_DURATION_SEC: float = 2.6
const TALK_GESTURE_MAX_SEC: float = 8.0
const TALK_GESTURE_INITIAL_PHASE: float = 0.85

const BREATH_FREQ_HZ: float = 0.28
const BREATH_BOB_AMPLITUDE_M: float = 0.007
const BREATH_CHEST_LIFT_RAD: float = deg_to_rad(1.2)
const HEAD_MAX_YAW_RAD: float = deg_to_rad(52.0)
const HEAD_MAX_PITCH_RAD: float = deg_to_rad(12.0)
const TORSO_MAX_YAW_RAD: float = deg_to_rad(22.0)
const LOOK_BACK_RELAX_RAD: float = deg_to_rad(132.0)

# Right-hand rule in Godot (-Z forward, +X right, +Y up):
# +X pitch swings downward (-Y) arm FORWARD toward -Z;
# +Z roll abducts right arm (+X) outward and -Z roll abducts left arm (-X) outward;
# +Y yaw turns a forward-bent right forearm INWARD toward centerline (-X); -Y yaw turns left INWARD (+X).
const IDLE_ARM_R_PITCH_RAD: float = deg_to_rad(5.5)
const IDLE_ARM_R_ROLL_RAD: float = deg_to_rad(0.6)
const IDLE_ARM_R_YAW_RAD: float = deg_to_rad(2.5)
const IDLE_ARM_L_PITCH_RAD: float = deg_to_rad(3.5)
const IDLE_ARM_L_ROLL_RAD: float = -deg_to_rad(0.5)
const IDLE_ARM_L_YAW_RAD: float = -deg_to_rad(1.8)

const LAMP_COLOR_WARM_2900K: Color = Color(1.0, 0.80, 0.52, 1.0)

@export var npc_id: StringName = &"witt_campus_hub"
@export var hub_location: StringName = HUB_BHEE_COURTYARD:
	set(value):
		hub_location = value
		if is_node_ready():
			_configure_hub_lamp()
@export var support_cooldown_sec: float = 45.0
@export var look_track_radius: float = 12.0

## Cross-track Minimap / Full Map contract (M_GUI_AAA)
var npc_label: String = "PROF. WITT"
var world_position: Vector3:
	get:
		if is_inside_tree():
			return global_position
		return position
var is_underground: bool:
	get:
		return world_position.y < -5.0

@onready var _visual_root: Node3D = get_node_or_null("VisualRoot") as Node3D
@onready var _mentor_lamp: OmniLight3D = get_node_or_null("MentorLamp") as OmniLight3D
@onready var _body_collider: StaticBody3D = get_node_or_null("BodyCollider") as StaticBody3D
@onready var _interact_area: Area3D = get_node_or_null("InteractArea") as Area3D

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

var _support_cooldown_remaining: float = 0.0
var _interaction_count: int = 0
var _talk_gesture_timer: float = 0.0
var _talk_gesture_elapsed: float = 0.0
var _gesture_phase: float = TALK_GESTURE_INITIAL_PHASE
var _idle_phase: float = 0.0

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
var _event_bus: Node = null


func _ready() -> void:
	for grp: StringName in [&"professor_witt_npc", &"mentor_npcs", &"interactable"]:
		if not is_in_group(grp):
			add_to_group(grp)

	_configure_physics_nodes()
	_configure_hub_lamp()
	_mount_character_visual()
	_apply_shadow_hygiene(_visual_root)
	_apply_current_arm_pose()
	_connect_advisor_signals()
	_refresh_prompt_meta()


func _exit_tree() -> void:
	_disconnect_advisor_signals()
	_cached_player = null


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return

	var was_on_cooldown: bool = _support_cooldown_remaining > 0.0
	if _support_cooldown_remaining > 0.0:
		_support_cooldown_remaining = maxf(0.0, _support_cooldown_remaining - delta)
		if was_on_cooldown and _support_cooldown_remaining <= 0.0:
			_refresh_prompt_meta()

	var visual_dt: float = minf(delta, 0.1)
	if _talk_gesture_timer > 0.0:
		_talk_gesture_timer = maxf(0.0, _talk_gesture_timer - visual_dt)
		_talk_gesture_elapsed += visual_dt
	else:
		_talk_gesture_elapsed = 0.0

	_update_character_animation(visual_dt)


# ==============================================================================
# Public Cross-Track, Interaction & CyberDeck Guard Contracts
# ==============================================================================

func get_world_position() -> Vector3:
	return world_position


func can_interact(_actor: Variant = null) -> bool:
	return true


func get_interaction_key_hint() -> String:
	return KEY_HINT_INTERACT


func get_interaction_prompt() -> String:
	if _support_cooldown_remaining <= 0.0:
		return PROMPT_SUPPORT
	return PROMPT_ADVICE


## MANDATORY CyberDeck Guard: prevents CyberDeckAbility.gd:740-746 from falling back
## to interact() when optic_blind or any quickhack targets Witt's INTERACT_HACK area.
func apply_quickhack(
	_hack_id: StringName,
	_source: Variant = null,
	_params: Dictionary = {}
) -> bool:
	return false


func interact(player: Node = null) -> bool:
	_interaction_count += 1

	var care_granted: bool = false
	if _support_cooldown_remaining <= 0.0:
		care_granted = true
		var cd_sec: float = support_cooldown_sec if is_finite(support_cooldown_sec) else 45.0
		_support_cooldown_remaining = maxf(0.0, cd_sec)
		_grant_field_care_package(player)

	var advisor: Node = _get_autoload(&"ProfessorWittAdvisor")
	if advisor != null and advisor.has_method(&"deliver_in_person_advice"):
		advisor.call(&"deliver_in_person_advice", {
			"hub_location": hub_location,
			"npc_id": npc_id,
			"care_package_granted": care_granted,
			"cooldown_remaining_sec": ceili(_support_cooldown_remaining),
			"interaction_count": _interaction_count,
		})

	_start_talk_gesture(TALK_GESTURE_DURATION_SEC)
	_refresh_prompt_meta()
	return true


# ==============================================================================
# Public Diagnostic & Capture Staging Helpers
# ==============================================================================

func get_support_cooldown_remaining() -> float:
	return maxf(0.0, _support_cooldown_remaining)


func is_support_ready() -> bool:
	return _support_cooldown_remaining <= 0.0


func get_interaction_count() -> int:
	return _interaction_count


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
	var eye_y: float = origin.y + 1.65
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
# Field Care Package Economy Wiring
# ==============================================================================

func _grant_field_care_package(player: Node) -> void:
	var gs: Node = _get_autoload(&"GameState")
	var bus: Node = _get_autoload(&"EventBus")

	if gs != null:
		_sanitize_care_stat(gs, "hp", "max_hp", 100.0)
		_sanitize_care_stat(gs, "armor", "max_armor", 100.0)
		if gs.has_method(&"heal_player"):
			gs.call(&"heal_player", CARE_HP_RESTORE, CARE_ARMOR_RESTORE)
		_sync_player_local_vitals(player, gs)

		_sanitize_care_stat(gs, "cyber_ram", "max_cyber_ram", 8.0)
		if gs.has_method(&"restore_cyber_ram"):
			gs.call(&"restore_cyber_ram", CARE_RAM_RESTORE)

		var wid: StringName = SchemasScript.WEAPON_COIL_NAILER
		if "active_weapon_id" in gs:
			var raw_wid: Variant = gs.get("active_weapon_id")
			if raw_wid is StringName and (raw_wid as StringName) != &"":
				wid = raw_wid as StringName
		var weapon_specs: Dictionary = SchemasScript.get_default_weapon_specs()
		if weapon_specs.has(wid):
			var spec: SchemasScript.WeaponSpec = weapon_specs[wid] as SchemasScript.WeaponSpec
			if spec != null:
				if gs.has_method(&"set_weapon_ammo"):
					gs.call(&"set_weapon_ammo", wid, spec.mag_size, spec.max_reserve)
				if bus != null and bus.has_signal(&"weapon_switched"):
					bus.emit_signal(&"weapon_switched", wid, spec.mag_size, spec.max_reserve)

		if "grenade_count" in gs and "max_grenade_count" in gs:
			var cur_grenades: int = maxi(0, int(gs.get("grenade_count")))
			var max_grenades: int = maxi(1, int(gs.get("max_grenade_count")))
			var next_grenades: int = clampi(cur_grenades + 1, 0, max_grenades) if cur_grenades < max_grenades else max_grenades
			gs.set("grenade_count", next_grenades)
	elif player != null and is_instance_valid(player):
		_heal_player_local_fallback(player)

	var synth: Node = _get_autoload(&"AudioSynthesizer")
	if synth != null and synth.has_method(&"play_sfx"):
		synth.call(&"play_sfx", &"sfx_brightspace_chime", -3.0, 1.0)


func _sync_player_local_vitals(player: Node, gs: Node) -> void:
	if player == null or not is_instance_valid(player) or gs == null:
		return
	if "_local_hp" in player and "hp" in gs:
		var gs_hp: float = float(gs.get("hp"))
		if is_finite(gs_hp):
			player.set("_local_hp", gs_hp)
	if "_local_armor" in player and "armor" in gs:
		var gs_armor: float = float(gs.get("armor"))
		if is_finite(gs_armor):
			player.set("_local_armor", gs_armor)


func _sanitize_care_stat(gs: Node, prop: String, max_prop: String, default_max: float) -> void:
	if not (prop in gs):
		return
	var cur_val: float = float(gs.get(prop))
	var raw_max: float = float(gs.get(max_prop)) if (max_prop in gs) else default_max
	var safe_max: float = maxf(0.0, raw_max) if is_finite(raw_max) else default_max
	if not is_finite(cur_val):
		gs.set(prop, safe_max if (is_inf(cur_val) and cur_val > 0.0) else 0.0)
	elif cur_val < 0.0:
		gs.set(prop, 0.0)


func _heal_player_local_fallback(player: Node) -> void:
	if "_local_hp" in player and "_local_max_hp" in player:
		var raw_max_hp: float = float(player.get("_local_max_hp"))
		var max_hp: float = maxf(1.0, raw_max_hp) if is_finite(raw_max_hp) else 100.0
		var cur_hp: float = float(player.get("_local_hp"))
		var safe_hp: float = maxf(0.0, cur_hp) if is_finite(cur_hp) else (max_hp if (is_inf(cur_hp) and cur_hp > 0.0) else 0.0)
		player.set("_local_hp", clampf(safe_hp + CARE_HP_RESTORE, 0.0, max_hp))
	if "_local_armor" in player and "_local_max_armor" in player:
		var raw_max_armor: float = float(player.get("_local_max_armor"))
		var max_armor: float = maxf(0.0, raw_max_armor) if is_finite(raw_max_armor) else 100.0
		var cur_armor: float = float(player.get("_local_armor"))
		var safe_armor: float = maxf(0.0, cur_armor) if is_finite(cur_armor) else (max_armor if (is_inf(cur_armor) and cur_armor > 0.0) else 0.0)
		player.set("_local_armor", clampf(safe_armor + CARE_ARMOR_RESTORE, 0.0, max_armor))


# ==============================================================================
# Physics, Hub Lamp & Visual Model Assembly
# ==============================================================================

func _configure_physics_nodes() -> void:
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


func _configure_hub_lamp() -> void:
	if _mentor_lamp == null:
		return
	_mentor_lamp.light_color = LAMP_COLOR_WARM_2900K
	_mentor_lamp.light_volumetric_fog_energy = 0.25
	_mentor_lamp.shadow_enabled = false
	_mentor_lamp.distance_fade_enabled = true
	_mentor_lamp.omni_attenuation = 1.7
	if hub_location == HUB_JUNCTION_4B:
		_mentor_lamp.light_energy = 0.95
		_mentor_lamp.omni_range = 6.5
		_mentor_lamp.distance_fade_begin = 32.0
		_mentor_lamp.distance_fade_length = 14.0
	else:
		_mentor_lamp.light_energy = 1.15
		_mentor_lamp.omni_range = 7.5
		_mentor_lamp.distance_fade_begin = 42.0
		_mentor_lamp.distance_fade_length = 18.0


func _mount_character_visual() -> void:
	if _visual_root == null:
		_visual_root = Node3D.new()
		_visual_root.name = "VisualRoot"
		add_child(_visual_root)

	var existing: Node = _visual_root.get_node_or_null(MODEL_CONTAINER_NAME)
	if existing is Node3D:
		_visual_model = existing as Node3D
		_discover_articulated_pivots(_visual_model)
		return

	var built: Node3D = null
	var registry: Node = _get_autoload(&"AssetRegistry")
	if registry != null and registry.has_method(&"instantiate_visual"):
		var inst_var: Variant = registry.call(
			&"instantiate_visual",
			MODEL_ASSET_ID,
			Callable(self, "_build_procedural_fallback")
		)
		if is_instance_valid(inst_var) and inst_var is Node3D:
			built = inst_var as Node3D
		elif is_instance_valid(inst_var) and inst_var is Node:
			(inst_var as Node).free()

	if built == null and _is_glb_import_ready(MODEL_GLB_PATH):
		var glb_res: Resource = ResourceLoader.load(MODEL_GLB_PATH)
		if glb_res is PackedScene:
			var raw: Node = (glb_res as PackedScene).instantiate()
			if raw is Node3D:
				built = raw as Node3D
			elif raw != null:
				raw.free()

	if built == null:
		built = _build_procedural_fallback()

	built.name = MODEL_CONTAINER_NAME
	built.position = Vector3.ZERO
	built.rotation = Vector3.ZERO
	built.scale = Vector3.ONE
	_visual_root.add_child(built)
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
		for child: Node in cur.get_children():
			stack.append(child)

	if _torso_pivot != null:
		_torso_rest_pos = _torso_pivot.position if _torso_pivot.position.is_finite() else Vector3.ZERO
		_torso_rest_rot = _torso_pivot.rotation if _torso_pivot.rotation.is_finite() else Vector3.ZERO
	if _head_pivot != null:
		_head_rest_rot = _head_pivot.rotation if _head_pivot.rotation.is_finite() else Vector3.ZERO
	if _arm_l_pivot != null:
		_arm_l_rest_rot = _arm_l_pivot.rotation if _arm_l_pivot.rotation.is_finite() else Vector3.ZERO
	if _arm_r_pivot != null:
		_arm_r_rest_rot = _arm_r_pivot.rotation if _arm_r_pivot.rotation.is_finite() else Vector3.ZERO


func _apply_shadow_hygiene(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is GeometryInstance3D:
			(cur as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for child: Node in cur.get_children():
			stack.append(child)


func _build_procedural_fallback() -> Node3D:
	# Clean matte 1.78m academic fallback matching W1's exact articulated pivot layout
	# (-Z Forward, +X Right, +Y Up, grounded at Y = 0.000m, zero emissives).
	var root := Node3D.new()
	root.name = "WittProceduralFallback"

	var mat_skin := _make_matte_mat(Color(0.77, 0.56, 0.51, 1.0), 0.62, 0.0)
	var mat_hair := _make_matte_mat(Color(0.28, 0.23, 0.21, 1.0), 0.68, 0.0)
	var mat_tie_band := _make_matte_mat(Color(0.13, 0.12, 0.13, 1.0), 0.86, 0.0)
	var mat_shirt := _make_matte_mat(Color(0.72, 0.80, 0.88, 1.0), 0.80, 0.0)
	var mat_necktie := _make_matte_mat(Color(0.56, 0.58, 0.53, 1.0), 0.58, 0.0)
	var mat_slacks := _make_matte_mat(Color(0.16, 0.18, 0.21, 1.0), 0.84, 0.0)
	var mat_belt := _make_matte_mat(Color(0.15, 0.12, 0.11, 1.0), 0.52, 0.0)
	var mat_shoes := _make_matte_mat(Color(0.12, 0.10, 0.09, 1.0), 0.44, 0.0)

	# Grounded Legs & Oxfords (Y = 0.000 .. 0.990m)
	var legs_root := Node3D.new()
	legs_root.name = "LegsMesh"
	root.add_child(legs_root)

	for side_x: float in [-0.105, 0.105]:
		var leg_cyl := CylinderMesh.new()
		leg_cyl.top_radius = 0.088
		leg_cyl.bottom_radius = 0.068
		leg_cyl.height = 0.90
		leg_cyl.radial_segments = 14
		var leg_mi := _make_mesh_part(
			"Leg_%s" % ("R" if side_x > 0.0 else "L"),
			leg_cyl,
			mat_slacks,
			Vector3(side_x, 0.52, 0.0)
		)
		legs_root.add_child(leg_mi)

		var shoe_box := BoxMesh.new()
		shoe_box.size = Vector3(0.11, 0.085, 0.27)
		var shoe_mi := _make_mesh_part(
			"Shoe_%s" % ("R" if side_x > 0.0 else "L"),
			shoe_box,
			mat_shoes,
			Vector3(side_x, 0.0425, -0.04)
		)
		legs_root.add_child(shoe_mi)

	var pelvis_box := BoxMesh.new()
	pelvis_box.size = Vector3(0.35, 0.16, 0.21)
	legs_root.add_child(_make_mesh_part("Pelvis", pelvis_box, mat_slacks, Vector3(0.0, 0.92, 0.0)))

	# Articulated TorsoPivot at (0.0, 0.96, 0.0)
	var torso_pivot := Node3D.new()
	torso_pivot.name = "TorsoPivot"
	torso_pivot.position = Vector3(0.0, 0.96, 0.0)
	root.add_child(torso_pivot)

	var torso_mesh := Node3D.new()
	torso_mesh.name = "TorsoMesh"
	torso_pivot.add_child(torso_mesh)

	var belt_box := BoxMesh.new()
	belt_box.size = Vector3(0.365, 0.042, 0.225)
	torso_mesh.add_child(_make_mesh_part("Belt", belt_box, mat_belt, Vector3(0.0, 0.02, 0.0)))

	var chest_box := BoxMesh.new()
	chest_box.size = Vector3(0.41, 0.50, 0.23)
	torso_mesh.add_child(_make_mesh_part("ShirtTorso", chest_box, mat_shirt, Vector3(0.0, 0.27, 0.0)))

	var tie_blade := BoxMesh.new()
	tie_blade.size = Vector3(0.068, 0.39, 0.022)
	torso_mesh.add_child(_make_mesh_part("TieBlade", tie_blade, mat_necktie, Vector3(0.0, 0.28, -0.122)))

	var collar_cyl := CylinderMesh.new()
	collar_cyl.top_radius = 0.088
	collar_cyl.bottom_radius = 0.098
	collar_cyl.height = 0.065
	collar_cyl.radial_segments = 16
	torso_mesh.add_child(_make_mesh_part("Collar", collar_cyl, mat_shirt, Vector3(0.0, 0.52, 0.0)))

	# Articulated HeadPivot at local (0.0, 0.56, 0.0) -> world (0.0, 1.52, 0.0)
	var head_pivot := Node3D.new()
	head_pivot.name = "HeadPivot"
	head_pivot.position = Vector3(0.0, 0.56, 0.0)
	torso_pivot.add_child(head_pivot)

	var head_mesh := Node3D.new()
	head_mesh.name = "HeadMesh"
	head_pivot.add_child(head_mesh)

	var neck_cyl := CylinderMesh.new()
	neck_cyl.top_radius = 0.056
	neck_cyl.bottom_radius = 0.064
	neck_cyl.height = 0.11
	neck_cyl.radial_segments = 14
	head_mesh.add_child(_make_mesh_part("Neck", neck_cyl, mat_skin, Vector3(0.0, 0.01, 0.0)))

	var cranium := SphereMesh.new()
	cranium.radius = 0.105
	cranium.height = 0.232
	cranium.radial_segments = 20
	cranium.rings = 14
	var cranium_mi := _make_mesh_part("Cranium", cranium, mat_skin, Vector3(0.0, 0.144, -0.008))
	cranium_mi.scale = Vector3(0.76, 1.0, 0.96)
	head_mesh.add_child(cranium_mi)

	var hair_cap := SphereMesh.new()
	hair_cap.radius = 0.108
	hair_cap.height = 0.195
	hair_cap.radial_segments = 18
	hair_cap.rings = 12
	var hair_mi := _make_mesh_part("HairCrown", hair_cap, mat_hair, Vector3(0.0, 0.165, 0.012))
	hair_mi.scale = Vector3(0.77, 0.92, 0.96)
	head_mesh.add_child(hair_mi)

	var band_cyl := CylinderMesh.new()
	band_cyl.top_radius = 0.022
	band_cyl.bottom_radius = 0.022
	band_cyl.height = 0.020
	band_cyl.radial_segments = 12
	var band_mi := _make_mesh_part("PonytailBand", band_cyl, mat_tie_band, Vector3(0.0, 0.115, 0.105))
	band_mi.rotation_degrees = Vector3(50.0, 0.0, 0.0)
	head_mesh.add_child(band_mi)

	var plume_cyl := CylinderMesh.new()
	plume_cyl.top_radius = 0.024
	plume_cyl.bottom_radius = 0.016
	plume_cyl.height = 0.115
	plume_cyl.radial_segments = 12
	var plume_mi := _make_mesh_part("PonytailPlume", plume_cyl, mat_hair, Vector3(0.0, 0.068, 0.148))
	plume_mi.rotation_degrees = Vector3(-42.0, 0.0, 0.0)
	head_mesh.add_child(plume_mi)

	var sock_eye := Marker3D.new()
	sock_eye.name = "Socket_Eye"
	sock_eye.position = Vector3(0.0, 0.151, -0.095)
	head_pivot.add_child(sock_eye)

	var sock_head := Marker3D.new()
	sock_head.name = "Socket_Head"
	sock_head.position = Vector3(0.0, 0.260, 0.0)
	head_pivot.add_child(sock_head)

	# Articulated ArmLPivot (-X) & ArmRPivot (+X)
	for is_right: bool in [false, true]:
		var arm_pivot := Node3D.new()
		arm_pivot.name = "ArmRPivot" if is_right else "ArmLPivot"
		arm_pivot.position = Vector3(0.215 if is_right else -0.215, 0.485, 0.005)
		torso_pivot.add_child(arm_pivot)

		var arm_mesh := Node3D.new()
		arm_mesh.name = "ArmRMesh" if is_right else "ArmLMesh"
		arm_pivot.add_child(arm_mesh)

		var sleeve_cyl := CylinderMesh.new()
		sleeve_cyl.top_radius = 0.056
		sleeve_cyl.bottom_radius = 0.044
		sleeve_cyl.height = 0.56
		sleeve_cyl.radial_segments = 14
		arm_mesh.add_child(_make_mesh_part("Sleeve", sleeve_cyl, mat_shirt, Vector3(0.0, -0.28, 0.0)))

		var hand_box := BoxMesh.new()
		hand_box.size = Vector3(0.065, 0.12, 0.085)
		arm_mesh.add_child(_make_mesh_part("Hand", hand_box, mat_skin, Vector3(0.0, -0.61, -0.01)))

	var sock_interact := Marker3D.new()
	sock_interact.name = "Socket_Interact"
	sock_interact.position = Vector3(0.0, 1.35, -0.45)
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
# Natural Character Animation (Breathing, Maya Look-Tracking, Talk Gestures)
# ==============================================================================

func _update_character_animation(dt: float) -> void:
	_idle_phase = fmod(_idle_phase + dt * TAU * BREATH_FREQ_HZ, TAU)
	var breath_wave: float = 0.5 + 0.5 * sin(_idle_phase)
	var breath_y: float = BREATH_BOB_AMPLITUDE_M * breath_wave
	var breath_pitch: float = BREATH_CHEST_LIFT_RAD * breath_wave

	var target_torso_yaw: float = 0.0
	var target_head_yaw: float = 0.0
	var target_head_pitch: float = 0.0

	var player: Node3D = _find_player_node()
	if (
		player != null
		and is_inside_tree()
		and player.is_inside_tree()
		and global_position.is_finite()
		and player.global_position.is_finite()
		and absf(global_transform.basis.determinant()) > 1e-6
	):
		var max_radius: float = maxf(0.5, look_track_radius) if is_finite(look_track_radius) else 12.0
		var player_eye_y: float = 1.65
		if player.has_method(&"get_head_height"):
			var raw_h: Variant = player.call(&"get_head_height")
			if (raw_h is float or raw_h is int) and is_finite(float(raw_h)):
				player_eye_y = clampf(float(raw_h), 0.70, 2.05)
		var player_eye_world: Vector3 = player.global_position + Vector3(0.0, player_eye_y, 0.0)
		var npc_eye_world: Vector3 = global_position + Vector3(0.0, 1.67, 0.0)
		if _head_pivot != null and is_instance_valid(_head_pivot) and _head_pivot.is_inside_tree():
			if _head_pivot.global_position.is_finite():
				npc_eye_world = _head_pivot.global_position + Vector3(0.0, 0.15, 0.0)

		var delta_world: Vector3 = player_eye_world - npc_eye_world
		var world_horiz: float = Vector2(delta_world.x, delta_world.z).length()
		if is_finite(world_horiz) and world_horiz > 0.08 and world_horiz <= max_radius:
			var local_target: Vector3 = to_local(player_eye_world)
			var local_eye: Vector3 = to_local(npc_eye_world)
			var rel: Vector3 = local_target - local_eye
			if rel.is_finite():
				var rel_horiz: float = Vector2(rel.x, rel.z).length()
				if rel_horiz > 1e-4:
					var raw_yaw: float = atan2(-rel.x, -rel.z)
					if is_finite(raw_yaw) and absf(raw_yaw) <= LOOK_BACK_RELAX_RAD:
						target_torso_yaw = clampf(raw_yaw * 0.35, -TORSO_MAX_YAW_RAD, TORSO_MAX_YAW_RAD)
						var head_is_torso_child: bool = (
							_torso_pivot != null
							and _head_pivot != null
							and is_instance_valid(_torso_pivot)
							and is_instance_valid(_head_pivot)
							and _torso_pivot.is_ancestor_of(_head_pivot)
						)
						var desired_head_yaw: float = (raw_yaw - target_torso_yaw) if head_is_torso_child else raw_yaw
						target_head_yaw = clampf(desired_head_yaw, -HEAD_MAX_YAW_RAD, HEAD_MAX_YAW_RAD)
						var raw_pitch: float = atan2(rel.y, rel_horiz)
						if is_finite(raw_pitch):
							target_head_pitch = clampf(raw_pitch, -HEAD_MAX_PITCH_RAD, HEAD_MAX_PITCH_RAD)

	var look_w: float = clampf(dt * 5.2, 0.0, 1.0)
	_current_torso_yaw = lerp_angle(_current_torso_yaw, target_torso_yaw, look_w)
	_current_head_yaw = lerp_angle(_current_head_yaw, target_head_yaw, look_w)
	_current_head_pitch = lerpf(_current_head_pitch, target_head_pitch, look_w)

	# Natural relaxed asymmetric idle posture gently synced with breathing (zero stiff vertical poles)
	var breath_sway: float = sin(_idle_phase - 0.35)
	var breath_sway_l: float = sin(_idle_phase + 0.55)
	var target_arm_r_pitch: float = IDLE_ARM_R_PITCH_RAD + deg_to_rad(1.5) * breath_sway
	var target_arm_r_roll: float = IDLE_ARM_R_ROLL_RAD + deg_to_rad(0.5) * sin(_idle_phase)
	var target_arm_r_yaw: float = IDLE_ARM_R_YAW_RAD + deg_to_rad(1.0) * cos(_idle_phase * 0.5)
	var target_arm_l_pitch: float = IDLE_ARM_L_PITCH_RAD + deg_to_rad(1.2) * breath_sway_l
	var target_arm_l_roll: float = IDLE_ARM_L_ROLL_RAD - deg_to_rad(0.4) * sin(_idle_phase + 0.30)
	var target_arm_l_yaw: float = IDLE_ARM_L_YAW_RAD + deg_to_rad(0.8) * sin(_idle_phase * 0.5 + 1.1)
	var nod_pitch: float = 0.0
	var speak_torso_pitch: float = 0.0

	# Warm conversational mentoring gesture when interacting via [E] or nearby advisor_message
	if _talk_gesture_timer > 0.0:
		var fade_in: float = smoothstep(0.0, 0.28, _talk_gesture_elapsed)
		var fade_out: float = smoothstep(0.0, 0.55, _talk_gesture_timer)
		var speak_env: float = fade_in * fade_out
		var cadence: float = _gesture_phase + _talk_gesture_elapsed * 2.15
		target_arm_r_pitch += speak_env * (deg_to_rad(16.5) + deg_to_rad(4.5) * sin(cadence))
		target_arm_r_roll += speak_env * (deg_to_rad(2.0) + deg_to_rad(0.8) * cos(cadence * 0.85))
		target_arm_r_yaw += speak_env * (deg_to_rad(4.5) + deg_to_rad(2.2) * sin(cadence * 0.70 + 0.6))
		target_arm_l_pitch += speak_env * (deg_to_rad(6.5) + deg_to_rad(2.2) * sin(cadence * 0.80 + 1.4))
		target_arm_l_roll += speak_env * (-deg_to_rad(0.8) - deg_to_rad(0.5) * cos(cadence * 0.70))
		target_arm_l_yaw += speak_env * (-deg_to_rad(2.5) + deg_to_rad(1.5) * sin(cadence * 0.65 + 0.4))
		nod_pitch = speak_env * (-deg_to_rad(3.4) * sin(cadence * 1.15))
		speak_torso_pitch = speak_env * (deg_to_rad(1.1) * sin(cadence * 0.55))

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


func _connect_advisor_signals() -> void:
	_disconnect_advisor_signals()
	var bus: Node = _get_autoload(&"EventBus")
	if bus == null or not is_instance_valid(bus):
		return
	_event_bus = bus
	if _event_bus.has_signal(&"advisor_message") and not _event_bus.is_connected(&"advisor_message", _on_advisor_message):
		_event_bus.connect(&"advisor_message", _on_advisor_message)
	if _event_bus.has_signal(&"advisor_dismissed") and not _event_bus.is_connected(&"advisor_dismissed", _on_advisor_dismissed):
		_event_bus.connect(&"advisor_dismissed", _on_advisor_dismissed)


func _disconnect_advisor_signals() -> void:
	if _event_bus != null and is_instance_valid(_event_bus):
		if _event_bus.has_signal(&"advisor_message") and _event_bus.is_connected(&"advisor_message", _on_advisor_message):
			_event_bus.disconnect(&"advisor_message", _on_advisor_message)
		if _event_bus.has_signal(&"advisor_dismissed") and _event_bus.is_connected(&"advisor_dismissed", _on_advisor_dismissed):
			_event_bus.disconnect(&"advisor_dismissed", _on_advisor_dismissed)
	_event_bus = null


func _on_advisor_message(
	advisor_id: StringName,
	_expression: StringName,
	_line_text: String,
	_audio_clip_id: StringName,
	duration_sec: float
) -> void:
	if advisor_id != &"professor_witt":
		return
	if not _is_player_within_look_radius():
		return
	_start_talk_gesture(duration_sec)


func _on_advisor_dismissed() -> void:
	if _talk_gesture_timer > 0.35:
		_talk_gesture_timer = 0.35


func _start_talk_gesture(duration_sec: float) -> void:
	var safe_dur: float = clampf(
		duration_sec if is_finite(duration_sec) else TALK_GESTURE_DURATION_SEC,
		TALK_GESTURE_DURATION_SEC,
		TALK_GESTURE_MAX_SEC
	)
	if _talk_gesture_timer <= 0.0:
		_talk_gesture_elapsed = 0.0
		_gesture_phase = TALK_GESTURE_INITIAL_PHASE
	_talk_gesture_timer = maxf(_talk_gesture_timer, safe_dur)


func _is_player_within_look_radius() -> bool:
	var player: Node3D = _find_player_node()
	if (
		player == null
		or not is_inside_tree()
		or not player.is_inside_tree()
		or not global_position.is_finite()
		or not player.global_position.is_finite()
	):
		return false
	var max_radius: float = maxf(0.5, look_track_radius) if is_finite(look_track_radius) else 12.0
	var dist: float = global_position.distance_to(player.global_position)
	return is_finite(dist) and dist <= max_radius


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


func _refresh_prompt_meta() -> void:
	set_meta(&"interaction_label", get_interaction_prompt())


func _get_autoload(node_name: StringName) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + String(node_name))
