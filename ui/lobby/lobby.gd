extends CanvasLayer
## Lobby (v1.0.1) — main-menu hub shown after loading, over the live orbiting
## village camera. Same features on Android + Windows; layout adapts
## (touch/narrow = bigger buttons). Multiplayer is a locked Coming Soon tile
## with a live countdown to GameManager.MULTIPLAYER_TARGET_DATETIME.
## It NEVER attempts any network connection.

const LOGO := preload("res://assets/branding/nento_logo.png")

var _root: Control
var _countdown_lbl: Label
var _mp_status: Label
var settings_panel: CanvasLayer = null


func _ready() -> void:
	layer = 20
	_build()


func is_phone_layout() -> bool:
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile") or get_viewport().get_visible_rect().size.x < 900.0


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.02, 0.16) # subtle readability dim only — was 0.38 and washed out the village backdrop
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var phone := is_phone_layout()
	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER)
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 12)
	center.position = -Vector2(340, 350)
	center.size = Vector2(680, 700)
	_root.add_child(center)

	var logo := TextureRect.new()
	logo.texture = LOGO
	var ls := 200.0 if not phone else 170.0
	logo.custom_minimum_size = Vector2(ls, ls)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE # without this the 1024px texture forces a giant rect
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.add_child(logo)

	var title := Label.new()
	title.text = "Nento Village"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 46)
	title.add_theme_color_override("font_color", Color(0.98, 0.93, 0.78))
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 3)
	center.add_child(title)

	var btn_h := 62.0 if phone else 52.0

	var sp := _make_button("▶  SINGLE PLAYER / একা খেলো", Color(0.30, 0.62, 0.28), btn_h)
	sp.pressed.connect(_on_single_player)
	center.add_child(sp)

	if SaveManager.has_save():
		var cont := _make_button("↻  CONTINUE / আগের খেলা", Color(0.25, 0.45, 0.62), btn_h)
		cont.pressed.connect(_on_continue)
		center.add_child(cont)

	var mp := _make_button("🔒  MULTIPLAYER", Color(0.35, 0.35, 0.38), btn_h)
	mp.pressed.connect(_on_multiplayer)
	center.add_child(mp)

	_countdown_lbl = Label.new()
	_countdown_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_lbl.add_theme_font_size_override("font_size", 19)
	_countdown_lbl.add_theme_color_override("font_color", Color(0.96, 0.82, 0.45))
	center.add_child(_countdown_lbl)

	_mp_status = Label.new()
	_mp_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_mp_status.add_theme_font_size_override("font_size", 15)
	_mp_status.add_theme_color_override("font_color", Color(0.85, 0.88, 0.85))
	center.add_child(_mp_status)

	var st := _make_button("⚙  SETTINGS / সেটিংস", Color(0.30, 0.38, 0.45), btn_h)
	st.pressed.connect(func():
		AudioManager.play_ui("ui_click", -8.0)
		if settings_panel and settings_panel.has_method("open_panel"):
			settings_panel.open_panel())
	center.add_child(st)

	var quit_btn := _make_button("✕  QUIT / বের হও", Color(0.45, 0.30, 0.28), btn_h)
	quit_btn.pressed.connect(func(): get_tree().quit())
	center.add_child(quit_btn)


func _make_button(text: String, col: Color, h: float) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(430, h)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 20)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(col, 0.92)
	sb.set_corner_radius_all(8)
	sb.set_border_width_all(2)
	sb.border_color = Color(0.95, 0.85, 0.55, 0.75)
	b.add_theme_stylebox_override("normal", sb)
	var sb2 := sb.duplicate() as StyleBoxFlat
	sb2.bg_color = Color(col.lightened(0.18), 0.98)
	b.add_theme_stylebox_override("hover", sb2)
	b.add_theme_stylebox_override("pressed", sb2)
	return b


func _process(_delta: float) -> void:
	if _countdown_lbl and visible:
		_countdown_lbl.text = "Multiplayer আসছে: %s" % GameManager.multiplayer_countdown_text()


func _on_single_player() -> void:
	AudioManager.play_ui("ui_click", -6.0)
	visible = false
	GameManager.start_new_game()


func _on_continue() -> void:
	AudioManager.play_ui("ui_click", -6.0)
	visible = false
	if not SaveManager.load_game():
		GameManager.start_new_game()


func _on_multiplayer() -> void:
	# Locked Coming Soon — deliberately NO networking of any kind.
	AudioManager.play_ui("ui_click", -8.0)
	_mp_status.text = "শীঘ্রই আসছে! / Coming Soon — Multiplayer এখনো চালু হয়নি।"
