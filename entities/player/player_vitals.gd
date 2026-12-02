extends Node
## Realistic survival physiology: Health, Stamina, Hunger, Thirst, Warmth, Wetness, and Sickness.

var health: float = 100.0
var stamina: float = 100.0
var hunger: float = 92.0
var thirst: float = 90.0
var warmth: float = 88.0
var wetness: float = 0.0
var sickness: float = 0.0

var near_fire: bool = false
var in_shelter: bool = false
var in_water: bool = false

var _emit_timer: float = 0.0


func reset_vitals() -> void:
	health = 100.0
	stamina = 100.0
	hunger = 92.0
	thirst = 90.0
	warmth = 88.0
	wetness = 0.0
	sickness = 0.0
	emit_now()


func tick(delta: float, is_sprinting: bool, is_moving: bool, carry_ratio: float) -> void:
	# Stamina drain / recovery
	if is_sprinting and is_moving:
		var weight_mult := 1.0 + maxf(0.0, carry_ratio - 0.65) * 0.8
		stamina = maxf(0.0, stamina - delta * 16.5 * weight_mult)
	elif in_water and is_moving:
		stamina = maxf(0.0, stamina - delta * 9.5)
	else:
		var hunger_factor := clampf(hunger / 35.0, 0.35, 1.0)
		var sick_factor := 1.0 - clampf(sickness / 140.0, 0.0, 0.5)
		stamina = minf(100.0, stamina + delta * 18.0 * hunger_factor * sick_factor)

	# Hunger & Thirst gradual drain
	var labor_mult := 1.45 if is_sprinting else (1.15 if is_moving else 0.85)
	hunger = maxf(0.0, hunger - delta * 0.14 * labor_mult)
	var heat_thirst := 1.25 if TimeWeather.ambient_temp_c > 28.0 else 1.0
	thirst = maxf(0.0, thirst - delta * 0.19 * labor_mult * heat_thirst)

	# Wetness & Warmth
	if in_water:
		wetness = minf(100.0, wetness + delta * 35.0)
	elif TimeWeather.rain_intensity > 0.25 and not in_shelter:
		wetness = minf(100.0, wetness + delta * 11.0 * TimeWeather.rain_intensity)
	else:
		var dry_rate := 16.0 if near_fire else (4.2 if in_shelter else 2.2)
		wetness = maxf(0.0, wetness - delta * dry_rate)

	var target_warmth := 85.0
	if near_fire:
		target_warmth = 98.0
	else:
		var temp_drop := maxf(0.0, 22.0 - TimeWeather.ambient_temp_c) * 3.8
		var wet_chill := wetness * 0.42
		var shelter_save := 0.35 if in_shelter else 1.0
		target_warmth = clampf(90.0 - (temp_drop + wet_chill) * shelter_save, 10.0, 95.0)
	warmth = lerpf(warmth, target_warmth, delta * 0.12)

	# Health consequences & passive regeneration
	if hunger <= 0.1:
		apply_damage(delta * 1.4, "Starvation")
	if thirst <= 0.1:
		apply_damage(delta * 1.9, "Dehydration")
	if warmth < 18.0:
		apply_damage(delta * 1.2, "Hypothermia")
	if sickness > 10.0:
		apply_damage(delta * (sickness * 0.018), "Waterborne Sickness")
		sickness = maxf(0.0, sickness - delta * 0.35)

	if hunger > 65.0 and thirst > 65.0 and warmth > 50.0 and sickness < 5.0 and health < 100.0:
		health = minf(100.0, health + delta * 0.55)

	_emit_timer += delta
	if _emit_timer >= 0.15:
		_emit_timer = 0.0
		emit_now()


func spend_stamina(amount: float) -> bool:
	if stamina < amount * 0.5:
		return false
	stamina = maxf(0.0, stamina - amount)
	emit_now()
	return true


func apply_damage(amount: float, cause: String) -> void:
	if health <= 0.0:
		return
	health = maxf(0.0, health - amount)
	emit_now()
	if health <= 0.0:
		GameManager.trigger_death(cause)


func consume_item(item_data: Dictionary) -> void:
	health = clampf(health + float(item_data.get("health", 0.0)), 0.0, 100.0)
	stamina = clampf(stamina + float(item_data.get("stamina", 0.0)), 0.0, 100.0)
	hunger = clampf(hunger + float(item_data.get("hunger", 0.0)), 0.0, 100.0)
	thirst = clampf(thirst + float(item_data.get("thirst", 0.0)), 0.0, 100.0)
	warmth = clampf(warmth + float(item_data.get("warmth", 0.0)), 0.0, 100.0)
	sickness = clampf(sickness + float(item_data.get("sickness", 0.0)), 0.0, 100.0)
	if float(item_data.get("sickness", 0.0)) > 0.0:
		EventBus.notification_pushed.emit("Stomach upset from untreated food/water!", "warn")
	emit_now()


func emit_now() -> void:
	EventBus.vitals_changed.emit(export_data())


func export_data() -> Dictionary:
	return {
		"health": health,
		"stamina": stamina,
		"hunger": hunger,
		"thirst": thirst,
		"warmth": warmth,
		"wetness": wetness,
		"sickness": sickness,
		"near_fire": near_fire,
		"in_shelter": in_shelter,
	}


func import_data(d: Dictionary) -> void:
	health = float(d.get("health", 100.0))
	stamina = float(d.get("stamina", 100.0))
	hunger = float(d.get("hunger", 92.0))
	thirst = float(d.get("thirst", 90.0))
	warmth = float(d.get("warmth", 88.0))
	wetness = float(d.get("wetness", 0.0))
	sickness = float(d.get("sickness", 0.0))
	emit_now()
