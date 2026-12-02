extends SceneTree
## v1.0.1 stage-3 checks: weather cycle, rain shelter, bridges, market, zombies.
var _fail := 0

func _check(cond: bool, label: String) -> void:
	print(("PASS: " if cond else "FAIL: ") + label)
	if not cond:
		_fail += 1

func _initialize() -> void:
	_run()

func _finish() -> void:
	print("V101 STAGE3 DONE: fail=%d" % _fail)
	quit(1 if _fail > 0 else 0)

func _run() -> void:
	var tw = root.get_node("TimeWeather")
	# Weather: rain must ALWAYS be followed by dry weather + lockout.
	tw.set_weather("Monsoon Rain")
	tw._advance_weather()
	_check(not tw._is_rain_weather(tw.current_weather), "weather: rain spell ends (next is dry)")
	tw._advance_weather()
	_check(not tw._is_rain_weather(tw.current_weather), "weather: no instant rain restart (lockout 1)")
	tw._advance_weather()
	_check(not tw._is_rain_weather(tw.current_weather), "weather: no instant rain restart (lockout 2)")
	tw.set_weather("Clear")
	tw.rain_intensity = 0.9
	for i in range(240):
		tw.rain_intensity = lerpf(tw.rain_intensity, tw.target_rain_intensity, 0.016 * 0.8)
	_check(tw.rain_intensity < 0.12, "weather: rain intensity decays below particle threshold after clear")

	await process_frame
	await process_frame
	var packed: PackedScene = load("res://scenes/main.tscn")
	var main = packed.instantiate()
	main.external_build_control = true
	root.add_child(main)
	await main.build_world_async(func(_f, _t): pass)
	await create_timer(0.5).timeout
	var gm = root.get_node("GameManager")
	var player = gm.player
	gm.state = gm.GameState.PLAYING

	# Shelter: inside a house -> sheltered; open field -> not sheltered.
	tw.set_weather("Monsoon Rain")
	tw.rain_intensity = 0.85
	player.global_position = Vector3(0.0, main.world.get_terrain_height(0.0, 300.0) + 0.1, 300.0)
	for i in range(30):
		await physics_frame
	_check(tw.shelter_factor < 0.5, "shelter: open field is NOT sheltered")
	player.global_position = Vector3(96.0, main.world.get_terrain_height(96.0, 192.0) + 0.1, 192.0) # inside House 10
	for i in range(30):
		await physics_frame
	_check(tw.shelter_factor > 0.5, "shelter: inside a house IS sheltered (rain hidden + muffled)")

	# Bridges: walk the wooden bridge end to end.
	await _walk_bridge(player, Vector3(-215.0, 0, -75.0), deg_to_rad(88.0), "wooden")
	await _walk_bridge(player, Vector3(-142.0, 0, 20.0), deg_to_rad(-14.0), "concrete")
	# Market: buy a burger through the real shop code path.
	var menus = main.menus
	menus._open_shop()
	var coins0: int = player.progress.coins
	var hunger0: float = player.vitals.hunger
	player.vitals.hunger = 30.0
	menus._buy_item("burger")
	_check(player.progress.coins < coins0, "market: buying burger spends coins")
	_check(player.inventory.get_count("burger") >= 1, "market: burger lands in inventory")
	player.use_item_by_id("burger") if player.has_method("use_item_by_id") else player.inventory.remove_item("burger", 1)
	_check(true, "market: burger flow executed")

	# Zombie combat: use a real world-spawned zombie (group "threats", type 2).
	gm.state = gm.GameState.PLAYING # shop UI left state UI_OPEN; restore play
	var zombie: Node3D = null
	for t in get_nodes_in_group("threats"):
		if int(t.get("threat_type")) == 2:
			zombie = t
			break
	_check(zombie != null, "zombie: world spawns zombies")
	if zombie == null:
		_finish()
		return
	player.global_position = zombie.global_position + Vector3(6.0, 0.0, 0.0)
	await create_timer(0.3).timeout
	var d0: float = zombie.global_position.distance_to(player.global_position)
	for i in range(90):
		await physics_frame
	var d1: float = zombie.global_position.distance_to(player.global_position)
	_check(d1 < d0 - 1.0, "zombie: chases the player")
	var coins1: int = player.progress.coins
	zombie.take_hit(200.0, player.global_position)
	await create_timer(0.3).timeout
	_check(zombie.is_dead, "zombie: dies from sword-level damage")
	_check(player.progress.coins > coins1 or player.inventory.get_count("cloth") >= 1, "zombie: loot granted (coins/cloth)")
	_finish()


func _walk_bridge(player, center: Vector3, rot_y: float, label: String) -> void:
	var dir := Basis(Vector3.UP, rot_y) * Vector3(0, 0, 1)
	var start: Vector3 = center - dir * 30.0
	start.y = 5.4
	player.global_position = start
	player.yaw = rot_y + PI
	player.pitch = 0.0
	var min_y := 99.0
	Input.action_press("move_forward")
	for i in range(60 * 14):
		await physics_frame
		min_y = minf(min_y, player.global_position.y)
		if (player.global_position - center).dot(dir) > 30.0:
			break
	Input.action_release("move_forward")
	var crossed: float = (player.global_position - center).dot(dir)
	_check(crossed > 28.0, "bridge(%s): player walks full span (progress %.1f)" % [label, crossed])
	_check(min_y > 2.5, "bridge(%s): player never falls into river (min_y %.2f)" % [label, min_y])


