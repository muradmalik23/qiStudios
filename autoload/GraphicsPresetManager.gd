extends Node
## Runtime Graphics Preset Manager (Autoload #3).
## Manages GPU adapter auto-detection, live RTX_ULTRA / HIGH / LAPTOP switching
## across WorldEnvironment, Environment, DirectionalLight3D, RenderingServer, and
## Viewport settings, plus the canonical West Lafayette cyberpunk noir night-storm
## Environment builder (procedural storm_sky.gdshader, AgX noir grading, 6-cascade
## SDFGI, 128^3 Froxel Volumetric Fog, Hi-Z SSR, Ultra SSAO+SSIL) for Godot 4.6.3
## Vulkan 1.3+ Forward+.
## IMPORTANT: Must NOT declare `class_name` (collides with [autoload] GraphicsPresetManager).

const SchemasScript = preload("res://core/Schemas.gd")
const GameStateScript = preload("res://autoload/GameState.gd")
const EventBusScript = preload("res://autoload/EventBus.gd")

const _STORM_SKY_SHADER_PATH: String = "res://shaders/storm_sky.gdshader"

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

const _GLOW_LEVELS_ULTRA: PackedFloat32Array = [0.0, 0.85, 1.0, 0.90, 0.68, 0.42, 0.18]
const _GLOW_LEVELS_HIGH: PackedFloat32Array = [0.0, 0.78, 0.95, 0.80, 0.50, 0.24, 0.0]
const _GLOW_LEVELS_LAPTOP: PackedFloat32Array = [0.0, 0.80, 0.65, 0.35, 0.0, 0.0, 0.0]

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
	_apply_storm_sky_preset(env.sky, target)

	# AgX Tonemapper + Cinematic Cyberpunk Noir Environment Color Grading
	# (always active inside Environment so HUD-hidden showcase captures keep full contrast).
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.00
	env.adjustment_contrast = 1.12
	env.adjustment_saturation = 1.18

	match target:
		Preset.RTX_ULTRA:
			env.tonemap_exposure = 1.09
			env.tonemap_white = 8.0
			env.tonemap_agx_white = 8.0
			env.tonemap_agx_contrast = 1.34

			# SDFGI: set sdfgi_cascades FIRST and sdfgi_min_cell_size SECOND.
			# Never write sdfgi_max_distance afterward (auto-derived: c0=12.8, max=819.2).
			env.sdfgi_enabled = true
			env.sdfgi_cascades = 6
			env.sdfgi_min_cell_size = 0.2
			env.sdfgi_bounce_feedback = 0.85
			env.sdfgi_energy = 1.05
			env.sdfgi_use_occlusion = true
			env.sdfgi_read_sky_light = true
			env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT

			# 128^3 Froxel Volumetric Fog: crisp deep-indigo noir atmosphere, zero milky washout.
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.018
			env.volumetric_fog_anisotropy = 0.54
			env.volumetric_fog_gi_inject = 0.48
			env.volumetric_fog_albedo = Color(0.36, 0.44, 0.58, 1.0)
			env.volumetric_fog_emission = Color(0.006, 0.009, 0.018, 1.0)
			env.volumetric_fog_emission_energy = 0.04
			env.volumetric_fog_ambient_inject = 0.06
			env.volumetric_fog_sky_affect = 0.12
			env.volumetric_fog_length = 220.0
			env.volumetric_fog_detail_spread = 2.2
			env.volumetric_fog_temporal_reprojection_enabled = true
			env.volumetric_fog_temporal_reprojection_amount = 0.90
			env.fog_enabled = false
			env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			env.fog_density = 0.0042
			env.fog_aerial_perspective = 0.62

			# Hi-Z Temporal SSR (full-res via RenderingServer.environment_set_ssr_half_size(false)).
			env.ssr_enabled = true
			env.ssr_max_steps = 96
			env.ssr_fade_in = 0.10
			env.ssr_fade_out = 1.8
			env.ssr_depth_tolerance = 0.22

			# Ultra SSAO + SSIL.
			env.ssao_enabled = true
			env.ssao_radius = 1.35
			env.ssao_intensity = 2.4
			env.ssao_ao_channel_affect = 1.0
			env.ssil_enabled = true
			env.ssil_radius = 5.5
			env.ssil_intensity = 1.25
			env.ssil_normal_rejection = 1.0

			# AgX HDR Glow / Soft Halation (0-based level indices 0..6).
			env.glow_enabled = true
			env.glow_blend_mode = Environment.GLOW_BLEND_MODE_MIX
			env.glow_mix = 0.075
			env.glow_bloom = 0.08
			env.glow_intensity = 0.72
			env.glow_hdr_threshold = 1.08
			_apply_glow_levels(env, _GLOW_LEVELS_ULTRA)

		Preset.HIGH:
			env.tonemap_exposure = 1.09
			env.tonemap_white = 8.0
			env.tonemap_agx_white = 8.0
			env.tonemap_agx_contrast = 1.34

			# SDFGI: 4 cascades + 0.25 min cell size (auto-derived: c0=16.0, max=256.0).
			env.sdfgi_enabled = true
			env.sdfgi_cascades = 4
			env.sdfgi_min_cell_size = 0.25
			env.sdfgi_bounce_feedback = 0.78
			env.sdfgi_energy = 1.02
			env.sdfgi_use_occlusion = true
			env.sdfgi_read_sky_light = true
			env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_50_PERCENT

			# 64^3 Froxel Volumetric Fog; analytical depth fog disabled.
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.017
			env.volumetric_fog_anisotropy = 0.52
			env.volumetric_fog_gi_inject = 0.42
			env.volumetric_fog_albedo = Color(0.36, 0.44, 0.58, 1.0)
			env.volumetric_fog_emission = Color(0.006, 0.009, 0.018, 1.0)
			env.volumetric_fog_emission_energy = 0.04
			env.volumetric_fog_ambient_inject = 0.06
			env.volumetric_fog_sky_affect = 0.12
			env.volumetric_fog_length = 150.0
			env.volumetric_fog_detail_spread = 2.0
			env.volumetric_fog_temporal_reprojection_enabled = true
			env.volumetric_fog_temporal_reprojection_amount = 0.88
			env.fog_enabled = false
			env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			env.fog_density = 0.0042
			env.fog_aerial_perspective = 0.62

			# Half-res Hi-Z SSR.
			env.ssr_enabled = true
			env.ssr_max_steps = 48
			env.ssr_fade_in = 0.14
			env.ssr_fade_out = 2.0
			env.ssr_depth_tolerance = 0.28

			# Medium SSAO, SSIL disabled.
			env.ssao_enabled = true
			env.ssao_radius = 1.15
			env.ssao_intensity = 2.0
			env.ssao_ao_channel_affect = 0.85
			env.ssil_enabled = false

			# AgX HDR Glow.
			env.glow_enabled = true
			env.glow_blend_mode = Environment.GLOW_BLEND_MODE_MIX
			env.glow_mix = 0.06
			env.glow_bloom = 0.06
			env.glow_intensity = 0.64
			env.glow_hdr_threshold = 1.12
			_apply_glow_levels(env, _GLOW_LEVELS_HIGH)

		Preset.LAPTOP:
			env.tonemap_exposure = 1.10
			env.tonemap_white = 6.5
			env.tonemap_agx_white = 6.5
			env.tonemap_agx_contrast = 1.24

			# Heavy GPU features off for iGPU / laptop 60-90 FPS target.
			env.sdfgi_enabled = false
			env.volumetric_fog_enabled = false

			# Analytical exponential aerial fog fallback.
			env.fog_enabled = true
			env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			env.fog_density = 0.0042
			env.fog_aerial_perspective = 0.62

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
			env.glow_bloom = 0.045
			env.glow_intensity = 0.56
			env.glow_hdr_threshold = 1.18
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

	# Balanced West Lafayette cyberpunk noir ambient & reflection response:
	# velvety indigo night shadows with popping Old Gold / Electric Cyan / Crimson accents.
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.11, 0.145, 0.24, 1.0)
	env.ambient_light_energy = 0.50
	env.ambient_light_sky_contribution = 0.75
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# Crisp dark-slate volumetric & analytical fog tint that catches Purdue Old Gold
	# Panopticon searchlights and campus streetlamps without milky washout.
	env.volumetric_fog_albedo = Color(0.36, 0.44, 0.58, 1.0)
	env.volumetric_fog_emission = Color(0.006, 0.009, 0.018, 1.0)
	env.volumetric_fog_emission_energy = 0.04
	env.volumetric_fog_ambient_inject = 0.06
	env.volumetric_fog_sky_affect = 0.12

	env.fog_light_color = Color(0.11, 0.135, 0.21, 1.0)
	env.fog_light_energy = 0.78
	env.fog_sun_scatter = 0.16
	env.fog_sky_affect = 0.36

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
				"tonemap_exposure": 1.09,
				"tonemap_white": 8.0,
				"tonemap_agx_white": 8.0,
				"tonemap_agx_contrast": 1.34,
				"sdfgi_enabled": true,
				"sdfgi_min_cell_size": 0.2,
				"volumetric_fog_size": 128,
				"volumetric_fog_density": 0.018,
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
				"tonemap_exposure": 1.09,
				"tonemap_white": 8.0,
				"tonemap_agx_white": 8.0,
				"tonemap_agx_contrast": 1.34,
				"sdfgi_enabled": true,
				"sdfgi_min_cell_size": 0.25,
				"volumetric_fog_size": 64,
				"volumetric_fog_density": 0.017,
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
				"tonemap_exposure": 1.10,
				"tonemap_white": 6.5,
				"tonemap_agx_white": 6.5,
				"tonemap_agx_contrast": 1.24,
				"sdfgi_enabled": false,
				"sdfgi_min_cell_size": 0.0,
				"volumetric_fog_size": 0,
				"volumetric_fog_density": 0.0,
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
	var sky: Sky = Sky.new()
	# PROCESS_MODE_INCREMENTAL prevents TIME-driven storm_sky.gdshader from re-baking
	# the entire 6-face radiance cubemap mipchain every single frame (~1.5 ms GPU savings!).
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	if ResourceLoader.exists(_STORM_SKY_SHADER_PATH):
		var storm_shader: Shader = ResourceLoader.load(_STORM_SKY_SHADER_PATH) as Shader
		if storm_shader != null:
			var sky_mat: ShaderMaterial = ShaderMaterial.new()
			sky_mat.shader = storm_shader
			sky_mat.set_shader_parameter(&"zenith_color", Color(0.016, 0.026, 0.068, 1.0))
			sky_mat.set_shader_parameter(&"horizon_color", Color(0.115, 0.130, 0.195, 1.0))
			sky_mat.set_shader_parameter(&"city_glow_color", Color(0.88, 0.56, 0.20, 1.0))
			sky_mat.set_shader_parameter(&"cloud_dark_color", Color(0.024, 0.036, 0.072, 1.0))
			sky_mat.set_shader_parameter(&"cloud_lit_color", Color(0.28, 0.44, 0.68, 1.0))
			sky_mat.set_shader_parameter(&"moon_dir", Vector3(-0.42, 0.61, 0.67))
			sky_mat.set_shader_parameter(&"moon_color", Color(0.68, 0.82, 1.00, 1.0))
			sky_mat.set_shader_parameter(&"cloud_coverage", 0.64)
			sky_mat.set_shader_parameter(&"cloud_speed", 0.016)
			sky_mat.set_shader_parameter(&"city_glow_intensity", 0.62)
			sky_mat.set_shader_parameter(&"lightning_flash", 0.0)
			sky_mat.set_shader_parameter(&"heat_crimson_tint", 0.0)
			sky_mat.set_shader_parameter(&"sky_energy", 1.15)
			sky.sky_material = sky_mat
			return sky

	# Graceful fallback ONLY if storm_sky.gdshader fails to load.
	var fallback_mat: ProceduralSkyMaterial = ProceduralSkyMaterial.new()
	fallback_mat.sky_top_color = Color(0.016, 0.026, 0.068, 1.0)
	fallback_mat.sky_horizon_color = Color(0.145, 0.140, 0.195, 1.0)
	fallback_mat.sky_curve = 0.20
	fallback_mat.sky_energy_multiplier = 1.05
	fallback_mat.ground_bottom_color = Color(0.018, 0.022, 0.036, 1.0)
	fallback_mat.ground_horizon_color = Color(0.105, 0.098, 0.125, 1.0)
	fallback_mat.ground_curve = 0.05
	fallback_mat.ground_energy_multiplier = 0.78
	fallback_mat.sun_angle_max = 18.0
	fallback_mat.sun_curve = 0.22
	fallback_mat.use_debanding = true
	sky.sky_material = fallback_mat
	return sky


func _apply_storm_sky_preset(sky: Sky, preset: Preset) -> void:
	if sky == null or not (sky.sky_material is ShaderMaterial):
		return
	var smat: ShaderMaterial = sky.sky_material as ShaderMaterial
	if smat.shader == null or smat.shader.resource_path != _STORM_SKY_SHADER_PATH:
		return
	match preset:
		Preset.RTX_ULTRA:
			smat.set_shader_parameter(&"cloud_coverage", 0.64)
			smat.set_shader_parameter(&"sky_energy", 1.15)
		Preset.HIGH:
			smat.set_shader_parameter(&"cloud_coverage", 0.60)
			smat.set_shader_parameter(&"sky_energy", 1.12)
		Preset.LAPTOP:
			smat.set_shader_parameter(&"cloud_coverage", 0.54)
			smat.set_shader_parameter(&"sky_energy", 1.08)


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
				1,
				50.0,
				300.0
			)
			RenderingServer.environment_set_ssil_quality(
				RenderingServer.ENV_SSIL_QUALITY_HIGH,
				true,
				0.5,
				2,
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

	vp.use_debanding = true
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
