extends Node3D
## Purdue Blue-Light Emergency Callbox (M4B-1).
## Iconic cobalt-blue emergency stanchion with pulsing blue strobe beacon.
## [E] initiates a 2.5s hack channel (cancellable on move > 4.5m or explicit cancel)
## that wipes -3★ Heat (clamped at 0★), breaks Panopticon optical lock, plays
## sfx_callbox_wipe, and enters a 90.0s cooldown.
## IMPORTANT: ZERO descendant nodes may contain "bluelightcallbox" or "callbox" in name.

const PhysicsLayersScript = preload("res://core/PhysicsLayers.gd")
const SchemasScript = preload("res://core/Schemas.gd")
const MATERIAL_LIBRARY_PATH: String = "res://materials/MaterialLibrary.gd"
const ARCH_PRIMITIVES_PATH: String = "res://procgen/ArchPrimitives.gd"

const DEFAULT_COOLDOWN_SEC: float = 90.0
const DEFAULT_CHANNEL_DURATION_SEC: float = 2.5
const DEFAULT_HEAT_STARS_TO_REMOVE: int = 3
const CHANNEL_MAX_DISTANCE_M: float = 4.5
const OPTIONAL_GLB_ASSET_ID: StringName = &"prop_bluelight_callbox"
const OPTIONAL_GLB_PATH: String = "res://assets/models/prop_bluelight_callbox.glb"

const COLOR_BEACON_READY: Color = Color(0.10, 0.48, 1.0, 1.0)
const COLOR_BEACON_CHANNEL: Color = Color(0.15, 0.88, 1.0, 1.0)
const COLOR_BEACON_GOLD_PULSE: Color = Color(1.0, 0.721569, 0.109804, 1.0)
const COLOR_BEACON_COOLDOWN: Color = Color(0.85, 0.46, 0.10, 1.0)

signal channel_started(callbox_id: StringName, actor: Node)
signal channel_progress_updated(callbox_id: StringName, progress: float)
signal channel_canceled(callbox_id: StringName, reason: StringName)
signal heat_wipe_completed(callbox_id: StringName, world_pos: Vector3, stars_before: int, stars_after: int)

@export var callbox_id: StringName = &"callbox_00"
@export var cooldown_sec: float = DEFAULT_COOLDOWN_SEC
@export var channel_duration_sec: float = DEFAULT_CHANNEL_DURATION_SEC
@export var heat_stars_to_remove: int = DEFAULT_HEAT_STARS_TO_REMOVE

var cooldown_remaining: float = 0.0
var is_channeling: bool = false
var channel_elapsed: float = 0.0
var channel_progress: float = 0.0

var on_cooldown: bool:
	get:
		return is_on_cooldown()

@onready var _visual_root: Node3D = get_node_or_null("VisualRoot") as Node3D
@onready var _stanchion_mesh: MeshInstance3D = get_node_or_null("VisualRoot/StanchionMesh") as MeshInstance3D
@onready var _beacon_dome_mesh: MeshInstance3D = get_node_or_null("VisualRoot/BeaconDomeMesh") as MeshInstance3D
@onready var _panel_glow_mesh: MeshInstance3D = get_node_or_null("VisualRoot/PanelGlowMesh") as MeshInstance3D
@onready var _beacon_light: OmniLight3D = get_node_or_null("BeaconLight") as OmniLight3D
@onready var _body_collider: StaticBody3D = get_node_or_null("BodyCollider") as StaticBody3D
@onready var _interact_area: Area3D = get_node_or_null("InteractArea") as Area3D

var _dome_mat: StandardMaterial3D = null
var _panel_mat: StandardMaterial3D = null
var _glb_dome_mesh: MeshInstance3D = null
var _glb_oled_mesh: MeshInstance3D = null
var _channel_actor: Variant = null
var _has_channel_actor: bool = false
var _player_in_range: bool = false
var _prompt_owned: bool = false
var _last_prompt_emitted: String = ""
var _strobe_time: float = 0.0


func _ready() -> void:
	for grp: StringName in [&"interactable", &"hackable", &"blue_light_callboxes", &"callboxes"]:
		if not is_in_group(grp):
			add_to_group(grp)

	if _body_collider != null:
		PhysicsLayersScript.configure_static(_body_collider)
		if not _body_collider.is_in_group(&"interactable"):
			_body_collider.add_to_group(&"interactable")

	if _interact_area != null:
		PhysicsLayersScript.configure_interactable(_interact_area)
		if not _interact_area.is_in_group(&"interactable"):
			_interact_area.add_to_group(&"interactable")
		if not _interact_area.body_entered.is_connected(_on_interact_body_entered):
			_interact_area.body_entered.connect(_on_interact_body_entered)
		if not _interact_area.body_exited.is_connected(_on_interact_body_exited):
			_interact_area.body_exited.connect(_on_interact_body_exited)

	if _beacon_light != null:
		_beacon_light.shadow_enabled = false
		_beacon_light.distance_fade_enabled = true
		_beacon_light.light_volumetric_fog_energy = 0.65

	_setup_instance_materials()
	_build_procedural_stanchion()
	_try_mount_imported_glb_override()
	_update_visual_state(0.0)
	_refresh_prompt_meta()
	_register_with_director()


func _exit_tree() -> void:
	_clear_owned_prompt()
	_unregister_with_director()


func _physics_process(delta: float) -> void:
	if not is_finite(delta) or delta <= 0.0:
		return
	# Honor 0.25s and 0.5s simulation slices cleanly (never clamp to 0.1!).
	var dt: float = minf(delta, 10.0)

	var was_on_cd: bool = cooldown_remaining > 1e-4
	if cooldown_remaining > 0.0:
		cooldown_remaining = maxf(0.0, cooldown_remaining - dt)
		if was_on_cd and cooldown_remaining <= 1e-4:
			cooldown_remaining = 0.0
			_refresh_prompt_meta()
			if _player_in_range:
				_push_owned_prompt()

	if is_channeling:
		if _should_auto_cancel_channel():
			cancel_hack_channel(&"out_of_range")
		else:
			channel_elapsed += dt
			var dur: float = maxf(channel_duration_sec, 0.01)
			channel_progress = clampf(channel_elapsed / dur, 0.0, 1.0)
			channel_progress_updated.emit(callbox_id, channel_progress)
			_refresh_prompt_meta()
			if _player_in_range:
				_push_owned_prompt()
			if channel_elapsed + 1e-4 >= channel_duration_sec:
				complete_heat_wipe()
	elif _player_in_range and is_on_cooldown():
		_refresh_prompt_meta()
		_push_owned_prompt()

	_update_visual_state(dt)


# ==============================================================================
# Public API — Channeling, Immediate Wipe, Quickhack & Queries
# ==============================================================================

func get_cooldown_remaining() -> float:
	return maxf(0.0, cooldown_remaining)


func is_on_cooldown() -> bool:
	return cooldown_remaining > 1e-4


func get_channel_progress() -> float:
	return channel_progress


func get_is_channeling() -> bool:
	return is_channeling


func get_key_hint() -> String:
	return "[E]"


func get_prompt_text() -> String:
	if is_on_cooldown():
		return "Blue-Light Callbox Rebooting (%ds)" % int(ceil(cooldown_remaining))
	if is_channeling:
		var pct: int = clampi(int(roundf(channel_progress * 100.0)), 0, 100)
		return "Spoofing Blue-Light Relay... %d%%" % pct
	return "Hack Blue-Light Callbox (-3★ Heat)"


func get_interaction_prompt() -> String:
	return get_prompt_text()


func can_interact(_actor: Variant = null) -> bool:
	if typeof(_actor) != TYPE_NIL and (not is_instance_valid(_actor) or not (_actor is Node)):
		return false
	return not is_on_cooldown() and not is_channeling


func interact(actor: Variant = null) -> bool:
	return begin_hack_channel(actor)


func begin_channel(actor: Variant = null) -> bool:
	return begin_hack_channel(actor)


func begin_hack_channel(actor: Variant = null) -> bool:
	var resolved_actor: Node = null
	var has_actor: bool = false
	if typeof(actor) != TYPE_NIL:
		if not is_instance_valid(actor) or not (actor is Node):
			return false
		var actor_node: Node = actor as Node
		if actor_node.is_queued_for_deletion():
			return false
		resolved_actor = actor_node
		has_actor = true

	if is_on_cooldown():
		_play_sfx_3d(&"hack_error", -2.0)
		_refresh_prompt_meta()
		if _player_in_range:
			_push_owned_prompt()
		return false

	if is_channeling:
		return true

	is_channeling = true
	channel_elapsed = 0.0
	channel_progress = 0.0
	_channel_actor = resolved_actor
	_has_channel_actor = has_actor

	_play_sfx_3d(&"sfx_quickhack_select", -3.0)
	channel_started.emit(callbox_id, resolved_actor)
	_refresh_prompt_meta()
	if _player_in_range:
		_push_owned_prompt()

	if channel_duration_sec <= 0.0:
		return complete_heat_wipe()
	return true


func cancel_channel(_actor: Variant = null) -> void:
	cancel_hack_channel(&"cancelled")


func interrupt_channel(_actor: Variant = null) -> void:
	cancel_hack_channel(&"interrupted")


func cancel_hack_channel(reason: StringName = &"cancelled") -> void:
	var was_active: bool = is_channeling
	is_channeling = false
	channel_elapsed = 0.0
	channel_progress = 0.0
	_channel_actor = null
	_has_channel_actor = false

	if was_active:
		_play_sfx_3d(&"hack_error", -3.0)
		channel_canceled.emit(callbox_id, reason)
	_refresh_prompt_meta()
	if _player_in_range:
		_push_owned_prompt()
	_update_visual_state(0.0)


func complete_heat_wipe() -> bool:
	return _execute_heat_wipe(true, &"callbox_heat_wipe")


func complete_channel() -> bool:
	return _execute_heat_wipe(true, &"callbox_heat_wipe")


func complete_hack(_actor: Variant = null) -> bool:
	return _execute_heat_wipe(true, &"callbox_heat_wipe")


func trigger_heat_wipe() -> bool:
	return _execute_heat_wipe(true, &"callbox_heat_wipe")


func receive_quickhack(hack_id: StringName = &"hack_optic_blind", source: Variant = null) -> bool:
	return _handle_quickhack(hack_id, source, true)


func apply_quickhack(
	hack_id: StringName = &"hack_optic_blind",
	source: Variant = null,
	_params: Dictionary = {}
) -> bool:
	# CyberDeckAbility emits EventBus.hack_executed itself on true return -> emit_bus = false
	return _handle_quickhack(hack_id, source, false)


# ==============================================================================
# Core Heat-Wipe & Quickhack Execution
# ==============================================================================

func _handle_quickhack(hack_id: StringName, _source: Variant, emit_bus: bool) -> bool:
	if is_on_cooldown():
		_play_sfx_3d(&"hack_error", -2.0)
		return false

	var resolved_id: StringName = hack_id if hack_id != &"" else SchemasScript.HACK_OPTIC_BLIND
	var supported: bool = (
		resolved_id == SchemasScript.HACK_OPTIC_BLIND
		or resolved_id == SchemasScript.HACK_SHORT_CIRCUIT
	)
	if not supported:
		_play_sfx_3d(&"hack_error", -2.0)
		return false

	return _execute_heat_wipe(emit_bus, resolved_id)


func _execute_heat_wipe(emit_hack_event: bool, hack_action: StringName) -> bool:
	if is_on_cooldown():
		return false

	is_channeling = false
	channel_elapsed = 0.0
	channel_progress = 0.0
	_channel_actor = null
	_has_channel_actor = false

	var gs: Node = _get_autoload(&"GameState")
	var director: Node = _get_autoload(&"CampusDirector")
	var stars_before: int = 0
	if gs != null:
		stars_before = int(gs.get(&"heat_stars"))
	elif director != null and director.has_method(&"get_heat_stars"):
		stars_before = int(director.call(&"get_heat_stars"))

	var remove_stars: int = maxi(0, heat_stars_to_remove)
	if director != null and director.has_method(&"reduce_heat_stars"):
		director.call(&"reduce_heat_stars", remove_stars)
	elif gs != null and gs.has_method(&"set_heat_score"):
		var target_stars: int = maxi(0, stars_before - remove_stars)
		var target_score: float = SchemasScript.HEAT_STAR_THRESHOLDS[target_stars]
		gs.call(&"set_heat_score", target_score)

	# Clear Bell Tower Panopticon optical lock cleanly when breaking heat
	if gs != null:
		gs.set(&"panopticon_lock_progress", 0.0)
	if director != null and director.has_method(&"set_panopticon_lock"):
		director.call(&"set_panopticon_lock", false, 0.0)

	var stars_after: int = 0
	if gs != null:
		stars_after = int(gs.get(&"heat_stars"))
	elif director != null and director.has_method(&"get_heat_stars"):
		stars_after = int(director.call(&"get_heat_stars"))

	cooldown_remaining = maxf(0.0, cooldown_sec)
	_play_sfx_3d(&"sfx_callbox_wipe", 0.0)

	if emit_hack_event:
		var bus: Node = _get_autoload(&"EventBus")
		if bus != null and bus.has_signal(&"hack_executed"):
			bus.emit_signal(&"hack_executed", self, hack_action)

	heat_wipe_completed.emit(callbox_id, global_position, stars_before, stars_after)
	_refresh_prompt_meta()
	if _player_in_range:
		_push_owned_prompt()
	_update_visual_state(0.0)
	return true


# ==============================================================================
# Procedural Geometry, Visuals & Optional .import-Guarded .glb Override
# ==============================================================================

func _setup_instance_materials() -> void:
	if _beacon_dome_mesh != null and _beacon_dome_mesh.material_override is StandardMaterial3D:
		_dome_mat = (_beacon_dome_mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	else:
		_dome_mat = StandardMaterial3D.new()
	_dome_mat.vertex_color_use_as_albedo = false
	_dome_mat.emission_enabled = true
	if _beacon_dome_mesh != null:
		_beacon_dome_mesh.material_override = _dome_mat

	if _panel_glow_mesh != null and _panel_glow_mesh.material_override is StandardMaterial3D:
		_panel_mat = (_panel_glow_mesh.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
	else:
		_panel_mat = StandardMaterial3D.new()
	_panel_mat.vertex_color_use_as_albedo = false
	_panel_mat.emission_enabled = true
	if _panel_glow_mesh != null:
		_panel_glow_mesh.material_override = _panel_mat


func _build_procedural_stanchion() -> void:
	if _stanchion_mesh == null:
		return
	if not ResourceLoader.exists(ARCH_PRIMITIVES_PATH):
		return
	var arch_res: Resource = ResourceLoader.load(ARCH_PRIMITIVES_PATH)
	if not (arch_res is Script):
		return
	var arch_scr: Script = arch_res as Script

	var cobalt_mat := StandardMaterial3D.new()
	cobalt_mat.albedo_color = Color(0.055, 0.235, 0.565, 1.0)
	cobalt_mat.metallic = 0.62
	cobalt_mat.roughness = 0.30
	cobalt_mat.clearcoat_enabled = true
	cobalt_mat.clearcoat = 0.30
	cobalt_mat.vertex_color_use_as_albedo = false

	var dark_steel: StandardMaterial3D = _load_library_material(&"get_dark_metal", Color(0.11, 0.12, 0.145, 1.0), 0.86, 0.36)
	var gold_trim: StandardMaterial3D = _load_library_material(&"get_bronze_gold_metal", Color(0.808, 0.722, 0.533, 1.0), 0.90, 0.24)
	var steel_plate := StandardMaterial3D.new()
	steel_plate.albedo_color = Color(0.72, 0.76, 0.80, 1.0)
	steel_plate.metallic = 0.92
	steel_plate.roughness = 0.26
	steel_plate.vertex_color_use_as_albedo = false

	var vc_base: Color = arch_scr.call(&"encode_vcolor", 0.72, 0.25, 0.0, 0.0) as Color
	var vc_top: Color = arch_scr.call(&"encode_vcolor", 1.0, 0.08, 0.0, 0.0) as Color

	# Surface 0: Cobalt-blue Purdue stanchion body (local Y centered at 0 via StanchionMesh offset y=1.26)
	var mesh := ArrayMesh.new()
	var st_cobalt: SurfaceTool = arch_scr.call(&"begin_surface") as SurfaceTool
	arch_scr.call(&"add_box", st_cobalt, Vector3(0.0, -0.02, 0.0), Vector3(0.36, 2.30, 0.36), vc_base, vc_top)
	# Corner chamfer ribs
	for sx: float in [-0.175, 0.175]:
		for sz: float in [-0.175, 0.175]:
			arch_scr.call(&"add_box", st_cobalt, Vector3(sx, -0.02, sz), Vector3(0.04, 2.26, 0.04), vc_base, vc_top)
	mesh = arch_scr.call(&"commit_surface", st_cobalt, cobalt_mat, mesh, false, 35.0) as ArrayMesh

	# Surface 1: Dark obsidian base plinth + top beacon housing + speaker grille bezel
	var st_dark: SurfaceTool = arch_scr.call(&"begin_surface") as SurfaceTool
	arch_scr.call(
		&"add_tapered_prism",
		st_dark, Vector3(0.0, -1.26, 0.0), Vector2(0.52, 0.52), Vector2(0.42, 0.42), 0.16, vc_base, vc_top
	)
	arch_scr.call(&"add_cylinder", st_dark, Vector3(0.0, 1.13, 0.0), 0.20, 0.18, 0.20, 16, true, true, vc_base, vc_top)
	arch_scr.call(&"add_box", st_dark, Vector3(0.0, 0.56, 0.185), Vector3(0.24, 0.16, 0.025), vc_base, vc_top)
	mesh = arch_scr.call(&"commit_surface", st_dark, dark_steel, mesh, true, 38.0) as ArrayMesh

	# Surface 2: Purdue Old Gold accent bands & vertical emergency lettering trim
	var st_gold: SurfaceTool = arch_scr.call(&"begin_surface") as SurfaceTool
	arch_scr.call(&"add_box", st_gold, Vector3(0.0, 1.06, 0.0), Vector3(0.39, 0.07, 0.39), vc_base, vc_top)
	arch_scr.call(&"add_box", st_gold, Vector3(0.0, -1.04, 0.0), Vector3(0.39, 0.06, 0.39), vc_base, vc_top)
	arch_scr.call(&"add_box", st_gold, Vector3(0.0, 0.78, 0.184), Vector3(0.28, 0.05, 0.018), vc_base, vc_top)
	arch_scr.call(&"add_box", st_gold, Vector3(0.0, 0.78, -0.184), Vector3(0.28, 0.05, 0.018), vc_base, vc_top)
	mesh = arch_scr.call(&"commit_surface", st_gold, gold_trim, mesh, false, 35.0) as ArrayMesh

	# Surface 3: Brushed stainless steel call plate surround
	var st_plate: SurfaceTool = arch_scr.call(&"begin_surface") as SurfaceTool
	arch_scr.call(&"add_box", st_plate, Vector3(0.0, 0.12, 0.185), Vector3(0.29, 0.52, 0.024), vc_base, vc_top)
	mesh = arch_scr.call(&"commit_surface", st_plate, steel_plate, mesh, false, 35.0) as ArrayMesh

	if mesh.get_surface_count() > 0:
		_stanchion_mesh.material_override = null
		_stanchion_mesh.mesh = mesh


func _load_library_material(
	method_name: StringName,
	fallback_albedo: Color,
	fallback_metallic: float,
	fallback_roughness: float
) -> StandardMaterial3D:
	if ResourceLoader.exists(MATERIAL_LIBRARY_PATH):
		var lib_res: Resource = ResourceLoader.load(MATERIAL_LIBRARY_PATH)
		if lib_res is Script:
			var mat_var: Variant = (lib_res as Script).call(method_name)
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


func _instantiate_callbox_glb() -> Node3D:
	var registry: Node = _get_autoload(&"AssetRegistry")
	var reg_has_glb: bool = (
		registry != null
		and registry.has_method(&"has_glb_override")
		and bool(registry.call(&"has_glb_override", OPTIONAL_GLB_ASSET_ID))
	)
	if reg_has_glb and registry.has_method(&"instantiate_visual"):
		var glb_var: Variant = registry.call(&"instantiate_visual", OPTIONAL_GLB_ASSET_ID, Callable())
		if glb_var is Node3D and is_instance_valid(glb_var):
			var glb_3d: Node3D = glb_var as Node3D
			if _subtree_has_mesh(glb_3d):
				return glb_3d
			glb_3d.free()
		elif glb_var is Node and is_instance_valid(glb_var):
			(glb_var as Node).free()

	var glb_path: String = OPTIONAL_GLB_PATH
	if registry != null and registry.has_method(&"resolve_glb_path"):
		var resolved: String = str(registry.call(&"resolve_glb_path", OPTIONAL_GLB_ASSET_ID))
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


func _bind_glb_accent_meshes(root_node: Node) -> void:
	_glb_dome_mesh = null
	_glb_oled_mesh = null
	var stack: Array[Node] = [root_node]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi: MeshInstance3D = cur as MeshInstance3D
			if String(mi.name) == "Callbox_CobaltBeaconDome":
				_glb_dome_mesh = mi
				if _dome_mat != null:
					mi.material_override = _dome_mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			elif String(mi.name) == "Callbox_OLEDScreen":
				_glb_oled_mesh = mi
				if _panel_mat != null:
					mi.material_override = _panel_mat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		for child: Node in cur.get_children():
			stack.append(child)


func _try_mount_imported_glb_override() -> void:
	if _visual_root == null or _visual_root.get_node_or_null("HeroStanchionVisual") != null:
		return
	var glb_node: Node3D = _instantiate_callbox_glb()
	if glb_node == null:
		return
	glb_node.name = "HeroStanchionVisual"
	glb_node.position = Vector3.ZERO
	glb_node.rotation_degrees = Vector3(0.0, 180.0, 0.0)
	glb_node.scale = Vector3.ONE
	# Capture and bind emissive beacon dome & OLED screen BEFORE sanitizing descendant names.
	_bind_glb_accent_meshes(glb_node)
	_sanitize_descendant_names(glb_node)
	_configure_glb_render_budget(glb_node)
	_visual_root.add_child(glb_node)
	if _stanchion_mesh != null:
		_stanchion_mesh.visible = false
	if _beacon_dome_mesh != null:
		_beacon_dome_mesh.visible = false
	if _panel_glow_mesh != null:
		_panel_glow_mesh.visible = false


func _sanitize_descendant_names(root: Node) -> void:
	var stack: Array[Node] = [root]
	var counter: int = 0
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		var lower_name: String = cur.name.to_lower()
		if lower_name.contains("callbox") or lower_name.contains("bluelight"):
			cur.name = "StanchionPart_%d" % counter
			counter += 1
		for child: Node in cur.get_children():
			stack.append(child)


func _configure_glb_render_budget(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is MeshInstance3D:
			var mi := cur as MeshInstance3D
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			mi.visibility_range_end = 135.0
			mi.visibility_range_end_margin = 14.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		for child: Node in cur.get_children():
			stack.append(child)


func _update_visual_state(dt: float) -> void:
	_strobe_time += dt
	var col: Color = COLOR_BEACON_READY
	var energy: float = 1.60
	var dome_emissive: float = 2.4
	var panel_emissive: float = 1.25

	if is_on_cooldown():
		col = COLOR_BEACON_COOLDOWN
		var slow_blink: float = 0.55 + 0.45 * sin(_strobe_time * 2.2)
		energy = 0.45 * slow_blink
		dome_emissive = 0.9 * slow_blink
		panel_emissive = 0.40
	elif is_channeling:
		var fast_pulse: float = 0.5 + 0.5 * sin(_strobe_time * 18.0)
		col = COLOR_BEACON_CHANNEL.lerp(COLOR_BEACON_GOLD_PULSE, channel_progress)
		energy = 1.85 + 0.75 * fast_pulse
		dome_emissive = 2.8 + 1.2 * fast_pulse
		panel_emissive = 1.8 + 0.8 * fast_pulse
	else:
		var strobe: float = 0.5 + 0.5 * sin(_strobe_time * 4.5)
		col = COLOR_BEACON_READY
		energy = 1.35 + 0.50 * strobe
		dome_emissive = 2.0 + 0.8 * strobe
		panel_emissive = 1.15 + 0.25 * strobe

	if _beacon_light != null:
		_beacon_light.light_color = col
		_beacon_light.light_energy = energy
	if _dome_mat != null:
		_dome_mat.albedo_color = col
		_dome_mat.emission = col
		_dome_mat.emission_energy_multiplier = dome_emissive
	if _panel_mat != null:
		_panel_mat.albedo_color = col
		_panel_mat.emission = col
		_panel_mat.emission_energy_multiplier = panel_emissive


# ==============================================================================
# Proximity, Director & Prompt Helpers
# ==============================================================================

func _should_auto_cancel_channel() -> bool:
	if not _has_channel_actor:
		return false
	if not is_instance_valid(_channel_actor) or not (_channel_actor is Node):
		return true
	var actor_node: Node = _channel_actor as Node
	if actor_node.is_queued_for_deletion():
		return true
	if actor_node.has_method(&"is_in_vehicle") and bool(actor_node.call(&"is_in_vehicle")):
		return true
	if actor_node is Node3D:
		var actor_3d: Node3D = actor_node as Node3D
		if not actor_3d.position.is_finite():
			return true
		if actor_3d.is_inside_tree() and is_inside_tree():
			if not actor_3d.global_position.is_finite() or not global_position.is_finite():
				return true
			if global_position.distance_to(actor_3d.global_position) > CHANNEL_MAX_DISTANCE_M:
				return true
	return false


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


func _register_with_director() -> void:
	var director: Node = _get_autoload(&"CampusDirector")
	if director != null and director.has_method(&"register_callbox"):
		director.call(&"register_callbox", self)


func _unregister_with_director() -> void:
	var director: Node = _get_autoload(&"CampusDirector")
	if director != null and director.has_method(&"unregister_callbox"):
		director.call(&"unregister_callbox", self)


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
		var hint: String = "[COOLDOWN]" if is_on_cooldown() else get_key_hint()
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
