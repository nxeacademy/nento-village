extends Node
## Central registry of survival items, crafting recipes, and buildable structures.

var items: Dictionary = {}
var recipes: Array[Dictionary] = []
var buildables: Dictionary = {}
var shop_stock: Array[Dictionary] = []
var sell_prices: Dictionary = {}


func _ready() -> void:
	_register_items()
	_register_recipes()
	_register_buildables()
	_register_shop()


func _add_item(id: String, data: Dictionary) -> void:
	data["id"] = id
	if not data.has("max_stack"):
		data["max_stack"] = 20
	if not data.has("weight"):
		data["weight"] = 0.3
	if not data.has("color"):
		data["color"] = Color(0.65, 0.72, 0.68)
	items[id] = data


func _register_items() -> void:
	# Tools & Equipment
	_add_item("stone_axe", {
		"name": "Stone Axe",
		"category": "Tool",
		"description": "Chops bamboo and trees. Decent emergency melee defense.",
		"max_stack": 1, "weight": 1.4, "damage": 20.0, "chop_power": 25.0,
		"equip_type": "axe", "color": Color(0.62, 0.56, 0.48),
	})
	_add_item("iron_axe", {
		"name": "Iron Woodcutter Axe",
		"category": "Tool",
		"description": "Heavy forged axe salvaged from town hardware. Fast felling and high damage.",
		"max_stack": 1, "weight": 1.9, "damage": 34.0, "chop_power": 50.0,
		"equip_type": "axe", "color": Color(0.45, 0.52, 0.60),
	})
	_add_item("bamboo_spear", {
		"name": "Bamboo Spear",
		"category": "Weapon",
		"description": "Sharpened bamboo hunting spear for fending off wild boars and raiders.",
		"max_stack": 1, "weight": 1.1, "damage": 28.0, "chop_power": 8.0,
		"equip_type": "spear", "color": Color(0.55, 0.72, 0.34),
	})
	_add_item("iron_sword", {
		"name": "Iron Sword",
		"category": "Weapon",
		"description": "Forged iron sword. The best defence against zombies and raiders.",
		"max_stack": 1, "weight": 1.6, "damage": 38.0, "chop_power": 6.0,
		"equip_type": "sword", "color": Color(0.62, 0.68, 0.74),
	})
	_add_item("fishing_rod", {
		"name": "Bamboo Fishing Rod",
		"category": "Tool",
		"description": "Equip or keep in pack to catch fresh fish at the Village Pond or River.",
		"max_stack": 1, "weight": 0.9, "damage": 8.0, "chop_power": 0.0,
		"equip_type": "rod", "color": Color(0.72, 0.62, 0.35),
	})
	_add_item("torch", {
		"name": "Fire Torch",
		"category": "Light",
		"description": "Provides warm firelight at night and chases off chill.",
		"max_stack": 1, "weight": 0.7, "damage": 14.0, "chop_power": 2.0,
		"equip_type": "torch", "color": Color(0.95, 0.56, 0.18),
	})
	_add_item("flashlight", {
		"name": "LED Flashlight",
		"category": "Light",
		"description": "Long-range directional beam. Press [F] anytime when owned.",
		"max_stack": 1, "weight": 0.5, "damage": 6.0, "chop_power": 0.0,
		"equip_type": "flashlight", "color": Color(0.85, 0.92, 1.0),
	})

	# Raw Survival Resources
	_add_item("bamboo", {
		"name": "Bamboo Stalk",
		"category": "Resource",
		"description": "Versatile rural timber from Our Village's Bamboo Grove.",
		"max_stack": 25, "weight": 0.7, "color": Color(0.42, 0.68, 0.28),
	})
	_add_item("wood_log", {
		"name": "Hardwood Log",
		"category": "Resource",
		"description": "Dense timber felled from valley and forest trees.",
		"max_stack": 15, "weight": 1.5, "color": Color(0.52, 0.36, 0.22),
	})
	_add_item("firewood", {
		"name": "Split Firewood",
		"category": "Resource",
		"description": "Dry fuel used to build and refuel campfires.",
		"max_stack": 30, "weight": 0.5, "color": Color(0.65, 0.45, 0.26),
	})
	_add_item("stone", {
		"name": "River Stone",
		"category": "Resource",
		"description": "Solid stone for axes, spearheads, and campfire rings.",
		"max_stack": 25, "weight": 0.8, "color": Color(0.55, 0.57, 0.60),
	})
	_add_item("plant_fiber", {
		"name": "Plant Fiber",
		"category": "Resource",
		"description": "Tough grass and palm fibers twisted into rope.",
		"max_stack": 40, "weight": 0.1, "color": Color(0.58, 0.74, 0.38),
	})
	_add_item("rope", {
		"name": "Twisted Rope",
		"category": "Resource",
		"description": "Essential lashing for tools, shelters, and fishing rods.",
		"max_stack": 20, "weight": 0.25, "color": Color(0.76, 0.64, 0.42),
	})
	_add_item("scrap_metal", {
		"name": "Scrap Metal",
		"category": "Resource",
		"description": "Salvaged steel from the Valley Town Warehouse Depot.",
		"max_stack": 20, "weight": 1.1, "color": Color(0.52, 0.56, 0.62),
	})
	_add_item("nails", {
		"name": "Box of Nails",
		"category": "Resource",
		"description": "Hardware fasteners for sturdy carpentry and iron tools.",
		"max_stack": 40, "weight": 0.08, "color": Color(0.70, 0.72, 0.76),
	})
	_add_item("cloth", {
		"name": "Woven Cloth",
		"category": "Resource",
		"description": "Clean fabric scraps from Market stalls and houses.",
		"max_stack": 25, "weight": 0.15, "color": Color(0.84, 0.80, 0.72),
	})
	_add_item("wild_herb", {
		"name": "Wild Medicinal Herb",
		"category": "Resource",
		"description": "Aromatic tulsi & ginger root used in tea and poultices.",
		"max_stack": 20, "weight": 0.1, "color": Color(0.32, 0.74, 0.42),
	})
	_add_item("paddy_rice", {
		"name": "Harvested Rice",
		"category": "Resource",
		"description": "Fresh grain from the village paddy fields. Needs cooking with water.",
		"max_stack": 30, "weight": 0.25, "color": Color(0.86, 0.82, 0.55),
	})
	_add_item("radio_part", {
		"name": "Relay Radio Transceiver",
		"category": "Quest",
		"description": "Long-range communications unit salvaged from the Warehouse Depot.",
		"max_stack": 3, "weight": 1.8, "color": Color(0.28, 0.75, 0.88),
	})

	# Consumables: Food, Water & Meds
	_add_item("coconut", {
		"name": "Green Coconut",
		"category": "Consumable",
		"description": "Refreshing natural hydration and light nourishment.",
		"max_stack": 10, "weight": 0.9, "hunger": 15.0, "thirst": 30.0,
		"color": Color(0.45, 0.74, 0.25),
	})
	_add_item("raw_fish", {
		"name": "Raw Pond Fish",
		"category": "Consumable",
		"description": "Fresh catch. Cook over a campfire before eating to avoid sickness.",
		"max_stack": 10, "weight": 0.6, "hunger": 12.0, "sickness": 22.0,
		"color": Color(0.54, 0.68, 0.78),
	})
	_add_item("cooked_fish", {
		"name": "Grilled Fish",
		"category": "Consumable",
		"description": "Char-grilled river fish. Safe, filling, and warming.",
		"max_stack": 10, "weight": 0.5, "hunger": 40.0, "warmth": 8.0, "health": 6.0,
		"color": Color(0.88, 0.62, 0.34),
	})
	_add_item("raw_meat", {
		"name": "Raw Game Meat",
		"category": "Consumable",
		"description": "Raw meat from hunted wildlife. Must be cooked over fire.",
		"max_stack": 10, "weight": 0.8, "hunger": 14.0, "sickness": 30.0,
		"color": Color(0.75, 0.28, 0.28),
	})
	_add_item("cooked_meat", {
		"name": "Roasted Meat",
		"category": "Consumable",
		"description": "Hearty protein meal restoring major hunger and health.",
		"max_stack": 10, "weight": 0.6, "hunger": 52.0, "health": 12.0, "warmth": 10.0,
		"color": Color(0.68, 0.36, 0.22),
	})
	_add_item("cooked_rice", {
		"name": "Steamed Village Rice",
		"category": "Consumable",
		"description": "Warm paddy rice dish restoring hunger and stamina.",
		"max_stack": 10, "weight": 0.4, "hunger": 44.0, "stamina": 25.0, "warmth": 8.0,
		"color": Color(0.95, 0.94, 0.86),
	})
	_add_item("burger", {
		"name": "Village Burger",
		"category": "Consumable",
		"description": "Fresh burger from the market food stall. Boss's favourite.",
		"max_stack": 10, "weight": 0.4, "hunger": 55.0, "health": 8.0, "stamina": 15.0,
		"color": Color(0.85, 0.58, 0.30),
	})
	_add_item("canned_food", {
		"name": "Preserved Ration Can",
		"category": "Consumable",
		"description": "Sealed town market rations. Never spoils.",
		"max_stack": 10, "weight": 0.5, "hunger": 48.0, "thirst": 10.0,
		"color": Color(0.78, 0.42, 0.32),
	})
	_add_item("dirty_water", {
		"name": "Untreated Pond Water",
		"category": "Consumable",
		"description": "Hydrates in emergencies, but risks waterborne sickness unless boiled.",
		"max_stack": 8, "weight": 0.6, "thirst": 32.0, "sickness": 28.0,
		"color": Color(0.45, 0.58, 0.42),
	})
	_add_item("boiled_water", {
		"name": "Boiled Clean Water",
		"category": "Consumable",
		"description": "Purified drinking water. Safe hydration with zero risk.",
		"max_stack": 10, "weight": 0.6, "thirst": 52.0,
		"color": Color(0.42, 0.78, 0.95),
	})
	_add_item("ginger_tea", {
		"name": "Hot Village Tea",
		"category": "Consumable",
		"description": "Spiced milk & ginger tea. Warms the body and restores stamina rapidly.",
		"max_stack": 8, "weight": 0.4, "thirst": 35.0, "warmth": 32.0, "stamina": 45.0, "health": 8.0,
		"color": Color(0.84, 0.58, 0.32),
	})
	_add_item("bandage", {
		"name": "Cloth Bandage",
		"category": "Medical",
		"description": "Stops bleeding and heals minor wounds.",
		"max_stack": 12, "weight": 0.15, "health": 30.0,
		"color": Color(0.94, 0.94, 0.92),
	})
	_add_item("herbal_poultice", {
		"name": "Herbal Remedy",
		"category": "Medical",
		"description": "Treats wounds and clears stomach sickness from dirty water.",
		"max_stack": 10, "weight": 0.2, "health": 38.0, "sickness": -50.0,
		"color": Color(0.35, 0.80, 0.45),
	})


func _register_recipes() -> void:
	recipes = [
		{
			"id": "r_rope", "result": "rope", "amount": 1, "needs_fire": false,
			"ingredients": {"plant_fiber": 3},
		},
		{
			"id": "r_firewood_bamboo", "result": "firewood", "amount": 2, "needs_fire": false,
			"ingredients": {"bamboo": 2},
		},
		{
			"id": "r_firewood_log", "result": "firewood", "amount": 4, "needs_fire": false,
			"ingredients": {"wood_log": 1},
		},
		{
			"id": "r_stone_axe", "result": "stone_axe", "amount": 1, "needs_fire": false,
			"ingredients": {"bamboo": 2, "stone": 2, "rope": 1},
		},
		{
			"id": "r_iron_axe", "result": "iron_axe", "amount": 1, "needs_fire": false,
			"ingredients": {"wood_log": 1, "scrap_metal": 3, "nails": 4, "rope": 1},
		},
		{
			"id": "r_bamboo_spear", "result": "bamboo_spear", "amount": 1, "needs_fire": false,
			"ingredients": {"bamboo": 3, "stone": 1, "rope": 1},
		},
		{
			"id": "r_iron_sword", "result": "iron_sword", "amount": 1, "needs_fire": true,
			"ingredients": {"scrap_metal": 4, "wood_log": 1, "rope": 1},
		},
		{
			"id": "r_fishing_rod", "result": "fishing_rod", "amount": 1, "needs_fire": false,
			"ingredients": {"bamboo": 2, "rope": 2},
		},
		{
			"id": "r_torch", "result": "torch", "amount": 1, "needs_fire": false,
			"ingredients": {"bamboo": 1, "firewood": 1, "cloth": 1},
		},
		{
			"id": "r_bandage", "result": "bandage", "amount": 1, "needs_fire": false,
			"ingredients": {"cloth": 2},
		},
		{
			"id": "r_herbal_poultice", "result": "herbal_poultice", "amount": 1, "needs_fire": false,
			"ingredients": {"wild_herb": 2, "cloth": 1},
		},
		{
			"id": "r_boiled_water", "result": "boiled_water", "amount": 1, "needs_fire": true,
			"ingredients": {"dirty_water": 1},
		},
		{
			"id": "r_cooked_fish", "result": "cooked_fish", "amount": 1, "needs_fire": true,
			"ingredients": {"raw_fish": 1},
		},
		{
			"id": "r_cooked_meat", "result": "cooked_meat", "amount": 1, "needs_fire": true,
			"ingredients": {"raw_meat": 1},
		},
		{
			"id": "r_cooked_rice", "result": "cooked_rice", "amount": 1, "needs_fire": true,
			"ingredients": {"paddy_rice": 2, "boiled_water": 1},
		},
		{
			"id": "r_ginger_tea", "result": "ginger_tea", "amount": 1, "needs_fire": true,
			"ingredients": {"wild_herb": 1, "boiled_water": 1},
		},
	]


func _register_buildables() -> void:
	buildables = {
		"campfire": {
			"id": "campfire",
			"name": "Campfire Hearth",
			"description": "Boils dirty water, cooks fish/meat, dries rain wetness, and warms nights.",
			"cost": {"firewood": 3, "stone": 4},
			"size": Vector3(1.4, 0.6, 1.4),
		},
		"storage_chest": {
			"id": "storage_chest",
			"name": "Storage Chest",
			"description": "Wooden supply chest to stash heavy resources at your base.",
			"cost": {"wood_log": 2, "bamboo": 3, "nails": 2},
			"size": Vector3(1.2, 0.8, 0.8),
		},
		"rain_catcher": {
			"id": "rain_catcher",
			"name": "Rainwater Catcher",
			"description": "Collects clean boiled-grade drinking water automatically during rain.",
			"cost": {"bamboo": 5, "cloth": 2, "rope": 2},
			"size": Vector3(1.5, 1.8, 1.5),
		},
		"bamboo_wall": {
			"id": "bamboo_wall",
			"name": "Bamboo Palisade Wall",
			"description": "Defensive perimeter wall against wildlife and hostile raiders.",
			"cost": {"bamboo": 6, "rope": 2},
			"size": Vector3(3.2, 2.4, 0.4),
		},
		"timber_shelter": {
			"id": "timber_shelter",
			"name": "Survival Lean-To Shelter",
			"description": "Roofed bamboo-and-timber shelter protecting from monsoon rain and allowing sleep.",
			"cost": {"wood_log": 3, "bamboo": 6, "rope": 3},
			"size": Vector3(3.4, 2.6, 3.0),
		},
	}


func get_item(id: String) -> Dictionary:
	return items.get(id, {})


func get_item_name(id: String) -> String:
	var data := get_item(id)
	return data.get("name", id)


func _register_shop() -> void:
	shop_stock = [
		{"id": "canned_food", "price": 55, "stock": 5},
		{"id": "cooked_fish", "price": 65, "stock": 4},
		{"id": "cooked_rice", "price": 45, "stock": 5},
		{"id": "burger", "price": 80, "stock": 6},
		{"id": "boiled_water", "price": 25, "stock": 6},
		{"id": "bandage", "price": 85, "stock": 3},
		{"id": "cloth", "price": 35, "stock": 6},
		{"id": "nails", "price": 22, "stock": 8},
		{"id": "rope", "price": 45, "stock": 4},
		{"id": "ginger_tea", "price": 40, "stock": 3},
		{"id": "flashlight", "price": 280, "stock": 1},
		{"id": "iron_axe", "price": 460, "stock": 1},
		{"id": "iron_sword", "price": 380, "stock": 1},
		{"id": "radio_part", "price": 900, "stock": 0},
	]
	sell_prices = {
		"bamboo": 12,
		"wood_log": 28,
		"stone": 8,
		"scrap_metal": 36,
		"paddy_rice": 10,
		"raw_fish": 18,
		"coconut": 14,
		"wild_herb": 16,
		"cloth": 18,
		"rope": 26,
	}

