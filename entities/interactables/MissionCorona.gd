extends Node3D
## Volumetric Holographic Mission & Side-Op Corona (M4B-1).
## Renders with per-instance duplicated res://shaders/hologram_ui.gdshader
## (Boilermaker Gold #FFB81C for Story Missions; Electric Cyan #26E0FF for Side-Ops).
## Players can walk or drive into TriggerArea (layer 0x80, mask 0x06) or press [E].

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const HOLOGRAM_SHADER = preload("res://shaders/hologram_ui.gdshader")
const ARCH_PRIMITIVES_PATH: String = "res://procgen/ArchPrimitives.gd"

const COLOR_STORY_GOLD: Color = Color(1.0, 0.721569, 0.109804, 0.85)
const COLOR_STORY_SECONDARY: Color = Color(0.149020, 0.878431, 1.0, 0.80)
const COLOR_SIDEOP_CYAN: Color = Color(0.149020, 0.878431, 1.0, 0.85)
const COLOR_SIDEOP_SECONDARY: Color = Color(1.0, 0.721569, 0.109804, 0.80)

signal corona_triggered(mission_id: StringName, is_side_op: bool, actor: Node)
signal corona_active_changed(active: bool)

@export var mission_id: StringName = &"M01_dead_week_wakeup":
	set(value):
		mission_id = value
		_refresh_prompt_meta()

@export var is_side_op: bool = false:
	set(value):
		is_side_op = value
		_apply_visual_palette()
		_refresh_prompt_meta()

@export var corona_label: String = "":
	set(value):
		corona_label = value
		_refresh_prompt_meta()

@export var corona_active: bool = true:
	set(value):
		var changed: bool = (corona_active != value)
		corona_active = value
		_apply_active_state(value, changed)

@export var auto_trigger_on_enter: bool = true
@export var trigger_cooldown_sec: float = 1.5
@export var side_op_variant_index: int = 0
@export var corona_radius: float = 1.85
@export var corona_height: float = 3.4

@onready var _visual_root: Node3D = get_node_or_null("VisualRoot") as Node3D
@onready var _outer_cylinder: MeshInstance3D = get_node_or_null("VisualRoot/OuterCylinder") as MeshInstance3D
@onready var _inner_ring: MeshInstance3D = get_node_or_null("VisualRoot/InnerRing") as MeshInstance3D
@onready var _ground_ring: MeshInstance3D = get_node_or_null("VisualRoot/GroundRing") as MeshInstance3D
@onready var _pillar_emblem: MeshInstance3D = get_node_or_null("VisualRoot/PillarEmblem") as MeshInstance3D
@onready var _corona_light: OmniLight3D = get_node_or_null("CoronaLight") as OmniLight3D
@onready var _trigger_area: Area3D = get_node_or_null("TriggerArea") as Area3D
@onready var _trigger_shape: CollisionShape3D = get_node_or_null("TriggerArea/TriggerShape") as CollisionShape3D

var _holo_material: ShaderMaterial = null
var _retrigger_cooldown: float = 0.0
var _anim_time: float = 0.0
var _base_hdr_boost: float = 3.4
var _prompt_owned: bool = false
var _bus_connected: bool = false


func _ready() -> void:
	if not is_in_group(&"interactable"):
		add_to_group(&"interactable")
	if not is_in_group(&"mission_coronas"):
		add_to_group(&"mission_coronas")

	if _trigger_area != null:
		PhysicsLayersScript.configure_interactable(_trigger_area)
		if not _trigger_area.is_in_group(&"interactable"):
			_trigger_area.add_to_group(&"interactable")
		if not _trigger_area.body_entered.is_connected(_on_trigger_body_entered):
			_trigger_area.body_entered.connect(_on_trigger_body_entered)
		if not _trigger_area.body_exited.is_connected(_on_trigger_body_exited):
			_trigger_area.body_exited.connect(_on_trigger_body_exited)

	if _corona_light != null:
		_corona_light.shadow_enabled = false
		_corona_light.distance_fade_enabled = true

	_ensure_unique_hologram_material()
	_build_procedural_emblem_mesh()
	_apply_geometry_dimensions()
	_apply_visual_palette()
	_apply_active_state(corona_active, false)
	_refresh_prompt_meta()
	_connect_event_bus()


func _exit_tree() -> void:
	_clear_owned_prompt()
	_disconnect_event_bus()


func _process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	var dt: float = minf(delta, 0.25)

	if _retrigger_cooldown > 0.0:
		_retrigger_cooldown = maxf(0.0, _retrigger_cooldown - dt)

	if not corona_active:
		return

	_anim_time += dt
	if _inner_ring != null:
		_inner_ring.rotate_y(dt * 0.95)
		_inner_ring.position.y = 1.55 + sin(_anim_time * 1.8) * 0.10
	if _ground_ring != null:
		_ground_ring.rotate_y(-dt * 0.45)
	if _pillar_emblem != null:
		_pillar_emblem.rotate_y(dt * 1.45)
		_pillar_emblem.position.y = 1.85 + sin(_anim_time * 2.4) * 0.16
	if _holo_material != null:
		var pulse: float = 1.0 + 0.10 * sin(_anim_time * 3.2)
		_holo_material.set_shader_parameter(&"hdr_boost", _base_hdr_boost * pulse)
	if _corona_light != null:
		_corona_light.light_energy = (2.2 if not is_side_op else 2.0) + 0.25 * sin(_anim_time * 3.2)


# ==============================================================================
# Public API (SCOPE.md + E2E + PlayerController Parity)
# ==============================================================================

func configure(id: StringName, side_op: bool = false, label: String = "") -> void:
	mission_id = id
	is_side_op = side_op
	corona_label = label
	_apply_visual_palette()
	_refresh_prompt_meta()


func set_corona_active(active: bool) -> void:
	corona_active = active


func is_corona_active() -> bool:
	return corona_active


func is_active() -> bool:
	return corona_active


func get_hologram_material() -> ShaderMaterial:
	_ensure_unique_hologram_material()
	return _holo_material


func get_key_hint() -> String:
	return "[E]"


func get_prompt_text() -> String:
	if not corona_active:
		return ""
	var display: String = _resolve_display_label()
	if is_side_op:
		return "Start Side-Op: %s" % display
	return "Start Mission: %s" % display


func get_interaction_prompt() -> String:
	return get_prompt_text()


func can_interact(_actor: Variant = null) -> bool:
	if typeof(_actor) != TYPE_NIL and (not is_instance_valid(_actor) or not (_actor is Node)):
		return false
	if not corona_active or _retrigger_cooldown > 0.0 or mission_id == &"":
		return false
	if not is_side_op:
		var mm: Node = _get_autoload(&"MissionManager")
		if mm != null and mm.has_method(&"get_current_mission_id"):
			var cur_id: StringName = StringName(str(mm.call(&"get_current_mission_id")))
			if cur_id == mission_id:
				return false
		else:
			var gs: Node = _get_autoload(&"GameState")
			if gs != null and StringName(str(gs.get(&"current_mission_id"))) == mission_id:
				return false
	else:
		var mm_side: Node = _get_autoload(&"MissionManager")
		if mm_side != null:
			var active_side: Variant = mm_side.get(&"active_side_activity_id")
			if active_side != null and StringName(str(active_side)) == mission_id:
				return false
	return true


func interact(actor: Variant = null) -> bool:
	if not can_interact(actor):
		return false

	var resolved_actor: Node = null
	if typeof(actor) != TYPE_NIL:
		if not is_instance_valid(actor) or not (actor is Node):
			return false
		resolved_actor = actor as Node

	_retrigger_cooldown = maxf(0.0, trigger_cooldown_sec)
	var mm: Node = _get_autoload(&"MissionManager")
	if mm != null:
		var started_ok: bool = true
		if is_side_op:
			if mm.has_method(&"start_side_activity"):
				var max_args: int = _get_method_max_args(mm, &"start_side_activity")
				if side_op_variant_index > 0 and max_args >= 2:
					started_ok = bool(mm.call(&"start_side_activity", mission_id, side_op_variant_index))
				else:
					started_ok = bool(mm.call(&"start_side_activity", mission_id))
		else:
			if mm.has_method(&"start_mission"):
				started_ok = bool(mm.call(&"start_mission", mission_id))
		if not started_ok:
			_retrigger_cooldown = 0.0
			return false

	corona_triggered.emit(mission_id, is_side_op, resolved_actor)
	_clear_owned_prompt()
	if not is_side_op:
		set_corona_active(false)
	return true


# ==============================================================================
# Internal Helpers
# ==============================================================================

func _ensure_unique_hologram_material() -> void:
	if _holo_material == null or _holo_material.shader != HOLOGRAM_SHADER:
		var base_mat: ShaderMaterial = null
		if _outer_cylinder != null and _outer_cylinder.material_override is ShaderMaterial:
			base_mat = (_outer_cylinder.material_override as ShaderMaterial).duplicate() as ShaderMaterial

		if base_mat == null:
			base_mat = ShaderMaterial.new()
		base_mat.shader = HOLOGRAM_SHADER
		_holo_material = base_mat

	for mesh_node: MeshInstance3D in [_outer_cylinder, _inner_ring, _ground_ring, _pillar_emblem]:
		if mesh_node != null:
			if mesh_node.material_override != _holo_material:
				mesh_node.material_override = _holo_material
			mesh_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mesh_node.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


func _build_procedural_emblem_mesh() -> void:
	if _pillar_emblem == null:
		return
	if not ResourceLoader.exists(ARCH_PRIMITIVES_PATH):
		return
	var arch_res: Resource = ResourceLoader.load(ARCH_PRIMITIVES_PATH)
	if not (arch_res is Script):
		return
	var arch_scr: Script = arch_res as Script
	var st_var: Variant = arch_scr.call(&"begin_surface")
	if not (st_var is SurfaceTool):
		return
	var st: SurfaceTool = st_var as SurfaceTool
	var vc_bot: Color = arch_scr.call(&"encode_vcolor", 0.90, 0.0, 0.0, 0.0) as Color
	var vc_top: Color = arch_scr.call(&"encode_vcolor", 1.0, 0.0, 0.0, 0.0) as Color

	# Upper & lower faceted diamond beacon halves (octahedral Purdue chevron emblem)
	arch_scr.call(
		&"add_tapered_prism",
		st, Vector3(0.0, 0.0, 0.0), Vector2(0.46, 0.46), Vector2(0.03, 0.03), 0.56, vc_bot, vc_top, 1.0
	)
	var inv_basis: Basis = Basis(Vector3.RIGHT, PI)
	arch_scr.call(
		&"add_tapered_prism",
		st, Vector3(0.0, 0.0, 0.0), Vector2(0.46, 0.46), Vector2(0.03, 0.03), 0.56, vc_bot, vc_top, 1.0, inv_basis
	)
	# Horizontal precision halo fins flanking the emblem
	arch_scr.call(&"add_box", st, Vector3(0.0, 0.0, 0.0), Vector3(0.92, 0.06, 0.10), vc_bot, vc_top)
	arch_scr.call(&"add_box", st, Vector3(0.0, 0.0, 0.0), Vector3(0.10, 0.06, 0.92), vc_bot, vc_top)

	var built_var: Variant = arch_scr.call(&"commit_surface", st, _holo_material, null, false, 35.0)
	if built_var is ArrayMesh:
		var built_mesh: ArrayMesh = built_var as ArrayMesh
		if built_mesh.get_surface_count() > 0:
			_pillar_emblem.mesh = built_mesh


func _apply_geometry_dimensions() -> void:
	var safe_r: float = clampf(corona_radius if is_finite(corona_radius) else 1.85, 0.6, 8.0)
	var safe_h: float = clampf(corona_height if is_finite(corona_height) else 3.4, 1.5, 10.0)
	if _outer_cylinder != null and _outer_cylinder.mesh is CylinderMesh:
		var cyl: CylinderMesh = (_outer_cylinder.mesh as CylinderMesh).duplicate() as CylinderMesh
		cyl.top_radius = safe_r
		cyl.bottom_radius = safe_r
		cyl.height = safe_h
		cyl.cap_top = false
		cyl.cap_bottom = false
		_outer_cylinder.mesh = cyl
		_outer_cylinder.position.y = safe_h * 0.5 + 0.02
	if _trigger_shape != null and _trigger_shape.shape is CylinderShape3D:
		var cshape: CylinderShape3D = (_trigger_shape.shape as CylinderShape3D).duplicate() as CylinderShape3D
		cshape.radius = maxf(safe_r + 0.55, 2.0)
		cshape.height = maxf(safe_h + 0.1, 3.0)
		_trigger_shape.shape = cshape
		_trigger_shape.position.y = cshape.height * 0.5


func _apply_visual_palette() -> void:
	_ensure_unique_hologram_material()
	if _holo_material == null:
		return

	if is_side_op:
		_base_hdr_boost = 3.2
		_holo_material.set_shader_parameter(&"holo_primary", COLOR_SIDEOP_CYAN)
		_holo_material.set_shader_parameter(&"holo_secondary", COLOR_SIDEOP_SECONDARY)
		_holo_material.set_shader_parameter(&"fresnel_power", 2.2)
		_holo_material.set_shader_parameter(&"scanline_density", 95.0)
		_holo_material.set_shader_parameter(&"glitch_rate", 0.18)
		_holo_material.set_shader_parameter(&"contact_glow_width", 0.45)
		_holo_material.set_shader_parameter(&"hdr_boost", _base_hdr_boost)
		if _corona_light != null:
			_corona_light.light_color = Color(COLOR_SIDEOP_CYAN.r, COLOR_SIDEOP_CYAN.g, COLOR_SIDEOP_CYAN.b, 1.0)
			_corona_light.light_energy = 2.0
	else:
		_base_hdr_boost = 3.4
		_holo_material.set_shader_parameter(&"holo_primary", COLOR_STORY_GOLD)
		_holo_material.set_shader_parameter(&"holo_secondary", COLOR_STORY_SECONDARY)
		_holo_material.set_shader_parameter(&"fresnel_power", 2.4)
		_holo_material.set_shader_parameter(&"scanline_density", 85.0)
		_holo_material.set_shader_parameter(&"glitch_rate", 0.22)
		_holo_material.set_shader_parameter(&"contact_glow_width", 0.45)
		_holo_material.set_shader_parameter(&"hdr_boost", _base_hdr_boost)
		if _corona_light != null:
			_corona_light.light_color = Color(COLOR_STORY_GOLD.r, COLOR_STORY_GOLD.g, COLOR_STORY_GOLD.b, 1.0)
			_corona_light.light_energy = 2.2


func _apply_active_state(active: bool, emit_signal_flag: bool) -> void:
	visible = active
	if _visual_root != null:
		_visual_root.visible = active
	if _corona_light != null:
		_corona_light.visible = active
	if _trigger_area != null:
		_trigger_area.set_deferred(&"monitoring", active)
		_trigger_area.set_deferred(&"monitorable", active)
	if _trigger_shape != null:
		_trigger_shape.set_deferred(&"disabled", not active)
	if not active:
		_clear_owned_prompt()
	_refresh_prompt_meta()
	if emit_signal_flag:
		corona_active_changed.emit(active)


func _on_trigger_body_entered(body: Node3D) -> void:
	if not corona_active or not _is_valid_player_actor(body):
		return
	_push_owned_prompt()
	if auto_trigger_on_enter and can_interact(body):
		if not is_side_op and _is_different_story_mission_active():
			return
		interact(body)


func _on_trigger_body_exited(body: Node3D) -> void:
	if _is_valid_player_actor(body):
		_clear_owned_prompt()


func _is_valid_player_actor(body: Variant) -> bool:
	if typeof(body) != TYPE_OBJECT or not is_instance_valid(body) or not (body is Node):
		return false
	var node: Node = body as Node
	if node.is_in_group(&"player"):
		return true
	if node is CharacterBody3D and PhysicsLayersScript.is_in_layer(node as CollisionObject3D, PhysicsLayersScript.PLAYER_BODY):
		return true
	if node is VehicleBody3D or node.is_in_group(&"vehicles"):
		if node.has_method(&"get_driver"):
			var drv: Variant = node.call(&"get_driver")
			return typeof(drv) == TYPE_OBJECT and is_instance_valid(drv)
		if node.has_method(&"is_occupied"):
			return bool(node.call(&"is_occupied"))
		var gs: Node = _get_autoload(&"GameState")
		if gs != null and bool(gs.get(&"is_in_vehicle")):
			var active_vid: Variant = gs.get(&"active_vehicle_id")
			var body_vid: Variant = node.get(&"vehicle_spec_id")
			if active_vid != null and body_vid != null and StringName(str(active_vid)) == StringName(str(body_vid)):
				return true
		return false
	return false


func _is_different_story_mission_active() -> bool:
	var cur_id: StringName = &""
	var mm: Node = _get_autoload(&"MissionManager")
	if mm != null and mm.has_method(&"get_current_mission_id"):
		cur_id = StringName(str(mm.call(&"get_current_mission_id")))
	else:
		var gs: Node = _get_autoload(&"GameState")
		if gs != null:
			cur_id = StringName(str(gs.get(&"current_mission_id")))
	return cur_id != &"" and cur_id != mission_id


func _on_bus_mission_started(started_id: StringName, _title: String, _objective: String) -> void:
	if not is_side_op and started_id == mission_id and corona_active:
		set_corona_active(false)


func _connect_event_bus() -> void:
	if _bus_connected:
		return
	var bus: Node = _get_autoload(&"EventBus")
	if bus != null and bus.has_signal(&"mission_started"):
		if not bus.is_connected(&"mission_started", _on_bus_mission_started):
			bus.connect(&"mission_started", _on_bus_mission_started)
		_bus_connected = true


func _disconnect_event_bus() -> void:
	if not _bus_connected:
		return
	var bus: Node = _get_autoload(&"EventBus")
	if bus != null and bus.has_signal(&"mission_started"):
		if bus.is_connected(&"mission_started", _on_bus_mission_started):
			bus.disconnect(&"mission_started", _on_bus_mission_started)
	_bus_connected = false


func _resolve_display_label() -> String:
	if not corona_label.strip_edges().is_empty():
		return corona_label.strip_edges()
	var raw: String = String(mission_id)
	if raw.is_empty():
		return "Mission"
	return raw.replace("_", " ").capitalize()


func _refresh_prompt_meta() -> void:
	set_meta(&"interaction_label", get_prompt_text())


func _push_owned_prompt() -> void:
	var text: String = get_prompt_text()
	_refresh_prompt_meta()
	if text.is_empty():
		return
	var bus: Node = _get_autoload(&"EventBus")
	if bus != null and bus.has_signal(&"interaction_prompt_changed"):
		bus.emit_signal(&"interaction_prompt_changed", true, get_key_hint(), text)
		_prompt_owned = true


func _clear_owned_prompt() -> void:
	if not _prompt_owned:
		return
	_prompt_owned = false
	var bus: Node = _get_autoload(&"EventBus")
	if bus != null and bus.has_signal(&"interaction_prompt_changed"):
		bus.emit_signal(&"interaction_prompt_changed", false, "", "")


func _get_autoload(node_name: StringName) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + String(node_name))


static func _get_method_max_args(obj: Object, method_name: StringName) -> int:
	if obj == null or not is_instance_valid(obj):
		return 0
	var target: String = String(method_name)
	for m: Dictionary in obj.get_method_list():
		if str(m.get("name", "")) == target:
			var args_var: Variant = m.get("args", [])
			if args_var is Array:
				return (args_var as Array).size()
	return 0
