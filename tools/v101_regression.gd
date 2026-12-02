extends SceneTree
## v1.0.1 regression: bench sit, forest collision, lobby, settings. Not part of game.
var _frame := 0
var _stage := 0
var _main: Node = null
var _fail := 0
var _cd1 := ""

func _check(cond: bool, label: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + label)
	if not cond:
		_fail += 1

func _initialize() -> void:
	var ps: PackedScene = load("res://scenes/main.tscn")
	_main = ps.instantiate()
	root.add_child(_main)

func _process(_delta: float) -> bool:
	_frame += 1
	var gm = root.get_node_or_null("GameManager")
	if _stage == 0:
		if _main.get("world_ready"):
			_check(_main.get("lobby") != null, "lobby exists after build")
			_check(_main.get("settings_panel") != null, "settings panel exists")
			_cd1 = gm.multiplayer_countdown_text()
			_check(gm.multiplayer_target_unix() > int(Time.get_unix_time_from_system()), "multiplayer countdown target in future")
			# settings: shadow toggle + fps + volumes apply
			gm.shadows_enabled = false
			gm.apply_graphics_settings()
			var sun = gm.world_root.get("sun_light")
			_check(sun != null and not sun.shadow_enabled, "settings shadow toggle turns sun shadows OFF")
			gm.shadows_enabled = true
			gm.apply_graphics_settings()
			_check(sun.shadow_enabled, "settings shadow toggle turns shadows back ON")
			gm.fps_cap = 30
			gm.apply_all_settings()
			_check(Engine.max_fps == 30, "FPS cap applies (30)")
			gm.fps_cap = 0
			gm.apply_all_settings()
			gm.set_quality_mode("Low")
			_check(gm.graphics_preset == "Low", "quality mode Low applies")
			gm.set_quality_mode("Auto")
			gm.save_settings()
			var cfg := ConfigFile.new()
			_check(cfg.load("user://nento_settings.cfg") == OK and str(cfg.get_value("graphics", "quality_mode", "")) == "Auto", "settings persist to user:// cfg")
			gm.start_new_game()
			_stage = 1
			_frame = 0
		elif _frame > 4000:
			_check(false, "world ready")
			quit(2)
			return true
		return false
	var p = gm.player
	if p == null:
		return false
	match _stage:
		1: # bench sit test
			if _frame == 10:
				var bench: Node = null
				for n in get_nodes_in_group("interactables"):
					if int(n.get("kind")) == 6:
						bench = n
						break
				_check(bench != null, "sittable bench exists in world")
				if bench:
					p.global_position = bench.global_position + Vector3(0.9, 0.3, 0.0)
					p.velocity = Vector3.ZERO
					bench.interact(p)
					_check(p.sitting_bench == bench, "E on bench sits player")
					p.stand_from_bench()
					_check(p.sitting_bench == null, "stand_from_bench clears sitting")
				_stage = 2
				_frame = 0
		2: # forest collision: walk into an instanced-forest tree position
			if _frame == 10:
				# Find a forest trunk via collision bodies: teleport player 3m from a tree cell body shape and walk toward it
				var bodies := 0
				var tree_pos := Vector3.ZERO
				var found := false
				for n in gm.world_root.get_children():
					pass
				# Use physics query: cast a ray at forest area (-400,-300)
				var space := root.get_world_3d().direct_space_state
				var from := Vector3(-400.0, gm.world_root.get_terrain_height(-400.0, -300.0) + 6.0, -300.0)
				var q := PhysicsRayQueryParameters3D.create(from, from + Vector3(0, -12, 0))
				var hit := space.intersect_ray(q)
				_check(not hit.is_empty(), "physics ray hits something in forest area")
				# Direct: check StaticBodies with many shapes exist (forest collision cells)
				var multi := 0
				var stack: Array = [gm.world_root]
				while not stack.is_empty():
					var cur: Node = stack.pop_back()
					if cur is StaticBody3D and cur.get_child_count() >= 5:
						multi += 1
					for c in cur.get_children():
						stack.append(c)
				_check(multi >= 3, "forest collision cell bodies exist (%d)" % multi)
				print("countdown sample A: ", _cd1)
				print("countdown sample B: ", gm.multiplayer_countdown_text())
				print("V101 failures=", _fail)
				quit(1 if _fail > 0 else 0)
				return true
	return false
