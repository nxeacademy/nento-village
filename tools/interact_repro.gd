extends SceneTree
## Repro/regression for the "E not working" cycle bug. NOT part of the game.
## Run: godot --headless --path . -s res://tools/interact_repro.gd
var _frame := 0
var _stage := 0
var _main: Node = null
var _fail := 0

func _check(cond: bool, label: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + label)
	if not cond:
		_fail += 1

func _initialize() -> void:
	var ps: PackedScene = load("res://scenes/main.tscn")
	_main = ps.instantiate()
	root.add_child(_main)

func _cycle() -> Node:
	var cs := get_nodes_in_group("cycles")
	return cs[0] if cs.size() > 0 else null

func _press_interact(p: Node) -> void:
	var ev := InputEventAction.new()
	ev.action = "interact"
	ev.pressed = true
	p._unhandled_input(ev)

func _process(_delta: float) -> bool:
	_frame += 1
	var gm = root.get_node_or_null("GameManager")
	if _stage == 0:
		if _main.get("world_ready"):
			print("world ready at frame ", _frame)
			gm.start_new_game()
			_stage = 1
			_frame = 0
		elif _frame > 3000:
			_check(false, "world became ready")
			quit(2)
			return true
		return false
	var p = gm.player
	var cyc = _cycle()
	if p == null or cyc == null:
		_check(false, "player+cycle exist")
		quit(2)
		return true
	match _stage:
		1: # stand beside cycle, face AWAY, press E (proximity case)
			if _frame == 10:
				p.global_position = cyc.global_position + Vector3(1.1, 0.25, 0.0)
				p.velocity = Vector3.ZERO
				p.yaw = -PI / 2.0 # face +X, cycle is at -X relative... cycle at player-1.1x so facing away
				p.pitch = 0.0
			if _frame == 30:
				_press_interact(p)
			if _frame == 40:
				_check(p.current_cycle != null, "E beside cycle (facing away) mounts via proximity")
				if p.current_cycle != null:
					p.dismount_cycle()
				_stage = 2
				_frame = 0
		2: # after dismount: stand beside cycle, aim AT it, E must re-mount
			if _frame == 10:
				p.global_position = cyc.global_position + Vector3(1.1, 0.25, 0.0)
				p.velocity = Vector3.ZERO
				p.yaw = PI / 2.0 # face -X toward cycle
				p.pitch = -0.25
			if _frame == 40:
				_check(p._current_interactable == cyc, "after dismount, cycle is targetable again (no stale ray exception)")
				_press_interact(p)
			if _frame == 50:
				_check(p.current_cycle != null, "E re-mounts after dismount")
				print("INTERACT_REPRO failures=", _fail)
				quit(1 if _fail > 0 else 0)
				return true
	return false
