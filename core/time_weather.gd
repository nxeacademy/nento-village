extends Node
## Controls the 24-hour day/night cycle, monsoon weather, wind, and global shader atmosphere.

@export var day_length_seconds: float = 720.0 # 12 real mins = 24 game hours

var current_hour: float = 7.75 # Starts at 07:45 AM golden village morning
var current_day: int = 1
var is_running: bool = false

var current_weather: String = "Clear"
var rain_intensity: float = 0.0
var target_rain_intensity: float = 0.0
var wind_strength: float = 0.25
var target_wind_strength: float = 0.25
var ambient_temp_c: float = 26.0

var _weather_timer: float = 95.0
var _thunder_timer: float = 12.0
var _sun_light: DirectionalLight3D
var _world_env: WorldEnvironment
var _sky_material: ProceduralSkyMaterial
var _rain_particles: GPUParticles3D
var _player_ref: Node3D
var _last_emitted_minute: int = -1


func _ready() -> void:
	set_process(true)


func register_scene_nodes(sun: DirectionalLight3D, env: WorldEnvironment, rain: GPUParticles3D, player: Node3D) -> void:
	_sun_light = sun
	_world_env = env
	_rain_particles = rain
	_player_ref = player
	if _world_env and _world_env.environment and _world_env.environment.sky:
		var mat := _world_env.environment.sky.sky_material
		if mat is ProceduralSkyMaterial:
			_sky_material = mat
	_apply_atmosphere(0.016)


func start_cycle() -> void:
	is_running = true


func set_weather(weather_name: String) -> void:
	current_weather = weather_name
	match weather_name:
		"Clear":
			target_rain_intensity = 0.0
			target_wind_strength = 0.22
		"Breezy":
			target_rain_intensity = 0.0
			target_wind_strength = 0.55
		"Overcast":
			target_rain_intensity = 0.05
			target_wind_strength = 0.45
		"Monsoon Rain":
			target_rain_intensity = 0.82
			target_wind_strength = 0.78
		"Thunderstorm":
			target_rain_intensity = 1.0
			target_wind_strength = 1.0
	EventBus.weather_changed.emit(current_weather, target_rain_intensity, target_wind_strength)


func _process(delta: float) -> void:
	if is_running:
		var hours_per_sec := 24.0 / maxf(60.0, day_length_seconds)
		current_hour += delta * hours_per_sec
		if current_hour >= 24.0:
			current_hour -= 24.0
			current_day += 1
			EventBus.notification_pushed.emit("Day %d begins" % current_day, "info")
			if GameManager.player and GameManager.player.get("progress") != null:
				var pr = GameManager.player.progress
				pr.record_stat("days_survived", 1)
				pr.add_xp(65.0, "Survived another day")
				pr.add_coins(30, false)

		var total_mins := int(current_hour * 60.0)
		if total_mins != _last_emitted_minute:
			_last_emitted_minute = total_mins
			EventBus.time_changed.emit(current_hour, current_day)

		_weather_timer -= delta
		if _weather_timer <= 0.0:
			_advance_weather()

	rain_intensity = lerpf(rain_intensity, target_rain_intensity, delta * 0.35)
	wind_strength = lerpf(wind_strength, target_wind_strength, delta * 0.4)

	if current_weather == "Thunderstorm" and rain_intensity > 0.65:
		_thunder_timer -= delta
		if _thunder_timer <= 0.0:
			_thunder_timer = randf_range(14.0, 28.0)
			if AudioManager:
				AudioManager.play_sfx("thunder", Vector3.ZERO, -4.0, 0.12)
			if _sun_light:
				_sun_light.light_energy += 2.2

	_update_temperature()
	_apply_atmosphere(delta)
	_update_global_shaders()


func _advance_weather() -> void:
	_weather_timer = randf_range(85.0, 175.0)
	var roll := randf()
	if roll < 0.38:
		set_weather("Clear")
	elif roll < 0.60:
		set_weather("Breezy")
	elif roll < 0.78:
		set_weather("Overcast")
	elif roll < 0.92:
		set_weather("Monsoon Rain")
	else:
		set_weather("Thunderstorm")
	if is_running:
		EventBus.notification_pushed.emit("Weather shifting: %s" % current_weather, "weather")


func _update_temperature() -> void:
	# Warmest around 14:00 (31C), coolest around 04:00 (17C), drops further in rain
	var diurnal := sin(((current_hour - 8.0) / 24.0) * TAU)
	ambient_temp_c = 24.0 + diurnal * 6.5 - rain_intensity * 6.0


func _apply_atmosphere(_delta: float) -> void:
	var sun_progress := (current_hour - 6.0) / 12.0 # 0 = 6am sunrise, 0.5 = noon, 1 = 6pm sunset
	var elevation := sin(sun_progress * PI)
	var is_day := elevation > -0.05

	if _sun_light:
		var pitch := -clampf(sun_progress, -0.25, 1.25) * PI
		_sun_light.rotation = Vector3(pitch, deg_to_rad(-35.0), 0.0)
		var day_factor := clampf((elevation + 0.08) * 3.0, 0.0, 1.0)
		var warm_horizon := clampf(1.0 - absf(elevation) * 2.5, 0.0, 1.0)
		var base_sun := Color(1.0, 0.95, 0.86).lerp(Color(1.0, 0.58, 0.34), warm_horizon * 0.65)
		var night_moon := Color(0.32, 0.44, 0.68)
		_sun_light.light_color = night_moon.lerp(base_sun, day_factor)
		var storm_dim := 1.0 - rain_intensity * 0.62
		var target_energy := lerpf(0.18, 1.65, clampf(elevation, 0.0, 1.0)) * storm_dim
		if not is_day:
			target_energy = 0.16 * (1.0 - rain_intensity * 0.4)
			_sun_light.rotation = Vector3(deg_to_rad(-42.0), deg_to_rad(135.0), 0.0)
		_sun_light.light_energy = lerpf(_sun_light.light_energy, target_energy, 0.08)

	if _world_env and _world_env.environment:
		var env := _world_env.environment
		var day_amt := clampf((elevation + 0.12) * 2.8, 0.0, 1.0)
		var fog_col := Color(0.08, 0.11, 0.17).lerp(Color(0.68, 0.76, 0.82), day_amt)
		fog_col = fog_col.lerp(Color(0.38, 0.43, 0.48), rain_intensity * 0.65)
		env.fog_light_color = fog_col
		env.fog_density = lerpf(0.0014, 0.0046, rain_intensity) + (1.0 - day_amt) * 0.0008
		env.ambient_light_energy = lerpf(0.24, 0.55, day_amt) * (1.0 - rain_intensity * 0.35)

	if _sky_material:
		var day_amt := clampf((elevation + 0.12) * 2.8, 0.0, 1.0)
		var sky_top := Color(0.03, 0.05, 0.10).lerp(Color(0.22, 0.48, 0.80), day_amt)
		var sky_hor := Color(0.08, 0.11, 0.18).lerp(Color(0.68, 0.80, 0.88), day_amt)
		sky_top = sky_top.lerp(Color(0.28, 0.32, 0.36), rain_intensity * 0.72)
		sky_hor = sky_hor.lerp(Color(0.45, 0.49, 0.54), rain_intensity * 0.72)
		_sky_material.sky_top_color = sky_top
		_sky_material.sky_horizon_color = sky_hor
		_sky_material.ground_horizon_color = sky_hor * 0.75

	if _rain_particles:
		_rain_particles.emitting = rain_intensity > 0.12
		_rain_particles.amount_ratio = clampf(rain_intensity, 0.0, 1.0)
		if _player_ref:
			_rain_particles.global_position = _player_ref.global_position + Vector3(0.0, 15.0, 0.0)


func _update_global_shaders() -> void:
	RenderingServer.global_shader_parameter_set("wind_strength", wind_strength)
	RenderingServer.global_shader_parameter_set("rain_wetness", rain_intensity)


func get_formatted_time() -> String:
	var h := int(floor(current_hour))
	var m := int(floor((current_hour - float(h)) * 60.0))
	var suffix := "AM" if h < 12 else "PM"
	var h12 := h % 12
	if h12 == 0:
		h12 = 12
	return "%02d:%02d %s" % [h12, m, suffix]


func advance_hours(hours: float) -> void:
	current_hour += hours
	while current_hour >= 24.0:
		current_hour -= 24.0
		current_day += 1
	EventBus.time_changed.emit(current_hour, current_day)
