class_name TrafficDirector
extends Node3D

var is_authority := true
var vehicles: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _spawn_left := 1.0
var _counter := 0
var players: Array = []


func configure(seed_value: int) -> void:
	_rng.seed = seed_value ^ 0x771aa3


const MAX_VEHICLES := 12


func _physics_process(delta: float) -> void:
	if not is_authority:
		return
	_spawn_left -= delta
	if _spawn_left <= 0.0:
		_spawn_left = _rng.randf_range(2.2, 4.8)
		spawn_near_players()
	for id in vehicles.keys():
		var car: VehicleActor = vehicles[id]
		if not is_instance_valid(car) or absf(car.global_position.z) > 510:
			if is_instance_valid(car): car.queue_free()
			vehicles.erase(id)
	_keep_distance()


## Vehicles queue behind a slower one in the same lane instead of driving through it.
func _keep_distance() -> void:
	var cars: Array = vehicles.values()
	for car in cars:
		var limit: float = car.cruise
		for other in cars:
			if other == car or other.direction != car.direction or absf(other.position.x - car.position.x) > 1.5: continue
			var gap: float = (other.position.z - car.position.z) * car.direction
			var clearance: float = (car.dimensions().z + other.dimensions().z) * 0.5 + 6.0
			if gap > 0.0 and gap < clearance + 18.0:
				# Ease down to the leader's speed over 18 m and stop short of its bumper.
				limit = minf(limit, other.speed * clampf((gap - clearance) / 18.0, 0.0, 1.0))
		car.speed = move_toward(car.speed, limit, 9.0 * get_physics_process_delta_time())


func spawn_near_players() -> void:
	if players.is_empty() or vehicles.size() >= MAX_VEHICLES: return
	var focus_player: Node3D = players[_rng.randi_range(0, players.size() - 1)]
	if not is_instance_valid(focus_player): return
	var focus := focus_player.global_position
	var lane := -1 if _rng.randf() < 0.5 else 1
	var model := VehicleActor.pick_variant(_rng)
	var start := Vector3(VehicleActor.lane_x(lane, model), VehicleActor.road_height(), clampf(focus.z - lane * 190.0, -480, 480))
	for candidate in players:  # never pop a vehicle into existence next to someone
		if is_instance_valid(candidate) and candidate.global_position.distance_to(start) < 60.0: return
	for other in vehicles.values():  # nor on top of another vehicle in the same lane
		if other.direction == lane and absf(other.position.z - start.z) < 16.0: return
	_counter += 1
	var id := "car-%d" % _counter
	var car := VehicleActor.new()
	add_child(car)
	car.setup(id, lane, model, _rng.randi())
	car.position = start
	car.impacted.connect(_on_impact)
	vehicles[id] = car


func _on_impact(car: VehicleActor, target: Node, damage: float) -> void:
	if target is SurvivorController and target.session:
		target.session.apply_damage(target.player_id, damage, "Atropelamento")
	elif target is EnemyActor:
		target.receive_damage(damage, "", true)
	elif target is AnimalActor:
		target.kill(true)


func set_night(night: bool, camera_pos: Vector3 = Vector3.INF) -> void:
	for car in vehicles.values():
		if is_instance_valid(car):
			car.set_night(night, camera_pos)


func snapshots() -> Array:
	var result: Array = []
	for car in vehicles.values(): result.append(car.snapshot())
	return result
