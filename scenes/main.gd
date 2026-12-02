extends Node
## Main scene coordinator hosting the combined 3D world, PC HUD, menus, and scenic title camera.

const CombinedWorld := preload("res://world/combined_world.gd")
const SurvivalHUD := preload("res://ui/hud/survival_hud.gd")
const GameMenus := preload("res://ui/menus/game_menus.gd")
const TouchControls := preload("res://ui/touch/touch_controls.gd")
const Lobby := preload("res://ui/lobby/lobby.gd")
const SettingsPanel := preload("res://ui/settings/settings_panel.gd")
const MeshFactory := preload("res://core/mesh_factory.gd")

var lobby: CanvasLayer
var settings_panel: CanvasLayer
var world: CombinedWorld
var hud: SurvivalHUD
var menus: GameMenus
var menu_cam: Camera3D
var _orbit_angle: float = 0.35

var _cap_frames := 0
var _cap_phase := 0
var _cap_shot := 0
var _cap_aerial := 0
var _cap_cam: Camera3D
var _cap_shots := [
	{"name": "01_spawn", "pos": Vector3(0.0, 0.0, 438.0), "yaw": 0.0, "pitch": -0.12},
	{"name": "02_village", "pos": Vector3(0.0, 0.0, 395.0), "yaw": 0.0, "pitch": -0.08},
	{"name": "03_house_yard", "pos": Vector3(2.0, 0.0, 404.0), "yaw": -1.55, "pitch": -0.04},
	{"name": "04_tea_stall", "pos": Vector3(-10.0, 0.0, 382.0), "yaw": 1.5708, "pitch": -0.05},
	{"name": "05_market", "pos": Vector3(96.0, 0.0, 2.0), "yaw": 0.0, "pitch": -0.05},
	{"name": "06_pond", "pos": Vector3(122.0, 0.0, 258.0), "yaw": -0.82, "pitch": -0.05},
]
var _cap_aerials := [
	{"name": "07_aerial_village", "pos": Vector3(95.0, 86.0, 480.0), "look": Vector3(0.0, 4.0, 330.0)},
	{"name": "08_aerial_market", "pos": Vector3(150.0, 78.0, 30.0), "look": Vector3(85.0, 4.0, -75.0)},
]


## When true, an external loader (the loading screen) drives the build via
## build_world_async(); when false (direct scene run / validation), _ready
## starts the build itself.
var external_build_control := false
var world_ready := false


func _ready() -> void:
	menu_cam = Camera3D.new()
	menu_cam.far = 950.0
	menu_cam.current = true
	add_child(menu_cam)
	EventBus.game_started.connect(_on_game_started)
	if not external_build_control:
		build_world_async(Callable())


## Builds the world in yielded steps, reporting progress 0..1, then adds
## HUD/menus/touch. Never blocks a single frame with the whole world build
## (that synchronous block was the phone black-screen / "does not load" bug).
func build_world_async(progress: Callable) -> void:
	world = CombinedWorld.new()
	world.name = "CombinedWorld"
	add_child(world)
	await world.build_world_async(progress)

	hud = SurvivalHUD.new()
	hud.name = "SurvivalHUD"
	add_child(hud)

	menus = GameMenus.new()
	menus.name = "GameMenus"
	add_child(menus)
	# Lobby (v1.0.1) replaces the old title panel as the main-menu hub.
	if menus.get("_title_panel") != null:
		(menus.get("_title_panel") as Control).visible = false
	settings_panel = SettingsPanel.new()
	settings_panel.name = "SettingsPanel"
	add_child(settings_panel)
	lobby = Lobby.new()
	lobby.name = "Lobby"
	lobby.set("settings_panel", settings_panel)
	add_child(lobby)
	EventBus.settings_requested.connect(func():
		if settings_panel and settings_panel.has_method("open_panel"):
			settings_panel.open_panel())

	if TouchControls.should_enable():
		var touch := TouchControls.new()
		touch.name = "TouchControls"
		add_child(touch)
	world_ready = true
	GameManager.on_world_ready()


func _process(delta: float) -> void:
	if GameManager.state == GameManager.GameState.MENU and menu_cam and menu_cam.current:
		_orbit_angle += delta * 0.045
		var focus := Vector3(4.0, 8.0, 352.0)
		var cam_pos := Vector3(sin(_orbit_angle) * 78.0, 27.0 + sin(_orbit_angle * 0.7) * 3.5, 452.0 + cos(_orbit_angle) * 30.0)
		menu_cam.look_at_from_position(cam_pos, focus, Vector3.UP)
	if "--capture" in OS.get_cmdline_user_args():
		_run_capture()


func _run_capture() -> void:
	_cap_frames += 1
	match _cap_phase:
		0:
			if _cap_frames >= 30:
				_save_capture("00_title")
				_begin_capture_game()
				_cap_phase = 1
				_cap_frames = 0
		1:
			if _cap_frames == 2:
				_aim_world_shot(_cap_shot)
			elif _cap_frames == 34:
				_save_capture(str(_cap_shots[_cap_shot]["name"]))
				_cap_shot += 1
				_cap_frames = 0
				if _cap_shot >= _cap_shots.size():
					_cap_phase = 2
		2:
			if _cap_frames == 2:
				_aim_aerial(_cap_aerial)
			elif _cap_frames == 30:
				_save_capture(str(_cap_aerials[_cap_aerial]["name"]))
				_cap_aerial += 1
				_cap_frames = 0
				if _cap_aerial >= _cap_aerials.size():
					_show_ui_capture(0)
					_cap_phase = 3
					_cap_frames = 0
		3:
			if _cap_frames == 70:
				_save_capture("10_map")
				menus._toggle_map(false)
				_show_ui_capture(1)
				_cap_phase = 4
				_cap_frames = 0
		4:
			if _cap_frames == 40:
				_save_capture("11_journal")
				menus._toggle_journal(false)
				_show_ui_capture(2)
				_cap_phase = 5
				_cap_frames = 0
		5:
			if _cap_frames == 40:
				_save_capture("12_inventory")
				menus._toggle_inventory(false)
				_show_ui_capture(3)
				_cap_phase = 6
				_cap_frames = 0
		6:
			if _cap_frames == 40:
				_save_capture("13_shop")
				menus._toggle_shop(false)
				_cap_phase = 7
				_cap_frames = 0
		7:
			if _cap_frames >= 10:
				get_tree().quit()


func _save_capture(shot_name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var path := "C:/Users/pc/AppData/Local/Temp/opencode/nento_shots/%s.png" % shot_name
	img.save_png(path)
	print("saved ", path)


func _begin_capture_game() -> void:
	GameManager.start_new_game()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menus._title_panel.visible = false
	menus.visible = false
	hud.visible = false
	var p = GameManager.player
	if p:
		p.set_physics_process(false)
		p.velocity = Vector3.ZERO


func _aim_world_shot(index: int) -> void:
	var shot: Dictionary = _cap_shots[index]
	var p = GameManager.player
	if p == null:
		return
	var pos: Vector3 = shot["pos"]
	pos.y = world.get_terrain_height(pos.x, pos.z) + 0.05
	p.global_position = pos
	p.velocity = Vector3.ZERO
	p.yaw = shot["yaw"]
	p.pitch = shot["pitch"]
	p.set_physics_process(false)
	# Physics is paused for clean captures, so drive the camera rig directly.
	p.cam_pivot.position = Vector3(0.0, 1.56, 0.0)
	p.cam_pivot.rotation = Vector3(p.pitch, p.yaw, 0.0)
	p.rig.rotation.y = p.yaw
	p.spring_arm.position = Vector3(0.45 * p.shoulder_side, 0.08, 0.0)
	p.spring_arm.spring_length = 4.2
	p.camera.fov = 70.0


func _aim_aerial(index: int) -> void:
	if _cap_cam == null:
		_cap_cam = Camera3D.new()
		_cap_cam.far = 1200.0
		_cap_cam.fov = 62.0
		add_child(_cap_cam)
	_cap_cam.current = true
	var aerial: Dictionary = _cap_aerials[index]
	_cap_cam.look_at_from_position(aerial["pos"], aerial["look"], Vector3.UP)


func _show_ui_capture(index: int) -> void:
	menus.visible = true
	hud.visible = false
	if _cap_cam:
		_cap_cam.current = false
	var p = GameManager.player
	if p and p.camera:
		p.camera.current = true
	match index:
		0:
			menus._toggle_map(true)
		1:
			menus._toggle_journal(true)
		2:
			menus._toggle_inventory(true)
		3:
			menus._open_shop()


func _on_game_started() -> void:
	if world and world.player and world.player.camera:
		menu_cam.current = false
		world.player.camera.current = true
		world.player.vitals.emit_now()
		world.player.inventory.select_hotbar(world.player.inventory.selected_hotbar)


func _exit_tree() -> void:
	MeshFactory.clear_caches()
