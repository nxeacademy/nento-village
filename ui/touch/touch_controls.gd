extends CanvasLayer
## Mobile touch controls (v1.0.2 layout): virtual joystick (left), look-drag
## (right side), and action buttons. Only active on touchscreen devices while
## PLAYING. Movement uses polled input actions; buttons inject InputEventAction
## so the existing _unhandled_input handlers in player/menus receive them
## unchanged.
##
## v1.0.2 phone layout (findings_phone.md P1–P5, P10, P15):
## - ALL positioning is done with anchored containers / anchor offsets —
##   no one-time absolute layout, so the layout follows every resize
##   (plus an explicit size_changed hook that re-settles the joystick).
## - Action cluster: ONE 2x2 grid bottom-right, every button 92x92, gap 12:
##   RUN (top-left, latch) · JUMP (top-right) / USE (bottom-left) · E (bottom-right).
##   E gets a gold border while an interact prompt is active.
## - Zoom: the two floating bare buttons are gone — one pill panel
##   (+ over -, 52x52 each) whose bottom sits exactly 24px above JUMP's top.
## - MAP button removed (tapping the minimap opens the map — HUD side).
##   Pause "II" is 52x52 top-right at offsets (-68,14)-(-16,66), clear of the
##   minimap (180 wide at top-right, y78 — HUD agent's geometry).
##   PACK is 64x64 in the bottom area, 72px clear of USE's left edge.
## - Joystick: 180 diameter, 72 knob; base alpha 0.14, ring 0.45, knob 0.42;
##   anchored bottom-left at (28,-208)-(208,-28).
## - Build mode: ROTATE / CANCEL buttons appear only in build mode
##   (player exposes `build_mode`; EventBus.build_mode_toggled drives it too).
##   CANCEL injects `toggle_build` — the same action the "[B] Cancel" prompt
##   names. Extra utility buttons (LIGHT/CAM/JRNL) reuse the existing
##   toggle_flashlight / toggle_camera / toggle_journal actions.

var _root: Control
var _joy_base: Control
var _joy_knob: Control
var _joy_vector := Vector2.ZERO
var _joy_touch_id := -1
var _look_touch_pos := Vector2.ZERO
var _look_active := false

var _e_btn: Button
var _e_style: StyleBoxFlat
var _prompt_active := false
var _build_bar: HBoxContainer

const JOY_RADIUS := 90.0 # joystick diameter 180
const KNOB_SIZE := 72.0
const BTN := 92.0 # action-cluster button size
const GAP := 12.0 # cluster gap (>= 12 everywhere)
const EDGE := 28.0 # bottom/side margin for the bottom clusters


class JoyBase:
	extends Control
	func _draw() -> void:
		draw_circle(size * 0.5, size.x * 0.5, Color(1, 1, 1, 0.14))
		draw_arc(size * 0.5, size.x * 0.5, 0.0, TAU, 48, Color(1, 1, 1, 0.45), 3.0)


class JoyKnob:
	extends Control
	func _draw() -> void:
		draw_circle(size * 0.5, size.x * 0.5, Color(1, 1, 1, 0.42))
		draw_arc(size * 0.5, size.x * 0.5, 0.0, TAU, 40, Color(1, 1, 1, 0.55), 2.0)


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
	# Re-layout on resize: anchored containers follow automatically; this hook
	# just re-settles dynamic pieces (joystick knob) — P10.
	get_tree().root.size_changed.connect(_on_viewport_resized)
	EventBus.interaction_prompt_changed.connect(_on_interaction_prompt_changed)
	EventBus.build_mode_toggled.connect(_on_build_mode_toggled)


func _on_viewport_resized() -> void:
	_reset_knob()


func _process(_delta: float) -> void:
	var playing := GameManager.state == GameManager.GameState.PLAYING
	if _root.visible != playing:
		_root.visible = playing
		if not playing:
			_release_joystick()
			_look_active = false
	# Build bar visibility follows the player's exposed build_mode state
	# (signal-driven too; the poll covers entering via inventory clicks).
	if _build_bar and GameManager.player and "build_mode" in GameManager.player:
		_build_bar.visible = GameManager.player.build_mode


func _on_interaction_prompt_changed(_prompt: String, _sub: String, vis: bool) -> void:
	_prompt_active = vis
	_refresh_e_style()


func _on_build_mode_toggled(active: bool, _build_id: String) -> void:
	if _build_bar:
		_build_bar.visible = active


func _refresh_e_style() -> void:
	if _e_style == null:
		return
	if _prompt_active:
		_e_style.border_color = Color(0.96, 0.78, 0.38, 0.95) # gold
		_e_style.set_border_width_all(3)
	else:
		_e_style.border_color = Color(1, 1, 1, 0.35)
		_e_style.set_border_width_all(2)


# ---------------------------------------------------------------- look / pinch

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


# ------------------------------------------------------------------- joystick

func _build_joystick() -> void:
	_joy_base = JoyBase.new()
	_joy_base.custom_minimum_size = Vector2(JOY_RADIUS * 2.0, JOY_RADIUS * 2.0)
	# Anchored bottom-left: rect (28,-208)-(208,-28) at any viewport size.
	_joy_base.anchor_left = 0.0
	_joy_base.anchor_top = 1.0
	_joy_base.anchor_right = 0.0
	_joy_base.anchor_bottom = 1.0
	_joy_base.offset_left = 28.0
	_joy_base.offset_top = -208.0
	_joy_base.offset_right = 208.0
	_joy_base.offset_bottom = -28.0
	_joy_base.mouse_filter = Control.MOUSE_FILTER_STOP
	_joy_base.gui_input.connect(_on_joy_input)
	_root.add_child(_joy_base)

	_joy_knob = JoyKnob.new()
	_joy_knob.custom_minimum_size = Vector2(KNOB_SIZE, KNOB_SIZE)
	_joy_knob.size = Vector2(KNOB_SIZE, KNOB_SIZE)
	_joy_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_joy_base.add_child(_joy_knob)
	_reset_knob()


func _reset_knob() -> void:
	if _joy_knob:
		_joy_knob.position = Vector2(JOY_RADIUS - KNOB_SIZE * 0.5, JOY_RADIUS - KNOB_SIZE * 0.5)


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
	_joy_knob.position = center + off - Vector2(KNOB_SIZE, KNOB_SIZE) * 0.5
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


# -------------------------------------------------------------------- buttons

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


func _style_button(btn: Button, radius: int = 6) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.08, 0.55)
	sb.border_color = Color(1, 1, 1, 0.35)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	btn.add_theme_stylebox_override("normal", sb)
	var sb2 := sb.duplicate() as StyleBoxFlat
	sb2.bg_color = Color(0.96, 0.78, 0.38, 0.55)
	btn.add_theme_stylebox_override("pressed", sb2)
	return sb


func _make_button(text: String, size: Vector2, action: String, latch: bool = false, font_size: int = 15, radius: int = 6) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = size
	btn.size = size
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", font_size)
	_style_button(btn, radius)
	if latch:
		btn.toggle_mode = true
		btn.toggled.connect(func(on: bool): _inject_action(action, on))
	else:
		btn.button_down.connect(func(): _inject_action(action, true))
		btn.button_up.connect(func(): _inject_action(action, false))
	return btn


## Big main label + small sublabel stacked inside a button (P5 clarity).
func _set_button_labels(btn: Button, main: String, sub: String, main_size: int) -> void:
	btn.text = ""
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 0)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l1 := Label.new()
	l1.text = main
	l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l1.add_theme_font_size_override("font_size", main_size)
	l1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(l1)
	if sub != "":
		var l2 := Label.new()
		l2.text = sub
		l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l2.add_theme_font_size_override("font_size", 11)
		l2.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
		l2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(l2)
	btn.add_child(vb)


func _anchor(c: Control, left: float, top: float, right: float, bottom: float,
		a_left := 1.0, a_top := 1.0, a_right := 1.0, a_bottom := 1.0) -> void:
	c.anchor_left = a_left
	c.anchor_top = a_top
	c.anchor_right = a_right
	c.anchor_bottom = a_bottom
	c.offset_left = left
	c.offset_top = top
	c.offset_right = right
	c.offset_bottom = bottom


func _build_buttons() -> void:
	var cluster_span := BTN * 2.0 + GAP # 196

	# --- Action cluster: one 2x2 grid, bottom-right -------------------------
	var grid := GridContainer.new()
	grid.name = "ActionGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", int(GAP))
	grid.add_theme_constant_override("v_separation", int(GAP))
	grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_anchor(grid, -EDGE - cluster_span, -EDGE - cluster_span, -EDGE, -EDGE)
	_root.add_child(grid)

	var run_btn := _make_button("RUN", Vector2(BTN, BTN), "sprint", true, 16)
	grid.add_child(run_btn) # top-left
	var jump_btn := _make_button("JUMP", Vector2(BTN, BTN), "jump", false, 16)
	grid.add_child(jump_btn) # top-right
	var use_btn := _make_button("", Vector2(BTN, BTN), "primary_action", false, 20)
	_set_button_labels(use_btn, "USE", "Action", 22) # bottom-left
	grid.add_child(use_btn)
	_e_btn = _make_button("", Vector2(BTN, BTN), "interact", false, 20)
	_e_style = _e_btn.get_theme_stylebox("normal") as StyleBoxFlat
	_set_button_labels(_e_btn, "E", "Interact", 30) # bottom-right
	grid.add_child(_e_btn)
	_refresh_e_style()

	# --- Zoom pill panel: + over -, bottom exactly 24px above JUMP's top ----
	var pill := PanelContainer.new()
	pill.name = "ZoomPill"
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.05, 0.07, 0.08, 0.55)
	psb.border_color = Color(1, 1, 1, 0.35)
	psb.set_border_width_all(2)
	psb.set_corner_radius_all(30)
	psb.content_margin_left = 4
	psb.content_margin_right = 4
	psb.content_margin_top = 4
	psb.content_margin_bottom = 0 # so the "-" button's own bottom edge is the reference below
	pill.add_theme_stylebox_override("panel", psb)
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Panel: 60 wide (52 + 2x4 padding), 116 tall (4 pad + 52 + 8 gap + 52).
	# Bottom offset = -(EDGE + cluster 196 + 24) = -248, so the "-" button's
	# bottom edge sits exactly 24px above JUMP's top edge.
	_anchor(pill, -EDGE - 60.0, -248.0 - 116.0, -EDGE, -248.0)
	_root.add_child(pill)
	var zv := VBoxContainer.new()
	zv.add_theme_constant_override("separation", 8)
	zv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(zv)
	var zb1 := Button.new()
	zb1.name = "ZoomIn"
	zb1.text = "+"
	zb1.custom_minimum_size = Vector2(52, 52)
	zb1.size = Vector2(52, 52)
	zb1.focus_mode = Control.FOCUS_NONE
	zb1.add_theme_font_size_override("font_size", 20)
	_style_button(zb1, 24)
	zb1.pressed.connect(func(): _adjust_zoom(-0.7))
	zv.add_child(zb1)
	var zb2 := Button.new()
	zb2.name = "ZoomOut"
	zb2.text = "-"
	zb2.custom_minimum_size = Vector2(52, 52)
	zb2.size = Vector2(52, 52)
	zb2.focus_mode = Control.FOCUS_NONE
	zb2.add_theme_font_size_override("font_size", 20)
	_style_button(zb2, 24)
	zb2.pressed.connect(func(): _adjust_zoom(0.7))
	zv.add_child(zb2)

	# --- Pause: 52x52 top-right, clear of the minimap (spec offsets) -------
	var pause_btn := _make_button("II", Vector2(52, 52), "pause", false, 15)
	pause_btn.name = "PauseBtn"
	_anchor(pause_btn, -68.0, 14.0, -16.0, 66.0, 1.0, 0.0, 1.0, 0.0)
	_root.add_child(pause_btn)

	# --- PACK: 64x64 bottom area, right edge 72px left of USE's left edge --
	# USE left edge offset = -(EDGE + 196) = -224; PACK right = -224 - 72 = -296.
	var pack_btn := _make_button("PACK", Vector2(64, 64), "toggle_inventory", false, 13)
	pack_btn.name = "PackBtn"
	_anchor(pack_btn, -296.0 - 64.0, -EDGE - 64.0, -296.0, -EDGE)
	_root.add_child(pack_btn)

	# --- Build bar: ROTATE + CANCEL, only in build mode (P4) ---------------
	# Row above the cluster, right edge 12px left of the zoom pill.
	_build_bar = HBoxContainer.new()
	_build_bar.name = "BuildBar"
	_build_bar.add_theme_constant_override("separation", int(GAP))
	_build_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_bar.visible = false
	# width = 84 + 12 + 84 = 180; right offset -100 (pill left -88, minus 12);
	# bottom -248 (same line as pill bottom), height 52 -> top -300.
	_anchor(_build_bar, -100.0 - 180.0, -300.0, -100.0, -248.0)
	_root.add_child(_build_bar)
	var rot_btn := _make_button("ROTATE", Vector2(84, 52), "rotate_build", false, 12)
	rot_btn.name = "RotateBtn"
	_build_bar.add_child(rot_btn)
	var cancel_btn := _make_button("CANCEL", Vector2(84, 52), "toggle_build", false, 12)
	cancel_btn.name = "CancelBtn"
	_build_bar.add_child(cancel_btn)

	# --- Utility stack bottom-left, above the joystick (P4 extras) ---------
	var util := VBoxContainer.new()
	util.name = "UtilStack"
	util.add_theme_constant_override("separation", int(GAP))
	util.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 3 x 52 + 2 x 12 = 180 tall; bottom 24px above joystick top (-208-24=-232).
	_anchor(util, 28.0, -232.0 - 180.0, 28.0 + 52.0, -232.0, 0.0, 1.0, 0.0, 1.0)
	_root.add_child(util)
	var light_btn := _make_button("LIGHT", Vector2(52, 52), "toggle_flashlight", false, 10)
	light_btn.tooltip_text = "Flashlight"
	util.add_child(light_btn)
	var cam_btn := _make_button("CAM", Vector2(52, 52), "toggle_camera", false, 10)
	cam_btn.tooltip_text = "Camera view"
	util.add_child(cam_btn)
	var journal_btn := _make_button("JRNL", Vector2(52, 52), "toggle_journal", false, 10)
	journal_btn.tooltip_text = "Journal"
	util.add_child(journal_btn)
