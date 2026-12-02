extends Node3D
## Master combined 3D open world hosting terrain, water, atmosphere, landmarks, player & placed buildings.

const MeshFactory := preload("res://core/mesh_factory.gd")
const WorldTerrainData := preload("res://world/terrain/world_terrain_data.gd")
const WorldBuilder := preload("res://world/world_builder.gd")
const PlayerController := preload("res://entities/player/player_controller.gd")
const WorldInteractable := preload("res://world/interactables/interactable_props.gd")

var terrain_data: WorldTerrainData
var player: PlayerController
var sun_light: DirectionalLight3D
var world_env: WorldEnvironment
var rain_particles: GPUParticles3D
var placed_buildings_root: Node3D
var placed_records: Array[Dictionary] = []

var _water_ray_helper: RayCast3D
var _terrain_mat: ShaderMaterial

# v1.0.2 quality state. _base_fog_density is the preset's fog floor:
# TimeWeather varies fog AROUND this value instead of overwriting it.
var _quality_preset: String = "Medium"
var _base_fog_density: float = 0.00125
var _light_cull_range: float = 0.0 # 0 = no distance culling (Medium/High)
var _light_check_timer: float = 0.0
var _light_rescan_timer: float = 0.0
var _world_lights: Array[OmniLight3D] = []
var _lights_dirty: bool = true


func get_base_fog_density() -> float:
	return _base_fog_density


func get_quality_preset() -> String:
	return _quality_preset


var build_complete := false


func is_mobile_renderer() -> bool:
	return RenderingServer.get_current_rendering_method() == "mobile"


func _ready() -> void:
	GameManager.world_root = self
	terrain_data = WorldTerrainData.new()
	_setup_environment()
	_setup_rain_particles()


## Async world build — called by Main (directly or via the loading screen).
## Reports progress in 0..1 through `progress(fraction, label)`.
func build_world_async(progress: Callable) -> void:
	if build_complete:
		return
	var terrain_shader := load("res://shaders/terrain.gdshader") as Shader
	var water_shader := load("res://shaders/water.gdshader") as Shader
	var wind_shader := load("res://shaders/wind_foliage.gdshader") as Shader
	var terrain_mat := ShaderMaterial.new()
	terrain_mat.shader = terrain_shader
	terrain_mat.set_shader_parameter("grass_tex", load("res://assets/textures/external/grass_ambientcg_1024.jpg"))
	terrain_mat.set_shader_parameter("dirt_tex", load("res://assets/textures/external/dirt_ambientcg_1024.jpg"))
	terrain_mat.set_shader_parameter("asphalt_tex", load("res://assets/textures/external/road_asphalt_polyhaven_1024.jpg"))
	_terrain_mat = terrain_mat

	if progress.is_valid():
		progress.call(0.02, "Terrain তৈরি হচ্ছে… / Building terrain…")
	await WorldBuilder.build_terrain_chunks_async(self, terrain_data, terrain_mat,
		func(f: float) -> void:
			if progress.is_valid():
				progress.call(0.02 + f * 0.38, "Terrain তৈরি হচ্ছে… / Building terrain…"))

	if progress.is_valid():
		progress.call(0.42, "নদী ও পানি… / River & water…")
	WorldBuilder.build_water_plane(self, water_shader)
	await get_tree().process_frame

	if progress.is_valid():
		progress.call(0.45, "গ্রাম তৈরি হচ্ছে… / Building village…")
	await WorldBuilder.build_all_landmarks(self, terrain_data, wind_shader,
		func(f: float) -> void:
			if progress.is_valid():
				progress.call(0.45 + f * 0.40, "গ্রাম তৈরি হচ্ছে… / Building village…"))

	placed_buildings_root = Node3D.new()
	placed_buildings_root.name = "PlayerBuildings"
	add_child(placed_buildings_root)

	if progress.is_valid():
		progress.call(0.90, "গ্রামবাসী আসছে… / Villagers arriving…")
	player = PlayerController.new()
	var spawn_y := terrain_data.get_height(0.0, 440.0)
	player.position = Vector3(0.0, spawn_y + 0.25, 440.0)
	player.set_world_reference(self)
	add_child(player)
	await get_tree().process_frame

	TimeWeather.register_scene_nodes(sun_light, world_env, rain_particles, player)
	AudioManager.register_world_audio(player, terrain_data.get_river_audio_samples())
	apply_quality_preset(GameManager.graphics_preset)
	build_complete = true
	if progress.is_valid():
		progress.call(1.0, "প্রস্তুত! / Ready!")


## Throttled interior/world light re-evaluation (v1.0.2): the Low <28m
## light rule must follow the player, not just apply once at preset time.
func _process(delta: float) -> void:
	if _light_cull_range <= 0.0 and not _lights_dirty:
		return
	_light_check_timer -= delta
	_light_rescan_timer -= delta
	if _light_check_timer > 0.0:
		return
	_light_check_timer = 0.35
	if _light_rescan_timer <= 0.0:
		_light_rescan_timer = 4.0
		_collect_world_lights()
	_update_light_visibility()


## Every OmniLight3D owned by the world itself — not just the
## "interior_lights" group (house fire/lamp): porch, stall, gazebo,
## street and town lamps included. The player's own torch/flashlight
## subtree is skipped so carried lights are never culled.
func _collect_world_lights() -> void:
	_world_lights.clear()
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n == player:
			continue
		if n is OmniLight3D:
			_world_lights.append(n)
		for c in n.get_children():
			stack.append(c)


func _update_light_visibility() -> void:
	if not player:
		return
	var range_sq := _light_cull_range * _light_cull_range
	var ppos := player.global_position
	for light_node in _world_lights:
		if not is_instance_valid(light_node):
			continue
		if _light_cull_range <= 0.0:
			light_node.visible = true
		else:
			light_node.visible = light_node.global_position.distance_squared_to(ppos) < range_sq
	_lights_dirty = false


func apply_quality_preset(preset: String) -> void:
	_quality_preset = preset
	_lights_dirty = true
	var env := world_env.environment if world_env else null
	var mobile := is_mobile_renderer()
	var foliage_end := 400.0
	# SSAO/SSIL do not exist in the Mobile renderer (engine warns + ignores
	# them) — only enable on Forward+ (PC High). Mobile gets fake AO baked
	# into the terrain/foliage shaders instead.
	var use_ss := not mobile
	if _terrain_mat:
		_terrain_mat.set_shader_parameter("detail_level", 0.0 if preset == "Low" else 1.0)
	match preset:
		"Low":
			RenderingServer.directional_shadow_atlas_set_size(1024, false)
			if sun_light:
				# v1.0.2: sun shadows fully OFF on Low (biggest single GPU
				# win on low-end phones); atlas kept at 1024 for other casters.
				sun_light.shadow_enabled = false
				sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				sun_light.directional_shadow_max_distance = 70.0
				sun_light.shadow_normal_bias = 1.2
			_base_fog_density = 0.0019
			_light_cull_range = 28.0
			if env:
				env.ssao_enabled = false
				env.ssil_enabled = false
				env.glow_enabled = false
				env.fog_density = _base_fog_density
				env.set_meta("base_fog_density", _base_fog_density)
			if rain_particles:
				rain_particles.amount = 350
			foliage_end = 200.0
		"Medium":
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			if sun_light:
				sun_light.shadow_enabled = true
				sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
				sun_light.directional_shadow_max_distance = 130.0
				sun_light.shadow_normal_bias = 0.9
			_base_fog_density = 0.00125
			_light_cull_range = 0.0
			if env:
				env.ssao_enabled = use_ss
				env.ssao_radius = 1.3
				env.ssil_enabled = false
				env.glow_enabled = true
				env.glow_intensity = 0.28
				env.fog_density = _base_fog_density
				env.set_meta("base_fog_density", _base_fog_density)
			if rain_particles:
				rain_particles.amount = 850
			foliage_end = 400.0
		_: # High
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
			if sun_light:
				sun_light.shadow_enabled = true
				sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
				sun_light.directional_shadow_max_distance = 250.0
				sun_light.shadow_normal_bias = 0.6
			_base_fog_density = 0.00095
			_light_cull_range = 0.0
			if env:
				env.ssao_enabled = use_ss
				env.ssao_radius = 1.6
				env.ssil_enabled = use_ss
				env.glow_enabled = true
				env.glow_intensity = 0.35
				env.fog_density = _base_fog_density
				env.set_meta("base_fog_density", _base_fog_density)
			if rain_particles:
				rain_particles.amount = 1400
			foliage_end = 560.0

	for node in get_tree().get_nodes_in_group("foliage_lod"):
		if node is GeometryInstance3D:
			# Preserve per-type base ranges set by the builder (grass 160,
			# branches 320, crowns 520): scale them by the tier factor
			# instead of flattening every node to one uniform range.
			if not node.has_meta("foliage_base_end"):
				node.set_meta("foliage_base_end", node.visibility_range_end)
			var base_end: float = float(node.get_meta("foliage_base_end"))
			if base_end <= 0.0:
				base_end = 560.0
			node.visibility_range_end = base_end * (foliage_end / 560.0)
			node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	# Immediate pass; _process keeps re-evaluating as the player moves.
	_collect_world_lights()
	_update_light_visibility()


func _setup_environment() -> void:
	sun_light = DirectionalLight3D.new()
	sun_light.name = "SunLight"
	sun_light.shadow_enabled = true
	sun_light.directional_shadow_max_distance = 260.0
	sun_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	add_child(sun_light)

	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.16, 0.42, 0.78)
	sky_mat.sky_horizon_color = Color(0.62, 0.78, 0.88)
	sky_mat.sun_angle_max = 25.0
	sky_mat.sun_curve = 0.08
	sky_mat.ground_bottom_color = Color(0.14, 0.18, 0.14)
	sky_mat.ground_horizon_color = Color(0.55, 0.65, 0.70)
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.03
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.72
	env.ssao_enabled = false
	env.ssao_radius = 1.6
	env.ssil_enabled = false
	env.glow_enabled = true
	env.glow_intensity = 0.3
	env.fog_enabled = true
	env.fog_sky_affect = 0.45
	env.fog_sun_scatter = 0.12
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_density = 0.00082
	env.set_meta("base_fog_density", 0.00082)
	env.fog_sky_affect = 0.22
	env.fog_light_color = Color(0.72, 0.79, 0.82)
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.0
	env.adjustment_contrast = 1.05
	env.adjustment_saturation = 1.04

	world_env = WorldEnvironment.new()
	world_env.name = "WorldEnvironment"
	world_env.environment = env
	add_child(world_env)


func _setup_rain_particles() -> void:
	rain_particles = GPUParticles3D.new()
	rain_particles.name = "MonsoonRain"
	rain_particles.amount = 1400
	rain_particles.lifetime = 0.85
	rain_particles.emitting = false
	rain_particles.visibility_aabb = AABB(Vector3(-24, -20, -24), Vector3(48, 30, 48))

	var pmat := ParticleProcessMaterial.new()
	pmat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pmat.emission_box_extents = Vector3(18.0, 1.0, 18.0)
	pmat.direction = Vector3(0.15, -1.0, 0.08)
	pmat.spread = 4.0
	pmat.initial_velocity_min = 24.0
	pmat.initial_velocity_max = 32.0
	pmat.gravity = Vector3(0.0, -9.8, 0.0)
	rain_particles.process_material = pmat

	var streak := BoxMesh.new()
	streak.size = Vector3(0.025, 0.75, 0.025)
	var smat := StandardMaterial3D.new()
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.albedo_color = Color(0.75, 0.85, 0.95, 0.38)
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak.material = smat
	rain_particles.draw_pass_1 = streak
	add_child(rain_particles)


func get_terrain_height(x: float, z: float) -> float:
	return terrain_data.get_height(x, z)


func get_water_height_at(x: float, z: float) -> float:
	if terrain_data.is_water_at(x, z):
		return WorldTerrainData.WATER_LEVEL
	return -100.0


func get_surface_type_at(x: float, z: float) -> String:
	return terrain_data.get_surface_type_at(x, z)


func get_region_at(x: float, z: float) -> Dictionary:
	return terrain_data.get_region_at(x, z)


func is_looking_at_water(cam_pos: Vector3, cam_dir: Vector3, max_dist: float) -> Variant:
	if absf(cam_dir.y) < 0.01:
		return null
	var t := (WorldTerrainData.WATER_LEVEL - cam_pos.y) / cam_dir.y
	if t <= 0.2 or t > max_dist:
		return null
	var hit := cam_pos + cam_dir * t
	if terrain_data.is_water_at(hit.x, hit.z):
		return hit
	return null


func spawn_player_building(build_id: String, pos: Vector3, rot_y: float) -> void:
	placed_records.append({
		"id": build_id,
		"pos": [pos.x, pos.y, pos.z],
		"rot_y": rot_y,
	})
	_instantiate_building_visual(build_id, pos, rot_y)


func _instantiate_building_visual(build_id: String, pos: Vector3, rot_y: float) -> void:
	if build_id == "campfire":
		var cf := WorldInteractable.new()
		cf.position = pos
		cf.rotation.y = rot_y
		cf.setup_campfire(true)
		placed_buildings_root.add_child(cf)
		return

	var root := Node3D.new()
	root.position = pos
	root.rotation.y = rot_y
	placed_buildings_root.add_child(root)

	var mat_bamboo := MeshFactory.make_mat(Color(0.52, 0.64, 0.32), 0.78, 0.0, "wood")
	var mat_wood := MeshFactory.make_mat(Color(0.46, 0.32, 0.19), 0.84, 0.0, "wood")
	var mat_cloth := MeshFactory.make_mat(Color(0.82, 0.78, 0.68), 0.85, 0.0, "cloth", true)

	match build_id:
		"storage_chest":
			var crate := WorldInteractable.new()
			crate.position = Vector3(0.0, 0.4, 0.0)
			var vis := WorldBuilder._add_box_part(crate, Vector3.ZERO, Vector3(1.2, 0.8, 0.8), mat_wood)
			crate.setup_container("Player Storage Chest", [{"id": "firewood", "count": 2}], vis)
			root.add_child(crate)
		"rain_catcher":
			WorldBuilder._add_box_part(root, Vector3(0.0, 0.45, 0.0), Vector3(1.1, 0.9, 1.1), mat_wood)
			WorldBuilder._add_box_part(root, Vector3(0.0, 1.35, 0.0), Vector3(1.4, 0.08, 1.4), mat_cloth, false, Vector3(12.0, 0.0, 0.0))
			var catch := WorldInteractable.new()
			catch.position = Vector3(0.0, 0.95, 0.0)
			var w_vis := WorldBuilder._add_box_part(catch, Vector3.ZERO, Vector3(0.7, 0.12, 0.7), MeshFactory.make_mat(Color(0.28, 0.65, 0.85), 0.15), false)
			var area := Area3D.new()
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(1.1, 1.1, 1.1)
			cs.shape = bs
			area.add_child(cs)
			catch.add_child(area)
			catch.setup_harvest("Clean Rain Catcher", "boiled_water", 1, false, w_vis, cs, 10.0)
			root.add_child(catch)
		"bamboo_wall":
			WorldBuilder._add_box_part(root, Vector3(0.0, 1.2, 0.0), Vector3(3.2, 2.4, 0.35), mat_bamboo)
		"timber_shelter":
			WorldBuilder._add_box_part(root, Vector3(0.0, 1.25, -1.4), Vector3(3.4, 2.5, 0.25), mat_bamboo)
			WorldBuilder._add_box_part(root, Vector3(-1.6, 1.25, 0.0), Vector3(0.25, 2.5, 2.8), mat_bamboo)
			WorldBuilder._add_box_part(root, Vector3(1.6, 1.25, 0.0), Vector3(0.25, 2.5, 2.8), mat_bamboo)
			WorldBuilder._add_box_part(root, Vector3(0.0, 2.6, 0.0), Vector3(3.8, 0.16, 3.4), mat_wood, true, Vector3(12.0, 0.0, 0.0))
			var bed := WorldInteractable.new()
			bed.position = Vector3(0.0, 0.15, 0.0)
			bed.setup_sleep_spot("Shelter Bedroll")
			root.add_child(bed)
			var sb := StaticBody3D.new()
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(1.2, 0.3, 2.0)
			cs.shape = bs
			sb.add_child(cs)
			bed.add_child(sb)
			WorldBuilder._add_box_part(bed, Vector3.ZERO, Vector3(1.2, 0.22, 2.0), mat_cloth, false)


func export_placed_buildings() -> Array:
	return placed_records.duplicate(true)


func import_placed_buildings(list: Array) -> void:
	for c in placed_buildings_root.get_children():
		c.queue_free()
	placed_records.clear()
	for rec in list:
		if rec is Dictionary:
			var p = rec.get("pos", [0.0, 5.0, 400.0])
			var pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
			var ry := float(rec.get("rot_y", 0.0))
			var bid := str(rec.get("id", "campfire"))
			spawn_player_building(bid, pos, ry)
