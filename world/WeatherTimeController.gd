class_name WeatherTimeController
extends Node3D
## Dynamic Weather, 24-Hour Time Cycle & Layered Atmosphere Controller (Milestone M4A-1).
## Drives Purdue West Lafayette night/rain/storm/cryo atmosphere, non-clobbering
## global_rain_wetness shader synchronization, GraphicsPresetManager-safe fog modulation,
## GPU rain & splash particle volumes with Steam Tunnel suppression, lightning flashes,
## and 4-star/5-star amber-crimson sky escalation.

const SchemasScript = preload("res://core/Schemas.gd")

const GLOBAL_RAIN_WETNESS_PARAM: StringName = &"global_rain_wetness"
const GLOBAL_RAIN_WETNESS_NAME: String = "global_rain_wetness"
const _CAMPUS_LAYOUT_SCRIPT_PATH: String = "res://procgen/CampusLayoutGenerator.gd"

const DEFAULT_TIME_OF_DAY_HOURS: float = 19.75
const DEFAULT_RAIN_WETNESS: float = 0.65
const DEFAULT_TIME_SCALE_HOURS_PER_SEC: float = 1.0 / 180.0
const DEFAULT_TRANSITION_DURATION_SEC: float = 0.8
const DEFAULT_WEATHER_CYCLE_PERIOD_SEC: float = 180.0

const FOG_DENSITY_MIN: float = 0.0020
# Deep night (22:00-04:00) multipliers on top of the blue-hour look.
const NIGHT_DEEP_MOON_MUL: float = 0.55
const NIGHT_DEEP_SKY_MUL: float = 0.5
const NIGHT_DEEP_AMBIENT_MUL: float = 0.72
const FOG_DENSITY_MAX_ULTRA: float = 0.0050
const FOG_DENSITY_MAX_HIGH: float = 0.0047
const ANALYTICAL_FOG_MIN: float = 0.0008
const ANALYTICAL_FOG_MAX_LAPTOP: float = 0.0032

const STEAM_TUNNEL_RAIN_SUPPRESS_Y: float = -5.0
const RAIN_STREAK_MAX_PARTICLES: int = 1800
const RAIN_SPLASH_MAX_PARTICLES: int = 360
const _EXTERNAL_RAIN_STREAK_BASE_AMOUNT: float = 960.0
const _EXTERNAL_RAIN_SPLASH_BASE_AMOUNT: float = 240.0

const WEATHER_PRESETS: Dictionary = {
	&"clear_night": {
		"wetness": 0.10,
		"vol_fog_ultra": 0.0022,
		"vol_fog_high": 0.0021,
		"anal_fog_laptop": 0.0009,
		"anisotropy": 0.52,
		"cloud_coverage": 0.30,
		"cloud_speed": 0.010,
		"rain_ratio": 0.0,
		"splash_ratio": 0.0,
		"lightning_min": 0.0,
		"lightning_max": 0.0,
		"lightning_strength": 0.0,
		"sky_top": Color(0.105, 0.155, 0.255, 1.0),
		"sky_horizon": Color(0.285, 0.345, 0.435, 1.0),
		"ground_horizon": Color(0.16, 0.19, 0.24, 1.0),
		"fog_albedo": Color(0.54, 0.62, 0.74, 1.0),
		"fog_emission": Color(0.016, 0.022, 0.034, 1.0),
		"fog_emission_energy": 0.014,
		"ambient_color": Color(0.34, 0.42, 0.56, 1.0),
		"ambient_energy": 0.88,
		"light_color": Color(0.76, 0.84, 0.96, 1.0),
		"light_energy_mul": 0.98,
	},
	&"light_rain": {
		"wetness": 0.65,
		"vol_fog_ultra": 0.0028,
		"vol_fog_high": 0.0027,
		"anal_fog_laptop": 0.0012,
		"anisotropy": 0.55,
		"cloud_coverage": 0.78,
		"cloud_speed": 0.016,
		"rain_ratio": 0.55,
		"splash_ratio": 0.50,
		"lightning_min": 32.0,
		"lightning_max": 48.0,
		"lightning_strength": 0.45,
		"sky_top": Color(0.105, 0.155, 0.255, 1.0),
		"sky_horizon": Color(0.285, 0.345, 0.435, 1.0),
		"ground_horizon": Color(0.16, 0.19, 0.24, 1.0),
		"fog_albedo": Color(0.55, 0.63, 0.74, 1.0),
		"fog_emission": Color(0.018, 0.024, 0.036, 1.0),
		"fog_emission_energy": 0.018,
		"ambient_color": Color(0.36, 0.44, 0.58, 1.0),
		"ambient_energy": 0.94,
		"light_color": Color(0.74, 0.82, 0.95, 1.0),
		"light_energy_mul": 0.92,
	},
	&"wabash_storm": {
		"wetness": 0.95,
		"vol_fog_ultra": 0.0040,
		"vol_fog_high": 0.0038,
		"anal_fog_laptop": 0.0019,
		"anisotropy": 0.58,
		"cloud_coverage": 0.88,
		"cloud_speed": 0.030,
		"rain_ratio": 1.0,
		"splash_ratio": 1.0,
		"lightning_min": 11.0,
		"lightning_max": 22.0,
		"lightning_strength": 1.0,
		"sky_top": Color(0.090, 0.135, 0.225, 1.0),
		"sky_horizon": Color(0.255, 0.312, 0.400, 1.0),
		"ground_horizon": Color(0.145, 0.175, 0.225, 1.0),
		"fog_albedo": Color(0.52, 0.60, 0.71, 1.0),
		"fog_emission": Color(0.018, 0.024, 0.036, 1.0),
		"fog_emission_energy": 0.020,
		"ambient_color": Color(0.34, 0.42, 0.56, 1.0),
		"ambient_energy": 0.90,
		"light_color": Color(0.72, 0.80, 0.94, 1.0),
		"light_energy_mul": 0.88,
	},
	&"cryo_fog": {
		"wetness": 0.34,
		"vol_fog_ultra": 0.0050,
		"vol_fog_high": 0.0047,
		"anal_fog_laptop": 0.0028,
		"anisotropy": 0.56,
		"cloud_coverage": 0.62,
		"cloud_speed": 0.012,
		"rain_ratio": 0.18,
		"splash_ratio": 0.15,
		"lightning_min": 0.0,
		"lightning_max": 0.0,
		"lightning_strength": 0.0,
		"sky_top": Color(0.088, 0.145, 0.235, 1.0),
		"sky_horizon": Color(0.245, 0.335, 0.435, 1.0),
		"ground_horizon": Color(0.140, 0.185, 0.240, 1.0),
		"fog_albedo": Color(0.50, 0.62, 0.74, 1.0),
		"fog_emission": Color(0.018, 0.032, 0.044, 1.0),
		"fog_emission_energy": 0.024,
		"ambient_color": Color(0.32, 0.43, 0.58, 1.0),
		"ambient_energy": 0.90,
		"light_color": Color(0.72, 0.83, 0.95, 1.0),
		"light_energy_mul": 0.88,
	},
}

const WEATHER_CYCLE_SEQUENCE: Array[StringName] = [
	&"light_rain",
	&"wabash_storm",
	&"clear_night",
	&"cryo_fog",
]

@export var auto_cycle_enabled: bool = true
@export var auto_weather_cycle_enabled: bool = false
@export var time_scale_hours_per_sec: float = DEFAULT_TIME_SCALE_HOURS_PER_SEC
@export var transition_duration_sec: float = DEFAULT_TRANSITION_DURATION_SEC
@export var weather_cycle_period_sec: float = DEFAULT_WEATHER_CYCLE_PERIOD_SEC
@export var enable_thunder_audio: bool = true
@export var use_external_rain_rig: bool = false

var current_weather: StringName = SchemasScript.WEATHER_LIGHT_RAIN

var _rain_wetness: float = DEFAULT_RAIN_WETNESS
var _target_rain_wetness: float = DEFAULT_RAIN_WETNESS
var _last_pushed_rain_wetness: float = -1.0
var _time_of_day_hours: float = DEFAULT_TIME_OF_DAY_HOURS
var _last_applied_clock_hours: float = DEFAULT_TIME_OF_DAY_HOURS
var _has_explicit_wetness_override: bool = false

var _active_preset: StringName = SchemasScript.PRESET_RTX_ULTRA
var _current_fog_density: float = 0.0028
var _target_fog_density: float = 0.0028
var _current_analytical_fog_density: float = 0.0012
var _target_analytical_fog_density: float = 0.0012
var _current_anisotropy: float = 0.55
var _target_anisotropy: float = 0.55
var _current_cloud_coverage: float = 0.78
var _target_cloud_coverage: float = 0.78
var _current_cloud_speed: float = 0.016
var _target_cloud_speed: float = 0.016

var _current_sky_top: Color = Color(0.105, 0.155, 0.255, 1.0)
var _target_sky_top: Color = Color(0.105, 0.155, 0.255, 1.0)
var _current_sky_horizon: Color = Color(0.285, 0.345, 0.435, 1.0)
var _target_sky_horizon: Color = Color(0.285, 0.345, 0.435, 1.0)
var _current_ground_horizon: Color = Color(0.16, 0.19, 0.24, 1.0)
var _target_ground_horizon: Color = Color(0.16, 0.19, 0.24, 1.0)
var _current_fog_albedo: Color = Color(0.55, 0.63, 0.74, 1.0)
var _target_fog_albedo: Color = Color(0.55, 0.63, 0.74, 1.0)
var _current_fog_emission: Color = Color(0.018, 0.024, 0.036, 1.0)
var _target_fog_emission: Color = Color(0.018, 0.024, 0.036, 1.0)
var _current_fog_emission_energy: float = 0.018
var _target_fog_emission_energy: float = 0.018
var _current_ambient_color: Color = Color(0.36, 0.44, 0.58, 1.0)
var _target_ambient_color: Color = Color(0.36, 0.44, 0.58, 1.0)
var _current_ambient_energy: float = 0.94
var _target_ambient_energy: float = 0.94
var _current_light_color: Color = Color(0.74, 0.82, 0.95, 1.0)
var _target_light_color: Color = Color(0.74, 0.82, 0.95, 1.0)
var _current_light_energy_mul: float = 0.92
var _target_light_energy_mul: float = 0.92

var _current_rain_ratio: float = 0.55
var _target_rain_ratio: float = 0.55
var _current_splash_ratio: float = 0.50
var _target_splash_ratio: float = 0.50
var _is_raining: bool = true
var _effective_rain_count: int = 0
var _rain_suppressed_underground: bool = false

var _is_transitioning: bool = false
var _transition_elapsed: float = 0.0
var _transition_total: float = DEFAULT_TRANSITION_DURATION_SEC
var _start_rain_wetness: float = DEFAULT_RAIN_WETNESS
var _start_fog_density: float = 0.0028
var _start_analytical_fog_density: float = 0.0012
var _start_anisotropy: float = 0.55
var _start_cloud_coverage: float = 0.78
var _start_cloud_speed: float = 0.016
var _start_rain_ratio: float = 0.55
var _start_splash_ratio: float = 0.50
var _start_sky_top: Color = Color(0.105, 0.155, 0.255, 1.0)
var _start_sky_horizon: Color = Color(0.285, 0.345, 0.435, 1.0)
var _start_ground_horizon: Color = Color(0.16, 0.19, 0.24, 1.0)
var _start_fog_albedo: Color = Color(0.55, 0.63, 0.74, 1.0)
var _start_fog_emission: Color = Color(0.018, 0.024, 0.036, 1.0)
var _start_fog_emission_energy: float = 0.018
var _start_ambient_color: Color = Color(0.36, 0.44, 0.58, 1.0)
var _start_ambient_energy: float = 0.94
var _start_light_color: Color = Color(0.74, 0.82, 0.95, 1.0)
var _start_light_energy_mul: float = 0.92

var _lightning_intensity: float = 0.0
var _lightning_flash_age: float = -1.0
var _lightning_flash_strength: float = 0.0
var _lightning_cooldown: float = 36.0
var _weather_cycle_elapsed: float = 0.0
var _weather_cycle_index: int = 0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

var _heat_stars: int = 0
var _heat_tint_blend: float = 0.0
var _target_heat_tint_blend: float = 0.0
var _heat_tint_color: Color = Color(0.95, 0.44, 0.14, 1.0)

var _is_emitting_weather_signal: bool = false
var _signals_connected: bool = false

var _world_env_ref: WeakRef = null
var _direct_env: Environment = null
var _dir_light_ref: WeakRef = null
var _follow_target_ref: WeakRef = null
var _external_atmo_ref: WeakRef = null
var _campus_layout_script: Script = null
var _campus_layout_has_skyline_getter: int = -1

var _rain_streaks: GPUParticles3D = null
var _rain_splashes: GPUParticles3D = null

var rain_wetness: float:
	get:
		return _rain_wetness
	set(value):
		set_rain_wetness(value)

var time_of_day_hours: float:
	get:
		return _time_of_day_hours
	set(value):
		set_time_of_day(value)

var time_of_day: float:
	get:
		return _time_of_day_hours
	set(value):
		set_time_of_day(value)

var world_environment: WorldEnvironment:
	get:
		return _get_bound_world_environment()
	set(value):
		bind_environment(value)

var environment: Environment:
	get:
		return _resolve_environment()
	set(value):
		set_environment(value)

var directional_light: DirectionalLight3D:
	get:
		return _get_bound_directional_light()
	set(value):
		bind_directional_light(value)


static func normalize_weather_id(raw_id: Variant) -> StringName:
	if raw_id == null:
		return &""
	if not (raw_id is StringName or raw_id is String):
		return &""
	var token: String = str(raw_id).strip_edges().to_lower()
	match token:
		"clear_night", "clear", "dry", "dusk", "night":
			return SchemasScript.WEATHER_CLEAR_NIGHT
		"light_rain", "rain", "drizzle", "overcast_rain":
			return SchemasScript.WEATHER_LIGHT_RAIN
		"wabash_storm", "thunderstorm", "storm", "heavy_rain", "rain_storm":
			return SchemasScript.WEATHER_WABASH_STORM
		"cryo_fog", "cryo_mist", "fog", "mist":
			return SchemasScript.WEATHER_CRYO_FOG
		_:
			return &""


static func _normalize_hours(hours: float) -> float:
	var wrapped: float = fposmod(hours, 24.0)
	if not is_finite(wrapped) or wrapped < 0.0 or wrapped >= 24.0:
		return 0.0
	return wrapped


static func _wrap_hour_diff(a: float, b: float) -> float:
	return fposmod(a - b + 12.0, 24.0) - 12.0


static func _colors_differ(a: Color, b: Color, eps: float = 0.0005) -> bool:
	return (
		absf(a.r - b.r) > eps
		or absf(a.g - b.g) > eps
		or absf(a.b - b.b) > eps
		or absf(a.a - b.a) > eps
	)


func _ready() -> void:
	_rng.seed = 407921
	_sync_active_preset_from_manager()
	_sync_initial_heat_state()
	_build_rain_particle_rigs()
	_auto_discover_scene_bindings()
	_connect_event_bus_signals()

	# Snap internal defaults to current_weather without stomping external state later on idle frames.
	_snap_preset_visuals(current_weather, _rain_wetness, false)
	_push_rain_wetness_shader_global(true)
	_apply_environment_atmosphere()
	_apply_directional_light()
	_last_applied_clock_hours = _time_of_day_hours
	_update_rain_particles()


func _exit_tree() -> void:
	_disconnect_event_bus_signals()
	_external_atmo_ref = null
	_campus_layout_script = null


func _process(delta: float) -> void:
	step_simulation(delta)


func set_weather(weather_id: Variant, immediate_or_wetness: Variant = false) -> bool:
	var canonical: StringName = normalize_weather_id(weather_id)
	if canonical == &"":
		return false

	var preset: Dictionary = WEATHER_PRESETS[canonical] as Dictionary
	var target_wet: float = float(preset["wetness"])
	var immediate: bool = false
	var explicit_wetness: bool = false

	if immediate_or_wetness is bool:
		immediate = bool(immediate_or_wetness)
	elif immediate_or_wetness is float or immediate_or_wetness is int:
		var numeric_wet: float = float(immediate_or_wetness)
		if not is_finite(numeric_wet):
			return false
		target_wet = clampf(numeric_wet, 0.0, 1.0)
		immediate = true
		explicit_wetness = true

	current_weather = canonical
	_schedule_next_lightning(canonical)

	if immediate:
		_snap_preset_visuals(canonical, target_wet, explicit_wetness)
		_push_rain_wetness_shader_global(true)
		_apply_environment_atmosphere()
		_apply_directional_light()
		_last_applied_clock_hours = _time_of_day_hours
		_update_rain_particles()
		_emit_weather_state_changed()
		return true

	_begin_transition_to_preset(canonical, target_wet)
	_push_rain_wetness_shader_global(false)
	_emit_weather_state_changed(_target_rain_wetness)
	return true


func set_weather_state(weather_id: Variant, wetness_override: float = -1.0) -> bool:
	if not is_finite(wetness_override):
		return false
	if wetness_override >= 0.0:
		return set_weather(weather_id, clampf(wetness_override, 0.0, 1.0))
	return set_weather(weather_id, false)


func set_rain_wetness(wetness: float) -> void:
	if not is_finite(wetness):
		return
	var clamped: float = clampf(wetness, 0.0, 1.0)
	_rain_wetness = clamped
	_target_rain_wetness = clamped
	_is_transitioning = false
	_has_explicit_wetness_override = true

	var max_vol_fog: float = _get_max_volumetric_fog_for_preset()
	var proportional_vol_fog: float = clampf(
		lerpf(FOG_DENSITY_MIN, max_vol_fog, clamped),
		FOG_DENSITY_MIN,
		max_vol_fog
	)
	var proportional_anal_fog: float = clampf(
		lerpf(ANALYTICAL_FOG_MIN, ANALYTICAL_FOG_MAX_LAPTOP, clamped),
		ANALYTICAL_FOG_MIN,
		ANALYTICAL_FOG_MAX_LAPTOP
	)
	_current_fog_density = proportional_vol_fog
	_target_fog_density = proportional_vol_fog
	_current_analytical_fog_density = proportional_anal_fog
	_target_analytical_fog_density = proportional_anal_fog

	var rain_r: float = clampf((clamped - 0.12) / 0.83, 0.0, 1.0) if clamped > 0.12 else 0.0
	var splash_r: float = clampf((clamped - 0.35) / 0.60, 0.0, 1.0) if clamped > 0.35 else 0.0
	_current_rain_ratio = rain_r
	_target_rain_ratio = rain_r
	_current_splash_ratio = splash_r
	_target_splash_ratio = splash_r

	_push_rain_wetness_shader_global(true)
	_apply_environment_atmosphere()
	_update_rain_particles()
	_emit_weather_state_changed()


func get_rain_wetness() -> float:
	return _rain_wetness


func get_weather_state() -> Dictionary:
	return {
		"weather_id": current_weather,
		"rain_wetness": _rain_wetness,
		"target_rain_wetness": _target_rain_wetness,
		"time_of_day_hours": _time_of_day_hours,
		"volumetric_fog_density": _current_fog_density,
		"analytical_fog_density": _current_analytical_fog_density,
		"lightning_intensity": _lightning_intensity,
		"is_raining": _is_raining,
		"rain_particle_count": _effective_rain_count,
		"active_preset": _active_preset,
	}


func set_time_of_day(hours: float) -> void:
	if not is_finite(hours):
		return
	_time_of_day_hours = _normalize_hours(hours)
	_last_applied_clock_hours = _time_of_day_hours
	_apply_environment_atmosphere()
	_apply_directional_light()


func get_time_of_day() -> float:
	return _time_of_day_hours


func advance_hours(delta_hours: float) -> void:
	if not is_finite(delta_hours):
		return
	set_time_of_day(_time_of_day_hours + delta_hours)


func advance_time(delta_sec: float) -> void:
	step_simulation(delta_sec)


func step_simulation(delta_sec: float) -> void:
	if not is_finite(delta_sec) or delta_sec <= 0.0:
		return
	var dt: float = minf(delta_sec, 1.0)

	var env_dirty: bool = false
	var light_dirty: bool = false

	# 1. Slow 24-hour clock progression (throttled passive visual refreshes to preserve 1440p FPS)
	if auto_cycle_enabled and is_finite(time_scale_hours_per_sec) and absf(time_scale_hours_per_sec) > 0.0:
		_time_of_day_hours = _normalize_hours(_time_of_day_hours + time_scale_hours_per_sec * dt)
		if absf(_wrap_hour_diff(_time_of_day_hours, _last_applied_clock_hours)) >= 0.01:
			env_dirty = true
			light_dirty = true

	# 2. Optional automatic weather cycling (disabled by default for deterministic tests/captures)
	if auto_weather_cycle_enabled and is_finite(weather_cycle_period_sec) and weather_cycle_period_sec > 1.0:
		_weather_cycle_elapsed += dt
		if _weather_cycle_elapsed >= weather_cycle_period_sec:
			_weather_cycle_elapsed = fposmod(_weather_cycle_elapsed, weather_cycle_period_sec)
			_weather_cycle_index = (_weather_cycle_index + 1) % WEATHER_CYCLE_SEQUENCE.size()
			set_weather(WEATHER_CYCLE_SEQUENCE[_weather_cycle_index], false)

	# 3. Smooth weather transition ramp
	if _is_transitioning:
		var prev_wetness: float = _rain_wetness
		_transition_elapsed += dt
		var denom: float = maxf(_transition_total, 0.001)
		var t_raw: float = clampf(_transition_elapsed / denom, 0.0, 1.0)
		var t: float = t_raw * t_raw * (3.0 - 2.0 * t_raw)

		_rain_wetness = clampf(lerpf(_start_rain_wetness, _target_rain_wetness, t), 0.0, 1.0)
		_current_fog_density = lerpf(_start_fog_density, _target_fog_density, t)
		_current_analytical_fog_density = lerpf(_start_analytical_fog_density, _target_analytical_fog_density, t)
		_current_anisotropy = lerpf(_start_anisotropy, _target_anisotropy, t)
		_current_cloud_coverage = lerpf(_start_cloud_coverage, _target_cloud_coverage, t)
		_current_cloud_speed = lerpf(_start_cloud_speed, _target_cloud_speed, t)
		_current_rain_ratio = lerpf(_start_rain_ratio, _target_rain_ratio, t)
		_current_splash_ratio = lerpf(_start_splash_ratio, _target_splash_ratio, t)

		_current_sky_top = _start_sky_top.lerp(_target_sky_top, t)
		_current_sky_horizon = _start_sky_horizon.lerp(_target_sky_horizon, t)
		_current_ground_horizon = _start_ground_horizon.lerp(_target_ground_horizon, t)
		_current_fog_albedo = _start_fog_albedo.lerp(_target_fog_albedo, t)
		_current_fog_emission = _start_fog_emission.lerp(_target_fog_emission, t)
		_current_fog_emission_energy = lerpf(_start_fog_emission_energy, _target_fog_emission_energy, t)
		_current_ambient_color = _start_ambient_color.lerp(_target_ambient_color, t)
		_current_ambient_energy = lerpf(_start_ambient_energy, _target_ambient_energy, t)
		_current_light_color = _start_light_color.lerp(_target_light_color, t)
		_current_light_energy_mul = lerpf(_start_light_energy_mul, _target_light_energy_mul, t)

		if absf(_rain_wetness - prev_wetness) > 0.0001:
			_push_rain_wetness_shader_global(false)

		env_dirty = true
		light_dirty = true

		if t_raw >= 1.0:
			_is_transitioning = false
			_rain_wetness = _target_rain_wetness
			_push_rain_wetness_shader_global(false)

	# 4. Heat 4-star/5-star amber-crimson atmospheric shift
	if absf(_heat_tint_blend - _target_heat_tint_blend) > 0.0005:
		var blend_step: float = minf(1.0, dt * 1.8)
		_heat_tint_blend = lerpf(_heat_tint_blend, _target_heat_tint_blend, blend_step)
		env_dirty = true

	# 5. Double-peak storm lightning flash simulation
	if _step_lightning(dt):
		env_dirty = true
		light_dirty = true

	if env_dirty:
		_apply_environment_atmosphere()
	if light_dirty:
		_apply_directional_light()
	if env_dirty or light_dirty:
		_last_applied_clock_hours = _time_of_day_hours

	_update_rain_particles()


func bind_environment(env_node: WorldEnvironment) -> void:
	if env_node != null and is_instance_valid(env_node):
		_world_env_ref = weakref(env_node)
		if env_node.environment != null:
			_direct_env = null
	else:
		_world_env_ref = null
	_apply_environment_atmosphere()
	_last_applied_clock_hours = _time_of_day_hours


func set_world_environment(env_node: WorldEnvironment) -> void:
	bind_environment(env_node)


func bind_world_environment(env_node: WorldEnvironment) -> void:
	bind_environment(env_node)


func set_environment(env: Environment) -> void:
	_direct_env = env
	_apply_environment_atmosphere()
	_last_applied_clock_hours = _time_of_day_hours


func bind_directional_light(light: DirectionalLight3D) -> void:
	if light != null and is_instance_valid(light):
		_dir_light_ref = weakref(light)
	else:
		_dir_light_ref = null
	_apply_directional_light()
	_last_applied_clock_hours = _time_of_day_hours


func set_directional_light(light: DirectionalLight3D) -> void:
	bind_directional_light(light)


func set_follow_target(target: Node3D) -> void:
	if target != null and is_instance_valid(target):
		_follow_target_ref = weakref(target)
	else:
		_follow_target_ref = null
	_update_rain_particles()


func bind_atmosphere_fx(atmo_root: Node3D) -> void:
	if atmo_root != null and is_instance_valid(atmo_root):
		_external_atmo_ref = weakref(atmo_root)
		use_external_rain_rig = true
	else:
		_external_atmo_ref = null
		use_external_rain_rig = false
	_update_rain_particles()


func sync_external_rain_rig() -> void:
	_update_rain_particles()


func trigger_lightning_flash(strength: float = 1.0) -> void:
	_start_lightning_flash(strength, true)


func _start_lightning_flash(strength: float, apply_immediately: bool) -> void:
	if not is_finite(strength):
		return
	var clamped: float = clampf(strength, 0.0, 1.5)
	if clamped <= 0.0:
		return
	# Start smoothly at Peak 1 (age = 0.04) so t=0 -> t=0.02 descends cleanly without a dip.
	_lightning_flash_age = 0.04
	_lightning_flash_strength = clamped
	_lightning_intensity = clampf(clamped, 0.0, 1.5)
	if apply_immediately:
		_apply_environment_atmosphere()
		_apply_directional_light()
	_play_thunder_audio(clamped)


# ==============================================================================
# Internal Preset, Environment, Lighting & Particle Helpers
# ==============================================================================

func _snap_preset_visuals(weather_id: StringName, wetness: float, override_fog_from_wetness: bool) -> void:
	var preset: Dictionary = WEATHER_PRESETS[weather_id] as Dictionary
	var w: float = clampf(wetness, 0.0, 1.0)
	_rain_wetness = w
	_target_rain_wetness = w
	_is_transitioning = false
	_transition_elapsed = 0.0
	_has_explicit_wetness_override = override_fog_from_wetness

	var vol_fog: float = _get_preset_volumetric_fog(weather_id)
	var anal_fog: float = float(preset["anal_fog_laptop"])
	if override_fog_from_wetness:
		var max_vol: float = _get_max_volumetric_fog_for_preset()
		vol_fog = clampf(lerpf(FOG_DENSITY_MIN, max_vol, w), FOG_DENSITY_MIN, max_vol)
		anal_fog = clampf(lerpf(ANALYTICAL_FOG_MIN, ANALYTICAL_FOG_MAX_LAPTOP, w), ANALYTICAL_FOG_MIN, ANALYTICAL_FOG_MAX_LAPTOP)

	_current_fog_density = vol_fog
	_target_fog_density = vol_fog
	_current_analytical_fog_density = anal_fog
	_target_analytical_fog_density = anal_fog
	_current_anisotropy = float(preset["anisotropy"])
	_target_anisotropy = _current_anisotropy
	_current_cloud_coverage = float(preset.get("cloud_coverage", 0.64))
	_target_cloud_coverage = _current_cloud_coverage
	_current_cloud_speed = float(preset.get("cloud_speed", 0.016))
	_target_cloud_speed = _current_cloud_speed

	var rain_r: float = float(preset["rain_ratio"])
	var splash_r: float = float(preset["splash_ratio"])
	if override_fog_from_wetness:
		rain_r = clampf((w - 0.12) / 0.83, 0.0, 1.0) if w > 0.12 else 0.0
		splash_r = clampf((w - 0.35) / 0.60, 0.0, 1.0) if w > 0.35 else 0.0
	_current_rain_ratio = rain_r
	_target_rain_ratio = rain_r
	_current_splash_ratio = splash_r
	_target_splash_ratio = splash_r

	_current_sky_top = preset["sky_top"] as Color
	_target_sky_top = _current_sky_top
	_current_sky_horizon = preset["sky_horizon"] as Color
	_target_sky_horizon = _current_sky_horizon
	_current_ground_horizon = preset["ground_horizon"] as Color
	_target_ground_horizon = _current_ground_horizon
	_current_fog_albedo = preset["fog_albedo"] as Color
	_target_fog_albedo = _current_fog_albedo
	_current_fog_emission = preset["fog_emission"] as Color
	_target_fog_emission = _current_fog_emission
	_current_fog_emission_energy = float(preset["fog_emission_energy"])
	_target_fog_emission_energy = _current_fog_emission_energy
	_current_ambient_color = preset["ambient_color"] as Color
	_target_ambient_color = _current_ambient_color
	_current_ambient_energy = float(preset["ambient_energy"])
	_target_ambient_energy = _current_ambient_energy
	_current_light_color = preset["light_color"] as Color
	_target_light_color = _current_light_color
	_current_light_energy_mul = float(preset["light_energy_mul"])
	_target_light_energy_mul = _current_light_energy_mul


func _begin_transition_to_preset(weather_id: StringName, target_wetness: float) -> void:
	var preset: Dictionary = WEATHER_PRESETS[weather_id] as Dictionary
	_start_rain_wetness = _rain_wetness
	_start_fog_density = _current_fog_density
	_start_analytical_fog_density = _current_analytical_fog_density
	_start_anisotropy = _current_anisotropy
	_start_cloud_coverage = _current_cloud_coverage
	_start_cloud_speed = _current_cloud_speed
	_start_rain_ratio = _current_rain_ratio
	_start_splash_ratio = _current_splash_ratio
	_start_sky_top = _current_sky_top
	_start_sky_horizon = _current_sky_horizon
	_start_ground_horizon = _current_ground_horizon
	_start_fog_albedo = _current_fog_albedo
	_start_fog_emission = _current_fog_emission
	_start_fog_emission_energy = _current_fog_emission_energy
	_start_ambient_color = _current_ambient_color
	_start_ambient_energy = _current_ambient_energy
	_start_light_color = _current_light_color
	_start_light_energy_mul = _current_light_energy_mul

	_target_rain_wetness = clampf(target_wetness, 0.0, 1.0)
	_target_fog_density = _get_preset_volumetric_fog(weather_id)
	_target_analytical_fog_density = clampf(
		float(preset["anal_fog_laptop"]),
		ANALYTICAL_FOG_MIN,
		ANALYTICAL_FOG_MAX_LAPTOP
	)
	_target_anisotropy = float(preset["anisotropy"])
	_target_cloud_coverage = float(preset.get("cloud_coverage", 0.64))
	_target_cloud_speed = float(preset.get("cloud_speed", 0.016))
	_target_rain_ratio = float(preset["rain_ratio"])
	_target_splash_ratio = float(preset["splash_ratio"])
	_target_sky_top = preset["sky_top"] as Color
	_target_sky_horizon = preset["sky_horizon"] as Color
	_target_ground_horizon = preset["ground_horizon"] as Color
	_target_fog_albedo = preset["fog_albedo"] as Color
	_target_fog_emission = preset["fog_emission"] as Color
	_target_fog_emission_energy = float(preset["fog_emission_energy"])
	_target_ambient_color = preset["ambient_color"] as Color
	_target_ambient_energy = float(preset["ambient_energy"])
	_target_light_color = preset["light_color"] as Color
	_target_light_energy_mul = float(preset["light_energy_mul"])

	_transition_elapsed = 0.0
	var dur: float = transition_duration_sec if is_finite(transition_duration_sec) else DEFAULT_TRANSITION_DURATION_SEC
	_transition_total = maxf(0.05, dur)
	_is_transitioning = true
	_has_explicit_wetness_override = false


func _get_max_volumetric_fog_for_preset() -> float:
	if _active_preset == SchemasScript.PRESET_HIGH:
		return FOG_DENSITY_MAX_HIGH
	return FOG_DENSITY_MAX_ULTRA


func _get_preset_volumetric_fog(weather_id: StringName) -> float:
	var preset: Dictionary = WEATHER_PRESETS[weather_id] as Dictionary
	var raw: float = float(preset["vol_fog_high"]) if _active_preset == SchemasScript.PRESET_HIGH else float(preset["vol_fog_ultra"])
	return clampf(raw, FOG_DENSITY_MIN, _get_max_volumetric_fog_for_preset())


func _get_rain_particle_preset_scale() -> float:
	if _active_preset == SchemasScript.PRESET_LAPTOP:
		return 0.40
	if _active_preset == SchemasScript.PRESET_HIGH:
		return 0.70
	return 1.0


func _push_rain_wetness_shader_global(force: bool) -> void:
	var clamped: float = clampf(_rain_wetness, 0.0, 1.0)
	if not force and absf(clamped - _last_pushed_rain_wetness) <= 0.0001:
		return
	_last_pushed_rain_wetness = clamped
	if ProjectSettings.has_setting("shader_globals/" + GLOBAL_RAIN_WETNESS_NAME):
		RenderingServer.global_shader_parameter_set(GLOBAL_RAIN_WETNESS_PARAM, clamped)


func _emit_weather_state_changed(reported_wetness: float = -1.0) -> void:
	if _is_emitting_weather_signal:
		return
	var emit_wet: float = clampf(reported_wetness, 0.0, 1.0) if (is_finite(reported_wetness) and reported_wetness >= 0.0) else clampf(_rain_wetness, 0.0, 1.0)
	_is_emitting_weather_signal = true
	var gs: Node = _get_autoload(&"GameState")
	if gs != null and gs.has_method(&"set_weather"):
		gs.call(&"set_weather", current_weather, emit_wet)
	else:
		var eb: Node = _get_autoload(&"EventBus")
		if eb != null and eb.has_signal(&"weather_state_changed"):
			eb.emit_signal(&"weather_state_changed", current_weather, emit_wet)
	_is_emitting_weather_signal = false


func _apply_environment_atmosphere() -> void:
	var env: Environment = _resolve_environment()
	if env == null:
		return

	var daylight: float = _compute_daylight_factor(_time_of_day_hours)
	_push_building_night_factor(1.0 - clampf(daylight, 0.0, 1.0))
	_update_night_only_lights(1.0 - clampf(daylight, 0.0, 1.0))
	var dusk_warmth: float = _compute_dusk_factor(_time_of_day_hours)
	var flash: float = clampf(_lightning_intensity, 0.0, 1.5)
	var heat_blend: float = clampf(_heat_tint_blend, 0.0, 0.55)

	# NEVER mutate GraphicsPresetManager-owned toggles (volumetric_fog_enabled, fog_enabled,
	# sdfgi_enabled, ssr_enabled, ssao_enabled, ssil_enabled, tonemap_mode, glow_enabled).
	var max_vol: float = _get_max_volumetric_fog_for_preset()
	var clamped_vol_fog: float = clampf(_current_fog_density, FOG_DENSITY_MIN, max_vol)
	var clamped_anal_fog: float = clampf(_current_analytical_fog_density, ANALYTICAL_FOG_MIN, ANALYTICAL_FOG_MAX_LAPTOP)

	var fog_albedo: Color = _current_fog_albedo.lerp(Color(0.76, 0.82, 0.90, 1.0), daylight * 0.40)
	fog_albedo = fog_albedo.lerp(_heat_tint_color, heat_blend * 0.35)
	var fog_emission: Color = _current_fog_emission.lerp(_heat_tint_color, heat_blend * 0.72)
	if flash > 0.001:
		fog_emission = fog_emission.lerp(Color(0.68, 0.80, 1.0, 1.0), minf(1.0, flash * 0.65))

	if env.volumetric_fog_enabled:
		env.volumetric_fog_density = clamped_vol_fog
		env.volumetric_fog_anisotropy = clampf(_current_anisotropy, 0.50, 0.78)
		env.volumetric_fog_albedo = fog_albedo
		env.volumetric_fog_emission = fog_emission
		env.volumetric_fog_emission_energy = maxf(0.0, _current_fog_emission_energy + flash * 0.35 + heat_blend * 0.08)

	# Always maintain analytical fog values for LAPTOP preset and fallback readers.
	env.fog_density = clamped_anal_fog
	var anal_fog_col := Color(fog_albedo.r * 0.48, fog_albedo.g * 0.50, fog_albedo.b * 0.56, 1.0)
	env.fog_light_color = anal_fog_col.lerp(fog_emission, clampf(0.08 + heat_blend * 0.40 + flash * 0.45, 0.0, 0.70))
	env.fog_light_energy = maxf(0.0, 0.88 + daylight * 0.30 + flash * 0.55)

	# Modulate ambient light gently while preserving luminous blue-hour shadow fill.
	var amb_col: Color = _current_ambient_color.lerp(Color(0.46, 0.52, 0.62, 1.0), daylight * 0.38)
	amb_col = amb_col.lerp(_heat_tint_color, heat_blend * 0.25)
	if flash > 0.001:
		amb_col = amb_col.lerp(Color(0.75, 0.85, 1.0, 1.0), minf(1.0, flash * 0.50))
	env.ambient_light_color = amb_col
	var deep: float = _compute_night_depth(_time_of_day_hours)
	env.ambient_light_energy = maxf(0.0, _current_ambient_energy * lerpf(1.0, NIGHT_DEEP_AMBIENT_MUL, deep) + daylight * 0.25 + flash * 0.45)

	# Modulate ProceduralSkyMaterial or storm_sky.gdshader ShaderMaterial only when values
	# actually differ (> 0.0005) so idle frames never trigger unnecessary cubemap churn.
	if env.sky != null and env.sky.sky_material is ProceduralSkyMaterial:
		var sky_mat: ProceduralSkyMaterial = env.sky.sky_material as ProceduralSkyMaterial
		var top_col: Color = _current_sky_top.lerp(Color(0.18, 0.30, 0.52, 1.0), daylight * 0.55)
		var hor_col: Color = _current_sky_horizon.lerp(Color(0.44, 0.52, 0.64, 1.0), daylight * 0.45)
		hor_col = hor_col.lerp(Color(0.46, 0.28, 0.18, 1.0), dusk_warmth * 0.32)
		hor_col = hor_col.lerp(_heat_tint_color, heat_blend * 0.60)
		var gnd_col: Color = _current_ground_horizon.lerp(_heat_tint_color * 0.55, heat_blend * 0.35)
		if flash > 0.001:
			var flash_col := Color(0.62, 0.76, 1.0, 1.0)
			top_col = top_col.lerp(flash_col, minf(1.0, flash * 0.38))
			hor_col = hor_col.lerp(flash_col, minf(1.0, flash * 0.55))
		var new_sky_energy: float = maxf(0.2, 1.05 * lerpf(1.0, NIGHT_DEEP_SKY_MUL, deep) + daylight * 0.35 + flash * 0.65)
		if _colors_differ(sky_mat.sky_top_color, top_col, 0.0005):
			sky_mat.sky_top_color = top_col
		if _colors_differ(sky_mat.sky_horizon_color, hor_col, 0.0005):
			sky_mat.sky_horizon_color = hor_col
		if _colors_differ(sky_mat.ground_horizon_color, gnd_col, 0.0005):
			sky_mat.ground_horizon_color = gnd_col
		if absf(sky_mat.sky_energy_multiplier - new_sky_energy) > 0.0005:
			sky_mat.sky_energy_multiplier = new_sky_energy
	elif env.sky != null and env.sky.sky_material is ShaderMaterial:
		var sky_smat: ShaderMaterial = env.sky.sky_material as ShaderMaterial
		if sky_smat.shader != null and sky_smat.shader.resource_path.ends_with("storm_sky.gdshader"):
			var preset_cov_scale: float = 1.0
			var base_sky_energy: float = 1.05
			if _active_preset == SchemasScript.PRESET_HIGH:
				preset_cov_scale = 0.72 / 0.78
				base_sky_energy = 1.02
			elif _active_preset == SchemasScript.PRESET_LAPTOP:
				preset_cov_scale = 0.64 / 0.78
				base_sky_energy = 0.98
			var target_flash: float = clampf(flash * 1.25, 0.0, 2.0)
			var target_heat: float = clampf(heat_blend / 0.45, 0.0, 1.0)
			var target_cov: float = clampf(_current_cloud_coverage * preset_cov_scale, 0.0, 1.0)
			var target_speed: float = clampf(_current_cloud_speed, 0.0, 0.2)
			var target_energy: float = clampf(base_sky_energy * lerpf(1.0, NIGHT_DEEP_SKY_MUL, deep) + daylight * 0.35 + flash * 0.40, 0.1, 3.0)
			_set_sky_shader_float_if_changed(sky_smat, &"lightning_flash", target_flash)
			_set_sky_shader_float_if_changed(sky_smat, &"heat_crimson_tint", target_heat)
			_set_sky_shader_float_if_changed(sky_smat, &"cloud_coverage", target_cov)
			_set_sky_shader_float_if_changed(sky_smat, &"cloud_speed", target_speed)
			_set_sky_shader_float_if_changed(sky_smat, &"sky_energy", target_energy)
			# no stars in daylight: 0 when daylight > 0.1, full by deep dusk
			_set_sky_shader_float_if_changed(sky_smat, &"star_visibility", 1.0 - smoothstep(0.015, 0.1, daylight))

	# Sync distant 360-deg aerial-perspective skyline material (when present) to blue-hour palette
	var skyline_mat: ShaderMaterial = _get_skyline_aerial_material()
	if skyline_mat != null:
		var sky_flash: float = clampf(flash * 1.25, 0.0, 2.0)
		var sky_heat: float = clampf(heat_blend / 0.45, 0.0, 1.0)
		_set_sky_shader_color_if_changed(skyline_mat, &"base_silhouette_color", Color(0.085, 0.108, 0.148, 1.0))
		_set_sky_shader_color_if_changed(skyline_mat, &"rim_moon_color", Color(0.21, 0.26, 0.35, 1.0))
		_set_sky_shader_color_if_changed(skyline_mat, &"haze_slate_color", Color(0.22, 0.27, 0.36, 1.0))
		_set_sky_shader_color_if_changed(skyline_mat, &"urban_glow_color", Color(0.38, 0.28, 0.20, 1.0))
		_set_sky_shader_float_if_changed(skyline_mat, &"lightning_flash", sky_flash)
		_set_sky_shader_float_if_changed(skyline_mat, &"heat_crimson_tint", sky_heat)


func _get_skyline_aerial_material() -> ShaderMaterial:
	if _campus_layout_has_skyline_getter == 0:
		return null
	if _campus_layout_script == null:
		if not ResourceLoader.exists(_CAMPUS_LAYOUT_SCRIPT_PATH):
			_campus_layout_has_skyline_getter = 0
			return null
		_campus_layout_script = ResourceLoader.load(_CAMPUS_LAYOUT_SCRIPT_PATH) as Script
		if _campus_layout_script == null:
			_campus_layout_has_skyline_getter = 0
			return null
	if _campus_layout_has_skyline_getter < 0:
		_campus_layout_has_skyline_getter = 0
		for method_info: Dictionary in _campus_layout_script.get_script_method_list():
			if str(method_info.get("name", "")) == "get_skyline_aerial_material":
				_campus_layout_has_skyline_getter = 1
				break
	if _campus_layout_has_skyline_getter != 1:
		return null
	var mat_var: Variant = _campus_layout_script.call(&"get_skyline_aerial_material")
	return mat_var as ShaderMaterial if mat_var is ShaderMaterial else null


func _set_sky_shader_float_if_changed(
	smat: ShaderMaterial,
	param: StringName,
	val: float,
	eps: float = 0.0005
) -> void:
	var cur: Variant = smat.get_shader_parameter(param)
	if cur == null or not (cur is float or cur is int) or absf(float(cur) - val) > eps:
		smat.set_shader_parameter(param, val)


func _set_sky_shader_color_if_changed(
	smat: ShaderMaterial,
	param: StringName,
	val: Color,
	eps: float = 0.0005
) -> void:
	var cur: Variant = smat.get_shader_parameter(param)
	if not (cur is Color) or _colors_differ(cur as Color, val, eps):
		smat.set_shader_parameter(param, val)


func _apply_directional_light() -> void:
	var light: DirectionalLight3D = _get_bound_directional_light()
	if light == null:
		return

	# Deterministic, singularity-free celestial arc across [0.0, 24.0).
	var hours: float = _normalize_hours(_time_of_day_hours)
	var day_phase: float = ((hours - 6.0) / 12.0) * PI
	var sun_sin: float = sin(day_phase)
	var is_day: bool = hours >= 6.0 and hours < 18.0

	var pitch_deg: float = -30.2
	var yaw_deg: float = -50.6
	var base_energy: float = 0.90
	var celestial_color: Color = _current_light_color

	if is_day:
		var elev: float = clampf(sun_sin, 0.0, 1.0)
		pitch_deg = -lerpf(14.0, 68.0, elev)
		yaw_deg = lerpf(-110.0, 110.0, (hours - 6.0) / 12.0)
		base_energy = lerpf(0.55, 1.45, elev) * _current_light_energy_mul
		celestial_color = Color(1.0, 0.86, 0.72, 1.0).lerp(_current_light_color, 0.35)
	else:
		# Soft overcast blue-hour twilight raking arc (~-30.2 deg pitch, -50.6 deg yaw at 19.75h)
		# sculpting brick relief, limestone flutes, and faces aligned with storm_sky moon_dir.
		var night_h: float = hours - 18.0 if hours >= 18.0 else hours + 6.0
		var night_t: float = clampf(night_h / 12.0, 0.0, 1.0)
		var moon_arc: float = sin(night_t * PI)
		pitch_deg = -lerpf(24.0, 38.0, moon_arc)
		yaw_deg = lerpf(-64.0, 28.0, night_t)
		base_energy = lerpf(0.84, 0.98, moon_arc) * _current_light_energy_mul
		base_energy *= lerpf(1.0, NIGHT_DEEP_MOON_MUL, _compute_night_depth(hours))
		celestial_color = _current_light_color

	var flash: float = clampf(_lightning_intensity, 0.0, 1.5)
	if flash > 0.001:
		celestial_color = celestial_color.lerp(Color(0.84, 0.92, 1.0, 1.0), minf(1.0, flash * 0.75))

	var final_energy: float = maxf(0.0, base_energy + flash * 1.85)
	if not is_finite(pitch_deg) or not is_finite(yaw_deg):
		pitch_deg = -34.0
		yaw_deg = -38.0
	if not is_finite(final_energy):
		final_energy = 0.75

	var new_rot := Vector3(pitch_deg, yaw_deg, 0.0)
	if new_rot.distance_to(light.rotation_degrees) > 0.05:
		light.rotation_degrees = new_rot
	if _colors_differ(light.light_color, celestial_color, 0.0005):
		light.light_color = celestial_color
	if absf(light.light_energy - final_energy) > 0.0005:
		light.light_energy = final_energy

	if not is_day:
		var env: Environment = _resolve_environment()
		if env != null and env.sky != null and env.sky.sky_material is ShaderMaterial:
			var sky_smat: ShaderMaterial = env.sky.sky_material as ShaderMaterial
			if sky_smat.shader != null and sky_smat.shader.resource_path.ends_with("storm_sky.gdshader"):
				var light_basis: Basis = light.global_basis if light.is_inside_tree() else light.basis
				var m_dir: Vector3 = light_basis.z.normalized()
				if m_dir.is_finite() and m_dir.y > 0.05:
					var cur_m_var: Variant = sky_smat.get_shader_parameter(&"moon_dir")
					if not (cur_m_var is Vector3) or (cur_m_var as Vector3).distance_to(m_dir) > 0.002:
						sky_smat.set_shader_parameter(&"moon_dir", m_dir)


const _BUILDING_MATERIALS_PATH := "res://materials/BuildingMaterials.gd"
var _building_materials_script: Script = null
var _building_materials_ok: int = -1  # -1 unknown, 0 unavailable, 1 ready
var _last_building_night: float = -1.0


## Feeds the building window/facade night factor (BuildingMaterials.set_night_factor); cached, skips unchanged.
func _push_building_night_factor(f: float) -> void:
	if _building_materials_ok == 0 or absf(f - _last_building_night) < 0.001:
		return
	if _building_materials_ok < 0:
		_building_materials_ok = 0
		if ResourceLoader.exists(_BUILDING_MATERIALS_PATH):
			_building_materials_script = load(_BUILDING_MATERIALS_PATH) as Script
			if _building_materials_script != null and _building_materials_script.has_method(&"set_night_factor"):
				_building_materials_ok = 1
		if _building_materials_ok == 0:
			return
	_last_building_night = f
	_building_materials_script.call(&"set_night_factor", f)


# Night-only fill lights (warm city horizon rims). Hidden by day so they cost nothing (no light-cull / volumetric
# work) and faded in with the night factor. NOT the bound MoonLight: that is also the in-game SUN by day.
const _NIGHT_ONLY_LIGHT_NAMES: Array[String] = ["CityHorizonRim", "CityWarmHorizonRim"]
const _NIGHT_LIGHT_ON_FROM: float = 0.05
const _NIGHT_LIGHT_FULL_AT: float = 0.25
var _night_lights: Array = []  # [WeakRef, base_energy]
var _night_lights_scanned: bool = false
var _last_night_light_f: float = -1.0


func _update_night_only_lights(f: float) -> void:
	if absf(f - _last_night_light_f) < 0.002:
		return
	if not _night_lights_scanned:
		var anchor: DirectionalLight3D = _get_bound_directional_light()
		if anchor == null or anchor.get_parent() == null:
			return
		_night_lights_scanned = true
		for nm: String in _NIGHT_ONLY_LIGHT_NAMES:
			var l: Light3D = anchor.get_parent().find_child(nm, true, false) as Light3D
			if l != null and l != anchor:
				_night_lights.append([weakref(l), l.light_energy])
	_last_night_light_f = f
	var w: float = smoothstep(_NIGHT_LIGHT_ON_FROM, _NIGHT_LIGHT_FULL_AT, f)
	for e: Array in _night_lights:
		var l: Light3D = (e[0] as WeakRef).get_ref() as Light3D
		if l == null or not is_instance_valid(l):
			continue
		var on: bool = w > 0.0
		if l.visible != on:
			l.visible = on
		if on:
			var en: float = float(e[1]) * w
			if absf(l.light_energy - en) > 0.0005:
				l.light_energy = en


## 0 through blue hour (until 20:00 / after 06:00), ramps to 1 by 21:30 and back from 04:30: deep night reads as
## night (dimmer moon, sky and fill) while staying readable.
func _compute_night_depth(hours: float) -> float:
	var h: float = _normalize_hours(hours)
	if h >= 20.0:
		return smoothstep(20.0, 21.5, h)
	if h < 6.0:
		return 1.0 - smoothstep(4.5, 6.0, h)
	return 0.0


func _compute_daylight_factor(hours: float) -> float:
	var h: float = _normalize_hours(hours)
	if h >= 7.0 and h <= 17.0:
		return 1.0
	if h > 5.0 and h < 7.0:
		return (h - 5.0) * 0.5
	if h > 17.0 and h < 19.5:
		return clampf(1.0 - (h - 17.0) / 2.5, 0.0, 1.0)
	return 0.0


func _compute_dusk_factor(hours: float) -> float:
	var h: float = _normalize_hours(hours)
	var dist_dusk: float = absf(h - 18.5)
	var dist_dawn: float = absf(h - 6.0)
	var nearest: float = minf(dist_dusk, dist_dawn)
	return clampf(1.0 - nearest / 2.2, 0.0, 1.0)


func _step_lightning(dt: float) -> bool:
	var changed: bool = false
	if _lightning_flash_age >= 0.0:
		_lightning_flash_age += dt
		var age: float = _lightning_flash_age
		var env_val: float = 0.0
		if age < 0.04:
			env_val = age / 0.04
		elif age < 0.11:
			env_val = lerpf(1.0, 0.18, (age - 0.04) / 0.07)
		elif age < 0.15:
			env_val = lerpf(0.18, 0.92, (age - 0.11) / 0.04)
		elif age < 0.36:
			env_val = lerpf(0.92, 0.0, (age - 0.15) / 0.21)
		else:
			_lightning_flash_age = -1.0
			env_val = 0.0
		var next_intensity: float = clampf(env_val * _lightning_flash_strength, 0.0, 1.5)
		if absf(next_intensity - _lightning_intensity) > 0.0005:
			_lightning_intensity = next_intensity
			changed = true
		elif _lightning_flash_age < 0.0 and _lightning_intensity > 0.0:
			_lightning_intensity = 0.0
			changed = true
	else:
		var preset: Dictionary = WEATHER_PRESETS[current_weather] as Dictionary
		var l_min: float = float(preset["lightning_min"])
		var l_max: float = float(preset["lightning_max"])
		if l_min > 0.0 and l_max >= l_min:
			_lightning_cooldown -= dt
			if _lightning_cooldown <= 0.0:
				var str_val: float = float(preset["lightning_strength"])
				_start_lightning_flash(str_val * _rng.randf_range(0.75, 1.15), false)
				_schedule_next_lightning(current_weather)
				changed = true
	return changed


func _schedule_next_lightning(weather_id: StringName) -> void:
	var preset: Dictionary = WEATHER_PRESETS[weather_id] as Dictionary
	var l_min: float = float(preset["lightning_min"])
	var l_max: float = float(preset["lightning_max"])
	if l_min > 0.0 and l_max >= l_min:
		_lightning_cooldown = _rng.randf_range(l_min, l_max)
	else:
		_lightning_cooldown = 9999.0


func _play_thunder_audio(strength: float) -> void:
	if not enable_thunder_audio:
		return
	if _is_headless_dummy():
		return
	if AudioServer.get_driver_name() == "Dummy":
		return
	# Thunder goes straight to AudioDirector (no legacy AudioSynthesizer forward; no sfx_thunder id exists yet).
	var ad: Node = _get_autoload(&"AudioDirector")
	if ad != null and ad.has_method(&"play_sfx"):
		ad.call(&"play_sfx", &"sfx_pete_stomp", null, {"volume_db": clampf(-16.0 + strength * 4.0, -20.0, -8.0), "pitch": 0.42})


func _build_rain_particle_rigs() -> void:
	if _rain_streaks == null or not is_instance_valid(_rain_streaks):
		var streaks := GPUParticles3D.new()
		streaks.name = "RainStreaksParticles"
		streaks.amount = RAIN_STREAK_MAX_PARTICLES
		streaks.lifetime = 0.85
		streaks.preprocess = 0.25
		streaks.fixed_fps = 30
		streaks.local_coords = false
		streaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		streaks.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		streaks.visibility_aabb = AABB(Vector3(-36.0, -24.0, -36.0), Vector3(72.0, 48.0, 72.0))

		var streak_proc := ParticleProcessMaterial.new()
		streak_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		streak_proc.emission_box_extents = Vector3(28.0, 2.0, 28.0)
		streak_proc.direction = Vector3(0.12, -1.0, 0.06)
		streak_proc.spread = 4.0
		streak_proc.initial_velocity_min = 20.0
		streak_proc.initial_velocity_max = 28.0
		streak_proc.gravity = Vector3(0.0, -9.8, 0.0)
		streak_proc.color = Color(0.62, 0.74, 0.92, 0.24)
		streaks.process_material = streak_proc

		var streak_quad := QuadMesh.new()
		streak_quad.size = Vector2(0.022, 0.85)
		var streak_mat := StandardMaterial3D.new()
		streak_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		streak_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		streak_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		streak_mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		streak_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		streak_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		streak_mat.albedo_color = Color(0.62, 0.74, 0.92, 0.24)
		streak_quad.material = streak_mat
		streaks.draw_pass_1 = streak_quad

		add_child(streaks)
		_rain_streaks = streaks

	if _rain_splashes == null or not is_instance_valid(_rain_splashes):
		var splashes := GPUParticles3D.new()
		splashes.name = "RainSplashParticles"
		splashes.amount = RAIN_SPLASH_MAX_PARTICLES
		splashes.lifetime = 0.35
		splashes.fixed_fps = 30
		splashes.local_coords = false
		splashes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		splashes.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		splashes.visibility_aabb = AABB(Vector3(-28.0, -4.0, -28.0), Vector3(56.0, 8.0, 56.0))

		var splash_proc := ParticleProcessMaterial.new()
		splash_proc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		splash_proc.emission_box_extents = Vector3(22.0, 0.15, 22.0)
		splash_proc.direction = Vector3(0.0, 1.0, 0.0)
		splash_proc.spread = 35.0
		splash_proc.initial_velocity_min = 0.4
		splash_proc.initial_velocity_max = 1.4
		splash_proc.gravity = Vector3(0.0, -4.5, 0.0)
		splash_proc.color = Color(0.66, 0.78, 0.94, 0.18)
		splashes.process_material = splash_proc

		var splash_quad := QuadMesh.new()
		splash_quad.size = Vector2(0.22, 0.14)
		var splash_mat := StandardMaterial3D.new()
		splash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		splash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		splash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		splash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		splash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		splash_mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		splash_mat.albedo_color = Color(0.66, 0.78, 0.94, 0.18)
		splash_quad.material = splash_mat
		splashes.draw_pass_1 = splash_quad

		add_child(splashes)
		_rain_splashes = splashes


func _update_rain_particles() -> void:
	var anchor: Vector3 = _resolve_rain_anchor_position()
	_rain_suppressed_underground = anchor.y < STEAM_TUNNEL_RAIN_SUPPRESS_Y
	var preset_scale: float = _get_rain_particle_preset_scale()

	var streak_ratio: float = clampf(_current_rain_ratio * preset_scale, 0.0, 1.0)
	var splash_ratio: float = clampf(_current_splash_ratio * preset_scale, 0.0, 1.0)
	if _rain_wetness <= 0.35:
		splash_ratio = 0.0

	var allow_streaks: bool = (not _rain_suppressed_underground) and streak_ratio > 0.02
	var allow_splashes: bool = (not _rain_suppressed_underground) and splash_ratio > 0.02
	_is_raining = allow_streaks
	_effective_rain_count = int(round(float(RAIN_STREAK_MAX_PARTICLES) * streak_ratio)) if allow_streaks else 0

	var ext_root: Node3D = _get_external_atmo_root() if use_external_rain_rig else null
	var ext_rain_rig: Node3D = ext_root.get_node_or_null("RainRig") as Node3D if ext_root != null else null
	if ext_rain_rig != null and is_instance_valid(ext_rain_rig):
		if _rain_streaks != null and is_instance_valid(_rain_streaks):
			_rain_streaks.emitting = false
			_rain_streaks.visible = false
		if _rain_splashes != null and is_instance_valid(_rain_splashes):
			_rain_splashes.emitting = false
			_rain_splashes.visible = false

		var base_s: float = 1.0
		var base_sp: float = 1.0
		if _active_preset == SchemasScript.PRESET_HIGH:
			base_s = 560.0 / _EXTERNAL_RAIN_STREAK_BASE_AMOUNT
			base_sp = 140.0 / _EXTERNAL_RAIN_SPLASH_BASE_AMOUNT
		elif _active_preset == SchemasScript.PRESET_LAPTOP:
			base_s = 260.0 / _EXTERNAL_RAIN_STREAK_BASE_AMOUNT
			base_sp = 72.0 / _EXTERNAL_RAIN_SPLASH_BASE_AMOUNT

		var ext_s: float = clampf(base_s * _current_rain_ratio, 0.0, 1.0)
		var ext_sp: float = clampf(base_sp * (_current_splash_ratio if _rain_wetness > 0.35 else 0.0), 0.0, 1.0)
		var ext_allow_s: bool = (not _rain_suppressed_underground) and ext_s > 0.01
		var ext_allow_sp: bool = (not _rain_suppressed_underground) and ext_sp > 0.01

		var ext_streaks: GPUParticles3D = ext_rain_rig.get_node_or_null("SlantingRainStreaks") as GPUParticles3D
		if ext_streaks != null and is_instance_valid(ext_streaks):
			ext_streaks.amount_ratio = ext_s
			ext_streaks.emitting = ext_allow_s

		var ext_splashes: GPUParticles3D = ext_rain_rig.get_node_or_null("PuddleSplashRipples") as GPUParticles3D
		if ext_splashes != null and is_instance_valid(ext_splashes):
			ext_splashes.amount_ratio = ext_sp
			ext_splashes.emitting = ext_allow_sp
		return

	if _rain_streaks != null and is_instance_valid(_rain_streaks):
		_rain_streaks.visible = true
		_rain_streaks.amount_ratio = streak_ratio
		_rain_streaks.emitting = allow_streaks
		if is_inside_tree():
			_rain_streaks.global_position = Vector3(anchor.x, maxf(anchor.y, 0.0) + 16.0, anchor.z)

	if _rain_splashes != null and is_instance_valid(_rain_splashes):
		_rain_splashes.visible = true
		_rain_splashes.amount_ratio = splash_ratio
		_rain_splashes.emitting = allow_splashes
		if is_inside_tree():
			_rain_splashes.global_position = Vector3(anchor.x, 0.10, anchor.z)


func _get_external_atmo_root() -> Node3D:
	if _external_atmo_ref == null:
		return null
	var obj: Variant = _external_atmo_ref.get_ref()
	if obj == null or not is_instance_valid(obj) or not (obj is Node3D):
		_external_atmo_ref = null
		return null
	return obj as Node3D


func _resolve_rain_anchor_position() -> Vector3:
	if _follow_target_ref != null:
		var target_var: Variant = _follow_target_ref.get_ref()
		if target_var != null and is_instance_valid(target_var) and target_var is Node3D:
			var t_node: Node3D = target_var as Node3D
			var t_pos: Vector3 = t_node.global_position if t_node.is_inside_tree() else t_node.position
			if t_pos.is_finite():
				return t_pos
		else:
			_follow_target_ref = null

	if is_inside_tree():
		var vp: Viewport = get_viewport()
		if vp != null:
			var cam: Camera3D = vp.get_camera_3d()
			if cam != null and is_instance_valid(cam):
				var c_pos: Vector3 = cam.global_position if cam.is_inside_tree() else cam.position
				if c_pos.is_finite():
					return c_pos
		var players: Array[Node] = get_tree().get_nodes_in_group(&"player")
		for p: Node in players:
			if is_instance_valid(p) and p is Node3D:
				var p_node: Node3D = p as Node3D
				var p_pos: Vector3 = p_node.global_position if p_node.is_inside_tree() else p_node.position
				if p_pos.is_finite():
					return p_pos

	return global_position if (is_inside_tree() and global_position.is_finite()) else Vector3.ZERO


func _get_bound_world_environment() -> WorldEnvironment:
	if _world_env_ref == null:
		return null
	var obj: Variant = _world_env_ref.get_ref()
	if obj == null or not is_instance_valid(obj):
		_world_env_ref = null
		return null
	return obj as WorldEnvironment


func _resolve_environment() -> Environment:
	var we: WorldEnvironment = _get_bound_world_environment()
	if we != null and we.environment != null:
		return we.environment
	return _direct_env


func _get_bound_directional_light() -> DirectionalLight3D:
	if _dir_light_ref == null:
		return null
	var obj: Variant = _dir_light_ref.get_ref()
	if obj == null or not is_instance_valid(obj):
		_dir_light_ref = null
		return null
	return obj as DirectionalLight3D


func _auto_discover_scene_bindings() -> void:
	var gpm: Node = _get_autoload(&"GraphicsPresetManager")
	if _world_env_ref == null and _direct_env == null and gpm != null:
		var we_var: Variant = gpm.get(&"world_environment")
		if is_instance_valid(we_var) and we_var is WorldEnvironment:
			_world_env_ref = weakref(we_var as WorldEnvironment)
	if _dir_light_ref == null and gpm != null:
		var dl_var: Variant = gpm.get(&"directional_light")
		if is_instance_valid(dl_var) and dl_var is DirectionalLight3D:
			_dir_light_ref = weakref(dl_var as DirectionalLight3D)

	var p: Node = get_parent()
	if p != null:
		for sibling: Node in p.get_children():
			if _world_env_ref == null and _direct_env == null and sibling is WorldEnvironment:
				_world_env_ref = weakref(sibling)
			if _dir_light_ref == null and sibling is DirectionalLight3D:
				_dir_light_ref = weakref(sibling)


func _sync_active_preset_from_manager() -> void:
	var gpm: Node = _get_autoload(&"GraphicsPresetManager")
	if gpm != null:
		var p_var: Variant = gpm.get(&"current_preset_name")
		if p_var is StringName and (p_var as StringName) != &"":
			_active_preset = p_var as StringName
			return
	var gs: Node = _get_autoload(&"GameState")
	if gs != null:
		var gp_var: Variant = gs.get(&"graphics_preset")
		if gp_var is StringName and (gp_var as StringName) != &"":
			_active_preset = gp_var as StringName


func _sync_initial_heat_state() -> void:
	var gs: Node = _get_autoload(&"GameState")
	if gs != null:
		var s_var: Variant = gs.get(&"heat_stars")
		if s_var is int:
			_apply_heat_stars_target(int(s_var))
			_heat_tint_blend = _target_heat_tint_blend


func _apply_heat_stars_target(stars: int) -> void:
	_heat_stars = clampi(stars, 0, 5)
	if _heat_stars >= 5:
		_target_heat_tint_blend = 0.37
		_heat_tint_color = Color(0.78, 0.12, 0.11, 1.0)
	elif _heat_stars >= 4:
		_target_heat_tint_blend = 0.28
		_heat_tint_color = Color(0.95, 0.44, 0.14, 1.0)
	else:
		_target_heat_tint_blend = 0.0


func _connect_event_bus_signals() -> void:
	if _signals_connected:
		return
	var eb: Node = _get_autoload(&"EventBus")
	if eb == null:
		return
	if eb.has_signal(&"graphics_preset_changed") and not eb.is_connected(&"graphics_preset_changed", _on_graphics_preset_changed):
		eb.connect(&"graphics_preset_changed", _on_graphics_preset_changed)
	if eb.has_signal(&"heat_level_changed") and not eb.is_connected(&"heat_level_changed", _on_heat_level_changed):
		eb.connect(&"heat_level_changed", _on_heat_level_changed)
	if eb.has_signal(&"weather_state_changed") and not eb.is_connected(&"weather_state_changed", _on_external_weather_state_changed):
		eb.connect(&"weather_state_changed", _on_external_weather_state_changed)
	_signals_connected = true


func _disconnect_event_bus_signals() -> void:
	if not _signals_connected:
		return
	var eb: Node = _get_autoload(&"EventBus")
	if eb != null:
		if eb.is_connected(&"graphics_preset_changed", _on_graphics_preset_changed):
			eb.disconnect(&"graphics_preset_changed", _on_graphics_preset_changed)
		if eb.is_connected(&"heat_level_changed", _on_heat_level_changed):
			eb.disconnect(&"heat_level_changed", _on_heat_level_changed)
		if eb.is_connected(&"weather_state_changed", _on_external_weather_state_changed):
			eb.disconnect(&"weather_state_changed", _on_external_weather_state_changed)
	_signals_connected = false


func _on_graphics_preset_changed(preset_name: StringName) -> void:
	if preset_name != &"":
		_active_preset = preset_name
	var max_vol: float = _get_max_volumetric_fog_for_preset()
	if _has_explicit_wetness_override:
		var recomputed_vol: float = clampf(
			lerpf(FOG_DENSITY_MIN, max_vol, clampf(_target_rain_wetness, 0.0, 1.0)),
			FOG_DENSITY_MIN,
			max_vol
		)
		_target_fog_density = recomputed_vol
		if not _is_transitioning:
			_current_fog_density = recomputed_vol
		else:
			_current_fog_density = clampf(_current_fog_density, FOG_DENSITY_MIN, max_vol)
	else:
		_target_fog_density = _get_preset_volumetric_fog(current_weather)
		if not _is_transitioning:
			_current_fog_density = _target_fog_density
		else:
			_current_fog_density = clampf(_current_fog_density, FOG_DENSITY_MIN, max_vol)
	_apply_environment_atmosphere()
	_update_rain_particles()


func _on_heat_level_changed(stars: int, _heat_score: float) -> void:
	_apply_heat_stars_target(stars)


func _on_external_weather_state_changed(weather_id: StringName, wetness: float) -> void:
	if _is_emitting_weather_signal:
		return
	var canonical: StringName = normalize_weather_id(weather_id)
	if canonical == &"":
		canonical = current_weather
	var safe_wet: float = clampf(wetness, 0.0, 1.0) if is_finite(wetness) else _rain_wetness
	current_weather = canonical
	_snap_preset_visuals(canonical, safe_wet, false)
	_push_rain_wetness_shader_global(false)
	_apply_environment_atmosphere()
	_apply_directional_light()
	_update_rain_particles()


func _get_autoload(autoload_name: StringName) -> Node:
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/" + String(autoload_name))


func _is_headless_dummy() -> bool:
	if DisplayServer.get_name().to_lower() == "headless":
		return true
	if RenderingServer.get_rendering_device() == null:
		return true
	return false
