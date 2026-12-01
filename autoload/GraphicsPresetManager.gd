extends Node
## Runtime Graphics Preset Manager (Autoload #3).
## Manages GPU adapter auto-detection, live RTX_ULTRA / HIGH / LAPTOP switching
## across WorldEnvironment, Environment, DirectionalLight3D, RenderingServer, and
## Viewport settings, plus the canonical West Lafayette cyberpunk night-storm
## Environment builder for Godot 4.6.3 Vulkan 1.3 Forward+.
## IMPORTANT: Must NOT declare `class_name` (collides with [autoload] GraphicsPresetManager).

const SchemasScript = preload("res://core/Schemas.gd")
const GameStateScript = preload("res://autoload/GameState.gd")
const EventBusScript = preload("res://autoload/EventBus.gd")

enum Preset {
	RTX_ULTRA,
	HIGH,
	LAPTOP,
}

const PRESET_RTX_ULTRA: StringName = SchemasScript.PRESET_RTX_ULTRA
const PRESET_HIGH: StringName = SchemasScript.PRESET_HIGH
const PRESET_LAPTOP: StringName = SchemasScript.PRESET_LAPTOP

const _SOFTWARE_ADAPTER_TOKENS: PackedStringArray = [
	"dummy",
	"llvmpipe",
	"swiftshader",
	"lavapipe",
	"basic render",
	"microsoft basic",
	"software",
	"warp",
]

const _MOBILE_DISCRETE_EXCLUSION_TOKENS: PackedStringArray = [
	"laptop",
	"mobile",
	"max-q",
]

const _ULTRA_DESKTOP_GPU_TOKENS: PackedStringArray = [
	"rtx 3070",
	"rtx 3080",
	"rtx 3090",
	"rtx 4070",
	"rtx 4080",
	"rtx 4090",
	"rtx 5070",
	"rtx 5080",
	"rtx 5090",
	"rtx a4500",
	"rtx a5000",
	"rtx a6000",
	"rx 6800",
	"rx 6900",
	"rx 6950",
	"rx 7800",
	"rx 7900",
	"rx 9070",
]

const _LAPTOP_IGPU_TOKENS: PackedStringArray = [
	"intel",
	"arc(",
	"arc ",
	"140v",
	"130v",
	"iris",
	"uhd",
	"hd graphics",
	"vega",
	"radeon(tm) graphics",
	"radeon graphics",
	"680m",
	"780m",
	"880m",
	"890m",
	"apple m",
	"adreno",
	"mali",
	"powervr",
	"integrated",
]

const _GLOW_LEVELS_ULTRA: PackedFloat32Array = [0.0, 0.8, 1.0, 0.85, 0.6, 0.35, 0.15]
const _GLOW_LEVELS_HIGH: PackedFloat32Array = [0.0, 0.75, 0.95, 0.75, 0.45, 0.2, 0.0]
const _GLOW_LEVELS_LAPTOP: PackedFloat32Array = [0.0, 0.8, 0.65, 0.35, 0.0, 0.0, 0.0]

var current_preset: Preset = Preset.RTX_ULTRA
var current_preset_name: StringName = PRESET_RTX_ULTRA
var detected_adapter_name: String = ""

var _world_env_ref: WeakRef = null
var _sun_light_ref: WeakRef = null

var world_environment: WorldEnvironment:
	get:
		if _world_env_ref == null:
			return null
		var obj: Variant = _world_env_ref.get_ref()
		if obj == null or not is_instance_valid(obj):
			_world_env_ref = null
			return null
		return obj as WorldEnvironment
	set(value):
		if value != null and is_instance_valid(value):
			_world_env_ref = weakref(value)
		else:
			_world_env_ref = null

var directional_light: DirectionalLight3D:
	get:
		if _sun_light_ref == null:
			return null
		var obj: Variant = _sun_light_ref.get_ref()
		if obj == null or not is_instance_valid(obj):
			_sun_light_ref = null
			return null
		return obj as DirectionalLight3D
	set(value):
		if value != null and is_instance_valid(value):
			_sun_light_ref = weakref(value)
		else:
			_sun_light_ref = null


func _ready() -> void:
	current_preset = detect_recommended_preset()
	current_preset_name = get_preset_name(current_preset)
	_apply_rendering_server_settings(current_preset)
	_apply_viewport_settings(current_preset)
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.graphics_preset = current_preset_name


func _query_video_adapter_name() -> String:
	return RenderingServer.get_video_adapter_name()


func is_headless_or_dummy() -> bool:
	if DisplayServer.get_name().to_lower() == "headless":
		return true
	if RenderingServer.get_rendering_device() == null:
		return true
	var adapter: String = _query_video_adapter_name().strip_edges().to_lower()
	return _is_software_or_dummy_adapter(adapter)


func detect_preset_for_adapter(adapter_name: String) -> Preset:
	var lower: String = adapter_name.strip_edges().to_lower()
	if _is_software_or_dummy_adapter(lower):
		return Preset.LAPTOP

	var is_mobile_variant: bool = false
	for excl: String in _MOBILE_DISCRETE_EXCLUSION_TOKENS:
		if lower.contains(excl):
			is_mobile_variant = true
			break

	if not is_mobile_variant:
		for ultra_token: String in _ULTRA_DESKTOP_GPU_TOKENS:
			if lower.contains(ultra_token):
				return Preset.RTX_ULTRA

	for igpu_token: String in _LAPTOP_IGPU_TOKENS:
		if lower.contains(igpu_token):
			return Preset.LAPTOP

	return Preset.HIGH


func detect_recommended_preset(adapter_name: Variant = null) -> Preset:
	if adapter_name != null:
		if adapter_name is String or adapter_name is StringName:
			return detect_preset_for_adapter(String(adapter_name))
		return Preset.LAPTOP

	detected_adapter_name = _query_video_adapter_name()
	if is_headless_or_dummy():
		return Preset.LAPTOP

	var classified: Preset = detect_preset_for_adapter(detected_adapter_name)
	if classified != Preset.RTX_ULTRA:
		var adapter_type: int = RenderingServer.get_video_adapter_type()
		if (
			adapter_type == RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU
			or adapter_type == RenderingDevice.DEVICE_TYPE_CPU
			or adapter_type == RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU
		):
			return Preset.LAPTOP
	return classified


func detect_recommended_preset_name(adapter_name: Variant = null) -> StringName:
	return get_preset_name(detect_recommended_preset(adapter_name))


func _game_state() -> GameStateScript:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/GameState") as GameStateScript


func _event_bus() -> EventBusScript:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/EventBus") as EventBusScript


func apply_preset(preset: Preset) -> void:
	var resolved: Preset = _sanitize_preset(preset)
	current_preset = resolved
	current_preset_name = get_preset_name(current_preset)

	_apply_rendering_server_settings(current_preset)
	_apply_viewport_settings(current_preset)

	var active_we: WorldEnvironment = world_environment
	var active_sun: DirectionalLight3D = directional_light
	if active_we != null:
		_apply_world_environment_internal(active_we, active_sun, current_preset)
	elif active_sun != null:
		_apply_directional_light_settings(active_sun, current_preset)

	# GameState.set_graphics_preset() already emits EventBus.graphics_preset_changed.
	# Emit directly on EventBus ONLY as fallback when GameState is unavailable.
	var gs: GameStateScript = _game_state()
	if gs != null:
		gs.set_graphics_preset(current_preset_name)
	else:
		var bus: EventBusScript = _event_bus()
		if bus != null:
			bus.graphics_preset_changed.emit(current_preset_name)


func apply_preset_by_name(preset_name: StringName) -> bool:
	var resolved: int = preset_from_name(preset_name)
	if resolved < 0:
		return false
	apply_preset(resolved as Preset)
	return true


func set_preset(preset_or_name: Variant) -> bool:
	var value_type: int = typeof(preset_or_name)
	if value_type == TYPE_INT:
		var iv: int = int(preset_or_name)
		if iv == Preset.RTX_ULTRA or iv == Preset.HIGH or iv == Preset.LAPTOP:
			apply_preset(iv as Preset)
			return true
		return false
	if value_type == TYPE_STRING_NAME:
		return apply_preset_by_name(preset_or_name as StringName)
	if value_type == TYPE_STRING:
		return apply_preset_by_name(StringName(preset_or_name as String))
	return false


func get_preset_name(preset: int = -1) -> StringName:
	var target: int = current_preset if preset < 0 else preset
	match target:
		Preset.RTX_ULTRA:
			return PRESET_RTX_ULTRA
		Preset.HIGH:
			return PRESET_HIGH
		Preset.LAPTOP:
			return PRESET_LAPTOP
		_:
			return PRESET_HIGH


func preset_from_name(preset_name: StringName) -> int:
	match preset_name:
		PRESET_RTX_ULTRA:
			return Preset.RTX_ULTRA
		PRESET_HIGH:
			return Preset.HIGH
		PRESET_LAPTOP:
			return Preset.LAPTOP
		_:
			return -1


func get_all_preset_names() -> Array[StringName]:
	var out: Array[StringName] = []
	out.assign(SchemasScript.ALL_GRAPHICS_PRESETS)
	return out


func register_world_environment(
	env_node: WorldEnvironment,
	sun_light: DirectionalLight3D = null,
	apply_now: bool = true
) -> void:
	if env_node == null or not is_instance_valid(env_node):
		world_environment = null
		if sun_light != null and is_instance_valid(sun_light):
			directional_light = sun_light
		else:
			directional_light = null
		return

	world_environment = env_node
	if sun_light != null and is_instance_valid(sun_light):
		directional_light = sun_light

	if apply_now:
		apply_to_world_environment(env_node, directional_light)


func unregister_world_environment() -> void:
	_world_env_ref = null
	_sun_light_ref = null


func register_directional_light(sun_light: DirectionalLight3D, apply_now: bool = true) -> void:
	directional_light = sun_light
	var active_sun: DirectionalLight3D = directional_light
	if apply_now and active_sun != null:
		_apply_directional_light_settings(active_sun, current_preset)


func apply_to_world_environment(
	world_env: WorldEnvironment,
	sun_light: DirectionalLight3D = null
) -> void:
	if world_env == null or not is_instance_valid(world_env):
		if sun_light != null and is_instance_valid(sun_light):
			directional_light = sun_light
			_apply_directional_light_settings(sun_light, current_preset)
		return

	world_environment = world_env
	if sun_light != null and is_instance_valid(sun_light):
		directional_light = sun_light

	_apply_rendering_server_settings(current_preset)
	_apply_viewport_settings(current_preset)
	_apply_world_environment_internal(world_env, directional_light, current_preset)


func apply_to_environment(env: Environment, preset: int = -1) -> void:
	if env == null:
		return

	var target: Preset = current_preset if preset < 0 else _sanitize_preset(preset)

	env.background_mode = Environment.BG_SKY
	if env.sky == null:
		env.sky = _create_default_night_sky()

	# AgX Tonemapper (Godot 4.6.3 uses tonemap_agx_white for AgX highlight rolloff;
	# set both tonemap_white and tonemap_agx_white for full engine & contract parity).
	env.tonemap_mode = Environment.TONE_MAPPER_AGX

	match target:
		Preset.RTX_ULTRA:
			env.tonemap_exposure = 1.05
			env.tonemap_white = 8.0
			env.tonemap_agx_white = 8.0
			env.tonemap_agx_contrast = 1.25

			# SDFGI: set sdfgi_cascades FIRST and sdfgi_min_cell_size SECOND.
			# Never write sdfgi_max_distance afterward (auto-derived: c0=12.8, max=819.2).
			env.sdfgi_enabled = true
			env.sdfgi_cascades = 6
			env.sdfgi_min_cell_size = 0.2
			env.sdfgi_bounce_feedback = 0.85
			env.sdfgi_energy = 1.15
			env.sdfgi_use_occlusion = true
			env.sdfgi_read_sky_light = true
			env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT

			# Volumetric Fog active; analytical depth fog disabled to prevent double fog.
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.022
			env.volumetric_fog_anisotropy = 0.64
			env.volumetric_fog_gi_inject = 1.35
			env.volumetric_fog_length = 220.0
			env.volumetric_fog_detail_spread = 2.0
			env.volumetric_fog_temporal_reprojection_enabled = true
			env.volumetric_fog_temporal_reprojection_amount = 0.90
			env.fog_enabled = false
			env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			env.fog_density = 0.0045
			env.fog_aerial_perspective = 0.65

			# Hi-Z Temporal SSR (full-res via RenderingServer.environment_set_ssr_half_size(false)).
			env.ssr_enabled = true
			env.ssr_max_steps = 96
			env.ssr_fade_in = 0.12
			env.ssr_fade_out = 2.0
			env.ssr_depth_tolerance = 0.25

			# SSAO + SSIL.
			env.ssao_enabled = true
			env.ssao_radius = 1.25
			env.ssao_intensity = 2.2
			env.ssao_ao_channel_affect = 1.0
			env.ssil_enabled = true
			env.ssil_radius = 5.0
			env.ssil_intensity = 1.15
			env.ssil_normal_rejection = 1.0

			# AgX HDR Glow (0-based level indices 0..6).
			env.glow_enabled = true
			env.glow_blend_mode = Environment.GLOW_BLEND_MODE_MIX
			env.glow_mix = 0.06
			env.glow_bloom = 0.06
			env.glow_intensity = 0.65
			env.glow_hdr_threshold = 1.10
			_apply_glow_levels(env, _GLOW_LEVELS_ULTRA)

		Preset.HIGH:
			env.tonemap_exposure = 1.05
			env.tonemap_white = 8.0
			env.tonemap_agx_white = 8.0
			env.tonemap_agx_contrast = 1.25

			# SDFGI: 4 cascades + 0.25 min cell size (auto-derived: c0=16.0, max=256.0).
			env.sdfgi_enabled = true
			env.sdfgi_cascades = 4
			env.sdfgi_min_cell_size = 0.25
			env.sdfgi_bounce_feedback = 0.75
			env.sdfgi_energy = 1.10
			env.sdfgi_use_occlusion = true
			env.sdfgi_read_sky_light = true
			env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_50_PERCENT

			# 64^3 Volumetric Fog; analytical depth fog disabled.
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.020
			env.volumetric_fog_anisotropy = 0.58
			env.volumetric_fog_gi_inject = 1.0
			env.volumetric_fog_length = 150.0
			env.volumetric_fog_detail_spread = 2.0
			env.volumetric_fog_temporal_reprojection_enabled = true
			env.volumetric_fog_temporal_reprojection_amount = 0.88
			env.fog_enabled = false
			env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			env.fog_density = 0.0045
			env.fog_aerial_perspective = 0.65

			# Half-res Hi-Z SSR.
			env.ssr_enabled = true
			env.ssr_max_steps = 48
			env.ssr_fade_in = 0.15
			env.ssr_fade_out = 2.2
			env.ssr_depth_tolerance = 0.30

			# Medium SSAO, SSIL disabled.
			env.ssao_enabled = true
			env.ssao_radius = 1.1
			env.ssao_intensity = 1.9
			env.ssao_ao_channel_affect = 0.85
			env.ssil_enabled = false

			# AgX HDR Glow.
			env.glow_enabled = true
			env.glow_blend_mode = Environment.GLOW_BLEND_MODE_MIX
			env.glow_mix = 0.05
			env.glow_bloom = 0.05
			env.glow_intensity = 0.60
			env.glow_hdr_threshold = 1.15
			_apply_glow_levels(env, _GLOW_LEVELS_HIGH)

		Preset.LAPTOP:
			env.tonemap_exposure = 1.08
			env.tonemap_white = 6.5
			env.tonemap_agx_white = 6.5
			env.tonemap_agx_contrast = 1.20

			# Heavy GPU features off for iGPU / laptop 60-90 FPS target.
			env.sdfgi_enabled = false
			env.volumetric_fog_enabled = false

			# Analytical exponential aerial fog fallback.
			env.fog_enabled = true
			env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			env.fog_density = 0.0045
			env.fog_aerial_perspective = 0.65

			env.ssr_enabled = false

			# Fast low-cost SSAO, SSIL off.
			env.ssao_enabled = true
			env.ssao_radius = 1.0
			env.ssao_intensity = 1.6
			env.ssao_ao_channel_affect = 0.65
			env.ssil_enabled = false

			# Lightweight 3-mip Screen Glow.
			env.glow_enabled = true
			env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
			env.glow_bloom = 0.04
			env.glow_intensity = 0.55
			env.glow_hdr_threshold = 1.20
			_apply_glow_levels(env, _GLOW_LEVELS_LAPTOP)


func create_default_night_environment(preset_override: StringName = &"") -> Environment:
	var target: Preset = current_preset
	if preset_override != &"":
		var parsed: int = preset_from_name(preset_override)
		if parsed >= 0:
			target = parsed as Preset

	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.background_energy_multiplier = 1.0
	env.sky = _create_default_night_sky()

	# Balanced West Lafayette cyberpunk night-storm ambient & reflection response
	# so the 49m Bell Tower and brick/limestone campus architecture remain legible
	# with crisp AgX shadow contrast (neither pitch-black nor washed out).
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.18, 0.21, 0.30, 1.0)
	env.ambient_light_energy = 0.75
	env.ambient_light_sky_contribution = 0.72
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# Cool storm-slate volumetric & analytical fog tint that catches Purdue Old Gold
	# Panopticon searchlights and campus streetlamps.
	env.volumetric_fog_albedo = Color(0.66, 0.71, 0.82, 1.0)
	env.volumetric_fog_emission = Color(0.032, 0.034, 0.052, 1.0)
	env.volumetric_fog_emission_energy = 0.25
	env.volumetric_fog_ambient_inject = 0.38
	env.volumetric_fog_sky_affect = 0.38

	env.fog_light_color = Color(0.135, 0.145, 0.205, 1.0)
	env.fog_light_energy = 0.82
	env.fog_sun_scatter = 0.14
	env.fog_sky_affect = 0.45

	apply_to_environment(env, target)
	return env


func get_detected_adapter_name() -> String:
	if detected_adapter_name.is_empty():
		detected_adapter_name = _query_video_adapter_name()
	return detected_adapter_name


func get_preset_summary(preset: int = -1) -> Dictionary:
	var target: int = current_preset if preset < 0 else preset
	match target:
		Preset.RTX_ULTRA:
			return {
				"name": String(PRESET_RTX_ULTRA),
				"sdfgi_cascades": 6,
				"volumetric_fog": true,
				"ssr_full_res": true,
				"ssao": true,
				"ssil": true,
				"shadow_atlas_size": 8192,
				"implemented": true,
				"tonemap_mode": "AGX",
				"tonemap_exposure": 1.05,
				"tonemap_white": 8.0,
				"tonemap_agx_white": 8.0,
				"tonemap_agx_contrast": 1.25,
				"sdfgi_enabled": true,
				"sdfgi_min_cell_size": 0.2,
				"volumetric_fog_size": 128,
				"volumetric_fog_length": 220.0,
				"analytical_fog": false,
				"ssr_enabled": true,
				"ssr_half_size": false,
				"ssr_max_steps": 96,
				"glow_bicubic_upscale": true,
				"msaa_3d": "MSAA_2X",
				"use_taa": true,
				"directional_shadow_splits": 4,
				"directional_shadow_max_distance": 320.0,
			}
		Preset.HIGH:
			return {
				"name": String(PRESET_HIGH),
				"sdfgi_cascades": 4,
				"volumetric_fog": true,
				"ssr_full_res": false,
				"ssao": true,
				"ssil": false,
				"shadow_atlas_size": 4096,
				"implemented": true,
				"tonemap_mode": "AGX",
				"tonemap_exposure": 1.05,
				"tonemap_white": 8.0,
				"tonemap_agx_white": 8.0,
				"tonemap_agx_contrast": 1.25,
				"sdfgi_enabled": true,
				"sdfgi_min_cell_size": 0.25,
				"volumetric_fog_size": 64,
				"volumetric_fog_length": 150.0,
				"analytical_fog": false,
				"ssr_enabled": true,
				"ssr_half_size": true,
				"ssr_max_steps": 48,
				"glow_bicubic_upscale": true,
				"msaa_3d": "MSAA_2X",
				"use_taa": true,
				"directional_shadow_splits": 4,
				"directional_shadow_max_distance": 220.0,
			}
		_:
			return {
				"name": String(PRESET_LAPTOP),
				"sdfgi_cascades": 0,
				"volumetric_fog": false,
				"ssr_full_res": false,
				"ssao": true,
				"ssil": false,
				"shadow_atlas_size": 2048,
				"implemented": true,
				"tonemap_mode": "AGX",
				"tonemap_exposure": 1.08,
				"tonemap_white": 6.5,
				"tonemap_agx_white": 6.5,
				"tonemap_agx_contrast": 1.20,
				"sdfgi_enabled": false,
				"sdfgi_min_cell_size": 0.0,
				"volumetric_fog_size": 0,
				"volumetric_fog_length": 0.0,
				"analytical_fog": true,
				"ssr_enabled": false,
				"ssr_half_size": true,
				"ssr_max_steps": 0,
				"glow_bicubic_upscale": false,
				"msaa_3d": "MSAA_DISABLED",
				"use_taa": false,
				"directional_shadow_splits": 2,
				"directional_shadow_max_distance": 140.0,
			}


func _is_software_or_dummy_adapter(lower: String) -> bool:
	if lower.is_empty():
		return true
	for token: String in _SOFTWARE_ADAPTER_TOKENS:
		if lower.contains(token):
			return true
	return false


func _sanitize_preset(preset: int) -> Preset:
	match preset:
		Preset.RTX_ULTRA:
			return Preset.RTX_ULTRA
		Preset.HIGH:
			return Preset.HIGH
		Preset.LAPTOP:
			return Preset.LAPTOP
		_:
			return Preset.HIGH


func _create_default_night_sky() -> Sky:
	var sky_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	# Deep midnight-indigo storm zenith over overcast storm slate warmed by subtle
	# Purdue Old Gold / amber West Lafayette urban horizon glow.
	sky_mat.sky_top_color = Color(0.028, 0.044, 0.095, 1.0)
	sky_mat.sky_horizon_color = Color(0.175, 0.152, 0.180, 1.0)
	sky_mat.sky_curve = 0.20
	sky_mat.sky_energy_multiplier = 0.95
	sky_mat.ground_bottom_color = Color(0.025, 0.028, 0.042, 1.0)
	sky_mat.ground_horizon_color = Color(0.115, 0.105, 0.125, 1.0)
	sky_mat.ground_curve = 0.05
	sky_mat.ground_energy_multiplier = 0.78
	sky_mat.sun_angle_max = 18.0
	sky_mat.sun_curve = 0.22
	sky_mat.use_debanding = true

	var sky: Sky = Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	return sky


func _apply_glow_levels(env: Environment, levels: PackedFloat32Array) -> void:
	var count: int = mini(levels.size(), 7)
	for i: int in range(count):
		env.set_glow_level(i, levels[i])


func _apply_world_environment_internal(
	world_env: WorldEnvironment,
	sun_light: DirectionalLight3D,
	preset: Preset
) -> void:
	if world_env.environment == null:
		world_env.environment = create_default_night_environment(get_preset_name(preset))
	else:
		apply_to_environment(world_env.environment, preset)

	if sun_light != null and is_instance_valid(sun_light):
		_apply_directional_light_settings(sun_light, preset)


func _apply_rendering_server_settings(preset: Preset) -> void:
	match preset:
		Preset.RTX_ULTRA:
			RenderingServer.directional_shadow_atlas_set_size(8192, false)
			RenderingServer.directional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_HIGH
			)
			RenderingServer.positional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_HIGH
			)
			RenderingServer.environment_set_volumetric_fog_volume_size(128, 128)
			RenderingServer.environment_set_volumetric_fog_filter_active(true)
			RenderingServer.environment_set_ssr_half_size(false)
			RenderingServer.environment_set_ssao_quality(
				RenderingServer.ENV_SSAO_QUALITY_ULTRA,
				true,
				0.5,
				2,
				50.0,
				300.0
			)
			RenderingServer.environment_set_ssil_quality(
				RenderingServer.ENV_SSIL_QUALITY_HIGH,
				true,
				0.5,
				4,
				50.0,
				300.0
			)
			RenderingServer.environment_glow_set_use_bicubic_upscale(true)

		Preset.HIGH:
			RenderingServer.directional_shadow_atlas_set_size(4096, false)
			RenderingServer.directional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
			)
			RenderingServer.positional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
			)
			RenderingServer.environment_set_volumetric_fog_volume_size(64, 64)
			RenderingServer.environment_set_volumetric_fog_filter_active(true)
			RenderingServer.environment_set_ssr_half_size(true)
			RenderingServer.environment_set_ssao_quality(
				RenderingServer.ENV_SSAO_QUALITY_MEDIUM,
				true,
				0.5,
				2,
				40.0,
				220.0
			)
			RenderingServer.environment_glow_set_use_bicubic_upscale(true)

		Preset.LAPTOP:
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			RenderingServer.directional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_LOW
			)
			RenderingServer.positional_soft_shadow_filter_set_quality(
				RenderingServer.SHADOW_QUALITY_SOFT_LOW
			)
			RenderingServer.environment_set_volumetric_fog_filter_active(false)
			RenderingServer.environment_set_ssr_half_size(true)
			RenderingServer.environment_set_ssao_quality(
				RenderingServer.ENV_SSAO_QUALITY_LOW,
				true,
				0.5,
				1,
				30.0,
				150.0
			)
			RenderingServer.environment_glow_set_use_bicubic_upscale(false)


func _apply_viewport_settings(preset: Preset) -> void:
	if not is_inside_tree():
		return
	var vp: Viewport = get_viewport()
	if vp == null or not is_instance_valid(vp):
		return

	match preset:
		Preset.RTX_ULTRA:
			vp.positional_shadow_atlas_size = 8192
			vp.positional_shadow_atlas_16_bits = false
			vp.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
			vp.positional_shadow_atlas_quad_1 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
			vp.positional_shadow_atlas_quad_2 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16
			vp.positional_shadow_atlas_quad_3 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_64
			vp.msaa_3d = Viewport.MSAA_2X
			vp.use_taa = true
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA

		Preset.HIGH:
			vp.positional_shadow_atlas_size = 4096
			vp.positional_shadow_atlas_16_bits = false
			vp.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
			vp.positional_shadow_atlas_quad_1 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
			vp.positional_shadow_atlas_quad_2 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16
			vp.positional_shadow_atlas_quad_3 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_64
			vp.msaa_3d = Viewport.MSAA_2X
			vp.use_taa = true
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA

		Preset.LAPTOP:
			vp.positional_shadow_atlas_size = 2048
			vp.positional_shadow_atlas_16_bits = true
			vp.positional_shadow_atlas_quad_0 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1
			vp.positional_shadow_atlas_quad_1 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_4
			vp.positional_shadow_atlas_quad_2 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16
			vp.positional_shadow_atlas_quad_3 = Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.use_taa = false
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA


func _apply_directional_light_settings(sun_light: DirectionalLight3D, preset: Preset) -> void:
	if sun_light == null or not is_instance_valid(sun_light):
		return

	sun_light.shadow_enabled = true
	match preset:
		Preset.RTX_ULTRA:
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun_light.directional_shadow_max_distance = 320.0
			sun_light.directional_shadow_blend_splits = true
			sun_light.directional_shadow_fade_start = 0.85
			sun_light.directional_shadow_split_1 = 0.08
			sun_light.directional_shadow_split_2 = 0.22
			sun_light.directional_shadow_split_3 = 0.52
			sun_light.shadow_blur = 1.25

		Preset.HIGH:
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun_light.directional_shadow_max_distance = 220.0
			sun_light.directional_shadow_blend_splits = true
			sun_light.directional_shadow_fade_start = 0.80
			sun_light.directional_shadow_split_1 = 0.10
			sun_light.directional_shadow_split_2 = 0.25
			sun_light.directional_shadow_split_3 = 0.55
			sun_light.shadow_blur = 1.0

		Preset.LAPTOP:
			sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun_light.directional_shadow_max_distance = 140.0
			sun_light.directional_shadow_blend_splits = false
			sun_light.directional_shadow_fade_start = 0.75
			sun_light.directional_shadow_split_1 = 0.25
			sun_light.shadow_blur = 0.8
