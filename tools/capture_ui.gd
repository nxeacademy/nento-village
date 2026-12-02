extends SceneTree
## Captures loading screen, lobby, settings (desktop + phone sizes). Xvfb only.
var _frame := 0
var _stage := 0
var _main: Node = null

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://screenshots"))
	var ps: PackedScene = load("res://scenes/loading_screen.tscn")
	var ls = ps.instantiate()
	root.add_child(ls)

func _save(name: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://screenshots/%s.png" % name))
	print("saved ", name)

func _process(_d: float) -> bool:
	_frame += 1
	var gm = root.get_node_or_null("GameManager")
	if _stage == 0 and _frame == 100:
		_save("ui_loading")
		_stage = 1
		return false
	if _stage == 1:
		# find main scene instance (loading screen swaps in main)
		for c in root.get_children():
			if c.get("world_ready") != null:
				_main = c
		if _main and _main.get("world_ready"):
			_stage = 2
			_frame = 0
		elif _frame > 6000:
			quit(2)
			return true
		return false
	if _stage == 2 and _frame == 60:
		_save("ui_lobby_desktop")
		var sp = _main.get("settings_panel")
		if sp:
			sp.open_panel()
		_stage = 3
		_frame = 0
		return false
	if _stage == 3 and _frame == 40:
		_save("ui_settings_desktop")
		var sp2 = _main.get("settings_panel")
		if sp2:
			sp2.close_panel()
		root.size = Vector2i(854, 480)
		_stage = 4
		_frame = 0
		return false
	if _stage == 4 and _frame == 60:
		_save("ui_lobby_phone")
		var sp3 = _main.get("settings_panel")
		if sp3:
			sp3.open_panel()
		_stage = 5
		_frame = 0
		return false
	if _stage == 5 and _frame == 40:
		_save("ui_settings_phone")
		quit()
		return true
	return false
