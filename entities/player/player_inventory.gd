extends Node
## Grid/slot survival inventory with hotbar, crafting execution, and weight calculation.

const MAX_SLOTS := 24
const HOTBAR_SLOTS := 8
const MAX_CARRY_WEIGHT := 38.0

var slots: Array[Dictionary] = []
var selected_hotbar: int = 0


func _ready() -> void:
	slots.clear()
	for i in range(MAX_SLOTS):
		slots.append({"id": "", "count": 0})
	reset_starter_gear()


func reset_starter_gear() -> void:
	for i in range(MAX_SLOTS):
		slots[i] = {"id": "", "count": 0}
	add_item("flashlight", 1)
	add_item("bandage", 2)
	add_item("boiled_water", 1)
	add_item("coconut", 1)
	selected_hotbar = 0
	EventBus.inventory_changed.emit()
	EventBus.hotbar_selection_changed.emit(selected_hotbar)
	EventBus.equipped_item_changed.emit(get_equipped_id())


func get_total_weight() -> float:
	var w := 0.0
	for s in slots:
		if s["id"] != "" and s["count"] > 0:
			var item := ItemDatabase.get_item(s["id"])
			w += float(item.get("weight", 0.3)) * float(s["count"])
	return w


func get_max_weight() -> float:
	var bonus := 0.0
	if GameManager.player and GameManager.player.get("progress") != null:
		bonus = float(GameManager.player.progress.level - 1) * 2.5
	return MAX_CARRY_WEIGHT + bonus


func get_count(item_id: String) -> int:
	var total := 0
	for s in slots:
		if s["id"] == item_id:
			total += int(s["count"])
	return total


func add_item(item_id: String, count: int = 1) -> int:
	var item := ItemDatabase.get_item(item_id)
	if item.is_empty() or count <= 0:
		return count
	var max_stack := int(item.get("max_stack", 20))
	var remaining := count

	# Stack onto existing slots first
	for s in slots:
		if s["id"] == item_id and s["count"] < max_stack:
			var space := max_stack - int(s["count"])
			var add_amt := mini(space, remaining)
			s["count"] += add_amt
			remaining -= add_amt
			if remaining == 0:
				break

	# Fill empty slots
	if remaining > 0:
		for s in slots:
			if s["id"] == "" or s["count"] <= 0:
				var add_amt := mini(max_stack, remaining)
				s["id"] = item_id
				s["count"] = add_amt
				remaining -= add_amt
				if remaining == 0:
					break

	EventBus.inventory_changed.emit()
	EventBus.equipped_item_changed.emit(get_equipped_id())
	return remaining


func remove_item(item_id: String, count: int = 1) -> bool:
	if get_count(item_id) < count:
		return false
	var remaining := count
	for i in range(slots.size() - 1, -1, -1):
		if slots[i]["id"] == item_id:
			var take := mini(int(slots[i]["count"]), remaining)
			slots[i]["count"] -= take
			remaining -= take
			if slots[i]["count"] <= 0:
				slots[i] = {"id": "", "count": 0}
			if remaining == 0:
				break
	EventBus.inventory_changed.emit()
	EventBus.equipped_item_changed.emit(get_equipped_id())
	return true


func has_requirements(reqs: Dictionary) -> bool:
	for req_id in reqs.keys():
		if get_count(str(req_id)) < int(reqs[req_id]):
			return false
	return true


func consume_requirements(reqs: Dictionary) -> bool:
	if not has_requirements(reqs):
		return false
	for req_id in reqs.keys():
		remove_item(str(req_id), int(reqs[req_id]))
	return true


func craft_recipe(recipe: Dictionary, near_fire: bool) -> bool:
	if recipe.get("needs_fire", false) and not near_fire:
		EventBus.notification_pushed.emit("Requires a lit Campfire nearby!", "warn")
		return false
	var reqs: Dictionary = recipe.get("ingredients", {})
	if not consume_requirements(reqs):
		EventBus.notification_pushed.emit("Missing ingredients!", "warn")
		return false
	var result_id: String = recipe["result"]
	var amt := int(recipe.get("amount", 1))
	add_item(result_id, amt)
	AudioManager.play_ui("craft_done", -5.0)
	EventBus.notification_pushed.emit("Crafted %s x%d" % [ItemDatabase.get_item_name(result_id), amt], "craft")
	var player := GameManager.player
	if player and player.get("progress") != null:
		player.progress.record_stat("items_crafted", amt)
		player.progress.add_skill_xp("survival", 10.0)
		player.progress.add_skill_xp("woodcraft", 6.0)
		player.progress.add_xp(12.0 * float(amt))
	return true


func select_hotbar(idx: int) -> void:
	selected_hotbar = clampi(idx, 0, HOTBAR_SLOTS - 1)
	EventBus.hotbar_selection_changed.emit(selected_hotbar)
	EventBus.equipped_item_changed.emit(get_equipped_id())


func get_equipped_id() -> String:
	return slots[selected_hotbar]["id"]


func consume_slot(slot_idx: int) -> String:
	if slot_idx < 0 or slot_idx >= slots.size():
		return ""
	var item_id: String = slots[slot_idx]["id"]
	if item_id == "":
		return ""
	slots[slot_idx]["count"] -= 1
	if slots[slot_idx]["count"] <= 0:
		slots[slot_idx] = {"id": "", "count": 0}
	EventBus.inventory_changed.emit()
	EventBus.equipped_item_changed.emit(get_equipped_id())
	return item_id


func swap_slots(a: int, b: int) -> void:
	if a < 0 or b < 0 or a >= slots.size() or b >= slots.size() or a == b:
		return
	var tmp := slots[a].duplicate()
	slots[a] = slots[b].duplicate()
	slots[b] = tmp
	EventBus.inventory_changed.emit()
	EventBus.equipped_item_changed.emit(get_equipped_id())


func sort_slots() -> void:
	# Keep the first eight hotbar slots stable; sort backpack slots by category then name.
	var order := {"Tool": 0, "Weapon": 1, "Light": 2, "Consumable": 3, "Medical": 4, "Quest": 5, "Resource": 6}
	var tail: Array = []
	for i in range(HOTBAR_SLOTS, slots.size()):
		tail.append(slots[i])
	tail.sort_custom(func(a, b):
		var ia := ItemDatabase.get_item(str(a["id"])) if a["id"] != "" else {}
		var ib := ItemDatabase.get_item(str(b["id"])) if b["id"] != "" else {}
		if ia.is_empty() and ib.is_empty():
			return false
		if ia.is_empty():
			return false
		if ib.is_empty():
			return true
		var ca := int(order.get(str(ia.get("category", "Resource")), 6))
		var cb := int(order.get(str(ib.get("category", "Resource")), 6))
		if ca != cb:
			return ca < cb
		return str(ia.get("name", "")) < str(ib.get("name", ""))
	)
	for i in range(tail.size()):
		slots[HOTBAR_SLOTS + i] = tail[i]
	EventBus.inventory_changed.emit()


func export_data() -> Array:
	return slots.duplicate(true)


func import_data(data: Array) -> void:
	for i in range(mini(MAX_SLOTS, data.size())):
		if data[i] is Dictionary:
			slots[i] = {"id": str(data[i].get("id", "")), "count": int(data[i].get("count", 0))}
	EventBus.inventory_changed.emit()
	EventBus.equipped_item_changed.emit(get_equipped_id())
