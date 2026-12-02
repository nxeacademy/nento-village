extends Control
## Stylised painted portrait busts for the HUD, dialogue box and journal.
## Each character is drawn procedurally so the game ships without external art.

const UiKit := preload("res://ui/common/ui_kit.gd")

@export var portrait_id: String = "imon"

var _config: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	custom_minimum_size = Vector2(84, 96)
	_apply_config()
	queue_redraw()


func setup(id: String) -> void:
	portrait_id = id
	_apply_config()
	queue_redraw()


func _apply_config() -> void:
	_config = _config_for(portrait_id)


func _config_for(id: String) -> Dictionary:
	match id:
		"morol":
			return {
				"skin": Color(0.62, 0.44, 0.33), "skin_light": Color(0.74, 0.55, 0.42),
				"hair": Color(0.86, 0.86, 0.83), "beard": Color(0.90, 0.90, 0.87),
				"cloth": Color(0.88, 0.86, 0.79), "trim": Color(0.52, 0.58, 0.50),
				"headwear": "cap", "headwear_col": Color(0.94, 0.93, 0.88),
				"bg1": Color(0.13, 0.18, 0.17), "bg2": Color(0.07, 0.10, 0.10), "age": 0.85,
			}
		"rahim_tea", "rahim":
			return {
				"skin": Color(0.54, 0.37, 0.26), "skin_light": Color(0.66, 0.47, 0.34),
				"hair": Color(0.10, 0.09, 0.08), "beard": Color(0.12, 0.10, 0.09),
				"cloth": Color(0.42, 0.31, 0.20), "trim": Color(0.78, 0.66, 0.42),
				"headwear": "cap", "headwear_col": Color(0.62, 0.58, 0.42),
				"bg1": Color(0.19, 0.15, 0.11), "bg2": Color(0.09, 0.08, 0.07), "age": 0.55,
			}
		"market_trader", "tariq":
			return {
				"skin": Color(0.47, 0.32, 0.23), "skin_light": Color(0.59, 0.42, 0.31),
				"hair": Color(0.08, 0.07, 0.07), "beard": Color(0.09, 0.08, 0.07),
				"cloth": Color(0.20, 0.30, 0.36), "trim": Color(0.56, 0.44, 0.30),
				"headwear": "none", "headwear_col": Color(0, 0, 0),
				"bg1": Color(0.10, 0.16, 0.19), "bg2": Color(0.06, 0.09, 0.11), "age": 0.45,
			}
		"farida":
			return {
				"skin": Color(0.63, 0.45, 0.33), "skin_light": Color(0.75, 0.57, 0.44),
				"hair": Color(0.08, 0.06, 0.06), "beard": Color(0, 0, 0),
				"cloth": Color(0.58, 0.25, 0.28), "trim": Color(0.86, 0.66, 0.42),
				"headwear": "scarf", "headwear_col": Color(0.70, 0.35, 0.34),
				"bg1": Color(0.20, 0.12, 0.13), "bg2": Color(0.10, 0.06, 0.07), "age": 0.30,
			}
		"nabil":
			return {
				"skin": Color(0.59, 0.42, 0.31), "skin_light": Color(0.71, 0.53, 0.41),
				"hair": Color(0.07, 0.06, 0.06), "beard": Color(0, 0, 0),
				"cloth": Color(0.26, 0.38, 0.27), "trim": Color(0.62, 0.52, 0.32),
				"headwear": "none", "headwear_col": Color(0, 0, 0),
				"bg1": Color(0.10, 0.18, 0.13), "bg2": Color(0.06, 0.10, 0.08), "age": 0.12,
			}
		"salim":
			return {
				"skin": Color(0.56, 0.40, 0.29), "skin_light": Color(0.68, 0.50, 0.38),
				"hair": Color(0.48, 0.47, 0.44), "beard": Color(0.56, 0.55, 0.51),
				"cloth": Color(0.36, 0.38, 0.34), "trim": Color(0.68, 0.62, 0.48),
				"headwear": "fisher", "headwear_col": Color(0.20, 0.28, 0.33),
				"bg1": Color(0.09, 0.15, 0.18), "bg2": Color(0.05, 0.08, 0.10), "age": 0.70,
			}
		_:
			return {
				"skin": Color(0.69, 0.49, 0.36), "skin_light": Color(0.81, 0.61, 0.47),
				"hair": Color(0.07, 0.06, 0.06), "beard": Color(0.10, 0.09, 0.08),
				"cloth": Color(0.20, 0.25, 0.21), "trim": Color(0.66, 0.34, 0.20),
				"headwear": "none", "headwear_col": Color(0, 0, 0),
				"bg1": Color(0.14, 0.17, 0.14), "bg2": Color(0.07, 0.09, 0.08), "age": 0.35,
			}


func _draw() -> void:
	if _config.is_empty():
		_apply_config()
	var s := minf(size.x, size.y)
	var o := Vector2((size.x - s) * 0.5, (size.y - s) * 0.5)
	var p := func(x: float, y: float) -> Vector2:
		return o + Vector2(x * s, y * s)

	var bg1: Color = _config["bg1"]
	var bg2: Color = _config["bg2"]
	for i in range(24):
		var t := float(i) / 23.0
		draw_rect(Rect2(o + Vector2(0, t * s), Vector2(s, s / 24.0 + 1.0)), bg1.lerp(bg2, t))

	# Warm halo behind the head.
	draw_circle(p.call(0.5, 0.40), s * 0.31, Color(0.90, 0.72, 0.42, 0.07))
	draw_circle(p.call(0.5, 0.40), s * 0.24, Color(0.95, 0.80, 0.52, 0.05))

	var skin: Color = _config["skin"]
	var skin_light: Color = _config["skin_light"]
	var cloth: Color = _config["cloth"]
	var trim: Color = _config["trim"]
	var hair: Color = _config["hair"]

	# Shoulders / robe.
	var shoulders := PackedVector2Array([
		p.call(0.04, 1.02), p.call(0.04, 0.86), p.call(0.14, 0.74),
		p.call(0.30, 0.68), p.call(0.70, 0.68), p.call(0.86, 0.74),
		p.call(0.96, 0.86), p.call(0.96, 1.02),
	])
	draw_colored_polygon(shoulders, cloth)
	draw_colored_polygon(PackedVector2Array([
		p.call(0.30, 0.68), p.call(0.70, 0.68), p.call(0.64, 0.78),
		p.call(0.58, 0.84), p.call(0.42, 0.84), p.call(0.36, 0.78),
	]), cloth.lightened(0.10))
	# Collar trim.
	draw_polyline(PackedVector2Array([
		p.call(0.31, 0.70), p.call(0.42, 0.82), p.call(0.50, 0.86),
		p.call(0.58, 0.82), p.call(0.69, 0.70),
	]), trim.darkened(0.18), s * 0.018, true)
	# Cloth folds.
	draw_line(p.call(0.18, 0.86), p.call(0.27, 0.99), cloth.darkened(0.20), s * 0.012, true)
	draw_line(p.call(0.82, 0.86), p.call(0.74, 0.99), cloth.darkened(0.20), s * 0.012, true)
	draw_line(p.call(0.50, 0.88), p.call(0.50, 1.0), cloth.darkened(0.16), s * 0.010, true)

	# Neck.
	_ellipse(p.call(0.50, 0.65), Vector2(s * 0.072, s * 0.105), skin.darkened(0.08))
	_ellipse(p.call(0.50, 0.63), Vector2(s * 0.058, s * 0.075), skin)

	# Ears.
	for ex in [0.294, 0.706]:
		_ellipse(p.call(ex, 0.415), Vector2(s * 0.032, s * 0.050), skin.darkened(0.05))
		_ellipse(p.call(ex, 0.415), Vector2(s * 0.018, s * 0.032), skin_light.darkened(0.08))

	# Face.
	_ellipse(p.call(0.50, 0.405), Vector2(s * 0.196, s * 0.232), skin)
	# Cheek light and jaw shadow.
	_ellipse(p.call(0.445, 0.445), Vector2(s * 0.085, s * 0.10), skin_light.lerp(skin, 0.35))
	_ellipse(p.call(0.50, 0.535), Vector2(s * 0.145, s * 0.082), skin.darkened(0.055))
	# Brow shading.
	_ellipse(p.call(0.50, 0.335), Vector2(s * 0.165, s * 0.052), skin.darkened(0.06))

	# Hair mass / headwear behind the face line.
	var headwear := str(_config["headwear"])
	var headwear_col: Color = _config["headwear_col"]
	if headwear == "scarf":
		_ellipse(p.call(0.50, 0.335), Vector2(s * 0.228, s * 0.225), headwear_col.darkened(0.12))
		draw_colored_polygon(PackedVector2Array([
			p.call(0.28, 0.36), p.call(0.23, 0.58), p.call(0.27, 0.84),
			p.call(0.40, 0.80), p.call(0.35, 0.58), p.call(0.38, 0.40),
		]), headwear_col)
		draw_colored_polygon(PackedVector2Array([
			p.call(0.72, 0.36), p.call(0.77, 0.58), p.call(0.73, 0.84),
			p.call(0.60, 0.80), p.call(0.65, 0.58), p.call(0.62, 0.40),
		]), headwear_col.darkened(0.05))
		draw_polyline(PackedVector2Array([
			p.call(0.31, 0.30), p.call(0.41, 0.22), p.call(0.59, 0.22), p.call(0.69, 0.30),
		]), headwear_col.lightened(0.22), s * 0.012, true)
	else:
		_ellipse(p.call(0.50, 0.318), Vector2(s * 0.207, s * 0.185), hair)
		# Sideburns.
		draw_colored_polygon(PackedVector2Array([
			p.call(0.31, 0.34), p.call(0.31, 0.49), p.call(0.355, 0.47), p.call(0.355, 0.33),
		]), hair)
		draw_colored_polygon(PackedVector2Array([
			p.call(0.69, 0.34), p.call(0.69, 0.49), p.call(0.645, 0.47), p.call(0.645, 0.33),
		]), hair)

	if headwear == "cap":
		_ellipse(p.call(0.50, 0.285), Vector2(s * 0.205, s * 0.135), headwear_col)
		draw_rect(Rect2(p.call(0.285, 0.295), Vector2(s * 0.43, s * 0.042)), headwear_col.darkened(0.12))
		draw_line(p.call(0.30, 0.285), p.call(0.70, 0.285), headwear_col.lightened(0.25), s * 0.008, true)
	elif headwear == "fisher":
		_ellipse(p.call(0.50, 0.275), Vector2(s * 0.208, s * 0.115), headwear_col)
		draw_rect(Rect2(p.call(0.24, 0.29), Vector2(s * 0.52, s * 0.035)), headwear_col.darkened(0.18))
		draw_line(p.call(0.33, 0.255), p.call(0.67, 0.255), headwear_col.lightened(0.22), s * 0.007, true)
	elif headwear == "scarf":
		# Forehead band of the headscarf.
		_ellipse(p.call(0.50, 0.315), Vector2(s * 0.208, s * 0.142), headwear_col)
		draw_line(p.call(0.30, 0.315), p.call(0.70, 0.315), headwear_col.lightened(0.18), s * 0.010, true)
	else:
		# Loose fringe.
		var fringe := PackedVector2Array([
			p.call(0.29, 0.31), p.call(0.34, 0.20), p.call(0.44, 0.235),
			p.call(0.50, 0.18), p.call(0.57, 0.24), p.call(0.66, 0.20),
			p.call(0.71, 0.32), p.call(0.60, 0.28), p.call(0.50, 0.31),
			p.call(0.40, 0.275),
		])
		draw_colored_polygon(fringe, hair)

	# Eyebrows.
	var brow_col := hair.darkened(0.08)
	draw_line(p.call(0.389, 0.365), p.call(0.463, 0.353), brow_col, s * 0.017, true)
	draw_line(p.call(0.537, 0.353), p.call(0.611, 0.365), brow_col, s * 0.017, true)

	# Eye sockets.
	_ellipse(p.call(0.425, 0.392), Vector2(s * 0.050, s * 0.028), skin.darkened(0.09))
	_ellipse(p.call(0.575, 0.392), Vector2(s * 0.050, s * 0.028), skin.darkened(0.09))
	# Sclera and irises.
	_ellipse(p.call(0.425, 0.391), Vector2(s * 0.038, s * 0.019), Color(0.93, 0.91, 0.86))
	_ellipse(p.call(0.575, 0.391), Vector2(s * 0.038, s * 0.019), Color(0.93, 0.91, 0.86))
	var iris_col := Color(0.32, 0.20, 0.11)
	if portrait_id in ["nabil", "salim"]:
		iris_col = Color(0.22, 0.31, 0.24)
	draw_circle(p.call(0.425, 0.392), s * 0.0125, iris_col)
	draw_circle(p.call(0.575, 0.392), s * 0.0125, iris_col)
	draw_circle(p.call(0.425, 0.392), s * 0.006, Color(0.03, 0.03, 0.03))
	draw_circle(p.call(0.575, 0.392), s * 0.006, Color(0.03, 0.03, 0.03))
	draw_circle(p.call(0.421, 0.388), s * 0.0032, Color(1, 1, 1, 0.9))
	draw_circle(p.call(0.571, 0.388), s * 0.0032, Color(1, 1, 1, 0.9))
	# Eyelids / lashes.
	draw_line(p.call(0.388, 0.383), p.call(0.462, 0.380), skin.darkened(0.28), s * 0.006, true)
	draw_line(p.call(0.538, 0.380), p.call(0.612, 0.383), skin.darkened(0.28), s * 0.006, true)

	# Nose: bridge shading, tip, nostril hints.
	draw_line(p.call(0.50, 0.398), p.call(0.486, 0.458), skin.darkened(0.10), s * 0.010, true)
	_ellipse(p.call(0.50, 0.468), Vector2(s * 0.030, s * 0.020), skin_light.darkened(0.04))
	draw_circle(p.call(0.484, 0.474), s * 0.0055, skin.darkened(0.32))
	draw_circle(p.call(0.516, 0.474), s * 0.0055, skin.darkened(0.32))
	# Cheek smiles.
	draw_line(p.call(0.444, 0.49), p.call(0.463, 0.496), skin.darkened(0.12), s * 0.005, true)
	draw_line(p.call(0.537, 0.496), p.call(0.556, 0.49), skin.darkened(0.12), s * 0.005, true)

	# Mouth.
	var lip := Color(0.48, 0.25, 0.22).lerp(skin, 0.25)
	draw_line(p.call(0.462, 0.512), p.call(0.538, 0.512), lip.darkened(0.2), s * 0.010, true)
	draw_line(p.call(0.468, 0.518), p.call(0.532, 0.518), lip, s * 0.005, true)
	draw_line(p.call(0.478, 0.505), p.call(0.522, 0.505), skin_light.darkened(0.05), s * 0.005, true)

	var beard: Color = _config["beard"]
	var age := float(_config["age"])
	if beard.a > 0.0 and beard.b > 0.0:
		# Beard / jaw shadow.
		var beard_pts := PackedVector2Array([
			p.call(0.315, 0.42), p.call(0.335, 0.545), p.call(0.40, 0.615),
			p.call(0.50, 0.64), p.call(0.60, 0.615), p.call(0.665, 0.545),
			p.call(0.685, 0.42), p.call(0.645, 0.50), p.call(0.59, 0.545),
			p.call(0.50, 0.555), p.call(0.41, 0.545), p.call(0.355, 0.50),
		])
		draw_colored_polygon(beard_pts, beard.darkened(0.12))
		# Moustache.
		draw_colored_polygon(PackedVector2Array([
			p.call(0.438, 0.495), p.call(0.50, 0.487), p.call(0.562, 0.495),
			p.call(0.545, 0.510), p.call(0.50, 0.503), p.call(0.455, 0.510),
		]), beard)
		# Beard texture strokes.
		for i in range(5):
			var bx := 0.42 + float(i) * 0.04
			draw_line(p.call(bx, 0.545), p.call(bx - 0.012, 0.60), beard.darkened(0.26), s * 0.004, true)

	# Age and weathering.
	if age > 0.4:
		draw_line(p.call(0.355, 0.455), p.call(0.385, 0.472), skin.darkened(0.16), s * 0.005, true)
		draw_line(p.call(0.615, 0.455), p.call(0.645, 0.472), skin.darkened(0.16), s * 0.005, true)
	if age > 0.65:
		draw_line(p.call(0.455, 0.328), p.call(0.485, 0.335), skin.darkened(0.18), s * 0.004, true)
		draw_line(p.call(0.515, 0.335), p.call(0.545, 0.328), skin.darkened(0.18), s * 0.004, true)

	# Collar cloth overlay in the foreground.
	draw_colored_polygon(PackedVector2Array([
		p.call(0.335, 0.705), p.call(0.42, 0.835), p.call(0.50, 0.875),
		p.call(0.58, 0.835), p.call(0.665, 0.705), p.call(0.60, 0.755),
		p.call(0.50, 0.805), p.call(0.40, 0.755),
	]), cloth.darkened(0.08))
	draw_polyline(PackedVector2Array([
		p.call(0.335, 0.705), p.call(0.42, 0.835), p.call(0.50, 0.875),
		p.call(0.58, 0.835), p.call(0.665, 0.705),
	]), trim, s * 0.010, true)

	# Warm rim light from the left.
	draw_arc(p.call(0.50, 0.41), s * 0.20, 2.05, 3.35, 26, Color(1.0, 0.83, 0.55, 0.20), s * 0.012, true)

	# Vignette bottom.
	for i in range(8):
		var t := float(i) / 7.0
		draw_rect(Rect2(o + Vector2(0, s * (0.82 + t * 0.18)), Vector2(s, s * 0.025 + 1.0)), Color(0.02, 0.03, 0.03, 0.10 + t * 0.12))

	# Frame.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.74, 0.60, 0.34, 0.45), false, 1.0)


func _ellipse(center: Vector2, radii: Vector2, col: Color) -> void:
	var pts := PackedVector2Array()
	var steps := 28
	for i in range(steps):
		var a := TAU * float(i) / float(steps)
		pts.append(center + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	draw_colored_polygon(pts, col)
