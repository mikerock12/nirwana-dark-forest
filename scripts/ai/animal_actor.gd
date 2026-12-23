class_name AnimalActor
extends CharacterBody3D

signal died(actor: AnimalActor)

var entity_id := ""
var species := "deer"
var world: ForestWorld
var visual: CharacterVisual
var is_authority := true
var threats: Array = []
var state := "idle"
var _direction := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _decision := 0.0
var _flee := 0.0
var _dead := false
var _age := 0.0
var network_target := Vector3.ZERO
var network_yaw := 0.0
var has_network_target := false
var has_network_yaw := false
const FLOOR_STICK := -0.2


func setup(id: String, kind: String, seed_value: int, terrain: ForestWorld = null) -> void:
	entity_id = id
	species = kind
	world = terrain
	_rng.seed = seed_value ^ id.hash()
	collision_layer = 8
	collision_mask = 1 | 16
	motion_mode = MOTION_MODE_GROUNDED
	up_direction = Vector3.UP
	floor_stop_on_slope = true
	floor_constant_speed = true
	floor_max_angle = deg_to_rad(52)
	floor_snap_length = 0.24 if kind == "rabbit" else 0.34
	safe_margin = 0.008
	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.22 if kind == "rabbit" else 0.42
	shape.height = 0.52 if kind == "rabbit" else 1.2
	collider.shape = shape
	collider.position.y = shape.height * 0.5
	add_child(collider)
	visual = CharacterVisual.new()
	add_child(visual)
	visual.build(kind)
	if world != null:
		global_position.y = world.surface_height_at(global_position.x, global_position.z)


func _physics_process(delta: float) -> void:
	if not is_authority:
		if has_network_target:
			if global_position.distance_to(network_target) > 6.0:
				global_position = network_target
			else:
				global_position = global_position.lerp(network_target, 1.0 - exp(-20.0 * delta))
		if has_network_yaw:
			visual.rotation.y = lerp_angle(visual.rotation.y, network_yaw, 1.0 - exp(-16.0 * delta))
		visual.locomotion(false, delta)
		return
	_age += delta
	if _dead:
		if _age > 5.0: queue_free()
		return
	_decision -= delta
	_flee = maxf(0.0, _flee - delta)
	for threat in threats:
		if not is_instance_valid(threat): continue
		var offset: Vector3 = global_position - threat.global_position
		offset.y = 0
		if offset.length() < 11.0:
			_direction = offset.normalized()
			_flee = 2.5
			break
	if _decision <= 0.0:
		_decision = _rng.randf_range(1.5, 4.0)
		if _flee <= 0.0:
			_direction = Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized()
			if _rng.randf() < 0.35: _direction = Vector3.ZERO
	var speed := 0.0
	if _flee > 0.0:
		# Flee speeds keep the gallop cadence plausible for each species (see CharacterVisual.STRIDE).
		speed = {"rabbit": 4.4, "deer": 3.4, "boar": 2.9}.get(species, 3.2)
	elif _direction.length_squared() > 0.0:
		speed = 0.7
	# Steer back toward playable forest bounds and away from deep riverbeds.
	if absf(global_position.x) > 435.0 or absf(global_position.z) > 435.0:
		_direction = Vector3(-global_position.x, 0.0, -global_position.z).normalized()
	elif world != null and _direction.length_squared() > 0.01:
		var ahead := global_position + _direction * 3.0
		if world.surface_height_at(ahead.x, ahead.z) < -1.1:
			_direction = _direction.rotated(Vector3.UP, PI * 0.75)
	velocity.x = _direction.x * speed
	velocity.z = _direction.z * speed
	velocity.y -= 22.0 * delta
	if is_on_floor() and velocity.y < 0: velocity.y = FLOOR_STICK
	move_and_slide()
	_settle_feet()
	if _direction.length_squared() > 0.01:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-_direction.x, -_direction.z), 1.0 - exp(-8.0 * delta))
	visual.locomotion(false, delta)


func _settle_feet() -> void:
	if not is_inside_tree():
		return
	var space := get_world_3d().direct_space_state
	var ground_y := -INF
	if space != null:
		var top := global_position + Vector3.UP * 1.4
		var query := PhysicsRayQueryParameters3D.create(top, global_position + Vector3.DOWN * 1.4, 1)
		query.exclude = [get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty() and float(hit.normal.y) >= 0.45:
			ground_y = float(hit.position.y)
	if not is_finite(ground_y) and world != null:
		ground_y = world.surface_height_at(global_position.x, global_position.z)
	if not is_finite(ground_y):
		return
	if global_position.y < ground_y - 0.015:
		global_position.y = ground_y
		if velocity.y < 0.0:
			velocity.y = 0.0
	elif is_on_floor() and global_position.y > ground_y + 0.06:
		global_position.y = lerpf(global_position.y, ground_y, 0.5)


func alert(position: Vector3, radius: float) -> void:
	if _dead: return
	var offset := global_position - position
	if offset.length() <= radius:
		_direction = offset.normalized()
		_flee = 4.0


func kill(environmental: bool = true) -> void:
	if _dead: return
	_dead = true
	state = "dead"
	_age = 0.0
	collision_layer = 0
	collision_mask = 0
	visual.action("death")
	died.emit(self)


func apply_snapshot(data: Dictionary) -> void:
	var p: Variant = data.get("position", [0, 0, 0])
	if p is Array and p.size() == 3:
		var target_pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
		if not has_network_target:
			global_position = target_pos
		network_target = target_pos
		has_network_target = true
	state = str(data.get("state", state))
	if data.has("yaw"):
		network_yaw = float(data.get("yaw", visual.rotation.y))
		if not has_network_yaw:
			visual.rotation.y = network_yaw
		has_network_yaw = true
	if state == "dead" and not visual.dead:
		collision_layer = 0
		collision_mask = 0
		visual.action("death")


func snapshot() -> Dictionary:
	return {"id": entity_id, "species": species, "position": [snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01)], "yaw": snappedf(visual.rotation.y, 0.01), "state": state}
