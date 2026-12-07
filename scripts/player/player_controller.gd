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
var flashlight: SpotLight3D
var equipped := "knife"
var remote_input: Dictionary = {}
var network_target := Vector3.ZERO
var has_network_target := false
var sensitivity := 0.0022
var pad_sensitivity := 2.2
var fov := 68.0
var camera_smoothing := 12.0
var reduce_shake := false
var touch_move := Vector2.ZERO
var touch_look := Vector2.ZERO
var touch_buttons: Dictionary = {}
var yaw := 0.0
var pitch := -0.18
var dodge_left := 0.0
var dodge_cooldown := 0.0
var crouched := false
var aiming := false
var _just_remote: Array = []
var _last_input: Dictionary = {"move": Vector2.ZERO, "held": {}, "just": []}


func setup(id: String, model: String, local: bool, authority: bool, game: GameSession, terrain: ForestWorld) -> void:
	player_id = id
	character = model
	is_local = local
	is_authority = authority
	session = game
	world = terrain
	collision_layer = 2
	collision_mask = 1 | 2 | 4 | 8 | 16
	floor_snap_length = 0.35
	floor_max_angle = deg_to_rad(48)
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.8
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position.y = 0.9
	add_child(collider)
	visual = CharacterVisual.new()
	add_child(visual)
	visual.build(character)
	flashlight = SpotLight3D.new()
	flashlight.position = Vector3(0.25, 1.45, -0.2)
	flashlight.spot_range = 24
	flashlight.spot_angle = 44
	flashlight.light_color = Color("ffe4b3")
	flashlight.light_energy = 2.8
	flashlight.shadow_enabled = false
	add_child(flashlight)
	if is_local:
		_build_camera()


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
	camera.current = true


func _unhandled_input(event: InputEvent) -> void:
	if not is_local:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= event.relative.x * sensitivity
		pitch = clampf(pitch - event.relative.y * sensitivity, -1.1, 1.15)


func _physics_process(delta: float) -> void:
	if session == null or not session.players.has(player_id):
		return
	var state: PlayerState = session.players[player_id]
	if not is_authority and not is_local:
		if has_network_target:
			global_position = global_position.lerp(network_target, 1.0 - exp(-12.0 * delta))
		return
	if state.state != "alive" or not state.connected:
		velocity = Vector3.ZERO
		return
	var input := _read_input(delta)
	_last_input = input
	if is_local and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw -= touch_look.x * delta * 2.2
		pitch = clampf(pitch - touch_look.y * delta * 2.2, -1.1, 1.15)
		touch_look = Vector2.ZERO
	if pivot:
		pivot.rotation = Vector3(pitch, yaw, 0)
		pivot.position.x = lerpf(pivot.position.x, 0.52 if aiming else 0.0, 1.0 - exp(-10.0 * delta))
		spring.spring_length = lerpf(spring.spring_length, 2.25 if aiming else 4.4, 1.0 - exp(-camera_smoothing * delta))
		camera.fov = lerpf(camera.fov, (fov - 13.0) if aiming else fov, 1.0 - exp(-8.0 * delta))
	var direction := Vector3(input["move"].x, 0, input["move"].y)
	direction = Basis(Vector3.UP, yaw) * direction
	if direction.length_squared() > 1.0: direction = direction.normalized()
	aiming = bool(input["held"].get("aim", false))
	if input["just"].has("crouch"): crouched = not crouched
	dodge_cooldown = maxf(0.0, dodge_cooldown - delta)
	if input["just"].has("dodge") and dodge_cooldown <= 0.0 and state.stamina >= 25.0:
		dodge_left = 0.32
		dodge_cooldown = 0.75
		state.stamina -= 25.0
		visual.action("dodge")
	dodge_left = maxf(0.0, dodge_left - delta)
	var sprinting: bool = (bool(input["held"].get("sprint", false)) or input["move"].length() > 0.93) and direction.length() > 0.2 and not aiming and not crouched and state.stamina > 0.0
	var speed := 5.5 if sprinting else (1.8 if crouched else (2.5 if aiming else 3.4))
	if dodge_left > 0.0:
		if direction.length_squared() < 0.01: direction = -global_basis.z
		direction = direction.normalized()
		speed = 8.5
	if sprinting: state.stamina = maxf(0.0, state.stamina - delta * 18.0)
	elif dodge_left <= 0.0: state.stamina = minf(100.0, state.stamina + delta * 14.0)
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	velocity.y -= 22.0 * delta
	if is_on_floor() and velocity.y < 0: velocity.y = -1.5
	move_and_slide()
	if direction.length_squared() > 0.01:
		var target_yaw := yaw if aiming else atan2(-direction.x, -direction.z)
		visual.rotation.y = lerp_angle(visual.rotation.y, target_yaw, 1.0 - exp(-12.0 * delta))
	elif aiming:
		visual.rotation.y = lerp_angle(visual.rotation.y, yaw, 1.0 - exp(-12.0 * delta))
	visual.locomotion(direction.length() * (1.0 if sprinting else 0.5), aiming, delta)
	visual.scale.y = move_toward(visual.scale.y, 0.68 if crouched else 1.0, delta * 5.0)
	_handle_commands(input)
	moved.emit(player_id, global_position, visual.rotation.y, direction.length())


func _read_input(delta: float) -> Dictionary:
	if not is_local and is_authority:
		var held: Dictionary = remote_input.get("held", {})
		var just: Array = remote_input.get("just", [])
		remote_input["just"] = []
		return {"move": remote_input.get("move", Vector2.ZERO), "look": Vector2.ZERO, "held": held, "just": just}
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
	for action in input["just"]:
		match action:
			"attack":
				var origin := global_position + Vector3.UP * 1.45
				var direction := -global_basis.z
				if camera:
					origin = camera.global_position
					direction = -camera.global_basis.z
				command.emit(player_id, "attack", {"weapon": equipped, "origin": origin, "direction": direction})
			"reload": command.emit(player_id, "reload", {"weapon": equipped})
			"interact": command.emit(player_id, "interact", {})
			"flashlight": flashlight.visible = not flashlight.visible
			"slot_1": equip("knife")
			"slot_2": equip("pistol")
			"slot_3": equip("shotgun")
			"slot_4": equip("rifle")
			"ping": command.emit(player_id, "ping", {"position": global_position})
			"heal": command.emit(player_id, "heal", {})


func equip(weapon_id: String) -> void:
	equipped = weapon_id
	visual.equip_weapon(weapon_id)


func set_remote_input(value: Dictionary) -> void:
	var move: Variant = value.get("move", [0, 0])
	if move is Array and move.size() == 2:
		remote_input["move"] = Vector2(clampf(float(move[0]), -1, 1), clampf(float(move[1]), -1, 1))
	var held: Variant = value.get("held", {})
	remote_input["held"] = held if held is Dictionary else {}
	var just: Variant = value.get("just", [])
	if just is Array:
		remote_input["just"] = just.filter(func(a: Variant): return a in InputBindings.ACTIONS).slice(0, 8)


func apply_snapshot(data: Dictionary) -> void:
	var p: Variant = data.get("position", [0, 0, 0])
	if p is Array and p.size() == 3:
		network_target = Vector3(float(p[0]), float(p[1]), float(p[2]))
		has_network_target = true
	visual.rotation.y = float(data.get("yaw", visual.rotation.y))
	var speed := float(data.get("speed", 0.0))
	visual.locomotion(speed, bool(data.get("aiming", false)), 1.0 / 60.0)


func input_packet() -> Dictionary:
	var input := _last_input
	return {"move": [input["move"].x, input["move"].y], "held": input["held"], "just": input["just"]}
