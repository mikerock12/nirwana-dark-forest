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
const HUMANOIDS := ["male", "female", "witch"]
## Ground speed (m/s) each locomotion clip covers at playback speed 1.0, measured from the
## planted feet with tools/measure_strides.gd. Playback speed = real speed / stride speed,
## so the feet stay planted instead of sliding over the ground.
const STRIDE := {
	"humanoid": {"Walking_A": 0.57, "Running_B": 1.74, "Running_A": 3.2, "Walking_Backwards": 0.58, "Running_Strafe_Left": 3.15, "Running_Strafe_Right": 3.1},
	"witch": {"Walking_A": 0.46, "Running_B": 1.41, "Running_A": 2.6, "Walking_Backwards": 0.47, "Running_Strafe_Left": 2.58, "Running_Strafe_Right": 2.52},
	"zombie": {"walk": 2.1, "sprint": 5.0},
	"vampire": {"walk": 2.2, "sprint": 5.3},
	"zombie_thin": {"walk": 0.68, "run": 2.76},
	"deer": {"walk": 1.05},
	"rabbit": {"run": 1.7},
	"boar": {"walk": 0.53},
}
const LOCO_CLIPS := ["Idle", "Walking_A", "Running_B", "Running_A", "Walking_Backwards", "Running_Strafe_Left", "Running_Strafe_Right"]
const UPPER_TOKENS := ["spine", "chest", "neck", "head", "arm", "hand", "elbow", "shoulder"]
## Actions that only need the arms when the character is moving.
const UPPER_ACTIONS := ["attack", "shoot", "reload", "heal", "interact", "spell", "hit"]

var model: Node3D
## Imported glTF models face +Z; gameplay code treats -Z of this node as forward.
## The facing pivot turns every model 180 degrees so forward movement shows the face.
var facing: Node3D
var player: AnimationPlayer
var tree: AnimationTree
var current := ""
var kind := ""
var target_height := 1.8
## Smoothed horizontal speed (m/s) measured from the visual's own displacement.
var ground_speed := 0.0
var dead := false
var _clock := 0.0
var _action_left := 0.0
var _aim_weight := 0.0
var _local_velocity := Vector2.ZERO
var _last_position := Vector3.ZERO
var _has_last := false
var _loco_state := ""
var _bob := 0.0
var weapon_model: Node3D
var weapon_muzzle: Node3D
var flashlight_model: Node3D
var _flashlight_light: SpotLight3D
var _flashlight_lens: StandardMaterial3D
var first_person_hidden := false
var _stance: StanceModifier
var _crouch_blend := 0.0
var _prone_blend := 0.0
var _prone_clip := false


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
	if player: _loop_cycles(player)
	_normalize()
	_add_contact_shadow()
	# Most imported glTF models face +Z; boar.glb already faces -Z (nose at lower Z than tail).
	facing.rotation.y = 0.0 if kind == "boar" else PI
	if kind in HUMANOIDS and player:
		_build_tree()
		var skeleton := _find_skeleton(model)
		if skeleton:
			_stance = StanceModifier.new()
			skeleton.add_child(_stance)
			_stance.setup(skeleton)
	if kind in ["male", "female"]: equip_weapon("knife")


## Soft dark disc under the feet: grounds the character even where the shadow map is off or far.
func _add_contact_shadow() -> void:
	var radius: float = {"deer": 0.55, "boar": 0.5, "rabbit": 0.22, "werewolf": 0.6}.get(kind, 0.42)
	var quad := PlaneMesh.new()
	quad.size = Vector2(radius * 2.0, radius * (2.6 if kind in ["deer", "boar"] else 2.0))
	var shadow := MeshInstance3D.new()
	shadow.name = "ContactShadow"
	shadow.mesh = quad
	shadow.material_override = contact_shadow_material()
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow.position.y = 0.035
	add_child(shadow)


static var _contact_material: StandardMaterial3D
static var _kenney_shared_material: StandardMaterial3D


static func release_shared_materials() -> void:
	_contact_material = null
	_kenney_shared_material = null

static func contact_shadow_material() -> StandardMaterial3D:
	if _contact_material: return _contact_material
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0, 0, 0, 0.62))
	gradient.set_color(1, Color(0, 0, 0, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(0.5, 0.0)
	texture.width = 64
	texture.height = 64
	_contact_material = StandardMaterial3D.new()
	_contact_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_contact_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_contact_material.albedo_texture = texture
	_contact_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	_contact_material.render_priority = -1
	return _contact_material


## The imported glTF clips have no loop flag, so cyclic clips would play once and freeze while the
## body keeps moving (the "sliding" look). Mark every locomotion/idle/hold cycle as looping.
func _loop_cycles(anim_player: AnimationPlayer) -> void:
	for clip_name in anim_player.get_animation_list():
		var lower := String(clip_name).to_lower()
		var cyclic := false
		for token in ["idle", "walk", "run", "sprint", "strafe", "aiming", "spellcasting", "blocking"]:
			if token in lower: cyclic = true
		if cyclic:
			anim_player.get_animation(clip_name).loop_mode = Animation.LOOP_LINEAR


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
	if _kenney_shared_material == null:
		_kenney_shared_material = StandardMaterial3D.new()
		_kenney_shared_material.albedo_texture = load("res://assets/models/kenney/Textures/colormap.png")
		_kenney_shared_material.roughness = 0.78
		_kenney_shared_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if node is MeshInstance3D:
		for i in node.get_surface_override_material_count():
			node.set_surface_override_material(i, _kenney_shared_material)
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
	# Skinned animals whose bind-pose mesh AABB is offset/scaled differently from their animated
	# skeleton must be grounded from their real animated skeleton pose instead of mesh.get_aabb().
	if kind in ["deer", "boar"]:
		_normalize_from_skeleton()
		return
	var bounds := _bounds(model)
	if bounds.size.y < 0.01:
		return
	var factor := target_height / bounds.size.y
	model.scale = Vector3.ONE * factor
	model.position = Vector3(-bounds.get_center().x * factor, -bounds.position.y * factor, -bounds.get_center().z * factor)


func _normalize_from_skeleton() -> void:
	var skeleton := _find_skeleton(model)
	if skeleton == null:
		return
	if player:
		var clip := "idle" if player.has_animation("idle") else ("walk" if player.has_animation("walk") else "")
		if clip != "":
			player.play(clip)
			player.seek(0.0, true)
			player.advance(0.0)
	var min_b := Vector3(INF, INF, INF)
	var max_b := Vector3(-INF, -INF, -INF)
	var inv := model.global_transform.affine_inverse()
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i).to_lower()
		if bone.begins_with("ik") or bone.begins_with("control") or bone == "root" or bone == "main":
			continue
		var p: Vector3 = inv * (skeleton.global_transform * skeleton.get_bone_global_pose(i).origin)
		min_b = min_b.min(p)
		max_b = max_b.max(p)
	if not is_finite(min_b.y) or (max_b.y - min_b.y) < 0.05:
		return
	if kind == "deer":
		# Deer hoof bones sit ~0.10 above the hoof bottoms (y=0 in skeleton space) and antlers sit above Head.
		var factor := target_height / 1.83
		model.scale = Vector3.ONE * factor
		model.position = Vector3(-(min_b.x + max_b.x) * 0.5 * factor, 0.0, -(min_b.z + max_b.z) * 0.5 * factor)
	elif kind == "boar":
		# Boar skeleton spans y=[0.20..0.68] with flesh/hooves reaching y≈0.17..0.76; keep realistic 0.90 m height.
		var factor := target_height / 0.60
		model.scale = Vector3.ONE * factor
		var hoof_bottom := maxf(0.0, min_b.y - 0.03)
		model.position = Vector3(-(min_b.x + max_b.x) * 0.5 * factor, -hoof_bottom * factor, -(min_b.z + max_b.z) * 0.5 * factor)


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


# ------------------------------------------------------------------ humanoid blend tree

## Legs follow the locomotion state machine; arms can layer aiming and one-shot actions so a
## survivor can shoot or reload while running without the feet freezing in place.
func _build_tree() -> void:
	var blend := AnimationNodeBlendTree.new()
	var transition := AnimationNodeTransition.new()
	transition.xfade_time = 0.18
	transition.input_count = LOCO_CLIPS.size()
	blend.add_node("Loco", transition)
	for i in LOCO_CLIPS.size():
		transition.set_input_name(i, LOCO_CLIPS[i])
		var clip := AnimationNodeAnimation.new()
		clip.animation = LOCO_CLIPS[i]
		blend.add_node(LOCO_CLIPS[i], clip)
		blend.connect_node("Loco", i, LOCO_CLIPS[i])
	blend.add_node("LocoSpeed", AnimationNodeTimeScale.new())
	blend.connect_node("LocoSpeed", 0, "Loco")
	var aim_clip := AnimationNodeAnimation.new()
	aim_clip.animation = "Spellcasting" if kind == "witch" else "2H_Ranged_Aiming"
	blend.add_node("AimClip", aim_clip)
	var aim := AnimationNodeBlend2.new()
	blend.add_node("Aim", aim)
	blend.connect_node("Aim", 0, "LocoSpeed")
	blend.connect_node("Aim", 1, "AimClip")
	var upper_clip := AnimationNodeAnimation.new()
	upper_clip.animation = "Idle"
	blend.add_node("UpperClip", upper_clip)
	var upper := AnimationNodeOneShot.new()
	upper.fadein_time = 0.08
	upper.fadeout_time = 0.18
	blend.add_node("Upper", upper)
	blend.connect_node("Upper", 0, "Aim")
	blend.connect_node("Upper", 1, "UpperClip")
	var full_clip := AnimationNodeAnimation.new()
	full_clip.animation = "Idle"
	blend.add_node("FullClip", full_clip)
	var full := AnimationNodeOneShot.new()
	full.fadein_time = 0.08
	full.fadeout_time = 0.2
	blend.add_node("Full", full)
	blend.connect_node("Full", 0, "Upper")
	blend.connect_node("Full", 1, "FullClip")
	blend.connect_node("output", 0, "Full")
	for path in _upper_body_tracks():
		aim.set_filter_path(path, true)
		upper.set_filter_path(path, true)
	aim.filter_enabled = true
	upper.filter_enabled = true
	tree = AnimationTree.new()
	tree.name = "LocomotionTree"
	tree.tree_root = blend
	# The tree sits next to the AnimationPlayer so both resolve tracks from the same root node.
	player.get_parent().add_child(tree)
	tree.anim_player = tree.get_path_to(player)
	tree.root_node = tree.get_path_to(player.get_node(player.root_node))
	tree.active = true
	_set_loco("Idle", 1.0)


func _upper_body_tracks() -> Array:
	var result: Array = []
	var source := player.get_animation("Running_A")
	if source == null: return result
	for i in source.get_track_count():
		var path := source.track_get_path(i)
		if path.get_subname_count() == 0: continue
		var bone := str(path.get_subname(0)).to_lower()
		for token in UPPER_TOKENS:
			if token in bone and not path in result:
				result.append(path)
				break
	return result


func _set_loco(state: String, scale: float) -> void:
	if tree == null or not tree.active: return
	if state != _loco_state:
		_loco_state = state
		current = state
		tree.set("parameters/Loco/transition_request", state)
	tree.set("parameters/LocoSpeed/scale", scale)


# ------------------------------------------------------------------ locomotion

## Call every physics frame. Speed and direction come from the actual displacement of this node,
## so local, AI and network-interpolated characters all animate exactly as they move.
func locomotion(aiming: bool, delta: float) -> void:
	_clock += delta
	if delta <= 0.0:
		_apply_locomotion(aiming, 0.0)
		return
	var position_now := global_position
	var velocity := Vector3.ZERO
	if _has_last:
		velocity = (position_now - _last_position) / delta
	_last_position = position_now
	_has_last = true
	velocity.y = 0.0
	if velocity.length() > 14.0: velocity = Vector3.ZERO  # teleport (spawn/respawn)
	var local := global_basis.inverse() * velocity
	var blend := 1.0 - exp(-12.0 * delta)
	_local_velocity = _local_velocity.lerp(Vector2(local.x, local.z), blend)
	ground_speed = _local_velocity.length()
	_apply_locomotion(aiming, delta)


func _apply_locomotion(aiming: bool, delta: float) -> void:
	if dead: return
	_action_left = maxf(0.0, _action_left - delta)
	if tree:
		_humanoid_locomotion(aiming, delta)
	elif player:
		_clip_locomotion(aiming)
	elif model:
		# Rigid models (werewolf) bob in step with the distance covered.
		_bob += ground_speed * delta * 2.4
		model.rotation.z = sin(_bob) * 0.06 * clampf(ground_speed, 0.0, 1.0)
		model.rotation.x = -0.06 * clampf(ground_speed / 4.0, 0.0, 1.0)


func _humanoid_locomotion(aiming: bool, delta: float) -> void:
	if _prone_blend > 0.45:
		if _stance:
			_stance.crawl = clampf(ground_speed / 0.85, 0.0, 1.0) if ground_speed > 0.12 else 0.0
		var crawl_state := "Walking_A" if ground_speed > 0.12 else "Idle"
		var crawl_scale := clampf(ground_speed / 0.55, 0.55, 1.4) if ground_speed > 0.12 else 0.5
		_set_loco(crawl_state, crawl_scale)
		# Keep the arms angled slightly forward while prone so hands & flashlight clear the ground.
		_aim_weight = move_toward(_aim_weight, 0.5, delta * 6.0)
		tree.set("parameters/Aim/blend_amount", _aim_weight)
		return
	var strides: Dictionary = STRIDE["witch" if kind == "witch" else "humanoid"]
	var speed := ground_speed
	var state := "Idle"
	var reference := 1.0
	if speed > 0.15:
		# Local -Z is forward. While aiming the body faces the camera, so pick strafe/back clips.
		var forward := -_local_velocity.y
		var side := _local_velocity.x
		if aiming and absf(side) > absf(forward) * 1.2 and speed > 0.9:
			state = "Running_Strafe_Right" if side > 0.0 else "Running_Strafe_Left"
		elif aiming and forward < -0.2 and speed < 2.2:
			state = "Walking_Backwards"
		elif speed < 1.0:
			state = "Walking_A"
		elif speed < 2.5:
			state = "Running_B"
		else:
			state = "Running_A"
		reference = float(strides[state])
	var scale := 1.0 if state == "Idle" else clampf(speed / reference, 0.45, 2.1)
	_set_loco(state, scale)
	_aim_weight = move_toward(_aim_weight, 1.0 if aiming else 0.0, delta * 6.0)
	tree.set("parameters/Aim/blend_amount", _aim_weight)


func _clip_locomotion(aiming: bool) -> void:
	if _action_left > 0.0 and player.is_playing(): return
	var strides: Dictionary = STRIDE.get(kind, {})
	var walk := "walk"
	var run := ""
	match kind:
		"zombie", "vampire": run = "sprint"
		"zombie_thin": run = "run"
		"rabbit":
			walk = "run"
	var clip := "idle"
	if ground_speed > 0.12:
		clip = walk
		if run != "" and ground_speed > float(strides.get(walk, 1.0)) * 1.9:
			clip = run
	if aiming and kind == "zombie_thin": clip = "attack"
	if not player.has_animation(clip): clip = "idle" if player.has_animation("idle") else clip
	if not player.has_animation(clip): return
	if current != clip:
		current = clip
		player.play(clip, 0.2)
	if strides.has(clip):
		var max_scale := 5.6 if kind == "boar" else 2.6
		player.speed_scale = clampf(ground_speed / float(strides[clip]), 0.3, max_scale)
	else:
		player.speed_scale = 1.0


## Back-compat helper for static previews: shows the idle pose.
func animate_state(state: String, _speed: float, _delta: float) -> void:
	if tree:
		_set_loco(state if state in LOCO_CLIPS else "Idle", 1.0)
	elif player and player.has_animation(state):
		current = state
		player.play(state, 0.16)


## Crouch lowers the hips and bends the knees. Prone pitches forward onto the belly facing ahead
## (never sideways on the floor, and keeping the hands and flashlight attached naturally).
func set_stance(crouching: bool, laying: bool, delta: float) -> void:
	if dead or kind not in HUMANOIDS:
		return
	var target_crouch := 1.0 if crouching and not laying else 0.0
	var target_prone := 1.0 if laying else 0.0
	if delta >= 1.0:
		_crouch_blend = target_crouch
		_prone_blend = target_prone
	else:
		var k := 1.0 - exp(-10.0 * delta)
		_crouch_blend = lerpf(_crouch_blend, target_crouch, k)
		_prone_blend = lerpf(_prone_blend, target_prone, k)
	_prone_clip = _prone_blend > 0.45
	if facing:
		# Crouch drops the hips upright; prone pitches forward onto the stomach, never sideways.
		var stand_or_crouch_y := -0.14 * _crouch_blend
		facing.position.y = lerpf(stand_or_crouch_y, 0.25, _prone_blend)
		facing.position.z = 0.52 * _prone_blend
		facing.rotation = Vector3(PI * 0.43 * _prone_blend, PI, 0.0)
	if _stance:
		_stance.crouch = _crouch_blend
		_stance.prone = _prone_blend
		if not _prone_clip:
			_stance.crawl = 0.0


func stance_name() -> String:
	if _prone_clip or _prone_blend > 0.5: return "prone"
	if _crouch_blend > 0.5: return "crouch"
	return "stand"


func set_first_person_hidden(hidden: bool) -> void:
	if first_person_hidden == hidden:
		return
	first_person_hidden = hidden
	if facing:
		facing.visible = not hidden


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D: return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found: return found
	return null


func action(name: String) -> void:
	if dead and name != "death": return
	if name == "death":
		_die()
		return
	if tree and tree.active:
		var mapped: String = {
			"attack": "1H_Melee_Attack_Slice_Diagonal",
			"shoot": "2H_Ranged_Shoot",
			"reload": "2H_Ranged_Reload",
			"hit": "Hit_A",
			"interact": "PickUp",
			"dodge": "Dodge_Forward",
			"heal": "Use_Item",
			"spell": "Spellcast_Shoot",
			"jump": "Jump_Full_Short",
			"flying_kick": "Unarmed_Melee_Attack_Kick",
		}.get(name, name)
		if not player.has_animation(mapped): return
		var layer := "Upper" if name in UPPER_ACTIONS and (ground_speed > 0.4 or name == "hit") else "Full"
		var clip_node := tree.tree_root.get_node(layer + "Clip") as AnimationNodeAnimation
		clip_node.animation = mapped
		tree.set("parameters/%s/request" % layer, AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)
		_action_left = player.get_animation(mapped).length
		return
	if player == null: return
	var mapped := name
	if kind in ["zombie", "vampire"]:
		mapped = {"attack": "attack-melee-right", "hit": "emote-no", "interact": "pick-up"}.get(name, name)
	elif kind == "zombie_thin":
		mapped = {"interact": "idle"}.get(name, name)
	elif kind == "boar":
		mapped = {"hit": "idle"}.get(name, name)
	if not player.has_animation(mapped): return
	current = mapped
	player.speed_scale = 1.0
	player.play(mapped, 0.1)
	_action_left = player.get_animation(mapped).length / maxf(player.speed_scale, 0.1)


func _die() -> void:
	dead = true
	_prone_clip = false
	_crouch_blend = 0.0
	_prone_blend = 0.0
	if _stance:
		_stance.crouch = 0.0
		_stance.prone = 0.0
		_stance.crawl = 0.0
	if facing:
		facing.position = Vector3.ZERO
		facing.rotation = Vector3(0.0, PI, 0.0)
		facing.visible = true
	first_person_hidden = false
	if tree:
		tree.active = false
	if player:
		var clip := ""
		for candidate in ["Death_A", "die", "death"]:
			if player.has_animation(candidate):
				clip = candidate
				break
		if clip != "":
			current = clip
			player.speed_scale = 1.0
			player.play(clip, 0.1)
			return
	if model: model.rotation.z = PI * 0.5


## Restores a respawned survivor to the locomotion tree.
func revive() -> void:
	dead = false
	_action_left = 0.0
	_has_last = false
	ground_speed = 0.0
	_local_velocity = Vector2.ZERO
	_prone_clip = false
	_crouch_blend = 0.0
	_prone_blend = 0.0
	if facing:
		facing.position = Vector3.ZERO
		facing.rotation = Vector3(0.0, PI, 0.0)
		facing.visible = true
	first_person_hidden = false
	if _stance:
		_stance.crouch = 0.0
		_stance.prone = 0.0
		_stance.crawl = 0.0
	if model: model.rotation = Vector3.ZERO
	if tree:
		if player: player.stop()
		tree.active = true
		_loco_state = ""
		_set_loco("Idle", 1.0)


func equip_weapon(weapon_id: String) -> void:
	if weapon_model:
		weapon_model.free()
		weapon_model = null
		weapon_muzzle = null
	var socket := _find_socket(model)
	if socket == null: return
	weapon_model = Node3D.new()
	socket.add_child(weapon_model)
	weapon_model.rotation = Vector3(0, 0, -0.15)
	build_weapon_model(weapon_model, weapon_id)
	weapon_muzzle = Node3D.new()
	weapon_muzzle.name = "Muzzle"
	weapon_muzzle.position = Vector3(0, 0.13, -0.85 if weapon_id in ["rifle", "hunting_rifle", "shotgun"] else -0.48)
	weapon_model.add_child(weapon_muzzle)


func attach_flashlight(light: SpotLight3D) -> void:
	_flashlight_light = light
	flashlight_model = Node3D.new()
	flashlight_model.name = "Flashlight"
	_flashlight_lens = build_flashlight_mesh(flashlight_model, false)
	flashlight_model.add_child(light)
	light.position = Vector3(0, 0, -0.22)
	var hand := _find_hand_socket(model, "l")
	var parent_node: Node3D = hand if hand else facing
	parent_node.add_child(flashlight_model)
	# In KayKit handslot_l, local +Y points forward out of the fist; rotate +90° around X so
	# the flashlight head (-Z) aligns with +Y and swings naturally with every arm/hand motion.
	if hand:
		flashlight_model.position = Vector3(0.0, 0.02, 0.0)
		flashlight_model.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	else:
		flashlight_model.position = Vector3(-0.35, 0.55, 0.1)
		flashlight_model.rotation = Vector3.ZERO
	set_flashlight(false)


func set_flashlight(enabled: bool) -> void:
	if flashlight_model == null: return
	var hand := _find_hand_socket(model, "l")
	if hand and flashlight_model.get_parent() != hand:
		flashlight_model.reparent(hand, false)
		flashlight_model.position = Vector3(0.0, 0.02, 0.0)
		flashlight_model.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	if _flashlight_lens:
		_flashlight_lens.albedo_color = Color("ffe6a6") if enabled else Color("364044")
		_flashlight_lens.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if enabled else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	if _flashlight_light:
		_flashlight_light.visible = enabled


static func build_flashlight_mesh(root: Node3D, lit: bool) -> StandardMaterial3D:
	var body := MeshTools.material(Color("283033"), 0.42, 0.65)
	var grip := MeshTools.material(Color("151a1c"), 0.9)
	var lens := MeshTools.material(Color("ffe6a6") if lit else Color("364044"), 0.2, 0.35)
	lens.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if lit else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	var barrel := MeshTools.cylinder(root, 0.036, 0.22, Vector3(0, 0, -0.02), body, 12)
	barrel.rotation.x = PI * 0.5
	var head := MeshTools.cylinder(root, 0.058, 0.08, Vector3(0, 0, -0.15), body, 12)
	head.rotation.x = PI * 0.5
	var glass := MeshTools.cylinder(root, 0.048, 0.008, Vector3(0, 0, -0.192), lens, 12)
	glass.rotation.x = PI * 0.5
	MeshTools.box(root, Vector3(0.02, 0.015, 0.055), Vector3(0, 0.038, -0.02), grip)
	return lens


## Procedural weapon meshes shared by the hand socket and the pickups on the ground.
static func build_weapon_model(root: Node3D, weapon_id: String) -> void:
	var metal := MeshTools.material(Color("31393c"), 0.24, 0.72)
	var wood := MeshTools.material(Color("66462c"), 0.75)
	var blade := MeshTools.material(Color("b8c4c2"), 0.2, 0.82)
	match weapon_id:
		"knife":
			MeshTools.box(root, Vector3(0.035, 0.32, 0.08), Vector3(0, 0.16, 0), blade)
			MeshTools.box(root, Vector3(0.065, 0.14, 0.07), Vector3(0, -0.07, 0), wood)
		"machete":
			MeshTools.box(root, Vector3(0.03, 0.55, 0.11), Vector3(0, 0.3, 0), blade)
			MeshTools.box(root, Vector3(0.06, 0.16, 0.07), Vector3(0, -0.07, 0), wood)
		"axe":
			MeshTools.box(root, Vector3(0.05, 0.62, 0.05), Vector3(0, 0.22, 0), wood)
			MeshTools.box(root, Vector3(0.04, 0.16, 0.22), Vector3(0, 0.48, -0.08), blade)
			MeshTools.box(root, Vector3(0.045, 0.08, 0.08), Vector3(0, 0.48, 0.06), metal)
		"bat":
			var bat := MeshTools.cylinder(root, 0.05, 0.75, Vector3(0, 0.3, 0), wood, 10)
			bat.scale = Vector3(1.0, 1.0, 1.0)
			for i in 6:  # nails sticking out of the head
				var nail := MeshTools.box(root, Vector3(0.012, 0.012, 0.12), Vector3(0, 0.5 + (i % 3) * 0.07, 0), metal)
				nail.rotation.y = i * 1.05
		"pistol":
			MeshTools.box(root, Vector3(0.09, 0.14, 0.32), Vector3(0, 0.08, -0.12), metal)
			MeshTools.box(root, Vector3(0.08, 0.20, 0.10), Vector3(0, -0.06, 0.02), wood)
		"revolver":
			var barrel := MeshTools.cylinder(root, 0.025, 0.26, Vector3(0, 0.1, -0.2), metal, 10)
			barrel.rotation.x = PI * 0.5
			var drum := MeshTools.cylinder(root, 0.055, 0.09, Vector3(0, 0.08, -0.04), metal, 8)
			drum.rotation.x = PI * 0.5
			MeshTools.box(root, Vector3(0.08, 0.20, 0.10), Vector3(0, -0.06, 0.04), wood)
		"smg":
			MeshTools.box(root, Vector3(0.09, 0.15, 0.45), Vector3(0, 0.08, -0.18), metal)
			MeshTools.box(root, Vector3(0.06, 0.24, 0.07), Vector3(0, -0.08, -0.14), metal)
			MeshTools.box(root, Vector3(0.07, 0.16, 0.08), Vector3(0, -0.05, 0.04), metal)
		"shotgun":
			MeshTools.box(root, Vector3(0.11, 0.15, 0.6), Vector3(0, 0.08, -0.25), wood)
			for side in [-0.03, 0.03]:
				var tube := MeshTools.cylinder(root, 0.026, 0.7, Vector3(side, 0.15, -0.62), metal, 8)
				tube.rotation.x = PI * 0.5
		"rifle", "hunting_rifle":
			var length := 0.82 if weapon_id == "hunting_rifle" else 0.7
			MeshTools.box(root, Vector3(0.11, 0.15, 0.65), Vector3(0, 0.08, -0.27), wood)
			var rifle_barrel := MeshTools.cylinder(root, 0.024, length, Vector3(0, 0.13, -0.6 - (length - 0.7) * 0.5), metal, 10)
			rifle_barrel.rotation.x = PI * 0.5
			if weapon_id == "hunting_rifle":
				var scope := MeshTools.cylinder(root, 0.035, 0.3, Vector3(0, 0.22, -0.3), metal, 10)
				scope.rotation.x = PI * 0.5


func _find_socket(node: Node) -> Node3D:
	return _find_hand_socket(node, "r")


func _find_hand_socket(node: Node, side: String) -> Node3D:
	var names := ["handslot." + side, "handslot_" + side, "hand." + side, "hand_" + side]
	if node is Node3D and node.name.to_lower() in names: return node
	for child in node.get_children():
		var found := _find_hand_socket(child, side)
		if found: return found
	return null


func is_playing_action() -> bool:
	return _action_left > 0.0


## Applied after the animation tree so a crouch can bend the knees and prone can look ahead
## and crawl naturally without scaling the mesh or lying sideways.
class StanceModifier extends SkeletonModifier3D:
	var crouch := 0.0
	var prone := 0.0
	var crawl := 0.0
	var _upper: Array[int] = []
	var _lower: Array[int] = []
	var _foot: Array[int] = []
	var _spine: Array[int] = []
	var _head := -1
	var _phase := 0.0
	var _holding := false

	func setup(skeleton: Skeleton3D) -> void:
		for i in skeleton.get_bone_count():
			var bone := skeleton.get_bone_name(i).to_lower()
			if bone.begins_with("ik") or bone.begins_with("control") or "kneeik" in bone or "heel" in bone or "elbow" in bone:
				continue
			if bone.begins_with("upperleg"): _upper.append(i)
			elif bone.begins_with("lowerleg"): _lower.append(i)
			elif bone.begins_with("foot"): _foot.append(i)
			elif bone == "spine" or bone == "chest": _spine.append(i)
			elif bone == "head": _head = i

	func _process_modification() -> void:
		var skeleton := get_skeleton()
		if skeleton == null: return
		if crouch < 0.02 and prone < 0.02 and crawl < 0.02:
			if _holding:
				_clear(skeleton)
				_holding = false
			return
		_holding = true
		_phase += 0.16
		for i in _upper.size():
			var extra := sin(_phase + float(i) * PI) * 0.35 * crawl
			_bend(skeleton, _upper[i], 1.45 * crouch + extra)
		for i in _lower.size():
			var extra := sin(_phase + float(i) * PI + 0.8) * 0.25 * crawl
			_bend(skeleton, _lower[i], -1.55 * crouch + extra)
		for i in _foot.size():
			_bend(skeleton, _foot[i], 0.65 * crouch - 0.55 * prone)
		for i in _spine.size():
			_bend(skeleton, _spine[i], 0.22 * crouch - 0.12 * prone)
		if _head >= 0:
			_bend(skeleton, _head, -1.08 * prone)

	func _clear(skeleton: Skeleton3D) -> void:
		for idx in _upper:
			skeleton.set_bone_global_pose_override(idx, Transform3D(), 0.0, false)
		for idx in _lower:
			skeleton.set_bone_global_pose_override(idx, Transform3D(), 0.0, false)
		for idx in _foot:
			skeleton.set_bone_global_pose_override(idx, Transform3D(), 0.0, false)
		for idx in _spine:
			skeleton.set_bone_global_pose_override(idx, Transform3D(), 0.0, false)
		if _head >= 0:
			skeleton.set_bone_global_pose_override(_head, Transform3D(), 0.0, false)

	func _bend(skeleton: Skeleton3D, idx: int, angle: float) -> void:
		if absf(angle) < 0.001:
			skeleton.set_bone_global_pose_override(idx, Transform3D(), 0.0, false)
			return
		# Read the animated pose without the override. Reusing the override compounds
		# the bend every frame and the crouched body spins.
		var pose := skeleton.get_bone_global_pose_no_override(idx)
		pose.basis = pose.basis * Basis(Quaternion(Vector3.RIGHT, angle))
		skeleton.set_bone_global_pose_override(idx, pose, 1.0, true)
