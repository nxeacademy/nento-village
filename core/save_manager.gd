extends Node
## JSON persistence for player state, vitals, inventory, time/weather, and placed buildings.

const SAVE_PATH := "user://nento_village_save.json"


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game() -> bool:
	if not GameManager.player:
		return false
	var p := GameManager.player
	var inv_data: Dictionary = {}
	if p.has_method("export_save_data"):
		inv_data = p.export_save_data()

	var placed_buildings: Array = []
	if GameManager.world_root and GameManager.world_root.has_method("export_placed_buildings"):
		placed_buildings = GameManager.world_root.export_placed_buildings()

	var payload := {
		"version": 1,
		"day": TimeWeather.current_day,
		"hour": TimeWeather.current_hour,
		"weather": TimeWeather.current_weather,
		"quest_stage": GameManager.quest_stage,
		"player": inv_data,
		"buildings": placed_buildings,
	}

	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if not f:
		return false
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	EventBus.notification_pushed.emit("Game Saved", "info")
	return true


func load_game() -> bool:
	if not has_save():
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not f:
		return false
	var parsed = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return false

	TimeWeather.current_day = int(parsed.get("day", 1))
	TimeWeather.current_hour = float(parsed.get("hour", 7.75))
	TimeWeather.set_weather(str(parsed.get("weather", "Clear")))
	GameManager.quest_stage = int(parsed.get("quest_stage", 0))

	if GameManager.player and GameManager.player.has_method("import_save_data"):
		GameManager.player.import_save_data(parsed.get("player", {}))

	if GameManager.world_root and GameManager.world_root.has_method("import_placed_buildings"):
		GameManager.world_root.import_placed_buildings(parsed.get("buildings", []))

	GameManager.resume_loaded_game()
	EventBus.notification_pushed.emit("Save Loaded (Day %d)" % TimeWeather.current_day, "info")
	return true
