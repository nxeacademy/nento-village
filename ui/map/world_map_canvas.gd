extends Control
## Illustrated aerial map of Nento Valley. Click to place a waypoint; hover for POI details.

const UiKit := preload("res://ui/common/ui_kit.gd")
const WorldTerrainData := preload("res://world/terrain/world_terrain_data.gd")

var _bg_style: StyleBoxFlat
var _map_rect: Rect2 = Rect2()
var _map_px: float = 0.0
var _origin: Vector2 = Vector2.ZERO
var _hover_poi: Dictionary = {}
var _pulse: float = 0.0
var _region_rects: Array[Rect2] = []


func _ready() -> void:
	custom_minimum_size = Vector2(760, 560)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = false
	_bg_style = UiKit.style(Color(0.035, 0.050, 0.058, 0.98), Color(0.72, 0.60, 0.34, 0.6), 12, 8)
	set_process(true)


func _process(delta: float) -> void:
	_pulse += delta
	queue_redraw()


func _layout_map() -> void:
	var pad := 18.0
	_map_px = minf(size.x - pad * 2.0, size.y - pad * 2.0)
	_origin = Vector2((size.x - _map_px) * 0.5, (size.y - _map_px) * 0.5)
	_map_rect = Rect2(_origin, Vector2(_map_px, _map_px))


func _to_screen(x: float, z: float) -> Vector2:
	return _origin + Vector2((x + 800.0) / 1600.0 * _map_px, (z + 800.0) / 1600.0 * _map_px)


func _screen_to_world(p: Vector2) -> Vector3:
	var nx := clampf((p.x - _origin.x) / maxf(1.0, _map_px), 0.0, 1.0)
	var nz := clampf((p.y - _origin.y) / maxf(1.0, _map_px), 0.0, 1.0)
	var x := -800.0 + nx * 1600.0
	var z := -800.0 + nz * 1600.0
	var y := 4.8
	if GameManager.world_root and GameManager.world_root.has_method("get_terrain_height"):
		y = GameManager.world_root.get_terrain_height(x, z)
	return Vector3(x, y, z)


func _draw() -> void:
	_layout_map()
	draw_style_box(_bg_style, Rect2(Vector2.ZERO, size))
	var tex := Cartography.get_texture()
	if tex:
		draw_texture_rect(tex, _map_rect, false)
	# Parchment vignette corner washes
	var wash := Color(0.03, 0.04, 0.04, 0.18)
	draw_rect(Rect2(_map_rect.position, Vector2(_map_rect.size.x, 30)), wash)
	draw_rect(Rect2(Vector2(_map_rect.position.x, _map_rect.end.y - 30), Vector2(_map_rect.size.x, 30)), wash)

	_draw_grid()
	_draw_features()
	_draw_buildings()
	_draw_region_labels()
	_draw_pois()
	_draw_cycles()
	_draw_waypoint()
	_draw_player()
	_draw_compass()
	_draw_scale_bar()
	_draw_hover_card()
	# Frame
	draw_rect(_map_rect, Color(0.78, 0.66, 0.42, 0.55), false, 1.5)


func _draw_grid() -> void:
	for i in range(1, 8):
		var t := float(i) / 8.0
		var p1 := _map_rect.position + Vector2(_map_rect.size.x * t, 0)
		var p2 := _map_rect.position + Vector2(_map_rect.size.x * t, _map_rect.size.y)
		draw_line(p1, p2, Color(1, 1, 1, 0.035), 1.0)
		var q1 := _map_rect.position + Vector2(0, _map_rect.size.y * t)
		var q2 := _map_rect.position + Vector2(_map_rect.size.x, _map_rect.size.y * t)
		draw_line(q1, q2, Color(1, 1, 1, 0.035), 1.0)


func _draw_features() -> void:
	if not GameManager.world_root:
		return
	var td = GameManager.world_root.get("terrain_data")
	if td == null:
		return
	var data := td as WorldTerrainData

	# River & creek with cartographic casing
	for line in [data.river_curve, data.creek_curve]:
		var pts := PackedVector2Array()
		for p in line:
			pts.append(_to_screen(p.x, p.y))
		if pts.size() > 1:
			draw_polyline(pts, Color(0.06, 0.16, 0.20, 0.75), 11.0, true)
			draw_polyline(pts, Color(0.20, 0.48, 0.57, 0.95), 7.5, true)
			draw_polyline(pts, Color(0.40, 0.68, 0.72, 0.55), 2.0, true)

	# Pond and lake discs
	draw_circle(_to_screen(WorldTerrainData.POND_CENTER.x, WorldTerrainData.POND_CENTER.y), 54.0 / 1600.0 * _map_px, Color(0.15, 0.40, 0.48, 0.9))
	draw_circle(_to_screen(WorldTerrainData.LAKE_CENTER.x, WorldTerrainData.LAKE_CENTER.y), 62.0 / 1600.0 * _map_px, Color(0.13, 0.35, 0.43, 0.9))

	# Dirt roads
	for rd in [data.dirt_road_ns, data.dirt_road_ew]:
		var pts := PackedVector2Array()
		for p in rd:
			pts.append(_to_screen(p.x, p.y))
		draw_polyline(pts, Color(0.32, 0.24, 0.14, 0.7), 6.0, true)
		draw_polyline(pts, Color(0.70, 0.57, 0.36, 0.95), 3.2, true)

	# Highway, avenue, depot spur (asphalt)
	for hw in [data.transition_highway, data.town_avenue_se, data.depot_spur]:
		var pts := PackedVector2Array()
		for p in hw:
			pts.append(_to_screen(p.x, p.y))
		draw_polyline(pts, Color(0.12, 0.14, 0.15, 0.8), 7.0, true)
		draw_polyline(pts, Color(0.50, 0.52, 0.50, 0.95), 3.4, true)

	# Bridges as bright crossings
	_draw_bridge(Vector3(-142, 0, 20), 44.0, deg_to_rad(-14.0))
	_draw_bridge(Vector3(-215, 0, -75), 36.0, deg_to_rad(88.0))

	# Fountain plaza
	var plaza := _to_screen(0, -120)
	var plaza_r := 34.0 / 1600.0 * _map_px
	draw_circle(plaza, plaza_r, Color(0.72, 0.67, 0.55, 0.55))
	draw_arc(plaza, plaza_r, 0, TAU, 48, Color(0.92, 0.82, 0.55, 0.85), 1.8, true)
	draw_circle(plaza, 5.0 / 1600.0 * _map_px + 2.0, Color(0.35, 0.65, 0.72, 0.95))

	# Market plot tint
	var mkt := Rect2(_to_screen(56, -60), Vector2(84.0 / 1600.0 * _map_px, 54.0 / 1600.0 * _map_px))
	draw_rect(mkt, Color(0.82, 0.66, 0.34, 0.12))
	draw_rect(mkt, Color(0.84, 0.70, 0.42, 0.30), false, 1.0)


func _draw_bridge(pos: Vector3, length: float, rot: float) -> void:
	var p := _to_screen(pos.x, pos.z)
	var dir := Vector2(sin(rot), cos(rot))
	var half := dir * (length * 0.5 / 1600.0 * _map_px)
	var width := 9.0 / 800.0 * _map_px * 0.5
	var perp := Vector2(-dir.y, dir.x) * width
	var a := p - half
	var b := p + half
	draw_line(a + perp, b + perp, Color(0.88, 0.86, 0.78, 0.95), 3.0, true)
	draw_line(a - perp, b - perp, Color(0.88, 0.86, 0.78, 0.95), 3.0, true)
	draw_line(a, b, Color(0.62, 0.64, 0.60, 0.9), 2.0)


func _draw_buildings() -> void:
	for b in Cartography.get_buildings():
		var p := _to_screen(float(b["x"]), float(b["z"]))
		var ang := deg_to_rad(float(b.get("rot", 0.0)))
		var w: float = float(b.get("w", 8.0)) / 1600.0 * _map_px
		var d: float = float(b.get("d", 6.0)) / 1600.0 * _map_px
		w = maxf(w, 1.4)
		d = maxf(d, 1.4)
		var col := Color(0.56, 0.49, 0.38, 0.95)
		if b.get("landmark", false):
			col = Color(0.70, 0.56, 0.40, 0.98)
		if b.get("stall", false):
			col = Color(0.74, 0.55, 0.30, 0.92)
		if b.get("water", false):
			col = Color(0.50, 0.38, 0.24, 0.95)
		draw_set_transform(p + Vector2(1.2, 1.6), ang, Vector2.ONE)
		draw_rect(Rect2(Vector2(-w * 0.5, -d * 0.5), Vector2(w, d)), Color(0.06, 0.05, 0.04, 0.35))
		draw_set_transform(p, ang, Vector2.ONE)
		draw_rect(Rect2(Vector2(-w * 0.5, -d * 0.5), Vector2(w, d)), col)
		draw_rect(Rect2(Vector2(-w * 0.5, -d * 0.5), Vector2(w, d)), Color(0.24, 0.20, 0.15, 0.7), false, 0.7)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_region_labels() -> void:
	_region_rects.clear()
	var f := UiKit.font(true)
	_label_shadow(_to_screen(-10, 495), "OUR VILLAGE", 19, Color(0.98, 0.90, 0.66, 0.95), f)
	_label_shadow(_to_screen(-112, -38), "VALLEY TOWN", 19, Color(0.98, 0.90, 0.66, 0.95), f)
	_label_shadow(_to_screen(-372, -300), "THE WILDS", 16, Color(0.72, 0.84, 0.68, 0.80), f)
	_label_shadow(_to_screen(238, -170), "EASTERN TERRACES", 13, Color(0.86, 0.85, 0.62, 0.78), f)


func _label_shadow(pos: Vector2, text: String, fsize: int, col: Color, f: Font, align_left: bool = false, width: float = -1.0) -> void:
	var draw_pos := pos
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
	if not align_left:
		draw_pos.x -= w * 0.5
	draw_string_outline(f, draw_pos, text, HORIZONTAL_ALIGNMENT_LEFT, width, fsize, 4, Color(0.03, 0.04, 0.04, 0.85))
	draw_string(f, draw_pos, text, HORIZONTAL_ALIGNMENT_LEFT, width, fsize, col)
	_region_rects.append(Rect2(draw_pos.x - 4, pos.y - float(fsize) - 2, w + 8, float(fsize) + 8))


func _draw_pois() -> void:
	var placed: Array[Rect2] = _region_rects.duplicate()
	for poi in Cartography.get_pois():
		var wp: Vector3 = poi["pos"]
		var p := _to_screen(wp.x, wp.z)
		var major := bool(poi.get("major", false))
		_draw_poi_icon(p, str(poi.get("kind", "home")), 1.0 if major else 0.72)
		if major:
			var f := UiKit.font(true)
			var label := str(poi.get("label", ""))
			var fsize := 11
			var tw := f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x
			# Try above, below, right, left, then a taller offset; skip any
			# candidate that would collide with a region label or another POI.
			var candidates := [
				Vector2(p.x - tw * 0.5, p.y - 13),
				Vector2(p.x - tw * 0.5, p.y + 22),
				Vector2(p.x + 11, p.y + 4),
				Vector2(p.x - tw - 11, p.y + 4),
				Vector2(p.x - tw * 0.5, p.y - 28),
			]
			var chosen: Vector2 = candidates[0]
			for cand in candidates:
				var r := Rect2(cand.x - 3, cand.y - float(fsize), tw + 6, float(fsize) + 5)
				if r.position.x < _map_rect.position.x + 3 or r.end.x > _map_rect.end.x - 3:
					continue
				if r.position.y < _map_rect.position.y + 3 or r.end.y > _map_rect.end.y - 3:
					continue
				var clash := false
				for other in placed:
					if other.intersects(r):
						clash = true
						break
				if not clash:
					chosen = cand
					break
			draw_string_outline(f, chosen, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, 4, Color(0.03, 0.04, 0.04, 0.9))
			draw_string(f, chosen, label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, Color(0.98, 0.94, 0.82, 0.95))
			placed.append(Rect2(chosen.x - 3, chosen.y - float(fsize), tw + 6, float(fsize) + 5))


func _draw_poi_icon(p: Vector2, kind: String, scale: float) -> void:
	var s := 5.0 * scale
	var back := Color(0.05, 0.07, 0.07, 0.82)
	draw_circle(p, s + 3.0, back)
	match kind:
		"mosque":
			draw_circle(p + Vector2(0, -1), s * 0.85, Color(0.94, 0.91, 0.82))
			draw_rect(Rect2(p + Vector2(-s * 0.9, s * 0.1), Vector2(s * 1.8, s * 0.8)), Color(0.94, 0.91, 0.82))
			draw_circle(p + Vector2(0, -1), s * 0.45, Color(0.68, 0.52, 0.28))
		"home":
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s * 1.2), p + Vector2(-s * 1.15, 0), p + Vector2(s * 1.15, 0)]), Color(0.86, 0.64, 0.40))
			draw_rect(Rect2(p + Vector2(-s * 0.8, 0), Vector2(s * 1.6, s * 1.0)), Color(0.88, 0.82, 0.70))
		"tea":
			draw_rect(Rect2(p + Vector2(-s * 0.9, 0), Vector2(s * 1.8, s * 0.9)), Color(0.86, 0.78, 0.62))
			draw_arc(p + Vector2(-s * 0.6, 0), s * 0.55, 0, PI, 10, Color(0.96, 0.94, 0.86), 2.0)
			draw_line(p + Vector2(-s * 0.9, 0), p + Vector2(s * 0.9, 0), Color(0.74, 0.30, 0.24), 2.0)
		"water":
			draw_circle(p, s * 0.95, Color(0.32, 0.66, 0.78))
			draw_arc(p, s * 0.55, PI, TAU, 10, Color(0.78, 0.90, 0.93), 1.5)
		"tree":
			draw_line(p + Vector2(0, s), p, Color(0.50, 0.36, 0.22), 2.0)
			draw_circle(p + Vector2(0, -s * 0.3), s * 0.85, Color(0.38, 0.68, 0.30))
		"field":
			draw_colored_polygon(PackedVector2Array([p + Vector2(-s, s * 0.8), p + Vector2(-s * 0.4, -s * 0.9), p + Vector2(s * 0.4, -s * 0.6), p + Vector2(s, s * 0.9)]), Color(0.72, 0.68, 0.30))
			draw_line(p + Vector2(-s * 0.5, s * 0.6), p + Vector2(s * 0.4, s * 0.4), Color(0.45, 0.50, 0.20), 1.0)
		"bridge":
			draw_rect(Rect2(p + Vector2(-s * 1.2, -s * 0.35), Vector2(s * 2.4, s * 0.7)), Color(0.78, 0.78, 0.74))
			draw_line(p + Vector2(-s * 1.2, -s * 0.5), p + Vector2(s * 1.2, -s * 0.5), Color(0.95, 0.94, 0.88), 1.2)
			draw_line(p + Vector2(-s * 1.2, s * 0.5), p + Vector2(s * 1.2, s * 0.5), Color(0.95, 0.94, 0.88), 1.2)
		"plaza":
			draw_circle(p, s * 0.9, Color(0.82, 0.78, 0.62))
			draw_circle(p, s * 0.45, Color(0.36, 0.68, 0.74))
		"market":
			draw_colored_polygon(PackedVector2Array([p + Vector2(-s, s * 0.9), p + Vector2(-s * 0.7, -s * 0.5), p + Vector2(0, -s * 1.1), p + Vector2(s * 0.7, -s * 0.5), p + Vector2(s, s * 0.9)]), Color(0.88, 0.64, 0.28))
			draw_line(p + Vector2(-s * 0.8, s * 0.6), p + Vector2(s * 0.8, s * 0.6), Color(0.58, 0.32, 0.20), 1.5)
		"warehouse":
			draw_rect(Rect2(p + Vector2(-s * 1.1, -s * 0.7), Vector2(s * 2.2, s * 1.4)), Color(0.58, 0.62, 0.64))
			draw_rect(Rect2(p + Vector2(-s * 0.5, -s * 0.35), Vector2(s, s * 0.7)), Color(0.28, 0.32, 0.34))
		"wilds":
			draw_colored_polygon(PackedVector2Array([p + Vector2(-s, s), p + Vector2(0, -s), p + Vector2(s, s)]), Color(0.30, 0.48, 0.30))
			draw_colored_polygon(PackedVector2Array([p + Vector2(-s * 1.1, s), p + Vector2(-s * 0.3, -s * 0.4), p + Vector2(s * 0.5, s)]), Color(0.22, 0.38, 0.24))
		"well":
			draw_rect(Rect2(p + Vector2(-s * 0.8, -s * 0.5), Vector2(s * 1.6, s * 1.0)), Color(0.62, 0.60, 0.54))
			draw_circle(p, s * 0.35, Color(0.24, 0.34, 0.38))
		"quest":
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0)]), Color(1.0, 0.82, 0.30))
		_:
			draw_circle(p, s, Color(0.86, 0.78, 0.56))


func _draw_cycles() -> void:
	var f := UiKit.font(true)
	for cyc in get_tree().get_nodes_in_group("cycles"):
		if cyc is Node3D and cyc.rider == null:
			var cp := _to_screen(cyc.global_position.x, cyc.global_position.z)
			draw_circle(cp, 4.5, Color(0.24, 0.88, 0.58))
			draw_arc(cp, 5.5, 0.0, TAU, 12, Color(0.95, 0.98, 0.90), 1.2)
			draw_string(f, cp + Vector2(7, 4), "Cycle", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.75, 0.96, 0.82))


func _draw_waypoint() -> void:
	if GameManager.waypoint == Vector3.INF:
		return
	var p := _to_screen(GameManager.waypoint.x, GameManager.waypoint.z)
	var pulse := 0.5 + 0.5 * sin(_pulse * 3.2)
	draw_circle(p, 10.0 + pulse * 5.0, Color(1.0, 0.78, 0.30, 0.15))
	draw_arc(p, 7.0 + pulse * 2.0, 0, TAU, 20, Color(1.0, 0.82, 0.38, 0.9), 2.0, true)
	draw_line(p + Vector2(0, -3), p + Vector2(0, -22), Color(0.95, 0.82, 0.44, 0.9), 1.5)
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -22), p + Vector2(14, -18), p + Vector2(0, -13)]), Color(0.96, 0.55, 0.24))
	var f := UiKit.font(true)
	draw_string_outline(f, p + Vector2(7, -24), GameManager.waypoint_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 4, Color(0.03, 0.04, 0.04, 0.9))
	draw_string(f, p + Vector2(7, -24), GameManager.waypoint_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.90, 0.68))


func _draw_player() -> void:
	if not GameManager.player:
		return
	var wp := GameManager.player.global_position
	var p := _to_screen(wp.x, wp.z)
	var yaw: float = GameManager.player.yaw
	var dir := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-dir.y, dir.x)
	var tip := p + dir * 11.0
	var left := p - dir * 6.0 + side * 6.0
	var right := p - dir * 6.0 - side * 6.0
	draw_colored_polygon(PackedVector2Array([tip, left, right]), Color(0.18, 0.84, 1.0))
	draw_polyline(PackedVector2Array([tip, left, right, tip]), Color(0.04, 0.10, 0.14), 1.5)
	draw_circle(p, 2.0, Color(0.92, 0.98, 1.0))

	var quest := Cartography.get_quest_poi()
	if not quest.is_empty():
		var qp := _to_screen((quest["pos"] as Vector3).x, (quest["pos"] as Vector3).z)
		var pulse := 0.5 + 0.5 * sin(_pulse * 2.5)
		draw_circle(qp, 12.0 + pulse * 4.0, Color(1.0, 0.78, 0.28, 0.10))
		_draw_poi_icon(qp, "quest", 1.2)
		var f := UiKit.font(true)
		draw_string_outline(f, qp + Vector2(9, -9), "MAIN QUEST", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, 3, Color(0.03, 0.04, 0.04, 0.9))
		draw_string(f, qp + Vector2(9, -9), "MAIN QUEST", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(1.0, 0.85, 0.42))


func _draw_compass() -> void:
	var c := _map_rect.position + Vector2(_map_rect.size.x - 40, 40)
	draw_circle(c, 22.0, Color(0.04, 0.06, 0.07, 0.75))
	draw_arc(c, 22.0, 0, TAU, 32, Color(0.82, 0.70, 0.44, 0.75), 1.2, true)
	var n := c + Vector2(0, -15)
	draw_colored_polygon(PackedVector2Array([n, n + Vector2(-5, 10), n + Vector2(0, 6), n + Vector2(5, 10)]), Color(0.96, 0.84, 0.52))
	var f := UiKit.font(true)
	draw_string(f, c + Vector2(-5, -24), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.96, 0.90, 0.74))


func _draw_scale_bar() -> void:
	var p := _map_rect.position + Vector2(18, _map_rect.size.y - 24)
	var len := 100.0 / 1600.0 * _map_px
	draw_line(p, p + Vector2(len, 0), Color(0.95, 0.92, 0.82, 0.9), 2.0)
	draw_line(p + Vector2(0, -4), p + Vector2(0, 4), Color(0.95, 0.92, 0.82, 0.9), 2.0)
	draw_line(p + Vector2(len, -4), p + Vector2(len, 4), Color(0.95, 0.92, 0.82, 0.9), 2.0)
	var f := UiKit.font(true)
	draw_string_outline(f, p + Vector2(0, 16), "100 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, 3, Color(0.03, 0.04, 0.04, 0.9))
	draw_string(f, p + Vector2(0, 16), "100 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.95, 0.92, 0.82))


func _draw_hover_card() -> void:
	if _hover_poi.is_empty():
		return
	var wp: Vector3 = _hover_poi["pos"]
	var p := _to_screen(wp.x, wp.z)
	var title := str(_hover_poi.get("label", ""))
	var sub := str(_hover_poi.get("sub", ""))
	var f := UiKit.font(true)
	var fr := UiKit.font(false)
	var w := maxf(f.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x, fr.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x) + 24.0
	var box := Rect2(p + Vector2(14, 10), Vector2(maxf(w, 150), 44))
	box.position.x = clampf(box.position.x, _map_rect.position.x + 6, _map_rect.end.x - box.size.x - 6)
	box.position.y = clampf(box.position.y, _map_rect.position.y + 6, _map_rect.end.y - box.size.y - 6)
	draw_rect(box, Color(0.04, 0.06, 0.07, 0.92))
	draw_rect(box, Color(0.88, 0.74, 0.44, 0.65), false, 1.0)
	draw_string(f, box.position + Vector2(10, 17), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.98, 0.92, 0.76))
	draw_string(fr, box.position + Vector2(10, 33), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.72, 0.78, 0.78))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var mp := get_local_mouse_position()
		var nearest: Dictionary = {}
		var best := 15.0
		for poi in Cartography.get_pois():
			var wp: Vector3 = poi["pos"]
			var p := _to_screen(wp.x, wp.z)
			var d := p.distance_to(mp)
			if d < best:
				best = d
				nearest = poi
		if nearest != _hover_poi:
			_hover_poi = nearest
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not _map_rect.has_point(event.position):
			return
		var world := _screen_to_world(event.position)
		var nearest: Dictionary = {}
		var best := 30.0
		for poi in Cartography.get_pois():
			var wp: Vector3 = poi["pos"]
			var d := Vector2(wp.x - world.x, wp.z - world.z).length()
			if d < best:
				best = d
				nearest = poi
		if not nearest.is_empty():
			GameManager.set_waypoint(nearest["pos"], nearest["label"])
		else:
			var quest := Cartography.get_quest_poi()
			var qpos: Vector3 = quest.get("pos", Vector3.ZERO)
			if Vector2(qpos.x - world.x, qpos.z - world.z).length() < 35.0:
				GameManager.set_waypoint(qpos, quest["title"])
			else:
				GameManager.set_waypoint(world, "Map Marker")
		AudioManager.play_ui("ui_click", -8.0)
		queue_redraw()
