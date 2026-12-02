extends CharacterBody3D
## Forest wildlife (Wild Boars) and hostile Depot/Forest Raiders with stealth-aware detection.

const MeshFactory := preload("res://core/mesh_factory.gd")
const HumanoidRig := preload("res://entities/player/imon_rig.gd")

enum ThreatType { BOAR, RAIDER, ZOMBIE }

@export var threat_type: int = ThreatType.BOAR

var hp: float = 65.0
var max_hp: float = 65.0
var attack_damage: float = 14.0
var move_speed: float = 5.4
var aggro_range: float = 13.0
var home_pos: Vector3
var is_dead: bool = false

var _visual: Node3D
var _rig: Node3D
var _attack_cd: float = 0.0
var _patrol_target: Vector3
var _respawn_timer: float = 0.0
var _rng := RandomNumberGenerator.new()
var _groan_cd: float = 0.0
# v1.0.2 AI throttling: patrolling threats far from the player tick on an
# accumulator (~12Hz at 25–60m, ~10Hz at 60–95m); chasing is always full rate.
var _tick_accum: float = 0.0
var _tick_seeded: bool = false


static func create_threat(t_type: int, pos: Vector3, seed_val: int) -> CharacterBody3D:
	var t = new()
	t.threat_type = t_type
	t.position = pos
	t.home_pos = pos
	t._patrol_target = pos
	t._rng.seed = seed_val
	t.add_to_group("threats")

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	if t_type == ThreatType.BOAR:
		t.max_hp = 55.0
		t.hp = 55.0
		t.attack_damage = 12.0
		t.move_speed = 6.2
		t.aggro_range = 11.5
		cap.radius = 0.42
		cap.height = 1.15
		col.position = Vector3(0.0, 0.58, 0.0)
		t._build_boar_mesh()
	else:
		t.max_hp = 85.0
		t.hp = 85.0
		t.attack_damage = 18.0
		t.move_speed = 5.1
		t.aggro_range = 15.0
		cap.radius = 0.34
		cap.height = 1.75
		col.position = Vector3(0.0, 0.88, 0.0)
		if t_type == ThreatType.ZOMBIE:
			t.max_hp = 70.0
			t.hp = 70.0
			t.attack_damage = 11.0
			t.move_speed = 4.7
			t.aggro_range = 17.0
			# Sickly green skin, torn grey-violet clothes — reads as zombie.
			t._rig = HumanoidRig.create_character(false, Color(0.30, 0.27, 0.33), Color(0.20, 0.19, 0.22), Color(0.48, 0.63, 0.38), Color(0.16, 0.14, 0.10), true, false)
		else:
			t._rig = HumanoidRig.create_character(false, Color(0.32, 0.16, 0.14), Color(0.14, 0.14, 0.14), Color(0.68, 0.50, 0.38), Color(0.06, 0.05, 0.05), true, false)
			t._rig.set_equipped_tool("bamboo_spear")
		t.add_child(t._rig)

	col.shape = cap
	t.add_child(col)
	return t


func _build_boar_mesh() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var fur := MeshFactory.make_mat(Color(0.24, 0.18, 0.15), 0.90, 0.0, "cloth")
	var tusk := MeshFactory.make_mat(Color(0.90, 0.86, 0.74), 0.45)

	var body := MeshInstance3D.new()
	var bm := SphereMesh.new()
	bm.radius = 0.38
	bm.height = 0.85
	body.mesh = bm
	body.scale = Vector3(0.85, 0.85, 1.38)
	body.position = Vector3(0.0, 0.55, 0.0)
	body.material_override = fur
	_visual.add_child(body)

	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.32, 0.30, 0.42)
	head.mesh = hm
	head.position = Vector3(0.0, 0.56, -0.58)
	head.material_override = fur
	_visual.add_child(head)

	for sx in [-0.11, 0.11]:
		var tk := MeshInstance3D.new()
		var tm := CylinderMesh.new()
		tm.top_radius = 0.004
		tm.bottom_radius = 0.025
		tm.height = 0.14
		tk.mesh = tm
		tk.position = Vector3(sx, 0.52, -0.82)
		tk.rotation_degrees = Vector3(-55.0, 0.0, 0.0)
		tk.material_override = tusk
		_visual.add_child(tk)

	for lx in [-0.18, 0.18]:
		for lz in [-0.28, 0.28]:
			var leg := MeshInstance3D.new()
			var lm := CylinderMesh.new()
			lm.top_radius = 0.055
			lm.bottom_radius = 0.042
			lm.height = 0.42
			leg.mesh = lm
			leg.position = Vector3(lx, 0.21, lz)
			leg.material_override = fur
			_visual.add_child(leg)


func _physics_process(delta: float) -> void:
	if is_dead or GameManager.state != GameManager.GameState.PLAYING:
		_tick_threat(delta)
		return
	var player := GameManager.player
	if player:
		var dist_sq := global_position.distance_squared_to(player.global_position)
		if dist_sq > 9025.0: # > 95m sleep optimization (as before)
			return
		# Potential chase (inside aggro range) always ticks at full rate.
		var in_aggro := dist_sq < aggro_range * aggro_range
		if not in_aggro and dist_sq > 625.0: # patrolling, 25m+
			var interval := 0.083 if dist_sq <= 3600.0 else 0.1
			if not _tick_seeded:
				_tick_seeded = true
				_tick_accum = -float(get_instance_id() % 6) * (interval / 6.0)
			_tick_accum += delta
			if _tick_accum < interval:
				return
			delta = _tick_accum
			_tick_accum = 0.0
	_tick_threat(delta)


func _tick_threat(delta: float) -> void:
	if is_dead:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			is_dead = false
			hp = max_hp
			visible = true
			global_position = home_pos
		return

	if GameManager.state != GameManager.GameState.PLAYING:
		return

	var player := GameManager.player
	if player and global_position.distance_squared_to(player.global_position) > 9025.0: # > 95m sleep optimization
		return

	_attack_cd = maxf(0.0, _attack_cd - delta)
	var chasing := false
	var target_pos := _patrol_target
	var speed := 1.8

	if player and global_position.distance_to(home_pos) < 42.0:
		var detect := aggro_range * (0.55 if player.crouching else 1.0)
		var d_player := global_position.distance_to(player.global_position)
		if d_player < detect:
			chasing = true
			target_pos = player.global_position
			speed = move_speed

			if d_player < 2.05 and _attack_cd <= 0.0:
				_attack_cd = 1.35
				if _rig:
					_rig.trigger_swing()
				if player.has_method("take_damage"):
					var label := "Wild Boar" if threat_type == ThreatType.BOAR else ("Zombie" if threat_type == ThreatType.ZOMBIE else "Forest Raider")
					player.take_damage(attack_damage, label)

	if chasing and threat_type == ThreatType.ZOMBIE:
		_groan_cd -= delta
		if _groan_cd <= 0.0:
			_groan_cd = randf_range(3.5, 6.5)
			AudioManager.play_sfx("zombie_groan", global_position, -7.0, randf_range(0.9, 1.15))

	if not chasing:
		var pd := Vector2(global_position.x - _patrol_target.x, global_position.z - _patrol_target.z).length()
		if pd < 1.5:
			var ang := _rng.randf() * TAU
			var r := _rng.randf_range(4.0, 14.0)
			_patrol_target = home_pos + Vector3(cos(ang) * r, 0.0, sin(ang) * r)

	var dir := target_pos - global_position
	dir.y = 0.0
	var move_h := 0.0
	if dir.length() > 1.35:
		dir = dir.normalized()
		velocity.x = dir.x * speed
		velocity.z = dir.z * speed
		move_h = speed
		var target_yaw := atan2(-dir.x, -dir.z)
		if _rig:
			_rig.rotation.y = lerp_angle(_rig.rotation.y, target_yaw, delta * 8.0)
		elif _visual:
			_visual.rotation.y = lerp_angle(_visual.rotation.y, target_yaw, delta * 8.0)
	else:
		velocity.x = lerpf(velocity.x, 0.0, delta * 8.0)
		velocity.z = lerpf(velocity.z, 0.0, delta * 8.0)

	if not is_on_floor():
		velocity.y -= 16.0 * delta
	move_and_slide()

	if _rig:
		_rig.update_animation(delta, move_h, move_speed, is_on_floor(), false, false, 0.0)


func take_hit(damage: float, attacker_pos: Vector3) -> void:
	if is_dead:
		return
	hp -= damage
	var knock := (global_position - attacker_pos)
	knock.y = 0.0
	if knock.length() > 0.01:
		velocity += knock.normalized() * 4.5
	if hp <= 0.0:
		_die()


func _die() -> void:
	is_dead = true
	visible = false
	_respawn_timer = 150.0
	var player := GameManager.player
	if player:
		if threat_type == ThreatType.BOAR:
			player.inventory.add_item("raw_meat", 2)
			EventBus.notification_pushed.emit("Defeated Wild Boar (+2 Raw Meat)", "craft")
			if player.get("progress") != null:
				player.progress.record_stat("threats_defeated", 1)
				player.progress.add_skill_xp("survival", 18.0)
				player.progress.add_xp(55.0, "Wild boar defeated")
		elif threat_type == ThreatType.ZOMBIE:
			player.inventory.add_item("cloth", 1)
			if randf() < 0.6:
				player.inventory.add_item("canned_food", 1)
			if player.get("progress") != null:
				player.progress.record_stat("threats_defeated", 1)
				player.progress.add_skill_xp("survival", 24.0)
				player.progress.add_xp(70.0, "Zombie defeated")
				player.progress.add_coins(randi_range(12, 32), false)
			EventBus.notification_pushed.emit("Defeated Zombie (+Cloth, coins)", "craft")
		else:
			player.inventory.add_item("canned_food", 1)
			player.inventory.add_item("scrap_metal", 2)
			player.inventory.add_item("bandage", 1)
			if player.get("progress") != null:
				player.progress.record_stat("threats_defeated", 1)
				player.progress.add_skill_xp("survival", 28.0)
				player.progress.add_xp(95.0, "Raider defeated")
				player.progress.add_coins(randi_range(25, 55), false)
			EventBus.notification_pushed.emit("Defeated Raider (+Canned Food, +2 Scrap Metal, +Bandage)", "craft")
