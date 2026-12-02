extends CanvasLayer
## Nento Village menus: illustrated world map, pack/crafting, character journal,
## village shop, typewriter dialogue, title screen, pause and death screens.

const PlayerInventory := preload("res://entities/player/player_inventory.gd")
const UiKit := preload("res://ui/common/ui_kit.gd")
const ItemIcon := preload("res://ui/common/item_icon.gd")
const Portrait := preload("res://ui/common/portrait.gd")
const WorldMapCanvas := preload("res://ui/map/world_map_canvas.gd")

var _title_panel: Control
var _inv_panel: Control
var _map_panel: Control
var _journal_panel: Control
var _shop_panel: Control
var _dialogue_panel: Control
var _pause_panel: Control
var _death_panel: Control

var _title_help: Label
var _title_continue: Button

var _inv_grid: GridContainer
var _inv_hotbar_row: HBoxContainer
var _inv_weight_lbl: Label
var _inv_coins_lbl: Label
var _inv_craft_list: VBoxContainer
var _inv_build_list: VBoxContainer
var _selected_swap_slot: int = -1

var _map_canvas: Control
var _map_waypoint_lbl: Label
var _map_quest_lbl: Label
var _map_location_list: VBoxContainer
var _map_region_lbl: Label

var _journal_left: VBoxContainer
var _journal_right: VBoxContainer

var _shop_panel_title: Label
var _shop_coins_lbl: Label
var _shop_list: VBoxContainer
var _shop_status: Label
var _shop_mode: String = "buy"
var _shop_stock: Array[Dictionary] = []
var _shop_sell_prices: Dictionary = {}
var _shop_buy_tab: Button
var _shop_sell_tab: Button

var _dlg_portrait: Control
var _dlg_title: Label
var _dlg_sub: Label
var _dlg_body: Label
var _dlg_opts: VBoxContainer
var _dlg_tween: Tween

var _death_reason_lbl: Label
var _death_stats_lbl: Label
var _preset_btns: Dictionary = {}
var _title_preset_btns: Dictionary = {}
var _fsr_sl: HSlider
var _fsr_lbl: Label


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_title_menu()
	_build_inventory_menu()
	_build_map_menu()
	_build_journal_menu()
	_build_shop_menu()
	_build_dialogue_menu()
	_build_pause_menu()
	_build_death_menu()

	EventBus.inventory_changed.connect(_on_inventory_changed)
	EventBus.progress_changed.connect(_on_progress_changed)
	EventBus.dialogue_requested.connect(_on_dialogue_requested)
	EventBus.player_died.connect(_on_player_died)
	EventBus.shop_requested.connect(_on_shop_requested)
	EventBus.waypoint_changed.connect(_on_waypoint_changed)
	EventBus.map_open_requested.connect(_on_map_requested)
	EventBus.graphics_preset_changed.connect(_on_graphics_preset_changed)


func _new_overlay(dim: float = 0.62) -> Control:
	var panel := Control.new()
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.visible = false
	add_child(panel)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.012, 0.018, 0.022, dim)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.add_child(shade)
	return panel


func _card(parent: Control, width: float, height: float, accent: Color = Color(0.28, 0.35, 0.38, 0.72)) -> PanelContainer:
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	card.offset_left = -width * 0.5
	card.offset_right = width * 0.5
	card.offset_top = -height * 0.5
	card.offset_bottom = height * 0.5
	card.add_theme_stylebox_override("panel", UiKit.style(Color(0.045, 0.060, 0.070, 0.975), accent, 14, 20))
	parent.add_child(card)
	return card


func _section(text: String, color: Color = Color(0.96, 0.78, 0.38)) -> Label:
	var lbl := UiKit.label(text, 10, color, true)
	lbl.add_theme_constant_override("outline_size", 0)
	return lbl


func _rule(color: Color = Color(0.48, 0.42, 0.30, 0.35)) -> ColorRect:
	var rect := ColorRect.new()
	rect.color = color
	rect.custom_minimum_size = Vector2(0, 1)
	return rect


func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if GameManager.state == GameManager.GameState.MENU or GameManager.state == GameManager.GameState.DEAD:
		return

	if event.is_action_pressed("pause"):
		if _dialogue_panel.visible:
			_close_dialogue()
		elif _shop_panel.visible:
			_toggle_shop(false)
		elif _journal_panel.visible:
			_toggle_journal(false)
		elif _inv_panel.visible:
			_toggle_inventory(false)
		elif _map_panel.visible:
			_toggle_map(false)
		elif _pause_panel.visible:
			_toggle_pause(false)
		else:
			_toggle_pause(true)
		get_viewport().set_input_as_handled()
		return

	if _dialogue_panel.visible or _shop_panel.visible or _pause_panel.visible:
		return

	if event.is_action_pressed("toggle_inventory"):
		var open := not _inv_panel.visible
		_toggle_map(false)
		_toggle_journal(false)
		_toggle_inventory(open)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_map"):
		var open := not _map_panel.visible
		_toggle_inventory(false)
		_toggle_journal(false)
		_toggle_map(open)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_journal"):
		var open := not _journal_panel.visible
		_toggle_inventory(false)
		_toggle_map(false)
		_toggle_journal(open)
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------------------
# Title screen
# ---------------------------------------------------------------------------

func _build_title_menu() -> void:
	_title_panel = Control.new()
	_title_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_title_panel)

	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015, 0.022, 0.026, 0.42)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	_title_panel.add_child(shade)

	# Left title column.
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	card.offset_left = 72
	card.offset_right = 760
	card.offset_top = -318
	card.offset_bottom = 320
	card.add_theme_stylebox_override("panel", UiKit.style(Color(0.035, 0.050, 0.058, 0.86), Color(0.80, 0.66, 0.38, 0.55), 6, 32))
	_title_panel.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var eyebrow := UiKit.label("A VALLEY SURVIVAL CHRONICLE", 11, UiKit.GOLD, true)
	vb.add_child(eyebrow)

	var title := UiKit.label("NENTO VILLAGE", 46, UiKit.PARCHMENT, true)
	vb.add_child(title)

	var subtitle := UiKit.label("One valley. Two worlds. One survivor.", 15, Color(0.80, 0.84, 0.82))
	vb.add_child(subtitle)

	vb.add_child(_rule(Color(0.72, 0.58, 0.34, 0.55)))

	var blurb := UiKit.label(
		"The monsoon has broken the bridge road. Our Village is short on bamboo, medicine and hands.\n" +
		"Play as Imon Khan: gather, build, barter, cross the river, and stitch the valley back together.",
		12, Color(0.78, 0.82, 0.81)
	)
	blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	blurb.custom_minimum_size = Vector2(620, 0)
	vb.add_child(blurb)

	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 7)
	chips.add_theme_constant_override("v_separation", 6)
	vb.add_child(chips)
	for text in ["1.6 km open valley", "6 story chapters", "Monsoon & day cycle", "Village economy"]:
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", UiKit.style(Color(0.10, 0.12, 0.11, 0.8), Color(0.42, 0.40, 0.30, 0.5), 5, 6))
		chip.add_child(UiKit.label(text, 9, Color(0.78, 0.80, 0.74)))
		chips.add_child(chip)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	vb.add_child(spacer)

	var start_btn := UiKit.button("BEGIN A NEW LIFE IN NENTO", 46, UiKit.GOLD)
	start_btn.pressed.connect(func():
		AudioManager.play_ui("ui_click")
		_title_panel.visible = false
		GameManager.start_new_game()
	)
	vb.add_child(start_btn)

	var save := _read_save_summary()
	if not save.is_empty():
		_title_continue = UiKit.button("CONTINUE · DAY %d · LEVEL %d" % [int(save.get("day", 1)), int(save.get("level", 1))], 42, UiKit.BLUE)
		_title_continue.pressed.connect(func():
			AudioManager.play_ui("ui_click")
			_title_panel.visible = false
			if not SaveManager.load_game():
				GameManager.start_new_game()
		)
		vb.add_child(_title_continue)

	var help_btn := UiKit.button("HOW TO SURVIVE", 36, Color(0.55, 0.65, 0.62))
	help_btn.pressed.connect(func():
		AudioManager.play_ui("ui_click")
		_title_help.visible = not _title_help.visible
	)
	vb.add_child(help_btn)

	var help_text: String = ("WASD move · Shift sprint · C crouch · E interact · LMB gather/use · R rotate build\n" +
		"Tab pack & craft · B build · J journal · M map · V camera · F flashlight · Esc pause\n" +
		"Gather bamboo and herbs, boil water, cook food, then trade with Rahim and Tariq.")
	if DisplayServer.is_touchscreen_available():
		help_text = ("Left stick move · Drag right side to look · USE gather · E interact · RUN sprint\n" +
			"PACK craft & eat · MAP world map · Plant rice at a Farm Plot, fish at the pond pier.\n" +
			"Boil water, cook food, then trade with Rahim and Tariq.")
	_title_help = UiKit.label(help_text, 10, Color(0.76, 0.82, 0.78))
	_title_help.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_help.visible = false
	vb.add_child(_title_help)

	var gfx_row := HBoxContainer.new()
	gfx_row.add_theme_constant_override("separation", 6)
	vb.add_child(gfx_row)
	var glbl := UiKit.label("GRAPHICS:", 10, UiKit.GOLD_SOFT, true)
	glbl.custom_minimum_size = Vector2(78, 0)
	gfx_row.add_child(glbl)
	for preset_name in ["Low", "Medium", "High"]:
		var pb := UiKit.button(preset_name.to_upper(), 30, UiKit.GOLD if GameManager.graphics_preset == preset_name else Color(0.45, 0.50, 0.50))
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.pressed.connect(func():
			AudioManager.play_ui("ui_click")
			# B3 (v1.0.2): go through the canonical set_quality_mode() —
			# calling set_graphics_preset() directly left quality_mode
			# stale, so this menu and the Settings panel desynced.
			GameManager.set_quality_mode(preset_name)
		)
		gfx_row.add_child(pb)
		_title_preset_btns[preset_name] = pb

	var quit_btn := UiKit.button("QUIT TO DESKTOP", 34, Color(0.52, 0.46, 0.42))
	quit_btn.pressed.connect(func(): get_tree().quit())
	vb.add_child(quit_btn)

	# Right field-notes card.
	var notes := PanelContainer.new()
	notes.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	notes.offset_left = -430
	notes.offset_right = -70
	notes.offset_top = -196
	notes.offset_bottom = 196
	notes.add_theme_stylebox_override("panel", UiKit.style(Color(0.030, 0.043, 0.050, 0.80), Color(0.34, 0.42, 0.40, 0.48), 6, 22))
	_title_panel.add_child(notes)

	var nvb := VBoxContainer.new()
	nvb.add_theme_constant_override("separation", 8)
	notes.add_child(nvb)
	nvb.add_child(_section("FIELD NOTES · NENTO VALLEY"))
	nvb.add_child(_rule())

	for entry in [
		["OUR VILLAGE", "Mosque, tea stall, pond, bamboo grove and six homesteads. Barter with Rahim, Farida, Nabil and Salim."],
		["VALLEY TOWN", "Fountain plaza, open-air bazaar and the warehouse depot across the concrete bridge. Tariq keeps a stall."],
		["THE WILDS", "Paddy terraces, northern forest, boars and raiders. Salvage radio parts for the village relay."],
	]:
		var head := UiKit.label(str(entry[0]), 11, UiKit.GOLD_SOFT, true)
		nvb.add_child(head)
		var body := UiKit.label(str(entry[1]), 10, Color(0.74, 0.79, 0.78))
		body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.custom_minimum_size = Vector2(292, 0)
		nvb.add_child(body)

	var bottom_sp := Control.new()
	bottom_sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nvb.add_child(bottom_sp)
	var tip := UiKit.label("Tip · The minimap is clickable. Set a route, then follow the gold marker.", 9, Color(0.62, 0.72, 0.68))
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nvb.add_child(tip)


func _read_save_summary() -> Dictionary:
	if not SaveManager.has_save():
		return {}
	var f := FileAccess.open("user://nento_village_save.json", FileAccess.READ)
	if not f:
		return {}
	var raw_text := f.get_as_text()
	f.close()
	# F1 (v1.0.2): a corrupt/truncated save must degrade silently to {} —
	# never log an ERROR and never crash the title screen.
	# Do NOT use JSON.parse_string() here: in Godot 4.7 it ERR_PRINTs
	# "Parse JSON failed" on bad input before returning null (verified
	# headless). A JSON instance's parse() instead returns an Error code
	# silently, so check that code first, then typeof() every level —
	# a valid JSON value that is not a Dictionary (or whose nested
	# "player" / "progress" values are not Dictionaries) is "no save".
	if raw_text.strip_edges().is_empty():
		return {}
	var json := JSON.new()
	if json.parse(raw_text) != OK:
		return {}
	var parsed: Variant = json.data
	if typeof(parsed) != TYPE_DICTIONARY:
		return {}
	var pdata: Dictionary = {}
	var raw_player: Variant = parsed.get("player", {})
	if typeof(raw_player) == TYPE_DICTIONARY:
		pdata = raw_player
	var prog: Dictionary = {}
	var raw_prog: Variant = pdata.get("progress", {})
	if typeof(raw_prog) == TYPE_DICTIONARY:
		prog = raw_prog
	return {
		"day": int(parsed.get("day", 1)),
		"level": int(prog.get("level", 1)),
		"coins": int(prog.get("coins", 0)),
	}


# ---------------------------------------------------------------------------
# Inventory, crafting and building
# ---------------------------------------------------------------------------

func _build_inventory_menu() -> void:
	_inv_panel = _new_overlay(0.70)
	var card := _card(_inv_panel, 1240, 780, Color(0.55, 0.50, 0.38, 0.65))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vb.add_child(header)
	var title := UiKit.label("PACK & FIELD KIT", 20, UiKit.PARCHMENT, true)
	header.add_child(title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sp)
	_inv_weight_lbl = UiKit.label("0.0 / 38 kg", 11, UiKit.MUTED)
	header.add_child(_inv_weight_lbl)
	_inv_coins_lbl = UiKit.label("● 1,000", 13, UiKit.GOLD, true)
	header.add_child(_inv_coins_lbl)
	var close_btn := UiKit.button("CLOSE  [TAB]", 32, Color(0.55, 0.50, 0.38))
	close_btn.pressed.connect(func(): _toggle_inventory(false))
	header.add_child(close_btn)

	vb.add_child(_rule())

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(body)

	# Left: quick slots + pack grid.
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(690, 0)
	left.add_theme_constant_override("separation", 7)
	body.add_child(left)

	var quick_head := HBoxContainer.new()
	left.add_child(quick_head)
	quick_head.add_child(_section("QUICK SLOTS · 1–8", UiKit.GOLD_SOFT))
	var qsp := Control.new()
	qsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quick_head.add_child(qsp)
	quick_head.add_child(UiKit.label("Click a pack slot, then another, to swap.", 9, UiKit.MUTED))

	_inv_hotbar_row = HBoxContainer.new()
	_inv_hotbar_row.add_theme_constant_override("separation", 5)
	left.add_child(_inv_hotbar_row)

	var grid_head := HBoxContainer.new()
	left.add_child(grid_head)
	grid_head.add_child(_section("BACKPACK · 24 SLOTS", Color(0.62, 0.72, 0.68)))
	var gsp := Control.new()
	gsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_head.add_child(gsp)
	var sort_btn := UiKit.button("SORT BACKPACK", 28, UiKit.GREEN)
	sort_btn.pressed.connect(func():
		if GameManager.player:
			GameManager.player.inventory.sort_slots()
			AudioManager.play_ui("ui_click")
	)
	grid_head.add_child(sort_btn)

	_inv_grid = GridContainer.new()
	_inv_grid.columns = 6
	_inv_grid.add_theme_constant_override("h_separation", 7)
	_inv_grid.add_theme_constant_override("v_separation", 7)
	left.add_child(_inv_grid)

	var tip := UiKit.label("Right-click a consumable or bandage to use it. Hotbar slots 1–8 are always equipped to the number keys.", 9, UiKit.MUTED)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(tip)

	# Right: crafting and building.
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	body.add_child(right)

	var craft_head := HBoxContainer.new()
	right.add_child(craft_head)
	craft_head.add_child(_section("CRAFTING & COOKING", UiKit.GREEN))
	var csp := Control.new()
	csp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	craft_head.add_child(csp)
	craft_head.add_child(UiKit.label("Lit fire required for cooked food", 9, UiKit.MUTED))

	var craft_scroll := ScrollContainer.new()
	craft_scroll.custom_minimum_size = Vector2(0, 340)
	craft_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(craft_scroll)
	_inv_craft_list = VBoxContainer.new()
	_inv_craft_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inv_craft_list.add_theme_constant_override("separation", 5)
	craft_scroll.add_child(_inv_craft_list)

	var build_head := HBoxContainer.new()
	right.add_child(build_head)
	build_head.add_child(_section("BUILDING BLUEPRINTS", UiKit.BLUE))
	var bsp := Control.new()
	bsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	build_head.add_child(bsp)
	build_head.add_child(UiKit.label("Click to place in the world", 9, UiKit.MUTED))

	var build_scroll := ScrollContainer.new()
	build_scroll.custom_minimum_size = Vector2(0, 190)
	right.add_child(build_scroll)
	_inv_build_list = VBoxContainer.new()
	_inv_build_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_inv_build_list.add_theme_constant_override("separation", 5)
	build_scroll.add_child(_inv_build_list)


func _toggle_inventory(open: bool) -> void:
	_inv_panel.visible = open
	_selected_swap_slot = -1
	GameManager.set_ui_open(open)
	if open:
		_refresh_inventory_ui()


func _refresh_inventory_ui() -> void:
	if not _inv_panel or not _inv_panel.visible or not GameManager.player:
		return
	var p := GameManager.player
	var inv: PlayerInventory = p.inventory as PlayerInventory
	_inv_weight_lbl.text = "Backpack %.1f / %.0f kg" % [inv.get_total_weight(), inv.get_max_weight()]
	_inv_coins_lbl.text = "● %s" % _format_number(p.progress.coins if p.progress else 0)

	_clear(_inv_hotbar_row)
	for i in range(PlayerInventory.HOTBAR_SLOTS):
		var slot: Dictionary = inv.slots[i]
		var id := str(slot["id"])
		var cont := PanelContainer.new()
		cont.custom_minimum_size = Vector2(82, 48)
		var active: bool = i == inv.selected_hotbar
		cont.add_theme_stylebox_override("panel", UiKit.style(
			Color(0.11, 0.12, 0.09, 0.95) if active else Color(0.06, 0.075, 0.08, 0.9),
			UiKit.GOLD if active else Color(0.30, 0.34, 0.34, 0.5), 6, 4
		))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		cont.add_child(hb)
		var key := UiKit.label(str(i + 1), 9, UiKit.GOLD if active else UiKit.MUTED, true)
		key.custom_minimum_size = Vector2(10, 0)
		hb.add_child(key)
		var icon := ItemIcon.new()
		icon.setup(id, 26)
		hb.add_child(icon)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.add_child(info)
		var nm := UiKit.label(ItemDatabase.get_item_name(id) if id != "" else "Empty", 8, UiKit.TEXT)
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		info.add_child(nm)
		if int(slot["count"]) > 1:
			info.add_child(UiKit.label("×%d" % int(slot["count"]), 8, UiKit.GOLD_SOFT))
		_inv_hotbar_row.add_child(cont)

	_clear(_inv_grid)
	for i in range(PlayerInventory.MAX_SLOTS):
		var slot: Dictionary = inv.slots[i]
		var id := str(slot["id"])
		var count := int(slot["count"])
		var cont := PanelContainer.new()
		cont.custom_minimum_size = Vector2(108, 88)
		cont.mouse_filter = Control.MOUSE_FILTER_STOP
		var selected := _selected_swap_slot == i
		var border := UiKit.GOLD if selected else (Color(0.34, 0.38, 0.36, 0.5) if id != "" else Color(0.20, 0.24, 0.24, 0.4))
		cont.add_theme_stylebox_override("panel", UiKit.style(
			Color(0.12, 0.12, 0.08, 0.95) if selected else Color(0.055, 0.070, 0.075, 0.92),
			border, 7, 5
		))
		cont.tooltip_text = ("%s\n%s" % [ItemDatabase.get_item_name(id), str(ItemDatabase.get_item(id).get("description", ""))]) if id != "" else "Empty slot"
		cont.gui_input.connect(_on_inventory_slot_input.bind(i))

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 1)
		cont.add_child(vb)

		var top_row := HBoxContainer.new()
		vb.add_child(top_row)
		var slot_tag := UiKit.label(("[H%d]" % (i + 1)) if i < 8 else "%02d" % (i + 1), 8, UiKit.GOLD_SOFT if i < 8 else UiKit.MUTED, true)
		top_row.add_child(slot_tag)
		var count_sp := Control.new()
		count_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top_row.add_child(count_sp)
		if count > 1:
			top_row.add_child(UiKit.label("×%d" % count, 9, UiKit.GOLD, true))

		var icon_center := CenterContainer.new()
		icon_center.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vb.add_child(icon_center)
		var icon := ItemIcon.new()
		icon.setup(id, 36)
		icon_center.add_child(icon)

		var name_lbl := UiKit.label(ItemDatabase.get_item_name(id) if id != "" else "Empty", 8, UiKit.TEXT if id != "" else UiKit.MUTED)
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		vb.add_child(name_lbl)
		_inv_grid.add_child(cont)

	_clear(_inv_craft_list)
	var near_fire: bool = bool(p.vitals.near_fire)
	for rec in ItemDatabase.recipes:
		_inv_craft_list.add_child(_craft_row(inv, rec, near_fire))

	_clear(_inv_build_list)
	for bid in ItemDatabase.buildables.keys():
		_inv_build_list.add_child(_build_row(inv, str(bid), ItemDatabase.buildables[bid]))


func _on_inventory_slot_input(event: InputEvent, idx: int) -> void:
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed:
		return
	var inv: PlayerInventory = GameManager.player.inventory as PlayerInventory
	if mb.button_index == MOUSE_BUTTON_LEFT:
		if _selected_swap_slot == -1:
			_selected_swap_slot = idx
			AudioManager.play_ui("ui_click", -8.0)
		elif _selected_swap_slot == idx:
			_selected_swap_slot = -1
		else:
			inv.swap_slots(_selected_swap_slot, idx)
			_selected_swap_slot = -1
			AudioManager.play_ui("ui_click")
		_refresh_inventory_ui()
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		var id := str(inv.slots[idx]["id"])
		if id == "":
			return
		var item := ItemDatabase.get_item(id)
		if str(item.get("category", "")) in ["Consumable", "Medical"]:
			GameManager.player.vitals.consume_item(item)
			inv.consume_slot(idx)
			AudioManager.play_sfx("drink_sip", Vector3.ZERO, -5.0)
			_refresh_inventory_ui()


func _craft_row(inv: PlayerInventory, rec: Dictionary, near_fire: bool) -> Control:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UiKit.style(Color(0.055, 0.070, 0.075, 0.90), Color(0.30, 0.34, 0.32, 0.42), 6, 6))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 7)
	row.add_child(hb)

	var icon := ItemIcon.new()
	icon.setup(str(rec["result"]), 28)
	hb.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(info)
	var title := UiKit.label("%s ×%d%s" % [ItemDatabase.get_item_name(rec["result"]), int(rec.get("amount", 1)), "  · FIRE" if rec.get("needs_fire", false) else ""], 10, UiKit.PARCHMENT, true)
	info.add_child(title)

	var req_bits: Array[String] = []
	var can := true
	for k in rec["ingredients"].keys():
		var need := int(rec["ingredients"][k])
		var have := inv.get_count(str(k))
		if have < need:
			can = false
		req_bits.append("%s %d/%d" % [ItemDatabase.get_item_name(str(k)), have, need])
	var req_lbl := UiKit.label("  ·  ".join(req_bits), 8, UiKit.MUTED)
	req_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(req_lbl)

	if rec.get("needs_fire", false) and not near_fire:
		can = false
	var btn := UiKit.button("CRAFT" if can else "NEEDED", 28, UiKit.GREEN if can else Color(0.38, 0.38, 0.34))
	btn.custom_minimum_size = Vector2(68, 28)
	btn.disabled = not can
	btn.pressed.connect(func():
		if inv.craft_recipe(rec, near_fire):
			if str(rec["result"]) == "stone_axe":
				GameManager.advance_quest(2)
			_refresh_inventory_ui()
	)
	hb.add_child(btn)
	return row


func _build_row(inv: PlayerInventory, bid: String, bp: Dictionary) -> Control:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UiKit.style(Color(0.055, 0.070, 0.075, 0.90), Color(0.30, 0.34, 0.32, 0.42), 6, 6))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 7)
	row.add_child(hb)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(info)
	var title := UiKit.label(str(bp.get("name", bid)), 10, UiKit.PARCHMENT, true)
	info.add_child(title)
	var parts: Array[String] = []
	var can := true
	for k in bp["cost"].keys():
		var need := int(bp["cost"][k])
		var have := inv.get_count(str(k))
		if have < need:
			can = false
		parts.append("%s %d/%d" % [ItemDatabase.get_item_name(str(k)), have, need])
	var req := UiKit.label("  ·  ".join(parts), 8, UiKit.MUTED)
	req.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	info.add_child(req)

	var btn := UiKit.button("PLACE", 28, UiKit.BLUE if can else Color(0.38, 0.38, 0.34))
	btn.custom_minimum_size = Vector2(68, 28)
	btn.pressed.connect(func():
		_toggle_inventory(false)
		GameManager.player.select_build_blueprint(bid)
	)
	hb.add_child(btn)
	return row


# ---------------------------------------------------------------------------
# World map
# ---------------------------------------------------------------------------

func _build_map_menu() -> void:
	_map_panel = _new_overlay(0.76)
	var card := _card(_map_panel, 1300, 840, Color(0.62, 0.52, 0.32, 0.65))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	card.add_child(vb)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vb.add_child(header)
	var title := UiKit.label("CARTOGRAPHER'S MAP", 20, UiKit.PARCHMENT, true)
	header.add_child(title)
	header.add_child(UiKit.label("NENTO VALLEY · 1.6 KM ACROSS", 10, UiKit.GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sp)
	header.add_child(UiKit.label("Click the map to drop a marker", 9, UiKit.MUTED))
	var close_btn := UiKit.button("CLOSE  [M]", 32, Color(0.55, 0.50, 0.38))
	close_btn.pressed.connect(func(): _toggle_map(false))
	header.add_child(close_btn)

	vb.add_child(_rule())

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(body)

	_map_canvas = WorldMapCanvas.new()
	_map_canvas.custom_minimum_size = Vector2(880, 650)
	body.add_child(_map_canvas)

	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(330, 0)
	side.add_theme_constant_override("separation", 7)
	body.add_child(side)

	side.add_child(_section("ACTIVE ROUTE", UiKit.GOLD))
	var route_box := PanelContainer.new()
	route_box.add_theme_stylebox_override("panel", UiKit.style(Color(0.07, 0.09, 0.085, 0.92), Color(0.48, 0.42, 0.30, 0.45), 7, 8))
	side.add_child(route_box)
	var route_vb := VBoxContainer.new()
	route_vb.add_theme_constant_override("separation", 4)
	route_box.add_child(route_vb)
	_map_waypoint_lbl = UiKit.label("No marker set.", 11, UiKit.TEXT)
	_map_waypoint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	route_vb.add_child(_map_waypoint_lbl)
	_map_quest_lbl = UiKit.label("Main quest: −", 9, UiKit.MUTED)
	_map_quest_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	route_vb.add_child(_map_quest_lbl)

	var route_btns := HBoxContainer.new()
	route_btns.add_theme_constant_override("separation", 5)
	route_vb.add_child(route_btns)
	var quest_btn := UiKit.button("ROUTE TO QUEST", 30, UiKit.GOLD)
	quest_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_btn.pressed.connect(_route_to_quest)
	route_btns.add_child(quest_btn)
	var clear_btn := UiKit.button("CLEAR", 30, Color(0.50, 0.45, 0.38))
	clear_btn.pressed.connect(func():
		GameManager.clear_waypoint()
		_refresh_map_sidebar()
	)
	route_btns.add_child(clear_btn)

	var loc_head := HBoxContainer.new()
	side.add_child(loc_head)
	loc_head.add_child(_section("LOCATIONS", Color(0.66, 0.76, 0.70)))
	var lsp := Control.new()
	lsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	loc_head.add_child(lsp)
	_map_region_lbl = UiKit.label("", 9, UiKit.MUTED)
	loc_head.add_child(_map_region_lbl)

	var loc_scroll := ScrollContainer.new()
	loc_scroll.custom_minimum_size = Vector2(0, 300)
	loc_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(loc_scroll)
	_map_location_list = VBoxContainer.new()
	_map_location_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_location_list.add_theme_constant_override("separation", 3)
	loc_scroll.add_child(_map_location_list)

	var legend := PanelContainer.new()
	legend.add_theme_stylebox_override("panel", UiKit.style(Color(0.05, 0.065, 0.07, 0.88), Color(0.32, 0.36, 0.34, 0.38), 7, 8))
	side.add_child(legend)
	var legend_vb := VBoxContainer.new()
	legend_vb.add_theme_constant_override("separation", 2)
	legend.add_child(legend_vb)
	legend_vb.add_child(UiKit.label("◆ quest    ● village    ▲ wilds", 9, UiKit.MUTED))
	legend_vb.add_child(UiKit.label("Routes are also visible on the minimap.", 9, UiKit.MUTED))


func _toggle_map(open: bool) -> void:
	_map_panel.visible = open
	GameManager.set_ui_open(open)
	if open:
		_refresh_map_sidebar()
		_map_canvas.queue_redraw()


func _on_map_requested() -> void:
	if GameManager.state == GameManager.GameState.PLAYING:
		_toggle_inventory(false)
		_toggle_journal(false)
		_toggle_map(true)


func _refresh_map_sidebar() -> void:
	if not _map_panel or not _map_panel.visible:
		return
	var p := GameManager.player
	var pos := p.global_position if p else Vector3.ZERO
	var q := Cartography.get_quest_poi()
	if GameManager.waypoint != Vector3.INF:
		var d := Vector2(GameManager.waypoint.x - pos.x, GameManager.waypoint.z - pos.z).length()
		_map_waypoint_lbl.text = "◆ %s\n%s from you" % [GameManager.waypoint_label, _distance_text(d)]
	else:
		_map_waypoint_lbl.text = "No marker set. Choose a location below or click the map."
	if not q.is_empty():
		var qpos: Vector3 = q["pos"]
		var qd := Vector2(qpos.x - pos.x, qpos.z - pos.z).length()
		_map_quest_lbl.text = "Main quest · %s · %s" % [str(q["title"]), _distance_text(qd)]
	if p and p.progress:
		_map_region_lbl.text = "%d discovered" % p.progress.discovered_regions.size()

	_clear(_map_location_list)
	var rank := {"mosque": 1, "plaza": 2, "market": 3, "tea": 4, "warehouse": 5, "bridge": 6, "water": 7, "tree": 8, "field": 9, "home": 10, "well": 11, "wilds": 12}
	var pois: Array = Cartography.get_pois().duplicate()
	pois.sort_custom(func(a, b):
		return int(rank.get(str(a.get("kind", "")), 20)) < int(rank.get(str(b.get("kind", "")), 20))
	)
	for poi in pois:
		var wp: Vector3 = poi["pos"]
		var dist := Vector2(wp.x - pos.x, wp.z - pos.z).length()
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_override("font", UiKit.font(false))
		btn.add_theme_font_size_override("font_size", 10)
		btn.add_theme_color_override("font_color", Color(0.80, 0.84, 0.80))
		btn.add_theme_color_override("font_hover_color", UiKit.PARCHMENT)
		btn.custom_minimum_size = Vector2(0, 27)
		btn.text = "  %s   ·   %s" % [str(poi.get("label", "Location")), _distance_text(dist)]
		btn.tooltip_text = str(poi.get("sub", ""))
		btn.add_theme_stylebox_override("normal", UiKit.style(Color(0.055, 0.070, 0.075, 0.82), Color(0.26, 0.30, 0.29, 0.35), 5, 5))
		btn.add_theme_stylebox_override("hover", UiKit.style(Color(0.12, 0.12, 0.09, 0.95), Color(0.70, 0.58, 0.34, 0.65), 5, 5))
		btn.pressed.connect(func():
			GameManager.set_waypoint(wp, str(poi.get("label", "Map Marker")))
			_refresh_map_sidebar()
			_map_canvas.queue_redraw()
			AudioManager.play_ui("ui_click", -8.0)
		)
		_map_location_list.add_child(btn)


func _route_to_quest() -> void:
	var q := Cartography.get_quest_poi()
	if q.is_empty():
		return
	GameManager.set_waypoint(q["pos"], str(q["title"]))
	_refresh_map_sidebar()
	_map_canvas.queue_redraw()
	AudioManager.play_ui("ui_click")


func _on_waypoint_changed(_pos: Vector3, _label: String) -> void:
	if _map_panel.visible:
		_refresh_map_sidebar()


# ---------------------------------------------------------------------------
# Journal
# ---------------------------------------------------------------------------

func _build_journal_menu() -> void:
	_journal_panel = _new_overlay(0.72)
	var card := _card(_journal_panel, 1240, 820, Color(0.56, 0.50, 0.36, 0.65))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vb.add_child(header)
	header.add_child(UiKit.label("IMON'S JOURNAL", 20, UiKit.PARCHMENT, true))
	header.add_child(UiKit.label("A record of the valley", 10, UiKit.GOLD))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sp)
	var close_btn := UiKit.button("CLOSE  [J]", 32, Color(0.55, 0.50, 0.38))
	close_btn.pressed.connect(func(): _toggle_journal(false))
	header.add_child(close_btn)

	vb.add_child(_rule())

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(body)

	var left_scroll := ScrollContainer.new()
	left_scroll.custom_minimum_size = Vector2(730, 0)
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(left_scroll)
	_journal_left = VBoxContainer.new()
	_journal_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_journal_left.add_theme_constant_override("separation", 9)
	left_scroll.add_child(_journal_left)

	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(right_scroll)
	_journal_right = VBoxContainer.new()
	_journal_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_journal_right.add_theme_constant_override("separation", 7)
	right_scroll.add_child(_journal_right)


func _toggle_journal(open: bool) -> void:
	_journal_panel.visible = open
	GameManager.set_ui_open(open)
	EventBus.journal_toggled.emit(open)
	if open:
		_refresh_journal()


func _refresh_journal() -> void:
	if not _journal_panel or not _journal_panel.visible or not GameManager.player:
		return
	var p := GameManager.player
	var prog = p.progress
	var inv: PlayerInventory = p.inventory as PlayerInventory
	_clear(_journal_left)
	_clear(_journal_right)

	# Character header.
	var char_card := PanelContainer.new()
	char_card.add_theme_stylebox_override("panel", UiKit.style(Color(0.055, 0.070, 0.075, 0.9), Color(0.44, 0.38, 0.27, 0.45), 9, 12))
	_journal_left.add_child(char_card)
	var char_hb := HBoxContainer.new()
	char_hb.add_theme_constant_override("separation", 12)
	char_card.add_child(char_hb)

	var portrait_frame := PanelContainer.new()
	portrait_frame.custom_minimum_size = Vector2(96, 118)
	portrait_frame.add_theme_stylebox_override("panel", UiKit.style(Color(0.03, 0.04, 0.045, 0.9), Color(0.55, 0.45, 0.28, 0.55), 7, 2))
	char_hb.add_child(portrait_frame)
	var portrait := Portrait.new()
	portrait.custom_minimum_size = Vector2(92, 114)
	portrait_frame.add_child(portrait)
	portrait.setup("imon")

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 3)
	char_hb.add_child(info)
	info.add_child(UiKit.label("Imon Khan", 18, UiKit.PARCHMENT, true))
	info.add_child(UiKit.label("Village Survivor · Level %d · %d reputation" % [prog.level, prog.reputation], 10, UiKit.GOLD_SOFT))
	var bio := UiKit.label(
		"Imon returned to Nento Valley with a pack, a flashlight and a stubborn streak. " +
		"The village needs bamboo, clean water and a working radio before the next storm.",
		10, UiKit.MUTED
	)
	bio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bio.custom_minimum_size = Vector2(500, 0)
	info.add_child(bio)

	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 6)
	info.add_child(xp_row)
	xp_row.add_child(UiKit.label("XP", 9, UiKit.GOLD, true))
	var xp_bar := ProgressBar.new()
	xp_bar.max_value = prog.xp_to_next()
	xp_bar.value = prog.xp
	xp_bar.show_percentage = false
	xp_bar.custom_minimum_size = Vector2(0, 7)
	xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var xpf := StyleBoxFlat.new()
	xpf.bg_color = UiKit.GOLD
	xpf.set_corner_radius_all(3)
	xp_bar.add_theme_stylebox_override("fill", xpf)
	var xpb := StyleBoxFlat.new()
	xpb.bg_color = Color(0.11, 0.11, 0.08, 0.95)
	xpb.set_corner_radius_all(3)
	xp_bar.add_theme_stylebox_override("background", xpb)
	xp_row.add_child(xp_bar)
	xp_row.add_child(UiKit.label("%d / %d" % [int(prog.xp), int(prog.xp_to_next())], 9, UiKit.MUTED))

	var wallets := HBoxContainer.new()
	wallets.add_theme_constant_override("separation", 8)
	info.add_child(wallets)
	wallets.add_child(UiKit.label("● %s coins" % _format_number(prog.coins), 10, UiKit.GOLD, true))
	wallets.add_child(UiKit.label("Pack %.1f / %.0f kg" % [inv.get_total_weight(), inv.get_max_weight()], 10, UiKit.MUTED))

	# Skills.
	_journal_left.add_child(_section("SURVIVAL DISCIPLINES", UiKit.GREEN))
	var skill_grid := GridContainer.new()
	skill_grid.columns = 3
	skill_grid.add_theme_constant_override("h_separation", 8)
	skill_grid.add_theme_constant_override("v_separation", 8)
	_journal_left.add_child(skill_grid)
	var skill_titles := {"foraging": "Foraging", "woodcraft": "Woodcraft", "survival": "Survival"}
	for skill in ["foraging", "woodcraft", "survival"]:
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", UiKit.style(Color(0.055, 0.070, 0.075, 0.9), Color(0.32, 0.36, 0.32, 0.4), 7, 8))
		var svb := VBoxContainer.new()
		svb.add_theme_constant_override("separation", 3)
		box.add_child(svb)
		svb.add_child(UiKit.label("%s · Lv %d" % [skill_titles[skill], int(prog.skills.get(skill, 1))], 10, UiKit.PARCHMENT, true))
		var need := 120.0 * float(prog.skills.get(skill, 1))
		var got := float(prog.skill_xp.get(skill, 0.0))
		var sb := ProgressBar.new()
		sb.max_value = need
		sb.value = got
		sb.show_percentage = false
		sb.custom_minimum_size = Vector2(0, 6)
		var sf := StyleBoxFlat.new()
		sf.bg_color = Color(0.42, 0.74, 0.48)
		sf.set_corner_radius_all(3)
		sb.add_theme_stylebox_override("fill", sf)
		var sbb := StyleBoxFlat.new()
		sbb.bg_color = Color(0.10, 0.13, 0.12, 0.95)
		sbb.set_corner_radius_all(3)
		sb.add_theme_stylebox_override("background", sbb)
		svb.add_child(sb)
		svb.add_child(UiKit.label("%d / %d to next" % [int(got), int(need)], 8, UiKit.MUTED))
		skill_grid.add_child(box)

	# Long-term stats.
	_journal_left.add_child(_section("LIFETIME RECORD", Color(0.70, 0.78, 0.76)))
	var stat_grid := GridContainer.new()
	stat_grid.columns = 3
	stat_grid.add_theme_constant_override("h_separation", 8)
	stat_grid.add_theme_constant_override("v_separation", 8)
	_journal_left.add_child(stat_grid)
	var stats := [
		["Days survived", int(prog.stats.get("days_survived", 1))],
		["Items gathered", int(prog.stats.get("items_gathered", 0))],
		["Items crafted", int(prog.stats.get("items_crafted", 0))],
		["Threats defeated", int(prog.stats.get("threats_defeated", 0))],
		["Quests completed", int(prog.stats.get("quests_completed", 0))],
		["Regions found", prog.discovered_regions.size()],
		["Distance walked", "%d m" % int(prog.stats.get("distance_walked", 0.0))],
		["Errands done", _errands_done(prog)],
		["Village rank", _reputation_rank(prog.reputation)],
	]
	for st in stats:
		var box := PanelContainer.new()
		box.add_theme_stylebox_override("panel", UiKit.style(Color(0.05, 0.065, 0.07, 0.85), Color(0.28, 0.32, 0.30, 0.34), 6, 7))
		var svb := VBoxContainer.new()
		box.add_child(svb)
		svb.add_child(UiKit.label(str(st[0]).to_upper(), 8, UiKit.MUTED, true))
		svb.add_child(UiKit.label(str(st[1]), 15, UiKit.PARCHMENT, true))
		stat_grid.add_child(box)

	# Regions.
	_journal_left.add_child(_section("DISCOVERED REGIONS", UiKit.BLUE))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 5)
	flow.add_theme_constant_override("v_separation", 5)
	_journal_left.add_child(flow)
	if prog.discovered_regions.is_empty():
		flow.add_child(UiKit.label("No regions recorded yet. Step outside and look around.", 9, UiKit.MUTED))
	else:
		for region in prog.discovered_regions.keys():
			var chip := PanelContainer.new()
			chip.add_theme_stylebox_override("panel", UiKit.style(Color(0.08, 0.11, 0.12, 0.9), Color(0.38, 0.52, 0.52, 0.45), 5, 5))
			chip.add_child(UiKit.label(str(region), 9, Color(0.76, 0.86, 0.84)))
			flow.add_child(chip)

	# Right: main quest chain.
	_journal_right.add_child(_section("MAIN QUEST", UiKit.GOLD))
	for i in range(GameManager.quests.size()):
		var q: Dictionary = GameManager.quests[i]
		var status := "locked"
		if i < GameManager.quest_stage:
			status = "done"
		elif i == GameManager.quest_stage:
			status = "current"
		var row := PanelContainer.new()
		var border := Color(0.30, 0.34, 0.32, 0.35)
		var bg := Color(0.05, 0.065, 0.07, 0.88)
		if status == "current":
			border = Color(UiKit.GOLD.r, UiKit.GOLD.g, UiKit.GOLD.b, 0.65)
			bg = Color(0.12, 0.11, 0.075, 0.95)
		elif status == "done":
			border = Color(UiKit.GREEN.r, UiKit.GREEN.g, UiKit.GREEN.b, 0.35)
			bg = Color(0.055, 0.085, 0.065, 0.88)
		row.add_theme_stylebox_override("panel", UiKit.style(bg, border, 7, 8))
		var rvb := VBoxContainer.new()
		rvb.add_theme_constant_override("separation", 2)
		row.add_child(rvb)
		var head := HBoxContainer.new()
		rvb.add_child(head)
		var mark := "✓" if status == "done" else ("◆" if status == "current" else "○")
		var mark_col := UiKit.GREEN if status == "done" else (UiKit.GOLD if status == "current" else UiKit.MUTED)
		head.add_child(UiKit.label("%s  CHAPTER %d" % [mark, i + 1], 8, mark_col, true))
		var title_col := UiKit.PARCHMENT if status != "locked" else UiKit.MUTED
		rvb.add_child(UiKit.label(str(q["title"]), 11, title_col, true))
		var obj := UiKit.label(str(q["objective"]), 9, UiKit.MUTED if status == "locked" else Color(0.76, 0.80, 0.78))
		obj.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		obj.custom_minimum_size = Vector2(320, 0)
		rvb.add_child(obj)
		_journal_right.add_child(row)

	# Errands.
	_journal_right.add_child(_section("VILLAGE ERRANDS", Color(0.70, 0.80, 0.66)))
	for id in prog.errands.keys():
		var def: Dictionary = prog.errand_def(id)
		if def.is_empty():
			continue
		var status := str(prog.errands.get(id, "available"))
		var done := status == "done"
		var active := status == "active"
		var ready: bool = active and inv.get_count(str(def["item"])) >= int(def["count"])
		var row := PanelContainer.new()
		var border := Color(0.30, 0.34, 0.32, 0.35)
		var bg := Color(0.055, 0.065, 0.07, 0.88)
		if done:
			border = Color(0.36, 0.55, 0.38, 0.4)
			bg = Color(0.05, 0.075, 0.06, 0.88)
		elif active:
			border = Color(0.70, 0.57, 0.31, 0.55)
			bg = Color(0.10, 0.095, 0.065, 0.92)
		row.add_theme_stylebox_override("panel", UiKit.style(bg, border, 6, 7))
		var rvb := VBoxContainer.new()
		rvb.add_theme_constant_override("separation", 2)
		row.add_child(rvb)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 5)
		rvb.add_child(hb)
		var mark := "✓" if done else ("!" if ready else ("◆" if active else "◇"))
		var mark_col := UiKit.GREEN if done else (UiKit.GOLD if ready or active else UiKit.GOLD_SOFT)
		hb.add_child(UiKit.label(mark, 10, mark_col, true))
		hb.add_child(UiKit.label(str(def["title"]), 10, UiKit.MUTED if done else UiKit.PARCHMENT, true))
		var detail := ""
		if done:
			detail = "%s's errand is complete." % str(def["giver"])
		elif active:
			var have := inv.get_count(str(def["item"]))
			var need := int(def["count"])
			detail = "%s needs %d %s. You carry %d." % [str(def["giver"]), need, ItemDatabase.get_item_name(str(def["item"])), have]
			if ready:
				detail += " Return to %s." % str(def["giver"])
		else:
			detail = str(def.get("brief", ""))
		var lbl := UiKit.label(detail, 8, UiKit.MUTED if done else Color(0.72, 0.77, 0.73))
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size = Vector2(320, 0)
		rvb.add_child(lbl)
		_journal_right.add_child(row)

	var hint := PanelContainer.new()
	hint.add_theme_stylebox_override("panel", UiKit.style(Color(0.07, 0.085, 0.08, 0.85), Color(0.35, 0.39, 0.34, 0.35), 6, 8))
	_journal_right.add_child(hint)
	var hb2 := VBoxContainer.new()
	hint.add_child(hb2)
	hb2.add_child(UiKit.label("FIELD REMINDER", 8, UiKit.GOLD, true))
	var reminder := UiKit.label("Boil untreated water over a campfire. Cook raw meat and fish before eating. Sleep in shelter to recover warmth.", 9, UiKit.MUTED)
	reminder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reminder.custom_minimum_size = Vector2(320, 0)
	hb2.add_child(reminder)


func _errands_done(prog) -> int:
	var n := 0
	for k in prog.errands.keys():
		if str(prog.errands[k]) == "done":
			n += 1
	return n


func _reputation_rank(rep: int) -> String:
	if rep >= 24:
		return "Valley Champion"
	if rep >= 14:
		return "Trusted Neighbour"
	if rep >= 6:
		return "Helping Hand"
	return "Newcomer"


# ---------------------------------------------------------------------------
# Shop
# ---------------------------------------------------------------------------

func _build_shop_menu() -> void:
	_shop_panel = _new_overlay(0.72)
	var card := _card(_shop_panel, 960, 740, Color(0.58, 0.52, 0.36, 0.65))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vb.add_child(header)
	_shop_panel_title = UiKit.label("TARIQ'S SALVAGE MARKET", 20, UiKit.PARCHMENT, true)
	header.add_child(_shop_panel_title)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sp)
	_shop_coins_lbl = UiKit.label("● 1,000", 14, UiKit.GOLD, true)
	header.add_child(_shop_coins_lbl)
	var close_btn := UiKit.button("CLOSE", 32, Color(0.55, 0.50, 0.38))
	close_btn.pressed.connect(func(): _toggle_shop(false))
	header.add_child(close_btn)

	vb.add_child(_rule())

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	vb.add_child(tabs)
	_shop_buy_tab = UiKit.button("BUY", 32, UiKit.GOLD)
	_shop_buy_tab.custom_minimum_size = Vector2(120, 32)
	_shop_buy_tab.pressed.connect(func():
		_shop_mode = "buy"
		_refresh_shop()
	)
	tabs.add_child(_shop_buy_tab)
	_shop_sell_tab = UiKit.button("SELL SALVAGE", 32, UiKit.GREEN)
	_shop_sell_tab.custom_minimum_size = Vector2(160, 32)
	_shop_sell_tab.pressed.connect(func():
		_shop_mode = "sell"
		_refresh_shop()
	)
	tabs.add_child(_shop_sell_tab)
	var tsp := Control.new()
	tsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.add_child(tsp)
	_shop_status = UiKit.label("Prices are fixed. Tariq pays for clean salvage.", 9, UiKit.MUTED)
	tabs.add_child(_shop_status)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)
	_shop_list = VBoxContainer.new()
	_shop_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shop_list.add_theme_constant_override("separation", 5)
	scroll.add_child(_shop_list)

	var footer := UiKit.label("Buying stock supports the village relay. Selling gathered material is always welcome.", 9, UiKit.MUTED)
	vb.add_child(footer)


func _toggle_shop(open: bool) -> void:
	_shop_panel.visible = open
	GameManager.set_ui_open(open)
	if open:
		_refresh_shop()


func _on_shop_requested(title: String, stock: Array, sell_prices: Dictionary) -> void:
	_open_shop(title, stock, sell_prices)


func _open_shop(title: String = "TARIQ'S SALVAGE MARKET", stock: Array = [], sell_prices: Dictionary = {}) -> void:
	_shop_panel_title.text = title.to_upper()
	if stock.is_empty():
		_shop_stock = ItemDatabase.shop_stock.duplicate(true)
	else:
		_shop_stock = []
		for s in stock:
			_shop_stock.append((s as Dictionary).duplicate(true))
	_shop_sell_prices = sell_prices.duplicate(true) if not sell_prices.is_empty() else ItemDatabase.sell_prices.duplicate(true)
	_shop_mode = "buy"
	_toggle_shop(true)


func _refresh_shop() -> void:
	if not _shop_panel or not _shop_panel.visible or not GameManager.player:
		return
	var p := GameManager.player
	_shop_coins_lbl.text = "● %s" % _format_number(p.progress.coins if p.progress else 0)
	_shop_buy_tab.add_theme_stylebox_override("normal", UiKit.style(
		Color(0.16, 0.13, 0.07, 0.95) if _shop_mode == "buy" else Color(0.08, 0.10, 0.10, 0.9),
		UiKit.GOLD if _shop_mode == "buy" else Color(0.30, 0.34, 0.32, 0.45), 7, 10))
	_shop_sell_tab.add_theme_stylebox_override("normal", UiKit.style(
		Color(0.07, 0.14, 0.09, 0.95) if _shop_mode == "sell" else Color(0.08, 0.10, 0.10, 0.9),
		UiKit.GREEN if _shop_mode == "sell" else Color(0.30, 0.34, 0.32, 0.45), 7, 10))

	_clear(_shop_list)
	if _shop_mode == "buy":
		for entry in _shop_stock:
			_shop_list.add_child(_shop_buy_row(entry))
	else:
		_shop_list.add_child(_section("SELL FROM YOUR PACK", UiKit.GREEN))
		var inv: PlayerInventory = p.inventory as PlayerInventory
		var seen := {}
		var any := false
		for slot in inv.slots:
			var id := str(slot["id"])
			if id == "" or seen.has(id):
				continue
			seen[id] = true
			if not _shop_sell_prices.has(id):
				continue
			any = true
			_shop_list.add_child(_shop_sell_row(id, inv.get_count(id)))
		if not any:
			var empty := UiKit.label("Nothing in your pack is currently wanted by the market. Gather bamboo, wood, stone, fish or scrap metal.", 10, UiKit.MUTED)
			empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_shop_list.add_child(empty)


func _shop_buy_row(entry: Dictionary) -> Control:
	var id := str(entry["id"])
	var price := int(entry.get("price", 0))
	var stock := int(entry.get("stock", 0))
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UiKit.style(Color(0.055, 0.070, 0.075, 0.90), Color(0.32, 0.36, 0.32, 0.4), 7, 8))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 9)
	row.add_child(hb)

	var icon := ItemIcon.new()
	icon.setup(id, 38)
	hb.add_child(icon)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	hb.add_child(info)
	info.add_child(UiKit.label(ItemDatabase.get_item_name(id), 12, UiKit.PARCHMENT, true))
	var desc := UiKit.label(str(ItemDatabase.get_item(id).get("description", "")), 9, UiKit.MUTED)
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.custom_minimum_size = Vector2(400, 0)
	info.add_child(desc)
	info.add_child(UiKit.label("In stock: %d" % stock, 8, UiKit.MUTED))

	var col := VBoxContainer.new()
	col.custom_minimum_size = Vector2(118, 0)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_child(col)
	col.add_child(UiKit.label("● %s" % _format_number(price), 12, UiKit.GOLD, true))
	var p := GameManager.player
	var afford: bool = p and p.progress and p.progress.coins >= price and stock > 0
	var btn := UiKit.button("BUY" if stock > 0 else "SOLD OUT", 30, UiKit.GOLD if afford else Color(0.40, 0.40, 0.36))
	btn.disabled = not afford
	btn.pressed.connect(func(): _buy_item(id))
	col.add_child(btn)
	return row


func _shop_sell_row(id: String, count: int) -> Control:
	var price := int(_shop_sell_prices.get(id, 0))
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UiKit.style(Color(0.055, 0.070, 0.075, 0.90), Color(0.32, 0.36, 0.32, 0.4), 7, 8))
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 9)
	row.add_child(hb)

	var icon := ItemIcon.new()
	icon.setup(id, 34)
	hb.add_child(icon)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(info)
	info.add_child(UiKit.label(ItemDatabase.get_item_name(id), 11, UiKit.PARCHMENT, true))
	info.add_child(UiKit.label("You carry ×%d · market pays ●%d each" % [count, price], 9, UiKit.MUTED))

	var btn := UiKit.button("SELL 1  ·  ●%d" % price, 30, UiKit.GREEN)
	btn.custom_minimum_size = Vector2(150, 30)
	btn.pressed.connect(func(): _sell_item(id, 1))
	hb.add_child(btn)
	return row


func _buy_item(id: String) -> void:
	var p := GameManager.player
	if not p:
		return
	var entry: Dictionary = {}
	for e in _shop_stock:
		if str(e["id"]) == id:
			entry = e
			break
	if entry.is_empty():
		return
	var price := int(entry.get("price", 0))
	var stock := int(entry.get("stock", 0))
	if stock <= 0:
		_set_shop_status("That item is sold out.", UiKit.RED)
		return
	if not p.progress or p.progress.coins < price:
		_set_shop_status("Not enough coins for %s." % ItemDatabase.get_item_name(id), UiKit.RED)
		return
	var inv: PlayerInventory = p.inventory as PlayerInventory
	var remaining := inv.add_item(id, 1)
	if remaining > 0:
		inv.remove_item(id, 1)
		_set_shop_status("Your pack is too heavy or full.", UiKit.RED)
		return
	p.progress.spend_coins(price)
	entry["stock"] = stock - 1
	AudioManager.play_ui("craft_done", -6.0)
	_set_shop_status("Bought %s for ●%d." % [ItemDatabase.get_item_name(id), price], UiKit.GREEN)
	_refresh_shop()


func _sell_item(id: String, count: int) -> void:
	var p := GameManager.player
	if not p:
		return
	var price := int(_shop_sell_prices.get(id, 0))
	if price <= 0:
		return
	var inv: PlayerInventory = p.inventory as PlayerInventory
	if not inv.remove_item(id, count):
		return
	var total := price * count
	p.progress.add_coins(total, false)
	AudioManager.play_ui("ui_click", -5.0)
	_set_shop_status("Sold %s ×%d for ●%d." % [ItemDatabase.get_item_name(id), count, total], UiKit.GREEN)
	_refresh_shop()


func _set_shop_status(text: String, color: Color) -> void:
	if _shop_status:
		_shop_status.text = text
		_shop_status.add_theme_color_override("font_color", color)


# ---------------------------------------------------------------------------
# Dialogue
# ---------------------------------------------------------------------------

func _build_dialogue_menu() -> void:
	_dialogue_panel = _new_overlay(0.40)
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	card.offset_left = -540
	card.offset_right = 540
	card.offset_top = -370
	card.offset_bottom = -24
	card.add_theme_stylebox_override("panel", UiKit.style(Color(0.035, 0.048, 0.056, 0.98), Color(0.82, 0.67, 0.38, 0.65), 14, 18))
	_dialogue_panel.add_child(card)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	card.add_child(hb)

	var portrait_frame := PanelContainer.new()
	portrait_frame.custom_minimum_size = Vector2(140, 174)
	portrait_frame.add_theme_stylebox_override("panel", UiKit.style(Color(0.025, 0.035, 0.04, 0.95), Color(0.55, 0.45, 0.28, 0.55), 9, 3))
	hb.add_child(portrait_frame)
	_dlg_portrait = Portrait.new()
	_dlg_portrait.custom_minimum_size = Vector2(134, 168)
	portrait_frame.add_child(_dlg_portrait)
	_dlg_portrait.setup("morol")

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 6)
	hb.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	_dlg_title = UiKit.label("Morol Karim", 19, UiKit.PARCHMENT, true)
	head.add_child(_dlg_title)
	_dlg_sub = UiKit.label("Village Head", 10, UiKit.GOLD)
	head.add_child(_dlg_sub)
	var hsp := Control.new()
	hsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hsp)
	var close := UiKit.button("CLOSE  [ESC]", 26, Color(0.45, 0.42, 0.36))
	close.custom_minimum_size = Vector2(104, 26)
	close.pressed.connect(_close_dialogue)
	head.add_child(close)

	_dlg_body = UiKit.label("", 13, Color(0.86, 0.88, 0.84))
	_dlg_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_body.custom_minimum_size = Vector2(820, 100)
	_dlg_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(_dlg_body)

	_dlg_opts = VBoxContainer.new()
	_dlg_opts.add_theme_constant_override("separation", 4)
	vb.add_child(_dlg_opts)


func _on_dialogue_requested(npc_id: String, npc_name: String, lines: Array, options: Array) -> void:
	_close_other_overlays(true)
	_dialogue_panel.visible = true
	GameManager.set_ui_open(true)
	_dlg_title.text = npc_name
	_dlg_sub.text = _npc_role(npc_id)
	_dlg_portrait.setup(_portrait_id(npc_id))

	var text := ""
	for line in lines:
		if text != "":
			text += "\n\n"
		text += str(line)
	_dlg_body.text = text
	_dlg_body.visible_ratio = 0.0

	_clear(_dlg_opts)
	for opt in options:
		var btn := Button.new()
		btn.text = str(opt.get("label", "Continue"))
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_override("font", UiKit.font(false))
		btn.add_theme_font_size_override("font_size", 11)
		btn.add_theme_color_override("font_color", Color(0.82, 0.86, 0.82))
		btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))
		btn.custom_minimum_size = Vector2(0, 30)
		btn.add_theme_stylebox_override("normal", UiKit.style(Color(0.06, 0.08, 0.085, 0.92), Color(0.32, 0.36, 0.34, 0.42), 5, 6))
		btn.add_theme_stylebox_override("hover", UiKit.style(Color(0.13, 0.12, 0.08, 0.96), Color(0.82, 0.66, 0.36, 0.7), 5, 6))
		var act: String = str(opt.get("action", "close"))
		btn.pressed.connect(func(): _handle_dialogue_action(act))
		_dlg_opts.add_child(btn)

	_dlg_opts.modulate.a = 0.0
	if _dlg_tween and _dlg_tween.is_valid():
		_dlg_tween.kill()
	var duration := clampf(float(text.length()) * 0.0085, 0.35, 4.2)
	_dlg_tween = create_tween()
	_dlg_tween.tween_property(_dlg_body, "visible_ratio", 1.0, duration)
	_dlg_tween.parallel().tween_property(_dlg_opts, "modulate:a", 1.0, 0.25).set_delay(duration * 0.55)
	AudioManager.play_ui("ui_click", -12.0)


func _npc_role(npc_id: String) -> String:
	match npc_id:
		"morol_karim":
			return "Village Head · Grand Mosque"
		"rahim_tea":
			return "Tea Stall Keeper · Our Village"
		"market_trader":
			return "Market Scavenger · Valley Town"
		"villager_1":
			return "Paddy Farmer · Our Village"
		"villager_2":
			return "Bamboo Cutter · Bamboo Grove"
		"villager_3":
			return "Fisherman · Village Pond"
		_:
			return "Traveller · Nento Valley"


func _portrait_id(npc_id: String) -> String:
	match npc_id:
		"morol_karim":
			return "morol"
		"rahim_tea":
			return "rahim"
		"market_trader":
			return "tariq"
		"villager_1":
			return "farida"
		"villager_2":
			return "nabil"
		"villager_3":
			return "salim"
		_:
			return "imon"


func _handle_dialogue_action(act: String) -> void:
	var p := GameManager.player
	AudioManager.play_ui("ui_click")
	match act:
		"advance_q0":
			GameManager.advance_quest(0)
			_close_dialogue()
		"advance_q1":
			if p:
				p.inventory.add_item("ginger_tea", 1)
				EventBus.notification_pushed.emit("Rahim pours you a hot cup of ginger tea.", "craft")
			GameManager.advance_quest(1)
			_close_dialogue()
		"complete_radio":
			if p and p.inventory.remove_item("radio_part", 1):
				p.inventory.add_item("canned_food", 3)
				p.inventory.add_item("ginger_tea", 2)
				GameManager.advance_quest(4)
			else:
				EventBus.notification_pushed.emit("You need the relay radio transceiver.", "warn")
			_close_dialogue()
		"trade_tea":
			if p and p.inventory.remove_item("bamboo", 2):
				p.inventory.add_item("ginger_tea", 1)
				EventBus.notification_pushed.emit("Traded 2 bamboo for hot ginger tea.", "craft")
			else:
				EventBus.notification_pushed.emit("Need 2 bamboo stalks.", "warn")
		"trade_rice":
			if p and p.inventory.remove_item("raw_fish", 1):
				p.inventory.add_item("cooked_rice", 1)
				EventBus.notification_pushed.emit("Traded 1 raw fish for steamed rice.", "craft")
			else:
				EventBus.notification_pushed.emit("Need 1 raw fish.", "warn")
		"trade_bandage":
			if p and p.inventory.remove_item("plant_fiber", 2):
				p.inventory.add_item("bandage", 1)
				EventBus.notification_pushed.emit("Traded 2 plant fiber for a bandage.", "craft")
			else:
				EventBus.notification_pushed.emit("Need 2 plant fiber.", "warn")
		"trade_canned":
			if p and p.inventory.remove_item("wood_log", 2):
				p.inventory.add_item("canned_food", 1)
				EventBus.notification_pushed.emit("Traded 2 hardwood logs for canned food.", "craft")
			else:
				EventBus.notification_pushed.emit("Need 2 hardwood logs.", "warn")
		"trade_cloth":
			if p and p.inventory.remove_item("bamboo", 3):
				p.inventory.add_item("cloth", 2)
				EventBus.notification_pushed.emit("Traded 3 bamboo for 2 woven cloth.", "craft")
			else:
				EventBus.notification_pushed.emit("Need 3 bamboo stalks.", "warn")
		"accept_farida":
			if p and p.progress.accept_errand("farida_rice"):
				_close_dialogue()
		"accept_nabil":
			if p and p.progress.accept_errand("nabil_bamboo"):
				_close_dialogue()
		"accept_salim":
			if p and p.progress.accept_errand("salim_fish"):
				_close_dialogue()
		"errand_farida":
			if p and p.progress.errand_ready("farida_rice") and p.inventory.remove_item("paddy_rice", 3):
				p.progress.complete_errand("farida_rice")
				EventBus.notification_pushed.emit("Farida's paddy sacks are full. The village eats tonight.", "quest")
			else:
				EventBus.notification_pushed.emit("Farida needs 3 Paddy Rice from an active errand.", "warn")
			_close_dialogue()
		"errand_nabil":
			if p and p.progress.errand_ready("nabil_bamboo") and p.inventory.remove_item("bamboo", 4):
				p.progress.complete_errand("nabil_bamboo")
				EventBus.notification_pushed.emit("Nabil's bamboo order is complete.", "quest")
			else:
				EventBus.notification_pushed.emit("Nabil needs 4 Bamboo Stalks from an active errand.", "warn")
			_close_dialogue()
		"errand_salim":
			if p and p.progress.errand_ready("salim_fish") and p.inventory.remove_item("raw_fish", 2):
				p.progress.complete_errand("salim_fish")
				EventBus.notification_pushed.emit("Salim's catch is delivered to the tea stall.", "quest")
			else:
				EventBus.notification_pushed.emit("Salim needs 2 Raw Fish from an active errand.", "warn")
			_close_dialogue()
		"shop_market":
			_close_dialogue()
			_open_shop("TARIQ'S SALVAGE MARKET")
		_:
			_close_dialogue()


func _close_dialogue() -> void:
	_dialogue_panel.visible = false
	GameManager.set_ui_open(false)
	EventBus.dialogue_closed.emit()


# ---------------------------------------------------------------------------
# Pause and death
# ---------------------------------------------------------------------------

func _build_pause_menu() -> void:
	_pause_panel = _new_overlay(0.68)
	var card := _card(_pause_panel, 600, 700, Color(0.48, 0.52, 0.48, 0.6))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 9)
	card.add_child(vb)

	vb.add_child(UiKit.label("PAUSED", 24, UiKit.PARCHMENT, true))
	vb.add_child(UiKit.label("Nento Valley waits. The rain does not.", 10, UiKit.MUTED))
	vb.add_child(_rule())

	var resume := UiKit.button("RESUME", 42, UiKit.GOLD)
	resume.pressed.connect(func(): _toggle_pause(false))
	vb.add_child(resume)

	var settings_btn := UiKit.button("SETTINGS  ⚙", 38, Color(0.40, 0.52, 0.60))
	settings_btn.pressed.connect(func():
		AudioManager.play_ui("ui_click")
		EventBus.settings_requested.emit())
	vb.add_child(settings_btn)

	var journal := UiKit.button("OPEN JOURNAL  [J]", 38, Color(0.60, 0.70, 0.58))
	journal.pressed.connect(func(): _resume_then(func(): _toggle_journal(true)))
	vb.add_child(journal)

	var map := UiKit.button("OPEN MAP  [M]", 38, Color(0.56, 0.68, 0.76))
	map.pressed.connect(func(): _resume_then(func(): _toggle_map(true)))
	vb.add_child(map)

	var save := UiKit.button("SAVE PROGRESS", 38, Color(0.64, 0.62, 0.44))
	save.pressed.connect(func():
		if SaveManager.save_game():
			AudioManager.play_ui("craft_done", -6.0)
	)
	vb.add_child(save)

	var load_btn := UiKit.button("LOAD LAST SAVE", 38, Color(0.54, 0.58, 0.62))
	load_btn.pressed.connect(func():
		get_tree().paused = false
		_pause_panel.visible = false
		SaveManager.load_game()
	)
	vb.add_child(load_btn)

	vb.add_child(_rule())
	vb.add_child(_section("DISPLAY, GRAPHICS & CONTROL", UiKit.GOLD_SOFT))

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 6)
	vb.add_child(preset_row)
	for preset_name in ["Low", "Medium", "High"]:
		var pb := UiKit.button(preset_name.to_upper(), 32, UiKit.GOLD if GameManager.graphics_preset == preset_name else Color(0.42, 0.46, 0.46))
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.pressed.connect(func():
			AudioManager.play_ui("ui_click")
			# B3 (v1.0.2): canonical set_quality_mode() — see title menu.
			GameManager.set_quality_mode(preset_name)
		)
		preset_row.add_child(pb)
		_preset_btns[preset_name] = pb

	var tog_row := HBoxContainer.new()
	tog_row.add_theme_constant_override("separation", 8)
	vb.add_child(tog_row)
	var vsync_btn := UiKit.button("VSYNC: ON" if GameManager.vsync_enabled else "VSYNC: OFF", 28, UiKit.GREEN if GameManager.vsync_enabled else Color(0.46, 0.46, 0.46))
	vsync_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vsync_btn.pressed.connect(func():
		GameManager.vsync_enabled = not GameManager.vsync_enabled
		GameManager.apply_graphics_settings()
		GameManager.save_settings()
		vsync_btn.text = "VSYNC: ON" if GameManager.vsync_enabled else "VSYNC: OFF"
	)
	tog_row.add_child(vsync_btn)

	var fps_btn := UiKit.button("FPS: ON" if GameManager.show_fps else "FPS: OFF", 28, UiKit.GREEN if GameManager.show_fps else Color(0.46, 0.46, 0.46))
	fps_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fps_btn.pressed.connect(func():
		GameManager.show_fps = not GameManager.show_fps
		GameManager.save_settings()
		fps_btn.text = "FPS: ON" if GameManager.show_fps else "FPS: OFF"
	)
	tog_row.add_child(fps_btn)

	_fsr_lbl = UiKit.label("Render Scale · %d%%" % int(GameManager.render_scale * 100.0), 10, UiKit.MUTED)
	vb.add_child(_fsr_lbl)
	_fsr_sl = HSlider.new()
	_fsr_sl.min_value = 0.65
	_fsr_sl.max_value = 1.0
	_fsr_sl.step = 0.05
	_fsr_sl.value = GameManager.render_scale
	_fsr_sl.value_changed.connect(func(val: float):
		GameManager.render_scale = val
		GameManager.use_fsr = val < 0.99
		GameManager.apply_graphics_settings()
		GameManager.save_settings()
		_fsr_lbl.text = "Render Scale · %d%%" % int(val * 100.0)
	)
	vb.add_child(_fsr_sl)

	var sens_lbl := UiKit.label("Mouse Sensitivity · %d" % int(GameManager.mouse_sensitivity * 10000.0), 10, UiKit.MUTED)
	vb.add_child(sens_lbl)
	var sens_sl := HSlider.new()
	sens_sl.min_value = 0.0008
	sens_sl.max_value = 0.005
	sens_sl.step = 0.0001
	sens_sl.value = GameManager.mouse_sensitivity
	sens_sl.value_changed.connect(func(val: float):
		GameManager.mouse_sensitivity = val
		GameManager.save_settings()
		sens_lbl.text = "Mouse Sensitivity · %d" % int(val * 10000.0)
	)
	vb.add_child(sens_sl)

	_on_graphics_preset_changed(GameManager.graphics_preset)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spacer)

	var quit := UiKit.button("QUIT TO DESKTOP", 34, Color(0.52, 0.44, 0.42))
	quit.pressed.connect(func(): get_tree().quit())
	vb.add_child(quit)


func _on_graphics_preset_changed(preset_name: String) -> void:
	for dict in [_preset_btns, _title_preset_btns]:
		for k in dict.keys():
			var btn: Button = dict[k]
			var active: bool = (str(k) == preset_name)
			btn.add_theme_stylebox_override("normal", UiKit.style(
				Color(0.16, 0.13, 0.07, 0.95) if active else Color(0.08, 0.10, 0.10, 0.90),
				UiKit.GOLD if active else Color(0.32, 0.36, 0.35, 0.45), 6, 6
			))
	if _fsr_sl:
		_fsr_sl.set_value_no_signal(GameManager.render_scale)
	if _fsr_lbl:
		_fsr_lbl.text = "Render Scale · %d%%" % int(GameManager.render_scale * 100.0)


func _toggle_pause(open: bool) -> void:
	if open:
		_pause_panel.visible = true
		if GameManager.state == GameManager.GameState.PLAYING:
			GameManager.toggle_pause()
	else:
		_pause_panel.visible = false
		if GameManager.state == GameManager.GameState.PAUSED:
			GameManager.toggle_pause()


func _resume_then(action: Callable) -> void:
	_pause_panel.visible = false
	if GameManager.state == GameManager.GameState.PAUSED:
		GameManager.toggle_pause()
	action.call()


func _build_death_menu() -> void:
	_death_panel = _new_overlay(0.82)
	var card := _card(_death_panel, 620, 430, Color(0.70, 0.24, 0.20, 0.7))

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var title := UiKit.label("IMON KHAN COLLAPSED", 24, Color(0.98, 0.48, 0.40), true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var sub := UiKit.label("The valley is not done with you yet.", 11, UiKit.MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)

	_death_reason_lbl = UiKit.label("Cause: exposure", 12, Color(0.86, 0.78, 0.72))
	_death_reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_death_reason_lbl)

	_death_stats_lbl = UiKit.label("", 10, UiKit.MUTED)
	_death_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_death_stats_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_death_stats_lbl)

	vb.add_child(_rule(Color(0.62, 0.30, 0.24, 0.5)))

	var respawn := UiKit.button("RECOVER AT OUR VILLAGE", 44, Color(0.86, 0.58, 0.34))
	respawn.pressed.connect(func():
		_death_panel.visible = false
		GameManager.respawn_player()
	)
	vb.add_child(respawn)

	var quit := UiKit.button("QUIT TO DESKTOP", 32, Color(0.50, 0.44, 0.40))
	quit.pressed.connect(func(): get_tree().quit())
	vb.add_child(quit)


func _on_player_died(reason: String) -> void:
	_toggle_inventory(false)
	_toggle_map(false)
	_toggle_journal(false)
	_toggle_shop(false)
	_dialogue_panel.visible = false
	_death_reason_lbl.text = "Cause: %s" % reason
	var p := GameManager.player
	if p and p.progress:
		_death_stats_lbl.text = "Survived %d days · Level %d · %d quests · %d discoveries" % [
			TimeWeather.current_day, p.progress.level,
			int(p.progress.stats.get("quests_completed", 0)),
			p.progress.discovered_regions.size(),
		]
	_death_panel.visible = true


# ---------------------------------------------------------------------------
# Shared helpers
# ---------------------------------------------------------------------------

func _close_other_overlays(keep_dialogue: bool = false) -> void:
	_inv_panel.visible = false
	_map_panel.visible = false
	_journal_panel.visible = false
	_shop_panel.visible = false
	if not keep_dialogue:
		_dialogue_panel.visible = false


func _on_inventory_changed() -> void:
	if _inv_panel.visible:
		_refresh_inventory_ui()
	elif _shop_panel.visible:
		_refresh_shop()
	elif _journal_panel.visible:
		_refresh_journal()


func _on_progress_changed(_level: int, _xp: float, _xp_next: float, _coins: int, _rep: int) -> void:
	if _inv_panel.visible:
		_refresh_inventory_ui()
	elif _journal_panel.visible:
		_refresh_journal()
	elif _shop_panel.visible:
		_refresh_shop()


func _distance_text(d: float) -> String:
	if d < 6.0:
		return "arrived"
	if d > 1000.0:
		return "%.1f km" % (d / 1000.0)
	return "%d m" % int(round(d))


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
