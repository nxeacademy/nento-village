extends CanvasLayer
## Reference-inspired village RPG HUD: portrait card, compass, location banner,
## minimap, quest tracker, vitals, icon hotbar, prompts and notifications.

const UiKit := preload("res://ui/common/ui_kit.gd")
const ItemIcon := preload("res://ui/common/item_icon.gd")
const Minimap := preload("res://ui/hud/minimap.gd")
const Portrait := preload("res://ui/common/portrait.gd")
const TouchControls := preload("res://ui/touch/touch_controls.gd")

const GOLD := Color(0.96, 0.78, 0.38)
const GOLD_SOFT := Color(0.86, 0.70, 0.42)
const PANEL_BG := Color(0.045, 0.062, 0.075, 0.88)
const PANEL_BG_DEEP := Color(0.035, 0.048, 0.058, 0.94)

var _root: Control
var _vignette: ColorRect
var _compass: _CompassStrip

var _portrait: Control
var _name_label: Label
var _title_label: Label
var _level_badge: Label
var _hp_bar: ProgressBar
var _hp_text: Label
var _xp_bar: ProgressBar
var _xp_text: Label
var _coins_label: Label
var _rep_label: Label

var _location_title: Label
var _location_sub: Label
var _clock_label: Label
var _weather_label: Label

var _vitals_bars: Dictionary = {}
var _vitals_values: Dictionary = {}
var _status_label: Label
var _day_label: Label

var _quest_chapter: Label
var _quest_title: Label
var _quest_obj: Label
var _quest_route: Label
var _quest_reward: Label

var _region_box: PanelContainer
var _region_title: Label
var _region_sub: Label
var _region_timer: float = 0.0

var _prompt_box: PanelContainer
var _prompt_main: Label
var _prompt_sub: Label

var _hotbar_slots: Array[Dictionary] = []
var _notif_box: VBoxContainer
var _route_timer: float = 0.0
var _last_waypoint_label: String = ""
var _fps_label: Label
var _sleep_curtain: ColorRect
var _sleep_label: Label

# --- v1.0.2 phone layout (every use gated on _mobile; PC layout untouched) ---
var _mobile: bool = false
var _player_card: PanelContainer
var _portrait_frame: PanelContainer
var _rep_chip: PanelContainer
var _location_pill: PanelContainer
var _map_card: PanelContainer
var _quest_card: PanelContainer
var _quest_bar: PanelContainer
var _quest_bar_label: Label
var _quest_expanded: bool = false
var _vitals_card: PanelContainer
var _vitals_header: HBoxContainer
var _vitals_status_rule: ColorRect
var _quest_distance: String = ""


func _ready() -> void:
	layer = 5
	_build_ui()
	_root.visible = false

	EventBus.game_started.connect(_on_game_started)
	EventBus.vitals_changed.connect(_on_vitals_changed)
	EventBus.time_changed.connect(_on_time_changed)
	EventBus.weather_changed.connect(_on_weather_changed)
	EventBus.region_changed.connect(_on_region_changed)
	EventBus.interaction_prompt_changed.connect(_on_prompt_changed)
	EventBus.notification_pushed.connect(_on_notification)
	EventBus.inventory_changed.connect(_refresh_hotbar)
	EventBus.hotbar_selection_changed.connect(_on_hotbar_selected)
	EventBus.quest_updated.connect(_on_quest_updated)
	EventBus.progress_changed.connect(_on_progress_changed)
	EventBus.level_up.connect(_on_level_up)
	EventBus.waypoint_changed.connect(_on_waypoint_changed)
	EventBus.sleep_fade_requested.connect(_on_sleep_fade_requested)


func _panel(bg: Color = Color(0.045, 0.062, 0.075, 0.88), border: Color = Color(0.28, 0.35, 0.38, 0.72), radius: int = 10, pad: int = 10) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiKit.style(bg, border, radius, pad))
	return pc


func _bar(fill: Color, bg: Color = Color(0.10, 0.13, 0.14, 0.95)) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.max_value = 100.0
	pb.value = 100.0
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 8)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var f := StyleBoxFlat.new()
	f.bg_color = fill
	f.set_corner_radius_all(3)
	pb.add_theme_stylebox_override("fill", f)
	var b := StyleBoxFlat.new()
	b.bg_color = bg
	b.set_corner_radius_all(3)
	pb.add_theme_stylebox_override("background", b)
	return pb


func _build_ui() -> void:
	_mobile = GameManager.is_mobile_platform() or TouchControls.should_enable()
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_vignette = ColorRect.new()
	_vignette.set_anchors_preset(Control.PRESET_FULL_RECT)
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.color = Color(0.0, 0.0, 0.0, 0.0)
	_root.add_child(_vignette)

	_build_character_card()
	_build_top_center()
	_build_minimap_and_quest()
	_build_vitals()
	_build_hotbar()
	_build_prompt()
	_build_region_banner()
	_build_notifications()
	_build_reticle()
	if _mobile:
		get_viewport().size_changed.connect(_clamp_panels_to_viewport)
		call_deferred("_clamp_panels_to_viewport")


## Phone-only (7): keep every HUD panel inside the visible rect (854×480 fix).
## Edge anchors already track the viewport; this clamps any panel whose rect
## would still spill past the right/bottom edge after a resize.
func _clamp_panels_to_viewport() -> void:
	if not _mobile or not _root:
		return
	var vp := get_viewport().get_visible_rect().size
	for c: Control in [_player_card, _map_card, _quest_card, _quest_bar, _vitals_card, _location_pill]:
		if c == null:
			continue
		var r: Rect2 = c.get_global_rect()
		var dx := 0.0
		var dy := 0.0
		if r.end.x > vp.x:
			dx = vp.x - r.end.x
		if r.position.x + dx < 0.0:
			dx = -r.position.x
		if r.end.y > vp.y:
			dy = vp.y - r.end.y
		if dx != 0.0 or dy != 0.0:
			c.offset_left += dx
			c.offset_right += dx
			c.offset_top += dy
			c.offset_bottom += dy


func _build_character_card() -> void:
	var card := _panel(PANEL_BG_DEEP, Color(GOLD.r, GOLD.g, GOLD.b, 0.42), 11, 10)
	card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card.offset_left = 18
	card.offset_top = 16
	card.offset_right = 388
	card.offset_bottom = 154
	_player_card = card
	_root.add_child(card)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	card.add_child(hb)

	var portrait_frame := PanelContainer.new()
	_portrait_frame = portrait_frame
	portrait_frame.custom_minimum_size = Vector2(86, 104)
	portrait_frame.add_theme_stylebox_override("panel", UiKit.style(Color(0.03, 0.04, 0.045, 0.9), Color(0.55, 0.45, 0.28, 0.6), 7, 2))
	hb.add_child(portrait_frame)
	_portrait = Portrait.new()
	_portrait.custom_minimum_size = Vector2(82, 100)
	portrait_frame.add_child(_portrait)
	_portrait.setup("imon")

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 3)
	hb.add_child(vb)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	vb.add_child(name_row)

	_name_label = UiKit.label("Imon Khan", 17, UiKit.PARCHMENT, true)
	name_row.add_child(_name_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(spacer)

	var badge_panel := PanelContainer.new()
	badge_panel.add_theme_stylebox_override("panel", UiKit.style(Color(0.16, 0.13, 0.07, 0.95), Color(GOLD.r, GOLD.g, GOLD.b, 0.7), 5, 6))
	name_row.add_child(badge_panel)
	_level_badge = UiKit.label("LV 1", 11, GOLD, true)
	badge_panel.add_child(_level_badge)

	_title_label = UiKit.label("Village Survivor · Our Village", 10, UiKit.MUTED)
	vb.add_child(_title_label)

	var hp_row := HBoxContainer.new()
	hp_row.add_theme_constant_override("separation", 6)
	vb.add_child(hp_row)
	var hp_tag := UiKit.label("HP", 9, Color(0.58, 0.72, 0.58), true)
	hp_tag.custom_minimum_size = Vector2(20, 0)
	hp_row.add_child(hp_tag)
	_hp_bar = _bar(UiKit.GREEN)
	hp_row.add_child(_hp_bar)
	_hp_text = UiKit.label("100", 9, UiKit.MUTED)
	_hp_text.custom_minimum_size = Vector2(30, 0)
	_hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hp_row.add_child(_hp_text)

	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 6)
	vb.add_child(xp_row)
	var xp_tag := UiKit.label("XP", 9, GOLD_SOFT, true)
	xp_tag.custom_minimum_size = Vector2(20, 0)
	xp_row.add_child(xp_tag)
	_xp_bar = _bar(GOLD, Color(0.12, 0.11, 0.07, 0.95))
	_xp_bar.custom_minimum_size = Vector2(0, 6)
	xp_row.add_child(_xp_bar)
	_xp_text = UiKit.label("0 / 120", 9, UiKit.MUTED)
	_xp_text.custom_minimum_size = Vector2(54, 0)
	_xp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	xp_row.add_child(_xp_text)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 6)
	vb.add_child(footer)

	var coin_chip := PanelContainer.new()
	coin_chip.add_theme_stylebox_override("panel", UiKit.style(Color(0.14, 0.12, 0.07, 0.9), Color(GOLD.r, GOLD.g, GOLD.b, 0.28), 5, 5))
	footer.add_child(coin_chip)
	var coin_hb := HBoxContainer.new()
	coin_hb.add_theme_constant_override("separation", 4)
	coin_chip.add_child(coin_hb)
	var coin_dot := UiKit.label("●", 9, GOLD, true)
	coin_hb.add_child(coin_dot)
	_coins_label = UiKit.label("1,000", 10, GOLD, true)
	coin_hb.add_child(_coins_label)

	var rep_chip := PanelContainer.new()
	_rep_chip = rep_chip
	rep_chip.add_theme_stylebox_override("panel", UiKit.style(Color(0.07, 0.11, 0.13, 0.9), Color(UiKit.BLUE.r, UiKit.BLUE.g, UiKit.BLUE.b, 0.28), 5, 5))
	footer.add_child(rep_chip)
	var rep_hb := HBoxContainer.new()
	rep_hb.add_theme_constant_override("separation", 4)
	rep_chip.add_child(rep_hb)
	var rep_dot := UiKit.label("✦", 9, UiKit.BLUE, true)
	rep_hb.add_child(rep_dot)
	_rep_label = UiKit.label("0 REP", 10, UiKit.BLUE, true)
	rep_hb.add_child(_rep_label)

	if _mobile:
		# Phone player card: 252×84, portrait 52×64, no subtitle, no REP chip.
		card.offset_right = 18 + 252
		card.offset_bottom = 16 + 84
		card.add_theme_stylebox_override("panel", UiKit.style(PANEL_BG_DEEP, Color(GOLD.r, GOLD.g, GOLD.b, 0.42), 11, 6))
		portrait_frame.custom_minimum_size = Vector2(52, 64)
		_portrait.custom_minimum_size = Vector2(48, 60)
		_title_label.visible = false
		rep_chip.visible = false


func _build_top_center() -> void:
	_compass = _CompassStrip.new()
	_compass.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_compass.offset_left = -282
	_compass.offset_right = 282
	_compass.offset_top = 12
	_compass.offset_bottom = 44
	if _mobile:
		# Phone compass: 400 wide (clock is drawn inside its right end).
		_compass.offset_left = -200
		_compass.offset_right = 200
	_root.add_child(_compass)

	var pill := _panel(PANEL_BG, Color(GOLD.r, GOLD.g, GOLD.b, 0.30), 12, 12)
	_location_pill = pill
	pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	pill.offset_left = -284
	pill.offset_right = 284
	pill.offset_top = 50
	pill.offset_bottom = 116
	_root.add_child(pill)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	pill.add_child(hb)

	var loc_vb := VBoxContainer.new()
	loc_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loc_vb.add_theme_constant_override("separation", 1)
	hb.add_child(loc_vb)

	_location_title = UiKit.label("OUR VILLAGE", 17, UiKit.PARCHMENT, true)
	loc_vb.add_child(_location_title)
	_location_sub = UiKit.label("A Peaceful Village", 10, UiKit.MUTED)
	loc_vb.add_child(_location_sub)

	var sep := ColorRect.new()
	sep.color = Color(0.55, 0.48, 0.32, 0.42)
	sep.custom_minimum_size = Vector2(1, 0)
	hb.add_child(sep)

	var right_vb := VBoxContainer.new()
	right_vb.custom_minimum_size = Vector2(178, 0)
	right_vb.add_theme_constant_override("separation", 1)
	hb.add_child(right_vb)

	_clock_label = UiKit.label("Day 1 · 07:45", 12, UiKit.TEXT, true)
	_clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_vb.add_child(_clock_label)
	_weather_label = UiKit.label("Clear · 26°C", 10, UiKit.BLUE)
	_weather_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_vb.add_child(_weather_label)

	if _mobile:
		# Phone: location pill hidden entirely; clock moves into the compass.
		pill.visible = false
		_compass.clock_text = _clock_label.text


func _build_minimap_and_quest() -> void:
	var map_card := _panel(PANEL_BG, Color(GOLD.r, GOLD.g, GOLD.b, 0.34), 11, 8)
	map_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	map_card.offset_left = -254
	map_card.offset_right = -16
	map_card.offset_top = 16
	map_card.offset_bottom = 268
	_map_card = map_card
	if _mobile:
		# Phone minimap card: 180 wide, top-right below the pause button (y 78).
		map_card.offset_left = -196
		map_card.offset_top = 78
		map_card.offset_bottom = 78 + 202
	_root.add_child(map_card)

	var map_vb := VBoxContainer.new()
	map_vb.add_theme_constant_override("separation", 5)
	map_card.add_child(map_vb)

	var header := HBoxContainer.new()
	map_vb.add_child(header)
	var map_title := UiKit.label("LOCAL AREA", 10, GOLD_SOFT, true)
	header.add_child(map_title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var key := UiKit.keycap("M", GOLD)
	header.add_child(key)
	var open_hint := UiKit.label("MAP", 9, UiKit.MUTED)
	header.add_child(open_hint)

	var minimap := Minimap.new()
	minimap.custom_minimum_size = Vector2(210, 210)
	map_vb.add_child(minimap)

	if _mobile:
		# Phone: no "M" keycap, no "MAP" text; map viewport 156×156.
		key.visible = false
		open_hint.visible = false
		minimap.custom_minimum_size = Vector2(156, 156)

	var quest_card := _panel(PANEL_BG_DEEP, Color(0.55, 0.48, 0.32, 0.38), 11, 12)
	quest_card.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	quest_card.offset_left = -330
	quest_card.offset_right = -16
	quest_card.offset_top = 278
	quest_card.offset_bottom = 464
	_quest_card = quest_card
	_root.add_child(quest_card)

	var qvb := VBoxContainer.new()
	qvb.add_theme_constant_override("separation", 5)
	quest_card.add_child(qvb)

	var qhead := HBoxContainer.new()
	qhead.add_theme_constant_override("separation", 6)
	qvb.add_child(qhead)
	var diamond := UiKit.label("◆", 10, GOLD, true)
	qhead.add_child(diamond)
	_quest_chapter = UiKit.label("MAIN QUEST · CHAPTER 1", 10, GOLD, true)
	qhead.add_child(_quest_chapter)

	_quest_title = UiKit.label("Our Village Roots", 16, UiKit.PARCHMENT, true)
	qvb.add_child(_quest_title)

	_quest_obj = UiKit.label("Speak to Village Head Morol Karim near the Mosque.", 11, UiKit.TEXT)
	_quest_obj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_quest_obj.custom_minimum_size = Vector2(286, 0)
	qvb.add_child(_quest_obj)

	var rule := ColorRect.new()
	rule.color = Color(0.58, 0.48, 0.30, 0.32)
	rule.custom_minimum_size = Vector2(0, 1)
	qvb.add_child(rule)

	_quest_route = UiKit.label("◆ No route set — open the map [M]", 10, UiKit.BLUE)
	_quest_route.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	qvb.add_child(_quest_route)

	_quest_reward = UiKit.label("Reward · 130 XP  ·  75 coins  ·  +2 REP", 9, UiKit.MUTED)
	qvb.add_child(_quest_reward)

	if _mobile:
		# Phone: quest collapses to a 360×44 one-liner bar; tap toggles the
		# full card as an overlay below the bar. Route line drops the [M] hint.
		_quest_route.text = "◆ No route set — open the map"
		quest_card.visible = false
		quest_card.offset_top = 326
		quest_card.offset_bottom = 326 + 186
		_build_quest_bar()


## Phone only: collapsed quest one-liner (◆ Quest · Target · 280m, ellipsis).
func _build_quest_bar() -> void:
	_quest_bar = _panel(PANEL_BG_DEEP, Color(0.55, 0.48, 0.32, 0.38), 11, 10)
	_quest_bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_quest_bar.offset_left = -376
	_quest_bar.offset_right = -16
	_quest_bar.offset_top = 278
	_quest_bar.offset_bottom = 278 + 44
	_quest_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_quest_bar.gui_input.connect(_on_quest_bar_input)
	_root.add_child(_quest_bar)

	_quest_bar_label = UiKit.label("◆ Quest", 11, UiKit.PARCHMENT, true)
	_quest_bar_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_quest_bar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_quest_bar.add_child(_quest_bar_label)


func _on_quest_bar_input(event: InputEvent) -> void:
	var tapped := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		tapped = true
	elif event is InputEventScreenTouch and event.pressed:
		tapped = true
	if tapped:
		_quest_expanded = not _quest_expanded
		_quest_card.visible = _quest_expanded
		AudioManager.play_ui("ui_click", -10.0)


func _refresh_quest_bar() -> void:
	if not _mobile or not _quest_bar_label:
		return
	var title := _quest_title.text if _quest_title else "Quest"
	if _quest_distance != "":
		_quest_bar_label.text = "◆ %s · %s" % [title, _quest_distance]
	else:
		_quest_bar_label.text = "◆ %s" % title


func _build_vitals() -> void:
	var card := _panel(PANEL_BG, Color(0.35, 0.42, 0.38, 0.45), 11, 11)
	card.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	card.offset_left = 18
	card.offset_right = 328
	card.offset_top = -176
	card.offset_bottom = -18
	_vitals_card = card
	_root.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 5)
	card.add_child(vb)

	var header := HBoxContainer.new()
	_vitals_header = header
	vb.add_child(header)
	var title := UiKit.label("SURVIVAL VITALS", 10, UiKit.MUTED, true)
	header.add_child(title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sp)
	_day_label = UiKit.label("DAY 1", 9, GOLD_SOFT, true)
	header.add_child(_day_label)

	var bars_spec := [
		["stamina", "STAM", Color(0.94, 0.75, 0.28)],
		["hunger", "FOOD", Color(0.90, 0.52, 0.24)],
		["thirst", "WATER", Color(0.30, 0.70, 0.92)],
		["warmth", "WARM", Color(0.94, 0.48, 0.34)],
	]
	for spec in bars_spec:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var tag := UiKit.label(str(spec[1]), 8, Color(spec[2]).lerp(UiKit.TEXT, 0.25), true)
		tag.custom_minimum_size = Vector2(38, 0)
		row.add_child(tag)
		var b := _bar(spec[2])
		row.add_child(b)
		var value := UiKit.label("100", 9, UiKit.MUTED)
		value.custom_minimum_size = Vector2(26, 0)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		vb.add_child(row)
		_vitals_bars[spec[0]] = b
		_vitals_values[spec[0]] = value

	var status_rule := ColorRect.new()
	_vitals_status_rule = status_rule
	status_rule.color = Color(0.40, 0.45, 0.42, 0.28)
	status_rule.custom_minimum_size = Vector2(0, 1)
	vb.add_child(status_rule)

	_status_label = UiKit.label("Status · Steady", 10, Color(0.70, 0.84, 0.74))
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_status_label)

	if _mobile:
		# Phone vitals: compact 248×84 beside the joystick, 4 bars only —
		# header, numeric values and Status line hidden.
		card.offset_left = 224
		card.offset_right = 472
		card.offset_top = -102
		card.offset_bottom = -18
		card.add_theme_stylebox_override("panel", UiKit.style(PANEL_BG, Color(0.35, 0.42, 0.38, 0.45), 11, 6))
		header.visible = false
		status_rule.visible = false
		_status_label.visible = false
		for k in _vitals_values.keys():
			(_vitals_values[k] as Label).visible = false


func _build_hotbar() -> void:
	var wrap := VBoxContainer.new()
	wrap.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	wrap.offset_left = -320
	wrap.offset_right = 320
	wrap.offset_top = -132
	wrap.offset_bottom = -16
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(wrap)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 6)
	wrap.add_child(row)

	for i in range(8):
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(48, 48) if _mobile else Vector2(58, 58)
		slot.add_theme_stylebox_override("panel", UiKit.style(Color(0.055, 0.07, 0.075, 0.9), Color(0.32, 0.36, 0.36, 0.6), 7, 2))
		row.add_child(slot)

		var box := Control.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_child(box)

		var icon := ItemIcon.new()
		icon.setup("", 28 if _mobile else 34)
		icon.set_anchors_preset(Control.PRESET_CENTER)
		icon.offset_left = -17
		icon.offset_right = 17
		icon.offset_top = -17
		icon.offset_bottom = 17
		box.add_child(icon)

		var key_lbl := UiKit.label(str(i + 1), 9, Color(0.70, 0.74, 0.72), true)
		key_lbl.visible = not _mobile  # phone: no PC number badges
		key_lbl.set_anchors_preset(Control.PRESET_TOP_LEFT)
		key_lbl.offset_left = 5
		key_lbl.offset_top = 2
		box.add_child(key_lbl)

		var count_lbl := UiKit.label("", 10, Color(1.0, 0.90, 0.64), true)
		count_lbl.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		count_lbl.offset_left = -34
		count_lbl.offset_top = -18
		count_lbl.offset_right = -4
		count_lbl.offset_bottom = -2
		count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		box.add_child(count_lbl)

		var name_lbl := UiKit.label("", 7, UiKit.MUTED)
		name_lbl.visible = not _mobile  # phone: no name micro-labels
		name_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		name_lbl.offset_left = 3
		name_lbl.offset_right = -3
		name_lbl.offset_top = -14
		name_lbl.offset_bottom = -2
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		box.add_child(name_lbl)

		_hotbar_slots.append({"panel": slot, "icon": icon, "count": count_lbl, "name": name_lbl})

	if not _mobile:
		# PC-only key-hint line — never shown on touch.
		var hint := UiKit.label(
			"[M] Map   ·   [J] Journal   ·   [TAB] Pack & Craft   ·   [B] Build   ·   [V] Camera   ·   [F] Light",
			9, Color(0.76, 0.80, 0.80, 0.82)
		)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wrap.add_child(hint)


func _build_prompt() -> void:
	_prompt_box = _panel(Color(0.035, 0.05, 0.055, 0.94), Color(GOLD.r, GOLD.g, GOLD.b, 0.62), 9, 10)
	_prompt_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_prompt_box.offset_left = -300
	_prompt_box.offset_right = 300
	_prompt_box.offset_top = -196
	_prompt_box.offset_bottom = -146
	_prompt_box.visible = false
	_prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_prompt_box)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	_prompt_box.add_child(vb)
	_prompt_main = UiKit.label("", 13, UiKit.PARCHMENT, true)
	_prompt_main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_prompt_main)
	_prompt_sub = UiKit.label("", 10, UiKit.MUTED)
	_prompt_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_prompt_sub)


func _build_region_banner() -> void:
	_region_box = _panel(Color(0.03, 0.045, 0.05, 0.9), Color(GOLD.r, GOLD.g, GOLD.b, 0.65), 9, 10)
	_region_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_region_box.offset_left = -210
	_region_box.offset_right = 210
	_region_box.offset_top = 126
	_region_box.offset_bottom = 184
	_region_box.visible = false
	_root.add_child(_region_box)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	_region_box.add_child(vb)
	_region_title = UiKit.label("", 17, UiKit.PARCHMENT, true)
	_region_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_region_title)
	_region_sub = UiKit.label("", 10, UiKit.MUTED)
	_region_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_region_sub)


func _build_notifications() -> void:
	_notif_box = VBoxContainer.new()
	_notif_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_notif_box.offset_left = -332
	_notif_box.offset_right = -16
	_notif_box.offset_top = 474
	_notif_box.offset_bottom = 820
	if _mobile:
		# Phone: notifications start below the quest bar (y 348), width 260.
		_notif_box.offset_left = -276
		_notif_box.offset_top = 348
		_notif_box.offset_bottom = 348 + 200
	_notif_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notif_box.add_theme_constant_override("separation", 5)
	_root.add_child(_notif_box)


func _build_reticle() -> void:
	var dot := _Reticle.new()
	dot.set_anchors_preset(Control.PRESET_CENTER)
	dot.custom_minimum_size = Vector2(8, 8)
	dot.offset_left = -4
	dot.offset_right = 4
	dot.offset_top = -4
	dot.offset_bottom = 4
	_root.add_child(dot)

	_fps_label = UiKit.label("", 10, Color(0.75, 0.92, 0.68), true)
	_fps_label.position = Vector2(18, 224)
	_fps_label.visible = GameManager.show_fps
	_root.add_child(_fps_label)

	_sleep_curtain = ColorRect.new()
	_sleep_curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sleep_curtain.color = Color(0.01, 0.015, 0.02, 0.0)
	_sleep_curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sleep_curtain.visible = false
	_root.add_child(_sleep_curtain)

	_sleep_label = UiKit.label("", 22, UiKit.PARCHMENT, true)
	_sleep_label.set_anchors_preset(Control.PRESET_CENTER)
	_sleep_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sleep_label.offset_left = -260
	_sleep_label.offset_right = 260
	_sleep_label.offset_top = -22
	_sleep_label.offset_bottom = 22
	_sleep_curtain.add_child(_sleep_label)


func _process(delta: float) -> void:
	if not _root.visible:
		return
	if _region_timer > 0.0:
		_region_timer -= delta
		if _region_timer <= 0.0:
			_region_box.visible = false

	if GameManager.player:
		var yaw: float = GameManager.player.yaw
		_compass.yaw = yaw
		_compass.queue_redraw()

	_route_timer -= delta
	if _route_timer <= 0.0:
		_route_timer = 0.30
		_update_route_line()
		if _fps_label:
			_fps_label.visible = GameManager.show_fps
			if GameManager.show_fps:
				_fps_label.text = "%d FPS · %s" % [Engine.get_frames_per_second(), GameManager.graphics_preset.to_upper()]


func _on_sleep_fade_requested(duration: float, message: String) -> void:
	if not _sleep_curtain:
		return
	_sleep_curtain.visible = true
	_sleep_curtain.color.a = 0.0
	_sleep_label.text = message
	_sleep_label.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_sleep_curtain, "color:a", 0.94, 0.35)
	tw.parallel().tween_property(_sleep_label, "modulate:a", 1.0, 0.35)
	tw.tween_interval(maxf(0.25, duration - 0.7))
	tw.tween_property(_sleep_curtain, "color:a", 0.0, 0.45)
	tw.parallel().tween_property(_sleep_label, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func(): _sleep_curtain.visible = false)


func _on_game_started() -> void:
	_root.visible = true
	var p := GameManager.player
	if p:
		if p.progress:
			_on_progress_changed(p.progress.level, p.progress.xp, p.progress.xp_to_next(), p.progress.coins, p.progress.reputation)
		if p.vitals:
			p.vitals.emit_now()
		_refresh_hotbar()
		_on_quest_updated("", GameManager.get_current_quest()["title"], GameManager.get_current_quest()["objective"], false)
		_on_time_changed(TimeWeather.current_hour, TimeWeather.current_day)
		var reg: Dictionary = {}
		if p.get("_world_ref") and p._world_ref.has_method("get_region_at"):
			reg = p._world_ref.get_region_at(p.global_position.x, p.global_position.z)
		if not reg.is_empty():
			_location_title.text = str(reg.get("name", "OUR VILLAGE")).to_upper()
			_location_sub.text = str(reg.get("subtitle", "A Peaceful Village"))


func _on_progress_changed(level: int, xp: float, xp_to_next: float, coins: int, reputation: int) -> void:
	_level_badge.text = "LV %d" % level
	_hp_bar.max_value = 100.0
	_xp_bar.max_value = maxf(1.0, xp_to_next)
	_xp_bar.value = xp
	_xp_text.text = "%d / %d" % [int(round(xp)), int(round(xp_to_next))]
	_coins_label.text = _format_number(coins)
	_rep_label.text = "%d REP" % reputation
	_title_label.text = "Village Survivor · Level %d" % level


func _on_level_up(level: int) -> void:
	var t := create_tween()
	t.tween_property(_level_badge, "modulate", Color(1.6, 1.3, 0.7), 0.12)
	t.tween_property(_level_badge, "modulate", Color.WHITE, 0.45)
	EventBus.notification_pushed.emit("Level %d — carrying capacity and gather luck increased." % level, "quest")


func _on_vitals_changed(v: Dictionary) -> void:
	if v.has("health"):
		var hp := float(v["health"])
		_hp_bar.value = hp
		_hp_text.text = "%d" % int(round(hp))
		if hp < 32.0:
			_hp_bar.modulate = Color(1.0, 0.8, 0.8)
		else:
			_hp_bar.modulate = Color.WHITE

	for k in _vitals_bars.keys():
		if v.has(k):
			var value := float(v[k])
			(_vitals_bars[k] as ProgressBar).value = value
			(_vitals_values[k] as Label).text = "%d" % int(round(value))

	var tags: Array[String] = []
	if v.get("near_fire", false):
		tags.append("Near fire")
	if v.get("in_shelter", false):
		tags.append("Sheltered")
	if float(v.get("wetness", 0.0)) > 20.0:
		tags.append("Wet %d%%" % int(v["wetness"]))
	if float(v.get("sickness", 0.0)) > 8.0:
		tags.append("Sick")
	if tags.is_empty():
		tags.append("Steady")
	_status_label.text = "Status · " + "  ·  ".join(tags)

	var hp2 := float(v.get("health", 100.0))
	var warmth := float(v.get("warmth", 100.0))
	if hp2 < 32.0:
		_vignette.color = Color(0.62, 0.04, 0.04, clampf((32.0 - hp2) / 58.0, 0.0, 0.34))
	elif warmth < 32.0:
		_vignette.color = Color(0.12, 0.38, 0.68, clampf((32.0 - warmth) / 58.0, 0.0, 0.27))
	else:
		_vignette.color = Color(0.0, 0.0, 0.0, 0.0)


func _on_time_changed(_hour: float, day: int) -> void:
	_clock_label.text = "Day %d · %s" % [day, TimeWeather.get_formatted_time()]
	if _mobile and _compass:
		_compass.clock_text = _clock_label.text
	_weather_label.text = "%s · %d°C" % [TimeWeather.current_weather, int(round(TimeWeather.ambient_temp_c))]
	_day_label.text = "DAY %d" % day


func _on_weather_changed(_w: String, _r: float, _wind: float) -> void:
	_on_time_changed(TimeWeather.current_hour, TimeWeather.current_day)


func _on_region_changed(rname: String, sub: String) -> void:
	_region_title.text = rname
	_region_sub.text = sub
	_region_box.visible = true
	_region_timer = 4.2
	_location_title.text = rname.to_upper()
	_location_sub.text = sub


func _on_prompt_changed(prompt: String, sub: String, vis: bool) -> void:
	_prompt_box.visible = vis
	_prompt_main.text = prompt
	_prompt_sub.text = sub
	_prompt_sub.visible = sub != ""


func _on_quest_updated(_qid: String, title: String, objective: String, completed: bool) -> void:
	var chapter := clampi(GameManager.quest_stage + 1, 1, GameManager.quests.size())
	_quest_chapter.text = "MAIN QUEST · CHAPTER %d" % chapter
	_quest_title.text = title
	_quest_obj.text = objective
	_quest_reward.visible = not completed
	_quest_reward.text = "Reward · 130 XP  ·  75 coins  ·  +2 REP"
	_refresh_quest_bar()
	_update_route_line()


func _on_waypoint_changed(_world_pos: Vector3, label: String) -> void:
	_last_waypoint_label = label
	_update_route_line()


func _update_route_line() -> void:
	if not _quest_route or not _root.visible:
		return
	if not GameManager.player:
		return
	var pos: Vector3 = GameManager.player.global_position
	var parts: Array[String] = []

	_quest_distance = ""
	if GameManager.waypoint != Vector3.INF:
		var d := Vector2(GameManager.waypoint.x - pos.x, GameManager.waypoint.z - pos.z).length()
		var label := GameManager.waypoint_label if GameManager.waypoint_label != "" else "Map marker"
		parts.append("◆ %s · %s" % [label, _distance_text(d)])
		_quest_distance = _distance_text(d)
	else:
		var q := Cartography.get_quest_poi()
		if not q.is_empty():
			var qpos: Vector3 = q["pos"]
			var d2 := Vector2(qpos.x - pos.x, qpos.z - pos.z).length()
			parts.append("◇ Objective · %s" % _distance_text(d2))
			_quest_distance = _distance_text(d2)

	if not parts.is_empty():
		_quest_route.text = "     ".join(parts)
	elif _mobile:
		_quest_route.text = "◆ Open the map to set a route"
	else:
		_quest_route.text = "◆ Open the map [M] to set a route"
	_refresh_quest_bar()


func _distance_text(d: float) -> String:
	if d < 6.0:
		return "arrived"
	if d > 1000.0:
		return "%.1f km" % (d / 1000.0)
	return "%d m" % int(round(d))


func _on_hotbar_selected(_idx: int) -> void:
	_refresh_hotbar()


func _refresh_hotbar() -> void:
	var p := GameManager.player
	if not p or not p.inventory:
		return
	for i in range(8):
		var slot: Dictionary = p.inventory.slots[i]
		var id: String = str(slot["id"])
		var cnt := int(slot["count"])
		var entry: Dictionary = _hotbar_slots[i]
		(entry["icon"] as ItemIcon).setup(id, 28 if _mobile else 34)
		(entry["count"] as Label).text = ("×%d" % cnt) if cnt > 1 else ""
		(entry["name"] as Label).text = ItemDatabase.get_item_name(id) if id != "" else ""
		(entry["panel"] as Control).tooltip_text = (ItemDatabase.get_item_name(id) if id != "" else "Empty slot") + "  ·  press %d" % (i + 1)
		var active: bool = (i == int(p.inventory.selected_hotbar))
		var border := GOLD if active else Color(0.32, 0.36, 0.36, 0.55)
		var bg := Color(0.12, 0.13, 0.10, 0.96) if active else Color(0.055, 0.07, 0.075, 0.9)
		(entry["panel"] as PanelContainer).add_theme_stylebox_override("panel", UiKit.style(bg, border, 7, 2, 2 if active else 1))


func _on_notification(msg: String, kind: String) -> void:
	var col := Color(0.58, 0.80, 0.94)
	var glyph := "•"
	if kind == "quest":
		col = GOLD
		glyph = "◆"
	elif kind == "craft":
		col = UiKit.GREEN
		glyph = "✦"
	elif kind == "warn" or kind == "danger":
		col = Color(0.96, 0.46, 0.38)
		glyph = "!"
	elif kind == "info":
		col = Color(0.72, 0.82, 0.84)

	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UiKit.style(Color(0.035, 0.05, 0.055, 0.92), Color(col.r, col.g, col.b, 0.45), 7, 8))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 7)
	pc.add_child(hb)
	var icon := UiKit.label(glyph, 11, col, true)
	hb.add_child(icon)
	var lbl := UiKit.label(msg, 10, col.lerp(UiKit.TEXT, 0.35))
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.custom_minimum_size = Vector2(200, 0) if _mobile else Vector2(260, 0)
	hb.add_child(lbl)

	_notif_box.add_child(pc)
	_notif_box.move_child(pc, 0)
	while _notif_box.get_child_count() > (3 if _mobile else 5):
		# FIX (v1.0 audit): remove_child BEFORE queue_free — queue_free is deferred,
		# so counting children inside this loop never decreased and the game froze
		# in an infinite loop on the 6th rapid notification.
		var oldest := _notif_box.get_child(_notif_box.get_child_count() - 1)
		_notif_box.remove_child(oldest)
		oldest.queue_free()

	pc.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(pc, "modulate:a", 1.0, 0.18)
	tw.tween_interval(4.1)
	tw.tween_property(pc, "modulate:a", 0.0, 0.4)
	tw.tween_callback(pc.queue_free)


func _format_number(v: int) -> String:
	var s := str(v)
	var out := ""
	var count := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		count += 1
		if count % 3 == 0 and i > 0:
			out = "," + out
	return out


class _CompassStrip extends Control:
	var yaw: float = 0.0
	var clock_text: String = ""  # phone only: clock drawn inside the right end

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := size.x
		var h := size.y
		draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.03, 0.045, 0.05, 0.72))
		draw_line(Vector2(0, h - 1), Vector2(w, h - 1), Color(0.86, 0.70, 0.40, 0.35), 1.0)
		var heading := fposmod(rad_to_deg(-yaw), 360.0)
		var center_x := w * 0.5
		var half_span := 62.0
		var font := UiKit.font(true)
		var labels := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}

		for deg in range(0, 360, 5):
			var diff := wrapf(float(deg) - heading, -180.0, 180.0)
			if absf(diff) > half_span:
				continue
			var x := center_x + (diff / half_span) * (w * 0.5 - 14.0)
			var major := deg % 45 == 0
			var mid := deg % 15 == 0
			var tick_h := 12.0 if major else (8.0 if mid else 4.0)
			var col := Color(0.95, 0.88, 0.70, 0.92) if major else Color(0.62, 0.67, 0.68, 0.55)
			draw_line(Vector2(x, h - 2), Vector2(x, h - 2 - tick_h), col, 1.2)
			if major and labels.has(deg):
				var txt: String = labels[deg]
				var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
				var tc := Color(0.98, 0.90, 0.70, 0.95) if deg % 90 == 0 else Color(0.78, 0.80, 0.76, 0.9)
				draw_string(font, Vector2(x - tw * 0.5, h - 18), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, tc)

		if clock_text != "":
			var cw := font.get_string_size(clock_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
			# Mask the tick labels underneath so the clock stays legible.
			draw_rect(Rect2(w - cw - 11.0, 1, cw + 10.0, 14), Color(0.03, 0.045, 0.05, 0.92))
			draw_string(font, Vector2(w - cw - 6.0, 12), clock_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.90, 0.92, 0.90, 0.95))

		# Center marker.
		draw_colored_polygon(PackedVector2Array([
			Vector2(center_x - 5, h - 1), Vector2(center_x + 5, h - 1), Vector2(center_x, h - 8)
		]), Color(0.96, 0.78, 0.38))
		draw_circle(Vector2(center_x, 5), 2.2, Color(0.96, 0.78, 0.38, 0.9))


class _Reticle extends Control:
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var c := size * 0.5
		draw_circle(c, 2.0, Color(1, 1, 1, 0.78))
		draw_arc(c, 4.0, 0.0, TAU, 16, Color(0.02, 0.04, 0.05, 0.55), 1.0, true)
