extends CharacterBody3D
## Playable PC controller for Imon Khan: 3rd/1st person camera, Jolt physics, vitals, gathering & building.

const HumanoidRig := preload("res://entities/player/imon_rig.gd")
const PlayerInventory := preload("res://entities/player/player_inventory.gd")
const PlayerVitals := preload("res://entities/player/player_vitals.gd")
const PlayerProgress := preload("res://entities/player/player_progress.gd")

const WALK_SPEED := 4.4
const SPRINT_SPEED := 7.6
const CROUCH_SPEED := 2.4
const SWIM_SPEED := 3.1
const JUMP_VELOCITY := 5.6
const GRAVITY := 17.5

var rig: Node3D
var inventory: PlayerInventory
var vitals: PlayerVitals
var progress: PlayerProgress

var cam_pivot: Node3D
var spring_arm: SpringArm3D
var camera: Camera3D
var interact_ray: RayCast3D
var shelter_ray: RayCast3D

var yaw: float = 0.0 # Facing -Z (North toward Mosque)
var pitch: float = -0.18
var first_person: bool = false
var shoulder_side: float = 1.0
var third_person_dist: float = 3.4
var crouching: bool = false
var flashlight_on: bool = false

var build_mode: bool = false
var active_build_id: String = "campfire"
var build_rotation_y: float = 0.0
var _build_ghost: MeshInstance3D
var _build_ghost_mat: StandardMaterial3D

var _step_timer: float = 0.0
var _action_cooldown: float = 0.0
var _current_interactable: Node = null
var _world_ref: Node = null
var _last_region_name: String = ""
var _attack_flash_timer: float = 0.0
var _body_col: CollisionShape3D
var current_cycle: CharacterBody3D = null
var sitting_bench: Node3D = null


func _ready() -> void:
	add_to_group("player")
	GameManager.player = self
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = 0.35

	_body_col = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.76
	_body_col.shape = cap
	_body_col.position = Vector3(0.0, 0.88, 0.0)
	add_child(_body_col)

	rig = HumanoidRig.create_character(true)
	add_child(rig)

	inventory = PlayerInventory.new()
	add_child(inventory)

	vitals = PlayerVitals.new()
	add_child(vitals)

	progress = PlayerProgress.new()
	add_child(progress)

	_setup_camera_rig()
	_setup_build_ghost()

	EventBus.equipped_item_changed.connect(_on_equipped_item_changed)
	rig.set_equipped_tool(inventory.get_equipped_id())


func set_world_reference(w: Node) -> void:
	_world_ref = w


func _setup_camera_rig() -> void:
	cam_pivot = Node3D.new()
	cam_pivot.position = Vector3(0.0, 1.56, 0.0)
	add_child(cam_pivot)

	spring_arm = SpringArm3D.new()
	spring_arm.spring_length = third_person_dist
	spring_arm.collision_mask = 1
	spring_arm.position = Vector3(0.42, 0.08, 0.0)
	spring_arm.add_excluded_object(get_rid())
	cam_pivot.add_child(spring_arm)

	camera = Camera3D.new()
	camera.fov = GameManager.third_person_fov
	camera.far = 900.0
	camera.near = 0.08
	spring_arm.add_child(camera)

	interact_ray = RayCast3D.new()
	interact_ray.target_position = Vector3(0.0, 0.0, -8.2)
	interact_ray.collision_mask = 3
	interact_ray.collide_with_areas = true
	interact_ray.collide_with_bodies = true
	interact_ray.add_exception(self)
	camera.add_child(interact_ray)

	shelter_ray = RayCast3D.new()
	shelter_ray.position = Vector3(0.0, 1.5, 0.0)
	shelter_ray.target_position = Vector3(0.0, 7.0, 0.0)
	shelter_ray.collision_mask = 1
	shelter_ray.add_exception(self)
	add_child(shelter_ray)


func _setup_build_ghost() -> void:
	_build_ghost = MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(1.4, 0.6, 1.4)
	_build_ghost.mesh = bmesh
	_build_ghost_mat = StandardMaterial3D.new()
	_build_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_build_ghost_mat.albedo_color = Color(0.2, 0.9, 0.4, 0.45)
	_build_ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_build_ghost.material_override = _build_ghost_mat
	_build_ghost.visible = false
	_build_ghost.top_level = true
	add_child(_build_ghost)


func _on_equipped_item_changed(item_id: String) -> void:
	rig.set_equipped_tool(item_id)


func _unhandled_input(event: InputEvent) -> void:
	if GameManager.state != GameManager.GameState.PLAYING:
		return

	if event is InputEventMouseMotion:
		yaw -= event.relative.x * GameManager.mouse_sensitivity
		pitch = clampf(pitch - event.relative.y * GameManager.mouse_sensitivity, deg_to_rad(-68.0), deg_to_rad(62.0))
		return

	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and not first_person:
			third_person_dist = maxf(2.0, third_person_dist - 0.55)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and not first_person:
			third_person_dist = minf(7.5, third_person_dist + 0.55)

	if event.is_action_pressed("toggle_camera"):
		first_person = not first_person
		rig.set_first_person_mode(first_person)
		AudioManager.play_ui("ui_click", -10.0)

	if event.is_action_pressed("swap_shoulder") and not first_person:
		shoulder_side *= -1.0

	if event.is_action_pressed("toggle_flashlight"):
		if current_cycle != null:
			current_cycle.set_headlamp(not current_cycle.headlamp_on)
			AudioManager.play_ui("ui_click", -8.0)
		elif inventory.get_count("flashlight") > 0:
			flashlight_on = not flashlight_on
			rig.set_flashlight(flashlight_on)
			AudioManager.play_ui("ui_click", -8.0)
		else:
			EventBus.notification_pushed.emit("You need a Flashlight in your pack.", "warn")

	if event.is_action_pressed("crouch") and current_cycle == null:
		crouching = not crouching

	if event.is_action_pressed("toggle_build") and current_cycle == null:
		toggle_build_mode()

	if event.is_action_pressed("rotate_build") and build_mode:
		build_rotation_y += deg_to_rad(45.0)

	for i in range(8):
		if event.is_action_pressed("hotbar_%d" % (i + 1)):
			inventory.select_hotbar(i)
			if build_mode:
				toggle_build_mode(false)

	if event.is_action_pressed("interact"):
		if sitting_bench != null:
			stand_from_bench()
		elif current_cycle != null:
			dismount_cycle()
		else:
			_perform_interact()

	if event.is_action_pressed("primary_action") and current_cycle == null:
		_perform_primary_action()


func toggle_build_mode(force_state: Variant = null) -> void:
	if force_state is bool:
		build_mode = force_state
	else:
		build_mode = not build_mode
	_build_ghost.visible = build_mode
	if build_mode:
		_refresh_build_ghost_mesh()
	EventBus.build_mode_toggled.emit(build_mode, active_build_id)


func select_build_blueprint(build_id: String) -> void:
	if not ItemDatabase.buildables.has(build_id):
		return
	active_build_id = build_id
	toggle_build_mode(true)


func _refresh_build_ghost_mesh() -> void:
	var bp: Dictionary = ItemDatabase.buildables.get(active_build_id, {})
	var sz: Vector3 = bp.get("size", Vector3(1.4, 0.6, 1.4))
	var box := BoxMesh.new()
	box.size = sz
	_build_ghost.mesh = box


func _physics_process(delta: float) -> void:
	if GameManager.state != GameManager.GameState.PLAYING:
		return

	_action_cooldown = maxf(0.0, _action_cooldown - delta)
	_attack_flash_timer = maxf(0.0, _attack_flash_timer - delta)

	if sitting_bench != null:
		_process_sitting(delta)
		return

	if current_cycle != null:
		_process_cycling(delta)
		return

	# Water & terrain surface checks
	var water_level := -10.0
	if _world_ref and _world_ref.has_method("get_water_height_at"):
		water_level = _world_ref.get_water_height_at(global_position.x, global_position.z)
	var water_depth := water_level - global_position.y
	vitals.in_water = water_depth > 0.35

	# Movement vectors aligned to camera yaw
	var input_vec := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var basis_yaw := Basis(Vector3.UP, yaw)
	var move_dir := (basis_yaw * Vector3(input_vec.x, 0.0, input_vec.y)).normalized()

	var wants_sprint := Input.is_action_pressed("sprint") and not crouching and not vitals.in_water and vitals.stamina > 6.0 and input_vec.y < -0.1
	var target_speed := WALK_SPEED
	if vitals.in_water and water_depth > 0.85:
		target_speed = SWIM_SPEED
	elif crouching:
		target_speed = CROUCH_SPEED
	elif wants_sprint:
		target_speed = SPRINT_SPEED

	# Weight penalty when carrying near max weight
	var max_weight := inventory.get_max_weight()
	var carry_ratio := inventory.get_total_weight() / maxf(1.0, max_weight)
	if carry_ratio > 1.0:
		target_speed *= 0.68

	var horiz_vel := Vector3(velocity.x, 0.0, velocity.z)
	var target_vel := move_dir * target_speed
	var accel := 12.0 if is_on_floor() else 4.5
	horiz_vel = horiz_vel.lerp(target_vel, delta * accel)
	velocity.x = horiz_vel.x
	velocity.z = horiz_vel.z

	if vitals.in_water and water_depth > 1.05:
		# Buoyancy float
		var target_swim_y := water_level - 1.15
		velocity.y = lerpf(velocity.y, (target_swim_y - global_position.y) * 5.0, delta * 6.0)
	else:
		if not is_on_floor():
			velocity.y -= GRAVITY * delta
		elif Input.is_action_just_pressed("jump") and vitals.spend_stamina(8.0):
			velocity.y = JUMP_VELOCITY
			crouching = false

	move_and_slide()

	# Rotate Imon Khan smoothly
	var h_speed := Vector2(velocity.x, velocity.z).length()
	if first_person:
		rig.rotation.y = yaw
	elif h_speed > 0.25:
		var move_yaw := atan2(-velocity.x, -velocity.z)
		rig.rotation.y = lerp_angle(rig.rotation.y, move_yaw, delta * 12.0)
	else:
		# Subtle turn toward camera yaw if idle & swinging
		if _attack_flash_timer > 0.0:
			rig.rotation.y = lerp_angle(rig.rotation.y, yaw, delta * 18.0)

	# Camera Rig Update
	var target_cam_y := 1.15 if crouching else 1.56
	if first_person:
		target_cam_y = 1.24 if crouching else 1.62
	cam_pivot.position.y = lerpf(cam_pivot.position.y, target_cam_y, delta * 10.0)
	cam_pivot.rotation = Vector3(pitch, yaw, 0.0)

	if first_person:
		spring_arm.position = spring_arm.position.lerp(Vector3(0.0, 0.0, -0.14), delta * 14.0)
		spring_arm.spring_length = lerpf(spring_arm.spring_length, 0.01, delta * 14.0)
		camera.fov = lerpf(camera.fov, 78.0 if wants_sprint else 74.0, delta * 8.0)
	else:
		spring_arm.position = spring_arm.position.lerp(Vector3(0.45 * shoulder_side, 0.08, 0.0), delta * 10.0)
		spring_arm.spring_length = lerpf(spring_arm.spring_length, third_person_dist, delta * 10.0)
		camera.fov = lerpf(camera.fov, 79.0 if wants_sprint else GameManager.third_person_fov, delta * 6.0)

	# Update Rig Animation
	var head_yaw := wrapf(yaw - rig.rotation.y, -PI, PI)
	rig.update_animation(delta, h_speed, SPRINT_SPEED, is_on_floor(), vitals.in_water, crouching, pitch, head_yaw)

	# Environment & Shelter Checks
	vitals.in_shelter = shelter_ray.is_colliding()
	vitals.near_fire = _check_near_campfire()
	vitals.tick(delta, wants_sprint, h_speed > 0.3, carry_ratio)

	# Footstep SFX
	if h_speed > 0.45 and (is_on_floor() or vitals.in_water):
		_step_timer -= delta * (h_speed / WALK_SPEED)
		if _step_timer <= 0.0:
			_step_timer = 0.44
			var surf := _detect_surface(water_depth > 0.12)
			AudioManager.play_footstep(surf, global_position, wants_sprint)

	# Region & Interaction Probes
	_update_region_banner()
	_update_interaction_ray()
	if build_mode:
		_update_build_ghost()


func _check_near_campfire() -> bool:
	for fire in get_tree().get_nodes_in_group("lit_fire"):
		if fire is Node3D and fire.global_position.distance_to(global_position) < 6.5:
			return true
	return false


func _detect_surface(in_shallow_water: bool) -> String:
	if in_shallow_water:
		return "water"
	if _world_ref and _world_ref.has_method("get_surface_type_at"):
		return _world_ref.get_surface_type_at(global_position.x, global_position.z)
	return "dirt"


func _update_region_banner() -> void:
	if not _world_ref or not _world_ref.has_method("get_region_at"):
		return
	var reg: Dictionary = _world_ref.get_region_at(global_position.x, global_position.z)
	var rname: String = reg.get("name", "")
	if rname != "" and rname != _last_region_name:
		_last_region_name = rname
		EventBus.region_changed.emit(rname, reg.get("subtitle", ""))
		if progress:
			progress.discover_region(rname)
			if rname in ["Our Village", "Our Village Pond", "Bamboo Grove"]:
				progress.add_skill_xp("survival", 6.0)
		# Auto-advance Valley Town arrival quest
		if rname == "Valley Town" or rname == "Open-Air Market Square":
			GameManager.advance_quest(3)


## P5 (v1.0.2): on touch platforms prompts must not cite PC keys — the
## player has USE / E / on-screen action buttons, not a keyboard/mouse.
## Rewrites PC-key tokens in any prompt flowing through this controller
## (including prompts supplied by interactables via get_prompt() /
## get_sub_prompt(), which this controller emits) to touch wording.
## On PC the text is returned unchanged. "[E]" is kept on touch: the
## HUD has a real E button there.
func _touchify_prompt(text: String) -> String:
	if not GameManager.is_mobile_platform():
		return text
	var t := text
	t = t.replace("Press [LMB]", "Tap USE")
	t = t.replace("[LMB]", "USE")
	t = t.replace("[R] Rotate", "Rotate button")
	t = t.replace("[B] Cancel", "Cancel button")
	t = t.replace("[R]", "Rotate button")
	t = t.replace("[B]", "BUILD button")
	t = t.replace("[M]", "MAP button")
	t = t.replace("[W/S]", "Pedal buttons")
	t = t.replace("[A/D]", "Steer buttons")
	t = t.replace("[Space]", "Bell button")
	t = t.replace("[Shift]", "RUN button")
	t = t.replace("[F]", "Headlamp button")
	t = t.replace("W/S Pedal", "Pedal buttons")
	t = t.replace("A/D Steer", "Steer buttons")
	t = t.replace("Space Bell", "Bell button")
	t = t.replace("F Headlamp", "Headlamp button")
	return t


func _update_interaction_ray() -> void:
	_current_interactable = null
	if build_mode:
		var bp: Dictionary = ItemDatabase.buildables.get(active_build_id, {})
		# P5: touch build prompt names the on-screen buttons, not PC keys.
		var build_prompt := "[LMB] Place %s  |  [R] Rotate  |  [B] Cancel" % bp.get("name", "Structure")
		if GameManager.is_mobile_platform():
			build_prompt = "USE Place %s  ·  Rotate button  ·  Cancel button" % bp.get("name", "Structure")
		EventBus.interaction_prompt_changed.emit(
			build_prompt,
			_format_cost(bp.get("cost", {})),
			true
		)
		return

	var ray_len := 4.4 if first_person else (third_person_dist + 4.4)
	interact_ray.target_position = Vector3(0.0, 0.0, -ray_len)

	if interact_ray.is_colliding():
		var hit_pt := interact_ray.get_collision_point()
		if hit_pt.distance_to(global_position + Vector3(0.0, 1.2, 0.0)) <= 4.6:
			var col := interact_ray.get_collider()
			var target := _find_interactable(col)
			if target and target.has_method("get_prompt"):
				_current_interactable = target
				var prompt: String = target.get_prompt(self)
				var sub: String = target.get_sub_prompt(self) if target.has_method("get_sub_prompt") else ""
				if prompt != "":
					EventBus.interaction_prompt_changed.emit(_touchify_prompt(prompt), _touchify_prompt(sub), true)
					return

	# Proximity fallback (v1.0.1 fix): the camera ray alone made E unusable —
	# standing beside a thin cycle/NPC without pixel-perfect crosshair aim
	# gave no prompt and E did nothing, worst on touch. If the ray found
	# nothing, take the nearest interactable within reach.
	var near := _find_nearby_interactable(2.8)
	if near and near.has_method("get_prompt"):
		var nprompt: String = near.get_prompt(self)
		if nprompt != "":
			_current_interactable = near
			var nsub: String = near.get_sub_prompt(self) if near.has_method("get_sub_prompt") else ""
			EventBus.interaction_prompt_changed.emit(_touchify_prompt(nprompt), _touchify_prompt(nsub), true)
			return

	# Water edge direct prompt when looking at river/pond
	if _world_ref and _world_ref.has_method("is_looking_at_water"):
		var w_dist := 4.5 if first_person else (third_person_dist + 4.8)
		var water_hit: Variant = _world_ref.is_looking_at_water(camera.global_position, -camera.global_transform.basis.z, w_dist)
		if water_hit != null and (water_hit as Vector3).distance_to(global_position) <= 5.6:
			var has_rod := inventory.get_count("fishing_rod") > 0
			var sub_txt := "Press [LMB] with Fishing Rod to Catch Fish" if has_rod else "Boil over Campfire before drinking"
			EventBus.interaction_prompt_changed.emit(_touchify_prompt("[E] Collect Untreated Water"), _touchify_prompt(sub_txt), true)
			return

	EventBus.interaction_prompt_changed.emit("", "", false)


func _find_nearby_interactable(max_dist: float) -> Node:
	var best: Node = null
	var best_d := max_dist
	for group_name in ["cycles", "interactables"]:
		for n in get_tree().get_nodes_in_group(group_name):
			if n == self or not (n is Node3D):
				continue
			if not n.has_method("interact") or not n.has_method("get_prompt"):
				continue
			var d := (n as Node3D).global_position.distance_to(global_position)
			if d < best_d:
				best_d = d
				best = n
	return best


func _find_interactable(node: Object) -> Node:
	var cur := node as Node
	for _i in range(4):
		if not cur:
			break
		if cur.has_method("interact"):
			return cur
		cur = cur.get_parent()
	return null


func _format_cost(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for k in cost.keys():
		var have := inventory.get_count(str(k))
		var need := int(cost[k])
		parts.append("%s %d/%d" % [ItemDatabase.get_item_name(str(k)), have, need])
	return " | ".join(parts)


func _perform_interact() -> void:
	if build_mode:
		return
	if _current_interactable and _current_interactable.has_method("interact"):
		_current_interactable.interact(self)
		return

	# Check water fill / collect
	if _world_ref and _world_ref.has_method("is_looking_at_water"):
		var w_dist := 4.5 if first_person else (third_person_dist + 4.8)
		var water_hit: Variant = _world_ref.is_looking_at_water(camera.global_position, -camera.global_transform.basis.z, w_dist)
		if water_hit != null and (water_hit as Vector3).distance_to(global_position) <= 5.6:
			inventory.add_item("dirty_water", 1)
			AudioManager.play_sfx("drink_sip", global_position, -6.0)
			EventBus.notification_pushed.emit("Collected Untreated Water (Boil over Campfire!)", "info")


func _perform_primary_action() -> void:
	if _action_cooldown > 0.0:
		return

	if build_mode:
		_place_building()
		return

	var eq_id := inventory.get_equipped_id()
	var item := ItemDatabase.get_item(eq_id)
	if item.is_empty():
		_do_melee_or_gather(8.0, 6.0)
		return

	var cat: String = item.get("category", "")
	if cat == "Consumable" or cat == "Medical":
		_action_cooldown = 0.45
		vitals.consume_item(item)
		inventory.consume_slot(inventory.selected_hotbar)
		AudioManager.play_sfx("drink_sip", global_position, -4.0)
		EventBus.notification_pushed.emit("Used %s" % item["name"], "info")
		return

	if eq_id == "fishing_rod":
		if _world_ref and _world_ref.has_method("is_looking_at_water"):
			var f_dist := 6.5 if first_person else (third_person_dist + 6.5)
			var water_hit: Variant = _world_ref.is_looking_at_water(camera.global_position, -camera.global_transform.basis.z, f_dist)
			if water_hit != null and (water_hit as Vector3).distance_to(global_position) <= 7.2:
				_action_cooldown = 1.1
				rig.trigger_swing()
				vitals.spend_stamina(6.0)
				inventory.add_item("raw_fish", 1)
				AudioManager.play_footstep("water", water_hit, false)
				EventBus.notification_pushed.emit("Caught Raw Pond Fish!", "craft")
				return
		EventBus.notification_pushed.emit("Face the Pond or River water to fish!", "warn")
		return

	# Tool / Weapon swing
	_do_melee_or_gather(float(item.get("damage", 12.0)), float(item.get("chop_power", 10.0)))


func _do_melee_or_gather(damage: float, chop_power: float) -> void:
	_action_cooldown = 0.48
	_attack_flash_timer = 0.45
	rig.trigger_swing()
	vitals.spend_stamina(7.0)

	# Ray hit or forward sphere sweep
	if interact_ray.is_colliding():
		var col := interact_ray.get_collider()
		var target := _find_interactable(col)
		if target and target.has_method("on_tool_hit"):
			target.on_tool_hit(self, damage, chop_power, interact_ray.get_collision_point())
			return

	# Check nearby threat enemies in front of Imon
	var fwd := -Basis(Vector3.UP, yaw).z
	for enemy in get_tree().get_nodes_in_group("threats"):
		if enemy is Node3D and enemy.has_method("take_hit"):
			var to_e: Vector3 = enemy.global_position - global_position
			if to_e.length() <= 2.9 and to_e.normalized().dot(fwd) > 0.35:
				enemy.take_hit(damage, global_position)
				AudioManager.play_sfx("chop_hit", enemy.global_position, -4.0)
				return

	AudioManager.play_sfx("footstep_grass", global_position, -16.0)


func _get_build_target_transform() -> Dictionary:
	var fwd := -Basis(Vector3.UP, yaw).z
	var pos := global_position + fwd * 3.2
	var ground_y := pos.y
	if _world_ref and _world_ref.has_method("get_terrain_height"):
		ground_y = _world_ref.get_terrain_height(pos.x, pos.z)
	pos.y = ground_y
	var water_y := -10.0
	if _world_ref and _world_ref.has_method("get_water_height_at"):
		water_y = _world_ref.get_water_height_at(pos.x, pos.z)
	var valid := pos.y > water_y + 0.15
	return {"pos": pos, "valid": valid}


func _update_build_ghost() -> void:
	var info := _get_build_target_transform()
	var bp: Dictionary = ItemDatabase.buildables.get(active_build_id, {})
	var sz: Vector3 = bp.get("size", Vector3(1.4, 0.6, 1.4))
	_build_ghost.global_position = info["pos"] + Vector3(0.0, sz.y * 0.5, 0.0)
	_build_ghost.rotation.y = build_rotation_y
	var can_afford := inventory.has_requirements(bp.get("cost", {}))
	var ok: bool = info["valid"] and can_afford
	_build_ghost_mat.albedo_color = Color(0.2, 0.9, 0.4, 0.45) if ok else Color(0.95, 0.25, 0.25, 0.45)


func _place_building() -> void:
	var bp: Dictionary = ItemDatabase.buildables.get(active_build_id, {})
	var info := _get_build_target_transform()
	if not info["valid"]:
		EventBus.notification_pushed.emit("Cannot build underwater!", "warn")
		return
	if not inventory.consume_requirements(bp.get("cost", {})):
		EventBus.notification_pushed.emit("Missing materials to build %s" % bp.get("name", ""), "warn")
		return
	if _world_ref and _world_ref.has_method("spawn_player_building"):
		_world_ref.spawn_player_building(active_build_id, info["pos"], build_rotation_y)
		AudioManager.play_sfx("craft_done", info["pos"], -4.0)
		EventBus.notification_pushed.emit("Built %s!" % bp.get("name", ""), "craft")
		if active_build_id == "campfire":
			GameManager.advance_quest(2)
	toggle_build_mode(false)


func take_damage(amount: float, source_name: String) -> void:
	vitals.apply_damage(amount, source_name)
	AudioManager.play_sfx("chop_hit", global_position, -3.0)
	EventBus.notification_pushed.emit("Hit by %s (-%d HP)" % [source_name, int(amount)], "danger")

func apply_quality_preset(preset: String) -> void:
	if not camera:
		return
	match preset:
		"Low":
			camera.far = 360.0
		"Medium":
			camera.far = 620.0
		_:
			camera.far = 920.0


func toggle_bench_sit(bench: Node3D) -> void:
	if sitting_bench == bench:
		stand_from_bench()
	elif sitting_bench == null:
		sit_on_bench(bench)


func sit_on_bench(bench: Node3D) -> void:
	sitting_bench = bench
	velocity = Vector3.ZERO
	var facing: float = float(bench.get("bench_facing")) if bench.get("bench_facing") != null else bench.global_rotation.y
	yaw = facing + PI
	global_position = bench.global_position + Vector3(0.0, 0.05, 0.0)
	EventBus.notification_pushed.emit("Sitting on the bench. [E] or move to stand up.", "info")


func stand_from_bench() -> void:
	if sitting_bench == null:
		return
	var fwd := -Basis(Vector3.UP, yaw).z
	global_position = sitting_bench.global_position + fwd * 0.85 + Vector3(0.0, 0.10, 0.0)
	sitting_bench = null
	velocity = Vector3.ZERO


func _process_sitting(delta: float) -> void:
	# Stand on any movement / jump input.
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	if iv.length() > 0.25 or Input.is_action_pressed("jump"):
		stand_from_bench()
		return
	global_position = sitting_bench.global_position + Vector3(0.0, 0.05, 0.0)
	velocity = Vector3.ZERO
	cam_pivot.position.y = lerpf(cam_pivot.position.y, 1.35, delta * 10.0)
	cam_pivot.rotation = Vector3(pitch, yaw, 0.0)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, third_person_dist, delta * 8.0)
	rig.update_sitting_animation(delta)
	vitals.tick(delta, false, false, 0.0)


func mount_cycle(cycle: CharacterBody3D) -> void:
	if current_cycle != null or cycle == null:
		return
	if build_mode:
		toggle_build_mode(false)
	current_cycle = cycle
	cycle.rider = self
	crouching = false
	_body_col.disabled = true
	# NOTE: do NOT interact_ray.add_exception(cycle) here — v1.0.0 did, and
	# the exception was never removed, so after the first dismount the cycle
	# could never be targeted/mounted again ("E not working" bug).
	spring_arm.add_excluded_object(cycle.get_rid())
	rig.set_equipped_tool("")
	yaw = cycle.rotation.y
	AudioManager.play_sfx("bell_ring", cycle.global_position, -6.0)
	EventBus.notification_pushed.emit(_touchify_prompt("Riding %s · [W/S] Pedal · [A/D] Steer · [Space] Bell · [E] Dismount" % cycle.cycle_name), "info")


func dismount_cycle() -> void:
	if current_cycle == null:
		return
	var cyc := current_cycle
	var left_dir := -cyc.transform.basis.x
	var exit_pos := cyc.global_position + left_dir * 1.15
	if _world_ref and _world_ref.has_method("get_terrain_height"):
		exit_pos.y = maxf(cyc.global_position.y, _world_ref.get_terrain_height(exit_pos.x, exit_pos.z))
	global_position = exit_pos + Vector3(0.0, 0.12, 0.0)
	velocity = Vector3.ZERO
	_body_col.disabled = false
	interact_ray.remove_exception(cyc) # defensive: clear any stale exception
	cyc.rider = null
	current_cycle = null
	rig.set_equipped_tool(inventory.get_equipped_id())
	rig.rotation.y = yaw
	EventBus.interaction_prompt_changed.emit("", "", false)


func _process_cycling(delta: float) -> void:
	global_position = current_cycle.get_seat_world_position() - Vector3(0.0, 0.72, 0.0)
	velocity = current_cycle.velocity
	rig.rotation.y = current_cycle.rotation.y
	rig.update_cycling_animation(delta, current_cycle.pedal_phase, current_cycle.steer_angle, clampf(absf(current_cycle.forward_speed) / 14.5, 0.0, 1.2), pitch)

	cam_pivot.position.y = lerpf(cam_pivot.position.y, 1.48 if first_person else 1.54, delta * 12.0)
	cam_pivot.rotation = Vector3(pitch, yaw, 0.0)
	if first_person:
		spring_arm.position = spring_arm.position.lerp(Vector3(0.0, 0.0, -0.14), delta * 14.0)
		spring_arm.spring_length = lerpf(spring_arm.spring_length, 0.01, delta * 14.0)
		camera.fov = lerpf(camera.fov, 82.0, delta * 8.0)
	else:
		spring_arm.position = spring_arm.position.lerp(Vector3(0.25 * shoulder_side, 0.18, 0.0), delta * 10.0)
		spring_arm.spring_length = lerpf(spring_arm.spring_length, third_person_dist + 0.65, delta * 10.0)
		var speed_fov := lerpf(GameManager.third_person_fov, 84.0, clampf(absf(current_cycle.forward_speed) / 16.0, 0.0, 1.0))
		camera.fov = lerpf(camera.fov, speed_fov, delta * 6.0)

	vitals.in_shelter = false
	vitals.near_fire = false
	vitals.in_water = false
	var moving := absf(current_cycle.forward_speed) > 0.6
	vitals.tick(delta, false, moving, 0.25)

	_update_region_banner()
	var kmh := int(round(absf(current_cycle.forward_speed) * 3.6))
	EventBus.interaction_prompt_changed.emit(
		_touchify_prompt("[E] Dismount %s  ·  %d km/h" % [current_cycle.cycle_name, kmh]),
		_touchify_prompt("[W/S] Pedal/Brake  ·  [A/D] Steer  ·  [Shift] Sprint  ·  [Space] Bell  ·  [F] Headlamp"),
		true
	)


func respawn_at_village() -> void:
	if current_cycle != null:
		dismount_cycle()
	vitals.reset_vitals()
	var spawn_y := 5.0
	if _world_ref and _world_ref.has_method("get_terrain_height"):
		spawn_y = _world_ref.get_terrain_height(0.0, 440.0)
	global_position = Vector3(0.0, spawn_y + 0.5, 440.0)
	velocity = Vector3.ZERO
	EventBus.notification_pushed.emit("Woke up recovering at Our Village...", "info")


func export_save_data() -> Dictionary:
	return {
		"pos": [global_position.x, global_position.y, global_position.z],
		"yaw": yaw,
		"vitals": vitals.export_data(),
		"inventory": inventory.export_data(),
		"progress": progress.export_data(),
		"hotbar": inventory.selected_hotbar,
	}


func import_save_data(data: Dictionary) -> void:
	var p = data.get("pos", [0.0, 5.0, 440.0])
	if p is Array and p.size() >= 3:
		global_position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	yaw = float(data.get("yaw", 0.0))
	if data.has("vitals"):
		vitals.import_data(data["vitals"])
	if data.has("inventory"):
		inventory.import_data(data["inventory"])
	if data.has("progress"):
		progress.import_data(data["progress"])
	inventory.select_hotbar(int(data.get("hotbar", 0)))
