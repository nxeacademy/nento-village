extends SceneTree
## Xvfb capture for v1.0.1 before/after graphics comparison. Not part of game.
## Usage: godot --path . -s res://tools/capture_v101.gd -- --tag=before
var _frame := 0
var _stage := 0
var _main: Node = null
var _tag := "before"
var _wait := 0

var _shots := [
	{"name": "spawn_field", "pos": Vector3(6.0, 0.0, 452.0), "yaw": 0.4, "pitch": -0.10},
	{"name": "village", "pos": Vector3(0.0, 0.0, 395.0), "yaw": 0.0, "pitch": -0.08},
	{"name": "pond", "pos": Vector3(110.0, 0.0, 262.0), "yaw": -0.8, "pitch": -0.06},
	{"name": "market", "pos": Vector3(88.0, 0.0, -20.0), "yaw": 3.14, "pitch": -0.05},
	{"name": "bridge", "pos": Vector3(-196.0, 0.0, -52.0), "yaw": 1.62, "pitch": -0.04},
	{"name": "house_trees", "pos": Vector3(14.0, 0.0, 330.0), "yaw": -0.5, "pitch": -0.06},
]

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			_tag = a.trim_prefix("--tag=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://screenshots"))
	var ps: PackedScene = load("res://scenes/main.tscn")
	_main = ps.instantiate()
	root.add_child(_main)

func _save(name: String) -> void:
	var img := root.get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://screenshots/%s_%s.png" % [_tag, name])
	img.save_png(path)
	print("saved ", path)

func _process(_delta: float) -> bool:
	_frame += 1
	var gm = root.get_node_or_null("GameManager")
	if _stage == 0:
		if _main.get("world_ready"):
			var lb = _main.get("lobby")
			if lb:
				lb._on_single_player() # real button path: hides lobby, starts game
			else:
				gm.start_new_game()
			_stage = 1
			_frame = 0
		elif _frame > 4000:
			quit(2)
			return true
		return false
	var p = gm.player
	if p == null:
		return false
	if _stage >= 1 and _stage <= 6:
		var shot: Dictionary = _shots[_stage - 1]
		if _frame == 5:
			var pos: Vector3 = shot["pos"]
			pos.y = gm.world_root.get_terrain_height(pos.x, pos.z) + 0.25
			p.global_position = pos
			p.velocity = Vector3.ZERO
			p.yaw = shot["yaw"]
			p.pitch = shot["pitch"]
		if _frame == 45:
			_save(shot["name"])
			_stage += 1
			_frame = 0
		return false
	if _stage == 7: # cycle close-up: mount the village cycle and frame it
		if _frame == 5:
			var cs := get_nodes_in_group("cycles")
			if cs.size() > 0:
				var cyc = cs[0]
				p.global_position = cyc.global_position + Vector3(1.1, 0.25, 0.0)
				cyc.interact(p)
		if _frame == 40:
			_save("cycle_ride")
			quit()
			return true
	return false
