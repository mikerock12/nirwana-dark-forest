class_name SpawnDirector
extends Node3D

signal loot_requested(position: Vector3, item_id: String, count: int)
signal hazard_created(position: Vector3, radius: float, remaining: float)

var session: GameSession
var world: ForestWorld
var is_authority := true
const START_ANIMALS := 22
const MAX_ANIMALS := 30
const ANIMAL_INTERVAL := 7.0
const MEAT := {"deer": 3, "boar": 2, "rabbit": 1}

var definitions: Dictionary = {}
var enemies: Dictionary = {}
var animals: Dictionary = {}
var hazards: Array[Dictionary] = []
var players: Array = []
var _rng := RandomNumberGenerator.new()
var _spawn_left := 1.0
var _animal_left := ANIMAL_INTERVAL
var _enemy_counter := 0
var _animal_counter := 0


func configure(game: GameSession, terrain: ForestWorld, participants: Array) -> void:
	session = game
	world = terrain
	players = participants
	_rng.seed = game.world_seed ^ 0x19c3
	definitions = JSON.parse_string(FileAccess.get_file_as_string("res://data/enemies.json"))
	_spawn_left = 1.0


func _physics_process(delta: float) -> void:
	if not is_authority or session == null or session.ended or players.is_empty(): return
	_spawn_left -= delta
	_animal_left -= delta
	if _spawn_left <= 0.0:
		var elapsed := session.clock.elapsed
		_spawn_left = lerpf(5.5, 1.8, clampf(elapsed / 1800.0, 0.0, 1.0))
		var cap := 24 if players.size() == 2 else 18
		if session.rules.get("difficulty") == "hard": cap += 5
		if _living_enemies() < cap: _spawn_enemy()
	if _animal_left <= 0.0:
		_animal_left = ANIMAL_INTERVAL
		if _living_animals() < MAX_ANIMALS: spawn_animal()
	_tick_hazards(delta)
	for id in enemies.keys():
		if not is_instance_valid(enemies[id]): enemies.erase(id)
	for id in animals.keys():
		if not is_instance_valid(animals[id]): animals.erase(id)


func _choose_enemy() -> String:
	var night := session.clock.is_night()
	var full := session.clock.moon_phase == 4
	var roll := _rng.randf()
	if night and roll < 0.18: return "vampire_stalker" if roll < 0.07 else "vampire"
	if night and roll < (0.34 if full else 0.27): return "werewolf_alpha" if full and roll > 0.22 else "werewolf"
	if roll < 0.43: return "witch_storm" if session.clock.weather == "storm" else "witch"
	if session.clock.elapsed > 300 and roll < 0.62: return "zombie_runner"
	if session.clock.elapsed > 600 and roll < 0.70: return "zombie_brute"
	return "zombie"


func _spawn_enemy() -> void:
	if players.is_empty(): return
	var focus: SurvivorController = players[_rng.randi_range(0, players.size() - 1)]
	var position := world.safe_position(focus.global_position, 24.0, 45.0)
	for player in players:
		if is_instance_valid(player) and player.camera and player.camera.is_position_in_frustum(position + Vector3.UP): return
	_enemy_counter += 1
	var type := _choose_enemy()
	var id := "enemy-%d" % _enemy_counter
	var enemy := EnemyActor.new()
	add_child(enemy)
	enemy.position = position
	enemy.setup(id, type, definitions[type], session, world, _rng.randi())
	enemy.targets = players
	enemy.died.connect(_on_enemy_died)
	enemy.area_attack.connect(_on_area_attack)
	enemies[id] = enemy


func spawn_enemy_at(type: String, position: Vector3, id: String = "") -> EnemyActor:
	if not definitions.has(type): return null
	if id.is_empty():
		_enemy_counter += 1
		id = "enemy-%d" % _enemy_counter
	var enemy := EnemyActor.new()
	add_child(enemy)
	enemy.position = position
	enemy.setup(id, type, definitions[type], session, world, _rng.randi())
	enemy.targets = players
	enemy.died.connect(_on_enemy_died)
	enemy.area_attack.connect(_on_area_attack)
	enemies[id] = enemy
	return enemy


func spawn_animal() -> void:
	if players.is_empty(): return
	_animal_counter += 1
	var species: String = ["deer", "rabbit", "boar"][_animal_counter % 3]
	var id := "animal-%d" % _animal_counter
	var animal := AnimalActor.new()
	add_child(animal)
	var focus: Node3D = players[_animal_counter % players.size()]
	var spot := world.safe_position(focus.global_position, 20.0, 65.0)
	for attempt in 4:  # prefer appearing out of sight instead of popping in front of the camera
		var seen := false
		for player in players:
			if is_instance_valid(player) and player.camera and player.camera.is_position_in_frustum(spot + Vector3.UP):
				seen = true
		if not seen: break
		spot = world.safe_position(focus.global_position, 20.0, 65.0)
	animal.position = spot
	animal.setup(id, species, _rng.randi(), world)
	animal.threats = players + enemies.values()
	animal.died.connect(_on_animal_died)
	animals[id] = animal


func _on_enemy_died(enemy: EnemyActor, _environmental: bool) -> void:
	if _rng.randf() < 0.38:
		var item: String = ["ammo_9mm", "bandage", "fruit", "ammo_shell", "ammo_38", "ammo_rifle"][_rng.randi_range(0, 5)]
		loot_requested.emit(enemy.global_position, item, 6 if item.begins_with("ammo") else 1)


func _on_animal_died(animal: AnimalActor) -> void:
	loot_requested.emit(animal.global_position, "raw_meat", int(MEAT.get(animal.species, 1)))


func alert(position: Vector3, radius: float) -> void:
	for enemy in enemies.values(): enemy.hear_noise(position, radius)
	for animal in animals.values(): animal.alert(position, radius)


func _on_area_attack(enemy: EnemyActor, position: Vector3, damage: float) -> void:
	hazards.append({"position": position, "damage": damage, "delay": 0.8, "left": 3.0, "hit": {}})
	hazard_created.emit(position, 3.2, 3.8)


func _tick_hazards(delta: float) -> void:
	for i in range(hazards.size() - 1, -1, -1):
		var hazard := hazards[i]
		hazard["delay"] -= delta
		hazard["left"] -= delta
		if hazard["delay"] <= 0.0:
			for player in players:
				if not is_instance_valid(player): continue
				if hazard["hit"].has(player.player_id): continue
				if player.global_position.distance_to(hazard["position"]) <= 3.2:
					hazard["hit"][player.player_id] = true
					session.apply_damage(player.player_id, float(hazard["damage"]), "Maldição de bruxa")
		if hazard["left"] <= 0.0: hazards.remove_at(i)


func _living_enemies() -> int:
	var count := 0
	for enemy in enemies.values():
		if is_instance_valid(enemy) and enemy.state != "dead": count += 1
	return count


func _living_animals() -> int:
	var count := 0
	for animal in animals.values():
		if is_instance_valid(animal) and animal.state != "dead": count += 1
	return count


func snapshots() -> Dictionary:
	var enemy_data: Array = []
	for enemy in enemies.values():
		if is_instance_valid(enemy): enemy_data.append(enemy.snapshot())
	var animal_data: Array = []
	for animal in animals.values():
		if is_instance_valid(animal): animal_data.append(animal.snapshot())
	return {"enemies": enemy_data, "animals": animal_data}
