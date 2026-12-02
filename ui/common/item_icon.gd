extends Control
## Small procedural item icon painter used by the hotbar, inventory, shop and journal.

@export var item_id: String = ""
@export var icon_size: float = 38.0

var _item: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(icon_size, icon_size)
	_refresh()


func setup(id: String, sz: float = 38.0) -> void:
	item_id = id
	icon_size = sz
	custom_minimum_size = Vector2(sz, sz)
	_refresh()
	queue_redraw()


func _refresh() -> void:
	_item = ItemDatabase.get_item(item_id) if item_id != "" else {}


func _draw() -> void:
	var s := minf(size.x, size.y)
	if s <= 0.0:
		return
	var o := Vector2((size.x - s) * 0.5, (size.y - s) * 0.5)
	# subtle icon plate
	draw_circle(o + Vector2(s * 0.5, s * 0.5), s * 0.46, Color(0.0, 0.0, 0.0, 0.16))
	if item_id == "":
		return
	var col: Color = _item.get("color", Color(0.7, 0.75, 0.7))
	var p := func(x: float, y: float) -> Vector2:
		return o + Vector2(x * s, y * s)
	match item_id:
		"stone_axe", "iron_axe":
			_line(p.call(0.28, 0.82), p.call(0.64, 0.22), s * 0.075, Color(0.46, 0.32, 0.18))
			var metal := Color(0.72, 0.78, 0.84) if item_id == "iron_axe" else Color(0.62, 0.62, 0.58)
			_poly(PackedVector2Array([p.call(0.52, 0.30), p.call(0.80, 0.20), p.call(0.84, 0.42), p.call(0.60, 0.48)]), metal)
			_line(p.call(0.62, 0.25), p.call(0.68, 0.40), s * 0.025, Color(0.35, 0.38, 0.40))
		"bamboo_spear":
			_line(p.call(0.24, 0.84), p.call(0.68, 0.18), s * 0.06, Color(0.48, 0.68, 0.30))
			_poly(PackedVector2Array([p.call(0.66, 0.22), p.call(0.82, 0.08), p.call(0.76, 0.28)]), Color(0.72, 0.72, 0.68))
		"fishing_rod":
			_line(p.call(0.24, 0.80), p.call(0.72, 0.16), s * 0.05, Color(0.72, 0.60, 0.32))
			_line(p.call(0.72, 0.16), p.call(0.82, 0.62), s * 0.025, Color(0.86, 0.86, 0.78))
			draw_circle(p.call(0.82, 0.68), s * 0.055, Color(0.72, 0.82, 0.88))
		"torch":
			_line(p.call(0.38, 0.86), p.call(0.52, 0.48), s * 0.075, Color(0.44, 0.29, 0.16))
			_poly(PackedVector2Array([p.call(0.52, 0.48), p.call(0.58, 0.18), p.call(0.72, 0.38), p.call(0.62, 0.50)]), Color(1.0, 0.60, 0.16))
			_poly(PackedVector2Array([p.call(0.55, 0.46), p.call(0.60, 0.27), p.call(0.68, 0.40), p.call(0.61, 0.48)]), Color(1.0, 0.90, 0.48))
		"flashlight":
			_round_rect(p.call(0.20, 0.46), Vector2(s * 0.28, s * 0.18), s * 0.06, Color(0.62, 0.68, 0.72))
			_round_rect(p.call(0.44, 0.40), Vector2(s * 0.16, s * 0.30), s * 0.05, Color(0.84, 0.90, 0.94))
			_poly(PackedVector2Array([p.call(0.60, 0.42), p.call(0.88, 0.30), p.call(0.88, 0.70), p.call(0.60, 0.58)]), Color(1.0, 0.96, 0.72, 0.55))
		"bamboo":
			for i in range(3):
				var bx := 0.30 + float(i) * 0.14
				_line(p.call(bx + 0.03, 0.86), p.call(bx, 0.16), s * 0.055, Color(0.30, 0.60, 0.24).lightened(float(i) * 0.06))
				_line(p.call(bx - 0.02, 0.46), p.call(bx + 0.06, 0.46), s * 0.028, Color(0.66, 0.80, 0.40))
		"wood_log":
			_round_rect(o + Vector2(s * 0.16, s * 0.36), Vector2(s * 0.68, s * 0.28), s * 0.10, Color(0.50, 0.34, 0.19))
			draw_circle(p.call(0.80, 0.50), s * 0.12, Color(0.68, 0.50, 0.30))
			draw_circle(p.call(0.80, 0.50), s * 0.055, Color(0.42, 0.28, 0.16))
		"firewood":
			_line(p.call(0.20, 0.70), p.call(0.80, 0.36), s * 0.09, Color(0.56, 0.38, 0.21))
			_line(p.call(0.22, 0.38), p.call(0.78, 0.70), s * 0.09, Color(0.64, 0.45, 0.25))
		"stone":
			_poly(PackedVector2Array([p.call(0.20, 0.68), p.call(0.30, 0.34), p.call(0.64, 0.22), p.call(0.82, 0.50), p.call(0.68, 0.78), p.call(0.36, 0.80)]), Color(0.55, 0.57, 0.60))
			_line(p.call(0.32, 0.40), p.call(0.52, 0.52), s * 0.025, Color(0.40, 0.42, 0.44))
		"plant_fiber":
			for i in range(4):
				var bx := 0.28 + float(i) * 0.15
				_line(p.call(0.50, 0.84), p.call(bx, 0.18 + float(i % 2) * 0.10), s * 0.04, Color(0.45, 0.70, 0.30))
		"rope":
			draw_arc(p.call(0.50, 0.52), s * 0.28, 0.2, 5.9, 20, Color(0.76, 0.64, 0.42), s * 0.09)
			draw_arc(p.call(0.50, 0.52), s * 0.28, 0.2, 5.9, 20, Color(0.58, 0.46, 0.28), s * 0.025)
		"scrap_metal":
			_poly(PackedVector2Array([p.call(0.18, 0.62), p.call(0.30, 0.26), p.call(0.54, 0.34), p.call(0.66, 0.16), p.call(0.84, 0.50), p.call(0.70, 0.82), p.call(0.36, 0.78)]), Color(0.54, 0.60, 0.66))
			draw_circle(p.call(0.40, 0.48), s * 0.07, Color(0.30, 0.32, 0.34))
		"nails":
			for i in range(3):
				_line(p.call(0.28 + float(i) * 0.20, 0.78), p.call(0.30 + float(i) * 0.20, 0.22), s * 0.035, Color(0.76, 0.78, 0.82))
				draw_circle(p.call(0.30 + float(i) * 0.20, 0.22), s * 0.045, Color(0.82, 0.84, 0.88))
		"cloth":
			_round_rect(o + Vector2(s * 0.18, s * 0.28), Vector2(s * 0.64, s * 0.46), s * 0.06, Color(0.84, 0.79, 0.68))
			_line(p.call(0.18, 0.44), p.call(0.82, 0.44), s * 0.025, Color(0.66, 0.60, 0.48))
		"wild_herb":
			_line(p.call(0.50, 0.84), p.call(0.48, 0.40), s * 0.04, Color(0.30, 0.52, 0.22))
			_poly(PackedVector2Array([p.call(0.48, 0.54), p.call(0.20, 0.40), p.call(0.26, 0.16), p.call(0.50, 0.34)]), Color(0.34, 0.72, 0.34))
			_poly(PackedVector2Array([p.call(0.50, 0.46), p.call(0.78, 0.30), p.call(0.86, 0.48), p.call(0.56, 0.62)]), Color(0.42, 0.80, 0.38))
		"paddy_rice":
			_line(p.call(0.50, 0.86), p.call(0.50, 0.28), s * 0.035, Color(0.66, 0.58, 0.28))
			for i in range(5):
				var yy := 0.30 + float(i) * 0.09
				_line(p.call(0.50, yy + 0.04), p.call(0.30, yy), s * 0.035, Color(0.82, 0.74, 0.34))
				_line(p.call(0.50, yy + 0.04), p.call(0.70, yy), s * 0.035, Color(0.82, 0.74, 0.34))
		"radio_part":
			_round_rect(o + Vector2(s * 0.20, s * 0.36), Vector2(s * 0.58, s * 0.42), s * 0.06, Color(0.26, 0.34, 0.38))
			_round_rect(o + Vector2(s * 0.28, s * 0.44), Vector2(s * 0.22, s * 0.16), s * 0.03, Color(0.30, 0.72, 0.84))
			_line(p.call(0.68, 0.38), p.call(0.82, 0.12), s * 0.035, Color(0.76, 0.80, 0.82))
			draw_circle(p.call(0.82, 0.12), s * 0.04, Color(1.0, 0.35, 0.30))
		"coconut":
			draw_circle(p.call(0.50, 0.56), s * 0.30, Color(0.36, 0.56, 0.22))
			draw_circle(p.call(0.42, 0.48), s * 0.12, Color(0.58, 0.74, 0.32))
			draw_circle(p.call(0.40, 0.56), s * 0.025, Color(0.22, 0.30, 0.14))
			draw_circle(p.call(0.50, 0.60), s * 0.025, Color(0.22, 0.30, 0.14))
			draw_circle(p.call(0.46, 0.68), s * 0.025, Color(0.22, 0.30, 0.14))
		"raw_fish", "cooked_fish":
			var fish_col := Color(0.58, 0.72, 0.82) if item_id == "raw_fish" else Color(0.84, 0.57, 0.30)
			_poly(PackedVector2Array([p.call(0.14, 0.50), p.call(0.36, 0.30), p.call(0.66, 0.34), p.call(0.82, 0.50), p.call(0.66, 0.68), p.call(0.36, 0.70)]), fish_col)
			_poly(PackedVector2Array([p.call(0.80, 0.50), p.call(0.94, 0.32), p.call(0.94, 0.68)]), fish_col.darkened(0.12))
			draw_circle(p.call(0.36, 0.46), s * 0.035, Color(0.08, 0.08, 0.08))
		"raw_meat", "cooked_meat":
			var meat_col := Color(0.76, 0.30, 0.30) if item_id == "raw_meat" else Color(0.62, 0.34, 0.20)
			_poly(PackedVector2Array([p.call(0.22, 0.44), p.call(0.40, 0.24), p.call(0.72, 0.30), p.call(0.82, 0.54), p.call(0.62, 0.76), p.call(0.30, 0.70)]), meat_col)
			_line(p.call(0.36, 0.44), p.call(0.64, 0.48), s * 0.035, Color(0.90, 0.78, 0.66))
			_line(p.call(0.86, 0.52), p.call(0.78, 0.52), s * 0.10, Color(0.86, 0.80, 0.66))
		"cooked_rice":
			_poly(PackedVector2Array([p.call(0.18, 0.48), p.call(0.82, 0.48), p.call(0.70, 0.84), p.call(0.30, 0.84)]), Color(0.78, 0.72, 0.58))
			_round_rect(o + Vector2(s * 0.24, s * 0.34), Vector2(s * 0.52, s * 0.18), s * 0.09, Color(0.94, 0.92, 0.82))
			draw_circle(p.call(0.42, 0.40), s * 0.04, Color(0.96, 0.94, 0.86))
			draw_circle(p.call(0.56, 0.36), s * 0.035, Color(0.92, 0.90, 0.80))
		"canned_food":
			_round_rect(o + Vector2(s * 0.30, s * 0.22), Vector2(s * 0.40, s * 0.60), s * 0.06, Color(0.72, 0.34, 0.28))
			_rect(o + Vector2(s * 0.30, s * 0.38), Vector2(s * 0.40, s * 0.14), Color(0.86, 0.80, 0.60))
			draw_circle(p.call(0.50, 0.56), s * 0.08, Color(0.92, 0.86, 0.66))
		"dirty_water", "boiled_water":
			var wcol := Color(0.44, 0.58, 0.40) if item_id == "dirty_water" else Color(0.40, 0.76, 0.94)
			_poly(PackedVector2Array([p.call(0.50, 0.16), p.call(0.76, 0.52), p.call(0.68, 0.78), p.call(0.50, 0.88), p.call(0.32, 0.78), p.call(0.24, 0.52)]), wcol)
			draw_circle(p.call(0.44, 0.56), s * 0.06, wcol.lightened(0.35))
		"ginger_tea":
			_poly(PackedVector2Array([p.call(0.20, 0.42), p.call(0.76, 0.42), p.call(0.68, 0.82), p.call(0.28, 0.82)]), Color(0.88, 0.84, 0.74))
			_line(p.call(0.76, 0.50), p.call(0.90, 0.54), s * 0.06, Color(0.88, 0.84, 0.74))
			for i in range(2):
				var sx := 0.40 + float(i) * 0.16
				_line(p.call(sx, 0.34), p.call(sx + 0.04, 0.22), s * 0.025, Color(0.92, 0.92, 0.88, 0.7))
		"bandage":
			draw_circle(p.call(0.50, 0.50), s * 0.30, Color(0.92, 0.92, 0.88))
			draw_circle(p.call(0.50, 0.50), s * 0.14, Color(0.76, 0.76, 0.72))
			_line(p.call(0.50, 0.22), p.call(0.50, 0.78), s * 0.05, Color(0.82, 0.50, 0.46, 0.8))
			_line(p.call(0.22, 0.50), p.call(0.78, 0.50), s * 0.05, Color(0.82, 0.50, 0.46, 0.8))
		"herbal_poultice":
			_round_rect(o + Vector2(s * 0.28, s * 0.34), Vector2(s * 0.44, s * 0.48), s * 0.08, Color(0.56, 0.50, 0.36))
			_round_rect(o + Vector2(s * 0.32, s * 0.28), Vector2(s * 0.36, s * 0.12), s * 0.04, Color(0.34, 0.62, 0.32))
			_poly(PackedVector2Array([p.call(0.50, 0.56), p.call(0.36, 0.46), p.call(0.42, 0.36), p.call(0.54, 0.48)]), Color(0.46, 0.82, 0.42))
		_:
			_round_rect(o + Vector2(s * 0.18, s * 0.18), Vector2(s * 0.64, s * 0.64), s * 0.10, col)
			var initial := str(_item.get("name", "?")).substr(0, 1).to_upper()
			draw_string(font(), o + Vector2(s * 0.38, s * 0.64), initial, HORIZONTAL_ALIGNMENT_LEFT, -1, int(s * 0.36), Color(1, 1, 1, 0.85))


func _line(a: Vector2, b: Vector2, width: float, col: Color) -> void:
	draw_line(a, b, col, width, true)


func _poly(points: PackedVector2Array, col: Color) -> void:
	draw_colored_polygon(points, col)


func _rect(pos: Vector2, sz: Vector2, col: Color) -> void:
	draw_rect(Rect2(pos, sz), col)


func _round_rect(pos: Vector2, sz: Vector2, radius: float, col: Color) -> void:
	var r := minf(radius, minf(sz.x, sz.y) * 0.5)
	var pts := PackedVector2Array()
	for i in range(4):
		var cx := pos.x + (sz.x - r if i in [1, 2] else r)
		var cy := pos.y + (sz.y - r if i in [2, 3] else r)
		var start: float = [PI, PI * 1.5, 0.0, PI * 0.5][i]
		for k in range(5):
			var ang: float = start + (float(k) / 4.0) * PI * 0.5
			pts.append(Vector2(cx + cos(ang) * r, cy + sin(ang) * r))
	draw_colored_polygon(pts, col)


func font() -> Font:
	return ThemeDB.fallback_font
