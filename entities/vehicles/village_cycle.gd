extends CharacterBody3D
## Rideable classic village bicycle for fast travel across Our Village, Bridges, and Valley Town.

const MeshFactory := preload("res://core/mesh_factory.gd")

const WHEEL_RADIUS := 0.36
const MAX_ROAD_SPEED := 14.5
const MAX_SPRINT_SPEED := 17.8
const MAX_GRASS_SPEED := 9.2
const MAX_WATER_SPEED := 4.0

var cycle_id: String = "village_cycle_1"
var cycle_name: String = "Village Cycle"
var rider: Node = null
var forward_speed: float = 0.0
var steer_angle: float = 0.0
var pedal_phase: float = 0.0
var headlamp_on: bool = false

var _tilt_root: Node3D
var _fork_pivot: Node3D
var _front_wheel: Node3D
var _rear_wheel: Node3D
var _crank_pivot: Node3D
var _headlamp_spot: SpotLight3D
var _rider_seat: Marker3D
var _world_ref: Node = null
var _bell_cd: float = 0.0


static func create_cycle(id: String, p_name: String, pos: Vector3, rot_y: float, frame_color: Color = Color(0.14, 0.30, 0.20)) -> CharacterBody3D:
	var c = new()
	c.cycle_id = id
	c.cycle_name = p_name
	c.position = pos
	c.rotation.y = rot_y
	c.add_to_group("cycles")
	c._build_bicycle_mesh(frame_color)
	return c


func _ready() -> void:
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.45
	_world_ref = GameManager.world_root

	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.46, 0.96, 1.62)
	col.shape = bs
	col.position = Vector3(0.0, 0.50, 0.0)
	add_child(col)


func _build_bicycle_mesh(frame_color: Color) -> void:
	var mat_frame := MeshFactory.make_mat(frame_color, 0.34, 0.72, "metal")
	var mat_chrome := MeshFactory.make_mat(Color(0.78, 0.80, 0.82), 0.22, 0.88)
	var mat_tire := MeshFactory.make_mat(Color(0.10, 0.10, 0.11), 0.88, 0.0, "stone")
	var mat_leather := MeshFactory.make_mat(Color(0.32, 0.18, 0.10), 0.78, 0.0, "cloth")
	var mat_dark := MeshFactory.make_mat(Color(0.14, 0.14, 0.15), 0.72, 0.1)

	_tilt_root = Node3D.new()
	add_child(_tilt_root)

	# Rear Wheel at Z = +0.54 (forward is -Z)
	_rear_wheel = _make_wheel(mat_tire, mat_chrome)
	_rear_wheel.position = Vector3(0.0, WHEEL_RADIUS, 0.54)
	_tilt_root.add_child(_rear_wheel)

	# Front Steering Fork + Wheel at Z = -0.56
	_fork_pivot = Node3D.new()
	_fork_pivot.position = Vector3(0.0, 0.78, -0.44)
	_fork_pivot.rotation_degrees = Vector3(16.0, 0.0, 0.0)
	_tilt_root.add_child(_fork_pivot)

	_front_wheel = _make_wheel(mat_tire, mat_chrome)
	_front_wheel.position = Vector3(0.0, -0.42, -0.02)
	_fork_pivot.add_child(_front_wheel)

	# Fork blades + Stem + Wide Village Handlebars
	for fx in [-0.055, 0.055]:
		_add_tube(_fork_pivot, Vector3(fx, -0.20, -0.01), Vector3(fx, 0.10, 0.0), 0.018, mat_frame)
	_add_tube(_fork_pivot, Vector3(0.0, 0.05, 0.0), Vector3(0.0, 0.24, 0.0), 0.020, mat_chrome)
	_add_tube(_fork_pivot, Vector3(-0.27, 0.24, 0.05), Vector3(0.27, 0.24, 0.05), 0.016, mat_chrome)
	for gx in [-0.25, 0.25]:
		_add_tube(_fork_pivot, Vector3(gx, 0.24, 0.05), Vector3(gx * 1.12, 0.23, 0.14), 0.022, mat_dark)

	# Brass Handlebar Bell
	var bell := MeshInstance3D.new()
	var bsph := SphereMesh.new()
	bsph.radius = 0.028
	bsph.height = 0.036
	bell.mesh = bsph
	bell.position = Vector3(0.14, 0.265, 0.05)
	bell.material_override = MeshFactory.make_mat(Color(0.86, 0.68, 0.24), 0.25, 0.85)
	_fork_pivot.add_child(bell)

	# Chrome Front Headlamp
	var lamp_body := MeshInstance3D.new()
	var lcyl := CylinderMesh.new()
	lcyl.top_radius = 0.042
	lcyl.bottom_radius = 0.032
	lcyl.height = 0.08
	lamp_body.mesh = lcyl
	lamp_body.rotation_degrees = Vector3(84.0, 0.0, 0.0)
	lamp_body.position = Vector3(0.0, 0.16, -0.07)
	lamp_body.material_override = mat_chrome
	_fork_pivot.add_child(lamp_body)

	_headlamp_spot = SpotLight3D.new()
	_headlamp_spot.position = Vector3(0.0, 0.16, -0.11)
	_headlamp_spot.rotation_degrees = Vector3(-16.0, 0.0, 0.0)
	_headlamp_spot.light_color = Color(1.0, 0.94, 0.78)
	_headlamp_spot.light_energy = 4.6
	_headlamp_spot.spot_range = 34.0
	_headlamp_spot.spot_angle = 32.0
	_headlamp_spot.shadow_enabled = false
	_headlamp_spot.visible = false
	_fork_pivot.add_child(_headlamp_spot)

	# Main Steel Diamond Frame
	var bb := Vector3(0.0, 0.34, 0.08)       # Bottom bracket crank center
	var seat_top := Vector3(0.0, 0.80, 0.20)
	var head_top := Vector3(0.0, 0.78, -0.44)
	var head_bot := Vector3(0.0, 0.63, -0.40)
	var rear_axle := Vector3(0.0, WHEEL_RADIUS, 0.54)

	_add_tube(_tilt_root, bb, seat_top, 0.020, mat_frame)
	_add_tube(_tilt_root, seat_top, head_top, 0.019, mat_frame)
	_add_tube(_tilt_root, bb, head_bot, 0.021, mat_frame)
	_add_tube(_tilt_root, head_bot, head_top, 0.024, mat_frame)
	for sx in [-0.045, 0.045]:
		_add_tube(_tilt_root, bb + Vector3(sx * 0.4, 0.0, 0.0), rear_axle + Vector3(sx, 0.0, 0.0), 0.014, mat_frame)
		_add_tube(_tilt_root, seat_top + Vector3(sx * 0.3, -0.06, 0.0), rear_axle + Vector3(sx, 0.0, 0.0), 0.013, mat_frame)

	# Rear Luggage Carrier Rack
	var rack := MeshInstance3D.new()
	var rbox := BoxMesh.new()
	rbox.size = Vector3(0.18, 0.03, 0.38)
	rack.mesh = rbox
	rack.position = Vector3(0.0, 0.76, 0.56)
	rack.material_override = mat_dark
	_tilt_root.add_child(rack)
	for sx in [-0.075, 0.075]:
		_add_tube(_tilt_root, Vector3(sx, 0.75, 0.66), rear_axle + Vector3(sx * 0.7, 0.0, 0.0), 0.010, mat_dark)

	# Leather Saddle + Seatpost
	_add_tube(_tilt_root, seat_top, seat_top + Vector3(0.0, 0.14, 0.02), 0.016, mat_chrome)
	var saddle := MeshInstance3D.new()
	var sbox := BoxMesh.new()
	sbox.size = Vector3(0.16, 0.055, 0.25)
	saddle.mesh = sbox
	saddle.position = seat_top + Vector3(0.0, 0.15, 0.02)
	saddle.material_override = mat_leather
	_tilt_root.add_child(saddle)

	# Crankset & Pedals
	_crank_pivot = Node3D.new()
	_crank_pivot.position = bb
	_tilt_root.add_child(_crank_pivot)
	var ring := MeshInstance3D.new()
	var rcyl := CylinderMesh.new()
	rcyl.top_radius = 0.095
	rcyl.bottom_radius = 0.095
	rcyl.height = 0.018
	ring.mesh = rcyl
	ring.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	ring.material_override = mat_chrome
	_crank_pivot.add_child(ring)

	for side in [-1.0, 1.0]:
		var arm_y: float = -0.14 * side
		_add_tube(_crank_pivot, Vector3(side * 0.07, 0.0, 0.0), Vector3(side * 0.08, arm_y, 0.0), 0.012, mat_chrome)
		var pedal := MeshInstance3D.new()
		var pbox := BoxMesh.new()
		pbox.size = Vector3(0.09, 0.024, 0.06)
		pedal.mesh = pbox
		pedal.position = Vector3(side * 0.125, arm_y, 0.0)
		pedal.material_override = mat_dark
		_crank_pivot.add_child(pedal)

	# Rider Seat Marker
	_rider_seat = Marker3D.new()
	_rider_seat.position = Vector3(0.0, 0.95, 0.22) # saddle top (was 0.34 = crank height, rider sank through frame)
	_tilt_root.add_child(_rider_seat)


func _make_wheel(mat_tire: Material, mat_chrome: Material) -> Node3D:
	var wheel := Node3D.new()
	var tire := MeshInstance3D.new()
	var tmesh := TorusMesh.new()
	tmesh.inner_radius = WHEEL_RADIUS - 0.045
	tmesh.outer_radius = WHEEL_RADIUS
	tire.mesh = tmesh
	tire.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	tire.material_override = mat_tire
	wheel.add_child(tire)

	var rim := MeshInstance3D.new()
	var rmesh := TorusMesh.new()
	rmesh.inner_radius = WHEEL_RADIUS - 0.068
	rmesh.outer_radius = WHEEL_RADIUS - 0.042
	rim.mesh = rmesh
	rim.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	rim.material_override = mat_chrome
	wheel.add_child(rim)

	var hub := MeshInstance3D.new()
	var hcyl := CylinderMesh.new()
	hcyl.top_radius = 0.025
	hcyl.bottom_radius = 0.025
	hcyl.height = 0.09
	hub.mesh = hcyl
	hub.rotation_degrees = Vector3(0.0, 0.0, 90.0)
	hub.material_override = mat_chrome
	wheel.add_child(hub)

	for i in range(6):
		var sp := MeshInstance3D.new()
		var sc := CylinderMesh.new()
		sc.top_radius = 0.005
		sc.bottom_radius = 0.005
		sc.height = (WHEEL_RADIUS - 0.05) * 2.0
		sp.mesh = sc
		sp.rotation_degrees = Vector3(float(i) * 30.0, 0.0, 0.0)
		sp.material_override = mat_chrome
		wheel.add_child(sp)
	return wheel


func _add_tube(parent: Node3D, a: Vector3, b: Vector3, radius: float, mat: Material) -> void:
	var diff := b - a
	var length := diff.length()
	if length < 0.005:
		return
	var mi := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = length
	mi.mesh = cyl
	mi.position = (a + b) * 0.5
	var dir := diff / length
	if absf(dir.dot(Vector3.UP)) > 0.995:
		mi.basis = Basis.IDENTITY
	else:
		mi.basis = Basis.looking_at(dir, Vector3.UP) * Basis(Vector3.RIGHT, -PI * 0.5)
	mi.material_override = mat
	parent.add_child(mi)


func get_prompt(_player: Node) -> String:
	if rider != null:
		return ""
	return "[E] Ride %s" % cycle_name


func get_sub_prompt(_player: Node) -> String:
	return "W/S Pedal · A/D Steer · Space Bell · F Headlamp"


func interact(player: Node) -> void:
	if rider != null:
		return
	if player.has_method("mount_cycle"):
		player.mount_cycle(self)


func set_headlamp(enabled: bool) -> void:
	headlamp_on = enabled
	if _headlamp_spot:
		_headlamp_spot.visible = enabled


func get_seat_world_position() -> Vector3:
	return _rider_seat.global_position if _rider_seat else global_position + Vector3(0.0, 0.95, 0.22)


func _physics_process(delta: float) -> void:
	_bell_cd = maxf(0.0, _bell_cd - delta)

	if rider == null or GameManager.state != GameManager.GameState.PLAYING:
		forward_speed = lerpf(forward_speed, 0.0, delta * 4.5)
		_tilt_root.rotation.z = lerpf(_tilt_root.rotation.z, 0.08, delta * 6.0) # Parked lean on kickstand
		if not is_on_floor():
			velocity.y -= 17.5 * delta
		velocity.x = 0.0
		velocity.z = 0.0
		move_and_slide()
		return

	var throttle := Input.get_action_strength("move_forward") - Input.get_action_strength("move_backward")
	var steer_in := Input.get_action_strength("move_left") - Input.get_action_strength("move_right")
	var sprinting: bool = Input.is_action_pressed("sprint") and rider.vitals.stamina > 8.0 and throttle > 0.1

	if Input.is_action_just_pressed("jump") and _bell_cd <= 0.0:
		_bell_cd = 0.45
		AudioManager.play_sfx("bell_ring", global_position, -3.0, 0.04)

	var surf := "dirt"
	var water_level := -100.0
	if _world_ref:
		if _world_ref.has_method("get_surface_type_at"):
			surf = _world_ref.get_surface_type_at(global_position.x, global_position.z)
		if _world_ref.has_method("get_water_height_at"):
			water_level = _world_ref.get_water_height_at(global_position.x, global_position.z)

	if water_level - global_position.y > 0.72:
		EventBus.notification_pushed.emit("Water is too deep for the bicycle!", "warn")
		if rider.has_method("dismount_cycle"):
			rider.dismount_cycle()
		return

	var max_spd := MAX_ROAD_SPEED
	if surf == "grass":
		max_spd = MAX_GRASS_SPEED
	elif surf == "water":
		max_spd = MAX_WATER_SPEED
	elif sprinting:
		max_spd = MAX_SPRINT_SPEED

	var target_spd := 0.0
	if throttle > 0.05:
		target_spd = throttle * max_spd
		if sprinting:
			rider.vitals.spend_stamina(delta * 8.5)
	elif throttle < -0.05:
		if forward_speed > 0.8:
			# Braking
			forward_speed = maxf(0.0, forward_speed - delta * 18.0)
			target_spd = forward_speed
		else:
			target_spd = throttle * 2.8
	else:
		# Coasting gently
		target_spd = forward_speed * (1.0 - delta * 0.85)

	var accel := 4.8 if throttle > 0.05 else 2.2
	forward_speed = lerpf(forward_speed, target_spd, delta * accel)

	# Steering scales naturally with speed
	var target_steer := steer_in * deg_to_rad(30.0)
	steer_angle = lerpf(steer_angle, target_steer, delta * 8.5)
	if absf(forward_speed) > 0.2:
		var turn_sign := 1.0 if forward_speed >= 0.0 else -1.0
		var turn_rate := steer_angle * clampf(absf(forward_speed) / 4.2, 0.25, 1.45) * 1.9 * turn_sign
		rotation.y += turn_rate * delta

	var fwd := -transform.basis.z
	velocity.x = fwd.x * forward_speed
	velocity.z = fwd.z * forward_speed
	if not is_on_floor():
		velocity.y -= 17.5 * delta
	move_and_slide()

	# Visual wheels, fork, crankset & turn lean
	var wheel_spin := (forward_speed / WHEEL_RADIUS) * delta
	_front_wheel.rotation.x -= wheel_spin
	_rear_wheel.rotation.x -= wheel_spin
	_fork_pivot.rotation.y = steer_angle
	_tilt_root.rotation.z = lerpf(_tilt_root.rotation.z, steer_angle * clampf(absf(forward_speed) / 10.0, 0.0, 0.55), delta * 10.0)
	if throttle > 0.05 or absf(forward_speed) > 1.2:
		pedal_phase += (forward_speed / 1.2) * delta
		_crank_pivot.rotation.x = -pedal_phase
