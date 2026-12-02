extends SceneTree
## Headless validation harness — NOT part of the game.
## Run: godot --headless --path . -s res://tools/validation_run.gd -- --part=a
var _frame := 0
var _stage := 0
var _main: Node = null
var _failures: Array[String] = []
var _part := "a"
var _saved_pos := Vector3.ZERO

func _check(cond: bool, label: String) -> void:
	if cond:
		print("VALIDATION PASS: ", label)
	else:
		_failures.append(label)
		print("VALIDATION FAIL: ", label)

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			_part = a.trim_prefix("--part=")
	var ps: PackedScene = load("res://scenes/main.tscn")
	_main = ps.instantiate()
	root.add_child(_main)

func _all_nodes() -> Array[Node]:
	var out: Array[Node] = []
	_collect(_main, out)
	return out

func _collect(n: Node, out: Array[Node]) -> void:
	out.append(n)
	for c in n.get_children():
		_collect(c, out)

func _process(_delta: float) -> bool:
	_frame += 1
	var gm = root.get_node_or_null("GameManager")
	var p = gm.player if gm else null
	if _part == "a":
		return _part_a(gm, p)
	if _part == "a2":
		return _part_a2(gm, p)
	return _part_b(gm, p)

func _part_a(gm, p) -> bool:
	match _stage:
		0:
			if _frame > 60:
				_check(p != null, "A: player exists after boot")
				gm.start_new_game()
				_stage = 1
				_frame = 0
		1:
			if _frame == 20:
				Input.action_press("move_forward")
			if _frame > 200:
				Input.action_release("move_forward")
				_check(p.is_on_floor(), "A: player on floor after spawn settle+walk")
				_check(p.global_position.y > 2.0 and p.global_position.y < 8.0, "A: player y sane at spawn (%.2f)" % p.global_position.y)
				# --- EATING ---
				p.inventory.slots[0] = {"id": "cooked_fish", "count": 1}
				p.inventory.select_hotbar(0)
				p.vitals.hunger = 40.0
				p._perform_primary_action()
				_check(p.vitals.hunger > 60.0, "A: eating cooked fish restores hunger (%.1f)" % p.vitals.hunger)
				_check(p.inventory.get_count("cooked_fish") == 0, "A: eating consumes the item")
				_stage = 2
				_frame = 0
		2:
			# --- FARMING ---
			var plot: Node = null
			for n in _all_nodes():
				if n.get("kind") != null and int(n.get("kind")) == 5 and n.has_method("setup_farm_plot"):
					plot = n
					break
			_check(plot != null, "A: farm plot exists in world")
			if plot:
				p.inventory.add_item("paddy_rice", 2)
				var before: int = p.inventory.get_count("paddy_rice")
				plot.interact(p)
				_check(int(plot.get("farm_state")) == 1, "A: planting sets farm_state=growing")
				_check(p.inventory.get_count("paddy_rice") == before - 1, "A: planting consumes 1 rice seed")
				plot.set("farm_grow_timer", 0.05)
				_stage = 3
				_frame = 0
			else:
				_stage = 4
				_frame = 0
		3:
			if _frame > 30:
				var plot: Node = null
				for n in _all_nodes():
					if n.get("kind") != null and int(n.get("kind")) == 5 and n.has_method("setup_farm_plot"):
						plot = n
						break
				_check(int(plot.get("farm_state")) == 2, "A: crop ripens to ready")
				var before: int = p.inventory.get_count("paddy_rice")
				plot.interact(p)
				_check(int(plot.get("farm_state")) == 0, "A: harvest resets plot to empty")
				_check(p.inventory.get_count("paddy_rice") >= before + 3, "A: harvest yields >=3 rice (got %d)" % (p.inventory.get_count("paddy_rice") - before))
				_stage = 4
				_frame = 0
		4:
			# --- FISHING --- teleport to pond shore, face pond centre, equip rod
			if _frame == 5:
				var th: float = gm.world_root.get_terrain_height(111.0, 225.0)
				p.global_position = Vector3(111.0, th + 0.3, 225.0)
				p.velocity = Vector3.ZERO
				p.yaw = -PI / 2.0
				p.pitch = -0.5
				p.inventory.add_item("fishing_rod", 1)
				p.inventory.slots[0] = {"id": "fishing_rod", "count": 1}
				p.inventory.select_hotbar(0)
			if _frame > 40:
				var fish_before: int = p.inventory.get_count("raw_fish")
				p._action_cooldown = 0.0
				p._perform_primary_action()
				_check(p.inventory.get_count("raw_fish") == fish_before + 1, "A: fishing at pond catches raw fish")
				_stage = 5
				_frame = 0
		5:
			# --- CYCLING ---
			if _frame == 5:
				var cyc: Node = null
				for n in _all_nodes():
					if n.is_in_group("cycles"):
						cyc = n
						break
				_check(cyc != null, "A: cycle exists in world")
				if cyc:
					p.global_position = cyc.global_position + Vector3(1.0, 0.5, 0.0)
					p.mount_cycle(cyc)
					_check(p.current_cycle == cyc, "A: mount_cycle attaches rider")
					_saved_pos = cyc.global_position
			if _frame == 30:
				Input.action_press("move_forward")
			if _frame > 200:
				Input.action_release("move_forward")
				if p.current_cycle:
					var dist: float = Vector2(p.current_cycle.global_position.x - _saved_pos.x, p.current_cycle.global_position.z - _saved_pos.z).length()
					print("VALIDATION INFO: cycle moved ", dist)
					_check(dist > 1.5, "A: cycle moves with pedal input (%.2f m)" % dist)
					p.dismount_cycle()
					_check(p.current_cycle == null, "A: dismount works")
				_stage = 6
				_frame = 0
		6:
			if _frame > 30:
				# --- BUILDING ---
				p.inventory.add_item("firewood", 5)
				p.inventory.add_item("stone", 5)
				var wr = gm.world_root
				var before: int = wr.placed_records.size() if "placed_records" in wr else -1
				p.toggle_build_mode(true)
				p._place_building()
				var after: int = wr.placed_records.size() if "placed_records" in wr else -1
				_check(before >= 0 and after == before + 1, "A: building placement records a structure (%d->%d)" % [before, after])
				print("VALIDATION RESULT A: failures=", _failures.size(), " ", _failures)
				return true
	return false

func _part_b(gm, p) -> bool:
	match _stage:
		0:
			if _frame > 60:
				gm.start_new_game()
				_stage = 1
				_frame = 0
		1:
			if _frame > 60:
				p.inventory.add_item("bamboo", 3)
				var sm = root.get_node_or_null("SaveManager")
				_check(sm.save_game(), "B: save_game returns true")
				_check(sm.has_save(), "B: has_save after save")
				p.inventory.add_item("bamboo", 5)
				_check(sm.load_game(), "B: load_game returns true")
				_check(p.inventory.get_count("bamboo") == 3, "B: inventory restored by load (bamboo==%d)" % p.inventory.get_count("bamboo"))
				_stage = 2
				_frame = 0
		2:
			if _frame > 20:
				gm.toggle_pause()
				_check(gm.state == gm.GameState.PAUSED and paused, "B: pause engages")
				gm.toggle_pause()
				_check(gm.state == gm.GameState.PLAYING and not paused, "B: pause resumes")
				p.vitals.apply_damage(9999.0, "Validation")
				_check(gm.state == gm.GameState.DEAD, "B: death state on lethal damage")
				gm.respawn_player()
				_check(gm.state == gm.GameState.PLAYING, "B: respawn returns to PLAYING")
				_check(p.vitals.health > 0.0, "B: respawn restores health")
				_stage = 3
				_frame = 0
		3:
			if _frame > 150:
				_check(p.is_on_floor(), "B: player grounded after respawn")
				# corrupt-save robustness: write garbage, load must fail gracefully (return false, no crash)
				var f := FileAccess.open("user://nento_village_save.json", FileAccess.WRITE)
				f.store_string("{not json")
				f.close()
				var sm = root.get_node_or_null("SaveManager")
				_check(sm.load_game() == false, "B: corrupt save rejected gracefully")
				print("VALIDATION RESULT B: failures=", _failures.size(), " ", _failures)
				return true
	return false

func _part_a2(gm, p) -> bool:
	match _stage:
		0:
			if _frame > 60:
				gm.start_new_game()
				_stage = 1
				_frame = 0
		1:
			# farming full cycle in one stage
			if _frame > 30:
				var plot: Node = null
				for n in _all_nodes():
					if n.get("kind") != null and int(n.get("kind")) == 5 and n.has_method("setup_farm_plot"):
						plot = n
						break
				p.inventory.add_item("paddy_rice", 1)
				plot.interact(p)
				plot.set("farm_grow_timer", 0.05)
				_stage = 2
				_frame = 0
		2:
			if _frame > 20:
				var plot: Node = null
				for n in _all_nodes():
					if n.get("kind") != null and int(n.get("kind")) == 5 and n.has_method("setup_farm_plot"):
						plot = n
						break
				_check(int(plot.get("farm_state")) == 2, "A2: crop ripens")
				var before: int = p.inventory.get_count("paddy_rice")
				plot.interact(p)
				_check(p.inventory.get_count("paddy_rice") >= before + 3, "A2: harvest yields >=3 rice")
				_stage = 3
				_frame = 0
		3:
			if _frame == 5:
				var th: float = gm.world_root.get_terrain_height(111.0, 225.0)
				p.global_position = Vector3(111.0, th + 0.3, 225.0)
				p.velocity = Vector3.ZERO
				p.yaw = -PI / 2.0
				p.pitch = -0.5
				p.inventory.add_item("fishing_rod", 1)
				p.inventory.slots[0] = {"id": "fishing_rod", "count": 1}
				p.inventory.select_hotbar(0)
			if _frame > 40:
				var fb: int = p.inventory.get_count("raw_fish")
				p._action_cooldown = 0.0
				p._perform_primary_action()
				_check(p.inventory.get_count("raw_fish") == fb + 1, "A2: fishing catches raw fish")
				_stage = 4
				_frame = 0
		4:
			if _frame == 5:
				var cyc: Node = null
				for n in _all_nodes():
					if n.is_in_group("cycles"):
						cyc = n
						break
				_check(cyc != null, "A2: cycle exists")
				if cyc:
					p.global_position = cyc.global_position + Vector3(1.0, 0.5, 0.0)
					p.mount_cycle(cyc)
					_saved_pos = cyc.global_position
			if _frame == 25:
				Input.action_press("move_forward")
			if _frame > 160:
				Input.action_release("move_forward")
				if p.current_cycle:
					var dist: float = Vector2(p.current_cycle.global_position.x - _saved_pos.x, p.current_cycle.global_position.z - _saved_pos.z).length()
					_check(dist > 1.5, "A2: cycle moves (%.2f m)" % dist)
					p.dismount_cycle()
					_check(p.current_cycle == null, "A2: dismount works")
				_stage = 5
				_frame = 0
		5:
			if _frame > 20:
				p.inventory.add_item("firewood", 5)
				p.inventory.add_item("stone", 5)
				var wr = gm.world_root
				var before: int = wr.placed_records.size()
				p.toggle_build_mode(true)
				p._place_building()
				_check(wr.placed_records.size() == before + 1, "A2: building placed")
				print("VALIDATION RESULT A2: failures=", _failures.size(), " ", _failures)
				return true
	return false
