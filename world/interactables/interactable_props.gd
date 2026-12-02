extends Node3D
## Reusable interactive world nodes: Harvestables, Loot Containers, Campfires, and Sleep Spots.

const MeshFactory := preload("res://core/mesh_factory.gd")

enum Kind { HARVEST_TOOL, HARVEST_PICKUP, LOOT_CONTAINER, CAMPFIRE, SLEEP_SPOT, FARM_PLOT, BENCH }

@export var kind: int = Kind.HARVEST_PICKUP
@export var display_name: String = "Resource"
@export var yield_item: String = "bamboo"
@export var yield_amount: int = 2
@export var max_hp: float = 45.0
@export var respawn_seconds: float = 90.0

var hp: float = 45.0
var depleted: bool = false
var loot_table: Array[Dictionary] = []
var looted: bool = false
var campfire_lit: bool = false
# Farming (v1.0): 0 = empty soil, 1 = growing, 2 = ready to harvest
var farm_state: int = 0
var farm_grow_timer: float = 0.0
const FARM_GROW_SECONDS := 90.0
var _crop_root: Node3D
var _crop_mature_mats: Array = []
var _fire_light: OmniLight3D
var _fire_audio: AudioStreamPlayer3D
var _visual_root: Node3D
var _collider: CollisionShape3D


func _ready() -> void:
	add_to_group("interactables")


func setup_harvest(p_name: String, item_id: String, amount: int, tool_required: bool, visual: Node3D, col_shape: CollisionShape3D, p_hp: float = 50.0) -> void:
	kind = Kind.HARVEST_TOOL if tool_required else Kind.HARVEST_PICKUP
	display_name = p_name
	yield_item = item_id
	yield_amount = amount
	max_hp = p_hp
	hp = p_hp
	_visual_root = visual
	_collider = col_shape


func setup_container(p_name: String, p_loot: Array[Dictionary], visual: Node3D) -> void:
	kind = Kind.LOOT_CONTAINER
	display_name = p_name
	loot_table = p_loot
	_visual_root = visual


func setup_campfire(lit: bool = true) -> void:
	kind = Kind.CAMPFIRE
	display_name = "Campfire Hearth"
	campfire_lit = lit
	_build_campfire_visuals()


var bench_facing: float = 0.0

func setup_bench(facing_yaw: float = 0.0) -> void:
	kind = Kind.BENCH
	display_name = "Village Bench"
	bench_facing = facing_yaw


func setup_farm_plot() -> void:
	kind = Kind.FARM_PLOT
	display_name = "Farm Plot"
	_build_farm_visuals()


func _build_farm_visuals() -> void:
	var soil_mat := MeshFactory.make_mat(Color(0.30, 0.21, 0.12), 0.98, 0.0, "")
	var soil := MeshInstance3D.new()
	var sb := BoxMesh.new()
	sb.size = Vector3(1.9, 0.14, 1.9)
	soil.mesh = sb
	soil.position = Vector3(0.0, 0.07, 0.0)
	soil.material_override = soil_mat
	add_child(soil)
	# Wet furrows
	for i in range(3):
		var fur := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = Vector3(1.7, 0.05, 0.22)
		fur.mesh = fb
		fur.position = Vector3(0.0, 0.15, -0.55 + float(i) * 0.55)
		fur.material_override = MeshFactory.make_mat(Color(0.16, 0.20, 0.16), 0.6, 0.0, "")
		add_child(fur)
	_crop_root = Node3D.new()
	add_child(_crop_root)
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.9, 0.3, 1.9)
	col.shape = box
	col.position = Vector3(0.0, 0.15, 0.0)
	body.add_child(col)
	add_child(body)
	_collider = col
	_refresh_crop_visuals()


func _refresh_crop_visuals() -> void:
	if _crop_root == null:
		return
	for c in _crop_root.get_children():
		c.queue_free()
	if farm_state == 0:
		return
	var green := MeshFactory.make_mat(Color(0.30, 0.55, 0.18), 0.9, 0.0, "")
	var gold := MeshFactory.make_mat(Color(0.85, 0.68, 0.25), 0.85, 0.0, "")
	var h := 0.22 if farm_state == 1 else 0.62
	for ix in range(3):
		for iz in range(3):
			var stalk := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.09, h, 0.09)
			stalk.mesh = bm
			stalk.position = Vector3(-0.55 + float(ix) * 0.55, 0.14 + h * 0.5, -0.55 + float(iz) * 0.55)
			stalk.material_override = green
			_crop_root.add_child(stalk)
			if farm_state == 2:
				var head := MeshInstance3D.new()
				var hb := BoxMesh.new()
				hb.size = Vector3(0.16, 0.14, 0.16)
				head.mesh = hb
				head.position = stalk.position + Vector3(0.0, h * 0.5 + 0.05, 0.0)
				head.material_override = gold
				_crop_root.add_child(head)


func setup_sleep_spot(p_name: String) -> void:
	kind = Kind.SLEEP_SPOT
	display_name = p_name


func _build_campfire_visuals() -> void:
	var stone_mat := MeshFactory.make_mat(Color(0.45, 0.44, 0.42), 0.88, 0.0, "stone")
	var log_mat := MeshFactory.make_mat(Color(0.36, 0.24, 0.14), 0.90, 0.0, "wood")
	for i in range(8):
		var ang := (float(i) / 8.0) * TAU
		var rock := MeshInstance3D.new()
		var rsph := SphereMesh.new()
		rsph.radius = 0.14
		rsph.height = 0.20
		rock.mesh = rsph
		rock.position = Vector3(cos(ang) * 0.42, 0.08, sin(ang) * 0.42)
		rock.material_override = stone_mat
		add_child(rock)

	for i in range(4):
		var logm := MeshInstance3D.new()
		var lc := CylinderMesh.new()
		lc.top_radius = 0.06
		lc.bottom_radius = 0.07
		lc.height = 0.72
		logm.mesh = lc
		logm.position = Vector3(0.0, 0.14, 0.0)
		logm.rotation_degrees = Vector3(68.0, float(i) * 90.0 + 25.0, 0.0)
		logm.material_override = log_mat
		add_child(logm)

	var flame := MeshInstance3D.new()
	flame.name = "FlameMesh"
	var fm := CylinderMesh.new()
	fm.top_radius = 0.02
	fm.bottom_radius = 0.22
	fm.height = 0.55
	flame.mesh = fm
	flame.position = Vector3(0.0, 0.34, 0.0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.58, 0.12)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.48, 0.08)
	fmat.emission_energy_multiplier = 4.2
	flame.material_override = fmat
	flame.visible = campfire_lit
	add_child(flame)

	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color(1.0, 0.62, 0.24)
	_fire_light.light_energy = 3.6
	_fire_light.omni_range = 14.0
	_fire_light.shadow_enabled = true
	_fire_light.position = Vector3(0.0, 0.65, 0.0)
	_fire_light.visible = campfire_lit
	add_child(_fire_light)

	_fire_audio = AudioStreamPlayer3D.new()
	_fire_audio.stream = AudioManager.get_stream("campfire_loop")
	_fire_audio.max_distance = 18.0
	_fire_audio.volume_db = -10.0
	_fire_audio.autoplay = campfire_lit
	add_child(_fire_audio)

	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.52
	cyl.height = 0.55
	col.shape = cyl
	col.position = Vector3(0.0, 0.25, 0.0)
	body.add_child(col)
	add_child(body)

	if campfire_lit:
		add_to_group("lit_fire")


func _process(delta: float) -> void:
	if campfire_lit and _fire_light:
		var t := Time.get_ticks_msec() * 0.008
		_fire_light.light_energy = 3.4 + sin(t) * 0.35 + cos(t * 2.3) * 0.22
	if depleted:
		respawn_seconds -= delta
		if respawn_seconds <= 0.0:
			_respawn()
	if kind == Kind.FARM_PLOT and farm_state == 1:
		farm_grow_timer -= delta
		if farm_grow_timer <= 0.0:
			farm_state = 2
			_refresh_crop_visuals()


func get_prompt(player: Node) -> String:
	if depleted:
		return ""
	match kind:
		Kind.HARVEST_TOOL:
			var eq: String = str(player.inventory.get_equipped_id())
			var eq_data := ItemDatabase.get_item(eq)
			if float(eq_data.get("chop_power", 0.0)) > 10.0:
				return "[LMB] Chop %s" % display_name
			return "[E] Gather %s (Equip Axe for full yield)" % display_name
		Kind.HARVEST_PICKUP:
			return "[E] Harvest %s" % display_name
		Kind.LOOT_CONTAINER:
			return "[Empty] %s" % display_name if looted else "[E] Search %s" % display_name
		Kind.CAMPFIRE:
			return "[E] Open Cooking / Boil Water ([Tab])" if campfire_lit else "[E] Light Campfire (1 Firewood)"
		Kind.SLEEP_SPOT:
			return "[E] Sleep in %s (+6h Rest)" % display_name
		Kind.BENCH:
			if player.get("sitting_bench") == self:
				return "[E] Stand Up"
			return "[E] Sit on Bench"
		Kind.BENCH:
			if player.get("sitting_bench") == self:
				return "[E] Stand Up"
			return "[E] Sit on Bench"
		Kind.FARM_PLOT:
			match farm_state:
				0:
					return "[E] Plant Rice (uses 1 Harvested Rice as seed)"
				1:
					return "Rice growing... %d%%" % int((1.0 - farm_grow_timer / FARM_GROW_SECONDS) * 100.0)
				2:
					return "[E] Harvest Rice Crop (+3 Harvested Rice)"
	return ""


func get_sub_prompt(_player: Node) -> String:
	if kind == Kind.HARVEST_TOOL and not depleted:
		return "Condition: %d%%" % int((hp / maxf(1.0, max_hp)) * 100.0)
	if kind == Kind.CAMPFIRE and campfire_lit:
		return "Standing near fire dries clothes and restores warmth"
	return ""


func interact(player: Node) -> void:
	if depleted:
		return
	match kind:
		Kind.BENCH:
			if player.has_method("toggle_bench_sit"):
				player.toggle_bench_sit(self)
			return
		Kind.HARVEST_PICKUP:
			_grant_harvest(player, yield_item, yield_amount)
			AudioManager.play_sfx("footstep_grass", global_position, -6.0)
			if yield_item == "bamboo":
				_check_bamboo_quest(player)
			_deplete(95.0)
		Kind.HARVEST_TOOL:
			# Bare-hand light gather gives 1 item slowly
			_grant_harvest(player, yield_item, 1)
			hp -= 20.0
			AudioManager.play_sfx("chop_hit", global_position, -10.0)
			if yield_item == "bamboo":
				_check_bamboo_quest(player)
			if hp <= 0.0:
				_deplete(120.0)
		Kind.LOOT_CONTAINER:
			if looted:
				EventBus.notification_pushed.emit("Already searched.", "info")
				return
			looted = true
			var summary: Array[String] = []
			for entry in loot_table:
				var item_id: String = entry["id"]
				var cnt := int(entry["count"])
				player.inventory.add_item(item_id, cnt)
				summary.append("%s x%d" % [ItemDatabase.get_item_name(item_id), cnt])
				if item_id == "radio_part":
					EventBus.notification_pushed.emit("Found the Relay Radio Transceiver! Return to Morol Karim!", "quest")
			AudioManager.play_sfx("craft_done", global_position, -6.0)
			EventBus.notification_pushed.emit("Found: %s" % ", ".join(summary), "craft")
			if player.get("progress") != null:
				player.progress.add_xp(25.0, "Scavenged supplies")
				player.progress.add_skill_xp("survival", 8.0)
		Kind.CAMPFIRE:
			if not campfire_lit:
				if player.inventory.remove_item("firewood", 1):
					campfire_lit = true
					add_to_group("lit_fire")
					var fm := get_node_or_null("FlameMesh")
					if fm:
						fm.visible = true
					if _fire_light:
						_fire_light.visible = true
					if _fire_audio and _fire_audio.stream:
						_fire_audio.play()
					EventBus.notification_pushed.emit("Campfire lit!", "craft")
				else:
					EventBus.notification_pushed.emit("Need 1 Split Firewood to light.", "warn")
			else:
				EventBus.notification_pushed.emit("Press [Tab] to cook fish, boil water, or brew tea near this fire!", "info")
		Kind.FARM_PLOT:
			match farm_state:
				0:
					if player.inventory.remove_item("paddy_rice", 1):
						farm_state = 1
						farm_grow_timer = FARM_GROW_SECONDS
						_refresh_crop_visuals()
						AudioManager.play_sfx("footstep_dirt", global_position, -6.0)
						EventBus.notification_pushed.emit("Rice planted! It will ripen soon.", "craft")
						if player.get("progress") != null:
							player.progress.add_skill_xp("foraging", 6.0)
					else:
						EventBus.notification_pushed.emit("Need 1 Harvested Rice to plant as seed. Harvest wild paddy first.", "warn")
				1:
					EventBus.notification_pushed.emit("The rice is still growing (%d%%)." % int((1.0 - farm_grow_timer / FARM_GROW_SECONDS) * 100.0), "info")
				2:
					farm_state = 0
					_refresh_crop_visuals()
					_grant_harvest(player, "paddy_rice", 3)
					AudioManager.play_sfx("footstep_grass", global_position, -6.0)
		Kind.SLEEP_SPOT:
			TimeWeather.advance_hours(6.0)
			player.vitals.health = minf(100.0, player.vitals.health + 45.0)
			player.vitals.stamina = 100.0
			player.vitals.warmth = 94.0
			player.vitals.wetness = 0.0
			player.vitals.emit_now()
			var wake_msg := "Rested peacefully in %s (%s)" % [display_name, TimeWeather.get_formatted_time()]
			EventBus.sleep_fade_requested.emit(1.25, wake_msg)
			EventBus.notification_pushed.emit(wake_msg, "info")
			if player.get("progress") != null:
				player.progress.add_skill_xp("survival", 10.0)


func on_tool_hit(player: Node, _damage: float, chop_power: float, hit_pos: Vector3) -> void:
	if depleted or kind != Kind.HARVEST_TOOL:
		return
	hp -= chop_power
	AudioManager.play_sfx("chop_hit", hit_pos, -4.0)
	if _visual_root:
		var tw := create_tween()
		tw.tween_property(_visual_root, "rotation:z", 0.06, 0.06)
		tw.tween_property(_visual_root, "rotation:z", 0.0, 0.12)
	if hp <= 0.0:
		var final_amount := yield_amount
		if player.get("progress") != null and player.progress.roll_gather_bonus():
			final_amount += 1
		player.inventory.add_item(yield_item, final_amount)
		if yield_item == "wood_log":
			player.inventory.add_item("firewood", 2)
			if player.get("progress") != null:
				player.progress.add_skill_xp("woodcraft", 14.0)
		elif yield_item == "bamboo":
			if player.get("progress") != null:
				player.progress.add_skill_xp("woodcraft", 10.0)
		else:
			if player.get("progress") != null:
				player.progress.add_skill_xp("foraging", 12.0)
		EventBus.notification_pushed.emit("Harvested %s x%d" % [ItemDatabase.get_item_name(yield_item), final_amount], "craft")
		if player.get("progress") != null:
			player.progress.record_stat("items_gathered", final_amount)
			player.progress.add_xp(8.0 * float(final_amount))
		if yield_item == "bamboo":
			_check_bamboo_quest(player)
		_deplete(110.0)


func _grant_harvest(player: Node, item_id: String, amount: int) -> void:
	var final_amount := amount
	if player.get("progress") != null and player.progress.roll_gather_bonus():
		final_amount += 1
	player.inventory.add_item(item_id, final_amount)
	EventBus.notification_pushed.emit("+%d %s" % [final_amount, ItemDatabase.get_item_name(item_id)], "info")
	if player.get("progress") != null:
		player.progress.record_stat("items_gathered", final_amount)
		player.progress.add_xp(4.0 * float(final_amount))
		if item_id in ["bamboo", "wood_log"]:
			player.progress.add_skill_xp("woodcraft", 7.0)
		elif item_id in ["wild_herb", "paddy_rice", "coconut"]:
			player.progress.add_skill_xp("foraging", 7.0)
		else:
			player.progress.add_skill_xp("survival", 4.0)


func _check_bamboo_quest(player: Node) -> void:
	if GameManager.quest_stage == 1 and player.inventory.get_count("bamboo") >= 4:
		EventBus.notification_pushed.emit("4 Bamboo collected! Talk to Rahim Uncle at the Tea Stall.", "quest")


func _deplete(sec: float) -> void:
	depleted = true
	respawn_seconds = sec
	if _visual_root:
		_visual_root.visible = false
	if _collider:
		_collider.disabled = true


func _respawn() -> void:
	depleted = false
	hp = max_hp
	if _visual_root:
		_visual_root.visible = true
	if _collider:
		_collider.disabled = false
