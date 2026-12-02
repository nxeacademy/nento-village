extends RefCounted
## Unified 1.6km x 1.6km heightmap, road/river carving, and biome splat data combining Our Village + Valley Town.

const HALF_SIZE := 800.0
const WATER_LEVEL := 1.6

var _noise: FastNoiseLite
var _detail_noise: FastNoiseLite

# Continuous polyline curves connecting Map 1 (South) and Map 2 (Center/North/West)
var river_curve: PackedVector2Array = PackedVector2Array([
	Vector2(-115.0, -780.0),
	Vector2(-150.0, -580.0),
	Vector2(-190.0, -390.0),
	Vector2(-225.0, -210.0),
	Vector2(-215.0, -75.0),
	Vector2(-205.0, 25.0),
	Vector2(-145.0, 25.0),
	Vector2(-165.0, 85.0),
	Vector2(-245.0, 145.0),
	Vector2(-420.0, 220.0),
	Vector2(-780.0, 320.0),
])

var creek_curve: PackedVector2Array = PackedVector2Array([
	Vector2(-145.0, 40.0),
	Vector2(-65.0, 95.0),
	Vector2(30.0, 165.0),
	Vector2(130.0, 215.0),
])

var dirt_road_ns: PackedVector2Array = PackedVector2Array([
	Vector2(0.0, 560.0),
	Vector2(0.0, 310.0),
	Vector2(0.0, 218.0),
])

var dirt_road_ew: PackedVector2Array = PackedVector2Array([
	Vector2(-160.0, 310.0),
	Vector2(0.0, 310.0),
	Vector2(170.0, 310.0),
])

var transition_highway: PackedVector2Array = PackedVector2Array([
	Vector2(0.0, 265.0),
	Vector2(-34.0, 220.0),
	Vector2(-52.0, 140.0),
	Vector2(-105.0, 55.0),
	Vector2(-142.0, 20.0), # Concrete Bridge crossing
	Vector2(-130.0, -45.0),
	Vector2(-65.0, -95.0),
	Vector2(0.0, -120.0), # Fountain Plaza
	Vector2(125.0, -120.0),
	Vector2(280.0, -195.0),
	Vector2(520.0, -310.0),
])

var town_avenue_se: PackedVector2Array = PackedVector2Array([
	Vector2(0.0, -120.0),
	Vector2(85.0, -45.0),
	Vector2(165.0, 35.0),
	Vector2(260.0, 130.0),
])

var depot_spur: PackedVector2Array = PackedVector2Array([
	Vector2(-65.0, -95.0),
	Vector2(-105.0, -145.0),
	Vector2(-105.0, -215.0),
])

const POND_CENTER := Vector2(155.0, 225.0)
const POND_RADIUS := 54.0
const LAKE_CENTER := Vector2(-215.0, 42.0)
const LAKE_RADIUS := 62.0


func _init() -> void:
	_noise = FastNoiseLite.new()
	_noise.seed = 202612
	_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_noise.frequency = 0.0042
	_noise.fractal_octaves = 4

	_detail_noise = FastNoiseLite.new()
	_detail_noise.seed = 88421
	_detail_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_detail_noise.frequency = 0.022
	_detail_noise.fractal_octaves = 2


func _dist_to_polyline(p: Vector2, line: PackedVector2Array) -> float:
	var best := 99999.0
	for i in range(line.size() - 1):
		var closest := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
		best = minf(best, p.distance_to(closest))
	return best


func get_height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var base_n := _noise.get_noise_2d(x, z)
	var det_n := _detail_noise.get_noise_2d(x, z)

	# Flat fertile valley baseline
	var h := 4.6 + base_n * 2.1 + det_n * 0.45

	# Flatten Our Village plateau (Z in +170..+500, X in -150..+160)
	var village_d := maxf(absf(x) / 160.0, absf(z - 335.0) / 170.0)
	var village_flat := 1.0 - smoothstep(0.62, 1.15, village_d)
	h = lerpf(h, 4.8 + det_n * 0.14, village_flat)

	# Flatten Valley Town & Market plateau (Z in -260..+20, X in -155..+195)
	var town_d := maxf(absf(x - 20.0) / 180.0, absf(z + 115.0) / 145.0)
	var town_flat := 1.0 - smoothstep(0.65, 1.15, town_d)
	h = lerpf(h, 5.1 + det_n * 0.10, town_flat)

	# Flatten Agricultural Fields (East belt)
	var farm_d := maxf(absf(x - 280.0) / 150.0, absf(z + 60.0) / 260.0)
	var farm_flat := 1.0 - smoothstep(0.6, 1.1, farm_d)
	h = lerpf(h, 4.2 + det_n * 0.18, farm_flat)

	# Rolling hills to the North (Z < -310) & Far West (X < -280)
	var north_hill := smoothstep(-280.0, -760.0, z)
	var west_hill := smoothstep(-260.0, -760.0, x)
	var rim_hill := smoothstep(460.0, 790.0, p.length() * 0.92)
	var hill_mask := clampf(north_hill * 0.95 + west_hill * 0.85 + rim_hill * 0.65, 0.0, 1.45)
	h += hill_mask * (16.0 + maxf(0.0, base_n) * 26.0 + det_n * 2.2)

	# Carve Winding River, Western Lake, Creek & Village Pond
	var d_river := _dist_to_polyline(p, river_curve)
	var river_carve := 1.0 - smoothstep(10.0, 28.0, d_river)
	h = lerpf(h, -2.4, river_carve)

	var d_lake := p.distance_to(LAKE_CENTER)
	var lake_carve := 1.0 - smoothstep(LAKE_RADIUS * 0.55, LAKE_RADIUS * 1.15, d_lake)
	h = lerpf(h, -2.5, lake_carve)

	var d_creek := _dist_to_polyline(p, creek_curve)
	var creek_carve := 1.0 - smoothstep(4.5, 13.5, d_creek)
	h = lerpf(h, 0.25, creek_carve)

	var d_pond := p.distance_to(POND_CENTER)
	var pond_carve := 1.0 - smoothstep(POND_RADIUS * 0.55, POND_RADIUS * 1.12, d_pond)
	h = lerpf(h, -1.9, pond_carve)

	# Keep road corridors smoothly graded above water except right under bridges
	var d_hw := _dist_to_polyline(p, transition_highway)
	if d_hw < 9.0 and p.distance_to(Vector2(-142.0, 20.0)) > 26.0:
		var road_blend := 1.0 - smoothstep(4.5, 9.0, d_hw)
		h = lerpf(h, maxf(h, 4.95), road_blend * 0.85)

	return h


func get_splat(x: float, z: float) -> Color:
	var p := Vector2(x, z)
	var road_val := 0.0

	var d_dirt := minf(_dist_to_polyline(p, dirt_road_ns), _dist_to_polyline(p, dirt_road_ew))
	if d_dirt < 6.5:
		road_val = maxf(road_val, (1.0 - smoothstep(3.2, 6.5, d_dirt)) * 0.48)

	var d_hw := _dist_to_polyline(p, transition_highway)
	if d_hw < 7.0:
		# Transitions smoothly from dirt (z > 150) to asphalt (z < 120)
		var asp_ratio := smoothstep(175.0, 75.0, z)
		var target_r := lerpf(0.48, 1.0, asp_ratio)
		road_val = maxf(road_val, (1.0 - smoothstep(3.8, 7.0, d_hw)) * target_r)

	var d_town_rd := minf(_dist_to_polyline(p, town_avenue_se), _dist_to_polyline(p, depot_spur))
	if d_town_rd < 6.5:
		road_val = maxf(road_val, 1.0 - smoothstep(3.5, 6.5, d_town_rd))

	# Fountain plaza cobblestone circle
	if p.distance_to(Vector2(0.0, -120.0)) < 34.0:
		road_val = maxf(road_val, 0.72)

	# Paddy & Crop fields (green channel)
	var farm_val := 0.0
	if (x > -215.0 and x < -95.0 and z > 335.0 and z < 475.0) or (x > 110.0 and x < 260.0 and z > 275.0 and z < 425.0):
		farm_val = 0.85
	elif x > 180.0 and x < 430.0 and z > -320.0 and z < 160.0:
		farm_val = 0.78

	# Riverbank / Pond mud & sand (blue channel)
	var sand_val := 0.0
	var d_water := minf(
		minf(_dist_to_polyline(p, river_curve) - 12.0, _dist_to_polyline(p, creek_curve) - 5.0),
		minf(p.distance_to(POND_CENTER) - POND_RADIUS * 0.85, p.distance_to(LAKE_CENTER) - LAKE_RADIUS * 0.85)
	)
	if d_water < 11.0:
		sand_val = 1.0 - smoothstep(1.0, 11.0, d_water)

	return Color(road_val, farm_val, sand_val, 1.0)


func get_surface_type_at(x: float, z: float) -> String:
	var h := get_height(x, z)
	if h < WATER_LEVEL + 0.15:
		return "water"
	var s := get_splat(x, z)
	if s.r > 0.62:
		return "stone"
	if s.r > 0.22:
		return "dirt"
	return "grass"


func is_water_at(x: float, z: float) -> bool:
	var h := get_height(x, z)
	return h < WATER_LEVEL - 0.15


func get_river_audio_samples() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(river_curve.size() - 1):
		pts.append(river_curve[i])
		pts.append(river_curve[i].lerp(river_curve[i + 1], 0.5))
	pts.append(POND_CENTER)
	pts.append(LAKE_CENTER)
	return pts


func get_region_at(x: float, z: float) -> Dictionary:
	var p := Vector2(x, z)
	if p.distance_to(Vector2(-100.0, -198.0)) < 75.0:
		return {"name": "Warehouse & Container Depot", "subtitle": "Industrial Salvage Yard"}
	# Market pad rect (stall grid centroid is (96, -34), stalls span x 68..124,
	# z -52..-16): use the pad inflated ~8m instead of the old (125, -25) r=78
	# circle, which named empty fields east/south of the stalls "Market Square".
	if Rect2(42.0, -74.0, 103.0, 83.0).has_point(p):
		return {"name": "Open-Air Market Square", "subtitle": "Abandoned Bazaar & Stalls"}
	if p.distance_to(Vector2(0.0, -120.0)) < 110.0:
		return {"name": "Valley Town", "subtitle": "Fountain Plaza & Township"}
	if p.distance_to(Vector2(-142.0, 20.0)) < 55.0 or p.distance_to(Vector2(-215.0, -75.0)) < 50.0:
		return {"name": "River Crossings", "subtitle": "Connecting Valley & Village"}
	if x > 175.0 and z < 170.0 and z > -340.0:
		return {"name": "Eastern Terraced Farms", "subtitle": "Agricultural Belt"}
	if z > 165.0 and absf(x) < 280.0:
		if p.distance_to(POND_CENTER) < 75.0:
			return {"name": "Our Village Pond", "subtitle": "Fishing Pier & Gazebo"}
		if x < -70.0 and z < 320.0:
			return {"name": "Bamboo Grove", "subtitle": "Our Village Timber"}
		return {"name": "Our Village", "subtitle": "A Peaceful Village"}
	return {"name": "Northern & Western Wilds", "subtitle": "Dense Forest & Rolling Hills"}


func smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t := clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
