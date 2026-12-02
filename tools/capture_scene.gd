extends SceneTree

var _frames := 0
var _shot := 0
var _out_dir := "C:/Users/pc/AppData/Local/Temp/opencode/nento_shots"
var _shots := [
	{"name": "01_spawn", "pos": Vector3(0.0, 0.0, 438.0), "yaw": 0.0, "pitch": -0.14},
	{"name": "02_village", "pos": Vector3(0.0, 0.0, 296.0), "yaw": 0.0, "pitch": -0.10},
	{"name": "03_house_yard", "pos": Vector3(42.0, 0.0, 424.0), "yaw": 3.14159, "pitch": -0.20},
	{"name": "04_tea_stall", "pos": Vector3(-8.0, 0.0, 382.0), "yaw": 1.5708, "pitch": -0.12},
	{"name": "05_market", "pos": Vector3(74.0, 0.0, -76.0), "yaw": 0.0, "pitch": -0.16},
	{"name": "06_pond", "pos": Vector3(106.0, 0.0, 258.0), "yaw": 0.10, "pitch": -0.10},
]


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(_out_dir)
	var packed: PackedScene = load("res://scenes/main.tscn")
	root.add_child(packed.instantiate())
	print("main scene added")


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 40:
		GameManager.start_new_game()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		print("game started")
	if _frames > 90 and (_frames - 90) % 30 == 0 and _shot < _shots.size():
		var shot: Dictionary = _shots[_shot]
		var p = GameManager.player
		var world = GameManager.world_root
		var pos: Vector3 = shot["pos"]
		if world:
			pos.y = world.get_terrain_height(pos.x, pos.z) + 0.25
		p.global_position = pos
		p.yaw = shot["yaw"]
		p.pitch = shot["pitch"]
		_shot += 1
	if _frames > 90 and _shot > 0 and (_frames - 90) % 30 == 15 and _shot <= _shots.size():
		var shot: Dictionary = _shots[_shot - 1]
		var img := root.get_texture().get_image()
		var path := "%s/%s.png" % [_out_dir, shot["name"]]
		img.save_png(path)
		print("saved ", path)
	if _shot >= _shots.size() and _frames > 90 + _shots.size() * 30 + 20:
		quit()
	return false
