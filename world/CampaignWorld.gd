class_name CampaignWorld
extends Node3D
## Root 3D World Controller for the 12-Chapter Linear Story Campaign.
## Orchestrates single-shadow storm-night lighting (MoonLight sole shadow caster),
## GraphicsPresetManager registration, open-world Heat suppression, CutsceneDirector
## and WaypointBeacon3D lifecycle, and synchronous zero-loading-screen stage streaming
## via CampaignLevelStreamer.

const CampaignLevelStreamerScript = preload("res://world/streaming/CampaignLevelStreamer.gd")
const CampaignCatalogScript = preload("res://levels/CampaignCatalog.gd")
const SchemasScript = preload("res://core/Schemas.gd")

const PATH_PLAYER_SCENE: String = "res://entities/player/Player.tscn"
const PATH_HUD_SCENE: String = "res://ui/HUD.tscn"
const PATH_PROJECTILE_MANAGER: String = "res://entities/projectiles/ProjectileManager.gd"
const PATH_CUTSCENE_DIRECTOR: String = "res://world/CutsceneDirector.gd"
const PATH_WAYPOINT_BEACON: String = "res://world/WaypointBeacon3D.gd"

const _MOON_BASE_VOL_FOG_ENERGY: float = 0.42
const _CITY_RIM_BASE_VOL_FOG_ENERGY: float = 0.18

@export var auto_load_initial_stage: bool = true
@export var initial_level_override: StringName = &""

var _world_env: WorldEnvironment = null
var _moon_light: DirectionalLight3D = null
var _city_horizon_rim: DirectionalLight3D = null
var _active_stage_slot: Node3D = null
var _level_streamer: CampaignLevelStreamerScript = null
var _enemies_root: Node3D = null
var _vehicles_root: Node3D = null
var _projectile_manager: Node3D = null
var _cutscene_director: Node = null
var _waypoint_beacon: Node3D = null
var _player: Node3D = null
var _hud: Node = null

var _registered_with_gpm: bool = false
var _suppressing_heat: bool = false
var _signal_disconnectors: Array[Callable] = []


# ==============================================================================
# Lifecycle
# ==============================================================================

func _ready() -> void:
	if not is_in_group(&"campaign_world"):
		add_to_group(&"campaign_world")

	_resolve_or_create_children()
	_setup_environment_and_lighting()
	_enforce_shadow_hygiene(self)
	_suppress_open_world_heat()
	_wire_signals()

	if (
		is_instance_valid(_cutscene_director)
		and _cutscene_director is Node
		and _cutscene_director.has_method(&"setup")
	):
		_cutscene_director.call(&"setup", self, _player, _hud)

	if (
		is_instance_valid(_waypoint_beacon)
		and _waypoint_beacon is Node3D
		and _waypoint_beacon.has_method(&"setup")
	):
		_waypoint_beacon.call(&"setup", self, _player)

	if is_instance_valid(_level_streamer) and _level_streamer is CampaignLevelStreamerScript:
		_level_streamer.setup_references(
			self,
			_active_stage_slot,
			_player,
			_enemies_root,
			_vehicles_root,
			_projectile_manager,
			_cutscene_director,
			_waypoint_beacon
		)

	_consume_pending_campaign_intro_flag()

	if auto_load_initial_stage:
		var target_level: Variant = _resolve_initial_target_level()
		load_campaign_level(target_level)


func _exit_tree() -> void:
	for disconnect_cb: Callable in _signal_disconnectors:
		if disconnect_cb.is_valid():
			disconnect_cb.call()
	_signal_disconnectors.clear()

	if _registered_with_gpm:
		var gpm: Node = get_node_or_null("/root/GraphicsPresetManager")
		if is_instance_valid(gpm) and gpm is Node and gpm.has_method(&"unregister_world_environment"):
			var cur_we: Variant = gpm.get(&"world_environment")
			if cur_we == null or cur_we == _world_env:
				gpm.call(&"unregister_world_environment")
		_registered_with_gpm = false

	var other_campaign_world_alive: bool = false
	if is_inside_tree():
		var st: SceneTree = get_tree()
		if st != null:
			for w: Node in st.get_nodes_in_group(&"campaign_world"):
				if w != self and is_instance_valid(w) and not w.is_queued_for_deletion():
					other_campaign_world_alive = true
					break

	if not other_campaign_world_alive:
		for cache_script_path: String in [
			"res://entities/puzzles/FaradayCube.gd",
			"res://entities/puzzles/FaradayCubeDispenser.gd",
		]:
			if ResourceLoader.has_cached(cache_script_path):
				var cache_res: Resource = ResourceLoader.load(cache_script_path)
				if is_instance_valid(cache_res) and cache_res is GDScript:
					(cache_res as GDScript).call(&"clear_cache")

	_suppressing_heat = false
	_world_env = null
	_moon_light = null
	_city_horizon_rim = null
	_active_stage_slot = null
	_level_streamer = null
	_enemies_root = null
	_vehicles_root = null
	_projectile_manager = null
	_cutscene_director = null
	_waypoint_beacon = null
	_player = null
	_hud = null


# ==============================================================================
# Public API — Campaign Streaming, Checkpoint & World Accessors
# ==============================================================================

func get_level_streamer() -> CampaignLevelStreamerScript:
	if is_instance_valid(_level_streamer) and _level_streamer is CampaignLevelStreamerScript:
		return _level_streamer
	var found: Node = get_node_or_null("CampaignLevelStreamer")
	if is_instance_valid(found) and found is CampaignLevelStreamerScript:
		_level_streamer = found as CampaignLevelStreamerScript
		return _level_streamer
	return null


func load_campaign_level(level_id_or_index: Variant, checkpoint_id: StringName = &"") -> Node3D:
	if not (is_instance_valid(_level_streamer) and _level_streamer is CampaignLevelStreamerScript):
		_resolve_or_create_children()
		if is_instance_valid(_level_streamer) and _level_streamer is CampaignLevelStreamerScript:
			_level_streamer.setup_references(
				self,
				_active_stage_slot,
				_player,
				_enemies_root,
				_vehicles_root,
				_projectile_manager,
				_cutscene_director,
				_waypoint_beacon
			)
	if not (is_instance_valid(_level_streamer) and _level_streamer is CampaignLevelStreamerScript):
		return null

	var stage: Node3D = _level_streamer.load_level(level_id_or_index, checkpoint_id)
	if is_instance_valid(stage) and stage is Node3D:
		_enforce_shadow_hygiene(stage)
	_enforce_non_stage_light_hygiene()

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		_clamp_heat_to_zero(gs)

	return stage


func restart_checkpoint() -> bool:
	var streamer: CampaignLevelStreamerScript = get_level_streamer()
	if is_instance_valid(streamer) and streamer is CampaignLevelStreamerScript:
		var restored: bool = streamer.restart_checkpoint()
		var active_stage: Node3D = streamer.get_active_stage()
		if is_instance_valid(active_stage) and active_stage is Node3D:
			_enforce_shadow_hygiene(active_stage)
		var gs: Node = _get_autoload(&"GameState")
		if is_instance_valid(gs) and gs is Node:
			_clamp_heat_to_zero(gs)
		return restored
	return false


func reset_to_checkpoint() -> bool:
	return restart_checkpoint()


func get_player() -> Node3D:
	if is_instance_valid(_player) and _player is Node3D:
		return _player
	var found: Node = get_node_or_null("Player")
	if is_instance_valid(found) and found is Node3D:
		_player = found as Node3D
		return _player
	return null


func get_active_stage() -> Node3D:
	var streamer: CampaignLevelStreamerScript = get_level_streamer()
	if is_instance_valid(streamer) and streamer is CampaignLevelStreamerScript:
		var stage: Node3D = streamer.get_active_stage()
		if is_instance_valid(stage) and stage is Node3D:
			return stage
	if is_instance_valid(_active_stage_slot) and _active_stage_slot is Node3D:
		for child: Node in _active_stage_slot.get_children():
			if is_instance_valid(child) and child is Node3D:
				return child as Node3D
	return null


func get_hud() -> Node:
	if is_instance_valid(_hud) and _hud is Node:
		return _hud
	var found: Node = get_node_or_null("HUD")
	if is_instance_valid(found) and found is Node:
		_hud = found
		return _hud
	return null


func get_active_stage_slot() -> Node3D:
	return _active_stage_slot if (is_instance_valid(_active_stage_slot) and _active_stage_slot is Node3D) else null


func get_enemies_root() -> Node3D:
	return _enemies_root if (is_instance_valid(_enemies_root) and _enemies_root is Node3D) else null


func get_vehicles_root() -> Node3D:
	return _vehicles_root if (is_instance_valid(_vehicles_root) and _vehicles_root is Node3D) else null


func get_projectile_manager() -> Node3D:
	return _projectile_manager if (is_instance_valid(_projectile_manager) and _projectile_manager is Node3D) else null


func get_cutscene_director() -> Node:
	return _cutscene_director if (is_instance_valid(_cutscene_director) and _cutscene_director is Node) else null


func get_waypoint_beacon() -> Node3D:
	return _waypoint_beacon if (is_instance_valid(_waypoint_beacon) and _waypoint_beacon is Node3D) else null


func get_world_environment() -> WorldEnvironment:
	return _world_env if (is_instance_valid(_world_env) and _world_env is WorldEnvironment) else null


func get_directional_light() -> DirectionalLight3D:
	return _moon_light if (is_instance_valid(_moon_light) and _moon_light is DirectionalLight3D) else null


func spawn_enemy(enemy_id: StringName, world_pos: Vector3) -> Node3D:
	if not world_pos.is_finite():
		return null
	if not (is_instance_valid(_enemies_root) and _enemies_root is Node3D):
		return null
	var scene_path: String = str(SchemasScript.ENEMY_SCENE_PATHS.get(enemy_id, ""))
	if scene_path.is_empty():
		return null
	var enemy_node: Node = _instantiate_packed_scene(scene_path)
	if not (is_instance_valid(enemy_node) and enemy_node is Node3D):
		if is_instance_valid(enemy_node):
			enemy_node.free()
		return null
	var enemy: Node3D = enemy_node as Node3D
	enemy.position = world_pos
	_enemies_root.add_child(enemy)
	_enforce_shadow_hygiene(enemy)
	return enemy


# ==============================================================================
# 1. Child Node Resolution & Headless Probe Fallback Creation
# ==============================================================================

func _resolve_or_create_children() -> void:
	# 1. WorldEnvironment
	var existing_we: Node = get_node_or_null("WorldEnvironment")
	if is_instance_valid(existing_we) and existing_we is WorldEnvironment:
		_world_env = existing_we as WorldEnvironment
	else:
		_world_env = WorldEnvironment.new()
		_world_env.name = "WorldEnvironment"
		add_child(_world_env)

	# 2. MoonLight (sole shadow caster)
	var existing_moon: Node = get_node_or_null("MoonLight")
	if is_instance_valid(existing_moon) and existing_moon is DirectionalLight3D:
		_moon_light = existing_moon as DirectionalLight3D
	else:
		_moon_light = DirectionalLight3D.new()
		_moon_light.name = "MoonLight"
		add_child(_moon_light)

	# 3. CityHorizonRim (non-shadow warm fill)
	var existing_rim: Node = get_node_or_null("CityHorizonRim")
	if is_instance_valid(existing_rim) and existing_rim is DirectionalLight3D:
		_city_horizon_rim = existing_rim as DirectionalLight3D
	else:
		_city_horizon_rim = DirectionalLight3D.new()
		_city_horizon_rim.name = "CityHorizonRim"
		add_child(_city_horizon_rim)

	# 4. ActiveStageSlot
	_active_stage_slot = _ensure_direct_node3d("ActiveStageSlot")

	# 5. CampaignLevelStreamer
	var existing_streamer: Node = get_node_or_null("CampaignLevelStreamer")
	if is_instance_valid(existing_streamer) and existing_streamer is CampaignLevelStreamerScript:
		_level_streamer = existing_streamer as CampaignLevelStreamerScript
	else:
		if is_instance_valid(existing_streamer) and existing_streamer is Node:
			remove_child(existing_streamer)
			existing_streamer.free()
		_level_streamer = CampaignLevelStreamerScript.new()
		_level_streamer.name = "CampaignLevelStreamer"
		add_child(_level_streamer)

	# 6. EnemiesRoot
	_enemies_root = _ensure_direct_node3d("EnemiesRoot")

	# 7. VehiclesRoot
	_vehicles_root = _ensure_direct_node3d("VehiclesRoot")

	# 8. ProjectileManager
	var existing_pm: Node = get_node_or_null("ProjectileManager")
	if is_instance_valid(existing_pm) and existing_pm is Node3D:
		_projectile_manager = existing_pm as Node3D
	else:
		var created_pm: Node = _instantiate_script_node(PATH_PROJECTILE_MANAGER, "ProjectileManager")
		if is_instance_valid(created_pm) and created_pm is Node3D:
			_projectile_manager = created_pm as Node3D
			add_child(_projectile_manager)
		else:
			if is_instance_valid(created_pm):
				created_pm.free()
			_projectile_manager = Node3D.new()
			_projectile_manager.name = "ProjectileManager"
			add_child(_projectile_manager)
	if is_instance_valid(_projectile_manager) and _projectile_manager is Node3D:
		if not _projectile_manager.is_in_group(&"projectile_manager"):
			_projectile_manager.add_to_group(&"projectile_manager")

	# 9. CutsceneDirector (MUST be type Node because CutsceneDirector extends Node!)
	var existing_cd: Node = get_node_or_null("CutsceneDirector")
	if is_instance_valid(existing_cd) and existing_cd is Node:
		_cutscene_director = existing_cd
	else:
		var created_cd: Node = _instantiate_script_node(PATH_CUTSCENE_DIRECTOR, "CutsceneDirector")
		if is_instance_valid(created_cd) and created_cd is Node:
			_cutscene_director = created_cd
		else:
			_cutscene_director = Node.new()
			_cutscene_director.name = "CutsceneDirector"
		add_child(_cutscene_director)

	# 10. WaypointBeacon3D
	var existing_wb: Node = get_node_or_null("WaypointBeacon3D")
	if is_instance_valid(existing_wb) and existing_wb is Node3D:
		_waypoint_beacon = existing_wb as Node3D
	else:
		var created_wb: Node = _instantiate_script_node(PATH_WAYPOINT_BEACON, "WaypointBeacon3D")
		if is_instance_valid(created_wb) and created_wb is Node3D:
			_waypoint_beacon = created_wb as Node3D
		else:
			if is_instance_valid(created_wb):
				created_wb.free()
			_waypoint_beacon = Node3D.new()
			_waypoint_beacon.name = "WaypointBeacon3D"
		add_child(_waypoint_beacon)

	# 11. Player (MUST be a DIRECT child of CampaignWorld!)
	var existing_player: Node = get_node_or_null("Player")
	if is_instance_valid(existing_player) and existing_player is Node3D:
		_player = existing_player as Node3D
	else:
		var inst_player: Node = _instantiate_packed_scene(PATH_PLAYER_SCENE)
		if is_instance_valid(inst_player) and inst_player is Node3D:
			_player = inst_player as Node3D
		else:
			if is_instance_valid(inst_player):
				inst_player.free()
			var fallback_player: CharacterBody3D = CharacterBody3D.new()
			_player = fallback_player
		_player.name = "Player"
		add_child(_player)
	if is_instance_valid(_player) and _player is Node3D:
		if not _player.is_in_group(&"player"):
			_player.add_to_group(&"player")

	# 12. HUD
	var existing_hud: Node = get_node_or_null("HUD")
	if is_instance_valid(existing_hud) and existing_hud is Node:
		_hud = existing_hud
	else:
		var inst_hud: Node = _instantiate_packed_scene(PATH_HUD_SCENE)
		if is_instance_valid(inst_hud) and inst_hud is Node:
			_hud = inst_hud
		else:
			var fallback_hud: CanvasLayer = CanvasLayer.new()
			_hud = fallback_hud
		_hud.name = "HUD"
		add_child(_hud)
	if is_instance_valid(_hud) and _hud is Node:
		if not _hud.is_in_group(&"hud"):
			_hud.add_to_group(&"hud")


func _ensure_direct_node3d(node_name: String) -> Node3D:
	var existing: Node = get_node_or_null(node_name)
	if is_instance_valid(existing) and existing is Node3D:
		return existing as Node3D
	if is_instance_valid(existing) and existing is Node:
		remove_child(existing)
		existing.free()
	var created: Node3D = Node3D.new()
	created.name = node_name
	add_child(created)
	return created


# ==============================================================================
# 2. Storm-Night Environment, Single-Shadow Lighting & Shadow Hygiene
# ==============================================================================

func _setup_environment_and_lighting() -> void:
	if is_instance_valid(_moon_light) and _moon_light is DirectionalLight3D:
		_moon_light.rotation = Vector3(deg_to_rad(-44.0), deg_to_rad(-30.5), 0.0)
		_moon_light.light_color = Color(0.74, 0.81, 0.94, 1.0)
		_moon_light.light_energy = 1.11
		_moon_light.light_volumetric_fog_energy = _MOON_BASE_VOL_FOG_ENERGY
		_moon_light.shadow_enabled = true
		_moon_light.shadow_bias = 0.06
		_moon_light.shadow_normal_bias = 1.5

	if is_instance_valid(_city_horizon_rim) and _city_horizon_rim is DirectionalLight3D:
		_city_horizon_rim.rotation = Vector3(deg_to_rad(-12.0), deg_to_rad(148.0), 0.0)
		_city_horizon_rim.light_color = Color(0.95, 0.78, 0.56, 1.0)
		_city_horizon_rim.light_energy = 0.24
		_city_horizon_rim.light_volumetric_fog_energy = _CITY_RIM_BASE_VOL_FOG_ENERGY
		_city_horizon_rim.light_specular = 0.0
		_city_horizon_rim.shadow_enabled = false

	var gpm: Node = _get_autoload(&"GraphicsPresetManager")
	if is_instance_valid(_world_env) and _world_env is WorldEnvironment:
		if is_instance_valid(gpm) and gpm is Node and gpm.has_method(&"create_default_night_environment"):
			var built_env_var: Variant = gpm.call(&"create_default_night_environment")
			if typeof(built_env_var) == TYPE_OBJECT and is_instance_valid(built_env_var) and built_env_var is Environment:
				_world_env.environment = built_env_var as Environment

		if _world_env.environment == null:
			var fallback_env: Environment = Environment.new()
			var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
			sky_mat.sky_top_color = Color(0.032, 0.044, 0.068, 1.0)
			sky_mat.sky_horizon_color = Color(0.115, 0.132, 0.162, 1.0)
			sky_mat.ground_bottom_color = Color(0.018, 0.022, 0.036, 1.0)
			sky_mat.ground_horizon_color = Color(0.078, 0.090, 0.112, 1.0)
			sky_mat.sky_energy_multiplier = 1.00
			var sky: Sky = Sky.new()
			sky.sky_material = sky_mat
			fallback_env.background_mode = Environment.BG_SKY
			fallback_env.sky = sky
			fallback_env.tonemap_mode = Environment.TONE_MAPPER_AGX
			fallback_env.adjustment_enabled = true
			fallback_env.adjustment_brightness = 1.00
			fallback_env.adjustment_contrast = 1.03
			fallback_env.adjustment_saturation = 0.94
			_world_env.environment = fallback_env

		if is_instance_valid(gpm) and gpm is Node and gpm.has_method(&"register_world_environment"):
			gpm.call(&"register_world_environment", _world_env, _moon_light, true)
			_registered_with_gpm = true

	# Re-assert strict single-shadow invariant after preset application.
	if is_instance_valid(_moon_light) and _moon_light is DirectionalLight3D:
		_moon_light.shadow_enabled = true
	if is_instance_valid(_city_horizon_rim) and _city_horizon_rim is DirectionalLight3D:
		_city_horizon_rim.shadow_enabled = false

	_apply_directional_vol_fog_for_preset(_resolve_current_preset_int())
	_initialize_shader_globals()


func _initialize_shader_globals() -> void:
	var wetness: float = 0.0
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node and "rain_wetness" in gs:
		wetness = clampf(SchemasScript.safe_float(gs.get(&"rain_wetness"), 0.0), 0.0, 1.0)
	_set_shader_global_safe(&"global_rain_wetness", wetness)
	_set_shader_global_safe(&"global_corruption_pulse", 0.20)
	_set_shader_global_safe(&"global_panopticon_origin", SchemasScript.POS_PANOPTICON_EYE)
	_set_shader_global_safe(&"global_emp_wave", Vector4(0.0, 0.0, 0.0, -1.0))


func _set_shader_global_safe(param_name: StringName, value: Variant) -> void:
	if ProjectSettings.has_setting("shader_globals/" + String(param_name)):
		RenderingServer.global_shader_parameter_set(param_name, value)


func _enforce_shadow_hygiene(root: Node) -> void:
	if not (is_instance_valid(root) and root is Node):
		return
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if not (is_instance_valid(cur) and cur is Node):
			continue
		if is_instance_valid(cur) and cur is OmniLight3D:
			(cur as OmniLight3D).shadow_enabled = false
		elif is_instance_valid(cur) and cur is SpotLight3D:
			(cur as SpotLight3D).shadow_enabled = false
		elif is_instance_valid(cur) and cur is DirectionalLight3D:
			var dir_light: DirectionalLight3D = cur as DirectionalLight3D
			dir_light.shadow_enabled = (dir_light == _moon_light)
		for child: Node in cur.get_children():
			if is_instance_valid(child) and child is Node:
				stack.append(child)


func _enforce_non_stage_light_hygiene() -> void:
	if is_instance_valid(_moon_light) and _moon_light is DirectionalLight3D:
		_moon_light.shadow_enabled = true
	if is_instance_valid(_city_horizon_rim) and _city_horizon_rim is DirectionalLight3D:
		_city_horizon_rim.shadow_enabled = false
	for container: Node in [_enemies_root, _vehicles_root, _projectile_manager, _cutscene_director]:
		if is_instance_valid(container) and container is Node:
			_enforce_shadow_hygiene(container)


# ==============================================================================
# 3. Campaign Mode Enforcement, Heat Suppression & Signal Wiring
# ==============================================================================

func _suppress_open_world_heat() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if not (is_instance_valid(gs) and gs is Node):
		return

	if "is_freeroam" in gs:
		gs.set(&"is_freeroam", false)

	if "game_mode" in gs:
		gs.set(&"game_mode", &"campaign")
	else:
		gs.set_meta(&"game_mode", &"campaign")

	_clamp_heat_to_zero(gs)


func _clamp_heat_to_zero(gs: Node) -> void:
	if _suppressing_heat:
		return
	if not (is_instance_valid(gs) and gs is Node):
		return

	_suppressing_heat = true
	if gs.has_method(&"set_heat_score"):
		gs.call(&"set_heat_score", 0.0)
	else:
		if "heat_score" in gs:
			gs.set(&"heat_score", 0.0)
		if "heat_stars" in gs:
			gs.set(&"heat_stars", 0)
	_suppressing_heat = false


func _wire_signals() -> void:
	var bus: Node = _get_autoload(&"EventBus")
	if is_instance_valid(bus) and bus is Node:
		_connect_tracked(bus, &"heat_level_changed", Callable(self, &"_on_heat_level_changed"))
		_connect_tracked(bus, &"graphics_preset_changed", Callable(self, &"_on_graphics_preset_changed"))
		_connect_tracked(bus, &"weather_state_changed", Callable(self, &"_on_weather_state_changed"))

	if is_instance_valid(_level_streamer) and _level_streamer is CampaignLevelStreamerScript:
		_connect_tracked(_level_streamer, &"stage_loaded", Callable(self, &"_on_streamer_stage_loaded"))

	if is_instance_valid(_cutscene_director) and _cutscene_director is Node:
		_connect_tracked(_cutscene_director, &"cutscene_started", Callable(self, &"_on_cutscene_started"))
		_connect_tracked(_cutscene_director, &"cutscene_finished", Callable(self, &"_on_cutscene_finished"))


func _connect_tracked(source: Node, signal_name: StringName, cb: Callable) -> void:
	if not (is_instance_valid(source) and source is Node):
		return
	if not source.has_signal(signal_name) or not cb.is_valid():
		return
	if not source.is_connected(signal_name, cb):
		source.connect(signal_name, cb)
		var weak_src: WeakRef = weakref(source)
		_signal_disconnectors.append(func() -> void:
			var src_obj: Variant = weak_src.get_ref()
			if typeof(src_obj) == TYPE_OBJECT and is_instance_valid(src_obj) and src_obj is Object:
				var obj: Object = src_obj as Object
				if obj.has_signal(signal_name) and obj.is_connected(signal_name, cb):
					obj.disconnect(signal_name, cb)
		)


func _on_heat_level_changed(stars: int, score: float) -> void:
	if _suppressing_heat:
		return
	if stars > 0 or (is_finite(score) and score > 0.0):
		var gs: Node = _get_autoload(&"GameState")
		_clamp_heat_to_zero(gs)


func _on_graphics_preset_changed(preset_name: StringName) -> void:
	var preset_int: int = _preset_name_to_int(preset_name)
	_apply_directional_vol_fog_for_preset(preset_int)
	if is_instance_valid(_moon_light) and _moon_light is DirectionalLight3D:
		_moon_light.shadow_enabled = true
	if is_instance_valid(_city_horizon_rim) and _city_horizon_rim is DirectionalLight3D:
		_city_horizon_rim.shadow_enabled = false


func _on_weather_state_changed(_weather_id: StringName, rain_wetness: float) -> void:
	if is_finite(rain_wetness):
		_set_shader_global_safe(&"global_rain_wetness", clampf(rain_wetness, 0.0, 1.0))


func _on_streamer_stage_loaded(_level_id: StringName, _level_index: int, stage_node: Node3D) -> void:
	if is_instance_valid(stage_node) and stage_node is Node3D:
		_enforce_shadow_hygiene(stage_node)
	_enforce_non_stage_light_hygiene()


func _on_cutscene_started(_cutscene_id: StringName) -> void:
	if is_instance_valid(_hud) and _hud is Node and _hud.has_method(&"set_cutscene_mode"):
		_hud.call(&"set_cutscene_mode", true)
	if (
		is_instance_valid(_waypoint_beacon)
		and _waypoint_beacon is Node3D
		and _waypoint_beacon.has_method(&"set_suppressed")
	):
		_waypoint_beacon.call(&"set_suppressed", true)


func _on_cutscene_finished(_cutscene_id: StringName, _was_skipped: bool) -> void:
	if is_instance_valid(_hud) and _hud is Node and _hud.has_method(&"set_cutscene_mode"):
		_hud.call(&"set_cutscene_mode", false)
	if (
		is_instance_valid(_waypoint_beacon)
		and _waypoint_beacon is Node3D
		and _waypoint_beacon.has_method(&"set_suppressed")
	):
		var outdoor: bool = _is_current_stage_outdoor()
		_waypoint_beacon.call(&"set_suppressed", not outdoor)


func _is_current_stage_outdoor() -> bool:
	var stage: Node3D = get_active_stage()
	if is_instance_valid(stage) and stage is Node3D:
		if "is_outdoor_stage" in stage:
			return bool(stage.get(&"is_outdoor_stage"))
		if stage.has_meta(&"is_outdoor_stage"):
			return bool(stage.get_meta(&"is_outdoor_stage"))
	var streamer: CampaignLevelStreamerScript = get_level_streamer()
	if is_instance_valid(streamer) and streamer is CampaignLevelStreamerScript:
		var cur_idx: int = streamer.get_current_level_index()
		if cur_idx >= 1 and cur_idx <= CampaignCatalogScript.TOTAL_LEVELS:
			var spec: Dictionary = CampaignCatalogScript.get_level_spec(cur_idx)
			return bool(spec.get("is_outdoor", false))
	return false


# ==============================================================================
# 4. Initial Stage Resolution & Internal Helpers
# ==============================================================================

func _resolve_initial_target_level() -> Variant:
	var override_clean: String = String(initial_level_override).strip_edges()
	if not override_clean.is_empty():
		return StringName(override_clean)

	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node:
		if "campaign_level_index" in gs:
			var raw_idx: int = SchemasScript.safe_int(gs.get(&"campaign_level_index"), 1)
			return clampi(raw_idx, 1, CampaignCatalogScript.TOTAL_LEVELS)
		if gs.has_meta(&"campaign_level_index"):
			var meta_idx: int = SchemasScript.safe_int(gs.get_meta(&"campaign_level_index"), 1)
			return clampi(meta_idx, 1, CampaignCatalogScript.TOTAL_LEVELS)

	return 1


func _consume_pending_campaign_intro_flag() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node and ("pending_campaign_intro" in gs):
		if bool(gs.get(&"pending_campaign_intro")):
			gs.set(&"pending_campaign_intro", false)


func _preset_name_to_int(preset_name: StringName) -> int:
	if preset_name == SchemasScript.PRESET_HIGH:
		return 1
	if preset_name == SchemasScript.PRESET_LAPTOP:
		return 2
	return 0


func _resolve_current_preset_int() -> int:
	var gpm: Node = _get_autoload(&"GraphicsPresetManager")
	if is_instance_valid(gpm) and gpm is Node:
		if "current_preset_name" in gpm:
			var pname_var: Variant = gpm.get(&"current_preset_name")
			if typeof(pname_var) == TYPE_STRING_NAME:
				var pname: StringName = pname_var as StringName
				if pname != &"":
					return _preset_name_to_int(pname)
		if "current_preset" in gpm:
			var p_var: Variant = gpm.get(&"current_preset")
			if typeof(p_var) == TYPE_INT:
				var pv: int = int(p_var)
				if pv >= 0 and pv <= 2:
					return pv
	var gs: Node = _get_autoload(&"GameState")
	if is_instance_valid(gs) and gs is Node and "graphics_preset" in gs:
		var gs_preset: Variant = gs.get(&"graphics_preset")
		if typeof(gs_preset) == TYPE_STRING_NAME:
			var gsp: StringName = gs_preset as StringName
			if gsp != &"":
				return _preset_name_to_int(gsp)
	return 0


func _apply_directional_vol_fog_for_preset(preset_int: int) -> void:
	var vol_scale: float = 1.0
	if preset_int == 1:
		vol_scale = 0.78
	elif preset_int == 2:
		vol_scale = 0.0
	if is_instance_valid(_moon_light) and _moon_light is DirectionalLight3D:
		_moon_light.light_volumetric_fog_energy = _MOON_BASE_VOL_FOG_ENERGY * vol_scale
	if is_instance_valid(_city_horizon_rim) and _city_horizon_rim is DirectionalLight3D:
		_city_horizon_rim.light_volumetric_fog_energy = _CITY_RIM_BASE_VOL_FOG_ENERGY * vol_scale


func _get_autoload(autoload_name: StringName) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + String(autoload_name))


func _instantiate_packed_scene(path: String) -> Node:
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = ResourceLoader.load(path)
	if not (is_instance_valid(res) and res is PackedScene):
		return null
	return (res as PackedScene).instantiate()


func _instantiate_script_node(path: String, node_name: String) -> Node:
	if not ResourceLoader.exists(path):
		return null
	var res: Resource = ResourceLoader.load(path)
	if not (is_instance_valid(res) and res is Script):
		return null
	var scr: Script = res as Script
	if not scr.can_instantiate():
		return null
	var inst: Variant = scr.new()
	if typeof(inst) == TYPE_OBJECT and is_instance_valid(inst) and inst is Node:
		var node: Node = inst as Node
		node.name = node_name
		return node
	return null
