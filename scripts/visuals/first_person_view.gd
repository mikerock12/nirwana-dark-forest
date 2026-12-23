class_name FirstPersonView
extends Node3D
## First-person aim viewmodel attached to the local camera.
## Shows only the survivor's held weapon, hands (and flashlight if lit), matching the character palette.

const WEAPON_POSES := {
	"pistol": {"pos": Vector3(0.16, -0.17, -0.52), "rot": Vector3(0.02, 0.05, 0.0), "scale": 0.58, "two_hand": false, "r_hand": Vector3(0.0, -0.07, 0.03), "l_hand": Vector3(-0.05, -0.10, -0.01), "muzzle": Vector3(0.0, 0.09, -0.32)},
	"revolver": {"pos": Vector3(0.16, -0.17, -0.52), "rot": Vector3(0.02, 0.05, 0.0), "scale": 0.58, "two_hand": false, "r_hand": Vector3(0.0, -0.07, 0.04), "l_hand": Vector3(-0.05, -0.10, 0.0), "muzzle": Vector3(0.0, 0.10, -0.35)},
	"smg": {"pos": Vector3(0.16, -0.18, -0.54), "rot": Vector3(0.01, 0.04, 0.0), "scale": 0.56, "two_hand": true, "r_hand": Vector3(0.0, -0.06, 0.04), "l_hand": Vector3(-0.02, -0.06, -0.15), "muzzle": Vector3(0.0, 0.09, -0.44)},
	"shotgun": {"pos": Vector3(0.18, -0.20, -0.49), "rot": Vector3(0.01, 0.04, 0.0), "scale": 0.56, "two_hand": true, "r_hand": Vector3(0.0, -0.01, -0.02), "l_hand": Vector3(-0.02, 0.03, -0.34), "muzzle": Vector3(0.0, 0.15, -0.98)},
	"rifle": {"pos": Vector3(0.18, -0.20, -0.49), "rot": Vector3(0.01, 0.04, 0.0), "scale": 0.56, "two_hand": true, "r_hand": Vector3(0.0, -0.01, -0.02), "l_hand": Vector3(-0.02, 0.03, -0.36), "muzzle": Vector3(0.0, 0.13, -0.96)},
	"hunting_rifle": {"pos": Vector3(0.17, -0.20, -0.48), "rot": Vector3(0.01, 0.04, 0.0), "scale": 0.56, "two_hand": true, "r_hand": Vector3(0.0, -0.01, -0.02), "l_hand": Vector3(-0.02, 0.03, -0.36), "muzzle": Vector3(0.0, 0.13, -1.04)},
	"knife": {"pos": Vector3(0.24, -0.23, -0.49), "rot": Vector3(-0.42, -0.14, 0.18), "scale": 0.62, "two_hand": false, "r_hand": Vector3(0.0, -0.06, 0.0), "l_hand": Vector3.ZERO, "muzzle": Vector3(0.0, 0.28, -0.05)},
	"machete": {"pos": Vector3(0.25, -0.25, -0.51), "rot": Vector3(-0.46, -0.16, 0.22), "scale": 0.60, "two_hand": false, "r_hand": Vector3(0.0, -0.06, 0.0), "l_hand": Vector3.ZERO, "muzzle": Vector3(0.0, 0.45, -0.05)},
	"axe": {"pos": Vector3(0.26, -0.27, -0.53), "rot": Vector3(-0.42, -0.12, 0.16), "scale": 0.58, "two_hand": false, "r_hand": Vector3(0.0, -0.02, 0.0), "l_hand": Vector3.ZERO, "muzzle": Vector3(0.0, 0.46, -0.12)},
	"bat": {"pos": Vector3(0.26, -0.27, -0.53), "rot": Vector3(-0.44, -0.14, 0.20), "scale": 0.58, "two_hand": false, "r_hand": Vector3(0.0, -0.04, 0.0), "l_hand": Vector3.ZERO, "muzzle": Vector3(0.0, 0.56, -0.05)},
}

var character := "male"
var weapon_id := "knife"
var flashlight_enabled := false
var weapon_root: Node3D
var weapon_muzzle: Node3D
var right_hand: Node3D
var left_hand: Node3D
var flashlight_root: Node3D
var flashlight_socket: Node3D

var _sway_pivot: Node3D
var _recoil_pivot: Node3D
var _skin_mat: StandardMaterial3D
var _cuff_mat: StandardMaterial3D
var _sleeve_mat: StandardMaterial3D
var _clock := 0.0
var _recoil := 0.0
var _swing := 0.0
var _reload_dip := 0.0


func setup(p_character: String) -> void:
	character = p_character
	name = "FirstPersonView"
	if character == "female":
		_skin_mat = MeshTools.material(Color("d9a684"), 0.72)
		_cuff_mat = MeshTools.material(Color("3b2c22"), 0.82)
		_sleeve_mat = MeshTools.material(Color("2f4637"), 0.85)
	else:
		_skin_mat = MeshTools.material(Color("e2b08b"), 0.72)
		_cuff_mat = MeshTools.material(Color("7a432b"), 0.78)
		_sleeve_mat = MeshTools.material(Color("456c85"), 0.82)
	_sway_pivot = Node3D.new()
	_sway_pivot.name = "SwayPivot"
	add_child(_sway_pivot)
	_recoil_pivot = Node3D.new()
	_recoil_pivot.name = "RecoilPivot"
	_sway_pivot.add_child(_recoil_pivot)
	right_hand = _build_hand_arm("RightHand", true)
	_recoil_pivot.add_child(right_hand)
	left_hand = _build_hand_arm("LeftHand", false)
	_sway_pivot.add_child(left_hand)
	flashlight_root = Node3D.new()
	flashlight_root.name = "FpsFlashlight"
	CharacterVisual.build_flashlight_mesh(flashlight_root, true)
	flashlight_root.scale = Vector3.ONE * 0.65
	flashlight_root.position = Vector3(0.0, 0.03, -0.02)
	flashlight_socket = Node3D.new()
	flashlight_socket.name = "FpsFlashlightLightSocket"
	flashlight_socket.position = Vector3(0.0, 0.0, -0.22)
	flashlight_root.add_child(flashlight_socket)
	left_hand.add_child(flashlight_root)
	flashlight_root.visible = false
	equip_weapon(weapon_id)
	visible = false


func _build_hand_arm(node_name: String, is_right: bool) -> Node3D:
	var root_node := Node3D.new()
	root_node.name = node_name
	# Stylized rounded fist/hand matching KayKit survivor proportions.
	MeshTools.sphere(root_node, 0.048, Vector3.ZERO, _skin_mat, Vector3(0.95, 0.88, 1.15))
	var thumb_x := -0.036 if is_right else 0.036
	MeshTools.sphere(root_node, 0.024, Vector3(thumb_x, 0.022, -0.015), _skin_mat, Vector3(0.9, 0.9, 1.35))
	# Leather bracer / cuff behind the wrist.
	var cuff := MeshTools.cylinder(root_node, 0.052, 0.095, Vector3(0.0, -0.02, 0.075), _cuff_mat, 10)
	cuff.rotation.x = PI * 0.52
	# Forearm sleeve extending naturally back toward the lower corner of the screen.
	var arm_x := 0.055 if is_right else -0.055
	var arm := MeshTools.cylinder(root_node, 0.056, 0.26, Vector3(arm_x, -0.09, 0.21), _sleeve_mat, 10)
	arm.rotation = Vector3(PI * 0.42, -0.22 if is_right else 0.22, 0.0)
	_disable_shadows(root_node)
	return root_node


func equip_weapon(id: String) -> void:
	weapon_id = id
	if weapon_root:
		weapon_root.free()
		weapon_root = null
		weapon_muzzle = null
	var pose: Dictionary = WEAPON_POSES.get(id, WEAPON_POSES["knife"])
	weapon_root = Node3D.new()
	weapon_root.name = "FpsWeapon"
	weapon_root.position = pose["pos"]
	weapon_root.rotation = pose["rot"]
	weapon_root.scale = Vector3.ONE * float(pose["scale"])
	_recoil_pivot.add_child(weapon_root)
	CharacterVisual.build_weapon_model(weapon_root, id)
	_disable_shadows(weapon_root)
	weapon_muzzle = Node3D.new()
	weapon_muzzle.name = "FpsMuzzle"
	weapon_muzzle.position = pose["muzzle"]
	weapon_root.add_child(weapon_muzzle)
	_layout_hands()


func set_flashlight(enabled: bool) -> void:
	flashlight_enabled = enabled
	if flashlight_root:
		flashlight_root.visible = enabled
	_layout_hands()


func _layout_hands() -> void:
	if right_hand == null or left_hand == null or weapon_root == null:
		return
	var pose: Dictionary = WEAPON_POSES.get(weapon_id, WEAPON_POSES["knife"])
	var weapon_xf := Transform3D(Basis.from_euler(pose["rot"]).scaled(Vector3.ONE * float(pose["scale"])), pose["pos"])
	var r_local: Vector3 = pose["r_hand"]
	right_hand.position = weapon_xf * r_local
	right_hand.rotation = Vector3(-0.08, 0.14, 0.06)
	if flashlight_enabled:
		# Left hand holds the lit flashlight on the left side, illuminating straight ahead.
		left_hand.visible = true
		left_hand.position = Vector3(-0.23, -0.21, -0.44)
		left_hand.rotation = Vector3(0.0, -0.08, -0.04)
		return
	var l_local: Vector3 = pose["l_hand"]
	if l_local != Vector3.ZERO:
		left_hand.visible = true
		left_hand.position = weapon_xf * l_local
		left_hand.rotation = Vector3(0.06, -0.32 if bool(pose["two_hand"]) else -0.24, -0.10)
	else:
		# Melee guard: keep the left hand visible on the left side like an FPS stance.
		left_hand.visible = true
		left_hand.position = Vector3(-0.24, -0.24, -0.44)
		left_hand.rotation = Vector3(0.08, -0.18, -0.12)


func trigger_action(action_name: String) -> void:
	match action_name:
		"shoot":
			_recoil = 1.0
		"attack", "flying_kick":
			_swing = 1.0
		"reload":
			_reload_dip = 1.0


func update_motion(move_speed: float, delta: float) -> void:
	if not visible:
		return
	_clock += delta
	var bob_rate := 7.5 if move_speed > 0.2 else 1.8
	var bob_amp := clampf(move_speed / 3.0, 0.0, 1.0) * 0.014 + 0.0025
	var target_sway := Vector3(sin(_clock * bob_rate * 0.5) * bob_amp, absf(cos(_clock * bob_rate * 0.5)) * bob_amp * 0.7, 0.0)
	_sway_pivot.position = _sway_pivot.position.lerp(target_sway, 1.0 - exp(-12.0 * delta))
	_recoil = move_toward(_recoil, 0.0, delta * 6.5)
	_swing = move_toward(_swing, 0.0, delta * 4.2)
	_reload_dip = move_toward(_reload_dip, 0.0, delta * 2.2)
	var kick_z := _recoil * 0.075
	var kick_rot_x := _recoil * 0.14
	var swing_phase := sin(_swing * PI)
	var dip_y := -sin(_reload_dip * PI) * 0.16
	_recoil_pivot.position = Vector3(-swing_phase * 0.14, dip_y - swing_phase * 0.04, kick_z - swing_phase * 0.10)
	_recoil_pivot.rotation = Vector3(kick_rot_x - swing_phase * 0.45, swing_phase * 0.55, swing_phase * 0.32)


func muzzle_world_position() -> Vector3:
	if weapon_muzzle and weapon_muzzle.is_inside_tree():
		return weapon_muzzle.global_position
	return global_position - global_basis.z * 0.5


static func _disable_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadows(child)
