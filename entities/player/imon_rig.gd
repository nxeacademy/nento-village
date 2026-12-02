extends Node3D
## Procedural articulated 3D character rig used for Imon Khan and NPCs.

const MeshFactory := preload("res://core/mesh_factory.gd")


var hips: Node3D
var spine: Node3D
var chest: Node3D
var neck: Node3D
var head_pivot: Node3D
var head_visuals: Node3D

var left_shoulder: Node3D
var left_elbow: Node3D
var right_shoulder: Node3D
var right_elbow: Node3D
var held_socket: Node3D

var left_hip: Node3D
var left_knee: Node3D
var left_ankle: Node3D
var right_hip: Node3D
var right_knee: Node3D
var right_ankle: Node3D

var flashlight_spot: SpotLight3D
var torch_light: OmniLight3D
var backpack_node: Node3D

var _walk_phase: float = 0.0
var _idle_time: float = 0.0
var _current_tool: String = ""
var _swing_timer: float = 0.0
var _first_person_hidden: bool = false


static func create_character(is_player: bool = true, jacket_color: Color = Color(0.14, 0.16, 0.21), pants_color: Color = Color(0.18, 0.21, 0.27), skin_color: Color = Color(0.76, 0.56, 0.43), hair_color: Color = Color(0.06, 0.06, 0.08), has_hood: bool = true, has_backpack: bool = true, appearance: Dictionary = {}) -> Node3D:
	var rig = new()
	rig.name = "ImonRig" if is_player else "NpcRig"
	rig._build_anatomy(is_player, jacket_color, pants_color, skin_color, hair_color, has_hood, has_backpack, appearance)
	return rig


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	mi.material_override = mat
	return mi

func _build_anatomy(is_player: bool, jacket_col: Color, pants_col: Color, skin_col: Color, hair_col: Color, has_hood: bool, has_backpack: bool, appearance: Dictionary = {}) -> void:
	# BLOCKY BUILD (v1.0): Minecraft-like cube character — crisp BoxMesh body parts
	# on the exact same pivot hierarchy/animation API as before.
	var body_height := clampf(float(appearance.get("height", 1.0)), 0.88, 1.08)
	scale = Vector3(body_height, body_height, body_height)
	var style := str(appearance.get("style", ""))
	var headwear := str(appearance.get("headwear", ""))
	var facial_hair := str(appearance.get("facial_hair", ""))
	var hair_style := str(appearance.get("hair_style", "messy" if is_player else "short"))
	var accessory := str(appearance.get("accessory", ""))
	var accent_col: Color = appearance.get("accent", jacket_col.lightened(0.18))
	var exposed_forearms := style in ["vest", "apron", "sari"]

	var mat_jacket := MeshFactory.make_mat(jacket_col, 0.85, 0.0, "")
	var mat_hood_inner := MeshFactory.make_mat(jacket_col.darkened(0.28), 0.88, 0.0, "")
	var mat_accent := MeshFactory.make_mat(accent_col, 0.85, 0.0, "")
	var mat_pants := MeshFactory.make_mat(pants_col, 0.86, 0.0, "")
	var mat_skin := MeshFactory.make_mat(skin_col, 0.6, 0.0, "")
	var mat_skin_dark := MeshFactory.make_mat(skin_col.darkened(0.16), 0.62, 0.0, "")
	var mat_hair := MeshFactory.make_mat(hair_col, 0.8, 0.0, "")
	var mat_boot := MeshFactory.make_mat(Color(0.16, 0.11, 0.08), 0.85, 0.0, "")
	var mat_pack := MeshFactory.make_mat(Color(0.26, 0.30, 0.22), 0.88, 0.0, "")
	var mat_strap := MeshFactory.make_mat(Color(0.11, 0.11, 0.12), 0.8, 0.0, "")

	# Hips root (0.94m above ground)
	hips = Node3D.new()
	hips.position = Vector3(0.0, 0.94, 0.0)
	add_child(hips)

	# Blocky pelvis + belt
	hips.add_child(_box(Vector3(0.38, 0.16, 0.23), Vector3(0.0, 0.01, 0.0), mat_pants))
	hips.add_child(_box(Vector3(0.40, 0.06, 0.25), Vector3(0.0, 0.10, 0.0), mat_strap))
	hips.add_child(_box(Vector3(0.09, 0.045, 0.02), Vector3(0.0, 0.10, -0.13), MeshFactory.make_mat(Color(0.72, 0.62, 0.30), 0.4, 0.6)))

	# Spine -> Chest (blocky torso)
	spine = Node3D.new()
	spine.position = Vector3(0.0, 0.08, 0.0)
	hips.add_child(spine)

	spine.add_child(_box(Vector3(0.46, 0.52, 0.24), Vector3(0.0, 0.25, 0.0), mat_jacket))
	# Chest panel + zipper line read as a jacket front
	spine.add_child(_box(Vector3(0.30, 0.36, 0.02), Vector3(0.0, 0.27, -0.125), mat_accent))
	spine.add_child(_box(Vector3(0.035, 0.50, 0.02), Vector3(0.0, 0.25, -0.13), mat_strap))

	chest = Node3D.new()
	chest.position = Vector3(0.0, 0.22, 0.0)
	spine.add_child(chest)

	if has_hood:
		# Blocky hood resting behind the neck + kangaroo pocket
		chest.add_child(_box(Vector3(0.30, 0.18, 0.12), Vector3(0.0, 0.26, 0.13), mat_hood_inner))
		chest.add_child(_box(Vector3(0.24, 0.13, 0.03), Vector3(0.0, -0.05, -0.135), mat_hood_inner))

	# Survival Backpack (blocky)
	if has_backpack:
		backpack_node = Node3D.new()
		backpack_node.position = Vector3(0.0, 0.10, 0.20)
		chest.add_child(backpack_node)
		backpack_node.add_child(_box(Vector3(0.30, 0.38, 0.16), Vector3.ZERO, mat_pack))
		backpack_node.add_child(_box(Vector3(0.24, 0.12, 0.03), Vector3(0.0, 0.06, -0.09), mat_strap))
		backpack_node.add_child(_box(Vector3(0.32, 0.09, 0.10), Vector3(0.0, -0.245, 0.01), MeshFactory.make_mat(Color(0.44, 0.35, 0.24), 0.88, 0.0, "")))
		for sx in [-0.10, 0.10]:
			chest.add_child(_box(Vector3(0.05, 0.34, 0.02), Vector3(sx, 0.02, -0.135), mat_strap))

	# Chest-mounted flashlight (blocky housing, same light setup)
	if is_player:
		chest.add_child(_box(Vector3(0.05, 0.05, 0.09), Vector3(-0.10, 0.16, -0.15), mat_strap))
		flashlight_spot = SpotLight3D.new()
		flashlight_spot.position = Vector3(-0.10, 0.16, -0.19)
		flashlight_spot.light_color = Color(1.0, 0.96, 0.88)
		flashlight_spot.light_energy = 4.2
		flashlight_spot.spot_range = 32.0
		flashlight_spot.spot_angle = 30.0
		flashlight_spot.spot_attenuation = 1.4
		flashlight_spot.shadow_enabled = true
		flashlight_spot.visible = false
		chest.add_child(flashlight_spot)

	# Neck & blocky head
	neck = Node3D.new()
	neck.position = Vector3(0.0, 0.28, 0.0)
	chest.add_child(neck)
	neck.add_child(_box(Vector3(0.15, 0.10, 0.15), Vector3(0.0, 0.03, 0.0), mat_skin))

	head_pivot = Node3D.new()
	head_pivot.position = Vector3(0.0, 0.08, 0.0)
	neck.add_child(head_pivot)

	head_visuals = Node3D.new()
	head_pivot.add_child(head_visuals)

	# THE CUBE HEAD — big Minecraft-style head with a flat pixel face (front = -Z)
	head_visuals.add_child(_box(Vector3(0.34, 0.32, 0.34), Vector3(0.0, 0.16, 0.0), mat_skin))
	# Ears
	for ex in [-0.185, 0.185]:
		head_visuals.add_child(_box(Vector3(0.03, 0.09, 0.09), Vector3(ex, 0.15, 0.0), mat_skin_dark))
	# Eyes: white + dark pupil, Minecraft two-tone
	var mat_eye_w := MeshFactory.make_mat(Color(0.96, 0.96, 0.95), 0.35, 0.0, "")
	var mat_eye_d := MeshFactory.make_mat(Color(0.10, 0.08, 0.07), 0.3, 0.0, "")
	for ex in [-0.078, 0.078]:
		head_visuals.add_child(_box(Vector3(0.062, 0.038, 0.012), Vector3(ex, 0.185, -0.172), mat_eye_w))
		head_visuals.add_child(_box(Vector3(0.030, 0.038, 0.014), Vector3(ex, 0.185, -0.174), mat_eye_d))
		head_visuals.add_child(_box(Vector3(0.075, 0.018, 0.012), Vector3(ex, 0.232, -0.172), mat_hair))
	# Nose + mouth
	head_visuals.add_child(_box(Vector3(0.06, 0.055, 0.03), Vector3(0.0, 0.125, -0.178), mat_skin_dark))
	head_visuals.add_child(_box(Vector3(0.095, 0.020, 0.012), Vector3(0.0, 0.052, -0.172), MeshFactory.make_mat(skin_col.darkened(0.38), 0.55, 0.0, "")))

	if facial_hair in ["moustache", "beard", "full_beard"]:
		head_visuals.add_child(_box(Vector3(0.13, 0.028, 0.02), Vector3(0.0, 0.088, -0.175), mat_hair))
	if facial_hair in ["beard", "full_beard"]:
		var bh := 0.13 if facial_hair == "full_beard" else 0.09
		head_visuals.add_child(_box(Vector3(0.26, bh, 0.02), Vector3(0.0, 0.028, -0.168), mat_hair))
		for sx in [-0.165, 0.165]:
			head_visuals.add_child(_box(Vector3(0.02, 0.12, 0.20), Vector3(sx, 0.07, -0.05), mat_hair))

	_build_hair(hair_style, mat_hair)
	_build_headwear(headwear, accent_col)
	if accessory == "glasses":
		_build_glasses()

	# Arms
	var arm_l := _build_arm(-1.0, mat_jacket, mat_skin, exposed_forearms)
	left_shoulder = arm_l["shoulder"]
	left_elbow = arm_l["elbow"]

	var arm_r := _build_arm(1.0, mat_jacket, mat_skin, exposed_forearms)
	right_shoulder = arm_r["shoulder"]
	right_elbow = arm_r["elbow"]
	held_socket = Node3D.new()
	held_socket.position = Vector3(0.0, -0.27, -0.03)
	right_elbow.add_child(held_socket)

	# Legs
	var leg_l := _build_leg(-1.0, mat_pants, mat_boot)
	left_hip = leg_l["hip"]
	left_knee = leg_l["knee"]
	left_ankle = leg_l["ankle"]

	var leg_r := _build_leg(1.0, mat_pants, mat_boot)
	right_hip = leg_r["hip"]
	right_knee = leg_r["knee"]
	right_ankle = leg_r["ankle"]

	_build_outfit(style, accent_col, mat_jacket, mat_pants, mat_strap)
	_build_accessory(accessory, accent_col)


func _build_hair(hair_style: String, mat_hair: Material) -> void:
	if hair_style in ["bald", "covered", "none"]:
		return
	# Blocky hair: flat top slab + back/side panels sitting on the cube head.
	if hair_style == "long":
		head_visuals.add_child(_box(Vector3(0.37, 0.09, 0.37), Vector3(0.0, 0.345, 0.0), mat_hair))
		head_visuals.add_child(_box(Vector3(0.36, 0.44, 0.06), Vector3(0.0, 0.10, 0.165), mat_hair))
		for sx in [-0.175, 0.175]:
			head_visuals.add_child(_box(Vector3(0.05, 0.34, 0.34), Vector3(sx, 0.16, 0.0), mat_hair))
		head_visuals.add_child(_box(Vector3(0.35, 0.07, 0.05), Vector3(0.0, 0.30, -0.165), mat_hair))
	elif hair_style == "bun":
		head_visuals.add_child(_box(Vector3(0.36, 0.06, 0.36), Vector3(0.0, 0.335, 0.0), mat_hair))
		head_visuals.add_child(_box(Vector3(0.15, 0.13, 0.15), Vector3(0.0, 0.42, 0.07), mat_hair))
		head_visuals.add_child(_box(Vector3(0.35, 0.07, 0.05), Vector3(0.0, 0.295, -0.165), mat_hair))
	elif hair_style == "messy":
		head_visuals.add_child(_box(Vector3(0.37, 0.10, 0.37), Vector3(0.0, 0.35, 0.0), mat_hair))
		head_visuals.add_child(_box(Vector3(0.37, 0.20, 0.06), Vector3(0.0, 0.25, 0.165), mat_hair))
		for sx in [-0.175, 0.175]:
			head_visuals.add_child(_box(Vector3(0.05, 0.16, 0.35), Vector3(sx, 0.27, 0.0), mat_hair))
		# Jagged fringe blocks over the forehead
		var fringe := [[-0.11, 0.09], [-0.035, 0.13], [0.04, 0.10], [0.115, 0.07]]
		for f in fringe:
			head_visuals.add_child(_box(Vector3(0.065, f[1], 0.05), Vector3(f[0], 0.315 - f[1] * 0.5, -0.165), mat_hair))
	else:
		# Short crop
		head_visuals.add_child(_box(Vector3(0.36, 0.07, 0.36), Vector3(0.0, 0.34, 0.0), mat_hair))
		head_visuals.add_child(_box(Vector3(0.36, 0.16, 0.05), Vector3(0.0, 0.26, 0.16), mat_hair))
		head_visuals.add_child(_box(Vector3(0.35, 0.08, 0.05), Vector3(0.0, 0.29, -0.165), mat_hair))


func _build_headwear(kind: String, accent_col: Color) -> void:
	if kind == "" or kind == "none":
		return
	var mat_cloth := MeshFactory.make_mat(accent_col, 0.88, 0.0, "")
	var mat_warm := MeshFactory.make_mat(accent_col.darkened(0.16), 0.9, 0.0, "")
	match kind:
		"topi":
			head_visuals.add_child(_box(Vector3(0.30, 0.10, 0.30), Vector3(0.0, 0.36, 0.0), mat_cloth))
			head_visuals.add_child(_box(Vector3(0.35, 0.05, 0.35), Vector3(0.0, 0.315, 0.0), mat_warm))
		"turban":
			head_visuals.add_child(_box(Vector3(0.39, 0.15, 0.39), Vector3(0.0, 0.35, 0.0), mat_cloth))
			head_visuals.add_child(_box(Vector3(0.30, 0.11, 0.30), Vector3(0.0, 0.45, 0.0), mat_warm))
		"dupatta":
			head_visuals.add_child(_box(Vector3(0.37, 0.08, 0.37), Vector3(0.0, 0.33, 0.0), mat_cloth))
			head_visuals.add_child(_box(Vector3(0.34, 0.46, 0.05), Vector3(0.0, 0.02, 0.175), mat_cloth))
			for sx in [-0.175, 0.175]:
				head_visuals.add_child(_box(Vector3(0.05, 0.34, 0.32), Vector3(sx, 0.10, 0.01), mat_cloth))
		"straw_hat":
			head_visuals.add_child(_box(Vector3(0.64, 0.03, 0.64), Vector3(0.0, 0.335, 0.0), MeshFactory.make_mat(Color(0.72, 0.60, 0.33), 0.92, 0.0, "")))
			head_visuals.add_child(_box(Vector3(0.27, 0.15, 0.27), Vector3(0.0, 0.42, 0.0), MeshFactory.make_mat(Color(0.66, 0.52, 0.27), 0.94, 0.0, "")))
			head_visuals.add_child(_box(Vector3(0.29, 0.05, 0.29), Vector3(0.0, 0.36, 0.0), mat_warm))
		"cap":
			head_visuals.add_child(_box(Vector3(0.37, 0.09, 0.37), Vector3(0.0, 0.35, 0.0), mat_cloth))
			head_visuals.add_child(_box(Vector3(0.30, 0.03, 0.17), Vector3(0.0, 0.315, -0.24), mat_warm))
		"scarf":
			head_visuals.add_child(_box(Vector3(0.37, 0.10, 0.37), Vector3(0.0, 0.32, 0.0), mat_cloth))
			head_visuals.add_child(_box(Vector3(0.10, 0.24, 0.04), Vector3(0.08, 0.05, 0.175), mat_cloth))


func _build_glasses() -> void:
	var frame_mat := MeshFactory.make_mat(Color(0.06, 0.055, 0.05), 0.35, 0.55, "")
	for ex in [-0.078, 0.078]:
		head_visuals.add_child(_box(Vector3(0.095, 0.065, 0.012), Vector3(ex, 0.185, -0.178), frame_mat))
	head_visuals.add_child(_box(Vector3(0.05, 0.014, 0.012), Vector3(0.0, 0.19, -0.178), frame_mat))


func _build_arm(side: float, mat_sleeve: Material, mat_skin: Material, exposed_forearm: bool = false) -> Dictionary:
	var shoulder := Node3D.new()
	shoulder.position = Vector3(side * 0.235, 0.23, 0.0)
	chest.add_child(shoulder)

	# Blocky upper arm + shoulder pad
	shoulder.add_child(_box(Vector3(0.17, 0.11, 0.17), Vector3(0.0, -0.02, 0.0), mat_sleeve))
	shoulder.add_child(_box(Vector3(0.14, 0.28, 0.14), Vector3(0.0, -0.14, 0.0), mat_sleeve))

	var elbow := Node3D.new()
	elbow.position = Vector3(0.0, -0.26, 0.0)
	shoulder.add_child(elbow)

	# Blocky forearm (skin when exposed) + cube hand
	var fore_mat: Material = mat_skin if exposed_forearm else mat_sleeve
	elbow.add_child(_box(Vector3(0.12, 0.26, 0.12), Vector3(0.0, -0.12, 0.0), fore_mat))
	if exposed_forearm:
		elbow.add_child(_box(Vector3(0.14, 0.06, 0.14), Vector3(0.0, -0.02, 0.0), mat_sleeve))
	elbow.add_child(_box(Vector3(0.12, 0.11, 0.12), Vector3(0.0, -0.295, 0.0), mat_skin))

	return {"shoulder": shoulder, "elbow": elbow}


func _build_leg(side: float, mat_pants: Material, mat_boot: Material) -> Dictionary:
	var hip := Node3D.new()
	hip.position = Vector3(side * 0.10, -0.04, 0.0)
	hips.add_child(hip)

	# Blocky thigh
	hip.add_child(_box(Vector3(0.17, 0.44, 0.17), Vector3(0.0, -0.21, 0.0), mat_pants))

	var knee := Node3D.new()
	knee.position = Vector3(0.0, -0.43, 0.0)
	hip.add_child(knee)

	# Blocky shin
	knee.add_child(_box(Vector3(0.15, 0.42, 0.15), Vector3(0.0, -0.20, 0.0), mat_pants))

	var ankle := Node3D.new()
	ankle.position = Vector3(0.0, -0.41, 0.0)
	knee.add_child(ankle)

	# Blocky boot + sole
	ankle.add_child(_box(Vector3(0.16, 0.10, 0.27), Vector3(0.0, -0.045, -0.045), mat_boot))
	ankle.add_child(_box(Vector3(0.17, 0.03, 0.28), Vector3(0.0, -0.10, -0.045), MeshFactory.make_mat(Color(0.09, 0.09, 0.10), 0.92, 0.0, "")))

	return {"hip": hip, "knee": knee, "ankle": ankle}


func _build_outfit(style: String, accent_col: Color, mat_jacket: Material, mat_pants: Material, mat_strap: Material) -> void:
	if style == "" or style == "hoodie":
		return
	var mat_accent := MeshFactory.make_mat(accent_col, 0.88, 0.0, "cloth", true)
	var mat_light := MeshFactory.make_mat(accent_col.lightened(0.28), 0.9, 0.0, "cloth", true)
	var mat_dark := MeshFactory.make_mat(accent_col.darkened(0.32), 0.9, 0.0, "cloth", true)

	if style in ["kurta", "robe"]:
		var hem := _box(Vector3(0.48, 0.44, 0.30), Vector3(0.0, -0.18, 0.0), mat_jacket)
		hips.add_child(hem)
		# Placket and simple bone buttons.
		var placket := MeshInstance3D.new()
		var pb := BoxMesh.new()
		pb.size = Vector3(0.018, 0.30, 0.012)
		placket.mesh = pb
		placket.position = Vector3(0.0, 0.06, -0.145)
		placket.material_override = mat_light
		chest.add_child(placket)
		for i in range(4):
			chest.add_child(_box(Vector3(0.018, 0.018, 0.012), Vector3(0.0, 0.18 - float(i) * 0.075, -0.153), mat_dark))
	elif style == "vest":
		for sx in [-0.084, 0.084]:
			var panel := MeshInstance3D.new()
			var pbox := BoxMesh.new()
			pbox.size = Vector3(0.078, 0.33, 0.022)
			panel.mesh = pbox
			panel.position = Vector3(sx, 0.055, -0.145)
			panel.rotation_degrees = Vector3(0.0, 0.0, -3.0 * sx / 0.084)
			panel.material_override = mat_accent
			chest.add_child(panel)
		var back_panel := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(0.30, 0.34, 0.022)
		back_panel.mesh = bb
		back_panel.position = Vector3(0.0, 0.05, 0.145)
		back_panel.material_override = mat_accent
		chest.add_child(back_panel)
	elif style == "apron":
		var apron := MeshInstance3D.new()
		var ab := BoxMesh.new()
		ab.size = Vector3(0.27, 0.39, 0.018)
		apron.mesh = ab
		apron.position = Vector3(0.0, 0.01, -0.148)
		apron.material_override = mat_light
		chest.add_child(apron)
		var waist := MeshInstance3D.new()
		var wb := BoxMesh.new()
		wb.size = Vector3(0.38, 0.035, 0.24)
		waist.mesh = wb
		waist.position = Vector3(0.0, 0.01, 0.0)
		waist.material_override = mat_strap
		hips.add_child(waist)
		var towel := MeshInstance3D.new()
		var tb := BoxMesh.new()
		tb.size = Vector3(0.085, 0.20, 0.025)
		towel.mesh = tb
		towel.position = Vector3(0.19, -0.08, -0.085)
		towel.rotation_degrees = Vector3(0.0, 12.0, 7.0)
		towel.material_override = mat_light
		hips.add_child(towel)
	elif style == "sari":
		var hem := _box(Vector3(0.50, 0.48, 0.32), Vector3(0.0, -0.20, 0.0), mat_accent)
		hips.add_child(hem)
		var drape := MeshInstance3D.new()
		var db := BoxMesh.new()
		db.size = Vector3(0.14, 0.53, 0.024)
		drape.mesh = db
		drape.position = Vector3(0.055, 0.07, -0.152)
		drape.rotation_degrees = Vector3(0.0, 0.0, 22.0)
		drape.material_override = mat_accent
		chest.add_child(drape)
		var border := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(0.145, 0.045, 0.027)
		border.mesh = bb
		border.position = Vector3(-0.035, -0.13, -0.154)
		border.rotation_degrees = Vector3(0.0, 0.0, 22.0)
		border.material_override = mat_light
		chest.add_child(border)
	elif style == "shawl":
		var back := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.43, 0.30, 0.028)
		back.mesh = bm
		back.position = Vector3(0.0, 0.12, 0.145)
		back.rotation_degrees = Vector3(-6.0, 0.0, 0.0)
		back.material_override = mat_accent
		chest.add_child(back)
		for sx in [-0.19, 0.19]:
			var end := MeshInstance3D.new()
			var eb := BoxMesh.new()
			eb.size = Vector3(0.12, 0.32, 0.026)
			end.mesh = eb
			end.position = Vector3(sx, -0.01, -0.06)
			end.rotation_degrees = Vector3(5.0, 0.0, -7.0 * sx / 0.19)
			end.material_override = mat_accent
			chest.add_child(end)

	# A simple open collar and chest seam reads as stitched clothing at close range.
	if style != "shawl":
		for sx in [-0.035, 0.035]:
			var collar := MeshInstance3D.new()
			var cb := BoxMesh.new()
			cb.size = Vector3(0.065, 0.012, 0.018)
			collar.mesh = cb
			collar.position = Vector3(sx, 0.265, -0.085)
			collar.rotation_degrees = Vector3(0.0, 0.0, -24.0 * sx / 0.035)
			collar.material_override = mat_light
			chest.add_child(collar)


func _build_accessory(accessory: String, accent_col: Color) -> void:
	if accessory == "" or accessory == "none":
		return
	match accessory:
		"satchel":
			var strap := MeshInstance3D.new()
			var sb := BoxMesh.new()
			sb.size = Vector3(0.045, 0.52, 0.024)
			strap.mesh = sb
			strap.position = Vector3(0.03, 0.07, -0.15)
			strap.rotation_degrees = Vector3(0.0, 0.0, 28.0)
			strap.material_override = MeshFactory.make_mat(Color(0.35, 0.22, 0.12), 0.9, 0.0, "cloth")
			chest.add_child(strap)
			var bag := MeshInstance3D.new()
			var bb := BoxMesh.new()
			bb.size = Vector3(0.19, 0.20, 0.10)
			bag.mesh = bb
			bag.position = Vector3(-0.20, -0.09, 0.02)
			bag.rotation_degrees = Vector3(0.0, 8.0, -5.0)
			bag.material_override = MeshFactory.make_mat(accent_col.darkened(0.28), 0.92, 0.0, "cloth")
			hips.add_child(bag)
		"tool_belt":
			hips.add_child(_box(Vector3(0.42, 0.08, 0.27), Vector3(0.0, 0.05, 0.0), MeshFactory.make_mat(Color(0.30, 0.19, 0.10), 0.88, 0.0, "")))
			hips.add_child(_box(Vector3(0.12, 0.14, 0.05), Vector3(0.16, -0.03, -0.12), MeshFactory.make_mat(Color(0.42, 0.28, 0.14), 0.9, 0.0, "")))
		"fish_basket":
			hips.add_child(_box(Vector3(0.24, 0.20, 0.24), Vector3(-0.26, -0.08, 0.02), MeshFactory.make_mat(Color(0.54, 0.40, 0.22), 0.95, 0.0, "")))
		"prayer_beads":
			chest.add_child(_box(Vector3(0.035, 0.05, 0.02), Vector3(0.0, 0.16, -0.145), MeshFactory.make_mat(Color(0.35, 0.18, 0.10), 0.7, 0.0, "")))
		"headset":
			var hs_mat := MeshFactory.make_mat(Color(0.08, 0.09, 0.10), 0.4, 0.6, "")
			head_visuals.add_child(_box(Vector3(0.38, 0.04, 0.10), Vector3(0.0, 0.335, 0.0), hs_mat))
			for ex2 in [-0.185, 0.185]:
				head_visuals.add_child(_box(Vector3(0.04, 0.11, 0.13), Vector3(ex2, 0.16, 0.0), hs_mat))


func set_flashlight(enabled: bool) -> void:
	if flashlight_spot:
		flashlight_spot.visible = enabled


func set_first_person_mode(fp: bool) -> void:
	_first_person_hidden = fp
	if head_visuals:
		head_visuals.visible = not fp
	if backpack_node:
		backpack_node.visible = not fp


func set_equipped_tool(item_id: String) -> void:
	if _current_tool == item_id:
		return
	_current_tool = item_id
	if held_socket == null:
		return
	for child in held_socket.get_children():
		child.queue_free()
	torch_light = null

	match item_id:
		"stone_axe", "iron_axe":
			_attach_axe(item_id == "iron_axe")
		"bamboo_spear":
			_attach_spear()
		"iron_sword":
			_attach_sword()
		"fishing_rod":
			_attach_rod()
		"torch":
			_attach_torch()


func _attach_sword() -> void:
	var root := Node3D.new()
	var steel := MeshFactory.make_mat(Color(0.78, 0.82, 0.88), 0.32, 0.65) if false else null
	var blade := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.055, 0.78, 0.012)
	blade.mesh = bm
	blade.position = Vector3(0.0, 0.0, -0.52)
	blade.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.78, 0.82, 0.88)
	bmat.metallic = 0.65
	bmat.roughness = 0.32
	blade.material_override = bmat
	root.add_child(blade)
	var guard := MeshInstance3D.new()
	var gm := BoxMesh.new()
	gm.size = Vector3(0.20, 0.035, 0.05)
	guard.mesh = gm
	guard.position = Vector3(0.0, 0.0, -0.14)
	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = Color(0.72, 0.55, 0.22)
	gmat.metallic = 0.5
	gmat.roughness = 0.4
	guard.material_override = gmat
	root.add_child(guard)
	var grip := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.018
	hm.bottom_radius = 0.020
	hm.height = 0.20
	grip.mesh = hm
	grip.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	grip.position = Vector3(0.0, 0.0, -0.03)
	var hmat := StandardMaterial3D.new()
	hmat.albedo_color = Color(0.36, 0.24, 0.14)
	hmat.roughness = 0.85
	grip.material_override = hmat
	root.add_child(grip)
	held_socket.add_child(root)


func _attach_axe(is_iron: bool) -> void:
	var root := Node3D.new()
	var handle := MeshInstance3D.new()
	var hc := CylinderMesh.new()
	hc.top_radius = 0.017
	hc.bottom_radius = 0.020
	hc.height = 0.62
	handle.mesh = hc
	handle.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	handle.position = Vector3(0.0, 0.0, -0.20)
	handle.material_override = MeshFactory.make_mat(Color(0.48, 0.34, 0.20), 0.78, 0.0, "wood")
	root.add_child(handle)

	var head := MeshInstance3D.new()
	var hb := BoxMesh.new()
	hb.size = Vector3(0.028, 0.16, 0.11)
	head.mesh = hb
	head.position = Vector3(0.0, -0.04, -0.45)
	head.material_override = MeshFactory.make_mat(
		Color(0.48, 0.54, 0.60) if is_iron else Color(0.55, 0.54, 0.50),
		0.35 if is_iron else 0.85,
		0.78 if is_iron else 0.05,
		"stone"
	)
	root.add_child(head)
	held_socket.add_child(root)


func _attach_spear() -> void:
	var root := Node3D.new()
	var shaft := MeshInstance3D.new()
	var sc := CylinderMesh.new()
	sc.top_radius = 0.016
	sc.bottom_radius = 0.018
	sc.height = 1.65
	shaft.mesh = sc
	shaft.rotation_degrees = Vector3(90.0, 0.0, 0.0)
	shaft.position = Vector3(0.0, 0.0, -0.35)
	shaft.material_override = MeshFactory.make_mat(Color(0.45, 0.62, 0.28), 0.65, 0.0, "wood")
	root.add_child(shaft)

	var tip := MeshInstance3D.new()
	var tm := PrismMesh.new()
	tm.size = Vector3(0.045, 0.18, 0.03)
	tip.mesh = tm
	tip.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	tip.position = Vector3(0.0, 0.0, -1.22)
	tip.material_override = MeshFactory.make_mat(Color(0.58, 0.58, 0.56), 0.55, 0.2)
	root.add_child(tip)
	held_socket.add_child(root)


func _attach_rod() -> void:
	var rod := MeshInstance3D.new()
	var rc := CylinderMesh.new()
	rc.top_radius = 0.006
	rc.bottom_radius = 0.016
	rc.height = 1.85
	rod.mesh = rc
	rod.rotation_degrees = Vector3(72.0, 0.0, 0.0)
	rod.position = Vector3(0.0, 0.22, -0.78)
	rod.material_override = MeshFactory.make_mat(Color(0.66, 0.56, 0.30), 0.72)
	held_socket.add_child(rod)


func _attach_torch() -> void:
	var root := Node3D.new()
	var stick := MeshInstance3D.new()
	var sc := CylinderMesh.new()
	sc.top_radius = 0.024
	sc.bottom_radius = 0.018
	sc.height = 0.55
	stick.mesh = sc
	stick.rotation_degrees = Vector3(68.0, 0.0, 0.0)
	stick.position = Vector3(0.0, 0.08, -0.22)
	stick.material_override = MeshFactory.make_mat(Color(0.45, 0.30, 0.18), 0.85, 0.0, "wood")
	root.add_child(stick)

	var flame := MeshInstance3D.new()
	var fsph := SphereMesh.new()
	fsph.radius = 0.055
	fsph.height = 0.14
	flame.mesh = fsph
	flame.position = Vector3(0.0, 0.21, -0.45)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(1.0, 0.65, 0.15)
	fmat.emission_enabled = true
	fmat.emission = Color(1.0, 0.52, 0.10)
	fmat.emission_energy_multiplier = 4.5
	flame.material_override = fmat
	root.add_child(flame)

	torch_light = OmniLight3D.new()
	torch_light.position = Vector3(0.0, 0.24, -0.48)
	torch_light.light_color = Color(1.0, 0.64, 0.28)
	torch_light.light_energy = 2.8
	torch_light.omni_range = 14.0
	torch_light.shadow_enabled = true
	root.add_child(torch_light)
	held_socket.add_child(root)


func trigger_swing() -> void:
	_swing_timer = 0.38


func update_animation(delta: float, horiz_speed: float, max_speed: float, on_floor: bool, in_water: bool, crouching: bool, look_pitch: float = 0.0, look_yaw: float = 0.0) -> void:
	if hips == null or spine == null or chest == null or head_pivot == null:
		return
	if left_hip == null or right_hip == null or left_knee == null or right_knee == null:
		return
	if left_ankle == null or right_ankle == null or left_shoulder == null or right_shoulder == null:
		return
	if left_elbow == null or right_elbow == null:
		return
	_idle_time += delta
	if _swing_timer > 0.0:
		_swing_timer = maxf(0.0, _swing_timer - delta)

	if torch_light:
		torch_light.light_energy = 2.5 + sin(_idle_time * 18.0) * 0.28 + cos(_idle_time * 31.0) * 0.15

	var move_ratio := clampf(horiz_speed / maxf(max_speed, 0.1), 0.0, 1.35)
	if horiz_speed > 0.2:
		_walk_phase += delta * lerpf(4.5, 11.5, clampf(move_ratio, 0.0, 1.0))
	else:
		_walk_phase = lerpf(_walk_phase, roundf(_walk_phase / PI) * PI, delta * 6.0)

	var stride := sin(_walk_phase)
	var opp_stride := sin(_walk_phase + PI)
	var amp := clampf(move_ratio, 0.0, 1.0)
	var breathe := sin(_idle_time * 2.1) * 0.012

	var target_hip_y := 0.94
	if crouching:
		target_hip_y = 0.64
	elif in_water:
		target_hip_y = 0.80
	elif not on_floor:
		target_hip_y = 0.98
	target_hip_y += absf(stride) * 0.032 * amp + breathe

	hips.position.y = lerpf(hips.position.y, target_hip_y, delta * 12.0)
	# Small idle weight shift keeps the stance from looking frozen.
	var idle_shift := sin(_idle_time * 0.65) * 0.010 * (1.0 - amp)
	hips.position.x = lerpf(hips.position.x, idle_shift, delta * 4.0)
	hips.rotation.z = lerpf(hips.rotation.z, -stride * 0.035 * amp, delta * 10.0)

	var torso_lean := -0.24 if crouching else (-0.12 * amp)
	if in_water and horiz_speed > 0.3:
		torso_lean = -0.32
	spine.rotation.x = lerpf(spine.rotation.x, torso_lean, delta * 10.0)
	spine.rotation.z = lerpf(spine.rotation.z, stride * 0.022 * amp, delta * 10.0)
	chest.rotation.x = lerpf(chest.rotation.x, -0.012 + breathe * 0.55, delta * 6.0)
	chest.rotation.y = lerpf(chest.rotation.y, stride * 0.12 * amp, delta * 12.0)
	head_pivot.rotation.x = lerpf(head_pivot.rotation.x, clampf(look_pitch * 0.45, -0.45, 0.45), delta * 12.0)
	var head_turn := clampf(look_yaw, -1.1, 1.1) * 0.55 * (1.0 - clampf(amp * 1.6, 0.0, 1.0))
	head_pivot.rotation.y = lerpf(head_pivot.rotation.y, head_turn, delta * 6.0)

	# Legs
	var leg_swing := 0.68 * amp
	var crouch_hip_bend := 0.58 if crouching else 0.0
	var crouch_knee_bend := -1.05 if crouching else 0.0
	var idle_knee := -0.035 * (1.0 - amp)

	var l_hip_x := stride * leg_swing + crouch_hip_bend
	var r_hip_x := opp_stride * leg_swing + crouch_hip_bend
	var l_knee_x := -maxf(0.0, -stride) * 0.95 * amp + crouch_knee_bend - (0.25 if not on_floor else 0.0) + idle_knee
	var r_knee_x := -maxf(0.0, -opp_stride) * 0.95 * amp + crouch_knee_bend - (0.25 if not on_floor else 0.0) + idle_knee

	if in_water and horiz_speed > 0.3:
		l_hip_x = stride * 0.45 + 0.25
		r_hip_x = opp_stride * 0.45 + 0.25

	left_hip.rotation.x = lerpf(left_hip.rotation.x, l_hip_x, delta * 14.0)
	right_hip.rotation.x = lerpf(right_hip.rotation.x, r_hip_x, delta * 14.0)
	left_knee.rotation.x = lerpf(left_knee.rotation.x, l_knee_x, delta * 14.0)
	right_knee.rotation.x = lerpf(right_knee.rotation.x, r_knee_x, delta * 14.0)
	left_ankle.rotation.x = lerpf(left_ankle.rotation.x, -l_hip_x * 0.3 - l_knee_x * 0.3, delta * 12.0)
	right_ankle.rotation.x = lerpf(right_ankle.rotation.x, -r_hip_x * 0.3 - r_knee_x * 0.3, delta * 12.0)
	left_ankle.rotation.y = lerpf(left_ankle.rotation.y, 0.06, delta * 8.0)
	right_ankle.rotation.y = lerpf(right_ankle.rotation.y, -0.06, delta * 8.0)

	# Left Arm
	var arm_amp := 0.55 * amp
	var idle_arm := 0.035 * (1.0 - amp)
	left_shoulder.rotation.x = lerpf(left_shoulder.rotation.x, opp_stride * arm_amp + idle_arm + (0.35 if in_water else 0.0), delta * 12.0)
	left_shoulder.rotation.z = lerpf(left_shoulder.rotation.z, -0.075, delta * 8.0)
	left_elbow.rotation.x = lerpf(left_elbow.rotation.x, 0.14 + amp * 0.35 + (0.10 if in_water else 0.0), delta * 12.0)

	# Right Arm (layered swing or held tool stance)
	if _swing_timer > 0.0:
		var t := 1.0 - (_swing_timer / 0.38)
		var chop_arc := sin(t * PI)
		right_shoulder.rotation.x = lerpf(1.45, -0.65, chop_arc)
		right_shoulder.rotation.z = lerpf(0.25, -0.35, chop_arc)
		right_elbow.rotation.x = 0.35
		chest.rotation.y += (0.35 - chop_arc * 0.7) * 0.5
	elif _current_tool == "torch":
		right_shoulder.rotation.x = lerpf(right_shoulder.rotation.x, 0.78 + stride * 0.08 * amp, delta * 12.0)
		right_shoulder.rotation.z = lerpf(right_shoulder.rotation.z, 0.08, delta * 10.0)
		right_elbow.rotation.x = lerpf(right_elbow.rotation.x, 0.48, delta * 10.0)
	elif _current_tool == "fishing_rod":
		right_shoulder.rotation.x = lerpf(right_shoulder.rotation.x, 0.62, delta * 10.0)
		right_shoulder.rotation.z = lerpf(right_shoulder.rotation.z, 0.0, delta * 10.0)
		right_elbow.rotation.x = lerpf(right_elbow.rotation.x, 0.42, delta * 10.0)
	else:
		var base_hold := 0.28 if _current_tool != "" else 0.0
		right_shoulder.rotation.x = lerpf(right_shoulder.rotation.x, stride * arm_amp + idle_arm + base_hold, delta * 12.0)
		right_shoulder.rotation.z = lerpf(right_shoulder.rotation.z, 0.075, delta * 8.0)
		right_elbow.rotation.x = lerpf(right_elbow.rotation.x, 0.14 + amp * 0.35 + base_hold, delta * 12.0)


func update_sitting_animation(delta: float) -> void:
	if hips == null or spine == null or head_pivot == null:
		return
	_idle_time += delta
	hips.position.y = lerpf(hips.position.y, 0.56, delta * 12.0)
	spine.rotation.x = lerpf(spine.rotation.x, -0.06, delta * 10.0)
	chest.rotation.x = lerpf(chest.rotation.x, 0.0, delta * 10.0)
	head_pivot.rotation.x = lerpf(head_pivot.rotation.x, 0.05, delta * 10.0)
	left_hip.rotation.x = lerpf(left_hip.rotation.x, 1.30, delta * 12.0)
	right_hip.rotation.x = lerpf(right_hip.rotation.x, 1.30, delta * 12.0)
	left_knee.rotation.x = lerpf(left_knee.rotation.x, -1.25, delta * 12.0)
	right_knee.rotation.x = lerpf(right_knee.rotation.x, -1.25, delta * 12.0)
	left_shoulder.rotation.x = lerpf(left_shoulder.rotation.x, 0.30, delta * 10.0)
	right_shoulder.rotation.x = lerpf(right_shoulder.rotation.x, 0.30, delta * 10.0)
	left_elbow.rotation.x = lerpf(left_elbow.rotation.x, 0.35, delta * 10.0)
	right_elbow.rotation.x = lerpf(right_elbow.rotation.x, 0.35, delta * 10.0)


func update_cycling_animation(delta: float, pedal_phase: float, steer_angle: float, speed_ratio: float, look_pitch: float = 0.0) -> void:
	if hips == null or spine == null or chest == null or head_pivot == null:
		return
	_idle_time += delta
	hips.position.y = lerpf(hips.position.y, 0.72, delta * 14.0)
	hips.position.x = lerpf(hips.position.x, 0.0, delta * 12.0)
	hips.rotation.z = lerpf(hips.rotation.z, -steer_angle * 0.15, delta * 10.0)

	# Ergonomic forward lean over handlebars
	spine.rotation.x = lerpf(spine.rotation.x, -0.36 - speed_ratio * 0.08, delta * 10.0)
	spine.rotation.z = lerpf(spine.rotation.z, 0.0, delta * 10.0)
	chest.rotation.x = lerpf(chest.rotation.x, -0.08, delta * 10.0)
	chest.rotation.y = lerpf(chest.rotation.y, steer_angle * 0.35, delta * 12.0)
	head_pivot.rotation.x = lerpf(head_pivot.rotation.x, clampf(look_pitch * 0.45 + 0.22, -0.3, 0.55), delta * 12.0)
	head_pivot.rotation.y = lerpf(head_pivot.rotation.y, steer_angle * 0.35, delta * 10.0)

	# Alternating bicycle crank pedaling
	var l_crank := sin(pedal_phase)
	var r_crank := sin(pedal_phase + PI)
	left_hip.rotation.x = lerpf(left_hip.rotation.x, 0.78 + l_crank * 0.38, delta * 16.0)
	right_hip.rotation.x = lerpf(right_hip.rotation.x, 0.78 + r_crank * 0.38, delta * 16.0)
	left_knee.rotation.x = lerpf(left_knee.rotation.x, -0.95 - cos(pedal_phase) * 0.35, delta * 16.0)
	right_knee.rotation.x = lerpf(right_knee.rotation.x, -0.95 - cos(pedal_phase + PI) * 0.35, delta * 16.0)
	left_ankle.rotation.x = lerpf(left_ankle.rotation.x, 0.15, delta * 12.0)
	right_ankle.rotation.x = lerpf(right_ankle.rotation.x, 0.15, delta * 12.0)

	# Both hands extended gripping the handlebars
	left_shoulder.rotation.x = lerpf(left_shoulder.rotation.x, 0.92 - steer_angle * 0.18, delta * 12.0)
	left_shoulder.rotation.z = lerpf(left_shoulder.rotation.z, -0.10, delta * 10.0)
	left_elbow.rotation.x = lerpf(left_elbow.rotation.x, 0.28, delta * 12.0)

	right_shoulder.rotation.x = lerpf(right_shoulder.rotation.x, 0.92 + steer_angle * 0.18, delta * 12.0)
	right_shoulder.rotation.z = lerpf(right_shoulder.rotation.z, 0.10, delta * 10.0)
	right_elbow.rotation.x = lerpf(right_elbow.rotation.x, 0.28, delta * 12.0)
