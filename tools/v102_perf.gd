extends SceneTree
## v1.0.2 perf probe: builds the world at a quality preset and reports node
## count, MultiMesh instance totals, draw calls and frame time (llvmpipe —
## a relative proxy, NOT a phone FPS claim).
## Usage: godot --path . -s res://tools/v102_perf.gd -- --preset=Low
var _frame := 0
var _stage := 0
var _main: Node = null
var _preset := "Medium"
var _times: Array[float] = []
var _last_usec := 0
var _draw_calls := 0

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--preset="):
			_preset = a.trim_prefix("--preset=")
	var ps: PackedScene = load("res://scenes/main.tscn")
	_main = ps.instantiate()
	root.add_child(_main)

func _count_nodes(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += _count_nodes(ch)
	return c

func _count_instances(n: Node, acc: Array) -> void:
	if n is MultiMeshInstance3D and n.multimesh:
		acc[0] += n.multimesh.instance_count
		acc[1] += 1
	for ch in n.get_children():
		_count_instances(ch, acc)

func _process(_delta: float) -> bool:
	_frame += 1
	var gm = root.get_node_or_null("GameManager")
	if _stage == 0:
		if _main.get("world_ready"):
			gm.set_quality_mode(_preset, false)
			var lb = _main.get("lobby")
			if lb:
				lb._on_single_player()
			else:
				gm.start_new_game()
			_stage = 1
			_frame = 0
		elif _frame > 6000:
			print("PERF_FAIL world never ready")
			quit(2)
			return true
		return false
	if _stage == 1:
		# settle 60 frames, then measure 240
		if _frame == 60:
			_last_usec = Time.get_ticks_usec()
		elif _frame > 60 and _frame <= 300:
			var now := Time.get_ticks_usec()
			_times.append(float(now - _last_usec) / 1000.0)
			_last_usec = now
			_draw_calls = maxi(_draw_calls, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		elif _frame > 300:
			var total := 0.0
			for t in _times:
				total += t
			var avg := total / maxf(1.0, float(_times.size()))
			var acc := [0, 0]
			_count_instances(_main, acc)
			print("PERF preset=%s nodes=%d multimesh_instances=%d multimesh_nodes=%d avg_frame_ms=%.2f max_draw_calls=%d objects_rendered=%d" % [
				_preset, _count_nodes(_main), acc[0], acc[1], avg, _draw_calls,
				int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))])
			quit(0)
			return true
		return false
	return false
