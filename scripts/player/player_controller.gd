class_name SurvivorController
extends CharacterBody3D

signal command(player_id: String, action: String, payload: Dictionary)
signal moved(player_id: String, position: Vector3, yaw: float, speed: float)

var player_id := ""
var character := "male"
var is_local := false
var is_authority := false
var session: GameSession
var world: ForestWorld
var visual: CharacterVisual
var pivot: Node3D
var spring: SpringArm3D
var camera: Camera3D
var fps_view: FirstPersonView
var flashlight: SpotLight3D
var flashlight_beam: MeshInstance3D
var flashlight_beam_mat: ShaderMaterial
var volumetric_beam_enabled := true
var flashlight_enabled := false
var aim_offset := Vector2.ZERO
var equipped := "knife"
var remote_input: Dictionary = {}
var network_target := Vector3.ZERO
var network_yaw := 0.0
var has_network_target := false
var has_network_yaw := false
var sensitivity := 0.0022
var pad_sensitivity := 2.2
var fov := 68.0
var camera_smoothing := 12.0
var reduce_shake := false
var touch_move := Vector2.ZERO
var touch_look := Vector2.ZERO
var touch_buttons: Dictionary = {}
## Touch camera: radians per swipe pixel multiplier (settings "touch_look").
var touch_sensitivity := 1.0
var touch_mode := false
var aim_assist := true
const WEAPON_ORDER := ["knife", "machete", "bat", "axe", "pistol", "revolver", "smg", "shotgun", "rifle", "hunting_rifle"]
## Number keys / slots pick the best owned weapon of each group; pressing again cycles inside it.
const SLOT_GROUPS := [["axe", "machete", "bat", "knife"], ["smg", "revolver", "pistol"], ["shotgun"], ["hunting_rifle", "rifle"]]
const TOUCH_YAW_PER_PIXEL := 0.0062
const TOUCH_PITCH_PER_PIXEL := 0.0046
var yaw := 0.0
var pitch := -0.18
var dodge_left := 0.0
var dodge_cooldown := 0.0
var crouched := false
var prone := false
var aiming := false
const STEP_UP := 0.5
const JUMP_VELOCITY := 8.2
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.15
## Vertical clearance while lying down. The collider itself is a capsule along the facing.
const PRONE_HEIGHT := 0.44
const PRONE_LENGTH := 1.05
const BODY_RADIUS := 0.34
const PRONE_RADIUS := 0.22
## Snap stays shorter than the body so move_and_slide cannot pull a stance through the floor.
const STAND_SNAP := 0.28
const CROUCH_SNAP := 0.18
const PRONE_SNAP := 0.08
## Small downward bias. A large one, plus a long snap, embeds the capsule in one-sided terrain.
const FLOOR_STICK := -0.2
## Camera may sit this far from the body. Farther aim origins are ignored.
const CAMERA_AIM_REACH := 7.0
var _collider: CollisionShape3D
var _coyote := 0.0
var _crouch_hold := 0.0
var _kick_left := 0.0
var _just_remote: Array = []
var _pending_just: Array = []
var _auto_next_msec := 0
var _last_input: Dictionary = {"move": Vector2.ZERO, "held": {}, "just": []}


func setup(id: String, model: String, local: bool, authority: bool, game: GameSession, terrain: ForestWorld) -> void:
	player_id = id
	character = model
	is_local = local
	is_authority = authority
	session = game
	world = terrain
	collision_layer = 2
	# Collide with static world (1) and vehicles (16); never allow players, monsters or fauna to pin a survivor in a corner.
	collision_mask = 1 | 16
	motion_mode = MOTION_MODE_GROUNDED
	up_direction = Vector3.UP
	floor_stop_on_slope = true
	floor_block_on_wall = false
	wall_min_slide_angle = deg_to_rad(5.0)
	floor_constant_speed = true
	floor_max_angle = deg_to_rad(48)
	safe_margin = 0.006
	_collider = CollisionShape3D.new()
	add_child(_collider)
	_apply_capsule()
	visual = CharacterVisual.new()
	add_child(visual)
	visual.build(character)
	flashlight = SpotLight3D.new()
	flashlight.spot_range = 28.0
	flashlight.spot_angle = 40.0
	flashlight.spot_attenuation = 1.25
	flashlight.light_color = Color("ffe6b8")
	flashlight.light_energy = 3.2
	flashlight.shadow_enabled = false
	_build_flashlight_beam()
	visual.attach_flashlight(flashlight)
	set_flashlight(false)
	if is_local:
		_build_camera()


## Technique 13 (approximation): soft Fresnel-faded additive dust/mist cone attached to SpotLight3D.
func _build_flashlight_beam() -> void:
	flashlight_beam = MeshInstance3D.new()
	flashlight_beam.name = "FlashlightBeam"
	var cone := CylinderMesh.new()
	cone.top_radius = 0.07
	cone.bottom_radius = 2.15
	cone.height = 11.0
	cone.radial_segments = 14
	cone.rings = 1
	cone.cap_top = false
	cone.cap_bottom = false
	flashlight_beam.mesh = cone
	flashlight_beam_mat = ShaderMaterial.new()
	flashlight_beam_mat.shader = load("res://assets/shaders/flashlight_beam.gdshader")
	flashlight_beam_mat.set_shader_parameter("beam_color", Color("ffe4a8"))
	flashlight_beam_mat.set_shader_parameter("intensity", 0.22)
	flashlight_beam.material_override = flashlight_beam_mat
	flashlight_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Cylinder +Y points to top_radius (narrow tip) and -Y to bottom_radius (wide far end).
	# Rotate -90° on X so narrow tip sits at lens (z=0) and wide cone extends forward along -Z!
	flashlight_beam.rotation.x = -PI * 0.5
	flashlight_beam.position = Vector3(0.0, 0.0, -5.65)
	flashlight.add_child(flashlight_beam)


func update_flashlight_atmosphere(daylight: float, fog_density: float, quality: String) -> void:
	if flashlight:
		flashlight.shadow_enabled = quality == "high" and is_local and flashlight_enabled
	if flashlight_beam and flashlight_beam_mat:
		var fps_active := is_local and aiming and fps_view != null and fps_view.visible
		flashlight_beam.visible = flashlight_enabled and volumetric_beam_enabled and not fps_active
		var darkness := 1.0 - clampf(daylight, 0.0, 1.0)
		var mist := clampf(fog_density * 22.0, 0.0, 1.0)
		var intensity := clampf(0.06 + darkness * 0.17 + mist * 0.14, 0.05, 0.34)
		flashlight_beam_mat.set_shader_parameter("intensity", intensity)


func _build_camera() -> void:
	pivot = Node3D.new()
	pivot.position = Vector3(0, 1.5, 0)
	add_child(pivot)
	spring = SpringArm3D.new()
	spring.spring_length = 4.4
	spring.margin = 0.18
	spring.collision_mask = 1
	var shape := SphereShape3D.new()
	shape.radius = 0.2
	spring.shape = shape
	pivot.add_child(spring)
	camera = Camera3D.new()
	camera.fov = fov
	camera.near = 0.1
	camera.far = 650
	spring.add_child(camera)
	fps_view = FirstPersonView.new()
	camera.add_child(fps_view)
	fps_view.setup(character)
	fps_view.equip_weapon(equipped)
	fps_view.set_flashlight(flashlight_enabled)
	camera.current = true


func _input(event: InputEvent) -> void:
	if not is_local or not event is InputEventMouseMotion:
		return
	if touch_mode and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not touch_mode:
		return
	apply_mouse_motion(event.relative)


func apply_mouse_motion(motion: Vector2) -> void:
	var scale := 0.72 if aiming else 1.0
	yaw -= motion.x * sensitivity * scale
	pitch = clampf(pitch - motion.y * sensitivity * scale, -1.1, 1.15)
	aim_offset = Vector2.ZERO


func aim_screen_point() -> Vector2:
	return get_viewport().get_visible_rect().size * 0.5 + aim_offset


func _physics_process(delta: float) -> void:
	if session == null or not session.players.has(player_id):
		return
	var state: PlayerState = session.players[player_id]
	if not is_authority and not is_local:
		if has_network_target:
			if global_position.distance_to(network_target) > 6.0:
				global_position = network_target
			else:
				global_position = global_position.lerp(network_target, 1.0 - exp(-18.0 * delta))
		if has_network_yaw:
			visual.rotation.y = lerp_angle(visual.rotation.y, network_yaw, 1.0 - exp(-16.0 * delta))
		visual.set_stance(crouched, prone, delta)
		visual.locomotion(aiming, delta)
		_orient_flashlight()
		return
	if state.state != "alive" or not state.connected:
		velocity = Vector3.ZERO
		if aiming:
			aiming = false
			_sync_aim_view(delta)
		return
	# Facing lives on the visual. A tilted body makes floor snap and the capsule orbit.
	if rotation.length_squared() > 0.000001:
		rotation = Vector3.ZERO
	var input := _read_input(delta)
	_last_input = input
	if is_local and not is_authority:
		for act in input["just"]:
			if act in ["jump", "dodge", "crouch"] and act not in _pending_just and _pending_just.size() < 8:
				_pending_just.append(act)
	aiming = bool(input["held"].get("aim", false))
	if is_local and touch_look != Vector2.ZERO:
		# Swipe-to-look works regardless of mouse mode (Android never captures the mouse).
		var scale := touch_sensitivity * (0.55 if aiming else 1.0)
		yaw -= touch_look.x * TOUCH_YAW_PER_PIXEL * scale
		pitch = clampf(pitch - touch_look.y * TOUCH_PITCH_PER_PIXEL * scale, -1.1, 1.15)
		aim_offset = Vector2.ZERO
		touch_look = Vector2.ZERO
	var direction := Vector3(input["move"].x, 0, input["move"].y)
	direction = Basis(Vector3.UP, yaw) * direction
	if direction.length_squared() > 1.0: direction = direction.normalized()
	_update_posture(input, delta)
	dodge_cooldown = maxf(0.0, dodge_cooldown - delta)
	if input["just"].has("dodge") and dodge_cooldown <= 0.0 and state.stamina >= 25.0:
		dodge_left = 0.32
		dodge_cooldown = 0.75
		state.stamina -= 25.0
		visual.action("dodge")
	dodge_left = maxf(0.0, dodge_left - delta)
	var sprinting: bool = (bool(input["held"].get("sprint", false)) or input["move"].length() > 0.93) and direction.length() > 0.2 and not aiming and not crouched and state.stamina > 0.0
	var speed := 5.5 if sprinting else (0.85 if prone else (1.8 if crouched else (2.5 if aiming else 3.4)))
	if dodge_left > 0.0:
		if direction.length_squared() < 0.01: direction = -global_basis.z
		direction = direction.normalized()
		speed = 8.5
	if _kick_left > 0.0:
		_kick_left = maxf(0.0, _kick_left - delta)
		var boost := -visual.global_basis.z
		boost.y = 0.0
		if boost.length() > 0.1:
			direction = boost.normalized()
			speed = maxf(speed, 7.5)
	if sprinting: state.stamina = maxf(0.0, state.stamina - delta * 18.0)
	elif dodge_left <= 0.0: state.stamina = minf(100.0, state.stamina + delta * 14.0)
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	velocity.y -= 22.0 * delta
	if is_on_floor():
		_coyote = 0.12
		if velocity.y < 0.0: velocity.y = FLOOR_STICK
	else:
		_coyote = maxf(0.0, _coyote - delta)
	_try_jump(input)
	_sync_collider_pose()
	if not prone:
		_try_step(Vector3(velocity.x, 0.0, velocity.z))
	move_and_slide()
	_settle_feet()
	_recover_from_terrain()
	if is_local and not is_authority and has_network_target:
		# Smoothly reconcile local client prediction with authoritative host position without jarring jitter.
		var err := global_position.distance_to(network_target)
		if err > 3.5:
			global_position = network_target
			velocity = Vector3.ZERO
		elif err > 0.10:
			global_position = global_position.lerp(network_target, 1.0 - exp(-10.0 * delta))
	if direction.length_squared() > 0.01:
		var target_yaw := yaw if aiming else atan2(-direction.x, -direction.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, 1.0 - exp(-12.0 * delta))
	elif aiming:
		visual.rotation.y = lerp_angle(visual.rotation.y, yaw, 1.0 - exp(-12.0 * delta))
	_sync_collider_pose()
	if prone and _capsule_embedded():
		_unstick_from_walls()
	visual.set_stance(crouched, prone, delta)
	visual.locomotion(aiming, delta)
	_sync_aim_view(delta)
	_orient_flashlight()
	_handle_commands(input)
	moved.emit(player_id, global_position, visual.rotation.y, direction.length())


func _sync_aim_view(delta: float) -> void:
	var fps_active := is_local and aiming
	var cam_y := 0.38 if prone else (0.98 if crouched else 1.52)
	if visual:
		visual.set_first_person_hidden(fps_active)
	if fps_view:
		fps_view.visible = fps_active
		if fps_active:
			fps_view.update_motion(Vector2(velocity.x, velocity.z).length(), delta)
	if pivot:
		pivot.rotation = Vector3(pitch, yaw, 0)
		if fps_active:
			aim_offset = Vector2.ZERO
			pivot.position.x = 0.0
			pivot.position.y = lerpf(pivot.position.y, cam_y, 1.0 - exp(-16.0 * delta))
			spring.spring_length = 0.0
			camera.position.z = -0.22
			camera.near = 0.03
			camera.fov = lerpf(camera.fov, fov - 10.0, 1.0 - exp(-12.0 * delta))
		else:
			pivot.position.x = lerpf(pivot.position.x, 0.0, 1.0 - exp(-12.0 * delta))
			pivot.position.y = lerpf(pivot.position.y, cam_y, 1.0 - exp(-8.0 * delta))
			spring.spring_length = lerpf(spring.spring_length, 4.4, 1.0 - exp(-camera_smoothing * delta))
			camera.position.z = lerpf(camera.position.z, 0.0, 1.0 - exp(-16.0 * delta))
			camera.near = 0.1
			camera.fov = lerpf(camera.fov, fov, 1.0 - exp(-10.0 * delta))


func trigger_fps_action(action_name: String) -> void:
	if fps_view:
		fps_view.trigger_action(action_name)


func _read_input(delta: float) -> Dictionary:
	if not is_local and is_authority:
		var held: Dictionary = remote_input.get("held", {})
		var just: Array = remote_input.get("just", []).duplicate()
		remote_input["just"] = []
		if remote_input.has("yaw"):
			yaw = float(remote_input["yaw"])
		if remote_input.has("pitch"):
			pitch = clampf(float(remote_input["pitch"]), -1.1, 1.15)
		var out := {"move": remote_input.get("move", Vector2.ZERO), "look": Vector2.ZERO, "held": held, "just": just}
		if remote_input.has("posture"):
			out["posture"] = str(remote_input["posture"])
		return out
	var held: Dictionary = {}
	var just: Array = []
	for action in InputBindings.ACTIONS:
		if action in ["inventory", "pause"]: continue
		held[action] = Input.is_action_pressed(action) or bool(touch_buttons.get(action, false))
		if Input.is_action_just_pressed(action) or bool(touch_buttons.get("just_" + action, false)):
			just.append(action)
			touch_buttons["just_" + action] = false
	var move := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if touch_move.length() > 0.08: move = touch_move.limit_length()
	var pad_look := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	if pad_look.length() > 0.18:
		yaw -= pad_look.x * pad_sensitivity * delta
		pitch = clampf(pitch - pad_look.y * pad_sensitivity * delta, -1.1, 1.15)
	return {"move": move, "look": pad_look, "held": held, "just": just}


func _handle_commands(input: Dictionary) -> void:
	if not is_local:
		return
	var actions: Array = input["just"].duplicate()
	# Automatic weapons keep firing while the trigger is held, paced by the weapon cooldown.
	if "attack" not in actions and bool(input["held"].get("attack", false)) and _weapon_info().get("automatic", false) and Time.get_ticks_msec() >= _auto_next_msec:
		actions.append("attack")
	for action in actions:
		match action:
			"attack":
				_auto_next_msec = Time.get_ticks_msec() + int(float(_weapon_info().get("cooldown", 0.3)) * 1000.0)
				var eye := 0.32 if prone else (0.85 if crouched else 1.45)
				var origin := global_position + Vector3.UP * eye
				var direction := -global_basis.z
				if camera:
					var reticle := aim_screen_point()
					origin = camera.project_ray_origin(reticle)
					direction = camera.project_ray_normal(reticle)
				if touch_mode and aim_assist:
					direction = _assisted_direction(origin, direction)
				# Face the shot so the character never attacks with its back turned.
				visual.rotation.y = atan2(-direction.x, -direction.z)
				var flying_kick := not is_on_floor() and str(_weapon_info().get("kind", "melee")) != "firearm"
				if flying_kick:
					_kick_left = 0.28
					origin = global_position + Vector3.UP * 0.85
				command.emit(player_id, "attack", {"weapon": equipped, "origin": origin, "direction": direction, "flying_kick": flying_kick})
			"reload": command.emit(player_id, "reload", {"weapon": equipped})
			"interact": command.emit(player_id, "interact", {})
			"flashlight":
				set_flashlight(not flashlight_enabled)
				command.emit(player_id, "flashlight_toggled", {"enabled": flashlight_enabled})
			"slot_1": _equip_slot(0)
			"slot_2": _equip_slot(1)
			"slot_3": _equip_slot(2)
			"slot_4": _equip_slot(3)
			"weapon_next":
				var previous := equipped
				equip(next_weapon())
				if equipped != previous: command.emit(player_id, "weapon_switched", {"weapon": equipped})
			"ping": command.emit(player_id, "ping", {"position": global_position})
			"heal": command.emit(player_id, "heal", {})


func _weapon_info() -> Dictionary:
	if session == null: return {}
	return session.weapons.get(equipped, {})


func _equip_slot(index: int) -> void:
	var group: Array = SLOT_GROUPS[index]
	var owned: Array = group
	if session and session.players.has(player_id):
		var inventory: InventoryModel = session.players[player_id].inventory
		owned = group.filter(func(id: String): return inventory.count_item(id) > 0)
	if owned.is_empty(): return
	var at := owned.find(equipped)
	var choice: String = owned[0] if at < 0 else owned[(at + 1) % owned.size()]
	if choice != equipped:
		equip(choice)
		command.emit(player_id, "weapon_switched", {"weapon": equipped})


func next_weapon() -> String:
	if session == null or not session.players.has(player_id): return equipped
	var inventory: InventoryModel = session.players[player_id].inventory
	var start := WEAPON_ORDER.find(equipped)
	for step in range(1, WEAPON_ORDER.size() + 1):
		var candidate: String = WEAPON_ORDER[(start + step) % WEAPON_ORDER.size()]
		if inventory.count_item(candidate) > 0: return candidate
	return equipped


## Light touch aim assist: bends the shot toward the closest living enemy inside a narrow cone.
func _assisted_direction(origin: Vector3, direction: Vector3) -> Vector3:
	var melee: bool = session != null and str(session.weapons.get(equipped, {}).get("kind", "melee")) == "melee"
	var max_angle := deg_to_rad(32.0 if melee else 9.0)
	var max_range := 4.5 if melee else 48.0
	var best := direction
	var best_angle := max_angle
	for node in get_tree().get_nodes_in_group("enemies"):
		if not node is EnemyActor or node.state == "dead": continue
		var target: Vector3 = node.global_position + Vector3.UP * 1.1
		if global_position.distance_to(node.global_position) > max_range: continue
		var to_target := (target - origin).normalized()
		var angle := direction.angle_to(to_target)
		if angle < best_angle:
			best_angle = angle
			best = to_target
	return best


func equip(weapon_id: String) -> void:
	equipped = weapon_id
	visual.equip_weapon(weapon_id)
	if fps_view:
		fps_view.equip_weapon(weapon_id)


func set_flashlight(enabled: bool) -> void:
	flashlight_enabled = enabled
	flashlight.visible = enabled
	visual.set_flashlight(enabled)
	if fps_view:
		fps_view.set_flashlight(enabled)
	_orient_flashlight()


func _orient_flashlight() -> void:
	if flashlight == null or visual == null or visual.flashlight_model == null:
		return
	var fps_active := is_local and aiming and fps_view != null and fps_view.visible
	if fps_active and fps_view.flashlight_socket != null:
		if flashlight.get_parent() != fps_view.flashlight_socket:
			flashlight.reparent(fps_view.flashlight_socket, false)
		flashlight.position = Vector3.ZERO
		flashlight.rotation = Vector3.ZERO
		flashlight.visible = flashlight_enabled
		if flashlight_beam: flashlight_beam.visible = false
		return
	if flashlight.get_parent() != visual.flashlight_model:
		flashlight.reparent(visual.flashlight_model, false)
	flashlight.position = Vector3(0, 0, -0.22)
	flashlight.visible = flashlight_enabled
	if flashlight_beam:
		flashlight_beam.visible = flashlight_enabled and volumetric_beam_enabled
	if not flashlight_enabled:
		flashlight.rotation = Vector3.ZERO
		return
	# Keep the flashlight mesh naturally gripped in handslot_l; only steer the SpotLight3D beam
	# gently toward the camera/facing forward view so illumination stays useful while arms swing.
	var target := global_position - visual.global_basis.z * 24.0 + Vector3.UP * 1.15
	if camera:
		target = flashlight.global_position - camera.global_basis.z * 24.0
	if flashlight.is_inside_tree() and target.distance_squared_to(flashlight.global_position) > 0.01:
		flashlight.look_at(target, Vector3.UP)


func muzzle_position() -> Vector3:
	if is_local and aiming and fps_view and fps_view.visible:
		return fps_view.muzzle_world_position()
	if visual.weapon_muzzle:
		return visual.weapon_muzzle.global_position
	return global_position + Vector3.UP * (0.32 if prone else (0.85 if crouched else 1.4)) - visual.global_basis.z * 0.55


func set_remote_input(value: Dictionary) -> void:
	var move: Variant = value.get("move", [0, 0])
	if move is Array and move.size() == 2:
		remote_input["move"] = Vector2(clampf(float(move[0]), -1, 1), clampf(float(move[1]), -1, 1))
	if value.has("yaw") and is_finite(float(value["yaw"])):
		remote_input["yaw"] = float(value["yaw"])
	if value.has("pitch") and is_finite(float(value["pitch"])):
		remote_input["pitch"] = clampf(float(value["pitch"]), -1.1, 1.15)
	var held: Variant = value.get("held", {})
	remote_input["held"] = held if held is Dictionary else {}
	if value.has("posture"):
		var posture := str(value["posture"])
		if posture in ["stand", "crouch", "prone"]:
			remote_input["posture"] = posture
	var just: Variant = value.get("just", [])
	if just is Array:
		var queued: Array = remote_input.get("just", [])
		for a in just:
			if a in InputBindings.ACTIONS and a not in queued and queued.size() < 8:
				queued.append(a)
		remote_input["just"] = queued


func apply_snapshot(data: Dictionary) -> void:
	var p: Variant = data.get("position", [0, 0, 0])
	if p is Array and p.size() == 3:
		network_target = Vector3(float(p[0]), float(p[1]), float(p[2]))
		has_network_target = true
	if is_local and not is_authority:
		# Local client owns its immediate facing, aim mode, flashlight, and weapon view;
		# position is smoothly reconciled in _physics_process to eliminate jitter.
		return
	if data.has("yaw"):
		network_yaw = float(data.get("yaw", visual.rotation.y))
		has_network_yaw = true
	aiming = bool(data.get("aiming", false))
	if data.has("flashlight"):
		set_flashlight(bool(data.get("flashlight", false)))
	if data.has("posture"):
		var posture := str(data.get("posture", "stand"))
		var next_prone := posture == "prone"
		var next_crouched := posture != "stand"
		if next_prone != prone or next_crouched != crouched:
			prone = next_prone
			crouched = next_crouched
			_apply_capsule()


func posture_name() -> String:
	if prone: return "prone"
	if crouched: return "crouch"
	return "stand"


func body_height() -> float:
	if _collider == null or _collider.shape == null: return 0.0
	if _collider.shape is CapsuleShape3D:
		var capsule := _collider.shape as CapsuleShape3D
		if prone:
			return capsule.radius * 2.0
		return capsule.height
	return 0.0


func _apply_capsule() -> void:
	var height := STAND_HEIGHT
	var radius := BODY_RADIUS
	if prone:
		height = PRONE_LENGTH
		radius = PRONE_RADIUS
	elif crouched:
		height = CROUCH_HEIGHT
	height = maxf(height, radius * 2.0 + 0.02)
	var shape := _collider.shape as CapsuleShape3D
	if shape == null:
		shape = CapsuleShape3D.new()
		_collider.shape = shape
	shape.radius = radius
	shape.height = height
	_sync_collider_pose()
	_apply_floor_policy()
	_lift_if_embedded()


## Feet stay at the body origin. Prone lays the capsule along the facing, still resting on its side.
func _sync_collider_pose() -> void:
	if _collider == null or not _collider.shape is CapsuleShape3D:
		return
	var shape := _collider.shape as CapsuleShape3D
	if prone:
		var facing := visual.rotation.y if visual else 0.0
		var basis := Basis(Vector3.UP, facing) * Basis(Vector3.RIGHT, -PI * 0.5)
		_collider.transform = Transform3D(basis, Vector3(0, shape.radius, 0))
	else:
		_collider.rotation = Vector3.ZERO
		_collider.position = Vector3(0, shape.height * 0.5, 0)


func _apply_floor_policy() -> void:
	var snap := STAND_SNAP
	if prone:
		snap = PRONE_SNAP
	elif crouched:
		snap = CROUCH_SNAP
	var height := maxf(body_height(), 0.2)
	floor_snap_length = minf(snap, height * 0.5)


func _update_posture(input: Dictionary, delta: float) -> void:
	if not is_local and is_authority and input.has("posture"):
		var desired := str(input["posture"])
		if desired != posture_name():
			_set_posture(desired)
		return
	if input["just"].has("crouch"):
		if prone:
			_set_posture("stand")
		elif crouched:
			_set_posture("prone")
		else:
			_set_posture("crouch")
	if bool(input["held"].get("crouch", false)) and not prone:
		_crouch_hold += delta
		if _crouch_hold >= 0.45 and crouched:
			_set_posture("prone")
	else:
		_crouch_hold = 0.0


func _set_posture(next: String) -> void:
	var height := STAND_HEIGHT
	var radius := BODY_RADIUS
	if next == "prone":
		height = PRONE_HEIGHT
		radius = PRONE_RADIUS
	elif next == "crouch":
		height = CROUCH_HEIGHT
	if height > body_height() + 0.02 and not _space_for(height, radius):
		if not _unstick_from_walls() or not _space_for(height, radius):
			return
	prone = next == "prone"
	crouched = next != "stand"
	_apply_capsule()
	if prone and _capsule_embedded():
		_unstick_from_walls()


func _space_for(height: float, radius: float) -> bool:
	var space := get_world_3d().direct_space_state
	if space == null: return true
	var capsule := CapsuleShape3D.new()
	capsule.radius = radius * 0.92
	capsule.height = maxf(height - 0.05, capsule.radius * 2.0 + 0.02)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = capsule
	params.transform = Transform3D(Basis.IDENTITY, global_position + Vector3(0, capsule.height * 0.5 + 0.03, 0))
	params.collision_mask = collision_mask
	params.exclude = [get_rid()]
	return space.intersect_shape(params, 1).is_empty()


func _try_jump(input: Dictionary) -> void:
	if not input["just"].has("jump") or prone or _coyote <= 0.0:
		return
	if crouched and not _space_for(STAND_HEIGHT, BODY_RADIUS):
		return
	if crouched:
		_set_posture("stand")
	velocity.y = JUMP_VELOCITY
	_coyote = 0.0
	visual.action("jump")


## Lifts the body onto a low ledge before move_and_slide, up to STEP_UP metres.
func _try_step(horizontal: Vector3) -> void:
	if velocity.y > 0.2 or not is_on_floor():
		return
	var dir := Vector3(horizontal.x, 0.0, horizontal.z)
	if dir.length() < 0.25:
		return
	dir = dir.normalized()
	var travel := dir * 0.48
	if _cast_fraction(travel, 0.0) > 0.84:
		return
	var space := get_world_3d().direct_space_state
	if space == null: return
	var from := global_position + Vector3.UP * 0.22
	# Only step up onto static world geometry (layer 1), never onto other players, monsters, or animals.
	var ray := PhysicsRayQueryParameters3D.create(from, from + dir * 0.85, 1)
	ray.exclude = [get_rid()]
	var hit := space.intersect_ray(ray)
	if not hit.is_empty() and float(hit.normal.y) > 0.62:
		return
	if _cast_fraction(travel, STEP_UP) < 0.8:
		return
	var low := 0.0
	var high := STEP_UP
	for _i in 6:
		var mid := (low + high) * 0.5
		if _cast_fraction(travel, mid) > 0.86:
			high = mid
		else:
			low = mid
	if _cast_fraction(travel, high) < 0.8 or high < 0.025:
		return
	if _cast_fraction(Vector3.UP * (high + 0.04), 0.0) < 0.65:
		return
	global_position.y += high + 0.02


func _cast_fraction(motion: Vector3, lift: float) -> float:
	var space := get_world_3d().direct_space_state
	if space == null or _collider == null or _collider.shape == null:
		return 1.0
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = _collider.shape
	var xf := _collider.global_transform
	xf.origin += Vector3.UP * (lift + 0.045)
	params.transform = xf
	params.collision_mask = 1
	params.exclude = [get_rid()]
	params.motion = motion
	var fraction: PackedFloat32Array = space.cast_motion(params)
	if fraction.is_empty():
		return 1.0
	return fraction[0]


## Ray from the crosshair finds the target; the bullet then leaves the muzzle toward that point.
## A parallel ray from the chest misses by the camera's shoulder offset.
func shot_from_aim(aim_origin: Variant, aim_direction: Vector3, aim_range: float) -> Dictionary:
	var eye := 0.32 if prone else (0.85 if crouched else 1.45)
	var fallback := global_position + Vector3.UP * eye
	var direction := aim_direction
	if direction.length_squared() < 0.01 and visual:
		direction = -visual.global_basis.z
	if direction.length_squared() < 0.01:
		direction = Vector3.FORWARD
	direction = direction.normalized()
	var from := fallback
	var candidate := _vector3_or_invalid(aim_origin)
	if candidate.is_finite() and candidate.distance_to(global_position) <= CAMERA_AIM_REACH:
		from = candidate
	var reach := maxf(aim_range, 0.5)
	var aim_point := from + direction * reach
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	var mask := 1 | 4 | 8
	if session != null and bool(session.rules.get("friendly_fire", false)):
		mask |= 2
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(from, aim_point, mask)
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			aim_point = hit.position
	var muzzle := muzzle_position()
	var ray_origin := muzzle
	if (aim_point - muzzle).dot(direction) < 0.2:
		# Target is right in front of the camera (point-blank in FPS view): trace from camera origin.
		ray_origin = from
		if (aim_point - from).length_squared() < 0.04:
			aim_point = from + direction * reach
	elif space != null and not is_local:
		# Remote client aimed from their verified camera origin; if the host's 3rd-person hand muzzle
		# is obstructed by low cover while the client's eye line was clear, trace from the eye origin.
		var check_wall := PhysicsRayQueryParameters3D.create(muzzle, aim_point, 1)
		check_wall.exclude = [get_rid()]
		var wall_hit := space.intersect_ray(check_wall)
		if not wall_hit.is_empty() and wall_hit.position.distance_to(aim_point) > 0.5:
			ray_origin = from
	var shot := aim_point - ray_origin
	if shot.length_squared() < 0.0001 or not shot.is_finite():
		shot = direction
	else:
		shot = shot.normalized()
	return {"origin": ray_origin, "muzzle": muzzle, "direction": shot, "aim_origin": from, "aim_direction": direction, "mask": mask}


func _vector3_or_invalid(value: Variant) -> Vector3:
	if value is Vector3:
		return value
	if value is Array and value.size() == 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	return Vector3(INF, INF, INF)


## Puts the feet back on the surface when a triangle or a stance change left the body inside it.
func _settle_feet() -> void:
	if not is_on_floor() or velocity.y > 0.2:
		return
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var top := global_position + Vector3.UP * 1.6
	var query := PhysicsRayQueryParameters3D.create(top, global_position + Vector3.DOWN * 0.45, 1)
	query.exclude = [get_rid()]
	var hit := space.intersect_ray(query)
	if hit.is_empty() or float(hit.normal.y) < 0.45:
		return
	var sink := float(hit.position.y) - global_position.y
	if sink > 0.06:
		global_position.y += minf(sink, 0.6)


## Guarantees a survivor can never fall or remain trapped underneath the one-sided terrain mesh.
func _recover_from_terrain() -> void:
	if world == null:
		return
	var ground_y := world.surface_height_at(global_position.x, global_position.z)
	if global_position.y < ground_y - 0.25:
		global_position.y = ground_y + 0.08
		if velocity.y < 0.0:
			velocity.y = 0.0


func _unstick_from_walls() -> bool:
	var origin := global_position
	for dist in [0.25, 0.45, 0.7]:
		for i in 8:
			var angle := float(i) * TAU / 8.0
			global_position = origin + Vector3(cos(angle) * dist, 0.0, sin(angle) * dist)
			if not _capsule_embedded():
				return true
	global_position = origin
	return false


func _lift_if_embedded() -> void:
	if not _capsule_embedded():
		return
	var lifted := 0.0
	while lifted < 0.6 and _capsule_embedded():
		global_position.y += 0.02
		lifted += 0.02


func _capsule_embedded() -> bool:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	if space == null or _collider == null or not _collider.shape is CapsuleShape3D:
		return false
	var source := _collider.shape as CapsuleShape3D
	var probe := CapsuleShape3D.new()
	probe.radius = maxf(0.05, source.radius - 0.06)
	probe.height = maxf(probe.radius * 2.0 + 0.02, source.height - 0.08)
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = probe
	params.transform = _collider.global_transform
	params.collision_mask = 1
	params.exclude = [get_rid()]
	return not space.intersect_shape(params, 1).is_empty()


func input_packet() -> Dictionary:
	var input := _last_input
	var outgoing_just := _pending_just.duplicate()
	_pending_just.clear()
	for act in input["just"]:
		if act in ["jump", "dodge", "crouch"] and act not in outgoing_just and outgoing_just.size() < 8:
			outgoing_just.append(act)
	var held_src: Dictionary = input.get("held", {})
	var compact_held := {
		"aim": bool(held_src.get("aim", false)),
		"sprint": bool(held_src.get("sprint", false)),
		"crouch": bool(held_src.get("crouch", false)),
	}
	return {
		"move": [snappedf(input["move"].x, 0.001), snappedf(input["move"].y, 0.001)],
		"yaw": snappedf(yaw, 0.001),
		"pitch": snappedf(pitch, 0.001),
		"posture": posture_name(),
		"held": compact_held,
		"just": outgoing_just,
	}
