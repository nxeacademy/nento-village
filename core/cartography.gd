extends Node
## Builds a cached aerial cartographic texture of Nento Valley and supplies POI/marker data.

const WorldTerrainData := preload("res://world/terrain/world_terrain_data.gd")

const MAP_SIZE := 512
const WORLD_MIN := -800.0
const WORLD_SPAN := 1600.0

var texture: ImageTexture
var _built: bool = false
var _noise := FastNoiseLite.new()

var pois: Array[Dictionary] = []
var buildings: Array[Dictionary] = []


func _ready() -> void:
	_noise.seed = 7124
	_noise.frequency = 0.03
	_register_pois()


func ensure_built() -> bool:
	if _built and texture != null:
		return true
	if not GameManager.world_root:
		return false
	var data = GameManager.world_root.get("terrain_data")
	if data == null:
		return false
	_build_texture(data as WorldTerrainData)
	_built = true
	return true


func get_texture() -> ImageTexture:
	ensure_built()
	return texture


func world_to_pixel(world_pos: Vector3) -> Vector2:
	return Vector2(
		(world_pos.x - WORLD_MIN) / WORLD_SPAN * float(MAP_SIZE),
		(world_pos.z - WORLD_MIN) / WORLD_SPAN * float(MAP_SIZE)
	)


func world_to_uv(world_pos: Vector3) -> Vector2:
	return Vector2(
		(world_pos.x - WORLD_MIN) / WORLD_SPAN,
		(world_pos.z - WORLD_MIN) / WORLD_SPAN
	)


func pixel_to_world(pixel: Vector2) -> Vector3:
	var x := WORLD_MIN + (pixel.x / float(MAP_SIZE)) * WORLD_SPAN
	var z := WORLD_MIN + (pixel.y / float(MAP_SIZE)) * WORLD_SPAN
	var y := 4.8
	if GameManager.world_root and GameManager.world_root.has_method("get_terrain_height"):
		y = GameManager.world_root.get_terrain_height(x, z)
	return Vector3(x, y, z)


func get_pois() -> Array[Dictionary]:
	return pois


func get_buildings() -> Array[Dictionary]:
	return buildings


func get_nearest_poi(world_pos: Vector3, max_dist: float = 24.0) -> Dictionary:
	var best: Dictionary = {}
	var best_d := max_dist
	for p in pois:
		var wp: Vector3 = p["pos"]
		var d := Vector2(wp.x - world_pos.x, wp.z - world_pos.z).length()
		if d < best_d:
			best_d = d
			best = p
	return best


func get_quest_poi() -> Dictionary:
	var stage := GameManager.quest_stage
	match stage:
		0:
			return {"title": "Morol Karim — Village Head", "pos": Vector3(4.5, 4.9, 211.0), "kind": "quest"}
		1:
			return {"title": "Rahim Uncle — Tea Stall", "pos": Vector3(-24.0, 4.9, 382.0), "kind": "quest"}
		2:
			return {"title": "House 5 Campfire", "pos": Vector3(18.0, 4.9, 396.0), "kind": "quest"}
		3:
			return {"title": "Concrete Bridge Crossing", "pos": Vector3(-142.0, 4.9, 20.0), "kind": "quest"}
		4:
			return {"title": "Warehouse Communications Locker", "pos": Vector3(-118.0, 4.9, -225.0), "kind": "quest"}
		_:
			return {"title": "Morol Karim — Village Head", "pos": Vector3(4.5, 4.9, 211.0), "kind": "quest"}


func _register_pois() -> void:
	pois = [
		{"id": "mosque", "label": "Grand Mosque", "sub": "Village Head Morol Karim", "pos": Vector3(0, 4.9, 195), "kind": "mosque", "major": true},
		{"id": "well", "label": "Covered Well", "sub": "Village crossroads", "pos": Vector3(0, 4.9, 310), "kind": "well", "major": false},
		{"id": "tea", "label": "Rahim's Tea Stall", "sub": "Ginger tea & trades", "pos": Vector3(-24, 4.9, 382), "kind": "tea", "major": true},
		{"id": "house5", "label": "Imon's House", "sub": "Open shelter & bedroll", "pos": Vector3(28, 4.9, 404), "kind": "home", "major": true},
		{"id": "house1", "label": "House 1", "sub": "Two-storey farmhouse", "pos": Vector3(-56, 4.9, 326), "kind": "home", "major": false},
		{"id": "house2", "label": "House 2", "sub": "Tin-roof homestead", "pos": Vector3(64, 4.9, 294), "kind": "home", "major": false},
		{"id": "house3", "label": "House 3", "sub": "Bamboo cutters' home", "pos": Vector3(-68, 4.9, 236), "kind": "home", "major": false},
		{"id": "house4", "label": "House 4", "sub": "Eastern homestead", "pos": Vector3(82, 4.9, 418), "kind": "home", "major": false},
		{"id": "house6", "label": "House 6", "sub": "Western homestead", "pos": Vector3(-82, 4.9, 408), "kind": "home", "major": false},
		{"id": "bamboo", "label": "Bamboo Grove", "sub": "Harvest bamboo stalks", "pos": Vector3(-120, 6.0, 255), "kind": "tree", "major": true},
		{"id": "paddy_w", "label": "Western Paddy Fields", "sub": "Rice & medicinal herbs", "pos": Vector3(-155, 4.9, 400), "kind": "field", "major": false},
		{"id": "paddy_e", "label": "Eastern Paddy Fields", "sub": "Rice terraces", "pos": Vector3(190, 4.9, 350), "kind": "field", "major": false},
		{"id": "pond", "label": "Village Pond", "sub": "Pier, gazebo & fishing", "pos": Vector3(155, 4.9, 225), "kind": "water", "major": true},
		{"id": "bridge", "label": "Concrete Bridge", "sub": "Road to Valley Town", "pos": Vector3(-142, 4.9, 20), "kind": "bridge", "major": true},
		{"id": "plaza", "label": "Valley Town Plaza", "sub": "Fountain & township", "pos": Vector3(0, 4.9, -120), "kind": "plaza", "major": true},
		{"id": "market", "label": "Open-Air Bazaar", "sub": "Tariq's market stall", "pos": Vector3(98, 4.9, -34), "kind": "market", "major": true},
		{"id": "depot", "label": "Warehouse Depot", "sub": "Salvage & raider risk", "pos": Vector3(-108, 4.9, -200), "kind": "warehouse", "major": true},
		{"id": "farms", "label": "Eastern Terraces", "sub": "Grain & vegetable belt", "pos": Vector3(300, 4.9, -80), "kind": "field", "major": false},
		{"id": "woodbridge", "label": "Wooden Footbridge", "sub": "Old river crossing", "pos": Vector3(-215, 4.9, -75), "kind": "bridge", "major": false},
		{"id": "wilds", "label": "Northern Wilds", "sub": "Forest, boars & ruins", "pos": Vector3(0, 8.0, -520), "kind": "wilds", "major": true},
	]

	buildings = [
		# Our Village rural homes (approx. footprint centers + yaw in degrees)
		{"x": -56, "z": 326, "w": 11.5, "d": 9.0, "rot": 85},
		{"x": 64, "z": 294, "w": 9.5, "d": 7.8, "rot": -95},
		{"x": -68, "z": 236, "w": 8.6, "d": 7.2, "rot": 55},
		{"x": 82, "z": 418, "w": 9.8, "d": 8.0, "rot": -75},
		{"x": 28, "z": 404, "w": 9.0, "d": 7.4, "rot": -90},
		{"x": -82, "z": 408, "w": 8.8, "d": 7.2, "rot": 30},
		{"x": -44, "z": 356, "w": 7.2, "d": 5.8, "rot": 90},
		{"x": 46, "z": 352, "w": 7.6, "d": 6.0, "rot": -90},
		# Houses 7-16 (positions/sizes/yaw from world_builder.gd build_all_landmarks)
		{"x": 108, "z": 458, "w": 8.8, "d": 7.0, "rot": -110},
		{"x": -122, "z": 455, "w": 10.4, "d": 8.2, "rot": 130},
		{"x": -148, "z": 238, "w": 8.4, "d": 6.6, "rot": 95},
		{"x": 96, "z": 192, "w": 8.6, "d": 6.8, "rot": -35},
		{"x": -38, "z": 452, "w": 7.6, "d": 6.2, "rot": 80},
		{"x": 46, "z": 428, "w": 6.8, "d": 5.8, "rot": -100},
		{"x": -52, "z": 300, "w": 8.4, "d": 6.6, "rot": 70},
		{"x": 58, "z": 268, "w": 7.2, "d": 6.0, "rot": -80},
		{"x": 30, "z": 505, "w": 7.8, "d": 6.4, "rot": 180},
		{"x": -24, "z": 520, "w": 6.6, "d": 5.6, "rot": 175},
		# Village landmarks
		{"x": 0, "z": 195, "w": 17, "d": 14, "rot": 0, "landmark": true},
		{"x": -24, "z": 382, "w": 6.4, "d": 5.4, "rot": 0},
		{"x": 118, "z": 225, "w": 4.0, "d": 30.0, "rot": 0, "water": true},
		# Valley Town blocks around the plaza
		{"x": -38, "z": -158, "w": 11.5, "d": 9.2, "rot": 0},
		{"x": -14, "z": -160, "w": 11.5, "d": 9.2, "rot": 0},
		{"x": 14, "z": -160, "w": 11.5, "d": 9.2, "rot": 0},
		{"x": 38, "z": -158, "w": 11.5, "d": 9.2, "rot": 0},
		{"x": -44, "z": -120, "w": 11.5, "d": 9.2, "rot": 90},
		{"x": -44, "z": -88, "w": 11.5, "d": 9.2, "rot": 90},
		{"x": 44, "z": -142, "w": 11.5, "d": 9.2, "rot": -90},
		{"x": 72, "z": -142, "w": 11.5, "d": 9.2, "rot": 0},
		{"x": 98, "z": -142, "w": 11.5, "d": 9.2, "rot": 0},
		{"x": -22, "z": -76, "w": 11.5, "d": 9.2, "rot": 180},
		{"x": 18, "z": -74, "w": 11.5, "d": 9.2, "rot": 180},
		{"x": 122, "z": -95, "w": 11.5, "d": 9.2, "rot": -90},
		{"x": 145, "z": -140, "w": 11.5, "d": 9.2, "rot": 0},
		{"x": -72, "z": -122, "w": 11.5, "d": 9.2, "rot": 45},
		# Market stalls (5 x 3 grid)
		{"x": 68, "z": -52, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		{"x": 82, "z": -52, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		{"x": 96, "z": -52, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		{"x": 110, "z": -52, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		{"x": 124, "z": -52, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		{"x": 68, "z": -34, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		{"x": 82, "z": -34, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		{"x": 96, "z": -34, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		{"x": 110, "z": -34, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		{"x": 124, "z": -34, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		{"x": 68, "z": -16, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		{"x": 82, "z": -16, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		{"x": 96, "z": -16, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		{"x": 110, "z": -16, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		{"x": 124, "z": -16, "w": 4.2, "d": 2.2, "rot": 0, "stall": true},
		# Depot halls
		{"x": -122, "z": -182, "w": 24, "d": 14, "rot": 0, "landmark": true},
		{"x": -118, "z": -225, "w": 24, "d": 14, "rot": 0, "landmark": true},
		{"x": 265, "z": -110, "w": 13, "d": 10, "rot": -110},
	]


func _build_texture(data: WorldTerrainData) -> void:
	var n := MAP_SIZE
	var step := WORLD_SPAN / float(n)
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	for iz in range(n):
		var wz := WORLD_MIN + (float(iz) + 0.5) * step
		for ix in range(n):
			var wx := WORLD_MIN + (float(ix) + 0.5) * step
			heights[iz * n + ix] = data.get_height(wx, wz)

	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for iz in range(n):
		var wz := WORLD_MIN + (float(iz) + 0.5) * step
		for ix in range(n):
			var wx := WORLD_MIN + (float(ix) + 0.5) * step
			var idx := iz * n + ix
			var h := heights[idx]
			var c := _sample_biome(data, wx, wz, h, ix, iz)
			# Hillshade from cached heights (NW light)
			var hl := heights[idx - 1] if ix > 0 else h
			var hr := heights[idx + 1] if ix < n - 1 else h
			var hu := heights[idx - n] if iz > 0 else h
			var hd := heights[idx + n] if iz < n - 1 else h
			var nx := (hl - hr) / (2.0 * step)
			var nz := (hu - hd) / (2.0 * step)
			var nxz := Vector3(nx, 1.0, nz).normalized()
			var light := Vector3(-0.5, 0.8, -0.35).normalized()
			var shade := 0.72 + maxf(0.0, nxz.dot(light)) * 0.52
			shade = clampf(shade, 0.60, 1.26)
			if h < WorldTerrainData.WATER_LEVEL + 0.05:
				# Keep water flat and cool, add a subtle depth gradient.
				var depth := clampf((WorldTerrainData.WATER_LEVEL - h) / 4.2, 0.0, 1.0)
				c = Color(0.22, 0.42, 0.44).lerp(Color(0.10, 0.26, 0.32), depth)
				shade = 1.0
			img.set_pixel(ix, iz, Color(c.r * shade, c.g * shade, c.b * shade, 1.0))

	texture = ImageTexture.create_from_image(img)


func _sample_biome(data: WorldTerrainData, x: float, z: float, h: float, ix: int, iz: int) -> Color:
	var splat := data.get_splat(x, z)
	var micro := _noise.get_noise_2d(x * 2.4, z * 2.4) * 0.5 + 0.5

	# Forest/grass base
	var grass := Color(0.34, 0.43, 0.21).lerp(Color(0.42, 0.49, 0.24), micro)
	if z < -330.0 or x < -360.0 or x > 420.0:
		grass = grass.lerp(Color(0.20, 0.31, 0.17), 0.72)
	if z > 170.0 and absf(x) < 300.0:
		grass = grass.lerp(Color(0.38, 0.46, 0.23), 0.35)

	var c := grass

	# Urban ground tone around Valley Town and the village crossroads
	var town_ground := 1.0 - clampf(Vector2(x, z + 118.0).length() / 180.0, 0.0, 1.0)
	town_ground = smooth(town_ground, 0.25, 0.95)
	c = c.lerp(Color(0.52, 0.48, 0.38), town_ground * 0.55)

	# Farmland patchwork with visible crop rows for the aerial read
	if splat.g > 0.38 and h > WorldTerrainData.WATER_LEVEL + 0.1:
		var cell_x := int(floor((x + 800.0) / 34.0))
		var cell_z := int(floor((z + 800.0) / 23.0))
		var hv := absi((cell_x * 928371 + cell_z * 1299721) % 7)
		var field_cols := [
			Color(0.43, 0.53, 0.22), Color(0.55, 0.56, 0.25),
			Color(0.63, 0.57, 0.27), Color(0.38, 0.48, 0.23),
			Color(0.52, 0.48, 0.26), Color(0.34, 0.47, 0.25),
			Color(0.60, 0.54, 0.30),
		]
		var fcol: Color = field_cols[hv]
		var row := sin((x * 0.85 + z * 0.32) * 1.35) * 0.5 + 0.5
		fcol = fcol.lerp(Color(0.29, 0.35, 0.17), row * 0.18)
		c = c.lerp(fcol, clampf(splat.g, 0.0, 1.0) * 0.96)

	# Sandy banks
	if splat.b > 0.04:
		c = c.lerp(Color(0.55, 0.49, 0.35), clampf(splat.b, 0.0, 1.0) * 0.9)

	# Roads: packed village dirt vs town asphalt
	if splat.r > 0.08:
		var is_asphalt := smooth(splat.r, 0.58, 0.9)
		var road := Color(0.55, 0.45, 0.31).lerp(Color(0.70, 0.62, 0.46), micro * 0.4)
		var asphalt := Color(0.30, 0.32, 0.33).lerp(Color(0.37, 0.38, 0.38), micro * 0.3)
		c = c.lerp(road, clampf(splat.r * 1.35, 0.0, 1.0))
		c = c.lerp(asphalt, is_asphalt * clampf(splat.r, 0.0, 1.0))

	# Stone plaza disc
	if Vector2(x, z + 120.0).length() < 34.0:
		var ring := 1.0 - smooth(Vector2(x, z + 120.0).length(), 28.0, 35.0)
		c = c.lerp(Color(0.62, 0.60, 0.54), 0.8)
		c = c.lerp(Color(0.74, 0.70, 0.60), ring * 0.25)

	return c


func smooth(v: float, a: float, b: float) -> float:
	var t := clampf((v - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)
