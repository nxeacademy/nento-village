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
var shelter_factor: float = 0.0 # 1 = fully under a roof (rain hidden + muffled)
var _shelter_timer: float = 0.0
var _shelter_target: float = 0.0
var _dry_cooldown: int = 0 # cycles rain is locked out after a rain spell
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

	rain_intensity = lerpf(rain_intensity, target_rain_intensity, delta * 0.8) # fast clear-out so rain visibly stops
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


func _is_rain_weather(w: String) -> bool:
	return w == "Monsoon Rain" or w == "Thunderstorm"


func _advance_weather() -> void:
	# Stateful machine (v1.0.1 fix): the old memoryless re-roll could chain
	# rain -> rain -> rain forever, so rain "never stopped". Now a rain spell
	# is ALWAYS followed by dry weather plus a 2-cycle rain lockout, and rain
	# spells get a bounded, shorter duration.
	var was_rain := _is_rain_weather(current_weather)
	if was_rain:
		_dry_cooldown = 2
	var allow_rain := not was_rain and _dry_cooldown <= 0
	if not was_rain and _dry_cooldown > 0:
		_dry_cooldown -= 1 # counts full dry cycles AFTER the rain spell
	var roll := randf()
	var next := "Clear"
	if allow_rain and roll >= 0.86:
		next = "Thunderstorm"
	elif allow_rain and roll >= 0.68:
		next = "Monsoon Rain"
	elif roll < 0.40:
		next = "Clear"
	elif roll < 0.66:
		next = "Breezy"
	else:
		next = "Overcast"
	set_weather(next)
	if _is_rain_weather(next):
		_weather_timer = randf_range(60.0, 110.0)
	else:
		_weather_timer = randf_range(110.0, 200.0)
	if is_running:
		EventBus.notification_pushed.emit("Weather shifting: %s" % current_weather, "weather")


## The quality preset's base fog density: prefer the combined world's
## accessor, fall back to the metadata apply_quality_preset stamps on the
## Environment, then to the pre-v1.0.2 clear-day floor.
func _base_fog_density() -> float:
	var world = GameManager.world_root
	if world and world.has_method("get_base_fog_density"):
		return float(world.get_base_fog_density())
	if _world_env and _world_env.environment and _world_env.environment.has_meta("base_fog_density"):
		return float(_world_env.environment.get_meta("base_fog_density"))
	return 0.00085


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
		var target_energy := lerpf(0.18, 1.85, clampf(elevation, 0.0, 1.0)) * storm_dim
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
		# v1.0.2 fog fix: weather varies AROUND the quality preset's base
		# density instead of overwriting it every frame (which made the
		# preset fog values dead code). Rain adds up to +0.00295 and night
		# +0.0006 on top of the base, exactly as the old curve did above
		# its 0.00085 clear-day floor.
		env.fog_density = _base_fog_density() + rain_intensity * 0.00295 + (1.0 - day_amt) * 0.0006
		env.ambient_light_energy = lerpf(0.26, 0.72, day_amt) * (1.0 - rain_intensity * 0.35)

	if _sky_material:
		var day_amt := clampf((elevation + 0.12) * 2.8, 0.0, 1.0)
		var sky_top := Color(0.03, 0.05, 0.10).lerp(Color(0.22, 0.48, 0.80), day_amt)
		var sky_hor := Color(0.08, 0.11, 0.18).lerp(Color(0.68, 0.80, 0.88), day_amt)
		sky_top = sky_top.lerp(Color(0.28, 0.32, 0.36), rain_intensity * 0.72)
		sky_hor = sky_hor.lerp(Color(0.45, 0.49, 0.54), rain_intensity * 0.72)
		_sky_material.sky_top_color = sky_top
		_sky_material.sky_horizon_color = sky_hor
		_sky_material.ground_horizon_color = sky_hor * 0.75

	# Shelter check (v1.0.1): rain used to fall through roofs indoors. A
	# throttled upward raycast detects cover; while sheltered the rain
	# particles hide and the rain loop muffles (AudioManager reads
	# shelter_factor). Cheap: one raycast 4x/sec, no per-particle physics.
	_shelter_timer -= _delta
	if _shelter_timer <= 0.0 and _player_ref and is_inside_tree():
		_shelter_timer = 0.25
		var from := _player_ref.global_position + Vector3(0.0, 1.6, 0.0)
		var query := PhysicsRayQueryParameters3D.create(from, from + Vector3(0.0, 24.0, 0.0), 1)
		var hit: Dictionary = _player_ref.get_world_3d().direct_space_state.intersect_ray(query)
		_shelter_target = 1.0 if not hit.is_empty() else 0.0
	shelter_factor = lerpf(shelter_factor, _shelter_target, _delta * 5.0)
	if _rain_particles:
		_rain_particles.emitting = rain_intensity > 0.12 and shelter_factor < 0.5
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
