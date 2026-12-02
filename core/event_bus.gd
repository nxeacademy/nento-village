extends Node
## Global decoupled signal bus for NentoVillage Survival.

signal vitals_changed(vitals: Dictionary)
signal inventory_changed
signal hotbar_selection_changed(slot_index: int)
signal equipped_item_changed(item_id: String)

signal time_changed(hour: float, day: int)
signal weather_changed(weather_name: String, rain_intensity: float, wind_strength: float)
signal region_changed(region_name: String, subtitle: String)

signal interaction_prompt_changed(prompt: String, sub_prompt: String, visible: bool)
signal notification_pushed(message: String, kind: String)

signal dialogue_requested(npc_id: String, npc_name: String, lines: Array, options: Array)
signal dialogue_closed
signal quest_updated(quest_id: String, title: String, objective: String, completed: bool)

signal build_mode_toggled(active: bool, build_id: String)
signal container_opened(container_name: String, container_node: Node)
signal player_died(reason: String)
signal game_started

signal progress_changed(level: int, xp: float, xp_to_next: float, coins: int, reputation: int)
signal level_up(level: int)
signal waypoint_changed(world_pos: Vector3, label: String)
signal shop_requested(title: String, stock: Array, sell_prices: Dictionary)
signal journal_toggled(open: bool)
signal npc_schedule_changed(npc_id: String, activity: String)
signal map_open_requested
signal graphics_preset_changed(preset_name: String)
signal settings_requested
signal sleep_fade_requested(duration: float, message: String)
