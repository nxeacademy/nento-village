extends Node
## Coordinates game flow, mouse capture, quest progression, and PC graphics/input settings.

enum GameState { MENU, PLAYING, UI_OPEN, PAUSED, DEAD }

var state: int = GameState.MENU
var player: Node3D
var world_root: Node3D

const SETTINGS_PATH := "user://nento_settings.cfg"

var mouse_sensitivity: float = 0.0022
var third_person_fov: float = 72.0
var graphics_preset: String = "Medium"
var render_scale: float = 0.85
var use_fsr: bool = true
var vsync_enabled: bool = true
var show_fps: bool = false

# === Lobby / Settings (v1.0.1) ===
var quality_mode: String = "Auto" # Auto | Low | Medium | High
var shadows_enabled: bool = true
var fps_cap: int = 0 # 0 = unlimited
var music_volume: float = 1.0 # 0..1 -> "Music" bus (ambience loops)
var sfx_volume: float = 1.0 # 0..1 -> "SFX" bus
## THE one config value for the lobby Multiplayer countdown: launch target.
## Change this single datetime to move the countdown. No networking exists
## behind the lobby's Multiplayer button — it is a locked Coming Soon tile.
const MULTIPLAYER_TARGET_DATETIME := {"year": 2026, "month": 12, "day": 10, "hour": 18, "minute": 0, "second": 0}

var quest_stage: int = 0
var waypoint: Vector3 = Vector3.INF
var waypoint_label: String = ""
var quests: Array[Dictionary] = [
	{
		"id": "q1_village_head",
		"title": "Our Village Roots",
		"objective": "Speak to Village Head Morol Karim near the Mosque at the north end of Our Village.",
	},
	{
		"id": "q2_tea_stall",
		"title": "Prepare for the Storm",
		"objective": "Gather 4 Bamboo Stalks and speak with Rahim Uncle at the Tea Stall.",
	},
	{
		"id": "q3_survive_craft",
		"title": "Tools & Warmth",
		"objective": "Craft a Stone Axe [Tab] and build a Campfire [B] near House 5 or your camp.",
	},
	{
		"id": "q4_cross_bridge",
		"title": "Beyond the River",
		"objective": "Follow the northern road across the Concrete Bridge into Valley Town and inspect the Market.",
	},
	{
		"id": "q5_warehouse_radio",
		"title": "Signal in the Valley",
		"objective": "Scavenge the NW Warehouse Depot for a Relay Radio Transceiver and bring it back to Morol Karim.",
	},
	{
		"id": "q6_free_survive",
		"title": "Master of Nento Valley",
		"objective": "Survive the monsoon wilds, expand your homestead, and keep the village supplied.",
	},
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_input_map()
	load_settings()
	apply_graphics_settings()


func _ensure_input_map() -> void:
	var key_bindings := {
		"move_forward": [KEY_W, KEY_UP],
		"move_backward": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT],
		"crouch": [KEY_C, KEY_CTRL],
		"jump": [KEY_SPACE],
		"interact": [KEY_E],
		"toggle_flashlight": [KEY_F],
		"toggle_camera": [KEY_V],
		"toggle_inventory": [KEY_TAB, KEY_I],
		"toggle_build": [KEY_B],
		"toggle_map": [KEY_M],
		"rotate_build": [KEY_R],
		"swap_shoulder": [KEY_X],
		"pause": [KEY_ESCAPE],
		"toggle_journal": [KEY_J],
		"hotbar_1": [KEY_1],
		"hotbar_2": [KEY_2],
		"hotbar_3": [KEY_3],
		"hotbar_4": [KEY_4],
		"hotbar_5": [KEY_5],
		"hotbar_6": [KEY_6],
		"hotbar_7": [KEY_7],
		"hotbar_8": [KEY_8],
	}
	for action_name in key_bindings.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		if InputMap.action_get_events(action_name).is_empty():
			for kc in key_bindings[action_name]:
				var ev := InputEventKey.new()
				ev.keycode = kc
				InputMap.action_add_event(action_name, ev)

	var mouse_bindings := {
		"primary_action": MOUSE_BUTTON_LEFT,
		"secondary_action": MOUSE_BUTTON_RIGHT,
	}
	for action_name in mouse_bindings.keys():
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name)
		if InputMap.action_get_events(action_name).is_empty():
			var mev := InputEventMouseButton.new()
			mev.button_index = mouse_bindings[action_name]
			InputMap.action_add_event(action_name, mev)


func start_new_game() -> void:
	state = GameState.PLAYING
	quest_stage = 0
	clear_waypoint()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	TimeWeather.start_cycle()
	EventBus.game_started.emit()
	_emit_current_quest()
	EventBus.notification_pushed.emit("Welcome to Our Village, Imon. Speak with the Village Head near the Mosque.", "quest")
	EventBus.notification_pushed.emit("A new day in Nento Valley. 1,000 coins in your pocket — spend them wisely.", "info")


func resume_loaded_game() -> void:
	state = GameState.PLAYING
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	TimeWeather.start_cycle()
	EventBus.game_started.emit()
	_emit_current_quest()


func set_ui_open(open: bool) -> void:
	if state == GameState.MENU or state == GameState.DEAD:
		return
	state = GameState.UI_OPEN if open else GameState.PLAYING
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED


func toggle_pause() -> void:
	if state == GameState.MENU or state == GameState.DEAD:
		return
	if state == GameState.PAUSED:
		state = GameState.PLAYING
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	else:
		state = GameState.PAUSED
		get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func trigger_death(reason: String) -> void:
	state = GameState.DEAD
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	EventBus.player_died.emit(reason)


func respawn_player() -> void:
	if not player:
		return
	state = GameState.PLAYING
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if player.has_method("respawn_at_village"):
		player.respawn_at_village()


func advance_quest(expected_stage: int) -> void:
	if quest_stage != expected_stage:
		return
	if quest_stage < quests.size() - 1:
		var prev_title: String = str(quests[quest_stage]["title"])
		quest_stage += 1
		_emit_current_quest()
		AudioManager.play_ui("craft_done", -5.0)
		EventBus.notification_pushed.emit("Quest Updated: %s" % quests[quest_stage]["title"], "quest")
		if player and player.progress:
			player.progress.record_stat("quests_completed", 1)
			player.progress.add_xp(130.0, "Quest complete: %s" % prev_title)
			player.progress.add_coins(75)
			player.progress.add_reputation(2)


func set_waypoint(world_pos: Vector3, label: String = "Map Marker") -> void:
	waypoint = world_pos
	waypoint_label = label
	EventBus.waypoint_changed.emit(world_pos, label)
	EventBus.notification_pushed.emit("Map marker set: %s" % label, "info")


func clear_waypoint() -> void:
	waypoint = Vector3.INF
	waypoint_label = ""
	EventBus.waypoint_changed.emit(Vector3.INF, "")


func get_current_quest() -> Dictionary:
	return quests[clampi(quest_stage, 0, quests.size() - 1)]


func _emit_current_quest() -> void:
	var q := get_current_quest()
	EventBus.quest_updated.emit(q["id"], q["title"], q["objective"], quest_stage >= quests.size() - 1)


func set_graphics_preset(preset: String, save_cfg: bool = true) -> void:
	if not (preset in ["Low", "Medium", "High"]):
		preset = "Medium"
	graphics_preset = preset
	match preset:
		"Low":
			render_scale = 0.70
			use_fsr = true
		"Medium":
			render_scale = 0.85
			use_fsr = true
		"High":
			render_scale = 1.0
			use_fsr = false
	apply_graphics_settings()
	if save_cfg:
		save_settings()
	EventBus.graphics_preset_changed.emit(graphics_preset)


func multiplayer_target_unix() -> int:
	return Time.get_unix_time_from_datetime_dict(MULTIPLAYER_TARGET_DATETIME)


func multiplayer_countdown_text() -> String:
	var left := maxi(0, multiplayer_target_unix() - int(Time.get_unix_time_from_system()))
	var d := left / 86400
	var h := (left % 86400) / 3600
	var m := (left % 3600) / 60
	var sec := left % 60
	return "%d দিন %02d:%02d:%02d / %dd %02dh %02dm %02ds" % [d, h, m, sec, d, h, m, sec]


func resolve_quality_preset() -> String:
	if quality_mode in ["Low", "Medium", "High"]:
		return quality_mode
	# Auto: phones favour speed, desktops favour looks.
	return "Low" if is_mobile_platform() else "Medium"


func set_quality_mode(mode: String, save_cfg: bool = true) -> void:
	if not (mode in ["Auto", "Low", "Medium", "High"]):
		mode = "Auto"
	quality_mode = mode
	set_graphics_preset(resolve_quality_preset(), save_cfg)


func apply_audio_volumes() -> void:
	for bus_name in ["Music", "SFX"]:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx >= 0:
			var v := music_volume if bus_name == "Music" else sfx_volume
			AudioServer.set_bus_mute(idx, v <= 0.01)
			AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(v, 0.01)))


func apply_all_settings() -> void:
	Engine.max_fps = fps_cap
	apply_audio_volumes()
	apply_graphics_settings()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "quality_mode", quality_mode)
	cfg.set_value("graphics", "shadows", shadows_enabled)
	cfg.set_value("graphics", "fps_cap", fps_cap)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("graphics", "preset", graphics_preset)
	cfg.set_value("graphics", "render_scale", render_scale)
	cfg.set_value("graphics", "use_fsr", use_fsr)
	cfg.set_value("graphics", "vsync", vsync_enabled)
	cfg.set_value("graphics", "show_fps", show_fps)
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.save(SETTINGS_PATH)


func is_mobile_platform() -> bool:
	return OS.has_feature("android") or OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		# First run: Auto — phones resolve to Low, desktops to Medium.
		set_quality_mode("Auto", false)
		apply_all_settings()
		return
	quality_mode = str(cfg.get_value("graphics", "quality_mode", "Auto"))
	shadows_enabled = bool(cfg.get_value("graphics", "shadows", true))
	fps_cap = int(cfg.get_value("graphics", "fps_cap", 0))
	music_volume = float(cfg.get_value("audio", "music_volume", 1.0))
	sfx_volume = float(cfg.get_value("audio", "sfx_volume", 1.0))
	graphics_preset = str(cfg.get_value("graphics", "preset", "Low" if is_mobile_platform() else "Medium"))
	if quality_mode != "Auto":
		graphics_preset = quality_mode
	render_scale = float(cfg.get_value("graphics", "render_scale", 0.85))
	use_fsr = bool(cfg.get_value("graphics", "use_fsr", true))
	vsync_enabled = bool(cfg.get_value("graphics", "vsync", true))
	show_fps = bool(cfg.get_value("graphics", "show_fps", false))
	mouse_sensitivity = float(cfg.get_value("controls", "mouse_sensitivity", 0.0022))
	apply_all_settings()


func apply_graphics_settings() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if vsync_enabled else DisplayServer.VSYNC_DISABLED)
	var vp := get_viewport()
	if vp:
		vp.scaling_3d_scale = clampf(render_scale, 0.55, 1.0)
		# FSR2 exists only in Forward+; on the Mobile renderer it warns and is
		# ignored. Mobile uses bilinear scaling (cheap, reliable on phones).
		var mobile_renderer := RenderingServer.get_current_rendering_method() == "mobile"
		if mobile_renderer:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		else:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2 if (use_fsr and render_scale < 0.99) else Viewport.SCALING_3D_MODE_BILINEAR
		vp.msaa_3d = Viewport.MSAA_2X if graphics_preset == "High" else Viewport.MSAA_DISABLED
	if world_root and world_root.has_method("apply_quality_preset"):
		world_root.apply_quality_preset(graphics_preset)
	if world_root and world_root.get("sun_light") != null:
		(world_root.get("sun_light") as DirectionalLight3D).shadow_enabled = shadows_enabled
	if player and player.has_method("apply_quality_preset"):
		player.apply_quality_preset(graphics_preset)
