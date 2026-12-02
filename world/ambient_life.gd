extends Node3D
## Small decorative village animals that wander, peck and graze around their home.
## Purely cosmetic: no collision, no damage, no save state.

var kind: String = "chicken"
var home_position := Vector3.ZERO
var wander_radius := 3.0

var _rng := RandomNumberGenerator.new()
var _model: Node3D
var _head: Node3D
var _body: Node3D
var _left_leg: Node3D
var _right_leg: Node3D
var _legs: Array[Node3D] = []
var _tail: Node3D

var _time := 0.0
var _wait := 1.0
# v1.0.2: _process is capped (~25Hz near, ~12Hz far) via an accumulator
# staggered by instance id; sleep distance tightens on the Low preset.
var _tick_accum: float = 0.0
var _tick_seeded: bool = false
var _target := Vector3.ZERO
var _moving := false
var _speed := 0.4
var _phase := 0.0


static func create(animal_kind: String, pos: Vector3, radius: float, seed_value: int) -> Node3D:
	var animal = new()
	animal.kind = animal_kind
	animal.home_position = pos
	animal.position = pos
	animal.wander_radius = radius
	animal._rng.seed = seed_value
	animal._build_model()
	animal._target = pos
	return animal


func _ready() -> void:
	_time = _rng.randf_range(0.0, 12.0)
	_phase = _rng.randf_range(0.0, TAU)
	_wait = _rng.randf_range(0.6, 2.8)


const MeshFactory := preload("res://core/mesh_factory.gd")


func _mat(color: Color, roughness: float = 0.85) -> StandardMaterial3D:
	return MeshFactory.make_mat(color, roughness)


func _sphere(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color, scale: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = height
	mi.mesh = mesh
	mi.position = pos
	mi.scale = scale
	mi.material_override = _mat(color)
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = _mat(color)
	parent.add_child(mi)
	return mi


func _cylinder(parent: Node3D, top_r: float, bottom_r: float, height: float, pos: Vector3, color: Color, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_r
	mesh.bottom_radius = bottom_r
	mesh.height = height
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = _mat(color)
	parent.add_child(mi)
	return mi


func _build_model() -> void:
	_model = Node3D.new()
	_model.name = "Model"
	add_child(_model)
	match kind:
		"goat":
			_build_goat()
		"cat":
			_build_cat()
		"dog":
			_build_dog()
		"cow":
			_build_cow()
		_:
			_build_chicken()


func _build_chicken() -> void:
	var body_cols := [
		Color(0.88, 0.84, 0.74), Color(0.72, 0.58, 0.40),
		Color(0.45, 0.30, 0.20), Color(0.90, 0.88, 0.82),
	]
	var body_col: Color = body_cols[_rng.randi_range(0, body_cols.size() - 1)]
	var comb_col := Color(0.72, 0.14, 0.12)
	var beak_col := Color(0.92, 0.64, 0.16)
	var leg_col := Color(0.80, 0.52, 0.20)

	_body = _sphere(_model, 0.115, 0.23, Vector3(0.0, 0.22, 0.0), body_col, Vector3(0.95, 0.92, 1.25))

	for sx in [-0.105, 0.105]:
		_sphere(_model, 0.075, 0.15, Vector3(sx, 0.23, 0.01), body_col.darkened(0.06), Vector3(0.45, 0.8, 1.1))

	_tail = Node3D.new()
	_tail.position = Vector3(0.0, 0.29, 0.14)
	_model.add_child(_tail)
	var tail := MeshInstance3D.new()
	var tail_mesh := PrismMesh.new()
	tail_mesh.size = Vector3(0.10, 0.16, 0.04)
	tail.mesh = tail_mesh
	tail.rotation_degrees = Vector3(148.0, 0.0, 0.0)
	tail.material_override = _mat(body_col.darkened(0.10))
	_tail.add_child(tail)

	_head = Node3D.new()
	_head.position = Vector3(0.0, 0.285, -0.10)
	_model.add_child(_head)
	_sphere(_head, 0.058, 0.115, Vector3(0.0, 0.045, -0.015), body_col)
	_cylinder(_head, 0.004, 0.020, 0.052, Vector3(0.0, 0.036, -0.075), beak_col, Vector3(-90.0, 0.0, 0.0))
	_box(_head, Vector3(0.032, 0.045, 0.016), Vector3(0.0, 0.106, -0.014), comb_col)
	_box(_head, Vector3(0.016, 0.030, 0.016), Vector3(0.0, 0.088, -0.042), comb_col)
	_sphere(_head, 0.018, 0.05, Vector3(0.0, 0.012, -0.060), comb_col, Vector3(0.7, 1.0, 0.7))
	for ex in [-0.036, 0.036]:
		_box(_head, Vector3(0.012, 0.010, 0.010), Vector3(ex, 0.058, -0.045), Color(0.08, 0.06, 0.05))
		_box(_head, Vector3(0.008, 0.022, 0.016), Vector3(ex * 1.15, 0.075, -0.035), body_col.darkened(0.18))

	_left_leg = Node3D.new()
	_left_leg.position = Vector3(-0.045, 0.115, 0.005)
	_model.add_child(_left_leg)
	_cylinder(_left_leg, 0.008, 0.010, 0.115, Vector3(0.0, -0.057, 0.0), leg_col)
	_box(_left_leg, Vector3(0.045, 0.014, 0.062), Vector3(0.0, -0.115, -0.018), leg_col)
	_legs.append(_left_leg)

	_right_leg = Node3D.new()
	_right_leg.position = Vector3(0.045, 0.115, 0.005)
	_model.add_child(_right_leg)
	_cylinder(_right_leg, 0.008, 0.010, 0.115, Vector3(0.0, -0.057, 0.0), leg_col)
	_box(_right_leg, Vector3(0.045, 0.014, 0.062), Vector3(0.0, -0.115, -0.018), leg_col)
	_legs.append(_right_leg)

	_speed = _rng.randf_range(0.28, 0.45)


func _build_goat() -> void:
	var body_cols := [
		Color(0.82, 0.78, 0.68), Color(0.55, 0.44, 0.34),
		Color(0.70, 0.62, 0.50),
	]
	var body_col: Color = body_cols[_rng.randi_range(0, body_cols.size() - 1)]
	var horn_col := Color(0.42, 0.36, 0.26)
	var hoof_col := Color(0.22, 0.18, 0.15)

	_body = _sphere(_model, 0.28, 0.54, Vector3(0.0, 0.62, 0.02), body_col, Vector3(0.82, 0.80, 1.35))
	_sphere(_model, 0.17, 0.32, Vector3(0.0, 0.68, -0.30), body_col, Vector3(0.9, 0.9, 1.0))
	_box(_model, Vector3(0.24, 0.30, 0.10), Vector3(0.0, 0.60, 0.40), body_col.darkened(0.05), Vector3(-14.0, 0.0, 0.0))

	for sx in [-0.10, 0.10]:
		for sz in [-0.20, 0.20]:
			var leg := Node3D.new()
			leg.position = Vector3(sx, 0.23, sz)
			_model.add_child(leg)
			_cylinder(leg, 0.030, 0.038, 0.46, Vector3.ZERO, body_col.darkened(0.10))
			_box(leg, Vector3(0.075, 0.055, 0.10), Vector3(0.0, -0.202, -0.012), hoof_col)
			_legs.append(leg)

	_tail = Node3D.new()
	_tail.position = Vector3(0.0, 0.80, 0.40)
	_model.add_child(_tail)
	var tail := MeshInstance3D.new()
	var tail_mesh := PrismMesh.new()
	tail_mesh.size = Vector3(0.07, 0.20, 0.05)
	tail.mesh = tail_mesh
	tail.rotation_degrees = Vector3(24.0, 0.0, 0.0)
	tail.material_override = _mat(body_col.darkened(0.12))
	_tail.add_child(tail)

	_head = Node3D.new()
	_head.position = Vector3(0.0, 0.74, -0.38)
	_model.add_child(_head)
	_sphere(_head, 0.135, 0.26, Vector3(0.0, 0.0, -0.04), body_col.darkened(0.03))
	_box(_head, Vector3(0.115, 0.10, 0.20), Vector3(0.0, -0.045, -0.16), body_col.lightened(0.05), Vector3(-8.0, 0.0, 0.0))
	_box(_head, Vector3(0.045, 0.030, 0.035), Vector3(0.0, -0.040, -0.265), body_col.darkened(0.25))
	_sphere(_head, 0.025, 0.055, Vector3(0.0, -0.105, -0.165), body_col.darkened(0.20), Vector3(0.7, 1.2, 0.7))
	for ex in [-0.145, 0.145]:
		_box(_head, Vector3(0.11, 0.035, 0.055), Vector3(ex, 0.045, -0.035), body_col.darkened(0.10), Vector3(0.0, 0.0, 18.0 if ex > 0.0 else -18.0))
		_box(_head, Vector3(0.012, 0.010, 0.010), Vector3(ex * 0.42, 0.025, -0.155), Color(0.08, 0.06, 0.05))
	for ex in [-0.065, 0.065]:
		_cylinder(_head, 0.006, 0.025, 0.18, Vector3(ex, 0.145, 0.005), horn_col, Vector3(-22.0, 0.0, 26.0 if ex > 0.0 else -26.0))
		var tip := MeshInstance3D.new()
		var tip_mesh := PrismMesh.new()
		tip_mesh.size = Vector3(0.05, 0.09, 0.03)
		tip.mesh = tip_mesh
		tip.position = Vector3(ex * 1.4, 0.23, 0.06)
		tip.rotation_degrees = Vector3(-35.0, 0.0, 0.0)
		tip.material_override = _mat(horn_col)
		_head.add_child(tip)

	_speed = _rng.randf_range(0.18, 0.32)


func _build_cow() -> void:
	var body_cols := [
		Color(0.55, 0.38, 0.24), Color(0.60, 0.32, 0.21),
		Color(0.76, 0.70, 0.58), Color(0.40, 0.31, 0.24),
	]
	var body_col: Color = body_cols[_rng.randi_range(0, body_cols.size() - 1)]
	var patch_col := Color(0.90, 0.87, 0.78)
	var hoof_col := Color(0.20, 0.16, 0.13)
	var horn_col := Color(0.72, 0.65, 0.50)
	var muzzle_col := Color(0.72, 0.54, 0.48)

	_body = _sphere(_model, 0.56, 1.12, Vector3(0.0, 1.02, 0.02), body_col, Vector3(0.88, 0.82, 1.42))
	_sphere(_model, 0.34, 0.68, Vector3(0.0, 1.17, -0.58), body_col, Vector3(1.0, 1.0, 0.9))
	_sphere(_model, 0.31, 0.62, Vector3(0.0, 1.12, 0.62), body_col.darkened(0.04), Vector3(0.95, 0.95, 0.9))

	# Irregular cream patches half-buried in the hide.
	_sphere(_model, 0.32, 0.64, Vector3(0.40, 1.10, 0.18), patch_col, Vector3(0.34, 0.78, 1.05))
	_sphere(_model, 0.27, 0.54, Vector3(-0.38, 1.21, -0.30), patch_col, Vector3(0.32, 0.64, 0.88))
	_sphere(_model, 0.22, 0.44, Vector3(0.30, 1.32, 0.55), patch_col, Vector3(0.45, 0.55, 0.85))

	# Legs, hooves and the udder.
	for sx in [-0.30, 0.30]:
		for sz in [-0.44, 0.46]:
			var leg := Node3D.new()
			leg.position = Vector3(sx, 0.58, sz)
			_model.add_child(leg)
			_cylinder(leg, 0.045, 0.062, 0.56, Vector3(0.0, -0.28, 0.0), body_col.darkened(0.08))
			_box(leg, Vector3(0.10, 0.075, 0.13), Vector3(0.0, -0.545, -0.012), hoof_col)
			_legs.append(leg)
	_sphere(_model, 0.17, 0.34, Vector3(0.0, 0.58, 0.34), muzzle_col.darkened(0.05), Vector3(0.90, 0.72, 1.0))
	for tx in [-0.07, 0.07]:
		for tz in [0.28, 0.40]:
			_cylinder(_model, 0.012, 0.018, 0.10, Vector3(tx, 0.48, tz), muzzle_col.darkened(0.15))

	# Neck and head.
	_cylinder(_model, 0.16, 0.23, 0.58, Vector3(0.0, 1.29, -0.70), body_col, Vector3(-56.0, 0.0, 0.0))
	_head = Node3D.new()
	_head.position = Vector3(0.0, 1.30, -0.94)
	_model.add_child(_head)
	_sphere(_head, 0.20, 0.40, Vector3(0.0, 0.02, 0.0), body_col, Vector3(0.90, 0.95, 1.05))
	_box(_head, Vector3(0.19, 0.15, 0.25), Vector3(0.0, -0.065, -0.22), muzzle_col, Vector3(-6.0, 0.0, 0.0))
	_box(_head, Vector3(0.115, 0.035, 0.04), Vector3(0.0, -0.045, -0.345), muzzle_col.darkened(0.30))
	for ex in [-0.095, 0.095]:
		_box(_head, Vector3(0.024, 0.024, 0.016), Vector3(ex, 0.085, -0.175), Color(0.07, 0.06, 0.05))
		_box(_head, Vector3(0.125, 0.052, 0.075), Vector3(ex * 2.55, 0.085, 0.010), body_col.darkened(0.12), Vector3(0.0, 0.0, -18.0 if ex < 0.0 else 18.0))
	# Cream blaze and short horns.
	_sphere(_head, 0.105, 0.21, Vector3(0.0, 0.10, -0.135), patch_col, Vector3(0.55, 0.85, 0.60))
	for ex in [-0.10, 0.10]:
		_cylinder(_head, 0.012, 0.028, 0.17, Vector3(ex, 0.215, 0.02), horn_col, Vector3(-8.0, 0.0, 26.0 if ex > 0.0 else -26.0))

	_tail = Node3D.new()
	_tail.position = Vector3(0.0, 1.22, 0.79)
	_model.add_child(_tail)
	_cylinder(_tail, 0.018, 0.028, 0.58, Vector3(0.0, -0.27, 0.02), body_col.darkened(0.08))
	_sphere(_tail, 0.055, 0.13, Vector3(0.0, -0.55, 0.03), body_col.darkened(0.22), Vector3(0.85, 1.3, 0.85))

	_speed = _rng.randf_range(0.14, 0.25)



func _build_dog() -> void:
	var body_cols := [
		Color(0.55, 0.38, 0.22), Color(0.30, 0.26, 0.24), Color(0.72, 0.60, 0.42),
	]
	var body_col: Color = body_cols[_rng.randi_range(0, body_cols.size() - 1)]
	_body = _sphere(_model, 0.21, 0.38, Vector3(0.0, 0.34, 0.02), body_col, Vector3(0.95, 0.9, 1.5))
	for sx in [-0.12, 0.12]:
		_sphere(_model, 0.07, 0.13, Vector3(sx, 0.14, -0.16), body_col.darkened(0.05), Vector3(0.8, 1.6, 0.8))
		_sphere(_model, 0.085, 0.16, Vector3(sx, 0.20, 0.20), body_col.darkened(0.03), Vector3(0.7, 1.2, 1.3))
	_head = Node3D.new()
	_head.position = Vector3(0.0, 0.50, -0.24)
	_model.add_child(_head)
	_sphere(_head, 0.13, 0.25, Vector3(0.0, 0.02, -0.02), body_col)
	_box(_head, Vector3(0.11, 0.08, 0.16), Vector3(0.0, -0.03, -0.14), body_col.lightened(0.06))
	_box(_head, Vector3(0.045, 0.03, 0.03), Vector3(0.0, -0.015, -0.225), Color(0.10, 0.09, 0.09))
	for ex in [-0.10, 0.10]:
		_box(_head, Vector3(0.05, 0.14, 0.03), Vector3(ex, -0.03, 0.02), body_col.darkened(0.18))
	_tail = Node3D.new()
	_tail.position = Vector3(0.0, 0.44, 0.30)
	_model.add_child(_tail)
	var tail := MeshInstance3D.new()
	var tail_mesh := CylinderMesh.new()
	tail_mesh.top_radius = 0.018
	tail_mesh.bottom_radius = 0.028
	tail_mesh.height = 0.30
	tail.mesh = tail_mesh
	tail.rotation_degrees = Vector3(55.0, 0.0, 0.0)
	tail.material_override = _mat(body_col.darkened(0.05))
	_tail.add_child(tail)

func _build_cat() -> void:
	var body_cols := [
		Color(0.78, 0.48, 0.22), Color(0.42, 0.40, 0.38), Color(0.88, 0.82, 0.72),
	]
	var body_col: Color = body_cols[_rng.randi_range(0, body_cols.size() - 1)]
	_body = _sphere(_model, 0.155, 0.28, Vector3(0.0, 0.20, 0.02), body_col, Vector3(0.95, 0.85, 1.45))
	for sx in [-0.10, 0.10]:
		_sphere(_model, 0.055, 0.10, Vector3(sx, 0.09, -0.12), body_col.darkened(0.05), Vector3(0.8, 1.4, 0.8))
		_sphere(_model, 0.07, 0.13, Vector3(sx * 0.8, 0.15, 0.16), body_col.darkened(0.03), Vector3(0.7, 1.0, 1.3))

	_head = Node3D.new()
	_head.position = Vector3(0.0, 0.29, -0.16)
	_model.add_child(_head)
	_sphere(_head, 0.10, 0.19, Vector3(0.0, 0.02, -0.02), body_col)
	_box(_head, Vector3(0.075, 0.045, 0.05), Vector3(0.0, -0.025, -0.115), body_col.lightened(0.08))
	_box(_head, Vector3(0.018, 0.018, 0.012), Vector3(0.0, -0.035, -0.142), Color(0.62, 0.36, 0.34))
	for ex in [-0.055, 0.055]:
		var ear := MeshInstance3D.new()
		var ear_mesh := PrismMesh.new()
		ear_mesh.size = Vector3(0.065, 0.085, 0.03)
		ear.mesh = ear_mesh
		ear.position = Vector3(ex, 0.115, -0.005)
		ear.rotation_degrees = Vector3(0.0, 0.0, -12.0 if ex < 0.0 else 12.0)
		ear.material_override = _mat(body_col.darkened(0.06))
		_head.add_child(ear)
		_box(_head, Vector3(0.014, 0.010, 0.010), Vector3(ex * 0.55, 0.030, -0.096), Color(0.18, 0.30, 0.16))

	_tail = Node3D.new()
	_tail.position = Vector3(0.0, 0.17, 0.22)
	_model.add_child(_tail)
	_cylinder(_tail, 0.018, 0.024, 0.44, Vector3(0.0, 0.0, 0.20), body_col.darkened(0.04), Vector3(74.0, 0.0, 0.0))

	_speed = 0.0


func _process(delta: float) -> void:
	var p := GameManager.player
	var low := GameManager.graphics_preset == "Low"
	var sleep_sq := 3025.0 if low else 5625.0 # sleep > 55m on Low, > 75m otherwise
	var far_sq := 900.0 if low else 1600.0 # far tier starts 30m on Low, 40m otherwise
	var interval := 0.04 # ~25Hz near
	if p:
		var dist_sq := global_position.distance_squared_to(p.global_position)
		if dist_sq > sleep_sq:
			return
		if dist_sq > far_sq:
			interval = 0.083 # ~12Hz far
	if interval > 0.0:
		if not _tick_seeded:
			_tick_seeded = true
			_tick_accum = -float(get_instance_id() % 6) * (interval / 6.0)
		_tick_accum += delta
		if _tick_accum < interval:
			return
		delta = _tick_accum
		_tick_accum = 0.0
	_time += delta
	match kind:
		"cat":
			_animate_cat(delta)
		"dog":
			_animate_cat(delta) # dogs share the wander/idle routine
		"goat":
			_animate_goat(delta)
		"cow":
			_animate_cow(delta)
		_:
			_animate_chicken(delta)


func _animate_chicken(delta: float) -> void:
	var night := TimeWeather.current_hour >= 20.0 or TimeWeather.current_hour < 5.5
	if night:
		_head.rotation.x = lerpf(_head.rotation.x, 0.35, delta * 2.0)
		_model.position.y = lerpf(_model.position.y, 0.0, delta * 4.0)
		return

	if _moving:
		_walk_step(delta, 8.5, 0.055)
		_head.rotation.x = lerpf(_head.rotation.x, 0.0, delta * 7.0)
		for i in range(_legs.size()):
			_legs[i].rotation.x = sin(_time * 11.0 + (PI if i % 2 == 1 else 0.0)) * 0.55
	else:
		_wait -= delta
		for leg in _legs:
			leg.rotation.x = lerpf(leg.rotation.x, 0.0, delta * 8.0)
		_model.position.y = lerpf(_model.position.y, 0.0, delta * 6.0)
		var peck := maxf(0.0, sin(_time * 1.35 + _phase) - 0.55) / 0.45
		_head.rotation.x = lerpf(_head.rotation.x, peck * 0.95, delta * 10.0)
		if _wait <= 0.0:
			_choose_target()
	if _tail:
		_tail.rotation.y = sin(_time * 2.2 + _phase) * 0.10


func _animate_goat(delta: float) -> void:
	var night := TimeWeather.current_hour >= 20.0 or TimeWeather.current_hour < 5.5
	if night:
		_head.rotation.x = lerpf(_head.rotation.x, 0.25, delta * 1.5)
		_model.position.y = lerpf(_model.position.y, 0.0, delta * 3.0)
		return

	if _moving:
		_walk_step(delta, 5.2, 0.03)
		_head.rotation.x = lerpf(_head.rotation.x, 0.0, delta * 4.0)
		for i in range(_legs.size()):
			var offset := PI if (i == 0 or i == 3) else 0.0
			_legs[i].rotation.x = sin(_time * 6.5 + offset) * 0.42
	else:
		_wait -= delta
		for leg in _legs:
			leg.rotation.x = lerpf(leg.rotation.x, 0.0, delta * 5.0)
		_model.position.y = lerpf(_model.position.y, 0.0, delta * 5.0)
		var graze := maxf(0.0, sin(_time * 0.8 + _phase) - 0.30) / 0.70
		_head.rotation.x = lerpf(_head.rotation.x, graze * 0.75, delta * 3.0)
		if _wait <= 0.0:
			_choose_target()
	if _tail:
		_tail.rotation.y = sin(_time * 3.1 + _phase) * 0.35


func _animate_cow(delta: float) -> void:
	var night := TimeWeather.current_hour >= 20.0 or TimeWeather.current_hour < 5.5
	if night:
		_head.rotation.x = lerpf(_head.rotation.x, 0.30, delta * 1.2)
		_model.position.y = lerpf(_model.position.y, 0.0, delta * 2.5)
		if _tail:
			_tail.rotation.y = sin(_time * 1.1 + _phase) * 0.22
		return

	if _moving:
		_walk_step(delta, 3.4, 0.018)
		_head.rotation.x = lerpf(_head.rotation.x, 0.0, delta * 3.0)
		for i in range(_legs.size()):
			var offset := PI if (i == 0 or i == 3) else 0.0
			_legs[i].rotation.x = sin(_time * 3.9 + offset) * 0.34
	else:
		_wait -= delta
		for leg in _legs:
			leg.rotation.x = lerpf(leg.rotation.x, 0.0, delta * 4.0)
		_model.position.y = lerpf(_model.position.y, 0.0, delta * 4.0)
		var graze := maxf(0.0, sin(_time * 0.55 + _phase) - 0.40) / 0.60
		_head.rotation.x = lerpf(_head.rotation.x, graze * 0.68, delta * 2.0)
		_head.rotation.y = sin(_time * 0.28 + _phase) * 0.11 * (1.0 - graze)
		if _wait <= 0.0:
			_choose_target()
	if _tail:
		_tail.rotation.y = sin(_time * 1.6 + _phase) * 0.42
		_tail.rotation.x = sin(_time * 0.9 + _phase) * 0.10


func _animate_cat(delta: float) -> void:
	var breathe := sin(_time * 1.8 + _phase) * 0.012
	_model.position.y = breathe
	if _head:
		_head.rotation.y = sin(_time * 0.45 + _phase) * 0.16
	if _tail:
		_tail.rotation.y = sin(_time * 1.1 + _phase) * 0.30
		_tail.rotation.x = sin(_time * 0.7) * 0.05


func _walk_step(delta: float, bob_speed: float, bob_height: float) -> void:
	var to_target := Vector3(_target.x - position.x, 0.0, _target.z - position.z)
	var dist := to_target.length()
	if dist < 0.30:
		_moving = false
		_wait = _rng.randf_range(2.2, 6.5)
		_model.position.y = 0.0
		for leg in _legs:
			leg.rotation.x = 0.0
		return
	var dir := to_target / dist
	var step := _speed * delta
	position.x += dir.x * step
	position.z += dir.z * step
	var target_rot := atan2(-dir.x, -dir.z)
	_model.rotation.y = lerp_angle(_model.rotation.y, target_rot, delta * 5.0)
	position.y = lerpf(position.y, _ground_height(position.x, position.z), delta * 8.0)
	_model.position.y = absf(sin(_time * bob_speed)) * bob_height


func _choose_target() -> void:
	for attempt in range(5):
		var angle := _rng.randf() * TAU
		var radius := _rng.randf_range(0.6, wander_radius)
		var tx := home_position.x + cos(angle) * radius
		var tz := home_position.z + sin(angle) * radius
		var gy := _ground_height(tx, tz)
		if gy < 1.9:
			continue
		_target = Vector3(tx, gy, tz)
		_moving = true
		_wait = _rng.randf_range(1.5, 5.5)
		return
	_wait = _rng.randf_range(1.0, 2.5)


func _ground_height(x: float, z: float) -> float:
	var world = GameManager.world_root
	if world and world.has_method("get_terrain_height"):
		return float(world.get_terrain_height(x, z))
	return home_position.y
