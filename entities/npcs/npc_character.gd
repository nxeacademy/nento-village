extends CharacterBody3D
## Living NPCs in Our Village and Valley Town with dialogue, bartering, errands,
## time-of-day schedules and world-space nameplates.

const HumanoidRig := preload("res://entities/player/imon_rig.gd")

const ERRAND_BY_NPC := {
	"villager_1": "farida_rice",
	"villager_2": "nabil_bamboo",
	"villager_3": "salim_fish",
}

@export var npc_id: String = "morol_karim"
@export var npc_name: String = "Morol Karim"
@export var role_title: String = "Village Head"

var rig: Node3D
var home_pos: Vector3
var patrol_radius: float = 0.0
var _voice_player: AudioStreamPlayer3D
var _greet_cooldown: float = 8.0

const GREETINGS := [
	["আসসালামু আলাইকুম ভাই, কি অবস্থা, কিছু খাবেন?", "res://assets/audio/voices/greet_1.ogg"],
	["আসসালামু আলাইকুম! গ্রামে স্বাগতম।", "res://assets/audio/voices/greet_2.ogg"],
	["ভাই, আজকের আবহাওয়া খুব সুন্দর, তাই না?", "res://assets/audio/voices/greet_3.ogg"],
	["কিছু লাগলে বলবেন ভাই, আমি আছি।", "res://assets/audio/voices/greet_4.ogg"],
	["চা খেয়ে যান ভাই, গরম গরম চা আছে।", "res://assets/audio/voices/greet_5.ogg"],
	["আল্লাহ হাফেজ ভাই, আবার আসবেন।", "res://assets/audio/voices/greet_6.ogg"],
]

var _patrol_target: Vector3
var _wait_timer: float = 2.0
# v1.0.2 AI throttling: far NPCs tick on an accumulator instead of every
# physics frame; staggered by instance id so they don't all tick together.
var _tick_accum: float = 0.0
var _tick_seeded: bool = false
var _rng := RandomNumberGenerator.new()
var _name_label: Label3D
var _role_label: Label3D
var _marker_label: Label3D
var _label_timer: float = 0.0


static func create_npc(id: String, p_name: String, title: String, pos: Vector3, jacket: Color, pants: Color, radius: float = 0.0, appearance: Dictionary = {}) -> CharacterBody3D:
	var npc = new()
	npc.npc_id = id
	npc.npc_name = p_name
	npc.role_title = title
	npc.position = pos
	npc.home_pos = pos
	npc.patrol_radius = radius
	npc._rng.seed = hash(id)
	npc.add_to_group("interactables")

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.75
	col.shape = cap
	col.position = Vector3(0.0, 0.88, 0.0)
	npc.add_child(col)

	var skin: Color = appearance.get("skin", Color(0.72, 0.52, 0.39))
	var hair: Color = appearance.get("hair", Color(0.08, 0.08, 0.09))
	npc.rig = HumanoidRig.create_character(false, jacket, pants, skin, hair, false, false, appearance)
	npc.add_child(npc.rig)
	npc._setup_nameplate()
	npc._patrol_target = pos
	# Bengali voice greetings (v1.0.1): real TTS clips in assets/audio/voices/
	npc._voice_player = AudioStreamPlayer3D.new()
	npc._voice_player.max_distance = 18.0
	npc._voice_player.unit_size = 2.5
	npc.add_child(npc._voice_player)
	npc._greet_cooldown = 6.0 + float(abs(hash(id)) % 14)
	return npc


func _setup_nameplate() -> void:
	_name_label = Label3D.new()
	_name_label.name = "Nameplate"
	_name_label.text = npc_name
	_name_label.font_size = 30
	_name_label.pixel_size = 0.0016
	_name_label.outline_size = 7
	_name_label.outline_modulate = Color(0.02, 0.025, 0.03, 0.92)
	_name_label.modulate = Color(0.98, 0.91, 0.75)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.fixed_size = true
	_name_label.no_depth_test = false
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.position = Vector3(0.0, 2.16, 0.0)
	add_child(_name_label)

	_role_label = Label3D.new()
	_role_label.name = "Roleplate"
	_role_label.text = role_title
	_role_label.font_size = 19
	_role_label.pixel_size = 0.0015
	_role_label.outline_size = 6
	_role_label.outline_modulate = Color(0.02, 0.025, 0.03, 0.92)
	_role_label.modulate = Color(0.82, 0.72, 0.50)
	_role_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_role_label.fixed_size = true
	_role_label.no_depth_test = false
	_role_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_role_label.position = Vector3(0.0, 1.98, 0.0)
	add_child(_role_label)

	_marker_label = Label3D.new()
	_marker_label.name = "QuestMarker"
	_marker_label.text = "!"
	_marker_label.font_size = 42
	_marker_label.pixel_size = 0.00115
	_marker_label.outline_size = 5
	_marker_label.outline_modulate = Color(0.03, 0.02, 0.01, 0.95)
	_marker_label.modulate = Color(1.0, 0.79, 0.30)
	_marker_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker_label.fixed_size = true
	_marker_label.no_depth_test = false
	_marker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_marker_label.position = Vector3(0.0, 2.42, 0.0)
	add_child(_marker_label)


func _maybe_greet(delta: float, player: Node) -> void:
	_greet_cooldown -= delta
	if _greet_cooldown > 0.0 or player == null or _voice_player == null:
		return
	if GameManager.state != GameManager.GameState.PLAYING:
		return
	if global_position.distance_to(player.global_position) > 4.2:
		return
	_greet_cooldown = _rng.randf_range(24.0, 40.0)
	var pick: Array = GREETINGS[_rng.randi_range(0, GREETINGS.size() - 1)]
	_voice_player.stream = load(pick[1]) as AudioStream
	_voice_player.play()
	EventBus.notification_pushed.emit("%s: %s" % [npc_name, pick[0]], "info")


func _physics_process(delta: float) -> void:
	var player := GameManager.player
	if player:
		var dist_sq := global_position.distance_squared_to(player.global_position)
		if dist_sq > 9025.0: # > 95m away: sleep (nameplates hidden once)
			if _name_label.visible:
				_name_label.visible = false
				_role_label.visible = false
				_marker_label.visible = false
			return
		if dist_sq > 625.0: # 25m+: tick ~12Hz (25–60m) / ~10Hz (60–95m)
			var interval := 0.083 if dist_sq <= 3600.0 else 0.1
			if not _tick_seeded:
				_tick_seeded = true
				# Stagger by instance id so far NPCs don't all tick together.
				_tick_accum = -float(get_instance_id() % 6) * (interval / 6.0)
			_tick_accum += delta
			if _tick_accum < interval:
				return
			delta = _tick_accum
			_tick_accum = 0.0
	_maybe_greet(delta, player)
	var awake := TimeWeather.current_hour >= 6.0 and TimeWeather.current_hour < 21.0
	var h_speed := 0.0
	if patrol_radius > 0.5 and awake and GameManager.state == GameManager.GameState.PLAYING:
		if player and global_position.distance_to(player.global_position) < 4.5:
			# Turn respectfully toward Imon when nearby.
			var look := player.global_position - global_position
			rig.rotation.y = lerp_angle(rig.rotation.y, atan2(-look.x, -look.z), delta * 6.0)
		else:
			var dist := Vector2(global_position.x - _patrol_target.x, global_position.z - _patrol_target.z).length()
			if dist < 1.2:
				_wait_timer -= delta
				if _wait_timer <= 0.0:
					_wait_timer = _rng.randf_range(3.0, 6.5)
					var ang := _rng.randf() * TAU
					var r := _rng.randf_range(2.0, patrol_radius)
					_patrol_target = home_pos + Vector3(cos(ang) * r, 0.0, sin(ang) * r)
			else:
				var dir := (_patrol_target - global_position)
				dir.y = 0.0
				dir = dir.normalized()
				velocity.x = dir.x * 1.65
				velocity.z = dir.z * 1.65
				h_speed = 1.65
				rig.rotation.y = lerp_angle(rig.rotation.y, atan2(-dir.x, -dir.z), delta * 5.0)
				if not is_on_floor():
					velocity.y -= 15.0 * delta
				move_and_slide()
	else:
		velocity.x = 0.0
		velocity.z = 0.0
		if player and global_position.distance_to(player.global_position) < 6.5:
			var look := player.global_position - global_position
			rig.rotation.y = lerp_angle(rig.rotation.y, atan2(-look.x, -look.z), delta * 5.0)

	rig.update_animation(delta, h_speed, 4.0, true, false, false, 0.0)
	_label_timer -= delta
	if _label_timer <= 0.0:
		_label_timer = 0.18
		_update_nameplate()
	if _marker_label.visible:
		_marker_label.position.y = 2.42 + sin(Time.get_ticks_msec() * 0.0032 + float(get_instance_id() % 997)) * 0.075


func _update_nameplate() -> void:
	if not _name_label:
		return
	var player := GameManager.player
	var active := GameManager.state == GameManager.GameState.PLAYING and player != null
	if not active:
		_name_label.visible = false
		_role_label.visible = false
		_marker_label.visible = false
		return
	var dist := global_position.distance_to(player.global_position)
	_name_label.visible = dist < 19.0
	_role_label.visible = dist < 11.0
	var marker := _marker_text()
	_marker_label.text = marker
	_marker_label.visible = marker != "" and dist < 22.0
	_marker_label.modulate = Color(1.0, 0.82, 0.34) if marker in ["!", "?"] else Color(0.80, 0.78, 0.66)
	if marker == "?":
		_marker_label.modulate = Color(0.58, 0.92, 0.56)


func _marker_text() -> String:
	match npc_id:
		"morol_karim":
			if GameManager.quest_stage == 0:
				return "!"
			var p := GameManager.player
			if GameManager.quest_stage <= 4 and p and p.inventory.get_count("radio_part") > 0:
				return "?"
		"rahim_tea":
			if GameManager.quest_stage == 1:
				return "!"
		"market_trader":
			return "$"
		_:
			var errand_id: String = ERRAND_BY_NPC.get(npc_id, "")
			if errand_id != "" and GameManager.player:
				var prog = GameManager.player.progress
				var status: String = prog.errand_status(errand_id)
				if status == "available":
					return "!"
				if status == "active":
					return "?" if prog.errand_ready(errand_id, GameManager.player.inventory) else "…"
	return ""


func get_prompt(_player: Node) -> String:
	var marker := _marker_text()
	var suffix := ""
	if marker == "!":
		suffix = "  ·  new errand"
	elif marker == "?":
		suffix = "  ·  ready to deliver"
	return "[E] Talk to %s (%s)%s" % [npc_name, role_title, suffix]


func get_sub_prompt(_player: Node) -> String:
	return "Press [E] to speak"


func interact(player: Node) -> void:
	match npc_id:
		"morol_karim":
			_talk_morol(player)
		"rahim_tea":
			_talk_rahim(player)
		"market_trader":
			_talk_trader(player)
		"villager_1":
			_talk_farida(player)
		"villager_2":
			_talk_nabil(player)
		"villager_3":
			_talk_salim(player)
		_:
			EventBus.dialogue_requested.emit(
				npc_id,
				"%s — %s" % [npc_name, role_title],
				[
					"Weather line: %s" % _weather_line(),
					"Assalamu Alaikum, Imon! Keep an eye on the sky—monsoon clouds have been rolling off the northern hills.",
				],
				[{"label": "Stay safe. (Close)", "action": "close"}]
			)


func _talk_morol(player: Node) -> void:
	if player.inventory.get_count("radio_part") > 0 and GameManager.quest_stage <= 4:
		EventBus.dialogue_requested.emit(
			npc_id, "Morol Karim — Village Head",
			[
				"SubhanAllah, Imon! You actually recovered the Relay Radio Transceiver from the Warehouse Depot!",
				"With this working, Our Village can warn Valley Town about incoming storms and coordinate supplies across the bridge.",
			],
			[{"label": "Hand over Relay Radio (Complete Main Quest)", "action": "complete_radio"}]
		)
		return

	if GameManager.quest_stage == 0:
		EventBus.dialogue_requested.emit(
			npc_id, "Morol Karim — Village Head",
			[
				"Imon Khan! Good to see you awake and standing strong.",
				"The monsoon floods washed out the main supply trucks from Valley Town, and raiders have been spotted near the northern depot.",
				"Before crossing the river, stock up in Our Village: cut 4 Bamboo Stalks from the Bamboo Grove to the west, and visit Rahim Uncle at the Tea Stall.",
				_weather_line(),
			],
			[{"label": "I'll gather Bamboo and check the Tea Stall.", "action": "advance_q0"}]
		)
	elif GameManager.quest_stage < 4:
		EventBus.dialogue_requested.emit(
			npc_id, "Morol Karim — Village Head",
			[
				"House 5 by the southern crossroads has an open shelter and bedroll if you need rest.",
				"When you have an axe and food, follow the road northwest past the Mosque across the Concrete Bridge into Valley Town.",
				"The farmers are short-handed too. Farida, Nabil and Salim all have work posted at the crossroads.",
			],
			[{"label": "Understood, Morol.", "action": "close"}]
		)
	else:
		EventBus.dialogue_requested.emit(
			npc_id, "Morol Karim — Village Head",
			[
				"You've become the backbone of Nento Valley, Imon. The relay is alive, the market is trading, and the village is standing.",
				"Feel free to fortify the perimeter or build a homestead in the hills. We will keep a pot of rice on for you.",
			],
			[{"label": "Thank you, Morol.", "action": "close"}]
		)


func _talk_rahim(player: Node) -> void:
	var lines := [
		_weather_line(),
		"Welcome to the Tea Stall, Imon! Nothing beats hot ginger tea when rain hits the tin roof.",
	]
	if GameManager.quest_stage == 1:
		if player.inventory.get_count("bamboo") >= 4:
			lines.append("Look at that fine bamboo! Craft a Stone Axe in your pack [Tab] and build a Campfire [B] to boil pond water safely.")
		else:
			lines.append("Grab at least 4 Bamboo Stalks from the Bamboo Grove nearby—I'll brew you a cup on the house once you're ready!")

	var opts: Array = []
	if GameManager.quest_stage == 1 and player.inventory.get_count("bamboo") >= 4:
		opts.append({"label": "Show 4 Bamboo (Advance Quest + Free Ginger Tea!)", "action": "advance_q1"})
	opts.append({"label": "Trade 2 Bamboo -> 1 Hot Ginger Tea", "action": "trade_tea"})
	opts.append({"label": "Trade 1 Raw Fish -> 1 Steamed Village Rice", "action": "trade_rice"})
	opts.append({"label": "Trade 2 Plant Fiber -> 1 Cloth Bandage", "action": "trade_bandage"})
	opts.append({"label": "Leave Tea Stall", "action": "close"})

	EventBus.dialogue_requested.emit(npc_id, "Rahim Uncle — Tea Stall Keeper", lines, opts)


func _talk_trader(_player: Node) -> void:
	EventBus.dialogue_requested.emit(
		npc_id, "Tariq — Market Scavenger",
		[
			_weather_line(),
			"The Open-Air Market was abandoned when the storms rolled in, Imon, but I still keep the best stall in the bazaar.",
			"I buy clean salvage and sell what the valley can't make. The Warehouse Depot northwest of here holds radio gear—but raiders patrol the yard.",
		],
		[
			{"label": "Browse Tariq's Salvage Market (Buy / Sell)", "action": "shop_market"},
			{"label": "Trade 2 Wood Logs -> 1 Canned Food", "action": "trade_canned"},
			{"label": "Trade 3 Bamboo -> 2 Woven Cloth", "action": "trade_cloth"},
			{"label": "Thanks for the tip.", "action": "close"},
		]
	)


func _talk_farida(player: Node) -> void:
	var status: String = player.progress.errand_status("farida_rice")
	var lines := [
		_weather_line(),
		"The western terraces give us enough rice for the whole village—when the bunds hold and the sacks survive the rain.",
	]
	var opts: Array = []
	if status == "available":
		lines.append("Two of my sacks split in the storm. If you bring me 3 Harvested Rice, I can cook for the workers tonight. I'll pay 80 coins.")
		opts.append({"label": "Accept Errand · A Full Rice Pot (3 Rice)", "action": "accept_farida"})
		opts.append({"label": "Not yet. Keep the pot warm.", "action": "close"})
	elif status == "active":
		var have: int = player.inventory.get_count("paddy_rice")
		if have >= 3:
			lines.append("That basket smells like good grain. Set it down—the evening pot is waiting.")
			opts.append({"label": "Deliver 3 Harvested Rice (+80 coins, +55 XP)", "action": "errand_farida"})
		else:
			lines.append("You have %d of 3 Harvested Rice. The terraces west of the well are full of them." % have)
			opts.append({"label": "I'll bring the rest soon.", "action": "close"})
	else:
		lines.append("The evening pot is full because of you. Eat before you cross the bridge—no one should work hungry.")
		opts.append({"label": "Glad to help, Farida.", "action": "close"})
	EventBus.dialogue_requested.emit(npc_id, "Farida — Paddy Farmer", lines, opts)


func _talk_nabil(player: Node) -> void:
	var status: String = player.progress.errand_status("nabil_bamboo")
	var lines := [
		_weather_line(),
		"Every roof in Our Village leans on bamboo. It bends in the wind and still holds—better than any timber I can haul from the wilds.",
	]
	var opts: Array = []
	if status == "available":
		lines.append("My cutter's roof is flapping again. Bring me 4 Bamboo Stalks and I'll re-lash it before the next squall. 70 coins for your trouble.")
		opts.append({"label": "Accept Errand · Bamboo for the Roof (4 Bamboo)", "action": "accept_nabil"})
		opts.append({"label": "Not today, Nabil.", "action": "close"})
	elif status == "active":
		var have: int = player.inventory.get_count("bamboo")
		if have >= 4:
			lines.append("Those are straight, green and strong. Toss them here—I can already hear the roof thanking you.")
			opts.append({"label": "Deliver 4 Bamboo Stalks (+70 coins, +50 XP)", "action": "errand_nabil"})
		else:
			lines.append("You have %d of 4 Bamboo Stalks. Cut them from the grove west of here—take the mature green ones." % have)
			opts.append({"label": "I'll be back with the bamboo.", "action": "close"})
	else:
		lines.append("The roof is holding, the bed is dry, and my tools are sharp. Ask me for a bamboo pole anytime.")
		opts.append({"label": "Keep dry, Nabil.", "action": "close"})
	EventBus.dialogue_requested.emit(npc_id, "Nabil — Bamboo Cutter", lines, opts)


func _talk_salim(player: Node) -> void:
	var status: String = player.progress.errand_status("salim_fish")
	var lines := [
		_weather_line(),
		"The pond is calm when the rain stops—fish rise just before sunset. You can learn more from one slow hour on that pier than from any book.",
	]
	var opts: Array = []
	if status == "available":
		lines.append("The tea stall ordered a fresh catch and my line snapped. Bring me 2 Raw Fish from the pond or river, and I'll pay you 90 coins.")
		opts.append({"label": "Accept Errand · The Evening Catch (2 Fish)", "action": "accept_salim"})
		opts.append({"label": "Maybe after I've eaten.", "action": "close"})
	elif status == "active":
		var have: int = player.inventory.get_count("raw_fish")
		if have >= 2:
			lines.append("Ah, fresh and silver. Rahim will have these sizzling before the kettle boils.")
			opts.append({"label": "Deliver 2 Raw Pond Fish (+90 coins, +60 XP)", "action": "errand_salim"})
		else:
			lines.append("You have %d of 2 Raw Pond Fish. Use a fishing rod at the end of the pier or in the wide river." % have)
			opts.append({"label": "I'll try my luck at the pond.", "action": "close"})
	else:
		lines.append("The catch was perfect. Rahim says the tea house has fish rice on the fire—your name is in the pot.")
		opts.append({"label": "Save me a bowl, Salim.", "action": "close"})
	EventBus.dialogue_requested.emit(npc_id, "Salim — Fisherman", lines, opts)


func _weather_line() -> String:
	if TimeWeather.rain_intensity > 0.36:
		return "Rain is drumming on the roofs again. Good for the paddy, hard on old thatch."
	if TimeWeather.current_hour < 8.5:
		return "Mist is still hanging over the valley and the paths are wet underfoot."
	if TimeWeather.current_hour > 18.5:
		return "The light is going gold now. Better finish outside work before the valley turns to shadows."
	return "The clouds are holding off for now. A good day to put the valley back in order."
