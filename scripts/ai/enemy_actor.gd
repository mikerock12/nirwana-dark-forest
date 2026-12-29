class_name EnemyActor
extends CharacterBody3D

signal died(actor: EnemyActor, environmental: bool)
signal area_attack(actor: EnemyActor, position: Vector3, damage: float)

var entity_id := ""
var enemy_type := "zombie"
var definition: Dictionary = {}
var session: GameSession
var world: ForestWorld
var visual: CharacterVisual
var is_authority := true
var targets: Array = []
var hp := 60.0
var max_hp := 60.0
var state := "idle"
var target: SurvivorController
var last_known := Vector3.ZERO
var memory_left := 0.0
var cooldown := 0.0
var telegraph_left := 0.0
var state_time := 0.0
var _sense_left := 0.0
var _patrol := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _dead_reported := false
var network_target := Vector3.ZERO
var network_yaw := 0.0
var has_network_target := false
var has_network_yaw := false


func setup(id: String, type_id: String, data: Dictionary, game: GameSession, terrain: ForestWorld, seed_value: int) -> void:
	entity_id = id
	enemy_type = type_id
	add_to_group("enemies")
	definition = data.duplicate(true)
	session = game
	world = terrain
	max_hp = float(definition.get("hp", 60))
	hp = max_hp
	_rng.seed = seed_value ^ id.hash()
	collision_layer = 4
	collision_mask = 1 | 4 | 16
	motion_mode = MOTION_MODE_GROUNDED
	up_direction = Vector3.UP
	floor_stop_on_slope = true
	floor_constant_speed = true
	floor_max_angle = deg_to_rad(52)
	floor_snap_length = 0.35
	safe_margin = 0.008
	var model_scale := float(definition.get("scale", 1.0))
	var model_kind := str(definition.get("model", "zombie"))
	var collider := CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = (0.54 if model_kind == "werewolf" else 0.46) * clampf(model_scale, 0.85, 1.45)
	shape.height = (2.25 if model_kind == "werewolf" else (1.95 if model_kind == "witch" else 1.8)) * clampf(model_scale, 0.85, 1.45)
	collider.shape = shape
	collider.position.y = shape.height * 0.5
	add_child(collider)
	visual = CharacterVisual.new()
	add_child(visual)
	visual.build(model_kind)
	visual.scale *= model_scale
	if world != null:
		global_position.y = world.surface_height_at(global_position.x, global_position.z)
	_patrol = Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized()


func _physics_process(delta: float) -> void:
	if not is_authority:
		if has_network_target:
			if global_position.distance_to(network_target) > 6.0:
				global_position = network_target
			else:
				global_position = global_position.lerp(network_target, 1.0 - exp(-20.0 * delta))
		if has_network_yaw:
			visual.rotation.y = lerp_angle(visual.rotation.y, network_yaw, 1.0 - exp(-16.0 * delta))
		visual.locomotion(state == "telegraph", delta)
		return
	if state == "dead":
		state_time += delta
		if state_time > 4.0:
			queue_free()
		return
	if session == null or session.ended:
		return
	cooldown = maxf(0.0, cooldown - delta)
	memory_left = maxf(0.0, memory_left - delta)
	state_time += delta
	_sense_left -= delta
	if _sense_left <= 0.0:
		# Technique 44 (AI LOD): keep 0.20 s sensing near any living player (co-op safe),
		# relax slightly to 0.38 s when >75 m from all living players.
		var min_d_sq := INF
		for candidate in targets:
			if is_instance_valid(candidate):
				min_d_sq = minf(min_d_sq, global_position.distance_squared_to(candidate.global_position))
		_sense_left = 0.38 if min_d_sq > 75.0 * 75.0 else 0.20
		_choose_target()
	if state == "stagger":
		if state_time >= 0.28:
			_change_state("chase")
		return
	var direction := Vector3.ZERO
	var speed := float(definition.get("speed", 1.3))
	var night: bool = session.clock.is_night()
	if enemy_type.contains("vampire") and session.clock.daylight() > 0.72 and is_instance_valid(target):
		direction = (global_position - target.global_position).normalized()
		speed *= 0.75
	elif enemy_type.contains("werewolf") and session.clock.moon_phase == 4 and night:
		speed *= 1.25
	if state == "telegraph":
		telegraph_left -= delta
		if is_instance_valid(target):
			direction = (target.global_position - global_position).normalized()
		if telegraph_left <= 0.0:
			_strike()
		speed = 0.0
	elif is_instance_valid(target) and target.session.players.has(target.player_id) and target.session.players[target.player_id].state == "alive":
		var offset := target.global_position - global_position
		var distance := Vector2(offset.x, offset.z).length()
		var range := float(definition.get("range", 1.5))
		if cooldown <= 0.0 and distance <= range and _line_of_sight(target):
			telegraph_left = 0.9 if definition.get("ranged", false) else (0.55 if enemy_type.contains("werewolf") else 0.38)
			_change_state("telegraph")
			visual.action("spell" if definition.get("ranged", false) else "attack")
			speed = 0.0
		else:
			direction = offset.normalized()
			state = "chase"
	elif memory_left > 0.0:
		direction = (last_known - global_position).normalized()
		state = "investigate"
	else:
		state = "patrol"
		if state_time > 3.0:
			state_time = 0.0
			_patrol = Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)).normalized()
		direction = _patrol
		speed *= 0.32
	direction.y = 0
	if direction.length_squared() > 1.0: direction = direction.normalized()
	direction = _avoid_world(direction)
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	velocity.y -= 22.0 * delta
	if is_on_floor() and velocity.y < 0: velocity.y = -0.2
	move_and_slide()
	_settle_feet()
	if direction.length_squared() > 0.01:
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(-direction.x, -direction.z), 1.0 - exp(-8.0 * delta))
	visual.locomotion(state == "telegraph", delta)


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


func _choose_target() -> void:
	var best_score := INF
	var chosen: SurvivorController = null
	for candidate in targets:
		if not is_instance_valid(candidate) or not session.players.has(candidate.player_id):
			continue
		var player: PlayerState = session.players[candidate.player_id]
		if player.state != "alive" or not player.connected:
			continue
		var distance := global_position.distance_to(candidate.global_position)
		var visibility: float = session.clock.visibility_multiplier()
		var range := 25.0 * visibility
		if enemy_type.contains("vampire") and session.clock.is_night(): range *= 1.5
		if distance <= range and _line_of_sight(candidate):
			var threat := distance + _rng.randf_range(0.0, 3.0)
			if threat < best_score:
				best_score = threat
				chosen = candidate
	if chosen:
		target = chosen
		last_known = chosen.global_position
		memory_left = 6.0
	elif memory_left <= 0.0:
		target = null


func _line_of_sight(candidate: SurvivorController) -> bool:
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.3, candidate.global_position + Vector3.UP, 1 | 2)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.get("collider") == candidate


func _avoid_world(direction: Vector3) -> Vector3:
	if direction.length_squared() < 0.01:
		return direction
	var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.6, global_position + Vector3.UP * 0.6 + direction * 1.2, 1)
	if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
		return direction.rotated(Vector3.UP, 1.15)
	return direction


func _strike() -> void:
	cooldown = float(definition.get("cooldown", 1.2))
	_change_state("chase")
	if not is_instance_valid(target):
		return
	if definition.get("ranged", false):
		area_attack.emit(self, target.global_position, float(definition.get("damage", 16)))
		return
	var range := float(definition.get("range", 1.5)) + 0.45
	if global_position.distance_to(target.global_position) <= range and _line_of_sight(target):
		session.apply_damage(target.player_id, float(definition.get("damage", 12)), str(definition.get("name", enemy_type)))


func receive_damage(amount: float, player_id: String, environmental: bool = false) -> void:
	if not is_authority or state == "dead" or amount <= 0.0 or not is_finite(amount):
		return
	var applied := minf(hp, amount)
	hp -= applied
	if not environmental:
		session.register_hit(entity_id, player_id, applied, max_hp)
	if hp <= 0.0:
		state = "dead"
		state_time = 0.0
		collision_layer = 0
		collision_mask = 0
		visual.action("death")
		if not _dead_reported:
			_dead_reported = true
			session.register_monster_death(entity_id, enemy_type, max_hp, environmental)
			died.emit(self, environmental)
	else:
		_change_state("stagger")
		visual.action("hit")


func _change_state(value: String) -> void:
	state = value
	state_time = 0.0


func hear_noise(position: Vector3, radius: float) -> void:
	if state != "dead" and global_position.distance_to(position) <= radius:
		last_known = position
		memory_left = 6.5
		if state in ["idle", "patrol"]: state = "investigate"


func apply_snapshot(data: Dictionary) -> void:
	var p: Variant = data.get("position", [0, 0, 0])
	if p is Array and p.size() == 3:
		var target_pos := Vector3(float(p[0]), float(p[1]), float(p[2]))
		if not has_network_target:
			global_position = target_pos
		network_target = target_pos
		has_network_target = true
	hp = float(data.get("hp", hp))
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
	return {"id": entity_id, "type": enemy_type, "position": [snappedf(global_position.x, 0.01), snappedf(global_position.y, 0.01), snappedf(global_position.z, 0.01)], "yaw": snappedf(visual.rotation.y, 0.01), "hp": snappedf(hp, 0.1), "state": state}
