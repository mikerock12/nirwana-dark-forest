class_name AnimalActor
extends CharacterBody3D

signal died(actor: AnimalActor)

var entity_id := ""
var species := "deer"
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
var has_network_target := false


func setup(id: String, kind: String, seed_value: int) -> void:
	entity_id = id
	species = kind
	_rng.seed = seed_value ^ id.hash()
	collision_layer = 8
	collision_mask = 1 | 16
	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.28 if kind == "rabbit" else 0.5
	shape.height = 0.55 if kind == "rabbit" else 1.4
	collider.shape = shape
	collider.position.y = shape.height * 0.5
	add_child(collider)
	visual = CharacterVisual.new()
	add_child(visual)
	visual.build(kind)


func _physics_process(delta: float) -> void:
	if not is_authority:
		if has_network_target:
			global_position = global_position.lerp(network_target, 1.0 - exp(-12.0 * delta))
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
	velocity.x = _direction.x * speed
	velocity.z = _direction.z * speed
	velocity.y -= 22.0 * delta
	if is_on_floor() and velocity.y < 0: velocity.y = -1.0
	move_and_slide()
	if _direction.length_squared() > 0.01:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-_direction.x, -_direction.z), 1.0 - exp(-8.0 * delta))
	visual.locomotion(false, delta)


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
		network_target = Vector3(float(p[0]), float(p[1]), float(p[2]))
		has_network_target = true
	state = str(data.get("state", state))
	visual.rotation.y = float(data.get("yaw", visual.rotation.y))
	if state == "dead" and not visual.dead: visual.action("death")


func snapshot() -> Dictionary:
	return {"id": entity_id, "species": species, "position": [global_position.x, global_position.y, global_position.z], "yaw": visual.rotation.y, "state": state}
