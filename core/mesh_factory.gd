extends RefCounted
## Shared procedural PBR material and smooth anatomical/architectural mesh builders.

static var _cached_normal_maps: Dictionary = {}
static var _cached_materials: Dictionary = {}
static var _cached_meshes: Dictionary = {}


static func clear_caches() -> void:
	_cached_normal_maps.clear()
	_cached_materials.clear()
	_cached_meshes.clear()


static func get_noise_normal(kind: String) -> NoiseTexture2D:
	if _cached_normal_maps.has(kind):
		return _cached_normal_maps[kind]
	var noise := FastNoiseLite.new()
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.as_normal_map = true
	match kind:
		"wood":
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
			noise.frequency = 0.08
			tex.bump_strength = 4.0
		"plaster":
			noise.noise_type = FastNoiseLite.TYPE_CELLULAR
			noise.frequency = 0.09
			tex.bump_strength = 2.8
		"metal":
			noise.noise_type = FastNoiseLite.TYPE_PERLIN
			noise.frequency = 0.14
			tex.bump_strength = 2.2
		"cloth":
			noise.noise_type = FastNoiseLite.TYPE_VALUE
			noise.frequency = 0.25
			tex.bump_strength = 1.6
		"stone":
			noise.noise_type = FastNoiseLite.TYPE_CELLULAR
			noise.frequency = 0.06
			tex.bump_strength = 6.0
		_:
			noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
			noise.frequency = 0.08
			tex.bump_strength = 3.0
	tex.noise = noise
	_cached_normal_maps[kind] = tex
	return tex


static var _cached_albedo: Dictionary = {}

static func get_albedo_texture(kind: String) -> Texture2D:
	if _cached_albedo.has(kind):
		return _cached_albedo[kind]
	var file := ""
	match kind:
		"plaster": file = "plaster"
		"wood": file = "wood"
		"stone": file = "stone"
		"metal": file = "tin"
		"brick": file = "brick"
		"roof_tile": file = "roof_tile"
		"leaf": file = "leaf"
	var tex: Texture2D = null
	if file != "":
		tex = load("res://assets/textures/%s.png" % file) as Texture2D
	_cached_albedo[kind] = tex
	return tex


static func make_mat(albedo: Color, roughness: float = 0.78, metallic: float = 0.0, detail_kind: String = "", double_sided: bool = false, triplanar: bool = true) -> StandardMaterial3D:
	var key := "%s_%.2f_%.2f_%s_%s_%s" % [albedo.to_html(), roughness, metallic, detail_kind, str(double_sided), str(triplanar)]
	if _cached_materials.has(key):
		return _cached_materials[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = albedo
	mat.roughness = roughness
	mat.metallic = metallic
	if double_sided:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if detail_kind != "":
		mat.normal_enabled = true
		mat.normal_texture = get_noise_normal(detail_kind)
		mat.normal_scale = 0.65
		# Real image textures (v1.0.1 graphics overhaul): plaster walls, tin
		# roofs, wood planks, stone — tinted by the material's albedo colour.
		var tex := get_albedo_texture(detail_kind)
		if tex:
			mat.albedo_texture = tex
		if triplanar:
			mat.uv1_triplanar = true
			var ts := 0.45
			match detail_kind:
				"plaster": ts = 0.32
				"stone": ts = 0.38
				"wood": ts = 0.5
				"metal": ts = 0.5
			mat.uv1_scale = Vector3(ts, ts, ts)
	_cached_materials[key] = mat
	return mat


static func create_tapered_limb(r_top: float, r_bottom: float, length: float, radial_segs: int = 12, rings: int = 4, origin_at_top: bool = true) -> ArrayMesh:
	var key := "limb_%.3f_%.3f_%.3f_%d_%d_%s" % [r_top, r_bottom, length, radial_segs, rings, str(origin_at_top)]
	if _cached_meshes.has(key):
		return _cached_meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y_start := 0.0 if origin_at_top else length * 0.5
	var y_end := -length if origin_at_top else -length * 0.5

	var ring_verts: Array[PackedVector3Array] = []
	for r_i in range(rings + 1):
		var t := float(r_i) / float(rings)
		var y := lerpf(y_start, y_end, t)
		var swell := sin(t * PI) * 0.09 * ((r_top + r_bottom) * 0.5)
		var rad := lerpf(r_top, r_bottom, t) + swell
		var row := PackedVector3Array()
		for s in range(radial_segs):
			var ang := (float(s) / float(radial_segs)) * TAU
			row.append(Vector3(cos(ang) * rad, y, sin(ang) * rad))
		ring_verts.append(row)

	for r_i in range(rings):
		var row_a := ring_verts[r_i]
		var row_b := ring_verts[r_i + 1]
		for s in range(radial_segs):
			var s_next := (s + 1) % radial_segs
			var a0 := row_a[s]
			var a1 := row_a[s_next]
			var b0 := row_b[s]
			var b1 := row_b[s_next]
			st.add_vertex(a0)
			st.add_vertex(b0)
			st.add_vertex(a1)
			st.add_vertex(a1)
			st.add_vertex(b0)
			st.add_vertex(b1)

	var top_center := Vector3(0.0, y_start + r_top * 0.25, 0.0)
	var bot_center := Vector3(0.0, y_end - r_bottom * 0.2, 0.0)
	var top_row := ring_verts[0]
	var bot_row := ring_verts[rings]
	for s in range(radial_segs):
		var s_next := (s + 1) % radial_segs
		st.add_vertex(top_center)
		st.add_vertex(top_row[s_next])
		st.add_vertex(top_row[s])

		st.add_vertex(bot_center)
		st.add_vertex(bot_row[s])
		st.add_vertex(bot_row[s_next])

	st.generate_normals()
	var mesh := st.commit()
	_cached_meshes[key] = mesh
	return mesh


static func create_cone_roof(radius: float, height: float, radial_segs: int = 16, overhang_drop: float = 0.12) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var apex := Vector3(0.0, height, 0.0)
	var mid_y := height * 0.42
	var mid_r := radius * 0.56
	for s in range(radial_segs):
		var a0 := (float(s) / float(radial_segs)) * TAU
		var a1 := (float(s + 1) / float(radial_segs)) * TAU
		var m0 := Vector3(cos(a0) * mid_r, mid_y, sin(a0) * mid_r)
		var m1 := Vector3(cos(a1) * mid_r, mid_y, sin(a1) * mid_r)
		var b0 := Vector3(cos(a0) * radius, -overhang_drop, sin(a0) * radius)
		var b1 := Vector3(cos(a1) * radius, -overhang_drop, sin(a1) * radius)

		st.add_vertex(apex)
		st.add_vertex(m1)
		st.add_vertex(m0)

		st.add_vertex(m0)
		st.add_vertex(m1)
		st.add_vertex(b0)
		st.add_vertex(m1)
		st.add_vertex(b1)
		st.add_vertex(b0)

	st.generate_normals()
	return st.commit()


static func create_dome(radius: float, height_scale: float = 1.0, segs: int = 16, rings: int = 8) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in range(rings):
		var phi0 := (float(r) / float(rings)) * (PI * 0.5)
		var phi1 := (float(r + 1) / float(rings)) * (PI * 0.5)
		for s in range(segs):
			var t0 := (float(s) / float(segs)) * TAU
			var t1 := (float(s + 1) / float(segs)) * TAU
			var p00 := Vector3(cos(t0) * cos(phi0) * radius, sin(phi0) * radius * height_scale, sin(t0) * cos(phi0) * radius)
			var p10 := Vector3(cos(t1) * cos(phi0) * radius, sin(phi0) * radius * height_scale, sin(t1) * cos(phi0) * radius)
			var p01 := Vector3(cos(t0) * cos(phi1) * radius, sin(phi1) * radius * height_scale, sin(t0) * cos(phi1) * radius)
			var p11 := Vector3(cos(t1) * cos(phi1) * radius, sin(phi1) * radius * height_scale, sin(t1) * cos(phi1) * radius)
			st.add_vertex(p00)
			st.add_vertex(p10)
			st.add_vertex(p01)
			st.add_vertex(p10)
			st.add_vertex(p11)
			st.add_vertex(p01)
	st.generate_normals()
	return st.commit()


static func _loft_bottom_to_top(st: SurfaceTool, rings: Array[PackedVector3Array], segs: int, bot_c: Vector3, top_c: Vector3) -> void:
	for r in range(rings.size() - 1):
		var a := rings[r]
		var b := rings[r + 1]
		for s in range(segs):
			var sn := (s + 1) % segs
			st.add_vertex(a[s])
			st.add_vertex(a[sn])
			st.add_vertex(b[s])
			st.add_vertex(a[sn])
			st.add_vertex(b[sn])
			st.add_vertex(b[s])

	for s in range(segs):
		var sn := (s + 1) % segs
		st.add_vertex(bot_c)
		st.add_vertex(rings[0][sn])
		st.add_vertex(rings[0][s])
		st.add_vertex(top_c)
		st.add_vertex(rings[rings.size() - 1][s])
		st.add_vertex(rings[rings.size() - 1][sn])


static func create_human_torso() -> ArrayMesh:
	if _cached_meshes.has("human_torso"):
		return _cached_meshes["human_torso"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := [
		[0.00, 0.168, 0.118, 0.004],  # Hip / hem
		[0.09, 0.156, 0.108, 0.008],  # Narrow waist
		[0.20, 0.175, 0.122, -0.004], # Ribcage
		[0.32, 0.212, 0.136, -0.012], # Pectoral chest
		[0.42, 0.228, 0.116, -0.002], # Broad upper shoulders
		[0.48, 0.105, 0.088, 0.004],  # Trapezius / collar slope
	]
	var segs := 18
	var rings: Array[PackedVector3Array] = []
	for spec in profile:
		var row := PackedVector3Array()
		var y: float = spec[0]
		var rx: float = spec[1]
		var rz: float = spec[2]
		var zo: float = spec[3]
		for s in range(segs):
			var ang := (float(s) / float(segs)) * TAU
			var cx := cos(ang)
			var sz := sin(ang)
			var front_chest := (-sz) * 0.012 if (sz < 0.0 and y > 0.22 and y < 0.40) else 0.0
			row.append(Vector3(cx * rx, y, sz * rz + zo - front_chest))
		rings.append(row)

	_loft_bottom_to_top(st, rings, segs, Vector3(0.0, 0.0, 0.004), Vector3(0.0, 0.485, 0.004))
	st.generate_normals()
	var mesh := st.commit()
	_cached_meshes["human_torso"] = mesh
	return mesh


static func create_human_head() -> ArrayMesh:
	if _cached_meshes.has("human_head"):
		return _cached_meshes["human_head"]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var profile := [
		[0.015, 0.022, 0.024, -0.056], # Chin tip
		[0.036, 0.055, 0.068, -0.034], # Lower jaw
		[0.068, 0.078, 0.090, -0.016], # Jawline / mouth level
		[0.105, 0.088, 0.100, -0.008], # Cheekbones
		[0.145, 0.092, 0.104, 0.000],  # Brow / temples
		[0.185, 0.088, 0.102, 0.006],  # Forehead curve
		[0.218, 0.066, 0.078, 0.008],  # Upper cranium
		[0.236, 0.025, 0.032, 0.006],  # Crown top
	]
	var segs := 18
	var rings: Array[PackedVector3Array] = []
	for spec in profile:
		var row := PackedVector3Array()
		var y: float = spec[0]
		var rx: float = spec[1]
		var rz: float = spec[2]
		var zc: float = spec[3]
		for s in range(segs):
			var ang := (float(s) / float(segs)) * TAU
			var cx := cos(ang)
			var sz := sin(ang)
			var x_pinch := 0.85 if (sz < 0.0 and y < 0.08) else 1.0
			row.append(Vector3(cx * rx * x_pinch, y, sz * rz + zc))
		rings.append(row)

	_loft_bottom_to_top(st, rings, segs, Vector3(0.0, 0.012, -0.054), Vector3(0.0, 0.240, 0.006))
	st.generate_normals()
	var mesh := st.commit()
	_cached_meshes["human_head"] = mesh
	return mesh


static func create_hair_lock(length: float = 0.09, width: float = 0.032, curve: float = 0.024) -> ArrayMesh:
	var key := "lock_%.2f_%.2f_%.2f" % [length, width, curve]
	if _cached_meshes.has(key):
		return _cached_meshes[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 5
	var segs := 6
	var rings: Array[PackedVector3Array] = []
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		var y := -t * length
		var z := -sin(t * PI * 0.7) * curve
		var rx := width * (1.0 - t * 0.85) * 0.5
		var rz := width * (1.0 - t * 0.85) * 0.35
		var row := PackedVector3Array()
		for s in range(segs):
			var ang := (float(s) / float(segs)) * TAU
			row.append(Vector3(cos(ang) * rx, y, sin(ang) * rz + z))
		rings.append(row)
	rings.reverse()
	_loft_bottom_to_top(st, rings, segs, Vector3(0.0, -length, -sin(PI * 0.7) * curve), Vector3(0.0, 0.0, 0.0))
	st.generate_normals()
	var mesh := st.commit()
	_cached_meshes[key] = mesh
	return mesh
