class_name TrafficDirector
extends Node3D

var is_authority := true
var vehicles: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _spawn_left := 2.0
var _counter := 0
var players: Array = []


func configure(seed_value: int) -> void:
	_rng.seed = seed_value ^ 0x771aa3


func _physics_process(delta: float) -> void:
	if not is_authority:
		return
	_spawn_left -= delta
	if _spawn_left <= 0.0:
		_spawn_left = _rng.randf_range(4.5, 8.5)
		spawn_near_players()
	for id in vehicles.keys():
		var car: VehicleActor = vehicles[id]
		if not is_instance_valid(car) or absf(car.global_position.z) > 510:
			if is_instance_valid(car): car.queue_free()
			vehicles.erase(id)


func spawn_near_players() -> void:
	if players.is_empty(): return
	var focus: Vector3 = players[_rng.randi_range(0, players.size() - 1)].global_position
	for candidate in players:
		if not is_instance_valid(candidate): continue
		if absf(candidate.global_position.x) < 18 and absf(candidate.global_position.z - focus.z) < 45:
			return
	var lane := -1 if _rng.randf() < 0.5 else 1
	_counter += 1
	var id := "car-%d" % _counter
	var car := VehicleActor.new()
	add_child(car)
	car.setup(id, lane, _counter % 3, _rng.randi())
	car.position = Vector3(lane * 2.75, 0.05, clampf(focus.z - lane * 190.0, -480, 480))
	car.speed = _rng.randf_range(16.0, 27.0)
	car.impacted.connect(_on_impact)
	vehicles[id] = car


func _on_impact(car: VehicleActor, target: Node, damage: float) -> void:
	if target is SurvivorController and target.session:
		target.session.apply_damage(target.player_id, damage, "Atropelamento")
	elif target is EnemyActor:
		target.receive_damage(damage, "", true)
	elif target is AnimalActor:
		target.kill(true)


func set_night(night: bool) -> void:
	for car in vehicles.values(): car.set_night(night)


func snapshots() -> Array:
	var result: Array = []
	for car in vehicles.values(): result.append(car.snapshot())
	return result
