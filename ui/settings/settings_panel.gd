extends CanvasLayer
## Unified Settings (v1.0.1) — same features on phone + PC; layout adapts:
## touch / narrow screens get a wide card and tall rows, desktop a compact card.
## Opened from the Lobby and from the in-game pause menu (EventBus.settings_requested).

var _root: Control
var _quality: OptionButton
var _shadows: CheckBox
var _scale_slider: HSlider
var _scale_lbl: Label
var _fps: OptionButton
var _music: HSlider
var _sfx: HSlider
var _sens: HSlider


func _ready() -> void:
	layer = 30
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.visible = false


func is_phone_layout() -> bool:
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or get_viewport().get_visible_rect().size.x < 900.0


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.02, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var phone := is_phone_layout()
	var card := PanelContainer.new()
	card.set_anchors_preset(Control.PRESET_CENTER)
	var cw := 600.0 if not phone else 700.0
	card.position = -Vector2(cw, 330) * 0.5
	card.size = Vector2(cw, 660)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.09, 0.07, 0.97)
	sb.set_corner_radius_all(10)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.85, 0.70, 0.36, 0.9)
	sb.content_margin_left = 26
	sb.content_margin_right = 26
	sb.content_margin_top = 20
	sb.content_margin_bottom = 20
	card.add_theme_stylebox_override("panel", sb)
	_root.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 13)
	card.add_child(vb)

	var title := Label.new()
	title.text = "⚙  Settings / সেটিংস"
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(0.98, 0.93, 0.78))
	vb.add_child(title)

	var row_h := 52.0 if phone else 40.0

	_quality = OptionButton.new()
	for m in ["Auto", "Low", "Medium", "High"]:
		_quality.add_item(m)
	_quality.custom_minimum_size = Vector2(220, row_h)
	_quality.item_selected.connect(func(_i: int):
		GameManager.set_quality_mode(_quality.get_item_text(_quality.selected))
		AudioManager.play_ui("ui_click", -10.0))
	vb.add_child(_row("Graphics Quality / গ্রাফিক্স", _quality))

	_shadows = CheckBox.new()
	_shadows.text = "On"
	_shadows.custom_minimum_size = Vector2(120, row_h)
	_shadows.toggled.connect(func(on: bool):
		GameManager.shadows_enabled = on
		GameManager.apply_graphics_settings()
		GameManager.save_settings())
	vb.add_child(_row("Shadows / ছায়া", _shadows))

	_scale_slider = HSlider.new()
	_scale_slider.min_value = 0.55
	_scale_slider.max_value = 1.0
	_scale_slider.step = 0.05
	_scale_slider.custom_minimum_size = Vector2(220, row_h)
	_scale_lbl = Label.new()
	_scale_slider.value_changed.connect(func(v: float):
		GameManager.render_scale = v
		GameManager.apply_graphics_settings()
		GameManager.save_settings()
		_scale_lbl.text = "%d%%" % int(round(v * 100.0)))
	var scale_box := HBoxContainer.new()
	scale_box.add_child(_scale_slider)
	scale_box.add_child(_scale_lbl)
	vb.add_child(_row("Render Scale / রেজোলিউশন", scale_box))

	_fps = OptionButton.new()
	for f in ["Unlimited", "60 FPS", "30 FPS"]:
		_fps.add_item(f)
	_fps.custom_minimum_size = Vector2(220, row_h)
	_fps.item_selected.connect(func(i: int):
		GameManager.fps_cap = [0, 60, 30][i]
		GameManager.apply_all_settings()
		GameManager.save_settings())
	vb.add_child(_row("FPS Limit", _fps))

	_music = HSlider.new()
	_music.min_value = 0.0
	_music.max_value = 1.0
	_music.step = 0.05
	_music.custom_minimum_size = Vector2(220, row_h)
	_music.value_changed.connect(func(v: float):
		GameManager.music_volume = v
		GameManager.apply_audio_volumes()
		GameManager.save_settings())
	vb.add_child(_row("Ambience / পরিবেশের শব্দ", _music))

	_sfx = HSlider.new()
	_sfx.min_value = 0.0
	_sfx.max_value = 1.0
	_sfx.step = 0.05
	_sfx.custom_minimum_size = Vector2(220, row_h)
	_sfx.value_changed.connect(func(v: float):
		GameManager.sfx_volume = v
		GameManager.apply_audio_volumes()
		GameManager.save_settings())
	vb.add_child(_row("Sound FX / সাউন্ড", _sfx))

	_sens = HSlider.new()
	_sens.min_value = 0.5
	_sens.max_value = 2.0
	_sens.step = 0.1
	_sens.custom_minimum_size = Vector2(220, row_h)
	_sens.value_changed.connect(func(v: float):
		GameManager.mouse_sensitivity = 0.0022 * v
		GameManager.save_settings())
	vb.add_child(_row("Look Sensitivity", _sens))

	var close := Button.new()
	close.text = "বন্ধ করো / Close"
	close.custom_minimum_size = Vector2(240, row_h + 6)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(close_panel)
	vb.add_child(close)


func _row(label_text: String, control: Control) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(250, 40)
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", Color(0.88, 0.92, 0.85))
	h.add_child(l)
	h.add_child(control)
	return h


func open_panel() -> void:
	_refresh()
	_root.visible = true


func close_panel() -> void:
	_root.visible = false
	AudioManager.play_ui("ui_click", -10.0)


func _refresh() -> void:
	for i in range(_quality.item_count):
		if _quality.get_item_text(i) == GameManager.quality_mode:
			_quality.selected = i
	_shadows.button_pressed = GameManager.shadows_enabled
	_scale_slider.value = GameManager.render_scale
	_scale_lbl.text = "%d%%" % int(round(GameManager.render_scale * 100.0))
	_fps.selected = 0 if GameManager.fps_cap == 0 else (1 if GameManager.fps_cap >= 60 else 2)
	_music.value = GameManager.music_volume
	_sfx.value = GameManager.sfx_volume
	_sens.value = GameManager.mouse_sensitivity / 0.0022
