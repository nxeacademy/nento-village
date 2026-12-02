extends CanvasLayer
## Nento Village loading screen — first scene of the game (canvas layer 100,
## above HUD layer 5 and menus layer 10, so it fully covers the build).
## Thread-loads the main scene, then drives its async world build with real
## progress, so a phone never sits on a frozen black screen.

const MAIN_SCENE := "res://scenes/main.tscn"
const LOGO := preload("res://assets/branding/nento_logo.png")

var _bar: ProgressBar
var _pct: Label
var _status: Label
var _tip: Label
var _logo: TextureRect
var _error_box: VBoxContainer
var _error_label: Label
var _fade: ColorRect

var _load_state := 0 # 0 idle, 1 threaded loading, 2 building, 3 done, -1 error
var _main_instance: Node = null
var _start_msec := 0
var _display_progress := 0.0
var _target_progress := 0.0
var _tip_timer := 0.0
var _tip_idx := 0
var _pulse := 0.0

const TIPS := [
	"Tip: বাঁশ কেটে Rahim Uncle-এর চায়ের স্টলে যাও — প্রথম quest ওখানেই।",
	"Tip: Press E near a cycle, campfire or villager to interact.",
	"Tip: ধান লাগাও farm plot-এ — ৯০ সেকেন্ডে ফসল তৈরি!",
	"Tip: Boil pond water at a campfire before drinking it.",
	"Tip: মাছ ধরতে pond-এর ধারে Fishing Rod হাতে নাও।",
	"Tip: Build a campfire [B] to cook fish and stay warm at night.",
]


func _ready() -> void:
	layer = 100
	_start_msec = Time.get_ticks_msec()
	_build_ui()
	_start_load()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.055, 0.11, 0.075)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	# Soft vertical gradient overlay via a second translucent rect (top light).
	var glow := ColorRect.new()
	glow.color = Color(0.10, 0.22, 0.13, 0.55)
	glow.set_anchors_preset(Control.PRESET_TOP_WIDE)
	glow.offset_bottom = 340
	add_child(glow)

	var center := VBoxContainer.new()
	center.set_anchors_preset(Control.PRESET_CENTER)
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 14)
	center.position = -Vector2(320, 300)
	center.size = Vector2(640, 600)
	add_child(center)

	_logo = TextureRect.new()
	_logo.texture = LOGO
	_logo.custom_minimum_size = Vector2(190, 190)
	_logo.size = Vector2(190, 190)
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE # without this the 1024px texture forces a giant rect
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center.add_child(_logo)

	var title := Label.new()
	title.text = "Nento Village"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color(0.98, 0.93, 0.78))
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 3)
	center.add_child(title)

	var sub := Label.new()
	sub.text = "গ্রামের সারভাইভাল অ্যাডভেঞ্চার  •  Village Survival Adventure"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 17)
	sub.add_theme_color_override("font_color", Color(0.75, 0.86, 0.72))
	center.add_child(sub)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(1, 18)
	center.add_child(spacer)

	_bar = ProgressBar.new()
	_bar.min_value = 0
	_bar.max_value = 100
	_bar.value = 0
	_bar.custom_minimum_size = Vector2(520, 26)
	_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_bar.show_percentage = false
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.02, 0.05, 0.03, 0.9)
	bar_bg.set_corner_radius_all(8)
	bar_bg.set_border_width_all(2)
	bar_bg.border_color = Color(0.85, 0.70, 0.36, 0.8)
	_bar.add_theme_stylebox_override("background", bar_bg)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color(0.36, 0.72, 0.32)
	bar_fill.set_corner_radius_all(8)
	_bar.add_theme_stylebox_override("fill", bar_fill)
	center.add_child(_bar)

	_pct = Label.new()
	_pct.text = "0%"
	_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pct.add_theme_font_size_override("font_size", 20)
	_pct.add_theme_color_override("font_color", Color(0.98, 0.93, 0.78))
	center.add_child(_pct)

	_status = Label.new()
	_status.text = "গেম লোড হচ্ছে… / Loading game…"
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.add_theme_font_size_override("font_size", 18)
	_status.add_theme_color_override("font_color", Color(0.88, 0.92, 0.85))
	center.add_child(_status)

	_tip = Label.new()
	_tip.text = TIPS[0]
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.add_theme_font_size_override("font_size", 15)
	_tip.add_theme_color_override("font_color", Color(0.65, 0.76, 0.64))
	center.add_child(_tip)

	_error_box = VBoxContainer.new()
	_error_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_error_box.add_theme_constant_override("separation", 10)
	_error_box.visible = false
	center.add_child(_error_box)
	_error_label = Label.new()
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error_label.add_theme_font_size_override("font_size", 17)
	_error_label.add_theme_color_override("font_color", Color(1.0, 0.55, 0.45))
	_error_box.add_child(_error_label)
	var retry := Button.new()
	retry.text = "আবার চেষ্টা করো / Retry"
	retry.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	retry.pressed.connect(_on_retry)
	_error_box.add_child(retry)

	var version := Label.new()
	version.text = "v1.0.2"
	version.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	version.offset_left = -70
	version.offset_top = -36
	version.add_theme_font_size_override("font_size", 14)
	version.add_theme_color_override("font_color", Color(0.6, 0.7, 0.6, 0.8))
	add_child(version)

	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 0)
	_fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade)


func _start_load() -> void:
	_error_box.visible = false
	_load_state = 1
	_target_progress = 0.02
	var err := ResourceLoader.load_threaded_request(MAIN_SCENE)
	if err != OK:
		_fail("Scene load could not start (error %d)." % err)


func _process(delta: float) -> void:
	_pulse += delta
	if _logo:
		var s := 1.0 + sin(_pulse * 2.2) * 0.018
		_logo.pivot_offset = _logo.size * 0.5
		_logo.scale = Vector2(s, s)
	_tip_timer += delta
	if _tip_timer > 3.2:
		_tip_timer = 0.0
		_tip_idx = (_tip_idx + 1) % TIPS.size()
		_tip.text = TIPS[_tip_idx]

	if _load_state == 1:
		var prog: Array = []
		var st := ResourceLoader.load_threaded_get_status(MAIN_SCENE, prog)
		if not prog.is_empty():
			_target_progress = maxf(_target_progress, float(prog[0]) * 0.12)
		match st:
			ResourceLoader.THREAD_LOAD_LOADED:
				_begin_build()
			ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				_fail("Game files failed to load. / গেম ফাইল লোড হয়নি।")
	elif _load_state == 2 or _load_state == 3:
		pass

	_display_progress = lerpf(_display_progress, _target_progress, minf(1.0, delta * 7.0))
	if _target_progress >= 1.0 and _load_state == 3:
		_display_progress = minf(1.0, _display_progress + delta * 0.8)
	_bar.value = _display_progress * 100.0
	_pct.text = "%d%%" % int(round(_display_progress * 100.0))


func _begin_build() -> void:
	_load_state = 2
	var packed := ResourceLoader.load_threaded_get(MAIN_SCENE) as PackedScene
	if packed == null:
		_fail("Main scene is missing or corrupted.")
		return
	_main_instance = packed.instantiate()
	_main_instance.set("external_build_control", true)
	# Add behind the loading UI (index 0) so the loader stays visible.
	get_tree().root.add_child(_main_instance)
	get_tree().root.move_child(_main_instance, 0)
	_main_instance.build_world_async(_on_build_progress)


func _on_build_progress(fraction: float, label: String) -> void:
	# World build owns 12%..97% of the bar.
	_target_progress = maxf(_target_progress, 0.12 + fraction * 0.85)
	_status.text = label
	if fraction >= 1.0 and _load_state == 2:
		_load_state = 3
		_finish()


func _finish() -> void:
	# Minimum ~1s on screen so the splash never flashes, then fade into game.
	var elapsed := float(Time.get_ticks_msec() - _start_msec) / 1000.0
	if elapsed < 1.0:
		await get_tree().create_timer(1.0 - elapsed).timeout
	_target_progress = 1.0
	await get_tree().create_timer(0.25).timeout
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", 1.0, 0.35)
	await tw.finished
	# We are inside the root's child list alongside Main; hand over fully.
	queue_free()


func _fail(msg: String) -> void:
	_load_state = -1
	_status.text = "লোড হয়নি / Loading failed"
	_error_label.text = msg
	_error_box.visible = true


func _on_retry() -> void:
	if _main_instance and is_instance_valid(_main_instance):
		_main_instance.queue_free()
		_main_instance = null
	_start_msec = Time.get_ticks_msec()
	_display_progress = 0.0
	_target_progress = 0.0
	_status.text = "গেম লোড হচ্ছে… / Loading game…"
	_start_load()
