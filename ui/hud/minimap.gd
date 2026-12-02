extends Control
## North-up local minimap with POIs, quest marker, waypoint edge pointer and player heading.

const UiKit := preload("res://ui/common/ui_kit.gd")

const VIEW_RADIUS := 145.0
const TEX_SIZE := 512.0
const WORLD_SPAN := 1600.0

var _pulse: float = 0.0
var _map_rect: Rect2 = Rect2()


func _ready() -> void:
	custom_minimum_size = Vector2(200, 200)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	tooltip_text = "Click to open the full Nento Valley map"
	set_process(true)


func _process(delta: float) -> void:
	_pulse += delta
	queue_redraw()


func _draw() -> void:
	var outer := Rect2(Vector2.ZERO, size)
	draw_rect(outer, Color(0.04, 0.06, 0.07, 0.92))
	_map_rect = Rect2(Vector2(9, 9), size - Vector2(18, 18))
	var player_pos := Vector3.ZERO
	var yaw := 0.0
	if GameManager.player:
		player_pos = GameManager.player.global_position
		yaw = GameManager.player.yaw
	var scale := _map_rect.size.x / (VIEW_RADIUS * 2.0)

	var tex := Cartography.get_texture()
	if tex:
		var center_px := Cartography.world_to_pixel(player_pos)
		var half_px := VIEW_RADIUS / WORLD_SPAN * TEX_SIZE
		var src := Rect2(center_px - Vector2(half_px, half_px), Vector2(half_px, half_px) * 2.0)
		var tex_size := float(tex.get_width())
		src = src.intersection(Rect2(Vector2.ZERO, Vector2(tex_size, tex_size)))
		if src.size.x > 1.0 and src.size.y > 1.0:
			var dest := Rect2(
				_map_rect.position + (src.position - (center_px - Vector2(half_px, half_px))) * (scale * WORLD_SPAN / TEX_SIZE),
				src.size * (scale * WORLD_SPAN / TEX_SIZE)
			)
			draw_texture_rect_region(tex, dest, src)
	else:
		draw_rect(_map_rect, Color(0.20, 0.30, 0.18))

	# Building blocks
	for b in Cartography.get_buildings():
		var wp := Vector3(float(b["x"]), 0.0, float(b["z"]))
		var p := _map_rect.get_center() + Vector2(wp.x - player_pos.x, wp.z - player_pos.z) * scale
		if not _map_rect.grow(2.0).has_point(p):
			continue
		var col := Color(0.78, 0.63, 0.42, 0.85) if b.get("stall", false) else Color(0.62, 0.53, 0.38, 0.9)
		if b.get("landmark", false):
			col = Color(0.82, 0.68, 0.45, 0.95)
		draw_rect(Rect2(p - Vector2(2.4, 1.6), Vector2(4.8, 3.2)), col)

	# POI blips (major only to keep the local map readable)
	for poi in Cartography.get_pois():
		if not bool(poi.get("major", false)):
			continue
		var wp: Vector3 = poi["pos"]
		var p := _map_rect.get_center() + Vector2(wp.x - player_pos.x, wp.z - player_pos.z) * scale
		if not _map_rect.grow(6.0).has_point(p):
			continue
		draw_circle(p, 5.0, Color(0.04, 0.06, 0.07, 0.85))
		draw_circle(p, 3.2, _poi_color(str(poi.get("kind", "home"))))
		draw_circle(p, 1.2, Color(1, 0.97, 0.85, 0.95))

	# Quest marker
	var quest := Cartography.get_quest_poi()
	if not quest.is_empty():
		var qp: Vector3 = quest["pos"]
		var p := _map_rect.get_center() + Vector2(qp.x - player_pos.x, qp.z - player_pos.z) * scale
		if _map_rect.grow(4.0).has_point(p):
			_draw_diamond(p, 6.0 + sin(_pulse * 3.0) * 1.0, Color(1.0, 0.82, 0.30))
		else:
			_draw_edge_pointer(p, Color(1.0, 0.82, 0.30), _map_rect, true)

	# Waypoint
	if GameManager.waypoint != Vector3.INF:
		var wp := GameManager.waypoint
		var p := _map_rect.get_center() + Vector2(wp.x - player_pos.x, wp.z - player_pos.z) * scale
		if _map_rect.grow(6.0).has_point(p):
			draw_line(p + Vector2(0, -2), p + Vector2(0, -12), Color(1, 0.86, 0.46), 1.5)
			draw_colored_polygon(PackedVector2Array([p + Vector2(0, -12), p + Vector2(8, -9), p + Vector2(0, -6)]), Color(0.96, 0.56, 0.24))
		else:
			_draw_edge_pointer(p, Color(0.96, 0.66, 0.30), _map_rect, false)

	# Player arrow
	var center := _map_rect.get_center()
	var dir := Vector2(-sin(yaw), -cos(yaw))
	var side := Vector2(-dir.y, dir.x)
	var tip := center + dir * 9.0
	var left := center - dir * 5.0 + side * 5.0
	var right := center - dir * 5.0 - side * 5.0
	draw_colored_polygon(PackedVector2Array([tip, left, right]), Color(0.20, 0.86, 1.0))
	draw_polyline(PackedVector2Array([tip, left, right, tip]), Color(0.04, 0.10, 0.14), 1.4)
	draw_circle(center, 2.6, Color(1, 1, 1, 0.9))

	# Vignette border and compass
	draw_rect(_map_rect, Color(0.86, 0.74, 0.46, 0.6), false, 1.5)
	draw_rect(outer, Color(0.74, 0.60, 0.34, 0.55), false, 1.0)
	var n_pos := _map_rect.position + Vector2(_map_rect.size.x - 17, 16)
	draw_circle(n_pos, 10.0, Color(0.04, 0.06, 0.07, 0.75))
	var f := UiKit.font(true)
	draw_string(f, n_pos + Vector2(-4, 4), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.98, 0.90, 0.72))

	var dist_text := ""
	if GameManager.waypoint != Vector3.INF and GameManager.player:
		var d := Vector2(GameManager.waypoint.x - player_pos.x, GameManager.waypoint.z - player_pos.z).length()
		dist_text = "%s  %dm" % [GameManager.waypoint_label, int(d)]
	elif GameManager.waypoint != Vector3.INF:
		dist_text = GameManager.waypoint_label
	if dist_text != "":
		var box := Rect2(Vector2(0, size.y - 25), Vector2(size.x, 20))
		draw_rect(box, Color(0.04, 0.06, 0.07, 0.82))
		draw_string(f, box.position + Vector2(9, 14), dist_text, HORIZONTAL_ALIGNMENT_LEFT, size.x - 18, 10, Color(0.96, 0.86, 0.62))


func _poi_color(kind: String) -> Color:
	match kind:
		"mosque": return Color(0.96, 0.92, 0.82)
		"tea": return Color(0.94, 0.58, 0.30)
		"water": return Color(0.32, 0.72, 0.88)
		"tree": return Color(0.44, 0.78, 0.36)
		"field": return Color(0.78, 0.74, 0.32)
		"bridge": return Color(0.82, 0.82, 0.78)
		"market": return Color(0.94, 0.72, 0.30)
		"warehouse": return Color(0.65, 0.68, 0.70)
		"plaza": return Color(0.86, 0.82, 0.64)
		"wilds": return Color(0.40, 0.60, 0.40)
		"well": return Color(0.70, 0.70, 0.62)
		_: return Color(0.86, 0.68, 0.42)


func _draw_diamond(p: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)]), col)
	draw_polyline(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0), p + Vector2(0, -r)]), Color(0.15, 0.10, 0.04), 1.0)


func _draw_edge_pointer(target: Vector2, col: Color, rect: Rect2, diamond: bool) -> void:
	var center := rect.get_center()
	var dir := (target - center).normalized()
	var edge := center + dir * (rect.size.x * 0.42)
	edge.x = clampf(edge.x, rect.position.x + 8, rect.end.x - 8)
	edge.y = clampf(edge.y, rect.position.y + 8, rect.end.y - 8)
	if diamond:
		_draw_diamond(edge, 5.0, col)
	else:
		var side := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([edge + dir * 7.0, edge - dir * 3.0 + side * 4.0, edge - dir * 3.0 - side * 4.0]), col)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		EventBus.map_open_requested.emit()
		AudioManager.play_ui("ui_click", -10.0)
