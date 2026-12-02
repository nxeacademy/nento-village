extends Node
## Character progression: level/XP, coins, reputation, skills, errands, and lifetime stats.

const XP_BASE := 120.0
const XP_GROWTH := 85.0
const SKILL_XP_PER_LEVEL := 120.0

## Village errands are real contracts: available -> active -> done.
## Keeping the definitions here means dialogue, journal, map and save data all agree.
const ERRAND_DEFS := {
	"farida_rice": {
		"title": "A Full Rice Pot",
		"giver": "Farida",
		"npc_id": "villager_1",
		"item": "paddy_rice",
		"count": 3,
		"coins": 80,
		"xp": 55.0,
		"reputation": 1,
		"brief": "Farida's paddy sacks split in the storm. Bring her 3 Paddy Rice from the western terraces.",
	},
	"nabil_bamboo": {
		"title": "Bamboo for the Roof",
		"giver": "Nabil",
		"npc_id": "villager_2",
		"item": "bamboo",
		"count": 4,
		"coins": 70,
		"xp": 50.0,
		"reputation": 1,
		"brief": "Nabil is re-lashing the bamboo cutter's roof. He needs 4 Bamboo Stalks from the grove.",
	},
	"salim_fish": {
		"title": "The Evening Catch",
		"giver": "Salim",
		"npc_id": "villager_3",
		"item": "raw_fish",
		"count": 2,
		"coins": 90,
		"xp": 60.0,
		"reputation": 1,
		"brief": "Salim promised the tea stall a fresh catch. Deliver 2 Raw Fish to the pond pier.",
	},
}

var level: int = 1
var xp: float = 0.0
var coins: int = 1000
var reputation: int = 0

var skills: Dictionary = {
	"foraging": 1,
	"woodcraft": 1,
	"survival": 1,
}
var skill_xp: Dictionary = {
	"foraging": 0.0,
	"woodcraft": 0.0,
	"survival": 0.0,
}

var stats: Dictionary = {
	"days_survived": 1,
	"items_gathered": 0,
	"items_crafted": 0,
	"threats_defeated": 0,
	"quests_completed": 0,
	"distance_walked": 0.0,
	"discoveries": 0,
}

var errands: Dictionary = {
	"farida_rice": "available",
	"salim_fish": "available",
	"nabil_bamboo": "available",
}

var discovered_regions: Dictionary = {}

var _last_position: Vector3 = Vector3.ZERO
var _distance_accum: float = 0.0


func _ready() -> void:
	var parent := get_parent() as Node3D
	_last_position = parent.global_position if parent else Vector3.ZERO
	_emit()


func _process(delta: float) -> void:
	# Track walking distance for the journal without adding per-frame signal noise.
	var parent := get_parent() as Node3D
	if not parent:
		return
	_distance_accum += parent.global_position.distance_to(_last_position)
	_last_position = parent.global_position
	if _distance_accum >= 10.0:
		stats["distance_walked"] = float(stats["distance_walked"]) + _distance_accum
		_distance_accum = 0.0


func xp_to_next() -> float:
	return XP_BASE + float(level - 1) * XP_GROWTH


func add_xp(amount: float, reason: String = "") -> void:
	if amount <= 0.0:
		return
	xp += amount
	var leveled := false
	while xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		leveled = true
		add_coins(35 + level * 5, false)
		add_reputation(1, false)
		EventBus.notification_pushed.emit("Level %d reached! +%d coins, +1 reputation." % [level, 35 + level * 5], "quest")
		EventBus.level_up.emit(level)
	if leveled:
		AudioManager.play_ui("craft_done", -4.0)
	_emit()
	if reason != "":
		EventBus.notification_pushed.emit("+%d XP — %s" % [int(round(amount)), reason], "info")


func add_skill_xp(skill: String, amount: float) -> void:
	if not skills.has(skill) or amount <= 0.0:
		return
	skill_xp[skill] = float(skill_xp.get(skill, 0.0)) + amount
	while float(skill_xp[skill]) >= SKILL_XP_PER_LEVEL * float(skills[skill]):
		skill_xp[skill] = float(skill_xp[skill]) - SKILL_XP_PER_LEVEL * float(skills[skill])
		skills[skill] = int(skills[skill]) + 1
		EventBus.notification_pushed.emit("%s skill reached Level %d." % [skill.capitalize(), int(skills[skill])], "craft")
	_emit()


func add_coins(amount: int, notify: bool = true) -> void:
	coins = maxi(0, coins + amount)
	if notify and amount != 0:
		EventBus.notification_pushed.emit("%s%d coins" % ["+" if amount > 0 else "", amount], "info")
	_emit()


func spend_coins(amount: int) -> bool:
	if amount < 0 or coins < amount:
		return false
	coins -= amount
	_emit()
	return true


func add_reputation(amount: int, notify: bool = true) -> void:
	reputation = maxi(0, reputation + amount)
	if notify and amount != 0:
		EventBus.notification_pushed.emit("%s%d village reputation" % ["+" if amount > 0 else "", amount], "quest")
	_emit()


func record_stat(key: String, amount: float = 1.0) -> void:
	stats[key] = float(stats.get(key, 0.0)) + amount


func discover_region(region_name: String) -> bool:
	if region_name == "" or discovered_regions.has(region_name):
		return false
	discovered_regions[region_name] = true
	stats["discoveries"] = int(stats.get("discoveries", 0)) + 1
	add_xp(35.0, "Discovered %s" % region_name)
	add_coins(15, false)
	add_reputation(1, false)
	return true


func errand_def(id: String) -> Dictionary:
	return ERRAND_DEFS.get(id, {})


func errand_status(id: String) -> String:
	return str(errands.get(id, "available"))


func accept_errand(id: String) -> bool:
	var def := errand_def(id)
	if def.is_empty() or errand_status(id) != "available":
		return false
	errands[id] = "active"
	EventBus.notification_pushed.emit("Errand accepted: %s" % str(def.get("title", "Village errand")), "quest")
	_emit()
	return true


func errand_ready(id: String, inv: Node = null) -> bool:
	var def := errand_def(id)
	if def.is_empty() or errand_status(id) != "active":
		return false
	var inventory: Node = inv
	if inventory == null:
		var parent := get_parent()
		inventory = parent.get("inventory") if parent else null
	if inventory == null or not inventory.has_method("get_count"):
		return false
	return inventory.get_count(str(def["item"])) >= int(def["count"])


func remaining_errands() -> int:
	var n := 0
	for k in errands.keys():
		if str(errands[k]) in ["available", "active"]:
			n += 1
	return n


func complete_errand(id: String, reward_coins: int = -1, reward_xp: float = -1.0, reward_rep: int = -1) -> void:
	var def := errand_def(id)
	if def.is_empty() or errand_status(id) != "active":
		return
	var coins := int(def.get("coins", 0)) if reward_coins < 0 else reward_coins
	var xp := float(def.get("xp", 0.0)) if reward_xp < 0.0 else reward_xp
	var rep := int(def.get("reputation", 1)) if reward_rep < 0 else reward_rep
	errands[id] = "done"
	add_coins(coins)
	add_xp(xp, "Errand complete: %s" % str(def.get("title", "Village errand")))
	add_reputation(rep)
	EventBus.notification_pushed.emit("Errand completed: +%d coins, +%d reputation" % [coins, rep], "quest")
	_emit()


func gather_bonus_chance() -> float:
	return clampf(0.04 + float(level - 1) * 0.012 + float(int(skills.get("foraging", 1)) - 1) * 0.02, 0.0, 0.4)


func roll_gather_bonus() -> bool:
	return randf() < gather_bonus_chance()


func export_data() -> Dictionary:
	return {
		"level": level,
		"xp": xp,
		"coins": coins,
		"reputation": reputation,
		"skills": skills.duplicate(true),
		"skill_xp": skill_xp.duplicate(true),
		"stats": stats.duplicate(true),
		"errands": errands.duplicate(true),
		"discovered_regions": discovered_regions.duplicate(true),
	}


func import_data(d: Dictionary) -> void:
	level = int(d.get("level", 1))
	xp = float(d.get("xp", 0.0))
	coins = int(d.get("coins", 1000))
	reputation = int(d.get("reputation", 0))
	if d.get("skills") is Dictionary:
		for k in (d["skills"] as Dictionary).keys():
			if skills.has(k):
				skills[k] = int((d["skills"] as Dictionary)[k])
	if d.get("skill_xp") is Dictionary:
		for k in (d["skill_xp"] as Dictionary).keys():
			if skill_xp.has(k):
				skill_xp[k] = float((d["skill_xp"] as Dictionary)[k])
	if d.get("stats") is Dictionary:
		for k in (d["stats"] as Dictionary).keys():
			stats[k] = (d["stats"] as Dictionary)[k]
	if d.get("errands") is Dictionary:
		for k in (d["errands"] as Dictionary).keys():
			if errands.has(k):
				errands[k] = str((d["errands"] as Dictionary)[k])
	if d.get("discovered_regions") is Dictionary:
		discovered_regions = (d["discovered_regions"] as Dictionary).duplicate(true)
	_emit()


func _emit() -> void:
	if not is_inside_tree():
		return
	EventBus.progress_changed.emit(level, xp, xp_to_next(), coins, reputation)
