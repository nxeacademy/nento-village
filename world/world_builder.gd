extends RefCounted
## Constructs the unified 1.6km terrain, water, GPU foliage, and Our Village + Valley Town landmarks.

const MeshFactory := preload("res://core/mesh_factory.gd")
const WorldTerrainData := preload("res://world/terrain/world_terrain_data.gd")
const WorldInteractable := preload("res://world/interactables/interactable_props.gd")
const WorldNPC := preload("res://entities/npcs/npc_character.gd")
const SurvivalThreat := preload("res://entities/threats/wildlife_ai.gd")
const AmbientLife := preload("res://world/ambient_life.gd")
const VillageCycle := preload("res://entities/vehicles/village_cycle.gd")

static var _smoke_mesh: QuadMesh
static var _smoke_material: StandardMaterial3D
static var _grass_tuft_mesh: ArrayMesh

static func build_terrain_chunks(parent: Node3D, data: WorldTerrainData, terrain_mat: ShaderMaterial) -> void:
	if data == null or parent == null:
		return
	var terrain_root := Node3D.new()
	terrain_root.name = "TerrainChunks"
	parent.add_child(terrain_root)

	const GRID_N := 8
	const CHUNK_SIZE := 200.0
	const START_POS := -800.0

	for gz in range(GRID_N):
		for gx in range(GRID_N):
			var ox := START_POS + float(gx) * CHUNK_SIZE
			var oz := START_POS + float(gz) * CHUNK_SIZE
			# Higher density in central playable zone, lighter on far outer rim
			# Uniform density for ALL chunks: mixed 28/16-seg neighbours left
			# T-junction cracks along chunk borders (visible terrain seams).
			var segs := 24
			var chunk := _build_single_chunk(data, ox, oz, CHUNK_SIZE, segs, terrain_mat)
			terrain_root.add_child(chunk)


static func _build_single_chunk(data: WorldTerrainData, ox: float, oz: float, size: float, segs: int, mat: ShaderMaterial) -> MeshInstance3D:
	# Null-safety (probe hardening): an early caller with no terrain data yet
	# gets an empty chunk instead of 64x get_height-on-Nil error spam.
	if data == null:
		return MeshInstance3D.new()
	var cols := segs + 1
	var step := size / float(segs)
	var heights := PackedFloat32Array()
	var normals := PackedVector3Array()
	var splats := PackedColorArray()
	heights.resize(cols * cols)
	normals.resize(cols * cols)
	splats.resize(cols * cols)

	var eps := 1.6
	for iz in range(cols):
		var wz := oz + float(iz) * step
		for ix in range(cols):
			var wx := ox + float(ix) * step
			var idx := iz * cols + ix
			heights[idx] = data.get_height(wx, wz)
			splats[idx] = data.get_splat(wx, wz)
			var hx0 := data.get_height(wx - eps, wz)
			var hx1 := data.get_height(wx + eps, wz)
			var hz0 := data.get_height(wx, wz - eps)
			var hz1 := data.get_height(wx, wz + eps)
			normals[idx] = Vector3(hx0 - hx1, 2.0 * eps, hz0 - hz1).normalized()

	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	verts.resize(cols * cols)
	norms.resize(cols * cols)
	colors.resize(cols * cols)

	for i in range(cols * cols):
		var iz := i / cols
		var ix := i % cols
		verts[i] = Vector3(float(ix) * step, heights[i], float(iz) * step)
		norms[i] = normals[i]
		colors[i] = splats[i]

	indices.resize(segs * segs * 6)
	var ptr := 0
	for iz in range(segs):
		for ix in range(segs):
			var i0 := iz * cols + ix
			var i1 := i0 + 1
			var i2 := i0 + cols
			var i3 := i2 + 1
			indices[ptr] = i0
			indices[ptr + 1] = i1
			indices[ptr + 2] = i2
			indices[ptr + 3] = i1
			indices[ptr + 4] = i3
			indices[ptr + 5] = i2
			ptr += 6

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices

	var amesh := ArrayMesh.new()
	amesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mi := MeshInstance3D.new()
	mi.mesh = amesh
	mi.position = Vector3(ox, 0.0, oz)
	mi.material_override = mat

	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = amesh.create_trimesh_shape()
	sb.add_child(cs)
	mi.add_child(sb)
	return mi


static func build_terrain_chunks_async(parent: Node3D, data: WorldTerrainData, terrain_mat: ShaderMaterial, progress: Callable) -> void:
	## Chunked terrain build: yields to the main loop after every row so the
	## loading screen keeps animating and Android never ANRs on a blocked frame.
	## Signature unchanged: (parent, data, terrain_mat, progress) as called by combined_world.
	if data == null or parent == null:
		if progress.is_valid():
			progress.call(1.0)
		return
	var terrain_root := Node3D.new()
	terrain_root.name = "TerrainChunks"
	parent.add_child(terrain_root)
	const GRID_N := 8
	const CHUNK_SIZE := 200.0
	const START_POS := -800.0
	var done := 0
	for gz in range(GRID_N):
		for gx in range(GRID_N):
			var ox := START_POS + float(gx) * CHUNK_SIZE
			var oz := START_POS + float(gz) * CHUNK_SIZE
			# Uniform density for ALL chunks: mixed 28/16-seg neighbours left
			# T-junction cracks along chunk borders (visible terrain seams).
			var segs := 24
			var chunk := _build_single_chunk(data, ox, oz, CHUNK_SIZE, segs, terrain_mat)
			terrain_root.add_child(chunk)
			done += 1
			if progress.is_valid():
				progress.call(float(done) / float(GRID_N * GRID_N))
		await (Engine.get_main_loop() as SceneTree).process_frame


static func build_water_plane(parent: Node3D, water_shader: Shader) -> void:
	var mi := MeshInstance3D.new()
	mi.name = "ValleyWaterPlane"
	var plane := PlaneMesh.new()
	plane.size = Vector2(1600.0, 1600.0)
	plane.subdivide_width = 32
	plane.subdivide_depth = 32
	mi.mesh = plane
	mi.position = Vector3(0.0, WorldTerrainData.WATER_LEVEL, 0.0)
	var mat := ShaderMaterial.new()
	mat.shader = water_shader
	mi.material_override = mat
	parent.add_child(mi)


static func build_all_landmarks(parent: Node3D, data: WorldTerrainData, wind_shader: Shader, progress: Callable = Callable()) -> Array[Node3D]:
	var spawn_list: Array[Node3D] = []
	var _step := 0
	# Yield between landmark groups so no single frame blocks for seconds
	# (this was a root cause of the Android black-screen / ANR on phones).

	# === MAP 1: OUR VILLAGE (SOUTH) ===
	_build_mosque(parent, data, Vector3(0.0, 0.0, 195.0))
	_build_covered_well(parent, data, Vector3(0.0, 0.0, 310.0))
	_build_tea_stall(parent, data, Vector3(-24.0, 0.0, 382.0))
	_build_pond_pier_gazebo(parent, data)
	_step = 1
	if progress.is_valid():
		progress.call(float(_step) / float(6))
		await (Engine.get_main_loop() as SceneTree).process_frame

	# Houses 1 - 6 (all enterable; each has a furnished bed)
	_build_rural_house(parent, data, Vector3(-56.0, 0.0, 326.0), deg_to_rad(85.0), Vector3(11.0, 6.2, 8.5), Color(0.78, 0.68, 0.56), Color(0.68, 0.28, 0.18), true, true, true, "House 1") # House 1 (2-story)
	_build_rural_house(parent, data, Vector3(64.0, 0.0, 294.0), deg_to_rad(-95.0), Vector3(9.0, 3.6, 7.2), Color(0.86, 0.86, 0.84), Color(0.24, 0.42, 0.58), false, true, true, "House 2") # House 2
	_build_rural_house(parent, data, Vector3(-68.0, 0.0, 236.0), deg_to_rad(55.0), Vector3(8.2, 3.4, 6.6), Color(0.68, 0.58, 0.44), Color(0.58, 0.46, 0.24), false, true, true, "House 3") # House 3
	_build_rural_house(parent, data, Vector3(82.0, 0.0, 418.0), deg_to_rad(-75.0), Vector3(9.4, 3.7, 7.4), Color(0.82, 0.80, 0.76), Color(0.64, 0.25, 0.22), false, true, true, "House 4") # House 4
	_build_rural_house(parent, data, Vector3(28.0, 0.0, 404.0), deg_to_rad(-90.0), Vector3(8.5, 3.5, 6.8), Color(0.76, 0.68, 0.58), Color(0.45, 0.48, 0.52), false, true, true, "Imon's")  # House 5 (player home)
	_build_rural_house(parent, data, Vector3(-82.0, 0.0, 408.0), deg_to_rad(30.0), Vector3(8.4, 3.2, 6.6), Color(0.64, 0.52, 0.36), Color(0.54, 0.44, 0.24), false, true, true, "House 6") # House 6

	# Extra homes (v1.0.1 village beautification): varied sizes/colours/roofs.
	_build_rural_house(parent, data, Vector3(108.0, 0.0, 458.0), deg_to_rad(-110.0), Vector3(8.8, 3.5, 7.0), Color(0.88, 0.82, 0.70), Color(0.20, 0.48, 0.52), false, true, true, "House 7")
	_build_rural_house(parent, data, Vector3(-122.0, 0.0, 455.0), deg_to_rad(130.0), Vector3(10.4, 5.8, 8.2), Color(0.80, 0.74, 0.62), Color(0.30, 0.52, 0.30), true, true, true, "House 8")
	_build_rural_house(parent, data, Vector3(-148.0, 0.0, 238.0), deg_to_rad(95.0), Vector3(8.4, 3.3, 6.6), Color(0.86, 0.76, 0.55), Color(0.72, 0.55, 0.20), false, true, true, "House 9")
	_build_rural_house(parent, data, Vector3(96.0, 0.0, 192.0), deg_to_rad(-35.0), Vector3(8.6, 3.4, 6.8), Color(0.84, 0.70, 0.60), Color(0.62, 0.24, 0.20), false, true, true, "House 10")
	_build_rural_house(parent, data, Vector3(-38.0, 0.0, 452.0), deg_to_rad(80.0), Vector3(7.6, 3.1, 6.2), Color(0.88, 0.80, 0.66), Color(0.62, 0.24, 0.18), false, true, false, "House 11")
	_build_rural_house(parent, data, Vector3(46.0, 0.0, 428.0), deg_to_rad(-100.0), Vector3(6.8, 2.9, 5.8), Color(0.80, 0.86, 0.80), Color(0.30, 0.48, 0.42), false, true, false, "House 12")
	_build_rural_house(parent, data, Vector3(-52.0, 0.0, 300.0), deg_to_rad(70.0), Vector3(8.4, 3.3, 6.6), Color(0.86, 0.78, 0.60), Color(0.42, 0.30, 0.20), false, true, true, "House 13")
	_build_rural_house(parent, data, Vector3(58.0, 0.0, 268.0), deg_to_rad(-80.0), Vector3(7.2, 3.0, 6.0), Color(0.82, 0.74, 0.62), Color(0.55, 0.20, 0.16), false, true, false, "House 14")
	_build_rural_house(parent, data, Vector3(30.0, 0.0, 505.0), deg_to_rad(180.0), Vector3(7.8, 3.2, 6.4), Color(0.78, 0.84, 0.88), Color(0.25, 0.38, 0.55), false, true, false, "House 15")
	_build_rural_house(parent, data, Vector3(-24.0, 0.0, 520.0), deg_to_rad(175.0), Vector3(6.6, 2.8, 5.6), Color(0.90, 0.84, 0.70), Color(0.60, 0.42, 0.18), false, true, false, "House 16")

	# Starter Campfire & Crate right next to House 5
	var starter_fire := WorldInteractable.new()
	starter_fire.position = Vector3(17.5, data.get_height(17.5, 396.0), 396.0)
	starter_fire.setup_campfire(true)
	parent.add_child(starter_fire)

	_add_loot_crate(parent, data, Vector3(23.5, 0.0, 408.0), "House 5 Supply Crate", [
		{"id": "stone", "count": 3},
		{"id": "rope", "count": 2},
		{"id": "firewood", "count": 4},
		{"id": "cloth", "count": 2},
	])

	# Village Paddy Bunds
	_step = 2
	if progress.is_valid():
		progress.call(float(_step) / float(6))
		await (Engine.get_main_loop() as SceneTree).process_frame
	_build_paddy_bunds(parent, data)

	# === MAP 2: BRIDGES, VALLEY TOWN, MARKET, DEPOT ===
	_build_concrete_bridge(parent, Vector3(-142.0, 4.75, 20.0), deg_to_rad(-14.0))
	_build_wooden_bridge(parent, Vector3(-215.0, 4.55, -75.0), deg_to_rad(88.0))
	_build_fountain_plaza(parent, data, Vector3(0.0, 0.0, -120.0))
	_build_valley_town_buildings(parent, data)
	_build_market_square(parent, data)
	_build_warehouse_depot(parent, data)
	_build_farm_structures(parent, data)
	_build_village_dressing(parent, data)
	_step = 3
	if progress.is_valid():
		progress.call(float(_step) / float(6))
		await (Engine.get_main_loop() as SceneTree).process_frame

	# === FOLIAGE & INTERACTABLE RESOURCES ===
	_build_foliage_and_resources(parent, data, wind_shader)

	# === VILLAGE BICYCLES (Fast Rideable Travel) ===
	_step = 4
	if progress.is_valid():
		progress.call(float(_step) / float(6))
		await (Engine.get_main_loop() as SceneTree).process_frame
	var v_cycle_y := data.get_height(10.5, 405.0)
	parent.add_child(VillageCycle.create_cycle("village_cycle_1", "Our Village Cycle", Vector3(10.5, v_cycle_y + 0.05, 405.0), deg_to_rad(12.0), Color(0.12, 0.28, 0.18)))
	var t_cycle_y := data.get_height(-22.0, -108.0)
	parent.add_child(VillageCycle.create_cycle("town_cycle_1", "Valley Town Cycle", Vector3(-22.0, t_cycle_y + 0.05, -108.0), deg_to_rad(145.0), Color(0.44, 0.14, 0.14)))

	# === NPCs ===
	var morol := WorldNPC.create_npc("morol_karim", "Morol Karim", "Village Head", Vector3(4.5, data.get_height(4.5, 211.0), 211.0), Color(0.88, 0.87, 0.82), Color(0.82, 0.80, 0.74), 0.0, {
		"height": 0.99,
		"style": "kurta",
		"headwear": "turban",
		"facial_hair": "full_beard",
		"hair_style": "none",
		"accessory": "prayer_beads",
		"accent": Color(0.22, 0.34, 0.26),
		"skin": Color(0.66, 0.47, 0.35),
		"hair": Color(0.86, 0.84, 0.80),
	})
	parent.add_child(morol)

	var rahim := WorldNPC.create_npc("rahim_tea", "Rahim Uncle", "Tea Stall Keeper", Vector3(-24.0, data.get_height(-24.0, 382.0), 382.0), Color(0.55, 0.38, 0.24), Color(0.24, 0.28, 0.32), 0.0, {
		"height": 0.96,
		"style": "apron",
		"headwear": "topi",
		"facial_hair": "moustache",
		"hair_style": "short",
		"accent": Color(0.55, 0.20, 0.16),
		"skin": Color(0.70, 0.50, 0.37),
		"hair": Color(0.18, 0.13, 0.10),
	})
	parent.add_child(rahim)
	_step = 5
	if progress.is_valid():
		progress.call(float(_step) / float(6))
		await (Engine.get_main_loop() as SceneTree).process_frame

	var tariq := WorldNPC.create_npc("market_trader", "Tariq", "Market Scavenger", Vector3(95.0, data.get_height(95.0, -35.0), -35.0), Color(0.24, 0.36, 0.44), Color(0.22, 0.22, 0.24), 5.0, {
		"height": 1.04,
		"style": "vest",
		"headwear": "cap",
		"facial_hair": "",
		"hair_style": "short",
		"accent": Color(0.75, 0.58, 0.22),
		"skin": Color(0.60, 0.42, 0.30),
		"hair": Color(0.10, 0.08, 0.07),
	})
	parent.add_child(tariq)

	# Stall keepers (v1.0.1): stationary behind market counters, greet with
	# Bangla voice lines via the NPC proximity system.
	var keeper1 := WorldNPC.create_npc("keeper_salam", "Salam", "Food Stall Keeper", Vector3(82.0, data.get_height(82.0, -53.6), -53.6), Color(0.30, 0.52, 0.34), Color(0.26, 0.24, 0.22), 0.0, {
		"height": 1.0, "style": "vest", "headwear": "cap", "facial_hair": "beard",
		"hair_style": "short", "accent": Color(0.85, 0.60, 0.20),
		"skin": Color(0.58, 0.40, 0.28), "hair": Color(0.08, 0.07, 0.06),
	})
	parent.add_child(keeper1)
	var keeper2 := WorldNPC.create_npc("keeper_rina", "Rina", "Produce Stall Keeper", Vector3(110.0, data.get_height(110.0, -17.6), -17.6), Color(0.72, 0.38, 0.30), Color(0.30, 0.26, 0.30), 0.0, {
		"height": 0.95, "style": "sari", "headwear": "dupatta", "facial_hair": "",
		"hair_style": "bun", "accent": Color(0.30, 0.55, 0.60),
		"skin": Color(0.62, 0.44, 0.31), "hair": Color(0.10, 0.08, 0.07),
	})
	parent.add_child(keeper2)

	var villager_locs := [
		["villager_1", "Farida", "Paddy Farmer", Vector3(-42.0, 0.0, 352.0), Color(0.62, 0.26, 0.32), {
			"height": 0.94, "style": "sari", "headwear": "dupatta", "facial_hair": "",
			"hair_style": "bun", "accent": Color(0.68, 0.18, 0.30),
			"skin": Color(0.74, 0.53, 0.42), "hair": Color(0.12, 0.08, 0.07),
		}],
		["villager_2", "Nabil", "Bamboo Cutter", Vector3(-48.0, 0.0, 275.0), Color(0.32, 0.45, 0.34), {
			"height": 0.99, "style": "vest", "headwear": "straw_hat", "facial_hair": "moustache",
			"hair_style": "short", "accent": Color(0.42, 0.50, 0.28),
			"skin": Color(0.68, 0.49, 0.36), "hair": Color(0.12, 0.10, 0.08),
		}],
		["villager_3", "Salim", "Fisherman", Vector3(95.0, 0.0, 232.0), Color(0.45, 0.42, 0.35), {
			"height": 1.01, "style": "kurta", "headwear": "scarf", "facial_hair": "beard",
			"hair_style": "short", "accessory": "fish_basket",
			"accent": Color(0.20, 0.40, 0.48),
			"skin": Color(0.58, 0.40, 0.29), "hair": Color(0.14, 0.11, 0.09),
		}],
	]
	villager_locs.append(["villager_4", "Kamal", "Rickshaw Puller", Vector3(20.0, 0.0, 330.0), Color(0.30, 0.42, 0.55), {
			"height": 1.0, "style": "vest", "headwear": "cap", "facial_hair": "moustache",
			"hair_style": "short", "accent": Color(0.80, 0.62, 0.20),
			"skin": Color(0.62, 0.44, 0.31), "hair": Color(0.10, 0.08, 0.07),
		}])
	villager_locs.append(["villager_5", "Ayesha", "School Teacher", Vector3(-30.0, 0.0, 395.0), Color(0.36, 0.55, 0.48), {
			"height": 0.95, "style": "sari", "headwear": "dupatta", "facial_hair": "",
			"hair_style": "bun", "accent": Color(0.24, 0.44, 0.55),
			"skin": Color(0.72, 0.52, 0.40), "hair": Color(0.12, 0.09, 0.07),
		}])
	villager_locs.append(["villager_6", "Jamal", "Paddy Farmer", Vector3(60.0, 0.0, 255.0), Color(0.55, 0.48, 0.30), {
			"height": 1.02, "style": "kurta", "headwear": "straw_hat", "facial_hair": "beard",
			"hair_style": "short", "accent": Color(0.48, 0.55, 0.24),
			"skin": Color(0.58, 0.41, 0.29), "hair": Color(0.14, 0.11, 0.09),
		}])
	villager_locs.append(["villager_7", "Harun", "Fisherman", Vector3(120.0, 0.0, 285.0), Color(0.28, 0.44, 0.52), {
			"height": 1.0, "style": "kurta", "headwear": "straw_hat", "facial_hair": "",
			"hair_style": "short", "accent": Color(0.30, 0.50, 0.55),
			"skin": Color(0.55, 0.38, 0.27), "hair": Color(0.10, 0.08, 0.07),
		}])
	villager_locs.append(["villager_8", "Dadu Karim", "Village Elder", Vector3(8.0, 0.0, 235.0), Color(0.88, 0.86, 0.80), {
			"height": 0.96, "style": "kurta", "headwear": "cap", "facial_hair": "beard",
			"hair_style": "bald", "accent": Color(0.80, 0.78, 0.72),
			"skin": Color(0.66, 0.48, 0.34), "hair": Color(0.85, 0.84, 0.82),
		}])
	villager_locs.append(["villager_9", "Shila", "Weaver", Vector3(-58.0, 0.0, 420.0), Color(0.58, 0.30, 0.52), {
			"height": 0.93, "style": "sari", "headwear": "dupatta", "facial_hair": "",
			"hair_style": "bun", "accent": Color(0.72, 0.45, 0.20),
			"skin": Color(0.60, 0.43, 0.30), "hair": Color(0.09, 0.07, 0.06),
		}])
	villager_locs.append(["villager_10", "Rafiq", "Carpenter", Vector3(100.0, 0.0, 205.0), Color(0.48, 0.36, 0.24), {
			"height": 1.03, "style": "vest", "headwear": "", "facial_hair": "beard",
			"hair_style": "short", "accent": Color(0.55, 0.40, 0.22),
			"skin": Color(0.57, 0.40, 0.28), "hair": Color(0.12, 0.09, 0.07),
		}])
	for v in villager_locs:
		var vp: Vector3 = v[3]
		vp.y = data.get_height(vp.x, vp.z)
		parent.add_child(WorldNPC.create_npc(v[0], v[1], v[2], vp, v[4], Color(0.20, 0.22, 0.26), 14.0, v[5]))

	# === WILDLIFE & RAIDERS ===
	var boar_spots := [
		Vector2(-320.0, -240.0), Vector2(-180.0, -420.0), Vector2(45.0, -460.0),
		Vector2(240.0, -440.0), Vector2(-380.0, -50.0), Vector2(360.0, 40.0),
	]
	for i in range(boar_spots.size()):
		var bp: Vector2 = boar_spots[i]
		parent.add_child(SurvivalThreat.create_threat(SurvivalThreat.ThreatType.BOAR, Vector3(bp.x, data.get_height(bp.x, bp.y) + 0.2, bp.y), 100 + i))

	var raider_spots := [
		Vector2(-128.0, -225.0), Vector2(-78.0, -238.0), Vector2(-95.0, -340.0), Vector2(85.0, -360.0),
	]
	for i in range(raider_spots.size()):
		var rp: Vector2 = raider_spots[i]
		parent.add_child(SurvivalThreat.create_threat(SurvivalThreat.ThreatType.RAIDER, Vector3(rp.x, data.get_height(rp.x, rp.y) + 0.2, rp.y), 500 + i))

	# Zombies (v1.0.1): remote forest/hill spots, far from the village centre
	# so daytime village life stays safe; capped at 6 for phone performance.
	var zombie_spots := [
		Vector2(-350.0, -300.0), Vector2(280.0, -330.0), Vector2(-440.0, 160.0),
		Vector2(400.0, 260.0), Vector2(-240.0, -480.0), Vector2(120.0, -520.0),
	]
	for i in range(zombie_spots.size()):
		var zp: Vector2 = zombie_spots[i]
		parent.add_child(SurvivalThreat.create_threat(SurvivalThreat.ThreatType.ZOMBIE, Vector3(zp.x, data.get_height(zp.x, zp.y) + 0.2, zp.y), 900 + i))

	return spawn_list


static func _add_box_part(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, with_collision: bool = true, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	if with_collision:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		mi.add_child(sb)
	return mi


static func _build_mosque(parent: Node3D, data: WorldTerrainData, pos: Vector3) -> void:
	var y := data.get_height(pos.x, pos.z)
	var root := Node3D.new()
	root.position = Vector3(pos.x, y, pos.z)
	parent.add_child(root)

	var mat_white := MeshFactory.make_mat(Color(0.92, 0.90, 0.86), 0.72, 0.0, "plaster")
	var mat_terracotta := MeshFactory.make_mat(Color(0.68, 0.34, 0.24), 0.76, 0.0, "plaster")
	var mat_gold := MeshFactory.make_mat(Color(0.88, 0.70, 0.25), 0.28, 0.85)
	var mat_stone := MeshFactory.make_mat(Color(0.68, 0.65, 0.60), 0.82, 0.0, "stone")

	# Plinth & Steps
	_add_box_part(root, Vector3(0.0, 0.45, 0.0), Vector3(18.0, 0.9, 14.0), mat_stone)
	_add_box_part(root, Vector3(0.0, 0.22, 8.2), Vector3(7.0, 0.45, 2.4), mat_stone)

	# Main Prayer Hall
	_add_box_part(root, Vector3(0.0, 3.6, -1.0), Vector3(15.2, 5.4, 10.0), mat_white)
	_add_box_part(root, Vector3(0.0, 6.45, -1.0), Vector3(16.0, 0.5, 10.8), mat_terracotta)

	# Front Porch & Pillars
	_add_box_part(root, Vector3(0.0, 5.6, 5.4), Vector3(9.5, 0.45, 3.2), mat_terracotta)
	for px in [-4.0, -1.6, 1.6, 4.0]:
		var pil := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.26
		cm.bottom_radius = 0.30
		cm.height = 4.6
		pil.mesh = cm
		pil.position = Vector3(px, 3.1, 6.4)
		pil.material_override = mat_white
		root.add_child(pil)

	# Central Dome & Flanking Minarets
	var dome := MeshInstance3D.new()
	dome.mesh = MeshFactory.create_dome(3.2, 1.05, 20, 10)
	dome.position = Vector3(0.0, 6.7, -1.0)
	dome.material_override = mat_white
	root.add_child(dome)

	var finial := MeshInstance3D.new()
	var fc := CylinderMesh.new()
	fc.top_radius = 0.02
	fc.bottom_radius = 0.14
	fc.height = 1.4
	finial.mesh = fc
	finial.position = Vector3(0.0, 10.6, -1.0)
	finial.material_override = mat_gold
	root.add_child(finial)

	for mx in [-7.6, 7.6]:
		var tower := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.85
		tm.bottom_radius = 1.05
		tm.height = 9.5
		tower.mesh = tm
		tower.position = Vector3(mx, 5.4, 4.2)
		tower.material_override = mat_white
		root.add_child(tower)

		var mdome := MeshInstance3D.new()
		mdome.mesh = MeshFactory.create_dome(1.05, 1.25, 14, 7)
		mdome.position = Vector3(mx, 10.1, 4.2)
		mdome.material_override = mat_terracotta
		root.add_child(mdome)

	var porch_light := OmniLight3D.new()
	porch_light.position = Vector3(0.0, 4.6, 6.2)
	porch_light.light_color = Color(1.0, 0.82, 0.55)
	porch_light.light_energy = 2.4
	porch_light.omni_range = 16.0
	root.add_child(porch_light)


static func _build_covered_well(parent: Node3D, data: WorldTerrainData, pos: Vector3) -> void:
	var y := data.get_height(pos.x, pos.z)
	var root := Node3D.new()
	root.position = Vector3(pos.x, y, pos.z)
	parent.add_child(root)

	var mat_stone := MeshFactory.make_mat(Color(0.56, 0.53, 0.48), 0.85, 0.0, "stone")
	var mat_wood := MeshFactory.make_mat(Color(0.44, 0.30, 0.18), 0.82, 0.0, "wood")
	var mat_thatch := MeshFactory.make_mat(Color(0.60, 0.48, 0.25), 0.92, 0.0, "cloth", true)

	var rim := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 1.35
	tor.outer_radius = 2.1
	rim.mesh = tor
	rim.position = Vector3(0.0, 0.45, 0.0)
	rim.scale = Vector3(1.0, 1.8, 1.0)
	rim.material_override = mat_stone
	root.add_child(rim)

	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 2.1
	cyl.height = 1.1
	cs.shape = cyl
	cs.position = Vector3(0.0, 0.55, 0.0)
	sb.add_child(cs)
	root.add_child(sb)

	for a in range(4):
		var ang := (float(a) / 4.0) * TAU + PI * 0.25
		var post := MeshInstance3D.new()
		var pc := CylinderMesh.new()
		pc.top_radius = 0.09
		pc.bottom_radius = 0.11
		pc.height = 3.2
		post.mesh = pc
		post.position = Vector3(cos(ang) * 1.9, 1.6, sin(ang) * 1.9)
		post.material_override = mat_wood
		root.add_child(post)

	var roof := MeshInstance3D.new()
	roof.mesh = MeshFactory.create_cone_roof(3.1, 1.8, 16, 0.15)
	roof.position = Vector3(0.0, 3.1, 0.0)
	roof.material_override = mat_thatch
	root.add_child(roof)


static func _build_tea_stall(parent: Node3D, data: WorldTerrainData, pos: Vector3) -> void:
	var y := data.get_height(pos.x, pos.z)
	var root := Node3D.new()
	root.position = Vector3(pos.x, y, pos.z)
	parent.add_child(root)

	var mat_wood := MeshFactory.make_mat(Color(0.45, 0.30, 0.18), 0.82, 0.0, "wood")
	var mat_wall := MeshFactory.make_mat(Color(0.32, 0.48, 0.56), 0.78, 0.0, "wood")
	var mat_red := MeshFactory.make_mat(Color(0.76, 0.20, 0.18), 0.70, 0.0, "cloth", true)
	var mat_white := MeshFactory.make_mat(Color(0.92, 0.90, 0.86), 0.70, 0.0, "cloth", true)

	_add_box_part(root, Vector3(0.0, 0.1, 0.0), Vector3(6.2, 0.2, 5.2), mat_wood)
	_add_box_part(root, Vector3(-2.4, 1.5, 0.0), Vector3(0.25, 2.8, 4.6), mat_wall)
	_add_box_part(root, Vector3(0.0, 1.5, -2.2), Vector3(5.0, 2.8, 0.25), mat_wall)
	# Serving counter
	_add_box_part(root, Vector3(1.1, 0.58, 0.0), Vector3(0.75, 0.95, 3.8), mat_wood)
	# Striped Red & White Awning
	for s in range(6):
		var stripe_z := -2.25 + float(s) * 0.9
		_add_box_part(root, Vector3(0.4, 2.95, stripe_z), Vector3(6.8, 0.12, 0.92), mat_red if s % 2 == 0 else mat_white, true, Vector3(0.0, 0.0, -10.0))

	# Kettles & Benches
	var kettle := MeshInstance3D.new()
	var ks := SphereMesh.new()
	ks.radius = 0.22
	ks.height = 0.34
	kettle.mesh = ks
	kettle.position = Vector3(1.1, 1.22, -0.5)
	kettle.material_override = MeshFactory.make_mat(Color(0.78, 0.56, 0.24), 0.3, 0.8)
	root.add_child(kettle)

	_add_box_part(root, Vector3(3.1, 0.35, -0.8), Vector3(0.65, 0.5, 2.6), mat_wood)
	_add_box_part(root, Vector3(3.1, 0.35, 1.9), Vector3(0.65, 0.5, 1.8), mat_wood)

	var stall_light := OmniLight3D.new()
	stall_light.position = Vector3(1.1, 2.4, 0.0)
	stall_light.light_color = Color(1.0, 0.74, 0.36)
	stall_light.light_energy = 2.6
	stall_light.omni_range = 12.0
	root.add_child(stall_light)


static func _build_rural_house(parent: Node3D, data: WorldTerrainData, pos: Vector3, rot_y: float, size: Vector3, wall_col: Color, roof_col: Color, two_story: bool, enterable: bool, smoke: bool = false, house_name: String = "Village Home") -> void:
	var y := data.get_height(pos.x, pos.z)
	var root := Node3D.new()
	root.position = Vector3(pos.x, y, pos.z)
	root.rotation.y = rot_y
	parent.add_child(root)

	var mat_wall := MeshFactory.make_mat(wall_col, 0.82, 0.0, "plaster")
	# Per-house roof variation: pitch + material kind derived from the house name
	# so neighbours never share the exact same roof.
	var name_hash := 0
	for ch in house_name:
		name_hash = (name_hash * 31 + ch.unicode_at(0)) % 997
	var roof_kind: String = ["metal", "roof_tile", "metal", ""][name_hash % 4]
	var roof_pitch := 16.0 + float(name_hash % 9) # 16-24 deg (was fixed 20)
	var mat_roof := MeshFactory.make_mat(roof_col, 0.65, 0.25, roof_kind, true)
	var mat_wood := MeshFactory.make_mat(Color(0.38, 0.26, 0.16), 0.85, 0.0, "wood")
	var mat_plinth := MeshFactory.make_mat(Color(0.50, 0.46, 0.42), 0.88, 0.0, "stone")
	var mat_glass := MeshFactory.make_mat(Color(0.13, 0.18, 0.19), 0.22, 0.15)
	var mat_trim := MeshFactory.make_mat(Color(0.90, 0.86, 0.76), 0.82, 0.0, "plaster")

	_add_box_part(root, Vector3(0.0, -0.25, 0.0), Vector3(size.x + 1.2, 1.3, size.z + 1.4), mat_plinth) # deep plinth: buried skirt, no floating corners on slopes

	if enterable:
		# Hollow cottage: four walls, a framed doorway, and a furnished room.
		var h := size.y
		var door_w := minf(1.55, size.x * 0.30)
		var door_h := minf(2.35, h - 0.25)
		_add_box_part(root, Vector3(0.0, h * 0.5 + 0.35, -size.z * 0.5), Vector3(size.x, h, 0.25), mat_wall)
		_add_box_part(root, Vector3(-size.x * 0.5, h * 0.5 + 0.35, 0.0), Vector3(0.25, h, size.z), mat_wall)
		_add_box_part(root, Vector3(size.x * 0.5, h * 0.5 + 0.35, 0.0), Vector3(0.25, h, size.z), mat_wall)
		# Front wall split around the doorway.
		var side_w := (size.x - door_w) * 0.5
		var side_cx := (size.x + door_w) * 0.25
		for sx in [-1.0, 1.0]:
			_add_box_part(root, Vector3(sx * side_cx, h * 0.5 + 0.35, size.z * 0.5), Vector3(side_w, h, 0.25), mat_wall)
		var lintel_h := h - door_h
		if lintel_h > 0.05:
			_add_box_part(root, Vector3(0.0, 0.35 + door_h + lintel_h * 0.5, size.z * 0.5), Vector3(door_w, lintel_h, 0.25), mat_wall)

		# Door frame, two-step entry stair and an open timber door.
		var zf := size.z * 0.5 + 0.15
		for dx in [-1.0, 1.0]:
			_add_box_part(root, Vector3(dx * (door_w * 0.5 + 0.06), 1.35, zf), Vector3(0.13, 2.44, 0.11), mat_trim, false)
		_add_box_part(root, Vector3(0.0, 2.47, zf), Vector3(door_w + 0.30, 0.14, 0.12), mat_trim, false)
		_add_box_part(root, Vector3(0.0, 0.11, size.z * 0.5 + 0.92), Vector3(door_w + 0.55, 0.22, 0.65), mat_plinth, true)
		_add_box_part(root, Vector3(0.0, 0.26, size.z * 0.5 + 0.45), Vector3(door_w + 0.40, 0.28, 0.60), mat_plinth, true)
		var door_hinge := Node3D.new()
		door_hinge.position = Vector3(-door_w * 0.5 - 0.03, 1.42, size.z * 0.5 + 0.17)
		door_hinge.rotation.y = deg_to_rad(-104.0)
		root.add_child(door_hinge)
		_add_box_part(door_hinge, Vector3(0.43, 0.0, 0.0), Vector3(0.86, 2.12, 0.055), mat_wood, false)
		for bx in [-0.28, 0.0, 0.28]:
			_add_box_part(door_hinge, Vector3(0.43, 0.25, -0.035), Vector3(0.52, 0.035, 0.02), mat_trim, false)

		# Front windows on the flanking wall segments and one on the back wall.
		for wx in [-size.x * 0.28, size.x * 0.28]:
			_add_front_window(root, wx, 2.0, size.z * 0.5 + 0.145, mat_trim, mat_glass, mat_wood)
		_add_back_window(root, size, 2.05, mat_trim, mat_glass, mat_wood)

		_furnish_house_interior(root, size, house_name, two_story, mat_wood, mat_plinth, mat_trim)
	else:
		_add_box_part(root, Vector3(0.0, size.y * 0.5 + 0.35, 0.0), size, mat_wall)
		# Door & Window accents
		_add_box_part(root, Vector3(0.0, 1.35, size.z * 0.5 + 0.04), Vector3(1.25, 2.1, 0.08), mat_wood, false)
		for wx in [-size.x * 0.28, size.x * 0.28]:
			_add_box_part(root, Vector3(wx, 2.0, size.z * 0.5 + 0.04), Vector3(1.1, 0.9, 0.08), mat_wood, false)

		# Framed dark windows with mullions read far better than a flat brown patch.
		for wx in [-size.x * 0.28, size.x * 0.28]:
			var zf2 := size.z * 0.5 + 0.085
			_add_box_part(root, Vector3(wx, 2.0, zf2), Vector3(1.30, 1.10, 0.05), mat_trim, false)
			_add_box_part(root, Vector3(wx, 2.0, zf2 + 0.035), Vector3(1.06, 0.86, 0.035), mat_glass, false)
			_add_box_part(root, Vector3(wx, 2.0, zf2 + 0.06), Vector3(0.045, 0.86, 0.025), mat_wood, false)
			_add_box_part(root, Vector3(wx, 2.0, zf2 + 0.06), Vector3(1.06, 0.045, 0.025), mat_wood, false)
			# Open timber shutters folded against the wall.
			for sx in [-0.83, 0.83]:
				_add_box_part(root, Vector3(wx + sx, 2.0, zf2 + 0.01), Vector3(0.26, 1.06, 0.045), mat_wood, false)
		# Door frame and lintel.
		var zdoor := size.z * 0.5 + 0.085
		_add_box_part(root, Vector3(0.0, 2.48, zdoor), Vector3(1.62, 0.14, 0.10), mat_trim, false)
		for dx in [-0.76, 0.76]:
			_add_box_part(root, Vector3(dx, 1.30, zdoor), Vector3(0.13, 2.34, 0.10), mat_trim, false)
		_add_box_part(root, Vector3(0.0, 1.10, zdoor + 0.02), Vector3(1.42, 0.10, 0.09), mat_wood, false)

	# Side walls get the same framed windows; blank gables were the biggest visual gap.
	for side in [-1.0, 1.0]:
		_add_side_window(root, size, side, 2.0, mat_trim, mat_glass, mat_wood)
		if two_story:
			_add_side_window(root, size, side, 4.75, mat_trim, mat_glass, mat_wood)

	# Corner trim, veranda shade and a bench make every homestead feel lived in.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_add_box_part(root, Vector3(sx * (size.x * 0.5 - 0.04), size.y * 0.5 + 0.35, sz * (size.z * 0.5 - 0.04)), Vector3(0.15, size.y + 0.1, 0.15), mat_wood, false)
	# Front step.
	if not enterable:
		_add_box_part(root, Vector3(0.0, 0.12, size.z * 0.5 + 0.65), Vector3(2.9, 0.24, 1.0), mat_plinth, true)
	# Sloped tin veranda over the front door.
	var veranda_z := size.z * 0.5 + 1.05
	_add_box_part(root, Vector3(0.0, 2.72, veranda_z), Vector3(size.x * 0.96, 0.09, 2.15), mat_roof, false, Vector3(11.0, 0.0, 0.0))
	for vx in [-size.x * 0.40, size.x * 0.40]:
		_add_box_part(root, Vector3(vx, 1.24, veranda_z + 0.78), Vector3(0.14, 2.48, 0.14), mat_wood, false)
		_add_box_part(root, Vector3(vx, 0.09, veranda_z + 0.78), Vector3(0.34, 0.18, 0.34), mat_plinth, false)
	_add_veranda_bench(root, -size.x * 0.22, veranda_z + 0.45, 0.0)
	_add_veranda_bench(root, size.x * 0.23, veranda_z + 0.42, 0.0)
	# A little potted green by the step.
	var pot := MeshInstance3D.new()
	var pmesh := CylinderMesh.new()
	pmesh.top_radius = 0.14
	pmesh.bottom_radius = 0.10
	pmesh.height = 0.24
	pot.mesh = pmesh
	pot.position = Vector3(size.x * 0.31, 0.12, veranda_z + 0.30)
	pot.material_override = MeshFactory.make_mat(Color(0.56, 0.31, 0.20), 0.9, 0.0, "stone")
	root.add_child(pot)
	var plant := MeshInstance3D.new()
	var plmesh := SphereMesh.new()
	plmesh.radius = 0.16
	plmesh.height = 0.30
	plant.mesh = plmesh
	plant.position = Vector3(size.x * 0.31, 0.34, veranda_z + 0.30)
	plant.scale = Vector3(1.0, 1.2, 1.0)
	plant.material_override = MeshFactory.make_mat(Color(0.28, 0.50, 0.19), 0.9)
	root.add_child(plant)

	# Pitched Tin/Thatch Roof
	var roof_y := size.y + 0.65
	_add_box_part(root, Vector3(0.0, roof_y, -size.z * 0.26), Vector3(size.x + 1.4, 0.14, size.z * 0.62), mat_roof, true, Vector3(-roof_pitch, 0.0, 0.0))
	_add_box_part(root, Vector3(0.0, roof_y, size.z * 0.26), Vector3(size.x + 1.4, 0.14, size.z * 0.62), mat_roof, true, Vector3(roof_pitch, 0.0, 0.0))

	# Masonry chimney at the ridge. Village homes get a lazy cooking-fire plume.
	var chimney_x := size.x * 0.27
	var chimney_z := -size.z * 0.10
	_add_box_part(root, Vector3(chimney_x, roof_y + 0.55, chimney_z), Vector3(0.72, 1.55, 0.72), mat_plinth, true)
	_add_box_part(root, Vector3(chimney_x, roof_y + 1.35, chimney_z), Vector3(0.92, 0.16, 0.92), mat_plinth, false)
	if smoke:
		_add_chimney_smoke(root, Vector3(chimney_x, roof_y + 1.55, chimney_z))

	if two_story:
		# Front veranda balcony
		_add_box_part(root, Vector3(0.0, 3.1, size.z * 0.5 + 1.1), Vector3(size.x, 0.22, 2.2), mat_wood)
		for px in [-size.x * 0.42, 0.0, size.x * 0.42]:
			_add_box_part(root, Vector3(px, 1.7, size.z * 0.5 + 1.9), Vector3(0.22, 3.0, 0.22), mat_wood)


static func _add_veranda_bench(parent: Node3D, x: float, z: float, rot_deg: float) -> void:
	var bench := Node3D.new()
	bench.position = Vector3(x, 0.0, z)
	bench.rotation_degrees.y = rot_deg
	parent.add_child(bench)
	# Solid seat collision (v1.0.1): benches were walk-through decoration.
	var bsb := StaticBody3D.new()
	var bcs := CollisionShape3D.new()
	var bbox := BoxShape3D.new()
	bbox.size = Vector3(1.55, 0.5, 0.55)
	bcs.shape = bbox
	bcs.position = Vector3(0.0, 0.25, 0.0)
	bsb.add_child(bcs)
	bench.add_child(bsb)

	var mat_frame := MeshFactory.make_mat(Color(0.40, 0.27, 0.16), 0.88, 0.0, "wood")
	var mat_slat := MeshFactory.make_mat(Color(0.58, 0.42, 0.25), 0.84, 0.0, "wood")
	for sx in [-0.62, 0.62]:
		for sz in [-0.13, 0.13]:
			_add_box_part(bench, Vector3(sx, 0.22, sz), Vector3(0.09, 0.44, 0.09), mat_frame, false)
	for i in range(3):
		_add_box_part(bench, Vector3(0.0, 0.46, -0.15 + float(i) * 0.15), Vector3(1.48, 0.055, 0.12), mat_slat, false)
	for sx in [-0.63, 0.63]:
		_add_box_part(bench, Vector3(sx, 0.68, -0.20), Vector3(0.075, 0.56, 0.075), mat_frame, false, Vector3(8.0, 0.0, 0.0))
	for i in range(2):
		_add_box_part(bench, Vector3(0.0, 0.64 + float(i) * 0.19, -0.215 - float(i) * 0.027), Vector3(1.42, 0.13, 0.05), mat_slat, false, Vector3(8.0, 0.0, 0.0))


static func _add_side_window(parent: Node3D, size: Vector3, side: float, y_center: float, mat_trim: Material, mat_glass: Material, mat_wood: Material) -> void:
	var zc := -size.z * 0.08
	var xf := side * (size.x * 0.5 + 0.03)
	var out := side * 0.085
	_add_box_part(parent, Vector3(xf, y_center, zc), Vector3(0.05, 1.10, 1.30), mat_trim, false)
	_add_box_part(parent, Vector3(xf + out, y_center, zc), Vector3(0.035, 0.86, 1.06), mat_glass, false)
	_add_box_part(parent, Vector3(xf + out + 0.022, y_center, zc), Vector3(0.025, 0.86, 0.045), mat_wood, false)
	_add_box_part(parent, Vector3(xf + out + 0.022, y_center, zc), Vector3(0.025, 0.045, 1.06), mat_wood, false)
	for sz in [-0.83, 0.83]:
		_add_box_part(parent, Vector3(xf, y_center, zc + sz), Vector3(0.045, 1.06, 0.26), mat_wood, false)


static func _add_front_window(parent: Node3D, x: float, y_center: float, z: float, mat_trim: Material, mat_glass: Material, mat_wood: Material) -> void:
	_add_box_part(parent, Vector3(x, y_center, z), Vector3(1.30, 1.10, 0.05), mat_trim, false)
	_add_box_part(parent, Vector3(x, y_center, z + 0.035), Vector3(1.06, 0.86, 0.035), mat_glass, false)
	_add_box_part(parent, Vector3(x, y_center, z + 0.06), Vector3(0.045, 0.86, 0.025), mat_wood, false)
	_add_box_part(parent, Vector3(x, y_center, z + 0.06), Vector3(1.06, 0.045, 0.025), mat_wood, false)
	for sx in [-0.83, 0.83]:
		_add_box_part(parent, Vector3(x + sx, y_center, z + 0.01), Vector3(0.26, 1.06, 0.045), mat_wood, false)


static func _add_back_window(parent: Node3D, size: Vector3, y_center: float, mat_trim: Material, mat_glass: Material, mat_wood: Material) -> void:
	var zf := -size.z * 0.5 - 0.145
	_add_box_part(parent, Vector3(0.0, y_center, zf), Vector3(1.30, 1.10, 0.05), mat_trim, false)
	_add_box_part(parent, Vector3(0.0, y_center, zf - 0.035), Vector3(1.06, 0.86, 0.035), mat_glass, false)
	_add_box_part(parent, Vector3(0.0, y_center, zf - 0.06), Vector3(0.045, 0.86, 0.025), mat_wood, false)
	_add_box_part(parent, Vector3(0.0, y_center, zf - 0.06), Vector3(1.06, 0.045, 0.025), mat_wood, false)
	for sx in [-0.83, 0.83]:
		_add_box_part(parent, Vector3(sx, y_center, zf - 0.01), Vector3(0.26, 1.06, 0.045), mat_wood, false)


static func _furnish_house_interior(root: Node3D, size: Vector3, house_name: String, two_story: bool, mat_wood: Material, mat_stone: Material, mat_trim: Material) -> void:
	var floor_y := 0.40
	var half_x := size.x * 0.5 - 0.15
	var half_z := size.z * 0.5 - 0.15
	var mat_linen := MeshFactory.make_mat(Color(0.78, 0.72, 0.60), 0.94, 0.0, "cloth")
	var mat_blanket := MeshFactory.make_mat(Color(0.38, 0.48, 0.42), 0.94, 0.0, "cloth")
	var mat_rug := MeshFactory.make_mat(Color(0.52, 0.28, 0.21), 0.96, 0.0, "cloth")
	var mat_straw := MeshFactory.make_mat(Color(0.66, 0.56, 0.34), 0.96, 0.0, "cloth")

	# Woven rug and a straw mat at the threshold.
	_add_box_part(root, Vector3(0.35, floor_y + 0.015, 0.35), Vector3(2.5, 0.02, 2.9), mat_rug, false)
	_add_box_part(root, Vector3(0.0, floor_y + 0.012, half_z - 0.40), Vector3(1.15, 0.02, 0.62), mat_straw, false)

	# Carved 4-Post Decorated Village Bed (interactive sleep hitbox attached directly!)
	var bed_x := -half_x + 0.88
	var bed_z := -half_z + 1.24
	var bed := WorldInteractable.new()
	bed.position = Vector3(bed_x, floor_y, bed_z)
	bed.setup_sleep_spot(house_name + " Decorated Bed")
	root.add_child(bed)

	var bed_body := StaticBody3D.new()
	var bed_cs := CollisionShape3D.new()
	var bed_bs := BoxShape3D.new()
	bed_bs.size = Vector3(1.48, 0.72, 2.12)
	bed_cs.shape = bed_bs
	bed_cs.position = Vector3(0.0, 0.36, 0.0)
	bed_body.add_child(bed_cs)
	bed.add_child(bed_body)

	var mat_quilt := MeshFactory.make_mat(Color(0.62, 0.24, 0.22), 0.92, 0.0, "cloth")
	var mat_quilt_trim := MeshFactory.make_mat(Color(0.86, 0.68, 0.28), 0.88, 0.0, "cloth")
	# Base frame, corner posts, carved headboard & footboard
	_add_box_part(bed, Vector3(0.0, 0.18, 0.0), Vector3(1.42, 0.22, 2.08), mat_wood, false)
	for px in [-0.68, 0.68]:
		for pz in [-1.00, 1.00]:
			var post_h := 1.08 if pz < 0.0 else 0.72
			_add_box_part(bed, Vector3(px, post_h * 0.5, pz), Vector3(0.09, post_h, 0.09), mat_wood, false)
	_add_box_part(bed, Vector3(0.0, 0.58, -1.00), Vector3(1.38, 0.64, 0.07), mat_wood, false)
	_add_box_part(bed, Vector3(0.0, 0.40, 1.00), Vector3(1.38, 0.40, 0.07), mat_wood, false)
	# Mattress, kantha quilt & two side-by-side pillows
	_add_box_part(bed, Vector3(0.0, 0.38, 0.0), Vector3(1.30, 0.22, 1.94), mat_linen, false)
	_add_box_part(bed, Vector3(0.0, 0.51, 0.30), Vector3(1.28, 0.07, 1.24), mat_quilt, false)
	_add_box_part(bed, Vector3(0.0, 0.55, 0.56), Vector3(1.29, 0.03, 0.24), mat_quilt_trim, false)
	for pil_x in [-0.32, 0.32]:
		_add_box_part(bed, Vector3(pil_x, 0.55, -0.70), Vector3(0.50, 0.13, 0.34), mat_linen, false)

	# Woven runner beside the bed
	_add_box_part(root, Vector3(bed_x + 0.96, floor_y + 0.015, bed_z + 0.15), Vector3(0.70, 0.02, 1.55), mat_blanket, false)

	# Bedside nightstand, brass lamp & water pitcher
	var tx := bed_x + 1.06
	var tz := bed_z - 0.72
	_add_box_part(root, Vector3(tx, floor_y + 0.28, tz), Vector3(0.48, 0.55, 0.48), mat_wood)
	_add_box_part(root, Vector3(tx, floor_y + 0.58, tz), Vector3(0.54, 0.06, 0.54), mat_wood, false)
	var shade := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.08
	sm.bottom_radius = 0.16
	sm.height = 0.18
	shade.mesh = sm
	shade.position = Vector3(tx, floor_y + 0.84, tz)
	shade.material_override = mat_quilt_trim
	root.add_child(shade)

	# Wooden Wardrobe / Almirah along left wall
	_add_box_part(root, Vector3(-half_x + 0.38, floor_y + 1.02, 1.25), Vector3(0.62, 2.02, 1.32), mat_wood)
	_add_box_part(root, Vector3(-half_x + 0.70, floor_y + 1.02, 1.25), Vector3(0.03, 1.86, 0.03), mat_trim, false)

	# Window curtains & framed scenic painting on back wall
	_add_box_part(root, Vector3(-0.2, floor_y + 1.82, -half_z + 0.05), Vector3(0.95, 0.70, 0.05), mat_wood, false)
	_add_box_part(root, Vector3(-0.2, floor_y + 1.82, -half_z + 0.08), Vector3(0.80, 0.56, 0.03), mat_blanket, false)
	for wx in [-size.x * 0.28, size.x * 0.28]:
		for cx in [-0.64, 0.64]:
			_add_box_part(root, Vector3(wx + cx, 2.0, half_z - 0.04), Vector3(0.22, 1.22, 0.05), mat_quilt, false)
	var candle := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.035
	cm.bottom_radius = 0.040
	cm.height = 0.16
	candle.mesh = cm
	candle.position = Vector3(tx, floor_y + 0.69, tz)
	candle.material_override = MeshFactory.make_mat(Color(0.88, 0.80, 0.60), 0.82)
	root.add_child(candle)
	var flame := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.028
	fm.height = 0.07
	flame.mesh = fm
	flame.position = Vector3(tx, floor_y + 0.80, tz)
	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color(1.0, 0.62, 0.22)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.52, 0.16)
	flame_mat.emission_energy_multiplier = 2.2
	flame.material_override = flame_mat
	root.add_child(flame)

	# Table, legs and two stools.
	var table_x := size.x * 0.20
	var table_z := size.z * 0.18
	_add_box_part(root, Vector3(table_x, floor_y + 0.72, table_z), Vector3(1.05, 0.09, 0.95), mat_wood)
	for lx in [-0.40, 0.40]:
		for lz in [-0.34, 0.34]:
			_add_box_part(root, Vector3(table_x + lx, floor_y + 0.36, table_z + lz), Vector3(0.08, 0.72, 0.08), mat_wood)
	for sx in [-0.78, 0.78]:
		_add_box_part(root, Vector3(table_x + sx, floor_y + 0.26, table_z), Vector3(0.38, 0.52, 0.38), mat_wood)
		_add_box_part(root, Vector3(table_x + sx, floor_y + 0.54, table_z), Vector3(0.44, 0.06, 0.44), mat_wood, false)

	# Tea kettle & ceramic cups on table
	var t_pot := MeshInstance3D.new()
	var tpm := SphereMesh.new()
	tpm.radius = 0.09
	tpm.height = 0.14
	t_pot.mesh = tpm
	t_pot.position = Vector3(table_x - 0.14, floor_y + 0.83, table_z - 0.06)
	t_pot.material_override = mat_quilt_trim
	root.add_child(t_pot)
	for cx in [0.16, 0.28]:
		var cup := MeshInstance3D.new()
		var ccm := CylinderMesh.new()
		ccm.top_radius = 0.036
		ccm.bottom_radius = 0.028
		ccm.height = 0.06
		cup.mesh = ccm
		cup.position = Vector3(table_x + cx, floor_y + 0.795, table_z + 0.12)
		cup.material_override = mat_linen
		root.add_child(cup)

	# Wall shelf with clay jars on the right wall, clear of the side window.
	var shelf_x := half_x - 0.16
	_add_box_part(root, Vector3(shelf_x, floor_y + 1.42, 1.75), Vector3(0.30, 0.07, 1.35), mat_wood, false)
	for i in range(3):
		var jar := MeshInstance3D.new()
		var jm := CylinderMesh.new()
		jm.top_radius = 0.055
		jm.bottom_radius = 0.070
		jm.height = 0.17
		jar.mesh = jm
		jar.position = Vector3(shelf_x, floor_y + 1.56, 1.28 + float(i) * 0.44)
		jar.material_override = MeshFactory.make_mat([Color(0.58, 0.40, 0.24), Color(0.42, 0.48, 0.36), Color(0.60, 0.52, 0.38)][i], 0.82)
		root.add_child(jar)

	# Hearth against the back wall: stone surround, logs and embers.
	var hearth_x := size.x * 0.26
	_add_box_part(root, Vector3(hearth_x, floor_y + 0.22, -half_z + 0.38), Vector3(1.45, 0.44, 0.70), mat_stone)
	_add_box_part(root, Vector3(hearth_x, floor_y + 0.98, -half_z + 0.24), Vector3(1.30, 1.10, 0.30), mat_stone)
	_add_box_part(root, Vector3(hearth_x, floor_y + 0.66, -half_z + 0.60), Vector3(0.82, 0.60, 0.12), MeshFactory.make_mat(Color(0.10, 0.08, 0.07), 1.0), false)
	_add_box_part(root, Vector3(hearth_x, floor_y + 0.51, -half_z + 0.68), Vector3(0.58, 0.10, 0.18), mat_wood, false)
	var ember := MeshInstance3D.new()
	var em := SphereMesh.new()
	em.radius = 0.13
	em.height = 0.06
	ember.mesh = em
	ember.position = Vector3(hearth_x, floor_y + 0.48, -half_z + 0.68)
	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color(0.85, 0.28, 0.08)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.42, 0.10)
	ember_mat.emission_energy_multiplier = 1.8
	ember.material_override = ember_mat
	root.add_child(ember)

	var fire_light := OmniLight3D.new()
	fire_light.position = Vector3(hearth_x, floor_y + 0.95, -half_z + 0.95)
	fire_light.light_color = Color(1.0, 0.62, 0.30)
	fire_light.light_energy = 1.35
	fire_light.omni_range = 5.5
	fire_light.shadow_enabled = false
	fire_light.add_to_group("interior_lights")
	root.add_child(fire_light)

	# Ceiling lantern near the door.
	var lamp := OmniLight3D.new()
	lamp.position = Vector3(0.0, minf(size.y + 0.1, 2.75), 0.55)
	lamp.light_color = Color(1.0, 0.78, 0.48)
	lamp.light_energy = 0.85
	lamp.omni_range = 6.0
	lamp.shadow_enabled = false
	lamp.add_to_group("interior_lights")
	root.add_child(lamp)

	# A folded cloth on the right wall and a storage trunk at the bed foot.
	_add_box_part(root, Vector3(half_x - 0.02, floor_y + 1.72, 0.65), Vector3(0.04, 0.52, 0.78), mat_blanket, false)
	_add_box_part(root, Vector3(bed_x, floor_y + 0.24, bed_z + 1.38), Vector3(0.82, 0.42, 0.46), mat_wood)

	# Ceiling: beams for cottages, a flat timber ceiling for two-storey homes.
	var beam_y := size.y + 0.05
	if two_story:
		beam_y = 3.20
		_add_box_part(root, Vector3(0.0, 3.32, 0.0), Vector3(size.x - 0.30, 0.10, size.z - 0.30), mat_wood, false)
	for i in range(3):
		_add_box_part(root, Vector3(0.0, beam_y, -half_z + 0.95 + float(i) * 1.55), Vector3(size.x - 0.50, 0.12, 0.16), mat_wood, false)


static func _add_chimney_smoke(parent: Node3D, pos: Vector3) -> void:
	var plume := CPUParticles3D.new()
	plume.name = "CookingSmoke"
	plume.amount = 9
	plume.lifetime = 7.0
	plume.preprocess = 3.5
	plume.local_coords = false
	plume.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	plume.emission_sphere_radius = 0.16
	plume.direction = Vector3(0.22, 1.0, 0.03)
	plume.spread = 13.0
	plume.gravity = Vector3(0.05, 0.16, 0.0)
	plume.initial_velocity_min = 0.22
	plume.initial_velocity_max = 0.48
	plume.scale_amount_min = 0.42
	plume.scale_amount_max = 0.92
	plume.color = Color(0.94, 0.92, 0.88, 0.34)
	plume.mesh = _get_smoke_mesh()
	plume.position = pos
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(plume)


static func _get_smoke_mesh() -> QuadMesh:
	if _smoke_mesh != null:
		return _smoke_mesh
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1.0, 1.0, 1.0, 0.85))
	gradient.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	gradient.add_point(0.42, Color(1.0, 1.0, 1.0, 0.42))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.width = 64
	tex.height = 64
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	if _smoke_material == null:
		_smoke_material = StandardMaterial3D.new()
		_smoke_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_smoke_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_smoke_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_smoke_material.billboard_keep_scale = true
		_smoke_material.vertex_color_use_as_albedo = true
		_smoke_material.albedo_texture = tex
		_smoke_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		_smoke_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_smoke_mesh = QuadMesh.new()
	_smoke_mesh.size = Vector2(1.7, 1.7)
	_smoke_mesh.material = _smoke_material
	return _smoke_mesh


static func _build_pond_pier_gazebo(parent: Node3D, data: WorldTerrainData) -> void:
	var mat_wood := MeshFactory.make_mat(Color(0.48, 0.34, 0.20), 0.84, 0.0, "wood")
	var mat_thatch := MeshFactory.make_mat(Color(0.62, 0.49, 0.26), 0.90, 0.0, "cloth", true)
	var deck_y := WorldTerrainData.WATER_LEVEL + 0.65

	# Pier extending into the Pond
	_add_box_part(parent, Vector3(119.0, deck_y, 225.0), Vector3(34.0, 0.24, 3.4), mat_wood)
	for px in [106.0, 115.0, 124.0, 133.0]:
		for pz in [223.6, 226.4]:
			_add_box_part(parent, Vector3(px, deck_y - 1.5, pz), Vector3(0.26, 3.1, 0.26), mat_wood)

	# Octagonal Gazebo platform on stilts
	var gx := 139.0
	var gz := 225.0
	_add_box_part(parent, Vector3(gx, deck_y, gz), Vector3(7.2, 0.28, 7.2), mat_wood)
	for cx in [-3.1, 3.1]:
		for cz in [-3.1, 3.1]:
			_add_box_part(parent, Vector3(gx + cx, deck_y + 0.2, gz + cz), Vector3(0.22, 5.2, 0.22), mat_wood)

	var gazebo_roof := MeshInstance3D.new()
	gazebo_roof.mesh = MeshFactory.create_cone_roof(5.4, 2.3, 8, 0.2)
	gazebo_roof.position = Vector3(gx, deck_y + 2.8, gz)
	gazebo_roof.material_override = mat_thatch
	parent.add_child(gazebo_roof)

	var glight := OmniLight3D.new()
	glight.position = Vector3(gx, deck_y + 2.5, gz)
	glight.light_color = Color(1.0, 0.78, 0.42)
	glight.light_energy = 2.0
	glight.omni_range = 14.0
	parent.add_child(glight)


static func _build_paddy_bunds(parent: Node3D, data: WorldTerrainData) -> void:
	var mat_bund := MeshFactory.make_mat(Color(0.36, 0.30, 0.18), 0.92, 0.0, "stone")
	var regions := [
		Rect2(-205.0, 345.0, 100.0, 115.0),
		Rect2(120.0, 285.0, 120.0, 125.0),
	]
	for rect: Rect2 in regions:
		for i in range(4):
			var z: float = rect.position.y + float(i) * (rect.size.y / 3.0)
			var cx: float = rect.position.x + rect.size.x * 0.5
			_add_box_part(parent, Vector3(cx, data.get_height(cx, z) + 0.15, z), Vector3(rect.size.x, 0.35, 0.9), mat_bund, true)
		for i in range(3):
			var x: float = rect.position.x + rect.size.x * float(i + 1) / 4.0
			var cz: float = rect.position.y + rect.size.y * 0.5
			_add_box_part(parent, Vector3(x, data.get_height(x, cz) + 0.15, cz), Vector3(0.85, 0.35, rect.size.y), mat_bund, true)


static func _build_concrete_bridge(parent: Node3D, pos: Vector3, rot_y: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)
	var mat_conc := MeshFactory.make_mat(Color(0.55, 0.55, 0.54), 0.85, 0.0, "stone")
	var mat_asp := MeshFactory.make_mat(Color(0.18, 0.19, 0.20), 0.82, 0.0, "stone")

	_add_box_part(root, Vector3(0.0, 0.0, 0.0), Vector3(9.5, 0.55, 44.0), mat_asp)
	_add_box_part(root, Vector3(-4.5, 0.75, 0.0), Vector3(0.45, 1.0, 44.0), mat_conc)
	_add_box_part(root, Vector3(4.5, 0.75, 0.0), Vector3(0.45, 1.0, 44.0), mat_conc)
	# Bridge piers into riverbed
	for pz in [-14.0, 0.0, 14.0]:
		_add_box_part(root, Vector3(0.0, -3.2, pz), Vector3(8.5, 6.2, 1.4), mat_conc)
	# Gentle ramp ends — near-edge top FLUSH with deck top (0.275): the old
	# ramps stood ~0.2 m proud and blocked walking like a wall (verified by
	# bridge walk test stalling at the junction).
	_add_box_part(root, Vector3(0.0, -0.41, -27.0), Vector3(9.5, 0.5, 10.0), mat_asp, true, Vector3(-5.0, 0.0, 0.0))
	_add_box_part(root, Vector3(0.0, -0.41, 27.0), Vector3(9.5, 0.5, 10.0), mat_asp, true, Vector3(5.0, 0.0, 0.0))


static func _build_wooden_bridge(parent: Node3D, pos: Vector3, rot_y: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	parent.add_child(root)
	var mat_wood := MeshFactory.make_mat(Color(0.44, 0.31, 0.19), 0.86, 0.0, "wood")
	var mat_dark := MeshFactory.make_mat(Color(0.34, 0.24, 0.14), 0.88, 0.0, "wood")
	# Completed v1.0.1: was a 36 m deck floating over a ~56 m bank-to-bank
	# crossing with no ramps/supports. Now: 52 m deck + end ramps + piers.
	_add_box_part(root, Vector3(0.0, 0.0, 0.0), Vector3(4.2, 0.35, 52.0), mat_wood)
	_add_box_part(root, Vector3(-1.95, 0.65, 0.0), Vector3(0.22, 0.9, 52.0), mat_wood)
	_add_box_part(root, Vector3(1.95, 0.65, 0.0), Vector3(0.22, 0.9, 52.0), mat_wood)
	for pz in [-18.0, -6.0, 6.0, 18.0]:
		_add_box_part(root, Vector3(-1.6, -2.6, pz), Vector3(0.42, 5.2, 0.42), mat_dark)
		_add_box_part(root, Vector3(1.6, -2.6, pz), Vector3(0.42, 5.2, 0.42), mat_dark)
		_add_box_part(root, Vector3(0.0, -0.55, pz), Vector3(4.0, 0.3, 0.5), mat_dark)
	_add_box_part(root, Vector3(0.0, -0.30, -29.0), Vector3(4.2, 0.32, 7.0), mat_wood, true, Vector3(-7.0, 0.0, 0.0))
	_add_box_part(root, Vector3(0.0, -0.30, 29.0), Vector3(4.2, 0.32, 7.0), mat_wood, true, Vector3(7.0, 0.0, 0.0))


static func _build_fountain_plaza(parent: Node3D, data: WorldTerrainData, pos: Vector3) -> void:
	var y := data.get_height(pos.x, pos.z)
	var root := Node3D.new()
	root.position = Vector3(pos.x, y, pos.z)
	parent.add_child(root)

	var mat_stone := MeshFactory.make_mat(Color(0.68, 0.66, 0.62), 0.78, 0.0, "stone")
	var mat_water := MeshFactory.make_mat(Color(0.24, 0.56, 0.62), 0.12, 0.1)

	# Outer cobblestone ring pad
	var pad := MeshInstance3D.new()
	var pcyl := CylinderMesh.new()
	pcyl.top_radius = 22.0
	pcyl.bottom_radius = 22.5
	pcyl.height = 0.25
	pad.mesh = pcyl
	pad.position = Vector3(0.0, 0.08, 0.0)
	pad.material_override = MeshFactory.make_mat(Color(0.45, 0.44, 0.42), 0.88, 0.0, "stone")
	root.add_child(pad)

	# Tiered Fountain
	var basin := MeshInstance3D.new()
	var bc := CylinderMesh.new()
	bc.top_radius = 5.4
	bc.bottom_radius = 5.8
	bc.height = 1.0
	basin.mesh = bc
	basin.position = Vector3(0.0, 0.5, 0.0)
	basin.material_override = mat_stone
	root.add_child(basin)

	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var csh := CylinderShape3D.new()
	csh.radius = 5.6
	csh.height = 1.1
	cs.shape = csh
	cs.position = Vector3(0.0, 0.55, 0.0)
	sb.add_child(cs)
	root.add_child(sb)

	var fwater := MeshInstance3D.new()
	var fw := CylinderMesh.new()
	fw.top_radius = 4.9
	fw.bottom_radius = 4.9
	fw.height = 0.15
	fwater.mesh = fw
	fwater.position = Vector3(0.0, 0.96, 0.0)
	fwater.material_override = mat_water
	root.add_child(fwater)

	for tier in [[1.6, 2.2], [2.8, 1.3], [3.8, 0.6]]:
		var col := MeshInstance3D.new()
		var tc := CylinderMesh.new()
		tc.top_radius = tier[1]
		tc.bottom_radius = tier[1] * 0.7
		tc.height = 0.7
		col.mesh = tc
		col.position = Vector3(0.0, tier[0], 0.0)
		col.material_override = mat_stone
		root.add_child(col)

	# Plaza Streetlamps
	for a in range(4):
		var ang := float(a) * PI * 0.5 + PI * 0.25
		var lp := Vector3(cos(ang) * 16.0, 0.0, sin(ang) * 16.0)
		_add_box_part(root, lp + Vector3(0.0, 2.4, 0.0), Vector3(0.22, 4.8, 0.22), MeshFactory.make_mat(Color(0.16, 0.17, 0.19), 0.5, 0.6))
		var light := OmniLight3D.new()
		light.position = lp + Vector3(0.0, 4.8, 0.0)
		light.light_color = Color(1.0, 0.84, 0.58)
		light.light_energy = 2.5
		light.omni_range = 20.0
		root.add_child(light)


static func _build_valley_town_buildings(parent: Node3D, data: WorldTerrainData) -> void:
	var palettes := [
		[Color(0.84, 0.78, 0.66), Color(0.56, 0.28, 0.20)],
		[Color(0.80, 0.72, 0.56), Color(0.32, 0.34, 0.38)],
		[Color(0.74, 0.76, 0.72), Color(0.50, 0.30, 0.24)],
		[Color(0.86, 0.84, 0.78), Color(0.36, 0.42, 0.46)],
		[Color(0.78, 0.82, 0.70), Color(0.30, 0.48, 0.30)],
		[Color(0.88, 0.76, 0.60), Color(0.62, 0.42, 0.18)],
	]
	var spots := [
		[-38.0, -158.0, 0.0], [-14.0, -160.0, 0.0], [14.0, -160.0, 0.0], [38.0, -158.0, 0.0],
		[-44.0, -120.0, 90.0], [-44.0, -88.0, 90.0], [44.0, -142.0, -90.0], [72.0, -142.0, 0.0],
		[98.0, -142.0, 0.0], [-22.0, -76.0, 180.0], [18.0, -74.0, 180.0], [122.0, -95.0, -90.0],
		[145.0, -140.0, 0.0], [-72.0, -122.0, 45.0],
	]
	for i in range(spots.size()):
		var s: Array = spots[i]
		var pal: Array = palettes[i % palettes.size()]
		var town_enterable := (i == 9 or i == 10) # Make front plaza guest houses enterable with decorated beds!
		var tname := "Town Rest House" if i == 9 else ("Plaza Guest Home" if i == 10 else "Town Home")
		_build_rural_house(
			parent, data, Vector3(s[0], 0.0, s[1]), deg_to_rad(s[2]),
			Vector3(11.5, 6.8, 9.2), pal[0], pal[1], false, town_enterable, false, tname
		)


static var _kenney_scenes: Dictionary = {}
static var _kenney_meshes: Dictionary = {}

static func _kenney_scene(path: String) -> PackedScene:
	if _kenney_scenes.has(path):
		return _kenney_scenes[path]
	var ps = load(path) as PackedScene
	_kenney_scenes[path] = ps
	return ps

static func _add_kenney(parent: Node3D, path: String, pos: Vector3, scale_v: Vector3, rot_y: float = 0.0) -> Node3D:
	var ps := _kenney_scene(path)
	if ps == null:
		return null
	var inst = ps.instantiate() as Node3D
	if inst == null:
		return null
	inst.position = pos
	inst.scale = scale_v
	inst.rotation.y = rot_y
	parent.add_child(inst)
	return inst

static func _kenney_mesh(path: String) -> Mesh:
	if _kenney_meshes.has(path):
		return _kenney_meshes[path]
	var mesh: Mesh = null
	var ps := _kenney_scene(path)
	if ps != null:
		var inst = ps.instantiate()
		var stack: Array = [inst]
		while not stack.is_empty() and mesh == null:
			var n = stack.pop_back()
			if n is MeshInstance3D:
				mesh = (n as MeshInstance3D).mesh
			for c in n.get_children():
				stack.append(c)
		inst.free()
	_kenney_meshes[path] = mesh
	return mesh


static func _build_market_square(parent: Node3D, data: WorldTerrainData) -> void:
	# G8 fix: ONE single pad mesh (was 792 overlapping bleached tiles).
	var pad_cx := 94.6
	var pad_cz := -31.75
	var pad_y := data.get_height(pad_cx, pad_cz)
	var pad_mat := MeshFactory.make_mat(Color(0.60, 0.50, 0.36), 0.97, 0.0, "stone")
	var pad_mi := _add_box_part(parent, Vector3(pad_cx, pad_y + 0.01, pad_cz), Vector3(84.0, 0.14, 61.0), pad_mat, false)
	pad_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pad_mi.name = "MarketPadSingle"

	# 15 distinct stall themes: [name, canopy colour, goods colour]
	var themes := [
		["RICE & GRAIN", Color(0.82, 0.58, 0.16), Color(0.88, 0.78, 0.52)],
		["VEGETABLES", Color(0.30, 0.55, 0.28), Color(0.45, 0.65, 0.25)],
		["FRUITS", Color(0.85, 0.45, 0.15), Color(0.88, 0.52, 0.12)],
		["FISH", Color(0.18, 0.42, 0.74), Color(0.62, 0.68, 0.70)],
		["SPICES", Color(0.72, 0.24, 0.22), Color(0.80, 0.30, 0.15)],
		["TEA & SNACKS", Color(0.55, 0.36, 0.20), Color(0.70, 0.50, 0.28)],
		["CLOTH", Color(0.62, 0.30, 0.55), Color(0.72, 0.45, 0.65)],
		["POTTERY", Color(0.66, 0.43, 0.28), Color(0.66, 0.43, 0.28)],
		["SWEETS", Color(0.88, 0.55, 0.65), Color(0.90, 0.70, 0.45)],
		["BREAD", Color(0.88, 0.85, 0.76), Color(0.82, 0.62, 0.35)],
		["FLOWERS", Color(0.86, 0.42, 0.48), Color(0.86, 0.42, 0.48)],
		["COCONUT & OIL", Color(0.36, 0.60, 0.45), Color(0.36, 0.64, 0.20)],
		["TOOLS", Color(0.35, 0.38, 0.42), Color(0.45, 0.45, 0.48)],
		["MEAT", Color(0.60, 0.20, 0.20), Color(0.70, 0.32, 0.28)],
		["BOOKS & MISC", Color(0.24, 0.36, 0.58), Color(0.55, 0.48, 0.38)],
	]
	var cream_cloth := MeshFactory.make_mat(Color(0.91, 0.86, 0.72), 0.82, 0.0, "cloth", true)
	var wood_mat := MeshFactory.make_mat(Color(0.48, 0.34, 0.20), 0.85, 0.0, "wood")
	var stall_rng := RandomNumberGenerator.new()
	stall_rng.seed = 20261202
	var idx := 0
	for row in range(3):
		for col in range(5):
			var mx := 68.0 + float(col) * 14.0
			var mz := -52.0 + float(row) * 18.0
			var my := data.get_height(mx, mz)
			var theme: Array = themes[idx % themes.size()]
			var stall := Node3D.new()
			stall.position = Vector3(mx, my, mz)
			parent.add_child(stall)
			_add_box_part(stall, Vector3(0.0, 0.45, 0.0), Vector3(4.2, 0.9, 2.2), wood_mat)
			var canopy_mat := MeshFactory.make_mat(theme[1], 0.82, 0.0, "cloth", true)
			# Canopy pitch/height variation +/-15%
			var ch := 2.65 * stall_rng.randf_range(0.85, 1.15)
			var pitch := 12.0 * stall_rng.randf_range(0.85, 1.15)
			# Kenney stall shell (CC0): red/green/plain cycle; scale x4.2 wide to
			# match the 4.2 m counter, height squashed so it stays stall-sized.
			var stall_glbs := ["res://assets/models/external/kenney_fantasy_town/stall-red.glb", "res://assets/models/external/kenney_fantasy_town/stall-green.glb", "res://assets/models/external/kenney_fantasy_town/stall.glb"]
			var shell = _add_kenney(stall, stall_glbs[idx % 3], Vector3(0.0, 0.02, 0.0), Vector3(4.2, 2.55 * (ch / 2.65), 3.4), 0.0)
			# v1.0.2 visual gate: Kenney shells render pale/white in captures, so
			# the themed colour canopy slab is ALWAYS laid over the shell —
			# a bazaar must read colourful, not white.
			_add_box_part(stall, Vector3(0.0, ch + 0.05, 0.0), Vector3(4.8, 0.12, 3.0), canopy_mat, true, Vector3(pitch, 0.0, 0.0))
			if shell == null:
				for px in [-2.0, 2.0]:
					_add_box_part(stall, Vector3(px, 1.35, -1.0), Vector3(0.14, 2.7, 0.14), wood_mat)
					_add_box_part(stall, Vector3(px, 1.35, 1.0), Vector3(0.14, 2.5, 0.14), wood_mat)
			# Label3D name board on a small plank above the front edge.
			_add_box_part(stall, Vector3(0.0, ch - 0.42, 1.56), Vector3(2.6, 0.42, 0.05), wood_mat, false)
			var lbl := Label3D.new()
			lbl.text = str(theme[0])
			lbl.font_size = 48
			lbl.pixel_size = 0.0038
			lbl.modulate = Color(0.95, 0.90, 0.75)
			lbl.position = Vector3(0.0, ch - 0.42, 1.60)
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			stall.add_child(lbl)
			for v in range(6):
				var vx := -1.95 + float(v) * 0.78
				var strip_mat: Material = cream_cloth if v % 2 == 1 else canopy_mat
				var strip := _add_box_part(stall, Vector3(vx, ch - 0.47, 1.53), Vector3(0.72, 0.40, 0.035), strip_mat, false)
				strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add_stall_goods(stall, idx, theme[2], stall_rng)
			if idx % 3 == 0:
				_add_loot_crate(parent, data, Vector3(mx + 1.8, 0.0, mz + 1.8), "Market Stall Crate", [
					{"id": "canned_food", "count": 1},
					{"id": "cloth", "count": 2},
					{"id": "rope", "count": 1},
				])
			idx += 1
	# Centre well feature (in the middle aisle, clear of stalls).
	_build_covered_well(parent, data, Vector3(96.0, 0.0, -25.0))
	# Entrance sign at the south edge of the pad.
	_add_signboard(parent, data, Vector3(94.6, 0.0, 3.5), 0.0, "VALLEY BAZAAR", "15 STALLS - FRESH DAILY", 1.0)
	# Food-court seating, SW corner of the pad: 2 tables + 4 benches.
	var fc_mat := MeshFactory.make_mat(Color(0.50, 0.36, 0.22), 0.86, 0.0, "wood")
	for t in range(2):
		var tx := 59.0 + float(t) * 5.0
		var tz := -4.5
		var ty := data.get_height(tx, tz)
		_add_box_part(parent, Vector3(tx, ty + 0.74, tz), Vector3(1.9, 0.09, 1.1), fc_mat, false)
		for lx in [-0.75, 0.75]:
			_add_box_part(parent, Vector3(tx + lx, ty + 0.37, tz), Vector3(0.12, 0.74, 0.9), fc_mat, false)
		for bz in [-0.95, 0.95]:
			_add_box_part(parent, Vector3(tx, ty + 0.44, tz + bz), Vector3(1.7, 0.07, 0.38), fc_mat, false)
			for lx2 in [-0.65, 0.65]:
				_add_box_part(parent, Vector3(tx + lx2, ty + 0.21, tz + bz), Vector3(0.10, 0.42, 0.30), fc_mat, false)
	# Kenney benches/stools at the food court (CC0 Fantasy Town Kit).
	for t in range(2):
		var bx := 59.0 + float(t) * 5.0
		var bz := -4.5
		var byy := data.get_height(bx, bz)
		_add_kenney(parent, "res://assets/models/external/kenney_fantasy_town/stall-bench.glb", Vector3(bx, byy + 0.02, bz - 1.05), Vector3(2.0, 2.0, 2.0), PI * 0.5)
		_add_kenney(parent, "res://assets/models/external/kenney_fantasy_town/stall-bench.glb", Vector3(bx, byy + 0.02, bz + 1.05), Vector3(2.0, 2.0, 2.0), PI * 0.5)
		_add_kenney(parent, "res://assets/models/external/kenney_fantasy_town/stall-stool.glb", Vector3(bx + 1.35, byy + 0.02, bz), Vector3(1.8, 1.8, 1.8), 0.4)
	# Kenney bushes at the four pad corners.
	for cp in [Vector2(54.5, -60.5), Vector2(134.5, -60.5), Vector2(54.5, -3.0), Vector2(134.5, -3.0)]:
		_add_kenney(parent, "res://assets/models/external/kenney_nature/plant_bushDetailed.glb", Vector3(cp.x, data.get_height(cp.x, cp.y), cp.y), Vector3(2.4, 2.4, 2.4), cp.x)
	# Crates/barrels at both ends of every stall row.
	for row in range(3):
		var rz := -52.0 + float(row) * 18.0
		for ex in [60.5, 132.5]:
			var ey := data.get_height(ex, rz + 2.5)
			_add_box_part(parent, Vector3(ex, ey + 0.35, rz + 2.5), Vector3(0.85, 0.70, 0.85), fc_mat, true)
			var barrel := MeshInstance3D.new()
			var bm := CylinderMesh.new()
			bm.top_radius = 0.32; bm.bottom_radius = 0.36; bm.height = 0.88
			barrel.mesh = bm
			barrel.position = Vector3(ex, ey + 0.44, rz + 4.0)
			barrel.material_override = fc_mat
			parent.add_child(barrel)


static func _add_stall_goods(stall: Node3D, theme_idx: int, goods_col: Color, rng: RandomNumberGenerator) -> void:
	# G10: shaped goods per theme instead of flat coloured slabs.
	var gm := MeshFactory.make_mat(goods_col, 0.68, 0.0, "cloth", true)
	var gm2 := MeshFactory.make_mat(goods_col.lightened(0.18), 0.68, 0.0, "cloth", true)
	var kind := theme_idx % 5
	for g in range(4):
		var gx := -1.5 + float(g) * 1.0
		if kind == 0: # spheres pile (fruit / coconut / flowers)
			for k in range(3):
				var sp := MeshInstance3D.new()
				var sm := SphereMesh.new(); sm.radius = 0.16; sm.height = 0.30
				sp.mesh = sm
				sp.position = Vector3(gx + (float(k) - 1.0) * 0.20, 1.02 + (0.14 if k == 1 else 0.0), 0.35)
				sp.material_override = gm if k % 2 == 0 else gm2
				sp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				stall.add_child(sp)
		elif kind == 1: # sacks (rice / grain / flour)
			var sack := MeshInstance3D.new()
			var skm := SphereMesh.new(); skm.radius = 0.30; skm.height = 0.55
			sack.mesh = skm
			sack.position = Vector3(gx, 1.12, 0.35)
			sack.scale = Vector3(1.0, 0.82, 1.0)
			sack.material_override = gm
			sack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			stall.add_child(sack)
		elif kind == 2: # crates / boxes (tools / books / cloth)
			var cr := _add_box_part(stall, Vector3(gx, 1.08, 0.35), Vector3(0.58, 0.36, 0.58), gm, false)
			cr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var cr2 := _add_box_part(stall, Vector3(gx, 1.32, 0.35), Vector3(0.42, 0.14, 0.42), gm2, false)
			cr2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif kind == 3: # spice / sweets cones
			var cone := MeshInstance3D.new()
			cone.mesh = MeshFactory.create_cone_roof(0.30, 0.34, 10, 0.0)
			cone.position = Vector3(gx, 0.92, 0.35)
			cone.material_override = gm
			cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			stall.add_child(cone)
		else: # elongated goods (fish / bread / meat cuts)
			var el := MeshInstance3D.new()
			var em := SphereMesh.new(); em.radius = 0.15; em.height = 0.28
			el.mesh = em
			el.position = Vector3(gx, 1.00, 0.35)
			el.scale = Vector3(1.9, 0.55, 0.7)
			el.rotation.y = rng.randf_range(-0.3, 0.3)
			el.material_override = gm
			el.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			stall.add_child(el)


static func _build_warehouse_depot(parent: Node3D, data: WorldTerrainData) -> void:
	var mat_steel := MeshFactory.make_mat(Color(0.42, 0.45, 0.48), 0.48, 0.65, "metal")
	var mat_roof := MeshFactory.make_mat(Color(0.30, 0.33, 0.36), 0.52, 0.55, "metal")

	# Two large enterable Warehouse Halls
	for w_pos in [Vector3(-122.0, 0.0, -182.0), Vector3(-118.0, 0.0, -225.0)]:
		var wy := data.get_height(w_pos.x, w_pos.z)
		var wh := Node3D.new()
		wh.position = Vector3(w_pos.x, wy, w_pos.z)
		parent.add_child(wh)
		_add_box_part(wh, Vector3(0.0, 0.1, 0.0), Vector3(24.0, 0.25, 14.0), MeshFactory.make_mat(Color(0.36, 0.36, 0.36), 0.85))
		_add_box_part(wh, Vector3(-11.8, 3.5, 0.0), Vector3(0.4, 7.0, 14.0), mat_steel)
		_add_box_part(wh, Vector3(0.0, 3.5, -6.8), Vector3(24.0, 7.0, 0.4), mat_steel)
		_add_box_part(wh, Vector3(0.0, 3.5, 6.8), Vector3(24.0, 7.0, 0.4), mat_steel)
		_add_box_part(wh, Vector3(0.0, 7.1, 0.0), Vector3(24.6, 0.4, 14.6), mat_roof)

	# Shipping Containers
	var cont_specs := [
		[Vector3(-76.0, 0.0, -172.0), 0.0, Color(0.58, 0.22, 0.18)],
		[Vector3(-76.0, 0.0, -182.0), 0.0, Color(0.18, 0.30, 0.48)],
		[Vector3(-76.0, 3.1, -177.0), 12.0, Color(0.28, 0.42, 0.26)],
		[Vector3(-82.0, 0.0, -218.0), 90.0, Color(0.64, 0.46, 0.18)],
		[Vector3(-64.0, 0.0, -234.0), 15.0, Color(0.22, 0.32, 0.45)],
	]
	for cs in cont_specs:
		var p: Vector3 = cs[0]
		var cy := data.get_height(p.x, p.z)
		var cmat := MeshFactory.make_mat(cs[2], 0.55, 0.55, "metal")
		_add_box_part(parent, Vector3(p.x, cy + p.y + 1.55, p.z), Vector3(7.2, 3.1, 2.8), cmat, true, Vector3(0.0, cs[1], 0.0))

	# High-Value Salvage Crates + Quest Radio Transceiver inside North Warehouse
	_add_loot_crate(parent, data, Vector3(-118.0, 0.0, -225.0), "Warehouse Communications Locker", [
		{"id": "radio_part", "count": 1},
		{"id": "iron_axe", "count": 1},
		{"id": "scrap_metal", "count": 4},
	])
	_add_loot_crate(parent, data, Vector3(-124.0, 0.0, -182.0), "Hardware Supply Crate", [
		{"id": "scrap_metal", "count": 4},
		{"id": "nails", "count": 8},
		{"id": "canned_food", "count": 2},
		{"id": "bandage", "count": 2},
	])
	_add_loot_crate(parent, data, Vector3(-72.0, 0.0, -192.0), "Depot Tool Chest", [
		{"id": "flashlight", "count": 1},
		{"id": "scrap_metal", "count": 3},
		{"id": "nails", "count": 6},
	])


static func _build_farm_structures(parent: Node3D, data: WorldTerrainData) -> void:
	_build_rural_house(parent, data, Vector3(265.0, 0.0, -110.0), deg_to_rad(-110.0), Vector3(13.0, 5.2, 10.0), Color(0.58, 0.24, 0.20), Color(0.36, 0.34, 0.32), false, false)
	# Player farm plots (v1.0 farming loop): Eastern Terraces + two by the village well.
	for spot in [Vector2(248.0, -96.0), Vector2(251.0, -96.0), Vector2(254.0, -96.0), Vector2(248.0, -92.5), Vector2(251.0, -92.5), Vector2(254.0, -92.5), Vector2(24.0, 418.0), Vector2(27.0, 418.0)]:
		if data.is_water_at(spot.x, spot.y):
			continue
		var plot := WorldInteractable.new()
		plot.position = Vector3(spot.x, data.get_height(spot.x, spot.y), spot.y)
		plot.setup_farm_plot()
		parent.add_child(plot)
	var sy := data.get_height(282.0, -120.0)
	var silo := MeshInstance3D.new()
	var sc := CylinderMesh.new()
	sc.top_radius = 2.8
	sc.bottom_radius = 2.8
	sc.height = 10.5
	silo.mesh = sc
	silo.position = Vector3(282.0, sy + 5.25, -120.0)
	silo.material_override = MeshFactory.make_mat(Color(0.62, 0.64, 0.66), 0.45, 0.7, "metal")
	parent.add_child(silo)


# ---------------------------------------------------------------------------
# Village dressing: signage, lamps, crops, market clutter, yards and pond life
# ---------------------------------------------------------------------------

static func _build_village_dressing(parent: Node3D, data: WorldTerrainData) -> void:
	_build_signboards(parent, data)
	_build_roadside_lamps(parent, data)
	_build_paddy_crops(parent, data)
	_build_market_dressing(parent, data)
	_build_home_stead_dressing(parent, data)
	_build_pond_dressing(parent, data)
	_build_village_greenery(parent, data)
	_build_roadside_detail(parent, data)
	_build_village_infill(parent, data)
	_spawn_ambient_animals(parent, data)


static func _build_signboards(parent: Node3D, data: WorldTerrainData) -> void:
	_add_signboard(parent, data, Vector3(7.5, 0.0, 433.0), 0.0, "NENTO VILLAGE", "RIVER VALLEY")
	_add_signboard(parent, data, Vector3(-16.0, 0.0, 394.0), deg_to_rad(90.0), "RAHIM'S TEA", "SINCE 1987", 0.82)
	_add_signboard(parent, data, Vector3(61.0, 0.0, -50.0), deg_to_rad(-90.0), "VALLEY BAZAAR", "FRESH PRODUCE DAILY")
	_add_signboard(parent, data, Vector3(110.0, 0.0, 248.0), deg_to_rad(-28.0), "KHAN POND", "FISHING & REST")


static func _add_signboard(parent: Node3D, data: WorldTerrainData, pos: Vector3, rot_y: float, title: String, subtitle: String, scale_f: float = 1.0) -> void:
	var y := data.get_height(pos.x, pos.z)
	var root := Node3D.new()
	root.position = Vector3(pos.x, y, pos.z)
	root.rotation.y = rot_y
	root.scale = Vector3.ONE * scale_f
	parent.add_child(root)

	var mat_post := MeshFactory.make_mat(Color(0.38, 0.26, 0.15), 0.88, 0.0, "wood")
	var mat_board := MeshFactory.make_mat(Color(0.72, 0.58, 0.37), 0.82, 0.0, "wood")
	var mat_cap := MeshFactory.make_mat(Color(0.48, 0.35, 0.21), 0.84, 0.0, "wood")

	for sx in [-1.55, 1.55]:
		_add_box_part(root, Vector3(sx, 1.0, 0.0), Vector3(0.14, 2.0, 0.14), mat_post, false)
	_add_box_part(root, Vector3(0.0, 1.62, 0.0), Vector3(3.4, 1.02, 0.14), mat_board, false)
	_add_box_part(root, Vector3(0.0, 2.20, 0.0), Vector3(3.62, 0.10, 0.52), mat_cap, false, Vector3(-9.0, 0.0, 0.0))
	for sx in [-1.35, 1.35]:
		_add_box_part(root, Vector3(sx, 1.62, 0.0), Vector3(0.07, 1.0, 0.17), mat_cap, false)

	var label := Label3D.new()
	label.text = title
	label.font_size = 64
	label.pixel_size = 0.0044
	label.modulate = Color(0.22, 0.13, 0.06)
	label.outline_size = 0
	label.double_sided = false
	label.position = Vector3(0.0, 1.74, 0.081)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(label)

	var sub := Label3D.new()
	sub.text = subtitle
	sub.font_size = 26
	sub.pixel_size = 0.0044
	sub.modulate = Color(0.34, 0.23, 0.12)
	sub.outline_size = 0
	sub.double_sided = false
	sub.position = Vector3(0.0, 1.43, 0.081)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	root.add_child(sub)


static func _build_roadside_lamps(parent: Node3D, data: WorldTerrainData) -> void:
	var spots := [
		Vector2(9.0, 424.0), Vector2(-9.0, 392.0), Vector2(9.0, 356.0),
		Vector2(-9.0, 320.0), Vector2(9.0, 284.0), Vector2(-9.0, 248.0),
		Vector2(10.0, 210.0), Vector2(-10.0, 172.0), Vector2(-118.0, 46.0),
		Vector2(64.0, -62.0), Vector2(104.0, -62.0), Vector2(132.0, -84.0),
	]
	for s in spots:
		_add_lamp(parent, data, s)


static func _add_lamp(parent: Node3D, data: WorldTerrainData, spot: Vector2) -> void:
	var y := data.get_height(spot.x, spot.y)
	var root := Node3D.new()
	root.position = Vector3(spot.x, y, spot.y)
	parent.add_child(root)

	var mat_iron := MeshFactory.make_mat(Color(0.13, 0.14, 0.15), 0.5, 0.55, "metal")
	var mat_glow := MeshFactory.make_mat(Color(1.0, 0.78, 0.45), 0.25, 0.0, "", false, false)
	mat_glow.emission_enabled = true
	mat_glow.emission = Color(1.0, 0.70, 0.34)
	mat_glow.emission_energy_multiplier = 2.4

	var pole := MeshInstance3D.new()
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.05
	pole_mesh.bottom_radius = 0.085
	pole_mesh.height = 3.0
	pole.mesh = pole_mesh
	pole.position = Vector3(0.0, 1.5, 0.0)
	pole.material_override = mat_iron
	root.add_child(pole)

	var base := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.16
	base_mesh.bottom_radius = 0.20
	base_mesh.height = 0.22
	base.mesh = base_mesh
	base.position = Vector3(0.0, 0.11, 0.0)
	base.material_override = mat_iron
	root.add_child(base)

	_add_box_part(root, Vector3(0.0, 2.98, 0.0), Vector3(0.10, 0.10, 0.55), mat_iron, false)
	var lantern := _add_box_part(root, Vector3(0.0, 2.78, -0.20), Vector3(0.26, 0.34, 0.26), mat_glow, false)
	lantern.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_box_part(root, Vector3(0.0, 3.00, -0.20), Vector3(0.34, 0.06, 0.34), mat_iron, false)
	_add_box_part(root, Vector3(0.0, 2.58, -0.20), Vector3(0.30, 0.05, 0.30), mat_iron, false)
	var roof := MeshInstance3D.new()
	roof.mesh = MeshFactory.create_cone_roof(0.24, 0.18, 4, 0.04)
	roof.position = Vector3(0.0, 3.07, -0.20)
	roof.material_override = mat_iron
	root.add_child(roof)

	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 2.76, -0.20)
	light.light_color = Color(1.0, 0.72, 0.38)
	light.light_energy = 1.35
	light.omni_range = 12.0
	light.omni_attenuation = 1.2
	root.add_child(light)


static func _build_paddy_crops(parent: Node3D, data: WorldTerrainData) -> void:
	var regions := [
		Rect2(-205.0, 345.0, 100.0, 115.0),
		Rect2(120.0, 285.0, 120.0, 125.0),
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 77123

	var clump := PrismMesh.new()
	clump.size = Vector3(0.50, 0.92, 0.46)
	var mat_crop := StandardMaterial3D.new()
	mat_crop.albedo_color = Color(0.34, 0.52, 0.17)
	mat_crop.roughness = 0.92
	mat_crop.vertex_color_use_as_albedo = true

	for rect: Rect2 in regions:
		var transforms: Array[Transform3D] = []
		var colors: Array[Color] = []
		var bund_zs: Array[float] = []
		var bund_xs: Array[float] = []
		for i in range(4):
			bund_zs.append(rect.position.y + float(i) * (rect.size.y / 3.0))
		for i in range(3):
			bund_xs.append(rect.position.x + rect.size.x * float(i + 1) / 4.0)

		var nx := int((rect.size.x - 3.0) / 2.6)
		var nz := int((rect.size.y - 3.0) / 2.6)
		for iz in range(nz):
			for ix in range(nx):
				var px := rect.position.x + 1.8 + float(ix) * 2.6 + rng.randf_range(-0.75, 0.75)
				var pz := rect.position.y + 1.8 + float(iz) * 2.6 + rng.randf_range(-0.75, 0.75)
				var near_bund := false
				for bz in bund_zs:
					if absf(pz - bz) < 1.25:
						near_bund = true
						break
				if not near_bund:
					for bx in bund_xs:
						if absf(px - bx) < 1.25:
							near_bund = true
							break
				if near_bund:
					continue
				var py := data.get_height(px, pz)
				var sc := rng.randf_range(0.78, 1.24)
				var rot := rng.randf() * TAU
				var basis := Basis(Vector3.UP, rot).scaled(Vector3(sc, sc, sc))
				transforms.append(Transform3D(basis, Vector3(px, py + 0.44 * sc, pz)))
				var tint := rng.randf_range(0.86, 1.10)
				colors.append(Color(0.34 * tint, 0.54 * tint, 0.17 * tint))

		if transforms.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = clump
		mm.instance_count = transforms.size()
		for i in range(transforms.size()):
			mm.set_instance_transform(i, transforms[i])
			mm.set_instance_color(i, colors[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = mat_crop
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.custom_aabb = AABB(
			Vector3(rect.position.x - 5.0, 0.0, rect.position.y - 5.0),
			Vector3(rect.size.x + 10.0, 30.0, rect.size.y + 10.0)
		)
		parent.add_child(mmi)


static func _build_market_dressing(parent: Node3D, data: WorldTerrainData) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 55119
	var mat_basket := MeshFactory.make_mat(Color(0.63, 0.46, 0.24), 0.94, 0.0, "wood")
	var mat_sack := MeshFactory.make_mat(Color(0.72, 0.63, 0.45), 0.95, 0.0, "cloth")
	var fruit_cols := [
		Color(0.88, 0.52, 0.12), Color(0.78, 0.18, 0.15),
		Color(0.55, 0.70, 0.18), Color(0.86, 0.74, 0.16),
	]

	for row in range(3):
		for col in range(5):
			var mx := 68.0 + float(col) * 14.0
			var mz := -52.0 + float(row) * 18.0
			if (row * 5 + col) % 3 == 2:
				continue
			var my := data.get_height(mx, mz)
			var fruit_col: Color = fruit_cols[(row + col) % fruit_cols.size()]
			for b in range(2):
				var bx := mx - 1.0 + float(b) * 1.7
				var bz := mz - 0.35 + float(b) * 0.7
				var basket := MeshInstance3D.new()
				var bm := CylinderMesh.new()
				bm.top_radius = 0.28
				bm.bottom_radius = 0.22
				bm.height = 0.18
				basket.mesh = bm
				basket.position = Vector3(bx, my + 0.99, bz)
				basket.material_override = mat_basket
				parent.add_child(basket)
				var rim := MeshInstance3D.new()
				var rm := TorusMesh.new()
				rm.inner_radius = 0.255
				rm.outer_radius = 0.30
				rim.mesh = rm
				rim.position = Vector3(bx, my + 1.08, bz)
				rim.material_override = mat_basket
				parent.add_child(rim)
				for f in range(4):
					var fruit := MeshInstance3D.new()
					var fm := SphereMesh.new()
					fm.radius = 0.072
					fm.height = 0.14
					fruit.mesh = fm
					var ang := float(f) * 1.6 + float(b)
					fruit.position = Vector3(
						bx + cos(ang) * 0.11,
						my + 1.12 + (0.035 if f % 2 == 0 else 0.0),
						bz + sin(ang) * 0.11
					)
					fruit.material_override = MeshFactory.make_mat(fruit_col, 0.55)
					parent.add_child(fruit)

			if (row + col) % 2 == 0:
				var sx := mx + 2.75
				var sz := mz + 1.55
				var sy := data.get_height(sx, sz)
				var sack := MeshInstance3D.new()
				var sm := CylinderMesh.new()
				sm.top_radius = 0.20
				sm.bottom_radius = 0.30
				sm.height = 0.62
				sack.mesh = sm
				sack.position = Vector3(sx, sy + 0.31, sz)
				sack.material_override = mat_sack
				parent.add_child(sack)
				var tie := MeshInstance3D.new()
				var tm := SphereMesh.new()
				tm.radius = 0.12
				tm.height = 0.16
				tie.mesh = tm
				tie.position = Vector3(sx, sy + 0.66, sz)
				tie.material_override = mat_sack
				parent.add_child(tie)

	# G9 fix: bunting as short sagging segments BETWEEN stall rows/stalls,
	# anchored at stall canopy height — no single 64 m floating bar.
	var bunting_cols := [
		Color(0.80, 0.20, 0.18), Color(0.88, 0.68, 0.16),
		Color(0.18, 0.46, 0.55), Color(0.82, 0.80, 0.72),
	]
	var flag_mesh := PrismMesh.new()
	flag_mesh.size = Vector3(0.26, 0.34, 0.02)
	var string_mat := MeshFactory.make_mat(Color(0.30, 0.24, 0.15), 0.9)
	for row in range(3):
		var line_z := -52.0 + float(row) * 18.0 + 1.6
		for seg in range(4):
			var ax := 68.0 + float(seg) * 14.0
			var bx := ax + 14.0
			var ay := data.get_height(ax, line_z) + 2.95
			var by := data.get_height(bx, line_z) + 2.95
			# 3 sub-segments following a sag curve (mid ~0.38 m lower).
			var prev := Vector3(ax, ay, line_z)
			for sub in range(1, 4):
				var t := float(sub) / 3.0
				var sag := sin(t * PI) * 0.38
				var cur := Vector3(lerpf(ax, bx, t), lerpf(ay, by, t) - sag, line_z)
				var midp := (prev + cur) * 0.5
				var seglen := prev.distance_to(cur)
				var strp := _add_box_part(parent, midp, Vector3(seglen, 0.022, 0.022), string_mat, false)
				strp.rotation_degrees = Vector3(0.0, 0.0, rad_to_deg(atan2(cur.y - prev.y, cur.x - prev.x)))
				prev = cur
			for f in range(6):
				var ft := (float(f) + 0.5) / 6.0
				var fx := lerpf(ax, bx, ft)
				var fy := lerpf(ay, by, ft) - sin(ft * PI) * 0.38
				var flag := MeshInstance3D.new()
				flag.mesh = flag_mesh
				flag.position = Vector3(fx, fy - 0.19, line_z)
				flag.rotation_degrees = Vector3(0.0, 0.0, 180.0)
				flag.material_override = MeshFactory.make_mat(bunting_cols[(f + row + seg) % bunting_cols.size()], 0.86, 0.0, "cloth", true)
				flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				parent.add_child(flag)

	# A loaded handcart parked at the market edge.
	var cart := Node3D.new()
	var cx := 60.5
	var cz := -38.0
	var cy := data.get_height(cx, cz)
	cart.position = Vector3(cx, cy, cz)
	cart.rotation.y = deg_to_rad(18.0)
	parent.add_child(cart)
	var mat_cart := MeshFactory.make_mat(Color(0.45, 0.31, 0.18), 0.86, 0.0, "wood")
	var mat_wheel := MeshFactory.make_mat(Color(0.30, 0.21, 0.13), 0.9, 0.0, "wood")
	_add_box_part(cart, Vector3(0.0, 0.92, 0.0), Vector3(2.9, 0.18, 1.5), mat_cart, false)
	_add_box_part(cart, Vector3(0.0, 1.24, 0.72), Vector3(2.9, 0.55, 0.10), mat_cart, false)
	_add_box_part(cart, Vector3(0.0, 1.24, -0.72), Vector3(2.9, 0.55, 0.10), mat_cart, false)
	_add_box_part(cart, Vector3(-1.42, 1.24, 0.0), Vector3(0.10, 0.55, 1.45), mat_cart, false)
	_add_box_part(cart, Vector3(1.42, 1.24, 0.0), Vector3(0.10, 0.55, 1.45), mat_cart, false)
	for wz in [-0.78, 0.78]:
		var wheel := MeshInstance3D.new()
		var wm := CylinderMesh.new()
		wm.top_radius = 0.56
		wm.bottom_radius = 0.56
		wm.height = 0.12
		wheel.mesh = wm
		wheel.position = Vector3(-0.45, 0.56, wz)
		wheel.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		wheel.material_override = mat_wheel
		cart.add_child(wheel)
	for hz in [-0.55, 0.55]:
		_add_box_part(cart, Vector3(1.95, 0.78, hz), Vector3(1.1, 0.09, 0.09), mat_cart, false, Vector3(0.0, 0.0, -9.0))
	_add_box_part(cart, Vector3(-0.55, 1.12, 0.1), Vector3(0.9, 0.55, 0.8), mat_sack, false, Vector3(0.0, 12.0, 0.0))
	_add_box_part(cart, Vector3(0.45, 1.12, -0.2), Vector3(0.75, 0.48, 0.7), MeshFactory.make_mat(Color(0.55, 0.39, 0.22), 0.9, 0.0, "wood"), false, Vector3(0.0, -14.0, 0.0))

	_add_market_clutter(parent, data)


static func _add_market_clutter(parent: Node3D, data: WorldTerrainData) -> void:
	var mat_barrel := MeshFactory.make_mat(Color(0.47, 0.33, 0.19), 0.88, 0.0, "wood")
	var mat_band := MeshFactory.make_mat(Color(0.28, 0.28, 0.26), 0.55, 0.6, "metal")
	var mat_rope := MeshFactory.make_mat(Color(0.66, 0.55, 0.34), 0.96)
	var mat_water := MeshFactory.make_mat(Color(0.25, 0.45, 0.47), 0.16, 0.1)
	var mat_crate := MeshFactory.make_mat(Color(0.55, 0.40, 0.23), 0.88, 0.0, "wood")

	for bp in [Vector2(58.4, -8.4), Vector2(60.6, -7.0), Vector2(131.2, -5.8), Vector2(59.2, -28.0), Vector2(130.5, -30.0), Vector2(61.0, -48.0)]:
		var by := data.get_height(bp.x, bp.y)
		var barrel := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.34
		bm.bottom_radius = 0.38
		bm.height = 0.92
		barrel.mesh = bm
		barrel.position = Vector3(bp.x, by + 0.46, bp.y)
		barrel.material_override = mat_barrel
		parent.add_child(barrel)
		for band_y in [0.20, 0.52, 0.78]:
			var band := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.345
			tm.outer_radius = 0.395
			band.mesh = tm
			band.position = Vector3(bp.x, by + band_y, bp.y)
			band.material_override = mat_band
			parent.add_child(band)
		var lid := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.32
		lm.bottom_radius = 0.32
		lm.height = 0.045
		lid.mesh = lm
		lid.position = Vector3(bp.x, by + 0.94, bp.y)
		lid.material_override = mat_barrel
		parent.add_child(lid)

	# Stacked crates at the east mouth of the plaza.
	for cs in [
		[Vector3(132.0, 0.45, -9.4), Vector3(1.1, 0.9, 1.1), 0.0],
		[Vector3(130.7, 0.38, -11.1), Vector3(0.9, 0.76, 0.9), 14.0],
		[Vector3(132.1, 1.30, -9.6), Vector3(0.8, 0.72, 0.8), -9.0],
		[Vector3(57.5, 0.40, -34.0), Vector3(0.95, 0.8, 0.95), 8.0],
		[Vector3(58.6, 0.35, -35.6), Vector3(0.8, 0.7, 0.8), -12.0],
		[Vector3(131.5, 0.40, -48.0), Vector3(0.95, 0.8, 0.95), 5.0],
	]:
		var cp: Vector3 = cs[0]
		var csz: Vector3 = cs[1]
		var crot: float = cs[2]
		_add_box_part(parent, Vector3(cp.x, data.get_height(cp.x, cp.z) + cp.y, cp.z), csz, mat_crate, true, Vector3(0.0, crot, 0.0))

	# Clay pots and rope coils: the untidy edges that make a market feel used.
	for pp in [Vector2(56.6, -24.0), Vector2(56.2, -50.5), Vector2(128.2, -22.4), Vector2(57.0, -38.0), Vector2(129.0, -44.0), Vector2(75.0, -60.5)]:
		var py := data.get_height(pp.x, pp.y)
		for i in range(4):
			var pot := MeshInstance3D.new()
			var pm := SphereMesh.new()
			pm.radius = 0.16 + float(i) * 0.025
			pm.height = pm.radius * 2.1
			pot.mesh = pm
			pot.position = Vector3(pp.x + float(i % 2) * 0.36, py + pm.radius * 0.9, pp.y + float(i / 2) * 0.34)
			pot.scale = Vector3(1.0, 0.85, 1.0)
			pot.material_override = MeshFactory.make_mat(Color(0.66, 0.43, 0.28).lightened(float(i) * 0.03), 0.88, 0.0, "stone")
			parent.add_child(pot)
	for rp in [Vector2(64.4, -6.6), Vector2(126.8, -57.4), Vector2(90.0, -60.8), Vector2(105.0, -4.0)]:
		var ry := data.get_height(rp.x, rp.y)
		for i in range(2):
			var coil := MeshInstance3D.new()
			var tm := TorusMesh.new()
			tm.inner_radius = 0.24 - float(i) * 0.07
			tm.outer_radius = 0.34 - float(i) * 0.07
			coil.mesh = tm
			coil.position = Vector3(rp.x, ry + 0.05 + float(i) * 0.055, rp.y)
			coil.rotation.y = float(i) * 0.8
			coil.material_override = mat_rope
			parent.add_child(coil)

	# A stone water trough at the west edge.
	var tx := 58.0
	var tz := -58.0
	var ty := data.get_height(tx, tz)
	_add_box_part(parent, Vector3(tx, ty + 0.28, tz), Vector3(2.6, 0.56, 0.9), MeshFactory.make_mat(Color(0.48, 0.45, 0.39), 0.94, 0.0, "stone"), true)
	_add_box_part(parent, Vector3(tx, ty + 0.50, tz), Vector3(2.34, 0.07, 0.68), mat_water, false)


static func _build_home_stead_dressing(parent: Node3D, data: WorldTerrainData) -> void:
	var mat_fence := MeshFactory.make_mat(Color(0.42, 0.29, 0.17), 0.88, 0.0, "wood")

	# Kitchen garden fence with a gate facing the house.
	_add_fence_line(parent, data, Vector2(34.0, 394.0), Vector2(50.0, 394.0), mat_fence)
	_add_fence_line(parent, data, Vector2(50.0, 394.0), Vector2(50.0, 414.0), mat_fence)
	_add_fence_line(parent, data, Vector2(34.0, 414.0), Vector2(50.0, 414.0), mat_fence)
	_add_fence_line(parent, data, Vector2(34.0, 394.0), Vector2(34.0, 401.0), mat_fence)
	_add_fence_line(parent, data, Vector2(34.0, 407.0), Vector2(34.0, 414.0), mat_fence)

	_add_garden_bed(parent, data, 38.7, 398.8)
	_add_garden_bed(parent, data, 45.1, 398.8)
	_add_garden_bed(parent, data, 38.7, 405.2)
	_add_garden_bed(parent, data, 45.1, 405.2)

	_add_laundry_line(parent, data, Vector2(36.2, 411.6), Vector2(47.4, 411.6))
	_add_firewood_stack(parent, data, Vector2(13.4, 398.2))
	_add_pot_cluster(parent, data, Vector2(32.6, 402.2))
	_add_pot_cluster(parent, data, Vector2(3.2, 307.0))
	_add_pot_cluster(parent, data, Vector2(-20.8, 385.2))

	# Yard kit extended to ALL 16 village houses (was House 5 only): each yard
	# gets a rotating subset of fence / garden / firewood / laundry / pots,
	# offset to the side yard so it never blocks doors or the road (x in -7..7).
	var yard_houses := [
		Vector2(-56.0, 326.0), Vector2(64.0, 294.0), Vector2(-68.0, 236.0), Vector2(82.0, 418.0),
		Vector2(-82.0, 408.0), Vector2(108.0, 458.0), Vector2(-122.0, 455.0), Vector2(-148.0, 238.0),
		Vector2(96.0, 192.0), Vector2(-38.0, 452.0), Vector2(46.0, 428.0), Vector2(-52.0, 300.0),
		Vector2(58.0, 268.0), Vector2(30.0, 505.0), Vector2(-24.0, 520.0),
	]
	for hi in range(yard_houses.size()):
		var hp: Vector2 = yard_houses[hi]
		var side := 1.0 if hi % 2 == 0 else -1.0
		var anchor := Vector2(hp.x + side * 8.5, hp.y + 5.5)
		if data.is_water_at(anchor.x, anchor.y):
			continue
		match hi % 5:
			0:
				_add_fence_line(parent, data, anchor + Vector2(-3.0, 0.0), anchor + Vector2(3.0, 0.0), mat_fence)
				_add_pot_cluster(parent, data, anchor + Vector2(0.0, 1.2))
			1:
				_add_garden_bed(parent, data, anchor.x, anchor.y)
				_add_firewood_stack(parent, data, anchor + Vector2(-2.2, 1.0))
			2:
				_add_laundry_line(parent, data, anchor + Vector2(-2.6, 0.0), anchor + Vector2(2.6, 0.0))
				_add_pot_cluster(parent, data, anchor + Vector2(1.8, 1.0))
			3:
				_add_firewood_stack(parent, data, anchor)
				_add_garden_bed(parent, data, anchor.x - 2.0, anchor.y + 1.5)
			4:
				_add_pot_cluster(parent, data, anchor)
				_add_fence_line(parent, data, anchor + Vector2(0.0, -2.5), anchor + Vector2(0.0, 2.5), mat_fence)

	# A low mud oven and a couple of stools beside the starter house.
	var oven := Node3D.new()
	var ox := 34.6
	var oz := 418.0
	var oy := data.get_height(ox, oz)
	oven.position = Vector3(ox, oy, oz)
	parent.add_child(oven)
	var mat_mud := MeshFactory.make_mat(Color(0.48, 0.36, 0.24), 0.95, 0.0, "stone")
	var oven_body := MeshInstance3D.new()
	var ob := SphereMesh.new()
	ob.radius = 0.62
	ob.height = 0.72
	oven_body.mesh = ob
	oven_body.position = Vector3(0.0, 0.30, 0.0)
	oven_body.scale = Vector3(1.0, 0.7, 0.85)
	oven_body.material_override = mat_mud
	oven.add_child(oven_body)
	_add_box_part(oven, Vector3(0.0, 0.66, 0.0), Vector3(0.34, 0.26, 0.12), MeshFactory.make_mat(Color(0.15, 0.12, 0.09), 0.98), false)
	_add_box_part(oven, Vector3(0.0, 0.98, 0.0), Vector3(0.24, 0.42, 0.24), mat_mud, false)


static func _add_fence_line(parent: Node3D, data: WorldTerrainData, a: Vector2, b: Vector2, mat: Material) -> void:
	var total := a.distance_to(b)
	if total < 0.1:
		return
	var count := maxi(1, int(ceil(total / 2.1)))
	for i in range(count + 1):
		var p := a.lerp(b, float(i) / float(count))
		var py := data.get_height(p.x, p.y)
		_add_box_part(parent, Vector3(p.x, py + 0.56, p.y), Vector3(0.12, 1.12, 0.12), mat, false)
	for i in range(count):
		var pa := a.lerp(b, float(i) / float(count))
		var pb := a.lerp(b, float(i + 1) / float(count))
		var mid := (pa + pb) * 0.5
		var dir := pb - pa
		var py := data.get_height(mid.x, mid.y)
		var ry := rad_to_deg(atan2(-dir.y, dir.x))
		var length := dir.length()
		_add_box_part(parent, Vector3(mid.x, py + 0.44, mid.y), Vector3(length, 0.085, 0.07), mat, false, Vector3(0.0, ry, 0.0))
		_add_box_part(parent, Vector3(mid.x, py + 0.84, mid.y), Vector3(length, 0.085, 0.07), mat, false, Vector3(0.0, ry, 0.0))


static func _add_garden_bed(parent: Node3D, data: WorldTerrainData, cx: float, cz: float) -> void:
	var y := data.get_height(cx, cz)
	var mat_border := MeshFactory.make_mat(Color(0.44, 0.31, 0.18), 0.9, 0.0, "wood")
	var mat_soil := MeshFactory.make_mat(Color(0.24, 0.18, 0.11), 0.98)
	_add_box_part(parent, Vector3(cx, y + 0.11, cz), Vector3(2.85, 0.22, 1.12), mat_border, false)
	_add_box_part(parent, Vector3(cx, y + 0.235, cz), Vector3(2.62, 0.05, 0.92), mat_soil, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(cx * 97.0 + cz * 31.0)
	for ix in range(4):
		for iz in range(2):
			var px := cx - 0.98 + float(ix) * 0.65 + rng.randf_range(-0.06, 0.06)
			var pz := cz - 0.23 + float(iz) * 0.46 + rng.randf_range(-0.04, 0.04)
			var leaf := MeshInstance3D.new()
			var lm := SphereMesh.new()
			lm.radius = rng.randf_range(0.13, 0.17)
			lm.height = lm.radius * 1.7
			leaf.mesh = lm
			leaf.position = Vector3(px, y + 0.36, pz)
			leaf.scale = Vector3(1.0, 0.78, 1.0)
			leaf.material_override = MeshFactory.make_mat(Color(0.26, 0.47 + rng.randf_range(-0.05, 0.06), 0.16), 0.9)
			parent.add_child(leaf)


static func _add_laundry_line(parent: Node3D, data: WorldTerrainData, a: Vector2, b: Vector2) -> void:
	var total := a.distance_to(b)
	if total < 0.5:
		return
	var y := data.get_height((a.x + b.x) * 0.5, (a.y + b.y) * 0.5)
	var root := Node3D.new()
	root.position = Vector3(a.x, y, a.y)
	root.rotation.y = atan2(-(b.y - a.y), b.x - a.x)
	parent.add_child(root)

	var mat_post := MeshFactory.make_mat(Color(0.40, 0.28, 0.16), 0.9, 0.0, "wood")
	_add_box_part(root, Vector3(0.0, 1.12, 0.0), Vector3(0.10, 2.24, 0.10), mat_post, false)
	_add_box_part(root, Vector3(total, 1.12, 0.0), Vector3(0.10, 2.24, 0.10), mat_post, false)
	_add_box_part(root, Vector3(total * 0.5, 2.17, 0.0), Vector3(total, 0.028, 0.028), MeshFactory.make_mat(Color(0.62, 0.58, 0.48), 0.9), false)

	var cloth_cols := [
		Color(0.88, 0.86, 0.78), Color(0.24, 0.36, 0.58),
		Color(0.78, 0.44, 0.18), Color(0.62, 0.20, 0.22),
	]
	var count := 4
	for i in range(count):
		var t := (float(i) + 1.0) / float(count + 1)
		var mat_cloth := MeshFactory.make_mat(cloth_cols[i % cloth_cols.size()], 0.92, 0.0, "cloth", true)
		_add_box_part(root, Vector3(total * t, 1.66, 0.0), Vector3(0.62, 0.88, 0.025), mat_cloth, false, Vector3(0.0, 0.0, -2.0 + float(i) * 1.4))


static func _add_firewood_stack(parent: Node3D, data: WorldTerrainData, spot: Vector2) -> void:
	var y := data.get_height(spot.x, spot.y)
	var root := Node3D.new()
	root.position = Vector3(spot.x, y, spot.y)
	parent.add_child(root)
	var mat_log := MeshFactory.make_mat(Color(0.38, 0.27, 0.16), 0.92, 0.0, "wood")
	var mat_cut := MeshFactory.make_mat(Color(0.62, 0.48, 0.30), 0.9, 0.0, "wood")
	for row in range(3):
		var count := 3 - row
		for i in range(count):
			var log := MeshInstance3D.new()
			var lm := CylinderMesh.new()
			lm.top_radius = 0.072
			lm.bottom_radius = 0.072
			lm.height = 0.92
			log.mesh = lm
			log.position = Vector3(0.0, 0.075 + float(row) * 0.135, (float(i) - float(count - 1) * 0.5) * 0.155)
			log.rotation_degrees = Vector3(0.0, 0.0, 90.0)
			log.material_override = mat_log
			root.add_child(log)
			if i % 2 == 0:
				for ex in [-0.465, 0.465]:
					var end := MeshInstance3D.new()
					var em := CylinderMesh.new()
					em.top_radius = 0.062
					em.bottom_radius = 0.062
					em.height = 0.01
					end.mesh = em
					end.position = log.position + Vector3(ex, 0.0, 0.0)
					end.rotation_degrees = Vector3(0.0, 0.0, 90.0)
					end.material_override = mat_cut
					root.add_child(end)


static func _add_pot_cluster(parent: Node3D, data: WorldTerrainData, spot: Vector2) -> void:
	var sizes := [0.30, 0.23, 0.18]
	var cols := [
		Color(0.60, 0.33, 0.21), Color(0.52, 0.31, 0.22),
		Color(0.68, 0.42, 0.26),
	]
	for i in range(3):
		var ang := float(i) * 2.2 + 0.4
		var px := spot.x + cos(ang) * 0.46
		var pz := spot.y + sin(ang) * 0.40
		var py := data.get_height(px, pz)
		var size: float = sizes[i]
		var mat := MeshFactory.make_mat(cols[i], 0.86, 0.0, "stone")
		var body := MeshInstance3D.new()
		var bm := SphereMesh.new()
		bm.radius = size
		bm.height = size * 1.55
		body.mesh = bm
		body.position = Vector3(px, py + size * 0.78, pz)
		body.material_override = mat
		parent.add_child(body)
		var neck := MeshInstance3D.new()
		var nm := CylinderMesh.new()
		nm.top_radius = size * 0.58
		nm.bottom_radius = size * 0.44
		nm.height = size * 0.34
		neck.mesh = nm
		neck.position = Vector3(px, py + size * 1.58, pz)
		neck.material_override = mat
		parent.add_child(neck)
		var rim := MeshInstance3D.new()
		var rm := TorusMesh.new()
		rm.inner_radius = size * 0.52
		rm.outer_radius = size * 0.64
		rim.mesh = rm
		rim.position = Vector3(px, py + size * 1.75, pz)
		rim.material_override = mat
		parent.add_child(rim)


static func _build_pond_dressing(parent: Node3D, data: WorldTerrainData) -> void:
	# Fish drying rack on the western shore.
	var rack_x := 94.0
	var rack_z := 241.0
	var rack_y := data.get_height(rack_x, rack_z)
	var mat_wood := MeshFactory.make_mat(Color(0.44, 0.31, 0.18), 0.88, 0.0, "wood")
	for sx in [-2.0, 2.0]:
		for sz in [-0.35, 0.35]:
			var post := MeshInstance3D.new()
			var pm := CylinderMesh.new()
			pm.top_radius = 0.05
			pm.bottom_radius = 0.065
			pm.height = 2.2
			post.mesh = pm
			post.position = Vector3(rack_x + sx, rack_y + 1.1, rack_z + sz)
			post.material_override = mat_wood
			parent.add_child(post)
	for sy in [1.55, 2.05]:
		_add_box_part(parent, Vector3(rack_x, rack_y + sy, rack_z), Vector3(4.3, 0.06, 0.06), mat_wood, false)
	for i in range(6):
		var fx := rack_x - 1.55 + float(i) * 0.62
		var fish := MeshInstance3D.new()
		var fm := SphereMesh.new()
		fm.radius = 0.075
		fm.height = 0.30
		fish.mesh = fm
		fish.position = Vector3(fx, rack_y + 1.40, rack_z + 0.02)
		fish.scale = Vector3(0.55, 1.0, 1.5)
		fish.material_override = MeshFactory.make_mat(Color(0.52, 0.58, 0.58), 0.42, 0.25)
		parent.add_child(fish)
		var tail := MeshInstance3D.new()
		var tm := PrismMesh.new()
		tm.size = Vector3(0.07, 0.11, 0.02)
		tail.mesh = tm
		tail.position = Vector3(fx, rack_y + 1.27, rack_z + 0.02)
		tail.rotation_degrees = Vector3(0.0, 0.0, 180.0)
		tail.material_override = fish.material_override
		parent.add_child(tail)

	# Rowboat pulled up on the pond.
	var boat := Node3D.new()
	var bx := 108.0
	var bz := 238.0
	boat.position = Vector3(bx, WorldTerrainData.WATER_LEVEL - 0.02, bz) # hull draft sits in water despite wave displacement
	boat.rotation.y = deg_to_rad(24.0)
	parent.add_child(boat)
	var mat_hull := MeshFactory.make_mat(Color(0.46, 0.33, 0.20), 0.86, 0.0, "wood")
	var mat_light := MeshFactory.make_mat(Color(0.60, 0.46, 0.28), 0.84, 0.0, "wood")
	_add_box_part(boat, Vector3(0.0, 0.24, 0.0), Vector3(3.0, 0.26, 1.05), mat_hull, false)
	_add_box_part(boat, Vector3(0.0, 0.47, 0.50), Vector3(3.0, 0.36, 0.10), mat_light, false)
	_add_box_part(boat, Vector3(0.0, 0.47, -0.50), Vector3(3.0, 0.36, 0.10), mat_light, false)
	_add_box_part(boat, Vector3(1.60, 0.46, 0.0), Vector3(0.10, 0.34, 0.86), mat_light, false, Vector3(0.0, 0.0, -18.0))
	_add_box_part(boat, Vector3(-1.60, 0.46, 0.0), Vector3(0.10, 0.34, 0.86), mat_light, false, Vector3(0.0, 0.0, 18.0))
	for bench_x in [-0.65, 0.55]:
		_add_box_part(boat, Vector3(bench_x, 0.54, 0.0), Vector3(0.32, 0.06, 0.92), mat_hull, false)
	var oar := MeshInstance3D.new()
	var om := CylinderMesh.new()
	om.top_radius = 0.026
	om.bottom_radius = 0.032
	om.height = 2.1
	oar.mesh = om
	oar.position = Vector3(-0.2, 0.65, 0.68)
	oar.rotation_degrees = Vector3(0.0, 96.0, 4.0)
	oar.material_override = mat_light
	boat.add_child(oar)

	# Reeds ringing the shoreline.
	var rng := RandomNumberGenerator.new()
	rng.seed = 8842
	var mat_reed := MeshFactory.make_mat(Color(0.40, 0.50, 0.22), 0.92)
	var mat_reed_tip := MeshFactory.make_mat(Color(0.58, 0.52, 0.30), 0.9)
	for i in range(64):
		var ang := rng.randf() * TAU
		var radius := rng.randf_range(56.0, 64.0)
		var px := WorldTerrainData.POND_CENTER.x + cos(ang) * radius
		var pz := WorldTerrainData.POND_CENTER.y + sin(ang) * radius
		var py := data.get_height(px, pz)
		if py < WorldTerrainData.WATER_LEVEL + 0.08 or py > 3.4:
			continue
		for k in range(3):
			var h := rng.randf_range(0.9, 1.9)
			var reed := MeshInstance3D.new()
			var rm := CylinderMesh.new()
			rm.top_radius = 0.008
			rm.bottom_radius = 0.018
			rm.height = h
			reed.mesh = rm
			reed.position = Vector3(px + rng.randf_range(-0.35, 0.35), py + h * 0.5, pz + rng.randf_range(-0.35, 0.35))
			reed.rotation_degrees = Vector3(rng.randf_range(-6.0, 6.0), 0.0, rng.randf_range(-6.0, 6.0))
			reed.material_override = mat_reed
			parent.add_child(reed)
			if k == 0:
				var tip := MeshInstance3D.new()
				var tm := CylinderMesh.new()
				tm.top_radius = 0.02
				tm.bottom_radius = 0.026
				tm.height = 0.18
				tip.mesh = tm
				tip.position = Vector3(reed.position.x, py + h + 0.05, reed.position.z)
				tip.material_override = mat_reed_tip
				parent.add_child(tip)

	# Lily pads and a few flowers on the calm water.
	var mat_lily := MeshFactory.make_mat(Color(0.22, 0.42, 0.20), 0.85)
	var lily_spots := [
		Vector2(132.0, 232.0), Vector2(138.0, 238.0), Vector2(128.0, 244.0),
		Vector2(143.0, 228.0), Vector2(125.0, 236.0), Vector2(135.0, 248.0),
		Vector2(146.0, 240.0), Vector2(130.0, 252.0), Vector2(149.0, 232.0),
		Vector2(122.0, 246.0),
	]
	for i in range(lily_spots.size()):
		var lp: Vector2 = lily_spots[i]
		var pad := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = rng.randf_range(0.24, 0.38)
		pm.bottom_radius = pm.top_radius
		pm.height = 0.03
		pad.mesh = pm
		pad.position = Vector3(lp.x, WorldTerrainData.WATER_LEVEL + 0.005, lp.y) # G9: sit IN the wave band (+/-0.05), not above it
		pad.material_override = mat_lily
		parent.add_child(pad)
		if i % 3 == 0:
			var flower := MeshInstance3D.new()
			var fm := SphereMesh.new()
			fm.radius = 0.075
			fm.height = 0.09
			flower.mesh = fm
			flower.position = Vector3(lp.x + 0.05, WorldTerrainData.WATER_LEVEL + 0.045, lp.y)
			flower.material_override = MeshFactory.make_mat(Color(0.88, 0.52, 0.62), 0.7)
			parent.add_child(flower)


static func _build_village_greenery(parent: Node3D, data: WorldTerrainData) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210

	# Hand-placed shade trees frame the road, yards and mosque green.
	var shade_trees := [
		[Vector2(-30.0, 422.0), 1.10, 0], [Vector2(48.0, 434.0), 0.98, 1],
		[Vector2(-74.0, 442.0), 1.16, 2], [Vector2(102.0, 452.0), 1.04, 0],
		[Vector2(-104.0, 424.0), 0.92, 1], [Vector2(128.0, 400.0), 1.02, 0],
		[Vector2(-30.0, 352.0), 0.94, 1], [Vector2(58.0, 380.0), 1.02, 0],
		[Vector2(118.0, 330.0), 0.96, 1], [Vector2(-104.0, 328.0), 1.00, 0],
		[Vector2(24.0, 262.0), 1.18, 2], [Vector2(-36.0, 262.0), 1.02, 0],
		[Vector2(-120.0, 300.0), 0.95, 1], [Vector2(-16.0, 486.0), 1.05, 0],
		[Vector2(26.0, 500.0), 0.98, 1], [Vector2(86.0, 486.0), 1.10, 2],
	]
	for t in shade_trees:
		_add_shade_tree(parent, data, t[0], t[1], t[2], rng)

	# Mango orchard on the open lawn east of the road.
	for row in range(2):
		for col in range(3):
			var orchard_pos := Vector2(64.0 + float(col) * 17.0, 342.0 + float(row) * 22.0)
			_add_shade_tree(parent, data, orchard_pos, 0.82, 0, rng)

	for b in [
		Vector2(-48.0, 344.0), Vector2(58.0, 428.0), Vector2(-92.0, 418.0),
		Vector2(38.0, 368.0), Vector2(-12.0, 244.0), Vector2(76.0, 332.0),
		Vector2(112.0, 432.0), Vector2(-30.0, 270.0),
	]:
		_add_banana_clump(parent, data, b, rng)

	_add_hedge_line(parent, data, Vector2(-11.5, 462.0), Vector2(-11.5, 408.0), rng)
	_add_hedge_line(parent, data, Vector2(11.5, 392.0), Vector2(11.5, 354.0), rng)
	_add_hedge_line(parent, data, Vector2(68.0, 426.0), Vector2(96.0, 426.0), rng)

	# Low shrubs and flowering bushes soften every foundation and fence line.
	var shrub_spots := [
		Vector2(-46.0, 418.0), Vector2(17.0, 414.0), Vector2(36.0, 391.0),
		Vector2(-13.0, 399.0), Vector2(71.0, 431.0), Vector2(-95.0, 396.0),
		Vector2(6.0, 351.0), Vector2(52.0, 349.0), Vector2(-52.0, 301.0),
		Vector2(78.0, 310.0), Vector2(-100.0, 340.0), Vector2(113.0, 414.0),
		Vector2(-22.0, 205.0), Vector2(18.0, 215.0), Vector2(-12.0, 330.0),
		Vector2(36.0, 318.0), Vector2(-60.0, 460.0), Vector2(58.0, 466.0),
	]
	for s in shrub_spots:
		_add_shrub(parent, data, s, rng)
	_build_shrub_field(parent, data, rng, 120)
	_build_ground_cover(parent, data, rng)


static func _add_shade_tree(parent: Node3D, data: WorldTerrainData, pos: Vector2, scale_f: float, variant: int, rng: RandomNumberGenerator) -> void:
	if data.is_water_at(pos.x, pos.y):
		return
	var y := data.get_height(pos.x, pos.y)
	if y < WorldTerrainData.WATER_LEVEL + 0.25:
		return
	var root := Node3D.new()
	root.position = Vector3(pos.x, y, pos.y)
	root.rotation.y = rng.randf() * TAU
	parent.add_child(root)

	# Kenney hero trees for village shade trees (CC0): single-mesh GLBs,
	# scaled to ~5.5 m; procedural multi-lobe below stays as fallback.
	var kenney_trees := ["res://assets/models/external/kenney_nature/tree_oak.glb", "res://assets/models/external/kenney_nature/tree_default.glb", "res://assets/models/external/kenney_nature/tree_detailed.glb"]
	var kenney_heights := [1.226, 1.708, 1.332]
	var ktree = _add_kenney(root, kenney_trees[variant % 3], Vector3.ZERO, Vector3.ONE * (5.5 * scale_f / kenney_heights[variant % 3]), 0.0)
	if ktree != null:
		var ksb := StaticBody3D.new()
		var kcs := CollisionShape3D.new()
		var kshape := CylinderShape3D.new()
		kshape.radius = 0.38 * scale_f
		kshape.height = 3.4 * scale_f
		kcs.shape = kshape
		kcs.position = Vector3(0.0, 1.7 * scale_f, 0.0)
		ksb.add_child(kcs)
		root.add_child(ksb)
		return
	var bark_cols := [Color(0.36, 0.25, 0.16), Color(0.34, 0.27, 0.19), Color(0.40, 0.29, 0.18)]
	var leaf_cols := [
		[Color(0.16, 0.36, 0.14), Color(0.25, 0.50, 0.19)],
		[Color(0.13, 0.32, 0.13), Color(0.22, 0.46, 0.17)],
		[Color(0.15, 0.33, 0.12), Color(0.26, 0.48, 0.16)],
	]
	var bark_mat := MeshFactory.make_mat(bark_cols[variant], 0.92, 0.0, "wood")
	var leaf_a := MeshFactory.make_mat(leaf_cols[variant][0], 0.90)
	var leaf_b := MeshFactory.make_mat(leaf_cols[variant][1], 0.86)

	var trunk_h := (4.9 if variant != 2 else 4.4) * scale_f
	var trunk := MeshInstance3D.new()
	var trunk_mesh := CylinderMesh.new()
	trunk_mesh.top_radius = 0.15 * scale_f
	trunk_mesh.bottom_radius = 0.30 * scale_f
	trunk_mesh.height = trunk_h
	trunk.mesh = trunk_mesh
	trunk.position = Vector3(0.0, trunk_h * 0.5, 0.0)
	trunk.material_override = bark_mat
	root.add_child(trunk)

	# Root flare and a short fluted base so the trunk does not read as a pole.
	var flare := MeshInstance3D.new()
	var flare_mesh := CylinderMesh.new()
	flare_mesh.top_radius = 0.31 * scale_f
	flare_mesh.bottom_radius = 0.46 * scale_f
	flare_mesh.height = 0.52 * scale_f
	flare.mesh = flare_mesh
	flare.position = Vector3(0.0, 0.26 * scale_f, 0.0)
	flare.material_override = bark_mat
	root.add_child(flare)

	var crowns := []
	if variant == 2:
		crowns = [
			[Vector3(0.0, 4.15, 0.0), 1.15],
			[Vector3(1.55, 4.25, 0.35), 0.95], [Vector3(-1.55, 4.10, -0.40), 0.98],
			[Vector3(0.70, 4.45, 1.50), 0.90], [Vector3(-0.75, 4.35, -1.45), 0.92],
			[Vector3(2.35, 3.75, -0.50), 0.80], [Vector3(-2.30, 3.80, 0.55), 0.82],
			[Vector3(0.55, 4.95, 0.55), 0.80], [Vector3(-0.60, 4.90, -0.65), 0.82],
			[Vector3(1.90, 4.60, -1.10), 0.72], [Vector3(-1.90, 4.55, 1.00), 0.74],
			[Vector3(2.90, 3.50, 0.25), 0.62], [Vector3(-2.85, 3.55, -0.20), 0.60],
		]
	elif variant == 1:
		crowns = [
			[Vector3(0.0, 5.05, 0.0), 1.05],
			[Vector3(0.95, 4.65, 0.45), 0.85], [Vector3(-0.95, 4.70, -0.40), 0.88],
			[Vector3(0.25, 5.55, -0.60), 0.80], [Vector3(-0.40, 5.50, 0.65), 0.78],
			[Vector3(1.45, 4.20, -0.35), 0.72], [Vector3(-1.50, 4.25, 0.30), 0.74],
			[Vector3(0.0, 6.00, 0.15), 0.62], [Vector3(0.60, 4.85, -1.20), 0.66],
			[Vector3(-0.65, 4.80, 1.15), 0.68], [Vector3(1.15, 5.35, 0.95), 0.60],
		]
	else:
		crowns = [
			[Vector3(0.0, 4.25, 0.0), 1.20],
			[Vector3(1.50, 4.15, 0.50), 0.98], [Vector3(-1.55, 4.20, -0.45), 0.98],
			[Vector3(0.55, 4.35, 1.50), 0.90], [Vector3(-0.50, 4.30, -1.55), 0.90],
			[Vector3(2.20, 3.75, -0.60), 0.80], [Vector3(-2.25, 3.70, 0.55), 0.82],
			[Vector3(0.75, 4.95, 0.50), 0.78], [Vector3(-0.80, 4.90, -0.55), 0.80],
			[Vector3(1.70, 4.65, -1.20), 0.70], [Vector3(-1.75, 4.60, 1.10), 0.72],
			[Vector3(0.10, 5.35, -0.10), 0.66], [Vector3(2.70, 3.50, 0.35), 0.58],
		]
	# Visible limbs reaching into the canopy.
	for i in range(mini(5, crowns.size())):
		var lobe_pos: Vector3 = (crowns[i][0] as Vector3) * scale_f
		var from := Vector3(0.0, trunk_h * 0.62, 0.0)
		var to := Vector3(lobe_pos.x * 0.62, lobe_pos.y - 0.35 * scale_f, lobe_pos.z * 0.62)
		_add_branch(root, from, to, 0.10 * scale_f, bark_mat)
	for i in range(crowns.size()):
		var c: Array = crowns[i]
		var r := float(c[1]) * scale_f
		var crown := MeshInstance3D.new()
		var crown_mesh := SphereMesh.new()
		crown_mesh.radius = 1.0
		crown_mesh.height = 1.0
		# Low-poly lobes break the silhouette into leaf clusters instead of a dome.
		crown_mesh.radial_segments = 9
		crown_mesh.rings = 5
		crown.mesh = crown_mesh
		crown.position = (c[0] as Vector3) * scale_f
		# Flattened clumps layered at different heights read as a broadleaf canopy.
		crown.scale = Vector3(r * 1.14, r * 0.82, r * 1.06)
		crown.rotation.y = rng.randf() * TAU
		crown.material_override = leaf_a if i % 3 != 2 else leaf_b
		root.add_child(crown)

	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.38 * scale_f
	shape.height = 3.4 * scale_f
	cs.shape = shape
	cs.position = Vector3(0.0, 1.7 * scale_f, 0.0)
	sb.add_child(cs)
	root.add_child(sb)


static func _add_branch(parent: Node3D, from: Vector3, to: Vector3, radius: float, mat: Material) -> void:
	var dir := to - from
	if dir.length() < 0.05:
		return
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius * 0.5
	cm.bottom_radius = radius
	cm.height = dir.length()
	mi.mesh = cm
	mi.position = from + dir * 0.5
	mi.quaternion = Quaternion(Vector3.UP, dir.normalized())
	mi.material_override = mat
	parent.add_child(mi)


static func _add_banana_clump(parent: Node3D, data: WorldTerrainData, pos: Vector2, rng: RandomNumberGenerator) -> void:
	if data.is_water_at(pos.x, pos.y):
		return
	var y := data.get_height(pos.x, pos.y)
	if y < WorldTerrainData.WATER_LEVEL + 0.2:
		return
	var root := Node3D.new()
	root.position = Vector3(pos.x, y, pos.y)
	root.rotation.y = rng.randf() * TAU
	parent.add_child(root)
	var stem_mat := MeshFactory.make_mat(Color(0.34, 0.44, 0.18), 0.92)
	var leaf_mat := MeshFactory.make_mat(Color(0.20, 0.48, 0.16), 0.88)
	var leaf_tip := MeshFactory.make_mat(Color(0.31, 0.60, 0.21), 0.84)
	for s in range(2):
		var ox := -0.45 + float(s) * 0.9
		var h := rng.randf_range(1.9, 2.6)
		var stem := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.09
		sm.bottom_radius = 0.15
		sm.height = h
		stem.mesh = sm
		stem.position = Vector3(ox, h * 0.5, 0.0)
		stem.material_override = stem_mat
		root.add_child(stem)
		for f in range(5):
			var ang := float(f) / 5.0 * TAU + float(s) * 0.6
			var leaf := MeshInstance3D.new()
			var lm := BoxMesh.new()
			lm.size = Vector3(1.85, 0.05, 0.55)
			leaf.mesh = lm
			leaf.position = Vector3(ox + cos(ang) * 0.82, h + rng.randf_range(-0.05, 0.22), sin(ang) * 0.82)
			leaf.rotation = Vector3(deg_to_rad(-18.0), -ang, deg_to_rad(8.0))
			leaf.material_override = leaf_mat if f % 2 == 0 else leaf_tip
			root.add_child(leaf)


static func _add_hedge_line(parent: Node3D, data: WorldTerrainData, a: Vector2, b: Vector2, rng: RandomNumberGenerator) -> void:
	var total := a.distance_to(b)
	if total < 0.5:
		return
	var lobe_mesh := SphereMesh.new()
	lobe_mesh.radius = 0.5
	lobe_mesh.height = 0.5
	var lobe_mat := StandardMaterial3D.new()
	lobe_mat.albedo_color = Color.WHITE
	lobe_mat.roughness = 0.94
	lobe_mat.vertex_color_use_as_albedo = true
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var steps := maxi(2, int(ceil(total / 0.72)))
	for i in range(steps):
		var p := a.lerp(b, (float(i) + 0.5) / float(steps))
		for layer in range(2):
			var along := 0.0 if layer == 0 else 0.36
			var off := Vector2(b.x - a.x, b.y - a.y).normalized() * along
			var lx := p.x + off.x + rng.randf_range(-0.08, 0.08)
			var lz := p.y + off.y + rng.randf_range(-0.08, 0.08)
			var ly := data.get_height(lx, lz)
			var sx := rng.randf_range(1.05, 1.30)
			var sy := rng.randf_range(0.58, 0.76)
			var sz := rng.randf_range(0.88, 1.10)
			var y_off := 0.34 if layer == 0 else 0.62
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sx, sy, sz))
			transforms.append(Transform3D(basis, Vector3(lx, ly + y_off, lz)))
			var tint := rng.randf_range(0.82, 1.08)
			colors.append(Color(0.19 * tint, 0.35 * tint, 0.13 * tint))
	if transforms.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = lobe_mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = lobe_mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(minf(a.x, b.x) - 3.0, 0.0, minf(a.y, b.y) - 3.0), Vector3(absf(b.x - a.x) + 6.0, 20.0, absf(b.y - a.y) + 6.0))
	parent.add_child(mmi)


static func _add_shrub(parent: Node3D, data: WorldTerrainData, pos: Vector2, rng: RandomNumberGenerator) -> void:
	if data.is_water_at(pos.x, pos.y):
		return
	var y := data.get_height(pos.x, pos.y)
	var base_col := Color(0.20 + rng.randf_range(-0.03, 0.04), 0.38 + rng.randf_range(-0.04, 0.06), 0.15)
	var lobes := rng.randi_range(4, 6)
	for i in range(lobes):
		var ang := float(i) / float(lobes) * TAU + rng.randf_range(-0.4, 0.4)
		var dist := rng.randf_range(0.12, 0.48)
		var ox := cos(ang) * dist
		var oz := sin(ang) * dist
		var s := rng.randf_range(0.42, 0.68)
		var shrub := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 0.5
		shrub.mesh = sm
		shrub.position = Vector3(pos.x + ox, y + 0.20 + s * 0.34, pos.y + oz)
		shrub.scale = Vector3(0.72 * s * 1.35, 0.62 * s, 0.70 * s * 1.25)
		shrub.rotation.y = rng.randf() * TAU
		shrub.material_override = MeshFactory.make_mat(base_col.lightened(rng.randf_range(-0.05, 0.06)), 0.94)
		parent.add_child(shrub)
	# A couple of bright flowering sprigs keep the bush from reading as a green blob.
	if rng.randf() < 0.55:
		var bloom_cols := [
			Color(0.86, 0.44, 0.46), Color(0.90, 0.70, 0.26), Color(0.80, 0.56, 0.78),
		]
		var bloom_col: Color = bloom_cols[rng.randi_range(0, bloom_cols.size() - 1)]
		for i in range(3):
			var bloom := MeshInstance3D.new()
			var bm := SphereMesh.new()
			bm.radius = 0.035
			bm.height = 0.05
			bloom.mesh = bm
			bloom.position = Vector3(pos.x + rng.randf_range(-0.35, 0.35), y + rng.randf_range(0.46, 0.66), pos.y + rng.randf_range(-0.35, 0.35))
			bloom.material_override = MeshFactory.make_mat(bloom_col, 0.7)
			parent.add_child(bloom)


static func _build_shrub_field(parent: Node3D, data: WorldTerrainData, rng: RandomNumberGenerator, count: int) -> void:
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	var clusters := maxi(20, int(float(count) * 0.45))
	for c in range(clusters):
		var cx := rng.randf_range(-135.0, 145.0)
		var cz := rng.randf_range(185.0, 505.0)
		if absf(cx) < 8.5 or data.is_water_at(cx, cz) or _inside_paddy(cx, cz):
			continue
		if data.get_splat(cx, cz).r > 0.12:
			continue # road mask
		var lobes := rng.randi_range(3, 6)
		for i in range(lobes):
			var px := cx + rng.randf_range(-0.62, 0.62)
			var pz := cz + rng.randf_range(-0.62, 0.62)
			if absf(px) < 5.6 or data.is_water_at(px, pz) or _inside_paddy(px, pz):
				continue
			var py := data.get_height(px, pz)
			if py < WorldTerrainData.WATER_LEVEL + 0.2:
				continue
			var s := rng.randf_range(0.42, 0.82)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(1.18 * s, 0.66 * s, 1.05 * s))
			transforms.append(Transform3D(basis, Vector3(px, py + 0.28 * s, pz)))
			var tint := rng.randf_range(0.80, 1.10)
			colors.append(Color(0.19 * tint, 0.37 * tint, 0.14 * tint))
	if transforms.is_empty():
		return
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.roughness = 0.94
	mat.vertex_color_use_as_albedo = true
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-150.0, 0.0, 170.0), Vector3(310.0, 30.0, 350.0))
	parent.add_child(mmi)


static func _make_grass_tuft_mesh() -> ArrayMesh:
	if _grass_tuft_mesh != null:
		return _grass_tuft_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# G1 fix: 3-stop green gradient, NO white tips (max channel 0.62).
	var base_col := Color(0.180, 0.302, 0.122) # #2E4D1F
	var mid_col := Color(0.306, 0.490, 0.200) # #4E7D33
	var tip_col := Color(0.435, 0.624, 0.278) # #6F9F47
	for i in range(7):
		var ang := float(i) / 7.0 * TAU + 0.4
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-sin(ang), 0.0, cos(ang))
		var w := 0.055 + 0.018 * sin(float(i) * 2.3)
		var h := 0.22 + 0.16 * (0.5 + 0.5 * sin(float(i) * 1.7 + 1.0)) # 0.22-0.38 m
		var lean := 0.10 + 0.06 * cos(float(i) * 3.1)
		# Bend normals 60% toward UP so no blade shades black/white by facing.
		var nrm := (dir * 0.4 + Vector3.UP * 0.6).normalized()
		var base := dir * 0.07
		var mid := dir * (lean * 0.55) + Vector3(0.0, h * 0.55, 0.0)
		var tip := dir * lean + Vector3(0.0, h, 0.0)
		var b0 := base - side * w
		var b1 := base + side * w
		var m0 := mid - side * w * 0.55
		var m1 := mid + side * w * 0.55
		# lower quad (base->mid) + tip triangle (mid->point)
		for v in [[b0, base_col], [b1, base_col], [m1, mid_col], [b0, base_col], [m1, mid_col], [m0, mid_col], [m0, mid_col], [m1, mid_col], [tip, tip_col]]:
			st.set_color(v[1])
			st.set_normal(nrm)
			st.add_vertex(v[0])
	_grass_tuft_mesh = st.commit()
	return _grass_tuft_mesh


static func _grass_palette() -> Array:
	# 5-step green tint palette (multipliers near 1.0; vertex gradient carries the green)
	return [Color(0.84, 0.96, 0.78), Color(0.92, 1.00, 0.84), Color(1.00, 1.02, 0.90), Color(0.88, 1.04, 0.82), Color(0.96, 0.98, 0.86)]


static func _graphics_cluster_budget() -> int:
	var preset := "Medium"
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var gm = tree.root.get_node_or_null("GameManager")
		if gm != null:
			preset = str(gm.get("graphics_preset"))
	match preset:
		"Low": return 2500
		"High": return 8000
		_: return 5000


static func _build_ground_cover(parent: Node3D, data: WorldTerrainData, rng: RandomNumberGenerator) -> void:
	var transforms: Array[Transform3D] = []
	var colors: Array[Color] = []
	# Cluster the blades so lawns read as tufted meadow instead of a field of cones.
	var cluster_budget := _graphics_cluster_budget()
	for c in range(cluster_budget):
		var cx := rng.randf_range(-155.0, 160.0)
		var cz := rng.randf_range(-70.0, 520.0)
		if absf(cx) < 7.0 or data.is_water_at(cx, cz) or _inside_paddy(cx, cz) or _inside_village_building(cx, cz) or _inside_market_pad(cx, cz):
			continue
		if data.get_splat(cx, cz).r > 0.12:
			continue # no grass tufts on roads/paths
		var lobes := rng.randi_range(4, 9)
		for i in range(lobes):
			var ang := rng.randf() * TAU
			var dist := rng.randf_range(0.15, 2.1)
			var px := cx + cos(ang) * dist
			var pz := cz + sin(ang) * dist
			if absf(px) < 5.0 or data.is_water_at(px, pz) or _inside_paddy(px, pz) or _inside_village_building(px, pz) or _inside_market_pad(px, pz):
				continue
			if data.get_splat(px, pz).r > 0.12:
				continue # road mask
			var py := data.get_height(px, pz)
			if py < WorldTerrainData.WATER_LEVEL + 0.15:
				continue
			var s := minf(rng.randf_range(0.78, 1.15), 1.15)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, minf(rng.randf_range(0.8, 1.15), 1.15), s))
			transforms.append(Transform3D(basis, Vector3(px, py + 0.01, pz)))
			colors.append(_grass_palette()[rng.randi_range(0, 4)])
	if not transforms.is_empty():
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color.WHITE
		mat.roughness = 0.96
		mat.vertex_color_use_as_albedo = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		# Per-cell (~50 m) MultiMeshes so the GPU culls grass by cell, not whole-world.
		var cells: Dictionary = {}
		for i in range(transforms.size()):
			var o: Vector3 = transforms[i].origin
			var key := Vector2i(floori(o.x / 50.0), floori(o.z / 50.0))
			if not cells.has(key): cells[key] = []
			(cells[key] as Array).append(i)
		for key in cells.keys():
			var idxs: Array = cells[key]
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = _make_grass_tuft_mesh()
			mm.instance_count = idxs.size()
			for j in range(idxs.size()):
				mm.set_instance_transform(j, transforms[int(idxs[j])])
				mm.set_instance_color(j, colors[int(idxs[j])])
			var mmi := MultiMeshInstance3D.new()
			mmi.multimesh = mm
			mmi.material_override = mat
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi.add_to_group("foliage_lod")
			mmi.visibility_range_begin = 0.0
			mmi.visibility_range_end = 160.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			var cx := float(key.x) * 50.0
			var cz := float(key.y) * 50.0
			mmi.custom_aabb = AABB(Vector3(cx, -5.0, cz), Vector3(50.0, 35.0, 50.0))
			parent.add_child(mmi)

	# Wildflower heads with thin stems, scattered through the same lawns.
	var flower_cols := [
		Color(0.88, 0.62, 0.22), Color(0.86, 0.42, 0.48),
		Color(0.90, 0.86, 0.70), Color(0.72, 0.48, 0.78),
	]
	var head_transforms: Array[Transform3D] = []
	var stem_transforms: Array[Transform3D] = []
	var head_colors: Array[Color] = []
	for i in range(600):
		var px := rng.randf_range(-145.0, 150.0)
		var pz := rng.randf_range(-60.0, 500.0)
		if absf(px) < 5.4 or data.is_water_at(px, pz) or _inside_paddy(px, pz) or _inside_village_building(px, pz) or _inside_market_pad(px, pz):
			continue
		if data.get_splat(px, pz).r > 0.12:
			continue # road mask
		var py := data.get_height(px, pz)
		if py < WorldTerrainData.WATER_LEVEL + 0.2:
			continue
		var h := rng.randf_range(0.20, 0.42)
		head_transforms.append(Transform3D(Basis(), Vector3(px, py + h, pz)))
		stem_transforms.append(Transform3D(Basis(), Vector3(px, py + h * 0.5, pz)))
		head_colors.append(flower_cols[rng.randi_range(0, flower_cols.size() - 1)])
	if head_transforms.is_empty():
		return
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.055
	head_mesh.height = 0.10
	var head_mat := StandardMaterial3D.new()
	head_mat.roughness = 0.72
	head_mat.vertex_color_use_as_albedo = true
	var heads := MultiMesh.new()
	heads.transform_format = MultiMesh.TRANSFORM_3D
	heads.use_colors = true
	heads.mesh = head_mesh
	heads.instance_count = head_transforms.size()
	for i in range(head_transforms.size()):
		heads.set_instance_transform(i, head_transforms[i])
		heads.set_instance_color(i, head_colors[i])
	var head_mmi := MultiMeshInstance3D.new()
	head_mmi.multimesh = heads
	head_mmi.material_override = head_mat
	head_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head_mmi.add_to_group("foliage_lod")
	head_mmi.visibility_range_end = 120.0
	head_mmi.custom_aabb = AABB(Vector3(-160.0, 0.0, -75.0), Vector3(330.0, 30.0, 590.0))
	parent.add_child(head_mmi)

	var stem_mesh := CylinderMesh.new()
	stem_mesh.top_radius = 0.006
	stem_mesh.bottom_radius = 0.008
	stem_mesh.height = 0.30
	var stems := MultiMesh.new()
	stems.transform_format = MultiMesh.TRANSFORM_3D
	stems.mesh = stem_mesh
	stems.instance_count = stem_transforms.size()
	for i in range(stem_transforms.size()):
		stems.set_instance_transform(i, stem_transforms[i])
	var stem_mmi := MultiMeshInstance3D.new()
	stem_mmi.multimesh = stems
	stem_mmi.material_override = MeshFactory.make_mat(Color(0.26, 0.42, 0.16), 0.95)
	stem_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stem_mmi.add_to_group("foliage_lod")
	stem_mmi.visibility_range_end = 120.0
	stem_mmi.custom_aabb = AABB(Vector3(-160.0, 0.0, -75.0), Vector3(330.0, 30.0, 590.0))
	parent.add_child(stem_mmi)


static func _inside_paddy(x: float, z: float) -> bool:
	return Rect2(-205.0, 345.0, 100.0, 115.0).has_point(Vector2(x, z)) or Rect2(120.0, 285.0, 120.0, 125.0).has_point(Vector2(x, z))


static func _inside_market_pad(x: float, z: float) -> bool:
	return Rect2(50.0, -66.0, 87.0, 67.0).has_point(Vector2(x, z))


static func _inside_village_building(x: float, z: float) -> bool:
	# Keep lawn scatter out of house interiors, verandas, and the tea-stall floor.
	var clearances := [
		[Vector2(-56.0, 326.0), Vector2(6.2, 6.9), 85.0],
		[Vector2(64.0, 294.0), Vector2(5.2, 6.2), -95.0],
		[Vector2(-68.0, 236.0), Vector2(4.8, 5.9), 55.0],
		[Vector2(82.0, 418.0), Vector2(5.4, 6.3), -75.0],
		[Vector2(28.0, 404.0), Vector2(5.0, 6.1), -90.0],
		[Vector2(-82.0, 408.0), Vector2(4.9, 5.9), 30.0],
		[Vector2(-44.0, 356.0), Vector2(4.3, 5.5), 90.0],
		[Vector2(46.0, 352.0), Vector2(4.5, 5.6), -90.0],
		[Vector2(-24.0, 382.0), Vector2(3.6, 3.2), 0.0],
	]
	for c in clearances:
		var center: Vector2 = c[0]
		var half: Vector2 = c[1]
		var yaw := -deg_to_rad(float(c[2]))
		var rel := Vector2(x, z) - center
		var lx := rel.x * cos(yaw) - rel.y * sin(yaw)
		var lz := rel.x * sin(yaw) + rel.y * cos(yaw)
		if absf(lx) <= half.x and absf(lz) <= half.y:
			return true
	return false


static func _build_roadside_detail(parent: Node3D, data: WorldTerrainData) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 60417

	# Small gravel gathered at the road margins; dark and low so it reads as grit,
	# not a line of white eggs.
	var pebble_mat := StandardMaterial3D.new()
	pebble_mat.roughness = 0.97
	pebble_mat.vertex_color_use_as_albedo = true
	var pebble_mesh := SphereMesh.new()
	pebble_mesh.radius = 1.0
	pebble_mesh.height = 1.0
	pebble_mesh.radial_segments = 7
	pebble_mesh.rings = 4
	var pebble_transforms: Array[Transform3D] = []
	var pebble_colors: Array[Color] = []
	for side in [-1.0, 1.0]:
		for i in range(520):
			var pz := 558.0 - float(i) * 0.52
			if rng.randf() < 0.48:
				continue
			var px := float(side) * 3.58 + rng.randf_range(-0.42, 0.42)
			var py := data.get_height(px, pz)
			var s := rng.randf_range(0.030, 0.085)
			if rng.randf() < 0.10:
				s *= 1.7
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.30, s * 0.48, s))
			pebble_transforms.append(Transform3D(basis, Vector3(px, py + 0.022, pz)))
			var tint := rng.randf_range(0.82, 1.02)
			pebble_colors.append(Color(0.34 * tint, 0.31 * tint, 0.26 * tint))
	var pebbles := MultiMesh.new()
	pebbles.transform_format = MultiMesh.TRANSFORM_3D
	pebbles.use_colors = true
	pebbles.mesh = pebble_mesh
	pebbles.instance_count = pebble_transforms.size()
	for i in range(pebble_transforms.size()):
		pebbles.set_instance_transform(i, pebble_transforms[i])
		pebbles.set_instance_color(i, pebble_colors[i])
	var pebble_mmi := MultiMeshInstance3D.new()
	pebble_mmi.multimesh = pebbles
	pebble_mmi.material_override = pebble_mat
	pebble_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pebble_mmi.custom_aabb = AABB(Vector3(-6.0, 0.0, 290.0), Vector3(12.0, 20.0, 280.0))
	parent.add_child(pebble_mmi)

	# Long, faint wheel-worn strips. Color sits close to the road so they read as
	# compacted earth rather than painted lane dashes.
	var rut_mat := MeshFactory.make_mat(Color(0.475, 0.396, 0.290), 1.0) # G8: -12% V vs dirt, sunk below surface
	var rut_mesh := BoxMesh.new()
	rut_mesh.size = Vector3(0.22, 0.004, 2.15)
	var rut_transforms: Array[Transform3D] = []
	for side in [-1.0, 1.0]:
		for i in range(110):
			var pz := 556.0 - float(i) * 2.42 + rng.randf_range(-0.18, 0.18)
			if rng.randf() < 0.55:
				continue # broken coverage
			var px := float(side) * 1.18 + sin(pz * 0.045) * 0.11 + rng.randf_range(-0.04, 0.04)
			var py := data.get_height(px, pz)
			rut_transforms.append(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.035, 0.035)), Vector3(px, py - 0.002, pz)))
	var ruts := MultiMesh.new()
	ruts.transform_format = MultiMesh.TRANSFORM_3D
	ruts.mesh = rut_mesh
	ruts.instance_count = rut_transforms.size()
	for i in range(rut_transforms.size()):
		ruts.set_instance_transform(i, rut_transforms[i])
	var rut_mmi := MultiMeshInstance3D.new()
	rut_mmi.multimesh = ruts
	rut_mmi.material_override = rut_mat
	rut_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rut_mmi.custom_aabb = AABB(Vector3(-5.0, 0.0, 290.0), Vector3(10.0, 20.0, 280.0))
	parent.add_child(rut_mmi)

	# A soft fringe of grass along both shoulders blends the road into the lawn.
	var edge_mat := StandardMaterial3D.new()
	edge_mat.albedo_color = Color.WHITE
	edge_mat.roughness = 0.96
	edge_mat.vertex_color_use_as_albedo = true
	edge_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var edge_transforms: Array[Transform3D] = []
	var edge_colors: Array[Color] = []
	for side in [-1.0, 1.0]:
		for i in range(270):
			var pz := 558.0 - float(i) * 0.98 + rng.randf_range(-0.3, 0.3)
			if rng.randf() < 0.32:
				continue
			var px := float(side) * 4.35 + rng.randf_range(-0.34, 0.30)
			if data.is_water_at(px, pz):
				continue
			var py := data.get_height(px, pz)
			var s := minf(rng.randf_range(0.82, 1.15), 1.15)
			var basis := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, minf(rng.randf_range(0.85, 1.15), 1.15), s))
			edge_transforms.append(Transform3D(basis, Vector3(px, py + 0.01, pz)))
			edge_colors.append(_grass_palette()[rng.randi_range(0, 4)])
	if not edge_transforms.is_empty():
		var edge_mm := MultiMesh.new()
		edge_mm.transform_format = MultiMesh.TRANSFORM_3D
		edge_mm.use_colors = true
		edge_mm.mesh = _make_grass_tuft_mesh()
		edge_mm.instance_count = edge_transforms.size()
		for i in range(edge_transforms.size()):
			edge_mm.set_instance_transform(i, edge_transforms[i])
			edge_mm.set_instance_color(i, edge_colors[i])
		var edge_mmi := MultiMeshInstance3D.new()
		edge_mmi.multimesh = edge_mm
		edge_mmi.material_override = edge_mat
		edge_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		edge_mmi.add_to_group("foliage_lod")
		edge_mmi.visibility_range_end = 120.0
		edge_mmi.custom_aabb = AABB(Vector3(-6.0, 0.0, 290.0), Vector3(12.0, 20.0, 280.0))
		parent.add_child(edge_mmi)

	# A few shallow muddy patches, flush with the road.
	var puddle_mat := StandardMaterial3D.new()
	puddle_mat.albedo_color = Color(0.36, 0.30, 0.22)
	puddle_mat.roughness = 0.52
	var puddles := [
		Vector2(1.9, 531.0), Vector2(-2.0, 476.0), Vector2(2.1, 421.0), Vector2(-1.8, 372.0),
	]
	for pd in puddles:
		var py := data.get_height(pd.x, pd.y)
		var puddle := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.40
		pm.bottom_radius = 0.44
		pm.height = 0.006
		pm.radial_segments = 14
		puddle.mesh = pm
		puddle.position = Vector3(pd.x, py + 0.012, pd.y)
		puddle.scale = Vector3(rng.randf_range(0.9, 1.4), 1.0, rng.randf_range(0.48, 0.68))
		puddle.rotation.y = rng.randf_range(0.0, PI)
		puddle.material_override = puddle_mat
		puddle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(puddle)


static func _build_village_infill(parent: Node3D, data: WorldTerrainData) -> void:
	_add_world_bench(parent, data, Vector2(7.4, 312.2), -90.0)
	_add_world_bench(parent, data, Vector2(144.0, 248.0), 155.0)
	_add_world_bench(parent, data, Vector2(61.0, -30.0), 90.0)

	for h in [Vector2(-158.0, 452.0), Vector2(-146.0, 336.0), Vector2(132.0, 294.0), Vector2(214.0, 404.0), Vector2(186.0, 282.0)]:
		_add_haystack(parent, data, h)
	for sc in [Vector2(-150.0, 396.0), Vector2(170.0, 345.0)]:
		_add_scarecrow(parent, data, sc)
	_add_bicycle(parent, data, Vector2(-16.0, 376.0))
	_add_shed(parent, data, Vector2(58.0, 452.0), deg_to_rad(12.0))
	_add_shed(parent, data, Vector2(-96.0, 470.0), deg_to_rad(-18.0))

	# Two road-front cottages fill the empty frontage between the larger homesteads.
	_build_rural_house(parent, data, Vector3(-44.0, 0.0, 356.0), deg_to_rad(90.0), Vector3(7.2, 3.1, 5.8), Color(0.80, 0.72, 0.60), Color(0.56, 0.30, 0.20), false, false, false)
	_build_rural_house(parent, data, Vector3(46.0, 0.0, 352.0), deg_to_rad(-90.0), Vector3(7.6, 3.2, 6.0), Color(0.72, 0.66, 0.54), Color(0.40, 0.44, 0.34), false, false, false)
	_add_cottage_garden(parent, data, Vector2(-51.0, 368.5))
	_add_cottage_garden(parent, data, Vector2(53.0, 342.0))

	# Low courtyard rails frame the starter house yard and House 2's frontage.
	var mat_fence := MeshFactory.make_mat(Color(0.42, 0.29, 0.17), 0.88, 0.0, "wood")
	_add_fence_line(parent, data, Vector2(18.0, 397.0), Vector2(18.0, 401.4), mat_fence)
	_add_fence_line(parent, data, Vector2(18.0, 407.0), Vector2(18.0, 413.0), mat_fence)
	_add_fence_line(parent, data, Vector2(18.0, 413.0), Vector2(24.0, 413.0), mat_fence)
	_add_fence_line(parent, data, Vector2(49.0, 283.0), Vector2(49.0, 290.0), mat_fence)
	_add_fence_line(parent, data, Vector2(49.0, 298.0), Vector2(49.0, 305.0), mat_fence)
	_add_fence_line(parent, data, Vector2(49.0, 305.0), Vector2(56.0, 305.0), mat_fence)


static func _add_world_bench(parent: Node3D, data: WorldTerrainData, pos: Vector2, rot_deg: float) -> void:
	var y := data.get_height(pos.x, pos.y)
	var anchor := WorldInteractable.new()
	anchor.position = Vector3(pos.x, y, pos.y)
	parent.add_child(anchor)
	_add_veranda_bench(anchor, 0.0, 0.0, rot_deg)
	anchor.setup_bench(deg_to_rad(rot_deg))


static func _add_haystack(parent: Node3D, data: WorldTerrainData, pos: Vector2) -> void:
	var y := data.get_height(pos.x, pos.y)
	var root := Node3D.new()
	root.position = Vector3(pos.x, y, pos.y)
	root.rotation.y = pos.x * 0.7 + pos.y * 0.2
	parent.add_child(root)
	var straw := MeshFactory.make_mat(Color(0.72, 0.58, 0.28), 0.96)
	var straw_dark := MeshFactory.make_mat(Color(0.58, 0.45, 0.20), 0.96)
	var body := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.94
	bm.bottom_radius = 1.18
	bm.height = 1.35
	body.mesh = bm
	body.position = Vector3(0.0, 0.675, 0.0)
	body.material_override = straw
	root.add_child(body)
	var cap := MeshInstance3D.new()
	cap.mesh = MeshFactory.create_cone_roof(1.42, 1.55, 12, 0.10)
	cap.position = Vector3(0.0, 1.34, 0.0)
	cap.material_override = straw_dark
	root.add_child(cap)
	_add_box_part(root, Vector3(0.0, 1.38, 0.0), Vector3(0.10, 0.55, 0.10), straw_dark, false)
	for i in range(5):
		var ang := float(i) / 5.0 * TAU
		_add_box_part(root, Vector3(cos(ang) * 1.25, 0.18, sin(ang) * 1.25), Vector3(0.32, 0.10, 0.62), straw_dark, false, Vector3(0.0, rad_to_deg(ang), 0.0))


static func _add_scarecrow(parent: Node3D, data: WorldTerrainData, pos: Vector2) -> void:
	var y := data.get_height(pos.x, pos.y)
	var root := Node3D.new()
	root.position = Vector3(pos.x, y, pos.y)
	root.rotation.y = pos.x * 0.3
	parent.add_child(root)
	var wood := MeshFactory.make_mat(Color(0.38, 0.27, 0.16), 0.9, 0.0, "wood")
	var burlap := MeshFactory.make_mat(Color(0.74, 0.63, 0.42), 0.95, 0.0, "cloth")
	var shirt := MeshFactory.make_mat(Color(0.66, 0.24, 0.18), 0.9, 0.0, "cloth")
	_add_box_part(root, Vector3(0.0, 1.28, 0.0), Vector3(0.11, 2.56, 0.11), wood, false)
	_add_box_part(root, Vector3(0.0, 1.94, 0.0), Vector3(1.75, 0.10, 0.10), wood, false)
	_add_box_part(root, Vector3(0.0, 1.52, 0.0), Vector3(0.72, 0.86, 0.28), shirt, false)
	for sx in [-0.63, 0.63]:
		_add_box_part(root, Vector3(sx, 1.90, 0.0), Vector3(0.44, 0.20, 0.22), shirt, false, Vector3(0.0, 0.0, 12.0 if sx > 0.0 else -12.0))
		_add_box_part(root, Vector3(sx * 1.28, 1.86, 0.0), Vector3(0.18, 0.10, 0.14), burlap, false, Vector3(0.0, 0.0, -28.0 if sx > 0.0 else 28.0))
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.20
	hm.height = 0.34
	head.mesh = hm
	head.position = Vector3(0.0, 2.22, 0.0)
	head.material_override = burlap
	root.add_child(head)
	var hat := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.02
	tm.bottom_radius = 0.34
	tm.height = 0.22
	hat.mesh = tm
	hat.position = Vector3(0.0, 2.48, 0.0)
	hat.material_override = MeshFactory.make_mat(Color(0.62, 0.52, 0.30), 0.95, 0.0, "cloth")
	root.add_child(hat)
	for ex in [-0.07, 0.07]:
		_add_box_part(root, Vector3(ex, 2.24, -0.185), Vector3(0.035, 0.045, 0.02), MeshFactory.make_mat(Color(0.12, 0.10, 0.08), 0.9), false)


static func _add_bicycle(parent: Node3D, data: WorldTerrainData, pos: Vector2) -> void:
	var y := data.get_height(pos.x, pos.y)
	var root := Node3D.new()
	root.position = Vector3(pos.x, y, pos.y)
	root.rotation.y = deg_to_rad(18.0)
	root.rotation.z = deg_to_rad(-8.0)
	parent.add_child(root)
	var metal := MeshFactory.make_mat(Color(0.18, 0.26, 0.28), 0.32, 0.75, "metal")
	var tyre := MeshFactory.make_mat(Color(0.08, 0.08, 0.08), 0.85)
	for wx in [-0.58, 0.58]:
		var wheel := MeshInstance3D.new()
		var wm := TorusMesh.new()
		wm.inner_radius = 0.27
		wm.outer_radius = 0.34
		wheel.mesh = wm
		wheel.position = Vector3(wx, 0.35, 0.0)
		wheel.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		wheel.material_override = tyre
		root.add_child(wheel)
		var hub := MeshInstance3D.new()
		var hm := CylinderMesh.new()
		hm.top_radius = 0.045
		hm.bottom_radius = 0.045
		hm.height = 0.05
		hub.mesh = hm
		hub.position = Vector3(wx, 0.35, 0.0)
		hub.rotation_degrees = Vector3(90.0, 0.0, 0.0)
		hub.material_override = metal
		root.add_child(hub)
	_add_box_part(root, Vector3(-0.05, 0.55, 0.0), Vector3(0.86, 0.045, 0.045), metal, false, Vector3(0.0, 0.0, 25.0))
	_add_box_part(root, Vector3(-0.34, 0.57, 0.0), Vector3(0.045, 0.52, 0.045), metal, false, Vector3(0.0, 0.0, -12.0))
	_add_box_part(root, Vector3(0.42, 0.66, 0.0), Vector3(0.045, 0.62, 0.045), metal, false, Vector3(0.0, 0.0, -15.0))
	_add_box_part(root, Vector3(0.50, 0.98, 0.0), Vector3(0.05, 0.05, 0.52), metal, false)
	_add_box_part(root, Vector3(-0.35, 0.86, 0.0), Vector3(0.34, 0.06, 0.14), MeshFactory.make_mat(Color(0.22, 0.16, 0.12), 0.9), false)
	_add_box_part(root, Vector3(0.47, 0.72, 0.0), Vector3(0.26, 0.04, 0.06), metal, false, Vector3(0.0, 0.0, 18.0))


static func _add_shed(parent: Node3D, data: WorldTerrainData, pos: Vector2, rot_y: float) -> void:
	var y := data.get_height(pos.x, pos.y)
	var root := Node3D.new()
	root.position = Vector3(pos.x, y, pos.y)
	root.rotation.y = rot_y
	parent.add_child(root)
	var wall := MeshFactory.make_mat(Color(0.48, 0.38, 0.26), 0.90, 0.0, "wood")
	var trim := MeshFactory.make_mat(Color(0.32, 0.23, 0.14), 0.90, 0.0, "wood")
	var tin := MeshFactory.make_mat(Color(0.34, 0.38, 0.40), 0.55, 0.35, "metal")
	_add_box_part(root, Vector3(0.0, 0.08, 0.0), Vector3(4.2, 0.16, 3.5), MeshFactory.make_mat(Color(0.48, 0.45, 0.40), 0.9, 0.0, "stone"))
	_add_box_part(root, Vector3(0.0, 1.28, -1.62), Vector3(4.2, 2.4, 0.16), wall)
	_add_box_part(root, Vector3(-2.02, 1.28, 0.0), Vector3(0.16, 2.4, 3.4), wall)
	_add_box_part(root, Vector3(2.02, 1.28, 0.0), Vector3(0.16, 2.4, 3.4), wall)
	_add_box_part(root, Vector3(-1.38, 1.28, 1.62), Vector3(1.42, 2.4, 0.16), wall)
	_add_box_part(root, Vector3(1.38, 1.28, 1.62), Vector3(1.42, 2.4, 0.16), wall)
	_add_box_part(root, Vector3(0.0, 2.15, 1.62), Vector3(1.34, 0.70, 0.16), wall)
	_add_box_part(root, Vector3(0.0, 2.56, 0.0), Vector3(4.9, 0.12, 4.1), tin, true, Vector3(7.0, 0.0, 0.0))
	for sx in [-2.1, 2.1]:
		_add_box_part(root, Vector3(sx, 1.25, 0.0), Vector3(0.12, 2.5, 3.5), trim, false)
	_add_box_part(root, Vector3(1.15, 0.62, -1.1), Vector3(1.1, 0.9, 0.8), trim, false)
	_add_box_part(root, Vector3(-1.1, 0.95, -1.15), Vector3(0.10, 0.10, 3.0), trim, false)


static func _add_cottage_garden(parent: Node3D, data: WorldTerrainData, center: Vector2) -> void:
	var w := 8.6
	var d := 4.8
	var rng := RandomNumberGenerator.new()
	rng.seed = int(center.x * 131.0 + center.y * 17.0)
	var mat_soil := MeshFactory.make_mat(Color(0.36, 0.25, 0.15), 0.98)
	var mat_post := MeshFactory.make_mat(Color(0.44, 0.31, 0.17), 0.90, 0.0, "wood")
	var mat_rail := MeshFactory.make_mat(Color(0.56, 0.41, 0.23), 0.90, 0.0, "wood")
	var leaf_cols := [
		Color(0.30, 0.52, 0.18), Color(0.24, 0.45, 0.16), Color(0.38, 0.58, 0.21),
	]

	# Three double rows of vegetables on little soil mounds.
	for row in range(3):
		var rz := -1.35 + float(row) * 1.35
		for col in range(6):
			var px := -3.2 + float(col) * 1.28
			var wx := center.x + px
			var wz := center.y + rz
			var wy := data.get_height(wx, wz)
			var mound := MeshInstance3D.new()
			var mm := CylinderMesh.new()
			mm.top_radius = 0.38
			mm.bottom_radius = 0.44
			mm.height = 0.12
			mound.mesh = mm
			mound.position = Vector3(wx, wy + 0.06, wz)
			mound.material_override = mat_soil
			mound.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			parent.add_child(mound)
			var plant_col: Color = leaf_cols[(row + col) % leaf_cols.size()]
			for lobe in range(rng.randi_range(3, 5)):
				var ang := rng.randf() * TAU
				var dist := rng.randf_range(0.04, 0.22)
				var plant := MeshInstance3D.new()
				var pm := SphereMesh.new()
				pm.radius = rng.randf_range(0.14, 0.21)
				pm.height = pm.radius * 1.7
				plant.mesh = pm
				plant.position = Vector3(wx + cos(ang) * dist, wy + 0.20 + rng.randf_range(0.0, 0.12), wz + sin(ang) * dist)
				plant.scale = Vector3(1.0, rng.randf_range(0.9, 1.5), 1.0)
				plant.material_override = MeshFactory.make_mat(plant_col.lightened(rng.randf_range(-0.04, 0.05)), 0.9)
				parent.add_child(plant)

	# Marigold border at the path corners.
	for spot in [Vector2(-3.9, -2.1), Vector2(3.9, -2.1), Vector2(-3.9, 2.1), Vector2(3.9, 2.1)]:
		var sp: Vector2 = spot
		var wx := center.x + sp.x
		var wz := center.y + sp.y
		var wy := data.get_height(wx, wz)
		for i in range(4):
			var flower := MeshInstance3D.new()
			var fm := SphereMesh.new()
			fm.radius = 0.075
			fm.height = 0.10
			flower.mesh = fm
			flower.position = Vector3(wx + rng.randf_range(-0.28, 0.28), wy + rng.randf_range(0.20, 0.36), wz + rng.randf_range(-0.28, 0.28))
			flower.material_override = MeshFactory.make_mat(Color(0.92, 0.60, 0.16), 0.75)
			parent.add_child(flower)

	# Wattle fence: four sides, with a gap on the cottage-facing north edge.
	var sides := [
		{"a": Vector2(-w * 0.5, d * 0.5), "b": Vector2(w * 0.5, d * 0.5), "gap": true},
		{"a": Vector2(-w * 0.5, -d * 0.5), "b": Vector2(w * 0.5, -d * 0.5), "gap": true},
		{"a": Vector2(-w * 0.5, -d * 0.5), "b": Vector2(-w * 0.5, d * 0.5), "gap": false},
		{"a": Vector2(w * 0.5, -d * 0.5), "b": Vector2(w * 0.5, d * 0.5), "gap": false},
	]
	for side in sides:
		var a: Vector2 = side["a"]
		var b: Vector2 = side["b"]
		var seg_count := maxi(2, int(ceil(a.distance_to(b) / 1.6)))
		for i in range(seg_count + 1):
			var t := float(i) / float(seg_count)
			var p := a.lerp(b, t)
			if side["gap"] and absf(p.x) < 0.95:
				continue
			var wx := center.x + p.x
			var wz := center.y + p.y
			var wy := data.get_height(wx, wz)
			_add_box_part(parent, Vector3(wx, wy + 0.44, wz), Vector3(0.09, 0.88, 0.09), mat_post, false)
			if i < seg_count:
				var q := a.lerp(b, float(i + 1) / float(seg_count))
				if side["gap"] and absf(q.x) < 0.95:
					continue
				var mid := (p + q) * 0.5
				var mx := center.x + mid.x
				var mz := center.y + mid.y
				var my := data.get_height(mx, mz)
				var length := p.distance_to(q)
				var along_z := absf(q.y - p.y) > absf(q.x - p.x)
				for h in [0.26, 0.58]:
					_add_box_part(parent, Vector3(mx, my + h, mz), Vector3(length, 0.05, 0.06), mat_rail, false, Vector3(0.0, 90.0 if along_z else 0.0, 0.0))


static func _spawn_ambient_animals(parent: Node3D, data: WorldTerrainData) -> void:
	_add_ambient_animal(parent, data, "chicken", Vector2(11.0, 390.0), 3.2, 101)
	_add_ambient_animal(parent, data, "chicken", Vector2(18.0, 393.0), 2.6, 102)
	_add_ambient_animal(parent, data, "chicken", Vector2(24.0, 389.0), 3.0, 103)
	_add_ambient_animal(parent, data, "chicken", Vector2(38.0, 387.0), 2.4, 104)
	_add_ambient_animal(parent, data, "chicken", Vector2(46.0, 419.0), 2.8, 105)
	_add_ambient_animal(parent, data, "chicken", Vector2(96.0, 230.0), 2.2, 106)
	_add_ambient_animal(parent, data, "goat", Vector2(56.0, 410.0), 4.5, 201)
	_add_ambient_animal(parent, data, "goat", Vector2(-50.0, 350.0), 4.0, 202)
	_add_ambient_animal(parent, data, "cat", Vector2(-19.0, 379.0), 0.8, 301)
	_add_ambient_animal(parent, data, "cat", Vector2(30.0, 300.0), 1.2, 302)
	_add_ambient_animal(parent, data, "cat", Vector2(90.0, -30.0), 1.0, 303)
	_add_ambient_animal(parent, data, "dog", Vector2(14.0, 430.0), 6.0, 501)
	_add_ambient_animal(parent, data, "dog", Vector2(-40.0, 260.0), 7.0, 502)
	_add_ambient_animal(parent, data, "dog", Vector2(70.0, 350.0), 6.5, 503)
	_add_ambient_animal(parent, data, "dog", Vector2(95.0, -45.0), 5.0, 504)
	_add_ambient_animal(parent, data, "cow", Vector2(-98.0, 448.0), 5.5, 401)
	_add_ambient_animal(parent, data, "cow", Vector2(142.0, 430.0), 5.0, 402)


static func _add_ambient_animal(parent: Node3D, data: WorldTerrainData, kind: String, spot: Vector2, radius: float, seed_value: int) -> void:
	var y := data.get_height(spot.x, spot.y)
	parent.add_child(AmbientLife.create(kind, Vector3(spot.x, y, spot.y), radius, seed_value))


static func _add_loot_crate(parent: Node3D, data: WorldTerrainData, pos: Vector3, title: String, loot: Array[Dictionary]) -> void:
	var y := data.get_height(pos.x, pos.z)
	var crate := WorldInteractable.new()
	crate.position = Vector3(pos.x, y + 0.45, pos.z)
	var vis := _add_box_part(crate, Vector3.ZERO, Vector3(1.1, 0.9, 1.1), MeshFactory.make_mat(Color(0.54, 0.39, 0.22), 0.82, 0.0, "wood"))
	crate.setup_container(title, loot, vis)
	parent.add_child(crate)


static func _build_foliage_and_resources(parent: Node3D, data: WorldTerrainData, wind_shader: Shader) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 424242

	# 1. Harvestable Bamboo Grove (Our Village NW)
	var mat_bamboo := ShaderMaterial.new()
	mat_bamboo.shader = wind_shader
	mat_bamboo.set_shader_parameter("base_color", Color(0.22, 0.48, 0.16))
	mat_bamboo.set_shader_parameter("tip_color", Color(0.45, 0.72, 0.24))
	mat_bamboo.set_shader_parameter("sway_scale", 0.07)

	for i in range(34):
		var bx := rng.randf_range(-165.0, -78.0)
		var bz := rng.randf_range(205.0, 305.0)
		if data.is_water_at(bx, bz):
			continue
		var by := data.get_height(bx, bz)
		var node := WorldInteractable.new()
		node.position = Vector3(bx, by, bz)
		var vis := Node3D.new()
		node.add_child(vis)
		for k in range(3):
			var blen := rng.randf_range(4.8, 6.8)
			var stalk := MeshInstance3D.new()
			stalk.mesh = MeshFactory.create_tapered_limb(0.06, 0.11, blen, 7, 3, false)
			stalk.position = Vector3(rng.randf_range(-0.4, 0.4), blen * 0.5, rng.randf_range(-0.4, 0.4))
			stalk.rotation_degrees = Vector3(rng.randf_range(-3.0, 3.0), 0.0, rng.randf_range(-3.0, 3.0))
			stalk.material_override = mat_bamboo
			vis.add_child(stalk)
			# Leafy crown so culms read as bamboo, not bare green spikes.
			var leaves := MeshInstance3D.new()
			var lm := SphereMesh.new()
			lm.radius = 0.55
			lm.height = 0.8
			leaves.mesh = lm
			leaves.position = stalk.position + Vector3(0.0, blen * 0.52, 0.0)
			leaves.scale = Vector3(1.25, 0.75, 1.25)
			leaves.material_override = mat_bamboo
			vis.add_child(leaves)
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.55
		cyl.height = 5.5
		cs.shape = cyl
		cs.position = Vector3(0.0, 2.7, 0.0)
		sb.add_child(cs)
		node.add_child(sb)
		node.setup_harvest("Bamboo Cluster", "bamboo", 2, true, vis, cs, 35.0)
		parent.add_child(node)

	# 2. Choppable Trees (Hardwood & Village Palms)
	var mat_bark := MeshFactory.make_mat(Color(0.36, 0.25, 0.16), 0.90, 0.0, "wood")
	var mat_leaf_tropical := ShaderMaterial.new()
	mat_leaf_tropical.shader = wind_shader
	mat_leaf_tropical.set_shader_parameter("base_color", Color(0.14, 0.38, 0.12))
	mat_leaf_tropical.set_shader_parameter("tip_color", Color(0.30, 0.58, 0.18))
	mat_leaf_tropical.set_shader_parameter("sway_scale", 0.05)

	for i in range(42):
		var tx := rng.randf_range(-340.0, 340.0)
		var tz := rng.randf_range(-440.0, 480.0)
		if data.is_water_at(tx, tz) or data.get_splat(tx, tz).r > 0.18:
			continue
		if absf(tx) < 120.0 and tz > 170.0 and tz < 460.0 and Vector2(tx, tz - 320.0).length() < 95.0:
			continue
		if Vector2(tx, tz + 120.0).length() < 155.0:
			continue
		var ty := data.get_height(tx, tz)
		var tnode := WorldInteractable.new()
		tnode.position = Vector3(tx, ty, tz)
		var vis := Node3D.new()
		tnode.add_child(vis)

		var trunk := MeshInstance3D.new()
		trunk.mesh = MeshFactory.create_tapered_limb(0.22, 0.36, 5.2, 8, 2, false)
		trunk.position = Vector3(0.0, 2.5, 0.0)
		trunk.material_override = mat_bark
		vis.add_child(trunk)

		var crown_root := Node3D.new()
		crown_root.position = Vector3(0.0, 5.35, 0.0)
		vis.add_child(crown_root)
		var crown_r := rng.randf_range(2.0, 2.9)
		for k in range(9):
			var ang := float(k) / 9.0 * TAU + rng.randf_range(-0.35, 0.35)
			var dist := 0.0 if k == 0 else rng.randf_range(0.55, 1.05) * crown_r
			var lobe_r := crown_r * (0.58 if k == 0 else rng.randf_range(0.34, 0.48))
			var lobe := MeshInstance3D.new()
			var lm := SphereMesh.new()
			lm.radius = 1.0
			lm.height = 1.0
			lm.radial_segments = 9
			lm.rings = 5
			lobe.mesh = lm
			lobe.position = Vector3(cos(ang) * dist, rng.randf_range(-0.35, 0.55), sin(ang) * dist)
			lobe.scale = Vector3(lobe_r * 1.12, lobe_r * 0.84, lobe_r * 1.04)
			lobe.rotation.y = rng.randf() * TAU
			lobe.material_override = mat_leaf_tropical
			crown_root.add_child(lobe)

		var sb := StaticBody3D.new()
		var col := CollisionShape3D.new()
		var cc := CylinderShape3D.new()
		cc.radius = 0.42
		cc.height = 4.8
		col.shape = cc
		col.position = Vector3(0.0, 2.4, 0.0)
		sb.add_child(col)
		tnode.add_child(sb)
		tnode.setup_harvest("Hardwood Tree", "wood_log", 3, true, vis, col, 65.0)
		parent.add_child(tnode)

	# 3. Quick-Pickup Resources: Herbs, Paddy Rice, Coconuts, River Stones
	_scatter_pickups(parent, data, rng, "Medicinal Herb", "wild_herb", 1, 24, Color(0.25, 0.72, 0.34), Vector2(-180, 180), Vector2(-280, 440))
	_scatter_pickups(parent, data, rng, "Paddy Rice Tuft", "paddy_rice", 2, 22, Color(0.76, 0.74, 0.28), Vector2(-205, -100), Vector2(345, 455))
	_scatter_pickups(parent, data, rng, "Paddy Rice Tuft", "paddy_rice", 2, 18, Color(0.76, 0.74, 0.28), Vector2(120, 245), Vector2(285, 415))
	_scatter_pickups(parent, data, rng, "Green Coconut", "coconut", 1, 16, Color(0.36, 0.64, 0.20), Vector2(-130, 130), Vector2(220, 480))
	_scatter_pickups(parent, data, rng, "River Stone", "stone", 2, 26, Color(0.55, 0.56, 0.58), Vector2(-260, 220), Vector2(-200, 320))

	# 4. Village Coconut Palms & GPU Instanced Forest Canopy
	_build_village_palms(parent, data, rng, wind_shader)
	_build_instanced_forest(parent, data, rng, wind_shader)


static func _build_village_palms(parent: Node3D, data: WorldTerrainData, rng: RandomNumberGenerator, wind_shader: Shader) -> void:
	var trunk_mat := MeshFactory.make_mat(Color(0.46, 0.36, 0.26), 0.88, 0.0, "wood")
	var frond_mat := ShaderMaterial.new()
	frond_mat.shader = wind_shader
	frond_mat.set_shader_parameter("base_color", Color(0.16, 0.44, 0.14))
	frond_mat.set_shader_parameter("tip_color", Color(0.36, 0.64, 0.20))
	frond_mat.set_shader_parameter("sway_scale", 0.08)

	var palm_spots := [
		Vector2(-38, 430), Vector2(48, 445), Vector2(104, 385), Vector2(102, 285),
		Vector2(175, 175), Vector2(205, 250), Vector2(-95, 330), Vector2(-38, 210),
		Vector2(42, 205), Vector2(-115, 445), Vector2(18, 470), Vector2(-54, 465),
	]
	for p2 in palm_spots:
		var py := data.get_height(p2.x, p2.y)
		if py < WorldTerrainData.WATER_LEVEL + 0.4:
			continue
		var palm := Node3D.new()
		palm.position = Vector3(p2.x, py, p2.y)
		palm.rotation.y = rng.randf() * TAU
		parent.add_child(palm)

		var h := rng.randf_range(7.2, 9.8)
		# Kenney palm (CC0, height 1.515 u) scaled to the palm's target height.
		var kpalm = _add_kenney(palm, "res://assets/models/external/kenney_nature/tree_palm.glb", Vector3.ZERO, Vector3.ONE * (h / 1.515), 0.0)
		if kpalm != null:
			var psb := StaticBody3D.new()
			var pcs := CollisionShape3D.new()
			var pcyl := CylinderShape3D.new()
			pcyl.radius = 0.26; pcyl.height = 4.0
			pcs.shape = pcyl; pcs.position = Vector3(0.0, 2.0, 0.0)
			psb.add_child(pcs); palm.add_child(psb)
			continue
		var trunk := MeshInstance3D.new()
		trunk.mesh = MeshFactory.create_tapered_limb(0.14, 0.24, h, 8, 3, false)
		trunk.position = Vector3(0.0, h * 0.5, 0.0)
		trunk.rotation_degrees = Vector3(rng.randf_range(-5.0, 5.0), 0.0, rng.randf_range(-5.0, 5.0))
		trunk.material_override = trunk_mat
		palm.add_child(trunk)

		# G6: tapered, drooping fronds — 3 narrowing segments per frond, no planks.
		for f in range(7):
			var ang := (float(f) / 7.0) * TAU + rng.randf_range(-0.15, 0.15)
			var dir_h := Vector3(cos(ang), 0.0, sin(ang))
			var cursor := Vector3(0.0, h - 0.05, 0.0)
			var droops := [0.12, 0.55, 1.05] # radians downward per segment
			var widths := [0.30, 0.20, 0.09]
			for seg in range(3):
				var seg_len := 0.95
				var dir3 := (dir_h * cos(droops[seg]) + Vector3(0.0, -sin(droops[seg]), 0.0)).normalized()
				var frond := MeshInstance3D.new()
				var fm := BoxMesh.new()
				fm.size = Vector3(widths[seg], 0.025, seg_len)
				frond.mesh = fm
				frond.position = cursor + dir3 * (seg_len * 0.5)
				frond.rotation = Vector3(-droops[seg], -ang + PI * 0.5, 0.0)
				frond.material_override = frond_mat
				frond.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				palm.add_child(frond)
				cursor += dir3 * seg_len

		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.26
		cyl.height = 4.0
		cs.shape = cyl
		cs.position = Vector3(0.0, 2.0, 0.0)
		sb.add_child(cs)
		palm.add_child(sb)


static func _scatter_pickups(parent: Node3D, data: WorldTerrainData, rng: RandomNumberGenerator, title: String, item_id: String, amt: int, count: int, col: Color, rx: Vector2, rz: Vector2) -> void:
	var mat := MeshFactory.make_mat(col, 0.78)
	for i in range(count):
		var px := rng.randf_range(rx.x, rx.y)
		var pz := rng.randf_range(rz.x, rz.y)
		if data.is_water_at(px, pz):
			continue
		if data.get_splat(px, pz).r > 0.12:
			continue # keep pickups off roads
		var py := data.get_height(px, pz)
		var node := WorldInteractable.new()
		node.position = Vector3(px, py + 0.18, pz)
		var vis := MeshInstance3D.new()
		var sph := SphereMesh.new()
		sph.radius = 0.26
		sph.height = 0.42
		vis.mesh = sph
		vis.visibility_range_end = 75.0
		vis.material_override = mat
		node.add_child(vis)

		var area := Area3D.new()
		var cs := CollisionShape3D.new()
		var ss := SphereShape3D.new()
		ss.radius = 0.65
		cs.shape = ss
		area.add_child(cs)
		node.add_child(area)

		node.setup_harvest(title, item_id, amt, false, vis, cs, 10.0)
		parent.add_child(node)


static func _build_instanced_forest(parent: Node3D, data: WorldTerrainData, rng: RandomNumberGenerator, wind_shader: Shader) -> void:
	var tree_transforms: Array[Transform3D] = []
	var trunk_transforms: Array[Transform3D] = []
	var branch_transforms: Array[Transform3D] = []
	var tree_colors: Array = []

	for _i in range(950):
		var x := rng.randf_range(-740.0, 740.0)
		var z := rng.randf_range(-740.0, 720.0)
		if data.is_water_at(x, z):
			continue
		var s := data.get_splat(x, z)
		if s.r > 0.14 or s.g > 0.25:
			continue
		# Keep Village core & Town core open
		if absf(x) < 130.0 and z > 175.0 and z < 490.0:
			continue
		if Vector2(x, z + 115.0).length() < 165.0:
			continue
		if Vector2(x + 100.0, z + 200.0).length() < 85.0:
			continue
		var y := data.get_height(x, z)
		var sc := rng.randf_range(0.85, 1.85)
		var rot := rng.randf() * TAU
		var t_trunk := Transform3D(Basis(Vector3.UP, rot).scaled(Vector3(sc, sc * 1.15, sc)), Vector3(x, y + 2.4 * sc, z))
		trunk_transforms.append(t_trunk)
		# G3: >=5 lobes per tree (1 top + 5 side) instead of one lollipop sphere.
		var lobe_defs := [
			[Vector3(0.0, 1.15, 0.0), 0.62, false],
			[Vector3(0.95, 0.25, 0.30), 0.52, false], [Vector3(-0.90, 0.30, -0.35), 0.50, false],
			[Vector3(0.30, 0.10, 0.95), 0.48, true], [Vector3(-0.35, 0.05, -0.90), 0.49, true],
			[Vector3(0.65, -0.25, -0.65), 0.44, true],
		]
		var pal_idx := int(absf(x * 0.37 + z * 0.91)) % 5
		for li in range(lobe_defs.size()):
			var ld: Array = lobe_defs[li]
			var off_local: Vector3 = ld[0]
			var off := off_local.rotated(Vector3.UP, rot) * (2.3 * sc)
			var squash: float = [0.72, 0.78, 0.82, 0.85][li % 4]
			var lr := 2.5 * float(ld[1]) * sc
			var lt := Transform3D(Basis(Vector3.UP, rot + float(li) * 1.1).scaled(Vector3(lr / 2.5 * 1.08, lr / 2.5 * squash, lr / 2.5)), Vector3(x, y + 6.0 * sc, z) + off)
			tree_transforms.append(lt)
			tree_colors.append([pal_idx, bool(ld[2])])
		# Real branches: two angled limbs per tree from the trunk top.
		for b in range(2):
			var bang := rot + float(b) * 2.4 + sc
			var tilt := 0.85 if b == 0 else 1.05
			var bbasis := Basis(Vector3.UP, bang) * Basis(Vector3.RIGHT, tilt)
			var bdir := bbasis * Vector3.UP
			branch_transforms.append(Transform3D(Basis(bbasis.orthonormalized()).scaled(Vector3(sc, sc, sc)), Vector3(x, y + 4.9 * sc, z) + bdir * 1.05 * sc))

	# Kenney forest (CC0): whole-tree GLB meshes in 3 MultiMeshes (default/oak/
	# detailed). Procedural trunk+crown below is the fallback if extraction fails.
	var kenney_ok := false
	var k_meshes: Array = []
	for kp in ["tree_default", "tree_oak", "tree_detailed"]:
		var km := _kenney_mesh("res://assets/models/external/kenney_nature/%s.glb" % kp)
		if km != null:
			k_meshes.append(km)
	if k_meshes.size() == 3 and not trunk_transforms.is_empty():
		kenney_ok = true
		var buckets: Array = [[], [], []]
		for ti in range(trunk_transforms.size()):
			buckets[ti % 3].append(ti)
		var k_heights := [1.708, 1.226, 1.332]
		for b in range(3):
			if (buckets[b] as Array).is_empty():
				continue
			var kmm := MultiMesh.new()
			kmm.transform_format = MultiMesh.TRANSFORM_3D
			kmm.mesh = k_meshes[b]
			kmm.instance_count = (buckets[b] as Array).size()
			for j in range((buckets[b] as Array).size()):
				var tt: Transform3D = trunk_transforms[int(buckets[b][j])]
				var sc2: float = tt.basis.get_scale().x
				var ground := tt.origin - Vector3(0.0, 2.4 * sc2, 0.0)
				var kscale := sc2 * (6.2 / float(k_heights[b]))
				var kb := Basis(tt.basis.get_rotation_quaternion()).scaled(Vector3(kscale, kscale, kscale))
				kmm.set_instance_transform(j, Transform3D(kb, ground))
			var kmmi := MultiMeshInstance3D.new()
			kmmi.multimesh = kmm
			kmmi.add_to_group("foliage_lod")
			kmmi.visibility_range_end = 520.0
			kmmi.custom_aabb = AABB(Vector3(-760.0, -10.0, -760.0), Vector3(1520.0, 60.0, 1500.0))
			parent.add_child(kmmi)
	if not kenney_ok:
		var mm_trunk := MultiMesh.new()
		mm_trunk.transform_format = MultiMesh.TRANSFORM_3D
		var tc := CylinderMesh.new()
		tc.top_radius = 0.16
		tc.bottom_radius = 0.44
		tc.height = 5.2
		tc.radial_segments = 7
		mm_trunk.mesh = tc
		mm_trunk.instance_count = trunk_transforms.size()
		for i in range(trunk_transforms.size()):
			mm_trunk.set_instance_transform(i, trunk_transforms[i])

		var mmi_trunk := MultiMeshInstance3D.new()
		mmi_trunk.multimesh = mm_trunk
		mmi_trunk.material_override = MeshFactory.make_mat(Color(0.55, 0.42, 0.30), 0.92, 0.0, "wood") # bark texture
		mmi_trunk.add_to_group("foliage_lod")
		mmi_trunk.visibility_range_end = 480.0
		parent.add_child(mmi_trunk)

		var mm_crown := MultiMesh.new()
		mm_crown.transform_format = MultiMesh.TRANSFORM_3D
		mm_crown.use_colors = true
		# Rounded canopy sphere — the old cone (top_r 0.25 / bottom_r 2.6) read as
		# bare green spikes/cones at distance, a key "shit graphics" complaint.
		var cc := SphereMesh.new()
		cc.radius = 2.5
		cc.height = 5.0
		cc.radial_segments = 9
		cc.rings = 6
		mm_crown.mesh = cc
		mm_crown.instance_count = tree_transforms.size()
		# 5 canopy palettes (tint multipliers over leaf texture); underside lobes -15% V.
		var canopy_pals := [Color(1.00, 1.00, 0.90), Color(0.88, 1.00, 0.84), Color(1.05, 0.98, 0.86), Color(0.84, 0.96, 0.80), Color(0.96, 1.05, 0.94)]
		for i in range(tree_transforms.size()):
			mm_crown.set_instance_transform(i, tree_transforms[i])
			var pal: Color = canopy_pals[0]
			var under := false
			if i < tree_colors.size():
				pal = canopy_pals[int(tree_colors[i][0]) % 5]
				under = bool(tree_colors[i][1])
			var v := 0.85 if under else 1.0
			mm_crown.set_instance_color(i, Color(pal.r * v, pal.g * v, pal.b * v))

		# Branches (instanced, bark) — trees were trunk+blob; branches make the
		# silhouette read as a real tree at distance.
		if not branch_transforms.is_empty():
			var mm_br := MultiMesh.new()
			mm_br.transform_format = MultiMesh.TRANSFORM_3D
			var bc := CylinderMesh.new()
			bc.top_radius = 0.05
			bc.bottom_radius = 0.13
			bc.height = 2.6
			bc.radial_segments = 5
			mm_br.mesh = bc
			mm_br.instance_count = branch_transforms.size()
			for i in range(branch_transforms.size()):
				mm_br.set_instance_transform(i, branch_transforms[i])
			var mmi_br := MultiMeshInstance3D.new()
			mmi_br.multimesh = mm_br
			mmi_br.material_override = MeshFactory.make_mat(Color(0.50, 0.38, 0.27), 0.92, 0.0, "wood")
			mmi_br.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mmi_br.add_to_group("foliage_lod")
			mmi_br.visibility_range_end = 320.0
			parent.add_child(mmi_br)

		# Canopy: leaf-textured standard material (real leaf image detail) with
		# per-instance tint variation; wind sway kept on the smaller top layer.
		var crown_mat := StandardMaterial3D.new()
		crown_mat.albedo_texture = MeshFactory.get_albedo_texture("leaf")
		crown_mat.albedo_color = Color(0.75, 0.85, 0.70)
		crown_mat.roughness = 0.92
		crown_mat.uv1_scale = Vector3(2.5, 2.5, 2.5)

		var mmi_crown := MultiMeshInstance3D.new()
		mmi_crown.multimesh = mm_crown
		mmi_crown.material_override = crown_mat
		mmi_crown.add_to_group("foliage_lod")
		mmi_crown.visibility_range_end = 520.0
		parent.add_child(mmi_crown)

	# Collision for instanced forest (v1.0.1): MultiMesh trees had NO bodies
	# at all, so the player walked straight through every forest tree.
	# One StaticBody per 120 m cell, shared cylinder shape — cheap & solid.
	var trunk_shape := CylinderShape3D.new()
	trunk_shape.radius = 0.42
	trunk_shape.height = 5.6
	var cells: Dictionary = {}
	for t in trunk_transforms:
		var cell := Vector2i(floori(t.origin.x / 120.0), floori(t.origin.z / 120.0))
		if not cells.has(cell):
			cells[cell] = []
		(cells[cell] as Array).append(t)
	for cell in cells.keys():
		var body := StaticBody3D.new()
		body.position = Vector3(float(cell.x) * 120.0 + 60.0, 0.0, float(cell.y) * 120.0 + 60.0)
		for t in (cells[cell] as Array):
			var tt: Transform3D = t
			var cs := CollisionShape3D.new()
			cs.shape = trunk_shape
			var sc: float = tt.basis.get_scale().x
			cs.transform = Transform3D(Basis(tt.basis.get_rotation_quaternion()).scaled(Vector3(sc, sc, sc)), tt.origin - body.position)
			body.add_child(cs)
		parent.add_child(body)
