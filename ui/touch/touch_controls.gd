extends CanvasLayer
## Mobile touch controls (v1.0): virtual joystick (left), look-drag (right side),
## and action buttons. Only active on touchscreen devices while PLAYING.
## Movement uses polled input actions; buttons inject InputEventAction so the
## existing _unhandled_input handlers in player/menus receive them unchanged.

var _root: Control
var _joy_base: Control
var _joy_knob: ColorRect
var _joy_center := Vector2.ZERO
var _joy_vector := Vector2.ZERO
var _joy_touch_id := -1
var _look_touch_pos := Vector2.ZERO
var _look_active := false
var _sprint_latched := false

const JOY_RADIUS := 95.0


class JoyBase:
	extends Control
	func _draw() -> void:
		draw_circle(size * 0.5, size.x * 0.5, Color(1, 1, 1, 0.07))
		draw_arc(size * 0.5, size.x * 0.5, 0.0, TAU, 48, Color(1, 1, 1, 0.30), 2.5)


static func should_enable() -> bool:
	if "--touch" in OS.get_cmdline_user_args():
		return true
	return DisplayServer.is_touchscreen_available() or OS.has_feature("mobile")


func _ready() -> void:
	layer = 4
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build_look_area()
	_build_joystick()
	_build_buttons()
	_root.visible = false


func _process(_delta: float) -> void:
	var playing := GameManager.state == GameManager.GameState.PLAYING
	if _root.visible != playing:
		_root.visible = playing
		if not playing:
			_release_joystick()
			_look_active = false


func _build_look_area() -> void:
	var look := Control.new()
	look.set_anchors_preset(Control.PRESET_FULL_RECT)
	look.mouse_filter = Control.MOUSE_FILTER_STOP
	look.gui_input.connect(_on_look_input)
	_root.add_child(look)


var _touches: Dictionary = {}
var _pinch_dist := 0.0

func _adjust_zoom(d: float) -> void:
	var p = GameManager.player
	if p and "third_person_dist" in p:
		p.third_person_dist = clampf(p.third_person_dist + d, 2.0, 7.5)


func _on_look_input(event: InputEvent) -> void:
	# Pinch zoom (two-finger) — same zoom as PC mouse wheel.
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		if _touches.size() == 2:
			var pts: Array = _touches.values()
			_pinch_dist = (pts[0] as Vector2).distance_to(pts[1])
		return
	if event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() == 2:
			var pts: Array = _touches.values()
			var nd: float = (pts[0] as Vector2).distance_to(pts[1])
			if _pinch_dist > 0.0:
				_adjust_zoom((_pinch_dist - nd) * 0.012)
			_pinch_dist = nd
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_look_active = event.pressed
		_look_touch_pos = event.position
	elif event is InputEventMouseMotion and _look_active:
		var rel: Vector2 = event.relative
		var p = GameManager.player
		if p and "yaw" in p:
			p.yaw -= rel.x * GameManager.mouse_sensitivity * 1.6
			p.pitch = clampf(p.pitch - rel.y * GameManager.mouse_sensitivity * 1.6, deg_to_rad(-68.0), deg_to_rad(62.0))
		_look_touch_pos = event.position


func _build_joystick() -> void:
	_joy_base = JoyBase.new()
	_joy_base.custom_minimum_size = Vector2(JOY_RADIUS * 2.0, JOY_RADIUS * 2.0)
	_joy_base.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_joy_base.offset_left = 36.0
	_joy_base.offset_top = -36.0 - JOY_RADIUS * 2.0
	_joy_base.offset_right = 36.0 + JOY_RADIUS * 2.0
	_joy_base.offset_bottom = -36.0
	_joy_base.mouse_filter = Control.MOUSE_FILTER_STOP
	_joy_base.gui_input.connect(_on_joy_input)
	_root.add_child(_joy_base)

	_joy_knob = ColorRect.new()
	_joy_knob.color = Color(1, 1, 1, 0.28)
	_joy_knob.custom_minimum_size = Vector2(64, 64)
	_joy_knob.size = Vector2(64, 64)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.add_child(_joy_knob)
	_reset_knob()


func _reset_knob() -> void:
	_joy_knob.position = Vector2(JOY_RADIUS - 32.0, JOY_RADIUS - 32.0)


func _on_joy_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_joy_touch_id = 1
			_update_joy(event.position)
		else:
			_release_joystick()
	elif event is InputEventMouseMotion and _joy_touch_id >= 0:
		_update_joy(event.position)


func _update_joy(local_pos: Vector2) -> void:
	var center := Vector2(JOY_RADIUS, JOY_RADIUS)
	var off := local_pos - center
	if off.length() > JOY_RADIUS:
		off = off.normalized() * JOY_RADIUS
	_joy_vector = off / JOY_RADIUS
	_joy_knob.position = center + off - Vector2(32, 32)
	_apply_joy_actions()


func _apply_joy_actions() -> void:
	_set_action("move_forward", _joy_vector.y < -0.35)
	_set_action("move_backward", _joy_vector.y > 0.35)
	_set_action("move_left", _joy_vector.x < -0.35)
	_set_action("move_right", _joy_vector.x > 0.35)


func _release_joystick() -> void:
	_joy_touch_id = -1
	_joy_vector = Vector2.ZERO
	for a in ["move_forward", "move_backward", "move_left", "move_right"]:
		_set_action(a, false)
	if _joy_knob:
		_reset_knob()


func _set_action(action: String, pressed: bool) -> void:
	if pressed and not Input.is_action_pressed(action):
		Input.action_press(action)
	elif not pressed and Input.is_action_pressed(action):
		Input.action_release(action)


func _inject_action(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _make_button(text: String, pos: Vector2, size: float, action: String, latch: bool = false) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(size, size)
	btn.size = Vector2(size, size)
	btn.position = pos
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 15)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.08, 0.55)
	sb.border_color = Color(1, 1, 1, 0.35)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(6)
	btn.add_theme_stylebox_override("normal", sb)
	var sb2 := sb.duplicate() as StyleBoxFlat
	sb2.bg_color = Color(0.96, 0.78, 0.38, 0.55)
	btn.add_theme_stylebox_override("pressed", sb2)
	if latch:
		btn.toggle_mode = true
		btn.toggled.connect(func(on: bool): _inject_action(action, on))
	else:
		btn.button_down.connect(func(): _inject_action(action, true))
		btn.button_up.connect(func(): _inject_action(action, false))
	_root.add_child(btn)
	return btn


func _build_buttons() -> void:
	# Right-bottom cluster (positions set in _notification on resize via anchors below)
	var vp := Vector2(1600, 900)
	# Use anchored containers instead of absolute vp: anchor to bottom-right manually in ready deferred
	call_deferred("_layout_buttons")


var _btns: Array[Button] = []

func _layout_buttons() -> void:
	var size := get_viewport().get_visible_rect().size
	var bx := size.x - 210.0
	var by := size.y - 230.0
	_btns.append(_make_button("USE", Vector2(bx, by + 70), 92, "primary_action"))
	_btns.append(_make_button("E", Vector2(bx + 110, by + 90), 72, "interact"))
	_btns.append(_make_button("JUMP", Vector2(bx + 105, by - 5), 72, "jump"))
	_btns.append(_make_button("RUN", Vector2(bx - 95, by + 95), 64, "sprint", true))
	_btns.append(_make_button("PACK", Vector2(size.x - 300, 18), 58, "toggle_inventory"))
	_btns.append(_make_button("MAP", Vector2(size.x - 232, 18), 58, "toggle_map"))
	_btns.append(_make_button("II", Vector2(size.x - 164, 18), 58, "pause"))
	# Zoom buttons (phone equivalent of PC scroll zoom)
	var zb1 := Button.new()
	zb1.text = "+"
	zb1.custom_minimum_size = Vector2(56, 56)
	zb1.size = Vector2(56, 56)
	zb1.position = Vector2(size.x - 84, size.y - 320)
	zb1.focus_mode = Control.FOCUS_NONE
	zb1.pressed.connect(func(): _adjust_zoom(-0.7))
	_root.add_child(zb1)
	_btns.append(zb1)
	var zb2 := Button.new()
	zb2.text = "-"
	zb2.custom_minimum_size = Vector2(56, 56)
	zb2.size = Vector2(56, 56)
	zb2.position = Vector2(size.x - 84, size.y - 252)
	zb2.focus_mode = Control.FOCUS_NONE
	zb2.pressed.connect(func(): _adjust_zoom(0.7))
	_root.add_child(zb2)
	_btns.append(zb2)
