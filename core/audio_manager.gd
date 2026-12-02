extends Node
## Manages synthesized WAV sound effects, surface footsteps, and weather/river ambient loops.

var _sfx_streams: Dictionary = {}
var _ui_player: AudioStreamPlayer
var _rain_player: AudioStreamPlayer
var _wind_player: AudioStreamPlayer
var _river_player: AudioStreamPlayer
var _pool_3d: Array[AudioStreamPlayer3D] = []
var _pool_idx: int = 0
var _player_ref: Node3D
var _river_points: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	_load_streams()
	_ui_player = AudioStreamPlayer.new()
	_ui_player.bus = &"SFX"
	add_child(_ui_player)

	_rain_player = _make_loop_player("rain_loop", -36.0)
	_wind_player = _make_loop_player("wind_loop", -28.0)
	_river_player = _make_loop_player("river_loop", -38.0)

	for i in range(12):
		var p := AudioStreamPlayer3D.new()
		p.bus = &"SFX"
		p.max_distance = 45.0
		p.unit_size = 5.0
		add_child(p)
		_pool_3d.append(p)


func _load_streams() -> void:
	var names := [
		"footstep_dirt", "footstep_grass", "footstep_wood", "footstep_stone", "footstep_water",
		"chop_hit", "zombie_groan", "rain_loop", "wind_loop", "river_loop", "campfire_loop",
		"thunder", "ui_click", "craft_done", "drink_sip", "bell_ring",
	]
	for sname in names:
		var path := "res://assets/audio/%s.wav" % sname
		if ResourceLoader.exists(path):
			var stream := ResourceLoader.load(path)
			if stream is AudioStreamWAV:
				if sname.ends_with("_loop"):
					stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
					stream.loop_end = int(stream.get_length() * stream.mix_rate)
			_sfx_streams[sname] = stream


func _make_loop_player(stream_name: String, initial_db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = &"Music"
	p.volume_db = initial_db
	add_child(p)
	if _sfx_streams.has(stream_name):
		p.stream = _sfx_streams[stream_name]
		p.play()
	return p


func register_world_audio(player: Node3D, water_samples: PackedVector2Array) -> void:
	_player_ref = player
	_river_points = water_samples


func _process(delta: float) -> void:
	if not TimeWeather:
		return
	var target_rain_db := lerpf(-48.0, -8.0, clampf(TimeWeather.rain_intensity, 0.0, 1.0)) - TimeWeather.shelter_factor * 16.0
	_rain_player.volume_db = lerpf(_rain_player.volume_db, target_rain_db, delta * 1.5)

	var target_wind_db := lerpf(-34.0, -14.0, clampf(TimeWeather.wind_strength, 0.0, 1.0))
	_wind_player.volume_db = lerpf(_wind_player.volume_db, target_wind_db, delta * 1.2)

	var river_db := -48.0
	if _player_ref and _river_points.size() > 0:
		var p2 := Vector2(_player_ref.global_position.x, _player_ref.global_position.z)
		var min_d := 9999.0
		for wp in _river_points:
			min_d = minf(min_d, p2.distance_to(wp))
		var prox := clampf(1.0 - (min_d / 75.0), 0.0, 1.0)
		river_db = lerpf(-48.0, -13.0, prox * prox)
	_river_player.volume_db = lerpf(_river_player.volume_db, river_db, delta * 2.0)


func play_ui(stream_name: String = "ui_click", volume_db: float = -6.0) -> void:
	if not _sfx_streams.has(stream_name):
		return
	_ui_player.stream = _sfx_streams[stream_name]
	_ui_player.volume_db = volume_db
	_ui_player.pitch_scale = randf_range(0.96, 1.04)
	_ui_player.play()


func play_sfx(stream_name: String, world_pos: Vector3, volume_db: float = -4.0, pitch_jitter: float = 0.08) -> void:
	if not _sfx_streams.has(stream_name):
		return
	if world_pos == Vector3.ZERO:
		play_ui(stream_name, volume_db)
		return
	var p := _pool_3d[_pool_idx]
	_pool_idx = (_pool_idx + 1) % _pool_3d.size()
	p.stream = _sfx_streams[stream_name]
	p.global_position = world_pos
	p.volume_db = volume_db
	p.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	p.play()


func play_footstep(surface: String, world_pos: Vector3, sprinting: bool = false) -> void:
	var key := "footstep_%s" % surface
	if not _sfx_streams.has(key):
		key = "footstep_dirt"
	var vol := -7.0 if sprinting else -12.0
	play_sfx(key, world_pos, vol, 0.12)


func get_stream(stream_name: String) -> AudioStream:
	return _sfx_streams.get(stream_name, null)
