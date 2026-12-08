class_name CharacterVisual
extends Node3D

const MODELS := {
	"male": "res://assets/models/kaykit/survivor_male.glb",
	"female": "res://assets/models/kaykit/survivor_female.glb",
	"witch": "res://assets/models/kaykit/witch.glb",
	"zombie": "res://assets/models/kenney/character-zombie.glb",
	"zombie_thin": "res://assets/models/creatures/zombie_thin.glb",
	"vampire": "res://assets/models/kenney/character-vampire.glb",
	"werewolf": "res://assets/models/creatures/werewolf.glb",
	"deer": "res://assets/models/animals/deer.glb",
	"rabbit": "res://assets/models/animals/rabbit.glb",
	"boar": "res://assets/models/animals/boar.glb",
}

var model: Node3D
## Imported glTF models face +Z; gameplay code treats -Z of this node as forward.
## The facing pivot turns every model 180 degrees so forward movement shows the face.
var facing: Node3D
var player: AnimationPlayer
var current := ""
var kind := ""
var target_height := 1.8
var _clock := 0.0
var _motion := 0.0
var _action_left := 0.0
var weapon_model: Node3D


func build(p_kind: String) -> void:
	kind = p_kind
	target_height = {"werewolf": 2.35, "witch": 2.0, "deer": 1.55, "rabbit": 0.55, "boar": 0.9}.get(kind, 1.8)
	var packed := load(MODELS.get(kind, MODELS["male"])) as PackedScene
	model = packed.instantiate() as Node3D
	facing = Node3D.new()
	facing.name = "Facing"
	add_child(facing)
	facing.add_child(model)
	_filter_accessories(model)
	if str(MODELS.get(kind, "")).contains("/kenney/"):
		_apply_kenney_material(model)
	player = _find_animation_player(model)
	_normalize()
	facing.rotation.y = PI
	if kind in ["male", "female"]: equip_weapon("knife")


func _filter_accessories(node: Node) -> void:
	if node is MeshInstance3D:
		var n := node.name.to_lower()
		var accessory := false
		for token in ["axe", "shield", "mug", "crossbow", "knife", "throwable", "spellbook", "wand", "staff"]:
			if token in n:
				accessory = true
		if kind in ["male", "female"] and "hat" in n:
			accessory = true
		if kind == "witch" and "staff" in n:
			accessory = false
		node.visible = not accessory
	for child in node.get_children():
		_filter_accessories(child)


func _apply_kenney_material(node: Node) -> void:
	if DisplayServer.get_name() == "headless": return
	if node is MeshInstance3D:
		var material := StandardMaterial3D.new()
		material.albedo_texture = load("res://assets/models/kenney/Textures/colormap.png")
		material.roughness = 0.82
		for i in node.get_surface_override_material_count():
			node.set_surface_override_material(i, material)
	for child in node.get_children():
		_apply_kenney_material(child)


func _find_animation_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_animation_player(child)
		if found:
			return found
	return null


func _normalize() -> void:
	if model == null:
		return
	var bounds := _bounds(model)
	if bounds.size.y < 0.01:
		return
	var factor := target_height / bounds.size.y
	model.scale = Vector3.ONE * factor
	model.position = Vector3(-bounds.get_center().x * factor, -bounds.position.y * factor, -bounds.get_center().z * factor)


func _bounds(node: Node) -> AABB:
	var result := AABB()
	var first := true
	if node is MeshInstance3D and node.visible:
		var local: AABB = node.get_aabb()
		var relative: Transform3D = global_transform.affine_inverse() * node.global_transform
		for i in 8:
			var point: Vector3 = relative * local.get_endpoint(i)
			if first:
				result = AABB(point, Vector3.ZERO)
				first = false
			else:
				result = result.expand(point)
	for child in node.get_children():
		var child_bounds := _bounds(child)
		if child_bounds.size != Vector3.ZERO:
			if first:
				result = child_bounds
				first = false
			else:
				result = result.merge(child_bounds)
	return result


func animate_state(state: String, speed: float, delta: float) -> void:
	_clock += delta
	_motion = lerpf(_motion, clampf(speed, 0.0, 1.0), 1.0 - exp(-10.0 * delta))
	if player and player.has_animation(state):
		if current != state:
			current = state
			player.play(state, 0.16)
		player.speed_scale = clampf(0.75 + speed * 0.4, 0.75, 1.5)
	elif model:
		model.rotation.z = sin(_clock * 7.0) * 0.025 * _motion
		model.position.y += 0.0


func locomotion(speed: float, aiming: bool, delta: float) -> void:
	var clip := "Idle"
	if speed > 0.65:
		clip = "Running_A"
	elif speed > 0.05:
		clip = "Walking_A"
	if aiming:
		clip = "2H_Ranged_Aiming"
	if kind in ["zombie", "vampire"]:
		clip = "sprint" if speed > 0.65 else ("walk" if speed > 0.05 else "idle")
	elif kind == "zombie_thin":
		clip = "run" if speed > 0.65 else ("walk" if speed > 0.05 else "idle")
	elif kind == "witch":
		clip = "Spellcasting" if aiming else clip
	elif kind == "rabbit":
		clip = "run" if speed > 0.05 else "idle"
	elif kind in ["deer", "boar"]:
		clip = "walk" if speed > 0.05 else "idle"
	animate_state(clip, speed, delta)


func action(name: String) -> void:
	if kind in ["werewolf", "deer", "rabbit", "boar"] and name == "death":
		if model: model.rotation.z = PI * 0.5
		return
	var mapped := name
	if kind in ["zombie", "vampire"]:
		mapped = {"attack": "attack-melee-right", "hit": "emote-no", "death": "die", "interact": "pick-up"}.get(name, name)
	elif kind == "zombie_thin":
		mapped = {"death": "die", "interact": "idle"}.get(name, name)
	elif kind in ["male", "female", "witch"]:
		mapped = {
			"attack": "1H_Melee_Attack_Slice_Diagonal",
			"shoot": "2H_Ranged_Shoot",
			"reload": "2H_Ranged_Reload",
			"hit": "Hit_A",
			"death": "Death_A",
			"interact": "PickUp",
			"dodge": "Dodge_Forward",
			"heal": "Use_Item",
			"spell": "Spellcast_Shoot",
		}.get(name, name)
	animate_state(mapped, 1.0, 0.0)
	_action_left = 0.6


func equip_weapon(weapon_id: String) -> void:
	if weapon_model:
		weapon_model.free()
		weapon_model = null
	var socket := _find_socket(model)
	if socket == null: return
	weapon_model = Node3D.new()
	socket.add_child(weapon_model)
	weapon_model.rotation = Vector3(0, 0, -0.15)
	var metal := MeshTools.material(Color("31393c"), 0.24, 0.72)
	var wood := MeshTools.material(Color("66462c"), 0.75)
	var blade := MeshTools.material(Color("b8c4c2"), 0.2, 0.82)
	match weapon_id:
		"knife":
			MeshTools.box(weapon_model, Vector3(0.035, 0.32, 0.08), Vector3(0, 0.16, 0), blade)
			MeshTools.box(weapon_model, Vector3(0.065, 0.14, 0.07), Vector3(0, -0.07, 0), wood)
		"pistol":
			MeshTools.box(weapon_model, Vector3(0.09, 0.14, 0.32), Vector3(0, 0.08, -0.12), metal)
			MeshTools.box(weapon_model, Vector3(0.08, 0.20, 0.10), Vector3(0, -0.06, 0.02), wood)
		"shotgun", "rifle":
			MeshTools.box(weapon_model, Vector3(0.11, 0.15, 0.65), Vector3(0, 0.08, -0.27), wood)
			var barrel := MeshTools.cylinder(weapon_model, 0.028, 0.70, Vector3(0, 0.13, -0.65), metal, 10)
			barrel.rotation.x = PI * 0.5


func _find_socket(node: Node) -> Node3D:
	if node is Node3D and node.name.to_lower() in ["handslot.r", "handslot_r", "hand.r", "hand_r"]: return node
	for child in node.get_children():
		var found := _find_socket(child)
		if found: return found
	return null


func is_playing_action() -> bool:
	return player != null and player.is_playing() and current not in ["Idle", "Walking_A", "Running_A", "2H_Ranged_Aiming", "idle", "walk", "sprint", "run"]
